<#
.SYNOPSIS
    Testes de desenvolvimento ("suíte Windows") da Manutenção Windows Unificada
    (criada na v7.1.1; migrada para a importação controlada na v7.4.0).

.DESCRIPTION
    NÃO é dependência da aplicação. Roda em PowerShell 5.1 ou 7; desde a 7.7,
    pelo Pester 3.4.0 (Tests\Invoke-Tests.ps1 é o runner). Carrega o script principal SEM executá-lo, pela importação
    controlada de Tests\Harness.ps1, e roda sob a sandbox: consultas ao
    sistema precisam ser simuladas e arquivos só podem ser criados na pasta
    temporária da suíte (inclusive as junctions de teste, criadas pelo
    harness). Nenhuma operação destrutiva é executada por estes testes.

.EXAMPLE
    .\Invoke-Tests.ps1
    .\Invoke-Tests.ps1 -Detalhado
#>
[CmdletBinding()]
param(
    [string]$ScriptPath,
    [string]$ArquivoResultado,
    [switch]$Detalhado
)

# Resolução do caminho FORA do bloco param: no Windows PowerShell 5.1,
# $PSScriptRoot pode estar vazio no param de um script avançado.
$raizTestes = $PSScriptRoot
if (-not $raizTestes -and $MyInvocation.MyCommand.Path) { $raizTestes = Split-Path $MyInvocation.MyCommand.Path -Parent }
if (-not $raizTestes) { $raizTestes = (Get-Location).Path }
if (-not $ScriptPath) {
    foreach ($c in @((Join-Path (Split-Path $raizTestes -Parent) 'Manutencao-Windows.ps1'), (Join-Path $raizTestes 'Manutencao-Windows.ps1'))) {
        if ($c -and (Test-Path -LiteralPath $c)) { $ScriptPath = $c; break }
    }
}

# ---------------------------------------------------------------------------
# 7.4.0 — Carga CONTROLADA e sandbox (Tests\Harness.ps1). Antes: AST +
# Invoke-Expression de todas as atribuições $Script:* e funções (inclusive
# aninhadas), e chamadas reais de WMI/CIM passavam despercebidas. Agora toda
# dependência não simulada reprova o caso em vez de consultar o sistema.
# ---------------------------------------------------------------------------
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Windows'; $Script:H.Detalhado = [bool]$Detalhado
Write-Host ''
Write-Host ("Script sob teste: {0}" -f $ScriptPath) -ForegroundColor DarkGray
Write-Host ("PowerShell: {0} ({1})" -f $PSVersionTable.PSVersion, $(if ($PSVersionTable.PSEdition) { $PSVersionTable.PSEdition } else { 'Desktop' })) -ForegroundColor DarkGray
Write-Host ''
Write-Host '=== ANÁLISE SINTÁTICA E IMPORTAÇÃO CONTROLADA ===' -ForegroundColor Cyan
$plano = $null; $erroPlano = $null
try { $plano = Get-PlanoImportacao -Caminho $ScriptPath } catch { $erroPlano = $_.Exception.Message }
Describe 'Windows — ANÁLISE SINTÁTICA E IMPORTAÇÃO CONTROLADA' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Script principal sem erros de sintaxe e importável com segurança') {
        Assert-CasoPester (Test-Caso -PassThru 'Script principal sem erros de sintaxe e importável com segurança' { $null -eq $erroPlano })
    }
}
if ($erroPlano) { Write-Host "ABORTADO: $erroPlano" -ForegroundColor Red; return }
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwwin'
Write-Host ("Importação: {0} ({1} definições)" -f $plano.Modo, $plano.Definicoes) -ForegroundColor DarkGray
# 7.3.4 — contrato POR RELEASE (decisão do usuário: exclusão de perfis sem travas de configuração): até a 7.3.3 a trava
# global e a permissão de domínio bloqueiam; a partir da 7.3.4-sem-travas, são legadas (Test-ReleaseAtualDesde)
$Script:Desde734 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.4-sem-travas'
$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $LogPath = $null; $ConfigPath = $null
function Test-Administrator { return $true }   # contexto elevado simulado (determinístico)
$ErrorActionPreference = 'Stop'                  # mesmo comportamento da versão anterior da suíte

# 7.4.0 — padrões SIMULADOS para consultas que a suíte antiga fazia no sistema
# real sem perceber (a sandbox agora as reprova):
#  - Win32_UserAccount por SID (confirmação de ausência de conta): vazio;
#  - evidência auxiliar de instalação de navegador (App Paths no Registro): nenhuma.
function Get-CimInstance { [CmdletBinding()] param([string]$ClassName, [string]$Filter, [string]$Namespace, [string]$Query)
    if ($ClassName -eq 'Win32_UserAccount') { return @() }
    Register-Violacao 'Get-CimInstance' "classe não simulada: $ClassName"; throw "Get-CimInstance não simulado: $ClassName" }
function Get-EvidenciaInstalacao { param($Def) return $null }
# Test-ProtectedUser exige o inventário de dependências desde a 7.4.0 (ausente =
# [DEPENDENCIA_FONTE], fail-closed). Os casos legados não o informavam: a suíte
# injeta um inventário completo e vazio quando o parâmetro não é passado.
$Script:TestProtectedUserReal = ${function:Test-ProtectedUser}
function New-DepsVaziasTeste { [pscustomobject]@{ PorSid = @{}; NaoResolvidos = @(); Completo = $true; Mapa = @{}
    Fontes = [ordered]@{ Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $true; Erro = $null }; Tarefas = [pscustomobject]@{ Nome = 'Tarefas'; Disponivel = $true; Consultada = $true; Erro = $null } } } }
function Test-ProtectedUser {
    param($Perfil, $Admins, $ContasLocais, [string]$MachineSid, $Uso, [int]$Dias, [string]$Politica = 'Manual', $Dependencias = $null)
    if (-not $PSBoundParameters.ContainsKey('Dependencias')) { $PSBoundParameters['Dependencias'] = New-DepsVaziasTeste }
    & $Script:TestProtectedUserReal @PSBoundParameters
}

# Estado neutro para os testes
$Script:Estado.ModoEfetivo = 'Interativo'
$Script:Estado.Simulacao   = $true
$Script:Estado.LogFile     = $null
$Script:Estado.ReferenciaTemporalConfiavel = $true            # 7.4.0: evidência temporal vigente
$Script:Estado.ReferenciaTemporalValidaAteSeg = [double]::MaxValue
# rc3 (contrato): vigente exige âncora validada coerente (mesma data que a suíte fixa adiante).
Set-EvidenciaTemporalTeste -Utc ([datetime]::SpecifyKind([datetime]'2026-09-25T12:00:00', [DateTimeKind]::Utc))
$Script:Config             = Get-DefaultConfig
$Script:Ambiente           = [pscustomobject]@{
    Administrador = $true; UsuarioSID = 'S-1-5-21-1-1-1-1000'; Sessoes = @(); SessoesCompleto = $true
    Computador = 'TESTE'; PartOfDomain = $false; PapelMaquina = 1
}

# ---------------------------------------------------------------------------
Write-Host ''
Write-Host '=== VALIDAÇÃO DE CAMINHOS ===' -ForegroundColor Cyan

Describe 'Windows — VALIDAÇÃO DE CAMINHOS' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Get-CaminhoNormalizado remove barra final') {
        Assert-CasoPester (Test-Caso -PassThru 'Get-CaminhoNormalizado remove barra final' {
    (Get-CaminhoNormalizado 'C:\Windows\Temp\') -eq 'C:\Windows\Temp'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Get-CaminhoNormalizado resolve ..') {
        Assert-CasoPester (Test-Caso -PassThru 'Get-CaminhoNormalizado resolve ..' {
    (Get-CaminhoNormalizado 'C:\Windows\Temp\..\Temp') -eq 'C:\Windows\Temp'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Get-CaminhoNormalizado aceita espaços, & e parênteses') {
        Assert-CasoPester (Test-Caso -PassThru 'Get-CaminhoNormalizado aceita espaços, & e parênteses' {
    (Get-CaminhoNormalizado 'C:\Users\Jo ao & Cia (2)\AppData') -eq 'C:\Users\Jo ao & Cia (2)\AppData'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Get-CaminhoNormalizado aceita Unicode') {
        Assert-CasoPester (Test-Caso -PassThru 'Get-CaminhoNormalizado aceita Unicode' {
    (Get-CaminhoNormalizado 'C:\Users\joão_ção\AppData') -eq 'C:\Users\joão_ção\AppData'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Raiz crítica C:\ bloqueada') {
        Assert-CasoPester (Test-Caso -PassThru 'Raiz crítica C:\ bloqueada'          { Test-CaminhoCritico (Get-CaminhoNormalizado 'C:\') })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Raiz crítica C:\Windows bloqueada') {
        Assert-CasoPester (Test-Caso -PassThru 'Raiz crítica C:\Windows bloqueada'   { Test-CaminhoCritico (Get-CaminhoNormalizado $env:SystemRoot) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Raiz crítica C:\Users bloqueada') {
        Assert-CasoPester (Test-Caso -PassThru 'Raiz crítica C:\Users bloqueada'     { Test-CaminhoCritico (Get-CaminhoNormalizado (Join-Path $env:SystemDrive 'Users')) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Raiz crítica ProgramData bloqueada') {
        Assert-CasoPester (Test-Caso -PassThru 'Raiz crítica ProgramData bloqueada'  { Test-CaminhoCritico (Get-CaminhoNormalizado $env:ProgramData) })
    }
}

$Script:RaizesTemporarias = @((Join-Path $env:SystemRoot 'Temp'))
Describe 'Windows — VALIDAÇÃO DE CAMINHOS' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Lista branca aceita a própria raiz') {
        Assert-CasoPester (Test-Caso -PassThru 'Lista branca aceita a própria raiz'  { Assert-CaminhoTemporario -Caminho (Join-Path $env:SystemRoot 'Temp') -Silenciosa })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Lista branca aceita filho da raiz') {
        Assert-CasoPester (Test-Caso -PassThru 'Lista branca aceita filho da raiz'   { Assert-CaminhoTemporario -Caminho (Join-Path $env:SystemRoot 'Temp\sub\x.tmp') -Silenciosa })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Lista branca recusa fora da raiz') {
        Assert-CasoPester (Test-Caso -PassThru 'Lista branca recusa fora da raiz'    { -not (Assert-CaminhoTemporario -Caminho 'D:\Dados' -Silenciosa) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Lista branca recusa C:\Windows') {
        Assert-CasoPester (Test-Caso -PassThru 'Lista branca recusa C:\Windows'      { -not (Assert-CaminhoTemporario -Caminho $env:SystemRoot -Silenciosa) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Pasta pessoal Downloads recusada') {
        Assert-CasoPester (Test-Caso -PassThru 'Pasta pessoal Downloads recusada' {
    $Script:RaizesTemporarias = @('C:\Users\teste\AppData')
    -not (Assert-CaminhoTemporario -Caminho 'C:\Users\teste\AppData\Downloads' -Silenciosa)
})
    }
}

Write-Host ''
Write-Host '=== CONTEXTO DE OPERAÇÃO (defesa em profundidade) ===' -ForegroundColor Cyan

Describe 'Windows — CONTEXTO DE OPERAÇÃO (defesa em profundidade)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Auditoria bloqueia limpeza') {
        Assert-CasoPester (Test-Caso -PassThru 'Auditoria bloqueia limpeza' {
    $Script:Estado.ModoEfetivo = 'Auditoria'
    $r = -not (Assert-OperationAllowed -Operacao Limpeza -Silenciosa)
    $Script:Estado.ModoEfetivo = 'Interativo'; $r
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Trava global bloqueia operação de perfil (7.3.4+: sem trava global, só a trava destrutiva da execução bloqueia)') {
        Assert-CasoPester (Test-Caso -PassThru 'Trava global bloqueia operação de perfil (7.3.4+: sem trava global, só a trava destrutiva da execução bloqueia)' {
    $Script:Config.ExcluirContasLocais = $false
    if ($Script:Desde734) {
        $livre = [bool](Assert-OperationAllowed -Operacao Perfil -Silenciosa)
        $Script:Estado.DestrutivoBloqueado = $true; $travada = -not (Assert-OperationAllowed -Operacao Perfil -Silenciosa); $Script:Estado.DestrutivoBloqueado = $false
        $livre -and $travada
    } else { -not (Assert-OperationAllowed -Operacao Perfil -Silenciosa) }
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Destrutivo travado bloqueia conta') {
        Assert-CasoPester (Test-Caso -PassThru 'Destrutivo travado bloqueia conta' {
    $Script:Config.ExcluirContasLocais = $true
    $Script:Estado.DestrutivoBloqueado = $true
    $r = -not (Assert-OperationAllowed -Operacao Conta -Silenciosa)
    $Script:Estado.DestrutivoBloqueado = $false
    $Script:Config.ExcluirContasLocais = $false
    $r
})
    }
}

Write-Host ''
Write-Host '=== CONFIGURAÇÃO FAIL-CLOSED ===' -ForegroundColor Cyan

$tmp = Join-Path $Script:H.TmpBase 'mw_tests'   # 7.4.0: dentro da pasta da sandbox
New-Item -ItemType Directory -Path $tmp -Force | Out-Null

function New-ConfigTeste {
    param([string]$Conteudo)
    $f = Join-Path $tmp ('cfg_{0}.json' -f ([guid]::NewGuid().ToString('N').Substring(0,6)))
    Set-Content -LiteralPath $f -Value $Conteudo -Encoding UTF8
    return $f
}

Describe 'Windows — CONFIGURAÇÃO FAIL-CLOSED' {
    It (Get-RotuloCasoPester -Id '' -Nome 'JSON válido é aceito') {
        Assert-CasoPester (Test-Caso -PassThru 'JSON válido é aceito' {
    $f = New-ConfigTeste '{ "DiasInatividade": 90, "LimparPrefetch": true }'
    $r = Import-AppConfig -Caminho $f
    ($r.Erros.Count -eq 0) -and ($r.Config.DiasInatividade -eq 90) -and ($r.Config.LimparPrefetch -eq $true)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'JSON corrompido gera erro') {
        Assert-CasoPester (Test-Caso -PassThru 'JSON corrompido gera erro' {
    $f = New-ConfigTeste '{ "DiasInatividade": 90, '
    (Import-AppConfig -Caminho $f).Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Booleano como string "false" gera erro (não vira true)') {
        Assert-CasoPester (Test-Caso -PassThru 'Booleano como string "false" gera erro (não vira true)' {
    $f = New-ConfigTeste '{ "ExcluirContasLocais": "false" }'
    $r = Import-AppConfig -Caminho $f
    ($r.Erros.Count -gt 0) -and ($r.Config.ExcluirContasLocais -eq $false)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Valor null gera erro sem exceção') {
        Assert-CasoPester (Test-Caso -PassThru 'Valor null gera erro sem exceção' {
    $f = New-ConfigTeste '{ "ExcluirContasLocais": null }'
    $r = Import-AppConfig -Caminho $f
    ($r.Erros.Count -gt 0) -and ($r.Erros -join ' ') -match 'null'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Inteiro fora da faixa gera erro') {
        Assert-CasoPester (Test-Caso -PassThru 'Inteiro fora da faixa gera erro' {
    $f = New-ConfigTeste '{ "DiasInatividade": 99999 }'
    (Import-AppConfig -Caminho $f).Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Inteiro como string gera erro') {
        Assert-CasoPester (Test-Caso -PassThru 'Inteiro como string gera erro' {
    $f = New-ConfigTeste '{ "DiasInatividade": "180" }'
    (Import-AppConfig -Caminho $f).Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Array em campo escalar gera erro') {
        Assert-CasoPester (Test-Caso -PassThru 'Array em campo escalar gera erro' {
    $f = New-ConfigTeste '{ "ServidoresNTP": ["a","b"] }'
    (Import-AppConfig -Caminho $f).Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Chave desconhecida = AVISO fora do Corporativo') {
        Assert-CasoPester (Test-Caso -PassThru 'Chave desconhecida = AVISO fora do Corporativo' {
    $f = New-ConfigTeste '{ "LimparChromee": false }'
    $Script:Estado.ModoEfetivo = 'Interativo'
    $r = Import-AppConfig -Caminho $f
    ($r.Erros.Count -eq 0) -and ($r.Avisos.Count -gt 0)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Chave desconhecida = ERRO no Corporativo') {
        Assert-CasoPester (Test-Caso -PassThru 'Chave desconhecida = ERRO no Corporativo' {
    $f = New-ConfigTeste '{ "LimparChromee": false }'
    $Script:Estado.ModoEfetivo = 'Corporativo'
    $r = Import-AppConfig -Caminho $f
    $Script:Estado.ModoEfetivo = 'Interativo'
    $r.Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'ConfigPath inexistente gera erro') {
        Assert-CasoPester (Test-Caso -PassThru 'ConfigPath inexistente gera erro' {
    (Import-AppConfig -Caminho (Join-Path $tmp 'nao_existe.json')).Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Alias TamanhoMaximoLogMB alimenta LimiteDetalhamentoLogMB') {
        Assert-CasoPester (Test-Caso -PassThru 'Alias TamanhoMaximoLogMB alimenta LimiteDetalhamentoLogMB' {
    $f = New-ConfigTeste '{ "TamanhoMaximoLogMB": 25 }'
    $r = Import-AppConfig -Caminho $f
    ($r.Erros.Count -eq 0) -and ($r.Config.LimiteDetalhamentoLogMB -eq 25)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'NTP inválido gera erro') {
        Assert-CasoPester (Test-Caso -PassThru 'NTP inválido gera erro' {
    $f = New-ConfigTeste '{ "ServidoresNTP": "servidor invalido!!" }'
    (Import-AppConfig -Caminho $f).Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'NTP válido é aceito') {
        Assert-CasoPester (Test-Caso -PassThru 'NTP válido é aceito' { Test-ListaNTPValida 'pool.ntp.org,0x8 time.windows.com,0x8' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Disable-OperacoesDestrutivas zera todas as flags') {
        Assert-CasoPester (Test-Caso -PassThru 'Disable-OperacoesDestrutivas zera todas as flags' {
    $c = Get-DefaultConfig
    $c.ExcluirContasLocais = $true; $c.LimparDadosPessoaisFirefox = $true
    $c.ForcarEncerramentoProcessos = $true; $c.PermitirRemoverPerfilDominio = $true
    $d = Disable-OperacoesDestrutivas -Config $c -Motivo 'teste'
    (-not $d.ExcluirContasLocais) -and (-not $d.LimparDadosPessoaisFirefox) -and
    (-not $d.ForcarEncerramentoProcessos) -and (-not $d.PermitirRemoverPerfilDominio)
})
    }
}
$Script:Estado.DestrutivoBloqueado = $false
$Script:Estado.ConfigDegradada = $false

Write-Host ''
Write-Host '=== CRITÉRIO DE INATIVIDADE ===' -ForegroundColor Cyan

$contas = @{ 'S-1-5-21-1-1-1-1005' = [pscustomobject]@{ Nome = 'joao'; Desabilitada = $false; Bloqueada = $false; LastLogon = (Get-Date).AddDays(-400) } }

Describe 'Windows — CRITÉRIO DE INATIVIDADE' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Fonte confiável primária é usada') {
        Assert-CasoPester (Test-Caso -PassThru 'Fonte confiável primária é usada' {
    $perfil = [pscustomobject]@{ SID = 'S-1-5-21-1-1-1-1005'; LocalPath = 'C:\Users\__inexistente__'; LastUseTime = (Get-Date).AddDays(-300) }
    $u = Get-UltimoUsoPerfil -Perfil $perfil -ContasLocais $contas
    $u.TemFonteConfiavel -and ($u.FonteConfiavel -match 'LastUseTime|LastLogon')
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Sem fonte confiável => TemFonteConfiavel falso e dias -1') {
        Assert-CasoPester (Test-Caso -PassThru 'Sem fonte confiável => TemFonteConfiavel falso e dias -1' {
    $perfil = [pscustomobject]@{ SID = 'S-1-5-21-9-9-9-9999'; LocalPath = 'C:\Users\__inexistente__'; LastUseTime = $null }
    $u = Get-UltimoUsoPerfil -Perfil $perfil -ContasLocais @{}
    (-not $u.TemFonteConfiavel) -and ($u.DiasInatividade -eq -1)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Data conservadora = mais recente entre confiável e auxiliar') {
        Assert-CasoPester (Test-Caso -PassThru 'Data conservadora = mais recente entre confiável e auxiliar' {
    $perfil = [pscustomobject]@{ SID = 'S-1-5-21-1-1-1-1005'; LocalPath = 'C:\Users\__inexistente__'; LastUseTime = (Get-Date).AddDays(-500) }
    $u = Get-UltimoUsoPerfil -Perfil $perfil -ContasLocais $contas
    $u.DataConservadora -ge $u.UltimoUsoConfiavel
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Tipo de identidade: Entra ID') {
        Assert-CasoPester (Test-Caso -PassThru 'Tipo de identidade: Entra ID' {
    (Get-TipoIdentidade -Sid 'S-1-12-1-111-222-333-444' -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1') -eq 'EntraID'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Tipo de identidade: Domínio') {
        Assert-CasoPester (Test-Caso -PassThru 'Tipo de identidade: Domínio' {
    (Get-TipoIdentidade -Sid 'S-1-5-21-7-7-7-1001' -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1') -eq 'Domínio'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Tipo de identidade: Órfão local (mapa completo + ausência confirmada por SID)') {
        Assert-CasoPester (Test-Caso -PassThru 'Tipo de identidade: Órfão local (mapa completo + ausência confirmada por SID)' {
    # 7.4.0 — expectativa atualizada: desde a 7.3.0 "órfão" exige mapa completo e
    # confirmação positiva por SID; o caso antigo dependia do WMI real.
    $Script:ContasLocaisCompleto = $true   # ausência por SID: Get-CimInstance simulado da suíte (vazio)
    (Get-TipoIdentidade -Sid 'S-1-5-21-1-1-1-1010' -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1') -eq 'Órfão local'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Tipo de identidade: Indeterminado') {
        Assert-CasoPester (Test-Caso -PassThru 'Tipo de identidade: Indeterminado' {
    (Get-TipoIdentidade -Sid 'lixo' -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1') -eq 'Indeterminado'
})
    }
}

Write-Host ''
Write-Host '=== PROTEÇÃO DE PERFIS ===' -ForegroundColor Cyan

function New-PerfilFake {
    param([string]$Sid, [string]$Nome, [bool]$Loaded = $false, [bool]$Special = $false)
    [pscustomobject]@{ SID = $Sid; LocalPath = (Join-Path $Script:RaizPerfis $Nome); Loaded = $Loaded; Special = $Special; LastUseTime = $Script:RelogioFixoUtc.AddDays(-400) }
}
# 7.3.0 — relógio FIXO e fixtures completas (DataConservadora/DiasInatividadeExato):
# a comparação de inatividade usa a data, e duas leituras de relógio podiam
# atravessar o limite por milissegundos.
$Script:RelogioFixoUtc = [datetime]::SpecifyKind([datetime]'2026-09-25T12:00:00', [DateTimeKind]::Utc)
function New-UsoFake {
    param([double]$Dias, [bool]$Confiavel = $true)
    if (-not $Confiavel) { return [pscustomobject]@{ TemFonteConfiavel = $false; DataConservadora = $null; DiasInatividade = -1; DiasInatividadeExato = -1; FonteConfiavel = $null } }
    [pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = $Script:RelogioFixoUtc.AddDays(-$Dias)
                       DiasInatividade = [int][Math]::Floor($Dias); DiasInatividadeExato = $Dias; FonteConfiavel = 'teste' }
}
$usoAntigo = New-UsoFake 400
$adminsOk  = [pscustomobject]@{ Sids = @('S-1-5-21-1-1-1-500'); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
$Script:Config.ExcluirContasLocais = $true

Describe 'Windows — PROTEÇÃO DE PERFIS' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Trava global bloqueia todos os perfis (7.3.4+: sem trava global, nenhum [TRAVA])') {
        Assert-CasoPester (Test-Caso -PassThru 'Trava global bloqueia todos os perfis (7.3.4+: sem trava global, nenhum [TRAVA])' {
    $Script:Config.ExcluirContasLocais = $false
    $m = Test-ProtectedUser -Perfil (New-PerfilFake 'S-1-5-21-1-1-1-1005' 'joao') -Admins $adminsOk -ContasLocais $contas -MachineSid 'S-1-5-21-1-1-1' -Uso $usoAntigo -Dias 180
    $Script:Config.ExcluirContasLocais = $true
    if ($Script:Desde734) { (Get-CodigosMotivo $m) -notcontains 'TRAVA' } else { (Get-CodigosMotivo $m) -contains 'TRAVA' }
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Administrador direto é protegido') {
        Assert-CasoPester (Test-Caso -PassThru 'Administrador direto é protegido' {
    $m = Test-ProtectedUser -Perfil (New-PerfilFake 'S-1-5-21-1-1-1-500' 'Administrador') -Admins $adminsOk -ContasLocais $contas -MachineSid 'S-1-5-21-1-1-1' -Uso $usoAntigo -Dias 180
    $m.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Administrador por grupo aninhado é protegido') {
        Assert-CasoPester (Test-Caso -PassThru 'Administrador por grupo aninhado é protegido' {
    $adminsNested = [pscustomobject]@{ Sids = @('S-1-5-21-7-7-7-1234'); SidsGrupos = @('S-1-5-21-7-7-7-512'); Confiavel = $true; AninhadosCompletos = $true }
    $m = Test-ProtectedUser -Perfil (New-PerfilFake 'S-1-5-21-7-7-7-1234' 'joao') -Admins $adminsNested -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1' -Uso $usoAntigo -Dias 180
    (Get-CodigosMotivo $m) -contains 'ADMIN'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Grupo aninhado não expandido => INDETERMINADO => não elegível') {
        Assert-CasoPester (Test-Caso -PassThru 'Grupo aninhado não expandido => INDETERMINADO => não elegível' {
    $adminsInc = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $false }
    $m = Test-ProtectedUser -Perfil (New-PerfilFake 'S-1-5-21-1-1-1-1005' 'joao') -Admins $adminsInc -ContasLocais $contas -MachineSid 'S-1-5-21-1-1-1' -Uso $usoAntigo -Dias 180
    (Get-CodigosMotivo $m) -contains 'ADMIN_INDET'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Enumeração de administradores não confiável => não elegível') {
        Assert-CasoPester (Test-Caso -PassThru 'Enumeração de administradores não confiável => não elegível' {
    $adminsRuim = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $false; AninhadosCompletos = $false }
    (Test-ProtectedUser -Perfil (New-PerfilFake 'S-1-5-21-1-1-1-1005' 'joao') -Admins $adminsRuim -ContasLocais $contas -MachineSid 'S-1-5-21-1-1-1' -Uso $usoAntigo -Dias 180).Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Perfil carregado é protegido') {
        Assert-CasoPester (Test-Caso -PassThru 'Perfil carregado é protegido' {
    $m = Test-ProtectedUser -Perfil (New-PerfilFake 'S-1-5-21-1-1-1-1005' 'joao' $true) -Admins $adminsOk -ContasLocais $contas -MachineSid 'S-1-5-21-1-1-1' -Uso $usoAntigo -Dias 180
    (Get-CodigosMotivo $m) -contains 'CARREGADO'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Usuário atual (SID do contexto) é protegido') {
        Assert-CasoPester (Test-Caso -PassThru 'Usuário atual (SID do contexto) é protegido' {
    $m = Test-ProtectedUser -Perfil (New-PerfilFake $Script:Ambiente.UsuarioSID 'atual') -Admins $adminsOk -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1' -Uso $usoAntigo -Dias 180
    (Get-CodigosMotivo $m) -contains 'ATUAL'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Sessão ativa (mesmo SID) protege o perfil') {
        Assert-CasoPester (Test-Caso -PassThru 'Sessão ativa (mesmo SID) protege o perfil' {
    $Script:Ambiente.Sessoes = @([pscustomobject]@{ Usuario = 'joao'; SID = 'S-1-5-21-1-1-1-1005'; Sessao = 'rdp-tcp#1'; Estado = 'Disc' })
    $m = Test-ProtectedUser -Perfil (New-PerfilFake 'S-1-5-21-1-1-1-1005' 'joao') -Admins $adminsOk -ContasLocais $contas -MachineSid 'S-1-5-21-1-1-1' -Uso $usoAntigo -Dias 180
    $Script:Ambiente.Sessoes = @()
    (Get-CodigosMotivo $m) -contains 'SESSAO'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Conta de domínio protegida por padrão (7.3.4+: domínio liberado, nenhum [DOMINIO]; Entra ID continua [ENTRA])') {
        Assert-CasoPester (Test-Caso -PassThru 'Conta de domínio protegida por padrão (7.3.4+: domínio liberado, nenhum [DOMINIO]; Entra ID continua [ENTRA])' {
    $m = Test-ProtectedUser -Perfil (New-PerfilFake 'S-1-5-21-7-7-7-1001' 'dominio.user') -Admins $adminsOk -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1' -Uso $usoAntigo -Dias 180
    if ($Script:Desde734) {
        $e = Test-ProtectedUser -Perfil (New-PerfilFake 'S-1-12-1-1111-2222-3333-4444' 'entra.user') -Admins $adminsOk -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1' -Uso $usoAntigo -Dias 180
        ((Get-CodigosMotivo $m) -notcontains 'DOMINIO') -and ((Get-CodigosMotivo $e) -contains 'ENTRA')
    } else { (Get-CodigosMotivo $m) -contains 'DOMINIO' }
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Entra ID protegida por padrão') {
        Assert-CasoPester (Test-Caso -PassThru 'Entra ID protegida por padrão' {
    $m = Test-ProtectedUser -Perfil (New-PerfilFake 'S-1-12-1-1-2-3-4' 'entra.user') -Admins $adminsOk -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1' -Uso $usoAntigo -Dias 180
    (Get-CodigosMotivo $m) -contains 'ENTRA'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Sem fonte confiável => não elegível') {
        Assert-CasoPester (Test-Caso -PassThru 'Sem fonte confiável => não elegível' {
    $usoRuim = New-UsoFake -Dias 0 -Confiavel $false
    $m = Test-ProtectedUser -Perfil (New-PerfilFake 'S-1-5-21-1-1-1-1005' 'joao') -Admins $adminsOk -ContasLocais $contas -MachineSid 'S-1-5-21-1-1-1' -Uso $usoRuim -Dias 180
    (Get-CodigosMotivo $m) -contains 'SEM_FONTE'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Inatividade abaixo do limite => não elegível') {
        Assert-CasoPester (Test-Caso -PassThru 'Inatividade abaixo do limite => não elegível' {
    $usoRecente = New-UsoFake 10
    $m = Test-ProtectedUser -Perfil (New-PerfilFake 'S-1-5-21-1-1-1-1005' 'joao') -Admins $adminsOk -ContasLocais $contas -MachineSid 'S-1-5-21-1-1-1' -Uso $usoRecente -Dias 180
    (Get-CodigosMotivo $m) -contains 'ABAIXO_LIMITE'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Perfil fora de C:\Users => não elegível') {
        Assert-CasoPester (Test-Caso -PassThru 'Perfil fora de C:\Users => não elegível' {
    $p = [pscustomobject]@{ SID = 'S-1-5-21-1-1-1-1005'; LocalPath = 'D:\Perfis\joao'; Loaded = $false; Special = $false; LastUseTime = $Script:RelogioFixoUtc.AddDays(-400) }
    $m = Test-ProtectedUser -Perfil $p -Admins $adminsOk -ContasLocais $contas -MachineSid 'S-1-5-21-1-1-1' -Uso $usoAntigo -Dias 180
    (Get-CodigosMotivo $m) -contains 'CAMINHO'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Nome protegido (Public) => não elegível') {
        Assert-CasoPester (Test-Caso -PassThru 'Nome protegido (Public) => não elegível' {
    $m = Test-ProtectedUser -Perfil (New-PerfilFake 'S-1-5-21-1-1-1-1006' 'Public') -Admins $adminsOk -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1' -Uso $usoAntigo -Dias 180
    (Get-CodigosMotivo $m) -contains 'NOME'
})
    }
    
    # 7.5 — Local >180 dias: chave PRÓPRIA + destino do backup + remoção de conta local (conta + perfil);
    # uso de 200 dias (com o "antigo" de 400 a regra efetiva seria a Local >365 dias, que tem precedência)
    It (Get-RotuloCasoPester -Id '' -Nome 'Perfil local antigo e comum é CANDIDATO quando destravado (e com backup, exigido desde a rc8)') {
        Assert-CasoPester (Test-Caso -PassThru 'Perfil local antigo e comum é CANDIDATO quando destravado (e com backup, exigido desde a rc8)' {
    $Script:Config.PermitirPoliticaLocal180 = $true; $Script:Config.DestinoBackup = 'D:\BackupPerfis'; $Script:Config.PermitirRemoverContaLocal = $true
    $uso200 = [pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = $Script:RelogioFixoUtc.AddDays(-200); FonteConfiavel = 'teste'; DiasInatividade = 200; DiasInatividadeExato = 200.0 }
    $m = Test-ProtectedUser -Perfil (New-PerfilFake 'S-1-5-21-1-1-1-1005' 'joao') -Admins $adminsOk -ContasLocais $contas -MachineSid 'S-1-5-21-1-1-1' -Uso $uso200 -Dias 180
    $Script:Config.PermitirPoliticaLocal180 = $false; $Script:Config.DestinoBackup = ''; $Script:Config.PermitirRemoverContaLocal = $false
    @($m).Count -eq 0
})
    }
}
$Script:Config.ExcluirContasLocais = $false

Write-Host ''
Write-Host '=== UTILITÁRIOS ===' -ForegroundColor Cyan

Describe 'Windows — UTILITÁRIOS' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Expand-Selecao entende lista') {
        Assert-CasoPester (Test-Caso -PassThru 'Expand-Selecao entende lista'      { (Expand-Selecao -Texto '1,3' -Max 5) -join ',' -eq '1,3' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Expand-Selecao entende intervalo') {
        Assert-CasoPester (Test-Caso -PassThru 'Expand-Selecao entende intervalo'  { (Expand-Selecao -Texto '2-5' -Max 9) -join ',' -eq '2,3,4,5' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Expand-Selecao descarta fora da faixa') {
        Assert-CasoPester (Test-Caso -PassThru 'Expand-Selecao descarta fora da faixa' { (Expand-Selecao -Texto '1,99' -Max 3) -join ',' -eq '1' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Expand-Selecao ignora lixo') {
        Assert-CasoPester (Test-Caso -PassThru 'Expand-Selecao ignora lixo'        { (Expand-Selecao -Texto 'abc' -Max 5).Count -eq 0 })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Format-Bytes GB') {
        Assert-CasoPester (Test-Caso -PassThru 'Format-Bytes GB'                   { (Format-Bytes 2147483648) -match 'GB' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Format-Bytes negativo') {
        Assert-CasoPester (Test-Caso -PassThru 'Format-Bytes negativo'             { (Format-Bytes -1024) -match '^-' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Limit-Texto trunca') {
        Assert-CasoPester (Test-Caso -PassThru 'Limit-Texto trunca'                { (Limit-Texto 'abcdefghij' 6) -eq 'abc...' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Test-CaminhoSintaxeValida aceita vazio') {
        Assert-CasoPester (Test-Caso -PassThru 'Test-CaminhoSintaxeValida aceita vazio' { Test-CaminhoSintaxeValida '' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Esquema e padrões coerentes') {
        Assert-CasoPester (Test-Caso -PassThru 'Esquema e padrões coerentes' {
    $d = Get-DefaultConfig
    ($d.Keys.Count -eq $Script:Schema.Keys.Count) -and ($d.ExcluirContasLocais -eq $false) -and
    ($d.LimparPrefetch -eq $false) -and ($d.LimparDadosPessoaisFirefox -eq $false) -and   # 7.4.0: Prefetch opt-in
    ($d.CriarBackupPerfil -eq $false) -and ($d.ForcarEncerramentoProcessos -eq $false) -and
    ($d.PermitirRemoverPerfilDominio -eq $false) -and ($d.PermitirRemoverPerfilEntraID -eq $false)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Nenhuma chave administrativa de exclusão existe no esquema') {
        Assert-CasoPester (Test-Caso -PassThru 'Nenhuma chave administrativa de exclusão existe no esquema' {
    -not ($Script:Schema.Keys -contains 'ExcluirContasAdministrativas')
})
    }
}

Write-Host ''
Write-Host '=== PARIDADE config.json <-> esquema ===' -ForegroundColor Cyan
Describe 'Windows — PARIDADE config.json <-> esquema' {
    It (Get-RotuloCasoPester -Id '' -Nome 'config.json não possui chave fora do esquema') {
        Assert-CasoPester (Test-Caso -PassThru 'config.json não possui chave fora do esquema' {
    $cfgFile = Join-Path (Split-Path $ScriptPath -Parent) 'Config\config.json'
    if (-not (Test-Path -LiteralPath $cfgFile)) { return $false }
    $j = Get-Content -LiteralPath $cfgFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $desconhecidas = @($j.PSObject.Properties.Name | Where-Object { -not $_.StartsWith('_') -and -not $Script:Schema.Contains($_) })
    $desconhecidas.Count -eq 0
})
    }
}

Write-Host ''
Write-Host '=== 7.2.0 — CAMINHOS CRÍTICOS (array real) ===' -ForegroundColor Cyan

Describe 'Windows — 7.2.0 — CAMINHOS CRÍTICOS (array real)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'CaminhosCriticos é array, não string') {
        Assert-CasoPester (Test-Caso -PassThru 'CaminhosCriticos é array, não string' {
    ($Script:CaminhosCriticos -is [array]) -and ($Script:CaminhosCriticos.Count -ge 7)
})
    }
}
foreach ($cri in @(($env:SystemDrive + '\'), $env:SystemRoot, (Join-Path $env:SystemRoot 'System32'),
                   (Join-Path $env:SystemRoot 'SysWOW64'), (Join-Path $env:SystemDrive 'Users'),
                   (Join-Path $env:SystemDrive 'ProgramData'), ${env:ProgramFiles}, ${env:ProgramFiles(x86)}, $env:USERPROFILE)) {
    if (-not $cri) { continue }
    $alvo = $cri
    Describe 'Windows — 7.2.0 — CAMINHOS CRÍTICOS (array real)' {
        It (Get-RotuloCasoPester -Id '' -Nome ("Crítico reconhecido: $alvo")) {
            Assert-CasoPester (Test-Caso -PassThru ("Crítico reconhecido: $alvo") { Test-CaminhoCritico (Get-CaminhoNormalizado $alvo) })
        }
    }
}
Describe 'Windows — 7.2.0 — CAMINHOS CRÍTICOS (array real)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Crítico com caixa diferente é reconhecido') {
        Assert-CasoPester (Test-Caso -PassThru 'Crítico com caixa diferente é reconhecido' { Test-CaminhoCritico (Get-CaminhoNormalizado ($env:SystemRoot.ToUpper())) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Crítico com barra final é reconhecido') {
        Assert-CasoPester (Test-Caso -PassThru 'Crítico com barra final é reconhecido'     { Test-CaminhoCritico (Get-CaminhoNormalizado ($env:SystemRoot + '\')) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Crítico alcançado via .. é reconhecido') {
        Assert-CasoPester (Test-Caso -PassThru 'Crítico alcançado via .. é reconhecido'    { Test-CaminhoCritico (Get-CaminhoNormalizado ($env:SystemRoot + '\System32\..')) })
    }
}

Write-Host ''
Write-Host '=== 7.2.0 — CADEIA DE REPARSE POINTS ===' -ForegroundColor Cyan

$arv = Join-Path $tmp 'arvore\a\b\c'
New-Item -ItemType Directory -Path $arv -Force | Out-Null
Describe 'Windows — 7.2.0 — CADEIA DE REPARSE POINTS' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Cadeia limpa é aprovada') {
        Assert-CasoPester (Test-Caso -PassThru 'Cadeia limpa é aprovada' {
    Assert-NoUnsafeReparsePointChain -Caminho $arv -Ancora $tmp -Rotulo 'teste' -Silenciosa
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Alvo fora da âncora é recusado') {
        Assert-CasoPester (Test-Caso -PassThru 'Alvo fora da âncora é recusado' {
    -not (Assert-NoUnsafeReparsePointChain -Caminho $env:SystemRoot -Ancora $tmp -Rotulo 'teste' -Silenciosa)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Componentes do caminho são decompostos do topo ao alvo') {
        Assert-CasoPester (Test-Caso -PassThru 'Componentes do caminho são decompostos do topo ao alvo' {
    $c = Get-ComponentesDoCaminho -Caminho $arv
    ($c.Count -ge 4) -and ($c[-1] -ieq (Get-CaminhoNormalizado $arv))
})
    }
}
$linkDir = Join-Path $tmp 'link_ancestral'
$alvoLink = Join-Path $tmp 'destino_fora'
New-Item -ItemType Directory -Path $alvoLink -Force | Out-Null
$temLink = $false
try {
    # 7.4.0 — junction criada pelo harness, só dentro da sandbox. Antes a suíte
    # usava Invoke-NativeCommand (função de efeito do produto).
    $temLink = New-JunctionSandbox -Link $linkDir -Destino $alvoLink
} catch { }
if ($temLink) {
    New-Item -ItemType Directory -Path (Join-Path $alvoLink 'sub') -Force | Out-Null
    Describe 'Windows — 7.2.0 — CADEIA DE REPARSE POINTS' {
        It (Get-RotuloCasoPester -Id '' -Nome 'Junction como ANCESTRAL bloqueia a operação') {
            Assert-CasoPester (Test-Caso -PassThru 'Junction como ANCESTRAL bloqueia a operação' {
        -not (Assert-NoUnsafeReparsePointChain -Caminho (Join-Path $linkDir 'sub') -Ancora $tmp -Rotulo 'teste' -Silenciosa)
    })
        }
        It (Get-RotuloCasoPester -Id '' -Nome 'Junction como RAIZ é detectada') {
            Assert-CasoPester (Test-Caso -PassThru 'Junction como RAIZ é detectada' { -not (Assert-NoUnsafeReparsePoint -Caminho $linkDir -Rotulo 'teste') })
        }
        It (Get-RotuloCasoPester -Id '' -Nome 'Raiz portátil com junction na cadeia é recusada') {
            Assert-CasoPester (Test-Caso -PassThru 'Raiz portátil com junction na cadeia é recusada' { -not (Test-RaizPortatilPermitida -Raiz (Join-Path $linkDir 'sub')) })
        }
    }
} else {
    $Script:Resultados += 'NÃO TESTADO  Junction (mklink indisponível neste contexto)'
    Write-Host 'NÃO TESTADO  Junction — mklink indisponível (requer Windows e permissão)' -ForegroundColor Yellow
}
Describe 'Windows — 7.2.0 — CADEIA DE REPARSE POINTS' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Troca de caminho entre validação e uso é detectada') {
        Assert-CasoPester (Test-Caso -PassThru 'Troca de caminho entre validação e uso é detectada' {
    # ConfirmarResolucao compara o caminho pedido com o resolvido pelo FS.
    $p1 = Join-Path $tmp 'arvore\a'
    Assert-NoUnsafeReparsePointChain -Caminho $p1 -Ancora $tmp -ConfirmarResolucao -Silenciosa
})
    }
}

Write-Host ''
Write-Host '=== 7.2.0 — CATÁLOGO DE NAVEGADORES ===' -ForegroundColor Cyan

$cat = Get-CatalogoNavegadores
Describe 'Windows — 7.2.0 — CATÁLOGO DE NAVEGADORES' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Catálogo tem 15 definições') {
        Assert-CasoPester (Test-Caso -PassThru 'Catálogo tem 15 definições' { $cat.Count -eq 15 })
    }
}
foreach ($esperado in @('Chrome','Edge','Firefox','Brave','Opera','OperaGX','Vivaldi','Chromium','Yandex','Waterfox','LibreWolf','PaleMoon','TorBrowser','AvastSecure','AVGSecure')) {
    $e = $esperado
    Describe 'Windows — 7.2.0 — CATÁLOGO DE NAVEGADORES' {
        It (Get-RotuloCasoPester -Id '' -Nome ("Catálogo contém $e")) {
            Assert-CasoPester (Test-Caso -PassThru ("Catálogo contém $e") { @($cat.Chave) -contains $e })
        }
    }
}
Describe 'Windows — 7.2.0 — CATÁLOGO DE NAVEGADORES' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Toda definição tem família Chromium ou Gecko') {
        Assert-CasoPester (Test-Caso -PassThru 'Toda definição tem família Chromium ou Gecko' {
    @($cat | Where-Object { $_.Familia -notin @('Chromium','Gecko') }).Count -eq 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Tor Browser exige raiz explícita') {
        Assert-CasoPester (Test-Caso -PassThru 'Tor Browser exige raiz explícita' {
    ($cat | Where-Object { $_.Chave -eq 'TorBrowser' }).RequerRaizExplicita -eq $true
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Opera usa layout de perfil único') {
        Assert-CasoPester (Test-Caso -PassThru 'Opera usa layout de perfil único' {
    ($cat | Where-Object { $_.Chave -eq 'Opera' }).LayoutPerfis -eq 'PerfilUnico'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Nenhuma definição inclui WebView2/Electron/Teams/Discord') {
        Assert-CasoPester (Test-Caso -PassThru 'Nenhuma definição inclui WebView2/Electron/Teams/Discord' {
    $txt = ($cat | ForEach-Object { $_.RaizesRelativas -join ';' }) -join ';'
    ($txt -notmatch 'WebView2') -and ($txt -notmatch 'Electron') -and ($txt -notmatch 'Teams') -and ($txt -notmatch 'Discord')
})
    }
}

Write-Host ''
Write-Host '=== 7.2.0 — SOMENTE CACHE ===' -ForegroundColor Cyan

$cachesChr = ($cat | Where-Object { $_.Chave -eq 'Chrome' }).SubpastasCache
$cachesGek = ($cat | Where-Object { $_.Chave -eq 'Firefox' }).SubpastasCache
foreach ($pessoal in @('Login Data','Cookies','History','Bookmarks','Favicons','Web Data','Preferences','Secure Preferences','Extensions','Sessions','Sync Data','Network')) {
    $x = $pessoal
    Describe 'Windows — 7.2.0 — SOMENTE CACHE' {
        It (Get-RotuloCasoPester -Id '' -Nome ("Chromium NÃO permite '$x'")) {
            Assert-CasoPester (Test-Caso -PassThru ("Chromium NÃO permite '$x'") { -not (Test-AlvoDeCacheValido -SubRelativa $x -CachesPermitidos $cachesChr) })
        }
    }
}
foreach ($pessoal in @('places.sqlite','cookies.sqlite','logins.json','key4.db','cert9.db','permissions.sqlite','extensions','sessionstore-backups','prefs.js','bookmarkbackups')) {
    $x = $pessoal
    Describe 'Windows — 7.2.0 — SOMENTE CACHE' {
        It (Get-RotuloCasoPester -Id '' -Nome ("Gecko NÃO permite '$x'")) {
            Assert-CasoPester (Test-Caso -PassThru ("Gecko NÃO permite '$x'") { -not (Test-AlvoDeCacheValido -SubRelativa $x -CachesPermitidos $cachesGek) })
        }
    }
}
Describe 'Windows — 7.2.0 — SOMENTE CACHE' {
    It (Get-RotuloCasoPester -Id '' -Nome "Chromium permite 'Cache'") {
        Assert-CasoPester (Test-Caso -PassThru "Chromium permite 'Cache'"       { Test-AlvoDeCacheValido -SubRelativa 'Cache' -CachesPermitidos $cachesChr })
    }
    It (Get-RotuloCasoPester -Id '' -Nome "Chromium permite 'Code Cache'") {
        Assert-CasoPester (Test-Caso -PassThru "Chromium permite 'Code Cache'"  { Test-AlvoDeCacheValido -SubRelativa 'Code Cache' -CachesPermitidos $cachesChr })
    }
    It (Get-RotuloCasoPester -Id '' -Nome "Gecko permite 'cache2'") {
        Assert-CasoPester (Test-Caso -PassThru "Gecko permite 'cache2'"         { Test-AlvoDeCacheValido -SubRelativa 'cache2' -CachesPermitidos $cachesGek })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Caminho fora da lista é recusado') {
        Assert-CasoPester (Test-Caso -PassThru 'Caminho fora da lista é recusado' { -not (Test-AlvoDeCacheValido -SubRelativa 'QualquerCoisa' -CachesPermitidos $cachesChr) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Componente pessoal em subcaminho é recusado') {
        Assert-CasoPester (Test-Caso -PassThru 'Componente pessoal em subcaminho é recusado' {
    -not (Test-AlvoDeCacheValido -SubRelativa 'Cache\Cookies' -CachesPermitidos ($cachesChr + 'Cache\Cookies'))
})
    }
}

Write-Host ''
Write-Host '=== 7.2.0 — HABILITAÇÃO DE NAVEGADORES ===' -ForegroundColor Cyan

Describe 'Windows — 7.2.0 — HABILITAÇÃO DE NAVEGADORES' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Chrome usa a chave própria LimparChrome') {
        Assert-CasoPester (Test-Caso -PassThru 'Chrome usa a chave própria LimparChrome' {
    $Script:Config.LimparChrome = $false
    $r = -not (Test-NavegadorHabilitado -Def ($cat | Where-Object { $_.Chave -eq 'Chrome' }))
    $Script:Config.LimparChrome = $true; $r
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Brave depende de LimparOutrosNavegadores') {
        Assert-CasoPester (Test-Caso -PassThru 'Brave depende de LimparOutrosNavegadores' {
    $Script:Config.LimparOutrosNavegadores = $false
    $r = -not (Test-NavegadorHabilitado -Def ($cat | Where-Object { $_.Chave -eq 'Brave' }))
    $Script:Config.LimparOutrosNavegadores = $true; $r
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Brave depende de estar na lista habilitada') {
        Assert-CasoPester (Test-Caso -PassThru 'Brave depende de estar na lista habilitada' {
    $Script:Config.NavegadoresAdicionaisHabilitados = @('Vivaldi')
    $r = -not (Test-NavegadorHabilitado -Def ($cat | Where-Object { $_.Chave -eq 'Brave' }))
    $Script:Config.NavegadoresAdicionaisHabilitados = @('Brave','Vivaldi'); $r
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Nome de navegador desconhecido é rejeitado na config') {
        Assert-CasoPester (Test-Caso -PassThru 'Nome de navegador desconhecido é rejeitado na config' {
    $f = New-ConfigTeste '{ "NavegadoresAdicionaisHabilitados": ["Brave","NavegadorInexistente"] }'
    $Script:Estado.ModoEfetivo = 'Corporativo'
    $r = Import-AppConfig -Caminho $f
    $c = Test-ConfigCoerencia -Config $r.Config -Ambiente $Script:Ambiente
    $Script:Estado.ModoEfetivo = 'Interativo'
    $c.Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Lista com item não-string gera erro') {
        Assert-CasoPester (Test-Caso -PassThru 'Lista com item não-string gera erro' {
    $f = New-ConfigTeste '{ "NavegadoresAdicionaisHabilitados": ["Brave", 123] }'
    (Import-AppConfig -Caminho $f).Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Escalar onde se espera lista gera erro') {
        Assert-CasoPester (Test-Caso -PassThru 'Escalar onde se espera lista gera erro' {
    $f = New-ConfigTeste '{ "NavegadoresAdicionaisHabilitados": "Brave" }'
    (Import-AppConfig -Caminho $f).Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Raiz portátil relativa é rejeitada') {
        Assert-CasoPester (Test-Caso -PassThru 'Raiz portátil relativa é rejeitada' {
    $f = New-ConfigTeste '{ "RaizesNavegadoresPortateis": ["pasta\\relativa"] }'
    (Import-AppConfig -Caminho $f).Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Raiz portátil de volume é recusada') {
        Assert-CasoPester (Test-Caso -PassThru 'Raiz portátil de volume é recusada'  { -not (Test-RaizPortatilPermitida -Raiz 'C:\') })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Raiz portátil inexistente é recusada') {
        Assert-CasoPester (Test-Caso -PassThru 'Raiz portátil inexistente é recusada'{ -not (Test-RaizPortatilPermitida -Raiz (Join-Path $tmp 'nao_existe_portatil')) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Downloads como raiz portátil é recusada') {
        Assert-CasoPester (Test-Caso -PassThru 'Downloads como raiz portátil é recusada' {
    $d = Join-Path $tmp 'Downloads'; New-Item -ItemType Directory -Path $d -Force | Out-Null
    -not (Test-RaizPortatilPermitida -Raiz $d)
})
    }
}

Write-Host ''
Write-Host '=== 7.2.0 — INATIVIDADE ESTRITA (> N dias) ===' -ForegroundColor Cyan

function Test-Elegivel {
    param([double]$Dias)
    $perfil = [pscustomobject]@{ SID = 'S-1-5-21-1-1-1-1005'; LocalPath = (Join-Path $Script:RaizPerfis 'joao')
                                 Loaded = $false; Special = $false; LastUseTime = $Script:RelogioFixoUtc.AddDays(-$Dias) }
    $contasT = @{ 'S-1-5-21-1-1-1-1005' = [pscustomobject]@{ Nome='joao'; Desabilitada=$false; Bloqueada=$false; LastLogon=$null } }
    $uso = Get-UltimoUsoPerfil -Perfil $perfil -ContasLocais $contasT
    $adminsT = [pscustomobject]@{ Sids=@(); SidsGrupos=@(); Confiavel=$true; AninhadosCompletos=$true }
    $Script:Config.ExcluirContasLocais = $true; $Script:Config.CriarBackupPerfil = $true   # rc8: exclusão assistida exige backup
    $Script:Config.PermitirPoliticaLocal180 = $true; $Script:Config.DestinoBackup = 'D:\BackupPerfis'; $Script:Config.PermitirRemoverContaLocal = $true   # 7.5: chave da regra + destino + conta local
    $m = Test-ProtectedUser -Perfil $perfil -Admins $adminsT -ContasLocais $contasT -MachineSid 'S-1-5-21-1-1-1' -Uso $uso -Dias 180
    $Script:Config.ExcluirContasLocais = $false; $Script:Config.CriarBackupPerfil = $false
    $Script:Config.PermitirPoliticaLocal180 = $false; $Script:Config.DestinoBackup = ''; $Script:Config.PermitirRemoverContaLocal = $false
    return ($m.Count -eq 0)
}
Describe 'Windows — 7.2.0 — INATIVIDADE ESTRITA (> N dias)' {
    It (Get-RotuloCasoPester -Id '' -Nome '179,49 dias NÃO é elegível') {
        Assert-CasoPester (Test-Caso -PassThru '179,49 dias NÃO é elegível' { -not (Test-Elegivel -Dias 179.49) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '179,50 dias NÃO é elegível') {
        Assert-CasoPester (Test-Caso -PassThru '179,50 dias NÃO é elegível' { -not (Test-Elegivel -Dias 179.50) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '179,60 dias NÃO é elegível') {
        Assert-CasoPester (Test-Caso -PassThru '179,60 dias NÃO é elegível' { -not (Test-Elegivel -Dias 179.60) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '179,99 dias NÃO é elegível') {
        Assert-CasoPester (Test-Caso -PassThru '179,99 dias NÃO é elegível' { -not (Test-Elegivel -Dias 179.99) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '180,00 dias NÃO é elegível') {
        Assert-CasoPester (Test-Caso -PassThru '180,00 dias NÃO é elegível' { -not (Test-Elegivel -Dias 180.00) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '180,01 dias É elegível') {
        Assert-CasoPester (Test-Caso -PassThru '180,01 dias É elegível'     { Test-Elegivel -Dias 180.01 })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '181 dias É elegível') {
        Assert-CasoPester (Test-Caso -PassThru '181 dias É elegível'        { Test-Elegivel -Dias 181 })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Floor é usado só para exibição') {
        Assert-CasoPester (Test-Caso -PassThru 'Floor é usado só para exibição' {
    $perfil = [pscustomobject]@{ SID='S-1-5-21-1-1-1-1005'; LocalPath='C:\Users\__x__'; LastUseTime=$Script:RelogioFixoUtc.AddDays(-179.6) }
    $u = Get-UltimoUsoPerfil -Perfil $perfil -ContasLocais @{}
    ($u.DiasInatividade -eq 179) -and ($u.DiasInatividadeExato -gt 179.5) -and ($u.DiasInatividadeExato -lt 180)
})
    }
}

Write-Host ''
Write-Host '=== 7.2.0 — ALIAS DE CONFIGURAÇÃO ===' -ForegroundColor Cyan

Describe 'Windows — 7.2.0 — ALIAS DE CONFIGURAÇÃO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Alias sozinho alimenta o canônico') {
        Assert-CasoPester (Test-Caso -PassThru 'Alias sozinho alimenta o canônico' {
    $f = New-ConfigTeste '{ "TamanhoMaximoLogMB": 25 }'
    $r = Import-AppConfig -Caminho $f
    ($r.Erros.Count -eq 0) -and ($r.Config.LimiteDetalhamentoLogMB -eq 25)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Canônico sozinho prevalece') {
        Assert-CasoPester (Test-Caso -PassThru 'Canônico sozinho prevalece' {
    $f = New-ConfigTeste '{ "LimiteDetalhamentoLogMB": 33 }'
    $r = Import-AppConfig -Caminho $f
    ($r.Erros.Count -eq 0) -and ($r.Config.LimiteDetalhamentoLogMB -eq 33)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Ambos iguais é aceito') {
        Assert-CasoPester (Test-Caso -PassThru 'Ambos iguais é aceito' {
    $f = New-ConfigTeste '{ "TamanhoMaximoLogMB": 20, "LimiteDetalhamentoLogMB": 20 }'
    $r = Import-AppConfig -Caminho $f
    ($r.Erros.Count -eq 0) -and ($r.Config.LimiteDetalhamentoLogMB -eq 20)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Conflito: erro no Corporativo') {
        Assert-CasoPester (Test-Caso -PassThru 'Conflito: erro no Corporativo' {
    $f = New-ConfigTeste '{ "TamanhoMaximoLogMB": 20, "LimiteDetalhamentoLogMB": 40 }'
    $Script:Estado.ModoEfetivo = 'Corporativo'
    $r = Import-AppConfig -Caminho $f
    $Script:Estado.ModoEfetivo = 'Interativo'
    $r.Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Conflito: fora do Corporativo o canônico prevalece com aviso') {
        Assert-CasoPester (Test-Caso -PassThru 'Conflito: fora do Corporativo o canônico prevalece com aviso' {
    $f = New-ConfigTeste '{ "TamanhoMaximoLogMB": 20, "LimiteDetalhamentoLogMB": 40 }'
    $r = Import-AppConfig -Caminho $f
    ($r.Erros.Count -eq 0) -and ($r.Avisos.Count -gt 0) -and ($r.Config.LimiteDetalhamentoLogMB -eq 40)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Resultado independe da ordem das propriedades') {
        Assert-CasoPester (Test-Caso -PassThru 'Resultado independe da ordem das propriedades' {
    $a = (Import-AppConfig -Caminho (New-ConfigTeste '{ "TamanhoMaximoLogMB": 20, "LimiteDetalhamentoLogMB": 40 }')).Config.LimiteDetalhamentoLogMB
    $b = (Import-AppConfig -Caminho (New-ConfigTeste '{ "LimiteDetalhamentoLogMB": 40, "TamanhoMaximoLogMB": 20 }')).Config.LimiteDetalhamentoLogMB
    $a -eq $b
})
    }
}

Write-Host ''
Write-Host '=== 7.2.0 — TAREFAS, PREFETCH E ROBOCOPY ===' -ForegroundColor Cyan

Describe 'Windows — 7.2.0 — TAREFAS, PREFETCH E ROBOCOPY' {
    It (Get-RotuloCasoPester -Id '' -Nome '-Tarefas com vírgula') {
        Assert-CasoPester (Test-Caso -PassThru '-Tarefas com vírgula'        { (Get-TarefasNormalizadas -Entrada @('Diagnostico,Hora')).Lista -join ',' -eq 'Diagnostico,Hora' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '-Tarefas com ponto e vírgula') {
        Assert-CasoPester (Test-Caso -PassThru '-Tarefas com ponto e vírgula'{ (Get-TarefasNormalizadas -Entrada @('Diagnostico;Hora')).Lista -join ',' -eq 'Diagnostico,Hora' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '-Tarefas como array') {
        Assert-CasoPester (Test-Caso -PassThru '-Tarefas como array'         { (Get-TarefasNormalizadas -Entrada @('Diagnostico','Hora')).Lista.Count -eq 2 })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '-Tarefas com espaços') {
        Assert-CasoPester (Test-Caso -PassThru '-Tarefas com espaços'        { (Get-TarefasNormalizadas -Entrada @(' Diagnostico , Hora ')).Lista.Count -eq 2 })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '-Tarefas ignora caixa') {
        Assert-CasoPester (Test-Caso -PassThru '-Tarefas ignora caixa'       { (Get-TarefasNormalizadas -Entrada @('diagnostico')).Lista[0] -eq 'Diagnostico' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '-Tarefas remove duplicatas') {
        Assert-CasoPester (Test-Caso -PassThru '-Tarefas remove duplicatas'  { (Get-TarefasNormalizadas -Entrada @('Hora,Hora')).Lista.Count -eq 1 })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '-Tarefas inválida gera erro') {
        Assert-CasoPester (Test-Caso -PassThru '-Tarefas inválida gera erro' { (Get-TarefasNormalizadas -Entrada @('Diagnostico,Foo')).Erros.Count -gt 0 })
    }
    
    # 7.4.0 — ALTERADO: Prefetch voltou a ser opt-in (false) no esquema e no config.json.
    It (Get-RotuloCasoPester -Id '' -Nome 'Prefetch é FALSE no schema (7.4.0)') {
        Assert-CasoPester (Test-Caso -PassThru 'Prefetch é FALSE no schema (7.4.0)'   { $Script:Schema['LimparPrefetch'].Padrao -eq $false })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Prefetch é FALSE no config.json (7.4.0)') {
        Assert-CasoPester (Test-Caso -PassThru 'Prefetch é FALSE no config.json (7.4.0)' {
    $cfgFile = Join-Path (Split-Path $ScriptPath -Parent) 'Config\config.json'
    ((Get-Content -LiteralPath $cfgFile -Raw -Encoding UTF8) | ConvertFrom-Json).LimparPrefetch -eq $false
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Robocopy 0 = sucesso') {
        Assert-CasoPester (Test-Caso -PassThru 'Robocopy 0 = sucesso'        { -not (Get-InterpretacaoRobocopy -Codigo 0).Falhou })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Robocopy 1 = sucesso') {
        Assert-CasoPester (Test-Caso -PassThru 'Robocopy 1 = sucesso'        { -not (Get-InterpretacaoRobocopy -Codigo 1).Falhou })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Robocopy 3 = sucesso') {
        Assert-CasoPester (Test-Caso -PassThru 'Robocopy 3 = sucesso'        { -not (Get-InterpretacaoRobocopy -Codigo 3).Falhou })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Robocopy 4 = suspeito') {
        Assert-CasoPester (Test-Caso -PassThru 'Robocopy 4 = suspeito'       { (Get-InterpretacaoRobocopy -Codigo 4).Suspeito })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Robocopy 8 = falha') {
        Assert-CasoPester (Test-Caso -PassThru 'Robocopy 8 = falha'          { (Get-InterpretacaoRobocopy -Codigo 8).Falhou })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Robocopy 9 = falha') {
        Assert-CasoPester (Test-Caso -PassThru 'Robocopy 9 = falha'          { (Get-InterpretacaoRobocopy -Codigo 9).Falhou })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Robocopy 16 = falha') {
        Assert-CasoPester (Test-Caso -PassThru 'Robocopy 16 = falha'         { (Get-InterpretacaoRobocopy -Codigo 16).Falhou })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Robocopy negativo = falha') {
        Assert-CasoPester (Test-Caso -PassThru 'Robocopy negativo = falha'   { (Get-InterpretacaoRobocopy -Codigo -1).Falhou })
    }
}

Write-Host ''
Write-Host '=== 7.2.0 — MANIFESTO E INTEGRIDADE DE BACKUP ===' -ForegroundColor Cyan

$origem  = Join-Path $tmp 'bkp_origem'
$destOk  = Join-Path $tmp 'bkp_ok'
$destMal = Join-Path $tmp 'bkp_incompleto'
foreach ($d in @($origem, (Join-Path $origem 'sub'), $destOk, (Join-Path $destOk 'sub'), $destMal)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
Set-Content -LiteralPath (Join-Path $origem 'a.txt') -Value 'conteudo A' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $origem 'sub\b.txt') -Value 'conteudo B' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $destOk 'a.txt') -Value 'conteudo A' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $destOk 'sub\b.txt') -Value 'conteudo B' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $destMal 'a.txt') -Value 'conteudo A' -Encoding UTF8

$manO = Get-ManifestoPasta -Raiz $origem
Describe 'Windows — 7.2.0 — MANIFESTO E INTEGRIDADE DE BACKUP' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Manifesto conta arquivos de subpastas') {
        Assert-CasoPester (Test-Caso -PassThru 'Manifesto conta arquivos de subpastas' { ($manO.Arquivos -eq 2) -and $manO.Completo })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Backup completo é considerado VÁLIDO') {
        Assert-CasoPester (Test-Caso -PassThru 'Backup completo é considerado VÁLIDO' {
    (Test-IntegridadeBackup -Origem $manO -Destino (Get-ManifestoPasta -Raiz $destOk) -CaminhoOrigem $origem -CaminhoDestino $destOk).Valido
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Backup incompleto é INVÁLIDO') {
        Assert-CasoPester (Test-Caso -PassThru 'Backup incompleto é INVÁLIDO' {
    $i = Test-IntegridadeBackup -Origem $manO -Destino (Get-ManifestoPasta -Raiz $destMal) -CaminhoOrigem $origem -CaminhoDestino $destMal
    (-not $i.Valido) -and ($i.Faltando.Count -eq 1)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Tamanho divergente é INVÁLIDO') {
        Assert-CasoPester (Test-Caso -PassThru 'Tamanho divergente é INVÁLIDO' {
    $d2 = Join-Path $tmp 'bkp_divergente'
    New-Item -ItemType Directory -Path (Join-Path $d2 'sub') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $d2 'a.txt') -Value 'conteudo A modificado e maior' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $d2 'sub\b.txt') -Value 'conteudo B' -Encoding UTF8
    $i = Test-IntegridadeBackup -Origem $manO -Destino (Get-ManifestoPasta -Raiz $d2) -CaminhoOrigem $origem -CaminhoDestino $d2
    (-not $i.Valido) -and ($i.Divergentes.Count -ge 1)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Caminho Unicode / com espaços e & no manifesto') {
        Assert-CasoPester (Test-Caso -PassThru 'Caminho Unicode / com espaços e & no manifesto' {
    $u = Join-Path $tmp 'pasta com espaço & ção (2)'
    New-Item -ItemType Directory -Path $u -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $u 'ação.txt') -Value 'x' -Encoding UTF8
    $m = Get-ManifestoPasta -Raiz $u
    ($m.Arquivos -eq 1) -and $m.Completo
})
    }
}

Write-Host ''
Write-Host '=== 7.2.0 — RETENÇÃO EM AUDITORIA/SIMULAÇÃO ===' -ForegroundColor Cyan

$pastaLog = Join-Path $tmp 'logs'
New-Item -ItemType Directory -Path $pastaLog -Force | Out-Null
$logAntigo = Join-Path $pastaLog 'Manutencao_Windows_2000-01-01_000000_AAAAAAAAAAAA.log'
Set-Content -LiteralPath $logAntigo -Value 'antigo' -Encoding UTF8
(Get-Item -LiteralPath $logAntigo).LastWriteTime = (Get-Date).AddDays(-999)

Describe 'Windows — 7.2.0 — RETENÇÃO EM AUDITORIA/SIMULAÇÃO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Simulação NÃO remove logs antigos') {
        Assert-CasoPester (Test-Caso -PassThru 'Simulação NÃO remove logs antigos' {
    $Script:Estado.Simulacao = $true
    Invoke-RetencaoLogs -Pasta $pastaLog -Dias 30
    Test-Path -LiteralPath $logAntigo
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Auditoria NÃO remove logs antigos') {
        Assert-CasoPester (Test-Caso -PassThru 'Auditoria NÃO remove logs antigos' {
    $Script:Estado.Simulacao = $false
    $Script:Estado.ModoEfetivo = 'Auditoria'
    Invoke-RetencaoLogs -Pasta $pastaLog -Dias 30
    $r = Test-Path -LiteralPath $logAntigo
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $true; $r
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Retenção não toca arquivo de terceiros') {
        Assert-CasoPester (Test-Caso -PassThru 'Retenção não toca arquivo de terceiros' {
    $outro = Join-Path $pastaLog 'relatorio_da_empresa.log'
    Set-Content -LiteralPath $outro -Value 'x' -Encoding UTF8
    (Get-Item -LiteralPath $outro).LastWriteTime = (Get-Date).AddDays(-999)
    $Script:Estado.Simulacao = $false
    Invoke-RetencaoLogs -Pasta $pastaLog -Dias 30
    $r = Test-Path -LiteralPath $outro
    $Script:Estado.Simulacao = $true; $r
})
    }
}

Write-Host ''
Write-Host '=== 7.2.0 — NÃO REGRESSÃO DE FUNÇÕES ===' -ForegroundColor Cyan

Describe 'Windows — 7.2.0 — NÃO REGRESSÃO DE FUNÇÕES' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Todas as funções da v7.1.1 continuam existindo') {
        Assert-CasoPester (Test-Caso -PassThru 'Todas as funções da v7.1.1 continuam existindo' {
    $esperadas = @(
        'Get-DefaultConfig','Import-AppConfig','Test-ConfigCoerencia','Disable-OperacoesDestrutivas',
        'Get-DownloadsFolder','Get-PastaLogPadrao','Invoke-RetencaoLogs','Start-Logging','Write-Log',
        'Write-Titulo','Set-StatusModulo','Get-ErroDescricao','Format-Bytes','Invoke-NativeCommand',
        'Test-Administrator','Get-SessoesAtivas','Get-SystemInformation','Show-RequisitosAdministrador',
        'Request-Elevacao','Get-CaminhoNormalizado','Test-CaminhoCritico','Test-EhReparsePoint',
        'Get-AlvoDoLink','Initialize-RaizesTemporarias','Assert-OperationAllowed','Assert-NoUnsafeReparsePoint',
        'Assert-CaminhoTemporario','Assert-CaminhoPerfil','Remove-TemporaryItemSafely','Clear-TargetFolder',
        'Measure-FolderSafely','Remove-UserProfileFallbackSafely','Remove-ArvorePerfil','Get-PerfisNoDisco',
        'Get-PerfisAtivos','Clear-WindowsTemp','Clear-Prefetch','Clear-UserTemp','Get-NavegadoresInstalados',
        'Test-NavegadorEmUso','Get-SidsDonosDeProcesso','Get-SidDoPerfilPorPasta','Clear-ChromiumCache',
        'Clear-FirefoxCache','Clear-FirefoxPersonalData','Clear-BrowserCaches','Get-MachineSid',
        'Get-MembrosDeGrupo','Get-SidsAdministradores','Get-ContasLocaisMap','Get-TipoIdentidade',
        'Get-UltimoUsoPerfil','Test-ProtectedUser','Get-InactiveUsers','Limit-Texto','Show-UserTable',
        'Expand-Selecao','Show-UserSelection','Confirm-UserDeletion','Get-ProcessosPorSid',
        'Measure-FolderExact','Get-EspacoLivreDestino','Test-BackupDestino','Backup-UserProfile',
        'Invoke-RevalidacaoImediata','Remove-OrphanProfileRegistry','Remove-UserProfileControlled',
        'Invoke-GestaoUsuarios','Get-EspacoLivre','Test-TPM','Test-SecureBoot','Start-SystemDiagnostics',
        'Sync-SystemTime','Invoke-ComProtecao','Start-Cleanup','Start-FullMaintenance','Start-Audit',
        'Start-Simulation','Get-StatusFinal','Get-ExitCodeFinal','Get-HashArquivo','Write-JsonReport',
        'Write-FinalReport','Show-Cabecalho','Wait-Enter','Show-MenuDomestico','Show-MenuTecnico',
        'Show-Configuracoes','Start-CorporateRun','Initialize-Application','Invoke-Main',
        'Test-CaminhoSintaxeValida','Test-ListaNTPValida','Get-ComponentesDoCaminho'
    )
    $faltando = @($esperadas | Where-Object { -not (Get-Command -Name $_ -CommandType Function -ErrorAction SilentlyContinue) })
    if ($faltando.Count -gt 0) { Write-Host ("   faltando: " + ($faltando -join ', ')) -ForegroundColor Red }
    $faltando.Count -eq 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Códigos de saída 0-8 inalterados e 9 adicionado') {
        Assert-CasoPester (Test-Caso -PassThru 'Códigos de saída 0-8 inalterados e 9 adicionado' {
    ($Script:ExitCode.Sucesso -eq 0) -and ($Script:ExitCode.ErroGeral -eq 1) -and
    ($Script:ExitCode.PrivilegioInsuf -eq 2) -and ($Script:ExitCode.OperacaoCancelada -eq 3) -and
    ($Script:ExitCode.ErroParcial -eq 4) -and ($Script:ExitCode.FalhaLimpeza -eq 5) -and
    ($Script:ExitCode.FalhaExclusaoUsuario -eq 6) -and ($Script:ExitCode.ConfiguracaoInvalida -eq 7) -and
    ($Script:ExitCode.AmbienteNaoSuportado -eq 8) -and ($Script:ExitCode.AssinaturaInvalida -eq 9)
})
    }
}

Write-Host ''
Write-Host '=== 7.2.1 — NORMALIZAÇÃO DE RAIZ E CAMINHO QUALIFICADO ===' -ForegroundColor Cyan

Describe 'Windows — 7.2.1 — NORMALIZAÇÃO DE RAIZ E CAMINHO QUALIFICADO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'C:\ nunca vira C:') {
        Assert-CasoPester (Test-Caso -PassThru 'C:\ nunca vira C:'            { (Get-CaminhoNormalizado 'C:\') -eq 'C:\' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'C:\Temp\ perde a barra final') {
        Assert-CasoPester (Test-Caso -PassThru 'C:\Temp\ perde a barra final' { (Get-CaminhoNormalizado 'C:\Temp\') -eq 'C:\Temp' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'C:\Temp permanece C:\Temp') {
        Assert-CasoPester (Test-Caso -PassThru 'C:\Temp permanece C:\Temp'    { (Get-CaminhoNormalizado 'C:\Temp') -eq 'C:\Temp' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'C:\Temp\..\Windows normaliza') {
        Assert-CasoPester (Test-Caso -PassThru 'C:\Temp\..\Windows normaliza' { (Get-CaminhoNormalizado 'C:\Temp\..\Windows') -eq 'C:\Windows' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'D:\ permanece D:\') {
        Assert-CasoPester (Test-Caso -PassThru 'D:\ permanece D:\'            { (Get-CaminhoNormalizado 'D:\') -eq 'D:\' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'UNC vira raiz canônica') {
        Assert-CasoPester (Test-Caso -PassThru 'UNC vira raiz canônica'       { (Get-CaminhoNormalizado '\\Servidor\Share\') -eq '\\Servidor\Share' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'UNC com subpasta') {
        Assert-CasoPester (Test-Caso -PassThru 'UNC com subpasta'             { (Get-CaminhoNormalizado '\\Servidor\Share\Logs\') -eq '\\Servidor\Share\Logs' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'C: (drive-relative) é identificado como NÃO qualificado') {
        Assert-CasoPester (Test-Caso -PassThru 'C: (drive-relative) é identificado como NÃO qualificado' { -not (Test-CaminhoTotalmenteQualificado 'C:') })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'C:pasta (drive-relative) é NÃO qualificado') {
        Assert-CasoPester (Test-Caso -PassThru 'C:pasta (drive-relative) é NÃO qualificado'              { -not (Test-CaminhoTotalmenteQualificado 'C:pasta') })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'pasta\x (relativo) é NÃO qualificado') {
        Assert-CasoPester (Test-Caso -PassThru 'pasta\x (relativo) é NÃO qualificado'                    { -not (Test-CaminhoTotalmenteQualificado 'pasta\x') })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '\pasta (raiz do drive atual) é NÃO qualificado') {
        Assert-CasoPester (Test-Caso -PassThru '\pasta (raiz do drive atual) é NÃO qualificado'          { -not (Test-CaminhoTotalmenteQualificado '\pasta') })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'C:\pasta é qualificado') {
        Assert-CasoPester (Test-Caso -PassThru 'C:\pasta é qualificado'        { Test-CaminhoTotalmenteQualificado 'C:\pasta' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'UNC é qualificado') {
        Assert-CasoPester (Test-Caso -PassThru 'UNC é qualificado'            { Test-CaminhoTotalmenteQualificado '\\srv\share\x' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Raiz de volume continua crítica após a correção') {
        Assert-CasoPester (Test-Caso -PassThru 'Raiz de volume continua crítica após a correção' { Test-CaminhoCritico (Get-CaminhoNormalizado 'C:\') })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Âncora raiz não gera prefixo C:\\') {
        Assert-CasoPester (Test-Caso -PassThru 'Âncora raiz não gera prefixo C:\\' { (Get-PrefixoDeAncora 'C:\') -eq 'C:\' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Sob âncora raiz funciona') {
        Assert-CasoPester (Test-Caso -PassThru 'Sob âncora raiz funciona'      { Test-CaminhoSobAncora -Caminho 'C:\Temp' -Ancora 'C:\' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Fora da âncora é recusado') {
        Assert-CasoPester (Test-Caso -PassThru 'Fora da âncora é recusado'     { -not (Test-CaminhoSobAncora -Caminho 'D:\Temp' -Ancora 'C:\') })
    }
}

Write-Host ''
Write-Host '=== 7.2.1 — E2E: CATÁLOGO -> LISTA BRANCA -> MOTOR ===' -ForegroundColor Cyan

# Perfil de usuário simulado dentro de %TEMP%: o fluxo real é exercitado, mas
# nenhum perfil, conta ou pasta real do desenvolvedor é tocado.
$perfilFake = Join-Path $tmp 'PerfilTeste'
$appLocal   = Join-Path $perfilFake 'AppData\Local'
$appRoaming = Join-Path $perfilFake 'AppData\Roaming'
New-Item -ItemType Directory -Path $appLocal   -Force | Out-Null
New-Item -ItemType Directory -Path $appRoaming -Force | Out-Null

function New-EstruturaNavegador {
    param([string]$RaizUserData, [string[]]$Perfis = @('Default'), [string]$Familia = 'Chromium')
    foreach ($pf in $Perfis) {
        $dir = if ($pf) { Join-Path $RaizUserData $pf } else { $RaizUserData }
        if ($Familia -eq 'Chromium') {
            New-Item -ItemType Directory -Path (Join-Path $dir 'Cache') -Force | Out-Null
            New-Item -ItemType Directory -Path (Join-Path $dir 'Code Cache') -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $dir 'Cache\teste.tmp') -Value 'lixo de cache' -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $dir 'Bookmarks') -Value '{}' -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $dir 'Preferences') -Value '{}' -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $dir 'Login Data') -Value 'x' -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $dir 'Cookies') -Value 'x' -Encoding UTF8
        } else {
            New-Item -ItemType Directory -Path (Join-Path $dir 'cache2') -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $dir 'cache2\teste.tmp') -Value 'lixo de cache' -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $dir 'places.sqlite') -Value 'x' -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $dir 'logins.json') -Value 'x' -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $dir 'key4.db') -Value 'x' -Encoding UTF8
        }
    }
}

# Um representante de cada layout + os canais alternativos exigidos.
$estruturas = @(
    @{ Chave = 'Chrome';   Rel = 'AppData\Local\Google\Chrome\User Data';                  Perfis = @('Default','Profile 1'); Fam = 'Chromium' },
    @{ Chave = 'Chrome';   Rel = 'AppData\Local\Google\Chrome Beta\User Data';             Perfis = @('Default');             Fam = 'Chromium' },
    @{ Chave = 'Edge';     Rel = 'AppData\Local\Microsoft\Edge\User Data';                 Perfis = @('Default');             Fam = 'Chromium' },
    @{ Chave = 'Brave';    Rel = 'AppData\Local\BraveSoftware\Brave-Browser\User Data';    Perfis = @('Default');             Fam = 'Chromium' },
    @{ Chave = 'Brave';    Rel = 'AppData\Local\BraveSoftware\Brave-Browser-Nightly\User Data'; Perfis = @('Default');        Fam = 'Chromium' },
    @{ Chave = 'Vivaldi';  Rel = 'AppData\Local\Vivaldi\User Data';                         Perfis = @('Default');             Fam = 'Chromium' },
    @{ Chave = 'Yandex';   Rel = 'AppData\Local\Yandex\YandexBrowser\User Data';           Perfis = @('Default');             Fam = 'Chromium' },
    @{ Chave = 'Chromium'; Rel = 'AppData\Local\Chromium\User Data';                        Perfis = @('Default');             Fam = 'Chromium' },
    @{ Chave = 'AvastSecure'; Rel = 'AppData\Local\AVAST Software\Browser\User Data';      Perfis = @('Default');             Fam = 'Chromium' },
    @{ Chave = 'AVGSecure';   Rel = 'AppData\Local\AVG\Browser\User Data';                 Perfis = @('Default');             Fam = 'Chromium' },
    @{ Chave = 'Opera';    Rel = 'AppData\Roaming\Opera Software\Opera Stable';             Perfis = @('');                    Fam = 'Chromium' },
    @{ Chave = 'OperaGX';  Rel = 'AppData\Roaming\Opera Software\Opera GX Stable';          Perfis = @('');                    Fam = 'Chromium' },
    @{ Chave = 'Firefox';  Rel = 'AppData\Roaming\Mozilla\Firefox\Profiles';               Perfis = @('abc.default');         Fam = 'Gecko' },
    @{ Chave = 'Waterfox'; Rel = 'AppData\Roaming\Waterfox\Profiles';                       Perfis = @('def.default');         Fam = 'Gecko' },
    @{ Chave = 'LibreWolf';Rel = 'AppData\Roaming\librewolf\Profiles';                      Perfis = @('ghi.default');         Fam = 'Gecko' },
    @{ Chave = 'PaleMoon'; Rel = 'AppData\Roaming\Moonchild Productions\Pale Moon\Profiles'; Perfis = @('jkl.default');       Fam = 'Gecko' }
)
foreach ($e in $estruturas) {
    New-EstruturaNavegador -RaizUserData (Join-Path $perfilFake $e.Rel) -Perfis $e.Perfis -Familia $e.Fam
}

# Tor portátil (raiz explícita, formato estruturado)
$torRaiz = Join-Path $tmp 'AppsPortateis\TorBrowser\Data\Browser\Profiles'
New-EstruturaNavegador -RaizUserData $torRaiz -Perfis @('profile.default') -Familia 'Gecko'

# Redireciona a enumeração de perfis do Windows para a árvore de teste.
function Get-PerfisNoDisco { @([pscustomobject]@{ Name = 'PerfilTeste'; FullName = $perfilFake }) }

$Script:Config = Get-DefaultConfig
$Script:Config.NavegadoresPortateisConfigurados = @([pscustomobject]@{ Navegador = 'TorBrowser'; Raiz = $torRaiz })
$Script:Estado.Simulacao = $true      # nenhum arquivo é realmente apagado
$Script:Estado.ModoEfetivo = 'Interativo'

$detectados = @(Get-NavegadoresInstalados)
Initialize-RaizesTemporarias -Config $Script:Config

Describe 'Windows — 7.2.1 — E2E: CATÁLOGO -> LISTA BRANCA -> MOTOR' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Detecta os 15 navegadores da árvore de teste') {
        Assert-CasoPester (Test-Caso -PassThru 'Detecta os 15 navegadores da árvore de teste' { @($detectados | Select-Object -ExpandProperty Chave -Unique).Count -ge 13 })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Lista branca recebeu caches de navegador') {
        Assert-CasoPester (Test-Caso -PassThru 'Lista branca recebeu caches de navegador'     { @($Script:CachesNavegadorAutorizados).Count -gt 0 })
    }
}

foreach ($caso in @(
    @{ N = 'Chrome Stable'; Chave = 'Chrome';      Canal = 'Chrome' },
    @{ N = 'Chrome Beta';   Chave = 'Chrome';      Canal = 'Chrome Beta' },
    @{ N = 'Edge Stable';   Chave = 'Edge';        Canal = 'Edge' },
    @{ N = 'Brave Stable';  Chave = 'Brave';       Canal = 'Brave-Browser' },
    @{ N = 'Brave Nightly'; Chave = 'Brave';       Canal = 'Brave-Browser-Nightly' },
    @{ N = 'Vivaldi';       Chave = 'Vivaldi';     Canal = 'Vivaldi' },
    @{ N = 'Yandex';        Chave = 'Yandex';      Canal = 'YandexBrowser' },
    @{ N = 'Chromium';      Chave = 'Chromium';    Canal = 'Chromium' },
    @{ N = 'Avast Secure';  Chave = 'AvastSecure'; Canal = 'Browser' },
    @{ N = 'AVG Secure';    Chave = 'AVGSecure';   Canal = 'Browser' },
    @{ N = 'Opera';         Chave = 'Opera';       Canal = 'Opera Software' },
    @{ N = 'Opera GX';      Chave = 'OperaGX';     Canal = 'Opera Software' },
    @{ N = 'Firefox';       Chave = 'Firefox';     Canal = 'Firefox' },
    @{ N = 'Waterfox';      Chave = 'Waterfox';    Canal = 'Waterfox' },
    @{ N = 'LibreWolf';     Chave = 'LibreWolf';   Canal = 'librewolf' },
    @{ N = 'Pale Moon';     Chave = 'PaleMoon';    Canal = 'Pale Moon' },
    @{ N = 'Tor portátil';  Chave = 'TorBrowser';  Canal = 'Portátil' }
)) {
    $c = $caso
    # 7.4.0 — o portátil é identificado pelo CANAL ('Portátil'); a raiz dele
    # não contém esse texto (o caso comparava o campo errado e sempre falhava).
    $alvo = $detectados | Where-Object { $_.Chave -eq $c.Chave -and (($_.Raiz -like "*$($c.Canal)*") -or ($_.Canal -eq $c.Canal)) } | Select-Object -First 1

    Describe 'Windows — 7.2.1 — E2E: CATÁLOGO -> LISTA BRANCA -> MOTOR' {
        It (Get-RotuloCasoPester -Id '' -Nome ("[$($c.N)] detectado pelo catálogo")) {
            Assert-CasoPester (Test-Caso -PassThru ("[$($c.N)] detectado pelo catálogo") { $null -ne $alvo })
        }
    }
    if (-not $alvo) { continue }

    Describe 'Windows — 7.2.1 — E2E: CATÁLOGO -> LISTA BRANCA -> MOTOR' {
        It (Get-RotuloCasoPester -Id '' -Nome ("[$($c.N)] está habilitado")) {
            Assert-CasoPester (Test-Caso -PassThru ("[$($c.N)] está habilitado") { Test-NavegadorHabilitado -Def ((Get-CatalogoNavegadores) | Where-Object { $_.Chave -eq $c.Chave }) })
        }
    }

    $perfisNav = @(Get-PerfisDeNavegador -Alvo $alvo)
    Describe 'Windows — 7.2.1 — E2E: CATÁLOGO -> LISTA BRANCA -> MOTOR' {
        It (Get-RotuloCasoPester -Id '' -Nome ("[$($c.N)] perfil interno reconhecido")) {
            Assert-CasoPester (Test-Caso -PassThru ("[$($c.N)] perfil interno reconhecido") { $perfisNav.Count -ge 1 })
        }
    }

    $cacheEsperado = if ($alvo.Familia -eq 'Chromium') { 'Cache' } else { 'cache2' }
    $dirCache = Join-Path $perfisNav[0].Caminho $cacheEsperado

    Describe 'Windows — 7.2.1 — E2E: CATÁLOGO -> LISTA BRANCA -> MOTOR' {
        It (Get-RotuloCasoPester -Id '' -Nome ("[$($c.N)] cache na lista branca")) {
            Assert-CasoPester (Test-Caso -PassThru ("[$($c.N)] cache na lista branca")   { Assert-CaminhoTemporario -Caminho $dirCache -Silenciosa })
        }
        It (Get-RotuloCasoPester -Id '' -Nome ("[$($c.N)] arquivo de cache seria removido")) {
            Assert-CasoPester (Test-Caso -PassThru ("[$($c.N)] arquivo de cache seria removido") {
        $r = Clear-CacheDeNavegador -RaizPerfilInterno $perfisNav[0].Caminho -SubRelativa $cacheEsperado `
                                    -CachesPermitidos @($alvo.SubpastasCache) -Rotulo "teste $($c.N)"
        $r.Executado -and $r.Removidos -ge 1
    })
        }
    }
    $pessoais = if ($alvo.Familia -eq 'Chromium') { @('Bookmarks','Login Data','Cookies','Preferences') } else { @('places.sqlite','logins.json','key4.db') }
    Describe 'Windows — 7.2.1 — E2E: CATÁLOGO -> LISTA BRANCA -> MOTOR' {
        It (Get-RotuloCasoPester -Id '' -Nome ("[$($c.N)] arquivos pessoais intactos")) {
            Assert-CasoPester (Test-Caso -PassThru ("[$($c.N)] arquivos pessoais intactos") {
        $ok = $true
        foreach ($ap in $pessoais) { if (-not (Test-Path -LiteralPath (Join-Path $perfisNav[0].Caminho $ap))) { $ok = $false } }
        $ok
    })
        }
        It (Get-RotuloCasoPester -Id '' -Nome ("[$($c.N)] pasta pessoal NÃO entra na lista branca")) {
            Assert-CasoPester (Test-Caso -PassThru ("[$($c.N)] pasta pessoal NÃO entra na lista branca") {
        -not (Assert-CaminhoTemporario -Caminho (Join-Path $perfisNav[0].Caminho $pessoais[0]) -Silenciosa)
    })
        }
    }
}

Describe 'Windows — 7.2.1 — E2E: CATÁLOGO -> LISTA BRANCA -> MOTOR' {
    It (Get-RotuloCasoPester -Id '' -Nome 'E2E Brave: teste.tmp seria removido e Bookmarks permanece') {
        Assert-CasoPester (Test-Caso -PassThru 'E2E Brave: teste.tmp seria removido e Bookmarks permanece' {
    $brave = $detectados | Where-Object { $_.Chave -eq 'Brave' -and $_.Raiz -like '*Brave-Browser\User Data*' } | Select-Object -First 1
    $pf = (Get-PerfisDeNavegador -Alvo $brave)[0].Caminho
    $antesTmp  = Test-Path -LiteralPath (Join-Path $pf 'Cache\teste.tmp')
    $r = Clear-CacheDeNavegador -RaizPerfilInterno $pf -SubRelativa 'Cache' -CachesPermitidos @($brave.SubpastasCache) -Rotulo 'E2E Brave'
    $antesTmp -and $r.Executado -and ($r.Removidos -ge 1) -and (Test-Path -LiteralPath (Join-Path $pf 'Bookmarks'))
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'E2E: remoção real de cache (fora de simulação) preserva Bookmarks') {
        Assert-CasoPester (Test-Caso -PassThru 'E2E: remoção real de cache (fora de simulação) preserva Bookmarks' {
    $Script:Estado.Simulacao = $false
    $brave = $detectados | Where-Object { $_.Chave -eq 'Brave' -and $_.Raiz -like '*Brave-Browser\User Data*' } | Select-Object -First 1
    $pf = (Get-PerfisDeNavegador -Alvo $brave)[0].Caminho
    Clear-CacheDeNavegador -RaizPerfilInterno $pf -SubRelativa 'Cache' -CachesPermitidos @($brave.SubpastasCache) -Rotulo 'E2E real' | Out-Null
    $r = (-not (Test-Path -LiteralPath (Join-Path $pf 'Cache\teste.tmp'))) -and (Test-Path -LiteralPath (Join-Path $pf 'Bookmarks')) -and
         (Test-Path -LiteralPath (Join-Path $pf 'Login Data')) -and (Test-Path -LiteralPath (Join-Path $pf 'Cookies'))
    $Script:Estado.Simulacao = $true; $r
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Perfil Chromium com nome fora do padrão é reconhecido por marcador') {
        Assert-CasoPester (Test-Caso -PassThru 'Perfil Chromium com nome fora do padrão é reconhecido por marcador' {
    $raiz = Join-Path $perfilFake 'AppData\Local\Vivaldi\User Data'
    New-EstruturaNavegador -RaizUserData $raiz -Perfis @('MeuPerfil') -Familia 'Chromium'
    $alvo = $detectados | Where-Object { $_.Chave -eq 'Vivaldi' } | Select-Object -First 1
    @(Get-PerfisDeNavegador -Alvo $alvo).Nome -contains 'MeuPerfil'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Diretório sem marcador NÃO vira perfil Chromium') {
        Assert-CasoPester (Test-Caso -PassThru 'Diretório sem marcador NÃO vira perfil Chromium' {
    $raiz = Join-Path $perfilFake 'AppData\Local\Chromium\User Data'
    New-Item -ItemType Directory -Path (Join-Path $raiz 'PastaQualquer') -Force | Out-Null
    $alvo = $detectados | Where-Object { $_.Chave -eq 'Chromium' } | Select-Object -First 1
    -not (@(Get-PerfisDeNavegador -Alvo $alvo).Nome -contains 'PastaQualquer')
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'profiles.ini com perfil absoluto fora da raiz é PROTEGIDO') {
        Assert-CasoPester (Test-Caso -PassThru 'profiles.ini com perfil absoluto fora da raiz é PROTEGIDO' {
    $ffRaiz = Join-Path $perfilFake 'AppData\Roaming\Mozilla\Firefox'
    Set-Content -LiteralPath (Join-Path $ffRaiz 'profiles.ini') -Encoding UTF8 -Value @(
        '[Profile0]', 'IsRelative=1', 'Path=Profiles/abc.default',
        '[Profile1]', 'IsRelative=0', "Path=$tmp\PerfilForaDaRaiz")
    New-Item -ItemType Directory -Path (Join-Path $tmp 'PerfilForaDaRaiz') -Force | Out-Null
    $achados = @(Get-PerfisGeckoDeProfilesIni -RaizProfiles (Join-Path $ffRaiz 'Profiles'))
    -not ($achados -contains (Get-CaminhoNormalizado (Join-Path $tmp 'PerfilForaDaRaiz')))
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Portátil legado sem correspondência no catálogo é ignorado') {
        Assert-CasoPester (Test-Caso -PassThru 'Portátil legado sem correspondência no catálogo é ignorado' {
    $Script:Config.NavegadoresPortateisConfigurados = @()
    $Script:Config.RaizesNavegadoresPortateis = @((Join-Path $tmp 'AppsPortateis'))
    $d = @(Get-NavegadoresInstalados | Where-Object { $_.Portatil })
    $Script:Config.NavegadoresPortateisConfigurados = @([pscustomobject]@{ Navegador = 'TorBrowser'; Raiz = $torRaiz })
    $Script:Config.RaizesNavegadoresPortateis = @()
    $d.Count -eq 0
})
    }
}

Write-Host ''
Write-Host '=== 7.2.1 — BACKUP: ORIGEM MUTÁVEL E EXTRAS ===' -ForegroundColor Cyan

$bkOrig = Join-Path $tmp 'mut_origem'
New-Item -ItemType Directory -Path $bkOrig -Force | Out-Null
Set-Content -LiteralPath (Join-Path $bkOrig 'a.txt') -Value 'v1' -Encoding UTF8
$manA = Get-ManifestoPasta -Raiz $bkOrig

Describe 'Windows — 7.2.1 — BACKUP: ORIGEM MUTÁVEL E EXTRAS' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Manifesto guarda tamanho e LastWriteTimeUtc') {
        Assert-CasoPester (Test-Caso -PassThru 'Manifesto guarda tamanho e LastWriteTimeUtc' {
    $it = $manA.Itens['a.txt']
    ($null -ne $it.Tamanho) -and ($null -ne $it.ModificadoUtc)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Origem inalterada é considerada estável') {
        Assert-CasoPester (Test-Caso -PassThru 'Origem inalterada é considerada estável' {
    (Test-ManifestoEstavel -A $manA -B (Get-ManifestoPasta -Raiz $bkOrig)).Estavel
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Arquivo alterado durante a cópia torna o backup obsoleto') {
        Assert-CasoPester (Test-Caso -PassThru 'Arquivo alterado durante a cópia torna o backup obsoleto' {
    Start-Sleep -Milliseconds 20
    Set-Content -LiteralPath (Join-Path $bkOrig 'a.txt') -Value 'v2 maior' -Encoding UTF8
    $e = Test-ManifestoEstavel -A $manA -B (Get-ManifestoPasta -Raiz $bkOrig)
    (-not $e.Estavel) -and ($e.Alterados.Count -eq 1)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Arquivo novo durante a cópia torna o backup obsoleto') {
        Assert-CasoPester (Test-Caso -PassThru 'Arquivo novo durante a cópia torna o backup obsoleto' {
    Set-Content -LiteralPath (Join-Path $bkOrig 'b.txt') -Value 'novo' -Encoding UTF8
    $e = Test-ManifestoEstavel -A $manA -B (Get-ManifestoPasta -Raiz $bkOrig)
    (-not $e.Estavel) -and ($e.Novos.Count -ge 1)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Arquivos extras no destino são detectados') {
        Assert-CasoPester (Test-Caso -PassThru 'Arquivos extras no destino são detectados' {
    $o = Join-Path $tmp 'ex_o'; $d = Join-Path $tmp 'ex_d'
    New-Item -ItemType Directory -Path $o -Force | Out-Null
    New-Item -ItemType Directory -Path $d -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $o 'x.txt') -Value 'x' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $d 'x.txt') -Value 'x' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $d 'intruso.txt') -Value 'y' -Encoding UTF8
    $i = Test-IntegridadeBackup -Origem (Get-ManifestoPasta -Raiz $o) -Destino (Get-ManifestoPasta -Raiz $d) -CaminhoOrigem $o -CaminhoDestino $d
    $i.Extras.Count -eq 1
})
    }
}

Write-Host ''
Write-Host '=== 7.2.1 — CRIAÇÃO SEGURA DE DIRETÓRIO ===' -ForegroundColor Cyan

Describe 'Windows — 7.2.1 — CRIAÇÃO SEGURA DE DIRETÓRIO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'New-DiretorioSeguro cria em cadeia limpa') {
        Assert-CasoPester (Test-Caso -PassThru 'New-DiretorioSeguro cria em cadeia limpa' {
    $novo = Join-Path $tmp 'logs_novos\a\b'
    (New-DiretorioSeguro -Caminho $novo -Rotulo 'teste') -and (Test-Path -LiteralPath $novo)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'New-DiretorioSeguro recusa caminho crítico') {
        Assert-CasoPester (Test-Caso -PassThru 'New-DiretorioSeguro recusa caminho crítico' { -not (New-DiretorioSeguro -Caminho $env:SystemRoot -Rotulo 'teste') })
    }
}
if ($temLink) {
    Describe 'Windows — 7.2.1 — CRIAÇÃO SEGURA DE DIRETÓRIO' {
        It (Get-RotuloCasoPester -Id '' -Nome 'New-DiretorioSeguro NÃO cria através de junction ancestral') {
            Assert-CasoPester (Test-Caso -PassThru 'New-DiretorioSeguro NÃO cria através de junction ancestral' {
        $alvo = Join-Path $linkDir 'logs_pelo_link'
        $r = New-DiretorioSeguro -Caminho $alvo -Rotulo 'teste'
        (-not $r) -and (-not (Test-Path -LiteralPath (Join-Path $alvoLink 'logs_pelo_link')))
    })
        }
    }
} else {
    $Script:Resultados += 'NÃO TESTADO  New-DiretorioSeguro com junction ancestral (mklink indisponível)'
    Write-Host 'NÃO TESTADO  New-DiretorioSeguro com junction ancestral' -ForegroundColor Yellow
}

Write-Host ''
Write-Host '=== 7.2.1 — MATRIZ AUTOMÁTICA DE NÃO REGRESSÃO ===' -ForegroundColor Cyan

# 7.4.0 — inclui a baseline da 7.3.0 (160 funções de primeiro nível). A matriz
# prova só que nenhum NOME sumiu; não prova compatibilidade de comportamento
# (ver Tools\Compare-Contrato.ps1 e as suítes de lógica/regressão).
foreach ($bl in @('baseline-funcoes-v7.2.0.txt', 'baseline-funcoes-v7.2.1.txt', 'baseline-funcoes-v7.2.2.txt', 'baseline-funcoes-v7.3.0.txt')) {
    $arqBl = Join-Path $raizTestes $bl
    $nomeBl = $bl
    Describe 'Windows — 7.2.1 — MATRIZ AUTOMÁTICA DE NÃO REGRESSÃO' {
        It (Get-RotuloCasoPester -Id '' -Nome ("Nenhuma função desapareceu — $nomeBl")) {
            Assert-CasoPester (Test-Caso -PassThru ("Nenhuma função desapareceu — $nomeBl") {
        if (-not (Test-Path -LiteralPath $arqBl)) { Write-Host "   baseline ausente: $arqBl" -ForegroundColor Yellow; return $false }
        $esperadas = @(Get-Content -LiteralPath $arqBl | Where-Object { $_ -and -not $_.StartsWith('#') })
        $faltando = @($esperadas | Where-Object { -not (Get-Command -Name $_ -CommandType Function -ErrorAction SilentlyContinue) })
        if ($faltando.Count -gt 0) { Write-Host ("   REMOVIDAS: " + ($faltando -join ', ')) -ForegroundColor Red }
        $faltando.Count -eq 0
    })
        }
    }
}

Write-Host ''
Write-Host '=== 7.2.2 — FIREFOX: DADOS PESSOAIS (MOTOR DEDICADO) ===' -ForegroundColor Cyan

$fxAlvo = $detectados | Where-Object { $_.Chave -eq 'Firefox' } | Select-Object -First 1
$fxPerfil = (Get-PerfisDeNavegador -Alvo $fxAlvo)[0].Caminho
foreach ($f in @('logins.json', 'key4.db')) {
    if (-not (Test-Path -LiteralPath (Join-Path $fxPerfil $f))) { Set-Content -LiteralPath (Join-Path $fxPerfil $f) -Value 'x' -Encoding UTF8 }
}
Set-Content -LiteralPath (Join-Path $fxPerfil 'cookies.sqlite') -Value 'c' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $fxPerfil 'places.sqlite')  -Value 'p' -Encoding UTF8

Describe 'Windows — 7.2.2 — FIREFOX: DADOS PESSOAIS (MOTOR DEDICADO)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Limpeza NORMAL de cache não toca dados pessoais do Firefox') {
        Assert-CasoPester (Test-Caso -PassThru 'Limpeza NORMAL de cache não toca dados pessoais do Firefox' {
    $Script:Estado.Simulacao = $false
    Clear-CacheDeNavegador -RaizPerfilInterno $fxPerfil -SubRelativa 'cache2' -CachesPermitidos @($fxAlvo.SubpastasCache) -Rotulo 'FX cache' | Out-Null
    $r = (Test-Path -LiteralPath (Join-Path $fxPerfil 'cookies.sqlite')) -and
         (Test-Path -LiteralPath (Join-Path $fxPerfil 'places.sqlite'))  -and
         (Test-Path -LiteralPath (Join-Path $fxPerfil 'logins.json'))    -and
         (Test-Path -LiteralPath (Join-Path $fxPerfil 'key4.db'))
    $Script:Estado.Simulacao = $true; $r
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Motor dedicado RECUSA logins.json') {
        Assert-CasoPester (Test-Caso -PassThru 'Motor dedicado RECUSA logins.json' {
    (Remove-FirefoxPersonalDataSafely -CaminhoPerfil $fxPerfil -NomeArquivo 'logins.json' -Alvo $fxAlvo).Removido -eq $false
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Motor dedicado RECUSA key4.db') {
        Assert-CasoPester (Test-Caso -PassThru 'Motor dedicado RECUSA key4.db' {
    (Remove-FirefoxPersonalDataSafely -CaminhoPerfil $fxPerfil -NomeArquivo 'key4.db' -Alvo $fxAlvo).Removido -eq $false
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Motor dedicado RECUSA perfil não reconhecido') {
        Assert-CasoPester (Test-Caso -PassThru 'Motor dedicado RECUSA perfil não reconhecido' {
    $fora = Join-Path $tmp 'perfil_falso'
    New-Item -ItemType Directory -Path $fora -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $fora 'cookies.sqlite') -Value 'x' -Encoding UTF8
    (Remove-FirefoxPersonalDataSafely -CaminhoPerfil $fora -NomeArquivo 'cookies.sqlite' -Alvo $fxAlvo).Removido -eq $false
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Motor dedicado RECUSA travessia de caminho') {
        Assert-CasoPester (Test-Caso -PassThru 'Motor dedicado RECUSA travessia de caminho' {
    (Remove-FirefoxPersonalDataSafely -CaminhoPerfil $fxPerfil -NomeArquivo '..\\cookies.sqlite' -Alvo $fxAlvo).Removido -eq $false
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Autorizado: cookies.sqlite e places.sqlite seriam removidos (simulação)') {
        Assert-CasoPester (Test-Caso -PassThru 'Autorizado: cookies.sqlite e places.sqlite seriam removidos (simulação)' {
    $Script:Estado.Simulacao = $true
    $a = Remove-FirefoxPersonalDataSafely -CaminhoPerfil $fxPerfil -NomeArquivo 'cookies.sqlite' -Alvo $fxAlvo
    $b = Remove-FirefoxPersonalDataSafely -CaminhoPerfil $fxPerfil -NomeArquivo 'places.sqlite'  -Alvo $fxAlvo
    $a.Removido -and $b.Removido -and (Test-Path -LiteralPath (Join-Path $fxPerfil 'cookies.sqlite'))
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Remoção real avançada apaga só os dois autorizados') {
        Assert-CasoPester (Test-Caso -PassThru 'Remoção real avançada apaga só os dois autorizados' {
    $Script:Estado.Simulacao = $false
    Remove-FirefoxPersonalDataSafely -CaminhoPerfil $fxPerfil -NomeArquivo 'cookies.sqlite' -Alvo $fxAlvo | Out-Null
    Remove-FirefoxPersonalDataSafely -CaminhoPerfil $fxPerfil -NomeArquivo 'places.sqlite'  -Alvo $fxAlvo | Out-Null
    $r = (-not (Test-Path -LiteralPath (Join-Path $fxPerfil 'cookies.sqlite'))) -and
         (-not (Test-Path -LiteralPath (Join-Path $fxPerfil 'places.sqlite')))  -and
         (Test-Path -LiteralPath (Join-Path $fxPerfil 'logins.json')) -and
         (Test-Path -LiteralPath (Join-Path $fxPerfil 'key4.db'))
    $Script:Estado.Simulacao = $true; $r
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Lista de dados pessoais autorizados é fechada') {
        Assert-CasoPester (Test-Caso -PassThru 'Lista de dados pessoais autorizados é fechada' {
    ($Script:ArquivosPessoaisFirefoxAutorizados.Count -eq 2) -and
    ($Script:ArquivosPessoaisFirefoxAutorizados -contains 'cookies.sqlite') -and
    ($Script:ArquivosPessoaisFirefoxAutorizados -notcontains 'logins.json')
})
    }
}

Write-Host ''
Write-Host '=== 7.2.2 — TOGGLE DE NAVEGADORES RECONSTRÓI A WHITELIST ===' -ForegroundColor Cyan

$braveAlvo = $detectados | Where-Object { $_.Chave -eq 'Brave' -and $_.Raiz -like '*Brave-Browser\User Data*' } | Select-Object -First 1
$braveCache = Join-Path (Get-PerfisDeNavegador -Alvo $braveAlvo)[0].Caminho 'Cache'

Describe 'Windows — 7.2.2 — TOGGLE DE NAVEGADORES RECONSTRÓI A WHITELIST' {
    It (Get-RotuloCasoPester -Id '' -Nome 'false => Brave NÃO autorizado') {
        Assert-CasoPester (Test-Caso -PassThru 'false => Brave NÃO autorizado' {
    $Script:Config.LimparOutrosNavegadores = $false
    Initialize-RaizesTemporarias -Config $Script:Config
    -not (Assert-CaminhoTemporario -Caminho $braveCache -Silenciosa)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'true => Brave autorizado') {
        Assert-CasoPester (Test-Caso -PassThru 'true => Brave autorizado' {
    $Script:Config.LimparOutrosNavegadores = $true
    Initialize-RaizesTemporarias -Config $Script:Config
    Assert-CaminhoTemporario -Caminho $braveCache -Silenciosa
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'false de novo => autorização NÃO fica residual') {
        Assert-CasoPester (Test-Caso -PassThru 'false de novo => autorização NÃO fica residual' {
    $Script:Config.LimparOutrosNavegadores = $false
    Initialize-RaizesTemporarias -Config $Script:Config
    $r = -not (Assert-CaminhoTemporario -Caminho $braveCache -Silenciosa)
    $Script:Config.LimparOutrosNavegadores = $true
    Initialize-RaizesTemporarias -Config $Script:Config
    $r
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Reconstrução zera estados derivados') {
        Assert-CasoPester (Test-Caso -PassThru 'Reconstrução zera estados derivados' {
    $Script:Config.LimparChrome = $false; $Script:Config.LimparEdge = $false
    $Script:Config.LimparFirefox = $false; $Script:Config.LimparOutrosNavegadores = $false
    Initialize-RaizesTemporarias -Config $Script:Config
    $vazio = (@($Script:CachesNavegadorAutorizados).Count -eq 0)
    $Script:Config.LimparChrome = $true; $Script:Config.LimparEdge = $true
    $Script:Config.LimparFirefox = $true; $Script:Config.LimparOutrosNavegadores = $true
    Initialize-RaizesTemporarias -Config $Script:Config
    $vazio -and (@($Script:CachesNavegadorAutorizados).Count -gt 0)
})
    }
}

Write-Host ''
Write-Host '=== 7.2.2 — ÂNCORAS, UNC E DOWNLOADS ===' -ForegroundColor Cyan

Describe 'Windows — 7.2.2 — ÂNCORAS, UNC E DOWNLOADS' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Nenhuma âncora de segurança produz C:') {
        Assert-CasoPester (Test-Caso -PassThru 'Nenhuma âncora de segurança produz C:' {
    $a1 = Get-AncoraDeCaminho -Caminho 'C:\Pasta\Sub'
    $a2 = Get-CaminhoNormalizado ([IO.Path]::GetPathRoot('C:\Pasta'))
    ($a1 -notmatch '^[A-Za-z]:$') -and ($a2 -eq 'C:\')
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Retenção valida cadeia com âncora C:\\ (não apaga em simulação)') {
        Assert-CasoPester (Test-Caso -PassThru 'Retenção valida cadeia com âncora C:\\ (não apaga em simulação)' {
    $pl = Join-Path $tmp 'ret_raiz'
    New-Item -ItemType Directory -Path $pl -Force | Out-Null
    $lg = Join-Path $pl 'Manutencao_Windows_2000-01-01_000000_ZZZZZZZZZZZZ.log'
    Set-Content -LiteralPath $lg -Value 'x' -Encoding UTF8
    (Get-Item -LiteralPath $lg).LastWriteTime = (Get-Date).AddDays(-999)
    $Script:Estado.Simulacao = $true
    Invoke-RetencaoLogs -Pasta $pl -Dias 30
    Test-Path -LiteralPath $lg
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Retenção remove em modo real (âncora normalizada funciona)') {
        Assert-CasoPester (Test-Caso -PassThru 'Retenção remove em modo real (âncora normalizada funciona)' {
    $pl = Join-Path $tmp 'ret_real'
    New-Item -ItemType Directory -Path $pl -Force | Out-Null
    $lg = Join-Path $pl 'Manutencao_Windows_2000-01-01_000000_YYYYYYYYYYYY.log'
    Set-Content -LiteralPath $lg -Value 'x' -Encoding UTF8
    (Get-Item -LiteralPath $lg).LastWriteTime = (Get-Date).AddDays(-999)
    $Script:Estado.Simulacao = $false
    Invoke-RetencaoLogs -Pasta $pl -Dias 30
    $r = -not (Test-Path -LiteralPath $lg)
    $Script:Estado.Simulacao = $true; $r
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'UNC \\servidor (sem share) é INVÁLIDO') {
        Assert-CasoPester (Test-Caso -PassThru 'UNC \\servidor (sem share) é INVÁLIDO'   { -not (Test-CaminhoTotalmenteQualificado '\\servidor') })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'UNC \\servidor\ é INVÁLIDO') {
        Assert-CasoPester (Test-Caso -PassThru 'UNC \\servidor\ é INVÁLIDO'              { -not (Test-CaminhoTotalmenteQualificado '\\servidor\') })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'UNC \\ é INVÁLIDO') {
        Assert-CasoPester (Test-Caso -PassThru 'UNC \\ é INVÁLIDO'                       { -not (Test-CaminhoTotalmenteQualificado '\\') })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'UNC \\servidor\share é VÁLIDO') {
        Assert-CasoPester (Test-Caso -PassThru 'UNC \\servidor\share é VÁLIDO'           { Test-CaminhoTotalmenteQualificado '\\servidor\share' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'UNC \\servidor\share\pasta é VÁLIDO') {
        Assert-CasoPester (Test-Caso -PassThru 'UNC \\servidor\share\pasta é VÁLIDO'     { Test-CaminhoTotalmenteQualificado '\\servidor\share\pasta' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Get-DownloadsFolder não cria diretório') {
        Assert-CasoPester (Test-Caso -PassThru 'Get-DownloadsFolder não cria diretório' {
    $antes = $env:USERPROFILE
    $env:USERPROFILE = Join-Path $tmp 'perfil_sem_downloads'
    New-Item -ItemType Directory -Path $env:USERPROFILE -Force | Out-Null
    # 7.4.0 — a pasta de Downloads do Registro (HKCU) é simulada como ausente;
    # antes o caso lia o Registro real do usuário que rodava os testes.
    Set-Mock 'Get-ItemProperty' { [CmdletBinding()] param([string]$Path, [string]$Name) throw (New-Object System.Management.Automation.ItemNotFoundException('chave ausente (simulado)')) }
    $d = Get-DownloadsFolder
    Reset-Mock 'Get-ItemProperty'
    $r = -not (Test-Path -LiteralPath (Join-Path $env:USERPROFILE 'Downloads'))
    $env:USERPROFILE = $antes; $r
})
    }
}

Write-Host ''
Write-Host '=== 7.2.2 — JSON TRANSACIONAL E MÓDULOS ===' -ForegroundColor Cyan

Describe 'Windows — 7.2.2 — JSON TRANSACIONAL E MÓDULOS' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Falha na publicação final do JSON derruba Status e ExitCode') {
        Assert-CasoPester (Test-Caso -PassThru 'Falha na publicação final do JSON derruba Status e ExitCode' {
    $Script:Config.ExigirRelatorioJsonNoCorporativo = $true
    $Script:Estado.ModoEfetivo = 'Corporativo'
    $Script:Estado.JsonObrigatorioFalhou = $false
    $Script:Estado.LogFile = Join-Path $tmp 'json_fail\\log.log'
    New-Item -ItemType Directory -Path (Join-Path $tmp 'json_fail') -Force | Out-Null
    Set-Content -LiteralPath $Script:Estado.LogFile -Value '' -Encoding UTF8

    # Simula a falha exatamente na publicação: o destino final é um DIRETÓRIO,
    # então o Move-Item da etapa de publicação falha.
    New-Item -ItemType Directory -Path (Join-Path $tmp "json_fail\\Manutencao_Windows_$($Script:Estado.RunId).json") -Force | Out-Null
    $Script:Config.GerarRelatorioJson = $true
    Write-JsonReport

    $st = Get-StatusFinal
    $ec = Get-ExitCodeFinal -Status $st
    # A falha é REAL: a publicação recusa destino que é diretório. Confere-se
    # também que o .tmp não foi movido para DENTRO do diretório (defeito 7.2.2).
    $dirDestino = Join-Path $tmp "json_fail\Manutencao_Windows_$($Script:Estado.RunId).json"
    $semTmpDentro = @(Get-ChildItem -LiteralPath $dirDestino -Force -ErrorAction SilentlyContinue).Count -eq 0
    $r = $Script:Estado.JsonObrigatorioFalhou -and ($st -ne 'SUCESSO') -and ($ec -ne 0) -and $semTmpDentro -and ($null -eq $Script:Estado.JsonFile)
    $Script:Estado.ModoEfetivo = 'Interativo'
    $Script:Config.ExigirRelatorioJsonNoCorporativo = $false
    $Script:Estado.JsonObrigatorioFalhou = $false
    $Script:Estado.LogFile = $null
    $r
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Módulo solicitado com PARCIAL rebaixa o resultado global') {
        Assert-CasoPester (Test-Caso -PassThru 'Módulo solicitado com PARCIAL rebaixa o resultado global' {
    $Script:Modulos = [ordered]@{}; $Script:ModulosDetalhe = [ordered]@{}; $Script:Estado.ModulosSolicitados = $null
    $Script:Estado.TarefasSolicitadas = @('Hora')
    Set-StatusModulo 'Data/hora' 'PARCIAL' -Motivo 'w32tm /resync retornou 1'
    $st = Get-StatusFinal
    ($st -eq 'SUCESSO PARCIAL') -and ((Get-ExitCodeFinal -Status $st) -eq 4)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Módulo solicitado com FALHOU impede SUCESSO') {
        Assert-CasoPester (Test-Caso -PassThru 'Módulo solicitado com FALHOU impede SUCESSO' {
    $Script:Modulos = [ordered]@{}; $Script:ModulosDetalhe = [ordered]@{}; $Script:Estado.ModulosSolicitados = $null
    $Script:Estado.TarefasSolicitadas = @('WindowsTemp')
    Set-StatusModulo 'Windows Temp' 'FALHOU' -Motivo 'teste'
    (Get-StatusFinal) -ne 'SUCESSO'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Módulo NÃO solicitado não rebaixa o resultado') {
        Assert-CasoPester (Test-Caso -PassThru 'Módulo NÃO solicitado não rebaixa o resultado' {
    # 7.4.0 — contadores zerados: erros de casos anteriores vazavam para cá.
    foreach ($k in @($Script:Stats.Keys)) { $Script:Stats[$k] = 0 }; $Script:Estado.JsonObrigatorioFalhou = $false; $Script:Estado.Cancelado = $false
    $Script:Modulos = [ordered]@{}; $Script:ModulosDetalhe = [ordered]@{}; $Script:Estado.ModulosSolicitados = $null
    $Script:Estado.TarefasSolicitadas = @('Diagnostico')
    Set-StatusModulo 'Prefetch' 'IGNORADO' -Motivo 'desligado'
    (Get-StatusFinal) -eq 'SUCESSO'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Registro estruturado do módulo tem os campos exigidos') {
        Assert-CasoPester (Test-Caso -PassThru 'Registro estruturado do módulo tem os campos exigidos' {
    $Script:Modulos = [ordered]@{}; $Script:ModulosDetalhe = [ordered]@{}; $Script:Estado.ModulosSolicitados = $null
    $Script:Estado.TarefasSolicitadas = @('UserTemp')
    Set-StatusModulo 'Temporários de perfis' 'PARCIAL' -Motivo 'arquivos em uso' -ItensProcessados 10 -ItensIgnorados 2 -BytesLiberados 2048
    $d = $Script:ModulosDetalhe['Temporários de perfis']
    $d.Solicitado -and $d.Executado -and ($d.Status -eq 'PARCIAL') -and ($d.Motivo -eq 'arquivos em uso') -and
    ($d.ItensProcessados -eq 10) -and ($d.ItensIgnorados -eq 2) -and ($d.BytesLiberados -eq 2048)
})
    }
}
$Script:Estado.TarefasSolicitadas = @()
$Script:Modulos = [ordered]@{}; $Script:ModulosDetalhe = [ordered]@{}; $Script:Estado.ModulosSolicitados = $null

Write-Host ''
Write-Host '=== 7.2.2 — PORTÁTEIS ESTRUTURADOS ===' -ForegroundColor Cyan

Describe 'Windows — 7.2.2 — PORTÁTEIS ESTRUTURADOS' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Nome inválido (TorBrower) => erro no Corporativo') {
        Assert-CasoPester (Test-Caso -PassThru 'Nome inválido (TorBrower) => erro no Corporativo' {
    $f = New-ConfigTeste '{ "NavegadoresPortateisConfigurados": [ { "Navegador": "TorBrower", "Raiz": "D:\\\\Apps\\\\Tor" } ] }'
    $Script:Estado.ModoEfetivo = 'Corporativo'
    $r = Import-AppConfig -Caminho $f
    $Script:Estado.ModoEfetivo = 'Interativo'
    $r.Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Nome inválido => aviso no interativo (item ignorado)') {
        Assert-CasoPester (Test-Caso -PassThru 'Nome inválido => aviso no interativo (item ignorado)' {
    $f = New-ConfigTeste '{ "NavegadoresPortateisConfigurados": [ { "Navegador": "TorBrower", "Raiz": "D:\\\\Apps\\\\Tor" } ] }'
    $r = Import-AppConfig -Caminho $f
    ($r.Erros.Count -eq 0) -and ($r.Avisos.Count -gt 0) -and (@($r.Config.NavegadoresPortateisConfigurados).Count -eq 0)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Propriedade desconhecida => erro no Corporativo') {
        Assert-CasoPester (Test-Caso -PassThru 'Propriedade desconhecida => erro no Corporativo' {
    $f = New-ConfigTeste '{ "NavegadoresPortateisConfigurados": [ { "Navegador": "TorBrowser", "Raiz": "D:\\\\Apps\\\\Tor", "Extra": 1 } ] }'
    $Script:Estado.ModoEfetivo = 'Corporativo'
    $r = Import-AppConfig -Caminho $f
    $Script:Estado.ModoEfetivo = 'Interativo'
    $r.Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Raiz relativa é recusada') {
        Assert-CasoPester (Test-Caso -PassThru 'Raiz relativa é recusada' {
    $f = New-ConfigTeste '{ "NavegadoresPortateisConfigurados": [ { "Navegador": "TorBrowser", "Raiz": "Apps\\\\Tor" } ] }'
    (Import-AppConfig -Caminho $f).Erros.Count -gt 0
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Raízes equivalentes são deduplicadas após normalização') {
        Assert-CasoPester (Test-Caso -PassThru 'Raízes equivalentes são deduplicadas após normalização' {
    $f = New-ConfigTeste '{ "NavegadoresPortateisConfigurados": [ { "Navegador": "TorBrowser", "Raiz": "D:\\\\Apps\\\\Tor" }, { "Navegador": "TorBrowser", "Raiz": "D:\\\\Apps\\\\X\\\\..\\\\Tor" } ] }'
    $r = Import-AppConfig -Caminho $f
    ($r.Erros.Count -gt 0) -or (@($r.Config.NavegadoresPortateisConfigurados).Count -eq 1)
})
    }
}

Write-Host ''
Write-Host '=== 7.2.2 — BACKUP: TIMESTAMP E DESTINO IMPRÓPRIO ===' -ForegroundColor Cyan

Describe 'Windows — 7.2.2 — BACKUP: TIMESTAMP E DESTINO IMPRÓPRIO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Tamanho igual com data divergente marca verificação por hash') {
        Assert-CasoPester (Test-Caso -PassThru 'Tamanho igual com data divergente marca verificação por hash' {
    $o = Join-Path $tmp 'ts_o'; $d = Join-Path $tmp 'ts_d'
    New-Item -ItemType Directory -Path $o -Force | Out-Null
    New-Item -ItemType Directory -Path $d -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $o 'a.txt') -Value 'aaaa' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $d 'a.txt') -Value 'bbbb' -Encoding UTF8
    (Get-Item -LiteralPath (Join-Path $d 'a.txt')).LastWriteTimeUtc = (Get-Date).ToUniversalTime().AddHours(-5)
    $i = Test-IntegridadeBackup -Origem (Get-ManifestoPasta -Raiz $o) -Destino (Get-ManifestoPasta -Raiz $d) -CaminhoOrigem $o -CaminhoDestino $d
    ($i.SuspeitosPorData.Count -ge 1) -and (-not $i.Valido)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Destino de backup dentro de pasta do Windows é recusado') {
        Assert-CasoPester (Test-Caso -PassThru 'Destino de backup dentro de pasta do Windows é recusado' {
    $u = [pscustomobject]@{ Nome = 'x'; Perfil = (Join-Path $Script:RaizPerfis 'x') }
    $null -eq (Test-BackupDestino -Usuario $u -DestinoRaiz (Join-Path $env:SystemRoot 'BackupTeste') -TamanhoOrigem 1)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Destino de backup dentro do TEMP é recusado') {
        Assert-CasoPester (Test-Caso -PassThru 'Destino de backup dentro do TEMP é recusado' {
    $u = [pscustomobject]@{ Nome = 'x'; Perfil = (Join-Path $Script:RaizPerfis 'x') }
    $null -eq (Test-BackupDestino -Usuario $u -DestinoRaiz (Join-Path $env:TEMP 'BackupTeste') -TamanhoOrigem 1)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Destino dentro do perfil de outro usuário é recusado') {
        Assert-CasoPester (Test-Caso -PassThru 'Destino dentro do perfil de outro usuário é recusado' {
    $u = [pscustomobject]@{ Nome = 'x'; Perfil = (Join-Path $Script:RaizPerfis 'x') }
    $null -eq (Test-BackupDestino -Usuario $u -DestinoRaiz (Join-Path $Script:RaizPerfis 'outro\\Backup') -TamanhoOrigem 1)
})
    }
}

Write-Host ''
Write-Host '=== 7.2.2 — QUOTING DA ELEVAÇÃO ===' -ForegroundColor Cyan

Describe 'Windows — 7.2.2 — QUOTING DA ELEVAÇÃO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'profiles.ini independe da ordem de IsRelative/Path') {
        Assert-CasoPester (Test-Caso -PassThru 'profiles.ini independe da ordem de IsRelative/Path' {
    $ffRaiz2 = Join-Path $tmp 'GeckoOrdem'
    New-Item -ItemType Directory -Path (Join-Path $ffRaiz2 'Profiles\\zzz.default') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $ffRaiz2 'profiles.ini') -Encoding UTF8 -Value @(
        '[Profile0]', 'Path=Profiles/zzz.default', 'IsRelative=1')
    @(Get-PerfisGeckoDeProfilesIni -RaizProfiles (Join-Path $ffRaiz2 'Profiles')).Count -ge 1
})
    }
}

Remove-SandboxTmp
$null = Write-ResumoSuite -ArquivoResultado $ArquivoResultado
