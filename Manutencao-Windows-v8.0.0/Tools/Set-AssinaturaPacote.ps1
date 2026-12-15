#Requires -Version 5.1
<#
.SYNOPSIS
    7.6 — assinatura Authenticode do pacote (código do produto + catálogo).
    Chamado por Tools\New-Pacote.ps1 -CertificadoThumbprint; também avulso.

.DESCRIPTION
    Duas etapas, na ordem exigida pelo New-Pacote:
      Codigo    assina (SHA-256, carimbo de tempo opcional) os arquivos de
                CÓDIGO do produto — Manutencao-Windows.ps1, o manifesto .psd1,
                o módulo raiz .psm1 e Privado\*.ps1 — e confere cada assinatura
                (Valid, mesmo assinante). Roda ANTES do gate: a assinatura muda
                o hash do código registrado nos relatórios.
      Catalogo  gera ManutencaoWindows.cat (New-FileCatalog, versão 2) cobrindo
                TODO o pacote (inclusive config.json, .bat e SHA256SUMS.txt),
                assina o catálogo e o confere (Test-FileCatalog). Roda por
                último, antes do ZIP. O .bat não aceita Authenticode: fica
                protegido pelo catálogo.
    Certificado: pelo THUMBPRINT, em Cert:\CurrentUser\My ou Cert:\LocalMachine\My,
    com chave privada, EKU de assinatura de código (1.3.6.1.5.5.7.3.3) e dentro
    da validade. Sem -TimestampServer a assinatura deixa de valer quando o
    certificado expirar (aviso). Nada é criado no repositório de certificados.
    Execução nos endpoints: política AllSigned/RemoteSigned por GPO, com o
    certificado (ou a sua cadeia) confiável e em "Fornecedores Confiáveis".

.EXAMPLE
    .\Set-AssinaturaPacote.ps1 -Raiz .. -CertificadoThumbprint 0123...ABCD -TimestampServer http://timestamp.exemplo -Etapa Codigo
#>
param(
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot),
    [string]$CertificadoThumbprint,
    [string]$TimestampServer,
    [ValidateSet('Codigo', 'Catalogo')][string]$Etapa = 'Codigo',
    [switch]$SomenteFuncoes
)

$Script:NomeCatalogo = 'ManutencaoWindows.cat'
$Script:EkuAssinaturaCodigo = '1.3.6.1.5.5.7.3.3'

function Get-ArquivosAssinaveis {
    <# Arquivos de CÓDIGO do produto (entrada + manifesto + módulo raiz + Privado), pela visão única de Tools\CodigoFonte.ps1. #>
    param([Parameter(Mandatory = $true)][string]$Raiz)
    return @(Get-ArquivosCodigo -Caminho (Join-Path $Raiz 'Manutencao-Windows.ps1'))
}

function Test-CertificadoAssinatura {
    <# PURA: o certificado serve para assinar código? Devolve [Ok, Motivo]. #>
    param($Certificado, [datetime]$Agora = (Get-Date))
    if (-not $Certificado) { return [pscustomobject]@{ Ok = $false; Motivo = 'certificado não encontrado' } }
    if (-not $Certificado.HasPrivateKey) { return [pscustomobject]@{ Ok = $false; Motivo = 'certificado sem chave privada' } }
    $ekus = @($Certificado.EnhancedKeyUsageList | ForEach-Object { "$($_.ObjectId)" })
    if ($ekus -notcontains $Script:EkuAssinaturaCodigo) { return [pscustomobject]@{ Ok = $false; Motivo = 'certificado sem o uso "Assinatura de código" (EKU 1.3.6.1.5.5.7.3.3)' } }
    if ($Agora -lt $Certificado.NotBefore -or $Agora -gt $Certificado.NotAfter) { return [pscustomobject]@{ Ok = $false; Motivo = ('certificado fora da validade ({0:d} a {1:d})' -f $Certificado.NotBefore, $Certificado.NotAfter) } }
    return [pscustomobject]@{ Ok = $true; Motivo = ('{0} (válido até {1:d})' -f $Certificado.Subject, $Certificado.NotAfter) }
}

function Find-CertificadoAssinatura {
    <# Só leitura: procura o certificado pelo thumbprint nos repositórios pessoal e da máquina. #>
    param([Parameter(Mandatory = $true)][string]$Thumbprint)
    $tp = ($Thumbprint -replace '[^0-9A-Fa-f]', '').ToUpperInvariant()
    foreach ($loja in 'Cert:\CurrentUser\My', 'Cert:\LocalMachine\My') {
        $c = @(Get-ChildItem -Path $loja -ErrorAction SilentlyContinue | Where-Object { $_.Thumbprint -eq $tp }) | Select-Object -First 1
        if ($c) { return $c }
    }
    return $null
}

function Invoke-AssinaturaArquivos {
    <# EFEITO: assina cada arquivo e confere; qualquer status diferente de Valid (ou assinante diferente) => exceção. #>
    param([Parameter(Mandatory = $true)][string[]]$Arquivos, [Parameter(Mandatory = $true)]$Certificado, [string]$TimestampServer)
    $res = New-Object System.Collections.ArrayList
    foreach ($a in $Arquivos) {
        $p = @{ FilePath = $a; Certificate = $Certificado; HashAlgorithm = 'SHA256'; ErrorAction = 'Stop' }
        if ($TimestampServer) { $p.TimestampServer = $TimestampServer }
        $null = Set-AuthenticodeSignature @p
        $s = Get-AuthenticodeSignature -FilePath $a
        if ("$($s.Status)" -ne 'Valid') { throw ('assinatura de {0}: {1} ({2})' -f (Split-Path $a -Leaf), $s.Status, $s.StatusMessage) }
        if ($s.SignerCertificate.Thumbprint -ne $Certificado.Thumbprint) { throw ('assinatura de {0} com assinante inesperado' -f (Split-Path $a -Leaf)) }
        [void]$res.Add([pscustomobject]@{ Arquivo = $a; Status = "$($s.Status)"; Carimbo = [bool]$s.TimeStamperCertificate })
    }
    return @($res)
}

function Invoke-AssinaturaCatalogo {
    <# EFEITO: gera o catálogo do pacote inteiro, assina e confere (Test-FileCatalog). #>
    param([Parameter(Mandatory = $true)][string]$Raiz, [Parameter(Mandatory = $true)]$Certificado, [string]$TimestampServer)
    $cat = Join-Path $Raiz $Script:NomeCatalogo
    if (Test-Path -LiteralPath $cat) { throw "o catálogo já existe: $cat (gere o pacote a partir de uma pasta limpa)" }
    $null = New-FileCatalog -Path $Raiz -CatalogFilePath $cat -CatalogVersion 2 -ErrorAction Stop
    $null = Invoke-AssinaturaArquivos -Arquivos @($cat) -Certificado $Certificado -TimestampServer $TimestampServer
    $v = Test-FileCatalog -Path $Raiz -CatalogFilePath $cat -FilesToSkip @($Script:NomeCatalogo) -ErrorAction Stop
    if ("$v" -ne 'Valid') { throw "Test-FileCatalog: $v" }
    return $cat
}

if ($SomenteFuncoes) { return }

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'CodigoFonte.ps1')
$Raiz = (Resolve-Path -LiteralPath $Raiz).Path
if (-not $CertificadoThumbprint) { Write-Host 'Informe -CertificadoThumbprint (nada foi assinado).' -ForegroundColor Red; exit 1 }
$cert = Find-CertificadoAssinatura -Thumbprint $CertificadoThumbprint
$ok = Test-CertificadoAssinatura -Certificado $cert
if (-not $ok.Ok) { Write-Host ('Certificado recusado: {0}. Nada foi assinado.' -f $ok.Motivo) -ForegroundColor Red; exit 1 }
if (-not $TimestampServer) { Write-Host 'AVISO: sem -TimestampServer — a assinatura deixa de valer quando o certificado expirar.' -ForegroundColor Yellow }
if ($Etapa -eq 'Codigo') {
    $r = Invoke-AssinaturaArquivos -Arquivos (Get-ArquivosAssinaveis -Raiz $Raiz) -Certificado $cert -TimestampServer $TimestampServer
    Write-Host ('Código assinado: {0} arquivo(s), {1}.' -f @($r).Count, $ok.Motivo) -ForegroundColor Green
} else {
    $cat = Invoke-AssinaturaCatalogo -Raiz $Raiz -Certificado $cert -TimestampServer $TimestampServer
    Write-Host ('Catálogo assinado e conferido: {0}' -f $cat) -ForegroundColor Green
}
exit 0
