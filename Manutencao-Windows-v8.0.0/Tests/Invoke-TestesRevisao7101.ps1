#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.10.1: correção dos quatro defeitos da revisão da 7.10.0 (M1–M4),
    paridade com a 7.10.0 e release.

.DESCRIPTION
    Grupos:
      M1  analisador da seleção: só dígitos ASCII — "３" (largura total), "٣"
          (árabe-índico) e outros dígitos Unicode nunca lançam exceção (seleção
          sem backup, "D<n>", seleção das políticas e Configurações);
      M2  relatório: as ações "Erro (etapa X)" e "Não removido (...)" da 7.10
          entram no filtro "Exigem atenção", não viram "Autorizado — não
          executado", fazem a etapa ser "Real" e aparecem como falha no console;
      M3  conta local sem perfil: comando de remoção que FALHA não é "efeito
          concluído" (a etapa Efeito registra a falha e o motivo);
      M4  seleção sem backup: "Replanejar" mantém as escolhas do operador por
          chave (nunca remarca o que ele desmarcou) e diz por que a tela voltou;
      V   paridade com a 7.10.0 (funções, constantes e estrutura declaradas);
      A   release 7.10.1 (versão, contrato público, documentação, gate, medições).
    Dependências SIMULADAS (AD, perfis, contas, processos, Registro, relógio);
    arquivos só na pasta temporária da suíte. Nenhum DC real é consultado,
    nenhum perfil ou conta real é tocado, nenhuma telemetria é enviada.

.EXAMPLE
    .\Invoke-TestesRevisao7101.ps1
    .\Invoke-TestesRevisao7101.ps1 -ScriptPath <7.10.0>\Manutencao-Windows.ps1 -Grupos M1,M2,M3,M4   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('M1', 'M2', 'M3', 'M4', 'V', 'A'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
. (Join-Path $raizTestes 'TelaObjetos.ps1')   # tela verificada SOBRE OBJETOS (regra da 7.7)
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
$Script:H.Suite = 'Revisao7101'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('M1', 'M2', 'M3', 'M4', 'V', 'A') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw7101'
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
$Script:RaizPacoteT = Split-Path -Parent $ScriptPath
$Script:Psd1T = Join-Path $Script:RaizPacoteT 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1'
$Script:Psm1T = Join-Path $Script:RaizPacoteT 'Modulo\ManutencaoWindows\ManutencaoWindows.psm1'
function Get-ManifestoT { if (-not [IO.File]::Exists($Script:Psd1T)) { return $null }; try { return (Import-PowerShellDataFile -LiteralPath $Script:Psd1T) } catch { return $null } }
function Get-Sha256BytesT { param([byte[]]$B) $s = [Security.Cryptography.SHA256]::Create(); try { return (($s.ComputeHash($B) | ForEach-Object { $_.ToString('X2') }) -join '') } finally { $s.Dispose() } }
function Get-HashTextoT { param([string]$Texto) Get-Sha256BytesT ([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n", "`n"))) }
function Test-ParamT { param([string]$Funcao, [string]$Param) $c = Get-Command -Name $Funcao -ErrorAction SilentlyContinue; return [bool]($c -and $c.Parameters -and $c.Parameters.ContainsKey($Param)) }
function Invoke-SemExcecaoT { param([scriptblock]$B) try { return [pscustomobject]@{ Ok = $true; Valor = (& $B); Erro = $null } } catch { return [pscustomobject]@{ Ok = $false; Valor = $null; Erro = $_.Exception.Message } } }

# ---- insumos da 7.10.0 (dados conferidos, não instruções) ---------------------------
# arquivos do módulo da 7.10.0, na ordem de carga ($Script:ArquivosModulo do .psm1 da fonte; regiões do bundle no pacote)
$Script:ArquivosModulo7100T = @('01-Identidade-Estado.ps1', '02-Configuracao.ps1', '02b-Configuracao-Carga.ps1', '02c-Configuracao-Coerencia.ps1', '03-Log-Relatorio.ps1', '04-Ambiente-Privilegios.ps1',
    '05-Seguranca-Caminhos.ps1', '06-Motor-Limpeza.ps1', '07-Fallback-Perfil.ps1', '08-Limpeza.ps1', '09-Identidade-Perfis.ps1', '10-Selecao-Usuarios.ps1', '10b-Politica-AD9Meses.ps1',
    '10c-Decisao-Unica.ps1', '10d-Backup-Perfil.ps1', '10e-Executor-Exclusao.ps1', '10f-Atalhos-Perfis.ps1', '10g-Executor-Etapas.ps1', '10h-Resultado-Exclusao.ps1', '11-Diagnostico.ps1',
    '12-Data-Hora.ps1', '13-Orquestracao.ps1', '14-Tela-Primitivas.ps1', '14b-Tela-Modelos.ps1', '14c-Tela-Renderizadores.ps1', '14d-Tela-Console.ps1', '14e-Menus.ps1', '14f-Tela-Configuracoes.ps1',
    '14g-Tela-Detalhes.ps1', '15-Corporativo.ps1', '16-Inicializacao.ps1', '17-PreVoo-Elevacao.ps1', '18-Coleta-Paralela.ps1', '19-Telemetria.ps1', '20-Snapshot-Relatorio.ps1',
    '20b-Relatorio-Renderizadores.ps1', '21-Presenca-AD.ps1', '22-Inventario-Perfis.ps1', '23-Selecao-SemBackup.ps1')
# entradas de dígitos NÃO ASCII (texto montado por código: o arquivo da suíte continua legível em qualquer editor)
$Script:DigFull3T = [string][char]0xFF13                                   # "３" largura total
$Script:DigArabe3T = [string][char]0x0663                                  # "٣" árabe-índico
$Script:FaixaDevaT = [string][char]0x0967 + '-' + [string][char]0x0969     # "१-३" devanágari
$Script:Full18T = [string][char]0xFF11 * 18                                # 18 dígitos "１"
$Script:MistoT = '1,' + [string][char]0xFF13                               # "1,３"

# ---- fixturas da seleção (copiadas da Revisao7100, que as trouxe da Revisao790: mesma base fictícia, espiões e operador) ----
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
    $Script:Estado.RunId = 'TESTE0007101'; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false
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

# ---- auxiliares próprios da 7.10 ------------------------------------------------------
# um alvo de domínio com 400 dias (ramo 364), avaliado e AUTORIZADO pela seleção
function New-AlvoF1T {
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400
    Set-CenarioSel -Perfis @($Script:PerfilA)
    $p = Get-PlanoSelT; return (Get-ItemT $p $SID_A) }
# chama o executor como a seleção chama; -Resultado só se o executor em teste o aceitar (controle negativo com a 7.9.0)
function Invoke-ExecutorT { param($Alvo)
    $res = @{}; $a = @{ Usuario = (Get-UsuarioT $Alvo); Dias = 0; Politica = 'SemBackupSelecao'; Decisao = $Alvo.Decisao }
    if (Test-ParamT 'Remove-UserProfileControlled' 'Resultado') { $a.Resultado = $res }
    $ok = $null; $erro = $null
    try { $ok = & { Remove-UserProfileControlled @a } 6> $null } catch { $erro = $_.Exception.Message }
    [pscustomobject]@{ Ok = $ok; Res = $res; Erro = $erro; Mut = (Get-Chamadas "MUT:Remove-CimInstance:$($Alvo.SID)") } }
# aborto pela integridade do inventário: nenhuma remoção, revalidação REPROVADA com o motivo, efeito não iniciado
function Test-AbortoInventarioT { param($R, [string]$Codigo = '[INVENTARIO')
    $tem = $R.Res.Contains('Etapas')
    $motRev = if ($tem) { @($R.Res.Etapas.Revalidacao.Motivos) -join ' | ' } else { '' }
    $ok = ($R.Ok -ne $true) -and ($R.Mut -eq 0) -and ((Get-Mut) -eq 0) -and $tem -and ("$($R.Res.Etapas.Revalidacao.Estado)" -eq 'Reprovada') -and
          ("$($R.Res.Etapas.Efeito.Estado)" -eq 'NaoIniciada') -and ($motRev.Contains($Codigo)) -and ((Get-LogJ) -match 'ABORTADO \[INVENTARIO\]')
    if (-not $ok) { Write-Host ('      ok={0} mut={1} etapas={2} motivos={3} erro={4}' -f $R.Ok, $R.Mut, $tem, $motRev, $R.Erro) -ForegroundColor Yellow }
    return $ok }
function New-PerfilExtraT { param([string]$Sid, [string]$Caminho, [double]$Dias = 400)
    [pscustomobject]@{ SID = $Sid; LocalPath = $Caminho; Special = $false; Loaded = $false; LastUseTime = $T0.AddDays(-$Dias) } }
# presença PURA com uma busca por réplica (7.10: -Buscas e -MaxDCsProva; na 7.9.0 não existem => o caso reprova)
function Get-PresBuscasT { param([object[]]$Buscas, $Topo = $null, [int]$Max = 16, [double]$Agora = 110)
    if (-not $Topo) { $Topo = New-TopoT }
    Get-AvaliacaoPresencaAD -Sid $SID_A -Tipo 'Domínio' -Consultado $true -Topologia $Topo -Buscas $Buscas -ConsultadoEmSeg 100 -AgoraSeg $Agora -MaxDCsProva $Max }
function New-TopoRodcT { param([string[]]$Gravaveis = @('dc1.empresa.exemplo'), [string[]]$Rodcs = @('rodc1.empresa.exemplo'))
    $dcs = @(@($Gravaveis | ForEach-Object { [pscustomobject]@{ Nome = $_; Site = 'Sede'; RODC = $false } }) + @($Rodcs | ForEach-Object { [pscustomobject]@{ Nome = $_; Site = 'Filial'; RODC = $true } }))
    [pscustomobject]@{ Encontrado = $true; DominioSid = $DOM; DominioDns = 'empresa.exemplo'; Pdc = $Gravaveis[0]; DCs = $dcs; Completo = $true; Origem = 'floresta'; Erros = @()
                       RaizFlorestaSid = $DOM; RaizFlorestaDns = 'empresa.exemplo'; DominiosFloresta = 1 } }
# AD por RÉPLICA: $Script:ADServT[servidor] = 'Presente' | 'Ausente' | 'Falha' (a 790 só distinguia por SID)
function Set-AdPorServidorT { param([hashtable]$PorServidor)
    $Script:ADServT = $PorServidor
    Set-Mock 'Read-ObjetoADPorSid' { param($Servidor, $DominioDns, $Sid, $TimeoutSeg) Add-Chamada ("AD:Objeto:{0}" -f $Sid); Add-Chamada ("AD:Replica:{0}:{1}" -f $Servidor, $Sid)
        $e = "$($Script:ADServT[$Servidor])"
        if ($e -eq 'Presente') { New-BuscaT -Servidor $Servidor -Objetos @(New-ObjT -Sid $Sid) } elseif ($e -eq 'Falha') { New-BuscaT -Servidor $Servidor -Ok $false } else { New-BuscaT -Servidor $Servidor } } }
function Get-ItemExecT { param([string]$Sid) if (-not $Script:Estado.SelecaoSemBackup -or -not $Script:Estado.SelecaoSemBackup.Plano) { return $null }; Get-ItemT $Script:Estado.SelecaoSemBackup.Plano $Sid }
function Get-EtapaT { param($Item, [string]$Etapa) if ($Item -and $Item.PSObject.Properties['ResultadoExecucao'] -and $Item.ResultadoExecucao -and $Item.ResultadoExecucao.Etapas) { "$($Item.ResultadoExecucao.Etapas.$Etapa.Estado)" } else { '' } }

# =============================================================================
if (Test-Grupo 'M1') {
Write-Host ''; Write-Host '=== M1 — ANALISADOR DA SELEÇÃO: SÓ DÍGITOS ASCII (DÍGITO UNICODE NUNCA LANÇA) ===' -ForegroundColor Cyan
Test-Caso -Id 'M1.1' -Tipo Reproducao 'ConvertFrom-TextoSelecao com "３", "٣", "१-३", 18 dígitos de largura total e "1,３": nenhuma exceção; parte não ASCII = "não é número nem faixa"' {
    if (-not (Test-FuncaoExiste 'ConvertFrom-TextoSelecao')) { return $false }
    $ruim = @()
    foreach ($t in @($Script:DigFull3T, $Script:DigArabe3T, $Script:FaixaDevaT, $Script:Full18T)) {
        $r = Invoke-SemExcecaoT { ConvertFrom-TextoSelecao -Texto $t -Max 10 }
        if (-not $r.Ok) { $ruim += ('exceção: {0}' -f $r.Erro); continue }
        if ($r.Valor.Valido -or @($r.Valor.Numeros).Count -or ("$($r.Valor.Mensagem)" -notmatch 'não é número nem faixa')) { $ruim += ('{0}: valido={1} msg={2}' -f [int][char]$t[0], $r.Valor.Valido, $r.Valor.Mensagem) } }
    $m = Invoke-SemExcecaoT { ConvertFrom-TextoSelecao -Texto $Script:MistoT -Max 10 }
    $mT = Invoke-SemExcecaoT { ConvertFrom-TextoSelecao -Texto $Script:MistoT -Max 10 -TudoOuNada }
    if (-not $m.Ok -or -not $m.Valor.Valido -or ((@($m.Valor.Numeros) -join ',') -ne '1') -or (@($m.Valor.Avisos | Where-Object { "$_" -match 'não é número nem faixa' }).Count -ne 1)) { $ruim += ('misto: {0}' -f $(if ($m.Ok) { '{0}|{1}' -f $m.Valor.Valido, (@($m.Valor.Numeros) -join ',') } else { $m.Erro })) }
    if (-not $mT.Ok -or $mT.Valor.Valido -or @($mT.Valor.Numeros).Count) { $ruim += ('misto tudo-ou-nada: {0}' -f $(if ($mT.Ok) { $mT.Valor.Valido } else { $mT.Erro })) }
    if ($ruim.Count) { Write-Host ('      ' + (($ruim | Select-Object -First 4) -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'M1.2' -Tipo Reproducao 'ConvertTo-InteiroNaFaixa (Configurações e "D<n>") com dígitos não ASCII devolve $null sem exceção; "7" ASCII continua 7' {
    $ruim = @()
    foreach ($t in @($Script:DigFull3T, ($Script:DigArabe3T * 2), $Script:Full18T)) {
        $r = Invoke-SemExcecaoT { ConvertTo-InteiroNaFaixa -Texto $t -Min 0 -Max 8760 }
        if (-not $r.Ok) { $ruim += ('exceção: {0}' -f $r.Erro) } elseif ($null -ne $r.Valor) { $ruim += ('aceitou: {0}' -f $r.Valor) } }
    $ok7 = Invoke-SemExcecaoT { ConvertTo-InteiroNaFaixa -Texto ' 7 ' -Min 0 -Max 8760 }
    if (-not $ok7.Ok -or $ok7.Valor -ne 7) { $ruim += 'ASCII 7 não convertido' }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'M1.3' -Tipo Reproducao 'Seletor sem backup: "３", "D３", "D ٣" e "1-３" => mensagem, SEM exceção; seleção e página mantidas (pré-seleção igual)' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT; $p = Get-PlanoSelT
    $pre = @($p.Itens | Where-Object { $_.PreSelecionado } | ForEach-Object { $_.Chave } | Sort-Object) -join '|'
    Set-RespostasT @($Script:DigFull3T, ('D' + $Script:DigFull3T), ('D ' + $Script:DigArabe3T), ('1-' + $Script:DigFull3T), 'X'); Set-OperadorT
    $r = $null; $erro = $null
    try { $r = & { Show-SeletorSemBackup -Plano $p -Habilitada $true } 6> $null } catch { $erro = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    $sel = if ($r) { @(Get-ItensSelecionados -Modelo $r.Modelo | ForEach-Object { $_.Chave } | Sort-Object) -join '|' } else { '' }
    $msg = @(Find-SegmentoTela -Linhas $Script:TelaT -Padrao 'Entrada não aplicada').Count
    $ok = (-not $erro) -and $r -and ($r.Acao -eq 'Cancelar') -and $pre -and ($sel -eq $pre) -and ($r.Modelo.Pagina -eq 0) -and ($msg -ge 4) -and ((Get-Mut) -eq 0)
    if (-not $ok) { Write-Host ('      erro={0} sel={1} pre={2} mensagens={3}' -f $erro, $sel, $pre, $msg) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'M1.4' -Tipo Reproducao 'Seleção das políticas (tabela única): "３" => "Entrada inválida", SEM exceção; nada marcado; X cancela' {
    Reset-Cenario; Set-CenarioSel
    $itens = @(1..3 | ForEach-Object { [pscustomobject]@{ Nome = "u$_"; SID = "$MAQ-20$_"; Perfil = "C:\Users\u$_"; Tipo = 'Local'; Elegivel = $true; Motivos = @(); Selecionado = $false } })
    Set-RespostasT @($Script:DigFull3T, 'X'); Set-OperadorT
    $r = 'nao-chamado'; $erro = $null
    try { $r = & { Show-UserSelection -Usuarios $itens } 6> $null } catch { $erro = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    $msg = @(Find-SegmentoTela -Linhas $Script:TelaT -Padrao 'Entrada inválida').Count
    $ok = (-not $erro) -and ($null -eq $r) -and ($msg -ge 1) -and (@($itens | Where-Object { $_.Selecionado }).Count -eq 0) -and ((Get-Mut) -eq 0)
    if (-not $ok) { Write-Host ('      erro={0} retorno={1} mensagens={2}' -f $erro, $r, $msg) -ForegroundColor Yellow }
    $ok }
$Script:FxT = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxT[$f.Nome] = $f }
function Invoke-ConfigT { param([string[]]$Respostas)
    Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:FxT['TodosConformes']
    Set-Mock 'Start-Sleep' { param($Seconds, $Milliseconds) Add-Chamada 'Pausa' }
    Set-Mock 'Set-Content' { Add-Chamada 'Gravou:Set-Content' }; Set-Mock 'Out-File' { Add-Chamada 'Gravou:Out-File' }
    $Script:Config.IdadeMinimaArquivoHoras = 24
    Set-RespostasT $Respostas; Set-OperadorT
    $reg = @(); $erro = $null
    try { $reg = @(Get-RegistrosConsole -ManterSilencioso { Show-Configuracoes }) } catch { $erro = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    [pscustomobject]@{ Registros = $reg; Erro = $erro; Horas = $Script:Config.IdadeMinimaArquivoHoras } }
Test-Caso -Id 'M1.5' -Tipo Reproducao 'Configurações, item 5 (idade mínima): "３" => "Valor inválido", SEM exceção (a tela não roda sob proteção); valor anterior mantido' {
    $r = Invoke-ConfigT @('5', $Script:DigFull3T, '0')
    $ok = (-not $r.Erro) -and ($r.Horas -eq 24) -and (@(Find-RegistroConsole -Registros $r.Registros -Padrao 'Valor inválido').Count -ge 1) -and ((Get-Chamadas 'Gravou:*') -eq 0)
    if (-not $ok) { Write-Host ('      erro={0} horas={1}' -f $r.Erro, $r.Horas) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'M1.6' -Tipo Regressao 'Entrada ASCII inalterada: Configurações "48" grava 48; seletor "D 1" abre o detalhe; semântica do parser (lista, faixa, invertida, recorte, tudo-ou-nada) igual à da 7.10.0' {
    if (-not $Script:Tem79 -or -not (Test-FuncaoExiste 'ConvertFrom-TextoSelecao')) { return $false }
    $cfg = Invoke-ConfigT @('5', '48', '0')
    New-CenarioExecT; $p = Get-PlanoSelT
    Set-RespostasT @('D 1', 'X'); Set-OperadorT
    $erro = $null; try { $null = & { Show-SeletorSemBackup -Plano $p -Habilitada $true } 6> $null } catch { $erro = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    $c = { param($Entrada, [switch]$I, [switch]$T) $r = ConvertFrom-TextoSelecao -Texto $Entrada -Max 5 -AceitarInvertida:$I -TudoOuNada:$T; '{0}|{1}' -f $r.Valido, (@($r.Numeros) -join ',') }
    $esp = [ordered]@{ a = @((& $c '1,3-4'), 'True|1,3,4'); b = @((& $c '4-2' -I), 'True|2,3,4'); c = @((& $c '4-2'), 'False|'); d = @((& $c '3-9'), 'True|3,4,5'); e = @((& $c 'a,2' -T), 'False|'); f = @((& $c '2 - 4'), 'True|2,3,4') }
    $f = @($esp.Keys | Where-Object { $esp[$_][0] -ne $esp[$_][1] })
    $ok = (-not $cfg.Erro) -and ($cfg.Horas -eq 48) -and (-not $erro) -and ((Get-Chamadas 'Paginas:DETALHES*') -eq 1) -and ($f.Count -eq 0)
    if (-not $ok) { Write-Host ('      cfg={0}/{1} detalhe={2} erro={3} parser={4}' -f $cfg.Horas, $cfg.Erro, (Get-Chamadas 'Paginas:DETALHES*'), $erro, ($f -join ',')) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'M1.7' -Tipo Contrato 'Nenhum "\d"/"\D" nos analisadores de entrada do operador (ConvertFrom-TextoSelecao, ConvertTo-InteiroNaFaixa, Show-SeletorSemBackup): só [0-9]' {
    $ast = Get-AstCodigo -Caminho $ScriptPath; $ruim = @()
    foreach ($n in 'ConvertFrom-TextoSelecao', 'ConvertTo-InteiroNaFaixa', 'Show-SeletorSemBackup') {
        $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)
        if (-not $f) { $ruim += "$n ausente"; continue }
        $consts = @($f.Body.FindAll({ param($x) $x -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | Where-Object { $_.Value -cmatch '\\[dD]' })
        if ($consts.Count) { $ruim += ('{0}: {1}' -f $n, (($consts | ForEach-Object { $_.Value }) -join ' ')) } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
}

# =============================================================================
if (Test-Grupo 'M2') {
Write-Host ''; Write-Host '=== M2 — RELATÓRIO RECONHECE "ERRO (ETAPA X)" E "NÃO REMOVIDO" (AÇÕES DA 7.10) ===' -ForegroundColor Cyan
$Script:AcaoErroT = 'Erro (etapa Efeito)'; $Script:AcaoSemTipoT = 'Não removido (executor sem resultado tipado)'; $Script:AcaoErroSimT = 'Erro (simulação, etapa Efeito)'
function New-ItemAcaoT { param([string]$Acao, [string]$Estado = 'Autorizado') [pscustomobject]@{ Nome = 'alvo'; SID = $SID_A; Acao = $Acao; Estado = $Estado; PosCondicaoCompleta = $false; Motivos = @() } }
Test-Caso -Id 'M2.1' -Tipo Reproducao 'Filtro "Exigem atenção" do HTML: "Erro (etapa X)" e "Não removido (...)" => grupo atencao; o erro em SIMULAÇÃO continua no grupo simulado' {
    $g = [ordered]@{ erro = (Get-ClasseAlvoRelatorio (New-ItemAcaoT $Script:AcaoErroT)); semTipo = (Get-ClasseAlvoRelatorio (New-ItemAcaoT $Script:AcaoSemTipoT)); erroSim = (Get-ClasseAlvoRelatorio (New-ItemAcaoT $Script:AcaoErroSimT)) }
    $ok = ($g.erro -eq 'atencao') -and ($g.semTipo -eq 'atencao') -and ($g.erroSim -eq 'simulado')
    if (-not $ok) { Write-Host ('      ' + (($g.Keys | ForEach-Object { '{0}={1}' -f $_, $g[$_] }) -join ' | ')) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'M2.2' -Tipo Reproducao 'Texto do resultado: "Erro (etapa X)" nunca vira "Autorizado — não executado nesta etapa" (diz que o efeito NÃO foi confirmado); "Não removido" aparece como tal; erro simulado = nada alterado' {
    $t = [ordered]@{ erro = (Get-TextoResultadoAlvo (New-ItemAcaoT $Script:AcaoErroT)); semTipo = (Get-TextoResultadoAlvo (New-ItemAcaoT $Script:AcaoSemTipoT)); erroSim = (Get-TextoResultadoAlvo (New-ItemAcaoT $Script:AcaoErroSimT)) }
    $ok = ($t.erro.StartsWith($Script:AcaoErroT)) -and ($t.erro -match 'efeito NÃO confirmado') -and ($t.erro -notmatch 'não executado') -and
          ($t.semTipo.StartsWith($Script:AcaoSemTipoT)) -and ($t.semTipo -notmatch 'não executado') -and ($t.erroSim.StartsWith($Script:AcaoErroSimT)) -and ($t.erroSim -match 'nada alterado')
    if (-not $ok) { Write-Host ('      ' + (($t.Keys | ForEach-Object { '{0}="{1}"' -f $_, $t[$_] }) -join ' | ')) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'M2.3' -Tipo Reproducao 'Natureza da etapa: plano com um alvo em "Erro (etapa X)" ou "Não removido" foi EXECUTADO (Real), nunca "Leitura"; erro em simulação = Simulada' {
    $n = [ordered]@{
        erro = (Get-NaturezaPlano -Plano ([pscustomobject]@{ Modo = 'Remocao'; Itens = @(New-ItemAcaoT $Script:AcaoErroT) }))
        semTipo = (Get-NaturezaPlano -Plano ([pscustomobject]@{ Modo = 'Remocao'; Itens = @(New-ItemAcaoT $Script:AcaoSemTipoT) }))
        erroSim = (Get-NaturezaPlano -Plano ([pscustomobject]@{ Modo = ''; Itens = @(New-ItemAcaoT $Script:AcaoErroSimT) })) }
    $ok = ($n.erro -eq 'Real') -and ($n.semTipo -eq 'Real') -and ($n.erroSim -eq 'Simulada')
    if (-not $ok) { Write-Host ('      ' + (($n.Keys | ForEach-Object { '{0}={1}' -f $_, $n[$_] }) -join ' | ')) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'M2.4' -Tipo Reproducao 'Ponta a ponta: exceção na etapa Efeito de uma seleção REAL => no snapshot a etapa é Real; no HTML a linha do alvo está no grupo atencao; no console o alvo conta como falha/erro (não como "preservado")' {
    if (-not $Script:Tem79) { return $false }
    $null = New-AlvoF1T
    Set-Mock 'Remove-CimInstance' { [CmdletBinding()] param($InputObject) throw 'mecanismo oficial falhou (teste)' }
    Set-Mock 'Remove-UserProfileFallbackSafely' { param($CaminhoPerfil, $SidEsperado, [switch]$VinculoPreValidado, $Tipo) throw 'fallback interrompido (teste)' }
    $null = Invoke-SelecaoT @('C', 'EXCLUIR 1')
    $i = Get-ItemExecT $SID_A
    $snap = New-SnapshotExecucao
    $pl = @(@($snap.Planos) | Where-Object { @($_.Itens | Where-Object { $_.SID -eq $SID_A }).Count }) | Select-Object -Last 1
    $html = ConvertTo-RelatorioHtml -Snapshot $snap
    $grupo = [regex]::Match($html, ('<tr data-grupo="([a-z]+)"><td>[^<]*<div class="meta">[^<]*</div><details><summary>Identidade</summary><div class="mono">SID {0}</div>' -f [regex]::Escape($SID_A))).Groups[1].Value
    $txt = (@(Get-LinhasRelatorioFinal -Snapshot $snap) | ForEach-Object { $_.Texto }) -join "`n"
    $linha = @($txt -split "`n" | Where-Object { $_ -match ('\[{0}\]' -f [regex]::Escape("$($pl.OperationId)")) }) -join ''
    $res = [ordered]@{ acao = ("$($i.Acao)" -eq $Script:AcaoErroT); natureza = ("$($pl.Natureza)" -eq 'Real'); html = ($grupo -eq 'atencao')
                       console = ($linha -match '1 com falha/erro') -and ($linha -match '0 preservado\(s\)/não executado\(s\)') }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      falhou: {0} | ação={1} natureza={2} grupo={3} linha={4}' -f ($f -join ', '), $i.Acao, $pl.Natureza, $grupo, $linha) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'M2.5' -Tipo Regressao 'Ações anteriores inalteradas: Removido, Simulado, Abortado, Falha e "Abortado (simulação)" com o mesmo grupo, texto e natureza da 7.10.0' {
    $casos = @(
        @('Removido', 'removido', 'Removido (pós-condição NÃO confirmada)', 'Real', 'Remocao'),
        @('Simulado', 'simulado', 'Simulado — nada alterado', 'Simulada', ''),
        @('Abortado na revalidação', 'atencao', 'Abortado na revalidação — preservado', 'Real', 'Remocao'),
        @('Falha (remoção parcial ou não realizada)', 'atencao', 'Falha (remoção parcial ou não realizada)', 'Real', 'Remocao'),
        @('Abortado (simulação)', 'simulado', 'Abortado (simulação) — preservado', 'Simulada', ''),
        @('nenhuma', 'avaliado', 'Autorizado — não executado nesta etapa', 'Leitura', 'Avaliacao'))
    $ruim = @()
    foreach ($c in $casos) {
        $it = New-ItemAcaoT $c[0]
        $g = Get-ClasseAlvoRelatorio $it; $t = Get-TextoResultadoAlvo $it; $n = Get-NaturezaPlano -Plano ([pscustomobject]@{ Modo = $c[4]; Itens = @($it) })
        if ($g -ne $c[1] -or $t -ne $c[2] -or $n -ne $c[3]) { $ruim += ('{0}: {1}/{2}/{3}' -f $c[0], $g, $t, $n) } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
}

# =============================================================================
if (Test-Grupo 'M3') {
Write-Host ''; Write-Host '=== M3 — CONTA LOCAL SEM PERFIL: COMANDO QUE FALHA NÃO É EFEITO CONCLUÍDO ===' -ForegroundColor Cyan
# conta local COMUM sem perfil, 500 dias (regra Local >365 dias autorizada); só os dublês mudam por caso
function Invoke-ContaSemPerfilT { param([scriptblock]$Remover = $null, [switch]$SemCmdlet, [scriptblock]$Nativo = $null)
    Reset-Cenario
    $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirPoliticaLocal365 = $true; $Script:Config.PermitirRemoverContaLocal = $true; $Script:Config.VersaoConfig = 2
    Set-CenarioSel -Contas @{ $SID_L = [pscustomobject]@{ Nome = 'antigo'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-500); Origem = 'Local' } }
    Set-Mock 'Assert-OperationAllowed' { param($Operacao, $Tipo) $true }
    Set-Mock 'Test-ContaLocalAusentePorSid' { param($Sid) ($Script:ContasRemovidasT -contains $Sid) }
    if ($Remover) { Set-Mock 'Remove-LocalUser' $Remover }
    if ($SemCmdlet) { Set-Mock 'Test-ComandoDisponivel' { param($Nome) -not ("$Nome" -eq 'Remove-LocalUser') } }
    if ($Nativo) { Set-Mock 'Invoke-NativeCommand' $Nativo }
    $res = @{}; $a = @{ Conta = ([pscustomobject]@{ Nome = 'antigo'; SID = $SID_L; LastLogon = $T0.AddDays(-500) }) }
    if (Test-ParamT 'Remove-ContaLocalSemPerfil' 'Resultado') { $a.Resultado = $res }
    $ok = $null; $erro = $null
    try { $ok = & { Remove-ContaLocalSemPerfil @a } 6> $null } catch { $erro = $_.Exception.Message }
    $ef = if ($res.Contains('Etapas')) { $res.Etapas.Efeito } else { $null }; $pc = if ($res.Contains('Etapas')) { $res.Etapas.PosCondicao } else { $null }
    [pscustomobject]@{ Ok = $ok; Res = $res; Erro = $erro; Efeito = "$($ef.Estado)"; MotEfeito = (@($ef.Motivos) -join ' | '); Pos = "$($pc.Estado)"; MotPos = (@($pc.Motivos) -join ' | '); Acao = "$($res.Acao)" } }
function Show-ContaT { param($R, [bool]$Ok) if (-not $Ok) { Write-Host ('      ok={0} erro={1} efeito={2} ({3}) pós={4} ({5}) ação={6}' -f $R.Ok, $R.Erro, $R.Efeito, $R.MotEfeito, $R.Pos, $R.MotPos, $R.Acao) -ForegroundColor Yellow }; $Ok }
Test-Caso -Id 'M3.1' -Tipo Reproducao 'Remove-LocalUser FALHA e a conta continua => etapa Efeito = Falhou com o motivo [CONTA] (nunca "Concluido"); pós-condição NaoConfirmada; ação Falha; retorno $false' {
    $r = Invoke-ContaSemPerfilT -Remover { [CmdletBinding()] param($SID, $Name) Add-Chamada "MUT:Remove-LocalUser:$SID"; throw 'acesso negado (teste)' }
    Show-ContaT $r ((-not $r.Erro) -and ($r.Ok -eq $false) -and ($r.Efeito -eq 'Falhou') -and ($r.MotEfeito -match '\[CONTA\]') -and ($r.MotEfeito -match 'acesso negado') -and ($r.Pos -eq 'NaoConfirmada') -and ($r.Acao -eq 'Falha')) }
Test-Caso -Id 'M3.2' -Tipo Reproducao 'Sem o cmdlet, "net user /delete" devolve erro => etapa Efeito = Falhou com o código; pós-condição NaoConfirmada' {
    $r = Invoke-ContaSemPerfilT -SemCmdlet -Nativo { param($Arquivo, $Argumentos) Add-Chamada "MUT:Nativo:$Arquivo"; [pscustomobject]@{ Codigo = 2; Saida = 'erro de sistema 5'; Linhas = @(); Sucesso = $false; ErroInicializacao = $null } }
    Show-ContaT $r ((-not $r.Erro) -and ($r.Ok -eq $false) -and ($r.Efeito -eq 'Falhou') -and ($r.MotEfeito -match 'net user') -and ($r.Pos -eq 'NaoConfirmada') -and ((Get-Chamadas 'MUT:Nativo:net.exe') -eq 1)) }
Test-Caso -Id 'M3.3' -Tipo Positivo 'Controle: comando conclui e a conta some => Efeito Concluido, pós-condição Confirmada, ação Removido, retorno $true' {
    $r = Invoke-ContaSemPerfilT
    Show-ContaT $r ((-not $r.Erro) -and ($r.Ok -eq $true) -and ($r.Efeito -eq 'Concluido') -and (-not $r.MotEfeito) -and ($r.Pos -eq 'Confirmada') -and ($r.Acao -eq 'Removido') -and ((Get-Chamadas "MUT:Remove-LocalUser:$SID_L") -eq 1)) }
Test-Caso -Id 'M3.4' -Tipo Contrato 'Comando falha mas a conta está AUSENTE depois => Efeito Falhou (o motivo fica) e a pós-condição INDEPENDENTE confirma a ausência, dizendo que foi apesar da falha' {
    $r = Invoke-ContaSemPerfilT -Remover { [CmdletBinding()] param($SID, $Name) Add-Chamada "MUT:Remove-LocalUser:$SID"; $Script:ContasRemovidasT += "$SID"; throw 'tempo esgotado depois de remover (teste)' }
    Show-ContaT $r ((-not $r.Erro) -and ($r.Ok -eq $true) -and ($r.Efeito -eq 'Falhou') -and ($r.MotEfeito -match 'tempo esgotado') -and ($r.Pos -eq 'Confirmada') -and ($r.MotPos -match 'apesar da falha')) }
}

# =============================================================================
if (Test-Grupo 'M4') {
Write-Host ''; Write-Host '=== M4 — "REPLANEJAR" MANTÉM AS ESCOLHAS DO OPERADOR E DIZ POR QUE A TELA VOLTOU ===' -ForegroundColor Cyan
# A (domínio, 400 dias) e L (local, 280 dias) elegíveis e pré-selecionados; C (10 dias) fora dos critérios.
# Na 1ª confirmação, a identidade de um alvo "mudou" (dublê de Test-IdentidadeSelecaoInalterada) => REPLANEJAR.
function Set-ReplanT { param([int]$Mudancas = 1)
    New-CenarioExecT
    $Script:ReplanT = 0; $Script:MudancasT = $Mudancas
    Set-Mock 'Test-IdentidadeSelecaoInalterada' { param($Itens) $Script:ReplanT++; Add-Chamada 'ConfereIdentidade'; if ($Script:ReplanT -le $Script:MudancasT) { @('maria.EMPRESA: o caminho mudou (teste)') } else { @() } }
    $m = New-ModeloSelecao -Itens @((Get-PlanoSelT).Itens) -Habilitada $true
    $Script:NumAT = "$((@($m.Itens | Where-Object { $_.SID -eq $SID_A }) | Select-Object -First 1).Numero)"
    $Script:TelaT.Clear() }
function Get-ItemSelT { param([string]$Sid) Get-ItemExecT $Sid }
# texto CONTÍNUO da tela (as mensagens longas quebram em várias linhas): segmentos de cada linha, linhas unidas por espaço
function Get-TextoTelaT { ((@($Script:TelaT) | ForEach-Object { (Get-TextosSegmentos $_) -join '' }) -join ' ') -replace '\s+', ' ' }
Test-Caso -Id 'M4.1' -Tipo Reproducao 'Operador DESMARCA A, confirma e a identidade muda (REPLANEJAR) => na nova tela A continua desmarcado (nunca remarcado em silêncio) e a mensagem diz por que voltou; zero remoções' {
    if (-not $Script:Tem79) { return $false }
    Set-ReplanT; if (-not $Script:NumAT) { return $false }
    $erro = Invoke-SelecaoT @($Script:NumAT, 'C', 'X')
    $a = Get-ItemSelT $SID_A; $l = Get-ItemSelT $SID_L
    $msg = ([regex]::Matches((Get-TextoTelaT), 'REPLANEJADO: a identidade ou o caminho de um alvo mudou')).Count
    $ok = (-not $erro) -and ((Get-Chamadas 'ConfereIdentidade') -eq 1) -and $a -and ($a.Selecionado -eq $false) -and ("$($a.EscolhaOperador)" -eq 'desmarcou') -and
          $l -and ($l.Selecionado -eq $true) -and ($msg -ge 1) -and ((Get-Mut) -eq 0) -and ("$($Script:Estado.SelecaoSemBackup.Confirmacao)" -eq 'Cancelada')
    if (-not $ok) { Write-Host ('      erro={0} conferências={1} A={2}/{3} L={4} mensagem={5} mut={6}' -f $erro, (Get-Chamadas 'ConfereIdentidade'), $a.Selecionado, $a.EscolhaOperador, $l.Selecionado, $msg, (Get-Mut)) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'M4.2' -Tipo Reproducao 'Depois do REPLANEJAR o operador continua e confirma "EXCLUIR 1" => só L é removido; A (desmarcado antes) não é tocado' {
    if (-not $Script:Tem79) { return $false }
    Set-ReplanT
    $erro = Invoke-SelecaoT @($Script:NumAT, 'C', 'C', 'EXCLUIR 1')
    $a = Get-ItemSelT $SID_A; $l = Get-ItemSelT $SID_L
    $ok = (-not $erro) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_L") -eq 1) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_A") -eq 0) -and ("$($l.Acao)" -eq 'Removido') -and ("$($a.Acao)" -eq 'nenhuma') -and
          ("$($Script:Estado.SelecaoSemBackup.Confirmacao)" -eq 'Confirmada') -and ((@($Script:Estado.SelecaoSemBackup.SelecaoFinal) -join '|') -eq "$($l.Chave)")
    if (-not $ok) { Write-Host ('      erro={0} remoções A={1} L={2} ações A={3} L={4} confirmação={5}' -f $erro, (Get-Chamadas "MUT:Remove-CimInstance:$SID_A"), (Get-Chamadas "MUT:Remove-CimInstance:$SID_L"), $a.Acao, $l.Acao, $Script:Estado.SelecaoSemBackup.Confirmacao) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'M4.3' -Tipo Reproducao 'Item marcado que deixou de ser selecionável na nova avaliação (processo vivo) => desmarcado COM mensagem na tela; o resto da escolha continua' {
    if (-not $Script:Tem79) { return $false }
    Set-ReplanT
    # o processo de L surge só na avaliação refeita pelo REPLANEJAR
    Set-Mock 'Get-MapaProcessosPorSid' { Add-Chamada 'Processos:Mapa'; $m = @{}; if ($Script:ReplanT -ge 1) { $m[$SID_L] = @([pscustomobject]@{ Nome = 'agente.exe'; ProcessId = 999 }) }; [pscustomobject]@{ Confiavel = $true; Mapa = $m; Erro = $null } }
    $erro = Invoke-SelecaoT @('C', 'X')
    $a = Get-ItemSelT $SID_A; $l = Get-ItemSelT $SID_L
    $msgL = ([regex]::Matches((Get-TextoTelaT), 'antigo: desmarcado')).Count
    $ok = (-not $erro) -and $l -and ($l.Selecionado -eq $false) -and ("$($l.Estado)" -ne 'Autorizado') -and $a -and ($a.Selecionado -eq $true) -and ($msgL -ge 1) -and ((Get-Mut) -eq 0)
    if (-not $ok) { Write-Host ('      erro={0} L={1}/{2} A={3} mensagem={4}' -f $erro, $l.Selecionado, $l.Estado, $a.Selecionado, $msgL) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'M4.4' -Tipo Regressao 'Limite do REPLANEJAR inalterado: mudança em TODAS as confirmações => 3 tentativas, depois "Replanejar (limite)" e módulo IGNORADO; nenhuma remoção' {
    if (-not $Script:Tem79) { return $false }
    Set-ReplanT -Mudancas 99
    $erro = Invoke-SelecaoT @('C', 'C', 'C', 'C')
    $m = $Script:ModulosDetalhe[$Script:NomeModuloSelecaoSemBackup]
    $ok = (-not $erro) -and ((Get-Chamadas 'ConfereIdentidade') -eq 3) -and ("$($Script:Estado.SelecaoSemBackup.Confirmacao)" -eq 'Replanejar (limite)') -and $m -and ("$($m.Status)" -eq 'IGNORADO') -and ((Get-Mut) -eq 0)
    if (-not $ok) { Write-Host ('      erro={0} conferências={1} confirmação={2} status={3}' -f $erro, (Get-Chamadas 'ConfereIdentidade'), $Script:Estado.SelecaoSemBackup.Confirmacao, $m.Status) -ForegroundColor Yellow }
    $ok }
}

# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.10.0 (ALTERAÇÕES, NOVAS, CONSTANTES E ESTRUTURA DECLARADAS) ===' -ForegroundColor Cyan
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
$Script:ImpressaoT = $null
$arqImp = Join-Path $raizTestes 'impressao-funcoes-v7.10.0.json'
if ([IO.File]::Exists($arqImp)) { $Script:ImpressaoT = [IO.File]::ReadAllText($arqImp) | ConvertFrom-Json }
function Get-TextosFuncoesT { $ast = Get-AstCodigo -Caminho $ScriptPath; $h = @{}; foreach ($f in $ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { $h[$f.Name] = $f.Extent.Text }; return $h }
function Get-TextosAtribuicoesT {
    $h = [ordered]@{}
    foreach ($arq in (Get-ArquivosFuncoesModulo -Caminho $ScriptPath)) {
        $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseFile($arq, [ref]$tk, [ref]$er)
        foreach ($s in $a.EndBlock.Statements) { if ($s -isnot [System.Management.Automation.Language.AssignmentStatementAst]) { continue }; $k = $s.Left.Extent.Text; if ($h.Contains($k)) { $h[$k] += "`n" + $s.Extent.Text } else { $h[$k] = $s.Extent.Text } } }
    return $h }
$Script:DeclT = if ($Script:AlteracoesDeclaradasPorVersao.Contains('7.10.1')) { $Script:AlteracoesDeclaradasPorVersao['7.10.1'] } else { [ordered]@{} }
# 7.11.0 — como nas suítes 780–7100: a lista PRÓPRIA continua exata; as declarações das versões POSTERIORES só desculpam mudanças
$Script:PostT = Get-AlteracoesPosteriores -Versao '7.10.1'
Test-Caso -Id 'V1' -Tipo Contrato 'Funções da 7.10.0: todas existem; as que mudaram são EXATAMENTE as declaradas para a 7.10.1 (e as das versões posteriores), cada uma com motivo' {
    if (-not $Script:ImpressaoT -or $Script:DeclT.Count -eq 0) { return $false }
    $atual = Get-TextosFuncoesT; $faltam = @(); $mudaram = @()
    foreach ($p in $Script:ImpressaoT.Funcoes.PSObject.Properties) { if (-not $atual.ContainsKey($p.Name)) { $faltam += $p.Name } elseif ((Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name } }
    $naoDecl = @($mudaram | Where-Object { -not $Script:DeclT.Contains($_) -and -not $Script:PostT.Contains($_) }); $semMud = @($Script:DeclT.Keys | Where-Object { $mudaram -notcontains $_ })
    $semMotivo = @($Script:DeclT.Keys | Where-Object { -not "$($Script:DeclT[$_])".Trim() })
    if ($faltam.Count -or $naoDecl.Count -or $semMud.Count -or $semMotivo.Count) { Write-Host ('      faltam: {0} | sem declaração: {1} | declaradas sem mudança: {2} | sem motivo: {3}' -f ($faltam -join ','), ($naoDecl -join ','), ($semMud -join ','), ($semMotivo -join ',')) -ForegroundColor Yellow }
    ($faltam.Count -eq 0) -and ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) -and ($semMotivo.Count -eq 0) }
Test-Caso -Id 'V2' -Tipo Contrato 'Nenhuma função nova nem removida na 7.10.1 (as correções ficam nas funções existentes; uma nova exigiria declaração; 7.11.0: só as novas DECLARADAS por versões posteriores)' {
    if (-not $Script:ImpressaoT) { return $false }
    $antigas = @($Script:ImpressaoT.Funcoes.PSObject.Properties.Name); $atuais = @((Get-TextosFuncoesT).Keys)
    $decl = if ($Script:FuncoesNovasPorVersao.Contains('7.10.1')) { $Script:FuncoesNovasPorVersao['7.10.1'] } else { [ordered]@{} }
    $novasPost = Get-FuncoesNovasPosteriores -Versao '7.10.1'
    $novas = @($atuais | Where-Object { $antigas -notcontains $_ }); $removidas = @($antigas | Where-Object { $atuais -notcontains $_ })
    $naoDecl = @($novas | Where-Object { -not $decl.Contains($_) -and -not $novasPost.Contains($_) }); $declInex = @($decl.Keys | Where-Object { $novas -notcontains $_ })
    if ($naoDecl.Count -or $declInex.Count -or $removidas.Count) { Write-Host ('      novas sem declaração: {0} | declaradas inexistentes: {1} | removidas: {2}' -f ($naoDecl -join ','), ($declInex -join ','), ($removidas -join ',')) -ForegroundColor Yellow }
    ($naoDecl.Count -eq 0) -and ($declInex.Count -eq 0) -and ($removidas.Count -eq 0) }
Test-Caso -Id 'V3' -Tipo Contrato 'Constantes do módulo: alteradas e novas exatamente as declaradas para a 7.10.1 (só a versão; e as das versões posteriores); nenhuma removida' {
    if (-not $Script:ImpressaoT -or -not $Script:ImpressaoT.PSObject.Properties['Atribuicoes'] -or -not $Script:AtribuicoesPorVersao.Contains('7.10.1')) { return $false }
    $decl = $Script:AtribuicoesPorVersao['7.10.1']; $atrPost = Get-AtribuicoesPosteriores -Versao '7.10.1'
    $atual = Get-TextosAtribuicoesT; $faltam = @(); $mudaram = @()
    foreach ($p in $Script:ImpressaoT.Atribuicoes.PSObject.Properties) { if (-not $atual.Contains($p.Name)) { $faltam += $p.Name } elseif ((Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name } }
    # no PACOTE o .psm1 empacotado tem as atribuições do PRÓPRIO empacotador (Tools\New-BundleModulo.ps1), fora das regiões de origem
    $doBundle = @('$Script:ModuloEmpacotado', '$Script:ArquivosEmpacotados')
    $novas = @($atual.Keys | Where-Object { -not $Script:ImpressaoT.Atribuicoes.PSObject.Properties[$_] -and $doBundle -notcontains $_ })
    $tocadas = @($mudaram + $novas)
    $naoDecl = @($tocadas | Where-Object { -not $decl.Contains($_) -and -not $atrPost.Contains($_) }); $semMud = @($decl.Keys | Where-Object { $tocadas -notcontains $_ })
    if ($faltam.Count -or $naoDecl.Count -or $semMud.Count) { Write-Host ('      faltam: {0} | sem declaração: {1} | declaradas sem mudança: {2}' -f ($faltam -join ','), ($naoDecl -join ','), ($semMud -join ',')) -ForegroundColor Yellow }
    ($faltam.Count -eq 0) -and ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) }
Test-Caso -Id 'V4' -Tipo Contrato 'Estrutura igual à da 7.10.0: os mesmos 39 arquivos, na mesma ordem de carga; nenhuma parte passa de 600 linhas (7.3.6+: 43 arquivos — os 39 na mesma ordem e, no fim, 25-Rede, 25b-Rede-Acoes-Tela, 26-Impressao e 26b-Impressao-Acoes; o teto de 600 linhas vale também para as quatro)' {
    $psm = [IO.File]::ReadAllText($Script:Psm1T)
    $ordem = if ([IO.Directory]::Exists((Join-Path (Split-Path $Script:Psm1T) 'Privado'))) {
        $bloco = [regex]::Match($psm, '(?s)\$Script:ArquivosModulo\s*=\s*@\((.*?)\)').Groups[1].Value; @([regex]::Matches($bloco, "'([^']+\.ps1)'") | ForEach-Object { $_.Groups[1].Value }) }
        else { @([regex]::Matches($psm, '(?m)^#region (\S+\.ps1) sha256=[0-9A-F]{64}\r?$') | ForEach-Object { $_.Groups[1].Value }) }
    # 7.3.6+: as partes que os releases seguintes acrescentaram (Get-AcrescimosContrato, do Harness) vêm no FIM, na ordem de carga
    # declarada (25-Rede, 25b-Rede-Acoes-Tela, 26-Impressao, 26b-Impressao-Acoes); antes da 7.3.6 nada é acrescentado (os 39 de sempre)
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath; $ordemEsperadaT = @(@($Script:ArquivosModulo7100T) + @($acrT.Partes))
    $igual = (($ordem -join '|') -eq ($ordemEsperadaT -join '|'))
    $partes = @('02-Configuracao.ps1', '02b-Configuracao-Carga.ps1', '02c-Configuracao-Coerencia.ps1', '10-Selecao-Usuarios.ps1', '10d-Backup-Perfil.ps1', '10e-Executor-Exclusao.ps1', '10f-Atalhos-Perfis.ps1',
                '10g-Executor-Etapas.ps1', '10h-Resultado-Exclusao.ps1', '14-Tela-Primitivas.ps1', '14b-Tela-Modelos.ps1', '14c-Tela-Renderizadores.ps1', '14d-Tela-Console.ps1', '14e-Menus.ps1',
                '14f-Tela-Configuracoes.ps1', '14g-Tela-Detalhes.ps1', '20-Snapshot-Relatorio.ps1', '20b-Relatorio-Renderizadores.ps1') + @($acrT.Partes)   # 7.3.6+: o teto vale também para as partes novas (nenhuma antes da 7.3.6)
    $grandes = @(foreach ($a in (Get-ArquivosFuncoesModulo -Caminho $ScriptPath)) { $n = [IO.Path]::GetFileName($a); if ($partes -contains $n -and @([IO.File]::ReadAllLines($a)).Count -gt 600) { $n } })
    if (-not $igual -or $grandes.Count) { Write-Host ('      ordem igual: {0} ({1} arquivos; esperados {3}) | grandes: {2}' -f $igual, $ordem.Count, ($grandes -join ','), $ordemEsperadaT.Count) -ForegroundColor Yellow }
    $igual -and ($grandes.Count -eq 0) }
}

# =============================================================================
if (Test-Grupo 'A') {
Write-Host ''; Write-Host '=== A — RELEASE 7.10.1 ===' -ForegroundColor Cyan
# código da 7.10.0 medido como "antes" nesta rodada (Get-HashCodigo da entrada + manifesto + módulo da FONTE da 7.10.0)
$Script:CodigoV7100T = '4C5125815DE888C85AA5683147C8F1C89FFDE0B12A76E6C700C1716574A2E697'
Test-Caso -Id 'A1' -Tipo Contrato 'Versão do pacote (7.10.1 ou posterior) COERENTE em todas as fontes: $Script:Versao, manifesto (ModuleVersion; ReleaseNotes -> CHANGELOG da versão, existente), .bat, .ps1 (.NOTES), config.json (_esquema) e config.schema.json; CHANGELOG-v7.10.1.md continua no pacote' {
    $m = Get-ManifestoT; if (-not $m) { return $false }
    # 7.11.0 — antes o literal 7.10.1; agora a versão do pacote, que não pode ser anterior à 7.10.1 (a exigência de coerência é a mesma)
    $v = "$Script:Versao"; $ve = [regex]::Escape($v); $vOk = $false; try { $vOk = (Test-VersaoLinhagem -Versao $v -Minima '7.10.1' -Raiz (Split-Path -Parent $ScriptPath)) } catch { }
    $bat = Join-Path $Script:RaizPacoteT 'Manutencao-Windows.bat'; $cfg = Join-Path $Script:RaizPacoteT 'Config\config.json'; $sch = Join-Path $Script:RaizPacoteT 'Config\config.schema.json'
    $notas = [regex]::Match([IO.File]::ReadAllText($ScriptPath), '(?s)\.NOTES(.*?)#>').Groups[1].Value
    $res = [ordered]@{
        script = $vOk; manifesto = ("$($m.ModuleVersion)" -eq $v)
        notas = ("$($m.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT ('CHANGELOG-v{0}.md' -f $v))) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.10.1.md'))
        bat = [IO.File]::Exists($bat) -and ([regex]::Matches([IO.File]::ReadAllText($bat), ('v{0}' -f $ve)).Count -ge 2)
        ps1 = ($notas -match ('Versão \.+: {0}' -f $ve)); config = [IO.File]::Exists($cfg) -and ("$(([IO.File]::ReadAllText($cfg) | ConvertFrom-Json)._esquema)" -match ('v{0}' -f $ve))
        schema = [IO.File]::Exists($sch) -and ("$(([IO.File]::ReadAllText($sch) | ConvertFrom-Json).'$id')" -eq ('manutencao-windows/{0}/config.schema.json' -f $v))
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'A2' -Tipo Contrato 'Contrato público inalterado desde a 7.10.0: 9 exportações; 14 parâmetros; códigos de saída; tarefas; 67 chaves de configuração (Compare-Contrato -FalharEmQuebra, só por AST; 7.3.6+: 71 chaves — as 67 e, pelo nome, as quatro da Rede e Impressão)' {
    $m = Get-ManifestoT; if (-not $m) { return $false }
    $exp = @($m.FunctionsToExport)
    $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$tk, [ref]$er)
    $params = @($a.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
    # 7.3.6+: as chaves que os releases seguintes acrescentaram (Get-AcrescimosContrato, do Harness) entram pelo NOME; antes da 7.3.6, as 67
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath
    $chavesOkT = ($Script:Schema.Count -eq (67 + @($acrT.Chaves).Count)) -and (@(@($acrT.Chaves) | Where-Object { -not $Script:Schema.Contains($_) }).Count -eq 0)
    $ok = ($exp.Count -eq 9) -and ($params.Count -eq 14) -and $chavesOkT
    $base = Join-Path (Split-Path $Script:RaizPacoteT) 'Manutencao-Windows-v7.10.0\Manutencao-Windows.ps1'
    $cmp = Join-Path $Script:RaizPacoteT 'Tools\Compare-Contrato.ps1'
    if ([IO.File]::Exists($base) -and [IO.File]::Exists($cmp)) {
        $null = & $cmp -Base $base -Novo $ScriptPath -FalharEmQuebra *> $null
        if ($LASTEXITCODE -ne 0) { $ok = $false; Write-Host ('      Compare-Contrato: código {0}' -f $LASTEXITCODE) -ForegroundColor Yellow }
    } elseif ($Detalhado) { Write-Host '      (7.10.0 fora do pacote: comparação por AST só com as contagens)' -ForegroundColor Gray }
    if (-not $ok) { Write-Host ('      exportações {0} | parâmetros {1} | chaves {2}' -f $exp.Count, $params.Count, $Script:Schema.Count) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'A3' -Tipo Contrato 'CHANGELOG-v7.10.1: M1–M4 com causa, correção e evidência; testes antigos alterados; resultados; controle negativo; medições; pacote; pendências; NÃO TESTADO; base 7.10.0 identificada' {
    $p = Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.10.1.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p)
    $res = [ordered]@{
        m = (@('M1', 'M2', 'M3', 'M4') | Where-Object { $t -notmatch ('(?m)^### {0}\b' -f $_) }).Count -eq 0
        secoes = (@('Testes antigos alterados', 'Resultados', 'Controle negativo', 'Medições', 'Pacote', 'Pendências', 'NÃO TESTADO') | Where-Object { $t -notmatch ('(?m)^## \d+\. {0}' -f [regex]::Escape($_)) }).Count -eq 0
        base = ($t -match '4D48C96CA8137439BB2E7DB76BDBCBCB1E1814C70F0EBA31E07748D9C6244813'); codigo = ($t -match $Script:CodigoV7100T.Substring(0, 12))
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'A4' -Tipo Contrato 'README: título com a versão do pacote (7.10.1 ou posterior) e seção 0.7101 (antes da 0.7100) com os quatro defeitos corrigidos' {
    $p = Join-Path $Script:RaizPacoteT 'README.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p)
    $sec = [regex]::Match($t, '(?ms)^## 0\.7101 .*?(?=^## 0\.7100 )').Value
    # 7.11.0 — título na versão DO PACOTE (não anterior à 7.10.1); a seção 0.7101 continua
    ($t -match ('^# Manutenção Windows Unificada — v{0}' -f [regex]::Escape("$Script:Versao"))) -and (Test-VersaoLinhagem -Versao "$Script:Versao" -Minima '7.10.1' -Raiz (Split-Path -Parent $ScriptPath)) -and $sec -and ($sec -match 'largura total') -and ($sec -match 'Exigem atenção') -and ($sec -match 'Replanejar') -and ($sec -match 'conta local sem perfil') }
Test-Caso -Id 'A5' -Tipo Contrato 'TESTES-MANUAIS: roteiro da 7.10.1 (dígitos de largura total num console real/IME; filtro "Exigem atenção" do HTML com alvo em erro nos navegadores) com critérios' {
    $p = Join-Path $raizTestes 'TESTES-MANUAIS.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p)
    $sec = [regex]::Match($t, '(?ms)^## .*7\.10\.1.*?(?=^## |\z)').Value
    $sec -and ($sec -match 'largura total') -and ($sec -match 'IME') -and ($sec -match 'Exigem atenção') -and ($sec -match 'navegador') -and ($sec -match 'Critério') -and ($sec -match 'NÃO TESTADO') }
Test-Caso -Id 'A6' -Tipo Contrato 'Gate: a suíte 7101 está na lista ÚNICA do gate (Test-RelatorioSuite); o contrato de casos é conferido pelo Test-Pacote (CONTRATO)' {
    $gate = [IO.File]::ReadAllText((Join-Path $Script:RaizPacoteT 'Tools\Test-RelatorioSuite.ps1'))
    ($gate -match "'Invoke-TestesRevisao7101' = 'Revisao7101'") }
Test-Caso -Id 'A7' -Tipo Contrato 'Medição ANTES desta rodada (Tests\Medidas): o código da 7.10.0 (mesmo SHA-256), 4 cenários x 10/100/600/1000, travas aprovadas, mediana e dispersão, nos dois motores' {
    $dirM = Join-Path $raizTestes 'Medidas'; $ruim = @()
    foreach ($m in 'ps7', 'ps51') {
        $arq = Join-Path $dirM ('medidas-v7.10.0-antes-{0}.json' -f $m)
        if (-not [IO.File]::Exists($arq)) { $ruim += "$m ausente"; continue }
        $j = [IO.File]::ReadAllText($arq) | ConvertFrom-Json; $res = @($j.Resultados)
        $comb = @($res | ForEach-Object { '{0}/{1}' -f $_.Cenario, $_.Alvos } | Sort-Object -Unique)
        if ($comb.Count -ne 16 -or @($res | Where-Object { $_.Invariantes.Aprovado -ne $true }).Count -or $j.SomenteInvariantes -or [int]$j.Repeticoes -lt 5 -or [int]$j.RepeticoesFluxo -lt 3) { $ruim += "$m incompleto" }
        if ("$($j.CodigoMedido.CodigoSha256)" -ne $Script:CodigoV7100T -or "$($j.CodigoMedido.Versao)" -ne '7.10.0') { $ruim += "$m não é o código da 7.10.0" }
        $motorOk = if ($m -eq 'ps7') { "$($j.Ambiente.Edicao)" -eq 'Core' } else { "$($j.Ambiente.Edicao)" -eq 'Desktop' }
        if (-not $motorOk) { $ruim += "$m motor $($j.Ambiente.Edicao)" } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
}

# =============================================================================
# os dublês da fixtura saem ANTES do relatório: no Windows PowerShell 5.1 o Get-FileHash chama "Test-Path -PathType Container" e o dublê
# de Test-Path (que ignora -PathType) fazia o SHA-256 do código registrado no resultado sair vazio por arquivo (o mesmo para qualquer código)
Reset-TodosMocks
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
