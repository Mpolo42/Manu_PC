#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.6.0: arquitetura em MÓDULO (manifesto .psd1 + módulo raiz .psm1 +
    Privado\*.ps1) sem mudança de comportamento; e, nas fases seguintes da
    rodada, pré-voo por tarefa, elevação, coleta paralela, hook de commit,
    telemetria e assinatura. Portátil: somente mocks, espiões, processos filhos
    com dados FICTÍCIOS e cópias em pasta temporária (nada é executado no Windows
    real além de importar o módulo e chamar funções com Invoke-Main simulado).

.DESCRIPTION
    Grupos:
      M  módulo — manifesto e exportações, importação real (processo filho),
         fiação da entrada (parâmetros no escopo do módulo, código de saída),
         entrada sem módulo, hash do código, assinatura de TODOS os arquivos,
         elevação relança a ENTRADA, arquivos só com definições, e PARIDADE:
         toda função da 7.5.0 com o mesmo texto, salvo as alterações declaradas;
      P  pré-voo por tarefa — funções puras, aborto ANTES de qualquer alteração
         (2 sem admin, 10 sem AD/Secure Boot), JSON e linha PREVOO|, leitura
         LDAP só do rootDSE com prazo, tarefas de leitura nunca abortam;
      E  elevação por opção [ADM] no menu técnico — recusou/falhou cancela,
         elevou encerra a instância limitada com o código da elevada;
      L  coleta paralela — equivalência paralelo x sequencial (ordem e valores),
         ganho de tempo no PowerShell 7, sequencial no 5.1, erro/prazo isolados
         por item, os dois ramos de Get-EvidenciaAtividadeAD, ativação só pela
         entrada real e o MESMO bloco LDAP (somente leitura);
      H  hook de commit num repositório git DESCARTÁVEL (pasta temporária do
         teste): só o staged é validado, quebra de contrato e erro de sintaxe
         bloqueiam, permissão explícita, Test-Pacote real, instalador e commit
         real barrado pelo hook;
      T  telemetria — URL, mascaramento, desligada por padrão, simulação, envio
         REAL a um receptor local (127.0.0.1) com token por variável de ambiente,
         coletor com erro, contratos;
      S  assinatura (dublês; sem certificado real nesta máquina) e Test-Pacote
         recusando código com assinatura inválida.
    Tipos: Reproducao (falha na 7.5.0), Regressao, Positivo, Contrato.

.EXAMPLE
    .\Invoke-TestesRevisao760.ps1
    .\Invoke-TestesRevisao760.ps1 -ScriptPath <7.5.0>\Manutencao-Windows.ps1   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('M', 'P', 'E', 'L', 'H', 'T', 'S'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
# 7.7 — a saída do console é verificada como OBJETOS (registros): Tests\TelaObjetos.ps1
. (Join-Path $raizTestes 'TelaObjetos.ps1')
# 7.8 — alterações declaradas pelas versões POSTERIORES (cadeia de paridade): Tests\Alteracoes-Declaradas.ps1
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
$Script:H.Suite = 'Revisao760'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('M', 'P', 'E', 'L', 'H', 'T', 'S') -Solicitados $Grupos
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw760'
Write-Host ("Script: {0} | importação: {1} | PowerShell {2}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }
function Get-LogJ { return (@($Script:Log) -join "`n") }
function Get-CodigoSemComentarios { param([string]$Texto)
    $tk = $null; $er = $null; [void][System.Management.Automation.Language.Parser]::ParseInput($Texto, [ref]$tk, [ref]$er)
    $sb = New-Object System.Text.StringBuilder; $pos = 0
    foreach ($x in @($tk | Where-Object { $_.Kind -eq 'Comment' })) { [void]$sb.Append($Texto.Substring($pos, $x.Extent.StartOffset - $pos)); $pos = $x.Extent.EndOffset }
    [void]$sb.Append($Texto.Substring($pos)); return $sb.ToString() }
$Script:Modulo = Get-ModuloCodigo -Caminho $ScriptPath
$Script:Tem76 = [bool]$Script:Modulo -and (Test-FuncaoExiste 'Invoke-ManutencaoWindows')
# 7.7 — vale para a fonte modular e para o pacote EMPACOTADO: o arquivo é localizado pela FUNÇÃO que define (Tools\CodigoFonte.ps1)
function Get-RelArquivoDaFuncaoT { param([string]$Nome) $a = Get-ArquivoDaFuncao -Caminho $ScriptPath -Nome $Nome; if (-not $a) { return $null }; $r = [IO.Path]::GetFullPath((Split-Path -Parent $ScriptPath)).TrimEnd('\'); return $a.Substring($r.Length + 1) }
$Script:QtdCodigoEsperada = if ($Script:Modulo -and $Script:Modulo.Empacotado) { 3 } elseif ($Script:Modulo) { 3 + $Script:Modulo.Nomes.Count } else { 1 }   # entrada + manifesto + .psm1 (+ Privado)
$Script:ColetaParalelaNaCarga = $Script:ColetaParalela   # 7.6 — valor logo após carregar (deve ser $false)
$Script:ExePs = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
$Script:ExportadasEsperadas = @('Invoke-ManutencaoWindows', 'Get-DecisaoPoliticaPerfil', 'Get-AutorizacaoRegra', 'Get-AvaliacaoUsoLocal', 'Get-LimiteInatividadeMesesUtc',
                                'Get-AvaliacaoAtividadeAD', 'Get-AvaliacaoPrivilegioAD', 'Get-MapaCores', 'Get-RazaoContraste')

# processo filho do MESMO motor: importa o módulo real e executa um roteiro; devolve JSON
function Invoke-FilhoModulo { param([string]$Roteiro)
    $arq = Join-Path $Script:H.TmpBase ('filho-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.ps1')
    $cab = "`$ErrorActionPreference = 'Stop'`r`n`$Manifesto = '{0}'`r`n`$Entrada = '{1}'`r`n" -f $Script:Modulo.Manifesto.Replace("'", "''"), ([IO.Path]::GetFullPath($ScriptPath)).Replace("'", "''")
    [IO.File]::WriteAllText($arq, $cab + $Roteiro, (New-Object Text.UTF8Encoding($true)))
    $saida = @(& $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File $arq 2>&1 | ForEach-Object { "$_" })
    $json = @($saida | Where-Object { $_ -like 'JSON|*' }) | Select-Object -Last 1
    if (-not $json) { Write-Host ('      filho sem JSON: {0}' -f (($saida | Select-Object -Last 5) -join ' | ')) -ForegroundColor Yellow; return $null }
    return ($json.Substring(5) | ConvertFrom-Json)
}

# =============================================================================
if (Test-Grupo 'M') {
Write-Host ''; Write-Host '=== M — MÓDULO (SEM MUDANÇA DE COMPORTAMENTO) ===' -ForegroundColor Cyan
Test-Caso -Id 'M1' -Tipo Reproducao 'Manifesto válido (Test-ModuleManifest): versão = $Script:Versao, PS 5.1+ Desktop/Core, exporta SÓ a entrada e funções PURAS; nenhum cmdlet/variável/alias' {
    if (-not $Script:Tem76) { return $false }
    $m = Test-ModuleManifest -Path $Script:Modulo.Manifesto -ErrorAction Stop
    $exp = @($m.ExportedFunctions.Keys | Sort-Object)
    ("$($m.Version)" -eq $Script:Versao) -and ((@($exp) -join ',') -eq (@($Script:ExportadasEsperadas | Sort-Object) -join ',')) -and ($m.ExportedCmdlets.Count -eq 0) -and ($m.ExportedVariables.Count -eq 0) -and
    ($m.ExportedAliases.Count -eq 0) -and (@($m.CompatiblePSEditions) -contains 'Desktop') -and (@($m.CompatiblePSEditions) -contains 'Core') -and ("$($m.PowerShellVersion)" -eq '5.1') -and
    (@($exp | Where-Object { $_ -ne 'Invoke-ManutencaoWindows' -and @($Script:FuncoesPurasTela) -notcontains $_ }).Count -eq 0) }
Test-Caso -Id 'M2' -Tipo Reproducao 'Importação REAL (processo filho): exatamente as 9 funções públicas; executores e o adaptador Write-Host ficam internos; importar não inicia execução (sem log, sem RunId em uso)' {
    if (-not $Script:Tem76) { return $false }
    $r = Invoke-FilhoModulo @'
$mod = Import-Module -Name $Manifesto -Force -PassThru
$pub = @(Get-Command -Module ManutencaoWindows | ForEach-Object { $_.Name } | Sort-Object)
$internas = @('Remove-UserProfileControlled', 'Backup-UserProfile', 'Remove-ContaLocalSemPerfil', 'Invoke-Main', 'Write-Host' | Where-Object { Get-Command -Name $_ -CommandType Function -ErrorAction SilentlyContinue })
$wh = (Get-Command Write-Host).CommandType.ToString()
$est = & $mod { [pscustomobject]@{ Log = $Script:Estado.LogFile; Final = $Script:Estado.ExitCodeFinal; Modo = $Script:Estado.ModoEfetivo; Versao = $Script:Versao; Mutex = [bool]$Script:MutexManutencao } }
'JSON|' + ([pscustomobject]@{ Publicas = $pub; Internas = $internas; WriteHost = $wh; Estado = $est } | ConvertTo-Json -Compress -Depth 4)
'@
    $r -and ((@($r.Publicas) -join ',') -eq (@($Script:ExportadasEsperadas | Sort-Object) -join ',')) -and (@($r.Internas).Count -eq 0) -and ($r.WriteHost -eq 'Cmdlet') -and
    (-not $r.Estado.Log) -and (-not $r.Estado.Modo) -and (-not $r.Estado.Mutex) -and ($r.Estado.Versao -eq $Script:Versao) }
Test-Caso -Id 'M3' -Tipo Reproducao 'Fiação da entrada (processo filho, Invoke-Main SIMULADO no escopo do módulo): parâmetros publicados no escopo do módulo, raiz = pasta da entrada, código de saída devolvido' {
    if (-not $Script:Tem76) { return $false }
    $r = Invoke-FilhoModulo @'
$mod = Import-Module -Name $Manifesto -Force -PassThru
& $mod { Set-Item -Path 'function:script:Invoke-Main' -Value { $Script:Capturado = [pscustomobject]@{ Modo = $Modo; Interface = $Interface; Tarefas = (@($Tarefas) -join ','); Dias = $DiasInatividade; Cfg = $ConfigPath; Log = $LogPath
    Simular = [bool]$Simular; Silencioso = [bool]$Silencioso; NaoPausar = [bool]$NaoPausar; Json = [bool]$RelatorioJson; Elevado = [bool]$Elevado; ModoEfetivo = $Script:Estado.ModoEfetivo
    Raiz = $Script:RaizApp; Entrada = $Script:CaminhoEntrada }; $Script:Estado.ExitCodeFinal = 4 } }
$cod = ManutencaoWindows\Invoke-ManutencaoWindows -Modo Corporativo -Interface Tecnico -Tarefas 'Diagnostico', 'Hora' -DiasInatividade 180 -ConfigPath 'X:\cfg.json' -LogPath 'X:\logs' -Simular -Silencioso -NaoPausar -RelatorioJson -CaminhoEntrada $Entrada 6> $null
$cap = & $mod { $Script:Capturado }
'JSON|' + ([pscustomobject]@{ Codigo = $cod; Cap = $cap } | ConvertTo-Json -Compress -Depth 4)
'@
    $c = if ($r) { $r.Cap } else { $null }
    $r -and ($r.Codigo -eq 4) -and ($c.Modo -eq 'Corporativo') -and ($c.Interface -eq 'Tecnico') -and ($c.Tarefas -eq 'Diagnostico,Hora') -and ($c.Dias -eq 180) -and ($c.Cfg -eq 'X:\cfg.json') -and
    ($c.Log -eq 'X:\logs') -and $c.Simular -and $c.Silencioso -and $c.NaoPausar -and $c.Json -and (-not $c.Elevado) -and ($c.ModoEfetivo -eq 'Corporativo') -and
    ($c.Entrada -eq [IO.Path]::GetFullPath($ScriptPath)) -and ($c.Raiz -eq (Split-Path -Parent ([IO.Path]::GetFullPath($ScriptPath)))) }
Test-Caso -Id 'M4' -Tipo Regressao 'Exceção dentro de Invoke-Main: código 1 (erro geral), sem exceção propagada à entrada, "[ERRO FATAL]" no console' {
    if (-not $Script:Tem76) { return $false }
    $r = Invoke-FilhoModulo @'
$mod = Import-Module -Name $Manifesto -Force -PassThru
& $mod { Set-Item -Path 'function:script:Invoke-Main' -Value { throw 'falha simulada' } }
$propagou = $false; $cod = $null
. (Join-Path (Split-Path -Parent $Entrada) 'Tests\TelaObjetos.ps1')   # 7.7 — console como REGISTROS (objetos)
$reg = @(Get-RegistrosConsole -ManterSilencioso { try { $script:cod = ManutencaoWindows\Invoke-ManutencaoWindows -Modo Corporativo -Silencioso -NaoPausar -CaminhoEntrada $Entrada } catch { $script:propagou = $true } })
'JSON|' + ([pscustomobject]@{ Codigo = $script:cod; Propagou = $script:propagou; Registros = @($reg) } | ConvertTo-Json -Compress -Depth 4)
'@
    $r -and ($r.Codigo -eq 1) -and (-not $r.Propagou) -and (@(@($r.Registros) | Where-Object { "$($_.Texto)" -match '\[ERRO FATAL\] falha simulada' }).Count -ge 1) }   # 7.7 — o REGISTRO de console (a cor depende de NO_COLOR: não é verificada, como antes)
Test-Caso -Id 'M5' -Tipo Regressao 'Entrada sem o módulo (cópia só do .ps1): código 1 com "Módulo da ferramenta não carregado"; -DiagnosticoLauncher responde SEM carregar o módulo e devolve o código pedido' {
    if (-not $Script:Tem76) { return $false }
    $dir = Join-Path $Script:H.TmpBase ('semmodulo-' + [guid]::NewGuid().ToString('N').Substring(0, 6)); Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $ent = Join-Path $dir 'Manutencao-Windows.ps1'; Microsoft.PowerShell.Management\Copy-Item -LiteralPath $ScriptPath -Destination $ent
    $o1 = @(& $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File $ent -Modo Auditoria -Silencioso -NaoPausar 2>&1 | ForEach-Object { "$_" }); $c1 = $LASTEXITCODE
    $o2 = @(& $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File $ent -DiagnosticoLauncher -DiagnosticoCodigoSaida 7 -Modo Corporativo 2>&1 | ForEach-Object { "$_" }); $c2 = $LASTEXITCODE
    ($c1 -eq 1) -and (($o1 -join ' ') -match 'Módulo da ferramenta não carregado') -and ($c2 -eq 7) -and (@($o2 | Where-Object { $_ -eq 'PARAM|Modo|Corporativo' }).Count -eq 1) }
Test-Caso -Id 'M6' -Tipo Contrato 'Hash do CÓDIGO: o do produto (relatório JSON) = o das ferramentas (Tools\CodigoFonte.ps1); muda quando um arquivo do módulo muda' {
    if (-not $Script:Tem76) { return $false }
    $a = Get-HashCodigoExecucao; $b = Get-HashCodigo -Caminho $ScriptPath
    $dir = Join-Path $Script:H.TmpBase ('copiahash-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Microsoft.PowerShell.Management\Copy-Item -LiteralPath $ScriptPath -Destination $dir
    Microsoft.PowerShell.Management\Copy-Item -LiteralPath (Join-Path (Split-Path -Parent $ScriptPath) 'Modulo') -Destination $dir -Recurse
    $ent = Join-Path $dir 'Manutencao-Windows.ps1'; $c1 = Get-HashCodigo -Caminho $ent
    $alvo = Join-Path $dir (Get-RelArquivoDaFuncaoT 'Send-TelemetriaManutencao'); [IO.File]::AppendAllText($alvo, "`r`n# alteração de teste`r`n")   # 7.7 — vale para a fonte modular e para o pacote EMPACOTADO: o arquivo é localizado pela FUNÇÃO que define
    $c2 = Get-HashCodigo -Caminho $ent
    ($a -match '^[0-9A-F]{64}$') -and ($a -eq $b) -and ($c1 -eq $b) -and ($c2 -ne $c1) }
Test-Caso -Id 'M7' -Tipo Reproducao 'Assinatura: TODOS os arquivos de código são conferidos (entrada, manifesto, módulo e Privado); um só inválido reprova com ExigirAssinaturaValida' {
    if (-not $Script:Tem76) { return $false }
    $Script:Config = Get-DefaultConfig; $Script:Config.ExigirAssinaturaValida = $true; $Script:Log.Clear()
    $Script:ArqsVistos = New-Object System.Collections.ArrayList; $Script:Invalido = Split-Path (Get-ArquivoDaFuncao -Caminho $ScriptPath -Nome 'Get-ArquivosCodigoExecucao') -Leaf; $invalidoM7 = $Script:Invalido   # 7.7 — vale para a fonte modular e para o pacote EMPACOTADO: o arquivo é localizado pela FUNÇÃO que define
    Set-Mock 'Get-AuthenticodeSignature' { param([string]$LiteralPath) [void]$Script:ArqsVistos.Add([IO.Path]::GetFileName($LiteralPath))
        [pscustomobject]@{ Status = $(if ([IO.Path]::GetFileName($LiteralPath) -eq $Script:Invalido) { 'HashMismatch' } else { 'Valid' }); SignerCertificate = [pscustomobject]@{ Subject = 'CN=Teste' } } }
    $r1 = Test-AssinaturaScript; $vistos1 = $Script:ArqsVistos.Count
    $Script:Invalido = '<nenhum>'; $Script:ArqsVistos.Clear(); $r2 = Test-AssinaturaScript
    Reset-Mock 'Get-AuthenticodeSignature'
    $total = $Script:QtdCodigoEsperada
    ($r1 -eq $false) -and ($vistos1 -eq $total) -and ($r2 -eq $true) -and ((Get-LogJ) -match [regex]::Escape("$($invalidoM7)=HashMismatch")) }
Test-Caso -Id 'M8' -Tipo Regressao 'Elevação relança a ENTRADA Manutencao-Windows.ps1 (nunca um arquivo do módulo), com os mesmos parâmetros' {
    if (-not $Script:Tem76) { return $false }
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:ArgsElev = $null
    $Silencioso = $false; $Elevado = $false; $Modo = 'Interativo'
    Set-Mock 'Start-Process' { [CmdletBinding()] param($FilePath, $ArgumentList, $Verb, [switch]$PassThru, [switch]$Wait) $Script:ArgsElev = "$ArgumentList"; [pscustomobject]@{ ExitCode = 0 } }
    Use-Original 'Request-Elevacao'   # a elevação REAL é o objeto do teste; o UAC (Start-Process -Verb RunAs) é simulado
    try { $ok = Request-Elevacao } finally { $Silencioso = $true; Reset-Mock 'Start-Process'; Reset-Mock 'Request-Elevacao' }
    $ent = [IO.Path]::GetFullPath($Script:CaminhoEntrada)
    $ok -and ($Script:ArgsElev -match '-File') -and ($Script:ArgsElev -match [regex]::Escape($ent)) -and ($Script:ArgsElev -notmatch 'Privado') -and ($Script:ArgsElev -match '-Elevado') -and
    ($ent -eq [IO.Path]::GetFullPath($ScriptPath)) }
Test-Caso -Id 'M9' -Tipo Contrato 'Arquivos do módulo só DEFINEM (nenhuma instrução executável ao carregar); nenhuma função definida em dois arquivos' {
    if (-not $Script:Tem76) { return $false }
    $nomes = @(); $ok = $true
    foreach ($a in $Script:Modulo.Arquivos) {
        $tk = $null; $er = $null; $ast = [System.Management.Automation.Language.Parser]::ParseFile($a, [ref]$tk, [ref]$er)
        try { $null = Test-DefinicoesSemEfeito -Ast $ast -Rotulo (Split-Path $a -Leaf) -PermitirExportacaoFinal:([bool]$Script:Modulo.Empacotado) } catch { $ok = $false; Write-Host "      $($_.Exception.Message)" -ForegroundColor Yellow }   # 7.7 — empacotado: exportação protegida no fim
        $nomes += @($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] } | ForEach-Object { $_.Name })
    }
    $dup = @($nomes | Group-Object | Where-Object Count -gt 1 | ForEach-Object Name)
    if ($dup.Count) { Write-Host ('      duplicadas: {0}' -f ($dup -join ', ')) -ForegroundColor Yellow }
    $ok -and ($dup.Count -eq 0) -and ($nomes.Count -ge 300) }
# Alterações DECLARADAS em relação à 7.5.0 (texto de função diferente). Cada item: motivo.
$Script:AlteracoesDeclaradas = [ordered]@{
    'Request-Elevacao'      = '7.6 fase A: relança a ENTRADA ($Script:CaminhoEntrada), pois dentro do módulo $PSCommandPath é o arquivo da função'
    'Test-AssinaturaScript' = '7.6 fase A: confere TODOS os arquivos de código (entrada, manifesto, módulo, Privado)'
    'Write-JsonReport'      = '7.6 fase A: ScriptHash = hash do CÓDIGO (entrada + módulo); fase B: campo PreVoo'
    'Invoke-Main'           = '7.6 fase B: pré-voo por tarefa (Corporativo) antes de qualquer alteração; encerra sem relatório próprio quando uma opção [ADM] do menu relançou a ferramenta elevada'
    'Start-CorporateRun'    = '7.6 fase B: expansão das tarefas (padrão e Tudo) pela fonte única Get-TarefasEfetivas, a mesma do pré-voo — mesmo resultado'
    'Get-ExitCodeFinal'     = '7.6 fase B: código do pré-voo (2 ou 10), depois de tarefa inválida (7)'
    'Show-MenuTecnico'      = '7.6 fase B: opção [ADM] sem elevação oferece o UAC; recusou/falhou => opção cancelada, sem execução parcial'
    'Read-LastLogonDC'      = '7.6 fase B: o bloco LDAP (idêntico) vem de Get-BlocoLastLogonDC, compartilhado com a leitura em lote'
    'Get-EvidenciaAtividadeAD' = '7.6 fase B: no PowerShell 7 com coleta paralela ativa, os DCs dentro do limite são lidos ao mesmo tempo (Read-LastLogonDCLote); senão o laço de sempre'
    'Import-AppConfig'      = '7.6 fase D: tipos url (coletor de telemetria: https, http só loopback, sem credenciais) e identificador (nome da variável do token)'
}
Test-Caso -Id 'M10' -Tipo Contrato 'PARIDADE com a 7.5.0: toda função da 7.5.0 existe e tem o MESMO texto, salvo as alterações declaradas (e justificadas) nesta suíte' {
    if (-not $Script:Tem76) { return $false }
    $imp = [IO.File]::ReadAllText((Join-Path $raizTestes 'impressao-funcoes-v7.5.0.json')) | ConvertFrom-Json
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $atual = @{}; foreach ($f in $ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { $atual[$f.Name] = $f.Extent.Text }
    $sha = [Security.Cryptography.SHA256]::Create(); $faltam = @(); $mudaram = @()
    foreach ($p in $imp.Funcoes.PSObject.Properties) {
        if (-not $atual.ContainsKey($p.Name)) { $faltam += $p.Name; continue }
        $h = (($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($atual[$p.Name] -replace "`r`n", "`n"))) | ForEach-Object { $_.ToString('X2') }) -join '')
        if ($h -ne $p.Value) { $mudaram += $p.Name }
    }
    $sha.Dispose()
    $posteriores = Get-AlteracoesPosteriores -Versao '7.6.0'   # 7.8 — as da 7.7 e da 7.8 (justificadas lá); a lista própria continua exata
    $naoDeclaradas = @($mudaram | Where-Object { -not $Script:AlteracoesDeclaradas.Contains($_) -and -not $posteriores.Contains($_) })
    $declaradasSemMudanca = @($Script:AlteracoesDeclaradas.Keys | Where-Object { $mudaram -notcontains $_ })
    if ($faltam.Count -or $naoDeclaradas.Count -or $declaradasSemMudanca.Count) { Write-Host ("      faltam: {0} | mudaram sem declaração: {1} | declaradas sem mudança: {2}" -f ($faltam -join ','), ($naoDeclaradas -join ','), ($declaradasSemMudanca -join ',')) -ForegroundColor Yellow }
    ($faltam.Count -eq 0) -and ($naoDeclaradas.Count -eq 0) -and ($declaradasSemMudanca.Count -eq 0) -and (@($imp.Funcoes.PSObject.Properties).Count -ge 300) }
}
Test-Caso -Id 'M11' -Tipo Regressao 'Hash registrado do LAUNCHER = SHA-256 do próprio .bat (o módulo ao lado da entrada NÃO entra); o do código continua sendo entrada + módulo' {
    # achado desta rodada: o harness registrava para o .bat o hash agregado .bat + módulo, e o contrato/gate recusava o relatório
    $bat = Join-Path (Split-Path -Parent ([IO.Path]::GetFullPath($ScriptPath))) 'Manutencao-Windows.bat'
    if (-not [IO.File]::Exists($bat)) { return $false }
    $hBat = (Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath $bat -Algorithm SHA256).Hash
    $hEnt = (Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath $ScriptPath -Algorithm SHA256).Hash
    $cod = Get-HashCodigo -Caminho $ScriptPath
    ((Get-HashCodigo -Caminho $bat) -eq $hBat) -and ($null -eq (Get-ModuloCodigo -Caminho $bat)) -and (@(Get-ArquivosCodigo -Caminho $bat).Count -eq 1) -and
    ($null -ne $Script:Modulo) -and ($cod -ne $hEnt) }

# =============================================================================
# Cenário de Invoke-Main com espiões (nada real: inicialização, preparação, execução e relatório simulados)
function Set-CenarioMain { param([string]$Modo = 'Corporativo', [bool]$Admin = $false, [bool]$Dominio = $false, [string[]]$Tarefas = @())
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear()
    $Script:Config = Get-DefaultConfig
    $Script:ModoCenario = $Modo
    $Script:Estado.RunId = 'TESTE0000760'; $Script:Estado.ModoEfetivo = $Modo; $Script:Estado.TarefasInvalidas = $false; $Script:Estado.PreVoo = $null; $Script:Estado.PreVooCodigo = $null
    $Script:Estado.EncerradoPorElevacao = $false; $Script:Estado.ExitCodeElevado = $null; $Script:Estado.Cancelado = $false; $Script:Estado.JsonObrigatorioFalhou = $false; $Script:Estado.Simulacao = $false
    $dirLog = Join-Path $Script:H.TmpBase ('logs-' + [guid]::NewGuid().ToString('N').Substring(0, 6)); Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dirLog -Force | Out-Null
    $Script:Estado.LogFile = Join-Path $dirLog 'Manutencao_teste.log'
    $Script:Ambiente = [pscustomobject]@{ Computador = 'PC-TESTE'; Administrador = $Admin; PartOfDomain = $Dominio; IngressoVerificado = $true; DominioDNS = $(if ($Dominio) { 'empresa.exemplo' } else { $null })
                                          UsuarioSID = 'S-1-5-21-1-1-1-1001'; Sessoes = @(); SessoesCompleto = $true; Suportado = $true }
    Set-Mock 'Initialize-Application' { $Script:Estado.ModoEfetivo = $Script:ModoCenario; return 0 }
    Set-Mock 'Invoke-PreparacaoInicial' { Add-Chamada 'MUT:Preparacao' }
    Set-Mock 'Start-CorporateRun' { Add-Chamada 'Execucao:Corporativa' }
    Set-Mock 'Write-FinalReport' { Add-Chamada 'Relatorio'; $Script:Estado.StatusFinal = Get-StatusFinal; $Script:Estado.ExitCodeFinal = Get-ExitCodeFinal -Status $Script:Estado.StatusFinal }
    Set-Mock 'Test-ConectividadeAD' { param($DominioDns, $TimeoutSeg) Add-Chamada "AD:Conectividade:$DominioDns"; [pscustomobject]@{ Ok = $Script:ADResponde; Motivo = $(if ($Script:ADResponde) { 'dc1 respondeu' } else { 'nenhum controlador respondeu (simulado)' }); Servidor = $null; DuracaoMs = 5 } }
    Set-Mock 'Test-SecureBoot' { Add-Chamada 'SecureBoot'; [pscustomobject]@{ ConsultaRealizada = $true; Suportado = $true; Ativo = ($Script:SBEstado -eq 'Ativo'); Resultado = $Script:SBEstado } }
    Set-Mock 'Show-RequisitosAdministrador' { }
    $Script:ADResponde = $true; $Script:SBEstado = 'Ativo'
    Set-Variable -Name Tarefas -Scope Script -Value $Tarefas
}
# 7.7 — o que Invoke-Main escreve no console vem como REGISTROS (objetos: texto, cor), não como texto remontado
function Invoke-MainT { return @(Get-RegistrosConsole -ManterSilencioso { Invoke-Main }) }
function Get-JsonPreVoo { $d = Split-Path -Parent $Script:Estado.LogFile; $a = Join-Path $d ("PreVoo_{0}.json" -f $Script:Estado.RunId)
    if (Microsoft.PowerShell.Management\Test-Path -LiteralPath $a) { return ([IO.File]::ReadAllText($a) | ConvertFrom-Json) }; return $null }

if (Test-Grupo 'P') {
Write-Host ''; Write-Host '=== P — PRÉ-VOO POR TAREFA ===' -ForegroundColor Cyan
$Script:Tem76B = $Script:Tem76 -and (Test-FuncaoExiste 'Invoke-PreVoo')
Test-Caso -Id 'P1' -Tipo Reproducao 'Tarefas efetivas (fonte única do pré-voo e da execução): sem tarefa => Diagnostico+AuditoriaUsuarios; Tudo SUBSTITUI a lista pelo escopo 7.2.x' {
    if (-not $Script:Tem76B) { return $false }
    ((@(Get-TarefasEfetivas -Lista @()) -join ',') -eq 'Diagnostico,AuditoriaUsuarios') -and
    ((@(Get-TarefasEfetivas -Lista @('Tudo', 'Servicing')) -join ',') -eq 'Diagnostico,Hora,WindowsTemp,Prefetch,UserTemp,Navegadores,AuditoriaUsuarios') -and
    ((@(Get-TarefasEfetivas -Lista @('Sfc', 'Diagnostico')) -join ',') -eq 'Sfc,Diagnostico') }
Test-Caso -Id 'P2' -Tipo Reproducao 'Plano do pré-voo: leitura/limpeza do próprio perfil não exigem nada; admin nas mutantes; AD9Meses exige admin+AD; UEFI exige admin+Secure Boot (legadas incluídas)' {
    if (-not $Script:Tem76B) { return $false }
    $txt = { param($l) (@(Get-PlanoPreVoo -Tarefas $l) | ForEach-Object { '{0}[{1}]' -f $_.Requisito, (@($_.ExigidoPor) -join ',') }) -join ' ' }
    ((& $txt @('Diagnostico', 'AuditoriaUsuarios', 'UserTemp', 'Navegadores', 'AvaliarPerfisInativos', 'AvaliarInativosAD')) -eq '') -and
    ((& $txt @('Hora', 'Diagnostico')) -eq 'Admin[Hora]') -and
    ((& $txt @('RemoverPerfisAD9Meses', 'RemoverPerfisInativosAD')) -eq 'Admin[RemoverPerfisAD9Meses,RemoverPerfisInativosAD] AD[RemoverPerfisAD9Meses,RemoverPerfisInativosAD]') -and
    ((& $txt @('AtualizarCertificadosUEFI', 'ExcluirInativos365')) -eq 'Admin[AtualizarCertificadosUEFI,ExcluirInativos365] SecureBoot[AtualizarCertificadosUEFI]') }
Test-Caso -Id 'P3' -Tipo Reproducao 'Resultado (puro): falta de admin prevalece (2) mesmo com AD falhando; só AD/Secure Boot => 10; requisito sem verificação conta como falha; tudo OK => aprovado (0)' {
    if (-not $Script:Tem76B) { return $false }
    $pl = @([pscustomobject]@{ Requisito = 'Admin'; ExigidoPor = @('Hora') }, [pscustomobject]@{ Requisito = 'AD'; ExigidoPor = @('RemoverPerfisAD9Meses') })
    $ok = [pscustomobject]@{ Ok = $true; Motivo = 'ok'; DuracaoMs = 1 }; $ko = [pscustomobject]@{ Ok = $false; Motivo = 'x'; DuracaoMs = 1 }
    $a = Get-ResultadoPreVoo -Plano $pl -Verificacoes @{ Admin = $ko; AD = $ko }; $b = Get-ResultadoPreVoo -Plano $pl -Verificacoes @{ Admin = $ok; AD = $ko }
    $c = Get-ResultadoPreVoo -Plano $pl -Verificacoes @{ Admin = $ok }; $d = Get-ResultadoPreVoo -Plano $pl -Verificacoes @{ Admin = $ok; AD = $ok }
    ($a.CodigoSaida -eq 2) -and (-not $a.Aprovado) -and ($b.CodigoSaida -eq 10) -and ($c.CodigoSaida -eq 10) -and (@($c.Requisitos | Where-Object { $_.Requisito -eq 'AD' })[0].Motivo -eq 'não verificado') -and
    $d.Aprovado -and ($d.CodigoSaida -eq 0) -and ($b.Motivo -match 'AD \(RemoverPerfisAD9Meses\): x') }
Test-Caso -Id 'P4' -Tipo Reproducao 'Corporativo -Tarefas Tudo SEM admin: aborta com 2 ANTES de qualquer alteração (sem preparação/relógio nem execução), JSON gravado e linha PREVOO| no console' {
    if (-not $Script:Tem76B) { return $false }
    Set-CenarioMain -Admin $false -Tarefas @('Tudo')
    $o = Invoke-MainT; $j = Get-JsonPreVoo
    $linha = @(Find-RegistroConsole -Registros $o -Padrao '^PREVOO\|') | Select-Object -First 1   # 7.7 — o REGISTRO da linha para o RMM
    $jl = if ($linha) { $linha.Texto.Substring(7) | ConvertFrom-Json } else { $null }
    ($Script:Estado.ExitCodeFinal -eq 2) -and ((Get-Chamadas 'MUT:*') -eq 0) -and ((Get-Chamadas 'Execucao:*') -eq 0) -and ((Get-Chamadas 'Relatorio') -eq 1) -and
    $j -and ($j.Resultado -eq 'Abortado') -and ($j.CodigoSaida -eq 2) -and ((@($j.TarefasEfetivas) -join ',') -match 'Hora,WindowsTemp,Prefetch') -and
    (@($j.Requisitos | Where-Object { $_.Requisito -eq 'Admin' -and $_.Resultado -eq 'Falhou' }).Count -eq 1) -and $jl -and ($jl.CodigoSaida -eq 2) -and ($jl.RunId -eq 'TESTE0000760') -and
    ("$($Script:Modulos['Pré-voo'])" -eq 'FALHOU') }
Test-Caso -Id 'P5' -Tipo Reproducao 'RemoverPerfisAD9Meses com admin: DC não responde => 10 sem executar nada; máquina fora de domínio => 10 SEM tentar a rede; DC responde => aprovado e executa' {
    if (-not $Script:Tem76B) { return $false }
    Set-CenarioMain -Admin $true -Dominio $true -Tarefas @('RemoverPerfisAD9Meses'); $Script:ADResponde = $false
    $null = Invoke-MainT; $a = ($Script:Estado.ExitCodeFinal -eq 10) -and ((Get-Chamadas 'AD:Conectividade:empresa.exemplo') -eq 1) -and ((Get-Chamadas 'Execucao:*') -eq 0) -and ((Get-Chamadas 'MUT:*') -eq 0)
    Set-CenarioMain -Admin $true -Dominio $false -Tarefas @('RemoverPerfisAD9Meses')
    Use-Original 'Test-ConectividadeAD'; Set-Mock 'Initialize-AdaptadorLDAP' { Add-Chamada 'LDAP'; [pscustomobject]@{ Disponivel = $true; Erro = $null } }
    $null = Invoke-MainT; $b = ($Script:Estado.ExitCodeFinal -eq 10) -and ((Get-Chamadas 'LDAP') -eq 0) -and ((Get-Chamadas 'Execucao:*') -eq 0) -and ((Get-LogJ) -match 'não está num domínio AD')
    Set-CenarioMain -Admin $true -Dominio $true -Tarefas @('RemoverPerfisAD9Meses'); $Script:ADResponde = $true
    $null = Invoke-MainT; $c = ($Script:Estado.ExitCodeFinal -eq 0) -and ((Get-Chamadas 'Execucao:Corporativa') -eq 1) -and ($Script:Estado.PreVoo.Resultado -eq 'Aprovado')
    $a -and $b -and $c }
Test-Caso -Id 'P6' -Tipo Reproducao 'AtualizarCertificadosUEFI com admin: Secure Boot desativado => 10 (nada executado); ativo => aprovado' {
    if (-not $Script:Tem76B) { return $false }
    Set-CenarioMain -Admin $true -Tarefas @('AtualizarCertificadosUEFI'); $Script:SBEstado = 'Desativado'
    $null = Invoke-MainT; $a = ($Script:Estado.ExitCodeFinal -eq 10) -and ((Get-Chamadas 'Execucao:*') -eq 0) -and ($Script:Estado.PreVoo.Motivo -match 'Secure Boot: Desativado')
    Set-CenarioMain -Admin $true -Tarefas @('AtualizarCertificadosUEFI'); $Script:SBEstado = 'Ativo'
    $null = Invoke-MainT; $b = ($Script:Estado.ExitCodeFinal -eq 0) -and ((Get-Chamadas 'Execucao:Corporativa') -eq 1) -and ((Get-Chamadas 'SecureBoot') -eq 1)
    $a -and $b }
Test-Caso -Id 'P7' -Tipo Positivo 'Tarefas de leitura (padrão, Diagnostico, AvaliarPerfisInativos) SEM admin e SEM domínio: aprovado, nenhuma verificação de rede, execução segue' {
    if (-not $Script:Tem76B) { return $false }
    Set-CenarioMain -Admin $false -Tarefas @('Diagnostico', 'AvaliarPerfisInativos', 'AvaliarInativosAD')
    $null = Invoke-MainT; $a = ($Script:Estado.PreVoo.Resultado -eq 'Aprovado') -and ((Get-Chamadas 'AD:*') -eq 0) -and ((Get-Chamadas 'SecureBoot') -eq 0) -and ((Get-Chamadas 'Execucao:Corporativa') -eq 1)
    Set-CenarioMain -Admin $false -Tarefas @()
    $null = Invoke-MainT; $b = ($Script:Estado.PreVoo.Resultado -eq 'Aprovado') -and ((Get-Chamadas 'Execucao:Corporativa') -eq 1) -and ($Script:Estado.PreVoo.Informativo.TPM -match 'não consultado')
    $a -and $b }
Test-Caso -Id 'P8' -Tipo Contrato 'Códigos de saída: 10 = RequisitoIndisponivel (novo); 0–9 inalterados' {
    if (-not $Script:Tem76B) { return $false }
    $e = $Script:ExitCode
    ($e.RequisitoIndisponivel -eq 10) -and ($e.Sucesso -eq 0) -and ($e.ErroGeral -eq 1) -and ($e.PrivilegioInsuf -eq 2) -and ($e.OperacaoCancelada -eq 3) -and ($e.ErroParcial -eq 4) -and
    ($e.FalhaLimpeza -eq 5) -and ($e.FalhaExclusaoUsuario -eq 6) -and ($e.ConfiguracaoInvalida -eq 7) -and ($e.AmbienteNaoSuportado -eq 8) -and ($e.AssinaturaInvalida -eq 9) -and ($e.Count -eq 11) }
Test-Caso -Id 'P9' -Tipo Regressao 'Launcher (.bat real via cmd.exe, modo diagnóstico): o código 10 chega intacto ao chamador' {
    if (-not $Script:Tem76B) { return $false }
    $bat = Join-Path (Split-Path -Parent $ScriptPath) 'Manutencao-Windows.bat'
    # linha EXATA para o cmd.exe (sem re-quoting do PowerShell), como em Tests\Test-Launcher.ps1
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'; $psi.Arguments = '/d /s /c ""' + $bat + '" /nopausa -DiagnosticoLauncher -DiagnosticoCodigoSaida 10"'
    $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.CreateNoWindow = $true
    $pr = [System.Diagnostics.Process]::Start($psi); $saidaBat = $pr.StandardOutput.ReadToEnd(); $null = $pr.StandardError.ReadToEnd(); $pr.WaitForExit()
    $o = @($saidaBat -split "`r?`n"); $c = $pr.ExitCode
    ($c -eq 10) -and (@($o | Where-Object { $_ -match '^PARAM\|DiagnosticoCodigoSaida\|10$' }).Count -eq 1) }
Test-Caso -Id 'P10' -Tipo Contrato 'Parser: Test-ConectividadeAD só LÊ o rootDSE (escopo Base, DN vazio), dentro de Invoke-ComTempoLimite; nenhuma escrita LDAP' {
    if (-not $Script:Tem76B) { return $false }
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Test-ConectividadeAD' }, $true)
    $b = Get-CodigoSemComentarios $f.Extent.Text
    ($b -match "SearchRequest\(''") -and ($b -match 'SearchScope\]::Base') -and ($b -match 'Invoke-ComTempoLimite') -and ($b -notmatch 'ModifyRequest|AddRequest|DeleteRequest|ModifyDNRequest') }
Test-Caso -Id 'P11' -Tipo Regressao 'Test-ConectividadeAD (real, rede simulada): prazo curto repassado ao runspace; tempo esgotado => Ok=false com motivo; resposta => Ok=true com o DC' {
    if (-not $Script:Tem76B) { return $false }
    Set-CenarioMain; Use-Original 'Test-ConectividadeAD'
    Set-Mock 'Initialize-AdaptadorLDAP' { [pscustomobject]@{ Disponivel = $true; Erro = $null } }
    $Script:PrazoVisto = $null; $Script:RespostaLdap = $null
    Set-Mock 'Invoke-ComTempoLimite' { param($Bloco, $Argumentos, $TimeoutSeg) $Script:PrazoVisto = $TimeoutSeg; if ($Script:RespostaLdap) { [pscustomobject]@{ Concluido = $true; Resultado = @($Script:RespostaLdap); Erro = $null } } else { [pscustomobject]@{ Concluido = $false; Resultado = @(); Erro = 'tempo limite de 4 s esgotado' } } }
    $a = Test-ConectividadeAD -DominioDns 'empresa.exemplo' -TimeoutSeg 3
    $Script:RespostaLdap = [pscustomobject]@{ Ok = $true; Servidor = 'dc1.empresa.exemplo' }
    $b = Test-ConectividadeAD -DominioDns 'empresa.exemplo' -TimeoutSeg 3
    (-not $a.Ok) -and ($a.Motivo -match 'nenhum controlador de empresa\.exemplo respondeu') -and ($Script:PrazoVisto -le 4) -and $b.Ok -and ($b.Servidor -eq 'dc1.empresa.exemplo') }
}

# =============================================================================
if (Test-Grupo 'E') {
Write-Host ''; Write-Host '=== E — ELEVAÇÃO POR OPÇÃO [ADM] ===' -ForegroundColor Cyan
$Script:Tem76B = $Script:Tem76 -and (Test-FuncaoExiste 'Confirm-ElevacaoOpcao')
function Set-CenarioMenu { param([bool]$Admin = $false, [string[]]$Respostas)
    Set-CenarioMain -Modo 'Interativo' -Admin $Admin
    $Script:FilaE = New-Object System.Collections.Queue; foreach ($x in $Respostas) { $Script:FilaE.Enqueue($x) }
    Set-Mock 'Read-Host' { param($Prompt) Add-Chamada 'Read-Host'; if ($Script:FilaE.Count) { $Script:FilaE.Dequeue() } else { '0' } }
    $Script:MsgsTela = New-Object System.Collections.ArrayList
    Set-Mock 'Show-TelaPrincipal' { param($Mensagem) if ($Mensagem) { [void]$Script:MsgsTela.Add($Mensagem) } }
    Set-Mock 'Wait-Enter' { }
    foreach ($n in 'Sync-SystemTime', 'Start-ServicingSistema', 'Start-Cleanup', 'Request-ReparoOfflineVolume') { Set-Mock $n ([scriptblock]::Create("[CmdletBinding()] param([string]`$Origem, [switch]`$ForcarNovaTentativa, [switch]`$Rapida) Add-Chamada 'Opcao:$n'")) }
    Set-Mock 'Request-Elevacao' { Add-Chamada 'UAC'; $Script:Estado.ExitCodeElevado = $Script:CodigoElevada; return $Script:UacOk }
    $Script:UacOk = $true; $Script:CodigoElevada = 4
}
function Invoke-MenuT { $s = $Script:Silencioso; $np = $Script:NaoPausar
    try { Set-Variable -Name Silencioso -Scope Script -Value $false; Set-Variable -Name NaoPausar -Scope Script -Value $false; Set-Variable -Name Elevado -Scope Script -Value $false
          & { Show-MenuTecnico } *> $null } finally { Set-Variable -Name Silencioso -Scope Script -Value $s; Set-Variable -Name NaoPausar -Scope Script -Value $np } }
Test-Caso -Id 'E1' -Tipo Contrato 'Opções [ADM] pelo MODELO do menu: 5, 8, 11, 12, 13, 14 exigem administrador; as demais não' {
    if (-not $Script:Tem76B) { return $false }
    Set-CenarioMain -Modo 'Interativo'
    $m = Get-ModeloMenuAtual
    $adm = @('0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11', '12', '13', '14' | Where-Object { Test-OpcaoExigeAdmin -Opcao $_ -Modelo $m })
    ((@($adm) -join ',') -eq '5,8,11,12,13,14') -and (-not (Test-OpcaoExigeAdmin -Opcao '99' -Modelo $m)) -and (-not (Test-OpcaoExigeAdmin -Opcao '8' -Modelo $null)) }
Test-Caso -Id 'E2' -Tipo Reproducao 'Sem elevação, opção 8 e o operador RECUSA o UAC: nada da opção roda, a elevação não é tentada e a tela explica o cancelamento' {
    if (-not $Script:Tem76B) { return $false }
    Set-CenarioMenu -Respostas @('8', 'N', '0'); Invoke-MenuT
    ((Get-Chamadas 'Opcao:*') -eq 0) -and ((Get-Chamadas 'UAC') -eq 0) -and (@($Script:MsgsTela | Where-Object { $_ -match 'Opção 8 cancelada: exige administrador \(elevação recusada\)' }).Count -eq 1) }
Test-Caso -Id 'E3' -Tipo Reproducao 'Sem elevação, opção 11 e o operador ACEITA: UAC chamado; a instância limitada encerra com o código da ELEVADA, sem rodar a opção nem gerar relatório próprio' {
    if (-not $Script:Tem76B) { return $false }
    Set-CenarioMenu -Respostas @('N', '11', 'S')
    $s = $Script:Silencioso; $np = $Script:NaoPausar
    try { Set-Variable -Name Silencioso -Scope Script -Value $false; Set-Variable -Name NaoPausar -Scope Script -Value $false; Set-Variable -Name Elevado -Scope Script -Value $false
          Set-Variable -Name Interface -Scope Script -Value 'Tecnico'; $null = Invoke-MainT } finally { Set-Variable -Name Silencioso -Scope Script -Value $s; Set-Variable -Name NaoPausar -Scope Script -Value $np }
    ((Get-Chamadas 'UAC') -eq 1) -and ((Get-Chamadas 'Opcao:*') -eq 0) -and ($Script:Estado.ExitCodeFinal -eq 4) -and $Script:Estado.EncerradoPorElevacao -and ((Get-Chamadas 'Relatorio') -eq 0) }
Test-Caso -Id 'E4' -Tipo Reproducao 'Sem elevação, opção 12 aceita mas o UAC FALHA: opção cancelada (nada parcial) e o menu continua' {
    if (-not $Script:Tem76B) { return $false }
    Set-CenarioMenu -Respostas @('12', 'S', '0'); $Script:UacOk = $false
    # 7.3.1 (Q6) — a 12 BLOQUEADA pela configuração não oferece mais UAC (elevar não a liberaria): o cenário deste caso
    # (opção [ADM] aceita, UAC falha) agora usa a 12 PERMITIDA; a 12 bloqueada sem UAC é provada na suíte 731 (Q6)
    $Script:Config.PermitirAtualizacaoCertificadosUEFI = $true
    Set-Mock 'Invoke-AtualizacaoCertificadosUEFI' { [CmdletBinding()] param([string]$Origem) Add-Chamada 'Opcao:UEFI' }
    Invoke-MenuT
    ((Get-Chamadas 'UAC') -eq 1) -and ((Get-Chamadas 'Opcao:*') -eq 0) -and (-not $Script:Estado.EncerradoPorElevacao) -and (@($Script:MsgsTela | Where-Object { $_ -match 'Opção 12 cancelada: exige administrador \(a elevação não foi concluída\)' }).Count -eq 1) }
Test-Caso -Id 'E5' -Tipo Regressao 'Sem elevação, opção SEM [ADM] (1): roda como antes, sem perguntar pelo UAC' {
    if (-not $Script:Tem76B) { return $false }
    Set-CenarioMenu -Respostas @('1', '0'); Invoke-MenuT
    ((Get-Chamadas 'Opcao:Start-Cleanup') -eq 1) -and ((Get-Chamadas 'UAC') -eq 0) -and ((Get-Chamadas 'Read-Host') -eq 2) }
Test-Caso -Id 'E6' -Tipo Regressao 'Sessão JÁ elevada: opção 8 roda direto, sem perguntar' {
    if (-not $Script:Tem76B) { return $false }
    Set-CenarioMenu -Admin $true -Respostas @('8', '0'); Invoke-MenuT
    ((Get-Chamadas 'Opcao:Sync-SystemTime') -eq 1) -and ((Get-Chamadas 'UAC') -eq 0) -and ((Get-Chamadas 'Read-Host') -eq 2) }
Test-Caso -Id 'E7' -Tipo Regressao 'Sem operador (NaoPausar/Silencioso) ou instância já elevada sem admin: Confirm-ElevacaoOpcao recusa sem perguntar' {
    if (-not $Script:Tem76B) { return $false }
    Set-CenarioMenu -Respostas @('S')
    $a = Confirm-ElevacaoOpcao -Opcao '8'                       # NaoPausar/Silencioso da suíte = $true
    $s = $Script:Silencioso; $np = $Script:NaoPausar
    try { Set-Variable -Name Silencioso -Scope Script -Value $false; Set-Variable -Name NaoPausar -Scope Script -Value $false; Set-Variable -Name Elevado -Scope Script -Value $true
          $b = Confirm-ElevacaoOpcao -Opcao '8' } finally { Set-Variable -Name Silencioso -Scope Script -Value $s; Set-Variable -Name NaoPausar -Scope Script -Value $np; Set-Variable -Name Elevado -Scope Script -Value $false }
    ($a -eq 'Recusou') -and ($b -eq 'Recusou') -and ((Get-Chamadas 'Read-Host') -eq 0) -and ((Get-Chamadas 'UAC') -eq 0) }
}

# =============================================================================
if (Test-Grupo 'L') {
Write-Host ''; Write-Host '=== L — COLETA PARALELA ===' -ForegroundColor Cyan
$Script:Tem76L = $Script:Tem76 -and (Test-FuncaoExiste 'Invoke-BlocoParalelo')
$Script:EhPs7 = ($PSVersionTable.PSVersion.Major -ge 7)
function Invoke-LoteT { param([scriptblock]$Bloco, [object[]]$Itens, [object[]]$Extras = @(), [int]$Prazo = 20, [bool]$Paralelo)
    $Script:Config = Get-DefaultConfig; $Script:ColetaParalela = $Paralelo
    try { return @(Invoke-BlocoParalelo -Bloco $Bloco -Itens $Itens -ArgumentosExtras $Extras -TimeoutSeg $Prazo -Limite 8) } finally { $Script:ColetaParalela = $false } }
Test-Caso -Id 'L1' -Tipo Reproducao 'Equivalência: o mesmo bloco em paralelo e em sequência dá os MESMOS resultados, na ORDEM dos itens (12 itens com durações diferentes)' {
    if (-not $Script:Tem76L) { return $false }
    Use-Original 'Invoke-ComTempoLimite'
    $bl = { param($x, $mult) [Threading.Thread]::Sleep(30 * (($x * 7) % 4)); [pscustomobject]@{ X = $x; Y = $x * $mult } }
    $seq = Invoke-LoteT -Bloco $bl -Itens (1..12) -Extras @(3) -Paralelo $false
    $par = Invoke-LoteT -Bloco $bl -Itens (1..12) -Extras @(3) -Paralelo $true
    $t = { param($r) (@($r | ForEach-Object { '{0}:{1}:{2}' -f $_.Item, @($_.Saida)[0].Y, [bool]$_.Erro }) -join ',') }
    Reset-Mock 'Invoke-ComTempoLimite'
    ((& $t $seq) -eq (& $t $par)) -and ((& $t $seq) -eq ((1..12 | ForEach-Object { '{0}:{1}:False' -f $_, ($_ * 3) }) -join ',')) }
Test-Caso -Id 'L2' -Tipo Reproducao 'PowerShell 7: 6 leituras de 700 ms em paralelo levam bem menos que em sequência; Windows PowerShell 5.1: a coleta paralela NUNCA é ativada (sequencial, como na 7.5)' {
    if (-not $Script:Tem76L) { return $false }
    $Script:Config = Get-DefaultConfig; $Script:ColetaParalela = $true; $ativa = Test-ColetaParalelaAtiva; $Script:ColetaParalela = $false
    if (-not $Script:EhPs7) { return (-not $ativa) }
    Use-Original 'Invoke-ComTempoLimite'
    $bl = { param($x) [Threading.Thread]::Sleep(700); $x }
    $s1 = [Diagnostics.Stopwatch]::StartNew(); $seq = Invoke-LoteT -Bloco $bl -Itens (1..6) -Paralelo $false; $s1.Stop()
    $s2 = [Diagnostics.Stopwatch]::StartNew(); $par = Invoke-LoteT -Bloco $bl -Itens (1..6) -Paralelo $true; $s2.Stop()
    Reset-Mock 'Invoke-ComTempoLimite'
    Write-Host ('      sequencial {0} ms | paralelo {1} ms' -f $s1.ElapsedMilliseconds, $s2.ElapsedMilliseconds) -ForegroundColor DarkGray
    $ativa -and ($s1.ElapsedMilliseconds -ge 4000) -and ($s2.ElapsedMilliseconds -lt ($s1.ElapsedMilliseconds * 0.55)) -and (@($par | Where-Object { $_.Erro }).Count -eq 0) }
Test-Caso -Id 'L3' -Tipo Regressao 'Erro isolado por item: a falha do item 3 não afeta os outros; ordem mantida (paralelo e sequencial)' {
    if (-not $Script:Tem76L) { return $false }
    Use-Original 'Invoke-ComTempoLimite'
    $bl = { param($x) if ($x -eq 3) { throw 'falha simulada no item 3' }; $x * 10 }
    $ok = $true
    foreach ($p in $false, $true) {
        $r = Invoke-LoteT -Bloco $bl -Itens (1..5) -Paralelo $p
        $ok = $ok -and ((@($r | ForEach-Object { $_.Item }) -join ',') -eq '1,2,3,4,5') -and ($r[2].Erro -match 'falha simulada no item 3') -and (@($r | Where-Object { $_.Erro }).Count -eq 1) -and (@($r[4].Saida)[0] -eq 50)
    }
    Reset-Mock 'Invoke-ComTempoLimite'; $ok }
Test-Caso -Id 'L4' -Tipo Regressao 'Prazo: item que passa do prazo vira "tempo limite"; os que terminaram ficam (paralelo e sequencial)' {
    if (-not $Script:Tem76L) { return $false }
    Use-Original 'Invoke-ComTempoLimite'
    $bl = { param($x) if ($x -eq 2) { [Threading.Thread]::Sleep(6000) }; $x }
    $ok = $true
    foreach ($p in $false, $true) {
        $r = Invoke-LoteT -Bloco $bl -Itens (1..3) -Prazo 2 -Paralelo $p
        $ok = $ok -and ($r[1].Erro -match 'tempo limite') -and (-not $r[0].Erro) -and (-not $r[2].Erro) -and (@($r[2].Saida)[0] -eq 3)
    }
    Reset-Mock 'Invoke-ComTempoLimite'; $ok }
Test-Caso -Id 'L5' -Tipo Reproducao 'Get-EvidenciaAtividadeAD: com coleta paralela (PS7) UM lote com os DCs dentro do limite, na ordem, e "limite" para o resto; sem ela, o laço de sempre com o MESMO resultado; ESC antes do lote => nada lido' {
    if (-not $Script:Tem76L) { return $false }
    $Script:Config = Get-DefaultConfig; $Script:Config.MaxControladoresConsultaAD = 2; $Script:Config.TimeoutConsultaADSegundos = 5; $Script:PrazoAvaliacaoADSeg = $null
    $sid = 'S-1-5-21-7-7-7-1101'; $agora = [datetime]::SpecifyKind([datetime]'2026-09-28T12:00:00', [DateTimeKind]::Utc); $lim = $agora.AddMonths(-9)
    Set-Mock 'Initialize-AdaptadorLDAP' { [pscustomobject]@{ Disponivel = $true; Erro = $null } }
    Set-Mock 'Get-TopologiaDominioAD' { param($SidDominio, $TimeoutSeg) [pscustomobject]@{ Encontrado = $true; DominioSid = $SidDominio; DominioDns = 'empresa.exemplo'; Pdc = 'dc1'; Completo = $true; Origem = 'teste'; Erros = @()
        RaizFlorestaSid = $SidDominio; RaizFlorestaDns = 'empresa.exemplo'; DominiosFloresta = 1; DCs = @(@('dc1', 'dc2', 'dc3') | ForEach-Object { [pscustomobject]@{ Nome = $_; Site = 'S'; RODC = $false } }) } }
    Set-Mock 'Read-ObjetoADPorSid' { param($Servidor, $DominioDns, $Sid, $TimeoutSeg) [pscustomobject]@{ Servidor = $Servidor; Sucesso = $true; Erro = $null
        Objetos = @([pscustomobject]@{ Dn = 'CN=x'; Sam = 'x'; Guid = 'g-1'; SidObjeto = $Sid; SidHistorico = @(); Uac = '512'; LastLogonTimestamp = $null; Classes = @('user'); AdminCount = $null; PrimaryGroupId = '513' }) } }
    $leit = { param($s) [pscustomobject]@{ Servidor = $s; Sucesso = $true; LastLogon = $agora.AddDays(-400).ToFileTimeUtc().ToString(); SidObjeto = $sid; Erro = $null } }
    Set-Mock 'Read-LastLogonDC' ([scriptblock]::Create('param($Servidor, $ObjectGuid, $TimeoutSeg) Add-Chamada "Um:$Servidor"; & $leit $Servidor'))
    Set-Mock 'Read-LastLogonDCLote' ([scriptblock]::Create('param($Servidores, $ObjectGuid, $TimeoutSeg) Add-Chamada ("Lote:" + (@($Servidores) -join ",")); @($Servidores | ForEach-Object { & $leit $_ })'))
    Set-Mock 'Test-CancelamentoSolicitado' { $Script:CancelarT }
    $resumo = { param($e) (@($e.Leituras) | ForEach-Object { '{0}={1}' -f $_.Servidor, $(if ($_.Sucesso) { 'ok' } else { $_.Erro -replace ':.*', '' }) }) -join ';' }
    Clear-Chamadas; $Script:CancelarT = $false; $Script:ColetaParalela = $false
    $seq = Get-EvidenciaAtividadeAD -Sid $sid -LimiteUtc $lim -AgoraUtc $agora; $cSeq = (Get-Chamadas 'Um:*'); $lSeq = (Get-Chamadas 'Lote:*')
    $okSeq = ((& $resumo $seq) -eq 'dc1=ok;dc2=ok;dc3=não consultado') -and ($cSeq -eq 2) -and ($lSeq -eq 0) -and ($seq.Avaliacao.Estado -eq 'Desconhecido')   # o limite deixa dc3 sem leitura: cobertura incompleta, nunca "inativo"
    if (-not $okSeq) { Write-Host ('      sequencial: [{0}] um={1} lote={2} estado={3} | {4}' -f (& $resumo $seq), $cSeq, $lSeq, $seq.Avaliacao.Estado, $seq.Avaliacao.Motivo) -ForegroundColor Yellow }
    if (-not $Script:EhPs7) { $Script:ColetaParalela = $true; $x = Test-ColetaParalelaAtiva; $Script:ColetaParalela = $false; return ($okSeq -and -not $x) }
    Clear-Chamadas; $Script:ColetaParalela = $true
    try { $par = Get-EvidenciaAtividadeAD -Sid $sid -LimiteUtc $lim -AgoraUtc $agora; $cUm = (Get-Chamadas 'Um:*'); $cLote = (Get-Chamadas 'Lote:dc1,dc2')
          Clear-Chamadas; $Script:CancelarT = $true; $can = Get-EvidenciaAtividadeAD -Sid $sid -LimiteUtc $lim -AgoraUtc $agora; $cLote2 = (Get-Chamadas 'Lote:*') }
    finally { $Script:ColetaParalela = $false; $Script:CancelarT = $false }
    $okSeq -and ((& $resumo $par) -eq (& $resumo $seq)) -and ($cUm -eq 0) -and ($cLote -eq 1) -and ("$($par.Avaliacao.Estado)" -eq "$($seq.Avaliacao.Estado)") -and
    # 7.8 (QA-05/A06) — ESC já pressionado: a 7.8 nem consulta a topologia (antes listava os DCs como "não consultado");
    # continua: NADA lido, cancelado, código AD_CANCELADO
    (@(@($can.Leituras) | Where-Object { $_.Sucesso }).Count -eq 0) -and $can.Cancelado -and ("$($can.Avaliacao.Codigo)" -eq 'AD_CANCELADO') -and ($cLote2 -eq 0) }
Test-Caso -Id 'L6' -Tipo Contrato 'Ativação: desligada ao carregar; ligada SÓ pela entrada real (Invoke-ManutencaoWindows); ColetaParalela=false na configuração desliga' {
    if (-not $Script:Tem76L) { return $false }
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $ent = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Invoke-ManutencaoWindows' }, $true)
    $quemLiga = @($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.AssignmentStatementAst] -and $x.Left.Extent.Text -eq '$Script:ColetaParalela' -and $x.Right.Extent.Text -eq '$true' }, $true) |
        ForEach-Object { $p = $_.Parent; while ($p -and $p -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $p = $p.Parent }; if ($p) { $p.Name } else { '<topo>' } })
    $Script:Config = Get-DefaultConfig; $Script:ColetaParalela = $true; $Script:Config.ColetaParalela = $false; $desl = Test-ColetaParalelaAtiva; $Script:ColetaParalela = $false
    ($Script:ColetaParalelaNaCarga -eq $false) -and ((@($quemLiga) -join ',') -eq 'Invoke-ManutencaoWindows') -and (-not $desl) -and ((Get-DefaultConfig).ColetaParalela -eq $true) }
Test-Caso -Id 'L7' -Tipo Contrato 'Parser: leitura por DC e em lote usam o MESMO bloco (Get-BlocoLastLogonDC), só de leitura; ForEach-Object -Parallel só em Invoke-BlocoParalelo, com limite e prazo' {
    if (-not $Script:Tem76L) { return $false }
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $fx = { param($n) $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true) }
    $bl = Get-CodigoSemComentarios (& $fx 'Get-BlocoLastLogonDC').Extent.Text
    $usamBloco = @('Read-LastLogonDC', 'Read-LastLogonDCLote' | Where-Object { (& $fx $_).Extent.Text -match 'Get-BlocoLastLogonDC' })
    $par = @($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] -and $x.GetCommandName() -eq 'ForEach-Object' -and @($x.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq 'Parallel' }).Count }, $true))
    $donos = @($par | ForEach-Object { $p = $_.Parent; while ($p -and $p -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $p = $p.Parent }; $p.Name } | Select-Object -Unique)
    ($usamBloco.Count -eq 2) -and ($bl -match 'SearchRequest') -and ($bl -notmatch 'ModifyRequest|AddRequest|DeleteRequest|ModifyDNRequest') -and ((@($donos) -join ',') -eq 'Invoke-BlocoParalelo') -and
    ($par[0].Extent.Text -match '-ThrottleLimit') -and ($par[0].Extent.Text -match '-TimeoutSeconds') }
}

# =============================================================================
$Script:RaizPacote = Split-Path -Parent ([IO.Path]::GetFullPath($ScriptPath))
$Script:RaizFerramentas = Join-Path $Script:RaizPacote 'Tools'
# 7.9.1 — saída de processo FILHO decodificada SEMPRE em UTF-8: comandos nativos (o git do grupo H) podem trocar a
# página de código do console no meio da suíte; o filho passava a escrever numa página e esta suíte a ler em outra, e
# só os casos com texto ACENTUADO (H2, H5, S4) falhavam — conforme o ambiente (a 7.9.0 intocada falha igual). Fixar a
# codificação do console durante a chamada (e restaurar depois) alinha os dois lados; nenhuma condição foi afrouxada.
function Invoke-FilhoUtf8T { param([scriptblock]$Bloco)
    $ant = $null; try { $ant = [Console]::OutputEncoding; [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
    try { & $Bloco } finally { if ($ant) { try { [Console]::OutputEncoding = $ant } catch { } } } }
function Copy-PacoteT { param([string]$Destino)
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $Destino -Force | Out-Null
    foreach ($it in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:RaizPacote -Force | Where-Object { $_.Name -ne 'Tests' })) { Microsoft.PowerShell.Management\Copy-Item -LiteralPath $it.FullName -Destination $Destino -Recurse -Force }
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path (Join-Path $Destino 'Tests') -Force | Out-Null
    foreach ($it in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath (Join-Path $Script:RaizPacote 'Tests') -Force | Where-Object { $_.Name -notin @('Transcricoes', 'Resultados') })) { Microsoft.PowerShell.Management\Copy-Item -LiteralPath $it.FullName -Destination (Join-Path $Destino 'Tests') -Recurse -Force }
}
function Set-ArquivoT { param([string]$Arq, [string]$Velho, [string]$Novo) $x = [IO.File]::ReadAllText($Arq); [IO.File]::WriteAllText($Arq, $x.Replace($Velho, $Novo), (New-Object Text.UTF8Encoding($true))) }

if (Test-Grupo 'H') {
Write-Host ''; Write-Host '=== H — HOOK DE COMMIT (REPOSITÓRIO DESCARTÁVEL) ===' -ForegroundColor Cyan
$Script:TemGit = [bool](Get-Command git -ErrorAction SilentlyContinue)
$Script:Repo = $null
if ($Script:TemGit -and (Microsoft.PowerShell.Management\Test-Path -LiteralPath (Join-Path $Script:RaizFerramentas 'Invoke-PreCommit.ps1'))) {
    $Script:Repo = Join-Path $Script:H.TmpBase ('repo-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
    Copy-PacoteT -Destino (Join-Path $Script:Repo 'proj')
    [IO.File]::WriteAllText((Join-Path $Script:Repo 'OUTRO.txt'), "arquivo de outro projeto`r`n")
    $null = & git -C $Script:Repo init -q 2>&1
    $null = & git -C $Script:Repo -c core.autocrlf=false add -A 2>&1
    $null = & git -C $Script:Repo -c user.name=teste -c user.email=teste@exemplo.invalid -c core.autocrlf=false commit -q -m base 2>&1
}
$Script:Proj = if ($Script:Repo) { Join-Path $Script:Repo 'proj' } else { $null }
$Script:ArqTarefas = if ($Script:Proj) { Join-Path $Script:Proj (Get-RelArquivoDaFuncaoT 'Get-TarefasValidas') } else { $null }   # 7.7 — vale para a fonte modular e para o pacote EMPACOTADO: o arquivo é localizado pela FUNÇÃO que define
function Reset-RepoT { $null = & git -C $Script:Repo reset -q --hard HEAD 2>&1; $null = & git -C $Script:Repo clean -q -fdx -e proj/Tools/Invoke-PreCommit.ps1 2>&1 }
function Invoke-PreCommitT { param([switch]$Completo)
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $Script:Proj 'Tools\Invoke-PreCommit.ps1')); if (-not $Completo) { $a += '-SemTestePacote' }
    $o = Invoke-FilhoUtf8T { @(& $Script:ExePs @a 2>&1 | ForEach-Object { "$_" }) }; return [pscustomobject]@{ Codigo = $LASTEXITCODE; Texto = (@($o) -join "`n") } }   # 7.9.1 — UTF-8
$Script:QuebraVelho = "'AvaliarInativosAD', 'RemoverPerfisInativosAD',"; $Script:QuebraNovo = "'RemoverPerfisInativosAD',"
Test-Caso -Id 'H1' -Tipo Positivo 'Commit SEM arquivos do projeto (outro arquivo do repositório): o hook libera sem verificar' {
    if (-not $Script:Repo) { return $false }
    Reset-RepoT; [IO.File]::AppendAllText((Join-Path $Script:Repo 'OUTRO.txt'), "mudança`r`n"); $null = & git -C $Script:Repo add OUTRO.txt 2>&1
    $r = Invoke-PreCommitT
    ($r.Codigo -eq 0) -and ($r.Texto -match 'nenhum arquivo deste projeto no commit') }
Test-Caso -Id 'H2' -Tipo Reproducao 'Remoção de tarefa STAGED (quebra de contrato): commit BLOQUEADO (código 1), com a quebra listada' {
    if (-not $Script:Repo) { return $false }
    Reset-RepoT; Set-ArquivoT $Script:ArqTarefas $Script:QuebraVelho $Script:QuebraNovo; $null = & git -C $Script:Repo add -A 2>&1
    $r = Invoke-PreCommitT
    ($r.Codigo -eq 1) -and ($r.Texto -match 'AvaliarInativosAD .*REMOVIDA.*SIM') -and ($r.Texto -match 'BLOQUEADO: contrato público quebrado') }
Test-Caso -Id 'H3' -Tipo Regressao 'Quebra intencional com MW_PERMITIR_QUEBRA_CONTRATO=1: mostrada e NÃO bloqueia' {
    if (-not $Script:Repo) { return $false }
    Reset-RepoT; Set-ArquivoT $Script:ArqTarefas $Script:QuebraVelho $Script:QuebraNovo; $null = & git -C $Script:Repo add -A 2>&1
    $env:MW_PERMITIR_QUEBRA_CONTRATO = '1'
    try { $r = Invoke-PreCommitT } finally { $env:MW_PERMITIR_QUEBRA_CONTRATO = $null }
    ($r.Codigo -eq 0) -and ($r.Texto -match 'QUEBRA de contrato PERMITIDA') -and ($r.Texto -match 'REMOVIDA') }
Test-Caso -Id 'H4' -Tipo Reproducao 'Valida o STAGED, não a cópia de trabalho: mudança inofensiva staged + quebra só na cópia de trabalho => liberado' {
    if (-not $Script:Repo) { return $false }
    Reset-RepoT; [IO.File]::AppendAllText((Join-Path $Script:Proj 'README.md'), "`r`nlinha nova`r`n"); $null = & git -C $Script:Repo add -A 2>&1
    Set-ArquivoT $Script:ArqTarefas $Script:QuebraVelho $Script:QuebraNovo   # NÃO staged
    $r = Invoke-PreCommitT
    ($r.Codigo -eq 0) -and ($r.Texto -match 'Quebras de contrato: 0') }
Test-Caso -Id 'H5' -Tipo Regressao 'Erro de sintaxe STAGED num arquivo do módulo: bloqueado — inclusive com MW_PERMITIR_QUEBRA_CONTRATO=1 (a permissão vale só para quebra de contrato)' {
    if (-not $Script:Repo) { return $false }
    Reset-RepoT; Set-ArquivoT $Script:ArqTarefas 'function Start-CorporateRun {' 'function Start-CorporateRun { {'; $null = & git -C $Script:Repo add -A 2>&1
    $r1 = Invoke-PreCommitT
    $env:MW_PERMITIR_QUEBRA_CONTRATO = '1'
    try { $r2 = Invoke-PreCommitT } finally { $env:MW_PERMITIR_QUEBRA_CONTRATO = $null }
    ($r1.Codigo -eq 1) -and ($r1.Texto -match 'BLOQUEADO: Compare-Contrato: código 2') -and ($r2.Codigo -eq 1) -and ($r2.Texto -match 'BLOQUEADO: Compare-Contrato: código 2') -and ($r2.Texto -notmatch 'PERMITIDA') }
Test-Caso -Id 'H6' -Tipo Regressao 'Test-Pacote REAL na versão staged: .ps1 do módulo staged SEM BOM (o 5.1 leria como ANSI) => bloqueado pelo grupo ENCODING' {
    if (-not $Script:Repo) { return $false }
    Reset-RepoT
    $relA = Get-RelArquivoDaFuncaoT 'Get-TarefasNormalizadas'; $alvo = Join-Path $Script:Proj $relA   # 7.7 — vale para a fonte modular e para o pacote EMPACOTADO: o arquivo é localizado pela FUNÇÃO que define
    # sem BOM (e não quebras LF: com core.autocrlf=true, comum no Git para Windows, a extração do índice já devolve CRLF)
    [IO.File]::WriteAllText($alvo, [IO.File]::ReadAllText($alvo), (New-Object Text.UTF8Encoding($false)))
    $null = & git -C $Script:Repo add -A 2>&1
    $r = Invoke-PreCommitT -Completo
    ($r.Codigo -eq 1) -and ($r.Texto -match ('FAIL  \[ENCODING\] ' + [regex]::Escape((Split-Path $relA -Leaf)))) -and ($r.Texto -match 'Test-Pacote reprovou') }
Test-Caso -Id 'H7' -Tipo Regressao 'Instalador: Copiar grava o hook (LF, caminho do projeto, marca); recusa hook alheio sem -Forcar; HooksPath configura o repositório descartável' {
    if (-not $Script:Repo) { return $false }
    Reset-RepoT
    $inst = Join-Path $Script:Proj 'Tools\Install-GitHooks.ps1'
    $dirHooks = Join-Path $Script:Repo '.git\hooks'; $hk = Join-Path $dirHooks 'pre-commit'
    [IO.File]::WriteAllText($hk, "#!/bin/sh`necho hook alheio`n")
    $null = @(& $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File $inst 2>&1); $c1 = $LASTEXITCODE; $alheio = [IO.File]::ReadAllText($hk)
    $null = @(& $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File $inst -Forcar 2>&1); $c2 = $LASTEXITCODE; $meu = [IO.File]::ReadAllText($hk)
    $null = @(& $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File $inst -Modo HooksPath 2>&1); $c3 = $LASTEXITCODE; $hp = "$(& git -C $Script:Repo config --local --get core.hooksPath)"
    $null = & git -C $Script:Repo config --local --unset core.hooksPath 2>&1
    ($c1 -eq 1) -and ($alheio -match 'hook alheio') -and ($c2 -eq 0) -and ($meu -match 'Manutencao Windows Unificada - pre-commit') -and ($meu -match 'PROJETO_REL="proj"') -and (-not $meu.Contains("`r")) -and
    ($c3 -eq 0) -and ($hp -eq 'proj/Tools/Hooks') }
Test-Caso -Id 'H8' -Tipo Reproducao 'Ponta a ponta: com o hook instalado, "git commit" de uma quebra de contrato é RECUSADO e o HEAD não muda' {
    if (-not $Script:Repo) { return $false }
    Reset-RepoT
    $null = @(& $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Script:Proj 'Tools\Install-GitHooks.ps1') -Forcar 2>&1)
    $antes = "$(& git -C $Script:Repo rev-parse HEAD)"
    Set-ArquivoT $Script:ArqTarefas $Script:QuebraVelho $Script:QuebraNovo; $null = & git -C $Script:Repo add -A 2>&1
    $o = @(& git -C $Script:Repo -c user.name=teste -c user.email=teste@exemplo.invalid commit -m 'quebra' 2>&1 | ForEach-Object { "$_" }); $c = $LASTEXITCODE
    $depois = "$(& git -C $Script:Repo rev-parse HEAD)"
    Microsoft.PowerShell.Management\Remove-Item -LiteralPath (Join-Path $Script:Repo '.git\hooks\pre-commit') -Force
    ($c -ne 0) -and ($antes -eq $depois) -and (($o -join ' ') -match 'BLOQUEADO') }
}

# =============================================================================
if (Test-Grupo 'T') {
Write-Host ''; Write-Host '=== T — TELEMETRIA (OPT-IN) ===' -ForegroundColor Cyan
$Script:Tem76T = $Script:Tem76 -and (Test-FuncaoExiste 'Send-TelemetriaManutencao')
function Start-ReceptorT { param([int]$Codigo = 200)
    $l = New-Object System.Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $l.Start(); $porta = $l.LocalEndpoint.Port
    $cap = [hashtable]::Synchronized(@{})
    $ps = [powershell]::Create()
    [void]$ps.AddScript({ param($l, $cap, $codigo)
        $lim = [DateTime]::UtcNow.AddSeconds(20); while (-not $l.Pending() -and [DateTime]::UtcNow -lt $lim) { Start-Sleep -Milliseconds 50 }
        if (-not $l.Pending()) { $cap.Erro = 'nenhuma conexão'; $l.Stop(); return }
        $cli = $l.AcceptTcpClient(); $st = $cli.GetStream(); $st.ReadTimeout = 10000
        $buf = New-Object byte[] 65536; $ms = New-Object IO.MemoryStream; $cab = $null; $tam = 0
        while ($true) { $n = $st.Read($buf, 0, $buf.Length); if ($n -le 0) { break }; $ms.Write($buf, 0, $n)
            $txt = [Text.Encoding]::UTF8.GetString($ms.ToArray()); $i = $txt.IndexOf("`r`n`r`n")
            if ($i -ge 0) { if (-not $cab) { $cab = $txt.Substring(0, $i); if ($cab -match '(?im)^Content-Length:\s*(\d+)') { $tam = [int]$Matches[1] } }
                if ([Text.Encoding]::UTF8.GetByteCount($txt.Substring($i + 4)) -ge $tam) { $cap.Cabecalhos = $cab; $cap.Corpo = $txt.Substring($i + 4); break } } }
        $resp = [Text.Encoding]::ASCII.GetBytes(("HTTP/1.1 {0} X`r`nContent-Type: application/json`r`nContent-Length: 2`r`nConnection: close`r`n`r`n{{}}" -f $codigo))
        $st.Write($resp, 0, $resp.Length); $st.Flush(); $cli.Close(); $l.Stop() }).AddArgument($l).AddArgument($cap).AddArgument($Codigo)
    $h = $ps.BeginInvoke()
    return [pscustomobject]@{ Porta = $porta; Ps = $ps; H = $h; Cap = $cap; Listener = $l } }
function Stop-ReceptorT { param($R) try { [void]$R.H.AsyncWaitHandle.WaitOne(15000) } catch { }; try { $R.Listener.Stop() } catch { }; try { $R.Ps.Dispose() } catch { } }
function Set-CenarioTel { param([bool]$Hab = $true, [string]$Url = 'https://coletor.exemplo/ingest')
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear()
    $Script:Config = Get-DefaultConfig; $Script:Config.TelemetriaHabilitada = $Hab; $Script:Config.TelemetriaUrl = $Url; $Script:Config.TelemetriaTimeoutSegundos = 5
    $Script:Estado.Simulacao = $false; $Script:Estado.RunId = 'TESTE0000760'; $Script:Estado.ModoEfetivo = 'Corporativo'; $Script:Estado.StatusFinal = 'SUCESSO'; $Script:Estado.ExitCodeFinal = 0
    $Script:Estado.JsonFile = $null; $Script:Estado.PreVoo = $null; $Script:Estado.PoliticasPerfis = $null
    $Script:Ambiente = [pscustomobject]@{ Computador = 'PC-FINANCEIRO-07'; Usuario = 'maria.silva'; DominioDNS = 'empresa.exemplo'; Workgroup = $null; Administrador = $true }
    Set-Mock 'Invoke-EnvioTelemetria' { param($Url, $Corpo, $Cabecalhos, $TimeoutSeg) Add-Chamada 'Envio'; $Script:CorpoT = $Corpo; $Script:CabT = $Cabecalhos } }
Test-Caso -Id 'T1' -Tipo Reproducao 'URL do coletor: https aceita; http só para o próprio computador; credenciais na URL, http externo, ftp e relativa recusadas' {
    if (-not $Script:Tem76T) { return $false }
    $v = { param($u) (Test-UrlTelemetria -Url $u).Valida }
    (& $v 'https://loki.empresa.exemplo/loki/api/v1/push') -and (& $v 'http://127.0.0.1:3100/x') -and (& $v 'http://localhost:9200/_doc') -and (-not (& $v 'http://coletor.exemplo/x')) -and
    (-not (& $v 'https://usuario:senha@coletor.exemplo/x')) -and (-not (& $v 'ftp://coletor.exemplo/x')) -and (-not (& $v '/relativa')) -and (-not (& $v '')) }
Test-Caso -Id 'T2' -Tipo Reproducao 'Mascaramento: SIDs (domínio pseudonimizado, RID mantido), IPv4, computador/usuário/perfis/domínio e caminhos; versões intactas; JSON continua válido' {
    if (-not $Script:Tem76T) { return $false }
    $obj = [ordered]@{ Computador = 'PC-FINANCEIRO-07'; Usuario = 'EMPRESA\maria.silva'; Sid = 'S-1-5-21-111-222-333-500'; Ip = '192.168.10.44'; Perfil = 'C:\Users\joao\AppData'; Versao = '10.0.26100.9549'; Ps = '7.6.6'; Dominio = 'empresa.exemplo'; Texto = 'analisados' }
    $json = [pscustomobject]$obj | ConvertTo-Json -Compress
    $m = ConvertTo-TextoMascarado -Texto $json -Identidades @('PC-FINANCEIRO-07', 'maria.silva', 'empresa.exemplo', 'ana')
    $o = $m | ConvertFrom-Json
    ($m -notmatch 'PC-FINANCEIRO-07|maria\.silva|192\.168|S-1-5-21-111-222-333|joao|empresa\.exemplo') -and ($o.Sid -match '^S-1-5-21-h[0-9a-f]{8}-500$') -and ($o.Ip -eq 'x.x.x.x') -and
    ($o.Versao -eq '10.0.26100.9549') -and ($o.Ps -eq '7.6.6') -and ($o.Texto -eq 'analisados') -and ($o.Computador -eq (Get-PseudonimoTelemetria 'PC-FINANCEIRO-07')) -and ($o.Perfil -match '^C:\\Users\\h[0-9a-f]{8}\\AppData$') }
Test-Caso -Id 'T3' -Tipo Reproducao 'Desligada por PADRÃO: nada é enviado (nenhuma chamada de rede)' {
    if (-not $Script:Tem76T) { return $false }
    Set-CenarioTel; $Script:Config = Get-DefaultConfig
    $r = Send-TelemetriaManutencao
    (-not $r.Enviado) -and ($r.Motivo -match 'desligada') -and ((Get-Chamadas 'Envio') -eq 0) -and ((Get-DefaultConfig).TelemetriaHabilitada -eq $false) }
Test-Caso -Id 'T4' -Tipo Regressao 'Simulação: nada é enviado; o log diz quantos bytes iriam para qual servidor' {
    if (-not $Script:Tem76T) { return $false }
    Set-CenarioTel; $Script:Estado.Simulacao = $true
    try { $r = Send-TelemetriaManutencao } finally { $Script:Estado.Simulacao = $false }
    (-not $r.Enviado) -and ((Get-Chamadas 'Envio') -eq 0) -and ((Get-LogJ) -match '\[SIMULAÇÃO\] Telemetria: \d+ bytes seriam enviados a https://coletor\.exemplo') }
Test-Caso -Id 'T5' -Tipo Reproducao 'Envio REAL a um receptor local (127.0.0.1): POST JSON, token da VARIÁVEL DE AMBIENTE no Authorization, identidades mascaradas; o token não vai para o log' {
    if (-not $Script:Tem76T) { return $false }
    $rc = Start-ReceptorT -Codigo 200
    Set-CenarioTel -Url ("http://127.0.0.1:{0}/ingest" -f $rc.Porta); Use-Original 'Invoke-EnvioTelemetria'
    $env:MW_TELEMETRIA_TOKEN = 'segredo-de-teste-760'
    try { $r = Send-TelemetriaManutencao } finally { $env:MW_TELEMETRIA_TOKEN = $null; Stop-ReceptorT $rc }
    $c = $rc.Cap; $corpo = $null; try { $corpo = $c.Corpo | ConvertFrom-Json } catch { }
    if (-not $r.Enviado) { Write-Host ('      envio: {0} | receptor: {1}' -f $r.Motivo, $c.Erro) -ForegroundColor Yellow }
    $r.Enviado -and ($c.Cabecalhos -match '(?m)^POST /ingest') -and ($c.Cabecalhos -match '(?im)^Authorization: Bearer segredo-de-teste-760') -and ($c.Cabecalhos -match '(?im)^Content-Type: application/json') -and
    $corpo -and ($corpo.RunId -eq 'TESTE0000760') -and ($corpo.Computador -eq (Get-PseudonimoTelemetria 'PC-FINANCEIRO-07')) -and ($c.Corpo -notmatch 'PC-FINANCEIRO-07') -and ((Get-LogJ) -notmatch 'segredo-de-teste-760') -and ((Get-LogJ) -match 'com token') }
Test-Caso -Id 'T6' -Tipo Regressao 'Coletor responde 500: não enviado, AVISO no log, nenhuma exceção e o código de saída não muda' {
    if (-not $Script:Tem76T) { return $false }
    $rc = Start-ReceptorT -Codigo 500
    Set-CenarioTel -Url ("http://127.0.0.1:{0}/ingest" -f $rc.Porta); Use-Original 'Invoke-EnvioTelemetria'; $Script:Estado.ExitCodeFinal = 4
    $exc = $false
    try { $r = Send-TelemetriaManutencao } catch { $exc = $true } finally { Stop-ReceptorT $rc }
    (-not $exc) -and (-not $r.Enviado) -and ((Get-LogJ) -match 'Telemetria NÃO enviada \(a manutenção não é afetada\)') -and ($Script:Estado.ExitCodeFinal -eq 4) }
Test-Caso -Id 'T7' -Tipo Regressao 'URL insegura: recusada na CARGA da configuração (erro) e no envio (nenhuma rede)' {
    if (-not $Script:Tem76T) { return $false }
    $cfg = Join-Path $Script:H.TmpBase ('cfg-tel-' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.json')
    [IO.File]::WriteAllText($cfg, '{ "VersaoConfig": 2, "TelemetriaHabilitada": true, "TelemetriaUrl": "http://coletor.exemplo/x", "TelemetriaVariavelToken": "1ruim" }')
    $Script:Estado.ModoEfetivo = 'Corporativo'; $imp = Import-AppConfig -Caminho $cfg
    Set-CenarioTel -Url 'http://coletor.exemplo/x'
    $r = Send-TelemetriaManutencao
    ((@($imp.Erros) -join ' ') -match "'TelemetriaUrl' inválida") -and ((@($imp.Erros) -join ' ') -match "'TelemetriaVariavelToken' deve ser um nome de variável") -and (-not $r.Enviado) -and ((Get-Chamadas 'Envio') -eq 0) }
Test-Caso -Id 'T8' -Tipo Contrato 'Parser: Invoke-RestMethod só em Invoke-EnvioTelemetria; a entrada envia no finally; nenhuma chave de configuração guarda o token' {
    if (-not $Script:Tem76T) { return $false }
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $donos = @($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] -and $x.GetCommandName() -in @('Invoke-RestMethod', 'Invoke-WebRequest') }, $true) |
        ForEach-Object { $p = $_.Parent; while ($p -and $p -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $p = $p.Parent }; if ($p) { $p.Name } else { '<topo>' } } | Select-Object -Unique)
    $ent = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Invoke-ManutencaoWindows' }, $true)
    $chaves = @($Script:Schema.Keys | Where-Object { $_ -match '(?i)token|senha|password|segredo' })
    ((@($donos) -join ',') -eq 'Invoke-EnvioTelemetria') -and ($ent.Extent.Text -match 'finally \{[\s\S]*Send-TelemetriaManutencao') -and ((@($chaves) -join ',') -eq 'TelemetriaVariavelToken') -and
    ($Script:Schema['TelemetriaVariavelToken'].Tipo -eq 'identificador') }
}

# =============================================================================
if (Test-Grupo 'S') {
Write-Host ''; Write-Host '=== S — ASSINATURA DE CÓDIGO ===' -ForegroundColor Cyan
$Script:ArqAssina = Join-Path $Script:RaizFerramentas 'Set-AssinaturaPacote.ps1'
$Script:TemAssina = Microsoft.PowerShell.Management\Test-Path -LiteralPath $Script:ArqAssina
if ($Script:TemAssina) {   # as FUNÇÕES da ferramenta, extraídas pelo parser (sem executar o script)
    $tkA = $null; $erA = $null; $astA = [System.Management.Automation.Language.Parser]::ParseFile($Script:ArqAssina, [ref]$tkA, [ref]$erA)
    foreach ($fa in $astA.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) { . ([scriptblock]::Create($fa.Extent.Text)) }
    $Script:NomeCatalogo = 'ManutencaoWindows.cat'; $Script:EkuAssinaturaCodigo = '1.3.6.1.5.5.7.3.3'
}
function New-CertT { param([bool]$Chave = $true, [string]$Eku = '1.3.6.1.5.5.7.3.3', [int]$DiasRestantes = 300, [string]$Tp = 'AB12CD34')
    [pscustomobject]@{ Thumbprint = $Tp; Subject = 'CN=Empresa Exemplo Code Signing'; HasPrivateKey = $Chave; NotBefore = (Get-Date).AddDays(-30); NotAfter = (Get-Date).AddDays($DiasRestantes)
                       EnhancedKeyUsageList = @([pscustomobject]@{ ObjectId = $Eku; FriendlyName = 'x' }) } }
Test-Caso -Id 'S1' -Tipo Reproducao 'Certificado: exige chave privada, EKU de assinatura de código e validade (ausente/sem chave/sem EKU/vencido => recusado)' {
    if (-not $Script:TemAssina) { return $false }
    ((Test-CertificadoAssinatura -Certificado (New-CertT)).Ok) -and (-not (Test-CertificadoAssinatura -Certificado $null).Ok) -and (-not (Test-CertificadoAssinatura -Certificado (New-CertT -Chave $false)).Ok) -and
    (-not (Test-CertificadoAssinatura -Certificado (New-CertT -Eku '1.3.6.1.5.5.7.3.1')).Ok) -and (-not (Test-CertificadoAssinatura -Certificado (New-CertT -DiasRestantes -1)).Ok) }
Test-Caso -Id 'S2' -Tipo Contrato 'Arquivos assinados = entrada + manifesto + módulo raiz + TODOS os de Privado (nada de Tests/Tools); thumbprint normalizado na busca' {
    if (-not $Script:TemAssina) { return $false }
    $a = @(Get-ArquivosAssinaveis -Raiz $Script:RaizPacote | ForEach-Object { [IO.Path]::GetFileName($_) })
    Set-Mock 'Get-ChildItem' { param($Path) if ("$Path" -like 'Cert:*') { @((New-CertT -Tp 'AB12CD34'), (New-CertT -Tp 'FFFF0000')) } }
    $c = Find-CertificadoAssinatura -Thumbprint 'ab 12 cd 34'; $n = Find-CertificadoAssinatura -Thumbprint '99'
    Reset-Mock 'Get-ChildItem'
    ($a.Count -eq $Script:QtdCodigoEsperada) -and ($a[0] -eq 'Manutencao-Windows.ps1') -and ($a -contains 'ManutencaoWindows.psd1') -and ($a -contains 'ManutencaoWindows.psm1') -and
    ($c.Thumbprint -eq 'AB12CD34') -and ($null -eq $n) }
Test-Caso -Id 'S3' -Tipo Reproducao 'Assinatura (dublês): SHA-256 e carimbo de tempo repassados; cada assinatura conferida — status inválido ou assinante diferente => exceção (nada é declarado assinado)' {
    if (-not $Script:TemAssina) { return $false }
    $Script:ParamsAss = New-Object System.Collections.ArrayList; $Script:StatusAss = 'Valid'; $Script:TpAss = 'AB12CD34'
    Set-Mock 'Set-AuthenticodeSignature' { [CmdletBinding()] param($FilePath, $Certificate, $HashAlgorithm, $TimestampServer) [void]$Script:ParamsAss.Add([pscustomobject]@{ F = $FilePath; H = $HashAlgorithm; T = $TimestampServer }) }
    Set-Mock 'Get-AuthenticodeSignature' { param($FilePath) [pscustomobject]@{ Status = $Script:StatusAss; StatusMessage = 'x'; SignerCertificate = [pscustomobject]@{ Thumbprint = $Script:TpAss }; TimeStamperCertificate = $null } }
    $arqs = @('a.ps1', 'b.psm1')
    $ok = @(Invoke-AssinaturaArquivos -Arquivos $arqs -Certificado (New-CertT) -TimestampServer 'http://ts.exemplo')
    $Script:StatusAss = 'HashMismatch'; $e1 = $null; try { $null = Invoke-AssinaturaArquivos -Arquivos $arqs -Certificado (New-CertT) } catch { $e1 = $_.Exception.Message }
    $Script:StatusAss = 'Valid'; $Script:TpAss = 'OUTRO'; $e2 = $null; try { $null = Invoke-AssinaturaArquivos -Arquivos $arqs -Certificado (New-CertT) } catch { $e2 = $_.Exception.Message }
    Reset-Mock 'Set-AuthenticodeSignature'; Reset-Mock 'Get-AuthenticodeSignature'
    ($ok.Count -eq 2) -and (@($Script:ParamsAss | Where-Object { $_.H -ne 'SHA256' }).Count -eq 0) -and ($Script:ParamsAss[0].T -eq 'http://ts.exemplo') -and ($e1 -match 'HashMismatch') -and ($e2 -match 'assinante inesperado') }
Test-Caso -Id 'S4' -Tipo Reproducao 'Test-Pacote REAL numa cópia com UM arquivo do módulo com assinatura inválida: grupo ASSINATURA reprova (pacote nunca meio-assinado)' {
    if (-not $Script:TemAssina) { return $false }
    $dir = Join-Path $Script:H.TmpBase ('pacote-ass-' + [guid]::NewGuid().ToString('N').Substring(0, 6)); Copy-PacoteT -Destino $dir
    $relA = Get-RelArquivoDaFuncaoT 'Get-TarefasNormalizadas'; $alvo = Join-Path $dir $relA   # 7.7 — vale para a fonte modular e para o pacote EMPACOTADO: o arquivo é localizado pela FUNÇÃO que define
    [IO.File]::AppendAllText($alvo, "`r`n# SIG # Begin signature block`r`n# MIIFfwYJKoZIhvcNAQcCoIIFcDCCBWwCAQExDzANBglghkgBZQMEAgEFADB5Bgor`r`n# SIG # End signature block`r`n")
    $o = Invoke-FilhoUtf8T { @(& $Script:ExePs -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir 'Tools\Test-Pacote.ps1') -Raiz $dir 2>&1 | ForEach-Object { "$_" }) }   # 7.9.1 — UTF-8
    ((@($o) -join ' ') -match 'FAIL  \[ASSINATURA\] Todo o código do produto assinado e VÁLIDO') -and ((@($o) -join ' ') -match ([regex]::Escape((Split-Path $relA -Leaf)) + '=')) }
Test-Caso -Id 'S5' -Tipo Contrato 'Parser: New-Pacote aceita -CertificadoThumbprint/-TimestampServer, assina o código ANTES do gate e o catálogo DEPOIS do manifesto; sem certificado declara "Assinatura digital: NÃO"' {
    $txt = [IO.File]::ReadAllText((Join-Path $Script:RaizFerramentas 'New-Pacote.ps1'))
    $iCod = $txt.IndexOf("'-Etapa', 'Codigo'"); $iGate = $txt.IndexOf('# 2) suítes'); $iMan = $txt.IndexOf('# 3) manifesto'); $iCat = $txt.IndexOf("'-Etapa', 'Catalogo'")
    ($txt -match '\[string\]\$CertificadoThumbprint') -and ($txt -match '\[string\]\$TimestampServer') -and ($iCod -gt 0) -and ($iCod -lt $iGate) -and ($iCat -gt $iMan) -and ($txt -match 'Assinatura digital: NÃO') }
}

# =============================================================================
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
