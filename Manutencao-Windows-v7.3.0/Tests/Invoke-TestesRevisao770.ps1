#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.7.0: módulo empacotado (bundle) com o gate rodando sobre ele,
    telemetria sem segurar a trava, migração para o Pester 3.4.0, relatório
    consolidado NUnit/JUnit e verificação da tela SOBRE OBJETOS.

.DESCRIPTION
    Grupos:
      B  bundle: gerado por Tools\New-BundleModulo.ps1 e CONFERIDO (uma região por
         arquivo de origem, SHA-256); adulteração reprovada pelo Test-Pacote; o
         módulo empacotado importado de verdade acha as próprias raízes e confere
         a assinatura de TODO o código (entrada + manifesto + .psm1 — nunca só a
         entrada); o harness nunca chama um .psm1 por dot-source; o New-Pacote
         roda o gate sobre o pacote MONTADO (o que é entregue), sem tocar a fonte;
      T  telemetria: a trava de execução é liberada ANTES do envio (inclusive no
         caminho de exceção); prazo padrão 2 s;
      P  Pester 3.4.0: as três suítes migradas, cada caso num It; o runner reprova
         caso que falha e incoerência Pester x harness (violação da sandbox fora
         de caso); o contrato cobre runner + .Tests.ps1;
      R  relatório consolidado NUnit 2.5 / JUnit: válido, coerente com os JSON do
         gate, adulteração reprovada, sem dados pessoais;
      O  tela sobre objetos: nenhuma suíte do gate achata a tela nem junta a saída
         do console (parser); capturas e ferramentas de captura fora do pacote;
         auxiliares de Tests\TelaObjetos.ps1;
      V  paridade com a 7.6.0 (texto de cada função; alterações declaradas).
    Vale para a FONTE (módulo em Privado\*.ps1) e para o PACOTE entregue (módulo
    empacotado). Tipos: Reproducao (falha na 7.6.0), Regressao, Positivo, Contrato,
    Unitario.

.EXAMPLE
    .\Invoke-TestesRevisao770.ps1
    .\Invoke-TestesRevisao770.ps1 -ScriptPath <7.6.0>\Manutencao-Windows.ps1   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('B', 'T', 'P', 'R', 'O', 'V'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Revisao770'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('B', 'T', 'P', 'R', 'O', 'V') -Solicitados $Grupos
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw770'
Write-Host ("Script: {0} | importação: {1} | PowerShell {2}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }
function Get-LogJ { return (@($Script:Log) -join "`n") }

$Script:RaizPacote = Split-Path -Parent ([IO.Path]::GetFullPath($ScriptPath))
$Script:RaizFerramentas = Join-Path $Script:RaizPacote 'Tools'
$Script:RaizTestesPacote = Join-Path $Script:RaizPacote 'Tests'
$Script:Modulo = Get-ModuloCodigo -Caminho $ScriptPath
$Script:ExePs = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
$Script:ArqBundle = Join-Path $Script:RaizFerramentas 'New-BundleModulo.ps1'
$Script:Tem77 = [bool]$Script:Modulo -and [IO.File]::Exists($Script:ArqBundle) -and [IO.File]::Exists((Join-Path $Script:RaizTestesPacote 'PesterSuite.ps1'))
# auxiliares de tela/console sobre OBJETOS: os da própria suíte (O3/O4 são testes unitários deles)
. (Join-Path $raizTestes 'TelaObjetos.ps1')
# 7.8 — alterações declaradas pelas versões POSTERIORES (cadeia de paridade): Tests\Alteracoes-Declaradas.ps1
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
$Script:Exportadas = @('Invoke-ManutencaoWindows', 'Get-DecisaoPoliticaPerfil', 'Get-AutorizacaoRegra', 'Get-AvaliacaoUsoLocal', 'Get-LimiteInatividadeMesesUtc',
                       'Get-AvaliacaoAtividadeAD', 'Get-AvaliacaoPrivilegioAD', 'Get-MapaCores', 'Get-RazaoContraste')

function New-PastaT { param([string]$Prefixo) $d = Join-Path $Script:H.TmpBase ($Prefixo + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6)); Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $d -Force | Out-Null; return $d }
# processo filho do MESMO motor; o roteiro escreve uma linha "JSON|{...}"
function Invoke-FilhoT { param([string]$Roteiro, [hashtable]$Variaveis = @{})
    $arq = Join-Path $Script:H.TmpBase ('filho-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.ps1')
    $cab = "`$ErrorActionPreference = 'Stop'`r`n" + (@($Variaveis.Keys | ForEach-Object { "`${0} = '{1}'`r`n" -f $_, "$($Variaveis[$_])".Replace("'", "''") }) -join '')
    [IO.File]::WriteAllText($arq, $cab + $Roteiro, (New-Object Text.UTF8Encoding($true)))
    $saida = @(& $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File $arq 2>&1 | ForEach-Object { "$_" })
    $json = @($saida | Where-Object { $_ -like 'JSON|*' }) | Select-Object -Last 1
    if (-not $json) { Write-Host ('      filho sem JSON: {0}' -f (($saida | Select-Object -Last 4) -join ' | ')) -ForegroundColor Yellow; return $null }
    return ($json.Substring(5) | ConvertFrom-Json) }
# pacote com o módulo EMPACOTADO: o próprio (pacote entregue) ou uma cópia montada a partir da fonte
function Get-PacoteEmpacotadoT {
    if ($Script:Modulo.Empacotado) { return $Script:RaizPacote }
    if ($Script:PacoteEmpT) { return $Script:PacoteEmpT }
    $dst = New-PastaT 'pacemp'
    foreach ($it in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:RaizPacote -Force | Where-Object { $_.Name -notin @('Modulo') })) {
        if ($it.Name -eq 'Tests') { $tt = Join-Path $dst 'Tests'; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $tt -Force | Out-Null
            foreach ($x in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $it.FullName -Force | Where-Object { $_.Name -ne 'Resultados' })) { Microsoft.PowerShell.Management\Copy-Item -LiteralPath $x.FullName -Destination $tt -Recurse -Force } }
        else { Microsoft.PowerShell.Management\Copy-Item -LiteralPath $it.FullName -Destination $dst -Recurse -Force } }
    $o = @(& $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File $Script:ArqBundle -Origem $Script:Modulo.Diretorio -Destino (Join-Path $dst 'Modulo\ManutencaoWindows') 2>&1 | ForEach-Object { "$_" })
    if ($LASTEXITCODE -ne 0) { Write-Host ('      bundle não gerado: {0}' -f ($o -join ' | ')) -ForegroundColor Yellow; return $null }
    $Script:PacoteEmpT = $dst; return $dst }

# =============================================================================
if (Test-Grupo 'B') {
Write-Host ''; Write-Host '=== B — MÓDULO EMPACOTADO (BUNDLE) ===' -ForegroundColor Cyan
# funções PURAS/só leitura do gerador (-SomenteFuncoes: define e volta, sem gerar nada)
if ($Script:Tem77) { . $Script:ArqBundle -SomenteFuncoes }

Test-Caso -Id 'B1' -Tipo Reproducao 'Bundle: um único .psm1 com uma região por arquivo de origem, na ordem, cada uma com o SHA-256 que declara (e igual à fonte, quando há fonte); FileList = psd1 + psm1; sem Privado' {
    if (-not $Script:Tem77) { return $false }
    $p = Get-PacoteEmpacotadoT; if (-not $p) { return $false }
    $dir = Join-Path $p 'Modulo\ManutencaoWindows'; $psm1 = Join-Path $dir 'ManutencaoWindows.psm1'
    $reg = @(Get-RegioesBundle -Texto (Get-TextoNormalizado ([IO.File]::ReadAllText($psm1))))
    $man = Import-PowerShellDataFile -LiteralPath (Join-Path $dir 'ManutencaoWindows.psd1')
    $hashOk = @($reg | Where-Object { $_.Sha256Declarado -ne (Get-Sha256Texto $_.Texto) }).Count -eq 0
    $fonteOk = $true
    if (-not $Script:Modulo.Empacotado) { $fonteOk = (@(Test-BundleModulo -Bundle $psm1 -Fonte (Get-FonteModulo -Dir $Script:Modulo.Diretorio)).Count -eq 0) -and ((@($reg | ForEach-Object Nome) -join '|') -eq (@($Script:Modulo.Nomes) -join '|')) }
    ($reg.Count -ge 20) -and $hashOk -and $fonteOk -and ((@($man.FileList) -join '|') -eq 'ManutencaoWindows.psd1|ManutencaoWindows.psm1') -and (-not [IO.Directory]::Exists((Join-Path $dir 'Privado'))) -and
    (@(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $dir -File | ForEach-Object Name | Sort-Object) -join '|') -eq 'ManutencaoWindows.psd1|ManutencaoWindows.psm1' }
Test-Caso -Id 'B2' -Tipo Reproducao 'Bundle adulterado (uma linha a mais numa região): a conferência acusa a região e o Test-Pacote REAL reprova o grupo MODULO' {
    if (-not $Script:Tem77) { return $false }
    $p = Get-PacoteEmpacotadoT; if (-not $p) { return $false }
    $cp = New-PastaT 'pacadult'
    foreach ($it in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $p -Force | Where-Object { $_.Name -ne 'Tests' })) { Microsoft.PowerShell.Management\Copy-Item -LiteralPath $it.FullName -Destination $cp -Recurse -Force }
    $tt = Join-Path $cp 'Tests'; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $tt -Force | Out-Null
    foreach ($x in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath (Join-Path $p 'Tests') -Force | Where-Object { $_.Name -ne 'Resultados' })) { Microsoft.PowerShell.Management\Copy-Item -LiteralPath $x.FullName -Destination $tt -Recurse -Force }
    $psm1 = Join-Path $cp 'Modulo\ManutencaoWindows\ManutencaoWindows.psm1'
    $t = [IO.File]::ReadAllText($psm1); $i = $t.IndexOf('#endregion 13-Orquestracao.ps1')
    if ($i -lt 0) { return $false }
    [IO.File]::WriteAllText($psm1, $t.Insert($i, "# linha a mais (adulteração)`r`n"), (New-Object Text.UTF8Encoding($true)))
    $reg = @(Get-RegioesBundle -Texto (Get-TextoNormalizado ([IO.File]::ReadAllText($psm1))))
    $ruim = @($reg | Where-Object { $_.Sha256Declarado -ne (Get-Sha256Texto $_.Texto) } | ForEach-Object Nome)
    $o = @(& $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File (Join-Path $cp 'Tools\Test-Pacote.ps1') -Raiz $cp 2>&1 | ForEach-Object { "$_" }); $c = $LASTEXITCODE
    ((@($ruim) -join ',') -eq '13-Orquestracao.ps1') -and ($c -ne 0) -and ((@($o) -join ' ') -match 'FAIL  \[MODULO\] M.dulo EMPACOTADO') }
Test-Caso -Id 'B3' -Tipo Reproducao 'Módulo empacotado importado de verdade (processo filho): 9 exportadas; raiz do módulo = pasta do manifesto; raiz do aplicativo = pasta da entrada; código verificado = entrada + manifesto + .psm1 (nunca só a entrada)' {
    if (-not $Script:Tem77) { return $false }
    $p = Get-PacoteEmpacotadoT; if (-not $p) { return $false }
    $r = Invoke-FilhoT -Variaveis @{ Manifesto = (Join-Path $p 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1'); Entrada = (Join-Path $p 'Manutencao-Windows.ps1') } -Roteiro @'
$mod = Import-Module -Name $Manifesto -Force -PassThru
$i = & $mod { param($ent) $Script:CaminhoEntrada = $ent; [pscustomobject]@{ Emp = [bool]$Script:ModuloEmpacotado; RaizMod = $Script:RaizModulo; RaizApp = $Script:RaizApp; Codigo = @(Get-ArquivosCodigoExecucao | ForEach-Object { [IO.Path]::GetFileName($_) }) } } $Entrada
'JSON|' + ([pscustomobject]@{ Exportadas = @($mod.ExportedFunctions.Keys | Sort-Object); Info = $i } | ConvertTo-Json -Compress -Depth 4)
'@
    $dirMod = [IO.Path]::GetFullPath((Join-Path $p 'Modulo\ManutencaoWindows')).TrimEnd('\')
    $r -and ((@($r.Exportadas) -join ',') -eq (@($Script:Exportadas | Sort-Object) -join ',')) -and $r.Info.Emp -and ("$($r.Info.RaizMod)".TrimEnd('\') -ieq $dirMod) -and
    ("$($r.Info.RaizApp)".TrimEnd('\') -ieq ([IO.Path]::GetFullPath($p).TrimEnd('\'))) -and ((@($r.Info.Codigo) -join ',') -eq 'Manutencao-Windows.ps1,ManutencaoWindows.psd1,ManutencaoWindows.psm1') }
Test-Caso -Id 'B4' -Tipo Reproducao 'Assinatura exigida no módulo empacotado: o .psm1 com assinatura inválida REPROVA (a verificação cobre o módulo, não só a entrada)' {
    if (-not $Script:Tem77) { return $false }
    $p = Get-PacoteEmpacotadoT; if (-not $p) { return $false }
    $r = Invoke-FilhoT -Variaveis @{ Manifesto = (Join-Path $p 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1'); Entrada = (Join-Path $p 'Manutencao-Windows.ps1') } -Roteiro @'
$mod = Import-Module -Name $Manifesto -Force -PassThru
$res = & $mod { param($ent)
    $Script:CaminhoEntrada = $ent; $Script:Config = Get-DefaultConfig; $Script:Config.ExigirAssinaturaValida = $true
    $Script:LogT = New-Object System.Collections.ArrayList
    Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:LogT.Add($Mensagem) }
    Set-Item -Path 'function:script:Get-AuthenticodeSignature' -Value { [CmdletBinding()] param([string]$LiteralPath, [string]$FilePath) $n = [IO.Path]::GetFileName("$LiteralPath$FilePath"); [pscustomobject]@{ Status = $(if ($n -eq 'ManutencaoWindows.psm1') { 'HashMismatch' } else { 'Valid' }); SignerCertificate = [pscustomobject]@{ Subject = 'CN=Teste' } } }
    $a = Test-AssinaturaScript
    [pscustomobject]@{ Aprovado = $a; Log = (@($Script:LogT) -join ' | ') } } $Entrada
'JSON|' + ($res | ConvertTo-Json -Compress)
'@
    $r -and ($r.Aprovado -eq $false) -and ("$($r.Log)" -match 'ManutencaoWindows\.psm1=HashMismatch') -and ("$($r.Log)" -match 'Manutencao-Windows\.ps1=Valid') }
Test-Caso -Id 'B5' -Tipo Reproducao 'Harness: o .psm1 empacotado é carregado pelo PARSER (GetScriptBlock), nunca por dot-source do caminho (o Windows abriria o arquivo no programa associado); $PSScriptRoot = pasta do módulo' {
    if (-not $Script:Tem77) { return $false }
    $p = Get-PacoteEmpacotadoT; if (-not $p) { return $false }
    $r = Invoke-FilhoT -Variaveis @{ Harness = (Join-Path $p 'Tests\Harness.ps1'); Entrada = (Join-Path $p 'Manutencao-Windows.ps1') } -Roteiro @'
. $Harness
$plano = Get-PlanoImportacao -Caminho $Entrada
. $plano.Bloco
'JSON|' + ([pscustomobject]@{ Modo = $plano.Modo; Bloco = "$($plano.Bloco)"; RaizMod = $Script:RaizModulo; Emp = [bool]$Script:ModuloEmpacotado; Funcoes = @(Get-Command -CommandType Function | Where-Object { $_.Name -eq 'Get-DecisaoPoliticaPerfil' }).Count } | ConvertTo-Json -Compress)
'@
    $r -and ($r.Modo -eq 'Modulo') -and ("$($r.Bloco)" -match 'Parser\]::ParseFile\(.*ManutencaoWindows\.psm1.*\.GetScriptBlock\(\)') -and ("$($r.Bloco)" -notmatch "(?m)^\. '[^']+\.psm1'") -and $r.Emp -and ($r.Funcoes -eq 1) -and
    ("$($r.RaizMod)".TrimEnd('\') -ieq ([IO.Path]::GetFullPath((Join-Path $p 'Modulo\ManutencaoWindows')).TrimEnd('\'))) }
Test-Caso -Id 'B6' -Tipo Contrato 'Parser: New-Pacote monta o pacote (bundle conferido) e roda Test-Pacote, assinatura, SUÍTES, manifesto e ZIP sobre o pacote MONTADO; a fonte não é assinada nem testada no lugar do pacote' {
    $arq = Join-Path $Script:RaizFerramentas 'New-Pacote.ps1'
    if (-not [IO.File]::Exists($arq)) { return $false }
    $tx = [IO.File]::ReadAllText($arq)
    $pos = { param($s) $tx.IndexOf($s, [StringComparison]::Ordinal) }
    $iBundle = & $pos 'Tools\New-BundleModulo.ps1''), ''-Origem'''; $iTesteP = & $pos '''Test-Pacote no PACOTE montado'; $iAss = & $pos '''-Raiz'', $pacote, ''-CertificadoThumbprint'', $CertificadoThumbprint, ''-Etapa'', ''Codigo'''
    $iSuites = & $pos '(Join-Path $pacote "Tests\$s.ps1")'; $iRel = & $pos '(Join-Path $pacote ''Tools\Export-RelatorioTestes.ps1'')'; $iMan = & $pos '$man = Join-Path $pacote ''SHA256SUMS.txt'''; $iZip = & $pos 'CreateEntryFromFile'
    $ordem = @($iBundle, $iTesteP, $iAss, $iSuites, $iRel, $iMan, $iZip)
    if (@($ordem | Where-Object { $_ -lt 0 }).Count) { Write-Host ('      marcador ausente: {0}' -f ($ordem -join ',')) -ForegroundColor Yellow; return $false }
    $crescente = $true; for ($k = 1; $k -lt $ordem.Count; $k++) { if ($ordem[$k] -le $ordem[$k - 1]) { $crescente = $false } }
    $crescente -and ($tx.IndexOf('''-Raiz'', $Raiz, ''-CertificadoThumbprint''', [StringComparison]::Ordinal) -lt 0) -and
    $tx.Contains('$rel.StartsWith($relModulo, [StringComparison]::OrdinalIgnoreCase)') -and $tx.Contains('$teste = Join-Path $pacote ''Tools\Test-Pacote.ps1''') -and
    $tx.Contains('Get-ChildItem -LiteralPath $pacote -Recurse -File -Force | Sort-Object FullName') }
}

# =============================================================================
if (Test-Grupo 'T') {
Write-Host ''; Write-Host '=== T — TELEMETRIA SEM SEGURAR A TRAVA ===' -ForegroundColor Cyan
Test-Caso -Id 'T1' -Tipo Reproducao 'Exceção na manutenção com a trava adquirida: a trava é liberada ANTES do envio da telemetria (um coletor lento não segura outra execução)' {
    if (-not (Test-FuncaoExiste 'Invoke-ManutencaoWindows')) { return $false }
    Reset-TodosMocks; $Script:Log.Clear()
    $Script:TravaNoEnvio = 'não chamado'
    # a sandbox troca Exit-BloqueioManutencao por um no-op (a real mexe num mutex nomeado): aqui vale a definição
    # REAL do código sob teste, sobre um mutex FICTÍCIO (objeto comum: liberar/descartar falham e são ignorados)
    $fx = (Get-AstCodigo -Caminho $ScriptPath).Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Exit-BloqueioManutencao' }, $true)
    if (-not $fx) { return $false }
    Set-Mock 'Exit-BloqueioManutencao' $fx.Body.GetScriptBlock()
    Set-Mock 'Invoke-Main' { $Script:MutexManutencao = [pscustomobject]@{ Fake = $true }; throw 'falha simulada com a trava adquirida' }
    Set-Mock 'Send-TelemetriaManutencao' { $Script:TravaNoEnvio = $(if ($null -eq $Script:MutexManutencao) { 'liberada' } else { 'presa' }); [pscustomobject]@{ Enviado = $false } }
    $antes = @{ Est = $Script:Estado.LogFile }
    $Script:Estado.LogFile = $null
    $Script:CodT1 = $null; $reg = @()
    try { $reg = @(Get-RegistrosConsole -ManterSilencioso { $Script:CodT1 = Invoke-ManutencaoWindows -Modo Corporativo -DiasInatividade 180 -Silencioso -NaoPausar -CaminhoEntrada $ScriptPath }) } catch { $Script:CodT1 = 'exceção' }
    finally { Reset-Mock 'Invoke-Main'; Reset-Mock 'Send-TelemetriaManutencao'; Reset-Mock 'Exit-BloqueioManutencao'; $Script:Estado.LogFile = $antes.Est; $Script:ColetaParalela = $false; Set-Variable -Name Silencioso -Scope Script -Value $true }
    ($Script:CodT1 -eq 1) -and ($Script:TravaNoEnvio -eq 'liberada') -and ($null -eq $Script:MutexManutencao) -and (@(Find-RegistroConsole -Registros $reg -Padrao '\[ERRO FATAL\] falha simulada com a trava adquirida').Count -eq 1) }
Test-Caso -Id 'T2' -Tipo Reproducao 'Prazo padrão da telemetria: 2 s (esquema, padrão interno, config.json entregue e config.schema.json); faixa 1–30 mantida' {
    if (-not $Script:Schema.Contains('TelemetriaTimeoutSegundos')) { return $false }
    $s = $Script:Schema['TelemetriaTimeoutSegundos']
    $cfg = [IO.File]::ReadAllText((Join-Path $Script:RaizPacote 'Config\config.json')) | ConvertFrom-Json
    $esq = [IO.File]::ReadAllText((Join-Path $Script:RaizPacote 'Config\config.schema.json')) | ConvertFrom-Json
    ($s.Padrao -eq 2) -and ($s.Min -eq 1) -and ($s.Max -eq 30) -and ((Get-DefaultConfig).TelemetriaTimeoutSegundos -eq 2) -and ($cfg.TelemetriaTimeoutSegundos -eq 2) -and ($esq.properties.TelemetriaTimeoutSegundos.default -eq 2) }
Test-Caso -Id 'T3' -Tipo Contrato 'Parser: no finally da entrada, Exit-BloqueioManutencao vem antes de Send-TelemetriaManutencao' {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Invoke-ManutencaoWindows' }, $true)
    if (-not $f) { return $false }
    $tr = $f.Find({ param($x) $x -is [System.Management.Automation.Language.TryStatementAst] -and $x.Finally }, $true)
    if (-not $tr) { return $false }
    $cmds = @($tr.Finally.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] }, $true) | Sort-Object { $_.Extent.StartOffset } | ForEach-Object { $_.GetCommandName() })
    $iE = [Array]::IndexOf($cmds, 'Exit-BloqueioManutencao'); $iS = [Array]::IndexOf($cmds, 'Send-TelemetriaManutencao')
    ($iE -ge 0) -and ($iS -ge 0) -and ($iE -lt $iS) }
}

# =============================================================================
if (Test-Grupo 'P') {
Write-Host ''; Write-Host '=== P — PESTER 3.4.0 ===' -ForegroundColor Cyan
$Script:PesterSuites = [ordered]@{ 'Invoke-TestesRegressao' = 'Regressao.Tests.ps1'; 'Invoke-TestesLogica' = 'Logica.Tests.ps1'; 'Invoke-Tests' = 'Windows.Tests.ps1' }
Test-Caso -Id 'P1' -Tipo Reproducao 'Três suítes em Pester 3.4.0: runner chama Invoke-SuitePester com o .Tests.ps1; cada Test-Caso está num It; nenhum exit no arquivo do Pester' {
    $p34 = @(Get-Module -ListAvailable -Name Pester | Where-Object { $_.Version -eq [version]'3.4.0' }).Count -ge 1
    $ok = $p34 -and [IO.File]::Exists((Join-Path $Script:RaizTestesPacote 'PesterSuite.ps1'))
    foreach ($s in $Script:PesterSuites.Keys) {
        $run = Join-Path $Script:RaizTestesPacote "$s.ps1"; $tst = Join-Path $Script:RaizTestesPacote $Script:PesterSuites[$s]
        if (-not ([IO.File]::Exists($run) -and [IO.File]::Exists($tst))) { $ok = $false; continue }
        $tk = $null; $er = $null; $aR = [System.Management.Automation.Language.Parser]::ParseFile($run, [ref]$tk, [ref]$er)
        $tk = $null; $er = $null; $aT = [System.Management.Automation.Language.Parser]::ParseFile($tst, [ref]$tk, [ref]$er)
        $chama = @($aR.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] -and $x.GetCommandName() -eq 'Invoke-SuitePester' }, $true)).Count -eq 1
        $casos = @($aT.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] -and $x.GetCommandName() -eq 'Test-Caso' }, $true))
        $foraIt = @($casos | Where-Object { $q = $_.Parent; $dentro = $false; while ($q) { if ($q -is [System.Management.Automation.Language.CommandAst] -and $q.GetCommandName() -eq 'It') { $dentro = $true; break }; $q = $q.Parent }; -not $dentro })
        $its = @($aT.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] -and $x.GetCommandName() -eq 'It' }, $true)).Count
        $exits = @($aT.FindAll({ param($x) $x -is [System.Management.Automation.Language.ExitStatementAst] }, $true)).Count
        if (-not $chama -or $casos.Count -lt 100 -or $foraIt.Count -or $its -ne $casos.Count -or $exits) { $ok = $false; Write-Host ("      {0}: runner={1} casos={2} fora de It={3} It={4} exit={5}" -f $s, $chama, $casos.Count, $foraIt.Count, $its, $exits) -ForegroundColor Yellow }
    }
    $ok }
function New-SuitePesterT { param([string]$Corpo)
    $d = New-PastaT 'pester'
    foreach ($x in 'Harness.ps1', 'PesterSuite.ps1', 'TelaObjetos.ps1') { Microsoft.PowerShell.Management\Copy-Item -LiteralPath (Join-Path $Script:RaizTestesPacote $x) -Destination $d }
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path (Join-Path (Split-Path $d) 'Tools') -Force | Out-Null
    foreach ($x in 'CodigoFonte.ps1', 'LinhagemRelease.ps1') { Microsoft.PowerShell.Management\Copy-Item -LiteralPath (Join-Path $Script:RaizFerramentas $x) -Destination (Join-Path (Split-Path $d) 'Tools') -Force }
    $cab = "param([string]`$ArquivoResultado)`r`n. (Join-Path `$PSScriptRoot 'Harness.ps1')`r`n`$Script:H.Suite = 'Sintetica'`r`n"
    [IO.File]::WriteAllText((Join-Path $d 'Sintetica.Tests.ps1'), $cab + $Corpo + "`r`n`$null = Write-ResumoSuite -ArquivoResultado `$ArquivoResultado`r`n", (New-Object Text.UTF8Encoding($true)))
    $run = "param([string]`$ArquivoResultado)`r`n. (Join-Path `$PSScriptRoot 'PesterSuite.ps1')`r`n`$p = @{}; foreach (`$k in `$PSBoundParameters.Keys) { `$p[`$k] = `$PSBoundParameters[`$k] }`r`nexit (Invoke-SuitePester -Arquivo (Join-Path `$PSScriptRoot 'Sintetica.Tests.ps1') -Parametros `$p)`r`n"
    [IO.File]::WriteAllText((Join-Path $d 'Invoke-Sintetica.ps1'), $run, (New-Object Text.UTF8Encoding($true)))
    return $d }
function Invoke-SuitePesterT { param([string]$Dir) $j = Join-Path $Dir 'res.json'
    $o = @(& $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Dir 'Invoke-Sintetica.ps1') -ArquivoResultado $j 2>&1 | ForEach-Object { "$_" }); $c = $LASTEXITCODE
    $r = $null; try { $r = [IO.File]::ReadAllText($j) | ConvertFrom-Json } catch { }
    return [pscustomobject]@{ Codigo = $c; Saida = @($o); Json = $r } }
Test-Caso -Id 'P2' -Tipo Reproducao 'Runner Pester: um caso que falha => código 1; relatório do harness com os dois casos (1 FAIL) e coerente com o Pester' {
    if (-not $Script:Tem77) { return $false }
    $d = New-SuitePesterT -Corpo "Describe 'Sintetica' {`r`n    It '[S1] passa' { Assert-CasoPester (Test-Caso -PassThru -Id 'S1' 'passa' { `$true }) }`r`n    It '[S2] falha' { Assert-CasoPester (Test-Caso -PassThru -Id 'S2' 'falha' { `$false }) }`r`n}"
    $r = Invoke-SuitePesterT $d
    ($r.Codigo -eq 1) -and $r.Json -and ($r.Json.Total -eq 2) -and ($r.Json.Falhou -eq 1) -and (@($r.Json.Casos | Where-Object { $_.Id -eq 'S2' -and $_.Resultado -eq 'FAIL' }).Count -eq 1) -and ((@($r.Saida) -join ' ') -match 'Pester 3\.4\.0: 2 It \| 1 passou \| 1 falhou') }
Test-Caso -Id 'P3' -Tipo Reproducao 'Runner Pester: tudo passa no Pester mas o harness acusa violação da sandbox FORA de caso => incoerência e código 1' {
    if (-not $Script:Tem77) { return $false }
    $d = New-SuitePesterT -Corpo "Describe 'Sintetica' { It '[S1] passa' { Assert-CasoPester (Test-Caso -PassThru -Id 'S1' 'passa' { `$true }) } }`r`n[void]`$Script:H.Violacoes.Add([pscustomobject]@{ Nome = 'Get-CimInstance'; Detalhe = 'chamada real fora de caso (simulada)'; Caso = `$null })"
    $r = Invoke-SuitePesterT $d
    ($r.Codigo -eq 1) -and $r.Json -and ($r.Json.Falhou -eq 1) -and ((@($r.Saida) -join ' ') -match 'Pester \(1 casos, 0 falha\(s\)\) . harness \(2 casos, 1 falha\(s\)\)') }
Test-Caso -Id 'P4' -Tipo Reproducao 'Contrato das suítes em Pester: o SHA-256 cobre runner + .Tests.ps1 (mudar só o .Tests.ps1 muda o hash); casos literais do .Tests.ps1 entram na conferência' {
    $val = Join-Path $Script:RaizFerramentas 'Test-RelatorioSuite.ps1'
    if (-not [IO.File]::Exists($val)) { return $false }
    . $val
    if (-not (Get-Command Get-HashSuite -ErrorAction SilentlyContinue)) { return $false }
    $d = New-PastaT 'contratop'; $tt = Join-Path $d 'Tests'; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $tt -Force | Out-Null
    foreach ($x in 'Invoke-TestesLogica.ps1', 'Logica.Tests.ps1') { Microsoft.PowerShell.Management\Copy-Item -LiteralPath (Join-Path $Script:RaizTestesPacote $x) -Destination $tt }
    $h1 = Get-HashSuite -Raiz $d -Arquivo 'Invoke-TestesLogica'; $hRunner = (Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath (Join-Path $tt 'Invoke-TestesLogica.ps1') -Algorithm SHA256).Hash
    [IO.File]::AppendAllText((Join-Path $tt 'Logica.Tests.ps1'), "`r`n# mudança só no corpo`r`n")
    $h2 = Get-HashSuite -Raiz $d -Arquivo 'Invoke-TestesLogica'
    $tp = [IO.File]::ReadAllText((Join-Path $Script:RaizFerramentas 'Test-Pacote.ps1'))
    ($h1 -match '^[0-9A-F]{64}$') -and ($h1 -ne $hRunner) -and ($h2 -ne $h1) -and (@(Get-ArquivosSuite -Raiz $d -Arquivo 'Invoke-TestesLogica').Count -eq 2) -and
    ($tp -match 'foreach \(\$caminhoS in @\(Get-ArquivosSuite -Raiz \$Raiz -Arquivo \$arqS\)\)') }
}

# =============================================================================
if (Test-Grupo 'R') {
Write-Host ''; Write-Host '=== R — RELATÓRIO CONSOLIDADO (NUnit / JUnit) ===' -ForegroundColor Cyan
$Script:ArqExp = Join-Path $Script:RaizFerramentas 'Export-RelatorioTestes.ps1'
$Script:TemExp = [IO.File]::Exists($Script:ArqExp)
if ($Script:TemExp) { . (Join-Path $Script:RaizFerramentas 'Test-RelatorioSuite.ps1') }
function New-ResultadosT { param([int]$FalhasLogica = 0)
    $d = New-PastaT 'res'
    foreach ($s in 'Invoke-TestesLogica', 'Test-Launcher') { foreach ($ed in 'ps51', 'ps7') {
        $n = (Get-SuitesGate)[$s]; $casos = @(foreach ($i in 1..3) { [ordered]@{ Suite = $n; Id = "C$i"; Tipo = 'Regressao'; Nome = "caso <$i> & ""aspas"""; Resultado = $(if ($s -eq 'Invoke-TestesLogica' -and $i -le $FalhasLogica) { 'FAIL' } else { 'PASS' }); Detalhe = $(if ($s -eq 'Invoke-TestesLogica' -and $i -le $FalhasLogica) { 'condição falsa <x>' } else { '' }) } })
        $f = @($casos | Where-Object { $_.Resultado -eq 'FAIL' }).Count
        $o = [ordered]@{ Suite = $n; Script = 'Manutencao-Windows.ps1'; ScriptSha256 = ('A' * 64); DataUtc = '2026-10-02T12:00:00.0000000Z'; SO = 'Microsoft Windows NT 10.0.26100.0'; Importacao = 'Modulo'
                         PowerShell = $(if ($ed -eq 'ps51') { '5.1.26100.1' } else { '7.6.6' }); Edicao = $(if ($ed -eq 'ps51') { 'Desktop' } else { 'Core' }); Passou = 3 - $f; Falhou = $f; Total = 3; Casos = $casos }
        [IO.File]::WriteAllText((Join-Path $d ('{0}-{1}.json' -f $s, $ed)), (ConvertTo-Json -InputObject $o -Depth 5), (New-Object Text.UTF8Encoding($false))) } }
    return $d }
function Get-GateT { param([string]$Dir) @(foreach ($a in Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Dir -Filter *.json) { $c = Get-CategoriaRelatorio $a.Name; $o = [IO.File]::ReadAllText($a.FullName) | ConvertFrom-Json; [pscustomobject]@{ Edicao = $c.Edicao; Suite = "$($o.Suite)"; Total = $o.Total; Falhou = $o.Falhou; Rotulo = ('PowerShell {0} ({1})' -f $o.PowerShell, $o.Edicao) } }) }
Test-Caso -Id 'R1' -Tipo Reproducao 'Relatório consolidado: NUnit 2.5 e JUnit gerados dos JSON do gate (2 suítes x 2 edições), XML válido com caracteres especiais, totais e falhas coerentes' {
    if (-not $Script:TemExp) { return $false }
    $d = New-ResultadosT -FalhasLogica 1
    $o = @(& $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File $Script:ArqExp -Diretorio $d 2>&1 | ForEach-Object { "$_" }); $c = $LASTEXITCODE
    $g = @(Get-GateT $d)
    $pn = @(Test-RelatorioConsolidado -Caminho (Join-Path $d 'relatorio-nunit.xml') -Formato NUnit -Gate $g); $pj = @(Test-RelatorioConsolidado -Caminho (Join-Path $d 'relatorio-junit.xml') -Formato JUnit -Gate $g)
    $x = New-Object Xml.XmlDocument; $x.Load((Join-Path $d 'relatorio-nunit.xml'))
    $falha = @($x.SelectNodes("//test-case[@result='Failure']"))
    ($c -eq 0) -and ($pn.Count -eq 0) -and ($pj.Count -eq 0) -and ($x.DocumentElement.GetAttribute('total') -eq '12') -and ($x.DocumentElement.GetAttribute('failures') -eq '2') -and
    ($falha.Count -eq 2) -and ("$($falha[0].SelectSingleNode('failure/message').InnerText)" -eq 'condição falsa <x>') -and ((@($x.SelectNodes('//test-case')) | Where-Object { $_.GetAttribute('name') -match 'caso <1> & "aspas"' }).Count -ge 1) }
Test-Caso -Id 'R2' -Tipo Reproducao 'Relatório consolidado adulterado (falha inventada / caso removido) ou XML estranho na pasta: a validação do gate reprova' {
    if (-not $Script:TemExp) { return $false }
    $d = New-ResultadosT
    $null = & $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File $Script:ArqExp -Diretorio $d 2>&1
    $g = @(Get-GateT $d)
    $j = [IO.File]::ReadAllText((Join-Path $d 'relatorio-junit.xml')); $re = [regex]'(<testcase [^>]*?)\s*/>'
    [IO.File]::WriteAllText((Join-Path $d 'relatorio-junit.xml'), $re.Replace($j, '$1><failure message="x">x</failure></testcase>', 1), (New-Object Text.UTF8Encoding($false)))
    $n = New-Object Xml.XmlDocument; $n.Load((Join-Path $d 'relatorio-nunit.xml')); $tc = $n.SelectSingleNode('//test-case'); [void]$tc.ParentNode.RemoveChild($tc); $n.Save((Join-Path $d 'relatorio-nunit.xml'))
    [IO.File]::WriteAllText((Join-Path $d 'outro.xml'), '<a/>', (New-Object Text.UTF8Encoding($false)))
    $pj = @(Test-RelatorioConsolidado -Caminho (Join-Path $d 'relatorio-junit.xml') -Formato JUnit -Gate $g); $pn = @(Test-RelatorioConsolidado -Caminho (Join-Path $d 'relatorio-nunit.xml') -Formato NUnit -Gate $g)
    $pasta = @(Test-PastaResultados -Diretorio $d -HashScript ('A' * 64) -HashLauncher ('A' * 64) -Contrato $null)
    ($pj.Count -ge 1) -and ($pn.Count -ge 1) -and (@($pasta | Where-Object { $_.Arquivo -eq 'outro.xml' -and @($_.Problemas).Count }).Count -eq 1) }
Test-Caso -Id 'R3' -Tipo Contrato 'Sem dados pessoais no relatório consolidado: nenhum nome de computador, usuário ou caminho local' {
    if (-not $Script:TemExp) { return $false }
    $d = New-ResultadosT
    $null = & $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File $Script:ArqExp -Diretorio $d 2>&1
    $ok = $true
    foreach ($a in 'relatorio-nunit.xml', 'relatorio-junit.xml') {
        $t = [IO.File]::ReadAllText((Join-Path $d $a))
        foreach ($s in @($env:COMPUTERNAME, $env:USERNAME, $d, $env:TEMP) | Where-Object { $_ -and $_.Length -ge 3 }) { if ($t.IndexOf($s, [StringComparison]::OrdinalIgnoreCase) -ge 0) { $ok = $false; Write-Host "      $a contém dado local" -ForegroundColor Yellow } } }
    $ok }
}

# =============================================================================
if (Test-Grupo 'O') {
Write-Host ''; Write-Host '=== O — TELA SOBRE OBJETOS (SEM CAPTURA DE TELA) ===' -ForegroundColor Cyan
Test-Caso -Id 'O1' -Tipo Reproducao 'Parser: nenhuma suíte do gate (runner e .Tests.ps1) achata a tela (Get-TextoLinhaTela, -join sobre .T) nem junta a saída do console (6>&1, *>&1, Start-Transcript, SetOut); só Tests\TelaObjetos.ps1 lê o fluxo de informação' {
    $val = Join-Path $Script:RaizFerramentas 'Test-RelatorioSuite.ps1'
    if (-not [IO.File]::Exists($val)) { return $false }
    . $val
    if (-not (Get-Command Get-ArquivosSuite -ErrorAction SilentlyContinue)) { return $false }
    $achar = { param($ast) @($ast.FindAll({ param($x) ($x -is [System.Management.Automation.Language.CommandAst] -and $x.GetCommandName() -in 'Get-TextoLinhaTela', 'Start-Transcript') -or
        ($x -is [System.Management.Automation.Language.MergingRedirectionAst] -and $x.FromStream -in 'Information', 'All' -and $x.ToStream -eq 'Output') -or
        ($x -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and "$($x.Member)" -eq 'SetOut') -or
        ($x -is [System.Management.Automation.Language.BinaryExpressionAst] -and $x.Operator -eq 'Join' -and $x.Left.Extent.Text -match '\.T\b') -or
        ($x -is [System.Management.Automation.Language.UnaryExpressionAst] -and $x.TokenKind -eq 'Join' -and $x.Child.Extent.Text -match '\.T\b') }, $true)) }
    $ruins = @()
    foreach ($s in (Get-SuitesGate).Keys) { foreach ($f in @(Get-ArquivosSuite -Raiz $Script:RaizPacote -Arquivo $s)) {
        if (-not [IO.File]::Exists($f)) { $ruins += "$s ausente"; continue }
        $tk = $null; $er = $null; $n = @(& $achar ([System.Management.Automation.Language.Parser]::ParseFile($f, [ref]$tk, [ref]$er))).Count
        if ($n) { $ruins += ('{0}: {1}' -f [IO.Path]::GetFileName($f), $n) } } }
    $to = Join-Path $Script:RaizTestesPacote 'TelaObjetos.ps1'
    $tk = $null; $er = $null; $nTo = if ([IO.File]::Exists($to)) { @(& $achar ([System.Management.Automation.Language.Parser]::ParseFile($to, [ref]$tk, [ref]$er))).Count } else { -1 }
    if ($ruins.Count) { Write-Host ('      {0}' -f ($ruins -join '; ')) -ForegroundColor Yellow }
    ($ruins.Count -eq 0) -and ($nTo -eq 1) }
Test-Caso -Id 'O2' -Tipo Reproducao 'Pacote sem capturas de tela: Tests\Transcricoes ausente; ferramentas de captura (Invoke-CapturaConsole, Invoke-CapturaWindowsTerminal, Invoke-CapturaTelas750, Show-FixturasPainel) ausentes e não referenciadas' {
    $fora = @('Invoke-CapturaConsole', 'Invoke-CapturaWindowsTerminal', 'Invoke-CapturaTelas750', 'Show-FixturasPainel')
    $re = '(?i)\b(' + ($fora -join '|') + ')(\.ps1)?\b'
    $refs = @()
    # filtro pela extensão (no 5.1, -Include com -LiteralPath -Recurse é ignorado e traria .md/.json)
    foreach ($a in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:RaizPacote -Recurse -File | Where-Object { $_.Extension -in '.ps1', '.psm1', '.bat' -and $_.Name -ne 'Invoke-TestesRevisao770.ps1' })) {
        if ($a.Extension -eq '.bat') { if ([IO.File]::ReadAllText($a.FullName) -match $re) { $refs += $a.Name }; continue }
        $tk = $null; $er = $null; $ast = [System.Management.Automation.Language.Parser]::ParseFile($a.FullName, [ref]$tk, [ref]$er)
        $n = @($ast.FindAll({ param($x) ($x -is [System.Management.Automation.Language.CommandAst] -and "$($x.GetCommandName())" -match $re) -or
            (($x -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $x -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) -and "$($x.Value)" -match $re) }, $true)).Count
        if ($n) { $refs += ('{0} ({1})' -f $a.Name, $n) } }
    if ($refs.Count) { Write-Host ('      referências: {0}' -f ($refs -join '; ')) -ForegroundColor Yellow }
    (-not [IO.Directory]::Exists((Join-Path $Script:RaizTestesPacote 'Transcricoes'))) -and (@($fora | Where-Object { [IO.File]::Exists((Join-Path $Script:RaizTestesPacote ($_ + '.ps1'))) -or [IO.File]::Exists((Join-Path $Script:RaizFerramentas ($_ + '.ps1'))) }).Count -eq 0) -and
    ($refs.Count -eq 0) -and [IO.File]::Exists((Join-Path $Script:RaizTestesPacote 'Fixturas-Painel.ps1')) }
Test-Caso -Id 'O3' -Tipo Unitario 'Auxiliares de objetos: conta quebrada em pedaços (aceita) x cortada (recusada); campo com linha de continuação; opção pela estrutura número/"  "/rótulo; bordas e margem da linha' {
    if (-not $Script:Tem77) { return $false }
    $S = { param($t, $c = 'Padrao') [pscustomobject]@{ T = $t; C = $c } }
    $ls = @(@((& $S ' '), (& $S 'Usuário da sessão: '), (& $S 'CONTOSO\maria.')), @((& $S (' ' * 20)), (& $S 'fernanda.silva')), @((& $S ' '), (& $S ' 7' 'Cyan'), (& $S '  '), (& $S 'Atualizar' 'Cyan')), @((& $S ' '), (& $S 'Título' 'Cyan'), (& $S '      '), (& $S 'v1')))
    $op = @(Get-OpcoesMenuTela -Linhas $ls)
    (Test-TextoEmPedacos -Linhas $ls -Texto 'CONTOSO\maria.fernanda.silva') -and -not (Test-TextoEmPedacos -Linhas $ls -Texto 'CONTOSO\maria.fernanda.silvaX') -and -not (Test-TextoEmPedacos -Linhas $ls -Texto 'CONTOSO\mariafernanda') -and
    ((@(Get-PalavrasCampo -Linhas $ls -Rotulo 'Usuário da sessão:') -join '|') -ceq 'CONTOSO\maria.|fernanda.silva') -and
    ($op.Count -eq 1) -and ($op[0].Numero -eq 7) -and ($op[0].Rotulo -ceq 'Atualizar') -and ($op[0].CorNumero -eq 'Cyan') -and
    (Test-LinhaBordas -Linha $ls[3] -Esquerda 'Título' -Direita 'v1' -Largura 15 -Margem 1) -and -not (Test-LinhaBordas -Linha $ls[3] -Esquerda 'Título' -Direita 'v1' -Largura 16 -Margem 1) }
Test-Caso -Id 'O4' -Tipo Reproducao 'Registros de console como objetos: cada Write-Host é um registro (texto, cor, sem quebra); nada é juntado' {
    if (-not $Script:Tem77) { return $false }
    $noColor = $env:NO_COLOR; $env:NO_COLOR = $null
    try { $r = @(Get-RegistrosConsole -ManterSilencioso { Microsoft.PowerShell.Utility\Write-Host 'a' -ForegroundColor Cyan -NoNewline; Microsoft.PowerShell.Utility\Write-Host 'b' }) } finally { $env:NO_COLOR = $noColor }
    ($r.Count -eq 2) -and ($r[0].Texto -ceq 'a') -and ($r[0].Cor -eq 'Cyan') -and $r[0].SemQuebra -and ($r[1].Texto -ceq 'b') -and -not $r[1].SemQuebra -and ((Find-SequenciaRegistros -Registros $r -Textos @('a', 'b')) -eq 0) }
}

# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.6.0 ===' -ForegroundColor Cyan
$Script:AlteracoesDeclaradas = [ordered]@{
    'Get-ArquivosCodigoExecucao' = '7.7: módulo EMPACOTADO — o código é entrada + manifesto + .psm1 (sem Privado); antes, a verificação de assinatura veria só a entrada'
    'Invoke-ManutencaoWindows'   = '7.7: a trava de execução é liberada ANTES do envio da telemetria (caminho de exceção)'
}
Test-Caso -Id 'V1' -Tipo Contrato 'PARIDADE com a 7.6.0: toda função da 7.6.0 existe e tem o MESMO texto, salvo as alterações declaradas (e justificadas) nesta suíte' {
    $arq = Join-Path $Script:RaizTestesPacote 'impressao-funcoes-v7.6.0.json'
    if (-not [IO.File]::Exists($arq)) { return $false }
    $imp = [IO.File]::ReadAllText($arq) | ConvertFrom-Json
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $atual = @{}; foreach ($f in $ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { $atual[$f.Name] = $f.Extent.Text }
    $sha = [Security.Cryptography.SHA256]::Create(); $faltam = @(); $mudaram = @()
    foreach ($p in $imp.Funcoes.PSObject.Properties) {
        if (-not $atual.ContainsKey($p.Name)) { $faltam += $p.Name; continue }
        $h = (($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($atual[$p.Name] -replace "`r`n", "`n"))) | ForEach-Object { $_.ToString('X2') }) -join '')
        if ($h -ne $p.Value) { $mudaram += $p.Name }
    }
    $sha.Dispose()
    $posteriores = Get-AlteracoesPosteriores -Versao '7.7.0'   # 7.8 — as declaradas pelas versões seguintes; a lista própria continua exata
    $naoDecl = @($mudaram | Where-Object { -not $Script:AlteracoesDeclaradas.Contains($_) -and -not $posteriores.Contains($_) }); $semMud = @($Script:AlteracoesDeclaradas.Keys | Where-Object { $mudaram -notcontains $_ })
    if ($faltam.Count -or $naoDecl.Count -or $semMud.Count) { Write-Host ("      faltam: {0} | mudaram sem declaração: {1} | declaradas sem mudança: {2}" -f ($faltam -join ','), ($naoDecl -join ','), ($semMud -join ',')) -ForegroundColor Yellow }
    ($faltam.Count -eq 0) -and ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) -and (@($imp.Funcoes.PSObject.Properties).Count -ge 320) }
}

# =============================================================================
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
