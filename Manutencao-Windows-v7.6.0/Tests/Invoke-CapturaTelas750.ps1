#Requires -Version 5.1
<#
.SYNOPSIS
    Capturas da 7.5.0 no CONSOLE REAL (conhost): tela principal com o resumo
    das políticas, submenu da opção 5, tabela de candidatos (seleção) e plano
    de exclusão, nos modos de cor do produto (Auto/Claro/Escuro/Sem cores).

.DESCRIPTION
    Mesmo método das capturas anteriores (Tests\Invoke-CapturaConsole.ps1):
    cada janela conhost roda Tests\Show-FixturasPainel.ps1 -Capturar sob a
    sandbox de Tests\Harness.ps1 com dados FICTÍCIOS, e o BUFFER do console é
    lido célula a célula (caractere, cor do texto, cor do fundo). Temas
    "claro" etc. são emulados só na janela de captura; nada é gravado no
    Registro nem nas configurações do Windows/terminal.
    Conjunto:
      * tela principal, todos os cenários, 80x25 / 100x30 / 120x40 (Auto);
      * fundo claro emulado (paleta Campbell + fundo branco, 100x30):
        adaptador ANTERIOR (sem mapa, como a rc8) x Auto x Claro — a
        diferença de contraste fica em contraste-temas.json;
      * modo Escuro, NO_COLOR, redimensionamento real 120x40 -> 80x25 -> 100x30;
      * telas novas (políticas, seleção p1/p2, plano p1/p2), habilitadas e
        não, em 80x25 / 100x30 / 120x40 e no fundo claro emulado;
      * imagens PNG (PrintWindow) de uma seleção.
    Windows Terminal (se instalado; janela NOVA com esquema só nesta invocação):
    One Half Light com o adaptador anterior (a rc8), Auto, Claro e NO_COLOR;
    Campbell com Auto e Escuro. No WT o buffer lido é o do ConPTY (paleta do
    console, não a do esquema): a aparência real está nas imagens PNG.

.EXAMPLE
    .\Invoke-CapturaTelas750.ps1
#>
param(
    [string]$SaidaDir = (Join-Path $PSScriptRoot 'Transcricoes\v7.5.0'),
    [string[]]$Tamanhos = @('80x25', '100x30', '120x40'),
    [ValidateSet('powershell', 'pwsh')][string]$Motor = 'powershell',
    [switch]$SemGaleria,
    [switch]$SemConhost,
    [switch]$SemWindowsTerminal
)
$ErrorActionPreference = 'Stop'
$conhost = Join-Path $env:SystemRoot 'System32\conhost.exe'
$exe = if ($Motor -eq 'pwsh') { (Get-Command pwsh -ErrorAction Stop).Source } else { Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' }
$fix = Join-Path $PSScriptRoot 'Show-FixturasPainel.ps1'
$principal = Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'
$tk = $null; $er = $null
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'Tools\CodigoFonte.ps1')   # 7.6 — código = entrada + módulo
$ast = Get-AstCodigo -Caminho $principal
$versao = ($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -eq '$Script:Versao' } | Select-Object -First 1).Right.Extent.Text.Trim("'", '"')
New-Item -ItemType Directory -Path $SaidaDir -Force | Out-Null
$imgDir = Join-Path $SaidaDir 'imagens'; New-Item -ItemType Directory -Path $imgDir -Force | Out-Null
$Script:Registro = New-Object System.Collections.ArrayList

function Invoke-Janela { param([string]$Rotulo, [string]$Argumentos)
    Write-Host ("--> {0}" -f $Rotulo) -ForegroundColor Cyan
    [void]$Script:Registro.Add([pscustomobject]@{ Rotulo = $Rotulo; Argumentos = $Argumentos })
    $linha = '"{0}" -NoProfile -ExecutionPolicy Bypass -File "{1}" {2}' -f $exe, $fix, $Argumentos
    $p = Start-Process -FilePath $conhost -ArgumentList $linha -PassThru -WindowStyle Normal
    if (-not $p.WaitForExit(300000)) { throw "captura não terminou em 5 min: $Argumentos" }
}

if (-not $SemConhost) {
foreach ($t in $Tamanhos) {
    $w, $h = $t -split 'x'
    Invoke-Janela "tela principal $t (Auto): todos os cenários" ('-Largura {0} -Altura {1} -Capturar -TemaCores Auto -SaidaDir "{2}"' -f $w, $h, $SaidaDir)
    foreach ($tela in 'Politicas', 'Selecao', 'Plano') {
        Invoke-Janela "$tela $t (Auto), habilitadas" ('-Largura {0} -Altura {1} -Capturar -Tela {2} -PoliticasHabilitadas -TemaCores Auto -Fixturas TodosConformes -SaidaDir "{3}"' -f $w, $h, $tela, $SaidaDir)
    }
    Invoke-Janela "Politicas $t (Auto), padrão (bloqueadas)" ('-Largura {0} -Altura {1} -Capturar -Tela Politicas -TemaCores Auto -Fixturas TodosConformes -SaidaDir "{2}"' -f $w, $h, $SaidaDir)
}
foreach ($tela in 'Selecao', 'Plano') {
    Invoke-Janela "$tela 80x25 página 2 (Auto), habilitadas" ('-Largura 80 -Altura 25 -Capturar -Tela {0} -Pagina 2 -PoliticasHabilitadas -TemaCores Auto -Fixturas TodosConformes -SaidaDir "{1}"' -f $tela, $SaidaDir)
}
# fundo claro emulado: adaptador anterior (sem mapa) x Auto (paleta lida) x Claro
Invoke-Janela 'fundo claro 100x30: adaptador anterior (sem mapa)' ('-Largura 100 -Altura 30 -Capturar -Tema Claro -Fixturas TodosConformes,AcessoNegado -SaidaDir "{0}"' -f $SaidaDir)
Invoke-Janela 'fundo claro 100x30: Auto' ('-Largura 100 -Altura 30 -Capturar -Tema Claro -TemaCores Auto -Fixturas TodosConformes,AcessoNegado -SaidaDir "{0}"' -f $SaidaDir)
Invoke-Janela 'fundo claro 100x30: Claro' ('-Largura 100 -Altura 30 -Capturar -Tema Claro -TemaCores Claro -Fixturas TodosConformes,AcessoNegado -SaidaDir "{0}"' -f $SaidaDir)
foreach ($tela in 'Politicas', 'Selecao', 'Plano') {
    Invoke-Janela "$tela fundo claro 100x30: adaptador anterior" ('-Largura 100 -Altura 30 -Capturar -Tema Claro -Tela {0} -PoliticasHabilitadas -Fixturas TodosConformes -SaidaDir "{1}"' -f $tela, $SaidaDir)
    Invoke-Janela "$tela fundo claro 100x30: Auto" ('-Largura 100 -Altura 30 -Capturar -Tema Claro -Tela {0} -PoliticasHabilitadas -TemaCores Auto -Fixturas TodosConformes -SaidaDir "{1}"' -f $tela, $SaidaDir)
}
Invoke-Janela 'modo Escuro 100x30' ('-Largura 100 -Altura 30 -Capturar -TemaCores Escuro -Fixturas TodosConformes,AcessoNegado -SaidaDir "{0}"' -f $SaidaDir)
Invoke-Janela 'NO_COLOR 100x30' ('-Largura 100 -Altura 30 -Capturar -SemCor -TemaCores Auto -Fixturas TodosConformes,AcessoNegado -SaidaDir "{0}"' -f $SaidaDir)
Invoke-Janela 'NO_COLOR 100x30: seleção' ('-Largura 100 -Altura 30 -Capturar -SemCor -Tela Selecao -PoliticasHabilitadas -TemaCores Auto -Fixturas TodosConformes -SaidaDir "{0}"' -f $SaidaDir)
Invoke-Janela 'redimensionamento real 120x40 -> 80x25 -> 100x30' ('-Capturar -Sequencia 120x40,80x25,100x30 -TemaCores Auto -Fixturas AcessoNegado,IdentidadeLonga -SaidaDir "{0}"' -f $SaidaDir)
Invoke-Janela 'redimensionamento real da seleção 120x40 -> 80x25' ('-Capturar -Sequencia 120x40,80x25 -Tela Selecao -PoliticasHabilitadas -TemaCores Auto -Fixturas TodosConformes -SaidaDir "{0}"' -f $SaidaDir)
# imagens (PrintWindow): o texto já está nas transcrições; as imagens mostram a aparência real
Invoke-Janela 'imagens 100x30 (Auto)' ('-Largura 100 -Altura 30 -Capturar -Imagem -TemaCores Auto -Fixturas TodosConformes,AcessoNegado -SaidaDir "{0}"' -f $imgDir)
Invoke-Janela 'imagens 100x30 fundo claro (anterior x Auto)' ('-Largura 100 -Altura 30 -Capturar -Imagem -Tema Claro -Fixturas AcessoNegado -SaidaDir "{0}"' -f $imgDir)
Invoke-Janela 'imagens 100x30 fundo claro (Auto)' ('-Largura 100 -Altura 30 -Capturar -Imagem -Tema Claro -TemaCores Auto -Fixturas AcessoNegado -SaidaDir "{0}"' -f $imgDir)
foreach ($tela in 'Politicas', 'Selecao', 'Plano') {
    Invoke-Janela "imagem $tela 100x30 (Auto)" ('-Largura 100 -Altura 30 -Capturar -Imagem -Tela {0} -PoliticasHabilitadas -TemaCores Auto -Fixturas TodosConformes -SaidaDir "{1}"' -f $tela, $imgDir)
}
}

# Windows Terminal: One Half Light (o caso do defeito de contraste da rc8) e Campbell
if (-not $SemWindowsTerminal) {
    if (Get-Command wt.exe -ErrorAction SilentlyContinue) {
        $wtScript = Join-Path $PSScriptRoot 'Invoke-CapturaWindowsTerminal.ps1'
        $casosWt = @(
            @{ Esquema = 'One Half Light'; Rotulo = 'wt-onehalflight-anterior'; Extras = @(); Fixturas = 'TodosConformes,AcessoNegado' },
            @{ Esquema = 'One Half Light'; Rotulo = 'wt-onehalflight-coresauto'; Extras = @('-TemaCores', 'Auto'); Fixturas = 'TodosConformes,AcessoNegado' },
            @{ Esquema = 'One Half Light'; Rotulo = 'wt-onehalflight-coresclaro'; Extras = @('-TemaCores', 'Claro'); Fixturas = 'TodosConformes,AcessoNegado' },
            @{ Esquema = 'One Half Light'; Rotulo = 'wt-onehalflight-selecao-anterior'; Extras = @('-Tela', 'Selecao', '-PoliticasHabilitadas'); Fixturas = 'TodosConformes' },
            @{ Esquema = 'One Half Light'; Rotulo = 'wt-onehalflight-selecao-coresclaro'; Extras = @('-Tela', 'Selecao', '-PoliticasHabilitadas', '-TemaCores', 'Claro'); Fixturas = 'TodosConformes' },
            @{ Esquema = 'One Half Light'; Rotulo = 'wt-onehalflight-semcor'; Extras = @('-TemaCores', 'Auto'); Fixturas = 'TodosConformes'; SemCor = $true },
            @{ Esquema = 'Campbell'; Rotulo = 'wt-campbell-coresauto'; Extras = @('-TemaCores', 'Auto'); Fixturas = 'TodosConformes' },
            @{ Esquema = 'Campbell'; Rotulo = 'wt-campbell-coresescuro'; Extras = @('-TemaCores', 'Escuro'); Fixturas = 'TodosConformes,AcessoNegado' })
        foreach ($c in $casosWt) {
            Write-Host ("--> Windows Terminal '{0}': {1}" -f $c.Esquema, $c.Rotulo) -ForegroundColor Cyan
            [void]$Script:Registro.Add([pscustomobject]@{ Rotulo = $c.Rotulo; Argumentos = ('WT {0} {1}' -f $c.Esquema, (@($c.Extras) -join ' ')) })
            $aWt = @{ SaidaDir = $SaidaDir; Fixturas = $c.Fixturas; Tamanho = '100,30'; Esquema = $c.Esquema; Rotulo = $c.Rotulo; Extras = @($c.Extras) }
            if ($c.SemCor) { $aWt.SemCor = $true }
            & $wtScript @aWt
        }
    } else { Write-Host 'Windows Terminal (wt.exe) não encontrado: capturas do WT NÃO EXECUTADAS.' -ForegroundColor Yellow }
}

if (-not $SemGaleria) {
    $frags = @(Get-ChildItem -LiteralPath $SaidaDir -Filter '*.frag.html' | Sort-Object Name)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>Manutenção Windows 7.5 — capturas do console</title>')
    [void]$sb.AppendLine('<style>body{background:#1b1b1b;color:#ddd;font-family:Segoe UI,Arial,sans-serif;margin:16px}h2{font-size:15px;margin:22px 0 6px;color:#61D6D6}pre{font-family:Consolas,"Cascadia Mono",monospace;font-size:13px;line-height:1.25;padding:8px;display:inline-block;margin:0;border:1px solid #333;overflow-x:auto;max-width:100%}p{max-width:900px}</style></head><body>')
    [void]$sb.AppendLine(('<h1 style="font-size:18px">Manutenção Windows v{0} — telas no console (dados FICTÍCIOS)</h1>' -f [Net.WebUtility]::HtmlEncode($versao)))
    [void]$sb.AppendLine(('<p>Cada bloco é o BUFFER do console conhost ({0}) lido célula a célula depois que a tela foi desenhada pelo código real, com a janela no tamanho indicado e a paleta lida do próprio console. Sufixos: "-cores&lt;modo&gt;" = modo de cores do produto (TemaCores); sem sufixo de cores = adaptador anterior (sem mapa validado, como a rc8); "-claro" = fundo claro emulado só na janela de captura; "-semcor" = NO_COLOR; "-habilitadas" = regras ligadas só na configuração fictícia. Nenhum dado é do computador que gerou as capturas.</p>' -f [Net.WebUtility]::HtmlEncode($Motor)))
    foreach ($f in $frags) {
        $nome = $f.Name -replace '\.frag\.html$', ''
        $conteudo = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)
        $fundo = '#0C0C0C'; if ($conteudo -match '^<!--fundo:(#[0-9A-Fa-f]{6})-->') { $fundo = $Matches[1]; $conteudo = $conteudo.Substring($Matches[0].Length) }
        [void]$sb.AppendLine(('<h2>{0}</h2><pre style="background:{1}">{2}</pre>' -f [Net.WebUtility]::HtmlEncode($nome), $fundo, $conteudo))
    }
    [void]$sb.AppendLine('</body></html>')
    [IO.File]::WriteAllText((Join-Path $SaidaDir 'galeria.html'), $sb.ToString(), (New-Object Text.UTF8Encoding($false)))
    $contr = @(Get-ChildItem -LiteralPath $SaidaDir -Filter '*.contraste.json' | Sort-Object Name | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json })
    $resumo = [pscustomobject]@{ Versao = $versao; Motor = $Motor; DataUtc = (Get-Date).ToUniversalTime().ToString('o'); ScriptSha256 = (Get-HashCodigo -Caminho $principal)
        Observacao = 'Razão de contraste WCAG 2.x calculada com a paleta LIDA do console de captura, sobre as células com caractere visível. Temas emulados só na janela de captura.'
        Execucoes = @($Script:Registro)
        Capturas = @($contr | ForEach-Object { [pscustomobject]@{ Captura = $_.Captura; Tema = $_.Tema; MenorRazao = $_.MenorRazao; ParesAbaixoDe3 = @($_.ParesAbaixoDe3); ParesAbaixoDe45 = @($_.ParesAbaixoDe45) } }) }
    [IO.File]::WriteAllText((Join-Path $SaidaDir 'contraste-temas.json'), ($resumo | ConvertTo-Json -Depth 6), (New-Object Text.UTF8Encoding($false)))
    $frags | Remove-Item -Force
    Get-ChildItem -LiteralPath $SaidaDir -Filter '*.contraste.json' | Where-Object { $_.Name -ne 'contraste-temas.json' } | Remove-Item -Force
    foreach ($pad in '*.frag.html', '*.contraste.json', '*.txt') { Get-ChildItem -LiteralPath $imgDir -Filter $pad | Remove-Item -Force }
}
Write-Host ("Capturas: {0} transcrição(ões), {1} imagem(ns)" -f @(Get-ChildItem -LiteralPath $SaidaDir -Filter '*.txt').Count, @(Get-ChildItem -LiteralPath $imgDir -Filter '*.png').Count) -ForegroundColor Green
