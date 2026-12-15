#Requires -Version 5.1
<# Linhagem de releases: a nova 7.3.0 deriva da 7.12.0; a 7.3.0 historica tem outro ID.
   Apenas leitura/dados. Numeros publicos nao substituem identidade nem ancestralidade. #>
function Test-ManifestoLinhagem {
    param($Manifesto)
    try {
        if (-not $Manifesto -or $Manifesto.Esquema -ne 1 -or -not $Manifesto.Atual.Id -or -not $Manifesto.Atual.Versao) { return $false }
        $mapa=@{}
        foreach($n in @($Manifesto.Releases)) {
            if (-not $n.Id -or -not $n.Versao -or $mapa.ContainsKey("$($n.Id)")) { return $false }
            $mapa["$($n.Id)"]=$n
        }
        if (-not $mapa.ContainsKey("$($Manifesto.Atual.Id)")) { return $false }
        $atual=$mapa["$($Manifesto.Atual.Id)"]
        if ($atual.Versao -cne $Manifesto.Atual.Versao -or $atual.Pai -cne $Manifesto.Atual.Pai) { return $false }
        foreach($n in @($Manifesto.Releases)) {
            $vistos=@{}; $id="$($n.Id)"
            while($id) {
                if ($vistos.ContainsKey($id) -or -not $mapa.ContainsKey($id)) { return $false }
                $vistos[$id]=$true; $id="$($mapa[$id].Pai)"
            }
        }
        return $true
    } catch { return $false }
}
function Get-ManifestoLinhagem {
    param([Parameter(Mandatory=$true)][string]$Raiz)
    $arquivo=[IO.Path]::Combine($Raiz,'Tools','linhagem-release.json')
    if (-not [IO.File]::Exists($arquivo)) { return $null }
    try {
        $m=[IO.File]::ReadAllText($arquivo)|ConvertFrom-Json
        if (-not (Test-ManifestoLinhagem $m)) { return $null }
        $psd=[IO.Path]::Combine($Raiz,'Modulo','ManutencaoWindows','ManutencaoWindows.psd1')
        if (-not [IO.File]::Exists($psd)) { return $null }
        $mod=Import-PowerShellDataFile -LiteralPath $psd
        if ("$($mod.ModuleVersion)" -cne "$($m.Atual.Versao)" -or "$($mod.PrivateData.PSData.ReleaseIdentity)" -cne "$($m.Atual.Id)") { return $null }
        return $m
    } catch { return $null }
}
function Resolve-IdLinhagem {
    param([Parameter(Mandatory=$true)]$Manifesto,[Parameter(Mandatory=$true)][string]$Referencia)
    $porId=@($Manifesto.Releases|Where-Object{ $_.Id -ceq $Referencia })
    if ($porId.Count -eq 1) { return "$($porId[0].Id)" }
    $porVersao=@($Manifesto.Releases|Where-Object{ $_.Versao -ceq $Referencia })
    if ($porVersao.Count -eq 1) { return "$($porVersao[0].Id)" }
    return $null # versao desconhecida ou ambigua nunca recebe alias global
}
function Test-AncestralidadeRelease {
    param([Parameter(Mandatory=$true)]$Manifesto,[Parameter(Mandatory=$true)][string]$Descendente,[Parameter(Mandatory=$true)][string]$Ancestral,[switch]$Estrita)
    if (-not (Test-ManifestoLinhagem $Manifesto)) { return $false }
    $id=Resolve-IdLinhagem $Manifesto $Descendente; $base=Resolve-IdLinhagem $Manifesto $Ancestral
    if (-not $id -or -not $base -or ($Estrita -and $id -ceq $base)) { return $false }
    $mapa=@{}; foreach($n in @($Manifesto.Releases)){ $mapa["$($n.Id)"]=$n }
    while($id) { if($id -ceq $base){return $true}; $id="$($mapa[$id].Pai)" }
    return $false
}
function Test-VersaoLinhagem {
    param([Parameter(Mandatory=$true)][string]$Versao,[Parameter(Mandatory=$true)][string]$Minima,[Parameter(Mandatory=$true)][string]$Raiz,[switch]$Estrita)
    $arquivo=[IO.Path]::Combine($Raiz,'Tools','linhagem-release.json')
    if ([IO.File]::Exists($arquivo)) {
        $m=Get-ManifestoLinhagem $Raiz
        if (-not $m -or "$Versao" -cne "$($m.Atual.Versao)") { return $false }
        return (Test-AncestralidadeRelease $m "$($m.Atual.Id)" $Minima -Estrita:$Estrita)
    }
    # Um modulo que declara identidade de release depende do manifesto: sua
    # ausencia nao pode transformar a versao publica num pacote historico.
    $psd=[IO.Path]::Combine($Raiz,'Modulo','ManutencaoWindows','ManutencaoWindows.psd1')
    if ([IO.File]::Exists($psd)) {
        try {
            $mod=Import-PowerShellDataFile -LiteralPath $psd
            if ($mod.PrivateData.PSData.ReleaseIdentity) { return $false }
        } catch { return $false }
    }
    # Pacotes anteriores ao manifesto conservam a comparacao historica; a antiga 7.3 nao passa por >=7.12.
    try { if($Estrita){return ([version]$Versao -gt [version]$Minima)}; return ([version]$Versao -ge [version]$Minima) } catch { return $false }
}
