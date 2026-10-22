#Requires -Version 5.1
<#
.SYNOPSIS
    7.5 — gera Config\config.schema.json (JSON Schema draft-07) a partir do
    esquema REAL do script ($Script:Schema), fonte única da configuração.

.DESCRIPTION
    O arquivo gerado serve a editores e validadores externos; quem decide é o
    Import-AppConfig do script (tipos, faixas, caminhos, NTP, SIDs e catálogo
    de navegadores são conferidos lá — o JSON Schema expressa o que consegue).
    Chaves LEGADAS aparecem com "deprecated": true e a orientação de migração;
    o alias de compatibilidade aparece como tal. Propriedades iniciadas por "_"
    são comentários. Tools\Test-Pacote.ps1 (grupo CONFIG) recusa o pacote se o
    arquivo não corresponder ao esquema do script.

.EXAMPLE
    .\Export-EsquemaConfig.ps1              # grava Config\config.schema.json
    .\Export-EsquemaConfig.ps1 -Verificar   # só confere (código 1 se divergir)
#>
param(
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot),
    [switch]$Verificar,
    [switch]$SomenteFuncoes
)

function ConvertTo-EsquemaConfigJson {
    <# PURA: $Script:Schema (hashtable) + versão -> objeto JSON Schema (ordenado, determinístico). #>
    param([Parameter(Mandatory = $true)][System.Collections.IDictionary]$Esquema, [Parameter(Mandatory = $true)][string]$Versao)
    $props = [ordered]@{}
    foreach ($k in @($Esquema.Keys | Sort-Object)) {
        $d = $Esquema[$k]
        $p = [ordered]@{}
        switch ("$($d.Tipo)") {
            'bool'          { $p.type = 'boolean' }
            'int'           { $p.type = 'integer'; if ($d.Contains('Min')) { $p.minimum = [long]$d.Min }; if ($d.Contains('Max')) { $p.maximum = [long]$d.Max } }
            'path'          { $p.type = 'string'; $p.description = 'caminho (sintaxe validada pelo script)' }
            'ntp'           { $p.type = 'string'; $p.pattern = '^\s*\S+(\s+\S+)*\s*$'; $p.description = 'lista "host,0x8 host2,0x8" (validada pelo script)' }
            'enum'          { $p.type = 'string'; $p.enum = @($d.Valores); $p.description = 'valores aceitos sem diferenciar maiúsculas; a forma canônica é a listada' }
            'url'           { $p.type = 'string'; $p.pattern = '^(|https://\S+|http://(localhost|127\.0\.0\.1|\[::1\])(:\d+)?(/\S*)?)$'; $p.description = 'vazio, https://... ou http:// só para o próprio computador; sem credenciais na URL' }
            'identificador' { $p.type = 'string'; $p.pattern = '^[A-Za-z_][A-Za-z0-9_]{0,63}$'; $p.description = 'nome de variável de ambiente' }
            'array<string>' { $p.type = 'array'; $p.items = [ordered]@{ type = 'string'; minLength = 1 }; $p.uniqueItems = $true }
            'array<path>'   { $p.type = 'array'; $p.items = [ordered]@{ type = 'string'; minLength = 1 }; $p.uniqueItems = $true; $p.description = 'caminhos totalmente qualificados' }
            'array<sid>'    { $p.type = 'array'; $p.items = [ordered]@{ type = 'string'; pattern = '^\s*[Ss]-1-[0-9]+(-[0-9]+)+\s*$' }; $p.uniqueItems = $true; $p.description = 'SIDs de contas ou grupos SEMPRE protegidos' }
            'array<objeto>' { $p.type = 'array'; $p.items = [ordered]@{ type = 'object'; required = @('Navegador', 'Raiz'); additionalProperties = $false
                                                                      properties = [ordered]@{ Navegador = [ordered]@{ type = 'string' }; Raiz = [ordered]@{ type = 'string' } } } }
            default         { throw "tipo de configuração sem mapeamento para JSON Schema: '$($d.Tipo)' ($k)" }
        }
        $padrao = $d.Padrao
        if ("$($d.Tipo)" -like 'array<*') { $p.default = @($padrao) } else { $p.default = $padrao }
        $notas = @()
        if ($p.Contains('description')) { $notas += $p.description }
        if ($d.Contains('Legada')) { $p.deprecated = $true; $notas += ('LEGADA: {0}' -f $d.Legada) }
        if ($d.Contains('Alias')) { $p.deprecated = $true; $notas += ('alias de compatibilidade de {0}' -f $d.Alias) }
        if ($d.Destrutiva) { $notas += 'ARMA ou afeta operação destrutiva' }
        if ($notas.Count) { $p.description = ($notas -join ' | ') }
        $props[$k] = $p
    }
    return [ordered]@{
        '$schema' = 'http://json-schema.org/draft-07/schema#'
        '$id' = ('manutencao-windows/{0}/config.schema.json' -f $Versao)
        title = ('Manutenção Windows Unificada {0} — config.json' -f $Versao)
        description = 'Gerado de $Script:Schema por Tools\Export-EsquemaConfig.ps1. VersaoConfig ausente = formato anterior à 7.5 (exclusões bloqueadas [MIGRACAO]). Chave desconhecida = erro no modo Corporativo.'
        type = 'object'
        properties = $props
        patternProperties = [ordered]@{ '^_' = [ordered]@{ description = 'comentário (ignorado)' } }
        additionalProperties = $false
    }
}

if ($SomenteFuncoes) { return }

$ErrorActionPreference = 'Stop'
$Raiz = (Resolve-Path -LiteralPath $Raiz).Path
$principal = Join-Path $Raiz 'Manutencao-Windows.ps1'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'Tests\Harness.ps1')
$plano = Get-PlanoImportacao -Caminho $principal
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } elseif ($plano.Modo -eq 'Modulo') { . $plano.Bloco } else { throw 'script sem importação controlada' }   # 7.6 — módulo
$obj = ConvertTo-EsquemaConfigJson -Esquema $Script:Schema -Versao $Script:Versao
$arq = Join-Path $Raiz 'Config\config.schema.json'
if ($Verificar) {
    if (-not (Test-Path -LiteralPath $arq)) { Write-Host "ausente: $arq" -ForegroundColor Red; exit 1 }
    $a = ([IO.File]::ReadAllText($arq) | ConvertFrom-Json | ConvertTo-Json -Depth 12 -Compress)
    $b = ($obj | ConvertTo-Json -Depth 12 | ConvertFrom-Json | ConvertTo-Json -Depth 12 -Compress)
    if ($a -ceq $b) { Write-Host 'config.schema.json corresponde ao esquema do script.' -ForegroundColor Green; exit 0 }
    Write-Host 'config.schema.json DIVERGE do esquema do script (regere com este comando sem -Verificar).' -ForegroundColor Red; exit 1
}
$json = ($obj | ConvertTo-Json -Depth 12) -replace "(?<!`r)`n", "`r`n"
[IO.File]::WriteAllText($arq, $json + "`r`n", (New-Object Text.UTF8Encoding($false)))
Write-Host ("Gerado: {0} ({1} chaves)" -f $arq, $obj.properties.Count) -ForegroundColor Green
