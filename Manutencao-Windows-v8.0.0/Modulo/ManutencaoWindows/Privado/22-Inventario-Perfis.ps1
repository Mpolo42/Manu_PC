# Manutenção Windows Unificada — módulo ManutencaoWindows
# 22-Inventario-Perfis
# Novo na 7.9; carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos
# testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 22 — INVENTÁRIO RECONCILIADO DE PERFIS (7.9)
#  A seleção sem backup só oferece um perfil quando as TRÊS fontes concordam:
#    Win32_UserProfile (provedor de perfis), ProfileList (Registro, somente
#    leitura) e a pasta do perfil (filha direta da raiz de perfis).
#  Pasta sem registro = ÓRFÃ (visível, bloqueada; nunca "perfil removível");
#  registro sem perfil, caminho divergente, SID/caminho duplicado, chave .bak,
#  pasta que é reparse point => INCONSISTENTE (bloqueado). Contas sem perfil
#  pertencem a outro fluxo (Local >365 dias de contas) e não entram aqui.
#  Fonte não lida por inteiro => inventário INCOMPLETO: nenhum perfil elegível.
# =============================================================================

# pastas-padrão do Windows na raiz de perfis: não são perfis de usuário nem "órfãs"
$Script:PastasSistemaPerfis = @('Public', 'Default', 'Default User', 'All Users', 'defaultuser0', 'WsiAccount')

function Read-ProfileListRegistro {
    <#
      EFEITO (Registro, SOMENTE LEITURA; 7.9): HKLM\...\ProfileList — uma entrada
      por subchave: SID (sem ".bak"), se é cópia ".bak" e ProfileImagePath
      expandido. Falha de leitura => Completo=$false (nada é concluído).
      7.11 (Q1) — cada SUBCHAVE é lida à parte e o resultado fica na entrada
      (Atributo = Presente | Ausente | Ilegivel): falha ao ler uma subchave
      (acesso negado, E/S) é registrada em Falhas {Chave, Sid, Motivo} e torna a
      fonte INCOMPLETA (Completo=$false, Erro cita o SID) — antes o catch vazio
      deixava a entrada com caminho nulo e a fonte "completa". Subchave lida
      sem ProfileImagePath (atributo AUSENTE) não é erro de leitura: a entrada
      fica sem caminho e o contrato comum a trata como associação desconhecida.
    #>
    $raiz = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'
    $res = [ordered]@{ Completo = $true; Erro = $null; Entradas = @(); Falhas = @() }
    try {
        $lista = New-Object System.Collections.ArrayList; $falhas = New-Object System.Collections.ArrayList
        foreach ($k in @(Get-ChildItem -LiteralPath $raiz -ErrorAction Stop)) {
            $nome = Split-Path $k.Name -Leaf
            $bak = $nome -like '*.bak'
            $sid = if ($bak) { $nome.Substring(0, $nome.Length - 4) } else { $nome }
            $img = $null; $atr = 'Ausente'
            # todos os valores da subchave: ProfileImagePath ausente = atributo ausente; exceção = subchave ILEGÍVEL
            try { $v = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction Stop; if ($v -and $v.PSObject.Properties['ProfileImagePath'] -and "$($v.ProfileImagePath)") { $img = $v.ProfileImagePath; $atr = 'Presente' } }
            catch { $atr = 'Ilegivel'; [void]$falhas.Add([pscustomobject]@{ Chave = $nome; Sid = $sid; Motivo = (Get-ErroDescricao $_) }) }
            if ($img) { $img = [Environment]::ExpandEnvironmentVariables("$img") }
            [void]$lista.Add([pscustomobject]@{ Chave = $nome; Sid = $sid; Bak = [bool]$bak; Caminho = $img; Atributo = $atr })
        }
        $res.Entradas = @($lista); $res.Falhas = @($falhas)
        if ($falhas.Count) {
            $res.Completo = $false
            $res.Erro = 'subchave(s) ilegível(is): {0}' -f ((@($falhas) | Select-Object -First 3 | ForEach-Object { '{0} ({1})' -f $_.Chave, $_.Motivo }) -join '; ') + $(if ($falhas.Count -gt 3) { ' (+{0})' -f ($falhas.Count - 3) } else { '' })
        }
    } catch { $res.Completo = $false; $res.Erro = Get-ErroDescricao $_ }
    return [pscustomobject]$res
}

function Read-PastasPerfisRaiz {
    <#
      EFEITO (disco, SOMENTE LEITURA; 7.9): subpastas DIRETAS da raiz de perfis
      (nome, caminho, se é reparse point). Falha => Completo=$false.
    #>
    param([string]$Raiz = $Script:RaizPerfis)
    $res = [ordered]@{ Completo = $true; Erro = $null; Raiz = $Raiz; Pastas = @() }
    try {
        $res.Pastas = @(Get-ChildItem -LiteralPath $Raiz -Directory -Force -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{ Nome = $_.Name; Caminho = $_.FullName; Reparse = [bool](Test-EhReparsePoint $_) } })
    } catch { $res.Completo = $false; $res.Erro = Get-ErroDescricao $_ }
    return [pscustomobject]$res
}

function ConvertTo-CaminhoCanonicoPerfil {
    <# PURA (7.9): caminho para comparação (sem barra final, minúsculas invariantes). A chave de seleção é SID + este caminho. #>
    param([string]$Caminho)
    if (-not $Caminho) { return '' }
    return ($Caminho.Trim().TrimEnd('\')).ToLowerInvariant()
}

function Merge-InventarioPerfis {
    <#
      PURA (7.9): reconcilia Win32_UserProfile (-Cim), ProfileList (-ProfileList,
      Read-ProfileListRegistro) e as pastas da raiz (-Pastas, Read-PastasPerfisRaiz).
      Devolve {Completo, Motivos, Itens} — um item por perfil REGISTRADO e por
      resíduo (registro sem perfil, pasta órfã), cada um com:
        Chave           "<SID>|<caminho canônico>" (pasta órfã: "pasta|<caminho>")
        Estado          Registrado | Inconsistente | SomenteRegistro | PastaOrfa |
                        ForaDaRaiz | Especial
        Motivos         códigos [INVENTARIO_*] quando não é Registrado
        Perfil          o objeto do provedor (só para Registrado/Especial/ForaDaRaiz)
      Nada é deduzido do NOME da pasta: o vínculo é SID -> caminho nas duas fontes.
      7.10 (F1): também SID com mais de um perfil no provedor => Inconsistente.
      7.11 (Q1): entrada do ProfileList SEM caminho conhecido (atributo ausente
      ou ilegível) de OUTRO SID => associação desconhecida: não prova que nenhum
      outro SID aponta para a pasta do alvo => Inconsistente
      [INVENTARIO_ASSOCIACAO_DESCONHECIDA].
      É o CONTRATO COMUM de integridade: a avaliação o aplica ao inventário
      inteiro; a revalidação (Get-IntegridadeAlvoAtual) o reaplica ao alvo com
      as fontes relidas no instante da remoção.
    #>
    param([object[]]$Cim = @(), $ProfileList = $null, $Pastas = $null, [string]$Raiz = '')
    $raizC = ConvertTo-CaminhoCanonicoPerfil $Raiz
    $motivosGerais = @()
    if (-not $ProfileList -or $ProfileList.Completo -ne $true) { $motivosGerais += ('[INVENTARIO_INCOMPLETO] ProfileList não lido por inteiro{0}' -f $(if ($ProfileList -and $ProfileList.Erro) { ': ' + $ProfileList.Erro } else { '' })) }
    if (-not $Pastas -or $Pastas.Completo -ne $true) { $motivosGerais += ('[INVENTARIO_INCOMPLETO] pastas da raiz de perfis não listadas{0}' -f $(if ($Pastas -and $Pastas.Erro) { ': ' + $Pastas.Erro } else { '' })) }
    $pl = @{}; $plBak = @{}; $plPorCaminho = @{}; $plSemCaminho = New-Object System.Collections.ArrayList
    foreach ($e in @(if ($ProfileList) { $ProfileList.Entradas })) {
        if (-not $e -or -not $e.Sid) { continue }
        if (-not "$($e.Caminho)".Trim()) { [void]$plSemCaminho.Add($e) }   # 7.11 (Q1) — associação desconhecida
        if ($e.Bak) { $plBak[$e.Sid] = $e; continue }
        $pl[$e.Sid] = $e
        $c = ConvertTo-CaminhoCanonicoPerfil $e.Caminho
        if ($c) { if (-not $plPorCaminho.ContainsKey($c)) { $plPorCaminho[$c] = @() }; $plPorCaminho[$c] += $e.Sid }
    }
    # mapa caminho -> pasta. NÃO chamar de $pastas: o PowerShell não diferencia maiúsculas e o nome
    # sobrescreveria o parâmetro -Pastas (pastas órfãs e junctions sumiam do inventário)
    $mapaPastas = @{}
    foreach ($p in @(if ($Pastas) { $Pastas.Pastas })) { if ($p) { $mapaPastas[(ConvertTo-CaminhoCanonicoPerfil $p.Caminho)] = $p } }
    $cimPorCaminho = @{}; $cimPorSid = @{}
    foreach ($c0 in @($Cim)) { if ($c0 -and $c0.SID) { $cimPorSid["$($c0.SID)"] = 1 + [int]$cimPorSid["$($c0.SID)"] } }   # 7.10 (F1) — unicidade do SID no provedor
    foreach ($c0 in @($Cim)) {
        if (-not $c0 -or -not $c0.LocalPath) { continue }
        $c = ConvertTo-CaminhoCanonicoPerfil $c0.LocalPath
        if (-not $cimPorCaminho.ContainsKey($c)) { $cimPorCaminho[$c] = @() }
        $cimPorCaminho[$c] += "$($c0.SID)"
    }
    $itens = New-Object System.Collections.ArrayList
    $usados = @{}
    foreach ($c0 in @($Cim)) {
        if (-not $c0 -or -not $c0.SID) { continue }
        $sid = "$($c0.SID)"; $cam = "$($c0.LocalPath)"; $camC = ConvertTo-CaminhoCanonicoPerfil $cam
        $m = @($motivosGerais)
        $estado = 'Registrado'
        if (-not $cam) { $m += '[INVENTARIO_SEM_CAMINHO] perfil sem LocalPath no provedor' }
        # pai = caminho sem o último segmento (operador, não Split-Path: a função continua PURA)
        $dentro = ($raizC -and $camC -and ($camC -replace '\\[^\\]+$', '') -eq $raizC)
        if ($c0.Special) { $estado = 'Especial' }
        elseif ($cam -and -not $dentro) { $estado = 'ForaDaRaiz'; $m += ('[CAMINHO] perfil fora da raiz de perfis ({0})' -f $cam) }
        if ($estado -eq 'Registrado') {
            $e = $pl[$sid]
            if (-not $e) { $m += '[INVENTARIO_SEM_PROFILELIST] o perfil não consta no ProfileList' }
            elseif ((ConvertTo-CaminhoCanonicoPerfil $e.Caminho) -ne $camC) { $m += ('[INVENTARIO_CAMINHO_DIVERGENTE] ProfileList aponta {0}, o provedor {1}' -f $e.Caminho, $cam) }
            if ($plBak.ContainsKey($sid)) { $m += '[INVENTARIO_BAK] existe chave .bak para este SID (perfil temporário/corrompido)' }
            if ($camC -and @($cimPorCaminho[$camC]).Count -gt 1) { $m += ('[INVENTARIO_AMBIGUO] {0} perfis registrados no mesmo caminho' -f @($cimPorCaminho[$camC]).Count) }
            if ($camC -and $plPorCaminho.ContainsKey($camC) -and @($plPorCaminho[$camC] | Where-Object { $_ -ne $sid }).Count) { $m += '[INVENTARIO_AMBIGUO] outro SID do ProfileList aponta para o mesmo caminho' }
            if ([int]$cimPorSid[$sid] -gt 1) { $m += ('[INVENTARIO_AMBIGUO] o SID tem {0} perfis no provedor' -f $cimPorSid[$sid]) }   # 7.10 (F1)
            $outrasSemCaminho = @(foreach ($x in $plSemCaminho) { if ("$($x.Sid)" -ne $sid) { "$($x.Chave)" } })
            if ($outrasSemCaminho.Count) { $m += ('[INVENTARIO_ASSOCIACAO_DESCONHECIDA] subchave(s) do ProfileList sem caminho conhecido ({0}): não se comprova que nenhum outro SID aponta para esta pasta' -f ((@($outrasSemCaminho) | Select-Object -First 3) -join ', ')) }   # 7.11 (Q1)
            if ($Pastas -and $Pastas.Completo -eq $true) {
                if (-not $mapaPastas.ContainsKey($camC)) { $m += '[INVENTARIO_SEM_PASTA] a pasta do perfil não existe na raiz' }
                elseif ($mapaPastas[$camC].Reparse) { $m += '[CAMINHO_REPARSE] a pasta do perfil é junction/link: nunca removida por este fluxo' }
            }
            if ($m.Count) { $estado = 'Inconsistente' }
        }
        if ($camC) { $usados[$camC] = $true }
        [void]$itens.Add([pscustomobject]@{ Chave = ('{0}|{1}' -f $sid, $camC); Sid = $sid; Caminho = $cam; CaminhoCanonico = $camC; Estado = $estado; Motivos = @($m | Select-Object -Unique)
                                            Fontes = @(@('Win32_UserProfile') + @(if ($pl.ContainsKey($sid)) { 'ProfileList' }) + @(if ($mapaPastas.ContainsKey($camC)) { 'Pasta' })); Perfil = $c0 })
    }
    $sidsCim = @{}; foreach ($c0 in @($Cim)) { if ($c0 -and $c0.SID) { $sidsCim["$($c0.SID)"] = $true } }
    foreach ($sid in @($pl.Keys)) {
        if ($sidsCim.ContainsKey($sid)) { continue }
        $e = $pl[$sid]; $camC = ConvertTo-CaminhoCanonicoPerfil $e.Caminho
        if ($camC) { $usados[$camC] = $true }
        [void]$itens.Add([pscustomobject]@{ Chave = ('{0}|{1}' -f $sid, $camC); Sid = $sid; Caminho = $e.Caminho; CaminhoCanonico = $camC; Estado = 'SomenteRegistro'
                                            Motivos = @(@($motivosGerais) + '[INVENTARIO_SOMENTE_REGISTRO] SID no ProfileList sem perfil no provedor (Win32_UserProfile)' | Select-Object -Unique)
                                            Fontes = @('ProfileList') + @(if ($mapaPastas.ContainsKey($camC)) { 'Pasta' }); Perfil = $null })
    }
    foreach ($camC in @($mapaPastas.Keys)) {
        if ($usados.ContainsKey($camC)) { continue }
        $p = $mapaPastas[$camC]
        if ($Script:PastasSistemaPerfis -contains $p.Nome) { continue }
        [void]$itens.Add([pscustomobject]@{ Chave = ('pasta|{0}' -f $camC); Sid = $null; Caminho = $p.Caminho; CaminhoCanonico = $camC; Estado = 'PastaOrfa'
                                            Motivos = @(@($motivosGerais) + ('[INVENTARIO_PASTA_ORFA] pasta sem perfil registrado{0} — nunca removida como perfil' -f $(if ($p.Reparse) { ' (junction/link)' } else { '' })) | Select-Object -Unique)
                                            Fontes = @('Pasta'); Perfil = $null })
    }
    return [pscustomobject]@{ Completo = ($motivosGerais.Count -eq 0); Motivos = @($motivosGerais); Itens = @($itens) }
}

function Get-IntegridadeAlvoInventario {
    <#
      PURA (7.10, F1): integridade de UM alvo pelo CONTRATO COMUM — a MESMA regra
      da avaliação (Merge-InventarioPerfis) aplicada às fontes recebidas. Antes,
      filtra as entradas que podem decidir o estado do alvo: o mesmo SID (inclusive
      .bak) e o mesmo caminho canônico, nas três fontes. Toda regra do Merge que
      decide o estado do alvo é chaveada por SID ou caminho, então o veredito é o
      do inventário inteiro, sem custo proporcional ao número de perfis.
      Íntegro SÓ com as fontes completas e o alvo (chave "<SID>|<caminho>")
      Registrado. Devolve {Integro, Estado, Chave, Motivos, Fontes}.
      7.11 (Q2) — e PerfilAtual: o objeto do provedor de perfis LIDO NESTAS
      fontes para o alvo (antes descartado), comparado pelo chamador com a
      fotografia que sustentou a decisão (Get-DivergenciasPerfilAtual).
      7.10 (F5, benchmark) — o filtro percorre cada fonte num laço com a MESMA
      comparação de ConvertTo-CaminhoCanonicoPerfil escrita em linha (Trim,
      TrimEnd('\'), ToLowerInvariant): a versão com Where-Object e uma chamada de
      função por entrada custava ~3 chamadas por perfil a CADA alvo revalidado
      (fluxo de 1000 alvos 5,7x mais lento que o da 7.9.0; ver o CHANGELOG).
      7.11 (Q1) — entradas do ProfileList SEM caminho conhecido também passam
      pelo filtro (antes eram descartadas e a associação desconhecida sumia do
      veredito); a lista de falhas da fonte acompanha a cópia filtrada.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, [string]$Caminho = '', [object[]]$Cim = @(), $ProfileList = $null, $Pastas = $null, [string]$Raiz = '')
    $camC = ConvertTo-CaminhoCanonicoPerfil $Caminho
    $chave = '{0}|{1}' -f $Sid, $camC
    # mesmo SID OU mesmo caminho canônico (a expressão de ConvertTo-CaminhoCanonicoPerfil, em linha)
    $cimF = @(foreach ($x in @($Cim)) { if ($x -and (("$($x.SID)" -eq $Sid) -or ($camC -and ("$($x.LocalPath)".Trim().TrimEnd('\')).ToLowerInvariant() -eq $camC))) { $x } })
    $plF = if ($ProfileList) {
        [pscustomobject]@{ Completo = $ProfileList.Completo; Erro = $ProfileList.Erro; Falhas = $(if ($ProfileList.PSObject.Properties['Falhas']) { @($ProfileList.Falhas) } else { @() })
                           Entradas = @(foreach ($x in @($ProfileList.Entradas)) {
                               if (-not $x) { continue }
                               if ("$($x.Sid)" -eq $Sid) { $x; continue }
                               $cx = "$($x.Caminho)".Trim()   # aparado uma vez: vazio = associação desconhecida (fica); senão, a comparação de sempre
                               if (-not $cx -or ($camC -and $cx.TrimEnd('\').ToLowerInvariant() -eq $camC)) { $x } }) }
    } else { $null }
    $paF = if ($Pastas) {
        [pscustomobject]@{ Completo = $Pastas.Completo; Erro = $Pastas.Erro; Raiz = $Pastas.Raiz
                           Pastas = @(foreach ($x in @($Pastas.Pastas)) { if ($x -and $camC -and ("$($x.Caminho)".Trim().TrimEnd('\')).ToLowerInvariant() -eq $camC) { $x } }) }
    } else { $null }
    $inv = Merge-InventarioPerfis -Cim $cimF -ProfileList $plF -Pastas $paF -Raiz $Raiz
    $alvo = @(@($inv.Itens) | Where-Object { $_.Chave -eq $chave }) | Select-Object -First 1
    $mot = @()
    if (-not $alvo) { $mot = @(@($inv.Motivos) + ('[INVENTARIO_ALVO_AUSENTE] nenhum perfil com o SID {0} no caminho {1} nas fontes atuais (removido, movido ou trocado)' -f $Sid, $Caminho)) }
    elseif ($alvo.Estado -ne 'Registrado') { $mot = @(@($alvo.Motivos) + @(if (-not @($alvo.Motivos).Count) { '[INVENTARIO] estado do alvo: {0}' -f $alvo.Estado })) }
    elseif (-not $inv.Completo) { $mot = @($inv.Motivos) }
    return [pscustomobject][ordered]@{
        Integro = [bool]($alvo -and $alvo.Estado -eq 'Registrado' -and $inv.Completo); Estado = $(if ($alvo) { $alvo.Estado } else { 'Ausente' })
        Chave = $chave; Motivos = @($mot | Where-Object { $_ } | Select-Object -Unique); Fontes = @(if ($alvo) { $alvo.Fontes })
        PerfilAtual = $(if ($alvo) { $alvo.Perfil } else { $null })   # 7.11 (Q2)
    }
}

function Get-DivergenciasPerfilAtual {
    <#
      PURA (7.11, Q2): compara a fotografia do perfil que SUSTENTOU a decisão
      (-Anterior) com a relida AGORA (-Atual): SID, caminho (canônico), Loaded,
      Special e LastUseTime (instante EXATO, em UTC). Devolve as divergências
      (vazia = mesma fotografia). Perfil carregado ou especial AGORA, último uso
      ausente/inválido na releitura ou no FUTURO (além de -ToleranciaFuturoSeg
      sobre -AgoraUtc) também divergem: nada disso sustenta uma decisão anterior.
      Só compara; quem chama aborta antes do efeito.
      7.11.1 (D1) — último uso AUSENTE nas DUAS fotografias não é mudança: a
      decisão se sustentou por outra fonte confiável (LastLogon da conta local;
      na AD >9 meses, a atividade no AD). Antes isso divergia sempre — o perfil
      nunca era removido e, nas regras que removem a conta, a conta saía e o
      perfil ficava. Ausente só numa das leituras, ilegível na releitura ou
      instante diferente continuam divergindo.
    #>
    param($Anterior, $Atual, [Parameter(Mandatory = $true)][datetime]$AgoraUtc, [int]$ToleranciaFuturoSeg = 300)
    $d = New-Object System.Collections.ArrayList
    if (-not $Atual) { [void]$d.Add('perfil ausente na releitura'); return @($d) }
    if (-not $Anterior) { [void]$d.Add('sem a fotografia que sustentou a decisão'); return @($d) }
    if ("$($Anterior.SID)" -ne "$($Atual.SID)") { [void]$d.Add(('SID: {0} -> {1}' -f $Anterior.SID, $Atual.SID)) }
    if ((ConvertTo-CaminhoCanonicoPerfil "$($Anterior.LocalPath)") -ne (ConvertTo-CaminhoCanonicoPerfil "$($Atual.LocalPath)")) { [void]$d.Add(('caminho: {0} -> {1}' -f $Anterior.LocalPath, $Atual.LocalPath)) }
    foreach ($k in 'Loaded', 'Special') {
        $v0 = ($Anterior.$k -eq $true); $v1 = ($Atual.$k -eq $true)
        if ($v0 -ne $v1 -or $v1) { [void]$d.Add(('{0}: {1} -> {2}' -f $k, $v0, $v1)) }
    }
    $u0 = $null; $u1 = $null
    $tem0 = ($null -ne $Anterior.LastUseTime -and "$($Anterior.LastUseTime)" -ne ''); $tem1 = ($null -ne $Atual.LastUseTime -and "$($Atual.LastUseTime)" -ne '')
    if ($tem0) { try { $u0 = ([datetime]$Anterior.LastUseTime).ToUniversalTime() } catch { $u0 = $null } }
    if ($tem1) { try { $u1 = ([datetime]$Atual.LastUseTime).ToUniversalTime() } catch { $u1 = $null } }
    if (-not $tem0 -and -not $tem1) { }   # 7.11.1 (D1) — ausente nas duas: nada mudou
    elseif ($null -eq $u1) { [void]$d.Add('LastUseTime: ausente ou inválido na releitura') }
    else {
        if ($null -eq $u0 -or $u0.Ticks -ne $u1.Ticks) { [void]$d.Add(('LastUseTime: {0} -> {1}' -f $(if ($u0) { $u0.ToString('o') } else { 'ausente' }), $u1.ToString('o'))) }
        if ($u1 -gt $AgoraUtc.ToUniversalTime().AddSeconds($ToleranciaFuturoSeg)) { [void]$d.Add(('LastUseTime no futuro: {0} (agora {1})' -f $u1.ToString('o'), $AgoraUtc.ToUniversalTime().ToString('o'))) }
    }
    return @($d)
}

function Get-IntegridadeAlvoAtual {
    <#
      EFEITO (leitura; 7.10, F1): relê AGORA as três fontes — Win32_UserProfile
      (todos os perfis: outro perfil no mesmo caminho conta), ProfileList (com as
      chaves .bak) e as pastas da raiz — e aplica o contrato comum
      (Get-IntegridadeAlvoInventario). Nada vem da avaliação nem de cache; fonte
      não lida por inteiro => NÃO íntegro. Limite declarado: as três fontes são
      APIs independentes (provedor de perfis, Registro, disco) e não há leitura
      atômica entre elas; a janela até a remoção é a mínima possível (esta é a
      última verificação antes do efeito), não zero.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, [string]$Caminho = '', [string]$Raiz = $Script:RaizPerfis)
    $cim = $null
    try { $cim = @(Get-CimInstance -ClassName Win32_UserProfile -ErrorAction Stop) }
    catch {
        return [pscustomobject][ordered]@{ Integro = $false; Estado = 'FonteIndisponivel'; Chave = ('{0}|{1}' -f $Sid, (ConvertTo-CaminhoCanonicoPerfil $Caminho))
                                           Motivos = @(('[INVENTARIO_INCOMPLETO] Win32_UserProfile não lido por inteiro: {0}' -f (Get-ErroDescricao $_))); Fontes = @() }
    }
    $pl = Read-ProfileListRegistro
    $pa = Read-PastasPerfisRaiz -Raiz $Raiz
    return (Get-IntegridadeAlvoInventario -Sid $Sid -Caminho $Caminho -Cim $cim -ProfileList $pl -Pastas $pa -Raiz $Raiz)
}
