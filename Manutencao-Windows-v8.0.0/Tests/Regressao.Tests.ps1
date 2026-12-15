#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte de REGRESSÃO dos achados da revisão 7.4.0 (portátil, somente mocks).

.DESCRIPTION
    Cada achado tem:
      - casos de REPRODUÇÃO (Tipo=Reproducao): descrevem o comportamento
        correto e FALHAM na 7.3.0 — é a prova de que o defeito existia;
      - casos POSITIVOS (Tipo=Positivo): o cenário permitido continua
        funcionando (uma implementação que bloqueia tudo reprova aqui);
      - casos de NOVO CONTRATO (Tipo=Regressao): funções/propriedades novas da
        7.4.0; na 7.3.0 falham por ausência, não por defeito.
    Mutações são contadas por mocks; em cenários bloqueados a contagem da
    mutação relevante precisa ser ZERO.

    Nada toca o sistema: a importação é controlada e toda dependência não
    simulada reprova o caso (Tests\Harness.ps1).

.EXAMPLE
    .\Invoke-TestesRegressao.ps1                                # script do pacote
    .\Invoke-TestesRegressao.ps1 -ScriptPath ..\ref\7.3.0\Manutencao-Windows.ps1 -ArquivoResultado r.json
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [switch]$Detalhado
)

. (Join-Path $PSScriptRoot 'Harness.ps1')
$Script:H.Suite = 'Regressao'; $Script:H.Detalhado = [bool]$Detalhado
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwreg'
# 7.3.7 — erro que interrompe este arquivo FORA de um It (o Pester registra a falha e segue) não deixa a sandbox no TEMP:
# antes ficava uma pasta mwreg_* vazia. Processo encerrado à força ainda deixa a pasta (nada roda depois dele).
trap { Remove-SandboxTmp; break }
Write-Host ("Script: {0} | importação: {1} ({2} definições) | PowerShell {3}" -f $ScriptPath, $plano.Modo, $plano.Definicoes, $PSVersionTable.PSVersion) -ForegroundColor DarkGray

# Parâmetros do script principal lidos pelas funções
$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $LogPath = $null; $ConfigPath = $null   # $DiasInatividade mantém o padrão (ValidateRange 1..3650 do script)
$Script:RaizPerfis = Join-Path $Script:H.TmpBase 'Users'
Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $Script:RaizPerfis -Force | Out-Null
$Script:RelogioFixoUtc = [datetime]::SpecifyKind([datetime]'2026-09-25T12:00:00', [DateTimeKind]::Utc)
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}

$COMP = $env:COMPUTERNAME
$SID_JOAO = 'S-1-5-21-1-1-1-1005'; $SID_MARIA = 'S-1-5-21-1-1-1-1006'
$SID_DOM  = 'S-1-5-21-7-7-7-1100'; $SID_ENTRA = 'S-1-12-1-11-22-33-44'
$SID_SEMPERFIL = 'S-1-5-21-1-1-1-1010'
$ADM_LIMPO = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }

# ---------------------------------------------------------------------------
# Cenário base e utilitários
# ---------------------------------------------------------------------------
function New-DepsVazias {
    <# Objeto de dependências "sem nada", aceito pelas duas versões (7.3.0: Mapa/Completo). #>
    [pscustomobject]@{
        PorSid = @{}; NaoResolvidos = @(); Completo = $true; Mapa = @{}
        Fontes = [ordered]@{
            Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null }
            Tarefas  = [pscustomobject]@{ Nome = 'Tarefas';  Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null }
        }
    }
}
function New-Perfil { param([string]$Sid, [string]$Nome, [bool]$Loaded = $false, [double]$DiasSemUso = 400)
    $dir = Join-Path $Script:RaizPerfis $Nome
    if (-not (Microsoft.PowerShell.Management\Test-Path -LiteralPath $dir)) { Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    (Microsoft.PowerShell.Management\Get-Item -LiteralPath $dir -Force).LastWriteTime = $Script:RelogioFixoUtc.AddDays(-$DiasSemUso).ToLocalTime()
    [pscustomobject]@{ SID = $Sid; LocalPath = $dir; Loaded = $Loaded; Special = $false; LastUseTime = $Script:RelogioFixoUtc.AddDays(-$DiasSemUso) } }
function New-Uso { param([double]$Dias)
    [pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = $Script:RelogioFixoUtc.AddDays(-$Dias); DiasInatividade = [int][Math]::Floor($Dias); DiasInatividadeExato = $Dias; FonteConfiavel = 'teste' } }
function New-Contas { @{ $SID_JOAO = [pscustomobject]@{ Nome = 'joao'; Desabilitada = $false; Bloqueada = $false; LastLogon = $Script:RelogioFixoUtc.AddDays(-400) } } }

# Registro SIMULADO: caminho -> objeto de propriedades (ou scriptblock). Caminho
# de Registro não declarado reprova o caso (nunca lê o Registro real).
$Script:RegChaves = @{}
function Get-EntradaReg { param([string]$Caminho) foreach ($k in @($Script:RegChaves.Keys)) { if ($Caminho -ieq $k) { return @{ Achou = $true; Valor = $Script:RegChaves[$k] } } }; return @{ Achou = $false } }
$Script:MockTestPath = { [CmdletBinding()] param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath, [string]$PathType)
    $a = if ($LiteralPath) { $LiteralPath } else { $Path }
    if ((Get-ClasseCaminhoSandbox $a) -eq 'Registro') {
        $e = Get-EntradaReg $a
        if ($e.Achou) { return ($null -ne $e.Valor -and $e.Valor -isnot [bool]) -or ($e.Valor -eq $true) }
        Register-Violacao 'Test-Path' "Registro não simulado: $a"; throw "Registro não simulado: $a" }
    if ($PathType) { return (Microsoft.PowerShell.Management\Test-Path -LiteralPath $a -PathType $PathType) }
    return (Microsoft.PowerShell.Management\Test-Path -LiteralPath $a) }
$Script:MockGetItemProperty = { [CmdletBinding()] param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath, [Parameter(Position = 1)][string]$Name)
    $a = if ($LiteralPath) { $LiteralPath } else { $Path }
    $e = Get-EntradaReg $a
    if ($e.Achou -and $null -ne $e.Valor -and $e.Valor -isnot [bool]) { if ($e.Valor -is [scriptblock]) { return (& $e.Valor) }; return $e.Valor }
    Register-Violacao 'Get-ItemProperty' "não simulado: $a"; throw "Get-ItemProperty não simulado: $a" }

$Script:RotasCim = @{}
function Set-RotaCim { param([string]$Chave, [scriptblock]$Corpo) $Script:RotasCim[$Chave] = $Corpo }
$Script:MockCim = {
    [CmdletBinding()] param([string]$ClassName, [string]$Filter, [string]$Namespace, [string]$Query)
    $chave = if ($Query) { 'QUERY' } else { $ClassName }
    if ($Script:RotasCim.ContainsKey($chave)) { return (& $Script:RotasCim[$chave] $Filter $Namespace $Query) }
    Register-Violacao 'Get-CimInstance' "classe não roteada: $chave"
    throw "Get-CimInstance não roteado no teste: $chave"
}

function Reset-Cenario {
    <# Estado limpo e determinístico, igual para a 7.3.0 e a 7.4.0. #>
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear(); $Script:RotasCim = @{}
    $Script:Estado.RunId = 'TESTE0000001'; $Script:Estado.ModoEfetivo = 'Corporativo'; $Script:Estado.Simulacao = $false
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.ModulosSolicitados = $null; $Script:Estado.TarefasSolicitadas = @()
    $Script:Estado.TarefasInvalidas = $false; $Script:Estado.Cancelado = $false; $Script:Estado.Hora = $null
    $Script:Estado.PoliticaAtiva = 'Manual'; $Script:Estado.PreparacaoConcluida = $true
    $Script:Estado.ReferenciaTemporalConfiavel = $true; $Script:Estado.MotivoReferenciaTemporal = 'teste'
    $Script:Estado.ReferenciaTemporalValidaAteSeg = [double]::MaxValue
    $Script:ReferenciaTempo = $null
    $Script:Modulos = [ordered]@{}; $Script:ModulosDetalhe = [ordered]@{}
    foreach ($k in @($Script:Stats.Keys)) { $Script:Stats[$k] = 0 }
    $Script:Config = Get-DefaultConfig
    $Script:Ambiente = [pscustomobject]@{
        Administrador = $true; UsuarioSID = 'S-1-5-21-9-9-9-1001'; Usuario = 'tester'; Sessoes = @(); SessoesCompleto = $true
        PartOfDomain = $false; PapelMaquina = 1; PapelMaquinaTexto = 'Estação'; Computador = 'PC-TESTE'
        SO = 'Windows'; Versao = '10.0'; Build = 26100; Arquitetura = '64 bits'; Geracao = 'Windows 11'; TipoIngresso = 'Workgroup'
    }
    $Script:ContasLocaisCompleto = $true
    $Script:Silencioso = $true; $Script:NaoPausar = $true
    Set-Mock 'Get-CimInstance' $Script:MockCim
    Set-Mock 'Test-Administrator' { return $true }
    $Script:RegChaves = @{}
    Set-Mock 'Test-Path' $Script:MockTestPath
    Set-Mock 'Get-ItemProperty' $Script:MockGetItemProperty
    # rc3 (contrato): evidência vigente exige âncora validada COERENTE — o
    # estado "confiável" sozinho não basta. Fixture equivalente à anterior.
    Set-EvidenciaTemporalTeste -Utc $Script:RelogioFixoUtc
}
function Set-Travas { param([bool]$Global = $true, [bool]$P365 = $true, [bool]$Dominio = $false, [bool]$Entra = $false)
    # 7.5: a regra Local >365 dias tem chave PRÓPRIA (a legada não autoriza) e identidade local exige PermitirRemoverContaLocal
    $Script:Config.ExcluirContasLocais = $Global; $Script:Config.ExcluirInativos365SemBackup = $P365; $Script:Config.PermitirPoliticaLocal365 = $P365; $Script:Config.PermitirRemoverContaLocal = $true
    $Script:Config.PermitirRemoverPerfilDominio = $Dominio; $Script:Config.PermitirRemoverPerfilEntraID = $Entra }
function Get-Codigos { param($Perfil, $Politica = 'Manual', $Deps = (New-DepsVazias), $Contas = (New-Contas), $Uso = (New-Uso 400), $Dias = 365, $PrivilegioAD = $null)
    $extra = @{}; if ((Get-Command Test-ProtectedUser).Parameters.ContainsKey('PrivilegioAD')) { $extra.PrivilegioAD = $PrivilegioAD }   # rc8
    @(Get-CodigosMotivo (Test-ProtectedUser -Perfil $Perfil -Admins $ADM_LIMPO -ContasLocais $Contas -MachineSid 'S-1-5-21-1-1-1' -Uso $Uso -Dias $Dias -Politica $Politica -Dependencias $Deps @extra)) }
function Test-TemDependencia { param([string[]]$Codigos) return [bool](@($Codigos | Where-Object { $_ -like 'DEPENDENCIA*' }).Count -gt 0) }

# Mocks de uma política "tudo elegível" (usados por F1, auditoria e simulação)
function Set-MocksPolitica {
    param([object[]]$Perfis, [hashtable]$Contas = (New-Contas))
    $Script:MockPerfisPol = @($Perfis); $Script:MockContasPol = $Contas
    Set-RotaCim 'Win32_UserProfile' { param($f) if ($f) { return @($Script:MockPerfisPol | Where-Object { $f -match [regex]::Escape($_.SID) }) } return $Script:MockPerfisPol }
    Set-Mock 'Get-SidsAdministradores' { return [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true } }
    Set-Mock 'Get-ContasLocaisMap' { $Script:ContasLocaisCompleto = $true; return $Script:MockContasPol }
    Set-Mock 'Get-MachineSid' { return 'S-1-5-21-1-1-1' }
    Set-Mock 'Get-DependenciasDeContas' { return (New-DepsVazias) }
    Set-Mock 'Get-SessoesAtivas' { return @() }
    Set-Mock 'Get-InventarioSessoes' { return [pscustomobject]@{ Sessoes = @(); Completo = $true; Falhas = @() } }
    Set-Mock 'Test-ReferenciaTemporal' { param($Perfis) $Script:Estado.ReferenciaTemporalConfiavel = $true; $Script:Estado.ReferenciaTemporalValidaAteSeg = [double]::MaxValue; $Script:Estado.MotivoReferenciaTemporal = 'mock'; return $true }
    Set-Mock 'Remove-UserProfileControlled' { [CmdletBinding()] param($Usuario, [int]$Dias, [string]$Politica, $Decisao) Add-Chamada ("RemoverPerfil:{0}:{1}" -f $Usuario.Nome, $Politica); return $true }
    Set-Mock 'Remove-ContaLocalSemPerfil' { [CmdletBinding()] param($Conta, $Decisao) Add-Chamada ("RemoverConta:{0}" -f $Conta.Nome); return $true }   # 7.5: o executor recebe a DECISÃO do plano (-Decisao) e o fluxo confere a pós-condição de forma independente
    Set-Mock 'Get-PosCondicaoPerfil' { param($Sid, $Caminho, [switch]$VerificarConta) [pscustomobject]@{ PerfilAusente = $true; PastaAusente = $true; ChaveAusente = $true; ContaAusente = $true; Completa = $true } }
    Set-Mock 'Test-ContaLocalAusentePorSid' { param($Sid) $true }
}
# Mutações de baixo nível contadas (para cenários de ponta a ponta)
function Set-MocksMutacao {
    Set-Mock 'Remove-LocalUser' { [CmdletBinding()] param($SID, $Name) Add-Chamada 'MUT:Remove-LocalUser' }
    Set-Mock 'Remove-CimInstance' { [CmdletBinding()] param($InputObject) Add-Chamada 'MUT:Remove-CimInstance' }
    Set-Mock 'Set-ItemProperty' { [CmdletBinding()] param($LiteralPath, $Name, $Value, $Type) Add-Chamada ("MUT:Set-ItemProperty:{0}={1}" -f $Name, $Value) }
    Set-Mock 'Start-ScheduledTask' { [CmdletBinding()] param($TaskPath, $TaskName) Add-Chamada 'MUT:Start-ScheduledTask' }
    Set-Mock 'Invoke-OperacaoLonga' { [CmdletBinding()] param($Arquivo, $Argumentos, $Rotulo, $IntervaloProgressoSeg) Add-Chamada "MUT:OperacaoLonga:$Arquivo"
        [pscustomobject]@{ Codigo = 0; Linhas = @(); Saida = ''; ErroInicializacao = $null; Inicio = (Get-Date); Fim = (Get-Date); DuracaoSegundos = 0 } }
    Set-Mock 'Stop-Process' { [CmdletBinding()] param($Id, [switch]$Force) Add-Chamada 'MUT:Stop-Process' }
    Set-Mock 'Restart-Service' { [CmdletBinding()] param($Name, [switch]$Force) Add-Chamada 'MUT:Restart-Service' }
    Set-Mock 'Start-Service' { [CmdletBinding()] param($Name) Add-Chamada 'MUT:Start-Service' }
}

# =============================================================================
Write-Host ''; Write-Host '=== H — AUTOTESTE DA SANDBOX ===' -ForegroundColor Cyan
Reset-Cenario
Describe 'Regressao — H — AUTOTESTE DA SANDBOX' {
    It (Get-RotuloCasoPester -Id 'H1' -Nome 'Remove-Item fora da pasta de teste é bloqueado (nada apagado)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'H1' -Tipo Contrato -EsperaViolacao 'Remove-Item fora da pasta de teste é bloqueado (nada apagado)' {
    $ok = $false; try { Remove-Item -LiteralPath 'C:\__mw_nao_existe__\x.txt' -Force -ErrorAction Stop } catch { $ok = $_.Exception.Message -like 'SANDBOX*' }; $ok })
    }
    It (Get-RotuloCasoPester -Id 'H2' -Nome 'Remove-LocalUser sem mock é bloqueado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'H2' -Tipo Contrato -EsperaViolacao 'Remove-LocalUser sem mock é bloqueado' {
    Reset-Mock 'Remove-LocalUser'; $ok = $false; try { Remove-LocalUser -SID 'S-1-5-21-0-0-0-9999' -ErrorAction Stop } catch { $ok = $_.Exception.Message -like 'SANDBOX*' }; $ok })
    }
    It (Get-RotuloCasoPester -Id 'H3' -Nome 'Leitura de Registro sem mock é bloqueada') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'H3' -Tipo Contrato -EsperaViolacao 'Leitura de Registro sem mock é bloqueada' {
    $ok = $false; try { $null = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft' -ErrorAction Stop } catch { $ok = $true }; $ok })
    }
    It (Get-RotuloCasoPester -Id 'H4' -Nome 'Operações de arquivo dentro da pasta de teste funcionam') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'H4' -Tipo Contrato 'Operações de arquivo dentro da pasta de teste funcionam' {
    $f = Join-Path $Script:H.TmpBase 'h4.txt'; Set-Content -LiteralPath $f -Value 'x' -Encoding UTF8; $a = Test-Path -LiteralPath $f
    Remove-Item -LiteralPath $f -Force; $a -and -not (Test-Path -LiteralPath $f) })
    }
    It (Get-RotuloCasoPester -Id 'H5' -Nome 'Invoke-NativeCommand (efeito) sem mock é bloqueado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'H5' -Tipo Contrato -EsperaViolacao 'Invoke-NativeCommand (efeito) sem mock é bloqueado' {
    $ok = $false; try { $null = Invoke-NativeCommand -Arquivo 'w32tm.exe' -Argumentos @('/resync') } catch { $ok = $_.Exception.Message -like 'SANDBOX*' }; $ok })
    }
}

# =============================================================================
Write-Host ''; Write-Host '=== F1 — TRAVA GLOBAL E AUTORIZAÇÃO CUMULATIVA ===' -ForegroundColor Cyan
# 7.3.4 — contrato POR RELEASE (decisão do usuário: exclusão de perfis sem travas de configuração e sem backup): até a
# 7.3.3 a trava global e a permissão de domínio bloqueiam; a partir da 7.3.4-sem-travas, são legadas e não bloqueiam
$Script:Desde734 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.4-sem-travas'
Reset-Cenario; Set-Travas -Global $false -P365 $true; $Script:Estado.PoliticaAtiva = 'Inativos365'
Describe 'Regressao — F1 — TRAVA GLOBAL E AUTORIZAÇÃO CUMULATIVA' {
    It (Get-RotuloCasoPester -Id 'F1.1' -Nome 'Trava global desligada => Test-TravaExclusaoLiberada falso também na política 365 (7.3.4+: sem trava, verdadeiro)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.1' -Tipo Reproducao 'Trava global desligada => Test-TravaExclusaoLiberada falso também na política 365 (7.3.4+: sem trava, verdadeiro)' { if ($Script:Desde734) { [bool](Test-TravaExclusaoLiberada) } else { -not (Test-TravaExclusaoLiberada) } })
    }
    It (Get-RotuloCasoPester -Id 'F1.2' -Nome 'Trava global desligada => Assert-OperationAllowed(Perfil) recusa na política 365 (7.3.4+: sem trava, permite)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.2' -Tipo Reproducao 'Trava global desligada => Assert-OperationAllowed(Perfil) recusa na política 365 (7.3.4+: sem trava, permite)' { if ($Script:Desde734) { [bool](Assert-OperationAllowed -Operacao Perfil -Silenciosa) } else { -not (Assert-OperationAllowed -Operacao Perfil -Silenciosa) } })
    }
}
$Script:Estado.PoliticaAtiva = 'Manual'
Describe 'Regressao — F1 — TRAVA GLOBAL E AUTORIZAÇÃO CUMULATIVA' {
    It (Get-RotuloCasoPester -Id 'F1.3' -Nome 'Trava global desligada => [TRAVA] na política 365 (7.3.4+: nenhum [TRAVA])') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.3' -Tipo Reproducao 'Trava global desligada => [TRAVA] na política 365 (7.3.4+: nenhum [TRAVA])' { $c = @(Get-Codigos -Perfil (New-Perfil $SID_JOAO 'joao') -Politica 'Inativos365'); if ($Script:Desde734) { $c -notcontains 'TRAVA' } else { $c -contains 'TRAVA' } })
    }
}
Reset-Cenario; Set-Travas
Describe 'Regressao — F1 — TRAVA GLOBAL E AUTORIZAÇÃO CUMULATIVA' {
    It (Get-RotuloCasoPester -Id 'F1.4' -Nome 'Perfil de domínio sem PermitirRemoverPerfilDominio => [DOMINIO] também na política 365 (7.3.4+: domínio liberado, nenhum [DOMINIO])') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.4' -Tipo Reproducao 'Perfil de domínio sem PermitirRemoverPerfilDominio => [DOMINIO] também na política 365 (7.3.4+: domínio liberado, nenhum [DOMINIO])' {
    $c = @(Get-Codigos -Perfil (New-Perfil $SID_DOM 'dom') -Politica 'Inativos365' -Contas @{}); if ($Script:Desde734) { $c -notcontains 'DOMINIO' } else { $c -contains 'DOMINIO' } })
    }
    It (Get-RotuloCasoPester -Id 'F1.5' -Nome 'Perfil Entra ID sem PermitirRemoverPerfilEntraID => [ENTRA] também na política 365') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.5' -Tipo Reproducao 'Perfil Entra ID sem PermitirRemoverPerfilEntraID => [ENTRA] também na política 365' {
    (Get-Codigos -Perfil (New-Perfil $SID_ENTRA 'entra') -Politica 'Inativos365' -Contas @{}) -contains 'ENTRA' })
    }
    It (Get-RotuloCasoPester -Id 'F1.6' -Nome 'Linha de base: conta local inativa, travas ligadas => elegível (nenhum motivo)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.6' -Tipo Positivo 'Linha de base: conta local inativa, travas ligadas => elegível (nenhum motivo)' {
    @(Get-Codigos -Perfil (New-Perfil $SID_JOAO 'joao') -Politica 'Inativos365').Count -eq 0 })
    }
    
    # rc8 (contrato novo): domínio exige o privilégio no AD VERIFICADO como ausente; a seleção manual exige backup
    It (Get-RotuloCasoPester -Id 'F1.7' -Nome 'Domínio com permissão explícita e sem privilégio no AD (verificado) => elegível (só o perfil local)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.7' -Tipo Positivo 'Domínio com permissão explícita e sem privilégio no AD (verificado) => elegível (só o perfil local)' {
    Set-Travas -Dominio $true; @(Get-Codigos -Perfil (New-Perfil $SID_DOM 'dom') -Politica 'Inativos365' -Contas @{} -PrivilegioAD ([pscustomobject]@{ Privilegiada = $false; Motivo = 'adminCount ausente/0' })).Count -eq 0 })
    }
    
    # 7.5 — a seleção manual virou a regra Local >180 dias: chave própria + DESTINO do backup (CriarBackupPerfil é legada);
    # uso de 200 dias (com 400 a regra efetiva seria a Local >365 dias, que tem precedência)
    It (Get-RotuloCasoPester -Id 'F1.8' -Nome 'Local >180 dias (antiga seleção manual) com trava global, chave da regra e destino de backup => elegível') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.8' -Tipo Positivo 'Local >180 dias (antiga seleção manual) com trava global, chave da regra e destino de backup => elegível' { Set-Travas -P365 $false; $Script:Config.PermitirPoliticaLocal180 = $true; $Script:Config.DestinoBackup = 'D:\BackupPerfis'; $r = @(Get-Codigos -Perfil (New-Perfil $SID_JOAO 'joao') -Politica 'Manual' -Uso (New-Uso 200)).Count -eq 0; $Script:Config.PermitirPoliticaLocal180 = $false; $Script:Config.DestinoBackup = ''; $r })
    }
    It (Get-RotuloCasoPester -Id 'F1.9' -Nome 'Administrador continua sempre protegido') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.9' -Tipo Positivo 'Administrador continua sempre protegido' {
    Set-Travas; (Get-CodigosMotivo (Test-ProtectedUser -Perfil (New-Perfil $SID_JOAO 'joao') -Admins ([pscustomobject]@{ Sids = @($SID_JOAO); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }) -ContasLocais (New-Contas) -MachineSid 'S-1-5-21-1-1-1' -Uso (New-Uso 400) -Dias 365 -Politica 'Inativos365' -Dependencias (New-DepsVazias))) -contains 'ADMIN' })
    }
}

# ponta a ponta: política
Reset-Cenario; Set-Travas -Global $false -P365 $true; Set-MocksPolitica -Perfis @((New-Perfil $SID_JOAO 'joao'))
Invoke-PoliticaInativos365 -Origem 'Corporativo'
Describe 'Regressao — F1 — TRAVA GLOBAL E AUTORIZAÇÃO CUMULATIVA' {
    It (Get-RotuloCasoPester -Id 'F1.10' -Nome 'Política 365 com trava global DESLIGADA: zero exclusões (7.3.4+: sem trava, exatamente uma exclusão do elegível)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.10' -Tipo Reproducao 'Política 365 com trava global DESLIGADA: zero exclusões (7.3.4+: sem trava, exatamente uma exclusão do elegível)' {
            if ($Script:Desde734) { ((Get-Chamadas 'RemoverPerfil:joao:Local365') -eq 1) -and ((Get-Chamadas 'RemoverPerfil*') -eq 1) } else { ((Get-Chamadas 'RemoverPerfil*') -eq 0) -and ((Get-Chamadas 'RemoverConta*') -eq 0) } })
    }
}
Reset-Cenario; Set-Travas; Set-MocksPolitica -Perfis @((New-Perfil $SID_JOAO 'joao'))
Invoke-PoliticaInativos365 -Origem 'Corporativo'
Describe 'Regressao — F1 — TRAVA GLOBAL E AUTORIZAÇÃO CUMULATIVA' {
    It (Get-RotuloCasoPester -Id 'F1.11' -Nome 'Política 365 com as duas travas ligadas (Corporativo): exatamente uma exclusão do elegível') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.11' -Tipo Positivo 'Política 365 com as duas travas ligadas (Corporativo): exatamente uma exclusão do elegível' { (Get-Chamadas 'RemoverPerfil:joao:Local365') -eq 1 })
    }
}   # 7.5: o executor recebe a REGRA
Reset-Cenario; Set-Travas; Set-MocksPolitica -Perfis @((New-Perfil $SID_DOM 'dom')) -Contas @{}
# 7.3.4 — sem a permissão de domínio o fluxo CONSULTA o privilégio no AD do perfil de domínio (proteção que continua):
# dublê "verificado sem privilégio" (o mesmo de F1.7); até a 7.3.3 a falta da permissão bloqueava antes da consulta
if ($Script:Desde734) { Set-Mock 'Get-PrivilegioContaAD' { param($Sid, $CacheTopologia) Add-Chamada 'AD:Privilegio'; [pscustomobject]@{ Privilegiada = $false; Motivo = 'adminCount ausente/0' } } }
Invoke-PoliticaInativos365 -Origem 'Corporativo'
Describe 'Regressao — F1 — TRAVA GLOBAL E AUTORIZAÇÃO CUMULATIVA' {
    It (Get-RotuloCasoPester -Id 'F1.12' -Nome 'Política 365: perfil de domínio sem permissão NÃO é excluído (7.3.4+: domínio liberado — excluído só com o privilégio no AD verificado como ausente)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.12' -Tipo Reproducao 'Política 365: perfil de domínio sem permissão NÃO é excluído (7.3.4+: domínio liberado — excluído só com o privilégio no AD verificado como ausente)' {
            if ($Script:Desde734) { ((Get-Chamadas 'RemoverPerfil:dom:Local365') -eq 1) -and ((Get-Chamadas 'AD:Privilegio') -ge 1) } else { (Get-Chamadas 'RemoverPerfil*') -eq 0 } })
    }
}
Reset-Cenario; Set-Travas; Set-MocksPolitica -Perfis @((New-Perfil $SID_JOAO 'joao'))
Set-Mock 'Invoke-PreparacaoInicial' { Add-Chamada 'Preparacao' }
Set-Mock 'Start-ServicingSistema' { [CmdletBinding()] param($Origem) Add-Chamada 'Servicing' }
Set-Mock 'Start-Cleanup' { [CmdletBinding()] param([switch]$Rapida) Add-Chamada 'Limpeza' }
$Interface = 'Tecnico'; Start-FullMaintenance -Origem 'Menu'
Describe 'Regressao — F1 — TRAVA GLOBAL E AUTORIZAÇÃO CUMULATIVA' {
    It (Get-RotuloCasoPester -Id 'F1.13' -Nome 'Manutenção completa (Técnica, travas LIGADAS, elegível presente): zero exclusões') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.13' -Tipo Reproducao 'Manutenção completa (Técnica, travas LIGADAS, elegível presente): zero exclusões' { ((Get-Chamadas 'RemoverPerfil*') -eq 0) -and ((Get-Chamadas 'RemoverConta*') -eq 0) })
    }
    It (Get-RotuloCasoPester -Id 'F1.14' -Nome 'Manutenção completa continua executando servicing e limpeza') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.14' -Tipo Positivo 'Manutenção completa continua executando servicing e limpeza' { ((Get-Chamadas 'Servicing') -eq 1) -and ((Get-Chamadas 'Limpeza') -eq 1) })
    }
}
# interativo: confirmação em duas fases
Reset-Cenario; Set-Travas; Set-MocksPolitica -Perfis @((New-Perfil $SID_JOAO 'joao')); $Script:Estado.ModoEfetivo = 'Interativo'
$Silencioso = $false; $NaoPausar = $false
# 7.5 — interativo: SELEÇÃO na tabela única (T = todos os autorizados, C = continuar) e o PLANO com "EXCLUIR <n>";
# a fila de respostas tem limite (nenhum laço interativo fica sem saída)
function Set-RespostasF1 { param([string[]]$Lista) $Script:FilaF1 = New-Object System.Collections.Queue; foreach ($x in $Lista) { $Script:FilaF1.Enqueue($x) }
    Set-Mock 'Read-Host' { param($Prompt) Add-Chamada 'Read-Host'; if ($Script:FilaF1.Count -eq 0) { Register-Violacao 'Read-Host' 'fila vazia'; return 'X' }; return $Script:FilaF1.Dequeue() } }
Set-RespostasF1 @('T', 'C', 'EXCLUIR')
Invoke-PoliticaInativos365 -Origem 'Menu' 6>$null
Describe 'Regressao — F1 — TRAVA GLOBAL E AUTORIZAÇÃO CUMULATIVA' {
    It (Get-RotuloCasoPester -Id 'F1.15' -Nome 'Interativo: resposta diferente de "EXCLUIR <n>" => zero exclusões') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.15' -Tipo Reproducao 'Interativo: resposta diferente de "EXCLUIR <n>" => zero exclusões' { ((Get-Chamadas 'RemoverPerfil*') -eq 0) -and ((Get-Chamadas 'Read-Host') -eq 3) })
    }
}
Reset-Cenario; Set-Travas; Set-MocksPolitica -Perfis @((New-Perfil $SID_JOAO 'joao')); $Script:Estado.ModoEfetivo = 'Interativo'
$Silencioso = $false; $NaoPausar = $false
Set-RespostasF1 @('T', 'C', 'EXCLUIR 1')
Invoke-PoliticaInativos365 -Origem 'Menu' 6>$null
Describe 'Regressao — F1 — TRAVA GLOBAL E AUTORIZAÇÃO CUMULATIVA' {
    It (Get-RotuloCasoPester -Id 'F1.16' -Nome 'Interativo: seleção + "EXCLUIR 1" confirma e exclui exatamente o alvo listado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.16' -Tipo Regressao 'Interativo: seleção + "EXCLUIR 1" confirma e exclui exatamente o alvo listado' { $ok = ((Get-Chamadas 'Read-Host') -eq 3) -and ((Get-Chamadas 'RemoverPerfil:joao*') -eq 1); if (-not $ok) { Write-Host ("      read-host={0} remover={1} fila={2} | {3}" -f (Get-Chamadas 'Read-Host'), (Get-Chamadas 'RemoverPerfil*'), $Script:FilaF1.Count, ((@($Script:Log) | Select-Object -Last 5) -join ' || ')) -ForegroundColor Yellow }; $ok })
    }
}
$Silencioso = $true; $NaoPausar = $true
Reset-Cenario; Set-Travas -Global $false -P365 $true; Set-MocksPolitica -Perfis @((New-Perfil $SID_JOAO 'joao'))
Invoke-PoliticaInativos365 -Origem 'Menu' -SomenteLevantamento
Describe 'Regressao — F1 — TRAVA GLOBAL E AUTORIZAÇÃO CUMULATIVA' {
    It (Get-RotuloCasoPester -Id 'F1.17' -Nome 'Levantamento com travas desligadas relata o elegível pelos critérios sem excluir (7.3.4+: sem trava, o candidato é autorizado; levantamento continua sem excluir)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F1.17' -Tipo Regressao 'Levantamento com travas desligadas relata o elegível pelos critérios sem excluir (7.3.4+: sem trava, o candidato é autorizado; levantamento continua sem excluir)' {
    ((Get-Chamadas 'RemoverPerfil*') -eq 0) -and ($Script:ModulosDetalhe['Perfis inativos 365'].Motivo -match $(if ($Script:Desde734) { '1 autorizado\(s\); 1 candidato\(s\) pelos critérios' } else { '0 autorizado\(s\); 1 candidato\(s\) pelos critérios' })) })
    }
}   # 7.5: texto da decisão única

# =============================================================================
Write-Host ''; Write-Host '=== F2 — DEPENDÊNCIAS POR SID E COMPLETUDE POR FONTE ===' -ForegroundColor Cyan
function Set-FontesDeps {
    param([object[]]$Servicos = @(), [object[]]$TarefasAgendadas = @(), [switch]$SemCmdletTarefas, [string]$ErroTarefas, [string]$ErroServicos)
    $Script:FS = @($Servicos); $Script:FT = @($TarefasAgendadas); $Script:ErrT = $ErroTarefas; $Script:ErrS = $ErroServicos; $Script:SemT = [bool]$SemCmdletTarefas
    Set-RotaCim 'Win32_Service' { param($f) if ($Script:ErrS) { throw $Script:ErrS }; return $Script:FS }
    Set-Mock 'Get-ScheduledTask' { [CmdletBinding()] param($TaskPath, $TaskName) if ($Script:ErrT) { throw (New-Object System.UnauthorizedAccessException($Script:ErrT)) }; return $Script:FT }
    Set-Mock 'Test-ComandoDisponivel' { param([string]$Nome) if ($Nome -eq 'Get-ScheduledTask' -and $Script:SemT) { return $false }; return $true }
    Set-Mock 'Get-Command' { [CmdletBinding()] param([Parameter(Position = 0)][string[]]$Name, $CommandType, $Module)
        if ((@($Name) -contains 'Get-ScheduledTask') -and $Script:SemT) { return $null }
        $pp = @{}; foreach ($k in $PSBoundParameters.Keys) { $pp[$k] = $PSBoundParameters[$k] }
        return (Microsoft.PowerShell.Core\Get-Command @pp) }
    $Script:Principais = @{
        "$COMP\joao" = @($SID_JOAO); 'joao' = @($SID_JOAO); "$COMP\maria" = @($SID_MARIA); 'maria' = @($SID_MARIA)
        'CORP\joao' = @($SID_DOM); 'SISTEMA' = @('S-1-5-18'); "$COMP\SISTEMA" = @('S-1-5-18')
    }
    Set-Mock 'Resolve-PrincipalParaSid' { [CmdletBinding()] param($Principal)
        $tent = switch ($Principal.Escopo) { 'Local' { @("$($Principal.Dominio)\$($Principal.Nome)") } 'Dominio' { @("$($Principal.Dominio)\$($Principal.Nome)") } 'EntraID' { @("AzureAD\$($Principal.Nome)") } default { @("$env:COMPUTERNAME\$($Principal.Nome)", $Principal.Nome) } }
        $s = @(); foreach ($n in $tent) { if ($Script:Principais.ContainsKey($n)) { $s += $Script:Principais[$n] } }
        $s = @($s | Select-Object -Unique)
        [pscustomobject]@{ Sids = $s; Resolvido = ($s.Count -gt 0); Erros = @() } }
}
function New-Tarefa { param([string]$U, [string]$Nome = 'T1') [pscustomobject]@{ TaskPath = '\'; TaskName = $Nome; Principal = [pscustomobject]@{ UserId = $U; GroupId = $null; LogonType = 'Password' } } }
function New-Servico { param([string]$Nome, [string]$Conta) [pscustomobject]@{ Name = $Nome; StartName = $Conta } }
$pJoao = New-Perfil $SID_JOAO 'joao'

Reset-Cenario; Set-Travas; Set-FontesDeps -SemCmdletTarefas
$d = Get-DependenciasDeContas
Describe 'Regressao — F2 — DEPENDÊNCIAS POR SID E COMPLETUDE POR FONTE' {
    It (Get-RotuloCasoPester -Id 'F2.1' -Nome 'Get-ScheduledTask indisponível => inventário INCOMPLETO') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.1' -Tipo Reproducao 'Get-ScheduledTask indisponível => inventário INCOMPLETO' { -not $d.Completo })
    }
    It (Get-RotuloCasoPester -Id 'F2.2' -Nome 'Get-ScheduledTask indisponível => exclusão bloqueada por dependência') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.2' -Tipo Reproducao 'Get-ScheduledTask indisponível => exclusão bloqueada por dependência' { Test-TemDependencia (Get-Codigos -Perfil $pJoao -Deps $d) })
    }
}
Reset-Cenario; Set-Travas; Set-FontesDeps -TarefasAgendadas @((New-Tarefa $SID_JOAO))
$d = Get-DependenciasDeContas
Describe 'Regressao — F2 — DEPENDÊNCIAS POR SID E COMPLETUDE POR FONTE' {
    It (Get-RotuloCasoPester -Id 'F2.3' -Nome 'Tarefa com principal em SID direto protege a conta desse SID') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.3' -Tipo Reproducao 'Tarefa com principal em SID direto protege a conta desse SID' { Test-TemDependencia (Get-Codigos -Perfil $pJoao -Deps $d) })
    }
}
Reset-Cenario; Set-Travas; Set-FontesDeps -Servicos @((New-Servico 'SvcAntigo' '.\antigo'))
$d = Get-DependenciasDeContas
Describe 'Regressao — F2 — DEPENDÊNCIAS POR SID E COMPLETUDE POR FONTE' {
    It (Get-RotuloCasoPester -Id 'F2.4' -Nome 'Conta renomeada/principal não resolvido (".\antigo") bloqueia exclusões locais') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.4' -Tipo Reproducao 'Conta renomeada/principal não resolvido (".\antigo") bloqueia exclusões locais' { Test-TemDependencia (Get-Codigos -Perfil $pJoao -Deps $d) })
    }
}
Reset-Cenario; Set-Travas -Dominio $true; Set-FontesDeps -Servicos @((New-Servico 'SvcCorp' 'CORP\joao'))
$d = Get-DependenciasDeContas
Describe 'Regressao — F2 — DEPENDÊNCIAS POR SID E COMPLETUDE POR FONTE' {
    It (Get-RotuloCasoPester -Id 'F2.5' -Nome 'Nomes iguais, origens diferentes: "CORP\joao" NÃO bloqueia o joao LOCAL') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.5' -Tipo Reproducao 'Nomes iguais, origens diferentes: "CORP\joao" NÃO bloqueia o joao LOCAL' { -not (Test-TemDependencia (Get-Codigos -Perfil $pJoao -Deps $d)) })
    }
    It (Get-RotuloCasoPester -Id 'F2.6' -Nome 'Nomes iguais, origens diferentes: "CORP\joao" protege o perfil de DOMÍNIO correspondente') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.6' -Tipo Reproducao 'Nomes iguais, origens diferentes: "CORP\joao" protege o perfil de DOMÍNIO correspondente' {
    Test-TemDependencia (Get-Codigos -Perfil (New-Perfil $SID_DOM 'joao.corp') -Deps $d -Contas @{}) })
    }
}
Reset-Cenario; Set-Travas; Set-FontesDeps -ErroTarefas 'Acesso negado'
$d = Get-DependenciasDeContas
Describe 'Regressao — F2 — DEPENDÊNCIAS POR SID E COMPLETUDE POR FONTE' {
    It (Get-RotuloCasoPester -Id 'F2.7' -Nome 'Acesso negado às tarefas => inventário incompleto e exclusão bloqueada') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.7' -Tipo Positivo 'Acesso negado às tarefas => inventário incompleto e exclusão bloqueada' { (-not $d.Completo) -and (Test-TemDependencia (Get-Codigos -Perfil $pJoao -Deps $d)) })
    }
}
Reset-Cenario; Set-Travas; Set-FontesDeps
$d = Get-DependenciasDeContas
Describe 'Regressao — F2 — DEPENDÊNCIAS POR SID E COMPLETUDE POR FONTE' {
    It (Get-RotuloCasoPester -Id 'F2.8' -Nome 'Consulta vazia bem-sucedida => completo e nenhum bloqueio') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.8' -Tipo Positivo 'Consulta vazia bem-sucedida => completo e nenhum bloqueio' { $d.Completo -and -not (Test-TemDependencia (Get-Codigos -Perfil $pJoao -Deps $d)) })
    }
}
Reset-Cenario; Set-Travas; Set-FontesDeps -Servicos @((New-Servico 'A' 'LocalSystem'), (New-Servico 'B' 'NT AUTHORITY\LocalService'), (New-Servico 'C' 'NT SERVICE\McmSvc')) -TarefasAgendadas @((New-Tarefa 'SISTEMA'))
$d = Get-DependenciasDeContas
Describe 'Regressao — F2 — DEPENDÊNCIAS POR SID E COMPLETUDE POR FONTE' {
    It (Get-RotuloCasoPester -Id 'F2.9' -Nome 'Contas internas (LocalSystem, NT AUTHORITY, NT SERVICE, "SISTEMA" localizado) não bloqueiam usuários') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.9' -Tipo Positivo 'Contas internas (LocalSystem, NT AUTHORITY, NT SERVICE, "SISTEMA" localizado) não bloqueiam usuários' { $d.Completo -and -not (Test-TemDependencia (Get-Codigos -Perfil $pJoao -Deps $d)) })
    }
}
Reset-Cenario; Set-Travas; Set-FontesDeps -TarefasAgendadas @((New-Tarefa 'maria'))
$d = Get-DependenciasDeContas
Describe 'Regressao — F2 — DEPENDÊNCIAS POR SID E COMPLETUDE POR FONTE' {
    It (Get-RotuloCasoPester -Id 'F2.10' -Nome 'Dependência de outra conta não bloqueia joao') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.10' -Tipo Positivo 'Dependência de outra conta não bloqueia joao' { -not (Test-TemDependencia (Get-Codigos -Perfil $pJoao -Deps $d)) })
    }
}
Reset-Cenario; Set-Travas; Set-FontesDeps -Servicos @((New-Servico 'CDPUserSvc' 'LocalSystem'), (New-Servico 'CDPUserSvc_761dc2' $null))
$d = Get-DependenciasDeContas
Describe 'Regressao — F2 — DEPENDÊNCIAS POR SID E COMPLETUDE POR FONTE' {
    It (Get-RotuloCasoPester -Id 'F2.11' -Nome 'Instância de serviço por usuário (<modelo>_<id>, sem StartName) não é dependência de conta') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.11' -Tipo Positivo 'Instância de serviço por usuário (<modelo>_<id>, sem StartName) não é dependência de conta' { $d.Completo -and -not (Test-TemDependencia (Get-Codigos -Perfil $pJoao -Deps $d)) })
    }
}
Reset-Cenario; Set-Travas; Set-FontesDeps -Servicos @((New-Servico 'LSM' $null))
$d = Get-DependenciasDeContas
Describe 'Regressao — F2 — DEPENDÊNCIAS POR SID E COMPLETUDE POR FONTE' {
    It (Get-RotuloCasoPester -Id 'F2.12' -Nome 'Serviço comum com conta ilegível (StartName vazio) => incompleto e bloqueia') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.12' -Tipo Reproducao 'Serviço comum com conta ilegível (StartName vazio) => incompleto e bloqueia' { (-not $d.Completo) -and (Test-TemDependencia (Get-Codigos -Perfil $pJoao -Deps $d)) })
    }
}
Reset-Cenario; Set-Travas; Set-FontesDeps -TarefasAgendadas @((New-Tarefa 'maria')); Set-Mock 'Test-Administrator' { return $false }
$d = Get-DependenciasDeContas
Describe 'Regressao — F2 — DEPENDÊNCIAS POR SID E COMPLETUDE POR FONTE' {
    It (Get-RotuloCasoPester -Id 'F2.13' -Nome 'Sem elevação a lista de tarefas é parcial => inventário incompleto') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.13' -Tipo Reproducao 'Sem elevação a lista de tarefas é parcial => inventário incompleto' { -not $d.Completo })
    }
}
Reset-Cenario; Set-Travas; Set-FontesDeps -ErroServicos 'RPC indisponível'
$d = Get-DependenciasDeContas
Describe 'Regressao — F2 — DEPENDÊNCIAS POR SID E COMPLETUDE POR FONTE' {
    It (Get-RotuloCasoPester -Id 'F2.14' -Nome 'Falha na consulta de serviços => incompleto') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.14' -Tipo Positivo 'Falha na consulta de serviços => incompleto' { -not $d.Completo })
    }
    It (Get-RotuloCasoPester -Id 'F2.15' -Nome 'ConvertTo-PrincipalDependencia classifica escopos sem adivinhar') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.15' -Tipo Regressao 'ConvertTo-PrincipalDependencia classifica escopos sem adivinhar' {
    ((ConvertTo-PrincipalDependencia '.\x' -Computador 'PC').Escopo -eq 'Local') -and ((ConvertTo-PrincipalDependencia 'PC\x' -Computador 'PC').Escopo -eq 'Local') -and
    ((ConvertTo-PrincipalDependencia 'CORP\x' -Computador 'PC').Escopo -eq 'Dominio') -and ((ConvertTo-PrincipalDependencia 'x@corp.local').Escopo -eq 'Dominio') -and
    ((ConvertTo-PrincipalDependencia 'AzureAD\x').Escopo -eq 'EntraID') -and ((ConvertTo-PrincipalDependencia 'x').Escopo -eq 'Qualquer') -and
    ((ConvertTo-PrincipalDependencia 'S-1-5-18').Tipo -eq 'Interno') -and ((ConvertTo-PrincipalDependencia $SID_JOAO).Tipo -eq 'SID') -and
    ((ConvertTo-PrincipalDependencia 'LocalSystem').Tipo -eq 'Interno') -and ((ConvertTo-PrincipalDependencia 'AUTORIDADE NT\SERVIÇO LOCAL').Tipo -eq 'Interno') })
    }
}

# ponta a ponta: conta sem perfil com mapa incompleto
Reset-Cenario; Set-Travas; $Script:Estado.PoliticaAtiva = 'Inativos365'; Set-MocksMutacao
Set-Mock 'Get-SidsAdministradores' { return [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true } }
Set-Mock 'Get-SessoesAtivas' { return @() }
Set-Mock 'Get-InventarioSessoes' { return [pscustomobject]@{ Sessoes = @(); Completo = $true; Falhas = @() } }
Set-Mock 'Get-DependenciasDeContas' { return (New-DepsVazias) }
Set-Mock 'Get-ContasLocaisMap' { $Script:ContasLocaisCompleto = $false; return @{} }
Set-RotaCim 'Win32_UserProfile' { param($f) @() }
Set-RotaCim 'Win32_UserAccount' { param($f) @() }
$rConta = Remove-ContaLocalSemPerfil -Conta ([pscustomobject]@{ Nome = 'semperfil'; SID = $SID_SEMPERFIL; LastLogon = $Script:RelogioFixoUtc.AddDays(-500) })
Describe 'Regressao — F2 — DEPENDÊNCIAS POR SID E COMPLETUDE POR FONTE' {
    It (Get-RotuloCasoPester -Id 'F2.16' -Nome 'Mapa de contas INCOMPLETO não prova que a conta "já não existe"') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F2.16' -Tipo Reproducao 'Mapa de contas INCOMPLETO não prova que a conta "já não existe"' { ($rConta -eq $false) -and ((Get-Chamadas 'MUT:*') -eq 0) })
    }
}

# =============================================================================
Write-Host ''; Write-Host '=== F3 — BITLOCKER (RETURNVALUE, STATUS E PROTETORES) ===' -ForegroundColor Cyan
function Set-BitLocker { param($Volumes = @([pscustomobject]@{ DriveLetter = 'C:' }), $Status, $Protetores, [string]$ErroConsulta)
    $Script:BLVol = $Volumes; $Script:BLSt = $Status; $Script:BLKp = $Protetores; $Script:BLErr = $ErroConsulta
    Set-RotaCim 'Win32_EncryptableVolume' { param($f, $ns) if ($Script:BLErr) { throw $Script:BLErr }; return $Script:BLVol }
    Set-Mock 'Invoke-CimMethod' { [CmdletBinding()] param($InputObject, [string]$MethodName, $Arguments)
        Add-Chamada "CimMethod:$MethodName"
        switch ($MethodName) { 'GetProtectionStatus' { return $Script:BLSt } 'GetKeyProtectors' { return $Script:BLKp } default { Register-Violacao 'Invoke-CimMethod' $MethodName; throw "método não simulado: $MethodName" } } }
}
$GUID1 = '{0123ABCD-1111-2222-3333-444455556666}'
Reset-Cenario; Set-BitLocker -Status ([pscustomobject]@{ ReturnValue = 5; ProtectionStatus = $null })
$b = Test-BitLockerParaUEFI
Describe 'Regressao — F3 — BITLOCKER (RETURNVALUE, STATUS E PROTETORES)' {
    It (Get-RotuloCasoPester -Id 'F3.1' -Nome 'GetProtectionStatus ReturnValue=5 e status nulo => NÃO verificado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F3.1' -Tipo Reproducao 'GetProtectionStatus ReturnValue=5 e status nulo => NÃO verificado' { -not $b.Verificado })
    }
}
Reset-Cenario; Set-BitLocker -Status ([pscustomobject]@{ ReturnValue = 0; ProtectionStatus = 2 })
Describe 'Regressao — F3 — BITLOCKER (RETURNVALUE, STATUS E PROTETORES)' {
    It (Get-RotuloCasoPester -Id 'F3.2' -Nome 'ProtectionStatus=2 (desconhecido) => NÃO verificado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F3.2' -Tipo Reproducao 'ProtectionStatus=2 (desconhecido) => NÃO verificado' { -not (Test-BitLockerParaUEFI).Verificado })
    }
}
Reset-Cenario; Set-BitLocker -Status ([pscustomobject]@{ ReturnValue = 0; ProtectionStatus = 7 })
Describe 'Regressao — F3 — BITLOCKER (RETURNVALUE, STATUS E PROTETORES)' {
    It (Get-RotuloCasoPester -Id 'F3.3' -Nome 'ProtectionStatus inesperado => NÃO verificado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F3.3' -Tipo Reproducao 'ProtectionStatus inesperado => NÃO verificado' { -not (Test-BitLockerParaUEFI).Verificado })
    }
}
Reset-Cenario; Set-BitLocker -Status ([pscustomobject]@{ ReturnValue = 0; ProtectionStatus = 1 }) -Protetores ([pscustomobject]@{ ReturnValue = 2150694912; VolumeKeyProtectorID = @() })
Describe 'Regressao — F3 — BITLOCKER (RETURNVALUE, STATUS E PROTETORES)' {
    It (Get-RotuloCasoPester -Id 'F3.4' -Nome 'GetKeyProtectors com ReturnValue ≠ 0 => NÃO verificado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F3.4' -Tipo Reproducao 'GetKeyProtectors com ReturnValue ≠ 0 => NÃO verificado' { -not (Test-BitLockerParaUEFI).Verificado })
    }
}
Reset-Cenario; Set-BitLocker -Status ([pscustomobject]@{ ReturnValue = 0; ProtectionStatus = 1 }) -Protetores ([pscustomobject]@{ ReturnValue = 0; VolumeKeyProtectorID = @('abc') })
Describe 'Regressao — F3 — BITLOCKER (RETURNVALUE, STATUS E PROTETORES)' {
    It (Get-RotuloCasoPester -Id 'F3.5' -Nome 'ID de protetor malformado => NÃO verificado (não conta como recuperação)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F3.5' -Tipo Reproducao 'ID de protetor malformado => NÃO verificado (não conta como recuperação)' { $r = Test-BitLockerParaUEFI; (-not $r.Verificado) -and ($r.TemRecuperacao -ne $true) })
    }
}
Reset-Cenario; Set-BitLocker -ErroConsulta 'Invalid namespace'
Describe 'Regressao — F3 — BITLOCKER (RETURNVALUE, STATUS E PROTETORES)' {
    It (Get-RotuloCasoPester -Id 'F3.6' -Nome 'Namespace do BitLocker indisponível NÃO equivale a "sem criptografia"') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F3.6' -Tipo Reproducao 'Namespace do BitLocker indisponível NÃO equivale a "sem criptografia"' { -not (Test-BitLockerParaUEFI).Verificado })
    }
}
Reset-Cenario; Set-BitLocker -Volumes @()
Describe 'Regressao — F3 — BITLOCKER (RETURNVALUE, STATUS E PROTETORES)' {
    It (Get-RotuloCasoPester -Id 'F3.7' -Nome 'Volume do Windows não listado => NÃO verificado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F3.7' -Tipo Reproducao 'Volume do Windows não listado => NÃO verificado' { -not (Test-BitLockerParaUEFI).Verificado })
    }
}
Reset-Cenario; Set-BitLocker -Status ([pscustomobject]@{ ReturnValue = 0; ProtectionStatus = 0 })
Describe 'Regressao — F3 — BITLOCKER (RETURNVALUE, STATUS E PROTETORES)' {
    It (Get-RotuloCasoPester -Id 'F3.8' -Nome 'ProtectionStatus=0 com ReturnValue 0 => verificado, desligado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F3.8' -Tipo Positivo 'ProtectionStatus=0 com ReturnValue 0 => verificado, desligado' { $r = Test-BitLockerParaUEFI; $r.Verificado -and ($r.Protegido -eq $false) })
    }
}
Reset-Cenario; Set-BitLocker -Status ([pscustomobject]@{ ReturnValue = 0; ProtectionStatus = 1 }) -Protetores ([pscustomobject]@{ ReturnValue = 0; VolumeKeyProtectorID = @($GUID1) })
$b = Test-BitLockerParaUEFI
Describe 'Regressao — F3 — BITLOCKER (RETURNVALUE, STATUS E PROTETORES)' {
    It (Get-RotuloCasoPester -Id 'F3.9' -Nome 'Protegido com protetor numérico válido => verificado e com recuperação') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F3.9' -Tipo Positivo 'Protegido com protetor numérico válido => verificado e com recuperação' { $b.Verificado -and $b.Protegido -and $b.TemRecuperacao })
    }
    It (Get-RotuloCasoPester -Id 'F3.10' -Nome 'Nenhuma leitura de segredo (GetKeyProtectorNumericalPassword nunca chamado)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F3.10' -Tipo Positivo 'Nenhuma leitura de segredo (GetKeyProtectorNumericalPassword nunca chamado)' { (Get-Chamadas 'CimMethod:GetKeyProtectorNumericalPassword') -eq 0 })
    }
    It (Get-RotuloCasoPester -Id 'F3.11' -Nome 'Existência de protetor NÃO é custódia externa (não confirmada por padrão) e só o prefixo do ID é exposto') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F3.11' -Tipo Regressao 'Existência de protetor NÃO é custódia externa (não confirmada por padrão) e só o prefixo do ID é exposto' {
    ($b.RecuperacaoExternaConfirmada -ne $true) -and (@($b.IdsRecuperacao) -contains '0123ABCD') -and -not ("$($b | ConvertTo-Json -Compress)" -match '444455556666') })
    }
}
Reset-Cenario; Set-BitLocker -Status ([pscustomobject]@{ ReturnValue = 0; ProtectionStatus = 1 }) -Protetores ([pscustomobject]@{ ReturnValue = 0; VolumeKeyProtectorID = @() })
Describe 'Regressao — F3 — BITLOCKER (RETURNVALUE, STATUS E PROTETORES)' {
    It (Get-RotuloCasoPester -Id 'F3.12' -Nome 'Protegido sem protetor de recuperação => verificado, sem recuperação') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F3.12' -Tipo Positivo 'Protegido sem protetor de recuperação => verificado, sem recuperação' { $r = Test-BitLockerParaUEFI; $r.Verificado -and $r.Protegido -and ($r.TemRecuperacao -eq $false) })
    }
}

# =============================================================================
Write-Host ''; Write-Host '=== F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX ===' -ForegroundColor Cyan
function New-ErroSemEventos { New-Object System.Management.Automation.ErrorRecord((New-Object Exception('No events were found')), 'NoMatchingEventsFound,Microsoft.PowerShell.Commands.GetWinEventCommand', 'ObjectNotFound', $null) }
function Set-UEFI {
    param([string]$Status = 'NotStarted', [int64]$Au = 0, [object[]]$PoliticaPorLeitura = @(0), [string]$FalhaServicing, [object]$Eventos = @(), [string]$FalhaEventos,
          [bool]$Tarefa = $true, [string]$FalhaTarefa, [object[]]$SecureBootPorChamada = @('Ativo'), $BitLocker = $null)
    $Script:U = @{ Status = $Status; Au = $Au; Pol = @($PoliticaPorLeitura); LeiturasSB = 0; FalhaServ = $FalhaServicing; Ev = @($Eventos); FalhaEv = $FalhaEventos
                   Tarefa = $Tarefa; FalhaTar = $FalhaTarefa; SB = @($SecureBootPorChamada); ChamadasSB = 0 }
    $Script:Config.PermitirAtualizacaoCertificadosUEFI = $true
    $Script:RegChaves['HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\Servicing'] = {
        if ($Script:U.FalhaServ) { throw (New-Object System.UnauthorizedAccessException($Script:U.FalhaServ)) }
        [pscustomobject]@{ UEFICA2023Status = $Script:U.Status; UEFICA2023Error = 0 } }
    $Script:RegChaves['HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot'] = {
        $i = [Math]::Min($Script:U.LeiturasSB, $Script:U.Pol.Count - 1); $Script:U.LeiturasSB++
        $o = [pscustomobject]@{ AvailableUpdates = $Script:U.Au }
        if ($Script:U.Pol[$i] -ne 0) { $o | Add-Member -NotePropertyName AvailableUpdatesPolicy -NotePropertyValue $Script:U.Pol[$i] }
        $o }
    Set-RotaCim 'Win32_OperatingSystem' { param($f) [pscustomobject]@{ LastBootUpTime = (Get-Date).AddHours(-2) } }
    Set-Mock 'Get-WinEvent' { [CmdletBinding()] param($FilterHashtable)
        if ($Script:U.FalhaEv) { throw $Script:U.FalhaEv }
        if (@($Script:U.Ev).Count -eq 0) { throw (New-ErroSemEventos) }
        return $Script:U.Ev }
    Set-Mock 'Get-ScheduledTask' { [CmdletBinding()] param($TaskPath, $TaskName)
        if ($Script:U.FalhaTar) { throw (New-Object System.UnauthorizedAccessException($Script:U.FalhaTar)) }
        if ($Script:U.Tarefa) { return [pscustomobject]@{ TaskName = $TaskName } }
        throw (New-Object System.Management.Automation.ErrorRecord((New-Object Exception('No MSFT_ScheduledTask objects found')), 'CmdletizationQuery_NotFound_TaskName,Get-ScheduledTask', 'ObjectNotFound', $null)) }
    Set-Mock 'Get-SecureBootUEFI' { [CmdletBinding()] param($Name) [pscustomobject]@{ bytes = [Text.Encoding]::ASCII.GetBytes('nada') } }
    Set-Mock 'Test-SecureBoot' { $i = [Math]::Min($Script:U.ChamadasSB, $Script:U.SB.Count - 1); $Script:U.ChamadasSB++
        [pscustomobject]@{ ConsultaRealizada = $true; Suportado = $true; Ativo = ($Script:U.SB[$i] -eq 'Ativo'); Resultado = $Script:U.SB[$i] } }
    $Script:U.BL = if ($BitLocker) { $BitLocker } else { [pscustomobject]@{ Verificado = $true; Protegido = $false; TemRecuperacao = $null; IdsRecuperacao = @(); Codigo = 'Desligado'; Motivo = 'desligado' } }
    Set-Mock 'Test-BitLockerParaUEFI' { return $Script:U.BL }
    Set-Mock 'New-DiretorioSeguro' { [CmdletBinding()] param($Caminho, $Rotulo) return $false }
    Set-Mock 'Initialize-PastaProgramData' { [CmdletBinding()] param($Subpasta) return $null }
    Set-MocksMutacao
}
function Get-Escritas { Get-Chamadas 'MUT:Set-ItemProperty:AvailableUpdates=*' }
$nomeUefi = 'Certificados UEFI (atualização)'

Reset-Cenario; Set-UEFI -FalhaServicing 'acesso negado'; Invoke-AtualizacaoCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.1' -Nome 'Falha ao ler o estado (Servicing) => estado desconhecido, NADA gravado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.1' -Tipo Reproducao 'Falha ao ler o estado (Servicing) => estado desconhecido, NADA gravado' { (Get-Escritas) -eq 0 })
    }
}
Reset-Cenario; Set-UEFI -FalhaEventos 'RPC indisponível'; Invoke-AtualizacaoCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.2' -Nome 'Falha na consulta de eventos TPM-WMI => NADA gravado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.2' -Tipo Reproducao 'Falha na consulta de eventos TPM-WMI => NADA gravado' { (Get-Escritas) -eq 0 })
    }
}
Reset-Cenario; Set-UEFI -PoliticaPorLeitura @(0, 0x5944); Invoke-AtualizacaoCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.3' -Nome 'Política GPO/Intune surge antes da escrita (revalidação no mutex) => NADA gravado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.3' -Tipo Reproducao 'Política GPO/Intune surge antes da escrita (revalidação no mutex) => NADA gravado' { (Get-Escritas) -eq 0 })
    }
}
Reset-Cenario; Set-UEFI -SecureBootPorChamada @('Ativo', 'Desativado'); Invoke-AtualizacaoCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.4' -Nome 'Secure Boot desativado entre a verificação e a escrita => NADA gravado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.4' -Tipo Reproducao 'Secure Boot desativado entre a verificação e a escrita => NADA gravado' { (Get-Escritas) -eq 0 })
    }
}
Reset-Cenario; Set-UEFI -Status 'Estranho'; Invoke-AtualizacaoCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.5' -Nome 'UEFICA2023Status inesperado => estado desconhecido, NADA gravado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.5' -Tipo Reproducao 'UEFICA2023Status inesperado => estado desconhecido, NADA gravado' { (Get-Escritas) -eq 0 })
    }
    It (Get-RotuloCasoPester -Id 'F4.6' -Nome 'Ordem dos eventos: 1032 antigo seguido de sucesso (1799) não é mais "BloqueadoBitLocker"') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.6' -Tipo Reproducao 'Ordem dos eventos: 1032 antigo seguido de sucesso (1799) não é mais "BloqueadoBitLocker"' {
    (Get-EstadoCertificadosUEFI -Registro ([pscustomobject]@{ UEFICA2023Status = 'InProgress'; AvailableUpdates = 0x4100; UEFICA2023Error = 0 }) -Eventos @(1032, 1799)).Resultado -ne 'BloqueadoBitLocker' })
    }
}
Reset-Cenario
$t1 = (Get-Date).AddMinutes(-30); $t2 = (Get-Date).AddMinutes(-10)
Set-UEFI -Status 'InProgress' -Au 0x4100 -Eventos @([pscustomobject]@{ Id = 1800; TimeCreated = $t2; RecordId = 20 }, [pscustomobject]@{ Id = 1800; TimeCreated = $t1; RecordId = 10 })
$invU = Get-InventarioCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.7' -Nome 'Inventário preserva ordem cronológica, horário (UTC) e repetições dos eventos') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.7' -Tipo Reproducao 'Inventário preserva ordem cronológica, horário (UTC) e repetições dos eventos' {
    ($invU.PSObject.Properties.Name -contains 'EventosDetalhe') -and (@($invU.EventosDetalhe).Count -eq 2) -and (@($invU.Eventos).Count -eq 2) -and
    ([int64]$invU.EventosDetalhe[0].RecordId -eq 10) -and ([datetime]$invU.EventosDetalhe[0].TimeCreatedUtc -lt [datetime]$invU.EventosDetalhe[1].TimeCreatedUtc) })
    }
}
Reset-Cenario; Set-UEFI -FalhaTarefa 'acesso negado'
$invU = Get-InventarioCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.8' -Nome 'Falha ao consultar a tarefa é FALHA de consulta (não "tarefa inexistente")') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.8' -Tipo Reproducao 'Falha ao consultar a tarefa é FALHA de consulta (não "tarefa inexistente")' { (-not $invU.ConsultaRealizada) -and ($invU.TarefaExiste -ne $false) })
    }
}
Reset-Cenario; Set-UEFI -Tarefa $false
$invU = Get-InventarioCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.9' -Nome 'Tarefa inexistente (NotFound) é dado ausente esperado: consulta realizada, TarefaExiste=false') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.9' -Tipo Positivo 'Tarefa inexistente (NotFound) é dado ausente esperado: consulta realizada, TarefaExiste=false' { $invU.ConsultaRealizada -and ($invU.TarefaExiste -eq $false) })
    }
}
Reset-Cenario; Set-UEFI; Invoke-AtualizacaoCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.10' -Nome 'Todas as pré-condições atendidas => 0x5944 gravado UMA vez e tarefa iniciada') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.10' -Tipo Positivo 'Todas as pré-condições atendidas => 0x5944 gravado UMA vez e tarefa iniciada' { ((Get-Chamadas 'MUT:Set-ItemProperty:AvailableUpdates=22852') -eq 1) -and ((Get-Chamadas 'MUT:Start-ScheduledTask') -eq 1) })
    }
    It (Get-RotuloCasoPester -Id 'F4.11' -Nome 'Nenhuma chamada de reinício, TPM ou BitLocker') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.11' -Tipo Positivo 'Nenhuma chamada de reinício, TPM ou BitLocker' { ((Get-Chamadas '*Restart*') -eq 0) -and ((Get-Chamadas '*Tpm*') -eq 0) -and ((Get-Chamadas '*BitLocker*') -eq 0) })
    }
}
Reset-Cenario; Set-UEFI -Status 'Updated' -Au 0x4000; Invoke-AtualizacaoCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.12' -Nome 'Idempotente: já atualizado => CONCLUÍDO sem gravar') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.12' -Tipo Positivo 'Idempotente: já atualizado => CONCLUÍDO sem gravar' { ((Get-Escritas) -eq 0) -and ($Script:Modulos[$nomeUefi] -eq 'CONCLUÍDO') })
    }
}
Reset-Cenario; Set-UEFI; $Script:Estado.Simulacao = $true; Invoke-AtualizacaoCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.13' -Nome 'Simulação => SIMULADO, nada gravado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.13' -Tipo Positivo 'Simulação => SIMULADO, nada gravado' { ((Get-Escritas) -eq 0) -and ($Script:Modulos[$nomeUefi] -eq 'SIMULADO') })
    }
}
Reset-Cenario; Set-UEFI; $Script:Config.PermitirAtualizacaoCertificadosUEFI = $false; Invoke-AtualizacaoCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.14' -Nome 'Opt-in desligado => BLOQUEADO, nada gravado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.14' -Tipo Positivo 'Opt-in desligado => BLOQUEADO, nada gravado' { ((Get-Escritas) -eq 0) -and ($Script:Modulos[$nomeUefi] -eq 'BLOQUEADO') })
    }
}
$blProt = [pscustomobject]@{ Verificado = $true; Protegido = $true; TemRecuperacao = $true; IdsRecuperacao = @('0123ABCD'); Codigo = 'ProtegidoComRecuperacao'; Motivo = 'x'; RecuperacaoExternaConfirmada = $null }
Reset-Cenario; Set-UEFI -BitLocker $blProt; Invoke-AtualizacaoCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.15' -Nome 'Corporativo, BitLocker ativo, custódia da recuperação NÃO atestada => nada gravado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.15' -Tipo Reproducao 'Corporativo, BitLocker ativo, custódia da recuperação NÃO atestada => nada gravado' { (Get-Escritas) -eq 0 })
    }
}
Reset-Cenario; Set-UEFI -BitLocker $blProt; $Script:Config.AtestarRecuperacaoBitLockerExterna = $true; Invoke-AtualizacaoCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.16' -Nome 'Corporativo, BitLocker ativo, custódia ATESTADA => solicitação registrada') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.16' -Tipo Positivo 'Corporativo, BitLocker ativo, custódia ATESTADA => solicitação registrada' { (Get-Escritas) -eq 1 })
    }
}
Reset-Cenario; Set-UEFI -BitLocker ([pscustomobject]@{ Verificado = $false; Protegido = $null; TemRecuperacao = $null; IdsRecuperacao = @(); Codigo = 'StatusFalhou'; Motivo = 'falhou' }); Invoke-AtualizacaoCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.17' -Nome 'BitLocker não verificável => BLOQUEADO, nada gravado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.17' -Tipo Positivo 'BitLocker não verificável => BLOQUEADO, nada gravado' { ((Get-Escritas) -eq 0) -and ($Script:Modulos[$nomeUefi] -eq 'BLOQUEADO') })
    }
}
Reset-Cenario; Set-UEFI; $Script:Estado.ModoEfetivo = 'Interativo'; $Silencioso = $false; $NaoPausar = $false
Set-UEFI -BitLocker $blProt; Set-Mock 'Read-Host' { param($Prompt) Add-Chamada 'Read-Host'; return 'RECUPERACAO' }
Invoke-AtualizacaoCertificadosUEFI 6>$null
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.18' -Nome 'Interativo: operador confirma a custódia (RECUPERACAO) => solicitação registrada') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.18' -Tipo Regressao 'Interativo: operador confirma a custódia (RECUPERACAO) => solicitação registrada' { ((Get-Chamadas 'Read-Host') -eq 1) -and ((Get-Escritas) -eq 1) })
    }
}
$Silencioso = $true; $NaoPausar = $true
Reset-Cenario; Set-UEFI -Status 'InProgress' -Au 0x4100 -Eventos @([pscustomobject]@{ Id = 1032; TimeCreated = (Get-Date).AddMinutes(-20); RecordId = 1 }); Invoke-AtualizacaoCertificadosUEFI
Describe 'Regressao — F4 — UEFI: ESTADO DESCONHECIDO, EVENTOS E REVALIDAÇÃO NO MUTEX' {
    It (Get-RotuloCasoPester -Id 'F4.19' -Nome 'Bloqueio por BitLocker (1032) mais recente => nada gravado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F4.19' -Tipo Positivo 'Bloqueio por BitLocker (1032) mais recente => nada gravado' { (Get-Escritas) -eq 0 })
    }
}

# =============================================================================
Write-Host ''; Write-Host '=== F5 — RELÓGIO: EVIDÊNCIA COMPROVADA, EXPIRAÇÃO E REFERÊNCIA CAPTURADA ===' -ForegroundColor Cyan
function Set-Relogio { param([string]$Fonte = 'time.windows.com,0x8', $Desvio = $null, [string]$Servidor = 'time.windows.com')
    $Script:RF = $Fonte; $Script:RD = $Desvio; $Script:RS = $Servidor
    Set-Mock 'Get-FonteHoraAtual' { return $Script:RF }
    Set-Mock 'Measure-DesvioRelogio' { if ($null -eq $Script:RD) { return [pscustomobject]@{ Medido = $false; DesvioSegundos = $null; Servidor = $null; Amostras = 0; Erro = 'sem resposta NTP (simulado)' } }
        # rc4 (contrato): a medição traz as amostras vinculadas ao relógio simulado
        return (New-MedicaoDesvioTeste -Desvio ([double]$Script:RD) -Servidor $Script:RS) }
    Set-Mock 'Get-SegundosMonotonicos' { return 1000.0 }
    # rc3: o grupo F5 testa o relógio a partir de estado LIMPO (sem âncora).
    $Script:ReferenciaTempo = $null; $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.ReferenciaTemporalValidaAteSeg = $null
}
Reset-Cenario; Set-Relogio
Describe 'Regressao — F5 — RELÓGIO: EVIDÊNCIA COMPROVADA, EXPIRAÇÃO E REFERÊNCIA CAPTURADA' {
    It (Get-RotuloCasoPester -Id 'F5.1' -Nome 'Fonte de rede configurada SEM sincronização nem medição => NÃO confiável') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F5.1' -Tipo Reproducao 'Fonte de rede configurada SEM sincronização nem medição => NÃO confiável' { -not (Test-ReferenciaTemporal -Perfis @()) })
    }
}
Reset-Cenario; Set-Relogio -Desvio 7200
Describe 'Regressao — F5 — RELÓGIO: EVIDÊNCIA COMPROVADA, EXPIRAÇÃO E REFERÊNCIA CAPTURADA' {
    It (Get-RotuloCasoPester -Id 'F5.2' -Nome 'Desvio medido de 2 h (relógio adiantado/atrasado) => NÃO confiável') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F5.2' -Tipo Reproducao 'Desvio medido de 2 h (relógio adiantado/atrasado) => NÃO confiável' { -not (Test-ReferenciaTemporal -Perfis @()) })
    }
}
Reset-Cenario; Set-Relogio -Desvio 0.4
Describe 'Regressao — F5 — RELÓGIO: EVIDÊNCIA COMPROVADA, EXPIRAÇÃO E REFERÊNCIA CAPTURADA' {
    It (Get-RotuloCasoPester -Id 'F5.3' -Nome 'Desvio medido de 0,4 s => confiável') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F5.3' -Tipo Positivo 'Desvio medido de 0,4 s => confiável' { Test-ReferenciaTemporal -Perfis @() })
    }
}
Reset-Cenario; Set-Relogio; $Script:Estado.Hora = [pscustomobject]@{ RunId = 'TESTE0000001'; Realizado = $true; ConcluidoEmSeg = -100000.0 }
Describe 'Regressao — F5 — RELÓGIO: EVIDÊNCIA COMPROVADA, EXPIRAÇÃO E REFERÊNCIA CAPTURADA' {
    It (Get-RotuloCasoPester -Id 'F5.4' -Nome 'Sincronização antiga (evidência expirada) e sem nova medição => NÃO confiável') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F5.4' -Tipo Reproducao 'Sincronização antiga (evidência expirada) e sem nova medição => NÃO confiável' { -not (Test-ReferenciaTemporal -Perfis @()) })
    }
}
# rc3 (contrato): a prova de sincronização inclui o UTC validado (ValidadoUtc).
Reset-Cenario; Set-Relogio; $Script:Estado.Hora = [pscustomobject]@{ RunId = 'TESTE0000001'; Realizado = $true; ConcluidoEmSeg = 990.0; ValidadoUtc = $Script:RelogioFixoUtc.AddSeconds(-10) }
Describe 'Regressao — F5 — RELÓGIO: EVIDÊNCIA COMPROVADA, EXPIRAÇÃO E REFERÊNCIA CAPTURADA' {
    It (Get-RotuloCasoPester -Id 'F5.5' -Nome 'Sincronização realizada há 10 s nesta execução => confiável') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F5.5' -Tipo Positivo 'Sincronização realizada há 10 s nesta execução => confiável' { Test-ReferenciaTemporal -Perfis @() })
    }
}
Reset-Cenario; Set-Relogio -Desvio 0.1; $Script:Estado.Hora = [pscustomobject]@{ RunId = 'TESTE0000001'; Realizado = $true; ConcluidoEmSeg = 990.0 }
Describe 'Regressao — F5 — RELÓGIO: EVIDÊNCIA COMPROVADA, EXPIRAÇÃO E REFERÊNCIA CAPTURADA' {
    It (Get-RotuloCasoPester -Id 'F5.6' -Nome 'Perfil com último uso no futuro => NÃO confiável') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F5.6' -Tipo Positivo 'Perfil com último uso no futuro => NÃO confiável' { -not (Test-ReferenciaTemporal -Perfis @([pscustomobject]@{ LastUseTime = $Script:RelogioFixoUtc.AddDays(30) })) })
    }
}
Reset-Cenario; $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.MotivoReferenciaTemporal = 'sem prova'
Describe 'Regressao — F5 — RELÓGIO: EVIDÊNCIA COMPROVADA, EXPIRAÇÃO E REFERÊNCIA CAPTURADA' {
    It (Get-RotuloCasoPester -Id 'F5.7' -Nome 'Seleção MANUAL por idade também exige evidência temporal ([RELOGIO])') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F5.7' -Tipo Reproducao 'Seleção MANUAL por idade também exige evidência temporal ([RELOGIO])' { Set-Travas; (Get-Codigos -Perfil $pJoao -Politica 'Manual') -contains 'RELOGIO' })
    }
}
Reset-Cenario; Set-Travas; $Script:Estado.ReferenciaTemporalValidaAteSeg = 5.0; Set-Mock 'Get-SegundosMonotonicos' { return 100.0 }
Describe 'Regressao — F5 — RELÓGIO: EVIDÊNCIA COMPROVADA, EXPIRAÇÃO E REFERÊNCIA CAPTURADA' {
    It (Get-RotuloCasoPester -Id 'F5.8' -Nome 'Evidência aceita mas EXPIRADA => [RELOGIO] na política 365') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F5.8' -Tipo Reproducao 'Evidência aceita mas EXPIRADA => [RELOGIO] na política 365' { (Get-Codigos -Perfil $pJoao -Politica 'Inativos365') -contains 'RELOGIO' })
    }
}
Reset-Cenario
Describe 'Regressao — F5 — RELÓGIO: EVIDÊNCIA COMPROVADA, EXPIRAÇÃO E REFERÊNCIA CAPTURADA' {
    It (Get-RotuloCasoPester -Id 'F5.9' -Nome 'Comparação estrita: exatamente 365 dias NÃO excede; 365 d + 1 s excede') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F5.9' -Tipo Positivo 'Comparação estrita: exatamente 365 dias NÃO excede; 365 d + 1 s excede' {
    (-not (Test-InatividadeExcedida -Uso (New-Uso 365) -Dias 365).Excedida) -and (Test-InatividadeExcedida -Uso (New-Uso (365 + 1 / 86400)) -Dias 365).Excedida })
    }
}
# rc3 (contrato): a âncora é o conjunto coerente {Utc, Seg, Origem, RunId, ValidoAteSeg}.
Reset-Cenario; $Script:RelogioFixoUtc = $null; $Script:ReferenciaTempo = [pscustomobject]@{ Utc = [datetime]::SpecifyKind([datetime]'2026-01-01T00:00:00', 'Utc'); Seg = 0.0; Origem = 'Sincronizacao'; RunId = $Script:Estado.RunId; ValidoAteSeg = [double]::MaxValue }
Set-Mock 'Get-SegundosMonotonicos' { return 60.0 }
Describe 'Regressao — F5 — RELÓGIO: EVIDÊNCIA COMPROVADA, EXPIRAÇÃO E REFERÊNCIA CAPTURADA' {
    It (Get-RotuloCasoPester -Id 'F5.10' -Nome 'Get-AgoraUtc usa a referência UTC capturada + tempo monotônico') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F5.10' -Tipo Regressao 'Get-AgoraUtc usa a referência UTC capturada + tempo monotônico' { (Get-AgoraUtc) -eq [datetime]::SpecifyKind([datetime]'2026-01-01T00:01:00', 'Utc') })
    }
}
$Script:RelogioFixoUtc = [datetime]::SpecifyKind([datetime]'2026-09-25T12:00:00', [DateTimeKind]::Utc); $Script:ReferenciaTempo = $null
Describe 'Regressao — F5 — RELÓGIO: EVIDÊNCIA COMPROVADA, EXPIRAÇÃO E REFERÊNCIA CAPTURADA' {
    It (Get-RotuloCasoPester -Id 'F5.11' -Nome 'Fonte localizada corrompida ("Execu��o Livre") NÃO é fonte de rede') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F5.11' -Tipo Reproducao 'Fonte localizada corrompida ("Execu��o Livre") NÃO é fonte de rede' { -not (Test-FonteHoraDeRede ('Rel{0}gio do Sistema em Execu{0}{0}o Livre' -f [char]0xFFFD)) })
    }
    It (Get-RotuloCasoPester -Id 'F5.12' -Nome 'Fontes de rede reconhecidas: host, host,0x8, IPv4, DC e VM IC; CMOS/Free-running recusados') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F5.12' -Tipo Positivo 'Fontes de rede reconhecidas: host, host,0x8, IPv4, DC e VM IC; CMOS/Free-running recusados' {
    (Test-FonteHoraDeRede 'dc01.corp.local') -and (Test-FonteHoraDeRede 'pool.ntp.org,0x8') -and (Test-FonteHoraDeRede '10.0.0.1') -and
    (Test-FonteHoraDeRede 'VM IC Time Synchronization Provider') -and -not (Test-FonteHoraDeRede 'Local CMOS Clock') -and -not (Test-FonteHoraDeRede 'Free-running System Clock') })
    }
}
Reset-Cenario
Set-Mock 'Test-Path' { [CmdletBinding()] param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath) return $true }
Set-Mock 'Get-ItemProperty' { [CmdletBinding()] param([string]$LiteralPath, [string]$Name) throw (New-Object System.UnauthorizedAccessException('acesso negado')) }
Describe 'Regressao — F5 — RELÓGIO: EVIDÊNCIA COMPROVADA, EXPIRAÇÃO E REFERÊNCIA CAPTURADA' {
    It (Get-RotuloCasoPester -Id 'F5.13' -Nome 'Política do W32Time ilegível => tratada como gerenciada (peers preservados)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F5.13' -Tipo Reproducao 'Política do W32Time ilegível => tratada como gerenciada (peers preservados)' { Test-HoraGerenciadaPorPolitica })
    }
    It (Get-RotuloCasoPester -Id 'F5.14' -Nome 'Decisão pura: limites documentados (300 s / 60 min) e códigos estáveis') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F5.14' -Tipo Regressao 'Decisão pura: limites documentados (300 s / 60 min) e códigos estáveis' {
    $a = [datetime]::UtcNow
    ((Get-DecisaoReferenciaTemporal -AgoraUtc $a -DesvioSeg 299 -DesvioIdadeSeg 0).Codigo -eq 'MEDIDO') -and
    ((Get-DecisaoReferenciaTemporal -AgoraUtc $a -DesvioSeg 301 -DesvioIdadeSeg 0).Codigo -eq 'DESVIO') -and
    ((Get-DecisaoReferenciaTemporal -AgoraUtc $a -SincRealizada $true -SincIdadeSeg 3601).Codigo -eq 'EXPIRADA') -and
    ((Get-DecisaoReferenciaTemporal -AgoraUtc $a).Codigo -eq 'SEM_PROVA') -and
    ((Get-DecisaoReferenciaTemporal -AgoraUtc ([datetime]'2025-06-01')).Codigo -eq 'ATRASADO') })
    }
}

# =============================================================================
Write-Host ''; Write-Host '=== F6 — SFC: EVIDÊNCIA CORRELACIONADA E SESSÃO ÍNTEGRA ===' -ForegroundColor Cyan
$desde = [datetime]'2026-09-25 10:00:00'
function L { param([string]$Hora, [string]$Texto) "2026-09-25 $Hora, Info                  CSI    00000001 [SR] $Texto" }
$sessaoLimpa = @((L '10:00:05' 'Verifying 100 components'), (L '10:00:05' 'Beginning Verify and Repair transaction'), (L '10:09:00' 'Verify complete'))
Describe 'Regressao — F6 — SFC: EVIDÊNCIA CORRELACIONADA E SESSÃO ÍNTEGRA' {
    It (Get-RotuloCasoPester -Id 'F6.1' -Nome 'Código 1 + "[SR] Verify complete" SEM carimbo => NÃO é CONCLUÍDO/SemViolacoes') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F6.1' -Tipo Reproducao 'Código 1 + "[SR] Verify complete" SEM carimbo => NÃO é CONCLUÍDO/SemViolacoes' {
    (Get-ResultadoSfc -Codigo 1 -LinhasCbs @('Info CSI 00000001 [SR] Verify complete') -Desde $desde).Status -ne 'CONCLUÍDO' })
    }
    It (Get-RotuloCasoPester -Id 'F6.2' -Nome 'Código 0 + linha sem carimbo => evidência recusada (não é CONCLUÍDO)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F6.2' -Tipo Reproducao 'Código 0 + linha sem carimbo => evidência recusada (não é CONCLUÍDO)' {
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs @('[SR] Verify complete') -Desde $desde).Status -ne 'CONCLUÍDO' })
    }
    It (Get-RotuloCasoPester -Id 'F6.3' -Nome 'Evidência ANTERIOR à execução é ignorada') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F6.3' -Tipo Positivo 'Evidência ANTERIOR à execução é ignorada' {
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs @('2026-09-24 09:00:00, Info CSI 00000001 [SR] Verify complete') -Desde $desde).Status -ne 'CONCLUÍDO' })
    }
    It (Get-RotuloCasoPester -Id 'F6.4' -Nome 'Evidência de 3 s ANTES do início (tolerância antiga de 5 s) é recusada') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F6.4' -Tipo Reproducao 'Evidência de 3 s ANTES do início (tolerância antiga de 5 s) é recusada' {
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs @('2026-09-25 09:59:57, Info CSI 00000001 [SR] Verify complete') -Desde $desde).Status -ne 'CONCLUÍDO' })
    }
    It (Get-RotuloCasoPester -Id 'F6.5' -Nome 'Sessão parcial (início sem "Verify complete") => não realizado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F6.5' -Tipo Positivo 'Sessão parcial (início sem "Verify complete") => não realizado' {
    $r = Get-ResultadoSfc -Codigo 0 -LinhasCbs @((L '10:00:05' 'Beginning Verify and Repair transaction')) -Desde $desde; (-not $r.Realizado) -and ($r.Status -ne 'CONCLUÍDO') })
    }
    It (Get-RotuloCasoPester -Id 'F6.6' -Nome 'Contraditória: sessão completa + "Cannot repair" => CorrupcaoNaoCorrigida') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F6.6' -Tipo Positivo 'Contraditória: sessão completa + "Cannot repair" => CorrupcaoNaoCorrigida' {
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs @($sessaoLimpa + (L '10:08:00' 'Cannot repair member file [l:10]"x.dll"')) -Desde $desde).Resultado -eq 'CorrupcaoNaoCorrigida' })
    }
    It (Get-RotuloCasoPester -Id 'F6.7' -Nome 'Contraditória: sessão limpa completa com código ≠ 0 => NÃO é CONCLUÍDO (código preservado)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F6.7' -Tipo Reproducao 'Contraditória: sessão limpa completa com código ≠ 0 => NÃO é CONCLUÍDO (código preservado)' {
    (Get-ResultadoSfc -Codigo 2 -LinhasCbs $sessaoLimpa -Desde $desde).Status -ne 'CONCLUÍDO' })
    }
    It (Get-RotuloCasoPester -Id 'F6.8' -Nome '"Repairing 0 components" NÃO é reparo (sessão limpa => SemViolacoes)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F6.8' -Tipo Reproducao '"Repairing 0 components" NÃO é reparo (sessão limpa => SemViolacoes)' {
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs @($sessaoLimpa + (L '10:09:01' 'Repairing 0 components')) -Desde $desde).Resultado -eq 'SemViolacoes' })
    }
    It (Get-RotuloCasoPester -Id 'F6.9' -Nome 'Sessão limpa completa, código 0 => CONCLUÍDO/SemViolacoes') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F6.9' -Tipo Positivo 'Sessão limpa completa, código 0 => CONCLUÍDO/SemViolacoes' {
    $r = Get-ResultadoSfc -Codigo 0 -LinhasCbs $sessaoLimpa -Desde $desde; ($r.Status -eq 'CONCLUÍDO') -and ($r.Resultado -eq 'SemViolacoes') -and $r.Realizado })
    }
    It (Get-RotuloCasoPester -Id 'F6.10' -Nome 'Reparo concluído (arquivo reparado + Verify complete), código 0 => CONCLUÍDO/Corrigido') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F6.10' -Tipo Positivo 'Reparo concluído (arquivo reparado + Verify complete), código 0 => CONCLUÍDO/Corrigido' {
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs @($sessaoLimpa[0], $sessaoLimpa[1], (L '10:05:00' 'Repairing corrupted file \??\C:\Windows\x.dll from store'), $sessaoLimpa[2]) -Desde $desde).Resultado -eq 'Corrigido' })
    }
    It (Get-RotuloCasoPester -Id 'F6.11' -Nome 'Linhas APÓS o fim da execução são descartadas') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F6.11' -Tipo Regressao 'Linhas APÓS o fim da execução são descartadas' {
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs @($sessaoLimpa[0], $sessaoLimpa[1], (L '11:30:00' 'Verify complete')) -Desde $desde -Ate ([datetime]'2026-09-25 10:10:00')).Status -ne 'CONCLUÍDO' })
    }
    It (Get-RotuloCasoPester -Id 'F6.12' -Nome 'Falha de leitura do CBS.log => PARCIAL/Indeterminado mesmo com código 0') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F6.12' -Tipo Regressao 'Falha de leitura do CBS.log => PARCIAL/Indeterminado mesmo com código 0' {
    $r = Get-ResultadoSfc -Codigo 0 -LinhasCbs @() -Desde $desde -FalhaLeituraCbs 'acesso negado'; ($r.Status -eq 'PARCIAL') -and ($r.Resultado -eq 'Indeterminado') })
    }
}
Reset-Cenario; Set-MocksMutacao
Set-Mock 'Test-ReinicializacaoPendente' { [pscustomobject]@{ CBS = $false } }
Set-Mock 'Invoke-OperacaoLonga' { [CmdletBinding()] param($Arquivo, $Argumentos, $Rotulo, $IntervaloProgressoSeg) Add-Chamada "MUT:OperacaoLonga:$Arquivo"
    [pscustomobject]@{ Codigo = 0; Linhas = @(); Saida = ''; ErroInicializacao = $null; Inicio = (Get-Date); Fim = (Get-Date).AddSeconds(1); DuracaoSegundos = 1 } }
Set-Mock 'Get-Content' { [CmdletBinding()] param($LiteralPath, $Tail, $Encoding) throw (New-Object System.UnauthorizedAccessException('CBS.log bloqueado')) }
Set-Mock 'Read-CbsDesdeOffset' { [CmdletBinding()] param($Caminho, $Offset, $CriadoAntes) [pscustomobject]@{ Linhas = @(); Rotacionado = $false; Erro = 'CBS.log bloqueado' } }
Set-Mock 'Get-Item' { [CmdletBinding()] param([string]$LiteralPath, [switch]$Force) throw (New-Object System.UnauthorizedAccessException('negado')) }
$null = Invoke-VerificacaoSfc
Describe 'Regressao — F6 — SFC: EVIDÊNCIA CORRELACIONADA E SESSÃO ÍNTEGRA' {
    It (Get-RotuloCasoPester -Id 'F6.13' -Nome 'Fluxo: CBS.log ilegível => PARCIAL (nunca CONCLUÍDO), código bruto preservado') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'F6.13' -Tipo Positivo 'Fluxo: CBS.log ilegível => PARCIAL (nunca CONCLUÍDO), código bruto preservado' {
    ($Script:Modulos['Arquivos do sistema (SFC)'] -eq 'PARCIAL') -and ($Script:ModulosDetalhe['Arquivos do sistema (SFC)'].CodigoNativo -eq 0) })
    }
}

# =============================================================================
Write-Host ''; Write-Host '=== D — PADRÕES INTERNOS E config.json ===' -ForegroundColor Cyan
Reset-Cenario
$def = Get-DefaultConfig
Describe 'Regressao — D — PADRÕES INTERNOS E config.json' {
    It (Get-RotuloCasoPester -Id 'D1' -Nome 'Padrão: exclusão automática sem backup DESLIGADA') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'D1' -Tipo Reproducao 'Padrão: exclusão automática sem backup DESLIGADA' { $def.ExcluirInativos365SemBackup -eq $false })
    }
    It (Get-RotuloCasoPester -Id 'D2' -Nome 'Padrão: atualização UEFI DESLIGADA') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'D2' -Tipo Reproducao 'Padrão: atualização UEFI DESLIGADA' { $def.PermitirAtualizacaoCertificadosUEFI -eq $false })
    }
    It (Get-RotuloCasoPester -Id 'D3' -Nome 'Padrão: limpeza de Prefetch DESLIGADA') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'D3' -Tipo Reproducao 'Padrão: limpeza de Prefetch DESLIGADA' { $def.LimparPrefetch -eq $false })
    }
}
# rc8 (contrato novo, decisão do solicitante): PerfisInativosADSemBackup nasce LIGADA (política AD
# sem backup por padrão). Ela não arma nenhuma exclusão sozinha: a chave que arma a política AD
# (PermitirRemoverPerfisInativosAD) e todas as demais continuam DESLIGADAS — verificado aqui.
$Script:ExcecoesD4 = @('PerfisInativosADSemBackup')
Describe 'Regressao — D — PADRÕES INTERNOS E config.json' {
    It (Get-RotuloCasoPester -Id 'D4' -Nome 'Todas as chaves destrutivas booleanas nascem DESLIGADAS (config ausente não arma nada); única exceção documentada: PerfisInativosADSemBackup (rc8), que não arma exclusão') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'D4' -Tipo Reproducao 'Todas as chaves destrutivas booleanas nascem DESLIGADAS (config ausente não arma nada); única exceção documentada: PerfisInativosADSemBackup (rc8), que não arma exclusão' {
    (@($Script:Schema.Keys | Where-Object { $Script:Schema[$_].Destrutiva -and $Script:Schema[$_].Tipo -eq 'bool' -and $Script:Schema[$_].Padrao -ne $false -and $Script:ExcecoesD4 -notcontains $_ }).Count -eq 0) -and
    (-not $Script:Schema.Contains('PermitirRemoverPerfisInativosAD') -or $Script:Schema['PermitirRemoverPerfisInativosAD'].Padrao -eq $false) -and
    ($Script:Schema['ExcluirContasLocais'].Padrao -eq $false) })
    }
}
$cfgArq = Join-Path (Split-Path -Parent $ScriptPath) 'Config\config.json'
Describe 'Regressao — D — PADRÕES INTERNOS E config.json' {
    It (Get-RotuloCasoPester -Id 'D5' -Nome 'config.json do pacote é válido (0 erros, nenhuma chave desconhecida)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'D5' -Tipo Positivo 'config.json do pacote é válido (0 erros, nenhuma chave desconhecida)' {
    $Script:Estado.ModoEfetivo = 'Corporativo'; $r = Import-AppConfig -Caminho $cfgArq; $Script:Estado.ModoEfetivo = 'Corporativo'; @($r.Erros).Count -eq 0 })
    }
    It (Get-RotuloCasoPester -Id 'D6' -Nome 'config.json do pacote = padrões internos em TODAS as chaves') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'D6' -Tipo Positivo 'config.json do pacote = padrões internos em TODAS as chaves' {
    $r = Import-AppConfig -Caminho $cfgArq; $dif = @($Script:Schema.Keys | Where-Object { "$(@($r.Config[$_] | ForEach-Object { "$_" } | Sort-Object) -join '|')" -ne "$(@($def[$_] | ForEach-Object { "$_" } | Sort-Object) -join '|')" }); $dif.Count -eq 0 })
    }
    It (Get-RotuloCasoPester -Id 'D7' -Nome 'config.json declara explicitamente as chaves de segurança como false (7.3.4+: as antigas travas de exclusão são legadas e NÃO ficam no arquivo)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'D7' -Tipo Reproducao 'config.json declara explicitamente as chaves de segurança como false (7.3.4+: as antigas travas de exclusão são legadas e NÃO ficam no arquivo)' {
    $j = Get-Content -LiteralPath $cfgArq -Raw -Encoding UTF8 | ConvertFrom-Json
    $travas = @('PermitirPoliticaLocal180', 'PermitirPoliticaAD9Meses', 'PermitirPoliticaLocal365', 'PermitirRemoverContaLocal', 'ExcluirContasLocais')
    # 7.5 — as chaves que ARMAM exclusão são as das regras; as LEGADAS não ficam no config.json entregue
    # 7.3.4 — sem travas (decisão do usuário): essas chaves viraram LEGADAS e também saíram do arquivo entregue
    $armam = if ($Script:Desde734) { @($travas | Where-Object { $j.PSObject.Properties[$_] }).Count -eq 0 } else { @($travas | Where-Object { $j.$_ -ne $false }).Count -eq 0 }
    $armam -and ($j.VersaoConfig -eq 2) -and ($null -eq $j.PSObject.Properties['ExcluirInativos365SemBackup']) -and
    ($j.PermitirAtualizacaoCertificadosUEFI -eq $false) -and ($j.LimparPrefetch -eq $false) })
    }
}

# =============================================================================
Write-Host ''; Write-Host '=== T — CONTRATO DE TAREFAS ===' -ForegroundColor Cyan
Describe 'Regressao — T — CONTRATO DE TAREFAS' {
    It (Get-RotuloCasoPester -Id 'T1' -Nome "'ExclusaoUsuarios' é recusada (sem conversão silenciosa)") {
        Assert-CasoPester (Test-Caso -PassThru -Id 'T1' -Tipo Reproducao "'ExclusaoUsuarios' é recusada (sem conversão silenciosa)" { @((Get-TarefasNormalizadas -Entrada @('ExclusaoUsuarios')).Erros).Count -gt 0 })
    }
    It (Get-RotuloCasoPester -Id 'T2' -Nome "'ExcluirInativos365' e 'AuditoriaUsuarios' continuam válidas") {
        Assert-CasoPester (Test-Caso -PassThru -Id 'T2' -Tipo Positivo "'ExcluirInativos365' e 'AuditoriaUsuarios' continuam válidas" { @((Get-TarefasNormalizadas -Entrada @('ExcluirInativos365;AuditoriaUsuarios')).Erros).Count -eq 0 })
    }
}
Reset-Cenario; Set-Travas
foreach ($f in 'Start-SystemDiagnostics', 'Sync-SystemTime', 'Clear-WindowsTemp', 'Clear-Prefetch', 'Clear-UserTemp', 'Clear-BrowserCaches', 'Invoke-GestaoUsuarios', 'Invoke-PoliticaInativos365', 'Start-ServicingSistema', 'Invoke-AtualizacaoCertificadosUEFI', 'Invoke-DiagnosticoVolume', 'Invoke-ReparoImagemDism', 'Invoke-VerificacaoSfc', 'Invoke-ComponentesDism') {
    Set-Mock $f ([scriptblock]::Create("[CmdletBinding()] param([Parameter(ValueFromRemainingArguments = `$true)]`$Resto) Add-Chamada 'Tarefa:$f'"))
}
$Tarefas = @('Tudo'); Start-CorporateRun; $Tarefas = @()
Describe 'Regressao — T — CONTRATO DE TAREFAS' {
    It (Get-RotuloCasoPester -Id 'T3' -Nome "'Tudo' não inclui exclusão, servicing nem atualização UEFI") {
        Assert-CasoPester (Test-Caso -PassThru -Id 'T3' -Tipo Positivo "'Tudo' não inclui exclusão, servicing nem atualização UEFI" {
    ((Get-Chamadas 'Tarefa:Invoke-PoliticaInativos365') -eq 0) -and ((Get-Chamadas 'Tarefa:Start-ServicingSistema') -eq 0) -and ((Get-Chamadas 'Tarefa:Invoke-AtualizacaoCertificadosUEFI') -eq 0) -and
    ((Get-Chamadas 'Tarefa:Clear-UserTemp') -eq 1) -and ((Get-Chamadas 'Tarefa:Invoke-GestaoUsuarios') -eq 1) })
    }
}

# =============================================================================
Write-Host ''; Write-Host '=== A — AUDITORIA E SIMULAÇÃO SEM MUTAÇÃO ===' -ForegroundColor Cyan
Reset-Cenario; Set-Travas; $Script:Config.PermitirAtualizacaoCertificadosUEFI = $true; $Script:Config.CriarBackupPerfil = $false
Set-MocksPolitica -Perfis @((New-Perfil $SID_JOAO 'joao')); Set-MocksMutacao
Reset-Mock 'Remove-UserProfileControlled'; Reset-Mock 'Remove-ContaLocalSemPerfil'   # fluxo REAL de exclusão
Set-Mock 'Start-SystemDiagnostics' { [CmdletBinding()] param([switch]$Forcar, $Origem) Add-Chamada 'Diag' }
Set-Mock 'Get-NavegadoresInstalados' { return @() }
Set-Mock 'Get-PerfisNoDisco' { return @() }
Set-Mock 'Measure-FolderSafely' { [CmdletBinding()] param($Caminho, $Nivel, $NivelMaximo) [pscustomobject]@{ Arquivos = 0; Bytes = 0.0; Inacessiveis = 0 } }
Set-Mock 'Invoke-GestaoUsuarios' { [CmdletBinding()] param([switch]$SomenteAuditoria) Add-Chamada 'Gestao' }
$Script:Estado.ModoEfetivo = 'Auditoria'; $Script:Estado.DestrutivoBloqueado = $true
Start-Audit
Describe 'Regressao — A — AUDITORIA E SIMULAÇÃO SEM MUTAÇÃO' {
    It (Get-RotuloCasoPester -Id 'A1' -Nome 'Auditoria (travas ligadas, alvo elegível): nenhuma mutação') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'A1' -Tipo Positivo 'Auditoria (travas ligadas, alvo elegível): nenhuma mutação' { (Get-Chamadas 'MUT:*') -eq 0 })
    }
}
Reset-Cenario; Set-Travas; $Script:Config.PermitirAtualizacaoCertificadosUEFI = $true
Set-MocksPolitica -Perfis @((New-Perfil $SID_JOAO 'joao')); Set-UEFI
Reset-Mock 'Remove-UserProfileControlled'; Reset-Mock 'Remove-ContaLocalSemPerfil'
Set-Mock 'Start-SystemDiagnostics' { [CmdletBinding()] param([switch]$Forcar, $Origem) Add-Chamada 'Diag' }
Set-Mock 'Start-Cleanup' { [CmdletBinding()] param([switch]$Rapida) Add-Chamada 'Limpeza' }
Set-Mock 'Sync-SystemTime' { [CmdletBinding()] param($Origem, [switch]$ForcarNovaTentativa) Add-Chamada 'Sync' }
Set-Mock 'Get-VolumeDoWindows' { [pscustomobject]@{ Letra = 'C:'; SistemaArquivos = 'NTFS' } }
Set-Mock 'Test-ReinicializacaoPendente' { [pscustomobject]@{ CBS = $false } }
Set-Mock 'Invoke-GestaoUsuarios' { [CmdletBinding()] param([switch]$SomenteAuditoria) Add-Chamada 'Gestao' }
$Script:RegChaves["HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$SID_JOAO"] = [pscustomobject]@{ ProfileImagePath = (Join-Path $Script:RaizPerfis 'joao') }
Set-RotaCim 'Win32_Process' { param($f) @() }
Set-RotaCim 'Win32_UserAccount' { param($f) @([pscustomobject]@{ SID = $SID_JOAO; Name = 'joao' }) }
$Script:Estado.ModoEfetivo = 'Interativo'
Start-Simulation
Describe 'Regressao — A — AUDITORIA E SIMULAÇÃO SEM MUTAÇÃO' {
    It (Get-RotuloCasoPester -Id 'A2' -Nome 'Simulação completa (travas ligadas, UEFI permitido, alvo elegível): nenhuma mutação') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'A2' -Tipo Positivo 'Simulação completa (travas ligadas, UEFI permitido, alvo elegível): nenhuma mutação' { (Get-Chamadas 'MUT:*') -eq 0 })
    }
}
Reset-Cenario; Set-Travas -P365 $false; Set-MocksMutacao
$bkp = Join-Path $Script:H.TmpBase 'backup_nao_criar'
$Script:Config.CriarBackupPerfil = $true; $Script:Config.DestinoBackup = $bkp; $Script:Estado.Simulacao = $true; $Script:Estado.ModoEfetivo = 'Interativo'
# 7.5 — backup só na regra Local >180 dias (chave própria); o dublê da revalidação aceita -Regra e devolve uso de 200 dias.
# Sem isso o executor falhava na ligação do parâmetro ANTES do backup e o caso passava sem exercitá-lo.
$Script:Config.PermitirPoliticaLocal180 = $true
$uB = [pscustomobject]@{ Nome = 'joao'; SID = $SID_JOAO; Perfil = (New-Perfil $SID_JOAO 'joao').LocalPath; Tipo = 'Local'; ContaLocal = $true }
Set-Mock 'Invoke-RevalidacaoImediata' { [CmdletBinding()] param($Usuario, [int]$Dias, [string]$Regra) [pscustomobject]@{ Perfil = $null; Processos = @(); Uso = (New-Uso 200); Tipo = 'Local'; ContasLocais = @{} } }
Set-Mock 'Remove-OrphanProfileRegistry' { [CmdletBinding()] param($Usuario) return $true }
Set-RotaCim 'Win32_LogicalDisk' { param($f) [pscustomobject]@{ FreeSpace = 1TB; FileSystem = 'NTFS' } }
$tempOriginal = $env:TEMP; $env:TEMP = Join-Path $Script:H.TmpBase 'temp_falso'
try { $null = Remove-UserProfileControlled -Usuario $uB -Dias 180 -Politica 'Manual' } finally { $env:TEMP = $tempOriginal }
Describe 'Regressao — A — AUDITORIA E SIMULAÇÃO SEM MUTAÇÃO' {
    It (Get-RotuloCasoPester -Id 'A3' -Nome 'Simulação com backup obrigatório NÃO cria a pasta de destino nem grava arquivo de teste (7.3.4+: Local >180 dias sem backup — o backup nunca é alcançado)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'A3' -Tipo Reproducao 'Simulação com backup obrigatório NÃO cria a pasta de destino nem grava arquivo de teste (7.3.4+: Local >180 dias sem backup — o backup nunca é alcançado)' {
    # 7.5 — e o backup em simulação foi de fato ALCANÇADO (antes o caso passava sem chegar a ele)
    # 7.3.4 — sem backup (decisão do usuário): a simulação passa pela regra SEM backup e nunca chega à cópia
    $logJ = (@($Script:Log) -join "`n")
    (-not (Microsoft.PowerShell.Management\Test-Path -LiteralPath $bkp)) -and ((Get-Chamadas 'MUT:*') -eq 0) -and
    $(if ($Script:Desde734) { ($logJ -match 'SEM BACKUP \(BackupRealizado=false') -and ($logJ -notmatch 'Backup verificado seria criado') } else { $logJ -match '\[SIMULAÇÃO\] Backup verificado seria criado' }) })
    }
}

# =============================================================================
Write-Host ''; Write-Host '=== S — INVENTÁRIO DE SESSÕES ===' -ForegroundColor Cyan
Reset-Cenario; Set-Travas; $Script:Ambiente.SessoesCompleto = $false
Describe 'Regressao — S — INVENTÁRIO DE SESSÕES' {
    It (Get-RotuloCasoPester -Id 'S1' -Nome 'Inventário de sessões incompleto => [SESSAO_INDET] (não é "nenhuma sessão")') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'S1' -Tipo Reproducao 'Inventário de sessões incompleto => [SESSAO_INDET] (não é "nenhuma sessão")' { (Get-Codigos -Perfil $pJoao -Politica 'Inativos365') -contains 'SESSAO_INDET' })
    }
}
Reset-Cenario
Set-RotaCim 'Win32_LogonSession' { param($f) throw 'WMI indisponível' }
Set-Mock 'Get-SessoesQueryUser' { return @() }
Describe 'Regressao — S — INVENTÁRIO DE SESSÕES' {
    It (Get-RotuloCasoPester -Id 'S2' -Nome 'Falha em Win32_LogonSession => inventário de sessões INCOMPLETO') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'S2' -Tipo Regressao 'Falha em Win32_LogonSession => inventário de sessões INCOMPLETO' { -not (Get-InventarioSessoes).Completo })
    }
}
Reset-Cenario
Set-RotaCim 'Win32_LogonSession' { param($f) @([pscustomobject]@{ LogonId = 7; LogonType = 2 }) }
Set-Mock 'Get-CimAssociatedInstance' { [CmdletBinding()] param($InputObject, $ResultClassName) @([pscustomobject]@{ Name = 'joao'; SID = $SID_JOAO }) }
Set-Mock 'Get-SessoesQueryUser' { return @() }
$invS = Get-InventarioSessoes
Describe 'Regressao — S — INVENTÁRIO DE SESSÕES' {
    It (Get-RotuloCasoPester -Id 'S3' -Nome 'Sessão CIM resolvida por SID => completo e listada') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'S3' -Tipo Regressao 'Sessão CIM resolvida por SID => completo e listada' { $invS.Completo -and (@($invS.Sessoes | Where-Object { $_.SID -eq $SID_JOAO }).Count -eq 1) })
    }
}

# =============================================================================
Write-Host ''; Write-Host '=== P — PASTA DE LOG CONTROLADA ===' -ForegroundColor Cyan
Describe 'Regressao — P — PASTA DE LOG CONTROLADA' {
    It (Get-RotuloCasoPester -Id 'P1' -Nome 'Dono administrativo sem gravação ampla => controlada') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'P1' -Tipo Regressao 'Dono administrativo sem gravação ampla => controlada' { (Get-DecisaoPastaControlada -DonoSid 'S-1-5-32-544' -Regras @([pscustomobject]@{ Sid = 'S-1-5-32-545'; Direitos = 0x1200A9; Tipo = 'Allow' })).Controlada })
    }
    It (Get-RotuloCasoPester -Id 'P2' -Nome 'Usuários com gravação ou dono comum => NÃO controlada (situação medida na 7.3.0)') {
        Assert-CasoPester (Test-Caso -PassThru -Id 'P2' -Tipo Regressao 'Usuários com gravação ou dono comum => NÃO controlada (situação medida na 7.3.0)' {
    (-not (Get-DecisaoPastaControlada -DonoSid 'S-1-5-32-544' -Regras @([pscustomobject]@{ Sid = 'S-1-5-32-545'; Direitos = 0x116; Tipo = 'Allow' })).Controlada) -and
    (-not (Get-DecisaoPastaControlada -DonoSid 'S-1-5-21-1-1-1-1001' -Regras @()).Controlada) })
    }
}

if ($env:OS -eq 'Windows_NT') {
    # Leitura REAL de ACL, só da pasta temporária da sandbox (criada por este usuário).
    $pastaAcl = Join-Path $Script:H.TmpBase 'acl_usuario'
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $pastaAcl -Force | Out-Null
    Describe 'Regressao — P — PASTA DE LOG CONTROLADA' {
        It (Get-RotuloCasoPester -Id 'P3' -Nome 'ACL real: pasta criada por usuário comum é detectada como NÃO controlada') {
            Assert-CasoPester (Test-Caso -PassThru -Id 'P3' -Tipo Regressao 'ACL real: pasta criada por usuário comum é detectada como NÃO controlada' { (Test-PastaControlada -Caminho $pastaAcl).Controlada -eq $false })
        }
    }
    # %ProgramData% redirecionado para a sandbox: ACL protegida só em pasta recém-criada por processo elevado.
    Reset-Cenario
    Describe 'Regressao — P — PASTA DE LOG CONTROLADA' {
        It (Get-RotuloCasoPester -Id 'P4' -Nome 'ProgramData: pastas criadas agora (elevado) recebem ACL protegida; preexistentes não são alteradas') {
            Assert-CasoPester (Test-Caso -PassThru -Id 'P4' -Tipo Regressao 'ProgramData: pastas criadas agora (elevado) recebem ACL protegida; preexistentes não são alteradas' {
        $pdOriginal = $env:ProgramData; $env:ProgramData = Join-Path $Script:H.TmpBase 'ProgramData'
        Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $env:ProgramData -Force | Out-Null
        Set-Mock 'Set-Acl' { [CmdletBinding()] param($LiteralPath, $AclObject) Add-Chamada "Set-Acl:$LiteralPath" }
        try {
            Use-Original 'Set-AclPastaControlada'   # lógica REAL; só o Set-Acl é simulado
            $p1 = Initialize-PastaProgramData -Subpasta 'Logs'; $n1 = Get-Chamadas 'Set-Acl:*'
            Clear-Chamadas
            $p2 = Initialize-PastaProgramData -Subpasta 'Logs'; $n2 = Get-Chamadas 'Set-Acl:*'
        } finally { $env:ProgramData = $pdOriginal }
        [bool](($p1 -and (Test-Path -LiteralPath $p1)) -and ($n1 -eq 2) -and ($n2 -eq 0) -and ($p2 -eq $p1)) })
        }
    }
    Reset-Cenario
    Describe 'Regressao — P — PASTA DE LOG CONTROLADA' {
        It (Get-RotuloCasoPester -Id 'P5' -Nome 'Sem elevação a ferramenta não altera ACL') {
            Assert-CasoPester (Test-Caso -PassThru -Id 'P5' -Tipo Regressao 'Sem elevação a ferramenta não altera ACL' {
        Set-Mock 'Test-Administrator' { return $false }
        $pdOriginal = $env:ProgramData; $env:ProgramData = Join-Path $Script:H.TmpBase 'ProgramData2'
        Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $env:ProgramData -Force | Out-Null
        Set-Mock 'Set-Acl' { [CmdletBinding()] param($LiteralPath, $AclObject) Add-Chamada "Set-Acl:$LiteralPath" }
        try { Use-Original 'Set-AclPastaControlada'; $null = Initialize-PastaProgramData -Subpasta 'Logs' } finally { $env:ProgramData = $pdOriginal }
        (Get-Chamadas 'Set-Acl:*') -eq 0 })
        }
    }

    Write-Host ''; Write-Host '=== E — DECODIFICAÇÃO DA SAÍDA NATIVA (OEM) ===' -ForegroundColor Cyan
    Reset-Cenario
    $Script:EncDepois = $null; $Script:REco = $null
    Describe 'Regressao — E — DECODIFICAÇÃO DA SAÍDA NATIVA (OEM)' {
        It (Get-RotuloCasoPester -Id 'E1' -Nome 'Saída do cmd.exe com acentos decodificada corretamente com console em UTF-8 (o cmd respeita a página 65001)') {
            Assert-CasoPester (Test-Caso -PassThru -Id 'E1' -Tipo Positivo 'Saída do cmd.exe com acentos decodificada corretamente com console em UTF-8 (o cmd respeita a página 65001)' {
        Use-Original 'Invoke-NativeCommand'
        $encAntes = [Console]::OutputEncoding
        try {
            try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }   # como Initialize-Application faz
            $Script:REco = Invoke-NativeCommand -Arquivo 'cmd.exe' -Argumentos @('/d', '/c', 'echo Relógio de Execução')
            $Script:EncDepois = [Console]::OutputEncoding.CodePage
        } finally { try { [Console]::OutputEncoding = $encAntes } catch { } }
        "$($Script:REco.Saida)".Trim() -ceq 'Relógio de Execução' })
        }
        It (Get-RotuloCasoPester -Id 'E2' -Nome 'Codificação do console é restaurada após a chamada nativa') {
            Assert-CasoPester (Test-Caso -PassThru -Id 'E2' -Tipo Regressao 'Codificação do console é restaurada após a chamada nativa' { $Script:EncDepois -eq 65001 })
        }
    
        # O w32tm IGNORA a página 65001 e escreve na página OEM: com o console em
        # UTF-8 (como a ferramenta configura) os acentos viravam U+FFFD na 7.3.0.
        # Consulta SOMENTE LEITURA (não altera relógio nem serviço). Em Windows sem
        # acentos na mensagem (ex.: en-US) o caso passa trivialmente.
        It (Get-RotuloCasoPester -Id 'E3' -Nome 'w32tm /query /status decodificado sem caractere de substituição (U+FFFD) com console em UTF-8') {
            Assert-CasoPester (Test-Caso -PassThru -Id 'E3' -Tipo Reproducao 'w32tm /query /status decodificado sem caractere de substituição (U+FFFD) com console em UTF-8' {
        Use-Original 'Invoke-NativeCommand'
        $encAntes = [Console]::OutputEncoding
        try {
            try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
            $rW = Invoke-NativeCommand -Arquivo 'w32tm.exe' -Argumentos @('/query', '/status')
        } finally { try { [Console]::OutputEncoding = $encAntes } catch { } }
        ("$($rW.Saida)".Length -gt 0) -and -not ("$($rW.Saida)".Contains([string][char]0xFFFD)) })
        }
    }
}
# =============================================================================
Remove-SandboxTmp
$null = Write-ResumoSuite -ArquivoResultado $ArquivoResultado
