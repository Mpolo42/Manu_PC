#Requires -Version 5.1
<#
.SYNOPSIS
    7.7 — relatório CONSOLIDADO das suítes do gate em NUnit 2.5 e JUnit, a partir
    dos relatórios JSON do harness (Tests\Resultados\<suíte>-<edição>.json).

.DESCRIPTION
    Uma árvore: pacote -> edição do PowerShell (5.1, 7) -> suíte -> caso. Cada caso
    leva "[Id] Nome", o tipo (Unitario, Reproducao, ...) e, se falhou, o detalhe do
    harness. Grava, na pasta dos resultados:
      relatorio-nunit.xml  NUnit 2.5 (o formato do Pester 3.4; Azure DevOps etc.)
      relatorio-junit.xml  JUnit (GitLab, Jenkins, GitHub Actions etc.)
    Sem dados pessoais: nenhum nome de computador, usuário ou caminho local (os JSON
    do harness também não os têm). O tempo por caso não é medido pelo harness: 0.
    Tools\Test-Pacote.ps1 -VerificarResultados confere os dois contra os JSON.

.EXAMPLE
    .\Export-RelatorioTestes.ps1 -Diretorio ..\Tests\Resultados
#>
param(
    [string]$Diretorio = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Tests\Resultados'),
    [switch]$SomenteFuncoes
)

$Script:NomesRelatorioConsolidado = @{ NUnit = 'relatorio-nunit.xml'; JUnit = 'relatorio-junit.xml' }

function Get-RelatoriosGate {
    <# Só leitura: os JSON do gate da pasta (categoria 'gate' de Tools\Test-RelatorioSuite.ps1), na ordem edição -> suíte. #>
    param([Parameter(Mandatory = $true)][string]$Diretorio)
    $l = New-Object System.Collections.ArrayList
    foreach ($ed in 'ps51', 'ps7') {
        foreach ($arq in (Get-SuitesGate).Keys) {
            $p = Join-Path $Diretorio ('{0}-{1}.json' -f $arq, $ed)
            if (-not [IO.File]::Exists($p)) { continue }
            $o = [IO.File]::ReadAllText($p) | ConvertFrom-Json
            [void]$l.Add([pscustomobject]@{ Arquivo = $arq; Edicao = $ed; Suite = "$($o.Suite)"; Relatorio = $o })
        }
    }
    return @($l)
}

function Get-NomeCasoRelatorio { param($Caso) if ("$($Caso.Id)") { return ('[{0}] {1}' -f $Caso.Id, $Caso.Nome) } return "$($Caso.Nome)" }
function Get-RotuloEdicao { param($R) return ('PowerShell {0} ({1})' -f $R.Relatorio.PowerShell, $R.Relatorio.Edicao) }

function ConvertTo-RelatorioNUnit {
    <# PURA: relatórios do gate -> XML NUnit 2.5 (texto). #>
    param([Parameter(Mandatory = $true)][object[]]$Relatorios, [Parameter(Mandatory = $true)][string]$Nome, [datetime]$Data = (Get-Date))
    $sw = New-Object IO.StringWriter
    $cfg = New-Object Xml.XmlWriterSettings; $cfg.Indent = $true; $cfg.OmitXmlDeclaration = $true
    $w = [Xml.XmlWriter]::Create($sw, $cfg)
    $total = 0; $falhas = 0; foreach ($r in $Relatorios) { $total += [int]$r.Relatorio.Total; $falhas += [int]$r.Relatorio.Falhou }
    $res = { param($ok) if ($ok) { 'Success' } else { 'Failure' } }
    $w.WriteStartElement('test-results')
    foreach ($a in @(@('name', $Nome), @('total', "$total"), @('errors', '0'), @('failures', "$falhas"), @('not-run', '0'), @('inconclusive', '0'), @('ignored', '0'), @('skipped', '0'), @('invalid', '0'), @('date', $Data.ToString('yyyy-MM-dd')), @('time', $Data.ToString('HH:mm:ss')))) { $w.WriteAttributeString($a[0], $a[1]) }
    $w.WriteStartElement('environment'); $w.WriteAttributeString('nunit-version', '2.5.8.0'); $w.WriteAttributeString('os-version', "$([Environment]::OSVersion.Version)"); $w.WriteAttributeString('platform', 'Windows'); $w.WriteAttributeString('cwd', ''); $w.WriteAttributeString('machine-name', ''); $w.WriteAttributeString('user', ''); $w.WriteAttributeString('user-domain', ''); $w.WriteEndElement()
    $w.WriteStartElement('culture-info'); $w.WriteAttributeString('current-culture', [Globalization.CultureInfo]::CurrentCulture.Name); $w.WriteAttributeString('current-uiculture', [Globalization.CultureInfo]::CurrentUICulture.Name); $w.WriteEndElement()
    $suiteXml = { param($tipo, $nome, $ok, $desc) $w.WriteStartElement('test-suite'); $w.WriteAttributeString('type', $tipo); $w.WriteAttributeString('name', $nome); if ($desc) { $w.WriteAttributeString('description', $desc) }; $w.WriteAttributeString('executed', 'True'); $w.WriteAttributeString('result', (& $res $ok)); $w.WriteAttributeString('success', "$([bool]$ok)"); $w.WriteAttributeString('time', '0'); $w.WriteAttributeString('asserts', '0'); $w.WriteStartElement('results') }
    & $suiteXml 'TestSuite' $Nome ($falhas -eq 0) $null
    foreach ($g in @($Relatorios | Group-Object Edicao)) {
        $fg = 0; foreach ($r in $g.Group) { $fg += [int]$r.Relatorio.Falhou }
        & $suiteXml 'TestSuite' (Get-RotuloEdicao $g.Group[0]) ($fg -eq 0) $null
        foreach ($r in $g.Group) {
            & $suiteXml 'TestFixture' $r.Suite ([int]$r.Relatorio.Falhou -eq 0) ('{0} | {1} | código SHA-256 {2}' -f $r.Arquivo, $r.Relatorio.Importacao, $r.Relatorio.ScriptSha256)
            foreach ($c in @($r.Relatorio.Casos)) {
                $ok = ("$($c.Resultado)" -eq 'PASS')
                $w.WriteStartElement('test-case'); $w.WriteAttributeString('name', ('{0}.{1}' -f $r.Suite, (Get-NomeCasoRelatorio $c))); $w.WriteAttributeString('description', "$($c.Tipo)")
                $w.WriteAttributeString('executed', 'True'); $w.WriteAttributeString('result', (& $res $ok)); $w.WriteAttributeString('success', "$ok"); $w.WriteAttributeString('time', '0'); $w.WriteAttributeString('asserts', '1')
                if (-not $ok) { $w.WriteStartElement('failure'); $w.WriteStartElement('message'); $w.WriteCData("$($c.Detalhe)"); $w.WriteEndElement(); $w.WriteEndElement() }
                $w.WriteEndElement()
            }
            $w.WriteEndElement(); $w.WriteEndElement()
        }
        $w.WriteEndElement(); $w.WriteEndElement()
    }
    $w.WriteEndElement(); $w.WriteEndElement()
    $w.WriteEndElement(); $w.Flush(); $w.Dispose()
    return '<?xml version="1.0" encoding="utf-8" standalone="no"?>' + "`r`n" + $sw.ToString()
}

function ConvertTo-RelatorioJUnit {
    <# PURA: relatórios do gate -> XML JUnit (texto): um testsuite por edição e suíte. #>
    param([Parameter(Mandatory = $true)][object[]]$Relatorios, [Parameter(Mandatory = $true)][string]$Nome, [datetime]$Data = (Get-Date))
    $sw = New-Object IO.StringWriter
    $cfg = New-Object Xml.XmlWriterSettings; $cfg.Indent = $true; $cfg.OmitXmlDeclaration = $true
    $w = [Xml.XmlWriter]::Create($sw, $cfg)
    $total = 0; $falhas = 0; foreach ($r in $Relatorios) { $total += [int]$r.Relatorio.Total; $falhas += [int]$r.Relatorio.Falhou }
    $w.WriteStartElement('testsuites'); $w.WriteAttributeString('name', $Nome); $w.WriteAttributeString('tests', "$total"); $w.WriteAttributeString('failures', "$falhas"); $w.WriteAttributeString('errors', '0'); $w.WriteAttributeString('time', '0')
    foreach ($r in $Relatorios) {
        $classe = '{0}.{1}' -f $r.Edicao, $r.Suite
        $w.WriteStartElement('testsuite'); $w.WriteAttributeString('name', $classe); $w.WriteAttributeString('tests', "$([int]$r.Relatorio.Total)"); $w.WriteAttributeString('failures', "$([int]$r.Relatorio.Falhou)"); $w.WriteAttributeString('errors', '0'); $w.WriteAttributeString('skipped', '0'); $w.WriteAttributeString('time', '0'); $w.WriteAttributeString('timestamp', $(if ($r.Relatorio.DataUtc -is [datetime]) { $r.Relatorio.DataUtc.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') } else { "$($r.Relatorio.DataUtc)" }))   # ConvertFrom-Json do PS7 devolve DateTime
        $w.WriteStartElement('properties')
        foreach ($p in @(@('powershell', (Get-RotuloEdicao $r)), @('importacao', "$($r.Relatorio.Importacao)"), @('codigo-sha256', "$($r.Relatorio.ScriptSha256)"), @('arquivo', $r.Arquivo))) { $w.WriteStartElement('property'); $w.WriteAttributeString('name', $p[0]); $w.WriteAttributeString('value', $p[1]); $w.WriteEndElement() }
        $w.WriteEndElement()
        foreach ($c in @($r.Relatorio.Casos)) {
            $w.WriteStartElement('testcase'); $w.WriteAttributeString('classname', $classe); $w.WriteAttributeString('name', (Get-NomeCasoRelatorio $c)); $w.WriteAttributeString('time', '0')
            if ("$($c.Resultado)" -ne 'PASS') { $w.WriteStartElement('failure'); $w.WriteAttributeString('type', "$($c.Tipo)"); $w.WriteAttributeString('message', "$($c.Detalhe)"); $w.WriteString("$($c.Detalhe)"); $w.WriteEndElement() }
            $w.WriteEndElement()
        }
        $w.WriteEndElement()
    }
    $w.WriteEndElement(); $w.Flush(); $w.Dispose()
    return '<?xml version="1.0" encoding="utf-8"?>' + "`r`n" + $sw.ToString()
}

if ($SomenteFuncoes) { return }

$ErrorActionPreference = 'Stop'
# o Test-RelatorioSuite.ps1 tem o próprio param (com $Diretorio): o dot-source sobrescreveria o desta ferramenta
$dirResultados = [IO.Path]::GetFullPath($Diretorio)
. (Join-Path $PSScriptRoot 'Test-RelatorioSuite.ps1')
. (Join-Path $PSScriptRoot 'CodigoFonte.ps1')
$raiz = Split-Path -Parent $PSScriptRoot
$ast = Get-AstCodigo -Caminho (Join-Path $raiz 'Manutencao-Windows.ps1')
$versao = ($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -eq '$Script:Versao' } | Select-Object -First 1).Right.Extent.Text.Trim("'", '"')
$rel = @(Get-RelatoriosGate -Diretorio $dirResultados)
if ($rel.Count -eq 0) { Write-Host "Nenhum relatório do gate em $dirResultados." -ForegroundColor Red; exit 1 }
$nome = 'Manutencao-Windows {0}' -f $versao
$enc = New-Object Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $dirResultados $Script:NomesRelatorioConsolidado.NUnit), (ConvertTo-RelatorioNUnit -Relatorios $rel -Nome $nome), $enc)
[IO.File]::WriteAllText((Join-Path $dirResultados $Script:NomesRelatorioConsolidado.JUnit), (ConvertTo-RelatorioJUnit -Relatorios $rel -Nome $nome), $enc)
$total = 0; $falhas = 0; foreach ($r in $rel) { $total += [int]$r.Relatorio.Total; $falhas += [int]$r.Relatorio.Falhou }
Write-Host ('Relatório consolidado: {0} suíte(s) x edição, {1} caso(s), {2} falha(s) -> {3}, {4}' -f $rel.Count, $total, $falhas, $Script:NomesRelatorioConsolidado.NUnit, $Script:NomesRelatorioConsolidado.JUnit) -ForegroundColor Green
exit 0
