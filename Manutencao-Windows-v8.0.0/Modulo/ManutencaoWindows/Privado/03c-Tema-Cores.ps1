# Manutenção Windows Unificada — módulo ManutencaoWindows
# 03c-Tema-Cores
# 8.0.0 — parte nova da DIVISÃO de 03-Log-Relatorio.ps1 (as partes do módulo ficam com até 600 linhas): cores e tema do console (contraste, paleta, fundo azul); as tabelas $Script: continuam em 03-Log-Relatorio.
# As funções vieram sem mudança no texto (declaradas em Tests\Alteracoes-Declaradas.ps1, EstruturaPorVersao.Movidas).
# Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

function Get-CorParaFundo {
    <#
      PURA (rc3): ajusta uma cor de texto ao FUNDO do console. Só age em fundo
      CLARO (luminância relativa > 0,4 na paleta Campbell, padrão do conhost:
      White, Gray, Yellow, Cyan, Green). Regra (WCAG 2.x, texto normal):
      a cor final precisa de 4,5:1 contra o fundo — mantém a cor se já
      atinge; senão tenta a variante escura (Green->DarkGreen, Red->DarkRed...;
      para Cyan, também DarkBlue); senão usa a cor PADRÃO do tema ('Padrao' =
      sem -ForegroundColor). Ex.: Yellow sobre White (1,03:1) -> 'Padrao';
      Red sobre White (3,44:1) -> DarkRed (5,42:1); Cyan -> DarkBlue (7,33:1).
      Fundo escuro: nada muda. O estado continua no marcador textual ([OK],
      [AVISO], [FALHA]...): a cor só reforça.
      Limites: calculado com a paleta Campbell (paleta personalizada pode
      diferir); no Windows Terminal o fundo do esquema não é exposto ao
      console (o índice de fundo continua Black) e vale a paleta do terminal.
    #>
    param([string]$Cor, [string]$Fundo)
    if (-not $Cor -or $Cor -eq 'Padrao') { return $Cor }
    # paleta Campbell (RGB)
    $pal = @{ Black = @(12, 12, 12); DarkBlue = @(0, 55, 218); DarkGreen = @(19, 161, 14); DarkCyan = @(58, 150, 221); DarkRed = @(197, 15, 31); DarkMagenta = @(136, 23, 152); DarkYellow = @(193, 156, 0); Gray = @(204, 204, 204)
              DarkGray = @(118, 118, 118); Blue = @(59, 120, 255); Green = @(22, 198, 12); Cyan = @(97, 214, 214); Red = @(231, 72, 86); Magenta = @(180, 0, 158); Yellow = @(249, 241, 165); White = @(242, 242, 242) }
    if (-not $Fundo -or -not $pal.ContainsKey($Fundo) -or -not $pal.ContainsKey($Cor)) { return $Cor }
    $lum = { param($rgb) $v = foreach ($x in $rgb) { $c = $x / 255.0; if ($c -le 0.03928) { $c / 12.92 } else { [Math]::Pow(($c + 0.055) / 1.055, 2.4) } }
             0.2126 * $v[0] + 0.7152 * $v[1] + 0.0722 * $v[2] }
    $lf = & $lum $pal[$Fundo]
    if ($lf -le 0.4) { return $Cor }
    $escura = @{ Green = @('DarkGreen'); Yellow = @('DarkYellow'); Red = @('DarkRed'); Cyan = @('DarkCyan', 'DarkBlue'); DarkCyan = @('DarkBlue')
                 Blue = @('DarkBlue'); Magenta = @('DarkMagenta'); White = @('Gray', 'DarkGray'); Gray = @('DarkGray') }
    $candidatas = @($Cor) + @($(if ($escura.ContainsKey($Cor)) { $escura[$Cor] }))
    foreach ($k in $candidatas) {
        $lc = & $lum $pal[$k]
        if ((([Math]::Max($lc, $lf) + 0.05) / ([Math]::Min($lc, $lf) + 0.05)) -ge 4.5) { return $k }
    }
    return 'Padrao'
}

function Get-FundoConsole {
    <# Cor de fundo atual do console ('' quando não há console: saída redirecionada, ISE, serviço). #>
    try { return "$($Host.UI.RawUI.BackgroundColor)" } catch { return '' }
}

function Get-RazaoContraste {
    <# PURA (7.5): razão de contraste WCAG 2.x entre duas cores RGB (1:1 a 21:1). #>
    param([int[]]$Rgb1, [int[]]$Rgb2)
    $lum = { param($rgb) $v = foreach ($x in $rgb) { $c = $x / 255.0; if ($c -le 0.03928) { $c / 12.92 } else { [Math]::Pow(($c + 0.055) / 1.055, 2.4) } }
             0.2126 * $v[0] + 0.7152 * $v[1] + 0.0722 * $v[2] }
    $a = & $lum $Rgb1; $b = & $lum $Rgb2
    return (([Math]::Max($a, $b) + 0.05) / ([Math]::Min($a, $b) + 0.05))
}

function Get-MapaCores {
    <#
      PURA (7.5): cor pedida -> cor com contraste >= 4,5:1 (WCAG 1.4.3) ou a cor
      PADRÃO do tema ('Padrao'). Nunca altera o terminal: só escolhe qual cor
      pedir ao Write-Host.
        Auto      com a paleta EFETIVA lida do console (-Paleta e -Fundo): valida
                  contra ela; sem paleta verificável (ex.: Windows Terminal) =>
                  sem cores (a cor padrão do tema; os marcadores textuais
                  indicam o estado);
        Escuro    valida contra TODAS as paletas escuras conhecidas (e a efetiva,
                  se houver);
        Claro     idem com as paletas claras (ex.: One Half Light, #FAFAFA);
        SemCores  nenhuma cor.
      Para cada cor tenta ela mesma e variantes (mais escuras/claras); nenhuma
      passa em todas as paletas-alvo => 'Padrao'.
    #>
    param([ValidateSet('Auto', 'Claro', 'Escuro', 'SemCores')][string]$Modo = 'Auto', [hashtable]$Paleta = $null, [string]$Fundo = '',
          [hashtable]$Paletas = $Script:PaletasConhecidas, [double]$Minimo = 4.5)
    $nomes = @('Black', 'DarkBlue', 'DarkGreen', 'DarkCyan', 'DarkRed', 'DarkMagenta', 'DarkYellow', 'Gray', 'DarkGray', 'Blue', 'Green', 'Cyan', 'Red', 'Magenta', 'Yellow', 'White')
    $variantes = @{ Green = @('DarkGreen'); Yellow = @('DarkYellow'); Red = @('DarkRed'); Cyan = @('DarkCyan', 'DarkBlue'); Blue = @('DarkBlue', 'Cyan'); Magenta = @('DarkMagenta')
                    White = @('Gray', 'DarkGray', 'Black'); Gray = @('White', 'DarkGray', 'Black'); DarkGray = @('Gray', 'Black'); DarkGreen = @('Green'); DarkYellow = @('Yellow'); DarkRed = @('Red')
                    DarkCyan = @('Cyan', 'DarkBlue'); DarkBlue = @('Blue', 'Cyan'); DarkMagenta = @('Magenta'); Black = @('DarkGray', 'Gray') }
    $mapa = @{}
    $sem = { param($Motivo) foreach ($n in $nomes) { $mapa[$n] = 'Padrao' }; [pscustomobject]@{ Modo = $Modo; Efetivo = 'SemCores'; Mapa = $mapa; Motivo = $Motivo; Alvos = @() } }
    if ($Modo -eq 'SemCores') { return (& $sem 'TemaCores=SemCores: nenhuma cor aplicada') }
    $alvos = New-Object System.Collections.ArrayList
    $temReal = ($Paleta -and $Fundo -and $Paleta.ContainsKey($Fundo) -and $Paleta.Count -ge 16)
    if ($temReal) { [void]$alvos.Add([pscustomobject]@{ Nome = 'paleta efetiva do console'; Cores = $Paleta; Fundo = $Paleta[$Fundo] }) }
    if ($Modo -eq 'Auto' -and -not $temReal) { return (& $sem 'paleta do terminal não verificável (ex.: Windows Terminal, saída redirecionada): cor padrão do tema; o estado está nos marcadores textuais — use TemaCores=Claro/Escuro para forçar') }
    if ($Modo -in @('Claro', 'Escuro')) {
        foreach ($k in @($Paletas.Keys | Sort-Object)) {
            $p = $Paletas[$k]
            if ($p.Tipo -ne $Modo) { continue }
            $cores = $p.Cores
            if (-not $cores) { $cores = $(if ($k -like 'Tango*') { $Paletas['TangoDark'].Cores } else { $Paletas['Campbell'].Cores }) }
            [void]$alvos.Add([pscustomobject]@{ Nome = $k; Cores = $cores; Fundo = $p.Fundo })
        }
    }
    foreach ($n in $nomes) {
        $escolha = 'Padrao'
        foreach ($cand in @($n) + @($variantes[$n])) {
            $ok = $true
            foreach ($a in $alvos) {
                $rgb = $a.Cores[$cand]
                if (-not $rgb -or (Get-RazaoContraste -Rgb1 $rgb -Rgb2 $a.Fundo) -lt $Minimo) { $ok = $false; break }
            }
            if ($ok) { $escolha = $cand; break }
        }
        $mapa[$n] = $escolha
    }
    $mot = if ($Modo -eq 'Auto') { 'paleta efetiva do console verificada (fundo {0}); cores com contraste >= {1}:1' -f $Fundo, $Minimo }
           else { 'modo {0}: cores válidas (>= {1}:1) em todas as paletas {2} conhecidas{3}' -f $Modo, $Minimo, $Modo.ToLowerInvariant(), $(if ($temReal) { ' e na efetiva' } else { '' }) }
    return [pscustomobject]@{ Modo = $Modo; Efetivo = $(if ($Modo -eq 'Auto') { 'Paleta' } else { $Modo }); Mapa = $mapa; Motivo = $mot; Alvos = @($alvos | ForEach-Object { $_.Nome }) }
}

function Get-DecisaoFundoAzul {
    <#
      PURA (7.3.2): o tema Azul (TemaCores=Azul) pode pintar o fundo do console?
      Pedido do usuário depois da 7.3.1: o fundo azul da imagem de referência,
      OPCIONAL, desligado por padrão e desfeito ao sair. Só pinta quando o
      contraste do texto sobre o azul é COMPROVADO na paleta EFETIVA do console
      (o mesmo critério WCAG 4,5:1 do tema Auto); nunca às cegas:
        - sem tela interativa (silencioso, Corporativo, Auditoria/Simulação por
          parâmetro), com NO_COLOR ou com a saída redirecionada: nada;
        - paleta não verificável (Windows Terminal, VS Code, ISE): nada — o
          esquema do terminal é desconhecido e o "DarkBlue" de alguns esquemas
          é um azul CLARO, onde o texto branco fica ilegível (One Half Dark:
          1,77:1); o motivo diz como ter o azul no próprio terminal;
        - fundo atual já azul (ex.: console do Windows PowerShell, #012456):
          nada a alterar;
        - DarkBlue da paleta que não é azul, ou texto branco sem 4,5:1 sobre
          ele: nada.
      Aplicar = $true só com fundo DarkBlue + texto White comprovados. "Azul"
      = canal azul >= 64, ao menos 32 acima do vermelho e do verde, e escuro
      (luminância <= 0,2, isto é, contraste com o preto <= 5:1).
      7.3.3 — Azul é o PADRÃO (a tela igual à imagem de referência) e, com VT
      no console (-Vt: GetConsoleMode com ENABLE_VIRTUAL_TERMINAL_PROCESSING),
      o fundo é o azul-marinho da imagem (-RgbAlvo, #012456): a cor DarkBlue da
      paleta do terminal é REDEFINIDA (Metodo 'Paleta', OSC 4) — vale também no
      Windows Terminal aberto por ele mesmo (-Terminal 'Windows Terminal'),
      cujo esquema não é legível (o branco medido é o da paleta efetiva ou,
      sem ela, o da Campbell, padrão do terminal). No pseudoconsole SEM o
      Windows Terminal declarado (o terminal padrão do Windows recebendo o
      console: a ponte do Windows não repassa a redefinição — medido) vale a
      regra da 7.3.2 (Metodo 'Atributos'), como sem VT. Fundo já azul continua
      sem alteração. RgbFundo = a cor pintada (só no Metodo 'Paleta').
    #>
    param([bool]$Pedido, [bool]$Interativo = $true, [bool]$Silencioso = $false, [bool]$SemCores = $false, [bool]$Redirecionada = $false,
          [hashtable]$Paleta = $null, [string]$FundoAtual = '', [double]$Minimo = 4.5,
          # 7.3.3 — VT do console, terminal identificado (só para o motivo) e o azul-marinho da referência
          [bool]$Vt = $false, [string]$Terminal = '', [int[]]$RgbAlvo = @(1, 36, 86))
    $res = { param([bool]$Aplicar, [string]$Motivo, [bool]$JaAzul = $false, [double]$Razao = 0, [string]$Metodo = 'Atributos')
        [pscustomobject]@{ Aplicar = $Aplicar; JaAzul = $JaAzul; Fundo = $(if ($Aplicar) { 'DarkBlue' } else { '' }); Frente = $(if ($Aplicar) { 'White' } else { '' })
                           Contraste = [Math]::Round($Razao, 2); Motivo = $Motivo; Metodo = $(if ($Aplicar) { $Metodo } else { '' })
                           RgbFundo = $(if ($Aplicar -and $Metodo -eq 'Paleta') { @($RgbAlvo) } else { $null }) } }
    $ehAzul = { param($rgb)
        if (-not $rgb -or @($rgb).Count -lt 3) { return $false }
        $r = [int]$rgb[0]; $g = [int]$rgb[1]; $b = [int]$rgb[2]
        ($b -ge 64) -and (($b - [Math]::Max($r, $g)) -ge 32) -and ((Get-RazaoContraste -Rgb1 @($r, $g, $b) -Rgb2 @(0, 0, 0)) -le 5) }
    if (-not $Pedido) { return (& $res $false 'TemaCores não é Azul: o terminal não é alterado') }
    if (-not $Interativo -or $Silencioso) { return (& $res $false 'sem tela interativa (silencioso, Corporativo ou modo por parâmetro): o console não é pintado') }
    if ($SemCores) { return (& $res $false 'NO_COLOR definido: nenhuma cor é aplicada, nem o fundo') }
    if ($Redirecionada) { return (& $res $false 'saída redirecionada: não há tela a pintar') }
    if ($Vt -and $Terminal -in @('', 'Windows Terminal')) {
        # 7.3.3 — fundo já azul (ex.: console do Windows PowerShell, #012456): nada; senão a cor DarkBlue vira o azul-marinho
        if ($Paleta -and $FundoAtual -and $Paleta.ContainsKey($FundoAtual) -and (& $ehAzul $Paleta[$FundoAtual])) { return (& $res $false 'o fundo do console já é azul: nada a alterar' $true) }
        if (@($RgbAlvo).Count -ne 3 -or -not (& $ehAzul $RgbAlvo)) { return (& $res $false 'cor-alvo do fundo não é um azul escuro: o console não é pintado') }
        $branco = if ($Paleta -and $Paleta.ContainsKey('White')) { $Paleta['White'] } else { @(242, 242, 242) }
        $raz = Get-RazaoContraste -Rgb1 $branco -Rgb2 $RgbAlvo
        if ($raz -lt $Minimo) { return (& $res $false ('texto branco sobre o azul-marinho: {0:N2}:1, abaixo de {1}:1 — o console não é pintado' -f $raz, $Minimo) $false $raz) }
        return (& $res $true ('fundo azul-marinho #{0:X2}{1:X2}{2:X2} (cor DarkBlue redefinida por VT{3}) com texto White, {4:N2}:1; as cores originais voltam ao sair do menu' -f $RgbAlvo[0], $RgbAlvo[1], $RgbAlvo[2], $(if ($Terminal) { ', ' + $Terminal } else { '' }), $raz) $false $raz 'Paleta')
    }
    if (-not $Paleta -or $Paleta.Count -lt 16) {
        return (& $res $false 'paleta do terminal não verificável (ex.: Windows Terminal): o contraste do texto sobre o azul não pode ser comprovado; para o fundo azul, escolha um esquema azul no próprio terminal (ex.: "Campbell Powershell")') }
    if ($FundoAtual -and $Paleta.ContainsKey($FundoAtual) -and (& $ehAzul $Paleta[$FundoAtual])) { return (& $res $false 'o fundo do console já é azul: nada a alterar' $true) }
    if (-not $Paleta.ContainsKey('DarkBlue') -or -not (& $ehAzul $Paleta['DarkBlue'])) { return (& $res $false 'a cor DarkBlue da paleta deste console não é um azul escuro: o console não é pintado') }
    if (-not $Paleta.ContainsKey('White')) { return (& $res $false 'paleta sem a cor White: o console não é pintado') }
    $raz = Get-RazaoContraste -Rgb1 $Paleta['White'] -Rgb2 $Paleta['DarkBlue']
    if ($raz -lt $Minimo) { return (& $res $false ('texto branco sobre o azul desta paleta: {0:N2}:1, abaixo de {1}:1 — o console não é pintado' -f $raz, $Minimo) $false $raz) }
    $db = $Paleta['DarkBlue']
    # 7.3.3 — pseudoconsole sem o Windows Terminal declarado: o azul-marinho não chega ao terminal; fica o DarkBlue do esquema
    $ps = if ($Vt -and $Terminal) { ' (no {0} o azul-marinho não chega ao terminal: fica o DarkBlue do esquema; para o azul-marinho exato, abra pelo Windows Terminal ou pela janela elevada)' -f $Terminal } else { '' }
    return (& $res $true ('fundo DarkBlue (RGB {0},{1},{2}) com texto White, {3:N2}:1 na paleta efetiva{4}; as cores originais voltam ao sair do menu' -f $db[0], $db[1], $db[2], $raz, $ps) $false $raz)
}

function Get-SequenciaPaletaConsole {
    <#
      PURA (7.3.3): a ÚNICA sequência de escape do código — a cor 4 da paleta do terminal (azul do xterm = a
      cor DarkBlue do console): "OSC 4;4;rgb:RR/GG/BB ST" (-Rgb) e, com -Repor, "OSC 104;4 ST" (o terminal
      volta à cor do PRÓPRIO esquema, como no Windows Terminal; o console clássico ignora o 104 e fica com a
      cor -Rgb, que então deve ser a original). Só monta o texto: quem escreve é Set-CoresConsole, e só com o
      tema Azul decidido (VT, saída no console). RGB inválido => nenhuma cor.
    #>
    param([int[]]$Rgb = $null, [switch]$Repor)
    $e = [string][char]27; $s = ''
    if ($Rgb -and @($Rgb).Count -eq 3 -and @($Rgb | Where-Object { $_ -lt 0 -or $_ -gt 255 }).Count -eq 0) { $s = '{0}]4;4;rgb:{1:x2}/{2:x2}/{3:x2}{0}\' -f $e, $Rgb[0], $Rgb[1], $Rgb[2] }
    if ($Repor) { $s += '{0}]104;4{0}\' -f $e }
    return $s
}

function Read-PaletaConsole {
    <#
      EFEITO (LEITURA; 7.5): paleta EFETIVA do console clássico (conhost) via
      GetConsoleScreenBufferInfoEx — só leitura; nunca SetConsole*, nunca muda
      cor, fonte ou Registro. Windows Terminal/VS Code não expõem o esquema ao
      console (a API devolve a tabela interna do ConPTY): Paleta = $null.
      7.3.3 — também Vt (GetConsoleMode: ENABLE_VIRTUAL_TERMINAL_PROCESSING) e o
      Terminal ('Windows Terminal', o TERM_PROGRAM, 'pseudoconsole' pela classe
      PseudoConsoleWindow da janela, ou '' no console clássico), para o tema
      Azul pintar o azul-marinho. Console ilegível => $null.
    #>
    try {
        if (-not ('MW733.PaletaConsole' -as [type])) {
            Add-Type -ErrorAction Stop -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Text;
namespace MW733 { public static class PaletaConsole {
  [StructLayout(LayoutKind.Sequential)] public struct COORD { public short X; public short Y; }
  [StructLayout(LayoutKind.Sequential)] public struct SMALL_RECT { public short Left; public short Top; public short Right; public short Bottom; }
  [StructLayout(LayoutKind.Sequential)] public struct INFOEX { public int cbSize; public COORD dwSize; public COORD dwCursorPosition; public ushort wAttributes; public SMALL_RECT srWindow; public COORD dwMaximumWindowSize; public ushort wPopupAttributes; [MarshalAs(UnmanagedType.Bool)] public bool bFullscreenSupported; [MarshalAs(UnmanagedType.ByValArray, SizeConst = 16)] public uint[] ColorTable; }
  [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr GetStdHandle(int n);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool GetConsoleScreenBufferInfoEx(IntPtr h, ref INFOEX i);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool GetConsoleMode(IntPtr h, out uint m);
  [DllImport("kernel32.dll")] static extern IntPtr GetConsoleWindow();
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  public static uint[] Ler(out int atributos) { INFOEX i = new INFOEX(); i.cbSize = Marshal.SizeOf(typeof(INFOEX)); atributos = -1; if (!GetConsoleScreenBufferInfoEx(GetStdHandle(-11), ref i)) return null; atributos = i.wAttributes; return i.ColorTable; }
  public static bool Vt() { uint m; return GetConsoleMode(GetStdHandle(-11), out m) && ((m & 4) != 0); }
  public static string Classe() { IntPtr w = GetConsoleWindow(); if (w == IntPtr.Zero) return ""; StringBuilder s = new StringBuilder(256); GetClassName(w, s, 256); return s.ToString(); }
} }
'@
        }
        $at = 0
        $tab = [MW733.PaletaConsole]::Ler([ref]$at)
        if (-not $tab -or $tab.Count -ne 16 -or $at -lt 0) { return $null }
        $pal = @{}
        for ($i = 0; $i -lt 16; $i++) { $v = [uint32]$tab[$i]; $pal["$([ConsoleColor]$i)"] = @([int]($v -band 0xFF), [int](($v -shr 8) -band 0xFF), [int](($v -shr 16) -band 0xFF)) }
        $esquemaOculto = [bool]($env:WT_SESSION -or $env:TERM_PROGRAM)
        $term = if ($env:WT_SESSION) { 'Windows Terminal' } elseif ($env:TERM_PROGRAM) { "$env:TERM_PROGRAM" } elseif ([MW733.PaletaConsole]::Classe() -eq 'PseudoConsoleWindow') { 'pseudoconsole' } else { '' }
        return [pscustomobject]@{ Paleta = $(if ($esquemaOculto) { $null } else { $pal }); Fundo = $(if ($esquemaOculto) { '' } else { "$([ConsoleColor](($at -shr 4) -band 0xF))" })
                                  Origem = 'conhost (GetConsoleScreenBufferInfoEx, leitura)'; Vt = [MW733.PaletaConsole]::Vt(); Terminal = $term }
    } catch { return $null }
}

function Initialize-TemaCores {
    <#
      7.5 — mapa de cores da execução (na inicialização e ao trocar o tema em Configurações). NO_COLOR vence.
      7.3.2 — TemaCores=Azul (pedido do usuário: o fundo azul da referência, opcional): Enable-FundoAzul decide e,
      SÓ com contraste comprovado, pinta o fundo; o mapa é então o do Auto, validado contra o fundo EFETIVO (já azul).
      Qualquer outro tema devolve as cores originais se o azul estava aplicado (Restore-CoresConsole) e, como antes,
      não altera o terminal. A decisão fica no mapa (propriedade FundoAzul) para a tela de Configurações e o log.
      7.3.3 — Azul é o padrão; com o azul-marinho pintado por VT num terminal de esquema ilegível (Windows
      Terminal), o mapa é validado contra a paleta Campbell (padrão do terminal) com a cor DarkBlue = o azul pintado.
    #>
    $pedido = if ($Script:Config -and $Script:Config.TemaCores) { "$($Script:Config.TemaCores)" } else { 'Auto' }
    $modo = $pedido
    if ($env:NO_COLOR) { $modo = 'SemCores' }
    $fa = $null
    if ($pedido -eq 'Azul') {
        $fa = Enable-FundoAzul                 # decide sozinho (tela, NO_COLOR, saída, paleta) e só pinta comprovado
        if ($modo -eq 'Azul') { $modo = 'Auto' }
    }
    if (-not ($fa -and $fa.Aplicar)) { $null = Restore-CoresConsole }   # sem azul aplicado: nada a devolver, nada é tocado
    $p = $null
    if ($modo -ne 'SemCores' -and -not $Silencioso) { $p = Read-PaletaConsole }
    $pal = if ($p) { $p.Paleta } else { $null }; $fun = if ($p) { "$($p.Fundo)" } else { '' }; $assumida = $false
    if ($modo -eq 'Auto' -and -not $pal -and $fa -and $fa.Aplicar -and "$($fa.Metodo)" -eq 'Paleta' -and $fa.RgbFundo) {
        $pal = @{}; foreach ($k in @($Script:PaletasConhecidas['Campbell'].Cores.Keys)) { $pal[$k] = @($Script:PaletasConhecidas['Campbell'].Cores[$k]) }
        $pal['DarkBlue'] = @($fa.RgbFundo); $fun = 'DarkBlue'; $assumida = $true
    }
    $Script:Estado.TemaCores = Get-MapaCores -Modo $modo -Paleta $pal -Fundo $fun
    if ($assumida) { $Script:Estado.TemaCores.Motivo = 'esquema do terminal não legível: cores validadas (>= 4,5:1) contra a paleta Campbell, padrão do terminal, com o fundo azul-marinho pintado' }
    if ($fa) { $Script:Estado.TemaCores | Add-Member -NotePropertyName FundoAzul -NotePropertyValue $fa -Force }
    $Script:Estado.TelaAscii = [bool](Test-TelaAscii)   # 7.8 — recurso ASCII dos símbolos da tela
    Write-Log ('Cores da tela: {0} — {1}{2}{3}' -f $Script:Estado.TemaCores.Efetivo, $Script:Estado.TemaCores.Motivo,
               $(if ($fa) { ' | fundo azul: {0}' -f $(if ($fa.Aplicar) { 'APLICADO — ' + $fa.Motivo } else { 'não aplicado — ' + $fa.Motivo }) } else { '' }),
               $(if ($Script:Estado.TelaAscii) { ' | símbolos em ASCII' } else { '' })) 'DETAL' -SemConsole
}
