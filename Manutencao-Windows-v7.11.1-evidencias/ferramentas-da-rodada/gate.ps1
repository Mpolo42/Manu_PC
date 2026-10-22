param([Parameter(Mandatory = $true)][string]$Raiz, [Parameter(Mandatory = $true)][string]$Log, [string]$Somente = '', [string]$Motores = 'ps7,ps51')
# Gate na FONTE: as suítes da lista única (Get-SuitesGate), uma de cada vez, nos motores pedidos; resumo em -Log.
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
. (Join-Path $Raiz 'Tools\Test-RelatorioSuite.ps1')
$suites = @((Get-SuitesGate).Keys)
$so = @("$Somente" -split '[,;\s]+' | Where-Object { $_ })
if ($so.Count) { $suites = @($suites | Where-Object { $so -contains $_ }) }
$ps51 = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$ps7 = @((Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe'), ((Get-Command pwsh -ErrorAction SilentlyContinue).Source) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1)
$todos = @{ ps7 = $ps7; ps51 = $ps51 }
$res = Join-Path $Raiz 'Tests\Resultados'
Add-Content -LiteralPath $Log -Value ('INICIO {0} | {1} suíte(s) | motores {2}' -f (Get-Date -Format 's'), $suites.Count, $Motores)
foreach ($tag in @("$Motores" -split '[,;\s]+' | Where-Object { $_ })) {
    foreach ($s in $suites) {
        $t0 = Get-Date
        $out = @(& $todos[$tag] -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Raiz "Tests\$s.ps1") -ArquivoResultado (Join-Path $res ("{0}-{1}.json" -f $s, $tag)) 2>&1)
        $code = $LASTEXITCODE
        $r = @($out | Where-Object { "$_" -match '^RESULTADO' } | Select-Object -Last 1)
        Add-Content -LiteralPath $Log -Value ('[{0}] {1} exit={2} {3:N0}s | {4}' -f $tag, $s, $code, ((Get-Date) - $t0).TotalSeconds, ($r -join ' '))
        foreach ($f in @($out | Where-Object { "$_" -match '^FAIL' })) { Add-Content -LiteralPath $Log -Value ('    {0}' -f $f) }
    }
}
Add-Content -LiteralPath $Log -Value ('FIM {0}' -f (Get-Date -Format 's'))
