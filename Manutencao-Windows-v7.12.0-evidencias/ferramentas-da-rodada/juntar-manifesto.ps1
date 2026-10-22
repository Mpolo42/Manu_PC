param([Parameter(Mandatory = $true)][string]$Brutos, [Parameter(Mandatory = $true)][string]$Destino, [string[]]$Abba = @())
# Junta os manifestos por motor (medir-intercalado-7120.ps1) num manifesto ÚNICO e copia as saídas brutas listadas para -Destino
# (Tests\Medidas\intercalado-v7.12.0), conferindo o SHA-256 de cada uma depois da cópia.
$ErrorActionPreference = 'Stop'
[void][IO.Directory]::CreateDirectory($Destino)
$execs = New-Object System.Collections.ArrayList; $hosts = [ordered]@{}; $rep = $null
foreach ($m in 'ps7', 'ps51') {
    $f = Join-Path $Brutos ('manifesto-{0}.json' -f $m)
    if (-not [IO.File]::Exists($f)) { throw "manifesto ausente: $f" }
    $j = [IO.File]::ReadAllText($f) | ConvertFrom-Json
    $hosts[$m] = $j.Host; $rep = [ordered]@{ Repeticoes = $j.Repeticoes; RepeticoesFluxo = $j.RepeticoesFluxo }
    foreach ($e in @($j.Execucoes)) { [void]$execs.Add($e) }
}
foreach ($a in $Abba) { if ([IO.File]::Exists($a)) { foreach ($e in @(([IO.File]::ReadAllText($a) | ConvertFrom-Json).Execucoes)) { $e | Add-Member -Force -NotePropertyName Tipo -NotePropertyValue 'ConfirmacaoABBA'; [void]$execs.Add($e) } } }
foreach ($e in $execs) {
    $o = Join-Path $Brutos $e.Arquivo; $d = Join-Path $Destino $e.Arquivo
    Copy-Item -LiteralPath $o -Destination $d -Force
    $h = (Get-FileHash -LiteralPath $d -Algorithm SHA256).Hash
    if ($h -ne $e.Sha256) { throw "hash divergente depois da cópia: $($e.Arquivo)" }
}
$man = [ordered]@{
    Descricao = 'Medição INTERCALADA da rodada 7.12.0: código da 7.11.1 (lado base) × 7.12.0 (lado novo), com a ferramenta da 7.12.0 (Tools\Measure-Desempenho.ps1) nos dois lados. Uma linha por execução da ferramenta, com o arquivo bruto ao lado e o SHA-256 dele.'
    Metodo = 'Para cada motor (PowerShell 7 e 5.1, um depois do outro, sem outra carga da sessão): 4 cenários × 4 quantidades; em cada combinação, uma execução da ferramenta por versão, ALTERNANDO qual vai primeiro a cada combinação (PosicaoNoPar), para que a deriva da máquina não caia num lado só; cada execução: aquecimento + Repeticoes (fluxos: RepeticoesFluxo), mediana/mín/máx/desvio. As medições "depois"/"antes" publicadas em Tests\Medidas são a UNIÃO das 16 execuções de cada lado. Confirmações ABBA (quando houver) repetem uma combinação destoante na ordem A-B-B-A.'
    Limites = 'AD, perfis, contas e processos SIMULADOS (custo local do processo, não de rede); uma máquina, sem isolamento de CPU; memória = heap gerenciado aproximado por medida (Memoria nas saídas); um ponto destoante isolado não prova regressão nem melhora.'
    Host = $hosts; Repeticoes = $rep.Repeticoes; RepeticoesFluxo = $rep.RepeticoesFluxo
    Execucoes = @($execs | Sort-Object Motor, Ordem)
}
[IO.File]::WriteAllText((Join-Path $Destino 'manifesto.json'), (($man | ConvertTo-Json -Depth 8) -replace "`r?`n", "`r`n"), (New-Object Text.UTF8Encoding($false)))
"manifesto: $($execs.Count) execução(ões) -> $Destino"
