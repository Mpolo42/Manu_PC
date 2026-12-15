#Requires -Version 5.1
<# Regressao da refatoracao derivada da 7.12.0. Contadores sobre dados ficticios;
   fallback com todas as leituras, validacoes e efeitos dublados. Sem Windows/AD real. #>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [switch]$Detalhado
)
. (Join-Path $PSScriptRoot 'Harness.ps1')
$Script:H.Suite = 'Seguranca730'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('C', 'F') -Solicitados @('C', 'F')
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwseg730'

function Test-ContratoContadores730 {
    param($Obtido, [System.Collections.IDictionary]$Esperado)
    $nomes = @($Obtido.PSObject.Properties | ForEach-Object { $_.Name })
    if (($nomes -join '|') -cne (@($Esperado.Keys) -join '|')) { return $false }
    foreach ($k in $Esperado.Keys) { if ($Obtido.$k -isnot [int] -or $Obtido.$k -ne $Esperado[$k]) { return $false } }
    return $true
}
$Script:Itens730 = @(
    [pscustomobject]@{ Estado='Autorizado'; Acao='Removido'; SemPerfil=$false; Regra='Local180'; ADConsultado=$true; EstadoAD='Presente'; Elegivel=$true; PreSelecionado=$true; Selecionado=$true; Ramo='Local364'; Inventario='Registrado' },
    [pscustomobject]@{ Estado='NaoAutorizado'; Acao='Já ausente'; SemPerfil=$true; Regra='Local365'; ADConsultado=$true; EstadoAD='Falha'; Elegivel=$false; PreSelecionado=$false; Selecionado=$false; Ramo='Local270ForaAD'; Inventario='Inconsistente' },
    [pscustomobject]@{ Estado='Bloqueado'; Acao='Erro (simulação)'; SemPerfil=$false; Regra='AD9Meses'; ADConsultado=$false; EstadoAD='Erro'; Elegivel=$false; PreSelecionado=$false; Selecionado=$false; Ramo='Local364'; Inventario='SomenteRegistro' },
    [pscustomobject]@{ Estado='Indeterminado'; Acao='Erro (etapa Revalidacao)'; SemPerfil=$false; Regra='Local180'; ADConsultado=$false; EstadoAD='Timeout'; Elegivel=$false; PreSelecionado=$false; Selecionado=$false; Ramo=$null; Inventario='ForaDaRaiz'; ResultadoExecucao=[pscustomobject]@{ Etapas=[pscustomobject]@{ Efeito=[pscustomobject]@{ Estado='NaoIniciada' } } } },
    [pscustomobject]@{ Estado='Preservado'; Acao='Ausente (efeito não confirmado)'; SemPerfil=$true; Regra='Local365'; ADConsultado=$true; EstadoAD='AtivoRecente'; Elegivel=$true; PreSelecionado=$true; Selecionado=$false; Ramo='Local270ForaAD'; Inventario='PastaOrfa' },
    [pscustomobject]@{ Estado='ForaDoEscopo'; Acao='Simulado'; SemPerfil=$false; Regra=$null; ADConsultado=$false; EstadoAD='NaoConsultado'; Elegivel=$false; PreSelecionado=$false; Selecionado=$false; Ramo=$null; Inventario='Registrado' },
    [pscustomobject]@{ Estado='Autorizado'; Acao='Erro (etapa PosCondicao)'; SemPerfil=$false; Regra='Local180'; ADConsultado=$true; EstadoAD='AusenteComprovado'; Elegivel=$true; PreSelecionado=$true; Selecionado=$true; Ramo='Local270ForaAD'; Inventario='Registrado'; ResultadoExecucao=[pscustomobject]@{ Etapas=[pscustomobject]@{ Efeito=[pscustomobject]@{ Estado='Concluido' } } } },
    [pscustomobject]@{ Estado='NaoAvaliado'; Acao='nenhuma'; SemPerfil=$false; Regra=$null; ADConsultado=$false; EstadoAD='LocalConfirmada'; Elegivel=$false; PreSelecionado=$false; Selecionado=$false; Ramo=$null; Inventario='Registrado' }
)
$Script:EsperadoPlano730 = [ordered]@{ Perfis=6; ContasSemPerfil=2; Autorizados=2; NaoAutorizados=1; Candidatos=3; Bloqueados=1; Indeterminados=1; Desconhecidos=1; Preservados=1; ForaDoEscopo=1; Local180=3; AD9Meses=1; Local365=2; ConsultadosAD=4; AtivosAD=1; FalhasAD=1; Simulados=1; Removidos=1; Abortados=0; Falhas=3; JaAusentes=1; NaoConfirmados=2 }
$Script:Omitidos730 = @($null, [pscustomobject]@{ Categoria='Administrador' }, [pscustomobject]@{ Categoria='Servico' }, [pscustomobject]@{ Categoria='Sistema' }, [pscustomobject]@{ Categoria='outra' })
$Script:EsperadoSelecao730 = [ordered]@{ Visiveis=8; Elegiveis=3; Autorizados=2; NaoAutorizados=1; PreSelecionados=3; Selecionados=2; Bloqueados=1; Indeterminados=1; Preservados=1; Ramo364=1; Ramo270ForaAD=2; Omitidos=4; OmitidosAdministrador=1; OmitidosServico=1; OmitidosSistema=1; PastasOrfas=1; Inconsistentes=3; ADPresente=1; ADAusenteComprovado=1; LocalConfirmada=1; ADNaoConsultado=1; ADIndeterminado=2; Removidos=1; Simulados=1; Abortados=0; Falhas=3; JaAusentes=1; NaoConfirmados=2 }
Test-Caso -Id 'C1' -Tipo Contrato 'Contadores vazios mantem todos os campos, a ordem e inteiros zero; nulos/falsos sao ignorados' {
    $ok = $true
    foreach ($tipo in 'Plano', 'Selecao') {
        $esperado = [ordered]@{}
        $modelo = if ($tipo -eq 'Plano') { $Script:EsperadoPlano730 } else { $Script:EsperadoSelecao730 }
        foreach ($k in $modelo.Keys) { $esperado[$k] = 0 }
        $c = & ('Get-Contadores' + $tipo) -Itens @($null, $false, 0, '')
        if (-not (Test-ContratoContadores730 $c $esperado)) { $ok = $false }
    }
    $ok
}
Test-Caso -Id 'C2' -Tipo Regressao 'Plano misto distingue regras legadas, estados, simulacao exata, ja ausente e efeito nao confirmado' {
    Test-ContratoContadores730 (Get-ContadoresPlano -Itens $Script:Itens730) $Script:EsperadoPlano730
}
Test-Caso -Id 'C3' -Tipo Regressao 'Selecao distingue elegiveis por ramo, omitidos por categoria, AD, residuos e resultados' {
    Test-ContratoContadores730 (Get-ContadoresSelecao -Itens $Script:Itens730 -Omitidos $Script:Omitidos730) $Script:EsperadoSelecao730
}
Test-Caso -Id 'C4' -Tipo Regressao 'Contadores preservam os itens e omitidos, incluindo resultado tipado e escolhas do operador' {
    $antes = @($Script:Itens730, $Script:Omitidos730) | ConvertTo-Json -Depth 8 -Compress
    $null = Get-ContadoresPlano -Itens $Script:Itens730
    $null = Get-ContadoresSelecao -Itens $Script:Itens730 -Omitidos $Script:Omitidos730
    $depois = @($Script:Itens730, $Script:Omitidos730) | ConvertTo-Json -Depth 8 -Compress
    $antes -ceq $depois
}

function Invoke-FixturaFallback730 {
    param([string]$Leitura = 'Ausente', [string]$Preferencia = 'Continue', [string]$Negar = '', [switch]$Simular)
    $Script:Fb730 = @{ Leitura=$Leitura; Negar=$Negar; Arvores=0; Leituras=0; Logs=(New-Object System.Collections.ArrayList) }
    Set-Mock 'Write-Log' { param($Mensagem, $Nivel, [switch]$SemConsole) [void]$Script:Fb730.Logs.Add("[$Nivel] $Mensagem") }
    Set-Mock 'Assert-OperationAllowed' { param($Operacao, $Tipo) $Script:Fb730.Negar -ne 'Operacao' }
    Set-Mock 'Assert-CaminhoPerfil' { param($Caminho, $SidEsperado, [switch]$PermitirResiduoPreValidado) $Script:Fb730.Negar -ne 'Caminho' }
    Set-Mock 'Assert-NoUnsafeReparsePoint' { param($Caminho, $Rotulo) $Script:Fb730.Negar -ne 'Reparse' }
    Set-Mock 'Assert-NoUnsafeReparsePointChain' { param($Caminho, $Ancora, $Rotulo, [switch]$ConfirmarResolucao) $Script:Fb730.Negar -ne 'Cadeia' }
    Set-Mock 'Remove-ArvorePerfil' { param($Caminho, $Raiz, $Nivel) $Script:Fb730.Arvores++; [pscustomobject]@{ Removidos=2; Ignorados=1; Bytes=12.0 } }
    Set-Mock 'Test-Path' { [CmdletBinding()]param($LiteralPath)
        $Script:Fb730.Leituras++
        if ($Script:Fb730.Leitura -eq 'Presente') { return $true }
        if ($Script:Fb730.Leitura -eq 'Desconhecido') {
            $e = New-Object System.Management.Automation.ErrorRecord((New-Object UnauthorizedAccessException('ACL FICTICIA')), 'QAReadDenied730', [System.Management.Automation.ErrorCategory]::PermissionDenied, $LiteralPath)
            $PSCmdlet.WriteError($e)
        }
        $false
    }
    $ant = $ErrorActionPreference; $simAnt = $Script:Estado.Simulacao; $raizAnt = $Script:RaizPerfis
    $r = $null; $erro = $null
    try {
        $ErrorActionPreference = $Preferencia; $Script:Estado.Simulacao = [bool]$Simular; $Script:RaizPerfis = 'C:\Users'
        $r = Remove-UserProfileFallbackSafely -CaminhoPerfil 'C:\Users\pessoa.ficticia730' -SidEsperado 'S-1-5-21-9-9-9-1730' -Tipo 'Local' 2>$null
    } catch { $erro = $_.Exception.Message }
    finally {
        $ErrorActionPreference = $ant; $Script:Estado.Simulacao = $simAnt; $Script:RaizPerfis = $raizAnt
        Reset-TodosMocks
    }
    [pscustomobject]@{ Resultado=$r; Erro=$erro; Arvores=$Script:Fb730.Arvores; Leituras=$Script:Fb730.Leituras; Logs=@($Script:Fb730.Logs) }
}
Test-Caso -Id 'F1' -Tipo Regressao 'Fallback: operacao negada preserva o DTO incompleto e nao le nem remove a arvore' {
    $r = Invoke-FixturaFallback730 -Negar 'Operacao'
    (-not $r.Erro) -and $r.Resultado.Completo -eq $false -and $r.Resultado.Removidos -eq 0 -and $r.Arvores -eq 0 -and $r.Leituras -eq 0
}
Test-Caso -Id 'F2' -Tipo Regressao 'Fallback: caminho, reparse e cadeia negados impedem qualquer efeito e leitura final' {
    $ok = $true
    foreach ($nega in 'Caminho', 'Reparse', 'Cadeia') {
        $r = Invoke-FixturaFallback730 -Negar $nega
        if ($r.Erro -or $r.Resultado.Completo -ne $false -or $r.Arvores -ne 0 -or $r.Leituras -ne 0) { $ok = $false }
    }
    $ok
}
Test-Caso -Id 'F3' -Tipo Regressao 'Fallback: simulacao mantem Completo tipado e nao consulta nem remove a arvore' {
    $r = Invoke-FixturaFallback730 -Simular
    (-not $r.Erro) -and $r.Resultado.Completo -eq $true -and $r.Resultado.Removidos -eq 0 -and $r.Arvores -eq 0 -and $r.Leituras -eq 0 -and ($r.Logs -join '|') -match 'SIM'
}
Test-Caso -Id 'F4' -Tipo Positivo 'Fallback: ausencia comprovada marca Completo e conserva as quantidades retornadas pelo mecanismo' {
    $r = Invoke-FixturaFallback730
    (-not $r.Erro) -and $r.Resultado.Completo -eq $true -and $r.Resultado.Removidos -eq 2 -and $r.Resultado.Ignorados -eq 1 -and $r.Resultado.Bytes -eq 12 -and $r.Arvores -eq 1 -and $r.Leituras -eq 1
}
Test-Caso -Id 'F5' -Tipo Positivo 'Fallback: pasta presente impede Completo nas preferencias Continue e Stop' {
    $ok = $true
    foreach ($pref in 'Continue', 'Stop') {
        $r = Invoke-FixturaFallback730 -Leitura 'Presente' -Preferencia $pref
        if ($r.Erro -or $r.Resultado.Completo -ne $false -or $r.Arvores -ne 1 -or $r.Leituras -ne 1) { $ok = $false }
    }
    $ok
}
Test-Caso -Id 'F6' -Tipo Reproducao 'Fallback: PermissionDenied nao terminante com Continue nao e ausencia; DTO incompleto com diagnostico' {
    $r = Invoke-FixturaFallback730 -Leitura 'Desconhecido' -Preferencia 'Continue'
    (-not $r.Erro) -and $r.Resultado.Completo -eq $false -and $r.Arvores -eq 1 -and $r.Leituras -eq 1 -and ($r.Logs -join '|') -match 'leitura falhou: permissão negada' -and ($r.Logs -join '|') -match 'NÃO confirmada'
}
Test-Caso -Id 'F7' -Tipo Reproducao 'Fallback: PermissionDenied com Stop e capturado localmente; DTO incompleto e diagnostico, sem excecao' {
    $r = Invoke-FixturaFallback730 -Leitura 'Desconhecido' -Preferencia 'Stop'
    (-not $r.Erro) -and $r.Resultado.Completo -eq $false -and $r.Arvores -eq 1 -and $r.Leituras -eq 1 -and ($r.Logs -join '|') -match 'leitura falhou: permissão negada' -and ($r.Logs -join '|') -match 'NÃO confirmada'
}

Reset-TodosMocks
Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp
if ($Script:H.Falhou) { exit 1 }
exit 0
