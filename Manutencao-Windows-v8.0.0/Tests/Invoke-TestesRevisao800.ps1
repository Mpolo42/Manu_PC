#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 8.0.0 — pedido do usuário: analisar o StationCare Enterprise e o painel-suporte-ti, incluir os elementos
    no projeto como versão 8 e refatorar o código "sem retirar nenhuma função", com a parte visual, a qualidade do
    código e as funções para o analista de suporte. Esta suíte cobre a INTEGRAÇÃO: paridade com a 7.3.7 (nenhuma
    função retirada; o que mudou é EXATAMENTE o declarado, e as mudanças "só documentação" não tocam o código),
    linhagem, versão e documentação, o menu Técnico (0–19 e "?"), a linha de comando e o menu Doméstico sem mudança,
    a configuração (71 chaves, nenhuma nova) e a reprodução dos achados B1–B9 da 7.3.7. O comportamento das opções
    17, 18 e 19, do índice, do guia e do snapshot 7 está na Analise800 e na Atendimento800; as metas de qualidade do
    código, na Qualidade800. Portátil: só fixturas, dublês e AST — nada do Windows real é lido nem alterado.

.DESCRIPTION
    Grupos:
      V  paridade com a 7.3.7 (impressao-funcoes-v7.3.7.json): as 527 funções presentes; UMA assinatura alterada
         (Get-ModeloEstadoTela: só o -Saude opcional no fim); corpos alterados = os 94 declarados — os 65
         "documentação:" com o CÓDIGO igual (tokens sem comentários) e os 29 demais com o código alterado —; as 128
         funções novas (76 "pura:" na lista de pureza); as 14 constantes declaradas; 67 partes, as 21 novas logo
         depois da declarada; as 101 movidas na parte de destino; toda parte com até 600 linhas; FileList;
      L  linhagem (8.0.0 deriva da 7.3.7-diagnosticos-leitura; ZIP de origem com o hash exato), versão coerente em
         todas as fontes, a documentação (README, CHANGELOG, roteiro AN, GUIA-DO-ANALISTA.md) e a base de paridade
         (a impressão e a lista de nomes da 7.3.7, do mesmo ZIP);
      M  menu Técnico: sete grupos, 0–19 uma vez cada, as [ADM] iguais, o grupo Atendimento (17, 18 e 19, sem
         [ADM]); o menu REAL despacha 17, 18 e 19 (com e sem elevação, sem UAC), "?", "?N" e "? N" para o guia e
         recusa o resto ("de 0 a 19"); a linha de comando e o menu Doméstico sem mudança;
      C  configuração: 71 chaves com a definição IGUAL (nenhuma nova); Config\config.json carregado sem erro nem aviso;
      B  achados da 7.3.7: B1 apps da Store no Windows Update, B2 unidade virtual, B3 bateria numa linha só, B4 DNS
         repetido, B5 agendamento por política, B6 resultado não gravado reprova, B7 [Math]::Max(0.0, …), B8 log do
         New-Pacote e B9 o comentário do New-BundleModulo.
    Tipos: Reproducao (falha na 7.3.7 — controle negativo), Positivo, Regressao, Contrato.

.EXAMPLE
    .\Invoke-TestesRevisao800.ps1
    .\Invoke-TestesRevisao800.ps1 -Grupos V,L
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('V', 'L', 'M', 'C', 'B'),
    [switch]$Detalhado
)

$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Revisao800'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('V', 'L', 'M', 'C', 'B') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw800revisao'
# um erro que interrompe a suíte também apaga a sandbox (como as suítes da 7.3.7)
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
$Script:Rel800 = '8.0.0-analista-suporte'
$Script:AgoraT = [datetime]::SpecifyKind([datetime]'2026-12-09T12:00:00', [DateTimeKind]::Utc)
# 0–19 obrigatórias; um release posterior que acrescente opções as declara em Get-AcrescimosContrato (Harness)
$Script:OpcoesT = (@(@(0..19) + @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath | Where-Object { $_ -gt 19 })) | Sort-Object -Unique) -join ','

function Reset-CenarioT {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear()
    Set-EstadoFixtura -Fixtura $Script:FxT['TodosConformes']
    $Script:NaoPausar = $true; $Script:Silencioso = $true; $Script:PaginaTela = 0
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false; $Script:Estado.DestrutivoBloqueado = $false
    Set-Mock 'Clear-Host' { Add-Chamada 'Limpou' }
    Set-Mock 'Start-Sleep' { param($Seconds, $Milliseconds) }
    # gravação em disco: nenhuma tela desta suíte grava; se gravar, fica registrado (e o caso reprova)
    Set-Mock 'Set-Content' { Add-Chamada 'Gravou:Set-Content' }; Set-Mock 'Add-Content' { Add-Chamada 'Gravou:Add-Content' }; Set-Mock 'Out-File' { Add-Chamada 'Gravou:Out-File' }
    $Script:DimT = [pscustomobject]@{ Largura = 120; Altura = 40 }
    Set-Mock 'Get-DimensoesConsole' { $Script:DimT }
}
function Test-TudoT { param([System.Collections.IDictionary]$Partes, [string]$Diag = '')
    $ruins = @($Partes.Keys | Where-Object { -not $Partes[$_] })
    if ($ruins.Count) { Write-Host ('      falhou: {0}{1}' -f ($ruins -join ', '), $(if ($Diag) { ' | ' + $Diag } else { '' })) -ForegroundColor Yellow }
    return ($ruins.Count -eq 0) }
# leitura do operador: fila de OBJETOS ($null = fim da entrada); fila vazia => $null; além do limite => exceção (laço)
function Set-LeiturasT { param([object[]]$R = @(), [int]$Limite = 12)
    $Script:FilaLeituraT = New-Object System.Collections.Queue; foreach ($x in @($R)) { $Script:FilaLeituraT.Enqueue($x) }
    $Script:LeiturasT = 0; $Script:LimiteLeiturasT = $Limite
    Set-Mock 'Read-Host' { param($Prompt) $Script:LeiturasT++; Add-Chamada 'Leitura'
        if ($Script:LeiturasT -gt $Script:LimiteLeiturasT) { throw 'LACO: a pergunta foi repetida depois do fim da entrada' }
        if ($Script:FilaLeituraT.Count) { return $Script:FilaLeituraT.Dequeue() }; return $null } }
# SHA-256 (UTF-8, quebras normalizadas para LF) — o MESMO cálculo da impressão da 7.3.7 (New-ImpressaoFuncoes)
function Get-HashTexto800T { param([string]$Texto)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n", "`n"))))).Replace('-', '') } finally { $sha.Dispose() } }
# o código sem comentários nem quebras de linha: os textos dos tokens, separados por U+001F (o campo Codigo da impressão)
function Get-TextoCodigo800T { param([string]$Texto)
    $tk = $null; $er = $null
    [void][System.Management.Automation.Language.Parser]::ParseInput($Texto, [ref]$tk, [ref]$er)
    return ((@($tk | Where-Object { "$($_.Kind)" -notin @('Comment', 'NewLine', 'LineContinuation', 'EndOfInput') } | ForEach-Object { $_.Text })) -join [string][char]0x1F) }
# a definição de uma função do código testado (AST), pelo nome
function Get-FuncaoAstT { param([string]$Nome)
    (Get-AstCodigo -Caminho $ScriptPath).Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq $Nome }, $true) }
# partes do módulo na ordem de carga: fonte = Privado\*.ps1; pacote = as regiões do .psm1 empacotado (o texto de cada
# arquivo, conferido pelo hash na montagem) — as mesmas asserções valem nos dois
function Get-PartesModuloT {
    $partes = [ordered]@{}; $arqs = @(Get-ArquivosFuncoesModulo -Caminho $ScriptPath)
    if ($arqs.Count -eq 1 -and $arqs[0] -like '*.psm1') {
        . (Join-Path $raiz 'Tools\New-BundleModulo.ps1') -SomenteFuncoes
        foreach ($b in @(Get-RegioesBundle -Texto (Get-TextoNormalizado ([IO.File]::ReadAllText($arqs[0]))))) { $partes[$b.Nome] = "$($b.Texto)" }
    } else { foreach ($a in $arqs) { $partes[[IO.Path]::GetFileName($a)] = [IO.File]::ReadAllText($a) } }
    return $partes }
function Get-AchT { param($Lista, [string]$Nivel = '', [string]$Padrao = '') @(@($Lista) | Where-Object { $_ -and (-not $Nivel -or "$($_.Nivel)" -ceq $Nivel) -and (-not $Padrao -or "$($_.Texto)" -cmatch $Padrao) }) }

# =============================================================================
#  V — PARIDADE COM A 7.3.7
# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.3.7 (527 FUNÇÕES, ASSINATURAS, CÓDIGO, CONSTANTES, ESTRUTURA) ===' -ForegroundColor Cyan
$Script:Base800 = [IO.File]::ReadAllText((Join-Path $raizTestes 'impressao-funcoes-v7.3.7.json')) | ConvertFrom-Json
function Get-ImpressaoAtual800T {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $fn = [ordered]@{}; $cod = [ordered]@{}; $assin = [ordered]@{}; $params = @{}; $atrTextos = [ordered]@{}; $atr = [ordered]@{}
    foreach ($f in @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))) {
        $fn[$f.Name] = Get-HashTexto800T $f.Extent.Text
        $cod[$f.Name] = Get-HashTexto800T (Get-TextoCodigo800T $f.Extent.Text)
        $p = if ($f.Body.ParamBlock) { @($f.Body.ParamBlock.Parameters) } else { @($f.Parameters) }
        $params[$f.Name] = $p
        $assin[$f.Name] = Get-HashTexto800T ((@($p | ForEach-Object { $_.Extent.Text -replace '\s+', ' ' })) -join ' | ')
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
    foreach ($k in $atrTextos.Keys) { $atr[$k] = Get-HashTexto800T $atrTextos[$k] }
    [pscustomobject]@{ Funcoes = $fn; Codigo = $cod; Assinaturas = $assin; Parametros = $params; Atribuicoes = $atr }
}
$Script:Atual800 = Get-ImpressaoAtual800T
$Script:Decl800 = $Script:AlteracoesDeclaradasPorVersao[$Script:Rel800]
$Script:Novas800 = $Script:FuncoesNovasPorVersao[$Script:Rel800]

Test-Caso -Id 'V1' -Tipo Contrato 'Nenhuma das 527 funções da 7.3.7 foi retirada; as assinaturas IGUAIS menos UMA, declarada com "ASSINATURA:" — Get-ModeloEstadoTela, com os parâmetros da 7.3.7 (o mesmo texto) seguidos SÓ do -Saude novo, opcional ($null): as chamadas antigas continuam valendo' {
    $base = $Script:Base800; $atual = $Script:Atual800; $decl = $Script:Decl800
    if (-not $decl) { return $false }
    $faltam = @($base.Funcoes.PSObject.Properties.Name | Where-Object { -not $atual.Funcoes.Contains($_) })
    $assin = @($base.Assinaturas.PSObject.Properties | Where-Object { $atual.Assinaturas.Contains($_.Name) -and $atual.Assinaturas[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $postAlt = Get-AlteracoesPosteriores -Versao $Script:Rel800
    $declAssin = @($decl.Keys | Where-Object { "$($decl[$_])" -cmatch '^ASSINATURA:' })
    $fora = @($assin | Where-Object { $declAssin -notcontains $_ -and -not ($postAlt.Contains($_) -and "$($postAlt[$_])" -cmatch ': ASSINATURA:') })
    # Get-ModeloEstadoTela: os parâmetros da 7.3.7 (o mesmo hash) e, no fim, -Saude sem Mandatory e com padrão $null
    $pm = @($atual.Parametros['Get-ModeloEstadoTela'])
    $antes = @($pm | Select-Object -First ([Math]::Max(0, $pm.Count - 1))); $ult = $pm | Select-Object -Last 1
    $hAntes = Get-HashTexto800T ((@($antes | ForEach-Object { $_.Extent.Text -replace '\s+', ' ' })) -join ' | ')
    $mudouDepois = $postAlt.Contains('Get-ModeloEstadoTela') -and "$($postAlt['Get-ModeloEstadoTela'])" -cmatch ': ASSINATURA:'
    $saude = [bool]$ult -and ("$($ult.Name.VariablePath.UserPath)" -ceq 'Saude') -and ($null -ne $ult.DefaultValue) -and ("$($ult.DefaultValue.Extent.Text)" -ceq '$null') -and
             -not @($ult.Attributes | Where-Object { "$($_.Extent.Text)" -match '(?i)Mandatory' }).Count -and ($hAntes -ceq "$($base.Assinaturas.'Get-ModeloEstadoTela')")
    Test-TudoT ([ordered]@{ base527 = ($base.Total -eq 527) -and (@($base.Funcoes.PSObject.Properties).Count -eq 527) -and (@($base.Codigo.PSObject.Properties).Count -eq 527)
        nenhumaRetirada = ($faltam.Count -eq 0)
        umaAssinatura = (($declAssin -join ',') -ceq 'Get-ModeloEstadoTela') -and ($assin -contains 'Get-ModeloEstadoTela') -and ($fora.Count -eq 0)
        soAcrescimo = $mudouDepois -or $saude }) ('faltam: {0} | assinaturas alteradas: {1}' -f ($faltam -join ','), ($assin -join ',')) }

Test-Caso -Id 'V2' -Tipo Contrato 'Corpos alterados contra a 7.3.7 = EXATAMENTE os 94 declarados para 8.0.0-analista-suporte, cada um com motivo: os 65 "documentação:" com o CÓDIGO igual (a mesma sequência de tokens sem comentários: só ajuda e o motivo dos catch vazios) e os 29 outros com o código de fato alterado; funções novas = exatamente as 128 declaradas; 655 funções' {
    $base = $Script:Base800; $atual = $Script:Atual800; $decl = $Script:Decl800; $novasDecl = $Script:Novas800
    if (-not $decl -or $null -eq $novasDecl) { return $false }
    $mudaram = @($base.Funcoes.PSObject.Properties | Where-Object { $atual.Funcoes.Contains($_.Name) -and $atual.Funcoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $novas = @($atual.Funcoes.Keys | Where-Object { -not $base.Funcoes.PSObject.Properties[$_] })
    $postAlt = Get-AlteracoesPosteriores -Versao $Script:Rel800; $postNovas = Get-FuncoesNovasPosteriores -Versao $Script:Rel800
    $ruins = @($mudaram | Where-Object { -not $decl.Contains($_) -and -not $postAlt.Contains($_) }) + @($decl.Keys | Where-Object { $mudaram -notcontains $_ -or -not "$($decl[$_])".Trim() }) +
             @($novas | Where-Object { -not $novasDecl.Contains($_) -and -not $postNovas.Contains($_) }) + @($novasDecl.Keys | Where-Object { $novas -notcontains $_ -or -not "$($novasDecl[$_])".Trim() })
    $doc = @($decl.Keys | Where-Object { "$($decl[$_])" -cmatch '^documentação:' }); $codigo = @($decl.Keys | Where-Object { $doc -notcontains $_ })
    # só comentários: o código (tokens) igual ao da 7.3.7 — a não ser que um release posterior declare outra mudança
    $docMudou = @($doc | Where-Object { -not $postAlt.Contains($_) -and $atual.Codigo[$_] -cne "$($base.Codigo.$_)" })
    $codIgual = @($codigo | Where-Object { $atual.Codigo[$_] -ceq "$($base.Codigo.$_)" })
    Test-TudoT ([ordered]@{ declaradas = ($ruins.Count -eq 0); noventaEQuatro = ($decl.Count -eq 94) -and ($doc.Count -eq 65) -and ($codigo.Count -eq 29)
        documentacaoSemCodigo = ($docMudou.Count -eq 0); codigoAlterado = ($codIgual.Count -eq 0); centoEVinteEOitoNovas = ($novasDecl.Count -eq 128)
        total = ($atual.Funcoes.Count -eq (655 + @($postNovas.Keys | Where-Object { $novas -contains $_ -and -not $novasDecl.Contains($_) }).Count)) }) `
        ('divergentes: {0} | "documentação:" com código alterado: {1} | código declarado e igual: {2} | total {3}' -f ($ruins -join ','), ($docMudou -join ','), ($codIgual -join ','), $atual.Funcoes.Count) }

Test-Caso -Id 'V3' -Tipo Contrato 'Constantes de primeiro nível: nenhuma removida; alteradas ou novas = exatamente as 14 declaradas — 5 alteradas ($Script:Versao, $Script:Estado, $Script:EsquemaSnapshot, $Script:FuncoesPurasTela e $Script:CamposIdentidadeTelemetria) e 9 novas (as declaradas "nova") —; os códigos de saída ($Script:ExitCode), as tarefas e o resto IGUAIS; a lista de pureza com 241 nomes = 76 novos + 165 da 7.3.7' {
    $base = $Script:Base800; $atual = $Script:Atual800
    $decl = $Script:AtribuicoesPorVersao[$Script:Rel800]; if (-not $decl -or $null -eq $Script:Novas800) { return $false }
    $faltam = @($base.Atribuicoes.PSObject.Properties.Name | Where-Object { -not $atual.Atribuicoes.Contains($_) })
    $alteradas = @($base.Atribuicoes.PSObject.Properties | Where-Object { $atual.Atribuicoes.Contains($_.Name) -and $atual.Atribuicoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $novas = @($atual.Atribuicoes.Keys | Where-Object { -not $base.Atribuicoes.PSObject.Properties[$_] })
    $postAtr = Get-AtribuicoesPosteriores -Versao $Script:Rel800
    $ruins = @(@($alteradas) + @($novas) | Where-Object { -not $decl.Contains($_) -and -not $postAtr.Contains($_) }) + @($decl.Keys | Where-Object { (@($alteradas) + @($novas)) -notcontains $_ -or -not "$($decl[$_])".Trim() })
    $declNovas = @($decl.Keys | Where-Object { "$($decl[$_])" -cmatch '^nova\b' })
    $classe = (@($declNovas | Where-Object { $novas -notcontains $_ }).Count -eq 0) -and (@($decl.Keys | Where-Object { $declNovas -notcontains $_ -and $alteradas -notcontains $_ }).Count -eq 0)
    $puras = @($Script:Novas800.Keys | Where-Object { "$($Script:Novas800[$_])" -cmatch '^pura:' })
    $antigasPuras = @($Script:FuncoesPurasTela | Where-Object { $puras -notcontains $_ })
    $postNovas = Get-FuncoesNovasPosteriores -Versao $Script:Rel800
    Test-TudoT ([ordered]@{ nenhumaFalta = ($faltam.Count -eq 0); exatas = ($ruins.Count -eq 0); quatorze = ($decl.Count -eq 14) -and ($declNovas.Count -eq 9) -and $classe
        saidaIgual = $atual.Atribuicoes.Contains('$Script:ExitCode') -and ($atual.Atribuicoes['$Script:ExitCode'] -ceq "$($base.Atribuicoes.'$Script:ExitCode')")
        pureza = ($puras.Count -eq 76) -and (@($puras | Where-Object { $Script:FuncoesPurasTela -notcontains $_ }).Count -eq 0) -and
                 (@($antigasPuras | Where-Object { -not $base.Funcoes.PSObject.Properties[$_] -and -not $postNovas.Contains($_) }).Count -eq 0) -and
                 (@($Script:FuncoesPurasTela).Count -eq (241 + @($antigasPuras | Where-Object { $postNovas.Contains($_) }).Count)) }) `
        ('faltam: {0} | divergentes: {1} | novas: {2} | pureza: {3}' -f ($faltam -join ','), ($ruins -join ','), ($novas -join ','), @($Script:FuncoesPurasTela).Count) }

Test-Caso -Id 'V4' -Tipo Contrato 'Estrutura: 67 partes; as 21 novas, cada uma LOGO DEPOIS da parte declarada (EstruturaPorVersao, com motivo), na ordem de carga; as 101 funções movidas na parte de destino e não mais na de origem; cada função definida UMA vez; as 128 novas presentes; os "pura:" na lista de pureza e as demais novas fora dela; TODA parte com no máximo 600 linhas' {
    $partes = Get-PartesModuloT
    $est = $Script:EstruturaPorVersao[$Script:Rel800]; $novasDecl = $Script:Novas800
    if (-not $est -or $null -eq $novasDecl -or $partes.Count -eq 0) { return $false }
    $nomes = [string[]]@($partes.Keys)
    $fnPorParte = [ordered]@{}; $onde = @{}; $repetidas = New-Object System.Collections.ArrayList
    foreach ($k in $nomes) { $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseInput($partes[$k], [ref]$tk, [ref]$er)
        $fnPorParte[$k] = @($a.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false) | ForEach-Object { $_.Name })
        foreach ($f in $fnPorParte[$k]) { if ($onde.ContainsKey($f)) { [void]$repetidas.Add($f) } else { $onde[$f] = $k } } }
    $postArq = @((Get-EstruturaPosterior -Versao $Script:Rel800).ArquivosNovos.Keys)
    $ad = $est.ArquivosNovos
    $foraDeOrdem = @($ad.Keys | Where-Object { $i = [Array]::IndexOf($nomes, $_); $j = [Array]::IndexOf($nomes, "$($ad[$_].Depois)")
        ($i -lt 0) -or ($j -lt 0) -or ($i -ne $j + 1) -or -not "$($ad[$_].Motivo)".Trim() })
    $movRuins = @($est.Movidas.Keys | Where-Object { $m = $est.Movidas[$_]
        -not $partes.Contains("$($m.De)") -or -not $partes.Contains("$($m.Para)") -or (@($fnPorParte["$($m.Para)"]) -cnotcontains $_) -or (@($fnPorParte["$($m.De)"]) -ccontains $_) })
    $ausentes = @($novasDecl.Keys | Where-Object { -not $onde.ContainsKey($_) })
    $puras = @($novasDecl.Keys | Where-Object { "$($novasDecl[$_])" -cmatch '^pura:' }); $naoPuras = @($novasDecl.Keys | Where-Object { $puras -notcontains $_ })
    $grandes = @($nomes | Where-Object { @(("$($partes[$_])".TrimEnd("`r", "`n") -split "`r?`n")).Count -gt 600 })
    Test-TudoT ([ordered]@{ sessentaESete = ($partes.Count -eq (67 + @($postArq | Where-Object { -not $ad.Contains($_) }).Count)); vinteEUma = ($ad.Count -eq 21) -and ($foraDeOrdem.Count -eq 0)
        movidas = ($est.Movidas.Count -eq 101) -and ($movRuins.Count -eq 0); umaVez = ($repetidas.Count -eq 0); novas = ($ausentes.Count -eq 0)
        pureza = (@($puras | Where-Object { $Script:FuncoesPurasTela -notcontains $_ }).Count -eq 0) -and (@($naoPuras | Where-Object { $Script:FuncoesPurasTela -contains $_ }).Count -eq 0)
        teto = ($grandes.Count -eq 0) }) ('{0} partes | fora de ordem: {1} | movidas divergentes: {2} | repetidas: {3} | ausentes: {4} | acima de 600: {5}' -f $partes.Count, ($foraDeOrdem -join ','),
            ($movRuins -join ','), ($repetidas -join ','), ($ausentes -join ','), ($grandes -join ',')) }

Test-Caso -Id 'V5' -Tipo Contrato 'Manifesto do módulo: na FONTE, FileList = ManutencaoWindows.psd1, ManutencaoWindows.psm1 e as 67 partes de Privado na ordem de carga do .psm1, iguais ao disco (as 21 novas nas posições declaradas); no PACOTE (um .psm1 só), FileList = .psd1 + .psm1' {
    $man = Import-PowerShellDataFile -LiteralPath (Join-Path $raiz 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1')
    $fl = @(@($man.FileList) | ForEach-Object { "$_" })
    $arqs = @(Get-ArquivosFuncoesModulo -Caminho $ScriptPath); $pacote = ($arqs.Count -eq 1 -and $arqs[0] -like '*.psm1')
    $esp = @('ManutencaoWindows.psd1', 'ManutencaoWindows.psm1') + @(if (-not $pacote) { $arqs | ForEach-Object { 'Privado\' + [IO.Path]::GetFileName($_) } })
    $pasta = Join-Path $raiz 'Modulo\ManutencaoWindows\Privado'
    $disco = @(if ([IO.Directory]::Exists($pasta)) { [IO.Directory]::GetFiles($pasta, '*.ps1') | ForEach-Object { 'Privado\' + [IO.Path]::GetFileName($_) } })
    $est = $Script:EstruturaPorVersao[$Script:Rel800]; if (-not $est) { return $false }
    $postArq = @((Get-EstruturaPosterior -Versao $Script:Rel800).ArquivosNovos.Keys | Where-Object { -not $est.ArquivosNovos.Contains($_) })
    $posicoes = @($est.ArquivosNovos.Keys | Where-Object { $i = [Array]::IndexOf([string[]]$fl, 'Privado\' + $_); $j = [Array]::IndexOf([string[]]$fl, 'Privado\' + $est.ArquivosNovos[$_].Depois); ($i -lt 0) -or ($i -ne $j + 1) })
    Test-TudoT ([ordered]@{ fileList = (($fl -join '|') -ceq ($esp -join '|'))
        fonte = $pacote -or (($fl.Count -eq (2 + 67 + $postArq.Count)) -and ($posicoes.Count -eq 0) -and (@($disco | Where-Object { $fl -notcontains $_ }).Count -eq 0) -and ($disco.Count -eq ($fl.Count - 2)))
        pacote = (-not $pacote) -or ((($fl -join '|') -ceq 'ManutencaoWindows.psd1|ManutencaoWindows.psm1') -and ($disco.Count -eq 0)) }) ('FileList: {0} itens (esperado {1}); no disco: {2}; fora de posição: {3}' -f $fl.Count, $esp.Count, $disco.Count, ($posicoes -join ',')) }
}

# =============================================================================
#  L — LINHAGEM, VERSÃO, DOCUMENTAÇÃO E BASE DE PARIDADE
# =============================================================================
if (Test-Grupo 'L') {
Write-Host ''; Write-Host '=== L — LINHAGEM, VERSÃO, DOCUMENTAÇÃO E BASE DE PARIDADE 8.0.0 ===' -ForegroundColor Cyan
$Script:Zip737T = '9AA053E961D4159D4091812279058F697F18445F6E2CC0B7B112244F965A5F2E'
Test-Caso -Id 'L1' -Tipo Contrato 'Linhagem: 8.0.0-analista-suporte (pai 7.3.7-diagnosticos-leitura) no manifesto; o atual é ele ou um descendente estrito; com a 8.0.0 atual, a origem é o ZIP da 7.3.7 com o hash EXATO; descende da 7.3.7, 7.3.6, 7.3.5, 7.3.4, 7.3.0-refatoracao e 7.12.0' {
    $m = Get-ManifestoLinhagem $raiz
    if (-not $m) { return $false }
    $no = @($m.Releases | Where-Object { $_.Id -ceq $Script:Rel800 }); $eh = ($m.Atual.Id -ceq $Script:Rel800)
    Test-TudoT ([ordered]@{
        no800 = ($no.Count -eq 1) -and ($no[0].Versao -ceq '8.0.0') -and ($no[0].Pai -ceq '7.3.7-diagnosticos-leitura')
        atual = $eh -or (Test-AncestralidadeRelease $m $m.Atual.Id $Script:Rel800 -Estrita)
        origem = ("$($m.OrigemAtual.Id)" -ceq "$($m.Atual.Pai)") -and ("$($m.OrigemAtual.ZipSha256)" -cmatch '^[0-9A-F]{64}$') -and $(if ($eh) {
                     ("$($m.OrigemAtual.Arquivo)" -ceq 'Manutencao-Windows-v7.3.7.zip') -and ("$($m.OrigemAtual.Versao)" -ceq '7.3.7') -and ("$($m.OrigemAtual.ZipSha256)" -ceq $Script:Zip737T) } else { $true })
        descende = (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.7-diagnosticos-leitura' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.6-rede-impressao' -Estrita) -and
                   (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.5-cabecalho-proposta' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.4-sem-travas' -Estrita) -and
                   (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.0-refatoracao-7.12.0' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.12.0' -Estrita) }) ('origem: {0} {1} {2}' -f $m.OrigemAtual.Id, $m.OrigemAtual.Arquivo, $m.OrigemAtual.ZipSha256) }

Test-Caso -Id 'L2' -Tipo Contrato 'Versão do release atual (8.0.0 ou descendente) coerente em TODAS as fontes: $Script:Versao, manifesto (ModuleVersion, ReleaseIdentity, ReleaseNotes -> CHANGELOG existente), .bat (2x), config.json, README, .NOTES, config.schema.json ($id) e Tools\pontos-de-mutacao.json (Versao e ReleaseIdentity)' {
    $v = "$Script:Versao"; $ve = [regex]::Escape($v); $m = Get-ManifestoLinhagem $raiz
    $man = Import-PowerShellDataFile -LiteralPath (Join-Path $raiz 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1')
    $bat = [IO.File]::ReadAllText((Join-Path $raiz 'Manutencao-Windows.bat')); $cfg = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.json'))
    $ps1 = [IO.File]::ReadAllText($ScriptPath); $rd = @([IO.File]::ReadAllLines((Join-Path $raiz 'README.md')))[0]
    $esq = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.schema.json')) | ConvertFrom-Json
    $mut = [IO.File]::ReadAllText((Join-Path $raiz 'Tools\pontos-de-mutacao.json')) | ConvertFrom-Json
    Test-TudoT ([ordered]@{ versao = [bool]$m -and ($v -ceq "$($m.Atual.Versao)") -and (($m.Atual.Id -ceq $Script:Rel800) -or (Test-AncestralidadeRelease $m $m.Atual.Id $Script:Rel800 -Estrita))
        modulo = ("$($man.ModuleVersion)" -ceq $v) -and [bool]$m -and ("$($man.PrivateData.PSData.ReleaseIdentity)" -ceq "$($m.Atual.Id)")
        notas = ("$($man.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $raiz ('CHANGELOG-v{0}.md' -f $v)))
        bat = ($bat -match "LAUNCHER\s+v$ve(\s|$)") -and ($bat -match "Unificada v$ve - launcher"); config = ($cfg -match "Unificada v$ve "); readme = ($rd -match "v$ve(\s|$)")
        notes = ($ps1 -match "Versão \.+:\s*$ve(\s|$)")
        esquema = ("$($esq.'$id')" -ceq ('manutencao-windows/{0}/config.schema.json' -f $v))
        mutacao = ("$($mut.Versao)" -ceq $v) -and [bool]$m -and ("$($mut.ReleaseIdentity)" -ceq "$($m.Atual.Id)") }) }

Test-Caso -Id 'L3' -Tipo Contrato 'Documentação da 8.0.0 na entrega: README com a seção "Versão 8.0.0" (17, 18, 19, o guia "?", o índice de saúde e "sem retirar nenhuma função"); CHANGELOG-v8.0.0.md com B1–B9, Validação e NÃO TESTADO; Tests\TESTES-MANUAIS.md com o roteiro AN (17, 18 e 19; VM descartável para o que provoca problema); GUIA-DO-ANALISTA.md com as opções 17, 18 e 19 e o "?", citado pelo rodapé do guia da tela' {
    $rd = [IO.File]::ReadAllText((Join-Path $raiz 'README.md'))
    $chArq = Join-Path $raiz 'CHANGELOG-v8.0.0.md'; $ch = if ([IO.File]::Exists($chArq)) { [IO.File]::ReadAllText($chArq) } else { '' }
    $tm = [IO.File]::ReadAllText((Join-Path $raiz 'Tests\TESTES-MANUAIS.md'))
    $gArq = Join-Path $raiz 'GUIA-DO-ANALISTA.md'; $g = if ([IO.File]::Exists($gArq)) { [IO.File]::ReadAllText($gArq) } else { '' }
    $sec = [regex]::Match($rd, '(?ms)^## Versão 8\.0\.0 .*?(?=^## |\z)').Value
    $an = [regex]::Match($tm, '(?ms)^## AN\. .*?(?=^## |\z)').Value
    $rodape = (Get-FuncaoAstT 'Add-LinhasGuia')
    Test-TudoT ([ordered]@{ readme = [bool]$sec -and ($sec -match '\[17\]') -and ($sec -match '\[18\]') -and ($sec -match '\[19\]') -and ($sec -match 'guia') -and ($sec -match 'índice de saúde') -and ($sec -match 'sem retirar nenhuma função')
        changelog = ($ch -match '(?m)^## Validação') -and ($ch -match '(?m)^## NÃO TESTADO') -and ($ch -notmatch 'EM ANDAMENTO') -and (@(1..9 | Where-Object { $ch -notmatch ('\bB{0}\b' -f $_) }).Count -eq 0)
        manuais = [bool]$an -and ($an -match '17') -and ($an -match '18') -and ($an -match '19') -and ($an -match 'VM descartável')
        guia = [bool]$g -and ($g -match '17') -and ($g -match '18') -and ($g -match '19') -and ($g -match '\?') -and [bool]$rodape -and $rodape.Extent.Text.Contains('GUIA-DO-ANALISTA.md') }) }

Test-Caso -Id 'L4' -Tipo Contrato 'Base de paridade da 8.0.0: Tests\impressao-funcoes-v7.3.7.json (527 funções, com o Codigo sem comentários) e Tests\baseline-funcoes-v7.3.7.txt (527 nomes) gerados do MESMO ZIP da 7.3.7 que a linhagem registra; cada nome da lista existe no código testado (em qualquer nível)' {
    $imp = [IO.File]::ReadAllText((Join-Path $raizTestes 'impressao-funcoes-v7.3.7.json')) | ConvertFrom-Json
    $lin = @([IO.File]::ReadAllLines((Join-Path $raizTestes 'baseline-funcoes-v7.3.7.txt')))
    $nomes = @($lin | Where-Object { $_ -and -not $_.StartsWith('#') })
    $todas = @{}; foreach ($f in @((Get-AstCodigo -Caminho $ScriptPath).FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))) { $todas[$f.Name] = $true }
    $m = Get-ManifestoLinhagem $raiz
    $zip = if ($m -and $m.Atual.Id -ceq $Script:Rel800) { "$($m.OrigemAtual.ZipSha256)" } else { $Script:Zip737T }
    Test-TudoT ([ordered]@{ impressao = ($imp.Total -eq 527) -and (@($imp.Codigo.PSObject.Properties).Count -eq 527) -and ("$($imp.Origem)".Contains($zip)) -and ($zip -ceq $Script:Zip737T)
        lista = ($nomes.Count -eq 527) -and ("$($lin[0])".Contains($zip)) -and (@($nomes | Where-Object { -not $imp.Funcoes.PSObject.Properties[$_] }).Count -eq 0)
        presentes = (@($nomes | Where-Object { -not $todas.ContainsKey($_) }).Count -eq 0) }) ('{0} nomes; ausentes: {1}' -f $nomes.Count, (@($nomes | Where-Object { -not $todas.ContainsKey($_) }) -join ',')) }
}

# =============================================================================
#  M — MENU TÉCNICO, LINHA DE COMANDO E MENU DOMÉSTICO
# =============================================================================
if (Test-Grupo 'M') {
Write-Host ''; Write-Host '=== M — MENU TÉCNICO 0–19 E "?", LINHA DE COMANDO E MENU DOMÉSTICO ===' -ForegroundColor Cyan
# menu Técnico REAL (Show-MenuTecnico -> Invoke-OpcaoAnalista) com dublês só nas bordas: tela, cabeçalho, proteção (que
# EXECUTA o bloco), identidade, as telas das opções, o submenu do atendimento, o guia, ENTER, UAC (recusado) e o
# registro da solicitação; as leituras das opções 17 e 18 são os dublês INERTES do Harness ("Analise:Problemas" e
# "Programas:Inicializacao", nada lido). Devolve as chamadas na ordem.
function Invoke-MenuTecnicoT { param([object[]]$Leituras = @(), [switch]$SemAdm)
    Reset-CenarioT; if ($SemAdm) { $Script:Ambiente.Administrador = $false }
    Set-LeiturasT -R $Leituras
    $Script:MensagensT = New-Object System.Collections.ArrayList
    Set-Mock 'Show-TelaPrincipal' { param($Mensagem) [void]$Script:MensagensT.Add("$Mensagem") }
    Set-Mock 'Show-Cabecalho' { Add-Chamada 'Cabecalho' }
    Set-Mock 'Invoke-ComProtecao' { param($Bloco, $Nome) Add-Chamada ('Protecao:{0}' -f $Nome); & $Bloco }
    Set-Mock 'Update-IdentidadeSessao' { Add-Chamada 'Identidade' }
    Set-Mock 'Show-AnaliseProblemas' { Add-Chamada 'Tela:Analise' }
    Set-Mock 'Show-ProgramasInicializacao' { Add-Chamada 'Tela:Programas' }
    Set-Mock 'Show-MenuAtendimento' { Add-Chamada 'Submenu:Atendimento' }
    Set-Mock 'Show-GuiaOpcoes' { param([string]$Numero = '') Add-Chamada ('Guia:{0}' -f $Numero) }
    Set-Mock 'Wait-Enter' { Add-Chamada 'Wait-Enter' }
    Set-Mock 'Confirm-ElevacaoOpcao' { param($Opcao, $Texto) Add-Chamada ('UAC:{0}' -f $Opcao); 'Recusou' }
    Set-Mock 'Register-Solicitacao' { Add-Chamada 'Solicitacao' }
    $erro = $null
    try { $null = & { Show-MenuTecnico } 6> $null } catch { $erro = $_.Exception.Message }
    [pscustomobject]@{ Erro = $erro; Leituras = $Script:LeiturasT; Mensagens = @($Script:MensagensT | Where-Object { $_ })
                       Chamadas = @($Script:Chamadas | Where-Object { $_ -cne 'Leitura' -and $_ -cne 'Limpou' }) } }

Test-Caso -Id 'M1' -Tipo Contrato 'Modelo do menu Técnico — MUDANÇA DE CONTRATO declarada (opções e grupo novos): sete grupos na ordem, com "Atendimento" na coluna 1 antes de "Configuração"; opções 0–19 uma vez cada; "Atendimento" = [17] Análise de problemas, [18] Programas e inicialização e [19] Atendimento, SEM [ADM] (com e sem elevação); as [ADM] continuam 5, 8, 11, 12, 13 e 14' {
    Reset-CenarioT
    $m = Get-ModeloMenuAtual
    $tit = @($m.Grupos | ForEach-Object { "$($_.Titulo)" })
    $todos = @(@($m.Grupos) | ForEach-Object { @($_.Itens) })
    $nums = @($todos | ForEach-Object { [int]"$($_.Numero)" })
    $adm = @($todos | Where-Object { $_.RequerAdm } | ForEach-Object { [int]"$($_.Numero)" } | Sort-Object)
    $gA = @($m.Grupos | Where-Object { "$($_.Titulo)" -ceq 'Atendimento' })
    $itA = if ($gA.Count -eq 1) { @($gA[0].Itens | ForEach-Object { '{0}={1}' -f $_.Numero, $_.Texto }) -join '|' } else { '' }
    $Script:Ambiente.Administrador = $false; $semAdm = Get-ModeloMenuAtual
    $exigem = @('17', '18', '19' | Where-Object { Test-OpcaoExigeAdmin -Opcao $_ -Modelo $semAdm })
    $acr = Get-AcrescimosContrato -ScriptPath $ScriptPath
    Test-TudoT ([ordered]@{ sete = (($tit -join '|') -ceq 'Limpeza e manutenção|Diagnóstico|Sistema e segurança|Perfis de usuário|Rede e impressão|Atendimento|Configuração') -and
                                   (@($acr.Grupos) -contains 'Atendimento') -and ($gA.Count -eq 1) -and ([int]$gA[0].Coluna -eq 1)
        numeros = ($nums.Count -eq @($Script:OpcoesT -split ',').Count) -and ((@($nums | Sort-Object) -join ',') -ceq $Script:OpcoesT)
        atendimento = ($itA -ceq '17=Análise de problemas|18=Programas e inicialização|19=Atendimento') -and (@($gA[0].Itens | Where-Object { $_.RequerAdm }).Count -eq 0) -and ($exigem.Count -eq 0)
        admIguais = ((@($adm) -join ',') -ceq '5,8,11,12,13,14') }) ('grupos: {0} | Atendimento: {1} | [ADM]: {2}' -f ($tit -join '|'), $itA, ($adm -join ',')) }

Test-Caso -Id 'M2' -Tipo Positivo 'Menu Técnico REAL, opções 17, 18 e 19, com e sem elevação: 17 = cabeçalho, "Análise de problemas" protegida (identidade e a leitura), a tela da análise e UMA pausa; 18 = o mesmo com "Programas e inicialização"; 19 = o submenu do atendimento no SEU Invoke-ComProtecao; nenhum UAC, nenhuma solicitação, nenhuma mensagem; "0" sai; nenhuma leitura a mais' {
    $esp = [ordered]@{
        '17' = 'Cabecalho|Protecao:Análise de problemas|Identidade|Analise:Problemas|Tela:Analise|Wait-Enter'
        '18' = 'Cabecalho|Protecao:Programas e inicialização|Identidade|Programas:Inicializacao|Tela:Programas|Wait-Enter'
        '19' = 'Protecao:Atendimento|Submenu:Atendimento' }
    $ruins = @(foreach ($op in $esp.Keys) { foreach ($sem in $false, $true) {
        $r = Invoke-MenuTecnicoT -Leituras @($op, '0') -SemAdm:$sem
        if ($r.Erro -or $r.Leituras -ne 2 -or ((@($r.Chamadas) -join '|') -cne $esp[$op]) -or @($r.Mensagens).Count) {
            '{0}{1}: [{2}] {3} {4}' -f $op, $(if ($sem) { ' sem adm' } else { '' }), (@($r.Chamadas) -join ','), $r.Erro, (@($r.Mensagens) -join ' / ') } } })
    Test-TudoT ([ordered]@{ despacho = ($ruins.Count -eq 0) }) ($ruins -join ' | ') }

Test-Caso -Id 'M3' -Tipo Positivo 'Menu Técnico REAL, guia e opção inválida (sem elevação): "?" = o guia inteiro, "?7" e "? 7" = só a 7, "?17" = só a 17 (cada um com UMA pausa, sem UAC); "?100", "20" e "-1" = "Opção inválida: ''<op>''. Digite um número de 0 a 19 (ou ? para o guia das opções)." na tela seguinte, nada executado' {
    $r = Invoke-MenuTecnicoT -Leituras @('?', '?7', '? 7', '?17', '?100', '20', '-1', '0') -SemAdm
    $espM = @('?100', '20', '-1' | ForEach-Object { "Opção inválida: '{0}'. Digite um número de 0 a 19 (ou ? para o guia das opções)." -f $_ })
    Test-TudoT ([ordered]@{ guia = (-not $r.Erro) -and ((@($r.Chamadas) -join '|') -ceq 'Guia:|Wait-Enter|Guia:7|Wait-Enter|Guia:7|Wait-Enter|Guia:17|Wait-Enter')
        invalidas = ((@($r.Mensagens) -join ' / ') -ceq ($espM -join ' / ')); leituras = ($r.Leituras -eq 8) }) ('chamadas: {0} | mensagens: {1}' -f (@($r.Chamadas) -join ','), (@($r.Mensagens) -join ' / ')) }

Test-Caso -Id 'M4' -Tipo Contrato 'Linha de comando e menu Doméstico SEM mudança: os 14 parâmetros de Manutencao-Windows.ps1 com o texto IGUAL ao da 7.3.7 (hash do bloco param); o menu Doméstico com as opções 1–6 e 0 da 7.3.7 e a mensagem "Digite um número de 0 a 6."; os códigos de saída e as tarefas são constantes do módulo (V3)' {
    $tk = $null; $er = $null
    $a = [System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$tk, [ref]$er)
    $ps = @(if ($a.ParamBlock) { $a.ParamBlock.Parameters })
    $nomes = @($ps | ForEach-Object { $_.Name.VariablePath.UserPath }) -join ','
    $h = Get-HashTexto800T ((@($ps | ForEach-Object { $_.Extent.Text -replace '\s+', ' ' })) -join ' | ')
    $d = Get-FuncaoAstT 'Show-MenuDomestico'
    $sw = if ($d) { $d.Find({ param($n) $n -is [System.Management.Automation.Language.SwitchStatementAst] }, $true) } else { $null }
    $rot = if ($sw) { @($sw.Clauses | ForEach-Object { "$($_.Item1.Value)" }) -join ',' } else { '' }
    Test-TudoT ([ordered]@{ parametros = ($nomes -ceq 'Modo,Interface,Tarefas,DiasInatividade,ConfigPath,LogPath,Simular,Silencioso,NaoPausar,RelatorioJson,RelatorioHtml,Elevado,DiagnosticoLauncher,DiagnosticoCodigoSaida') -and
                                         ($h -ceq '45766F64C89A90B142051671C6585940C8958DFE9F6874F919D4007A00A09808')
        domestico = ($rot -ceq '1,2,3,4,5,6,0,') -and [bool]$d -and $d.Extent.Text.Contains('Digite um número de 0 a 6.') }) ('parâmetros: {0} ({1}) | Doméstico: {2}' -f $nomes, $h, $rot) }

# renderizador ANTIGO (Format-TelaPrincipal: sem chamador no produto desde a 7.3.3 — a tela REAL é a enxuta, conferida no M6) de
# uma fixtura do painel, como a suíte Painel o monta; as suítes antigas ainda o usam como contrato
function Get-TelaPrincipalT { param([string]$Fx, [int]$L, [int]$A)
    $f = $Script:FxT[$Fx]; Set-EstadoFixtura -Fixtura $f
    $menu = Get-ModeloMenuTecnico -Administrador $f.Administrador -PermitirUEFI ([bool]$Script:Config.PermitirAtualizacaoCertificadosUEFI) -Simulacao $f.Simulacao `
        -Autorizacao365 (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos365') -AutorizacaoManual (Get-DecisaoAutorizacaoExclusao -Politica 'Manual') `
        -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio')
    Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu -Largura $L -Altura $A }

Test-Caso -Id 'M5' -Tipo Reproducao 'Renderizador ANTIGO (Format-TelaPrincipal; a tela real é a do M6) em 80 colunas — MUDANÇA DE CONTRATO declarada (as três opções novas ocupam uma linha cada na coluna única): a tela completa precisa de 25 linhas (antes 22); em 80x25 cabe sem aviso; em 80x24 ela é PAGINADA — cada página com o prompt cabe na janela, as páginas juntas trazem 0–19 uma vez cada e o rodapé de cada página diz "as opções 1–19 valem em qualquer página" (na 8.0.0 antes desta correção: "1–16"); em 100x24 e 120x24 cabe sem aviso (duas colunas)' {
    Reset-CenarioT
    $t25 = Get-TelaPrincipalT 'TodosConformes' 80 25; $t24 = Get-TelaPrincipalT 'TodosConformes' 80 24; $tAn = Get-TelaPrincipalT 'AcessoNegado' 80 24
    $larg = @(foreach ($l in 100, 120) { $t = Get-TelaPrincipalT 'AcessoNegado' $l 24; if ($t.Excede -or ((@($t.Linhas).Count + 1) -gt 24)) { "${l}x24" } })
    $paginas = { param($T) $pg = @($T.Paginas)
        $ruins = @(for ($i = 0; $i -lt $pg.Count; $i++) { $ls = @($pg[$i])
            $pal = Get-PalavrasTela $ls
            if ((($ls.Count + 1) -gt 24) -or ((Find-SequenciaPalavras -Palavras $pal -Texto ('[Página {0}/{1}] P próxima · A anterior · 0 sai · as opções 1–19 valem em qualquer página' -f ($i + 1), $pg.Count)) -lt 1) -or
                ((Find-SequenciaPalavras -Palavras $pal -Texto 'as opções 1–16') -gt 0)) { 'página {0} ({1} linhas)' -f ($i + 1), $ls.Count } })
        $nums = @(foreach ($p in $pg) { @(Get-OpcoesMenuTela -Linhas @($p)) | ForEach-Object { [int]"$($_.Numero)" } })
        [pscustomobject]@{ N = $pg.Count; Ruins = $ruins; Numeros = ((@($nums | Sort-Object -Unique) -join ',') -ceq $Script:OpcoesT) -and ($nums.Count -eq @($Script:OpcoesT -split ',').Count) } }
    $p24 = & $paginas $t24; $pAn = & $paginas $tAn
    Reset-CenarioT
    Test-TudoT ([ordered]@{ cabe25 = ($t25.Excede -ne $true) -and ((@($t25.Linhas).Count + 1) -eq 25) -and (@($t25.Paginas).Count -eq 0)
        pede25 = ($t24.Excede -eq $true) -and ("$($t24.AlturaNecessaria)" -eq '25')
        paginada = ($p24.N -ge 2) -and ($p24.Ruins.Count -eq 0) -and $p24.Numeros -and ($pAn.N -ge 2) -and ($pAn.Ruins.Count -eq 0) -and $pAn.Numeros
        duasColunas = ($larg.Count -eq 0) }) ('80x25: {0} linhas | 80x24: necessária {1}, {2} páginas {3} | AcessoNegado: {4} páginas {5} | acima de 24: {6}' -f @($t25.Linhas).Count, $t24.AlturaNecessaria,
            $p24.N, ($p24.Ruins -join ','), $pAn.N, ($pAn.Ruins -join ','), ($larg -join ',')) }

# tela principal REAL: Show-TelaPrincipal, o caminho do produto — o modelo de estado com o índice de saúde (-Saude,
# Get-ModeloSaudeAtual) e o renderizador enxuto (Format-TelaPrincipalEnxuta), no tamanho simulado; devolve a tela mostrada
function Get-TelaRealT { param([string]$Fx, [int]$L, [int]$A, [switch]$SemAdm)
    Reset-CenarioT; Set-EstadoFixtura -Fixtura $Script:FxT[$Fx]; if ($SemAdm) { $Script:Ambiente.Administrador = $false }
    $Script:DimT = [pscustomobject]@{ Largura = $L; Altura = $A }
    $Script:Silencioso = $false
    try { $null = & { Show-TelaPrincipal } 6> $null } finally { $Script:Silencioso = $true }
    $Script:UltimaTela }
function Get-TextosTelaT { param($T) @(@($T.Linhas) | ForEach-Object { (@(Get-TextosSegmentos $_)) -join '' }) }

Test-Caso -Id 'M6' -Tipo Contrato 'Tela principal REAL (Show-TelaPrincipal: estado com o índice de saúde e o renderizador enxuto) — MUDANÇA DE CONTRATO medida (17, 18 e 19, o título "--- ATENDIMENTO ---" e o bloco "Saúde:"), exata nas fronteiras da escada: completa a partir de 120x51 (120x50 no nível 1) e de 80x52; os sete títulos de seção a partir de 120x42 (nível 3; 120x41 no nível 4, sem títulos); os cinco itens de segurança a partir de 120x32 (nível 6, com e sem elevação); em 120x31 e 120x30, nível 8, só TPM 2.0, Secure Boot e Certificados UEFI; sem páginas a partir de 120x26 (nível 10), 100x26 (sem elevação, 100x27) e 80x28 (nível 9; 29 com simulação, acesso negado, outra conta ou identidade longa) — abaixo, PAGINADA, cada página com o prompt cabendo, o rodapé das páginas e as opções 0–19 uma vez; a ordem das opções; "Saúde: não avaliada (opções 7 e 17)" abre a linha de estado' {
    $secoes = @('--- LIMPEZA E MANUTENÇÃO ---', '--- DIAGNÓSTICO ---', '--- SISTEMA E SEGURANÇA ---', '--- PERFIS DE USUÁRIO ---', '--- REDE E IMPRESSÃO ---', '--- ATENDIMENTO ---', '--- CONFIGURAÇÃO ---')
    $itens = @('TPM 2.0', 'Secure Boot', 'Certificados UEFI', 'Disco C:', 'Data e hora')
    # quantas vezes cada item do bloco "Segurança do sistema" aparece como linha "[MARCA]  item  valor" ('1,1,1,1,1' = os cinco inteiros)
    $cinco = { param($T) $tx = Get-TextosTelaT $T; (@(foreach ($r in $itens) { @($tx | Where-Object { $_ -cmatch ('^ \[[A-Z ]+\]\s+' + [regex]::Escape($r) + '\s{2,}\S') }).Count }) -join ',') }
    $comSecoes = { param($T) $idx = @(foreach ($s in $secoes) { Get-IndiceLinhaTela -Linhas $T.Linhas -Texto $s }); (@($idx | Where-Object { $_ -lt 0 }).Count -eq 0) -and ((@($idx) -join ',') -ceq (@($idx | Sort-Object) -join ',')) }
    $semSecoes = { param($T) @(foreach ($s in $secoes) { if ((Get-IndiceLinhaTela -Linhas $T.Linhas -Texto $s) -ge 0) { $s } }).Count -eq 0 }
    # exata: a MENOR altura do nível — a tela com o prompt ocupa a janela inteira, sem páginas
    $exata = { param($T, [int]$A, [string]$N) ("$($T.Layout)" -ceq 'Enxuta') -and ("$($T.Nivel)" -ceq $N) -and ($T.Excede -ne $true) -and (@($T.Paginas).Count -eq 0) -and ((@($T.Linhas).Count + 1) -eq $A) }
    $cabe = { param($T, [int]$A) ($T.Excede -ne $true) -and (@($T.Paginas).Count -eq 0) -and ((@($T.Linhas).Count + 1) -le $A) }
    $paginada = { param($T, [int]$A) $pg = @($T.Paginas)
        $ruins = @(for ($i = 0; $i -lt $pg.Count; $i++) { $ls = @($pg[$i]); $pal = Get-PalavrasTela $ls
            if ((($ls.Count + 1) -gt $A) -or ((Find-SequenciaPalavras -Palavras $pal -Texto ('[Página {0}/{1}] P próxima · A anterior · 0 sai · as opções 1–19 valem em qualquer página' -f ($i + 1), $pg.Count)) -lt 1)) { $i } })
        $nums = @(foreach ($p in $pg) { @(Get-OpcoesMenuTela -Linhas @($p)) | ForEach-Object { [int]"$($_.Numero)" } })
        ($T.Excede -eq $true) -and ($pg.Count -ge 2) -and ($ruins.Count -eq 0) -and ((@($nums | Sort-Object -Unique) -join ',') -ceq $Script:OpcoesT) -and ($nums.Count -eq @($Script:OpcoesT -split ',').Count) }
    $a51 = Get-TelaRealT 'TodosConformes' 120 51; $a50 = Get-TelaRealT 'TodosConformes' 120 50
    $b42 = Get-TelaRealT 'TodosConformes' 120 42; $b41 = Get-TelaRealT 'TodosConformes' 120 41
    $c32 = Get-TelaRealT 'TodosConformes' 120 32; $c32s = Get-TelaRealT 'TodosConformes' 120 32 -SemAdm; $c31 = Get-TelaRealT 'TodosConformes' 120 31; $c30 = Get-TelaRealT 'TodosConformes' 120 30
    $d26 = Get-TelaRealT 'TodosConformes' 120 26; $d25 = Get-TelaRealT 'TodosConformes' 120 25
    $e52 = Get-TelaRealT 'TodosConformes' 80 52; $e51 = Get-TelaRealT 'TodosConformes' 80 51; $e28 = Get-TelaRealT 'TodosConformes' 80 28; $e27 = Get-TelaRealT 'TodosConformes' 80 27
    $f26 = Get-TelaRealT 'TodosConformes' 100 26; $f26s = Get-TelaRealT 'TodosConformes' 100 26 -SemAdm; $f27s = Get-TelaRealT 'TodosConformes' 100 27 -SemAdm
    $vinteNove = @(foreach ($fx in 'ModoSimulacao', 'AcessoNegado', 'ExecucaoOutraConta', 'IdentidadeLonga') { $t29 = Get-TelaRealT $fx 80 29; $t28 = Get-TelaRealT $fx 80 28
        if (-not ((& $cabe $t29 29) -and (& $paginada $t28 28))) { $fx } })
    $ordem = (@(Get-OpcoesMenuTela -Linhas $a51.Linhas | Sort-Object Linha | ForEach-Object { "$($_.Numero)" }) -join ',')
    $tx51 = Get-TextosTelaT $a51; $iSaude = @(for ($i = 0; $i -lt $tx51.Count; $i++) { if ($tx51[$i] -cmatch '^ Saúde: ') { $i } })
    $pg27 = (@(@($e27.Paginas) | ForEach-Object { @($_).Count }) -join ',')
    Reset-CenarioT
    Test-TudoT ([ordered]@{
        completa = (& $exata $a51 51 '0') -and ("$($a50.Nivel)" -ceq '1') -and (& $cabe $a50 50) -and (& $exata $e52 52 '0') -and ("$($e51.Nivel)" -cne '0')
        secoes = (& $exata $b42 42 '3') -and (& $comSecoes $b42) -and (& $comSecoes $a51) -and ("$($b41.Nivel)" -ceq '4') -and (& $semSecoes $b41)
        cincoItens = (& $exata $c32 32 '6') -and ((& $cinco $c32) -ceq '1,1,1,1,1') -and ("$($c32s.Nivel)" -ceq '6') -and (& $cabe $c32s 32) -and ((& $cinco $c32s) -ceq '1,1,1,1,1')
        tresItens = ("$($c31.Nivel)" -ceq '8') -and (& $cabe $c31 31) -and (& $exata $c30 30 '8') -and ((& $cinco $c30) -ceq '1,1,1,0,0')
        paginas120 = (& $exata $d26 26 '10') -and (& $paginada $d25 25)
        oitenta = (& $exata $e28 28 '9') -and (& $paginada $e27 27) -and ($pg27 -ceq '26,12')
        vinteNove = ($vinteNove.Count -eq 0)
        cem = ("$($f26.Nivel)" -ceq '10') -and (& $cabe $f26 26) -and (& $paginada $f26s 26) -and (& $cabe $f27s 27)
        ordem = ($ordem -ceq '1,2,3,4,6,7,9,8,11,12,14,5,13,15,16,17,18,19,10,0')
        saude = ($iSaude.Count -eq 1) -and ($tx51[$iSaude[0]] -cmatch '^ Saúde: não avaliada \(opções 7 e 17\)   Perfis: ') -and
                ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela $e28.Linhas) -Padroes @('Saúde:', 'não', 'avaliada', '\(opções', '7', 'e', '17\)')) -ge 1)
    }) ('níveis 120x51/50/42/41/32/31/30/26: {0}/{1}/{2}/{3}/{4}/{5}/{6}/{7} | 80x52/51/28: {8}/{9}/{10}, páginas em 80x27: {11} | 100x26 sem elevação: {12} páginas | sem as 29 linhas: {13} | ordem {14}' -f
        $a51.Nivel, $a50.Nivel, $b42.Nivel, $b41.Nivel, $c32.Nivel, $c31.Nivel, $c30.Nivel, $d26.Nivel, $e52.Nivel, $e51.Nivel, $e28.Nivel, $pg27, @($f26s.Paginas).Count, ($vinteNove -join ','), $ordem) }
}

# =============================================================================
#  C — CONFIGURAÇÃO
# =============================================================================
if (Test-Grupo 'C') {
Write-Host ''; Write-Host '=== C — CONFIGURAÇÃO: 71 CHAVES IGUAIS ÀS DA 7.3.7 (NENHUMA NOVA) ===' -ForegroundColor Cyan
# impressão canônica de um valor do esquema (independente do motor) e o resumo SHA-256 (12 hex) — como a Revisao737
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
# as 71 chaves da 7.3.7 (67 da 7.3.5 e 4 da 7.3.6) com a impressão da definição de cada uma — as MESMAS da Revisao737
$Script:ImpressoesChaves737T = [ordered]@{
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
    'TestarConectividadeExterna' = 'ACDE1D2561BD'; 'AlvosConectividade' = '6889B758594E'; 'TimeoutConectividadeSegundos' = '9B2611C7244B'
    'MinutosTrabalhoTravado' = 'AD3571E2086E'
}
Test-Caso -Id 'C1' -Tipo Contrato 'Esquema: as 71 chaves da 7.3.7 com a definição IGUAL (impressão canônica de cada uma); a 8.0.0 não acrescenta chave (nenhuma outra, fora o que um release posterior declarar); Get-DefaultConfig com as mesmas chaves' {
    $s = $Script:Schema; $acr = Get-AcrescimosContrato -ScriptPath $ScriptPath; $imp = $Script:ImpressoesChaves737T
    $mudou = @($imp.Keys | Where-Object { -not $s.Contains($_) -or (Get-HashCurtoT (Get-TextoCanonicoT $s[$_])) -cne $imp[$_] })
    $extras = @($s.Keys | Where-Object { -not $imp.Contains($_) -and @($acr.Chaves) -notcontains $_ })
    $rel = @($Script:AcrescimosPorRelease | Where-Object { $_.Id -ceq $Script:Rel800 })
    $def = Get-DefaultConfig
    Test-TudoT ([ordered]@{ base71 = ($imp.Count -eq 71) -and ($mudou.Count -eq 0)
        nenhumaNova = ($rel.Count -eq 1) -and (@($rel[0].Chaves).Count -eq 0) -and ($extras.Count -eq 0) -and ($s.Count -eq (67 + @($acr.Chaves).Count))
        padroes = (@($def.Keys).Count -eq $s.Count) -and (@($s.Keys | Where-Object { -not $def.Contains($_) }).Count -eq 0) }) ('{0} chaves | mudaram: {1} | fora do contrato: {2}' -f $s.Count, ($mudou -join ','), ($extras -join ',')) }

Test-Caso -Id 'C2' -Tipo Contrato 'Config\config.json da entrega: "_esquema" com a versão; toda chave do arquivo (fora as notas "_") existe no esquema — nenhuma chave nova nem órfã —; carregado por Import-AppConfig SEM erro e SEM aviso' {
    $arq = Join-Path $raiz 'Config\config.json'
    $j = [IO.File]::ReadAllText($arq) | ConvertFrom-Json
    $r = Import-AppConfig -Caminho $arq
    $chaves = @($j.PSObject.Properties | ForEach-Object { $_.Name } | Where-Object { -not $_.StartsWith('_') })
    $orfas = @($chaves | Where-Object { -not $Script:Schema.Contains($_) })
    Test-TudoT ([ordered]@{ esquema = ("$($j._esquema)" -match ('Unificada v{0} ' -f [regex]::Escape("$Script:Versao")))
        chaves = ($chaves.Count -gt 0) -and ($orfas.Count -eq 0)
        carga = [bool]$r -and (@($r.Erros).Count -eq 0) -and (@($r.Avisos).Count -eq 0) }) ('{0} chaves no arquivo | fora do esquema: {1} | erros: {2} | avisos: {3}' -f $chaves.Count, ($orfas -join ','), @($r.Erros).Count, @($r.Avisos).Count) }
}

# =============================================================================
#  B — ACHADOS DA 7.3.7 (B1–B9)
# =============================================================================
if (Test-Grupo 'B') {
Write-Host ''; Write-Host '=== B — ACHADOS DA 7.3.7 (B1–B9): REPRODUÇÃO COM FIXTURAS, DUBLÊS E AST ===' -ForegroundColor Cyan
# Windows Update bruto (o formato do bloco de leitura, com o serviço e o cliente de cada registro — B1)
function New-RegistroWuT { param($Dias, [int]$Res, [string]$Tit, $Svc = $null, $Cli = $null)
    [pscustomobject]@{ DataUtc = $Script:AgoraT.AddDays(-[double]$Dias).ToString('o'); Operacao = 1; Resultado = $Res; HResult = $(if ($Res -eq 4) { -2147023293 } else { 0 })
                       Titulo = $Tit; UpdateId = $null; Categorias = @(); ServicoId = $Svc; Cliente = $Cli } }
function New-WuT { param([object[]]$Hist)
    [pscustomobject]@{ TotalHistorico = @($Hist).Count; Historico = @($Hist); UltimaBuscaUtc = $Script:AgoraT.AddDays(-1).ToString('o'); UltimaInstalacaoUtc = $Script:AgoraT.AddDays(-1).ToString('o')
                       ReinicioExigido = $false; Pendentes = @(); ErroPendentes = $null; Erros = @() } }
# ficha bruta (o formato do bloco de leitura) com volumes, bateria e erros escolhidos
function New-FichaT { param([object[]]$Volumes = @([pscustomobject]@{ Letra = 'C:'; Bytes = 500GB; LivreBytes = 200GB; SistemaArquivos = 'NTFS'; Virtual = $false }),
        $Projeto = 50000, $Carga = 45000, [string[]]$Erros = @())
    [pscustomobject]@{ Fabricante = 'Fabricante Fictício'; Modelo = 'Modelo X1'; Familia = 'Linha Y'; MemoriaUtilizavelBytes = (16GB - 300MB); SerieBios = 'SERIE-FICTICIA-800'; SerieChassi = ''; ChassiTipos = @(10)
        BiosVersao = 'F.20'; BiosFabricante = 'BIOS Inc.'; BiosDataUtc = '2025-03-01T00:00:00.0000000Z'
        Processadores = @([pscustomobject]@{ Nome = 'CPU Fictícia 8 núcleos'; Nucleos = 8; Threads = 16; Mhz = 3000 })
        Pentes = @([pscustomobject]@{ Slot = 'DIMM A'; Banco = 'BANK 0'; Bytes = 8GB; Mhz = 3200; TipoSmbios = 26 }, [pscustomobject]@{ Slot = 'DIMM B'; Banco = 'BANK 1'; Bytes = 8GB; Mhz = 3200; TipoSmbios = 26 })
        SlotsTotal = 4; SistemaNome = 'Microsoft Windows 11 Pro'; SistemaVersao = '10.0.26100'; SistemaBuild = '26100'
        UltimoBootUtc = $Script:AgoraT.AddHours(-30).ToString('o'); InstaladoUtc = '2025-01-10T10:00:00.0000000Z'
        Volumes = @($Volumes); Baterias = @([pscustomobject]@{ CargaPct = 80; Status = 2 }); CapacidadeProjetoMWh = $Projeto; CapacidadeCargaMWh = $Carga; Erros = @($Erros) } }

Test-Caso -Id 'B1' -Tipo Reproducao 'B1 — aplicativos da Microsoft Store no histórico do Windows Update (pelo serviço da Store, pelo cliente ou pelo título de pacote) ficam FORA da última instalação e das falhas, contados à parte (AppsStore e um achado Info); antes, o app instalado ontem virava a "última atualização" e as tentativas abortadas de apps viravam falhas; o bloco de leitura grava o serviço (ServiceID) e o cliente (ClientApplicationID) de cada registro' {
    $store = '855e8a7c-ecb4-4ca3-b045-1dfa50104289'
    $hist = @((New-RegistroWuT 1 2 '9WZDNCRFJ3PT-Microsoft.ZuneMusic'), (New-RegistroWuT 2 4 'Aplicativo Fictício A' $store.ToUpperInvariant()),
              (New-RegistroWuT 2 4 'Aplicativo Fictício B' $null 'Microsoft.WindowsStore'), (New-RegistroWuT 3 4 'Aplicativo Fictício C' $null 'WinStore.App'),
              (New-RegistroWuT 60 2 '2026-10 Atualização Cumulativa para Windows 11 (KB5050001)' '7971f918-a847-4430-9279-4a52d1efe18d' 'UpdateOrchestrator'))
    $u = ConvertTo-WindowsUpdateEquipamento -Bruto (New-WuT -Hist $hist) -Estado $null -Politica ([pscustomobject]@{}) -PoliticaMdm @() -AgoraUtc $Script:AgoraT
    $unit = @((Test-RegistroStoreWU $hist[0]), (Test-RegistroStoreWU $hist[1]), (Test-RegistroStoreWU $hist[2]), (Test-RegistroStoreWU $hist[3]), (Test-RegistroStoreWU $hist[4]),
              (Test-RegistroStoreWU ([pscustomobject]@{ Titulo = '9WZDNCRFJ3PT Microsoft.ZuneMusic'; ServicoId = $null; Cliente = $null })))
    $bl = Get-FuncaoAstT 'Get-BlocoEquipamentoWindowsUpdate'; $tb = if ($bl) { $bl.Extent.Text } else { '' }
    Test-TudoT ([ordered]@{ registro = ((@($unit) -join ',') -ceq 'True,True,True,True,False,False')
        ultima = ($u.DiasSemInstalar -eq 60) -and (@(Get-AchT $u.Achados 'Atencao' '^nenhuma atualização instalada há 60 dias \(desde ').Count -eq 1)
        falhas = ($u.FalhasRecentes -eq 0) -and (@(Get-AchT $u.Achados '' 'falha\(s\) de instalação').Count -eq 0)
        contadas = ($u.AppsStore -eq 4) -and (@(Get-AchT $u.Achados 'Info' '^4 registro\(s\) de aplicativos da Microsoft Store no histórico: ficam fora da última instalação e das falhas$').Count -eq 1)
        leitura = $tb.Contains('$e.ServiceID') -and $tb.Contains('$e.ClientApplicationID') -and ($tb -match 'ServicoId = ') -and ($tb -match 'Cliente = ') }) `
        ('registro: {0} | dias: {1} | falhas: {2} | apps: {3}' -f (@($unit) -join ','), $u.DiasSemInstalar, $u.FalhasRecentes, $u.AppsStore) }

Test-Caso -Id 'B2' -Tipo Reproducao 'B2 — unidade virtual (sem partição em disco, como a do Google Drive) fica FORA dos volumes da ficha e é contada num achado Info; a que não pôde ser conferida (Virtual nulo: as partições não foram lidas) continua na ficha; o bloco de leitura marca Virtual por Win32_LogicalDiskToPartition' {
    $vols = @([pscustomobject]@{ Letra = 'C:'; Bytes = 500GB; LivreBytes = 200GB; SistemaArquivos = 'NTFS'; Virtual = $false },
              [pscustomobject]@{ Letra = 'G:'; Bytes = 100GB; LivreBytes = 99GB; SistemaArquivos = 'FAT32'; Virtual = $true },
              [pscustomobject]@{ Letra = 'D:'; Bytes = 1TB; LivreBytes = 50GB; SistemaArquivos = 'NTFS'; Virtual = $null })
    $fv = ConvertTo-VolumesFichaEquipamento -Volumes $vols
    $f = ConvertTo-FichaEquipamento -Bruto (New-FichaT -Volumes $vols) -Estado $null
    $bl = Get-FuncaoAstT 'Get-BlocoEquipamentoFicha'; $tb = if ($bl) { $bl.Extent.Text } else { '' }
    Test-TudoT ([ordered]@{ volumes = ((@($fv.Volumes | ForEach-Object { $_.Letra }) -join ',') -ceq 'C:,D:') -and ((@($fv.Virtuais) -join ',') -ceq 'G:')
        ficha = ((@($f.Volumes | ForEach-Object { $_.Letra }) -join ',') -ceq 'C:,D:') -and
                (@(Get-AchT $f.Achados 'Info' '^1 unidade\(s\) virtual\(is\) fora da ficha \(sem partição em disco, como a do Google Drive\): G:$').Count -eq 1) -and
                (@(Get-AchT $f.Achados '' '\bG:').Count -eq 1) -and (@(Get-AchT $f.Achados 'Atencao' '^unidade D: com ').Count -eq 1)
        leitura = $tb.Contains("'Win32_LogicalDiskToPartition'") -and ($tb -match 'Virtual = ') }) ('volumes: {0} | virtuais: {1}' -f (@($fv.Volumes | ForEach-Object { $_.Letra }) -join ','), (@($fv.Virtuais) -join ',')) }

Test-Caso -Id 'B3' -Tipo Reproducao 'B3 — bateria numa linha só: com BatteryStaticData falhando, UMA linha da bateria ("capacidade da bateria não verificada — a consulta ao firmware falhou (<motivo>)", motivo sem espaço nas pontas) e a "leitura parcial da ficha" só com as OUTRAS classes (antes: duas linhas para a mesma causa, uma delas com espaço no fim); sem erro e sem capacidade: "não informada pelo firmware"' {
    $f = ConvertTo-FichaEquipamento -Bruto (New-FichaT -Projeto $null -Erros @('BatteryStaticData: Classe inválida ', 'Win32_Processor: Acesso negado')) -Estado $null
    $f2 = ConvertTo-FichaEquipamento -Bruto (New-FichaT -Projeto $null) -Estado $null
    $bat = @(Get-AchT $f.Achados '' 'bateria|BatteryStaticData|BatteryFullChargedCapacity')
    Test-TudoT ([ordered]@{ umaLinha = ($bat.Count -eq 1) -and ("$($bat[0].Nivel)" -ceq 'SemDado') -and ("$($bat[0].Texto)" -ceq 'capacidade da bateria não verificada — a consulta ao firmware falhou (Classe inválida)')
        parcial = (@(Get-AchT $f.Achados 'SemDado' '^leitura parcial da ficha: Win32_Processor: Acesso negado$').Count -eq 1)
        semEspaco = (@(@($f.Achados) | Where-Object { "$($_.Texto)" -match '\s$' -or "$($_.Texto)" -match '\s\)' }).Count -eq 0)
        firmware = (@(Get-AchT $f2.Achados 'SemDado' '^capacidade da bateria não informada pelo firmware$').Count -eq 1) }) (@(@($f.Achados) | ForEach-Object { "$($_.Nivel): $($_.Texto)" }) -join ' | ') }

Test-Caso -Id 'B4' -Tipo Reproducao 'B4 — servidores DNS de uma placa sem repetição (sem diferenciar maiúsculas), sem espaço nas pontas, na ordem em que vieram e sem os fec0:0:0:ffff:: (Get-ServidoresDnsUnicos); ConvertTo-InventarioRede usa essa função (antes: o mesmo servidor repetido na linha da placa)' {
    $u = @(Get-ServidoresDnsUnicos -Dns @(' 192.168.0.1', '192.168.0.1 ', '8.8.8.8', 'FE80::1', 'fe80::1', 'fec0:0:0:ffff::1', '', $null, '8.8.8.8'))
    $inv = Get-FuncaoAstT 'ConvertTo-InventarioRede'
    $chama = if ($inv) { @($inv.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -ceq 'Get-ServidoresDnsUnicos' }, $true)).Count } else { 0 }
    Test-TudoT ([ordered]@{ unicos = ((@($u) -join ',') -ceq '192.168.0.1,8.8.8.8,FE80::1'); vazio = (@(Get-ServidoresDnsUnicos -Dns @()).Count -eq 0); inventario = ($chama -ge 1) }) ('DNS: {0}' -f (@($u) -join ',')) }

Test-Caso -Id 'B5' -Tipo Reproducao 'B5 — política que SÓ agenda (AUOptions=4 e NoAutoRebootWithLoggedOnUsers=1) = fonte "Agendamento" ("Microsoft, com agendamento por política") e um achado Info com o modo, nunca "política de grupo"; com outra chave = política de grupo; WSUS, MDM, Registro não lido e padrão como antes; Read-RegistroEquipamento lê NoAutoRebootWithLoggedOnUsers, ScheduledInstallDay e ScheduledInstallTime' {
    $ag = [pscustomobject]@{ AUOptions = 4; NoAutoRebootWithLoggedOnUsers = 1 }
    $o = @((Get-OrigemPoliticaWU -Politica $ag -Mdm @()), (Get-OrigemPoliticaWU -Politica ([pscustomobject]@{ AUOptions = 4; DeferQualityUpdatesPeriodInDays = 7 }) -Mdm @()),
           (Get-OrigemPoliticaWU -Politica ([pscustomobject]@{ WUServer = 'https://wsus.exemplo.invalid'; UseWUServer = 1; AUOptions = 4 }) -Mdm @()),
           (Get-OrigemPoliticaWU -Politica $ag -Mdm @('Update/AllowAutoUpdate')), (Get-OrigemPoliticaWU -Politica $null -Mdm @()), (Get-OrigemPoliticaWU -Politica ([pscustomobject]@{}) -Mdm @()))
    $u = ConvertTo-WindowsUpdateEquipamento -Bruto (New-WuT -Hist @((New-RegistroWuT 5 2 'Atualização Cumulativa KB5050002'))) -Estado $null -Politica $ag -PoliticaMdm @() -AgoraUtc $Script:AgoraT
    $txtAg = 'a política só define o agendamento (baixar e instalar no horário agendado; sem reinício automático com usuário conectado); as atualizações vêm da Microsoft'
    $rr = Get-FuncaoAstT 'Read-RegistroEquipamento'; $tr = if ($rr) { $rr.Extent.Text } else { '' }
    Test-TudoT ([ordered]@{ fontes = ((@($o | ForEach-Object { $_.Fonte }) -join ',') -ceq 'Agendamento,PoliticaGrupo,WSUS,MDM,NaoVerificada,Padrao')
        texto = ("$($o[0].TextoAgenda)" -ceq $txtAg) -and ($null -eq $o[1].TextoAgenda) -and ((Get-TextoFonteWindowsUpdate 'Agendamento') -ceq 'Microsoft, com agendamento por política') -and ((Get-TextoFonteWindowsUpdate 'PoliticaGrupo') -ceq 'política de grupo')
        decisao = ("$($u.Fonte)" -ceq 'Agendamento') -and (@(Get-AchT $u.Achados 'Info' ('^' + [regex]::Escape($txtAg) + '$')).Count -eq 1) -and (@(Get-AchT $u.Achados '' 'política de grupo').Count -eq 0)
        leitura = $tr.Contains("'NoAutoRebootWithLoggedOnUsers'") -and $tr.Contains("'ScheduledInstallDay'") -and $tr.Contains("'ScheduledInstallTime'") }) ('fontes: {0}' -f (@($o | ForEach-Object { $_.Fonte }) -join ',')) }

Test-Caso -Id 'B6' -Tipo Reproducao 'B6 — Write-ResumoSuite (Harness) devolve 1 quando NÃO consegue gravar o -ArquivoResultado (pasta inexistente na sandbox), mesmo sem caso reprovado (antes: 0, e o gate lia um resultado que não existia); gravando, devolve 0 e o JSON tem a suíte e as contagens' {
    $sv = @{ P = $Script:H.Passou; F = $Script:H.Falhou; V = $Script:H.Violacoes }
    try {
        $Script:H.Passou = 1; $Script:H.Falhou = 0; $Script:H.Violacoes = New-Object System.Collections.ArrayList
        $ruim = Join-Path $Script:H.TmpBase ('nao-existe-{0}\resultado.json' -f [guid]::NewGuid().ToString('N').Substring(0, 8))
        $bom = Join-Path $Script:H.TmpBase 'resultado-b6.json'
        $cRuim = & { Write-ResumoSuite -ArquivoResultado $ruim } 6> $null
        $cBom = & { Write-ResumoSuite -ArquivoResultado $bom } 6> $null
        $j = if ([IO.File]::Exists($bom)) { [IO.File]::ReadAllText($bom) | ConvertFrom-Json } else { $null }
        Test-TudoT ([ordered]@{ naoGravou = ("$cRuim" -eq '1') -and -not [IO.File]::Exists($ruim)
            gravou = ("$cBom" -eq '0') -and [bool]$j -and ("$($j.Suite)" -ceq 'Revisao800') -and ([int]$j.Passou -eq 1) -and ([int]$j.Falhou -eq 0) }) ('sem gravar: {0} | gravando: {1}' -f "$cRuim", "$cBom")
    } finally { $Script:H.Passou = $sv.P; $Script:H.Falhou = $sv.F; $Script:H.Violacoes = $sv.V } }

Test-Caso -Id 'B7' -Tipo Reproducao 'B7 — [Math]::Max(0, <double>) escolhe a sobrecarga INTEIRA (1,234 vira 1); com [Math]::Max(0.0, …), Add-OperacaoRegistro guarda a duração com 2 casas (10,567 − 10,0 = 0,57 s, antes 1) e Get-TimeoutEtapaAD diz "saldo 0.4 s" (antes "saldo 0 s"); nenhum [Math]::Max(0, …) nas duas funções' {
    Reset-CenarioT
    $inteiro = [Math]::Max(0, 1.234)
    Set-Mock 'Get-SegundosMonotonicos' { 10.567 }
    $n = $Script:RegistroOperacoes.Count
    $op = Add-OperacaoRegistro -Tipo 'Teste' -Rotulo 'B7' -Natureza 'Real' -InicioSeg 10.0
    while ($Script:RegistroOperacoes.Count -gt $n) { $Script:RegistroOperacoes.RemoveAt($Script:RegistroOperacoes.Count - 1) }
    $t = Get-TimeoutEtapaAD -ConfiguradoSeg 30 -PrazoSeg 100.4 -AgoraSeg 100 -MinimoSeg 5
    $maxZero = @(foreach ($nome in 'Add-OperacaoRegistro', 'Get-TimeoutEtapaAD') { $fa = Get-FuncaoAstT $nome
        if ($fa) { @($fa.FindAll({ param($x) $x -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and "$($x.Member.Extent.Text)" -ceq 'Max' -and
                                       @($x.Arguments).Count -ge 1 -and $x.Arguments[0] -is [System.Management.Automation.Language.ConstantExpressionAst] -and $x.Arguments[0].Value -is [int] -and
                                       [int]$x.Arguments[0].Value -eq 0 }, $true)) | ForEach-Object { '{0}: {1}' -f $nome, $_.Extent.Text } } })
    Test-TudoT ([ordered]@{ sobrecargaInteira = ($inteiro -eq 1) -and ($inteiro -is [int])
        duracao = [bool]$op -and ([double]$op.DuracaoSegundos -eq 0.57); saldo = "$($t.Motivo)".Contains('saldo 0.4 s') -and -not $t.Iniciar
        semMaxInteiro = ($maxZero.Count -eq 0) }) ('Max(0, 1.234) = {0} | duração = {1} | motivo = {2} | {3}' -f $inteiro, $op.DuracaoSegundos, $t.Motivo, ($maxZero -join '; ')) }

Test-Caso -Id 'B8' -Tipo Reproducao 'B8 — Tools\New-Pacote.ps1: a função de cada etapa grava a saída INTEIRA no -ArquivoLog (inclusive as linhas que a tela não mostra) e o código de saída; a tela mostra só as linhas de resultado; etapa com código diferente de 0 reprova e o código fica no log; TODA execução externa passa pelo Invoke-Etapa (inclusive o gate na cópia extraída do ZIP) e as etapas internas (SHA256SUMS, ZIP, reextração, resultado e erro) gravam a própria linha no log — executadas as funções do PRÓPRIO New-Pacote (AST) com um executável de teste em processo' {
    $tk = $null; $er = $null
    $a = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $raiz 'Tools\New-Pacote.ps1'), [ref]$tk, [ref]$er)
    $defs = @($a.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -cin @('Write-LogEtapa', 'Invoke-Etapa') }, $false))
    $param = @($a.ParamBlock.Parameters | Where-Object { "$($_.Name.VariablePath.UserPath)" -ceq 'ArquivoLog' })
    $log = Join-Path $Script:H.TmpBase 'b8-etapas.log'
    $lexAntes = $global:LASTEXITCODE
    $tela = $null; $erro = $null
    try {
        # o console só pelos REGISTROS de Tests\TelaObjetos.ps1 (Get-RegistrosConsole; regra O1 da 770)
        $tela = Get-RegistrosConsole -ManterSilencioso -Bloco {
            $ArquivoLog = $log; $utf8Log = New-Object System.Text.UTF8Encoding($false)
            foreach ($d in $defs) { . ([scriptblock]::Create($d.Extent.Text)) }
            function Invoke-ExecutavelTesteT { $global:LASTEXITCODE = $Script:CodigoEtapaT; 'linha comum A'; 'RESULTADO [Teste]: 1 PASS | 0 FAIL'; 'linha comum B' }
            $Script:CodigoEtapaT = 0
            Invoke-Etapa 'etapa de teste' 'Invoke-ExecutavelTesteT' @('-File', 'x.ps1')
            $Script:CodigoEtapaT = 3
            try { Invoke-Etapa 'etapa que reprova' 'Invoke-ExecutavelTesteT' @('-File', 'y.ps1') } catch { 'ERRO: ' + $_.Exception.Message }
        } | ForEach-Object { $_.Texto }
    } catch { $erro = $_.Exception.Message } finally { $global:LASTEXITCODE = $lexAntes }
    $txt = if ([IO.File]::Exists($log)) { [IO.File]::ReadAllText($log) } else { '' }
    $tl = @($tela | Where-Object { "$_".Trim() })
    # TODA execução externa passa pelo Invoke-Etapa (a 7.3.7 chamava o gate da cópia extraída à parte e o log perdia o
    # resultado); as etapas internas (SHA256SUMS, ZIP, reextração, resultado e erro) gravam a própria linha no log
    $nativos = @($a.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.InvocationOperator -eq [System.Management.Automation.Language.TokenKind]::Ampersand }, $true))
    $foraEtapa = @($nativos | Where-Object { $p = $_.Parent; while ($p -and -not ($p -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $p.Name -ceq 'Invoke-Etapa')) { $p = $p.Parent }; $null -eq $p })
    $gateCopia = @($a.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -ceq 'Invoke-Etapa' -and $n.Extent.Text.Contains('Gate na cópia extraída do ZIP') -and
        $n.Extent.Text.Contains('$raizVer') -and $n.Extent.Text.Contains("'-VerificarManifesto', '-VerificarResultados'") }, $true))
    $wl = (@($a.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -ceq 'Write-LogEtapa' }, $true) | ForEach-Object { $_.Extent.Text }) -join "`n")
    $fim = $a.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -ceq '$fimPacote' }, $true)
    Test-TudoT ([ordered]@{ funcoes = ($defs.Count -eq 2) -and ($param.Count -eq 1) -and -not $erro
        todasPeloInvokeEtapa = ($nativos.Count -eq 1) -and ($foraEtapa.Count -eq 0) -and ($gateCopia.Count -eq 1)
        internasNoLog = $wl.Contains('--> SHA256SUMS.txt') -and $wl.Contains('--> ZIP: ') -and $wl.Contains('DIVERGENTE no ZIP') -and $wl.Contains('--> Reextração do ZIP') -and
                        $wl.Contains('"ERRO: {0}"') -and $wl.Contains('REMOVIDO') -and $wl.Contains('Write-LogEtapa $l') -and ($null -ne $fim) -and
                        $fim.Extent.Text.Contains('PACOTE GERADO') -and $fim.Extent.Text.Contains('SHA-256 do ZIP')
        logInteiro = $txt.Contains("--> etapa de teste`r`n    linha comum A`r`n    RESULTADO [Teste]: 1 PASS | 0 FAIL`r`n    linha comum B`r`n    [código de saída da etapa: 0]`r`n") -and
                     $txt.Contains('    [código de saída da etapa: 3]')
        tela = ((@($tl | Where-Object { $_ -notmatch '^-->' -and $_ -notmatch '^ERRO: ' }) -join '|') -ceq '    RESULTADO [Teste]: 1 PASS | 0 FAIL|    RESULTADO [Teste]: 1 PASS | 0 FAIL') -and
               (@($tl | Where-Object { $_ -match 'linha comum' }).Count -eq 0)
        reprova = (@($tl | Where-Object { $_ -match '^ERRO: Etapa reprovada \(etapa que reprova\): código 3\.' }).Count -eq 1) }) ('tela: {0} | erro: {1} | execuções externas: {2}, fora do Invoke-Etapa: {3}; gate da cópia pelo Invoke-Etapa: {4}' -f ($tl -join ' / '), $erro, $nativos.Count, $foraEtapa.Count, $gateCopia.Count) }

Test-Caso -Id 'B9' -Tipo Reproducao 'B9 — Tools\New-BundleModulo.ps1 diz o que faz: cada região guarda o texto NORMALIZADO (sem BOM, CRLF, sem linhas em branco no fim) e o hash é desse texto — a ajuda não diz mais "texto INALTERADO"; Get-TextoNormalizado faz exatamente isso' {
    $t = [IO.File]::ReadAllText((Join-Path $raiz 'Tools\New-BundleModulo.ps1'))
    $nl = & { . (Join-Path $raiz 'Tools\New-BundleModulo.ps1') -SomenteFuncoes; Get-TextoNormalizado ([string][char]0xFEFF + "linha 1`nlinha 2`r`n`r`n  `n") }
    Test-TudoT ([ordered]@{ ajuda = $t.Contains('sha256=<SHA-256 do texto normalizado>') -and $t.Contains('texto NORMALIZADO: sem BOM, CRLF, sem linhas em branco no fim') -and -not $t.Contains('texto INALTERADO')
        normaliza = ("$nl" -ceq "linha 1`r`nlinha 2") }) ('normalizado: [{0}]' -f ("$nl" -replace "`r", '\r' -replace "`n", '\n')) }
}

Reset-TodosMocks
$codigoSaida800 = Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp   # a sandbox da suíte não fica no TEMP de quem roda os testes
exit $codigoSaida800
