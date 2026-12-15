#Requires -Version 5.1
<#
.SYNOPSIS
    Infraestrutura comum das suítes de teste (carregar com dot-source).

.DESCRIPTION
    Três garantias, nesta ordem:

    1. IMPORTAÇÃO CONTROLADA. O script sob teste é analisado pelo parser; com
       erro de sintaxe nada é carregado. Em seguida:
         - modo 'DotSource' (7.4.0+): o arquivo possui a guarda
           `if ($MyInvocation.InvocationName -eq '.') { return }` e TODAS as
           instruções anteriores a ela são definições de função ou atribuições
           cujo lado direito só usa comandos da lista permitida. O arquivo é
           então carregado de verdade, com dot-source, e para na guarda;
         - modo 'LegadoAST' (versões sem a guarda, ex.: 7.3.0): só o PREFIXO de
           definições/atribuições é avaliado, sob a mesma verificação; nada
           depois da primeira instrução executável é carregado.
       Qualquer outra forma é recusada — o harness nunca executa Invoke-Main.

    2. SANDBOX. Depois da importação, cmdlets e funções com efeito no Windows
       são sombreados por GUARDAS: uma chamada não simulada registra uma
       violação e lança exceção. Operações de arquivo só passam dentro da pasta
       temporária do teste. Leituras de Registro são bloqueadas. Assim uma
       dependência esquecida FALHA o teste — nunca cai numa operação real.
       Limite conhecido: chamadas .NET diretas não podem ser sombreadas; por
       isso o script principal concentra as poucas que alteram disco em
       funções próprias (ex.: Remove-VinculoSeguro), que também são guardadas.
       rc3 — ISOLAMENTO DE TESTES, NÃO SANDBOX DE SEGURANÇA: as guardas pegam
       dependências ESQUECIDAS em código revisado; não contêm código arbitrário
       ou malicioso (.NET direto, processos filhos, P/Invoke passam). Rode só
       código revisado; integração destrutiva só em VM descartável. A remoção
       recursiva da pasta temporária exige caminho validado
       (Test-CaminhoRemocaoSandbox).

    3. CASO ESTRITO. Test-Caso exige exatamente um [bool] $true e reprova o
       caso se QUALQUER violação da sandbox ocorrer durante ele, mesmo que o
       código de produção tenha engolido a exceção num try/catch.

    As suítes devem, no nível superior do próprio arquivo:
        . (Join-Path $PSScriptRoot 'Harness.ps1')
        $plano = Get-PlanoImportacao -Caminho $ScriptPath
        if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
        Initialize-Sandbox
    (o dot-source precisa acontecer no escopo da suíte, não dentro de função).
#>

$Script:H = [ordered]@{
    Passou       = 0
    Falhou       = 0
    Resultados   = New-Object System.Collections.ArrayList
    Violacoes    = New-Object System.Collections.ArrayList
    Originais    = @{}
    Mockados     = @{}
    TmpBase      = $null
    Modo         = $null
    Script       = $null
    Detalhado    = $false
    Suite        = ''
    # rc6 — marcação de execução (Write-ResumoSuite -> Execucao). O gate não
    # confia só nela: reconcilia os casos com Tests\contrato-suites.json.
    GruposDisponiveis = @()
    GruposSolicitados = @()
}
# Compatibilidade com as suítes antigas: lista de chamadas em texto.
$Script:Chamadas = New-Object System.Collections.ArrayList
$Script:Log      = New-Object System.Collections.ArrayList

# ---------------------------------------------------------------------------
# 1. Importação controlada
# ---------------------------------------------------------------------------
$Script:ComandosPermitidosNaCarga = @('Get-Date', 'Join-Path', 'Where-Object', 'Get-Location', 'Select-Object', 'New-Object', 'ForEach-Object')
$Script:TextoGuardaImportacao = 'if ($MyInvocation.InvocationName -eq ''.'') { return }'

# 7.6 — localização do código (arquivo único ou entrada + módulo): Tools\CodigoFonte.ps1
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'Tools\CodigoFonte.ps1')

function Test-ExportacaoProtegida {
    <# 7.7 — exatamente: if ($ExecutionContext.SessionState.Module) { Export-ModuleMember ... } (sem else, só esse comando). #>
    param($Instrucao)
    if ($Instrucao -isnot [System.Management.Automation.Language.IfStatementAst]) { return $false }
    if ($Instrucao.Clauses.Count -ne 1 -or $Instrucao.ElseClause) { return $false }
    $cond = ($Instrucao.Clauses[0].Item1.Extent.Text -replace '\s', '')
    if ($cond -ne '$ExecutionContext.SessionState.Module') { return $false }
    $corpo = @($Instrucao.Clauses[0].Item2.Statements)
    if ($corpo.Count -ne 1) { return $false }
    $cmds = @($corpo[0].FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] }, $true))
    return ($cmds.Count -eq 1 -and $cmds[0].GetCommandName() -eq 'Export-ModuleMember')
}

function Test-DefinicoesSemEfeito {
    <# Instruções de nível superior: só funções e atribuições com comandos permitidos na carga. Devolve quantas definições. #>
    param([Parameter(Mandatory = $true)]$Ast, [string]$Rotulo, [switch]$PermitirExportacaoFinal)
    $n = 0
    $ultima = @($Ast.EndBlock.Statements)[-1]
    foreach ($s in $Ast.EndBlock.Statements) {
        if ($s -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $n++; continue }
        # 7.7 — módulo EMPACOTADO: a ÚLTIMA instrução pode ser a exportação, só quando carregado como módulo
        # (no dot-source dos testes a condição é falsa e nada executa)
        if ($PermitirExportacaoFinal -and [object]::ReferenceEquals($s, $ultima) -and (Test-ExportacaoProtegida -Instrucao $s)) { continue }
        if ($s -is [System.Management.Automation.Language.AssignmentStatementAst]) {
            $cmds = @($s.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
            $proibidos = @($cmds | Where-Object { $_ -and ($Script:ComandosPermitidosNaCarga -notcontains $_) })
            if ($proibidos.Count -gt 0) { throw ("IMPORTAÇÃO RECUSADA: {0}, linha {1}: atribuição de nível superior executa comando(s) não permitido(s) na carga: {2}" -f $Rotulo, $s.Extent.StartLineNumber, ($proibidos -join ', ')) }
            $n++; continue
        }
        throw ("IMPORTAÇÃO RECUSADA: {0}, linha {1}: instrução executável no arquivo do módulo (só definições são permitidas)" -f $Rotulo, $s.Extent.StartLineNumber)
    }
    return $n
}

function Get-PlanoImportacao {
    param([Parameter(Mandatory = $true)][string]$Caminho)

    if (-not (Test-Path -LiteralPath $Caminho)) { throw "Script sob teste não encontrado: $Caminho" }

    # 7.6 — entrada + módulo: os arquivos do módulo são carregados por dot-source, na ordem
    # do módulo raiz, depois de criar as variáveis de parâmetro com os MESMOS padrões e
    # validações da entrada (como o dot-source do antigo arquivo único fazia).
    $modulo = Get-ModuloCodigo -Caminho $Caminho
    if ($modulo) {
        $tokens = $null; $erros = $null
        $astE = [System.Management.Automation.Language.Parser]::ParseFile($Caminho, [ref]$tokens, [ref]$erros)
        if ($erros.Count -gt 0) { throw ("IMPORTAÇÃO RECUSADA: erro de sintaxe na entrada (L{0}: {1})" -f $erros[0].Extent.StartLineNumber, $erros[0].Message) }
        if (-not $astE.ParamBlock) { throw 'IMPORTAÇÃO RECUSADA: a entrada não tem bloco de parâmetros.' }
        $defs = 0
        foreach ($a in $modulo.Arquivos) {
            if (-not (Test-Path -LiteralPath $a)) { throw "IMPORTAÇÃO RECUSADA: arquivo do módulo ausente: $a" }
            $tokens = $null; $erros = $null
            $astA = [System.Management.Automation.Language.Parser]::ParseFile($a, [ref]$tokens, [ref]$erros)
            if ($erros.Count -gt 0) { throw ("IMPORTAÇÃO RECUSADA: erro de sintaxe em {0} (L{1}: {2})" -f (Split-Path $a -Leaf), $erros[0].Extent.StartLineNumber, $erros[0].Message) }
            $defs += Test-DefinicoesSemEfeito -Ast $astA -Rotulo (Split-Path $a -Leaf) -PermitirExportacaoFinal:([bool]$modulo.Empacotado)
        }
        $sb = New-Object System.Text.StringBuilder
        [void]$sb.AppendLine('param(' + (@($astE.ParamBlock.Parameters | ForEach-Object { $_.Extent.Text }) -join ",`r`n") + ')')
        # 7.7 — o .psm1 EMPACOTADO não pode ser chamado por dot-source pelo caminho: .psm1 não é script e o
        # Windows o abriria no programa associado (Bloco de notas). O scriptblock vem do PARSER, do próprio
        # arquivo — $PSScriptRoot continua sendo a pasta do módulo, como na importação real.
        if ($modulo.Empacotado) {
            [void]$sb.AppendLine('$__mwTk = $null; $__mwEr = $null')
            foreach ($a in $modulo.Arquivos) { [void]$sb.AppendLine(". ([System.Management.Automation.Language.Parser]::ParseFile('" + $a.Replace("'", "''") + "', [ref]`$__mwTk, [ref]`$__mwEr).GetScriptBlock())") }
        } else {
            foreach ($a in $modulo.Arquivos) { [void]$sb.AppendLine(". '" + $a.Replace("'", "''") + "'") }
        }
        $Script:H.Script = $Caminho
        $Script:H.Modo = 'Modulo'
        return [pscustomobject]@{ Modo = 'Modulo'; Caminho = $Caminho; Bloco = [scriptblock]::Create($sb.ToString()); Definicoes = $defs }
    }    $tokens = $null; $erros = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($Caminho, [ref]$tokens, [ref]$erros)
    if ($erros.Count -gt 0) {
        $det = ($erros | Select-Object -First 5 | ForEach-Object { 'L{0}: {1}' -f $_.Extent.StartLineNumber, $_.Message }) -join ' | '
        throw "IMPORTAÇÃO RECUSADA: erro de sintaxe no script sob teste ($det)"
    }

    $prefixo = New-Object System.Collections.ArrayList
    $guardaEncontrada = $false
    foreach ($s in $ast.EndBlock.Statements) {
        if ($s -is [System.Management.Automation.Language.FunctionDefinitionAst]) { [void]$prefixo.Add($s); continue }
        if ($s -is [System.Management.Automation.Language.AssignmentStatementAst]) {
            $cmds = @($s.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) |
                      ForEach-Object { $_.GetCommandName() })
            $proibidos = @($cmds | Where-Object { $_ -and ($Script:ComandosPermitidosNaCarga -notcontains $_) })
            if ($proibidos.Count -gt 0) {
                throw ("IMPORTAÇÃO RECUSADA: atribuição de nível superior na linha {0} executa comando(s) não permitido(s) na carga: {1}" -f $s.Extent.StartLineNumber, ($proibidos -join ', '))
            }
            [void]$prefixo.Add($s); continue
        }
        $texto = ($s.Extent.Text -replace '\s+', ' ').Trim()
        if ($texto -eq $Script:TextoGuardaImportacao) { $guardaEncontrada = $true }
        break   # primeira instrução executável: nada além dela é carregado
    }
    if ($prefixo.Count -eq 0) { throw 'IMPORTAÇÃO RECUSADA: nenhuma definição encontrada antes da primeira instrução executável.' }

    $Script:H.Script = $Caminho
    if ($guardaEncontrada) {
        $Script:H.Modo = 'DotSource'
        return [pscustomobject]@{ Modo = 'DotSource'; Caminho = $Caminho; Bloco = $null; Definicoes = $prefixo.Count }
    }
    # Modo legado: só o prefixo de definições, como um único bloco.
    $sb = New-Object System.Text.StringBuilder
    foreach ($s in $prefixo) { [void]$sb.AppendLine($s.Extent.Text) }
    $Script:H.Modo = 'LegadoAST'
    return [pscustomobject]@{ Modo = 'LegadoAST'; Caminho = $Caminho; Bloco = [scriptblock]::Create($sb.ToString()); Definicoes = $prefixo.Count }
}

# ---------------------------------------------------------------------------
# 2. Sandbox
# ---------------------------------------------------------------------------
# Sempre bloqueados (efeito no sistema ou leitura de estado real do Windows).
$Script:GuardasBloqueio = @(
    'Remove-LocalUser', 'New-LocalUser', 'Set-LocalUser', 'Disable-LocalUser', 'Rename-LocalUser',
    'Remove-CimInstance', 'Set-CimInstance', 'New-CimInstance', 'Invoke-CimMethod',
    'Get-CimInstance', 'Get-CimAssociatedInstance', 'Get-WmiObject', 'Invoke-WmiMethod', 'Remove-WmiObject',
    'Set-ItemProperty', 'New-ItemProperty', 'Remove-ItemProperty', 'Rename-ItemProperty', 'Clear-ItemProperty',
    'Start-ScheduledTask', 'Register-ScheduledTask', 'Unregister-ScheduledTask', 'Set-ScheduledTask', 'Disable-ScheduledTask',
    'Get-ScheduledTask', 'Get-LocalUser', 'Get-LocalGroupMember', 'Get-Service', 'Get-WinEvent', 'Get-EventLog',
    'Stop-Process', 'Start-Process', 'Start-Service', 'Stop-Service', 'Restart-Service', 'Set-Service', 'Suspend-Service',
    'Restart-Computer', 'Stop-Computer', 'Clear-Tpm', 'Initialize-Tpm', 'Get-Tpm',
    'Suspend-BitLocker', 'Disable-BitLocker', 'Enable-BitLocker', 'Get-BitLockerVolume',
    'Confirm-SecureBootUEFI', 'Get-SecureBootUEFI', 'Set-SecureBootUEFI',
    'Set-Acl', 'Set-Date', 'Set-TimeZone', 'Read-Host', 'Get-AuthenticodeSignature',
    # 7.3.6 — rede (opção 15): cache do cliente DNS (leitura e limpeza)
    'Get-DnsClientCache', 'Clear-DnsClientCache',
    # 7.3.6 — impressão (opção 16): impressoras e trabalhos reais nunca são lidos nem removidos nos testes
    'Get-Printer', 'Get-PrintJob', 'Remove-PrintJob',
    # 7.3.7 — equipamento (opção 7): discos e volumes (Storage), dispositivos (PnP) e tarefas agendadas nunca são lidos nos testes
    'Get-PhysicalDisk', 'Get-StorageReliabilityCounter', 'Get-Disk', 'Get-Volume', 'Get-PnpDevice', 'Get-ScheduledTaskInfo'
)
# Operações de arquivo: só dentro da pasta temporária da suíte.
$Script:GuardasCaminho = @{
    'Remove-Item' = 'Microsoft.PowerShell.Management'; 'Set-Content' = 'Microsoft.PowerShell.Management'
    'Add-Content' = 'Microsoft.PowerShell.Management'; 'New-Item' = 'Microsoft.PowerShell.Management'
    'Move-Item' = 'Microsoft.PowerShell.Management'; 'Copy-Item' = 'Microsoft.PowerShell.Management'
    'Rename-Item' = 'Microsoft.PowerShell.Management'; 'Clear-Content' = 'Microsoft.PowerShell.Management'
    'Out-File' = 'Microsoft.PowerShell.Utility'
}
# Leituras: sistema de arquivos passa; Registro é bloqueado.
$Script:GuardasLeitura = @{
    'Get-ItemProperty' = 'Microsoft.PowerShell.Management'; 'Get-Item' = 'Microsoft.PowerShell.Management'
    'Get-ChildItem' = 'Microsoft.PowerShell.Management'; 'Test-Path' = 'Microsoft.PowerShell.Management'
}
# Funções do script principal com efeito: guardadas por padrão.
$Script:FuncoesComEfeito = @('Invoke-NativeCommand', 'Invoke-OperacaoLonga', 'Request-Elevacao',
                             'Resolve-PrincipalParaSid', 'Read-CbsDesdeOffset', 'Measure-DesvioRelogio',
                             'Set-AclPastaControlada', 'Remove-VinculoSeguro',
                             # rc6 — adaptador LDAP de LEITURA (rede) e interação do operador
                             'Initialize-AdaptadorLDAP', 'Get-TopologiaDominioAD', 'Read-ObjetoADPorSid', 'Read-LastLogonDC',
                             'Invoke-ComTempoLimite', 'Test-CancelamentoSolicitado',
                             # rc8 — privilégio no AD (rede, leitura)
                             'Get-PrivilegioContaAD',
                             # 7.5 — grupos transitivos no AD (tokenGroups) e paleta do console (P/Invoke, leitura)
                             'Read-GruposTokenAD', 'Read-PaletaConsole',
                             # 7.6 — pré-voo: conectividade com o AD (rede, leitura)
                             'Test-ConectividadeAD',
                             # 7.6 — leitura de lastLogon em vários DCs ao mesmo tempo (rede, leitura)
                             'Read-LastLogonDCLote',
                             # 7.6 — o único envio de dados para fora (telemetria opt-in)
                             'Invoke-EnvioTelemetria',
                             # 7.3.2 — o ÚNICO ponto que altera o terminal (cores do console, tema Azul): nenhum teste
                             # pode mudar as cores do console real; chamada não simulada = violação da sandbox
                             'Set-CoresConsole',
                             # 7.3.6 — rede (opção 15): interfaces (.NET, leitura local), Wi-Fi (netsh) e as sondas (tráfego de leitura)
                             'Read-InventarioRede', 'Read-WifiAtual', 'Test-SondasRede',
                             # 7.3.6 — impressão (opção 16): coleta de LEITURA (Spooler, impressoras, trabalhos e pasta da fila)
                             'Read-EstadoImpressao',
                             # 7.3.7 — equipamento (opção 7, somente leitura): os blocos (CIM, Storage, COM do Windows Update e
                             # pastas, em runspace próprio), o Registro e o dsregcmd
                             'Invoke-LeiturasEquipamento', 'Read-RegistroEquipamento', 'Read-EntraDsregcmd',
                             # 8.0.0 — atendimento do analista (somente leitura): os blocos da opção 17 (eventos, CIM e Central
                             # de Segurança, em runspace próprio), o Registro e as pastas Inicializar da opção 18, o histórico da
                             # opção 19 (relatórios e logs da pasta de logs) e o ÚNICO gravador da 18 (os CSV, por [IO.File])
                             'Invoke-LeiturasAnalise', 'Read-ProgramasInstalados', 'Read-ItensInicializacao', 'Read-HistoricoMaquina', 'Save-CsvAnalista')

function Register-Violacao {
    param([string]$Nome, [string]$Detalhe)
    [void]$Script:H.Violacoes.Add([pscustomobject]@{ Nome = $Nome; Detalhe = $Detalhe; Caso = $Script:H.CasoAtual })
}

function Get-CaminhosDeArgs {
    param([object[]]$Lista)
    $out = New-Object System.Collections.ArrayList
    $nomeados = $false
    for ($i = 0; $i -lt $Lista.Count; $i++) {
        $a = $Lista[$i]
        if ($a -is [string] -and $a -match '^-(LiteralPath|Path|Destination|FilePath|PSPath)(:)?$') {
            $nomeados = $true
            if ($i + 1 -lt $Lista.Count) { foreach ($v in @($Lista[$i + 1])) { if ($null -ne $v) { [void]$out.Add([string]$v) } } }
            $i++
        }
    }
    if (-not $nomeados) {
        # primeiro argumento posicional (não precedido de nome de parâmetro)
        for ($i = 0; $i -lt $Lista.Count; $i++) {
            $a = $Lista[$i]
            if ($a -is [string] -and $a.StartsWith('-')) { $i++; continue }
            if ($null -ne $a) { [void]$out.Add([string]$a) }
            break
        }
    }
    return ,@($out)
}

function Get-ClasseCaminhoSandbox {
    <# 'Provedor' (Function:, Env: ...), 'Registro', 'Arquivo' ou 'Outro'. #>
    param([string]$Caminho)
    if ($Caminho -match '^(?i)(function|variable|env|alias):') { return 'Provedor' }
    if ($Caminho -match '^(?i)(hklm|hkcu|hkcr|hku|hkcc|registry|microsoft\.powershell\.core\\registry)[:\\]') { return 'Registro' }
    if ($Caminho -match '^(?i)(cert|wsman):') { return 'Outro' }
    return 'Arquivo'
}

function Test-CaminhoPermitidoSandbox {
    param([string]$Caminho)
    switch (Get-ClasseCaminhoSandbox $Caminho) {
        'Provedor' { return $true }
        'Registro' { return $false }
        'Outro'    { return $false }
    }
    if (-not $Script:H.TmpBase) { return $false }
    try { $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Caminho) } catch { return $false }
    $base = $Script:H.TmpBase.TrimEnd('\')
    return ($full -ieq $base) -or $full.StartsWith($base + '\', [StringComparison]::OrdinalIgnoreCase)
}

function New-GuardaBloqueio {
    param([string]$Nome)
    $sb = [scriptblock]::Create(@"
`$det = (@(`$args) | ForEach-Object { "`$_" }) -join ' '
Register-Violacao '$Nome' `$det
throw "SANDBOX: chamada NÃO SIMULADA a '$Nome' (`$det). Simule-a no teste."
"@)
    Set-Item -Path "function:script:$Nome" -Value $sb
}

function New-GuardaCaminho {
    param([string]$Nome, [string]$Modulo, [switch]$SomenteRegistro)
    $modo = if ($SomenteRegistro) { 'leitura' } else { 'escrita' }
    $sb = [scriptblock]::Create(@"
`$caminhos = Get-CaminhosDeArgs -Lista @(`$args)
if (`$caminhos.Count -eq 0 -and '$modo' -eq 'escrita') {
    Register-Violacao '$Nome' 'sem caminho identificável'
    throw "SANDBOX: '$Nome' sem caminho identificável — recusado."
}
foreach (`$c in `$caminhos) {
    `$classe = Get-ClasseCaminhoSandbox `$c
    if ('$modo' -eq 'leitura') {
        if (`$classe -eq 'Registro' -or `$classe -eq 'Outro') {
            Register-Violacao '$Nome' `$c
            throw "SANDBOX: leitura NÃO SIMULADA de '`$c' por '$Nome'. Simule-a no teste."
        }
    } elseif (-not (Test-CaminhoPermitidoSandbox `$c)) {
        Register-Violacao '$Nome' `$c
        throw "SANDBOX: '$Nome' bloqueado fora da pasta temporária do teste: `$c"
    }
}
`$cmd = Get-Command -Name '$Modulo\$Nome' -CommandType Cmdlet
if (`$MyInvocation.ExpectingInput) { `$input | & `$cmd @args } else { & `$cmd @args }
"@)
    Set-Item -Path "function:script:$Nome" -Value $sb
}

function Initialize-Sandbox {
    param([string]$Rotulo = 'mwtest')
    if (-not $Script:H.TmpBase) {
        $Script:H.TmpBase = Join-Path ([IO.Path]::GetTempPath()) ('{0}_{1}' -f $Rotulo, [guid]::NewGuid().ToString('N').Substring(0, 8))
        Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $Script:H.TmpBase -Force | Out-Null
    }
    # Guarda as definições reais das funções com efeito (para Use-Original).
    foreach ($f in $Script:FuncoesComEfeito) {
        $item = Get-Item -LiteralPath "function:$f" -ErrorAction SilentlyContinue
        if ($item) { $Script:H.Originais["real:$f"] = $item.ScriptBlock }
    }
    foreach ($n in $Script:GuardasBloqueio) { New-GuardaBloqueio -Nome $n }
    foreach ($n in $Script:FuncoesComEfeito) { New-GuardaBloqueio -Nome $n }
    foreach ($k in $Script:GuardasCaminho.Keys) { New-GuardaCaminho -Nome $k -Modulo $Script:GuardasCaminho[$k] }
    foreach ($k in $Script:GuardasLeitura.Keys) { New-GuardaCaminho -Nome $k -Modulo $Script:GuardasLeitura[$k] -SomenteRegistro }

    # Padrões determinísticos (independem da máquina que roda os testes).
    Set-Item -Path 'function:script:Test-Administrator' -Value { return $false }
    # 7.3.3 — o tema Azul é o PADRÃO: sem dublê, a saída conta como redirecionada (nada a pintar), como no gate;
    # o resultado não depende de a suíte rodar numa janela de console ou com a saída capturada
    Set-Item -Path 'function:script:Test-SaidaRedirecionada' -Value { return $true }
    Set-Item -Path 'function:script:Clear-Host' -Value { }
    Set-Item -Path 'function:script:Start-Sleep' -Value { Add-Chamada 'Start-Sleep' }
    Set-Item -Path 'function:script:Write-Progress' -Value { }
    Set-Item -Path 'function:script:Enter-BloqueioManutencao' -Value { Add-Chamada 'Enter-BloqueioManutencao'; return $true }
    Set-Item -Path 'function:script:Exit-BloqueioManutencao' -Value { }
    # rc4 — leituras de identidade (WTS/token): padrões FICTÍCIOS e determinísticos;
    # cada leitura é registrada (Add-Chamada 'Identidade:*') para provar cache.
    foreach ($f in @('Get-SessionIdProcessoAtual', 'Read-SessaoWts', 'Read-IdentidadeTokenAtual', 'Get-EnderecosIP', 'Start-DiagnosticoEquipamento',
                     'Start-AnaliseProblemas', 'Start-ProgramasInicializacao')) {
        $item = Get-Item -LiteralPath "function:$f" -ErrorAction SilentlyContinue
        if ($item) { $Script:H.Originais["real:$f"] = $item.ScriptBlock }
    }
    Set-Item -Path 'function:script:Get-SessionIdProcessoAtual' -Value { Add-Chamada 'Identidade:SessionId'; return 1 }
    Set-Item -Path 'function:script:Read-SessaoWts' -Value { param([int]$SessionId) Add-Chamada ('Identidade:WTS:{0}' -f $SessionId)
        [pscustomobject]@{ SessionId = $SessionId; Usuario = 'tester'; Dominio = 'PC-TESTE'; Estacao = 'Console'; EstadoConexao = 0; Protocolo = 0; Erro = $null } }
    # rc8 — endereços IP locais: padrão FICTÍCIO (faixa de documentação 192.0.2.0/24); cada leitura registra 'Rede:IP'
    Set-Item -Path 'function:script:Get-EnderecosIP' -Value { Add-Chamada 'Rede:IP'
        [pscustomobject]@{ Consultado = $true; Erro = $null; Enderecos = @([pscustomobject]@{ Endereco = '192.0.2.10'; Interface = 'Ethernet'; Gateway = $true; Apipa = $false }) } }
    Set-Item -Path 'function:script:Read-IdentidadeTokenAtual' -Value { Add-Chamada 'Identidade:Token'
        [pscustomobject]@{ Conta = 'PC-TESTE\tester'; Sid = 'S-1-5-21-9-9-9-1001'; EhSistema = $false; Representacao = $false; Erro = $null } }
    # 7.3.7 — a opção 7 também roda o diagnóstico do equipamento: por padrão, um dublê INERTE (não lê nada, não grava o
    # estado; registra 'Equipamento:Diagnostico'), como o Get-EnderecosIP da rc8 — as suítes que despacham a opção 7 seguem
    # sem leitura real; a suíte da 7.3.7 testa o original (Use-Original) com as leituras simuladas
    Set-Item -Path 'function:script:Start-DiagnosticoEquipamento' -Value { Add-Chamada 'Equipamento:Diagnostico'; return $null }
    # 8.0.0 — opções 17 e 18: por padrão, dublês INERTES como o da opção 7 (não leem nada, não gravam o estado nem CSV;
    # registram 'Analise:Problemas' e 'Programas:Inicializacao') — as suítes que despacham as opções seguem sem leitura
    # real; as suítes da 8.0.0 testam os originais (Use-Original) com as leituras simuladas
    Set-Item -Path 'function:script:Start-AnaliseProblemas' -Value { Add-Chamada 'Analise:Problemas'; return $null }
    Set-Item -Path 'function:script:Start-ProgramasInicializacao' -Value { Add-Chamada 'Programas:Inicializacao'; return $null }

    # O estado "guardado" de cada nome é o que acabou de ser instalado.
    foreach ($n in @($Script:GuardasBloqueio + $Script:FuncoesComEfeito + @($Script:GuardasCaminho.Keys) + @($Script:GuardasLeitura.Keys) +
                     @('Test-Administrator', 'Clear-Host', 'Start-Sleep', 'Write-Progress', 'Enter-BloqueioManutencao', 'Exit-BloqueioManutencao',
                       'Get-SessionIdProcessoAtual', 'Read-SessaoWts', 'Read-IdentidadeTokenAtual', 'Get-EnderecosIP', 'Start-DiagnosticoEquipamento',
                       'Start-AnaliseProblemas', 'Start-ProgramasInicializacao'))) {
        $Script:H.Originais[$n] = (Get-Item -LiteralPath "function:$n").ScriptBlock
    }
}

function Test-CaminhoRemocaoSandbox {
    <#
      rc3 — só autoriza REMOÇÃO RECURSIVA de uma pasta de sandbox: caminho
      absoluto, sem "..", filha DIRETA da pasta temporária do usuário (nunca a
      própria), nome "<rótulo>_<8 hex>" e que não seja link/junção.
    #>
    param([string]$Caminho)
    if (-not $Caminho -or -not [IO.Path]::IsPathRooted($Caminho)) { return $false }
    if ($Caminho -match '(^|[\\/])\.\.([\\/]|$)') { return $false }
    $full = [IO.Path]::GetFullPath($Caminho).TrimEnd('\')
    $tmp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    $pai = [IO.Path]::GetDirectoryName($full)
    if (-not $pai -or $pai.TrimEnd('\') -ine $tmp) { return $false }
    if ([IO.Path]::GetFileName($full) -notmatch '^[a-z0-9]+_[0-9a-f]{8}$') { return $false }
    if (Microsoft.PowerShell.Management\Test-Path -LiteralPath $full) {
        $i = Microsoft.PowerShell.Management\Get-Item -LiteralPath $full -Force
        if ($i.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $false }
    }
    return $true
}

function Remove-SandboxTmp {
    if ($Script:H.TmpBase -and (Microsoft.PowerShell.Management\Test-Path -LiteralPath $Script:H.TmpBase)) {
        if (-not (Test-CaminhoRemocaoSandbox -Caminho $Script:H.TmpBase)) {
            Write-Host ("SANDBOX: remoção recusada — caminho fora do padrão da sandbox: {0}" -f $Script:H.TmpBase) -ForegroundColor Red
            [void]$Script:H.Violacoes.Add([pscustomobject]@{ Nome = 'Remove-SandboxTmp'; Detalhe = "caminho recusado: $($Script:H.TmpBase)"; Caso = $null })
            return
        }
        Microsoft.PowerShell.Management\Remove-Item -LiteralPath $Script:H.TmpBase -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# rc3 — auxílio de REVISÃO de pureza (usado por Tools\Test-Pacote.ps1 e pelos
# testes). Aprovar aqui NÃO prova ausência de efeito colateral: é uma lista
# revisada do que as funções puras podem usar; qualquer coisa fora dela
# (comando, .NET estático, método de instância, invocação dinâmica, variável
# de host/estado global, tipo de Registro/WMI/processo/serviço) é apontada
# para revisão humana.
$Script:PurezaEstaticosPermitidos = @('math::*', 'system.math::*', 'string::*', 'system.string::*', 'regex::matches', 'regex::escape', 'regex::ismatch',
    'datetime::parse', 'datetime::specifykind', 'io.path::getfilename', 'globalization.cultureinfo::invariantculture', 'double::maxvalue', 'int::maxvalue',
    'datetimekind::utc', 'char::*',
    # Refino 7.3: apenas comparador ordinal e identidade de referencia, sem I/O ou estado do host.
    'stringcomparer::ordinal', 'object::referenceequals',
    # rc6 — conversões puras de carimbos do AD (FILETIME) e de números
    'long::tryparse', 'long::maxvalue', 'globalization.numberstyles::integer', 'datetime::fromfiletimeutc', 'datetimekind::local')
$Script:PurezaMetodosPermitidos = @('add', 'substring', 'padright', 'padleft', 'tostring', 'tolocaltime', 'touniversaltime', 'tolowerinvariant', 'toupperinvariant',
    'trim', 'trimend', 'trimstart', 'contains', 'containskey', 'indexof', 'startswith', 'endswith', 'replace', 'split', 'addseconds', 'addminutes',
    'addhours', 'adddays', 'addyears', 'insert', 'equals', 'addmonths')   # rc6 — limite de meses de CALENDÁRIO
function Get-ImpurezasFuncao {
    param([Parameter(Mandatory = $true)]$Funcao, [string[]]$Permitidos = @())
    $L = 'System.Management.Automation.Language'
    $ruim = New-Object System.Collections.ArrayList
    # scriptblocks LITERAIS atribuídos na própria função podem ser invocados com &
    $ehBlocoLiteral = { param($Dir)   # lado direito "{ ... }": CommandExpressionAst direto ou pipeline de um elemento
        $ce = if ($Dir -is [System.Management.Automation.Language.CommandExpressionAst]) { $Dir }
              elseif ($Dir -is [System.Management.Automation.Language.PipelineAst] -and $Dir.PipelineElements.Count -eq 1) { $Dir.PipelineElements[0] } else { $null }
        return ($ce -is [System.Management.Automation.Language.CommandExpressionAst] -and $ce.Expression -is [System.Management.Automation.Language.ScriptBlockExpressionAst]) }
    $locais = @($Funcao.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true) | Where-Object {
        $_.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and (& $ehBlocoLiteral $_.Right) } | ForEach-Object { $_.Left.VariablePath.UserPath.ToLowerInvariant() })
    foreach ($c in $Funcao.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $nm = $c.GetCommandName()
        if (-not $nm) {
            $e0 = $c.CommandElements[0]
            if ($c.InvocationOperator -eq 'Ampersand' -and $e0 -is [System.Management.Automation.Language.VariableExpressionAst] -and ($locais -contains $e0.VariablePath.UserPath.ToLowerInvariant())) { continue }
            [void]$ruim.Add("invocação dinâmica: $($c.Extent.Text)"); continue
        }
        if ($nm.Contains('\')) { [void]$ruim.Add("comando qualificado por módulo: $nm"); continue }
        if ($Permitidos -notcontains $nm) { [void]$ruim.Add("comando: $nm") }
    }
    foreach ($m in $Funcao.FindAll({ param($n) $n -is [System.Management.Automation.Language.MemberExpressionAst] }, $true)) {
        $membro = "$($m.Member)".Trim("'", '"').ToLowerInvariant()
        if ($m.Static) {
            $tipo = if ($m.Expression -is [System.Management.Automation.Language.TypeExpressionAst]) { $m.Expression.TypeName.FullName.ToLowerInvariant() } else { '?' }
            if (($Script:PurezaEstaticosPermitidos -notcontains "${tipo}::$membro") -and ($Script:PurezaEstaticosPermitidos -notcontains "${tipo}::*")) { [void]$ruim.Add("estático .NET: [$tipo]::$membro") }
        } elseif ($m -is [System.Management.Automation.Language.InvokeMemberExpressionAst]) {
            if ($Script:PurezaMetodosPermitidos -notcontains $membro) { [void]$ruim.Add("método: .$membro()") }
        }
    }
    foreach ($v in $Funcao.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] }, $true)) {
        if ("$($v.VariablePath.UserPath)" -match '^(?i)(host|executioncontext|pscmdlet|script:(Estado|Config|Ambiente|Modulos|ModulosDetalhe|Stats))$') { [void]$ruim.Add("variável: `$$($v.VariablePath.UserPath)") }
    }
    foreach ($t in $Funcao.FindAll({ param($n) $n -is [System.Management.Automation.Language.TypeExpressionAst] -or $n -is [System.Management.Automation.Language.TypeConstraintAst] }, $true)) {
        if ($t.TypeName.FullName -match '(?i)Registry|ManagementObject|Diagnostics\.Process|ServiceController|Win32') { [void]$ruim.Add("tipo: [$($t.TypeName.FullName)]") }
    }
    return @($ruim | Select-Object -Unique)
}

function New-MedicaoDesvioTeste {
    <#
      rc4 — medição de desvio SIMULADA no contrato da rc4: N amostras, cada uma
      vinculada ao relógio de parede (Get-RelogioParedeUtc) e ao monotônico
      (Get-SegundosMonotonicos) SIMULADOS no instante da chamada. Sem avanço
      de tempo entre as leituras, a cadeia é contínua. Para simular salto,
      monte AmostrasDetalhe à mão.
    #>
    param([double]$Desvio = 0.0, [string]$Servidor = 'ntp.exemplo', [int]$N = 3)
    $p = Get-RelogioParedeUtc; $m = Get-SegundosMonotonicos
    $det = @(for ($k = 1; $k -le $N; $k++) { [pscustomobject]@{ Indice = $k; DesvioSeg = $Desvio; ParedeAntesUtc = $p; MonoAntes = [double]$m; ParedeDepoisUtc = $p; MonoDepois = [double]$m } })
    return [pscustomobject]@{ Medido = $true; DesvioSegundos = $Desvio; Servidor = $Servidor; Amostras = $N; AmostrasDetalhe = $det; Erro = $null }
}
function Set-EvidenciaTemporalTeste {
    <#
      rc3 — para casos que NÃO testam o relógio: evidência temporal vigente e
      COERENTE (âncora validada = -Utc, desta execução, sem expiração) com
      relógio monotônico fixo, de modo que "agora" = -Utc exatamente.
      Desde a rc3, evidência "aceita" sem âncora coerente não é vigente
      (fail-closed); as suítes antigas marcavam só os indicadores de estado.
    #>
    param([Parameter(Mandatory = $true)][datetime]$Utc, [double]$Seg = 1000.0)
    $Script:TesteMonotonicoFixo = $Seg
    Set-Mock 'Get-SegundosMonotonicos' { return $Script:TesteMonotonicoFixo }
    $Script:ReferenciaTempo = [pscustomobject]@{ Utc = $Utc; Seg = $Seg; Origem = 'Teste'; RunId = $Script:Estado.RunId; ValidoAteSeg = [double]::MaxValue; DesvioSeg = $null; Servidor = $null }
    $Script:Estado.ReferenciaTemporalConfiavel = $true; $Script:Estado.MotivoReferenciaTemporal = '[TESTE] evidência temporal simulada'
    $Script:Estado.ReferenciaTemporalValidaAteSeg = [double]::MaxValue
}

# ---------------------------------------------------------------------------
# Mocks
# ---------------------------------------------------------------------------
function Set-Mock {
    <# Substitui um comando/função por um corpo simulado (escopo da suíte). #>
    param([Parameter(Mandatory = $true)][string]$Nome, [Parameter(Mandatory = $true)][scriptblock]$Corpo)
    if (-not $Script:H.Originais.ContainsKey($Nome)) {
        $item = Get-Item -LiteralPath "function:$Nome" -ErrorAction SilentlyContinue
        $Script:H.Originais[$Nome] = if ($item) { $item.ScriptBlock } else { $null }
    }
    Set-Item -Path "function:script:$Nome" -Value $Corpo
    $Script:H.Mockados[$Nome] = $true
}

function Reset-Mock {
    <# Restaura a guarda (ou a definição anterior). Nunca apaga a função real. #>
    param([Parameter(Mandatory = $true)][string]$Nome)
    if ($Script:H.Originais.ContainsKey($Nome) -and $null -ne $Script:H.Originais[$Nome]) {
        Set-Item -Path "function:script:$Nome" -Value $Script:H.Originais[$Nome]
    } elseif ($Script:H.Originais.ContainsKey($Nome)) {
        Microsoft.PowerShell.Management\Remove-Item -LiteralPath "function:$Nome" -ErrorAction SilentlyContinue
    }
    [void]$Script:H.Mockados.Remove($Nome)
}

function Reset-TodosMocks { foreach ($n in @($Script:H.Mockados.Keys)) { Reset-Mock $n } }

function Use-Original {
    <# Reinstala a definição REAL de uma função com efeito do script (uso consciente). #>
    param([Parameter(Mandatory = $true)][string]$Nome)
    $sb = $Script:H.Originais["real:$Nome"]
    if (-not $sb) { throw "Use-Original: '$Nome' não tem definição real registrada." }
    Set-Mock -Nome $Nome -Corpo $sb
}

function New-JunctionSandbox {
    <#
      Cria uma junction de TESTE com o cmd.exe do sistema, somente quando o
      vínculo e o destino estão dentro da pasta da sandbox (não exige
      elevação). Retorna $true se o vínculo existir depois.
    #>
    param([Parameter(Mandatory = $true)][string]$Link, [Parameter(Mandatory = $true)][string]$Destino)
    foreach ($c in @($Link, $Destino)) {
        if (-not (Test-CaminhoPermitidoSandbox $c)) { throw "New-JunctionSandbox: caminho fora da sandbox: $c" }
    }
    $cmd = Join-Path $env:SystemRoot 'System32\cmd.exe'
    $null = & $cmd /d /c mklink /J "$Link" "$Destino" 2>&1
    return [bool](Microsoft.PowerShell.Management\Test-Path -LiteralPath $Link)
}

function Add-Chamada { param([string]$Texto) [void]$Script:Chamadas.Add($Texto) }
function Get-Chamadas { param([string]$Padrao = '*') return @($Script:Chamadas | Where-Object { $_ -like $Padrao }).Count }
function Clear-Chamadas { $Script:Chamadas.Clear() }

# ---------------------------------------------------------------------------
# 3. Caso estrito
# ---------------------------------------------------------------------------
function Test-Caso {
    param(
        [Parameter(Mandatory = $true)][string]$Nome,
        [Parameter(Mandatory = $true)][scriptblock]$Bloco,
        [string]$Id = '',
        [ValidateSet('Unitario', 'Reproducao', 'Positivo', 'Regressao', 'Contrato')][string]$Tipo = 'Unitario',
        # Autoteste da sandbox: o caso PRECISA provocar ao menos uma violação;
        # as violações esperadas são descartadas depois.
        [switch]$EsperaViolacao,
        # 7.7 — devolve o registro do caso (as suítes em Pester afirmam sobre ele: Assert-CasoPester)
        [switch]$PassThru
    )
    $Script:H.CasoAtual = $Nome
    $antes = $Script:H.Violacoes.Count
    $status = 'FAIL'; $detalhe = ''
    try {
        $r = @(& $Bloco)
        if ($r.Count -ne 1 -or $r[0] -isnot [bool]) {
            $desc = ($r | ForEach-Object { if ($null -eq $_) { '<null>' } else { $_.GetType().Name } }) -join ','
            $detalhe = "resultado não é um booleano único ($($r.Count) item(ns): $desc)"
        } elseif ($r[0]) { $status = 'PASS' } else { $detalhe = 'condição falsa' }
    } catch { $detalhe = "exceção: $($_.Exception.Message)" }

    $novas = @($Script:H.Violacoes | Select-Object -Skip $antes)
    if ($EsperaViolacao) {
        if ($novas.Count -eq 0) { $status = 'FAIL'; $detalhe = 'nenhuma violação da sandbox ocorreu (esperada)' + $(if ($detalhe) { " | $detalhe" } else { '' }) }
        while ($Script:H.Violacoes.Count -gt $antes) { $Script:H.Violacoes.RemoveAt($Script:H.Violacoes.Count - 1) }
        $novas = @()
    }
    if ($novas.Count -gt 0) {
        $status = 'FAIL'
        $detalhe = ('dependência NÃO simulada: {0}' -f (($novas | Select-Object -First 3 | ForEach-Object { "$($_.Nome)($($_.Detalhe))" }) -join '; ')) + $(if ($detalhe) { " | $detalhe" } else { '' })
    }
    if ($status -eq 'PASS') { $Script:H.Passou++ } else { $Script:H.Falhou++ }
    $registro = [pscustomobject]@{ Suite = $Script:H.Suite; Id = $Id; Tipo = $Tipo; Nome = $Nome; Resultado = $status; Detalhe = $detalhe }
    [void]$Script:H.Resultados.Add($registro)
    $pref = if ($Id) { "[$Id] " } else { '' }
    if ($status -eq 'PASS') { if ($Script:H.Detalhado) { Write-Host "PASS  $pref$Nome" -ForegroundColor Green } }
    else { Write-Host ("FAIL  {0}{1} — {2}" -f $pref, $Nome, $detalhe) -ForegroundColor Red }
    $Script:H.CasoAtual = $null
    if ($PassThru) { return $registro }
}

function Get-RotuloCasoPester {
    <# 7.7 — nome do It no Pester: "[Id] Nome" (o mesmo Id do contrato de casos). #>
    param([string]$Id, [string]$Nome)
    if ($Id) { return ("[{0}] {1}" -f $Id, $Nome) }
    return $Nome
}

function Assert-CasoPester {
    <#
      7.7 — asserção do It (Pester 3.4.0) sobre o REGISTRO do caso: o caso passou
      (condição booleana verdadeira E nenhuma dependência não simulada). Falha =>
      exceção com o detalhe do harness (aparece no Pester e no relatório NUnit).
    #>
    param($Caso)
    if (-not $Caso) { throw 'caso sem registro (Test-Caso -PassThru não devolveu nada)' }
    if ($Caso.Resultado -ne 'PASS') { throw ("{0}" -f $Caso.Detalhe) }
    $Caso.Resultado | Should Be 'PASS'
}

function Test-ReleaseAtualDesde {
    <#
      7.3.4 — contrato POR RELEASE nas suítes antigas: o release ATUAL da árvore testada
      (Tools\linhagem-release.json ao lado de -ScriptPath) é -Id ou um descendente estrito dele?
      Sem manifesto legível, ou sem -Id no manifesto: $false — vale o contrato antigo da suíte, que
      assim continua válida contra o release dela (controle negativo). Mesmo critério que a 7.3.3
      usou para o padrão do tema (Revisao732 V5/A2). Só lê; o resultado fica em cache por árvore.
    #>
    param([Parameter(Mandatory = $true)][string]$ScriptPath, [Parameter(Mandatory = $true)][string]$Id)
    if (-not $Script:H.Contains('ReleaseDesde')) { $Script:H.ReleaseDesde = @{} }
    $raizR = Split-Path -Parent ([IO.Path]::GetFullPath($ScriptPath))
    $chave = '{0}|{1}' -f $raizR, $Id
    if ($Script:H.ReleaseDesde.ContainsKey($chave)) { return $Script:H.ReleaseDesde[$chave] }
    $r = $false
    try {
        if (-not (Get-Command -Name Get-ManifestoLinhagem -CommandType Function -ErrorAction SilentlyContinue)) {
            . (Join-Path (Split-Path -Parent $PSScriptRoot) 'Tools\LinhagemRelease.ps1')
        }
        $m = Get-ManifestoLinhagem $raizR
        if ($m -and @($m.Releases | Where-Object { $_.Id -ceq $Id }).Count -eq 1) {
            $r = [bool](("$($m.Atual.Id)" -ceq $Id) -or (Test-AncestralidadeRelease $m "$($m.Atual.Id)" $Id -Estrita))
        }
    } catch { $r = $false }
    $Script:H.ReleaseDesde[$chave] = $r
    return $r
}

# 7.3.6 — o contrato público que CRESCE por release, num lugar só: cada suíte antiga compara com o contrato da versão
# dela MAIS o que os releases seguintes acrescentaram (opções do menu Técnico, chaves de configuração, partes do módulo e
# grupos do menu), decidido pelo release da árvore TESTADA, como Test-ReleaseAtualDesde. Nada aqui afrouxa um contrato:
# o acréscimo é exato (números, nomes e posição), e contra o release da própria suíte nada é acrescentado.
# 7.3.7 — EsquemaSnapshot: o esquema do snapshot/JSON que o release passou a gravar ($null = não mudou); o mais novo vale.
$Script:AcrescimosPorRelease = @(
    [pscustomobject]@{ Id = '7.3.6-rede-impressao'; Opcoes = @(15, 16); Grupos = @('Rede e impressão')
        Chaves = @('TestarConectividadeExterna', 'AlvosConectividade', 'TimeoutConectividadeSegundos', 'MinutosTrabalhoTravado')
        Partes = @('25-Rede.ps1', '25b-Rede-Acoes-Tela.ps1', '26-Impressao.ps1', '26b-Impressao-Acoes.ps1'); EsquemaSnapshot = $null }
    # 7.3.7 — diagnósticos só de leitura na opção 7: nenhuma opção, grupo ou chave nova; três partes depois da 26b; o
    # snapshot passa ao esquema 6 só com o acréscimo Equipamento (Revisao737 S1 confere a lista exata dos campos)
    [pscustomobject]@{ Id = '7.3.7-diagnosticos-leitura'; Opcoes = @(); Grupos = @(); Chaves = @()
        Partes = @('27-Equipamento-Leituras.ps1', '27b-Equipamento-Decisoes.ps1', '27c-Equipamento-Tela-Relatorio.ps1'); EsquemaSnapshot = 6 }
    # 8.0.0 — atendimento do analista: opções 17 (Análise de problemas), 18 (Programas e inicialização) e 19 (Atendimento)
    # no grupo novo "Atendimento" (coluna 1, antes de "Configuração"); nenhuma chave nova (71); 21 partes depois da 27c, na
    # ordem de carga — o painel do HTML (20c), as três da análise, a dos programas, a do atendimento, a da saúde e do guia e
    # as 14 da DIVISÃO por tamanho (só funções movidas ou divididas); o snapshot passa ao esquema 7 só com acréscimos
    # (Saude, Analise, Programas e Atendimento)
    [pscustomobject]@{ Id = '8.0.0-analista-suporte'; Opcoes = @(17, 18, 19); Grupos = @('Atendimento'); Chaves = @()
        Partes = @('20c-Relatorio-Painel.ps1', '28-Analise-Leituras.ps1', '28b-Analise-Decisoes.ps1', '28c-Analise-Tela-Relatorio.ps1',
            '29-Programas-Inicializacao.ps1', '29b-Atendimento.ps1', '30-Saude-Guia.ps1', '03b-Execucao-Status.ps1', '03c-Tema-Cores.ps1',
            '08b-Navegadores-Execucao.ps1', '09b-Perfis-Regras.ps1', '10i-Politica-AD9Meses-Evidencias.ps1', '10j-Decisao-Unica-Tela.ps1',
            '11b-Diagnostico-UEFI.ps1', '12b-Referencia-Temporal.ps1', '13b-Servicing-Sistema.ps1', '23b-Selecao-SemBackup-Tela.ps1',
            '27d-Equipamento-WindowsUpdate.ps1', '25c-Rede-Interpretacao.ps1', '14h-Tela-Painel-Seguranca.ps1', '20d-Relatorio-Html.ps1')
        EsquemaSnapshot = 7 }
)
function Get-AcrescimosContrato {
    <# 7.3.6 — o que os releases da árvore de -ScriptPath acrescentaram ao contrato público (só os que ela é ou de que descende). #>
    param([Parameter(Mandatory = $true)][string]$ScriptPath)
    $r = [ordered]@{ Opcoes = @(); Chaves = @(); Partes = @(); Grupos = @(); EsquemaSnapshot = $null }
    foreach ($a in $Script:AcrescimosPorRelease) {
        if (-not (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id $a.Id)) { continue }
        $r.Opcoes += @($a.Opcoes); $r.Chaves += @($a.Chaves); $r.Partes += @($a.Partes); $r.Grupos += @($a.Grupos)
        if ($null -ne $a.EsquemaSnapshot) { $r.EsquemaSnapshot = [int]$a.EsquemaSnapshot }
    }
    return [pscustomobject]$r
}
function Get-OpcoesMenuContrato {
    <# 7.3.6 — opções do menu Técnico que a tela deve mostrar: 0–14 (desde a rc1) MAIS as acrescentadas, em ordem numérica. #>
    param([Parameter(Mandatory = $true)][string]$ScriptPath)
    return @(@(@(0..14) + @((Get-AcrescimosContrato -ScriptPath $ScriptPath).Opcoes)) | ForEach-Object { [int]$_ } | Sort-Object -Unique)
}

function Set-ExecucaoSuite {
    <#
      rc6 — declara os grupos da suíte e os que esta execução pediu (-Grupos).
      Execução com grupos a menos é PARCIAL (Execucao.Completa=false) e não
      aprova o release. Suítes sem grupos não precisam chamar.
    #>
    param([string[]]$Disponiveis = @(), [string[]]$Solicitados = @())
    $Script:H.GruposDisponiveis = @($Disponiveis)
    $Script:H.GruposSolicitados = @($Solicitados)
}

function Write-ResumoSuite {
    <# Imprime o resumo e grava os resultados em JSON (opcional). Retorna o código de saída. rc3: -Extra acrescenta metadados (ex.: sementes). #>
    param([string]$ArquivoResultado, [hashtable]$Extra = @{})
    # Violação FORA de um caso (código de preparação da suíte) também reprova:
    # uma dependência real escondida no setup não pode passar em silêncio.
    $fora = @($Script:H.Violacoes | Where-Object { -not $_.Caso })
    foreach ($v in $fora) {
        $Script:H.Falhou++
        [void]$Script:H.Resultados.Add([pscustomobject]@{ Suite = $Script:H.Suite; Id = ''; Tipo = 'Contrato'; Nome = 'Violação da sandbox fora de caso'; Resultado = 'FAIL'; Detalhe = "$($v.Nome)($($v.Detalhe))" })
        Write-Host ("FAIL  Violação da sandbox FORA de caso — {0}({1})" -f $v.Nome, $v.Detalhe) -ForegroundColor Red
    }
    $total = $Script:H.Passou + $Script:H.Falhou
    Write-Host ''
    Write-Host ('RESULTADO [{0}]: {1} PASS | {2} FAIL | total {3} | importação: {4} | PowerShell {5} ({6})' -f `
        $Script:H.Suite, $Script:H.Passou, $Script:H.Falhou, $total, $Script:H.Modo, $PSVersionTable.PSVersion,
        $(if ($PSVersionTable.PSEdition) { $PSVersionTable.PSEdition } else { 'Desktop' })) -ForegroundColor $(if ($Script:H.Falhou -eq 0) { 'Green' } else { 'Red' })
    if ($Script:H.Violacoes.Count -gt 0) {
        Write-Host ("Violações da sandbox registradas: {0} (cada uma reprovou o caso em que ocorreu)" -f $Script:H.Violacoes.Count) -ForegroundColor Yellow
    }
    if ($ArquivoResultado) {
        # Só o NOME do arquivo testado e o SHA-256 (sem caminho local nem usuário).
        $hashScript = $null
        if ($Script:H.Script -and (Microsoft.PowerShell.Management\Test-Path -LiteralPath $Script:H.Script)) { $hashScript = Get-HashCodigo -Caminho $Script:H.Script }   # 7.6 — hash do CÓDIGO (entrada + módulo)
        $obj = [ordered]@{
            Suite = $Script:H.Suite; Script = $(if ($Script:H.Script) { Split-Path $Script:H.Script -Leaf } else { $null }); ScriptSha256 = $hashScript
            DataUtc = [DateTime]::UtcNow.ToString('o'); SO = [Environment]::OSVersion.VersionString; Importacao = $Script:H.Modo
            PowerShell = "$($PSVersionTable.PSVersion)"; Edicao = $(if ($PSVersionTable.PSEdition) { $PSVersionTable.PSEdition } else { 'Desktop' })
            Passou = $Script:H.Passou; Falhou = $Script:H.Falhou; Total = $total
        }
        foreach ($k in @($Extra.Keys)) { $obj[$k] = $Extra[$k] }
        $disp = @($Script:H.GruposDisponiveis); $solic = @($Script:H.GruposSolicitados)
        $obj.Execucao = [ordered]@{
            Completa = [bool](@($disp | Where-Object { $solic -cnotcontains $_ }).Count -eq 0)
            GruposDisponiveis = $disp; GruposSolicitados = $solic
        }
        $obj.Casos = @($Script:H.Resultados)
        try { $obj | ConvertTo-Json -Depth 5 | Microsoft.PowerShell.Management\Set-Content -LiteralPath $ArquivoResultado -Encoding UTF8 -ErrorAction Stop }
        catch {
            # 8.0.0 (B6): o gate lê esse arquivo — resultado que não foi gravado REPROVA a suíte (antes passava em silêncio)
            Write-Host ('FAIL  resultado NÃO gravado em {0}: {1}' -f (Split-Path $ArquivoResultado -Leaf), $_.Exception.Message) -ForegroundColor Red
            return 1
        }
    }
    if ($Script:H.Falhou -gt 0) { return 1 }
    return 0
}
