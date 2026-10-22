#Requires -Version 5.1
<#
.SYNOPSIS
    7.6 — instala o hook de pre-commit do projeto num repositório git. Só roda
    quando VOCÊ o executa; nada é instalado automaticamente.

.DESCRIPTION
    -Modo Copiar (padrão): grava <pasta de hooks do repositório>\pre-commit a
      partir de Tools\Hooks\pre-commit, com o caminho do projeto dentro do
      repositório preenchido (quebras de linha LF, exigidas pelo sh do Git).
    -Modo HooksPath: configura core.hooksPath do repositório para
      <projeto>/Tools/Hooks (altera a configuração LOCAL do repositório; os
      demais hooks do repositório passam a vir dessa pasta).
    Um pre-commit existente que não seja deste projeto, ou um core.hooksPath já
    configurado para outra pasta, NÃO é substituído sem -Forcar.
    Desfazer: apague o arquivo pre-commit gravado, ou
    "git config --unset core.hooksPath".

.EXAMPLE
    .\Tools\Install-GitHooks.ps1
    .\Tools\Install-GitHooks.ps1 -Modo HooksPath
#>
param([ValidateSet('Copiar', 'HooksPath')][string]$Modo = 'Copiar', [switch]$Forcar)
$ErrorActionPreference = 'Stop'
$raizProjeto = Split-Path -Parent $PSScriptRoot
$marca = 'Manutencao Windows Unificada - pre-commit'
$top = @(& git -C $raizProjeto rev-parse --show-toplevel 2>&1)
if ($LASTEXITCODE -ne 0) { Write-Host ('A pasta do projeto não está num repositório git: {0}' -f $raizProjeto) -ForegroundColor Red; exit 1 }
$rr = [IO.Path]::GetFullPath(("$($top[0])" -replace '/', '\')).TrimEnd('\'); $rp = [IO.Path]::GetFullPath($raizProjeto).TrimEnd('\')
$rel = if ($rp -ieq $rr) { '' } else { $rp.Substring($rr.Length + 1) -replace '\\', '/' }
$modelo = Join-Path $PSScriptRoot 'Hooks\pre-commit'
if ($Modo -eq 'HooksPath') {
    $atual = "$(& git -C $rr config --local --get core.hooksPath 2>$null)"
    $novo = if ($rel) { "$rel/Tools/Hooks" } else { 'Tools/Hooks' }
    if ($atual -and $atual -ne $novo -and -not $Forcar) { Write-Host ('core.hooksPath já aponta para "{0}". Use -Forcar para trocar por "{1}".' -f $atual, $novo) -ForegroundColor Yellow; exit 1 }
    & git -C $rr config --local core.hooksPath $novo
    if ($LASTEXITCODE -ne 0) { Write-Host 'Falha ao configurar core.hooksPath.' -ForegroundColor Red; exit 1 }
    Write-Host ('core.hooksPath = {0} (desfazer: git config --unset core.hooksPath)' -f $novo) -ForegroundColor Green
    exit 0
}
$dirHooks = "$(& git -C $rr rev-parse --git-path hooks 2>$null)"
if (-not [IO.Path]::IsPathRooted($dirHooks)) { $dirHooks = Join-Path $rr ($dirHooks -replace '/', '\') }
New-Item -ItemType Directory -Path $dirHooks -Force | Out-Null
$destino = Join-Path $dirHooks 'pre-commit'
if ((Test-Path -LiteralPath $destino) -and -not $Forcar) {
    $existente = [IO.File]::ReadAllText($destino)
    if ($existente -notmatch [regex]::Escape($marca)) { Write-Host ('Já existe um pre-commit que NÃO é deste projeto: {0}. Use -Forcar para substituí-lo.' -f $destino) -ForegroundColor Yellow; exit 1 }
}
$texto = [IO.File]::ReadAllText($modelo) -replace "`r`n", "`n"
$texto = $texto.Replace('PROJETO_REL=""', ('PROJETO_REL="{0}"' -f $rel))
[IO.File]::WriteAllText($destino, $texto, (New-Object Text.UTF8Encoding($false)))
Write-Host ('Hook instalado: {0} (projeto: "{1}"). Desfazer: apague o arquivo.' -f $destino, $(if ($rel) { $rel } else { '.' })) -ForegroundColor Green
exit 0