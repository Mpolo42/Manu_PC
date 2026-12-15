#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.3.5 — pedido do usuário: "Analise possíveis erros e melhore o cabeçalho conforme imagem em anexo" (a
    imagem é o topo de Proposta-painel-principal.svg). Decisões dele: o bloco "Segurança do sistema" volta ao cabeçalho
    com CINCO itens; conta e domínio em CINZA; [ATENÇÃO] na pendência ([ATENCAO] no recurso ASCII); fundo azul-marinho
    mantido. Mais as correções dos erros confirmados na análise. Portátil: só fixturas, dublês e AST.

.DESCRIPTION
    Grupos:
      V  paridade com a 7.3.4 (impressao-funcoes-v7.3.4.json): 455 funções, assinaturas iguais, corpos alterados e
         constantes EXATAMENTE os declarados para 7.3.5-cabecalho-proposta, duas funções novas e duas MOVIDAS (texto
         igual) para a 14g; nenhuma parte passa de 600 linhas;
      L  linhagem (7.3.5 deriva da 7.3.4-sem-travas; ZIP de origem com hash exato) e versão coerente;
      H  cabeçalho da proposta: título e versão na mesma linha, "Windows | PC | IP | privilégio", conta e contexto em
         cinza (alertas amarelos), separadores, bloco, linha de estado sem repetir o bloco; 120x30; larguras 20–160 e
         alturas 14–50; telas secundárias com o mesmo cabeçalho;
      S  bloco "Segurança do sistema": [ATENÇÃO] (e [ATENCAO] no ASCII), situação da consulta por estado, horário pela
         idade monotônica (também no estado FALHOU), firmware sem UEFI, pedido da opção 12, sincronização, compactação,
         cinco itens mesmo sem coleta;
      E  erros corrigidos: cor e largura na linha fluida, páginas (rodapé real, fixo parcial, item inteiro), título de
         seção, 1ª palavra, consulta AD vazia, detecção do ASCII, Windows Server, reinício pendente no relatório (e
         consulta dos certificados incompleta não conta); da revisão final: marcador "[SEM DADO]" inteiro, item do menu
         inteiro abaixo de 24 colunas, fixo que diminui em vez de ir a zero, "·" que não cabe, contexto com um bloco só.
    Tipos: Reproducao (falha na 7.3.4 — controle negativo), Positivo, Regressao, Contrato.

.EXAMPLE
    .\Invoke-TestesRevisao735.ps1
    .\Invoke-TestesRevisao735.ps1 -ScriptPath ..\..\Manutencao-Windows-v7.3.4\Manutencao-Windows.ps1   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('V', 'L', 'H', 'S', 'E'),
    [switch]$Detalhado
)

$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Revisao735'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('V', 'L', 'H', 'S', 'E') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw735cabecalho'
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
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }
$raiz = Split-Path -Parent $ScriptPath
$Script:FxT = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxT[$f.Nome] = $f }
$Script:Rel735 = '7.3.5-cabecalho-proposta'
# 7.3.6 — contrato POR RELEASE nos casos marcados "7.3.6+" (opções 15 e 16 no menu Técnico, quatro partes e quatro chaves novas):
# até a 7.3.5 vale o contrato antigo (Test-ReleaseAtualDesde, do Harness)
$Script:Desde736 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.6-rede-impressao'
# 8.0.0 — contrato POR RELEASE nos casos marcados "8.0.0+": opções 17, 18 e 19 no grupo "Atendimento" (Get-AcrescimosContrato) e,
# com elas, a tela principal mais alta — medido na revisão da rodada (Tests\Invoke-TestesRevisao800.ps1, M6)
$Script:Desde800 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte'
$Script:OpcoesMenuT = @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath)   # 0–14 até a 7.3.5; 0–16 desde a 7.3.6 (Harness)
$Script:SecoesT = @('--- LIMPEZA E MANUTENÇÃO ---', '--- DIAGNÓSTICO ---', '--- SISTEMA E SEGURANÇA ---', '--- PERFIS DE USUÁRIO ---', '--- CONFIGURAÇÃO ---')
$Script:ItensT = @('TPM 2.0', 'Secure Boot', 'Certificados UEFI', 'Disco C:', 'Data e hora')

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
function Get-TelaE { param([string]$Nome, [int]$L, [int]$A, [switch]$SemAdm, [scriptblock]$Preparar = {})
    Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; if ($SemAdm) { $Script:Ambiente.Administrador = $false }; & $Preparar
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
function Get-PainelT { param([string]$Nome) Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; Get-ModeloPainelAtual }

# =============================================================================
#  V — PARIDADE COM A 7.3.4
# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.3.4 (455 FUNÇÕES, ASSINATURAS, CONSTANTES, ESTRUTURA) ===' -ForegroundColor Cyan
$Script:ImpressaoBase735 = [IO.File]::ReadAllText((Join-Path $raizTestes 'impressao-funcoes-v7.3.4.json')) | ConvertFrom-Json
function Get-HashTexto735T { param([string]$Texto)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n", "`n"))))).Replace('-', '') } finally { $sha.Dispose() } }
function Get-ImpressaoAtual735T {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $fn = [ordered]@{}; $assin = [ordered]@{}; $atrTextos = [ordered]@{}; $atr = [ordered]@{}
    foreach ($f in @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))) {
        $fn[$f.Name] = Get-HashTexto735T $f.Extent.Text
        $p = if ($f.Body.ParamBlock) { @($f.Body.ParamBlock.Parameters) } else { @($f.Parameters) }
        $assin[$f.Name] = Get-HashTexto735T ((@($p | ForEach-Object { $_.Extent.Text -replace '\s+', ' ' })) -join ' | ')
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
    foreach ($k in $atrTextos.Keys) { $atr[$k] = Get-HashTexto735T $atrTextos[$k] }
    [pscustomobject]@{ Funcoes = $fn; Assinaturas = $assin; Atribuicoes = $atr }
}
$Script:ImpressaoAtual735 = Get-ImpressaoAtual735T
$Script:Decl735 = $Script:AlteracoesDeclaradasPorVersao[$Script:Rel735]

Test-Caso -Id 'V1' -Tipo Contrato 'Todas as 455 funções da 7.3.4 continuam presentes, com as assinaturas IGUAIS (nenhuma declarada com "ASSINATURA:" na 7.3.5)' {
    $base = $Script:ImpressaoBase735; $atual = $Script:ImpressaoAtual735
    if (-not $Script:Decl735) { return $false }
    $faltam = @($base.Funcoes.PSObject.Properties.Name | Where-Object { -not $atual.Funcoes.Contains($_) })
    $assin = @($base.Assinaturas.PSObject.Properties | Where-Object { $atual.Assinaturas.Contains($_.Name) -and $atual.Assinaturas[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $postAlt = Get-AlteracoesPosteriores -Versao $Script:Rel735
    $fora = @($assin | Where-Object { -not ($postAlt.Contains($_) -and "$($postAlt[$_])" -cmatch ': ASSINATURA:') })
    $declAssin = @($Script:Decl735.Keys | Where-Object { "$($Script:Decl735[$_])" -cmatch '^ASSINATURA:' })
    Test-TudoT ([ordered]@{ base455 = ($base.Total -eq 455) -and (@($base.Funcoes.PSObject.Properties).Count -eq 455); nenhumaFalta = ($faltam.Count -eq 0)
        assinaturas = ($fora.Count -eq 0) -and ($declAssin.Count -eq 0) }) ('faltam: {0} | assinaturas: {1}' -f ($faltam -join ','), ($assin -join ',')) }
Test-Caso -Id 'V2' -Tipo Contrato 'Corpos alterados contra a 7.3.4 = EXATAMENTE os 15 declarados para 7.3.5-cabecalho-proposta, cada um com motivo; funções novas = exatamente as 2 declaradas; 457 funções' {
    $base = $Script:ImpressaoBase735; $atual = $Script:ImpressaoAtual735
    $decl = $Script:Decl735; $novasDecl = $Script:FuncoesNovasPorVersao[$Script:Rel735]
    if (-not $decl -or $null -eq $novasDecl) { return $false }
    $mudaram = @($base.Funcoes.PSObject.Properties | Where-Object { $atual.Funcoes.Contains($_.Name) -and $atual.Funcoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $novas = @($atual.Funcoes.Keys | Where-Object { -not $base.Funcoes.PSObject.Properties[$_] })
    $postAlt = Get-AlteracoesPosteriores -Versao $Script:Rel735; $postNovas = Get-FuncoesNovasPosteriores -Versao $Script:Rel735
    $ruins = @($mudaram | Where-Object { -not $decl.Contains($_) -and -not $postAlt.Contains($_) }) + @($decl.Keys | Where-Object { $mudaram -notcontains $_ -or -not "$($decl[$_])".Trim() }) +
             @($novas | Where-Object { -not $novasDecl.Contains($_) -and -not $postNovas.Contains($_) }) + @($novasDecl.Keys | Where-Object { $novas -notcontains $_ -or -not "$($novasDecl[$_])".Trim() })
    Test-TudoT ([ordered]@{ declaradas = ($ruins.Count -eq 0); quinze = ($decl.Count -eq 15); duasNovas = ($novasDecl.Count -eq 2)
        total = ($atual.Funcoes.Count -eq (457 + @($postNovas.Keys | Where-Object { $novas -contains $_ }).Count)) }) ('divergentes: {0}' -f ($ruins -join ',')) }
Test-Caso -Id 'V3' -Tipo Contrato 'Constantes de primeiro nível: nenhuma removida nem nova; alteradas = exatamente as três declaradas ($Script:Versao, $Script:PainelMarcadores, $Script:FuncoesPurasTela)' {
    $base = $Script:ImpressaoBase735; $atual = $Script:ImpressaoAtual735
    $decl = $Script:AtribuicoesPorVersao[$Script:Rel735]; if (-not $decl) { return $false }
    $faltam = @($base.Atribuicoes.PSObject.Properties.Name | Where-Object { -not $atual.Atribuicoes.Contains($_) })
    $tocadas = @($base.Atribuicoes.PSObject.Properties | Where-Object { $atual.Atribuicoes.Contains($_.Name) -and $atual.Atribuicoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name }) +
               @($atual.Atribuicoes.Keys | Where-Object { -not $base.Atribuicoes.PSObject.Properties[$_] })
    $postAtr = Get-AtribuicoesPosteriores -Versao $Script:Rel735
    $ruins = @($tocadas | Where-Object { -not $decl.Contains($_) -and -not $postAtr.Contains($_) }) + @($decl.Keys | Where-Object { $tocadas -notcontains $_ -or -not "$($decl[$_])".Trim() })
    Test-TudoT ([ordered]@{ nenhumaFalta = ($faltam.Count -eq 0); exatas = ($ruins.Count -eq 0); tres = ($decl.Count -eq 3) }) ('faltam: {0} | divergentes: {1}' -f ($faltam -join ','), ($ruins -join ',')) }
Test-Caso -Id 'V4' -Tipo Reproducao 'Estrutura: Format-TelaConfiguracoes e Format-TelaPrincipal MOVIDAS para a 14g com o texto IGUAL ao da 7.3.4 (declaradas); as duas funções novas na 14c e na lista de pureza; 39 arquivos; as partes tocadas (14, 14b, 14c, 14d, 14g, 20) com no máximo 600 linhas (7.3.6+: Format-TelaPrincipal só com a troca declarada na 7.3.6 — o comentário de contrato "Opções 0–14" passou a "Opções 0–16"; desfeita essa troca, o texto é o da 7.3.4 —; 43 arquivos, os 39 e as quatro partes da Rede e Impressão)' {
    # partes do módulo: fonte = Privado\*.ps1; pacote = as regiões do .psm1 empacotado (o texto de cada arquivo, conferido
    # pelo hash na montagem) — como a Revisao791; as mesmas asserções valem nos dois
    $partes = [ordered]@{}; $arqs = @(Get-ArquivosFuncoesModulo -Caminho $ScriptPath)
    if ($arqs.Count -eq 1 -and $arqs[0] -like '*.psm1') {
        . (Join-Path $raiz 'Tools\New-BundleModulo.ps1') -SomenteFuncoes
        foreach ($b in @(Get-RegioesBundle -Texto (Get-TextoNormalizado ([IO.File]::ReadAllText($arqs[0]))))) { $partes[$b.Nome] = "$($b.Texto)" }
    } else { foreach ($a in $arqs) { $partes[[IO.Path]::GetFileName($a)] = [IO.File]::ReadAllText($a) } }
    if (-not $partes.Contains('14g-Tela-Detalhes.ps1')) { return $false }
    $tk = $null; $er = $null
    $em = { param($Arq, $Nome) $a = [System.Management.Automation.Language.Parser]::ParseInput($partes[$Arq], [ref]$tk, [ref]$er); @($a.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $Nome }, $false)).Count -eq 1 }
    $mov = $Script:EstruturaPorVersao[$Script:Rel735]
    $iguais = @('Format-TelaConfiguracoes', 'Format-TelaPrincipal' | Where-Object { $Script:ImpressaoAtual735.Funcoes[$_] -ceq $Script:ImpressaoBase735.Funcoes.$_ }).Count -eq 2
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath
    if ($Script:Desde736) {
        # 7.3.6+: Format-TelaPrincipal (renderizador antigo) mudou só no comentário de contrato — "Opções 0–14" passou a "Opções
        # 0–16" (Tests\Alteracoes-Declaradas.ps1, bloco 7.3.6-rede-impressao: "documentação … (código igual)"). Exato: o texto
        # atual DIFERE do da 7.3.4 e, desfeita essa troca, tem o MESMO hash; Format-TelaConfiguracoes continua idêntica
        $ftpT = @((Get-AstCodigo -Caminho $ScriptPath).FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Format-TelaPrincipal' }, $true))
        # 8.0.0+: a MESMA linha do comentário mudou de novo — "Opções 0–16" passou a "Opções 0–19 (8.0.0)" (bloco 8.0.0-analista-suporte:
        # "documentação … (código igual)"); desfaz-se primeiro a troca da 8.0.0, depois a da 7.3.6, e o hash tem de ser o da 7.3.4
        $txtT = if ($ftpT.Count -eq 1) { $ftpT[0].Extent.Text } else { '' }
        if ($Script:Desde800) { $txtT = $txtT.Replace('Opções 0–19 (8.0.0), legenda [ADM]', 'Opções 0–16, legenda [ADM]') }
        $desfeitoT = $txtT.Replace('Opções 0–16, legenda [ADM]', 'Opções 0–14, legenda [ADM]')
        $iguais = ($Script:ImpressaoAtual735.Funcoes['Format-TelaConfiguracoes'] -ceq $Script:ImpressaoBase735.Funcoes.'Format-TelaConfiguracoes') -and ($ftpT.Count -eq 1) -and
                  ($Script:ImpressaoAtual735.Funcoes['Format-TelaPrincipal'] -cne $Script:ImpressaoBase735.Funcoes.'Format-TelaPrincipal') -and
                  ((Get-HashTexto735T $desfeitoT) -ceq $Script:ImpressaoBase735.Funcoes.'Format-TelaPrincipal') -and
                  $Script:AlteracoesDeclaradasPorVersao['7.3.6-rede-impressao'].Contains('Format-TelaPrincipal') -and
                  ((-not $Script:Desde800) -or $Script:AlteracoesDeclaradasPorVersao['8.0.0-analista-suporte'].Contains('Format-TelaPrincipal'))
    }
    $grandes = @('14-Tela-Primitivas.ps1', '14b-Tela-Modelos.ps1', '14c-Tela-Renderizadores.ps1', '14d-Tela-Console.ps1', '14g-Tela-Detalhes.ps1', '20-Snapshot-Relatorio.ps1' | Where-Object { @(("$($partes[$_])".TrimEnd("`r", "`n") -split "`r?`n")).Count -gt 600 })
    Test-TudoT ([ordered]@{ na14g = (& $em '14g-Tela-Detalhes.ps1' 'Format-TelaConfiguracoes') -and (& $em '14g-Tela-Detalhes.ps1' 'Format-TelaPrincipal')
        foraDeOrigem = -not (& $em '14-Tela-Primitivas.ps1' 'Format-TelaConfiguracoes') -and -not (& $em '14c-Tela-Renderizadores.ps1' 'Format-TelaPrincipal')
        declaradas = [bool]$mov -and ("$($mov.Movidas['Format-TelaConfiguracoes'].Para)" -ceq '14g-Tela-Detalhes.ps1') -and ("$($mov.Movidas['Format-TelaPrincipal'].Para)" -ceq '14g-Tela-Detalhes.ps1') -and ($mov.ArquivosNovos.Count -eq 0)
        textoIgual = $iguais; novasNa14c = (& $em '14c-Tela-Renderizadores.ps1' 'Add-LinhasCabecalhoProposta') -and (& $em '14c-Tela-Renderizadores.ps1' 'Add-LinhasBlocoSeguranca')
        puras = ($Script:FuncoesPurasTela -contains 'Add-LinhasCabecalhoProposta') -and ($Script:FuncoesPurasTela -contains 'Add-LinhasBlocoSeguranca')
        # 7.3.6+: as partes que os releases seguintes acrescentaram (Get-AcrescimosContrato) contam, pelo nome; antes da 7.3.6, os 39 de sempre
        trintaENove = ($partes.Count -eq (39 + @($acrT.Partes).Count)) -and (@(@($acrT.Partes) | Where-Object { -not $partes.Contains($_) }).Count -eq 0); teto = ($grandes.Count -eq 0) }) ('acima de 600: {0}' -f ($grandes -join ',')) }
}

# =============================================================================
#  L — LINHAGEM E VERSÃO
# =============================================================================
if (Test-Grupo 'L') {
Write-Host ''; Write-Host '=== L — LINHAGEM E VERSÃO 7.3.5 ===' -ForegroundColor Cyan
Test-Caso -Id 'L1' -Tipo Contrato 'Linhagem: 7.3.5-cabecalho-proposta (pai 7.3.4-sem-travas) no manifesto; o atual é ele ou um descendente estrito; com a 7.3.5 atual, a origem é o ZIP da 7.3.4 com hash; descende da 7.3.4, 7.3.3, 7.3.0-refatoracao e 7.12.0' {
    $m = Get-ManifestoLinhagem $raiz
    if (-not $m) { return $false }
    $no = @($m.Releases | Where-Object { $_.Id -ceq $Script:Rel735 }); $eh = ($m.Atual.Id -ceq $Script:Rel735)
    Test-TudoT ([ordered]@{
        no735 = ($no.Count -eq 1) -and ($no[0].Versao -ceq '7.3.5') -and ($no[0].Pai -ceq '7.3.4-sem-travas')
        atual = $eh -or (Test-AncestralidadeRelease $m $m.Atual.Id $Script:Rel735 -Estrita)
        origem = ("$($m.OrigemAtual.Id)" -ceq "$($m.Atual.Pai)") -and ("$($m.OrigemAtual.ZipSha256)" -cmatch '^[0-9A-F]{64}$') -and $(if ($eh) { ("$($m.OrigemAtual.Arquivo)" -ceq 'Manutencao-Windows-v7.3.4.zip') -and ("$($m.OrigemAtual.Versao)" -ceq '7.3.4') } else { $true })
        descende = (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.4-sem-travas' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.3-tela-imagem' -Estrita) -and
                   (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.0-refatoracao-7.12.0' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.12.0' -Estrita) }) ('origem: {0} {1}' -f $m.OrigemAtual.Id, $m.OrigemAtual.Arquivo) }
Test-Caso -Id 'L2' -Tipo Contrato 'Versão do release atual (7.3.5 ou descendente) coerente: $Script:Versao, manifesto (ModuleVersion, ReleaseIdentity, ReleaseNotes -> CHANGELOG existente), .bat (2x), config.json, README e .NOTES' {
    $v = "$Script:Versao"; $ve = [regex]::Escape($v); $m = Get-ManifestoLinhagem $raiz
    $man = Import-PowerShellDataFile -LiteralPath (Join-Path $raiz 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1')
    $bat = [IO.File]::ReadAllText((Join-Path $raiz 'Manutencao-Windows.bat')); $cfg = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.json'))
    $ps1 = [IO.File]::ReadAllText($ScriptPath); $rd = @([IO.File]::ReadAllLines((Join-Path $raiz 'README.md')))[0]
    Test-TudoT ([ordered]@{ versao = [bool]$m -and ($v -ceq "$($m.Atual.Versao)") -and (($m.Atual.Id -ceq $Script:Rel735) -or (Test-AncestralidadeRelease $m $m.Atual.Id $Script:Rel735 -Estrita))
        modulo = ("$($man.ModuleVersion)" -ceq $v) -and [bool]$m -and ("$($man.PrivateData.PSData.ReleaseIdentity)" -ceq "$($m.Atual.Id)")
        notas = ("$($man.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $raiz ('CHANGELOG-v{0}.md' -f $v)))
        bat = ($bat -match "LAUNCHER\s+v$ve(\s|$)") -and ($bat -match "Unificada v$ve - launcher"); config = ($cfg -match "Unificada v$ve "); readme = ($rd -match "v$ve(\s|$)")
        notes = ($ps1 -match "Versão \.+:\s*$ve(\s|$)") }) }
}

# =============================================================================
#  H — CABEÇALHO DA PROPOSTA VISUAL
# =============================================================================
if (Test-Grupo 'H') {
Write-Host ''; Write-Host '=== H — CABEÇALHO CONFORME A PROPOSTA VISUAL ===' -ForegroundColor Cyan
Test-Caso -Id 'H1' -Tipo Reproducao 'Tela principal REAL (Show-TelaPrincipal) 120x40: "Manutenção Windows" ciano e "v<versão> · Interface técnica · Interativo" cinza terminando na margem; "Windows 11 | PC-EXEMPLO | IP 192.168.0.10 | Administrador"; conta e contexto em CINZA; separadores "─"; "Segurança do sistema" ciano com "Última consulta: … · há 3 min; válida até …" cinza na margem; os 5 itens "[marcador] rótulo estado"; a dica; estado SEM "Segurança:"; sem moldura nem faixa; seções do menu' {
    # 8.0.0+: com 17, 18 e 19 a tela em 120x40 fica no nível 4, sem os títulos de seção; o mesmo conteúdo é conferido em 120x42, a
    # menor altura do nível 3 — o primeiro com os títulos de seção (exata; MUDANÇA DE CONTRATO medida, Revisao800 M6)
    $t = Get-TelaRealT 'TodosConformes' 120 $(if ($Script:Desde800) { 42 } else { 40 })
    if (-not $t) { return $false }
    $ls = @($t.Linhas); $tx = @(Get-LinhasTextoT $ls)
    $ve = [regex]::Escape("v$Script:Versao · Interface técnica · Interativo")
    $iSep = @(Get-IndicesT $tx ('^ ' + [string][char]0x2500 + '{100,}$'))
    $iBloco = @(Get-IndicesT $tx '^ Segurança do sistema\s+Última consulta: \d\d:\d\d · há 3 min; válida até \d\d:\d\d$')
    $itens = @(foreach ($r in $Script:ItensT) { @(Get-IndicesT $tx ('^ \[[A-Z ]+\]\s+' + [regex]::Escape($r) + '\s{2,}\S')).Count })
    # 8.0.0+: o bloco "Saúde:" (Get-BlocoSaudeTela) abre a linha de estado, logo antes de "Perfis:" — exato, na mesma linha
    $iEst = @(Get-IndicesT $tx $(if ($Script:Desde800) { '^ Saúde: ' } else { '^ Perfis: ' })); $sec = @(foreach ($s in $Script:SecoesT) { Get-IndiceLinhaTela -Linhas $ls -Texto $s })
    Test-TudoT ([ordered]@{
        titulo = ($tx[0] -cmatch ('^ Manutenção Windows\s{2,}' + $ve + '$')) -and ($tx[0].Length -eq 119) -and (@(Find-SegmentoTela -Linhas @(, $ls[0]) -Texto 'Manutenção Windows' -Cor 'Cyan').Count -eq 1) -and (@(Find-SegmentoTela -Linhas @(, $ls[0]) -Padrao ('^' + $ve + '$') -Cor 'DarkGray').Count -eq 1)
        sistema = ($tx[1] -ceq ' Windows 11 | PC-EXEMPLO | IP 192.168.0.10 | Administrador')
        cinza = (@(Find-SegmentoTela -Linhas $ls -Texto 'Conta (sessão e execução):' -Cor 'DarkGray').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $ls -Texto 'PC-EXEMPLO\tecnico' -Cor 'DarkGray').Count -eq 1) -and
                (@(Find-SegmentoTela -Linhas $ls -Texto 'Domínio da máquina:' -Cor 'DarkGray').Count -eq 1)
        separadores = ($iSep.Count -eq 2) -and (@(Find-SegmentoTela -Linhas $ls -Padrao ('^' + [string][char]0x2500 + '+$') -Cor 'DarkGray').Count -eq 2)
        bloco = ($iBloco.Count -eq 1) -and ($iBloco[0] -gt $iSep[0]) -and ($iBloco[0] -lt $iSep[1]) -and (@(Find-SegmentoTela -Linhas $ls -Texto 'Segurança do sistema' -Cor 'Cyan').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '^Última consulta: ' -Cor 'DarkGray').Count -eq 1)
        cincoItens = ((@($itens) -join ',') -ceq '1,1,1,1,1')
        dica = (@(Find-SegmentoTela -Linhas $ls -Texto '7: nova consulta e detalhes. Nenhuma atualização é iniciada pelo painel.' -Cor 'DarkGray').Count -eq 1)
        estado = ($iEst.Count -eq 1) -and ($iEst[0] -gt $iSep[1]) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '^Segurança: ').Count -eq 0) -and
                 ((-not $Script:Desde800) -or ($tx[$iEst[0]] -cmatch '^ Saúde: não avaliada \(opções 7 e 17\)   Perfis: '))
        semMoldura = (@(Find-SegmentoTela -Linhas $ls -Padrao '^={20,}$').Count -eq 0) -and (@(Find-SegmentoTela -Linhas $ls -Padrao 'PAINEL TÉCNICO').Count -eq 0)
        secoes = (@($sec | Where-Object { $_ -lt 0 }).Count -eq 0) -and (-not $t.Excede)
        medido800 = (-not $Script:Desde800) -or (("$($t.Nivel)" -eq '3') -and ((@($t.Linhas).Count + 1) -eq 42)) }) ('nível {0} | 1ª linha "{1}"' -f $t.Nivel, $tx[0]) }
Test-Caso -Id 'H2' -Tipo Reproducao 'Tamanho mais comum (120x30): o cabeçalho e o bloco ficam INTEIROS (5 itens, dica e separadores); o menu perde só os títulos de seção; nenhuma linha passa da janela e a tela cabe sem páginas (7.3.6+: com 15 e 16 a tela vai ao nível 6 — cabeçalho e os 5 itens INTEIROS, sem a dica "7: nova consulta" e sem os dois separadores —; cabe sem páginas, com as opções 0–16)' {
    Reset-CenarioT
    $t = Get-TelaE 'TodosConformes' 120 30; $ls = @($t.Linhas); $tx = @(Get-LinhasTextoT $ls)
    $itens = @(foreach ($r in $Script:ItensT) { @(Get-IndicesT $tx ('^ \[[A-Z ]+\]\s+' + [regex]::Escape($r) + '\s')).Count })
    $op = @(Get-OpcoesMenuTela -Linhas $ls | ForEach-Object Numero | Sort-Object -Unique)
    # 8.0.0+: com 17, 18 e 19 (três linhas a mais) 120x30 vai ao nível 8 — ficam TPM 2.0, Secure Boot e Certificados UEFI; Disco C:
    # e Data e hora seguem na opção 7 (medido; a escada da decisão de 04/12 mantida). Os cinco itens INTEIROS voltam em 120x32,
    # a menor altura do nível 6 (exata)
    $seis800 = $true
    if ($Script:Desde800) { $t32 = Get-TelaE 'TodosConformes' 120 32; $tx32 = @(Get-LinhasTextoT @($t32.Linhas))
        $itens32 = @(foreach ($r in $Script:ItensT) { @(Get-IndicesT $tx32 ('^ \[[A-Z ]+\]\s+' + [regex]::Escape($r) + '\s')).Count })
        $seis800 = ("$($t32.Nivel)" -eq '6') -and ((@($t32.Linhas).Count + 1) -eq 32) -and ((@($itens32) -join ',') -ceq '1,1,1,1,1') -and (-not $t32.Excede) }
    Test-TudoT ([ordered]@{ seis800 = $seis800; cabe = (-not $t.Excede) -and (($ls.Count + 1) -le 30) -and (@($t.Paginas).Count -le 1)
        larguras = (@($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt 119 }).Count -eq 0)
        # 7.3.6+: duas linhas a mais no menu (15 e 16) levam 120x30 do nível 4 ao 6: saem a dica e os dois separadores do bloco (medido;
        # decisão do usuário de 04/12: manter a escada); os 5 itens continuam, uma vez cada; na 7.3.5, dica 1 e separadores 2
        bloco = ((@($itens) -join ',') -ceq $(if ($Script:Desde800) { '1,1,1,0,0' } else { '1,1,1,1,1' })) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '^7: nova consulta').Count -eq $(if ($Script:Desde736) { 0 } else { 1 })) -and (@(Get-IndicesT $tx ('^ ' + [string][char]0x2500 + '+$')).Count -eq $(if ($Script:Desde736) { 0 } else { 2 })) -and ((-not $Script:Desde736) -or ("$($t.Nivel)" -eq $(if ($Script:Desde800) { '8' } else { '6' })))
        opcoes = ((@($op) -join ',') -ceq ($Script:OpcoesMenuT -join ',')) }) ('nível {0}, {1} linhas' -f $t.Nivel, $ls.Count) }
Test-Caso -Id 'H3' -Tipo Contrato 'Larguras 20–160 x alturas 14–50 (seis fixturas, com e sem elevação): nenhuma linha passa da janela (largura de exibição); opções 0–14 sempre — 7.3.6+: 0–16 — (páginas quando não cabe, cada página cabe); identidade e versão presentes; "Segurança do sistema" presente; "SEM BACKUP" nunca partido' {
    $ruim = @()
    foreach ($n in 'TodosConformes', 'AcessoNegado', 'ModoSimulacao', 'ExecucaoOutraConta', 'IdentidadeLonga', 'UefiAguardandoReinicio') { foreach ($w in 20, 30, 40, 60, 80, 100, 120, 160) { foreach ($a in 14, 25, 30, 50) { foreach ($sa in $false, $true) {
        $t = Get-TelaE $n $w $a -SemAdm:$sa; $ls = @($t.Linhas)
        $pags = @(if (@($t.Paginas).Count -gt 1) { @($t.Paginas) } else { , @($ls) })
        $op = @(foreach ($pg in $pags) { Get-OpcoesMenuTela -Linhas @($pg) }); $num = @($op | ForEach-Object Numero | Sort-Object -Unique)
        $largas = @($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) }).Count + @(foreach ($pg in $pags) { @($pg) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) } }).Count
        $cabe = if (@($t.Paginas).Count -gt 1) { @($pags | Where-Object { (@($_).Count + 1) -gt $a }).Count -eq 0 } else { ($ls.Count + 1) -le $a -or $t.Excede }
        $ops = ((@($num) -join ',') -ceq ($Script:OpcoesMenuT -join ','))   # 7.3.6+: 0–16 (Get-OpcoesMenuContrato)
        $sb = (@(Find-SegmentoTela -Linhas $ls -Padrao 'SEM BACKUP').Count -ge 1) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '(^|\s)SEM$|^BACKUP').Count -eq 0)
        $id = (@(Find-SegmentoTela -Linhas $ls -Padrao '(Conta \(sessão|Conta da sessão|Conta de execução|Sessão interativa)').Count -ge 1)
        $ver = (@(Find-SegmentoTela -Linhas $ls -Padrao ([regex]::Escape("$Script:Versao"))).Count -ge 1) -or ($w -lt 40)
        $seg = (@(Find-SegmentoTela -Linhas $ls -Padrao '^Segurança do').Count -ge 1)   # (em 20–30 colunas o título quebra por palavra)
        if ($largas -or -not $cabe -or -not $ops -or -not $sb -or -not $id -or -not $ver -or -not $seg) { $ruim += ('{0} {1}x{2}{3}: largas {4} cabe {5} ops {6} sb {7} id {8} versão {9} bloco {10}' -f $n, $w, $a, $(if ($sa) { ' sem adm' } else { '' }), $largas, $cabe, $ops, $sb, $id, $ver, $seg) } } } } }
    if ($ruim.Count) { Write-Host ('      ' + (($ruim | Select-Object -First 4) -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'H4' -Tipo Reproducao 'Cinza com alerta amarelo: "Sem elevação" amarelo na linha do sistema; "Consulta AD: indisponível" com o rótulo cinza e o valor amarelo; conta "Não identificado" amarela; "[ADM] = requer administrador" amarelo na linha de estado' {
    Reset-CenarioT
    $semAdm = Get-TelaE 'TodosConformes' 120 40 -SemAdm; $ad = Get-TelaE 'AdIndisponivel' 120 40
    $falha = Get-TelaE 'TodosConformes' 120 40 -Preparar { $id = $Script:Estado.Identidade | Select-Object *; $id.Execucao = ($id.Execucao | Select-Object *); $id.Execucao.Status = 'Falha'; $id.Mesma = $false; $Script:Estado.Identidade = $id }   # (cópia: a fixtura é compartilhada)
    $txs = @(Get-LinhasTextoT $semAdm.Linhas)
    Test-TudoT ([ordered]@{ sistema = ($txs[1] -cmatch '^ Windows 11 \| PC-EXEMPLO \| IP 192\.168\.0\.10 \| Sem elevação$') -and (@(Find-SegmentoTela -Linhas @(, $semAdm.Linhas[1]) -Texto 'Sem elevação' -Cor 'Yellow').Count -eq 1)
        legenda = (@(Find-SegmentoTela -Linhas $semAdm.Linhas -Texto '[ADM] = requer administrador' -Cor 'Yellow').Count -eq 1)
        consultaAD = (@(Find-SegmentoTela -Linhas $ad.Linhas -Texto 'Consulta AD:' -Cor 'DarkGray').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $ad.Linhas -Padrao '^indisponível' -Cor 'Yellow').Count -ge 1)
        naoIdentificado = (@(Find-SegmentoTela -Linhas $falha.Linhas -Padrao '^Não identificado' -Cor 'Yellow').Count -ge 1) }) }
Test-Caso -Id 'H5' -Tipo Reproducao 'Telas secundárias (Show-Cabecalho: Configurações e menu doméstico) com o MESMO cabeçalho: título e versão na mesma linha, "Windows 11 | PC-EXEMPLO | …", conta em cinza e "Log: <nome>"; sem moldura nem faixa' {
    Reset-CenarioT; Set-LarguraT 100 40
    $Script:LinhasCabT = New-Object System.Collections.ArrayList
    Set-Mock 'Write-LinhasTela' { param($Linhas) foreach ($x in @($Linhas)) { [void]$Script:LinhasCabT.Add($x) } }
    $Script:Silencioso = $false; try { Show-Cabecalho } finally { $Script:Silencioso = $true }
    $ls = @($Script:LinhasCabT); $tx = @(Get-LinhasTextoT $ls)
    Test-TudoT ([ordered]@{ titulo = (@($tx | Where-Object { $_ -cmatch ('^ Manutenção Windows\s{2,}' + [regex]::Escape("v$Script:Versao · Interface técnica · ")) }).Count -eq 1)
        sistema = (@($tx | Where-Object { $_ -cmatch '^ Windows 11 \| PC-EXEMPLO \| ' }).Count -eq 1); log = (@($tx | Where-Object { $_ -cmatch '^ Log: ' }).Count -eq 1)
        cinza = (@(Find-SegmentoTela -Linhas $ls -Texto 'Conta (sessão e execução):' -Cor 'DarkGray').Count -eq 1)
        semMoldura = (@(Find-SegmentoTela -Linhas $ls -Padrao '^={20,}$').Count -eq 0) -and (@(Find-SegmentoTela -Linhas $ls -Padrao 'PAINEL TÉCNICO').Count -eq 0) }) }
Test-Caso -Id 'H6' -Tipo Reproducao 'A linha de estado não repete o bloco: o modelo marca Origem "Painel" em Segurança/disco/relógio e devolve o Painel; com o bloco na tela, nenhum "Segurança:", "Disco C:" ou "Data e hora:" no estado — a disco e relógio em alerta aparecem só no bloco' {
    Reset-CenarioT
    $p = Get-PainelT 'AcessoNegado'; $e = Get-ModeloEstadoTela -Painel $p -Politicas (Get-ModeloPoliticasAtual) -Cabecalho (Get-ModeloCabecalhoAtual)
    $t = Get-TelaE 'AcessoNegado' 120 40 -SemAdm; $tx = @(Get-LinhasTextoT $t.Linhas)
    # 8.0.0+: a linha de estado começa pelo bloco "Saúde:" (logo antes de "Perfis:")
    $iEst = @(Get-IndicesT $tx $(if ($Script:Desde800) { '^ Saúde: ' } else { '^ Perfis: ' }))
    Test-TudoT ([ordered]@{ modelo = [bool]$e.PSObject.Properties['Painel'] -and ($null -ne $e.Painel) -and (@($e.Blocos | Where-Object { "$($_.Rotulo)" -ceq 'Segurança:' -and "$($_.Origem)" -ceq 'Painel' }).Count -eq 1) -and
                  (@($e.Blocos | Where-Object { "$($_.Rotulo)" -ceq 'Data e hora:' -and "$($_.Origem)" -ceq 'Painel' }).Count -eq 1)
        tela = ($iEst.Count -eq 1) -and ($tx[$iEst[0]] -cnotmatch 'Segurança:|Disco C:|Data e hora:')
        noBloco = (@(Get-IndicesT $tx '^ \[AVISO\]\s+Data e hora\s+Não sincronizado \(requer administrador\)').Count -eq 1) }) }
}

# =============================================================================
#  S — BLOCO "SEGURANÇA DO SISTEMA"
# =============================================================================
if (Test-Grupo 'S') {
Write-Host ''; Write-Host '=== S — BLOCO "SEGURANÇA DO SISTEMA" ===' -ForegroundColor Cyan
Test-Caso -Id 'S1' -Tipo Reproducao 'Pendência = "[ATENÇÃO]" (amarelo) com "Aguardando reinício" (amarelo), no cabeçalho E na opção 7; o título é "Segurança do sistema" no modelo e "--- SEGURANÇA DO SISTEMA ---" na opção 7; os demais marcadores continuam ASCII' {
    Reset-CenarioT
    $t = Get-TelaE 'UefiAguardandoReinicio' 120 40; $tx = @(Get-LinhasTextoT $t.Linhas)
    $p = Get-PainelT 'UefiAguardandoReinicio'; $d = New-Object System.Collections.ArrayList; Add-LinhasPainel -Destino $d -Modelo $p -Largura 100
    $outros = @($Script:PainelMarcadores.Keys | Where-Object { $_ -ne 'Pendente' -and $_ -ne 'Neutro' -and "$($Script:PainelMarcadores[$_])" -cnotmatch '^\[[A-Z -]+\]$' })
    Test-TudoT ([ordered]@{ cabecalho = (@(Get-IndicesT $tx '^ \[ATENÇÃO\]\s+Certificados UEFI\s+Aguardando reinício$').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao '^\[ATENÇÃO\]' -Cor 'Yellow').Count -eq 1) -and
                  (@(Find-SegmentoTela -Linhas $t.Linhas -Texto 'Aguardando reinício' -Cor 'Yellow').Count -eq 1)
        opcao7 = (@(Find-SegmentoTela -Linhas $d -Padrao '^\[ATENÇÃO\]').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $d -Texto '--- SEGURANÇA DO SISTEMA ---').Count -eq 1)
        modelo = ("$($p.Titulo)" -ceq 'Segurança do sistema') -and ("$($Script:PainelMarcadores['Pendente'])" -ceq '[ATENÇÃO]'); outrosAscii = ($outros.Count -eq 0) }) }
Test-Caso -Id 'S2' -Tipo Reproducao 'Recurso ASCII: "[ATENÇÃO]" vira "[ATENCAO]" com a MESMA largura; os símbolos continuam trocados e as demais letras mantêm os acentos ("Domínio da máquina:")' {
    $a = ConvertTo-TextoAsciiTela '[ATENÇÃO] Certificados UEFI'; $b = ConvertTo-TextoAsciiTela ('Domínio da máquina: x ' + [string][char]0x2500 + ' y · z')
    Test-TudoT ([ordered]@{ marcador = ($a -ceq '[ATENCAO] Certificados UEFI') -and ($a.Length -eq '[ATENÇÃO] Certificados UEFI'.Length)
        resto = ($b -ceq 'Domínio da máquina: x - y | z') }) }
Test-Caso -Id 'S3' -Tipo Reproducao 'Situação da consulta na margem por estado: recente "Última consulta: HH:mm · há N min; válida até HH:mm" (cinza); INCOMPLETA, ANTIGA e FALHOU em AMARELO, sem "Última consulta" nos dois últimos; não consultado em cinza' {
    Reset-CenarioT
    $m = @{}; foreach ($n in 'TodosConformes', 'AcessoNegado', 'CacheAntigo', 'FalhaAtualizacao', 'CacheAusente') { $d = New-Object System.Collections.ArrayList; Add-LinhasBlocoSeguranca -Destino $d -Modelo (Get-PainelT $n) -Largura 120; $m[$n] = $d }
    $seg = { param($N, $P) @(Find-SegmentoTela -Linhas @(, $m[$N][0]) -Padrao $P) }
    Test-TudoT ([ordered]@{ recente = (@(& $seg 'TodosConformes' '^Última consulta: \d\d:\d\d · há 3 min; válida até \d\d:\d\d$' | Where-Object C -eq 'DarkGray').Count -eq 1)
        incompleta = (@(& $seg 'AcessoNegado' 'INCOMPLETA' | Where-Object C -eq 'Yellow').Count -eq 1)
        antiga = (@(& $seg 'CacheAntigo' '^Consulta ANTIGA: ' | Where-Object C -eq 'Yellow').Count -eq 1) -and (@(& $seg 'CacheAntigo' 'Última consulta').Count -eq 0)
        falhou = (@(& $seg 'FalhaAtualizacao' 'FALHOU' | Where-Object C -eq 'Yellow').Count -eq 1) -and (@(& $seg 'FalhaAtualizacao' 'Última consulta').Count -eq 0)
        naoConsultado = (@(& $seg 'CacheAusente' 'opção 7' | Where-Object C -eq 'DarkGray').Count -eq 1) }) }
Test-Caso -Id 'S4' -Tipo Reproducao 'Horário pela idade MONOTÔNICA sobre o relógio ATUAL (-AgoraUtc): depois de um ajuste do relógio, "Última consulta" e "válida até" acompanham o relógio novo (coleta há 3 min => agora − 3 min e agora + 27 min), não o horário gravado na coleta' {
    Reset-CenarioT
    $p = Get-PainelT 'TodosConformes'; $agora = [datetime]::SpecifyKind([datetime]'2026-11-30T15:00:00', 'Utc')
    $d = New-Object System.Collections.ArrayList; Add-LinhasBlocoSeguranca -Destino $d -Modelo $p -Largura 120 -AgoraUtc $agora
    $ini = $agora.AddMinutes(-3).ToLocalTime().ToString('HH:mm'); $fim = $agora.AddMinutes(27).ToLocalTime().ToString('HH:mm')
    @(Find-SegmentoTela -Linhas @(, $d[0]) -Texto ('Última consulta: {0} · há 3 min; válida até {1}' -f $ini, $fim)).Count -eq 1 }
Test-Caso -Id 'S5' -Tipo Reproducao 'Firmware sem UEFI (Secure Boot "não suportado"): certificados "Não se aplica (firmware sem UEFI)" em [INFO], não "[AVISO] Migração 2023 não iniciada"; com UEFI, a migração não iniciada continua aviso' {
    Reset-CenarioT
    $base = $Script:FxT['TodosConformes'].Seguranca
    $mk = { param($Sb) $s = $base | Select-Object *; $s.SecureBoot = [pscustomobject]@{ ConsultaRealizada = $true; Ativo = $false; Resultado = $Sb }
        $c = $base.CertificadosUEFI | Select-Object *; $c.Estado = ($base.CertificadosUEFI.Estado | Select-Object *); $c.Estado.Resultado = 'NaoIniciado'; $c.Estado.Conforme = $false; $s.CertificadosUEFI = $c
        $m = Get-ModeloPainel -Seguranca $s -Tentativa $null -SolicitacaoUEFI $null -Hora $null -Administrador $true -AgoraSeg ([double]$s.ColetadoEmSeg + 60)
        @($m.Itens | Where-Object Chave -eq 'CertificadosUEFI')[0] }
    $bios = & $mk 'NaoSuportado'; $uefi = & $mk 'Desativado'
    Test-TudoT ([ordered]@{ bios = ("$($bios.Nivel)" -ceq 'Info') -and ("$($bios.Texto)" -ceq 'Não se aplica (firmware sem UEFI)'); uefi = ("$($uefi.Nivel)" -ceq 'Atencao') -and ("$($uefi.Texto)" -cmatch '^Migração 2023 não iniciada') }) }
Test-Caso -Id 'S6' -Tipo Reproducao 'Pedido da opção 12 POSTERIOR a uma coleta ANTIGA: o item de certificados (o pedido) não é "(anterior)"; TPM e Secure Boot da coleta antiga continuam "(anterior)"' {
    Reset-CenarioT
    Set-EstadoFixtura -Fixtura $Script:FxT['CacheAntigo']
    $Script:Estado.SolicitacaoUEFI = [pscustomobject]@{ Registrada = $true; Resultado = 'PendenteReinicio'; TentadaEmSeg = [double]$Script:FixturaAgoraSeg - 10; TentadaEmUtc = [datetime]::UtcNow }
    $m = Get-ModeloPainelAtual
    $u = @($m.Itens | Where-Object Chave -eq 'CertificadosUEFI')[0]; $tp = @($m.Itens | Where-Object Chave -eq 'TPM')[0]
    Test-TudoT ([ordered]@{ pedido = ("$($u.Texto)" -cmatch '^Solicitado; aguarda reinício') -and ("$($u.Texto)" -cnotmatch 'anterior'); antigos = ("$($tp.Texto)" -cmatch '\(anterior\)$') }) }
Test-Caso -Id 'S7' -Tipo Reproducao 'Data e hora: sem sincronização "Não sincronizado nesta execução" (sem "(opção 8)", que não existe no menu doméstico nem na Auditoria); sincronizado com a DATA ("Sincronizado às HH:mm de dd/MM (fonte)")' {
    Reset-CenarioT
    $sem = Get-ModeloPainel -Seguranca $null -Tentativa $null -SolicitacaoUEFI $null -Hora $null -Administrador $true -AgoraSeg 100
    $com = Get-ModeloPainel -Seguranca $null -Tentativa $null -SolicitacaoUEFI $null -Hora ([pscustomobject]@{ Realizado = $true; Fim = '2026-11-25T23:58:00'; FonteDepois = 'a.ntp.exemplo,0x9' }) -Administrador $true -AgoraSeg 100
    $h1 = @($sem.Complementares | Where-Object Chave -eq 'Relogio')[0]; $h2 = @($com.Complementares | Where-Object Chave -eq 'Relogio')[0]
    Test-TudoT ([ordered]@{ semOpcao8 = ("$($h1.Texto)" -ceq 'Não sincronizado nesta execução'); comData = ("$($h2.Texto)" -ceq 'Sincronizado às 23:58 de 25/11 (a.ntp.exemplo)') }) }
Test-Caso -Id 'S8' -Tipo Contrato 'Compactação do bloco: -SoAlertas deixa disco e data/hora só com alerta (SEM DADO e AVISO ficam; INFO e OK saem); -UmaLinha mostra título, situação curta e todos os itens com o marcador na cor do nível; -SemDica tira só a dica' {
    Reset-CenarioT
    $p = Get-PainelT 'AcessoNegado'
    $a = New-Object System.Collections.ArrayList; Add-LinhasBlocoSeguranca -Destino $a -Modelo $p -Largura 120 -SoAlertas
    $u = New-Object System.Collections.ArrayList; Add-LinhasBlocoSeguranca -Destino $u -Modelo $p -Largura 160 -UmaLinha
    $s = New-Object System.Collections.ArrayList; Add-LinhasBlocoSeguranca -Destino $s -Modelo $p -Largura 120 -SemDica; $c = New-Object System.Collections.ArrayList; Add-LinhasBlocoSeguranca -Destino $c -Modelo $p -Largura 120
    $ta = @(Get-LinhasTextoT $a); $tu = @(Get-LinhasTextoT $u)
    Test-TudoT ([ordered]@{ soAlertas = (@(Get-IndicesT $ta 'Data e hora').Count -eq 1) -and (@(Get-IndicesT $ta 'Disco C:').Count -eq 0)
        umaLinha = ($u.Count -eq 1) -and ($tu[0] -cmatch '^ Segurança do sistema \(INCOMPLETA, há 3 min\):  TPM \[SEM DADO\]  Secure Boot \[SEM DADO\]  UEFI \[SEM DADO\]  Disco C: \[INFO\]  Hora \[AVISO\]$') -and
                   (@(Find-SegmentoTela -Linhas $u -Texto '[SEM DADO]' -Cor 'Yellow').Count -eq 3)
        semDica = (@(Find-SegmentoTela -Linhas $s -Padrao '^7: nova consulta').Count -eq 0) -and ($s.Count -eq ($c.Count - 1)) -and (@(Find-SegmentoTela -Linhas $c -Padrao '^7: nova consulta').Count -eq 1) }) }
# 7.3.5 — revisão final (achados B01 e B10): o estado FALHOU também pela idade monotônica; sem coleta, cinco itens
function Get-PainelFalhaSemDadosT { Set-EstadoFixtura -Fixtura $Script:FxT['CacheAusente']
    $Script:Estado.DiagnosticoTentativa = [pscustomobject]@{ InicioUtc = [datetime]::UtcNow.AddSeconds(-30); InicioSeg = [double]$Script:FixturaAgoraSeg - 30; Origem = 'Menu'; Concluida = $false; Erro = 'tempo esgotado (teste)' }
    Get-ModeloPainelAtual }
Test-Caso -Id 'S9' -Tipo Reproducao 'Estado FALHOU pela idade MONOTÔNICA: depois de um ajuste do relógio, "Atualização FALHOU — dados de dd/MM HH:mm (há N)" acompanha o relógio novo (não o horário gravado na coleta); sem dados, "Consulta FALHOU — sem dados", sem horário' {
    Reset-CenarioT
    $p = Get-PainelT 'FalhaAtualizacao'; $agora = [datetime]::SpecifyKind([datetime]'2026-11-30T15:00:00', 'Utc')
    $p.ColetadoEmUtc = $agora.AddSeconds(-[double]$p.IdadeSeg).AddHours(-2)   # coleta gravada com o relógio 2 h atrasado (a opção 8 corrigiu depois)
    $d = New-Object System.Collections.ArrayList; Add-LinhasBlocoSeguranca -Destino $d -Modelo $p -Largura 160 -AgoraUtc $agora
    $esp = 'Atualização FALHOU — dados de {0} ({1}) — use a opção 7' -f $agora.AddSeconds(-[double]$p.IdadeSeg).ToLocalTime().ToString('dd/MM HH:mm'), (Format-IdadeTexto ([double]$p.IdadeSeg))
    $f = Get-PainelFalhaSemDadosT
    $s = New-Object System.Collections.ArrayList; Add-LinhasBlocoSeguranca -Destino $s -Modelo $f -Largura 160 -AgoraUtc $agora
    Test-TudoT ([ordered]@{ estados = ("$($p.Estado)" -eq 'FalhaAtualizacao') -and ("$($f.Estado)" -eq 'FalhaSemDados')
        atualizacao = (@(Find-SegmentoTela -Linhas @(, $d[0]) -Texto $esp -Cor 'Yellow').Count -eq 1)
        semDados = (@(Find-SegmentoTela -Linhas @(, $s[0]) -Texto 'Consulta FALHOU — sem dados — use a opção 7' -Cor 'Yellow').Count -eq 1) }) ('obtido: ' + (@(Get-LinhasTextoT @(, $d[0])) -join '')) }
Test-Caso -Id 'S10' -Tipo Reproducao 'Sem coleta (verificação inicial desligada; 1ª consulta que falhou sem dados) o bloco continua com os CINCO itens: "Disco do sistema" como os demais itens sem dado ([--] "Não consultado" / [SEM DADO])' {
    Reset-CenarioT
    $r = [ordered]@{}
    foreach ($c in @(@('naoConsultado', (Get-PainelT 'CacheAusente'), '\[--\]\s+Disco do sistema\s+Não consultado$'), @('falhouSemDados', (Get-PainelFalhaSemDadosT), '\[SEM DADO\]\s+Disco do sistema\s+Não foi possível verificar \(consulta falhou\)$'))) {
        $d = New-Object System.Collections.ArrayList; Add-LinhasBlocoSeguranca -Destino $d -Modelo $c[1] -Largura 120
        $tx = @(Get-LinhasTextoT $d)
        $r[$c[0]] = (@($tx | Where-Object { $_ -cmatch '^ \[[^\]]+\]\s+(TPM|Secure Boot|Certificados UEFI|Disco do sistema|Data e hora)\s' }).Count -eq 5) -and (@($tx | Where-Object { $_ -cmatch $c[2] }).Count -eq 1) }
    Test-TudoT $r }
Test-Caso -Id 'S11' -Tipo Reproducao 'Disco ilegível (a leitura do disco falhou, com a coleta feita): "Disco C:" com "[SEM DADO]" amarelo fica no bloco também quando disco e data/hora só entram com alerta (120x30 e 80x25), uma vez só — a 7.3.4 o tirava da tela' {
    Reset-CenarioT
    $prep = { $s = $Script:Estado.Seguranca | Select-Object *; $s.Disco = (New-FixturaDisco -Erro 'Acesso negado (teste)'); $Script:Estado.Seguranca = $s }
    $r = [ordered]@{}
    foreach ($tam in @(@(120, 30), @(80, 25))) {
        $t = Get-TelaE -Nome 'TodosConformes' -L $tam[0] -A $tam[1] -Preparar $prep; $ls = @($t.Linhas); $tx = @(Get-LinhasTextoT $ls)
        $idx = @(for ($i = 0; $i -lt $ls.Count; $i++) { if ((@(Find-SegmentoTela -Linhas @(, $ls[$i]) -Texto '[SEM DADO]' -Cor 'Yellow').Count -ge 1) -and ($tx[$i] -match 'Disco C:')) { $i } })
        $r["$($tam[0])x$($tam[1])"] = ($idx.Count -eq 1) -and (@($tx | Where-Object { $_ -match 'Disco C:' }).Count -eq 1) }
    Test-TudoT $r }
}

# =============================================================================
#  E — ERROS CORRIGIDOS (análise da 7.3.4)
# =============================================================================
if (Test-Grupo 'E') {
Write-Host ''; Write-Host '=== E — ERROS CORRIGIDOS ===' -ForegroundColor Cyan
Test-Caso -Id 'E1' -Tipo Reproducao 'Linha fluida: bloco maior que a linha quebra MANTENDO a cor de cada segmento (rótulo na cor padrão, valor de alerta AMARELO em todas as linhas); nenhuma linha começa com "·"' {
    $d = New-Object System.Collections.ArrayList
    Add-LinhaFluida -Destino $d -Blocos @(, @((New-SegmentoTela 'Segurança: ' 'Padrao'), (New-SegmentoTela 'ATENÇÃO em TPM, Secure Boot, certificados UEFI · consulta INCOMPLETA (opção 7)' 'Yellow'))) -Largura 40 -Separador '   '
    $amarelos = @(Find-SegmentoTela -Linhas $d -Cor 'Yellow'); $tx = @(Get-LinhasTextoT $d)
    Test-TudoT ([ordered]@{ quebrou = ($d.Count -ge 2); rotulo = (@(Find-SegmentoTela -Linhas $d -Texto 'Segurança:' -Cor 'Padrao').Count -eq 1)
        valorAmarelo = (@($amarelos | ForEach-Object Linha | Sort-Object -Unique).Count -eq $d.Count) -and (@($amarelos | Where-Object { $_.T -match 'INCOMPLETA' }).Count -eq 1)
        semPonto = (@($tx | Where-Object { $_ -cmatch '^\s*·' }).Count -eq 0); largura = (@($d | Where-Object { (Get-LarguraLinhaObj $_) -gt 39 }).Count -eq 0) }) }
Test-Caso -Id 'E2' -Tipo Reproducao 'Linha fluida mede pela LARGURA DE EXIBIÇÃO: blocos com caracteres largos (CJK) não passam da janela' {
    # 1 + 36 + " | " + 33 CARACTERES = 73 cabe em 77 colunas úteis, mas o 2º bloco ocupa 40 COLUNAS (7 caracteres largos):
    # medida por .Length (7.3.4) junta os dois numa linha de 80 colunas; medida pela largura de exibição, o 2º desce
    $d = New-Object System.Collections.ArrayList
    Add-LinhaFluida -Destino $d -Blocos @(@(New-SegmentoTela 'Máquina: grupo de trabalho WORKGROUP' 'Padrao'), @(New-SegmentoTela 'Autoridade: 山田のパソコン (conta local)' 'Padrao')) -Largura 78
    $tx = @(Get-LinhasTextoT $d)
    (@($d | Where-Object { (Get-LarguraLinhaObj $_) -gt 77 }).Count -eq 0) -and ($d.Count -eq 2) -and (@($tx | Where-Object { $_ -cmatch 'Autoridade: 山田のパソコン \(conta local\)' }).Count -eq 1) }
Test-Caso -Id 'E3' -Tipo Reproducao 'Páginas: com 10 páginas ou mais o rodapé "[Página 10/10]" é medido de verdade — nenhuma página (mais o prompt) passa da altura' {
    $ls = New-Object System.Collections.ArrayList; for ($i = 1; $i -le 80; $i++) { Add-LinhaTela -Destino $ls -Segmentos @((New-SegmentoTela '  ' 'Padrao'), (New-SegmentoTela ('[{0}] opção de teste' -f $i) 'Padrao')) }
    $pg = Split-TelaEmPaginas -Linhas @($ls) -Fixas 0 -Altura 10 -Largura 45; $pg = @($pg)
    (@($pg).Count -ge 10) -and (@($pg | Where-Object { (@($_).Count + 1) -gt 10 }).Count -eq 0) }
Test-Caso -Id 'E4' -Tipo Reproducao 'Páginas: trecho fixo grande demais fica fixo EM PARTE — o título continua em TODAS as páginas (antes só na 1ª); nada é omitido' {
    $ls = New-Object System.Collections.ArrayList
    Add-LinhaTela -Destino $ls -Segmentos @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela 'TITULO FIXO' 'Cyan'))
    for ($i = 1; $i -le 9; $i++) { Add-LinhaTela -Destino $ls -Segmentos @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela ('cabeçalho {0}' -f $i) 'Padrao')) }
    for ($i = 1; $i -le 15; $i++) { Add-LinhaTela -Destino $ls -Segmentos @((New-SegmentoTela '  ' 'Padrao'), (New-SegmentoTela ('[{0}] opção' -f $i) 'Padrao')) }
    $pg = Split-TelaEmPaginas -Linhas @($ls) -Fixas 10 -Altura 14 -Largura 60; $pg = @($pg)
    $todas = @(foreach ($p in $pg) { Get-LinhasTextoT $p }) -join "`n"
    Test-TudoT ([ordered]@{ titulo = (@($pg | Where-Object { @(Find-SegmentoTela -Linhas $_ -Texto 'TITULO FIXO').Count -eq 1 }).Count -eq @($pg).Count)
        nada = (@(1..15 | Where-Object { $todas -notmatch ('\[{0}\] opção' -f $_) }).Count -eq 0) -and (@(1..9 | Where-Object { $todas -notmatch ('cabeçalho {0}' -f $_) }).Count -eq 0)
        cabe = (@($pg | Where-Object { (@($_).Count + 1) -gt 14 }).Count -eq 0) }) }
Test-Caso -Id 'E5' -Tipo Reproducao 'Páginas: nenhuma página começa com a CONTINUAÇÃO de um item (linha recuada sem número, ex.: "(bloqueada)") — o item vai inteiro para a página seguinte' {
    $ls = New-Object System.Collections.ArrayList
    for ($i = 1; $i -le 12; $i++) { Add-LinhaTela -Destino $ls -Segmentos @((New-SegmentoTela '  ' 'Padrao'), (New-SegmentoTela ('[{0}] opção' -f $i) 'Padrao')); Add-LinhaTela -Destino $ls -Segmentos @((New-SegmentoTela '       ' 'Padrao'), (New-SegmentoTela '(bloqueada)' 'Yellow')) }
    $pg = Split-TelaEmPaginas -Linhas @($ls) -Fixas 0 -Altura 8 -Largura 60; $pg = @($pg)
    $inicios = @(foreach ($p in $pg) { @(Get-TextosSegmentos @($p)[0]) -join '' })
    (@($inicios | Where-Object { $_ -cmatch '^\s{3,}\(bloqueada\)' }).Count -eq 0) -and (@($pg | Where-Object { (@($_).Count + 1) -gt 8 }).Count -eq 0) }
Test-Caso -Id 'E6' -Tipo Reproducao 'Título de seção sem espaço ao lado: abaixo vai o texto COMPLETO se couber numa linha, senão o MÉDIO — nunca o completo quebrado com "·" pendurado' {
    $d = New-Object System.Collections.ArrayList
    Add-LinhaTituloSecao -Destino $d -Titulo 'Segurança do dispositivo' -Direita 'Consulta às 14:05 · há 3 min · válida até 14:35 · somente leitura' -DireitaMedia 'Consulta às 14:05 · há 3 min · válida até 14:35' -Largura 60
    $tx = @(Get-LinhasTextoT $d)
    ($d.Count -eq 2) -and ($tx[1] -ceq '   Consulta às 14:05 · há 3 min · válida até 14:35') }
Test-Caso -Id 'E7' -Tipo Reproducao 'Conta longa no cabeçalho: sem espaço ao lado do rótulo, a conta vai INTEIRA para a linha de baixo (antes era partida no meio do nome); nenhuma linha passa da janela' {
    Reset-CenarioT
    $cab = Get-ModeloCabecalhoAtual
    $cab.Identidade = @([pscustomobject]@{ Rotulo = 'Conta (sessão e execução):'; Valor = 'CONTOSO-REGIAO1\administrador.filial'; Nivel = 'Info'; Privilegio = $null })
    $d = New-Object System.Collections.ArrayList
    if (-not (Test-FuncaoExiste 'Add-LinhasCabecalhoProposta')) { return $false }
    Add-LinhasCabecalhoProposta -Destino $d -Modelo $cab -Largura 60
    $tx = @(Get-LinhasTextoT $d)
    (@($tx | Where-Object { $_ -ceq '   CONTOSO-REGIAO1\administrador.filial' }).Count -eq 1) -and (@($d | Where-Object { (Get-LarguraLinhaObj $_) -gt 59 }).Count -eq 0) }
Test-Caso -Id 'E8' -Tipo Reproducao 'Última consulta AD: rodada da seleção que não consultou NENHUMA conta (ADConsultado pedido, StatusConsultaAD NaoConsultada) não substitui a avaliação anterior "Indisponivel" — o alerta continua' {
    $leg = [pscustomobject]@{ StatusConsultaAD = 'Indisponivel'; ColetadaEmSeg = 100.0; Itens = @() }
    $sel = [pscustomobject]@{ StatusConsultaAD = 'NaoConsultada'; ADConsultado = $true; ColetadaEmSeg = 200.0; Itens = @() }
    $m = Get-ModeloUltimaConsultaAD -Selecao $sel -Legado $leg
    [bool]$m -and ("$($m.StatusConsultaAD)" -ceq 'Indisponivel') -and ("$($m.Origem)" -ceq 'Politicas') }
Test-Caso -Id 'E9' -Tipo Reproducao 'Recurso ASCII automático: Test-TelaAscii usa a página de código ORIGINAL do console (guardada antes da troca para UTF-8): 1252 (sem "─") liga; 850 não liga' {
    $antes = $Script:Estado.Contains('CodePageConsoleOriginal'); $v0 = $Script:Estado['CodePageConsoleOriginal']; $env0 = $env:MW_TELA_ASCII; $env:MW_TELA_ASCII = $null
    try { $Script:Estado.CodePageConsoleOriginal = 1252; $a = Test-TelaAscii; $Script:Estado.CodePageConsoleOriginal = 850; $b = Test-TelaAscii }
    finally { $env:MW_TELA_ASCII = $env0; if ($antes) { $Script:Estado.CodePageConsoleOriginal = $v0 } else { $Script:Estado.Remove('CodePageConsoleOriginal') } }
    ($a -eq $true) -and ($b -eq $false) }
Test-Caso -Id 'E10' -Tipo Reproducao 'Windows Server pelo nome do produto: Edição "Windows Server 2022 Standard" (geração deduzida "Windows 10") => "Windows Server 2022" no cabeçalho e no Sistema da opção 7' {
    $amb = [pscustomobject]@{ Geracao = 'Windows 10'; Edicao = 'Windows Server 2022 Standard'; SO = 'Microsoft Windows Server 2022 Standard'; Build = 20348; Computador = 'SRV-01'; Administrador = $true }
    $m = Get-ModeloCabecalho -AppNome 'Manutenção Windows' -Versao '9.9.9' -Ambiente $amb -Modo 'Interativo' -Interface 'Tecnico' -Simulacao $false -ConfigDegradada $false -LogFile ''
    ("$(@($m.Campos)[0].Texto)" -ceq 'Windows Server 2022') -and ("$($m.Sistema)" -cmatch '^Windows Server 2022 build 20348')
}
Test-Caso -Id 'E11' -Tipo Reproducao 'Relatório final: certificados UEFI aguardando reinício DETECTADOS pelo diagnóstico (sem a opção 12) contam como reinício pendente — o relatório não diz mais "não" enquanto a tela diz "Aguardando reinício"' {
    Reset-CenarioT; Set-EstadoFixtura -Fixtura $Script:FxT['UefiAguardandoReinicio']
    $s = New-SnapshotExecucao
    [bool]$s -and ($s.Resultado.ReinicioPendente -eq $true) -and (@($s.Resultado.ReinicioPendenteModulos | Where-Object { "$_" -match 'UEFI' }).Count -eq 1) }
Test-Caso -Id 'E12' -Tipo Regressao 'Relatório final: inventário dos certificados INCOMPLETO (tela "[SEM DADO] Não foi possível verificar"), mesmo com o Registro em 0x4100, NÃO conta como reinício pendente — o relatório não diz "SIM … detectado pelo diagnóstico" enquanto a tela diz que não verificou' {
    Reset-CenarioT; Set-EstadoFixtura -Fixtura $Script:FxT['AcessoNegado']; $Script:ModulosDetalhe.Clear(); $Script:Modulos.Clear()
    $seg = $Script:Estado.Seguranca | Select-Object *
    $seg.CertificadosUEFI = New-FixturaUEFI -Status 'InProgress' -AvailableUpdates 0x4100 -Falhas @('tarefa \Microsoft\Windows\PI\Secure-Boot-Update: Acesso negado.') -Tarefa $null
    $Script:Estado.Seguranca = $seg
    $u = @((Get-ModeloPainelAtual).Itens | Where-Object Chave -eq 'CertificadosUEFI')[0]
    $s = New-SnapshotExecucao
    Test-TudoT ([ordered]@{ cenario = ("$($seg.CertificadosUEFI.Estado.Resultado)" -eq 'PendenteReinicio') -and ($seg.CertificadosUEFI.ConsultaRealizada -ne $true) -and ("$($u.Nivel)" -eq 'SemDado')
        relatorio = [bool]$s -and (@($s.Resultado.ReinicioPendenteModulos | Where-Object { "$_" -match 'UEFI' }).Count -eq 0) }) }
# 7.3.5 — revisão final (revisor A): janelas estreitas — marcador inteiro, item do menu inteiro, fixo que diminui, "·" que
# não cabe e o contexto com um bloco só
function Get-ItemPartidoT { param($Tela)   # '' = todo item do menu numa página só (ou no trecho fixo); senão o primeiro item partido
    $ls = @($Tela.Linhas); $pg = @($Tela.Paginas); $tx = @(Get-LinhasTextoT $ls); $onde = @{}
    for ($p = 0; $p -lt $pg.Count; $p++) { foreach ($x in @($pg[$p])) { for ($k = 0; $k -lt $ls.Count; $k++) { if ([object]::ReferenceEquals($ls[$k], $x)) { $onde[$k] = "$($onde[$k])$p,"; break } } } }
    $ops = @(Get-OpcoesMenuTela -Linhas $ls | Sort-Object Linha); $eh = @{}; foreach ($o in $ops) { $eh[$o.Linha] = $true }
    foreach ($o in $ops) { $f = $o.Linha
        while (($f + 1) -lt $ls.Count -and -not $eh.ContainsKey($f + 1) -and $tx[$f + 1] -match '^\s{2,}\S' -and $tx[$f + 1] -notmatch '^\s*(---|\[Página|\[AVISO\])') { $f++ }
        $ch = @(for ($k = $o.Linha; $k -le $f; $k++) { "$($onde[$k])" }) | Sort-Object -Unique
        if (@($ch).Count -gt 1) { return ('item [{0}] nas páginas {1}' -f $o.Numero, (@($ch) -join ' / ')) } }
    return '' }
Test-Caso -Id 'E13' -Tipo Reproducao 'Linha fluida: o marcador entre colchetes ("[SEM DADO]") não se parte e fica AMARELO quando o bloco quebra; na tela (bloco numa linha, 20–28 colunas) nenhuma linha termina em "[SEM" nem começa com "DADO]"' {
    Reset-CenarioT
    $d = New-Object System.Collections.ArrayList
    Add-LinhaFluida -Destino $d -Blocos @(, @((New-SegmentoTela 'Secure Boot ' 'Padrao'), (New-SegmentoTela '[SEM DADO]' 'Yellow'))) -Largura 22 -Separador '  ' -Recuo 1
    $falhou = { $Script:Estado.DiagnosticoTentativa = [pscustomobject]@{ InicioUtc = [datetime]::UtcNow.AddSeconds(-30); InicioSeg = [double]$Script:FixturaAgoraSeg - 30; Origem = 'Menu'; Concluida = $false; Erro = 'tempo esgotado (teste)' } }
    $partidos = New-Object System.Collections.ArrayList
    foreach ($c in @(@('AcessoNegado', 20, 23, {}), @('CacheAusente', 23, 28, $falhou))) { for ($w = $c[1]; $w -le $c[2]; $w++) {
        $tx = @(Get-LinhasTextoT (Get-TelaE -Nome $c[0] -L $w -A 30 -SemAdm -Preparar $c[3]).Linhas)
        if (@($tx | Where-Object { $_ -cmatch '\[SEM\s*$' -or $_ -cmatch '^\s*DADO\]' }).Count) { [void]$partidos.Add("$($c[0]) $w") } } }
    Test-TudoT ([ordered]@{ inteiroAmarelo = (@(Find-SegmentoTela -Linhas $d -Texto '[SEM DADO]' -Cor 'Yellow').Count -eq 1); largura = (@($d | Where-Object { (Get-LarguraLinhaObj $_) -gt 21 }).Count -eq 0)
        tela = ($partidos.Count -eq 0) }) ('partido em: ' + ($partidos -join ', ')) }
Test-Caso -Id 'E14' -Tipo Reproducao 'Páginas abaixo de 24 colunas (a continuação do menu tem recuo 2): nenhum item do menu é partido entre páginas e cada página cabe na janela (20–23 colunas, alturas 20/30/40, com e sem elevação)' {
    Reset-CenarioT
    $ruins = New-Object System.Collections.ArrayList
    foreach ($w in 20..23) { foreach ($a in 20, 30, 40) { foreach ($sa in $false, $true) {
        $t = Get-TelaE -Nome 'TodosConformes' -L $w -A $a -SemAdm:$sa; $pg = @($t.Paginas)
        if ($pg.Count -lt 2) { [void]$ruins.Add("${w}x$a sem páginas"); continue }
        $x = Get-ItemPartidoT $t; if ($x) { [void]$ruins.Add("${w}x$a$(if ($sa) { ' sem adm' }): $x") }
        if (@($pg | Where-Object { (@($_).Count + 1) -gt $a }).Count) { [void]$ruins.Add("${w}x$a página alta") } } } }
    Test-TudoT ([ordered]@{ inteiros = ($ruins.Count -eq 0) }) (@($ruins | Select-Object -First 4) -join ' | ') }
Test-Caso -Id 'E15' -Tipo Reproducao 'Páginas: com um item do menu maior que o corpo que sobraria, o trecho fixo DIMINUI até o item caber (antes ia a zero): o título fica em TODAS as páginas, nenhum item é partido, nada é omitido e cada página cabe' {
    Reset-CenarioT
    $ls = New-Object System.Collections.ArrayList
    Add-LinhaTela -Destino $ls -Segmentos @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela 'TITULO FIXO' 'Cyan'))
    for ($i = 1; $i -le 9; $i++) { Add-LinhaTela -Destino $ls -Segmentos @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela ('cabeçalho {0}' -f $i) 'Padrao')) }
    for ($i = 1; $i -le 6; $i++) { Add-LinhaTela -Destino $ls -Segmentos @((New-SegmentoTela '  ' 'Padrao'), (New-SegmentoTela ('[{0,2}]' -f $i) 'Padrao'), (New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela 'opção' 'Padrao'))
        foreach ($c in 'parte a', 'parte b', ('fim {0}' -f $i)) { Add-LinhaTela -Destino $ls -Segmentos @((New-SegmentoTela '       ' 'Padrao'), (New-SegmentoTela $c 'Padrao')) } }
    $pg = Split-TelaEmPaginas -Linhas @($ls) -Fixas 10 -Altura 14 -Largura 60; $pg = @($pg)
    $todas = @(foreach ($p in $pg) { Get-LinhasTextoT $p }) -join "`n"
    $partido = @(1..6 | Where-Object { $n = $_; @($pg | Where-Object { (@(Get-LinhasTextoT $_) -join "`n") -cmatch ('\[ {0}\] opção\n\s+parte a\n\s+parte b\n\s+fim {0}' -f $n) }).Count -ne 1 })
    $r = [ordered]@{ titulo = (@($pg).Count -ge 2) -and (@($pg | Where-Object { @(Find-SegmentoTela -Linhas $_ -Texto 'TITULO FIXO').Count -eq 1 }).Count -eq @($pg).Count)
        inteiros = ($partido.Count -eq 0); nada = (@(1..6 | Where-Object { $todas -notmatch ('fim {0}' -f $_) }).Count -eq 0); cabe = (@($pg | Where-Object { (@($_).Count + 1) -gt 14 }).Count -eq 0) }
    foreach ($a in 26, 28, 30) {   # tela real a 24 colunas: o item [13] tem 4 linhas (antes o fixo ia a zero nessas alturas)
        $t = Get-TelaE -Nome 'TodosConformes' -L 24 -A $a; $tp = @($t.Paginas)
        $r["24x$a"] = ($tp.Count -ge 2) -and (@($tp | Where-Object { @(Find-SegmentoTela -Linhas $_ -Texto 'Manutenção Windows' -Cor 'Cyan').Count -eq 1 }).Count -eq $tp.Count) -and
                      (-not (Get-ItemPartidoT $t)) -and (@($tp | Where-Object { (@($_).Count + 1) -gt $a }).Count -eq 0) }
    Test-TudoT $r }
Test-Caso -Id 'E16' -Tipo Regressao 'Linha fluida: o "·" solto só fica com a palavra anterior quando CABE nela — palavra com a largura útil (ou útil − 1) seguida de " · " não gera linha maior que a janela; nada se perde' {
    $ruins = New-Object System.Collections.ArrayList
    foreach ($w in 20, 30, 40) { foreach ($tam in ($w - 3), ($w - 2)) {
        $d = New-Object System.Collections.ArrayList
        Add-LinhaFluida -Destino $d -Blocos @(, @((New-SegmentoTela 'Rótulo: ' 'Padrao'), (New-SegmentoTela (('x' * $tam) + ' · fim') 'Yellow'))) -Largura $w -Separador '   ' -Recuo 1
        $tx = @(Get-LinhasTextoT $d) -join ' '
        if (@($d | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) }).Count -or $tx -notmatch ('x{{{0}}}' -f $tam) -or $tx -notmatch '·' -or $tx -notmatch 'fim') { [void]$ruins.Add("L=$w palavra de $tam") } } }
    Test-TudoT ([ordered]@{ largura = ($ruins.Count -eq 0) }) ($ruins -join ', ') }
Test-Caso -Id 'E17' -Tipo Reproducao 'Cabeçalho compacto com UM bloco de contexto (SYSTEM na sessão 0, grupo de trabalho): rótulo e valor juntos e em cinza — "Domínio da máquina: grupo de trabalho WORKGROUP", nunca "Domínio da máquina:  | grupo de trabalho"' {
    Reset-CenarioT
    $prep = { $Script:Estado.Identidade = (New-FixturaIdentidade -SessionId 0 -ContaExecucao 'NT AUTHORITY\SYSTEM') }
    $r = [ordered]@{}
    foreach ($tam in @(@(80, 25), @(60, 30))) {
        $t = Get-TelaE -Nome 'TodosConformes' -L $tam[0] -A $tam[1] -Preparar $prep; $tx = @(Get-LinhasTextoT $t.Linhas)
        $r["$($tam[0])x$($tam[1])"] = (@($tx | Where-Object { $_ -ceq ' Domínio da máquina: grupo de trabalho WORKGROUP' }).Count -eq 1) -and (@($tx | Where-Object { $_ -match ':\s+\|\s' }).Count -eq 0) -and
                                      (@(Find-SegmentoTela -Linhas $t.Linhas -Texto 'grupo de trabalho WORKGROUP' -Cor 'DarkGray').Count -eq 1) }
    Test-TudoT $r }
# 7.3.5 — verificação das correções (revisores A2 e D): fixo que diminui também com o cabeçalho inteiro, colchete longo,
# aviso de janela estreita depois do título
function Get-FixoT { param($Tela)   # linhas do topo que são o MESMO objeto em todas as páginas (o trecho fixo)
    $pg = @($Tela.Paginas); if ($pg.Count -lt 2) { return 0 }; $k = 0
    while ($true) { $x = $null; foreach ($p in $pg) { $pl = @($p); if ($k -ge $pl.Count) { return $k }; if ($null -eq $x) { $x = $pl[$k] } elseif (-not [object]::ReferenceEquals($x, $pl[$k])) { return $k } }; $k++ } }
Test-Caso -Id 'E18' -Tipo Reproducao 'Páginas: com o cabeçalho INTEIRO cabendo no trecho fixo mas o maior item do menu maior que o corpo que sobraria, o fixo também diminui até o item caber — nenhum item partido (ModoSimulacao 20x40, IdentidadeLonga 24x40; com e sem elevação)' {
    Reset-CenarioT
    $ruins = New-Object System.Collections.ArrayList
    foreach ($c in @(@('ModoSimulacao', 20, 40), @('IdentidadeLonga', 24, 40))) { foreach ($sa in $false, $true) {
        $t = Get-TelaE -Nome $c[0] -L $c[1] -A $c[2] -SemAdm:$sa; $pg = @($t.Paginas); $id = '{0} {1}x{2}{3}' -f $c[0], $c[1], $c[2], $(if ($sa) { ' sem adm' })
        if ($pg.Count -lt 2) { [void]$ruins.Add("$id sem páginas"); continue }
        $x = Get-ItemPartidoT $t; if ($x) { [void]$ruins.Add("${id}: $x") }
        if (@($pg | Where-Object { (@($_).Count + 1) -gt $c[2] }).Count) { [void]$ruins.Add("${id}: página alta") } } }
    Test-TudoT ([ordered]@{ inteiros = ($ruins.Count -eq 0) }) (@($ruins | Select-Object -First 4) -join ' | ') }
Test-Caso -Id 'E19' -Tipo Reproducao 'Linha fluida: texto entre colchetes MAIOR que a linha quebra por palavra, sem partir palavra no meio (a 7.3.4 cortava assim a frase entre colchetes), e "[" sem "]" no mesmo segmento não cola o resto; nenhuma linha passa da janela' {
    $ruins = New-Object System.Collections.ArrayList
    foreach ($txt in '[aviso: texto muito longo que passa da linha inteira sem parar]', '[aberto sem fechar e mais palavras aqui depois') { foreach ($w in 20, 24, 30) {
        $d = New-Object System.Collections.ArrayList
        Add-LinhaFluida -Destino $d -Blocos @(, @((New-SegmentoTela 'Situação: ' 'Padrao'), (New-SegmentoTela $txt 'Yellow'))) -Largura $w -Separador '   ' -Recuo 1
        $pal = @((@(Get-LinhasTextoT $d) -join ' ') -split '\s+' | Where-Object { $_ })
        $falta = @(($txt -split ' ') | Where-Object { $pal -cnotcontains $_ })
        if ($falta.Count -or @($d | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) }).Count) { [void]$ruins.Add(('L={0} "{1}…": {2}' -f $w, $txt.Substring(0, 12), ($falta -join ','))) } } }
    Test-TudoT ([ordered]@{ palavras = ($ruins.Count -eq 0) }) ($ruins -join ' | ') }
Test-Caso -Id 'E20' -Tipo Regressao 'Abaixo de 40 colunas o aviso de janela estreita vem DEPOIS do título: o trecho fixo das páginas, quando existe, começa pelo título (nunca só o aviso, que repetia 2 linhas e criava páginas sem ganho); o aviso continua na tela' {
    Reset-CenarioT
    $ruins = New-Object System.Collections.ArrayList
    foreach ($c in @(@('IdentidadeLonga', 25, 12), @('IdentidadeLonga', 28, 11), @('IdentidadeLonga', 30, 11), @('TodosConformes', 22, 14), @('TodosConformes', 24, 13))) {
        $t = Get-TelaE -Nome $c[0] -L $c[1] -A $c[2] -SemAdm; $pg = @($t.Paginas); $k = Get-FixoT $t; $id = '{0} {1}x{2}' -f $c[0], $c[1], $c[2]
        if ($pg.Count -lt 2) { [void]$ruins.Add("$id sem páginas"); continue }
        if ($k -gt 0 -and @(Find-SegmentoTela -Linhas @(, @($pg[0])[0]) -Texto 'Manutenção Windows' -Cor 'Cyan').Count -ne 1) { [void]$ruins.Add("${id}: fixo de $k linha(s) sem o título no topo") }
        if (-not ((@(Get-LinhasTextoT $t.Linhas) -join ' ') -replace '\s+', ' ').Contains('[AVISO] Janela estreita')) { [void]$ruins.Add("${id}: sem o aviso") } }
    Test-TudoT ([ordered]@{ fixoComTitulo = ($ruins.Count -eq 0) }) ($ruins -join ' | ') }
}

Reset-TodosMocks
$codigoSaida735 = Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp   # a sandbox da suíte não fica no TEMP de quem roda os testes
exit $codigoSaida735
