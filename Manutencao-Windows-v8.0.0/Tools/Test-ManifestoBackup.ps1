#Requires -Version 5.1
<#
.SYNOPSIS
    7.12 (R5) — verificação OFFLINE de um backup de perfil pelo manifesto, SEM a
    origem (somente leitura).

.DESCRIPTION
    Confere a pasta de um backup verificado (regra Local >180 dias) contra o
    manifesto "<destino>.manifesto.json" gravado ao lado dela pelo
    Backup-UserProfile: cada arquivo listado existe, é arquivo comum e tem o
    MESMO tamanho; quando o manifesto traz o SHA-256 por arquivo (gravado só com
    a verificação estrita ligada, VerificarIntegridadeBackupPorHash=true;
    HashPorArquivo=true), o CONTEÚDO também é conferido. Arquivos na pasta que o
    manifesto não lista são relatados (aviso), como na validação da cópia.

    Nada é gravado, copiado, movido ou removido: só leitura da pasta e do
    manifesto. Caminho do manifesto que sai da pasta do backup (absoluto ou com
    "..") torna o manifesto INVÁLIDO — a ferramenta nunca lê fora da pasta.
    -Sha256Manifesto (opcional): o SHA-256 do manifesto registrado no log/JSON
    da execução (HashManifesto); diferente => manifesto alterado.

    Códigos de saída:
      0  conferido por tamanho E SHA-256 de cada arquivo;
      4  conteúdo não comprovado para TODOS os arquivos: manifesto sem hashes
         ou com cobertura parcial; tamanhos e os hashes disponíveis conferidos;
      1  divergência (arquivo faltando, tamanho ou hash diferente, manifesto
         alterado);
      2  manifesto ou pasta inválidos/ilegíveis (nada conferido).

.EXAMPLE
    powershell.exe -File Tools\Test-ManifestoBackup.ps1 -Manifesto D:\Backups\maria_20261011_RUN.manifesto.json
    pwsh -File Tools\Test-ManifestoBackup.ps1 -Manifesto .\x.manifesto.json -Pasta .\x -Sha256Manifesto 0123...
#>
param(
    [Parameter(Mandatory = $true)][string]$Manifesto,
    [string]$Pasta = '',
    [string]$Sha256Manifesto = ''
)
function Write-LinhaMan { param([string]$Texto, [string]$Cor = '') if ($Cor) { Write-Host $Texto -ForegroundColor $Cor } else { Write-Host $Texto } }
function Stop-Invalido { param([string]$Motivo) Write-LinhaMan ('MANIFESTO INVÁLIDO — nada conferido: {0}' -f $Motivo) 'Red'; exit 2 }

# ---- manifesto ----
if (-not [IO.File]::Exists($Manifesto)) { Stop-Invalido ("arquivo não encontrado: {0}" -f $Manifesto) }
try { $texto = [IO.File]::ReadAllText([IO.Path]::GetFullPath($Manifesto)) } catch { Stop-Invalido ("não foi possível ler {0}: {1}" -f $Manifesto, $_.Exception.Message) }
try { $man = $texto | ConvertFrom-Json -ErrorAction Stop } catch { Stop-Invalido ("JSON ilegível: {0}" -f $_.Exception.Message) }
if (-not $man -or -not $man.PSObject.Properties['Itens']) { Stop-Invalido 'sem a lista Itens' }
$itens = @($man.Itens)
if ($man.PSObject.Properties['Arquivos'] -and [long]$man.Arquivos -ne $itens.Count) { Stop-Invalido ("Arquivos={0} mas a lista tem {1} item(ns)" -f $man.Arquivos, $itens.Count) }
if ($Sha256Manifesto) {
    $hm = (Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath $Manifesto -Algorithm SHA256).Hash
    if ($hm -ne $Sha256Manifesto.Trim().ToUpperInvariant()) { Write-LinhaMan ('DIVERGENTE: o manifesto foi ALTERADO (SHA-256 {0}, esperado {1}).' -f $hm, $Sha256Manifesto) 'Red'; exit 1 }
}

# ---- pasta do backup: -Pasta, ou o nome do manifesto sem ".manifesto.json" (o par gravado pela ferramenta) ----
if (-not $Pasta) {
    $nome = [IO.Path]::GetFullPath($Manifesto)
    if ($nome -notmatch '(?i)\.manifesto\.json$') { Stop-Invalido 'informe -Pasta (o nome do manifesto não termina em .manifesto.json)' }
    $Pasta = $nome -replace '(?i)\.manifesto\.json$', ''
}
if (-not [IO.Directory]::Exists($Pasta)) { Stop-Invalido ("pasta do backup não encontrada: {0}" -f $Pasta) }
$raiz = [IO.Path]::GetFullPath($Pasta).TrimEnd('\') + '\'

# ---- caminhos: todos RELATIVOS e dentro da pasta (nunca se lê fora dela) ----
$lista = New-Object System.Collections.ArrayList
foreach ($i in $itens) {
    $rel = "$($i.Caminho)"
    if (-not $rel -or [IO.Path]::IsPathRooted($rel) -or $rel -match '(^|[\\/])\.\.([\\/]|$)' -or $rel -match '[:*?"<>|]') { Stop-Invalido ("caminho fora da pasta do backup ou inválido: '{0}'" -f $rel) }
    $abs = [IO.Path]::GetFullPath((Join-Path $raiz $rel))
    if (-not $abs.StartsWith($raiz, [StringComparison]::OrdinalIgnoreCase)) { Stop-Invalido ("caminho fora da pasta do backup: '{0}'" -f $rel) }
    [void]$lista.Add([pscustomobject]@{ Rel = $rel; Abs = $abs; Tamanho = [long]$i.Tamanho; Sha256 = $(if ($i.PSObject.Properties['Sha256']) { "$($i.Sha256)" } else { '' }) })
}
$comHash = @($lista | Where-Object { $_.Sha256 }).Count
$declarado = $man.PSObject.Properties['HashPorArquivo'] -and ($man.HashPorArquivo -eq $true)
if ($declarado -and $comHash -ne $lista.Count) { Stop-Invalido ("HashPorArquivo=true mas {0} de {1} item(ns) sem SHA-256" -f ($lista.Count - $comHash), $lista.Count) }

# ---- conferência (somente leitura) ----
$faltando = New-Object System.Collections.ArrayList; $tamanho = New-Object System.Collections.ArrayList; $hashDiv = New-Object System.Collections.ArrayList
foreach ($x in $lista) {
    if (-not [IO.File]::Exists($x.Abs)) { [void]$faltando.Add($x.Rel); continue }
    $fi = New-Object IO.FileInfo($x.Abs)
    if ($fi.Length -ne $x.Tamanho) { [void]$tamanho.Add(('{0} (manifesto {1} / pasta {2} bytes)' -f $x.Rel, $x.Tamanho, $fi.Length)); continue }
    if ($x.Sha256) {
        $h = $null; try { $h = (Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath $x.Abs -Algorithm SHA256 -ErrorAction Stop).Hash } catch { }
        if (-not $h -or $h -ne $x.Sha256.ToUpperInvariant()) { [void]$hashDiv.Add(('{0}{1}' -f $x.Rel, $(if (-not $h) { ' (ilegível)' } else { '' }))) }
    }
}
$conhecidos = @{}; foreach ($x in $lista) { $conhecidos[$x.Abs.ToLowerInvariant()] = $true }
$extras = @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $raiz -Recurse -Force -File -ErrorAction SilentlyContinue | Where-Object { -not $conhecidos.ContainsKey($_.FullName.ToLowerInvariant()) } | ForEach-Object { $_.FullName.Substring($raiz.Length) })

Write-LinhaMan ('Backup: {0}' -f $raiz.TrimEnd('\'))
Write-LinhaMan ('Manifesto: {0} — {1} arquivo(s){2}' -f $Manifesto, $lista.Count, $(if ($man.PSObject.Properties['RunId']) { ' · RunId ' + $man.RunId } else { '' }))
foreach ($x in ($faltando | Select-Object -First 20)) { Write-LinhaMan ('FALTANDO: {0}' -f $x) 'Red' }
foreach ($x in ($tamanho | Select-Object -First 20)) { Write-LinhaMan ('TAMANHO DIVERGENTE: {0}' -f $x) 'Red' }
foreach ($x in ($hashDiv | Select-Object -First 20)) { Write-LinhaMan ('HASH DIVERGENTE: {0}' -f $x) 'Red' }
foreach ($x in ($extras | Select-Object -First 10)) { Write-LinhaMan ('aviso — arquivo na pasta fora do manifesto: {0}' -f $x) 'Yellow' }
if ($faltando.Count -or $tamanho.Count -or $hashDiv.Count) {
    Write-LinhaMan ('DIVERGENTE: {0} faltando, {1} com tamanho diferente, {2} com SHA-256 diferente — o backup NÃO corresponde ao manifesto.' -f $faltando.Count, $tamanho.Count, $hashDiv.Count) 'Red'; exit 1
}
if ($comHash -lt $lista.Count -or $comHash -eq 0) {
    if ($comHash -eq 0) {
        Write-LinhaMan ('CONFERIDO SÓ POR TAMANHO (manifesto sem SHA-256 por arquivo: a verificação estrita estava desligada no backup) — {0} arquivo(s) presentes com o tamanho certo; o CONTEÚDO não foi comprovado.' -f $lista.Count) 'Yellow'
    } else {
        Write-LinhaMan ('COBERTURA PARCIAL DE SHA-256: {0} de {1} arquivo(s) com conteúdo conferido; {2} só por tamanho — o CONTEÚDO do backup inteiro NÃO foi comprovado.' -f $comHash, $lista.Count, ($lista.Count - $comHash)) 'Yellow'
    }
    exit 4
}
Write-LinhaMan ('CONFERIDO: {0} arquivo(s) com o tamanho e o SHA-256 do manifesto.' -f $lista.Count) 'Green'
exit 0
