#Requires -Version 5.1
<#
.SYNOPSIS
    7.7 — gera o módulo EMPACOTADO (um único ManutencaoWindows.psm1) a partir da
    fonte modular (Privado\*.ps1), para o pacote entregue. Chamado pelo
    Tools\New-Pacote.ps1; também avulso.

.DESCRIPTION
    Lê a fonte (manifesto, módulo raiz e Privado\*.ps1 na ordem de
    $Script:ArquivosModulo) e grava em -Destino, que precisa ser OUTRA pasta,
    inexistente ou vazia — a fonte nunca é alterada:
      ManutencaoWindows.psm1  cabeçalho ($Script:ModuloEmpacotado = $true e a lista
                              dos arquivos de origem), uma região por arquivo
                              ("#region <arquivo> sha256=<SHA-256 do texto normalizado>",
                              texto NORMALIZADO: sem BOM, CRLF, sem linhas em branco no fim —
                              8.0.0, B9: antes dizia "inalterado") e, no fim, a exportação protegida por
                              "if ($ExecutionContext.SessionState.Module)" (só vale
                              quando importado como módulo; no dot-source dos testes
                              nada executa);
      ManutencaoWindows.psd1  o manifesto da fonte com FileList = psd1 + psm1.
    Antes de terminar, confere: sintaxe; cada região = arquivo de origem (texto e
    SHA-256); mesmas funções, na mesma quantidade; mesma exportação. Qualquer
    divergência => exceção e nada é considerado gerado.
    Ganho medido na 7.7 (sem assinatura): importação ~7% mais rápida no Windows
    PowerShell 5.1 e ~22% no PowerShell 7; com AllSigned, 1 arquivo de código do
    módulo a verificar em vez de 22 (.psm1 + 21 de Privado; não medido).

.EXAMPLE
    .\New-BundleModulo.ps1 -Origem ..\Modulo\ManutencaoWindows -Destino C:\temp\pacote\Modulo\ManutencaoWindows
#>
param(
    [string]$Origem = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Modulo\ManutencaoWindows'),
    [string]$Destino,
    [switch]$SomenteFuncoes
)

function Get-TextoNormalizado {
    <# PURA: texto sem BOM, quebras CRLF e sem linhas em branco no fim. #>
    param([string]$Texto)
    $t = "$Texto"
    if ($t.Length -gt 0 -and $t[0] -eq [char]0xFEFF) { $t = $t.Substring(1) }
    $t = $t -replace "`r`n", "`n" -replace "`r", "`n"
    return ($t.TrimEnd("`n", ' ', "`t") -replace "`n", "`r`n")
}

function Get-Sha256Texto {
    param([string]$Texto)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return (($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Texto)) | ForEach-Object { $_.ToString('X2') }) -join '') } finally { $sha.Dispose() }
}

function Get-FonteModulo {
    <# Só leitura: ordem dos arquivos, exportação e versão da fonte modular (pelo parser). #>
    param([Parameter(Mandatory = $true)][string]$Dir)
    $psm1 = Join-Path $Dir 'ManutencaoWindows.psm1'; $psd1 = Join-Path $Dir 'ManutencaoWindows.psd1'
    foreach ($a in $psm1, $psd1) { if (-not [IO.File]::Exists($a)) { throw "fonte incompleta: $a" } }
    $tk = $null; $er = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($psm1, [ref]$tk, [ref]$er)
    if ($er.Count) { throw ("módulo raiz da fonte com erro de sintaxe: L{0} {1}" -f $er[0].Extent.StartLineNumber, $er[0].Message) }
    if ($ast.Find({ param($x) $x -is [System.Management.Automation.Language.AssignmentStatementAst] -and $x.Left.Extent.Text -eq '$Script:ModuloEmpacotado' }, $true)) { throw "a origem já é um módulo EMPACOTADO: $psm1" }
    $atr = @($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -eq '$Script:ArquivosModulo' }) | Select-Object -First 1
    if (-not $atr) { throw 'módulo raiz da fonte sem $Script:ArquivosModulo' }
    $nomes = @($atr.Right.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value })
    $expCmd = @($ast.EndBlock.Statements | Where-Object { $_.Extent.Text -match '^Export-ModuleMember\b' })
    if ($expCmd.Count -ne 1) { throw 'módulo raiz da fonte sem (ou com mais de um) Export-ModuleMember de nível superior' }
    $man = Import-PowerShellDataFile -LiteralPath $psd1
    return [pscustomobject]@{ Dir = $Dir; Psm1 = $psm1; Psd1 = $psd1; Nomes = $nomes; Exportacao = $expCmd[0].Extent.Text; Versao = "$($man.ModuleVersion)" }
}

function ConvertTo-BundleModulo {
    <# PURA: textos da fonte -> texto do .psm1 empacotado. $Arquivos: lista ordenada de [Nome, Texto]. #>
    param([Parameter(Mandatory = $true)][object[]]$Arquivos, [Parameter(Mandatory = $true)][string]$Exportacao, [string]$Versao)
    $sb = New-Object System.Text.StringBuilder
    $nl = "`r`n"
    [void]$sb.Append('#Requires -Version 5.1' + $nl + '<#' + $nl)
    [void]$sb.Append(("  Manutenção Windows Unificada — módulo raiz EMPACOTADO ({0})." -f $Versao) + $nl + $nl)
    [void]$sb.Append('  GERADO por Tools\New-BundleModulo.ps1 a partir da fonte modular (Privado\*.ps1,' + $nl)
    [void]$sb.Append('  na ordem de $Script:ArquivosModulo). NÃO EDITE: altere a fonte e gere de novo.' + $nl)
    [void]$sb.Append('  Cada região "#region <arquivo> sha256=<hash>" é um arquivo de origem com o texto normalizado (sem BOM, CRLF, sem linhas em branco no fim); o hash é desse texto.' + $nl)
    [void]$sb.Append('  Mesmo comportamento da fonte: estado $Script: único; os arquivos só DEFINEM.' + $nl + '#>' + $nl)
    [void]$sb.Append('$Script:ModuloEmpacotado = $true' + $nl)
    [void]$sb.Append('$Script:ArquivosEmpacotados = @(' + $nl + ((@($Arquivos | ForEach-Object { "    '{0}'" -f $_.Nome }) -join (',' + $nl))) + $nl + ')' + $nl)
    foreach ($a in $Arquivos) {
        $txt = Get-TextoNormalizado $a.Texto
        [void]$sb.Append($nl + ('#region {0} sha256={1}' -f $a.Nome, (Get-Sha256Texto $txt)) + $nl + $txt + $nl + ('#endregion {0}' -f $a.Nome) + $nl)
    }
    $exp = (Get-TextoNormalizado $Exportacao) -replace "`r`n", "`r`n    "
    [void]$sb.Append($nl + 'if ($ExecutionContext.SessionState.Module) {' + $nl + '    ' + $exp + $nl + '}' + $nl)
    return $sb.ToString()
}

function Get-RegioesBundle {
    <# PURA: regiões do .psm1 empacotado -> [Nome, Sha256Declarado, Texto]. Marcador malformado ou repetido => exceção. #>
    param([Parameter(Mandatory = $true)][string]$Texto)
    $linhas = $Texto -split "`r`n"
    $res = New-Object System.Collections.ArrayList; $atual = $null; $buf = $null
    foreach ($l in $linhas) {
        if ($l -match '^#region (\S+\.ps1) sha256=([0-9A-F]{64})$') {
            if ($atual) { throw "região aberta dentro de outra: $($Matches[1])" }
            $atual = [pscustomobject]@{ Nome = $Matches[1]; Sha256Declarado = $Matches[2]; Texto = $null }; $buf = New-Object System.Collections.ArrayList; continue
        }
        if ($atual -and $l -eq ('#endregion {0}' -f $atual.Nome)) { $atual.Texto = ($buf -join "`r`n"); [void]$res.Add($atual); $atual = $null; continue }
        if ($atual) { [void]$buf.Add($l) }
    }
    if ($atual) { throw "região sem fim: $($atual.Nome)" }
    $dup = @($res | Group-Object Nome | Where-Object Count -gt 1 | ForEach-Object Name)
    if ($dup.Count) { throw ("região repetida: {0}" -f ($dup -join ', ')) }
    return @($res)
}

function Test-BundleModulo {
    <# Só leitura: o .psm1 empacotado corresponde à fonte? Devolve a lista de divergências (vazia = confere). #>
    param([Parameter(Mandatory = $true)][string]$Bundle, [Parameter(Mandatory = $true)]$Fonte)
    $dif = New-Object System.Collections.ArrayList
    $tk = $null; $er = $null
    $astB = [System.Management.Automation.Language.Parser]::ParseFile($Bundle, [ref]$tk, [ref]$er)
    if ($er.Count) { [void]$dif.Add(("erro de sintaxe no bundle: L{0} {1}" -f $er[0].Extent.StartLineNumber, $er[0].Message)); return @($dif) }
    $reg = @()
    try { $reg = @(Get-RegioesBundle -Texto (Get-TextoNormalizado ([IO.File]::ReadAllText($Bundle)))) } catch { [void]$dif.Add("regiões: $($_.Exception.Message)"); return @($dif) }
    if ((@($reg | ForEach-Object Nome) -join '|') -ne (@($Fonte.Nomes) -join '|')) { [void]$dif.Add(("ordem/arquivos das regiões ({0}) ≠ fonte ({1})" -f (@($reg | ForEach-Object Nome) -join ','), (@($Fonte.Nomes) -join ','))) }
    $nFonte = 0
    foreach ($n in $Fonte.Nomes) {
        $arq = Join-Path (Join-Path $Fonte.Dir 'Privado') $n
        $txtF = Get-TextoNormalizado ([IO.File]::ReadAllText($arq))
        $tk = $null; $er = $null; $nFonte += @([System.Management.Automation.Language.Parser]::ParseInput($txtF, [ref]$tk, [ref]$er).FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)).Count
        $r = @($reg | Where-Object Nome -eq $n) | Select-Object -First 1
        if (-not $r) { [void]$dif.Add("região ausente: $n"); continue }
        if ($r.Texto -cne $txtF) { [void]$dif.Add("região $n difere do arquivo de origem") }
        $h = Get-Sha256Texto $txtF
        if ($r.Sha256Declarado -ne $h) { [void]$dif.Add("região $n declara SHA-256 $($r.Sha256Declarado), origem $h") }
    }
    $nBundle = @($astB.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)).Count
    if ($nBundle -ne $nFonte) { [void]$dif.Add("funções: bundle $nBundle, fonte $nFonte") }
    $expB = @($astB.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] -and $x.GetCommandName() -eq 'Export-ModuleMember' }, $true))
    $lista = { param($c) (@($c.FindAll({ param($x) $x -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $x.StringConstantType -ne 'BareWord' }, $true) | ForEach-Object Value) -join ',') }
    $tk = $null; $er = $null; $expF = [System.Management.Automation.Language.Parser]::ParseInput($Fonte.Exportacao, [ref]$tk, [ref]$er)
    if ($expB.Count -ne 1 -or (& $lista $expB[0]) -ne (& $lista $expF)) { [void]$dif.Add('exportação do bundle ≠ da fonte') }
    $ult = @($astB.EndBlock.Statements)[-1]
    if ($ult -isnot [System.Management.Automation.Language.IfStatementAst] -or ($ult.Clauses[0].Item1.Extent.Text -replace '\s', '') -ne '$ExecutionContext.SessionState.Module') { [void]$dif.Add('a exportação não é a última instrução protegida por $ExecutionContext.SessionState.Module') }
    return @($dif)
}

function New-ManifestoBundle {
    <# PURA: manifesto da fonte -> manifesto do pacote (FileList = psd1 + psm1). #>
    param([Parameter(Mandatory = $true)][string]$Texto)
    $t = Get-TextoNormalizado $Texto
    $re = [regex]'(?ms)^(?<ind>[ \t]*)FileList(?<esp>\s*)=\s*@\(.*?^[ \t]*\)'
    if ($re.Matches($t).Count -ne 1) { throw 'manifesto da fonte sem (ou com mais de um) FileList' }
    $t = $re.Replace($t, { param($m) "{0}FileList{1}= @(`r`n{0}    'ManutencaoWindows.psd1',`r`n{0}    'ManutencaoWindows.psm1'`r`n{0})" -f $m.Groups['ind'].Value, $m.Groups['esp'].Value })
    $t = $t -replace '(# Manutenção Windows Unificada — manifesto do módulo \([^)]*\)\.)', "`$1`r`n    # Pacote entregue: módulo EMPACOTADO (um único .psm1, gerado por Tools\New-BundleModulo.ps1)."
    return $t + "`r`n"
}

if ($SomenteFuncoes) { return }

$ErrorActionPreference = 'Stop'
if (-not $Destino) { Write-Host 'Informe -Destino (pasta nova ou vazia, diferente da fonte).' -ForegroundColor Red; exit 1 }
$Origem = [IO.Path]::GetFullPath($Origem).TrimEnd('\'); $Destino = [IO.Path]::GetFullPath($Destino).TrimEnd('\')
if ($Destino -ieq $Origem) { Write-Host 'O destino não pode ser a pasta da fonte.' -ForegroundColor Red; exit 1 }
if ([IO.Directory]::Exists($Destino) -and @([IO.Directory]::EnumerateFileSystemEntries($Destino)).Count) { Write-Host "O destino já tem arquivos: $Destino" -ForegroundColor Red; exit 1 }
$fonte = Get-FonteModulo -Dir $Origem
$arqs = @(foreach ($n in $fonte.Nomes) { [pscustomobject]@{ Nome = $n; Texto = [IO.File]::ReadAllText((Join-Path (Join-Path $Origem 'Privado') $n)) } })
$psm1 = ConvertTo-BundleModulo -Arquivos $arqs -Exportacao $fonte.Exportacao -Versao $fonte.Versao
$psd1 = New-ManifestoBundle -Texto ([IO.File]::ReadAllText($fonte.Psd1))
[void][IO.Directory]::CreateDirectory($Destino)
$enc = New-Object Text.UTF8Encoding($true)
[IO.File]::WriteAllText((Join-Path $Destino 'ManutencaoWindows.psm1'), $psm1, $enc)
[IO.File]::WriteAllText((Join-Path $Destino 'ManutencaoWindows.psd1'), $psd1, $enc)
$man = Import-PowerShellDataFile -LiteralPath (Join-Path $Destino 'ManutencaoWindows.psd1')
$dif = @(Test-BundleModulo -Bundle (Join-Path $Destino 'ManutencaoWindows.psm1') -Fonte $fonte)
if ((@($man.FileList) -join '|') -ne 'ManutencaoWindows.psd1|ManutencaoWindows.psm1') { $dif += 'FileList do manifesto empacotado' }
if ($dif.Count) { foreach ($x in $dif) { Write-Host "DIVERGÊNCIA: $x" -ForegroundColor Red }; exit 1 }
$h = (Get-FileHash -LiteralPath (Join-Path $Destino 'ManutencaoWindows.psm1') -Algorithm SHA256).Hash
Write-Host ('Módulo empacotado: {0} arquivo(s) de origem em 1 .psm1 ({1:N0} KB, SHA-256 {2}); conferido contra a fonte.' -f $fonte.Nomes.Count, ((Get-Item -LiteralPath (Join-Path $Destino 'ManutencaoWindows.psm1')).Length / 1KB), $h) -ForegroundColor Green
exit 0
