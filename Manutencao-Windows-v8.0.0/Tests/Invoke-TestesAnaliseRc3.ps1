#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte dos achados da análise crítica da v7.4.0-rc3 (portátil, somente
    mocks e dados fictícios). Participa do código de saída e do gate de
    empacotamento.

.DESCRIPTION
    Grupos:
      R1  relógio: medição de desvio vinculada ao relógio de parede e ao
          monotônico (salto durante a coleta, entre amostras, entre a última
          amostra e a âncora; avanço normal; amostras divergentes; predicado
          de inatividade; fluxo de exclusão com espiões);
      R2  gate de relatórios JSON: validação semântica (fixtures negativas
          geradas em pasta temporária — nunca em Tests\Resultados);
      R3  identidade da sessão e de execução (coleta WTS/token simulada,
          modelo e cabeçalho);
      R4  tela inicial (ordem dos blocos, larguras, alturas, nomes longos,
          Unicode, host sem console, silencioso).
    Tipos: Reproducao (falha na 7.4.0-rc3), Regressao (contrato novo da rc4),
    Positivo (guarda: o que precisa continuar funcionando), Contrato.

.EXAMPLE
    .\Invoke-TestesAnaliseRc3.ps1
    .\Invoke-TestesAnaliseRc3.ps1 -ScriptPath <rc3>\Manutencao-Windows.ps1 -Grupos R1
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('R1', 'R2', 'R3', 'R4'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'AnaliseRc3'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('R1', 'R2', 'R3', 'R4') -Solicitados $Grupos   # rc6 — execução filtrada por -Grupos é PARCIAL
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwrc4'
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
Write-Host ("Script: {0} | importação: {1} | PowerShell {2}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }

$Script:RaizPerfis = Join-Path $Script:H.TmpBase 'Users'
Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $Script:RaizPerfis -Force | Out-Null
$T0 = [datetime]::SpecifyKind([datetime]'2026-09-26T12:00:00', [DateTimeKind]::Utc)
$SID_JOAO = 'S-1-5-21-1-1-1-1005'; $SID_SEMPERFIL = 'S-1-5-21-1-1-1-1010'

$Script:RotasCim = @{}
function Set-RotaCim { param([string]$Chave, [scriptblock]$Corpo) $Script:RotasCim[$Chave] = $Corpo }
$Script:MockCim = {
    [CmdletBinding()] param([string]$ClassName, [string]$Filter, [string]$Namespace, [string]$Query)
    $chave = if ($Query) { 'QUERY' } else { $ClassName }
    if ($Script:RotasCim.ContainsKey($chave)) { return (& $Script:RotasCim[$chave] $Filter $Namespace $Query) }
    Register-Violacao 'Get-CimInstance' "classe não roteada: $chave"; throw "Get-CimInstance não roteado no teste: $chave"
}
function New-DepsCompletas { [pscustomobject]@{ PorSid = @{}; NaoResolvidos = @(); Completo = $true; Mapa = @{}
    Fontes = [ordered]@{ Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null }
                         Tarefas  = [pscustomobject]@{ Nome = 'Tarefas';  Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null } } } }
function Reset-Cenario {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear(); $Script:RotasCim = @{}
    $Script:Estado.RunId = 'TESTE0000001'; $Script:Estado.ModoEfetivo = 'Corporativo'; $Script:Estado.Simulacao = $false
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.ModulosSolicitados = $null; $Script:Estado.TarefasSolicitadas = @()
    $Script:Estado.Cancelado = $false; $Script:Estado.PoliticaAtiva = 'Manual'; $Script:Estado.PreparacaoConcluida = $true
    $Script:Estado.Hora = $null; $Script:Estado.Seguranca = $null
    $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.MotivoReferenciaTemporal = 'não avaliado'
    $Script:Estado.ReferenciaTemporalValidaAteSeg = $null; $Script:Estado.EvidenciaTemporal = $null
    $Script:ReferenciaTempo = $null; $Script:RelogioFixoUtc = $null
    foreach ($k in @('DiagnosticoTentativa', 'SolicitacaoUEFI')) { if ($Script:Estado.Contains($k)) { $Script:Estado[$k] = $null } }
    $Script:Modulos = [ordered]@{}; $Script:ModulosDetalhe = [ordered]@{}
    foreach ($k in @($Script:Stats.Keys)) { $Script:Stats[$k] = 0 }
    $Script:Config = Get-DefaultConfig
    $Script:Ambiente = [pscustomobject]@{
        Administrador = $true; UsuarioSID = 'S-1-5-21-9-9-9-1001'; Usuario = 'tester'; Sessoes = @(); SessoesCompleto = $true
        PartOfDomain = $false; PapelMaquina = 1; PapelMaquinaTexto = 'Estação'; Computador = 'PC-TESTE'; PerfilAmbiente = 'Teste'
        SO = 'Windows'; Versao = '10.0'; Build = 26100; Arquitetura = '64 bits'; Geracao = 'Windows 11'; TipoIngresso = 'Workgroup'
    }
    $Script:ContasLocaisCompleto = $true
    $Script:Silencioso = $true; $Script:NaoPausar = $true
    Set-Mock 'Get-CimInstance' $Script:MockCim
    Set-Mock 'Test-Administrator' { return $true }
}
function Set-Travas { $Script:Config.ExcluirContasLocais = $true; $Script:Config.ExcluirInativos365SemBackup = $true; $Script:Config.PermitirPoliticaLocal365 = $true; $Script:Config.PermitirRemoverContaLocal = $true }   # 7.5: cada regra tem chave PRÓPRIA (a legada não autoriza) e identidade local exige PermitirRemoverContaLocal
function New-PerfilQA { param([string]$Sid, [string]$Nome, [datetime]$UltimoUsoUtc)
    $dir = Join-Path $Script:RaizPerfis $Nome
    if (-not (Microsoft.PowerShell.Management\Test-Path -LiteralPath $dir)) { Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    (Microsoft.PowerShell.Management\Get-Item -LiteralPath $dir -Force).LastWriteTime = $UltimoUsoUtc.ToLocalTime()
    [pscustomobject]@{ SID = $Sid; LocalPath = $dir; Loaded = $false; Special = $false; LastUseTime = $UltimoUsoUtc } }
function Set-MocksFluxo365 { param([object[]]$Perfis, [hashtable]$Contas)
    $Script:PerfisF = @($Perfis); $Script:ContasF = $Contas
    Set-RotaCim 'Win32_UserProfile' { param($f) if ($f) { return @($Script:PerfisF | Where-Object { $f -match [regex]::Escape($_.SID) }) }; return $Script:PerfisF }
    Set-RotaCim 'Win32_UserAccount' { param($f) @() }
    Set-Mock 'Get-SidsAdministradores' { [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true } }
    Set-Mock 'Get-ContasLocaisMap' { $Script:ContasLocaisCompleto = $true; return $Script:ContasF }
    Set-Mock 'Get-MachineSid' { 'S-1-5-21-1-1-1' }
    Set-Mock 'Get-DependenciasDeContas' { New-DepsCompletas }
    Set-Mock 'Get-SessoesAtivas' { @() }
    Set-Mock 'Get-InventarioSessoes' { [pscustomobject]@{ Sessoes = @(); Completo = $true; Falhas = @() } }
    # ESPIÕES dos adaptadores destrutivos
    Set-Mock 'Remove-UserProfileControlled' { [CmdletBinding()] param($Usuario, [int]$Dias, [string]$Politica, $Decisao) Add-Chamada ("RemoverPerfil:{0}" -f $Usuario.Nome); return $true }
    Set-Mock 'Remove-ContaLocalSemPerfil' { [CmdletBinding()] param($Conta, $Decisao) Add-Chamada ("RemoverConta:{0}" -f $Conta.Nome); return $true }   # 7.5: o executor recebe a DECISÃO do plano (-Decisao) e o fluxo confere a pós-condição de forma independente
    Set-Mock 'Get-PosCondicaoPerfil' { param($Sid, $Caminho, [switch]$VerificarConta) [pscustomobject]@{ PerfilAusente = $true; PastaAusente = $true; ChaveAusente = $true; ContaAusente = $true; Completa = $true } }
    Set-Mock 'Test-ContaLocalAusentePorSid' { param($Sid) $true }
}

# ---- relógio simulado --------------------------------------------------------
# Parede = $Script:RelogioFixoUtc; monotônico = $Script:MonoAgora; a medição é
# montada por $Script:CenarioMedicao (scriptblock), que pode avançar os relógios.
function Set-RelogioBase { param([datetime]$ParedeUtc = $T0, [double]$AgoraSeg = 1000.0)
    $Script:RelogioFixoUtc = $ParedeUtc; $Script:MonoAgora = $AgoraSeg
    Set-Mock 'Get-SegundosMonotonicos' { return $Script:MonoAgora }
    Set-Mock 'Get-FonteHoraAtual' { return 'time.windows.com,0x8' }
    Set-Mock 'Measure-DesvioRelogio' { Add-Chamada 'Medir'; & $Script:CenarioMedicao }
}
function New-Amostra { param([datetime]$PA, [double]$MA, [datetime]$PD, [double]$MD, [double]$D = 0.0)
    [pscustomobject]@{ DesvioSeg = $D; ParedeAntesUtc = $PA; MonoAntes = $MA; ParedeDepoisUtc = $PD; MonoDepois = $MD } }
function New-Medicao { param([object[]]$Amostras, [string]$Servidor = 'ntp.exemplo')
    $v = @($Amostras | ForEach-Object { $_.DesvioSeg } | Sort-Object)
    [pscustomobject]@{ Medido = $true; DesvioSegundos = $(if ($v.Count) { $v[[int][Math]::Floor(($v.Count - 1) / 2)] } else { $null }); Servidor = $Servidor
                       Amostras = @($Amostras).Count; AmostrasDetalhe = @($Amostras); Erro = $null } }
# três amostras normais de 2 s cada a partir do relógio atual; avança os relógios em 6 s
function Get-AmostrasNormais { param([double[]]$Desvios = @(0.1, 0.1, 0.1), [double]$DeriveSeg = 0.0)
    $p = $Script:RelogioFixoUtc; $m = $Script:MonoAgora; $out = @()
    for ($k = 0; $k -lt $Desvios.Count; $k++) {
        $out += New-Amostra ($p.AddSeconds(2 * $k + $DeriveSeg * $k / [Math]::Max(1, $Desvios.Count))) ($m + 2 * $k) ($p.AddSeconds(2 * $k + 2 + $DeriveSeg * ($k + 1) / [Math]::Max(1, $Desvios.Count))) ($m + 2 * $k + 2) $Desvios[$k]
    }
    $Script:RelogioFixoUtc = $p.AddSeconds(2 * $Desvios.Count + $DeriveSeg); $Script:MonoAgora = $m + 2 * $Desvios.Count
    return $out
}
function Get-AncoraUtc { if ($Script:ReferenciaTempo) { return [datetime]$Script:ReferenciaTempo.Utc }; return $null }
function Get-UsoFicticio { param([int]$DiasAtras) [pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = $T0.AddDays(-$DiasAtras); DiasInatividade = $DiasAtras; DiasInatividadeExato = [double]$DiasAtras; FonteConfiavel = 'teste' } }

# =============================================================================
if (Test-Grupo 'R1') {
Write-Host ''; Write-Host '=== R1 — RELÓGIO: MEDIÇÃO VINCULADA AO RELÓGIO DE PAREDE E AO MONOTÔNICO ===' -ForegroundColor Cyan

# R1.1 — cenário do pedido: sem âncora, 12:00:00Z/mono 1000; durante a medição
# a parede avança 2 anos e o monotônico 6 s; desvio 0 de evidência anterior ao salto.
Reset-Cenario; Set-RelogioBase
$Script:CenarioMedicao = { $p = $Script:RelogioFixoUtc; $m = $Script:MonoAgora
    $am = @((New-Amostra $p $m $p $m 0), (New-Amostra $p $m $p $m 0), (New-Amostra $p $m $p $m 0))
    $Script:RelogioFixoUtc = $p.AddYears(2); $Script:MonoAgora = $m + 6; New-Medicao $am }
$r = Test-ReferenciaTemporal -Perfis @()
$vig = Test-ReferenciaTemporalVigente
$inaOntem = Test-InatividadeExcedida -Uso (Get-UsoFicticio 1) -Dias 365
Test-Caso -Id 'R1.1' -Tipo Reproducao 'Salto de +2 anos DURANTE a medição (desvio 0 de amostras anteriores ao salto) => não confiável, sem âncora, não vigente' {
    ($r -eq $false) -and ($vig -eq $false) -and ($null -eq $Script:ReferenciaTempo) -and ("$($Script:Estado.MotivoReferenciaTemporal)" -match 'SALTO_MEDICAO') }
Test-Caso -Id 'R1.2' -Tipo Reproducao 'No mesmo cenário, perfil usado 1 dia antes NÃO é inativo por mais de 365 dias' {
    ($inaOntem.Excedida -eq $false) -and ($inaOntem.Codigo -eq 'SEM_REFERENCIA') }
Test-Caso -Id 'R1.3' -Tipo Regressao 'Motivo claro: diz que o relógio adiantou, em que trecho e a tolerância' {
    "$($Script:Estado.MotivoReferenciaTemporal)" -match 'adiantou .* entre o fim da amostra 3 e o fim da coleta \(tolerância 2 s\)' }

Reset-Cenario; Set-RelogioBase
$Script:CenarioMedicao = { $p = $Script:RelogioFixoUtc; $m = $Script:MonoAgora
    $am = @((New-Amostra $p $m $p $m 0), (New-Amostra $p $m $p $m 0), (New-Amostra $p $m $p $m 0))
    $Script:RelogioFixoUtc = $p.AddYears(-2); $Script:MonoAgora = $m + 6; New-Medicao $am }
$r = Test-ReferenciaTemporal -Perfis @()
Test-Caso -Id 'R1.4' -Tipo Reproducao 'Salto de -2 anos durante a medição => não confiável, sem âncora; perfil recente continua recente' {
    ($r -eq $false) -and ($null -eq $Script:ReferenciaTempo) -and ("$($Script:Estado.MotivoReferenciaTemporal)" -match 'SALTO_MEDICAO.*atrasou') -and
    ((Test-InatividadeExcedida -Uso (Get-UsoFicticio 1) -Dias 365).Excedida -eq $false) }

# Avanço normal de 6 s: aceito
Reset-Cenario; Set-RelogioBase
$Script:CenarioMedicao = { New-Medicao (Get-AmostrasNormais) }
$r = Test-ReferenciaTemporal -Perfis @()
Test-Caso -Id 'R1.5' -Tipo Positivo 'Avanço NORMAL de 6 s durante a medição => confiável e vigente; âncora = último ponto verificado (12:00:06Z, mono 1006)' {
    ($r -eq $true) -and (Test-ReferenciaTemporalVigente) -and ((Get-AncoraUtc) -eq $T0.AddSeconds(6)) -and ([double]$Script:ReferenciaTempo.Seg -eq 1006) -and
    ("$($Script:ReferenciaTempo.Origem)" -eq 'Desvio') }
Test-Caso -Id 'R1.6' -Tipo Positivo 'Com referência aceita: perfil de ontem NÃO excede; perfil de 400 dias EXCEDE (o predicado continua funcionando)' {
    ((Test-InatividadeExcedida -Uso (Get-UsoFicticio 1) -Dias 365).Excedida -eq $false) -and ((Test-InatividadeExcedida -Uso (Get-UsoFicticio 400) -Dias 365).Excedida -eq $true) }

# Salto entre amostras
Reset-Cenario; Set-RelogioBase
$Script:CenarioMedicao = { $p = $Script:RelogioFixoUtc; $m = $Script:MonoAgora
    $a1 = New-Amostra $p $m $p.AddSeconds(2) ($m + 2) 0
    $q = $p.AddYears(2)
    $a2 = New-Amostra $q.AddSeconds(2) ($m + 2) $q.AddSeconds(4) ($m + 4) 0
    $a3 = New-Amostra $q.AddSeconds(4) ($m + 4) $q.AddSeconds(6) ($m + 6) 0
    $Script:RelogioFixoUtc = $q.AddSeconds(6); $Script:MonoAgora = $m + 6; New-Medicao @($a1, $a2, $a3) }
$r = Test-ReferenciaTemporal -Perfis @()
Test-Caso -Id 'R1.7' -Tipo Regressao 'Salto ENTRE amostras (1 e 2) => não confiável; o motivo aponta o trecho' {
    ($r -eq $false) -and ($null -eq $Script:ReferenciaTempo) -and ("$($Script:Estado.MotivoReferenciaTemporal)" -match 'entre o fim da amostra 1 e o início da amostra 2') }

# Salto dentro de uma amostra
Reset-Cenario; Set-RelogioBase
$Script:CenarioMedicao = { $p = $Script:RelogioFixoUtc; $m = $Script:MonoAgora
    $a1 = New-Amostra $p $m $p.AddSeconds(2) ($m + 2) 0
    $a2 = New-Amostra $p.AddSeconds(2) ($m + 2) $p.AddDays(-730).AddSeconds(4) ($m + 4) 0
    $a3 = New-Amostra $p.AddDays(-730).AddSeconds(4) ($m + 4) $p.AddDays(-730).AddSeconds(6) ($m + 6) 0
    $Script:RelogioFixoUtc = $p.AddDays(-730).AddSeconds(6); $Script:MonoAgora = $m + 6; New-Medicao @($a1, $a2, $a3) }
$r = Test-ReferenciaTemporal -Perfis @()
Test-Caso -Id 'R1.8' -Tipo Regressao 'Salto DENTRO de uma amostra (a 2ª) => não confiável; motivo aponta a amostra' {
    ($r -eq $false) -and ("$($Script:Estado.MotivoReferenciaTemporal)" -match 'entre o início da amostra 2 e o fim da amostra 2') }

# Salto entre a última leitura verificada e a criação da âncora
Reset-Cenario; Set-RelogioBase
$Script:CenarioMedicao = { New-Medicao (Get-AmostrasNormais) }
$Script:DecisaoReal = ${function:Get-DecisaoReferenciaTemporal}
Set-Mock 'Get-DecisaoReferenciaTemporal' { $Script:RelogioFixoUtc = $Script:RelogioFixoUtc.AddYears(2); & $Script:DecisaoReal @args }
$r = Test-ReferenciaTemporal -Perfis @()
Test-Caso -Id 'R1.9' -Tipo Regressao 'Salto ENTRE a última leitura e a criação da âncora => não confiável, nenhuma âncora' {
    ($r -eq $false) -and ($null -eq $Script:ReferenciaTempo) -and ("$($Script:Estado.MotivoReferenciaTemporal)" -match 'entre a medição e a criação da âncora') }
Reset-Cenario; Set-RelogioBase
$Script:CenarioMedicao = { New-Medicao (Get-AmostrasNormais) }
Set-Mock 'Get-DecisaoReferenciaTemporal' { $Script:RelogioFixoUtc = $Script:RelogioFixoUtc.AddSeconds(3); & $Script:DecisaoReal @args }
$r = Test-ReferenciaTemporal -Perfis @()
Test-Caso -Id 'R1.10' -Tipo Regressao 'Passo de 3 s (acima da tolerância de 2 s) antes da âncora também é recusado' { ($r -eq $false) -and ($null -eq $Script:ReferenciaTempo) }

# Tolerância: derivação gradual (slew) de 1,5 s aceita; 2,5 s recusada; passos pequenos não somam
Reset-Cenario; Set-RelogioBase
$Script:CenarioMedicao = { New-Medicao (Get-AmostrasNormais -DeriveSeg 1.5) }
$rSlew = Test-ReferenciaTemporal -Perfis @()
Reset-Cenario; Set-RelogioBase
$Script:CenarioMedicao = { New-Medicao (Get-AmostrasNormais -DeriveSeg 2.5) }
$rAcima = Test-ReferenciaTemporal -Perfis @()
Test-Caso -Id 'R1.11' -Tipo Positivo 'Tolerância documentada (2 s): deriva gradual de 1,5 s na coleta é aceita; 2,5 s é recusada' { ($rSlew -eq $true) -and ($rAcima -eq $false) }
Test-Caso -Id 'R1.12' -Tipo Regressao 'Passos pequenos que somam mais que a tolerância (8 x 0,9 s) são recusados (verificação acumulada)' {
    $p = $T0; $m = 1000.0; $am = @()
    for ($k = 0; $k -lt 4; $k++) { $am += New-Amostra $p.AddSeconds(2 * $k + 0.9 * 2 * $k) ($m + 2 * $k) $p.AddSeconds(2 * $k + 2 + 0.9 * (2 * $k + 1)) ($m + 2 * $k + 2) 0 }
    $av = Get-AvaliacaoMedicaoDesvio -Medicao (New-Medicao $am) -ParedeAntesUtc $p -MonoAntes $m -ParedeDepoisUtc $p.AddSeconds(8 + 0.9 * 8) -MonoDepois ($m + 8) -ToleranciaSeg 2
    ($av.Aceita -eq $false) -and ($av.Codigo -eq 'SALTO_MEDICAO') -and ("$($av.Motivo)" -match 'acumulados') }

# Evidência agregada com amostras de antes de um salto (brackets contínuos, desvios divergentes)
Test-Caso -Id 'R1.13' -Tipo Regressao 'Amostras divergentes [0, 0, 100 s] não são "salvas" pela mediana => AMOSTRAS_DIVERGENTES' {
    $p = $T0; $m = 1000.0
    $am = @((New-Amostra $p $m $p.AddSeconds(2) ($m + 2) 0), (New-Amostra $p.AddSeconds(2) ($m + 2) $p.AddSeconds(4) ($m + 4) 0), (New-Amostra $p.AddSeconds(4) ($m + 4) $p.AddSeconds(6) ($m + 6) 100))
    $av = Get-AvaliacaoMedicaoDesvio -Medicao (New-Medicao $am) -ParedeAntesUtc $p -MonoAntes $m -ParedeDepoisUtc $p.AddSeconds(6) -MonoDepois ($m + 6)
    ($av.Aceita -eq $false) -and ($av.Codigo -eq 'AMOSTRAS_DIVERGENTES') }
Test-Caso -Id 'R1.14' -Tipo Regressao 'Uma amostra acima do limite [0, 0, 400 s] => DESVIO (não escondida pela mediana)' {
    $p = $T0; $m = 1000.0
    $am = @((New-Amostra $p $m $p.AddSeconds(2) ($m + 2) 0), (New-Amostra $p.AddSeconds(2) ($m + 2) $p.AddSeconds(4) ($m + 4) 0), (New-Amostra $p.AddSeconds(4) ($m + 4) $p.AddSeconds(6) ($m + 6) 400))
    $av = Get-AvaliacaoMedicaoDesvio -Medicao (New-Medicao $am) -ParedeAntesUtc $p -MonoAntes $m -ParedeDepoisUtc $p.AddSeconds(6) -MonoDepois ($m + 6)
    ($av.Aceita -eq $false) -and ($av.Codigo -eq 'DESVIO') }
Test-Caso -Id 'R1.15' -Tipo Positivo 'Jitter normal [0,10; 0,35; 0,20 s] e desvio admissível de 120 s continuam aceitos' {
    $p = $T0; $m = 1000.0
    $mk = { param($d1, $d2, $d3) @((New-Amostra $p $m $p.AddSeconds(2) ($m + 2) $d1), (New-Amostra $p.AddSeconds(2) ($m + 2) $p.AddSeconds(4) ($m + 4) $d2), (New-Amostra $p.AddSeconds(4) ($m + 4) $p.AddSeconds(6) ($m + 6) $d3)) }
    $a = Get-AvaliacaoMedicaoDesvio -Medicao (New-Medicao (& $mk 0.10 0.35 0.20)) -ParedeAntesUtc $p -MonoAntes $m -ParedeDepoisUtc $p.AddSeconds(6) -MonoDepois ($m + 6)
    $b = Get-AvaliacaoMedicaoDesvio -Medicao (New-Medicao (& $mk 120.1 120.3 120.2)) -ParedeAntesUtc $p -MonoAntes $m -ParedeDepoisUtc $p.AddSeconds(6) -MonoDepois ($m + 6)
    ($a.Aceita -eq $true) -and ([Math]::Abs($a.DesvioSeg - 0.20) -lt 0.001) -and ($b.Aceita -eq $true) -and ($a.AncoraUtc -eq $p.AddSeconds(6)) }
Test-Caso -Id 'R1.16' -Tipo Regressao 'Evidência incompleta ou sem vínculo: 1 amostra, amostra sem relógio, valor em texto, medição antiga só com a mediana => recusada' {
    $p = $T0; $m = 1000.0
    $um = Get-AvaliacaoMedicaoDesvio -Medicao (New-Medicao @(New-Amostra $p $m $p ($m) 0)) -ParedeAntesUtc $p -MonoAntes $m -ParedeDepoisUtc $p -MonoDepois $m
    $semRel = [pscustomobject]@{ Medido = $true; DesvioSegundos = 0; Servidor = 'x'; Amostras = 3; AmostrasDetalhe = @([pscustomobject]@{ DesvioSeg = 0 }, [pscustomobject]@{ DesvioSeg = 0 }); Erro = $null }
    $texto = New-Medicao @((New-Amostra $p $m $p $m 0), [pscustomobject]@{ DesvioSeg = '0'; ParedeAntesUtc = $p; MonoAntes = $m; ParedeDepoisUtc = $p; MonoDepois = $m })
    $antiga = [pscustomobject]@{ Medido = $true; DesvioSegundos = 0.0; Servidor = 'x'; Amostras = 3; Erro = $null }
    $c = @($um, (Get-AvaliacaoMedicaoDesvio -Medicao $semRel -ParedeAntesUtc $p -MonoAntes $m -ParedeDepoisUtc $p -MonoDepois $m),
          (Get-AvaliacaoMedicaoDesvio -Medicao $texto -ParedeAntesUtc $p -MonoAntes $m -ParedeDepoisUtc $p -MonoDepois $m),
          (Get-AvaliacaoMedicaoDesvio -Medicao $antiga -ParedeAntesUtc $p -MonoAntes $m -ParedeDepoisUtc $p -MonoDepois $m))
    ($c[0].Codigo -eq 'AMOSTRAS_INSUFICIENTES') -and ($c[1].Codigo -eq 'AMOSTRA_SEM_VINCULO') -and ($c[2].Codigo -eq 'AMOSTRA_SEM_VINCULO') -and
    ($c[3].Codigo -eq 'AMOSTRAS_INSUFICIENTES') -and (@($c | Where-Object { $_.Aceita }).Count -eq 0) }
Test-Caso -Id 'R1.17' -Tipo Regressao 'Monotônico que volta entre leituras => INCOERENTE' {
    $p = $T0; $m = 1000.0
    $am = @((New-Amostra $p $m $p.AddSeconds(2) ($m + 2) 0), (New-Amostra $p.AddSeconds(2) ($m - 5) $p.AddSeconds(4) ($m - 3) 0))
    (Get-AvaliacaoMedicaoDesvio -Medicao (New-Medicao $am) -ParedeAntesUtc $p -MonoAntes $m -ParedeDepoisUtc $p.AddSeconds(4) -MonoDepois ($m + 4)).Codigo -eq 'INCOERENTE' }

# Evidência vencida, de outro RunId e prova de sincronização incompleta continuam bloqueadas (rc3 preservado)
Reset-Cenario; Set-RelogioBase
$Script:CenarioMedicao = { New-Medicao (Get-AmostrasNormais) }
$null = Test-ReferenciaTemporal -Perfis @()
$Script:MonoAgora += 3700; $Script:RelogioFixoUtc = $Script:RelogioFixoUtc.AddSeconds(3700)
$vencida = Test-ReferenciaTemporalVigente
$inaVencida = Test-InatividadeExcedida -Uso (Get-UsoFicticio 400) -Dias 365
Reset-Cenario; Set-RelogioBase; $Script:ReferenciaTempo = [pscustomobject]@{ Utc = $T0; Seg = 1000.0; Origem = 'Desvio'; RunId = 'OUTRAEXECUCAO'; ValidoAteSeg = 4600.0 }
$Script:Estado.ReferenciaTemporalConfiavel = $true; $Script:Estado.ReferenciaTemporalValidaAteSeg = 4600.0
$outroRun = Test-ReferenciaTemporalVigente
Test-Caso -Id 'R1.18' -Tipo Positivo 'Evidência vencida e âncora de outro RunId: não vigentes; perfil de 400 dias NÃO vira inativo sem referência (SEM_REFERENCIA)' {
    ($vencida -eq $false) -and ($outroRun -eq $false) -and ($inaVencida.Excedida -eq $false) -and ($inaVencida.Codigo -eq 'SEM_REFERENCIA') }

# Fluxo de exclusão protegido (política 365, Corporativo) com espiões nos adaptadores destrutivos
foreach ($anos in 2, -2) {
    Reset-Cenario; Set-Travas; Set-RelogioBase
    $Script:SaltoAnos = $anos
    $Script:CenarioMedicao = { $p = $Script:RelogioFixoUtc; $m = $Script:MonoAgora
        $am = @((New-Amostra $p $m $p $m 0), (New-Amostra $p $m $p $m 0), (New-Amostra $p $m $p $m 0))
        $Script:RelogioFixoUtc = $p.AddYears($Script:SaltoAnos); $Script:MonoAgora = $m + 6; New-Medicao $am }
    $pRecente = New-PerfilQA $SID_JOAO 'joao' $T0.AddDays(-1)
    Set-MocksFluxo365 -Perfis @($pRecente) -Contas @{ $SID_JOAO = [pscustomobject]@{ Nome = 'joao'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-1) }
                                                      $SID_SEMPERFIL = [pscustomobject]@{ Nome = 'semperfil'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-1) } }
    Invoke-PoliticaInativos365 -Origem 'Corporativo'
    $Script:ChamadasSalto = @{ Perfil = (Get-Chamadas 'RemoverPerfil*'); Conta = (Get-Chamadas 'RemoverConta*'); Medir = (Get-Chamadas 'Medir') }
    # -2 anos já era barrado na rc3 pelo ano mínimo (ATRASADO): guarda, não reprodução
    Test-Caso -Id $(if ($anos -gt 0) { 'R1.19' } else { 'R1.20' }) -Tipo $(if ($anos -gt 0) { 'Reproducao' } else { 'Positivo' }) ('Fluxo protegido (política 365) com salto de {0} anos durante a medição: ZERO chamadas aos adaptadores destrutivos (espiões), medição tentada' -f $anos) {
        ($Script:ChamadasSalto.Perfil -eq 0) -and ($Script:ChamadasSalto.Conta -eq 0) -and ($Script:ChamadasSalto.Medir -ge 1) }
}
Reset-Cenario; Set-Travas; Set-RelogioBase
$Script:CenarioMedicao = { New-Medicao (Get-AmostrasNormais) }
$pVelho = New-PerfilQA $SID_JOAO 'joao' $T0.AddDays(-400)
Set-MocksFluxo365 -Perfis @($pVelho) -Contas @{ $SID_JOAO = [pscustomobject]@{ Nome = 'joao'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-400) }
                                                $SID_SEMPERFIL = [pscustomobject]@{ Nome = 'semperfil'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-500) } }
Invoke-PoliticaInativos365 -Origem 'Corporativo'
Test-Caso -Id 'R1.21' -Tipo Positivo 'Fluxo autorizado com medição válida (avanço normal de 6 s): 1 perfil e 1 conta sem perfil inativos são removidos (no espião) — nada foi bloqueado por atalho' {
    ((Get-Chamadas 'RemoverPerfil:joao') -eq 1) -and ((Get-Chamadas 'RemoverConta:semperfil') -eq 1) }

# Produtor real (Measure-DesvioRelogio) com w32tm simulado: uma chamada por amostra, cada uma vinculada
Reset-Cenario; Set-RelogioBase
$Script:Config.ServidoresNTP = 'ntp.exemplo'
Use-Original 'Measure-DesvioRelogio'
Set-Mock 'Test-FonteHoraDeRede' { param($Fonte) $false }
$Script:ArgsW32 = New-Object System.Collections.ArrayList
Set-Mock 'Invoke-NativeCommand' { param([string]$Arquivo, [string[]]$Argumentos)
    [void]$Script:ArgsW32.Add(($Argumentos -join ' ')); $Script:MonoAgora += 2; $Script:RelogioFixoUtc = $Script:RelogioFixoUtc.AddSeconds(2)
    [pscustomobject]@{ Codigo = 0; Linhas = @('Rastreando ntp.exemplo [1.2.3.4:123].', '12:00:01, +00.1200000s'); ErroInicializacao = $null } }
$medReal = Measure-DesvioRelogio
$avReal = Get-AvaliacaoMedicaoDesvio -Medicao $medReal -ParedeAntesUtc $T0 -MonoAntes 1000 -ParedeDepoisUtc $Script:RelogioFixoUtc -MonoDepois $Script:MonoAgora
Test-Caso -Id 'R1.22' -Tipo Regressao 'Produtor real: 3 chamadas "/samples:1", cada amostra com parede/monotônico antes e depois; cadeia contínua aceita' {
    ($Script:ArgsW32.Count -eq 3) -and (@($Script:ArgsW32 | Where-Object { $_ -match '/samples:1$' }).Count -eq 3) -and (@($medReal.AmostrasDetalhe).Count -eq 3) -and
    (@($medReal.AmostrasDetalhe | Where-Object { $_.MonoDepois - $_.MonoAntes -eq 2 }).Count -eq 3) -and ($avReal.Aceita -eq $true) }
Reset-Cenario; Set-RelogioBase
$Script:Config.ServidoresNTP = 'ntp.exemplo'
Use-Original 'Measure-DesvioRelogio'
Set-Mock 'Test-FonteHoraDeRede' { param($Fonte) $false }
$Script:NW = 0
Set-Mock 'Invoke-NativeCommand' { param([string]$Arquivo, [string[]]$Argumentos)
    $Script:NW++; $Script:MonoAgora += 2; $Script:RelogioFixoUtc = $Script:RelogioFixoUtc.AddSeconds(2)
    if ($Script:NW -eq 2) { $Script:RelogioFixoUtc = $Script:RelogioFixoUtc.AddYears(2) }   # salto DURANTE a 2ª amostra
    [pscustomobject]@{ Codigo = 0; Linhas = @('12:00:01, +00.0000000s'); ErroInicializacao = $null } }
$r = Test-ReferenciaTemporal -Perfis @()
Test-Caso -Id 'R1.23' -Tipo Regressao 'Produtor real + Test-ReferenciaTemporal: salto durante a 2ª chamada ao w32tm é detectado; nenhuma âncora' {
    ($r -eq $false) -and ($null -eq $Script:ReferenciaTempo) -and ("$($Script:Estado.MotivoReferenciaTemporal)" -match 'amostra 2') }
}

# =============================================================================
if (Test-Grupo 'R2') {
Write-Host ''; Write-Host '=== R2 — GATE DE RELATÓRIOS JSON: VALIDAÇÃO SEMÂNTICA ===' -ForegroundColor Cyan
$raizPacote = Split-Path -Parent $raizTestes
$validador = Join-Path $raizPacote 'Tools\Test-RelatorioSuite.ps1'
$Script:ValidadorOk = [bool](Microsoft.PowerShell.Management\Test-Path -LiteralPath $validador)
if ($Script:ValidadorOk) { . $validador }
# objetos testados FICTÍCIOS (hash conhecido), dentro da sandbox
$dirR2 = Join-Path $Script:H.TmpBase 'r2'
Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dirR2 -Force | Out-Null
$fakePs1 = Join-Path $dirR2 'Manutencao-Windows.ps1'; $fakeBat = Join-Path $dirR2 'Manutencao-Windows.bat'
Microsoft.PowerShell.Management\Set-Content -LiteralPath $fakePs1 -Value 'Write-Output "script fictício"' -Encoding UTF8
Microsoft.PowerShell.Management\Set-Content -LiteralPath $fakeBat -Value '@echo off' -Encoding ASCII
$Script:HashPs1 = (Get-FileHash -LiteralPath $fakePs1 -Algorithm SHA256).Hash
$Script:HashBat = (Get-FileHash -LiteralPath $fakeBat -Algorithm SHA256).Hash
$exeAtual = if ($PSVersionTable.PSEdition -eq 'Core') { (Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source } else { Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' }

function New-RelatorioValido { param([string]$Suite = 'QA', [string]$Ed = 'ps51', [int]$N = 3, [string]$Script = 'Manutencao-Windows.ps1', [string]$Hash = $Script:HashPs1)
    $casos = @(for ($i = 1; $i -le $N; $i++) { [ordered]@{ Suite = $Suite; Id = ('X{0}' -f $i); Tipo = 'Regressao'; Nome = ('caso fictício {0}' -f $i); Resultado = 'PASS'; Detalhe = '' } })
    [ordered]@{ Suite = $Suite; Script = $Script; ScriptSha256 = $Hash; DataUtc = '2026-09-27T12:00:00.0000000Z'; SO = 'Microsoft Windows NT 10.0.26100.0'
                Importacao = 'DotSource'; PowerShell = $(if ($Ed -eq 'ps51') { '5.1.26100.1' } else { '7.6.6' }); Edicao = $(if ($Ed -eq 'ps51') { 'Desktop' } else { 'Core' })
                Passou = $N; Falhou = 0; Total = $N; Execucao = [ordered]@{ Completa = $true; GruposDisponiveis = @(); GruposSolicitados = @() }; Casos = $casos } }
# rc6 — o gate exige o contrato versionado de casos: os conjuntos sintéticos
# levam um contrato sintético coerente (X1..X3 por suíte), fora da pasta de resultados.
function Set-ContratoSintetico { param([string]$Caminho, [int]$N = 3)
    $suites = @(foreach ($s in (Get-SuitesGate).Keys) { [ordered]@{ Suite = (Get-SuitesGate)[$s]; Arquivo = "$s.ps1"; ArquivoSha256 = ('0' * 64); Grupos = @(); Extras = [ordered]@{}; Casos = @(for ($i = 1; $i -le $N; $i++) { 'X{0}' -f $i }) } })
    Microsoft.PowerShell.Management\Set-Content -LiteralPath $Caminho -Value ([ordered]@{ Versao = 'sintetico'; Suites = $suites } | ConvertTo-Json -Depth 6) -Encoding UTF8 }
function ConvertTo-JsonRel { param($O) $O | ConvertTo-Json -Depth 6 }
function Get-DispensaContrato { <# rc7: -SemContrato só existe no validador da rc7+ #> $h = @{}; if ((Get-Command Test-RelatorioSuite -ErrorAction SilentlyContinue).Parameters.ContainsKey('SemContrato')) { $h.SemContrato = $true }; return $h }
function Test-Rel { param([string]$Json, [string]$Ed = 'ps51')
    $o = $Json | ConvertFrom-Json
    # -SemContrato (rc7): estes casos verificam ESQUEMA/contadores; o contrato tem casos próprios (R2.18+ e RevisaoRc6 W7)
    $dc = Get-DispensaContrato
    @(Test-RelatorioSuite -Relatorio $o -SuiteEsperada 'QA' -EdicaoEsperada $Ed -ScriptEsperado 'Manutencao-Windows.ps1' -HashEsperado $Script:HashPs1 -ExigirSemFalhas @dc) }
function Set-ConjuntoValido { param([string]$Dir, [string]$ArquivoContrato = "$Dir.contrato.json")
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $Dir -Force | Out-Null
    Set-ContratoSintetico -Caminho $ArquivoContrato
    foreach ($s in (Get-SuitesGate).Keys) { foreach ($ed in 'ps51', 'ps7') {
        $l = ($s -eq 'Test-Launcher')
        $o = New-RelatorioValido -Suite (Get-SuitesGate)[$s] -Ed $ed -Script $(if ($l) { 'Manutencao-Windows.bat' } else { 'Manutencao-Windows.ps1' }) -Hash $(if ($l) { $Script:HashBat } else { $Script:HashPs1 })
        Microsoft.PowerShell.Management\Set-Content -LiteralPath (Join-Path $Dir ('{0}-{1}.json' -f $s, $ed)) -Value (ConvertTo-JsonRel $o) -Encoding UTF8 } }
    # 7.7 — um gate completo inclui o relatório CONSOLIDADO (NUnit/JUnit) gerado dos JSON: as funções vêm da PRÓPRIA
    # ferramenta (Tools\Export-RelatorioTestes.ps1), extraídas pelo parser, sem executar o script
    $exp = Join-Path (Split-Path -Parent $validador) 'Export-RelatorioTestes.ps1'
    if (Microsoft.PowerShell.Management\Test-Path -LiteralPath $exp) {
        $tkE = $null; $erE = $null; $astE = [System.Management.Automation.Language.Parser]::ParseFile($exp, [ref]$tkE, [ref]$erE)
        foreach ($fnE in @($astE.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))) { . ([scriptblock]::Create($fnE.Extent.Text)) }
        $rel = @(Get-RelatoriosGate -Diretorio $Dir)
        $enc = New-Object Text.UTF8Encoding($false)
        [IO.File]::WriteAllText((Join-Path $Dir 'relatorio-nunit.xml'), (ConvertTo-RelatorioNUnit -Relatorios $rel -Nome 'teste'), $enc)
        [IO.File]::WriteAllText((Join-Path $Dir 'relatorio-junit.xml'), (ConvertTo-RelatorioJUnit -Relatorios $rel -Nome 'teste'), $enc)
    } }
function Invoke-GateCli { param([string]$Dir)
    $saida = & $exeAtual -NoProfile -ExecutionPolicy Bypass -File $validador -Diretorio $Dir -ScriptPrincipal $fakePs1 -Launcher $fakeBat -Contrato "$Dir.contrato.json" 2>&1
    [pscustomobject]@{ Codigo = $LASTEXITCODE; Texto = (@($saida) -join "`n") } }

$base = ConvertTo-JsonRel (New-RelatorioValido)
Test-Caso -Id 'R2.1' -Tipo Positivo 'Relatório íntegro (3 PASS, contadores coerentes, identidade e hash corretos) passa sem problemas' {
    $Script:ValidadorOk -and (@(Test-Rel $base).Count -eq 0) }

# Variantes negativas: (id, descrição, transformação do texto JSON, padrão esperado na explicação)
$Script:Negativas = @(
    @('R2.2',  'Contraditório do relatório de QA: Passou=0, Falhou=0, Total=67 com um caso FAIL (defeito da rc3)', { param($j) $o = $j | ConvertFrom-Json
        $o.Total = 67; $o.Passou = 0; $o.Falhou = 0; $o.Casos = @(for ($i = 1; $i -le 67; $i++) { [pscustomobject]@{ Suite = 'QA'; Id = "Q$i"; Tipo = 'Regressao'; Nome = "c$i"; Resultado = $(if ($i -eq 1) { 'FAIL' } else { 'PASS' }); Detalhe = '' } })
        $o | ConvertTo-Json -Depth 6 }, 'Passou+Falhou|falha oculta'),
    @('R2.3',  'FAIL oculto: contadores dizem 3 PASS / 0 FAIL, mas um caso é FAIL', { param($j) $o = $j | ConvertFrom-Json; $o.Casos[1].Resultado = 'FAIL'; $o | ConvertTo-Json -Depth 6 }, 'falha oculta'),
    @('R2.4',  'Lista truncada: Total=3, mas só 2 casos', { param($j) $o = $j | ConvertFrom-Json; $o.Casos = @($o.Casos | Select-Object -First 2); $o | ConvertTo-Json -Depth 6 }, 'lista truncada'),
    @('R2.5',  'Total divergente: Total=5 com 3 casos', { param($j) $j -replace '"Total":\s*3', '"Total":  5' }, 'Total=5'),
    @('R2.6',  'Contador ausente (sem Passou)', { param($j) $j -replace '"Passou":\s*3,\s*', '' }, "'Passou' ausente"),
    @('R2.7',  'Contador nulo (Falhou = null)', { param($j) $j -replace '"Falhou":\s*0', '"Falhou":  null' }, "'Falhou' nulo"),
    @('R2.8',  'Contador negativo (Falhou = -1, Passou = 4)', { param($j) $j -replace '"Falhou":\s*0', '"Falhou":  -1' -replace '"Passou":\s*3', '"Passou":  4' }, 'negativo'),
    @('R2.9',  'Contador fracionário (Total = 3.0)', { param($j) $j -replace '"Total":\s*3', '"Total":  3.0' }, 'não é inteiro'),
    @('R2.10', 'Contador em texto (Passou = "3")', { param($j) $j -replace '"Passou":\s*3', '"Passou":  "3"' }, 'é texto'),
    @('R2.11', 'Resultado inválido ("OK") e SKIP', { param($j) $o = $j | ConvertFrom-Json; $o.Casos[1].Resultado = 'OK'; $o.Casos[2].Resultado = 'SKIP'; $o | ConvertTo-Json -Depth 6 }, "(?s)(resultado desconhecido 'OK'.*SKIP não é aceito)|(SKIP não é aceito.*resultado desconhecido 'OK')"),
    @('R2.12', 'Identidade da suíte incorreta (relatório do Painel num arquivo da QA)', { param($j) $j -replace '"Suite":\s*"QA"', '"Suite":  "Painel"' }, "suíte registrada 'Painel', esperada 'QA'"),
    @('R2.13', 'Edição incorreta (Core num arquivo -ps51)', { param($j) $j -replace '"Edicao":\s*"Desktop"', '"Edicao":  "Core"' }, 'edição registrada'),
    @('R2.14', 'Hash de outro script', { param($j) $j -replace '"ScriptSha256":\s*"[0-9A-F]{64}"', ('"ScriptSha256":  "{0}"' -f ('A' * 64)) }, 'SHA-256 registrado'),
    @('R2.15', 'Id de caso repetido', { param($j) $j -replace '"Id":\s*"X2"', '"Id":  "X1"' }, 'Id de caso repetido'),
    @('R2.16', 'Caso de outra suíte dentro do relatório', { param($j) $o = $j | ConvertFrom-Json; $o.Casos[2].Suite = 'Painel'; $o | ConvertTo-Json -Depth 6 }, 'pertence à suíte')
)
foreach ($n in $Script:Negativas) {
    $Script:NegAtual = $n
    Test-Caso -Id $n[0] -Tipo Regressao ('Rejeitado: {0}' -f $n[1]) {
        if (-not $Script:ValidadorOk) { return $false }
        $j = & $Script:NegAtual[2] $base
        $prob = @(Test-Rel $j)
        if ($prob.Count -eq 0) { Write-Host '      nenhum problema apontado' -ForegroundColor Yellow; return $false }
        $txt = $prob -join ' | '
        if ($txt -notmatch $Script:NegAtual[3]) { Write-Host ("      explicação inesperada: {0}" -f $txt) -ForegroundColor Yellow; return $false }
        $true }
}

# Pela CLI (processo limpo, código de saída): conjunto íntegro passa; cada fixture negativa reprova com explicação
$okDir = Join-Path $dirR2 'integro'
if ($Script:ValidadorOk) { Set-ConjuntoValido -Dir $okDir }
$Script:CliOk = if ($Script:ValidadorOk) { Invoke-GateCli -Dir $okDir } else { $null }
Test-Caso -Id 'R2.17' -Tipo Positivo 'CLI: conjunto íntegro de relatórios do gate (todas as suítes de Get-SuitesGate x 2 edições) => código 0' {
    $Script:ValidadorOk -and ($Script:CliOk.Codigo -eq 0) -and ($Script:CliOk.Texto -match '0 com problema') }
$Script:FalhasCli = @()
if ($Script:ValidadorOk) {
    $k = 0
    foreach ($n in $Script:Negativas) {
        $k++; $d = Join-Path $dirR2 ('neg{0:00}' -f $k); Set-ConjuntoValido -Dir $d
        $alvo = Join-Path $d 'Invoke-TestesQA-ps51.json'
        $j = & $n[2] ([IO.File]::ReadAllText($alvo))
        Microsoft.PowerShell.Management\Set-Content -LiteralPath $alvo -Value $j -Encoding UTF8
        $r = Invoke-GateCli -Dir $d
        if ($r.Codigo -eq 0 -or $r.Texto -notmatch 'FAIL  \[RESULTADOS\] Invoke-TestesQA-ps51\.json') { $Script:FalhasCli += ('{0} (código {1})' -f $n[0], $r.Codigo) }
    }
    # extras só pela CLI: JSON inválido, raiz em lista, arquivo desconhecido, relatório do gate ausente
    $extras = [ordered]@{
        'json-invalido' = { param($d) Microsoft.PowerShell.Management\Set-Content -LiteralPath (Join-Path $d 'Invoke-TestesQA-ps51.json') -Value '{ "Suite": "QA", ' -Encoding UTF8 }
        'raiz-lista'    = { param($d) Microsoft.PowerShell.Management\Set-Content -LiteralPath (Join-Path $d 'Invoke-TestesQA-ps51.json') -Value '[1, 2, 3]' -Encoding UTF8 }
        'desconhecido'  = { param($d) Microsoft.PowerShell.Management\Set-Content -LiteralPath (Join-Path $d 'resultado-qualquer.json') -Value '{ "ok": true }' -Encoding UTF8 }
        'ausente'       = { param($d) Microsoft.PowerShell.Management\Remove-Item -LiteralPath (Join-Path $d 'Invoke-TestesAnaliseRc3-ps7.json') }
    }
    foreach ($e in $extras.Keys) {
        $d = Join-Path $dirR2 ('extra-{0}' -f $e); Set-ConjuntoValido -Dir $d; & $extras[$e] $d
        $r = Invoke-GateCli -Dir $d
        if ($r.Codigo -eq 0 -or $r.Texto -notmatch 'FAIL  \[RESULTADOS\]') { $Script:FalhasCli += ('{0} (código {1})' -f $e, $r.Codigo) }
    }
}
Test-Caso -Id 'R2.18' -Tipo Regressao 'CLI: cada uma das 15 fixtures negativas + JSON inválido, raiz em lista, arquivo desconhecido e relatório ausente => código diferente de 0 com "FAIL [RESULTADOS] <arquivo>"' {
    if ($Script:FalhasCli.Count) { Write-Host ('      aceitas indevidamente: {0}' -f ($Script:FalhasCli -join ', ')) -ForegroundColor Yellow }
    $Script:ValidadorOk -and ($Script:FalhasCli.Count -eq 0) }
Test-Caso -Id 'R2.19' -Tipo Contrato 'Política de SKIP explícita e contadores nunca convertidos: SKIP, null, ausente e texto não viram PASS nem zero' {
    if (-not $Script:ValidadorOk) { return $false }
    $o = $base | ConvertFrom-Json; $o.Casos[0].Resultado = 'SKIP'; $o.Passou = 2
    $dc = Get-DispensaContrato; $a = @(Test-RelatorioSuite -Relatorio $o -ExigirSemFalhas @dc) -join ' | '
    $o2 = $base | ConvertFrom-Json; $o2.Falhou = $null
    $b = @(Test-RelatorioSuite -Relatorio $o2) -join ' | '
    ($a -match 'SKIP não é aceito') -and ($a -match 'Total=3 diferente de Passou\+Falhou=2') -and ($b -match "'Falhou' nulo") -and ($b -notmatch 'Passou\+Falhou') }

# O GATE REAL (Tools\Test-Pacote.ps1 -VerificarResultados) numa cópia do pacote com
# relatórios sintéticos: íntegros => nenhuma falha em RESULTADOS; com o defeito
# da rc3 (Passou=0/Falhou=0/Total=67 e um FAIL) => código diferente de 0.
$Script:GateReal = $null
if ($Script:ValidadorOk) {
    $copia = Join-Path $dirR2 'pacote'
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $copia -Force | Out-Null
    foreach ($it in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $raizPacote -Force | Where-Object { $_.Name -ne 'Tests' })) {
        Microsoft.PowerShell.Management\Copy-Item -LiteralPath $it.FullName -Destination $copia -Recurse -Force }
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path (Join-Path $copia 'Tests') -Force | Out-Null
    foreach ($it in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $raizTestes -Force | Where-Object { $_.Name -notin @('Resultados', 'Transcricoes') })) {
        Microsoft.PowerShell.Management\Copy-Item -LiteralPath $it.FullName -Destination (Join-Path $copia 'Tests') -Recurse -Force }
    $resCopia = Join-Path $copia 'Tests\Resultados'
    # 7.6 — o gate compara o hash do CÓDIGO (entrada + módulo), não só o da entrada
    $Script:HashPs1Copia = Get-HashCodigo -Caminho (Join-Path $copia 'Manutencao-Windows.ps1')
    $Script:HashBatCopia = (Get-FileHash -LiteralPath (Join-Path $copia 'Manutencao-Windows.bat') -Algorithm SHA256).Hash
    $h1 = $Script:HashPs1; $h2 = $Script:HashBat; $Script:HashPs1 = $Script:HashPs1Copia; $Script:HashBat = $Script:HashBatCopia
    Set-ConjuntoValido -Dir $resCopia -ArquivoContrato (Join-Path $copia 'Tests\contrato-suites.json')
    $Script:HashPs1 = $h1; $Script:HashBat = $h2
    $tp = Join-Path $copia 'Tools\Test-Pacote.ps1'
    $o1 = @(& $exeAtual -NoProfile -ExecutionPolicy Bypass -File $tp -VerificarResultados 2>&1 | ForEach-Object { "$_" })
    $alvo = Join-Path $resCopia 'Invoke-TestesQA-ps51.json'
    $j = & $Script:Negativas[0][2] ([IO.File]::ReadAllText($alvo))
    Microsoft.PowerShell.Management\Set-Content -LiteralPath $alvo -Value $j -Encoding UTF8
    $o2 = @(& $exeAtual -NoProfile -ExecutionPolicy Bypass -File $tp -VerificarResultados 2>&1 | ForEach-Object { "$_" }); $c2 = $LASTEXITCODE
    $Script:GateReal = [pscustomobject]@{ FalhasIntegro = @($o1 | Where-Object { $_ -match '^FAIL  \[RESULTADOS\]' }).Count; ResumoIntegro = @($o1 | Where-Object { $_ -match 'RESULTADOS: \d+/\d+' }) -join ''
                                           CodigoDefeito = $c2; LinhaDefeito = @($o2 | Where-Object { $_ -match '^FAIL  \[RESULTADOS\] Invoke-TestesQA-ps51\.json' }) -join ' ' }
}
Test-Caso -Id 'R2.20' -Tipo Reproducao 'Gate real (Test-Pacote -VerificarResultados): relatórios íntegros => grupo RESULTADOS sem falhas; relatório contraditório da rc3 => código diferente de 0 e explicação' {
    if (-not $Script:GateReal) { return $false }
    if ($Script:GateReal.FalhasIntegro -ne 0 -or $Script:GateReal.CodigoDefeito -eq 0) { Write-Host ('      {0}' -f ($Script:GateReal | ConvertTo-Json -Compress)) -ForegroundColor Yellow }
    ($Script:GateReal.FalhasIntegro -eq 0) -and ($Script:GateReal.ResumoIntegro -match 'RESULTADOS: (\d+)/\1') -and ($Script:GateReal.CodigoDefeito -ne 0) -and
    ($Script:GateReal.LinhaDefeito -match 'Passou\+Falhou') -and ($Script:GateReal.LinhaDefeito -match 'falha oculta') }
}

# =============================================================================
# Auxiliares de tela (R3/R4)
$Script:FxR = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxR[$f.Nome] = $f }
function Get-TelaR { param([string]$Nome, [int]$L, [int]$A, $Identidade = 'fixtura', [switch]$SemAdm, [switch]$Degradado, [string]$Msg)
    Set-EstadoFixtura -Fixtura $Script:FxR[$Nome]
    if ($Identidade -ne 'fixtura') { $Script:Estado.Identidade = $Identidade }
    if ($SemAdm) { $Script:Ambiente.Administrador = $false }
    if ($Degradado) { $Script:Estado.ConfigDegradada = $true; $Script:Estado.DestrutivoBloqueado = $true }
    $menu = Get-ModeloMenuTecnico -Administrador ([bool]$Script:Ambiente.Administrador) -PermitirUEFI ([bool]$Script:Config.PermitirAtualizacaoCertificadosUEFI) -Simulacao ([bool]$Script:Estado.Simulacao) `
                                  -Autorizacao365 (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos365') -AutorizacaoManual (Get-DecisaoAutorizacaoExclusao -Politica 'Manual') -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio')
    Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu -Largura $L -Altura $A -Mensagem $Msg }
# 7.7 — a tela é verificada pelos OBJETOS (segmentos {T, C}, campos, palavras e pedaços dos segmentos): Tests\TelaObjetos.ps1
. (Join-Path $raizTestes 'TelaObjetos.ps1')
function Test-LarguraOk { param($Linhas, [int]$L) @(@($Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($L - 1) }).Count -eq 0 }
function Test-OpcoesR { param($Linhas) $op = @(Get-OpcoesMenuTela -Linhas $Linhas); foreach ($n in 0..14) { if (@($op | Where-Object Numero -eq $n).Count -lt 1) { return $false } }; return $true }
function Test-LinhaSegs { param($Linhas, [string[]]$Segmentos) @(@($Linhas) | Where-Object { Test-SequenciaIgual (Get-TextosSegmentos $_) $Segmentos }).Count }
function Get-IndiceSegs { param($Linhas, [string[]]$Segmentos) $ls = @($Linhas); for ($k = 0; $k -lt $ls.Count; $k++) { if (Test-SequenciaIgual (Get-TextosSegmentos $ls[$k]) $Segmentos) { return $k } }; return -1 }
# 7.3.1 — linha de campos do novo estilo ("PC: <computador> · Windows · privilégio"): a versão pode vir à direita na MESMA linha;
# compara-se o INÍCIO da linha, segmento a segmento
function Test-LinhaSegsPrefixo { param($Linhas, [string[]]$Segmentos) @(@($Linhas) | Where-Object { Test-SequenciaIgual @(Get-TextosSegmentos $_ | Select-Object -First $Segmentos.Count) $Segmentos }).Count }
function Get-IndiceSegsPrefixo { param($Linhas, [string[]]$Segmentos) $ls = @($Linhas); for ($k = 0; $k -lt $ls.Count; $k++) { if (Test-SequenciaIgual @(Get-TextosSegmentos $ls[$k] | Select-Object -First $Segmentos.Count) $Segmentos) { return $k } }; return -1 }
# identidade fictícia montada pelo construtor puro do script
function New-IdR { param([string]$Dominio = 'EMPRESA', [string]$Usuario = 'maria', [string]$Exec = 'EMPRESA\maria', [object]$Sessao = 2, [int]$Proto = 0, [string]$ErroWts, [string]$ErroTok, [switch]$Repr, [object]$SessaoResposta = $null)
    $wts = if ($null -ne $Sessao -and [int]$Sessao -gt 0) { [pscustomobject]@{ SessionId = $(if ($null -ne $SessaoResposta) { $SessaoResposta } else { [int]$Sessao }); Usuario = $Usuario; Dominio = $Dominio; Estacao = 'Console'; EstadoConexao = 0; Protocolo = $Proto; Erro = $(if ($ErroWts) { $ErroWts } else { $null }) } } else { $null }
    $tok = [pscustomobject]@{ Conta = $(if ($ErroTok) { $null } else { $Exec }); Sid = 'S-1-5-21-1-1-1-2001'; EhSistema = ($Exec -eq 'NT AUTHORITY\SYSTEM'); Representacao = [bool]$Repr; Erro = $(if ($ErroTok) { $ErroTok } else { $null }) }
    ConvertTo-IdentidadeSessao -SessionId $Sessao -Wts $wts -Token $tok -ColetadaEmSeg 1000 -ColetadaEmUtc $T0 }
function Get-Cab { param($Id, [bool]$Adm = $true, [int]$L = 100) $dest = New-Object System.Collections.ArrayList   # ($l colidiria com $L)
    $amb = [pscustomobject]@{ Computador = 'PC-EXEMPLO'; Geracao = 'Windows 11'; Build = 26100; Administrador = $Adm; SO = 'Windows 11 Pro' }
    $m = Get-ModeloCabecalho -AppNome 'Manutenção Windows Unificada' -Versao '7.4.0-rc4' -Ambiente $amb -Modo 'Interativo' -Interface 'Tecnico' -Identidade $Id
    Add-LinhasCabecalho -Destino $dest -Modelo $m -Largura $L
    , @($dest) }   # 7.7 — as LINHAS (objetos), não o texto

# =============================================================================
if (Test-Grupo 'R3') {
Write-Host ''; Write-Host '=== R3 — IDENTIDADE DA SESSÃO E DE EXECUÇÃO ===' -ForegroundColor Cyan
$Script:IdOk = (Test-FuncaoExiste 'ConvertTo-IdentidadeSessao') -and (Test-FuncaoExiste 'Get-ModeloIdentidade') -and (Test-FuncaoExiste 'Update-IdentidadeSessao')
# rc7 (contrato novo, proposta visual): o privilégio do token vai para a 2ª linha
# ("Windows 11 | PC-EXEMPLO | Administrador"); as linhas de identidade não o repetem.
Test-Caso -Id 'R3.1' -Tipo Regressao 'Conta LOCAL (autoridade = computador), mesma na sessão e na execução: uma linha de identidade; privilégio na linha do computador' {
    # 7.7 — sobre os OBJETOS: linhas comparadas segmento a segmento; nenhum segmento "Conta de execução" (7.10, F6: antes "Executando como")
    if (-not $Script:IdOk) { return $false }
    $t = Get-Cab (New-IdR -Dominio 'PC-EXEMPLO' -Usuario 'maria' -Exec 'PC-EXEMPLO\maria')
    # 7.8 — separador " · " da proposta HTML na linha do computador
    ((Test-LinhaSegs $t @(' ', 'Conta (sessão e execução): ', 'PC-EXEMPLO\maria')) -eq 1) -and ((Test-LinhaSegsPrefixo $t @(' ', 'PC: ', 'PC-EXEMPLO', ' · ', 'Windows 11', ' · ', 'Administrador')) -eq 1) -and (@(Find-SegmentoTela -Linhas $t -Padrao 'Conta de execução').Count -eq 0) }
Test-Caso -Id 'R3.2' -Tipo Regressao 'Conta de DOMÍNIO: EMPRESA\maria (domínio do usuário, não do computador)' {
    # 7.7 — sobre os OBJETOS
    if (-not $Script:IdOk) { return $false }
    $t = Get-Cab (New-IdR -Dominio 'EMPRESA' -Usuario 'maria' -Exec 'EMPRESA\maria')
    # 7.8 — separador " · " da proposta HTML
    ((Test-LinhaSegs $t @(' ', 'Conta (sessão e execução): ', 'EMPRESA\maria')) -eq 1) -and (Test-SegmentosConsecutivos -Linhas $t -A '·' -PadraoB '^Administrador$') -and (@(Find-SegmentoTela -Linhas $t -Padrao 'PC-EXEMPLO\\maria').Count -eq 0) }
Test-Caso -Id 'R3.3' -Tipo Regressao 'Entra ID: AzureAD\MariaSilva preservado como retornado' {
    # 7.7 — sobre os OBJETOS: a conta inteira (pedaços dos segmentos)
    if (-not $Script:IdOk) { return $false }
    Test-TextoEmPedacos -Linhas (Get-Cab (New-IdR -Dominio 'AzureAD' -Usuario 'MariaSilva' -Exec 'AzureAD\MariaSilva')) -Texto 'AzureAD\MariaSilva' }
Test-Caso -Id 'R3.4' -Tipo Regressao 'Conta Microsoft: o que o WTS retornar é exibido sem transformação (autoridade local ou MicrosoftAccount\e-mail)' {
    # 7.7 — sobre os OBJETOS: a conta inteira (pedaços dos segmentos)
    if (-not $Script:IdOk) { return $false }
    $a = Get-Cab (New-IdR -Dominio 'PC-EXEMPLO' -Usuario 'maria' -Exec 'PC-EXEMPLO\maria')
    $b = Get-Cab (New-IdR -Dominio 'MicrosoftAccount' -Usuario 'maria@outlook.com' -Exec 'MicrosoftAccount\maria@outlook.com')
    (Test-TextoEmPedacos -Linhas $a -Texto 'PC-EXEMPLO\maria') -and (Test-TextoEmPedacos -Linhas $b -Texto 'MicrosoftAccount\maria@outlook.com') }
Test-Caso -Id 'R3.5' -Tipo Regressao 'Administrador com a MESMA conta: compacto e o privilégio preservado (linha do computador); sem elevação aparece como "Sem elevação"' {
    # 7.7 — sobre os OBJETOS: linhas comparadas segmento a segmento
    if (-not $Script:IdOk) { return $false }
    $a = Get-Cab (New-IdR) -Adm $true; $b = Get-Cab (New-IdR) -Adm $false
    # 7.8 — separador " · " da proposta HTML
    ((Test-LinhaSegsPrefixo $a @(' ', 'PC: ', 'PC-EXEMPLO', ' · ', 'Windows 11', ' · ', 'Administrador')) -eq 1) -and ((Test-LinhaSegsPrefixo $b @(' ', 'PC: ', 'PC-EXEMPLO', ' · ', 'Windows 11', ' · ', 'Sem elevação')) -eq 1) -and
    ((Test-LinhaSegs $a @(' ', 'Conta (sessão e execução): ', 'EMPRESA\maria')) -eq 1) }
Test-Caso -Id 'R3.6' -Tipo Regressao 'RunAs com OUTRA conta: "Conta da sessão" e "Conta de execução" separados, logo abaixo da linha com o privilégio do processo' {
    # 7.7 — sobre os OBJETOS: posição das linhas (segmento a segmento)
    if (-not $Script:IdOk) { return $false }
    $t = Get-Cab (New-IdR -Exec 'EMPRESA\suporte.admin')
    # 7.8 — separador " · " da proposta HTML
    $iP = Get-IndiceSegsPrefixo $t @(' ', 'PC: ', 'PC-EXEMPLO', ' · ', 'Windows 11', ' · ', 'Administrador')   # 7.3.1 — linha de campos do novo estilo
    $iS = Get-IndiceSegs $t @(' ', 'Conta da sessão: ', 'EMPRESA\maria')
    $iE = Get-IndiceSegs $t @(' ', 'Conta de execução: ', 'EMPRESA\suporte.admin')
    ($iP -ge 0) -and ($iS -eq $iP + 1) -and ($iE -eq $iS + 1) }
# Coleta: RDP com várias sessões — só a sessão DO PROCESSO é consultada
Reset-Cenario; Clear-Chamadas
Set-Mock 'Get-SessionIdProcessoAtual' { Add-Chamada 'Identidade:SessionId'; 3 }
Set-Mock 'Read-SessaoWts' { param([int]$SessionId) Add-Chamada ('Identidade:WTS:{0}' -f $SessionId)
    $tab = @{ 1 = @('EMPRESA', 'console.user', 0); 2 = @('EMPRESA', 'joao', 2); 3 = @('EMPRESA', 'maria', 2) }
    $d = $tab[$SessionId]; [pscustomobject]@{ SessionId = $SessionId; Usuario = $d[1]; Dominio = $d[0]; Estacao = 'RDP-Tcp#7'; EstadoConexao = 0; Protocolo = $d[2]; Erro = $null } }
Set-Mock 'Read-IdentidadeTokenAtual' { Add-Chamada 'Identidade:Token'; [pscustomobject]@{ Conta = 'EMPRESA\maria'; Sid = 'S-1-5-21-1-1-1-2001'; EhSistema = $false; Representacao = $false; Erro = $null } }
$idRdp = if ($Script:IdOk) { Update-IdentidadeSessao } else { $null }
Test-Caso -Id 'R3.7' -Tipo Regressao 'RDP com várias sessões: consulta WTS SÓ da sessão do processo (3), nunca da 1 (console) nem da 2; conta = EMPRESA\maria, protocolo RDP' {
    $Script:IdOk -and ((Get-Chamadas 'Identidade:WTS:3') -eq 1) -and ((Get-Chamadas 'Identidade:WTS:1') -eq 0) -and ((Get-Chamadas 'Identidade:WTS:2') -eq 0) -and
    ($idRdp.Sessao.Conta -eq 'EMPRESA\maria') -and ($idRdp.Sessao.Protocolo -eq 'RDP') -and ($idRdp.Mesma -eq $true) }
Reset-Cenario; Clear-Chamadas
Set-Mock 'Get-SessionIdProcessoAtual' { Add-Chamada 'Identidade:SessionId'; 0 }
Set-Mock 'Read-IdentidadeTokenAtual' { Add-Chamada 'Identidade:Token'; [pscustomobject]@{ Conta = 'NT AUTHORITY\SYSTEM'; Sid = 'S-1-5-18'; EhSistema = $true; Representacao = $false; Erro = $null } }
$idSys = if ($Script:IdOk) { Update-IdentidadeSessao } else { $null }
Test-Caso -Id 'R3.8' -Tipo Regressao 'SYSTEM na sessão 0: WTS NÃO consultado; "Sessão interativa: não disponível" + "Conta de execução: NT AUTHORITY\SYSTEM | Administrador"' {
    # 7.7 — sobre os OBJETOS: campos e a sequência de palavras "PC-EXEMPLO | Administrador"
    if (-not $Script:IdOk) { return $false }
    $c = Get-Cab $idSys
    ((Get-Chamadas 'Identidade:WTS:*') -eq 0) -and (Test-CampoTela $c 'Sessão interativa:' 'não disponível') -and (Test-CampoTela $c 'Conta de execução:' 'NT AUTHORITY\SYSTEM') -and ((Find-SequenciaPalavras (Get-PalavrasTela $c) 'PC: PC-EXEMPLO · Windows 11 · Administrador') -ge 1) }   # 7.8 — separador " · "; 7.3.1 — "PC: <computador>" abre a linha de campos
Test-Caso -Id 'R3.9' -Tipo Regressao 'Tarefa sem usuário interativo: sessão 0 com conta de serviço, ou sessão sem usuário conectado => "não disponível" (nada inventado)' {
    # 7.7 — sobre os OBJETOS (campos) e o modelo da identidade
    if (-not $Script:IdOk) { return $false }
    $a = Get-Cab (New-IdR -Sessao 0 -Exec 'EMPRESA\svc.tarefa')
    $b = New-IdR -Usuario '' -Exec 'EMPRESA\svc.tarefa'
    (Test-CampoTela $a 'Sessão interativa:' 'não disponível') -and (Test-CampoTela $a 'Conta de execução:' 'EMPRESA\svc.tarefa') -and ($b.Sessao.Status -eq 'NaoDisponivel') }
Test-Caso -Id 'R3.10' -Tipo Regressao 'Falha de consulta: WTS com erro, sessão desconhecida ou token com erro => "Não identificado"; nada vem das variáveis de ambiente' {
    # 7.7 — sobre os OBJETOS: campos e nenhum segmento com o nome do ambiente
    if (-not $Script:IdOk) { return $false }
    $a = Get-Cab (New-IdR -ErroWts 'WTSUserName: erro 5')
    $b = Get-Cab (ConvertTo-IdentidadeSessao -SessionId $null -Wts $null -Token ([pscustomobject]@{ Conta = 'EMPRESA\maria'; Sid = 'S-1'; EhSistema = $false; Representacao = $false; Erro = $null }))
    $c = Get-Cab (New-IdR -ErroTok 'acesso negado')
    $amb = @($env:USERNAME, $env:USERDOMAIN) | Where-Object { $_ -and $_.Length -ge 3 }
    (Test-CampoTela $a 'Conta da sessão:' 'Não identificado') -and (Test-CampoTela $b 'Conta da sessão:' 'Não identificado') -and (Test-CampoTela $c 'Conta de execução:' 'Não identificado') -and
    (@($amb | Where-Object { $nm = $_; @(@($a) + @($b) + @($c) | Where-Object { @(Find-SegmentoTela -Linhas @(, $_) -Padrao ('(?i)' + [regex]::Escape($nm))).Count }).Count }).Count -eq 0) }
Test-Caso -Id 'R3.11' -Tipo Regressao 'Resposta WTS de OUTRA sessão é descartada (não mistura identidades)' {
    if (-not $Script:IdOk) { return $false }
    $i = New-IdR -Sessao 2 -SessaoResposta 5
    ($i.Sessao.Status -eq 'Falha') -and ($null -eq $i.Sessao.Conta) -and ("$($i.Sessao.Motivo)" -match 'outra sessão') }
Test-Caso -Id 'R3.12' -Tipo Regressao 'Nomes/domínios longos: 40, 80 e 120 colunas sem passar da largura e com a conta INTEIRA (quebrada, nunca cortada)' {
    # 7.7 — sobre os OBJETOS: largura por segmento e a conta em PEDAÇOS consecutivos dos segmentos
    if (-not $Script:IdOk) { return $false }
    $longa = 'CONTOSO-CORPORATE-EMEA\maria.fernanda.de.albuquerque.silva.administradora.regional'
    $ok = $true
    foreach ($w in 40, 80, 120) {
        $t = Get-Cab (New-IdR -Dominio 'CONTOSO-CORPORATE-EMEA' -Usuario 'maria.fernanda.de.albuquerque.silva.administradora.regional' -Exec 'CONTOSO-CORPORATE-EMEA\suporte.nivel3.administrador.de.estacoes') -L $w
        if (-not (Test-LarguraOk $t $w) -or -not (Test-TextoEmPedacos -Linhas $t -Texto $longa) -or -not (Test-TextoEmPedacos -Linhas $t -Texto 'suporte.nivel3.administrador.de.estacoes')) { $ok = $false; Write-Host "      $w" -ForegroundColor Yellow }
    }
    $ok }
Test-Caso -Id 'R3.13' -Tipo Regressao 'Unicode: acentos e CJK (largura dupla) — nenhuma linha passa da largura de EXIBIÇÃO; texto preservado' {
    # 7.7 — sobre os OBJETOS: largura de exibição por segmento e o texto em pedaços dos segmentos
    if (-not $Script:IdOk -or -not (Test-FuncaoExiste 'Get-LarguraExibicao')) { return $false }
    $ok = $true
    foreach ($w in 30, 40, 80) {
        $t = Get-Cab (New-IdR -Dominio 'AzureAD' -Usuario '山田太郎山田太郎山田太郎' -Exec 'EMPRESA\joão.conceição.araújo') -L $w
        if (-not (Test-LarguraOk $t $w) -or -not (Test-TextoEmPedacos -Linhas $t -Texto '山田太郎山田太郎山田太郎') -or -not (Test-TextoEmPedacos -Linhas $t -Texto 'joão.conceição.araújo')) { $ok = $false; Write-Host "      $w" -ForegroundColor Yellow }
    }
    $ok -and ((Get-LarguraExibicao '山田') -eq 4) -and ((Get-LarguraExibicao 'joão') -eq 4) }
Test-Caso -Id 'R3.14' -Tipo Regressao 'Representação (token da thread): marcada e nunca compactada como "mesma conta"' {
    # 7.7 — sobre os OBJETOS: campos (palavras do valor)
    if (-not $Script:IdOk) { return $false }
    $c = Get-Cab (New-IdR -Repr)
    (Test-CampoTela $c 'Conta de execução:' 'EMPRESA\maria (representação)') -and (Test-CampoTela $c 'Conta da sessão:' 'EMPRESA\maria') }
# Cache, atualização explícita e não-mistura
Reset-Cenario; Clear-Chamadas
Set-EstadoFixtura -Fixtura $Script:FxR['TodosConformes']
$Script:SessaoSim = 3; $Script:FalharWts = $false
Set-Mock 'Get-SessionIdProcessoAtual' { Add-Chamada 'Identidade:SessionId'; $Script:SessaoSim }
Set-Mock 'Read-SessaoWts' { param([int]$SessionId) Add-Chamada ('Identidade:WTS:{0}' -f $SessionId)
    if ($Script:FalharWts) { return [pscustomobject]@{ SessionId = $SessionId; Usuario = $null; Dominio = $null; Estacao = $null; EstadoConexao = $null; Protocolo = $null; Erro = 'WTSUserName: erro 5' } }
    [pscustomobject]@{ SessionId = $SessionId; Usuario = 'maria'; Dominio = 'EMPRESA'; Estacao = 'RDP-Tcp#1'; EstadoConexao = 0; Protocolo = 2; Erro = $null } }
Set-Mock 'Read-IdentidadeTokenAtual' { Add-Chamada 'Identidade:Token'; [pscustomobject]@{ Conta = 'EMPRESA\maria'; Sid = 'S-1-5-21-1-1-1-2001'; EhSistema = $false; Representacao = $false; Erro = $null } }
Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 30 } }
$Script:Silencioso = $false
$Script:CacheRes = @{}
if ($Script:IdOk) {
    $null = Update-IdentidadeSessao
    $Script:CacheRes.Antes = Get-Chamadas 'Identidade:*'
    $null = & { for ($k = 0; $k -lt 5; $k++) { Show-TelaPrincipal } } 6> $null   # 7.7 — saída descartada (o caso conta consultas)
    $Script:CacheRes.Redesenhos = (Get-Chamadas 'Identidade:*') - $Script:CacheRes.Antes
    $Script:FalharWts = $true; $Script:SessaoSim = 4
    $null = Update-IdentidadeSessao
    $Script:CacheRes.Depois = $Script:UltimaTela   # 7.7 — a TELA (objeto), não o texto
    $null = & { Show-TelaPrincipal } 6> $null
    $Script:CacheRes.Tela = $Script:UltimaTela
}
$Script:Silencioso = $true
Test-Caso -Id 'R3.15' -Tipo Regressao 'Cache: 5 redesenhos da tela principal => ZERO consultas de identidade (WTS/token)' { $Script:IdOk -and ($Script:CacheRes.Redesenhos -eq 0) }
Test-Caso -Id 'R3.16' -Tipo Regressao 'Atualização explícita que falha NÃO reaproveita a conta anterior (sessão 4, WTS com erro => "Não identificado", nunca EMPRESA\maria da coleta anterior)' {
    $Script:IdOk -and (Test-CampoTela $Script:CacheRes.Tela.Linhas 'Conta da sessão:' 'Não identificado') -and (Test-CampoTela $Script:CacheRes.Tela.Linhas 'Conta de execução:' 'EMPRESA\maria') -and   # 7.7 — campos da tela (objetos)
    ($Script:Estado.Identidade.SessionIdProcesso -eq 4) }

# Silencioso: nem coleta nem cabeçalho
Reset-Cenario; Clear-Chamadas
Set-EstadoFixtura -Fixtura $Script:FxR['ExecucaoOutraConta']
Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 30 } }
$Script:Silencioso = $true
$saidaSil = @(Get-RegistrosConsole -ManterSilencioso { Show-TelaPrincipal })   # 7.7 — REGISTROS de console (um objeto por Write-Host)
$Script:InitRes = @{}
foreach ($sil in $true, $false) {
    Reset-Cenario; Clear-Chamadas
    foreach ($n in 'Import-AppConfig') { Set-Mock $n { param($Caminho) [pscustomobject]@{ Config = (Get-DefaultConfig); Origem = 'teste'; Erros = @(); Avisos = @(); Explicito = $false } } }
    Set-Mock 'Get-SystemInformation' { [pscustomobject]@{ Computador = 'PC-TESTE'; Suportado = $true; Administrador = $true; Build = 26100; Geracao = 'Windows 11' } }
    Set-Mock 'Test-ConfigCoerencia' { param($Config, $Ambiente) [pscustomobject]@{ Erros = @(); Avisos = @() } }
    Set-Mock 'Start-Logging' { param($Config, $Ambiente) }
    Set-Mock 'Test-AssinaturaScript' { $true }
    Set-Mock 'Initialize-RaizesTemporarias' { param($Config) }
    # 7.5 — a inicialização interativa lê a paleta EFETIVA do console (Initialize-TemaCores ->
    # Read-PaletaConsole, leitura com P/Invoke); sem NO_COLOR no ambiente ela seria chamada de verdade
    Set-Mock 'Read-PaletaConsole' { $null }
    # (DiasInatividade não é tocado: a variável herda o [ValidateRange] do parâmetro do script importado)
    $Silencioso = $sil; $Modo = 'Interativo'; $ConfigPath = $null; $Simular = $false
    try { $null = Initialize-Application } catch { $Script:InitRes["erro$sil"] = $_.Exception.Message }
    $Script:InitRes["$sil"] = Get-Chamadas 'Identidade:*'
}
$Silencioso = $true; $Script:Silencioso = $true
Test-Caso -Id 'R3.17' -Tipo Regressao 'Modo silencioso: nenhuma linha de cabeçalho/identidade é impressa e a identidade nem é coletada na inicialização (interativo: coletada)' {
    if (-not $Script:IdOk) { return $false }
    if ($Script:InitRes.Keys -match 'erro') { Write-Host ('      {0}' -f (($Script:InitRes.GetEnumerator() | Where-Object Key -match 'erro' | ForEach-Object Value) -join '; ')) -ForegroundColor Yellow }
    (@(Find-RegistroConsole -Registros $saidaSil -Padrao '(?i)Conta \(sessão|Conta da sessão|Conta de execução|Sessão interativa|MANUTENÇÃO WINDOWS').Count -eq 0) -and ((Find-SequenciaRegistros -Registros $saidaSil -Textos @('[13]', ' ', 'Perfis SEM BACKUP — seleção')) -ge 0) -and   # 7.9 — rótulo da 13 (seleção sem backup)
    ($Script:InitRes['True'] -eq 0) -and ($Script:InitRes['False'] -ge 2) }

# Identidade exibida nunca substitui token/SID nas autorizações
Test-Caso -Id 'R3.18' -Tipo Contrato 'Autorizações continuam no token/SID: só funções de coleta/exibição leem $Script:Estado.Identidade (7.3.7+: também Start-DiagnosticoEquipamento, aceita só pela forma — repasse a Get-ModeloEquipamento -Identidade; 8.0.0+: Start-AnaliseProblemas e Start-ProgramasInicializacao, idem — repasse a Get-SidContaSessao -Identidade, a conta cujas configurações são lidas); [ATUAL] segue $Script:Ambiente.UsuarioSID' {
    if (-not $Script:IdOk) { return $false }
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $tk = $null; $er = $null; $ast = (Get-AstCodigo -Caminho $ScriptPath)
    # 7.8 — New-SnapshotExecucao só EXIBE as contas da sessão/execução no relatório final (nenhuma autorização a usa)
    $permitidas = @('Update-IdentidadeSessao', 'Get-ModeloCabecalhoAtual', 'Show-DetalhesDiagnostico', 'Initialize-Application', 'New-SnapshotExecucao')
    $leitoras = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.MemberExpressionAst] -and "$($n.Member)" -eq 'Identidade' -and $n.Expression.Extent.Text -match '^\$Script:Estado$' }, $true) | ForEach-Object {
        $p = $_.Parent; while ($p -and $p -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $p = $p.Parent }; if ($p) { $p.Name } else { '<topo>' } } | Sort-Object -Unique)
    # 7.3.7+: Start-DiagnosticoEquipamento (opção 7, somente leitura) só REPASSA a identidade ao modelo PURO da tela
    # (Get-ModeloEquipamento -Identidade: "conta da sessão x conta de execução" é só exibição; nenhuma autorização a usa).
    # 8.0.0+: Start-AnaliseProblemas (opção 17) e Start-ProgramasInicializacao (opção 18), somente leitura, só REPASSAM a
    # identidade a Get-SidContaSessao -Identidade: o SID da conta da SESSÃO diz de qual usuário ler as configurações
    # (privacidade de câmera e microfone; Run do usuário) — coleta, nenhuma autorização a usa.
    # Aceitas pela FORMA, não pelo nome: cada leitura tem de ser o argumento de -Identidade numa chamada à função indicada
    $repasses = @(
        [pscustomobject]@{ Funcao = 'Start-DiagnosticoEquipamento'; Destino = 'Get-ModeloEquipamento'; Desde = '7.3.7-diagnosticos-leitura' }
        [pscustomobject]@{ Funcao = 'Start-AnaliseProblemas'; Destino = 'Get-SidContaSessao'; Desde = '8.0.0-analista-suporte' }
        [pscustomobject]@{ Funcao = 'Start-ProgramasInicializacao'; Destino = 'Get-SidContaSessao'; Desde = '8.0.0-analista-suporte' })
    foreach ($rp in $repasses) {
        if (-not ($leitoras -contains $rp.Funcao -and (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id $rp.Desde))) { continue }
        $fd = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $rp.Funcao }, $true)
        $soRepasse = $true
        foreach ($li in @($fd.FindAll({ param($n) $n -is [System.Management.Automation.Language.MemberExpressionAst] -and "$($n.Member)" -eq 'Identidade' -and $n.Expression.Extent.Text -match '^\$Script:Estado$' }, $true))) {
            $c = $li.Parent; $els = @(if ($c -is [System.Management.Automation.Language.CommandAst]) { $c.CommandElements })
            $i = [Array]::IndexOf($els, $li)
            if (-not ($c -is [System.Management.Automation.Language.CommandAst] -and $c.GetCommandName() -ceq $rp.Destino -and $i -gt 0 -and
                      $els[$i - 1] -is [System.Management.Automation.Language.CommandParameterAst] -and $els[$i - 1].ParameterName -ceq 'Identidade')) { $soRepasse = $false }
        }
        if ($soRepasse) { $permitidas += $rp.Funcao } else { Write-Host ('      {0} lê a identidade fora do repasse a {1} -Identidade' -f $rp.Funcao, $rp.Destino) -ForegroundColor Yellow }
    }
    $fora = @($leitoras | Where-Object { $permitidas -notcontains $_ })
    if ($fora.Count) { Write-Host ('      leitura fora da exibição: {0}' -f ($fora -join ', ')) -ForegroundColor Yellow }
    Reset-Cenario
    $Script:Ambiente.UsuarioSID = 'S-1-5-21-1-1-1-7777'
    $Script:Estado.Identidade = New-IdR -Exec 'EMPRESA\outra'   # SID de exibição S-1-5-21-1-1-1-2001
    Set-EvidenciaTemporalTeste -Utc $T0
    $perfilDo = { param($sid) [pscustomobject]@{ SID = $sid; LocalPath = (Join-Path $Script:RaizPerfis 'x'); Loaded = $false; Special = $false; LastUseTime = $T0.AddDays(-400) } }
    $adm = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
    $uso = Get-UsoFicticio 400
    $contas = @{ 'S-1-5-21-1-1-1-7777' = [pscustomobject]@{ Nome = 'executor'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-400) }
                 'S-1-5-21-1-1-1-2001' = [pscustomobject]@{ Nome = 'outra'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-400) } }
    $cod = { param($sid) @(Get-CodigosMotivo (Test-ProtectedUser -Perfil (& $perfilDo $sid) -Admins $adm -ContasLocais $contas -MachineSid 'S-1-5-21-1-1-1' -Uso $uso -Dias 365 -Politica 'Manual' -Dependencias (New-DepsCompletas))) }
    ($fora.Count -eq 0) -and ((& $cod 'S-1-5-21-1-1-1-7777') -contains 'ATUAL') -and ((& $cod 'S-1-5-21-1-1-1-2001') -notcontains 'ATUAL') }

# Coleta REAL (somente leitura, sessão do PRÓPRIO processo): prova que a P/Invoke funciona e libera os buffers sem erro
Reset-Cenario; Clear-Chamadas
$Script:Real = $null
if ($Script:IdOk) {
    foreach ($n in 'Get-SessionIdProcessoAtual', 'Read-SessaoWts', 'Read-IdentidadeTokenAtual') { Use-Original $n }
    try { $Script:Real = Update-IdentidadeSessao } catch { $Script:Real = "exceção: $($_.Exception.Message)" }
}
Test-Caso -Id 'R3.19' -Tipo Contrato 'Coleta real (só a sessão deste processo, sem expor nomes no relatório): sessão verificada ou "não disponível", execução verificada, sem exceção' {
    if (-not $Script:IdOk -or $Script:Real -is [string] -or -not $Script:Real) { if ($Script:Real -is [string]) { Write-Host "      $Script:Real" -ForegroundColor Yellow }; return $false }
    Write-Host ('      sessão {0} (id {1}); execução {2}; mesma conta: {3}' -f $Script:Real.Sessao.Status, $Script:Real.SessionIdProcesso, $Script:Real.Execucao.Status, $Script:Real.Mesma) -ForegroundColor DarkGray
    ($Script:Real.Execucao.Status -eq 'Verificada') -and ($Script:Real.Sessao.Status -in @('Verificada', 'NaoDisponivel')) -and ($null -ne $Script:Real.SessionIdProcesso) }
}

# =============================================================================
if (Test-Grupo 'R4') {
Write-Host ''; Write-Host '=== R4 — TELA INICIAL ===' -ForegroundColor Cyan
Reset-Cenario
# 7.3.5 — contrato POR RELEASE: o título da seção de segurança passa a "Segurança do sistema" (proposta visual do cabeçalho)
$Script:TituloSegR = if (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.5-cabecalho-proposta') { '--- SEGURANÇA DO SISTEMA ---' } else { '--- SEGURANÇA DO DISPOSITIVO ---' }
Test-Caso -Id 'R4.1' -Tipo Regressao 'Ordem dos blocos (80/100/120): título/versão -> computador/sistema -> identidade/privilégio -> segurança -> menu' {
    # 7.7 — sobre os OBJETOS: cada bloco reconhecido pelos SEGMENTOS da linha, na ordem
    $ok = $true
    foreach ($w in 80, 100, 120) {
        $ls = @((Get-TelaR 'ExecucaoOutraConta' $w 40).Linhas)
        $i = { param($cond) for ($k = 0; $k -lt $ls.Count; $k++) { $u = @(Get-TextosSegmentosUteis $ls[$k]); if (& $cond $u) { return $k } }; return 999 }
        # rc7: "v<versão> • Interface técnica" na 1ª linha; "Windows | computador | privilégio" na 2ª
        # 7.5: título "Manutenção Windows 7.5" e "(+N: ver 7)" no IP
        # 7.3.1 — estilo do painel de referência: faixa da moldura (título) -> "PC: <computador> · Windows · IP · privilégio" (a versão
        # completa à direita ou na linha seguinte) -> identidade -> "--- SEGURANÇA DO DISPOSITIVO ---" -> "[ 1] Manutenção rápida"
        $seq = @((& $i { param($u) ($u.Count -eq 1) -and ($u[0] -cmatch '^MANUTENÇÃO WINDOWS  \|  PAINEL TÉCNICO$') }),
                 (& $i { param($u) ($u.Count -ge 5) -and ($u[0] -ceq 'PC:') -and ($u[1] -ceq 'PC-EXEMPLO') -and ($u -ccontains 'Administrador') }),
                 (& $i { param($u) ($u.Count -ge 1) -and ($u[0] -ceq 'Conta da sessão:') }),
                 (& $i { param($u) ($u.Count -ge 1) -and ($u[0] -ceq 'Conta de execução:') }),
                 (& $i { param($u) ($u.Count -ge 1) -and ($u[0] -ceq $Script:TituloSegR) }),   # 7.8 — título da proposta HTML; 7.3.1 — seção
                 (& $i { param($u) ($u.Count -ge 2) -and ($u[0] -ceq '[ 1]') -and ($u[1] -cmatch '^Manutenção') }))
        for ($k = 1; $k -lt $seq.Count; $k++) { if ($seq[$k] -le $seq[$k - 1] -or $seq[$k] -eq 999) { $ok = $false } }
        if (-not $ok) { Write-Host ("      {0}: {1}" -f $w, ($seq -join ',')) -ForegroundColor Yellow }
    }
    $ok }
Test-Caso -Id 'R4.2' -Tipo Regressao 'Peso reduzido: build e caminho do log fora da tela principal; ambos (e o sistema completo) nos detalhes' {
    # 7.7 — sobre os OBJETOS: segmentos da tela e dos detalhes (o caminho em pedaços, pode quebrar)
    $t = Get-TelaR 'TodosConformes' 100 40
    $d = New-Object System.Collections.ArrayList
    Add-LinhasDetalhes -Destino $d -Seguranca $Script:Estado.Seguranca -Painel (Get-ModeloPainelAtual) -Tentativa $null -SolicitacaoUEFI $null -LogCompleto $Script:FixturaLog -Largura 100 -Identidade $Script:Estado.Identidade -Sistema (Get-ModeloCabecalhoAtual).Sistema
    (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao 'build 26100').Count -eq 0) -and -not (Test-TextoEmPedacos -Linhas $t.Linhas -Texto $Script:FixturaLog) -and
    (@(Find-SegmentoTela -Linhas $d -Padrao 'build 26100').Count -ge 1) -and (Test-TextoEmPedacos -Linhas $d -Texto $Script:FixturaLog) -and (@(Find-SegmentoTela -Linhas $d -Padrao 'Conta de execução').Count -ge 1) }
Test-Caso -Id 'R4.3' -Tipo Regressao 'Resumo de segurança: TPM, Secure Boot e UEFI com horário de coleta, validade e status textual; falha/ausência nunca vira "pronto"/"Ativado"' {
    # 7.7 — sobre os OBJETOS: linhas do painel (marcador + item pelos segmentos) e os segmentos de cada uma
    # 7.8 — ordem da proposta HTML: item, depois o marcador
    $seg = { param($Nome) $tt = Get-TelaR $Nome 100 40; @(@($tt.Linhas) | Where-Object { $u = @(Get-TextosSegmentosUteis $_); ($u.Count -ge 2) -and ($u[0] -cmatch '^(TPM|Secure Boot|Certificados UEFI)(\s|$)') -and ($u[1] -match '^\[[^\]]+\]$') }) }
    $tem = { param($linhas, $re) @(@($linhas) | Where-Object { @(Find-SegmentoTela -Linhas @(, $_) -Padrao $re).Count }).Count }
    $a = Get-TelaR 'TodosConformes' 100 40
    $b = & $seg 'AcessoNegado'; $c = & $seg 'CacheAusente'; $f = & $seg 'FalhaAtualizacao'
    $fTela = Get-TelaR 'FalhaAtualizacao' 100 40
    # rc7: formato da proposta visual — consulta recente só com a hora ("Última consulta: 14:05 • há 3 min; válida até 14:35")
    # 7.8 — proposta HTML: "Consulta às 14:05 · há 3 min · válida até 14:35 · somente leitura" (a validade continua)
    (@(Find-SegmentoTela -Linhas $a.Linhas -Padrao 'Consulta às \d\d:\d\d · há 3 min · válida até \d\d:\d\d').Count -ge 1) -and
    (@(Find-SegmentoTela -Linhas $a.Linhas -Texto 'TPM 2.0').Count -ge 1) -and (@(Find-SegmentoTela -Linhas $a.Linhas -Texto 'Secure Boot').Count -ge 1) -and (@(Find-SegmentoTela -Linhas $a.Linhas -Texto 'Certificados UEFI').Count -ge 1) -and
    ($b.Count -eq 3) -and ((& $tem $b '(?i)pronto para uso|Ativado|\[OK\]') -eq 0) -and ((& $tem $b '\[SEM DADO\]') -eq 3) -and
    ($c.Count -eq 3) -and ((& $tem $c '(?i)pronto para uso|Ativado|\[OK\]') -eq 0) -and ((& $tem $c '(?i)Não consultado') -eq 3) -and
    (@(Find-SegmentoTela -Linhas $fTela.Linhas -Padrao 'FALHOU').Count -ge 1) -and ($f.Count -eq 3) -and ((& $tem $f '\[OK\]') -eq 0) -and ((& $tem $f '\[ANTERIOR\]') -eq 3) }
Test-Caso -Id 'R4.4' -Tipo Regressao 'Todos os cenários x 80/100/120 x alturas 20/24/30/40: sem passar da largura, opções 0–14, identidade presente, alertas e bloqueios presentes' {
    # 7.7 — sobre os OBJETOS: largura por segmento, opções pela estrutura, contas em pedaços, rótulos por palavras, marcadores por segmento
    $ok = $true; $falhas = @()
    foreach ($n in $Script:FxR.Keys) { foreach ($w in 80, 100, 120) { foreach ($h in 20, 24, 30, 40) {
        $tela = Get-TelaR $n $w $h -SemAdm:($n -eq 'AcessoNegado'); $ls = @($tela.Linhas); $p = @(Get-PalavrasTela $ls)
        # identidade do PRÓPRIO cenário: conta da sessão e de execução inteiras (podem estar quebradas entre linhas)
        $idF = $Script:FxR[$n].Identidade
        $antes = { param($a, $b) $pa = @(Get-PosicoesSequenciaPalavras -Palavras $p -Texto $a -IgnorarDoisPontos); $pb = @(Get-PosicoesSequenciaPalavras -Palavras $p -Texto $b -IgnorarDoisPontos); ($pa.Count -ge 1) -and ($pb.Count -ge 1) -and ($pa[0] -lt $pb[-1]) }
        $rot = if ($idF.Mesma) { (Find-SequenciaPalavras -Palavras $p -Texto 'Conta (sessão e execução)' -IgnorarDoisPontos) -ge 1 } elseif ($idF.Sessao.Status -eq 'NaoDisponivel') { & $antes 'Sessão interativa' 'Conta de execução' } else { & $antes 'Conta da sessão' 'Conta de execução' }   # rc6: cenário SYSTEM/sessão 0
        $contaOk = { param($c) if (-not "$c".Trim()) { return $true }; Test-TextoEmPedacos -Linhas $ls -Texto "$c" }   # conta ausente (sessão 0): nada a procurar, como antes
        $idOk = (& $contaOk $idF.Sessao.Conta) -and (& $contaOk $idF.Execucao.Conta) -and $rot
        # 7.10 (F6) — bloqueio da remoção nas opções 5/13: "[SÓ AVALIAÇÃO]" (ou "[SEM ACESSO]" sem elevação); a 12 continua "[BLOQUEADO]"
        $alerta = (-not $Script:Estado.Simulacao -or @(Find-SegmentoTela -Linhas $ls -Padrao '\[SIMULADO\]').Count) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '\[(BLOQUEADO|SÓ AVALIAÇÃO|SEM ACESSO)\]').Count -ge 1)
        $cabe = ($tela.Excede -eq $true) -or (($ls.Count + 1) -le $h)
        if (-not (Test-LarguraOk $ls $w) -or -not (Test-OpcoesR $ls) -or -not $idOk -or -not $alerta -or -not $cabe) { $ok = $false; $falhas += "$n ${w}x$h" }
    } } }
    if ($falhas) { Write-Host ('      {0}' -f (($falhas | Select-Object -First 5) -join ' | ')) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'R4.5' -Tipo Regressao 'Modo compacto (80x16, degradado, simulado, sem elevação): identidade, alertas, bloqueios e todas as opções continuam; aviso de altura com alternativa de navegação' {
    # 7.7 — sobre os OBJETOS: nível/Excede da tela, segmentos e palavras (o aviso quebra entre linhas)
    Reset-Cenario
    $tela = Get-TelaR 'ModoSimulacao' 80 16 -SemAdm -Degradado; $ls = @($tela.Linhas); $p = @(Get-PalavrasTela $ls)
    # 7.3.1 — nível máximo 8 (a moldura do novo estilo ganhou o nível 4)
    ($tela.Nivel -eq 8) -and ((Find-SequenciaPalavras -Palavras $p -Texto 'Conta (sessão e execução)' -IgnorarDoisPontos) -ge 1) -and (@(Find-SegmentoTela -Linhas $ls -Texto 'Sem elevação').Count -ge 1) -and
    (@(Find-SegmentoTela -Linhas $ls -Padrao '\[SIMULADO\]').Count -ge 1) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '(?i)Configuração inválida').Count -ge 1) -and
    (@(Find-SegmentoTela -Linhas $ls -Padrao '\[(BLOQUEADO|SÓ AVALIAÇÃO|SEM ACESSO)\]').Count -ge 1) -and (Test-OpcoesR $ls) -and ($tela.Excede -eq $true) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '(?i)role para cima').Count -ge 1) -and
    (@(Find-SegmentoTela -Linhas $ls -Padrao '(?i)amplie para \d+ linhas').Count -ge 1) }
Test-Caso -Id 'R4.6' -Tipo Regressao 'Identidade longa e Unicode na tela INTEIRA (40/80/120): largura de exibição respeitada e contas completas' {
    # 7.7 — sobre os OBJETOS: largura de exibição por segmento e contas em pedaços dos segmentos
    $id = New-IdR -Dominio 'CONTOSO-CORPORATE-EMEA' -Usuario '山田太郎.maria.fernanda.de.albuquerque' -Exec 'CONTOSO-CORPORATE-EMEA\suporte.nivel3.joão.conceição'
    $ok = $true
    foreach ($w in 40, 80, 120) {
        $ls = @((Get-TelaR 'TodosConformes' $w 60 -Identidade $id).Linhas)
        if (-not (Test-LarguraOk $ls $w) -or -not (Test-TextoEmPedacos -Linhas $ls -Texto 'CONTOSO-CORPORATE-EMEA\山田太郎.maria.fernanda.de.albuquerque') -or -not (Test-TextoEmPedacos -Linhas $ls -Texto 'suporte.nivel3.joão.conceição')) { $ok = $false; Write-Host "      $w" -ForegroundColor Yellow }
    }
    $ok }
Test-Caso -Id 'R4.7' -Tipo Regressao 'Host sem capacidades de console: Clear-Host falhando não derruba a tela; dimensões ausentes => 80x25' {
    # 7.7 — REGISTROS de console como objetos (Get-RegistrosConsole)
    Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:FxR['TodosConformes']
    Set-Mock 'Clear-Host' { throw 'O identificador é inválido (simulado)' }
    Set-Mock 'Get-DimensoesConsole' { ConvertTo-DimensoesConsole -LarguraJanela 0 -LarguraBuffer 0 -AlturaJanela 0 }
    $erro = $null; $saida = @()
    try { $saida = @(Get-RegistrosConsole { Show-TelaPrincipal }) } catch { $erro = $_.Exception.Message } finally { $Script:Silencioso = $true }
    ($null -eq $erro) -and ($saida.Count -gt 10) -and ($Script:UltimaTela.Largura -eq 80) -and ($Script:UltimaTela.Altura -eq 25) }# rc7 (contrato novo, proposta visual e QA da rc5: "ciano só para título/ações de
# consulta"): o número continua um segmento PRÓPRIO, alinhado à direita (2
# posições); só a ação de consulta (7) fica em ciano, número e rótulo.
Test-Caso -Id 'R4.8' -Tipo Positivo 'Opções fáceis de localizar: cada número 0–14 é um segmento próprio alinhado à direita (7.3.1: "[ n]"); sem destaque — número e rótulo na cor de leitura, o ciano fica nos títulos' {
    Reset-Cenario
    $tela = Get-TelaR 'TodosConformes' 100 40
    $nums = @{}; $cores = @{}; $rot7 = $false
    foreach ($l in @($tela.Linhas)) { foreach ($s in @($l)) {
        # 7.3.1 — número no estilo da referência: "[ n]" (alinhado à direita dentro dos colchetes), segmento próprio; nenhum destaque
        if ($s -and "$($s.T)" -match '^\[([ \d]\d)\]$') { $n = [int]$Matches[1].Trim(); $nums[$n] = 1; $cores[$n] = $s.C }
        if ($s -and "$($s.T)" -in @('Atualizar diagnóstico / detalhes', 'Diagnóstico e detalhes') -and $s.C -eq 'Cyan') { $rot7 = $true } } }
    (@(0..14 | Where-Object { -not $nums.ContainsKey($_) }).Count -eq 0) -and (-not $rot7) -and
    (@(0..14 | Where-Object { $cores[$_] -ne 'Padrao' }).Count -eq 0) }
}

# =============================================================================
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
