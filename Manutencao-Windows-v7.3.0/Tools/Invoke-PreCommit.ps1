#Requires -Version 5.1
<#
.SYNOPSIS
    7.6 — verificação de pre-commit do projeto: valida o conteúdo STAGED e
    bloqueia o commit (código 1) se o pacote reprovar ou o contrato quebrar.

.DESCRIPTION
    Chamado pelo hook Tools\Hooks\pre-commit (instalado por
    Tools\Install-GitHooks.ps1 — nada é instalado automaticamente).
      1. Só age quando o commit tem arquivos DESTE projeto (a pasta acima de
         Tools); commits de outros arquivos do repositório passam direto.
      2. Extrai do ÍNDICE do git (git checkout-index) a versão STAGED do projeto
         para uma pasta temporária: a cópia de trabalho não staged não mascara
         nem bloqueia o resultado.
      3. Tools\Test-Pacote.ps1 (estrutura: parser 5.1/7, encoding, versão,
         importação, módulo, configuração, baseline, pureza, pontos de mutação)
         na cópia staged — cerca de 1 minuto. O gate completo (suítes) continua
         sendo o do New-Pacote.
      4. Tools\Compare-Contrato.ps1 -FalharEmQuebra: versão staged x versão do
         último commit (HEAD, via git archive). Sem HEAD ou sem o projeto no
         HEAD (primeiro commit): comparação pulada com aviso.
    Quebra intencional (nova versão maior): defina MW_PERMITIR_QUEBRA_CONTRATO=1
    — a quebra é mostrada e não bloqueia (erro de sintaxe NUNCA é liberado).
    "git commit --no-verify" pula qualquer
    hook: repita a verificação no CI do repositório publicado.
    Nada é alterado no repositório: só leitura do git e pastas temporárias
    próprias (mwhook_*), removidas no fim.

.PARAMETER SemTestePacote
    Pula o passo 3 (uso nos testes da própria ferramenta).
#>
param([switch]$SemTestePacote)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
$OutputEncoding = New-Object Text.UTF8Encoding($false)
$raizProjeto = Split-Path -Parent $PSScriptRoot
function Write-Hook { param([string]$Texto, [string]$Cor = 'Gray') Write-Host ('[pre-commit] {0}' -f $Texto) -ForegroundColor $Cor }
$Script:DirGit = $raizProjeto   # depois de achar a raiz, todos os comandos rodam NELA (ls-files é relativo à pasta atual)
function Invoke-Git { param([string[]]$Argumentos) $o = @(& git -C $Script:DirGit -c core.quotepath=off @Argumentos 2>&1); if ($LASTEXITCODE -ne 0) { throw ("git {0}: {1}" -f ($Argumentos -join ' '), (($o | Select-Object -Last 3) -join ' | ')) }; return @($o | ForEach-Object { "$_" }) }

$raizRepo = @(Invoke-Git @('rev-parse', '--show-toplevel'))[0] -replace '/', '\'   # @(): um só item não pode virar texto (senão [0] é o 1º caractere)
$rel = ''
$rp = [IO.Path]::GetFullPath($raizProjeto).TrimEnd('\'); $rr = [IO.Path]::GetFullPath($raizRepo).TrimEnd('\'); $Script:DirGit = $rr
if ($rp -ine $rr) {
    if (-not $rp.StartsWith($rr + '\', [StringComparison]::OrdinalIgnoreCase)) { Write-Hook "projeto fora do repositório ($rp)" 'Red'; exit 1 }
    $rel = $rp.Substring($rr.Length + 1) -replace '\\', '/'
}
$filtro = if ($rel) { "$rel/" } else { '' }
$staged = @(Invoke-Git @('diff', '--cached', '--name-only', '--diff-filter=ACMRD') | Where-Object { $_ -and (-not $filtro -or $_.StartsWith($filtro, [StringComparison]::OrdinalIgnoreCase)) })
if ($staged.Count -eq 0) { Write-Hook 'nenhum arquivo deste projeto no commit — nada a verificar.'; exit 0 }
Write-Hook ('{0} arquivo(s) do projeto no commit; validando a versão STAGED.' -f $staged.Count) 'Cyan'

$tmpRaiz = [IO.Path]::GetTempPath()
$tmp = Join-Path $tmpRaiz ('mwhook_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$falhas = New-Object System.Collections.ArrayList
try {
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    $snap = Join-Path $tmp 'staged'; New-Item -ItemType Directory -Path $snap -Force | Out-Null
    # versão STAGED do projeto (índice do git), sem a cópia de trabalho
    $arqs = @(Invoke-Git @('ls-files', '--', $(if ($rel) { $rel } else { '.' })))
    # caminhos como ARGUMENTOS, em lotes (via stdin o PowerShell termina as linhas com CRLF no Windows e o
    # git leria "caminho\r"); o --prefix é absoluto, com barras normais
    $prefixo = '--prefix=' + $snap.Replace('\', '/') + '/'
    for ($i = 0; $i -lt $arqs.Count; $i += 200) {
        $lote = @($arqs[$i..([Math]::Min($i + 199, $arqs.Count - 1))])
        $saidaCi = @(& git -C $rr -c core.quotepath=off checkout-index $prefixo -- @lote 2>&1)
        if ($LASTEXITCODE -ne 0) { throw ('git checkout-index falhou: {0}' -f (($saidaCi | Select-Object -First 2) -join ' | ')) }
    }
    $projStaged = if ($rel) { Join-Path $snap ($rel -replace '/', '\') } else { $snap }
    $entrada = Join-Path $projStaged 'Manutencao-Windows.ps1'
    if (-not (Test-Path -LiteralPath $entrada)) { [void]$falhas.Add('Manutencao-Windows.ps1 ausente na versão staged') }

    $ps = if (Get-Command pwsh -ErrorAction SilentlyContinue) { (Get-Command pwsh).Source } else { Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' }
    if (-not $SemTestePacote -and $falhas.Count -eq 0) {
        Write-Hook 'Test-Pacote (estrutura) na versão staged...'
        $o = @(& $ps -NoProfile -ExecutionPolicy Bypass -File (Join-Path $projStaged 'Tools\Test-Pacote.ps1') -Raiz $projStaged 2>&1 | ForEach-Object { "$_" })
        foreach ($l in @($o | Where-Object { $_ -match '^FAIL|VALIDAÇÃO' })) { Write-Hook $l $(if ($l -match '^FAIL') { 'Red' } else { 'Gray' }) }
        if ($LASTEXITCODE -ne 0 -or @($o | Where-Object { $_ -match '^FAIL' }).Count) { [void]$falhas.Add('Test-Pacote reprovou a versão staged') }
    }

    if ($falhas.Count -eq 0) {
        $temHead = $true; try { $null = Invoke-Git @('rev-parse', '--verify', 'HEAD') } catch { $temHead = $false }
        $noHead = @()
        if ($temHead) { try { $noHead = @(Invoke-Git @('ls-tree', '-r', '--name-only', 'HEAD', '--', $(if ($rel) { "$rel/Manutencao-Windows.ps1" } else { 'Manutencao-Windows.ps1' }))) } catch { $noHead = @() } }
        if (-not $temHead -or $noHead.Count -eq 0) { Write-Hook 'sem versão anterior do projeto no HEAD (primeiro commit): comparação de contrato pulada.' 'Yellow' }
        else {
            $zip = Join-Path $tmp 'head.zip'
            & git -C $rr archive --format=zip ('--output=' + ($zip -replace '\\', '/')) HEAD -- $(if ($rel) { $rel } else { '.' }) 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'git archive falhou' }
            $headDir = Join-Path $tmp 'head'
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            [IO.Compression.ZipFile]::ExtractToDirectory($zip, $headDir)
            $base = Join-Path $(if ($rel) { Join-Path $headDir ($rel -replace '/', '\') } else { $headDir }) 'Manutencao-Windows.ps1'
            Write-Hook 'Compare-Contrato (HEAD x staged)...'
            $o = @(& $ps -NoProfile -ExecutionPolicy Bypass -File (Join-Path $projStaged 'Tools\Compare-Contrato.ps1') -Base $base -Novo $entrada -FalharEmQuebra 2>&1 | ForEach-Object { "$_" })
            $codC = $LASTEXITCODE
            foreach ($l in @($o | Where-Object { $_ -match 'SIM\s*$|Quebras de contrato|diferenças:' })) { Write-Hook $l.TrimEnd() $(if ($l -match 'SIM\s*$') { 'Red' } else { 'Gray' }) }
            if ($codC -ne 0) {
                if ($codC -ne 1) { [void]$falhas.Add(('Compare-Contrato: código {0} (erro de sintaxe ou falha da ferramenta)' -f $codC)) }
                elseif ($env:MW_PERMITIR_QUEBRA_CONTRATO -eq '1') { Write-Hook 'QUEBRA de contrato PERMITIDA por MW_PERMITIR_QUEBRA_CONTRATO=1 (documente a versão maior).' 'Yellow' }
                else { [void]$falhas.Add('contrato público quebrado (Compare-Contrato -FalharEmQuebra)') }
            }
        }
    }
} catch {
    [void]$falhas.Add("erro na verificação: $($_.Exception.Message)")
} finally {
    if ($tmp -and (Test-Path -LiteralPath $tmp) -and ([IO.Path]::GetFileName($tmp) -match '^mwhook_[0-9a-f]{8}$') -and ([IO.Path]::GetDirectoryName($tmp).TrimEnd('\') -ieq $tmpRaiz.TrimEnd('\'))) {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}
if ($falhas.Count) {
    foreach ($f in $falhas) { Write-Hook "BLOQUEADO: $f" 'Red' }
    Write-Hook 'Commit recusado. Corrija e adicione de novo (git add).' 'Red'
    exit 1
}
Write-Hook 'ok — commit liberado.' 'Green'
exit 0
