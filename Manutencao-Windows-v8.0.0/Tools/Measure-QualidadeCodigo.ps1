#Requires -Version 5.1
<#
.SYNOPSIS
    8.0.0 — medida de QUALIDADE do código do módulo, só pelo PARSER (nada do projeto é executado nem carregado).

.DESCRIPTION
    Lê, pelo parser do PowerShell, a entrada (Manutencao-Windows.ps1), o módulo raiz (.psm1) e os arquivos de
    Modulo\ManutencaoWindows\Privado, e devolve um objeto com:
      - por ARQUIVO: linhas, funções, BOM, fim de linha (CRLF/LF/misto), tabulações, espaços no fim da linha,
        linhas com mais de 200 caracteres e erros de parser;
      - por FUNÇÃO: linhas, complexidade ciclomática aproximada (1 + if/elseif + cláusulas de switch + laços
        + catch + trap + -and/-or), aninhamento máximo, parâmetros, ajuda (comentário de bloco no início do corpo ou logo
        antes de "function") e catch vazio sem comentário;
      - ACHADOS de regra: Invoke-Expression, apelidos de comando (lista FIXA, igual nos dois motores),
        atribuição em $global:, mudança de $ErrorActionPreference fora de função, Write-Host em parte sem
        tela, arquivo acima de -MaxLinhasArquivo e função acima de -MaxLinhasFuncao;
      - DUPLICAÇÃO: janelas de -JanelaDuplicacao linhas iguais (sem comentários, espaços normalizados, sem
        linhas só de chaves/parênteses) que aparecem em mais de um lugar.
    -Saida grava o objeto em JSON (UTF-8 sem BOM). Sem -Saida, só devolve o objeto.

.PARAMETER Raiz
    Pasta do projeto (a que contém Manutencao-Windows.ps1 e Modulo).

.EXAMPLE
    .\Measure-QualidadeCodigo.ps1 -Raiz 'C:\...\Manutencao-Windows-v8.0.0' -Saida '.\qualidade.json'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Raiz,
    [string]$Saida,
    [int]$MaxLinhasArquivo = 600,
    [int]$MaxLinhasFuncao = 150,
    [int]$MaxComplexidade = 25,
    [int]$JanelaDuplicacao = 6
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

# Apelidos FIXOS (não Get-Alias: o 5.1 tem curl/wget/sc e o 7 não) — os de uso comum em scripts.
$apelidos = @('%', '?', 'ac', 'cat', 'cd', 'chdir', 'clc', 'clear', 'cls', 'copy', 'cp', 'del', 'diff', 'dir', 'echo',
              'epal', 'erase', 'fc', 'fl', 'foreach', 'ft', 'fw', 'gal', 'gc', 'gci', 'gcm', 'gdr', 'ghy', 'gi', 'gl',
              'gm', 'gp', 'gps', 'group', 'gsv', 'gu', 'gv', 'gwmi', 'h', 'history', 'icm', 'iex', 'ihy', 'ii', 'ipal',
              'ipcsv', 'irm', 'iwr', 'kill', 'ls', 'man', 'md', 'measure', 'mi', 'mount', 'move', 'mp', 'mv', 'nal',
              'ndr', 'ni', 'nv', 'ogv', 'popd', 'ps', 'pushd', 'pwd', 'r', 'rd', 'ren', 'ri', 'rm', 'rmdir', 'rni',
              'rnp', 'rp', 'rv', 'rvpa', 'sajb', 'sal', 'saps', 'sasv', 'sc', 'select', 'set', 'si', 'sl', 'sleep',
              'sls', 'sort', 'sp', 'spps', 'spsv', 'start', 'sv', 'tee', 'type', 'where', 'write', 'curl', 'wget')
$apelidosSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
foreach ($a in $apelidos) { [void]$apelidosSet.Add($a) }

$raizN = (Resolve-Path -LiteralPath $Raiz).ProviderPath
$privado = Join-Path $raizN 'Modulo\ManutencaoWindows\Privado'
$arquivos = New-Object System.Collections.ArrayList
foreach ($p in @((Join-Path $raizN 'Manutencao-Windows.ps1'), (Join-Path $raizN 'Modulo\ManutencaoWindows\ManutencaoWindows.psm1'))) {
    if (Test-Path -LiteralPath $p) { [void]$arquivos.Add((Get-Item -LiteralPath $p)) }
}
foreach ($f in @(Get-ChildItem -LiteralPath $privado -Filter '*.ps1' -File | Sort-Object Name)) { [void]$arquivos.Add($f) }

# Partes de TELA (Write-Host é o meio de saída delas): 14*, as "Tela"/"Acoes"/"Menus" e a entrada.
function Test-ParteDeTela {
    param([string]$Nome)
    return ($Nome -match '^14' -or $Nome -match 'Tela|Acoes|Menus|Inicializacao|Orquestracao|Manutencao-Windows\.ps1$')
}

function Get-RelativoQualidade { param([string]$Caminho) return $Caminho.Substring($raizN.Length).TrimStart('\') }

$tiposControle = @('IfStatementAst', 'SwitchStatementAst', 'ForEachStatementAst', 'ForStatementAst', 'WhileStatementAst',
                   'DoWhileStatementAst', 'DoUntilStatementAst', 'TryStatementAst', 'TrapStatementAst')

$resArquivos = New-Object System.Collections.ArrayList
$resFuncoes = New-Object System.Collections.ArrayList
$achados = New-Object System.Collections.ArrayList
$janelas = @{}

foreach ($arq in $arquivos) {
    $rel = Get-RelativoQualidade $arq.FullName
    $bytes = [System.IO.File]::ReadAllBytes($arq.FullName)
    $temBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    $texto = [System.Text.Encoding]::UTF8.GetString($bytes)
    if ($temBom) { $texto = $texto.Substring(1) }
    $crlf = ([regex]::Matches($texto, "`r`n")).Count
    $lfSo = ([regex]::Matches($texto, "(?<!`r)`n")).Count
    $fimLinha = if ($crlf -gt 0 -and $lfSo -eq 0) { 'CRLF' } elseif ($lfSo -gt 0 -and $crlf -eq 0) { 'LF' } elseif ($crlf -eq 0 -and $lfSo -eq 0) { 'nenhum' } else { 'misto' }
    $linhas = $texto -split "`r?`n"
    $nTab = @($linhas | Where-Object { $_.Contains("`t") }).Count
    $nEspacoFim = @($linhas | Where-Object { $_ -match '[ \t]+$' }).Count
    $nLongas = @($linhas | Where-Object { $_.Length -gt 200 }).Count

    $tokens = $null; $erros = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($arq.FullName, [ref]$tokens, [ref]$erros)
    $funcoes = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))

    [void]$resArquivos.Add([pscustomobject]@{
        Arquivo = $rel; Linhas = $linhas.Count; Funcoes = $funcoes.Count; Bom = $temBom; FimDeLinha = $fimLinha
        LinhasComTab = $nTab; LinhasComEspacoNoFim = $nEspacoFim; LinhasLongas = $nLongas; ErrosParser = @($erros).Count })
    if (@($erros).Count) { [void]$achados.Add([pscustomobject]@{ Regra = 'ErroParser'; Arquivo = $rel; Linha = $erros[0].Extent.StartLineNumber; Texto = $erros[0].Message }) }
    if ($linhas.Count -gt $MaxLinhasArquivo -and $rel -like 'Modulo*Privado*') {
        [void]$achados.Add([pscustomobject]@{ Regra = 'ArquivoLongo'; Arquivo = $rel; Linha = 1; Texto = ('{0} linhas (limite {1})' -f $linhas.Count, $MaxLinhasArquivo) })
    }

    # --- regras por comando/atribuição
    foreach ($c in @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true))) {
        $nome = $c.GetCommandName()
        if (-not $nome) { continue }
        if ($nome -eq 'Invoke-Expression' -or $nome -eq 'iex') {
            [void]$achados.Add([pscustomobject]@{ Regra = 'InvokeExpression'; Arquivo = $rel; Linha = $c.Extent.StartLineNumber; Texto = $c.Extent.Text.Split("`n")[0].Trim() })
        }
        if ($apelidosSet.Contains($nome)) {
            [void]$achados.Add([pscustomobject]@{ Regra = 'Apelido'; Arquivo = $rel; Linha = $c.Extent.StartLineNumber; Texto = $nome })
        }
        if ($nome -eq 'Write-Host' -and -not (Test-ParteDeTela -Nome $arq.Name)) {
            [void]$achados.Add([pscustomobject]@{ Regra = 'WriteHostForaDaTela'; Arquivo = $rel; Linha = $c.Extent.StartLineNumber; Texto = 'Write-Host' })
        }
    }
    foreach ($at in @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true))) {
        $esq = $at.Left
        while ($esq -is [System.Management.Automation.Language.ConvertExpressionAst]) { $esq = $esq.Child }
        if ($esq -is [System.Management.Automation.Language.VariableExpressionAst]) {
            $vp = $esq.VariablePath
            if ($vp.IsGlobal) { [void]$achados.Add([pscustomobject]@{ Regra = 'AtribuicaoGlobal'; Arquivo = $rel; Linha = $at.Extent.StartLineNumber; Texto = $at.Extent.Text.Split("`n")[0].Trim() }) }
            if ($vp.UserPath -match '^(global:|script:)?ErrorActionPreference$') {
                $dentro = $false; $p = $at.Parent
                while ($p) { if ($p -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $dentro = $true; break }; $p = $p.Parent }
                if (-not $dentro) { [void]$achados.Add([pscustomobject]@{ Regra = 'ErrorActionPreferenceNoTopo'; Arquivo = $rel; Linha = $at.Extent.StartLineNumber; Texto = $at.Extent.Text.Trim() }) }
            }
        }
    }

    # --- por função
    foreach ($fn in $funcoes) {
        $ini = $fn.Extent.StartLineNumber; $fim = $fn.Extent.EndLineNumber
        $cx = 1
        $nos = @($fn.Body.FindAll({ param($n) $true }, $true))
        foreach ($n in $nos) {
            $tn = $n.GetType().Name
            switch ($tn) {
                'IfStatementAst'      { $cx += @($n.Clauses).Count }
                'SwitchStatementAst'  { $cx += @($n.Clauses).Count }
                'ForEachStatementAst' { $cx++ }
                'ForStatementAst'     { $cx++ }
                'WhileStatementAst'   { $cx++ }
                'DoWhileStatementAst' { $cx++ }
                'DoUntilStatementAst' { $cx++ }
                'CatchClauseAst'      { $cx++ }
                'TrapStatementAst'    { $cx++ }
                'BinaryExpressionAst' { if ("$($n.Operator)" -in @('And', 'Or')) { $cx++ } }
            }
        }
        # aninhamento: quantos ancestrais de controle entre o nó e a função
        $maxProf = 0
        foreach ($n in $nos) {
            if ($tiposControle -notcontains $n.GetType().Name) { continue }
            $prof = 1; $p = $n.Parent
            while ($p -and $p -ne $fn) { if ($tiposControle -contains $p.GetType().Name) { $prof++ }; $p = $p.Parent }
            if ($prof -gt $maxProf) { $maxProf = $prof }
        }
        $nPar = 0
        if ($fn.Parameters) { $nPar = @($fn.Parameters).Count }
        elseif ($fn.Body.ParamBlock -and $fn.Body.ParamBlock.Parameters) { $nPar = @($fn.Body.ParamBlock.Parameters).Count }
        # ajuda: comentário de bloco como 1º token do corpo, ou terminando na linha anterior ao "function"
        $temAjuda = $false
        $abre = $fn.Body.Extent.StartOffset
        $primeiro = $null
        foreach ($t in $tokens) {
            if ($t.Extent.StartOffset -le $abre) { continue }
            if ($t.Kind -eq 'NewLine' -or $t.Kind -eq 'LineContinuation') { continue }
            $primeiro = $t; break
        }
        if ($primeiro -and $primeiro.Kind -eq 'Comment' -and $primeiro.Text.StartsWith('<#')) { $temAjuda = $true }
        if (-not $temAjuda) {
            foreach ($t in $tokens) {
                if ($t.Kind -eq 'Comment' -and $t.Text.StartsWith('<#') -and $t.Extent.EndLineNumber -eq ($ini - 1)) { $temAjuda = $true; break }
                if ($t.Extent.StartLineNumber -ge $ini) { break }
            }
        }
        $comentarioLinha = $false
        if (-not $temAjuda -and $primeiro -and $primeiro.Kind -eq 'Comment') { $comentarioLinha = $true }
        # catch vazio: sem instrução e sem comentário dentro
        $catchVazios = 0
        foreach ($cc in @($fn.Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.CatchClauseAst] }, $true))) {
            if (@($cc.Body.Statements).Count -eq 0) {
                $s = $cc.Body.Extent.StartOffset; $e = $cc.Body.Extent.EndOffset
                $temComentario = $false
                foreach ($t in $tokens) { if ($t.Kind -eq 'Comment' -and $t.Extent.StartOffset -gt $s -and $t.Extent.EndOffset -lt $e) { $temComentario = $true; break } }
                if (-not $temComentario) { $catchVazios++ }
            }
        }
        [void]$resFuncoes.Add([pscustomobject]@{
            Funcao = $fn.Name; Arquivo = $rel; Linha = $ini; Linhas = ($fim - $ini + 1); Complexidade = $cx; Aninhamento = $maxProf
            Parametros = $nPar; TemAjuda = $temAjuda; SoComentarioDeLinha = $comentarioLinha; CatchVazioSemComentario = $catchVazios })
        if (($fim - $ini + 1) -gt $MaxLinhasFuncao) { [void]$achados.Add([pscustomobject]@{ Regra = 'FuncaoLonga'; Arquivo = $rel; Linha = $ini; Texto = ('{0}: {1} linhas' -f $fn.Name, ($fim - $ini + 1)) }) }
        if ($cx -gt $MaxComplexidade) { [void]$achados.Add([pscustomobject]@{ Regra = 'ComplexidadeAlta'; Arquivo = $rel; Linha = $ini; Texto = ('{0}: {1}' -f $fn.Name, $cx) }) }
    }

    # --- janelas para a duplicação (texto sem comentários, por linha)
    $semComentario = New-Object System.Text.StringBuilder $texto
    foreach ($t in @($tokens | Where-Object { $_.Kind -eq 'Comment' } | Sort-Object { $_.Extent.StartOffset } -Descending)) {
        $s = $t.Extent.StartOffset; $len = $t.Extent.EndOffset - $s
        $troca = ($texto.Substring($s, $len) -replace '[^\r\n]', ' ')
        [void]$semComentario.Remove($s, $len); [void]$semComentario.Insert($s, $troca)
    }
    $ls = "$semComentario" -split "`r?`n"
    $norm = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $ls.Count; $i++) {
        $x = ($ls[$i] -replace '\s+', ' ').Trim()
        if (-not $x -or $x -match '^[\{\}\(\)\[\];,]+$') { continue }
        [void]$norm.Add([pscustomobject]@{ L = $i + 1; T = $x })
    }
    for ($i = 0; $i -le $norm.Count - $JanelaDuplicacao; $i++) {
        $chave = (@($norm[$i..($i + $JanelaDuplicacao - 1)] | ForEach-Object { $_.T }) -join "`n")
        if (-not $janelas.ContainsKey($chave)) { $janelas[$chave] = New-Object System.Collections.ArrayList }
        [void]$janelas[$chave].Add(('{0}:{1}' -f $rel, $norm[$i].L))
    }
}

$dup = @(foreach ($k in $janelas.Keys) { $o = @($janelas[$k]); if ($o.Count -gt 1) { [pscustomobject]@{ Ocorrencias = $o.Count; Locais = $o; Primeira = ($k -split "`n")[0] } } })
$dupOrd = @($dup | Sort-Object -Property @{ Expression = 'Ocorrencias'; Descending = $true }, @{ Expression = { $_.Locais[0] } })

$fnArr = @($resFuncoes)
$semAjuda = @($fnArr | Where-Object { -not $_.TemAjuda })
$resumo = [pscustomobject]@{
    Arquivos = $resArquivos.Count
    LinhasTotais = (@($resArquivos) | Measure-Object -Property Linhas -Sum).Sum
    Funcoes = $fnArr.Count
    FuncoesSemAjuda = $semAjuda.Count
    FuncoesSoComentarioDeLinha = @($fnArr | Where-Object { $_.SoComentarioDeLinha }).Count
    ArquivosAcimaDoLimite = @(@($resArquivos) | Where-Object { $_.Arquivo -like 'Modulo*Privado*' -and $_.Linhas -gt $MaxLinhasArquivo }).Count
    FuncoesLongas = @($fnArr | Where-Object { $_.Linhas -gt $MaxLinhasFuncao }).Count
    FuncoesComplexas = @($fnArr | Where-Object { $_.Complexidade -gt $MaxComplexidade }).Count
    ComplexidadeMediana = $(if ($fnArr.Count) { @($fnArr | Sort-Object Complexidade)[[int][Math]::Floor($fnArr.Count / 2)].Complexidade } else { 0 })
    ComplexidadeMaxima = $(if ($fnArr.Count) { (@($fnArr) | Measure-Object -Property Complexidade -Maximum).Maximum } else { 0 })
    AninhamentoMaximo = $(if ($fnArr.Count) { (@($fnArr) | Measure-Object -Property Aninhamento -Maximum).Maximum } else { 0 })
    CatchVazioSemComentario = (@($fnArr) | Measure-Object -Property CatchVazioSemComentario -Sum).Sum
    JanelasDuplicadas = $dup.Count
    OcorrenciasDuplicadas = (@($dup) | Measure-Object -Property Ocorrencias -Sum).Sum
    ArquivosSemBom = @(@($resArquivos) | Where-Object { -not $_.Bom }).Count
    ArquivosNaoCrlf = @(@($resArquivos) | Where-Object { $_.FimDeLinha -ne 'CRLF' }).Count
    LinhasComTab = (@($resArquivos) | Measure-Object -Property LinhasComTab -Sum).Sum
    LinhasComEspacoNoFim = (@($resArquivos) | Measure-Object -Property LinhasComEspacoNoFim -Sum).Sum
    ErrosParser = (@($resArquivos) | Measure-Object -Property ErrosParser -Sum).Sum
    AchadosPorRegra = [ordered]@{}
}
foreach ($g in @($achados | Group-Object Regra | Sort-Object Name)) { $resumo.AchadosPorRegra[$g.Name] = $g.Count }

$resultado = [pscustomobject]@{
    Esquema = 1; Raiz = (Split-Path -Leaf $raizN); Limites = [ordered]@{ ArquivoLinhas = $MaxLinhasArquivo; FuncaoLinhas = $MaxLinhasFuncao; Complexidade = $MaxComplexidade; JanelaDuplicacao = $JanelaDuplicacao }
    Resumo = $resumo; Arquivos = @($resArquivos); Funcoes = $fnArr; Achados = @($achados); Duplicacoes = @($dupOrd | Select-Object -First 60)
}
if ($Saida) {
    $json = $resultado | ConvertTo-Json -Depth 6
    [System.IO.File]::WriteAllText($Saida, $json, (New-Object System.Text.UTF8Encoding($false)))
}
$resultado
