#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.3.3 — "as alterações visuais pedidas não foram realizadas": decisão do usuário "Igual à
    imagem". Tela principal ENXUTA como a imagem de referência (menu numa coluna por seções, painéis de
    segurança e de políticas na opção 7, uma linha de estado) e fundo AZUL-MARINHO por padrão (tema Azul;
    com VT a cor DarkBlue vira #012456, também no Windows Terminal; cores originais devolvidas ao sair).
    Portátil: só fixturas, dublês e AST; nenhuma cor do console real é trocada.

.DESCRIPTION
    Grupos:
      V  paridade com a 7.3.2 (impressao-funcoes-v7.3.2.json): 452 funções; assinaturas iguais salvo as
         DUAS ampliações declaradas ("ASSINATURA:"); corpos alterados, funções novas e constantes EXATAMENTE
         os declarados para 7.3.3-tela-imagem; esquema com as mesmas 67 chaves e TemaCores com padrão Azul;
      L  linhagem (7.3.3 deriva da 7.3.2-ajustes-visuais, ZIP de origem com hash exato) e versão coerente;
      T  tela principal enxuta: o estilo da imagem (moldura de 64 "=", faixa, PC/usuário, linha de estado,
         seções "--- TÍTULO ---" na ordem aprovada, "[ 0] Sair" separado), sem os painéis; linha de estado
         fail-closed (OK só comprovado) e alertas só quando há alerta; identidade nunca omitida; larguras
         20–160 e alturas 14–50 sem linha maior que a janela e com 0–14 sempre (páginas quando não cabe);
         ordem de compactação (as linhas em branco entre seções são as últimas a sair); estado curto das
         opções; modo silencioso; o menu real redesenha sem consultar o Windows e pagina com "P";
      D  opção 7: painel de segurança, painel de políticas e TODAS as notas completas; rótulo da 7;
      A  tema Azul padrão: decisão pura (console clássico e Windows Terminal => azul-marinho por VT;
         terminal padrão do Windows => DarkBlue do esquema, regra da 7.3.2; fundo já azul => nada), pinta e
         devolve (cor da paleta original e OSC 104), mapa contra o azul-marinho, sequência exata, contrato do
         único ponto com escape (parser) e saída do menu na ordem.
    Tipos: Reproducao (falha na 7.3.2 — controle negativo), Positivo, Regressao, Contrato. Nada real é
    alterado: Read-Host, Clear-Host, as cores do console (Get-/Set-CoresConsole), a leitura da paleta e as
    gravações são dublês; dados fictícios. Set-CoresConsole e Read-PaletaConsole sem dublê são VIOLAÇÃO
    da sandbox (Tests\Harness.ps1).

.EXAMPLE
    .\Invoke-TestesRevisao733.ps1
    .\Invoke-TestesRevisao733.ps1 -ScriptPath ..\..\Manutencao-Windows-v7.3.2\Manutencao-Windows.ps1   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('V', 'L', 'T', 'D', 'A'),
    [switch]$Detalhado
)

$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Revisao733'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('V', 'L', 'T', 'D', 'A') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw733tela'
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
. (Join-Path $raizTestes 'TelaObjetos.ps1')
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
Write-Host ("Script: {0} | importação: {1} ({2} definições) | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $plano.Definicoes, $PSVersionTable.PSVersion) -ForegroundColor Gray

# Parâmetros da entrada lidos pelas funções (escopo da suíte, como na importação real)
$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false; $Modo = 'Interativo'
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $RelatorioHtml = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }
$raiz = Split-Path -Parent $ScriptPath
$Script:Tem733 = (Test-FuncaoExiste 'Format-TelaPrincipalEnxuta') -and (Test-FuncaoExiste 'Get-ModeloEstadoTela') -and (Test-FuncaoExiste 'Get-SequenciaPaletaConsole')
$Script:FxT = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxT[$f.Nome] = $f }
$Script:Rel733 = '7.3.3-tela-imagem'
# 7.3.4 — contrato POR RELEASE (pedido do usuário: o cabeçalho COMPLETO de antes volta à tela principal; exclusão sem travas):
# até a 7.3.3 vale o cabeçalho enxuto ("PC:"/"Usuário logado:", moldura de 64, privilégio na linha de estado, 5 e 13 só
# avaliação); a partir da 7.3.4-sem-travas, o completo da 7.3.1/7.3.2 e as opções 5/13 habilitadas (Test-ReleaseAtualDesde)
$Script:Desde734 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.4-sem-travas'
# 7.3.5 — cabeçalho da proposta visual (título e versão na mesma linha, sistema, conta e contexto em cinza, bloco "Segurança do sistema")
$Script:Desde735 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.5-cabecalho-proposta'
$Script:Navy733 = @(1, 36, 86)
# Paletas FICTÍCIAS (RGB) de consoles conhecidos: nada é lido do console real
function Copy-PaletaT { param([hashtable]$P) $c = @{}; foreach ($k in @($P.Keys)) { $c[$k] = @($P[$k]) }; return $c }
$Script:PalCampbellT = Copy-PaletaT $Script:PaletasConhecidas['Campbell'].Cores
$Script:PalPowerShellT = Copy-PaletaT $Script:PalCampbellT; $Script:PalPowerShellT['DarkMagenta'] = @(1, 36, 86)   # console do Windows PowerShell (#012456)

function Reset-CenarioT {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear()
    Set-EstadoFixtura -Fixtura $Script:FxT['TodosConformes']
    $Script:NaoPausar = $true; $Script:Silencioso = $true; $Script:PaginaTela = 0
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.TemaCores = $null
    $Script:FundoAzulAtivo = $null
    Set-Mock 'Start-Sleep' { param($Seconds, $Milliseconds) Add-Chamada 'Pausa' }
    Set-Mock 'Clear-Host' { Add-Chamada 'Limpou' }
    Set-Mock 'Set-Content' { Add-Chamada 'Gravou:Set-Content' }; Set-Mock 'Out-File' { Add-Chamada 'Gravou:Out-File' }
    Set-LarguraT 120 40
}
function Set-LarguraT { param([int]$L, [int]$A = 40)
    $Script:DimT = [pscustomobject]@{ Largura = $L; Altura = $A }
    Set-Mock 'Get-DimensoesConsole' { $Script:DimT } }
function Set-RespostasT { param([object[]]$R = @())
    $Script:FilaT = New-Object System.Collections.Queue; foreach ($x in @($R)) { $Script:FilaT.Enqueue($x) }
    $Script:LeiturasT = 0
    Set-Mock 'Read-Host' { param($Prompt) $Script:LeiturasT++; Add-Chamada ('Pergunta:{0}' -f $Prompt); if ($Script:LeiturasT -gt 40) { throw 'LACO: perguntas demais' }
        if ($Script:FilaT.Count) { return $Script:FilaT.Dequeue() }; return '0' } }
function Set-OperadorT { $Script:NaoPausar = $false; $Script:Silencioso = $false }
# Console SIMULADO (cores atuais, paleta efetiva, VT, terminal, saída). Set-CoresConsole só ANOTA e atualiza a paleta simulada.
function Set-ConsoleT { param([string]$Fundo = 'Black', [string]$Frente = 'Gray', [hashtable]$Paleta = $Script:PalCampbellT, [switch]$SemPaleta, [switch]$Redirecionada,
                              [bool]$Vt = $true, [string]$Terminal = '')
    $Script:ConsoleT = [pscustomobject]@{ Fundo = $Fundo; Frente = $Frente; Paleta = $(if ($Paleta) { Copy-PaletaT $Paleta } else { $null }); SemPaleta = [bool]$SemPaleta; Redirecionada = [bool]$Redirecionada; Vt = $Vt; Terminal = $Terminal }
    $Script:FundoAzulAtivo = $null
    Set-Mock 'Get-CoresConsole' { [pscustomobject]@{ Fundo = $Script:ConsoleT.Fundo; Frente = $Script:ConsoleT.Frente } }
    Set-Mock 'Set-CoresConsole' { param($Fundo, $Frente, $RgbAzul, [switch]$ReporAzul)
        Add-Chamada ('Cores:{0}/{1}{2}{3}' -f $Fundo, $Frente, $(if ($RgbAzul) { '+' + (@($RgbAzul) -join ',') } else { '' }), $(if ($ReporAzul) { '+repor' } else { '' }))
        $Script:ConsoleT.Fundo = "$Fundo"; $Script:ConsoleT.Frente = "$Frente"
        if ($RgbAzul -and $Script:ConsoleT.Paleta) { $Script:ConsoleT.Paleta['DarkBlue'] = @($RgbAzul) }
        $true }
    Set-Mock 'Read-PaletaConsole' { Add-Chamada 'Paleta'
        if ($Script:ConsoleT.SemPaleta) { return [pscustomobject]@{ Paleta = $null; Fundo = ''; Origem = 'dublê'; Vt = $Script:ConsoleT.Vt; Terminal = $Script:ConsoleT.Terminal } }
        [pscustomobject]@{ Paleta = (Copy-PaletaT $Script:ConsoleT.Paleta); Fundo = $Script:ConsoleT.Fundo; Origem = 'dublê'; Vt = $Script:ConsoleT.Vt; Terminal = $Script:ConsoleT.Terminal } }
    Set-Mock 'Test-SaidaRedirecionada' { $Script:ConsoleT.Redirecionada } }
function Test-TudoT { param([System.Collections.IDictionary]$Partes, [string]$Diag = '')
    $ruins = @($Partes.Keys | Where-Object { -not $Partes[$_] })
    if ($ruins.Count) { Write-Host ('      falhou: {0}{1}' -f ($ruins -join ', '), $(if ($Diag) { ' | ' + $Diag } else { '' })) -ForegroundColor Yellow }
    return ($ruins.Count -eq 0) }
# Tela principal ENXUTA de uma fixtura (os mesmos modelos de Show-TelaPrincipal)
function Get-TelaE { param([string]$Nome, [int]$L, [int]$A, [switch]$SemAdm, [string]$Mensagem = '', [switch]$SomenteMenu, [scriptblock]$Preparar = {})
    Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; if ($SemAdm) { $Script:Ambiente.Administrador = $false }; & $Preparar
    $cab = Get-ModeloCabecalhoAtual
    # 8.0.0+: como Show-TelaPrincipal, o estado leva o índice de saúde (o bloco "Saúde:" da linha de estado) — a tela real
    $saudeE = @{}; if ((Get-Command Get-ModeloEstadoTela).Parameters.ContainsKey('Saude')) { $saudeE.Saude = Get-ModeloSaudeAtual }
    $est = Get-ModeloEstadoTela -Painel (Get-ModeloPainelAtual) -Politicas (Get-ModeloPoliticasAtual) -Cabecalho $cab -Simulacao ([bool]$Script:Estado.Simulacao) -Administrador ([bool]$Script:Ambiente.Administrador) @saudeE
    Format-TelaPrincipalEnxuta -Cabecalho $cab -Menu (Get-ModeloMenuAtual) -Estado $est -Largura $L -Altura $A -Mensagem $Mensagem -SomenteMenu:$SomenteMenu }
# Tela pelo caminho REAL (Show-TelaPrincipal) com o tamanho simulado
function Get-TelaRealT { param([string]$Nome, [int]$L, [int]$A, [switch]$SemAdm)
    Reset-CenarioT; Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; if ($SemAdm) { $Script:Ambiente.Administrador = $false }; Set-LarguraT $L $A
    $Script:Silencioso = $false
    try { $null = & { Show-TelaPrincipal } 6> $null } finally { $Script:Silencioso = $true }
    $Script:UltimaTela }
function Get-EstadoBlocoT { param($Modelo, [string]$Rotulo) @(@($Modelo.Blocos) | Where-Object { $_.Rotulo -ceq $Rotulo })[0] }
$Script:OrdemAprovadaT = @(1, 2, 3, 4, 6, 7, 9, 8, 11, 12, 14, 5, 13, 10, 0)
$Script:SecoesT = @('--- LIMPEZA E MANUTENÇÃO ---', '--- DIAGNÓSTICO ---', '--- SISTEMA E SEGURANÇA ---', '--- PERFIS DE USUÁRIO ---', '--- CONFIGURAÇÃO ---')
# 7.3.6 — contrato POR RELEASE nos casos marcados "7.3.6+": o grupo "Rede e impressão" (15 Rede, 16 Impressão) entra antes de
# "Configuração" — na ordem aprovada e como 6ª seção —; até a 7.3.5 valem as listas acima (Test-ReleaseAtualDesde, do Harness)
$Script:Desde736 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.6-rede-impressao'
if ($Script:Desde736) {
    $Script:OrdemAprovadaT = @(1, 2, 3, 4, 6, 7, 9, 8, 11, 12, 14, 5, 13, 15, 16, 10, 0)
    $Script:SecoesT = @('--- LIMPEZA E MANUTENÇÃO ---', '--- DIAGNÓSTICO ---', '--- SISTEMA E SEGURANÇA ---', '--- PERFIS DE USUÁRIO ---', '--- REDE E IMPRESSÃO ---', '--- CONFIGURAÇÃO ---')
}
# 8.0.0 — contrato POR RELEASE nos casos marcados "8.0.0+": o grupo "Atendimento" (17 Análise de problemas, 18 Programas e
# inicialização, 19 Atendimento) entra depois de "Rede e impressão" e antes de "Configuração" — na ordem aprovada e como 7ª
# seção (Get-AcrescimosContrato, do Harness) —; com ele, a tela principal fica mais alta (MUDANÇA DE CONTRATO medida na revisão
# da rodada, Revisao800 M6): em 120 colunas a menor altura do nível 0 passa a 51 (título, três opções e a linha em branco a
# mais) e, em 80 colunas, a menor altura sem páginas passa a 28
$Script:Desde800 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte'
if ($Script:Desde800) {
    $Script:OrdemAprovadaT = @(1, 2, 3, 4, 6, 7, 9, 8, 11, 12, 14, 5, 13, 15, 16, 17, 18, 19, 10, 0)
    $Script:SecoesT = @('--- LIMPEZA E MANUTENÇÃO ---', '--- DIAGNÓSTICO ---', '--- SISTEMA E SEGURANÇA ---', '--- PERFIS DE USUÁRIO ---', '--- REDE E IMPRESSÃO ---', '--- ATENDIMENTO ---', '--- CONFIGURAÇÃO ---')
}
$Script:AltCompletaT = if ($Script:Desde800) { 51 } else { 50 }   # 120 colunas: tela completa (nível 0)
$Script:AltOitentaT = if ($Script:Desde800) { 28 } else { 25 }    # 80 colunas: as opções todas, sem moldura e sem páginas
$Script:OpcoesMenuT = @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath)   # 0–14 até a 7.3.5; 0–16 desde a 7.3.6 (Harness)

# =============================================================================
#  V — PARIDADE COM A 7.3.2
# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.3.2 (452 FUNÇÕES, ASSINATURAS, CONSTANTES, ESQUEMA) ===' -ForegroundColor Cyan
$Script:ImpressaoBase733 = [IO.File]::ReadAllText((Join-Path $raizTestes 'impressao-funcoes-v7.3.2.json')) | ConvertFrom-Json
function Get-HashTexto733T { param([string]$Texto)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n", "`n"))))).Replace('-', '') } finally { $sha.Dispose() } }
function Get-ImpressaoAtual733T {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $fn = [ordered]@{}; $assin = [ordered]@{}; $atrTextos = [ordered]@{}; $atr = [ordered]@{}
    foreach ($f in @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))) {
        $fn[$f.Name] = Get-HashTexto733T $f.Extent.Text
        $p = if ($f.Body.ParamBlock) { @($f.Body.ParamBlock.Parameters) } else { @($f.Parameters) }
        $assin[$f.Name] = Get-HashTexto733T ((@($p | ForEach-Object { $_.Extent.Text -replace '\s+', ' ' })) -join ' | ')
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
    foreach ($k in $atrTextos.Keys) { $atr[$k] = Get-HashTexto733T $atrTextos[$k] }
    [pscustomobject]@{ Funcoes = $fn; Assinaturas = $assin; Atribuicoes = $atr }
}
$Script:ImpressaoAtual733 = Get-ImpressaoAtual733T
$Script:Decl733 = $Script:AlteracoesDeclaradasPorVersao[$Script:Rel733]

Test-Caso -Id 'V1' -Tipo Contrato 'Todas as 452 funções da 7.3.2 continuam presentes; assinaturas IGUAIS, salvo exatamente as declaradas com "ASSINATURA:" (Get-DecisaoFundoAzul e Set-CoresConsole, parâmetros novos e opcionais)' {
    $base = $Script:ImpressaoBase733; $atual = $Script:ImpressaoAtual733
    if (-not $Script:Decl733) { return $false }
    $faltam = @($base.Funcoes.PSObject.Properties.Name | Where-Object { -not $atual.Funcoes.Contains($_) })
    $assin = @($base.Assinaturas.PSObject.Properties | Where-Object { $atual.Assinaturas.Contains($_.Name) -and $atual.Assinaturas[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name } | Sort-Object)
    $declAssin = @($Script:Decl733.Keys | Where-Object { "$($Script:Decl733[$_])" -cmatch '^ASSINATURA:' } | Sort-Object)
    $postAlt = Get-AlteracoesPosteriores -Versao $Script:Rel733
    $fora = @($assin | Where-Object { $declAssin -notcontains $_ -and -not $postAlt.Contains($_) })
    Test-TudoT ([ordered]@{ base452 = ($base.Total -eq 452) -and (@($base.Funcoes.PSObject.Properties).Count -eq 452); nenhumaFalta = ($faltam.Count -eq 0)
        assinaturasDeclaradas = ($fora.Count -eq 0) -and (@($declAssin | Where-Object { $assin -notcontains $_ }).Count -eq 0); duas = ((@($declAssin) -join ',') -ceq 'Get-DecisaoFundoAzul,Set-CoresConsole')
        aninhada = $atual.Funcoes.Contains('New-DefNavegador') }) ('faltam: {0} | assinaturas: {1}' -f ($faltam -join ','), ($assin -join ',')) }
Test-Caso -Id 'V2' -Tipo Contrato 'Corpos alterados e funções novas contra a 7.3.2 = EXATAMENTE os declarados para 7.3.3-tela-imagem (11 alteradas, 3 novas), cada um com motivo; 455 funções' {
    $base = $Script:ImpressaoBase733; $atual = $Script:ImpressaoAtual733
    $decl = $Script:Decl733; $novasDecl = $Script:FuncoesNovasPorVersao[$Script:Rel733]
    if (-not $decl -or -not $novasDecl) { return $false }
    $mudaram = @($base.Funcoes.PSObject.Properties | Where-Object { $atual.Funcoes.Contains($_.Name) -and $atual.Funcoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $novas = @($atual.Funcoes.Keys | Where-Object { -not $base.Funcoes.PSObject.Properties[$_] })
    $postAlt = Get-AlteracoesPosteriores -Versao $Script:Rel733; $postNovas = Get-FuncoesNovasPosteriores -Versao $Script:Rel733
    $ruins = @($mudaram | Where-Object { -not $decl.Contains($_) -and -not $postAlt.Contains($_) }) + @($decl.Keys | Where-Object { $mudaram -notcontains $_ -or -not "$($decl[$_])".Trim() }) +
             @($novas | Where-Object { -not $novasDecl.Contains($_) -and -not $postNovas.Contains($_) }) + @($novasDecl.Keys | Where-Object { $novas -notcontains $_ -or -not "$($novasDecl[$_])".Trim() })
    Test-TudoT ([ordered]@{ declaradas = ($ruins.Count -eq 0); onze = ($decl.Count -eq 11); tres = ($novasDecl.Count -eq 3)
        total455 = ($atual.Funcoes.Count -eq (455 + @($postNovas.Keys | Where-Object { $novas -contains $_ }).Count)) }) ('divergentes: {0}' -f ($ruins -join ',')) }
Test-Caso -Id 'V3' -Tipo Contrato 'Constantes de primeiro nível: nenhuma removida; alteradas/novas = exatamente as declaradas ($Script:Versao, $Script:Schema e $Script:FuncoesPurasTela)' {
    $base = $Script:ImpressaoBase733; $atual = $Script:ImpressaoAtual733
    $decl = $Script:AtribuicoesPorVersao[$Script:Rel733]; if (-not $decl) { return $false }
    $faltam = @($base.Atribuicoes.PSObject.Properties.Name | Where-Object { -not $atual.Atribuicoes.Contains($_) })
    $tocadas = @($base.Atribuicoes.PSObject.Properties | Where-Object { $atual.Atribuicoes.Contains($_.Name) -and $atual.Atribuicoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name }) +
               @($atual.Atribuicoes.Keys | Where-Object { -not $base.Atribuicoes.PSObject.Properties[$_] })
    $postAtr = Get-AtribuicoesPosteriores -Versao $Script:Rel733
    $ruins = @($tocadas | Where-Object { -not $decl.Contains($_) -and -not $postAtr.Contains($_) }) + @($decl.Keys | Where-Object { $tocadas -notcontains $_ -or -not "$($decl[$_])".Trim() })
    Test-TudoT ([ordered]@{ nenhumaFalta = ($faltam.Count -eq 0); exatas = ($ruins.Count -eq 0); tres = ($decl.Count -eq 3) }) ('faltam: {0} | divergentes: {1}' -f ($faltam -join ','), ($ruins -join ',')) }
Test-Caso -Id 'V4' -Tipo Contrato 'As três funções puras novas (Get-ModeloEstadoTela, Format-TelaPrincipalEnxuta, Get-SequenciaPaletaConsole) estão em $Script:FuncoesPurasTela e não têm I/O, host nem estado global (parser)' {
    if (-not $Script:Tem733) { return $false }
    $ast = Get-AstCodigo -Caminho $ScriptPath; $ruim = @()
    $perm = @($Script:FuncoesPurasTela) + @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'New-Object', 'Format-Bytes')
    foreach ($n in 'Get-ModeloEstadoTela', 'Format-TelaPrincipalEnxuta', 'Get-SequenciaPaletaConsole') {
        if (@($Script:FuncoesPurasTela) -notcontains $n) { $ruim += "$n(lista)"; continue }
        $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)
        if (-not $f) { $ruim += "$n(ausente)"; continue }
        $imp = @(Get-ImpurezasFuncao -Funcao $f -Permitidos $perm); if ($imp.Count) { $ruim += ('{0}: {1}' -f $n, ($imp -join '; ')) } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'V5' -Tipo Reproducao 'Esquema: as MESMAS 67 chaves e os mesmos valores de TemaCores; o PADRÃO passa a Azul (decisão do usuário) no esquema, no config.json e no config.schema.json (7.3.6+: 71 chaves — as 67 e, pelo nome, as quatro da Rede e Impressão)' {
    $tc = $Script:Schema.TemaCores
    $sch = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.schema.json')) | ConvertFrom-Json
    $cfg = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.json')) | ConvertFrom-Json
    # 7.3.6+: as chaves que os releases seguintes acrescentaram (Get-AcrescimosContrato, do Harness) entram pelo NOME; antes da 7.3.6, as 67
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath
    $chavesOkT = ($Script:Schema.Count -eq (67 + @($acrT.Chaves).Count)) -and (@(@($acrT.Chaves) | Where-Object { -not $Script:Schema.Contains($_) }).Count -eq 0)
    Test-TudoT ([ordered]@{ chaves = $chavesOkT; padrao = ("$($tc.Padrao)" -ceq 'Azul') -and ("$((Get-DefaultConfig).TemaCores)" -ceq 'Azul') -and ("$($cfg.TemaCores)" -ceq 'Azul')
        valores = ((@($tc.Valores) -join ',') -ceq 'Auto,Claro,Escuro,SemCores,Azul'); esquemaJson = ("$($sch.properties.TemaCores.default)" -ceq 'Azul') -and (@($sch.properties.TemaCores.enum) -ccontains 'Auto') }) ('padrão: {0}' -f $tc.Padrao) }
}

# =============================================================================
#  L — LINHAGEM E VERSÃO
# =============================================================================
if (Test-Grupo 'L') {
Write-Host ''; Write-Host '=== L — LINHAGEM E VERSÃO 7.3.3 ===' -ForegroundColor Cyan
Test-Caso -Id 'L1' -Tipo Contrato 'Linhagem: 7.3.3-tela-imagem (pai 7.3.2-ajustes-visuais) no manifesto; o atual é ele ou um descendente estrito; com a 7.3.3 atual, a origem é o ZIP da 7.3.2 com hash exato; descende da 7.3.1, da 7.3.0-refatoracao e da 7.12.0' {
    $m = Get-ManifestoLinhagem $raiz
    if (-not $m) { return $false }
    $no = @($m.Releases | Where-Object { $_.Id -ceq $Script:Rel733 }); $eh = ($m.Atual.Id -ceq $Script:Rel733)
    Test-TudoT ([ordered]@{
        no733 = ($no.Count -eq 1) -and ($no[0].Versao -ceq '7.3.3') -and ($no[0].Pai -ceq '7.3.2-ajustes-visuais')
        atual = $eh -or (Test-AncestralidadeRelease $m $m.Atual.Id $Script:Rel733 -Estrita)
        origem = ("$($m.OrigemAtual.Id)" -ceq "$($m.Atual.Pai)") -and $(if ($eh) { ("$($m.OrigemAtual.ZipSha256)" -ceq 'E4393DB3CEDA3F87FF46F53E65B941F5A141D67B9D8ECB371C825BC908E5FC67') -and ("$($m.OrigemAtual.Arquivo)" -ceq 'Manutencao-Windows-v7.3.2.zip') } else { "$($m.OrigemAtual.ZipSha256)" -cmatch '^[0-9A-F]{64}$' })
        descende = (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.2-ajustes-visuais' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.1-tela-referencia' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.0-refatoracao-7.12.0' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.12.0' -Estrita)
        historica = (-not (Test-AncestralidadeRelease $m '7.3.0-historica' '7.3.2-ajustes-visuais')) -and ($null -eq (Resolve-IdLinhagem $m '7.3.0')) }) }
Test-Caso -Id 'L2' -Tipo Contrato 'Versão do release atual (7.3.3 ou descendente) coerente: $Script:Versao, manifesto (ModuleVersion, ReleaseIdentity, ReleaseNotes -> CHANGELOG existente), .bat (2x), config.json, README e .NOTES' {
    $v = "$Script:Versao"; $ve = [regex]::Escape($v); $m = Get-ManifestoLinhagem $raiz
    $man = Import-PowerShellDataFile -LiteralPath (Join-Path $raiz 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1')
    $bat = [IO.File]::ReadAllText((Join-Path $raiz 'Manutencao-Windows.bat')); $cfg = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.json'))
    $ps1 = [IO.File]::ReadAllText($ScriptPath); $rd = @([IO.File]::ReadAllLines((Join-Path $raiz 'README.md')))[0]
    Test-TudoT ([ordered]@{ versao = [bool]$m -and ($v -ceq "$($m.Atual.Versao)") -and (($m.Atual.Id -ceq $Script:Rel733) -or (Test-AncestralidadeRelease $m $m.Atual.Id $Script:Rel733 -Estrita))
        modulo = ("$($man.ModuleVersion)" -ceq $v) -and [bool]$m -and ("$($man.PrivateData.PSData.ReleaseIdentity)" -ceq "$($m.Atual.Id)")
        notas = ("$($man.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $raiz ('CHANGELOG-v{0}.md' -f $v)))
        bat = ($bat -match "LAUNCHER\s+v$ve(\s|$)") -and ($bat -match "Unificada v$ve - launcher"); config = ($cfg -match "Unificada v$ve "); readme = ($rd -match "v$ve(\s|$)")
        notes = ($ps1 -match "Versão \.+:\s*$ve(\s|$)") }) }
}

# =============================================================================
#  T — TELA PRINCIPAL ENXUTA (IGUAL À IMAGEM)
# =============================================================================
if (Test-Grupo 'T') {
Write-Host ''; Write-Host '=== T — TELA PRINCIPAL ENXUTA, COMO A IMAGEM DE REFERÊNCIA ===' -ForegroundColor Cyan
Test-Caso -Id 'T1' -Tipo Reproducao 'Tela principal REAL (Show-TelaPrincipal) em 120x50: moldura de 64 "=" em ciano, faixa e versão, "PC:" e "Usuário logado:", linha de estado; SEM os painéis de segurança e de políticas; seções na ordem aprovada com linha em branco entre elas; opções na ordem da tela aprovada; "[ 0] Sair" separado (7.3.4+: cabeçalho COMPLETO de antes — moldura na largura, versão na linha do PC, "Conta (sessão e execução):", sem "Privilégio:" no estado; 7.3.6+: seis seções — "--- REDE E IMPRESSÃO ---" antes de "--- CONFIGURAÇÃO ---" — e 15 e 16 antes de 10 na ordem)' {
    $t = Get-TelaRealT 'TodosConformes' 120 $Script:AltCompletaT   # 8.0.0+: 120x51, a menor altura do nível 0 (exata)
    if (-not $t) { return $false }
    $ls = @($t.Linhas); $op = @(Get-OpcoesMenuTela -Linhas $ls | Sort-Object Linha)
    $iSec = @(foreach ($s in $Script:SecoesT) { Get-IndiceLinhaTela -Linhas $ls -Texto $s })
    $secOk = (@($iSec | Where-Object { $_ -lt 0 }).Count -eq 0) -and ((@($iSec) -join ',') -ceq (@($iSec | Sort-Object) -join ',')) -and
             (@(for ($k = 1; $k -lt $iSec.Count; $k++) { if (@(Get-SegmentosLinha $ls[$iSec[$k] - 1]).Count -ne 0) { $k } }).Count -eq 0) -and
             (@($Script:SecoesT | Where-Object { @(Find-SegmentoTela -Linhas $ls -Texto $_ -Cor 'Cyan').Count -ne 1 }).Count -eq 0)
    $o0 = @($op | Where-Object Numero -eq 0)
    # 7.3.4 — cabeçalho completo: moldura na largura, versão na linha do PC, conta da sessão/execução e o privilégio no cabeçalho
    $cab = if ($Script:Desde735) {
        [ordered]@{ moldura = (@(Find-SegmentoTela -Linhas $ls -Padrao '^={20,}$').Count -eq 0) -and (@(Find-SegmentoTela -Linhas @(, $ls[0]) -Texto 'Manutenção Windows' -Cor 'Cyan').Count -eq 1)
            faixa = (@(Find-SegmentoTela -Linhas @(, $ls[0]) -Padrao ('^v{0} · Interface técnica · Interativo$' -f [regex]::Escape("$Script:Versao")) -Cor 'DarkGray').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $ls -Padrao 'PAINEL TÉCNICO').Count -eq 0)
            pcUsuario = (@(Find-SegmentoTela -Linhas @(, $ls[1]) -Texto 'PC-EXEMPLO').Count -eq 1) -and (@(Find-SegmentoTela -Linhas @(, $ls[1]) -Texto 'Administrador').Count -eq 1) -and (Test-CampoTela $ls 'Conta (sessão e execução):' 'PC-EXEMPLO\tecnico')
            estado = (Test-CampoTela $ls 'Perfis:' 'exclusão habilitada') -and (Test-CampoTela $ls 'Simulação:' 'não') -and (@(Find-SegmentoTela -Linhas $ls -Padrao '^Segurança: ').Count -eq 0) -and (@(Find-SegmentoTela -Linhas $ls -Texto 'Segurança do sistema' -Cor 'Cyan').Count -eq 1) } }
    elseif ($Script:Desde734) {
        [ordered]@{ moldura = (@(Find-SegmentoTela -Linhas @($ls[0], $ls[2]) -Padrao '^={60,}$' -Cor 'Cyan').Count -eq 2)
            faixa = (@(Find-SegmentoTela -Linhas @(, $ls[1]) -Texto 'MANUTENÇÃO WINDOWS  |  PAINEL TÉCNICO' -Cor 'Cyan').Count -eq 1) -and (@(Find-SegmentoTela -Linhas @(, $ls[3]) -Padrao ('^v{0} · Interface técnica' -f [regex]::Escape("$Script:Versao"))).Count -eq 1)
            pcUsuario = (Test-CampoTela $ls 'PC:' 'PC-EXEMPLO') -and (@(Find-SegmentoTela -Linhas @(, $ls[3]) -Texto 'Administrador').Count -eq 1) -and (Test-CampoTela $ls 'Conta (sessão e execução):' 'PC-EXEMPLO\tecnico')
            estado = (Test-CampoTela $ls 'Segurança:' 'OK') -and (Test-CampoTela $ls 'Perfis:' 'exclusão habilitada') -and (Test-CampoTela $ls 'Simulação:' 'não') -and (@(Find-SegmentoTela -Linhas $ls -Padrao '^Privilégio:').Count -eq 0) } }
    else {
        [ordered]@{ moldura = (@(Find-SegmentoTela -Linhas @($ls[0], $ls[2]) -Padrao '^={64}$' -Cor 'Cyan').Count -eq 2)
            faixa = (@(Find-SegmentoTela -Linhas @(, $ls[1]) -Texto 'MANUTENÇÃO WINDOWS  |  PAINEL TÉCNICO' -Cor 'Cyan').Count -eq 1) -and (@(Find-SegmentoTela -Linhas @(, $ls[1]) -Texto ('v' + $Script:Versao)).Count -eq 1)
            pcUsuario = (Test-CampoTela $ls 'PC:' 'PC-EXEMPLO') -and (Test-CampoTela $ls 'Usuário logado:' 'PC-EXEMPLO\tecnico')
            estado = (Test-CampoTela $ls 'Segurança:' 'OK') -and (Test-CampoTela $ls 'Perfis:' 'só avaliação') -and (Test-CampoTela $ls 'Simulação:' 'não') -and (Test-CampoTela $ls 'Privilégio:' 'Administrador') } }
    Test-TudoT ([ordered]@{ layout = ("$($t.Layout)" -ceq 'Enxuta') -and ($t.Nivel -eq 0) -and (-not $t.Excede) -and ((-not $Script:Desde800) -or ((@($t.Linhas).Count + 1) -eq 51))
        moldura = $cab.moldura; faixa = $cab.faixa; pcUsuario = $cab.pcUsuario; estado = $cab.estado
        semPaineis = (@(Find-SegmentoTela -Linhas $ls -Padrao $(if ($Script:Desde735) { '(?i)--- SEGURANÇA|POLÍTICAS DE PERFIS|Local >180 dias|Última avaliação' } else { '(?i)SEGURANÇA DO DISPOSITIVO|POLÍTICAS DE PERFIS|Local >180 dias|Última avaliação' })).Count -eq 0)   # 7.3.5+: o bloco "Segurança do sistema" é o do cabeçalho; o painel completo e o de políticas continuam só na opção 7
        secoes = $secOk
        ordem = ((@($op | ForEach-Object Numero) -join ',') -ceq ($Script:OrdemAprovadaT -join ','))
        sair = ($o0.Count -eq 1) -and ($o0[0].Rotulo -ceq 'Sair') -and (@(Get-SegmentosLinha $ls[$o0[0].Linha - 1]).Count -eq 0) }) ('nível {0}, linhas {1}' -f $t.Nivel, $ls.Count) }
Test-Caso -Id 'T2' -Tipo Positivo 'Linha de estado FAIL-CLOSED (modelo puro): "Segurança: OK" SÓ com os três itens conformes numa consulta recente e completa; sem consulta, falha, antiga, incompleta, item em atenção/pendente/sem dado ou painel ausente => nunca OK, sempre com "(opção 7)"' {
    if (-not $Script:Tem733) { return $false }
    $seg = { param([string]$Nome) Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; Get-EstadoBlocoT (Get-ModeloEstadoTela -Painel (Get-ModeloPainelAtual)) 'Segurança:' }
    $ok = & $seg 'TodosConformes'; $sem = & $seg 'CacheAusente'; $ant = & $seg 'CacheAntigo'; $fa = & $seg 'FalhaAtualizacao'; $sb = & $seg 'SecureBootDesativado'
    $uefi = & $seg 'UefiAguardandoReinicio'; $neg = & $seg 'AcessoNegado'
    $nulo = Get-EstadoBlocoT (Get-ModeloEstadoTela -Painel $null) 'Segurança:'
    Set-EstadoFixtura -Fixtura $Script:FxT['TodosConformes']; $p2 = Get-ModeloPainelAtual; $p2.Itens = @($p2.Itens | Select-Object -First 2)
    $dois = Get-EstadoBlocoT (Get-ModeloEstadoTela -Painel $p2) 'Segurança:'
    $naoOk = @($sem, $ant, $fa, $sb, $uefi, $neg, $nulo, $dois)
    Test-TudoT ([ordered]@{ ok = ($ok.Valor -ceq 'OK') -and ($ok.Nivel -ceq 'Conforme')
        nuncaOk = (@($naoOk | Where-Object { -not $_ -or $_.Valor -ceq 'OK' -or $_.Nivel -ceq 'Conforme' -or $_.Valor -notmatch '\(opção 7\)$' }).Count -eq 0)
        semConsulta = ($sem.Valor -ceq 'não consultada (opção 7)') -and ($nulo.Valor -ceq 'não consultada (opção 7)')
        antiga = ($ant.Valor -cmatch 'consulta ANTIGA'); falha = ($fa.Valor -cmatch 'atualização FALHOU')
        itens = ($sb.Valor -cmatch '^ATENÇÃO em Secure Boot') -and ($uefi.Valor -cmatch 'ATENÇÃO em certificados UEFI') -and ($dois.Valor -cmatch 'não confirmada') }) ('sb={0} | uefi={1} | neg={2}' -f $sb.Valor, $uefi.Valor, $neg.Valor) }
Test-Caso -Id 'T3' -Tipo Positivo 'Alertas na linha de estado SÓ quando há alerta: consulta AD indisponível, disco com pouco espaço, relatório sem destino, simulação ligada, sessão sem elevação ("[ADM] = requer administrador") e configuração inválida; sem alerta, nenhum desses blocos' {
    if (-not $Script:Tem733) { return $false }
    $limpo = @((Get-TelaE 'TodosConformes' 120 50).Linhas)
    $ad = @((Get-TelaE 'AdIndisponivel' 120 50).Linhas)
    $sim = @((Get-TelaE 'ModoSimulacao' 120 50).Linhas)
    $adm = @((Get-TelaE 'TodosConformes' 120 50 -SemAdm).Linhas)
    $deg = @((Get-TelaE 'TodosConformes' 120 50 -Preparar { $Script:Estado.ConfigDegradada = $true }).Linhas)
    $rel = @((Get-TelaE 'TodosConformes' 120 50 -Preparar { $Script:Config.GerarRelatorioHtml = $true; $Script:Estado.LogFile = '' }).Linhas)
    Set-EstadoFixtura -Fixtura $Script:FxT['TodosConformes']; $pd = Get-ModeloPainelAtual
    $pd.Complementares = @([pscustomobject]@{ Chave = 'Disco'; Rotulo = 'Disco C:'; Nivel = 'Atencao'; Marcador = '[AVISO]'; Texto = '9,0 GB livres (4%) — pouco espaço'; Complementar = $true })
    $disco = Get-EstadoBlocoT (Get-ModeloEstadoTela -Painel $pd) 'Disco C:'
    $discoLimpo = if ($Script:Desde735) { (@(Find-SegmentoTela -Linhas $limpo -Padrao '^Disco C:').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $limpo -Padrao '^Disco C: $').Count -eq 0) } else { @(Find-SegmentoTela -Linhas $limpo -Padrao '^Disco C:').Count -eq 0 }   # 7.3.5+: o item "Disco C:" do bloco; nenhum bloco "Disco C: " na linha de estado
    Test-TudoT ([ordered]@{ limpo = (@(Find-SegmentoTela -Linhas $limpo -Padrao '^(Consulta AD:|Relatório final:|\[ADM\])').Count -eq 0) -and $discoLimpo -and (@(Find-SegmentoTela -Linhas $limpo -Padrao '^\[AVISO\]').Count -eq 0)
        consultaAD = (Test-CampoTela $ad 'Consulta AD:' 'indisponível')
        simulacao = (@(Find-SegmentoTela -Linhas $sim -Texto 'SIM — nada é alterado' -Cor 'Yellow').Count -eq 1)
        semElevacao = (@(Find-SegmentoTela -Linhas $adm -Texto 'Sem elevação' -Cor 'Yellow').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $adm -Texto '[ADM] = requer administrador' -Cor 'Yellow').Count -eq 1)
        degradada = (@(Find-SegmentoTela -Linhas $deg -Padrao '^\[AVISO\] Configuração inválida').Count -eq 1)
        relatorio = (Test-CampoTela $rel 'Relatório final:' 'HTML ao sair · destino indisponível')
        disco = [bool]$disco -and ($disco.Valor -cmatch 'pouco espaço') -and ($disco.Nivel -ceq 'Atencao') }) }
Test-Caso -Id 'T4' -Tipo Regressao 'Identidade nunca omitida nem cortada: mesma conta = "Usuário logado:"; contas diferentes e sessão 0 com os rótulos inequívocos; contas longas (CJK) inteiras em pedaços de 20 a 160 colunas (7.3.4+: mesma conta = "Conta (sessão e execução):")' {
    if (-not $Script:Tem733) { return $false }
    $mesma = @((Get-TelaE 'TodosConformes' 120 50).Linhas); $outra = @((Get-TelaE 'ExecucaoOutraConta' 120 50).Linhas); $sis = @((Get-TelaE 'SessaoSistema' 120 50).Linhas)
    $longaOk = $true
    $idL = (Get-ModeloIdentidade -Identidade $Script:FxT['IdentidadeLonga'].Identidade -Administrador $false)
    foreach ($w in 20, 30, 40, 60, 80, 120, 160) {
        $ls = @((Get-TelaE 'IdentidadeLonga' $w 50).Linhas)
        foreach ($i in @($idL)) { if (-not (Test-TextoEmPedacos -Linhas $ls -Texto "$($i.Valor)")) { $longaOk = $false; Write-Host ("      {0} col.: conta '{1}' não está inteira" -f $w, $i.Valor) -ForegroundColor Yellow } }
        if (@($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) }).Count) { $longaOk = $false } }
    # 7.3.4 — no cabeçalho completo, a mesma conta é "Conta (sessão e execução):" (o "Usuário logado:" era do cabeçalho enxuto da 7.3.3)
    $rotMesma = if ($Script:Desde734) { 'Conta (sessão e execução):' } else { 'Usuário logado:' }
    Test-TudoT ([ordered]@{ mesma = (Test-CampoTela $mesma $rotMesma 'PC-EXEMPLO\tecnico') -and (@(Find-SegmentoTela -Linhas $mesma -Padrao '^Conta (da sessão|de execução)').Count -eq 0)
        outra = (@(Find-SegmentoTela -Linhas $outra -Padrao '^Conta da sessão:').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $outra -Padrao '^Conta de execução:').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $outra -Padrao '^Usuário logado:').Count -eq 0)
        sessao0 = (@(Find-SegmentoTela -Linhas $sis -Padrao '^(Sessão interativa:|Conta de execução:)').Count -ge 1)
        longas = $longaOk }) }
Test-Caso -Id 'T5' -Tipo Contrato 'Larguras 20–160 x alturas 14–50 (oito fixturas, com e sem elevação): nenhuma linha passa da janela; opções 0–14 sempre — 7.3.6+: 0–16 — (nas páginas quando não cabe, cada página cabe); "SEM BACKUP" e "próximo início" nunca partidos; identidade presente' {
    if (-not $Script:Tem733) { return $false }
    $ruim = @()
    foreach ($n in 'TodosConformes', 'AdIndisponivel', 'ModoSimulacao', 'ExecucaoOutraConta', 'IdentidadeLonga', 'AcessoNegado', 'SessaoSistema', 'CacheAntigo') { foreach ($w in 20, 30, 40, 60, 80, 120, 160) { foreach ($a in 14, 25, 50) { foreach ($sa in $false, $true) {
        $t = Get-TelaE $n $w $a -SemAdm:$sa; $ls = @($t.Linhas)
        $pags = @(if (@($t.Paginas).Count -gt 1) { @($t.Paginas) } else { , @($ls) })
        $op = @(foreach ($pg in $pags) { Get-OpcoesMenuTela -Linhas @($pg) }); $num = @($op | ForEach-Object Numero | Sort-Object -Unique)
        $largas = @($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) }).Count + @(foreach ($pg in $pags) { @($pg) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) } }).Count
        $cabe = if (@($t.Paginas).Count -gt 1) { @($pags | Where-Object { (@($_).Count + 1) -gt $a }).Count -eq 0 } else { ($ls.Count + 1) -le $a -or $t.Excede }
        $ops = ((@($num) -join ',') -ceq ($Script:OpcoesMenuT -join ','))   # 7.3.6+: 0–16 (Get-OpcoesMenuContrato)
        $sb = (@(Find-SegmentoTela -Linhas $ls -Padrao 'SEM BACKUP').Count -ge 1) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '(^|\s)SEM$|^BACKUP').Count -eq 0)
        $pi = (@(Find-SegmentoTela -Linhas $ls -Padrao 'próximo início').Count -eq 1)
        # 7.3.4 — o cabeçalho completo usa "Conta (sessão e execução):", que em janelas estreitas quebra ("Conta (sessão e" / "execução):")
        $id = (@(Find-SegmentoTela -Linhas $ls -Padrao '^(Usuário logado:|Conta da sessão:|Conta de execução:|Sessão interativa:|Conta \(sessão e execução\):)').Count -ge 1) -or ($w -lt 40)
        $idPedacos = (@(Find-SegmentoTela -Linhas $ls -Padrao '(Usuário logado|Conta da sessão|Conta de execução|Sessão interativa|Conta \(sessão)').Count -ge 1)
        if ($largas -or -not $cabe -or -not $ops -or -not $sb -or -not $pi -or -not ($id -or $idPedacos)) { $ruim += ('{0} {1}x{2}{3}: largas {4} cabe {5} ops {6} sb {7} pi {8} id {9}' -f $n, $w, $a, $(if ($sa) { ' sem adm' } else { '' }), $largas, $cabe, $ops, $sb, $pi, ($id -or $idPedacos)) } } } } }
    if ($ruim.Count) { Write-Host ('      ' + (($ruim | Select-Object -First 4) -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'T6' -Tipo Positivo 'Ordem de compactação: 120x50 completa (nível 0); 120x30 com e sem elevação mantém a moldura e as linhas em branco ENTRE as seções (nível 3); 80x25 sem moldura mas com as 15 opções; 80x14 em páginas com o cabeçalho, a linha de estado e "Página n/N" em cada uma (7.3.4+: cabeçalho completo — 120x30 no nível 4, com a moldura; páginas com o cabeçalho numa linha; 7.3.6+: 120x30 no nível 6 — sem a dica e os separadores do bloco, cabeçalho e os 5 itens inteiros —; 120x50 com as seis seções; 80x25 com as 17 opções)' {
    if (-not $Script:Tem733) { return $false }
    $brancasEntre = { param($ls) $i = @(foreach ($s in $Script:SecoesT) { Get-IndiceLinhaTela -Linhas $ls -Texto $s }); @(for ($k = 1; $k -lt $i.Count; $k++) { if ($i[$k] -gt 0 -and @(Get-SegmentosLinha $ls[$i[$k] - 1]).Count -eq 0) { $k } }).Count }
    $a = Get-TelaE 'TodosConformes' 120 $Script:AltCompletaT; $b = Get-TelaE 'TodosConformes' 120 30; $c = Get-TelaE 'TodosConformes' 120 30 -SemAdm; $d = Get-TelaE 'TodosConformes' 80 $Script:AltOitentaT; $e = Get-TelaE 'ModoSimulacao' 80 14
    $pe = @($e.Paginas)
    if ($Script:Desde735) {
        # 7.3.5 — cabeçalho da proposta com o bloco de 5 itens: em 120x30 saem os títulos de seção do menu (nível 4) e o bloco fica INTEIRO;
        # em 80x14 cada página repete o cabeçalho numa linha (com a versão), o bloco numa linha e "Página n/N"
        $fixos = @($pe | Where-Object { (@(Find-SegmentoTela -Linhas @($_) -Padrao ([regex]::Escape('v' + "$Script:Versao"))).Count -eq 0) -or (@(Find-SegmentoTela -Linhas @($_) -Padrao '^Segurança do').Count -eq 0) -or (@(Find-SegmentoTela -Linhas @($_) -Padrao 'Página \d+/\d+').Count -eq 0) })
        $cinco = { param($T) @(foreach ($r in 'TPM 2.0', 'Secure Boot', 'Certificados UEFI', 'Disco C:', 'Data e hora') { @(Find-SegmentoTela -Linhas @($T.Linhas) -Padrao ('^' + [regex]::Escape($r))).Count }) -join ',' }
        # 7.3.6+: com 15 e 16 (duas linhas a mais no menu) a escada sobe e 120x30 fica no nível 6 — saem a dica e os separadores do
        # bloco; cabeçalho e os 5 itens ficam INTEIROS (medido; decisão do usuário de 04/12: manter a escada) —; na 7.3.5, nível 4
        # 8.0.0+: com 17, 18 e 19 (três linhas a mais no menu) 120x30 vai ao nível 8 — ficam TPM 2.0, Secure Boot e Certificados
        # UEFI; Disco C: e Data e hora seguem na opção 7 (medido; a escada da decisão de 04/12 mantida). Os cinco itens INTEIROS
        # voltam em 120x32, a menor altura do nível 6 (conferida exata abaixo, em medido800)
        $nivel30T = if ($Script:Desde800) { 8 } elseif ($Script:Desde736) { 6 } else { 4 }
        $cinco30T = if ($Script:Desde800) { '1,1,1,0,0' } else { '1,1,1,1,1' }
        $trinta = ($b.Nivel -eq $nivel30T) -and ((& $cinco $b) -ceq $cinco30T) -and ((@($b.Linhas).Count + 1) -le 30)
        $trintaSemAdm = ($c.Nivel -eq $nivel30T) -and ((& $cinco $c) -ceq $cinco30T) -and ((@($c.Linhas).Count + 1) -le 30) }
    elseif ($Script:Desde734) {
        # 7.3.4 — o cabeçalho completo é mais alto: em 120x30 saem também as linhas em branco ENTRE as seções (nível 4), a moldura
        # fica; em 80x14 cada página repete o cabeçalho numa linha (com a versão), a linha de estado e "Página n/N"
        $fixos = @($pe | Where-Object { (@(Find-SegmentoTela -Linhas @($_) -Padrao ([regex]::Escape('v' + "$Script:Versao"))).Count -eq 0) -or (@(Find-SegmentoTela -Linhas @($_) -Padrao '^Segurança:').Count -eq 0) -or (@(Find-SegmentoTela -Linhas @($_) -Padrao 'Página \d+/\d+').Count -eq 0) })
        $trinta = ($b.Nivel -eq 4) -and (@(Find-SegmentoTela -Linhas @($b.Linhas) -Padrao '^={60,}$').Count -eq 2) -and ((@($b.Linhas).Count + 1) -le 30)
        $trintaSemAdm = ($c.Nivel -eq 4) -and ((@($c.Linhas).Count + 1) -le 30) }
    else {
        $fixos = @($pe | Where-Object { (@(Find-SegmentoTela -Linhas @($_) -Padrao '^PC:').Count -eq 0) -or (@(Find-SegmentoTela -Linhas @($_) -Padrao '^Segurança:').Count -eq 0) -or (@(Find-SegmentoTela -Linhas @($_) -Padrao 'Página \d+/\d+').Count -eq 0) })
        $trinta = ($b.Nivel -eq 3) -and ((& $brancasEntre @($b.Linhas)) -eq 4) -and (@(Find-SegmentoTela -Linhas @($b.Linhas) -Padrao '^={64}$').Count -eq 2) -and ((@($b.Linhas).Count + 1) -le 30)
        $trintaSemAdm = ($c.Nivel -eq 3) -and ((& $brancasEntre @($c.Linhas)) -eq 4) -and ((@($c.Linhas).Count + 1) -le 30) }
    $medido800 = $true
    if ($Script:Desde800) {
        # 8.0.0+ — MUDANÇA DE CONTRATO medida, exata nas fronteiras da escada: 120x51 é a menor altura do nível 0 e 120x50 fica no
        # nível 1; 120x32 é a menor do nível 6, com os cinco itens INTEIROS, com e sem elevação; 80x28 é a menor altura sem páginas em
        # 80 colunas (nível 9) e, em 80x27, a tela é PAGINADA — cada página com o prompt cabe e as páginas trazem as opções 0–19
        $a50 = Get-TelaE 'TodosConformes' 120 50; $b32 = Get-TelaE 'TodosConformes' 120 32; $c32 = Get-TelaE 'TodosConformes' 120 32 -SemAdm
        $d27 = Get-TelaE 'TodosConformes' 80 27; $pg27 = @($d27.Paginas)
        $nums27 = @(foreach ($pg in $pg27) { @(Get-OpcoesMenuTela -Linhas @($pg)) | ForEach-Object { [int]"$($_.Numero)" } })
        $medido800 = ((@($a.Linhas).Count + 1) -eq 51) -and ("$($a50.Nivel)" -eq '1') -and
                     ("$($b32.Nivel)" -eq '6') -and ((@($b32.Linhas).Count + 1) -eq 32) -and ((& $cinco $b32) -ceq '1,1,1,1,1') -and ("$($c32.Nivel)" -eq '6') -and ((& $cinco $c32) -ceq '1,1,1,1,1') -and
                     ("$($d.Nivel)" -eq '9') -and ((@($d.Linhas).Count + 1) -eq 28) -and [bool]$d27.Excede -and ($pg27.Count -ge 2) -and (@($pg27 | Where-Object { (@($_).Count + 1) -gt 27 }).Count -eq 0) -and
                     ((@($nums27 | Sort-Object -Unique) -join ',') -ceq ($Script:OpcoesMenuT -join ','))
    }
    Test-TudoT ([ordered]@{ completa = ($a.Nivel -eq 0) -and ((& $brancasEntre @($a.Linhas)) -eq ($Script:SecoesT.Count - 1))   # 4 entre 5 seções; 7.3.6+: 5 entre 6
        trinta = $trinta
        trintaSemAdm = $trintaSemAdm
        oitenta = ($d.Nivel -ge 5) -and (@(Find-SegmentoTela -Linhas @($d.Linhas) -Padrao '^=+$').Count -eq 0) -and (@(Get-OpcoesMenuTela -Linhas @($d.Linhas)).Count -eq $Script:OpcoesMenuT.Count) -and ((@($d.Linhas).Count + 1) -le $Script:AltOitentaT)
        paginas = $e.Excede -and ($pe.Count -ge 2) -and ($fixos.Count -eq 0); medido800 = $medido800 }) ('níveis: {0}/{1}/{2}/{3}; páginas {4}' -f $a.Nivel, $b.Nivel, $c.Nivel, $d.Nivel, $pe.Count) }
Test-Caso -Id 'T7' -Tipo Reproducao 'Estado curto da opção entre parênteses, na cor do estado (motivo completo na opção 7): 12 "(bloqueada)", 5 e 13 "(só avaliação)", simulação "(simulada)", "(HABILITADA)"; sem elevação "[ADM]" só nas opções que exigem administrador e sem "(…)" de acesso (7.3.4+: 5 e 13 "(HABILITADA)"; "(só avaliação)" com a trava destrutiva da execução)' {
    if (-not $Script:Tem733) { return $false }
    $estado = { param($ls, [int]$N) $o = @(Get-OpcoesMenuTela -Linhas $ls | Where-Object Numero -eq $N)[0]; if (-not $o) { return @() }; @(Get-TextosSegmentosUteis $ls[$o.Linha] | Select-Object -Skip 2) }
    $a = @((Get-TelaE 'TodosConformes' 120 50).Linhas)
    $s = @((Get-TelaE 'TodosConformes' 120 50 -Preparar { $Script:Config.PermitirAtualizacaoCertificadosUEFI = $true; $Script:Estado.Simulacao = $true }).Linhas)
    $n = @((Get-TelaE 'TodosConformes' 120 50 -SemAdm).Linhas)
    $nota = [pscustomobject]@{ Marcador = '[HABILITADA]'; Nivel = 'Atencao'; Texto = 'x'; TextoCurto = 'x'; TextoMinimo = 'x' }
    $m = [pscustomobject]@{ Grupos = @([pscustomobject]@{ Titulo = 'Perfis de usuário'; Itens = @([pscustomobject]@{ Numero = '13'; Texto = 'Perfis SEM BACKUP — seleção'; RequerAdm = $true; Nota = $nota }) }); SemAdm = $false; Legenda = $null }
    Set-EstadoFixtura -Fixtura $Script:FxT['TodosConformes']
    $h = @((Format-TelaPrincipalEnxuta -Cabecalho (Get-ModeloCabecalhoAtual) -Menu $m -Largura 100 -Altura 40).Linhas)
    $comAdm = @(foreach ($k in 8, 11, 12, 14, 5, 13) { (& $estado $n $k) -ccontains '[ADM]' }); $semAdmTag = @(foreach ($k in 1, 2, 3, 4, 6, 7, 9, 10, 0) { (& $estado $n $k) -ccontains '[ADM]' })
    # 7.3.4 — sem travas as opções 5 e 13 nascem "(HABILITADA)"; "(só avaliação)" vem da trava destrutiva da execução
    $soAval = if ($Script:Desde734) {
        $tv = @((Get-TelaE 'TodosConformes' 120 50 -Preparar { $Script:Estado.DestrutivoBloqueado = $true }).Linhas); $Script:Estado.DestrutivoBloqueado = $false
        ((@(& $estado $a 5) -join '|') -ceq '(HABILITADA)') -and ((@(& $estado $a 13) -join '|') -ceq '(HABILITADA)') -and ((@(& $estado $tv 5) -join '|') -ceq '(só avaliação)') -and ((@(& $estado $tv 13) -join '|') -ceq '(só avaliação)') }
    else { ((@(& $estado $a 5) -join '|') -ceq '(só avaliação)') -and ((@(& $estado $a 13) -join '|') -ceq '(só avaliação)') }
    Test-TudoT ([ordered]@{ bloqueada = ((@(& $estado $a 12) -join '|') -ceq '(bloqueada)') -and (@(Find-SegmentoTela -Linhas $a -Texto '(bloqueada)' -Cor 'Yellow').Count -eq 1)
        soAvaliacao = $soAval
        simulada = ((@(& $estado $s 12) -join '|') -ceq '(simulada)')
        habilitada = (@(Find-SegmentoTela -Linhas $h -Texto '(HABILITADA)' -Cor 'Yellow').Count -eq 1)
        adm = (@($comAdm | Where-Object { -not $_ }).Count -eq 0) -and (@($semAdmTag | Where-Object { $_ }).Count -eq 0) -and ((@(& $estado $n 13) -join '|') -ceq '[ADM]') -and ((@(& $estado $n 12) -join '|') -ceq '[ADM]|(bloqueada)')
        semMarcadorAntigo = (@(Find-SegmentoTela -Linhas $a -Padrao '^\[(BLOQUEADO|SÓ AVALIAÇÃO|SEM ACESSO)\]').Count -eq 0) }) ('12: {0} | 13 sem adm: {1}' -f (@(& $estado $a 12) -join '|'), (@(& $estado $n 13) -join '|')) }
Test-Caso -Id 'T8' -Tipo Regressao 'Modo silencioso: só o menu (sem moldura, faixa, identidade nem linha de estado); opções 0–14 (7.3.6+: 0–16) com o rótulo da 13; sem elevação, a legenda [ADM] completa numa linha' {
    if (-not $Script:Tem733) { return $false }
    $t = Get-TelaE 'TodosConformes' 100 40 -SomenteMenu -SemAdm; $ls = @($t.Linhas)
    Test-TudoT ([ordered]@{ soMenu = (@(Find-SegmentoTela -Linhas $ls -Padrao '^(=+|MANUTENÇÃO WINDOWS|PC:|Usuário logado:|Segurança:|Perfis:|Privilégio:)').Count -eq 0)
        opcoes = ((@(Get-OpcoesMenuTela -Linhas $ls | ForEach-Object Numero | Sort-Object) -join ',') -ceq ($Script:OpcoesMenuT -join ',')) -and (@(Get-OpcoesMenuTela -Linhas $ls | Where-Object { $_.Numero -eq 13 -and $_.Rotulo -ceq 'Perfis SEM BACKUP — seleção' }).Count -eq 1)
        legenda = (@(Find-SegmentoTela -Linhas $ls -Texto '[ADM] requer administrador — esta sessão está sem elevação' -Cor 'Yellow').Count -eq 1) }) }
Test-Caso -Id 'T9' -Tipo Regressao 'Menu técnico REAL: 5 redesenhos sem NENHUMA consulta ao Windows, a linha de estado em todos, opção inválida na tela seguinte; em 80x14 "P" mostra a página 2 sem despachar opção' {
    if (-not $Script:Tem733) { return $false }
    $roda = { param([int]$L, [int]$A, [object[]]$Resp)
        Reset-CenarioT; Set-LarguraT $L $A
        $Script:TelasT = New-Object System.Collections.ArrayList
        Set-Mock 'Write-LinhasTela' { param($Linhas) [void]$Script:TelasT.Add(@($Linhas)) }
        foreach ($c in 'Test-TPM', 'Test-SecureBoot', 'Get-InventarioCertificadosUEFI', 'Get-CimInstance', 'Update-IdentidadeSessao', 'Update-EnderecosAmbiente', 'Start-SystemDiagnostics') { Set-Mock $c ([scriptblock]::Create("Add-Chamada 'Coleta:$c'")) }
        Set-RespostasT $Resp; Set-OperadorT
        $erro = $null; try { $null = & { Show-MenuTecnico } 6> $null } catch { $erro = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
        [pscustomobject]@{ Erro = $erro; Telas = @($Script:TelasT); Coletas = (Get-Chamadas 'Coleta:*') } }
    $r = & $roda 100 40 @('', 'x', '99', '', '0')
    $comEstado = if ($Script:Desde735) { @($r.Telas | Where-Object { (@(Find-SegmentoTela -Linhas @($_) -Texto 'Segurança do sistema').Count -eq 1) -and (@(Find-SegmentoTela -Linhas @($_) -Texto 'Segurança:').Count -eq 0) }).Count } else { @($r.Telas | Where-Object { @(Find-SegmentoTela -Linhas @($_) -Texto 'Segurança:').Count -eq 1 }).Count }   # 7.3.5+: o bloco do cabeçalho
    $inval = @($r.Telas | Where-Object { @(Find-SegmentoTela -Linhas @($_) -Padrao "^Opção inválida: 'x'").Count -eq 1 }).Count
    $p = & $roda 80 14 @('P', '0')
    $pg = @($p.Telas | ForEach-Object { $x = @(Find-SegmentoTela -Linhas @($_) -Padrao 'Página \d+/\d+'); if ($x.Count) { ($x[0].T -replace '^.*Página (\d+)/.*$', '$1') } })
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro) -and (-not $p.Erro); cinco = (@($r.Telas).Count -eq 5) -and ($comEstado -eq 5); semConsulta = ($r.Coletas -eq 0) -and ($p.Coletas -eq 0)
        invalida = ($inval -eq 1); enxuta = ("$($Script:UltimaTela.Layout)" -ceq 'Enxuta'); pagina2 = ((@($pg) -join ',') -ceq '1,2') }) ('telas {0}, com estado {1}, páginas [{2}], erro {3}{4}' -f @($r.Telas).Count, $comEstado, (@($pg) -join ','), $r.Erro, $p.Erro) }
Test-Caso -Id 'T10' -Tipo Contrato 'Sem escape nem cor sem texto: nenhum segmento com ESC; ciano só na moldura, na faixa e nos títulos de seção; amarelo/vermelho sempre com o texto do estado (em 12 fixturas, 80 e 120 colunas)' {
    if (-not $Script:Tem733) { return $false }
    $esc = [regex]::Escape([string][char]27); $ruim = @()
    $ciano = if ($Script:Desde735) { '^(=+|MANUTENÇÃO WINDOWS  \|  PAINEL (TÉCNICO|DOMÉSTICO)|MANUTENÇÃO WINDOWS \| PAINEL|TÉCNICO|--- [^-].* ---|Manutenção Windows|Segurança do sistema)$' } else { '^(=+|MANUTENÇÃO WINDOWS  \|  PAINEL (TÉCNICO|DOMÉSTICO)|MANUTENÇÃO WINDOWS \| PAINEL|TÉCNICO|--- [^-].* ---)$' }   # 7.3.5+: o título e o do bloco (proposta visual)
    # 7.3.4 — o cabeçalho completo traz o alerta "[SIMULADO] nada será alterado (WhatIf)" (texto do estado, em amarelo)
    $estados = 'ATENÇÃO|FALHA|FALHOU|ANTIGA|INCOMPLETA|não confirmada|\(bloqueada\)|\(só avaliação\)|\(simulada\)|\(HABILITADA\)|\[ADM\]|Sem elevação|SIM — nada|indisponível|PARCIAL|DESATUALIZADA|pouco espaço|não sincronizad|\[AVISO\]|Opção inválida|Página|com ALERTA|exclusão habilitada|não verificad|Não sincronizad|Sincronização não confirmada|requer administrador|\[SIMULADO\]'
    foreach ($n in @($Script:FxT.Keys | Sort-Object | Select-Object -First 12)) { foreach ($w in 80, 120) { foreach ($sa in $false, $true) {
        $ls = @((Get-TelaE $n $w 40 -SemAdm:$sa).Linhas)
        $itensBloco = if ($Script:Desde735) { @(for ($q = 0; $q -lt $ls.Count; $q++) { $u = @(Get-TextosSegmentosUteis $ls[$q]); if ($u.Count -and $u[0] -match '^\[[^\]]+\]') { $q } }) } else { @() }   # 7.3.5+: linhas de item do bloco: o MARCADOR diz o estado
        foreach ($s in @(Find-SegmentoTela -Linhas $ls)) {
            if ("$($s.T)" -match $esc) { $ruim += "$n/${w}: ESC" }
            if ($s.C -eq 'Cyan' -and "$($s.T)".Trim() -cnotmatch $ciano) { $ruim += ("{0}/{1}: ciano '{2}'" -f $n, $w, $s.T.Trim()) }
            if ($s.C -in @('Yellow', 'Red') -and "$($s.T)".Trim() -cnotmatch $estados -and ($itensBloco -notcontains $s.Linha)) { $ruim += ("{0}/{1}: {2} sem texto '{3}'" -f $n, $w, $s.C, $s.T.Trim()) } } } } }
    if ($ruim.Count) { Write-Host ('      ' + (($ruim | Select-Object -Unique -First 5) -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
}

# =============================================================================
#  D — OPÇÃO 7: PAINÉIS E NOTAS COMPLETAS
# =============================================================================
if (Test-Grupo 'D') {
Write-Host ''; Write-Host '=== D — OPÇÃO 7: PAINEL DE SEGURANÇA, POLÍTICAS E NOTAS COMPLETAS ===' -ForegroundColor Cyan
Test-Caso -Id 'D1' -Tipo Reproducao 'Opção 7 (Show-DetalhesDiagnostico): o painel de segurança E o de políticas (saíram da tela principal) e a nota COMPLETA de toda opção com estado (12, 5 e 13), cada uma uma vez' {
    Reset-CenarioT; Set-LarguraT 100 40
    $Script:LinhasDetT = New-Object System.Collections.ArrayList
    Set-Mock 'Write-LinhasTela' { param($Linhas) foreach ($x in @($Linhas)) { [void]$Script:LinhasDetT.Add($x) } }
    $Script:Silencioso = $false; $erro = $null
    try { Show-DetalhesDiagnostico } catch { $erro = $_.Exception.Message } finally { $Script:Silencioso = $true }
    $ls = @($Script:LinhasDetT); $menu = Get-ModeloMenuAtual
    $comNota = @(@($menu.Grupos) | ForEach-Object { @($_.Itens) } | Where-Object { $_.Nota })
    $notasOk = @($comNota | Where-Object { -not (Test-CampoTela $ls ('Opção {0}' -f $_.Numero) ('{0} {1}' -f $_.Nota.Marcador, $_.Nota.Texto)) -or @(Find-SegmentoTela -Linhas $ls -Texto ('Opção {0}' -f $_.Numero)).Count -ne 1 })
    Test-TudoT ([ordered]@{ semErro = (-not $erro); seguranca = (@(Find-SegmentoTela -Linhas $ls -Padrao $(if ($Script:Desde735) { '^--- SEGURANÇA DO SISTEMA ---$' } else { '^--- SEGURANÇA DO DISPOSITIVO ---$' })).Count -eq 1)   # 7.3.5+: título da proposta visual
        politicas = (@(Find-SegmentoTela -Linhas $ls -Padrao '^--- POLÍTICAS DE PERFIS ---$').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '^Local >180 dias').Count -eq 1)
        notas = ($comNota.Count -ge 3) -and ($notasOk.Count -eq 0) -and (@($comNota | ForEach-Object { "$($_.Numero)" }) -contains '12') }) ('erro={0} notas com estado: {1}' -f $erro, (@($comNota | ForEach-Object Numero) -join ',')) }
Test-Caso -Id 'D2' -Tipo Contrato 'Rótulo da 7 = "Diagnóstico e detalhes" (tela aprovada) no modelo e na tela; o despacho da 7 continua só a NOVA CONSULTA (Start-SystemDiagnostics), nunca a atualização de certificados (parser)' {
    $m = Get-ModeloMenuTecnico -Administrador $true -PermitirUEFI $false -Simulacao $false
    $r7 = @(@($m.Grupos) | ForEach-Object { @($_.Itens) } | Where-Object { "$($_.Numero)" -eq '7' })[0]
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $fn = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Show-MenuTecnico' }, $true)
    $sw = $fn.Find({ param($n) $n -is [System.Management.Automation.Language.SwitchStatementAst] }, $true)
    $c7 = @($sw.Clauses | Where-Object { $_.Item1.Extent.Text.Trim("'") -eq '7' })
    $tela = if ($Script:Tem733) { @((Get-TelaE 'TodosConformes' 120 50).Linhas) } else { @() }
    Test-TudoT ([ordered]@{ modelo = ("$($r7.Texto)" -ceq 'Diagnóstico e detalhes')
        tela = (@(Get-OpcoesMenuTela -Linhas $tela | Where-Object { $_.Numero -eq 7 -and $_.Rotulo -ceq 'Diagnóstico e detalhes' }).Count -eq 1)
        despacho = ($c7.Count -eq 1) -and ($c7[0].Item2.Extent.Text -match 'Start-SystemDiagnostics') -and ($c7[0].Item2.Extent.Text -notmatch 'Invoke-AtualizacaoCertificadosUEFI') }) }
}

# =============================================================================
#  A — TEMA AZUL PADRÃO (AZUL-MARINHO)
# =============================================================================
if (Test-Grupo 'A') {
Write-Host ''; Write-Host '=== A — TEMA AZUL PADRÃO: AZUL-MARINHO, DEVOLVER, CONTRATO ===' -ForegroundColor Cyan
# o grupo simula um console SEM NO_COLOR (com NO_COLOR nada é pintado); restaurado no fim do grupo
$Script:NoColorAntesT = $env:NO_COLOR; $env:NO_COLOR = $null
Test-Caso -Id 'A1' -Tipo Positivo 'Decisão PURA: com VT, console clássico e Windows Terminal => azul-marinho #012456 pela paleta (13,51:1); terminal padrão do Windows (pseudoconsole) => DarkBlue do esquema (regra da 7.3.2, motivo dito); fundo já azul, saída redirecionada, NO_COLOR, silencioso, alvo não azul e branco fraco => nada; sem VT = 7.3.2' {
    if (-not $Script:Tem733) { return $false }
    $d = { param([hashtable]$P) $b = @{ Pedido = $true; Paleta = $Script:PalCampbellT; FundoAtual = 'Black'; Vt = $true }; foreach ($k in $P.Keys) { $b[$k] = $P[$k] }; Get-DecisaoFundoAzul @b }
    $cl = & $d @{}; $wt = & $d @{ Paleta = $null; FundoAtual = ''; Terminal = 'Windows Terminal' }; $ps = & $d @{ Paleta = $Script:PalPowerShellT; FundoAtual = 'DarkMagenta' }
    $pc = & $d @{ Terminal = 'pseudoconsole' }; $claro = & $d @{ RgbAlvo = @(97, 175, 239) }
    $fraco = & $d @{ Paleta = $(& { $x = Copy-PaletaT $Script:PalCampbellT; $x['White'] = @(40, 60, 90); $x }) }
    $nao = @((& $d @{ Redirecionada = $true }), (& $d @{ SemCores = $true }), (& $d @{ Silencioso = $true }), (& $d @{ Interativo = $false }), (& $d @{ Pedido = $false }))
    $v732 = Get-DecisaoFundoAzul -Pedido $true -Paleta $Script:PalCampbellT -FundoAtual 'Black'; $wt732 = Get-DecisaoFundoAzul -Pedido $true -Paleta $null
    Test-TudoT ([ordered]@{
        classico = $cl.Aplicar -and ($cl.Metodo -ceq 'Paleta') -and ((@($cl.RgbFundo) -join ',') -ceq '1,36,86') -and ($cl.Fundo -ceq 'DarkBlue') -and ($cl.Frente -ceq 'White') -and ($cl.Contraste -ge 13.4) -and ($cl.Contraste -le 13.6)
        windowsTerminal = $wt.Aplicar -and ($wt.Metodo -ceq 'Paleta') -and ($wt.Motivo -match 'Windows Terminal')
        jaAzul = (-not $ps.Aplicar) -and $ps.JaAzul
        terminalPadrao = $pc.Aplicar -and ($pc.Metodo -ceq 'Atributos') -and ($null -eq $pc.RgbFundo) -and ($pc.Motivo -match 'não chega ao terminal')
        alvoClaro = (-not $claro.Aplicar) -and ($claro.Motivo -match 'não é um azul escuro'); brancoFraco = (-not $fraco.Aplicar) -and ($fraco.Motivo -match 'abaixo de 4[,.]5:1')
        semTela = (@($nao | Where-Object { $_.Aplicar }).Count -eq 0)
        semVt = $v732.Aplicar -and ($v732.Metodo -ceq 'Atributos') -and ($v732.Contraste -ge 7) -and (-not $wt732.Aplicar) -and ($wt732.Motivo -match 'Windows Terminal') }) ('clássico {0}:1 | padrão: {1}' -f $cl.Contraste, $pc.Motivo) }
Test-Caso -Id 'A2' -Tipo Reproducao 'PADRÃO: com a configuração padrão (TemaCores=Azul) num console clássico com VT, a inicialização pinta UMA vez o azul-marinho (Set-CoresConsole DarkBlue/White com a cor 1,36,86) e limpa a tela; o mapa de cores é validado contra o azul-marinho (toda cor usada >= 4,5:1)' {
    if (-not $Script:Tem733) { return $false }
    Reset-CenarioT; Set-ConsoleT; $Script:Config = Get-DefaultConfig; $Script:Silencioso = $false
    $erro = $null; try { Initialize-TemaCores; Initialize-TemaCores } catch { $erro = $_.Exception.Message } finally { $Script:Silencioso = $true }
    $m = $Script:Estado.TemaCores
    $fracas = @(if ($m) { foreach ($c in @($m.Mapa.Keys)) { $v = $m.Mapa[$c]; if ($v -ne 'Padrao' -and (Get-RazaoContraste -Rgb1 $Script:PalCampbellT[$v] -Rgb2 $Script:Navy733) -lt 4.5) { "$c->$v" } } })
    Test-TudoT ([ordered]@{ semErro = (-not $erro); padraoAzul = ("$($Script:Config.TemaCores)" -ceq 'Azul')
        umaTroca = ((Get-Chamadas 'Cores:DarkBlue/White+1,36,86') -eq 1) -and ((Get-Chamadas 'Cores:*') -eq 1); limpou = ((Get-Chamadas 'Limpou') -eq 1)
        mapaNavy = [bool]$m -and ("$($m.Efetivo)" -ceq 'Paleta') -and ($fracas.Count -eq 0) -and ($m.Mapa['Cyan'] -ceq 'Cyan') -and ($m.Mapa['Green'] -ceq 'Green') -and ($m.Mapa['Red'] -ceq 'Padrao')
        decisao = [bool]$m -and [bool]$m.PSObject.Properties['FundoAzul'] -and $m.FundoAzul.Aplicar -and ("$($m.FundoAzul.Metodo)" -ceq 'Paleta') }) ('erro={0} chamadas={1}' -f $erro, (@($Script:Chamadas | Where-Object { $_ -like 'Cores:*' }) -join ',')) }
Test-Caso -Id 'A3' -Tipo Positivo 'Devolver: trocar para Auto devolve UMA vez as cores originais E a cor DarkBlue original (0,55,218) com OSC 104 (cor do esquema); Restore de novo não toca o console; sem tema aplicado, nada' {
    if (-not $Script:Tem733) { return $false }
    Reset-CenarioT; Set-ConsoleT -Fundo 'DarkCyan' -Frente 'Yellow'; $Script:Silencioso = $false; $Script:Config.TemaCores = 'Azul'
    try { Initialize-TemaCores; Clear-Chamadas; $Script:Config.TemaCores = 'Auto'; Initialize-TemaCores; $volta = (Get-Chamadas 'Cores:DarkCyan/Yellow+0,55,218+repor'); $total = (Get-Chamadas 'Cores:*')
          Clear-Chamadas; $segunda = Restore-CoresConsole; $depois = (Get-Chamadas 'Cores:*') } finally { $Script:Silencioso = $true }
    $pal = "$(@($Script:ConsoleT.Paleta['DarkBlue']) -join ',')"
    Reset-CenarioT; Set-ConsoleT; $nada = Restore-CoresConsole
    Test-TudoT ([ordered]@{ originais = ($volta -eq 1) -and ($total -eq 1) -and ($pal -ceq '0,55,218'); idempotente = (-not $segunda) -and ($depois -eq 0); semTema = (-not $nada) -and ((Get-Chamadas 'Cores:*') -eq 0) }) ("volta=$volta total=$total depois=$depois paleta=$pal") }
Test-Caso -Id 'A4' -Tipo Positivo 'Windows Terminal (WT_SESSION; esquema ilegível): pinta o azul-marinho pela paleta; o mapa é validado contra a Campbell com o fundo azul-marinho (motivo dito); ao devolver, só o OSC 104 (sem cor "original" inventada)' {
    if (-not $Script:Tem733) { return $false }
    Reset-CenarioT; Set-ConsoleT -SemPaleta -Terminal 'Windows Terminal'; $Script:Config = Get-DefaultConfig; $Script:Silencioso = $false
    $erro = $null; try { Initialize-TemaCores; $m = $Script:Estado.TemaCores; Clear-Chamadas; $Script:Config.TemaCores = 'Auto'; Initialize-TemaCores } catch { $erro = $_.Exception.Message } finally { $Script:Silencioso = $true }
    $seq = @($Script:Chamadas | Where-Object { $_ -like 'Cores:*' })
    Test-TudoT ([ordered]@{ semErro = (-not $erro); pintou = [bool]$m -and $m.FundoAzul.Aplicar -and ("$($m.FundoAzul.Metodo)" -ceq 'Paleta')
        mapa = [bool]$m -and ("$($m.Efetivo)" -ceq 'Paleta') -and ("$($m.Motivo)" -match 'esquema do terminal não legível') -and ($m.Mapa['Cyan'] -ceq 'Cyan') -and ($m.Mapa['Red'] -ceq 'Padrao')
        devolveu = ((@($seq) -join ',') -ceq 'Cores:Black/Gray+repor') }) ('devolução: {0} | erro={1}' -f (@($seq) -join ','), $erro) }
Test-Caso -Id 'A5' -Tipo Positivo 'Terminal padrão do Windows (pseudoconsole sem WT_SESSION): DarkBlue pelos atributos, sem cor de paleta (a ponte do Windows não a repassaria) e o motivo diz como ter o azul-marinho exato' {
    if (-not $Script:Tem733) { return $false }
    Reset-CenarioT; Set-ConsoleT -Terminal 'pseudoconsole'; $Script:Config = Get-DefaultConfig; $Script:Silencioso = $false
    $erro = $null; try { Initialize-TemaCores } catch { $erro = $_.Exception.Message } finally { $Script:Silencioso = $true }
    $m = $Script:Estado.TemaCores
    Test-TudoT ([ordered]@{ semErro = (-not $erro); atributos = ((@($Script:Chamadas | Where-Object { $_ -like 'Cores:*' }) -join ',') -ceq 'Cores:DarkBlue/White')
        motivo = [bool]$m -and ("$($m.FundoAzul.Metodo)" -ceq 'Atributos') -and ("$($m.FundoAzul.Motivo)" -match 'não chega ao terminal') -and ("$($m.FundoAzul.Motivo)" -match 'Windows Terminal') }) }
Test-Caso -Id 'A6' -Tipo Contrato 'Get-SequenciaPaletaConsole: exatamente "ESC]4;4;rgb:01/24/56 ESC\" e, com -Repor, "ESC]104;4 ESC\" depois da cor; RGB inválido ou ausente => nenhuma cor' {
    if (-not $Script:Tem733) { return $false }
    $e = [string][char]27
    Test-TudoT ([ordered]@{ navy = ((Get-SequenciaPaletaConsole -Rgb @(1, 36, 86)) -ceq ($e + ']4;4;rgb:01/24/56' + $e + '\'))
        repor = ((Get-SequenciaPaletaConsole -Rgb @(0, 55, 218) -Repor) -ceq ($e + ']4;4;rgb:00/37/da' + $e + '\' + $e + ']104;4' + $e + '\'))
        so104 = ((Get-SequenciaPaletaConsole -Repor) -ceq ($e + ']104;4' + $e + '\'))
        invalidos = ((Get-SequenciaPaletaConsole -Rgb @(1, 300, 2)) -ceq '') -and ((Get-SequenciaPaletaConsole -Rgb @(1, 2)) -ceq '') -and ((Get-SequenciaPaletaConsole) -ceq '') }) }
Test-Caso -Id 'A7' -Tipo Contrato 'Parser: a ÚNICA sequência de escape do código está em Get-SequenciaPaletaConsole (ESC só lá), chamada só por Set-CoresConsole, que é o único que escreve no [Console] e só é chamada por Enable-FundoAzul/Restore-CoresConsole; nada de SetConsole*; o harness guarda Set-CoresConsole e Read-PaletaConsole e trata a saída como redirecionada por padrão' {
    Reset-CenarioT   # (os dublês dos casos anteriores voltam ao original — inclusive o padrão do harness para a saída)
    $txt = (Get-TextoCodigo -Caminho $ScriptPath); $ast = Get-AstCodigo -Caminho $ScriptPath
    $dono = { param($n) $p = $n.Parent; while ($p -and $p -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $p = $p.Parent }; if ($p) { $p.Name } else { '(nível superior)' } }
    $escs =@($ast.FindAll({ param($n) ($n -is [System.Management.Automation.Language.ConvertExpressionAst] -and $n.Type.TypeName.Name -eq 'char' -and $n.Child.Extent.Text -match '^(27|0x1[bB])$') -or
                                      ($n -is [System.Management.Automation.Language.StringConstantExpressionAst] -and ($n.Value.Contains([string][char]27) -or $n.Extent.Text -match '`e|\\x1b|\\u001b')) -or
                                      ($n -is [System.Management.Automation.Language.ExpandableStringExpressionAst] -and ($n.Value.Contains([string][char]27) -or $n.Extent.Text -match '`e')) }, $true))
    $foraEsc = @($escs | Where-Object { (& $dono $_) -cne 'Get-SequenciaPaletaConsole' } | ForEach-Object { '{0}: {1}' -f (& $dono $_), $_.Extent.Text })
    $chamSeq = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Get-SequenciaPaletaConsole' }, $true) | ForEach-Object { & $dono $_ } | Sort-Object -Unique)
    $escritas = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and $n.Expression.Extent.Text -match '^\[Console\](::Out)?$|^\[Console\]::Out$' -and "$($n.Member)" -match '^Write' }, $true) | ForEach-Object { & $dono $_ } | Sort-Object -Unique)
    $chamCores = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Set-CoresConsole' }, $true) | ForEach-Object { & $dono $_ } | Sort-Object -Unique)
    if ($foraEsc.Count) { Write-Host ('      escape fora: {0}' -f ($foraEsc -join ' | ')) -ForegroundColor Yellow }
    Test-TudoT ([ordered]@{ escSoNaSequencia = ($escs.Count -ge 1) -and ($foraEsc.Count -eq 0); sequenciaSoNoSet = ((@($chamSeq) -join ',') -ceq 'Set-CoresConsole')
        escritaSoNoSet = ((@($escritas) -join ',') -ceq 'Set-CoresConsole'); setSoNoTema = ((@($chamCores) -join ',') -ceq 'Enable-FundoAzul,Restore-CoresConsole')
        semSetConsole = ($txt -notmatch 'SetConsoleScreenBufferInfoEx|SetConsoleTextAttribute|SetConsoleMode') -and ($txt -match 'GetConsoleMode')
        sandbox = (@($Script:FuncoesComEfeito) -contains 'Set-CoresConsole') -and (@($Script:FuncoesComEfeito) -contains 'Read-PaletaConsole') -and ((& { Test-SaidaRedirecionada }) -eq $true) }) ('sequência: {0} | escrita: {1} | Set-CoresConsole: {2}' -f ($chamSeq -join ','), ($escritas -join ','), ($chamCores -join ',')) }
Test-Caso -Id 'A8' -Tipo Positivo 'Saída do menu com o azul-marinho: Invoke-Main devolve as cores e a cor da paleta e limpa a tela ANTES do relatório final' {
    if (-not $Script:Tem733) { return $false }
    Reset-CenarioT; Set-ConsoleT; $Script:Silencioso = $false; $Script:Estado.EncerradoPorElevacao = $false; $Script:Ambiente.Administrador = $true
    Set-Mock 'Initialize-Application' { 0 }; Set-Mock 'Invoke-PreparacaoInicial' { }; Set-Mock 'Exit-BloqueioManutencao' { }
    Set-Mock 'Write-FinalReport' { Add-Chamada 'Relatorio' }
    Set-Mock 'Show-MenuTecnico' { Add-Chamada 'Menu'; $null = Enable-FundoAzul }
    $erro = $null; try { $null = & { Invoke-Main } 6> $null } catch { $erro = $_.Exception.Message } finally { $Script:Silencioso = $true }
    $seq = @($Script:Chamadas | Where-Object { $_ -like 'Cores:*' -or $_ -in 'Limpou', 'Relatorio', 'Menu' })
    Test-TudoT ([ordered]@{ semErro = (-not $erro); ordem = ((@($seq) -join ',') -ceq 'Menu,Cores:DarkBlue/White+1,36,86,Limpou,Cores:Black/Gray+0,55,218+repor,Limpou,Relatorio') }) ('sequência: {0} | erro: {1}' -f (@($seq) -join ','), $erro) }
Test-Caso -Id 'A9' -Tipo Regressao 'Determinismo dos testes: com o PADRÃO Azul e sem dublê da saída, a inicialização não pinta (o harness trata a saída como redirecionada, como no gate) e diz por quê' {
    if (-not $Script:Tem733) { return $false }
    Reset-CenarioT; $Script:Config = Get-DefaultConfig; $Script:Silencioso = $false
    Set-Mock 'Set-CoresConsole' { param($Fundo, $Frente, $RgbAzul, [switch]$ReporAzul) Add-Chamada 'Cores:pintou'; $true }
    Set-Mock 'Read-PaletaConsole' { Add-Chamada 'Paleta'; $null }
    $erro = $null; try { Initialize-TemaCores } catch { $erro = $_.Exception.Message } finally { $Script:Silencioso = $true }
    $m = $Script:Estado.TemaCores
    Test-TudoT ([ordered]@{ semErro = (-not $erro); naoPintou = ((Get-Chamadas 'Cores:*') -eq 0); motivo = [bool]$m -and ("$($m.FundoAzul.Motivo)" -match 'redirecionada') }) }
$env:NO_COLOR = $Script:NoColorAntesT
}

Reset-TodosMocks
Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp
if ($Script:H.Falhou) { exit 1 }
exit 0
