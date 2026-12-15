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
    <#
      Linha de comando EXATA para o cmd.exe (sem re-quoting do PowerShell). 7.3.7: -Lancador = uma cópia do .bat (padrão: o
      testado); -Diretorio = a pasta atual do cmd.exe (padrão: a do processo de teste).
    #>
    param([string]$Argumentos, [string]$PathExtra, [string]$Lancador = $Bat, [string]$Diretorio)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'
    $psi.Arguments = '/d /s /c ""' + $Lancador + '" ' + $Argumentos + '"'
    if ($Diretorio) { $psi.WorkingDirectory = $Diretorio }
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

# 7.3.7 — o launcher confere Modulo\ManutencaoWindows (.psd1 e .psm1) ANTES de chamar o PowerShell. Cópias do .bat e do
# .ps1 numa pasta temporária, com o módulo ausente ou pela metade (o .zip extraído só em parte): sem a conferência, o .ps1
# rodaria em -DiagnosticoLauncher e sairia com 0, com as linhas PARAM| — o caso reprova (controle negativo: o .bat da 7.3.6).
$origemPs1 = Join-Path (Split-Path -Parent $Bat) 'Manutencao-Windows.ps1'
$montar = { param([string]$Nome, [bool]$ComPs1, [string[]]$ArquivosModulo)
    $p = Join-Path $Script:H.TmpBase $Nome; New-Item -ItemType Directory -Path $p -Force | Out-Null
    Copy-Item -LiteralPath $Bat -Destination (Join-Path $p 'Manutencao-Windows.bat') -Force
    if ($ComPs1) { Copy-Item -LiteralPath $origemPs1 -Destination (Join-Path $p 'Manutencao-Windows.ps1') -Force }
    if (@($ArquivosModulo).Count) {
        $m = Join-Path $p 'Modulo\ManutencaoWindows'; New-Item -ItemType Directory -Path $m -Force | Out-Null
        foreach ($a in $ArquivosModulo) { [IO.File]::WriteAllText((Join-Path $m $a), '') } }   # vazios: o .ps1 em diagnóstico não carrega o módulo
    return (Join-Path $p 'Manutencao-Windows.bat') }
# A pasta ATUAL do cmd.exe é a do pacote testado (que tem o módulo inteiro): uma conferência relativa à pasta atual, ou feita
# com %~dp0 depois do SHIFT dos argumentos (%0 deixa de ser o .bat — defeito real do primeiro rascunho), passaria aqui e reprova.
$dirPacote = Split-Path -Parent $Bat
$semModulo = Invoke-Bat $d -Lancador (& $montar 'sem_modulo' $true @()) -Diretorio $dirPacote
$soPsd1 = Invoke-Bat $d -Lancador (& $montar 'so_psd1' $true @('ManutencaoWindows.psd1')) -Diretorio $dirPacote
$soPsm1 = Invoke-Bat $d -Lancador (& $montar 'so_psm1' $true @('ManutencaoWindows.psm1')) -Diretorio $dirPacote
$completo = Invoke-Bat $d -Lancador (& $montar 'completo' $true @('ManutencaoWindows.psd1', 'ManutencaoWindows.psm1')) -Diretorio $dirPacote
$semPs1 = Invoke-Bat $d -Lancador (& $montar 'sem_ps1' $false @('ManutencaoWindows.psd1', 'ManutencaoWindows.psm1')) -Diretorio $dirPacote
$msgModulo = { param($r) ($r.Codigo -eq 7) -and ($r.P.Count -eq 0) -and ($r.Saida -cmatch 'Extraia o \.zip INTEIRO') -and
    ($r.Saida -cmatch 'Modulo\\ManutencaoWindows\\ManutencaoWindows\.psd1') -and ($r.Saida -cmatch 'Modulo\\ManutencaoWindows\\ManutencaoWindows\.psm1') }
Test-Caso -Id 'L4' -Tipo Reproducao 'Pasta Modulo ausente (.zip extraído só em parte): código 7, "Extraia o .zip INTEIRO" com os dois arquivos esperados, e o PowerShell NÃO é chamado (nenhuma linha PARAM|)' { & $msgModulo $semModulo }
Test-Caso -Id 'L5' -Tipo Reproducao 'Módulo pela metade (só o .psd1 ou só o .psm1): código 7 e a mesma mensagem, sem chamar o PowerShell' { (& $msgModulo $soPsd1) -and (& $msgModulo $soPsm1) }
Test-Caso -Id 'L6' -Tipo Contrato 'Com o .psd1 e o .psm1 no lugar, a conferência deixa passar: o .ps1 é chamado (PARAM|__Host) e o código é o dele (0)' { ($completo.Codigo -eq 0) -and $completo.P.ContainsKey('__Host') }
Test-Caso -Id 'L7' -Tipo Reproducao '.ps1 ausente: código 7 e a mensagem pede para extrair o .zip INTEIRO, sem chamar o PowerShell' { ($semPs1.Codigo -eq 7) -and ($semPs1.P.Count -eq 0) -and ($semPs1.Saida -cmatch 'extraia o \.zip INTEIRO') }

Remove-SandboxTmp   # rc3: remoção recursiva só com caminho validado (Test-CaminhoRemocaoSandbox)
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
