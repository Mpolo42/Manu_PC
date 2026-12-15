#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.3.2 — os dois ajustes visuais pedidos depois da 7.3.1: tela de
    Configurações na LARGURA da janela (observação O4) e tema Azul OPCIONAL
    (observação O2: fundo azul do console, desfeito ao sair). Portátil: só
    fixturas, dublês e AST; nenhuma cor do console real é trocada.

.DESCRIPTION
    Grupos:
      V  paridade com a 7.3.1 (impressao-funcoes-v7.3.1.json): 442 funções e
         assinaturas preservadas; corpos alterados, funções novas e constantes
         EXATAMENTE as declaradas para 7.3.2-ajustes-visuais; esquema com as
         mesmas 67 chaves (TemaCores ganha só o valor Azul);
      L  linhagem (7.3.2 deriva da 7.3.1-tela-referencia, ZIP de origem com
         hash exato) e versão coerente em todas as fontes;
      C  Configurações na largura: nenhuma linha passa da janela (registros do
         console, 20 a 160 colunas, vários estados), valores alinhados na coluna
         50, detalhes na linha de baixo, layout empilhado abaixo de 67 colunas,
         avisos quebrados por palavra, uma linha = um registro (contrato 7.3.1);
      A  tema Azul: decisão pura (matriz de consoles), padrão Auto e demais
         temas nunca tocam o console, aplicar/devolver com dublês, mapa de cores
         validado contra o azul efetivo, item 13 das Configurações, saída do
         menu devolve as cores antes do relatório, contrato do único ponto que
         altera o terminal (Set-CoresConsole, guardado pela sandbox).
    Tipos: Reproducao (falha na 7.3.1 — controle negativo), Positivo,
    Regressao, Contrato. Nada real é alterado: Read-Host, Clear-Host, as cores
    do console (Get-/Set-CoresConsole), a leitura da paleta e as gravações são
    dublês; os dados são fictícios. Set-CoresConsole sem dublê é VIOLAÇÃO da
    sandbox (Tests\Harness.ps1, $Script:FuncoesComEfeito).

.EXAMPLE
    .\Invoke-TestesRevisao732.ps1
    .\Invoke-TestesRevisao732.ps1 -ScriptPath ..\..\Manutencao-Windows-v7.3.1\Manutencao-Windows.ps1   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('V', 'L', 'C', 'A'),
    [switch]$Detalhado
)

$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Revisao732'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('V', 'L', 'C', 'A') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw732cfg'
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
. (Join-Path $raizTestes 'TelaObjetos.ps1')
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
Write-Host ("Script: {0} | importação: {1} ({2} definições) | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $plano.Definicoes, $PSVersionTable.PSVersion) -ForegroundColor Gray

# Parâmetros da entrada lidos pelas funções (escopo da suíte, como na importação real)
$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false; $Modo = 'Interativo'
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $RelatorioHtml = $false; $LogPath = $null; $ConfigPath = $null
# (DiasInatividade não é tocado: a variável herda o [ValidateRange] do parâmetro do script importado — como na AnaliseRc3 e na 731)
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }
$raiz = Split-Path -Parent $ScriptPath
$Script:Tem732 = (Test-FuncaoExiste 'Format-TelaConfiguracoes') -and (Test-FuncaoExiste 'Get-DecisaoFundoAzul') -and (Test-FuncaoExiste 'Enable-FundoAzul')
$Script:FxT = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxT[$f.Nome] = $f }
$Script:Rel732 = '7.3.2-ajustes-visuais'
# Paletas FICTÍCIAS (RGB) de consoles conhecidos: nada é lido do console real
function Copy-PaletaT { param([hashtable]$P) $c = @{}; foreach ($k in @($P.Keys)) { $c[$k] = @($P[$k]) }; return $c }
$Script:PalCampbellT = Copy-PaletaT $Script:PaletasConhecidas['Campbell'].Cores                       # conhost do Windows 10/11 (DarkBlue 0,55,218)
$Script:PalPowerShellT = Copy-PaletaT $Script:PalCampbellT; $Script:PalPowerShellT['DarkMagenta'] = @(1, 36, 86)   # atalho do Windows PowerShell (#012456)
$Script:PalVintageT = Copy-PaletaT $Script:PaletasConhecidas['Vintage'].Cores                         # conhost legado (DarkBlue 0,0,128)
$Script:PalOneHalfT = Copy-PaletaT $Script:PaletasConhecidas['OneHalfDark'].Cores                     # "DarkBlue" CLARO (97,175,239)
$Script:PalBrancoBaixoT = Copy-PaletaT $Script:PalCampbellT; $Script:PalBrancoBaixoT['White'] = @(150, 150, 150)  # texto "branco" sem contraste

function Reset-CenarioT {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear()
    Set-EstadoFixtura -Fixtura $Script:FxT['TodosConformes']
    $Script:NaoPausar = $true; $Script:Silencioso = $true
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.TemaCores = $null; $Script:Config.TemaCores = 'Auto'
    $Script:FundoAzulAtivo = $null
    Set-Mock 'Start-Sleep' { param($Seconds, $Milliseconds) Add-Chamada 'Pausa' }
    Set-Mock 'Clear-Host' { Add-Chamada 'Limpou' }
    Set-Mock 'Set-Content' { Add-Chamada 'Gravou:Set-Content' }; Set-Mock 'Out-File' { Add-Chamada 'Gravou:Out-File' }
    Set-LarguraT 120
}
function Set-LarguraT { param([int]$L, [int]$A = 40)
    $Script:DimT = [pscustomobject]@{ Largura = $L; Altura = $A }
    Set-Mock 'Get-DimensoesConsole' { $Script:DimT } }
function Set-RespostasT { param([object[]]$R = @())
    $Script:FilaT = New-Object System.Collections.Queue; foreach ($x in @($R)) { $Script:FilaT.Enqueue($x) }
    $Script:LeiturasT = 0
    Set-Mock 'Read-Host' { param($Prompt) $Script:LeiturasT++; Add-Chamada ('Pergunta:{0}' -f $Prompt); if ($Script:LeiturasT -gt 40) { throw 'LACO: perguntas demais' }
        if ($Script:FilaT.Count) { return $Script:FilaT.Dequeue() }; return '0' } }   # fila vazia => '0' (sai; nunca confirma)
function Set-OperadorT { $Script:NaoPausar = $false; $Script:Silencioso = $false }
function Invoke-ConfigT { param([object[]]$Respostas, [scriptblock]$Preparar = {}, [int]$Largura = 120)
    Reset-CenarioT; Set-LarguraT $Largura; & $Preparar
    Set-RespostasT $Respostas; Set-OperadorT
    $reg = @(); $erro = $null
    try { $reg = @(Get-RegistrosConsole -ManterSilencioso { Show-Configuracoes }) } catch { $erro = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    [pscustomobject]@{ Registros = $reg; Erro = $erro; Leituras = $Script:LeiturasT } }
# Console SIMULADO: cores atuais, paleta efetiva, saída redirecionada ou não. Set-CoresConsole só ANOTA (nunca toca o console real).
function Set-ConsoleT { param([string]$Fundo = 'Black', [string]$Frente = 'Gray', [hashtable]$Paleta = $Script:PalCampbellT, [switch]$SemPaleta, [switch]$Redirecionada)
    $Script:ConsoleT = [pscustomobject]@{ Fundo = $Fundo; Frente = $Frente; Paleta = $Paleta; SemPaleta = [bool]$SemPaleta; Redirecionada = [bool]$Redirecionada }
    $Script:FundoAzulAtivo = $null
    Set-Mock 'Get-CoresConsole' { [pscustomobject]@{ Fundo = $Script:ConsoleT.Fundo; Frente = $Script:ConsoleT.Frente } }
    Set-Mock 'Set-CoresConsole' { param($Fundo, $Frente) Add-Chamada ('Cores:{0}/{1}' -f $Fundo, $Frente); $Script:ConsoleT.Fundo = "$Fundo"; $Script:ConsoleT.Frente = "$Frente"; $true }
    Set-Mock 'Read-PaletaConsole' { Add-Chamada 'Paleta'; if ($Script:ConsoleT.SemPaleta) { return $null }; [pscustomobject]@{ Paleta = $Script:ConsoleT.Paleta; Fundo = $Script:ConsoleT.Fundo; Origem = 'dublê' } }
    Set-Mock 'Test-SaidaRedirecionada' { $Script:ConsoleT.Redirecionada } }
# 7.3.3 — padrão de TemaCores esperado pelo release ATUAL: Auto na 7.3.2; Azul a partir da 7.3.3-tela-imagem (decisão do
# usuário "Igual à imagem", declarada em Alteracoes-Declaradas.ps1). Sem manifesto legível, o contrato da 7.3.2.
function Get-PadraoTemaEsperadoT {
    $m = Get-ManifestoLinhagem $raiz
    if ($m -and @($m.Releases | Where-Object { $_.Id -ceq '7.3.3-tela-imagem' }).Count -and (($m.Atual.Id -ceq '7.3.3-tela-imagem') -or (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.3-tela-imagem' -Estrita))) { return 'Azul' }
    return 'Auto' }
function Get-TelaCfgT { param([int]$L, [scriptblock]$Preparar = {})
    Reset-CenarioT; & $Preparar
    Format-TelaConfiguracoes -Modelo (Get-ModeloConfiguracoesAtual -Mensagem $Script:MsgCfgT) -Largura $L }
function Test-TudoT { param([System.Collections.IDictionary]$Partes, [string]$Diag = '')
    $ruins = @($Partes.Keys | Where-Object { -not $Partes[$_] })
    if ($ruins.Count) { Write-Host ('      falhou: {0}{1}' -f ($ruins -join ', '), $(if ($Diag) { ' | ' + $Diag } else { '' })) -ForegroundColor Yellow }
    return ($ruins.Count -eq 0) }
function Get-TextosRegT { param($Registros) @(@($Registros) | ForEach-Object { "$($_.Texto)" }) }
# Largura de cada LINHA do console a partir dos registros (cada Write-Host é um registro; a linha termina no registro sem
# -NoNewline). Só MEDE: soma a largura de exibição de cada registro, nada é juntado.
function Get-LargurasLinhasRegT { param($Registros)
    $res = New-Object System.Collections.ArrayList; $w = 0; $n = 0
    foreach ($r in @($Registros)) { $w += (Get-LarguraExibicao "$($r.Texto)"); $n++; if (-not $r.SemQuebra) { [void]$res.Add([pscustomobject]@{ Largura = $w; Registros = $n }); $w = 0; $n = 0 } }
    if ($n) { [void]$res.Add([pscustomobject]@{ Largura = $w; Registros = $n }) }
    return @($res) }
# Estados que alongam a tela: catálogo de navegadores, destino longo, legado, consentimento antigo, Firefox, VersaoConfig 1, degradada
$Script:EstadosLongosT = @(
    { },
    { $Script:Config.DestinoBackup = '\\servidor-de-arquivos-da-filial\compartilhamento-de-backups\perfis-dos-usuarios\estacoes'; $Script:Config.DiasInatividade = 90 },
    { $Script:Config.PermitirSelecaoSemBackup = $true; $Script:Config.VersaoRegraSelecaoSemBackup = 0; $Script:Config.LimparDadosPessoaisFirefox = $true; $Script:Config.VersaoConfig = 1 },
    { $Script:Estado.DestrutivoBloqueado = $true; $Script:Estado.ConfigDegradada = $true; $Script:MsgCfgT = "Opção inválida: 'abcdefghijkl...'. Use os números entre colchetes; SOMENTE LEITURA muda só no Config\config.json." },
    # (sem a função da 7.3.2 — controle negativo na 7.3.1 —, o estado vem sem a decisão: a C1 reprova pela LARGURA, não por exceção)
    { $Script:Config.TemaCores = 'Azul'; $Script:Estado.TemaCores = [pscustomobject]@{ Efetivo = 'SemCores'; FundoAzul = $(if (Test-FuncaoExiste 'Get-DecisaoFundoAzul') { Get-DecisaoFundoAzul -Pedido $true -Paleta $null } else { $null }) } }
)
# 7.3.4 — contrato POR RELEASE (decisão do usuário: sem travas de exclusão e sem backup): os itens 7, 8, 9, 11 e 14–18 das
# Configurações saíram (digitá-los explica a remoção); os demais números não mudam (Test-ReleaseAtualDesde)
$Script:Desde734 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.4-sem-travas'
$Script:NumerosCfgT = if ($Script:Desde734) { @('1', '2', '3', '4', '4b', '5', '6', '13', '19', '10', '12') }
                      else { @('1', '2', '3', '4', '4b', '5', '6', '13', '19', '7', '8', '9', '10', '11', '12', '14', '15', '16', '17', '18') }
$Script:ChavesLeituraT = @('VersaoConfig', 'SidsProtegidosAdicionais', 'ExigirContaADDesabilitada', 'TimeoutConsultaADSegundos', 'MaxControladoresConsultaAD', 'TempoMaximoAvaliacaoADMinutos',
                           'PermitirAtualizacaoCertificadosUEFI', 'AtestarRecuperacaoBitLockerExterna', 'LimiteDesvioRelogioSegundos', 'ValidadeEvidenciaTemporalMinutos')

# =============================================================================
#  V — PARIDADE COM A 7.3.1
# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.3.1 (442 FUNÇÕES, ASSINATURAS, CONSTANTES, ESQUEMA) ===' -ForegroundColor Cyan
$Script:ImpressaoBase732 = [IO.File]::ReadAllText((Join-Path $raizTestes 'impressao-funcoes-v7.3.1.json')) | ConvertFrom-Json
function Get-HashTexto732T { param([string]$Texto)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n", "`n"))))).Replace('-', '') } finally { $sha.Dispose() } }
function Get-ImpressaoAtual732T {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $fn = [ordered]@{}; $assin = [ordered]@{}; $atrTextos = [ordered]@{}; $atr = [ordered]@{}
    foreach ($f in @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))) {
        $fn[$f.Name] = Get-HashTexto732T $f.Extent.Text
        $p = if ($f.Body.ParamBlock) { @($f.Body.ParamBlock.Parameters) } else { @($f.Parameters) }
        $assin[$f.Name] = Get-HashTexto732T ((@($p | ForEach-Object { $_.Extent.Text -replace '\s+', ' ' })) -join ' | ')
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
    foreach ($k in $atrTextos.Keys) { $atr[$k] = Get-HashTexto732T $atrTextos[$k] }
    [pscustomobject]@{ Funcoes = $fn; Assinaturas = $assin; Atribuicoes = $atr }
}
$Script:ImpressaoAtual732 = Get-ImpressaoAtual732T

Test-Caso -Id 'V1' -Tipo Contrato 'Todas as 442 funções da 7.3.1 continuam presentes com as MESMAS assinaturas (inclusive a aninhada New-DefNavegador)' {
    $base = $Script:ImpressaoBase732; $atual = $Script:ImpressaoAtual732
    $faltam = @($base.Funcoes.PSObject.Properties.Name | Where-Object { -not $atual.Funcoes.Contains($_) })
    $assin = @($base.Assinaturas.PSObject.Properties | Where-Object { -not $atual.Assinaturas.Contains($_.Name) -or $atual.Assinaturas[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    Test-TudoT ([ordered]@{ base442 = ($base.Total -eq 442) -and (@($base.Funcoes.PSObject.Properties).Count -eq 442); nenhumaFalta = ($faltam.Count -eq 0); assinaturas = ($assin.Count -eq 0); aninhada = $atual.Funcoes.Contains('New-DefNavegador') }) ('faltam: {0} | assinaturas: {1}' -f ($faltam -join ','), ($assin -join ',')) }
Test-Caso -Id 'V2' -Tipo Contrato 'Corpos alterados e funções novas contra a 7.3.1 = EXATAMENTE os declarados para 7.3.2-ajustes-visuais (5 alteradas, 10 novas), cada um com motivo; 452 funções' {
    $base = $Script:ImpressaoBase732; $atual = $Script:ImpressaoAtual732
    $decl = $Script:AlteracoesDeclaradasPorVersao[$Script:Rel732]; $novasDecl = $Script:FuncoesNovasPorVersao[$Script:Rel732]
    if (-not $decl -or -not $novasDecl) { return $false }
    $mudaram = @($base.Funcoes.PSObject.Properties | Where-Object { $atual.Funcoes.Contains($_.Name) -and $atual.Funcoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $novas = @($atual.Funcoes.Keys | Where-Object { -not $base.Funcoes.PSObject.Properties[$_] })
    $postAlt = Get-AlteracoesPosteriores -Versao $Script:Rel732; $postNovas = Get-FuncoesNovasPosteriores -Versao $Script:Rel732
    $ruins = @($mudaram | Where-Object { -not $decl.Contains($_) -and -not $postAlt.Contains($_) }) + @($decl.Keys | Where-Object { $mudaram -notcontains $_ -or -not "$($decl[$_])".Trim() }) +
             @($novas | Where-Object { -not $novasDecl.Contains($_) -and -not $postNovas.Contains($_) }) + @($novasDecl.Keys | Where-Object { $novas -notcontains $_ -or -not "$($novasDecl[$_])".Trim() })
    Test-TudoT ([ordered]@{ declaradas = ($ruins.Count -eq 0); cinco = ($decl.Count -eq 5); dez = ($novasDecl.Count -eq 10)
        total452 = ($atual.Funcoes.Count -eq (452 + @($postNovas.Keys | Where-Object { $novas -contains $_ }).Count)) }) ('divergentes: {0}' -f ($ruins -join ',')) }
Test-Caso -Id 'V3' -Tipo Contrato 'Constantes de primeiro nível: nenhuma removida; alteradas/novas = exatamente as declaradas ($Script:Versao, $Script:Schema e $Script:FuncoesPurasTela)' {
    $base = $Script:ImpressaoBase732; $atual = $Script:ImpressaoAtual732
    $decl = $Script:AtribuicoesPorVersao[$Script:Rel732]; if (-not $decl) { return $false }
    $faltam = @($base.Atribuicoes.PSObject.Properties.Name | Where-Object { -not $atual.Atribuicoes.Contains($_) })
    $tocadas = @($base.Atribuicoes.PSObject.Properties | Where-Object { $atual.Atribuicoes.Contains($_.Name) -and $atual.Atribuicoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name }) +
               @($atual.Atribuicoes.Keys | Where-Object { -not $base.Atribuicoes.PSObject.Properties[$_] })
    $postAtr = Get-AtribuicoesPosteriores -Versao $Script:Rel732
    $ruins = @($tocadas | Where-Object { -not $decl.Contains($_) -and -not $postAtr.Contains($_) }) + @($decl.Keys | Where-Object { $tocadas -notcontains $_ -or -not "$($decl[$_])".Trim() })
    Test-TudoT ([ordered]@{ nenhumaFalta = ($faltam.Count -eq 0); exatas = ($ruins.Count -eq 0); tres = ($decl.Count -eq 3) }) ('faltam: {0} | divergentes: {1}' -f ($faltam -join ','), ($ruins -join ',')) }
Test-Caso -Id 'V4' -Tipo Contrato 'As três funções puras novas (Add-LinhasTextoTela, Format-TelaConfiguracoes, Get-DecisaoFundoAzul) estão em $Script:FuncoesPurasTela e não têm I/O, host nem estado global (parser)' {
    if (-not $Script:Tem732) { return $false }
    $ast = Get-AstCodigo -Caminho $ScriptPath; $ruim = @()
    $perm = @($Script:FuncoesPurasTela) + @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'New-Object', 'Format-Bytes')
    foreach ($n in 'Add-LinhasTextoTela', 'Format-TelaConfiguracoes', 'Get-DecisaoFundoAzul') {
        if (@($Script:FuncoesPurasTela) -notcontains $n) { $ruim += "$n(lista)"; continue }
        $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)
        if (-not $f) { $ruim += "$n(ausente)"; continue }
        $imp = @(Get-ImpurezasFuncao -Funcao $f -Permitidos $perm); if ($imp.Count) { $ruim += ('{0}: {1}' -f $n, ($imp -join '; ')) } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'V5' -Tipo Reproducao 'Esquema: as MESMAS 67 chaves; TemaCores com o valor novo Azul ("azul" vira a forma canônica); padrão Auto na 7.3.2 (7.3.3+: Azul, decisão do usuário) no esquema e no config.json; config.schema.json lista Azul (7.3.6+: 71 chaves — as 67 e, pelo nome, as quatro da Rede e Impressão)' {
    $tc = $Script:Schema.TemaCores
    $sch = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.schema.json')) | ConvertFrom-Json
    $cfg = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.json')) | ConvertFrom-Json
    $arq = Join-Path $Script:H.TmpBase 'cfg-azul.json'; [IO.File]::WriteAllText($arq, '{ "VersaoConfig": 2, "TemaCores": "azul" }')
    $imp = Import-AppConfig -Caminho $arq
    # 7.3.3 — o padrão passou a Azul por decisão do usuário ("Igual à imagem"); o contrato da 7.3.2 (Auto) vale enquanto ela é o release atual
    $padrao732 = Get-PadraoTemaEsperadoT
    # 7.3.6+: as chaves que os releases seguintes acrescentaram (Get-AcrescimosContrato, do Harness) entram pelo NOME; antes da 7.3.6, as 67
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath
    $chavesOkT = ($Script:Schema.Count -eq (67 + @($acrT.Chaves).Count)) -and (@(@($acrT.Chaves) | Where-Object { -not $Script:Schema.Contains($_) }).Count -eq 0)
    Test-TudoT ([ordered]@{ chaves = $chavesOkT; padrao = ("$($tc.Padrao)" -ceq $padrao732) -and ("$($cfg.TemaCores)" -ceq $padrao732)
        valores = ((@($tc.Valores) -join ',') -ceq 'Auto,Claro,Escuro,SemCores,Azul'); esquemaJson = (@($sch.properties.TemaCores.enum) -ccontains 'Azul')
        canonica = (@($imp.Erros).Count -eq 0) -and ("$($imp.Config.TemaCores)" -ceq 'Azul') }) ('valores: {0}' -f (@($tc.Valores) -join ',')) }
}

# =============================================================================
#  L — LINHAGEM E VERSÃO
# =============================================================================
if (Test-Grupo 'L') {
Write-Host ''; Write-Host '=== L — LINHAGEM E VERSÃO 7.3.2 ===' -ForegroundColor Cyan
Test-Caso -Id 'L1' -Tipo Contrato 'Linhagem: 7.3.2-ajustes-visuais (pai 7.3.1-tela-referencia) no manifesto; o atual é ele ou um descendente estrito; com a 7.3.2 atual, a origem é o ZIP da 7.3.1 com hash exato; descende da 7.3.0-refatoracao e da 7.12.0' {
    $m = Get-ManifestoLinhagem $raiz
    if (-not $m) { return $false }
    $no = @($m.Releases | Where-Object { $_.Id -ceq $Script:Rel732 }); $eh = ($m.Atual.Id -ceq $Script:Rel732)
    Test-TudoT ([ordered]@{
        no732 = ($no.Count -eq 1) -and ($no[0].Versao -ceq '7.3.2') -and ($no[0].Pai -ceq '7.3.1-tela-referencia')
        atual = $eh -or (Test-AncestralidadeRelease $m $m.Atual.Id $Script:Rel732 -Estrita)
        origem = ("$($m.OrigemAtual.Id)" -ceq "$($m.Atual.Pai)") -and $(if ($eh) { ("$($m.OrigemAtual.ZipSha256)" -ceq '7ABE2DAE3AA4B6726A53EAB03BA7D73FF4AE7C23741A43B1551ABBF4592167A3') -and ("$($m.OrigemAtual.Arquivo)" -ceq 'Manutencao-Windows-v7.3.1.zip') } else { "$($m.OrigemAtual.ZipSha256)" -cmatch '^[0-9A-F]{64}$' })
        descende = (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.1-tela-referencia' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.0-refatoracao-7.12.0' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.12.0' -Estrita)
        historica = (-not (Test-AncestralidadeRelease $m '7.3.0-historica' '7.3.1-tela-referencia')) -and ($null -eq (Resolve-IdLinhagem $m '7.3.0')) }) }
Test-Caso -Id 'L2' -Tipo Contrato 'Versão do release atual (7.3.2 ou descendente) coerente: $Script:Versao, manifesto (ModuleVersion, ReleaseIdentity, ReleaseNotes -> CHANGELOG existente), .bat (2x), config.json, README e .NOTES' {
    $v = "$Script:Versao"; $ve = [regex]::Escape($v); $m = Get-ManifestoLinhagem $raiz
    $man = Import-PowerShellDataFile -LiteralPath (Join-Path $raiz 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1')
    $bat = [IO.File]::ReadAllText((Join-Path $raiz 'Manutencao-Windows.bat')); $cfg = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.json'))
    $ps1 = [IO.File]::ReadAllText($ScriptPath); $rd = @([IO.File]::ReadAllLines((Join-Path $raiz 'README.md')))[0]
    Test-TudoT ([ordered]@{ versao = [bool]$m -and ($v -ceq "$($m.Atual.Versao)") -and (($m.Atual.Id -ceq $Script:Rel732) -or (Test-AncestralidadeRelease $m $m.Atual.Id $Script:Rel732 -Estrita))
        modulo = ("$($man.ModuleVersion)" -ceq $v) -and [bool]$m -and ("$($man.PrivateData.PSData.ReleaseIdentity)" -ceq "$($m.Atual.Id)")
        notas = ("$($man.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $raiz ('CHANGELOG-v{0}.md' -f $v)))
        bat = ($bat -match "LAUNCHER\s+v$ve(\s|$)") -and ($bat -match "Unificada v$ve - launcher"); config = ($cfg -match "Unificada v$ve "); readme = ($rd -match "v$ve(\s|$)")
        notes = ($ps1 -match "Versão \.+:\s*$ve(\s|$)") }) }
}

# =============================================================================
#  C — CONFIGURAÇÕES NA LARGURA DA JANELA
# =============================================================================
if (Test-Grupo 'C') {
Write-Host ''; Write-Host '=== C — CONFIGURAÇÕES NA LARGURA DA JANELA ===' -ForegroundColor Cyan
Test-Caso -Id 'C1' -Tipo Reproducao 'Em 80 colunas NENHUMA linha da tela de Configurações (cabeçalho + corpo, medida nos registros do console) passa de 79 colunas, em cinco estados que alongam a tela (na 7.3.1 o rodapé tinha ~100 colunas)' {
    $ruim = @()
    foreach ($k in 0..($Script:EstadosLongosT.Count - 1)) {
        $Script:MsgCfgT = ''; $prep = $Script:EstadosLongosT[$k]
        $r = Invoke-ConfigT @('xyz', '0') $prep 80   # opção inválida: a 2ª tela traz a mensagem
        if ($r.Erro) { $ruim += "estado ${k}: $($r.Erro)"; continue }
        $largas = @(Get-LargurasLinhasRegT $r.Registros | Where-Object { $_.Largura -gt 79 })
        if ($largas.Count) { $ruim += ('estado {0}: {1} linha(s), a maior com {2}' -f $k, $largas.Count, (@($largas | Measure-Object -Property Largura -Maximum).Maximum)) } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'C2' -Tipo Reproducao 'Detalhes na LINHA DE BAIXO (recuo 9): ressalva do Entra (9), motivo do destino ausente (11) e destino do relatório (19, "destino " + começo do caminho na mesma linha); a linha do item fica só com o valor (7.3.4+: os itens 9 e 11 saíram — o detalhe da linha "Exclusão de perfis" (Entra ID sempre preservado) e o do 19 na linha de baixo)' {
    if (-not $Script:Tem732) { return $false }
    $ok = $true
    foreach ($L in 80, 120) {
        $ls = @((Get-TelaCfgT $L { $Script:MsgCfgT = '' }).Linhas)
        $i9 = Get-IndiceLinhaTela -Linhas $ls -Padrao '^  \[ 9\] '; $i11 = Get-IndiceLinhaTela -Linhas $ls -Padrao '^  \[11\] '; $i19 = Get-IndiceLinhaTela -Linhas $ls -Padrao '^  \[19\] '
        $item19 = ($i19 -ge 0) -and (@(Find-SegmentoTela -Linhas @(, $ls[$i19]) -Padrao 'destino').Count -eq 0) -and (@(Find-SegmentoTela -Linhas @(, $ls[$i19 + 1]) -Padrao '^ {9}destino \S').Count -eq 1)
        $r = if ($Script:Desde734) {
            # a linha sem número "Exclusão de perfis" mostra o valor; a ressalva do Entra ID vem na linha de baixo, recuo 9
            $iEx = Get-IndiceLinhaTela -Linhas $ls -Padrao '^ {7}Exclusão de perfis '
            [ordered]@{ semItens = ($i9 -lt 0) -and ($i11 -lt 0)
                exclusao = ($iEx -ge 0) -and (@(Find-SegmentoTela -Linhas @(, $ls[$iEx]) -Padrao 'SEM TRAVAS e SEM BACKUP').Count -eq 1) -and (@(Find-SegmentoTela -Linhas @(, $ls[$iEx]) -Padrao 'Entra').Count -eq 0) -and
                           (@(Find-SegmentoTela -Linhas @(, $ls[$iEx + 1]) -Padrao '^ {9}domínio e conta local removíveis').Count -eq 1)
                item19 = $item19 } }
        else {
            [ordered]@{
                item9  = ($i9 -ge 0) -and (@(Find-SegmentoTela -Linhas @(, $ls[$i9]) -Padrao 'papéis do Entra').Count -eq 0) -and (@(Find-SegmentoTela -Linhas @(, $ls[$i9 + 1]) -Padrao '^ {9}papéis do Entra não verificáveis').Count -eq 1)
                item11 = ($i11 -ge 0) -and (@(Find-SegmentoTela -Linhas @(, $ls[$i11]) -Padrao 'NÃO CONFIGURADO$').Count -eq 1) -and (@(Find-SegmentoTela -Linhas @(, $ls[$i11 + 1]) -Padrao '^ {9}a regra fica bloqueada$').Count -eq 1)
                item19 = $item19 } }
        if (-not (Test-TudoT $r "$L col.")) { $ok = $false } }
    $ok }
Test-Caso -Id 'C3' -Tipo Positivo 'Larguras 20–160 x cinco estados: nenhuma linha passa de Largura-1; cada número de item (1–19, 4b) aparece UMA vez abrindo a sua linha; cada chave SOMENTE LEITURA também, a partir de 50 colunas (abaixo disso a chave de 35 letras é partida, como toda palavra maior que a linha); "[ 0] Voltar" uma vez (7.3.4+: os números que ficaram — sem 7, 8, 9, 11 e 14–18)' {
    if (-not $Script:Tem732) { return $false }
    $ruim = @()
    foreach ($k in 0..($Script:EstadosLongosT.Count - 1)) { foreach ($L in 20, 30, 40, 50, 60, 66, 67, 70, 80, 100, 120, 160) {
        $prep = $Script:EstadosLongosT[$k]
        $ls = @((Get-TelaCfgT $L { $Script:MsgCfgT = ''; & $prep }).Linhas)
        $largas = @($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt ($L - 1) }).Count
        $itens = @($Script:NumerosCfgT | Where-Object { @(Find-SegmentoTela -Linhas $ls -Padrao ('^  \[{0}\] ' -f [regex]::Escape(('{0,2}' -f $_)))).Count -ne 1 })
        $chaves = @(if ($L -ge 50) { $Script:ChavesLeituraT | Where-Object { @(Find-SegmentoTela -Linhas $ls -Padrao ('^ {{7}}{0}( |$)' -f $_)).Count -ne 1 } })
        $voltar = @(Find-SegmentoTela -Linhas $ls -Texto '[ 0] Voltar').Count
        if ($largas -or $itens.Count -or $chaves.Count -or $voltar -ne 1) { $ruim += ('estado {0} {1} col.: largas {2}, itens [{3}], chaves [{4}], voltar {5}' -f $k, $L, $largas, ($itens -join ','), ($chaves -join ','), $voltar) } } }
    if ($ruim.Count) { Write-Host ('      ' + (($ruim | Select-Object -First 4) -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'C4' -Tipo Contrato 'Uma linha = UM segmento (um registro no console, como na 7.3.1), exceto o título com a nota à direita; títulos " --- TÍTULO ---" num segmento só, na cor da seção' {
    if (-not $Script:Tem732) { return $false }
    $ruim = @()
    foreach ($L in 40, 80, 120) {
        $ls = @((Get-TelaCfgT $L { $Script:MsgCfgT = 'mensagem de teste' }).Linhas)
        foreach ($i in 0..($ls.Count - 1)) { $s = @(Get-SegmentosLinha $ls[$i]); if ($s.Count -gt 1 -and -not ($s.Count -eq 2 -and "$($s[0].T)" -ceq ' --- SOMENTE LEITURA ---')) { $ruim += ('{0} col. linha {1}: {2} segmentos' -f $L, $i, $s.Count) } }
        foreach ($t in @(@(' --- CONFIGURAÇÕES DA SESSÃO ---', 'Cyan'), @(' --- AVANÇADO (DESTRUTIVO) ---', 'Yellow'), @(' --- SOMENTE LEITURA ---', 'Cyan'))) {
            if (@(Find-SegmentoTela -Linhas $ls -Padrao ('^' + [regex]::Escape($t[0]) + '$') -Cor $t[1]).Count -ne 1) { $ruim += ('{0} col.: título {1}' -f $L, $t[0].Trim()) } } }
    if ($ruim.Count) { Write-Host ('      ' + (($ruim | Select-Object -First 4) -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'C5' -Tipo Positivo 'Desenho por largura: a partir de 67 colunas "[ n] Rótulo ..... valor" com o valor na coluna 50 (pontos como na 7.3.1); até 66 colunas, rótulo numa linha e valor na de baixo com recuo 9 (sem pontos)' {
    if (-not $Script:Tem732) { return $false }
    $p = Get-TelaCfgT 67 { $Script:MsgCfgT = ''; $Script:Estado.Simulacao = $false }; $e = Get-TelaCfgT 66 { $Script:MsgCfgT = ''; $Script:Estado.Simulacao = $false }
    $lp = @($p.Linhas); $le = @($e.Linhas)
    $i6 = Get-IndiceLinhaTela -Linhas $lp -Padrao '^  \[ 6\] '; $j6 = Get-IndiceLinhaTela -Linhas $le -Padrao '^  \[ 6\] '
    $tp = if ($i6 -ge 0) { "$(@(Get-SegmentosLinha $lp[$i6])[0].T)" } else { '' }
    Test-TudoT ([ordered]@{ layouts = ("$($p.Layout)" -ceq 'Pontos') -and ("$($e.Layout)" -ceq 'Empilhado')
        colunaValor = ($tp -cmatch '^  \[ 6\] Modo simulação \.+ desligado$') -and ($tp.IndexOf('desligado') -eq 50)
        empilhado = ($j6 -ge 0) -and (@(Find-SegmentoTela -Linhas @(, $le[$j6]) -Padrao '^  \[ 6\] Modo simulação$').Count -eq 1) -and (@(Find-SegmentoTela -Linhas @(, $le[$j6 + 1]) -Padrao '^ {9}desligado$').Count -eq 1)
        semPontos = (@(Find-SegmentoTela -Linhas $le -Padrao '\.{3}').Count -eq 0) }) ("67: '$tp'") }
Test-Caso -Id 'C6' -Tipo Reproducao 'Avisos das opções quebrados por PALAVRA na largura (item 15 em 60 colunas): cada registro cabe em 59 colunas e só tem palavras inteiras do texto (na 7.3.1, uma linha de ~150 colunas partida pelo console) (7.3.4+: o item 15 saiu — o aviso longo do item 10)' {
    # 7.3.4 — o item 15 saiu (sem travas); o aviso longo que restou é o do item 10 (encerramento forçado, SEM BACKUP)
    if ($Script:Desde734) {
        $r = Invoke-ConfigT @('10', 'nao', '0') { $Script:Config.ForcarEncerramentoProcessos = $false; $Script:Estado.DestrutivoBloqueado = $false } 60
        $aviso = 'Só na Local >180 dias, com operador: cada encerramento exige digitar ENCERRAR. SEM BACKUP: o que estiver aberto nesses processos se perde. As demais regras nunca encerram.'
        $inicio = '^   Só na Local >180 dias' }
    else {
        $r = Invoke-ConfigT @('15', 'nao', '0') { $Script:Config.PermitirPoliticaAD9Meses = $false; $Script:Estado.DestrutivoBloqueado = $false } 60
        $aviso = 'Remove SEM BACKUP o perfil local de contas de domínio sem logon no AD há mais de 9 meses (independente do uso local). A conta no AD é preservada.'
        $inicio = '^   Remove SEM BACKUP' }
    $palavras = @($aviso -split '\s+')
    # os registros do aviso: do que abre com o começo do aviso até o fim do bloco recuado (a pergunta é um dublê; depois vem o cabeçalho)
    $todos = @($r.Registros); $i0 = -1; for ($k = 0; $k -lt $todos.Count; $k++) { if ("$($todos[$k].Texto)" -cmatch $inicio) { $i0 = $k; break } }
    $regs = @(if ($i0 -ge 0) { for ($k = $i0; $k -lt $todos.Count; $k++) { $t = "$($todos[$k].Texto)"; if ($t -eq '') { continue }; if ($t -notmatch '^   \S') { break }; $todos[$k] } })
    $largos = @($regs | Where-Object { (Get-LarguraExibicao "$($_.Texto)") -gt 59 }).Count
    $tokens = @($regs | ForEach-Object { @(("$($_.Texto)".Trim()) -split '\s+') })
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); quebrou = ($regs.Count -ge 2); cabe = ($largos -eq 0); palavrasInteiras = (Test-SequenciaIgual $tokens $palavras) }) ('registros {0}, largos {1}, palavras {2}/{3}' -f $regs.Count, $largos, $tokens.Count, $palavras.Count) }
Test-Caso -Id 'C7' -Tipo Regressao 'Contrato de registros da 7.3.1 mantido em 80 e 120 colunas: títulos num registro, "[19] Relatório final ao sair (JSON / HTML) ...." num registro, "[ 0] Voltar", chaves SOMENTE LEITURA "CHAVE ...."; "destino " com o começo do caminho no MESMO registro mesmo com caminho longo em 80 colunas' {
    $ok = $true
    foreach ($L in 80, 120) {
        $r = Invoke-ConfigT @('0') { $Script:Estado.LogFile = Join-Path $Script:H.TmpBase 'pasta-com-um-nome-bem-comprido-para-o-teste-de-largura\outra-subpasta-longa\Manutencao.log' } $L
        $tx = Get-TextosRegT $r.Registros
        $res = [ordered]@{ semErro = (-not $r.Erro); titulos = ($tx -ccontains ' --- CONFIGURAÇÕES DA SESSÃO ---') -and ($tx -ccontains ' --- AVANÇADO (DESTRUTIVO) ---') -and ($tx -ccontains ' --- SOMENTE LEITURA ---')
            item19 = (@($tx | Where-Object { $_ -cmatch '^  \[19\] Relatório final ao sair \(JSON / HTML\) \.+ ' }).Count -eq 1); voltar = ($tx -ccontains '  [ 0] Voltar')
            chaves = (@($Script:ChavesLeituraT | Where-Object { $k = $_; @($tx | Where-Object { $_ -cmatch ('^\s+{0} \.+ ' -f $k) }).Count -ne 1 }).Count -eq 0)
            destino = (@($tx | Where-Object { $_ -cmatch '^ {9}destino [A-Za-z]:\\' }).Count -eq 1) }
        if (-not (Test-TudoT $res "$L col.")) { $ok = $false } }
    $ok }
Test-Caso -Id 'C8' -Tipo Reproducao 'Item 4b: o catálogo de navegadores vai para o DETALHE quebrado por palavra (na 7.3.1, "[...]" num token só, partido no meio de nomes pelo console)' {
    if (-not $Script:Tem732) { return $false }
    $nomes = @($Script:Config.NavegadoresAdicionaisHabilitados)
    if ($nomes.Count -lt 3) { return $false }
    $ok = $true
    foreach ($L in 60, 80) {
        $ls = @((Get-TelaCfgT $L { $Script:MsgCfgT = '' }).Linhas)
        $i = Get-IndiceLinhaTela -Linhas $ls -Padrao '^  \[4b\] '
        # o detalhe começa em "catálogo:" (no layout empilhado, a linha de cima é a do VALOR) e segue nas linhas recuadas
        $j = if ($i -ge 0) { Get-IndiceLinhaTela -Linhas $ls -Padrao '^ {9,}catálogo: ' -Desde $i } else { -1 }
        $det = @(); if ($j -gt $i) { for ($k = $j; $k -lt $ls.Count; $k++) { $s = "$(@(Get-SegmentosLinha $ls[$k])[0].T)"; if ($s -notmatch '^ {9,}\S') { break }; $det += $s } }
        $tok = @($det | ForEach-Object { @($_.Trim() -split '\s+') } | ForEach-Object { $_.TrimEnd(',') } | Where-Object { $_ -and $_ -cne 'catálogo:' })
        $fora = @($tok | Where-Object { $nomes -notcontains $_ })
        $r = [ordered]@{ achou = ($i -ge 0) -and ($det.Count -ge 1); todos = (@($nomes | Where-Object { $tok -notcontains $_ }).Count -eq 0); inteiros = ($fora.Count -eq 0); semColchete = (@($det | Where-Object { $_ -match '\[' }).Count -eq 0) }
        if (-not (Test-TudoT $r ("{0} col.: {1}" -f $L, ($fora -join ',')))) { $ok = $false } }
    $ok }
}

# =============================================================================
#  A — TEMA AZUL (FUNDO DO CONSOLE, OPCIONAL)
# =============================================================================
if (Test-Grupo 'A') {
Write-Host ''; Write-Host '=== A — TEMA AZUL: DECISÃO, APLICAR, DEVOLVER, CONTRATO ===' -ForegroundColor Cyan
# o grupo simula um console SEM NO_COLOR (com NO_COLOR nada é pintado, o que A5 prova à parte); restaurado no fim do grupo
$Script:NoColorAntesT = $env:NO_COLOR; $env:NO_COLOR = $null
Test-Caso -Id 'A1' -Tipo Positivo 'Decisão PURA (matriz): só pinta com tela interativa, sem NO_COLOR, saída no console e paleta efetiva com DarkBlue escuro e texto branco >= 4,5:1; Windows Terminal (sem paleta), fundo já azul, DarkBlue claro e branco fraco NÃO pintam' {
    if (-not $Script:Tem732) { return $false }
    $d = { param([hashtable]$P) $b = @{ Pedido = $true; Paleta = $Script:PalCampbellT; FundoAtual = 'Black' }; foreach ($k in $P.Keys) { $b[$k] = $P[$k] }; Get-DecisaoFundoAzul @b }
    $camp = & $d @{}; $vint = & $d @{ Paleta = $Script:PalVintageT }; $ps = & $d @{ Paleta = $Script:PalPowerShellT; FundoAtual = 'DarkMagenta' }
    $wt = & $d @{ Paleta = $null }; $oh = & $d @{ Paleta = $Script:PalOneHalfT }; $bb = & $d @{ Paleta = $Script:PalBrancoBaixoT }
    $nao = @((& $d @{ Pedido = $false }), (& $d @{ Silencioso = $true }), (& $d @{ Interativo = $false }), (& $d @{ SemCores = $true }), (& $d @{ Redirecionada = $true }))
    Test-TudoT ([ordered]@{
        campbell = $camp.Aplicar -and ($camp.Fundo -ceq 'DarkBlue') -and ($camp.Frente -ceq 'White') -and ($camp.Contraste -ge 7) -and ($camp.Contraste -le 7.5)
        vintage = $vint.Aplicar -and ($vint.Contraste -ge 10)
        jaAzul = (-not $ps.Aplicar) -and $ps.JaAzul
        windowsTerminal = (-not $wt.Aplicar) -and ($wt.Motivo -match 'Windows Terminal') -and ($wt.Motivo -match 'Campbell Powershell')
        azulClaro = (-not $oh.Aplicar) -and ($oh.Motivo -match 'não é um azul escuro')
        brancoFraco = (-not $bb.Aplicar) -and ($bb.Motivo -match 'abaixo de 4[,.]5:1')
        semTela = (@($nao | Where-Object { $_.Aplicar }).Count -eq 0) -and ("$($nao[0].Motivo)" -match 'não é Azul') -and ("$($nao[3].Motivo)" -match 'NO_COLOR') -and ("$($nao[4].Motivo)" -match 'redirecionada') }) ("campbell {0}:1 | vintage {1}:1" -f $camp.Contraste, $vint.Contraste) }
Test-Caso -Id 'A2' -Tipo Contrato 'Os temas Auto (padrão na 7.3.2; 7.3.3+: Azul), Claro, Escuro e SemCores NUNCA tocam o console, mesmo num console clássico interativo com paleta legível (nenhuma troca de cores, nenhuma limpeza de tela)' {
    if (-not $Script:Tem732) { return $false }
    $ruim = @()
    foreach ($t in 'Auto', 'Claro', 'Escuro', 'SemCores') {
        Reset-CenarioT; Set-ConsoleT; $Script:Silencioso = $false; $Script:Config.TemaCores = $t
        $erro = $null; try { Initialize-TemaCores } catch { $erro = $_.Exception.Message } finally { $Script:Silencioso = $true }
        if ($erro -or (Get-Chamadas 'Cores:*') -or (Get-Chamadas 'Limpou') -or ("$($Script:ConsoleT.Fundo)" -cne 'Black')) { $ruim += ('{0}: erro={1} trocas={2} limpou={3}' -f $t, $erro, (Get-Chamadas 'Cores:*'), (Get-Chamadas 'Limpou')) } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    ($ruim.Count -eq 0) -and ("$($Script:Schema.TemaCores.Padrao)" -ceq (Get-PadraoTemaEsperadoT)) }
Test-Caso -Id 'A3' -Tipo Positivo 'TemaCores=Azul num console clássico (Campbell, Black/Gray): pinta UMA vez (DarkBlue/White) e limpa a tela; o mapa de cores é validado contra o azul EFETIVO (toda cor usada >= 4,5:1; vermelho e verde viram a cor do texto); repetir não pinta de novo' {
    if (-not $Script:Tem732) { return $false }
    Reset-CenarioT; Set-ConsoleT; $Script:Silencioso = $false; $Script:Config.TemaCores = 'Azul'
    $erro = $null; try { Initialize-TemaCores; $m1 = $Script:Estado.TemaCores; Initialize-TemaCores } catch { $erro = $_.Exception.Message } finally { $Script:Silencioso = $true }
    $m = $Script:Estado.TemaCores; $azul = $Script:PalCampbellT['DarkBlue']
    $fracas = @(if ($m) { foreach ($c in @($m.Mapa.Keys)) { $v = $m.Mapa[$c]; if ($v -ne 'Padrao' -and (Get-RazaoContraste -Rgb1 $Script:PalCampbellT[$v] -Rgb2 $azul) -lt 4.5) { "$c->$v" } } })
    Test-TudoT ([ordered]@{ semErro = (-not $erro); umaTroca = ((Get-Chamadas 'Cores:DarkBlue/White') -eq 1) -and ((Get-Chamadas 'Cores:*') -eq 1); limpou = ((Get-Chamadas 'Limpou') -eq 1)
        mapaAzul = [bool]$m -and ("$($m.Efetivo)" -ceq 'Paleta') -and ($fracas.Count -eq 0) -and ($m.Mapa['Red'] -ceq 'Padrao') -and ($m.Mapa['Green'] -ceq 'Padrao') -and ($m.Mapa['Cyan'] -ceq 'Cyan')
        decisao = [bool]$m -and [bool]$m.PSObject.Properties['FundoAzul'] -and $m.FundoAzul.Aplicar
        textoBranco = ((Get-RazaoContraste -Rgb1 $Script:PalCampbellT['White'] -Rgb2 $azul) -ge 4.5) }) ('erro={0} fracas={1}' -f $erro, ($fracas -join ',')) }
Test-Caso -Id 'A4' -Tipo Positivo 'Devolver: com o azul aplicado, trocar para Auto devolve as cores ORIGINAIS (Black/Gray) uma vez; Restore-CoresConsole de novo não toca o console; sem azul aplicado, Restore não faz nada' {
    if (-not $Script:Tem732) { return $false }
    Reset-CenarioT; Set-ConsoleT -Fundo 'DarkCyan' -Frente 'Yellow'; $Script:Silencioso = $false
    $Script:Config.TemaCores = 'Azul'
    try { Initialize-TemaCores; Clear-Chamadas; $Script:Config.TemaCores = 'Auto'; Initialize-TemaCores; $volta = (Get-Chamadas 'Cores:DarkCyan/Yellow'); $total = (Get-Chamadas 'Cores:*')
          Clear-Chamadas; $segunda = Restore-CoresConsole; $depois = (Get-Chamadas 'Cores:*') } finally { $Script:Silencioso = $true }
    Reset-CenarioT; Set-ConsoleT; $nada = Restore-CoresConsole
    Test-TudoT ([ordered]@{ originais = ($volta -eq 1) -and ($total -eq 1); idempotente = (-not $segunda) -and ($depois -eq 0); semTema = (-not $nada) -and ((Get-Chamadas 'Cores:*') -eq 0) }) ("volta=$volta total=$total depois=$depois") }
Test-Caso -Id 'A5' -Tipo Positivo 'TemaCores=Azul SEM pintar: Windows Terminal (paleta não verificável) => Auto sem cores e o motivo; NO_COLOR, execução silenciosa, modo Auditoria e saída redirecionada => nenhuma troca de cores' {
    if (-not $Script:Tem732) { return $false }
    $cen = [ordered]@{
        wt = { Set-ConsoleT -SemPaleta }; nocolor = { Set-ConsoleT; $env:NO_COLOR = '1' }; silencioso = { Set-ConsoleT; $Script:Silencioso = $true }
        auditoria = { Set-ConsoleT; $Script:Estado.ModoEfetivo = 'Auditoria' }; redirecionada = { Set-ConsoleT -Redirecionada } }
    $ruim = @(); $wtMapa = $null; $wtMotivo = ''
    foreach ($k in $cen.Keys) {
        Reset-CenarioT; $Script:Silencioso = $false; $Script:Config.TemaCores = 'Azul'; $nc = $env:NO_COLOR; $env:NO_COLOR = $null
        try { & $cen[$k]; Initialize-TemaCores } catch { $ruim += "${k}: $($_.Exception.Message)" } finally { $env:NO_COLOR = $nc; $Script:Silencioso = $true }
        if ((Get-Chamadas 'Cores:*') -or (Get-Chamadas 'Limpou')) { $ruim += "${k}: pintou" }
        if ($k -eq 'wt') { $wtMapa = $Script:Estado.TemaCores; $wtMotivo = if ($wtMapa -and $wtMapa.PSObject.Properties['FundoAzul']) { "$($wtMapa.FundoAzul.Motivo)" } else { '' } } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    ($ruim.Count -eq 0) -and [bool]$wtMapa -and ("$($wtMapa.Efetivo)" -ceq 'SemCores') -and ($wtMotivo -match 'Windows Terminal') }
Test-Caso -Id 'A6' -Tipo Positivo 'Configurações, item 13: "[5] Azul" liga o tema NESTA sessão e pinta (console clássico); voltar a "[1] Auto" devolve as cores; no Windows Terminal nada é pintado e a tela seguinte diz por quê' {
    if (-not $Script:Tem732) { return $false }
    $a = Invoke-ConfigT @('13', '5', '13', '1', '0') { Set-ConsoleT }
    $trocas = @($Script:Chamadas | Where-Object { $_ -like 'Cores:*' }); $temaA = "$($Script:Config.TemaCores)"
    $b = Invoke-ConfigT @('13', '5', '0') { Set-ConsoleT -SemPaleta }
    $temaB = "$($Script:Config.TemaCores)"; $msgB = @(Find-RegistroConsole -Registros $b.Registros -Padrao '^  Fundo azul não aplicado: paleta do terminal não verificável')
    $op5 = @(Find-RegistroConsole -Registros $a.Registros -Padrao '\[5\] Azul')
    Test-TudoT ([ordered]@{ semErro = (-not $a.Erro) -and (-not $b.Erro); opcao5 = ($op5.Count -ge 1)
        pintaDevolve = ((@($trocas) -join ',') -ceq 'Cores:DarkBlue/White,Cores:Black/Gray') -and ($temaA -ceq 'Auto')
        wt = ($temaB -ceq 'Azul') -and ((Get-Chamadas 'Cores:*') -eq 0) -and ($msgB.Count -eq 1) }) ('trocas: {0}' -f (@($trocas) -join ',')) }
Test-Caso -Id 'A7' -Tipo Positivo 'Saída do menu: com o azul aplicado, Invoke-Main devolve as cores e limpa a tela ANTES do relatório final (que sai nas cores do operador); sem azul, nada é tocado' {
    if (-not $Script:Tem732) { return $false }
    $roda = { param([bool]$ComAzul)
        Reset-CenarioT; Set-ConsoleT; $Script:Silencioso = $false; $Script:Estado.EncerradoPorElevacao = $false; $Script:Ambiente.Administrador = $true
        Set-Mock 'Initialize-Application' { 0 }; Set-Mock 'Invoke-PreparacaoInicial' { }; Set-Mock 'Exit-BloqueioManutencao' { }
        Set-Mock 'Write-FinalReport' { Add-Chamada 'Relatorio' }
        $Script:ComAzulT = $ComAzul
        Set-Mock 'Show-MenuTecnico' { Add-Chamada 'Menu'; if ($Script:ComAzulT) { $Script:Config.TemaCores = 'Azul'; $null = Enable-FundoAzul } }
        $erro = $null; try { $null = & { Invoke-Main } 6> $null } catch { $erro = $_.Exception.Message } finally { $Script:Silencioso = $true }
        [pscustomobject]@{ Erro = $erro; Seq = @($Script:Chamadas | Where-Object { $_ -like 'Cores:*' -or $_ -in 'Limpou', 'Relatorio', 'Menu' }) } }
    $c = & $roda $true; $s = & $roda $false
    Test-TudoT ([ordered]@{ semErro = (-not $c.Erro) -and (-not $s.Erro)
        ordem = ((@($c.Seq) -join ',') -ceq 'Menu,Cores:DarkBlue/White,Limpou,Cores:Black/Gray,Limpou,Relatorio')
        semAzul = ((@($s.Seq) -join ',') -ceq 'Menu,Relatorio') }) ('com: {0} | sem: {1} | erro: {2}{3}' -f (@($c.Seq) -join ','), (@($s.Seq) -join ','), $c.Erro, $s.Erro) }
Test-Caso -Id 'A8' -Tipo Contrato 'Parser: Enable-FundoAzul só é chamada por Initialize-TemaCores, dentro do ramo TemaCores=Azul; Restore-CoresConsole só por Initialize-TemaCores, Invoke-Main e o FINALLY de Invoke-ManutencaoWindows; a inicialização pinta ANTES do log; Set-CoresConsole é função com efeito na sandbox' {
    if (-not $Script:Tem732) { return $false }
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $dono = { param($n) $p = $n.Parent; while ($p -and $p -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $p = $p.Parent }; if ($p) { $p.Name } else { '' } }
    $cham = { param([string]$Nome) @($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] -and $x.GetCommandName() -eq $Nome }, $true)) }
    $en = & $cham 'Enable-FundoAzul'; $re = & $cham 'Restore-CoresConsole'
    $enRamo = @($en | Where-Object { $p = $_.Parent; $achou = $false; while ($p -and $p -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { if ($p -is [System.Management.Automation.Language.IfStatementAst] -and $p.Clauses[0].Item1.Extent.Text -match "'Azul'") { $achou = $true }; $p = $p.Parent }; $achou })
    $donosRe = @($re | ForEach-Object { & $dono $_ } | Sort-Object -Unique)
    $fin = @($re | Where-Object { (& $dono $_) -eq 'Invoke-ManutencaoWindows' } | Where-Object { $p = $_.Parent; $f = $false; while ($p -and $p -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { if ($p -is [System.Management.Automation.Language.TryStatementAst] -and $p.Finally -and $_.Extent.StartOffset -ge $p.Finally.Extent.StartOffset) { $f = $true }; $p = $p.Parent }; $f })
    $ia = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Initialize-Application' }, $true)
    $tc = @($ia.Body.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] -and $x.GetCommandName() -eq 'Initialize-TemaCores' }, $true) | Sort-Object { $_.Extent.StartOffset })
    $sl = $ia.Body.Find({ param($x) $x -is [System.Management.Automation.Language.CommandAst] -and $x.GetCommandName() -eq 'Start-Logging' }, $true)
    Test-TudoT ([ordered]@{ enable = ($en.Count -ge 1) -and (@($en | Where-Object { (& $dono $_) -cne 'Initialize-TemaCores' }).Count -eq 0) -and ($enRamo.Count -eq $en.Count)
        restore = ((@($donosRe) -join ',') -ceq 'Initialize-TemaCores,Invoke-Main,Invoke-ManutencaoWindows') -and ($fin.Count -eq 1)
        antesDoLog = ($tc.Count -ge 2) -and [bool]$sl -and ($tc[0].Extent.StartOffset -lt $sl.Extent.StartOffset)
        sandbox = (@($Script:FuncoesComEfeito) -contains 'Set-CoresConsole') }) ('enable: {0} | restore: {1}' -f (@($en | ForEach-Object { & $dono $_ }) -join ','), ($donosRe -join ',')) }
$env:NO_COLOR = $Script:NoColorAntesT
}

Reset-TodosMocks
Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp
if ($Script:H.Falhou) { exit 1 }
exit 0
