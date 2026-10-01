#Requires -Version 5.1
<#
.SYNOPSIS
    Extrai e compara o CONTRATO público de duas versões do script, só por AST.

.DESCRIPTION
    Contagem de funções não prova compatibilidade. Este comparador lê, sem
    executar nada:
      - parâmetros do script (tipo, ValidateSet, ValidateRange, padrão);
      - tabela de códigos de saída ($Script:ExitCode);
      - tarefas válidas (Get-TarefasValidas) e descontinuadas;
      - esquema de configuração ($Script:Schema): tipo, padrão e se é destrutiva.
    e produz uma tabela Markdown das diferenças (para o CHANGELOG).
.EXAMPLE
    .\Compare-Contrato.ps1 -Base ..\ref\7.3.0\Manutencao-Windows.ps1 -Novo ..\Manutencao-Windows.ps1 -Markdown contrato.md
#>
param(
    [Parameter(Mandatory = $true)][string]$Base,
    [Parameter(Mandatory = $true)][string]$Novo,
    [string]$Markdown
)

function Get-ValorLiteral { param($Ast) if ($null -eq $Ast) { return $null }; return ($Ast.Extent.Text -replace '\s+', ' ').Trim() }

function Get-ContratoScript {
    param([string]$Caminho)
    $tk = $null; $e = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($Caminho, [ref]$tk, [ref]$e)
    $c = [ordered]@{ Arquivo = $Caminho; ErrosParser = $e.Count; Parametros = [ordered]@{}; CodigosSaida = [ordered]@{}; Tarefas = @(); TarefasDescontinuadas = @(); Esquema = [ordered]@{} }
    if ($ast.ParamBlock) {
        foreach ($p in $ast.ParamBlock.Parameters) {
            $nome = $p.Name.VariablePath.UserPath
            $attrs = @($p.Attributes | ForEach-Object {
                if ($_ -is [System.Management.Automation.Language.AttributeAst]) { '{0}({1})' -f $_.TypeName.Name, (($_.PositionalArguments | ForEach-Object { Get-ValorLiteral $_ }) -join ',') }
                else { "[$($_.TypeName.Name)]" } })
            $c.Parametros[$nome] = [ordered]@{ Atributos = ($attrs -join ' '); Padrao = (Get-ValorLiteral $p.DefaultValue) }
        }
    }
    foreach ($s in $ast.EndBlock.Statements) {
        if ($s -isnot [System.Management.Automation.Language.AssignmentStatementAst]) { continue }
        $alvo = $s.Left.Extent.Text
        $ht = $s.Right.Find({ param($n) $n -is [System.Management.Automation.Language.HashtableAst] }, $true)
        if ($alvo -eq '$Script:ExitCode' -and $ht) {
            foreach ($kv in $ht.KeyValuePairs) { $c.CodigosSaida[(Get-ValorLiteral $kv.Item1)] = (Get-ValorLiteral $kv.Item2) }
        }
        if ($alvo -eq '$Script:TarefasDescontinuadas' -and $ht) {
            $c.TarefasDescontinuadas = @($ht.KeyValuePairs | ForEach-Object { (Get-ValorLiteral $_.Item1).Trim("'") })
        }
        if ($alvo -eq '$Script:Schema' -and $ht) {
            foreach ($kv in $ht.KeyValuePairs) {
                $det = [ordered]@{ Tipo = $null; Padrao = $null; Destrutiva = $null }
                $inner = $kv.Item2.Find({ param($n) $n -is [System.Management.Automation.Language.HashtableAst] }, $true)
                if ($inner) { foreach ($ikv in $inner.KeyValuePairs) { $k = Get-ValorLiteral $ikv.Item1; if ($det.Contains($k)) { $det[$k] = Get-ValorLiteral $ikv.Item2 } } }
                $c.Esquema[(Get-ValorLiteral $kv.Item1)] = $det
            }
        }
    }
    $fT = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-TarefasValidas' }, $true)
    if ($fT) { $c.Tarefas = @($fT.Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value }) }
    return $c
}

$a = Get-ContratoScript -Caminho $Base
$b = Get-ContratoScript -Caminho $Novo
$linhas = New-Object System.Collections.ArrayList
function Add-Dif { param($Area, $Item, $Antes, $Depois) [void]$linhas.Add([pscustomobject]@{ Area = $Area; Item = $Item; Antes = "$Antes"; Depois = "$Depois" }) }

foreach ($k in @(@($a.Parametros.Keys) + @($b.Parametros.Keys) | Select-Object -Unique)) {
    $x = $a.Parametros[$k]; $y = $b.Parametros[$k]
    if (-not $x) { Add-Dif 'Parâmetro' "-$k" '(não existe)' "$($y.Atributos) = $($y.Padrao)"; continue }
    if (-not $y) { Add-Dif 'Parâmetro' "-$k" "$($x.Atributos)" '(REMOVIDO)'; continue }
    if ($x.Atributos -ne $y.Atributos -or $x.Padrao -ne $y.Padrao) { Add-Dif 'Parâmetro' "-$k" "$($x.Atributos) = $($x.Padrao)" "$($y.Atributos) = $($y.Padrao)" }
}
foreach ($k in @(@($a.CodigosSaida.Keys) + @($b.CodigosSaida.Keys) | Select-Object -Unique)) {
    if ($a.CodigosSaida[$k] -ne $b.CodigosSaida[$k]) { Add-Dif 'Código de saída' $k $a.CodigosSaida[$k] $b.CodigosSaida[$k] }
}
foreach ($t in @(@($a.Tarefas) + @($b.Tarefas) | Select-Object -Unique)) {
    $ea = $a.Tarefas -contains $t; $eb = $b.Tarefas -contains $t
    if ($ea -and -not $eb) { Add-Dif 'Tarefa' $t 'válida' $(if ($b.TarefasDescontinuadas -contains $t) { 'DESCONTINUADA (código 7)' } else { 'REMOVIDA' }) }
    elseif ($eb -and -not $ea) { Add-Dif 'Tarefa' $t '(não existe)' 'válida' }
}
foreach ($k in @(@($a.Esquema.Keys) + @($b.Esquema.Keys) | Select-Object -Unique)) {
    $x = $a.Esquema[$k]; $y = $b.Esquema[$k]
    if (-not $x) { Add-Dif 'Configuração' $k '(não existe)' "tipo $($y.Tipo), padrão $($y.Padrao)"; continue }
    if (-not $y) { Add-Dif 'Configuração' $k "padrão $($x.Padrao)" '(REMOVIDA)'; continue }
    if ($x.Padrao -ne $y.Padrao -or $x.Tipo -ne $y.Tipo -or $x.Destrutiva -ne $y.Destrutiva) { Add-Dif 'Configuração' $k "tipo $($x.Tipo), padrão $($x.Padrao)" "tipo $($y.Tipo), padrão $($y.Padrao)" }
}

$md = @('| Área | Item | Antes | Depois |', '|---|---|---|---|') + @($linhas | ForEach-Object { '| {0} | `{1}` | {2} | {3} |' -f $_.Area, $_.Item, ($_.Antes -replace '\|', '\|'), ($_.Depois -replace '\|', '\|') })
if ($Markdown) { $md | Set-Content -LiteralPath $Markdown -Encoding UTF8 }
$linhas | Format-Table -AutoSize | Out-String -Width 220
("Parâmetros: {0} -> {1} | códigos de saída: {2} -> {3} | tarefas: {4} -> {5} | chaves de configuração: {6} -> {7} | diferenças: {8}" -f `
    $a.Parametros.Count, $b.Parametros.Count, $a.CodigosSaida.Count, $b.CodigosSaida.Count, @($a.Tarefas).Count, @($b.Tarefas).Count, $a.Esquema.Count, $b.Esquema.Count, $linhas.Count)
