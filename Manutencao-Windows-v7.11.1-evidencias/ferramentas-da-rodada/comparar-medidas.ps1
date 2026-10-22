param([Parameter(Mandatory = $true)][string]$Antes, [Parameter(Mandatory = $true)][string]$Depois)
# Compara as medianas (ms) das duas uniões, por cenário × alvos × medida; só leitura.
$a = [IO.File]::ReadAllText($Antes) | ConvertFrom-Json; $d = [IO.File]::ReadAllText($Depois) | ConvertFrom-Json
"antes: $($a.CodigoMedido.Versao) $($a.CodigoMedido.CodigoSha256.Substring(0,12)) | depois: $($d.CodigoMedido.Versao) $($d.CodigoMedido.CodigoSha256.Substring(0,12)) | motor $($d.Ambiente.Edicao)"
"| Cenário | Alvos | Medida | 7.11.0 (ms) | 7.11.1 (ms) | Diferença |"
"|---|---:|---|---:|---:|---:|"
foreach ($r in @($d.Resultados)) {
    $b = @($a.Resultados | Where-Object { $_.Cenario -eq $r.Cenario -and $_.Alvos -eq $r.Alvos })[0]
    foreach ($k in 'Fluxo', 'Avaliacao', 'Relatorio') {
        if (-not $r.PSObject.Properties[$k] -or -not $b.PSObject.Properties[$k]) { continue }
        $x = [double]$b.$k.MedianaMs; $y = [double]$r.$k.MedianaMs
        '| {0} | {1} | {2} | {3:N1} | {4:N1} | {5:+0.0;-0.0;0.0}% |' -f $r.Cenario, $r.Alvos, $k, $x, $y, $(if ($x) { ($y - $x) / $x * 100 } else { 0 })
    }
}
