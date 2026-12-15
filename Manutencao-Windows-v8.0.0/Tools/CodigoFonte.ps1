#Requires -Version 5.1
<#
.SYNOPSIS
    7.6 — localização do CÓDIGO do pacote para testes e ferramentas (só leitura).

.DESCRIPTION
    Até a 7.5 o código era um arquivo único (Manutencao-Windows.ps1). Da 7.6 em
    diante é a entrada + o módulo Modulo\ManutencaoWindows (manifesto .psd1,
    módulo raiz .psm1 e Privado\*.ps1 na ordem de $Script:ArquivosModulo). As
    funções abaixo dão a MESMA visão nos dois formatos, para que as verificações
    pelo parser (testes, Test-Pacote, Compare-Contrato) e o hash registrado nos
    relatórios valham para versões antigas (controle negativo) e novas:
      Get-ModuloCodigo    descrição do módulo ao lado da entrada (ou $null)
      Get-ArquivosCodigo  arquivos de código na ordem de carga (7.7: empacotado =>
                          entrada + manifesto + .psm1, sem Privado)
      Get-ArquivosFuncoesModulo / Get-ArquivoDaFuncao  (7.7) onde as funções moram
      Get-TextoCodigo     texto único (entrada + módulo raiz + Privado)
      Get-AstCodigo       AST desse texto único
      Get-HashCodigo      arquivo único => SHA-256 dele; módulo => SHA-256 das
                          linhas "caminho/relativo|SHA256" (mesmo algoritmo de
                          Get-HashCodigoExecucao no produto). Só uma entrada
                          .ps1 tem módulo: o .bat é sempre arquivo único.
    Nada é executado: a lista de arquivos vem do parser do .psm1. Só .NET e
    cmdlets QUALIFICADOS: os dublês de Test-Path/Get-FileHash dos testes não
    alteram o que é analisado.
#>

. (Join-Path $PSScriptRoot 'LinhagemRelease.ps1')

function Get-ModuloCodigo {
    param([Parameter(Mandatory = $true)][string]$Caminho)
    # o módulo pertence à ENTRADA .ps1; o .bat (na mesma pasta) e qualquer outro arquivo são só eles mesmos
    if ([IO.Path]::GetExtension($Caminho) -ine '.ps1') { return $null }
    $raiz = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($Caminho))
    $dir = [IO.Path]::Combine($raiz, 'Modulo', 'ManutencaoWindows')
    $psd1 = [IO.Path]::Combine($dir, 'ManutencaoWindows.psd1'); $psm1 = [IO.Path]::Combine($dir, 'ManutencaoWindows.psm1')
    if (-not ([IO.File]::Exists($psd1) -and [IO.File]::Exists($psm1))) { return $null }
    $tk = $null; $er = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($psm1, [ref]$tk, [ref]$er)
    if ($er.Count) { throw ("módulo raiz com erro de sintaxe: L{0} {1}" -f $er[0].Extent.StartLineNumber, $er[0].Message) }
    $atrDe = { param($nome) @($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -eq $nome }) | Select-Object -First 1 }
    $valores = { param($a) @($a.Right.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value }) }
    $exp = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Export-ModuleMember' }, $true) |
        ForEach-Object { $_.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $n.StringConstantType -ne 'BareWord' }, $true) } | ForEach-Object { $_.Value })
    # 7.7 — módulo EMPACOTADO (pacote entregue, Tools\New-BundleModulo.ps1): todo o código está no
    # próprio .psm1; os nomes são os das regiões (arquivos de origem), só para rastreio
    $emp = & $atrDe '$Script:ModuloEmpacotado'
    if ($emp) {
        $atrE = & $atrDe '$Script:ArquivosEmpacotados'
        return [pscustomobject]@{
            Raiz = $raiz; Diretorio = $dir; Manifesto = $psd1; ModuloRaiz = $psm1; Empacotado = $true
            Nomes = $(if ($atrE) { & $valores $atrE } else { @() }); Exportadas = $exp; Arquivos = @($psm1)
        }
    }
    $atr = & $atrDe '$Script:ArquivosModulo'
    if (-not $atr) { throw 'módulo raiz sem $Script:ArquivosModulo (nem $Script:ModuloEmpacotado)' }
    $nomes = & $valores $atr
    return [pscustomobject]@{
        Raiz = $raiz; Diretorio = $dir; Manifesto = $psd1; ModuloRaiz = $psm1; Empacotado = $false; Nomes = $nomes; Exportadas = $exp
        Arquivos = @($nomes | ForEach-Object { [IO.Path]::Combine($dir, 'Privado', $_) })
    }
}

function Get-ArquivosCodigo {
    <# Arquivos de código na ordem de carga. -SemManifesto omite o .psd1 (dados, não código). #>
    param([Parameter(Mandatory = $true)][string]$Caminho, [switch]$SemManifesto)
    $m = Get-ModuloCodigo -Caminho $Caminho
    if (-not $m) { return @([IO.Path]::GetFullPath($Caminho)) }
    $l = @([IO.Path]::GetFullPath($Caminho))
    if (-not $SemManifesto) { $l += $m.Manifesto }
    $l += $m.ModuloRaiz
    if (-not $m.Empacotado) { $l += @($m.Arquivos) }   # 7.7 — empacotado: o código já está no .psm1
    return $l
}

function Get-ArquivosFuncoesModulo {
    <# 7.7 — arquivos do módulo que DEFINEM as funções: Privado\*.ps1 (fonte) ou o .psm1 (empacotado). #>
    param([Parameter(Mandatory = $true)][string]$Caminho)
    $m = Get-ModuloCodigo -Caminho $Caminho
    if (-not $m) { return @([IO.Path]::GetFullPath($Caminho)) }
    return @($m.Arquivos)
}

function Get-ArquivoDaFuncao {
    <# 7.7 — arquivo que define a função (o mesmo teste/ferramenta serve à fonte modular e ao pacote empacotado). #>
    param([Parameter(Mandatory = $true)][string]$Caminho, [Parameter(Mandatory = $true)][string]$Nome)
    foreach ($a in (Get-ArquivosCodigo -Caminho $Caminho -SemManifesto)) {
        $tk = $null; $er = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($a, [ref]$tk, [ref]$er)
        if ($ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $Nome }, $true)) { return $a }
    }
    return $null
}

function Get-TextoCodigo {
    param([Parameter(Mandatory = $true)][string]$Caminho)
    return ((Get-ArquivosCodigo -Caminho $Caminho -SemManifesto | ForEach-Object { [IO.File]::ReadAllText($_) }) -join "`r`n")
}

function Get-AstCodigo {
    <# AST do código inteiro. Erro de sintaxe em qualquer arquivo => exceção com o arquivo. #>
    param([Parameter(Mandatory = $true)][string]$Caminho)
    foreach ($a in (Get-ArquivosCodigo -Caminho $Caminho -SemManifesto)) {
        $tk = $null; $er = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($a, [ref]$tk, [ref]$er)
        if ($er.Count) { throw ("erro de sintaxe em {0}: L{1} {2}" -f [IO.Path]::GetFileName($a), $er[0].Extent.StartLineNumber, $er[0].Message) }
    }
    $tk = $null; $er = $null
    return [System.Management.Automation.Language.Parser]::ParseInput((Get-TextoCodigo -Caminho $Caminho), [ref]$tk, [ref]$er)
}

function Get-HashCodigo {
    param([Parameter(Mandatory = $true)][string]$Caminho)
    $arqs = @(Get-ArquivosCodigo -Caminho $Caminho)
    if ($arqs.Count -eq 1) { return (Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath $arqs[0] -Algorithm SHA256).Hash }
    $base = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($Caminho)).TrimEnd('\')
    $linhas = foreach ($a in $arqs) { '{0}|{1}' -f ([IO.Path]::GetFullPath($a).Substring($base.Length + 1) -replace '\\', '/'), (Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath $a -Algorithm SHA256).Hash }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return (($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($linhas -join "`n"))) | ForEach-Object { $_.ToString('X2') }) -join '') } finally { $sha.Dispose() }
}
