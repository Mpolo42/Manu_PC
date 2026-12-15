#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.3.7 — pedido do usuário: "Sim, começar a 7.3.7" (o que ficou da 7.3.6). Decisões dele: os diagnósticos SÓ
    DE LEITURA na opção 7 e no relatório ("Opção 7 + relatório"; o menu continua 0–16) e os extras "Windows Update só
    leitura, Opção 10 com as 4 chaves, Espaço do sistema, Launcher confere Modulo". Esta suíte cobre a INTEGRAÇÃO
    (paridade com a 7.3.6, linhagem e versão, as pendências A1–A3 da 7.3.6, menu e opção 7, os itens 20–23 da opção 10,
    configuração e o snapshot 6); o comportamento dos diagnósticos está na Equipamento737 e o do launcher no
    Test-Launcher. Portátil: só fixturas, dublês e AST — nada do Windows real é lido nem alterado.

.DESCRIPTION
    Grupos:
      V  paridade com a 7.3.6 (impressao-funcoes-v7.3.6.json): 494 funções com as assinaturas IGUAIS; corpos alterados
         (8), funções novas (33) e constantes (5 alteradas e 1 nova) EXATAMENTE as declaradas para
         7.3.7-diagnosticos-leitura; três partes novas (27, 27b, 27c) logo depois da 26b, com 5, 22 e 6 funções; as 26
         puras na lista de pureza; nenhuma parte tocada passa de 600 linhas; FileList com as 46 partes;
      L  linhagem (7.3.7 deriva da 7.3.6-rede-impressao; ZIP de origem com o hash exato), versão coerente em todas as
         fontes e a documentação da entrega (seção do README, CHANGELOG com Validação e NÃO TESTADO, roteiro AM);
      A  pendências da 7.3.6: A1 inventário de mutações (Remove-PrintJob e Clear-DnsClientCache conhecidos e listados,
         com as ocorrências do código), A2 os textos internos do Spooler e do cache de DNS, A3 a limpeza das pastas
         temporárias das suítes Refino730 e Regressao;
      M  menu: o contrato 0–16 sem mudança; a opção 7 REAL (com e sem elevação, sem UAC) chama o diagnóstico do
         equipamento no SEU Invoke-ComProtecao, entre o diagnóstico e os detalhes; as leituras só por esse caminho
         (nenhuma na Auditoria, no Corporativo nem na linha de comando);
      O  opção 10, itens 20–23: modelo e tela (larguras 40–120) e a tela REAL com respostas roteirizadas — alternar,
         listas válidas e inválidas (mensagem exata), faixas 1–30 e 1–1440, ENTER e fim da entrada cancelam, 23
         indisponível com a configuração degradada, nada gravado em disco;
      C  configuração: 71 chaves = as 67 da 7.3.5 e as 4 da 7.3.6 com a definição IGUAL; nenhuma chave nova;
         Config\config.json carregado sem erro nem aviso;
      S  snapshot: esquema 6 SÓ com o acréscimo Equipamento (os campos da 7.3.6 na mesma ordem).
    Tipos: Reproducao (falha na 7.3.6 — controle negativo), Positivo, Regressao, Contrato.

.EXAMPLE
    .\Invoke-TestesRevisao737.ps1
    .\Invoke-TestesRevisao737.ps1 -ScriptPath ..\..\Manutencao-Windows-v7.3.6\Manutencao-Windows.ps1   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('V', 'L', 'A', 'M', 'O', 'C', 'S'),
    [switch]$Detalhado
)

$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Revisao737'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('V', 'L', 'A', 'M', 'O', 'C', 'S') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw737integracao'
# revisão 7.3.7: um erro que interrompe a suíte também apaga a sandbox (como no Regressao.Tests.ps1)
trap { Remove-SandboxTmp; break }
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
$Script:Rel737 = '7.3.7-diagnosticos-leitura'
# 0–16 obrigatórias; um release posterior que acrescente opções as declara em Get-AcrescimosContrato (Harness)
$Script:OpcoesT = (@(@(0..16) + @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath | Where-Object { $_ -gt 16 })) | Sort-Object -Unique) -join ','

function Reset-CenarioT {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear()
    Set-EstadoFixtura -Fixtura $Script:FxT['TodosConformes']
    $Script:NaoPausar = $true; $Script:Silencioso = $true; $Script:PaginaTela = 0
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false; $Script:Estado.DestrutivoBloqueado = $false
    Set-Mock 'Clear-Host' { Add-Chamada 'Limpou' }
    Set-Mock 'Start-Sleep' { param($Seconds, $Milliseconds) }
    # gravação em disco: nenhuma tela desta suíte grava; se gravar, fica registrado (e o caso reprova)
    Set-Mock 'Set-Content' { Add-Chamada 'Gravou:Set-Content' }; Set-Mock 'Add-Content' { Add-Chamada 'Gravou:Add-Content' }; Set-Mock 'Out-File' { Add-Chamada 'Gravou:Out-File' }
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
# leitura do operador: fila de OBJETOS ($null = fim da entrada); fila vazia => $null; além do limite => exceção (laço)
function Set-LeiturasT { param([object[]]$R = @(), [int]$Limite = 8)
    $Script:FilaLeituraT = New-Object System.Collections.Queue; foreach ($x in @($R)) { $Script:FilaLeituraT.Enqueue($x) }
    $Script:LeiturasT = 0; $Script:LimiteLeiturasT = $Limite
    Set-Mock 'Read-Host' { param($Prompt) $Script:LeiturasT++; Add-Chamada 'Leitura'
        if ($Script:LeiturasT -gt $Script:LimiteLeiturasT) { throw 'LACO: a pergunta foi repetida depois do fim da entrada' }
        if ($Script:FilaLeituraT.Count) { return $Script:FilaLeituraT.Dequeue() }; return $null } }
# o MESMO critério do inventário (Tools\Test-Pacote.ps1): função mais interna de cada chamada
function Get-ChamadasPorFuncaoT {
    $mapa = @{}
    foreach ($c in @((Get-AstCodigo -Caminho $ScriptPath).FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true))) {
        $nm = $c.GetCommandName(); if (-not $nm) { continue }
        $p = $c.Parent; while ($p -and $p -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $p = $p.Parent }
        if (-not $mapa.ContainsKey($nm)) { $mapa[$nm] = New-Object System.Collections.ArrayList }
        [void]$mapa[$nm].Add($(if ($p) { $p.Name } else { '(fora de função)' }))
    }
    return $mapa }

# impressão canônica de um valor do esquema (independente do motor) e o resumo SHA-256 (12 hex) — como a Revisao736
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
function Get-HashArquivoT { param([string]$Caminho)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($Caminho)))).Replace('-', '') } finally { $sha.Dispose() } }
# as 67 chaves da 7.3.5 e as 4 da 7.3.6 com a impressão da definição de cada uma (as MESMAS da Revisao736)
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
$Script:ImpressoesChaves736T = [ordered]@{
    'TestarConectividadeExterna' = 'ACDE1D2561BD'; 'AlvosConectividade' = '6889B758594E'; 'TimeoutConectividadeSegundos' = '9B2611C7244B'
    'MinutosTrabalhoTravado' = 'AD3571E2086E'
}

# =============================================================================
#  V — PARIDADE COM A 7.3.6
# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.3.6 (494 FUNÇÕES, ASSINATURAS, CONSTANTES, ESTRUTURA) ===' -ForegroundColor Cyan
$Script:ImpressaoBase737 = [IO.File]::ReadAllText((Join-Path $raizTestes 'impressao-funcoes-v7.3.6.json')) | ConvertFrom-Json
function Get-HashTexto737T { param([string]$Texto)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n", "`n"))))).Replace('-', '') } finally { $sha.Dispose() } }
function Get-ImpressaoAtual737T {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $fn = [ordered]@{}; $assin = [ordered]@{}; $atrTextos = [ordered]@{}; $atr = [ordered]@{}
    foreach ($f in @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))) {
        $fn[$f.Name] = Get-HashTexto737T $f.Extent.Text
        $p = if ($f.Body.ParamBlock) { @($f.Body.ParamBlock.Parameters) } else { @($f.Parameters) }
        $assin[$f.Name] = Get-HashTexto737T ((@($p | ForEach-Object { $_.Extent.Text -replace '\s+', ' ' })) -join ' | ')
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
    foreach ($k in $atrTextos.Keys) { $atr[$k] = Get-HashTexto737T $atrTextos[$k] }
    [pscustomobject]@{ Funcoes = $fn; Assinaturas = $assin; Atribuicoes = $atr }
}
$Script:ImpressaoAtual737 = Get-ImpressaoAtual737T
$Script:Decl737 = $Script:AlteracoesDeclaradasPorVersao[$Script:Rel737]

Test-Caso -Id 'V1' -Tipo Contrato 'Todas as 494 funções da 7.3.6 continuam presentes, com as assinaturas IGUAIS (nenhuma declarada com "ASSINATURA:" na 7.3.7)' {
    $base = $Script:ImpressaoBase737; $atual = $Script:ImpressaoAtual737
    if (-not $Script:Decl737) { return $false }
    $faltam = @($base.Funcoes.PSObject.Properties.Name | Where-Object { -not $atual.Funcoes.Contains($_) })
    $assin = @($base.Assinaturas.PSObject.Properties | Where-Object { $atual.Assinaturas.Contains($_.Name) -and $atual.Assinaturas[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $postAlt = Get-AlteracoesPosteriores -Versao $Script:Rel737
    $fora = @($assin | Where-Object { -not ($postAlt.Contains($_) -and "$($postAlt[$_])" -cmatch ': ASSINATURA:') })
    $declAssin = @($Script:Decl737.Keys | Where-Object { "$($Script:Decl737[$_])" -cmatch '^ASSINATURA:' })
    Test-TudoT ([ordered]@{ base494 = ($base.Total -eq 494) -and (@($base.Funcoes.PSObject.Properties).Count -eq 494); nenhumaFalta = ($faltam.Count -eq 0)
        assinaturas = ($fora.Count -eq 0) -and ($declAssin.Count -eq 0) }) ('faltam: {0} | assinaturas: {1}' -f ($faltam -join ','), ($assin -join ',')) }
Test-Caso -Id 'V2' -Tipo Contrato 'Corpos alterados contra a 7.3.6 = EXATAMENTE os 8 declarados para 7.3.7-diagnosticos-leitura (Invoke-ReinicioSpooler, Show-MenuTecnico, Show-DetalhesDiagnostico, Get-ModeloConfiguracoesAtual, Show-Configuracoes, New-SnapshotExecucao, ConvertTo-ObjetoRelatorioJson e ConvertTo-RelatorioHtml), cada um com motivo; funções novas = exatamente as 33 declaradas; 527 funções' {
    $base = $Script:ImpressaoBase737; $atual = $Script:ImpressaoAtual737
    $decl = $Script:Decl737; $novasDecl = $Script:FuncoesNovasPorVersao[$Script:Rel737]
    if (-not $decl -or $null -eq $novasDecl) { return $false }
    $mudaram = @($base.Funcoes.PSObject.Properties | Where-Object { $atual.Funcoes.Contains($_.Name) -and $atual.Funcoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $novas = @($atual.Funcoes.Keys | Where-Object { -not $base.Funcoes.PSObject.Properties[$_] })
    $postAlt = Get-AlteracoesPosteriores -Versao $Script:Rel737; $postNovas = Get-FuncoesNovasPosteriores -Versao $Script:Rel737
    $ruins = @($mudaram | Where-Object { -not $decl.Contains($_) -and -not $postAlt.Contains($_) }) + @($decl.Keys | Where-Object { $mudaram -notcontains $_ -or -not "$($decl[$_])".Trim() }) +
             @($novas | Where-Object { -not $novasDecl.Contains($_) -and -not $postNovas.Contains($_) }) + @($novasDecl.Keys | Where-Object { $novas -notcontains $_ -or -not "$($novasDecl[$_])".Trim() })
    $oito = (@($decl.Keys | Sort-Object) -join ',') -ceq ((@('Invoke-ReinicioSpooler', 'Show-MenuTecnico', 'Show-DetalhesDiagnostico', 'Get-ModeloConfiguracoesAtual', 'Show-Configuracoes',
                                                          'New-SnapshotExecucao', 'ConvertTo-ObjetoRelatorioJson', 'ConvertTo-RelatorioHtml') | Sort-Object) -join ',')
    Test-TudoT ([ordered]@{ declaradas = ($ruins.Count -eq 0); oito = ($decl.Count -eq 8) -and $oito; trintaETresNovas = ($novasDecl.Count -eq 33)
        total = ($atual.Funcoes.Count -eq (527 + @($postNovas.Keys | Where-Object { $novas -contains $_ }).Count)) }) ('divergentes: {0} | total {1}' -f ($ruins -join ','), $atual.Funcoes.Count) }
Test-Caso -Id 'V3' -Tipo Contrato 'Constantes de primeiro nível: nenhuma removida; alteradas ou novas = exatamente as 6 declaradas ($Script:Versao, $Script:Estado, $Script:EsquemaSnapshot, $Script:FuncoesPurasTela e $Script:CamposIdentidadeTelemetria alteradas; $Script:FontesEquipamento nova) — as tarefas da linha de comando, os códigos de saída e o menu ficam iguais' {
    $base = $Script:ImpressaoBase737; $atual = $Script:ImpressaoAtual737
    $decl = $Script:AtribuicoesPorVersao[$Script:Rel737]; if (-not $decl) { return $false }
    $faltam = @($base.Atribuicoes.PSObject.Properties.Name | Where-Object { -not $atual.Atribuicoes.Contains($_) })
    $alteradas = @($base.Atribuicoes.PSObject.Properties | Where-Object { $atual.Atribuicoes.Contains($_.Name) -and $atual.Atribuicoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $novas = @($atual.Atribuicoes.Keys | Where-Object { -not $base.Atribuicoes.PSObject.Properties[$_] })
    $tocadas = @($alteradas) + @($novas)
    $postAtr = Get-AtribuicoesPosteriores -Versao $Script:Rel737
    $ruins = @($tocadas | Where-Object { -not $decl.Contains($_) -and -not $postAtr.Contains($_) }) + @($decl.Keys | Where-Object { $tocadas -notcontains $_ -or -not "$($decl[$_])".Trim() })
    Test-TudoT ([ordered]@{ nenhumaFalta = ($faltam.Count -eq 0); exatas = ($ruins.Count -eq 0); seis = ($decl.Count -eq 6)
        fontesNova = ($novas -contains '$Script:FontesEquipamento') -and ($alteradas -notcontains '$Script:FontesEquipamento') }) ('faltam: {0} | divergentes: {1} | novas: {2}' -f ($faltam -join ','), ($ruins -join ','), ($novas -join ',')) }
Test-Caso -Id 'V4' -Tipo Reproducao 'Estrutura: 46 partes; 27-Equipamento-Leituras, 27b-Equipamento-Decisoes e 27c-Equipamento-Tela-Relatorio logo depois da 26b, nessa ordem (declaradas, com motivo; nenhuma função movida), com 5, 22 e 6 funções = as 33 novas; as 26 puras na lista de pureza (Get-BlocoLeituraEquipamento, ConvertTo-SecaoHtmlEquipamento e as de efeito fora dela); as partes tocadas (01, 14, 14d, 14e, 14f, 19, 20, 20b, 26b, 27, 27b, 27c) com no máximo 600 linhas' {
    # partes do módulo: fonte = Privado\*.ps1; pacote = as regiões do .psm1 empacotado (o texto de cada arquivo, conferido
    # pelo hash na montagem) — como a Revisao736; as mesmas asserções valem nos dois
    $partes = [ordered]@{}; $arqs = @(Get-ArquivosFuncoesModulo -Caminho $ScriptPath)
    if ($arqs.Count -eq 1 -and $arqs[0] -like '*.psm1') {
        . (Join-Path $raiz 'Tools\New-BundleModulo.ps1') -SomenteFuncoes
        foreach ($b in @(Get-RegioesBundle -Texto (Get-TextoNormalizado ([IO.File]::ReadAllText($arqs[0]))))) { $partes[$b.Nome] = "$($b.Texto)" }
    } else { foreach ($a in $arqs) { $partes[[IO.Path]::GetFileName($a)] = [IO.File]::ReadAllText($a) } }
    $est = $Script:EstruturaPorVersao[$Script:Rel737]; $novasDecl = $Script:FuncoesNovasPorVersao[$Script:Rel737]
    if (-not $est -or -not $novasDecl -or -not $partes.Contains('26b-Impressao-Acoes.ps1')) { return $false }
    $nomes = [string[]]@($partes.Keys); $novasPartes = @('27-Equipamento-Leituras.ps1', '27b-Equipamento-Decisoes.ps1', '27c-Equipamento-Tela-Relatorio.ps1')
    $i26b = [Array]::IndexOf($nomes, '26b-Impressao-Acoes.ps1')
    $depois = if ($i26b -ge 0) { @($nomes | Select-Object -Skip ($i26b + 1) -First 3) } else { @() }
    $fnPorParte = [ordered]@{}
    foreach ($k in $nomes) { $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseInput($partes[$k], [ref]$tk, [ref]$er)
        $fnPorParte[$k] = @($a.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false) | ForEach-Object { $_.Name }) }
    $nasNovas = @($novasPartes | ForEach-Object { @($fnPorParte[$_]) })
    $puras = @($novasDecl.Keys | Where-Object { "$($novasDecl[$_])" -cmatch '^pura:' })
    $naoPuras = @($novasDecl.Keys | Where-Object { "$($novasDecl[$_])" -cnotmatch '^pura:' })
    $tocadas = @('01-Identidade-Estado.ps1', '14-Tela-Primitivas.ps1', '14d-Tela-Console.ps1', '14e-Menus.ps1', '14f-Tela-Configuracoes.ps1', '19-Telemetria.ps1',
                 '20-Snapshot-Relatorio.ps1', '20b-Relatorio-Renderizadores.ps1', '26b-Impressao-Acoes.ps1') + $novasPartes
    $grandes = @($tocadas | Where-Object { -not $partes.Contains($_) -or @(("$($partes[$_])".TrimEnd("`r", "`n") -split "`r?`n")).Count -gt 600 })
    $postArq = @((Get-EstruturaPosterior -Versao $Script:Rel737).ArquivosNovos.Keys)
    $ad = $est.ArquivosNovos
    # 8.0.0+ (mudanças DECLARADAS depois da 7.3.7, por release): as funções que SAÍRAM das três partes para partes novas
    # (EstruturaPorVersao, Movidas: ConvertTo-WindowsUpdateEquipamento -> 27d) contam no destino declarado, onde têm de estar;
    # as NOVAS declaradas depois (FuncoesNovasPorVersao: os blocos por fonte e Invoke-FontesComPrazo na 27,
    # ConvertTo-VolumesFichaEquipamento na 27b, Select-CamposRelatorio na 27c) não contam entre as 33 da 7.3.7; por parte, a
    # contagem da 7.3.7 menos as que saíram mais as novas declaradas nela
    $espPorParte = '5,22,6'
    if (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte') {
        $estP = Get-EstruturaPosterior -Versao $Script:Rel737; $postNovas = Get-FuncoesNovasPosteriores -Versao $Script:Rel737
        $saidas = @($estP.Movidas.Keys | Where-Object { $novasPartes -contains "$($estP.Movidas[$_].De)" })
        $nasNovas = @(@($novasPartes | ForEach-Object { @($fnPorParte[$_]) } | Where-Object { -not $postNovas.Contains($_) }) +
                      @($saidas | Where-Object { @($fnPorParte["$($estP.Movidas[$_].Para)"]) -contains $_ }))
        $espPorParte = @(for ($i = 0; $i -lt $novasPartes.Count; $i++) { $p = $novasPartes[$i]
            @(5, 22, 6)[$i] - @($saidas | Where-Object { "$($estP.Movidas[$_].De)" -ceq $p }).Count + @($fnPorParte[$p] | Where-Object { $postNovas.Contains($_) }).Count }) -join ','
    }
    Test-TudoT ([ordered]@{ quarentaESeis = ($partes.Count -eq (46 + $postArq.Count)); ordem = ((@($depois) -join ',') -ceq ($novasPartes -join ','))
        declaradas = ($ad.Count -eq 3) -and ("$($ad['27-Equipamento-Leituras.ps1'].Depois)" -ceq '26b-Impressao-Acoes.ps1') -and ("$($ad['27b-Equipamento-Decisoes.ps1'].Depois)" -ceq '27-Equipamento-Leituras.ps1') -and
                     ("$($ad['27c-Equipamento-Tela-Relatorio.ps1'].Depois)" -ceq '27b-Equipamento-Decisoes.ps1') -and
                     (@($ad.Values | Where-Object { -not "$($_.Motivo)".Trim() }).Count -eq 0) -and ($est.Movidas.Count -eq 0)
        novas = ($nasNovas.Count -eq 33) -and (@($novasDecl.Keys | Where-Object { $nasNovas -notcontains $_ }).Count -eq 0)
        porParte = ((@($novasPartes | ForEach-Object { @($fnPorParte[$_]).Count }) -join ',') -ceq $espPorParte)
        pureza = ($puras.Count -eq 26) -and (@($puras | Where-Object { $Script:FuncoesPurasTela -notcontains $_ }).Count -eq 0) -and (@($naoPuras | Where-Object { $Script:FuncoesPurasTela -contains $_ }).Count -eq 0) -and
                 ($naoPuras -contains 'Get-BlocoLeituraEquipamento') -and ($naoPuras -contains 'ConvertTo-SecaoHtmlEquipamento')
        teto = ($grandes.Count -eq 0) }) ('{0} partes; depois da 26b: {1}; acima de 600: {2}' -f $partes.Count, (@($depois) -join ','), ($grandes -join ',')) }
Test-Caso -Id 'V5' -Tipo Reproducao 'Manifesto do módulo: na FONTE, FileList = ManutencaoWindows.psd1, ManutencaoWindows.psm1 e TODAS as partes de Privado, na ordem de carga do .psm1 (46, com 27, 27b e 27c depois da 26b) e iguais ao disco; no PACOTE (um .psm1 só), FileList = .psd1 + .psm1' {
    $man = Import-PowerShellDataFile -LiteralPath (Join-Path $raiz 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1')
    $fl = @(@($man.FileList) | ForEach-Object { "$_" })
    $arqs = @(Get-ArquivosFuncoesModulo -Caminho $ScriptPath)
    $pacote = ($arqs.Count -eq 1 -and $arqs[0] -like '*.psm1')
    $esp = @('ManutencaoWindows.psd1', 'ManutencaoWindows.psm1') + @(if (-not $pacote) { $arqs | ForEach-Object { 'Privado\' + [IO.Path]::GetFileName($_) } })
    $pasta = Join-Path $raiz 'Modulo\ManutencaoWindows\Privado'
    $disco = @(if ([IO.Directory]::Exists($pasta)) { [IO.Directory]::GetFiles($pasta, '*.ps1') | ForEach-Object { 'Privado\' + [IO.Path]::GetFileName($_) } })
    $postArq = @((Get-EstruturaPosterior -Versao $Script:Rel737).ArquivosNovos.Keys)
    $novas = @('Privado\27-Equipamento-Leituras.ps1', 'Privado\27b-Equipamento-Decisoes.ps1', 'Privado\27c-Equipamento-Tela-Relatorio.ps1')
    $i26b = [Array]::IndexOf([string[]]$fl, 'Privado\26b-Impressao-Acoes.ps1')
    Test-TudoT ([ordered]@{ fileList = (($fl -join '|') -ceq ($esp -join '|'))
        fonte = $pacote -or (($fl.Count -eq (2 + 46 + $postArq.Count)) -and ($i26b -ge 0) -and ((@($fl | Select-Object -Skip ($i26b + 1) -First 3) -join '|') -ceq ($novas -join '|')) -and
                             (@($disco | Where-Object { $fl -notcontains $_ }).Count -eq 0) -and ($disco.Count -eq ($fl.Count - 2)))
        pacote = (-not $pacote) -or ((($fl -join '|') -ceq 'ManutencaoWindows.psd1|ManutencaoWindows.psm1') -and ($disco.Count -eq 0)) }) ('FileList: {0} itens (esperado {1}); no disco: {2}; fora do FileList: {3}' -f $fl.Count, $esp.Count, $disco.Count, (@($disco | Where-Object { $fl -notcontains $_ }) -join ',')) }
}

# =============================================================================
#  L — LINHAGEM, VERSÃO E DOCUMENTAÇÃO
# =============================================================================
if (Test-Grupo 'L') {
Write-Host ''; Write-Host '=== L — LINHAGEM, VERSÃO E DOCUMENTAÇÃO 7.3.7 ===' -ForegroundColor Cyan
Test-Caso -Id 'L1' -Tipo Contrato 'Linhagem: 7.3.7-diagnosticos-leitura (pai 7.3.6-rede-impressao) no manifesto; o atual é ele ou um descendente estrito; com a 7.3.7 atual, a origem é o ZIP da 7.3.6 com o hash EXATO; descende da 7.3.6, 7.3.5, 7.3.4, 7.3.0-refatoracao e 7.12.0' {
    $m = Get-ManifestoLinhagem $raiz
    if (-not $m) { return $false }
    $no = @($m.Releases | Where-Object { $_.Id -ceq $Script:Rel737 }); $eh = ($m.Atual.Id -ceq $Script:Rel737)
    Test-TudoT ([ordered]@{
        no737 = ($no.Count -eq 1) -and ($no[0].Versao -ceq '7.3.7') -and ($no[0].Pai -ceq '7.3.6-rede-impressao')
        atual = $eh -or (Test-AncestralidadeRelease $m $m.Atual.Id $Script:Rel737 -Estrita)
        origem = ("$($m.OrigemAtual.Id)" -ceq "$($m.Atual.Pai)") -and ("$($m.OrigemAtual.ZipSha256)" -cmatch '^[0-9A-F]{64}$') -and $(if ($eh) {
                     ("$($m.OrigemAtual.Arquivo)" -ceq 'Manutencao-Windows-v7.3.6.zip') -and ("$($m.OrigemAtual.Versao)" -ceq '7.3.6') -and
                     ("$($m.OrigemAtual.ZipSha256)" -ceq 'C56B3C280A759AE9FB1EBC077DDCD6F558C5E6CD1784B7CB7AD8D46BF4AB6533') } else { $true })
        descende = (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.6-rede-impressao' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.5-cabecalho-proposta' -Estrita) -and
                   (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.4-sem-travas' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.0-refatoracao-7.12.0' -Estrita) -and
                   (Test-AncestralidadeRelease $m $m.Atual.Id '7.12.0' -Estrita) }) ('origem: {0} {1} {2}' -f $m.OrigemAtual.Id, $m.OrigemAtual.Arquivo, $m.OrigemAtual.ZipSha256) }
Test-Caso -Id 'L2' -Tipo Contrato 'Versão do release atual (7.3.7 ou descendente) coerente em TODAS as fontes: $Script:Versao, manifesto (ModuleVersion, ReleaseIdentity, ReleaseNotes -> CHANGELOG existente), .bat (2x), config.json, README, .NOTES, config.schema.json ($id) e Tools\pontos-de-mutacao.json (Versao e ReleaseIdentity)' {
    $v = "$Script:Versao"; $ve = [regex]::Escape($v); $m = Get-ManifestoLinhagem $raiz
    $man = Import-PowerShellDataFile -LiteralPath (Join-Path $raiz 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1')
    $bat = [IO.File]::ReadAllText((Join-Path $raiz 'Manutencao-Windows.bat')); $cfg = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.json'))
    $ps1 = [IO.File]::ReadAllText($ScriptPath); $rd = @([IO.File]::ReadAllLines((Join-Path $raiz 'README.md')))[0]
    $esq = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.schema.json')) | ConvertFrom-Json
    $mut = [IO.File]::ReadAllText((Join-Path $raiz 'Tools\pontos-de-mutacao.json')) | ConvertFrom-Json
    Test-TudoT ([ordered]@{ versao = [bool]$m -and ($v -ceq "$($m.Atual.Versao)") -and (($m.Atual.Id -ceq $Script:Rel737) -or (Test-AncestralidadeRelease $m $m.Atual.Id $Script:Rel737 -Estrita))
        modulo = ("$($man.ModuleVersion)" -ceq $v) -and [bool]$m -and ("$($man.PrivateData.PSData.ReleaseIdentity)" -ceq "$($m.Atual.Id)")
        notas = ("$($man.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $raiz ('CHANGELOG-v{0}.md' -f $v)))
        bat = ($bat -match "LAUNCHER\s+v$ve(\s|$)") -and ($bat -match "Unificada v$ve - launcher"); config = ($cfg -match "Unificada v$ve "); readme = ($rd -match "v$ve(\s|$)")
        notes = ($ps1 -match "Versão \.+:\s*$ve(\s|$)")
        esquema = ("$($esq.'$id')" -ceq ('manutencao-windows/{0}/config.schema.json' -f $v))
        mutacao = ("$($mut.Versao)" -ceq $v) -and [bool]$m -and ("$($mut.ReleaseIdentity)" -ceq "$($m.Atual.Id)") }) }
Test-Caso -Id 'L3' -Tipo Contrato 'Documentação da 7.3.7 na entrega: README com a seção "Versão 7.3.7" (opção 7 somente leitura; opção 10, itens 20–23); CHANGELOG-v7.3.7.md com Validação e NÃO TESTADO; Tests\TESTES-MANUAIS.md com o roteiro AM (somente leitura, opção 10 e o launcher com a pasta Modulo)' {
    $rd = [IO.File]::ReadAllText((Join-Path $raiz 'README.md'))
    $chArq = Join-Path $raiz 'CHANGELOG-v7.3.7.md'; $ch = if ([IO.File]::Exists($chArq)) { [IO.File]::ReadAllText($chArq) } else { '' }
    $tm = [IO.File]::ReadAllText((Join-Path $raiz 'Tests\TESTES-MANUAIS.md'))
    $sec = [regex]::Match($rd, '(?ms)^## Versão 7\.3\.7 .*?(?=^## |\z)').Value
    $am = [regex]::Match($tm, '(?ms)^## AM\. .*?(?=^## |\z)').Value
    Test-TudoT ([ordered]@{ readme = [bool]$sec -and ($sec -match 'opção 7') -and ($sec -match 'somente leitura') -and ($sec -match 'itens 20')
        changelog = ($ch -match '(?m)^## Validação') -and ($ch -match '(?m)^## NÃO TESTADO') -and ($ch -notmatch 'EM ANDAMENTO')
        manuais = [bool]$am -and ($am -match 'somente leitura') -and ($am -match 'opção 10') -and ($am -match 'Modulo') }) }
}

# =============================================================================
#  A — PENDÊNCIAS DA 7.3.6 (A1–A3)
# =============================================================================
if (Test-Grupo 'A') {
Write-Host ''; Write-Host '=== A — PENDÊNCIAS DA 7.3.6: INVENTÁRIO DE MUTAÇÕES, TEXTOS INTERNOS, PASTAS DAS SUÍTES ===' -ForegroundColor Cyan
Test-Caso -Id 'A1' -Tipo Reproducao 'Inventário de mutações: Tools\Test-Pacote.ps1 conhece Remove-PrintJob e Clear-DnsClientCache; Tools\pontos-de-mutacao.json lista Clear-CacheDns|Clear-DnsClientCache, Invoke-RemocaoTrabalhosTravados|Remove-PrintJob e Read-EntraDsregcmd|Invoke-NativeCommand, 1 ocorrência cada, com a guarda — as MESMAS ocorrências do código —; 65 pontos com a 7.3.7 atual' {
    $tk = $null; $er = $null
    $a = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $raiz 'Tools\Test-Pacote.ps1'), [ref]$tk, [ref]$er)
    $atr = $a.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -ceq '$MutantesConhecidos' }, $true)
    $mut = if ($atr) { @($atr.Right.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value }) } else { @() }
    $pts = @(([IO.File]::ReadAllText((Join-Path $raiz 'Tools\pontos-de-mutacao.json')) | ConvertFrom-Json).Pontos)
    $mapa = Get-ChamadasPorFuncaoT
    $esp = @(@('Clear-CacheDns', 'Clear-DnsClientCache'), @('Invoke-RemocaoTrabalhosTravados', 'Remove-PrintJob'), @('Read-EntraDsregcmd', 'Invoke-NativeCommand'))
    $ruins = @(foreach ($e in $esp) {
        $x = @($pts | Where-Object { "$($_.Funcao)" -ceq $e[0] -and "$($_.Comando)" -ceq $e[1] })
        $noCodigo = if ($mapa.ContainsKey($e[1])) { @($mapa[$e[1]] | Where-Object { $_ -ceq $e[0] }).Count } else { 0 }
        if ($x.Count -ne 1 -or [int]$x[0].Ocorrencias -ne 1 -or -not "$($x[0].Guarda)".Trim() -or $noCodigo -ne 1) { '{0}|{1} (lista {2}, código {3})' -f $e[0], $e[1], $x.Count, $noCodigo } })
    $m = Get-ManifestoLinhagem $raiz; $eh = [bool]$m -and ($m.Atual.Id -ceq $Script:Rel737)
    Test-TudoT ([ordered]@{ mutantes = ($mut -contains 'Remove-PrintJob') -and ($mut -contains 'Clear-DnsClientCache')
        pontos = ($ruins.Count -eq 0); total = (-not $eh) -or ($pts.Count -eq 65) }) ('divergentes: {0} | {1} pontos' -f ($ruins -join ', '), $pts.Count) }
Test-Caso -Id 'A2' -Tipo Reproducao 'Textos internos: a ajuda de Invoke-ReinicioSpooler diz QUAIS regras de modo valem (as da remoção, na mesma ordem, com Assert-OperationAllowed -Operacao ''Servico'' e a trava de instância) e que a faixa de MinutosTrabalhoTravado só a remoção confere; os motivos da 7.3.6 de Invoke-ReinicioSpooler (a trava de instância) e de Clear-CacheDns (Clear-DnsClientCache com a contagem do cache) dizem o que o código faz' {
    $f = (Get-AstCodigo -Caminho $ScriptPath).Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq 'Invoke-ReinicioSpooler' }, $true)
    $aj = if ($f) { $f.Extent.Text -replace '\s+', ' ' } else { '' }
    $n736 = $Script:FuncoesNovasPorVersao['7.3.6-rede-impressao']
    $mS = if ($n736) { "$($n736['Invoke-ReinicioSpooler'])" } else { '' }; $mD = if ($n736) { "$($n736['Clear-CacheDns'])" } else { '' }
    Test-TudoT ([ordered]@{ ajuda = $aj.Contains("Regras de modo da remoção, na mesma ordem (Auditoria, configuração degradada, Simulação, operador, administrador, Assert-OperationAllowed -Operacao 'Servico' e a trava de instância)") -and
                                    $aj.Contains('a faixa de MinutosTrabalhoTravado (1–1440) só a remoção confere')
        motivoSpooler = $mS.Contains('Assert-OperationAllowed Servico e a trava de instância inclusive') -and $mS.Contains('só a remoção confere')
        motivoDns = $mD.Contains('Clear-DnsClientCache com a contagem do cache antes e depois') }) }
Test-Caso -Id 'A3' -Tipo Reproducao 'Pastas temporárias das suítes: a Refino730 sem -Output usa uma pasta PRÓPRIA (mw-refino730-<GUID>) e a apaga (Remove-Item -Recurse dela mesma, dentro da função que confere o nome) no fim e quando aborta (trap), só com o nome conferido (com -Output, a pasta fica com quem pediu); o Regressao.Tests.ps1 e as duas suítes da 7.3.7 (Equipamento737 e esta) apagam a sandbox também quando um erro interrompe o arquivo (trap logo depois de Initialize-Sandbox) e no fim' {
    $r7 = [IO.File]::ReadAllText((Join-Path $raiz 'Tests\Invoke-TestesRefino730.ps1')); $rg = [IO.File]::ReadAllText((Join-Path $raiz 'Tests\Regressao.Tests.ps1'))
    $eq = [IO.File]::ReadAllText((Join-Path $raiz 'Tests\Invoke-TestesEquipamento737.ps1')); $rv = [IO.File]::ReadAllText((Join-Path $raiz 'Tests\Invoke-TestesRevisao737.ps1'))
    $trapDe = { param([string]$T, [string]$Rotulo) ($T -cmatch ("Initialize-Sandbox -Rotulo '" + $Rotulo + "'\r?\n(?:#[^\r\n]*\r?\n)*trap \{ Remove-SandboxTmp; break \}")) -and ($T -cmatch '(?m)^Remove-SandboxTmp(\s+#[^\r\n]*)?\r?$') }
    Test-TudoT ([ordered]@{
        propria = ($r7 -cmatch '(?m)^\$Script:SaidaPropria730=-not \$Output\r?$') -and $r7.Contains('if(-not $Output){$Output=Join-Path $env:TEMP (''mw-refino730-''+[guid]::NewGuid().ToString(''N''))}')
        nomeConferido = $r7.Contains('$Script:SaidaPropria730 -and ((Split-Path -Leaf $Output) -match ''^mw-refino730-[0-9a-f]{32}$'')')
        # revisão 7.3.7 (T3): a remoção EXISTE e é da própria pasta, dentro do if que confere o nome (antes só o nome e o trap eram conferidos)
        apaga = ($r7 -cmatch '(?s)function Remove-SaidaPropria730 \{\r?\n if\(\$Script:SaidaPropria730 -and [^\r\n]{0,200}\)\{\r?\n\s*Microsoft\.PowerShell\.Management\\Remove-Item -LiteralPath \$Output -Recurse -Force -ErrorAction SilentlyContinue\}\r?\n\}')
        trap730 = ($r7 -cmatch '(?m)^trap \{Remove-SaidaPropria730;break\}\r?$') -and ($r7 -cmatch '(?m)^Remove-SaidaPropria730\r?$')
        trapReg = (& $trapDe $rg 'mwreg'); trapSuites737 = (& $trapDe $eq 'mw737equip') -and (& $trapDe $rv 'mw737integracao') }) }
}

# =============================================================================
#  M — MENU E OPÇÃO 7
# =============================================================================
if (Test-Grupo 'M') {
Write-Host ''; Write-Host '=== M — MENU TÉCNICO: CONTRATO 0–16 E A OPÇÃO 7 COM O DIAGNÓSTICO DO EQUIPAMENTO ===' -ForegroundColor Cyan
# menu Técnico REAL (Show-MenuTecnico) com dublês só nas bordas: tela, proteção (que EXECUTA o bloco), coletas do
# diagnóstico, detalhes, ENTER, UAC (recusado) e registro da solicitação; o diagnóstico do equipamento é o dublê INERTE do
# Harness ("Equipamento:Diagnostico", nada lido); devolve as chamadas na ordem
function Invoke-MenuTecnicoT { param([object[]]$Leituras = @(), [switch]$SemAdm)
    Reset-CenarioT; if ($SemAdm) { $Script:Ambiente.Administrador = $false }
    Set-LeiturasT -R $Leituras
    $Script:MensagensT = New-Object System.Collections.ArrayList
    Set-Mock 'Show-TelaPrincipal' { param($Mensagem) [void]$Script:MensagensT.Add("$Mensagem") }
    Set-Mock 'Invoke-ComProtecao' { param($Bloco, $Nome) Add-Chamada ('Protecao:{0}' -f $Nome); & $Bloco }
    Set-Mock 'Update-IdentidadeSessao' { Add-Chamada 'Identidade' }; Set-Mock 'Update-EnderecosAmbiente' { Add-Chamada 'IP' }
    Set-Mock 'Start-SystemDiagnostics' { param([switch]$Forcar, $Origem, [switch]$SemResumo) Add-Chamada 'Diag' }
    Set-Mock 'Show-DetalhesDiagnostico' { Add-Chamada 'Detalhes' }
    Set-Mock 'Wait-Enter' { Add-Chamada 'Wait-Enter' }
    Set-Mock 'Confirm-ElevacaoOpcao' { param($Opcao, $Texto) Add-Chamada ('UAC:{0}' -f $Opcao); 'Recusou' }
    Set-Mock 'Register-Solicitacao' { Add-Chamada 'Solicitacao' }
    $erro = $null
    try { $null = & { Show-MenuTecnico } 6> $null } catch { $erro = $_.Exception.Message }
    [pscustomobject]@{ Erro = $erro; Leituras = $Script:LeiturasT; Mensagens = @($Script:MensagensT)
                       Chamadas = @($Script:Chamadas | Where-Object { $_ -cne 'Leitura' -and $_ -cne 'Limpou' }) } }

Test-Caso -Id 'M1' -Tipo Contrato 'Modelo do menu SEM mudança de contrato: os seis grupos na ordem; opções 0–16 uma vez cada (nenhuma nova); as [ADM] continuam 5, 8, 11, 12, 13 e 14; a 7 (consulta, em destaque) no grupo Diagnóstico, sem [ADM] — o diagnóstico do equipamento não pede elevação' {
    Reset-CenarioT
    $m = Get-ModeloMenuAtual
    $tit = @($m.Grupos | ForEach-Object { "$($_.Titulo)" })
    $todos = @(@($m.Grupos) | ForEach-Object { @($_.Itens) })
    $nums = @($todos | ForEach-Object { [int]"$($_.Numero)" })
    $adm = @($todos | Where-Object { $_.RequerAdm } | ForEach-Object { [int]"$($_.Numero)" } | Sort-Object)
    $g7 = @($m.Grupos | Where-Object { @(@($_.Itens) | Where-Object { "$($_.Numero)" -ceq '7' }).Count })
    $i7 = @($todos | Where-Object { "$($_.Numero)" -ceq '7' })
    $Script:Ambiente.Administrador = $false; $semAdm = Get-ModeloMenuAtual
    Test-TudoT ([ordered]@{ seis = (($tit -join '|') -ceq $(if ((Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte')) { 'Limpeza e manutenção|Diagnóstico|Sistema e segurança|Perfis de usuário|Rede e impressão|Atendimento|Configuração' } else { 'Limpeza e manutenção|Diagnóstico|Sistema e segurança|Perfis de usuário|Rede e impressão|Configuração' }))   # 8.0.0+: sete, com "Atendimento" antes de "Configuração"
        numeros = ($nums.Count -eq @($Script:OpcoesT -split ',').Count) -and ((@($nums | Sort-Object) -join ',') -ceq $Script:OpcoesT)
        admIguais = ((@($adm) -join ',') -ceq '5,8,11,12,13,14')
        opcao7 = ($g7.Count -eq 1) -and ("$($g7[0].Titulo)" -ceq 'Diagnóstico') -and ($i7.Count -eq 1) -and -not $i7[0].RequerAdm -and [bool]$i7[0].Destaque -and -not (Test-OpcaoExigeAdmin -Opcao '7' -Modelo $semAdm) }) ('grupos: {0} | [ADM]: {1}' -f ($tit -join '|'), ($adm -join ',')) }
Test-Caso -Id 'M2' -Tipo Reproducao 'Menu Técnico REAL, opção 7, com e sem elevação: solicitação registrada; "Diagnóstico" protegido (identidade, IP e diagnóstico); depois o diagnóstico do EQUIPAMENTO no SEU Invoke-ComProtecao ("Diagnóstico do equipamento"), UMA vez; só então os detalhes e UMA pausa; nenhum UAC; "0" sai; nenhuma leitura a mais' {
    $esp = @('Solicitacao', 'Protecao:Diagnóstico', 'Identidade', 'IP', 'Diag', 'Protecao:Diagnóstico do equipamento', 'Equipamento:Diagnostico', 'Detalhes', 'Wait-Enter')
    $c = Invoke-MenuTecnicoT -Leituras @('7', '0')
    $s = Invoke-MenuTecnicoT -Leituras @('7', '0') -SemAdm
    Test-TudoT ([ordered]@{ comAdm = (-not $c.Erro) -and ($c.Leituras -eq 2) -and ((@($c.Chamadas) -join '|') -ceq ($esp -join '|'))
        semAdm = (-not $s.Erro) -and ($s.Leituras -eq 2) -and ((@($s.Chamadas) -join '|') -ceq ($esp -join '|')) -and (@($s.Mensagens | Where-Object { $_ }).Count -eq 0) }) ('com adm: {0} | sem adm: {1}' -f (@($c.Chamadas) -join ','), (@($s.Chamadas) -join ',')) }
Test-Caso -Id 'M3' -Tipo Reproducao 'Um caminho só (AST): Start-DiagnosticoEquipamento é chamado UMA vez, por Show-MenuTecnico (a opção 7); as leituras (Invoke-LeiturasEquipamento, Read-RegistroEquipamento, Read-EntraDsregcmd e Get-AlvosEspacoEquipamento) só por Start-DiagnosticoEquipamento e Get-BlocoLeituraEquipamento só por Invoke-LeiturasEquipamento — nenhuma na Auditoria, no Corporativo, na linha de comando nem no relatório' {
    $mapa = Get-ChamadasPorFuncaoT
    $de = { param([string]$N) if ($mapa.ContainsKey($N)) { (@($mapa[$N]) | Sort-Object) -join ',' } else { '' } }
    $esp = [ordered]@{ 'Start-DiagnosticoEquipamento' = 'Show-MenuTecnico'; 'Invoke-LeiturasEquipamento' = 'Start-DiagnosticoEquipamento'
        'Read-RegistroEquipamento' = 'Start-DiagnosticoEquipamento'; 'Read-EntraDsregcmd' = 'Start-DiagnosticoEquipamento'
        'Get-AlvosEspacoEquipamento' = 'Start-DiagnosticoEquipamento'; 'Get-BlocoLeituraEquipamento' = 'Invoke-LeiturasEquipamento' }
    $ruins = @(foreach ($k in $esp.Keys) { $q = & $de $k; if ($q -cne $esp[$k]) { '{0} <- [{1}]' -f $k, $q } })
    Test-TudoT ([ordered]@{ caminhoUnico = ($ruins.Count -eq 0) }) ($ruins -join ' | ') }
}

# =============================================================================
#  O — OPÇÃO 10: ITENS 20–23 (AS QUATRO CHAVES DA 7.3.6 NESTA SESSÃO)
# =============================================================================
if (Test-Grupo 'O') {
Write-Host ''; Write-Host '=== O — OPÇÃO 10: ITENS 20–23 (CONECTIVIDADE DA OPÇÃO 15 E TRABALHO TRAVADO DA 16) ===' -ForegroundColor Cyan
$Script:HashConfigInicioOT = Get-HashArquivoT (Join-Path $raiz 'Config\config.json')
$Script:GravouOT = 0
$Script:AlvosPadraoT = 'outlook.office365.com:443,login.microsoftonline.com:443'
function Get-ItensCfgT { param($Modelo) $r = [ordered]@{}
    foreach ($s in @($Modelo.Secoes)) { foreach ($i in @($s.Itens)) { if ("$($i.Numero)") { $r["$($i.Numero)"] = [pscustomobject]@{ Secao = "$($s.Titulo)"; Rotulo = "$($i.Rotulo)"; Valor = "$($i.Valor)"; Detalhe = "$($i.Detalhe)" } } } }
    return $r }
function Get-QuatroT { '{0}|{1}|{2}|{3}' -f $Script:Config.TestarConectividadeExterna, (@($Script:Config.AlvosConectividade) -join ','), $Script:Config.TimeoutConectividadeSegundos, $Script:Config.MinutosTrabalhoTravado }
# a tela de Configurações REAL (Show-Configuracoes) com o modelo REAL; dublês só no cabeçalho, na escrita das linhas e no
# renderizador (que guarda, de cada tela, a mensagem e os valores dos itens 20–23); -Remover tira chaves do config da sessão
function Invoke-ConfigT { param([object[]]$Leituras = @(), [switch]$Degradada, [hashtable]$Ajustes = @{}, [string[]]$Remover = @())
    Reset-CenarioT
    foreach ($k in $Remover) { [void]$Script:Config.Remove($k) }
    foreach ($k in $Ajustes.Keys) { $Script:Config[$k] = $Ajustes[$k] }
    $Script:Estado.DestrutivoBloqueado = [bool]$Degradada
    Set-LeiturasT -R $Leituras -Limite 20
    $Script:TelasCfgT = New-Object System.Collections.ArrayList
    Set-Mock 'Show-Cabecalho' { }
    Set-Mock 'Write-LinhasTela' { param($Linhas) }
    Set-Mock 'Format-TelaConfiguracoes' { param($Modelo, [int]$Largura = 80)
        $v = [ordered]@{}; foreach ($s in @($Modelo.Secoes)) { foreach ($i in @($s.Itens)) { if (@('20', '21', '22', '23') -contains "$($i.Numero)") { $v["$($i.Numero)"] = "$($i.Valor)" } } }
        [void]$Script:TelasCfgT.Add([pscustomobject]@{ Mensagem = "$($Modelo.Mensagem)"; Valores = $v })
        [pscustomobject]@{ Linhas = @(); Largura = $Largura; Layout = 'Pontos' } }
    $antes = $Script:Config | ConvertTo-Json -Depth 5 -Compress
    $erro = $null
    try { $null = & { Show-Configuracoes } 6> $null } catch { $erro = $_.Exception.Message } finally { $Script:Estado.DestrutivoBloqueado = $false }
    $grav = @($Script:Chamadas | Where-Object { $_ -like 'Gravou:*' }); $Script:GravouOT += $grav.Count
    [pscustomobject]@{ Erro = $erro; Leituras = $Script:LeiturasT; Telas = @($Script:TelasCfgT)
        Mensagens = @(@($Script:TelasCfgT) | ForEach-Object { $_.Mensagem } | Where-Object { $_ })
        Info = @(@($Script:Log) | Where-Object { $_ -clike '`[INFO`] *(somente nesta sessão).' })
        Avisos = @(@($Script:Log) | Where-Object { $_ -clike '`[AVISO`]*' })
        Gravou = $grav.Count; Antes = $antes; Depois = ($Script:Config | ConvertTo-Json -Depth 5 -Compress); Quatro = (Get-QuatroT) } }
function Test-SemEfeitoT { param($R) (-not $R.Erro) -and ($R.Gravou -eq 0) }

Test-Caso -Id 'O1' -Tipo Reproducao 'Modelo e tela (opção 10): 20 "Conectividade externa (opção 15)", 21 "Alvos TCP da conectividade" (a lista no detalhe) e 22 "Prazo de cada sonda (segundos)" depois do 19, na sessão; 23 "Impressão: trabalho travado após (min)" depois do 12, em Avançado; valores dos padrões (sim, 2 alvo(s), 3 s, 30 min); chave 20 ausente = sim; desligada = não, com o que deixa de ser testado; sem alvos = nenhum; linhas "[20] … sim" e "[23] … 30 min" em 120 colunas; nenhuma linha passa da janela (40, 60, 80 e 120)' {
    Reset-CenarioT
    $it = Get-ItensCfgT (Get-ModeloConfiguracoesAtual)
    $ordem = @($it.Keys) -join ','
    $Script:Config.Remove('TestarConectividadeExterna'); $ausente = (Get-ItensCfgT (Get-ModeloConfiguracoesAtual))['20']
    $Script:Config.TestarConectividadeExterna = $false; $Script:Config.AlvosConectividade = @(); $desl = Get-ItensCfgT (Get-ModeloConfiguracoesAtual)
    # tela: a lista longa e o detalhe da conectividade desligada, nas quatro larguras
    $Script:Config.AlvosConectividade = @('srv01.filial-norte.exemplo.test:443', 'srv02.filial-norte.exemplo.test:8443', '[2001:db8::10]:3389', '10.20.30.40:445', 'impressoras.exemplo.test:9100')
    $mod = Get-ModeloConfiguracoesAtual
    $largas = @(foreach ($w in 40, 60, 80, 120) { $t = Format-TelaConfiguracoes -Modelo $mod -Largura $w; @(@($t.Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) }).Count })
    Reset-CenarioT; $tx = @(Get-LinhasTextoT (Format-TelaConfiguracoes -Modelo (Get-ModeloConfiguracoesAtual) -Largura 120).Linhas)
    Test-TudoT ([ordered]@{
        ordem = ($ordem -ceq '1,2,3,4,4b,5,6,13,19,20,21,22,10,12,23')
        secoes = ($it['20'].Secao -ceq 'Configurações da sessão') -and ($it['22'].Secao -ceq 'Configurações da sessão') -and ($it['23'].Secao -ceq 'Avançado (destrutivo)')
        rotulos = ($it['20'].Rotulo -ceq 'Conectividade externa (opção 15)') -and ($it['21'].Rotulo -ceq 'Alvos TCP da conectividade') -and ($it['22'].Rotulo -ceq 'Prazo de cada sonda (segundos)') -and ($it['23'].Rotulo -ceq 'Impressão: trabalho travado após (min)')
        padroes = ($it['20'].Valor -ceq 'sim') -and ($it['20'].Detalhe -ceq '') -and ($it['21'].Valor -ceq '2 alvo(s)') -and ($it['21'].Detalhe -ceq ($Script:AlvosPadraoT -replace ',', ', ')) -and
                  ($it['22'].Valor -ceq '3 s') -and ($it['23'].Valor -ceq '30 min') -and ($it['23'].Detalhe -ceq 'com erro ou na fila há esse tempo; a opção 16 só remove depois da confirmação')
        ausente = ($ausente.Valor -ceq 'sim')
        desligada = ($desl['20'].Valor -ceq 'não') -and ($desl['20'].Detalhe -ceq 'só a configuração local e o gateway; DNS, HTTP e os alvos do item 21 não são testados') -and ($desl['21'].Valor -ceq 'nenhum') -and ($desl['21'].Detalhe -ceq '')
        linhas = (@($tx | Where-Object { $_ -cmatch '^  \[20\] Conectividade externa \(opção 15\) \.+ sim$' }).Count -eq 1) -and (@($tx | Where-Object { $_ -cmatch '^  \[23\] Impressão: trabalho travado após \(min\) \.+ 30 min$' }).Count -eq 1)
        larguras = ((@($largas) -join ',') -ceq '0,0,0,0') }) ('ordem: {0} | linhas largas (40/60/80/120): {1}' -f $ordem, (@($largas) -join '/')) }
Test-Caso -Id 'O2' -Tipo Reproducao 'Item 20 (tela REAL): alterna TestarConectividadeExterna NESTA sessão — com a chave AUSENTE (= ligada) o 1º "20" desliga e o 2º liga, cada um com "[INFO] TestarConectividadeExterna: desligado|ligado (somente nesta sessão)."; a tela seguinte mostra o valor novo; ligada no config, "20" desliga; nada gravado' {
    $a = Invoke-ConfigT -Leituras @('20', '20', '0') -Remover @('TestarConectividadeExterna')
    $b = Invoke-ConfigT -Leituras @('20', '0') -Ajustes @{ TestarConectividadeExterna = $true }; $vb = $Script:Config.TestarConectividadeExterna
    Test-TudoT ([ordered]@{ semEfeito = (Test-SemEfeitoT $a) -and (Test-SemEfeitoT $b) -and ($a.Leituras -eq 3) -and ($b.Leituras -eq 2)
        alterna = ((@($a.Info) -join '|') -ceq '[INFO] TestarConectividadeExterna: desligado (somente nesta sessão).|[INFO] TestarConectividadeExterna: ligado (somente nesta sessão).') -and
                  ((@($a.Telas | ForEach-Object { $_.Valores['20'] }) -join ',') -ceq 'sim,não,sim') -and ($a.Quatro -clike 'True|*')
        desliga = ((@($b.Info) -join '|') -ceq '[INFO] TestarConectividadeExterna: desligado (somente nesta sessão).') -and ($vb -is [bool]) -and ($vb -eq $false)
        semMensagem = ($a.Mensagens.Count -eq 0) -and ($b.Mensagens.Count -eq 0) }) ('telas: {0} | log: {1}' -f (@($a.Telas | ForEach-Object { $_.Valores['20'] }) -join ','), (@($a.Info) -join ' / ')) }
Test-Caso -Id 'O3' -Tipo Reproducao 'Item 21 (tela REAL): lista válida (nome, [IPv6]:porta e IPv4, espaços aparados) vale nesta sessão com o INFO exato; "-" = nenhum alvo; erros = NADA muda e o motivo na tela seguinte, exato: item vazio, repetido (sem diferenciar maiúsculas, como o teste), inválido (sem porta, porta fora de 1–65535, texto longo cortado em 40), até 3 motivos e "e mais N"; ENTER e fim da entrada = nada muda, sem mensagem' {
    $v = Invoke-ConfigT -Leituras @('21', 'srv.exemplo.test:443 , [2001:db8::1]:8443,10.0.0.5:3389', '0'); $vAl = @($Script:Config.AlvosConectividade)
    $n = Invoke-ConfigT -Leituras @('21', '-', '0'); $nAl = $Script:Config.AlvosConectividade
    $x = Invoke-ConfigT -Leituras @('21', 'a.test:1,,a.test:1, semporta, x.test:70000', '0')
    $r = Invoke-ConfigT -Leituras @('21', 'Srv.test:80, srv.TEST:80', '0')
    $l = Invoke-ConfigT -Leituras @('21', 'servidor-com-nome-bem-comprido-para-cortar.exemplo.test', '0')
    $e = Invoke-ConfigT -Leituras @('21', '', '0')
    $f = Invoke-ConfigT -Leituras @('21', $null)
    $padrao = 'True|{0}|3|30' -f $Script:AlvosPadraoT
    Test-TudoT ([ordered]@{ semEfeito = (@($v, $n, $x, $r, $l, $e, $f | Where-Object { -not (Test-SemEfeitoT $_) }).Count -eq 0)
        valida = ((@($vAl) -join '|') -ceq 'srv.exemplo.test:443|[2001:db8::1]:8443|10.0.0.5:3389') -and ((@($v.Info) -join '|') -ceq '[INFO] AlvosConectividade: srv.exemplo.test:443, [2001:db8::1]:8443, 10.0.0.5:3389 (somente nesta sessão).') -and
                 ((@($v.Telas | ForEach-Object { $_.Valores['21'] }) -join ',') -ceq '2 alvo(s),3 alvo(s)') -and ($v.Mensagens.Count -eq 0)
        nenhum = ($nAl -is [array]) -and (@($nAl).Count -eq 0) -and ((@($n.Info) -join '|') -ceq '[INFO] AlvosConectividade: nenhum (somente nesta sessão).') -and ($n.Telas[-1].Valores['21'] -ceq 'nenhum')
        erros = ((@($x.Mensagens) -join '|') -ceq "Alvos NÃO alterados: item vazio (vírgula sobrando); repetido: 'a.test:1'; inválido: 'semporta'; e mais 1.") -and
                ((@($r.Mensagens) -join '|') -ceq "Alvos NÃO alterados: repetido: 'Srv.test:80'.") -and
                ((@($l.Mensagens) -join '|') -ceq "Alvos NÃO alterados: inválido: 'servidor-com-nome-bem-comprido-para-cort...'.") -and
                (@($x, $r, $l | Where-Object { $_.Info.Count -or ($_.Depois -cne $_.Antes) -or ($_.Quatro -cne $padrao) }).Count -eq 0)
        cancelar = ($e.Leituras -eq 3) -and ($f.Leituras -eq 3) -and (@($e, $f | Where-Object { $_.Mensagens.Count -or $_.Info.Count -or ($_.Depois -cne $_.Antes) }).Count -eq 0) -and
                   (@($f.Avisos | Where-Object { $_ -ceq '[AVISO] Configurações: fim da entrada do operador (EOF) — nada alterado.' }).Count -eq 1) }) ('mensagens: {0} / {1} / {2}' -f (@($x.Mensagens) -join ' ; '), (@($r.Mensagens) -join ' ; '), (@($l.Mensagens) -join ' ; ')) }
Test-Caso -Id 'O4' -Tipo Reproducao 'Item 22 (tela REAL): 1 a 30 segundos (as faixas do esquema) valem nesta sessão com "[INFO] TimeoutConectividadeSegundos: N s (somente nesta sessão)."; 0, 31, "abc" e "2.5" = NADA muda e "Prazo NÃO alterado: use um número inteiro de 1 a 30 (segundos)." na tela seguinte; ENTER = nada; com a configuração degradada continua disponível (não é destrutivo)' {
    $ok = Invoke-ConfigT -Leituras @('22', '10', '0'); $vOk = $Script:Config.TimeoutConectividadeSegundos
    $lim = Invoke-ConfigT -Leituras @('22', '1', '22', '30', '0'); $vLim = $Script:Config.TimeoutConectividadeSegundos
    $inv = Invoke-ConfigT -Leituras @('22', '0', '22', '31', '22', 'abc', '22', '2.5', '0')
    $ent = Invoke-ConfigT -Leituras @('22', '', '0')
    $deg = Invoke-ConfigT -Leituras @('22', '5', '0') -Degradada; $vDeg = $Script:Config.TimeoutConectividadeSegundos
    $msg = 'Prazo NÃO alterado: use um número inteiro de 1 a 30 (segundos).'
    Test-TudoT ([ordered]@{ semEfeito = (@($ok, $lim, $inv, $ent, $deg | Where-Object { -not (Test-SemEfeitoT $_) }).Count -eq 0)
        vale = ($vOk -eq 10) -and ((@($ok.Info) -join '|') -ceq '[INFO] TimeoutConectividadeSegundos: 10 s (somente nesta sessão).') -and ((@($ok.Telas | ForEach-Object { $_.Valores['22'] }) -join ',') -ceq '3 s,10 s')
        limites = ($vLim -eq 30) -and ((@($lim.Info) -join '|') -ceq '[INFO] TimeoutConectividadeSegundos: 1 s (somente nesta sessão).|[INFO] TimeoutConectividadeSegundos: 30 s (somente nesta sessão).')
        invalidos = ((@($inv.Mensagens) -join '|') -ceq (@($msg, $msg, $msg, $msg) -join '|')) -and ($inv.Info.Count -eq 0) -and ($inv.Depois -ceq $inv.Antes)
        enter = ($ent.Mensagens.Count -eq 0) -and ($ent.Info.Count -eq 0) -and ($ent.Depois -ceq $ent.Antes)
        degradada = ($vDeg -eq 5) -and ($deg.Mensagens.Count -eq 0) }) ('mensagens: {0}' -f (@($inv.Mensagens) -join ' ; ')) }
Test-Caso -Id 'O5' -Tipo Reproducao 'Item 23 (tela REAL): 1 a 1440 minutos valem nesta sessão com "[INFO] MinutosTrabalhoTravado: A -> N min (somente nesta sessão)."; 0, 1441 e "x" = NADA muda e "Tempo NÃO alterado: use um número inteiro de 1 a 1440 (minutos)."; ENTER = nada; com a configuração degradada fica INDISPONÍVEL (como 10 e 12): o motivo na tela seguinte e nenhuma pergunta' {
    $ok = Invoke-ConfigT -Leituras @('23', '60', '0'); $vOk = $Script:Config.MinutosTrabalhoTravado
    $lim = Invoke-ConfigT -Leituras @('23', '1', '23', '1440', '0'); $vLim = $Script:Config.MinutosTrabalhoTravado
    $inv = Invoke-ConfigT -Leituras @('23', '0', '23', '1441', '23', 'x', '0')
    $ent = Invoke-ConfigT -Leituras @('23', '', '0')
    $deg = Invoke-ConfigT -Leituras @('23', '0') -Degradada
    $msg = 'Tempo NÃO alterado: use um número inteiro de 1 a 1440 (minutos).'
    Test-TudoT ([ordered]@{ semEfeito = (@($ok, $lim, $inv, $ent, $deg | Where-Object { -not (Test-SemEfeitoT $_) }).Count -eq 0)
        vale = ($vOk -eq 60) -and ((@($ok.Info) -join '|') -ceq '[INFO] MinutosTrabalhoTravado: 30 -> 60 min (somente nesta sessão).') -and ((@($ok.Telas | ForEach-Object { $_.Valores['23'] }) -join ',') -ceq '30 min,60 min')
        limites = ($vLim -eq 1440) -and ((@($lim.Info) -join '|') -ceq '[INFO] MinutosTrabalhoTravado: 30 -> 1 min (somente nesta sessão).|[INFO] MinutosTrabalhoTravado: 1 -> 1440 min (somente nesta sessão).')
        invalidos = ((@($inv.Mensagens) -join '|') -ceq (@($msg, $msg, $msg) -join '|')) -and ($inv.Info.Count -eq 0) -and ($inv.Depois -ceq $inv.Antes)
        enter = ($ent.Mensagens.Count -eq 0) -and ($ent.Info.Count -eq 0) -and ($ent.Depois -ceq $ent.Antes)
        degradada = ($deg.Leituras -eq 2) -and ((@($deg.Mensagens) -join '|') -ceq 'Item 23 indisponível: configuração degradada nesta execução — as operações destrutivas estão bloqueadas.') -and
                    ($deg.Info.Count -eq 0) -and ($deg.Depois -ceq $deg.Antes) }) ('mensagens: {0} | degradada: {1}' -f (@($inv.Mensagens) -join ' ; '), (@($deg.Mensagens) -join ' ; ')) }
Test-Caso -Id 'O6' -Tipo Contrato 'Só nesta sessão: Show-Configuracoes e Get-ModeloConfiguracoesAtual não chamam nenhum comando com efeito do inventário (Tools\Test-Pacote.ps1) nem gravação do .NET; nenhuma tela do grupo gravou; Config\config.json com o MESMO hash do início do grupo; "24" é opção inválida (com o motivo de sempre) e nada muda' {
    $tk = $null; $er = $null
    $tp = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $raiz 'Tools\Test-Pacote.ps1'), [ref]$tk, [ref]$er)
    $atr = $tp.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -ceq '$MutantesConhecidos' }, $true)
    $mut = if ($atr) { @($atr.Right.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value }) } else { @() }
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $efeitos = @(foreach ($nome in 'Show-Configuracoes', 'Get-ModeloConfiguracoesAtual') {
        $fd = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq $nome }, $true)
        if (-not $fd) { "$nome ausente"; continue }
        foreach ($c in @($fd.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true))) { $cn = $c.GetCommandName(); if ($cn -and $mut -contains $cn) { '{0}: {1}' -f $nome, $cn } }
        foreach ($i in @($fd.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true))) {
            if ($i.Expression.Extent.Text -match '^\[(System\.)?IO\.' -or "$($i.Member.Extent.Text)" -match '^(Write|Append)') { '{0}: {1}' -f $nome, $i.Extent.Text } } })
    $inv = Invoke-ConfigT -Leituras @('24', '0')
    Test-TudoT ([ordered]@{ inventario = ($mut.Count -gt 20) -and ($efeitos.Count -eq 0); nadaGravado = (Test-SemEfeitoT $inv) -and ($Script:GravouOT -eq 0)
        arquivo = ((Get-HashArquivoT (Join-Path $raiz 'Config\config.json')) -ceq $Script:HashConfigInicioOT)
        invalida = ((@($inv.Mensagens) -join '|') -ceq "Opção inválida: '24'. Use os números entre colchetes; SOMENTE LEITURA muda só no Config\config.json.") -and ($inv.Depois -ceq $inv.Antes) }) ('efeitos: {0} | gravações: {1}' -f ($efeitos -join ', '), $Script:GravouOT) }
}

# =============================================================================
#  C — CONFIGURAÇÃO
# =============================================================================
if (Test-Grupo 'C') {
Write-Host ''; Write-Host '=== C — CONFIGURAÇÃO: 71 CHAVES IGUAIS ÀS DA 7.3.6 (NENHUMA NOVA) ===' -ForegroundColor Cyan
Test-Caso -Id 'C1' -Tipo Contrato 'Esquema: 71 chaves = as 67 da 7.3.5 e as 4 da 7.3.6 com a definição IGUAL (impressão canônica de cada uma); a 7.3.7 não acrescenta chave (nenhuma outra, fora o que um release posterior declarar); Get-DefaultConfig com as mesmas chaves' {
    $s = $Script:Schema; $acr = Get-AcrescimosContrato -ScriptPath $ScriptPath
    $imp = [ordered]@{}; foreach ($k in $Script:ImpressoesChaves735T.Keys) { $imp[$k] = $Script:ImpressoesChaves735T[$k] }; foreach ($k in $Script:ImpressoesChaves736T.Keys) { $imp[$k] = $Script:ImpressoesChaves736T[$k] }
    $mudou = @($imp.Keys | Where-Object { -not $s.Contains($_) -or (Get-HashCurtoT (Get-TextoCanonicoT $s[$_])) -cne $imp[$_] })
    $extras = @($s.Keys | Where-Object { -not $imp.Contains($_) -and @($acr.Chaves) -notcontains $_ })
    $rel737 = @($Script:AcrescimosPorRelease | Where-Object { $_.Id -ceq $Script:Rel737 })
    $def = Get-DefaultConfig
    Test-TudoT ([ordered]@{ base71 = ($imp.Count -eq 71) -and ($mudou.Count -eq 0)
        nenhumaNova = ($rel737.Count -eq 1) -and (@($rel737[0].Chaves).Count -eq 0) -and ($extras.Count -eq 0) -and ($s.Count -eq (67 + @($acr.Chaves).Count))
        padroes = (@($def.Keys).Count -eq $s.Count) -and (@($s.Keys | Where-Object { -not $def.Contains($_) }).Count -eq 0) }) ('{0} chaves | mudaram: {1} | fora do contrato: {2}' -f $s.Count, ($mudou -join ','), ($extras -join ',')) }
Test-Caso -Id 'C2' -Tipo Contrato 'Config\config.json da entrega: "_esquema" com a versão, as notas "_rede" e "_impressao", as quatro chaves da 7.3.6 nos padrões do esquema; carregado por Import-AppConfig SEM erro e SEM aviso' {
    $arq = Join-Path $raiz 'Config\config.json'
    $j = [IO.File]::ReadAllText($arq) | ConvertFrom-Json; $def = Get-DefaultConfig
    $r = Import-AppConfig -Caminho $arq
    $iguais = { param($A, $B) ((@($A) | ForEach-Object { "$_" }) -join '|') -ceq ((@($B) | ForEach-Object { "$_" }) -join '|') }
    $quatro = @($Script:ImpressoesChaves736T.Keys)
    $naCarga = if ($r -and $r.Config) { @($quatro | Where-Object { -not (& $iguais $r.Config.$_ $def[$_]) }) } else { @('sem carga') }
    Test-TudoT ([ordered]@{ esquema = ("$($j._esquema)" -match ('Unificada v{0} ' -f [regex]::Escape("$Script:Versao")))
        notas = [bool]"$($j._rede)" -and [bool]"$($j._impressao)"
        padroes = (@($quatro | Where-Object { -not $j.PSObject.Properties[$_] -or -not (& $iguais $j.$_ $def[$_]) }).Count -eq 0)
        carga = [bool]$r -and (@($r.Erros).Count -eq 0) -and (@($r.Avisos).Count -eq 0) -and ($naCarga.Count -eq 0) }) ('erros: {0} | avisos: {1} | fora do padrão na carga: {2}' -f @($r.Erros).Count, @($r.Avisos).Count, ($naCarga -join ',')) }
}

# =============================================================================
#  S — SNAPSHOT 6
# =============================================================================
if (Test-Grupo 'S') {
Write-Host ''; Write-Host '=== S — SNAPSHOT: ESQUEMA 6, SÓ ACRÉSCIMOS ===' -ForegroundColor Cyan
# campos de primeiro nível do snapshot da 7.3.6 (esquema 5), na ordem de New-SnapshotExecucao
$Script:CamposSnapshot736T = @('Esquema', 'Ferramenta', 'Versao', 'RunId', 'Fechado', 'Codigo', 'Modo', 'Interface', 'SimulacaoGlobal', 'SimulacaoNaSessao', 'Contexto',
    'Tempo', 'Resultado', 'Metricas', 'Contadores', 'Operacoes', 'Modulos', 'ModulosStatus', 'Planos', 'Backups', 'Erros', 'Avisos', 'Artefatos', 'Execucao',
    'PoliticasPerfis', 'Selecao', 'PoliticaInativosAD', 'Privacidade')
Test-Caso -Id 'S1' -Tipo Reproducao 'New-SnapshotExecucao: esquema 6; os campos de primeiro nível da 7.3.6 TODOS, na mesma ordem, e UM acréscimo — Equipamento, logo antes de Privacidade —; sem o diagnóstico da opção 7, Equipamento nulo' {
    Reset-CenarioT
    $Script:Estado.RunId = 'TESTE0007371'; $Script:Estado.Inicio = Get-Date; $Script:Estado.Termino = $null; $Script:Estado.StatusFinal = $null; $Script:Estado.Equipamento = $null
    Set-EvidenciaTemporalTeste -Utc ([datetime]::SpecifyKind([datetime]'2026-12-06T12:00:00', [DateTimeKind]::Utc))
    $snap = New-SnapshotExecucao
    $campos = @($snap.PSObject.Properties | ForEach-Object { $_.Name })
    # 8.0.0+ (por release): o esquema do Harness (Get-AcrescimosContrato: 7) e os quatro acréscimos da 8.0.0 — Saude, Analise,
    # Programas e Atendimento — entre Equipamento e Privacidade, nulos sem as opções 7, 17, 18 e 19
    $d800 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte'
    $esqT = if ($d800) { [int](Get-AcrescimosContrato -ScriptPath $ScriptPath).EsquemaSnapshot } else { 6 }
    $esp = @($Script:CamposSnapshot736T | Where-Object { $_ -cne 'Privacidade' }) + @('Equipamento') + @(if ($d800) { 'Saude', 'Analise', 'Programas', 'Atendimento' }) + @('Privacidade')
    Test-TudoT ([ordered]@{ esquema = ([int]$Script:EsquemaSnapshot -eq $esqT) -and ([int]$snap.Esquema -eq $esqT)
        campos = (($campos -join ',') -ceq ($esp -join ',')); nulo = ($null -eq $snap.Equipamento) -and ((-not $d800) -or (($null -eq $snap.Saude) -and ($null -eq $snap.Analise) -and ($null -eq $snap.Programas) -and ($null -eq $snap.Atendimento))) }) ('campos: {0}' -f ($campos -join ',')) }
}

Reset-TodosMocks
$codigoSaida737 = Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp   # a sandbox da suíte não fica no TEMP de quem roda os testes
exit $codigoSaida737
