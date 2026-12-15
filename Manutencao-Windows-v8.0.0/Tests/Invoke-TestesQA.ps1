#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte dos achados de QA da v7.4.0-rc2 (portátil, somente mocks e dados
    fictícios). Participa do código de saída e do gate de empacotamento.

.DESCRIPTION
    Grupos:
      Q1  QA-01 — relógio: prova de sincronização/medição, âncora UTC validada,
          saltos do relógio de parede, coerência monotônica, RunId, validade;
          transição de estados e fluxos de exclusão (política 365, conta sem
          perfil, revalidação imediata);
      Q2  QA-02 — contrato de completude de Get-StatusAgregadoDiagnostico;
      Q3  QA-03 — contrato de completude de Get-BloqueioDependencia;
      Q4  console: largura mínima, altura insuficiente, redimensionamento, notas
          da opção 13, [SEM DADO] x [FALHA], [ANTERIOR], cor padrão do tema;
      Q5  harness: remoção recursiva validada e detector de impureza.
    As fixtures de Q2/Q3 são montadas À MÃO (independentes dos produtores),
    para que teste e implementação não compartilhem o mesmo erro.
    Tipos: Reproducao (falha na 7.4.0-rc2), Regressao (contrato novo da rc3;
    na rc2 falha por ausência ou por contrato antigo), Positivo (guarda:
    comportamento que JÁ era correto na rc2 ou fluxo autorizado que precisa
    continuar possível; passa nas duas), Contrato. O resultado de cada caso
    contra a rc2 fica em Tests\Resultados\reproducao-rc2-Invoke-TestesQA-*.json.

.EXAMPLE
    .\Invoke-TestesQA.ps1
    .\Invoke-TestesQA.ps1 -ScriptPath <rc2>\Manutencao-Windows.ps1 -Grupos Q1,Q2,Q3
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('Q1', 'Q2', 'Q3', 'Q4', 'Q5'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'QA'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('Q1', 'Q2', 'Q3', 'Q4', 'Q5') -Solicitados $Grupos   # rc6 — execução filtrada por -Grupos é PARCIAL
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwqa'
# 7.3.6 — contrato POR RELEASE nos casos marcados "7.3.6+" (opções 15 e 16 no menu Técnico, duas linhas a mais): até a 7.3.5
# vale o contrato antigo (Test-ReleaseAtualDesde e Get-OpcoesMenuContrato, do Harness)
$Script:Desde736 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.6-rede-impressao'
# 8.0.0 — contrato POR RELEASE nos casos marcados "8.0.0+" (opções 17, 18 e 19: três linhas a mais na coluna única do menu em
# 80 colunas e o título "--- ATENDIMENTO ---"; alturas MEDIDAS na rodada da 8.0.0); até a 7.3.7 vale o contrato acima
$Script:Desde800 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte'
$Script:OpcoesMenuT = @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath)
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

# ---- relógio simulado -------------------------------------------------------
# Relógio de PAREDE = $Script:RelogioFixoUtc (o que [DateTime]::UtcNow devolveria);
# relógio MONOTÔNICO = $Script:MonoAgora; medição de desvio = $Script:DesvioSim.
function Set-Relogio {
    param([datetime]$ParedeUtc, [double]$AgoraSeg = 1000.0, [object]$Desvio = $null)
    $Script:RelogioFixoUtc = $ParedeUtc; $Script:MonoAgora = $AgoraSeg; $Script:DesvioSim = $Desvio
    Set-Mock 'Get-SegundosMonotonicos' { return $Script:MonoAgora }
    Set-Mock 'Get-FonteHoraAtual' { return 'time.windows.com,0x8' }
    Set-Mock 'Measure-DesvioRelogio' { Add-Chamada 'Medir'
        if ($null -eq $Script:DesvioSim) { return [pscustomobject]@{ Medido = $false; DesvioSegundos = $null; Servidor = $null; Amostras = 0; Erro = 'sem resposta NTP (simulado)' } }
        # rc4 (contrato): a medição traz as amostras vinculadas ao relógio simulado
        return (New-MedicaoDesvioTeste -Desvio ([double]$Script:DesvioSim) -Servidor 'ntp.exemplo') }
}
function Set-ProvaSinc { param([datetime]$ValidadoUtc = $T0, [double]$Seg = 990.0, [string]$RunId = 'TESTE0000001', [switch]$SemValidadoUtc)
    $h = [ordered]@{ RunId = $RunId; Origem = 'Preparacao'; Tentado = $true; Realizado = $true; Simulado = $false; FonteDepois = 'time.windows.com'; CodigoResync = 0; ConcluidoEmSeg = $Seg }
    if (-not $SemValidadoUtc) { $h.ValidadoUtc = $ValidadoUtc }
    $Script:Estado.Hora = [pscustomobject]$h }
function Get-AncoraUtc { if ($Script:ReferenciaTempo) { return [datetime]$Script:ReferenciaTempo.Utc }; return $null }

# =============================================================================
if (Test-Grupo 'Q1') {
Write-Host ''; Write-Host '=== Q1 — QA-01: RELÓGIO, ÂNCORA VALIDADA E SALTOS ===' -ForegroundColor Cyan

# Cenário do relatório: sincronização realizada há 10 s; âncora anterior em
# 26/09/2026; salto do relógio de parede para 26/09/2028.
Reset-Cenario; Set-Relogio -ParedeUtc $T0.AddSeconds(10) -AgoraSeg 1000; Set-ProvaSinc -ValidadoUtc $T0 -Seg 990
$r1 = Test-ReferenciaTemporal -Perfis @()
$Script:RelogioFixoUtc = $T0.AddYears(2).AddSeconds(20); $Script:MonoAgora = 1010.0
Clear-Chamadas
$r2 = Test-ReferenciaTemporal -Perfis @()
$Script:AncoraDepoisDoSalto = Get-AncoraUtc
$Script:VigenteDepoisDoSalto = Test-ReferenciaTemporalVigente
$Script:MedicoesDepoisDoSalto = Get-Chamadas 'Medir'
Test-Caso -Id 'Q1.1' -Tipo Reproducao 'Salto de +2 anos com sincronização de 10 s atrás => evidência NÃO confiável' { ($r1 -eq $true) -and ($r2 -eq $false) }
Test-Caso -Id 'Q1.2' -Tipo Reproducao 'Salto de +2 anos => âncora NÃO é recriada com o relógio de parede (continua em 2026)' {
    ($null -ne $Script:AncoraDepoisDoSalto) -and ($Script:AncoraDepoisDoSalto.Year -eq 2026) }
Test-Caso -Id 'Q1.3' -Tipo Reproducao 'Salto detectado => nova evidência é buscada (medição de desvio chamada)' { $Script:MedicoesDepoisDoSalto -ge 1 }
Test-Caso -Id 'Q1.4' -Tipo Reproducao 'Depois do salto a evidência não está vigente' { $Script:VigenteDepoisDoSalto -eq $false }
$Script:RelogioFixoUtc = $null   # remove o gancho de relógio de parede (como no relatório)
Test-Caso -Id 'Q1.5' -Tipo Reproducao 'Sem o gancho: perfil usado em 25/09/2026 NÃO passa de 365 dias pela âncora armazenada' {
    $uso = [pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = $T0.AddDays(-1); DiasInatividade = 1; DiasInatividadeExato = 1.0; FonteConfiavel = 'teste' }
    -not (Test-InatividadeExcedida -Uso $uso -Dias 365).Excedida }

# Salto de -2 anos (base 2030 -> 2028, ambos acima do ano mínimo)
$T2030 = [datetime]::SpecifyKind([datetime]'2030-09-26T12:00:00', [DateTimeKind]::Utc)
Reset-Cenario; Set-Relogio -ParedeUtc $T2030.AddSeconds(10) -AgoraSeg 1000; Set-ProvaSinc -ValidadoUtc $T2030 -Seg 990
$null = Test-ReferenciaTemporal -Perfis @()
$Script:RelogioFixoUtc = $T2030.AddYears(-2); $Script:MonoAgora = 1010.0
Test-Caso -Id 'Q1.6' -Tipo Reproducao 'Salto de -2 anos => NÃO confiável e âncora preservada' { (-not (Test-ReferenciaTemporal -Perfis @())) -and ((Get-AncoraUtc).Year -eq 2030) }

# Pequeno desvio permitido: a referência avança pelo monotônico, não pela parede
Reset-Cenario; Set-Relogio -ParedeUtc $T0.AddSeconds(10) -AgoraSeg 1000; Set-ProvaSinc -ValidadoUtc $T0 -Seg 990
$null = Test-ReferenciaTemporal -Perfis @()
$Script:RelogioFixoUtc = $T0.AddSeconds(20 + 120); $Script:MonoAgora = 1010.0
$r = Test-ReferenciaTemporal -Perfis @()
Test-Caso -Id 'Q1.7' -Tipo Reproducao 'Desvio de +120 s (dentro de 300 s): confiável, e "agora" = UTC validado + tempo monotônico (T0+20 s), não o relógio de parede' {
    ($r -eq $true) -and ((Get-AgoraUtc) -eq $T0.AddSeconds(20)) -and ((Get-AncoraUtc) -eq $T0) }
Test-Caso -Id 'Q1.8' -Tipo Positivo 'Desvio pequeno permitido não gera medição nova' { (Get-Chamadas 'Medir') -eq 0 }

# Desvio acima da tolerância, com medição nova que comprova o relógio atual
Reset-Cenario; Set-Relogio -ParedeUtc $T0.AddSeconds(10) -AgoraSeg 1000 -Desvio 0.2; Set-ProvaSinc -ValidadoUtc $T0 -Seg 990
$null = Test-ReferenciaTemporal -Perfis @()
$Script:RelogioFixoUtc = $T0.AddSeconds(20 + 301); $Script:MonoAgora = 1010.0
$r = Test-ReferenciaTemporal -Perfis @()
Test-Caso -Id 'Q1.9' -Tipo Regressao 'Salto de 301 s => nova medição; medição dentro do limite cria âncora NOVA de origem "Desvio"' {
    ($r -eq $true) -and ((Get-Chamadas 'Medir') -ge 1) -and ("$($Script:ReferenciaTempo.Origem)" -eq 'Desvio') -and ((Get-AncoraUtc) -eq $T0.AddSeconds(321)) }

# Validade expirada
Reset-Cenario; Set-Relogio -ParedeUtc $T0.AddSeconds(3700) -AgoraSeg 4690 -Desvio 0.3; Set-ProvaSinc -ValidadoUtc $T0 -Seg 990
Test-Caso -Id 'Q1.10' -Tipo Positivo 'Validade expirada => medição nova; medição boa => confiável' { (Test-ReferenciaTemporal -Perfis @()) -and ((Get-Chamadas 'Medir') -ge 1) }
Reset-Cenario; Set-Relogio -ParedeUtc $T0.AddSeconds(3700) -AgoraSeg 4690; Set-ProvaSinc -ValidadoUtc $T0 -Seg 990
Test-Caso -Id 'Q1.11' -Tipo Positivo 'Validade expirada e medição indisponível => NÃO confiável' { -not (Test-ReferenciaTemporal -Perfis @()) }

# RunId diferente
Reset-Cenario; Set-Relogio -ParedeUtc $T0.AddSeconds(10) -AgoraSeg 1000; Set-ProvaSinc -ValidadoUtc $T0 -Seg 990 -RunId 'OUTRAEXECUCAO'
Test-Caso -Id 'Q1.12' -Tipo Positivo 'Prova de sincronização de OUTRO RunId não vale' { -not (Test-ReferenciaTemporal -Perfis @()) }
Reset-Cenario; $Script:ReferenciaTempo = [pscustomobject]@{ Utc = [datetime]::SpecifyKind([datetime]'2020-01-01', 'Utc'); Seg = 0.0; Origem = 'Sincronizacao'; RunId = 'OUTRAEXECUCAO'; ValidoAteSeg = [double]::MaxValue }
Set-Mock 'Get-SegundosMonotonicos' { return 1000.0 }
Test-Caso -Id 'Q1.13' -Tipo Reproducao 'Âncora de OUTRO RunId é ignorada por Get-AgoraUtc (usa o relógio de parede)' { [Math]::Abs(((Get-AgoraUtc) - [DateTime]::UtcNow).TotalSeconds) -lt 30 }

# Tempo monotônico incoerente
Reset-Cenario; Set-Relogio -ParedeUtc $T0.AddSeconds(10) -AgoraSeg 1000; Set-ProvaSinc -ValidadoUtc $T0 -Seg 5000
Test-Caso -Id 'Q1.14' -Tipo Reproducao 'Sincronização "no futuro" do relógio monotônico (5000 s > 1000 s) => NÃO confiável' { -not (Test-ReferenciaTemporal -Perfis @()) }
Reset-Cenario; $Script:ReferenciaTempo = [pscustomobject]@{ Utc = $T0; Seg = 5000.0; Origem = 'Sincronizacao'; RunId = 'TESTE0000001'; ValidoAteSeg = [double]::MaxValue }
Set-Mock 'Get-SegundosMonotonicos' { return 1000.0 }
Test-Caso -Id 'Q1.15' -Tipo Reproducao 'Âncora com instante monotônico no futuro é ignorada por Get-AgoraUtc' { [Math]::Abs(((Get-AgoraUtc) - [DateTime]::UtcNow).TotalSeconds) -lt 30 }

# Ausência de âncora e de prova
Reset-Cenario; Set-Relogio -ParedeUtc $T0 -AgoraSeg 1000
Test-Caso -Id 'Q1.16' -Tipo Positivo 'Sem âncora, sem sincronização e sem medição => NÃO confiável (SEM_PROVA)' {
    (-not (Test-ReferenciaTemporal -Perfis @())) -and ("$($Script:Estado.MotivoReferenciaTemporal)" -match 'SEM_PROVA') }

# Sincronização normal: conjunto coerente
Reset-Cenario; Set-Relogio -ParedeUtc $T0.AddSeconds(10) -AgoraSeg 1000; Set-ProvaSinc -ValidadoUtc $T0 -Seg 990
$r = Test-ReferenciaTemporal -Perfis @()
Test-Caso -Id 'Q1.17' -Tipo Regressao 'Sincronização normal: âncora = {UTC validado, instante monotônico, origem, RunId, validade} da PROVA, não do relógio de parede' {
    $a = $Script:ReferenciaTempo
    $r -and ($a.Utc -eq $T0) -and ([double]$a.Seg -eq 990) -and ("$($a.Origem)" -eq 'Sincronizacao') -and ("$($a.RunId)" -eq 'TESTE0000001') -and
    ([double]$a.ValidoAteSeg -eq (990 + 3600)) -and ([double]$Script:Estado.ReferenciaTemporalValidaAteSeg -eq (990 + 3600)) }
Reset-Cenario; Set-Relogio -ParedeUtc $T0.AddSeconds(10) -AgoraSeg 1000; Set-ProvaSinc -Seg 990 -SemValidadoUtc
Test-Caso -Id 'Q1.18' -Tipo Regressao 'Prova de sincronização SEM o UTC validado é incompleta (e sem medição => NÃO confiável)' { -not (Test-ReferenciaTemporal -Perfis @()) }

# Transição de estados: normal -> salto -> bloqueio -> relógio volta -> normal
Reset-Cenario; Set-Relogio -ParedeUtc $T0.AddSeconds(10) -AgoraSeg 1000 -Desvio (2.0 * 365 * 86400); Set-ProvaSinc -ValidadoUtc $T0 -Seg 990; Set-Travas
$pJoaoAntigo = New-PerfilQA $SID_JOAO 'joao' $T0.AddDays(-400)
$usoAntigo = [pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = $T0.AddDays(-400); DiasInatividade = 400; DiasInatividadeExato = 400.0; FonteConfiavel = 'teste' }
$contas = @{ $SID_JOAO = [pscustomobject]@{ Nome = 'joao'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-400) } }
$adm = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
$codigosDe = { @(Get-CodigosMotivo (Test-ProtectedUser -Perfil $pJoaoAntigo -Admins $adm -ContasLocais $contas -MachineSid 'S-1-5-21-1-1-1' -Uso $usoAntigo -Dias 365 -Politica 'Manual' -Dependencias (New-DepsCompletas))) }
$seq = [ordered]@{}
$seq.a_normal = (Test-ReferenciaTemporal -Perfis @()) -and (Test-ReferenciaTemporalVigente) -and ((& $codigosDe) -notcontains 'RELOGIO')
$Script:RelogioFixoUtc = $T0.AddYears(2).AddSeconds(40); $Script:MonoAgora = 1030.0
$seq.b_vigente_falso = -not (Test-ReferenciaTemporalVigente)
$seq.c_bloqueio_relogio = (& $codigosDe) -contains 'RELOGIO'
$seq.d_reavaliacao_falsa = -not (Test-ReferenciaTemporal -Perfis @())
$Script:RelogioFixoUtc = $T0.AddSeconds(60); $Script:MonoAgora = 1050.0
$seq.e_volta_normal = (Test-ReferenciaTemporal -Perfis @()) -and ((& $codigosDe) -notcontains 'RELOGIO')
Test-Caso -Id 'Q1.19' -Tipo Reproducao ('Transição de estados normal -> salto -> bloqueio -> volta: {0}' -f (($seq.Keys | ForEach-Object { '{0}={1}' -f $_, $seq[$_] }) -join ' ')) {
    @($seq.Values | Where-Object { $_ -ne $true }).Count -eq 0 }

# Fluxo de exclusão (política 365, Corporativo) com relógio saltado: ZERO exclusões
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
    Set-Mock 'Remove-UserProfileControlled' { [CmdletBinding()] param($Usuario, [int]$Dias, [string]$Politica, $Decisao) Add-Chamada ("RemoverPerfil:{0}" -f $Usuario.Nome); return $true }
    Set-Mock 'Remove-ContaLocalSemPerfil' { [CmdletBinding()] param($Conta, $Decisao) Add-Chamada ("RemoverConta:{0}" -f $Conta.Nome); return $true }   # 7.5: o executor recebe a DECISÃO do plano (-Decisao) e o fluxo confere a pós-condição de forma independente
    Set-Mock 'Get-PosCondicaoPerfil' { param($Sid, $Caminho, [switch]$VerificarConta) [pscustomobject]@{ PerfilAusente = $true; PastaAusente = $true; ChaveAusente = $true; ContaAusente = $true; Completa = $true } }
    Set-Mock 'Test-ContaLocalAusentePorSid' { param($Sid) $true }
}
Reset-Cenario; Set-Travas; Set-Relogio -ParedeUtc $T0.AddYears(2).AddSeconds(10) -AgoraSeg 1000 -Desvio (2.0 * 365 * 86400); Set-ProvaSinc -ValidadoUtc $T0 -Seg 990
$pRecente = New-PerfilQA $SID_JOAO 'joao' $T0.AddDays(-10)
Set-MocksFluxo365 -Perfis @($pRecente) -Contas @{ $SID_JOAO = [pscustomobject]@{ Nome = 'joao'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-10) }
                                                  $SID_SEMPERFIL = [pscustomobject]@{ Nome = 'semperfil'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-10) } }
Invoke-PoliticaInativos365 -Origem 'Corporativo'
Test-Caso -Id 'Q1.20' -Tipo Reproducao 'Política 365 com relógio de parede +2 anos: ZERO exclusões de perfil e de conta sem perfil (uso real há 10 dias)' {
    ((Get-Chamadas 'RemoverPerfil*') -eq 0) -and ((Get-Chamadas 'RemoverConta*') -eq 0) }
Reset-Cenario; Set-Travas; Set-Relogio -ParedeUtc $T0.AddSeconds(10) -AgoraSeg 1000; Set-ProvaSinc -ValidadoUtc $T0 -Seg 990
$pVelho = New-PerfilQA $SID_JOAO 'joao' $T0.AddDays(-400)
Set-MocksFluxo365 -Perfis @($pVelho) -Contas @{ $SID_JOAO = [pscustomobject]@{ Nome = 'joao'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-400) }
                                                $SID_SEMPERFIL = [pscustomobject]@{ Nome = 'semperfil'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-500) } }
Invoke-PoliticaInativos365 -Origem 'Corporativo'
Test-Caso -Id 'Q1.21' -Tipo Positivo 'Relógio coerente e travas ligadas: o fluxo autorizado continua possível (1 perfil + 1 conta sem perfil)' {
    ((Get-Chamadas 'RemoverPerfil:joao') -eq 1) -and ((Get-Chamadas 'RemoverConta:semperfil') -eq 1) }

# Conta sem perfil (caminho real) com relógio saltado depois de uma avaliação
Reset-Cenario; Set-Travas; $Script:Estado.PoliticaAtiva = 'Inativos365'
Set-Relogio -ParedeUtc $T0.AddYears(2).AddSeconds(10) -AgoraSeg 1000 -Desvio (2.0 * 365 * 86400); Set-ProvaSinc -ValidadoUtc $T0 -Seg 990
Set-MocksFluxo365 -Perfis @() -Contas @{ $SID_SEMPERFIL = [pscustomobject]@{ Nome = 'semperfil'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-10) } }
Reset-Mock 'Remove-ContaLocalSemPerfil'
Set-Mock 'Remove-LocalUser' { [CmdletBinding()] param($SID, $Name) Add-Chamada 'MUT:Remove-LocalUser' }
$null = Test-ReferenciaTemporal -Perfis @()
$rc = Remove-ContaLocalSemPerfil -Conta ([pscustomobject]@{ Nome = 'semperfil'; SID = $SID_SEMPERFIL; LastLogon = $T0.AddDays(-10) })
Test-Caso -Id 'Q1.22' -Tipo Reproducao 'Conta sem perfil com relógio saltado: não removida, zero chamadas de exclusão' { ($rc -eq $false) -and ((Get-Chamadas 'MUT:*') -eq 0) }

# Revalidação imediata com relógio saltado
# (rc8: política Manual exige backup — ligado para a revalidação chegar à etapa do relógio)
Reset-Cenario; Set-Travas; $Script:Config.CriarBackupPerfil = $true; $Script:Config.DestinoBackup = (Join-Path $Script:H.TmpBase 'bkp'); $Script:Config.PermitirPoliticaLocal180 = $true   # 7.5: chave própria da Local >180 dias (antiga Manual)
Set-Relogio -ParedeUtc $T0.AddYears(2).AddSeconds(10) -AgoraSeg 1000 -Desvio (2.0 * 365 * 86400); Set-ProvaSinc -ValidadoUtc $T0 -Seg 990
$pR = New-PerfilQA $SID_JOAO 'joao' $T0.AddDays(-10)
Set-MocksFluxo365 -Perfis @($pR) -Contas @{ $SID_JOAO = [pscustomobject]@{ Nome = 'joao'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-10) } }
$null = Test-ReferenciaTemporal -Perfis @()
Test-Caso -Id 'Q1.23' -Tipo Reproducao 'Revalidação imediata com relógio saltado aborta por [RELOGIO] (nenhuma etapa posterior é alcançada)' {
    $alvo = [pscustomobject]@{ Nome = 'joao'; SID = $SID_JOAO; Perfil = $pR.LocalPath; Tipo = 'Local'; ContaLocal = $true }
    $rv = Invoke-RevalidacaoImediata -Usuario $alvo -Dias 365
    ($null -eq $rv) -and (@($Script:Log | Where-Object { $_ -match 'ABORTADO \[RELOGIO\]' }).Count -ge 1) }
}

# =============================================================================
if (Test-Grupo 'Q2') {
Write-Host ''; Write-Host '=== Q2 — QA-02: CONTRATO DE Get-StatusAgregadoDiagnostico ===' -ForegroundColor Cyan
Reset-Cenario
function F { param([string]$Estado = 'Consultada', [object]$Principal = $true, [string]$Nome = 'X', [switch]$SemEstado, [switch]$SemPrincipal)
    $o = [ordered]@{ Nome = $Nome; Rotulo = $Nome; Detalhe = '' }
    if (-not $SemEstado) { $o.Estado = $Estado }; if (-not $SemPrincipal) { $o.Principal = $Principal }
    [pscustomobject]$o }
function A { param($Fontes) Get-StatusAgregadoDiagnostico -Fontes $Fontes }
function Test-Parcial { param($R) ($R.Status -eq 'PARCIAL') -and ($R.Realizado -eq $false) }
Test-Caso -Id 'Q2.1' -Tipo Reproducao 'Só Fontes.TPM (Principal, Consultada) => PARCIAL, motivo cita SecureBoot e CertificadosUEFI ausentes' {
    $r = A ([ordered]@{ TPM = (F -Nome 'TPM') }); (Test-Parcial $r) -and ("$($r.Motivo)" -match 'SecureBoot') -and ("$($r.Motivo)" -match 'CertificadosUEFI') }
Test-Caso -Id 'Q2.2' -Tipo Positivo 'Fontes nulo => PARCIAL' { Test-Parcial (A $null) }
Test-Caso -Id 'Q2.3' -Tipo Positivo 'Fontes vazio => PARCIAL' { Test-Parcial (A ([ordered]@{})) }
Test-Caso -Id 'Q2.4' -Tipo Reproducao 'Chave presente com valor nulo (SecureBoot = $null) => PARCIAL' {
    Test-Parcial (A ([ordered]@{ TPM = (F -Nome 'TPM'); SecureBoot = $null; CertificadosUEFI = (F -Nome 'CertificadosUEFI') })) }
Test-Caso -Id 'Q2.5' -Tipo Reproducao 'Campo Principal ausente numa fonte obrigatória => PARCIAL (não é descartada em silêncio)' {
    Test-Parcial (A ([ordered]@{ TPM = (F -Nome 'TPM'); SecureBoot = (F -Nome 'SecureBoot' -SemPrincipal); CertificadosUEFI = (F -Nome 'CertificadosUEFI') })) }
Test-Caso -Id 'Q2.6' -Tipo Positivo 'Campo Estado ausente => PARCIAL' {
    Test-Parcial (A ([ordered]@{ TPM = (F -Nome 'TPM'); SecureBoot = (F -Nome 'SecureBoot'); CertificadosUEFI = (F -Nome 'CertificadosUEFI' -SemEstado) })) }
Test-Caso -Id 'Q2.7' -Tipo Positivo 'Erro parcial (SecureBoot = Falhou / SemPrivilegio) => PARCIAL' {
    (Test-Parcial (A ([ordered]@{ TPM = (F -Nome 'TPM'); SecureBoot = (F 'Falhou' -Nome 'SecureBoot'); CertificadosUEFI = (F -Nome 'CertificadosUEFI') }))) -and
    (Test-Parcial (A ([ordered]@{ TPM = (F -Nome 'TPM'); SecureBoot = (F 'SemPrivilegio' -Nome 'SecureBoot'); CertificadosUEFI = (F -Nome 'CertificadosUEFI') }))) }
Test-Caso -Id 'Q2.8' -Tipo Reproducao 'Dado contraditório: fonte obrigatória marcada Principal=$false => PARCIAL' {
    Test-Parcial (A ([ordered]@{ TPM = (F -Nome 'TPM'); SecureBoot = (F -Nome 'SecureBoot' -Principal $false); CertificadosUEFI = (F -Nome 'CertificadosUEFI') })) }
Test-Caso -Id 'Q2.9' -Tipo Reproducao 'Estado com valor desconhecido ou caixa diferente ("consultada", "Talvez") => PARCIAL' {
    (Test-Parcial (A ([ordered]@{ TPM = (F 'consultada' -Nome 'TPM'); SecureBoot = (F -Nome 'SecureBoot'); CertificadosUEFI = (F -Nome 'CertificadosUEFI') }))) -and
    (Test-Parcial (A ([ordered]@{ TPM = (F 'Talvez' -Nome 'TPM'); SecureBoot = (F -Nome 'SecureBoot'); CertificadosUEFI = (F -Nome 'CertificadosUEFI') }))) }
Test-Caso -Id 'Q2.10' -Tipo Positivo 'Positivo: as três consultadas (disco com falha, complementar) => CONCLUÍDO/Realizado' {
    $r = A ([ordered]@{ TPM = (F -Nome 'TPM'); SecureBoot = (F -Nome 'SecureBoot'); CertificadosUEFI = (F -Nome 'CertificadosUEFI'); Disco = (F 'Falhou' -Nome 'Disco' -Principal $false) })
    ($r.Status -eq 'CONCLUÍDO') -and ($r.Realizado -eq $true) }
Test-Caso -Id 'Q2.11' -Tipo Regressao 'Fontes em forma de objeto (ex.: lido de JSON) com as três consultadas => CONCLUÍDO' {
    $r = A ([pscustomobject]@{ TPM = (F -Nome 'TPM'); SecureBoot = (F -Nome 'SecureBoot'); CertificadosUEFI = (F -Nome 'CertificadosUEFI') }); ($r.Status -eq 'CONCLUÍDO') }
}

# =============================================================================
if (Test-Grupo 'Q3') {
Write-Host ''; Write-Host '=== Q3 — QA-03: CONTRATO DE Get-BloqueioDependencia ===' -ForegroundColor Cyan
Reset-Cenario
function Fo { param([string]$Nome, [object]$Consultada = $true, [object]$Disponivel = $true, [object]$Erro = $null, [switch]$SemConsultada)
    $o = [ordered]@{ Nome = $Nome; Disponivel = $Disponivel; Itens = 0; Erro = $Erro }; if (-not $SemConsultada) { $o.Consultada = $Consultada }; [pscustomobject]$o }
function D { param($Fontes, $PorSid = @{}) [pscustomobject]@{ PorSid = $PorSid; NaoResolvidos = @(); Completo = $true; Mapa = @{}; Fontes = $Fontes } }
function B { param($Deps) @(Get-BloqueioDependencia -Dependencias $Deps -Sid $SID_JOAO -Tipo 'Local') }
function Test-Bloq { param([object[]]$M) [bool](@($M | Where-Object { "$_" -like '*DEPENDENCIA_FONTE*' }).Count -gt 0) }
Test-Caso -Id 'Q3.1' -Tipo Reproducao 'PorSid vazio e Fontes só com Servicos consultada (sem Tarefas) => [DEPENDENCIA_FONTE]' { Test-Bloq (B (D ([ordered]@{ Servicos = (Fo 'Servicos') }))) }
Test-Caso -Id 'Q3.2' -Tipo Positivo 'Fontes nulo => bloqueia' { Test-Bloq (B (D $null)) }
Test-Caso -Id 'Q3.3' -Tipo Positivo 'Fontes vazio => bloqueia' { Test-Bloq (B (D ([ordered]@{}))) }
Test-Caso -Id 'Q3.4' -Tipo Positivo 'Chave Tarefas com valor nulo => bloqueia' { Test-Bloq (B (D ([ordered]@{ Servicos = (Fo 'Servicos'); Tarefas = $null }))) }
Test-Caso -Id 'Q3.5' -Tipo Positivo 'Campo Consultada ausente => bloqueia' { Test-Bloq (B (D ([ordered]@{ Servicos = (Fo 'Servicos'); Tarefas = (Fo 'Tarefas' -SemConsultada) }))) }
Test-Caso -Id 'Q3.6' -Tipo Reproducao 'Contraditório: Tarefas Consultada=$true mas Disponivel=$false => bloqueia' { Test-Bloq (B (D ([ordered]@{ Servicos = (Fo 'Servicos'); Tarefas = (Fo 'Tarefas' -Disponivel $false) }))) }
Test-Caso -Id 'Q3.7' -Tipo Reproducao 'Tipo errado: Consultada = "False" (texto) => bloqueia (só [bool]$true vale)' { Test-Bloq (B (D ([ordered]@{ Servicos = (Fo 'Servicos'); Tarefas = (Fo 'Tarefas' -Consultada 'False') }))) }
Test-Caso -Id 'Q3.8' -Tipo Reproducao 'PorSid nulo (inventário malformado) => bloqueia, sem exceção' { Test-Bloq (B (D ([ordered]@{ Servicos = (Fo 'Servicos'); Tarefas = (Fo 'Tarefas') }) -PorSid $null)) }
Test-Caso -Id 'Q3.9' -Tipo Positivo 'Erro parcial registrado (Consultada=$true + Erro) => bloqueia' { Test-Bloq (B (D ([ordered]@{ Servicos = (Fo 'Servicos' -Erro 'falha no item X'); Tarefas = (Fo 'Tarefas') }))) }
Test-Caso -Id 'Q3.10' -Tipo Positivo 'Positivo: Servicos e Tarefas consultadas, zero itens, PorSid vazio => nenhum motivo' { (B (D ([ordered]@{ Servicos = (Fo 'Servicos'); Tarefas = (Fo 'Tarefas') }))).Count -eq 0 }
Test-Caso -Id 'Q3.11' -Tipo Regressao 'Fontes em forma de objeto (ex.: lido de JSON) completas => nenhum motivo' { (B (D ([pscustomobject]@{ Servicos = (Fo 'Servicos'); Tarefas = (Fo 'Tarefas') }))).Count -eq 0 }
Test-Caso -Id 'Q3.12' -Tipo Positivo 'Fonte extra não consultada também bloqueia' { Test-Bloq (B (D ([ordered]@{ Servicos = (Fo 'Servicos'); Tarefas = (Fo 'Tarefas'); Outra = (Fo 'Outra' -Consultada $false) }))) }
Test-Caso -Id 'Q3.13' -Tipo Positivo 'Dependência real por SID continua bloqueando ([DEPENDENCIA])' {
    $m = B (D ([ordered]@{ Servicos = (Fo 'Servicos'); Tarefas = (Fo 'Tarefas') }) -PorSid @{ $SID_JOAO = @('tarefa \T1') }); @($m | Where-Object { "$_" -like '`[DEPENDENCIA`]*' }).Count -eq 1 }
}

# =============================================================================
if (Test-Grupo 'Q4') {
Write-Host ''; Write-Host '=== Q4 — CONSOLE: LIMITES, ESTADOS E TEMA ===' -ForegroundColor Cyan
Reset-Cenario
$Script:FxQ = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxQ[$f.Nome] = $f }
function Get-TelaFx { param([string]$Nome, [int]$L, [int]$A, [string]$Msg, [switch]$Degradado)
    Set-EstadoFixtura -Fixtura $Script:FxQ[$Nome]
    if ($Degradado) { $Script:Estado.ConfigDegradada = $true; $Script:Estado.DestrutivoBloqueado = $true }
    $menu = Get-ModeloMenuTecnico -Administrador ([bool]$Script:Ambiente.Administrador) -PermitirUEFI ([bool]$Script:Config.PermitirAtualizacaoCertificadosUEFI) -Simulacao ([bool]$Script:Estado.Simulacao) `
                                  -Autorizacao365 (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos365') -AutorizacaoManual (Get-DecisaoAutorizacaoExclusao -Politica 'Manual') -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio')
    Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu -Largura $L -Altura $A -Mensagem $Msg }
# 7.7 — a tela é verificada pelos OBJETOS (segmentos {T, C}, largura por segmento, opções pela estrutura): Tests\TelaObjetos.ps1
. (Join-Path $raizTestes 'TelaObjetos.ps1')
# 7.3.6+: as opções do contrato (0–16, Get-OpcoesMenuContrato); antes da 7.3.6, 0–14
function Test-Opcoes { param($Linhas) $op = @(Get-OpcoesMenuTela -Linhas $Linhas); foreach ($n in $Script:OpcoesMenuT) { if (@($op | Where-Object Numero -eq $n).Count -lt 1) { return $false } }; return $true }
function Test-LargMax { param($Linhas, [int]$Max) @(@($Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt $Max }).Count -eq 0 }

Test-Caso -Id 'Q4.1' -Tipo Reproducao 'Largura real de 30 colunas: nenhuma linha passa de 29 (sem inventar geometria de 40)' {
    # 7.7 — sobre os OBJETOS: largura de cada linha = soma dos segmentos
    $t = Get-TelaFx 'TodosConformes' 30 40; Test-LargMax $t.Linhas 29 }
Test-Caso -Id 'Q4.2' -Tipo Reproducao 'Largura real de 39 colunas: nenhuma linha passa de 38' {
    # 7.7 — sobre os OBJETOS
    $t = Get-TelaFx 'AcessoNegado' 39 40; Test-LargMax $t.Linhas 38 }
Test-Caso -Id 'Q4.3' -Tipo Regressao 'Abaixo do mínimo suportado (40): aviso explícito, todas as opções 0–14 (7.3.6+: 0–16) e ">9 meses" (opção 13) inteiro' {
    # 7.7 — sobre os OBJETOS: opções pela estrutura, ">9 meses" num segmento (inteiro), aviso por segmento
    $ok = $true
    foreach ($l in 30, 39) { $t = Get-TelaFx 'TodosConformes' $l 60
        # 7.9 — a 13 é "Perfis SEM BACKUP — seleção": o rótulo inteiro em palavras e "SEM BACKUP" nunca partido (nenhum segmento termina em "SEM")
        if (-not (Test-Opcoes $t.Linhas) -or ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela $t.Linhas) -Texto 'Perfis SEM BACKUP — seleção') -eq 0) -or
            (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao '(^|\s)SEM\s*$').Count -gt 0) -or (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao '(?i)estreita').Count -eq 0)) { $ok = $false } }
    $ok }
Test-Caso -Id 'Q4.4' -Tipo Regressao 'Dimensões do console: valores reais são repassados (30 colunas continua 30)' {
    if (-not (Test-FuncaoExiste 'ConvertTo-DimensoesConsole')) { return $false }
    $d = ConvertTo-DimensoesConsole -LarguraJanela 30 -LarguraBuffer 120 -AlturaJanela 12
    ($d.Largura -eq 30) -and ($d.Altura -eq 12) }
Test-Caso -Id 'Q4.5' -Tipo Reproducao 'Altura insuficiente (80x10): aviso de janela baixa com a altura necessária; opções 0–14 continuam todas presentes (7.3.6+: 0–16)' {
    # 7.7 — sobre os OBJETOS: Excede da tela, palavras do aviso (pode quebrar), opções pela estrutura
    $t = Get-TelaFx 'TodosConformes' 80 10
    ($t.Excede -eq $true) -and ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela $t.Linhas) -Padroes @('Janela', 'com', '10', 'linhas:?') -SemCaixa) -ge 1) -and (Test-Opcoes $t.Linhas) }
Test-Caso -Id 'Q4.5b' -Tipo Regressao 'Aviso de janela baixa: o número sugerido é a altura necessária e, com ela, a mesma tela cabe sem aviso (80x10, 40x12, 30x20)' {
    # 7.7 — sobre os OBJETOS: palavras do aviso (o aviso pode quebrar entre linhas), nº de linhas e Excede
    $ok = $true
    foreach ($d in @(@(80, 10), @(40, 12), @(30, 20))) {
        $t = Get-TelaFx 'AcessoNegado' $d[0] $d[1]
        if (-not $t.Excede -or -not $t.AlturaNecessaria -or (Find-SequenciaPalavras -Palavras (Get-PalavrasTela $t.Linhas) -Padroes @('amplie', 'para', "$($t.AlturaNecessaria)", 'linhas') -SemCaixa) -lt 1) { $ok = $false; continue }
        $t2 = Get-TelaFx 'AcessoNegado' $d[0] $t.AlturaNecessaria
        if ($t2.Excede -or ((@($t2.Linhas).Count + 1) -gt $t.AlturaNecessaria) -or ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela $t2.Linhas) -Padroes @('Janela', 'com') -SemCaixa) -gt 0)) { $ok = $false }
    }
    $ok }
Test-Caso -Id 'Q4.6' -Tipo Positivo 'Caso observado: 80x20 cabe exatamente, sem aviso (7.3.6+: com as duas linhas das opções 15 e 16, o mesmo caso cabe exatamente em 80x22; em 80x20 o aviso pede 22 linhas; 8.0.0+: com 17, 18 e 19, exatamente em 80x25 — em 80x24 e 80x20 o aviso pede 25 linhas)' {
    # 7.7 — sobre os OBJETOS
    if ($Script:Desde800) {
        # 8.0.0+: três linhas a mais (17, 18 e 19): exato — em 80x25, 24 linhas + o prompt, sem aviso; em 80x24 e em 80x20 passa da
        # janela COM o aviso "amplie para 25 linhas" (medido)
        $t25 = Get-TelaFx 'TodosConformes' 80 25; $t24 = Get-TelaFx 'TodosConformes' 80 24; $t20 = Get-TelaFx 'TodosConformes' 80 20
        $avisa25 = { param($tA) ($tA.Excede -eq $true) -and ("$($tA.AlturaNecessaria)" -eq '25') -and ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela $tA.Linhas) -Padroes @('amplie', 'para', '25', 'linhas') -SemCaixa) -ge 1) }
        return (((@($t25.Linhas).Count + 1) -eq 25) -and ($t25.Excede -ne $true) -and ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela $t25.Linhas) -Padroes @('Janela', 'com') -SemCaixa) -eq 0) -and
                (& $avisa25 $t24) -and (& $avisa25 $t20))
    }
    if ($Script:Desde736) {
        # 7.3.6+: exato — em 80x22, 21 linhas + o prompt, sem aviso; em 80x20, passa da janela COM o aviso "amplie para 22 linhas"
        $t22 = Get-TelaFx 'TodosConformes' 80 22; $t20 = Get-TelaFx 'TodosConformes' 80 20
        return (((@($t22.Linhas).Count + 1) -eq 22) -and ($t22.Excede -ne $true) -and ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela $t22.Linhas) -Padroes @('Janela', 'com') -SemCaixa) -eq 0) -and
                ($t20.Excede -eq $true) -and ("$($t20.AlturaNecessaria)" -eq '22') -and ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela $t20.Linhas) -Padroes @('amplie', 'para', '22', 'linhas') -SemCaixa) -ge 1))
    }
    $t = Get-TelaFx 'TodosConformes' 80 20
    ((@($t.Linhas).Count + 1) -le 20) -and ($t.Excede -ne $true) -and ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela $t.Linhas) -Padroes @('Janela', 'com') -SemCaixa) -eq 0) }
Test-Caso -Id 'Q4.7' -Tipo Positivo '80/100/120 colunas x 24/30/40 linhas: cabe, sem aviso, sem passar da largura (8.0.0+: menos em 80x24, onde nenhuma cabe — cada uma avisa a menor altura, de 25 a 27 linhas, e nela cabe)' {
    # 7.7 — sobre os OBJETOS: nº de linhas, Excede e largura por segmento
    $ok = $true
    foreach ($n in $Script:FxQ.Keys) { foreach ($l in 80, 100, 120) { foreach ($a in 24, 30, 40) {
        $t = Get-TelaFx $n $l $a
        if ($Script:Desde800 -and ($l -eq 80) -and ($a -eq 24)) {
            # 8.0.0+: em 80x24 nenhuma fixtura cabe (17, 18 e 19): passa da janela COM o aviso e pede a MENOR altura em que cabe — de
            # 25 a 27 (medido: nela cabe, na anterior não) —, sem passar da largura
            $nec = [int]$t.AlturaNecessaria
            $okA = ($t.Excede -eq $true) -and ($nec -ge 25) -and ($nec -le 27) -and (Test-LargMax $t.Linhas ($l - 1)) -and
                   ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela $t.Linhas) -Padroes @('amplie', 'para', "$nec", 'linhas') -SemCaixa) -ge 1)
            if ($okA) { $tn = Get-TelaFx $n 80 $nec; $okA = ($tn.Excede -ne $true) -and ((@($tn.Linhas).Count + 1) -le $nec) -and (($nec -eq 25) -or ((Get-TelaFx $n 80 ($nec - 1)).Excede -eq $true)) }
            if (-not $okA) { $ok = $false; Write-Host ('      {0} 80x24: excede {1}, altura pedida {2}' -f $n, $t.Excede, $t.AlturaNecessaria) -ForegroundColor Yellow }
            continue }
        if (((@($t.Linhas).Count + 1) -gt $a) -or ($t.Excede -eq $true) -or -not (Test-LargMax $t.Linhas ($l - 1))) { $ok = $false } } } }
    $ok }
Test-Caso -Id 'Q4.8' -Tipo Positivo 'Larguras 40/79/99 sem passar da largura e com todas as opções' {
    # 7.7 — sobre os OBJETOS
    $ok = $true
    foreach ($n in $Script:FxQ.Keys) { foreach ($l in 40, 79, 99) { $t = Get-TelaFx $n $l 40
        if (-not (Test-LargMax $t.Linhas ($l - 1)) -or -not (Test-Opcoes $t.Linhas)) { $ok = $false } } }
    $ok }
Test-Caso -Id 'Q4.9' -Tipo Reproducao 'Duas colunas (100/120): nota de bloqueio da opção 13 numa linha só, sem continuação ao lado de ações da outra coluna' {
    # 7.7 — sobre os OBJETOS: COLUNA da opção 13 (estrutura), nota na linha de baixo com o marcador 4 colunas à direita;
    # na linha seguinte, a partir dessa coluna, nada ou a próxima opção
    $ok = $true
    foreach ($n in $Script:FxQ.Keys) { foreach ($deg in $false, $true) { foreach ($l in 100, 120) {
        $t = Get-TelaFx $n $l 40 -Degradado:$deg; $ls = @($t.Linhas)
        $o13 = @(Get-OpcoesMenuTela -Linhas $t.Linhas | Where-Object { $_.Numero -eq 13 -and $_.Rotulo -cmatch '^Perfis SEM BACKUP' }) | Select-Object -Last 1   # 7.5: rótulo do atalho 13; 7.9 — seleção sem backup
        if (-not $o13) { $ok = $false; continue }
        $i = $o13.Linha; $p = $o13.Coluna
        $uteis = { param($k) @(Find-SegmentoTela -Linhas $t.Linhas | Where-Object { $_.Linha -eq $k -and ([string]$_.T).Trim() -and $_.Coluna -ge $p } | Sort-Object Coluna) }
        $nota = @(& $uteis ($i + 1))
        # 7.3.1 — o marcador fica sob o RÓTULO: com o número no estilo da referência ("[13] ") o rótulo começa 5 colunas depois (antes "13  ", 4)
        $desloc = if (([string]@(Find-SegmentoTela -Linhas $t.Linhas | Where-Object { $_.Linha -eq $i -and $_.Coluna -eq $p -and ([string]$_.T).Trim() })[0].T).Trim() -match '^\[') { 5 } else { 4 }
        if ($nota.Count -eq 0 -or $nota[0].Coluna -ne ($p + $desloc) -or ([string]$nota[0].T).Trim() -cnotmatch '^\[(BLOQUEADO|HABILITADA|SIMULADO|SÓ AVALIAÇÃO|SEM ACESSO)\]$') { $ok = $false; continue }
        if ($i + 2 -lt $ls.Count) {
            $prox = @(& $uteis ($i + 2))
            if ($prox.Count -and -not @(Get-OpcoesMenuTela -Linhas $t.Linhas | Where-Object { $_.Linha -eq ($i + 2) -and $_.Coluna -eq $prox[0].Coluna -and $_.Coluna -le ($p + 1) }).Count) { $ok = $false }
        } } } }
    $ok }
Test-Caso -Id 'Q4.10' -Tipo Reproducao 'Consulta não realizada/acesso negado usa [SEM DADO]; [FALHA] fica para falha do equipamento/processo' {
    $m = Get-ModeloPainel -Seguranca $Script:FxQ['AcessoNegado'].Seguranca -Administrador $false -AgoraSeg $Script:FxQ['AcessoNegado'].AgoraSeg
    $falhaUefi = Get-ModeloPainel -Seguranca (New-FixturaSeguranca -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Ativo') -CertificadosUEFI (New-FixturaUEFI -Status 'InProgress' -Erro 0x80070005)) -Administrador $true -AgoraSeg ($Script:FixturaColetaSeg + 60)
    (@($m.Itens | Where-Object { $_.Marcador -eq '[SEM DADO]' }).Count -eq 3) -and (@($falhaUefi.Itens | Where-Object { $_.Chave -eq 'CertificadosUEFI' -and $_.Marcador -eq '[FALHA]' }).Count -eq 1) }
Test-Caso -Id 'Q4.11' -Tipo Regressao 'Desconhecido nunca vira ausente, desativado nem OK (varredura de falhas e valores inventados)' {
    $viol = 0
    foreach ($tpm in @((New-FixturaTPM 'Falhou'), [pscustomobject]@{ ConsultaRealizada = $true; Resultado = 'Indeterminado'; Conforme = $false; Presente = $null }, [pscustomobject]@{ ConsultaRealizada = $null; Resultado = 'Xyz' })) {
        foreach ($sb in @((New-FixturaSecureBoot 'SemPrivilegio'), (New-FixturaSecureBoot 'Falhou'), [pscustomobject]@{ ConsultaRealizada = $true; Resultado = 'Talvez'; Ativo = $null })) {
            foreach ($ue in @([pscustomobject]@{ ConsultaRealizada = $false; Falhas = @('x'); Estado = $null }, [pscustomobject]@{ ConsultaRealizada = $true; Estado = [pscustomobject]@{ Resultado = 'Indeterminado'; Conforme = $false } }, [pscustomobject]@{ ConsultaRealizada = $true; Estado = [pscustomobject]@{ Resultado = 'Novo2027'; Conforme = $true } })) {
                $m = Get-ModeloPainel -Seguranca ([pscustomobject]@{ TPM = $tpm; SecureBoot = $sb; CertificadosUEFI = $ue; ColetadoEmSeg = 1.0; ColetadoEmUtc = $T0; Completo = $false }) -Administrador $true -AgoraSeg 2
                foreach ($i in @($m.Itens)) { if ($i.Nivel -eq 'Conforme' -or $i.Marcador -ne '[SEM DADO]' -or "$($i.Texto)" -match '(?i)ausente|desativad|ativado|atualizados|pronto') { $viol++ } } } } }
    $viol -eq 0 }
Test-Caso -Id 'Q4.12' -Tipo Reproducao 'Resultado antigo conforme usa [ANTERIOR] (nunca [OK]); resultado antigo com problema mantém o marcador e diz "(anterior)"' {
    $mA = Get-ModeloPainel -Seguranca $Script:FxQ['CacheAntigo'].Seguranca -Hora $Script:FxQ['CacheAntigo'].Hora -Administrador $true -AgoraSeg $Script:FxQ['CacheAntigo'].AgoraSeg
    $sbVelho = New-FixturaSeguranca -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Desativado') -CertificadosUEFI (New-FixturaUEFI -Status 'Updated')
    $mB = Get-ModeloPainel -Seguranca $sbVelho -Administrador $true -AgoraSeg ($Script:FixturaColetaSeg + 10800)
    $sbi = @($mB.Itens | Where-Object Chave -eq 'SecureBoot')[0]
    (@($mA.Itens | Where-Object { $_.Marcador -eq '[ANTERIOR]' }).Count -eq 3) -and (@($mA.Itens | Where-Object { $_.Marcador -eq '[OK]' }).Count -eq 0) -and
    ($sbi.Marcador -eq '[AVISO]') -and ("$($sbi.Texto)" -match '\(anterior\)') }
Test-Caso -Id 'Q4.13' -Tipo Reproducao 'Texto de leitura usa a cor PADRÃO do tema (legível em tema claro): nenhum segmento forçado em White/Gray' {
    $x = @(); foreach ($n in $Script:FxQ.Keys) { $t = Get-TelaFx $n 100 30; foreach ($l in @($t.Linhas)) { foreach ($s in @($l)) { if ($s -and "$($s.T)".Trim() -and $s.C -in @('White', 'Gray')) { $x += $s } } } }
    $x.Count -eq 0 }
Test-Caso -Id 'Q4.14' -Tipo Regressao 'Redimensionamento: cada redesenho usa o tamanho atual (120x40 -> 80x24 -> 30x15 -> 100x30), sem consulta nova' {
    Set-EstadoFixtura -Fixtura $Script:FxQ['TodosConformes']
    $Script:Tams = New-Object System.Collections.Queue; foreach ($p in @(@(120, 40), @(80, 24), @(30, 15), @(100, 30))) { $Script:Tams.Enqueue($p) }
    $Script:Telas = New-Object System.Collections.ArrayList
    Set-Mock 'Get-DimensoesConsole' { $p = $Script:Tams.Dequeue(); [pscustomobject]@{ Largura = $p[0]; Altura = $p[1] } }
    Set-Mock 'Clear-Host' { if ($Script:UltimaTela) { } }
    Set-Mock 'Test-TPM' { Add-Chamada 'Coleta'; New-FixturaTPM }
    Set-Mock 'Get-InventarioCertificadosUEFI' { Add-Chamada 'Coleta'; New-FixturaUEFI }
    $Script:Resp = New-Object System.Collections.Queue; foreach ($x in '', '', '', '0') { $Script:Resp.Enqueue($x) }
    Set-Mock 'Read-Host' { param($Prompt) [void]$Script:Telas.Add($Script:UltimaTela); $Script:Resp.Dequeue() }
    $Script:Silencioso = $false
    try { $null = & { Show-MenuTecnico } 6> $null } finally { $Script:Silencioso = $true }   # 7.7 — saída descartada; o caso olha as TELAS (objetos)
    $larg = @(120, 80, 30, 100); $ok = ($Script:Telas.Count -eq 4)
    for ($k = 0; $k -lt [Math]::Min(4, $Script:Telas.Count); $k++) { if (-not (Test-LargMax $Script:Telas[$k].Linhas ($larg[$k] - 1))) { $ok = $false } }
    Reset-Cenario
    $ok -and ((Get-Chamadas 'Coleta') -eq 0) }
Test-Caso -Id 'Q4.15' -Tipo Regressao 'Fundo claro do console: nenhuma cor abaixo de 4,5:1 (WCAG, paleta Campbell); fundo escuro e cor padrão inalterados; estado continua no marcador' {
    if (-not (Test-FuncaoExiste 'Get-CorParaFundo')) { return $false }
    # paleta Campbell (padrão do conhost) e razão de contraste WCAG 2.x
    $pal = @{ Black = '0C0C0C'; DarkBlue = '0037DA'; DarkGreen = '13A10E'; DarkCyan = '3A96DD'; DarkRed = 'C50F1F'; DarkMagenta = '881798'; DarkYellow = 'C19C00'
              Gray = 'CCCCCC'; DarkGray = '767676'; Blue = '3B78FF'; Green = '16C60C'; Cyan = '61D6D6'; Red = 'E74856'; Magenta = 'B4009E'; Yellow = 'F9F1A5'; White = 'F2F2F2' }
    $lum = { param($h) $v = foreach ($i in 0..2) { $c = [Convert]::ToInt32($h.Substring($i * 2, 2), 16) / 255.0; if ($c -le 0.03928) { $c / 12.92 } else { [Math]::Pow(($c + 0.055) / 1.055, 2.4) } }; 0.2126 * $v[0] + 0.7152 * $v[1] + 0.0722 * $v[2] }
    $razao = { param($a, $b) $x = & $lum $a; $y = & $lum $b; ([Math]::Max($x, $y) + 0.05) / ([Math]::Min($x, $y) + 0.05) }
    $ok = $true
    foreach ($f in @('White', 'Gray', 'Yellow')) {
        foreach ($c in @('Green', 'Yellow', 'Red', 'Cyan', 'Blue', 'Magenta', 'White', 'Gray', 'DarkGray', 'DarkCyan', 'DarkYellow')) {
            $r = Get-CorParaFundo -Cor $c -Fundo $f
            if ($r -ne 'Padrao' -and (-not $pal.ContainsKey($r) -or (& $razao $pal[$r] $pal[$f]) -lt 4.5)) { $ok = $false; Write-Host ("      {0} sobre {1} -> {2} abaixo de 4,5:1" -f $c, $f, $r) -ForegroundColor Yellow }
        }
        if ((Get-CorParaFundo -Cor 'Padrao' -Fundo $f) -ne 'Padrao') { $ok = $false }
    }
    # casos conhecidos (Campbell): amarelo some no branco; falha continua vermelha onde DarkRed alcança 4,5:1; títulos em DarkBlue
    if ((Get-CorParaFundo -Cor 'Yellow' -Fundo 'White') -ne 'Padrao' -or (Get-CorParaFundo -Cor 'Red' -Fundo 'White') -ne 'DarkRed' -or
        (Get-CorParaFundo -Cor 'Red' -Fundo 'Yellow') -ne 'DarkRed' -or (Get-CorParaFundo -Cor 'Cyan' -Fundo 'White') -ne 'DarkBlue' -or (Get-CorParaFundo -Cor 'Green' -Fundo 'White') -ne 'Padrao') { $ok = $false }
    foreach ($f in @('Black', 'DarkBlue', 'DarkMagenta', '')) { foreach ($c in @('Green', 'Yellow', 'Red', 'Cyan', 'Padrao')) { if ((Get-CorParaFundo -Cor $c -Fundo $f) -ne $c) { $ok = $false } } }
    # a cor só reforça: todo nível com cor própria tem marcador textual não vazio
    foreach ($k in @($Script:PainelCores.Keys)) { if ($k -notin @('Neutro', 'Estrutura') -and -not "$($Script:PainelMarcadores[$k])") { $ok = $false } }
    $ok }
Test-Caso -Id 'Q4.16' -Tipo Regressao 'Adaptador Write-Host: em fundo claro TODAS as telas trocam a cor ilegível (amarelo some); fundo escuro inalterado; texto e -NoNewline preservados' {
    if (-not (Test-FuncaoExiste 'Get-FundoConsole')) { return $false }
    $cap = { param($Bloco) @(Get-RegistrosConsole -ManterSilencioso $Bloco) | Select-Object -First 1 }   # 7.7 — REGISTRO de console (objeto: texto, cor, sem quebra)
    $antes = $env:NO_COLOR; $env:NO_COLOR = $null   # o ambiente de execução pode definir NO_COLOR (Q4.17 cobre esse caso)
    try {
        Set-Mock 'Get-FundoConsole' { 'White' }
        $a = & $cap { Write-Host '  [AVISO] texto de confirmação' -ForegroundColor Yellow }
        $b = & $cap { Write-Host 'SEM BACKUP' -ForegroundColor Red -NoNewline }
        $c = & $cap { Write-Host 'sem cor' }
        Set-Mock 'Get-FundoConsole' { 'Black' }
        $d = & $cap { Write-Host 'aviso' -ForegroundColor Yellow }
        Set-Mock 'Get-FundoConsole' { '' }
        $e = & $cap { Write-Host 'sem console' -ForegroundColor Yellow }
    } finally { $env:NO_COLOR = $antes }
    # sem -ForegroundColor o registro traz a cor padrão do host: "cor padrão" = a mesma de um Write-Host sem cor
    ($a.Cor -eq $c.Cor) -and ($a.Cor -ne 'Yellow') -and ($a.Texto -ceq '  [AVISO] texto de confirmação') -and
    ($b.Cor -eq 'DarkRed') -and ($b.SemQuebra -eq $true) -and ($c.Texto -ceq 'sem cor') -and ($d.Cor -eq 'Yellow') -and ($e.Cor -eq 'Yellow') }
Test-Caso -Id 'Q4.17' -Tipo Regressao 'NO_COLOR definido: nenhuma cor em nenhuma tela (fundo invisível ao script, ex.: Windows Terminal claro); vazio ou ausente: cores normais' {
    if (-not (Test-FuncaoExiste 'Get-FundoConsole')) { return $false }
    $cap = { param($Bloco) @(Get-RegistrosConsole -ManterSilencioso $Bloco) | Select-Object -First 1 }   # 7.7 — REGISTRO de console (objeto)
    Set-Mock 'Get-FundoConsole' { 'Black' }
    $antes = $env:NO_COLOR
    try {
        $env:NO_COLOR = '1'
        $a = & $cap { Write-Host '[FALHA] x' -ForegroundColor Red }; $b = & $cap { Write-Host 'base' }
        $env:NO_COLOR = ''
        $c = & $cap { Write-Host '[FALHA] x' -ForegroundColor Red }
    } finally { $env:NO_COLOR = $antes }
    ($a.Cor -eq $b.Cor) -and ($a.Cor -ne 'Red') -and ($a.Texto -ceq '[FALHA] x') -and ($c.Cor -eq 'Red') }
}

# =============================================================================
if (Test-Grupo 'Q5') {
Write-Host ''; Write-Host '=== Q5 — HARNESS: LIMPEZA VALIDADA E DETECTOR DE IMPUREZA ===' -ForegroundColor Cyan
Test-Caso -Id 'Q5.1' -Tipo Regressao 'Remoção recursiva só da pasta da sandbox: recusa raiz, perfil, pasta fora do temporário e nome fora do padrão' {
    if (-not (Test-FuncaoExiste 'Test-CaminhoRemocaoSandbox')) { return $false }
    $tmp = [IO.Path]::GetTempPath()
    (Test-CaminhoRemocaoSandbox -Caminho $Script:H.TmpBase) -and
    -not (Test-CaminhoRemocaoSandbox -Caminho 'C:\') -and -not (Test-CaminhoRemocaoSandbox -Caminho $env:USERPROFILE) -and
    -not (Test-CaminhoRemocaoSandbox -Caminho $tmp) -and -not (Test-CaminhoRemocaoSandbox -Caminho (Join-Path $tmp 'qualquer_coisa')) -and
    -not (Test-CaminhoRemocaoSandbox -Caminho 'relativo_12345678') -and -not (Test-CaminhoRemocaoSandbox -Caminho ($Script:H.TmpBase + '\..\..')) }
Test-Caso -Id 'Q5.2' -Tipo Regressao 'Detector de impureza aponta .NET estático, comando qualificado por módulo, invocação dinâmica e .Invoke()' {
    if (-not (Test-FuncaoExiste 'Get-ImpurezasFuncao')) { return $false }
    $casos = [ordered]@{
        'function F1 { [IO.File]::Delete("x") }' = $true
        'function F2 { Microsoft.PowerShell.Management\Remove-Item -LiteralPath x }' = $true
        'function F3 { param($x) & $x }' = $true
        'function F4 { $b = { 1 }; $b.Invoke() }' = $true
        'function F5 { $s = [scriptblock]::Create("1"); & $s }' = $true
        'function F6 { Invoke-Expression "1" }' = $true
        'function F7 { $Host.UI.RawUI.WindowSize }' = $true
        'function F8 { $b = { param($a) $a + 1 }; & $b 2; [Math]::Max(1, 2); "a".PadRight(3) }' = $false
    }
    $ok = $true
    foreach ($src in $casos.Keys) {
        $tk = $null; $er = $null; $ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$tk, [ref]$er)
        $fn = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
        $imp = @(Get-ImpurezasFuncao -Funcao $fn -Permitidos @('ForEach-Object'))
        if (($imp.Count -gt 0) -ne $casos[$src]) { $ok = $false; Write-Host ("      detector errou em: {0} -> {1}" -f $src, ($imp -join '; ')) -ForegroundColor Yellow }
    }
    $ok }
}

# =============================================================================
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
