#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.9.0: seleção de perfis SEM BACKUP (R1), orçamento do AD (R2),
    snapshot destacado (R3), referência do README (R4) e a matriz A01–A15.

.DESCRIPTION
    Grupos:
      R2  orçamento do AD (A11): timeout de cada etapa limitado ao saldo
          monotônico (sem +5 s nos invólucros), ">=" contra o prazo, etapa sem
          saldo mínimo não começa, resposta tardia é indeterminada, ESC; vale
          para atividade, privilégio, PRESENÇA e revalidação;
      R3  snapshot (A12): DTO profundamente destacado, mutação aninhada depois
          do fechamento não altera nada, segunda geração idêntica, JSON legado
          da mesma fonte, publicações à parte;
      R4  README: tabela de parâmetros ativa = contrato público (parâmetros,
          valores, tarefas) por SIGNIFICADO e SEÇÃO;
      S1  decisão pura e presença no AD (A01–A03, A05 datas);
      S2  inventário reconciliado, omissão e proteções (A04–A06);
      S3  modelo da seleção (A07);
      S4  confirmação, executor, revalidação e entradas (A08–A10);
      S5  relatório e simulação (A13);
      S6  tela e HTML (A14);
      M   migração/consentimento e configuração;
      V   paridade com a 7.8.0 (alterações declaradas);
      A15 release (versão, arquivos, exportações, codificação, pureza).
    Dependências SIMULADAS (AD, perfis, contas, processos, Registro, relógio);
    arquivos só na pasta temporária da suíte. Nenhum DC real é consultado.

.EXAMPLE
    .\Invoke-TestesRevisao790.ps1
    .\Invoke-TestesRevisao790.ps1 -ScriptPath <7.8.0>\Manutencao-Windows.ps1   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('R2', 'R3', 'R4', 'S1', 'S2', 'S3', 'S4', 'S5', 'S6', 'M', 'V', 'A15'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
. (Join-Path $raizTestes 'TelaObjetos.ps1')   # tela verificada SOBRE OBJETOS (regra da 7.7: nenhuma suíte achata a tela)
$Script:H.Suite = 'Revisao790'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('R2', 'R3', 'R4', 'S1', 'S2', 'S3', 'S4', 'S5', 'S6', 'M', 'V', 'A15') -Solicitados $Grupos
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw790'
Write-Host ("Script: {0} | importação: {1} | PowerShell {2}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $RelatorioHtml = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }
function Get-LogJ { return (@($Script:Log) -join "`n") }
$Script:Tem79 = (Test-FuncaoExiste 'Get-DecisaoSelecaoSemBackup') -and (Test-FuncaoExiste 'Get-AvaliacaoPresencaAD') -and (Test-FuncaoExiste 'New-ModeloSelecao')
# 7.3.4 — contrato POR RELEASE (decisão do usuário: sem travas de configuração — inclusive o consentimento PRÓPRIO da seleção):
# até a 7.3.3 vale o contrato antigo dos casos marcados "7.3.4+"; a partir da 7.3.4-sem-travas, o novo (Test-ReleaseAtualDesde)
$Script:Desde734 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.4-sem-travas'

# ---- base fictícia ---------------------------------------------------------------
$Script:RaizPerfis = Join-Path $Script:H.TmpBase 'Users'
Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $Script:RaizPerfis -Force | Out-Null
$T0 = [datetime]::SpecifyKind([datetime]'2026-10-03T12:00:00', [DateTimeKind]::Utc)
$DOM = 'S-1-5-21-7-7-7'; $SID_A = "$DOM-1101"; $SID_B = "$DOM-1102"; $SID_C = "$DOM-1103"; $SID_D = "$DOM-1104"
$MAQ = 'S-1-5-21-1-1-1'; $SID_L = "$MAQ-1005"; $SID_L2 = "$MAQ-1006"
$DCS = @('dc1.empresa.exemplo', 'dc2.empresa.exemplo')
$ADM_OK = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
$OKA = [pscustomobject]@{ Autorizado = $true; Motivos = @() }
$NEGA = [pscustomobject]@{ Autorizado = $false; Motivos = @('[TRAVA] seleção sem backup desligada (PermitirSelecaoSemBackup=false)') }
$REF = [pscustomobject]@{ Vigente = $true; AgoraUtc = $T0; Motivo = '' }
function New-TopoT { param([string[]]$Dcs = $DCS, [bool]$Completo = $true, [int]$Dominios = 1, [string]$DomSid = $DOM)
    [pscustomobject]@{ Encontrado = $true; DominioSid = $DomSid; DominioDns = 'empresa.exemplo'; Pdc = $Dcs[0]; DCs = @($Dcs | ForEach-Object { [pscustomobject]@{ Nome = $_; Site = 'Sede'; RODC = $false } })
                       Completo = $Completo; Origem = 'floresta'; Erros = @(); RaizFlorestaSid = $DomSid; RaizFlorestaDns = 'empresa.exemplo'; DominiosFloresta = $Dominios } }
function New-ObjT { param([string]$Sid, [string]$Uac = '512', [string[]]$Historico = @(), [string]$SidObjeto = $null)
    [pscustomobject]@{ Dn = "CN=$Sid,DC=empresa"; Sam = 'conta'; Guid = "g-$Sid"; SidObjeto = $(if ($SidObjeto) { $SidObjeto } else { $Sid }); SidHistorico = @($Historico); Uac = $Uac; LastLogonTimestamp = $null; Classes = @('user'); AdminCount = $null; PrimaryGroupId = '513' } }
function New-BuscaT { param([object[]]$Objetos = @(), [bool]$Ok = $true, [string]$Servidor = $DCS[0]) [pscustomobject]@{ Servidor = $Servidor; Sucesso = $Ok; Objetos = @($Objetos); Erro = $(if ($Ok) { $null } else { 'falha (teste)' }) } }
# presença por estado (Get-AvaliacaoPresencaAD PURA): prova recente (10 s), floresta de domínio único
function New-PresT { param([string]$Estado, [string]$Sid = $SID_A)
    $b = @{ Sid = $Sid; Tipo = 'Domínio'; Consultado = $true; Topologia = (New-TopoT); ConsultadoEmSeg = 100; AgoraSeg = 110 }
    switch ($Estado) {
        'AusenteComprovado' { $b.Buscas = @($DCS | ForEach-Object { New-BuscaT -Servidor $_ }) }   # 7.10 (F2) — a prova de ausência exige TODAS as réplicas graváveis (uma busca vazia por réplica)
        'Presente'          { $b.Busca = New-BuscaT -Objetos @(New-ObjT -Sid $Sid) }
        'Desabilitada'      { $b.Busca = New-BuscaT -Objetos @(New-ObjT -Sid $Sid -Uac '514') }
        'LocalConfirmada'   { return (Get-AvaliacaoPresencaAD -Sid $SID_L -Tipo 'Local' -MachineSid $MAQ -OrigemContaLocal 'Local') }
        'NaoConsultado'     { $b.Consultado = $false }
        'Timeout'           { $b.Interrupcao = 'tempo máximo da avaliação esgotado' }
        'Erro'              { $b.ErroAdaptador = 'servidor indisponível (teste)' }
    }
    return (Get-AvaliacaoPresencaAD @b) }
function New-LocT { param([double]$Dias = 0, [string]$Estado = 'Valido', $Utc = $null)
    $u = if ($null -ne $Utc) { [datetime]$Utc } else { $T0.AddDays(-$Dias) }
    [pscustomobject]@{ Estado = $Estado; UltimoUsoUtc = $(if ($Estado -eq 'SemFonte') { $null } else { $u }); Fonte = 'Win32_UserProfile.LastUseTime'; Confiabilidade = 'Confiavel'; AuxiliarMaisRecente = $false; Motivo = 'teste' } }
function New-EvT { param([double]$Dias = 0, $Pres = $null, [string]$Tipo = 'Domínio', [object[]]$Prot = @(), $Loc = $null)
    [pscustomobject]@{ Tipo = $Tipo; SemPerfil = $false; Local = $(if ($Loc) { $Loc } else { New-LocT -Dias $Dias }); PresencaAD = $Pres; Protecoes = @($Prot) } }
function Get-DecT { param($Ev, $Aut = $OKA, $Ref = $REF)
    Get-DecisaoPoliticaPerfil -Evidencia $Ev -Referencia $Ref -Permissoes ([pscustomobject]@{ SemBackupSelecao = $Aut }) -Contexto 'SemBackupSelecao' }
function Get-CodT { param($Dec) @(@($Dec.Motivos) | ForEach-Object { if ("$_" -match '^\[([A-Z0-9_]+)\]') { $Matches[1] } }) }

$Script:RotasCim = @{}
function Set-RotaCim { param([string]$Chave, [scriptblock]$Corpo) $Script:RotasCim[$Chave] = $Corpo }
$Script:MockCim = {
    [CmdletBinding()] param([string]$ClassName, [string]$Filter, [string]$Namespace, [string]$Query)
    $chave = if ($Query) { 'QUERY' } else { $ClassName }
    if ($Script:RotasCim.ContainsKey($chave)) { return (& $Script:RotasCim[$chave] $Filter $Namespace $Query) }
    Register-Violacao 'Get-CimInstance' "classe não roteada: $chave"; throw "Get-CimInstance não roteado no teste: $chave"
}
$Script:StatsIniciais = @{}; foreach ($k in @($Script:Stats.Keys)) { $Script:StatsIniciais[$k] = $Script:Stats[$k] }
$Script:EstadoChavesIniciais = @($Script:Estado.Keys)
function New-DepsT { param([hashtable]$PorSid = @{}, [bool]$Completo = $true)
    [pscustomobject]@{ PorSid = $PorSid; NaoResolvidos = @(); Completo = $Completo; Mapa = @{}
    Fontes = [ordered]@{ Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $true; Itens = 0; Erro = $(if ($Completo) { $null } else { 'falha (teste)' }) }
                         Tarefas  = [pscustomobject]@{ Nome = 'Tarefas';  Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null } } } }
function Reset-Cenario {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear(); $Script:RotasCim = @{}
    foreach ($k in @($Script:StatsIniciais.Keys)) { $Script:Stats[$k] = $Script:StatsIniciais[$k] }
    foreach ($k in @($Script:Stats.Keys | Where-Object { $Script:StatsIniciais.Keys -notcontains $_ })) { $Script:Stats[$k] = 0 }
    if (Get-Variable -Name StatsSimulados -Scope Script -ErrorAction SilentlyContinue) { foreach ($k in @($Script:StatsSimulados.Keys)) { $Script:StatsSimulados[$k] = 0 } }
    $Script:Modulos.Clear(); $Script:ModulosDetalhe.Clear()
    $Script:Config = Get-DefaultConfig
    $Script:Estado.RunId = 'TESTE0000790'; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.Cancelado = $false; $Script:Estado.PoliticaAtiva = 'Manual'
    $Script:Estado.ModulosSolicitados = $null; $Script:Estado.TarefasSolicitadas = @(); $Script:Estado.JsonFile = $null; $Script:Estado.LogFile = $null
    foreach ($k in 'PoliticaInativosAD', 'PoliticasPerfis', 'TemaCores', 'JsonObrigatorioFalhou', 'PreVooCodigo', 'TarefasInvalidas', 'Termino', 'StatusFinal', 'ExitCodeFinal', 'SelecaoSemBackup') { if ($Script:Estado.Contains($k)) { $Script:Estado[$k] = $null } }
    foreach ($k in @($Script:Estado.Keys | Where-Object { $Script:EstadoChavesIniciais -notcontains $_ })) { $Script:Estado[$k] = $null }
    if ($Script:Estado.Contains('HistoricoPlanos')) { $Script:Estado.HistoricoPlanos = New-Object System.Collections.ArrayList }
    if ($Script:Estado.Contains('SelecoesSemBackup')) { $Script:Estado.SelecoesSemBackup = New-Object System.Collections.ArrayList }
    if (Test-FuncaoExiste 'Reset-RegistroOperacoes') { Reset-RegistroOperacoes }
    $Script:Mensagens.Erros = @(); $Script:Mensagens.Avisos = @()
    $Script:ContasLocaisCompleto = $true; $Script:PrazoAvaliacaoADSeg = $null
    $Script:RelogioFixoUtc = $T0; Set-EvidenciaTemporalTeste -Utc $T0
    $Script:Estado.Inicio = Get-Date
    $Script:Ambiente = [pscustomobject]@{ Computador = 'PC-TESTE'; Usuario = 'operador'; Administrador = $true; UsuarioSID = "$MAQ-9001"; PartOfDomain = $true; DominioDNS = 'empresa.exemplo'; Workgroup = $null
                                          IngressoVerificado = $true; Sessoes = @(); SessoesCompleto = $true; SessoesResumo = 'nenhuma'; SO = 'Windows 11 Pro'; Build = 26100; Geracao = 'Windows 11'; TipoIngresso = 'AD' }
    $Script:NaoPausar = $true; $Script:Silencioso = $true; $NaoPausar = $true; $Silencioso = $true
    $Script:TelaT = New-Object System.Collections.ArrayList
}
function Set-AutorizadoSel { param([int]$Versao = 1)
    $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirSelecaoSemBackup = $true; $Script:Config.VersaoRegraSelecaoSemBackup = $Versao
    $Script:Config.PermitirRemoverPerfilDominio = $true; $Script:Config.VersaoConfig = 2 }
function New-PerfilT { param([string]$Pasta, [string]$Sid, [double]$DiasUso, [switch]$Carregado)
    $dir = Join-Path $Script:RaizPerfis $Pasta
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $uso = $T0.AddDays(-$DiasUso); [IO.Directory]::SetLastWriteTimeUtc($dir, $uso)
    [pscustomobject]@{ SID = $Sid; LocalPath = $dir; Special = $false; Loaded = [bool]$Carregado; LastUseTime = $uso } }
function Clear-PerfisT { foreach ($d in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:RaizPerfis -Force -ErrorAction SilentlyContinue)) { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $d.FullName -Recurse -Force } }
# AD da rodada: $AD[SID] = 'Presente' | 'Ausente' | 'Falha'; espiões contam cada chamada
function Set-AdT { param([hashtable]$AD = @{}, [scriptblock]$NaBusca = $null)
    $Script:ADPres = $AD; $Script:NaBuscaT = $NaBusca
    if (-not (Get-Variable -Name MonoT -Scope Script -ErrorAction SilentlyContinue) -or $null -eq $Script:MonoT) { $Script:MonoT = 1000.0 }
    $Script:CancelT = $false
    Set-Mock 'Get-SegundosMonotonicos' { $Script:MonoT }
    Set-Mock 'Initialize-AdaptadorLDAP' { [pscustomobject]@{ Disponivel = $true; Erro = $null } }
    Set-Mock 'Test-CancelamentoSolicitado' { [bool]$Script:CancelT }
    Set-Mock 'Get-TopologiaDominioAD' { param($SidDominio, $TimeoutSeg) Add-Chamada ("AD:Topologia:{0}" -f $TimeoutSeg); New-TopoT }
    Set-Mock 'Read-ObjetoADPorSid' { param($Servidor, $DominioDns, $Sid, $TimeoutSeg) Add-Chamada ("AD:Objeto:{0}" -f $Sid); if ($Script:NaBuscaT) { & $Script:NaBuscaT }
        $e = if ($Script:ADPres.ContainsKey($Sid)) { $Script:ADPres[$Sid] } else { 'Presente' }
        switch ($e) { 'Ausente' { New-BuscaT } 'Falha' { New-BuscaT -Ok $false } default { New-BuscaT -Objetos @(New-ObjT -Sid $Sid) } } }
    Set-Mock 'Read-GruposTokenAD' { param($Servidor, $ObjectGuid, $TimeoutSeg) Add-Chamada 'AD:Grupos'; [pscustomobject]@{ Sucesso = $true; Sids = @("$DOM-513"); Erro = $null } }
    $Script:Config.TimeoutConsultaADSegundos = 5 }
function Get-ChamadasADT { param([string]$Padrao = 'AD:*') @($Script:Chamadas | Where-Object { $_ -like $Padrao }) }
# cenário completo da seleção: perfis (Win32_UserProfile), ProfileList, contas, processos, dependências
function Set-CenarioSel { param([object[]]$Perfis = @(), [hashtable]$Contas = @{}, $Admins = $ADM_OK, $Deps = $null, [hashtable]$Processos = @{}, [bool]$ProcConfiavel = $true, [object[]]$ProfileListExtra = @(), $ProfileList = $null)
    $Script:PerfisT = New-Object System.Collections.ArrayList; foreach ($p in @($Perfis)) { [void]$Script:PerfisT.Add($p) }
    $Script:ContasT = $Contas; $Script:AdminsT = $Admins; $Script:DepsT = $(if ($Deps) { $Deps } else { New-DepsT }); $Script:ProcMapT = $Processos; $Script:ProcConfT = $ProcConfiavel
    $Script:PLExtraT = @($ProfileListExtra); $Script:PLFixoT = $ProfileList; $Script:ContasRemovidasT = @()
    Set-RotaCim 'Win32_UserProfile' { param($f) if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; @($Script:PerfisT | Where-Object { $_.SID -eq $s }) } else { @($Script:PerfisT) } }
    Set-RotaCim 'Win32_UserAccount' { param($f) if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; if ($Script:ContasT.ContainsKey($s) -and $Script:ContasRemovidasT -notcontains $s) { return @([pscustomobject]@{ SID = $s; Name = $Script:ContasT[$s].Nome }) } }; @() }
    Set-Mock 'Get-CimInstance' $Script:MockCim
    Set-Mock 'Test-Administrator' { $true }
    Set-Mock 'Get-SidsAdministradores' { $Script:AdminsT }
    Set-Mock 'Get-ContasLocaisMap' { $Script:ContasLocaisCompleto = $true; $m = @{}; foreach ($k in $Script:ContasT.Keys) { if ($Script:ContasRemovidasT -notcontains $k) { $m[$k] = $Script:ContasT[$k] } }; $m }
    Set-Mock 'Get-MachineSid' { $MAQ }
    Set-Mock 'Get-DependenciasDeContas' { $Script:DepsT }
    Set-Mock 'Get-MapaProcessosPorSid' { Add-Chamada 'Processos:Mapa'; [pscustomobject]@{ Confiavel = $Script:ProcConfT; Mapa = $Script:ProcMapT; Erro = $(if ($Script:ProcConfT) { $null } else { 'falha (teste)' }) } }
    Set-Mock 'Get-ProcessosPorSid' { param($Sid) Add-Chamada "Processos:$Sid"; $l = @(if ($Script:ProcMapT.ContainsKey($Sid)) { @($Script:ProcMapT[$Sid]) }); [pscustomobject]@{ Confiavel = $Script:ProcConfT; Processos = $l; Erro = $(if ($Script:ProcConfT) { $null } else { 'falha (teste)' }) } }
    Set-Mock 'Read-ProfileListRegistro' { Add-Chamada 'ProfileList:Leitura'
        if ($Script:PLFixoT) { return $Script:PLFixoT }
        [pscustomobject]@{ Completo = $true; Erro = $null; Entradas = @(@($Script:PerfisT | ForEach-Object { [pscustomobject]@{ Chave = $_.SID; Sid = $_.SID; Bak = $false; Caminho = $_.LocalPath } }) + @($Script:PLExtraT)) } }
    Set-Mock 'Update-SessoesAmbiente' { $Script:Ambiente.SessoesCompleto = $true; [pscustomobject]@{ Sessoes = @($Script:Ambiente.Sessoes); Completo = $true; Falhas = @() } }
    Set-Mock 'Test-ReferenciaTemporal' { param($Perfis) Set-EvidenciaTemporalTeste -Utc $T0; $true }
    Set-Mock 'Get-PrivilegioContaAD' { param($Sid, $CacheTopologia) Add-Chamada "AD:Privilegio:$Sid"; [pscustomobject]@{ Privilegiada = $false; Codigo = 'AD_SEM_PRIVILEGIO'; Motivo = 'tokenGroups sem grupo protegido (teste)' } }
    Set-Mock 'Assert-CaminhoPerfil' { param($Caminho, $SidEsperado) $true }
    # ESPIÕES de mutação
    Set-Mock 'Remove-CimInstance' { [CmdletBinding()] param($InputObject) Add-Chamada "MUT:Remove-CimInstance:$($InputObject.SID)"
        foreach ($x in @($Script:PerfisT | Where-Object { $_.SID -eq $InputObject.SID })) { [void]$Script:PerfisT.Remove($x); if (Microsoft.PowerShell.Management\Test-Path -LiteralPath $x.LocalPath) { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $x.LocalPath -Recurse -Force } } }
    Set-Mock 'Remove-LocalUser' { [CmdletBinding()] param($SID, $Name) Add-Chamada "MUT:Remove-LocalUser:$SID"; $Script:ContasRemovidasT += "$SID" }
    Set-Mock 'Stop-Process' { [CmdletBinding()] param($Id, [switch]$Force) Add-Chamada 'MUT:Stop-Process' }
    Set-Mock 'Invoke-NativeCommand' { param($Arquivo, $Argumentos) Add-Chamada "MUT:Nativo:$Arquivo"; [pscustomobject]@{ Codigo = 0; Saida = ''; Linhas = @(); Sucesso = $true; ErroInicializacao = $null } }
    Set-Mock 'Backup-UserProfile' { param($Usuario, $Regra) Add-Chamada "MUT:Backup:$($Usuario.SID)"; $true }
    Set-Mock 'Remove-UserProfileFallbackSafely' { param($CaminhoPerfil, $SidEsperado, [switch]$VinculoPreValidado, $Tipo) Add-Chamada 'MUT:Fallback'; [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0; Completo = $false } }
    Set-Mock 'Remove-OrphanProfileRegistry' { param($Usuario) Add-Chamada "ProfileList:Remover:$($Usuario.SID)"; $true }
    Set-Mock 'Test-Path' { param([string]$LiteralPath, [string]$Path) $c = if ($LiteralPath) { $LiteralPath } else { $Path }; if ($c -match '^(?i)(HK|Registry)') { return $false }; Microsoft.PowerShell.Management\Test-Path -LiteralPath $c }
    Set-Mock 'Get-DimensoesConsole' { ConvertTo-DimensoesConsole -LarguraJanela 100 -LarguraBuffer 100 -AlturaJanela 40 }
    # a tela desenhada fica como OBJETOS (linhas de segmentos) em $Script:TelaT
    Set-Mock 'Write-LinhasTela' { param($Linhas) foreach ($l in @($Linhas)) { [void]$Script:TelaT.Add($l) } }
    Set-Mock 'Show-LinhasPaginadas' { param($Linhas, $Titulo) Add-Chamada ('Paginas:' + $Titulo); foreach ($l in @($Linhas)) { [void]$Script:TelaT.Add($l) } }
    Set-AdT
}
function Get-Mut { return (Get-Chamadas 'MUT:*') }
function Set-RespostasT { param([string[]]$R = @())
    $Script:FilaT = New-Object System.Collections.Queue; foreach ($x in $R) { $Script:FilaT.Enqueue($x) }
    Set-Mock 'Read-Host' { param($Prompt) Add-Chamada ('Pergunta:{0}' -f $Prompt); if ($Script:FilaT.Count) { $Script:FilaT.Dequeue() } else { '0' } } }   # fila vazia => '0' (sai de qualquer tela; nunca confirma)
function Set-OperadorT { $Script:NaoPausar = $false; $Script:Silencioso = $false; Set-Variable -Name NaoPausar -Value $false -Scope Script; Set-Variable -Name Silencioso -Value $false -Scope Script }
function Show-DiagT { param([bool]$Ok) if (-not $Ok) {
        Write-Host ("      chamadas: {0}" -f (($Script:Chamadas | Group-Object | ForEach-Object { '{0}x{1}' -f $_.Name, $_.Count }) -join '; ')) -ForegroundColor Yellow
        foreach ($x in @($Script:Log | Where-Object { $_ -match 'ABORTADO|ERRO|BLOQUEADO|REPLANEJAR' } | Select-Object -First 6)) { Write-Host "      log: $x" -ForegroundColor Yellow } }
    return $Ok }
function Get-PlanoSelT { param([switch]$SemAD) & { Get-AvaliacaoSelecaoSemBackup -ConsultarAD:(-not $SemAD) -Origem 'Teste' } 6> $null }
function Get-ItemT { param($Plano, [string]$Sid) @($Plano.Itens | Where-Object { $_.SID -eq $Sid }) | Select-Object -First 1 }
function New-LogPastaT { $d = Join-Path $Script:H.TmpBase ('log-' + [guid]::NewGuid().ToString('N').Substring(0, 6)); Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $d -Force | Out-Null
    $Script:Estado.LogFile = Join-Path $d ('Manutencao_{0}.log' -f $Script:Estado.RunId); [IO.File]::WriteAllText($Script:Estado.LogFile, ''); return $d }

# =============================================================================
if (Test-Grupo 'S1') {
Write-Host ''; Write-Host '=== S1 — DECISÃO PURA DA SELEÇÃO E PRESENÇA NO AD (A01–A03, A05) ===' -ForegroundColor Cyan
Test-Caso -Id 'S1.1' -Tipo Reproducao 'A01: 269 dias com ausência COMPROVADA no AD => não elegível (abaixo de 270), nunca pré-selecionado' {
    if (-not $Script:Tem79) { return $false }
    $d = Get-DecT (New-EvT -Dias 269 -Pres (New-PresT 'AusenteComprovado'))
    (-not $d.Elegivel) -and ($d.Estado -eq 'Preservado') -and ((Get-CodT $d) -contains 'ABAIXO_LIMITE') -and (-not $d.Ramo) }
Test-Caso -Id 'S1.2' -Tipo Positivo 'A01: 270 dias EXATOS com ausência comprovada => Autorizado, ramo Local270ForaAD, só RemoverPerfil, backup Nenhum' {
    if (-not $Script:Tem79) { return $false }
    $d = Get-DecT (New-EvT -Dias 270 -Pres (New-PresT 'AusenteComprovado'))
    $d.Elegivel -and ($d.Estado -eq 'Autorizado') -and ($d.Ramo -eq 'Local270ForaAD') -and ((@($d.Acoes) -join ',') -eq 'RemoverPerfil') -and ($d.Backup -eq 'Nenhum') -and ($d.Regra -eq 'SemBackupSelecao') }
Test-Caso -Id 'S1.3' -Tipo Reproducao 'A01: 270, 300 e 363,999 dias com a conta PRESENTE no AD (inclusive desabilitada) => preservado [AD_PRESENTE]' {
    if (-not $Script:Tem79) { return $false }
    $ok = $true
    foreach ($dias in 270, 300, 363.999) { foreach ($e in 'Presente', 'Desabilitada') {
        $d = Get-DecT (New-EvT -Dias $dias -Pres (New-PresT $e))
        if ($d.Elegivel -or $d.Estado -ne 'Preservado' -or (Get-CodT $d) -notcontains 'AD_PRESENTE') { $ok = $false; Write-Host ("      {0} dias / {1}: {2}" -f $dias, $e, $d.Estado) -ForegroundColor Yellow } } }
    $ok }
Test-Caso -Id 'S1.4' -Tipo Positivo 'A01/A02: 364 dias EXATOS com a conta PRESENTE (ou não consultada) => elegível pelo ramo Local364 (presença não veta este ramo)' {
    if (-not $Script:Tem79) { return $false }
    $a = Get-DecT (New-EvT -Dias 364 -Pres (New-PresT 'Presente'))
    $b = Get-DecT (New-EvT -Dias 364 -Pres (New-PresT 'NaoConsultado'))
    $c = Get-DecT (New-EvT -Dias 500 -Pres (New-PresT 'Erro'))
    ($a.Ramo -eq 'Local364') -and ($a.Estado -eq 'Autorizado') -and ($b.Ramo -eq 'Local364') -and ($b.Estado -eq 'Autorizado') -and ($c.Ramo -eq 'Local364') }
Test-Caso -Id 'S1.5' -Tipo Reproducao 'Datas EXATAS em UTC: 1 ms depois do limite de 270 => não elegível; 1 ms depois do de 364 com ausência => ramo 270 (nunca 364)' {
    if (-not $Script:Tem79) { return $false }
    $a = Get-DecT (New-EvT -Pres (New-PresT 'AusenteComprovado') -Loc (New-LocT -Utc $T0.AddDays(-270).AddMilliseconds(1)))
    $b = Get-DecT (New-EvT -Pres (New-PresT 'AusenteComprovado') -Loc (New-LocT -Utc $T0.AddDays(-364).AddMilliseconds(1)))
    $c = Get-DecT (New-EvT -Pres (New-PresT 'Presente') -Loc (New-LocT -Utc $T0.AddDays(-364).AddMilliseconds(1)))
    (-not $a.Elegivel) -and ($b.Ramo -eq 'Local270ForaAD') -and (-not $c.Elegivel) -and ([Math]::Floor([double]$b.DiasSemUsoLocal) -eq 363) }
Test-Caso -Id 'S1.6' -Tipo Reproducao 'A02: 300 dias com AD em erro, prazo esgotado ou NÃO consultado => indeterminado [AD_AUSENCIA_NAO_COMPROVADA], não elegível' {
    if (-not $Script:Tem79) { return $false }
    $ok = $true
    foreach ($e in 'Erro', 'Timeout', 'NaoConsultado') {
        $d = Get-DecT (New-EvT -Dias 300 -Pres (New-PresT $e))
        if ($d.Elegivel -or $d.Estado -ne 'Indeterminado' -or (Get-CodT $d) -notcontains 'AD_AUSENCIA_NAO_COMPROVADA') { $ok = $false; Write-Host ("      {0}: {1} {2}" -f $e, $d.Estado, ((Get-CodT $d) -join ',')) -ForegroundColor Yellow } }
    $ok }
Test-Caso -Id 'S1.7' -Tipo Reproducao 'A02: 364+ dias NÃO dispensa privilégio/proteções: privilégio AD indeterminado => indeterminado; administrador => bloqueado' {
    if (-not $Script:Tem79) { return $false }
    $a = Get-DecT (New-EvT -Dias 400 -Pres (New-PresT 'Presente') -Prot @('[AD_PRIVILEGIO_INDET] privilégio da conta no AD não verificado'))
    $b = Get-DecT (New-EvT -Dias 400 -Pres (New-PresT 'Presente') -Prot @('[ADMIN] membro do grupo Administradores'))
    $c = Get-DecT (New-EvT -Dias 400 -Pres (New-PresT 'AusenteComprovado') -Prot @('[CARREGADO] perfil carregado (em uso)'))
    (-not $a.Elegivel) -and ($a.Estado -eq 'Indeterminado') -and (-not $b.Elegivel) -and ($b.Estado -eq 'Bloqueado') -and ($c.Estado -eq 'Bloqueado') }
Test-Caso -Id 'S1.8' -Tipo Positivo 'A03: conta LOCAL comprovada (SID da máquina) com 270 dias => elegível; origem "identidade local" registrada (PRESENCA_LOCAL)' {
    if (-not $Script:Tem79) { return $false }
    $p = New-PresT 'LocalConfirmada'
    $d = Get-DecT (New-EvT -Dias 270 -Pres $p -Tipo 'Local')
    ($p.Estado -eq 'LocalConfirmada') -and $p.ForaAD -and ($p.Codigo -eq 'PRESENCA_LOCAL') -and ($d.Estado -eq 'Autorizado') -and ($d.Ramo -eq 'Local270ForaAD') -and ("$($d.Origem)" -match 'identidade local') }
Test-Caso -Id 'S1.9' -Tipo Reproducao 'A03: domínio errado, cobertura parcial, sIDHistory, ambiguidade, floresta multidomínio, prova antiga, domínio não resolvido, Entra, conta Microsoft e identidade desconhecida NÃO comprovam ausência' {
    if (-not $Script:Tem79) { return $false }
    $base = @{ Sid = $SID_A; Tipo = 'Domínio'; Consultado = $true; ConsultadoEmSeg = 100; AgoraSeg = 110 }
    $casos = [ordered]@{
        DominioErrado  = (Get-AvaliacaoPresencaAD @base -Topologia (New-TopoT -DomSid 'S-1-5-21-9-9-9') -Busca (New-BuscaT))
        Parcial        = (Get-AvaliacaoPresencaAD @base -Topologia (New-TopoT -Completo $false) -Busca (New-BuscaT))
        SidHistory     = (Get-AvaliacaoPresencaAD @base -Topologia (New-TopoT) -Busca (New-BuscaT -Objetos @(New-ObjT -Sid "$DOM-9999" -Historico @($SID_A))))
        Ambiguo        = (Get-AvaliacaoPresencaAD @base -Topologia (New-TopoT) -Busca (New-BuscaT -Objetos @((New-ObjT -Sid $SID_A), (New-ObjT -Sid "$DOM-9998" -SidObjeto $SID_A))))
        Multidominio   = (Get-AvaliacaoPresencaAD @base -Topologia (New-TopoT -Dominios 3) -Busca (New-BuscaT))
        ProvaAntiga    = (Get-AvaliacaoPresencaAD -Sid $SID_A -Tipo 'Domínio' -Consultado $true -Topologia (New-TopoT) -Busca (New-BuscaT) -ConsultadoEmSeg 100 -AgoraSeg 2000)
        NaoResolvido   = (Get-AvaliacaoPresencaAD @base -Topologia ([pscustomobject]@{ Encontrado = $false; DominioSid = $DOM; DominioDns = $null; Completo = $false }) -Busca $null)
        BuscaFalhou    = (Get-AvaliacaoPresencaAD @base -Topologia (New-TopoT) -Busca (New-BuscaT -Ok $false))
        Entra          = (Get-AvaliacaoPresencaAD -Sid 'S-1-12-1-1-2-3-4' -Tipo 'EntraID')
        ContaMicrosoft = (Get-AvaliacaoPresencaAD -Sid $SID_L -Tipo 'Local' -MachineSid $MAQ -OrigemContaLocal 'MicrosoftAccount')
        Desconhecida   = (Get-AvaliacaoPresencaAD -Sid 'S-1-5-21-5-5-5-1' -Tipo 'Indeterminado')
        LocalSemSidMaq = (Get-AvaliacaoPresencaAD -Sid $SID_L -Tipo 'Local' -MachineSid 'S-1-5-21-2-2-2')
    }
    $ruins = @($casos.Keys | Where-Object { $casos[$_].ForaAD -or $casos[$_].Estado -in @('AusenteComprovado', 'LocalConfirmada') })
    $semCodigo = @($casos.Keys | Where-Object { -not $casos[$_].Codigo -or -not $casos[$_].Motivo })
    if ($ruins.Count -or $semCodigo.Count) { Write-Host ("      fora do AD indevido: {0} | sem código: {1}" -f ($ruins -join ','), ($semCodigo -join ',')) -ForegroundColor Yellow }
    ($ruins.Count -eq 0) -and ($semCodigo.Count -eq 0) -and ($casos.BuscaFalhou.Estado -eq 'Erro') -and ($casos.SidHistory.Codigo -eq 'AD_SIDHISTORY') }
Test-Caso -Id 'S1.10' -Tipo Positivo 'Presença: estados TIPADOS e separados da atividade — Presente (com Habilitada), AusenteComprovado (cobertura Completa, idade), NaoConsultado ("não consultado" não é "não encontrado")' {
    if (-not $Script:Tem79) { return $false }
    $p = New-PresT 'Presente'; $d = New-PresT 'Desabilitada'; $a = New-PresT 'AusenteComprovado'; $n = New-PresT 'NaoConsultado'
    ($Script:EstadosPresencaAD -contains 'Timeout') -and ($p.Estado -eq 'Presente') -and ($p.Habilitada -eq $true) -and ($d.Estado -eq 'Presente') -and ($d.Habilitada -eq $false) -and (-not $d.ForaAD) -and
    ($a.Estado -eq 'AusenteComprovado') -and ($a.Cobertura -eq 'Completa') -and ($a.IdadeSeg -eq 10) -and ($n.Estado -eq 'NaoConsultado') -and (-not $n.ForaAD) -and (-not $p.PSObject.Properties['EstadoAD']) }
Test-Caso -Id 'S1.11' -Tipo Reproducao 'A05: uso local sem fonte, sentinela (1601/MinValue), futuro ou relógio não vigente => não elegível (indeterminado), mesmo com ausência comprovada' {
    if (-not $Script:Tem79) { return $false }
    $aus = New-PresT 'AusenteComprovado'
    $semFonte = Get-DecT (New-EvT -Pres $aus -Loc (New-LocT -Estado 'SemFonte'))
    $sent = Get-AvaliacaoUsoLocal -Uso ([pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = [datetime]::FromFileTimeUtc(0); UltimoUsoConfiavel = [datetime]::FromFileTimeUtc(0); FonteConfiavel = 'Win32_UserProfile.LastUseTime'; UltimoUsoAuxiliar = $null; FonteAuxiliar = 'nenhuma' }) -AgoraUtc $T0
    $dSent = Get-DecT (New-EvT -Pres $aus -Loc $sent)
    $futuro = Get-DecT (New-EvT -Pres $aus -Loc (New-LocT -Estado 'Futuro' -Utc $T0.AddDays(2)))
    $rel = Get-DecT (New-EvT -Dias 500 -Pres $aus) -Ref ([pscustomobject]@{ Vigente = $false; AgoraUtc = $T0; Motivo = 'teste' })
    $todos = @($semFonte, $dSent, $futuro, $rel)
    (@($todos | Where-Object { $_.Elegivel -or $_.Estado -ne 'Indeterminado' }).Count -eq 0) -and ((Get-CodT $rel) -contains 'RELOGIO') -and ($sent.Estado -eq 'SemFonte') }
Test-Caso -Id 'S1.12' -Tipo Positivo 'Consentimento: elegível SEM autorização => NaoAutorizado (Elegivel, mas nunca pré-selecionável); o motivo da trava acompanha' {
    if (-not $Script:Tem79) { return $false }
    $d = Get-DecT (New-EvT -Dias 400 -Pres (New-PresT 'Presente')) -Aut $NEGA
    $d.Elegivel -and ($d.Estado -eq 'NaoAutorizado') -and (-not $d.Autorizado) -and ((Get-CodT $d) -contains 'TRAVA') -and (@($d.AcoesPermitidas).Count -eq 0) }
Test-Caso -Id 'S1.13' -Tipo Contrato 'Contexto: a MESMA entrada (Get-DecisaoPoliticaPerfil) — o padrão continua sendo as três regras da 7.8 (sem regra SemBackupSelecao); o contexto novo nunca devolve Local365/AD9Meses' {
    if (-not $Script:Tem79) { return $false }
    $ev = New-EvT -Dias 400 -Pres (New-PresT 'Presente') -Tipo 'Domínio'
    $ev | Add-Member -NotePropertyName AD -NotePropertyValue $null -Force
    $padrao = Get-DecisaoPoliticaPerfil -Evidencia $ev -Referencia $REF -Permissoes $null
    $novo = Get-DecT $ev
    ($padrao.Regra -ne 'SemBackupSelecao') -and ($novo.Regra -eq 'SemBackupSelecao') -and ($novo.Contexto -eq 'SemBackupSelecao') -and ($novo.VersaoRegra -eq 1) }
}

# =============================================================================
if (Test-Grupo 'M') {
Write-Host ''; Write-Host '=== M — MIGRAÇÃO, CONSENTIMENTO E CONFIGURAÇÃO ===' -ForegroundColor Cyan
function Get-AutSelT { param([string]$Tipo = 'Domínio', [bool]$SemPerfil = $false) Get-AutorizacaoRegra -Regra 'SemBackupSelecao' -Tipo $Tipo -Config $Script:Config -ModoEfetivo 'Interativo' -DestrutivoBloqueado $false -SemPerfil $SemPerfil }
Test-Caso -Id 'M1' -Tipo Contrato 'Padrão: PermitirSelecaoSemBackup=false e VersaoRegraSelecaoSemBackup=0, ambas DESTRUTIVAS no esquema; a seleção nasce bloqueada [TRAVA] (7.3.4+: chaves LEGADAS — a seleção nasce autorizada, nenhum [TRAVA])' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario
    $d = Get-DefaultConfig
    ($d.PermitirSelecaoSemBackup -eq $false) -and ([int]$d.VersaoRegraSelecaoSemBackup -eq 0) -and $Script:Schema.PermitirSelecaoSemBackup.Destrutiva -and $Script:Schema.VersaoRegraSelecaoSemBackup.Destrutiva -and
    $(if ($Script:Desde734) { (Get-AutSelT).Autorizado -and ((Get-CodigosMotivo @((Get-AutSelT).Motivos)) -notcontains 'TRAVA') -and $Script:Schema.PermitirSelecaoSemBackup.Contains('Legada') -and $Script:Schema.VersaoRegraSelecaoSemBackup.Contains('Legada') }
      else { (-not (Get-AutSelT).Autorizado) -and ((Get-CodigosMotivo @((Get-AutSelT).Motivos)) -contains 'TRAVA') }) }
Test-Caso -Id 'M2' -Tipo Reproducao 'Permissões ANTIGAS (Local365, AD9Meses, trava global, domínio) NÃO autorizam a seleção: sem a chave própria => [TRAVA] (7.3.4+: nenhuma chave decide — autorizada com ou sem elas)' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario
    $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirPoliticaLocal365 = $true; $Script:Config.PermitirPoliticaAD9Meses = $true; $Script:Config.PermitirRemoverPerfilDominio = $true; $Script:Config.PermitirRemoverContaLocal = $true
    $a = Get-AutSelT
    $(if ($Script:Desde734) { $a.Autorizado -and ((Get-CodigosMotivo @($a.Motivos)) -notcontains 'TRAVA') } else { (-not $a.Autorizado) -and ((Get-CodigosMotivo @($a.Motivos)) -contains 'TRAVA') }) -and ((Get-DecisaoAutorizacaoExclusao -Politica 'Local365').Autorizado) }
Test-Caso -Id 'M3' -Tipo Reproducao 'Consentimento DESATUALIZADO (PermitirSelecaoSemBackup=true com versão 0) => [CONSENTIMENTO]; aviso na validação da configuração (7.3.4+: sem consentimento em chave — autorizada, nenhum [CONSENTIMENTO] nem aviso de coerência)' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Set-AutorizadoSel -Versao 0
    $a = Get-AutSelT
    $avisos = @((Test-ConfigCoerencia -Config $Script:Config -Ambiente $Script:Ambiente).Avisos)
    if ($Script:Desde734) { $a.Autorizado -and ((Get-CodigosMotivo @($a.Motivos)) -notcontains 'CONSENTIMENTO') -and (@($avisos | Where-Object { "$_" -match 'VersaoRegraSelecaoSemBackup' }).Count -eq 0) }
    else { (-not $a.Autorizado) -and ((Get-CodigosMotivo @($a.Motivos)) -contains 'CONSENTIMENTO') -and (@($avisos | Where-Object { "$_" -match 'VersaoRegraSelecaoSemBackup' }).Count -ge 1) } }
Test-Caso -Id 'M4' -Tipo Positivo 'Consentimento da versão ATUAL: domínio exige PermitirRemoverPerfilDominio; LOCAL não exige PermitirRemoverContaLocal (a regra não remove conta); VersaoConfig=1 => [MIGRACAO]; sem perfil => [ESCOPO] (7.3.4+: domínio e VersaoConfig=1 não bloqueiam; [ESCOPO] e Entra ID continuam)' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Set-AutorizadoSel
    $dom = Get-AutSelT -Tipo 'Domínio'; $loc = Get-AutSelT -Tipo 'Local'; $sp = Get-AutSelT -Tipo 'Local' -SemPerfil $true
    $Script:Config.PermitirRemoverPerfilDominio = $false; $dom2 = Get-AutSelT -Tipo 'Domínio'
    $Script:Config.VersaoConfig = 1; $mig = Get-AutSelT -Tipo 'Local'
    $base = $dom.Autorizado -and $loc.Autorizado -and ($Script:Config.PermitirRemoverContaLocal -eq $false) -and ((Get-CodigosMotivo @($sp.Motivos)) -contains 'ESCOPO')
    if ($Script:Desde734) { $ent = Get-AutSelT -Tipo 'EntraID'; $base -and $dom2.Autorizado -and $mig.Autorizado -and (-not $ent.Autorizado) -and ((Get-CodigosMotivo @($ent.Motivos)) -contains 'ENTRA') }
    else { $base -and (-not $dom2.Autorizado) -and ((Get-CodigosMotivo @($dom2.Motivos)) -contains 'DOMINIO') -and ((Get-CodigosMotivo @($mig.Motivos)) -contains 'MIGRACAO') } }
Test-Caso -Id 'M5' -Tipo Contrato 'Config degradada (Disable-OperacoesDestrutivas) desliga também PermitirSelecaoSemBackup' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Set-AutorizadoSel
    $cfg = $Script:Config
    $null = & { Disable-OperacoesDestrutivas -Config $cfg -Motivo 'teste' } 2> $null 6> $null
    ($cfg.PermitirSelecaoSemBackup -eq $false) }
Test-Caso -Id 'M6' -Tipo Contrato 'CLI/RMM preservado: as tarefas da 7.5 (AvaliarPerfisInativos, RemoverPerfisLocal180/AD9Meses/Local365 e legadas) continuam válidas e despachadas como antes; não há tarefa da seleção (só interativa)' {
    if (-not $Script:Tem79) { return $false }
    $t = @(Get-TarefasValidas)
    $txt = "$((Get-Command Start-CorporateRun -CommandType Function -ErrorAction SilentlyContinue).Definition)"
    (@('AvaliarPerfisInativos', 'RemoverPerfisLocal180', 'RemoverPerfisAD9Meses', 'RemoverPerfisLocal365', 'ExcluirInativos365', 'AvaliarInativosAD', 'RemoverPerfisInativosAD') | Where-Object { $t -notcontains $_ }).Count -eq 0 -and
    (@($t | Where-Object { $_ -match 'Selecao|SemBackup' }).Count -eq 0) -and ("$txt" -match "Invoke-PoliticasPerfis -Escopo 'AD9Meses' -Acao 'Remover'") }
Test-Caso -Id 'M7' -Tipo Contrato 'config.json entregue e config.schema.json: as chaves novas com os padrões (false / 0), schema boolean/integer 0..1 (7.3.4+: chaves LEGADAS — fora do config.json entregue e "deprecated" no esquema)' {
    $raiz = Split-Path -Parent ([IO.Path]::GetFullPath($ScriptPath))
    $cfg = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.json')) | ConvertFrom-Json
    $sch = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.schema.json')) | ConvertFrom-Json
    $a = $sch.properties.PermitirSelecaoSemBackup; $b = $sch.properties.VersaoRegraSelecaoSemBackup
    $noArquivo = if ($Script:Desde734) { (-not $cfg.PSObject.Properties['PermitirSelecaoSemBackup']) -and (-not $cfg.PSObject.Properties['VersaoRegraSelecaoSemBackup']) -and ($a.deprecated -eq $true) -and ($b.deprecated -eq $true) }
                 else { ([bool]$cfg.PSObject.Properties['PermitirSelecaoSemBackup'] -and $cfg.PermitirSelecaoSemBackup -eq $false) -and ([bool]$cfg.PSObject.Properties['VersaoRegraSelecaoSemBackup'] -and [int]$cfg.VersaoRegraSelecaoSemBackup -eq 0) }
    $noArquivo -and $a -and ($a.type -eq 'boolean') -and ($a.default -eq $false) -and $b -and ($b.type -eq 'integer') -and ([int]$b.minimum -eq 0) -and ([int]$b.maximum -eq 1) }
}

# =============================================================================
if (Test-Grupo 'S2') {
Write-Host ''; Write-Host '=== S2 — INVENTÁRIO RECONCILIADO, OMISSÃO E PROTEÇÕES (A04–A06) ===' -ForegroundColor Cyan
function New-CenarioBaseT {
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400            # domínio, 400 dias (ramo 364)
    $Script:PerfilB = New-PerfilT 'joao.EMPRESA' $SID_B 300             # domínio, 300 dias (depende do AD)
    $Script:PerfilL = New-PerfilT 'antigo' $SID_L 280                   # conta LOCAL, 280 dias (ramo 270 por identidade local)
    $Script:PerfilC = New-PerfilT 'recente.EMPRESA' $SID_C 10           # domínio, 10 dias
    Set-CenarioSel -Perfis @($Script:PerfilA, $Script:PerfilB, $Script:PerfilL, $Script:PerfilC) -Contas @{ $SID_L = [pscustomobject]@{ Nome = 'antigo'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-280); Origem = 'Local' } }
}
Test-Caso -Id 'S2.1' -Tipo Positivo 'Avaliação completa: 400 dias (domínio) e conta local 280 dias pré-selecionados; 300 dias PRESENTE no AD preservado; 10 dias preservado; plano no histórico com OperationId' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioBaseT; Set-AdT -AD @{ $SID_B = 'Presente' }
    $p = Get-PlanoSelT
    $a = Get-ItemT $p $SID_A; $b = Get-ItemT $p $SID_B; $l = Get-ItemT $p $SID_L; $c = Get-ItemT $p $SID_C
    Show-DiagT (($a.Estado -eq 'Autorizado') -and $a.PreSelecionado -and ($a.Ramo -eq 'Local364') -and ($l.Estado -eq 'Autorizado') -and ($l.Ramo -eq 'Local270ForaAD') -and ($l.EstadoAD -eq 'LocalConfirmada') -and
               ($b.Estado -eq 'Preservado') -and (-not $b.PreSelecionado) -and ($b.EstadoAD -eq 'Presente') -and ($c.Estado -eq 'Preservado') -and
               ($p.Contadores.Elegiveis -eq 2) -and ($p.Contadores.PreSelecionados -eq 2) -and (@($Script:Estado.HistoricoPlanos | Where-Object { [object]::ReferenceEquals($_, $p) }).Count -eq 1) -and ("$($p.OperationId)" -match '-OP\d{3}$') -and (Get-Mut) -eq 0) }
Test-Caso -Id 'S2.2' -Tipo Positivo 'A03: domínio com 300 dias e AUSÊNCIA comprovada (busca vazia completa e recente) => ramo 270 fora do AD, pré-selecionado; privilégio sintético "conta inexistente"' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioBaseT; Set-AdT -AD @{ $SID_B = 'Ausente' }
    $p = Get-PlanoSelT; $b = Get-ItemT $p $SID_B
    Show-DiagT (($b.Estado -eq 'Autorizado') -and ($b.Ramo -eq 'Local270ForaAD') -and ($b.EstadoAD -eq 'AusenteComprovado') -and ($b.Privilegio.Codigo -eq 'AD_CONTA_AUSENTE') -and ((Get-ChamadasADT "AD:Privilegio:$SID_B").Count -eq 0)) }
Test-Caso -Id 'S2.3' -Tipo Reproducao 'A02: domínio com 300 dias e AD em FALHA/não consultado => indeterminado, nunca pré-selecionado (nada inferido da falha)' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioBaseT; Set-AdT -AD @{ $SID_B = 'Falha' }
    $p = Get-PlanoSelT; $b = Get-ItemT $p $SID_B
    $p2 = Get-PlanoSelT -SemAD; $b2 = Get-ItemT $p2 $SID_B
    Show-DiagT (($b.Estado -eq 'Indeterminado') -and (-not $b.PreSelecionado) -and ($b.EstadoAD -eq 'Erro') -and ($b2.EstadoAD -eq 'NaoConsultado') -and (-not $b2.PreSelecionado) -and ($p2.StatusConsultaAD -eq 'NaoConsultada')) }
Test-Caso -Id 'S2.4' -Tipo Positivo 'Busca do objeto AD COMPARTILHADA na rodada: presença e privilégio do mesmo SID fazem UMA busca e UMA topologia' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioBaseT; Set-AdT -AD @{ $SID_B = 'Presente' }; Use-Original 'Get-PrivilegioContaAD'
    $p = Get-PlanoSelT
    $obj = (Get-ChamadasADT "AD:Objeto:$SID_B").Count; $topo = (Get-ChamadasADT 'AD:Topologia:*').Count
    Show-DiagT (($obj -eq 1) -and ($topo -eq 1) -and ((Get-ItemT $p $SID_B).EstadoAD -eq 'Presente')) }
Test-Caso -Id 'S2.5' -Tipo Reproducao 'A04: administrador (por SID/grupo), serviço (dependência real), SYSTEM e perfil especial OMITIDOS e contados; nomes "adm.*"/"svc.*" sem prova continuam VISÍVEIS' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $adm = New-PerfilT 'chefe.EMPRESA' $SID_A 500; $svc = New-PerfilT 'robo.EMPRESA' $SID_B 500; $sys = New-PerfilT 'systemprofile' 'S-1-5-18' 500
    $esp = New-PerfilT 'especial' "$DOM-1199" 500; $esp.Special = $true
    $nAdm = New-PerfilT 'adm.carlos' $SID_C 400; $nSvc = New-PerfilT 'svc.backup' $SID_D 400
    $admins = [pscustomobject]@{ Sids = @($SID_A); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
    Set-CenarioSel -Perfis @($adm, $svc, $sys, $esp, $nAdm, $nSvc) -Admins $admins -Deps (New-DepsT -PorSid @{ $SID_B = @('serviço RoboFolha (StartName)') })
    $p = Get-PlanoSelT
    $omit = @($p.Omitidos); $vis = @($p.Itens | ForEach-Object { $_.SID })
    Show-DiagT (($p.Contadores.OmitidosAdministrador -eq 1) -and ($p.Contadores.OmitidosServico -eq 1) -and ($p.Contadores.OmitidosSistema -eq 2) -and ($vis -notcontains $SID_A) -and ($vis -notcontains $SID_B) -and
               ($vis -contains $SID_C) -and ($vis -contains $SID_D) -and ((Get-ItemT $p $SID_C).Estado -eq 'Autorizado') -and ((Get-ItemT $p $SID_D).Estado -eq 'Autorizado') -and (@($omit | Where-Object { -not $_.Motivo }).Count -eq 0)) }
Test-Caso -Id 'S2.6' -Tipo Reproducao 'A04: classificação INDETERMINADA (administradores não enumerados; fonte de dependências com erro) => perfis VISÍVEIS e bloqueados, nunca omitidos nem selecionáveis' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioBaseT
    $Script:AdminsT = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $false; AninhadosCompletos = $false }
    $p = Get-PlanoSelT
    $Script:AdminsT = $ADM_OK; $Script:DepsT = New-DepsT -Completo $false
    $p2 = Get-PlanoSelT
    $okA = (@($p.Itens).Count -eq 4) -and ($p.Contadores.Omitidos -eq 0) -and (@($p.Itens | Where-Object { $_.Elegivel -and $_.Estado -eq 'Autorizado' }).Count -eq 0) -and (@($p.Itens | Where-Object { @(Get-CodigosMotivo @($_.Motivos)) -contains 'ADMIN_INDET' }).Count -ge 2)
    $okB = (@($p2.Itens | Where-Object { $_.Estado -eq 'Autorizado' }).Count -eq 0) -and ($p2.Contadores.Omitidos -eq 0)
    Show-DiagT ($okA -and $okB) }
Test-Caso -Id 'S2.7' -Tipo Reproducao 'A05: perfil CARREGADO, PROCESSO vivo, SESSÃO ativa (500 dias) => bloqueados na seleção; processos não verificáveis => indeterminado; nenhum processo encerrado' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $car = New-PerfilT 'carregado.EMPRESA' $SID_A 500 -Carregado; $proc = New-PerfilT 'comprocesso.EMPRESA' $SID_B 500; $ses = New-PerfilT 'comsessao.EMPRESA' $SID_C 500
    Set-CenarioSel -Perfis @($car, $proc, $ses) -Processos @{ $SID_B = @([pscustomobject]@{ Nome = 'agente.exe'; ProcessId = 4242 }) }
    $Script:Ambiente.Sessoes = @([pscustomobject]@{ Usuario = 'comsessao.EMPRESA'; Dominio = 'EMPRESA'; Sid = $SID_C; Estado = 'Ativa'; SessionId = 3 })
    $p = Get-PlanoSelT
    $cod = { param($s) @(Get-CodigosMotivo @((Get-ItemT $p $s).Motivos)) }
    $Script:ProcConfT = $false; $p2 = Get-PlanoSelT
    Show-DiagT (((Get-ItemT $p $SID_A).Estado -eq 'Bloqueado') -and ((& $cod $SID_A) -contains 'CARREGADO') -and ((Get-ItemT $p $SID_B).Estado -eq 'Bloqueado') -and ((& $cod $SID_B) -contains 'PROCESSO') -and
               ((Get-ItemT $p $SID_C).Estado -eq 'Bloqueado') -and ((& $cod $SID_C) -contains 'SESSAO') -and (@($p2.Itens | Where-Object { $_.Estado -eq 'Autorizado' }).Count -eq 0) -and
               (@($p2.Itens | Where-Object { @(Get-CodigosMotivo @($_.Motivos)) -contains 'PROCESSO_INDET' }).Count -eq 3) -and ((Get-Chamadas 'MUT:Stop-Process') -eq 0)) }
Test-Caso -Id 'S2.8' -Tipo Reproducao 'A06: inventário (puro) — pasta ÓRFÃ, registro sem perfil, caminho divergente, SID duplicado no caminho, chave .bak, junction e fora da raiz => VISÍVEIS e bloqueados; chave SID|caminho única; pastas-padrão ignoradas' {
    if (-not $Script:Tem79) { return $false }
    $r = 'C:\Users'
    $cim = @(
        [pscustomobject]@{ SID = $SID_A; LocalPath = 'C:\Users\maria'; Special = $false }, [pscustomobject]@{ SID = $SID_B; LocalPath = 'C:\Users\joao'; Special = $false },
        [pscustomobject]@{ SID = $SID_C; LocalPath = 'C:\Users\dup'; Special = $false }, [pscustomobject]@{ SID = $SID_D; LocalPath = 'C:\Users\dup'; Special = $false },
        [pscustomobject]@{ SID = $SID_L; LocalPath = 'C:\Users\link'; Special = $false }, [pscustomobject]@{ SID = $SID_L2; LocalPath = 'D:\Perfis\fora'; Special = $false },
        [pscustomobject]@{ SID = 'S-1-5-18'; LocalPath = 'C:\Windows\system32\config\systemprofile'; Special = $true })
    $pl = [pscustomobject]@{ Completo = $true; Erro = $null; Entradas = @(
        [pscustomobject]@{ Chave = $SID_A; Sid = $SID_A; Bak = $false; Caminho = 'C:\Users\maria' }, [pscustomobject]@{ Chave = $SID_B; Sid = $SID_B; Bak = $false; Caminho = 'C:\Users\outro' },
        [pscustomobject]@{ Chave = "$SID_A.bak"; Sid = $SID_A; Bak = $true; Caminho = 'C:\Users\TEMP' }, [pscustomobject]@{ Chave = $SID_C; Sid = $SID_C; Bak = $false; Caminho = 'C:\Users\dup' },
        [pscustomobject]@{ Chave = $SID_D; Sid = $SID_D; Bak = $false; Caminho = 'C:\Users\dup' }, [pscustomobject]@{ Chave = $SID_L; Sid = $SID_L; Bak = $false; Caminho = 'C:\Users\link' },
        [pscustomobject]@{ Chave = "$DOM-1300"; Sid = "$DOM-1300"; Bak = $false; Caminho = 'C:\Users\sopasta' }) }
    $pa = [pscustomobject]@{ Completo = $true; Erro = $null; Raiz = $r; Pastas = @(
        [pscustomobject]@{ Nome = 'maria'; Caminho = 'C:\Users\maria'; Reparse = $false }, [pscustomobject]@{ Nome = 'joao'; Caminho = 'C:\Users\joao'; Reparse = $false },
        [pscustomobject]@{ Nome = 'dup'; Caminho = 'C:\Users\dup'; Reparse = $false }, [pscustomobject]@{ Nome = 'link'; Caminho = 'C:\Users\link'; Reparse = $true },
        [pscustomobject]@{ Nome = 'orfa-ção'; Caminho = 'C:\Users\orfa-ção'; Reparse = $false }, [pscustomobject]@{ Nome = 'Public'; Caminho = 'C:\Users\Public'; Reparse = $false },
        [pscustomobject]@{ Nome = 'Default'; Caminho = 'C:\Users\Default'; Reparse = $false }) }
    $inv = Merge-InventarioPerfis -Cim $cim -ProfileList $pl -Pastas $pa -Raiz $r
    $por = @{}; foreach ($i in $inv.Itens) { $por[$i.Chave] = $i }
    $est = { param($k) if ($por.ContainsKey($k)) { $por[$k].Estado } else { '<ausente>' } }
    $cod = { param($k) @(Get-CodigosMotivo @($por[$k].Motivos)) }
    $chaves = @($inv.Itens | ForEach-Object { $_.Chave })
    $ok = $inv.Completo -and ((& $est "$SID_A|c:\users\maria") -eq 'Inconsistente') -and ((& $cod "$SID_A|c:\users\maria") -contains 'INVENTARIO_BAK') -and
          ((& $est "$SID_B|c:\users\joao") -eq 'Inconsistente') -and ((& $cod "$SID_B|c:\users\joao") -contains 'INVENTARIO_CAMINHO_DIVERGENTE') -and
          ((& $cod "$SID_C|c:\users\dup") -contains 'INVENTARIO_AMBIGUO') -and ((& $cod "$SID_L|c:\users\link") -contains 'CAMINHO_REPARSE') -and
          ((& $est "$SID_L2|d:\perfis\fora") -eq 'ForaDaRaiz') -and ((& $est "$DOM-1300|c:\users\sopasta") -eq 'SomenteRegistro') -and ((& $est 'pasta|c:\users\orfa-ção') -eq 'PastaOrfa') -and
          ((& $est "S-1-5-18|c:\windows\system32\config\systemprofile") -eq 'Especial') -and (-not $por.ContainsKey('pasta|c:\users\public')) -and (-not $por.ContainsKey('pasta|c:\users\default')) -and
          (@($chaves | Select-Object -Unique).Count -eq $chaves.Count) -and (@($inv.Itens | Where-Object { $_.Estado -eq 'Registrado' }).Count -eq 0)
    if (-not $ok) { foreach ($i in $inv.Itens) { Write-Host ('      {0} => {1} [{2}]' -f $i.Chave, $i.Estado, ((Get-CodigosMotivo @($i.Motivos)) -join ',')) -ForegroundColor Yellow } }
    $semPl = Merge-InventarioPerfis -Cim $cim -ProfileList ([pscustomobject]@{ Completo = $false; Erro = 'acesso negado'; Entradas = @() }) -Pastas $pa -Raiz $r
    $ok -and (-not $semPl.Completo) -and (@($semPl.Itens | Where-Object { $_.Estado -eq 'Registrado' }).Count -eq 0) }
Test-Caso -Id 'S2.9' -Tipo Reproducao 'A06: na avaliação, pasta órfã e registro sem perfil aparecem [bloq] (nunca removíveis); conta local SEM perfil não vira perfil; nomes Unicode/longos intactos' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioBaseT
    $longo = 'Ana-Lúcia_Conceição-Ñandú-Øresund-' + ('x' * 60)
    $pu = New-PerfilT $longo "$DOM-1500" 400
    [void]$Script:PerfisT.Add($pu)
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path (Join-Path $Script:RaizPerfis 'órfã.antiga') -Force | Out-Null
    $Script:PLExtraT = @([pscustomobject]@{ Chave = "$DOM-1600"; Sid = "$DOM-1600"; Bak = $false; Caminho = (Join-Path $Script:RaizPerfis 'semprovedor') })
    $Script:ContasT[$SID_L2] = [pscustomobject]@{ Nome = 'semperfil'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-900); Origem = 'Local' }
    $p = Get-PlanoSelT
    $orfa = @($p.Itens | Where-Object { $_.Inventario -eq 'PastaOrfa' }); $reg = @($p.Itens | Where-Object { $_.Inventario -eq 'SomenteRegistro' })
    $u = Get-ItemT $p "$DOM-1500"
    foreach ($i in $p.Itens) { if ($Detalhado) { Write-Host ('      {0} | {1} | {2} | {3}' -f $i.Nome, $i.Inventario, $i.Estado, $i.Chave) } }
    Show-DiagT (($orfa.Count -eq 1) -and ($orfa[0].Estado -eq 'Bloqueado') -and ($orfa[0].Nome -eq 'órfã.antiga') -and ($reg.Count -eq 1) -and ($reg[0].Estado -eq 'Bloqueado') -and
               (-not (Get-ItemT $p $SID_L2)) -and ($u.Nome -eq $longo) -and ($u.Estado -eq 'Autorizado') -and ($p.Contadores.PastasOrfas -eq 1)) }
}

# =============================================================================
if (Test-Grupo 'S3') {
Write-Host ''; Write-Host '=== S3 — MODELO DA SELEÇÃO (A07) ===' -ForegroundColor Cyan
function New-ItemSelT { param([string]$Nome, [string]$Estado = 'Autorizado', [string]$Sid = '', [string]$Ramo = 'Local364')
    if (-not $Sid) { $Script:ContItemT++; $Sid = "$DOM-" + (2000 + $Script:ContItemT) }
    [pscustomobject]@{ Chave = ('{0}|c:\users\{1}' -f $Sid, $Nome.ToLowerInvariant()); Numero = 0; Nome = $Nome; Autoridade = 'empresa.exemplo'; SID = $Sid; Caminho = "C:\Users\$Nome"; Tipo = 'Domínio'
                       Estado = $Estado; Elegivel = ($Estado -in @('Autorizado', 'NaoAutorizado')); Ramo = $(if ($Estado -in @('Autorizado', 'NaoAutorizado')) { $Ramo } else { $null }); Motivos = @($(if ($Estado -eq 'Bloqueado') { '[ADMIN] administrador' } elseif ($Estado -eq 'Preservado') { '[ABAIXO_LIMITE] uso recente' } else { $null }) | Where-Object { $_ })
                       DiasSemUsoLocal = 400; UltimoUsoLocalUtc = $T0.AddDays(-400).ToString('o'); FonteLocal = 'Win32_UserProfile.LastUseTime'; EstadoAD = 'Presente'; PresencaAD = $null; Inventario = 'Registrado'; PreSelecionado = $false; Selecionado = $false } }
$Script:ContItemT = 0
function New-ItensSelT { @((New-ItemSelT 'ana'), (New-ItemSelT 'bruno'), (New-ItemSelT 'carla' 'Bloqueado'), (New-ItemSelT 'davi' 'Preservado'), (New-ItemSelT 'eva' 'NaoAutorizado'), (New-ItemSelT 'fabio'), (New-ItemSelT 'gil' 'Indeterminado')) }
function Get-NomesSelT { param($M) @(Get-ItensSelecionados -Modelo $M | ForEach-Object { $_.Nome }) -join ',' }
Test-Caso -Id 'S3.1' -Tipo Positivo 'Pré-seleção = SÓ os autorizados (elegível sem consentimento, bloqueado, indeterminado e preservado nunca); numeração estável: elegíveis primeiro' {
    if (-not $Script:Tem79) { return $false }
    $m = New-ModeloSelecao -Itens (New-ItensSelT)
    ((Get-NomesSelT $m) -eq 'ana,bruno,fabio') -and ((@($m.Itens | ForEach-Object { $_.Nome }) -join ',') -eq 'ana,bruno,fabio,eva,gil,carla,davi') -and ($m.Itens[0].Numero -eq 1) -and ((Get-MarcadorSelecao $m $m.Itens[5]) -eq '[bloq]') -and ((Get-MarcadorSelecao $m $m.Itens[0]) -eq '[x]') }
Test-Caso -Id 'S3.2' -Tipo Positivo 'Desmarcar e remarcar elegível; marcar BLOQUEADO não marca e devolve o motivo; número inexistente => mensagem' {
    if (-not $Script:Tem79) { return $false }
    $m = New-ModeloSelecao -Itens (New-ItensSelT)
    $null = Set-ItemSelecao -Modelo $m -Numeros @(2); $a = Get-NomesSelT $m
    $null = Set-ItemSelecao -Modelo $m -Numeros @(2); $b = Get-NomesSelT $m
    $msg = @(Set-ItemSelecao -Modelo $m -Numeros @(6, 4, 99))
    ($a -eq 'ana,fabio') -and ($b -eq 'ana,bruno,fabio') -and ((Get-NomesSelT $m) -eq 'ana,bruno,fabio') -and ($msg.Count -eq 3) -and ("$($msg[0])" -match 'ADMIN') -and ("$($msg[2])" -match 'não existe') }
Test-Caso -Id 'S3.3' -Tipo Positivo 'Selecionar TODOS marca só os selecionáveis; NENHUM desmarca; RESTAURAR volta à pré-seleção automática' {
    if (-not $Script:Tem79) { return $false }
    $m = New-ModeloSelecao -Itens (New-ItensSelT)
    Set-SelecaoTodos -Modelo $m -Marcar $false; $n = Get-NomesSelT $m
    Set-SelecaoTodos -Modelo $m -Marcar $true; $t = Get-NomesSelT $m
    $null = Set-ItemSelecao -Modelo $m -Numeros @(1); Reset-SelecaoAutomatica -Modelo $m; $r = Get-NomesSelT $m
    ($n -eq '') -and ($t -eq 'ana,bruno,fabio') -and ($r -eq 'ana,bruno,fabio') -and ($m.Desmarcados.Count -eq 0) }
Test-Caso -Id 'S3.4' -Tipo Positivo 'Intervalos: "1-3", "3-1", "1,5", "2-4,6" respeitam bloqueio; entrada inválida e fora da faixa são ignoradas' {
    if (-not $Script:Tem79) { return $false }
    $m = New-ModeloSelecao -Itens (New-ItensSelT)
    $e1 = (@(Expand-ComandoSelecao -Texto '1-3' -Max 7) -join ','); $e2 = (@(Expand-ComandoSelecao -Texto '3-1' -Max 7) -join ',')
    $e3 = (@(Expand-ComandoSelecao -Texto '2-4,6' -Max 7) -join ','); $e4 = @(Expand-ComandoSelecao -Texto '1;rm' -Max 7).Count; $e5 = (@(Expand-ComandoSelecao -Texto '6-12' -Max 7) -join ',')
    Set-SelecaoTodos -Modelo $m -Marcar $false
    $null = Set-ItemSelecao -Modelo $m -Numeros @(Expand-ComandoSelecao -Texto '1-7' -Max 7)
    ($e1 -eq '1,2,3') -and ($e2 -eq '1,2,3') -and ($e3 -eq '2,3,4,6') -and ($e4 -eq 0) -and ($e5 -eq '6,7') -and ((Get-NomesSelT $m) -eq 'ana,bruno,fabio') }
Test-Caso -Id 'S3.5' -Tipo Positivo 'Filtros e páginas preservam a seleção POR CHAVE (SID+caminho) e contam os selecionados fora da página/filtro' {
    if (-not $Script:Tem79) { return $false }
    $itens = @(1..30 | ForEach-Object { New-ItemSelT ('u{0:00}' -f $_) $(if ($_ % 3 -eq 0) { 'Bloqueado' } else { 'Autorizado' }) })
    $m = New-ModeloSelecao -Itens $itens
    $tot = @(Get-ItensSelecionados -Modelo $m).Count
    $m.Filtro = 'Bloqueados'; $vb = @(Get-ItensVisiveisSelecao -Modelo $m)
    $plano = [pscustomobject]@{ VersaoRegra = 1; ReferenciaUtc = $T0.ToString('o'); Contadores = (Get-ContadoresSelecao -Itens $itens); StatusConsultaAD = 'Completa'; MotivosAutorizacao = @() }
    $tl = Add-LinhasSeletorSemBackup -Modelo $m -Plano $plano -Largura 100 -Altura 30
    $m.Filtro = 'Todos'; $m.Pagina = 1; $t2 = Add-LinhasSeletorSemBackup -Modelo $m -Plano $plano -Largura 100 -Altura 30
    $selNums = @(Get-ItensSelecionados -Modelo $m | ForEach-Object { $_.Numero })
    $naPag = @($t2.ItensNaPagina | Where-Object { $selNums -contains $_ }).Count
    ($tot -eq 20) -and ($vb.Count -eq 10) -and (@(Get-ItensSelecionados -Modelo $m).Count -eq 20) -and ($tl.SelecionadosForaDaPagina -eq 20) -and ($t2.Paginas -ge 2) -and
    ($t2.Pagina -eq 1) -and ($naPag -ge 1) -and ($t2.SelecionadosForaDaPagina -eq (20 - $naPag)) }
Test-Caso -Id 'S3.6' -Tipo Reproducao 'Reconsulta: marcado que ficou BLOQUEADO é desmarcado com motivo; DESMARCADO pelo operador nunca é remarcado; novo elegível pré-selecionado; sumiço avisado' {
    if (-not $Script:Tem79) { return $false }
    $m = New-ModeloSelecao -Itens (New-ItensSelT)
    $null = Set-ItemSelecao -Modelo $m -Numeros @(2)   # operador desmarca bruno
    $sidDe = @{}; foreach ($i in $m.Itens) { $sidDe[$i.Nome] = $i.SID }   # a MESMA identidade (SID + caminho) na reconsulta
    $novos = @((New-ItemSelT 'ana' 'Bloqueado' $sidDe['ana']), (New-ItemSelT 'bruno' 'Autorizado' $sidDe['bruno']), (New-ItemSelT 'carla' 'Bloqueado' $sidDe['carla']), (New-ItemSelT 'davi' 'Autorizado' $sidDe['davi']), (New-ItemSelT 'eva' 'NaoAutorizado' $sidDe['eva']), (New-ItemSelT 'gil' 'Indeterminado' $sidDe['gil']))
    $r = Merge-SelecaoReconsulta -Modelo $m -Itens $novos
    $txt = @($r.Mensagens) -join ' | '
    if ($Detalhado) { Write-Host ('      sel={0} | {1}' -f (Get-NomesSelT $r.Modelo), $txt) }
    ((Get-NomesSelT $r.Modelo) -eq 'davi') -and ($txt -match 'ana: desmarcado na reconsulta') -and ($txt -match 'davi: passou a ser elegível') -and ($txt -match 'fabio: não aparece mais') -and ($r.Modelo.Desmarcados.ContainsKey($m.Itens[1].Chave)) }
Test-Caso -Id 'S3.7' -Tipo Positivo 'Seleção desabilitada (sem consentimento): nada pré-selecionado, todos [bloq], T não marca' {
    if (-not $Script:Tem79) { return $false }
    $m = New-ModeloSelecao -Itens (New-ItensSelT) -Habilitada $false
    Set-SelecaoTodos -Modelo $m -Marcar $true
    ((Get-NomesSelT $m) -eq '') -and (@($m.Itens | Where-Object { (Get-MarcadorSelecao $m $_) -ne '[bloq]' }).Count -eq 0) }
}

# =============================================================================
if (Test-Grupo 'S4') {
Write-Host ''; Write-Host '=== S4 — CONFIRMAÇÃO, EXECUTOR, REVALIDAÇÃO E ENTRADAS (A08–A10) ===' -ForegroundColor Cyan
# cenário: A = domínio 400 dias (ramo 364), L = conta LOCAL 280 dias (ramo 270 por identidade local), C = domínio 10 dias
function New-CenarioExecT {
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400
    $Script:PerfilL = New-PerfilT 'antigo' $SID_L 280
    $Script:PerfilC = New-PerfilT 'recente.EMPRESA' $SID_C 10
    Set-CenarioSel -Perfis @($Script:PerfilA, $Script:PerfilL, $Script:PerfilC) -Contas @{ $SID_L = [pscustomobject]@{ Nome = 'antigo'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-280); Origem = 'Local' } }
}
function Invoke-SelecaoT { param([string[]]$Respostas = @())
    Set-RespostasT $Respostas; Set-OperadorT
    try { & { Invoke-SelecaoSemBackup -Origem 'Menu' } *> $null; return $null }
    catch { Write-Host ("      exceção: {0}" -f $_.Exception.Message) -ForegroundColor Yellow; return $_.Exception.Message }
    finally { $Script:NaoPausar = $true; $Script:Silencioso = $true } }
function Get-UsuarioT { param($Item) [pscustomobject]@{ Nome = $Item.Nome; SID = $Item.SID; Perfil = $Item.Caminho; Tipo = $Item.Tipo; ContaLocal = $false; Ramo = $Item.Ramo } }
Test-Caso -Id 'S4.1' -Tipo Positivo 'A08: confirmação EXATA "EXCLUIR n" (n = selecionados) => Confirmado; minúsculas, outro número, vazio => Cancelado; nada selecionado => Cancelado sem pergunta' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT; $p = Get-PlanoSelT
    $sel = @($p.Itens | Where-Object { $_.Estado -eq 'Autorizado' })
    $r = New-Object System.Collections.ArrayList   # por POSIÇÃO: chave de hashtable não diferencia maiúsculas
    foreach ($resp in 'EXCLUIR 2', 'excluir 2', 'EXCLUIR 3', '', 'EXCLUIR  2') {
        Set-RespostasT @($resp); Set-OperadorT
        try { [void]$r.Add((& { Confirm-SelecaoSemBackup -Selecionados $sel } 6> $null)) } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true } }
    Clear-Chamadas; Set-OperadorT
    try { $vazio = & { Confirm-SelecaoSemBackup -Selecionados @() } 6> $null } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    if ($Detalhado) { Write-Host ('      sel={0} | {1} | vazio={2} | perguntas={3} | mut={4}' -f $sel.Count, ($r -join ','), $vazio, (Get-Chamadas 'Pergunta:*'), (Get-Mut)) }
    ($sel.Count -eq 2) -and (($r -join ',') -ceq 'Confirmado,Cancelado,Cancelado,Cancelado,Cancelado') -and
    ($vazio -eq 'Cancelado') -and ((Get-Chamadas 'Pergunta:*') -eq 0) -and ((Get-Mut) -eq 0) }
Test-Caso -Id 'S4.2' -Tipo Reproducao 'A08: identidade/caminho mudou entre a seleção e a confirmação => Replanejar (nada perguntado, nada executado)' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT; $p = Get-PlanoSelT
    $sel = @($p.Itens | Where-Object { $_.Estado -eq 'Autorizado' })
    $Script:PerfilA.LocalPath = (Join-Path $Script:RaizPerfis 'maria.EMPRESA.002')
    Set-RespostasT @('EXCLUIR 2'); Set-OperadorT
    try { $r = & { Confirm-SelecaoSemBackup -Selecionados $sel } 6> $null } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    ($r -eq 'Replanejar') -and ((Get-Chamadas 'Pergunta:*') -eq 0) -and ((Get-Mut) -eq 0) }
Test-Caso -Id 'S4.3' -Tipo Reproducao 'A08: PRÉ-SELEÇÃO NUNCA EXECUTA — sem operador (NaoPausar/Silencioso) o fluxo só avalia, mesmo autorizado: zero remoção, zero pergunta' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT
    $null = & { Invoke-SelecaoSemBackup -Origem 'Menu' } *> $null
    $s = $Script:Estado.SelecaoSemBackup
    Show-DiagT (((Get-Mut) -eq 0) -and ((Get-Chamadas 'Pergunta:*') -eq 0) -and $s -and (@($s.PreSelecao).Count -eq 2) -and (@($s.SelecaoFinal).Count -eq 0) -and ($s.Natureza -eq 'Leitura')) }
Test-Caso -Id 'S4.4' -Tipo Positivo 'Fluxo completo: C (plano) + "EXCLUIR 2" => remove SÓ os 2 perfis pré-selecionados; conta LOCAL PRESERVADA (Remove-LocalUser zero); 10 dias intocado; pós-condição e OperationId' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT
    $e = Invoke-SelecaoT -Respostas @('C', 'EXCLUIR 2')
    $s = $Script:Estado.SelecaoSemBackup; $p = $s.Plano
    $a = Get-ItemT $p $SID_A; $l = Get-ItemT $p $SID_L
    Show-DiagT (($null -eq $e) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_A") -eq 1) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_L") -eq 1) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_C") -eq 0) -and
               ((Get-Chamadas 'MUT:Remove-LocalUser:*') -eq 0) -and ((Get-Chamadas 'MUT:Backup:*') -eq 0) -and ($a.Acao -eq 'Removido') -and ($l.Acao -eq 'Removido') -and ($l.PosCondicao.ContaLocalPreservada -eq $true) -and
               ($s.Confirmacao -eq 'Confirmada') -and ("$($s.OperationId)" -match '-OP\d{3}$') -and ("$($a.OperationId)" -eq "$($s.OperationId)") -and ((Get-LogJ) -match 'SELECAO-RESULTADO \| ' + [regex]::Escape($s.OperationId))) }
Test-Caso -Id 'S4.5' -Tipo Positivo 'Desmarcar no seletor: "1" (desmarca o 1º), C, "EXCLUIR 1" => só o outro é removido; escolha final registrada ("desmarcou")' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT
    $e = Invoke-SelecaoT -Respostas @('1', 'C', 'EXCLUIR 1')
    $p = $Script:Estado.SelecaoSemBackup.Plano
    $prim = @($p.Itens | Where-Object { $_.EscolhaOperador -eq 'desmarcou' })
    Show-DiagT (($null -eq $e) -and ((Get-Chamadas 'MUT:Remove-CimInstance:*') -eq 1) -and ($prim.Count -eq 1) -and ((Get-Chamadas ("MUT:Remove-CimInstance:{0}" -f $prim[0].SID)) -eq 0) -and (@($Script:Estado.SelecaoSemBackup.SelecaoFinal).Count -eq 1)) }
Test-Caso -Id 'S4.6' -Tipo Reproducao 'A08: cancelar (X no seletor; confirmação errada) => nenhuma remoção, status sem sucesso' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT
    $e1 = Invoke-SelecaoT -Respostas @('X'); $m1 = Get-Mut; $c1 = $Script:Estado.SelecaoSemBackup.Confirmacao
    New-CenarioExecT
    $e2 = Invoke-SelecaoT -Respostas @('C', 'EXCLUIR 3'); $m2 = Get-Mut; $c2 = $Script:Estado.SelecaoSemBackup.Confirmacao
    ($null -eq $e1) -and ($m1 -eq 0) -and ($c1 -eq 'Cancelada') -and ($null -eq $e2) -and ($m2 -eq 0) -and ($c2 -eq 'Recusada') }
Test-Caso -Id 'S4.7' -Tipo Reproducao 'A08: marcar um BLOQUEADO (10 dias) no seletor não o inclui: "3", C, "EXCLUIR 2" remove só os 2 elegíveis' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT
    $e = Invoke-SelecaoT -Respostas @('3', 'C', 'EXCLUIR 2')
    Show-DiagT (($null -eq $e) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_C") -eq 0) -and ((Get-Chamadas 'MUT:Remove-CimInstance:*') -eq 2)) }
Test-Caso -Id 'S4.8' -Tipo Reproducao 'A09: chamada DIRETA do executor com -Politica SemBackupSelecao para um perfil de 10 dias => abortado na revalidação; zero remoção (nenhuma outra regra aplicada)' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT
    $u = [pscustomobject]@{ Nome = 'recente.EMPRESA'; SID = $SID_C; Perfil = $Script:PerfilC.LocalPath; Tipo = 'Domínio'; ContaLocal = $false; Ramo = 'Local364' }
    $r1 = & { Remove-UserProfileControlled -Usuario $u -Dias 0 -Politica 'SemBackupSelecao' } 6> $null
    $falsa = [pscustomobject]@{ Regra = 'AD9Meses'; Ramo = 'Local364'; Estado = 'Autorizado' }
    $r2 = & { Remove-UserProfileControlled -Usuario $u -Dias 0 -Politica 'SemBackupSelecao' -Decisao $falsa } 6> $null
    Show-DiagT (($r1 -eq $false) -and ($r2 -eq $false) -and ((Get-Mut) -eq 0) -and ($Script:Stats.UsuariosAbortados -eq 2)) }
Test-Caso -Id 'S4.9' -Tipo Reproducao 'Executor: critério confirmado AUSENTE ou DIVERGENTE (confirmado 270 fora do AD, agora 364) => [REPLANEJAR], zero remoção' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT
    $u = [pscustomobject]@{ Nome = 'maria.EMPRESA'; SID = $SID_A; Perfil = $Script:PerfilA.LocalPath; Tipo = 'Domínio'; ContaLocal = $false }
    $r1 = & { Remove-UserProfileControlled -Usuario $u -Dias 0 -Politica 'SemBackupSelecao' } 6> $null
    $u | Add-Member -NotePropertyName Ramo -NotePropertyValue 'Local270ForaAD'
    $r2 = & { Remove-UserProfileControlled -Usuario $u -Dias 0 -Politica 'SemBackupSelecao' } 6> $null
    Show-DiagT (($r1 -eq $false) -and ($r2 -eq $false) -and ((Get-Mut) -eq 0) -and (@($Script:Log | Where-Object { $_ -match 'REPLANEJAR' }).Count -ge 2)) }
Test-Caso -Id 'S4.10' -Tipo Reproducao 'A10: entre a seleção e a execução — uso NOVO, processo, administrador, AD (270: conta reapareceu) => alvo abortado; zero remoção; abortado registrado' {
    if (-not $Script:Tem79) { return $false }
    $res = [ordered]@{}
    foreach ($caso in 'Uso', 'Processo', 'Admin', 'ADPresente') {
        Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
        $pa = New-PerfilT 'maria.EMPRESA' $SID_A 400; $pb = New-PerfilT 'joao.EMPRESA' $SID_B 300
        Set-CenarioSel -Perfis @($pa, $pb); Set-AdT -AD @{ $SID_B = 'Ausente' }
        $plano = Get-PlanoSelT
        $alvo = if ($caso -eq 'ADPresente') { Get-ItemT $plano $SID_B } else { Get-ItemT $plano $SID_A }
        switch ($caso) {
            'Uso'        { $pa.LastUseTime = $T0.AddDays(-2) }
            'Processo'   { $Script:ProcMapT = @{ $SID_A = @([pscustomobject]@{ Nome = 'explorer.exe'; ProcessId = 777 }) } }
            'Admin'      { $Script:AdminsT = [pscustomobject]@{ Sids = @($SID_A); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true } }
            'ADPresente' { $Script:ADPres[$SID_B] = 'Presente' }
        }
        $ok = & { Remove-UserProfileControlled -Usuario (Get-UsuarioT $alvo) -Dias 0 -Politica 'SemBackupSelecao' -Decisao $alvo.Decisao } 6> $null
        $res[$caso] = ($alvo.Estado -eq 'Autorizado') -and ($ok -eq $false) -and ((Get-Mut) -eq 0) -and ($Script:Stats.UsuariosAbortados -eq 1)
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      falhou: {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'S4.11' -Tipo Positivo 'Revalidação SEM o cache da avaliação: a presença no AD é buscada DE NOVO no instante da remoção (ramo 270)' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $pb = New-PerfilT 'joao.EMPRESA' $SID_B 300; Set-CenarioSel -Perfis @($pb); Set-AdT -AD @{ $SID_B = 'Ausente' }
    $plano = Get-PlanoSelT; $alvo = Get-ItemT $plano $SID_B
    $antes = (Get-ChamadasADT "AD:Objeto:$SID_B").Count
    $ok = & { Remove-UserProfileControlled -Usuario (Get-UsuarioT $alvo) -Dias 0 -Politica 'SemBackupSelecao' -Decisao $alvo.Decisao } 6> $null
    $depois = (Get-ChamadasADT "AD:Objeto:$SID_B").Count
    # 7.10 (F2) — a ausência consulta TODAS as réplicas graváveis (2 nesta topologia): 2 buscas na avaliação e, sem cache, 2 de novo na revalidação
    Show-DiagT (($alvo.Estado -eq 'Autorizado') -and ($ok -eq $true) -and ($antes -eq 2) -and ($depois -ge ($antes + 2)) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_B") -eq 1)) }
Test-Caso -Id 'S4.12' -Tipo Reproducao 'Nenhum processo é encerrado pela seleção, mesmo com ForcarEncerramentoProcessos=true e operador presente; a CONTA nunca é removida (Assert-OperationAllowed Conta = falso nesta regra)' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT; $Script:Config.ForcarEncerramentoProcessos = $true; $plano = Get-PlanoSelT; $alvo = Get-ItemT $plano $SID_A
    $Script:ProcMapT = @{ $SID_A = @([pscustomobject]@{ Nome = 'agente.exe'; ProcessId = 999 }) }
    Set-RespostasT @('ENCERRAR'); Set-OperadorT
    try { $ok = & { Remove-UserProfileControlled -Usuario (Get-UsuarioT $alvo) -Dias 0 -Politica 'SemBackupSelecao' -Decisao $alvo.Decisao } 6> $null } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    $Script:Estado.PoliticaAtiva = 'SemBackupSelecao'; $conta = Assert-OperationAllowed -Operacao Conta -Tipo 'Local' -Silenciosa; $Script:Estado.PoliticaAtiva = 'Manual'
    Show-DiagT (($ok -eq $false) -and ((Get-Chamadas 'MUT:Stop-Process') -eq 0) -and ((Get-Mut) -eq 0) -and ($conta -eq $false)) }
Test-Caso -Id 'S4.13' -Tipo Positivo 'A09: opção 13 e item 3 do submenu 5 abrem o MESMO fluxo (Invoke-SelecaoSemBackup); itens 4 e 5 do submenu não removem nada (só mensagem)' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario
    Set-Mock 'Invoke-SelecaoSemBackup' { param($Origem) Add-Chamada "Fluxo:Selecao:$Origem" }
    Set-Mock 'Invoke-PoliticasPerfis' { param($Escopo, $Acao, $Origem, [switch]$ConsultarAD) Add-Chamada ('Fluxo:Politicas:{0}:{1}' -f $Escopo, $Acao) }
    Set-Mock 'Invoke-PoliticaInativos9MesesAD' { param($Origem) Add-Chamada 'Fluxo:AD9Meses' }
    Set-Mock 'Show-TelaPrincipal' { param($Mensagem) }
    Set-Mock 'Show-ExplicacaoOpcao' { param($Numero) Add-Chamada "Explicacao:$Numero" }
    Set-Mock 'Wait-Enter' { }
    Set-Mock 'Write-LinhasTela' { param($Linhas) foreach ($l in @($Linhas)) { [void]$Script:TelaT.Add($l) } }
    Set-Mock 'Get-DimensoesConsole' { ConvertTo-DimensoesConsole -LarguraJanela 100 -LarguraBuffer 100 -AlturaJanela 40 }
    Set-RespostasT @('13', '5', '3', '4', '5', '0', '0')
    & { Show-MenuTecnico } *> $null
    Show-DiagT (((Get-Chamadas 'Fluxo:Selecao:Menu') -eq 2) -and ((Get-Chamadas 'Fluxo:Politicas:*') -eq 0) -and ((Get-Chamadas 'Fluxo:AD9Meses') -eq 0) -and ((Get-Chamadas 'Explicacao:13') -eq 1) -and
               ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela -Linhas $Script:TelaT) -Texto 'Selecionar perfis — SEM BACKUP') -ge 1) -and ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela -Linhas $Script:TelaT) -Texto 'saiu do menu:') -ge 1)) }
Test-Caso -Id 'S4.14' -Tipo Positivo 'Simulação (WhatIf): C + ENTER => nenhum perfil alterado; ações "Simulado"; contadores simulados separados dos reais' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT; $Script:Estado.Simulacao = $true
    $e = Invoke-SelecaoT -Respostas @('C', '')
    $p = $Script:Estado.SelecaoSemBackup.Plano
    $sim = @($p.Itens | Where-Object { $_.Acao -eq 'Simulado' }).Count
    $Script:Estado.Simulacao = $false
    Show-DiagT (($null -eq $e) -and ((Get-Mut) -eq 0) -and ($sim -eq 2) -and ($Script:Stats.UsuariosExcluidos -eq 0) -and ($Script:StatsSimulados.UsuariosExcluidos -eq 2) -and ($Script:Estado.SelecaoSemBackup.Natureza -eq 'Simulada') -and
               ((Microsoft.PowerShell.Management\Test-Path -LiteralPath $Script:PerfilA.LocalPath))) }
Test-Caso -Id 'S4.15' -Tipo Reproducao 'Sem consentimento (padrão) o seletor só AVALIA: "T", C, "EXCLUIR 2" não executam nada (7.3.4+: sem consentimento em chave — com a trava destrutiva da execução o seletor só AVALIA)' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT; $Script:Config.PermitirSelecaoSemBackup = $false
    # 7.3.4 — a chave é legada (sem ela a seleção remove): o "só avalia" vem da trava destrutiva da execução (configuração inválida)
    if ($Script:Desde734) { $Script:Estado.DestrutivoBloqueado = $true }
    try { $e = Invoke-SelecaoT -Respostas @('T', 'C', 'EXCLUIR 2') } finally { $Script:Estado.DestrutivoBloqueado = $false }
    Show-DiagT (($null -eq $e) -and ((Get-Mut) -eq 0) -and (@($Script:Estado.SelecaoSemBackup.PreSelecao).Count -eq 0) -and (@($Script:Estado.SelecaoSemBackup.Plano.Itens | Where-Object { $_.Estado -eq 'NaoAutorizado' }).Count -eq 2)) }
}

# =============================================================================
if (Test-Grupo 'S5') {
Write-Host ''; Write-Host '=== S5 — RELATÓRIO DA SELEÇÃO E SIMULAÇÃO (A13) ===' -ForegroundColor Cyan
# execução real fictícia: administrador omitido, 2 removidos (1 conta LOCAL), 1 preservado, 1 nome malicioso
function Invoke-ExecucaoRelatorioT { param([switch]$Simulacao)
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel; $null = New-LogPastaT
    $pa = New-PerfilT 'maria.EMPRESA' $SID_A 400; $pl = New-PerfilT 'antigo' $SID_L 280; $pc = New-PerfilT 'recente.EMPRESA' $SID_C 10
    # nome com MARKUP só no caminho registrado (pasta inexistente: < e > são inválidos no Windows) => inventário inconsistente, visível no relatório
    $pm = [pscustomobject]@{ SID = $SID_D; LocalPath = (Join-Path $Script:RaizPerfis 'x<img src=q onerror=alert(1)>'); Special = $false; Loaded = $false; LastUseTime = $T0.AddDays(-9) }
    $adm = New-PerfilT 'chefe.EMPRESA' $SID_B 900
    Set-CenarioSel -Perfis @($pa, $pl, $pc, $pm, $adm) -Contas @{ $SID_L = [pscustomobject]@{ Nome = 'antigo'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-280); Origem = 'Local' } } `
                   -Admins ([pscustomobject]@{ Sids = @($SID_B); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true })
    if ($Simulacao) { $Script:Estado.Simulacao = $true }
    Set-RespostasT @('C', $(if ($Simulacao) { '' } else { 'EXCLUIR 2' })); Set-OperadorT
    try { & { Invoke-SelecaoSemBackup -Origem 'Menu' } *> $null } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    $Script:Estado.Simulacao = $false
    return (New-SnapshotExecucao) }
Test-Caso -Id 'S5.1' -Tipo Positivo 'A13: o snapshot RECONCILIA inventário -> omitidos -> listados -> elegíveis -> pré-seleção -> escolha final -> resultado por alvo; critério, versão e referência UTC' {
    if (-not $Script:Tem79) { return $false }
    $s = Invoke-ExecucaoRelatorioT; $x = @($s.Selecao)[0]; $c = $x.Contadores
    $al = @{}; foreach ($a in @($x.Alvos)) { $al[$a.SID] = $a }
    Show-DiagT ((@($s.Selecao).Count -eq 1) -and ($x.Inventario.Perfis -eq 5) -and (($c.Visiveis + $c.Omitidos) -eq 5) -and ($c.OmitidosAdministrador -eq 1) -and ($c.Elegiveis -eq 2) -and (@($x.PreSelecao).Count -eq 2) -and
               (@($x.SelecaoFinal).Count -eq 2) -and ($c.Removidos -eq 2) -and ($al[$SID_A].Acao -eq 'Removido') -and ($al[$SID_C].Acao -eq 'nenhuma') -and ($al[$SID_A].Backup -match 'Nenhum') -and
               ($x.VersaoRegra -eq 1) -and ("$($x.Criterio)" -match '364 dias ou mais') -and ($x.ReferenciaUtc -eq $T0.ToString('o')) -and ($x.Limites.Local270Utc -eq $T0.AddDays(-270).ToString('o')) -and
               ($x.Natureza -eq 'Real') -and ("$($x.OperationId)" -match '-OP\d{3}$') -and ($al[$SID_A].PresencaAD.Estado -eq 'Presente') -and ($al[$SID_L].PresencaAD.Estado -eq 'LocalConfirmada')) }
Test-Caso -Id 'S5.2' -Tipo Reproducao 'A13: NENHUMA conta removida como efeito implícito — contas locais removidas = 0 (a conta local do alvo foi preservada); perfis removidos = 2; backups = 0' {
    if (-not $Script:Tem79) { return $false }
    $s = Invoke-ExecucaoRelatorioT
    $r = $s.Metricas.Realizado
    Show-DiagT (($r.PerfisRemovidos -eq 2) -and ($r.ContasLocaisRemovidas -eq 0) -and ($r.BackupsCriadosVerificados -eq 0) -and ((Get-Chamadas 'MUT:Remove-LocalUser:*') -eq 0)) }
Test-Caso -Id 'S5.3' -Tipo Positivo 'A13/A14: HTML — seção da seleção com "SEM BACKUP", backup dispensado em texto, SID por alvo, pós-condição e conta preservada; nome com markup ESCAPADO; CSP mantida' {
    if (-not $Script:Tem79) { return $false }
    $s = Copy-ObjetoProfundo -Valor (Invoke-ExecucaoRelatorioT)
    $h = ConvertTo-RelatorioHtml -Snapshot $s
    ($h -match 'Seleção de perfis SEM BACKUP') -and ($h -match 'Backup: dispensado pela regra') -and ($h -match [regex]::Escape($SID_A)) -and ($h -match 'conta local preservada: True') -and
    ($h -notmatch '<img') -and ($h -match '&lt;img src=q onerror=alert\(1\)&gt;') -and ($h -match "Content-Security-Policy") -and ($h -match 'Pré-selecionados') -and ($h -match 'Escolha final do operador') -and ($h -notmatch '(?i)<script[^>]*src=') }
Test-Caso -Id 'S5.4' -Tipo Positivo 'A13: JSON e console vêm do MESMO snapshot — Selecao no JSON (só quando houve seleção) e linha "Seleção sem backup (regra v1)" no console' {
    if (-not $Script:Tem79) { return $false }
    $s = Copy-ObjetoProfundo -Valor (Invoke-ExecucaoRelatorioT)
    $j = ConvertTo-ObjetoRelatorioJson -Snapshot $s
    $lin = @(Get-LinhasRelatorioFinal -Snapshot $s | ForEach-Object { $_.Texto }) -join "`n"
    Reset-Cenario; $null = New-LogPastaT
    $j0 = ConvertTo-ObjetoRelatorioJson -Snapshot (Copy-ObjetoProfundo -Valor (New-SnapshotExecucao))
    ([bool]$j.Contains('Selecao')) -and (@($j.Selecao).Count -eq 1) -and (@($j.Selecao)[0].Contadores.Removidos -eq 2) -and (-not $j0.Contains('Selecao')) -and
    ($lin -match 'Seleção sem backup \(regra v1\)') -and ($lin -match 'SEM BACKUP · só o perfil local · removidos 2') }
Test-Caso -Id 'S5.5' -Tipo Reproducao 'A13: SIMULAÇÃO — efeitos REAIS zero e previstos à parte (snapshot, HTML "SIMULAÇÃO"); nenhum perfil tocado' {
    if (-not $Script:Tem79) { return $false }
    $s = Copy-ObjetoProfundo -Valor (Invoke-ExecucaoRelatorioT -Simulacao)
    $x = @($s.Selecao)[0]; $h = ConvertTo-RelatorioHtml -Snapshot $s
    Show-DiagT (((Get-Mut) -eq 0) -and ($s.Metricas.Realizado.PerfisRemovidos -eq 0) -and ($s.Metricas.Simulado.PerfisRemovidos -eq 2) -and ($x.Natureza -eq 'Simulada') -and ($x.Contadores.Simulados -eq 2) -and ($x.Contadores.Removidos -eq 0) -and
               ($h -match 'SIMULAÇÃO \(nada alterado\)') -and (Microsoft.PowerShell.Management\Test-Path -LiteralPath (Join-Path $Script:RaizPerfis 'maria.EMPRESA'))) }
Test-Caso -Id 'S5.6' -Tipo Reproducao 'A12/A13: snapshot FECHADO não muda quando o estado vivo da seleção é alterado depois (alvo, contadores, plano)' {
    if (-not $Script:Tem79) { return $false }
    $null = Invoke-ExecucaoRelatorioT
    $f = Close-SnapshotExecucao
    $vivo = $Script:Estado.SelecaoSemBackup
    $vivo.Plano.Itens[0].Acao = 'ADULTERADO'; $vivo.Plano.Contadores.Removidos = 99; $vivo.Confirmacao = 'ADULTERADA'; [void]$Script:Estado.SelecoesSemBackup.Add($vivo)
    $g = Get-SnapshotFechado
    $x = @($g.Selecao)
    ($x.Count -eq 1) -and ($x[0].Contadores.Removidos -eq 2) -and ($x[0].Confirmacao -eq 'Confirmada') -and (@($x[0].Alvos | Where-Object { $_.Acao -eq 'ADULTERADO' }).Count -eq 0) }
Test-Caso -Id 'S5.7' -Tipo Reproducao 'Privacidade: a seção da seleção no pacote de TELEMETRIA (opt-in) sai mascarada — nenhum nome de perfil, SID, domínio, DC ou caminho em claro; JSON válido; nada é enviado' {
    if (-not $Script:Tem79) { return $false }
    $null = Invoke-ExecucaoRelatorioT
    $Script:Config.GerarRelatorioJson = $true; $null = Close-SnapshotExecucao; $null = & { Write-JsonReport } 6> $null
    Set-Mock 'Invoke-EnvioTelemetria' { param($Url, $Corpo, $Cabecalhos, $TimeoutSeg) Add-Chamada 'Rede:Telemetria' }
    $corpo = Get-PacoteTelemetria
    $obj = $null; try { $obj = $corpo | ConvertFrom-Json } catch { }
    $claros = @($SID_A, $SID_L, $SID_B, 'maria.EMPRESA', 'antigo', 'chefe.EMPRESA', 'recente.EMPRESA', 'empresa.exemplo', 'dc1.empresa.exemplo', 'PC-TESTE', $Script:RaizPerfis) | Where-Object { $corpo.Contains($_) }
    if ($claros.Count) { Write-Host ('      em claro: {0}' -f ($claros -join ', ')) -ForegroundColor Yellow }
    $obj -and ($claros.Count -eq 0) -and $obj.Relatorio.PSObject.Properties['Selecao'] -and (@($obj.Relatorio.Selecao)[0].Contadores.Removidos -eq 2) -and ((Get-Chamadas 'Rede:*') -eq 0) }
}

# =============================================================================
if (Test-Grupo 'S6') {
Write-Host ''; Write-Host '=== S6 — TELA DO SELETOR, MENU, PAINEL E TEXTOS (A14) ===' -ForegroundColor Cyan
# verificações SOBRE OS OBJETOS da tela (Tests\TelaObjetos.ps1): segmentos, larguras e palavras — nada é juntado num texto
function New-PlanoTelaT { param([int]$N = 6)
    $nomes = @('maria.silva', 'joão.conceição', ('nome-muito-longo-sem-espacos-' + ('y' * 70)), '山田太郎', 'ana', 'Ñandú Øresund Ærø')
    $itens = @(for ($k = 0; $k -lt $N; $k++) {
        $e = @('Autorizado', 'Autorizado', 'Bloqueado', 'Indeterminado', 'Preservado', 'NaoAutorizado')[$k % 6]
        [pscustomobject]@{ Chave = ("{0}-{1}|c:\users\n{1}" -f $DOM, $k); Numero = 0; Nome = $nomes[$k % $nomes.Count] + $(if ($k -ge $nomes.Count) { "-$k" } else { '' }); Autoridade = 'empresa.exemplo'; SID = "$DOM-$(3000 + $k)"
                           Caminho = "C:\Users\n$k"; Tipo = 'Domínio'; Estado = $e; Elegivel = ($e -in @('Autorizado', 'NaoAutorizado')); Ramo = $(if ($e -in @('Autorizado', 'NaoAutorizado')) { @('Local364', 'Local270ForaAD')[$k % 2] } else { $null })
                           Motivos = @($(switch ($e) { 'Bloqueado' { '[ADMIN] membro do grupo Administradores, de outro grupo local privilegiado ou de grupo protegido configurado (direto ou aninhado)' } 'Indeterminado' { '[AD_AUSENCIA_NAO_COMPROVADA] ausência no AD não comprovada — adaptador indisponível' } 'Preservado' { '[ABAIXO_LIMITE] uso local há 12 dia(s)' } 'NaoAutorizado' { '[TRAVA] seleção sem backup desligada' } default { $null } }) | Where-Object { $_ })
                           DiasSemUsoLocal = 400 - $k; UltimoUsoLocalUtc = $T0.AddDays(-400 + $k).ToString('o'); FonteLocal = 'Win32_UserProfile.LastUseTime'; EstadoAD = @('Presente', 'AusenteComprovado', 'NaoConsultado', 'Erro')[$k % 4]
                           PresencaAD = $null; Inventario = 'Registrado'; FontesInventario = @('Win32_UserProfile', 'ProfileList', 'Pasta'); LocalEstado = 'Valido'; Explicacao = 'teste'; Privilegio = $null; PreSelecionado = $false; Selecionado = $false } })
    [pscustomobject]@{ VersaoRegra = 1; ReferenciaUtc = $T0.ToString('o'); Contadores = (Get-ContadoresSelecao -Itens $itens -Omitidos @([pscustomobject]@{ Categoria = 'Administrador' }, [pscustomobject]@{ Categoria = 'Servico' }))
                       StatusConsultaAD = 'Parcial'; MotivosAutorizacao = @(); Itens = $itens; Autorizada = $true } }
function Test-FraseT { param($Linhas, [string]$Frase) (Find-SequenciaPalavras -Palavras (Get-PalavrasTela -Linhas $Linhas) -Texto $Frase) -ge 1 }
function Get-ContagemFraseT { param($Linhas, [string]$Frase) Find-SequenciaPalavras -Palavras (Get-PalavrasTela -Linhas $Linhas) -Texto $Frase }
function Test-PadroesT { param($Linhas, [string[]]$Padroes) (Find-SequenciaPalavras -Palavras (Get-PalavrasTela -Linhas $Linhas) -Padroes $Padroes) -ge 1 }
Test-Caso -Id 'S6.1' -Tipo Positivo 'A14: seletor em 80, 100 e 120 colunas — nenhuma linha passa da largura (soma dos segmentos; CJK conta 2); critério EXATO e "SEM BACKUP" no topo; [x]/[bloq]; omitidos contados; nomes longos e Unicode inteiros (cada pedaço da quebra é um segmento)' {
    if (-not $Script:Tem79) { return $false }
    $pl = New-PlanoTelaT
    $ok = $true
    foreach ($w in 80, 100, 120) {
        $m = New-ModeloSelecao -Itens $pl.Itens
        $t = Add-LinhasSeletorSemBackup -Modelo $m -Plano $pl -Largura $w -Altura 60
        $largas = @($t.Linhas | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) })
        $wCol = if ($w -ge 100) { 24 } else { $w - 1 - 1 - 4 - 7 - 7 }
        $nomesOk = @($pl.Itens | Where-Object { $it = $_; @(Split-TextoPainel -Texto ('{0} · {1}' -f $it.Nome, $it.Autoridade) -Largura $wCol | Where-Object { @(Find-SegmentoTela -Linhas $t.Linhas -Texto $_).Count -eq 0 }).Count }).Count -eq 0
        $c = (Test-FraseT $t.Linhas 'SEM BACKUP') -and (Test-FraseT $t.Linhas 'uso local há 364 dias ou mais, OU há 270 dias ou mais') -and (@(Find-SegmentoTela -Linhas $t.Linhas -Texto '[x]').Count -ge 1) -and
             (@(Find-SegmentoTela -Linhas $t.Linhas -Texto '[bloq]').Count -ge 1) -and (Test-FraseT $t.Linhas 'omitidos: 1 administrador(es), 1 serviço(s), 0 sistema') -and (Test-FraseT $t.Linhas 'AD PARCIAL') -and
             (@(Find-SegmentoTela -Linhas $t.Linhas -Texto '[x]' -Cor 'Green').Count -ge 1)
        if ($largas.Count -or -not $nomesOk -or -not $c) { $ok = $false; Write-Host ("      {0} col: {1} linha(s) larga(s) | nomes={2} | conteúdo={3}" -f $w, $largas.Count, $nomesOk, $c) -ForegroundColor Yellow }
    }
    $ok }
Test-Caso -Id 'S6.2' -Tipo Positivo 'A14: 80x25 com 40 perfis => várias páginas; um perfil NUNCA se divide entre páginas; cada página cabe na altura; "Página x/y" e selecionados fora da página' {
    if (-not $Script:Tem79) { return $false }
    $pl = New-PlanoTelaT -N 40
    $m = New-ModeloSelecao -Itens $pl.Itens
    $t0 = Add-LinhasSeletorSemBackup -Modelo $m -Plano $pl -Largura 80 -Altura 25
    $vistos = @{}; $ok = ($t0.Paginas -ge 3)
    for ($pg = 0; $pg -lt $t0.Paginas; $pg++) {
        $m.Pagina = $pg; $t = Add-LinhasSeletorSemBackup -Modelo $m -Plano $pl -Largura 80 -Altura 25
        if (@($t.Linhas).Count -gt 24) { $ok = $false; Write-Host ("      página {0}: {1} linhas" -f $pg, @($t.Linhas).Count) -ForegroundColor Yellow }
        foreach ($n in @($t.ItensNaPagina)) { if ($vistos.ContainsKey($n)) { $ok = $false }; $vistos[$n] = $pg }
        if (-not (Test-FraseT $t.Linhas ('Página {0}/{1}' -f ($pg + 1), $t0.Paginas))) { $ok = $false }
    }
    $ok -and ($vistos.Count -eq 40) -and ($t0.SelecionadosForaDaPagina -ge 1) }
Test-Caso -Id 'S6.3' -Tipo Positivo 'A14: fallback ASCII — nenhum segmento do seletor/plano usa "≥" (viraria ">" e mudaria o critério); convertido segmento a segmento, o critério continua "364 dias ou mais"' {
    if (-not $Script:Tem79) { return $false }
    $pl = New-PlanoTelaT; $m = New-ModeloSelecao -Itens $pl.Itens
    $linhas = New-Object System.Collections.ArrayList
    foreach ($l in @((Add-LinhasSeletorSemBackup -Modelo $m -Plano $pl -Largura 100 -Altura 60).Linhas)) { [void]$linhas.Add($l) }
    Add-LinhasPlanoSelecao -Destino $linhas -Itens @($pl.Itens[0..1]) -Largura 100
    $segs = @(Find-SegmentoTela -Linhas $linhas)
    $conv = New-Object System.Collections.ArrayList
    foreach ($l in $linhas) { Add-LinhaTela -Destino $conv -Segmentos @(Get-SegmentosLinha $l | ForEach-Object { New-SegmentoTela (ConvertTo-TextoAsciiTela ([string]$_.T)) ([string]$_.C) }) }
    $foraAscii = @(Find-SegmentoTela -Linhas $conv | Where-Object { ([string]$_.T) -cmatch '[\u2000-\u25FF]' })
    (@($segs | Where-Object { ([string]$_.T).Contains([string][char]0x2265) }).Count -eq 0) -and (Test-FraseT $conv '364 dias ou mais') -and (Test-FraseT $conv '270 dias ou mais') -and ($foraAscii.Count -eq 0) }
Test-Caso -Id 'S6.4' -Tipo Positivo 'Menu: opções 0–14 preservadas (7.3.6+: 0–16, com 15 Rede e 16 Impressão); 13 = "Perfis SEM BACKUP — seleção" com nota da autorização DA SELEÇÃO (bloqueada: "[SÓ AVALIAÇÃO] Avaliação disponível; remoção bloqueada" — 7.10, F6; habilitada: "SEM BACKUP")' {
    if (-not $Script:Tem79) { return $false }
    $b = Get-ModeloMenuTecnico -Administrador $true -PermitirUEFI $false -Simulacao $false -Autorizacao365 $null -AutorizacaoManual $null -AutorizacaoSelecao $NEGA
    $h = Get-ModeloMenuTecnico -Administrador $true -PermitirUEFI $false -Simulacao $false -Autorizacao365 $null -AutorizacaoManual $null -AutorizacaoSelecao $OKA -AutorizacaoAD $NEGA
    $nums = @(@($b.Grupos) | ForEach-Object { @($_.Itens) } | ForEach-Object { [int]"$($_.Numero)" } | Sort-Object)
    $i13b = @(@($b.Grupos) | ForEach-Object { @($_.Itens) } | Where-Object { $_.Numero -eq '13' })[0]; $i13h = @(@($h.Grupos) | ForEach-Object { @($_.Itens) } | Where-Object { $_.Numero -eq '13' })[0]
    # 7.3.6+: as opções que os releases seguintes acrescentaram (Get-OpcoesMenuContrato, do Harness), exatas; antes da 7.3.6, 0–14
    (Test-SequenciaIgual $nums @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath)) -and ($i13b.Texto -eq 'Perfis SEM BACKUP — seleção') -and ($i13b.Nota.Marcador -eq '[SÓ AVALIAÇÃO]') -and ($i13b.Nota.Texto -match '^Avaliação disponível; remoção bloqueada') -and
    ($i13h.Nota.Marcador -eq '[HABILITADA]') -and ($i13h.Nota.Texto -match 'SEM BACKUP') -and $i13b.RequerAdm }
Test-Caso -Id 'S6.5' -Tipo Positivo 'Painel de políticas: Local >180 dias · Seleção 364/270d · AD >9m/Local >365 (só CLI/RMM); "SEM BACKUP" nas duas sem backup em TODAS as formas; resumo da última SELEÇÃO' {
    if (-not $Script:Tem79) { return $false }
    $aut = [pscustomobject]@{ Local180 = $NEGA; AD9Meses = $NEGA; Local365 = $OKA; SemBackupSelecao = $OKA }
    $pl = New-PlanoTelaT; $pl | Add-Member -NotePropertyName Contexto -NotePropertyValue 'SemBackupSelecao'; $pl | Add-Member -NotePropertyName ADConsultado -NotePropertyValue $true; $pl | Add-Member -NotePropertyName ColetadaEmSeg -NotePropertyValue 100.0; $pl | Add-Member -NotePropertyName Modo -NotePropertyValue 'Remocao'
    $mo = Get-ModeloPoliticas -Autorizacoes $aut -Plano $pl -AgoraSeg 160
    $ruins = 0
    foreach ($f in @(@{}, @{ Compacto = $true }, @{ UmaLinha = $true })) { $d = New-Object System.Collections.ArrayList; Add-LinhasPoliticas -Destino $d -Modelo $mo -Largura 100 @f; if ((Get-ContagemFraseT $d 'SEM BACKUP') -lt 2) { $ruins++ } }
    $cli = @($mo.Linhas | Where-Object { $_.Chave -eq 'CliRmm' })[0]
    (Test-SequenciaIgual @($mo.Linhas | ForEach-Object { $_.Chave }) @('Local180', 'SemBackupSelecao', 'CliRmm')) -and ($ruins -eq 0) -and $cli.Habilitada -and ($cli.Motivo -match 'só CLI/RMM: Local >365 dias') -and
    ($mo.Resumo -match '^Última seleção') -and ($mo.Resumo -match 'AD PARCIAL') -and (@($mo.Linhas | Where-Object { "$($_.Rotulo)".Length -gt 17 }).Count -eq 0) }
Test-Caso -Id 'S6.6' -Tipo Positivo 'Submenu da opção 5: itens 1, 2, 3 e 0; o 3 é a seleção SEM BACKUP (= opção 13); AD >9 meses e Local >365 dias só por CLI/RMM' {
    if (-not $Script:Tem79) { return $false }
    $mo = Get-ModeloPoliticas -Autorizacoes ([pscustomobject]@{ Local180 = $NEGA; AD9Meses = $NEGA; Local365 = $NEGA; SemBackupSelecao = $NEGA })
    $d = New-Object System.Collections.ArrayList; Add-LinhasMenuPoliticas -Destino $d -Modelo $mo -Largura 100
    # 7.3.1 — números no estilo do painel de referência ("[ n]", cor de leitura; o ciano fica no título da seção)
    $itens = @(Find-SegmentoTela -Linhas $d -Padrao '^\[ \d\]$' | ForEach-Object { ([string]$_.T).Trim() -replace '^\[ (\d)\]$', '$1' })
    (Test-SequenciaIgual $itens @('1', '2', '3', '0')) -and (Test-FraseT $d 'Selecionar perfis — SEM BACKUP') -and (Test-FraseT $d 'opção 13') -and (Test-FraseT $d 'CLI/RMM') -and
    (-not (Test-FraseT $d 'Remover — AD >9 meses')) -and (-not (Test-FraseT $d 'Remover — Local >365 dias')) }
Test-Caso -Id 'S6.7' -Tipo Positivo 'Detalhes de um perfil (D n): SID, caminho, fontes do inventário, uso local com a ressalva "não é logon interativo confirmado", presença (código, cobertura, idade) e todos os motivos' {
    if (-not $Script:Tem79) { return $false }
    $it = (New-PlanoTelaT).Itens[3]; $it.PresencaAD = [pscustomobject]@{ Estado = 'Erro'; Codigo = 'AD_ADAPTADOR'; Motivo = 'adaptador indisponível'; Fonte = 'objectSid/sIDHistory'; Cobertura = 'Nenhuma'; IdadeSeg = 4.5 }
    $d = New-Object System.Collections.ArrayList; Add-LinhasDetalheItemSelecao -Destino $d -Item $it -Largura 100
    (Test-FraseT $d ('SID: {0}' -f $it.SID)) -and (Test-FraseT $d ('Caminho: {0}' -f $it.Caminho)) -and (Test-FraseT $d 'fontes: Win32_UserProfile, ProfileList, Pasta)') -and (Test-FraseT $d 'não é logon interativo confirmado.') -and
    (Test-PadroesT $d @('Erro', '\[AD_ADAPTADOR\]')) -and (Test-FraseT $d 'cobertura: Nenhuma;') -and (Test-PadroesT $d @('idade:', '4[,.]5', 's')) -and (Test-PadroesT $d @('\[AD_AUSENCIA_NAO_COMPROVADA\]')) }
Test-Caso -Id 'S6.8' -Tipo Positivo 'Plano final: quantidade + "SEM BACKUP", um bloco por alvo (SID, critério) e o que NÃO acontece (nenhuma conta, nenhum processo encerrado, revalidação)' {
    if (-not $Script:Tem79) { return $false }
    $its = @((New-PlanoTelaT).Itens[0..1])
    $d = New-Object System.Collections.ArrayList; Add-LinhasPlanoSelecao -Destino $d -Itens $its -Largura 80
    (Test-FraseT $d '2 perfil(is) — SEM BACKUP') -and (Test-FraseT $d ('SID {0}' -f $its[0].SID)) -and (Test-FraseT $d ('SID {0}' -f $its[1].SID)) -and (Test-FraseT $d 'critério: 364 dias ou mais') -and
    (Test-FraseT $d 'nenhuma conta local ou do AD é removida') -and (Test-FraseT $d 'nenhum processo é encerrado.') -and (Test-PadroesT $d @('revalidado')) }
Test-Caso -Id 'S6.9' -Tipo Positivo 'Explicação da opção 13 (mostrada antes do fluxo): critério exato, SEM BACKUP, só o perfil, consentimento próprio, EXCLUIR <quantidade> e CLI/RMM para as regras antigas (7.3.4+: sem consentimento — "sem travas de configuração" e Entra ID preservado)' {
    if (-not $Script:Tem79) { return $false }
    $t = @($Script:ExplicacoesMenu['13'])
    # 7.3.4 — o consentimento PRÓPRIO deixou de existir (decisão do usuário): o texto diz que não há travas e que o Entra ID fica preservado
    $consent = if ($Script:Desde734) { (@($t | Where-Object { $_ -match 'PermitirSelecaoSemBackup' }).Count -eq 0) -and (@($t | Where-Object { $_ -match 'Sem travas de configuração' -and $_ -match 'Entra ID fica sempre preservado' }).Count -eq 1) }
               else { @($t | Where-Object { $_ -match 'PermitirSelecaoSemBackup' }).Count -eq 1 }
    (@($t | Where-Object { $_ -match '364 dias ou mais' }).Count -ge 1) -and (@($t | Where-Object { $_ -match '270 dias ou mais' }).Count -ge 1) -and (@($t | Where-Object { $_ -match 'SEM BACKUP' }).Count -ge 1) -and
    (@($t | Where-Object { $_ -match 'só o PERFIL' }).Count -eq 1) -and $consent -and (@($t | Where-Object { $_ -match 'EXCLUIR <quantidade>' }).Count -eq 1) -and
    (@($t | Where-Object { $_ -match 'CLI/RMM' }).Count -eq 1) -and (@($t | Where-Object { $_ -match 'Atalho da regra AD >9 meses' }).Count -eq 0) }
Test-Caso -Id 'S6.10' -Tipo Regressao 'Redesenho com a quebra de texto MEMORIZADA no modelo: a marca muda na hora ([x] -> [ ]), a largura nova não herda linhas da anterior e o modelo da reconsulta começa sem memória' {
    if (-not $Script:Tem79) { return $false }
    $pl = New-PlanoTelaT -N 12; $m = New-ModeloSelecao -Itens $pl.Itens
    $t1 = Add-LinhasSeletorSemBackup -Modelo $m -Plano $pl -Largura 100 -Altura 60
    $x1 = @(Find-SegmentoTela -Linhas $t1.Linhas -Texto '[x]').Count
    $null = Set-ItemSelecao -Modelo $m -Numeros @(1)
    $t2 = Add-LinhasSeletorSemBackup -Modelo $m -Plano $pl -Largura 100 -Altura 60
    $x2 = @(Find-SegmentoTela -Linhas $t2.Linhas -Texto '[x]').Count; $v2 = @(Find-SegmentoTela -Linhas $t2.Linhas -Texto '[ ]').Count
    $t3 = Add-LinhasSeletorSemBackup -Modelo $m -Plano $pl -Largura 80 -Altura 60
    $largas = @($t3.Linhas | Where-Object { (Get-LarguraLinhaObj $_) -gt 79 }).Count
    $r = Merge-SelecaoReconsulta -Modelo $m -Itens $pl.Itens
    ($m.CacheTextos.Count -ge 24) -and ($x2 -eq ($x1 - 1)) -and ($v2 -ge 1) -and ($largas -eq 0) -and ($r.Modelo.CacheTextos.Count -eq 0) }
}

# =============================================================================
if (Test-Grupo 'R2') {
Write-Host ''; Write-Host '=== R2 — ORÇAMENTO DO AD: SALDO MONOTÔNICO EM CADA ETAPA (A11) ===' -ForegroundColor Cyan
$Script:TemR2 = (Test-FuncaoExiste 'Get-TimeoutEtapaAD') -and (Test-FuncaoExiste 'Get-EtapaAD') -and (Test-FuncaoExiste 'Test-RespostaADForaDoPrazo')
# relógio monotônico controlado; cada etapa registra o timeout recebido e CONSOME tempo ($Script:CustoT[etapa])
function Set-OrcamentoT { param([double]$Saldo, [hashtable]$Custo = @{}, [scriptblock]$DepoisTopo = $null)
    Reset-Cenario
    $Script:MonoT = 1000.0; $Script:CustoT = $Custo; $Script:DepoisTopoT = $DepoisTopo; $Script:CancelT = $false
    Set-Mock 'Get-SegundosMonotonicos' { $Script:MonoT }
    Set-Mock 'Initialize-AdaptadorLDAP' { [pscustomobject]@{ Disponivel = $true; Erro = $null } }
    Set-Mock 'Test-CancelamentoSolicitado' { [bool]$Script:CancelT }
    Set-Mock 'Get-TopologiaDominioAD' { param($SidDominio, $TimeoutSeg) Add-Chamada ("AD:Topologia:{0}" -f $TimeoutSeg); $Script:MonoT += [double]("0$($Script:CustoT['Topologia'])"); if ($Script:DepoisTopoT) { & $Script:DepoisTopoT }; New-TopoT }
    Set-Mock 'Read-ObjetoADPorSid' { param($Servidor, $DominioDns, $Sid, $TimeoutSeg) Add-Chamada ("AD:Objeto:{0}" -f $TimeoutSeg); $Script:MonoT += [double]("0$($Script:CustoT['Objeto'])"); New-BuscaT -Objetos $(if ($Script:CustoT['Ausente']) { @() } else { @(New-ObjT -Sid $Sid) }) }
    Set-Mock 'Read-GruposTokenAD' { param($Servidor, $ObjectGuid, $TimeoutSeg) Add-Chamada ("AD:Grupos:{0}" -f $TimeoutSeg); $Script:MonoT += [double]("0$($Script:CustoT['Grupos'])"); [pscustomobject]@{ Sucesso = $true; Sids = @("$DOM-513"); Erro = $null } }
    Set-Mock 'Read-LastLogonDC' { param($Servidor, $ObjectGuid, $TimeoutSeg) Add-Chamada ("AD:LastLogon:{0}" -f $TimeoutSeg); [pscustomobject]@{ Servidor = $Servidor; Sucesso = $true; LastLogon = $T0.AddDays(-400).ToFileTimeUtc().ToString(); SidObjeto = $SID_A; Erro = $null } }
    Set-Mock 'Read-LastLogonDCLote' { param($Servidores, $ObjectGuid, $TimeoutSeg) Add-Chamada ("AD:LastLogonLote:{0}" -f $TimeoutSeg); @($Servidores | ForEach-Object { [pscustomobject]@{ Servidor = $_; Sucesso = $true; LastLogon = $T0.AddDays(-400).ToFileTimeUtc().ToString(); SidObjeto = $SID_A; Erro = $null } }) }
    Use-Original 'Get-PrivilegioContaAD'
    $Script:Config.TimeoutConsultaADSegundos = 15
    $Script:PrazoAvaliacaoADSeg = $Script:MonoT + $Saldo }
function Get-TimeoutsT { @(Get-ChamadasADT | ForEach-Object { [double](($_ -split ':')[-1]) }) }
Test-Caso -Id 'R2.1' -Tipo Unitario 'Get-TimeoutEtapaAD (pura): sem prazo => configurado; saldo 3,7 com 15 configurados => 3; saldo 45,9 => 15; saldo 1 => 1; saldo 0,99 ou negativo => NÃO inicia' {
    if (-not $Script:TemR2) { return $false }
    $a = Get-TimeoutEtapaAD -ConfiguradoSeg 15 -PrazoSeg $null -AgoraSeg 100; $b = Get-TimeoutEtapaAD -ConfiguradoSeg 15 -PrazoSeg 103.7 -AgoraSeg 100
    $c = Get-TimeoutEtapaAD -ConfiguradoSeg 15 -PrazoSeg 145.9 -AgoraSeg 100; $d = Get-TimeoutEtapaAD -ConfiguradoSeg 45 -PrazoSeg 101 -AgoraSeg 100
    $e = Get-TimeoutEtapaAD -ConfiguradoSeg 15 -PrazoSeg 100.99 -AgoraSeg 100; $f = Get-TimeoutEtapaAD -ConfiguradoSeg 15 -PrazoSeg 99 -AgoraSeg 100
    ($a.Iniciar -and $a.TimeoutSeg -eq 15) -and ($b.Iniciar -and $b.TimeoutSeg -eq 3) -and ($c.TimeoutSeg -eq 15) -and ($d.Iniciar -and $d.TimeoutSeg -eq 1) -and (-not $e.Iniciar) -and (-not $f.Iniciar) -and ("$($e.Motivo)" -match 'saldo') }
Test-Caso -Id 'R2.2' -Tipo Reproducao 'Prazo EXATO: agora = prazo já é interrupção (">=", antes ">")' {
    if (-not $Script:TemR2) { return $false }
    Set-OrcamentoT -Saldo 0
    $i = Get-InterrupcaoConsultaAD; $t = Test-RespostaADForaDoPrazo
    $Script:PrazoAvaliacaoADSeg = $null
    ("$i" -match 'esgotado') -and $t }
Test-Caso -Id 'R2.3' -Tipo Reproducao 'Invólucros SEM +5 s: objeto, lastLogon, grupos e lote paralelo repassam EXATAMENTE o timeout da etapa ao executor com tempo-limite' {
    if (-not $Script:TemR2) { return $false }
    Reset-Cenario
    foreach ($n in 'Read-ObjetoADPorSid', 'Read-LastLogonDC', 'Read-GruposTokenAD', 'Read-LastLogonDCLote') { Use-Original $n }
    Set-Mock 'Invoke-ComTempoLimite' { param($Bloco, $Argumentos, $TimeoutSeg) Add-Chamada ("TL:{0}" -f $TimeoutSeg); [pscustomobject]@{ Concluido = $false; Resultado = @(); Erro = 'teste' } }
    Set-Mock 'Invoke-BlocoParalelo' { param($Bloco, $Itens, $ArgumentosExtras, $TimeoutSeg, $Limite) Add-Chamada ("TL:{0}" -f $TimeoutSeg); @() }
    $null = Read-ObjetoADPorSid -Servidor 'dc1' -DominioDns 'empresa.exemplo' -Sid $SID_A -TimeoutSeg 3
    $null = Read-LastLogonDC -Servidor 'dc1' -ObjectGuid 'g' -TimeoutSeg 3
    $null = Read-GruposTokenAD -Servidor 'dc1' -ObjectGuid 'g' -TimeoutSeg 3
    $null = Read-LastLogonDCLote -Servidores @('dc1', 'dc2') -ObjectGuid 'g' -TimeoutSeg 3
    $tl = @($Script:Chamadas | Where-Object { $_ -like 'TL:*' })
    if (($tl -join ',') -ne 'TL:3,TL:3,TL:3,TL:3') { Write-Host ('      {0}' -f ($tl -join ',')) -ForegroundColor Yellow }
    ($tl -join ',') -eq 'TL:3,TL:3,TL:3,TL:3' }
Test-Caso -Id 'R2.4' -Tipo Reproducao 'QA (saldo 1 s): topologia recebe 1 s (não 45) e consome o saldo => privilégio AD_PRAZO_ESGOTADO e atividade não-inativa; NENHUMA etapa depois' {
    if (-not $Script:TemR2) { return $false }
    Set-OrcamentoT -Saldo 1 -Custo @{ Topologia = 1 }
    $p = Get-PrivilegioContaAD -Sid $SID_A
    $tp = @(Get-TimeoutsT); $nP = @(Get-ChamadasADT).Count
    Set-OrcamentoT -Saldo 1 -Custo @{ Topologia = 1 }
    $ev = Get-EvidenciaAtividadeAD -Sid $SID_A -LimiteUtc (Get-LimiteInatividadeMesesUtc -AgoraUtc $T0) -AgoraUtc $T0
    $tA = @(Get-TimeoutsT); $nA = @(Get-ChamadasADT).Count
    $Script:PrazoAvaliacaoADSeg = $null
    Show-DiagT (($p.Privilegiada -ne $false) -and ("$($p.Codigo)" -eq 'AD_PRAZO_ESGOTADO') -and ($nP -eq 1) -and ($tp[0] -le 1) -and ($ev.Avaliacao.Estado -ne 'InativoConfirmado') -and ($nA -eq 1) -and ($tA[0] -le 1)) }
Test-Caso -Id 'R2.5' -Tipo Reproducao 'Saldo ABAIXO do mínimo (0,5 s) ao entrar => ZERO chamadas de rede (privilégio, atividade e presença); nada concluído' {
    if (-not $Script:TemR2) { return $false }
    Set-OrcamentoT -Saldo 0.5
    $p = Get-PrivilegioContaAD -Sid $SID_A
    $ev = Get-EvidenciaAtividadeAD -Sid $SID_A -LimiteUtc (Get-LimiteInatividadeMesesUtc -AgoraUtc $T0) -AgoraUtc $T0
    $pr = Get-EvidenciaPresencaAD -Sid $SID_A -Tipo 'Domínio' -Consultar
    $Script:PrazoAvaliacaoADSeg = $null
    Show-DiagT ((@(Get-ChamadasADT).Count -eq 0) -and ($p.Privilegiada -ne $false) -and ($ev.Avaliacao.Estado -ne 'InativoConfirmado') -and ($pr.Estado -eq 'Timeout') -and (-not $pr.ForaAD)) }
Test-Caso -Id 'R2.6' -Tipo Reproducao 'SUBSEGUNDO e resposta TARDIA: saldo 1,5 s; a busca do objeto volta depois do prazo com "nenhum objeto" => presença Timeout (NUNCA AusenteComprovado); timeouts sempre <= saldo' {
    if (-not $Script:TemR2) { return $false }
    Set-OrcamentoT -Saldo 1.5 -Custo @{ Topologia = 0.2; Objeto = 2; Ausente = 1 }
    $pr = Get-EvidenciaPresencaAD -Sid $SID_A -Tipo 'Domínio' -Consultar
    $ts = @(Get-TimeoutsT)
    $Script:PrazoAvaliacaoADSeg = $null
    Show-DiagT (($pr.Estado -eq 'Timeout') -and (-not $pr.ForaAD) -and ($ts.Count -eq 2) -and ($ts[0] -le 1) -and ($ts[1] -le 1) -and ((Get-ChamadasADT 'AD:Objeto:*').Count -eq 1)) }
Test-Caso -Id 'R2.7' -Tipo Reproducao 'ESC entre etapas: cancelamento depois da topologia => presença indeterminada (AD_CANCELADO), privilégio indeterminado; nenhuma busca/grupo depois' {
    if (-not $Script:TemR2) { return $false }
    Set-OrcamentoT -Saldo 600 -DepoisTopo { $Script:CancelT = $true }
    $pr = Get-EvidenciaPresencaAD -Sid $SID_A -Tipo 'Domínio' -Consultar
    $n1 = @(Get-ChamadasADT 'AD:Objeto:*').Count
    Set-OrcamentoT -Saldo 600 -DepoisTopo { $Script:CancelT = $true }
    $p = Get-PrivilegioContaAD -Sid $SID_A
    $n2 = @(Get-ChamadasADT | Where-Object { $_ -like 'AD:Objeto:*' -or $_ -like 'AD:Grupos:*' }).Count
    $Script:PrazoAvaliacaoADSeg = $null
    Show-DiagT (($pr.Estado -eq 'Indeterminado') -and ($pr.Codigo -eq 'AD_CANCELADO') -and ($n1 -eq 0) -and ($p.Privilegiada -ne $false) -and ($n2 -eq 0)) }
Test-Caso -Id 'R2.8' -Tipo Positivo 'Saldo confortável (600 s): topologia e busca recebem os timeouts CONFIGURADOS (45 e 15) e a presença conclui (AusenteComprovado só com busca no prazo)' {
    if (-not $Script:TemR2) { return $false }
    Set-OrcamentoT -Saldo 600 -Custo @{ Ausente = 1 }
    $pr = Get-EvidenciaPresencaAD -Sid $SID_A -Tipo 'Domínio' -Consultar
    $ts = @(Get-TimeoutsT)
    $Script:PrazoAvaliacaoADSeg = $null
    # 7.10 (F2) — topologia (45) e uma busca por réplica GRAVÁVEL (2 nesta topologia), cada uma com o timeout configurado (15)
    ($pr.Estado -eq 'AusenteComprovado') -and $pr.ForaAD -and (($ts -join ',') -eq '45,15,15') }
Test-Caso -Id 'R2.9' -Tipo Reproducao 'Revalidação da seleção sem rodada ativa tem PRAZO PRÓPRIO: expira na topologia => presença não comprovada, alvo abortado, nenhuma busca e nenhuma remoção' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $pb = New-PerfilT 'joao.EMPRESA' $SID_B 300; Set-CenarioSel -Perfis @($pb); Set-AdT -AD @{ $SID_B = 'Ausente' }
    $plano = Get-PlanoSelT; $alvo = Get-ItemT $plano $SID_B
    Clear-Chamadas; $Script:PrazoAvaliacaoADSeg = $null
    # a avaliação reinstala o relógio FIXO da evidência temporal simulada: o relógio volta a ser o controlado pelo teste
    $Script:MonoT = 1000.0; Set-Mock 'Get-SegundosMonotonicos' { $Script:MonoT }
    Set-Mock 'Get-TopologiaDominioAD' { param($SidDominio, $TimeoutSeg) Add-Chamada ("AD:Topologia:{0}" -f $TimeoutSeg); $Script:MonoT += 100000; New-TopoT }
    $u = [pscustomobject]@{ Nome = $alvo.Nome; SID = $alvo.SID; Perfil = $alvo.Caminho; Tipo = $alvo.Tipo; ContaLocal = $false; Ramo = $alvo.Ramo }
    $ok = & { Remove-UserProfileControlled -Usuario $u -Dias 0 -Politica 'SemBackupSelecao' -Decisao $alvo.Decisao } 6> $null
    Show-DiagT (($alvo.Estado -eq 'Autorizado') -and ($ok -eq $false) -and ((Get-ChamadasADT 'AD:Topologia:*').Count -ge 1) -and ((Get-ChamadasADT 'AD:Objeto:*').Count -eq 0) -and ((Get-Mut) -eq 0) -and ($null -eq $Script:PrazoAvaliacaoADSeg)) }
Test-Caso -Id 'R2.10' -Tipo Contrato 'Limites de cancelamento DECLARADOS no código: a API síncrona (LDAP) recebe o timeout da etapa e a interrupção só vale ENTRE etapas' {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Get-TimeoutEtapaAD' }, $true)
    $g = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Invoke-ComTempoLimite' }, $true)
    [bool]$f -and [bool]$g -and ("$($f.Extent.Text)$($g.Extent.Text)" -match '(?i)síncron') }
}

# =============================================================================
if (Test-Grupo 'R3') {
Write-Host ''; Write-Host '=== R3 — SNAPSHOT DESTACADO E IMUTÁVEL (A12) ===' -ForegroundColor Cyan
$Script:TemR3 = (Test-FuncaoExiste 'Copy-ObjetoProfundo') -and (Test-FuncaoExiste 'Get-SnapshotFechado') -and (Test-FuncaoExiste 'ConvertTo-ObjetoRelatorioJson')
function New-ExecucaoFechadaT {
    Reset-Cenario; $null = New-LogPastaT
    $Script:Ambiente.Computador = 'PC-ANTES'
    $Script:Stats.ArquivosRemovidos = 1
    $null = Add-OperacaoRegistro -Tipo 'Limpeza' -Rotulo 'temporários' -Modulo 'Limpeza' -Itens 1 -Bytes 100
    Add-BackupEvidencia -Evidencia ([pscustomobject]@{ Conta = 'maria'; Destino = 'D:\bkp\maria'; Arquivos = 3; Manifesto = 'm.json'; HashManifesto = 'AB'; Limites = @('ACL não copiada'); Detalhe = [ordered]@{ Lista = (New-Object System.Collections.ArrayList) } })
    $null = Close-SnapshotExecucao }
Test-Caso -Id 'R3.1' -Tipo Reproducao 'QA: mutação ANINHADA do estado vivo depois do fechamento (operação, backup, contadores, ambiente) não altera o snapshot fechado' {
    if (-not $Script:TemR3) { return $false }
    New-ExecucaoFechadaT
    $Script:RegistroOperacoes[0].Itens = 999; $Script:Estado.Backups[0].Arquivos = 7; [void]$Script:Estado.Backups[0].Detalhe.Lista.Add('x')
    $Script:Stats.ArquivosRemovidos = 9; $Script:Ambiente.Computador = 'PC-DEPOIS'; $null = Add-OperacaoRegistro -Tipo 'Limpeza' -Rotulo 'depois' -Itens 5
    $g = Get-SnapshotFechado
    ($g.Operacoes.Count -eq 1) -and ($g.Operacoes[0].Itens -eq 1) -and ($g.Backups[0].Arquivos -eq 3) -and (@($g.Backups[0].Detalhe.Lista).Count -eq 0) -and ($g.Contadores.ArquivosRemovidos -eq 1) -and ($g.Contexto.Computador -eq 'PC-ANTES') }
Test-Caso -Id 'R3.2' -Tipo Reproducao 'Consumidor que altera o que RECEBEU não altera a evidência: a próxima leitura é a original' {
    if (-not $Script:TemR3) { return $false }
    New-ExecucaoFechadaT
    $g = Get-SnapshotFechado; $g.Operacoes[0].Itens = 555; $g.Contexto.Computador = 'X'; $g.Contadores.ArquivosRemovidos = 77
    $h = Get-SnapshotFechado
    ($h.Operacoes[0].Itens -eq 1) -and ($h.Contexto.Computador -eq 'PC-ANTES') -and ($h.Contadores.ArquivosRemovidos -eq 1) }
Test-Caso -Id 'R3.3' -Tipo Reproducao 'Produtor que ADULTERA o snapshot guardado => leitura RECUSADA (SHA-256 do texto canônico); nenhum artefato gerado dele' {
    if (-not $Script:TemR3) { return $false }
    New-ExecucaoFechadaT
    $Script:Estado.Fechamento.Contexto.Computador = 'PC-ADULTERADO'
    $erro = $null; try { $null = Get-SnapshotFechado } catch { $erro = $_.Exception.Message }
    "$erro" -match 'ALTERADO depois do fechamento' }
Test-Caso -Id 'R3.4' -Tipo Positivo 'Segunda geração IDÊNTICA: duas leituras => mesmo texto canônico; dois JSON do mesmo snapshot => mesmo texto' {
    if (-not $Script:TemR3) { return $false }
    New-ExecucaoFechadaT
    $a = Get-SnapshotFechado; $b = Get-SnapshotFechado
    $ja = ConvertTo-ObjetoRelatorioJson -Snapshot $a | ConvertTo-Json -Depth 20 -Compress; $jb = ConvertTo-ObjetoRelatorioJson -Snapshot $b | ConvertTo-Json -Depth 20 -Compress
    ((ConvertTo-TextoCanonicoSnapshot -Snapshot $a) -ceq (ConvertTo-TextoCanonicoSnapshot -Snapshot $b)) -and ($ja -ceq $jb) -and (-not [object]::ReferenceEquals($a, $b)) }
Test-Caso -Id 'R3.5' -Tipo Reproducao 'QA: campos LEGADOS e novos do JSON vêm da MESMA fonte: Metricas.ArquivosRemovidos = MetricasSessao.Realizado.ArquivosRemovidos; Computador = Contexto; Modulos do snapshot — mesmo com o estado vivo mudado' {
    if (-not $Script:TemR3) { return $false }
    New-ExecucaoFechadaT
    $Script:Stats.ArquivosRemovidos = 9; $Script:Ambiente.Computador = 'PC-DEPOIS'; $Script:Modulos['Fantasma'] = 'CONCLUÍDO'
    $j = ConvertTo-ObjetoRelatorioJson -Snapshot (Get-SnapshotFechado)
    $h = ConvertTo-RelatorioHtml -Snapshot (Get-SnapshotFechado)
    $lin = @(Get-LinhasRelatorioFinal -Snapshot (Get-SnapshotFechado) | ForEach-Object { $_.Texto }) -join "`n"
    ($j.Metricas.ArquivosRemovidos -eq 1) -and ($j.MetricasSessao.Realizado.ArquivosRemovidos -eq 1) -and ($j.Computador -eq 'PC-ANTES') -and (-not $j.Modulos.Contains('Fantasma')) -and
    ($h -match 'PC-ANTES') -and ($h -notmatch 'PC-DEPOIS') -and ($lin -match 'Arquivos removidos \.+:\s+1\s') }
Test-Caso -Id 'R3.6' -Tipo Positivo 'Write-JsonReport depois do fechamento publica o SNAPSHOT FECHADO (não o estado vivo) e registra a publicação À PARTE, sem alterar o hash do fechamento' {
    if (-not $Script:TemR3) { return $false }
    New-ExecucaoFechadaT
    $sha = $Script:Estado.FechamentoSha256
    $Script:Stats.ArquivosRemovidos = 9; $Script:Config.GerarRelatorioJson = $true
    $null = & { Write-JsonReport } 6> $null
    $j = if ($Script:Estado.JsonFile) { [IO.File]::ReadAllText($Script:Estado.JsonFile) | ConvertFrom-Json } else { $null }
    $j -and ($j.Metricas.ArquivosRemovidos -eq 1) -and ($Script:Estado.FechamentoSha256 -ceq $sha) -and (@($Script:Estado.Publicacoes | Where-Object { "$($_.Artefato)" -match 'JSON' }).Count -ge 1) -and ($null -ne (Get-SnapshotFechado)) }
Test-Caso -Id 'R3.7' -Tipo Unitario 'Copy-ObjetoProfundo (pura): datas -> ISO 8601 "o" nos dois motores; hashtable/ArrayList/pscustomobject destacados; profundidade limitada; enum/Guid -> texto' {
    if (-not $Script:TemR3) { return $false }
    $d = [datetime]::SpecifyKind([datetime]'2026-10-03T12:00:00', 'Utc')
    $lista = New-Object System.Collections.ArrayList; [void]$lista.Add(@{ k = $d })
    $o = [pscustomobject]@{ Data = $d; Lista = $lista; Mapa = @{ a = 1 }; Enum = [DayOfWeek]::Monday; Guid = [guid]'00000000-0000-0000-0000-000000000001'; Nulo = $null }
    $c = Copy-ObjetoProfundo -Valor $o
    [void]$lista.Add('novo'); $o.Mapa.a = 2
    ($c.Data -eq $d.ToString('o')) -and (@($c.Lista).Count -eq 1) -and ($c.Lista[0].k -eq $d.ToString('o')) -and ($c.Mapa.a -eq 1) -and ($c.Enum -eq 'Monday') -and ($c.Guid -eq '00000000-0000-0000-0000-000000000001') -and ($null -eq $c.Nulo) }
}

# =============================================================================
if (Test-Grupo 'R4') {
Write-Host ''; Write-Host '=== R4 — README: TABELA ATIVA DE PARÂMETROS = CONTRATO PÚBLICO ===' -ForegroundColor Cyan
$Script:RaizR4 = Split-Path -Parent ([IO.Path]::GetFullPath($ScriptPath))
function Get-ContratoParametrosT {
    $tk = $null; $er = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$tk, [ref]$er)
    $h = [ordered]@{}
    foreach ($p in $ast.ParamBlock.Parameters) {
        $vs = @(); $faixa = $null; $sw = $false
        foreach ($a in $p.Attributes) {
            if ($a -is [System.Management.Automation.Language.AttributeAst] -and $a.TypeName.Name -eq 'ValidateSet') { $vs = @($a.PositionalArguments | ForEach-Object { $_.Value }) }
            if ($a -is [System.Management.Automation.Language.AttributeAst] -and $a.TypeName.Name -eq 'ValidateRange') { $faixa = @($a.PositionalArguments | ForEach-Object { "$($_.Value)" }) }
            if ($a -is [System.Management.Automation.Language.TypeConstraintAst] -and $a.TypeName.Name -eq 'switch') { $sw = $true }
        }
        $h[$p.Name.VariablePath.UserPath] = [pscustomobject]@{ Conjunto = $vs; Faixa = $faixa; Switch = $sw }
    }
    return $h }
function Get-TabelaParametrosReadmeT {
    $txt = [IO.File]::ReadAllText((Join-Path $Script:RaizR4 'README.md'))
    $sec = [regex]::Match($txt, '(?ms)^## 5\. Parâmetros\s*$(.*?)^## 6\.').Groups[1].Value
    $linhas = @{}
    foreach ($m in [regex]::Matches($sec, '(?m)^\| `-(\w+)` \| (.*?) \|\s*$')) { $linhas[$m.Groups[1].Value] = $m.Groups[2].Value }
    return [pscustomobject]@{ Secao = $sec; Linhas = $linhas } }
Test-Caso -Id 'R4.1' -Tipo Reproducao 'Seção 5 do README: UMA linha por parâmetro do script, nenhuma linha de parâmetro inexistente (inclui -RelatorioHtml, que faltava)' {
    $c = Get-ContratoParametrosT; $t = Get-TabelaParametrosReadmeT
    $falta = @($c.Keys | Where-Object { -not $t.Linhas.ContainsKey($_) }); $sobra = @($t.Linhas.Keys | Where-Object { -not $c.Contains($_) })
    $dup = ([regex]::Matches($t.Secao, '(?m)^\| `-RelatorioHtml` \|')).Count
    if ($falta.Count -or $sobra.Count) { Write-Host ('      faltam: {0} | sobram: {1}' -f ($falta -join ','), ($sobra -join ',')) -ForegroundColor Yellow }
    ($falta.Count -eq 0) -and ($sobra.Count -eq 0) -and ($dup -eq 1) -and ($t.Linhas['RelatorioHtml'] -match 'HTML') }
Test-Caso -Id 'R4.2' -Tipo Reproducao 'Significado: -Modo/-Interface listam EXATAMENTE os valores do ValidateSet; faixas (-DiasInatividade 1–3650, -DiagnosticoCodigoSaida 0–255) iguais ao ValidateRange' {
    $c = Get-ContratoParametrosT; $t = Get-TabelaParametrosReadmeT
    $vals = { param($n) @([regex]::Matches($t.Linhas[$n], '`(\w+)`') | ForEach-Object { $_.Groups[1].Value }) }
    $okSet = $true
    foreach ($n in 'Modo', 'Interface') { if (((& $vals $n | Sort-Object) -join ',') -ne ((@($c[$n].Conjunto) | Sort-Object) -join ',')) { $okSet = $false; Write-Host ('      {0}: README={1} script={2}' -f $n, ((& $vals $n) -join ','), ($c[$n].Conjunto -join ',')) -ForegroundColor Yellow } }
    $okSet -and ($t.Linhas['DiasInatividade'] -match ('^{0}–{1}' -f $c['DiasInatividade'].Faixa[0], $c['DiasInatividade'].Faixa[1])) -and ($t.Linhas['DiagnosticoCodigoSaida'] -match ('\({0}–{1}\)' -f $c['DiagnosticoCodigoSaida'].Faixa[0], $c['DiagnosticoCodigoSaida'].Faixa[1])) }
Test-Caso -Id 'R4.3' -Tipo Reproducao 'Significado: -Tarefas lista TODAS as tarefas válidas do script (inclusive as da 7.5) e a descontinuada ExclusaoUsuarios como recusada; nenhuma tarefa inventada' {
    $t = Get-TabelaParametrosReadmeT
    $validas = @(Get-TarefasValidas)
    $citadas = @([regex]::Matches($t.Linhas['Tarefas'], '`(\w+)`') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
    $falta = @($validas | Where-Object { $citadas -notcontains $_ }); $sobra = @($citadas | Where-Object { $validas -notcontains $_ -and $_ -ne 'ExclusaoUsuarios' })
    if ($falta.Count -or $sobra.Count) { Write-Host ('      faltam: {0} | sobram: {1}' -f ($falta -join ','), ($sobra -join ',')) -ForegroundColor Yellow }
    ($falta.Count -eq 0) -and ($sobra.Count -eq 0) -and ($t.Linhas['Tarefas'] -match '`ExclusaoUsuarios` é recusada \(código 7\)') }
Test-Caso -Id 'R4.4' -Tipo Reproducao 'Ressalva: -DiasInatividade é LEGADO — os períodos são fixos e valor diferente de 180 BLOQUEIA a Local >180 dias ([MIGRACAO]) — coerente com Get-AutorizacaoRegra (7.3.4+: o valor é IGNORADO — README e autorização dizem o mesmo)' {
    $t = Get-TabelaParametrosReadmeT
    $cfg = Get-DefaultConfig; $cfg.ExcluirContasLocais = $true; $cfg.PermitirPoliticaLocal180 = $true; $cfg.DestinoBackup = 'D:\bkp'; $cfg.VersaoConfig = 2; $cfg.DiasInatividade = 90
    $a = Get-AutorizacaoRegra -Regra 'Local180' -Tipo 'Órfão local' -Config $cfg
    $base = ($t.Linhas['DiasInatividade'] -match '(?i)legado') -and ($t.Linhas['DiasInatividade'] -match 'FIXOS')
    if ($Script:Desde734) { $base -and ($t.Linhas['DiasInatividade'] -match '(?i)ignorado') -and $a.Autorizado -and ((Get-CodigosMotivo @($a.Motivos)) -notcontains 'MIGRACAO') }
    else { $base -and ($t.Linhas['DiasInatividade'] -match '\[MIGRACAO\]') -and ((Get-CodigosMotivo @($a.Motivos)) -contains 'MIGRACAO') } }
Test-Caso -Id 'R4.5' -Tipo Contrato 'A tabela ativa está na seção 5 (não só em histórico): -RelatorioHtml aparece NA tabela, e as seções históricas continuam identificadas por versão' {
    $txt = [IO.File]::ReadAllText((Join-Path $Script:RaizR4 'README.md'))
    $t = Get-TabelaParametrosReadmeT
    ($t.Secao -match '\| Parâmetro \| Valores \|') -and $t.Linhas.ContainsKey('RelatorioHtml') -and ($txt -match '(?m)^## 0\.78 Versão 7\.8\.0') -and ($txt -match '(?m)^## 0\.79 Versão 7\.9\.0') }
}

# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.8.0 (ALTERAÇÕES DECLARADAS) ===' -ForegroundColor Cyan
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
$Script:AlteracoesDeclaradas = $Script:AlteracoesDeclaradasPorVersao['7.9.0']
function Get-TextosFuncoesT {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $h = @{}; foreach ($f in $ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { $h[$f.Name] = $f.Extent.Text }
    return $h }
function Get-HashTextoT { param([string]$Texto)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return (($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n", "`n"))) | ForEach-Object { $_.ToString('X2') }) -join '') } finally { $sha.Dispose() } }
$Script:ImpressaoT = $null
$arqImp = Join-Path $raizTestes 'impressao-funcoes-v7.8.0.json'
if ([IO.File]::Exists($arqImp)) { $Script:ImpressaoT = [IO.File]::ReadAllText($arqImp) | ConvertFrom-Json }
Test-Caso -Id 'V1' -Tipo Contrato 'PARIDADE com a 7.8.0: toda função da 7.8.0 existe e tem o MESMO texto, salvo as alterações declaradas (e justificadas) da 7.9.0' {
    if (-not $Script:ImpressaoT -or -not $Script:AlteracoesDeclaradas) { return $false }
    $atual = Get-TextosFuncoesT; $faltam = @(); $mudaram = @()
    foreach ($p in $Script:ImpressaoT.Funcoes.PSObject.Properties) {
        if (-not $atual.ContainsKey($p.Name)) { $faltam += $p.Name; continue }
        if ((Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name }
    }
    $posteriores = Get-AlteracoesPosteriores -Versao '7.9.0'
    $naoDecl = @($mudaram | Where-Object { -not $Script:AlteracoesDeclaradas.Contains($_) -and -not $posteriores.Contains($_) })
    $semMud = @($Script:AlteracoesDeclaradas.Keys | Where-Object { $mudaram -notcontains $_ })
    if ($faltam.Count -or $naoDecl.Count -or $semMud.Count) { Write-Host ("      faltam: {0} | mudaram sem declaração: {1} | declaradas sem mudança: {2}" -f ($faltam -join ','), ($naoDecl -join ','), ($semMud -join ',')) -ForegroundColor Yellow }
    ($faltam.Count -eq 0) -and ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) -and (@($Script:ImpressaoT.Funcoes.PSObject.Properties).Count -ge 350) }
Test-Caso -Id 'V2' -Tipo Contrato 'Declarações da 7.9.0: cada uma com motivo; só funções que EXISTIAM na 7.8.0; as novas (seleção, presença, inventário, orçamento, snapshot) aparecem como novas' {
    if (-not $Script:ImpressaoT -or -not $Script:AlteracoesDeclaradas) { return $false }
    $antigas = @($Script:ImpressaoT.Funcoes.PSObject.Properties | ForEach-Object { $_.Name })
    $semMotivo = @($Script:AlteracoesDeclaradas.Keys | Where-Object { -not "$($Script:AlteracoesDeclaradas[$_])".Trim() })
    $novasDecl = @($Script:AlteracoesDeclaradas.Keys | Where-Object { $antigas -notcontains $_ })
    $novas = @((Get-TextosFuncoesT).Keys | Where-Object { $antigas -notcontains $_ })
    if ($semMotivo.Count -or $novasDecl.Count) { Write-Host ("      sem motivo: {0} | novas declaradas como alteradas: {1}" -f ($semMotivo -join ','), ($novasDecl -join ',')) -ForegroundColor Yellow }
    ($semMotivo.Count -eq 0) -and ($novasDecl.Count -eq 0) -and (@('Get-DecisaoSelecaoSemBackup', 'Get-AvaliacaoPresencaAD', 'Merge-InventarioPerfis', 'Invoke-SelecaoSemBackup', 'Get-TimeoutEtapaAD', 'Copy-ObjetoProfundo') | Where-Object { $novas -notcontains $_ }).Count -eq 0 }
}

# =============================================================================
if (Test-Grupo 'A15') {
Write-Host ''; Write-Host '=== A15 — RELEASE: VERSÃO, ARQUIVOS, EXPORTAÇÕES, CODIFICAÇÃO, PUREZA ===' -ForegroundColor Cyan
$Script:RaizPacoteT = Split-Path -Parent ([IO.Path]::GetFullPath($ScriptPath))
$Script:Psd1T = Join-Path $Script:RaizPacoteT 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1'
$Script:Psm1T = Join-Path $Script:RaizPacoteT 'Modulo\ManutencaoWindows\ManutencaoWindows.psm1'
function Get-ManifestoT { if (-not [IO.File]::Exists($Script:Psd1T)) { return $null }; try { return (Import-PowerShellDataFile -LiteralPath $Script:Psd1T) } catch { return $null } }
$Script:NovosArquivosT = @('21-Presenca-AD.ps1', '22-Inventario-Perfis.ps1', '23-Selecao-SemBackup.ps1')
Test-Caso -Id 'A15.1' -Tipo Contrato 'Versão 7.9.0 em todas as fontes: $Script:Versao, manifesto (ModuleVersion; ReleaseNotes -> CHANGELOG-v7.9.0.md existente), .bat, .ps1 (.NOTES) e config.json (_esquema)' {
    # 7.9.1 — a coerência é conferida na versão DO PACOTE ($Script:Versao, >= 7.9.0), como a 780 A13.1 faz desde a 7.9:
    # a 7.9.1 tem a própria suíte (Revisao791 A15.1, que exige 7.9.1 literal)
    $v = $Script:Versao; $ve = [regex]::Escape($v)
    $m = Get-ManifestoT; if (-not $m) { return $false }
    $bat = Join-Path $Script:RaizPacoteT 'Manutencao-Windows.bat'; $cfg = Join-Path $Script:RaizPacoteT 'Config\config.json'
    $notas = [regex]::Match([IO.File]::ReadAllText($ScriptPath), '(?s)\.NOTES(.*?)#>').Groups[1].Value
    $res = [ordered]@{
        script = (Test-VersaoLinhagem -Versao $v -Minima '7.9.0' -Raiz (Split-Path -Parent $ScriptPath)); manifesto = ("$($m.ModuleVersion)" -eq $v)
        notas = ("$($m.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT ('CHANGELOG-v{0}.md' -f $v))) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.9.0.md'))
        bat = [IO.File]::Exists($bat) -and ([regex]::Matches([IO.File]::ReadAllText($bat), ('v{0}' -f $ve)).Count -ge 2)
        ps1 = ($notas -match $ve); config = [IO.File]::Exists($cfg) -and ("$(([IO.File]::ReadAllText($cfg) | ConvertFrom-Json)._esquema)" -match $ve)
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'A15.2' -Tipo Contrato 'Arquivos do módulo: 21/22/23 carregados pelo .psm1 e listados no manifesto, na MESMA ordem e por último (7.3.6+: logo depois deles, e por último, 25-Rede, 25b-Rede-Acoes-Tela, 26-Impressao e 26b-Impressao-Acoes); FONTE: todo Privado\*.ps1 listado; PACOTE: uma região por arquivo e FileList = .psd1 + .psm1' {
    $m = Get-ManifestoT; if (-not $m -or -not [IO.File]::Exists($Script:Psm1T)) { return $false }
    $psm = [IO.File]::ReadAllText($Script:Psm1T)
    $dirPriv = Join-Path (Split-Path $Script:Psm1T) 'Privado'
    # 7.3.6+: os arquivos que os releases seguintes acrescentaram (Get-AcrescimosContrato, do Harness) vêm por último, logo depois de
    # 21/22/23, na ordem declarada; antes da 7.3.6 nada é acrescentado (21/22/23 por último)
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath; $ultimosT = @(@($Script:NovosArquivosT) + @($acrT.Partes))
    if ([IO.Directory]::Exists($dirPriv)) {
        $bloco = [regex]::Match($psm, '(?s)\$Script:ArquivosModulo\s*=\s*@\((.*?)\)').Groups[1].Value
        $carregados = @([regex]::Matches($bloco, "'([^']+\.ps1)'") | ForEach-Object { $_.Groups[1].Value })
        $lista = @(@($m.FileList) | Where-Object { $_ -like 'Privado\*' } | ForEach-Object { $_.Substring(8) })
        $disco = @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $dirPriv -Filter '*.ps1' | ForEach-Object { $_.Name } | Sort-Object)
        $ok = (($carregados -join '|') -ceq ($lista -join '|')) -and ((@($carregados | Sort-Object) -join '|') -ceq ($disco -join '|')) -and ((@($carregados | Select-Object -Last $ultimosT.Count) -join '|') -ceq ($ultimosT -join '|'))
        if (-not $ok) { Write-Host ('      fonte: psm1={0} | FileList={1} | disco={2}' -f $carregados.Count, $lista.Count, $disco.Count) -ForegroundColor Yellow }
        return $ok
    }
    $regioes = @([regex]::Matches($psm, '(?m)^#region (\S+\.ps1) sha256=[0-9A-F]{64}\r?$') | ForEach-Object { $_.Groups[1].Value })
    $fim = @([regex]::Matches($psm, '(?m)^#endregion (\S+\.ps1)\r?$') | ForEach-Object { $_.Groups[1].Value })
    $ok = ($regioes.Count -ge 25) -and (($regioes -join '|') -ceq ($fim -join '|')) -and (@($regioes | Select-Object -Unique).Count -eq $regioes.Count) -and
          ((@($regioes | Select-Object -Last $ultimosT.Count) -join '|') -ceq ($ultimosT -join '|')) -and ((@($m.FileList) -join '|') -ceq 'ManutencaoWindows.psd1|ManutencaoWindows.psm1')
    if (-not $ok) { Write-Host ('      pacote: regiões={0} fim={1} FileList={2}' -f $regioes.Count, $fim.Count, (@($m.FileList) -join ',')) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'A15.3' -Tipo Contrato 'Exportações INALTERADAS desde a 7.7.0: as mesmas 9 funções; nenhuma função nova da 7.9 é pública (a decisão nova entra pela pública Get-DecisaoPoliticaPerfil -Contexto)' {
    $m = Get-ManifestoT; if (-not $m) { return $false }
    $esperadas = @('Invoke-ManutencaoWindows', 'Get-DecisaoPoliticaPerfil', 'Get-AutorizacaoRegra', 'Get-AvaliacaoUsoLocal', 'Get-LimiteInatividadeMesesUtc', 'Get-AvaliacaoAtividadeAD', 'Get-AvaliacaoPrivilegioAD', 'Get-MapaCores', 'Get-RazaoContraste')
    $psm = [IO.File]::ReadAllText($Script:Psm1T)
    $exp = @([regex]::Matches([regex]::Match($psm, '(?s)Export-ModuleMember\s+-Function\s+@\((.*?)\)').Groups[1].Value, "'([^']+)'") | ForEach-Object { $_.Groups[1].Value })
    (((@($m.FunctionsToExport) | Sort-Object) -join ',') -ceq (($esperadas | Sort-Object) -join ',')) -and (((@($exp) | Sort-Object) -join ',') -ceq (($esperadas | Sort-Object) -join ',')) }
Test-Caso -Id 'A15.4' -Tipo Contrato 'Codificação: todo .ps1/.psm1/.psd1 do pacote (entrada, módulo, Tests, Tools) em UTF-8 COM BOM e só CRLF' {
    $ruins = @()
    foreach ($f in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:RaizPacoteT -Recurse -File | Where-Object { $_.Extension -in '.ps1', '.psm1', '.psd1' -and $_.FullName -notmatch '\\Tests\\Resultados\\' })) {
        $b = [IO.File]::ReadAllBytes($f.FullName)
        $bom = ($b.Length -ge 3) -and ($b[0] -eq 0xEF) -and ($b[1] -eq 0xBB) -and ($b[2] -eq 0xBF)
        $lfSolto = $false; for ($i = 0; $i -lt $b.Length; $i++) { if ($b[$i] -eq 10 -and ($i -eq 0 -or $b[$i - 1] -ne 13)) { $lfSolto = $true; break } }
        if (-not $bom -or $lfSolto) { $ruins += ('{0}{1}{2}' -f $f.FullName.Substring($Script:RaizPacoteT.Length + 1), $(if (-not $bom) { ' (sem BOM)' } else { '' }), $(if ($lfSolto) { ' (LF)' } else { '' })) }
    }
    if ($ruins.Count) { Write-Host ('      {0}' -f (($ruins | Select-Object -First 6) -join ' | ')) -ForegroundColor Yellow }
    $ruins.Count -eq 0 }
Test-Caso -Id 'A15.5' -Tipo Contrato 'Pureza (parser): funções puras novas fora da lista da tela — modelo que muda SÓ o modelo recebido (Set/Reset/Merge), snapshot e relatório — sem comando, .NET ou estado global fora do revisado' {
    $puras = @('Set-ItemSelecao', 'Set-SelecaoTodos', 'Reset-SelecaoAutomatica', 'Merge-SelecaoReconsulta', 'Copy-ObjetoProfundo', 'ConvertTo-ObjetoRelatorioJson', 'ConvertTo-ResumoSelecaoRelatorio',
               'Get-TextoPresencaRelatorio', 'ConvertTo-SecaoHtmlSelecao', 'ConvertTo-TextoCanonicoSnapshot', 'Get-HashTextoSnapshot')
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $atrib = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$Script:FuncoesPurasTela' }, $true) | Select-Object -First 1
    $tela = @(if ($atrib) { $atrib.Right.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value } })
    $permitidos = @($puras) + @($tela) + @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'New-Object', 'ConvertTo-Json', 'ConvertTo-TextoHtml',
                                           'Get-ClasseAlvoRelatorio')   # 7.10 — grupo do filtro nas linhas da seleção (puro; conferido na Revisao780 A13.6)
    # revisado: Remove/Clear só no MODELO recebido (nunca estado global); snapshot: cópia profunda e SHA-256 do texto canônico; HTML: StringBuilder local
    $extras = @('método: .remove()', 'método: .clear()', 'método: .append()', 'método: .toarray()', 'método: .getenumerator()', 'método: .computehash()', 'método: .getbytes()', 'método: .dispose()',
                'estático .net: [security.cryptography.sha256]::create', 'estático .net: [text.encoding]::utf8', 'estático .net: [globalization.cultureinfo]::invariantculture')
    $ruim = @()
    foreach ($n in $puras) {
        $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)
        if (-not $f) { $ruim += "$n (ausente)"; continue }
        $ruim += @(Get-ImpurezasFuncao -Funcao $f -Permitidos $permitidos | Where-Object { $extras -notcontains "$_".ToLowerInvariant() } | ForEach-Object { "$n -> $_" })
    }
    if ($ruim.Count) { Write-Host ('      {0}' -f (($ruim | Select-Object -First 8) -join '; ')) -ForegroundColor Yellow }
    ($ruim.Count -eq 0) -and ($tela -contains 'Get-DecisaoSelecaoSemBackup') -and ($tela -contains 'Add-LinhasSeletorSemBackup') -and ($tela -contains 'Get-AvaliacaoPresencaAD') }
Test-Caso -Id 'A15.6' -Tipo Contrato 'Importação sem efeito: os arquivos novos só DEFINEM (funções e atribuições de constantes) — nenhum comando executado ao carregar' {
    $ruins = @()
    foreach ($n in $Script:NovosArquivosT) {
        $arq = Join-Path (Join-Path (Split-Path $Script:Psm1T) 'Privado') $n
        if (-not [IO.File]::Exists($arq)) { if (-not [IO.Directory]::Exists((Join-Path (Split-Path $Script:Psm1T) 'Privado'))) { continue }; $ruins += "$n ausente"; continue }
        $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseFile($arq, [ref]$tk, [ref]$er)
        foreach ($s in $a.EndBlock.Statements) {
            if ($s -is [System.Management.Automation.Language.FunctionDefinitionAst]) { continue }
            if ($s -is [System.Management.Automation.Language.AssignmentStatementAst] -and -not $s.Right.Find({ param($x) $x -is [System.Management.Automation.Language.CommandAst] }, $true)) { continue }
            $ruins += ('{0}: {1}' -f $n, $s.Extent.Text.Substring(0, [Math]::Min(60, $s.Extent.Text.Length)))
        }
    }
    if ($ruins.Count) { Write-Host ('      {0}' -f ($ruins -join ' | ')) -ForegroundColor Yellow }
    $ruins.Count -eq 0 }
Test-Caso -Id 'A15.7' -Tipo Contrato 'Inventário de mutação revisado na 7.9.0: o único ponto novo (Get-MapaProcessosPorSid|Invoke-CimMethod, leitura de dono) está revisado; nenhum ponto de REMOÇÃO novo' {
    $j = [IO.File]::ReadAllText((Join-Path $Script:RaizPacoteT 'Tools\pontos-de-mutacao.json')) | ConvertFrom-Json
    $p = @($j.Pontos | Where-Object { $_.Funcao -eq 'Get-MapaProcessosPorSid' })
    $sel = @($j.Pontos | Where-Object { $_.Funcao -match 'Selecao|Presenca|Inventario|ProfileList|PastasPerfis' })
    # 7.10 — inventário revisado na 7.9.0 ou numa versão POSTERIOR (a 7.10.0 o revisou ao mover pontos para as etapas do executor)
    (Test-VersaoLinhagem -Versao "$($j.Versao)" -Minima '7.9.0' -Raiz (Split-Path -Parent $ScriptPath)) -and ($p.Count -eq 1) -and ($p[0].Comando -eq 'Invoke-CimMethod') -and ($p[0].Categoria -eq 'Leitura') -and ($sel.Count -eq 0) }
}

# =============================================================================
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
