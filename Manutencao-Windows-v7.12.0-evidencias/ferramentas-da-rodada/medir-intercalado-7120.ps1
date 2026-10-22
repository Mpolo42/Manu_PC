param([Parameter(Mandatory = $true)][string]$Novo, [Parameter(Mandatory = $true)][string]$Base, [Parameter(Mandatory = $true)][ValidateSet('ps7', 'ps51')][string]$Motor,
      [Parameter(Mandatory = $true)][string]$Brutos, [Parameter(Mandatory = $true)][string]$SaidaNovo, [Parameter(Mandatory = $true)][string]$SaidaBase, [Parameter(Mandatory = $true)][string]$Log,
      [int]$Repeticoes = 5, [int]$RepeticoesFluxo = 3)
# Medição INTERCALADA (7.12): para cada cenário × quantidade, uma execução da ferramenta para cada versão, alternando qual vai
# primeiro; cada versão termina com a UNIÃO das suas 16 execuções (a deriva da máquina não cai num lado só). Cada execução
# fica registrada no MANIFESTO (<Brutos>\manifesto-<motor>.json): ordem, lado, versão e código medidos, arquivo bruto e o
# SHA-256 dele, início/fim UTC, código de saída, repetições e travas. A ferramenta é a de -Novo (Tools\Measure-Desempenho.ps1).
$ErrorActionPreference = 'Stop'
Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue
$exe = if ($Motor -eq 'ps51') { Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' } else { (Get-Command pwsh).Source }
$ferr = Join-Path $Novo 'Tools\Measure-Desempenho.ps1'
$versoes = [ordered]@{ novo = (Join-Path $Novo 'Manutencao-Windows.ps1'); base = (Join-Path $Base 'Manutencao-Windows.ps1') }
[void][IO.Directory]::CreateDirectory($Brutos)
$acum = @{ novo = New-Object System.Collections.ArrayList; base = New-Object System.Collections.ArrayList }
$cab = @{}; $ini = @{}; $fim = @{}
$execs = New-Object System.Collections.ArrayList
$k = 0; $ordemGlobal = 0
foreach ($cen in 'Misto', 'Bloqueados', 'Simulacao', 'EfeitosFicticios') {
    foreach ($q in 10, 100, 600, 1000) {
        $ordem = if ($k % 2 -eq 0) { @('novo', 'base') } else { @('base', 'novo') }; $k++
        foreach ($v in $ordem) {
            $ordemGlobal++
            $nome = '{0}-{1}-{2}-{3}.json' -f $v, $cen, $q, $Motor
            $arq = Join-Path $Brutos $nome
            $t0 = Get-Date
            $out = @(& $exe -NoProfile -ExecutionPolicy Bypass -File $ferr -ScriptPath $versoes[$v] -Quantidades "$q" -Cenarios $cen -Repeticoes $Repeticoes -RepeticoesFluxo $RepeticoesFluxo -ArquivoResultado $arq 2>&1)
            $code = $LASTEXITCODE; $t1 = Get-Date
            Add-Content -LiteralPath $Log -Value ('[{0}] {1} {2}/{3} exit={4} {5:N0}s | {6}' -f $Motor, $v, $cen, $q, $code, ($t1 - $t0).TotalSeconds, ((@($out | Where-Object { "$_" -match '^\s+\S+\s+\d+ alvos:' }) | Select-Object -Last 1) -join ' '))
            $j = if ([IO.File]::Exists($arq)) { [IO.File]::ReadAllText($arq) | ConvertFrom-Json } else { $null }
            [void]$execs.Add([pscustomobject][ordered]@{
                Ordem = $ordemGlobal; Motor = $Motor; Lado = $v; Cenario = $cen; Alvos = $q; PosicaoNoPar = [array]::IndexOf($ordem, $v) + 1
                Versao = $(if ($j) { "$($j.CodigoMedido.Versao)" } else { $null }); CodigoSha256 = $(if ($j) { "$($j.CodigoMedido.CodigoSha256)" } else { $null })
                Arquivo = $nome; Sha256 = $(if ([IO.File]::Exists($arq)) { (Get-FileHash -LiteralPath $arq -Algorithm SHA256).Hash } else { $null })
                InicioUtc = $t0.ToUniversalTime().ToString('o'); FimUtc = $t1.ToUniversalTime().ToString('o'); CodigoSaida = $code
                Repeticoes = $Repeticoes; RepeticoesFluxo = $RepeticoesFluxo
                TravasAprovadas = $(if ($j) { (@($j.Resultados | Where-Object { $_.Invariantes.Aprovado -ne $true }).Count -eq 0) } else { $false })
                Falhas = @(if ($code -ne 0 -or -not $j) { 'execução sem resultado: ' + (($out | Select-Object -Last 3) -join ' / ') }) })
            if ($code -ne 0 -or -not $j) { Add-Content -LiteralPath $Log -Value ('    FALHOU: {0}' -f (($out | Select-Object -Last 8) -join ' / ')); throw "medição reprovada: $v $cen $q ($Motor)" }
            if (-not $cab.ContainsKey($v)) { $cab[$v] = $j; $ini[$v] = $j.DataUtc }
            $fim[$v] = $j.DataUtc
            foreach ($r in @($j.Resultados)) { [void]$acum[$v].Add($r) }
        }
    }
}
foreach ($v in 'novo', 'base') {
    $h = $cab[$v]
    $o = [ordered]@{ Ferramenta = $h.Ferramenta; VersaoFerramenta = $h.VersaoFerramenta; CodigoMedido = $h.CodigoMedido; Ambiente = $h.Ambiente; Repeticoes = $h.Repeticoes; RepeticoesFluxo = $h.RepeticoesFluxo
                     SomenteInvariantes = $false; DataUtc = $fim[$v]; Observacao = $h.Observacao
                     Composicao = ('UNIÃO de 16 execuções da ferramenta (uma por cenário × quantidade), INTERCALADAS com as da outra versão e alternando a ordem a cada combinação, para que a deriva da máquina não caia num lado só; de {0} a {1} UTC. Saídas brutas e manifesto em Tests\Medidas\intercalado-v7.12.0.' -f $ini[$v], $fim[$v])
                     Memoria = $(if ($h.PSObject.Properties['Memoria']) { $h.Memoria } else { $null }); TetoQuantidades = $(if ($h.PSObject.Properties['TetoQuantidades']) { $h.TetoQuantidades } else { $null })
                     Etapas = $(if ($h.PSObject.Properties['Etapas']) { $h.Etapas } else { $null })
                     Resultados = @($acum[$v]) }
    $dest = if ($v -eq 'novo') { $SaidaNovo } else { $SaidaBase }
    [IO.File]::WriteAllText($dest, (($o | ConvertTo-Json -Depth 10) -replace "`r?`n", "`r`n"), (New-Object Text.UTF8Encoding($false)))
    Add-Content -LiteralPath $Log -Value ('UNIÃO {0}: {1} resultados -> {2}' -f $v, $acum[$v].Count, $dest)
}
$amb = $cab['novo'].Ambiente
$man = [ordered]@{ Motor = $Motor; Host = $amb; Repeticoes = $Repeticoes; RepeticoesFluxo = $RepeticoesFluxo; Execucoes = @($execs) }
[IO.File]::WriteAllText((Join-Path $Brutos ('manifesto-{0}.json' -f $Motor)), (($man | ConvertTo-Json -Depth 8) -replace "`r?`n", "`r`n"), (New-Object Text.UTF8Encoding($false)))
Add-Content -LiteralPath $Log -Value ('FIM {0} {1}' -f $Motor, (Get-Date -Format 's'))
