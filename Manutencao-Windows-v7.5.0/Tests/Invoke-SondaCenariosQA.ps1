#Requires -Version 5.1
<#
.SYNOPSIS
    Sonda dos três cenários-título do relatório de QA da v7.4.0-rc2: imprime
    e grava (JSON) os VALORES obtidos — não só aprovado/reprovado.

.DESCRIPTION
    Mesmos cenários dos casos Q1.1, Q2.1 e Q3.1 de Invoke-TestesQA.ps1, sob a
    sandbox de Tests\Harness.ps1 (somente mocks e dados fictícios):
      QA-01  sincronização realizada há 10 s; relógio de PAREDE salta +2 anos;
             medição de desvio indisponível;
      QA-02  Get-StatusAgregadoDiagnostico só com a fonte TPM;
      QA-03  Get-BloqueioDependencia só com a fonte Servicos;
      QA-04  (rc4, análise crítica da rc3) sem âncora, 12:00:00Z/monotônico
             1000; DURANTE a medição de desvio o relógio de parede avança 2
             anos e o monotônico 6 s; a medição devolve desvio 0 com amostras
             anteriores ao salto (vinculadas ao relógio da época).
    Serve para comparar versões (-ScriptPath de outra versão). Não é suíte:
    não tem critério de aprovação nem entra no gate.

.EXAMPLE
    .\Invoke-SondaCenariosQA.ps1 -ScriptPath ..\..\v7.4.0-rc2\Manutencao-Windows.ps1 -ArquivoResultado sonda-rc2.json
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado
)
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'SondaQA'
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwsonda'
$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) }

# QA-01
$T0 = [datetime]::SpecifyKind([datetime]'2026-09-26T12:00:00', [DateTimeKind]::Utc)
$Script:Estado.RunId = 'TESTE0000001'; $Script:Config = Get-DefaultConfig
$Script:ReferenciaTempo = $null; $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.ReferenciaTemporalValidaAteSeg = $null
$Script:RelogioFixoUtc = $T0.AddSeconds(10); $Script:MonoAgora = 1000.0; $Script:Medicoes = 0
Set-Mock 'Get-SegundosMonotonicos' { return $Script:MonoAgora }
Set-Mock 'Get-FonteHoraAtual' { return 'time.windows.com,0x8' }
Set-Mock 'Measure-DesvioRelogio' { $Script:Medicoes++; [pscustomobject]@{ Medido = $false; DesvioSegundos = $null; Servidor = $null; Amostras = 0; Erro = 'sem resposta NTP (simulado)' } }
$Script:Estado.Hora = [pscustomobject]@{ RunId = 'TESTE0000001'; Origem = 'Preparacao'; Tentado = $true; Realizado = $true; Simulado = $false; FonteDepois = 'time.windows.com'; CodigoResync = 0; ConcluidoEmSeg = 990.0; ValidadoUtc = $T0 }
$r1 = Test-ReferenciaTemporal -Perfis @()
$Script:RelogioFixoUtc = $T0.AddYears(2).AddSeconds(20); $Script:MonoAgora = 1010.0; $Script:Medicoes = 0
$r2 = Test-ReferenciaTemporal -Perfis @()
$qa01 = [pscustomobject]@{
    Cenario = 'sincronização há 10 s; relógio de parede +2 anos; medição indisponível'
    ConfiavelAntesDoSalto = [bool]$r1; ConfiavelDepoisDoSalto = [bool]$r2
    AncoraUtc = $(if ($Script:ReferenciaTempo) { ([datetime]$Script:ReferenciaTempo.Utc).ToString('o') } else { $null })
    AgoraUtc = (Get-AgoraUtc).ToString('o'); Vigente = [bool](Test-ReferenciaTemporalVigente); MedicoesDepoisDoSalto = $Script:Medicoes
    Motivo = "$($Script:Estado.MotivoReferenciaTemporal)" }
# QA-02
$ag = Get-StatusAgregadoDiagnostico -Fontes ([ordered]@{ TPM = [pscustomobject]@{ Nome = 'TPM'; Rotulo = 'TPM'; Detalhe = ''; Estado = 'Consultada'; Principal = $true } })
$qa02 = [pscustomobject]@{ Cenario = 'só a fonte TPM (consultada)'; Status = "$($ag.Status)"; Realizado = [bool]$ag.Realizado; Motivo = "$($ag.Motivo)" }
# QA-03
$deps = [pscustomobject]@{ PorSid = @{}; NaoResolvidos = @(); Completo = $true; Mapa = @{}
    Fontes = [ordered]@{ Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null } } }
$m = @(Get-BloqueioDependencia -Dependencias $deps -Sid 'S-1-5-21-1-1-1-1005' -Tipo 'Local')
$qa03 = [pscustomobject]@{ Cenario = 'só a fonte Servicos (consultada); Tarefas ausente'; Motivos = @($m | ForEach-Object { "$_" }); QuantidadeMotivos = $m.Count }
# QA-04 (rc4)
$Script:ReferenciaTempo = $null; $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.ReferenciaTemporalValidaAteSeg = $null; $Script:Estado.Hora = $null
$Script:RelogioFixoUtc = $T0; $Script:MonoAgora = 1000.0; $Script:Medicoes = 0
Set-Mock 'Measure-DesvioRelogio' { $Script:Medicoes++
    $p = $Script:RelogioFixoUtc; $m = $Script:MonoAgora
    $am = @(foreach ($k in 1..3) { [pscustomobject]@{ Indice = $k; DesvioSeg = 0.0; ParedeAntesUtc = $p; MonoAntes = $m; ParedeDepoisUtc = $p; MonoDepois = $m } })
    $Script:RelogioFixoUtc = $p.AddYears(2); $Script:MonoAgora = $m + 6
    [pscustomobject]@{ Medido = $true; DesvioSegundos = 0.0; Servidor = 'ntp.exemplo'; Amostras = 3; AmostrasDetalhe = $am; Erro = $null } }
$r4 = Test-ReferenciaTemporal -Perfis @()
$uso = [pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = $T0.AddDays(-1); DiasInatividade = 1; DiasInatividadeExato = 1.0; FonteConfiavel = 'sonda' }
$ina = Test-InatividadeExcedida -Uso $uso -Dias 365
$qa04 = [pscustomobject]@{
    Cenario = 'sem âncora; durante a medição: parede +2 anos, monotônico +6 s; desvio 0 de amostras anteriores ao salto'
    Confiavel = [bool]$r4; Vigente = [bool](Test-ReferenciaTemporalVigente)
    AncoraUtc = $(if ($Script:ReferenciaTempo) { ([datetime]$Script:ReferenciaTempo.Utc).ToString('o') } else { $null })
    PerfilUsadoOntemExcede365 = [bool]$ina.Excedida; CodigoInatividade = "$($ina.Codigo)"; Motivo = "$($Script:Estado.MotivoReferenciaTemporal)" }
Remove-SandboxTmp

$res = [pscustomobject]@{ Suite = 'SondaQA'; Script = (Split-Path $ScriptPath -Leaf); ScriptSha256 = (Get-FileHash -LiteralPath $ScriptPath -Algorithm SHA256).Hash
    Versao = "$($Script:Versao)"; PowerShell = "$($PSVersionTable.PSVersion)"; Edicao = "$($PSVersionTable.PSEdition)"; DataUtc = (Get-Date).ToUniversalTime().ToString('o')
    QA01 = $qa01; QA02 = $qa02; QA03 = $qa03; QA04 = $qa04 }
$res | ConvertTo-Json -Depth 5
if ($ArquivoResultado) { [IO.File]::WriteAllText($ArquivoResultado, ($res | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding($false))) }
