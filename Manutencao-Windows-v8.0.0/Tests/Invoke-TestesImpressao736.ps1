#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.3.6 — parte IMPRESSÃO (opção [16] do menu Técnico): Privado\26-Impressao.ps1 (coleta e decisões
    puras), Privado\26b-Impressao-Acoes.ps1 (efeitos, ações e telas) e o laço do submenu na 14e-Menus. Portátil: só dublês, AST e uma
    pasta de spool FALSA dentro da sandbox — nenhum serviço, impressora, trabalho de impressão ou Registro reais.

.DESCRIPTION
    Grupos (suíte própria, Impressao736, ao lado de Rede736 e Revisao736):
      I  impressão: tabelas de PrinterStatus/JobStatus, tipo de porta, trabalhos travados nos limites, validação da
         pasta da fila, coleta com dublês (nome do documento e dono do trabalho NUNCA lidos; conexões de rede não lidas;
         pasta de rede nunca sondada), modelo e resultados; remoção dos travados (modos sem nenhuma chamada com efeito,
         LIMPAR <n> exato, errado ou EOF = IGNORADO, PARCIAL, em exclusão, nada travado, consulta que falha); reinício do
         Spooler com máquina de estados (Get-Service/Stop-Service/Start-Service) e pasta falsa (.SHD, .SPL, .TMP e
         subpasta): só .SHD/.SPL somem, prazo esgotado (NADA apagado, dependentes religados), serviço que não volta,
         dependentes parados na ordem e religados na inversa, compartilhadas, SPOOLER exato, recusas (desativado, em
         transição, pasta fora/inexistente/não lida, junção na pasta ou num ancestral), arquivo que não sai; renderizadores
         (largura <= L-1); submenu (1, 2, 3, 0, '', EOF, inválido); diagnóstico; estrutura, pureza e guardas do Harness;
      T  privacidade/telemetria: os módulos da impressão sem nome de impressora em Evidencias/Motivo/Resultado e em
         AVISO/ERRO (também pelo Write-Log REAL, em $Script:Mensagens); documento e dono em lugar nenhum;
      C  configuração: MinutosTrabalhoTravado no esquema, no config.json (carga real), no config.schema.json (gerado),
         na validação e na degradação.
    Revisão (revisor cético da 7.3.6): I29–I31 e I38 reproduzem os defeitos R1–R4 (corrigidos); I32–I37, I39–I41, T3 e a
    conferência a mais do I23 matam os mutantes que a suíte deixava vivos (M3/M4, M5/M6, M20, M15, M9/M9b/M36, M30, M34,
    M39, M37 e M38) — NOTAS-INTEGRACAO.md, seção "Revisão".
    Tipos: Reproducao, Positivo, Regressao, Contrato. Exige %TEMP% sem nomes curtos 8.3 ("~1"): a pasta de spool falsa
    fica na sandbox e a validação recusa nomes curtos.

.EXAMPLE
    .\Invoke-TestesImpressao736.ps1
    .\Invoke-TestesImpressao736.ps1 -Grupos I -Detalhado
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('I', 'T', 'C'),
    [switch]$Detalhado
)

$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Impressao736'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('I', 'T', 'C') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw736impressao'
. (Join-Path $raizTestes 'TelaObjetos.ps1')
Write-Host ("Script: {0} | importação: {1} ({2} definições) | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $plano.Definicoes, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false; $Modo = 'Interativo'
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $RelatorioHtml = $false; $LogPath = $null; $ConfigPath = $null
$Script:WriteLogRealT = ${function:Write-Log}   # o Write-Log REAL (T2: o que vai para $Script:Mensagens = JSON/telemetria)
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
$raiz = Split-Path -Parent $ScriptPath
$Script:PrivT = Join-Path $raiz 'Modulo\ManutencaoWindows\Privado'

# ---------------------------------------------------------------------------
# Infraestrutura (fixturas FICTÍCIAS; nomes "SECRETOS" para a verificação de privacidade)
# ---------------------------------------------------------------------------
$Script:AgoraT = [datetime]::SpecifyKind([datetime]'2026-12-03T12:00:00', 'Utc')
$Script:RaizPadraoT = Join-Path $Script:H.TmpBase 'Windows'
$Script:RaizT = $Script:RaizPadraoT
$Script:FilaT = Join-Path $Script:RaizT 'System32\spool\PRINTERS'
$Script:ImpA = 'IMPRESSORA-SECRETA-HP'; $Script:ImpB = 'IMPRESSORA-SECRETA-EPSON'; $Script:ImpC = 'IMPRESSORA-SECRETA-REDE'; $Script:ImpD = 'IMPRESSORA-SECRETA-PDF'
$Script:ModImp = @('Impressão (diagnóstico)', 'Impressão (trabalhos travados)', 'Impressão (Spooler)')
$Script:PurasImpT = @('ConvertTo-NomesStatusImpressao', 'ConvertTo-StatusImpressora', 'ConvertTo-StatusTrabalho', 'Get-TipoPortaImpressora', 'Get-TrabalhosTravados',
    'Get-ValidacaoPastaSpool', 'ConvertTo-EstadoImpressao', 'Get-ResultadoRemocaoTrabalhos', 'Get-ResultadoReinicioSpooler', 'Add-LinhasMenuImpressao',
    'Add-LinhasEstadoImpressao', 'Add-LinhasPlanoImpressao')

function Test-TudoT { param([System.Collections.IDictionary]$Partes, [string]$Diag = '')
    $ruins = @($Partes.Keys | Where-Object { -not $Partes[$_] })
    if ($ruins.Count) { Write-Host ('      falhou: {0}{1}' -f ($ruins -join ', '), $(if ($Diag) { ' | ' + $Diag } else { '' })) -ForegroundColor Yellow }
    return ($ruins.Count -eq 0) }
# texto de cada linha pelos SEGMENTOS (Get-TextosSegmentos, TelaObjetos.ps1), nunca -join de .T
function Get-LinhasTextoT { param($Linhas) @(@($Linhas) | ForEach-Object { (Get-TextosSegmentos $_) -join '' }) }
function Get-TextoCorridoT { param($Linhas) ((@(Get-LinhasTextoT $Linhas) -join ' ') -replace '\s+', ' ') }
function Get-TextoTelasT { @(foreach ($t in @($Script:TelasT)) { Get-LinhasTextoT $t }) }
function Get-StatusT { param([string]$Nome) $d = $Script:ModulosDetalhe[$Nome]; if ($d) { [pscustomobject]$d } else { $null } }
function Test-LogT { param([string]$Padrao, [string]$Nivel = '') @($Script:Log | Where-Object { $_ -match $Padrao -and (-not $Nivel -or $_.StartsWith("[$Nivel]")) }).Count -gt 0 }
function Get-LargasT { param($Linhas, [int]$L) @(@($Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($L - 1) }).Count }

function Set-RespostasT { param([object[]]$R = @())
    $Script:FilaR = New-Object System.Collections.Queue; foreach ($x in @($R)) { $Script:FilaR.Enqueue($x) }
    $Script:LeiturasT = 0
    Set-Mock 'Read-Host' { param($Prompt) $Script:LeiturasT++; Add-Chamada ('Pergunta:{0}' -f $Prompt); if ($Script:LeiturasT -gt 40) { throw 'LACO: perguntas demais' }
        if ($Script:FilaR.Count) { return $Script:FilaR.Dequeue() }; return $null } }   # fila vazia = fim da entrada (EOF): cancela

function Reset-CenarioI {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear()
    $Script:Config = Get-DefaultConfig
    $Script:Ambiente = [pscustomobject]@{ Administrador = $true; Computador = 'PC-TESTE' }
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false; $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.ConfigDegradada = $false
    $Script:Estado.LogFile = $null; $Script:Estado.ModulosSolicitados = $null
    $Script:Modulos.Clear(); $Script:ModulosDetalhe.Clear(); $Script:Mensagens = @{ Erros = @(); Avisos = @() }
    $Script:NaoPausar = $false; $Script:Silencioso = $false   # operador presente
    $Script:RelogioFixoUtc = $Script:AgoraT
    $Script:RaizT = $Script:RaizPadraoT
    $Script:TelasT = New-Object System.Collections.ArrayList; $Script:OrdemT = New-Object System.Collections.ArrayList
    Set-Mock 'Write-LinhasTela' { param($Linhas) [void]$Script:TelasT.Add(@($Linhas)) }
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 120; Altura = 40 } }
    Set-RespostasT @()
}

function New-ImpressoraT { param([string]$Nome, [string]$Tipo = 'Local', [string]$Porta = 'IP_10.0.0.5', [string]$Status = 'Normal', $Fila = $null, [bool]$Compartilhada = $false, [string]$Driver = 'Driver Genérico PCL6')
    [pscustomobject]@{ Name = $Nome; Type = $Tipo; PortName = $Porta; DriverName = $Driver; PrinterStatus = $Status; JobCount = $Fila; Shared = $Compartilhada } }
# trabalho FICTÍCIO: ler DocumentName ou UserName registra violação da sandbox (o caso reprova)
function New-TrabalhoT { param([int]$Id, [string]$Status = 'Normal', $IdadeMin = 1)
    $env0 = if ($null -ne $IdadeMin) { $Script:AgoraT.AddMinutes(-[double]$IdadeMin) } else { $null }
    $j = [pscustomobject]@{ Id = $Id; JobStatus = $Status; SubmittedTime = $env0; Removido = $false }
    $j | Add-Member -MemberType ScriptProperty -Name DocumentName -Value { Register-Violacao 'Privacidade' 'DocumentName lido'; 'DOC-SIGILOSO.pdf' }
    $j | Add-Member -MemberType ScriptProperty -Name UserName -Value { Register-Violacao 'Privacidade' 'UserName lido'; 'dono.secreto' }
    $j }

function Set-CenarioImpressaoT {
    param([object[]]$Impressoras = @(), [hashtable]$Trabalhos = @{}, $Registro = 'Ausente', [switch]$FalhaImpressoras, [string[]]$FilasFalha = @(), [string[]]$RemocaoFalha = @(),
          [string[]]$RemocaoPendente = @())
    $Script:ImpT = @($Impressoras); $Script:JobsT = $Trabalhos; $Script:RegT = $Registro; $Script:ImpFalhaT = [bool]$FalhaImpressoras
    $Script:FilasFalhaT = @($FilasFalha); $Script:RemFalhaT = @($RemocaoFalha); $Script:RemPendT = @($RemocaoPendente)
    Use-Original 'Read-EstadoImpressao'
    Set-Mock 'Get-RaizSistemaWindows' { $Script:RaizT }
    Set-Mock 'Get-Printer' { [CmdletBinding()] param() Add-Chamada 'Get-Printer'; if ($Script:ImpFalhaT) { throw 'o spooler não está acessível (simulado)' }; @($Script:ImpT) }
    Set-Mock 'Get-PrintJob' { [CmdletBinding()] param([string]$PrinterName) Add-Chamada ('Get-PrintJob:{0}' -f $PrinterName)
        if ($Script:FilasFalhaT -contains $PrinterName) { throw 'fila inacessível (simulado)' }
        @(@($Script:JobsT[$PrinterName]) | Where-Object { $_ -and -not $_.Removido }) }
    Set-Mock 'Remove-PrintJob' { [CmdletBinding()] param([string]$PrinterName, $ID) Add-Chamada ('Remove-PrintJob:{0}:{1}' -f $PrinterName, $ID); [void]$Script:OrdemT.Add(('RemoveJob:{0}:{1}' -f $PrinterName, $ID))
        $chave = '{0}:{1}' -f $PrinterName, $ID
        if ($Script:RemFalhaT -contains $chave) { throw 'trabalho em uso (simulado)' }
        foreach ($j in @($Script:JobsT[$PrinterName])) { if ($j -and "$($j.Id)" -eq "$ID") { if ($Script:RemPendT -contains $chave) { $j.JobStatus = 'Error, Deleting' } else { $j.Removido = $true } } } }
    Set-Mock 'Get-ItemProperty' { [CmdletBinding()] param([string]$LiteralPath, [string[]]$Name, [string]$Path)
        Add-Chamada ('GIP:{0}' -f $LiteralPath)
        if ($LiteralPath -ne 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Printers') { throw ('chave inesperada: {0}' -f $LiteralPath) }
        if ($Script:RegT -eq 'Falha') { throw (New-Object System.UnauthorizedAccessException 'acesso negado (simulado)') }
        if ($Script:RegT -eq 'Ausente') { return [pscustomobject]@{ BeepEnabled = 0 } }
        [pscustomobject]@{ DefaultSpoolDirectory = $Script:RegT } }
}

# máquina de estados dos serviços: nome -> Status, StartType, Deps (dependentes, na ordem do Windows = a de parada),
# PararEm (leituras em StopPending), NaoPara ('' | 'Ignora' = continua em execução | 'Pendente' = fica parando),
# NaoInicia, FalhaStop, FalhaGet. Stop-Service sem -NoWait, com -Force ou com dependente em execução LANÇA; Start-Service
# de um serviço cuja dependência não está em execução LANÇA (o religamento fora de ordem reprova)
function Set-ServicosT { param([hashtable]$Def)
    $Script:SvcT = @{}
    foreach ($k in @($Def.Keys)) { $d = $Def[$k]
        $Script:SvcT[$k] = @{ Status = "$($d.Status)"; StartType = $(if ($d.StartType) { "$($d.StartType)" } else { 'Automatic' }); Deps = @(@($d.Deps) | Where-Object { $_ })
            PararEm = $(if ($null -ne $d.PararEm) { [int]$d.PararEm } else { 1 }); Polls = 0; NaoPara = "$($d.NaoPara)"; NaoInicia = [bool]$d.NaoInicia; FalhaStop = [bool]$d.FalhaStop; FalhaGet = [bool]$d.FalhaGet } }
    Set-Mock 'Get-Service' { [CmdletBinding()] param([string]$Name)
        Add-Chamada ('Get-Service:{0}' -f $Name)
        $s = $Script:SvcT[$Name]; if (-not $s) { throw ('serviço inexistente: {0}' -f $Name) }
        if ($s.FalhaGet) { throw (New-Object System.UnauthorizedAccessException 'acesso negado (simulado)') }
        if ($s.Status -eq 'StopPending' -and $s.NaoPara -ne 'Pendente') { if ($s.Polls -le 0) { $s.Status = 'Stopped' } else { $s.Polls-- } }
        $deps = @(foreach ($d in @($s.Deps)) { [pscustomobject]@{ Name = $d; Status = $Script:SvcT[$d].Status } })
        [pscustomobject]@{ Name = $Name; Status = $s.Status; StartType = $s.StartType; DependentServices = $deps } }
    Set-Mock 'Stop-Service' { [CmdletBinding()] param([string]$Name, [switch]$NoWait, [switch]$Force)
        Add-Chamada ('Stop-Service:{0}' -f $Name); [void]$Script:OrdemT.Add(('Stop:{0}' -f $Name))
        if (-not $NoWait) { throw 'Stop-Service sem -NoWait: a espera do cmdlet não tem prazo' }
        if ($Force) { throw 'Stop-Service -Force pararia dependentes sem religá-los' }
        $s = $Script:SvcT[$Name]
        if ($s.FalhaStop) { throw ('não foi possível parar {0} (simulado)' -f $Name) }
        if (@(@($s.Deps) | Where-Object { $Script:SvcT[$_].Status -ne 'Stopped' }).Count) { throw ('{0} tem serviços dependentes em execução' -f $Name) }
        if ($s.NaoPara -eq 'Ignora') { return }
        $s.Status = 'StopPending'; $s.Polls = $s.PararEm }
    Set-Mock 'Start-Service' { [CmdletBinding()] param([string]$Name)
        Add-Chamada ('Start-Service:{0}' -f $Name); [void]$Script:OrdemT.Add(('Start:{0}' -f $Name))
        $s = $Script:SvcT[$Name]
        foreach ($o in @($Script:SvcT.Keys)) { if (@($Script:SvcT[$o].Deps) -contains $Name -and $Script:SvcT[$o].Status -ne 'Running') { throw ('{0} depende de {1}, que não está em execução' -f $Name, $o) } }
        if ($s.NaoInicia) { throw ('{0} não iniciou (simulado)' -f $Name) }
        $s.Status = 'Running' }
    # o runspace com prazo roda AQUI (o bloco é autônomo): o Start-Service do bloco é o dublê acima
    Set-Mock 'Invoke-ComTempoLimite' { param([scriptblock]$Bloco, [object[]]$Argumentos = @(), [int]$TimeoutSeg = 15)
        Add-Chamada ('Tempo:{0}' -f $TimeoutSeg)
        try { $r = @(& $Bloco @Argumentos); [pscustomobject]@{ Concluido = $true; Resultado = $r; Erro = $null } }
        catch { [pscustomobject]@{ Concluido = $false; Resultado = @(); Erro = $_.Exception.Message } } }
}

function New-FilaFalsaT { param([string]$Pasta = $Script:FilaT)
    if (Test-Path -LiteralPath $Pasta) { Remove-Item -LiteralPath $Pasta -Recurse -Force }
    $null = New-Item -ItemType Directory -Path $Pasta -Force
    foreach ($n in '00001.SHD', '00001.SPL', 'FP00002.SPL', '00003.TMP') { Set-Content -LiteralPath (Join-Path $Pasta $n) -Value 'x' }
    $sub = Join-Path $Pasta 'sub'; $null = New-Item -ItemType Directory -Path $sub -Force; Set-Content -LiteralPath (Join-Path $sub '00009.SHD') -Value 'x' }
function Get-ArquivosFilaT { param([string]$Pasta = $Script:FilaT)
    @(Get-ChildItem -LiteralPath $Pasta -Recurse -Force | ForEach-Object { $_.FullName.Substring($Pasta.TrimEnd('\').Length + 1) } | Sort-Object) }
function Get-OrdemT { @($Script:OrdemT | Where-Object { $_ -notlike 'RemoveJob:*' }) }
$Script:SoSobramT = @('00003.TMP', 'sub', 'sub\00009.SHD')
# cenário padrão do reinício: Spooler com 2 dependentes em execução e 1 parado; 1 impressora local compartilhada com 2 trabalhos
function Set-CenarioSpoolerT { param([hashtable]$Spooler = @{}, [bool]$Compartilhada = $true, [hashtable]$DepB = @{}, $Registro = 'Ausente')
    New-FilaFalsaT
    $sp = @{ Status = 'Running'; Deps = @('DepA', 'DepB', 'DepC'); PararEm = 2 }; foreach ($k in $Spooler.Keys) { $sp[$k] = $Spooler[$k] }
    $db = @{ Status = 'Running' }; foreach ($k in $DepB.Keys) { $db[$k] = $DepB[$k] }
    Set-ServicosT @{ Spooler = $sp; DepA = @{ Status = 'Running' }; DepB = $db; DepC = @{ Status = 'Stopped' } }
    Set-CenarioImpressaoT -Impressoras @((New-ImpressoraT $Script:ImpA -Fila 2 -Compartilhada $Compartilhada), (New-ImpressoraT $Script:ImpC -Tipo 'Connection' -Porta 'WSD-1234' -Fila 3)) `
        -Trabalhos @{ $Script:ImpA = @((New-TrabalhoT 5 'Normal' 45), (New-TrabalhoT 6 'Normal' 2)); $Script:ImpC = @(New-TrabalhoT 77 'Error' 500) } -Registro $Registro }
# cenário padrão da remoção: 3 trabalhos na impressora A (idade 45 min; erro com 2 min; normal com 5 min), 1 na B (Offline, 1 min)
function Set-CenarioRemocaoT { param([string[]]$RemocaoFalha = @(), [string[]]$RemocaoPendente = @(), [bool]$Compartilhada = $false, [string[]]$FilasFalha = @())
    New-FilaFalsaT
    Set-ServicosT @{ Spooler = @{ Status = 'Running' } }
    Set-CenarioImpressaoT -Impressoras @((New-ImpressoraT $Script:ImpA -Fila 3 -Compartilhada $Compartilhada), (New-ImpressoraT $Script:ImpB -Porta 'USB001' -Fila 1), (New-ImpressoraT $Script:ImpC -Tipo 'Connection' -Porta '192.168.0.50' -Fila 2)) `
        -Trabalhos @{ $Script:ImpA = @((New-TrabalhoT 5 'Normal' 45), (New-TrabalhoT 6 'Error, Printing' 2), (New-TrabalhoT 7 'Normal' 5)); $Script:ImpB = @(New-TrabalhoT 9 'Offline' 1)
                      $Script:ImpC = @((New-TrabalhoT 70 'Error' 900), (New-TrabalhoT 71 'Normal' 900)) } -RemocaoFalha $RemocaoFalha -RemocaoPendente $RemocaoPendente -FilasFalha $FilasFalha }
# estado BRUTO fictício (para as funções puras)
function New-BrutoT { param([string]$Estado = 'Running', [string]$Inicio = 'Automatic', [object[]]$Impressoras = $null, [object[]]$Trabalhos = @(), [string[]]$Lidas = $null, [object[]]$Falhas = @(),
                            [bool]$SpOk = $true, [bool]$ImpOk = $true, [bool]$PastaOk = $true, [string]$Caminho = 'C:\Windows\System32\spool\PRINTERS', [bool]$Reparse = $false)
    if ($null -eq $Impressoras) { $Impressoras = @([pscustomobject]@{ Nome = $Script:ImpA; Tipo = 'Local'; Porta = 'IP_10.0.0.5'; Driver = 'D'; Status = 'Normal'; Trabalhos = 0; Compartilhada = $false }) }
    if ($null -eq $Lidas) { $Lidas = @($Impressoras | Where-Object { $_.Tipo -eq 'Local' } | ForEach-Object { $_.Nome }) }
    [pscustomobject]@{ RaizSistema = 'C:\Windows'
        Spooler = [pscustomobject]@{ Consultado = $SpOk; Erro = $(if ($SpOk) { $null } else { 'acesso negado' }); Estado = $Estado; TipoInicio = $Inicio; Dependentes = @([pscustomobject]@{ Nome = 'Fax'; Estado = 'Running' }) }
        Impressoras = [pscustomobject]@{ Consultado = $ImpOk; Erro = $(if ($ImpOk) { $null } else { 'spooler inacessível' }); Itens = $(if ($ImpOk) { @($Impressoras) } else { @() }) }
        Trabalhos = [pscustomobject]@{ Consultado = ($ImpOk -and @($Falhas).Count -eq 0); Erro = $null; Itens = @($Trabalhos); Lidas = @($Lidas); Falhas = @($Falhas) }
        Pasta = [pscustomobject]@{ Consultada = $PastaOk; Erro = $(if ($PastaOk) { $null } else { 'permissão negada' }); Caminho = $Caminho; Origem = 'Padrao'; Existe = $true; Reparse = $Reparse; Shd = 1; Spl = 2; Bytes = 3072 } } }
function New-JobBrutoT { param([string]$Imp, [int]$Id, [string]$Status = 'Normal', $IdadeMin = 1)
    [pscustomobject]@{ Impressora = $Imp; Id = $Id; Status = $Status; EnviadoUtc = $(if ($null -ne $IdadeMin) { $Script:AgoraT.AddMinutes(-[double]$IdadeMin) } else { $null }) } }
# junção de TESTE (Harness: só dentro da sandbox); a remoção apaga só o vínculo, nunca o destino
function Remove-JuncaoT { param([string]$Link) if ($Link -and (Microsoft.PowerShell.Management\Test-Path -LiteralPath $Link)) { [IO.Directory]::Delete($Link) } }

if ($Script:H.TmpBase -match '~\d') { Write-Host ('AVISO: %TEMP% com nome curto 8.3 ({0}): a validação recusa a pasta de spool falsa — rode com TEMP/TMP em forma longa.' -f $Script:H.TmpBase) -ForegroundColor Yellow }

# =============================================================================
#  I — IMPRESSÃO
# =============================================================================
if (Test-Grupo 'I') {
Write-Host ''; Write-Host '=== I — IMPRESSÃO (OPÇÃO 16): DECISÕES PURAS, COLETA, AÇÕES, TELAS E SUBMENU ===' -ForegroundColor Cyan

Test-Caso -Id 'I1' -Tipo Contrato 'PrinterStatus por tabela: os 28 nomes do enum Printer.PrinterStatus (PrintManagement) viram rótulo e nível; vários sinalizadores = o mais grave (texto do enum ou número, também os bits 25 e 26); "Normal" some quando há outro; vazio, desconhecido e bit fora do enum = SemDado (nunca Conforme)' {
    $tab = [ordered]@{ Normal = 'Pronta|Conforme'; Paused = 'Pausada|Atencao'; Error = 'Erro|Falha'; PendingDeletion = 'Exclusão pendente|Atencao'; PaperJam = 'Papel atolado|Falha'
        PaperOut = 'Sem papel|Falha'; ManualFeed = 'Alimentação manual|Atencao'; PaperProblem = 'Problema no papel|Falha'; Offline = 'Offline|Falha'; IoActive = 'Comunicando|Info'
        Busy = 'Ocupada|Info'; Printing = 'Imprimindo|Info'; OutputBinFull = 'Bandeja de saída cheia|Atencao'; NotAvailable = 'Indisponível|Falha'; Waiting = 'Aguardando|Info'
        Processing = 'Processando|Info'; Initializing = 'Inicializando|Info'; WarmingUp = 'Aquecendo|Info'; TonerLow = 'Toner baixo|Atencao'; NoToner = 'Sem toner|Falha'
        PagePunt = 'Página não impressa|Atencao'; UserIntervention = 'Requer intervenção|Atencao'; OutOfMemory = 'Sem memória|Falha'; DoorOpen = 'Tampa aberta|Atencao'
        ServerUnknown = 'Servidor desconhecido|Falha'; PowerSave = 'Economia de energia|Info'; ServerOffline = 'Servidor offline|Falha'; DriverUpdateNeeded = 'Driver precisa de atualização|Atencao' }
    $ruins = @(foreach ($k in $tab.Keys) { $r = ConvertTo-StatusImpressora -Status $k; if (('{0}|{1}' -f $r.Rotulo, $r.Nivel) -cne $tab[$k]) { "$k -> $($r.Rotulo)|$($r.Nivel)" } })
    $multi = ConvertTo-StatusImpressora -Status 'Error, Offline'; $num = ConvertTo-StatusImpressora -Status 130; $zero = ConvertTo-StatusImpressora -Status 0
    $nt = ConvertTo-StatusImpressora -Status 'Normal, TonerLow'; $vazio = ConvertTo-StatusImpressora -Status ''; $desc = ConvertTo-StatusImpressora -Status 'Desconhecido'
    $bit = ConvertTo-StatusImpressora -Status 134217728; $caixa = ConvertTo-StatusImpressora -Status 'paperout'; $novos = ConvertTo-StatusImpressora -Status (33554432 + 67108864)
    Test-TudoT ([ordered]@{ tabela28 = ($ruins.Count -eq 0) -and ($tab.Count -eq 28)
        multi = ($multi.Rotulo -ceq 'Erro, Offline') -and ($multi.Nivel -eq 'Falha'); numero = ($num.Rotulo -ceq 'Erro, Offline') -and ($num.Nivel -eq 'Falha')
        zero = ($zero.Rotulo -ceq 'Pronta') -and ($zero.Nivel -eq 'Conforme'); semNormal = ($nt.Rotulo -ceq 'Toner baixo') -and ($nt.Nivel -eq 'Atencao')
        vazio = ($vazio.Nivel -eq 'SemDado'); desconhecido = ($desc.Nivel -eq 'SemDado') -and ($desc.Rotulo -ceq 'Desconhecido')
        bitsNovos = ($novos.Rotulo -ceq 'Servidor offline, Driver precisa de atualização') -and ($novos.Nivel -eq 'Falha')
        bitForaDaTabela = ($bit.Nivel -eq 'SemDado') -and ($bit.Rotulo -match 'Código 134217728'); maiusculas = ($caixa.Rotulo -ceq 'Sem papel') }) ($ruins -join '; ') }

Test-Caso -Id 'I2' -Tipo Contrato 'JobStatus: COM ERRO = Error, Offline, Blocked, PaperOut ou UserIntervention (texto do enum ou número, também combinado); os demais (Normal, Paused, Printing, Spooling, Deleting, Printed, Complete…) não; vazio = "sem dado" sem erro' {
    $comErro = @('Error', 'Offline', 'Blocked', 'PaperOut', 'UserIntervention', 'Paused, Error', 'Printing, Offline', '2', '32', '64', '512', '1024', '1026')
    $semErro = @('Normal', 'Paused', 'Printing', 'Spooling', 'Deleting', 'Printed', 'Complete', 'Retained', 'Restarted', 'Deleted', 'RenderingLocally', '0', '16', '')
    $r1 = @($comErro | Where-Object { -not (ConvertTo-StatusTrabalho -Status $_).ComErro }); $r2 = @($semErro | Where-Object { (ConvertTo-StatusTrabalho -Status $_).ComErro })
    $rot = ConvertTo-StatusTrabalho -Status 'Error, Printing'; $vz = ConvertTo-StatusTrabalho -Status $null
    # os 16 nomes do enum PrintJob.JobStatus (PrintManagement), cada um com o seu rótulo
    $tab = [ordered]@{ Normal = 'na fila'; Paused = 'pausado'; Error = 'erro'; Deleting = 'excluindo'; Spooling = 'em spool'; Printing = 'imprimindo'; Offline = 'offline'
        PaperOut = 'sem papel'; Printed = 'impresso'; Deleted = 'excluído'; Blocked = 'bloqueado'; UserIntervention = 'requer intervenção'; Restarted = 'reiniciado'
        Complete = 'concluído'; Retained = 'retido'; RenderingLocally = 'renderizando' }
    $r3 = @(foreach ($k in $tab.Keys) { $x = ConvertTo-StatusTrabalho -Status $k; if ($x.Rotulo -cne $tab[$k]) { "$k -> $($x.Rotulo)" } })
    Test-TudoT ([ordered]@{ comErro = ($r1.Count -eq 0); semErro = ($r2.Count -eq 0); rotulo = ($rot.Rotulo -ceq 'erro, imprimindo'); vazio = ($vz.Rotulo -ceq 'sem dado') -and -not $vz.ComErro
        rotulos16 = ($r3.Count -eq 0) -and ($tab.Count -eq 16) }) ('deviam ter erro: {0} | não deviam: {1} | rótulos: {2}' -f ($r1 -join ','), ($r2 -join ','), ($r3 -join ',')) }

Test-Caso -Id 'I3' -Tipo Contrato 'Tipo de porta pelo nome: WSD, TCP/IP (IP_… e IPv4 com ou sem _n), USB, LPT, arquivo (FILE:, PORTPROMPT:, XPSPort:, caminho) e Outro (COM, nul:, TS, nome de host, vazio)' {
    $tab = [ordered]@{ 'WSD-1234-abcd' = 'WSD'; 'IP_10.0.0.5' = 'TCP/IP'; '192.168.0.50' = 'TCP/IP'; '192.168.0.50_1' = 'TCP/IP'; 'USB001' = 'USB'; 'LPT1:' = 'LPT'; 'LPT2' = 'LPT'
        'FILE:' = 'Arquivo'; 'PORTPROMPT:' = 'Arquivo'; 'XPSPort:' = 'Arquivo'; 'C:\saida\relatorio.prn' = 'Arquivo'; 'COM1:' = 'Outro'; 'nul:' = 'Outro'; 'TS001' = 'Outro'
        'impressora01.empresa.local' = 'Outro'; '' = 'Outro' }
    $ruins = @(foreach ($k in $tab.Keys) { $r = Get-TipoPortaImpressora -Porta $k; if ($r -cne $tab[$k]) { "'$k' -> $r" } })
    Test-TudoT ([ordered]@{ tabela = ($ruins.Count -eq 0) }) ($ruins -join '; ') }

Test-Caso -Id 'I4' -Tipo Reproducao 'Trabalho travado nos LIMITES: idade = limite (30 min) trava; limite - 1 min e 29 min 59 s não; erro trava com qualquer idade; sem hora de envio ou hora no futuro só trava com erro; o limite vem do parâmetro (1 e 120)' {
    # ",@(...)": o & desenrola o resultado; sem a vírgula, 1 item vira PSCustomObject solto e, no 5.1, ele não tem .Count
    $j = { param($Id, $St, $Min, [int]$Lim = 30) , @(Get-TrabalhosTravados -Trabalhos @(New-JobBrutoT 'X' $Id $St $Min) -AgoraUtc $Script:AgoraT -MinutosTravado $Lim) }
    $igual = & $j 1 'Normal' 30; $menos1 = & $j 2 'Normal' 29; $quase = & $j 3 'Normal' (29 + 59 / 60); $erroNovo = & $j 4 'Error' 0; $ambos = & $j 5 'Blocked' 45
    $semHora = & $j 6 'Normal' $null; $semHoraErro = & $j 7 'PaperOut' $null; $futuro = & $j 8 'Normal' (-10); $lim1 = & $j 9 'Normal' 1 1; $lim120a = & $j 10 'Normal' 119 120; $lim120b = & $j 11 'Normal' 120 120
    Test-TudoT ([ordered]@{ igualTrava = ($igual.Count -eq 1) -and ($igual[0].Motivo -ceq 'idade') -and ($igual[0].IdadeMin -eq 30); menos1Nao = ($menos1.Count -eq 0); quaseNao = ($quase.Count -eq 0)
        erroTrava = ($erroNovo.Count -eq 1) -and ($erroNovo[0].Motivo -ceq 'erro'); ambos = ($ambos.Count -eq 1) -and ($ambos[0].Motivo -ceq 'erro e idade')
        semHora = ($semHora.Count -eq 0) -and ($semHoraErro.Count -eq 1) -and ($null -eq $semHoraErro[0].IdadeMin); futuro = ($futuro.Count -eq 0)
        limites = ($lim1.Count -eq 1) -and ($lim120a.Count -eq 0) -and ($lim120b.Count -eq 1) }) }

Test-Caso -Id 'I5' -Tipo Contrato 'Validação da pasta da fila: padrão e personalizada DENTRO do Windows válidas; fora do Windows, reparse, a própria raiz, System32 (qualquer grafia), relativa/rede, inexistente, ".." e nome curto/ponto final (aliases) recusadas; caminho normalizado' {
    $W = 'C:\Windows'
    $v = { param($C, [bool]$E = $true, [bool]$R = $false, [string]$Raiz = $W) Get-ValidacaoPastaSpool -Caminho $C -RaizSistema $Raiz -Existe $E -Reparse $R }
    $tab = [ordered]@{
        'padrao' = @((& $v 'C:\Windows\System32\spool\PRINTERS'), 'Valida'); 'personalizada' = @((& $v 'C:\Windows\Temp\FilaPersonalizada'), 'Valida')
        'foraD' = @((& $v 'D:\Spool'), 'ForaDoWindows'); 'foraC' = @((& $v 'C:\Spool'), 'ForaDoWindows'); 'prefixo' = @((& $v 'C:\WindowsX\spool'), 'ForaDoWindows'); 'raizUnidade' = @((& $v 'C:\'), 'ForaDoWindows')
        'reparse' = @((& $v 'C:\Windows\System32\spool\PRINTERS' $true $true), 'Reparse'); 'raiz' = @((& $v 'C:\Windows'), 'RaizSistema'); 'raizBarra' = @((& $v 'c:\windows\'), 'RaizSistema')
        'system32' = @((& $v 'C:\Windows\System32'), 'System32'); 'system32Caixa' = @((& $v 'C:\WINDOWS\SYSTEM32\'), 'System32'); 'system32Barra' = @((& $v 'C:/Windows/System32'), 'System32')
        'relativa' = @((& $v 'spool\PRINTERS'), 'Relativa'); 'rede' = @((& $v '\\servidor\fila'), 'Relativa'); 'unidadeRelativa' = @((& $v 'C:spool'), 'Relativa'); 'semUnidade' = @((& $v '\Windows\x'), 'Relativa')
        'inexistente' = @((& $v 'C:\Windows\System32\spool\PRINTERS' $false), 'Inexistente'); 'pontoPonto' = @((& $v 'C:\Windows\System32\..\..\Users\x'), 'NaoCanonica')
        'pontoFinal' = @((& $v 'C:\Windows\System32.'), 'NaoCanonica'); 'nomeCurto' = @((& $v 'C:\Windows\SYSTEM~1'), 'NaoCanonica'); 'curinga' = @((& $v 'C:\Windows\x*'), 'NaoCanonica')
        'segVazio' = @((& $v 'C:\Windows\\x'), 'NaoCanonica'); 'fluxo' = @((& $v 'C:\Windows\x:fluxo'), 'NaoCanonica'); 'vazia' = @((& $v ''), 'Vazia'); 'semRaiz' = @((& $v 'C:\Windows\x' $true $false ''), 'SemRaiz') }
    $ruins = @(foreach ($k in $tab.Keys) { $r = $tab[$k][0]; if ($r.Codigo -cne $tab[$k][1] -or ($r.Valida -ne ($tab[$k][1] -eq 'Valida')) -or -not $r.Motivo) { "$k -> $($r.Codigo)" } })
    $norm = & $v 'C:/Windows/System32/spool/PRINTERS/'
    Test-TudoT ([ordered]@{ tabela = ($ruins.Count -eq 0); normalizado = $norm.Valida -and ($norm.Caminho -ceq 'C:\Windows\System32\spool\PRINTERS') }) ($ruins -join '; ') }

Test-Caso -Id 'I6' -Tipo Positivo 'Coleta com dublês: Spooler com dependentes; impressoras (local, USB pausada, CONEXÃO de rede, PDF sem fila); Get-PrintJob SÓ nas locais com fila (a conexão nunca é lida); trabalhos com Impressora, Id, Status e hora UTC — DocumentName e UserName NUNCA lidos; pasta padrão sem o valor no Registro, com 1 .SHD e 2 .SPL' {
    Reset-CenarioI; New-FilaFalsaT
    Set-ServicosT @{ Spooler = @{ Status = 'Running'; Deps = @('Fax', 'PrintNotify') }; Fax = @{ Status = 'Running' }; PrintNotify = @{ Status = 'Stopped' } }
    Set-CenarioImpressaoT -Impressoras @((New-ImpressoraT $Script:ImpA -Fila 2 -Compartilhada $true), (New-ImpressoraT $Script:ImpB -Porta 'USB001' -Status 'Paused' -Fila 1),
                                         (New-ImpressoraT $Script:ImpC -Tipo 'Connection' -Porta '192.168.0.50' -Status 'Offline' -Fila 7), (New-ImpressoraT $Script:ImpD -Porta 'PORTPROMPT:' -Fila 0)) `
        -Trabalhos @{ $Script:ImpA = @((New-TrabalhoT 5 'Normal' 45), (New-TrabalhoT 6 'Error, Printing' 2)); $Script:ImpB = @(New-TrabalhoT 9 'Normal' 5); $Script:ImpC = @(New-TrabalhoT 77 'Error' 500) }
    $b = Read-EstadoImpressao
    $j = @($b.Trabalhos.Itens); $props = @($j | ForEach-Object { (@($_.PSObject.Properties | ForEach-Object { $_.Name }) -join ',') } | Sort-Object -Unique)
    $bytes = [double](@(Get-ChildItem -LiteralPath $Script:FilaT -File | Where-Object { $_.Extension -in '.SHD', '.SPL' } | Measure-Object -Property Length -Sum).Sum)
    $j5 = @($j | Where-Object { $_.Id -eq 5 })
    Test-TudoT ([ordered]@{
        spooler = $b.Spooler.Consultado -and ($b.Spooler.Estado -eq 'Running') -and ($b.Spooler.TipoInicio -eq 'Automatic') -and ((@($b.Spooler.Dependentes | ForEach-Object { '{0}={1}' -f $_.Nome, $_.Estado }) -join ',') -ceq 'Fax=Running,PrintNotify=Stopped')
        impressoras = $b.Impressoras.Consultado -and (@($b.Impressoras.Itens).Count -eq 4) -and (@($b.Impressoras.Itens | Where-Object { $_.Compartilhada }).Count -eq 1)
        soLocaisComFila = ((Get-Chamadas 'Get-PrintJob:*') -eq 2) -and ((Get-Chamadas ('Get-PrintJob:' + $Script:ImpA)) -eq 1) -and ((Get-Chamadas ('Get-PrintJob:' + $Script:ImpB)) -eq 1)
        conexaoNaoLida = ((Get-Chamadas ('Get-PrintJob:' + $Script:ImpC)) -eq 0) -and (@($j | Where-Object { $_.Impressora -eq $Script:ImpC }).Count -eq 0)
        lidas = ((@($b.Trabalhos.Lidas) | Sort-Object) -join '|') -ceq ((@($Script:ImpA, $Script:ImpB, $Script:ImpD) | Sort-Object) -join '|')
        trabalhos = ($j.Count -eq 3) -and $b.Trabalhos.Consultado; soQuatroCampos = (($props -join ';') -ceq 'Impressora,Id,Status,EnviadoUtc')
        horaUtc = ($j5.Count -eq 1) -and ([datetime]$j5[0].EnviadoUtc -eq $Script:AgoraT.AddMinutes(-45))
        pasta = $b.Pasta.Consultada -and ($b.Pasta.Origem -eq 'Padrao') -and ($b.Pasta.Caminho -eq $Script:FilaT) -and $b.Pasta.Existe -and -not $b.Pasta.Reparse -and ($b.Pasta.Shd -eq 1) -and ($b.Pasta.Spl -eq 2) -and ($b.Pasta.Bytes -eq $bytes)
        raiz = ($b.RaizSistema -eq $Script:RaizT); semEfeito = ((Get-Chamadas 'Stop-Service*') + (Get-Chamadas 'Start-Service*') + (Get-Chamadas 'Remove-PrintJob*')) -eq 0 }) ('campos: {0}' -f ($props -join ' / ')) }

Test-Caso -Id 'I7' -Tipo Positivo 'Coleta: cada fonte com Consultado e Erro próprios — Registro ilegível = pasta NÃO lida (o padrão não é presumido); caminho relativo e caminho de REDE no Registro não são sondados (nenhum acesso a \\servidor); Get-Printer que falha ou indisponível = impressoras e trabalhos não consultados; Get-Service que falha; fila de UMA impressora que falha' {
    Reset-CenarioI; New-FilaFalsaT; Set-ServicosT @{ Spooler = @{ Status = 'Running' } }
    Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpA -Fila 1) -Trabalhos @{ $Script:ImpA = @(New-TrabalhoT 1) } -Registro 'Falha'
    $reg = Read-EstadoImpressao
    Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpA -Fila 1) -Trabalhos @{ $Script:ImpA = @(New-TrabalhoT 1) } -Registro 'spool\PRINTERS'
    $rel = Read-EstadoImpressao
    # caminho de rede: Test-Path/Get-Item/Get-ChildItem com "\\" registram e NÃO tocam a rede
    Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpA -Fila 1) -Trabalhos @{ $Script:ImpA = @(New-TrabalhoT 1) } -Registro '\\servidor.invalid\fila'
    foreach ($c in 'Test-Path', 'Get-Item', 'Get-ChildItem') {
        $sb = [scriptblock]::Create("[CmdletBinding()] param([string]`$LiteralPath, [string]`$Path, [string]`$PathType, [switch]`$Force, [switch]`$File, [switch]`$Recurse)
            if (`"`$LiteralPath`$Path`".StartsWith('\\')) { Add-Chamada ('Rede:$c'); return `$false }
            Microsoft.PowerShell.Management\$c @PSBoundParameters")
        Set-Mock $c $sb }
    $rede = Read-EstadoImpressao
    foreach ($c in 'Test-Path', 'Get-Item', 'Get-ChildItem') { Reset-Mock $c }
    Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpA -Fila 1) -FalhaImpressoras
    $imp = Read-EstadoImpressao
    Set-Mock 'Test-ComandoDisponivel' { param([string]$Nome) $Nome -ne 'Get-Printer' }
    $indisp = Read-EstadoImpressao; Reset-Mock 'Test-ComandoDisponivel'
    Set-ServicosT @{ Spooler = @{ Status = 'Running'; FalhaGet = $true } }
    Set-CenarioImpressaoT -Impressoras @((New-ImpressoraT $Script:ImpA -Fila 1), (New-ImpressoraT $Script:ImpB -Fila 1)) -Trabalhos @{ $Script:ImpA = @(New-TrabalhoT 1); $Script:ImpB = @(New-TrabalhoT 2) } -FilasFalha @($Script:ImpB)
    $svc = Read-EstadoImpressao
    Test-TudoT ([ordered]@{
        registroIlegivel = (-not $reg.Pasta.Consultada) -and ($null -eq $reg.Pasta.Caminho) -and ("$($reg.Pasta.Erro)" -match 'Registro') -and $reg.Impressoras.Consultado
        relativaNaoSondada = $rel.Pasta.Consultada -and ($rel.Pasta.Caminho -ceq 'spool\PRINTERS') -and (-not $rel.Pasta.Existe) -and ($rel.Pasta.Origem -eq 'Registro')
        redeNaoSondada = ((Get-Chamadas 'Rede:*') -eq 0) -and $rede.Pasta.Consultada -and (-not $rede.Pasta.Existe) -and ($rede.Pasta.Caminho -ceq '\\servidor.invalid\fila')
        redeRecusada = ((ConvertTo-EstadoImpressao -Bruto $rede -AgoraUtc $Script:AgoraT).Pasta.Validacao.Codigo -ceq 'Relativa')
        impressorasFalham = (-not $imp.Impressoras.Consultado) -and ("$($imp.Impressoras.Erro)" -match 'spooler') -and (-not $imp.Trabalhos.Consultado)
        indisponivel = (-not $indisp.Impressoras.Consultado) -and ("$($indisp.Impressoras.Erro)" -match 'Get-Printer indisponível')
        servicoFalha = (-not $svc.Spooler.Consultado) -and ("$($svc.Spooler.Erro)" -eq 'permissão negada')
        umaFila = (-not $svc.Trabalhos.Consultado) -and (@($svc.Trabalhos.Falhas).Count -eq 1) -and ($svc.Trabalhos.Falhas[0].Impressora -eq $Script:ImpB) -and (@($svc.Trabalhos.Itens).Count -eq 1) }) }

Test-Caso -Id 'I8' -Tipo Contrato 'Modelo (ConvertTo-EstadoImpressao): código do diagnóstico NA ORDEM — sem dado do Spooler, desativado, parado, impressoras sem dado, travados, impressora com erro, incompleto (fila ou pasta), sem impressoras, OK; avisos de compartilhada e de conexões; travados contados por impressora' {
    $jt = @((New-JobBrutoT $Script:ImpA 1 'Normal' 45), (New-JobBrutoT $Script:ImpA 2 'Normal' 3))
    $impErro = @([pscustomobject]@{ Nome = $Script:ImpA; Tipo = 'Local'; Porta = 'USB001'; Driver = 'D'; Status = 'Error'; Trabalhos = 0; Compartilhada = $false })
    $mistas = @([pscustomobject]@{ Nome = $Script:ImpA; Tipo = 'Local'; Porta = 'IP_1.2.3.4'; Driver = 'D'; Status = 'Normal'; Trabalhos = 2; Compartilhada = $true },
                [pscustomobject]@{ Nome = $Script:ImpC; Tipo = 'Connection'; Porta = 'WSD-1'; Driver = 'D'; Status = 'Normal'; Trabalhos = 4; Compartilhada = $false })
    $c = { param($B) (ConvertTo-EstadoImpressao -Bruto $B -AgoraUtc $Script:AgoraT -MinutosTravado 30) }
    $casos = [ordered]@{
        IMPRESSAO_SEM_DADO = (& $c (New-BrutoT -SpOk $false)).Codigo; IMPRESSAO_SPOOLER_DESATIVADO = (& $c (New-BrutoT -Estado 'Stopped' -Inicio 'Disabled')).Codigo
        IMPRESSAO_SPOOLER_PARADO = (& $c (New-BrutoT -Estado 'Stopped')).Codigo; SemDadoImpressoras = (& $c (New-BrutoT -ImpOk $false)).Codigo
        IMPRESSAO_TRABALHOS_TRAVADOS = (& $c (New-BrutoT -Impressoras $mistas -Trabalhos $jt)).Codigo; IMPRESSAO_IMPRESSORA_COM_ERRO = (& $c (New-BrutoT -Impressoras $impErro)).Codigo
        IncompletoFila = (& $c (New-BrutoT -Falhas @([pscustomobject]@{ Impressora = $Script:ImpA; Erro = 'x' }))).Codigo; IncompletoPasta = (& $c (New-BrutoT -PastaOk $false)).Codigo
        IMPRESSAO_SEM_IMPRESSORAS = (& $c (New-BrutoT -Impressoras @())).Codigo; IMPRESSAO_OK = (& $c (New-BrutoT)).Codigo }
    $esper = @('IMPRESSAO_SEM_DADO', 'IMPRESSAO_SPOOLER_DESATIVADO', 'IMPRESSAO_SPOOLER_PARADO', 'IMPRESSAO_SEM_DADO', 'IMPRESSAO_TRABALHOS_TRAVADOS', 'IMPRESSAO_IMPRESSORA_COM_ERRO', 'IMPRESSAO_INCOMPLETO', 'IMPRESSAO_INCOMPLETO', 'IMPRESSAO_SEM_IMPRESSORAS', 'IMPRESSAO_OK')
    $m = & $c (New-BrutoT -Impressoras $mistas -Trabalhos $jt)
    $pA = @($m.Impressoras.Itens | Where-Object { $_.Nome -eq $Script:ImpA })[0]
    $ok = & $c (New-BrutoT)
    Test-TudoT ([ordered]@{ ordem = Test-SequenciaIgual -Real @($casos.Values) -Esperado $esper
        contagens = ($m.Contagens.Travados -eq 1) -and ($m.Contagens.Compartilhadas -eq 1) -and ($m.Contagens.Conexoes -eq 1) -and ($pA.Travados -eq 1) -and ($pA.MaisAntigoMin -eq 45) -and ($pA.TipoPorta -eq 'TCP/IP')
        avisos = (@($m.Avisos | Where-Object { $_.Codigo -eq 'COMPARTILHADA' }).Count -eq 1) -and (@($m.Avisos | Where-Object { $_.Codigo -eq 'CONEXOES' }).Count -eq 1) -and (@($m.Avisos | Where-Object { $_.Codigo -eq 'TRABALHOS_TRAVADOS' }).Count -eq 1)
        niveis = ($ok.Nivel -eq 'Conforme') -and ((& $c (New-BrutoT -SpOk $false)).Nivel -eq 'SemDado') -and ((& $c (New-BrutoT -Estado 'Stopped')).Nivel -eq 'Falha')
        dependentes = ((@($ok.Spooler.DependentesEmExecucao) -join ',') -ceq 'Fax') -and ($ok.Pasta.Validacao.Valida) -and ($ok.Pasta.Arquivos -eq 3) }) ((@($casos.Values)) -join ',') }

Test-Caso -Id 'I9' -Tipo Contrato 'Resultados (puros): remoção pela fila RELIDA (removido/restante/em exclusão/não confirmado; impressora que sumiu = removido; fila não lida ANTES = PARCIAL; próximo passo genérico) e reinício (Spooler fora no fim = FALHOU com o próximo passo; parada que falhou = FALHOU mesmo com o Spooler de volta; algo ficou = PARCIAL; tudo = CONCLUÍDO)' {
    $alvos = @((New-JobBrutoT $Script:ImpA 1), (New-JobBrutoT $Script:ImpA 2), (New-JobBrutoT $Script:ImpB 3))
    $dep = { param([object[]]$Jobs, [string[]]$Lidas, [bool]$ImpOk = $true, [object[]]$Imps = $null)
        if ($null -eq $Imps) { $Imps = @(@($Script:ImpA, $Script:ImpB) | ForEach-Object { [pscustomobject]@{ Nome = $_; Tipo = 'Local'; Porta = ''; Driver = ''; Status = 'Normal'; Trabalhos = 1; Compartilhada = $false } }) }
        ConvertTo-EstadoImpressao -Bruto (New-BrutoT -Impressoras $Imps -Trabalhos $Jobs -Lidas $Lidas -ImpOk $ImpOk) -AgoraUtc $Script:AgoraT }
    $tudo = Get-ResultadoRemocaoTrabalhos -Alvos $alvos -Depois (& $dep @() @($Script:ImpA, $Script:ImpB))
    $parc = Get-ResultadoRemocaoTrabalhos -Alvos $alvos -Depois (& $dep @(New-JobBrutoT $Script:ImpA 2) @($Script:ImpA, $Script:ImpB))
    $exc = Get-ResultadoRemocaoTrabalhos -Alvos $alvos -Depois (& $dep @(New-JobBrutoT $Script:ImpA 2 'Error, Deleting') @($Script:ImpA, $Script:ImpB))
    $nc = Get-ResultadoRemocaoTrabalhos -Alvos $alvos -Depois (& $dep @() @($Script:ImpA))
    $nada = Get-ResultadoRemocaoTrabalhos -Alvos $alvos -Depois (& $dep @() @() $false)
    $sumiu = Get-ResultadoRemocaoTrabalhos -Alvos @(New-JobBrutoT 'IMPRESSORA-REMOVIDA' 9) -Depois (& $dep @() @($Script:ImpA, $Script:ImpB))
    $fnl = Get-ResultadoRemocaoTrabalhos -Alvos $alvos -Depois (& $dep @() @($Script:ImpA, $Script:ImpB)) -FilasNaoLidas 1
    $fA = [pscustomobject]@{ Nome = 'DepA'; Estado = 'Running' }; $fB = [pscustomobject]@{ Nome = 'DepB'; Estado = 'Stopped' }
    $r1 = Get-ResultadoReinicioSpooler -SpoolerConsultado $true -SpoolerEstado 'Running' -DependentesParados @('DepA') -DependentesFinais @($fA)
    $r2 = Get-ResultadoReinicioSpooler -SpoolerConsultado $true -SpoolerEstado 'Stopped'
    $r3 = Get-ResultadoReinicioSpooler -SpoolerConsultado $false -SpoolerEstado ''
    $r4 = Get-ResultadoReinicioSpooler -FalhaParada 'o Spooler não parou no prazo (30 s)' -SpoolerConsultado $true -SpoolerEstado 'Running'
    $r5 = Get-ResultadoReinicioSpooler -SpoolerConsultado $true -SpoolerEstado 'Running' -Restantes 2
    $r6 = Get-ResultadoReinicioSpooler -SpoolerConsultado $true -SpoolerEstado 'Running' -DependentesParados @('DepA', 'DepB') -DependentesFinais @($fA, $fB)
    $r7 = Get-ResultadoReinicioSpooler -SpoolerConsultado $true -SpoolerEstado 'Running' -PastaRevalidada $false
    $r8 = Get-ResultadoReinicioSpooler -SpoolerConsultado $true -SpoolerEstado 'Running' -Restantes -1
    $prox = 'próximo passo: inicie o serviço Spooler (services.msc)'
    Test-TudoT ([ordered]@{
        remTudo = ($tudo.Status -eq 'CONCLUÍDO') -and ($tudo.Removidos -eq 3) -and (-not $tudo.ProximoPasso); remParcial = ($parc.Status -eq 'PARCIAL') -and ($parc.Restantes -eq 1) -and ($parc.Removidos -eq 2) -and ($parc.EmExclusao -eq 0) -and ($parc.ProximoPasso -match 'item 3')
        emExclusao = ($exc.Status -eq 'PARCIAL') -and ($exc.EmExclusao -eq 1) -and ($exc.ProximoPasso -match 'item 3')
        remNaoConfirmado = ($nc.Status -eq 'PARCIAL') -and ($nc.NaoConfirmados -eq 1) -and ($nc.ProximoPasso -match 'item 1'); remNada = ($nada.Status -eq 'FALHOU') -and ($nada.NaoConfirmados -eq 3); sumiu = ($sumiu.Status -eq 'CONCLUÍDO')
        filaNaoLidaAntes = ($fnl.Status -eq 'PARCIAL') -and ($fnl.Removidos -eq 3) -and ($fnl.FilasNaoLidas -eq 1) -and ($fnl.ProximoPasso -match 'item 1')
        reinicioOk = ($r1.Status -eq 'CONCLUÍDO') -and ($r1.Resultado -eq 'SpoolerReiniciado'); parado = ($r2.Status -eq 'FALHOU') -and ($r2.Resultado -eq 'SpoolerParado') -and $r2.Motivo.Contains($prox)
        naoConsultado = ($r3.Status -eq 'FALHOU') -and $r3.Motivo.Contains($prox); paradaFalhou = ($r4.Status -eq 'FALHOU') -and ($r4.Resultado -eq 'ParadaFalhou') -and $r4.Motivo.Contains('nada foi apagado')
        restantes = ($r5.Status -eq 'PARCIAL'); dependente = ($r6.Status -eq 'PARCIAL') -and ((@($r6.DependentesFaltando) -join ',') -ceq 'DepB'); revalidacao = ($r7.Status -eq 'PARCIAL'); naoRelida = ($r8.Status -eq 'PARCIAL') }) }

Test-Caso -Id 'I10' -Tipo Positivo 'Remover travados (operador, administrador): lista por impressora no plano, com o aviso da impressora COMPARTILHADA; "LIMPAR 3" exato remove SÓ os 3 travados (idade 45 min, erro e Offline), cada um com Remove-PrintJob próprio; o novo (5 min) e a CONEXÃO de rede ficam; a fila é relida uma vez (nada sobrou); CONCLUÍDO/TrabalhosRemovidos com 3 efeitos confirmados, pedido pelo menu e sob a trava de instância' {
    Reset-CenarioI; Set-CenarioRemocaoT -Compartilhada $true; Set-RespostasT @('LIMPAR 3')
    Invoke-RemocaoTrabalhosTravados
    $st = Get-StatusT 'Impressão (trabalhos travados)'; $tx = @(Get-TextoTelasT)
    $rem = @($Script:OrdemT | Where-Object { $_ -like 'RemoveJob:*' })
    Test-TudoT ([ordered]@{
        status = $st -and ($st.Status -eq 'CONCLUÍDO') -and ($st.Resultado -eq 'TrabalhosRemovidos') -and $st.Realizado -and ($st.Efeito -eq 'Confirmado') -and ($st.EfeitosConfirmados -eq 3) -and (-not $st.Motivo)
        pedido = $st -and $st.Solicitado -and ($st.OrigemDaSolicitacao -eq 'Menu'); trava = ((Get-Chamadas 'Enter-BloqueioManutencao') -eq 1)
        soTravados = Test-SequenciaIgual -Real $rem -Esperado @(('RemoveJob:{0}:5' -f $Script:ImpA), ('RemoveJob:{0}:6' -f $Script:ImpA), ('RemoveJob:{0}:9' -f $Script:ImpB))
        ficaram = (-not $Script:JobsT[$Script:ImpA][2].Removido) -and (-not $Script:JobsT[$Script:ImpC][0].Removido) -and (-not $Script:JobsT[$Script:ImpC][1].Removido)
        conexaoIntocada = ((Get-Chamadas ('*' + $Script:ImpC + '*')) -eq 0)
        relida = ((Get-Chamadas ('Get-PrintJob:' + $Script:ImpA)) -eq 2) -and ((Get-Chamadas 'Get-Printer') -eq 2) -and ((Get-Chamadas 'Start-Sleep') -eq 0)
        plano = (@($tx | Where-Object { $_ -match ([regex]::Escape($Script:ImpA) + ': 2 trabalho\(s\), 1 com erro; o mais antigo há 45 min') }).Count -eq 1) -and (@($tx | Where-Object { $_ -match '--- TRABALHOS TRAVADOS A REMOVER ---\s+3 no total' }).Count -eq 1)
        avisoCompartilhada = (Get-TextoCorridoT @(@($Script:TelasT) | ForEach-Object { $_ })).Contains('[AVISO] Compartilhada(s) por este computador: 1 dessas impressoras. Os trabalhos removidos podem ser de outras pessoas da rede.')
        pergunta = ((Get-Chamadas "Pergunta:*'LIMPAR 3'*") -eq 1); spoolerIntocado = ((Get-Chamadas 'Stop-Service*') -eq 0) -and ((Get-Chamadas 'Start-Service*') -eq 0)
        fila = Test-SequenciaIgual (Get-ArquivosFilaT) @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD') }) (($rem -join ' | ') + ' || ' + (@($Script:Log | Select-Object -Last 3) -join ' | ')) }

Test-Caso -Id 'I11' -Tipo Contrato 'Remover travados SEM NENHUMA chamada com efeito: Auditoria = NÃO APLICÁVEL; limite fora de 1–1440 = BLOQUEADO (0 travaria tudo); Simulação = SIMULADO com "[SIMULAÇÃO]" no log; sem operador ($NaoPausar ou $Silencioso), sem administrador e com outra instância = BLOQUEADO — nenhuma leitura (os guardas do Harness ficam no lugar), nenhuma pergunta, nenhum Start-Sleep e a fila falsa intacta' {
    $casos = [ordered]@{
        auditoria  = @({ $Script:Estado.ModoEfetivo = 'Auditoria' }, 'NÃO APLICÁVEL', 0)
        limiteZero = @({ $Script:Config.MinutosTrabalhoTravado = 0 }, 'BLOQUEADO', 0)
        limite1441 = @({ $Script:Config.MinutosTrabalhoTravado = 1441 }, 'BLOQUEADO', 0)
        simulacao  = @({ $Script:Estado.Simulacao = $true }, 'SIMULADO', 0)
        naoPausar  = @({ $Script:NaoPausar = $true }, 'BLOQUEADO', 0)
        silencioso = @({ $Script:Silencioso = $true }, 'BLOQUEADO', 0)
        semAdm     = @({ $Script:Ambiente.Administrador = $false }, 'BLOQUEADO', 0)
        trava      = @({ Set-Mock 'Enter-BloqueioManutencao' { Add-Chamada 'Trava'; $false } }, 'BLOQUEADO', 1) }
    $r = [ordered]@{}
    foreach ($k in $casos.Keys) {
        Reset-CenarioI; New-FilaFalsaT; $antes = @(Get-ArquivosFilaT); Clear-Chamadas
        & $casos[$k][0]
        Invoke-RemocaoTrabalhosTravados
        $st = Get-StatusT 'Impressão (trabalhos travados)'
        $r[$k] = $st -and ($st.Status -eq $casos[$k][1]) -and (@($Script:Chamadas).Count -eq $casos[$k][2]) -and (Test-SequenciaIgual @(Get-ArquivosFilaT) $antes) -and -not $st.Realizado -and ($st.Efeito -eq 'Nenhum')
        if ($k -eq 'simulacao') { $r['logSimulacao'] = Test-LogT '^\[SIM\] \[SIMULAÇÃO\] Seriam listados e removidos' }
        if ($k -eq 'trava') { $r['motivoTrava'] = $st -and ($st.Motivo -eq 'outra instância em execução') }
    }
    Test-TudoT $r }

Test-Caso -Id 'I12' -Tipo Contrato 'Remover travados: confirmação EXATA "LIMPAR 3" — "LIMPAR 2", "limpar 3", "LIMPAR3", "LIMPAR 3 4", ENTER e fim da entrada (EOF) = IGNORADO, uma pergunta só, nenhum Remove-PrintJob e nenhum trabalho removido' {
    $r = [ordered]@{}
    foreach ($resp in @('LIMPAR 2', 'limpar 3', 'LIMPAR3', 'LIMPAR 3 4', '', $null)) {
        Reset-CenarioI; Set-CenarioRemocaoT
        if ($null -ne $resp) { Set-RespostasT @($resp) } else { Set-RespostasT @() }
        Invoke-RemocaoTrabalhosTravados
        $st = Get-StatusT 'Impressão (trabalhos travados)'; $k = if ($null -eq $resp) { 'EOF' } else { "'$resp'" }
        $r[$k] = $st -and ($st.Status -eq 'IGNORADO') -and ($st.Motivo -eq 'cancelado pelo operador') -and ((Get-Chamadas 'Remove-PrintJob*') -eq 0) -and ((Get-Chamadas 'Pergunta:*') -eq 1) -and
                 (@(@($Script:JobsT.Values) | ForEach-Object { @($_) } | Where-Object { $_.Removido }).Count -eq 0) -and (Test-LogT 'cancelada na confirmação' 'OK')
    }
    Test-TudoT $r }

Test-Caso -Id 'I13' -Tipo Reproducao 'Remover travados com FALHA PARCIAL: Remove-PrintJob falha em 1 de 3 — os outros 2 são tentados e removidos (cada um no seu try); a fila é relida por TENTATIVAS (4 leituras, 3 Start-Sleep, nenhum relógio) e o que ficou é PARCIAL com efeito Parcial (2 confirmados, 1 não), próximo passo "item 3" e AVISO só com contagens' {
    Reset-CenarioI; Set-CenarioRemocaoT -RemocaoFalha @(('{0}:6' -f $Script:ImpA)); Set-RespostasT @('LIMPAR 3')
    Invoke-RemocaoTrabalhosTravados
    $st = Get-StatusT 'Impressão (trabalhos travados)'
    $rem = @($Script:OrdemT | Where-Object { $_ -like 'RemoveJob:*' })
    Test-TudoT ([ordered]@{
        tresTentados = ($rem.Count -eq 3); doisRemovidos = $Script:JobsT[$Script:ImpA][0].Removido -and $Script:JobsT[$Script:ImpB][0].Removido -and (-not $Script:JobsT[$Script:ImpA][1].Removido)
        status = $st -and ($st.Status -eq 'PARCIAL') -and ($st.Resultado -eq 'RemocaoParcial') -and ($st.Efeito -eq 'Parcial') -and ($st.EfeitosConfirmados -eq 2) -and ($st.EfeitosNaoRealizados -eq 1) -and -not $st.Realizado
        motivo = $st -and ($st.Motivo -match 'restantes: 1') -and ($st.Motivo -match 'próximo passo: reinicie o Spooler com a limpeza da fila \(item 3\)')
        tentativas = ((Get-Chamadas 'Get-Printer') -eq 5) -and ((Get-Chamadas 'Start-Sleep') -eq 3)
        aviso = (Test-LogT '2 de 3 trabalho\(s\) travado\(s\) removido\(s\)' 'AVISO') -and (Test-LogT ('Remove-PrintJob falhou: ' + [regex]::Escape($Script:ImpA) + ' — trabalho 6') 'INFO') }) (@($Script:Log | Select-Object -Last 2) -join ' | ') }

Test-Caso -Id 'I14' -Tipo Reproducao 'Remover travados: nada travado = CONCLUÍDO/NadaAFazer sem pergunta; impressoras não consultadas = FALHOU (nunca "nada a fazer"); fila não lida sem travados nas outras = FALHOU; fila não lida COM travados nas outras = remove os conhecidos e fica PARCIAL (plano avisa); trabalho que continua "excluindo" = PARCIAL com "em exclusão"; Remove-PrintJob indisponível = FALHOU sem ler nada' {
    $r = [ordered]@{}
    Reset-CenarioI; New-FilaFalsaT; Set-ServicosT @{ Spooler = @{ Status = 'Running' } }
    Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpA -Fila 1) -Trabalhos @{ $Script:ImpA = @(New-TrabalhoT 1 'Normal' 3) }
    Invoke-RemocaoTrabalhosTravados; $st = Get-StatusT 'Impressão (trabalhos travados)'
    $r['nadaAFazer'] = $st -and ($st.Status -eq 'CONCLUÍDO') -and ($st.Resultado -eq 'NadaAFazer') -and ($st.Efeito -eq 'Nenhum') -and ((Get-Chamadas 'Pergunta:*') -eq 0) -and ((Get-Chamadas 'Remove-PrintJob*') -eq 0)
    Reset-CenarioI; New-FilaFalsaT; Set-ServicosT @{ Spooler = @{ Status = 'Running' } }
    Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpA -Fila 1) -FalhaImpressoras
    Invoke-RemocaoTrabalhosTravados; $st = Get-StatusT 'Impressão (trabalhos travados)'
    $r['consultaFalhou'] = $st -and ($st.Status -eq 'FALHOU') -and ($st.Resultado -eq 'ConsultaFalhou') -and ((Get-Chamadas 'Pergunta:*') -eq 0)
    Reset-CenarioI; New-FilaFalsaT; Set-ServicosT @{ Spooler = @{ Status = 'Running' } }
    Set-CenarioImpressaoT -Impressoras @((New-ImpressoraT $Script:ImpA -Fila 1), (New-ImpressoraT $Script:ImpB -Fila 1)) -Trabalhos @{ $Script:ImpA = @(New-TrabalhoT 1 'Normal' 3); $Script:ImpB = @(New-TrabalhoT 2 'Error' 3) } -FilasFalha @($Script:ImpB)
    Invoke-RemocaoTrabalhosTravados; $st = Get-StatusT 'Impressão (trabalhos travados)'
    $r['filaNaoLidaSemTravados'] = $st -and ($st.Status -eq 'FALHOU') -and ($st.Resultado -eq 'ConsultaFalhou') -and ((Get-Chamadas 'Pergunta:*') -eq 0) -and ($st.Motivo -match 'fila não consultada em 1 impressora')
    Reset-CenarioI; Set-CenarioRemocaoT -FilasFalha @($Script:ImpB); Set-RespostasT @('LIMPAR 2')
    Invoke-RemocaoTrabalhosTravados; $st = Get-StatusT 'Impressão (trabalhos travados)'; $tx = Get-TextoCorridoT @(@($Script:TelasT) | ForEach-Object { $_ })
    $r['filaNaoLidaComTravados'] = $st -and ($st.Status -eq 'PARCIAL') -and ($st.EfeitosConfirmados -eq 2) -and ($st.Motivo -match 'filas não lidas antes da remoção: 1') -and ($st.Motivo -match 'item 1') -and
                                   $tx.Contains('[SEM DADO] 1 fila(s) não puderam ser lidas')
    Reset-CenarioI; Set-CenarioRemocaoT -RemocaoPendente @(('{0}:5' -f $Script:ImpA)); Set-RespostasT @('LIMPAR 3')
    Invoke-RemocaoTrabalhosTravados; $st = Get-StatusT 'Impressão (trabalhos travados)'
    $r['emExclusao'] = $st -and ($st.Status -eq 'PARCIAL') -and ($st.Motivo -match 'restantes: 1 \(em exclusão: 1\)') -and (@($st.Evidencias) -contains 'em exclusão: 1')
    Reset-CenarioI; Set-Mock 'Test-ComandoDisponivel' { param([string]$Nome) $Nome -ne 'Remove-PrintJob' }
    Invoke-RemocaoTrabalhosTravados; $st = Get-StatusT 'Impressão (trabalhos travados)'
    $r['semRemovePrintJob'] = $st -and ($st.Status -eq 'FALHOU') -and ($st.Motivo -eq 'Remove-PrintJob indisponível') -and ((Get-Chamadas 'Get-Printer') -eq 0)
    Test-TudoT $r }

Test-Caso -Id 'I15' -Tipo Positivo 'Reiniciar o Spooler (máquina de estados + pasta falsa): plano com os dependentes, os arquivos, "Os trabalhos de TODAS as impressoras deste computador são perdidos", o aviso da compartilhada e "O computador NÃO é reiniciado"; "SPOOLER" exato; para DepA e DepB (DepC parado fica), para o Spooler (sondagem por tentativas), apaga SÓ os .SHD/.SPL do 1º nível (o .TMP e a subpasta com .SHD ficam), inicia o Spooler e religa DepB e DepA (ordem inversa); CONCLUÍDO/SpoolerReiniciado' {
    Reset-CenarioI; Set-CenarioSpoolerT; Set-RespostasT @('SPOOLER')
    Invoke-ReinicioSpooler
    $st = Get-StatusT 'Impressão (Spooler)'; $tx = Get-TextoCorridoT @(@($Script:TelasT) | ForEach-Object { $_ })
    Test-TudoT ([ordered]@{
        ordem = Test-SequenciaIgual -Real (Get-OrdemT) -Esperado @('Stop:DepA', 'Stop:DepB', 'Stop:Spooler', 'Start:Spooler', 'Start:DepB', 'Start:DepA')
        soShdSpl = Test-SequenciaIgual (Get-ArquivosFilaT) $Script:SoSobramT
        status = $st -and ($st.Status -eq 'CONCLUÍDO') -and ($st.Resultado -eq 'SpoolerReiniciado') -and $st.Realizado -and ($st.Efeito -eq 'Confirmado') -and ($st.ItensProcessados -eq 3)
        pedido = $st -and $st.Solicitado; trava = ((Get-Chamadas 'Enter-BloqueioManutencao') -eq 1)
        servicosNoFim = ($Script:SvcT['Spooler'].Status -eq 'Running') -and ($Script:SvcT['DepA'].Status -eq 'Running') -and ($Script:SvcT['DepB'].Status -eq 'Running') -and ($Script:SvcT['DepC'].Status -eq 'Stopped')
        sondagem = ((Get-Chamadas 'Start-Sleep') -ge 3) -and ((Get-Chamadas 'Tempo:30') -eq 3)
        plano = $tx.Contains('1. Para os serviços dependentes em execução, nesta ordem: DepA, DepB.') -and $tx.Contains('religa os dependentes na ordem inversa (DepB, DepA)') -and
                $tx.Contains('3 arquivo(s)') -and $tx.Contains('Os trabalhos de TODAS as impressoras deste computador são perdidos') -and
                $tx.Contains('[AVISO] 1 impressora(s) compartilhada(s) por este computador') -and $tx.Contains('O computador NÃO é reiniciado.')
        pergunta = ((Get-Chamadas "Pergunta:*'SPOOLER'*") -eq 1)
        evidencias = $st -and ((@($st.Evidencias) -join '|') -ceq 'spooler no fim: Running|dependentes parados: 2|dependentes que não voltaram: 0|arquivos .SHD/.SPL apagados: 3|não apagados: 0|restantes: 0') }) ((Get-OrdemT) -join ',') }

Test-Caso -Id 'I16' -Tipo Reproducao 'Spooler que NÃO PARA no prazo: (a) continua em execução — 60 leituras por TENTATIVAS (o Start-Sleep dos testes não espera), FALHOU/ParadaFalhou, NADA apagado e DepA/DepB religados (inversa); (b) fica "parando" — FALHOU/SpoolerParado com o próximo passo "inicie o serviço Spooler (services.msc)", nada apagado e o Spooler não é forçado' {
    Reset-CenarioI; Set-CenarioSpoolerT -Spooler @{ NaoPara = 'Ignora' }; Set-RespostasT @('SPOOLER')
    Invoke-ReinicioSpooler
    $a = Get-StatusT 'Impressão (Spooler)'; $ordA = @(Get-OrdemT); $filaA = @(Get-ArquivosFilaT); $leit = Get-Chamadas 'Get-Service:Spooler'; $dormiu = Get-Chamadas 'Start-Sleep'
    $depsA = ($Script:SvcT['DepA'].Status -eq 'Running') -and ($Script:SvcT['DepB'].Status -eq 'Running')
    Reset-CenarioI; Set-CenarioSpoolerT -Spooler @{ NaoPara = 'Pendente' }; Set-RespostasT @('SPOOLER')
    Invoke-ReinicioSpooler
    $b = Get-StatusT 'Impressão (Spooler)'; $ordB = @(Get-OrdemT)
    Test-TudoT ([ordered]@{
        aStatus = $a -and ($a.Status -eq 'FALHOU') -and ($a.Resultado -eq 'ParadaFalhou') -and ($a.Motivo -match 'não parou no prazo \(30 s\)') -and ($a.Motivo -match 'nada foi apagado') -and ($a.Efeito -eq 'Nenhum')
        aNadaApagado = Test-SequenciaIgual $filaA @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD')
        aReligados = (Test-SequenciaIgual -Real $ordA -Esperado @('Stop:DepA', 'Stop:DepB', 'Stop:Spooler', 'Start:DepB', 'Start:DepA')) -and $depsA
        aTentativas = ($leit -ge 61) -and ($dormiu -ge 59)
        bStatus = $b -and ($b.Status -eq 'FALHOU') -and ($b.Resultado -eq 'SpoolerParado') -and ($b.Motivo -match 'próximo passo: inicie o serviço Spooler \(services\.msc\)') -and ($b.Motivo -match 'nada foi apagado')
        bNadaApagado = Test-SequenciaIgual (Get-ArquivosFilaT) @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD')
        bSemStartSpooler = ($ordB -notcontains 'Start:Spooler') -and ($ordB -contains 'Start:DepB') }) ('a: {0} | b: {1}' -f ($ordA -join ','), ($ordB -join ',')) }

Test-Caso -Id 'I17' -Tipo Reproducao 'Spooler que NÃO VOLTA: a fila foi limpa (só .SHD/.SPL), mas o Spooler continua parado no fim = FALHOU/SpoolerParado com o próximo passo "inicie o serviço Spooler (services.msc)", efeito Parcial (arquivos apagados), evidência "spooler no fim: Stopped"; os dependentes não voltam e são contados' {
    Reset-CenarioI; Set-CenarioSpoolerT -Spooler @{ NaoInicia = $true }; Set-RespostasT @('SPOOLER')
    Invoke-ReinicioSpooler
    $st = Get-StatusT 'Impressão (Spooler)'
    Test-TudoT ([ordered]@{
        status = $st -and ($st.Status -eq 'FALHOU') -and ($st.Resultado -eq 'SpoolerParado') -and ($st.Motivo -match 'próximo passo: inicie o serviço Spooler \(services\.msc\)') -and ($st.Efeito -eq 'Parcial') -and -not $st.Realizado
        filaLimpa = Test-SequenciaIgual (Get-ArquivosFilaT) $Script:SoSobramT
        evidencias = $st -and (@($st.Evidencias) -contains 'spooler no fim: Stopped') -and (@($st.Evidencias) -contains 'dependentes que não voltaram: 2')
        erroNoLog = (Test-LogT 'Reinício do Spooler: o Spooler não está em execução no fim' 'ERRO') }) ((Get-OrdemT) -join ',') }

Test-Caso -Id 'I18' -Tipo Contrato 'Reiniciar o Spooler: confirmação EXATA "SPOOLER" — "spooler", "SPOOLE", "SPOOLER AGORA", ENTER e EOF = IGNORADO, uma pergunta, nenhum Stop/Start-Service e a fila intacta' {
    $r = [ordered]@{}
    foreach ($resp in @('spooler', 'SPOOLE', 'SPOOLER AGORA', '', $null)) {
        Reset-CenarioI; Set-CenarioSpoolerT
        if ($null -ne $resp) { Set-RespostasT @($resp) } else { Set-RespostasT @() }
        Invoke-ReinicioSpooler
        $st = Get-StatusT 'Impressão (Spooler)'; $k = if ($null -eq $resp) { 'EOF' } else { "'$resp'" }
        $r[$k] = $st -and ($st.Status -eq 'IGNORADO') -and ((Get-Chamadas 'Stop-Service*') -eq 0) -and ((Get-Chamadas 'Start-Service*') -eq 0) -and ((Get-Chamadas 'Pergunta:*') -eq 1) -and
                 (Test-SequenciaIgual (Get-ArquivosFilaT) @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD'))
    }
    Test-TudoT $r }

Test-Caso -Id 'I19' -Tipo Contrato 'Reiniciar o Spooler SEM NENHUMA chamada com efeito: Auditoria = NÃO APLICÁVEL; Simulação = SIMULADO com "[SIMULAÇÃO]" no log; sem operador ($NaoPausar ou $Silencioso), sem administrador e com outra instância = BLOQUEADO — nenhuma leitura (guardas no lugar), nenhuma pergunta e a fila falsa intacta' {
    $casos = [ordered]@{
        auditoria  = @({ $Script:Estado.ModoEfetivo = 'Auditoria' }, 'NÃO APLICÁVEL', 0)
        simulacao  = @({ $Script:Estado.Simulacao = $true }, 'SIMULADO', 0)
        naoPausar  = @({ $Script:NaoPausar = $true }, 'BLOQUEADO', 0)
        silencioso = @({ $Script:Silencioso = $true }, 'BLOQUEADO', 0)
        semAdm     = @({ $Script:Ambiente.Administrador = $false }, 'BLOQUEADO', 0)
        trava      = @({ Set-Mock 'Enter-BloqueioManutencao' { Add-Chamada 'Trava'; $false } }, 'BLOQUEADO', 1) }
    $r = [ordered]@{}
    foreach ($k in $casos.Keys) {
        Reset-CenarioI; New-FilaFalsaT; $antes = @(Get-ArquivosFilaT); Clear-Chamadas
        & $casos[$k][0]
        Invoke-ReinicioSpooler
        $st = Get-StatusT 'Impressão (Spooler)'
        $r[$k] = $st -and ($st.Status -eq $casos[$k][1]) -and (@($Script:Chamadas).Count -eq $casos[$k][2]) -and (Test-SequenciaIgual @(Get-ArquivosFilaT) $antes) -and -not $st.Realizado
        if ($k -eq 'simulacao') { $r['logSimulacao'] = Test-LogT '^\[SIM\] \[SIMULAÇÃO\] Seriam parados os serviços dependentes' }
    }
    Test-TudoT $r }

Test-Caso -Id 'I20' -Tipo Reproducao 'Reiniciar o Spooler: recusas ANTES de tocar em qualquer serviço — Spooler desativado, em transição (StartPending), Registro ilegível (pasta não lida), pasta fora do Windows, pasta inexistente, a própria System32 e caminho de rede = BLOQUEADO; Get-Service que falha = FALHOU — nenhum Stop/Start-Service, nenhuma pergunta e a fila intacta' {
    $fora = Join-Path $Script:H.TmpBase 'ForaDoWindows\PRINTERS'; New-FilaFalsaT -Pasta $fora
    $casos = [ordered]@{
        desativado   = @(@{ Spooler = @{ Status = 'Stopped'; StartType = 'Disabled' } }, 'BLOQUEADO', 'desativado')
        transicao    = @(@{ Spooler = @{ Status = 'StartPending' } }, 'BLOQUEADO', 'em transição')
        registro     = @(@{ Registro = 'Falha' }, 'BLOQUEADO', 'pasta da fila não lida')
        foraWindows  = @(@{ Registro = $fora }, 'BLOQUEADO', 'fora da pasta do Windows')
        inexistente  = @(@{ Registro = (Join-Path $Script:RaizPadraoT 'Temp\NaoExiste') }, 'BLOQUEADO', 'não existe')
        system32     = @(@{ Registro = (Join-Path $Script:RaizPadraoT 'System32') }, 'BLOQUEADO', 'System32')
        rede         = @(@{ Registro = '\\servidor.invalid\fila' }, 'BLOQUEADO', 'relativo ou de rede')
        getServiceFalha = @(@{ Spooler = @{ FalhaGet = $true } }, 'FALHOU', 'consulta do serviço Spooler falhou') }
    $r = [ordered]@{}
    foreach ($k in $casos.Keys) {
        Reset-CenarioI; $d = $casos[$k][0]
        $p = @{}; if ($d.Spooler) { $p.Spooler = $d.Spooler }; if ($d.Registro) { $p.Registro = $d.Registro }
        Set-CenarioSpoolerT @p; $null = New-Item -ItemType Directory -Path (Join-Path $Script:RaizPadraoT 'System32') -Force
        Invoke-ReinicioSpooler
        $st = Get-StatusT 'Impressão (Spooler)'
        $r[$k] = $st -and ($st.Status -eq $casos[$k][1]) -and ($st.Motivo -match [regex]::Escape($casos[$k][2])) -and ((Get-Chamadas 'Stop-Service*') -eq 0) -and ((Get-Chamadas 'Start-Service*') -eq 0) -and
                 ((Get-Chamadas 'Pergunta:*') -eq 0) -and (Test-SequenciaIgual (Get-ArquivosFilaT) @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD')) -and
                 (Test-SequenciaIgual (Get-ArquivosFilaT -Pasta $fora) @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD'))
        if (-not $r[$k]) { Write-Host ('      {0}: {1} — {2}' -f $k, $(if ($st) { $st.Status } else { '(sem status)' }), $(if ($st) { $st.Motivo } else { '' })) -ForegroundColor Yellow }
    }
    Test-TudoT $r }

Test-Caso -Id 'I21' -Tipo Reproducao 'Reiniciar o Spooler com JUNÇÃO (sandbox): a pasta da fila é uma junção = BLOQUEADO (reparse); um ANCESTRAL ("spool") é junção = BLOQUEADO (cadeia desde a raiz do Windows) — nenhum serviço tocado e os .SHD/.SPL dos destinos intactos' {
    $r = [ordered]@{}; $links = @()
    try {
        Reset-CenarioI
        $Script:RaizT = Join-Path $Script:H.TmpBase 'WinJ1'; $alvo1 = Join-Path $Script:H.TmpBase 'AlvoJ1'
        New-FilaFalsaT -Pasta $alvo1; $null = New-Item -ItemType Directory -Path (Join-Path $Script:RaizT 'System32\spool') -Force
        $link1 = Join-Path $Script:RaizT 'System32\spool\PRINTERS'; $links += $link1
        if (-not (New-JunctionSandbox -Link $link1 -Destino $alvo1)) { Write-Host '      junção não criada neste ambiente' -ForegroundColor Yellow; return $false }
        Set-ServicosT @{ Spooler = @{ Status = 'Running' } }; Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpA -Fila 0); Set-RespostasT @('SPOOLER')
        Set-Mock 'Invoke-NativeCommand' { Add-Chamada 'Nativo'; [pscustomobject]@{ Saida = ''; Codigo = 0; Sucesso = $true } }
        Invoke-ReinicioSpooler; $st = Get-StatusT 'Impressão (Spooler)'
        $r['pastaJuncao'] = $st -and ($st.Status -eq 'BLOQUEADO') -and ($st.Motivo -match 'link, junção') -and ((Get-Chamadas 'Stop-Service*') -eq 0) -and ((Get-Chamadas 'Pergunta:*') -eq 0) -and
                            (Test-SequenciaIgual (Get-ArquivosFilaT -Pasta $alvo1) @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD'))
        Reset-CenarioI
        $Script:RaizT = Join-Path $Script:H.TmpBase 'WinJ2'; $alvo2 = Join-Path $Script:H.TmpBase 'AlvoJ2'
        New-FilaFalsaT -Pasta (Join-Path $alvo2 'PRINTERS'); $null = New-Item -ItemType Directory -Path (Join-Path $Script:RaizT 'System32') -Force
        $link2 = Join-Path $Script:RaizT 'System32\spool'; $links += $link2
        if (-not (New-JunctionSandbox -Link $link2 -Destino $alvo2)) { Write-Host '      junção não criada neste ambiente' -ForegroundColor Yellow; return $false }
        Set-ServicosT @{ Spooler = @{ Status = 'Running' } }; Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpA -Fila 0); Set-RespostasT @('SPOOLER')
        Set-Mock 'Invoke-NativeCommand' { Add-Chamada 'Nativo'; [pscustomobject]@{ Saida = ''; Codigo = 0; Sucesso = $true } }
        Invoke-ReinicioSpooler; $st = Get-StatusT 'Impressão (Spooler)'
        $r['ancestralJuncao'] = $st -and ($st.Status -eq 'BLOQUEADO') -and ($st.Motivo -match 'ancestral') -and ((Get-Chamadas 'Stop-Service*') -eq 0) -and ((Get-Chamadas 'Pergunta:*') -eq 0) -and
                                (Test-SequenciaIgual (Get-ArquivosFilaT -Pasta (Join-Path $alvo2 'PRINTERS')) @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD'))
    } finally { foreach ($l in $links) { Remove-JuncaoT $l }; $Script:RaizT = $Script:RaizPadraoT }
    Test-TudoT $r }

Test-Caso -Id 'I22' -Tipo Reproducao 'Reiniciar o Spooler: (a) Spooler PARADO desde o início (Manual) — não é parado de novo, a fila é limpa e ele é iniciado: CONCLUÍDO; (b) dependente que NÃO PARA — FALHOU/ParadaFalhou, o Spooler nunca é parado, nada apagado e o dependente já parado é religado' {
    Reset-CenarioI; Set-CenarioSpoolerT -Spooler @{ Status = 'Stopped'; StartType = 'Manual'; Deps = @('DepC') }; Set-RespostasT @('SPOOLER')
    Invoke-ReinicioSpooler
    $a = Get-StatusT 'Impressão (Spooler)'; $ordA = @(Get-OrdemT); $filaA = @(Get-ArquivosFilaT); $txA = Get-TextoCorridoT @(@($Script:TelasT) | ForEach-Object { $_ })
    Reset-CenarioI; Set-CenarioSpoolerT -DepB @{ FalhaStop = $true }; Set-RespostasT @('SPOOLER')
    Invoke-ReinicioSpooler
    $b = Get-StatusT 'Impressão (Spooler)'; $ordB = @(Get-OrdemT)
    Test-TudoT ([ordered]@{
        aOrdem = Test-SequenciaIgual -Real $ordA -Esperado @('Start:Spooler'); aFila = Test-SequenciaIgual $filaA $Script:SoSobramT
        aStatus = $a -and ($a.Status -eq 'CONCLUÍDO'); aPlano = $txA.Contains('2. O Spooler já está parado.')
        bOrdem = Test-SequenciaIgual -Real $ordB -Esperado @('Stop:DepA', 'Stop:DepB', 'Start:DepA')
        bStatus = $b -and ($b.Status -eq 'FALHOU') -and ($b.Resultado -eq 'ParadaFalhou') -and ($b.Motivo -match 'um serviço dependente não parou')
        bFila = Test-SequenciaIgual (Get-ArquivosFilaT) @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD')
        bServicos = ($Script:SvcT['Spooler'].Status -eq 'Running') -and ($Script:SvcT['DepA'].Status -eq 'Running') }) ('a: {0} | b: {1}' -f ($ordA -join ','), ($ordB -join ',')) }

Test-Caso -Id 'I23' -Tipo Reproducao 'Reiniciar o Spooler com um arquivo que NÃO SAI (em uso): os demais .SHD/.SPL são apagados, o Spooler e os dependentes voltam e o resultado é PARCIAL/ReinicioParcial ("1 arquivo(s) não apagado(s)", 1 restante), efeito Parcial' {
    Reset-CenarioI; Set-CenarioSpoolerT; Set-RespostasT @('SPOOLER')
    Set-Mock 'Remove-Item' { [CmdletBinding()] param([string]$LiteralPath, [switch]$Force, [switch]$Recurse)
        Add-Chamada ('RI:{0}' -f $LiteralPath)
        if (-not (Test-CaminhoPermitidoSandbox $LiteralPath)) { Register-Violacao 'Remove-Item' $LiteralPath; throw "fora da sandbox: $LiteralPath" }
        if ($LiteralPath -like '*\00001.SPL') { throw (New-Object System.IO.IOException 'arquivo em uso (simulado)') }
        Microsoft.PowerShell.Management\Remove-Item -LiteralPath $LiteralPath -Force:$Force -Recurse:$Recurse -ErrorAction Stop }
    Invoke-ReinicioSpooler
    $st = Get-StatusT 'Impressão (Spooler)'
    Test-TudoT ([ordered]@{
        status = $st -and ($st.Status -eq 'PARCIAL') -and ($st.Resultado -eq 'ReinicioParcial') -and ($st.Motivo -match '1 arquivo\(s\) não apagado\(s\)') -and ($st.Motivo -match '1 arquivo\(s\) \.SHD/\.SPL restante\(s\)') -and ($st.Efeito -eq 'Parcial') -and ($st.ItensProcessados -eq 2)
        fila = Test-SequenciaIgual (Get-ArquivosFilaT) @('00001.SPL', '00003.TMP', 'sub', 'sub\00009.SHD')
        servicos = ($Script:SvcT['Spooler'].Status -eq 'Running') -and ($Script:SvcT['DepA'].Status -eq 'Running') -and ($Script:SvcT['DepB'].Status -eq 'Running')
        soPrimeiroNivel = ((Get-Chamadas 'RI:*') -eq 3) -and ((Get-Chamadas 'RI:*\sub*') -eq 0) }) (@($Script:Chamadas | Where-Object { $_ -like 'RI:*' }) -join ' | ') }

Test-Caso -Id 'I24' -Tipo Contrato 'Renderizadores PUROS (submenu nos 4 modos e com mensagem, diagnóstico em 6 estados, plano dos travados e do Spooler) em larguras 20–160: toda linha <= Largura-1 (largura de exibição), também com nome de impressora longo sem espaço; a partir de 40 colunas o submenu tem [ 1] [ 2] [ 3] [ 0] e a nota da conta de execução, e os textos obrigatórios aparecem' {
    $longa = 'IMPRESSORA-SECRETA-COM-NOME-LONGO-SEM-ESPACOS-PARA-QUEBRAR-0123456789'
    $imps = @([pscustomobject]@{ Nome = $longa; Tipo = 'Local'; Porta = 'IP_192.168.100.200_1'; Driver = 'Driver Genérico de Impressão com Nome Comprido PCL6 v4'; Status = 'Error, PaperJam'; Trabalhos = 3; Compartilhada = $true },
              [pscustomobject]@{ Nome = $Script:ImpC; Tipo = 'Connection'; Porta = 'WSD-1234'; Driver = 'D'; Status = 'Offline'; Trabalhos = 9; Compartilhada = $false })
    $jobs = @((New-JobBrutoT $longa 1 'Error' 300), (New-JobBrutoT $longa 2 'Normal' 31), (New-JobBrutoT $longa 3 'Normal' 1))
    $c = { param($B) ConvertTo-EstadoImpressao -Bruto $B -AgoraUtc $Script:AgoraT -MinutosTravado 30 }
    $modelos = [ordered]@{ ok = (& $c (New-BrutoT)); travados = (& $c (New-BrutoT -Impressoras $imps -Trabalhos $jobs)); semDado = (& $c (New-BrutoT -SpOk $false -ImpOk $false -PastaOk $false))
        parado = (& $c (New-BrutoT -Estado 'Stopped')); desativado = (& $c (New-BrutoT -Estado 'Stopped' -Inicio 'Disabled'))
        filaFalha = (& $c (New-BrutoT -Impressoras $imps -Trabalhos $jobs -Falhas @([pscustomobject]@{ Impressora = $longa; Erro = 'fila inacessível com uma mensagem de erro comprida' }) -Reparse $true)) }
    $ruins = New-Object System.Collections.ArrayList; $conteudo = [ordered]@{}
    foreach ($w in 20, 24, 30, 40, 60, 80, 100, 120, 160) {
        foreach ($modo in 'adm', 'semAdm', 'sim', 'aud') {
            $l = New-Object System.Collections.ArrayList
            Add-LinhasMenuImpressao -Destino $l -Largura $w -Administrador ($modo -ne 'semAdm') -Simulacao ($modo -eq 'sim') -Auditoria ($modo -eq 'aud') -MinutosTravado 30 -Mensagem "Opção inválida: 'xyz-longo'. Digite 0 a 3."
            $n = Get-LargasT $l $w; if ($n) { [void]$ruins.Add("menu $modo L=$w ($n)") }
            if ($w -ge 40) {
                $ops = @(Get-OpcoesMenuTela -Linhas $l | ForEach-Object { $_.Numero })
                $tx = Get-TextoCorridoT $l
                $conteudo["menu-$modo-$w"] = ((@($ops) -join ',') -ceq '1,2,3,0') -and $tx.Contains('Impressoras vistas pela conta de execução: as conexões do usuário da sessão podem não aparecer.') -and $tx.Contains("Opção inválida: 'xyz-longo'. Digite 0 a 3.") -and
                    $(switch ($modo) { 'adm' { $tx.Contains('[CONFIRMAÇÃO] exige LIMPAR <n>') -and $tx.Contains('[CONFIRMAÇÃO] exige SPOOLER') } 'semAdm' { $tx.Contains('[ADM] requer administrador') } 'sim' { $tx.Contains('[SIMULADO] só registra o que faria') } default { $tx.Contains('[NÃO APLICÁVEL] modo Auditoria') } })
            }
        }
        foreach ($k in $modelos.Keys) {
            $l = New-Object System.Collections.ArrayList; Add-LinhasEstadoImpressao -Destino $l -Modelo $modelos[$k] -Largura $w
            $n = Get-LargasT $l $w; if ($n) { [void]$ruins.Add("estado $k L=$w ($n)") }
            if ($w -eq 120) { $conteudo["estado-$k"] = (Get-TextoCorridoT $l).Contains('Impressoras vistas pela conta de execução') -and ((Get-TextoCorridoT $l) -match '--- DIAGNÓSTICO DA IMPRESSÃO ---') }
            foreach ($tipo in 'Trabalhos', 'Spooler') {
                $l = New-Object System.Collections.ArrayList; Add-LinhasPlanoImpressao -Destino $l -Modelo $modelos[$k] -Tipo $tipo -Largura $w
                $n = Get-LargasT $l $w; if ($n) { [void]$ruins.Add("plano $tipo $k L=$w ($n)") }
            }
        }
    }
    $lt = New-Object System.Collections.ArrayList; Add-LinhasEstadoImpressao -Destino $lt -Modelo $modelos['travados'] -Largura 120; $txt = Get-TextoCorridoT $lt
    $lsd = New-Object System.Collections.ArrayList; Add-LinhasEstadoImpressao -Destino $lsd -Modelo $modelos['semDado'] -Largura 120; $txsd = Get-TextoCorridoT $lsd
    $lp = New-Object System.Collections.ArrayList; Add-LinhasPlanoImpressao -Destino $lp -Modelo $modelos['travados'] -Tipo 'Spooler' -Largura 80; $txp = Get-TextoCorridoT $lp
    $conteudo['diagnostico'] = $txt.Contains($longa) -and $txt.Contains('COMPARTILHADA') -and $txt.Contains('Erro, Papel atolado') -and $txt.Contains('2 travado(s)') -and $txt.Contains('fila no servidor: 9') -and $txt.Contains('--- AVISOS ---')
    $conteudo['semDadoNuncaOk'] = $txsd.Contains('[SEM DADO] Serviço não consultado') -and $txsd.Contains('[SEM DADO] Impressoras não consultadas') -and $txsd.Contains('[SEM DADO] Não lida') -and -not $txsd.Contains('[OK]')
    $conteudo['planoSpooler'] = $txp.Contains('Os trabalhos de TODAS as impressoras deste computador são perdidos') -and $txp.Contains('O computador NÃO é reiniciado.') -and $txp.Contains('[AVISO] 1 impressora(s) compartilhada(s)')
    $conteudo['larguras'] = ($ruins.Count -eq 0)
    Test-TudoT $conteudo (@($ruins | Select-Object -First 6) -join ' | ') }

Test-Caso -Id 'I25' -Tipo Contrato 'Submenu (Show-MenuImpressao): 1, 2 e 3 despacham diagnóstico, remoção e reinício (origem Menu), cada um seguido de ENTER; 0 e ENTER vazio voltam; fim da entrada (EOF) volta SEM executar nada e sem laço; opção inválida = mensagem "Opção inválida: … Digite 0 a 3." na tela seguinte' {
    $roda = { param([object[]]$Resp)
        Reset-CenarioI; Set-RespostasT $Resp
        Set-Mock 'Show-EstadoImpressao' { param([string]$Origem = 'Menu') Add-Chamada ('Acao:1:{0}' -f $Origem); $null }
        Set-Mock 'Invoke-RemocaoTrabalhosTravados' { param([string]$Origem = 'Menu') Add-Chamada ('Acao:2:{0}' -f $Origem) }
        Set-Mock 'Invoke-ReinicioSpooler' { param([string]$Origem = 'Menu') Add-Chamada ('Acao:3:{0}' -f $Origem) }
        Set-Mock 'Wait-Enter' { Add-Chamada 'Wait-Enter' }
        $null = & { Show-MenuImpressao } 6> $null
        [pscustomobject]@{ Acoes = @($Script:Chamadas | Where-Object { $_ -like 'Acao:*' }); Esperas = (Get-Chamadas 'Wait-Enter'); Telas = @($Script:TelasT); Perguntas = (Get-Chamadas 'Pergunta:*') } }
    $t1 = & $roda @('1', '2', '3', '0'); $t2 = & $roda @(''); $t3 = & $roda @(); $t4 = & $roda @('x', '0'); $t5 = & $roda @('16', '9', '0'); $t6 = & $roda @('opcao-muito-comprida-demais', '0')
    $tela2de4 = if (@($t4.Telas).Count -ge 2) { Get-TextoCorridoT $t4.Telas[1] } else { '' }; $tela1de4 = if (@($t4.Telas).Count -ge 1) { Get-TextoCorridoT $t4.Telas[0] } else { '' }
    $tela2de6 = if (@($t6.Telas).Count -ge 2) { Get-TextoCorridoT $t6.Telas[1] } else { '' }
    Test-TudoT ([ordered]@{
        despacho = (Test-SequenciaIgual -Real $t1.Acoes -Esperado @('Acao:1:Menu', 'Acao:2:Menu', 'Acao:3:Menu')) -and ($t1.Esperas -eq 3) -and (@($t1.Telas).Count -eq 4) -and ($t1.Perguntas -eq 4)
        vazioVolta = ($t2.Acoes.Count -eq 0) -and (@($t2.Telas).Count -eq 1) -and ($t2.Perguntas -eq 1)
        eofVolta = ($t3.Acoes.Count -eq 0) -and (@($t3.Telas).Count -eq 1) -and ($t3.Perguntas -eq 1) -and ($t3.Esperas -eq 0)
        invalida = ($t4.Acoes.Count -eq 0) -and $tela2de4.Contains("Opção inválida: 'x'. Digite 0 a 3.") -and -not $tela1de4.Contains('Opção inválida')
        outrasInvalidas = ($t5.Acoes.Count -eq 0) -and (@($t5.Telas).Count -eq 3)
        truncada = $tela2de6.Contains("Opção inválida: 'opcao-muito-...'. Digite 0 a 3.") }) }

Test-Caso -Id 'I26' -Tipo Positivo 'Diagnóstico (Show-EstadoImpressao, somente leitura): CONCLUÍDO com o código no Resultado e evidências só com contagens; tela com Spooler, impressoras, trabalhos e pasta; uma linha de log LOCAL por impressora; fonte que falha = PARCIAL; todas = FALHOU; roda também em Auditoria e Simulação; $Silencioso = sem tela, com status; nada alterado' {
    $r = [ordered]@{}
    Reset-CenarioI; Set-CenarioRemocaoT -Compartilhada $true
    $m = Show-EstadoImpressao; $st = Get-StatusT 'Impressão (diagnóstico)'; $tx = Get-TextoCorridoT @(@($Script:TelasT) | ForEach-Object { $_ })
    $r['concluido'] = $st -and ($st.Status -eq 'CONCLUÍDO') -and ($st.Resultado -eq 'IMPRESSAO_TRABALHOS_TRAVADOS') -and $st.Realizado -and ($m.Codigo -eq 'IMPRESSAO_TRABALHOS_TRAVADOS') -and $st.Solicitado
    $r['evidencias'] = $st -and (@($st.Evidencias).Count -eq 4) -and (@($st.Evidencias)[1] -ceq 'impressoras: 3 (2 locais, 1 conexões, 1 compartilhadas, 0 com problema)') -and (@($st.Evidencias)[2] -ceq 'trabalhos: 4 (2 com erro, 3 travados; limite 30 min; filas não lidas: 0)')
    $r['tela'] = $tx.Contains('--- SPOOLER ---') -and $tx.Contains('--- IMPRESSORAS (3) ---') -and $tx.Contains('--- TRABALHOS NA FILA ---') -and $tx.Contains('--- PASTA DA FILA ---') -and $tx.Contains($Script:ImpA)
    $r['logLocal'] = (@($Script:Log | Where-Object { $_ -like '`[INFO`] Impressora: *' }).Count -eq 3) -and (Test-LogT ('Impressora: ' + [regex]::Escape($Script:ImpA) + ' \| Local') 'INFO')
    $r['nadaAlterado'] = ((Get-Chamadas 'Remove-PrintJob*') + (Get-Chamadas 'Stop-Service*') + (Get-Chamadas 'Start-Service*') + (Get-Chamadas 'Pergunta:*')) -eq 0
    Reset-CenarioI; Set-CenarioRemocaoT -FilasFalha @($Script:ImpB)
    $null = Show-EstadoImpressao; $st = Get-StatusT 'Impressão (diagnóstico)'
    $r['parcial'] = $st -and ($st.Status -eq 'PARCIAL') -and ($st.Motivo -eq 'não consultado: trabalhos') -and ($st.Resultado -eq 'IMPRESSAO_TRABALHOS_TRAVADOS')
    Reset-CenarioI; New-FilaFalsaT; Set-ServicosT @{ Spooler = @{ Status = 'Running'; FalhaGet = $true } }; Set-CenarioImpressaoT -FalhaImpressoras -Registro 'Falha'
    $null = Show-EstadoImpressao; $st = Get-StatusT 'Impressão (diagnóstico)'
    $r['falhou'] = $st -and ($st.Status -eq 'FALHOU') -and ($st.Resultado -eq 'IMPRESSAO_SEM_DADO')
    foreach ($modo in 'Auditoria', 'Simulacao') {
        Reset-CenarioI; Set-CenarioRemocaoT; if ($modo -eq 'Auditoria') { $Script:Estado.ModoEfetivo = 'Auditoria' } else { $Script:Estado.Simulacao = $true }
        $null = Show-EstadoImpressao; $st = Get-StatusT 'Impressão (diagnóstico)'
        $r["modo$modo"] = $st -and ($st.Status -eq 'CONCLUÍDO') -and ((Get-Chamadas 'Get-Printer') -eq 1)
    }
    Reset-CenarioI; Set-CenarioRemocaoT; $Script:Silencioso = $true
    $null = Show-EstadoImpressao; $st = Get-StatusT 'Impressão (diagnóstico)'
    $r['silencioso'] = $st -and ($st.Status -eq 'CONCLUÍDO') -and (@($Script:TelasT).Count -eq 0)
    Test-TudoT $r }

Test-Caso -Id 'I27' -Tipo Contrato 'Estrutura: 26-Impressao e 26b-Impressao-Acoes com no máximo 600 linhas, UTF-8 com BOM e CRLF, cabeçalho do projeto e "Só definições"; só definições no nível superior; toda função com ajuda PURA/EFEITO/AÇÃO; carregadas pelo .psm1 depois da 23 (26 e logo 26b); as 21 funções nelas e o laço do submenu (Show-MenuImpressao) na 14e-Menus, uma vez só; nenhuma WaitForStatus, Restart-Computer/Stop-Computer, DocumentName ou UserName no código; funções puras sem Windows, $Host ou estado global (Get-ImpurezasFuncao)' {
    # 7.3.6 (antes do gate final) — no PACOTE o módulo vem num .psm1 só e Privado\ não existe: as partes são as regiões do
    # .psm1 (o texto de cada arquivo, conferido pelo SHA-256 na montagem; sem a quebra final, que volta aqui), na ordem de
    # carga, e o BOM e as quebras são os do .psm1 entregue. As mesmas asserções nos dois, como a Revisao735 V4 e a Revisao736
    # V4; na fonte, como antes.
    $r = [ordered]@{}; $funcs = @{}
    $mc = Get-ModuloCodigo -Caminho $ScriptPath; $regioes = [ordered]@{}
    if ($mc.Empacotado) {
        . (Join-Path $raiz 'Tools\New-BundleModulo.ps1') -SomenteFuncoes
        $bPsm = [IO.File]::ReadAllBytes($mc.ModuloRaiz); $tPsm = [Text.Encoding]::UTF8.GetString($bPsm, 3, $bPsm.Length - 3)
        foreach ($g in @(Get-RegioesBundle -Texto (Get-TextoNormalizado $tPsm))) { $regioes[$g.Nome] = "$($g.Texto)" }
    }
    foreach ($arq in @(@('26-Impressao.ps1', '# 26-Impressao'), @('26b-Impressao-Acoes.ps1', '# 26b-Impressao-Acoes'))) {
        if ($mc.Empacotado) {
            if (-not $regioes.Contains($arq[0])) { $r[$arq[0]] = $false; continue }
            $p = $null; $b = $bPsm; $txt = $regioes[$arq[0]] + "`r`n"; $txtQ = $tPsm
        } else {
            $p = Join-Path $Script:PrivT $arq[0]
            if (-not [IO.File]::Exists($p)) { $r[$arq[0]] = $false; continue }
            $b = [IO.File]::ReadAllBytes($p); $txt = [Text.Encoding]::UTF8.GetString($b, 3, $b.Length - 3); $txtQ = $txt
        }
        $linhas = @($txt -split "`r`n")
        $tk = $null; $er = $null
        $ast = if ($p) { [System.Management.Automation.Language.Parser]::ParseFile($p, [ref]$tk, [ref]$er) } else { [System.Management.Automation.Language.Parser]::ParseInput($txt, [ref]$tk, [ref]$er) }
        $defs = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
        $fs = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))
        foreach ($f in $fs) { $funcs[$f.Name] = $f }
        $semAjuda = @($fs | Where-Object { $c = if ($_.Body.Extent.Text -match '<#([\s\S]*?)#>') { $Matches[1] } else { '' }; $c -cnotmatch '(PURA|EFEITO|AÇÃO) \(' } | ForEach-Object { $_.Name })
        $proib = @($ast.FindAll({ param($n) ($n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and "$($n.Member)" -eq 'WaitForStatus') -or
            ($n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -in 'Restart-Computer', 'Stop-Computer') -or
            ($n -is [System.Management.Automation.Language.MemberExpressionAst] -and "$($n.Member)" -in 'DocumentName', 'UserName') }, $true))
        $r[$arq[0]] = ($b.Length -gt 3) -and ($b[0] -eq 0xEF) -and ($b[1] -eq 0xBB) -and ($b[2] -eq 0xBF) -and (-not ($txtQ -replace "`r`n", '').Contains("`n")) -and ($linhas.Count -le 601) -and
                      ($linhas[0] -ceq '# Manutenção Windows Unificada — módulo ManutencaoWindows') -and ($linhas[1] -ceq $arq[1]) -and ($linhas[2] -like '# 7.3.6 — *') -and
                      $txt.Contains('Só definições: nada é executado ao carregar.') -and ($er.Count -eq 0) -and ($defs.Count -eq 0) -and ($semAjuda.Count -eq 0) -and ($proib.Count -eq 0)
        if (-not $r[$arq[0]]) { Write-Host ('      {0}: {1} linhas, sem ajuda: {2}, proibidos: {3}, nível superior: {4}' -f $arq[0], $linhas.Count, ($semAjuda -join ','), $proib.Count, $defs.Count) -ForegroundColor Yellow }
    }
    if ($mc.Empacotado) { $lista = @($regioes.Keys) } else {
        $tk = $null; $er = $null; $psm = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $raiz 'Modulo\ManutencaoWindows\ManutencaoWindows.psm1'), [ref]$tk, [ref]$er)
        $at = $psm.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$Script:ArquivosModulo' }, $true)
        $lista = @($at.Right.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value }) }
    $i23 = [Array]::IndexOf($lista, '23-Selecao-SemBackup.ps1'); $i26 = [Array]::IndexOf($lista, '26-Impressao.ps1'); $i26b = [Array]::IndexOf($lista, '26b-Impressao-Acoes.ps1')
    $entre = if ($i23 -ge 0 -and $i26 -gt $i23) { @($lista[($i23 + 1)..($i26 - 1)] | Where-Object { $_ -and $_ -notmatch '^25' }) } else { @('x') }
    $r['psm1'] = ($i23 -ge 0) -and ($i26 -gt $i23) -and ($i26b -eq $i26 + 1) -and (($i26 -eq $i23 + 1) -or ($entre.Count -eq 0))
    $permitidos = @($Script:FuncoesPurasTela) + $Script:PurasImpT + @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'New-Object', 'Format-Bytes')
    $impuras = @(foreach ($n in $Script:PurasImpT) { if (-not $funcs.ContainsKey($n)) { "$n ausente" } else { $x = @(Get-ImpurezasFuncao -Funcao $funcs[$n] -Permitidos $permitidos); if ($x.Count) { '{0}: {1}' -f $n, ($x -join '; ') } } })
    $r['puras'] = ($impuras.Count -eq 0)
    $r['vinteEUmaFuncoes'] = ($funcs.Count -eq 21) -and -not $funcs.ContainsKey('Show-MenuImpressao')
    # 7.3.6 (integração) — o laço do submenu fica na 14e-Menus, ao lado de Show-MenuPoliticas (uma vez só, com a ajuda EFEITO)
    $tk = $null; $er = $null
    $a14 = if ($mc.Empacotado) { [System.Management.Automation.Language.Parser]::ParseInput("$($regioes['14e-Menus.ps1'])", [ref]$tk, [ref]$er) } else { [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $Script:PrivT '14e-Menus.ps1'), [ref]$tk, [ref]$er) }
    $m14 = @($a14.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq 'Show-MenuImpressao' }, $false))
    $r['submenuNa14e'] = ($m14.Count -eq 1) -and ($m14[0].Body.Extent.Text -match '<#([\s\S]*?)#>') -and ($Matches[1] -cmatch 'EFEITO \(')
    Test-TudoT $r (($impuras | Select-Object -First 3) -join ' | ') }

Test-Caso -Id 'I28' -Tipo Contrato -EsperaViolacao 'Guardas do Harness: Get-Printer, Get-PrintJob, Remove-PrintJob e Read-EstadoImpressao NÃO simulados lançam e registram violação (nenhuma impressora real é lida nem alterada pelos testes); estão nas listas GuardasBloqueio e FuncoesComEfeito' {
    Reset-CenarioI
    $n = 0
    foreach ($b in @({ Get-Printer }, { Get-PrintJob -PrinterName 'x' }, { Remove-PrintJob -PrinterName 'x' -ID 1 }, { Read-EstadoImpressao })) { try { $null = & $b } catch { $n++ } }
    ($n -eq 4) -and ($Script:GuardasBloqueio -contains 'Get-Printer') -and ($Script:GuardasBloqueio -contains 'Get-PrintJob') -and ($Script:GuardasBloqueio -contains 'Remove-PrintJob') -and ($Script:FuncoesComEfeito -contains 'Read-EstadoImpressao') }

# --- REVISÃO da 7.3.6 (revisor cético): R1–R4 (I29, I30, I31 e I38) = defeitos corrigidos; os demais = testes que deixavam mutantes vivos ---
Test-Caso -Id 'I29' -Tipo Reproducao 'Revisão R1 — impressora em ATENÇÃO ou com status DESCONHECIDO nunca dá IMPRESSAO_OK ("nenhum problema encontrado"): os 28 status do enum, vazio, nome e bit fora do enum, numa impressora só — Falha = IMPRESSAO_IMPRESSORA_COM_ERRO, Atencao = IMPRESSAO_IMPRESSORA_ATENCAO ("impressora pede atenção"), SemDado = IMPRESSAO_INCOMPLETO ("status de impressora desconhecido"), Conforme/Info = IMPRESSAO_OK; ordem com erro, travados, fila não lida e desconhecida; o item 1 com a impressora PAUSADA põe IMPRESSAO_IMPRESSORA_ATENCAO no Resultado e "[AVISO] Impressora pede atenção." na tela' {
    $c = { param($B) ConvertTo-EstadoImpressao -Bruto $B -AgoraUtc $Script:AgoraT -MinutosTravado 30 }
    $imp = { param([string]$St, [string]$Nome) [pscustomobject]@{ Nome = $Nome; Tipo = 'Local'; Porta = 'USB001'; Driver = 'D'; Status = $St; Trabalhos = 0; Compartilhada = $false } }
    $porNivel = @{ Falha = 'IMPRESSAO_IMPRESSORA_COM_ERRO'; Atencao = 'IMPRESSAO_IMPRESSORA_ATENCAO'; SemDado = 'IMPRESSAO_INCOMPLETO'; Conforme = 'IMPRESSAO_OK'; Info = 'IMPRESSAO_OK' }
    $lista = @('Normal', 'Paused', 'Error', 'PendingDeletion', 'PaperJam', 'PaperOut', 'ManualFeed', 'PaperProblem', 'Offline', 'IoActive', 'Busy', 'Printing', 'OutputBinFull', 'NotAvailable',
               'Waiting', 'Processing', 'Initializing', 'WarmingUp', 'TonerLow', 'NoToner', 'PagePunt', 'UserIntervention', 'OutOfMemory', 'DoorOpen', 'ServerUnknown', 'PowerSave',
               'ServerOffline', 'DriverUpdateNeeded', '', 'Desconhecido', '134217728')
    $ruins = @(foreach ($s in $lista) {
        $niv = (ConvertTo-StatusImpressora -Status $s).Nivel; $mm = & $c (New-BrutoT -Impressoras @(& $imp $s $Script:ImpA))
        $okIndevido = ($niv -ne 'Conforme' -and $niv -ne 'Info') -and (($mm.Codigo -eq 'IMPRESSAO_OK') -or ($mm.Nivel -eq 'Conforme') -or ($mm.Titulo -eq 'nenhum problema encontrado'))
        if (($mm.Codigo -cne $porNivel[$niv]) -or $okIndevido) { "'$s' ($niv) -> $($mm.Codigo)/$($mm.Nivel)" } })
    $pausada = & $c (New-BrutoT -Impressoras @(& $imp 'Paused' $Script:ImpA)); $desc = & $c (New-BrutoT -Impressoras @(& $imp 'Desconhecido' $Script:ImpA))
    $o1 = & $c (New-BrutoT -Impressoras @((& $imp 'Error' $Script:ImpA), (& $imp 'Paused' $Script:ImpB)))
    $o2 = & $c (New-BrutoT -Impressoras @(& $imp 'Paused' $Script:ImpA) -Trabalhos @(New-JobBrutoT $Script:ImpA 1 'Normal' 45))
    $o3 = & $c (New-BrutoT -Impressoras @((& $imp 'Paused' $Script:ImpA), (& $imp 'Normal' $Script:ImpB)) -Lidas @($Script:ImpA) -Falhas @([pscustomobject]@{ Impressora = $Script:ImpB; Erro = 'x' }))
    $o4 = & $c (New-BrutoT -Impressoras @((& $imp 'Paused' $Script:ImpA), (& $imp 'Desconhecido' $Script:ImpB)))
    $o5 = & $c (New-BrutoT -Impressoras @(& $imp 'Desconhecido' $Script:ImpA) -PastaOk $false)
    Reset-CenarioI; New-FilaFalsaT; Set-ServicosT @{ Spooler = @{ Status = 'Running' } }
    Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpB -Porta 'USB001' -Status 'Paused' -Fila 0)
    $m = Show-EstadoImpressao; $st = Get-StatusT 'Impressão (diagnóstico)'; $tx = Get-TextoCorridoT @(@($Script:TelasT) | ForEach-Object { $_ })
    Test-TudoT ([ordered]@{ tabela = ($ruins.Count -eq 0) -and ($lista.Count -eq 31)
        pausada = ($pausada.Codigo -ceq 'IMPRESSAO_IMPRESSORA_ATENCAO') -and ($pausada.Nivel -eq 'Atencao') -and ($pausada.Titulo -ceq 'impressora pede atenção') -and ($pausada.Contagens.ComProblema -eq 1)
        desconhecida = ($desc.Codigo -ceq 'IMPRESSAO_INCOMPLETO') -and ($desc.Nivel -eq 'SemDado') -and ($desc.Titulo -ceq 'status de impressora desconhecido')
        ordem = ($o1.Codigo -ceq 'IMPRESSAO_IMPRESSORA_COM_ERRO') -and ($o2.Codigo -ceq 'IMPRESSAO_TRABALHOS_TRAVADOS') -and ($o3.Codigo -ceq 'IMPRESSAO_IMPRESSORA_ATENCAO') -and
                ($o4.Codigo -ceq 'IMPRESSAO_IMPRESSORA_ATENCAO') -and ($o5.Codigo -ceq 'IMPRESSAO_INCOMPLETO') -and ($o5.Titulo -ceq 'consulta incompleta')
        itemUm = $st -and ($st.Status -eq 'CONCLUÍDO') -and ($st.Resultado -ceq 'IMPRESSAO_IMPRESSORA_ATENCAO') -and ($m.Codigo -ceq 'IMPRESSAO_IMPRESSORA_ATENCAO') -and (@($st.Evidencias)[1] -match ', 1 com problema\)')
        tela = $tx.Contains('[AVISO] Impressora pede atenção.') -and -not $tx.Contains('Nenhum problema encontrado') }) ($ruins -join '; ') }

Test-Caso -Id 'I30' -Tipo Reproducao 'Revisão R2 — plano do reinício do Spooler com a fila NÃO lida nunca diz "0 na fila": impressoras não consultadas = "(as filas não foram lidas; a pasta da fila tem 3 arquivo(s) .SHD/.SPL)" e "[SEM DADO] Impressoras não consultadas: não dá para saber se alguma é compartilhada…"; uma fila não lida = "(2 na fila das impressoras locais lidas; 1 fila(s) não lida(s))"; tudo lido continua "(2 na fila das impressoras locais)" com o [AVISO] da compartilhada; larguras 20–160 <= L-1; ponta a ponta: Spooler parado e Get-Printer falhando mostram o [SEM DADO] ANTES da confirmação' {
    $c = { param($B) ConvertTo-EstadoImpressao -Bruto $B -AgoraUtc $Script:AgoraT -MinutosTravado 30 }
    $imps = @([pscustomobject]@{ Nome = $Script:ImpA; Tipo = 'Local'; Porta = 'USB001'; Driver = 'D'; Status = 'Normal'; Trabalhos = 2; Compartilhada = $true },
              [pscustomobject]@{ Nome = $Script:ImpB; Tipo = 'Local'; Porta = 'USB002'; Driver = 'D'; Status = 'Normal'; Trabalhos = 1; Compartilhada = $false })
    $jobs = @((New-JobBrutoT $Script:ImpA 1 'Normal' 2), (New-JobBrutoT $Script:ImpA 2 'Normal' 3))
    $modelos = [ordered]@{ nada = (& $c (New-BrutoT -Estado 'Stopped' -Inicio 'Manual' -ImpOk $false))
        uma = (& $c (New-BrutoT -Impressoras $imps -Trabalhos $jobs -Lidas @($Script:ImpA) -Falhas @([pscustomobject]@{ Impressora = $Script:ImpB; Erro = 'x' })))
        tudo = (& $c (New-BrutoT -Impressoras $imps -Trabalhos $jobs)) }
    $tx = @{}; $largas = New-Object System.Collections.ArrayList
    foreach ($k in @($modelos.Keys)) {
        $l = New-Object System.Collections.ArrayList; Add-LinhasPlanoImpressao -Destino $l -Modelo $modelos[$k] -Tipo 'Spooler' -Largura 120; $tx[$k] = Get-TextoCorridoT $l
        foreach ($w in 20, 24, 30, 40, 60, 80, 100, 120, 160) {
            $l = New-Object System.Collections.ArrayList; Add-LinhasPlanoImpressao -Destino $l -Modelo $modelos[$k] -Tipo 'Spooler' -Largura $w
            $n = Get-LargasT $l $w; if ($n) { [void]$largas.Add("$k L=$w ($n)") } }
    }
    $semDado = '[SEM DADO] Impressoras não consultadas: não dá para saber se alguma é compartilhada por este computador'
    Reset-CenarioI; New-FilaFalsaT; Set-ServicosT @{ Spooler = @{ Status = 'Stopped'; StartType = 'Manual' } }
    Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpA -Fila 2 -Compartilhada $true) -FalhaImpressoras
    Invoke-ReinicioSpooler
    $st = Get-StatusT 'Impressão (Spooler)'; $tp = Get-TextoCorridoT @(@($Script:TelasT) | ForEach-Object { $_ })
    Test-TudoT ([ordered]@{
        nada = $tx['nada'].Contains('Os trabalhos de TODAS as impressoras deste computador são perdidos (as filas não foram lidas; a pasta da fila tem 3 arquivo(s) .SHD/.SPL).') -and $tx['nada'].Contains($semDado) -and -not $tx['nada'].Contains('0 na fila')
        uma = $tx['uma'].Contains('são perdidos (2 na fila das impressoras locais lidas; 1 fila(s) não lida(s)).') -and $tx['uma'].Contains('[AVISO] 1 impressora(s) compartilhada(s)') -and -not $tx['uma'].Contains('[SEM DADO]')
        tudo = $tx['tudo'].Contains('são perdidos (2 na fila das impressoras locais).') -and $tx['tudo'].Contains('[AVISO] 1 impressora(s) compartilhada(s)') -and -not $tx['tudo'].Contains('[SEM DADO]')
        larguras = ($largas.Count -eq 0)
        pontaAPonta = $st -and ($st.Status -eq 'IGNORADO') -and $tp.Contains($semDado) -and $tp.Contains('(as filas não foram lidas; a pasta da fila tem 3 arquivo(s) .SHD/.SPL)') -and -not $tp.Contains('0 na fila') -and
                      ((Get-Chamadas 'Stop-Service*') -eq 0) -and ((Get-Chamadas 'Start-Service*') -eq 0) -and (Test-SequenciaIgual (Get-ArquivosFilaT) @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD')) }) (@($largas | Select-Object -First 4) -join ' | ') }

Test-Caso -Id 'I31' -Tipo Reproducao 'Revisão R3 — Spooler PARADO na leitura que volta a executar enquanto o plano está na tela: o estado é conferido de novo ANTES de apagar — (a) voltou: nada é apagado, nenhum Stop/Start-Service, FALHOU/ParadaFalhou "não estava mais parado na hora da limpeza" e o Spooler continua em execução; (b) a conferência não lê o serviço: nada é apagado e o Spooler não é iniciado (FALHOU); (c) parado de verdade continua limpando e iniciando (como o I22a), com UMA leitura do Spooler a mais (4)' {
    $intacta = @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD')
    Reset-CenarioI; Set-CenarioSpoolerT -Spooler @{ Status = 'Stopped'; StartType = 'Manual'; Deps = @('DepC') }
    Set-Mock 'Read-Host' { param($Prompt) Add-Chamada ('Pergunta:{0}' -f $Prompt); $Script:SvcT['Spooler'].Status = 'Running'; 'SPOOLER' }
    Invoke-ReinicioSpooler
    $a = Get-StatusT 'Impressão (Spooler)'; $ordA = @(Get-OrdemT); $filaA = @(Get-ArquivosFilaT); $spA = $Script:SvcT['Spooler'].Status
    Reset-CenarioI; Set-CenarioSpoolerT -Spooler @{ Status = 'Stopped'; StartType = 'Manual'; Deps = @('DepC') }
    Set-Mock 'Read-Host' { param($Prompt) Add-Chamada ('Pergunta:{0}' -f $Prompt); $Script:SvcT['Spooler'].FalhaGet = $true; 'SPOOLER' }
    Invoke-ReinicioSpooler
    $b = Get-StatusT 'Impressão (Spooler)'; $ordB = @(Get-OrdemT); $filaB = @(Get-ArquivosFilaT)
    Reset-CenarioI; Set-CenarioSpoolerT -Spooler @{ Status = 'Stopped'; StartType = 'Manual'; Deps = @('DepC') }; Set-RespostasT @('SPOOLER')
    Invoke-ReinicioSpooler
    $c3 = Get-StatusT 'Impressão (Spooler)'; $ordC = @(Get-OrdemT); $leitC = Get-Chamadas 'Get-Service:Spooler'
    Test-TudoT ([ordered]@{
        aNadaApagado = Test-SequenciaIgual $filaA $intacta; aSemServico = ($ordA.Count -eq 0) -and ($spA -eq 'Running')
        aStatus = $a -and ($a.Status -eq 'FALHOU') -and ($a.Resultado -eq 'ParadaFalhou') -and ($a.Motivo -match 'não estava mais parado na hora da limpeza') -and ($a.Motivo -match 'nada foi apagado') -and ($a.Efeito -eq 'Nenhum')
        bNadaApagado = Test-SequenciaIgual $filaB $intacta; bStatus = $b -and ($b.Status -eq 'FALHOU') -and ($ordB -notcontains 'Start:Spooler')
        cLimpa = $c3 -and ($c3.Status -eq 'CONCLUÍDO') -and (Test-SequenciaIgual -Real $ordC -Esperado @('Start:Spooler')) -and (Test-SequenciaIgual (Get-ArquivosFilaT) $Script:SoSobramT) -and ($leitC -eq 4) }) ('a: {0} | b: {1} | c: {2} leituras' -f $(if ($a) { $a.Motivo } else { '-' }), $(if ($b) { $b.Motivo } else { '-' }), $leitC) }

Test-Caso -Id 'I32' -Tipo Reproducao 'Revisão (teste fraco: os mutantes M3/M4 sobreviviam) — pasta da fila TROCADA enquanto o plano está na tela (sandbox): (a) o ancestral "spool" vira junção para outra pasta com .SHD/.SPL — a revalidação de Remove-ArquivosFilaSpool (cadeia desde a raiz do Windows) recusa: nada é apagado no destino nem na pasta original, PARCIAL "pasta da fila recusada na revalidação (nada apagado)", Spooler e dependentes de volta; (b) a pasta some — recusada com "a pasta não existe" (Get-ValidacaoPastaSpool), nada apagado' {
    $r = [ordered]@{}; $intacta = @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD')
    $Script:SpoolI32 = Join-Path $Script:RaizPadraoT 'System32\spool'; $Script:OrigI32 = Join-Path $Script:RaizPadraoT 'System32\spool-original'
    $Script:AlvoI32 = Join-Path $Script:H.TmpBase 'AlvoJ3'; $Script:MovidaI32 = $Script:FilaT + '-movida'
    $desfaz = { $di = New-Object System.IO.DirectoryInfo $Script:SpoolI32
        if ($di.Exists -and (($di.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)) { [System.IO.Directory]::Delete($Script:SpoolI32) }
        if ([System.IO.Directory]::Exists($Script:OrigI32) -and -not [System.IO.Directory]::Exists($Script:SpoolI32)) { [System.IO.Directory]::Move($Script:OrigI32, $Script:SpoolI32) }
        if ([System.IO.Directory]::Exists($Script:MovidaI32) -and -not [System.IO.Directory]::Exists($Script:FilaT)) { [System.IO.Directory]::Move($Script:MovidaI32, $Script:FilaT) } }
    try {
        Reset-CenarioI; Set-CenarioSpoolerT; New-FilaFalsaT -Pasta (Join-Path $Script:AlvoI32 'PRINTERS')
        Set-Mock 'Invoke-NativeCommand' { Add-Chamada 'Nativo'; [pscustomobject]@{ Saida = ''; Codigo = 0; Sucesso = $true } }
        Set-Mock 'Read-Host' { param($Prompt) Add-Chamada ('Pergunta:{0}' -f $Prompt); [System.IO.Directory]::Move($Script:SpoolI32, $Script:OrigI32)
            if (-not (New-JunctionSandbox -Link $Script:SpoolI32 -Destino $Script:AlvoI32)) { Add-Chamada 'SemJuncao' }; 'SPOOLER' }
        Invoke-ReinicioSpooler; $st = Get-StatusT 'Impressão (Spooler)'
        if ((Get-Chamadas 'SemJuncao') -gt 0) { Write-Host '      junção não criada neste ambiente' -ForegroundColor Yellow; return $false }
        $r['aRecusada'] = $st -and ($st.Status -eq 'PARCIAL') -and ($st.Resultado -eq 'ReinicioParcial') -and ($st.Motivo -match 'pasta da fila recusada na revalidação \(nada apagado\)') -and ($st.Efeito -eq 'Nenhum') -and
                          (Test-LogT 'recusada na revalidação \(um ancestral da pasta é link/junção' 'AVISO')
        $r['aDestinoIntacto'] = Test-SequenciaIgual (Get-ArquivosFilaT -Pasta (Join-Path $Script:AlvoI32 'PRINTERS')) $intacta
        $r['aOriginalIntacta'] = Test-SequenciaIgual (Get-ArquivosFilaT -Pasta (Join-Path $Script:OrigI32 'PRINTERS')) $intacta
        $r['aServicos'] = (Test-SequenciaIgual -Real (Get-OrdemT) -Esperado @('Stop:DepA', 'Stop:DepB', 'Stop:Spooler', 'Start:Spooler', 'Start:DepB', 'Start:DepA')) -and ($Script:SvcT['Spooler'].Status -eq 'Running')
        & $desfaz
        Reset-CenarioI; Set-CenarioSpoolerT
        Set-Mock 'Read-Host' { param($Prompt) Add-Chamada ('Pergunta:{0}' -f $Prompt); [System.IO.Directory]::Move($Script:FilaT, $Script:MovidaI32); 'SPOOLER' }
        Invoke-ReinicioSpooler; $st = Get-StatusT 'Impressão (Spooler)'
        $r['bRecusada'] = $st -and ($st.Status -eq 'PARCIAL') -and ($st.Motivo -match 'pasta da fila recusada na revalidação \(nada apagado\)') -and (Test-LogT 'recusada na revalidação \(a pasta não existe\)' 'AVISO')
        $r['bNadaApagado'] = Test-SequenciaIgual (Get-ArquivosFilaT -Pasta $Script:MovidaI32) $intacta
    } finally { & $desfaz }
    Test-TudoT $r }

Test-Caso -Id 'I33' -Tipo Contrato 'Revisão (teste fraco: os mutantes M5/M6 sobreviviam) — o prazo da parada do Spooler é EXATAMENTE 60 leituras x 500 ms (30 s): Spooler que não para = 63 leituras do Spooler (1 coleta + 60 do prazo + 1 conferência + 1 releitura) e 61 esperas, TODAS de 500 ms (1 de DepA + 1 de DepB + 59 do prazo); a releitura da remoção espera 500 ms entre as 4 leituras (3 esperas)' {
    $dorme = { param([int]$Seconds = 0, [int]$Milliseconds = 0) Add-Chamada ('Dormir:{0}:{1}' -f $Seconds, $Milliseconds) }
    Reset-CenarioI; Set-CenarioSpoolerT -Spooler @{ NaoPara = 'Ignora' }; Set-RespostasT @('SPOOLER'); Set-Mock 'Start-Sleep' $dorme
    Invoke-ReinicioSpooler
    $st = Get-StatusT 'Impressão (Spooler)'; $leit = Get-Chamadas 'Get-Service:Spooler'; $d500 = Get-Chamadas 'Dormir:0:500'; $dTodas = Get-Chamadas 'Dormir:*'
    Reset-CenarioI; Set-CenarioRemocaoT -RemocaoFalha @(('{0}:6' -f $Script:ImpA)); Set-RespostasT @('LIMPAR 3'); Set-Mock 'Start-Sleep' $dorme
    Invoke-RemocaoTrabalhosTravados
    $r500 = Get-Chamadas 'Dormir:0:500'; $rTodas = Get-Chamadas 'Dormir:*'
    Reset-Mock 'Start-Sleep'
    Test-TudoT ([ordered]@{ status = $st -and ($st.Status -eq 'FALHOU') -and ($st.Resultado -eq 'ParadaFalhou')
        sessentaLeituras = ($leit -eq 63); esperas500 = ($d500 -eq 61) -and ($dTodas -eq 61); remocao500 = ($r500 -eq 3) -and ($rTodas -eq 3) }) ('leituras {0}; esperas de 500 ms {1} de {2}; remoção {3} de {4}' -f $leit, $d500, $dTodas, $r500, $rTodas) }

Test-Caso -Id 'I34' -Tipo Contrato 'Revisão (teste fraco: o mutante M20 sobrevivia) — a Simulação vem ANTES das travas de operador e de administrador (decisão documentada nas notas): nas duas ações, Simulação sem administrador, sem operador ($NaoPausar, $Silencioso) e sem os três = SIMULADO com "[SIMULAÇÃO]" no log, nenhuma chamada e a fila intacta; Auditoria continua NÃO APLICÁVEL mesmo com a Simulação ligada' {
    $r = [ordered]@{}
    foreach ($acao in 'Remocao', 'Spooler') {
        $mod = if ($acao -eq 'Remocao') { 'Impressão (trabalhos travados)' } else { 'Impressão (Spooler)' }
        foreach ($k in 'semAdm', 'naoPausar', 'silencioso', 'tudo') {
            Reset-CenarioI; New-FilaFalsaT; $antes = @(Get-ArquivosFilaT); Clear-Chamadas
            $Script:Estado.Simulacao = $true
            if ($k -eq 'semAdm' -or $k -eq 'tudo') { $Script:Ambiente.Administrador = $false }
            if ($k -eq 'naoPausar' -or $k -eq 'tudo') { $Script:NaoPausar = $true }
            if ($k -eq 'silencioso' -or $k -eq 'tudo') { $Script:Silencioso = $true }
            if ($acao -eq 'Remocao') { Invoke-RemocaoTrabalhosTravados } else { Invoke-ReinicioSpooler }
            $st = Get-StatusT $mod
            $r["$acao-$k"] = $st -and ($st.Status -eq 'SIMULADO') -and (@($Script:Chamadas).Count -eq 0) -and (Test-SequenciaIgual @(Get-ArquivosFilaT) $antes) -and (Test-LogT '^\[SIM\] \[SIMULAÇÃO\]')
        }
        Reset-CenarioI; Clear-Chamadas; $Script:Estado.Simulacao = $true; $Script:Estado.ModoEfetivo = 'Auditoria'
        if ($acao -eq 'Remocao') { Invoke-RemocaoTrabalhosTravados } else { Invoke-ReinicioSpooler }
        $st = Get-StatusT $mod
        $r["$acao-auditoria"] = $st -and ($st.Status -eq 'NÃO APLICÁVEL') -and (@($Script:Chamadas).Count -eq 0)
    }
    Test-TudoT $r }

Test-Caso -Id 'I35' -Tipo Reproducao 'Revisão (teste fraco: os mutantes M9/M9b/M36 sobreviviam) — arquivo da fila TROCADO depois da listagem, na conferência de cada arquivo (sandbox): (a) o 00001.SPL vira uma PASTA vazia entre o Get-ChildItem e o Get-Item — recusado e não apagado, os demais .SHD/.SPL apagados, PARCIAL/ReinicioParcial "1 arquivo(s) não apagado(s)" (sem restantes), efeito Parcial, log "recusado na conferência", Spooler e dependentes de volta; (b) a conferência vê o 00001.SPL como reparse point (dublê do Get-Item: link criado por outro processo; criar link de arquivo exige privilégio) — recusado, o arquivo fica e o motivo diz também "1 arquivo(s) .SHD/.SPL restante(s)"' {
    $r = [ordered]@{}; $spl = Join-Path $Script:FilaT '00001.SPL'; $st = $null
    $sobram = @('00001.SPL', '00003.TMP', 'sub', 'sub\00009.SHD')
    try {
        Reset-CenarioI; Set-CenarioSpoolerT; Set-RespostasT @('SPOOLER'); $Script:TrocouI35 = $false
        Set-Mock 'Get-Item' { [CmdletBinding()] param([string]$LiteralPath, [string]$Path, [switch]$Force)
            if (-not $Script:TrocouI35 -and "$LiteralPath" -like '*\PRINTERS\00001.SPL' -and (Test-CaminhoPermitidoSandbox $LiteralPath) -and [IO.File]::Exists($LiteralPath)) {
                $Script:TrocouI35 = $true; [IO.File]::Delete($LiteralPath); [void][IO.Directory]::CreateDirectory($LiteralPath); Add-Chamada 'TrocaI35' }
            Microsoft.PowerShell.Management\Get-Item @PSBoundParameters }
        Invoke-ReinicioSpooler; Reset-Mock 'Get-Item'
        $st = Get-StatusT 'Impressão (Spooler)'
        $r['aTrocou'] = ((Get-Chamadas 'TrocaI35') -eq 1)
        $r['aStatus'] = $st -and ($st.Status -eq 'PARCIAL') -and ($st.Resultado -eq 'ReinicioParcial') -and ($st.Motivo -match '1 arquivo\(s\) não apagado\(s\)') -and ($st.Motivo -notmatch 'restante') -and
                        ($st.Efeito -eq 'Parcial') -and ($st.ItensProcessados -eq 2)
        $r['aPastaFica'] = [IO.Directory]::Exists($spl) -and (Test-SequenciaIgual (Get-ArquivosFilaT) $sobram)
        $r['aLog'] = Test-LogT 'Fila: arquivo recusado na conferência \(não apagado\)' 'INFO'
        $r['aServicos'] = (Test-SequenciaIgual -Real (Get-OrdemT) -Esperado @('Stop:DepA', 'Stop:DepB', 'Stop:Spooler', 'Start:Spooler', 'Start:DepB', 'Start:DepA')) -and ($Script:SvcT['Spooler'].Status -eq 'Running')
        Reset-CenarioI; Set-CenarioSpoolerT; Set-RespostasT @('SPOOLER')
        Set-Mock 'Get-Item' { [CmdletBinding()] param([string]$LiteralPath, [string]$Path, [switch]$Force)
            $real = Microsoft.PowerShell.Management\Get-Item @PSBoundParameters
            if ("$LiteralPath" -like '*\PRINTERS\00001.SPL' -and $real -and -not $real.PSIsContainer) { Add-Chamada 'ReparseI35'
                return [pscustomobject]@{ FullName = $real.FullName; Name = $real.Name; DirectoryName = $real.DirectoryName; Extension = $real.Extension; PSIsContainer = $false
                    Attributes = ($real.Attributes -bor [IO.FileAttributes]::ReparsePoint); Length = $real.Length } }
            $real }
        Invoke-ReinicioSpooler; Reset-Mock 'Get-Item'
        $st = Get-StatusT 'Impressão (Spooler)'
        $r['bReparse'] = ((Get-Chamadas 'ReparseI35') -eq 1)
        $r['bStatus'] = $st -and ($st.Status -eq 'PARCIAL') -and ($st.Resultado -eq 'ReinicioParcial') -and ($st.Motivo -match '1 arquivo\(s\) não apagado\(s\)') -and
                        ($st.Motivo -match '1 arquivo\(s\) \.SHD/\.SPL restante\(s\)') -and ($st.ItensProcessados -eq 2)
        $r['bArquivoFica'] = [IO.File]::Exists($spl) -and (Test-SequenciaIgual (Get-ArquivosFilaT) $sobram)
    } finally { Reset-Mock 'Get-Item' }
    Test-TudoT $r $(if ($st) { $st.Motivo } else { '-' }) }

Test-Caso -Id 'I36' -Tipo Reproducao 'Revisão (teste fraco: o mutante M30 sobrevivia) — o Spooler que para DEPOIS do prazo de 30 s (61ª leitura, a da conferência): FALHOU/ParadaFalhou, nada apagado, e o Spooler — que esta ação parou — é INICIADO de novo antes dos dependentes (Stop:DepA, Stop:DepB, Stop:Spooler, Start:Spooler, Start:DepB, Start:DepA): termina em execução, com o motivo "o Spooler continua em execução"' {
    Reset-CenarioI; Set-CenarioSpoolerT -Spooler @{ PararEm = 60 }; Set-RespostasT @('SPOOLER')
    Invoke-ReinicioSpooler
    $st = Get-StatusT 'Impressão (Spooler)'; $ord = @(Get-OrdemT)
    Test-TudoT ([ordered]@{
        status = $st -and ($st.Status -eq 'FALHOU') -and ($st.Resultado -eq 'ParadaFalhou') -and ($st.Motivo -match 'não parou no prazo \(30 s\)') -and ($st.Motivo -match 'o Spooler continua em execução') -and ($st.Efeito -eq 'Nenhum')
        religado = (Test-SequenciaIgual -Real $ord -Esperado @('Stop:DepA', 'Stop:DepB', 'Stop:Spooler', 'Start:Spooler', 'Start:DepB', 'Start:DepA')) -and
                   ($Script:SvcT['Spooler'].Status -eq 'Running') -and ($Script:SvcT['DepA'].Status -eq 'Running') -and ($Script:SvcT['DepB'].Status -eq 'Running')
        nadaApagado = Test-SequenciaIgual (Get-ArquivosFilaT) @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD')
        log = Test-LogT 'Iniciando o Spooler de novo\.' 'INFO' }) ('{0} | {1}' -f ($ord -join ','), $(if ($st) { $st.Motivo } else { '-' })) }

Test-Caso -Id 'I37' -Tipo Reproducao 'Revisão (teste fraco: o mutante M34 sobrevivia) — hora de envio ABSURDA (1601-01-01 = FILETIME zero, 0001-01-01 = DateTime.MinValue, 1999-12-31) vira hora DESCONHECIDA na coleta: trabalho Normal com ela não é travado por idade e a remoção dá CONCLUÍDO/NadaAFazer sem pergunta e sem Remove-PrintJob; 2000-01-01 já é hora real (travado por idade)' {
    $novos = { $a = @([datetime]::FromFileTimeUtc(0), [datetime]::MinValue, [datetime]::SpecifyKind([datetime]'1999-12-31T23:59:59', 'Utc'))
        @(for ($k = 0; $k -lt $a.Count; $k++) { $t = New-TrabalhoT (21 + $k) 'Normal' 1; $t.SubmittedTime = $a[$k]; $t }) }
    Reset-CenarioI; Set-ServicosT @{ Spooler = @{ Status = 'Running' } }
    $marco = New-TrabalhoT 30 'Normal' 1; $marco.SubmittedTime = [datetime]::SpecifyKind([datetime]'2000-01-01T00:00:00', 'Utc')
    Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpA -Fila 4) -Trabalhos @{ $Script:ImpA = @(@(& $novos) + @($marco)) }
    $b = Read-EstadoImpressao
    $semHora = @(@($b.Trabalhos.Itens) | Where-Object { $_.Id -ge 21 -and $_.Id -le 23 -and $null -eq $_.EnviadoUtc }).Count
    $marcoLido = @(@($b.Trabalhos.Itens) | Where-Object { $_.Id -eq 30 -and $null -ne $_.EnviadoUtc -and $_.EnviadoUtc.Year -eq 2000 }).Count
    $trav = @(Get-TrabalhosTravados -Trabalhos @($b.Trabalhos.Itens) -AgoraUtc $Script:AgoraT -MinutosTravado 30)
    Reset-CenarioI; Set-ServicosT @{ Spooler = @{ Status = 'Running' } }
    Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpA -Fila 3) -Trabalhos @{ $Script:ImpA = @(& $novos) }
    Invoke-RemocaoTrabalhosTravados
    $st = Get-StatusT 'Impressão (trabalhos travados)'
    Test-TudoT ([ordered]@{
        coletaSemHora = ($semHora -eq 3) -and ($marcoLido -eq 1)
        soMarcoTravado = ($trav.Count -eq 1) -and ($trav[0].Id -eq 30) -and ($trav[0].Motivo -ceq 'idade')
        remocaoNadaAFazer = $st -and ($st.Status -eq 'CONCLUÍDO') -and ($st.Resultado -eq 'NadaAFazer') -and ((Get-Chamadas 'Remove-PrintJob:*') -eq 0) -and ((Get-Chamadas 'Pergunta:*') -eq 0) }) ('sem hora: {0}; marco: {1}; travados: {2} | {3}' -f $semHora, $marcoLido, (@($trav | ForEach-Object { $_.Id }) -join ','), $(if ($st) { "$($st.Status)/$($st.Resultado)" } else { '-' })) }

Test-Caso -Id 'I38' -Tipo Reproducao 'Revisão R4 — Spooler EM TRANSIÇÃO (iniciando, parando): o aviso do diagnóstico NÃO manda usar o item 3, que recusa o Spooler em transição (BLOQUEADO "em transição", nenhum Stop/Start-Service) — diz "nada imprime agora. Aguarde e rode o item 1 de novo: o item 3 só age com o Spooler em execução ou parado."; parado continua com "O item 3 inicia o Spooler (com a limpeza da fila)."; o código continua IMPRESSAO_SPOOLER_PARADO' {
    $aviso = { param($E) $m = ConvertTo-EstadoImpressao -Bruto (New-BrutoT -Estado $E) -AgoraUtc $Script:AgoraT -MinutosTravado 30
        , @(@($m.Avisos) | Where-Object { $_.Codigo -ceq 'SPOOLER_PARADO' } | ForEach-Object { "$($_.Texto)" }) }
    $codigo = { param($E) (ConvertTo-EstadoImpressao -Bruto (New-BrutoT -Estado $E) -AgoraUtc $Script:AgoraT -MinutosTravado 30).Codigo }
    $emTransicao = { param($A, $Rot) ($A.Count -eq 1) -and -not $A[0].Contains('O item 3 inicia') -and
        $A[0].Contains(('O serviço Spooler está {0}: nada imprime agora. Aguarde e rode o item 1 de novo: o item 3 só age com o Spooler em execução ou parado.' -f $Rot)) }
    $ini = & $aviso 'StartPending'; $par = & $aviso 'StopPending'; $stp = & $aviso 'Stopped'
    Reset-CenarioI; Set-CenarioSpoolerT -Spooler @{ Status = 'StartPending' }; Set-RespostasT @('SPOOLER')
    Invoke-ReinicioSpooler
    $st = Get-StatusT 'Impressão (Spooler)'
    Test-TudoT ([ordered]@{
        iniciando = & $emTransicao $ini 'iniciando'; parando = & $emTransicao $par 'parando'
        parado = ($stp.Count -eq 1) -and $stp[0].Contains('O serviço Spooler está parado: nada imprime. O item 3 inicia o Spooler (com a limpeza da fila).')
        codigo = ((& $codigo 'StartPending') -ceq 'IMPRESSAO_SPOOLER_PARADO') -and ((& $codigo 'StopPending') -ceq 'IMPRESSAO_SPOOLER_PARADO') -and ((& $codigo 'Stopped') -ceq 'IMPRESSAO_SPOOLER_PARADO')
        item3Recusa = $st -and ($st.Status -eq 'BLOQUEADO') -and ($st.Motivo -match 'em transição') -and ((Get-Chamadas 'Stop-Service*') -eq 0) -and ((Get-Chamadas 'Start-Service*') -eq 0) -and
                      ((Get-Chamadas 'Pergunta:*') -eq 0) }) ('iniciando: {0} | parando: {1} | item 3: {2}' -f ($ini -join ' / '), ($par -join ' / '), $(if ($st) { "$($st.Status) $($st.Motivo)" } else { '-' })) }

Test-Caso -Id 'I39' -Tipo Reproducao 'Revisão (teste fraco: o mutante M39 sobrevivia) — Get-PrintJob INDISPONÍVEL (Test-ComandoDisponivel falso só para ele; Get-Printer responde): a impressora LOCAL com trabalhos vira fila NÃO lida (Falhas "Get-PrintJob indisponível", Trabalhos.Consultado falso, nenhuma chamada a Get-PrintJob), a local com fila 0 continua lida e a conexão fica de fora; o modelo é IMPRESSAO_INCOMPLETO (nunca IMPRESSAO_OK), o item 1 dá PARCIAL "não consultado: trabalhos" e a remoção dá FALHOU/ConsultaFalhou sem pergunta e sem Remove-PrintJob (nunca NadaAFazer)' {
    $cen = { Reset-CenarioI; New-FilaFalsaT; Set-ServicosT @{ Spooler = @{ Status = 'Running' } }
        Set-CenarioImpressaoT -Impressoras @((New-ImpressoraT $Script:ImpA -Fila 2), (New-ImpressoraT $Script:ImpD -Fila 0), (New-ImpressoraT $Script:ImpC -Tipo 'Connection' -Porta 'WSD-1234' -Fila 1)) `
            -Trabalhos @{ $Script:ImpA = @((New-TrabalhoT 1 'Normal' 45), (New-TrabalhoT 2 'Error' 3)); $Script:ImpC = @(New-TrabalhoT 77 'Error' 500) }
        Set-Mock 'Test-ComandoDisponivel' { param([string]$Nome) $Nome -ne 'Get-PrintJob' } }
    & $cen; $b = Read-EstadoImpressao; $semJob = ((Get-Chamadas 'Get-PrintJob:*') -eq 0)
    $m = ConvertTo-EstadoImpressao -Bruto $b -AgoraUtc $Script:AgoraT -MinutosTravado 30
    & $cen; $null = Show-EstadoImpressao; $d = Get-StatusT 'Impressão (diagnóstico)'
    & $cen; Invoke-RemocaoTrabalhosTravados; $st = Get-StatusT 'Impressão (trabalhos travados)'
    Test-TudoT ([ordered]@{
        filaNaoLida = (-not $b.Trabalhos.Consultado) -and (@($b.Trabalhos.Falhas).Count -eq 1) -and (@($b.Trabalhos.Falhas)[0].Impressora -eq $Script:ImpA) -and
                      ("$(@($b.Trabalhos.Falhas)[0].Erro)" -ceq 'Get-PrintJob indisponível') -and $semJob
        lidaEConexao = ((@($b.Trabalhos.Lidas) -join '|') -ceq $Script:ImpD) -and (@($b.Trabalhos.Itens).Count -eq 0)
        incompleto = ($m.Codigo -ceq 'IMPRESSAO_INCOMPLETO') -and ($m.Contagens.FilasNaoLidas -eq 1) -and (@($m.Avisos | Where-Object { $_.Codigo -ceq 'TRABALHOS_NAO_CONSULTADOS' }).Count -eq 1)
        itemUm = $d -and ($d.Status -eq 'PARCIAL') -and ($d.Motivo -eq 'não consultado: trabalhos') -and ($d.Resultado -ceq 'IMPRESSAO_INCOMPLETO')
        remocaoFalhou = $st -and ($st.Status -eq 'FALHOU') -and ($st.Resultado -eq 'ConsultaFalhou') -and ($st.Motivo -match 'fila não consultada em 1 impressora') -and
                        ((Get-Chamadas 'Pergunta:*') -eq 0) -and ((Get-Chamadas 'Remove-PrintJob:*') -eq 0) }) ('{0} | {1} | {2}' -f $m.Codigo, $(if ($d) { "$($d.Status)/$($d.Resultado)" } else { '-' }), $(if ($st) { "$($st.Status)/$($st.Resultado)" } else { '-' })) }

Test-Caso -Id 'I40' -Tipo Reproducao 'Revisão (teste fraco: o mutante M37 sobrevivia) — o PRIMEIRO dependente (DepA) não para: a parada termina nele — DepB e o Spooler nunca recebem Stop-Service (ordem só Stop:DepA), nada é religado (o pedido de parada de DepA falhou), nada apagado e FALHOU/ParadaFalhou "um serviço dependente não parou"; DepB e o Spooler continuam em execução' {
    Reset-CenarioI; Set-CenarioSpoolerT; $Script:SvcT['DepA'].FalhaStop = $true; Set-RespostasT @('SPOOLER')
    Invoke-ReinicioSpooler
    $st = Get-StatusT 'Impressão (Spooler)'; $ord = @(Get-OrdemT)
    Test-TudoT ([ordered]@{
        soDepA = Test-SequenciaIgual -Real $ord -Esperado @('Stop:DepA')
        status = $st -and ($st.Status -eq 'FALHOU') -and ($st.Resultado -eq 'ParadaFalhou') -and ($st.Motivo -match 'um serviço dependente não parou') -and ($st.Efeito -eq 'Nenhum')
        servicos = ($Script:SvcT['DepB'].Status -eq 'Running') -and ($Script:SvcT['Spooler'].Status -eq 'Running')
        nadaApagado = Test-SequenciaIgual (Get-ArquivosFilaT) @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD') }) ($ord -join ',') }

Test-Caso -Id 'I41' -Tipo Contrato 'Revisão (teste fraco: o mutante M38 sobrevivia) — a conferência do Spooler PARADO antes da limpeza (R3) é UMA leitura, sem espera: Spooler que voltou a executar enquanto o plano estava na tela = 4 leituras do Spooler no total (coleta, conferência, releitura do caminho da falha e estado final) e nenhum Start-Sleep (não 60 leituras e 30 s de espera), com FALHOU e nada apagado' {
    Reset-CenarioI; Set-CenarioSpoolerT -Spooler @{ Status = 'Stopped'; StartType = 'Manual'; Deps = @('DepC') }
    Set-Mock 'Read-Host' { param($Prompt) Add-Chamada ('Pergunta:{0}' -f $Prompt); $Script:SvcT['Spooler'].Status = 'Running'; 'SPOOLER' }
    Invoke-ReinicioSpooler
    $st = Get-StatusT 'Impressão (Spooler)'; $leit = Get-Chamadas 'Get-Service:Spooler'; $dorme = Get-Chamadas 'Start-Sleep'
    Test-TudoT ([ordered]@{ umaLeitura = ($leit -eq 4); semEspera = ($dorme -eq 0)
        status = $st -and ($st.Status -eq 'FALHOU') -and ($st.Motivo -match 'não estava mais parado na hora da limpeza')
        nadaApagado = Test-SequenciaIgual (Get-ArquivosFilaT) @('00001.SHD', '00001.SPL', '00003.TMP', 'FP00002.SPL', 'sub', 'sub\00009.SHD') }) ('leituras do Spooler: {0}; esperas: {1}' -f $leit, $dorme) }

Test-Caso -Id 'I42' -Tipo Reproducao 'Revisão (README, seção 7: config.json local inválido = a sessão trava TODA operação destrutiva) — com DestrutivoBloqueado (configuração degradada), remover travados e reiniciar o Spooler = BLOQUEADO "operações destrutivas travadas nesta execução", também na Simulação: nenhuma chamada (nem a trava de instância, nem leitura), nenhuma pergunta, a fila falsa intacta e o SKIP no log; o submenu mostra [BLOQUEADO] nos itens 2 e 3 e o item 1 (somente leitura) continua' {
    $r = [ordered]@{}
    foreach ($acao in 'Remocao', 'Spooler') { foreach ($sim in $false, $true) {
        Reset-CenarioI; New-FilaFalsaT; $antes = @(Get-ArquivosFilaT); Clear-Chamadas
        $Script:Estado.DestrutivoBloqueado = $true; $Script:Estado.ConfigDegradada = $true; $Script:Estado.Simulacao = $sim
        if ($acao -eq 'Remocao') { Invoke-RemocaoTrabalhosTravados; $st = Get-StatusT 'Impressão (trabalhos travados)' } else { Invoke-ReinicioSpooler; $st = Get-StatusT 'Impressão (Spooler)' }
        $r[('{0}{1}' -f $acao, $(if ($sim) { 'NaSimulacao' } else { '' }))] = $st -and ($st.Status -eq 'BLOQUEADO') -and ($st.Motivo -eq 'operações destrutivas travadas nesta execução') -and -not $st.Realizado -and
            (@($Script:Chamadas).Count -eq 0) -and (Test-SequenciaIgual @(Get-ArquivosFilaT) $antes) -and (Test-LogT '^\[SKIP\] Operações destrutivas travadas nesta execução')
    } }
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.ConfigDegradada = $false
    $l = New-Object System.Collections.ArrayList
    Add-LinhasMenuImpressao -Destino $l -Largura 100 -Administrador $true -DestrutivoBloqueado $true
    $tx = @(Get-LinhasTextoT $l)
    $r['submenu'] = (@($tx | Where-Object { $_ -match '\[BLOQUEADO\] configuração degradada' }).Count -eq 2) -and (@($tx | Where-Object { $_ -match '\[SOMENTE LEITURA\]' }).Count -eq 1) -and
                    (@($tx | Where-Object { $_ -match '\[CONFIRMAÇÃO\]' }).Count -eq 0) -and ((Get-LargasT $l 100) -eq 0)
    Test-TudoT $r }
}

# =============================================================================
#  T — PRIVACIDADE (TELEMETRIA)
# =============================================================================
if (Test-Grupo 'T') {
Write-Host ''; Write-Host '=== T — PRIVACIDADE: IMPRESSORA FORA DO JSON E DA TELEMETRIA; DOCUMENTO E DONO EM LUGAR NENHUM ===' -ForegroundColor Cyan
# bateria: diagnóstico (normal e com falhas), remoção (sucesso, parcial, consulta que falha, fila não lida) e reinício (sucesso, parada que falha, Spooler que não volta)
function Invoke-BateriaPrivacidadeT { param([scriptblock[]]$Lista = @())   # revisão: -Lista troca os cenários da bateria (T3)
    $acc =[pscustomobject]@{ Status = New-Object System.Collections.ArrayList; Log = New-Object System.Collections.ArrayList; Telas = New-Object System.Collections.ArrayList; Mensagens = New-Object System.Collections.ArrayList
                              Modulos = New-Object System.Collections.ArrayList }
    $guarda = { foreach ($k in @($Script:ModulosDetalhe.Keys)) { [void]$acc.Modulos.Add("$k"); [void]$acc.Status.Add(([pscustomobject]$Script:ModulosDetalhe[$k] | ConvertTo-Json -Depth 4 -Compress)) }
                foreach ($x in @($Script:Log)) { [void]$acc.Log.Add($x) }; foreach ($t in @($Script:TelasT)) { foreach ($x in @(Get-LinhasTextoT $t)) { [void]$acc.Telas.Add($x) } }
                foreach ($x in @($Script:Mensagens.Erros) + @($Script:Mensagens.Avisos)) { if ($x) { [void]$acc.Mensagens.Add($x) } } }
    $cenarios = @(
        { Set-CenarioRemocaoT -Compartilhada $true; $null = Show-EstadoImpressao },
        { New-FilaFalsaT; Set-ServicosT @{ Spooler = @{ Status = 'Running'; FalhaGet = $true } }; Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpA -Fila 1) -FilasFalha @($Script:ImpA) -Registro 'Falha'; $null = Show-EstadoImpressao },
        { Set-CenarioRemocaoT; Set-RespostasT @('LIMPAR 3'); Invoke-RemocaoTrabalhosTravados },
        { Set-CenarioRemocaoT -RemocaoFalha @(('{0}:6' -f $Script:ImpA)); Set-RespostasT @('LIMPAR 3'); Invoke-RemocaoTrabalhosTravados },
        { Set-CenarioRemocaoT -FilasFalha @($Script:ImpB); Set-RespostasT @('LIMPAR 2'); Invoke-RemocaoTrabalhosTravados },
        { New-FilaFalsaT; Set-ServicosT @{ Spooler = @{ Status = 'Running' } }; Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpA -Fila 1) -FalhaImpressoras; Invoke-RemocaoTrabalhosTravados },
        { Set-CenarioSpoolerT; Set-RespostasT @('SPOOLER'); Invoke-ReinicioSpooler },
        { Set-CenarioSpoolerT -Spooler @{ NaoPara = 'Pendente' }; Set-RespostasT @('SPOOLER'); Invoke-ReinicioSpooler },
        { Set-CenarioSpoolerT -Spooler @{ NaoInicia = $true }; Set-RespostasT @('SPOOLER'); Invoke-ReinicioSpooler })
    if (@($Lista).Count) { $cenarios = @($Lista) }
    foreach ($c in $cenarios) { Reset-CenarioI; $Script:Mensagens = @{ Erros = @(); Avisos = @() }; if ($Script:LogRealT) { Set-Mock 'Write-Log' $Script:WriteLogRealT }; $null = & { & $c } 6> $null; & $guarda }
    return $acc
}
Test-Caso -Id 'T1' -Tipo Contrato 'Privacidade dos módulos da impressão (9 cenários): nenhum nome de impressora em Evidencias, Motivo ou Resultado (registro inteiro do módulo em JSON) nem em AVISO/ERRO do log; nome do documento e dono do trabalho em lugar nenhum (tela, log, status); os nomes aparecem SÓ na tela e no log local (INFO), como manda a especificação' {
    $Script:LogRealT = $false; $a = Invoke-BateriaPrivacidadeT
    $statusJson = @($a.Status) -join "`n"; $alertas = @($a.Log | Where-Object { $_ -like '`[AVISO`]*' -or $_ -like '`[ERRO`]*' })
    $tudo = (@($a.Status) + @($a.Log) + @($a.Telas)) -join "`n"
    $modulos = @($Script:ModImp | Where-Object { @($a.Modulos) -contains $_ })
    Test-TudoT ([ordered]@{ tresModulos = ($modulos.Count -eq 3); statusSemImpressora = -not $statusJson.Contains('SECRETA'); alertasSemImpressora = (@($alertas | Where-Object { $_.Contains('SECRETA') }).Count -eq 0)
        temAlertas = ($alertas.Count -ge 3); semDocumentoNemDono = -not ($tudo.Contains('DOC-SIGILOSO') -or $tudo.Contains('dono.secreto'))
        controleTela = (@($a.Telas | Where-Object { $_.Contains($Script:ImpA) }).Count -ge 1); controleLogLocal = (@($a.Log | Where-Object { $_ -like '`[INFO`]*' -and $_.Contains($Script:ImpA) }).Count -ge 1) }) ('alertas com nome: {0}' -f (@($alertas | Where-Object { $_.Contains('SECRETA') } | Select-Object -First 2) -join ' | ')) }
Test-Caso -Id 'T2' -Tipo Contrato 'Telemetria pelo Write-Log REAL: as mensagens que vão para o relatório JSON e para a telemetria ($Script:Mensagens.Erros/Avisos) nos 9 cenários não têm nome de impressora, documento nem dono — e existem (controle)' {
    $Script:LogRealT = $true
    try { $a = Invoke-BateriaPrivacidadeT } finally { $Script:LogRealT = $false; Reset-TodosMocks }
    $m = @($a.Mensagens)
    Test-TudoT ([ordered]@{ temMensagens = ($m.Count -ge 3); semImpressora = (@($m | Where-Object { $_.Contains('SECRETA') }).Count -eq 0); semDocumento = (@($m | Where-Object { $_.Contains('DOC-SIGILOSO') -or $_.Contains('dono.secreto') }).Count -eq 0) }) (@($m | Select-Object -First 3) -join ' | ') }
Test-Caso -Id 'T3' -Tipo Contrato 'Revisão (teste fraco: o mutante M15 sobrevivia) — privacidade nos ramos que a bateria de T1/T2 não exercitava, com o Write-Log de teste E com o REAL: remoção com fila NÃO lida e nenhum travado nas outras (FALHOU, "Fila não lida: <impressora>" só no log local), reinício com as impressoras não consultadas (plano R2, cancelado) e Spooler que voltou antes da limpeza (R3) — nenhum nome de impressora no status, em AVISO/ERRO nem em $Script:Mensagens; o nome aparece no log local (controle)' {
    $cen = @(
        { New-FilaFalsaT; Set-ServicosT @{ Spooler = @{ Status = 'Running' } }
          Set-CenarioImpressaoT -Impressoras @((New-ImpressoraT $Script:ImpA -Fila 1), (New-ImpressoraT $Script:ImpB -Fila 1)) -Trabalhos @{ $Script:ImpA = @(New-TrabalhoT 1 'Normal' 3); $Script:ImpB = @(New-TrabalhoT 2 'Error' 3) } -FilasFalha @($Script:ImpB)
          Invoke-RemocaoTrabalhosTravados },
        { New-FilaFalsaT; Set-ServicosT @{ Spooler = @{ Status = 'Stopped'; StartType = 'Manual' } }; Set-CenarioImpressaoT -Impressoras @(New-ImpressoraT $Script:ImpA -Fila 2 -Compartilhada $true) -FalhaImpressoras; Invoke-ReinicioSpooler },
        { Set-CenarioSpoolerT -Spooler @{ Status = 'Stopped'; StartType = 'Manual'; Deps = @('DepC') }
          Set-Mock 'Read-Host' { param($Prompt) $Script:SvcT['Spooler'].Status = 'Running'; 'SPOOLER' }; Invoke-ReinicioSpooler })
    $Script:LogRealT = $false; $a = Invoke-BateriaPrivacidadeT -Lista $cen
    $Script:LogRealT = $true
    try { $b = Invoke-BateriaPrivacidadeT -Lista $cen } finally { $Script:LogRealT = $false; Reset-TodosMocks }
    $statusJson = (@($a.Status) + @($b.Status)) -join "`n"; $alertas = @($a.Log | Where-Object { $_ -like '`[AVISO`]*' -or $_ -like '`[ERRO`]*' }); $m = @($b.Mensagens)
    Test-TudoT ([ordered]@{ doisModulos = (@($a.Modulos) -contains 'Impressão (trabalhos travados)') -and (@($a.Modulos) -contains 'Impressão (Spooler)')
        statusSemImpressora = -not $statusJson.Contains('SECRETA'); alertasSemImpressora = (@($alertas | Where-Object { $_.Contains('SECRETA') }).Count -eq 0)
        mensagensSemImpressora = (@($m | Where-Object { $_.Contains('SECRETA') }).Count -eq 0); temAlertas = ($alertas.Count -ge 1) -and ($m.Count -ge 1)
        controleLogLocal = (@($a.Log | Where-Object { $_ -like '`[INFO`]*' -and $_.Contains($Script:ImpB) }).Count -ge 1) }) (@(@($alertas) + @($m) | Where-Object { $_.Contains('SECRETA') } | Select-Object -First 2) -join ' | ') }
}

# =============================================================================
#  C — CONFIGURAÇÃO
# =============================================================================
if (Test-Grupo 'C') {
Write-Host ''; Write-Host '=== C — CONFIGURAÇÃO: MinutosTrabalhoTravado ===' -ForegroundColor Cyan
Test-Caso -Id 'C1' -Tipo Contrato 'Esquema: MinutosTrabalhoTravado = int, padrão 30, de 1 a 1440, Destrutiva (define o que pode ser removido); Get-DefaultConfig traz 30' {
    $d = $Script:Schema['MinutosTrabalhoTravado']; $cfg = Get-DefaultConfig
    Test-TudoT ([ordered]@{ existe = [bool]$d; tipo = $d -and ($d.Tipo -ceq 'int') -and ($d.Padrao -eq 30) -and ($d.Min -eq 1) -and ($d.Max -eq 1440) -and ($d.Destrutiva -eq $true) -and -not $d.Contains('Legada')
        padrao = ($cfg['MinutosTrabalhoTravado'] -eq 30) }) }
Test-Caso -Id 'C2' -Tipo Positivo 'config.json do pacote: "MinutosTrabalhoTravado": 30 e o comentário "_impressao"; a carga REAL (Import-AppConfig) aceita sem erro nem aviso dessa chave e o valor efetivo é 30; arquivo com 0 = erro de faixa e o padrão seguro (30) continua' {
    $arq = Join-Path $raiz 'Config\config.json'
    $j = [IO.File]::ReadAllText($arq) | ConvertFrom-Json
    $ok = Import-AppConfig -Caminho $arq
    $tmp = Join-Path $Script:H.TmpBase 'config-zero.json'
    Set-Content -LiteralPath $tmp -Value '{ "MinutosTrabalhoTravado": 0 }' -Encoding UTF8
    $zero = Import-AppConfig -Caminho $tmp
    Test-TudoT ([ordered]@{ chave = ($j.MinutosTrabalhoTravado -eq 30) -and [bool]$j.PSObject.Properties['_impressao']
        cargaOk = (@($ok.Erros).Count -eq 0) -and ($ok.Config['MinutosTrabalhoTravado'] -eq 30) -and (@($ok.Avisos | Where-Object { "$_" -match 'MinutosTrabalhoTravado' }).Count -eq 0)
        zeroRecusado = (@($zero.Erros | Where-Object { "$_" -match "'MinutosTrabalhoTravado' deve estar entre 1 e 1440" }).Count -eq 1) -and ($zero.Config['MinutosTrabalhoTravado'] -eq 30) }) ((@($ok.Erros) + @($zero.Erros)) -join ' | ') }
Test-Caso -Id 'C3' -Tipo Contrato 'Validação da chave (ConvertFrom-ValorConfig): 1, 30 e 1440 aceitos; 0, 1441, "30" (texto), 30.5, true e null recusados; configuração degradada (Disable-OperacoesDestrutivas) devolve o valor ao padrão 30' {
    $def = $Script:Schema['MinutosTrabalhoTravado']
    $ac = @(foreach ($v in @(1, 30, 1440)) { (ConvertFrom-ValorConfig -Nome 'MinutosTrabalhoTravado' -Definicao $def -Valor $v).Aplicar })
    $rc = @(foreach ($v in @(0, 1441, '30', 30.5, $true, $null)) { (ConvertFrom-ValorConfig -Nome 'MinutosTrabalhoTravado' -Definicao $def -Valor $v).Aplicar })
    $cfg = Get-DefaultConfig; $cfg['MinutosTrabalhoTravado'] = 5
    $deg = Disable-OperacoesDestrutivas -Config $cfg -Motivo 'teste'
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.ConfigDegradada = $false
    Test-TudoT ([ordered]@{ aceitos = (@($ac | Where-Object { $_ }).Count -eq 3); recusados = (@($rc | Where-Object { $_ }).Count -eq 0); degradada = ($deg['MinutosTrabalhoTravado'] -eq 30) }) }
Test-Caso -Id 'C4' -Tipo Contrato 'Config\config.schema.json (gerado por Tools\Export-EsquemaConfig.ps1): MinutosTrabalhoTravado = integer, de 1 a 1440, padrão 30, marcada como destrutiva; o arquivo corresponde ao esquema do script (a comparação do -Verificar e do grupo CONFIG do Test-Pacote); chave desconhecida continua proibida' {
    $arq = Join-Path $raiz 'Config\config.schema.json'
    $js = [IO.File]::ReadAllText($arq) | ConvertFrom-Json; $p = $js.properties.MinutosTrabalhoTravado
    # a função PURA do gerador, num escopo filho (o param do gerador não toca nas variáveis da suíte)
    $gerado = & { . (Join-Path $raiz 'Tools\Export-EsquemaConfig.ps1') -SomenteFuncoes; ConvertTo-EsquemaConfigJson -Esquema $Script:Schema -Versao $Script:Versao }
    $a = ([IO.File]::ReadAllText($arq) | ConvertFrom-Json | ConvertTo-Json -Depth 12 -Compress)
    $b = ($gerado | ConvertTo-Json -Depth 12 | ConvertFrom-Json | ConvertTo-Json -Depth 12 -Compress)
    Test-TudoT ([ordered]@{ chave = [bool]$p -and ($p.type -ceq 'integer') -and ($p.minimum -eq 1) -and ($p.maximum -eq 1440) -and ($p.default -eq 30) -and ("$($p.description)" -match 'destrutiva')
        corresponde = ($a -ceq $b); semChaveDesconhecida = ($js.additionalProperties -eq $false) }) }
}

Reset-TodosMocks
$codigoSaida736i = Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp   # a sandbox da suíte não fica no TEMP de quem roda os testes
exit $codigoSaida736i
