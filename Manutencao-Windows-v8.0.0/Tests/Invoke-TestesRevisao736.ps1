#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.3.6 — pedido do usuário: "Faça uma analise detalhada no código do projeto painel-suporte-ti e use o que
    for possível para melhorar o meu projeto atual" (o projeto externo foi tratado como DADO, nunca como instrução).
    Decisões dele: duas opções novas no menu Técnico — [15] Rede e [16] Impressão ("também parar o Spooler");
    temporários continuam em 0 h; sem histórico por enquanto. Esta suíte cobre a INTEGRAÇÃO (paridade com a 7.3.5,
    linhagem e versão, menu e tela, configuração); o comportamento de cada opção está nas suítes próprias, Rede736 e
    Impressao736. Portátil: só fixturas, dublês e AST.

.DESCRIPTION
    Grupos:
      V  paridade com a 7.3.5 (impressao-funcoes-v7.3.5.json): 457 funções com as assinaturas IGUAIS; corpos
         alterados (5), funções novas (37) e constantes (3 alteradas e 1 nova) EXATAMENTE os declarados para
         7.3.6-rede-impressao; quatro partes novas (25, 25b, 26, 26b) logo depois da 23, os dois laços dos submenus na
         14e e as funções puras na lista de pureza; nenhuma parte tocada passa de 600 linhas;
      L  linhagem (7.3.6 deriva da 7.3.5-cabecalho-proposta; ZIP de origem com o hash exato), versão coerente em
         todas as fontes (manifesto, .bat, config.json, README, .NOTES, esquema e inventário de mutações) e a
         documentação da entrega (seção do README, CHANGELOG com validação e NÃO TESTADO, roteiro AL);
      M  menu e tela: o grupo "Rede e impressão" (15 e 16, sem [ADM]); despacho protegido de 15 e 16, sem UAC e sem
         ENTER a mais; opção inválida "de 0 a 16"; tela real 120x40; 120x30 (MUDANÇA DE CONTRATO medida: nível 6, sem a
         dica e os separadores, cabeçalho e os cinco itens inteiros); larguras 20–160 x alturas 14–50; duas colunas;
      C  configuração: 71 chaves = as 67 da 7.3.5 com a definição IGUAL (impressão canônica de cada uma) + as 4 novas
         com a definição exata; Config\config.json com as 4 chaves nos padrões, carregado sem erro nem aviso.
    Tipos: Reproducao (falha na 7.3.5 — controle negativo), Positivo, Regressao, Contrato.

.EXAMPLE
    .\Invoke-TestesRevisao736.ps1
    .\Invoke-TestesRevisao736.ps1 -ScriptPath ..\..\Manutencao-Windows-v7.3.5\Manutencao-Windows.ps1   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('V', 'L', 'M', 'C'),
    [switch]$Detalhado
)

$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Revisao736'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('V', 'L', 'M', 'C') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw736integracao'
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
. (Join-Path $raizTestes 'TelaObjetos.ps1')
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
Write-Host ("Script: {0} | importação: {1} ({2} definições) | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $plano.Definicoes, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false; $Modo = 'Interativo'
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $RelatorioHtml = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
$raiz = Split-Path -Parent $ScriptPath
$Script:FxT = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxT[$f.Nome] = $f }
$Script:Rel736 = '7.3.6-rede-impressao'
$Script:SecoesT = @('--- LIMPEZA E MANUTENÇÃO ---', '--- DIAGNÓSTICO ---', '--- SISTEMA E SEGURANÇA ---', '--- PERFIS DE USUÁRIO ---', '--- REDE E IMPRESSÃO ---', '--- CONFIGURAÇÃO ---')
$Script:ItensT = @('TPM 2.0', 'Secure Boot', 'Certificados UEFI', 'Disco C:', 'Data e hora')
# 8.0.0 — contrato POR RELEASE nos casos marcados "8.0.0+": o grupo "Atendimento" (17, 18 e 19) entra depois de "Rede e
# impressão" e antes de "Configuração" (7ª seção; Get-AcrescimosContrato) e a tela principal fica mais alta (medido na revisão
# da rodada, Revisao800 M6)
$Script:Desde800 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte'
if ($Script:Desde800) { $Script:SecoesT = @('--- LIMPEZA E MANUTENÇÃO ---', '--- DIAGNÓSTICO ---', '--- SISTEMA E SEGURANÇA ---', '--- PERFIS DE USUÁRIO ---', '--- REDE E IMPRESSÃO ---', '--- ATENDIMENTO ---', '--- CONFIGURAÇÃO ---') }
# 0–16 obrigatórias; um release posterior que acrescente opções as declara em Get-AcrescimosContrato (Harness)
$Script:OpcoesT = (@(@(0..16) + @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath | Where-Object { $_ -gt 16 })) | Sort-Object -Unique) -join ','

function Reset-CenarioT {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear()
    Set-EstadoFixtura -Fixtura $Script:FxT['TodosConformes']
    $Script:NaoPausar = $true; $Script:Silencioso = $true; $Script:PaginaTela = 0
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false
    Set-Mock 'Clear-Host' { Add-Chamada 'Limpou' }
    Set-LarguraT 120 40
}
function Set-LarguraT { param([int]$L, [int]$A = 40)
    $Script:DimT = [pscustomobject]@{ Largura = $L; Altura = $A }
    Set-Mock 'Get-DimensoesConsole' { $Script:DimT } }
function Test-TudoT { param([System.Collections.IDictionary]$Partes, [string]$Diag = '')
    $ruins = @($Partes.Keys | Where-Object { -not $Partes[$_] })
    if ($ruins.Count) { Write-Host ('      falhou: {0}{1}' -f ($ruins -join ', '), $(if ($Diag) { ' | ' + $Diag } else { '' })) -ForegroundColor Yellow }
    return ($ruins.Count -eq 0) }
# texto de cada linha (os segmentos da MESMA linha, na ordem) pelo leitor de objetos Get-TextosSegmentos (770 O1)
function Get-LinhasTextoT { param($Linhas) @(@($Linhas) | ForEach-Object { (Get-TextosSegmentos $_) -join '' }) }
function Get-IndicesT { param([string[]]$Textos, [string]$Padrao) @(for ($i = 0; $i -lt $Textos.Count; $i++) { if ($Textos[$i] -cmatch $Padrao) { $i } }) }
# tela principal ENXUTA de uma fixtura (os mesmos modelos de Show-TelaPrincipal)
function Get-TelaE { param([string]$Nome, [int]$L, [int]$A, [switch]$SemAdm)
    Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; if ($SemAdm) { $Script:Ambiente.Administrador = $false }
    $cab = Get-ModeloCabecalhoAtual
    $argsE = @{ Painel = (Get-ModeloPainelAtual); Politicas = (Get-ModeloPoliticasAtual); Cabecalho = $cab; Simulacao = ([bool]$Script:Estado.Simulacao) }
    if ((Get-Command Get-ModeloEstadoTela).Parameters.ContainsKey('Administrador')) { $argsE.Administrador = [bool]$Script:Ambiente.Administrador }
    # 8.0.0+: como Show-TelaPrincipal, o estado leva o índice de saúde (o bloco "Saúde:" da linha de estado) — a tela real
    if ((Get-Command Get-ModeloEstadoTela).Parameters.ContainsKey('Saude')) { $argsE.Saude = Get-ModeloSaudeAtual }
    $est = Get-ModeloEstadoTela @argsE
    Format-TelaPrincipalEnxuta -Cabecalho $cab -Menu (Get-ModeloMenuAtual) -Estado $est -Largura $L -Altura $A }
# tela pelo caminho REAL (Show-TelaPrincipal) com o tamanho simulado
function Get-TelaRealT { param([string]$Nome, [int]$L, [int]$A, [switch]$SemAdm)
    Reset-CenarioT; Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; if ($SemAdm) { $Script:Ambiente.Administrador = $false }; Set-LarguraT $L $A
    $Script:Silencioso = $false
    try { $null = & { Show-TelaPrincipal } 6> $null } finally { $Script:Silencioso = $true }
    $Script:UltimaTela }
# leitura do operador: fila de OBJETOS ($null = fim da entrada); fila vazia => $null; além do limite => exceção (laço)
function Set-LeiturasT { param([object[]]$R = @(), [int]$Limite = 8)
    $Script:FilaLeituraT = New-Object System.Collections.Queue; foreach ($x in @($R)) { $Script:FilaLeituraT.Enqueue($x) }
    $Script:LeiturasT = 0; $Script:LimiteLeiturasT = $Limite
    Set-Mock 'Read-Host' { param($Prompt) $Script:LeiturasT++; Add-Chamada 'Leitura'
        if ($Script:LeiturasT -gt $Script:LimiteLeiturasT) { throw 'LACO: a pergunta foi repetida depois do fim da entrada' }
        if ($Script:FilaLeituraT.Count) { return $Script:FilaLeituraT.Dequeue() }; return $null } }
# menu Técnico REAL (Show-MenuTecnico) com dublês só nas bordas: tela, proteção (que EXECUTA o bloco), submenus, ENTER,
# UAC (recusado) e registro da solicitação; devolve as chamadas na ordem
function Invoke-MenuTecnicoT { param([object[]]$Leituras = @(), [switch]$SemAdm)
    Reset-CenarioT; if ($SemAdm) { $Script:Ambiente.Administrador = $false }
    Set-LeiturasT -R $Leituras
    $Script:MensagensT = New-Object System.Collections.ArrayList
    Set-Mock 'Show-TelaPrincipal' { param($Mensagem) [void]$Script:MensagensT.Add("$Mensagem") }
    Set-Mock 'Invoke-ComProtecao' { param($Bloco, $Nome) Add-Chamada ('Protecao:{0}' -f $Nome); & $Bloco }
    Set-Mock 'Show-MenuRede' { Add-Chamada 'Submenu:Rede' }
    Set-Mock 'Show-MenuImpressao' { Add-Chamada 'Submenu:Impressao' }
    Set-Mock 'Wait-Enter' { Add-Chamada 'Wait-Enter' }
    Set-Mock 'Confirm-ElevacaoOpcao' { param($Opcao, $Texto) Add-Chamada ('UAC:{0}' -f $Opcao); 'Recusou' }
    Set-Mock 'Register-Solicitacao' { Add-Chamada 'Solicitacao' }
    Set-Mock 'Start-Sleep' { param($Seconds, $Milliseconds) }
    $erro = $null
    try { $null = & { Show-MenuTecnico } 6> $null } catch { $erro = $_.Exception.Message }
    [pscustomobject]@{ Erro = $erro; Leituras = $Script:LeiturasT; Mensagens = @($Script:MensagensT)
                       Chamadas = @($Script:Chamadas | Where-Object { $_ -cne 'Leitura' -and $_ -cne 'Limpou' }) } }

# impressão canônica de um valor do esquema (independente do motor: chaves em ordem ordinal, números invariantes com o
# tipo) e o resumo SHA-256 (12 hex) — para provar que a definição de cada chave antiga não mudou
function Get-TextoCanonicoT { param($V)
    if ($null -eq $V) { return 'null' }
    if ($V -is [bool]) { if ($V) { return 'true' } else { return 'false' } }
    if ($V -is [string]) { return '"' + $V.Replace('\', '\\').Replace('"', '\"') + '"' }
    if ($V -is [System.Collections.IDictionary]) {
        $ks = [string[]]@($V.Keys | ForEach-Object { "$_" }); [Array]::Sort($ks, [StringComparer]::Ordinal)
        return '{' + ((@(foreach ($k in $ks) { $k + '=' + (Get-TextoCanonicoT $V[$k]) })) -join ';') + '}' }
    if ($V -is [System.Collections.IEnumerable]) { return '[' + ((@(foreach ($x in $V) { Get-TextoCanonicoT $x })) -join ',') + ']' }
    if ($V -is [System.IFormattable]) { return $V.GetType().Name + ':' + $V.ToString($null, [Globalization.CultureInfo]::InvariantCulture) }
    return "$V" }
function Get-HashCurtoT { param([string]$T)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($T)))).Replace('-', '').Substring(0, 12) } finally { $sha.Dispose() } }
# as 67 chaves da 7.3.5 e a impressão da definição de cada uma (tiradas do esquema da 7.3.5 nos dois motores, iguais);
# definições idênticas têm a mesma impressão (ex.: bool, padrão true, não destrutiva)
$Script:ImpressoesChaves735T = [ordered]@{
    'VersaoConfig' = 'C1594ABD6CB6'; 'DiasInatividade' = '81BFB7F6FA7E'; 'LimparWindowsTemp' = 'ACDE1D2561BD'
    'LimparPrefetch' = 'E33BDA0ED8C6'; 'LimparUserTemp' = 'ACDE1D2561BD'; 'LimparChrome' = 'ACDE1D2561BD'
    'LimparEdge' = 'ACDE1D2561BD'; 'LimparFirefox' = 'ACDE1D2561BD'; 'IgnorarNavegadoresEmUso' = 'ACDE1D2561BD'
    'LimparOutrosNavegadores' = 'ACDE1D2561BD'; 'NavegadoresAdicionaisHabilitados' = 'C70282E55CFC'; 'RaizesNavegadoresPortateis' = '4CF8C4AEB753'
    'NavegadoresPortateisConfigurados' = 'AC95FEE68443'; 'IdadeMinimaArquivoHoras' = '0A5B8BC9B579'; 'ProfundidadeMaxima' = 'B393FC051502'
    'LimparDadosPessoaisFirefox' = 'E21811FAE27F'; 'ExcluirContasLocais' = 'ECDA870B3E28'; 'PermitirRemoverPerfilDominio' = '2360FCDC747C'
    'PermitirRemoverPerfilEntraID' = '8ECBB2C56D69'; 'ForcarEncerramentoProcessos' = 'E21811FAE27F'; 'PermitirRemoverContaLocal' = '25C7646F46A9'
    'CriarBackupPerfil' = '434B2200F691'; 'DestinoBackup' = 'FFB6EC0FE656'; 'ModoSimulacao' = 'E33BDA0ED8C6'
    'PastaLogs' = '86EE04459B33'; 'DetalharItensNoLog' = 'ACDE1D2561BD'; 'GerarRelatorioJson' = 'E33BDA0ED8C6'
    'GerarRelatorioHtml' = 'ACDE1D2561BD'; 'TelaAscii' = 'E33BDA0ED8C6'; 'ExigirRelatorioJsonNoCorporativo' = 'E33BDA0ED8C6'
    'RetencaoLogsDias' = '3F4D6A581B2D'; 'LimiteDetalhamentoLogMB' = '63BB33502E7D'; 'TamanhoMaximoLogMB' = '3AEC9FEC63E0'
    'ExigirAssinaturaValida' = 'E33BDA0ED8C6'; 'VerificarIntegridadeBackupPorHash' = '434B2200F691'; 'ServidoresNTP' = '36DF704305B8'
    'SincronizarHoraNoInicio' = 'ACDE1D2561BD'; 'VerificarSegurancaNoInicio' = 'ACDE1D2561BD'; 'ReconfigurarPeersNTP' = 'E21811FAE27F'
    'ExecutarServicingNaManutencaoCompleta' = 'ACDE1D2561BD'; 'LimparComponentesSomenteSeRecomendado' = 'ACDE1D2561BD'; 'PermitirAtualizacaoCertificadosUEFI' = 'E21811FAE27F'
    'AtestarRecuperacaoBitLockerExterna' = 'E21811FAE27F'; 'ExcluirInativos365SemBackup' = '45D56C27352C'; 'LimiteDesvioRelogioSegundos' = '280FC68B7289'
    'ValidadeEvidenciaTemporalMinutos' = '2246BD71E4F5'; 'ConfigurarNTPEmDominio' = 'E21811FAE27F'; 'MarcarComoFonteConfiavel' = 'E21811FAE27F'
    'PermitirPoliticaLocal180' = 'BB81DA65A2B2'; 'PermitirPoliticaAD9Meses' = 'D2E0AFC1EB76'; 'PermitirPoliticaLocal365' = '20AEEED72FC9'
    'PermitirSelecaoSemBackup' = '2BD78EC88C61'; 'VersaoRegraSelecaoSemBackup' = '7F3016B0F8E1'; 'SidsProtegidosAdicionais' = '40BD7E1EA377'
    'TemaCores' = '6890F4F59360'; 'PermitirRemoverPerfisInativosAD' = 'FFCC2B088AD2'; 'PerfisInativosADSemBackup' = 'EA581863AA8F'
    'ExigirContaADDesabilitada' = 'E33BDA0ED8C6'; 'TimeoutConsultaADSegundos' = '51E15F2C1D00'; 'MaxControladoresConsultaAD' = 'B5E4BF435449'
    'ColetaParalela' = 'ACDE1D2561BD'; 'TelemetriaHabilitada' = 'E33BDA0ED8C6'; 'TelemetriaUrl' = 'F71D82F937B4'
    'TelemetriaVariavelToken' = 'C68DDBCF62D0'; 'TelemetriaMascararIdentidade' = 'ACDE1D2561BD'; 'TelemetriaTimeoutSegundos' = '60E0EFE4198F'
    'TempoMaximoAvaliacaoADMinutos' = '36FA5E6D77F2'
}
# as 4 chaves novas da 7.3.6: TestarConectividadeExterna = bool true não destrutiva; AlvosConectividade = array<string> com
# os 2 alvos; TimeoutConectividadeSegundos = int 3 (1–30); MinutosTrabalhoTravado = int 30 (1–1440), DESTRUTIVA
$Script:ImpressoesChaves736T = [ordered]@{
    'TestarConectividadeExterna' = 'ACDE1D2561BD'; 'AlvosConectividade' = '6889B758594E'; 'TimeoutConectividadeSegundos' = '9B2611C7244B'
    'MinutosTrabalhoTravado' = 'AD3571E2086E'
}

# =============================================================================
#  V — PARIDADE COM A 7.3.5
# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.3.5 (457 FUNÇÕES, ASSINATURAS, CONSTANTES, ESTRUTURA) ===' -ForegroundColor Cyan
$Script:ImpressaoBase736 = [IO.File]::ReadAllText((Join-Path $raizTestes 'impressao-funcoes-v7.3.5.json')) | ConvertFrom-Json
function Get-HashTexto736T { param([string]$Texto)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n", "`n"))))).Replace('-', '') } finally { $sha.Dispose() } }
function Get-ImpressaoAtual736T {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $fn = [ordered]@{}; $assin = [ordered]@{}; $atrTextos = [ordered]@{}; $atr = [ordered]@{}
    foreach ($f in @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))) {
        $fn[$f.Name] = Get-HashTexto736T $f.Extent.Text
        $p = if ($f.Body.ParamBlock) { @($f.Body.ParamBlock.Parameters) } else { @($f.Parameters) }
        $assin[$f.Name] = Get-HashTexto736T ((@($p | ForEach-Object { $_.Extent.Text -replace '\s+', ' ' })) -join ' | ')
    }
    foreach ($a in @(Get-ArquivosFuncoesModulo -Caminho $ScriptPath)) {
        $tk = $null; $er = $null; $arq = [System.Management.Automation.Language.Parser]::ParseFile($a, [ref]$tk, [ref]$er)
        foreach ($s in $arq.EndBlock.Statements) {
            if ($s -isnot [System.Management.Automation.Language.AssignmentStatementAst]) { continue }
            $k = $s.Left.Extent.Text
            if ($k -in @('$Script:ModuloEmpacotado', '$Script:ArquivosEmpacotados')) { continue }
            if ($atrTextos.Contains($k)) { $atrTextos[$k] += "`n" + $s.Extent.Text } else { $atrTextos[$k] = $s.Extent.Text }
        }
    }
    foreach ($k in $atrTextos.Keys) { $atr[$k] = Get-HashTexto736T $atrTextos[$k] }
    [pscustomobject]@{ Funcoes = $fn; Assinaturas = $assin; Atribuicoes = $atr }
}
$Script:ImpressaoAtual736 = Get-ImpressaoAtual736T
$Script:Decl736 = $Script:AlteracoesDeclaradasPorVersao[$Script:Rel736]

Test-Caso -Id 'V1' -Tipo Contrato 'Todas as 457 funções da 7.3.5 continuam presentes, com as assinaturas IGUAIS (nenhuma declarada com "ASSINATURA:" na 7.3.6)' {
    $base = $Script:ImpressaoBase736; $atual = $Script:ImpressaoAtual736
    if (-not $Script:Decl736) { return $false }
    $faltam = @($base.Funcoes.PSObject.Properties.Name | Where-Object { -not $atual.Funcoes.Contains($_) })
    $assin = @($base.Assinaturas.PSObject.Properties | Where-Object { $atual.Assinaturas.Contains($_.Name) -and $atual.Assinaturas[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $postAlt = Get-AlteracoesPosteriores -Versao $Script:Rel736
    $fora = @($assin | Where-Object { -not ($postAlt.Contains($_) -and "$($postAlt[$_])" -cmatch ': ASSINATURA:') })
    $declAssin = @($Script:Decl736.Keys | Where-Object { "$($Script:Decl736[$_])" -cmatch '^ASSINATURA:' })
    Test-TudoT ([ordered]@{ base457 = ($base.Total -eq 457) -and (@($base.Funcoes.PSObject.Properties).Count -eq 457); nenhumaFalta = ($faltam.Count -eq 0)
        assinaturas = ($fora.Count -eq 0) -and ($declAssin.Count -eq 0) }) ('faltam: {0} | assinaturas: {1}' -f ($faltam -join ','), ($assin -join ',')) }
Test-Caso -Id 'V2' -Tipo Contrato 'Corpos alterados contra a 7.3.5 = EXATAMENTE os 5 declarados para 7.3.6-rede-impressao (Show-MenuTecnico, Get-ModeloMenuTecnico, o rodapé da paginação em Split-TelaEmPaginas e a documentação de Format-TelaPrincipalEnxuta e Format-TelaPrincipal), cada um com motivo; funções novas = exatamente as 37 declaradas; 494 funções' {
    $base = $Script:ImpressaoBase736; $atual = $Script:ImpressaoAtual736
    $decl = $Script:Decl736; $novasDecl = $Script:FuncoesNovasPorVersao[$Script:Rel736]
    if (-not $decl -or $null -eq $novasDecl) { return $false }
    $mudaram = @($base.Funcoes.PSObject.Properties | Where-Object { $atual.Funcoes.Contains($_.Name) -and $atual.Funcoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $novas = @($atual.Funcoes.Keys | Where-Object { -not $base.Funcoes.PSObject.Properties[$_] })
    $postAlt = Get-AlteracoesPosteriores -Versao $Script:Rel736; $postNovas = Get-FuncoesNovasPosteriores -Versao $Script:Rel736
    $ruins = @($mudaram | Where-Object { -not $decl.Contains($_) -and -not $postAlt.Contains($_) }) + @($decl.Keys | Where-Object { $mudaram -notcontains $_ -or -not "$($decl[$_])".Trim() }) +
             @($novas | Where-Object { -not $novasDecl.Contains($_) -and -not $postNovas.Contains($_) }) + @($novasDecl.Keys | Where-Object { $novas -notcontains $_ -or -not "$($novasDecl[$_])".Trim() })
    Test-TudoT ([ordered]@{ declaradas = ($ruins.Count -eq 0); cinco = ($decl.Count -eq 5); trintaESeteNovas = ($novasDecl.Count -eq 37)
        total = ($atual.Funcoes.Count -eq (494 + @($postNovas.Keys | Where-Object { $novas -contains $_ }).Count)) }) ('divergentes: {0} | total {1}' -f ($ruins -join ','), $atual.Funcoes.Count) }
Test-Caso -Id 'V3' -Tipo Contrato 'Constantes de primeiro nível: nenhuma removida; alteradas ou novas = exatamente as 4 declaradas ($Script:Versao, $Script:Schema e $Script:FuncoesPurasTela alteradas; $Script:NomesModuloRede nova)' {
    $base = $Script:ImpressaoBase736; $atual = $Script:ImpressaoAtual736
    $decl = $Script:AtribuicoesPorVersao[$Script:Rel736]; if (-not $decl) { return $false }
    $faltam = @($base.Atribuicoes.PSObject.Properties.Name | Where-Object { -not $atual.Atribuicoes.Contains($_) })
    $alteradas = @($base.Atribuicoes.PSObject.Properties | Where-Object { $atual.Atribuicoes.Contains($_.Name) -and $atual.Atribuicoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $novas = @($atual.Atribuicoes.Keys | Where-Object { -not $base.Atribuicoes.PSObject.Properties[$_] })
    $tocadas = @($alteradas) + @($novas)
    $postAtr = Get-AtribuicoesPosteriores -Versao $Script:Rel736
    $ruins = @($tocadas | Where-Object { -not $decl.Contains($_) -and -not $postAtr.Contains($_) }) + @($decl.Keys | Where-Object { $tocadas -notcontains $_ -or -not "$($decl[$_])".Trim() })
    Test-TudoT ([ordered]@{ nenhumaFalta = ($faltam.Count -eq 0); exatas = ($ruins.Count -eq 0); quatro = ($decl.Count -eq 4)
        nomesRedeNova = ($novas -contains '$Script:NomesModuloRede') -and ($alteradas -notcontains '$Script:NomesModuloRede') }) ('faltam: {0} | divergentes: {1} | novas: {2}' -f ($faltam -join ','), ($ruins -join ','), ($novas -join ',')) }
Test-Caso -Id 'V4' -Tipo Reproducao 'Estrutura: 43 partes; 25-Rede, 25b-Rede-Acoes-Tela, 26-Impressao e 26b-Impressao-Acoes logo depois da 23, nessa ordem (declaradas, com motivo; nenhuma função movida); Show-MenuRede e Show-MenuImpressao só na 14e; as outras 35 funções novas nas quatro partes novas (8, 6, 11 e 10); as 19 puras na lista de pureza (Get-BlocoSondaRede e as de efeito fora dela); as partes tocadas (14, 14b, 14e, 14g, 25, 25b, 26, 26b) com no máximo 600 linhas' {
    # partes do módulo: fonte = Privado\*.ps1; pacote = as regiões do .psm1 empacotado (o texto de cada arquivo, conferido
    # pelo hash na montagem) — como a Revisao735; as mesmas asserções valem nos dois
    $partes = [ordered]@{}; $arqs = @(Get-ArquivosFuncoesModulo -Caminho $ScriptPath)
    if ($arqs.Count -eq 1 -and $arqs[0] -like '*.psm1') {
        . (Join-Path $raiz 'Tools\New-BundleModulo.ps1') -SomenteFuncoes
        foreach ($b in @(Get-RegioesBundle -Texto (Get-TextoNormalizado ([IO.File]::ReadAllText($arqs[0]))))) { $partes[$b.Nome] = "$($b.Texto)" }
    } else { foreach ($a in $arqs) { $partes[[IO.Path]::GetFileName($a)] = [IO.File]::ReadAllText($a) } }
    $est = $Script:EstruturaPorVersao[$Script:Rel736]; $novasDecl = $Script:FuncoesNovasPorVersao[$Script:Rel736]
    if (-not $est -or -not $novasDecl -or -not $partes.Contains('14e-Menus.ps1')) { return $false }
    $nomes = [string[]]@($partes.Keys); $novasPartes = @('25-Rede.ps1', '25b-Rede-Acoes-Tela.ps1', '26-Impressao.ps1', '26b-Impressao-Acoes.ps1')
    $i23 = [Array]::IndexOf($nomes, '23-Selecao-SemBackup.ps1')
    $depois = if ($i23 -ge 0) { @($nomes | Select-Object -Skip ($i23 + 1) -First 4) } else { @() }
    $fnPorParte = [ordered]@{}
    foreach ($k in $nomes) { $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseInput($partes[$k], [ref]$tk, [ref]$er)
        $fnPorParte[$k] = @($a.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false) | ForEach-Object { $_.Name }) }
    $menus = @('Show-MenuRede', 'Show-MenuImpressao')
    $fora14e = @($nomes | Where-Object { $_ -ne '14e-Menus.ps1' } | ForEach-Object { @($fnPorParte[$_]) } | Where-Object { $menus -contains $_ })
    $nasNovas = @($novasPartes | ForEach-Object { @($fnPorParte[$_]) })
    $outrasNovas = @($novasDecl.Keys | Where-Object { $menus -notcontains $_ })
    $puras = @($novasDecl.Keys | Where-Object { "$($novasDecl[$_])" -cmatch '^pura:' -and $_ -cne 'Get-BlocoSondaRede' })
    $naoPuras = @(@($novasDecl.Keys | Where-Object { "$($novasDecl[$_])" -cnotmatch '^pura:' }) + @('Get-BlocoSondaRede'))
    $tocadas = @('14-Tela-Primitivas.ps1', '14b-Tela-Modelos.ps1', '14e-Menus.ps1', '14g-Tela-Detalhes.ps1') + $novasPartes
    $grandes = @($tocadas | Where-Object { -not $partes.Contains($_) -or @(("$($partes[$_])".TrimEnd("`r", "`n") -split "`r?`n")).Count -gt 600 })
    $postArq = @((Get-EstruturaPosterior -Versao $Script:Rel736).ArquivosNovos.Keys)
    $ad = $est.ArquivosNovos
    # 8.0.0+ (mudanças DECLARADAS depois da 7.3.6, por release): as funções que SAÍRAM das quatro partes para partes novas
    # (EstruturaPorVersao, Movidas: Get-InterpretacaoConectividade -> 25c) contam no destino declarado, onde têm de estar; as
    # NOVAS declaradas depois (FuncoesNovasPorVersao: Get-ServidoresDnsUnicos, na 25) não contam entre as 35 da 7.3.6; por
    # parte, a contagem da 7.3.6 menos as que saíram mais as novas declaradas nela
    $espPorParte = '8,6,11,10'
    if (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte') {
        $estP = Get-EstruturaPosterior -Versao $Script:Rel736; $postNovas = Get-FuncoesNovasPosteriores -Versao $Script:Rel736
        $saidas = @($estP.Movidas.Keys | Where-Object { $novasPartes -contains "$($estP.Movidas[$_].De)" })
        $nasNovas = @(@($novasPartes | ForEach-Object { @($fnPorParte[$_]) } | Where-Object { -not $postNovas.Contains($_) }) +
                      @($saidas | Where-Object { @($fnPorParte["$($estP.Movidas[$_].Para)"]) -contains $_ }))
        $espPorParte = @(for ($i = 0; $i -lt $novasPartes.Count; $i++) { $p = $novasPartes[$i]
            @(8, 6, 11, 10)[$i] - @($saidas | Where-Object { "$($estP.Movidas[$_].De)" -ceq $p }).Count + @($fnPorParte[$p] | Where-Object { $postNovas.Contains($_) }).Count }) -join ','
    }
    Test-TudoT ([ordered]@{ quarentaETres = ($partes.Count -eq (43 + $postArq.Count)); ordem = ((@($depois) -join ',') -ceq ($novasPartes -join ','))
        declaradas = ($ad.Count -eq 4) -and ("$($ad['25-Rede.ps1'].Depois)" -ceq '23-Selecao-SemBackup.ps1') -and ("$($ad['25b-Rede-Acoes-Tela.ps1'].Depois)" -ceq '25-Rede.ps1') -and
                     ("$($ad['26-Impressao.ps1'].Depois)" -ceq '25b-Rede-Acoes-Tela.ps1') -and ("$($ad['26b-Impressao-Acoes.ps1'].Depois)" -ceq '26-Impressao.ps1') -and
                     (@($ad.Values | Where-Object { -not "$($_.Motivo)".Trim() }).Count -eq 0) -and ($est.Movidas.Count -eq 0)
        na14e = (@($fnPorParte['14e-Menus.ps1']) -contains 'Show-MenuRede') -and (@($fnPorParte['14e-Menus.ps1']) -contains 'Show-MenuImpressao') -and ($fora14e.Count -eq 0)
        novas = ($outrasNovas.Count -eq 35) -and ($nasNovas.Count -eq 35) -and (@($outrasNovas | Where-Object { $nasNovas -notcontains $_ }).Count -eq 0)
        porParte = ((@($novasPartes | ForEach-Object { @($fnPorParte[$_]).Count }) -join ',') -ceq $espPorParte)
        pureza = ($puras.Count -eq 19) -and (@($puras | Where-Object { $Script:FuncoesPurasTela -notcontains $_ }).Count -eq 0) -and (@($naoPuras | Where-Object { $Script:FuncoesPurasTela -contains $_ }).Count -eq 0)
        teto = ($grandes.Count -eq 0) }) ('{0} partes; depois da 23: {1}; acima de 600: {2}' -f $partes.Count, (@($depois) -join ','), ($grandes -join ',')) }
Test-Caso -Id 'V5' -Tipo Reproducao 'Manifesto do módulo: na FONTE, FileList = ManutencaoWindows.psd1, ManutencaoWindows.psm1 e TODAS as partes de Privado, na ordem de carga do .psm1 (43, com 25-Rede, 25b-Rede-Acoes-Tela, 26-Impressao e 26b-Impressao-Acoes depois da 23) e iguais ao disco; no PACOTE (um .psm1 só), FileList = .psd1 + .psm1' {
    $man = Import-PowerShellDataFile -LiteralPath (Join-Path $raiz 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1')
    $fl = @(@($man.FileList) | ForEach-Object { "$_" })
    $arqs = @(Get-ArquivosFuncoesModulo -Caminho $ScriptPath)
    $pacote = ($arqs.Count -eq 1 -and $arqs[0] -like '*.psm1')
    $esp = @('ManutencaoWindows.psd1', 'ManutencaoWindows.psm1') + @(if (-not $pacote) { $arqs | ForEach-Object { 'Privado\' + [IO.Path]::GetFileName($_) } })
    $pasta = Join-Path $raiz 'Modulo\ManutencaoWindows\Privado'
    $disco = @(if ([IO.Directory]::Exists($pasta)) { [IO.Directory]::GetFiles($pasta, '*.ps1') | ForEach-Object { 'Privado\' + [IO.Path]::GetFileName($_) } })
    $postArq = @((Get-EstruturaPosterior -Versao $Script:Rel736).ArquivosNovos.Keys)
    $novas = @('Privado\25-Rede.ps1', 'Privado\25b-Rede-Acoes-Tela.ps1', 'Privado\26-Impressao.ps1', 'Privado\26b-Impressao-Acoes.ps1')
    $i23 = [Array]::IndexOf([string[]]$fl, 'Privado\23-Selecao-SemBackup.ps1')
    Test-TudoT ([ordered]@{ fileList = (($fl -join '|') -ceq ($esp -join '|'))
        fonte = $pacote -or (($fl.Count -eq (2 + 43 + $postArq.Count)) -and ($i23 -ge 0) -and ((@($fl | Select-Object -Skip ($i23 + 1) -First 4) -join '|') -ceq ($novas -join '|')) -and
                             (@($disco | Where-Object { $fl -notcontains $_ }).Count -eq 0) -and ($disco.Count -eq ($fl.Count - 2)))
        pacote = (-not $pacote) -or ((($fl -join '|') -ceq 'ManutencaoWindows.psd1|ManutencaoWindows.psm1') -and ($disco.Count -eq 0)) }) ('FileList: {0} itens (esperado {1}); no disco: {2}; fora do FileList: {3}' -f $fl.Count, $esp.Count, $disco.Count, (@($disco | Where-Object { $fl -notcontains $_ }) -join ',')) }
}

# =============================================================================
#  L — LINHAGEM, VERSÃO E DOCUMENTAÇÃO
# =============================================================================
if (Test-Grupo 'L') {
Write-Host ''; Write-Host '=== L — LINHAGEM, VERSÃO E DOCUMENTAÇÃO 7.3.6 ===' -ForegroundColor Cyan
Test-Caso -Id 'L1' -Tipo Contrato 'Linhagem: 7.3.6-rede-impressao (pai 7.3.5-cabecalho-proposta) no manifesto; o atual é ele ou um descendente estrito; com a 7.3.6 atual, a origem é o ZIP da 7.3.5 com o hash EXATO; descende da 7.3.5, 7.3.4, 7.3.0-refatoracao e 7.12.0' {
    $m = Get-ManifestoLinhagem $raiz
    if (-not $m) { return $false }
    $no = @($m.Releases | Where-Object { $_.Id -ceq $Script:Rel736 }); $eh = ($m.Atual.Id -ceq $Script:Rel736)
    Test-TudoT ([ordered]@{
        no736 = ($no.Count -eq 1) -and ($no[0].Versao -ceq '7.3.6') -and ($no[0].Pai -ceq '7.3.5-cabecalho-proposta')
        atual = $eh -or (Test-AncestralidadeRelease $m $m.Atual.Id $Script:Rel736 -Estrita)
        origem = ("$($m.OrigemAtual.Id)" -ceq "$($m.Atual.Pai)") -and ("$($m.OrigemAtual.ZipSha256)" -cmatch '^[0-9A-F]{64}$') -and $(if ($eh) {
                     ("$($m.OrigemAtual.Arquivo)" -ceq 'Manutencao-Windows-v7.3.5.zip') -and ("$($m.OrigemAtual.Versao)" -ceq '7.3.5') -and
                     ("$($m.OrigemAtual.ZipSha256)" -ceq '7881421AAA775DBF101194566BF8BD3FF6B81F61BFD8A80998221BE915488909') } else { $true })
        descende = (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.5-cabecalho-proposta' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.4-sem-travas' -Estrita) -and
                   (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.0-refatoracao-7.12.0' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.12.0' -Estrita) }) ('origem: {0} {1}' -f $m.OrigemAtual.Id, $m.OrigemAtual.Arquivo) }
Test-Caso -Id 'L2' -Tipo Contrato 'Versão do release atual (7.3.6 ou descendente) coerente em TODAS as fontes: $Script:Versao, manifesto (ModuleVersion, ReleaseIdentity, ReleaseNotes -> CHANGELOG existente), .bat (2x), config.json, README, .NOTES, config.schema.json ($id) e Tools\pontos-de-mutacao.json (Versao e ReleaseIdentity)' {
    $v = "$Script:Versao"; $ve = [regex]::Escape($v); $m = Get-ManifestoLinhagem $raiz
    $man = Import-PowerShellDataFile -LiteralPath (Join-Path $raiz 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1')
    $bat = [IO.File]::ReadAllText((Join-Path $raiz 'Manutencao-Windows.bat')); $cfg = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.json'))
    $ps1 = [IO.File]::ReadAllText($ScriptPath); $rd = @([IO.File]::ReadAllLines((Join-Path $raiz 'README.md')))[0]
    $esq = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.schema.json')) | ConvertFrom-Json
    $mut = [IO.File]::ReadAllText((Join-Path $raiz 'Tools\pontos-de-mutacao.json')) | ConvertFrom-Json
    Test-TudoT ([ordered]@{ versao = [bool]$m -and ($v -ceq "$($m.Atual.Versao)") -and (($m.Atual.Id -ceq $Script:Rel736) -or (Test-AncestralidadeRelease $m $m.Atual.Id $Script:Rel736 -Estrita))
        modulo = ("$($man.ModuleVersion)" -ceq $v) -and [bool]$m -and ("$($man.PrivateData.PSData.ReleaseIdentity)" -ceq "$($m.Atual.Id)")
        notas = ("$($man.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $raiz ('CHANGELOG-v{0}.md' -f $v)))
        bat = ($bat -match "LAUNCHER\s+v$ve(\s|$)") -and ($bat -match "Unificada v$ve - launcher"); config = ($cfg -match "Unificada v$ve "); readme = ($rd -match "v$ve(\s|$)")
        notes = ($ps1 -match "Versão \.+:\s*$ve(\s|$)")
        esquema = ("$($esq.'$id')" -ceq ('manutencao-windows/{0}/config.schema.json' -f $v))
        mutacao = ("$($mut.Versao)" -ceq $v) -and [bool]$m -and ("$($mut.ReleaseIdentity)" -ceq "$($m.Atual.Id)") }) }
Test-Caso -Id 'L3' -Tipo Contrato 'Documentação da 7.3.6 na entrega: README com a seção "Versão 7.3.6" ([15] Rede e [16] Impressão); CHANGELOG-v7.3.6.md com Validação e NÃO TESTADO; Tests\TESTES-MANUAIS.md com o roteiro AL (impressão SOMENTE numa VM)' {
    $rd = [IO.File]::ReadAllText((Join-Path $raiz 'README.md'))
    $chArq = Join-Path $raiz 'CHANGELOG-v7.3.6.md'; $ch = if ([IO.File]::Exists($chArq)) { [IO.File]::ReadAllText($chArq) } else { '' }
    $tm = [IO.File]::ReadAllText((Join-Path $raiz 'Tests\TESTES-MANUAIS.md'))
    $al = [regex]::Match($tm, '(?ms)^## AL\. .*?(?=^## |\z)').Value
    Test-TudoT ([ordered]@{ readme = ($rd -match '(?m)^## Versão 7\.3\.6 ') -and ($rd -match '\[15\] Rede') -and ($rd -match '\[16\] Impressão')
        changelog = ($ch -match '(?m)^## Validação') -and ($ch -match '(?m)^## NÃO TESTADO')
        manuais = [bool]$al -and ($al -match 'SOMENTE numa VM') -and ($al -match 'Spooler') -and ($al -match 'cache de DNS') }) }
}

# =============================================================================
#  M — MENU E TELA
# =============================================================================
if (Test-Grupo 'M') {
Write-Host ''; Write-Host '=== M — MENU TÉCNICO E TELA: OPÇÕES 15 (REDE) E 16 (IMPRESSÃO) ===' -ForegroundColor Cyan
Test-Caso -Id 'M1' -Tipo Reproducao 'Modelo do menu: seis grupos na ordem (Limpeza e manutenção, Diagnóstico, Sistema e segurança, Perfis de usuário, Rede e impressão, Configuração); "Rede e impressão" na coluna 2 com [15] Rede e [16] Impressão, sem [ADM], sem bloqueio de configuração e com descrição; opções 0–16 uma vez cada; as [ADM] continuam 5, 8, 11, 12, 13 e 14; sem elevação, abrir 15 e 16 não exige administrador' {
    Reset-CenarioT
    $m = Get-ModeloMenuAtual
    $tit = @($m.Grupos | ForEach-Object { "$($_.Titulo)" })
    $g = @($m.Grupos | Where-Object { "$($_.Titulo)" -ceq 'Rede e impressão' }); $it = if ($g.Count -eq 1) { @($g[0].Itens) } else { @() }
    $todos = @(@($m.Grupos) | ForEach-Object { @($_.Itens) })
    $nums = @($todos | ForEach-Object { [int]"$($_.Numero)" })
    $adm = @($todos | Where-Object { $_.RequerAdm } | ForEach-Object { [int]"$($_.Numero)" } | Sort-Object)
    $Script:Ambiente.Administrador = $false; $semAdm = Get-ModeloMenuAtual
    Test-TudoT ([ordered]@{ seis = (($tit -join '|') -ceq $(if ($Script:Desde800) { 'Limpeza e manutenção|Diagnóstico|Sistema e segurança|Perfis de usuário|Rede e impressão|Atendimento|Configuração' } else { 'Limpeza e manutenção|Diagnóstico|Sistema e segurança|Perfis de usuário|Rede e impressão|Configuração' }))   # 8.0.0+: sete, com "Atendimento" antes de "Configuração"
        coluna = ($g.Count -eq 1) -and ([int]$g[0].Coluna -eq 2)
        itens = ($it.Count -eq 2) -and ("$($it[0].Numero)" -ceq '15') -and ("$($it[0].Texto)" -ceq 'Rede') -and ("$($it[1].Numero)" -ceq '16') -and ("$($it[1].Texto)" -ceq 'Impressão') -and
                -not $it[0].RequerAdm -and -not $it[1].RequerAdm -and -not $it[0].BloqueioConfig -and -not $it[1].BloqueioConfig -and [bool]"$($it[0].Descricao)" -and [bool]"$($it[1].Descricao)"
        numeros = ($nums.Count -eq @($Script:OpcoesT -split ',').Count) -and ((@($nums | Sort-Object) -join ',') -ceq $Script:OpcoesT)
        admIguais = ((@($adm) -join ',') -ceq '5,8,11,12,13,14')
        semElevacao = [bool]$semAdm.SemAdm -and -not (Test-OpcaoExigeAdmin -Opcao '15' -Modelo $semAdm) -and -not (Test-OpcaoExigeAdmin -Opcao '16' -Modelo $semAdm) -and (Test-OpcaoExigeAdmin -Opcao '8' -Modelo $semAdm) }) ('grupos: {0} | [ADM]: {1}' -f ($tit -join '|'), ($adm -join ',')) }
Test-Caso -Id 'M2' -Tipo Reproducao 'Menu Técnico REAL: "15" e "16" abrem Show-MenuRede e Show-MenuImpressao uma vez cada, DENTRO de Invoke-ComProtecao ("Rede (inventário)" e "Impressão (diagnóstico)"), sem Wait-Enter (cada item do submenu espera o seu) e sem registrar solicitação; sem elevação, NENHUM UAC para 15 e 16 (a [ADM] 8 continua pedindo e é cancelada); "0" sai; nenhuma leitura a mais' {
    $esp = @('Protecao:Rede (inventário)', 'Submenu:Rede', 'Protecao:Impressão (diagnóstico)', 'Submenu:Impressao')
    $c = Invoke-MenuTecnicoT -Leituras @('15', '16', '0')
    $s = Invoke-MenuTecnicoT -Leituras @('8', '15', '16', '0') -SemAdm
    Test-TudoT ([ordered]@{ comAdm = (-not $c.Erro) -and ($c.Leituras -eq 3) -and ((@($c.Chamadas) -join '|') -ceq ($esp -join '|'))
        semAdm = (-not $s.Erro) -and ($s.Leituras -eq 4) -and ((@($s.Chamadas) -join '|') -ceq ((@('UAC:8') + $esp) -join '|')) -and (@($s.Mensagens | Where-Object { $_ -cmatch '^Opção 8 cancelada: exige administrador' }).Count -eq 1) }) ('com adm: {0} | sem adm: {1}' -f (@($c.Chamadas) -join ','), (@($s.Chamadas) -join ',')) }
Test-Caso -Id 'M3' -Tipo Reproducao 'Opção inválida (sem elevação): "17" e "-1" mostram "Opção inválida: ''<op>''. Digite um número de 0 a 16." na tela seguinte; nada é executado nem pede UAC; "0" sai' {
    # 8.0.0+: 17 é opção (Análise de problemas); o primeiro número inválido passa a 20 e a mensagem, a do menu 0–19 com o guia
    $invT = if ($Script:Desde800) { '20' } else { '17' }
    $fmtT = if ($Script:Desde800) { "Opção inválida: '{0}'. Digite um número de 0 a 19 (ou ? para o guia das opções)." } else { "Opção inválida: '{0}'. Digite um número de 0 a 16." }
    $r = Invoke-MenuTecnicoT -Leituras @($invT, '-1', '0') -SemAdm
    $msgs = @($r.Mensagens | Where-Object { $_ })
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro) -and ($r.Leituras -eq 3); nadaExecutado = (@($r.Chamadas).Count -eq 0)
        mensagens = ($msgs.Count -eq 2) -and ($msgs[0] -ceq ($fmtT -f $invT)) -and ($msgs[1] -ceq ($fmtT -f '-1')) }) ('mensagens: {0} | chamadas: {1}' -f ($msgs -join ' / '), (@($r.Chamadas) -join ',')) }
Test-Caso -Id 'M4' -Tipo Reproducao 'Tela principal REAL (Show-TelaPrincipal) 120x40, com e sem elevação: as seis seções na ordem — "--- REDE E IMPRESSÃO ---" depois de "--- PERFIS DE USUÁRIO ---" e antes de "--- CONFIGURAÇÃO ---" —, "  [15] Rede" e "  [16] Impressão" logo abaixo do título (sem [ADM] e sem estado); opções 0–16 uma vez cada; nenhuma linha passa da janela e a tela cabe' {
    $ruim = @()
    foreach ($sa in $false, $true) {
        # 8.0.0+: em 120x40 a tela fica no nível 4, sem os títulos de seção; confere-se em 120x42, a menor altura do nível 3 (medido)
        $t = Get-TelaRealT 'TodosConformes' 120 $(if ($Script:Desde800) { 42 } else { 40 }) -SemAdm:$sa
        if (-not $t) { $ruim += 'sem tela'; continue }
        $ls = @($t.Linhas); $tx = @(Get-LinhasTextoT $ls)
        $sec = @(foreach ($s in $Script:SecoesT) { Get-IndiceLinhaTela -Linhas $ls -Texto $s })
        $cres = (@($sec | Where-Object { $_ -lt 0 }).Count -eq 0); for ($k = 1; $k -lt $sec.Count; $k++) { if ($sec[$k] -le $sec[$k - 1]) { $cres = $false } }
        $iR = Get-IndiceLinhaTela -Linhas $ls -Texto '--- REDE E IMPRESSÃO ---'
        $op = @(Get-OpcoesMenuTela -Linhas $ls); $num = @($op | ForEach-Object { [int]$_.Numero } | Sort-Object)
        $p = [ordered]@{ secoes = $cres
            linhas = ($iR -ge 0) -and ($tx[$iR + 1] -ceq '  [15] Rede') -and ($tx[$iR + 2] -ceq '  [16] Impressão')
            opcoes = ((@($num) -join ',') -ceq $Script:OpcoesT)
            cabe = (-not $t.Excede) -and (@($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt 119 }).Count -eq 0) }
        $f = @($p.Keys | Where-Object { -not $p[$_] }); if ($f.Count) { $ruim += ('{0}: {1} (nível {2})' -f $(if ($sa) { 'sem adm' } else { 'com adm' }), ($f -join ','), $t.Nivel) } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'M5' -Tipo Reproducao '120x30 (o tamanho mais comum), com e sem elevação — MUDANÇA DE CONTRATO medida: com as duas linhas novas a tela desce do nível 4 ao 6 e cabe sem páginas (28 linhas); o cabeçalho (título e versão, sistema, conta, domínio), "Segurança do sistema" com a última consulta e os CINCO itens ficam inteiros; saem a dica da opção 7 e os dois separadores; o menu tem as opções 0–16 sem títulos de seção; nenhuma linha passa da janela' {
    $ruim = @()
    foreach ($sa in $false, $true) {
        Reset-CenarioT
        # 8.0.0+ — MUDANÇA DE CONTRATO medida de novo: com 17, 18 e 19 120x30 vai ao nível 8 (29 linhas) — ficam TPM 2.0, Secure Boot
        # e Certificados UEFI; Disco C: e Data e hora seguem na opção 7 (a escada da decisão de 04/12 mantida); os cinco itens
        # INTEIROS voltam em 120x32, a menor altura do nível 6 (31 linhas, exata)
        $t32 = if ($Script:Desde800) { Get-TelaE 'TodosConformes' 120 32 -SemAdm:$sa } else { $null }
        $t = Get-TelaE 'TodosConformes' 120 30 -SemAdm:$sa; $ls = @($t.Linhas); $tx = @(Get-LinhasTextoT $ls)
        $itens = @(foreach ($r in $Script:ItensT) { @(Get-IndicesT $tx ('^ \[[A-Z ]+\]\s+' + [regex]::Escape($r) + '\s')).Count })
        $op = @(Get-OpcoesMenuTela -Linhas $ls | ForEach-Object { [int]$_.Numero } | Sort-Object -Unique)
        $p = [ordered]@{
            nivel = ($t.Nivel -eq $(if ($Script:Desde800) { 8 } else { 6 })) -and ($ls.Count -eq $(if ($Script:Desde800) { 29 } else { 28 })) -and (-not $t.Excede) -and (@($t.Paginas).Count -le 1)
            cabecalho = ($tx[0] -cmatch ('^ Manutenção Windows\s{2,}' + [regex]::Escape("v$Script:Versao · Interface técnica · Interativo") + '$')) -and ($tx[1] -cmatch '^ Windows 11 \| PC-EXEMPLO \| IP 192\.168\.0\.10 \| ') -and
                        ($tx[2] -cmatch '^ Conta \(sessão e execução\): ') -and ($tx[3] -cmatch '^ Domínio da máquina: ')
            bloco = ($tx[4] -cmatch '^ Segurança do sistema\s+Última consulta: ') -and ((@($itens) -join ',') -ceq $(if ($Script:Desde800) { '1,1,1,0,0' } else { '1,1,1,1,1' }))
            semDicaNemSeparadores = (@(Find-SegmentoTela -Linhas $ls -Padrao '^7: nova consulta').Count -eq 0) -and (@(Get-IndicesT $tx ('^ ' + [string][char]0x2500 + '+$')).Count -eq 0)
            menu = ((@($op) -join ',') -ceq $Script:OpcoesT) -and (@(foreach ($s in $Script:SecoesT) { Find-SegmentoTela -Linhas $ls -Texto $s }).Count -eq 0)
            larguras = (@($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt 119 }).Count -eq 0)
            seis32 = (-not $Script:Desde800) -or (("$($t32.Nivel)" -eq '6') -and (@($t32.Linhas).Count -eq 31) -and (-not $t32.Excede) -and
                     ((@(foreach ($r in $Script:ItensT) { @(Get-IndicesT @(Get-LinhasTextoT @($t32.Linhas)) ('^ \[[A-Z ]+\]\s+' + [regex]::Escape($r) + '\s')).Count }) -join ',') -ceq '1,1,1,1,1')) }
        $f = @($p.Keys | Where-Object { -not $p[$_] }); if ($f.Count) { $ruim += ('{0}: {1} (nível {2}, {3} linhas)' -f $(if ($sa) { 'sem adm' } else { 'com adm' }), ($f -join ','), $t.Nivel, $ls.Count) } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'M6' -Tipo Contrato 'Larguras 20–160 x alturas 14–50 (três fixturas, com e sem elevação): as opções 0–16 sempre (nas páginas quando não cabe), 15 e 16 UMA vez cada, com o rótulo inteiro ("Rede", "Impressão") e sem [ADM]; com os títulos de seção na tela, "--- REDE E IMPRESSÃO ---" entre "--- PERFIS DE USUÁRIO ---" e "--- CONFIGURAÇÃO ---", logo acima de [15]; nenhuma linha passa da janela' {
    $ruim = @()
    foreach ($n in 'TodosConformes', 'ModoSimulacao', 'IdentidadeLonga') { foreach ($w in 20, 24, 30, 40, 60, 80, 100, 120, 160) { foreach ($a in 14, 20, 25, 30, 40, 50) { foreach ($sa in $false, $true) {
        $t = Get-TelaE $n $w $a -SemAdm:$sa; $ls = @($t.Linhas)
        $pags = @(if (@($t.Paginas).Count -gt 1) { @($t.Paginas) } else { , @($ls) })
        $op = @(); $admN = 0
        foreach ($pg in $pags) { $pl = @($pg); foreach ($o in @(Get-OpcoesMenuTela -Linhas $pl)) { $op += $o; if ($o.Numero -in 15, 16) { $admN += @(Find-SegmentoTela -Linhas @(, $pl[$o.Linha]) -Texto '[ADM]').Count } } }
        $num = @($op | ForEach-Object { [int]$_.Numero } | Sort-Object -Unique)
        $o15 = @($op | Where-Object { $_.Numero -eq 15 }); $o16 = @($op | Where-Object { $_.Numero -eq 16 })
        $rot = ($o15.Count -eq 1) -and ($o16.Count -eq 1) -and ("$($o15[0].Rotulo)" -ceq 'Rede') -and ("$($o16[0].Rotulo)" -ceq 'Impressão')
        $ordem = $true
        if (@($t.Paginas).Count -le 1) {
            $iP = Get-IndiceLinhaTela -Linhas $ls -Texto '--- PERFIS DE USUÁRIO ---'
            if ($iP -ge 0) { $iR = Get-IndiceLinhaTela -Linhas $ls -Texto '--- REDE E IMPRESSÃO ---'; $iC = Get-IndiceLinhaTela -Linhas $ls -Texto '--- CONFIGURAÇÃO ---'
                $ordem = ($iR -gt $iP) -and ($iC -gt $iR) -and ($o15.Count -eq 1) -and ($o15[0].Linha -eq ($iR + 1)) } }
        $largas = @($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) }).Count + @(foreach ($pg in $pags) { @($pg) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) } }).Count
        if (((@($num) -join ',') -cne $Script:OpcoesT) -or -not $rot -or $admN -or -not $ordem -or $largas) {
            $ruim += ('{0} {1}x{2}{3}: opções {4} rótulos {5} adm {6} ordem {7} largas {8}' -f $n, $w, $a, $(if ($sa) { ' sem adm' } else { '' }), ((@($num) -join ',') -ceq $Script:OpcoesT), $rot, $admN, $ordem, $largas) } } } } }
    if ($ruim.Count) { Write-Host ('      ' + (($ruim | Select-Object -First 4) -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'M7' -Tipo Reproducao 'Menu em duas colunas (Add-LinhasMenu -DuasColunas, 120 colunas — o leiaute de Format-TelaPrincipal): "--- REDE E IMPRESSÃO ---" na coluna da DIREITA, abaixo de "--- PERFIS DE USUÁRIO ---", com [15] e [16] logo abaixo; "--- CONFIGURAÇÃO ---" continua na da esquerda; opções 0–16 uma vez cada' {
    Reset-CenarioT
    $d = New-Object System.Collections.ArrayList
    Add-LinhasMenu -Destino $d -Modelo (Get-ModeloMenuAtual) -Largura 120 -DuasColunas
    $ls = @($d)
    $r = @(Find-SegmentoTela -Linhas $ls -Texto '--- REDE E IMPRESSÃO ---'); $p = @(Find-SegmentoTela -Linhas $ls -Texto '--- PERFIS DE USUÁRIO ---'); $c = @(Find-SegmentoTela -Linhas $ls -Texto '--- CONFIGURAÇÃO ---')
    $op = @(Get-OpcoesMenuTela -Linhas $ls); $o15 = @($op | Where-Object { $_.Numero -eq 15 }); $o16 = @($op | Where-Object { $_.Numero -eq 16 })
    Test-TudoT ([ordered]@{ direita = ($r.Count -eq 1) -and ($r[0].Coluna -gt 55) -and ($p.Count -eq 1) -and ($p[0].Coluna -eq $r[0].Coluna) -and ($p[0].Linha -lt $r[0].Linha)
        opcoes = ($o15.Count -eq 1) -and ($o16.Count -eq 1) -and ($o15[0].Linha -eq ($r[0].Linha + 1)) -and ($o16[0].Linha -eq ($r[0].Linha + 2)) -and ($o15[0].Coluna -gt 55) -and ($o16[0].Coluna -gt 55)
        esquerda = ($c.Count -eq 1) -and ($c[0].Coluna -lt 10)
        todas = ((@($op | ForEach-Object { [int]$_.Numero } | Sort-Object) -join ',') -ceq $Script:OpcoesT) }) ('rede: {0}' -f $(if ($r.Count) { 'linha {0} coluna {1}' -f $r[0].Linha, $r[0].Coluna } else { 'ausente' })) }
Test-Caso -Id 'M8' -Tipo Reproducao 'Paginação da tela principal: o rodapé de CADA página é "[Página i/N] P próxima · A anterior · 0 sai · as opções 1–16 valem em qualquer página" — o maior número citado é o maior do menu (o da 7.3.5 dizia 1–14; 15 e 16 também valem em qualquer página) — e as páginas juntas têm as opções 0–16; 80x24 (AcessoNegado: uma linha de contexto a mais), 60x25 e 40x25 (TodosConformes), com e sem elevação' {
    $maior = @($Script:OpcoesT -split ',' | ForEach-Object { [int]$_ } | Sort-Object)[-1]
    $ruim = @()
    foreach ($cs in @(@('AcessoNegado', 80, 24), @('TodosConformes', 60, 25), @('TodosConformes', 40, 25))) { foreach ($sa in $false, $true) {
        Reset-CenarioT
        $t = Get-TelaE $cs[0] $cs[1] $cs[2] -SemAdm:$sa
        $pags = @($t.Paginas); $n = $pags.Count; $nums = @(); $rods = @()
        for ($i = 0; $i -lt $n; $i++) {
            $pl = @($pags[$i]); $tx = @(Get-LinhasTextoT $pl)
            $ini = @(Get-IndicesT $tx '^\s*\[Página \d+/\d+\]')
            # o rodapé fecha a página (sem mensagem); quebrado em janelas estreitas, é remontado linha a linha
            $rods += , $(if ($ini.Count -eq 1) { (@($tx | Select-Object -Skip $ini[0]) | ForEach-Object { $_.Trim() }) -join ' ' } else { '<{0} rodapés>' -f $ini.Count })
            $nums += @(Get-OpcoesMenuTela -Linhas $pl | ForEach-Object { [int]$_.Numero }) }
        $esp = @(for ($i = 0; $i -lt $n; $i++) { '[Página {0}/{1}] P próxima · A anterior · 0 sai · as opções 1–{2} valem em qualquer página' -f ($i + 1), $n, $maior })
        $p = [ordered]@{ paginas = ($n -ge 2); rodapes = ($n -ge 2) -and (($rods -join '|') -ceq ($esp -join '|'))
            opcoes = ((@($nums | Sort-Object -Unique) -join ',') -ceq $Script:OpcoesT) }
        $f = @($p.Keys | Where-Object { -not $p[$_] })
        if ($f.Count) { $ruim += ('{0} {1}x{2}{3}: {4} ({5} páginas; 1º rodapé: {6})' -f $cs[0], $cs[1], $cs[2], $(if ($sa) { ' sem adm' } else { '' }), ($f -join ','), $n, $(if ($rods.Count) { $rods[0] } else { '-' })) } } }
    if ($ruim.Count) { Write-Host ('      ' + (($ruim | Select-Object -First 3) -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
}

# =============================================================================
#  C — CONFIGURAÇÃO
# =============================================================================
if (Test-Grupo 'C') {
Write-Host ''; Write-Host '=== C — CONFIGURAÇÃO: 71 CHAVES (67 DA 7.3.5 IGUAIS + 4 NOVAS) ===' -ForegroundColor Cyan
Test-Caso -Id 'C1' -Tipo Reproducao 'Esquema: 71 chaves = as 67 da 7.3.5 com a definição IGUAL (impressão canônica de cada uma) + TestarConectividadeExterna, AlvosConectividade, TimeoutConectividadeSegundos e MinutosTrabalhoTravado com a definição exata; nenhuma outra (fora o que um release posterior declarar); Get-DefaultConfig com as mesmas chaves' {
    $s = $Script:Schema; $acr = Get-AcrescimosContrato -ScriptPath $ScriptPath
    $velhas = @($Script:ImpressoesChaves735T.Keys); $novas = @($Script:ImpressoesChaves736T.Keys)
    $mudou = @($velhas | Where-Object { -not $s.Contains($_) -or (Get-HashCurtoT (Get-TextoCanonicoT $s[$_])) -cne $Script:ImpressoesChaves735T[$_] })
    $novasRuins = @($novas | Where-Object { -not $s.Contains($_) -or (Get-HashCurtoT (Get-TextoCanonicoT $s[$_])) -cne $Script:ImpressoesChaves736T[$_] })
    $extras = @($s.Keys | Where-Object { $velhas -notcontains $_ -and $novas -notcontains $_ -and @($acr.Chaves) -notcontains $_ })
    $def = Get-DefaultConfig
    Test-TudoT ([ordered]@{ base67 = ($velhas.Count -eq 67) -and ($mudou.Count -eq 0); quatroNovas = ($novas.Count -eq 4) -and ($novasRuins.Count -eq 0)
        contrato = (@($novas | Where-Object { @($acr.Chaves) -notcontains $_ }).Count -eq 0) -and ($s.Count -eq (67 + @($acr.Chaves).Count)) -and ($extras.Count -eq 0)
        padroes = (@($def.Keys).Count -eq $s.Count) -and (@($s.Keys | Where-Object { -not $def.Contains($_) }).Count -eq 0) }) ('{0} chaves | mudaram: {1} | novas divergentes: {2} | fora do contrato: {3}' -f $s.Count, ($mudou -join ','), ($novasRuins -join ','), ($extras -join ',')) }
Test-Caso -Id 'C2' -Tipo Reproducao 'Config\config.json da entrega: "_esquema" com a versão, as quatro chaves novas com os valores PADRÃO do esquema e as notas "_rede" e "_impressao"; carregado por Import-AppConfig SEM erro e SEM aviso, com as quatro chaves nos padrões' {
    $arq = Join-Path $raiz 'Config\config.json'
    $j = [IO.File]::ReadAllText($arq) | ConvertFrom-Json; $def = Get-DefaultConfig
    $r = Import-AppConfig -Caminho $arq
    $iguais = { param($A, $B) ((@($A) | ForEach-Object { "$_" }) -join '|') -ceq ((@($B) | ForEach-Object { "$_" }) -join '|') }
    $novas = @($Script:ImpressoesChaves736T.Keys)
    $naCarga = if ($r -and $r.Config) { @($novas | Where-Object { -not (& $iguais $r.Config.$_ $def[$_]) }) } else { @('sem carga') }
    Test-TudoT ([ordered]@{ esquema = ("$($j._esquema)" -match ('Unificada v{0} ' -f [regex]::Escape("$Script:Versao")))
        notas = [bool]"$($j._rede)" -and [bool]"$($j._impressao)"
        padroes = (@($novas | Where-Object { -not $j.PSObject.Properties[$_] -or -not (& $iguais $j.$_ $def[$_]) }).Count -eq 0)
        carga = [bool]$r -and (@($r.Erros).Count -eq 0) -and (@($r.Avisos).Count -eq 0) -and ($naCarga.Count -eq 0) }) ('erros: {0} | avisos: {1} | fora do padrão na carga: {2}' -f @($r.Erros).Count, @($r.Avisos).Count, ($naCarga -join ',')) }
}

Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
