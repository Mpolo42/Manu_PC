#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 8.0.0 — ANÁLISE DE PROBLEMAS (opção 17: Privado\28-Analise-Leituras, 28b-Analise-Decisoes e
    28c-Analise-Tela-Relatorio), o ÍNDICE DE SAÚDE e o GUIA DAS OPÇÕES (30-Saude-Guia) e o painel do relatório HTML
    (20c-Relatorio-Painel): decisões puras com fixturas FICTÍCIAS nos limites exatos, leituras com o despacho simulado
    (nada lê o Windows de verdade), a orquestração (log só INFO e genérico, nenhum módulo registrado), a tela nas
    larguras, o relatório (snapshot esquema 7, JSON e HTML) e a telemetria (nome de dispositivo e atendimento mascarados).

.DESCRIPTION
    Grupos (suíte própria, Analise800, ao lado de Atendimento800, Qualidade800 e Revisao800):
      D  decisões puras (28b): os cenários completos (com problemas, saudável e sem leitura nenhuma) e cada limite dos
         dois lados — desligamentos, telas azuis, WHEA, disco, limitação, aplicativos, inicialização, desempenho,
         proteção, energia, periféricos e privacidade; datas pelo INSTANTE (ISO e [datetime]); fonte ou parte não lida =
         "não verificado" (nunca "sem problemas");
      L  leituras (28): o despacho comum simulado (prazos; SID só para os periféricos; letra do sistema só para a
         energia), o contrato estático dos blocos (somente leitura, sem estado do módulo) e Get-SidContaSessao;
      O  orquestração e tela: Start-AnaliseProblemas (leituras simuladas; log só INFO e genérico; nenhum módulo; falhas
         viram "não verificado"), a tela nas larguras (<= L-1) e o caminho único das leituras e telas novas;
      H  índice de saúde (fórmula, teto 84 com falha, piso 0, faixas, cobertura, "não avaliado") e o guia das opções
         (as 20 entradas = o menu; "?", "?17" e "?99");
      R  relatório e privacidade: snapshot esquema 7 (só acréscimos), JSON, HTML (painel, seções escapadas, nenhum script
         novo; "não verificado" nunca vira "sem problemas") e telemetria (nomes e textos mascarados);
      S  estrutura das partes, pureza e guardas do Harness.
    Tipos: Positivo, Regressao, Reproducao (defeito achado nesta rodada: falha sem a correção), Contrato.
    Exige %TEMP% sem nomes curtos 8.3 ("~1") para as junções da sandbox.

.EXAMPLE
    .\Invoke-TestesAnalise800.ps1
    .\Invoke-TestesAnalise800.ps1 -Grupos D -Detalhado
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('D', 'L', 'O', 'H', 'R', 'S'),
    [switch]$Detalhado
)

$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Analise800'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('D', 'L', 'O', 'H', 'R', 'S') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw800analise'
# um erro que interrompe a suíte também apaga a sandbox (como no Regressao.Tests.ps1)
trap { Remove-SandboxTmp; break }
. (Join-Path $raizTestes 'TelaObjetos.ps1')
. (Join-Path $raizTestes 'Fixturas-Analise800.ps1')
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
Write-Host ("Script: {0} | importação: {1} ({2} definições) | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $plano.Definicoes, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false; $Modo = 'Interativo'
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $RelatorioHtml = $false; $LogPath = $null; $ConfigPath = $null
$Script:WriteLogRealT = ${function:Write-Log}   # o Write-Log REAL (O2: $Script:Mensagens e os contadores)
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
$raiz = Split-Path -Parent $ScriptPath
$Script:PrivT = Join-Path $raiz 'Modulo\ManutencaoWindows\Privado'
$Script:Rel800 = '8.0.0-analista-suporte'
$Script:SegurancaInicialT = $Script:Estado.Seguranca

# ---------------------------------------------------------------------------
# Infraestrutura (fixturas FICTÍCIAS de Fixturas-Analise800.ps1; "agora" = $Script:AgoraAnaliseT)
# ---------------------------------------------------------------------------
$Script:EstOkT = [pscustomobject]@{ Estado = 'Consultada'; Erro = $null }
$Script:ChamadoSecretoT = 'INC-SECRETO-800'; $Script:ObsSecretaT = 'observação secreta do usuário'
# o que NUNCA sai do computador (telemetria) nem vai para o log
$Script:SegredosT = @($Script:CameraSecretaT, $Script:UsuarioSecretoT, $Script:ChamadoSecretoT, $Script:ObsSecretaT)

function Test-TudoT { param([System.Collections.IDictionary]$Partes, [string]$Diag = '')
    $ruins = @($Partes.Keys | Where-Object { -not $Partes[$_] })
    if ($ruins.Count) { Write-Host ('      falhou: {0}{1}' -f ($ruins -join ', '), $(if ($Diag) { ' | ' + $Diag } else { '' })) -ForegroundColor Yellow }
    return ($ruins.Count -eq 0) }
# texto de cada linha pelos SEGMENTOS (Get-TextosSegmentos, TelaObjetos.ps1), nunca -join de .T
function Get-LinhasTextoT { param($Linhas) @(@($Linhas) | ForEach-Object { (Get-TextosSegmentos $_) -join '' }) }
function Get-TextoCorridoT { param($Linhas) ((@(Get-LinhasTextoT $Linhas) -join ' ') -replace '\s+', ' ') }
function Get-LargasT { param($Linhas, [int]$L) @(@($Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($L - 1) }).Count }
function Get-AchT { param($Lista, [string]$Nivel = '', [string]$Padrao = '') @(@($Lista) | Where-Object { $_ -and (-not $Nivel -or "$($_.Nivel)" -ceq $Nivel) -and (-not $Padrao -or "$($_.Texto)" -cmatch $Padrao) }) }
function Test-AchT { param($Lista, [string]$Nivel = '', [string]$Padrao = '', [int]$N = 1) return (@(Get-AchT $Lista $Nivel $Padrao).Count -eq $N) }
function Get-VazamentosT { param([string[]]$Textos, [string[]]$Proibidos = $Script:SegredosT)
    @(foreach ($t in @($Textos)) { foreach ($p in @($Proibidos)) { if ("$t".IndexOf($p, [StringComparison]::OrdinalIgnoreCase) -ge 0) { '{0} em "{1}"' -f $p, $t } } }) }
function Get-TodosAchadosT { param($M) @(@(Get-AreasAnalise -Modelo $M) | ForEach-Object { @($_.Achados) } | Where-Object { $_ }) }
function Get-ContagensT { param($Lista) $c = [ordered]@{}; foreach ($n in @('Falha', 'Atencao', 'Pendente', 'SemDado', 'Conforme', 'Info')) { $c[$n] = @(@($Lista) | Where-Object { "$($_.Nivel)" -ceq $n }).Count }; ($c.Keys | ForEach-Object { '{0}={1}' -f $_, $c[$_] }) -join ' ' }
# datas como o bloco REAL devolve (ISO 8601 em UTC) — $H horas antes de "agora"
function Get-IsoT { param([double]$H) $Script:AgoraAnaliseT.AddHours(-$H).ToString('o', [Globalization.CultureInfo]::InvariantCulture) }
function New-ParteT { param([object[]]$Itens = @()) [pscustomobject]@{ Lido = $true; Erro = $null; Itens = @($Itens) } }
function New-ParteFalhaT { param([string]$Erro = 'Acesso negado (0x80070005).') [pscustomobject]@{ Lido = $false; Erro = $Erro; Itens = @() } }
# fonte de eventos SAUDÁVEL com as partes de -Partes trocadas
function New-EvT { param([hashtable]$Partes = @{}) $b = New-EventosT -Cenario 'Saudavel'; foreach ($k in @($Partes.Keys)) { $b.$k = $Partes[$k] }; return $b }
function Get-AchEstabT { param([hashtable]$Partes = @{}) @((ConvertTo-EstabilidadeAnalise -Bruto (New-EvT $Partes) -Estado $Script:EstOkT).Achados) }

function Reset-CenarioA {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear()
    $Script:Config = Get-DefaultConfig
    $Script:Ambiente = [pscustomobject]@{ Administrador = $true; Computador = 'PC-TESTE'; Usuario = 'tecnico' }
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false; $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.ConfigDegradada = $false
    $Script:Estado.LogFile = $null; $Script:Estado.JsonFile = $null; $Script:Estado.ModulosSolicitados = $null; $Script:Estado.Identidade = $null
    $Script:Estado.Equipamento = $null; $Script:Estado.Analise = $null; $Script:Estado.Programas = $null; $Script:Estado.Atendimento = $null
    $Script:Estado.Seguranca = $Script:SegurancaInicialT
    $Script:Modulos.Clear(); $Script:ModulosDetalhe.Clear(); $Script:Mensagens = @{ Erros = @(); Avisos = @() }
    $Script:NaoPausar = $true; $Script:Silencioso = $true
    $Script:RelogioFixoUtc = $Script:AgoraAnaliseT
    $Script:TelasT = New-Object System.Collections.ArrayList
    Set-Mock 'Write-LinhasTela' { param($Linhas) [void]$Script:TelasT.Add(@($Linhas)) }
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 120; Altura = 40 } }
    Set-Mock 'Clear-Host' { Add-Chamada 'Limpou' }
}
function Reset-CenarioRelA {
    Reset-CenarioA
    $Script:Estado.RunId = 'TESTE0008000'; $Script:Estado.Inicio = Get-Date; $Script:Estado.Termino = $null; $Script:Estado.StatusFinal = $null
    Set-EvidenciaTemporalTeste -Utc $Script:AgoraAnaliseT
}
function Get-ModeloT { param([string]$Cenario = 'Problemas', [string]$Modo = 'Paralelo') Get-ModeloAnalise -Leituras (New-LeiturasAnaliseT -Cenario $Cenario -Modo $Modo) -AgoraUtc $Script:AgoraAnaliseT -Segundos 3.2 }
Reset-CenarioA

# =============================================================================
#  D — DECISÕES PURAS (28b)
# =============================================================================
if (Test-Grupo 'D') {
Write-Host ''; Write-Host '=== D — DECISÕES PURAS: CENÁRIOS E CADA LIMITE DOS DOIS LADOS ===' -ForegroundColor Cyan

Test-Caso -Id 'D1' -Tipo Positivo 'Cenário COM PROBLEMAS (todas as fontes lidas): 10 falhas, 11 avisos, 1 conforme e 3 informações, cada um na área certa com o texto exato; resumo "Falha"; o dispositivo com erro mostra a DESCRIÇÃO do código (nunca "@{...}"); o desconectado (código 45) fica de fora' {
    Reset-CenarioA
    $m = Get-ModeloT 'Problemas'; $t = Get-TodosAchadosT $m
    $esp = @(
        @('Estabilidade', 'Falha', '^4 desligamento\(s\) inesperado\(s\) em 30 dias \(1 com tela azul\)$'), @('Estabilidade', 'Falha', '^2 tela\(s\) azul\(is\) em 30 dias$'),
        @('Estabilidade', 'Falha', '^1 erro\(s\) de hardware não corrigido\(s\) \(WHEA\) em 30 dias$'), @('Estabilidade', 'Falha', '^6 evento\(s\) de erro de disco ou de sistema de arquivos em 30 dias$'),
        @('Estabilidade', 'Atencao', '^Processador limitado pelo firmware 12 vez\(es\) em 30 dias$'), @('Aplicativos', 'Atencao', '^OUTLOOK\.EXE parou 4 vez\(es\) em 7 dias$'),
        @('Aplicativos', 'Info', '^1 aplicativo\(s\) a mais parou\(aram\) em 7 dias$'), @('Inicializacao', 'Atencao', '^Inicialização lenta: mediana de 185 s nas últimas 1 medição\(ões\)$'),
        @('Desempenho', 'Atencao', '^Processador em 92[.,]5% na amostra de 5 s$'), @('Desempenho', 'Falha', '^Memória em uso: 98% de 4[.,]00 GB$'),
        @('Desempenho', 'Atencao', '^Disco ocupado 97[.,]5% do tempo na amostra de 5 s$'), @('Protecao', 'Falha', '^Nenhum antivírus ativo na Central de Segurança$'),
        @('Protecao', 'Falha', '^Proteção em tempo real do Microsoft Defender desligada$'), @('Protecao', 'Falha', '^Assinaturas do Microsoft Defender com 9 dia\(s\)$'),
        @('Protecao', 'Atencao', '^Firewall do Windows desligado no perfil Particular$'), @('Protecao', 'Atencao', '^Administradores elevam sem aviso do UAC$'),
        @('Energia', 'Info', '^Plano de energia: Economia de energia \(na bateria\)$'), @('Energia', 'Atencao', '^Na bateria com 12% de carga$'),
        @('Energia', 'Atencao', '^Windows em disco rotacional \(HDD\)$'), @('Perifericos', 'Falha', '^Serviço Áudio do Windows \(Audiosrv\) parado$'),
        @('Perifericos', 'Falha', ('^' + [regex]::Escape($Script:CameraSecretaT) + ': driver não instalado$')), @('Perifericos', 'Conforme', '^1 dispositivo\(s\) de áudio sem erro$'),
        @('Perifericos', 'Atencao', '^Acesso à câmera desligado para o usuário da sessão$'), @('Perifericos', 'Atencao', '^Microfone bloqueado por política da empresa$'),
        @('Perifericos', 'Info', '^Câmera em uso agora por: Teams\.exe$'))
    $faltam = @(foreach ($e in $esp) { if (@($t | Where-Object { "$($_.Area)" -ceq $e[0] -and "$($_.Nivel)" -ceq $e[1] -and "$($_.Texto)" -cmatch $e[2] }).Count -ne 1) { '{0}/{1}/{2}' -f $e[0], $e[1], $e[2] } })
    Test-TudoT ([ordered]@{ exatos = ($faltam.Count -eq 0); total = ($t.Count -eq $esp.Count); contagens = ((Get-ContagensT $t) -ceq 'Falha=10 Atencao=11 Pendente=0 SemDado=0 Conforme=1 Info=3')
        resumo = ("$($m.Resumo.Nivel)" -ceq 'Falha') -and ("$($m.Resumo.Texto)" -cmatch '^10 falha\(s\) · 11 aviso\(s\)$')
        fontes = ((@($m.Fontes.PSObject.Properties | ForEach-Object { '{0}={1}' -f $_.Name, $_.Value.Estado }) -join ',') -ceq 'Eventos=Consultada,Desempenho=Consultada,Protecao=Consultada,Energia=Consultada,Perifericos=Consultada')
        semObjetoNoTexto = (@($t | Where-Object { "$($_.Texto)$($_.Evidencia)$($_.ProximoPasso)" -match '@\{' }).Count -eq 0)
        semDesconectado = (@($t | Where-Object { "$($_.Texto)" -match 'Microfone USB desconectado' }).Count -eq 0) -and ($m.Perifericos.ComErro.Count -eq 1) }) ('faltam: ' + ($faltam -join ' | ') + ' | ' + (Get-ContagensT $t)) }

Test-Caso -Id 'D2' -Tipo Positivo 'Cenário SAUDÁVEL: nenhuma falha, aviso, pendência ou "não verificado"; 18 conformes e 1 informação (o reinício pedido pelo svchost); resumo "Conforme" com "nada a corrigir"' {
    $m = Get-ModeloT 'Saudavel'; $t = Get-TodosAchadosT $m
    Test-TudoT ([ordered]@{ contagens = ((Get-ContagensT $t) -ceq 'Falha=0 Atencao=0 Pendente=0 SemDado=0 Conforme=18 Info=1')
        resumo = ("$($m.Resumo.Nivel)" -ceq 'Conforme') -and ("$($m.Resumo.Texto)" -ceq 'nada a corrigir')
        info = Test-AchT $t 'Info' '^1 reinício\(s\) ou desligamento\(s\) pedido\(s\) em 30 dias$'
        cameraPermitida = Test-AchT $t 'Conforme' '^Câmera e microfone permitidos \(política, computador e o usuário da sessão\)$' }) (Get-ContagensT $t) }

Test-Caso -Id 'D3' -Tipo Regressao 'Cenário SEM LEITURA (tempo esgotado, sem privilégio, classe inválida, acesso negado e fonte não executada): UMA linha "não verificado" por área de fonte, com o motivo de cada estado; aplicativos e inicialização sem linha própria (a da estabilidade cobre); NADA conforme nem "Nenhum..." — falta de leitura nunca vira "sem problemas"' {
    $m = Get-ModeloT 'SemLeitura'; $t = Get-TodosAchadosT $m
    $esp = [ordered]@{ Estabilidade = 'Eventos do sistema (estabilidade, aplicativos e inicialização): não verificado — tempo limite esgotado'
        Desempenho = 'Desempenho (amostra de 5 s): não verificado — exige administrador'
        Protecao = 'Proteção (antivírus, firewall e UAC): não verificado — a consulta falhou: Classe inválida (0x80041010).'
        Energia = 'Energia e disco do sistema: não verificado — exige administrador'
        Perifericos = 'Áudio, câmera e microfone: não verificado — a consulta falhou: não executada' }
    $areas = @(Get-AreasAnalise -Modelo $m)
    $ruins = @(foreach ($a in $areas) { $txt = @($a.Achados | ForEach-Object { "$($_.Nivel)|$($_.Texto)" }) -join ' / '
        $e = if ($esp.Contains($a.Area)) { 'SemDado|' + $esp[$a.Area] } else { '' }
        if ($txt -cne $e) { '{0}: [{1}]' -f $a.Area, $txt } })
    Test-TudoT ([ordered]@{ porArea = ($ruins.Count -eq 0); ordem = ((@($areas | ForEach-Object { $_.Area }) -join ',') -ceq 'Estabilidade,Aplicativos,Inicializacao,Desempenho,Protecao,Energia,Perifericos')
        resumo = ("$($m.Resumo.Nivel)" -ceq 'SemDado') -and ("$($m.Resumo.Texto)" -ceq '5 não verificado(s)')
        nadaConforme = (@($t | Where-Object { "$($_.Nivel)" -ne 'SemDado' -or "$($_.Texto)" -match '^Nenhum' }).Count -eq 0)
        estados = ((@($m.Fontes.PSObject.Properties | ForEach-Object { '{0}={1}' -f $_.Name, $_.Value.Estado }) -join ',') -ceq 'Eventos=TempoEsgotado,Desempenho=SemPrivilegio,Protecao=Falhou,Energia=SemPrivilegio,Perifericos=Falhou') }) ($ruins -join ' | ') }

Test-Caso -Id 'D4' -Tipo Positivo 'Desligamentos inesperados: o MAIOR entre os eventos 41 e 6008 (nunca a soma); 0 = conforme; 1 e 2 = aviso; 3 = falha (DesligamentosFalha); a evidência conta os dois e traz o mais recente; sem tela azul, o próximo passo aponta energia; o 1074 (pedido) é informação com o processo' {
    $d = { param([int]$Id, [double]$H, $Bc = $null, $Pr = $null) [pscustomobject]@{ Id = $Id; DataUtc = (Get-IsoT $H); BugCheck = $Bc; Processo = $Pr } }
    $a0 = Get-AchEstabT @{ Desligamentos = (New-ParteT @()) }
    $a1 = Get-AchEstabT @{ Desligamentos = (New-ParteT @((& $d 41 5))) }
    $a2 = Get-AchEstabT @{ Desligamentos = (New-ParteT @((& $d 41 5), (& $d 41 9))) }
    $a3 = Get-AchEstabT @{ Desligamentos = (New-ParteT @((& $d 41 5), (& $d 41 9), (& $d 41 30))) }
    $mx = Get-AchEstabT @{ Desligamentos = (New-ParteT @((& $d 41 50), (& $d 6008 3), (& $d 6008 70))) }
    $pd = Get-AchEstabT @{ Desligamentos = (New-ParteT @((& $d 1074 5 $null 'C:\App\atualizador.exe'), (& $d 1074 8 $null 'C:\App\atualizador.exe'))) }
    $x = @(Get-AchT $mx 'Atencao' '^2 desligamento'); $u1 = @(Get-AchT $a1 'Atencao' '^1 desligamento'); $p = @(Get-AchT $pd 'Info' 'pedido')
    Test-TudoT ([ordered]@{
        zero = (Test-AchT $a0 'Conforme' '^Nenhum desligamento inesperado em 30 dias\.$') -and (@(Get-AchT $a0 '' 'inesperado\(s\)').Count -eq 0)
        um = ($u1.Count -eq 1) -and ("$($u1[0].Texto)" -ceq '1 desligamento(s) inesperado(s) em 30 dias') -and ("$($u1[0].ProximoPasso)" -cmatch '^Sem tela azul costuma ser energia')
        dois = Test-AchT $a2 'Atencao' '^2 desligamento\(s\) inesperado\(s\) em 30 dias$'
        tres = Test-AchT $a3 'Falha' '^3 desligamento\(s\) inesperado\(s\) em 30 dias$'
        maiorNaoSoma = ($x.Count -eq 1) -and ("$($x[0].Evidencia)" -ceq ('evento 41 (Kernel-Power): 1 · evento 6008: 2 · último em {0}' -f (Format-DataEquipamento (Get-IsoT 3))))
        pedido = ($p.Count -eq 1) -and ("$($p[0].Texto)" -ceq '2 reinício(s) ou desligamento(s) pedido(s) em 30 dias') -and ("$($p[0].Evidencia)" -ceq 'pedidos por: C:\App\atualizador.exe (2)') -and
                 (Test-AchT $pd 'Conforme' '^Nenhum desligamento inesperado')
        limite = ($Script:LimitesAnalise.DesligamentosFalha -eq 3) }) }

Test-Caso -Id 'D5' -Tipo Positivo 'Telas azuis e WHEA: tela azul é SEMPRE falha — pelo WER (1001) ou, sem ele, pelo 41 com código de parada (o desligamento passa a dizer "com tela azul") —, com o código mais frequente, o nome e a dica da família; código em minúsculas normalizado; WHEA não corrigido (nível 1 ou 2) = falha; só corrigido (nível 3) = aviso; nenhum = conforme' {
    $d41 = [pscustomobject]@{ Id = 41; DataUtc = (Get-IsoT 4); BugCheck = '0x0000001a'; Processo = $null }
    $so41 = Get-AchEstabT @{ Desligamentos = (New-ParteT @($d41)); TelasAzuis = (New-ParteT @()) }
    $wer = Get-AchEstabT @{ TelasAzuis = (New-ParteT @([pscustomobject]@{ DataUtc = (Get-IsoT 2); Codigo = '0x0000000a' }, [pscustomobject]@{ DataUtc = (Get-IsoT 30); Codigo = '0x0000000A' },
                                                       [pscustomobject]@{ DataUtc = (Get-IsoT 60); Codigo = '0x000000EF' })) }
    $w1 = Get-AchEstabT @{ Whea = (New-ParteT @([pscustomobject]@{ Id = 1; Nivel = 1; DataUtc = (Get-IsoT 5) })) }
    $w3 = Get-AchEstabT @{ Whea = (New-ParteT @([pscustomobject]@{ Id = 19; Nivel = 3; DataUtc = (Get-IsoT 5) }, [pscustomobject]@{ Id = 19; Nivel = 3; DataUtc = (Get-IsoT 6) })) }
    $t41 = @(Get-AchT $so41 'Falha' '^1 tela\(s\) azul\(is\) em 30 dias$'); $tw = @(Get-AchT $wer 'Falha' '^3 tela\(s\) azul\(is\) em 30 dias$'); $base = Get-AchEstabT @{}
    Test-TudoT ([ordered]@{
        pelo41 = ($t41.Count -eq 1) -and ("$($t41[0].Evidencia)" -cmatch '^0x0000001A MEMORY_MANAGEMENT \(1\) · última em ') -and (Test-AchT $so41 'Atencao' '^1 desligamento\(s\) inesperado\(s\) em 30 dias \(1 com tela azul\)$')
        peloWer = ($tw.Count -eq 1) -and ("$($tw[0].Evidencia)" -ceq ('0x0000000A IRQL_NOT_LESS_OR_EQUAL (2), 0x000000EF CRITICAL_PROCESS_DIED (1) · última em {0}' -f (Format-DataEquipamento (Get-IsoT 2)))) -and
                  ("$($tw[0].ProximoPasso)" -cmatch '^Mais frequente: 0x0000000A IRQL_NOT_LESS_OR_EQUAL — ')
        semTela = Test-AchT $base 'Conforme' '^Nenhuma tela azul em 30 dias\.$'
        wheaFalha = Test-AchT $w1 'Falha' '^1 erro\(s\) de hardware não corrigido\(s\) \(WHEA\) em 30 dias$'
        wheaAviso = (Test-AchT $w3 'Atencao' '^2 erro\(s\) de hardware corrigido\(s\) \(WHEA\) em 30 dias$') -and (@(Get-AchT $w3 'Falha' 'WHEA').Count -eq 0)
        wheaNenhum = Test-AchT $base 'Conforme' '^Nenhum erro de hardware \(WHEA\) em 30 dias\.$' }) }

Test-Caso -Id 'D6' -Tipo Positivo 'Disco e limitação do processador: qualquer evento de disco = aviso; 5+ (DiscoFalhaTotal), bloco defeituoso (disk 7), disk 11 e controlador (stornvme 11) = falha (stornvme 129 continua aviso); com Ntfs o próximo passo agenda a verificação (opção 14); limitação 10+ = aviso, 1–9 = informação, 0 = nenhuma linha' {
    $k = { param([string]$P, [int]$Id, [int]$N) @(1..$N | ForEach-Object { [pscustomobject]@{ Provedor = $P; Id = $Id; Nivel = 2; DataUtc = (Get-IsoT $_) } }) }
    $dc = { param([object[]]$It) Get-AchEstabT @{ Disco = (New-ParteT $It) } }
    $lim = { param([int]$N) Get-AchEstabT @{ Limitacao = (New-ParteT @(if ($N -gt 0) { 1..$N | ForEach-Object { [pscustomobject]@{ DataUtc = (Get-IsoT $_) } } })) } }
    $nt = @(Get-AchT (& $dc (& $k 'Ntfs' 55 1)) 'Atencao' '^1 evento\(s\) de erro de disco')
    $q4 = @(Get-AchT (& $dc (& $k 'disk' 153 4)) 'Atencao' '^4 evento\(s\) de erro de disco ou de sistema de arquivos em 30 dias$')
    Test-TudoT ([ordered]@{
        ntfs = ($nt.Count -eq 1) -and ("$($nt[0].ProximoPasso)" -cmatch 'opção 14')
        quatro = ($q4.Count -eq 1) -and ("$($q4[0].Evidencia)" -ceq ('disk 153 (4) · último em {0}' -f (Format-DataEquipamento (Get-IsoT 1))))
        cinco = Test-AchT (& $dc (& $k 'disk' 153 5)) 'Falha' '^5 evento'
        bloco = Test-AchT (& $dc (& $k 'disk' 7 1)) 'Falha' '^1 evento'
        disk11 = Test-AchT (& $dc (& $k 'disk' 11 1)) 'Falha' '^1 evento'
        controlador = (Test-AchT (& $dc (& $k 'stornvme' 11 1)) 'Falha' '^1 evento') -and (Test-AchT (& $dc (& $k 'stornvme' 129 1)) 'Atencao' '^1 evento')
        limNove = Test-AchT (& $lim 9) 'Info' '^Processador limitado pelo firmware 9 vez\(es\) em 30 dias \(comum na inicialização\)$'
        limDez = Test-AchT (& $lim 10) 'Atencao' '^Processador limitado pelo firmware 10 vez\(es\) em 30 dias$'
        limZero = (@(Get-AchT (& $lim 0) '' 'limitado pelo firmware').Count -eq 0)
        limites = ($Script:LimitesAnalise.DiscoFalhaTotal -eq 5) -and ($Script:LimitesAnalise.LimitacaoAviso -eq 10) }) }

Test-Caso -Id 'D7' -Tipo Positivo 'Aplicativos (7 dias, por executável): o MESMO aplicativo 3+ vezes = aviso (TravamentosAviso), no máximo 3 linhas, maior total primeiro; o resto numa informação (até 4 nomes e "e mais N"); nenhum = conforme; sem nome = "(nome não informado)"; parte não lida = "não verificado"; fonte de eventos não lida = nenhuma linha (a da estabilidade cobre)' {
    $ap = { param([string]$App, [int]$N, [int]$Id = 1000) @(if ($N -gt 0) { 1..$N | ForEach-Object { [pscustomobject]@{ App = $App; Id = $Id; DataUtc = (Get-IsoT $_) } } }) }
    $apps = { param([object[]]$It) ConvertTo-AplicativosAnalise -Bruto (New-EvT @{ Aplicativos = (New-ParteT $It) }) -Estado $Script:EstOkT }
    $dois = & $apps (& $ap 'a.exe' 2)
    $tres = & $apps (@(& $ap 'a.exe' 2) + @(& $ap 'a.exe' 1 1002))
    $quatro = & $apps (@(& $ap 'd.exe' 3) + @(& $ap 'b.exe' 3) + @(& $ap 'a.exe' 4) + @(& $ap 'c.exe' 3) + @(& $ap 'e.exe' 1))
    $seis = & $apps (@('a', 'b', 'c', 'd', 'e', 'f') | ForEach-Object { & $ap "$_.exe" 1 })
    $semNome = & $apps (& $ap '' 3)
    $naoLida = ConvertTo-AplicativosAnalise -Bruto (New-EvT @{ Aplicativos = (New-ParteFalhaT) }) -Estado $Script:EstOkT
    $fonte = ConvertTo-AplicativosAnalise -Bruto (New-EvT) -Estado ([pscustomobject]@{ Estado = 'TempoEsgotado'; Erro = $null })
    $x3 = @(Get-AchT $tres.Achados 'Atencao' '^a\.exe parou 3 vez\(es\) em 7 dias$')
    Test-TudoT ([ordered]@{
        dois = (@(Get-AchT $dois.Achados 'Atencao').Count -eq 0) -and (Test-AchT $dois.Achados 'Info' '^1 aplicativo\(s\) parou\(aram\) em 7 dias$') -and ("$((Get-AchT $dois.Achados 'Info')[0].Evidencia)" -ceq 'a.exe (2)')
        tres = ($x3.Count -eq 1) -and ("$($x3[0].Evidencia)" -ceq ('2 falha(s) (evento 1000) · 1 sem resposta (evento 1002) · último em {0}' -f (Format-DataEquipamento (Get-IsoT 1))))
        tresLinhas = ((@(Get-AchT $quatro.Achados 'Atencao') | ForEach-Object { "$($_.Texto)" }) -join '|') -ceq 'a.exe parou 4 vez(es) em 7 dias|b.exe parou 3 vez(es) em 7 dias|c.exe parou 3 vez(es) em 7 dias'
        resto = (Test-AchT $quatro.Achados 'Info' '^2 aplicativo\(s\) a mais parou\(aram\) em 7 dias$') -and ("$((Get-AchT $quatro.Achados 'Info')[0].Evidencia)" -ceq 'd.exe (3), e.exe (1)')
        eMais = (Test-AchT $seis.Achados 'Info' '^6 aplicativo\(s\) parou\(aram\) em 7 dias$') -and ("$((Get-AchT $seis.Achados 'Info')[0].Evidencia)" -cmatch ' e mais 2$')
        nenhum = Test-AchT (& $apps @()).Achados 'Conforme' '^Nenhum aplicativo parou em 7 dias\.$'
        semNome = Test-AchT $semNome.Achados 'Atencao' '^\(nome não informado\) parou 3 vez'
        parteNaoLida = (-not $naoLida.Lidos) -and (Test-AchT $naoLida.Achados 'SemDado' '^Travamentos de aplicativos: não verificado — exige administrador$')
        fonteNaoLida = (-not $fonte.Lidos) -and (@($fonte.Achados).Count -eq 0)
        limite = ($Script:LimitesAnalise.TravamentosAviso -eq 3) }) }

Test-Caso -Id 'D8' -Tipo Positivo 'Inicialização (evento 100): MEDIANA das até 10 medições mais recentes (par = média das duas do meio); 120 s = aviso, 119 s = conforme (InicializacaoAvisoSeg); medição zero ignorada; sem medição = informação; atrasos (101–109): o maior de cada item, os 3 maiores, com o tipo' {
    $bt = { param([object[]]$Seg, [object[]]$Extra = @())
        $i = 0; $it = @(foreach ($s in $Seg) { $i++; [pscustomobject]@{ Id = 100; DuracaoMs = [long]($s * 1000); DataUtc = (Get-IsoT (10 * $i)); Item = '' } })
        ConvertTo-InicializacaoAnalise -Bruto (New-EvT @{ Inicializacao = (New-ParteT (@($it) + @($Extra))) }) -Estado $Script:EstOkT }
    $a = { param([int]$Id, [string]$Item, [long]$Ms) [pscustomobject]@{ Id = $Id; DuracaoMs = $Ms; DataUtc = (Get-IsoT 12); Item = $Item } }
    $c119 = & $bt @(119); $c120 = & $bt @(120); $par = & $bt @(100, 140)
    $doze = & $bt (@(1..10 | ForEach-Object { 60 }) + @(500, 500))
    $zero = & $bt @(0)
    $atr = & $bt @(130) @((& $a 101 'A.exe' 9000), (& $a 101 'A.exe' 12000), (& $a 102 'drv.sys' 5000), (& $a 103 'svc' 7000), (& $a 106 'otim' 3000))
    Test-TudoT ([ordered]@{
        c119 = Test-AchT $c119.Achados 'Conforme' '^Inicialização em 119 s \(mediana de 1 medição\(ões\)\)$'
        c120 = Test-AchT $c120.Achados 'Atencao' '^Inicialização lenta: mediana de 120 s nas últimas 1 medição\(ões\)$'
        par = ($par.MedianaSeg -eq 120) -and ($par.UltimaSeg -eq 100) -and ($par.Medicoes -eq 2) -and (Test-AchT $par.Achados 'Atencao' 'mediana de 120 s nas últimas 2 medição')
        dezMaisRecentes = ($doze.Medicoes -eq 10) -and ($doze.MedianaSeg -eq 60) -and (Test-AchT $doze.Achados 'Conforme' '^Inicialização em 60 s')
        zeroIgnorado = ($zero.Medicoes -eq 0) -and (Test-AchT $zero.Achados 'Info' '^Nenhuma medição de inicialização em 30 dias \(o Windows mede no reinício completo\)\.$')
        atrasos = ("$((Get-AchT $atr.Achados 'Atencao')[0].Evidencia)" -ceq 'última: 130 s · atrasaram: A.exe (aplicativo, 12 s), svc (serviço, 7 s), drv.sys (driver, 5 s)')
        limite = ($Script:LimitesAnalise.InicializacaoAvisoSeg -eq 120) }) }

Test-Caso -Id 'D9' -Tipo Positivo 'Desempenho: CPU = média SEM a primeira de 3+ amostras (com 2, todas); 85% = aviso, 84% = conforme; memória 89% conforme, 90% aviso, 96% aviso, 97% falha; utilizável abaixo de 95% de 4 GB = aviso (no limite, não); disco ocupado 90% = aviso, 89,9% = conforme; sem amostra = "não verificado" com o motivo do erro (acesso negado = "exige administrador")' {
    $dp = { param([object[]]$Cpu = @(10, 10, 10), [object[]]$Disco = @(5, 5, 5), $TotKB = 16777216, $LivreKB = 8388608, [string[]]$Erros = @())
        $am = @(for ($i = 0; $i -lt @($Cpu).Count; $i++) { [pscustomobject]@{ Cpu = $Cpu[$i]; DiscoPct = $(if ($i -lt @($Disco).Count) { $Disco[$i] } else { 5 }); FilaDisco = 0 } })
        ConvertTo-DesempenhoAnalise -Bruto ([pscustomobject]@{ Amostras = $am; Erros = $Erros; MemoriaTotalKB = $TotKB; MemoriaLivreKB = $LivreKB; TopCpu = @(); TopMemoria = @() }) -Estado $Script:EstOkT }
    $mem = { param([long]$Livre) @((& $dp -LivreKB $Livre).Achados | Where-Object { "$($_.Texto)" -like 'Memória em uso:*' }) }
    $m89 = & $mem 1845494; $m90 = & $mem 1677722; $m96 = & $mem 671089; $m97 = & $mem 503316
    $baixa = (& $dp -TotKB 3984588 -LivreKB 2000000).Achados; $noLimite = (& $dp -TotKB 3984589 -LivreKB 2000000).Achados
    $semAm = (& $dp -Cpu @() -Disco @() -TotKB $null -LivreKB $null -Erros @('processador: contador indisponível', 'disco: Acesso negado')).Achados
    Test-TudoT ([ordered]@{
        cpuPula = Test-AchT (& $dp -Cpu @(100, 84, 84)).Achados 'Conforme' '^Processador em 84% na amostra de 5 s$'
        cpu85 = Test-AchT (& $dp -Cpu @(0, 85, 85)).Achados 'Atencao' '^Processador em 85% na amostra de 5 s$'
        cpuDuas = Test-AchT (& $dp -Cpu @(90, 80)).Achados 'Atencao' '^Processador em 85% na amostra'
        mem = ("$($m89[0].Nivel)|$($m90[0].Nivel)|$($m96[0].Nivel)|$($m97[0].Nivel)" -ceq 'Conforme|Atencao|Atencao|Falha') -and ("$($m97[0].Texto)" -cmatch '^Memória em uso: 97% de 16[.,]00 GB$')
        memoriaBaixa = (Test-AchT $baixa 'Atencao' '^Memória utilizável abaixo de 4 GB \(3[.,]80 GB\)$') -and (@(Get-AchT $noLimite '' '^Memória utilizável abaixo').Count -eq 0)
        disco = (Test-AchT (& $dp -Disco @(0, 90, 90)).Achados 'Atencao' '^Disco ocupado 90% do tempo na amostra de 5 s$') -and (Test-AchT (& $dp -Disco @(0, 89.9, 89.9)).Achados 'Conforme' '^Disco ocupado 89[.,]9% do tempo')
        semAmostra = (Test-AchT $semAm 'SemDado' '^Processador: não verificado — a consulta falhou: contador indisponível$') -and (Test-AchT $semAm 'SemDado' '^Disco \(atividade\): não verificado — exige administrador$') -and
                     (Test-AchT $semAm 'SemDado' '^Memória: não verificado — ')
        limites = (('{0},{1},{2},{3},{4}' -f $Script:LimitesAnalise.CpuAvisoPct, $Script:LimitesAnalise.MemoriaAvisoPct, $Script:LimitesAnalise.MemoriaFalhaPct, $Script:LimitesAnalise.MemoriaMinimaGB, $Script:LimitesAnalise.DiscoOcupadoAvisoPct) -ceq '85,90,97,4,90') }) }

Test-Caso -Id 'D10' -Tipo Positivo 'Proteção: productState decodificado (0x061100 ativo e atualizado; 0x060100 desligado; 0x061110 desatualizado); nenhum antivírus ativo = falha; dois ativos ou desatualizado = aviso; Central indisponível (namespace) = informação; Defender: tempo real desligado = falha, assinaturas 2 dias nada, 3 e 6 aviso, 7 falha, passivo = informação, sem resposta com outro antivírus = informação; firewall: todos os perfis desligados = falha, um = aviso, com outro firewall = informação; UAC desligado = falha, sem aviso = aviso' {
    $pt = { param([hashtable]$Partes = @{}) $b = New-ProtecaoT -Cenario 'Saudavel'; foreach ($k in @($Partes.Keys)) { $b.$k = $Partes[$k] }; @((ConvertTo-ProtecaoAnalise -Bruto $b -Estado $Script:EstOkT).Achados) }
    $av = { param([object[]]$It) [pscustomobject]@{ Lido = $true; Erro = $null; Itens = @($It) } }
    $p = { param([string]$N, [long]$E) [pscustomobject]@{ Nome = $N; Estado = $E } }
    $df = { param($TR = $true, $Idade = 0, $Modo = 'Normal', $Lido = $true) [pscustomobject]@{ Disponivel = $true; Lido = $Lido; Erro = $(if ($Lido) { $null } else { 'tempo esgotado' }); Antivirus = $true; TempoReal = $TR; Modo = $Modo; IdadeAssinaturaDias = $Idade } }
    $fw = { param([bool[]]$Ativos) $n = @('Domain', 'Private', 'Public'); [pscustomobject]@{ Lido = $true; Perfis = @(for ($i = 0; $i -lt 3; $i++) { [pscustomobject]@{ Nome = $n[$i]; Ativo = $Ativos[$i] } }) } }
    $e1 = ConvertFrom-EstadoProdutoSeguranca 397568; $e2 = ConvertFrom-EstadoProdutoSeguranca 393472; $e3 = ConvertFrom-EstadoProdutoSeguranca 397584; $e4 = ConvertFrom-EstadoProdutoSeguranca 'x'
    $assin = { param([int]$Dias) @(Get-AchT (& $pt @{ Defender = (& $df $true $Dias) }) '' '^Assinaturas do Microsoft Defender') | ForEach-Object { "$($_.Nivel)" } }
    Test-TudoT ([ordered]@{
        estado = ($e1.Ativo -eq $true) -and ($e1.Atualizado -eq $true) -and ($e2.Ativo -eq $false) -and ($e3.Ativo -eq $true) -and ($e3.Atualizado -eq $false) -and ($null -eq $e4.Ativo) -and ($null -eq $e4.Atualizado)
        nenhumAtivo = Test-AchT (& $pt @{ Antivirus = (& $av @()) }) 'Falha' '^Nenhum antivírus ativo na Central de Segurança$'
        doisAtivos = Test-AchT (& $pt @{ Antivirus = (& $av @((& $p 'Microsoft Defender Antivirus' 397568), (& $p 'Antivírus Fictício' 397568))) }) 'Atencao' '^Mais de um antivírus ativo: '
        desatualizado = Test-AchT (& $pt @{ Antivirus = (& $av @((& $p 'Antivírus Fictício' 397584))) }) 'Atencao' '^Antivírus com assinaturas desatualizadas: Antivírus Fictício$'
        central = Test-AchT (& $pt @{ Antivirus = [pscustomobject]@{ Lido = $false; Erro = 'Namespace inválido (0x8004100e)'; Itens = @() } }) 'Info' '^Central de Segurança do Windows indisponível'
        tempoReal = Test-AchT (& $pt @{ Defender = (& $df $false) }) 'Falha' '^Proteção em tempo real do Microsoft Defender desligada$'
        assinaturas = ((@(& $assin 2) -join ',') -ceq '') -and ((@(& $assin 3) -join ',') -ceq 'Atencao') -and ((@(& $assin 6) -join ',') -ceq 'Atencao') -and ((@(& $assin 7) -join ',') -ceq 'Falha')
        passivo = (Test-AchT (& $pt @{ Defender = (& $df $false 30 'Passive') }) 'Info' '^Microsoft Defender em modo passivo') -and (@(Get-AchT (& $pt @{ Defender = (& $df $false 30 'Passive') }) 'Falha').Count -eq 0)
        semRespostaComOutro = Test-AchT (& $pt @{ Antivirus = (& $av @((& $p 'Antivírus Fictício' 397568))); Defender = (& $df $true 0 'Normal' $false) }) 'Info' '^Microsoft Defender não respondeu'
        semRespostaSozinho = Test-AchT (& $pt @{ Defender = (& $df $true 0 'Normal' $false) }) 'SemDado' '^Microsoft Defender: não verificado — a consulta falhou: tempo esgotado$'
        firewallTodos = Test-AchT (& $pt @{ Firewall = (& $fw @($false, $false, $false)) }) 'Falha' '^Firewall do Windows desligado no perfil Domínio, Particular, Público$'
        firewallTerceiro = Test-AchT (& $pt @{ Firewall = (& $fw @($true, $true, $false)); FirewallTerceiros = (& $av @((& $p 'Firewall Fictício' 397568))) }) 'Info' '^Firewall do Windows desligado no perfil Público, com outro firewall ativo: Firewall Fictício$'
        uacDesligado = Test-AchT (& $pt @{ Uac = [pscustomobject]@{ Lido = $true; EnableLUA = 0; ConsentPromptBehaviorAdmin = 5; PromptOnSecureDesktop = 1 } }) 'Falha' '^Controle de Conta de Usuário \(UAC\) desligado$'
        limites = ($Script:LimitesAnalise.AssinaturaAvisoDias -eq 3) -and ($Script:LimitesAnalise.AssinaturaFalhaDias -eq 7) }) }

Test-Caso -Id 'D11' -Tipo Positivo 'Energia: Economia de energia fora da bateria = aviso, na bateria = informação; plano pelo nome ou pelo GUID conhecido, senão "personalizado"; na bateria com 19% = aviso, 20% = informação, na tomada = nenhuma linha; HDD = aviso; SSD e SCM = conforme; tipo não informado = informação; parte não lida = "não verificado"' {
    $en = { param([hashtable]$Partes = @{}) $b = New-EnergiaT -Cenario 'Saudavel'; foreach ($k in @($Partes.Keys)) { $b.$k = $Partes[$k] }; @((ConvertTo-EnergiaAnalise -Bruto $b -Estado $Script:EstOkT).Achados) }
    $pl = { param([string]$G, [string]$N = '') [pscustomobject]@{ Lido = $true; Guid = $G; Nome = $N } }
    $bat = { param($Pct, [bool]$Desc = $true) [pscustomobject]@{ Lido = $true; Presente = $true; Descarregando = $Desc; CargaPct = $Pct } }
    $dk = { param([string]$M, [string]$B = 'SATA') [pscustomobject]@{ Lido = $true; Midia = $M; Barramento = $B } }
    $eco = 'a1841308-3541-4fab-bc81-f71556f20b4a'
    Test-TudoT ([ordered]@{
        ecoTomada = Test-AchT (& $en @{ Plano = (& $pl $eco) }) 'Atencao' '^Plano de energia "Economia de energia": o processador fica limitado$'
        ecoBateria = Test-AchT (& $en @{ Plano = (& $pl $eco); Bateria = (& $bat 80) }) 'Info' '^Plano de energia: Economia de energia \(na bateria\)$'
        nome = (Test-AchT (& $en @{ Plano = (& $pl '11111111-2222-3333-4444-555555555555' 'Plano da Empresa') }) 'Conforme' '^Plano de energia: Plano da Empresa$') -and
               (Test-AchT (& $en @{ Plano = (& $pl '11111111-2222-3333-4444-555555555555') }) 'Conforme' '^Plano de energia: personalizado$')
        bateria19 = Test-AchT (& $en @{ Bateria = (& $bat 19) }) 'Atencao' '^Na bateria com 19% de carga$'
        bateria20 = Test-AchT (& $en @{ Bateria = (& $bat 20) }) 'Info' '^Na bateria \(20% de carga\)$'
        tomada = (@(Get-AchT (& $en @{ Bateria = (& $bat 10 $false) }) '' 'bateria').Count -eq 0)
        hdd = Test-AchT (& $en @{ DiscoSistema = (& $dk 'HDD') }) 'Atencao' '^Windows em disco rotacional \(HDD\)$'
        ssdScm = (Test-AchT (& $en @{ DiscoSistema = (& $dk 'SSD' 'NVMe') }) 'Conforme' '^Windows em SSD \(NVMe\)$') -and (Test-AchT (& $en @{ DiscoSistema = (& $dk 'SCM' 'NVMe') }) 'Conforme' '^Windows em SCM \(NVMe\)$')
        desconhecido = (Test-AchT (& $en @{ DiscoSistema = (& $dk 'Unspecified') }) 'Info' '^Tipo do disco do sistema não informado \(Unspecified; ') -and (Test-AchT (& $en @{ DiscoSistema = (& $dk '') }) 'Info' '^Tipo do disco do sistema não informado \(vazio; ')
        naoLida = Test-AchT (& $en @{ Plano = (New-ParteFalhaT) }) 'SemDado' '^Plano de energia: não verificado — exige administrador$'
        limite = ($Script:LimitesAnalise.BateriaAvisoPct -eq 20) }) }

Test-Caso -Id 'D12' -Tipo Reproducao 'Periféricos e privacidade: desativado (22) = aviso, sem driver (28) = falha com a DESCRIÇÃO do código (antes "@{Descricao=...}"); desconectado (45) fora; mais de 6 com erro = 6 linhas e "e mais N"; sem áudio ou sem câmera = informação; bloqueio por política, pelo computador ou pelo usuário = aviso (conta de execução quando a da sessão não foi lida); em uso = informação; privacidade NÃO lida = "não verificado" (antes: nenhuma linha)' {
    $pe = { param([hashtable]$Partes = @{}) $b = New-PerifericosT -Cenario 'Saudavel'; foreach ($k in @($Partes.Keys)) { $b.$k = $Partes[$k] }; @((ConvertTo-PerifericosAnalise -Bruto $b -Estado $Script:EstOkT).Achados) }
    $dv = { param([object[]]$It) [pscustomobject]@{ Lido = $true; Itens = @($It) } }
    $x = { param([string]$N, [string]$C, [int]$Cod) [pscustomobject]@{ Nome = $N; Classe = $C; Codigo = $Cod } }
    $pv = { param([hashtable]$V = @{}) $o = [ordered]@{ Lido = $true; UsuarioDaSessao = $true; PoliticaCamera = $null; PoliticaMicrofone = $null; MaquinaCamera = 'Allow'; MaquinaMicrofone = 'Allow'
            UsuarioCamera = 'Allow'; UsuarioMicrofone = 'Allow'; CameraEmUso = @(); MicrofoneEmUso = @() }; foreach ($k in @($V.Keys)) { $o[$k] = $V[$k] }; [pscustomobject]$o }
    $oito = & $pe @{ Dispositivos = (& $dv (@((& $x 'Alto-falantes' 'AudioEndpoint' 0), (& $x 'Câmera' 'Camera' 0)) + @(1..8 | ForEach-Object { & $x ('Disp {0}' -f $_) 'MEDIA' 10 }))) }
    $d22 = & $pe @{ Dispositivos = (& $dv @((& $x 'Alto-falantes' 'AudioEndpoint' 0), (& $x 'Webcam USB' 'Camera' 22), (& $x 'Câmera' 'Image' 0))) }
    $d28 = @(Get-AchT (& $pe @{ Dispositivos = (& $dv @((& $x 'Alto-falantes' 'AudioEndpoint' 0), (& $x 'Webcam USB' 'Camera' 28))) }) 'Falha')
    $naoLida = & $pe @{ Privacidade = [pscustomobject]@{ Lido = $false; Erro = 'Acesso negado (0x80070005).' } }
    Test-TudoT ([ordered]@{
        d22 = (Test-AchT $d22 'Atencao' '^Webcam USB: desativado$') -and ("$((Get-AchT $d22 'Atencao' '^Webcam')[0].ProximoPasso)" -ceq 'Ative no Gerenciador de Dispositivos (devmgmt.msc).')
        d28 = ($d28.Count -eq 1) -and ("$($d28[0].Texto)" -ceq 'Webcam USB: driver não instalado') -and ("$($d28[0].Evidencia)" -ceq 'classe Camera, código 28')
        seisEMais = (@(Get-AchT $oito 'Falha' '^Disp \d: ').Count -eq 6) -and (Test-AchT $oito 'Info' '^e mais 2 dispositivo\(s\) de som ou câmera com erro \(a opção 7 lista todos\)$')
        semAudioCamera = (Test-AchT (& $pe @{ Dispositivos = (& $dv @()) }) 'Info' '^Nenhum dispositivo de áudio encontrado') -and (Test-AchT (& $pe @{ Dispositivos = (& $dv @()) }) 'Info' '^Nenhuma câmera encontrada$')
        politica = Test-AchT (& $pe @{ Privacidade = (& $pv @{ PoliticaCamera = 2 }) }) 'Atencao' '^Câmera bloqueada por política da empresa$'
        computador = Test-AchT (& $pe @{ Privacidade = (& $pv @{ MaquinaMicrofone = 'Deny' }) }) 'Atencao' '^Acesso ao microfone desligado para este computador$'
        contaExecucao = Test-AchT (& $pe @{ Privacidade = (& $pv @{ UsuarioDaSessao = $false; UsuarioCamera = 'Deny' }) }) 'Atencao' '^Acesso à câmera desligado para a conta que executa a ferramenta$'
        emUso = Test-AchT (& $pe @{ Privacidade = (& $pv @{ MicrofoneEmUso = @('Zoom.exe') }) }) 'Info' '^Microfone em uso agora por: Zoom\.exe$'
        privacidadeNaoLida = (Test-AchT $naoLida 'SemDado' '^Privacidade de câmera e microfone: não verificado — exige administrador$') -and (@(Get-AchT $naoLida '' '^Câmera e microfone permitidos').Count -eq 0) }) }

Test-Caso -Id 'D13' -Tipo Reproducao 'Data "último em": a MAIS RECENTE pelo INSTANTE, com ISO em UTC, ISO com fuso e [datetime] (UTC e local) misturados; data ilegível fica de fora; nenhuma = "" (antes: comparação pelo TEXTO — [datetime] virava "MM/dd/yyyy" e a evidência saía "último em " sem data)' {
    $dtUtc = $Script:AgoraAnaliseT.AddHours(-2); $dtLoc = $Script:AgoraAnaliseT.AddHours(-5).ToLocalTime()
    $r1 = Get-MaisRecenteAnalise -Itens @([pscustomobject]@{ DataUtc = (Get-IsoT 10) }, [pscustomobject]@{ DataUtc = $dtUtc }, [pscustomobject]@{ DataUtc = $dtLoc }, [pscustomobject]@{ DataUtc = 'ilegível' })
    # ISO com fuso: 09:00-03:00 = 12:00Z (MAIS recente), embora o texto "2026-12-08T09" ordene antes de "2026-12-08T10"
    $r2 = Get-MaisRecenteAnalise -Itens @([pscustomobject]@{ DataUtc = '2026-12-08T10:00:00.0000000Z' }, [pscustomobject]@{ DataUtc = '2026-12-08T09:00:00-03:00' })
    $r3 = Get-MaisRecenteAnalise -Itens @([pscustomobject]@{ DataUtc = 'ilegível' }, [pscustomobject]@{ DataUtc = $null })
    $so = Get-AchEstabT @{ Desligamentos = (New-ParteT @([pscustomobject]@{ Id = 41; DataUtc = $dtUtc; BugCheck = $null; Processo = $null })) }
    Test-TudoT ([ordered]@{ misturadas = ($r1 -ceq (Format-DataEquipamento $dtUtc)) -and [bool]$r1; fuso = ($r2 -ceq (Format-DataEquipamento '2026-12-08T12:00:00Z'))
        nenhuma = ($r3 -ceq '') -and ((Get-MaisRecenteAnalise -Itens @()) -ceq '')
        evidenciaComData = ("$((Get-AchT $so 'Atencao' '^1 desl')[0].Evidencia)" -ceq ('evento 41 (Kernel-Power): 1 · evento 6008: 0 · último em {0}' -f (Format-DataEquipamento $dtUtc))) }) ("r1=$r1 r2=$r2") }

Test-Caso -Id 'D14' -Tipo Contrato 'Tabelas da opção 17 (o GUIA-DO-ANALISTA as cita): fontes Eventos 25 s e Desempenho, Proteção, Energia e Periféricos 15 s (paralelo 25 s, sequência 85 s); os 13 limites com os valores documentados; os pesos do índice (falha 15, aviso 5, pendência 2, teto 84 com falha, faixas 85 e 60); códigos de parada com nome e família' {
    $L = $Script:LimitesAnalise
    $lim = (@($L.PSObject.Properties | ForEach-Object { '{0}={1}' -f $_.Name, $_.Value }) -join ',')
    $esp = 'DesligamentosFalha=3,DiscoFalhaTotal=5,LimitacaoAviso=10,TravamentosAviso=3,InicializacaoAvisoSeg=120,CpuAvisoPct=85,MemoriaAvisoPct=90,MemoriaFalhaPct=97,MemoriaMinimaGB=4,DiscoOcupadoAvisoPct=90,AssinaturaAvisoDias=3,AssinaturaFalhaDias=7,BateriaAvisoPct=20'
    $P = $Script:PesosSaude
    $cods = @($Script:CodigosParada.Keys | Where-Object { "$_" -notmatch '^0x[0-9A-F]{8}$' -or @($Script:CodigosParada[$_]).Count -ne 2 })
    Test-TudoT ([ordered]@{ fontes = ((@($Script:FontesAnalise | ForEach-Object { '{0}={1}' -f $_.Nome, $_.Prazo }) -join ',') -ceq 'Eventos=25,Desempenho=15,Protecao=15,Energia=15,Perifericos=15')
        limites = ($lim -ceq $esp)
        pesos = ('{0},{1},{2},{3},{4},{5}' -f $P.Falha, $P.Atencao, $P.Pendente, $P.TetoComFalha, $P.FaixaBoa, $P.FaixaAtencao) -ceq '15,5,2,84,85,60'
        codigos = ($Script:CodigosParada.Count -ge 18) -and ($cods.Count -eq 0) -and ("$($Script:CodigosParada['0x0000009F'][0])" -ceq 'DRIVER_POWER_STATE_FAILURE') }) $lim }
}

# =============================================================================
#  L — LEITURAS (28)
# =============================================================================
if (Test-Grupo 'L') {
Write-Host ''; Write-Host '=== L — LEITURAS: DESPACHO, CONTRATO DOS BLOCOS E A CONTA DA SESSÃO ===' -ForegroundColor Cyan

Test-Caso -Id 'L1' -Tipo Contrato 'Invoke-LeiturasAnalise (original) monta os 5 itens na ordem da tabela e entrega ao despacho COMUM (Invoke-FontesComPrazo): prazos 25/15/15/15/15, o texto de cada bloco = Get-BlocoLeituraAnalise; o SID da sessão SÓ para os periféricos e a letra do sistema SÓ para a energia; -Fontes filtra mantendo a ordem' {
    Reset-CenarioA; Use-Original 'Invoke-LeiturasAnalise'
    $Script:ItensT = @()
    Set-Mock 'Invoke-FontesComPrazo' { param([object[]]$Itens) Add-Chamada 'Despacho'; $Script:ItensT = @($Itens); [pscustomobject]@{ Modo = 'Sequencial'; Segundos = 0; Resultados = [ordered]@{} } }
    $r = Invoke-LeiturasAnalise -SidUsuario 'S-1-5-21-9-9-9-1001' -LetraSistema 'D'
    $it = @($Script:ItensT)
    $argT = (@($it | ForEach-Object { '{0}:{1}' -f $_.Nome, (@($_.Argumentos) -join '/') }) -join ',')
    $textos = @($it | Where-Object { -not "$($_.Texto)".Trim() -or "$($_.Texto)" -cne (Get-BlocoLeituraAnalise -Fonte $_.Nome).ToString() })
    $null = Invoke-LeiturasAnalise -Fontes @('Energia', 'Eventos')
    $filtro = (@($Script:ItensT | ForEach-Object { $_.Nome }) -join ',')
    Test-TudoT ([ordered]@{ despacho = ((Get-Chamadas 'Despacho') -eq 2) -and ("$($r.Modo)" -ceq 'Sequencial')
        nomes = ((@($it | ForEach-Object { $_.Nome }) -join ',') -ceq 'Eventos,Desempenho,Protecao,Energia,Perifericos')
        prazos = ((@($it | ForEach-Object { $_.Prazo }) -join ',') -ceq '25,15,15,15,15')
        argumentos = ($argT -ceq 'Eventos:25,Desempenho:15,Protecao:15,Energia:15/D,Perifericos:15/S-1-5-21-9-9-9-1001')
        textos = ($textos.Count -eq 0); filtro = ($filtro -ceq 'Eventos,Energia') }) $argT }

Test-Caso -Id 'L2' -Tipo Contrato 'Blocos da opção 17 (rodam em runspace próprio): só comandos de LEITURA (verbos Get/Test/Join e os de pipeline, New-Object e Start-Sleep), & só de blocos LOCAIS (literal atribuído no próprio bloco ou parâmetro [scriptblock] de um bloco interno — os literais também passam por esta verificação), nenhum método que grava ou apaga (Delete, SetValue, CreateSubKey, Kill, Put, Invoke...), nenhuma variável $Script: (nada do estado do módulo) e o parâmetro do prazo em todos' {
    $proibidosMet = @('delete', 'deletevalue', 'deletesubkey', 'deletesubkeytree', 'setvalue', 'createsubkey', 'kill', 'start', 'stop', 'put', 'invoke', 'invokemethod', 'remove', 'writealltext', 'writeallbytes', 'appendalltext', 'movefile', 'copy', 'moveto', 'copyto')
    $verbosOk = @('Get', 'Test', 'Join', 'Select', 'Where', 'ForEach', 'Sort', 'Measure', 'Group')
    $ruins = @(foreach ($f in @($Script:FontesAnalise | ForEach-Object { $_.Nome })) {
        $sb = Get-BlocoLeituraAnalise -Fonte $f
        if (-not $sb) { "${f}: sem bloco"; continue }
        # & $x só de blocos LOCAIS (a mesma regra do Get-ImpurezasFuncao, mais os parâmetros [scriptblock] dos blocos internos)
        $literal = { param($Dir) $ce = if ($Dir -is [System.Management.Automation.Language.PipelineAst] -and $Dir.PipelineElements.Count -eq 1) { $Dir.PipelineElements[0] } else { $Dir }
            ($ce -is [System.Management.Automation.Language.CommandExpressionAst]) -and ($ce.Expression -is [System.Management.Automation.Language.ScriptBlockExpressionAst]) }
        $locais = @(@($sb.Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left -is [System.Management.Automation.Language.VariableExpressionAst] }, $true) |
                     Where-Object { & $literal $_.Right } | ForEach-Object { $_.Left.VariablePath.UserPath.ToLowerInvariant() }) +
                   @($sb.Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.ParameterAst] -and $n.StaticType -eq [scriptblock] }, $true) | ForEach-Object { $_.Name.VariablePath.UserPath.ToLowerInvariant() }))
        foreach ($c in @($sb.Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true))) {
            $nm = $c.GetCommandName()
            if (-not $nm) { $e0 = $c.CommandElements[0]
                if ($c.InvocationOperator -eq 'Ampersand' -and $e0 -is [System.Management.Automation.Language.VariableExpressionAst] -and ($locais -contains $e0.VariablePath.UserPath.ToLowerInvariant())) { continue }
                "${f}: invocação dinâmica $($c.Extent.Text)"; continue }
            if ($nm -in @('New-Object', 'Start-Sleep')) { continue }
            if ($verbosOk -notcontains (($nm -split '-')[0])) { "${f}: comando $nm" } }
        foreach ($m in @($sb.Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true))) {
            $mm = "$($m.Member)".Trim("'", '"').ToLowerInvariant(); if ($proibidosMet -contains $mm) { "${f}: método .$mm()" } }
        if (@($sb.Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] -and "$($n.VariablePath.UserPath)" -match '^(?i)script:' }, $true)).Count) { "${f}: usa `$Script:" }
        $p = if ($sb.Ast.ParamBlock) { @($sb.Ast.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath }) } else { @() }
        if ($p.Count -lt 1) { "${f}: sem parâmetro do prazo" } })
    Test-TudoT ([ordered]@{ somenteLeitura = ($ruins.Count -eq 0) }) ($ruins -join ' | ') }

Test-Caso -Id 'L3' -Tipo Positivo 'Get-SidContaSessao: identidade ausente, sessão não verificada ou sem conta = "" (a leitura usa a conta de execução); mesma conta = o SID da execução, sem consulta; conta que não se traduz = "" (nunca lança)' {
    $v = { param($Conta, [string]$St = 'Verificada', $Mesma = $false, $Sid = $null) [pscustomobject]@{ Sessao = [pscustomobject]@{ Status = $St; Conta = $Conta }; Mesma = $Mesma; Execucao = [pscustomobject]@{ Sid = $Sid } } }
    $erro = $null; $r = 'x'
    try { $r = Get-SidContaSessao -Identidade (& $v 'conta-inexistente-800?*\ninguém?*') } catch { $erro = $_.Exception.Message }
    Test-TudoT ([ordered]@{ ausente = ((Get-SidContaSessao) -ceq '') -and ((Get-SidContaSessao -Identidade (& $v 'X\y' 'NaoVerificada')) -ceq '') -and ((Get-SidContaSessao -Identidade (& $v '')) -ceq '')
        mesma = ((Get-SidContaSessao -Identidade (& $v 'PC\tecnico' 'Verificada' $true 'S-1-5-21-7-7-7-500')) -ceq 'S-1-5-21-7-7-7-500')
        naoTraduz = ($null -eq $erro) -and ($r -ceq '') }) "$erro" }
}

# =============================================================================
#  O — ORQUESTRAÇÃO E TELA
# =============================================================================
if (Test-Grupo 'O') {
Write-Host ''; Write-Host '=== O — ORQUESTRAÇÃO (LOG SÓ INFO), TELA NAS LARGURAS E O CAMINHO ÚNICO ===' -ForegroundColor Cyan
function Set-AnaliseSimuladaT { param([string]$Cenario = 'Problemas', [bool]$Paralelo = $false, [switch]$Lanca, [switch]$SidLanca)
    $Script:CenarioOT = $Cenario; $Script:LancaOT = [bool]$Lanca; $Script:SidLancaOT = [bool]$SidLanca; $Script:ParOT = $Paralelo
    Use-Original 'Start-AnaliseProblemas'
    Set-Mock 'Invoke-LeiturasAnalise' { param([string[]]$Fontes = @(), [string]$SidUsuario = '', [string]$LetraSistema = 'C')
        Add-Chamada ('Leituras:{0}|{1}' -f $SidUsuario, $LetraSistema); if ($Script:LancaOT) { throw 'falha simulada' }
        New-LeiturasAnaliseT -Cenario $Script:CenarioOT -Modo $(if ($Script:ParOT) { 'Paralelo' } else { 'Sequencial' }) }
    Set-Mock 'Get-SidContaSessao' { param($Identidade) if ($Script:SidLancaOT) { throw 'identidade simulada' }; 'S-1-5-21-1-2-3-1001' }
    Set-Mock 'Test-ColetaParalelaAtiva' { $Script:ParOT }
    $Script:MonoT = 10.0; Set-Mock 'Get-SegundosMonotonicos' { $Script:MonoT += 1.6; $Script:MonoT }
}
function Get-NiveisLogT { @($Script:Log | ForEach-Object { if ("$_" -match '^\[([A-Z]+)\]') { $Matches[1] } } | Sort-Object -Unique) }
$Script:LetraT = if ("$env:SystemDrive" -match '^([A-Za-z]):') { $Matches[1].ToUpperInvariant() } else { 'C' }

Test-Caso -Id 'O1' -Tipo Positivo 'Start-AnaliseProblemas (original) com as leituras SIMULADAS: uma leitura, com o SID da sessão e a letra do sistema; o modelo vai para $Script:Estado.Analise com "agora" e os segundos medidos; o log recebe SÓ INFO — o teto anunciado (85 s em sequência; 25 s em paralelo), uma linha por achado que pede ação (texto GENÉRICO para dispositivo: o nome da câmera não vai ao log) e o resumo; nenhum módulo registrado' {
    Reset-CenarioA; Set-AnaliseSimuladaT
    $m = Start-AnaliseProblemas
    $prio = @($Script:Log | Where-Object { $_ -like '`[INFO`] Análise `[*' })
    $ok = [ordered]@{ leitura = ((Get-Chamadas ('Leituras:S-1-5-21-1-2-3-1001|' + $Script:LetraT)) -eq 1)
        estado = [object]::ReferenceEquals($Script:Estado.Analise, $m) -and ($m.ColetadoEmUtc -ceq '2026-12-08T12:00:00.0000000Z') -and ($m.Segundos -eq 1.6) -and ($m.Modo -ceq 'Sequencial')
        soInfo = ((Get-NiveisLogT) -join ',') -ceq 'INFO'
        inicio = ($Script:Log[0] -ceq '[INFO] Análise de problemas: leitura iniciada (somente leitura; consultas com prazo: até 85 s em sequência).')
        prioritarios = ($prio.Count -eq 21) -and ($prio.Count -eq @($m.Resumo.Prioritarios).Count) -and
                       (@($prio | Where-Object { $_ -ceq '[INFO] Análise [FALHA] Áudio, câmera e microfone: dispositivo de som ou câmera com erro (código 28)' }).Count -eq 1) -and
                       (@($prio | Where-Object { $_ -ceq '[INFO] Análise [AVISO] Aplicativos: OUTLOOK.EXE parou 4 vez(es) em 7 dias' }).Count -eq 1)
        fim = ($Script:Log[$Script:Log.Count - 1] -cmatch '^\[INFO\] Análise de problemas: 10 falha\(s\) · 11 aviso\(s\) \(1[.,]6 s; leituras em sequência\)\.$')
        logGenerico = ((Get-VazamentosT @($Script:Log)).Count -eq 0); semModulo = ($Script:ModulosDetalhe.Count -eq 0) -and ($Script:Modulos.Count -eq 0) }
    $det = (Get-VazamentosT @($Script:Log)) -join ' | '
    Reset-CenarioA; Set-AnaliseSimuladaT -Paralelo $true; $null = Start-AnaliseProblemas
    $ok['inicioParalelo'] = ($Script:Log[0] -ceq '[INFO] Análise de problemas: leitura iniciada (somente leitura; consultas com prazo: até 25 s em paralelo).')
    Test-TudoT $ok $det }

Test-Caso -Id 'O2' -Tipo Regressao 'Falhas na opção 17 não viram erro nem aviso: leituras que lançam = modelo com as 5 fontes "não verificado" e a linha INFO do motivo; conta da sessão não identificada = INFO e leitura na conta de execução (SID vazio); pelo Write-Log REAL, $Script:Mensagens e os contadores de erro e aviso não mudam' {
    Reset-CenarioA; Set-AnaliseSimuladaT -Lanca
    $m = Start-AnaliseProblemas
    $ok = [ordered]@{ semLeitura = ("$($m.Resumo.Nivel)" -ceq 'SemDado') -and ("$($m.Resumo.Texto)" -ceq '5 não verificado(s)') -and [object]::ReferenceEquals($Script:Estado.Analise, $m)
        motivo = (@($Script:Log | Where-Object { $_ -ceq '[INFO] Análise de problemas: as leituras com prazo falharam (falha simulada).' }).Count -eq 1)
        soInfo = ((Get-NiveisLogT) -join ',') -ceq 'INFO' }
    Reset-CenarioA; Set-AnaliseSimuladaT -SidLanca; $null = Start-AnaliseProblemas
    $ok['contaExecucao'] = ((Get-Chamadas ('Leituras:|' + $Script:LetraT)) -eq 1) -and (@($Script:Log | Where-Object { $_ -cmatch '^\[INFO\] Análise de problemas: a conta da sessão não foi identificada \(identidade simulada\)' }).Count -eq 1)
    Reset-CenarioA; Set-AnaliseSimuladaT; Set-Mock 'Write-Log' $Script:WriteLogRealT
    $e0 = $Script:Stats.Erros; $a0 = $Script:Stats.Avisos
    $null = Start-AnaliseProblemas
    $ok['logReal'] = ($Script:Stats.Erros -eq $e0) -and ($Script:Stats.Avisos -eq $a0) -and (@($Script:Mensagens.Erros).Count -eq 0) -and (@($Script:Mensagens.Avisos).Count -eq 0)
    Test-TudoT $ok }

Test-Caso -Id 'O3' -Tipo Positivo 'Tela da opção 17 (Add-LinhasAnalise) nas larguras 60, 80, 120 e 200: nenhuma linha passa de L-1 nos três cenários; título, saúde e as 7 áreas na ordem; sem leitura, UMA linha [SEM DADO] "não verificado" por área de fonte, nenhum [OK] e aplicativos e inicialização apontando a estabilidade; sem modelo, a linha "não executada nesta sessão"; Show-AnaliseProblemas escreve UMA tela (nada com -Silencioso)' {
    Reset-CenarioA
    $larg = @(); $ok = [ordered]@{}
    foreach ($c in @('Problemas', 'Saudavel', 'SemLeitura')) { $m = Get-ModeloT $c; $sd = Get-IndiceSaude -Analise $m
        foreach ($L in @(60, 80, 120, 200)) { $lin = New-Object System.Collections.ArrayList; Add-LinhasAnalise -Destino $lin -Modelo $m -Saude $sd -Largura $L; $nl = Get-LargasT $lin $L; if ($nl) { $larg += ('{0}@{1}: {2}' -f $c, $L, $nl) } } }
    $lin = New-Object System.Collections.ArrayList; Add-LinhasAnalise -Destino $lin -Modelo (Get-ModeloT 'Problemas') -Saude (Get-IndiceSaude -Analise (Get-ModeloT 'Problemas')) -Largura 120
    $txt = @(Get-LinhasTextoT $lin)
    $tit = @($txt | Where-Object { $_ -cmatch '^ --- ' } | ForEach-Object { ($_ -replace '^ --- (.+?) ---.*$', '$1') })
    $s = New-Object System.Collections.ArrayList; Add-LinhasAnalise -Destino $s -Modelo (Get-ModeloT 'SemLeitura') -Saude $null -Largura 120
    $n = New-Object System.Collections.ArrayList; Add-LinhasAnalise -Destino $n -Modelo $null -Largura 120
    $ok['larguras'] = ($larg.Count -eq 0)
    $ok['titulos'] = (($tit -join '|') -ceq 'ANÁLISE DE PROBLEMAS|ESTABILIDADE DO SISTEMA|APLICATIVOS|INICIALIZAÇÃO|DESEMPENHO|PROTEÇÃO|ENERGIA E DISCO|ÁUDIO, CÂMERA E MICROFONE')
    $ok['saude'] = (@($txt | Where-Object { $_ -cmatch '^ Saúde do equipamento: 0/100 · Crítico' }).Count -eq 1)
    $ls = @(Get-LinhasTextoT $s)
    $ok['semLeitura'] = (@($ls | Where-Object { $_ -cmatch '^ \[SEM DADO\] .+: não verificado — ' }).Count -eq 5) -and (@($ls | Where-Object { $_ -cmatch '^ \[OK\]' }).Count -eq 0) -and
                        (@($ls | Where-Object { $_ -cmatch 'sem leitura própria: depende dos eventos do sistema' }).Count -eq 2)
    $ok['semModelo'] = ((Get-TextoCorridoT $n) -match 'análise de problemas não executada nesta sessão')
    $Script:Estado.Analise = Get-ModeloT 'Problemas'; $Script:TelasT.Clear(); Show-AnaliseProblemas; $ok['silencioso'] = ($Script:TelasT.Count -eq 0)
    $Script:Silencioso = $false; try { Show-AnaliseProblemas } finally { $Script:Silencioso = $true }
    $ok['umaTela'] = ($Script:TelasT.Count -eq 1) -and ((Get-TextoCorridoT $Script:TelasT[0]) -match 'Saúde do equipamento: 0/100')
    Test-TudoT $ok (($larg -join ' | ') + ' | títulos: ' + ($tit -join '|')) }

Test-Caso -Id 'O4' -Tipo Contrato 'Caminho único (AST): Start-AnaliseProblemas, Show-AnaliseProblemas, Start-ProgramasInicializacao, Show-ProgramasInicializacao, Show-MenuAtendimento e Show-GuiaOpcoes só por Invoke-OpcaoAnalista (que só o menu Técnico chama); as leituras (Invoke-LeiturasAnalise, Read-ProgramasInstalados, Read-ItensInicializacao) e o gravador dos CSV só pelo Start da sua opção; o histórico e os dados do atendimento só pelo submenu' {
    $mapa = @{}
    foreach ($c in @((Get-AstCodigo -Caminho $ScriptPath).FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true))) {
        $nm = $c.GetCommandName(); if (-not $nm) { continue }
        $p = $c.Parent; while ($p -and $p -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $p = $p.Parent }
        if (-not $mapa.ContainsKey($nm)) { $mapa[$nm] = New-Object System.Collections.ArrayList }
        [void]$mapa[$nm].Add($(if ($p) { $p.Name } else { '(fora de função)' })) }
    $de = { param([string]$N) if ($mapa.ContainsKey($N)) { (@($mapa[$N]) | Sort-Object -Unique) -join ',' } else { '' } }
    $esp = [ordered]@{ 'Invoke-OpcaoAnalista' = 'Show-MenuTecnico'; 'Start-AnaliseProblemas' = 'Invoke-OpcaoAnalista'; 'Show-AnaliseProblemas' = 'Invoke-OpcaoAnalista'
        'Start-ProgramasInicializacao' = 'Invoke-OpcaoAnalista'; 'Show-ProgramasInicializacao' = 'Invoke-OpcaoAnalista'; 'Show-MenuAtendimento' = 'Invoke-OpcaoAnalista'; 'Show-GuiaOpcoes' = 'Invoke-OpcaoAnalista'
        'Invoke-LeiturasAnalise' = 'Start-AnaliseProblemas'; 'Get-BlocoLeituraAnalise' = 'Invoke-LeiturasAnalise'
        'Read-ProgramasInstalados' = 'Start-ProgramasInicializacao'; 'Read-ItensInicializacao' = 'Start-ProgramasInicializacao'; 'Save-CsvAnalista' = 'Start-ProgramasInicializacao'
        'Read-HistoricoMaquina' = 'Show-MenuAtendimento'; 'Read-DadosAtendimento' = 'Show-MenuAtendimento' }
    $ruins = @(foreach ($k in $esp.Keys) { $q = & $de $k; if ($q -cne $esp[$k]) { '{0} <- [{1}]' -f $k, $q } })
    Test-TudoT ([ordered]@{ caminhoUnico = ($ruins.Count -eq 0) }) ($ruins -join ' | ') }
}

# =============================================================================
#  H — ÍNDICE DE SAÚDE E GUIA DAS OPÇÕES (30)
# =============================================================================
if (Test-Grupo 'H') {
Write-Host ''; Write-Host '=== H — ÍNDICE DE SAÚDE (FÓRMULA, COBERTURA) E O GUIA DAS OPÇÕES ===' -ForegroundColor Cyan
# modelo SINTÉTICO com as contagens dadas e -Lidas fontes Consultada (de 5)
function New-ModeloContagensT { param([int]$F = 0, [int]$A = 0, [int]$P = 0, [int]$S = 0, [int]$Lidas = 5, [string[]]$Nomes = @('Eventos', 'Desempenho', 'Protecao', 'Energia', 'Perifericos'))
    $fo = [ordered]@{}; for ($i = 0; $i -lt $Nomes.Count; $i++) { $fo[$Nomes[$i]] = [pscustomobject]@{ Estado = $(if ($i -lt $Lidas) { 'Consultada' } else { 'SemPrivilegio' }); Erro = $null } }
    [pscustomobject]@{ Resumo = [pscustomobject]@{ Contagens = [pscustomobject]@{ Falha = $F; Atencao = $A; Pendente = $P; SemDado = $S; Conforme = 3; Info = 1 } }; Fontes = [pscustomobject]$fo } }
$Script:NomesEquipT = @($Script:FontesEquipamento | ForEach-Object { $_.Nome })

Test-Caso -Id 'H1' -Tipo Positivo 'Índice = 100 − 15×falha − 5×aviso − 2×pendência; com falha, no máximo 84; piso 0; faixas Bom (85+), Atenção (60–84) e Crítico (< 60); as contagens das opções 7 e 17 SOMAM' {
    $i = { param($F = 0, $A = 0, $P = 0) (Get-IndiceSaude -Analise (New-ModeloContagensT -F $F -A $A -P $P) -Equipamento (New-ModeloContagensT -Nomes $Script:NomesEquipT)) }
    $casos = [ordered]@{ '0,0,0' = '100|Bom'; '0,1,1' = '93|Bom'; '1,0,0' = '84|Atencao'; '0,3,0' = '85|Bom'; '0,4,0' = '80|Atencao'; '0,8,0' = '60|Atencao'; '0,9,0' = '55|Critico'; '7,0,0' = '0|Critico'; '0,0,5' = '90|Bom' }
    $ruins = @(foreach ($k in $casos.Keys) { $v = [int[]]($k -split ','); $r = & $i $v[0] $v[1] $v[2]; $o = '{0}|{1}' -f $r.Indice, $r.Faixa; if ($o -cne $casos[$k]) { '{0} -> {1} (esperado {2})' -f $k, $o, $casos[$k] } })
    $soma = Get-IndiceSaude -Equipamento (New-ModeloContagensT -A 1 -Nomes $Script:NomesEquipT) -Analise (New-ModeloContagensT -A 2)
    Test-TudoT ([ordered]@{ formula = ($ruins.Count -eq 0); soma = ($soma.Indice -eq 85) -and ($soma.Contagens.Atencao -eq 3) -and ((@($soma.Opcoes) -join ',') -ceq '7,17') }) ($ruins -join ' | ') }

Test-Caso -Id 'H2' -Tipo Regressao 'Cobertura: completa (10 de 10) = "Bom" e nível Conforme; parcial (uma opção ou fonte não lida) = "Bom no que foi lido" com nível NEUTRO (Info) e a opção que falta; itens não verificados citados; sem opção nenhuma = "não avaliado" (NaoConsultado); opções que rodaram SEM ler fonte nenhuma = índice NULO (SemDado) — nunca 100 por falta de leitura' {
    $eq = New-ModeloContagensT -Nomes $Script:NomesEquipT; $an = New-ModeloContagensT
    $c = Get-IndiceSaude -Equipamento $eq -Analise $an
    $p17 = Get-IndiceSaude -Analise $an
    $pS = Get-IndiceSaude -Equipamento $eq -Analise (New-ModeloContagensT -S 2 -Lidas 3)
    $n = Get-IndiceSaude
    $z = Get-IndiceSaude -Analise (New-ModeloContagensT -S 5 -Lidas 0)
    Test-TudoT ([ordered]@{
        completa = ($c.Indice -eq 100) -and ("$($c.Rotulo)" -ceq 'Bom') -and ("$($c.Nivel)" -ceq 'Conforme') -and (-not $c.Parcial) -and ("$($c.Texto)" -ceq '100/100 · Bom · completa: 10 de 10 fontes')
        so17 = ("$($p17.Rotulo)" -ceq 'Bom no que foi lido') -and ("$($p17.Nivel)" -ceq 'Info') -and $p17.Parcial -and ("$($p17.Cobertura)" -ceq 'parcial: 5 de 10 fontes (rode a opção 7)')
        semDado = ("$($pS.Cobertura)" -ceq 'parcial: 8 de 10 fontes · 2 item(ns) não verificado(s)') -and ($pS.FontesLidas -eq 8)
        nada = ($null -eq $n.Indice) -and ("$($n.Rotulo)" -ceq 'não avaliado') -and ("$($n.Nivel)" -ceq 'NaoConsultado') -and ("$($n.Texto)" -ceq 'não avaliado — rode as opções 7 e 17 (somente leitura)')
        zeroLidas = ($null -eq $z.Indice) -and ("$($z.Nivel)" -ceq 'SemDado') -and ("$($z.Texto)" -ceq 'não avaliado — nenhuma fonte foi lida (0 de 10); veja os itens não verificados na opção 17') }) ("$($c.Texto) | $($p17.Texto) | $($pS.Texto)") }

Test-Caso -Id 'H3' -Tipo Positivo 'Linha de estado (Get-BlocoSaudeTela): sem índice calculado nada; não avaliada sem opções (NaoConsultado) ou sem fonte lida (SemDado); "NN/100 · rótulo" com "(cobertura parcial: opção N)" quando falta uma opção e "(cobertura parcial)" quando faltam fontes' {
    $eq = New-ModeloContagensT -Nomes $Script:NomesEquipT
    $b0 = @(Get-BlocoSaudeTela); $b1 = Get-BlocoSaudeTela -Saude (Get-IndiceSaude); $b2 = Get-BlocoSaudeTela -Saude (Get-IndiceSaude -Analise (New-ModeloContagensT -Lidas 0))
    $b3 = Get-BlocoSaudeTela -Saude (Get-IndiceSaude -Analise (New-ModeloContagensT -A 1 -P 1)); $b4 = Get-BlocoSaudeTela -Saude (Get-IndiceSaude -Equipamento $eq -Analise (New-ModeloContagensT -Lidas 4))
    $b5 = Get-BlocoSaudeTela -Saude (Get-IndiceSaude -Equipamento $eq -Analise (New-ModeloContagensT))
    Test-TudoT ([ordered]@{ nada = ($b0.Count -eq 0)
        semOpcoes = ("$($b1.Valor)" -ceq 'não avaliada (opções 7 e 17)') -and ("$($b1.Nivel)" -ceq 'NaoConsultado')
        semFonte = ("$($b2.Valor)" -ceq 'não avaliada (nenhuma fonte lida)') -and ("$($b2.Nivel)" -ceq 'SemDado')
        faltaOpcao = ("$($b3.Valor)" -ceq '93/100 · Bom no que foi lido (cobertura parcial: opção 7)') -and ("$($b3.Rotulo)" -ceq 'Saúde:')
        faltaFonte = ("$($b4.Valor)" -ceq '100/100 · Bom no que foi lido (cobertura parcial)'); completa = ("$($b5.Valor)" -ceq '100/100 · Bom') -and ("$($b5.Nivel)" -ceq 'Conforme') }) }

Test-Caso -Id 'H4' -Tipo Contrato 'Guia das opções ($Script:GuiaOpcoes): as 20 entradas = os números do menu Técnico (0–19), cada uma no MESMO grupo do menu, com Faz, NãoFaz, Tempo e risco (leitura 7, baixo 6, médio 4, alto 3); administrador "sim" exatamente nas opções [ADM] do menu; 7 e 17 somente leitura sem administrador' {
    Reset-CenarioA
    $mm = Get-ModeloMenuAtual
    $itens = @(@($mm.Grupos) | ForEach-Object { $g = $_; @($_.Itens) | ForEach-Object { [pscustomobject]@{ Numero = "$($_.Numero)"; Grupo = "$($g.Titulo)"; Adm = [bool]$_.RequerAdm } } })
    $G = @($Script:GuiaOpcoes)
    $grupoErrado = @(foreach ($e in $G) { $x = @($itens | Where-Object { $_.Numero -ceq "$($e.Numero)" }); if ($x.Count -ne 1 -or $x[0].Grupo -cne "$($e.Grupo)") { "$($e.Numero)" } })
    $admErrado = @(foreach ($e in $G) { $x = @($itens | Where-Object { $_.Numero -ceq "$($e.Numero)" }); if ($x.Count -eq 1 -and ($x[0].Adm -ne ("$($e.Admin)" -cmatch '^sim'))) { "$($e.Numero)" } })
    $incompletas = @($G | Where-Object { -not "$($_.Faz)".Trim() -or -not "$($_.NaoFaz)".Trim() -or -not "$($_.Tempo)".Trim() -or -not "$($_.Nome)".Trim() -or "$($_.Risco)" -notin @('leitura', 'baixo', 'medio', 'alto') } | ForEach-Object { "$($_.Numero)" })
    $riscos = (@('leitura', 'baixo', 'medio', 'alto') | ForEach-Object { $r = $_; '{0}={1}' -f $r, @($G | Where-Object { "$($_.Risco)" -ceq $r }).Count }) -join ','
    $leitura = @($G | Where-Object { "$($_.Numero)" -in @('7', '17') -and "$($_.Risco)" -ceq 'leitura' -and "$($_.Admin)" -cmatch '^não' }).Count
    Test-TudoT ([ordered]@{ vinte = ($G.Count -eq 20) -and ((@($G | ForEach-Object { [int]"$($_.Numero)" } | Sort-Object) -join ',') -ceq ((@($itens | ForEach-Object { [int]$_.Numero } | Sort-Object) -join ','))) -and ($itens.Count -eq 20)
        grupos = ($grupoErrado.Count -eq 0); admin = ($admErrado.Count -eq 0); completas = ($incompletas.Count -eq 0); riscos = ($riscos -ceq 'leitura=7,baixo=6,medio=4,alto=3'); leitura717 = ($leitura -eq 2) }) ('grupo: {0} | adm: {1} | incompletas: {2} | {3}' -f ($grupoErrado -join ','), ($admErrado -join ','), ($incompletas -join ','), $riscos) }

Test-Caso -Id 'H5' -Tipo Positivo 'Tela do guia (Add-LinhasGuia): sem número, as 20 opções por grupo; "17" só a 17 (faz, não faz, tempo e administrador); número fora do guia ("99") avisa e mostra TODAS; nenhuma linha passa de L-1 em 60, 80 e 120; o rodapé lembra que o guia só explica; Show-GuiaOpcoes: cabeçalho e UMA tela (nada com -Silencioso)' {
    Reset-CenarioA
    $tela = { param([string]$N, [int]$L = 80) $lin = New-Object System.Collections.ArrayList; Add-LinhasGuia -Destino $lin -Guia $Script:GuiaOpcoes -Numero $N -Largura $L; , $lin }
    $todas = & $tela ''; $uma = & $tela '17'; $fora = & $tela '99'
    $nums = { param($Ls) @((Get-LinhasTextoT $Ls) | ForEach-Object { if ($_ -match '^ \[ ?(\d+)\] ') { $Matches[1] } }) }
    $larg = @(foreach ($N in @('', '17', '99')) { foreach ($L in @(60, 80, 120)) { $nl = Get-LargasT (& $tela $N $L) $L; if ($nl) { '{0}@{1}: {2}' -f $N, $L, $nl } } })
    $u = Get-TextoCorridoT $uma
    $ok = [ordered]@{ todas = (@(& $nums $todas).Count -eq 20); uma = ((@(& $nums $uma) -join ',') -ceq '17') -and ($u -match 'Faz: Eventos de 30 dias') -and ($u -match 'Não faz: Não corrige nada') -and ($u -match 'Administrador: não')
        fora = ((Get-TextoCorridoT $fora) -match 'A opção "99" não está no guia; abaixo, todas\.') -and (@(& $nums $fora).Count -eq 20)
        larguras = ($larg.Count -eq 0); rodape = ($u -match 'O guia só explica: cada opção continua com as próprias confirmações e travas\.') }
    Set-Mock 'Show-Cabecalho' { Add-Chamada 'Cabecalho' }
    Show-GuiaOpcoes -Numero '7'; $ok['silencioso'] = ($Script:TelasT.Count -eq 0) -and ((Get-Chamadas 'Cabecalho') -eq 0)
    $Script:Silencioso = $false; try { Show-GuiaOpcoes -Numero '7' } finally { $Script:Silencioso = $true }
    $ok['umaTela'] = ($Script:TelasT.Count -eq 1) -and ((Get-Chamadas 'Cabecalho') -eq 1) -and ((@(& $nums $Script:TelasT[0]) -join ',') -ceq '7')
    Test-TudoT $ok ($larg -join ' | ') }
}

# =============================================================================
#  R — RELATÓRIO E PRIVACIDADE
# =============================================================================
if (Test-Grupo 'R') {
Write-Host ''; Write-Host '=== R — SNAPSHOT ESQUEMA 7, JSON, HTML E TELEMETRIA ===' -ForegroundColor Cyan
function Set-OpcoesRelT { param([string]$Cenario = 'Problemas', [switch]$SemProgramas, [switch]$SemAtendimento)
    $Script:Estado.Analise = Get-ModeloT $Cenario
    if (-not $SemProgramas) { $Script:Estado.Programas = Get-ModeloProgramas -Programas (New-ProgramasT) -Inicializacao (New-InicializacaoT) -AgoraUtc $Script:AgoraAnaliseT }
    if (-not $SemAtendimento) { $Script:Estado.Atendimento = New-Atendimento -Chamado $Script:ChamadoSecretoT -Tecnico $Script:UsuarioSecretoT -Observacao $Script:ObsSecretaT -AgoraUtc $Script:AgoraAnaliseT } }

Test-Caso -Id 'R1' -Tipo Contrato 'Snapshot ESQUEMA 7 (só acréscimos): Saude, Analise, Programas e Atendimento entre Equipamento e Privacidade, nulos sem as opções; no JSON, AUSENTES sem as opções e acrescentados NO FIM (nessa ordem) com elas; Saude só com a 7 ou a 17; cada seção = a conversão do modelo do estado' {
    Reset-CenarioRelA
    $s0 = New-SnapshotExecucao; $j0 = ConvertTo-ObjetoRelatorioJson -Snapshot $s0
    $nomes = @($s0.PSObject.Properties.Name); $iEq = [Array]::IndexOf([string[]]$nomes, 'Equipamento')
    Set-OpcoesRelT; $s1 = New-SnapshotExecucao; $j1 = ConvertTo-ObjetoRelatorioJson -Snapshot $s1
    Reset-CenarioRelA; $Script:Estado.Atendimento = New-Atendimento -Chamado 'X' -AgoraUtc $Script:AgoraAnaliseT; $j2 = ConvertTo-ObjetoRelatorioJson -Snapshot (New-SnapshotExecucao)
    $k0 = @($j0.Keys); $k1 = @($j1.Keys)
    Reset-CenarioRelA; Set-OpcoesRelT; $espAn = (ConvertTo-AnaliseRelatorio -Modelo $Script:Estado.Analise) | ConvertTo-Json -Depth 12 -Compress; $s3 = New-SnapshotExecucao
    Test-TudoT ([ordered]@{ esquema = ($s0.Esquema -eq 7) -and ($s1.Esquema -eq 7)
        ordem = ($iEq -ge 0) -and ((@($nomes | Select-Object -Skip $iEq -First 6) -join ',') -ceq 'Equipamento,Saude,Analise,Programas,Atendimento,Privacidade')
        nulos = ($null -eq $s0.Saude) -and ($null -eq $s0.Analise) -and ($null -eq $s0.Programas) -and ($null -eq $s0.Atendimento)
        jsonSem = (@($k0 | Where-Object { $_ -in @('Saude', 'Analise', 'Programas', 'Atendimento') }).Count -eq 0)
        jsonCom = ((@($k1) -join ',') -ceq ((@($k0) + @('Saude', 'Analise', 'Programas', 'Atendimento')) -join ','))
        saudeSoCom717 = ((@($j2.Keys | Where-Object { $_ -in @('Saude', 'Analise', 'Programas', 'Atendimento') }) -join ',') -ceq 'Atendimento')
        secao = (($s3.Analise | ConvertTo-Json -Depth 12 -Compress) -ceq $espAn) -and ($s3.Saude.Indice -eq 0) -and ("$($s3.Atendimento.Chamado)" -ceq $Script:ChamadoSecretoT) }) ((@($k1) | Select-Object -Last 5) -join ',') }

Test-Caso -Id 'R2' -Tipo Contrato 'Seção Analise do relatório: campos na ordem (Versao … Achados), fontes com estado e erro, os achados de TODAS as áreas com área, nível, texto, evidência e próximo passo; o dispositivo com erro no campo Perifericos.ComErro[].Dispositivo; sem leitura, os 5 "não verificado" e NENHUMA medida inventada (nulos)' {
    $r = ConvertTo-AnaliseRelatorio -Modelo (Get-ModeloT 'Problemas'); $z = ConvertTo-AnaliseRelatorio -Modelo (Get-ModeloT 'SemLeitura')
    Test-TudoT ([ordered]@{ campos = ((@($r.PSObject.Properties.Name) -join ',') -ceq 'Versao,ColetadoEmUtc,Modo,Segundos,Resumo,Fontes,Estabilidade,TelasAzuis,Aplicativos,Inicializacao,Desempenho,Protecao,Energia,Perifericos,Achados')
        achados = (@($r.Achados).Count -eq 25) -and (@($r.Achados | Where-Object { (@($_.PSObject.Properties.Name) -join ',') -cne 'Area,Nivel,Texto,Evidencia,ProximoPasso' }).Count -eq 0)
        dispositivo = (@($r.Perifericos.ComErro).Count -eq 1) -and ("$($r.Perifericos.ComErro[0].Dispositivo)" -ceq $Script:CameraSecretaT) -and ($r.Perifericos.ComErro[0].Codigo -eq 28)
        semLeitura = (@($z.Achados | Where-Object { "$($_.Nivel)" -ceq 'SemDado' }).Count -eq 5) -and (@($z.Achados).Count -eq 5) -and ($null -eq $z.Desempenho.CpuPct) -and ($null -eq $z.Inicializacao.MedianaSeg) -and
                     (-not $z.Estabilidade -or -not $z.Estabilidade.Lida) -and ("$($z.Fontes.Eventos.Estado)" -ceq 'TempoEsgotado')
        semModelo = ($null -eq (ConvertTo-AnaliseRelatorio -Modelo $null)) }) }

Test-Caso -Id 'R3' -Tipo Contrato 'HTML: o painel (anel do índice) sempre no topo; as seções Análise, Programas e Atendimento SÓ com as opções; nenhum <script> novo (o único continua o da 7.3.7) e nenhum atributo on…= nas seções novas; texto de achado e do atendimento ESCAPADO; sem leitura, "não verificado" e o painel "Não avaliada" — "sem problemas" só aparece NEGADO ("nunca como", "não é") e nada diz "nada a corrigir"' {
    Reset-CenarioRelA; Set-OpcoesRelT
    $Script:Estado.Atendimento = New-Atendimento -Chamado '<b>X</b>' -Tecnico 'a&b' -Observacao '"aspas"' -AgoraUtc $Script:AgoraAnaliseT
    $per = New-PerifericosT -Cenario 'Problemas'; $per.Dispositivos.Itens[1].Nome = '<img src=x onerror=alert(1)>'
    $lt = New-LeiturasAnaliseT -Cenario 'Problemas'; $lt.Resultados['Perifericos'] = New-ResultadoFonteT -Saida $per
    $Script:Estado.Analise = Get-ModeloAnalise -Leituras $lt -AgoraUtc $Script:AgoraAnaliseT
    $snap = New-SnapshotExecucao; $h = ConvertTo-RelatorioHtml -Snapshot $snap
    $novas = (ConvertTo-SecaoHtmlPainel -Snapshot $snap) + (ConvertTo-SecoesHtmlDiagnostico -Snapshot $snap)
    Reset-CenarioRelA; $h0 = ConvertTo-RelatorioHtml -Snapshot (New-SnapshotExecucao)
    Reset-CenarioRelA; $Script:Estado.Analise = Get-ModeloT 'SemLeitura'; $sz = New-SnapshotExecucao; $hz = ConvertTo-RelatorioHtml -Snapshot $sz
    $fz = (ConvertTo-SecaoHtmlPainel -Snapshot $sz) + (ConvertTo-SecoesHtmlDiagnostico -Snapshot $sz)
    $id = { param([string]$T, [string]$I) $T.Contains(('id="{0}"' -f $I)) }
    Test-TudoT ([ordered]@{ painel = (& $id $h 'painel') -and (& $id $h0 'painel') -and ([regex]::Matches($h, '<svg').Count -eq 1)
        secoesCom = (& $id $h 'analise') -and (& $id $h 'programas') -and (& $id $h 'atendimento')
        secoesSem = -not ((& $id $h0 'analise') -or (& $id $h0 'programas') -or (& $id $h0 'atendimento'))
        umScript = ([regex]::Matches($h, '<script').Count -eq 1) -and ([regex]::Matches($h0, '<script').Count -eq 1) -and ($novas -notmatch '<script') -and ($novas -notmatch '<[a-z][^>]*\son[a-z]+\s*=')
        escapado = (-not $h.Contains('<b>X</b>')) -and $h.Contains('&lt;b&gt;X&lt;/b&gt;') -and (-not $h.Contains('<img src=x')) -and $h.Contains('&lt;img src=x onerror=alert(1)&gt;')
        semLeitura = ($fz -match 'não verificado') -and ($fz -match 'Não avaliada') -and ($fz -match 'Nenhuma fonte foi lida') -and ($fz -notmatch 'nada a corrigir') -and
                     ([regex]::Matches($hz, 'sem problemas').Count -eq [regex]::Matches($hz, '(nunca como|não é) "sem problemas"').Count)
        semOpcoes = ($h0 -match 'Não avaliada') -and ($h0 -match 'Rode as opções 7 e 17') }) }

Test-Caso -Id 'R4' -Tipo Contrato 'Telemetria (Get-PacoteTelemetria, com o relatório JSON da sessão na sandbox): o nome do dispositivo (no campo e no TEXTO do achado), o chamado, o técnico e a observação NÃO saem — viram pseudônimos h…; níveis, códigos e contagens continuam; o relatório LOCAL mantém tudo (controle)' {
    Reset-CenarioRelA; Set-OpcoesRelT
    $rel = ConvertTo-ObjetoRelatorioJson -Snapshot (New-SnapshotExecucao)
    $arq = Join-Path $Script:H.TmpBase 'relatorio-800.json'; [IO.File]::WriteAllText($arq, ($rel | ConvertTo-Json -Depth 16), (New-Object System.Text.UTF8Encoding $false))
    $Script:Estado.JsonFile = $arq; $Script:Config.TelemetriaMascararIdentidade = $true
    $p = Get-PacoteTelemetria; $o = $p | ConvertFrom-Json; $a = $o.Relatorio.Analise; $at = $o.Relatorio.Atendimento
    $local = [IO.File]::ReadAllText($arq)
    $vaz = @($Script:SegredosT | Where-Object { $p.IndexOf($_, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
    $pseud = @($at.Chamado, $at.Tecnico, $at.Observacao, @($a.Perifericos.ComErro)[0].Dispositivo)
    $cam = @($a.Achados | Where-Object { "$($_.Area)" -ceq 'Perifericos' -and "$($_.Texto)" -cmatch ': driver não instalado$' })
    Test-TudoT ([ordered]@{ semSegredos = ($vaz.Count -eq 0); pseudonimos = (@($pseud | Where-Object { "$_" -notmatch '^h[0-9a-f]{8}$' }).Count -eq 0)
        textoMascarado = ($cam.Count -eq 1) -and ("$($cam[0].Texto)" -cmatch '^h[0-9a-f]{8}: driver não instalado$')
        codigos = ("$($a.Resumo.Nivel)" -ceq 'Falha') -and (@($a.Perifericos.ComErro)[0].Codigo -eq 28) -and ($o.Relatorio.Saude.Indice -eq 0) -and ($o.Relatorio.Programas.Inicializacao.Ativos -eq 5)
        controleLocal = $local.Contains($Script:CameraSecretaT) -and $local.Contains($Script:ChamadoSecretoT) -and $local.Contains($Script:UsuarioSecretoT) }) ("vazou: $($vaz -join ', ') | não pseudônimo: $((@($pseud | Where-Object { "$_" -notmatch '^h[0-9a-f]{8}$' })) -join ', ')") }
}

# =============================================================================
#  S — ESTRUTURA, PUREZA E GUARDAS
# =============================================================================
if (Test-Grupo 'S') {
Write-Host ''; Write-Host '=== S — ESTRUTURA DAS PARTES, PUREZA E GUARDAS DO HARNESS ===' -ForegroundColor Cyan
# [parte, nº de funções, atribuições permitidas no nível superior]
$Script:PartesAnaliseT = @(@('28-Analise-Leituras.ps1', 8, @('$Script:FontesAnalise')), @('28b-Analise-Decisoes.ps1', 21, @('$Script:LimitesAnalise', '$Script:CodigosParada')),
    @('28c-Analise-Tela-Relatorio.ps1', 10, @()), @('30-Saude-Guia.ps1', 6, @('$Script:PesosSaude', '$Script:GuiaOpcoes')), @('20c-Relatorio-Painel.ps1', 5, @('$Script:CircunferenciaAnelSaude')))

Test-Caso -Id 'S1' -Tipo Contrato 'Estrutura das partes da opção 17, do índice e do painel (28, 28b, 28c, 30 e 20c): até 600 linhas, UTF-8 com BOM e CRLF, o cabeçalho do projeto ("# 8.0.0 — ..."), "Só definições"; no nível superior só funções e as tabelas declaradas; toda função com a ajuda marcada (PURA, EFEITO, TELA, LEITURA DO ESTADO ou HTML); Write-Log só INFO; nenhum Write-Host' {
    $r = [ordered]@{}; $funcs = @{}; $writeLog = New-Object System.Collections.ArrayList; $wh = New-Object System.Collections.ArrayList
    $mc = Get-ModuloCodigo -Caminho $ScriptPath; $regioes = [ordered]@{}
    if ($mc.Empacotado) {
        . (Join-Path $raiz 'Tools\New-BundleModulo.ps1') -SomenteFuncoes
        $bPsm = [IO.File]::ReadAllBytes($mc.ModuloRaiz); $tPsm = [Text.Encoding]::UTF8.GetString($bPsm, 3, $bPsm.Length - 3)
        foreach ($g in @(Get-RegioesBundle -Texto (Get-TextoNormalizado $tPsm))) { $regioes[$g.Nome] = "$($g.Texto)" }
    }
    foreach ($arq in $Script:PartesAnaliseT) {
        if ($mc.Empacotado) {
            if (-not $regioes.Contains($arq[0])) { $r[$arq[0]] = $false; continue }
            $p = $null; $b = $bPsm; $txt = $regioes[$arq[0]] + "`r`n"; $txtQ = $tPsm
        } else {
            $p = Join-Path $Script:PrivT $arq[0]
            if (-not [IO.File]::Exists($p)) { $r[$arq[0]] = $false; continue }
            $b = [IO.File]::ReadAllBytes($p); $txt = [Text.Encoding]::UTF8.GetString($b, 3, $b.Length - 3); $txtQ = $txt
        }
        $linhas = @($txt -split "`r`n"); $tk = $null; $er = $null
        $ast = if ($p) { [System.Management.Automation.Language.Parser]::ParseFile($p, [ref]$tk, [ref]$er) } else { [System.Management.Automation.Language.Parser]::ParseInput($txt, [ref]$tk, [ref]$er) }
        $outros = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] -and
            -not ($_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and @($arq[2]) -contains $_.Left.Extent.Text) })
        $fs = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))
        foreach ($f in $fs) { $funcs[$f.Name] = $f }
        $semAjuda = @($fs | Where-Object { $c = if ($_.Body.Extent.Text -match '<#([\s\S]*?)#>') { $Matches[1] } else { '' }; $c -cnotmatch '^\s*(PURA|EFEITO|TELA|LEITURA DO ESTADO|HTML) \(' } | ForEach-Object { $_.Name })
        foreach ($c in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -in @('Write-Log', 'Write-Host') }, $true)) {
            if ($c.GetCommandName() -eq 'Write-Host') { [void]$wh.Add("$($arq[0]): $($c.Extent.Text)"); continue }
            $pos = @($c.CommandElements | Select-Object -Skip 1 | Where-Object { $_ -isnot [System.Management.Automation.Language.CommandParameterAst] })
            if ($pos.Count -lt 2 -or $pos[1] -isnot [System.Management.Automation.Language.StringConstantExpressionAst] -or $pos[1].Value -cne 'INFO') { [void]$writeLog.Add($c.Extent.Text) } }
        $r[$arq[0]] = ($b.Length -gt 3) -and ($b[0] -eq 0xEF) -and ($b[1] -eq 0xBB) -and ($b[2] -eq 0xBF) -and (-not ($txtQ -replace "`r`n", '').Contains("`n")) -and ($linhas.Count -le 601) -and
                      ($linhas[0] -ceq '# Manutenção Windows Unificada — módulo ManutencaoWindows') -and ($linhas[1] -ceq ('# ' + [IO.Path]::GetFileNameWithoutExtension($arq[0]))) -and ($linhas[2] -like '# 8.0.0 — *') -and
                      $txt.Contains('Só definições') -and ($er.Count -eq 0) -and ($outros.Count -eq 0) -and ($semAjuda.Count -eq 0) -and ($fs.Count -eq $arq[1])
        if (-not $r[$arq[0]]) { Write-Host ('      {0}: {1} linhas, {2} funções, sem ajuda: {3}, nível superior: {4}' -f $arq[0], $linhas.Count, $fs.Count, ($semAjuda -join ','), $outros.Count) -ForegroundColor Yellow }
    }
    $r['writeLogInfo'] = ($writeLog.Count -eq 0); $r['semWriteHost'] = ($wh.Count -eq 0)
    $Script:FuncsAnaliseT = $funcs
    Test-TudoT $r ((@($writeLog) + @($wh) | Select-Object -First 3) -join ' | ') }

Test-Caso -Id 'S2' -Tipo Contrato 'Pureza: as funções declaradas "pura:" nessas partes estão em $Script:FuncoesPurasTela e passam por Get-ImpurezasFuncao (sem Windows, $Host nem estado global); as de HTML passam com o escape (ConvertTo-TextoHtml) e o .Append() do StringBuilder LOCAL, e ficam FORA da lista, como as leituras, a orquestração e as telas' {
    $funcs = $Script:FuncsAnaliseT
    if (-not $funcs) { $funcs = @{}; foreach ($c in @(Get-Command -CommandType Function)) { $funcs[$c.Name] = $c.ScriptBlock.Ast } }
    $nd = $Script:FuncoesNovasPorVersao[$Script:Rel800]
    $nasPartes = @($funcs.Keys | Where-Object { $nd -and $nd.Contains($_) })
    $puras = @($nasPartes | Where-Object { "$($nd[$_])" -cmatch '^pura:' }); $outras = @($nasPartes | Where-Object { "$($nd[$_])" -cnotmatch '^pura:' })
    $permitidos = @($Script:FuncoesPurasTela) + @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'Group-Object', 'New-Object', 'Format-Bytes')
    $impuras = @(foreach ($n in $puras) { $x = @(Get-ImpurezasFuncao -Funcao $funcs[$n] -Permitidos $permitidos); if ($x.Count) { '{0}: {1}' -f $n, ($x -join '; ') } })
    $html = @($outras | Where-Object { $_ -match 'Html' })
    $permHtml = $permitidos + @('ConvertTo-TextoHtml', 'Select-CamposRelatorio') + @($html) + @('ConvertTo-SecaoHtmlEquipamento', 'ConvertTo-SecaoHtmlAnalise', 'ConvertTo-SecaoHtmlProgramas', 'Get-SvgAnelSaude', 'Get-ClasseNivelHtml', 'Get-AtalhosRelatorioHtml')
    # o HTML escreve num StringBuilder LOCAL (New-Object System.Text.StringBuilder): .Append() só muda esse objeto — permitido só aqui
    $metOrig = $Script:PurezaMetodosPermitidos
    try { $Script:PurezaMetodosPermitidos = @($metOrig) + @('append')
        $impHtml = @(foreach ($n in $html) { $x = @(Get-ImpurezasFuncao -Funcao $funcs[$n] -Permitidos $permHtml); if ($x.Count) { '{0}: {1}' -f $n, ($x -join '; ') } })
    } finally { $Script:PurezaMetodosPermitidos = $metOrig }
    $sbFora = @($html | Where-Object { $tx = $funcs[$_].Extent.Text; $tx -match '\.Append\(' -and $tx -notmatch 'New-Object System\.Text\.StringBuilder' })
    Test-TudoT ([ordered]@{ declaradas = ($nasPartes.Count -eq 50); puras = ($puras.Count -ge 30) -and ($impuras.Count -eq 0) -and (@($puras | Where-Object { $Script:FuncoesPurasTela -notcontains $_ }).Count -eq 0)
        foraDaLista = (@($outras | Where-Object { $Script:FuncoesPurasTela -contains $_ }).Count -eq 0); html = ($html.Count -ge 4) -and ($impHtml.Count -eq 0) -and ($sbFora.Count -eq 0) }) ('{0} nas partes, {1} puras | {2}' -f $nasPartes.Count, $puras.Count, ((@($impuras) + @($impHtml) | Select-Object -First 3) -join ' | ')) }

Test-Caso -Id 'S3' -Tipo Contrato -EsperaViolacao 'Guardas do Harness: Invoke-LeiturasAnalise, Get-WinEvent e Get-CimInstance NÃO simulados lançam e registram violação (nada do Windows é lido por engano); estão nas listas de guarda' {
    Reset-CenarioA
    $n = 0
    foreach ($b in @({ Invoke-LeiturasAnalise }, { Get-WinEvent -LogName System -MaxEvents 1 }, { Get-CimInstance -ClassName Win32_OperatingSystem })) { try { $null = & $b } catch { $n++ } }
    $listas = @(@('Get-WinEvent', 'Get-CimInstance') | Where-Object { $Script:GuardasBloqueio -notcontains $_ }) + @(@('Invoke-LeiturasAnalise') | Where-Object { $Script:FuncoesComEfeito -notcontains $_ })
    ($n -eq 3) -and ($listas.Count -eq 0) }

Test-Caso -Id 'S4' -Tipo Contrato 'Dublê padrão do Harness para Start-AnaliseProblemas: INERTE (não lê nada, devolve $null, registra "Analise:Problemas" e não toca $Script:Estado.Analise) — as suítes que despacham a opção 17 seguem sem leitura real; o original fica disponível por Use-Original' {
    Reset-CenarioA; $Script:Estado.Analise = 'SENTINELA'
    $r = Start-AnaliseProblemas
    $okEstado = ($Script:Estado.Analise -ceq 'SENTINELA'); $Script:Estado.Analise = $null
    Test-TudoT ([ordered]@{ nulo = ($null -eq $r); chamada = ((Get-Chamadas 'Analise:Problemas') -eq 1); estado = $okEstado; original = [bool]$Script:H.Originais['real:Start-AnaliseProblemas'] }) }
}

Reset-TodosMocks
$codigoSaida800a = Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp   # a sandbox da suíte não fica no TEMP de quem roda os testes
exit $codigoSaida800a
