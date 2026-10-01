#Requires -Version 5.1
<#
.SYNOPSIS
    rc6 — (re)gera Tests\contrato-suites.json a partir de uma execução COMPLETA
    e APROVADA das suítes do gate. É uma revisão explícita, como o inventário
    de pontos de mutação: nunca roda sozinha no New-Pacote.

.DESCRIPTION
    Recusa gerar o contrato quando qualquer relatório do gate (5.1 e, se
    presente, 7) estiver ausente, com falha, parcial (Execucao.Completa=false),
    de outro script/launcher ou com casos diferentes entre as edições.
    Mostra o que entra e o que sai em relação ao contrato anterior. Casos que
    SAEM só são aceitos com -PermitirRemocao e -Justificativa (registrada no
    histórico do contrato): cobertura não diminui em silêncio.
    Tools\Test-Pacote.ps1 (grupo CONTRATO) confere depois o SHA-256 de cada
    arquivo de suíte e os IDs literais do código contra o contrato.

.EXAMPLE
    .\Update-ContratoSuites.ps1                 # mostra a diferença e grava
    .\Update-ContratoSuites.ps1 -SomenteMostrar # só mostra
#>
param(
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot),
    [switch]$PermitirRemocao,
    [string]$Justificativa,
    [switch]$SomenteMostrar
)
$ErrorActionPreference = 'Stop'
$Raiz = (Resolve-Path -LiteralPath $Raiz).Path
. (Join-Path $PSScriptRoot 'Test-RelatorioSuite.ps1')
. (Join-Path $PSScriptRoot 'CodigoFonte.ps1')   # 7.6 — código = entrada + módulo

$principal = Join-Path $Raiz 'Manutencao-Windows.ps1'
$bat = Join-Path $Raiz 'Manutencao-Windows.bat'
$res = Join-Path $Raiz 'Tests\Resultados'
$arqContrato = Join-Path $Raiz 'Tests\contrato-suites.json'
$tk = $null; $pe = $null
$ast = Get-AstCodigo -Caminho $principal
$versao = ($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -eq '$Script:Versao' } | Select-Object -First 1).Right.Extent.Text.Trim("'", '"')
$hs = Get-HashCodigo -Caminho $principal   # 7.6 — hash do CÓDIGO (entrada + módulo)
$hl = (Get-FileHash -LiteralPath $bat -Algorithm SHA256).Hash
$anterior = $null
try { $anterior = Read-ContratoSuites -Caminho $arqContrato } catch { Write-Host "Sem contrato anterior legível ($($_.Exception.Message))." -ForegroundColor Yellow }

$padrao = @('Suite', 'Script', 'ScriptSha256', 'DataUtc', 'SO', 'Importacao', 'PowerShell', 'Edicao', 'Passou', 'Falhou', 'Total', 'Execucao', 'Casos')
$erros = New-Object System.Collections.ArrayList
$suites = New-Object System.Collections.ArrayList
$removidosTotal = 0
foreach ($arq in (Get-SuitesGate).Keys) {
    $nome = (Get-SuitesGate)[$arq]
    $ehLauncher = ($arq -eq 'Test-Launcher')
    $porEd = [ordered]@{}
    foreach ($ed in 'ps51', 'ps7') {
        $f = Join-Path $res ('{0}-{1}.json' -f $arq, $ed)
        if (-not (Test-Path -LiteralPath $f)) { if ($ed -eq 'ps51') { [void]$erros.Add("$nome ($ed): relatório ausente") }; continue }
        $o = [IO.File]::ReadAllText($f) | ConvertFrom-Json
        $p = @(Test-RelatorioSuite -Relatorio $o -SuiteEsperada $nome -EdicaoEsperada $ed -ScriptEsperado $(if ($ehLauncher) { 'Manutencao-Windows.bat' } else { 'Manutencao-Windows.ps1' }) `
                                   -HashEsperado $(if ($ehLauncher) { $hl } else { $hs }) -ExigirSemFalhas -SemContrato)   # o contrato é o que se gera aqui
        $ex = $o.PSObject.Properties['Execucao']
        if (-not $ex -or -not ($ex.Value.Completa -is [bool]) -or -not $ex.Value.Completa) { $p += 'execução não marcada como completa' }
        foreach ($x in $p) { [void]$erros.Add("$nome ($ed): $x") }
        $porEd[$ed] = $o
    }
    if (-not $porEd.Contains('ps51')) { continue }
    $base = $porEd['ps51']
    $chaves = @($base.Casos | ForEach-Object { Get-ChaveCasoRelatorio $_ })
    $dup = @($chaves | Group-Object -CaseSensitive | Where-Object Count -gt 1 | ForEach-Object Name)
    if ($dup.Count) { [void]$erros.Add("$nome : chaves de caso duplicadas: $($dup -join ', ')") }
    if ($porEd.Contains('ps7')) {
        $c7 = @($porEd['ps7'].Casos | ForEach-Object { Get-ChaveCasoRelatorio $_ })
        $dif = @(@($chaves | Where-Object { $c7 -cnotcontains $_ }) + @($c7 | Where-Object { $chaves -cnotcontains $_ }))
        if ($dif.Count) { [void]$erros.Add("$nome : casos diferentes entre 5.1 e 7: $(($dif | Select-Object -First 5) -join ', ')") }
    }
    $extras = [ordered]@{}
    foreach ($pr in $base.PSObject.Properties) { if ($padrao -notcontains $pr.Name) { $extras[$pr.Name] = $pr.Value } }
    $arqSuite = Join-Path $Raiz ("Tests\{0}.ps1" -f $arq)
    $ent = [ordered]@{
        Suite = $nome; Arquivo = "$arq.ps1"
        ArquivoSha256 = $(if (Test-Path -LiteralPath $arqSuite) { (Get-FileHash -LiteralPath $arqSuite -Algorithm SHA256).Hash } else { $null })
        Grupos = @($base.Execucao.GruposDisponiveis | ForEach-Object { "$_" })
        Extras = $extras
        Casos = $chaves
    }
    if (-not $ent.ArquivoSha256) { [void]$erros.Add("$nome : arquivo da suíte ausente: $arqSuite") }
    # diferença em relação ao contrato anterior
    $antes = if ($anterior) { @($anterior.Suites | Where-Object { "$($_.Suite)" -ceq $nome }) | Select-Object -First 1 } else { $null }
    $casosAntes = if ($antes) { @($antes.Casos | ForEach-Object { "$_" }) } else { @() }
    $novos = @($chaves | Where-Object { $casosAntes -cnotcontains $_ })
    $saem = @($casosAntes | Where-Object { $chaves -cnotcontains $_ })
    $removidosTotal += $saem.Count
    Write-Host ('{0,-14} {1,4} caso(s) | +{2} novo(s) | -{3} removido(s){4}' -f $nome, $chaves.Count, $novos.Count, $saem.Count, $(if ($saem.Count) { ': ' + (($saem | Select-Object -First 8) -join ', ') } else { '' })) -ForegroundColor $(if ($saem.Count) { 'Yellow' } else { 'Gray' })
    [void]$suites.Add($ent)
}
if ($removidosTotal -gt 0 -and -not $PermitirRemocao) { [void]$erros.Add("$removidosTotal caso(s) sairiam do contrato: exige -PermitirRemocao e -Justificativa (cobertura não diminui em silêncio)") }
if ($PermitirRemocao -and $removidosTotal -gt 0 -and [string]::IsNullOrWhiteSpace($Justificativa)) { [void]$erros.Add('-PermitirRemocao exige -Justificativa') }
if ($erros.Count) {
    foreach ($e in $erros) { Write-Host "RECUSADO: $e" -ForegroundColor Red }
    Write-Host 'Contrato NÃO gravado.' -ForegroundColor Red
    exit 1
}
if ($SomenteMostrar) { Write-Host 'Somente exibição: contrato não gravado.' -ForegroundColor Cyan; exit 0 }

$historico = @()
if ($anterior -and $anterior.PSObject.Properties['Historico']) { $historico = @($anterior.Historico) }
$historico += [ordered]@{ Versao = $versao; DataUtc = [DateTime]::UtcNow.ToString('o'); ScriptSha256 = $hs; CasosRemovidos = $removidosTotal
                          Justificativa = $(if ($Justificativa) { $Justificativa } else { $null }) }
# NUNCA $contrato/$Contrato aqui: o validador dot-sourced declara param([string]$Contrato)
# e a variável TIPADA converteria o dicionário em texto (nomes não diferenciam maiúsculas).
$docContrato = [ordered]@{
    Versao = $versao
    Descricao = 'Casos obrigatórios por suíte do gate (chave = Id; sem Id, "nome:<Nome>"). Gerado por Tools\Update-ContratoSuites.ps1 a partir de execução completa e aprovada; conferido por Test-Pacote (CONTRATO) e Test-RelatorioSuite (gate).'
    Suites = @($suites)
    Historico = @($historico)
}
[IO.File]::WriteAllText($arqContrato, (ConvertTo-Json -InputObject $docContrato -Depth 8), (New-Object Text.UTF8Encoding($false)))
try { $null = Read-ContratoSuites -Caminho $arqContrato } catch { Write-Host ("Contrato gravado ILEGÍVEL: {0}" -f $_.Exception.Message) -ForegroundColor Red; exit 1 }
Write-Host ("Contrato gravado: {0} ({1} suíte(s), {2} caso(s))" -f $arqContrato, $suites.Count, (@($suites | ForEach-Object { @($_.Casos).Count }) | Measure-Object -Sum).Sum) -ForegroundColor Green
exit 0
