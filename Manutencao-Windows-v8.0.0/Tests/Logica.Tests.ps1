#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte PORTÁVEL de testes de lógica — Manutenção Windows Unificada (criada na
    v7.3.0; migrada para a importação controlada na v7.4.0).
.DESCRIPTION
    Testa decisões (inatividade, proteções, processos, identidade, hora,
    TPM/Secure Boot/certificados, DISM/SFC/CHKDSK, política de 365 dias,
    agregação de status, código de saída, publicação JSON, quoting da elevação)
    com dependências SIMULADAS: funções homônimas definidas aqui sombreiam os
    cmdlets (Get-CimInstance, Invoke-CimMethod, Set-ItemProperty, ...), e o
    Tests\Harness.ps1 reprova qualquer dependência que não tenha sido simulada.
    Casos que codificavam comportamento inseguro da 7.3.0 estão marcados
    "7.4.0 — ALTERADO". NÃO toca o sistema: nenhuma conta, perfil, serviço,
    registro ou firmware.
    Roda no Windows PowerShell 5.1 e no PowerShell 7 (inclusive fora do Windows).
    O que depende de Windows real está em Invoke-Tests.ps1 e TESTES-MANUAIS.md.
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [switch]$Detalhado
)

# ---------------------------------------------------------------------------
# 7.4.0 — Carga CONTROLADA (Tests\Harness.ps1): parser primeiro, dot-source
# até a guarda de importação (ou só o prefixo de definições em versões
# antigas) e sandbox que reprova toda dependência não simulada. Substitui o
# carregamento anterior por AST + Invoke-Expression, que avaliava qualquer
# atribuição $Script:* e todas as funções aninhadas fora de contexto.
# ---------------------------------------------------------------------------
. (Join-Path $PSScriptRoot 'Harness.ps1')
$Script:H.Suite = 'Logica'; $Script:H.Detalhado = [bool]$Detalhado
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwlogica'
Write-Host ("Script: {0} | importação: {1}" -f $ScriptPath, $plano.Modo) -ForegroundColor DarkGray
Write-Host ("PowerShell {0} ({1}) em {2}" -f $PSVersionTable.PSVersion, $PSVersionTable.PSEdition,
    $(if ($PSVersionTable.OS) { $PSVersionTable.OS } else { 'Windows' })) -ForegroundColor DarkGray
# 7.3.4 — contrato POR RELEASE (decisão do usuário: exclusão de perfis sem travas de configuração e sem backup): até a
# 7.3.3 vale o contrato antigo dos casos marcados "7.3.4+"; a partir da 7.3.4-sem-travas, o novo (Test-ReleaseAtualDesde)
$Script:Desde734 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.4-sem-travas'

# Parâmetros do script principal lidos pelas funções ($DiasInatividade mantém
# o padrão: o ValidateRange 1..3650 do script vale também no dot-source).
$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $LogPath = $null; $ConfigPath = $null

# Infraestrutura de simulação (Add-Chamada/Get-Chamadas/Test-Caso vêm do harness)
function Write-Log { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
function Write-Titulo { param([string]$T) }
# Contexto elevado simulado (o harness usa $false por padrão, de forma determinística).
function Test-Administrator { return $true }

$Script:TmpBase = $Script:H.TmpBase
$Script:RaizPerfis = Join-Path $Script:TmpBase 'Users'
New-Item -ItemType Directory -Path $Script:RaizPerfis -Force | Out-Null
$Script:RelogioFixoUtc = [datetime]::SpecifyKind([datetime]'2026-09-25T12:00:00', [DateTimeKind]::Utc)

function Reset-Estado {
    $Script:Estado.RunId = 'TESTE0000001'
    $Script:Estado.ModoEfetivo = 'Interativo'
    $Script:Estado.Simulacao = $false
    $Script:Estado.DestrutivoBloqueado = $false
    $Script:Estado.ModulosSolicitados = $null
    $Script:Estado.TarefasSolicitadas = @()
    $Script:Estado.TarefasInvalidas = $false
    $Script:Estado.Cancelado = $false
    $Script:Estado.JsonObrigatorioFalhou = $false
    $Script:Estado.JsonFile = $null
    $Script:Estado.Hora = $null
    $Script:Estado.Seguranca = $null
    $Script:Estado.PreparacaoConcluida = $false
    $Script:Estado.PoliticaAtiva = 'Manual'
    $Script:Estado.ReferenciaTemporalConfiavel = $true
    $Script:Estado.MotivoReferenciaTemporal = 'teste'
    $Script:Estado.ReferenciaTemporalValidaAteSeg = [double]::MaxValue   # 7.4.0: evidência vigente
    $Script:Estado.ExitCodeFinal = 1
    $Script:Modulos = [ordered]@{}; $Script:ModulosDetalhe = [ordered]@{}
    foreach ($k in @($Script:Stats.Keys)) { $Script:Stats[$k] = 0 }
    $Script:Config = Get-DefaultConfig
    $Script:Ambiente = [pscustomobject]@{
        Administrador = $true; UsuarioSID = 'S-1-5-21-9-9-9-1001'; Usuario = 'tester'; Sessoes = @(); SessoesCompleto = $true
        PartOfDomain = $false; PapelMaquina = 1; PapelMaquinaTexto = 'Estação'; Computador = 'PC-TESTE'
        SO = 'Windows'; Versao = '10.0'; Build = 26100; Arquitetura = '64 bits'; Geracao = 'UEFI'; TipoIngresso = 'Grupo de trabalho'
    }
    $Script:ContasLocaisCompleto = $true
    $Script:Log.Clear(); $Script:Chamadas.Clear()
    # rc3 (contrato): evidência vigente exige âncora validada coerente.
    Set-EvidenciaTemporalTeste -Utc $Script:RelogioFixoUtc
}
function Reset-EstadoRelogio {
    <# rc3: estado LIMPO para testar o relógio (sem âncora nem evidência). #>
    Reset-Estado
    $Script:ReferenciaTempo = $null; $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.ReferenciaTemporalValidaAteSeg = $null
}

function New-Uso {
    param([double]$Dias, [bool]$Confiavel = $true)
    if (-not $Confiavel) { return [pscustomobject]@{ TemFonteConfiavel = $false; DataConservadora = $null; DiasInatividade = -1; DiasInatividadeExato = -1; FonteConfiavel = $null } }
    [pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = $Script:RelogioFixoUtc.AddDays(-$Dias)
                       DiasInatividade = [int][Math]::Floor($Dias); DiasInatividadeExato = $Dias; FonteConfiavel = 'teste' }
}
function New-Perfil {
    param([string]$Sid, [string]$Nome = 'joao', [bool]$Loaded = $false)
    [pscustomobject]@{ SID = $Sid; LocalPath = (Join-Path $Script:RaizPerfis $Nome); Loaded = $Loaded; Special = $false; LastUseTime = $Script:RelogioFixoUtc.AddDays(-400) }
}

# ===========================================================================
Write-Host ''; Write-Host '=== CONTRATO DE ESTADO DOS MÓDULOS ===' -ForegroundColor Cyan
Reset-Estado
Register-Solicitacao -Modulos @('X') -Origem 'Menu'
Set-StatusModulo 'X' 'SIMULADO' -Realizado $true
$d = $Script:ModulosDetalhe['X']
Describe 'Logica — CONTRATO DE ESTADO DOS MÓDULOS' {
    It (Get-RotuloCasoPester -Id '' -Nome 'SIMULADO nunca é Executado nem Realizado (mesmo com -Realizado $true)') {
        Assert-CasoPester (Test-Caso -PassThru 'SIMULADO nunca é Executado nem Realizado (mesmo com -Realizado $true)' { (-not $d.Executado) -and (-not $d.Realizado) -and $d.Simulado })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Origem da solicitação registrada') {
        Assert-CasoPester (Test-Caso -PassThru 'Origem da solicitação registrada' { $d.Solicitado -and ($d.OrigemDaSolicitacao -eq 'Menu') -and ($d.RunId -eq 'TESTE0000001') })
    }
}
Set-StatusModulo 'Y' 'CONCLUÍDO'
Describe 'Logica — CONTRATO DE ESTADO DOS MÓDULOS' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Módulo legado CONCLUÍDO => Realizado (compatibilidade)') {
        Assert-CasoPester (Test-Caso -PassThru 'Módulo legado CONCLUÍDO => Realizado (compatibilidade)' { [bool]$Script:ModulosDetalhe['Y'].Realizado })
    }
}
Set-StatusModulo 'Z' 'FALHOU' -Tentado $true
Describe 'Logica — CONTRATO DE ESTADO DOS MÓDULOS' {
    It (Get-RotuloCasoPester -Id '' -Nome 'FALHOU => Tentado, NÃO Realizado') {
        Assert-CasoPester (Test-Caso -PassThru 'FALHOU => Tentado, NÃO Realizado' { $Script:ModulosDetalhe['Z'].Tentado -and -not $Script:ModulosDetalhe['Z'].Realizado })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Status textual legado preservado em $Script:Modulos') {
        Assert-CasoPester (Test-Caso -PassThru 'Status textual legado preservado em $Script:Modulos' { $Script:Modulos['Z'] -eq 'FALHOU' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Novos estados aceitos (NÃO APLICÁVEL / PENDENTE REINICIALIZAÇÃO / EM EXECUÇÃO)') {
        Assert-CasoPester (Test-Caso -PassThru 'Novos estados aceitos (NÃO APLICÁVEL / PENDENTE REINICIALIZAÇÃO / EM EXECUÇÃO)' {
    Set-StatusModulo 'N1' 'NÃO APLICÁVEL'; Set-StatusModulo 'N2' 'PENDENTE REINICIALIZAÇÃO'; Set-StatusModulo 'N3' 'EM EXECUÇÃO'
    $Script:Modulos.Contains('N1') -and $Script:Modulos.Contains('N2') -and $Script:Modulos.Contains('N3')
})
    }
}

# ===========================================================================
Write-Host ''; Write-Host '=== AGREGAÇÃO E CÓDIGO DE SAÍDA ===' -ForegroundColor Cyan
Reset-Estado; Register-Solicitacao -Modulos @('Data/hora') -Origem 'Preparacao'; Set-StatusModulo 'Data/hora' 'PARCIAL'
Describe 'Logica — AGREGAÇÃO E CÓDIGO DE SAÍDA' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Hora solicitada PARCIAL => SUCESSO PARCIAL e código 4') {
        Assert-CasoPester (Test-Caso -PassThru 'Hora solicitada PARCIAL => SUCESSO PARCIAL e código 4' { ((Get-StatusFinal) -eq 'SUCESSO PARCIAL') -and ((Get-ExitCodeFinal -Status (Get-StatusFinal)) -eq 4) })
    }
}
Reset-Estado; Register-Solicitacao -Modulos @('Windows Temp') -Origem 'Menu'; Set-StatusModulo 'Windows Temp' 'FALHOU'
Describe 'Logica — AGREGAÇÃO E CÓDIGO DE SAÍDA' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Módulo solicitado FALHOU => nunca SUCESSO, código ≠ 0') {
        Assert-CasoPester (Test-Caso -PassThru 'Módulo solicitado FALHOU => nunca SUCESSO, código ≠ 0' { ((Get-StatusFinal) -ne 'SUCESSO') -and ((Get-ExitCodeFinal -Status (Get-StatusFinal)) -ne 0) })
    }
}
Reset-Estado; Register-Solicitacao -Modulos @('Imagem (DISM RestoreHealth)') -Origem 'Menu'; Set-StatusModulo 'Imagem (DISM RestoreHealth)' 'PENDENTE REINICIALIZAÇÃO'
Describe 'Logica — AGREGAÇÃO E CÓDIGO DE SAÍDA' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Pendente de reinicialização (solicitado) => SUCESSO PARCIAL') {
        Assert-CasoPester (Test-Caso -PassThru 'Pendente de reinicialização (solicitado) => SUCESSO PARCIAL' { (Get-StatusFinal) -eq 'SUCESSO PARCIAL' })
    }
}
Reset-Estado; Set-StatusModulo 'Prefetch' 'IGNORADO'
Describe 'Logica — AGREGAÇÃO E CÓDIGO DE SAÍDA' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Módulo NÃO solicitado IGNORADO não rebaixa o resultado') {
        Assert-CasoPester (Test-Caso -PassThru 'Módulo NÃO solicitado IGNORADO não rebaixa o resultado' { (Get-StatusFinal) -eq 'SUCESSO' })
    }
}
Reset-Estado; $Script:Estado.JsonObrigatorioFalhou = $true
Describe 'Logica — AGREGAÇÃO E CÓDIGO DE SAÍDA' {
    It (Get-RotuloCasoPester -Id '' -Nome 'JSON obrigatório falhou => status ≠ SUCESSO e código ≠ 0') {
        Assert-CasoPester (Test-Caso -PassThru 'JSON obrigatório falhou => status ≠ SUCESSO e código ≠ 0' { ((Get-StatusFinal) -ne 'SUCESSO') -and ((Get-ExitCodeFinal -Status (Get-StatusFinal)) -ne 0) })
    }
}
Reset-Estado; $Script:Estado.TarefasInvalidas = $true
Describe 'Logica — AGREGAÇÃO E CÓDIGO DE SAÍDA' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Tarefas inválidas => código 7') {
        Assert-CasoPester (Test-Caso -PassThru 'Tarefas inválidas => código 7' { (Get-ExitCodeFinal -Status 'FALHA') -eq 7 })
    }
}

# ===========================================================================
Write-Host ''; Write-Host '=== INATIVIDADE ESTRITA (RELÓGIO INJETADO) ===' -ForegroundColor Cyan
Describe 'Logica — INATIVIDADE ESTRITA (RELÓGIO INJETADO)' {
    It (Get-RotuloCasoPester -Id '' -Nome '364,99 dias NÃO excede 365') {
        Assert-CasoPester (Test-Caso -PassThru '364,99 dias NÃO excede 365'            { -not (Test-InatividadeExcedida -Uso (New-Uso 364.99) -Dias 365).Excedida })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Exatamente 365 dias NÃO excede') {
        Assert-CasoPester (Test-Caso -PassThru 'Exatamente 365 dias NÃO excede'        { -not (Test-InatividadeExcedida -Uso (New-Uso 365) -Dias 365).Excedida })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '365 dias + 1 segundo EXCEDE') {
        Assert-CasoPester (Test-Caso -PassThru '365 dias + 1 segundo EXCEDE'           { (Test-InatividadeExcedida -Uso (New-Uso (365 + 1 / 86400)) -Dias 365).Excedida })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '400 dias EXCEDE (código EXCEDIDA)') {
        Assert-CasoPester (Test-Caso -PassThru '400 dias EXCEDE (código EXCEDIDA)'     { (Test-InatividadeExcedida -Uso (New-Uso 400) -Dias 365).Codigo -eq 'EXCEDIDA' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Data futura NUNCA comprova (DATA_FUTURA)') {
        Assert-CasoPester (Test-Caso -PassThru 'Data futura NUNCA comprova (DATA_FUTURA)' { (Test-InatividadeExcedida -Uso (New-Uso -2) -Dias 365).Codigo -eq 'DATA_FUTURA' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Sem fonte NUNCA comprova (SEM_FONTE)') {
        Assert-CasoPester (Test-Caso -PassThru 'Sem fonte NUNCA comprova (SEM_FONTE)'  { (Test-InatividadeExcedida -Uso (New-Uso 0 -Confiavel $false) -Dias 365).Codigo -eq 'SEM_FONTE' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Uso nulo NUNCA comprova') {
        Assert-CasoPester (Test-Caso -PassThru 'Uso nulo NUNCA comprova'               { -not (Test-InatividadeExcedida -Uso $null -Dias 365).Excedida })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Fontes conflitantes: prevalece a mais recente (conservador)') {
        Assert-CasoPester (Test-Caso -PassThru 'Fontes conflitantes: prevalece a mais recente (conservador)' {
    $p = [pscustomobject]@{ SID = 'S-1-5-21-1-1-1-1005'; LocalPath = (Join-Path $Script:RaizPerfis 'conflito'); LastUseTime = $Script:RelogioFixoUtc.AddDays(-500) }
    $c = @{ 'S-1-5-21-1-1-1-1005' = [pscustomobject]@{ Nome = 'conflito'; LastLogon = $Script:RelogioFixoUtc.AddDays(-10) } }
    $u = Get-UltimoUsoPerfil -Perfil $p -ContasLocais $c
    -not (Test-InatividadeExcedida -Uso $u -Dias 365).Excedida
})
    }
}

# ===========================================================================
Write-Host ''; Write-Host '=== PROTEÇÕES DE USUÁRIO (CÓDIGOS ESTÁVEIS) ===' -ForegroundColor Cyan
$sidU = 'S-1-5-21-1-1-1-1005'
$contas = @{ $sidU = [pscustomobject]@{ Nome = 'joao'; Desabilitada = $false; Bloqueada = $false; LastLogon = $null } }
$admLimpo = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
# 7.4.0 — formato por SID com completude por fonte (Get-DependenciasDeContas).
function New-Deps { param([hashtable]$PorSid = @{}, [bool]$TarefasConsultadas = $true)
    [pscustomobject]@{ PorSid = $PorSid; NaoResolvidos = @(); Completo = $TarefasConsultadas; Mapa = @{}
        Fontes = [ordered]@{ Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $true; Erro = $null }
                             Tarefas  = [pscustomobject]@{ Nome = 'Tarefas';  Disponivel = $true; Consultada = $TarefasConsultadas; Erro = $(if ($TarefasConsultadas) { $null } else { 'simulado' }) } } } }
$depsVazio = New-Deps
function Get-Codigos { param($Perfil, $Admins = $admLimpo, $Uso = $null, $Politica = 'Manual', $Deps = $depsVazio, $Contas = $contas, $PrivilegioAD = $null)
    $extra = @{}; if ((Get-Command Test-ProtectedUser).Parameters.ContainsKey('PrivilegioAD')) { $extra.PrivilegioAD = $PrivilegioAD }   # rc8
    # 7.5 — precedência: 400 dias é da Local >365 dias; a Manual (= Local >180 dias) usa 200 dias por padrão
    if (-not $Uso) { $Uso = New-Uso $(if ($Politica -eq 'Manual') { 200 } else { 400 }) }
    Get-CodigosMotivo (Test-ProtectedUser -Perfil $Perfil -Admins $Admins -ContasLocais $Contas -MachineSid 'S-1-5-21-1-1-1' -Uso $Uso -Dias 365 -Politica $Politica -Dependencias $Deps @extra) }

# rc8 (contrato novo): a exclusão assistida (Manual) exige backup — as linhas de base ligam o backup
Reset-Estado; $Script:Config.ExcluirContasLocais = $true; $Script:Config.CriarBackupPerfil = $true; $Script:Config.DestinoBackup = 'D:\BackupPerfis'
# 7.5 — cada regra tem chave PRÓPRIA e identidade local exige PermitirRemoverContaLocal (conta + perfil)
$Script:Config.PermitirPoliticaLocal180 = $true; $Script:Config.PermitirPoliticaLocal365 = $true; $Script:Config.PermitirRemoverContaLocal = $true
Describe 'Logica — PROTEÇÕES DE USUÁRIO (CÓDIGOS ESTÁVEIS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Linha de base: conta local comum inativa é elegível (sem motivos)') {
        Assert-CasoPester (Test-Caso -PassThru 'Linha de base: conta local comum inativa é elegível (sem motivos)' { @(Get-Codigos -Perfil (New-Perfil $sidU)).Count -eq 0 })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Administrador direto => [ADMIN]') {
        Assert-CasoPester (Test-Caso -PassThru 'Administrador direto => [ADMIN]' { (Get-Codigos -Perfil (New-Perfil $sidU) -Admins ([pscustomobject]@{ Sids = @($sidU); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true })) -contains 'ADMIN' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Grupo aninhado não expandido => [ADMIN_INDET]') {
        Assert-CasoPester (Test-Caso -PassThru 'Grupo aninhado não expandido => [ADMIN_INDET]' { (Get-Codigos -Perfil (New-Perfil $sidU) -Admins ([pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $false })) -contains 'ADMIN_INDET' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Administrador também é protegido na política 365') {
        Assert-CasoPester (Test-Caso -PassThru 'Administrador também é protegido na política 365' {
    $Script:Config.ExcluirInativos365SemBackup = $true
    (Get-Codigos -Perfil (New-Perfil $sidU) -Politica 'Inativos365' -Admins ([pscustomobject]@{ Sids = @($sidU); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true })) -contains 'ADMIN'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Perfil carregado => [CARREGADO]') {
        Assert-CasoPester (Test-Caso -PassThru 'Perfil carregado => [CARREGADO]' { (Get-Codigos -Perfil (New-Perfil $sidU -Loaded $true)) -contains 'CARREGADO' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Usuário atual => [ATUAL]') {
        Assert-CasoPester (Test-Caso -PassThru 'Usuário atual => [ATUAL]' { $Script:Ambiente.UsuarioSID = $sidU; $r = (Get-Codigos -Perfil (New-Perfil $sidU)) -contains 'ATUAL'; $Script:Ambiente.UsuarioSID = 'S-1-5-21-9-9-9-1001'; $r })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Sessão desconectada => [SESSAO]') {
        Assert-CasoPester (Test-Caso -PassThru 'Sessão desconectada => [SESSAO]' {
    $Script:Ambiente.Sessoes = @([pscustomobject]@{ SID = $sidU; Usuario = 'joao'; Estado = 'Desconectada' })
    $r = (Get-Codigos -Perfil (New-Perfil $sidU)) -contains 'SESSAO'; $Script:Ambiente.Sessoes = @(); $r
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Conta de serviço (S-1-5-80) => [SERVICO]') {
        Assert-CasoPester (Test-Caso -PassThru 'Conta de serviço (S-1-5-80) => [SERVICO]' { (Get-Codigos -Perfil (New-Perfil 'S-1-5-80-123-456' 'svc')) -contains 'SERVICO' })
    }
    
    # 7.4.0 — a conta é informada no mapa: antes o caso consultava o WMI REAL
    # (Test-ContaLocalAusentePorSid) sem perceber; a sandbox agora reprova isso.
    It (Get-RotuloCasoPester -Id '' -Nome 'RID 500 => [RID]') {
        Assert-CasoPester (Test-Caso -PassThru 'RID 500 => [RID]' { (Get-Codigos -Perfil (New-Perfil 'S-1-5-21-1-1-1-500' 'x500') -Contas @{ 'S-1-5-21-1-1-1-500' = [pscustomobject]@{ Nome = 'x500'; Desabilitada = $true; Bloqueada = $false; LastLogon = $null } }) -contains 'RID' })
    }
    
    # 7.4.0 — associação por SID; fonte incompleta tem código próprio.
    It (Get-RotuloCasoPester -Id '' -Nome 'Conta usada por serviço/tarefa (por SID) => [DEPENDENCIA]') {
        Assert-CasoPester (Test-Caso -PassThru 'Conta usada por serviço/tarefa (por SID) => [DEPENDENCIA]' { (Get-Codigos -Perfil (New-Perfil $sidU) -Deps (New-Deps -PorSid @{ $sidU = @('serviço Backup') })) -contains 'DEPENDENCIA' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Inventário de dependências incompleto => [DEPENDENCIA_FONTE]') {
        Assert-CasoPester (Test-Caso -PassThru 'Inventário de dependências incompleto => [DEPENDENCIA_FONTE]' { (Get-Codigos -Perfil (New-Perfil $sidU) -Deps (New-Deps -TarefasConsultadas $false)) -contains 'DEPENDENCIA_FONTE' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Trava Manual desligada => [TRAVA] (7.3.4+: sem trava, nenhum [TRAVA])') {
        Assert-CasoPester (Test-Caso -PassThru 'Trava Manual desligada => [TRAVA] (7.3.4+: sem trava, nenhum [TRAVA])' { $Script:Config.ExcluirContasLocais = $false; $c = @(Get-Codigos -Perfil (New-Perfil $sidU)); $Script:Config.ExcluirContasLocais = $true
            if ($Script:Desde734) { $c -notcontains 'TRAVA' } else { $c -contains 'TRAVA' } })
    }

    # 7.5 — a chave da regra Local >365 dias é PermitirPoliticaLocal365 (a legada não liga nem desliga nada)
    It (Get-RotuloCasoPester -Id '' -Nome 'Política 365 desligada => [TRAVA] (7.3.4+: chave legada, nenhum [TRAVA])') {
        Assert-CasoPester (Test-Caso -PassThru 'Política 365 desligada => [TRAVA] (7.3.4+: chave legada, nenhum [TRAVA])' { $Script:Config.PermitirPoliticaLocal365 = $false; $c = @(Get-Codigos -Perfil (New-Perfil $sidU) -Politica 'Inativos365'); $Script:Config.PermitirPoliticaLocal365 = $true
            if ($Script:Desde734) { $c -notcontains 'TRAVA' } else { $c -contains 'TRAVA' } })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Política 365 com relógio não validado => [RELOGIO]') {
        Assert-CasoPester (Test-Caso -PassThru 'Política 365 com relógio não validado => [RELOGIO]' { $Script:Estado.ReferenciaTemporalConfiavel = $false; $r = (Get-Codigos -Perfil (New-Perfil $sidU) -Politica 'Inativos365') -contains 'RELOGIO'; $Script:Estado.ReferenciaTemporalConfiavel = $true; $r })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Perfil de domínio protegido no fluxo Manual => [DOMINIO] (7.3.4+: domínio liberado, nenhum [DOMINIO])') {
        Assert-CasoPester (Test-Caso -PassThru 'Perfil de domínio protegido no fluxo Manual => [DOMINIO] (7.3.4+: domínio liberado, nenhum [DOMINIO])' { $c = @(Get-Codigos -Perfil (New-Perfil 'S-1-5-21-7-7-7-1100' 'dom') -Contas @{})
            if ($Script:Desde734) { $c -notcontains 'DOMINIO' } else { $c -contains 'DOMINIO' } })
    }

    # 7.4.0 — ALTERADO (codificava o defeito): a política 365 ignorava a permissão de domínio.
    It (Get-RotuloCasoPester -Id '' -Nome 'Perfil de domínio na política 365 SEM permissão => [DOMINIO] (7.3.4+: domínio liberado, nenhum [DOMINIO])') {
        Assert-CasoPester (Test-Caso -PassThru 'Perfil de domínio na política 365 SEM permissão => [DOMINIO] (7.3.4+: domínio liberado, nenhum [DOMINIO])' { $Script:Config.ExcluirInativos365SemBackup = $true; $c = @(Get-Codigos -Perfil (New-Perfil 'S-1-5-21-7-7-7-1100' 'dom') -Contas @{} -Politica 'Inativos365')
            if ($Script:Desde734) { $c -notcontains 'DOMINIO' } else { $c -contains 'DOMINIO' } })
    }
    
    # rc8 (contrato novo): perfil de domínio só é elegível com o privilégio no AD VERIFICADO como ausente (adminCount)
    It (Get-RotuloCasoPester -Id '' -Nome 'Perfil de domínio na política 365 COM permissão e sem privilégio no AD (verificado) => elegível (só o perfil local)') {
        Assert-CasoPester (Test-Caso -PassThru 'Perfil de domínio na política 365 COM permissão e sem privilégio no AD (verificado) => elegível (só o perfil local)' {
    $Script:Config.PermitirRemoverPerfilDominio = $true; $r = @(Get-Codigos -Perfil (New-Perfil 'S-1-5-21-7-7-7-1100' 'dom') -Contas @{} -Politica 'Inativos365' -PrivilegioAD ([pscustomobject]@{ Privilegiada = $false; Motivo = 'adminCount ausente/0' })).Count -eq 0
    $Script:Config.PermitirRemoverPerfilDominio = $false; $r })
    }
    
    # 7.5 — o limite de 365 dias é da regra Local >365 dias (o -Dias do chamador não muda regra)
    It (Get-RotuloCasoPester -Id '' -Nome 'Exatamente 365 dias => [ABAIXO_LIMITE]') {
        Assert-CasoPester (Test-Caso -PassThru 'Exatamente 365 dias => [ABAIXO_LIMITE]' { (Get-Codigos -Perfil (New-Perfil $sidU) -Uso (New-Uso 365) -Politica 'Inativos365') -contains 'ABAIXO_LIMITE' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Perfil fora da raiz de perfis => [CAMINHO]') {
        Assert-CasoPester (Test-Caso -PassThru 'Perfil fora da raiz de perfis => [CAMINHO]' {
    $p = [pscustomobject]@{ SID = $sidU; LocalPath = (Join-Path $Script:TmpBase 'Outro\joao'); Loaded = $false; Special = $false }
    (Get-Codigos -Perfil $p) -contains 'CAMINHO'
})
    }
}

# ===========================================================================
Write-Host ''; Write-Host '=== IDENTIDADE: ÓRFÃO EXIGE CONFIRMAÇÃO POSITIVA ===' -ForegroundColor Cyan
$Script:MockCim = { param($Classe, $Filtro) @() }
function Get-CimInstance { [CmdletBinding()] param([string]$ClassName, [string]$Filter, [string]$Namespace) & $Script:MockCim $ClassName $Filter }
Reset-Estado
$sidOrfao = 'S-1-5-21-1-1-1-1077'
Describe 'Logica — IDENTIDADE: ÓRFÃO EXIGE CONFIRMAÇÃO POSITIVA' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Mapa completo + ausência confirmada => Órfão local') {
        Assert-CasoPester (Test-Caso -PassThru 'Mapa completo + ausência confirmada => Órfão local' { $Script:ContasLocaisCompleto = $true; $Script:MockCim = { param($c, $f) @() }; (Get-TipoIdentidade -Sid $sidOrfao -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1') -eq 'Órfão local' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Mapa INCOMPLETO => Indeterminado (nunca órfão)') {
        Assert-CasoPester (Test-Caso -PassThru 'Mapa INCOMPLETO => Indeterminado (nunca órfão)' { $Script:ContasLocaisCompleto = $false; (Get-TipoIdentidade -Sid $sidOrfao -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1') -eq 'Indeterminado' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Consulta por SID com erro => Indeterminado (erro não é ausência)') {
        Assert-CasoPester (Test-Caso -PassThru 'Consulta por SID com erro => Indeterminado (erro não é ausência)' { $Script:ContasLocaisCompleto = $true; $Script:MockCim = { param($c, $f) throw 'RPC indisponível' }; (Get-TipoIdentidade -Sid $sidOrfao -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1') -eq 'Indeterminado' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Conta ainda existe pela consulta por SID => Indeterminado') {
        Assert-CasoPester (Test-Caso -PassThru 'Conta ainda existe pela consulta por SID => Indeterminado' { $Script:MockCim = { param($c, $f) @([pscustomobject]@{ SID = $sidOrfao }) }; (Get-TipoIdentidade -Sid $sidOrfao -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1') -eq 'Indeterminado' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'SID S-1-12-1 => EntraID') {
        Assert-CasoPester (Test-Caso -PassThru 'SID S-1-12-1 => EntraID' { (Get-TipoIdentidade -Sid 'S-1-12-1-1-2-3-4' -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1') -eq 'EntraID' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'SID de outra autoridade S-1-5-21 => Domínio') {
        Assert-CasoPester (Test-Caso -PassThru 'SID de outra autoridade S-1-5-21 => Domínio' { (Get-TipoIdentidade -Sid 'S-1-5-21-7-7-7-1100' -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1') -eq 'Domínio' })
    }
}

# ===========================================================================
Write-Host ''; Write-Host '=== PROCESSOS POR SID ===' -ForegroundColor Cyan
$Script:MockProcs = @(); $Script:MockDonos = @{}; $Script:MockVivos = @()
$Script:MockCim = { param($c, $f) if ($c -eq 'Win32_Process') { return $Script:MockProcs } @() }
function Invoke-CimMethod { [CmdletBinding()] param($InputObject, [string]$MethodName, $Arguments)
    $r = $Script:MockDonos[[int]$InputObject.ProcessId]; if ($r -is [scriptblock]) { return (& $r) }; return $r }
function Get-Process { [CmdletBinding()] param([int]$Id) if ($Script:MockVivos -contains $Id) { return [pscustomobject]@{ Id = $Id } } }
$sidA = 'S-1-5-21-1-1-1-2001'
Describe 'Logica — PROCESSOS POR SID' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Zero processos do SID => objeto confiável com lista VAZIA (não $null)') {
        Assert-CasoPester (Test-Caso -PassThru 'Zero processos do SID => objeto confiável com lista VAZIA (não $null)' {
    $Script:MockProcs = @([pscustomobject]@{ ProcessId = 100; Name = 'x.exe' }); $Script:MockDonos = @{ 100 = [pscustomobject]@{ ReturnValue = 0; Sid = 'S-1-5-18' } }
    $r = Get-ProcessosPorSid -Sid $sidA
    ($null -ne $r) -and $r.Confiavel -and (@($r.Processos).Count -eq 0)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Um processo do SID => listado') {
        Assert-CasoPester (Test-Caso -PassThru 'Um processo do SID => listado' {
    $Script:MockProcs = @([pscustomobject]@{ ProcessId = 101; Name = 'app.exe' }); $Script:MockDonos = @{ 101 = [pscustomobject]@{ ReturnValue = 0; Sid = $sidA } }
    $r = Get-ProcessosPorSid -Sid $sidA; $r.Confiavel -and (@($r.Processos).Count -eq 1)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Falha ao enumerar processos => NÃO confiável') {
        Assert-CasoPester (Test-Caso -PassThru 'Falha ao enumerar processos => NÃO confiável' {
    $Script:MockCim = { param($c, $f) throw 'acesso negado' }
    $r = Get-ProcessosPorSid -Sid $sidA
    $Script:MockCim = { param($c, $f) if ($c -eq 'Win32_Process') { return $Script:MockProcs } @() }
    -not $r.Confiavel
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Dono indeterminável de processo VIVO => NÃO confiável') {
        Assert-CasoPester (Test-Caso -PassThru 'Dono indeterminável de processo VIVO => NÃO confiável' {
    $Script:MockProcs = @([pscustomobject]@{ ProcessId = 102; Name = 'y.exe' }); $Script:MockDonos = @{ 102 = { throw 'acesso negado' } }; $Script:MockVivos = @(102)
    -not (Get-ProcessosPorSid -Sid $sidA).Confiavel
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Processo que TERMINOU durante a consulta é ignorado') {
        Assert-CasoPester (Test-Caso -PassThru 'Processo que TERMINOU durante a consulta é ignorado' {
    $Script:MockProcs = @([pscustomobject]@{ ProcessId = 103; Name = 'z.exe' }); $Script:MockDonos = @{ 103 = { throw 'não encontrado' } }; $Script:MockVivos = @()
    (Get-ProcessosPorSid -Sid $sidA).Confiavel
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'GetOwnerSid com retorno ≠ 0 em processo vivo => NÃO confiável') {
        Assert-CasoPester (Test-Caso -PassThru 'GetOwnerSid com retorno ≠ 0 em processo vivo => NÃO confiável' {
    $Script:MockProcs = @([pscustomobject]@{ ProcessId = 104; Name = 'w.exe' }); $Script:MockDonos = @{ 104 = [pscustomobject]@{ ReturnValue = 2; Sid = $null } }; $Script:MockVivos = @(104)
    -not (Get-ProcessosPorSid -Sid $sidA).Confiavel
})
    }
}

# ===========================================================================
Write-Host ''; Write-Host '=== HORA: DECISÃO E FLUXO ===' -ForegroundColor Cyan
Describe 'Logica — HORA: DECISÃO E FLUXO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Resync 0 + fonte de rede => CONCLUÍDO/Realizado') {
        Assert-CasoPester (Test-Caso -PassThru 'Resync 0 + fonte de rede => CONCLUÍDO/Realizado' { $d = Get-DecisaoSincronizacaoHora -CodigoResync 0 -FonteDepois 'time.windows.com,0x8'; $d.Realizado -and $d.Status -eq 'CONCLUÍDO' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Resync 0 + Local CMOS Clock => PARCIAL, não realizado') {
        Assert-CasoPester (Test-Caso -PassThru 'Resync 0 + Local CMOS Clock => PARCIAL, não realizado' { $d = Get-DecisaoSincronizacaoHora -CodigoResync 0 -FonteDepois 'Local CMOS Clock'; (-not $d.Realizado) -and $d.Status -eq 'PARCIAL' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Resync ≠ 0 => PARCIAL (contrato 7.2.2: código 4)') {
        Assert-CasoPester (Test-Caso -PassThru 'Resync ≠ 0 => PARCIAL (contrato 7.2.2: código 4)' { (Get-DecisaoSincronizacaoHora -CodigoResync 1 -FonteDepois 'pool.ntp.org').Status -eq 'PARCIAL' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'w32tm não iniciado => FALHOU') {
        Assert-CasoPester (Test-Caso -PassThru 'w32tm não iniciado => FALHOU' { (Get-DecisaoSincronizacaoHora -CodigoResync -1 -FonteDepois '' -ErroInicializacao 'não encontrado').Status -eq 'FALHOU' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Free-running System Clock não é fonte externa') {
        Assert-CasoPester (Test-Caso -PassThru 'Free-running System Clock não é fonte externa' { -not (Test-FonteHoraDeRede 'Free-running System Clock') })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Provedor de integração de VM é fonte válida') {
        Assert-CasoPester (Test-Caso -PassThru 'Provedor de integração de VM é fonte válida' { Test-FonteHoraDeRede 'VM IC Time Synchronization Provider' })
    }
}

$Script:FilaFonte = New-Object System.Collections.Queue
$Script:CodigoResync = 0; $Script:MockGpo = $false
function Get-FonteHoraAtual { if ($Script:FilaFonte.Count -gt 0) { return $Script:FilaFonte.Dequeue() } return 'time.windows.com,0x8' }
function Test-HoraGerenciadaPorPolitica { return $Script:MockGpo }
function Invoke-NativeCommand { [CmdletBinding()] param([string]$Arquivo, [string[]]$Argumentos = @())
    $linha = "$Arquivo " + ($Argumentos -join ' '); Add-Chamada $linha
    $c = if ($linha -like '*resync*') { $Script:CodigoResync } else { 0 }
    [pscustomobject]@{ Codigo = $c; Sucesso = ($c -eq 0); Saida = ''; Linhas = @(); ErroInicializacao = $null } }
function Get-Service { [CmdletBinding()] param([string]$Name) [pscustomobject]@{ Status = 'Running' } }
function Start-Service { [CmdletBinding()] param([string]$Name) Add-Chamada 'Start-Service' }
function Restart-Service { [CmdletBinding()] param([string]$Name, [switch]$Force) Add-Chamada 'Restart-Service' }
$Script:MockCim = { param($c, $f) if ($c -eq 'Win32_Service') { return [pscustomobject]@{ StartMode = 'Manual' } } @() }

Reset-Estado; $Script:Estado.ModoEfetivo = 'Auditoria'; Sync-SystemTime
Describe 'Logica — HORA: DECISÃO E FLUXO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Auditoria: nenhuma chamada de resync, módulo NÃO APLICÁVEL') {
        Assert-CasoPester (Test-Caso -PassThru 'Auditoria: nenhuma chamada de resync, módulo NÃO APLICÁVEL' { ((Get-Chamadas '*resync*') -eq 0) -and ($Script:Modulos['Data/hora'] -eq 'NÃO APLICÁVEL') })
    }
}
Reset-Estado; $Script:Ambiente.Administrador = $false; Sync-SystemTime
Describe 'Logica — HORA: DECISÃO E FLUXO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Sem elevação: BLOQUEADO, nada executado, sem sucesso fictício') {
        Assert-CasoPester (Test-Caso -PassThru 'Sem elevação: BLOQUEADO, nada executado, sem sucesso fictício' { ((Get-Chamadas '*resync*') -eq 0) -and ($Script:Modulos['Data/hora'] -eq 'BLOQUEADO') -and -not $Script:ModulosDetalhe['Data/hora'].Realizado })
    }
}
Reset-Estado; $Script:Estado.Simulacao = $true; Sync-SystemTime
Describe 'Logica — HORA: DECISÃO E FLUXO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Simulação: nada executado; flag Simulado sem Realizado') {
        Assert-CasoPester (Test-Caso -PassThru 'Simulação: nada executado; flag Simulado sem Realizado' { ((Get-Chamadas '*resync*') -eq 0) -and $Script:Estado.Hora.Simulado -and -not $Script:Estado.Hora.Realizado })
    }
}
$Script:Estado.Simulacao = $false; Sync-SystemTime
Describe 'Logica — HORA: DECISÃO E FLUXO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Simulação anterior NÃO impede a execução real posterior') {
        Assert-CasoPester (Test-Caso -PassThru 'Simulação anterior NÃO impede a execução real posterior' { ((Get-Chamadas '*resync*') -eq 1) -and $Script:Estado.Hora.Realizado })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Sintaxe documentada: /resync /rediscover (sem /force)') {
        Assert-CasoPester (Test-Caso -PassThru 'Sintaxe documentada: /resync /rediscover (sem /force)' { ((Get-Chamadas '*/resync /rediscover*') -eq 1) -and ((Get-Chamadas '*/force*') -eq 0) })
    }
}
Sync-SystemTime
Describe 'Logica — HORA: DECISÃO E FLUXO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Mesmo RunId: sincronização NÃO é repetida') {
        Assert-CasoPester (Test-Caso -PassThru 'Mesmo RunId: sincronização NÃO é repetida' { (Get-Chamadas '*resync*') -eq 1 })
    }
}
Sync-SystemTime -ForcarNovaTentativa
Describe 'Logica — HORA: DECISÃO E FLUXO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Nova tentativa explícita executa de novo') {
        Assert-CasoPester (Test-Caso -PassThru 'Nova tentativa explícita executa de novo' { (Get-Chamadas '*resync*') -eq 2 })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Peers preservados por padrão (sem /config /manualpeerlist)') {
        Assert-CasoPester (Test-Caso -PassThru 'Peers preservados por padrão (sem /config /manualpeerlist)' { (Get-Chamadas '*manualpeerlist*') -eq 0 })
    }
}
Reset-Estado; $Script:Config.ReconfigurarPeersNTP = $true; $Script:MockGpo = $true; Sync-SystemTime
Describe 'Logica — HORA: DECISÃO E FLUXO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'GPO presente: peers NUNCA reescritos, mesmo com ReconfigurarPeersNTP') {
        Assert-CasoPester (Test-Caso -PassThru 'GPO presente: peers NUNCA reescritos, mesmo com ReconfigurarPeersNTP' { (Get-Chamadas '*manualpeerlist*') -eq 0 })
    }
}
Reset-Estado; $Script:Config.ReconfigurarPeersNTP = $true; $Script:MockGpo = $false; Sync-SystemTime
Describe 'Logica — HORA: DECISÃO E FLUXO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'ReconfigurarPeersNTP explícito sem GPO: peers configurados') {
        Assert-CasoPester (Test-Caso -PassThru 'ReconfigurarPeersNTP explícito sem GPO: peers configurados' { (Get-Chamadas '*manualpeerlist*') -eq 1 })
    }
}
Reset-Estado; $Script:CodigoResync = 1; Register-Solicitacao -Modulos @('Data/hora') -Origem 'Corporativo'; Sync-SystemTime; $Script:CodigoResync = 0
Describe 'Logica — HORA: DECISÃO E FLUXO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Resync falhando (Hora solicitada) => PARCIAL, não realizado, código 4') {
        Assert-CasoPester (Test-Caso -PassThru 'Resync falhando (Hora solicitada) => PARCIAL, não realizado, código 4' {
    ($Script:Modulos['Data/hora'] -eq 'PARCIAL') -and -not $Script:Estado.Hora.Realizado -and ((Get-ExitCodeFinal -Status (Get-StatusFinal)) -eq 4)
})
    }
}
Reset-Estado; $Script:FilaFonte.Enqueue('pool.ntp.org'); $Script:FilaFonte.Enqueue('Local CMOS Clock'); Sync-SystemTime
Describe 'Logica — HORA: DECISÃO E FLUXO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Resync 0 mas fonte posterior local => PARCIAL (sem OK falso)') {
        Assert-CasoPester (Test-Caso -PassThru 'Resync 0 mas fonte posterior local => PARCIAL (sem OK falso)' { ($Script:Modulos['Data/hora'] -eq 'PARCIAL') -and -not $Script:Estado.Hora.Realizado })
    }
}
Reset-Estado
$Script:RelogioCivil = [datetime]'2026-09-25T12:00:00'
function Get-Date { $Script:RelogioCivil = $Script:RelogioCivil.AddHours(-1); return $Script:RelogioCivil }
Sync-SystemTime
Remove-Item Function:\Get-Date
Describe 'Logica — HORA: DECISÃO E FLUXO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Relógio civil retrocedendo: duração (Stopwatch) nunca negativa') {
        Assert-CasoPester (Test-Caso -PassThru 'Relógio civil retrocedendo: duração (Stopwatch) nunca negativa' { ($Script:Estado.Hora.DuracaoSegundos -ge 0) -and ([datetime]$Script:Estado.Hora.Fim -lt [datetime]$Script:Estado.Hora.Inicio) })
    }
}

# ===========================================================================
Write-Host ''; Write-Host '=== REFERÊNCIA TEMPORAL ===' -ForegroundColor Cyan
# 7.4.0 — medição de desvio simulada (nenhum pacote NTP é enviado nos testes).
function Measure-DesvioRelogio { [pscustomobject]@{ Medido = $false; DesvioSegundos = $null; Servidor = $null; Amostras = 0; Erro = 'simulado: sem resposta' } }
# rc3 (contrato): estado limpo e prova de sincronização com UTC validado.
Reset-EstadoRelogio; $Script:Estado.Hora = [pscustomobject]@{ RunId = 'TESTE0000001'; Realizado = $true; ConcluidoEmSeg = (Get-SegundosMonotonicos); ValidadoUtc = $Script:RelogioFixoUtc }
Describe 'Logica — REFERÊNCIA TEMPORAL' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Sincronização realizada nesta execução (recente) => confiável') {
        Assert-CasoPester (Test-Caso -PassThru 'Sincronização realizada nesta execução (recente) => confiável' { Test-ReferenciaTemporal -Perfis @() })
    }
}
Reset-EstadoRelogio; $Script:FilaFonte.Enqueue('Local CMOS Clock')
Describe 'Logica — REFERÊNCIA TEMPORAL' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Sem sincronização e fonte local => NÃO confiável') {
        Assert-CasoPester (Test-Caso -PassThru 'Sem sincronização e fonte local => NÃO confiável' { -not (Test-ReferenciaTemporal -Perfis @()) })
    }
}
Reset-EstadoRelogio; $Script:Estado.Hora = [pscustomobject]@{ RunId = 'TESTE0000001'; Realizado = $true; ConcluidoEmSeg = (Get-SegundosMonotonicos); ValidadoUtc = $Script:RelogioFixoUtc }
Describe 'Logica — REFERÊNCIA TEMPORAL' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Perfil com último uso no futuro => NÃO confiável') {
        Assert-CasoPester (Test-Caso -PassThru 'Perfil com último uso no futuro => NÃO confiável' { -not (Test-ReferenciaTemporal -Perfis @([pscustomobject]@{ LastUseTime = $Script:RelogioFixoUtc.AddDays(30) })) })
    }
}
Reset-EstadoRelogio; $Script:FilaFonte.Enqueue('ntp.empresa.local')
# 7.4.0 — ALTERADO (codificava o defeito): fonte de rede configurada não comprova o horário.
Describe 'Logica — REFERÊNCIA TEMPORAL' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Fonte de rede configurada sem sincronização nem medição => NÃO confiável') {
        Assert-CasoPester (Test-Caso -PassThru 'Fonte de rede configurada sem sincronização nem medição => NÃO confiável' { -not (Test-ReferenciaTemporal -Perfis @()) })
    }
}

# ===========================================================================
Write-Host ''; Write-Host '=== TPM / SECURE BOOT (FUNÇÕES PURAS) ===' -ForegroundColor Cyan
Describe 'Logica — TPM / SECURE BOOT (FUNÇÕES PURAS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'TPM: CIM falhou e Get-Tpm falhou => ConsultaFalhou (NÃO Ausente)') {
        Assert-CasoPester (Test-Caso -PassThru 'TPM: CIM falhou e Get-Tpm falhou => ConsultaFalhou (NÃO Ausente)' { (Get-ResultadoTPM -Cim $null -GetTpm $null -CimFalhou $true -GetTpmFalhou $true).Resultado -eq 'ConsultaFalhou' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'TPM: CIM sem instância => Ausente') {
        Assert-CasoPester (Test-Caso -PassThru 'TPM: CIM sem instância => Ausente' { (Get-ResultadoTPM -Cim $null -GetTpm $null -CimFalhou $false -GetTpmFalhou $true).Resultado -eq 'Ausente' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'TPM: CIM falhou mas Get-Tpm presente e pronto => reconciliado') {
        Assert-CasoPester (Test-Caso -PassThru 'TPM: CIM falhou mas Get-Tpm presente e pronto => reconciliado' {
    $r = Get-ResultadoTPM -Cim $null -GetTpm ([pscustomobject]@{ TpmPresent = $true; TpmReady = $true; TpmEnabled = $true; TpmActivated = $true }) -CimFalhou $true -GetTpmFalhou $false
    $r.ConsultaRealizada -and $r.Presente -and ($r.Resultado -eq 'PresenteVersaoDesconhecida')
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'TPM 2.0 NÃO pronto => NaoPronto (2.0 sozinho não é conformidade)') {
        Assert-CasoPester (Test-Caso -PassThru 'TPM 2.0 NÃO pronto => NaoPronto (2.0 sozinho não é conformidade)' {
    (Get-ResultadoTPM -Cim ([pscustomobject]@{ SpecVersion = '2.0, 0, 1.38'; IsEnabled_InitialValue = $true; IsActivated_InitialValue = $true }) `
                      -GetTpm ([pscustomobject]@{ TpmPresent = $true; TpmReady = $false }) -CimFalhou $false -GetTpmFalhou $false).Resultado -eq 'NaoPronto'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'TPM 2.0 habilitado, ativo e pronto => Conforme') {
        Assert-CasoPester (Test-Caso -PassThru 'TPM 2.0 habilitado, ativo e pronto => Conforme' {
    (Get-ResultadoTPM -Cim ([pscustomobject]@{ SpecVersion = '2.0, 0, 1.38'; IsEnabled_InitialValue = $true; IsActivated_InitialValue = $true }) `
                      -GetTpm ([pscustomobject]@{ TpmPresent = $true; TpmReady = $true; TpmEnabled = $true; TpmActivated = $true }) -CimFalhou $false -GetTpmFalhou $false).Conforme
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'TPM 1.2 => VersaoNaoConforme') {
        Assert-CasoPester (Test-Caso -PassThru 'TPM 1.2 => VersaoNaoConforme' { (Get-ResultadoTPM -Cim ([pscustomobject]@{ SpecVersion = '1.2, 2, 3' }) -GetTpm $null -CimFalhou $false -GetTpmFalhou $true).Resultado -eq 'VersaoNaoConforme' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Secure Boot desativado ≠ não suportado') {
        Assert-CasoPester (Test-Caso -PassThru 'Secure Boot desativado ≠ não suportado' {
    ((Get-ResultadoSecureBoot -Valor $false).Resultado -eq 'Desativado') -and ((Get-ResultadoSecureBoot -Valor $null -TipoErro 'PlatformNotSupportedException').Resultado -eq 'NaoSuportado')
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Secure Boot sem privilégio => consulta NÃO realizada') {
        Assert-CasoPester (Test-Caso -PassThru 'Secure Boot sem privilégio => consulta NÃO realizada' { -not (Get-ResultadoSecureBoot -Valor $null -TipoErro 'UnauthorizedAccessException').ConsultaRealizada })
    }
}

# ===========================================================================
Write-Host ''; Write-Host '=== CERTIFICADOS UEFI: ESTADO (FUNÇÃO PURA) ===' -ForegroundColor Cyan
function New-Reg { param($St, $Au = 0, $Err = 0, $Pol = $null) [pscustomobject]@{ UEFICA2023Status = $St; AvailableUpdates = $Au; UEFICA2023Error = $Err; AvailableUpdatesPolicy = $Pol } }
Describe 'Logica — CERTIFICADOS UEFI: ESTADO (FUNÇÃO PURA)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Updated com máscara final 0x4000 => Atualizado (zero não é exigido)') {
        Assert-CasoPester (Test-Caso -PassThru 'Updated com máscara final 0x4000 => Atualizado (zero não é exigido)' { (Get-EstadoCertificadosUEFI -Registro (New-Reg 'Updated' 0x4000)).Resultado -eq 'Atualizado' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome '0x4100 => PendenteReinicio') {
        Assert-CasoPester (Test-Caso -PassThru '0x4100 => PendenteReinicio' { (Get-EstadoCertificadosUEFI -Registro (New-Reg 'InProgress' 0x4100)).Resultado -eq 'PendenteReinicio' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Evento 1800 atual => PendenteReinicio') {
        Assert-CasoPester (Test-Caso -PassThru 'Evento 1800 atual => PendenteReinicio' { (Get-EstadoCertificadosUEFI -Registro (New-Reg 'InProgress' 0x5944) -Eventos @(1800)).Resultado -eq 'PendenteReinicio' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Evento 1802 => BloqueadoFirmware') {
        Assert-CasoPester (Test-Caso -PassThru 'Evento 1802 => BloqueadoFirmware' { (Get-EstadoCertificadosUEFI -Registro (New-Reg 'InProgress' 0x5944) -Eventos @(1802)).Resultado -eq 'BloqueadoFirmware' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Evento 1803 => KEKOEMAusente') {
        Assert-CasoPester (Test-Caso -PassThru 'Evento 1803 => KEKOEMAusente' { (Get-EstadoCertificadosUEFI -Registro (New-Reg 'InProgress' 0x5944) -Eventos @(1803)).Resultado -eq 'KEKOEMAusente' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Evento 1032 => BloqueadoBitLocker') {
        Assert-CasoPester (Test-Caso -PassThru 'Evento 1032 => BloqueadoBitLocker' { (Get-EstadoCertificadosUEFI -Registro (New-Reg 'InProgress' 0x5944) -Eventos @(1032)).Resultado -eq 'BloqueadoBitLocker' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'UEFICA2023Error ≠ 0 => Erro') {
        Assert-CasoPester (Test-Caso -PassThru 'UEFICA2023Error ≠ 0 => Erro' { (Get-EstadoCertificadosUEFI -Registro (New-Reg 'InProgress' 0x5944 5)).Resultado -eq 'Erro' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'CA 2023 presente no db, sem Updated => MigracaoIncompleta') {
        Assert-CasoPester (Test-Caso -PassThru 'CA 2023 presente no db, sem Updated => MigracaoIncompleta' {
    (Get-EstadoCertificadosUEFI -Registro (New-Reg 'NotStarted') -Marcadores ([pscustomobject]@{ WindowsUEFICA2023NoDb = $true })).Resultado -eq 'MigracaoIncompleta'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'AvailableUpdatesPolicy definido => gerenciado por política') {
        Assert-CasoPester (Test-Caso -PassThru 'AvailableUpdatesPolicy definido => gerenciado por política' { (Get-EstadoCertificadosUEFI -Registro (New-Reg 'NotStarted' 0 0 0x5944)).GerenciadoPorPolitica })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Nada iniciado => NaoIniciado') {
        Assert-CasoPester (Test-Caso -PassThru 'Nada iniciado => NaoIniciado' { (Get-EstadoCertificadosUEFI -Registro (New-Reg $null)).Resultado -eq 'NaoIniciado' })
    }
}

# ===========================================================================
Write-Host ''; Write-Host '=== CERTIFICADOS UEFI: MÓDULO DE ATUALIZAÇÃO (MOCKS) ===' -ForegroundColor Cyan
function New-Inv { param($Reg, [int[]]$Ev = @(), [bool]$Tarefa = $true, $Marc = $null)
    [pscustomobject]@{ ConsultaRealizada = $true; Registro = $Reg; Marcadores = $Marc; Eventos = $Ev; TarefaExiste = $Tarefa
                       Estado = (Get-EstadoCertificadosUEFI -Registro $Reg -Eventos $Ev -Marcadores $Marc) } }
$Script:FilaInv = New-Object System.Collections.Queue
$Script:MockSB = Get-ResultadoSecureBoot -Valor $true
# 7.4.0 — padrão dos casos de fluxo: BitLocker desligado (com BitLocker ativo a
# solicitação exige confirmação/atestação da custódia — casos próprios abaixo).
$Script:MockBLPadrao = [pscustomobject]@{ Verificado = $true; Protegido = $false; TemRecuperacao = $null; IdsRecuperacao = @(); Codigo = 'Desligado'; Motivo = 'desligado' }
$Script:MockBL = $Script:MockBLPadrao
$Script:MockAU = 0; $Script:ValorGravado = $null
function Test-SecureBoot { return $Script:MockSB }
function Get-InventarioCertificadosUEFI { if ($Script:FilaInv.Count -gt 1) { return $Script:FilaInv.Dequeue() } return $Script:FilaInv.Peek() }
function Test-BitLockerParaUEFI { return $Script:MockBL }
function Get-ItemProperty { [CmdletBinding()] param([string]$LiteralPath, [string]$Name) [pscustomobject]@{ AvailableUpdates = $Script:MockAU } }
function Set-ItemProperty { [CmdletBinding()] param([string]$LiteralPath, [string]$Name, $Value, [string]$Type) Add-Chamada 'Set-ItemProperty'; $Script:ValorGravado = $Value }
function Start-ScheduledTask { [CmdletBinding()] param([string]$TaskPath, [string]$TaskName) Add-Chamada 'Start-ScheduledTask' }
function Start-Sleep { [CmdletBinding()] param([int]$Seconds, [int]$Milliseconds) }
function New-DiretorioSeguro { [CmdletBinding()] param([string]$Caminho, [string]$Rotulo) return $false }
function Enter-BloqueioManutencao { return $true }
function Invoke-Cert { param($Invs) $Script:FilaInv.Clear(); foreach ($i in $Invs) { $Script:FilaInv.Enqueue($i) }
    $Script:Config.PermitirAtualizacaoCertificadosUEFI = $true   # 7.4.0: opt-in
    Invoke-AtualizacaoCertificadosUEFI; $Script:Modulos['Certificados UEFI (atualização)'] }
$nomeCert = 'Certificados UEFI (atualização)'

Reset-Estado
Describe 'Logica — CERTIFICADOS UEFI: MÓDULO DE ATUALIZAÇÃO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Já atualizado => CONCLUÍDO idempotente, nada gravado') {
        Assert-CasoPester (Test-Caso -PassThru 'Já atualizado => CONCLUÍDO idempotente, nada gravado' { ((Invoke-Cert @((New-Inv (New-Reg 'Updated' 0x4000)))) -eq 'CONCLUÍDO') -and $Script:ModulosDetalhe[$nomeCert].Realizado -and ((Get-Chamadas 'Set-ItemProperty') -eq 0) })
    }
}
Reset-Estado; $Script:MockSB = Get-ResultadoSecureBoot -Valor $false
Describe 'Logica — CERTIFICADOS UEFI: MÓDULO DE ATUALIZAÇÃO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Secure Boot desativado => BLOQUEADO, nada gravado') {
        Assert-CasoPester (Test-Caso -PassThru 'Secure Boot desativado => BLOQUEADO, nada gravado' { ((Invoke-Cert @((New-Inv (New-Reg 'NotStarted')))) -eq 'BLOQUEADO') -and ((Get-Chamadas 'Set-ItemProperty') -eq 0) })
    }
}
$Script:MockSB = Get-ResultadoSecureBoot -Valor $true
Reset-Estado
Describe 'Logica — CERTIFICADOS UEFI: MÓDULO DE ATUALIZAÇÃO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Tarefa Secure-Boot-Update ausente => BLOQUEADO') {
        Assert-CasoPester (Test-Caso -PassThru 'Tarefa Secure-Boot-Update ausente => BLOQUEADO' { (Invoke-Cert @((New-Inv (New-Reg 'NotStarted') -Tarefa $false))) -eq 'BLOQUEADO' })
    }
}
Reset-Estado
Describe 'Logica — CERTIFICADOS UEFI: MÓDULO DE ATUALIZAÇÃO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Gerenciado por GPO/Intune => NÃO APLICÁVEL, nada gravado') {
        Assert-CasoPester (Test-Caso -PassThru 'Gerenciado por GPO/Intune => NÃO APLICÁVEL, nada gravado' { ((Invoke-Cert @((New-Inv (New-Reg 'NotStarted' 0 0 0x5944)))) -eq 'NÃO APLICÁVEL') -and ((Get-Chamadas 'Set-ItemProperty') -eq 0) })
    }
}
Reset-Estado
Describe 'Logica — CERTIFICADOS UEFI: MÓDULO DE ATUALIZAÇÃO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Em andamento => não reativado (PARCIAL, nada gravado)') {
        Assert-CasoPester (Test-Caso -PassThru 'Em andamento => não reativado (PARCIAL, nada gravado)' { ((Invoke-Cert @((New-Inv (New-Reg 'InProgress' 0x5944)))) -eq 'PARCIAL') -and ((Get-Chamadas 'Set-ItemProperty') -eq 0) })
    }
}
Reset-Estado
Describe 'Logica — CERTIFICADOS UEFI: MÓDULO DE ATUALIZAÇÃO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Firmware bloqueando (1802) => BLOQUEADO') {
        Assert-CasoPester (Test-Caso -PassThru 'Firmware bloqueando (1802) => BLOQUEADO' { (Invoke-Cert @((New-Inv (New-Reg 'InProgress' 0x5944) -Ev @(1802)))) -eq 'BLOQUEADO' })
    }
}
Reset-Estado; $Script:MockBL = [pscustomobject]@{ Verificado = $true; Protegido = $true; TemRecuperacao = $false; Motivo = 'sem recuperação' }
Describe 'Logica — CERTIFICADOS UEFI: MÓDULO DE ATUALIZAÇÃO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'BitLocker sem senha de recuperação => BLOQUEADO, nada gravado') {
        Assert-CasoPester (Test-Caso -PassThru 'BitLocker sem senha de recuperação => BLOQUEADO, nada gravado' { ((Invoke-Cert @((New-Inv (New-Reg 'NotStarted')))) -eq 'BLOQUEADO') -and ((Get-Chamadas 'Set-ItemProperty') -eq 0) })
    }
}
$Script:MockBL = [pscustomobject]@{ Verificado = $false; Protegido = $null; TemRecuperacao = $null; Motivo = 'não verificável' }
Reset-Estado
Describe 'Logica — CERTIFICADOS UEFI: MÓDULO DE ATUALIZAÇÃO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'BitLocker não verificável => BLOQUEADO (conservador)') {
        Assert-CasoPester (Test-Caso -PassThru 'BitLocker não verificável => BLOQUEADO (conservador)' { (Invoke-Cert @((New-Inv (New-Reg 'NotStarted')))) -eq 'BLOQUEADO' })
    }
}
$Script:MockBL = $Script:MockBLPadrao
Reset-Estado; $Script:Estado.Simulacao = $true
Describe 'Logica — CERTIFICADOS UEFI: MÓDULO DE ATUALIZAÇÃO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Simulação => SIMULADO, nada gravado') {
        Assert-CasoPester (Test-Caso -PassThru 'Simulação => SIMULADO, nada gravado' { ((Invoke-Cert @((New-Inv (New-Reg 'NotStarted')))) -eq 'SIMULADO') -and ((Get-Chamadas 'Set-ItemProperty') -eq 0) })
    }
}
Reset-Estado
# 7.4.0 — o inventário é lido duas vezes antes da escrita (pré-checagem e
# revalidação dentro do mutex) e depois no acompanhamento.
$st = Invoke-Cert @((New-Inv (New-Reg 'NotStarted')), (New-Inv (New-Reg 'NotStarted')), (New-Inv (New-Reg 'InProgress' 0x4100)))
Describe 'Logica — CERTIFICADOS UEFI: MÓDULO DE ATUALIZAÇÃO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Solicitação aceita: 0x5944 gravado UMA vez') {
        Assert-CasoPester (Test-Caso -PassThru 'Solicitação aceita: 0x5944 gravado UMA vez' { ((Get-Chamadas 'Set-ItemProperty') -eq 1) -and ($Script:ValorGravado -eq 0x5944) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Solicitação aceita ≠ atualizado: PENDENTE REINICIALIZAÇÃO, não realizado') {
        Assert-CasoPester (Test-Caso -PassThru 'Solicitação aceita ≠ atualizado: PENDENTE REINICIALIZAÇÃO, não realizado' { ($st -eq 'PENDENTE REINICIALIZAÇÃO') -and -not $Script:ModulosDetalhe[$nomeCert].Realizado })
    }
}
Reset-Estado
Describe 'Logica — CERTIFICADOS UEFI: MÓDULO DE ATUALIZAÇÃO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Confirmação após reinício (Updated) => CONCLUÍDO realizado') {
        Assert-CasoPester (Test-Caso -PassThru 'Confirmação após reinício (Updated) => CONCLUÍDO realizado' { ((Invoke-Cert @((New-Inv (New-Reg 'Updated' 0x4000) -Ev @(1808)))) -eq 'CONCLUÍDO') -and $Script:ModulosDetalhe[$nomeCert].Realizado })
    }
}
Reset-Estado; $Script:MockAU = 0x5944
Describe 'Logica — CERTIFICADOS UEFI: MÓDULO DE ATUALIZAÇÃO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Revalidação imediata: AvailableUpdates ≠ 0 na hora de gravar => não reativa') {
        Assert-CasoPester (Test-Caso -PassThru 'Revalidação imediata: AvailableUpdates ≠ 0 na hora de gravar => não reativa' { ((Invoke-Cert @((New-Inv (New-Reg 'NotStarted')))) -eq 'PARCIAL') -and ((Get-Chamadas 'Set-ItemProperty') -eq 0) })
    }
}
$Script:MockAU = 0

# ===========================================================================
Write-Host ''; Write-Host '=== DISM / SFC / CHKDSK: INTERPRETAÇÃO ===' -ForegroundColor Cyan
Describe 'Logica — DISM / SFC / CHKDSK: INTERPRETAÇÃO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'CHKDSK 0 => SemErros realizado') {
        Assert-CasoPester (Test-Caso -PassThru 'CHKDSK 0 => SemErros realizado'                { $i = Get-InterpretacaoChkdsk -Codigo 0; $i.Realizado -and $i.Resultado -eq 'SemErros' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'CHKDSK 1 => ErrosCorrigidos (não é falha)') {
        Assert-CasoPester (Test-Caso -PassThru 'CHKDSK 1 => ErrosCorrigidos (não é falha)'     { (Get-InterpretacaoChkdsk -Codigo 1).Status -eq 'CONCLUÍDO' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'CHKDSK 2 => limpeza do volume (não é falha)') {
        Assert-CasoPester (Test-Caso -PassThru 'CHKDSK 2 => limpeza do volume (não é falha)'   { (Get-InterpretacaoChkdsk -Codigo 2).Status -eq 'CONCLUÍDO' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'CHKDSK 3 => PARCIAL com reparo offline pendente') {
        Assert-CasoPester (Test-Caso -PassThru 'CHKDSK 3 => PARCIAL com reparo offline pendente' { $i = Get-InterpretacaoChkdsk -Codigo 3; ($i.Status -eq 'PARCIAL') -and $i.ReparoOfflinePendente })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'CHKDSK não iniciado => FALHOU') {
        Assert-CasoPester (Test-Caso -PassThru 'CHKDSK não iniciado => FALHOU'                 { (Get-InterpretacaoChkdsk -Codigo $null -ErroInicializacao 'x').Status -eq 'FALHOU' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'DISM 0 => CONCLUÍDO') {
        Assert-CasoPester (Test-Caso -PassThru 'DISM 0 => CONCLUÍDO'                           { (Get-InterpretacaoDism -Codigo 0).Status -eq 'CONCLUÍDO' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'DISM 3010 => sucesso com reinicialização pendente') {
        Assert-CasoPester (Test-Caso -PassThru 'DISM 3010 => sucesso com reinicialização pendente' { $i = Get-InterpretacaoDism -Codigo 3010; ($i.Status -eq 'PENDENTE REINICIALIZAÇÃO') -and $i.ReinicioPendente })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'DISM 0x800F081F => origem de reparo não encontrada') {
        Assert-CasoPester (Test-Caso -PassThru 'DISM 0x800F081F => origem de reparo não encontrada' { (Get-InterpretacaoDism -Codigo -2146498529).Motivo -match '800F081F' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'DISM 0x800F0906 => Windows Update/origem indisponível') {
        Assert-CasoPester (Test-Caso -PassThru 'DISM 0x800F0906 => Windows Update/origem indisponível' { (Get-InterpretacaoDism -Codigo -2146498298).Motivo -match '0906' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'DISM código desconhecido preserva o valor bruto') {
        Assert-CasoPester (Test-Caso -PassThru 'DISM código desconhecido preserva o valor bruto' { (Get-InterpretacaoDism -Codigo 1726).Motivo -match '1726' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Análise: limpeza recomendada = Yes') {
        Assert-CasoPester (Test-Caso -PassThru 'Análise: limpeza recomendada = Yes'            { (Get-InterpretacaoDism -Codigo 0 -Linhas @('Component Store Cleanup Recommended : Yes')).LimpezaRecomendada -eq $true })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Análise: limpeza recomendada = No') {
        Assert-CasoPester (Test-Caso -PassThru 'Análise: limpeza recomendada = No'             { (Get-InterpretacaoDism -Codigo 0 -Linhas @('Component Store Cleanup Recommended : No')).LimpezaRecomendada -eq $false })
    }
}
$desde = [datetime]'2026-09-25 10:00:00'
Describe 'Logica — DISM / SFC / CHKDSK: INTERPRETAÇÃO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'SFC: linhas [SR] ANTERIORES à execução são ignoradas') {
        Assert-CasoPester (Test-Caso -PassThru 'SFC: linhas [SR] ANTERIORES à execução são ignoradas' {
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs @('2026-09-24 09:00:00, Info CSI [SR] Cannot repair member file x') -Desde $desde).Resultado -eq 'Indeterminado'
})
    }
}
# 7.4.0 — sessão íntegra exigida: marcador de início antes de "Verify complete".
$inicioSfc = '2026-09-25 10:00:05, Info CSI [SR] Beginning Verify and Repair transaction'
Describe 'Logica — DISM / SFC / CHKDSK: INTERPRETAÇÃO' {
    It (Get-RotuloCasoPester -Id '' -Nome 'SFC: Cannot repair => CorrupcaoNaoCorrigida (PARCIAL)') {
        Assert-CasoPester (Test-Caso -PassThru 'SFC: Cannot repair => CorrupcaoNaoCorrigida (PARCIAL)' {
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs @($inicioSfc, '2026-09-25 10:05:00, Info CSI [SR] Cannot repair member file x', '2026-09-25 10:06:00, Info CSI [SR] Verify complete') -Desde $desde).Resultado -eq 'CorrupcaoNaoCorrigida'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'SFC: Repairing corrupted file => Corrigido') {
        Assert-CasoPester (Test-Caso -PassThru 'SFC: Repairing corrupted file => Corrigido' {
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs @($inicioSfc, '2026-09-25 10:05:00, Info CSI [SR] Repairing corrupted file x', '2026-09-25 10:06:00, Info CSI [SR] Verify complete') -Desde $desde).Resultado -eq 'Corrigido'
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'SFC: sessão iniciada + Verify complete => SemViolacoes') {
        Assert-CasoPester (Test-Caso -PassThru 'SFC: sessão iniciada + Verify complete => SemViolacoes' { (Get-ResultadoSfc -Codigo 0 -LinhasCbs @($inicioSfc, '2026-09-25 10:06:00, Info CSI [SR] Verify complete') -Desde $desde).Resultado -eq 'SemViolacoes' })
    }
    
    # 7.4.0 — ALTERADO: "Verify complete" sem início da sessão na janela não é mais aceito.
    It (Get-RotuloCasoPester -Id '' -Nome 'SFC: só "Verify complete" (sem início da sessão) => NÃO é SemViolacoes') {
        Assert-CasoPester (Test-Caso -PassThru 'SFC: só "Verify complete" (sem início da sessão) => NÃO é SemViolacoes' { (Get-ResultadoSfc -Codigo 0 -LinhasCbs @('2026-09-25 10:06:00, Info CSI [SR] Verify complete') -Desde $desde).Status -ne 'CONCLUÍDO' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'SFC: reparo pendente na saída => PENDENTE REINICIALIZAÇÃO') {
        Assert-CasoPester (Test-Caso -PassThru 'SFC: reparo pendente na saída => PENDENTE REINICIALIZAÇÃO' { (Get-ResultadoSfc -Codigo 1 -Linhas @('There is a system repair pending which requires reboot to complete.') -Desde $desde).Status -eq 'PENDENTE REINICIALIZAÇÃO' })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'SFC: retorno 0 sem evidência no CBS => não é tratado como sucesso') {
        Assert-CasoPester (Test-Caso -PassThru 'SFC: retorno 0 sem evidência no CBS => não é tratado como sucesso' { -not (Get-ResultadoSfc -Codigo 0 -LinhasCbs @() -Desde $desde).Realizado })
    }
}

# ===========================================================================
Write-Host ''; Write-Host '=== DISM / SFC / CHKDSK: FLUXO (MOCKS) ===' -ForegroundColor Cyan
$Script:MockOps = @{}; $Script:MockPend = [pscustomobject]@{ CBS = $false }; $Script:MockVol = [pscustomobject]@{ Letra = 'C:'; SistemaArquivos = 'NTFS' }
function Invoke-OperacaoLonga { [CmdletBinding()] param([string]$Arquivo, [string[]]$Argumentos = @(), [string]$Rotulo, [int]$IntervaloProgressoSeg)
    $chave = "$Arquivo " + ($Argumentos -join ' '); Add-Chamada $chave
    $r = $null; foreach ($k in $Script:MockOps.Keys) { if ($chave -like $k) { $r = $Script:MockOps[$k] } }
    if (-not $r) { $r = @{ Codigo = 0; Linhas = @() } }
    [pscustomobject]@{ Codigo = $r.Codigo; Linhas = @($r.Linhas); Saida = (@($r.Linhas) -join "`n"); ErroInicializacao = $r.Erro; Inicio = (Get-Date); Fim = (Get-Date).AddMinutes(5); DuracaoSegundos = 1 } }
function Test-ReinicializacaoPendente { return $Script:MockPend }
function Get-VolumeDoWindows { return $Script:MockVol }
function Get-Content { [CmdletBinding()] param([string]$LiteralPath, [int]$Tail, [switch]$Raw, [string]$Encoding) return @(("{0:yyyy-MM-dd HH:mm:ss}, Info CSI [SR] Verify complete" -f (Get-Date).AddMinutes(1))) }
# 7.4.0 — o SFC lê só o trecho novo do CBS.log (deslocamento anotado antes).
function Read-CbsDesdeOffset { [CmdletBinding()] param([string]$Caminho, [long]$Offset, $CriadoAntes)
    [pscustomobject]@{ Linhas = @(("{0:yyyy-MM-dd HH:mm:ss}, Info CSI [SR] Beginning Verify and Repair transaction" -f (Get-Date).AddMinutes(1)),
                                  ("{0:yyyy-MM-dd HH:mm:ss}, Info CSI [SR] Verify complete" -f (Get-Date).AddMinutes(2))); Rotacionado = $false; Erro = $null } }
function Set-Ops { param([hashtable]$Ops) $Script:MockOps = $Ops }
# Fora do Windows não existe SystemRoot: sem ele o caminho do CBS.log nem é
# montado e o SFC cai (corretamente) em "sem evidência". Define-se um valor
# neutro só para exercitar a correlação com o CBS simulado.
$Script:SystemRootOriginal = $env:SystemRoot
if (-not $env:SystemRoot) { $env:SystemRoot = $Script:TmpBase }

Reset-Estado; $Script:Estado.ModoEfetivo = 'Auditoria'; Start-ServicingSistema
Describe 'Logica — DISM / SFC / CHKDSK: FLUXO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Auditoria: nenhum servicing executado') {
        Assert-CasoPester (Test-Caso -PassThru 'Auditoria: nenhum servicing executado' { ((Get-Chamadas '*.exe*') -eq 0) -and ($Script:Modulos['Volume (CHKDSK /scan)'] -eq 'NÃO APLICÁVEL') })
    }
}
Reset-Estado; $Script:Estado.Simulacao = $true; Start-ServicingSistema
Describe 'Logica — DISM / SFC / CHKDSK: FLUXO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Simulação: nenhum servicing executado (CHKDSK /scan incluído)') {
        Assert-CasoPester (Test-Caso -PassThru 'Simulação: nenhum servicing executado (CHKDSK /scan incluído)' { ((Get-Chamadas '*.exe*') -eq 0) -and ($Script:Modulos['Volume (CHKDSK /scan)'] -eq 'SIMULADO') -and ($Script:Modulos['Componentes (DISM)'] -eq 'SIMULADO') })
    }
}
Reset-Estado; $Script:Ambiente.Administrador = $false; Start-ServicingSistema
Describe 'Logica — DISM / SFC / CHKDSK: FLUXO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Sem elevação: BLOQUEADO, nada executado') {
        Assert-CasoPester (Test-Caso -PassThru 'Sem elevação: BLOQUEADO, nada executado' { ((Get-Chamadas '*.exe*') -eq 0) -and ($Script:Modulos['Arquivos do sistema (SFC)'] -eq 'BLOQUEADO') })
    }
}
Reset-Estado; $Script:MockVol = [pscustomobject]@{ Letra = 'C:'; SistemaArquivos = 'ReFS' }; Set-Ops @{}; $null = Invoke-DiagnosticoVolume
Describe 'Logica — DISM / SFC / CHKDSK: FLUXO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Volume não NTFS: CHKDSK /scan NÃO APLICÁVEL, sem execução') {
        Assert-CasoPester (Test-Caso -PassThru 'Volume não NTFS: CHKDSK /scan NÃO APLICÁVEL, sem execução' { ((Get-Chamadas 'chkdsk*') -eq 0) -and ($Script:Modulos['Volume (CHKDSK /scan)'] -eq 'NÃO APLICÁVEL') })
    }
}
$Script:MockVol = [pscustomobject]@{ Letra = 'C:'; SistemaArquivos = 'NTFS' }
Reset-Estado; Set-Ops @{ 'chkdsk.exe*' = @{ Codigo = 3; Linhas = @('run chkdsk /spotfix') } }; Start-ServicingSistema
Describe 'Logica — DISM / SFC / CHKDSK: FLUXO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Volume exige reparo offline: DISM/SFC adiados e não executados') {
        Assert-CasoPester (Test-Caso -PassThru 'Volume exige reparo offline: DISM/SFC adiados e não executados' { ((Get-Chamadas 'DISM*') -eq 0) -and ((Get-Chamadas 'sfc*') -eq 0) -and ($Script:Modulos['Arquivos do sistema (SFC)'] -eq 'IGNORADO') })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'CHKDSK usa o volume do Windows explícito com /scan') {
        Assert-CasoPester (Test-Caso -PassThru 'CHKDSK usa o volume do Windows explícito com /scan' { (Get-Chamadas 'chkdsk.exe C: /scan') -eq 1 })
    }
}
Reset-Estado; Set-Ops @{ 'DISM*AnalyzeComponentStore' = @{ Codigo = 0; Linhas = @('Component Store Cleanup Recommended : No') } }; Start-ServicingSistema
Describe 'Logica — DISM / SFC / CHKDSK: FLUXO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Ordem: CHKDSK -> RestoreHealth -> SFC -> Analyze') {
        Assert-CasoPester (Test-Caso -PassThru 'Ordem: CHKDSK -> RestoreHealth -> SFC -> Analyze' {
    $seq = @($Script:Chamadas); ($seq[0] -like 'chkdsk*') -and ($seq[1] -like '*RestoreHealth') -and ($seq[2] -like 'sfc*') -and ($seq[3] -like '*AnalyzeComponentStore')
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Limpeza NÃO executada quando a análise não recomenda') {
        Assert-CasoPester (Test-Caso -PassThru 'Limpeza NÃO executada quando a análise não recomenda' { ((Get-Chamadas '*StartComponentCleanup') -eq 0) -and ($Script:ModulosDetalhe['Componentes (DISM)'].Resultado -eq 'LimpezaNaoNecessaria') })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Nunca /ResetBase') {
        Assert-CasoPester (Test-Caso -PassThru 'Nunca /ResetBase' { (Get-Chamadas '*ResetBase*') -eq 0 })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'DISM em inglês (/English) para interpretação estável') {
        Assert-CasoPester (Test-Caso -PassThru 'DISM em inglês (/English) para interpretação estável' { (Get-Chamadas 'DISM.exe /English*') -ge 2 })
    }
}
Reset-Estado; Set-Ops @{ 'DISM*AnalyzeComponentStore' = @{ Codigo = 0; Linhas = @('Component Store Cleanup Recommended : Yes') } }; $null = Invoke-ComponentesDism
Describe 'Logica — DISM / SFC / CHKDSK: FLUXO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Limpeza executada quando recomendada') {
        Assert-CasoPester (Test-Caso -PassThru 'Limpeza executada quando recomendada' { (Get-Chamadas '*StartComponentCleanup') -eq 1 })
    }
}
Reset-Estado; $Script:Config.LimparComponentesSomenteSeRecomendado = $false; Set-Ops @{ 'DISM*AnalyzeComponentStore' = @{ Codigo = 0; Linhas = @('Component Store Cleanup Recommended : No') } }; $null = Invoke-ComponentesDism
Describe 'Logica — DISM / SFC / CHKDSK: FLUXO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Política explícita "sempre limpar" é respeitada e justificada') {
        Assert-CasoPester (Test-Caso -PassThru 'Política explícita "sempre limpar" é respeitada e justificada' { ((Get-Chamadas '*StartComponentCleanup') -eq 1) -and ($Script:ModulosDetalhe['Componentes (DISM)'].Motivo -match 'política') })
    }
}
Reset-Estado; Set-Ops @{ '*RestoreHealth' = @{ Codigo = 3010; Linhas = @() } }; $null = Invoke-ReparoImagemDism
Describe 'Logica — DISM / SFC / CHKDSK: FLUXO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'RestoreHealth 3010 => PENDENTE REINICIALIZAÇÃO, não realizado, código bruto preservado') {
        Assert-CasoPester (Test-Caso -PassThru 'RestoreHealth 3010 => PENDENTE REINICIALIZAÇÃO, não realizado, código bruto preservado' {
    ($Script:Modulos['Imagem (DISM RestoreHealth)'] -eq 'PENDENTE REINICIALIZAÇÃO') -and -not $Script:ModulosDetalhe['Imagem (DISM RestoreHealth)'].Realizado -and ($Script:ModulosDetalhe['Imagem (DISM RestoreHealth)'].CodigoNativo -eq 3010)
})
    }
}
Reset-Estado; $Script:MockPend = [pscustomobject]@{ CBS = $true }; Set-Ops @{}; $null = Invoke-ReparoImagemDism; $null = Invoke-VerificacaoSfc
Describe 'Logica — DISM / SFC / CHKDSK: FLUXO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Servicing com reinicialização pendente: RestoreHealth/SFC adiados') {
        Assert-CasoPester (Test-Caso -PassThru 'Servicing com reinicialização pendente: RestoreHealth/SFC adiados' { ((Get-Chamadas 'DISM*') -eq 0) -and ((Get-Chamadas 'sfc*') -eq 0) })
    }
}
$Script:MockPend = [pscustomobject]@{ CBS = $false }
Reset-Estado; Set-Ops @{ 'sfc*' = @{ Codigo = $null; Linhas = @(); Erro = 'arquivo não encontrado' } }; $null = Invoke-VerificacaoSfc
Describe 'Logica — DISM / SFC / CHKDSK: FLUXO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Falha ao iniciar processo => FALHOU com motivo') {
        Assert-CasoPester (Test-Caso -PassThru 'Falha ao iniciar processo => FALHOU com motivo' { ($Script:Modulos['Arquivos do sistema (SFC)'] -eq 'FALHOU') -and ($Script:ModulosDetalhe['Arquivos do sistema (SFC)'].Motivo -match 'não encontrado') })
    }
}
Reset-Estado; Set-Ops @{}; $null = Invoke-VerificacaoSfc
Describe 'Logica — DISM / SFC / CHKDSK: FLUXO (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'SFC correlacionado ao CBS desta execução => SemViolacoes') {
        Assert-CasoPester (Test-Caso -PassThru 'SFC correlacionado ao CBS desta execução => SemViolacoes' { $Script:ModulosDetalhe['Arquivos do sistema (SFC)'].Resultado -eq 'SemViolacoes' })
    }
}
Remove-Item Function:\Get-Content
$env:SystemRoot = $Script:SystemRootOriginal

# ===========================================================================
Write-Host ''; Write-Host '=== POLÍTICA DE 365 DIAS (MOCKS) ===' -ForegroundColor Cyan
$Script:Revals = 0; $Script:RevalProcs = @()
# 7.5 — o executor passa a REGRA do plano à revalidação (-Regra) e confere a autorização
# da regra ANTES do backup (Assert-OperationAllowed); os casos abaixo autorizam e elevam.
function Invoke-RevalidacaoImediata { [CmdletBinding()] param($Usuario, [int]$Dias, [string]$Regra)
    $Script:Revals++
    if ($Script:Revals -ge 2) { return $null }   # para logo após a decisão de backup
    [pscustomobject]@{ Perfil = $null; Processos = @($Script:RevalProcs); Uso = (New-Uso 400); Tipo = 'Local'; ContasLocais = @{} } }
function Backup-UserProfile { [CmdletBinding()] param($Usuario, [string]$Regra) Add-Chamada 'Backup'; return $true }   # 7.5: o executor informa a regra (só a Local >180 dias faz backup)
function Stop-Process { [CmdletBinding()] param([int]$Id, [switch]$Force) Add-Chamada 'Stop-Process' }
$uAlvo = [pscustomobject]@{ Nome = 'joao'; SID = $sidU; Perfil = (Join-Path $Script:RaizPerfis 'joao'); Tipo = 'Local'; ContaLocal = $true }

function Set-ExecutorAutorizado { $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirPoliticaLocal180 = $true; $Script:Config.PermitirPoliticaLocal365 = $true
    $Script:Config.PermitirRemoverContaLocal = $true; $Script:Config.DestinoBackup = 'D:\BackupPerfis'; Set-Mock 'Test-Administrator' { $true } }
Reset-Estado; Set-ExecutorAutorizado; $Script:Config.CriarBackupPerfil = $true; $Script:Revals = 0
$null = Remove-UserProfileControlled -Usuario $uAlvo -Dias 365 -Politica 'Inativos365'
Describe 'Logica — POLÍTICA DE 365 DIAS (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Política 365: backup NUNCA é chamado') {
        Assert-CasoPester (Test-Caso -PassThru 'Política 365: backup NUNCA é chamado' { ((Get-Chamadas 'Backup') -eq 0) -and (@($Script:Log | Where-Object { $_ -match 'BackupRealizado=false' }).Count -ge 1) })
    }
}
Reset-Estado; Set-ExecutorAutorizado; $Script:Revals = 0
$null = Remove-UserProfileControlled -Usuario $uAlvo -Dias 180 -Politica 'Manual'
Describe 'Logica — POLÍTICA DE 365 DIAS (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Fluxo Manual: backup continua disponível e é chamado (7.3.4+: sem backup, nunca chamado)') {
        Assert-CasoPester (Test-Caso -PassThru 'Fluxo Manual: backup continua disponível e é chamado (7.3.4+: sem backup, nunca chamado)' {
            if ($Script:Desde734) { ((Get-Chamadas 'Backup') -eq 0) -and (@($Script:Log | Where-Object { $_ -match 'BackupRealizado=false' }).Count -ge 1) } else { (Get-Chamadas 'Backup') -eq 1 } })
    }
}
# Cenário que importa: menu técnico COM operador presente, que até digitaria
# ENCERRAR. Sem operador, a guarda "sem operador presente" já barraria e o
# teste passaria sem exercitar a guarda da política (achado da mutação M16).
function Read-Host { param([string]$Prompt) Add-Chamada 'Read-Host'; return 'ENCERRAR' }
$Silencioso = $false; $NaoPausar = $false
Reset-Estado; Set-ExecutorAutorizado; $Script:Config.ForcarEncerramentoProcessos = $true; $Script:Revals = 0; $Script:RevalProcs = @([pscustomobject]@{ Nome = 'app.exe'; ProcessId = 555 })
$r = Remove-UserProfileControlled -Usuario $uAlvo -Dias 365 -Politica 'Inativos365' 6>$null
Describe 'Logica — POLÍTICA DE 365 DIAS (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Política 365 com operador presente: preserva, NUNCA encerra processo nem pergunta') {
        Assert-CasoPester (Test-Caso -PassThru 'Política 365 com operador presente: preserva, NUNCA encerra processo nem pergunta' { (-not $r) -and ((Get-Chamadas 'Stop-Process') -eq 0) -and ((Get-Chamadas 'Read-Host') -eq 0) })
    }
}
Reset-Estado; Set-ExecutorAutorizado; $Script:Config.ForcarEncerramentoProcessos = $true; $Script:Revals = 0
$null = Remove-UserProfileControlled -Usuario $uAlvo -Dias 180 -Politica 'Manual' 6>$null
Describe 'Logica — POLÍTICA DE 365 DIAS (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Fluxo Manual com operador: opção assistida de encerrar continua disponível') {
        Assert-CasoPester (Test-Caso -PassThru 'Fluxo Manual com operador: opção assistida de encerrar continua disponível' { (Get-Chamadas 'Read-Host') -eq 1 })
    }
}
Reset-Mock 'Read-Host'   # 7.4.0: restaura a GUARDA (antes Remove-Item expunha o Read-Host real)
Reset-Mock 'Test-Administrator'
$Silencioso = $true; $NaoPausar = $true
$Script:RevalProcs = @()

$Script:MockPerfis = @()
$Script:MockCim = { param($c, $f) if ($c -eq 'Win32_UserProfile') { return $Script:MockPerfis } @() }
function Get-SidsAdministradores { return $admLimpo }
function Get-ContasLocaisMap { $Script:ContasLocaisCompleto = $true; return $Script:MockContas }
function Get-MachineSid { return 'S-1-5-21-1-1-1' }
function Get-DependenciasDeContas { return $depsVazio }
function Get-SessoesAtivas { return @() }
function Get-InventarioSessoes { [pscustomobject]@{ Sessoes = @(); Completo = $true; Falhas = @() } }
function Test-ReferenciaTemporal { param($Perfis) $Script:Estado.ReferenciaTemporalConfiavel = $Script:MockRefOk; $Script:Estado.MotivoReferenciaTemporal = 'mock'; return $Script:MockRefOk }
# 7.4.0 — a política é OPT-IN e cumulativa: os casos que esperam exclusão ligam
# as DUAS travas e usam o modo Corporativo (no Interativo há confirmação digitada).
function Set-PoliticaLigada { $Script:Config.ExcluirContasLocais = $true; $Script:Config.ExcluirInativos365SemBackup = $true; $Script:Config.PermitirPoliticaLocal365 = $true; $Script:Config.PermitirRemoverContaLocal = $true; $Script:Estado.ModoEfetivo = 'Corporativo' }   # 7.5: cada regra tem chave PRÓPRIA (a legada não autoriza) e identidade local exige PermitirRemoverContaLocal
# 7.5 — o fluxo único passa a DECISÃO do plano (-Decisao) e confere a pós-condição de forma independente
function Remove-UserProfileControlled { [CmdletBinding()] param($Usuario, [int]$Dias, [string]$Politica, $Decisao) Add-Chamada ("Remover:{0}:{1}:{2}" -f $Usuario.Nome, $Dias, $Politica); return $true }
function Remove-ContaLocalSemPerfil { [CmdletBinding()] param($Conta, $Decisao) Add-Chamada ("RemoverConta:{0}" -f $Conta.Nome); return $true }
function Get-PosCondicaoPerfil { param($Sid, $Caminho, [switch]$VerificarConta) [pscustomobject]@{ PerfilAusente = $true; PastaAusente = $true; ChaveAusente = $true; ContaAusente = $true; Completa = $true } }
function Test-ContaLocalAusentePorSid { param($Sid) $true }
$Script:MockRefOk = $true
$Script:MockPerfis = @((New-Perfil $sidU 'joao'))
$Script:MockContas = @{ $sidU = [pscustomobject]@{ Nome = 'joao'; Desabilitada = $false; Bloqueada = $false; LastLogon = $Script:RelogioFixoUtc.AddDays(-400) }
                        'S-1-5-21-1-1-1-1010' = [pscustomobject]@{ Nome = 'semperfil'; Desabilitada = $false; Bloqueada = $false; LastLogon = $Script:RelogioFixoUtc.AddDays(-500) }
                        'S-1-5-21-1-1-1-1011' = [pscustomobject]@{ Nome = 'nuncalogou'; Desabilitada = $false; Bloqueada = $false; LastLogon = $null } }

Reset-Estado; $Script:Estado.ModoEfetivo = 'Auditoria'; Invoke-PoliticaInativos365 -Origem 'Auditoria'
Describe 'Logica — POLÍTICA DE 365 DIAS (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Auditoria: levantamento sem nenhuma exclusão') {
        Assert-CasoPester (Test-Caso -PassThru 'Auditoria: levantamento sem nenhuma exclusão' { ((Get-Chamadas 'Remover*') -eq 0) -and ($Script:ModulosDetalhe['Perfis inativos 365'].Resultado -eq 'Levantamento') })
    }
}
Reset-Estado; Set-PoliticaLigada; Invoke-PoliticaInativos365 -Origem 'Menu'
Describe 'Logica — POLÍTICA DE 365 DIAS (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Técnico: elegível removido SEM seleção individual, com política e 365 dias') {
        Assert-CasoPester (Test-Caso -PassThru 'Técnico: elegível removido SEM seleção individual, com política e 365 dias' { (Get-Chamadas 'Remover:joao:0:Local365') -eq 1 })
    }
       # 7.5: o executor recebe a REGRA do plano (o período é da regra)
    It (Get-RotuloCasoPester -Id '' -Nome 'Conta sem perfil com LastLogon > 365 dias é tratada') {
        Assert-CasoPester (Test-Caso -PassThru 'Conta sem perfil com LastLogon > 365 dias é tratada' { (Get-Chamadas 'RemoverConta:semperfil') -eq 1 })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Conta sem LastLogon NUNCA é removida (indeterminada)') {
        Assert-CasoPester (Test-Caso -PassThru 'Conta sem LastLogon NUNCA é removida (indeterminada)' { (Get-Chamadas 'RemoverConta:nuncalogou') -eq 0 })
    }
}
Reset-Estado; Set-PoliticaLigada; $Script:MockRefOk = $false; Invoke-PoliticaInativos365 -Origem 'Menu'; $Script:MockRefOk = $true
Describe 'Logica — POLÍTICA DE 365 DIAS (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Relógio não validado: exclusão por idade BLOQUEADA') {
        Assert-CasoPester (Test-Caso -PassThru 'Relógio não validado: exclusão por idade BLOQUEADA' { ((Get-Chamadas 'Remover*') -eq 0) })
    }
}
# 7.5 — a chave da regra é PermitirPoliticaLocal365; sem autorização a AUTOMAÇÃO fica BLOQUEADA (o menu só avaliaria)
Reset-Estado; Set-PoliticaLigada; $Script:Config.PermitirPoliticaLocal365 = $false; Invoke-PoliticaInativos365 -Origem 'Corporativo'
Describe 'Logica — POLÍTICA DE 365 DIAS (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Política desligada: BLOQUEADO sem tocar em nada (7.3.4+: chave legada, remove como a ligada)') {
        Assert-CasoPester (Test-Caso -PassThru 'Política desligada: BLOQUEADO sem tocar em nada (7.3.4+: chave legada, remove como a ligada)' {
            if ($Script:Desde734) { ((Get-Chamadas 'Remover:joao:0:Local365') -eq 1) -and ($Script:Modulos['Perfis inativos 365'] -ne 'BLOQUEADO') }
            else { ((Get-Chamadas 'Remover*') -eq 0) -and ($Script:Modulos['Perfis inativos 365'] -eq 'BLOQUEADO') } })
    }
}
Reset-Estado; Set-PoliticaLigada; $Script:Config.ExcluirContasLocais = $false; Invoke-PoliticaInativos365 -Origem 'Corporativo'
Describe 'Logica — POLÍTICA DE 365 DIAS (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome '7.4.0: trava global desligada BLOQUEIA a política mesmo com ExcluirInativos365SemBackup=true (7.3.4+: sem trava global, remove)') {
        Assert-CasoPester (Test-Caso -PassThru '7.4.0: trava global desligada BLOQUEIA a política mesmo com ExcluirInativos365SemBackup=true (7.3.4+: sem trava global, remove)' {
            if ($Script:Desde734) { ((Get-Chamadas 'Remover:joao:0:Local365') -eq 1) -and ($Script:Modulos['Perfis inativos 365'] -ne 'BLOQUEADO') }
            else { ((Get-Chamadas 'Remover*') -eq 0) -and ($Script:Modulos['Perfis inativos 365'] -eq 'BLOQUEADO') } })
    }
}
Reset-Estado; Set-PoliticaLigada; $Script:Ambiente.Administrador = $false; Invoke-PoliticaInativos365 -Origem 'Menu'
Describe 'Logica — POLÍTICA DE 365 DIAS (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Sem elevação: BLOQUEADO') {
        Assert-CasoPester (Test-Caso -PassThru 'Sem elevação: BLOQUEADO' { ($Script:Modulos['Perfis inativos 365'] -eq 'BLOQUEADO') -and ((Get-Chamadas 'Remover*') -eq 0) })
    }
}
Reset-Estado; Set-PoliticaLigada; $Script:MockCim = { param($c, $f) if ($c -eq 'Win32_UserProfile') { throw 'WMI indisponível' } @() }; Invoke-PoliticaInativos365 -Origem 'Menu'
Describe 'Logica — POLÍTICA DE 365 DIAS (MOCKS)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Falha de inventário de perfis: FALHOU e nenhuma exclusão') {
        Assert-CasoPester (Test-Caso -PassThru 'Falha de inventário de perfis: FALHOU e nenhuma exclusão' { ($Script:Modulos['Perfis inativos 365'] -eq 'FALHOU') -and ((Get-Chamadas 'Remover*') -eq 0) })
    }
}
$Script:MockCim = { param($c, $f) if ($c -eq 'Win32_UserProfile') { return $Script:MockPerfis } @() }

# ===========================================================================
Write-Host ''; Write-Host '=== TAREFAS E VALIDAÇÃO ANTECIPADA ===' -ForegroundColor Cyan
Describe 'Logica — TAREFAS E VALIDAÇÃO ANTECIPADA' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Novas tarefas corporativas são válidas') {
        Assert-CasoPester (Test-Caso -PassThru 'Novas tarefas corporativas são válidas' {
    $n = Get-TarefasNormalizadas -Entrada @('Servicing;ChkdskScan', 'DismRestoreHealth,Sfc', 'DismComponentes', 'AtualizarCertificadosUEFI', 'ExcluirInativos365')
    ($n.Erros.Count -eq 0) -and (@($n.Lista).Count -eq 7)
})
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Tarefa com erro de digitação é rejeitada') {
        Assert-CasoPester (Test-Caso -PassThru 'Tarefa com erro de digitação é rejeitada' { (Get-TarefasNormalizadas -Entrada @('Servicng')).Erros.Count -gt 0 })
    }
    
    # 7.4.0 — ALTERADO: ExclusaoUsuarios foi descontinuada (código 7, sem conversão silenciosa).
    It (Get-RotuloCasoPester -Id '' -Nome "ExclusaoUsuarios é recusada com orientação explícita") {
        Assert-CasoPester (Test-Caso -PassThru "ExclusaoUsuarios é recusada com orientação explícita" { $n = Get-TarefasNormalizadas -Entrada @('ExclusaoUsuarios'); (@($n.Erros).Count -eq 1) -and ($n.Erros[0] -match 'AuditoriaUsuarios') -and ($n.Erros[0] -match 'ExcluirInativos365') })
    }
    It (Get-RotuloCasoPester -Id '' -Nome "ExclusaoUsuarios não mapeia para nenhum módulo") {
        Assert-CasoPester (Test-Caso -PassThru "ExclusaoUsuarios não mapeia para nenhum módulo" { @(Get-ModulosDaTarefa 'ExclusaoUsuarios').Count -eq 0 })
    }
}
function Initialize-Application { $Script:Estado.ModoEfetivo = 'Corporativo'; return 0 }
function Sync-SystemTime { [CmdletBinding()] param([string]$Origem, [switch]$ForcarNovaTentativa) Add-Chamada 'Sync' }
function Start-SystemDiagnostics { [CmdletBinding()] param([switch]$Forcar, [string]$Origem) Add-Chamada 'Diag' }
# Guarda a definição REAL: remover o mock depois apagaria também a função
# original (as duas vivem no mesmo escopo).
$Script:WriteFinalReportReal = ${function:Write-FinalReport}
function Write-FinalReport { $Script:Estado.StatusFinal = Get-StatusFinal; $Script:Estado.ExitCodeFinal = Get-ExitCodeFinal -Status $Script:Estado.StatusFinal; return $Script:Estado.ExitCodeFinal }
Reset-Estado; $Tarefas = @('Servicng'); $saida = @(Invoke-Main)
Describe 'Logica — TAREFAS E VALIDAÇÃO ANTECIPADA' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Tarefa inválida: código 7 ANTES de qualquer mudança no relógio') {
        Assert-CasoPester (Test-Caso -PassThru 'Tarefa inválida: código 7 ANTES de qualquer mudança no relógio' { ($Script:Estado.ExitCodeFinal -eq 7) -and ((Get-Chamadas 'Sync') -eq 0) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Invoke-Main não devolve nada pelo pipeline') {
        Assert-CasoPester (Test-Caso -PassThru 'Invoke-Main não devolve nada pelo pipeline' { $saida.Count -eq 0 })
    }
}
Reset-Estado; $Tarefas = @('Hora'); $null = Invoke-Main
Describe 'Logica — TAREFAS E VALIDAÇÃO ANTECIPADA' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Tarefas válidas: preparação (hora) roda depois da validação') {
        Assert-CasoPester (Test-Caso -PassThru 'Tarefas válidas: preparação (hora) roda depois da validação' { ((Get-Chamadas 'Sync') -ge 1) -and ($Script:Estado.ExitCodeFinal -eq 0) })
    }
}
$Tarefas = @()

# ===========================================================================
Write-Host ''; Write-Host '=== PUBLICAÇÃO DO RELATÓRIO JSON ===' -ForegroundColor Cyan
Set-Item -Path Function:\Write-FinalReport -Value $Script:WriteFinalReportReal
Reset-Estado
$dirJson = Join-Path $Script:TmpBase 'json'; New-Item -ItemType Directory -Path $dirJson -Force | Out-Null
$Script:Estado.LogFile = Join-Path $dirJson 'x.log'; Set-Content -LiteralPath $Script:Estado.LogFile -Value '' -Encoding UTF8
$Script:Config.GerarRelatorioJson = $true
Write-JsonReport
$arqJson = Join-Path $dirJson ("Manutencao_Windows_{0}.json" -f $Script:Estado.RunId)
Describe 'Logica — PUBLICAÇÃO DO RELATÓRIO JSON' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Publicação válida: arquivo comum, JSON válido, RunId correto, sem .tmp') {
        Assert-CasoPester (Test-Caso -PassThru 'Publicação válida: arquivo comum, JSON válido, RunId correto, sem .tmp' {
    $ok = (Test-Path -LiteralPath $arqJson -PathType Leaf) -and ((Get-Content -LiteralPath $arqJson -Raw | ConvertFrom-Json).RunId -eq 'TESTE0000001')
    $ok -and (@(Get-ChildItem -LiteralPath $dirJson -Filter '*.tmp').Count -eq 0) -and ($Script:Estado.JsonFile -eq $arqJson)
})
    }
}
Reset-Estado
$dir2 = Join-Path $Script:TmpBase 'json2'; New-Item -ItemType Directory -Path $dir2 -Force | Out-Null
$Script:Estado.LogFile = Join-Path $dir2 'x.log'; Set-Content -LiteralPath $Script:Estado.LogFile -Value '' -Encoding UTF8
$Script:Config.GerarRelatorioJson = $true; $Script:Config.ExigirRelatorioJsonNoCorporativo = $true; $Script:Estado.ModoEfetivo = 'Corporativo'
$destinoDir = Join-Path $dir2 ("Manutencao_Windows_{0}.json" -f $Script:Estado.RunId); New-Item -ItemType Directory -Path $destinoDir -Force | Out-Null
Write-JsonReport
Describe 'Logica — PUBLICAÇÃO DO RELATÓRIO JSON' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Destino é DIRETÓRIO: publicação recusada, nada movido para dentro, obrigatório falha') {
        Assert-CasoPester (Test-Caso -PassThru 'Destino é DIRETÓRIO: publicação recusada, nada movido para dentro, obrigatório falha' {
    $Script:Estado.JsonObrigatorioFalhou -and ($null -eq $Script:Estado.JsonFile) -and (@(Get-ChildItem -LiteralPath $destinoDir -Force).Count -eq 0) -and
    (@(Get-ChildItem -LiteralPath $dir2 -Filter '*.tmp').Count -eq 0) -and ((Get-ExitCodeFinal -Status (Get-StatusFinal)) -ne 0)
})
    }
}

# ---------------------------------------------------------------------------

Write-Host ''; Write-Host '=== RELATÓRIO FINAL SILENCIOSO (FUNÇÃO REAL) ===' -ForegroundColor Cyan

Reset-Estado

$dirRel = Join-Path $Script:TmpBase 'rel'; New-Item -ItemType Directory -Path $dirRel -Force | Out-Null

$Script:Estado.LogFile = Join-Path $dirRel 'r.log'; Set-Content -LiteralPath $Script:Estado.LogFile -Value '' -Encoding UTF8

$Script:Estado.Inicio = Get-Date

Register-Solicitacao -Modulos @('Data/hora') -Origem 'Preparacao'; Set-StatusModulo 'Data/hora' 'PARCIAL' -Resultado 'x'

$Silencioso = $true

$saidaRel = @(Write-FinalReport 6>$null)

Describe 'Logica — RELATÓRIO FINAL SILENCIOSO (FUNÇÃO REAL)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'Silencioso: o pipeline devolve EXATAMENTE um inteiro (texto vai por Write-Host)') {
        Assert-CasoPester (Test-Caso -PassThru 'Silencioso: o pipeline devolve EXATAMENTE um inteiro (texto vai por Write-Host)' { ($saidaRel.Count -eq 1) -and ($saidaRel[0] -is [int]) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'Código devolvido = código no estado = 4 (Hora PARCIAL)') {
        Assert-CasoPester (Test-Caso -PassThru 'Código devolvido = código no estado = 4 (Hora PARCIAL)' { ($saidaRel[0] -eq $Script:Estado.ExitCodeFinal) -and ($saidaRel[0] -eq 4) })
    }
}



# ---------------------------------------------------------------------------

Write-Host ''; Write-Host '=== VÍNCULO SID -> CAMINHO (ProfileList) ===' -ForegroundColor Cyan

$Script:SystemRootOriginal = $env:SystemRoot

if (-not $env:SystemRoot) { $env:SystemRoot = $Script:TmpBase }

$perfilReal = Join-Path $Script:RaizPerfis 'maria'

New-Item -ItemType Directory -Path $perfilReal -Force | Out-Null

$Script:MockProfileList = $null    # $null = chave ausente; texto = ProfileImagePath

function Test-Path { [CmdletBinding()] param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath, [string]$PathType)

    $alvo = if ($LiteralPath) { $LiteralPath } else { $Path }

    if ($alvo -like 'HKLM:*ProfileList*') { return ($null -ne $Script:MockProfileList) }

    if ($PathType) { return (Microsoft.PowerShell.Management\Test-Path -LiteralPath $alvo -PathType $PathType) }

    return (Microsoft.PowerShell.Management\Test-Path -LiteralPath $alvo) }

function Get-ItemProperty { [CmdletBinding()] param([string]$LiteralPath, [string]$Name)

    if ($LiteralPath -like '*ProfileList*') { return [pscustomobject]@{ ProfileImagePath = $Script:MockProfileList } }

    [pscustomobject]@{ AvailableUpdates = $Script:MockAU } }

Reset-Estado

Describe 'Logica — VÍNCULO SID -> CAMINHO (ProfileList)' {
    It (Get-RotuloCasoPester -Id '' -Nome 'ProfileList AUSENTE => vínculo não comprovado, exclusão recusada') {
        Assert-CasoPester (Test-Caso -PassThru 'ProfileList AUSENTE => vínculo não comprovado, exclusão recusada' { $Script:MockProfileList = $null; -not (Assert-CaminhoPerfil -Caminho $perfilReal -SidEsperado $sidU) })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'ProfileList ausente + resíduo pré-validado => aceito só nesse fluxo') {
        Assert-CasoPester (Test-Caso -PassThru 'ProfileList ausente + resíduo pré-validado => aceito só nesse fluxo' { $Script:MockProfileList = $null; Assert-CaminhoPerfil -Caminho $perfilReal -SidEsperado $sidU -PermitirResiduoPreValidado })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'ProfileList presente e coincidente => aceito') {
        Assert-CasoPester (Test-Caso -PassThru 'ProfileList presente e coincidente => aceito' { $Script:MockProfileList = $perfilReal; Assert-CaminhoPerfil -Caminho $perfilReal -SidEsperado $sidU })
    }
    It (Get-RotuloCasoPester -Id '' -Nome 'ProfileList aponta para OUTRO caminho => recusado') {
        Assert-CasoPester (Test-Caso -PassThru 'ProfileList aponta para OUTRO caminho => recusado' { $Script:MockProfileList = (Join-Path $Script:RaizPerfis 'outra'); -not (Assert-CaminhoPerfil -Caminho $perfilReal -SidEsperado $sidU) })
    }
}

Reset-Mock 'Test-Path'   # 7.4.0: restaura a guarda de leitura de Registro

$env:SystemRoot = $Script:SystemRootOriginal



# ===========================================================================
Write-Host ''; Write-Host '=== QUOTING DA ELEVAÇÃO (REGRAS CommandLineToArgvW) ===' -ForegroundColor Cyan
function ConvertFrom-LinhaDeComando {
    <# Implementação de referência das regras do MSVC/CommandLineToArgvW. #>
    param([string]$Linha)
    $args2 = New-Object System.Collections.ArrayList; $atual = New-Object System.Text.StringBuilder; $aspas = $false; $tem = $false; $i = 0
    while ($i -lt $Linha.Length) {
        $c = $Linha[$i]
        if ($c -eq '\') {
            $n = 0; while ($i -lt $Linha.Length -and $Linha[$i] -eq '\') { $n++; $i++ }
            if ($i -lt $Linha.Length -and $Linha[$i] -eq '"') {
                [void]$atual.Append('\' * [Math]::Floor($n / 2))
                if ($n % 2 -eq 1) { [void]$atual.Append('"'); $i++ }
            } else { [void]$atual.Append('\' * $n) }
            $tem = $true; continue
        }
        if ($c -eq '"') { $aspas = -not $aspas; $tem = $true; $i++; continue }
        if (-not $aspas -and ($c -eq ' ' -or $c -eq "`t")) { if ($tem) { [void]$args2.Add($atual.ToString()); [void]$atual.Clear(); $tem = $false }; $i++; continue }
        [void]$atual.Append($c); $tem = $true; $i++
    }
    if ($tem) { [void]$args2.Add($atual.ToString()) }
    return ,$args2.ToArray()
}
foreach ($v in @('C:\Minha Pasta\', 'C:\Minha Pasta & Cia\', '\\servidor\share com espaco\logs', '\\servidor\share com espaco\', 'C:\Temp\', 'Diagnostico,Hora', 'C:\Pasta (2)\Ações\')) {
    $valor = $v
    Describe 'Logica — QUOTING DA ELEVAÇÃO (REGRAS CommandLineToArgvW)' {
        It (Get-RotuloCasoPester -Id '' -Nome ("Ida e volta preserva: $valor")) {
            Assert-CasoPester (Test-Caso -PassThru ("Ida e volta preserva: $valor") {
        $linha = '-LogPath ' + (Format-ArgumentoElevacao $valor) + ' -NaoPausar'
        $p = ConvertFrom-LinhaDeComando $linha
        ($p.Count -eq 3) -and ($p[1] -ceq $valor) -and ($p[2] -eq '-NaoPausar')
    })
        }
    }
}

# ===========================================================================
Remove-SandboxTmp
$null = Write-ResumoSuite -ArquivoResultado $ArquivoResultado
