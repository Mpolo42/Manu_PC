#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da rc8: backup por política (decisões do solicitante), proteção de
    contas administrativas/privilegiadas, IP na tela e remoção de pasta E chave
    ProfileList. Portátil: somente mocks, espiões e dados FICTÍCIOS.

.DESCRIPTION
    Grupos:
      Z1  backup: exclusão assistida (inativos há mais de DiasInatividade=180)
          SÓ com backup verificado; política AD de 9 meses SEM backup por
          padrão (PerfisInativosADSemBackup=true; false exige backup); política
          de 365 dias inalterada (sem backup);
      Z2  administradores e privilegiados NUNCA removidos: grupos locais
          privilegiados (Administradores, Power Users, Operadores de contas/
          servidor/impressão/backup, Hyper-V), direto ou aninhado; contas de
          domínio com adminCount=1 no AD em TODAS as políticas; privilégio não
          verificável => perfil preservado; consulta só para quem nada mais
          bloqueia; revalidação refaz a consulta;
      Z3  IP da máquina: campo do cabeçalho, lista completa nos detalhes,
          coleta local (sem rede) na inicialização e na opção 7 — nunca ao
          redesenhar;
      Z4  remoção: Win32_UserProfile.Delete (pasta + ProfileList), limpeza da
          chave residual SÓ quando confere e a pasta sumiu, e sucesso só com
          pasta, chave e registro do perfil ausentes.
    Tipos: Reproducao (falha na 7.4.0-rc7), Regressao (contrato novo da rc8),
    Positivo (guarda), Contrato (estrutura verificada pelo parser).

.EXAMPLE
    .\Invoke-TestesRevisaoRc8.ps1
    .\Invoke-TestesRevisaoRc8.ps1 -ScriptPath <rc7>\Manutencao-Windows.ps1
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('Z1', 'Z2', 'Z3', 'Z4'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'RevisaoRc8'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('Z1', 'Z2', 'Z3', 'Z4') -Solicitados $Grupos
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwrc8'
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
Write-Host ("Script: {0} | importação: {1} | PowerShell {2}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }
$Script:TemRc8 = (Test-FuncaoExiste 'Get-PrivilegioContaAD') -and (Test-FuncaoExiste 'ConvertTo-CampoIP')

$Script:RaizPerfis = Join-Path $Script:H.TmpBase 'Users'
Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $Script:RaizPerfis -Force | Out-Null
$T0 = [datetime]::SpecifyKind([datetime]'2026-09-28T12:00:00', [DateTimeKind]::Utc)
$SID_D = 'S-1-5-21-7-7-7-1100'; $SID_L = 'S-1-5-21-1-1-1-1005'
# 7.3.4 — contrato POR RELEASE (decisão do usuário: exclusão de perfis sem travas e SEM BACKUP, Local >180 dias inclusive):
# até a 7.3.3 vale o contrato antigo dos casos marcados "7.3.4+"; a partir da 7.3.4-sem-travas, o novo (Test-ReleaseAtualDesde)
$Script:Desde734 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.4-sem-travas'
$ADM_OK = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
function New-DepsZ { [pscustomobject]@{ PorSid = @{}; NaoResolvidos = @(); Completo = $true; Mapa = @{}
    Fontes = [ordered]@{ Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null }
                         Tarefas  = [pscustomobject]@{ Nome = 'Tarefas';  Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null } } } }
$Script:RotasCim = @{}
function Set-RotaCim { param([string]$Chave, [scriptblock]$Corpo) $Script:RotasCim[$Chave] = $Corpo }
$Script:MockCim = {
    [CmdletBinding()] param([string]$ClassName, [string]$Filter, [string]$Namespace, [string]$Query)
    $chave = if ($Query) { 'QUERY' } else { $ClassName }
    if ($Script:RotasCim.ContainsKey($chave)) { return (& $Script:RotasCim[$chave] $Filter $Namespace $Query) }
    Register-Violacao 'Get-CimInstance' "classe não roteada: $chave"; throw "Get-CimInstance não roteado no teste: $chave"
}
$Script:StatsIniciais = @{}; foreach ($k in @($Script:Stats.Keys)) { $Script:StatsIniciais[$k] = $Script:Stats[$k] }
function Reset-Cenario {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear(); $Script:RotasCim = @{}
    foreach ($k in @($Script:StatsIniciais.Keys)) { $Script:Stats[$k] = $Script:StatsIniciais[$k] }
    $Script:Modulos.Clear(); $Script:ModulosDetalhe.Clear()
    $Script:Config = Get-DefaultConfig
    $Script:Estado.RunId = 'TESTE0000008'; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.Cancelado = $false; $Script:Estado.PoliticaAtiva = 'Manual'
    $Script:ContasLocaisCompleto = $true
    $Script:RelogioFixoUtc = $T0; Set-EvidenciaTemporalTeste -Utc $T0
    $Script:Ambiente = [pscustomobject]@{ Computador = 'PC-TESTE'; Administrador = $true; UsuarioSID = 'S-1-5-21-9-9-9-1001'; PartOfDomain = $true; DominioDNS = 'empresa.exemplo'
                                          IngressoVerificado = $true; Sessoes = @(); SessoesCompleto = $true; SessoesResumo = 'nenhuma detectada' }
}
function Set-Autorizado { param([bool]$Backup = $true)
    $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirRemoverPerfilDominio = $true; $Script:Config.PermitirRemoverPerfisInativosAD = $true
    $Script:Config.ExcluirInativos365SemBackup = $true; $Script:Config.PermitirPoliticaLocal365 = $true; $Script:Config.PermitirPoliticaAD9Meses = $true; $Script:Config.PermitirPoliticaLocal180 = $true; $Script:Config.PermitirRemoverContaLocal = $true   # 7.5: cada regra tem chave PRÓPRIA (a legada não autoriza) e identidade local exige PermitirRemoverContaLocal
    $Script:Config.CriarBackupPerfil = $Backup; $Script:Config.DestinoBackup = $(if ($Backup) { Join-Path $Script:H.TmpBase 'backup' } else { '' }) }
function Get-Cod { param([string]$Sid = $SID_L, [string]$Politica = 'Manual', $Admins = $ADM_OK, [hashtable]$Contas = @{ $SID_L = [pscustomobject]@{ Nome = 'joao'; Desabilitada = $false; Bloqueada = $false; LastLogon = $null } }, $PrivilegioAD = $null, $EvidenciaAD = $null, $Limite = $null, [int]$DiasUso = 0)
    $p = [pscustomobject]@{ SID = $Sid; LocalPath = (Join-Path $Script:RaizPerfis 'perfil'); Special = $false; Loaded = $false }
    # 7.5 — com a PRECEDÊNCIA (Local365 > AD9Meses > Local180) o uso de 400 dias é da Local >365 dias;
    # a Manual (= Local >180 dias) usa 200 dias para continuar sendo a regra efetiva do perfil
    if ($DiasUso -le 0) { $DiasUso = $(if ($Politica -eq 'Manual') { 200 } else { 400 }) }
    $uso = [pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = $T0.AddDays(-$DiasUso); FonteConfiavel = 'teste'; DiasInatividadeExato = $DiasUso; DiasInatividade = $DiasUso }
    $a = @{ Perfil = $p; Admins = $Admins; ContasLocais = $Contas; MachineSid = 'S-1-5-21-1-1-1'; Uso = $uso; Dias = $(if ($Politica -eq 'Inativos365') { 365 } else { 180 }); Politica = $Politica; Dependencias = (New-DepsZ) }
    if ((Get-Command Test-ProtectedUser).Parameters.ContainsKey('PrivilegioAD')) { $a.PrivilegioAD = $PrivilegioAD }
    if ($Politica -eq 'Inativos9MesesAD') { $a.EvidenciaAD = $EvidenciaAD; $a.LimiteUtc = $Limite }
    @(Get-CodigosMotivo @(Test-ProtectedUser @a)) }
$SEMPRIV = [pscustomobject]@{ Privilegiada = $false; Motivo = 'adminCount ausente/0' }

# ---- executor com espiões (mutação contada; nenhuma operação real) ----
function Invoke-ExecutorZ {
    param([string]$Politica, [string]$Tipo = 'Domínio', [bool]$ChaveResta = $false, [bool]$RevalidacaoReal = $false)
    $Script:PerfilZ = [pscustomobject]@{ SID = $SID_D; LocalPath = (Join-Path $Script:RaizPerfis 'maria.EMPRESA'); Special = $false; Loaded = $false; LastUseTime = $T0.AddDays(-400) }
    $Script:PerfisZ = New-Object System.Collections.ArrayList; [void]$Script:PerfisZ.Add($Script:PerfilZ)
    $Script:ChaveRestaZ = $ChaveResta
    if (-not $RevalidacaoReal) {
        Set-Mock 'Invoke-RevalidacaoImediata' { param($Usuario, [int]$Dias) Add-Chamada 'Revalidacao'
            [pscustomobject]@{ Perfil = $Script:PerfilZ; Processos = @(); Uso = $null; Tipo = $Usuario.Tipo; ContasLocais = @{}; EvidenciaAD = $null; LimiteUtc = $null } }
    }
    Set-Mock 'Backup-UserProfile' { param($Usuario) Add-Chamada 'Backup'; if ($Script:Config.CriarBackupPerfil) { $Script:Stats.BackupsCriados++ }; $true }
    Set-RotaCim 'Win32_UserProfile' { param($f) @($Script:PerfisZ | Where-Object { "$f" -match [regex]::Escape($_.SID) }) }
    Set-RotaCim 'Win32_UserAccount' { param($f) @() }
    Set-Mock 'Get-CimInstance' $Script:MockCim
    Set-Mock 'Remove-CimInstance' { [CmdletBinding()] param($InputObject) Add-Chamada 'MUT:Remove-CimInstance'; $Script:PerfisZ.Clear() }
    Set-Mock 'Remove-LocalUser' { [CmdletBinding()] param($SID, $Name) Add-Chamada 'MUT:Remove-LocalUser' }
    Set-Mock 'Remove-OrphanProfileRegistry' { param($Usuario) Add-Chamada 'ProfileList'; $true }
    Set-Mock 'Test-Path' { param([string]$LiteralPath, [string]$Path) $c = if ($LiteralPath) { $LiteralPath } else { $Path }; if ($c -match 'ProfileList') { return $Script:ChaveRestaZ }; return $false }
    Set-Mock 'Test-Administrator' { $true }
    $u = [pscustomobject]@{ Nome = 'maria.EMPRESA'; SID = $SID_D; Perfil = $Script:PerfilZ.LocalPath; Tipo = $Tipo; ContaLocal = ($Tipo -eq 'Local') }
    return (& { Remove-UserProfileControlled -Usuario $u -Dias 180 -Politica $Politica } 6> $null)
}
function Get-LogZ { return (@($Script:Log) -join "`n") }

# =============================================================================
if (Test-Grupo 'Z1') {
Write-Host ''; Write-Host '=== Z1 — BACKUP POR POLÍTICA ===' -ForegroundColor Cyan

# 7.5 — a exclusão assistida virou a regra Local >180 dias: o backup é da REGRA (DestinoBackup
# obrigatório); CriarBackupPerfil (legada) não liga nem desliga nada.
Test-Caso -Id 'Z1.1' -Tipo Reproducao 'Local >180 dias (antiga exclusão assistida) sem DestinoBackup => [BACKUP] na autorização e na decisão; com destino => liberada, mesmo com CriarBackupPerfil=false (7.3.4+: sem backup — liberada também sem destino, nenhum [BACKUP])' {
    Reset-Cenario; Set-Autorizado -Backup $false
    $sem = @((Get-DecisaoAutorizacaoExclusao -Politica 'Manual' -Tipo 'Local').Motivos)
    $cSem = Get-Cod -Politica 'Manual'
    Set-Autorizado -Backup $true; $Script:Config.CriarBackupPerfil = $false
    $com = @((Get-DecisaoAutorizacaoExclusao -Politica 'Manual' -Tipo 'Local').Motivos)
    if ($Script:Desde734) { ($sem.Count -eq 0) -and ($cSem -notcontains 'BACKUP') -and ($cSem.Count -eq 0) -and ($com.Count -eq 0) -and (@(Get-Cod -Politica 'Manual').Count -eq 0) }
    else { (@($sem | Where-Object { $_ -match '^\[BACKUP\]' }).Count -eq 1) -and ($cSem -contains 'BACKUP') -and ($com.Count -eq 0) -and (@(Get-Cod -Politica 'Manual').Count -eq 0) } }
# 7.5 — sem destino de backup a Local >180 dias não é autorizada: no menu a opção SÓ AVALIA
# (tabela exibida, nada selecionável, nada removido) e o log diz o motivo [BACKUP].
Test-Caso -Id 'Z1.2' -Tipo Reproducao 'Local >180 dias sem backup configurado (menu): só avaliação — tabela exibida, NENHUM alvo selecionável, zero remoções, motivo [BACKUP] no log (7.3.4+: sem backup — a opção entra em modo de REMOÇÃO; sem alvo autorizado nada é removido)' {
    Reset-Cenario; Set-Autorizado -Backup $false; $Script:Silencioso = $false
    Set-Mock 'Get-AvaliacaoPerfis' { param($Escopo, [switch]$ConsultarAD, $Origem, $Modo) Add-Chamada "Avaliacao:${Escopo}:${Modo}"
        [pscustomobject]@{ Escopo = $Escopo; Modo = $Modo; Falha = $null; ADConsultado = $true; StatusConsultaAD = 'Completa'; ReferenciaVigente = $true; Contadores = (Get-ContadoresPlano @())
            Itens = @([pscustomobject]@{ Nome = 'joao'; SID = $SID_L; Caminho = 'x'; Tipo = 'Local'; SemPerfil = $false; Regra = 'Local180'; Estado = 'NaoAutorizado'; Backup = 'Obrigatorio'; Motivos = @('[BACKUP] x'); Acao = 'nenhuma'; Selecionado = $false }) } }
    Set-Mock 'Show-UserTable' { param($Usuarios, [switch]$Detalhado, $Plano, [switch]$Resultado) Add-Chamada 'Tabela' }
    Set-Mock 'Show-UserSelection' { param($Usuarios, $Plano) Add-Chamada 'Selecao'; @() }
    Set-Mock 'Remove-UserProfileControlled' { param($Usuario, $Dias, $Politica, $Decisao) Add-Chamada 'Remover' ; $true }
    try { & { Invoke-GestaoUsuarios } *> $null } finally { $Script:Silencioso = $true }
    if ($Script:Desde734) {
        # o item do dublê da avaliação continua NaoAutorizado: nada selecionável nem removido — mas a opção NÃO é bloqueada pela falta de backup
        ((Get-Chamadas 'Selecao') -eq 0) -and ((Get-Chamadas 'Remover') -eq 0) -and ((Get-Chamadas 'Tabela') -eq 1) -and ((Get-Chamadas 'Avaliacao:Local180:Remocao') -eq 1) -and
        ("$($Script:Modulos['Perfis de usuário'])" -eq 'CONCLUÍDO') -and ((Get-LogZ) -notmatch 'Remoção BLOQUEADA') }
    else {
        ((Get-Chamadas 'Selecao') -eq 0) -and ((Get-Chamadas 'Remover') -eq 0) -and ((Get-Chamadas 'Tabela') -eq 1) -and ((Get-Chamadas 'Avaliacao:Local180:Avaliacao') -eq 1) -and
        ("$($Script:Modulos['Perfis de usuário'])" -eq 'CONCLUÍDO') -and ((Get-LogZ) -match 'Remoção BLOQUEADA \(.*BACKUP') } }
Test-Caso -Id 'Z1.3' -Tipo Reproducao 'Executor (defesa em profundidade): política Manual chamada direto sem backup => ABORTADO [BACKUP] antes de qualquer mutação (7.3.4+: sem backup — remove só o perfil, sem copiar nada)' {
    Reset-Cenario; Set-Autorizado -Backup $false
    $r = Invoke-ExecutorZ -Politica 'Manual' -Tipo 'Domínio'
    # 7.5 — a autorização da regra é conferida ANTES do backup: nada é copiado nem removido
    # 7.3.4 — sem backup: o executor segue sem copiar (domínio: só o perfil; nenhuma conta)
    if ($Script:Desde734) { ($r -eq $true) -and ((Get-Chamadas 'Backup') -eq 0) -and ((Get-Chamadas 'MUT:Remove-CimInstance') -eq 1) -and ((Get-Chamadas 'MUT:Remove-LocalUser') -eq 0) -and ((Get-LogZ) -match 'Regra Local >180 dias: SEM BACKUP \(BackupRealizado=false') }
    else { ($r -eq $false) -and ((Get-Chamadas 'MUT:*') -eq 0) -and ((Get-Chamadas 'Backup') -eq 0) -and ((Get-LogZ) -match 'BLOQUEADO \(Perfil.*\[BACKUP\]') } }
Test-Caso -Id 'Z1.4' -Tipo Positivo 'Executor Manual com backup: backup ANTES da remoção, revalidação depois do backup; só o perfil removido (nunca conta de domínio) (7.3.4+: sem backup — revalidação e revalidação final, depois a remoção)' {
    Reset-Cenario; Set-Autorizado -Backup $true
    $r = Invoke-ExecutorZ -Politica 'Manual' -Tipo 'Domínio'
    $seq = @($Script:Chamadas | Where-Object { $_ -in @('Revalidacao', 'Backup', 'MUT:Remove-CimInstance') })
    $esperada = if ($Script:Desde734) { 'Revalidacao,Revalidacao,MUT:Remove-CimInstance' } else { 'Revalidacao,Backup,Revalidacao,Revalidacao,MUT:Remove-CimInstance' }
    ($r -eq $true) -and (($seq -join ',') -eq $esperada) -and ((Get-Chamadas 'MUT:Remove-LocalUser') -eq 0) }
Test-Caso -Id 'Z1.5' -Tipo Reproducao 'Política AD (9 meses) com a configuração PADRÃO de backup: remove SEM backup mesmo com CriarBackupPerfil=true (ligado para a opção 5)' {
    Reset-Cenario; Set-Autorizado -Backup $true
    $r = Invoke-ExecutorZ -Politica 'Inativos9MesesAD' -Tipo 'Domínio'
    # 7.5 — a regra AD >9 meses NUNCA faz backup (texto do log da 7.5)
    ((Get-DefaultConfig).PerfisInativosADSemBackup -eq $true) -and ($r -eq $true) -and ((Get-Chamadas 'Backup') -eq 0) -and ((Get-Chamadas 'MUT:Remove-CimInstance') -eq 1) -and
    ((Get-LogZ) -match 'Regra AD >9 meses: SEM BACKUP') -and (@((Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio').Motivos).Count -eq 0) }
# 7.5 — CONTRATO NOVO: PerfisInativosADSemBackup é LEGADA; false (pedia backup na política AD)
# CONFLITA com a AD >9 meses, que nunca faz backup => [MIGRACAO] bloqueia, com ou sem backup
# configurado. Uma remoção "com backup" nunca vira "sem backup" em silêncio.
Test-Caso -Id 'Z1.6' -Tipo Regressao 'PerfisInativosADSemBackup=false (legado) => [MIGRACAO] na AD >9 meses, com ou sem backup configurado; zero cópias e zero mutações (7.3.4+: chave legada sem efeito — remove só o perfil, zero cópias)' {
    Reset-Cenario; Set-Autorizado -Backup $false; $Script:Config.PerfisInativosADSemBackup = $false
    $mig = @((Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio').Motivos | Where-Object { $_ -match '^\[MIGRACAO\]' }).Count
    $r1 = Invoke-ExecutorZ -Politica 'Inativos9MesesAD'
    $mut1 = Get-Chamadas 'MUT:*'; $rem1 = Get-Chamadas 'MUT:Remove-CimInstance'; $bk1 = Get-Chamadas 'Backup'
    Reset-Cenario; Set-Autorizado -Backup $true; $Script:Config.PerfisInativosADSemBackup = $false
    $r2 = Invoke-ExecutorZ -Politica 'Inativos9MesesAD'
    if ($Script:Desde734) { ($mig -eq 0) -and ($r1 -eq $true) -and ($rem1 -eq 1) -and ($bk1 -eq 0) -and ($r2 -eq $true) -and ((Get-Chamadas 'MUT:Remove-CimInstance') -eq 1) -and ((Get-Chamadas 'Backup') -eq 0) -and ((Get-Chamadas 'MUT:Remove-LocalUser') -eq 0) }
    else { ($mig -eq 1) -and ($r1 -eq $false) -and ($mut1 -eq 0) -and ($r2 -eq $false) -and ((Get-Chamadas 'MUT:*') -eq 0) -and ((Get-Chamadas 'Backup') -eq 0) } }
Test-Caso -Id 'Z1.7' -Tipo Positivo 'Política de 365 dias inalterada: remove SEM backup (mesmo com CriarBackupPerfil=true)' {
    Reset-Cenario; Set-Autorizado -Backup $true
    $r = Invoke-ExecutorZ -Politica 'Inativos365' -Tipo 'Domínio'
    ($r -eq $true) -and ((Get-Chamadas 'Backup') -eq 0) -and ((Get-LogZ) -match 'Regra Local >365 dias: SEM BACKUP \(BackupRealizado=false') }   # 7.5: texto da regra
# 7.5 — padrões das chaves NOVAS (todas desligadas; VersaoConfig=2) e o aviso da Local >180 dias sem destino
Test-Caso -Id 'Z1.8' -Tipo Regressao 'Padrões e avisos: regras e conta local desligadas, VersaoConfig=2, chaves legadas no padrão; Local >180 dias ligada sem DestinoBackup gera aviso [BACKUP] (7.3.4+: sem backup — nenhum aviso de bloqueio)' {
    Reset-Cenario
    $d = Get-DefaultConfig
    $c = Get-DefaultConfig; $c.ExcluirContasLocais = $true; $c.PermitirPoliticaLocal180 = $true
    $av = @((Test-ConfigCoerencia -Config $c).Avisos) -join ' '
    ($d.PerfisInativosADSemBackup -eq $true) -and ($d.PermitirRemoverPerfisInativosAD -eq $false) -and ($d.CriarBackupPerfil -eq $false) -and ($d.ExcluirContasLocais -eq $false) -and
    ($d.PermitirPoliticaLocal180 -eq $false) -and ($d.PermitirPoliticaAD9Meses -eq $false) -and ($d.PermitirPoliticaLocal365 -eq $false) -and ($d.PermitirRemoverContaLocal -eq $false) -and ($d.VersaoConfig -eq 2) -and
    $(if ($Script:Desde734) { ($av -notmatch 'BLOQUEADA') -and ($av -notmatch '\[BACKUP\]') } else { $av -match 'Local >180 dias fica BLOQUEADA \[BACKUP\]' }) }
# 7.5 — a opção 5 é o submenu das políticas: a nota diz QUAIS regras estão habilitadas e se têm backup
Test-Caso -Id 'Z1.9' -Tipo Regressao 'Menu: nota da 5 lista as regras habilitadas (sem destino de backup a Local >180 dias fica de fora); 13 habilitada mostra "SEM BACKUP" (7.3.4+: sem backup e sem consentimento — a Local >180 dias e a 13 habilitadas mesmo sem destino)' {
    Reset-Cenario; Set-Autorizado -Backup $false
    $m1 = Get-ModeloMenuAtual
    Set-Autorizado -Backup $true
    # 7.10 — a 13 só fica HABILITADA com o consentimento PRÓPRIO da seleção (7.9); sem ele este caso passava porque a nota
    # BLOQUEADA também continha "SEM BACKUP". Agora a seleção é de fato ligada e o marcador [HABILITADA] é exigido.
    $Script:Config.PermitirSelecaoSemBackup = $true; $Script:Config.VersaoRegraSelecaoSemBackup = 1
    $m2 = Get-ModeloMenuAtual
    $i = { param($m, $n) @($m.Grupos | ForEach-Object { $_.Itens }) | Where-Object Numero -eq $n }
    $n1 = "$((& $i $m1 '5').Nota.Texto)"; $n2 = "$((& $i $m2 '5').Nota.Texto)"
    # 7.9 — a AD >9 meses saiu do menu (só CLI/RMM): a nota da 5 não a lista mais; a 13 é a seleção sem backup ("SEM BACKUP" na nota)
    if ($Script:Desde734) {
        # 7.3.4 — sem backup e sem consentimento: o destino não muda nada (m1 = m2) e a 13 já nasce habilitada
        ((& $i $m1 '5').Texto -eq 'Perfis inativos — políticas') -and ($n1 -match '>180d local SEM BACKUP') -and ($n2 -match '>180d local SEM BACKUP') -and ($n1 -notmatch 'AD >9m') -and ($n1 -notmatch 'com backup') -and
        ((& $i $m1 '13').Nota.Marcador -eq '[HABILITADA]') -and ((& $i $m2 '13').Nota.Marcador -eq '[HABILITADA]') -and ((& $i $m2 '13').Nota.Texto -match 'SEM BACKUP') }
    else {
        ((& $i $m1 '5').Texto -eq 'Perfis inativos — políticas') -and ($n1 -notmatch '>180d') -and ($n1 -notmatch 'AD >9m') -and ($n2 -match '>180d local com backup') -and
        ((& $i $m2 '13').Nota.Marcador -eq '[HABILITADA]') -and ((& $i $m2 '13').Nota.Texto -match 'SEM BACKUP') } }
}

# =============================================================================
if (Test-Grupo 'Z2') {
Write-Host ''; Write-Host '=== Z2 — ADMINISTRADORES E PRIVILEGIADOS NUNCA REMOVIDOS ===' -ForegroundColor Cyan
function Set-GruposZ { param([hashtable]$Grupos, [hashtable]$Membros, [string[]]$Falham = @())
    $Script:GruposZ = $Grupos; $Script:MembrosZ = $Membros; $Script:FalhamZ = $Falham
    Set-RotaCim 'Win32_Group' { param($f) if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; if ($Script:FalhamZ -contains $s) { throw 'Acesso negado (simulado)' }; if ($Script:GruposZ.ContainsKey($s)) { return $Script:GruposZ[$s] } }; return $null }
    Set-Mock 'Get-CimInstance' $Script:MockCim
    Set-Mock 'Get-MembrosDeGrupo' { param($Grupo) @($Script:MembrosZ["$($Grupo.SID)"]) } }
function New-GrupoZ { param([string]$Sid, [string]$Nome) [pscustomobject]@{ SID = $Sid; Name = $Nome; Domain = 'PC-TESTE'; __CLASS = 'Win32_Group' } }
function New-ContaZ { param([string]$Sid, [string]$Nome) [pscustomobject]@{ SID = $Sid; Name = $Nome; Domain = 'PC-TESTE'; __CLASS = 'Win32_UserAccount' } }

Test-Caso -Id 'Z2.1' -Tipo Reproducao 'Membro de "Operadores de backup" (S-1-5-32-551) e de "Hyper-V Administradores" (578), mesmo fora de Administradores, é protegido [ADMIN]' {
    Reset-Cenario
    Set-GruposZ -Grupos @{ 'S-1-5-32-544' = (New-GrupoZ 'S-1-5-32-544' 'Administradores'); 'S-1-5-32-551' = (New-GrupoZ 'S-1-5-32-551' 'Operadores de backup'); 'S-1-5-32-578' = (New-GrupoZ 'S-1-5-32-578' 'Administradores do Hyper-V') } `
                -Membros @{ 'S-1-5-32-544' = @((New-ContaZ 'S-1-5-21-1-1-1-500' 'Administrador')); 'S-1-5-32-551' = @((New-ContaZ $SID_L 'joao')); 'S-1-5-32-578' = @((New-ContaZ 'S-1-5-21-1-1-1-1007' 'ana')) }
    $a = Get-SidsAdministradores
    Set-Autorizado -Backup $true
    ($a.Sids -contains $SID_L) -and ($a.Sids -contains 'S-1-5-21-1-1-1-1007') -and $a.Confiavel -and $a.AninhadosCompletos -and ((Get-Cod -Admins $a) -contains 'ADMIN') }
Test-Caso -Id 'Z2.2' -Tipo Positivo 'Grupo privilegiado inexistente nesta edição (ex.: Operadores de contas só em DC) é ignorado; enumeração continua confiável' {
    Reset-Cenario
    Set-GruposZ -Grupos @{ 'S-1-5-32-544' = (New-GrupoZ 'S-1-5-32-544' 'Administradores') } -Membros @{ 'S-1-5-32-544' = @() }
    $a = Get-SidsAdministradores
    $a.Confiavel -and $a.AninhadosCompletos -and (@($a.Sids).Count -eq 0) }
Test-Caso -Id 'Z2.3' -Tipo Reproducao 'Grupo privilegiado existente mas ilegível (acesso negado) => administrador INDETERMINADO: nenhum perfil elegível [ADMIN_INDET]' {
    Reset-Cenario
    Set-GruposZ -Grupos @{ 'S-1-5-32-544' = (New-GrupoZ 'S-1-5-32-544' 'Administradores') } -Membros @{ 'S-1-5-32-544' = @() } -Falham @('S-1-5-32-551')
    $a = Get-SidsAdministradores
    Set-Autorizado -Backup $true
    (-not $a.AninhadosCompletos) -and ((Get-Cod -Admins $a) -contains 'ADMIN_INDET') }
Test-Caso -Id 'Z2.4' -Tipo Positivo 'Administrador local é protegido em TODAS as políticas (Manual, 365 e AD), com tudo o mais autorizado' {
    Reset-Cenario; Set-Autorizado -Backup $true
    $adm = [pscustomobject]@{ Sids = @($SID_L, $SID_D); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
    $ev = [pscustomobject]@{ Avaliacao = [pscustomobject]@{ Estado = 'InativoConfirmado'; Codigo = 'AD_INATIVO'; Motivo = 'x'; LimiteUtc = $T0.AddMonths(-9); Habilitada = $true; Privilegiada = $false } }
    ((Get-Cod -Politica 'Manual' -Admins $adm) -contains 'ADMIN') -and ((Get-Cod -Politica 'Inativos365' -Admins $adm) -contains 'ADMIN') -and
    ((Get-Cod -Sid $SID_D -Contas @{} -Politica 'Inativos9MesesAD' -Admins $adm -EvidenciaAD $ev -Limite $T0.AddMonths(-9)) -contains 'ADMIN') }
Test-Caso -Id 'Z2.5' -Tipo Reproducao 'Política AD: conta com adminCount=1 no AD (grupo protegido do domínio) => [AD_PRIVILEGIADA] mesmo inativa há mais de 9 meses' {
    Reset-Cenario; Set-Autorizado -Backup $true
    $lim = $T0.AddMonths(-9)
    $topo = [pscustomobject]@{ Encontrado = $true; DominioSid = 'S-1-5-21-7-7-7'; DominioDns = 'empresa.exemplo'; Pdc = 'dc1'; DCs = @([pscustomobject]@{ Nome = 'dc1'; Site = 'S'; RODC = $false }); Completo = $true; Origem = 'floresta'; Erros = @() }
    $obj = [pscustomobject]@{ Dn = 'CN=adm'; Sam = 'adm.dominio'; Guid = 'g'; SidObjeto = $SID_D; SidHistorico = @(); Uac = '512'; LastLogonTimestamp = $null; Classes = @('user'); AdminCount = '1' }
    $busca = [pscustomobject]@{ Servidor = 'dc1'; Sucesso = $true; Objetos = @($obj); Erro = $null }
    $lei = @([pscustomobject]@{ Servidor = 'dc1'; Sucesso = $true; LastLogon = ($lim.AddDays(-30)).ToFileTimeUtc().ToString(); SidObjeto = $SID_D; Erro = $null })
    $av = Get-AvaliacaoAtividadeAD -Sid $SID_D -Topologia $topo -Busca $busca -Leituras $lei -LimiteUtc $lim -AgoraUtc $T0
    $c = Get-Cod -Sid $SID_D -Contas @{} -Politica 'Inativos9MesesAD' -EvidenciaAD ([pscustomobject]@{ Avaliacao = $av }) -Limite $lim
    ($av.Estado -eq 'InativoConfirmado') -and ($av.Privilegiada -eq $true) -and ($c -contains 'AD_PRIVILEGIADA') }
Test-Caso -Id 'Z2.6' -Tipo Regressao 'adminCount: "1" => privilegiada; ausente/"0" => não; ilegível => indeterminado' {
    ((ConvertTo-PrivilegioAdminCount '1') -eq $true) -and ((ConvertTo-PrivilegioAdminCount $null) -eq $false) -and ((ConvertTo-PrivilegioAdminCount '0') -eq $false) -and
    ($null -eq (ConvertTo-PrivilegioAdminCount 'abc')) }
# 7.5 — DEFEITO da rc8 corrigido: adminCount ausente/0 NÃO prova ausência de privilégio; sem a
# associação transitiva (tokenGroups) lida, o resultado é INDETERMINADO ($null), não $false.
Test-Caso -Id 'Z2.7' -Tipo Regressao 'Privilégio no AD (pura): adminCount=1 veta; adminCount ausente SEM tokenGroups => indeterminado (7.5); adaptador/domínio/busca/SIDHistory/ausente/homônimos => indeterminado' {
    $topo = [pscustomobject]@{ Encontrado = $true; DominioDns = 'empresa.exemplo'; DominioSid = 'S-1-5-21-7-7-7' }
    $o = { param($s, $ac, $h = @()) [pscustomobject]@{ Dn = 'CN=x'; Sam = 'x'; SidObjeto = $s; SidHistorico = @($h); AdminCount = $ac; PrimaryGroupId = '513' } }
    $b = { param([object[]]$l) [pscustomobject]@{ Sucesso = $true; Objetos = @($l); Erro = $null } }
    ((Get-AvaliacaoPrivilegioAD -Sid $SID_D -Topologia $topo -Busca (& $b @((& $o $SID_D '1')))).Privilegiada -eq $true) -and
    ($null -eq (Get-AvaliacaoPrivilegioAD -Sid $SID_D -Topologia $topo -Busca (& $b @((& $o $SID_D $null)))).Privilegiada) -and
    ($null -eq (Get-AvaliacaoPrivilegioAD -Sid $SID_D -ErroAdaptador 'x').Privilegiada) -and
    ($null -eq (Get-AvaliacaoPrivilegioAD -Sid $SID_D -Topologia ([pscustomobject]@{ Encontrado = $false; DominioDns = $null })).Privilegiada) -and
    ($null -eq (Get-AvaliacaoPrivilegioAD -Sid $SID_D -Topologia $topo -Busca ([pscustomobject]@{ Sucesso = $false; Objetos = @(); Erro = 'LDAP' })).Privilegiada) -and
    ($null -eq (Get-AvaliacaoPrivilegioAD -Sid $SID_D -Topologia $topo -Busca (& $b @((& $o 'S-1-5-21-8-8-8-5' $null @($SID_D))))).Privilegiada) -and
    ($null -eq (Get-AvaliacaoPrivilegioAD -Sid $SID_D -Topologia $topo -Busca (& $b @())).Privilegiada) -and
    ($null -eq (Get-AvaliacaoPrivilegioAD -Sid $SID_D -Topologia $topo -Busca (& $b @((& $o $SID_D $null), (& $o $SID_D $null)))).Privilegiada) }
Test-Caso -Id 'Z2.8' -Tipo Reproducao 'Manual e 365, perfil de DOMÍNIO: privilégio não verificado => [AD_PRIVILEGIO_INDET]; adminCount=1 => [AD_PRIVILEGIADA]; verificado sem privilégio => elegível' {
    Reset-Cenario; Set-Autorizado -Backup $true
    $ok = $true
    foreach ($pol in 'Manual', 'Inativos365') {   # 7.5: Get-Cod usa 200 dias na Manual (Local >180 dias) e 400 na 365
        $a = Get-Cod -Sid $SID_D -Contas @{} -Politica $pol
        $b = Get-Cod -Sid $SID_D -Contas @{} -Politica $pol -PrivilegioAD ([pscustomobject]@{ Privilegiada = $true; Motivo = 'adminCount=1' })
        $c = Get-Cod -Sid $SID_D -Contas @{} -Politica $pol -PrivilegioAD $SEMPRIV
        if (-not (($a -contains 'AD_PRIVILEGIO_INDET') -and ($b -contains 'AD_PRIVILEGIADA') -and ($c.Count -eq 0))) { $ok = $false; Write-Host ("      {0}: {1} | {2} | {3}" -f $pol, ($a -join ','), ($b -join ','), ($c -join ',')) -ForegroundColor Yellow }
    }
    $ok -and (@(Get-Cod -Politica 'Manual').Count -eq 0) }   # conta LOCAL não depende do AD
Test-Caso -Id 'Z2.9' -Tipo Regressao 'Levantamento assistido: consulta o AD SÓ para o perfil de domínio que nada mais bloqueia (uma vez); perfil já bloqueado não gera consulta' {
    Reset-Cenario; Set-Autorizado -Backup $true
    $p1 = [pscustomobject]@{ SID = $SID_D; LocalPath = (Join-Path $Script:RaizPerfis 'maria.EMPRESA'); Special = $false; Loaded = $false; LastUseTime = $T0.AddDays(-400) }
    $p2 = [pscustomobject]@{ SID = 'S-1-5-21-7-7-7-1200'; LocalPath = (Join-Path $Script:RaizPerfis 'joao.EMPRESA'); Special = $false; Loaded = $true; LastUseTime = $T0.AddDays(-400) }
    $Script:PerfisLev = @($p1, $p2)
    Set-RotaCim 'Win32_UserProfile' { param($f) $Script:PerfisLev }
    Set-Mock 'Get-CimInstance' $Script:MockCim
    Set-Mock 'Get-SidsAdministradores' { $ADM_OK }
    Set-Mock 'Get-ContasLocaisMap' { @{} }
    Set-Mock 'Get-MachineSid' { 'S-1-5-21-1-1-1' }
    Set-Mock 'Get-DependenciasDeContas' { New-DepsZ }
    Set-Mock 'Update-SessoesAmbiente' { [pscustomobject]@{ Sessoes = @(); Completo = $true; Falhas = @() } }
    Set-Mock 'Test-Path' { param([string]$LiteralPath, [string]$Path) $false }
    Set-Mock 'Get-PrivilegioContaAD' { param($Sid, $CacheTopologia) Add-Chamada "PrivAD:$Sid"; [pscustomobject]@{ Privilegiada = $true; Motivo = 'adminCount=1'; Codigo = 'AD_PRIVILEGIADA' } }
    Set-Mock 'Test-ReferenciaTemporal' { param($Perfis) $true }   # 7.5: a avaliação reconfere o relógio no início (aqui já validado)
    # 7.5 — o AD só é consultado com -ConsultarAD (a auditoria sem ele marca "não consultado")
    $l = @(& { Get-InactiveUsers -Dias 180 -ConsultarAD } 6> $null)
    $m1 = @(@($l | Where-Object SID -eq $SID_D)[0].Motivos); $m2 = @(@($l | Where-Object SID -eq 'S-1-5-21-7-7-7-1200')[0].Motivos)
    ((Get-Chamadas 'PrivAD:*') -eq 1) -and ((Get-Chamadas "PrivAD:$SID_D") -eq 1) -and ((Get-CodigosMotivo $m1) -contains 'AD_PRIVILEGIADA') -and ((Get-CodigosMotivo $m2) -contains 'CARREGADO') }
Test-Caso -Id 'Z2.10' -Tipo Reproducao 'Revalidação antes da remoção (Manual, domínio) reconsulta o privilégio no AD: conta que virou administrativa => ABORTADO, zero mutações' {
    Reset-Cenario; Set-Autorizado -Backup $true
    Set-Mock 'Get-PrivilegioContaAD' { param($Sid, $CacheTopologia) Add-Chamada ("PrivAD:{0}:{1}" -f $Sid, [bool]$CacheTopologia); [pscustomobject]@{ Privilegiada = $true; Motivo = 'adminCount=1' } }
    Set-Mock 'Update-SessoesAmbiente' { [pscustomobject]@{ Sessoes = @(); Completo = $true; Falhas = @() } }
    Set-Mock 'Get-SidsAdministradores' { $ADM_OK }
    Set-Mock 'Get-ContasLocaisMap' { @{} }
    Set-Mock 'Get-MachineSid' { 'S-1-5-21-1-1-1' }
    Set-Mock 'Get-DependenciasDeContas' { New-DepsZ }
    $r = Invoke-ExecutorZ -Politica 'Manual' -Tipo 'Domínio' -RevalidacaoReal $true
    if (-not (($r -eq $false) -and ((Get-Chamadas "PrivAD:${SID_D}:False") -ge 1) -and ((Get-Chamadas 'MUT:*') -eq 0) -and ((Get-LogZ) -match 'AD_PRIVILEGIADA'))) { Write-Host ("      r={0} priv={1} mut={2}" -f $r, (Get-Chamadas 'PrivAD:*'), (Get-Chamadas 'MUT:*')) -ForegroundColor Yellow; @($Script:Log | Select-Object -Last 6) | ForEach-Object { Write-Host "      log: $_" -ForegroundColor Yellow }; return $false }
    $true }
Test-Caso -Id 'Z2.11' -Tipo Contrato 'Parser: adminCount lido na busca do objeto; nenhuma escrita LDAP nem cmdlet AD de alteração na consulta de privilégio' {
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $tk = $null; $er = $null; $ast = (Get-AstCodigo -Caminho $ScriptPath)
    $txt = @(foreach ($n in 'Read-ObjetoADPorSid', 'Get-PrivilegioContaAD') { $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true); if ($f) { $f.Extent.Text } else { '<ausente>' } }) -join "`n"
    ($txt -notmatch '<ausente>') -and ($txt -match "'adminCount'") -and ($txt -notmatch 'ModifyRequest|AddRequest|DeleteRequest|Set-AD|Remove-AD|Disable-AD') }
}

# =============================================================================
if (Test-Grupo 'Z3') {
Write-Host ''; Write-Host '=== Z3 — IP DA MÁQUINA NA TELA ===' -ForegroundColor Cyan
$Script:FxZ = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxZ[$f.Nome] = $f }
function Get-TelaZ { param([string]$Nome, [int]$L, [int]$A)
    Set-EstadoFixtura -Fixtura $Script:FxZ[$Nome]
    Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu (Get-ModeloMenuAtual) -Largura $L -Altura $A }
# 7.7 — a tela é verificada pelos OBJETOS (segmentos {T, C}): Tests\TelaObjetos.ps1
. (Join-Path $raizTestes 'TelaObjetos.ps1')
# 8.0.0 — contrato POR RELEASE nos casos marcados "8.0.0+" (opções 17, 18 e 19: três linhas a mais na coluna única do menu em
# 80 colunas e o título "--- ATENDIMENTO ---"; alturas MEDIDAS na rodada da 8.0.0): até a 7.3.7, o contrato de antes
$Script:Desde800 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte'
$E1 = [pscustomobject]@{ Endereco = '192.168.0.10'; Interface = 'Ethernet'; Gateway = $true; Apipa = $false }
$E2 = [pscustomobject]@{ Endereco = '172.16.5.9'; Interface = 'VPN'; Gateway = $false; Apipa = $false }
$EA = [pscustomobject]@{ Endereco = '169.254.3.4'; Interface = 'Wi-Fi'; Gateway = $false; Apipa = $true }

Test-Caso -Id 'Z3.1' -Tipo Reproducao 'Campo do IP: um endereço, vários (+N), só APIPA, nenhum e não verificado' {
    if (-not $Script:TemRc8) { return $false }
    $c = { param($l, $ok = $true) ConvertTo-CampoIP ([pscustomobject]@{ Consultado = $ok; Erro = $null; Enderecos = @($l) }) }
    # 7.5 — "(+N)" diz ONDE está a lista completa: "(+1: ver 7)"
    ((& $c @($E1)).Texto -eq 'IP 192.168.0.10') -and ((& $c @($E1, $E2)).Texto -eq 'IP 192.168.0.10 (+1: ver 7)') -and ((& $c @($EA)).Texto -eq 'IP 169.254.3.4 (APIPA)') -and ((& $c @($EA)).Nivel -eq 'Atencao') -and
    ((& $c @()).Texto -eq 'IP não disponível') -and ((& $c @($E1) $false).Texto -eq 'IP não verificado') -and ((ConvertTo-CampoIP $null).Texto -eq 'IP não verificado') }
Test-Caso -Id 'Z3.2' -Tipo Reproducao 'Tela: IP na linha de campos em 80/100/120 colunas (7.3.1: "PC: PC-EXEMPLO · Windows 11 · IP 192.168.0.10 · Administrador", abaixo da moldura); dois endereços => "(+1)"' {
    # 7.7 — sobre os OBJETOS: a 2ª linha comparada SEGMENTO A SEGMENTO
    # 7.8 — separador " · " da proposta HTML (antes " | ")
    Reset-Cenario
    $ok = $true
    # 7.3.1 — novo estilo: a linha de campos vem logo abaixo da moldura (4ª linha) e abre com "PC: <computador>"; à direita, se couber, a versão
    $linhaPcZ = { param($Ls) @($Ls | Where-Object { (Get-TextosSegmentos $_) -ccontains 'PC: ' }) | Select-Object -First 1 }
    foreach ($L in 80, 100, 120) { $l1 = & $linhaPcZ @((Get-TelaZ 'TodosConformes' $L 40).Linhas); if (-not (Test-SequenciaIgual @(Get-TextosSegmentos $l1 | Select-Object -First 9) @(' ', 'PC: ', 'PC-EXEMPLO', ' · ', 'Windows 11', ' · ', 'IP 192.168.0.10', ' · ', 'Administrador'))) { $ok = $false; Write-Host ("      {0} : {1}" -f $L, ((Get-TextosSegmentos $l1 | ForEach-Object { "[$_]" }) -join '')) -ForegroundColor Yellow } }
    $d1 = & $linhaPcZ @((Get-TelaZ 'DominioDiferente' 120 40).Linhas)
    $ok -and (Test-SequenciaIgual @(Get-TextosSegmentos $d1 | Select-Object -First 9) @(' ', 'PC: ', 'PC-EXEMPLO', ' · ', 'Windows 11', ' · ', 'IP 10.20.30.40 (+1: ver 7)', ' · ', 'Administrador')) }   # 7.5
Test-Caso -Id 'Z3.3' -Tipo Regressao 'Janela mínima (cabeçalho em uma linha): o IP sai, o privilégio fica; todas as fixturas cabem em 80x24 (8.0.0+: com 17, 18 e 19 o renderizador antigo cabe em 80x27 — em 80x24 nenhuma cabe e cada uma avisa a menor altura, 26 ou 27)' {
    # 7.7 — sobre os OBJETOS: nível da tela, segmentos do privilégio e do IP, número de linhas
    Reset-Cenario
    $t = Get-TelaZ 'ModoSimulacao' 80 12
    $cabe = $true
    if ($Script:Desde800) {
        # 8.0.0+: com 17, 18 e 19 o renderizador antigo (sem chamador no produto desde a 7.3.3; a tela real pagina) não cabe mais em
        # 80x24: cada fixtura passa da janela COM o aviso "Janela com 24 linhas" e pede a MENOR altura em que cabe — 26 ou 27
        # (medido: nela cabe, na anterior não); todas cabem em 80x27
        foreach ($n in $Script:FxZ.Keys) {
            $t24 = Get-TelaZ $n 80 24; $nec = [int]$t24.AlturaNecessaria; $p24 = @(Get-PalavrasTela $t24.Linhas)
            $okZ = ($t24.Excede -eq $true) -and ($nec -in 26, 27) -and ((Find-SequenciaPalavras $p24 -Padroes @('Janela', 'com', '24', 'linhas:?') -SemCaixa) -ge 1) -and
                   ((Find-SequenciaPalavras $p24 -Padroes @('amplie', 'para', "$nec", 'linhas') -SemCaixa) -ge 1)
            if ($okZ) { $tn = Get-TelaZ $n 80 $nec; $okZ = (-not $tn.Excede) -and ((@($tn.Linhas).Count + 1) -le $nec) -and [bool](Get-TelaZ $n 80 ($nec - 1)).Excede }
            $t27 = Get-TelaZ $n 80 27; if ($t27.Excede -or ((@($t27.Linhas).Count + 1) -gt 27)) { $okZ = $false }
            if (-not $okZ) { $cabe = $false; Write-Host ("      {0} 80x24: excede {1}, altura pedida {2}" -f $n, $t24.Excede, $t24.AlturaNecessaria) -ForegroundColor Yellow } }
    } else {
    foreach ($n in $Script:FxZ.Keys) { $tt = Get-TelaZ $n 80 24; if (-not $tt.Excede -and (@($tt.Linhas).Count + 1) -gt 24) { $cabe = $false } ; if ($tt.Excede) { $cabe = $false; Write-Host "      não coube: $n" -ForegroundColor Yellow } }
    }
    # 7.3.1 — o nível mais compacto (cabeçalho numa linha) passou de 7 a 8: a moldura do novo estilo ganhou um nível próprio (4)
    ($t.Nivel -eq 8) -and (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao 'Administrador').Count -ge 1) -and (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao 'IP 192').Count -eq 0) -and $cabe }
Test-Caso -Id 'Z3.4' -Tipo Reproducao 'Detalhes da opção 7: lista COMPLETA dos endereços com interface e gateway' {
    # 7.7 — sobre os OBJETOS: a linha dos endereços = rótulo + lista (segmentos úteis, texto exato)
    Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:FxZ['DominioDiferente']
    $d = New-Object System.Collections.ArrayList
    Add-LinhasDetalhes -Destino $d -Seguranca $Script:Estado.Seguranca -Painel (Get-ModeloPainelAtual) -Tentativa $null -SolicitacaoUEFI $null -LogCompleto $Script:FixturaLog -Largura 120 -EnderecosIP $Script:Ambiente.EnderecosIP
    @($d | Where-Object { Test-SequenciaIgual (Get-TextosSegmentosUteis $_) @('Endereços IP', '10.20.30.40 (Ethernet, gateway padrão) | 172.16.5.9 (VPN)') }).Count -eq 1 }
Test-Caso -Id 'Z3.5' -Tipo Regressao 'Redesenhar a tela NÃO lê o IP; a opção 7 (nova consulta) lê uma vez e atualiza o cabeçalho' {
    Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:FxZ['TodosConformes']
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 40 } }
    Set-Mock 'Start-SystemDiagnostics' { param([switch]$Forcar, $Origem, [switch]$SemResumo) Add-Chamada 'Diag' }
    Set-Mock 'Update-IdentidadeSessao' { Add-Chamada 'Identidade' }
    Set-Mock 'Show-DetalhesDiagnostico' { }
    $Script:Respostas = New-Object System.Collections.Queue; foreach ($x in '', '', '7', '0') { $Script:Respostas.Enqueue($x) }
    Set-Mock 'Read-Host' { param($Prompt) if ($Script:Respostas.Count) { $Script:Respostas.Dequeue() } else { '0' } }
    $Script:Silencioso = $false
    try { & { Show-MenuTecnico } *> $null } finally { $Script:Silencioso = $true }
    $h = Get-ModeloCabecalhoAtual
    ((Get-Chamadas 'Rede:IP') -eq 1) -and ((Get-Chamadas 'Diag') -eq 1) -and (@($h.Campos | Where-Object { $_.Texto -eq 'IP 192.0.2.10' }).Count -eq 1) }
Test-Caso -Id 'Z3.6' -Tipo Positivo 'Coleta REAL (leitura local, nenhum pacote enviado): consulta concluída e todo endereço é IPv4 válido, sem loopback' {
    Reset-Cenario; Use-Original 'Get-EnderecosIP'
    $e = Get-EnderecosIP
    ($e.Consultado -eq $true) -and (@(@($e.Enderecos) | Where-Object { "$($_.Endereco)" -notmatch '^(\d{1,3}\.){3}\d{1,3}$' -or "$($_.Endereco)" -like '127.*' }).Count -eq 0) }
}

# =============================================================================
if (Test-Grupo 'Z4') {
Write-Host ''; Write-Host '=== Z4 — PASTA E CHAVE PROFILELIST ===' -ForegroundColor Cyan
Test-Caso -Id 'Z4.1' -Tipo Positivo 'Remoção pelo mecanismo oficial (Win32_UserProfile.Delete: pasta + ProfileList) e verificação final das DUAS: sucesso só com pasta, chave e registro do perfil ausentes' {
    Reset-Cenario; Set-Autorizado -Backup $true
    $r = Invoke-ExecutorZ -Politica 'Manual' -Tipo 'Domínio' -ChaveResta $false
    ($r -eq $true) -and ((Get-Chamadas 'MUT:Remove-CimInstance') -eq 1) -and ((Get-Chamadas 'ProfileList') -eq 1) -and
    ((Get-LogZ) -match 'perfil local ausente: True \| pasta ausente: True \| ProfileList local ausente: True') }
Test-Caso -Id 'Z4.2' -Tipo Positivo 'Chave ProfileList que SOBROU após a remoção => resultado FALHA/PARCIAL (nunca sucesso)' {
    Reset-Cenario; Set-Autorizado -Backup $true
    $r = Invoke-ExecutorZ -Politica 'Manual' -Tipo 'Domínio' -ChaveResta $true
    ($r -eq $false) -and ($Script:Stats.UsuariosComFalha -ge 1) -and ((Get-LogZ) -match 'ProfileList local ausente: False') }
Test-Caso -Id 'Z4.3' -Tipo Positivo 'Chave ProfileList residual: removida SÓ se o SID e o ProfileImagePath conferem e a pasta já não existe; divergente => preservada' {
    Reset-Cenario; Set-Autorizado -Backup $true; $Script:Estado.PoliticaAtiva = 'Manual'
    $pasta = Join-Path $Script:RaizPerfis 'maria.EMPRESA'
    $chave = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$SID_D"
    $Script:ImgZ = $pasta; $Script:ChaveExisteZ = $true
    Set-Mock 'Test-Administrator' { $true }
    Set-Mock 'Test-Path' { param([string]$LiteralPath, [string]$Path) $c = if ($LiteralPath) { $LiteralPath } else { $Path }; if ($c -match 'ProfileList') { return $Script:ChaveExisteZ }; return $false }
    Set-Mock 'Get-ItemProperty' { param([string]$LiteralPath, [string]$Name) [pscustomobject]@{ ProfileImagePath = $Script:ImgZ } }
    Set-Mock 'Remove-Item' { [CmdletBinding()] param([string]$LiteralPath, [switch]$Recurse, [switch]$Force) Add-Chamada "MUT:Remove-Item:$LiteralPath" }
    $u = [pscustomobject]@{ Nome = 'maria.EMPRESA'; SID = $SID_D; Perfil = $pasta; Tipo = 'Domínio' }
    $a = Remove-OrphanProfileRegistry -Usuario $u
    $okA = ($a -eq $true) -and ((Get-Chamadas "MUT:Remove-Item:$chave") -eq 1)
    Clear-Chamadas; $Script:ImgZ = 'C:\Users\OUTRO'
    $b = Remove-OrphanProfileRegistry -Usuario $u
    $okA -and ($b -eq $false) -and ((Get-Chamadas 'MUT:*') -eq 0) }
}

# =============================================================================
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
