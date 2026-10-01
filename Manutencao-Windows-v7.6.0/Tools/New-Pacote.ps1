#Requires -Version 5.1
<#
.SYNOPSIS
    Gera o ZIP do pacote SOMENTE se todas as verificações e suítes passarem.

.DESCRIPTION
    1. Tools\Test-Pacote.ps1 (sem manifesto) precisa passar;
    2. as suítes rodam no Windows PowerShell 5.1 e no PowerShell 7 (se
       instalado): a lista única de Tools\Test-RelatorioSuite.ps1 (Get-SuitesGate)
       — Análise da rc3 (rc4), QA (rc3), Painel e Tela aleatória (rc2),
       Regressão, Lógica, "Windows" e Launcher. Resultados JSON vão para
       Tests\Resultados\;
    3. SHA256SUMS.txt é regenerado (todos os arquivos, exceto ele mesmo);
    4. rc4 — duas etapas INDEPENDENTES: Test-Pacote -VerificarManifesto
       (integridade) e Test-Pacote -VerificarResultados (semântica dos JSON:
       esquema, contadores, casos, identidade, hash e zero falhas no gate);
    5. o ZIP é criado em -Destino com a pasta "Manutencao-Windows-v<versão>"
       e NUNCA sobrescreve um arquivo existente;
    6. o ZIP é reextraído numa pasta temporária; cada hash é conferido e o
       gate completo (manifesto + resultados) roda de novo na CÓPIA EXTRAÍDA.
    7.6 — ASSINATURA (opcional): com -CertificadoThumbprint o código do produto é
    assinado ANTES do gate (a assinatura muda o hash registrado nos relatórios) e,
    depois do manifesto, o catálogo ManutencaoWindows.cat (pacote inteiro) é
    gerado, assinado e conferido (Tools\Set-AssinaturaPacote.ps1). Sem
    certificado, nada é assinado e o pacote é declarado NÃO assinado.

.PARAMETER CertificadoThumbprint
    Thumbprint do certificado de assinatura de código (Cert:\CurrentUser\My ou
    Cert:\LocalMachine\My), com chave privada e EKU de assinatura de código.
.PARAMETER TimestampServer
    Servidor de carimbo de tempo (RFC 3161) da sua AC; sem ele a assinatura
    deixa de valer quando o certificado expirar.

.PARAMETER Destino
    Pasta onde o ZIP será criado (padrão: pasta pai do pacote).
#>
param(
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot),
    [string]$Destino,
    [string]$CertificadoThumbprint,
    [string]$TimestampServer
)

$ErrorActionPreference = 'Stop'
$Raiz = (Resolve-Path -LiteralPath $Raiz).Path
if (-not $Destino) { $Destino = Split-Path -Parent $Raiz }
$teste = Join-Path $Raiz 'Tools\Test-Pacote.ps1'
$ps51 = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$ps7 = @((Join-Path $(if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles }) 'PowerShell\7\pwsh.exe'), ((Get-Command pwsh -ErrorAction SilentlyContinue).Source) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1)
$hosts = @(@{ Tag = 'ps51'; Exe = $ps51 }) + @($ps7 | ForEach-Object { @{ Tag = 'ps7'; Exe = $_ } })

function Invoke-Etapa { param([string]$Nome, [string]$Exe, [string[]]$Argumentos)
    Write-Host ("--> {0}" -f $Nome) -ForegroundColor Cyan
    & $Exe -NoProfile -ExecutionPolicy Bypass @Argumentos | ForEach-Object { if ("$_" -match '^(FAIL|RESULTADO|VALIDAÇÃO)') { Write-Host "    $_" } }
    if ($LASTEXITCODE -ne 0) { throw ("Etapa reprovada ({0}): código {1}. Pacote NÃO gerado." -f $Nome, $LASTEXITCODE) }
}

# 1) validação estrutural
Invoke-Etapa 'Test-Pacote (estrutura, versão, config, inventário)' $hosts[-1].Exe @('-File', $teste)

# versão (fonte única)
$tk = $null; $e = $null
. (Join-Path $PSScriptRoot 'CodigoFonte.ps1')   # 7.6 — a versão mora no módulo
$ast = Get-AstCodigo -Caminho (Join-Path $Raiz 'Manutencao-Windows.ps1')
$versao = ($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -eq '$Script:Versao' } | Select-Object -First 1).Right.Extent.Text.Trim("'", '"')
$zip = Join-Path $Destino ("Manutencao-Windows-v{0}.zip" -f $versao)
if (Test-Path -LiteralPath $zip) { throw "O ZIP já existe e não será sobrescrito: $zip" }

# 1b) 7.6 — assinatura do CÓDIGO (antes do gate: muda o hash do código registrado nos relatórios)
$assinador = Join-Path $Raiz 'Tools\Set-AssinaturaPacote.ps1'
if ($CertificadoThumbprint) {
    $argsAss = @('-File', $assinador, '-Raiz', $Raiz, '-CertificadoThumbprint', $CertificadoThumbprint, '-Etapa', 'Codigo')
    if ($TimestampServer) { $argsAss += @('-TimestampServer', $TimestampServer) }
    Invoke-Etapa 'Assinatura do código do produto' $hosts[-1].Exe $argsAss
}

# 2) suítes (lista única do validador de resultados)
. (Join-Path $Raiz 'Tools\Test-RelatorioSuite.ps1')
$suitesGate = @((Get-SuitesGate).Keys)
$res = Join-Path $Raiz 'Tests\Resultados'
New-Item -ItemType Directory -Path $res -Force | Out-Null
foreach ($h in $hosts) {
    foreach ($s in $suitesGate) {
        Invoke-Etapa ("{0} ({1})" -f $s, $h.Tag) $h.Exe @('-File', (Join-Path $Raiz "Tests\$s.ps1"), '-ArquivoResultado', (Join-Path $res ("{0}-{1}.json" -f $s, $h.Tag)))
    }
}

# 3) manifesto
$man = Join-Path $Raiz 'SHA256SUMS.txt'
$linhas = foreach ($f in @(Get-ChildItem -LiteralPath $Raiz -Recurse -File -Force | Where-Object { $_.FullName -ne $man -and $_.Name -ne 'ManutencaoWindows.cat' } | Sort-Object FullName)) {   # rc5 — -Force: arquivo oculto também entra no manifesto; 7.6 — o catálogo é gerado DEPOIS
    '{0}  ./{1}' -f (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash, ($f.FullName.Substring($Raiz.Length + 1) -replace '\\', '/')
}
[IO.File]::WriteAllLines($man, [string[]]$linhas, (New-Object Text.UTF8Encoding($false)))
Write-Host ("--> SHA256SUMS.txt: {0} arquivo(s)" -f @($linhas).Count) -ForegroundColor Cyan

# 3b) 7.6 — catálogo do pacote inteiro (inclusive SHA256SUMS.txt, config.json e .bat), assinado e conferido
if ($CertificadoThumbprint) {
    $argsCat = @('-File', $assinador, '-Raiz', $Raiz, '-CertificadoThumbprint', $CertificadoThumbprint, '-Etapa', 'Catalogo')
    if ($TimestampServer) { $argsCat += @('-TimestampServer', $TimestampServer) }
    Invoke-Etapa 'Catálogo assinado do pacote' $hosts[-1].Exe $argsCat
}

# 4) integridade e semântica, em etapas independentes
Invoke-Etapa 'Test-Pacote -VerificarManifesto (integridade)' $hosts[-1].Exe @('-File', $teste, '-VerificarManifesto')
Invoke-Etapa 'Test-Pacote -VerificarResultados (semântica dos JSON)' $hosts[-1].Exe @('-File', $teste, '-VerificarResultados')

# 5) ZIP com a pasta de topo nomeada pela versão. As entradas usam "/" (exigido
#    pela especificação ZIP): o CreateFromDirectory do .NET Framework gravava
#    "\", o que quebra a extração fora do Windows.
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$stage = Join-Path ([IO.Path]::GetTempPath()) ('mwpkg_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$topoNome = "Manutencao-Windows-v{0}" -f $versao
# rc5 — etapas 5 e 6 TRANSACIONAIS: qualquer falha (exceção durante a
# compressão, entrada com '\', divergência na reextração, gate) remove o ZIP
# criado POR ESTA execução e a pasta de estágio. A rc4 deixava um ZIP truncado
# quando a exceção ocorria no meio da compressão: parecia um entregável e
# bloqueava a próxima geração ("O ZIP já existe").
$criouZip = $false
try {
    New-Item -ItemType Directory -Path $stage -Force | Out-Null
    $fs = [IO.File]::Open($zip, [IO.FileMode]::CreateNew)
    $criouZip = $true
    try {
        $za = New-Object IO.Compression.ZipArchive($fs, [IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($f in @(Get-ChildItem -LiteralPath $Raiz -Recurse -File -Force | Sort-Object FullName)) {
                $nomeEntrada = $topoNome + '/' + ($f.FullName.Substring($Raiz.Length + 1) -replace '\\', '/')
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($za, $f.FullName, $nomeEntrada, [IO.Compression.CompressionLevel]::Optimal)
            }
        } finally { $za.Dispose() }
    } finally { $fs.Dispose() }
    $zBarras = [IO.Compression.ZipFile]::OpenRead($zip)
    try { $comBarraInvertida = @($zBarras.Entries | Where-Object { $_.FullName.Contains('\') }).Count } finally { $zBarras.Dispose() }
    if ($comBarraInvertida -gt 0) { throw "ZIP reprovado: $comBarraInvertida entrada(s) com '\'." }

    # 6) reextração e conferência
    $ver = Join-Path $stage 'verificacao'
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $ver)
    $raizVer = Join-Path $ver ("Manutencao-Windows-v{0}" -f $versao)
    $erros = 0
    foreach ($l in $linhas) {
        $h = $l.Substring(0, 64); $rel = $l.Substring(68) -replace '/', '\'
        $a = Join-Path $raizVer $rel
        if (-not (Test-Path -LiteralPath $a) -or (Get-FileHash -LiteralPath $a -Algorithm SHA256).Hash -ne $h) { $erros++; Write-Host "DIVERGENTE no ZIP: $rel" -ForegroundColor Red }
    }
    if ($erros -gt 0) { throw "ZIP reprovado na reextração ($erros divergência(s))." }
    # rc4 — gate completo na CÓPIA EXTRAÍDA do ZIP (integridade + semântica).
    Write-Host '--> Gate na cópia extraída do ZIP (manifesto + resultados)' -ForegroundColor Cyan
    & $hosts[-1].Exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $raizVer 'Tools\Test-Pacote.ps1') -VerificarManifesto -VerificarResultados |
        ForEach-Object { if ("$_" -match '^(FAIL|VALIDAÇÃO)') { Write-Host "    $_" } }
    if ($LASTEXITCODE -ne 0) { throw "ZIP reprovado: o gate falhou na cópia extraída (código $LASTEXITCODE)." }
} catch {
    if ($criouZip -and (Test-Path -LiteralPath $zip)) {
        Remove-Item -LiteralPath $zip -Force
        Write-Host "ZIP criado por esta execução REMOVIDO: $zip" -ForegroundColor Red
    }
    throw
} finally {
    # rc3 — remoção recursiva só da pasta de estágio criada acima (caminho validado).
    if (Test-Path -LiteralPath $stage) {
        $tmpRaiz = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
        if (([IO.Path]::GetDirectoryName($stage).TrimEnd('\') -ine $tmpRaiz) -or ([IO.Path]::GetFileName($stage) -notmatch '^mwpkg_[0-9a-f]{8}$')) {
            Write-Host "Pasta de estágio inesperada, NÃO removida: $stage" -ForegroundColor Yellow
        } else { Remove-Item -LiteralPath $stage -Recurse -Force }
    }
}

$hz = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
Write-Host ''
Write-Host ("PACOTE GERADO: {0}" -f $zip) -ForegroundColor Green
Write-Host ("SHA-256 do ZIP: {0} | {1} bytes | {2} arquivos conferidos após reextração" -f $hz, (Get-Item -LiteralPath $zip).Length, @($linhas).Count) -ForegroundColor Green
if ($CertificadoThumbprint) { Write-Host ('Assinatura digital: SIM — código do produto e catálogo ManutencaoWindows.cat (certificado {0}{1}).' -f $CertificadoThumbprint, $(if ($TimestampServer) { ', com carimbo de tempo' } else { ', SEM carimbo de tempo' })) -ForegroundColor Green }
else { Write-Host 'Assinatura digital: NÃO (Authenticode não produzido; use -CertificadoThumbprint).' -ForegroundColor Yellow }
