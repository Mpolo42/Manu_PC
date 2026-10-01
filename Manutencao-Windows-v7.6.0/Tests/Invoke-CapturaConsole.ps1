#Requires -Version 5.1
<#
.SYNOPSIS
    Gera as transcrições da tela principal a partir do CONSOLE REAL (conhost),
    com os cenários fictícios, nas larguras e alturas do contrato do console.

.DESCRIPTION
    Para cada tamanho, abre uma janela conhost.exe com o Windows PowerShell
    (ou o PowerShell 7), executa Tests\Show-FixturasPainel.ps1 -Capturar e
    espera terminar. Cada captura lê o buffer do console (caractere + cor do
    texto + cor de fundo por célula) e grava <cenário>-<L>x<A>.txt; ao final,
    galeria.html reúne os fragmentos coloridos e contraste-temas.json reúne a
    menor razão de contraste medida em cada captura (paleta lida do console).
    Nada é consultado nem alterado no Windows: o script principal roda sob a
    sandbox de Tests\Harness.ps1 com dados fictícios. Os temas são emulados só
    na janela de captura (paleta e cores daquela janela), sem Registro.

    rc3 — conjunto padrão:
      * todos os cenários em 80x24, 80x30, 100x30 e 120x30 (como na rc2);
      * cenários selecionados nas larguras 30, 39, 40, 79 e 99 e nas alturas
        reduzidas 80x20 (encaixe exato observado) e 80x15 (aviso de altura);
      * redimensionamento real 120x40 -> 80x24 -> 30x15 -> 100x30;
      * temas emulados (Claro, LegadoVGA, AltoContrasteEmulado) em 100x30.

.EXAMPLE
    .\Invoke-CapturaConsole.ps1
    .\Invoke-CapturaConsole.ps1 -Motor pwsh -Tamanhos 100x30 -TamanhosExtras @() -Temas @() -Sequencia @()
#>
param(
    [string]$SaidaDir = (Join-Path $PSScriptRoot 'Transcricoes'),
    [string[]]$Tamanhos = @('80x30', '100x30', '120x30', '80x24'),
    [string[]]$TamanhosExtras = @('30x40', '39x40', '40x30', '79x30', '99x30', '80x20', '80x15'),
    [string[]]$FixturasExtras = @('TodosConformes', 'AcessoNegado', 'FalhaAtualizacao', 'CacheAntigo', 'ExecucaoOutraConta', 'IdentidadeLonga'),
    [string[]]$Temas = @('Claro', 'LegadoVGA', 'AltoContrasteEmulado'),
    [string[]]$FixturasTema = @('TodosConformes', 'AcessoNegado', 'FalhaAtualizacao', 'CacheAntigo', 'ExecucaoOutraConta'),
    [string[]]$Sequencia = @('120x40', '80x24', '30x15', '100x30'),
    [ValidateSet('powershell', 'pwsh')][string]$Motor = 'powershell',
    [string[]]$FixturasImagem = @('TodosConformes', 'AcessoNegado', 'ExecucaoOutraConta', 'IdentidadeLonga'),
    [string[]]$FixturasDetalhes = @('TodosConformes', 'FalhaAtualizacao', 'AposOpcao12')
)
foreach ($n in 'Tamanhos', 'TamanhosExtras', 'FixturasExtras', 'Temas', 'FixturasTema', 'Sequencia', 'FixturasImagem', 'FixturasDetalhes') {
    Set-Variable -Name $n -Value @((Get-Variable -Name $n -ValueOnly) | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
}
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

function Invoke-Janela { param([string]$Argumentos)
    $linha = '"{0}" -NoProfile -ExecutionPolicy Bypass -File "{1}" {2}' -f $exe, $fix, $Argumentos
    $p = Start-Process -FilePath $conhost -ArgumentList $linha -PassThru -WindowStyle Normal
    if (-not $p.WaitForExit(300000)) { throw "captura não terminou em 5 min: $Argumentos" }
}
foreach ($t in $Tamanhos) {
    $w, $h = $t -split 'x'
    Write-Host ("--> {0}: todos os cenários" -f $t) -ForegroundColor Cyan
    Invoke-Janela ('-Largura {0} -Altura {1} -Capturar -SaidaDir "{2}"' -f $w, $h, $SaidaDir)
    if ($FixturasImagem.Count -and $t -ne '80x24') {
        Invoke-Janela ('-Largura {0} -Altura {1} -Capturar -Imagem -Fixturas {2} -SaidaDir "{3}"' -f $w, $h, ($FixturasImagem -join ','), $imgDir)
    }
}
foreach ($t in $TamanhosExtras) {
    $w, $h = $t -split 'x'
    Write-Host ("--> {0}: {1}" -f $t, ($FixturasExtras -join ', ')) -ForegroundColor Cyan
    Invoke-Janela ('-Largura {0} -Altura {1} -Capturar -Fixturas {2} -SaidaDir "{3}"' -f $w, $h, ($FixturasExtras -join ','), $SaidaDir)
}
if ($Sequencia.Count) {
    Write-Host ("--> redimensionamento real: {0}" -f ($Sequencia -join ' -> ')) -ForegroundColor Cyan
    Invoke-Janela ('-Capturar -Sequencia {0} -Fixturas AcessoNegado -SaidaDir "{1}"' -f ($Sequencia -join ','), $SaidaDir)
}
foreach ($tema in $Temas) {
    Write-Host ("--> tema emulado {0} (100x30): {1}" -f $tema, ($FixturasTema -join ', ')) -ForegroundColor Cyan
    Invoke-Janela ('-Largura 100 -Altura 30 -Capturar -Tema {0} -Fixturas {1} -SaidaDir "{2}"' -f $tema, ($FixturasTema -join ','), $SaidaDir)
    if ($FixturasImagem.Count) { Invoke-Janela ('-Largura 100 -Altura 30 -Capturar -Imagem -Tema {0} -Fixturas {1} -SaidaDir "{2}"' -f $tema, $FixturasImagem[0], $imgDir) }
}
if ($FixturasDetalhes.Count) {
    Write-Host '--> detalhes da opção 7 (100x48)' -ForegroundColor Cyan
    Invoke-Janela ('-Largura 100 -Altura 48 -Capturar -Detalhes -Fixturas {0} -SaidaDir "{1}"' -f ($FixturasDetalhes -join ','), $SaidaDir)
}

# Galeria: fragmentos coloridos lidos do buffer, na ordem cenário -> tamanho
$frags = @(Get-ChildItem -LiteralPath $SaidaDir -Filter '*.frag.html' | Sort-Object Name)
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>Tela principal — capturas do console</title>')
[void]$sb.AppendLine('<style>body{background:#1b1b1b;color:#ddd;font-family:Segoe UI,Arial,sans-serif;margin:16px}h2{font-size:15px;margin:22px 0 6px;color:#61D6D6}pre{font-family:Consolas,"Cascadia Mono",monospace;font-size:13px;line-height:1.25;padding:8px;display:inline-block;margin:0;border:1px solid #333;overflow-x:auto;max-width:100%}p{max-width:900px}</style></head><body>')
[void]$sb.AppendLine(('<h1 style="font-size:18px">Manutenção Windows v{0} — tela principal no console (dados FICTÍCIOS)</h1>' -f [Net.WebUtility]::HtmlEncode($versao)))
[void]$sb.AppendLine(('<p>Cada bloco é o conteúdo do BUFFER do console conhost ({0}) lido célula a célula (caractere, cor do texto e cor de fundo) depois que a tela foi desenhada pelo código real (Show-TelaPrincipal), com a janela redimensionada para o tamanho indicado e a paleta lida do próprio console. Temas "claro", "legadovga" e "altocontrasteemulado" são emulações feitas só na janela de captura — não são o modo Alto Contraste do Windows nem o console herdado. Nenhum dado é do computador que gerou as capturas.</p>' -f [Net.WebUtility]::HtmlEncode($Motor)))
foreach ($f in $frags) {
    $nome = $f.Name -replace '\.frag\.html$', ''
    $conteudo = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)
    $fundo = '#0C0C0C'; if ($conteudo -match '^<!--fundo:(#[0-9A-Fa-f]{6})-->') { $fundo = $Matches[1]; $conteudo = $conteudo.Substring($Matches[0].Length) }
    [void]$sb.AppendLine(('<h2>{0}</h2><pre style="background:{1}">{2}</pre>' -f [Net.WebUtility]::HtmlEncode($nome), $fundo, $conteudo))
}
[void]$sb.AppendLine('</body></html>')
[IO.File]::WriteAllText((Join-Path $SaidaDir 'galeria.html'), $sb.ToString(), (New-Object Text.UTF8Encoding($false)))

# Contraste: uma entrada por captura (menor razão e pares abaixo de 4,5:1 e 3:1)
$contr = @(Get-ChildItem -LiteralPath $SaidaDir -Filter '*.contraste.json' | Sort-Object Name | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json })
$resumo = [pscustomobject]@{ Versao = $versao; Motor = $Motor; DataUtc = (Get-Date).ToUniversalTime().ToString('o'); ScriptSha256 = (Get-HashCodigo -Caminho $principal)
    Observacao = 'Razão de contraste WCAG 2.x calculada com a paleta LIDA do console de captura, sobre as células com caractere visível. Temas emulados só na janela de captura.'
    Capturas = @($contr | ForEach-Object { [pscustomobject]@{ Captura = $_.Captura; Tema = $_.Tema; MenorRazao = $_.MenorRazao; ParesAbaixoDe3 = @($_.ParesAbaixoDe3); ParesAbaixoDe45 = @($_.ParesAbaixoDe45) } }) }
[IO.File]::WriteAllText((Join-Path $SaidaDir 'contraste-temas.json'), ($resumo | ConvertTo-Json -Depth 6), (New-Object Text.UTF8Encoding($false)))

$frags | Remove-Item -Force
Get-ChildItem -LiteralPath $SaidaDir -Filter '*.contraste.json' | Remove-Item -Force
Get-ChildItem -LiteralPath $imgDir -Filter '*.frag.html' | Remove-Item -Force
Get-ChildItem -LiteralPath $imgDir -Filter '*.contraste.json' | Remove-Item -Force
Get-ChildItem -LiteralPath $imgDir -Filter '*.txt' | Remove-Item -Force
Write-Host ("Capturas: {0} transcrição(ões), {1} imagem(ns), galeria.html, contraste-temas.json" -f @(Get-ChildItem -LiteralPath $SaidaDir -Filter '*.txt').Count, @(Get-ChildItem -LiteralPath $imgDir -Filter '*.png').Count) -ForegroundColor Green
