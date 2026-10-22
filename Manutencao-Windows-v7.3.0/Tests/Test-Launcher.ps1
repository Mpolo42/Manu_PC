#Requires -Version 5.1
<#
.SYNOPSIS
    Testes do launcher Manutencao-Windows.bat via cmd.exe REAL (somente Windows).
.DESCRIPTION
    Chama o .bat SEMPRE com -DiagnosticoLauncher: o .ps1 apenas imprime como
    cada parâmetro chegou (PARAM|Nome|Valor), qual executável do PowerShell foi
    iniciado (PARAM|__Host|...) e sai com o código pedido em
    -DiagnosticoCodigoSaida — nenhuma manutenção é iniciada, nenhum log é
    gravado.
    7.4.0: o caso antigo do código 7 (que executava o script em modo
    Corporativo e gravava logs em %ProgramData%) foi substituído por
    -DiagnosticoCodigoSaida; e há um caso de binário "pwsh.exe" plantado no
    PATH (cópia do whoami.exe numa pasta temporária) que o launcher NÃO pode
    executar.
    Fora do Windows: sai com 2 (NÃO TESTADO).
.PARAMETER Bat
    Launcher a testar (padrão: o do pacote). Usado para reproduzir defeitos de
    versões anteriores.
#>
param([string]$Bat, [string]$ArquivoResultado, [switch]$Detalhado)

if ($env:OS -ne 'Windows_NT') { Write-Host 'NÃO TESTADO: requer Windows (cmd.exe).' -ForegroundColor Yellow; exit 2 }

$raiz = $PSScriptRoot
if (-not $raiz -and $MyInvocation.MyCommand.Path) { $raiz = Split-Path $MyInvocation.MyCommand.Path -Parent }
. (Join-Path $raiz 'Harness.ps1')
$Script:H.Suite = 'Launcher'; $Script:H.Detalhado = [bool]$Detalhado; $Script:H.Modo = 'cmd.exe'
if (-not $Bat) { $Bat = Join-Path (Split-Path -Parent $raiz) 'Manutencao-Windows.bat' }
if (-not (Test-Path -LiteralPath $Bat)) { Write-Host "Launcher não encontrado: $Bat" -ForegroundColor Red; exit 1 }
$Script:H.Script = $Bat
$Script:H.TmpBase = Join-Path ([IO.Path]::GetTempPath()) ('mwlaunch_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $Script:H.TmpBase -Force | Out-Null

function Invoke-Bat {
    <# Linha de comando EXATA para o cmd.exe (sem re-quoting do PowerShell). #>
    param([string]$Argumentos, [string]$PathExtra)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'
    $psi.Arguments = '/d /s /c ""' + $Bat + '" ' + $Argumentos + '"'
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    if ($PathExtra) { $psi.EnvironmentVariables['PATH'] = $PathExtra + ';' + $env:PATH }
    $p = [System.Diagnostics.Process]::Start($psi)
    $saida = $p.StandardOutput.ReadToEnd(); $erro = $p.StandardError.ReadToEnd()
    $p.WaitForExit()
    $mapa = @{}
    foreach ($l in ($saida -split "`r?`n")) { if ($l -match '^PARAM\|([^|]+)\|(.*)$') { $mapa[$Matches[1]] = $Matches[2] } }
    if ($Detalhado) { Write-Host "  cmd> $($psi.Arguments)" -ForegroundColor DarkGray; $mapa.GetEnumerator() | ForEach-Object { Write-Host "       $($_.Key) = [$($_.Value)]" -ForegroundColor DarkGray } }
    [pscustomobject]@{ Codigo = $p.ExitCode; P = $mapa; Saida = $saida; Erro = $erro }
}

$d = '/nopausa -DiagnosticoLauncher'

$r = Invoke-Bat $d
Test-Caso '/nopausa: padrões do .ps1 (nenhum -Modo/-Interface injetado)' { ($r.Codigo -eq 0) -and $r.P.ContainsKey('NaoPausar') -and -not $r.P.ContainsKey('Modo') -and -not $r.P.ContainsKey('Interface') }
$pf64 = if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles }
$canonicos = @((Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'), (Join-Path $env:SystemRoot 'Sysnative\WindowsPowerShell\v1.0\powershell.exe'), (Join-Path $pf64 'PowerShell\7\pwsh.exe'))
Test-Caso -Id 'L1' -Tipo Regressao 'Executável do PowerShell iniciado por caminho ABSOLUTO canônico' { $r.P.ContainsKey('__Host') -and (@($canonicos | Where-Object { $_ -ieq $r.P['__Host'] }).Count -eq 1) }

$r = Invoke-Bat "/domestico /simular $d"
Test-Caso '/domestico /simular: sem duplicidade (Simulacao + Domestico)' { ($r.Codigo -eq 0) -and ($r.P['Modo'] -eq 'Simulacao') -and ($r.P['Interface'] -eq 'Domestico') }

$r = Invoke-Bat "/simular /auditoria $d"
Test-Caso 'Último atalho de modo vence' { ($r.Codigo -eq 0) -and ($r.P['Modo'] -eq 'Auditoria') }

$r = Invoke-Bat "/tecnico -Interface Domestico $d"
Test-Caso '-Interface explícito vence /tecnico' { ($r.Codigo -eq 0) -and ($r.P['Interface'] -eq 'Domestico') }

$r = Invoke-Bat "/simular -Modo Auditoria $d"
Test-Caso '-Modo explícito vence /simular' { ($r.Codigo -eq 0) -and ($r.P['Modo'] -eq 'Auditoria') }

$r = Invoke-Bat "/nopausa -NaoPausar -DiagnosticoLauncher"
Test-Caso '/nopausa + -NaoPausar: sem parâmetro duplicado' { ($r.Codigo -eq 0) -and $r.P.ContainsKey('NaoPausar') }

foreach ($caso in @(
    @{ Nome = 'espaços, &, parênteses e barra final'; Valor = 'C:\Minha Pasta & Cia (2)\' },
    @{ Nome = 'UNC com espaços';                     Valor = '\\servidor\share com espaco\logs' },
    @{ Nome = 'acentos, ^, % e !';                   Valor = 'C:\Relatórios\Ações ^ 50% !' },
    @{ Nome = 'pipe e sinais < >';                   Valor = 'C:\a|b<c>d' })) {
    $v = $caso.Valor
    $r = Invoke-Bat ("$d -LogPath `"$v`"")
    Test-Caso ("-LogPath preservado: {0}" -f $caso.Nome) { ($r.Codigo -eq 0) -and ($r.P['LogPath'] -ceq $v) }
}

$r = Invoke-Bat "$d -Tarefas Diagnostico,Hora"
Test-Caso '-Tarefas sem aspas (CMD separa na vírgula) => Diagnostico;Hora' { ($r.Codigo -eq 0) -and ($r.P['Tarefas'] -eq 'Diagnostico;Hora') }

$r = Invoke-Bat "$d -Tarefas `"Diagnostico;Hora`""
Test-Caso '-Tarefas entre aspas preservado' { ($r.Codigo -eq 0) -and ($r.P['Tarefas'] -eq 'Diagnostico;Hora') }

$r = Invoke-Bat "$d -Tarefas Diagnostico,Hora -LogPath `"C:\Logs X\`""
Test-Caso '-Tarefas sem aspas seguido de outro parâmetro' { ($r.P['Tarefas'] -eq 'Diagnostico;Hora') -and ($r.P['LogPath'] -eq 'C:\Logs X\') }

# Código de saída propagado SEM executar manutenção (7.4.0: antes rodava o script em Corporativo).
$r = Invoke-Bat "$d -DiagnosticoCodigoSaida 7"
Test-Caso -Id 'L2' -Tipo Regressao 'Código de saída do .ps1 propagado pelo .bat (7), só em modo diagnóstico' { $r.Codigo -eq 7 }

# Binário plantado no PATH: uma cópia do whoami.exe chamada pwsh.exe.
$falso = Join-Path $Script:H.TmpBase 'path_plantado'
New-Item -ItemType Directory -Path $falso -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $env:SystemRoot 'System32\whoami.exe') -Destination (Join-Path $falso 'pwsh.exe') -Force
Copy-Item -LiteralPath (Join-Path $env:SystemRoot 'System32\whoami.exe') -Destination (Join-Path $falso 'powershell.exe') -Force
$r = Invoke-Bat $d -PathExtra $falso
Test-Caso -Id 'L3' -Tipo Reproducao 'pwsh.exe/powershell.exe plantados no PATH NÃO são executados pelo launcher' {
    $r.P.ContainsKey('__Host') -and ($r.P['__Host'] -notlike "$falso*") -and ($r.Codigo -eq 0) }

Remove-SandboxTmp   # rc3: remoção recursiva só com caminho validado (Test-CaminhoRemocaoSandbox)
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
