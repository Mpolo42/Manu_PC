#Requires -Version 5.1
<#
.SYNOPSIS
    7.7 — execução das suítes migradas para o Pester 3.4.0 (o que acompanha o
    Windows): Invoke-Tests ("Windows"), Invoke-TestesLogica e
    Invoke-TestesRegressao. Dot-source pelos três runners.

.DESCRIPTION
    Cada suíte mora em Tests\<Suite>.Tests.ps1: o MESMO código de antes (carga
    controlada e sandbox do Tests\Harness.ps1, dublês, fixturas), com cada caso
    num It do Pester. A asserção de cada It (Assert-CasoPester) é sobre o
    REGISTRO do caso — a condição booleana do caso verdadeira e nenhuma
    dependência não simulada —, então nenhum critério mudou na migração.
    O runner:
      1. exige o Pester 3.4.0 (não usa outra versão, nem instala nada);
      2. roda Invoke-Pester -PassThru -Quiet (a saída continua a do harness:
         FAIL ... e RESULTADO [...]);
      3. confere Pester x harness: total e falhas do Pester = os do relatório
         JSON do harness (quando -ArquivoResultado) — violação da sandbox FORA
         de caso só aparece no harness e continua reprovando;
      4. sai com 0 (tudo passou) ou 1.
#>

function Invoke-SuitePester {
    param(
        [Parameter(Mandatory = $true)][string]$Arquivo,
        [hashtable]$Parametros = @{}
    )
    $pester = @(Get-Module -ListAvailable -Name Pester | Where-Object { $_.Version -eq [version]'3.4.0' }) | Select-Object -First 1
    if (-not $pester) { Write-Host 'Pester 3.4.0 (o que acompanha o Windows) não encontrado: a suíte não pode rodar.' -ForegroundColor Red; return 1 }
    Remove-Module -Name Pester -ErrorAction SilentlyContinue
    Import-Module -Name $pester.Path -Force -ErrorAction Stop
    if (-not (Microsoft.PowerShell.Management\Test-Path -LiteralPath $Arquivo)) { Write-Host "Arquivo da suíte não encontrado: $Arquivo" -ForegroundColor Red; return 1 }
    $r = Invoke-Pester -Script @{ Path = $Arquivo; Parameters = $Parametros } -PassThru -Quiet
    $ok = ($r.TotalCount -gt 0) -and ($r.FailedCount -eq 0)
    $res = $Parametros['ArquivoResultado']
    if ($res) {
        $j = $null
        try { $j = [IO.File]::ReadAllText($res) | ConvertFrom-Json } catch { }
        if (-not $j) { Write-Host 'FAIL  relatório do harness ausente ou ilegível depois do Pester' -ForegroundColor Red; $ok = $false }
        elseif ([int]$j.Total -ne [int]$r.TotalCount -or [int]$j.Falhou -ne [int]$r.FailedCount) {
            Write-Host ('FAIL  Pester ({0} casos, {1} falha(s)) ≠ harness ({2} casos, {3} falha(s)) — caso fora de It ou violação da sandbox fora de caso' -f $r.TotalCount, $r.FailedCount, $j.Total, $j.Falhou) -ForegroundColor Red
            $ok = $false
        }
    }
    Write-Host ('Pester {0}: {1} It | {2} passou | {3} falhou' -f $pester.Version, $r.TotalCount, $r.PassedCount, $r.FailedCount) -ForegroundColor DarkGray
    if ($ok) { return 0 }
    return 1
}
