param([Parameter(Mandatory = $true)][string]$Raiz, [Parameter(Mandatory = $true)][string]$Trabalho)
# Monta o pacote como o New-Pacote (cópia sem o módulo + New-BundleModulo) numa pasta NOVA e devolve os hashes; sem gate.
$ErrorActionPreference = 'Stop'
if (Test-Path -LiteralPath $Trabalho) { throw "já existe: $Trabalho" }
$pacote = Join-Path $Trabalho 'Manutencao-Windows-v7.11.1'
[void][IO.Directory]::CreateDirectory($pacote)
$relModulo = 'Modulo\ManutencaoWindows\'
$n = 0
foreach ($f in @(Get-ChildItem -LiteralPath $Raiz -Recurse -File -Force)) {
    $rel = $f.FullName.Substring($Raiz.Length + 1)
    if ($rel.StartsWith($relModulo, [StringComparison]::OrdinalIgnoreCase) -or $rel -in @('SHA256SUMS.txt', 'ManutencaoWindows.cat')) { continue }
    $alvo = Join-Path $pacote $rel; [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($alvo)); [IO.File]::Copy($f.FullName, $alvo); $n++
}
& pwsh -NoProfile -File (Join-Path $Raiz 'Tools\New-BundleModulo.ps1') -Origem (Join-Path $Raiz 'Modulo\ManutencaoWindows') -Destino (Join-Path $pacote 'Modulo\ManutencaoWindows') | Select-Object -Last 3
if ($LASTEXITCODE -ne 0) { throw "New-BundleModulo: $LASTEXITCODE" }
. (Join-Path $Raiz 'Tools\CodigoFonte.ps1')
$arqs = @(Get-ChildItem -LiteralPath $pacote -Recurse -File -Force)
[pscustomobject]@{
    CodigoPacote = Get-HashCodigo -Caminho (Join-Path $pacote 'Manutencao-Windows.ps1')
    CodigoFonte  = Get-HashCodigo -Caminho (Join-Path $Raiz 'Manutencao-Windows.ps1')
    Psm1         = (Get-FileHash -LiteralPath (Join-Path $pacote 'Modulo\ManutencaoWindows\ManutencaoWindows.psm1') -Algorithm SHA256).Hash
    Regioes      = @([regex]::Matches([IO.File]::ReadAllText((Join-Path $pacote 'Modulo\ManutencaoWindows\ManutencaoWindows.psm1')), '(?m)^#region \S+\.ps1 sha256=')).Count
    Arquivos     = $arqs.Count
} | Format-List | Out-String
