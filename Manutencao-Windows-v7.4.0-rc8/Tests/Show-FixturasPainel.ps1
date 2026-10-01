#Requires -Version 5.1
<#
.SYNOPSIS
    Desenha a tela principal com os cenários FICTÍCIOS (Tests\Fixturas-Painel.ps1)
    usando o código real da tela — sem consultar o Windows.

.DESCRIPTION
    O script principal é importado sob a sandbox de Tests\Harness.ps1 (nenhuma
    consulta nem alteração no sistema). Para cada cenário, o estado fictício é
    aplicado e Show-TelaPrincipal desenha a tela como no menu real, seguida do
    texto do prompt ("Escolha uma opção:").

    -Capturar  (use num console conhost real): redimensiona a janela com
               mode.com para -Largura x -Altura, desenha e LÊ O BUFFER DO
               CONSOLE (caractere, cor do texto e cor de fundo de cada célula),
               gravando .txt, um fragmento .html e um .contraste.json por
               cenário em -SaidaDir. É a renderização real do terminal, não
               um desenho. A paleta usada no HTML e no cálculo de contraste é
               LIDA do console (GetConsoleScreenBufferInfoEx).
    -Imagem    com -Capturar, também salva PNG da janela (PrintWindow).
    -Tema      (rc3) emulação de tema SÓ NESTA JANELA de console — nada é
               gravado no Registro nem nas configurações do Windows:
                 Padrao               paleta atual, fundo/texto atuais;
                 Claro                paleta Campbell, fundo White, texto Black
                                      (equivale a "Tela: fundo branco" nas
                                      propriedades do console);
                 LegadoVGA            paleta VGA do console antigo (16 cores
                                      puras), fundo Black, texto Gray;
                 AltoContrasteEmulado paleta VGA, fundo Black, texto White.
               Não é o modo Alto Contraste do Windows nem o console herdado
               (ForceV2=0): esses dependem de configuração do sistema e ficam
               como NÃO TESTADO.
    -Sequencia (rc3) redimensionamento real: redesenha a mesma tela em cada
               tamanho da lista (ex.: 120x40,80x24,30x15,100x30) e captura
               cada redesenho.
    -SemRedimensionar  não chama mode.com (Windows Terminal: o tamanho é o
               da janela do terminal).
    -SemCor    (rc3) define NO_COLOR SÓ neste processo: mostra a tela sem cores,
               como o usuário que define NO_COLOR veria. Sem -SemCor, um NO_COLOR
               herdado do ambiente é ignorado neste processo.
    -Titulo    título exclusivo da janela (a imagem do Windows Terminal é
               feita de fora, localizando a janela SÓ por esse título).
    Sem -Capturar, imprime o texto renderizado (útil em host sem console).

.EXAMPLE
    conhost.exe powershell.exe -NoProfile -File Tests\Show-FixturasPainel.ps1 -Largura 100 -Altura 30 -Capturar -SaidaDir C:\temp\cap
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string[]]$Fixturas = @(),
    [int]$Largura = 100,
    [int]$Altura = 30,
    [switch]$Capturar,
    [switch]$Imagem,
    [switch]$Detalhes,
    [string]$SaidaDir,
    [ValidateSet('Padrao', 'Claro', 'LegadoVGA', 'AltoContrasteEmulado')][string]$Tema = 'Padrao',
    [string[]]$Sequencia = @(),
    [switch]$SemRedimensionar,
    [string]$Sufixo = '',
    [string]$Titulo = '',
    [switch]$SemCor,
    [int]$PausaMs = 0
)
$Fixturas = @($Fixturas | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$Sequencia = @($Sequencia | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }

$Script:Campbell = [ordered]@{ Black = '0C0C0C'; DarkBlue = '0037DA'; DarkGreen = '13A10E'; DarkCyan = '3A96DD'; DarkRed = 'C50F1F'; DarkMagenta = '881798'
    DarkYellow = 'C19C00'; Gray = 'CCCCCC'; DarkGray = '767676'; Blue = '3B78FF'; Green = '16C60C'; Cyan = '61D6D6'; Red = 'E74856'
    Magenta = 'B4009E'; Yellow = 'F9F1A5'; White = 'F2F2F2' }
$Script:VGA = [ordered]@{ Black = '000000'; DarkBlue = '000080'; DarkGreen = '008000'; DarkCyan = '008080'; DarkRed = '800000'; DarkMagenta = '800080'
    DarkYellow = '808000'; Gray = 'C0C0C0'; DarkGray = '808080'; Blue = '0000FF'; Green = '00FF00'; Cyan = '00FFFF'; Red = 'FF0000'
    Magenta = 'FF00FF'; Yellow = 'FFFF00'; White = 'FFFFFF' }
$Script:Cores = $Script:Campbell
$Script:PaletaOrigem = 'Campbell (suposta; leitura indisponível)'

function Initialize-ApiPaleta {
    if ('PaletaConsoleCaptura' -as [type]) { return $true }
    try {
        Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class PaletaConsoleCaptura {
    [StructLayout(LayoutKind.Sequential)] public struct COORD { public short X, Y; }
    [StructLayout(LayoutKind.Sequential)] public struct SMALL_RECT { public short Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct CSBIEX {
        public uint cbSize; public COORD dwSize; public COORD dwCursorPosition; public ushort wAttributes; public SMALL_RECT srWindow;
        public COORD dwMaximumWindowSize; public ushort wPopupAttributes; public int bFullscreenSupported;
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 16)] public uint[] ColorTable; }
    [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr GetStdHandle(int n);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool GetConsoleScreenBufferInfoEx(IntPtr h, ref CSBIEX i);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetConsoleScreenBufferInfoEx(IntPtr h, ref CSBIEX i);
    static CSBIEX Novo() { var i = new CSBIEX(); i.cbSize = (uint)Marshal.SizeOf(typeof(CSBIEX)); i.ColorTable = new uint[16]; return i; }
    public static uint[] Ler() { var i = Novo(); if (!GetConsoleScreenBufferInfoEx(GetStdHandle(-11), ref i)) return null; return i.ColorTable; }
    // Só a paleta DESTA janela de console (nada vai para o Registro).
    public static bool Definir(uint[] t) {
        var h = GetStdHandle(-11); var i = Novo();
        if (!GetConsoleScreenBufferInfoEx(h, ref i)) return false;
        i.srWindow.Right++; i.srWindow.Bottom++;   // a API devolve limites inclusivos e espera exclusivos
        for (int k = 0; k < 16; k++) i.ColorTable[k] = t[k];
        return SetConsoleScreenBufferInfoEx(h, ref i); }
}
'@
        return $true
    } catch { return $false }
}
function ConvertTo-ColorRef([string]$Hex) { [uint32]([Convert]::ToInt32($Hex.Substring(0, 2), 16) -bor ([Convert]::ToInt32($Hex.Substring(2, 2), 16) -shl 8) -bor ([Convert]::ToInt32($Hex.Substring(4, 2), 16) -shl 16)) }
function Read-PaletaConsole {
    if (-not (Initialize-ApiPaleta)) { return }
    $t = [PaletaConsoleCaptura]::Ler(); if (-not $t) { return }
    $p = [ordered]@{}; $nomes = [Enum]::GetNames([ConsoleColor])
    for ($k = 0; $k -lt 16; $k++) { $v = $t[$k]; $p[$nomes[$k]] = '{0:X2}{1:X2}{2:X2}' -f ($v -band 0xFF), (($v -shr 8) -band 0xFF), (($v -shr 16) -band 0xFF) }
    $Script:Cores = $p; $Script:PaletaOrigem = 'lida do console'
}
function Set-TemaJanela {
    param([string]$Nome)
    if ($Nome -eq 'Padrao') { return }
    $pal = if ($Nome -eq 'Claro') { $Script:Campbell } else { $Script:VGA }
    if (-not (Initialize-ApiPaleta)) { throw 'API de paleta indisponível' }
    $t = New-Object 'uint32[]' 16; $k = 0; foreach ($n in [Enum]::GetNames([ConsoleColor])) { $t[$k] = ConvertTo-ColorRef $pal[$n]; $k++ }
    if (-not [PaletaConsoleCaptura]::Definir($t)) { throw 'SetConsoleScreenBufferInfoEx falhou' }
    switch ($Nome) {
        'Claro' { $Host.UI.RawUI.BackgroundColor = 'White'; $Host.UI.RawUI.ForegroundColor = 'Black' }
        'LegadoVGA' { $Host.UI.RawUI.BackgroundColor = 'Black'; $Host.UI.RawUI.ForegroundColor = 'Gray' }
        'AltoContrasteEmulado' { $Host.UI.RawUI.BackgroundColor = 'Black'; $Host.UI.RawUI.ForegroundColor = 'White' }
    }
    [Console]::Clear()
}
function Set-TamanhoJanela { param([int]$L, [int]$A)
    if ($SemRedimensionar) { return }
    & "$env:SystemRoot\System32\mode.com" con: "cols=$L" "lines=$A" | Out-Null
}

if ($Capturar) {
    if (-not $SaidaDir) { throw '-Capturar exige -SaidaDir' }
    New-Item -ItemType Directory -Path $SaidaDir -Force | Out-Null
    $l0 = $Largura; $a0 = $Altura
    if ($Sequencia.Count) { $l0, $a0 = [int[]]($Sequencia[0] -split 'x') }
    Set-TamanhoJanela $l0 $a0
    try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
    Set-TemaJanela -Nome $Tema
    Read-PaletaConsole
    if ($Titulo) { $Host.UI.RawUI.WindowTitle = $Titulo }
}

. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Fixturas'
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { throw 'Script sem importação controlada.' }
Initialize-Sandbox -Rotulo 'mwfix'
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $false; $Elevado = $false
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) }
if ($Capturar) { Set-Item -Path 'function:script:Clear-Host' -Value { [Console]::Clear() } }
else { $Script:DimFixa = [pscustomobject]@{ Largura = $Largura; Altura = $Altura }; Set-Item -Path 'function:script:Get-DimensoesConsole' -Value { $Script:DimFixa } }

function Get-Luminancia([string]$Hex) {
    $v = foreach ($i in 0..2) { $c = [Convert]::ToInt32($Hex.Substring($i * 2, 2), 16) / 255.0; if ($c -le 0.03928) { $c / 12.92 } else { [Math]::Pow(($c + 0.055) / 1.055, 2.4) } }
    0.2126 * $v[0] + 0.7152 * $v[1] + 0.0722 * $v[2]
}
function Get-RazaoContraste([string]$A, [string]$B) { $x = Get-Luminancia $A; $y = Get-Luminancia $B; [Math]::Round(([Math]::Max($x, $y) + 0.05) / ([Math]::Min($x, $y) + 0.05), 2) }

function Save-CapturaBuffer {
    <# Lê as células visíveis do console e grava .txt, fragmento .html e .contraste.json. #>
    param([string]$Nome)
    $ui = $Host.UI.RawUI
    $w = $ui.BufferSize.Width; $h = [Math]::Min($ui.BufferSize.Height, $ui.WindowSize.Height)
    $buf = $ui.GetBufferContents((New-Object System.Management.Automation.Host.Rectangle 0, 0, ($w - 1), ($h - 1)))
    $txt = New-Object System.Collections.ArrayList
    $html = New-Object System.Text.StringBuilder
    $pares = @{}
    for ($y = 0; $y -lt $h; $y++) {
        $sb = New-Object System.Text.StringBuilder; $corAtual = $null; $trecho = New-Object System.Text.StringBuilder
        for ($x = 0; $x -lt $w; $x++) {
            $c = $buf[$y, $x]
            if ($c.BufferCellType -eq 'Trailing') { continue }
            $ch = [string]$c.Character; $cor = "$($c.ForegroundColor)|$($c.BackgroundColor)"
            if ($ch.Trim()) { $pares[$cor] = 1 + [int]$pares[$cor] }
            [void]$sb.Append($ch)
            if ($cor -ne $corAtual -and $trecho.Length) {
                $fg, $bg = $corAtual -split '\|'
                [void]$html.AppendFormat('<span style="color:#{0};background:#{1}">{2}</span>', $Script:Cores[$fg], $Script:Cores[$bg], [Net.WebUtility]::HtmlEncode($trecho.ToString())); [void]$trecho.Clear() }
            $corAtual = $cor; [void]$trecho.Append($ch)
        }
        if ($trecho.Length) { $fg, $bg = $corAtual -split '\|'; [void]$html.AppendFormat('<span style="color:#{0};background:#{1}">{2}</span>', $Script:Cores[$fg], $Script:Cores[$bg], [Net.WebUtility]::HtmlEncode($trecho.ToString())) }
        [void]$html.Append("`n")
        [void]$txt.Add($sb.ToString().TrimEnd())
    }
    $lista = foreach ($k in $pares.Keys) { $fg, $bg = $k -split '\|'
        [pscustomobject]@{ Texto = $fg; Fundo = $bg; Celulas = $pares[$k]; Razao = (Get-RazaoContraste $Script:Cores[$fg] $Script:Cores[$bg]) } }
    $lista = @($lista | Sort-Object Razao)
    $min = if ($lista.Count) { $lista[0] } else { $null }
    $resumoMin = if ($min) { '{0}:1 ({1} sobre {2})' -f $min.Razao, $min.Texto, $min.Fundo } else { 'n/d' }
    $cab = @("# Captura do BUFFER REAL do console ($($Host.Name), PowerShell $($PSVersionTable.PSVersion)) — ${w}x$h",
             "# Cenário fictício: $Nome | tema: $Tema | paleta: $($Script:PaletaOrigem) | menor contraste de texto: $resumoMin", ('# ' + ('-' * 60)))
    [IO.File]::WriteAllLines((Join-Path $SaidaDir "$Nome.txt"), [string[]]($cab + @($txt)), (New-Object Text.UTF8Encoding($true)))
    $fundoPadrao = "$($ui.BackgroundColor)"
    [IO.File]::WriteAllText((Join-Path $SaidaDir "$Nome.frag.html"), ('<!--fundo:#{0}-->' -f $Script:Cores[$fundoPadrao]) + $html.ToString(), (New-Object Text.UTF8Encoding($false)))
    $json = [pscustomobject]@{ Captura = $Nome; Tema = $Tema; Paleta = $Script:PaletaOrigem; Host = $Host.Name; PowerShell = "$($PSVersionTable.PSVersion)"
        Largura = $w; Altura = $h; FundoPadrao = $fundoPadrao; MenorRazao = $(if ($min) { $min.Razao } else { $null })
        ParesAbaixoDe45 = @($lista | Where-Object { $_.Razao -lt 4.5 }); ParesAbaixoDe3 = @($lista | Where-Object { $_.Razao -lt 3 }); Pares = $lista }
    [IO.File]::WriteAllText((Join-Path $SaidaDir "$Nome.contraste.json"), ($json | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding($false)))
}

function Save-ImagemJanela {
    param([string]$Nome)
    try {
        if (-not ('JanelaConsoleCaptura' -as [type])) {
            Add-Type -AssemblyName System.Drawing
            Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class JanelaConsoleCaptura {
    [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
}
'@
            [void][JanelaConsoleCaptura]::SetProcessDPIAware()
        }
        $h = [JanelaConsoleCaptura]::GetConsoleWindow()
        $r = New-Object JanelaConsoleCaptura+RECT
        [void][JanelaConsoleCaptura]::GetWindowRect($h, [ref]$r)
        $bmp = New-Object System.Drawing.Bitmap ([Math]::Max(1, $r.Right - $r.Left)), ([Math]::Max(1, $r.Bottom - $r.Top))
        $g = [System.Drawing.Graphics]::FromImage($bmp); $hdc = $g.GetHdc()
        [void][JanelaConsoleCaptura]::PrintWindow($h, $hdc, 2)
        $g.ReleaseHdc($hdc); $g.Dispose()
        $bmp.Save((Join-Path $SaidaDir "$Nome.png"), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    } catch { [IO.File]::WriteAllText((Join-Path $SaidaDir "$Nome.png.erro.txt"), "$_") }
}

$sufTema = if ($Tema -ne 'Padrao') { '-' + $Tema.ToLowerInvariant() } else { '' }
# NO_COLOR herdado do ambiente (terminais de IDE/CI costumam defini-lo) é ignorado: a captura
# mostra o que um usuário SEM NO_COLOR vê; -SemCor mostra o caso contrário. Só neste processo.
if ($SemCor) { $env:NO_COLOR = '1'; $sufTema += '-semcor' } else { $env:NO_COLOR = $null }
$lista = @(Get-FixturasPainel)
if ($Fixturas.Count) { $lista = @($lista | Where-Object { $Fixturas -contains $_.Nome }) }
foreach ($f in $lista) {
    Set-EstadoFixtura -Fixtura $f
    $msg = if ($f.Nome -eq 'CacheAntigo') { "Opção inválida: 'x'. Digite um número de 0 a 14." } else { $null }
    if ($Sequencia.Count) {
        # redimensionamento real: a MESMA tela é redesenhada em cada tamanho
        $k = 0
        foreach ($tam in $Sequencia) {
            $k++; $lw, $ah = [int[]]($tam -split 'x')
            if ($Capturar) { Set-TamanhoJanela $lw $ah; [Threading.Thread]::Sleep(200) }
            Show-TelaPrincipal -Mensagem $msg
            Write-Host ' Escolha uma opção: ' -ForegroundColor Cyan -NoNewline   # rc7 — como no menu real
            $nome = '{0}-redimensionamento{1}-{2}{3}' -f $f.Nome, $k, $tam, $sufTema
            if ($Capturar) { [Threading.Thread]::Sleep(150); Save-CapturaBuffer -Nome $nome; if ($Imagem) { Save-ImagemJanela -Nome $nome } }
        }
        continue
    }
    $nome = '{0}-{1}x{2}{3}{4}' -f $f.Nome, $Largura, $Altura, $sufTema, $Sufixo
    Show-TelaPrincipal -Mensagem $msg
    Write-Host ' Escolha uma opção: ' -ForegroundColor Cyan -NoNewline   # rc7 — como no menu real
    if ($Capturar) { [Threading.Thread]::Sleep(150); Save-CapturaBuffer -Nome $nome; if ($Imagem) { Save-ImagemJanela -Nome $nome } }
    else { Write-Host ''; Write-Host ('----- fim: {0} (layout {1}, nível {2}, {3} linhas + prompt) -----' -f $nome, $Script:UltimaTela.Layout, $Script:UltimaTela.Nivel, $Script:UltimaTela.Linhas.Count) }
    if ($Detalhes) {
        Clear-Host
        Show-DetalhesDiagnostico
        if ($Capturar) { [Threading.Thread]::Sleep(150); Save-CapturaBuffer -Nome ("{0}-detalhes" -f $nome); if ($Imagem) { Save-ImagemJanela -Nome ("{0}-detalhes" -f $nome) } }
    }
    if ($PausaMs) { [Threading.Thread]::Sleep($PausaMs) }
}
Remove-SandboxTmp
