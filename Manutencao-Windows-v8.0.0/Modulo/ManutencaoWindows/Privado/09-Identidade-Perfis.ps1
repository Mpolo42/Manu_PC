# Manutenção Windows Unificada — módulo ManutencaoWindows
# 09-Identidade-Perfis
# 8.0.0 — divisão por tamanho (partes com até 600 linhas): 11 função(ões) foram para 09b-Perfis-Regras.ps1, com o mesmo texto.
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 9 — IDENTIDADE E CLASSIFICAÇÃO DE PERFIS
# =============================================================================

# =============================================================================
#  7.3.0 — RELÓGIO INJETÁVEL E INATIVIDADE ÚNICA
# =============================================================================

$Script:RelogioFixoUtc = $null   # SIMULA o relógio de PAREDE nos testes; produção usa UtcNow
# rc3 — ÂNCORA TEMPORAL VALIDADA, um conjunto coerente:
#   Utc          UTC COMPROVADO (sincronização realizada ou desvio medido)
#   Seg          instante MONOTÔNICO em que Utc foi comprovado
#   Origem       'Sincronizacao' | 'Desvio'
#   RunId        execução que produziu a prova
#   ValidoAteSeg fim da validade, em tempo monotônico
# "Agora" validado = Utc + (monotônico atual - Seg). O relógio de parede NUNCA
# recria a âncora (na rc2, a prova de sincronização era reassociada ao UTC do
# momento, de modo que um salto de +2 anos virava referência confiável): ele
# só é COMPARADO com a referência validada, para detectar saltos.
$Script:ReferenciaTempo = $null
# rc4 — CONTINUIDADE durante a coleta de evidência: entre duas leituras
# consecutivas, o relógio de parede precisa avançar o mesmo que o monotônico,
# com no máximo esta diferença (segundos). Cobre agendamento e o ajuste
# gradual (slew) do W32Time; um passo do relógio (manual, W32Time ou
# hipervisor) durante a coleta passa disso e invalida a medição. Avanço normal
# (ex.: 6 s de coleta) e desvios pequenos do relógio continuam aceitos.
$Script:ToleranciaContinuidadeRelogioSeg = 2.0
# rc4 — amostras de desvio vinculadas exigidas para aceitar a medição.
$Script:MinimoAmostrasDesvio = 2

function Get-RelogioParedeUtc {
    <#
      Relógio de PAREDE (UTC do sistema), ainda NÃO comprovado. Único ponto de
      leitura do relógio do sistema para decisões temporais; os testes o
      simulam com $Script:RelogioFixoUtc.
    #>
    if ($Script:RelogioFixoUtc) { return [datetime]$Script:RelogioFixoUtc }
    return [DateTime]::UtcNow
}

function Get-AncoraTemporalCoerente {
    <#
      rc3 — a âncora armazenada, se for DESTA execução e coerente com o relógio
      monotônico (instante da prova não pode estar no futuro); senão $null.
      Não julga validade nem salto — isso é de Get-AvaliacaoAncoraTemporal e
      Test-ReferenciaTemporalVigente.
    #>
    param($Ancora = $Script:ReferenciaTempo, [object]$AgoraSeg = $null, [string]$RunId = $Script:Estado.RunId)
    if (-not $Ancora) { return $null }
    if ($null -eq $AgoraSeg) { $AgoraSeg = Get-SegundosMonotonicos }
    $campos = if ($Ancora -is [System.Collections.IDictionary]) { @($Ancora.Keys) } else { @($Ancora.PSObject.Properties.Name) }
    foreach ($c in 'Utc', 'Seg', 'RunId') { if ($campos -notcontains $c -or $null -eq $Ancora.$c) { return $null } }
    if ("$($Ancora.RunId)" -ne $RunId) { return $null }
    if ([double]$Ancora.Seg -gt ([double]$AgoraSeg + 1)) { return $null }
    return $Ancora
}

function Get-AgoraUtc {
    <#
      Fonte única de "agora" para decisões de inatividade.
      rc3: referência VALIDADA avançada pelo relógio monotônico quando há
      âncora coerente desta execução; senão o relógio de parede — que, sozinho,
      nunca sustenta exclusão por idade (Test-ReferenciaTemporalVigente exige
      âncora coerente, dentro da validade e sem salto).
    #>
    $agoraSeg = Get-SegundosMonotonicos
    $a = Get-AncoraTemporalCoerente -AgoraSeg $agoraSeg
    if ($a) { return ([datetime]$a.Utc).AddSeconds($agoraSeg - [double]$a.Seg) }
    return Get-RelogioParedeUtc
}

function Test-InatividadeExcedida {
    <#
      Comparação ÚNICA de inatividade, usada na seleção, na revalidação e na
      política de 365 dias: UltimoUso < Agora - N dias (estrito).
      Exatamente N dias NÃO excede. Data futura, ausente ou sem fonte
      confiável NUNCA comprova inatividade.
      rc4: sem referência temporal VIGENTE, "agora" seria o relógio de parede
      não comprovado — a idade não é comprovada (SEM_REFERENCIA) e o perfil
      nunca vira inativo, qualquer que seja o relógio do sistema.
      Retorna: Excedida, Codigo, Motivo.
    #>
    param($Uso, [Parameter(Mandatory = $true)][int]$Dias)

    if (-not $Uso -or -not $Uso.TemFonteConfiavel -or -not $Uso.DataConservadora) {
        return [pscustomobject]@{ Excedida = $false; Codigo = 'SEM_FONTE'; Motivo = 'sem fonte confiável de último uso' }
    }
    if (-not (Test-ReferenciaTemporalVigente)) {
        return [pscustomobject]@{ Excedida = $false; Codigo = 'SEM_REFERENCIA'; Motivo = ('idade não comprovada — referência temporal não vigente: {0}' -f $Script:Estado.MotivoReferenciaTemporal) }
    }
    $agora = Get-AgoraUtc
    $ultimo = ([datetime]$Uso.DataConservadora).ToUniversalTime()
    if ($ultimo -gt $agora.AddMinutes(5)) {
        return [pscustomobject]@{ Excedida = $false; Codigo = 'DATA_FUTURA'; Motivo = ('último uso no futuro ({0:u}) — relógio ou dado inconsistente' -f $ultimo) }
    }
    $corte = $agora.AddDays(-$Dias)
    if ($ultimo -lt $corte) {
        return [pscustomobject]@{ Excedida = $true; Codigo = 'EXCEDIDA'; Motivo = ('último uso {0:u} anterior ao corte {1:u}' -f $ultimo, $corte) }
    }
    return [pscustomobject]@{ Excedida = $false; Codigo = 'ABAIXO_LIMITE'; Motivo = ('usado há {0:N2} dia(s) — não ultrapassa {1}' -f ($agora - $ultimo).TotalDays, $Dias) }
}

function Test-ContaLocalAusentePorSid {
    <#
      Confirmação POSITIVA de que não existe conta local com o SID. Erro de
      consulta NÃO significa ausência: devolve $null (indeterminado).
    #>
    param([Parameter(Mandatory = $true)][string]$Sid)
    try {
        $c = @(Get-CimInstance -ClassName Win32_UserAccount -Filter "LocalAccount=True AND SID='$Sid'" -ErrorAction Stop)
        return ($c.Count -eq 0)
    } catch { return $null }
}

function Test-SidInterno {
    <# SIDs que nunca são contas de usuário excluíveis (sistema, serviço, grupos internos). #>
    param([string]$Sid)
    if (-not $Sid) { return $false }
    if ($Sid -in @('S-1-5-18', 'S-1-5-19', 'S-1-5-20', 'S-1-1-0', 'S-1-5-2', 'S-1-5-4', 'S-1-5-6', 'S-1-5-11')) { return $true }
    return [bool]($Sid -match '^S-1-5-(32|80|82|83|90|96)-')
}

function ConvertTo-PrincipalDependencia {
    <#
      Função PURA (7.4.0): interpreta o texto do principal de um serviço
      (StartName) ou tarefa (Principal.UserId) SEM adivinhar identidade.
        Tipo   : Vazio | Interno | SID | Nome
        Escopo : Local | Dominio | EntraID | Qualquer (nome sem domínio)
      Nomes localizados de contas internas (SISTEMA, SERVIÇO LOCAL...) não são
      listados aqui: são resolvidos para SID e classificados por Test-SidInterno.
    #>
    param([string]$Texto, [string]$Computador = $env:COMPUTERNAME)
    $t = "$Texto".Trim()
    $r = [ordered]@{ Texto = $t; Tipo = 'Nome'; Sid = $null; Dominio = ''; Nome = ''; Escopo = 'Qualquer' }
    if (-not $t) { $r.Tipo = 'Vazio'; return [pscustomobject]$r }
    if ($t -match '^S-1-\d+(-\d+)+$') {
        $r.Sid = $t.ToUpperInvariant()
        $r.Tipo = if (Test-SidInterno $r.Sid) { 'Interno' } else { 'SID' }
        return [pscustomobject]$r
    }
    if ($t -ieq 'LocalSystem') { $r.Tipo = 'Interno'; $r.Sid = 'S-1-5-18'; return [pscustomobject]$r }
    if ($t -match '^(?i)(NT AUTHORITY|AUTORIDADE NT|NT SERVICE|NT VIRTUAL MACHINE|IIS APPPOOL|Window Manager|Font Driver Host)\\') { $r.Tipo = 'Interno'; return [pscustomobject]$r }
    if ($t -match '^([^\\@]+)@([^\\@]+)$') {
        $r.Nome = $Matches[1]; $r.Dominio = $Matches[2]; $r.Escopo = 'Dominio'; return [pscustomobject]$r
    }
    if ($t -match '^([^\\]+)\\([^\\]+)$') {
        $dom = $Matches[1]; $r.Nome = $Matches[2]
        if ($dom -eq '.' -or $dom -ieq $Computador) { $r.Dominio = $Computador; $r.Escopo = 'Local' }
        elseif ($dom -ieq 'AzureAD') { $r.Dominio = 'AzureAD'; $r.Escopo = 'EntraID' }
        else { $r.Dominio = $dom; $r.Escopo = 'Dominio' }
        return [pscustomobject]$r
    }
    $r.Nome = $t; $r.Escopo = 'Qualquer'
    return [pscustomobject]$r
}

function Resolve-PrincipalParaSid {
    <#
      Efeito (consulta LSA): resolve um principal 'Nome' para SID(s).
      Nome sem domínio é AMBÍGUO numa máquina de domínio: são tentadas a conta
      local (COMPUTADOR\nome) e a resolução padrão do LSA, e TODOS os SIDs
      encontrados recebem a dependência (conservador).
    #>
    param([Parameter(Mandatory = $true)]$Principal)
    $tentativas = @()
    switch ($Principal.Escopo) {
        'Local'    { $tentativas = @("$($Principal.Dominio)\$($Principal.Nome)") }
        'EntraID'  { $tentativas = @("AzureAD\$($Principal.Nome)") }
        'Dominio'  { $tentativas = @($(if ($Principal.Texto -match '@') { $Principal.Texto } else { "$($Principal.Dominio)\$($Principal.Nome)" })) }
        default    { $tentativas = @("$env:COMPUTERNAME\$($Principal.Nome)", $Principal.Nome) }
    }
    $sids = @(); $erros = @()
    foreach ($n in $tentativas) {
        try { $sids += (New-Object Security.Principal.NTAccount($n)).Translate([Security.Principal.SecurityIdentifier]).Value }
        catch { $erros += ("{0}: {1}" -f $n, $_.Exception.GetType().Name) }
    }
    $sids = @($sids | Where-Object { $_ } | Select-Object -Unique)
    return [pscustomobject]@{ Sids = $sids; Resolvido = ($sids.Count -gt 0); Erros = $erros }
}

function Get-DependenciasDeContas {
    <#
      7.4.0 — serviços e tarefas agendadas associados às contas POR SID, com
      completude POR FONTE. Corrige a 7.3.0, que comparava só o nome curto
      (sem domínio) e declarava Completo=true quando Get-ScheduledTask não
      existia.
        PorSid        : SID -> descrições das dependências
        Fontes        : Servicos/Tarefas com Disponivel, Consultada, Itens, Erro
        NaoResolvidos : principais que não viraram SID (com o escopo afetado)
        Completo      : todas as fontes consultadas, sem erro, e nenhum principal
                        pendente (rc2: fonte com Erro nunca é "completa")
      Regras: fonte indisponível, com erro ou sem elevação (tarefas de outros
      usuários ficam ocultas) NÃO é "sem dependências"; consulta vazia bem-
      sucedida é válida. Instância de serviço por usuário (<modelo>_<id>, sem
      StartName) roda no contexto da sessão — protegida pela verificação de
      sessão/perfil carregado, não por aqui.
    #>
    $porSid = @{}; $mapa = @{}
    $naoResolvidos = New-Object System.Collections.ArrayList
    $fontes = [ordered]@{
        Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $false; Itens = 0; Erro = $null }
        Tarefas  = [pscustomobject]@{ Nome = 'Tarefas';  Disponivel = $true; Consultada = $false; Itens = 0; Erro = $null }
    }
    $registrar = {
        param([string]$Texto, [string]$Descricao, [string]$Fonte)
        $p = ConvertTo-PrincipalDependencia -Texto $Texto
        if ($p.Tipo -eq 'Vazio' -or $p.Tipo -eq 'Interno') { return }
        $sids = @()
        if ($p.Tipo -eq 'SID') { $sids = @($p.Sid) }
        else {
            $res = Resolve-PrincipalParaSid -Principal $p
            if (-not $res.Resolvido) {
                [void]$naoResolvidos.Add([pscustomobject]@{ Fonte = $Fonte; Item = $Descricao; Principal = $Texto; Escopo = $p.Escopo; Erro = (@($res.Erros) -join '; ') })
                return
            }
            $sids = @($res.Sids)
        }
        foreach ($s in $sids) {
            if (Test-SidInterno $s) { continue }
            if (-not $porSid.ContainsKey($s)) { $porSid[$s] = @() }
            $porSid[$s] += $Descricao
            $curto = ($Texto -replace '^[^\\]+\\', '' -replace '@.*$', '').ToLowerInvariant()
            if ($curto) { if (-not $mapa.ContainsKey($curto)) { $mapa[$curto] = @() }; $mapa[$curto] += $Descricao }
        }
    }

    # rc2 — uma fonte só é CONSULTADA depois que TODOS os seus itens foram
    # processados. Na rc1, Consultada=true era gravado logo após a consulta:
    # uma exceção ao resolver/processar um principal deixava Erro preenchido,
    # Consultada=true e Completo=true — inventário "completo" e nenhum motivo
    # de bloqueio. Agora a exceção deixa a fonte NÃO consultada e o Erro diz em
    # que etapa (consulta ou processamento de qual item) ela parou.

    # ---- serviços ----
    $etapa = 'consulta'
    try {
        $svcs = @(Get-CimInstance -ClassName Win32_Service -ErrorAction Stop)
        $fontes.Servicos.Itens = $svcs.Count
        $nomesSvc = @($svcs | ForEach-Object { $_.Name })
        foreach ($svc in $svcs) {
            $etapa = "processamento do serviço $($svc.Name)"
            $conta = "$($svc.StartName)".Trim()
            if (-not $conta) {
                if ($svc.Name -match '^(.+)_[0-9a-fA-F]{4,}$' -and ($nomesSvc -contains $Matches[1])) { continue }   # instância por usuário
                [void]$naoResolvidos.Add([pscustomobject]@{ Fonte = 'Servicos'; Item = "serviço $($svc.Name)"; Principal = '(StartName vazio)'; Escopo = 'Qualquer'; Erro = 'conta do serviço não legível' })
                continue
            }
            & $registrar $conta ("serviço {0}" -f $svc.Name) 'Servicos'
        }
        $fontes.Servicos.Consultada = $true
    } catch {
        $fontes.Servicos.Consultada = $false
        $fontes.Servicos.Erro = ('Win32_Service ({0}): {1}' -f $etapa, (Get-ErroDescricao $_))
    }

    # ---- tarefas agendadas ----
    if (-not (Test-ComandoDisponivel -Nome 'Get-ScheduledTask')) {
        $fontes.Tarefas.Disponivel = $false
        $fontes.Tarefas.Erro = 'cmdlet Get-ScheduledTask indisponível nesta edição'
    } elseif (-not (Test-Administrator)) {
        $fontes.Tarefas.Erro = 'sem elevação a enumeração é parcial (tarefas de outros usuários ficam ocultas)'
    } else {
        $etapa = 'consulta'
        try {
            $tarefas = @(Get-ScheduledTask -ErrorAction Stop)
            $fontes.Tarefas.Itens = $tarefas.Count
            foreach ($t in $tarefas) {
                $etapa = "processamento da tarefa $($t.TaskPath)$($t.TaskName)"
                $u = "$($t.Principal.UserId)".Trim()
                if (-not $u) { continue }   # tarefa de GRUPO (GroupId) não pertence a uma conta
                & $registrar $u ("tarefa {0}{1} ({2})" -f $t.TaskPath, $t.TaskName, $t.Principal.LogonType) 'Tarefas'
            }
            $fontes.Tarefas.Consultada = $true
        } catch {
            $fontes.Tarefas.Consultada = $false
            $fontes.Tarefas.Erro = ('Get-ScheduledTask ({0}): {1}' -f $etapa, (Get-ErroDescricao $_))
        }
    }

    # Completo exige toda fonte consultada E sem erro registrado.
    $completo = (@($fontes.Values | Where-Object { -not $_.Consultada -or $_.Erro }).Count -eq 0) -and ($naoResolvidos.Count -eq 0)
    return [pscustomobject]@{ PorSid = $porSid; Fontes = $fontes; NaoResolvidos = @($naoResolvidos); Completo = $completo; Mapa = $mapa }
}

function Get-FonteDoInventario {
    <#
      PURA (rc3): lê uma fonte de um inventário que pode ser dicionário
      (produtor) ou objeto (ex.: lido de JSON). Devolve Existe/Valor — "chave
      ausente" e "chave com valor nulo" são distinguíveis.
    #>
    param($Fontes, [string]$Nome)
    if ($null -eq $Fontes) { return [pscustomobject]@{ Existe = $false; Valor = $null } }
    if ($Fontes -is [System.Collections.IDictionary]) {
        if ($Fontes.Contains($Nome)) { return [pscustomobject]@{ Existe = $true; Valor = $Fontes[$Nome] } }
        return [pscustomobject]@{ Existe = $false; Valor = $null }
    }
    $p = $Fontes.PSObject.Properties[$Nome]
    if ($p) { return [pscustomobject]@{ Existe = $true; Valor = $p.Value } }
    return [pscustomobject]@{ Existe = $false; Valor = $null }
}

function Get-NomesFontesInventario {
    <# PURA (rc3): nomes das fontes presentes (dicionário ou objeto). #>
    param($Fontes)
    if ($null -eq $Fontes) { return @() }
    if ($Fontes -is [System.Collections.IDictionary]) { return @($Fontes.Keys | ForEach-Object { "$_" }) }
    return @($Fontes.PSObject.Properties | ForEach-Object { $_.Name })
}

function Get-BloqueioDependencia {
    <#
      Função PURA (7.4.0): motivos de proteção por dependência para um SID.
        [DEPENDENCIA]       o SID é usado por serviço/tarefa
        [DEPENDENCIA_FONTE] alguma fonte não foi consultada integralmente
                            (afeta TODAS as exclusões)
        [DEPENDENCIA_INDET] principal não resolvido cujo escopo alcança o tipo
                            de identidade (nome sem domínio alcança qualquer um)
      rc2 — o consumidor não confia só em Consultada: fonte com Erro
      registrado, inventário sem nenhuma fonte ou fonte nula também bloqueiam.
      rc3 (QA-03) — contrato EXPLÍCITO: as fontes obrigatórias Servicos e
      Tarefas precisam existir, não ser nulas, estar Disponivel=[bool]$true,
      Consultada=[bool]$true e sem Erro. "Pelo menos uma fonte" não basta (a
      rc2 aceitava Fontes só com Servicos). Tipos são estritos: o texto
      "False" não é consultada. Fonte extra presente passa pelas mesmas
      regras. PorSid precisa ser um dicionário (malformado bloqueia, sem
      exceção).
    #>
    param($Dependencias, [string]$Sid, [string]$Tipo)
    $m = @()
    if (-not $Dependencias -or -not ($Dependencias.PSObject.Properties.Name -contains 'PorSid') -or -not ($Dependencias.PSObject.Properties.Name -contains 'Fontes')) {
        return @('[DEPENDENCIA_FONTE] inventário de dependências não disponível')
    }
    $obrigatorias = @('Servicos', 'Tarefas')
    $nomes = @(Get-NomesFontesInventario -Fontes $Dependencias.Fontes)
    foreach ($n in @($obrigatorias) + @($nomes | Where-Object { $obrigatorias -notcontains $_ })) {
        $e = Get-FonteDoInventario -Fontes $Dependencias.Fontes -Nome $n
        if (-not $e.Existe) { $m += ("[DEPENDENCIA_FONTE] fonte obrigatória '{0}' ausente do inventário" -f $n); continue }
        $f = $e.Valor
        if ($null -eq $f) { $m += ("[DEPENDENCIA_FONTE] fonte '{0}' sem dados" -f $n); continue }
        $campos = @($f.PSObject.Properties.Name)
        $consultada = ($campos -contains 'Consultada') -and ($f.Consultada -is [bool]) -and $f.Consultada
        $disponivel = ($campos -contains 'Disponivel') -and ($f.Disponivel -is [bool]) -and $f.Disponivel
        $erro = if ($campos -contains 'Erro') { "$($f.Erro)" } else { '' }
        if (-not $consultada) { $m += ("[DEPENDENCIA_FONTE] fonte '{0}' não consultada integralmente: {1}" -f $n, $erro) }
        elseif (-not $disponivel) { $m += ("[DEPENDENCIA_FONTE] fonte '{0}' marcada como consultada mas não disponível (dado contraditório ou campo ausente)" -f $n) }
        elseif ($erro) { $m += ("[DEPENDENCIA_FONTE] fonte '{0}' com erro registrado (processamento incompleto): {1}" -f $n, $erro) }
    }
    $porSid = $Dependencias.PorSid
    if ($porSid -isnot [System.Collections.IDictionary]) { $m += '[DEPENDENCIA_FONTE] mapa de dependências por SID ausente ou malformado' }
    elseif ($Sid -and $porSid.Contains($Sid)) {
        $m += ('[DEPENDENCIA] conta usada por: {0}' -f ((@($porSid[$Sid]) | Select-Object -First 3) -join '; '))
    }
    $escopo = switch ($Tipo) { 'Local' { 'Local' } 'Órfão local' { 'Local' } 'Domínio' { 'Dominio' } 'EntraID' { 'EntraID' } default { 'Qualquer' } }
    $afeta = @(@($Dependencias.NaoResolvidos) | Where-Object { $_ -and ($_.Escopo -eq 'Qualquer' -or $escopo -eq 'Qualquer' -or $_.Escopo -eq $escopo) })
    if ($afeta.Count -gt 0) {
        $m += ('[DEPENDENCIA_INDET] principal não resolvido (pode ser esta conta): {0}' -f ((@($afeta) | Select-Object -First 3 | ForEach-Object { "$($_.Item) -> $($_.Principal)" }) -join '; '))
    }
    return @($m)
}

<#
Prefixo do SID da máquina (S-1-5-21-x-y-z), lido de uma conta local; $null quando não há como ler.
Serve para separar contas locais de contas de domínio.
#>
function Get-MachineSid {
    try {
        $c = Get-CimInstance -ClassName Win32_UserAccount -Filter 'LocalAccount=True' -ErrorAction Stop | Select-Object -First 1
        if ($c -and $c.SID -match '^(S-1-5-21-\d+-\d+-\d+)-\d+$') { return $Matches[1] }
    } catch { <# WMI indisponível ou sem conta local: SID da máquina desconhecido ($null) #> }
    return $null
}

function Get-MembrosDeGrupo {
    <# Membros diretos de um grupo local, por SID. Lança em caso de falha. #>
    param([Parameter(Mandatory = $true)]$Grupo)
    $q = "ASSOCIATORS OF {Win32_Group.Domain='$($Grupo.Domain)',Name='$($Grupo.Name)'} WHERE ResultClass=Win32_Account"
    return @(Get-CimInstance -Query $q -ErrorAction Stop)
}

# rc8 — grupos LOCAIS internos com privilégio administrativo, além de Administradores
# (S-1-5-32-544): Power Users, Operadores de contas, de servidor, de impressão e de
# backup, Administradores do Hyper-V. Membro direto ou aninhado => [ADMIN].
$Script:SidsGruposPrivilegiados = @('S-1-5-32-547', 'S-1-5-32-548', 'S-1-5-32-549', 'S-1-5-32-550', 'S-1-5-32-551', 'S-1-5-32-578')

function Get-SidsAdministradores {
    <#
      Administradores DIRETOS e INDIRETOS (grupos aninhados).
      Ex.: Administrators -> DOMINIO\Domain Admins -> JOAO  =>  JOAO protegido.

      Retorna:
        Sids            - SIDs de contas administrativas conhecidas
        SidsGrupos      - SIDs de grupos que conferem privilégio administrativo
        Confiavel       - $false se a enumeração direta falhou
        AninhadosCompletos - $false se algum grupo aninhado não pôde ser expandido

      Fail-closed: se Confiavel ou AninhadosCompletos forem $false, nenhum perfil
      é elegível (o motivo é injetado em Test-ProtectedUser).
    #>
    $sids = @(); $grupos = @(); $confiavel = $true; $completo = $true

    try {
        $g = Get-CimInstance -ClassName Win32_Group -Filter "LocalAccount=True AND SID='S-1-5-32-544'" -ErrorAction Stop
        $diretos = @(Get-MembrosDeGrupo -Grupo $g)
    } catch {
        Write-Log ('Não foi possível enumerar o grupo Administradores ({0}). Nenhum perfil será elegível nesta execução.' -f (Get-ErroDescricao $_)) 'AVISO'
        return [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $false; AninhadosCompletos = $false }
    }
    # rc8 — "usuários com privilégios de ADM não devem ser excluídos de forma
    # nenhuma": os demais grupos LOCAIS internos com privilégio administrativo
    # também protegem (direto ou aninhado). Grupo inexistente nesta edição do
    # Windows é ignorado; grupo existente que não pôde ser lido => INDETERMINADO.
    # 7.5 — SidsProtegidosAdicionais que forem GRUPOS locais também são expandidos
    # (conta listada diretamente é tratada por [PROTEGIDO_CONFIG]).
    $extrasCfg = @(if ($Script:Config) { @($Script:Config.SidsProtegidosAdicionais) | Where-Object { $_ -and $Script:SidsGruposPrivilegiados -notcontains $_ -and $_ -ne 'S-1-5-32-544' } })
    foreach ($sidPriv in @($Script:SidsGruposPrivilegiados) + $extrasCfg) {
        $gp = $null
        try { $gp = Get-CimInstance -ClassName Win32_Group -Filter "LocalAccount=True AND SID='$sidPriv'" -ErrorAction Stop }
        catch { $completo = $false; Write-Log ('Grupo privilegiado {0} não pôde ser consultado ({1}). Administrador passa a ser INDETERMINADO — nenhum perfil será elegível.' -f $sidPriv, (Get-ErroDescricao $_)) 'AVISO'; continue }
        if (-not $gp) { continue }
        $grupos += $sidPriv
        try { $diretos += @(Get-MembrosDeGrupo -Grupo $gp) }
        catch { $completo = $false; Write-Log ('Membros do grupo privilegiado {0} ({1}) não puderam ser lidos ({2}). Nenhum perfil será elegível.' -f $gp.Name, $sidPriv, (Get-ErroDescricao $_)) 'AVISO' }
    }

    # Expansão iterativa dos grupos aninhados, com proteção contra ciclos.
    $fila = New-Object System.Collections.Queue
    $visitados = @{}
    foreach ($m in $diretos) {
        if ($m.SID) { $sids += $m.SID }
        if ($m.__CLASS -eq 'Win32_Group' -or $m.CimClass.CimClassName -eq 'Win32_Group') {
            $grupos += $m.SID
            $fila.Enqueue($m)
        }
    }

    $iteracoes = 0
    while ($fila.Count -gt 0 -and $iteracoes -lt 64) {
        $iteracoes++
        $grp = $fila.Dequeue()
        if ($grp.SID -and $visitados.Contains($grp.SID)) { continue }
        if ($grp.SID) { $visitados[$grp.SID] = $true }

        if ($grp.Domain -and $grp.Domain -ne $env:COMPUTERNAME) {
            # Grupo de domínio (ex.: Domain Admins): a expansão depende do AD.
            try {
                $membros = Get-MembrosDeGrupo -Grupo $grp
                foreach ($m in $membros) {
                    if ($m.SID) { $sids += $m.SID }
                    if ($m.CimClass.CimClassName -eq 'Win32_Group') { $grupos += $m.SID; $fila.Enqueue($m) }
                }
                Write-Log ("Grupo aninhado expandido: {0}\{1} ({2} membro(s))." -f $grp.Domain, $grp.Name, $membros.Count) 'DETAL' -SemConsole
            } catch {
                $completo = $false
                Write-Log ("Grupo aninhado NÃO expandido: {0}\{1} ({2}). Administrador passa a ser INDETERMINADO — nenhum perfil será elegível." -f $grp.Domain, $grp.Name, (Get-ErroDescricao $_)) 'AVISO'
            }
            continue
        }
        try {
            $membros = Get-MembrosDeGrupo -Grupo $grp
            foreach ($m in $membros) {
                if ($m.SID) { $sids += $m.SID }
                if ($m.CimClass.CimClassName -eq 'Win32_Group') { $grupos += $m.SID; $fila.Enqueue($m) }
            }
        } catch {
            $completo = $false
            Write-Log ("Grupo local aninhado NÃO expandido: {0} ({1})." -f $grp.Name, (Get-ErroDescricao $_)) 'AVISO'
        }
    }
    if ($iteracoes -ge 64) { $completo = $false; Write-Log 'Expansão de grupos aninhados interrompida por limite de segurança.' 'AVISO' }

    return [pscustomobject]@{
        Sids = @($sids | Where-Object { $_ } | Select-Object -Unique)
        SidsGrupos = @($grupos | Where-Object { $_ } | Select-Object -Unique)
        Confiavel = $confiavel
        AninhadosCompletos = $completo
    }
}

function Get-ContasLocaisMap {
    <#
      Mapa SID -> conta local. 7.3.0: $Script:ContasLocaisCompleto registra se a
      enumeração foi integral. Mapa incompleto NUNCA pode ser usado para
      concluir que uma conta não existe (ex.: classificar como "Órfão local").
      7.9: Origem = PrincipalSource (Local, MicrosoftAccount...) quando o
      Get-LocalUser existe; conta Microsoft não conta como "fora do AD" comprovada.
    #>
    $mapa = @{}
    $Script:ContasLocaisCompleto = $true
    try {
        foreach ($c in (Get-CimInstance -ClassName Win32_UserAccount -Filter 'LocalAccount=True' -ErrorAction Stop)) {
            $mapa[$c.SID] = [pscustomobject]@{ Nome = $c.Name; Desabilitada = [bool]$c.Disabled; Bloqueada = [bool]$c.Lockout; LastLogon = $null; Origem = $null }
        }
    } catch {
        $Script:ContasLocaisCompleto = $false
        Write-Log ('Falha ao ler contas locais: {0}. Classificações que dependem de ausência de conta ficam indeterminadas.' -f (Get-ErroDescricao $_)) 'AVISO'
    }
    if (Get-Command -Name Get-LocalUser -ErrorAction SilentlyContinue) {
        try {
            foreach ($lu in (Get-LocalUser -ErrorAction Stop)) {
                $sid = $lu.SID.Value
                $origem = if ($lu.PSObject.Properties['PrincipalSource'] -and $null -ne $lu.PrincipalSource) { "$($lu.PrincipalSource)" } else { $null }
                if ($mapa.ContainsKey($sid)) { $mapa[$sid].LastLogon = $lu.LastLogon; $mapa[$sid].Desabilitada = (-not $lu.Enabled); $mapa[$sid].Origem = $origem }
                else { $mapa[$sid] = [pscustomobject]@{ Nome = $lu.Name; Desabilitada = (-not $lu.Enabled); Bloqueada = $false; LastLogon = $lu.LastLogon; Origem = $origem } }
            }
        } catch { Write-Log ('Get-LocalUser falhou: {0}. LastLogon indisponível.' -f (Get-ErroDescricao $_)) 'AVISO' }
    }
    return $mapa
}

# 7.5 — nomes antigos das políticas -> regra (nunca o contrário: rótulo novo não
# dispara fluxo antigo). Manual (assistida por DiasInatividade) virou Local180.
$Script:MapaPoliticaLegada = @{ Manual = 'Local180'; Inativos365 = 'Local365'; Inativos9MesesAD = 'AD9Meses' }
$Script:RegrasPerfil = @('Local365', 'AD9Meses', 'Local180')   # ORDEM = PRECEDÊNCIA
$Script:RotulosRegra = @{ Local180 = 'Local >180 dias'; AD9Meses = 'AD >9 meses'; Local365 = 'Local >365 dias'; SemBackupSelecao = 'Seleção sem backup (364 dias ou mais, ou 270 dias ou mais fora do AD)'; Nenhuma = 'nenhuma' }
# 7.9 — regra da SELEÇÃO SEM BACKUP (interativa). A versão entra no consentimento (VersaoRegraSelecaoSemBackup):
# mudar os limites exige versão nova e consentimento novo.
$Script:VersaoRegraSelecaoSemBackup = 1
$Script:DiasSelecaoSemBackupLocal = 364
$Script:DiasSelecaoSemBackupForaAD = 270
$Script:DiasRegraLocal180 = 180    # FIXOS (7.5): não configuráveis — a regra tem o nome do período
$Script:DiasRegraLocal365 = 365
