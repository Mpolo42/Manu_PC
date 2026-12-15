#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.3.1 — telas no estilo do painel de referência do usuário e QA das
    opções que NÃO permitem alteração (portátil: só fixturas, dublês e AST).

.DESCRIPTION
    Grupos:
      V  paridade com a 7.3.0 (impressao-funcoes-v7.3.0.json): 438 funções e
         assinaturas preservadas; corpos alterados, funções novas e constantes
         EXATAMENTE as declaradas para 7.3.1-tela-referencia;
      L  linhagem (7.3.1 deriva da 7.3.0-refatoracao-7.12.0) e versão coerente
         em todas as fontes;
      T  tela: moldura "=" com a faixa, seções "--- TÍTULO ---", opções "[ n]",
         grupos por assunto, "[ 0] Sair" separado, ordem da compactação,
         larguras, menu doméstico, submenu das políticas e Configurações;
      Q  QA das opções que não permitem alteração: somente leitura com o nome
         da chave, opção inválida e itens indisponíveis explicados, destino do
         backup com as regras da carga, simulação confirmada ao desligar e
         mantida na elevação, opção 12 bloqueada pela configuração sem UAC,
         estado de simulação restaurado depois de exceção.
    Tipos: Reproducao (falha na 7.3.0 — controle negativo), Positivo,
    Regressao, Contrato. Nada real é alterado: Read-Host, Start-Process,
    Start-Sleep e as gravações são dublês; os dados são fictícios.

.EXAMPLE
    .\Invoke-TestesRevisao731.ps1
    .\Invoke-TestesRevisao731.ps1 -ScriptPath ..\..\Manutencao-Windows-v7.3.0\Manutencao-Windows.ps1   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('V', 'L', 'T', 'Q'),
    [switch]$Detalhado
)

$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Revisao731'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('V', 'L', 'T', 'Q') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw731tela'
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
. (Join-Path $raizTestes 'TelaObjetos.ps1')
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
Write-Host ("Script: {0} | importação: {1} ({2} definições) | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $plano.Definicoes, $PSVersionTable.PSVersion) -ForegroundColor Gray

# Parâmetros da entrada lidos pelas funções (escopo da suíte, como na importação real)
$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false; $Modo = 'Interativo'
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $RelatorioHtml = $false; $LogPath = $null; $ConfigPath = $null
# (DiasInatividade não é tocado: a variável herda o [ValidateRange] do parâmetro do script importado — como na AnaliseRc3)
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }
$raiz = Split-Path -Parent $ScriptPath
$Script:Tem731 = Test-FuncaoExiste 'Format-TituloSecaoTela'
$Script:FxT = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxT[$f.Nome] = $f }

function Reset-CenarioT {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear()
    Set-EstadoFixtura -Fixtura $Script:FxT['TodosConformes']
    $Script:NaoPausar = $true; $Script:Silencioso = $true
    Set-Mock 'Start-Sleep' { param($Seconds, $Milliseconds) Add-Chamada 'Pausa' }
    Set-Mock 'Clear-Host' { }
    # 7.3.2 — desde a 7.3.2 as Configurações seguem a LARGURA da janela: os casos de CONTEÚDO desta suíte fixam 120x40
    # (o console do ambiente não decide o resultado); a largura em si é testada na Revisao732
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 120; Altura = 40 } }
    Set-Mock 'Set-Content' { Add-Chamada 'Gravou:Set-Content' }; Set-Mock 'Out-File' { Add-Chamada 'Gravou:Out-File' }
}
function Set-RespostasT { param([object[]]$R = @())
    $Script:FilaT = New-Object System.Collections.Queue; foreach ($x in @($R)) { $Script:FilaT.Enqueue($x) }
    $Script:LeiturasT = 0
    Set-Mock 'Read-Host' { param($Prompt) $Script:LeiturasT++; Add-Chamada ('Pergunta:{0}' -f $Prompt); if ($Script:LeiturasT -gt 40) { throw 'LACO: perguntas demais' }
        if ($Script:FilaT.Count) { return $Script:FilaT.Dequeue() }; return '0' } }   # fila vazia => '0' (sai; nunca confirma)
function Set-OperadorT { $Script:NaoPausar = $false; $Script:Silencioso = $false }
function Invoke-ConfigT { param([object[]]$Respostas, [scriptblock]$Preparar = {})
    Reset-CenarioT; & $Preparar
    Set-RespostasT $Respostas; Set-OperadorT
    $reg = @(); $erro = $null
    try { $reg = @(Get-RegistrosConsole -ManterSilencioso { Show-Configuracoes }) } catch { $erro = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    [pscustomobject]@{ Registros = $reg; Erro = $erro; Leituras = $Script:LeiturasT } }
function Get-TelaF { param([string]$Nome, [int]$L = 120, [int]$A = 40, [switch]$SemAdm)
    Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; if ($SemAdm) { $Script:Ambiente.Administrador = $false }
    Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu (Get-ModeloMenuAtual) -Largura $L -Altura $A -Politicas (Get-ModeloPoliticasAtual) }
function Test-TudoT { param([System.Collections.IDictionary]$Partes, [string]$Diag = '')
    $ruins = @($Partes.Keys | Where-Object { -not $Partes[$_] })
    if ($ruins.Count) { Write-Host ('      falhou: {0}{1}' -f ($ruins -join ', '), $(if ($Diag) { ' | ' + $Diag } else { '' })) -ForegroundColor Yellow }
    return ($ruins.Count -eq 0) }
function Get-TextosRegT { param($Registros) @(@($Registros) | ForEach-Object { "$($_.Texto)" }) }

# =============================================================================
#  V — PARIDADE COM A 7.3.0
# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.3.0 (438 FUNÇÕES, ASSINATURAS, CONSTANTES) ===' -ForegroundColor Cyan
$Script:ImpressaoBase731 = [IO.File]::ReadAllText((Join-Path $raizTestes 'impressao-funcoes-v7.3.0.json')) | ConvertFrom-Json
function Get-HashTexto731T { param([string]$Texto)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n", "`n"))))).Replace('-', '') } finally { $sha.Dispose() } }
function Get-ImpressaoAtual731T {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $fn = [ordered]@{}; $assin = [ordered]@{}; $atrTextos = [ordered]@{}; $atr = [ordered]@{}
    foreach ($f in @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))) {
        $fn[$f.Name] = Get-HashTexto731T $f.Extent.Text
        $p = if ($f.Body.ParamBlock) { @($f.Body.ParamBlock.Parameters) } else { @($f.Parameters) }
        $assin[$f.Name] = Get-HashTexto731T ((@($p | ForEach-Object { $_.Extent.Text -replace '\s+', ' ' })) -join ' | ')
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
    foreach ($k in $atrTextos.Keys) { $atr[$k] = Get-HashTexto731T $atrTextos[$k] }
    [pscustomobject]@{ Funcoes = $fn; Assinaturas = $assin; Atribuicoes = $atr }
}
$Script:ImpressaoAtual731 = Get-ImpressaoAtual731T
$Script:Rel731 = '7.3.1-tela-referencia'

Test-Caso -Id 'V1' -Tipo Contrato 'Todas as 438 funções da 7.3.0 continuam presentes com as MESMAS assinaturas (inclusive a aninhada New-DefNavegador)' {
    $base = $Script:ImpressaoBase731; $atual = $Script:ImpressaoAtual731
    $faltam = @($base.Funcoes.PSObject.Properties.Name | Where-Object { -not $atual.Funcoes.Contains($_) })
    $assin = @($base.Assinaturas.PSObject.Properties | Where-Object { -not $atual.Assinaturas.Contains($_.Name) -or $atual.Assinaturas[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    Test-TudoT ([ordered]@{ base438 = ($base.Total -eq 438) -and (@($base.Funcoes.PSObject.Properties).Count -eq 438); nenhumaFalta = ($faltam.Count -eq 0); assinaturas = ($assin.Count -eq 0); aninhada = $atual.Funcoes.Contains('New-DefNavegador') }) ('faltam: {0} | assinaturas: {1}' -f ($faltam -join ','), ($assin -join ',')) }
Test-Caso -Id 'V2' -Tipo Contrato 'Corpos alterados e funções novas contra a 7.3.0 = EXATAMENTE os declarados para 7.3.1-tela-referencia, cada um com motivo; 442 funções' {
    $base = $Script:ImpressaoBase731; $atual = $Script:ImpressaoAtual731
    $decl = $Script:AlteracoesDeclaradasPorVersao[$Script:Rel731]; $novasDecl = $Script:FuncoesNovasPorVersao[$Script:Rel731]
    if (-not $decl -or -not $novasDecl) { return $false }
    $mudaram = @($base.Funcoes.PSObject.Properties | Where-Object { $atual.Funcoes.Contains($_.Name) -and $atual.Funcoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $novas = @($atual.Funcoes.Keys | Where-Object { -not $base.Funcoes.PSObject.Properties[$_] })
    # 7.3.2 — como as suítes anteriores: além da PRÓPRIA lista (exata), aceita o que versões POSTERIORES declararam (linhagem)
    $postAlt = Get-AlteracoesPosteriores -Versao $Script:Rel731; $postNovas = Get-FuncoesNovasPosteriores -Versao $Script:Rel731
    $ruins = @($mudaram | Where-Object { -not $decl.Contains($_) -and -not $postAlt.Contains($_) }) + @($decl.Keys | Where-Object { $mudaram -notcontains $_ -or -not "$($decl[$_])".Trim() }) +
             @($novas | Where-Object { -not $novasDecl.Contains($_) -and -not $postNovas.Contains($_) }) + @($novasDecl.Keys | Where-Object { $novas -notcontains $_ -or -not "$($novasDecl[$_])".Trim() })
    Test-TudoT ([ordered]@{ declaradas = ($ruins.Count -eq 0); novas4 = ($novasDecl.Count -eq 4); total442 = ($atual.Funcoes.Count -eq (442 + @($postNovas.Keys | Where-Object { $novas -contains $_ }).Count)) }) ('divergentes: {0}' -f ($ruins -join ',')) }
Test-Caso -Id 'V3' -Tipo Contrato 'Constantes de primeiro nível: nenhuma removida; alteradas/novas = exatamente as declaradas ($Script:Versao e $Script:FuncoesPurasTela)' {
    $base = $Script:ImpressaoBase731; $atual = $Script:ImpressaoAtual731
    $decl = $Script:AtribuicoesPorVersao[$Script:Rel731]; if (-not $decl) { return $false }
    $faltam = @($base.Atribuicoes.PSObject.Properties.Name | Where-Object { -not $atual.Atribuicoes.Contains($_) })
    $tocadas = @($base.Atribuicoes.PSObject.Properties | Where-Object { $atual.Atribuicoes.Contains($_.Name) -and $atual.Atribuicoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name }) +
               @($atual.Atribuicoes.Keys | Where-Object { -not $base.Atribuicoes.PSObject.Properties[$_] })
    # 7.3.2 — aceita também as constantes declaradas por versões POSTERIORES (ex.: $Script:Schema da 7.3.2, tema Azul)
    $postAtr = Get-AtribuicoesPosteriores -Versao $Script:Rel731
    $ruins = @($tocadas | Where-Object { -not $decl.Contains($_) -and -not $postAtr.Contains($_) }) + @($decl.Keys | Where-Object { $tocadas -notcontains $_ -or -not "$($decl[$_])".Trim() })
    Test-TudoT ([ordered]@{ nenhumaFalta = ($faltam.Count -eq 0); exatas = ($ruins.Count -eq 0); duas = ($decl.Count -eq 2) }) ('faltam: {0} | divergentes: {1}' -f ($faltam -join ','), ($ruins -join ',')) }
Test-Caso -Id 'V4' -Tipo Contrato 'As quatro primitivas novas são PURAS (declaradas em $Script:FuncoesPurasTela e sem I/O, host ou estado global pelo parser)' {
    if (-not $Script:Tem731) { return $false }
    $ast = Get-AstCodigo -Caminho $ScriptPath; $ruim = @()
    foreach ($n in 'Format-TituloSecaoTela', 'Format-NumeroOpcaoTela', 'Add-LinhaMoldura', 'Add-LinhaTituloSecao') {
        if (@($Script:FuncoesPurasTela) -notcontains $n) { $ruim += "$n(lista)"; continue }
        $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)
        if (-not $f -or @(Get-ImpurezasFuncao -Funcao $f -Permitidos (@($Script:FuncoesPurasTela) + @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'New-Object', 'Format-Bytes'))).Count) { $ruim += $n } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ', ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
}

# =============================================================================
#  L — LINHAGEM E VERSÃO
# =============================================================================
if (Test-Grupo 'L') {
Write-Host ''; Write-Host '=== L — LINHAGEM E VERSÃO 7.3.1 ===' -ForegroundColor Cyan
Test-Caso -Id 'L1' -Tipo Contrato 'Linhagem: 7.3.1-tela-referencia deriva da 7.3.0-refatoracao-7.12.0 (ZIP de origem com hash exato) e, por ela, da 7.12.0; a 7.3 histórica não descende da refatoração e o número "7.3.0" sozinho é ambíguo' {
    $m = Get-ManifestoLinhagem $raiz
    if (-not $m) { return $false }
    $no730 = @($m.Releases | Where-Object { $_.Id -ceq '7.3.0-refatoracao-7.12.0' })
    # 7.3.2 — o nó 7.3.1-tela-referencia (pai 7.3.0-refatoracao-7.12.0) continua no manifesto e o release ATUAL é ele ou um
    # descendente ESTRITO dele; a origem do ZIP 7.3.0 (5F07…) só se exige enquanto a 7.3.1 é a atual (depois, a origem é a do pai)
    $no731 = @($m.Releases | Where-Object { $_.Id -ceq '7.3.1-tela-referencia' })
    $eh731 = ($m.Atual.Id -ceq '7.3.1-tela-referencia')
    Test-TudoT ([ordered]@{
        atual = ($no731.Count -eq 1) -and ($no731[0].Versao -ceq '7.3.1') -and ($no731[0].Pai -ceq '7.3.0-refatoracao-7.12.0') -and
                ($eh731 -or (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.1-tela-referencia' -Estrita))
        origemAtual = ("$($m.OrigemAtual.Id)" -ceq "$($m.Atual.Pai)") -and $(if ($eh731) { "$($m.OrigemAtual.ZipSha256)" -ceq '5F075B021EC687B39E02EB122425078D9770DA90D1515B06D94C4AB532EAE12B' } else { "$($m.OrigemAtual.ZipSha256)" -cmatch '^[0-9A-F]{64}$' })
        no730 = ($no730.Count -eq 1) -and ($no730[0].Pai -ceq '7.12.0') -and ("$($m.Origem.ZipSha256)" -ceq '942C221CAAD58C555898C763B18BFAD71FD7FA4F6FA138C6AFEEB890E3A7F8E7')
        descende = (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.0-refatoracao-7.12.0' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.12.0' -Estrita)
        # (a 7.3 histórica É ancestral de todas as versões desde a 7.4.0-rc8; o que não pode acontecer é ela passar por descendente
        # da refatoração, nem o número "7.3.0" sozinho virar alias de um dos dois nós)
        historica = (-not (Test-AncestralidadeRelease $m '7.3.0-historica' '7.3.0-refatoracao-7.12.0')) -and ($null -eq (Resolve-IdLinhagem $m '7.3.0')) }) }
Test-Caso -Id 'L2' -Tipo Contrato 'Versão 7.3.1 (ou descendente da 7.3.1) coerente: $Script:Versao, manifesto (ModuleVersion, ReleaseIdentity, ReleaseNotes -> CHANGELOG da versão existente), .bat (2x), config.json, README e .NOTES' {
    # 7.3.2 — o literal 7.3.1 impedia a versão seguinte: agora é a versão do RELEASE ATUAL, que precisa ser a 7.3.1 ou um
    # descendente estrito dela no manifesto de linhagem; a coerência entre as fontes continua exigida igual
    $v = "$Script:Versao"; $ve = [regex]::Escape($v); $m = Get-ManifestoLinhagem $raiz
    $man = Import-PowerShellDataFile -LiteralPath (Join-Path $raiz 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1')
    $bat = [IO.File]::ReadAllText((Join-Path $raiz 'Manutencao-Windows.bat')); $cfg = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.json'))
    $ps1 = [IO.File]::ReadAllText($ScriptPath); $rd = @([IO.File]::ReadAllLines((Join-Path $raiz 'README.md')))[0]
    Test-TudoT ([ordered]@{ versao = [bool]$m -and ($v -ceq "$($m.Atual.Versao)") -and (($m.Atual.Id -ceq '7.3.1-tela-referencia') -or (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.1-tela-referencia' -Estrita))
        modulo = ("$($man.ModuleVersion)" -ceq $v) -and [bool]$m -and ("$($man.PrivateData.PSData.ReleaseIdentity)" -ceq "$($m.Atual.Id)")
        notas = ("$($man.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $raiz ('CHANGELOG-v{0}.md' -f $v)))
        bat = ($bat -match "LAUNCHER\s+v$ve(\s|$)") -and ($bat -match "Unificada v$ve - launcher"); config = ($cfg -match "Unificada v$ve "); readme = ($rd -match "v$ve(\s|$)")
        notes = ($ps1 -match "Versão \.+:\s*$ve(\s|$)") }) }
}

# =============================================================================
#  T — TELA NO ESTILO DO PAINEL DE REFERÊNCIA
# =============================================================================
if (Test-Grupo 'T') {
Write-Host ''; Write-Host '=== T — TELA: MOLDURA, SEÇÕES, [ n], GRUPOS POR ASSUNTO, COMPACTAÇÃO ===' -ForegroundColor Cyan
$Script:SecoesMenuT = @('--- LIMPEZA E MANUTENÇÃO ---', '--- DIAGNÓSTICO ---', '--- SISTEMA E SEGURANÇA ---', '--- PERFIS DE USUÁRIO ---', '--- CONFIGURAÇÃO ---')
# 7.3.5 — contrato POR RELEASE: o título da seção de segurança passa a "Segurança do sistema" (proposta visual do cabeçalho)
$Script:Desde735 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.5-cabecalho-proposta'
# 7.3.6 — contrato POR RELEASE nos casos marcados "7.3.6+" (opções 15 e 16, grupo "Rede e impressão"): até a 7.3.5, o antigo
$Script:Desde736 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.6-rede-impressao'
# 8.0.0 — contrato POR RELEASE nos casos marcados "8.0.0+" (opções 17, 18 e 19: três linhas a mais na coluna única do menu em
# 80 colunas e o título "--- ATENDIMENTO ---"; alturas MEDIDAS na rodada da 8.0.0); até a 7.3.7 vale o contrato acima
$Script:Desde800 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte'
$Script:OpcoesMenuT = @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath)   # 0–14 até a 7.3.5; 0–16 desde a 7.3.6 (Harness)
$Script:TituloSegT = if ($Script:Desde735) { '--- SEGURANÇA DO SISTEMA ---' } else { '--- SEGURANÇA DO DISPOSITIVO ---' }
Test-Caso -Id 'T1' -Tipo Reproducao 'Cabeçalho com MOLDURA (80/100/120): "=" na largura útil, faixa "MANUTENÇÃO WINDOWS  |  PAINEL TÉCNICO" centralizada em ciano e "PC: <computador>" logo abaixo' {
    if (-not $Script:Tem731) { return $false }
    $ok = $true
    foreach ($w in 80, 100, 120) {
        $ls = @((Get-TelaF 'TodosConformes' $w 60).Linhas)
        $faixa = 'MANUTENÇÃO WINDOWS  |  PAINEL TÉCNICO'
        $m0 = @(Find-SegmentoTela -Linhas @(, $ls[0]) -Padrao '^=+$' -Cor 'Cyan'); $m2 = @(Find-SegmentoTela -Linhas @(, $ls[2]) -Padrao '^=+$' -Cor 'Cyan')
        $fx = @(Find-SegmentoTela -Linhas @(, $ls[1]) -Texto $faixa -Cor 'Cyan')
        $esp = [int][Math]::Floor((($w - 1) - $faixa.Length) / 2)
        $r = [ordered]@{ moldura = ($m0.Count -eq 1) -and ($m2.Count -eq 1) -and ((Get-LarguraLinhaObj $ls[0]) -eq ($w - 1)) -and ($m0[0].Coluna -eq 1)
            faixa = ($fx.Count -eq 1) -and ($fx[0].Coluna -eq $esp); pc = (Test-SegmentosConsecutivos -Linhas @(, $ls[3]) -A 'PC:' -PadraoB '^PC-EXEMPLO$') }
        if (-not (Test-TudoT $r ("$w col."))) { $ok = $false } }
    $ok }
Test-Caso -Id 'T2' -Tipo Reproducao 'Seções no estilo "--- TÍTULO ---" em ciano: segurança, políticas e os CINCO grupos do menu, na ordem (uma coluna, 80x60)' {
    if (-not $Script:Tem731) { return $false }
    $ls = @((Get-TelaF 'TodosConformes' 80 60).Linhas)
    $todos = @($Script:TituloSegT, '--- POLÍTICAS DE PERFIS ---') + $Script:SecoesMenuT
    $idx = @(foreach ($t in $todos) { $a = @(Find-SegmentoTela -Linhas $ls -Texto $t -Cor 'Cyan'); if ($a.Count -eq 1) { $a[0].Linha } else { -1 } })
    $ordem = $true; for ($k = 1; $k -lt $idx.Count; $k++) { if ($idx[$k] -le $idx[$k - 1]) { $ordem = $false } }
    Test-TudoT ([ordered]@{ todas = (@($idx | Where-Object { $_ -lt 0 }).Count -eq 0); ordem = $ordem }) ('linhas: {0}' -f ($idx -join ',')) }
Test-Caso -Id 'T3' -Tipo Reproducao 'Opções no formato "[ n] Rótulo": 0–14 (7.3.6+: 0–16) exatamente uma vez em 80/100/120 colunas; número e rótulo na cor de leitura (ciano só nos títulos)' {
    if (-not $Script:Tem731) { return $false }
    $ok = $true
    foreach ($w in 80, 100, 120) {
        $ls = @((Get-TelaF 'TodosConformes' $w 60).Linhas)
        $op = @(Get-OpcoesMenuTela -Linhas $ls)
        # 7.3.6+: as opções do contrato (Get-OpcoesMenuContrato), cada uma uma vez e no formato "[nn]"; antes, 0–14 ("[10]"–"[14]")
        $fmt = @(Find-SegmentoTela -Linhas $ls -Padrao ('^\[(?: \d|1[0-{0}])\]$' -f (($Script:OpcoesMenuT | Measure-Object -Maximum).Maximum - 10)))
        $r = [ordered]@{ numeros = (Test-SequenciaIgual @($op | ForEach-Object { $_.Numero } | Sort-Object) @($Script:OpcoesMenuT)); formato = ($fmt.Count -eq $Script:OpcoesMenuT.Count)
            cores = (@($op | Where-Object { $_.CorNumero -ne 'Padrao' -or $_.CorRotulo -ne 'Padrao' }).Count -eq 0) }
        if (-not (Test-TudoT $r ("$w col."))) { $ok = $false } }
    $ok }
Test-Caso -Id 'T4' -Tipo Reproducao 'Menu por ASSUNTO: Limpeza 1–4, Diagnóstico 6/7/9, Sistema 8/11/12/14, Perfis 5/13, Configuração 10/0 (7.3.6+: Rede e impressão 15/16 antes de Configuração); em 120 colunas "SISTEMA E SEGURANÇA" abre a coluna da direita na linha de "LIMPEZA E MANUTENÇÃO"' {
    if (-not $Script:Tem731) { return $false }
    Set-EstadoFixtura -Fixtura $Script:FxT['TodosConformes']
    $m = Get-ModeloMenuAtual
    $esp = [ordered]@{ 'Limpeza e manutenção' = '1,2,3,4'; 'Diagnóstico' = '6,7,9'; 'Sistema e segurança' = '8,11,12,14'; 'Perfis de usuário' = '5,13'; 'Configuração' = '10,0' }
    # 7.3.6+: o grupo acrescentado (Get-AcrescimosContrato: "Rede e impressão" = 15, 16) entra antes de "Configuração", exato
    if (@((Get-AcrescimosContrato -ScriptPath $ScriptPath).Grupos) -contains 'Rede e impressão') {
        $esp = [ordered]@{ 'Limpeza e manutenção' = '1,2,3,4'; 'Diagnóstico' = '6,7,9'; 'Sistema e segurança' = '8,11,12,14'; 'Perfis de usuário' = '5,13'; 'Rede e impressão' = '15,16'; 'Configuração' = '10,0' } }
    # 8.0.0+: o grupo acrescentado "Atendimento" (17, 18 e 19) entra depois de "Rede e impressão" e antes de "Configuração", exato
    if (@((Get-AcrescimosContrato -ScriptPath $ScriptPath).Grupos) -contains 'Atendimento') {
        $esp = [ordered]@{ 'Limpeza e manutenção' = '1,2,3,4'; 'Diagnóstico' = '6,7,9'; 'Sistema e segurança' = '8,11,12,14'; 'Perfis de usuário' = '5,13'; 'Rede e impressão' = '15,16'; 'Atendimento' = '17,18,19'; 'Configuração' = '10,0' } }
    $real = [ordered]@{}; foreach ($g in @($m.Grupos)) { $real["$($g.Titulo)"] = (@($g.Itens) | ForEach-Object { "$($_.Numero)" }) -join ',' }
    $grupos = (Test-SequenciaIgual @($real.Keys) @($esp.Keys)) -and (@($esp.Keys | Where-Object { $real[$_] -cne $esp[$_] }).Count -eq 0)
    $ls = @((Get-TelaF 'TodosConformes' 120 60).Linhas)
    $a = @(Find-SegmentoTela -Linhas $ls -Texto '--- LIMPEZA E MANUTENÇÃO ---'); $b = @(Find-SegmentoTela -Linhas $ls -Texto '--- SISTEMA E SEGURANÇA ---')
    Test-TudoT ([ordered]@{ grupos = $grupos; colunas = ($a.Count -eq 1) -and ($b.Count -eq 1) -and ($a[0].Linha -eq $b[0].Linha) -and ($b[0].Coluna -gt 55) }) ((@($real.Keys | ForEach-Object { '{0}={1}' -f $_, $real[$_] })) -join ' | ') }
Test-Caso -Id 'T5' -Tipo Reproducao '"[ 0] Sair" é a ÚLTIMA opção e vem separada por uma linha em branco (80x60, nível 0; 8.0.0+: 80x63, a menor altura do nível 0 com 17, 18 e 19 — de 80x52 a 80x62, nível 1)' {
    if (-not $Script:Tem731) { return $false }
    # 8.0.0+: com 17, 18 e 19 (e o título "--- ATENDIMENTO ---") o nível 0 do renderizador antigo começa em 80x63 — 62 linhas + o
    # prompt (medido; 80x62 fica no nível 1, sem a linha em branco antes de Sair)
    $t = Get-TelaF 'TodosConformes' 80 $(if ($Script:Desde800) { 63 } else { 60 }); $ls = @($t.Linhas)
    $op = @(Get-OpcoesMenuTela -Linhas $ls); $sair = @($op | Where-Object { $_.Numero -eq 0 })
    Test-TudoT ([ordered]@{ nivel0 = ($t.Nivel -eq 0); ultima = ($sair.Count -eq 1) -and ($op[-1].Numero -eq 0) -and ($sair[0].Rotulo -ceq 'Sair')
        branco = ($sair.Count -eq 1) -and (@(Get-SegmentosUteis $ls[$sair[0].Linha - 1]).Count -eq 0)
        exata800 = (-not $Script:Desde800) -or ((($ls.Count + 1) -eq 63) -and ("$((Get-TelaF 'TodosConformes' 80 62).Nivel)" -eq '1')) }) }
Test-Caso -Id 'T6' -Tipo Contrato 'Compactação: moldura só nos níveis 0–3; títulos de seção do menu até o nível 6; em 80x30 os títulos de seção continuam (painel/políticas encolhem antes) (7.3.6+: com 15 e 16 o renderizador antigo em 80x30 e 80x31 fica no nível 7, sem os títulos de seção; os títulos voltam em 80x32, no nível 6; 8.0.0+: com 17, 18 e 19, nível 7 de 80x29 a 80x35 e os títulos de volta em 80x36)' {
    if (-not $Script:Tem731) { return $false }
    $ruim = @()
    foreach ($h in 20..60) {
        $t = Get-TelaF 'TodosConformes' 80 $h; $ls = @($t.Linhas)
        $temMoldura = (@(Find-SegmentoTela -Linhas $ls -Padrao '^=+$').Count -gt 0)
        $temSecoes = (@(Find-SegmentoTela -Linhas $ls -Texto '--- LIMPEZA E MANUTENÇÃO ---').Count -eq 1)
        if ($temMoldura -ne ($t.Nivel -le 3) -or $temSecoes -ne ($t.Nivel -le 6)) { $ruim += ('{0}l: nível {1}, moldura {2}, seções {3}' -f $h, $t.Nivel, $temMoldura, $temSecoes) } }
    $t30 = Get-TelaF 'TodosConformes' 80 30
    if ($ruim.Count) { Write-Host ('      ' + (($ruim | Select-Object -First 4) -join ' | ')) -ForegroundColor Yellow }
    if ($Script:Desde800) {
        # 8.0.0+: com 17, 18 e 19 (e o título "--- ATENDIMENTO ---") o renderizador antigo fica no nível 7 de 80x29 a 80x35, sem os
        # títulos de seção; os títulos voltam em 80x36, no nível 6 (medido na rodada da 8.0.0; na 7.3.7, em 80x32)
        $t35 = Get-TelaF 'TodosConformes' 80 35; $t36 = Get-TelaF 'TodosConformes' 80 36
        return (($ruim.Count -eq 0) -and ("$($t30.Nivel)" -eq '7') -and (-not $t30.Excede) -and (@(Find-SegmentoTela -Linhas @($t30.Linhas) -Texto '--- LIMPEZA E MANUTENÇÃO ---').Count -eq 0) -and
                ("$($t35.Nivel)" -eq '7') -and (-not $t35.Excede) -and (@(Find-SegmentoTela -Linhas @($t35.Linhas) -Texto '--- LIMPEZA E MANUTENÇÃO ---').Count -eq 0) -and
                ("$($t36.Nivel)" -eq '6') -and (-not $t36.Excede) -and (@(Find-SegmentoTela -Linhas @($t36.Linhas) -Texto '--- LIMPEZA E MANUTENÇÃO ---').Count -eq 1)) }
    if ($Script:Desde736) {
        # 7.3.6+: duas linhas a mais no menu (15 e 16): o renderizador antigo (sem chamador no produto desde a 7.3.3) em 80x30 vai ao
        # nível 7 — sem os títulos de seção — e os títulos voltam em 80x32 (nível 6); a fronteira 80x31 continua no nível 7 (medido na
        # revisão da rodada: 80x29, 80x30 e 80x31 no nível 7; 80x32 e 80x33 no nível 6; na 7.3.5, 80x30 no nível 6)
        $t31 = Get-TelaF 'TodosConformes' 80 31; $t32 = Get-TelaF 'TodosConformes' 80 32
        return (($ruim.Count -eq 0) -and ("$($t30.Nivel)" -eq '7') -and (-not $t30.Excede) -and (@(Find-SegmentoTela -Linhas @($t30.Linhas) -Texto '--- LIMPEZA E MANUTENÇÃO ---').Count -eq 0) -and
                ("$($t31.Nivel)" -eq '7') -and (-not $t31.Excede) -and (@(Find-SegmentoTela -Linhas @($t31.Linhas) -Texto '--- LIMPEZA E MANUTENÇÃO ---').Count -eq 0) -and
                ("$($t32.Nivel)" -eq '6') -and (-not $t32.Excede) -and (@(Find-SegmentoTela -Linhas @($t32.Linhas) -Texto '--- LIMPEZA E MANUTENÇÃO ---').Count -eq 1)) }
    ($ruim.Count -eq 0) -and ($t30.Nivel -le 6) -and (-not $t30.Excede) }
Test-Caso -Id 'T7' -Tipo Contrato 'Invariantes no novo estilo: todas as fixturas em 20/40/60/80/100/120 x 25/40 — nenhuma linha passa da janela, nenhum ESC (ANSI), opções 0–14 presentes (7.3.6+: 0–16)' {
    $ruim = @()
    foreach ($n in @($Script:FxT.Keys)) { foreach ($w in 20, 40, 60, 80, 100, 120) { foreach ($h in 25, 40) {
        $t = Get-TelaF $n $w $h; $ls = @($t.Linhas)
        $larg = @($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) -and $w -ge 20 }).Count
        $esc = @(Find-SegmentoTela -Linhas $ls -Padrao ([regex]::Escape([string][char]27))).Count
        $nums = @(Get-OpcoesMenuTela -Linhas $ls | ForEach-Object { $_.Numero } | Sort-Object -Unique)
        if ($larg -or $esc -or -not (Test-SequenciaIgual $nums @($Script:OpcoesMenuT))) { $ruim += ('{0} {1}x{2}: largura {3}, esc {4}, opções {5}' -f $n, $w, $h, $larg, $esc, $nums.Count) } } } }
    if ($ruim.Count) { Write-Host ('      ' + (($ruim | Select-Object -First 4) -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'T8' -Tipo Reproducao 'Menu doméstico no mesmo estilo: "--- LIMPEZA ---", "--- VERIFICAÇÕES ---", "[ 1]"…"[ 6] Sair"; "0" sai com UMA leitura e nada executa' {
    if (-not $Script:Tem731) { return $false }
    Reset-CenarioT; Set-RespostasT @('0'); Set-OperadorT
    Set-Mock 'Invoke-ComProtecao' { param($Bloco, $Nome) Add-Chamada ('Executou:{0}' -f $Nome) }
    $reg = @(); $erro = $null
    try { $reg = @(Get-RegistrosConsole -ManterSilencioso { Show-MenuDomestico }) } catch { $erro = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    $tx = Get-TextosRegT $reg
    Test-TudoT ([ordered]@{ semErro = (-not $erro); secoes = ($tx -ccontains ' --- LIMPEZA ---') -and ($tx -ccontains ' --- VERIFICAÇÕES ---')
        opcoes = (@(1..6 | Where-Object { $n = $_; @($tx | Where-Object { $_ -cmatch ('^  \[ {0}\] ' -f $n) }).Count -ne 1 }).Count -eq 0)
        leituras = ($Script:LeiturasT -eq 1) -and ((Get-Chamadas 'Executou:*') -eq 0) }) $erro }
Test-Caso -Id 'T9' -Tipo Reproducao 'Submenu das políticas: seção "--- AÇÕES DAS POLÍTICAS ---", opções "[ 1]"…"[ 3]" com a nota na linha seguinte e "[ 0] Voltar" separado' {
    if (-not $Script:Tem731) { return $false }
    Set-EstadoFixtura -Fixtura $Script:FxT['TodosConformes']
    $l = New-Object System.Collections.ArrayList
    Add-LinhasMenuPoliticas -Destino $l -Modelo (Get-ModeloPoliticasAtual) -Largura 100
    $ls = @($l); $t = @(Find-SegmentoTela -Linhas $ls -Texto '--- AÇÕES DAS POLÍTICAS ---' -Cor 'Cyan')
    $v = @(Find-SegmentoTela -Linhas $ls -Texto '[ 0]')
    Test-TudoT ([ordered]@{ secao = ($t.Count -eq 1); um = (Test-ItemSubmenu -Linhas $ls -Numero '1' -Rotulo 'Avaliar todas as políticas' -NotaPadrao '^\[SOMENTE LEITURA\]')
        voltar = ($v.Count -eq 1) -and (Test-SegmentosConsecutivos -Linhas $ls -A '[ 0]' -PadraoB '^Voltar$') -and (@(Get-SegmentosUteis $ls[$v[0].Linha - 1]).Count -eq 0) }) }
Test-Caso -Id 'T10' -Tipo Reproducao 'Configurações no mesmo estilo: seções da sessão, avançado e SOMENTE LEITURA; itens "[ n]" com rótulo e valor (ex.: "[19] Relatório final ao sair (JSON / HTML)")' {
    if (-not $Script:Tem731) { return $false }
    $r = Invoke-ConfigT @('0'); $tx = Get-TextosRegT $r.Registros
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); sessao = ($tx -ccontains ' --- CONFIGURAÇÕES DA SESSÃO ---'); avancado = ($tx -ccontains ' --- AVANÇADO (DESTRUTIVO) ---')
        leitura = ($tx -ccontains ' --- SOMENTE LEITURA ---'); item19 = (@($tx | Where-Object { $_ -cmatch '^  \[19\] Relatório final ao sair \(JSON / HTML\) \.+ ' }).Count -eq 1)
        voltar = ($tx -ccontains '  [ 0] Voltar') }) $r.Erro }
}

# =============================================================================
#  Q — QA DAS OPÇÕES QUE NÃO PERMITEM ALTERAÇÃO
# =============================================================================
if (Test-Grupo 'Q') {
Write-Host ''; Write-Host '=== Q — QA: SOMENTE LEITURA, BLOQUEIOS, VALIDAÇÃO E ESTADO DE SIMULAÇÃO ===' -ForegroundColor Cyan
$Script:ChavesLeituraT = @('VersaoConfig', 'SidsProtegidosAdicionais', 'ExigirContaADDesabilitada', 'TimeoutConsultaADSegundos', 'MaxControladoresConsultaAD', 'TempoMaximoAvaliacaoADMinutos',
                           'PermitirAtualizacaoCertificadosUEFI', 'AtestarRecuperacaoBitLockerExterna', 'LimiteDesvioRelogioSegundos', 'ValidadeEvidenciaTemporalMinutos')
Test-Caso -Id 'Q1' -Tipo Reproducao 'SOMENTE LEITURA mostra o NOME da chave do config.json de cada valor (10 chaves) e diz que a 12 fica bloqueada; nenhum True/False em inglês na tela' {
    $r = Invoke-ConfigT @('0'); $tx = Get-TextosRegT $r.Registros
    $faltam = @($Script:ChavesLeituraT | Where-Object { $k = $_; @($tx | Where-Object { $_ -cmatch ('^\s+{0} \.+ ' -f $k) }).Count -ne 1 })
    $ingles = @($tx | Where-Object { $_ -cmatch '\b(True|False)\b' })
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); chaves = ($faltam.Count -eq 0); uefi = (@($tx | Where-Object { $_ -cmatch 'PermitirAtualizacaoCertificadosUEFI .+não \(opção 12 bloqueada\)' }).Count -eq 1)
        semIngles = ($ingles.Count -eq 0) }) ('sem chave: {0} | inglês: {1}' -f ($faltam -join ','), (($ingles | Select-Object -First 2) -join ' / ')) }
Test-Caso -Id 'Q2' -Tipo Reproducao 'Opção inexistente (ex.: "20" — 7.3.7+: "24" — ou o nome de uma chave somente leitura) mostra o MOTIVO na tela seguinte e não altera nada (antes: silêncio)' {
    $antes = $null
    # 7.3.7 — contrato POR RELEASE: a opção 10 ganhou os itens 20–23 (as quatro chaves da 7.3.6), então "20" passou a
    # existir; o primeiro número inexistente é "24". O rigor é o mesmo: duas mensagens com o motivo e nada alterado
    $inexT = if (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.7-diagnosticos-leitura') { '24' } else { '20' }
    $r = Invoke-ConfigT @($inexT, 'VersaoConfig', '0') { $Script:AntesQ2 = ($Script:Config | ConvertTo-Json -Depth 4 -Compress) }
    $depois = ($Script:Config | ConvertTo-Json -Depth 4 -Compress)
    $msgs = @(Find-RegistroConsole -Registros $r.Registros -Padrao ("^  Opção inválida: '({0}|VersaoConfig)'\. .*SOMENTE LEITURA.*config\.json" -f $inexT))
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); duas = ($msgs.Count -eq 2); nadaMudou = ($depois -ceq $Script:AntesQ2) }) $r.Erro }
Test-Caso -Id 'Q3' -Tipo Reproducao 'Configuração degradada: itens 8, 9, 10 e 12 dizem "indisponível" com o motivo (antes ignoravam em silêncio); nada muda' {
    $r = Invoke-ConfigT @('8', '9', '10', '12', '0') { $Script:Estado.DestrutivoBloqueado = $true; $Script:Estado.ConfigDegradada = $true; $Script:AntesQ3 = ($Script:Config | ConvertTo-Json -Depth 4 -Compress) }
    $depois = ($Script:Config | ConvertTo-Json -Depth 4 -Compress)
    # 7.3.4 — contrato POR RELEASE (sem travas): os itens 8 e 9 saíram — digitá-los explica a remoção; 10 e 12 continuam "indisponível"
    $d734 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.4-sem-travas'
    $indisp = if ($d734) { @('10', '12') } else { @('8', '9', '10', '12') }
    $faltam = @($indisp | Where-Object { @(Find-RegistroConsole -Registros $r.Registros -Padrao ('^  Item {0} indisponível: configuração degradada' -f $_)).Count -ne 1 })
    if ($d734) { $faltam += @('8', '9' | Where-Object { @(Find-RegistroConsole -Registros $r.Registros -Padrao ('^  Item {0} removido na 7\.3\.4' -f $_)).Count -ne 1 }) }
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); mensagens = ($faltam.Count -eq 0); nadaMudou = ($depois -ceq $Script:AntesQ3) }) ('sem mensagem: {0}' -f ($faltam -join ',')) }
Test-Caso -Id 'Q4' -Tipo Reproducao 'Item 11 (destino do backup) recusa o que a carga do config.json recusa: raiz de volume, raiz de perfis, relativo e "C:pasta"; aceita caminho completo local e UNC' {
    $ruins = @()
    $rp = "$Script:RaizPerfis".TrimEnd('\')
    # 7.3.4 — contrato POR RELEASE (sem backup): o item 11 saiu; digitá-lo explica a remoção e o destino NUNCA muda
    if (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.4-sem-travas') {
        foreach ($d in @('C:\', 'D:\Backups\Perfis')) {
            $r = Invoke-ConfigT @('11', $d, '0')
            if ($r.Erro -or "$($Script:Config.DestinoBackup)" -or @(Find-RegistroConsole -Registros $r.Registros -Padrao '^  Item 11 removido na 7\.3\.4').Count -ne 1) { $ruins += "11 com '$d'" } }
        if ($ruins.Count) { Write-Host ('      ' + ($ruins -join ' | ')) -ForegroundColor Yellow }
        return ($ruins.Count -eq 0) }
    foreach ($d in @('C:\', $rp, 'backup', 'C:pasta')) {
        $r = Invoke-ConfigT @('11', $d, '0')
        if ($r.Erro -or "$($Script:Config.DestinoBackup)" -or @(Find-RegistroConsole -Registros $r.Registros -Padrao '^   Caminho inválido: ').Count -ne 1) { $ruins += "recusar '$d'" } }
    foreach ($d in @('D:\Backups\Perfis', '\\servidor\compartilhamento\perfis')) {
        $r = Invoke-ConfigT @('11', $d, '0')
        if ($r.Erro -or "$($Script:Config.DestinoBackup)" -cne $d) { $ruins += "aceitar '$d'" } }
    if ($ruins.Count) { Write-Host ('      ' + ($ruins -join ' | ')) -ForegroundColor Yellow }
    $ruins.Count -eq 0 }
Test-Caso -Id 'Q5' -Tipo Reproducao 'Item 6: DESLIGAR a simulação exige digitar SIM (resposta diferente a mantém ligada, com aviso); LIGAR continua imediato, sem pergunta extra' {
    $a = Invoke-ConfigT @('6', 'nao', '0') { $Script:Estado.Simulacao = $true }; $simA = $Script:Estado.Simulacao; $leitA = $a.Leituras
    $b = Invoke-ConfigT @('6', 'SIM', '0') { $Script:Estado.Simulacao = $true }; $simB = $Script:Estado.Simulacao
    $c = Invoke-ConfigT @('6', '0') { $Script:Estado.Simulacao = $false }; $simC = $Script:Estado.Simulacao; $leitC = $c.Leituras
    Test-TudoT ([ordered]@{ mantida = ($simA -eq $true) -and ($leitA -eq 3) -and (@(Find-RegistroConsole -Registros $a.Registros -Padrao '^  Simulação mantida LIGADA').Count -eq 1)
        desligada = ($simB -eq $false) -and (-not $b.Erro); ligada = ($simC -eq $true) -and ($leitC -eq 2) }) ('leituras: {0}/{1}' -f $leitA, $leitC) }
Test-Caso -Id 'Q6' -Tipo Reproducao 'Menu técnico sem elevação: 12 BLOQUEADA pela configuração não oferece UAC (nada executa; mensagem com PermitirAtualizacaoCertificadosUEFI); com a 12 permitida o UAC continua sendo oferecido' {
    $roda = { param([bool]$Permitir)
        Reset-CenarioT; $Script:Ambiente.Administrador = $false; $Script:Config.PermitirAtualizacaoCertificadosUEFI = $Permitir
        Set-RespostasT @('12', '0'); Set-OperadorT
        Set-Mock 'Confirm-ElevacaoOpcao' { param($Opcao, $Texto) Add-Chamada ('UAC:{0}' -f $Opcao); 'Recusou' }
        Set-Mock 'Invoke-ComProtecao' { param($Bloco, $Nome) Add-Chamada ('Executou:{0}' -f $Nome) }
        $Script:MsgsT = New-Object System.Collections.ArrayList
        Set-Mock 'Show-TelaPrincipal' { param($Mensagem) [void]$Script:MsgsT.Add("$Mensagem") }
        $erro = $null; try { $null = & { Show-MenuTecnico } 6> $null } catch { $erro = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
        [pscustomobject]@{ Erro = $erro; Uac = (Get-Chamadas 'UAC:*'); Exec = (Get-Chamadas 'Executou:*'); Msg = (@($Script:MsgsT) -join ' || ') } }
    $b = & $roda $false; $p = & $roda $true
    Test-TudoT ([ordered]@{ bloqueada = (-not $b.Erro) -and ($b.Uac -eq 0) -and ($b.Exec -eq 0) -and ($b.Msg -match 'Opção 12 bloqueada na configuração: PermitirAtualizacaoCertificadosUEFI=false')
        permitida = (-not $p.Erro) -and ($p.Uac -eq 1) -and ($p.Exec -eq 0) }) ('bloqueada: uac={0} exec={1} | permitida: uac={2}' -f $b.Uac, $b.Exec, $p.Uac) }
Test-Caso -Id 'Q7' -Tipo Reproducao 'Elevação: a simulação LIGADA na sessão passa para a janela elevada (-Simular) mesmo sem -Simular na linha de comando; desligada, não passa' {
    $roda = { param([bool]$Sim)
        Reset-CenarioT; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $Sim; $Script:ArgsElevT = $null
        $Script:Silencioso = $false; $Script:Elevado = $false; $Script:Simular = $false
        Set-Mock 'Start-Process' { [CmdletBinding()] param($FilePath, $ArgumentList, $Verb, [switch]$PassThru, [switch]$Wait) $Script:ArgsElevT = "$ArgumentList"; [pscustomobject]@{ ExitCode = 0 } }
        Use-Original 'Request-Elevacao'
        try { $null = Request-Elevacao } finally { $Script:Silencioso = $true; Reset-Mock 'Start-Process'; Reset-Mock 'Request-Elevacao' }
        "$Script:ArgsElevT" }
    $com = & $roda $true; $sem = & $roda $false
    Test-TudoT ([ordered]@{ ligada = ($com -match '(^|\s)-Simular(\s|$)'); desligada = ($sem -and $sem -notmatch '(^|\s)-Simular(\s|$)') }) ("com: $com | sem: $sem") }
Test-Caso -Id 'Q8' -Tipo Reproducao 'Auditoria (6) e Simulação (9): exceção fora das proteções por módulo NÃO deixa a sessão em simulação (estado anterior restaurado)' {
    Reset-CenarioT; $Script:Estado.Simulacao = $false
    Set-Mock 'Invoke-ComProtecao' { param($Bloco, $Nome) Add-Chamada ('Executou:{0}' -f $Nome) }
    Set-Mock 'Get-PerfisNoDisco' { throw 'falha simulada no inventário de perfis' }
    $e1 = $null; try { & { Start-Audit } 6> $null } catch { $e1 = $_.Exception.Message }
    $simAud = $Script:Estado.Simulacao
    Reset-CenarioT; $Script:Estado.Simulacao = $false
    Set-Mock 'Invoke-ComProtecao' { param($Bloco, $Nome) Add-Chamada ('Executou:{0}' -f $Nome) }
    Set-Mock 'Write-Titulo' { param([string]$Texto) if ($Texto -match 'RESULTADO DA SIMULAÇÃO') { throw 'falha simulada no resumo' } }
    $e2 = $null; try { & { Start-Simulation } 6> $null } catch { $e2 = $_.Exception.Message }
    $simSim = $Script:Estado.Simulacao
    Test-TudoT ([ordered]@{ lancou = ($e1 -match 'inventário') -and ($e2 -match 'resumo'); auditoria = ($simAud -eq $false); simulacao = ($simSim -eq $false) }) ('e1={0} e2={1} aud={2} sim={3}' -f $e1, $e2, $simAud, $simSim) }
Test-Caso -Id 'Q9' -Tipo Reproducao 'Antes do UAC de uma opção [ADM], o operador é avisado de que a janela elevada não recebe as alterações da opção 10 (só a simulação ligada)' {
    Reset-CenarioT; Set-RespostasT @('N'); Set-OperadorT
    $reg = @(); $erro = $null
    try { $reg = @(Get-RegistrosConsole -ManterSilencioso { $null = Confirm-ElevacaoOpcao -Opcao '11' -Texto 'Verificar e reparar o Windows' }) } catch { $erro = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    Test-TudoT ([ordered]@{ semErro = (-not $erro); aviso = (@(Find-RegistroConsole -Registros $reg -Padrao 'não passam para ela \(só a simulação ligada\)').Count -eq 1); semUac = ((Get-Chamadas 'Pergunta:*') -eq 1) }) $erro }
Test-Caso -Id 'Q10' -Tipo Contrato 'Opções que NÃO alteram nada continuam sem efeito: opção 7, menu redesenhado e telas de Configurações/políticas não gravam arquivo nem chamam Start-Process (sandbox sem violações)' {
    Reset-CenarioT
    foreach ($c in 'Start-Process', 'Set-ItemProperty', 'Start-ScheduledTask', 'Remove-Item', 'New-Item') { Set-Mock $c ([scriptblock]::Create("Add-Chamada 'Efeito:$c'")) }
    $null = Invoke-ConfigT @('1', '20', '0')
    Reset-CenarioT
    foreach ($c in 'Start-Process', 'Set-ItemProperty', 'Start-ScheduledTask', 'Remove-Item', 'New-Item') { Set-Mock $c ([scriptblock]::Create("Add-Chamada 'Efeito:$c'")) }
    $null = & { $l = New-Object System.Collections.ArrayList; Add-LinhasMenuPoliticas -Destino $l -Modelo (Get-ModeloPoliticasAtual) -Largura 80; $null = Get-TelaF 'TodosConformes' 80 30 } 6> $null
    ((Get-Chamadas 'Efeito:*') -eq 0) -and ((Get-Chamadas 'Gravou:*') -eq 0) }
}

Reset-TodosMocks
Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp
if ($Script:H.Falhou) { exit 1 }
exit 0
