#Requires -Version 5.1
<#
.SYNOPSIS
    Gera o ZIP do pacote SOMENTE se todas as verificações e suítes passarem.

.DESCRIPTION
    7.7 — o pacote entregue leva o módulo EMPACOTADO (um único .psm1); a FONTE
    (esta pasta) continua modular (Privado\*.ps1). O gate roda sobre o que é
    entregue — nunca se zipa algo diferente do que foi testado:
    1. Tools\Test-Pacote.ps1 na FONTE (estrutura, versão, configuração,
       inventário) precisa passar;
    2. MONTAGEM numa pasta temporária: cópia da fonte sem o módulo (e sem
       manifesto/catálogo antigos) + Tools\New-BundleModulo.ps1, que gera o
       módulo empacotado e o confere contra a fonte (região a região, SHA-256,
       funções, exportação); depois Tools\Test-Pacote.ps1 no PACOTE montado;
    3. (opcional) assinatura do código do PACOTE: entrada, manifesto e o .psm1
       empacotado — ANTES do gate (a assinatura muda o hash registrado);
    4. as suítes do gate rodam no PACOTE montado, no Windows PowerShell 5.1 e no
       PowerShell 7 (se instalado) — lista única de Tools\Test-RelatorioSuite.ps1
       (Get-SuitesGate); os relatórios JSON vão para Tests\Resultados do pacote;
    5. relatório consolidado das suítes em NUnit 2.5 e JUnit
       (Tools\Export-RelatorioTestes.ps1);
    6. SHA256SUMS.txt (todos os arquivos, exceto ele mesmo) e, com certificado,
       o catálogo ManutencaoWindows.cat assinado;
    7. duas etapas INDEPENDENTES no pacote: Test-Pacote -VerificarManifesto e
       -VerificarResultados (semântica dos JSON e dos relatórios consolidados);
    8. o ZIP é criado em -Destino com a pasta "Manutencao-Windows-v<versão>" e
       NUNCA sobrescreve um arquivo existente;
    9. o ZIP é reextraído; cada hash é conferido e o gate (manifesto +
       resultados) roda de novo na CÓPIA EXTRAÍDA.
    A fonte não é alterada (nem assinada): tudo acontece na montagem, removida
    no fim.

.PARAMETER CertificadoThumbprint
    Thumbprint do certificado de assinatura de código (Cert:\CurrentUser\My ou
    Cert:\LocalMachine\My), com chave privada e EKU de assinatura de código.
.PARAMETER TimestampServer
    Servidor de carimbo de tempo (RFC 3161) da sua AC; sem ele a assinatura
    deixa de valer quando o certificado expirar.

.PARAMETER Destino
    Pasta onde o ZIP será criado (padrão: pasta pai da fonte).

.PARAMETER ArquivoLog
    8.0.0 (B8): arquivo que recebe a saída INTEIRA de cada etapa, com o código de saída de cada uma (a tela continua
    mostrando só as linhas de resultado). Sem ele, nada é gravado além do pacote.
#>
param(
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot),
    [string]$Destino,
    [string]$CertificadoThumbprint,
    [string]$TimestampServer,
    [string]$ArquivoLog   # 8.0.0 (B8): a saída INTEIRA de cada etapa (a tela mostra só as linhas de resultado)
)

$ErrorActionPreference = 'Stop'
$Raiz = (Resolve-Path -LiteralPath $Raiz).Path
if (-not $Destino) { $Destino = Split-Path -Parent $Raiz }
$ps51 = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$ps7 = @((Join-Path $(if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles }) 'PowerShell\7\pwsh.exe'), ((Get-Command pwsh -ErrorAction SilentlyContinue).Source) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1)
$hosts = @(@{ Tag = 'ps51'; Exe = $ps51 }) + @($ps7 | ForEach-Object { @{ Tag = 'ps7'; Exe = $_ } })
if (-not [IO.File]::Exists($ps51) -or @($ps7).Count -ne 1) {
    throw 'Build exige Windows PowerShell 5.1 E PowerShell 7 disponiveis. Nenhuma suite ausente pode ser tratada como aprovada; pacote NAO gerado.'
}

$utf8Log = New-Object System.Text.UTF8Encoding($true)
if ($ArquivoLog) {
    $ArquivoLog = [IO.Path]::GetFullPath($ArquivoLog)
    [IO.File]::WriteAllText($ArquivoLog, ('New-Pacote — {0} — fonte {1}' -f [DateTime]::UtcNow.ToString('o'), (Split-Path -Leaf $Raiz)) + "`r`n", $utf8Log)
}
function Write-LogEtapa { param([string]$Texto) if ($ArquivoLog) { [IO.File]::AppendAllText($ArquivoLog, $Texto + "`r`n", $utf8Log) } }

function Invoke-Etapa { param([string]$Nome, [string]$Exe, [string[]]$Argumentos)
    Write-Host ("--> {0}" -f $Nome) -ForegroundColor Cyan
    Write-LogEtapa ("--> {0}" -f $Nome)
    & $Exe -NoProfile -ExecutionPolicy Bypass @Argumentos | ForEach-Object { Write-LogEtapa "    $_"; if ("$_" -match '^(FAIL|RESULTADO|VALIDAÇÃO|Módulo empacotado|DIVERGÊNCIA|Relatório)') { Write-Host "    $_" } }
    Write-LogEtapa ("    [código de saída da etapa: {0}]" -f $LASTEXITCODE)
    if ($LASTEXITCODE -ne 0) { throw ("Etapa reprovada ({0}): código {1}. Pacote NÃO gerado." -f $Nome, $LASTEXITCODE) }
}

# 1) validação estrutural da FONTE
Invoke-Etapa 'Test-Pacote na FONTE (estrutura, versão, config, inventário)' $hosts[-1].Exe @('-File', (Join-Path $Raiz 'Tools\Test-Pacote.ps1'), '-Raiz', $Raiz)

# versão (fonte única)
. (Join-Path $PSScriptRoot 'CodigoFonte.ps1')   # 7.6 — a versão mora no módulo
$ast = Get-AstCodigo -Caminho (Join-Path $Raiz 'Manutencao-Windows.ps1')
$versao = ($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -eq '$Script:Versao' } | Select-Object -First 1).Right.Extent.Text.Trim("'", '"')
$zip = Join-Path $Destino ("Manutencao-Windows-v{0}.zip" -f $versao)
if (Test-Path -LiteralPath $zip) { throw "O ZIP já existe e não será sobrescrito: $zip" }
$topoNome = "Manutencao-Windows-v{0}" -f $versao

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$tmpRaiz = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
$montagem = Join-Path $tmpRaiz ('mwbuild_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$pacote = Join-Path $montagem $topoNome
$stage = Join-Path $tmpRaiz ('mwpkg_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
# rc5 — etapas do ZIP TRANSACIONAIS: qualquer falha (exceção durante a compressão,
# entrada com '\', divergência na reextração, gate) remove o ZIP criado POR ESTA
# execução e as pastas temporárias. A rc4 deixava um ZIP truncado quando a exceção
# ocorria no meio da compressão: parecia um entregável e bloqueava a próxima geração.
$criouZip = $false
try {
    # 1b) 7.7 — MONTAGEM: cópia da fonte sem o módulo; o módulo vem EMPACOTADO e conferido contra a fonte
    $relModulo = 'Modulo\ManutencaoWindows\'
    New-Item -ItemType Directory -Path $pacote -Force | Out-Null
    foreach ($f in @(Get-ChildItem -LiteralPath $Raiz -Recurse -File -Force)) {
        $rel = $f.FullName.Substring($Raiz.Length + 1)
        if ($rel.StartsWith($relModulo, [StringComparison]::OrdinalIgnoreCase) -or $rel -in @('SHA256SUMS.txt', 'ManutencaoWindows.cat')) { continue }
        $alvo = Join-Path $pacote $rel
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($alvo))
        [IO.File]::Copy($f.FullName, $alvo)
    }
    Invoke-Etapa 'Módulo EMPACOTADO (Tools\New-BundleModulo.ps1, conferido contra a fonte)' $hosts[-1].Exe @('-File', (Join-Path $Raiz 'Tools\New-BundleModulo.ps1'), '-Origem', (Join-Path $Raiz 'Modulo\ManutencaoWindows'), '-Destino', (Join-Path $pacote 'Modulo\ManutencaoWindows'))
    $teste = Join-Path $pacote 'Tools\Test-Pacote.ps1'
    Invoke-Etapa 'Test-Pacote no PACOTE montado (módulo empacotado)' $hosts[-1].Exe @('-File', $teste)

    # 1c) 7.6 — assinatura do CÓDIGO do pacote (antes do gate: muda o hash do código registrado nos relatórios)
    $assinador = Join-Path $pacote 'Tools\Set-AssinaturaPacote.ps1'
    if ($CertificadoThumbprint) {
        $argsAss = @('-File', $assinador, '-Raiz', $pacote, '-CertificadoThumbprint', $CertificadoThumbprint, '-Etapa', 'Codigo')
        if ($TimestampServer) { $argsAss += @('-TimestampServer', $TimestampServer) }
        Invoke-Etapa 'Assinatura do código do produto' $hosts[-1].Exe $argsAss
    }

    # 2) suítes (lista única do validador de resultados), no PACOTE montado
    . (Join-Path $pacote 'Tools\Test-RelatorioSuite.ps1')
    $suitesGate = @((Get-SuitesGate).Keys)
    $res = Join-Path $pacote 'Tests\Resultados'
    New-Item -ItemType Directory -Path $res -Force | Out-Null
    foreach ($h in $hosts) {
        foreach ($s in $suitesGate) {
            Invoke-Etapa ("{0} ({1})" -f $s, $h.Tag) $h.Exe @('-File', (Join-Path $pacote "Tests\$s.ps1"), '-ArquivoResultado', (Join-Path $res ("{0}-{1}.json" -f $s, $h.Tag)))
        }
    }
    # 2b) 7.7 — relatório consolidado (NUnit 2.5 e JUnit) das suítes do gate
    Invoke-Etapa 'Relatório consolidado NUnit/JUnit (Tools\Export-RelatorioTestes.ps1)' $hosts[-1].Exe @('-File', (Join-Path $pacote 'Tools\Export-RelatorioTestes.ps1'), '-Diretorio', $res)

    # 3) manifesto
    $man = Join-Path $pacote 'SHA256SUMS.txt'
    $linhas = foreach ($f in @(Get-ChildItem -LiteralPath $pacote -Recurse -File -Force | Where-Object { $_.FullName -ne $man -and $_.Name -ne 'ManutencaoWindows.cat' } | Sort-Object FullName)) {   # rc5 — -Force: arquivo oculto também entra no manifesto; 7.6 — o catálogo é gerado DEPOIS
        '{0}  ./{1}' -f (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash, ($f.FullName.Substring($pacote.Length + 1) -replace '\\', '/')
    }
    [IO.File]::WriteAllLines($man, [string[]]$linhas, (New-Object Text.UTF8Encoding($false)))
    Write-Host ("--> SHA256SUMS.txt: {0} arquivo(s)" -f @($linhas).Count) -ForegroundColor Cyan
    Write-LogEtapa ("--> SHA256SUMS.txt: {0} arquivo(s)" -f @($linhas).Count)

    # 3b) 7.6 — catálogo do pacote inteiro (inclusive SHA256SUMS.txt, config.json e .bat), assinado e conferido
    if ($CertificadoThumbprint) {
        $argsCat = @('-File', $assinador, '-Raiz', $pacote, '-CertificadoThumbprint', $CertificadoThumbprint, '-Etapa', 'Catalogo')
        if ($TimestampServer) { $argsCat += @('-TimestampServer', $TimestampServer) }
        Invoke-Etapa 'Catálogo assinado do pacote' $hosts[-1].Exe $argsCat
    }

    # 4) integridade e semântica, em etapas independentes
    Invoke-Etapa 'Test-Pacote -VerificarManifesto (integridade)' $hosts[-1].Exe @('-File', $teste, '-VerificarManifesto')
    Invoke-Etapa 'Test-Pacote -VerificarResultados (semântica dos JSON e dos relatórios consolidados)' $hosts[-1].Exe @('-File', $teste, '-VerificarResultados')

    # 5) ZIP com a pasta de topo nomeada pela versão. As entradas usam "/" (exigido
    #    pela especificação ZIP): o CreateFromDirectory do .NET Framework gravava
    #    "\", o que quebra a extração fora do Windows.
    New-Item -ItemType Directory -Path $stage -Force | Out-Null
    $fs = [IO.File]::Open($zip, [IO.FileMode]::CreateNew)
    $criouZip = $true
    try {
        $za = New-Object IO.Compression.ZipArchive($fs, [IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($f in @(Get-ChildItem -LiteralPath $pacote -Recurse -File -Force | Sort-Object FullName)) {
                $nomeEntrada = $topoNome + '/' + ($f.FullName.Substring($pacote.Length + 1) -replace '\\', '/')
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($za, $f.FullName, $nomeEntrada, [IO.Compression.CompressionLevel]::Optimal)
            }
        } finally { $za.Dispose() }
    } finally { $fs.Dispose() }
    $zBarras = [IO.Compression.ZipFile]::OpenRead($zip)
    try { $comBarraInvertida = @($zBarras.Entries | Where-Object { $_.FullName.Contains('\') }).Count; $nEntradasZip = $zBarras.Entries.Count } finally { $zBarras.Dispose() }
    Write-LogEtapa ("--> ZIP: {0} entrada(s); com '\': {1}" -f $nEntradasZip, $comBarraInvertida)
    if ($comBarraInvertida -gt 0) { throw "ZIP reprovado: $comBarraInvertida entrada(s) com '\'." }

    # 6) reextração e conferência
    $ver = Join-Path $stage 'verificacao'
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $ver)
    $raizVer = Join-Path $ver $topoNome
    $erros = 0
    foreach ($l in $linhas) {
        $h = $l.Substring(0, 64); $rel = $l.Substring(68) -replace '/', '\'
        $a = Join-Path $raizVer $rel
        if (-not (Test-Path -LiteralPath $a) -or (Get-FileHash -LiteralPath $a -Algorithm SHA256).Hash -ne $h) { $erros++; Write-Host "DIVERGENTE no ZIP: $rel" -ForegroundColor Red; Write-LogEtapa "    DIVERGENTE no ZIP: $rel" }
    }
    Write-LogEtapa ("--> Reextração do ZIP: {0} arquivo(s) conferido(s) contra o SHA256SUMS.txt, {1} divergência(s)" -f @($linhas).Count, $erros)
    if ($erros -gt 0) { throw "ZIP reprovado na reextração ($erros divergência(s))." }
    # rc4 — gate completo na CÓPIA EXTRAÍDA do ZIP (integridade + semântica). 8.0.0 (B8): pelo Invoke-Etapa, como as
    # outras etapas — a saída inteira e o código de saída vão para o -ArquivoLog (a 7.3.7 perdia o resultado desta);
    # reprovada, a etapa lança e o catch abaixo remove o ZIP
    Invoke-Etapa 'Gate na cópia extraída do ZIP (manifesto + resultados)' $hosts[-1].Exe @('-File', (Join-Path $raizVer 'Tools\Test-Pacote.ps1'), '-VerificarManifesto', '-VerificarResultados')
} catch {
    Write-LogEtapa ("ERRO: {0}" -f $_.Exception.Message)
    if ($criouZip -and (Test-Path -LiteralPath $zip)) {
        Remove-Item -LiteralPath $zip -Force
        Write-Host "ZIP criado por esta execução REMOVIDO: $zip" -ForegroundColor Red
        Write-LogEtapa "ZIP criado por esta execução REMOVIDO: $zip"
    }
    throw
} finally {
    # rc3 — remoção recursiva só da pasta de estágio criada acima (caminho validado).
    if (Test-Path -LiteralPath $stage) {
        if (([IO.Path]::GetDirectoryName($stage).TrimEnd('\') -ine $tmpRaiz) -or ([IO.Path]::GetFileName($stage) -notmatch '^mwpkg_[0-9a-f]{8}$')) {
            Write-Host "Pasta de estágio inesperada, NÃO removida: $stage" -ForegroundColor Yellow
        } else { Remove-Item -LiteralPath $stage -Recurse -Force }
    }
    # 7.7 — idem para a montagem do pacote empacotado
    if (Test-Path -LiteralPath $montagem) {
        if (([IO.Path]::GetDirectoryName($montagem).TrimEnd('\') -ine $tmpRaiz) -or ([IO.Path]::GetFileName($montagem) -notmatch '^mwbuild_[0-9a-f]{8}$')) {
            Write-Host "Pasta de montagem inesperada, NÃO removida: $montagem" -ForegroundColor Yellow
        } else { Remove-Item -LiteralPath $montagem -Recurse -Force }
    }
}

$hz = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
Write-Host ''
$fimPacote = @(("PACOTE GERADO: {0}" -f $zip), ("SHA-256 do ZIP: {0} | {1} bytes | {2} arquivos conferidos após reextração | módulo EMPACOTADO" -f $hz, (Get-Item -LiteralPath $zip).Length, @($linhas).Count))
foreach ($l in $fimPacote) { Write-Host $l -ForegroundColor Green; Write-LogEtapa $l }
if ($CertificadoThumbprint) { Write-Host ('Assinatura digital: SIM — código do produto e catálogo ManutencaoWindows.cat (certificado {0}{1}).' -f $CertificadoThumbprint, $(if ($TimestampServer) { ', com carimbo de tempo' } else { ', SEM carimbo de tempo' })) -ForegroundColor Green }
else { Write-Host 'Assinatura digital: NÃO (Authenticode não produzido; use -CertificadoThumbprint).' -ForegroundColor Yellow }
