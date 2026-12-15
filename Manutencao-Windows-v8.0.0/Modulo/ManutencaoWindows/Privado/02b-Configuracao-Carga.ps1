# Manutenção Windows Unificada — módulo ManutencaoWindows
# 02b-Configuracao-Carga
# 7.9.1 — parte de 02-Configuracao da 7.9.0, dividido por responsabilidade (só MOVE
# definições: o texto de cada função é o da 7.9.0); carregado pelo
# ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é
# executado ao carregar.
# 7.10 — Import-AppConfig (263 linhas) dividido por RESPONSABILIDADE, com as
# mesmas mensagens e o mesmo resultado: leitura do arquivo (Read-ArquivoConfigJson),
# validação de UMA chave (ConvertFrom-ValorConfig), alias legado
# (Resolve-AliasLogConfig), versão do formato e chaves legadas
# (Get-AvisosFormatoConfig); Import-AppConfig só orquestra.

# =============================================================================
#  SEÇÃO 2b — CONFIGURAÇÃO: CARGA FAIL-CLOSED DO config.json (Import-AppConfig)
# =============================================================================

function Read-ArquivoConfigJson {
    <#
      EFEITO (lê arquivo; 7.10): config.json -> objeto JSON. Devolve
      {Existe, Json, Erro}: arquivo ausente => Existe $false; vazio, ilegível ou
      JSON inválido => Erro (mensagem da 7.9). Nada é validado aqui.
    #>
    param([Parameter(Mandatory = $true)][string]$Arquivo)
    if (-not (Test-Path -LiteralPath $Arquivo)) { return [pscustomobject]@{ Existe = $false; Json = $null; Erro = $null } }
    try {
        $texto = Get-Content -LiteralPath $Arquivo -Raw -Encoding UTF8 -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($texto)) { throw 'arquivo vazio' }
        return [pscustomobject]@{ Existe = $true; Json = ($texto | ConvertFrom-Json -ErrorAction Stop); Erro = $null }
    } catch {
        return [pscustomobject]@{ Existe = $true; Json = $null; Erro = "JSON inválido ou ilegível em '$Arquivo': $($_.Exception.Message)" }
    }
}

function ConvertFrom-ValorConfig {
    <#
      7.10 — validação de UMA chave do config.json pelo esquema, sem E/S: devolve
      {Aplicar, Valor, Erros, Avisos}. Aplicar = $true só quando a chave não teve
      ERRO (o valor efetivo é Valor); erro => o padrão interno seguro continua.
      Nenhuma coerção implícita: "false" (string) é ERRO, não $true.
      -Corporativo: o que nos outros modos é aviso (item de catálogo desconhecido,
      raiz duplicada) vira erro — fail-closed.
      Mensagens idênticas às da 7.9 (o texto delas está em testes e documentação).
    #>
    param([Parameter(Mandatory = $true)][string]$Nome, [Parameter(Mandatory = $true)]$Definicao, $Valor, [bool]$Corporativo = $false)
    $def = $Definicao; $nome = $Nome; $v = $Valor
    $erros = New-Object System.Collections.ArrayList; $avisos = New-Object System.Collections.ArrayList
    $res = { param($Aplicar, $Final) [pscustomobject]@{ Aplicar = [bool]$Aplicar; Valor = $Final; Erros = @($erros); Avisos = @($avisos) } }
    $tipoRecebido = if ($null -eq $v) { 'null' } else { $v.GetType().Name }
    if ($null -eq $v) {
        [void]$erros.Add("'$nome' está null. Informe um valor do tipo '$($def.Tipo)' ou remova a chave para usar o padrão.")
        return (& $res $false $null)
    }
    $ehArray = ($v -is [array]) -or (($v -is [System.Collections.IEnumerable]) -and ($v -isnot [string]))
    if ($ehArray -and ($def.Tipo -notlike 'array<*')) { [void]$erros.Add("'$nome' recebeu uma lista; o tipo esperado é '$($def.Tipo)'."); return (& $res $false $null) }
    if (-not $ehArray -and ($def.Tipo -like 'array<*')) {
        # 7.3.0 - a versao anterior usava barra+aspas dentro de string PowerShell,
        # o que e invalido (barra invertida nao escapa aspas em PowerShell) e
        # impedia o script inteiro de carregar. Formatacao com -f e aspas simples.
        [void]$erros.Add(('''{0}'' deve ser uma lista JSON (ex.: ["A","B"]). Recebido: {1}.' -f $nome, $tipoRecebido))
        return (& $res $false $null)
    }
    if ($v -is [System.Management.Automation.PSCustomObject]) { [void]$erros.Add("'$nome' recebeu um objeto JSON; o tipo esperado é '$($def.Tipo)'."); return (& $res $false $null) }

    switch ($def.Tipo) {
        'bool' {
            if ($v -is [bool]) { return (& $res $true $v) }
            [void]$erros.Add("'$nome' deve ser booleano JSON (true/false, sem aspas). Recebido: '$v' ($tipoRecebido).")
        }
        'int' {
            if (($v -is [int]) -or ($v -is [long]) -or ($v -is [int16]) -or ($v -is [byte])) {
                # rc5 — faixa conferida como [long] ANTES do cast: um [int]
                # direto de 99999999999 (Int64 no PowerShell 7) lançava
                # exceção e a execução morria com erro geral (1) em vez de
                # erro de configuração fail-closed (7).
                $n = [long]$v
                if ($n -lt $def.Min -or $n -gt $def.Max) { [void]$erros.Add("'$nome' deve estar entre $($def.Min) e $($def.Max). Recebido: $n.") }
                else { return (& $res $true ([int]$n)) }
            } elseif (($v.GetType().FullName -eq 'System.Numerics.BigInteger') -or
                      (($v -is [double] -or $v -is [decimal]) -and [Math]::Abs([double]$v) -gt [double][long]::MaxValue)) {
                # Inteiro JSON além de Int64: BigInteger no PowerShell 7,
                # decimal/double no 5.1 — fora da faixa, não "fracionário".
                [void]$erros.Add("'$nome' deve estar entre $($def.Min) e $($def.Max). Recebido: $v.")
            } elseif ($v -is [double] -or $v -is [decimal]) {
                [void]$erros.Add("'$nome' deve ser inteiro, não fracionário. Recebido: $v.")
            } else { [void]$erros.Add("'$nome' deve ser um número inteiro JSON (sem aspas). Recebido: '$v' ($tipoRecebido).") }
        }
        'path' {
            if ($v -isnot [string]) { [void]$erros.Add("'$nome' deve ser uma string de caminho. Recebido: $tipoRecebido.") }
            elseif (-not (Test-CaminhoSintaxeValida $v)) { [void]$erros.Add("'$nome' não é um caminho válido: '$v'.") }
            else { return (& $res $true $v.Trim()) }
        }
        'ntp' {
            if ($v -isnot [string]) { [void]$erros.Add("'$nome' deve ser uma string. Recebido: $tipoRecebido.") }
            elseif (-not (Test-ListaNTPValida $v)) { [void]$erros.Add("'$nome' inválido. Formato esperado: 'host,0x8 host2,0x8'. Recebido: '$v'.") }
            else { return (& $res $true $v.Trim()) }
        }
        'array<string>' {
            $limpos = @()
            foreach ($i in @($v)) {
                if ($i -isnot [string]) { [void]$erros.Add("'$nome': todos os itens devem ser strings. Item inválido: '$i'."); continue }
                $t = $i.Trim()
                if (-not $t) { [void]$erros.Add("'$nome': item vazio não é permitido."); continue }
                if ($limpos -contains $t) { [void]$erros.Add("'$nome': item duplicado '$t'."); continue }
                $limpos += $t
            }
            if ($erros.Count -eq 0) { return (& $res $true @($limpos)) }
        }
        'array<objeto>' {
            $limpos = @(); $vistosRaiz = @()
            foreach ($i in @($v)) {
                if ($null -eq $i) { [void]$erros.Add("'$nome': item nulo."); continue }
                # 16 — só as propriedades documentadas são aceitas
                $props = @($i.PSObject.Properties.Name)
                $desconhecidas = @($props | Where-Object { $_ -notin @('Navegador', 'Raiz') })
                if ($desconhecidas.Count -gt 0) {
                    $msg = "'$nome': propriedade desconhecida em um item: $($desconhecidas -join ', '). Aceitas: Navegador, Raiz."
                    if ($Corporativo) { [void]$erros.Add($msg) } else { [void]$avisos.Add($msg + ' Item ignorado.') }
                    continue
                }
                $nav = $null; $raiz = $null
                try { $nav = "$($i.Navegador)"; $raiz = "$($i.Raiz)" } catch { <# item fora do formato: os dois ficam vazios e a linha seguinte registra o erro #> }
                if (-not $nav -or -not $raiz) { [void]$erros.Add("'$nome': cada item precisa ter 'Navegador' e 'Raiz'."); continue }
                # 15 — o nome precisa existir no catálogo (TorBrower => erro)
                $chavesCat = @(Get-CatalogoNavegadores | ForEach-Object { $_.Chave })
                $chaveOk = $chavesCat | Where-Object { $_ -ieq $nav.Trim() } | Select-Object -First 1
                if (-not $chaveOk) {
                    $msg = "'$nome': navegador '$nav' não existe no catálogo. Valores aceitos: $($chavesCat -join ', ')."
                    if ($Corporativo) { [void]$erros.Add($msg) } else { [void]$avisos.Add($msg + ' Item ignorado.') }
                    continue
                }
                if (-not (Test-CaminhoSintaxeValida $raiz)) { [void]$erros.Add("'$nome': raiz inválida '$raiz'."); continue }
                if (-not (Test-CaminhoTotalmenteQualificado $raiz)) { [void]$erros.Add("'$nome': a raiz '$raiz' precisa ser totalmente qualificada (ex.: D:\Apps\... ou \\servidor\share\...)."); continue }
                # 17 — deduplicar DEPOIS de normalizar: 'D:\A\Tor', 'D:\A\Tor\'
                # e 'D:\A\X\..\Tor' são a mesma raiz.
                $raizNorm = Get-CaminhoNormalizado $raiz
                if (-not $raizNorm) { [void]$erros.Add("'$nome': raiz não normalizável '$raiz'."); continue }
                if ($vistosRaiz -contains $raizNorm) {
                    $msg = "'$nome': raiz duplicada após normalização ('$raiz' resolve para '$raizNorm')."
                    if ($Corporativo) { [void]$erros.Add($msg) } else { [void]$avisos.Add($msg + ' Duplicata ignorada.') }
                    continue
                }
                $vistosRaiz += $raizNorm
                $limpos += [pscustomobject]@{ Navegador = $chaveOk; Raiz = $raizNorm }
            }
            if ($erros.Count -eq 0) { return (& $res $true @($limpos)) }
        }
        'url' {
            # 7.6 — URL do coletor de telemetria: vazio = nenhum; senão https (http só para o próprio computador)
            if ($v -isnot [string]) { [void]$erros.Add("'$nome' deve ser um texto (URL). Recebido: $tipoRecebido.") }
            elseif (-not $v.Trim()) { return (& $res $true '') }
            else { $vu = Test-UrlTelemetria -Url $v.Trim(); if ($vu.Valida) { return (& $res $true $v.Trim()) } else { [void]$erros.Add(("'{0}' inválida: {1}." -f $nome, $vu.Motivo)) } }
        }
        'identificador' {
            # 7.6 — nome (de variável de ambiente): letras, dígitos e _, sem começar por dígito
            if ($v -isnot [string] -or $v -notmatch '^[A-Za-z_][A-Za-z0-9_]{0,63}$') { [void]$erros.Add(("'{0}' deve ser um nome de variável (letras, dígitos e _). Recebido: '{1}'." -f $nome, $v)) }
            else { return (& $res $true $v) }
        }
        'enum' {
            # 7.5 — texto de um conjunto fechado (caixa ignorada; grava a forma canônica)
            if ($v -isnot [string]) { [void]$erros.Add(("'{0}' deve ser um texto entre: {1}. Recebido: {2}." -f $nome, ($def.Valores -join ', '), $tipoRecebido)) }
            else {
                $canon = @($def.Valores | Where-Object { $_ -ieq $v.Trim() }) | Select-Object -First 1
                if (-not $canon) { [void]$erros.Add(("'{0}' inválido: '{1}'. Valores aceitos: {2}." -f $nome, $v, ($def.Valores -join ', '))) }
                else { return (& $res $true $canon) }
            }
        }
        'array<sid>' {
            # 7.5 — lista de SIDs (contas ou grupos) protegidos adicionalmente
            $limpos = @()
            foreach ($i in @($v)) {
                if ($i -isnot [string]) { [void]$erros.Add("'$nome': todos os itens devem ser SIDs em texto."); continue }
                $t = $i.Trim().ToUpperInvariant()
                if ($t -notmatch '^S-1-\d+(-\d+)+$') { [void]$erros.Add("'$nome': SID inválido '$i'."); continue }
                if ($limpos -contains $t) { [void]$erros.Add("'$nome': SID duplicado '$t'."); continue }
                $limpos += $t
            }
            if ($erros.Count -eq 0) { return (& $res $true @($limpos)) }
        }
        'array<path>' {
            $limpos = @()
            foreach ($i in @($v)) {
                if ($i -isnot [string]) { [void]$erros.Add("'$nome': todos os itens devem ser caminhos em string."); continue }
                $t = $i.Trim()
                if (-not $t) { [void]$erros.Add("'$nome': caminho vazio não é permitido."); continue }
                if (-not (Test-CaminhoSintaxeValida $t)) { [void]$erros.Add("'$nome': caminho inválido '$t'."); continue }
                if (-not (Test-CaminhoTotalmenteQualificado $t)) { [void]$erros.Add("'$nome': o caminho '$t' precisa ser totalmente qualificado (ex.: D:\Apps\... ou \\servidor\share\...)."); continue }
                if ($limpos -contains $t) { [void]$erros.Add("'$nome': caminho duplicado '$t'."); continue }
                $limpos += $t
            }
            if ($erros.Count -eq 0) { return (& $res $true @($limpos)) }
        }
        default { [void]$erros.Add("'$nome' possui tipo de esquema não reconhecido ('$($def.Tipo)').") }
    }
    return (& $res $false $null)
}

function Resolve-AliasLogConfig {
    <#
      PURA (7.10): alias legado 'TamanhoMaximoLogMB' -> 'LimiteDetalhamentoLogMB',
      resolvido pelos VALORES BRUTOS lidos do JSON (nunca pela ordem das
      propriedades no arquivo). Devolve {Aplicar, Valor, Erros, Avisos}: Aplicar =
      gravar Valor em LimiteDetalhamentoLogMB. A chave legada sempre reflete o
      valor efetivo (feito pelo chamador).
      7.11 — -AliasValido/-CanonicoValido (padrão $true: chamadas antigas iguais):
      o chamador passa o resultado da validação de cada chave (ConvertFrom-ValorConfig)
      e os valores JÁ validados. Valor inválido nunca é gravado na chave canônica
      (antes "abc", 99999 ou 10.5 do alias viravam o limite efetivo); canônica
      inválida não é trocada pelo alias (o padrão seguro continua, com aviso).
    #>
    param([bool]$TemAlias, [bool]$TemCanonico, $ValorAlias = $null, $ValorCanonico = $null, $ValorEfetivo = $null, [bool]$Corporativo = $false,
          [bool]$AliasValido = $true, [bool]$CanonicoValido = $true)
    $erros = @(); $avisos = @(); $aplicar = $false; $valor = $null
    if ($TemAlias -and $TemCanonico -and -not $CanonicoValido) {
        if ($AliasValido) { $avisos += "'TamanhoMaximoLogMB' ($ValorAlias) não substitui 'LimiteDetalhamentoLogMB' inválida: o padrão interno seguro continua (corrija a chave canônica)." }
    } elseif ($TemAlias -and $TemCanonico -and -not $AliasValido) {
        # alias inválido (o erro dele já foi registrado): a canônica válida vale sozinha
    } elseif ($TemAlias -and $TemCanonico) {
        if ($ValorAlias -ne $ValorCanonico) {
            $msg = "'TamanhoMaximoLogMB' ($ValorAlias) e 'LimiteDetalhamentoLogMB' ($ValorCanonico) foram informados com valores diferentes."
            if ($Corporativo) { $erros += ($msg + ' Em modo Corporativo isso é ambíguo demais para prosseguir.') }
            else { $avisos += ($msg + " A chave canônica 'LimiteDetalhamentoLogMB' prevalece (valor aplicado: $ValorCanonico MB)."); $aplicar = $true; $valor = $ValorCanonico }
        }
    } elseif ($TemAlias -and $AliasValido) {
        $aplicar = $true; $valor = $ValorAlias
        $avisos += "'TamanhoMaximoLogMB' é alias legado de 'LimiteDetalhamentoLogMB' (valor aplicado: $ValorAlias MB). O limite desliga o detalhamento item a item; não trunca nem rotaciona o log."
    }
    return [pscustomobject]@{ Aplicar = $aplicar; Valor = $valor; Erros = @($erros); Avisos = @($avisos) }
}

function Get-AvisosFormatoConfig {
    <#
      7.10 — versão do formato e chaves LEGADAS (7.5), sem E/S: arquivo SEM
      VersaoConfig = formato anterior à 7.5 (versão 1; o chamador grava 1). Nada
      é convertido em silêncio: as chaves antigas não viram as novas
      autorizações. 7.3.4 — a versão 1 não bloqueia mais nada e as antigas
      travas de exclusão/backup são legadas (aviso, sem efeito). Devolve
      {VersaoAusente, Avisos}.
    #>
    param([string[]]$Vistas = @(), [Parameter(Mandatory = $true)]$Config, [Parameter(Mandatory = $true)]$Esquema)
    $avisos = @()
    $ausente = ($Vistas -notcontains 'VersaoConfig')
    if ($ausente) {
        $avisos += 'config.json sem VersaoConfig (formato anterior à 7.5): lido como versão 1 — tudo funciona; as antigas chaves de trava e de backup das exclusões são LEGADAS e não têm efeito (7.3.4). Para atualizar o arquivo: "VersaoConfig": 2 (README, seção 0).'
    }
    $legadasPadrao = @()
    foreach ($k in @($Vistas)) {
        $d = $Esquema[$k]
        if (-not $d -or -not $d.Contains('Legada')) { continue }
        $valor = $Config[$k]
        $igual = if ($valor -is [bool] -or $d.Padrao -is [bool]) { [bool]$valor -eq [bool]$d.Padrao } else { "$valor" -eq "$($d.Padrao)" }
        if ($igual) { $legadasPadrao += $k }
        else { $avisos += ("Chave LEGADA '{0}' = {1}: {2}." -f $k, $valor, $d.Legada) }
    }
    if ($legadasPadrao.Count) { $avisos += ('Chaves legadas sem efeito (valor padrão), podem ser removidas: {0}.' -f ($legadasPadrao -join ', ')) }
    return [pscustomobject]@{ VersaoAusente = $ausente; Avisos = @($avisos) }
}

function Import-AppConfig {
    <#
      Carregamento FAIL-CLOSED. Retorna:
        Config    - configuração efetiva (ou padrões, se degradada)
        Erros     - lista de problemas bloqueantes
        Avisos    - lista de observações não bloqueantes
        Origem    - de onde veio
        Explicito - o usuário passou -ConfigPath
      Nenhuma coerção implícita: "false" (string) é ERRO, não $true.
      7.10 — só ORQUESTRA: Read-ArquivoConfigJson (arquivo), ConvertFrom-ValorConfig
      (cada chave), Resolve-AliasLogConfig (alias) e Get-AvisosFormatoConfig
      (versão e legadas). Mesmas mensagens, mesma ordem e mesmo resultado da 7.9.
    #>
    param([string]$Caminho)

    $cfg    = Get-DefaultConfig
    $erros  = @()
    $avisos = @()
    $explicito = [bool]$Caminho
    $arquivo = if ($Caminho) { $Caminho } else { Join-Path $Script:RaizApp 'Config\config.json' }
    $corp = ($Script:Estado.ModoEfetivo -eq 'Corporativo')

    $lido = Read-ArquivoConfigJson -Arquivo $arquivo
    if (-not $lido.Existe) {
        if ($explicito) { $erros += "Arquivo de configuração informado em -ConfigPath não existe: $arquivo" }
        return [pscustomobject]@{ Config = $cfg; Erros = $erros; Avisos = $avisos
                                  Origem = '(padrões internos — config.json ausente)'; Explicito = $explicito }
    }
    if ($lido.Erro) {
        $erros += $lido.Erro
        return [pscustomobject]@{ Config = $cfg; Erros = $erros; Avisos = $avisos
                                  Origem = $arquivo; Explicito = $explicito }
    }

    $vistos = @{}
    $brutos = @{}      # valores brutos por chave, para regras cruzadas (alias)
    $validados = @{}   # 7.11 — resultado da validação por chave (alias pelos valores VALIDADOS)
    foreach ($p in $lido.Json.PSObject.Properties) {
        $nome = $p.Name
        if ($nome.StartsWith('_')) { continue }                     # comentários
        if (-not $Script:Schema.Contains($nome)) {
            # Política: em Corporativo um erro de digitação NUNCA passa silencioso
            # (fail-closed). Nos demais modos vira aviso e o padrão seguro vale.
            $msg = "Propriedade desconhecida em config.json: '$nome'. Verifique se não é erro de digitação."
            if ($corp) { $erros += $msg }
            else { $avisos += ($msg + ' Ignorada; o padrão interno seguro será usado.') }
            continue
        }
        $def = $Script:Schema[$nome]
        $destino = if ($def.Contains('Alias')) { $def.Alias } else { $nome }
        $vistos[$nome] = $true
        $brutos[$nome] = $p.Value
        $r = ConvertFrom-ValorConfig -Nome $nome -Definicao $def -Valor $p.Value -Corporativo $corp
        $erros += @($r.Erros); $avisos += @($r.Avisos)
        $validados[$nome] = $r
        # 7.11 — chave ALIAS não grava direto no destino: Resolve-AliasLogConfig decide (precedência da canônica)
        if ($r.Aplicar -and -not $def.Contains('Alias')) { $cfg[$destino] = $r.Valor }
    }

    $vA = $validados['TamanhoMaximoLogMB']; $vC = $validados['LimiteDetalhamentoLogMB']
    $al = Resolve-AliasLogConfig -TemAlias $vistos.Contains('TamanhoMaximoLogMB') -TemCanonico $vistos.Contains('LimiteDetalhamentoLogMB') `
                                 -ValorAlias $(if ($vA -and $vA.Aplicar) { $vA.Valor } else { $brutos['TamanhoMaximoLogMB'] }) `
                                 -ValorCanonico $(if ($vC -and $vC.Aplicar) { $vC.Valor } else { $brutos['LimiteDetalhamentoLogMB'] }) -Corporativo $corp `
                                 -AliasValido ([bool]($vA -and $vA.Aplicar)) -CanonicoValido ([bool]($vC -and $vC.Aplicar))
    $erros += @($al.Erros); $avisos += @($al.Avisos)
    if ($al.Aplicar) { $cfg['LimiteDetalhamentoLogMB'] = $al.Valor }
    # A chave legada sempre reflete o valor efetivo, para transparência no log.
    $cfg['TamanhoMaximoLogMB'] = $cfg['LimiteDetalhamentoLogMB']

    if (-not $vistos.Contains('VersaoConfig')) { $cfg['VersaoConfig'] = 1 }
    $fmt = Get-AvisosFormatoConfig -Vistas @($vistos.Keys) -Config $cfg -Esquema $Script:Schema
    $avisos += @($fmt.Avisos)

    return [pscustomobject]@{ Config = $cfg; Erros = $erros; Avisos = $avisos
                              Origem = $arquivo; Explicito = $explicito }
}
