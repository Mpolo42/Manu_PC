#Requires -Version 5.1
<#
.SYNOPSIS
    Captura a tela principal (dados FICTÍCIOS) dentro do Windows Terminal:
    buffer do console (ConPTY) e imagem da janela.

.DESCRIPTION
    Abre uma janela NOVA do Windows Terminal (wt.exe -w new) com tamanho e,
    opcionalmente, esquema de cores definidos SÓ nesta invocação (--size,
    --colorScheme) — as configurações do Windows Terminal não são alteradas.
    Dentro dela roda Tests\Show-FixturasPainel.ps1 -Capturar -SemRedimensionar
    com um título exclusivo; a imagem é feita localizando a janela SOMENTE por
    esse título (nenhuma outra janela do usuário é capturada).
    Limite: o buffer lido é o do ConPTY — a paleta informada é a do console,
    não a do esquema do terminal; a aparência real está na imagem PNG.

.EXAMPLE
    .\Invoke-CapturaWindowsTerminal.ps1
    .\Invoke-CapturaWindowsTerminal.ps1 -Esquema 'One Half Light' -Rotulo windowsterminal-onehalflight
    .\Invoke-CapturaWindowsTerminal.ps1 -Esquema 'One Half Light' -Rotulo windowsterminal-onehalflight -SemCor   # NO_COLOR
    .\Invoke-CapturaWindowsTerminal.ps1 -Esquema 'One Half Light' -Rotulo wt-onehalflight-claro -Extras '-TemaCores','Claro'   # 7.5
#>
param(
    [string]$SaidaDir = (Join-Path $PSScriptRoot 'Transcricoes'),
    [string[]]$Fixturas = @('AcessoNegado', 'TodosConformes', 'ExecucaoOutraConta'),
    [string]$Tamanho = '100,30',
    [string]$Esquema = '',
    [string]$Rotulo = 'windowsterminal',
    [switch]$SemCor,
    # 7.5 — argumentos extras para Show-FixturasPainel.ps1 (ex.: -TemaCores Claro -Tela Selecao -PoliticasHabilitadas)
    [string[]]$Extras = @()
)
$Fixturas = @($Fixturas | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$ErrorActionPreference = 'Stop'
if (-not (Get-Command wt.exe -ErrorAction SilentlyContinue)) { Write-Host 'Windows Terminal (wt.exe) não encontrado: captura NÃO EXECUTADA.' -ForegroundColor Yellow; exit 2 }
$imgDir = Join-Path $SaidaDir 'imagens'
New-Item -ItemType Directory -Path $imgDir -Force | Out-Null
if (-not ('JanelaWtCaptura' -as [type])) {
    Add-Type -AssemblyName System.Drawing
    Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class JanelaWtCaptura {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowW(string cls, string title);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
}
'@
    [void][JanelaWtCaptura]::SetProcessDPIAware()
}
$ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$fix = Join-Path $PSScriptRoot 'Show-FixturasPainel.ps1'
foreach ($f in $Fixturas) {
    $titulo = 'mw-captura-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
    $a = @('-w', 'new', '--size', $Tamanho, '--title', $titulo, '--suppressApplicationTitle')
    if ($Esquema) { $a += @('--colorScheme', $Esquema) }
    $a += @($ps, '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $fix, '-Capturar', '-SemRedimensionar', '-Fixturas', $f,
            '-Sufixo', ('-' + $Rotulo), '-Titulo', $titulo, '-PausaMs', '6000', '-SaidaDir', $SaidaDir)
    if ($SemCor) { $a += '-SemCor' }
    $a += @($Extras | Where-Object { $_ })
    $antes = Get-Date
    Start-Process -FilePath 'wt.exe' -ArgumentList ($a | ForEach-Object { if ("$_" -match '\s') { '"' + $_ + '"' } else { $_ } })
    $lim = $antes.AddSeconds(90); $marca = $null
    while ((Get-Date) -lt $lim -and -not $marca) {
        Start-Sleep -Milliseconds 500
        $marca = Get-ChildItem -LiteralPath $SaidaDir -Filter ("{0}-*-{1}.contraste.json" -f $f, $Rotulo) -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -ge $antes } | Select-Object -First 1
    }
    if (-not $marca) { Write-Host ("{0}: captura do buffer não concluída em 90 s" -f $f) -ForegroundColor Yellow; continue }
    Start-Sleep -Milliseconds 800
    $h = [JanelaWtCaptura]::FindWindowW('CASCADIA_HOSTING_WINDOW_CLASS', $titulo)
    if ($h -eq [IntPtr]::Zero) { Write-Host ("{0}: janela '{1}' não encontrada; imagem NÃO gerada" -f $f, $titulo) -ForegroundColor Yellow; continue }
    $rc = New-Object JanelaWtCaptura+RECT; [void][JanelaWtCaptura]::GetWindowRect($h, [ref]$rc)
    $bmp = New-Object System.Drawing.Bitmap ([Math]::Max(1, $rc.Right - $rc.Left)), ([Math]::Max(1, $rc.Bottom - $rc.Top))
    $g = [System.Drawing.Graphics]::FromImage($bmp); $hdc = $g.GetHdc()
    $ok = [JanelaWtCaptura]::PrintWindow($h, $hdc, 2)
    $g.ReleaseHdc($hdc); $g.Dispose()
    $png = Join-Path $imgDir ("{0}{1}-{2}.png" -f $f, $(if ($SemCor) { '-semcor' } else { '' }), $Rotulo)
    $bmp.Save($png, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    Write-Host ("{0}: buffer + imagem ({1}; PrintWindow={2})" -f $f, (Split-Path $png -Leaf), $ok) -ForegroundColor Green
}
