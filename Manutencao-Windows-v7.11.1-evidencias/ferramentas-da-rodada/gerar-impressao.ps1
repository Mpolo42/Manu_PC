param([Parameter(Mandatory = $true)][string]$Base, [Parameter(Mandatory = $true)][string]$Ferramentas, [Parameter(Mandatory = $true)][string]$Zip,
      [Parameter(Mandatory = $true)][string]$SaidaJson, [Parameter(Mandatory = $true)][string]$SaidaTxt, [Parameter(Mandatory = $true)][string]$Trabalho)
# SÓ LEITURA da base (7.11.0) e do ZIP; grava só os dois arquivos de saída e a extração em -Trabalho.
$ErrorActionPreference = 'Stop'
. (Join-Path $Ferramentas 'CodigoFonte.ps1')
function Get-Sha([byte[]]$B) { $s = [Security.Cryptography.SHA256]::Create(); try { (($s.ComputeHash($B) | ForEach-Object { $_.ToString('X2') }) -join '') } finally { $s.Dispose() } }
function Get-HashTextoT([string]$Texto) { Get-Sha ([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n", "`n"))) }
$entrada = Join-Path $Base 'Manutencao-Windows.ps1'
# 1) equivalência fonte x regiões do bundle do ZIP
Add-Type -AssemblyName System.IO.Compression.FileSystem
if (Test-Path -LiteralPath $Trabalho) { throw "pasta de trabalho já existe: $Trabalho" }
[IO.Directory]::CreateDirectory($Trabalho) | Out-Null
$z = [IO.Compression.ZipFile]::OpenRead($Zip)
try {
    $e = @($z.Entries | Where-Object { $_.FullName -match 'Modulo/ManutencaoWindows/ManutencaoWindows\.psm1$' })[0]
    $dest = Join-Path $Trabalho 'ManutencaoWindows.psm1'
    [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest)
} finally { $z.Dispose() }
$txt = [IO.File]::ReadAllText($dest); if ($txt[0] -eq [char]0xFEFF) { $txt = $txt.Substring(1) }
$reg = @{}
foreach ($m in [regex]::Matches($txt, '(?m)^#region (\S+\.ps1) sha256=([0-9A-F]{64})\r?$')) { $reg[$m.Groups[1].Value] = $m.Groups[2].Value }
$div = @()
foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $Base 'Modulo\ManutencaoWindows\Privado') -Filter '*.ps1')) {
    $t = [IO.File]::ReadAllText($f.FullName); if ($t.Length -gt 0 -and $t[0] -eq [char]0xFEFF) { $t = $t.Substring(1) }
    $t = (($t -replace "`r`n", "`n" -replace "`r", "`n").TrimEnd("`n", ' ', "`t")) -replace "`n", "`r`n"
    $h = Get-Sha ([Text.Encoding]::UTF8.GetBytes($t))
    if ($reg[$f.Name] -ne $h) { $div += $f.Name }
}
"regioes no ZIP: $($reg.Count); arquivos divergentes: $($div.Count) $($div -join ',')"
if ($div.Count -or $reg.Count -ne 39) { throw 'fonte da base NÃO corresponde ao bundle do ZIP' }
# 2) impressão das funções, assinaturas e atribuições
$ast = Get-AstCodigo -Caminho $entrada
$fs = @($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))
$fun = [ordered]@{}; $ass = [ordered]@{}; $anin = @()
foreach ($f in ($fs | Sort-Object Name)) {
    $fun[$f.Name] = Get-HashTextoT $f.Extent.Text
    $ps = if ($f.Body.ParamBlock) { @($f.Body.ParamBlock.Parameters) } else { @($f.Parameters) }
    $ass[$f.Name] = Get-HashTextoT ((@($ps | ForEach-Object { $_.Extent.Text -replace '\s+', ' ' })) -join ' | ')
    $p = $f.Parent; while ($p) { if ($p -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $anin += $f.Name; break }; $p = $p.Parent }
}
$atr = [ordered]@{}
foreach ($arq in (Get-ArquivosFuncoesModulo -Caminho $entrada)) {
    $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseFile($arq, [ref]$tk, [ref]$er)
    foreach ($s in $a.EndBlock.Statements) { if ($s -isnot [System.Management.Automation.Language.AssignmentStatementAst]) { continue }; $k = $s.Left.Extent.Text; if ($atr.Contains($k)) { $atr[$k] += "`n" + $s.Extent.Text } else { $atr[$k] = $s.Extent.Text } }
}
$atrH = [ordered]@{}; foreach ($k in $atr.Keys) { $atrH[$k] = Get-HashTextoT $atr[$k] }
$zipSha = (Get-FileHash -LiteralPath $Zip -Algorithm SHA256).Hash
$codigo = Get-HashCodigo -Caminho $entrada
$obj = [ordered]@{
    Descricao = 'SHA-256 (UTF-8, quebras de linha normalizadas para LF) do texto de cada função da 7.11.0 (Funcoes), da assinatura (Assinaturas: o bloco de parâmetros normalizado) e das atribuições de primeiro nível do módulo (Atribuicoes). Tests\Invoke-TestesRevisao7111.ps1 exige que tudo exista com o mesmo texto, salvo as alterações declaradas para a 7.11.1 (Tests\Alteracoes-Declaradas.ps1).'
    Origem = ('Manutencao-Windows-v7.11.0.zip (SHA-256 {0}); textos lidos da fonte modular Manutencao-Windows-v7.11.0 (código da fonte SHA-256 {1}; equivalência às 39 regiões do bundle do ZIP comprovada antes da cópia)' -f $zipSha, $codigo)
    Total = $fs.Count; Aninhadas = @($anin | Select-Object -Unique); Funcoes = $fun; Assinaturas = $ass; Atribuicoes = $atrH
}
$json = $obj | ConvertTo-Json -Depth 5
[IO.File]::WriteAllText($SaidaJson, ($json -replace "`r?`n", "`r`n") + "`r`n", (New-Object Text.UTF8Encoding($false)))
$linhas = @(('# Funções da 7.11.0 (Manutencao-Windows-v7.11.0.zip, SHA-256 {0}).' -f $zipSha)) + @($fun.Keys)
[IO.File]::WriteAllText($SaidaTxt, (($linhas -join "`r`n") + "`r`n"), (New-Object Text.UTF8Encoding($false)))
"funções: $($fs.Count); aninhadas: $($anin -join ','); atribuições: $($atrH.Count); código fonte: $codigo; zip: $zipSha"
