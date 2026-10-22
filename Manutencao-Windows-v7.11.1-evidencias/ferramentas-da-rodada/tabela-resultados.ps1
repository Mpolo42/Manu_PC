param([Parameter(Mandatory = $true)][string]$Raiz)
# Tabela markdown (suíte × motor) a partir de Tests\Resultados\<suíte>-<motor>.json; só leitura.
. (Join-Path $Raiz 'Tools\Test-RelatorioSuite.ps1')
$res = Join-Path $Raiz 'Tests\Resultados'
$linhas = @('| Suíte | PowerShell 7 | Windows PowerShell 5.1 |', '|---|---|---|')
$tot = @{ ps7 = 0; ps51 = 0 }; $fal = @{ ps7 = 0; ps51 = 0 }; $cod = @{}
foreach ($s in @((Get-SuitesGate).Keys)) {
    $c = foreach ($m in 'ps7', 'ps51') {
        $a = Join-Path $res ('{0}-{1}.json' -f $s, $m)
        if (-not (Test-Path -LiteralPath $a)) { 'ausente'; continue }
        $j = [IO.File]::ReadAllText($a) | ConvertFrom-Json
        $tot[$m] += [int]$j.Total; $fal[$m] += [int]$j.Falhou; $cod["$($j.ScriptSha256)"] = $true
        '{0}/{1}{2}' -f $j.Passou, $j.Total, $(if ([int]$j.Falhou) { ' (**{0} falha**)' -f $j.Falhou } else { '' })
    }
    $linhas += ('| {0} | {1} | {2} |' -f $s, $c[0], $c[1])
}
$linhas += ('| **Total** | **{0} casos, {1} falha(s)** | **{2} casos, {3} falha(s)** |' -f $tot.ps7, $fal.ps7, $tot.ps51, $fal.ps51)
$linhas
''
'códigos testados: ' + (@($cod.Keys) -join ', ')
