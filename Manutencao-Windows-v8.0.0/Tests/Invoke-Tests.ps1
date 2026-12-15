<#
.SYNOPSIS
    Suíte "Windows" — "suíte Windows": dublês + arquivos e junctions na pasta temporária da suíte. 7.7: executada pelo Pester 3.4.0 (o que acompanha o Windows).

.DESCRIPTION
    Os casos estão em Tests\Windows.Tests.ps1: o MESMO código e os MESMOS casos da 7.6
    (carga controlada e sandbox do Tests\Harness.ps1, dublês), cada caso num It do
    Pester com a asserção sobre o registro do caso (Assert-CasoPester). Este arquivo
    só chama o Pester (Tests\PesterSuite.ps1): confere Pester x harness e devolve
    0 (tudo passou) ou 1. -ArquivoResultado grava o relatório JSON do harness, o
    que o gate (Tools\New-Pacote.ps1, Tools\Test-RelatorioSuite.ps1) valida.
    Não é dependência da aplicação: só os testes usam o Pester.

.EXAMPLE
    .\Invoke-Tests.ps1
    .\Invoke-Tests.ps1 -Detalhado
#>
[CmdletBinding()]
param(
    [string]$ScriptPath,
    [string]$ArquivoResultado,
    [switch]$Detalhado
)

# no Windows PowerShell 5.1, $PSScriptRoot pode estar vazio no param de um script avançado: resolvido aqui
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } elseif ($MyInvocation.MyCommand.Path) { Split-Path -Parent $MyInvocation.MyCommand.Path } else { (Get-Location).Path }
. (Join-Path $raizTestes 'PesterSuite.ps1')
$parametros = @{}; foreach ($k in $PSBoundParameters.Keys) { $parametros[$k] = $PSBoundParameters[$k] }
exit (Invoke-SuitePester -Arquivo (Join-Path $raizTestes 'Windows.Tests.ps1') -Parametros $parametros)