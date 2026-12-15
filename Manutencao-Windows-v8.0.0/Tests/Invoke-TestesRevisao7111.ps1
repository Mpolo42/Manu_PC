#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.11.1: defeitos encontrados na revalidação da 7.11.0 (D1–D5),
    paridade com a 7.11.0 e release.

.DESCRIPTION
    Grupos:
      D1  último uso (LastUseTime) AUSENTE nas duas leituras não é "perfil
          alterado": a decisão sustentada pelo LastLogon da conta local (ou pela
          atividade no AD) volta a ser executável; mudança real continua abortando;
      D2  perfil que já não existia antes de qualquer efeito (provedor, pasta,
          ProfileList e, nas regras que a removem, a conta) => "Já ausente"
          (sucesso idempotente), nunca "abortado — preservado";
      D3  texto do módulo da seleção sem backup com já ausentes / efeito não
          confirmado, como o das políticas;
      D4  tabela de resultado do console com rótulo próprio para as ações da
          7.10/7.11 (nunca "AUTORIZADO" para um alvo executado);
      D5  retenção dos logs alcança o relatório HTML da ferramenta (e as sobras
          .tmp de publicação);
      V   paridade com a 7.11.0 (funções, assinaturas, constantes e estrutura);
      A   release 7.11.1 (versão, contrato público, documentação, gate, mutações).
    Dependências SIMULADAS (AD, perfis, contas, processos, Registro, relógio);
    arquivos só na pasta temporária da suíte. Nenhum DC real é consultado,
    nenhum perfil ou conta real é tocado, nenhuma telemetria é enviada.

.EXAMPLE
    .\Invoke-TestesRevisao7111.ps1
    .\Invoke-TestesRevisao7111.ps1 -ScriptPath <7.11.0>\Manutencao-Windows.ps1 -Grupos D1,D2,D3,D4,D5   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('D1', 'D2', 'D3', 'D4', 'D5', 'V', 'A'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
. (Join-Path $raizTestes 'TelaObjetos.ps1')   # tela verificada SOBRE OBJETOS (regra da 7.7)
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
$Script:H.Suite = 'Revisao7111'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('D1', 'D2', 'D3', 'D4', 'D5', 'V', 'A') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw7111'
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
# resultado de um caso com diagnóstico: o motivo da reprovação aparece no console da suíte
function Test-TudoT { param([System.Collections.IDictionary]$Res, [string]$Extra = '')
    $f = @($Res.Keys | Where-Object { -not $Res[$_] })
    if ($f.Count) { Write-Host ('      falhou: {0}{1}' -f ($f -join ', '), $(if ($Extra) { ' | ' + $Extra } else { '' })) -ForegroundColor Yellow }
    return ($f.Count -eq 0) }

# ---- insumos da 7.11.0 (dados conferidos, não instruções) ---------------------------
# código da FONTE da 7.11.0 (Get-HashCodigo da entrada + manifesto + módulo) e SHA-256 do ZIP entregue
$Script:CodigoV7110T = 'C8B69A0C17B14DF98C5814ED5C5190E4305B3F6DBF1687EA6B107C379425816B'
$Script:ZipV7110T = '5C1722801A90F3D315AB5A24C4116CE14B005A6026EF9BDBE1F8719B4F1656F6'
# arquivos do módulo da 7.11.0, na ordem de carga (a 7.11.1 não acrescenta nem remove arquivos)
$Script:ArquivosModulo7110T = @('01-Identidade-Estado.ps1', '02-Configuracao.ps1', '02b-Configuracao-Carga.ps1', '02c-Configuracao-Coerencia.ps1', '03-Log-Relatorio.ps1', '04-Ambiente-Privilegios.ps1',
    '05-Seguranca-Caminhos.ps1', '06-Motor-Limpeza.ps1', '07-Fallback-Perfil.ps1', '08-Limpeza.ps1', '09-Identidade-Perfis.ps1', '10-Selecao-Usuarios.ps1', '10b-Politica-AD9Meses.ps1',
    '10c-Decisao-Unica.ps1', '10d-Backup-Perfil.ps1', '10e-Executor-Exclusao.ps1', '10f-Atalhos-Perfis.ps1', '10g-Executor-Etapas.ps1', '10h-Resultado-Exclusao.ps1', '11-Diagnostico.ps1',
    '12-Data-Hora.ps1', '13-Orquestracao.ps1', '14-Tela-Primitivas.ps1', '14b-Tela-Modelos.ps1', '14c-Tela-Renderizadores.ps1', '14d-Tela-Console.ps1', '14e-Menus.ps1', '14f-Tela-Configuracoes.ps1',
    '14g-Tela-Detalhes.ps1', '15-Corporativo.ps1', '16-Inicializacao.ps1', '17-PreVoo-Elevacao.ps1', '18-Coleta-Paralela.ps1', '19-Telemetria.ps1', '20-Snapshot-Relatorio.ps1',
    '20b-Relatorio-Renderizadores.ps1', '21-Presenca-AD.ps1', '22-Inventario-Perfis.ps1', '23-Selecao-SemBackup.ps1')

# ---- fixturas da seleção (copiadas da Revisao7110, que as trouxe da Revisao7101/7100/790: mesma base fictícia, espiões e operador) ----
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
    $Script:Estado.RunId = 'TESTE0007111'; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false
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

# ---- auxiliares da 7.10 (trazidos da Revisao7110) ------------------------------------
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


# ---- auxiliares próprios da 7.11.1 -----------------------------------------------------
function Get-MotRevT { param($R) if ($R.Res.Contains('Etapas')) { (@($R.Res.Etapas.Revalidacao.Motivos) + @($R.Res.Etapas.Efeito.Motivos) + @($R.Res.Etapas.PosCondicao.Motivos)) -join ' | ' } else { '' } }
function Get-ContaLocalT { param([double]$Dias) [pscustomobject]@{ Nome = 'antigo'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-$Dias); Origem = 'Local' } }
# perfil LOCAL sem LastUseTime (o provedor não o informa): a idade vem do LastLogon da conta local (fonte confiável) e da pasta
function New-PerfilSemUsoT { param([string]$Pasta = 'antigo', [string]$Sid = $SID_L, [double]$Dias = 400)
    $p = New-PerfilT $Pasta $Sid $Dias; $p.LastUseTime = $null; return $p }
# tira o perfil do provedor fictício (e, salvo -ManterPasta, apaga a pasta da sandbox): "removido por outro processo"
function Remove-PerfilFixturaT { param($P, [switch]$ManterPasta)
    foreach ($x in @($Script:PerfisT | Where-Object { $_.SID -eq $P.SID })) { [void]$Script:PerfisT.Remove($x) }
    if (-not $ManterPasta -and (Microsoft.PowerShell.Management\Test-Path -LiteralPath $P.LocalPath)) { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $P.LocalPath -Recurse -Force } }

# =============================================================================
if (Test-Grupo 'D1') {
Write-Host ''; Write-Host '=== D1 — ÚLTIMO USO AUSENTE NAS DUAS LEITURAS NÃO É "PERFIL ALTERADO" ===' -ForegroundColor Cyan
$Script:FotoBaseT = [pscustomobject]@{ SID = $SID_L; LocalPath = 'C:\Users\antigo'; Special = $false; Loaded = $false; LastUseTime = $null }
function Get-DivT { param($A, [hashtable]$Mudar = @{})
    $b = [pscustomobject]@{ SID = $A.SID; LocalPath = $A.LocalPath; Special = $A.Special; Loaded = $A.Loaded; LastUseTime = $A.LastUseTime }
    foreach ($k in @($Mudar.Keys)) { $b.$k = $Mudar[$k] }
    @(Get-DivergenciasPerfilAtual -Anterior $A -Atual $b -AgoraUtc $T0) }
Test-Caso -Id 'D1.1' -Tipo Reproducao 'Comparação pura: LastUseTime AUSENTE nas duas fotografias (demais campos iguais) => nenhuma divergência (a decisão se sustentou por outra fonte confiável)' {
    if (-not (Test-FuncaoExiste 'Get-DivergenciasPerfilAtual')) { return $false }
    $d = Get-DivT $Script:FotoBaseT
    $v = Get-DivT ([pscustomobject]@{ SID = $SID_L; LocalPath = 'C:\Users\antigo'; Special = $false; Loaded = $false; LastUseTime = '' })
    Test-TudoT ([ordered]@{ nulo = ($d.Count -eq 0); vazio = ($v.Count -eq 0) }) ("nulo: {0} | vazio: {1}" -f ($d -join ' / '), ($v -join ' / ')) }
Test-Caso -Id 'D1.2' -Tipo Regressao 'Comparação pura: o último uso que MUDA continua divergindo (presente->ausente, ausente->presente, ilegível, instante diferente, futuro) e Loaded/Special/SID/caminho também com LastUseTime ausente nas duas' {
    if (-not (Test-FuncaoExiste 'Get-DivergenciasPerfilAtual')) { return $false }
    $comData = [pscustomobject]@{ SID = $SID_L; LocalPath = 'C:\Users\antigo'; Special = $false; Loaded = $false; LastUseTime = $T0.AddDays(-400) }
    $ilegivel = [pscustomobject]@{ SID = $SID_L; LocalPath = 'C:\Users\antigo'; Special = $false; Loaded = $false; LastUseTime = 'data-ilegivel' }
    $cita = { param($l, [string]$p) ($l -join ' ') -match $p }
    Test-TudoT ([ordered]@{
        sumiu = & $cita (Get-DivT $comData @{ LastUseTime = $null }) 'LastUseTime'
        surgiu = & $cita (Get-DivT $Script:FotoBaseT @{ LastUseTime = $T0.AddDays(-1) }) 'LastUseTime'
        ilegivel = & $cita (Get-DivT $Script:FotoBaseT @{ LastUseTime = 'data-ilegivel' }) 'LastUseTime'
        ilegivelNasDuas = & $cita (Get-DivT $ilegivel) 'LastUseTime'
        instante = & $cita (Get-DivT $comData @{ LastUseTime = $T0.AddDays(-399) }) 'LastUseTime'
        futuro = & $cita (Get-DivT $Script:FotoBaseT @{ LastUseTime = $T0.AddDays(3) }) 'futuro'
        igualComData = ((Get-DivT $comData).Count -eq 0)
        loaded = & $cita (Get-DivT $Script:FotoBaseT @{ Loaded = $true }) 'Loaded'
        special = & $cita (Get-DivT $Script:FotoBaseT @{ Special = $true }) 'Special'
        sid = & $cita (Get-DivT $Script:FotoBaseT @{ SID = "$MAQ-1999" }) 'SID'
        caminho = & $cita (Get-DivT $Script:FotoBaseT @{ LocalPath = 'C:\Users\outro' }) 'caminho' }) }
function New-AlvoLocalSemUsoT { param([double]$Dias = 400)
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $Script:PerfilL = New-PerfilSemUsoT -Dias $Dias
    Set-CenarioSel -Perfis @($Script:PerfilL) -Contas @{ $SID_L = (Get-ContaLocalT $Dias) }
    $p = Get-PlanoSelT; return (Get-ItemT $p $SID_L) }
Test-Caso -Id 'D1.3' -Tipo Reproducao 'Seleção sem backup: perfil LOCAL sem LastUseTime, autorizado pelo LastLogon (400 dias, ramo 364) => a revalidação aprova e o executor remove só o perfil (antes: aborto [PERFIL_ALTERADO] "ausente ou inválido na releitura" em toda execução)' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoLocalSemUsoT
    $r = Invoke-ExecutorT $alvo; $mot = Get-MotRevT $r
    Test-TudoT ([ordered]@{ avaliado = $alvo -and ("$($alvo.Estado)" -eq 'Autorizado') -and ("$($alvo.Ramo)" -eq 'Local364'); removido = ($r.Ok -eq $true) -and ($r.Mut -eq 1)
        pos = ("$($r.Res.Etapas.PosCondicao.Estado)" -eq 'Confirmada'); semAlterado = ($mot -notmatch 'PERFIL_ALTERADO') -and ((Get-LogJ) -notmatch 'PERFIL_ALTERADO')
        contaPreservada = ((Get-Chamadas 'MUT:Remove-LocalUser:*') -eq 0) }) ("estado={0} ramo={1} ok={2} mut={3} motivos={4} erro={5}" -f $alvo.Estado, $alvo.Ramo, $r.Ok, $r.Mut, $mot, $r.Erro) }
# executor REAL numa regra que remove a CONTA (Local >365 dias), com a revalidação SIMULADA devolvendo a fotografia relida
# (a revalidação real dessa regra é coberta pelas suítes 7100/7101; aqui interessa a ÚLTIMA leitura do executor, depois da conta)
function Invoke-ExecutorContaT { param([hashtable]$MudarUltima = $null)
    Reset-Cenario; Clear-PerfisT
    $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirPoliticaLocal365 = $true; $Script:Config.PermitirRemoverContaLocal = $true; $Script:Config.VersaoConfig = 2
    $Script:PerfilL = New-PerfilSemUsoT -Dias 500
    Set-CenarioSel -Perfis @($Script:PerfilL) -Contas @{ $SID_L = (Get-ContaLocalT 500) }
    Set-Mock 'Assert-OperationAllowed' { param($Operacao, [switch]$Silenciosa, [string]$Tipo) $true }
    Set-Mock 'Test-ComandoDisponivel' { param($Nome) $true }
    Set-Mock 'Invoke-RevalidacaoImediata' { param($Usuario, [int]$Dias, [string]$Regra = '', [string]$Ramo = '', [hashtable]$Diagnostico = $null)
        Add-Chamada 'Revalidacao'
        $pp = @($Script:PerfisT | Where-Object { $_.SID -eq $Usuario.SID }) | Select-Object -First 1
        if (-not $pp) { return $null }
        [pscustomobject]@{ Perfil = $pp; Processos = @(); Uso = $null; Tipo = 'Local'; ContasLocais = @{ $SID_L = $Script:ContasT[$SID_L] }; EvidenciaAD = $null; LimiteUtc = $null
                           Decisao = [pscustomobject]@{ Regra = 'Local365' }; PrivilegioAD = $null } }
    if ($MudarUltima) {
        # só as leituras FILTRADAS por SID mudam (a última do executor e a pós-condição); a revalidação simulada lê a lista
        $Script:MudarUltT = $MudarUltima
        Set-RotaCim 'Win32_UserProfile' { param($f)
            if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]
                return @($Script:PerfisT | Where-Object { $_.SID -eq $s } | ForEach-Object { $o = [pscustomobject]@{ SID = $_.SID; LocalPath = $_.LocalPath; Special = $_.Special; Loaded = $_.Loaded; LastUseTime = $_.LastUseTime }
                                                                                  foreach ($k in @($Script:MudarUltT.Keys)) { $o.$k = $Script:MudarUltT[$k] }; $o }) }
            @($Script:PerfisT) }
    }
    $u = [pscustomobject]@{ Nome = 'antigo'; SID = $SID_L; Perfil = $Script:PerfilL.LocalPath; Tipo = 'Local'; ContaLocal = $true }
    $res = @{}; $ok = $null; $erro = $null
    try { $ok = & { Remove-UserProfileControlled -Usuario $u -Dias 0 -Politica 'Local365' -Decisao ([pscustomobject]@{ Regra = 'Local365' }) -Resultado $res } 6> $null } catch { $erro = $_.Exception.Message }
    [pscustomobject]@{ Ok = $ok; Res = $res; Erro = $erro; MutPerfil = (Get-Chamadas "MUT:Remove-CimInstance:$SID_L"); MutConta = (Get-Chamadas "MUT:Remove-LocalUser:$SID_L") } }
Test-Caso -Id 'D1.4' -Tipo Reproducao 'Regra que remove a CONTA (Local >365 dias), perfil sem LastUseTime nas duas leituras: conta E perfil removidos, efeito concluído (antes: a conta saía e o perfil ficava — "falha no efeito" [PERFIL_ALTERADO])' {
    if (-not (Test-FuncaoExiste 'Get-DivergenciasPerfilAtual')) { return $false }
    $r = Invoke-ExecutorContaT; $mot = Get-MotRevT $r
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); ok = ($r.Ok -eq $true); conta = ($r.MutConta -eq 1); perfil = ($r.MutPerfil -eq 1)
        efeito = ("$($r.Res.Etapas.Efeito.Estado)" -eq 'Concluido'); pos = ("$($r.Res.Etapas.PosCondicao.Estado)" -eq 'Confirmada'); semAlterado = ($mot -notmatch 'PERFIL_ALTERADO') }) ("ok={0} conta={1} perfil={2} efeito={3} motivos={4} erro={5}" -f $r.Ok, $r.MutConta, $r.MutPerfil, $r.Res.Etapas.Efeito.Estado, $mot, $r.Erro) }
Test-Caso -Id 'D1.5' -Tipo Regressao 'Mesma regra: a última leitura passa a TER último uso (ontem) => a mudança observada continua invalidando: perfil NÃO removido, falha no efeito com [PERFIL_ALTERADO] (Q2 da 7.11.0 preservado)' {
    if (-not (Test-FuncaoExiste 'Get-DivergenciasPerfilAtual')) { return $false }
    $r = Invoke-ExecutorContaT -MudarUltima @{ LastUseTime = $T0.AddDays(-1) }; $mot = Get-MotRevT $r
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); naoRemoveuPerfil = ($r.Ok -ne $true) -and ($r.MutPerfil -eq 0); motivo = ($mot -match 'PERFIL_ALTERADO') -and ($mot -match 'LastUseTime')
        efeito = ("$($r.Res.Etapas.Efeito.Estado)" -eq 'Falhou') }) ("ok={0} perfil={1} efeito={2} motivos={3} erro={4}" -f $r.Ok, $r.MutPerfil, $r.Res.Etapas.Efeito.Estado, $mot, $r.Erro) }
}

# =============================================================================
if (Test-Grupo 'D2') {
Write-Host ''; Write-Host '=== D2 — PERFIL QUE JÁ NÃO EXISTIA ANTES DO EFEITO: "JÁ AUSENTE", NUNCA "PRESERVADO" ===' -ForegroundColor Cyan
Test-Caso -Id 'D2.1' -Tipo Reproducao 'Executor: o perfil sumiu por completo (provedor, pasta e ProfileList) entre a seleção e a execução => sucesso idempotente JaAusente: retorno $true, efeito NÃO iniciado, pós-condição confirmada, zero remoções, nenhum alvo abortado' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T; Remove-PerfilFixturaT $Script:PerfilA
    $r = Invoke-ExecutorT $alvo
    Test-TudoT ([ordered]@{ ok = ($r.Ok -eq $true); acao = ("$($r.Res.Acao)" -eq 'JaAusente'); efeito = ("$($r.Res.Etapas.Efeito.Estado)" -eq 'NaoIniciada'); pos = ("$($r.Res.Etapas.PosCondicao.Estado)" -eq 'Confirmada')
        semMutacao = ((Get-Mut) -eq 0); semAborto = ([int]$Script:Stats.UsuariosAbortados -eq 0) -and ([int]$Script:Stats.UsuariosExcluidos -eq 0) }) ("ok={0} ação={1} efeito={2} pós={3} abortados={4} erro={5}" -f $r.Ok, $r.Res.Acao, $r.Res.Etapas.Efeito.Estado, $r.Res.Etapas.PosCondicao.Estado, $Script:Stats.UsuariosAbortados, $r.Erro) }
Test-Caso -Id 'D2.2' -Tipo Regressao 'Perfil fora do provedor mas a PASTA continua (resíduo) => aborto como antes ("perfil não existe mais"), revalidação reprovada, zero remoções, pasta intacta' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T; Remove-PerfilFixturaT $Script:PerfilA -ManterPasta
    $r = Invoke-ExecutorT $alvo
    Test-TudoT ([ordered]@{ naoOk = ($r.Ok -ne $true); acao = ("$($r.Res.Acao)" -eq 'Abortado'); rev = ("$($r.Res.Etapas.Revalidacao.Estado)" -eq 'Reprovada'); semMutacao = ((Get-Mut) -eq 0)
        abortado = ([int]$Script:Stats.UsuariosAbortados -eq 1); log = ((Get-LogJ) -match 'perfil não existe mais'); pasta = (Microsoft.PowerShell.Management\Test-Path -LiteralPath $Script:PerfilA.LocalPath) }) }
# regra que remove a CONTA, com a revalidação REAL: o perfil (pasta e ProfileList) já não existe; a conta local continua ou não
function Invoke-ExecutorSumiuContaT { param([bool]$ContaExiste)
    Reset-Cenario; Clear-PerfisT
    $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirPoliticaLocal365 = $true; $Script:Config.PermitirRemoverContaLocal = $true; $Script:Config.VersaoConfig = 2
    $p = New-PerfilT 'antigo' $SID_L 500
    Set-CenarioSel -Perfis @() -Contas $(if ($ContaExiste) { @{ $SID_L = (Get-ContaLocalT 500) } } else { @{} })
    Microsoft.PowerShell.Management\Remove-Item -LiteralPath $p.LocalPath -Recurse -Force
    Set-Mock 'Get-DecisaoAutorizacaoExclusao' { param($Politica, $Tipo, [switch]$SemPerfil) [pscustomobject]@{ Autorizado = $true; Motivos = @() } }
    $u = [pscustomobject]@{ Nome = 'antigo'; SID = $SID_L; Perfil = $p.LocalPath; Tipo = 'Local'; ContaLocal = $true }
    $res = @{}; $ok = $null; $erro = $null
    try { $ok = & { Remove-UserProfileControlled -Usuario $u -Dias 0 -Politica 'Local365' -Decisao ([pscustomobject]@{ Regra = 'Local365' }) -Resultado $res } 6> $null } catch { $erro = $_.Exception.Message }
    [pscustomobject]@{ Ok = $ok; Res = $res; Erro = $erro } }
Test-Caso -Id 'D2.3' -Tipo Regressao 'Regra que remove a CONTA: o perfil sumiu mas a CONTA local continua => não é "já ausente" (a conta ainda é alvo): aborto como antes, nada removido' {
    $r = Invoke-ExecutorSumiuContaT -ContaExiste $true
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); naoOk = ($r.Ok -ne $true); acao = ("$($r.Res.Acao)" -eq 'Abortado'); semMutacao = ((Get-Mut) -eq 0) }) ("ok={0} ação={1} erro={2}" -f $r.Ok, $r.Res.Acao, $r.Erro) }
Test-Caso -Id 'D2.4' -Tipo Reproducao 'Regra que remove a CONTA: perfil E conta já não existiam => JaAusente (pós-condição completa, inclusive a conta), sem efeito e sem aborto' {
    $r = Invoke-ExecutorSumiuContaT -ContaExiste $false
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); ok = ($r.Ok -eq $true); acao = ("$($r.Res.Acao)" -eq 'JaAusente'); semMutacao = ((Get-Mut) -eq 0); semAborto = ([int]$Script:Stats.UsuariosAbortados -eq 0) }) ("ok={0} ação={1} erro={2}" -f $r.Ok, $r.Res.Acao, $r.Erro) }
Test-Caso -Id 'D2.5' -Tipo Reproducao 'Ponta a ponta (opção 13): o perfil some DEPOIS de "EXCLUIR 1" => alvo "Já ausente", módulo CONCLUÍDO com "já ausentes=1" e sem efeito novo, nenhum abortado, SUCESSO (código 0); console e HTML coerentes' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400
    Set-CenarioSel -Perfis @($Script:PerfilA)
    $Script:FilaT = New-Object System.Collections.Queue; $Script:FilaT.Enqueue('C')
    Set-Mock 'Read-Host' { param($Prompt) Add-Chamada ('Pergunta:{0}' -f $Prompt)
        if ("$Prompt" -match 'EXCLUIR 1') { Remove-PerfilFixturaT $Script:PerfilA; return 'EXCLUIR 1' }
        if ($Script:FilaT.Count) { $Script:FilaT.Dequeue() } else { '0' } }
    Set-OperadorT
    $erro = $null
    try { & { Invoke-SelecaoSemBackup -Origem 'Menu' } *> $null } catch { $erro = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    $i = Get-ItemExecT $SID_A; $m = $Script:ModulosDetalhe[$Script:NomeModuloSelecaoSemBackup]
    $Script:Estado.StatusFinal = Get-StatusFinal; $Script:Estado.ExitCodeFinal = Get-ExitCodeFinal $Script:Estado.StatusFinal
    $snap = New-SnapshotExecucao
    $con = (@(Get-LinhasRelatorioFinal -Snapshot $snap) | ForEach-Object { $_.Texto }) -join "`n"
    $html = ConvertTo-RelatorioHtml -Snapshot $snap
    Test-TudoT ([ordered]@{ semErro = (-not $erro); acao = $i -and ("$($i.Acao)" -eq 'Já ausente'); semMutacao = ((Get-Mut) -eq 0)
        modulo = $m -and ("$($m.Status)" -eq 'CONCLUÍDO') -and ("$($m.Resultado)" -match 'já ausentes=1') -and ("$($m.Efeito)" -eq 'Nenhum')
        status = ("$($Script:Estado.StatusFinal)" -eq 'SUCESSO') -and ([int]$Script:Estado.ExitCodeFinal -eq 0)
        console = ($con -match '1 já ausente') -and ($con -match 'já ausentes 1'); html = ($html -match 'data-grupo="jaausente"') }) ("ação={0} módulo={1} / {2} status={3}/{4} erro={5}" -f $i.Acao, $m.Status, $m.Resultado, $Script:Estado.StatusFinal, $Script:Estado.ExitCodeFinal, $erro) }
}

# =============================================================================
if (Test-Grupo 'D3') {
Write-Host ''; Write-Host '=== D3 — TEXTO DO MÓDULO DA SELEÇÃO COERENTE COM O DAS POLÍTICAS ===' -ForegroundColor Cyan
Test-Caso -Id 'D3.1' -Tipo Regressao 'Seleção com remoções efetivas: texto do módulo de sempre ("removidos=2; abortados=0; falhas=0; simulados=0"), sem sufixos; a linha da seleção no console não fala em "já ausentes"' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT
    $e = Invoke-SelecaoT -Respostas @('C', 'EXCLUIR 2')
    $m = $Script:ModulosDetalhe[$Script:NomeModuloSelecaoSemBackup]
    $snap = New-SnapshotExecucao
    $lin = @(@(Get-LinhasRelatorioFinal -Snapshot $snap) | ForEach-Object { $_.Texto } | Where-Object { $_ -match 'SEM BACKUP · só o perfil local' })
    Test-TudoT ([ordered]@{ semErro = (-not $e); texto = $m -and ("$($m.Resultado)" -eq 'removidos=2; abortados=0; falhas=0; simulados=0'); console = ($lin.Count -eq 1) -and ($lin[0] -match 'removidos 2') -and ($lin[0] -notmatch 'já ausentes') }) ("módulo={0} | console={1}" -f $m.Resultado, ($lin -join ' / ')) }
}

# =============================================================================
if (Test-Grupo 'D4') {
Write-Host ''; Write-Host '=== D4 — TABELA DE RESULTADO DO CONSOLE: AÇÕES DA 7.10/7.11 COM RÓTULO PRÓPRIO ===' -ForegroundColor Cyan
Test-Caso -Id 'D4.1' -Tipo Reproducao 'Get-TextoEstadoItem: "Já ausente", "Ausente (efeito não confirmado)", "Erro (etapa X)", "Erro (simulação, etapa X)" e "Não removido (...)" têm rótulo PRÓPRIO — nunca "AUTORIZADO" (o estado da avaliação)' {
    $t = { param([string]$A) Get-TextoEstadoItem -Item ([pscustomobject]@{ Acao = $A; Estado = 'Autorizado' }) }
    $ja = & $t 'Já ausente'; $nc = & $t 'Ausente (efeito não confirmado)'; $er = & $t 'Erro (etapa Efeito)'; $es = & $t 'Erro (simulação, etapa Revalidacao)'; $nr = & $t 'Não removido (executor sem resultado tipado)'
    Test-TudoT ([ordered]@{ ja = ($ja.Texto -eq 'JÁ AUSENTE'); naoConf = ($nc.Texto -match 'NÃO CONF') -and ($nc.Nivel -eq 'Atencao'); erro = ($er.Texto -eq 'ERRO') -and ($er.Nivel -eq 'Falha')
        erroSim = ($es.Texto -match 'SIMUL') -and ($es.Texto -ne 'AUTORIZADO'); naoRem = ($nr.Texto -eq 'NÃO REMOVIDO') -and ($nr.Nivel -eq 'Falha') }) ("{0} | {1} | {2} | {3} | {4}" -f $ja.Texto, $nc.Texto, $er.Texto, $es.Texto, $nr.Texto) }
Test-Caso -Id 'D4.2' -Tipo Regressao 'Rótulos de sempre inalterados: Removido, Simulado, Abortado (inclusive na simulação), Falha (...) e os estados sem ação (AUTORIZADO, NÃO AUTORIZADO, BLOQUEADO, INDETERMINADO, PRESERVADO)' {
    $t = { param([string]$A, [string]$E = 'Autorizado') (Get-TextoEstadoItem -Item ([pscustomobject]@{ Acao = $A; Estado = $E })).Texto }
    Test-TudoT ([ordered]@{ rem = ((& $t 'Removido') -eq 'REMOVIDO'); sim = ((& $t 'Simulado') -eq 'SIMULADO'); abo = ((& $t 'Abortado na revalidação') -eq 'ABORTADO'); aboSim = ((& $t 'Abortado (simulação)') -eq 'ABORTADO')
        fal = ((& $t 'Falha (remoção parcial ou não realizada)') -eq 'FALHA'); aut = ((& $t 'nenhuma') -eq 'AUTORIZADO'); semAcao = ((& $t '' 'Bloqueado') -eq 'BLOQUEADO')
        indet = ((& $t 'nenhuma' 'Indeterminado') -eq 'INDETERMINADO'); pres = ((& $t 'nenhuma' 'Preservado') -eq 'PRESERVADO'); naoAut = ((& $t 'nenhuma' 'NaoAutorizado') -eq 'NÃO AUTORIZADO') }) }
Test-Caso -Id 'D4.3' -Tipo Reproducao 'Tabela renderizada a 80 colunas: o alvo com "Erro (etapa Efeito)" mostra ERRO (não AUTORIZADO), o "Já ausente" mostra JÁ AUSENTE e nenhuma linha passa da largura' {
    $mk = { param([string]$Nome, [string]$Sid, [string]$Acao) [pscustomobject]@{ Nome = $Nome; SID = $Sid; Estado = 'Autorizado'; Regra = 'AD9Meses'; Backup = 'Nenhum'; EstadoAD = 'InativoConfirmado'; UltimoLogonADUtc = '2025-01-01T00:00:00Z'
        UltimoUsoLocalUtc = '2025-01-01T00:00:00Z'; Motivos = @(); Explicacao = 'x'; Acao = $Acao; BackupResultado = 'SEM BACKUP' } }
    $l = New-Object System.Collections.ArrayList
    Add-LinhasTabelaPerfis -Destino $l -Itens @((& $mk 'maria' $SID_A 'Erro (etapa Efeito)'), (& $mk 'joao' $SID_B 'Já ausente'), (& $mk 'ana' $SID_C 'Ausente (efeito não confirmado)')) -Largura 80
    $txt = @($l | ForEach-Object { (Get-TextosSegmentos $_) -join '' })
    $lm = @($txt | Where-Object { $_ -match '\bmaria\b' }) | Select-Object -First 1; $lj = @($txt | Where-Object { $_ -match '\bjoao\b' }) | Select-Object -First 1
    $la = @($txt | Where-Object { $_ -match '\bana\b' }) | Select-Object -First 1
    $larg = @($l | Where-Object { (Get-LarguraLinhaObj $_) -gt 80 }).Count
    Test-TudoT ([ordered]@{ erro = $lm -and ($lm -match 'ERRO') -and ($lm -notmatch 'AUTORIZADO'); ja = $lj -and ($lj -match 'JÁ AUSENTE'); naoConf = $la -and ($la -match 'NÃO CONF') -and ($la -notmatch 'AUTORIZADO'); largura = ($larg -eq 0) }) ("maria: {0} | joao: {1} | ana: {2} | largas: {3}" -f $lm, $lj, $la, $larg) }
}

# =============================================================================
if (Test-Grupo 'D5') {
Write-Host ''; Write-Host '=== D5 — A RETENÇÃO ALCANÇA O RELATÓRIO HTML DA PRÓPRIA FERRAMENTA ===' -ForegroundColor Cyan
function New-PastaRetencaoT {
    Reset-Cenario
    $d = Join-Path $Script:H.TmpBase ('ret-' + [guid]::NewGuid().ToString('N').Substring(0, 6)); [void][IO.Directory]::CreateDirectory($d)
    $velho = (Get-Date).AddDays(-999); $novo = (Get-Date).AddHours(-1)
    $arqs = [ordered]@{ HtmlVelho = 'Manutencao_Windows_RUNVELHO0001.html'; LogVelho = 'Manutencao_Windows_2000-01-01_000000_RUNVELHO0001.log'; JsonVelho = 'Manutencao_Windows_RUNVELHO0001.json'
                        TmpVelho = 'Manutencao_Windows_RUNVELHO0002.html.tmp'; JsonTmpVelho = 'Manutencao_Windows_RUNVELHO0003.json.tmp'; HtmlNovo = 'Manutencao_Windows_RUNNOVO00001.html'
                        Terceiro = 'relatorio_da_empresa.html'; TerceiroPrefixo = 'outro_Manutencao_Windows_X.html'; TerceiroExt = 'Manutencao_Windows_RUNVELHO0004.htm' }
    $h = [ordered]@{}
    foreach ($k in $arqs.Keys) { $p = Join-Path $d $arqs[$k]; [IO.File]::WriteAllText($p, 'x'); [IO.File]::SetLastWriteTime($p, $(if ($k -eq 'HtmlNovo') { $novo } else { $velho })); $h[$k] = $p }
    return [pscustomobject]@{ Pasta = $d; Arquivos = $h } }
Test-Caso -Id 'D5.1' -Tipo Reproducao 'Execução real: relatório HTML ANTIGO da ferramenta (Manutencao_Windows_<RunId>.html) e sobras .tmp de publicação antiga entram na retenção como o log e o JSON (antes ficavam para sempre na pasta de log)' {
    $f = New-PastaRetencaoT; $Script:Estado.Simulacao = $false; $Script:Estado.ModoEfetivo = 'Interativo'
    Invoke-RetencaoLogs -Pasta $f.Pasta -Dias 30
    $existe = { param($k) [IO.File]::Exists($f.Arquivos[$k]) }
    Test-TudoT ([ordered]@{ html = -not (& $existe 'HtmlVelho'); tmpHtml = -not (& $existe 'TmpVelho'); tmpJson = -not (& $existe 'JsonTmpVelho') }) }
Test-Caso -Id 'D5.2' -Tipo Regressao 'Retenção de sempre: log e JSON antigos removidos; HTML RECENTE e arquivos de terceiros (outro nome, outro prefixo, outra extensão) preservados; Simulação e Auditoria não apagam nada' {
    $f = New-PastaRetencaoT; $Script:Estado.Simulacao = $false; $Script:Estado.ModoEfetivo = 'Interativo'
    Invoke-RetencaoLogs -Pasta $f.Pasta -Dias 30
    $existe = { param($k) [IO.File]::Exists($f.Arquivos[$k]) }
    $res = [ordered]@{ log = -not (& $existe 'LogVelho'); json = -not (& $existe 'JsonVelho'); recente = (& $existe 'HtmlNovo'); terceiros = (& $existe 'Terceiro') -and (& $existe 'TerceiroPrefixo') -and (& $existe 'TerceiroExt') }
    $g = New-PastaRetencaoT; $Script:Estado.Simulacao = $true; Invoke-RetencaoLogs -Pasta $g.Pasta -Dias 30
    $res.simulacao = (@($g.Arquivos.Values | Where-Object { -not [IO.File]::Exists($_) }).Count -eq 0)
    $h = New-PastaRetencaoT; $Script:Estado.Simulacao = $false; $Script:Estado.ModoEfetivo = 'Auditoria'; Invoke-RetencaoLogs -Pasta $h.Pasta -Dias 30
    $res.auditoria = (@($h.Arquivos.Values | Where-Object { -not [IO.File]::Exists($_) }).Count -eq 0)
    $Script:Estado.ModoEfetivo = 'Interativo'
    Test-TudoT $res }
}

# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.11.0 (429 FUNÇÕES, ASSINATURAS, CONSTANTES E ESTRUTURA) ===' -ForegroundColor Cyan
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
$Script:ImpressaoT = $null
$arqImp = Join-Path $raizTestes 'impressao-funcoes-v7.11.0.json'
if ([IO.File]::Exists($arqImp)) { $Script:ImpressaoT = [IO.File]::ReadAllText($arqImp) | ConvertFrom-Json }
function Get-AstFuncoesT { $ast = Get-AstCodigo -Caminho $ScriptPath; @($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) }
function Get-TextosFuncoesT { $h = @{}; foreach ($f in (Get-AstFuncoesT)) { $h[$f.Name] = $f.Extent.Text }; return $h }
function Get-AssinaturasT { $h = @{}; foreach ($f in (Get-AstFuncoesT)) { $ps = if ($f.Body.ParamBlock) { @($f.Body.ParamBlock.Parameters) } else { @($f.Parameters) }; $h[$f.Name] = Get-HashTextoT ((@($ps | ForEach-Object { $_.Extent.Text -replace '\s+', ' ' })) -join ' | ') }; return $h }
function Get-TextosAtribuicoesT {
    $h = [ordered]@{}
    foreach ($arq in (Get-ArquivosFuncoesModulo -Caminho $ScriptPath)) {
        $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseFile($arq, [ref]$tk, [ref]$er)
        foreach ($s in $a.EndBlock.Statements) { if ($s -isnot [System.Management.Automation.Language.AssignmentStatementAst]) { continue }; $k = $s.Left.Extent.Text; if ($h.Contains($k)) { $h[$k] += "`n" + $s.Extent.Text } else { $h[$k] = $s.Extent.Text } } }
    return $h }
$Script:DeclT = if ($Script:AlteracoesDeclaradasPorVersao.Contains('7.11.1')) { $Script:AlteracoesDeclaradasPorVersao['7.11.1'] } else { [ordered]@{} }
$Script:PostT = Get-AlteracoesPosteriores -Versao '7.11.1'
Test-Caso -Id 'V1' -Tipo Contrato 'As 429 funções da 7.11.0 existem (inclusive a ANINHADA New-DefNavegador e Confirm-PoliticaInativosAD); nenhuma removida ou renomeada' {
    if (-not $Script:ImpressaoT) { return $false }
    $atual = Get-TextosFuncoesT; $faltam = @($Script:ImpressaoT.Funcoes.PSObject.Properties.Name | Where-Object { -not $atual.ContainsKey($_) })
    $aninhada = @(Get-AstFuncoesT | Where-Object { $_.Name -eq 'New-DefNavegador' } | Where-Object { $p = $_.Parent; $ok = $false; while ($p) { if ($p -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $ok = $true; break }; $p = $p.Parent }; $ok }).Count
    if ($faltam.Count) { Write-Host ('      faltam: {0}' -f ($faltam -join ',')) -ForegroundColor Yellow }
    ([int]$Script:ImpressaoT.Total -eq 429) -and ($faltam.Count -eq 0) -and ($aninhada -ge 1) -and $atual.ContainsKey('Confirm-PoliticaInativosAD') }
Test-Caso -Id 'V2' -Tipo Contrato 'Funções da 7.11.0 alteradas = EXATAMENTE as declaradas para a 7.11.1 (e as de versões posteriores), cada uma com motivo; assinaturas alteradas só entre as declaradas' {
    if (-not $Script:ImpressaoT -or $Script:DeclT.Count -eq 0) { return $false }
    $atual = Get-TextosFuncoesT; $assin = Get-AssinaturasT; $mudaram = @(); $assinMud = @()
    foreach ($p in $Script:ImpressaoT.Funcoes.PSObject.Properties) { if ($atual.ContainsKey($p.Name) -and (Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name } }
    foreach ($p in $Script:ImpressaoT.Assinaturas.PSObject.Properties) { if ($assin.ContainsKey($p.Name) -and $assin[$p.Name] -ne $p.Value) { $assinMud += $p.Name } }
    $naoDecl = @($mudaram | Where-Object { -not $Script:DeclT.Contains($_) -and -not $Script:PostT.Contains($_) }); $semMud = @($Script:DeclT.Keys | Where-Object { $mudaram -notcontains $_ })
    $semMotivo = @($Script:DeclT.Keys | Where-Object { -not "$($Script:DeclT[$_])".Trim() }); $assinNaoDecl = @($assinMud | Where-Object { -not $Script:DeclT.Contains($_) -and -not $Script:PostT.Contains($_) })
    if ($naoDecl.Count -or $semMud.Count -or $semMotivo.Count -or $assinNaoDecl.Count) { Write-Host ('      sem declaração: {0} | declaradas sem mudança: {1} | sem motivo: {2} | assinatura sem declaração: {3}' -f ($naoDecl -join ','), ($semMud -join ','), ($semMotivo -join ','), ($assinNaoDecl -join ',')) -ForegroundColor Yellow }
    ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) -and ($semMotivo.Count -eq 0) -and ($assinNaoDecl.Count -eq 0) }
Test-Caso -Id 'V3' -Tipo Contrato 'Nenhuma função nova nem removida na 7.11.1 (as correções ficam nas funções existentes; uma nova exigiria declaração — aceitas só as declaradas por versões posteriores)' {
    if (-not $Script:ImpressaoT) { return $false }
    $antigas = @($Script:ImpressaoT.Funcoes.PSObject.Properties.Name); $atuais = @((Get-TextosFuncoesT).Keys)
    $decl = if ($Script:FuncoesNovasPorVersao.Contains('7.11.1')) { $Script:FuncoesNovasPorVersao['7.11.1'] } else { [ordered]@{} }
    $novasPost = Get-FuncoesNovasPosteriores -Versao '7.11.1'
    $novas = @($atuais | Where-Object { $antigas -notcontains $_ }); $removidas = @($antigas | Where-Object { $atuais -notcontains $_ })
    $naoDecl = @($novas | Where-Object { -not $decl.Contains($_) -and -not $novasPost.Contains($_) }); $declInex = @($decl.Keys | Where-Object { $novas -notcontains $_ })
    if ($naoDecl.Count -or $declInex.Count -or $removidas.Count) { Write-Host ('      novas sem declaração: {0} | declaradas inexistentes: {1} | removidas: {2}' -f ($naoDecl -join ','), ($declInex -join ','), ($removidas -join ',')) -ForegroundColor Yellow }
    ($naoDecl.Count -eq 0) -and ($declInex.Count -eq 0) -and ($removidas.Count -eq 0) }
Test-Caso -Id 'V4' -Tipo Contrato 'Constantes do módulo: alteradas e novas exatamente as declaradas para a 7.11.1 (só a versão; e as das versões posteriores); nenhuma removida' {
    if (-not $Script:ImpressaoT -or -not $Script:AtribuicoesPorVersao.Contains('7.11.1')) { return $false }
    $decl = $Script:AtribuicoesPorVersao['7.11.1']; $post = Get-AtribuicoesPosteriores -Versao '7.11.1'
    $atual = Get-TextosAtribuicoesT; $faltam = @(); $mudaram = @()
    foreach ($p in $Script:ImpressaoT.Atribuicoes.PSObject.Properties) { if (-not $atual.Contains($p.Name)) { $faltam += $p.Name } elseif ((Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name } }
    $doBundle = @('$Script:ModuloEmpacotado', '$Script:ArquivosEmpacotados')
    $novas = @($atual.Keys | Where-Object { -not $Script:ImpressaoT.Atribuicoes.PSObject.Properties[$_] -and $doBundle -notcontains $_ })
    $tocadas = @($mudaram + $novas)
    $naoDecl = @($tocadas | Where-Object { -not $decl.Contains($_) -and -not $post.Contains($_) }); $semMud = @($decl.Keys | Where-Object { $tocadas -notcontains $_ })
    if ($faltam.Count -or $naoDecl.Count -or $semMud.Count) { Write-Host ('      faltam: {0} | sem declaração: {1} | declaradas sem mudança: {2}' -f ($faltam -join ','), ($naoDecl -join ','), ($semMud -join ',')) -ForegroundColor Yellow }
    ($faltam.Count -eq 0) -and ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) }
Test-Caso -Id 'V5' -Tipo Contrato 'Estrutura: os mesmos 39 arquivos da 7.11.0 na mesma ordem de carga; nenhuma parte dividida passa de 600 linhas (7.3.6+: 43 arquivos — os 39 na mesma ordem e, no fim, 25-Rede, 25b-Rede-Acoes-Tela, 26-Impressao e 26b-Impressao-Acoes; o teto de 600 linhas vale também para as quatro)' {
    $psm = [IO.File]::ReadAllText($Script:Psm1T)
    $ordem = if ([IO.Directory]::Exists((Join-Path (Split-Path $Script:Psm1T) 'Privado'))) {
        $bloco = [regex]::Match($psm, '(?s)\$Script:ArquivosModulo\s*=\s*@\((.*?)\)').Groups[1].Value; @([regex]::Matches($bloco, "'([^']+\.ps1)'") | ForEach-Object { $_.Groups[1].Value }) }
        else { @([regex]::Matches($psm, '(?m)^#region (\S+\.ps1) sha256=[0-9A-F]{64}\r?$') | ForEach-Object { $_.Groups[1].Value }) }
    # 7.3.6+: as partes que os releases seguintes acrescentaram (Get-AcrescimosContrato, do Harness) vêm no FIM, na ordem de carga
    # declarada (25-Rede, 25b-Rede-Acoes-Tela, 26-Impressao, 26b-Impressao-Acoes); antes da 7.3.6 nada é acrescentado (os 39 de sempre)
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath; $ordemEsperadaT = @(@($Script:ArquivosModulo7110T) + @($acrT.Partes))
    $igual = (($ordem -join '|') -eq ($ordemEsperadaT -join '|'))
    $partes = @('02-Configuracao.ps1', '02b-Configuracao-Carga.ps1', '02c-Configuracao-Coerencia.ps1', '10-Selecao-Usuarios.ps1', '10d-Backup-Perfil.ps1', '10e-Executor-Exclusao.ps1', '10f-Atalhos-Perfis.ps1',
                '10g-Executor-Etapas.ps1', '10h-Resultado-Exclusao.ps1', '14-Tela-Primitivas.ps1', '14b-Tela-Modelos.ps1', '14c-Tela-Renderizadores.ps1', '14d-Tela-Console.ps1', '14e-Menus.ps1',
                '14f-Tela-Configuracoes.ps1', '14g-Tela-Detalhes.ps1', '20-Snapshot-Relatorio.ps1', '20b-Relatorio-Renderizadores.ps1', '21-Presenca-AD.ps1', '22-Inventario-Perfis.ps1') + @($acrT.Partes)   # 7.3.6+: o teto vale também para as partes novas (nenhuma antes da 7.3.6)
    $grandes = @(foreach ($a in (Get-ArquivosFuncoesModulo -Caminho $ScriptPath)) { $n = [IO.Path]::GetFileName($a); if ($partes -contains $n -and @([IO.File]::ReadAllLines($a)).Count -gt 600) { $n } })
    if (-not $igual -or $grandes.Count) { Write-Host ('      ordem igual: {0} ({1} arquivos; esperados {3}) | grandes: {2}' -f $igual, $ordem.Count, ($grandes -join ','), $ordemEsperadaT.Count) -ForegroundColor Yellow }
    $igual -and ($grandes.Count -eq 0) }
Test-Caso -Id 'V6' -Tipo Contrato 'Inventário público: 9 exportações, 14 parâmetros, 21 tarefas, 11 códigos de saída, 67 chaves, opções 0–14 e Confirm-PoliticaInativosAD com a assinatura da 7.11.0 (7.3.6+: 71 chaves — as 67 e, pelo nome, as quatro da Rede e Impressão — e opções 0–16)' {
    $m = Get-ManifestoT; if (-not $m) { return $false }
    $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$tk, [ref]$er)
    $params = @($a.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
    $menu = Get-ModeloMenuAtual; $nums = @(@($menu.Grupos) | ForEach-Object { @($_.Itens) } | ForEach-Object { [int]"$($_.Numero)" } | Sort-Object -Unique)
    # 7.3.6+: o contrato cresce pelo que os releases seguintes acrescentaram (Get-AcrescimosContrato e Get-OpcoesMenuContrato, do
    # Harness): as chaves novas pelo NOME e as opções exatas; antes da 7.3.6 nada é acrescentado (67 chaves, opções 0–14)
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath; $opcoesT = @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath)
    $chavesOkT = ($Script:Schema.Count -eq (67 + @($acrT.Chaves).Count)) -and (@(@($acrT.Chaves) | Where-Object { -not $Script:Schema.Contains($_) }).Count -eq 0)
    $assin = (Get-AssinaturasT)['Confirm-PoliticaInativosAD']
    Test-TudoT ([ordered]@{ exportacoes = (@($m.FunctionsToExport).Count -eq 9); parametros = ($params.Count -eq 14); tarefas = (@(Get-TarefasValidas).Count -eq 21); codigos = (@($Script:ExitCode.Keys).Count -eq 11)
        chaves = $chavesOkT; opcoes = (($nums -join ',') -eq ($opcoesT -join ',')); confirm = $Script:ImpressaoT -and ($assin -eq $Script:ImpressaoT.Assinaturas.'Confirm-PoliticaInativosAD') }) ("tarefas {0} códigos {1} opções {2}" -f @(Get-TarefasValidas).Count, @($Script:ExitCode.Keys).Count, ($nums -join ',')) }
}

# =============================================================================
if (Test-Grupo 'A') {
Write-Host ''; Write-Host '=== A — RELEASE 7.11.1 ===' -ForegroundColor Cyan
Test-Caso -Id 'A1' -Tipo Contrato 'Versão do pacote (7.11.1 ou posterior) COERENTE em todas as fontes: $Script:Versao, manifesto (ModuleVersion; ReleaseNotes -> CHANGELOG da versão, existente), .bat, .ps1 (.NOTES), config.json (_esquema) e config.schema.json; CHANGELOG-v7.11.1.md continua no pacote' {
    $m = Get-ManifestoT; if (-not $m) { return $false }
    $v = "$Script:Versao"; $ve = [regex]::Escape($v); $vOk = $false; try { $vOk = (Test-VersaoLinhagem -Versao $v -Minima '7.11.1' -Raiz (Split-Path -Parent $ScriptPath)) } catch { }
    $bat = Join-Path $Script:RaizPacoteT 'Manutencao-Windows.bat'; $cfg = Join-Path $Script:RaizPacoteT 'Config\config.json'; $sch = Join-Path $Script:RaizPacoteT 'Config\config.schema.json'
    $notas = [regex]::Match([IO.File]::ReadAllText($ScriptPath), '(?s)\.NOTES(.*?)#>').Groups[1].Value
    Test-TudoT ([ordered]@{
        script = $vOk; manifesto = ("$($m.ModuleVersion)" -eq $v)
        notas = ("$($m.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT ('CHANGELOG-v{0}.md' -f $v))) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.11.1.md'))
        bat = [IO.File]::Exists($bat) -and ([regex]::Matches([IO.File]::ReadAllText($bat), ('v{0}' -f $ve)).Count -ge 2)
        ps1 = ($notas -match ('Versão \.+: {0}' -f $ve)); config = [IO.File]::Exists($cfg) -and ("$(([IO.File]::ReadAllText($cfg) | ConvertFrom-Json)._esquema)" -match ('v{0}' -f $ve))
        schema = [IO.File]::Exists($sch) -and ("$(([IO.File]::ReadAllText($sch) | ConvertFrom-Json).'$id')" -eq ('manutencao-windows/{0}/config.schema.json' -f $v)) }) }
Test-Caso -Id 'A2' -Tipo Contrato 'Contrato público inalterado desde a 7.11.0 (Compare-Contrato -FalharEmQuebra, só por AST, quando a 7.11.0 está ao lado)' {
    $base = Join-Path (Split-Path $Script:RaizPacoteT) 'Manutencao-Windows-v7.11.0\Manutencao-Windows.ps1'
    $cmp = Join-Path $Script:RaizPacoteT 'Tools\Compare-Contrato.ps1'
    if (-not ([IO.File]::Exists($base) -and [IO.File]::Exists($cmp))) { if ($Detalhado) { Write-Host '      (7.11.0 fora do pacote: V6 confere as contagens)' -ForegroundColor Gray }; return [IO.File]::Exists($cmp) }
    $null = & $cmp -Base $base -Novo $ScriptPath -FalharEmQuebra *> $null
    if ($LASTEXITCODE -ne 0) { Write-Host ('      Compare-Contrato: código {0}' -f $LASTEXITCODE) -ForegroundColor Yellow }
    $LASTEXITCODE -eq 0 }
Test-Caso -Id 'A3' -Tipo Contrato 'CHANGELOG-v7.11.1: D1–D5 com causa, correção e evidência; mapa de funções; testes antigos alterados; resultados; controle negativo; medições; pacote; decisões; NÃO TESTADO; base 7.11.0 identificada (ZIP e código)' {
    $p = Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.11.1.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p)
    Test-TudoT ([ordered]@{
        d = (@('D1', 'D2', 'D3', 'D4', 'D5') | Where-Object { $t -notmatch ('(?m)^### {0}\b' -f $_) }).Count -eq 0
        secoes = (@('Mapa de funções', 'Testes antigos alterados', 'Resultados', 'Controle negativo', 'Medições', 'Pacote', 'Decisões', 'NÃO TESTADO') | Where-Object { $t -notmatch ('(?m)^## \d+\. {0}' -f [regex]::Escape($_)) }).Count -eq 0
        base = ($t -match $Script:ZipV7110T.Substring(0, 12)) -and ($t -match $Script:CodigoV7110T.Substring(0, 12)) }) }
Test-Caso -Id 'A4' -Tipo Contrato 'README: título com a versão do pacote (7.11.1 ou posterior), estrutura atual no topo e seção 0.7111 (antes da 0.7110) com as cinco correções' {
    $p = Join-Path $Script:RaizPacoteT 'README.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p); $sec = [regex]::Match($t, '(?ms)^## 0\.7111 .*?(?=^## 0\.7110 )').Value
    $tit = [regex]::Match($t, '(?m)^# Manutenção Windows Unificada — v([0-9.]+)\r?$').Groups[1].Value; $vOk = $false; try { $vOk = (Test-VersaoLinhagem -Versao $tit -Minima '7.11.1' -Raiz (Split-Path -Parent $ScriptPath)) } catch { }
    Test-TudoT ([ordered]@{ titulo = $vOk -and ($tit -eq "$Script:Versao"); estrutura = ($t -match ('(?m)^## Estrutura atual \({0}\) e índice' -f [regex]::Escape("$Script:Versao")))
        secao = [bool]$sec; d1 = ($sec -match 'LastUseTime'); d2 = ($sec -match 'Já ausente'); d4 = ($sec -match 'console'); d5 = ($sec -match 'HTML') -and ($sec -match 'reten') }) ("título {0}" -f $tit) }
Test-Caso -Id 'A5' -Tipo Contrato 'TESTES-MANUAIS: roteiro de laboratório da 7.11.1 (perfil sem LastUseTime, perfil removido por outro processo, retenção do HTML, tabela de resultado) com critérios e NÃO TESTADO' {
    $p = Join-Path $raizTestes 'TESTES-MANUAIS.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p); $sec = [regex]::Match($t, '(?ms)^## .*7\.11\.1.*?(?=^## |\z)').Value
    Test-TudoT ([ordered]@{ secao = [bool]$sec; uso = ($sec -match 'LastUseTime'); sumiu = ($sec -match 'outro processo'); retencao = ($sec -match 'reten') -and ($sec -match 'HTML'); tabela = ($sec -match 'JÁ AUSENTE'); criterio = ($sec -match 'Critério'); naoTestado = ($sec -match 'NÃO TESTADO') }) }
Test-Caso -Id 'A6' -Tipo Contrato 'Gate: a suíte 7111 está na lista ÚNICA do gate (Test-RelatorioSuite)' {
    ([IO.File]::ReadAllText((Join-Path $Script:RaizPacoteT 'Tools\Test-RelatorioSuite.ps1')) -match "'Invoke-TestesRevisao7111' = 'Revisao7111'") }
Test-Caso -Id 'A7' -Tipo Contrato 'Inventário de pontos de mutação revisado para a 7.11.1 ou posterior (Tools\pontos-de-mutacao.json); a guarda da retenção de logs cita o HTML' {
    $p = Join-Path $Script:RaizPacoteT 'Tools\pontos-de-mutacao.json'; if (-not [IO.File]::Exists($p)) { return $false }
    $j = [IO.File]::ReadAllText($p) | ConvertFrom-Json; $vOk = $false; try { $vOk = (Test-VersaoLinhagem -Versao "$($j.Versao)" -Minima '7.11.1' -Raiz (Split-Path -Parent $ScriptPath)) } catch { }
    $ret = @(@($j.Pontos) | Where-Object { "$($_.Funcao)" -eq 'Invoke-RetencaoLogs' }) | Select-Object -First 1
    Test-TudoT ([ordered]@{ versao = $vOk; guarda = $ret -and ("$($ret.Guarda)" -match 'html') }) ("versão {0}" -f $j.Versao) }
}

# =============================================================================
# os dublês da fixtura saem ANTES do relatório (Get-FileHash do 5.1 chama Test-Path -PathType Container)
Reset-TodosMocks
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
