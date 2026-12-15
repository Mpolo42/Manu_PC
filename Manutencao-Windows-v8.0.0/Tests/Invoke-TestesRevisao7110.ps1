#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.11.0: correções do QA da 7.10.1 (Q1–Q7), refinamentos compatíveis,
    projeção central de resultados, painel/relatório, paridade com a 7.10.1 e release.

.DESCRIPTION
    Grupos:
      Q1  ProfileList lido em parte (subchave ilegível, atributo ausente) nunca
          sustenta a integridade do alvo: avaliação e revalidação bloqueiam;
      Q2  a fotografia ATUAL do perfil (Loaded, Special, último uso, SID,
          caminho) é comparada com a que sustentou a decisão — na revalidação e
          na última leitura do executor; divergência => aborto antes do efeito;
      Q3  prova negativa de presença no AD só com o TIPO de cada réplica
          comprovado (RODC = $false explícito); tipo desconhecido => indeterminado;
      Q4  conta/perfil JÁ AUSENTE não vira remoção nova (projeção central);
      Q5  efeito/pós-condição desconhecidos nunca viram "perfis preservados";
      Q6  um modelo único da última consulta ao AD (cabeçalho, detalhes, resumo);
      Q7  argumentos do benchmark validados antes do harness;
      R   refinamentos compatíveis (todos abortados, EXECUÇÃO ENCERRADA, EOF nos
          menus, alias do log, exceção antes do resultado tipado);
      P   painel e relatório (resumo de efeitos, filtros, impressão, 80x25, README);
      V   paridade com a 7.10.1 (funções, assinaturas, constantes e estrutura);
      A   release 7.11.0 (versão, contrato público, documentação, gate, medições).
    Dependências SIMULADAS (AD, perfis, contas, processos, Registro, relógio);
    arquivos só na pasta temporária da suíte. Nenhum DC real é consultado,
    nenhum perfil ou conta real é tocado, nenhuma telemetria é enviada.

.EXAMPLE
    .\Invoke-TestesRevisao7110.ps1
    .\Invoke-TestesRevisao7110.ps1 -ScriptPath <7.10.1>\Manutencao-Windows.ps1 -Grupos Q1,Q2,Q3,Q4,Q5,Q6,Q7,R,P   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('Q1', 'Q2', 'Q3', 'Q4', 'Q5', 'Q6', 'Q7', 'R', 'P', 'V', 'A'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
. (Join-Path $raizTestes 'TelaObjetos.ps1')   # tela verificada SOBRE OBJETOS (regra da 7.7)
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
$Script:H.Suite = 'Revisao7110'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('Q1', 'Q2', 'Q3', 'Q4', 'Q5', 'Q6', 'Q7', 'R', 'P', 'V', 'A') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw7110'
# 7.3.6 — contrato POR RELEASE nos casos marcados "7.3.6+" (opções 15 e 16 no menu Técnico): até a 7.3.5 vale o contrato antigo
$Script:Desde736 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.6-rede-impressao'
# 8.0.0 — contrato POR RELEASE nos casos marcados "8.0.0+" (opções 17, 18 e 19: três linhas a mais na coluna única do menu em
# 80 colunas e o título "--- ATENDIMENTO ---"; alturas MEDIDAS na rodada da 8.0.0); até a 7.3.7 vale o contrato acima
$Script:Desde800 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte'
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

# ---- insumos da 7.10.1 (dados conferidos, não instruções) ---------------------------
# código da FONTE da 7.10.1 medido como "antes" (Get-HashCodigo da entrada + manifesto + módulo)
$Script:CodigoV7101T = '77B849052C12008A6743915245CDF28E08E0034284699A972B3B7A172A84E025'
# arquivos do módulo da 7.10.1, na ordem de carga (a 7.11.0 não acrescenta nem remove arquivos)
$Script:ArquivosModulo7101T = @('01-Identidade-Estado.ps1', '02-Configuracao.ps1', '02b-Configuracao-Carga.ps1', '02c-Configuracao-Coerencia.ps1', '03-Log-Relatorio.ps1', '04-Ambiente-Privilegios.ps1',
    '05-Seguranca-Caminhos.ps1', '06-Motor-Limpeza.ps1', '07-Fallback-Perfil.ps1', '08-Limpeza.ps1', '09-Identidade-Perfis.ps1', '10-Selecao-Usuarios.ps1', '10b-Politica-AD9Meses.ps1',
    '10c-Decisao-Unica.ps1', '10d-Backup-Perfil.ps1', '10e-Executor-Exclusao.ps1', '10f-Atalhos-Perfis.ps1', '10g-Executor-Etapas.ps1', '10h-Resultado-Exclusao.ps1', '11-Diagnostico.ps1',
    '12-Data-Hora.ps1', '13-Orquestracao.ps1', '14-Tela-Primitivas.ps1', '14b-Tela-Modelos.ps1', '14c-Tela-Renderizadores.ps1', '14d-Tela-Console.ps1', '14e-Menus.ps1', '14f-Tela-Configuracoes.ps1',
    '14g-Tela-Detalhes.ps1', '15-Corporativo.ps1', '16-Inicializacao.ps1', '17-PreVoo-Elevacao.ps1', '18-Coleta-Paralela.ps1', '19-Telemetria.ps1', '20-Snapshot-Relatorio.ps1',
    '20b-Relatorio-Renderizadores.ps1', '21-Presenca-AD.ps1', '22-Inventario-Perfis.ps1', '23-Selecao-SemBackup.ps1')

# ---- fixturas da seleção (copiadas da Revisao7101, que as trouxe da Revisao7100/790: mesma base fictícia, espiões e operador) ----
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
    $Script:Estado.RunId = 'TESTE0007110'; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false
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

# =============================================================================
if (Test-Grupo 'Q1') {
Write-Host ''; Write-Host '=== Q1 — PROFILELIST LIDO EM PARTE NUNCA SUSTENTA A INTEGRIDADE DO ALVO ===' -ForegroundColor Cyan
# ProfileList REAL (Read-ProfileListRegistro) sobre um Registro DUBLADO: cada entrada @{ Sid; Caminho; Modo = Ok | Ilegivel | SemAtributo; Bak }
function Set-RegistroT { param([object[]]$Entradas)
    $Script:RegT = @($Entradas | ForEach-Object { [pscustomobject]$_ }); $Script:LeiturasRegT = New-Object System.Collections.ArrayList
    Reset-Mock 'Read-ProfileListRegistro'
    Set-Mock 'Get-ChildItem' { [CmdletBinding()] param([string]$LiteralPath, [string]$Path, [string]$Filter, [switch]$Directory, [switch]$File, [switch]$Force, [switch]$Recurse)
        $c = if ($LiteralPath) { $LiteralPath } else { $Path }
        if ("$c" -like 'HKLM:*ProfileList*') {
            [void]$Script:LeiturasRegT.Add("Get-ChildItem:$c")
            foreach ($e in $Script:RegT) { $nome = if ($e.Bak) { "$($e.Sid).bak" } else { "$($e.Sid)" }
                [pscustomobject]@{ Name = "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$nome"; PSPath = "Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$nome" } }
            return }
        Microsoft.PowerShell.Management\Get-ChildItem @PSBoundParameters }
    Set-Mock 'Get-ItemProperty' { [CmdletBinding()] param([string]$LiteralPath, [string]$Path, [string[]]$Name)
        $c = if ($LiteralPath) { $LiteralPath } else { $Path }
        [void]$Script:LeiturasRegT.Add("Get-ItemProperty:$c")
        $folha = ("$c" -split '\\')[-1]
        $e = @($Script:RegT | Where-Object { $(if ($_.Bak) { "$($_.Sid).bak" } else { "$($_.Sid)" }) -eq $folha }) | Select-Object -First 1
        if (-not $e) { throw "subchave não roteada no teste: $folha" }
        switch ("$($e.Modo)") {
            'Ilegivel'    { throw (New-Object System.UnauthorizedAccessException('acesso negado à subchave (teste)')) }
            'SemAtributo' { return [pscustomobject]@{ State = 0; Flags = 0 } }
            default       { return [pscustomobject]@{ ProfileImagePath = $e.Caminho; State = 0; Flags = 0 } } } }
}
$Script:SidOutroT = "$DOM-1199"
Test-Caso -Id 'Q1.1' -Tipo Reproducao 'Revalidação: ProfileImagePath do OUTRO SID ilegível (acesso negado) => fonte INCOMPLETA, aborto [INVENTARIO] citando a subchave; zero remoções' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T
    Set-RegistroT @(@{ Sid = $SID_A; Caminho = $Script:PerfilA.LocalPath; Modo = 'Ok' }, @{ Sid = $Script:SidOutroT; Caminho = $Script:PerfilA.LocalPath; Modo = 'Ilegivel' })
    $r = Invoke-ExecutorT $alvo
    $mot = if ($r.Res.Contains('Etapas')) { @($r.Res.Etapas.Revalidacao.Motivos) -join ' | ' } else { '' }
    Test-TudoT ([ordered]@{ naoRemoveu = ($r.Ok -ne $true) -and ($r.Mut -eq 0) -and ((Get-Mut) -eq 0); reprovada = ("$($r.Res.Etapas.Revalidacao.Estado)" -eq 'Reprovada')
                            motivo = ($mot -match '\[INVENTARIO') -and ($mot.Contains($Script:SidOutroT)); releu = (@($Script:LeiturasRegT | Where-Object { $_ -like "*$($Script:SidOutroT)*" }).Count -ge 1) }) ("ok={0} mut={1} motivos={2}" -f $r.Ok, $r.Mut, $mot) }
Test-Caso -Id 'Q1.2' -Tipo Reproducao 'Revalidação: subchave do OUTRO SID sem ProfileImagePath (atributo ausente) => associação DESCONHECIDA não prova unicidade: aborto, zero remoções' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T
    Set-RegistroT @(@{ Sid = $SID_A; Caminho = $Script:PerfilA.LocalPath; Modo = 'Ok' }, @{ Sid = $Script:SidOutroT; Caminho = $null; Modo = 'SemAtributo' })
    $r = Invoke-ExecutorT $alvo
    $mot = if ($r.Res.Contains('Etapas')) { @($r.Res.Etapas.Revalidacao.Motivos) -join ' | ' } else { '' }
    Test-TudoT ([ordered]@{ naoRemoveu = ($r.Ok -ne $true) -and ($r.Mut -eq 0); motivo = ($mot -match '\[INVENTARIO') -and ($mot.Contains($Script:SidOutroT)) }) ("ok={0} mut={1} motivos={2}" -f $r.Ok, $r.Mut, $mot) }
Test-Caso -Id 'Q1.3' -Tipo Positivo 'Controle: as duas subchaves legíveis, caminhos DISTINTOS => revalidação aprovada e uma remoção (espião)' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T
    Set-RegistroT @(@{ Sid = $SID_A; Caminho = $Script:PerfilA.LocalPath; Modo = 'Ok' }, @{ Sid = $Script:SidOutroT; Caminho = (Join-Path $Script:RaizPerfis 'outra.pessoa'); Modo = 'Ok' })
    $r = Invoke-ExecutorT $alvo
    Show-DiagT (($r.Ok -eq $true) -and ($r.Mut -eq 1)) }
Test-Caso -Id 'Q1.4' -Tipo Regressao 'Duas subchaves LEGÍVEIS apontando para a MESMA pasta => aborto [INVENTARIO_AMBIGUO], zero remoções (contrato da 7.10 preservado)' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T
    Set-RegistroT @(@{ Sid = $SID_A; Caminho = $Script:PerfilA.LocalPath; Modo = 'Ok' }, @{ Sid = $Script:SidOutroT; Caminho = $Script:PerfilA.LocalPath; Modo = 'Ok' })
    $r = Invoke-ExecutorT $alvo
    $mot = if ($r.Res.Contains('Etapas')) { @($r.Res.Etapas.Revalidacao.Motivos) -join ' | ' } else { '' }
    Test-TudoT ([ordered]@{ naoRemoveu = ($r.Ok -ne $true) -and ($r.Mut -eq 0); motivo = ($mot -match 'INVENTARIO_AMBIGUO') }) $mot }
Test-Caso -Id 'Q1.5' -Tipo Reproducao 'Avaliação: subchave ilegível => Read-ProfileListRegistro devolve Completo=$false com a falha (SID e motivo) e o alvo NÃO é autorizado (inventário incompleto)' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400
    Set-CenarioSel -Perfis @($Script:PerfilA)
    Set-RegistroT @(@{ Sid = $SID_A; Caminho = $Script:PerfilA.LocalPath; Modo = 'Ok' }, @{ Sid = $Script:SidOutroT; Caminho = $Script:PerfilA.LocalPath; Modo = 'Ilegivel' })
    $pl = Read-ProfileListRegistro
    $falhas = if ($pl.PSObject.Properties['Falhas']) { @($pl.Falhas) } else { @() }
    $p = Get-PlanoSelT; $i = Get-ItemT $p $SID_A
    Test-TudoT ([ordered]@{ incompleta = ($pl.Completo -eq $false) -and [bool]$pl.Erro; falhaRegistrada = (@($falhas | Where-Object { "$($_.Sid)" -eq $Script:SidOutroT }).Count -eq 1)
                            inventario = ($p.Inventario.Completo -eq $false); alvoBloqueado = $i -and ("$($i.Estado)" -ne 'Autorizado') -and (-not $i.PreSelecionado) }) ("completo={0} erro={1} alvo={2}" -f $pl.Completo, $pl.Erro, $i.Estado) }
Test-Caso -Id 'Q1.6' -Tipo Reproducao 'Avaliação: atributo AUSENTE noutra subchave (fonte lida por inteiro) => o alvo fica Inconsistente [INVENTARIO_ASSOCIACAO_DESCONHECIDA], nunca Autorizado' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400
    Set-CenarioSel -Perfis @($Script:PerfilA)
    Set-RegistroT @(@{ Sid = $SID_A; Caminho = $Script:PerfilA.LocalPath; Modo = 'Ok' }, @{ Sid = $Script:SidOutroT; Caminho = $null; Modo = 'SemAtributo' })
    $p = Get-PlanoSelT; $i = Get-ItemT $p $SID_A
    Test-TudoT ([ordered]@{ alvoBloqueado = $i -and ("$($i.Estado)" -ne 'Autorizado'); motivo = $i -and ((@($i.Motivos) -join ' ') -match 'INVENTARIO_ASSOCIACAO_DESCONHECIDA') }) ("alvo={0} motivos={1}" -f $i.Estado, (@($i.Motivos) -join ' | ')) }
Test-Caso -Id 'Q1.7' -Tipo Reproducao 'Contrato comum (puro): entrada do ProfileList SEM caminho conhecido não é descartada pelo filtro do alvo => Integro=$false; com o caminho conhecido e distinto => Integro=$true' {
    $cam = 'C:\Users\alvo'
    $cim = @([pscustomobject]@{ SID = $SID_A; LocalPath = $cam; Special = $false; Loaded = $false })
    $pastas = [pscustomobject]@{ Completo = $true; Erro = $null; Raiz = 'C:\Users'; Pastas = @([pscustomobject]@{ Nome = 'alvo'; Caminho = $cam; Reparse = $false }) }
    $desconh = [pscustomobject]@{ Completo = $true; Erro = $null; Entradas = @([pscustomobject]@{ Chave = $SID_A; Sid = $SID_A; Bak = $false; Caminho = $cam }, [pscustomobject]@{ Chave = $Script:SidOutroT; Sid = $Script:SidOutroT; Bak = $false; Caminho = $null }) }
    $conhec = [pscustomobject]@{ Completo = $true; Erro = $null; Entradas = @([pscustomobject]@{ Chave = $SID_A; Sid = $SID_A; Bak = $false; Caminho = $cam }, [pscustomobject]@{ Chave = $Script:SidOutroT; Sid = $Script:SidOutroT; Bak = $false; Caminho = 'C:\Users\outra' }) }
    $a = Get-IntegridadeAlvoInventario -Sid $SID_A -Caminho $cam -Cim $cim -ProfileList $desconh -Pastas $pastas -Raiz 'C:\Users'
    $b = Get-IntegridadeAlvoInventario -Sid $SID_A -Caminho $cam -Cim $cim -ProfileList $conhec -Pastas $pastas -Raiz 'C:\Users'
    Test-TudoT ([ordered]@{ desconhecidaBloqueia = ($a.Integro -eq $false) -and ((@($a.Motivos) -join ' ') -match 'INVENTARIO_ASSOCIACAO_DESCONHECIDA'); conhecidaDistintaPassa = ($b.Integro -eq $true) }) ("a={0} ({1}) b={2}" -f $a.Integro, (@($a.Motivos) -join ' | '), $b.Integro) }
Test-Caso -Id 'Q1.8' -Tipo Regressao 'Fontes indisponíveis na revalidação (provedor de perfis falha na releitura) => aborto [INVENTARIO_INCOMPLETO]; nenhuma outra regra vira alternativa' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T
    $Script:CimFalhaT = $false
    Set-RotaCim 'Win32_UserProfile' { param($f) if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; return @($Script:PerfisT | Where-Object { $_.SID -eq $s }) }; throw 'provedor de perfis indisponível (teste)' }
    $r = Invoke-ExecutorT $alvo
    $mot = if ($r.Res.Contains('Etapas')) { @($r.Res.Etapas.Revalidacao.Motivos) -join ' | ' } else { '' }
    Test-TudoT ([ordered]@{ naoRemoveu = ($r.Ok -ne $true) -and ($r.Mut -eq 0); motivo = ($mot -match 'INVENTARIO_INCOMPLETO'); semOutraRegra = ("$($r.Res.Regra)" -eq 'SemBackupSelecao') }) $mot }
}

# =============================================================================
if (Test-Grupo 'Q2') {
Write-Host ''; Write-Host '=== Q2 — A FOTOGRAFIA ATUAL DO PERFIL INVALIDA A DECISÃO ANTIGA (REVALIDAÇÃO E EXECUTOR) ===' -ForegroundColor Cyan
# Win32_UserProfile: a consulta FILTRADA por SID devolve o perfil original; a releitura COMPLETA (integridade) ou as
# leituras filtradas DEPOIS da fase indicada devolvem uma CÓPIA com -Mudar aplicado (mesmo SID e caminho, salvo se mudado).
function New-CopiaPerfilT { param($P, [hashtable]$Mudar)
    $o = [pscustomobject]@{ SID = $P.SID; LocalPath = $P.LocalPath; Special = $P.Special; Loaded = $P.Loaded; LastUseTime = $P.LastUseTime; Leitura = 'atual' }
    foreach ($k in @($Mudar.Keys)) { $o.$k = $Mudar[$k] }
    return $o }
function Set-PerfilAtualT { param([hashtable]$Mudar = @{}, [switch]$NaIntegridade, [switch]$NoExecutor)
    $Script:MudarT = $Mudar; $Script:NaIntegT = [bool]$NaIntegridade; $Script:NoExecT = [bool]$NoExecutor; $Script:FaseExecT = $false; $Script:NRevalT = 0
    Set-RotaCim 'Win32_UserProfile' { param($f)
        if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; $l = @($Script:PerfisT | Where-Object { $_.SID -eq $s })
            if ($Script:NoExecT -and $Script:FaseExecT -and $s -eq $SID_A) { return @($l | ForEach-Object { New-CopiaPerfilT $_ $Script:MudarT }) }
            return $l }
        if ($Script:NaIntegT) { return @($Script:PerfisT | ForEach-Object { if ($_.SID -eq $SID_A) { New-CopiaPerfilT $_ $Script:MudarT } else { $_ } }) }
        return @($Script:PerfisT) }
    if ($NoExecutor) {
        # a fase do EXECUTOR começa depois da 2ª revalidação (inicial + final; a seleção não tem backup)
        $Script:RevalRealT = ${function:Invoke-RevalidacaoImediata}
        Set-Mock 'Invoke-RevalidacaoImediata' { param($Usuario, [int]$Dias, [string]$Regra = '', [string]$Ramo = '', [hashtable]$Diagnostico = $null)
            $r = & $Script:RevalRealT -Usuario $Usuario -Dias $Dias -Regra $Regra -Ramo $Ramo -Diagnostico $Diagnostico
            $Script:NRevalT++; if ($Script:NRevalT -ge 2) { $Script:FaseExecT = $true }
            return $r } } }
function Get-MotRevT { param($R) if ($R.Res.Contains('Etapas')) { (@($R.Res.Etapas.Revalidacao.Motivos) + @($R.Res.Etapas.Efeito.Motivos)) -join ' | ' } else { '' } }
Test-Caso -Id 'Q2.1' -Tipo Reproducao 'Releitura da integridade vê Loaded=TRUE (mesmo SID e caminho) => a decisão antiga é inválida: aborto [PERFIL_ALTERADO], zero remoções' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T; Set-PerfilAtualT -Mudar @{ Loaded = $true } -NaIntegridade
    $r = Invoke-ExecutorT $alvo; $mot = Get-MotRevT $r
    Test-TudoT ([ordered]@{ naoRemoveu = ($r.Ok -ne $true) -and ($r.Mut -eq 0) -and ((Get-Mut) -eq 0); motivo = ($mot -match 'PERFIL_ALTERADO') -and ($mot -match 'Loaded') }) ("ok={0} mut={1} motivos={2}" -f $r.Ok, $r.Mut, $mot) }
Test-Caso -Id 'Q2.2' -Tipo Reproducao 'Releitura vê último uso ONTEM => a decisão Local364 de 400 dias não se sustenta: aborto, sem trocar de ramo; zero remoções' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T; Set-PerfilAtualT -Mudar @{ LastUseTime = $T0.AddDays(-1) } -NaIntegridade
    $r = Invoke-ExecutorT $alvo; $mot = Get-MotRevT $r
    Test-TudoT ([ordered]@{ naoRemoveu = ($r.Ok -ne $true) -and ($r.Mut -eq 0); motivo = ($mot -match 'PERFIL_ALTERADO') -and ($mot -match 'LastUseTime'); semTroca = ("$($r.Res.Ramo)" -eq "$($alvo.Ramo)") }) $mot }
Test-Caso -Id 'Q2.3' -Tipo Reproducao 'Releitura com data de último uso NULA ou no FUTURO => aborto (data inválida), zero remoções' {
    if (-not $Script:Tem79) { return $false }
    $res = [ordered]@{}
    foreach ($c in @(@{ N = 'nula'; V = $null }, @{ N = 'futura'; V = $T0.AddDays(3) })) {
        $alvo = New-AlvoF1T; Set-PerfilAtualT -Mudar @{ LastUseTime = $c.V } -NaIntegridade
        $r = Invoke-ExecutorT $alvo; $mot = Get-MotRevT $r
        $res[$c.N] = ($r.Ok -ne $true) -and ($r.Mut -eq 0) -and ($mot -match 'PERFIL_ALTERADO') }
    Test-TudoT $res }
Test-Caso -Id 'Q2.4' -Tipo Regressao 'Releitura com Special=TRUE ou caminho NOVO => o contrato comum já bloqueia (Especial / alvo ausente); zero remoções' {
    if (-not $Script:Tem79) { return $false }
    $res = [ordered]@{}
    foreach ($c in @(@{ N = 'especial'; M = @{ Special = $true } }, @{ N = 'caminho'; M = @{ LocalPath = 'C:\Users\outro.lugar' } })) {
        $alvo = New-AlvoF1T; Set-PerfilAtualT -Mudar $c.M -NaIntegridade
        $r = Invoke-ExecutorT $alvo
        $res[$c.N] = ($r.Ok -ne $true) -and ($r.Mut -eq 0) }
    Test-TudoT $res }
Test-Caso -Id 'Q2.5' -Tipo Reproducao 'Perfil ESTÁVEL: a revalidação aprova e devolve ao executor a fotografia ATUAL (a da última releitura), nunca a da primeira leitura' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T; Set-PerfilAtualT -Mudar @{} -NaIntegridade
    $rev = $null; try { $rev = & { Invoke-RevalidacaoImediata -Usuario (Get-UsuarioT $alvo) -Dias 0 -Regra 'SemBackupSelecao' -Ramo $alvo.Ramo } 6> $null } catch { }
    Test-TudoT ([ordered]@{ aprovada = [bool]$rev; atual = $rev -and $rev.Perfil -and $rev.Perfil.PSObject.Properties['Leitura'] -and ("$($rev.Perfil.Leitura)" -eq 'atual') }) ("rev={0}" -f [bool]$rev) }
Test-Caso -Id 'Q2.6' -Tipo Reproducao 'Executor: a revalidação aprova, mas a ÚLTIMA leitura do executor (antes do mecanismo) vê Loaded=TRUE => mecanismo e fallback NÃO chamados; Efeito não iniciado; ação Abortado' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T; Set-PerfilAtualT -Mudar @{ Loaded = $true } -NoExecutor
    $r = Invoke-ExecutorT $alvo; $mot = Get-MotRevT $r
    Test-TudoT ([ordered]@{ revalidou = ($Script:NRevalT -ge 2); naoRemoveu = ($r.Ok -ne $true) -and ($r.Mut -eq 0) -and ((Get-Chamadas 'MUT:Fallback') -eq 0)
                            efeito = ("$($r.Res.Etapas.Efeito.Estado)" -eq 'NaoIniciada'); acao = ("$($r.Res.Acao)" -eq 'Abortado'); motivo = ($mot -match 'PERFIL_ALTERADO') }) ("reval={0} ok={1} mut={2} efeito={3} ação={4} motivos={5}" -f $Script:NRevalT, $r.Ok, $r.Mut, $r.Res.Etapas.Efeito.Estado, $r.Res.Acao, $mot) }
Test-Caso -Id 'Q2.7' -Tipo Positivo 'Controle do executor: última leitura IGUAL à da revalidação => uma remoção (espião) e pós-condição confirmada' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T; Set-PerfilAtualT -Mudar @{} -NoExecutor
    $r = Invoke-ExecutorT $alvo
    Show-DiagT (($r.Ok -eq $true) -and ($r.Mut -eq 1) -and ("$($r.Res.Etapas.PosCondicao.Estado)" -eq 'Confirmada')) }
Test-Caso -Id 'Q2.8' -Tipo Contrato 'Comparação PURA das fotografias (Get-DivergenciasPerfilAtual): igual => nada; Loaded, Special, LastUseTime, SID e caminho diferentes => cada campo citado; data nula/futura => citada' {
    if (-not (Test-FuncaoExiste 'Get-DivergenciasPerfilAtual')) { return $false }
    $base = [pscustomobject]@{ SID = $SID_A; LocalPath = 'C:\Users\a'; Special = $false; Loaded = $false; LastUseTime = $T0.AddDays(-400) }
    $d = { param([hashtable]$M) @(Get-DivergenciasPerfilAtual -Anterior $base -Atual (New-CopiaPerfilT $base $M) -AgoraUtc $T0) }
    Test-TudoT ([ordered]@{ igual = ((& $d @{}).Count -eq 0); igualCaixa = ((& $d @{ LocalPath = 'c:\users\A\' }).Count -eq 0)
        loaded = ((& $d @{ Loaded = $true }) -join ' ') -match 'Loaded'; special = ((& $d @{ Special = $true }) -join ' ') -match 'Special'
        uso = ((& $d @{ LastUseTime = $T0.AddDays(-1) }) -join ' ') -match 'LastUseTime'; sid = ((& $d @{ SID = "$DOM-9" }) -join ' ') -match 'SID'
        caminho = ((& $d @{ LocalPath = 'C:\Users\b' }) -join ' ') -match 'caminho'; nula = ((& $d @{ LastUseTime = $null }) -join ' ') -match 'LastUseTime'
        futura = ((& $d @{ LastUseTime = $T0.AddDays(5) }) -join ' ') -match 'futur' }) }
}

# =============================================================================
if (Test-Grupo 'Q3') {
Write-Host ''; Write-Host '=== Q3 — PROVA NEGATIVA NO AD SÓ COM O TIPO DE CADA RÉPLICA COMPROVADO ===' -ForegroundColor Cyan
function New-TopoTiposT { param([object[]]$Dcs)   # cada item: @(nome, valor de RODC)
    $l = @($Dcs | ForEach-Object { [pscustomobject]@{ Nome = $_[0]; Site = 'Sede'; RODC = $_[1] } })
    [pscustomobject]@{ Encontrado = $true; DominioSid = $DOM; DominioDns = 'empresa.exemplo'; Pdc = $null; DCs = $l; Completo = $true; Origem = 'floresta'; Erros = @('PDC: leitura não disponível (teste)')
                       RaizFlorestaSid = $DOM; RaizFlorestaDns = 'empresa.exemplo'; DominiosFloresta = 1 } }
function Get-PresTiposT { param([object[]]$Dcs, [string[]]$ComObjeto = @())
    $topo = New-TopoTiposT $Dcs
    $b = @($Dcs | ForEach-Object { if ($ComObjeto -contains $_[0]) { New-BuscaT -Servidor $_[0] -Objetos @(New-ObjT -Sid $SID_A) } else { New-BuscaT -Servidor $_[0] } })
    Get-PresBuscasT -Buscas $b -Topo $topo }
Test-Caso -Id 'Q3.1' -Tipo Reproducao 'Única réplica com tipo DESCONHECIDO (RODC=$null), busca vazia => Indeterminado, ForaAD=$false, código PRESENCA_TIPO_REPLICA_DESCONHECIDO' {
    $p = Get-PresTiposT @(, @('dc1.empresa.exemplo', $null))
    Test-TudoT ([ordered]@{ estado = ("$($p.Estado)" -eq 'Indeterminado'); foraAD = ($p.ForaAD -eq $false); codigo = ("$($p.Codigo)" -eq 'PRESENCA_TIPO_REPLICA_DESCONHECIDO') }) ("{0} {1} {2}" -f $p.Estado, $p.Codigo, $p.ForaAD) }
Test-Caso -Id 'Q3.2' -Tipo Reproducao 'Gravável comprovada + réplica de tipo desconhecido, ambas vazias => a desconhecida NÃO some da cobertura: Indeterminado' {
    $p = Get-PresTiposT @(@('dc1.empresa.exemplo', $false), @('dc2.empresa.exemplo', $null))
    Test-TudoT ([ordered]@{ estado = ("$($p.Estado)" -eq 'Indeterminado'); foraAD = ($p.ForaAD -eq $false) }) ("{0} {1}" -f $p.Estado, $p.Codigo) }
Test-Caso -Id 'Q3.3' -Tipo Reproducao 'Tipo MALFORMADO (texto "false", número 0) não é "gravável comprovado" => Indeterminado' {
    $a = Get-PresTiposT @(, @('dc1.empresa.exemplo', 'false')); $b = Get-PresTiposT @(, @('dc1.empresa.exemplo', 0))
    Test-TudoT ([ordered]@{ texto = ("$($a.Estado)" -eq 'Indeterminado') -and ($a.ForaAD -eq $false); numero = ("$($b.Estado)" -eq 'Indeterminado') -and ($b.ForaAD -eq $false) }) ("{0}/{1}" -f $a.Estado, $b.Estado) }
Test-Caso -Id 'Q3.4' -Tipo Regressao 'Réplica de tipo desconhecido que DEVOLVE o objeto => Presente (a prova positiva vale qualquer que seja o tipo)' {
    $p = Get-PresTiposT @(@('dc1.empresa.exemplo', $false), @('dc2.empresa.exemplo', $null)) -ComObjeto @('dc2.empresa.exemplo')
    ("$($p.Estado)" -eq 'Presente') -and ($p.ForaAD -eq $false) }
Test-Caso -Id 'Q3.5' -Tipo Positivo 'Controle: duas réplicas GRAVÁVEIS comprovadas (RODC=$false), ambas vazias => AusenteComprovado com cobertura completa' {
    $p = Get-PresTiposT @(@('dc1.empresa.exemplo', $false), @('dc2.empresa.exemplo', $false))
    ("$($p.Estado)" -eq 'AusenteComprovado') -and ($p.ForaAD -eq $true) -and ("$($p.Cobertura)" -eq 'Completa') }
Test-Caso -Id 'Q3.6' -Tipo Regressao 'RODC CONHECIDO (=$true) continua fora da cobertura exigida: gravável vazia + RODC => AusenteComprovado; gravável com falha => não comprovado' {
    $a = Get-PresTiposT @(@('dc1.empresa.exemplo', $false), @('rodc1.empresa.exemplo', $true))
    $topo = New-TopoTiposT @(@('dc1.empresa.exemplo', $false), @('dc2.empresa.exemplo', $false))
    $b = Get-PresBuscasT -Buscas @((New-BuscaT -Servidor 'dc1.empresa.exemplo'), (New-BuscaT -Servidor 'dc2.empresa.exemplo' -Ok $false)) -Topo $topo
    ("$($a.Estado)" -eq 'AusenteComprovado') -and ($b.ForaAD -eq $false) }
Test-Caso -Id 'Q3.7' -Tipo Reproducao 'Ponta a ponta (seleção): única réplica de tipo desconhecido e busca vazia => presença Indeterminada, privilégio CONSULTADO (não dispensado) e perfil de 300 dias NÃO autorizado pelo ramo 270' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 300
    Set-CenarioSel -Perfis @($Script:PerfilA); Set-AdT -AD @{ $SID_A = 'Ausente' }
    Set-Mock 'Get-TopologiaDominioAD' { param($SidDominio, $TimeoutSeg) Add-Chamada 'AD:Topologia'; New-TopoTiposT @(, @('dc1.empresa.exemplo', $null)) }
    $p = Get-PlanoSelT; $i = Get-ItemT $p $SID_A
    Test-TudoT ([ordered]@{ presenca = $i -and ("$($i.EstadoAD)" -eq 'Indeterminado'); privilegio = ((Get-ChamadasADT 'AD:Privilegio:*').Count -ge 1); naoAutorizado = $i -and ("$($i.Estado)" -ne 'Autorizado') -and ("$($i.Ramo)" -ne 'Local270ForaAD') }) ("AD={0} priv={1} estado={2} ramo={3}" -f $i.EstadoAD, (Get-ChamadasADT 'AD:Privilegio:*').Count, $i.Estado, $i.Ramo) }
Test-Caso -Id 'Q3.8' -Tipo Contrato 'Produtor (Get-TopologiaDominioAD): falha ao ler msDS-isRODC é REGISTRADA por réplica (ErroTipo) e nos erros da descoberta — nunca engolida em silêncio' {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Get-TopologiaDominioAD' }, $true)
    $t = if ($f) { $f.Extent.Text } else { '' }
    ($t -match 'ErroTipo') -and ($t -match 'ClassificacaoCompleta') -and ($t -notmatch "msDS-isRODC'\]\.Value; if \(\`$null -ne \`$v\) \{ \`$rodc = \[bool\]\`$v \} \} finally \{ \`$ntds\.Dispose\(\) \}\s*\} finally \{ \`$srv\.Dispose\(\) \}\s*\} catch \{ \}") }
}

# =============================================================================
# orquestrador REAL (Invoke-PoliticasPerfis, modo Corporativo) com plano autorizado, executor, ausência e mutex FICTÍCIOS
# (o mesmo arranjo das sondas do QA da 7.10.1): JaAusente | Removido | TodosAbortados | ExcecaoAntes
function Invoke-PoliticaContaT { param([string]$Caso)
    Reset-Cenario; $Script:Estado.ModoEfetivo = 'Corporativo'; $Script:CasoT = $Caso; $Script:MutContaT = 0
    $Script:Ambiente | Add-Member -Force -NotePropertyName EntraJoined -NotePropertyValue $false
    Set-Mock 'Get-DecisaoAutorizacaoExclusao' { param($Politica, $Tipo, [switch]$SemPerfil) [pscustomobject]@{ Autorizado = $true; Motivos = @() } }
    Set-Mock 'Enter-BloqueioManutencao' { $true }
    Set-Mock 'Get-AvaliacaoPerfis' { param($Escopo, $ConsultarAD, $Origem, $Modo, $SoAutorizaveis)
        $a = [pscustomobject]@{ Nome = 'conta.ficticia'; SID = $SID_L; Caminho = $null; Tipo = 'Local'; SemPerfil = $true; Estado = 'Autorizado'; Regra = 'Local365'; RegraRotulo = 'Local >365 dias'; Backup = 'Nenhum'
                                UltimoUsoLocalUtc = '2025-01-01T00:00:00Z'; Motivos = @(); Decisao = [pscustomobject]@{ Regra = 'Local365' }; Acao = $null; BackupResultado = $null; PosCondicao = $null; Revalidacao = $null; ResultadoExecucao = $null }
        $p = [pscustomobject]@{ Escopo = $Escopo; Modo = $Modo; Origem = $Origem; Falha = $null; Itens = @($a); Contadores = (Get-ContadoresPlano @($a)); StatusConsultaAD = 'NaoConsultada'; ADConsultado = $false; ColetadaEmSeg = 0 }
        $Script:Estado.PoliticasPerfis = $p; Add-PlanoHistorico -Plano $p; return $p }
    Set-Mock 'Remove-ContaLocalSemPerfil' { param($Conta, $Decisao, [hashtable]$Resultado)
        if ($Script:CasoT -eq 'ExcecaoAntes') { throw 'falha simulada antes de preencher as etapas (teste)' }
        $r = New-ResultadoExclusaoAlvo -Destino $Resultado -Sid $Conta.SID -Regra 'Local365'
        if ($Script:CasoT -eq 'TodosAbortados') { Set-EtapaExclusao -Resultado $r -Etapa 'Revalidacao' -Estado 'Reprovada' -Motivos @('[TESTE] proteção nova') -Acao 'Abortado'; $Script:Stats.UsuariosAbortados++; return $false }
        Set-EtapaExclusao -Resultado $r -Etapa 'Revalidacao' -Estado 'Aprovada'
        if ($Script:CasoT -eq 'JaAusente') { Set-EtapaExclusao -Resultado $r -Etapa 'PosCondicao' -Estado 'Confirmada' -Motivos @('a conta já não existia (ausência confirmada por SID)') -Acao 'JaAusente'; $r.Sucesso = $true; return $true }
        $Script:MutContaT++; $Script:Stats.UsuariosExcluidos++
        Set-EtapaExclusao -Resultado $r -Etapa 'Efeito' -Estado 'Concluido'; Set-EtapaExclusao -Resultado $r -Etapa 'PosCondicao' -Estado 'Confirmada' -Acao 'Removido'; $r.Sucesso = $true; return $true }
    Set-Mock 'Test-ContaLocalAusentePorSid' { param($Sid) $Script:CasoT -ne 'TodosAbortados' }
    $erro = $null
    try { & { Invoke-PoliticasPerfis -Escopo 'Local365' -Acao 'Remover' -Origem 'Corporativo' } *> $null } catch { $erro = $_.Exception.Message }
    $Script:Estado.StatusFinal = Get-StatusFinal; $Script:Estado.ExitCodeFinal = Get-ExitCodeFinal $Script:Estado.StatusFinal
    $snap = New-SnapshotExecucao
    $item = @($Script:Estado.PoliticasPerfis.Itens)[0]
    [pscustomobject]@{ Erro = $erro; Item = $item; Contadores = $Script:Estado.PoliticasPerfis.Contadores; Modulo = $Script:ModulosDetalhe[$Script:NomesModuloRegra['Local365']]
                       Snap = $snap; Json = (ConvertTo-ObjetoRelatorioJson -Snapshot $snap); Html = (ConvertTo-RelatorioHtml -Snapshot $snap)
                       Console = ((@(Get-LinhasRelatorioFinal -Snapshot $snap) | ForEach-Object { $_.Texto }) -join "`n"); Status = $Script:Estado.StatusFinal; Codigo = $Script:Estado.ExitCodeFinal; Mut = $Script:MutContaT } }

if (Test-Grupo 'Q4') {
Write-Host ''; Write-Host '=== Q4 — JÁ AUSENTE NÃO É REMOÇÃO NOVA (PROJEÇÃO CENTRAL DE EFEITOS) ===' -ForegroundColor Cyan
Test-Caso -Id 'Q4.1' -Tipo Reproducao 'Conta JÁ AUSENTE (zero chamadas ao efeito): ação "Já ausente", 0 removidos e 1 já ausente no plano; módulo sem efeito confirmado; métricas da sessão 0 contas removidas' {
    $r = Invoke-PoliticaContaT 'JaAusente'
    $c = $r.Contadores; $m = $r.Modulo; $met = $r.Snap.Metricas.Realizado
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); espiao = ($r.Mut -eq 0); acao = ("$($r.Item.Acao)" -eq 'Já ausente')
        contadores = ([int]$c.Removidos -eq 0) -and $c.PSObject.Properties['JaAusentes'] -and ([int]$c.JaAusentes -eq 1)
        modulo = $m -and ("$($m.Efeito)" -eq 'Nenhum') -and ([int]$m.EfeitosConfirmados -eq 0)
        metricas = ([int]$met.ContasLocaisRemovidas -eq 0) -and $met.PSObject.Properties['ContasLocaisJaAusentes'] -and ([int]$met.ContasLocaisJaAusentes -eq 1) }) ("ação={0} removidos={1} efeito={2} contas={3}" -f $r.Item.Acao, $c.Removidos, $m.Efeito, $met.ContasLocaisRemovidas) }
Test-Caso -Id 'Q4.2' -Tipo Reproducao 'Já ausente nos TRÊS formatos: JSON (contadores e métricas), HTML (grupo jaausente, texto próprio) e console (resumo de efeitos) coerentes; sucesso idempotente preservado (SUCESSO, código 0)' {
    $r = Invoke-PoliticaContaT 'JaAusente'
    $jMet = $r.Json.MetricasSessao.Realizado
    Test-TudoT ([ordered]@{ json = ([int]$jMet.ContasLocaisRemovidas -eq 0) -and ([int]$jMet.ContasLocaisJaAusentes -eq 1)
        html = ($r.Html -match 'data-grupo="jaausente"') -and ($r.Html -match 'Já ausente'); console = ($r.Console -match '1 já ausente') -and ($r.Console -match '0 removido')
        idempotente = ("$($r.Status)" -eq 'SUCESSO') -and ([int]$r.Codigo -eq 0) }) ("status={0}/{1}" -f $r.Status, $r.Codigo) }
Test-Caso -Id 'Q4.3' -Tipo Positivo 'Controle: remoção EFETIVA (uma chamada ao efeito) => 1 removido, 1 conta removida, efeito Confirmado, SUCESSO' {
    $r = Invoke-PoliticaContaT 'Removido'
    Test-TudoT ([ordered]@{ espiao = ($r.Mut -eq 1); acao = ("$($r.Item.Acao)" -eq 'Removido'); contadores = ([int]$r.Contadores.Removidos -eq 1) -and ([int]$r.Contadores.JaAusentes -eq 0)
        metricas = ([int]$r.Snap.Metricas.Realizado.ContasLocaisRemovidas -eq 1); modulo = ("$($r.Modulo.Efeito)" -eq 'Confirmado'); status = ("$($r.Status)" -eq 'SUCESSO') }) }
Test-Caso -Id 'Q4.4' -Tipo Contrato 'Executor REAL: conta que já não existe => retorno $true ([bool]), ação tipada JaAusente, Efeito NÃO iniciado, pós-condição Confirmada (contrato idempotente inalterado)' {
    Reset-Cenario
    $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirPoliticaLocal365 = $true; $Script:Config.PermitirRemoverContaLocal = $true; $Script:Config.VersaoConfig = 2
    Set-CenarioSel -Contas @{}
    Set-Mock 'Assert-OperationAllowed' { param($Operacao, $Tipo) $true }
    Set-Mock 'Test-ContaLocalAusentePorSid' { param($Sid) $true }
    $res = @{}; $ok = $null
    try { $ok = & { Remove-ContaLocalSemPerfil -Conta ([pscustomobject]@{ Nome = 'antigo'; SID = $SID_L; LastLogon = $T0.AddDays(-500) }) -Resultado $res } 6> $null } catch { }
    Test-TudoT ([ordered]@{ bool = ($ok -is [bool]) -and ($ok -eq $true); acao = ("$($res.Acao)" -eq 'JaAusente'); efeito = ("$($res.Etapas.Efeito.Estado)" -eq 'NaoIniciada'); pos = ("$($res.Etapas.PosCondicao.Estado)" -eq 'Confirmada'); semEfeito = ((Get-Mut) -eq 0) }) }
Test-Caso -Id 'Q4.5' -Tipo Reproducao 'Desfecho (puro): tipado JaAusente => "Já ausente"; tipado com Efeito Falhou e pós-condição confirmada => "Ausente (efeito não confirmado)"; executor LEGADO sem tipo + pós-condição => "Removido" (adaptador)' {
    $mk = { param([string]$Acao, [string]$Efeito) $r = New-ResultadoExclusaoAlvo -Sid $SID_L -Regra 'Local365'; Set-EtapaExclusao -Resultado $r -Etapa 'Revalidacao' -Estado 'Aprovada'
        if ($Efeito) { Set-EtapaExclusao -Resultado $r -Etapa 'Efeito' -Estado $Efeito }; Set-EtapaExclusao -Resultado $r -Etapa 'PosCondicao' -Estado 'Confirmada' -Acao $Acao; $r.Sucesso = $true; $r }
    $pos = [pscustomobject]@{ Completa = $true; ContaAusente = $true }
    $a = Get-DesfechoAlvoExclusao -Resultado (& $mk 'JaAusente' '') -Ok $true -PosCondicao $pos
    $b = Get-DesfechoAlvoExclusao -Resultado (& $mk 'Removido' 'Falhou') -Ok $true -PosCondicao $pos
    $c = Get-DesfechoAlvoExclusao -Resultado (& $mk 'Removido' 'Concluido') -Ok $true -PosCondicao $pos
    $d = Get-DesfechoAlvoExclusao -Ok $true -PosCondicao $pos
    Test-TudoT ([ordered]@{ jaAusente = ("$($a.Acao)" -eq 'Já ausente'); naoConfirmado = ("$($b.Acao)" -eq 'Ausente (efeito não confirmado)'); removido = ("$($c.Acao)" -eq 'Removido'); legado = ("$($d.Acao)" -eq 'Removido') }) ("{0} | {1} | {2} | {3}" -f $a.Acao, $b.Acao, $c.Acao, $d.Acao) }
}

# =============================================================================
if (Test-Grupo 'Q5') {
Write-Host ''; Write-Host '=== Q5 — EFEITO OU PÓS-CONDIÇÃO DESCONHECIDOS NUNCA VIRAM "PERFIS PRESERVADOS" ===' -ForegroundColor Cyan
function Get-TextoConsultaADT { param([object[]]$Itens, [string]$Status = 'Parcial')
    $c = [pscustomobject]@{ StatusConsultaAD = $Status; ColetadaEmSeg = 90; Itens = @($Itens) }
    $b = @(Get-ModeloContextoIdentidade -Identidade $null -Ambiente ([pscustomobject]@{ Computador = 'PC'; PartOfDomain = $true; DominioDNS = 'empresa.exemplo'; IngressoVerificado = $true }) -ConsultaAD $c -AgoraSeg 100) | Where-Object { $_.Chave -eq 'ConsultaAD' }
    "$($b.Valor)" }
Test-Caso -Id 'Q5.1' -Tipo Reproducao 'Consulta AD PARCIAL com alvo "Erro (etapa Efeito)" (pós-condição não confirmada) => NÃO diz "perfis preservados": efeito/preservação NÃO confirmados' {
    $t = Get-TextoConsultaADT @([pscustomobject]@{ Estado = 'Autorizado'; Acao = 'Erro (etapa Efeito)'; PosCondicaoCompleta = $false })
    Test-TudoT ([ordered]@{ semPreservado = ($t -notmatch 'perfis preservados'); naoConfirmado = ($t -match 'NÃO confirmad') }) $t }
Test-Caso -Id 'Q5.2' -Tipo Regressao 'Consulta PARCIAL sem nenhum alvo executado, ou só com abortos ANTES do efeito => "perfis preservados" (exato)' {
    $a = Get-TextoConsultaADT @([pscustomobject]@{ Estado = 'Indeterminado'; Acao = 'nenhuma' })
    $b = Get-TextoConsultaADT @([pscustomobject]@{ Estado = 'Autorizado'; Acao = 'Abortado na revalidação' })
    Test-TudoT ([ordered]@{ semExecucao = ($a -match 'perfis preservados'); aborto = ($b -match 'perfis preservados') }) ("{0} || {1}" -f $a, $b) }
Test-Caso -Id 'Q5.3' -Tipo Regressao 'Consulta PARCIAL com 1 removido e 1 indeterminado (QA-08 da 7.8) => "1 removido" e o não confirmado preservado — texto da 7.8 mantido' {
    $t = Get-TextoConsultaADT @([pscustomobject]@{ Estado = 'Autorizado'; Acao = 'Removido'; PosCondicaoCompleta = $true }, [pscustomobject]@{ Estado = 'Indeterminado'; Acao = 'nenhuma' })
    ($t -match '1 removido') -and ($t -notmatch '— perfis preservados$') }
Test-Caso -Id 'Q5.4' -Tipo Contrato 'Projeção central (Get-ProjecaoAlvoExclusao): cada ação recebe categoria, efeito, preservação, natureza e atenção coerentes (tabela de 11 estados, inclusive campos faltantes)' {
    if (-not (Test-FuncaoExiste 'Get-ProjecaoAlvoExclusao')) { return $false }
    $casos = @(
        @('Removido', 'Autorizado', 'Removido', 'Novo', 'NaoSeAplica', 'Real', $false),
        @('Já ausente', 'Autorizado', 'JaAusente', 'Nenhum', 'NaoSeAplica', 'Real', $false),
        @('Ausente (efeito não confirmado)', 'Autorizado', 'AusenteEfeitoNaoConfirmado', 'NaoConfirmado', 'NaoSeAplica', 'Real', $true),
        @('Simulado', 'Autorizado', 'Simulado', 'Simulado', 'NaoSeAplica', 'Simulada', $false),
        @('Abortado na revalidação', 'Autorizado', 'Preservado', 'Nenhum', 'Comprovada', 'Real', $true),
        @('Erro (etapa Revalidacao)', 'Autorizado', 'ErroSemEfeito', 'Nenhum', 'Comprovada', 'Real', $true),
        @('Erro (etapa Efeito)', 'Autorizado', 'EfeitoNaoConfirmado', 'NaoConfirmado', 'NaoConfirmada', 'Real', $true),
        @('Falha (remoção parcial ou não realizada)', 'Autorizado', 'EfeitoNaoConfirmado', 'NaoConfirmado', 'NaoConfirmada', 'Real', $true),
        @('Erro (simulação, etapa Efeito)', 'Autorizado', 'Simulado', 'Simulado', 'NaoSeAplica', 'Simulada', $true),
        @('nenhuma', 'Autorizado', 'NaoExecutado', 'Nenhum', 'Comprovada', 'Leitura', $false),
        @('', 'Bloqueado', 'Avaliado', 'Nenhum', 'Comprovada', 'Leitura', $true))
    $ruim = @()
    foreach ($c in $casos) {
        $p = Get-ProjecaoAlvoExclusao -Item ([pscustomobject]@{ Acao = $c[0]; Estado = $c[1] })
        $got = '{0}|{1}|{2}|{3}|{4}' -f $p.Categoria, $p.Efeito, $p.Preservacao, $p.Natureza, $p.Atencao
        $esp = '{0}|{1}|{2}|{3}|{4}' -f $c[2], $c[3], $c[4], $c[5], $c[6]
        if ($got -ne $esp) { $ruim += ('"{0}": {1} (esperado {2})' -f $c[0], $got, $esp) } }
    $vazio = Invoke-SemExcecaoT { Get-ProjecaoAlvoExclusao -Item ([pscustomobject]@{}) }
    if (-not $vazio.Ok) { $ruim += 'item sem campos lançou' }
    if ($ruim.Count) { Write-Host ('      ' + (($ruim | Select-Object -First 4) -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'Q5.5' -Tipo Regressao 'Projeção x funções antigas: grupo do HTML, texto do resultado e natureza das ações da 7.10.1 continuam IGUAIS (adaptador de rótulos legados)' {
    $casos = @(
        @('Removido', 'removido', 'Real'), @('Simulado', 'simulado', 'Simulada'), @('Abortado na revalidação', 'atencao', 'Real'),
        @('Falha (remoção parcial ou não realizada)', 'atencao', 'Real'), @('Abortado (simulação)', 'simulado', 'Simulada'), @('Erro (etapa Efeito)', 'atencao', 'Real'),
        @('Não removido (executor sem resultado tipado)', 'atencao', 'Real'), @('nenhuma', 'avaliado', 'Leitura'))
    $ruim = @()
    foreach ($c in $casos) { $it = [pscustomobject]@{ Acao = $c[0]; Estado = 'Autorizado'; PosCondicaoCompleta = $false }
        $g = Get-ClasseAlvoRelatorio $it; $n = Get-NaturezaPlano -Plano ([pscustomobject]@{ Modo = 'Remocao'; Itens = @($it) })
        if ($c[0] -like '*simula*' -or $c[0] -eq 'Simulado') { $n = Get-NaturezaPlano -Plano ([pscustomobject]@{ Modo = ''; Itens = @($it) }) }
        if ($c[0] -eq 'nenhuma') { $n = Get-NaturezaPlano -Plano ([pscustomobject]@{ Modo = 'Avaliacao'; Itens = @($it) }) }
        if ($g -ne $c[1] -or $n -ne $c[2]) { $ruim += ('{0}: {1}/{2}' -f $c[0], $g, $n) } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
}

# =============================================================================
if (Test-Grupo 'Q6') {
Write-Host ''; Write-Host '=== Q6 — UM MODELO ÚNICO DA ÚLTIMA CONSULTA AO AD ===' -ForegroundColor Cyan
function Set-ConsultasADT { param($Selecao = $null, $Politicas = $null)
    Reset-Cenario; Set-Mock 'Get-SegundosMonotonicos' { 1000.0 }
    # como Get-AvaliacaoPerfis: a avaliação das políticas COM AD também vira a "última avaliação com AD" (PoliticaInativosAD)
    $Script:Estado.PoliticasPerfis = $Politicas; $Script:Estado.PoliticaInativosAD = $(if ($Politicas -and $Politicas.ADConsultado) { $Politicas } else { $null })
    $Script:Estado.SelecaoSemBackup = $(if ($Selecao) { [pscustomobject]@{ Plano = $Selecao } } else { $null }) }
function New-PlanoADT { param([double]$Em, [bool]$AD = $true, [string]$Status = 'Completa', [switch]$Selecao)
    $p = [ordered]@{ ColetadaEmSeg = $Em; ADConsultado = $AD; StatusConsultaAD = $(if ($AD) { $Status } else { 'NaoConsultada' }); Modo = 'Avaliacao'; Itens = @() }
    if ($Selecao) { $p.Contexto = 'SemBackupSelecao'; $p.Contadores = [pscustomobject]@{ Visiveis = 2; Elegiveis = 1; Omitidos = 0; Removidos = 0; Falhas = 0; Abortados = 0 } }
    else { $p.Escopo = 'Todas'; $p.Contadores = [pscustomobject]@{ Candidatos = 1; Autorizados = 1; Bloqueados = 0; Indeterminados = 0; Removidos = 0; Falhas = 0; Abortados = 0 } }
    [pscustomobject]$p }
function Get-CabecalhoADT { "$((@((Get-ModeloCabecalhoAtual).Contexto) | Where-Object { $_.Chave -eq 'ConsultaAD' }).Valor)" }
Test-Caso -Id 'Q6.1' -Tipo Reproducao 'Consulta RECENTE da seleção (opção 13) e estado legado nulo => o cabeçalho mostra a consulta (completa, com idade) e a FINALIDADE (presença no AD), coerente com o resumo' {
    Set-ConsultasADT -Selecao (New-PlanoADT -Em 970 -Selecao)
    $cab = Get-CabecalhoADT; $res = (Get-ModeloPoliticasAtual).Resumo
    Test-TudoT ([ordered]@{ cabecalho = ($cab -match 'completa') -and ($cab -notmatch 'não feita'); finalidade = ($cab -match 'presença'); resumo = ($res -match 'AD completo') }) ("cab={0} || resumo={1}" -f $cab, $res) }
Test-Caso -Id 'Q6.2' -Tipo Reproducao 'Política com consulta AD PARCIAL mais recente que a seleção => o cabeçalho mostra a da política (PARCIAL) com a finalidade ATIVIDADE no AD' {
    Set-ConsultasADT -Selecao (New-PlanoADT -Em 900 -Selecao) -Politicas (New-PlanoADT -Em 980 -Status 'Parcial')
    $cab = Get-CabecalhoADT
    Test-TudoT ([ordered]@{ parcial = ($cab -match 'PARCIAL'); finalidade = ($cab -match 'atividade') }) $cab }
Test-Caso -Id 'Q6.3' -Tipo Regressao 'Nenhuma consulta ao AD nesta execução => "não feita" (nada inferido)' {
    Set-ConsultasADT -Politicas (New-PlanoADT -Em 980 -AD $false)
    (Get-CabecalhoADT) -match 'não feita' }
Test-Caso -Id 'Q6.4' -Tipo Reproducao 'Avaliação MAIS RECENTE sem AD e uma consulta anterior da seleção => o cabeçalho continua mostrando a última CONSULTA (com a idade), e o resumo diz que a última avaliação não consultou o AD' {
    Set-ConsultasADT -Selecao (New-PlanoADT -Em 900 -Selecao) -Politicas (New-PlanoADT -Em 990 -AD $false)
    $cab = Get-CabecalhoADT; $res = (Get-ModeloPoliticasAtual).Resumo
    Test-TudoT ([ordered]@{ cabecalho = ($cab -match 'completa') -and ($cab -match 'presença'); resumo = ($res -match 'AD não consultado') }) ("cab={0} || resumo={1}" -f $cab, $res) }
Test-Caso -Id 'Q6.5' -Tipo Contrato 'Detalhes (opção 7) usam o MESMO contexto do cabeçalho; o modelo da última consulta é PURO e o redesenho não chama coletores' {
    if (-not (Test-FuncaoExiste 'Get-ModeloUltimaConsultaAD')) { return $false }
    Set-ConsultasADT -Selecao (New-PlanoADT -Em 970 -Selecao)
    $cab = Get-CabecalhoADT
    $l = New-Object System.Collections.ArrayList
    Add-LinhasDetalhes -Destino $l -Seguranca $null -Painel (Get-ModeloPainelAtual) -Tentativa $null -SolicitacaoUEFI $null -LogCompleto '' -Largura 160 -Contexto (Get-ModeloCabecalhoAtual).Contexto
    $txt = ((@($l) | ForEach-Object { (Get-TextosSegmentos $_) -join '' }) -join ' ') -replace '\s+', ' '
    foreach ($c in 'Get-CimInstance', 'Get-ItemProperty', 'Get-Service', 'Get-ScheduledTask', 'Get-Tpm') { Set-Mock $c ([scriptblock]::Create("Add-Chamada 'Coleta:$c'; throw 'coleta proibida no redesenho'")) }
    $erro = $null; try { $null = & { Show-TelaPrincipal } 6> $null } catch { $erro = $_.Exception.Message }
    Test-TudoT ([ordered]@{ detalhes = $txt.Contains(($cab -replace '\s+', ' ')); pura = (@($Script:FuncoesPurasTela) -contains 'Get-ModeloUltimaConsultaAD'); semColeta = (-not $erro) -and ((Get-Chamadas 'Coleta:*') -eq 0) }) ("erro={0}" -f $erro) }
}

# =============================================================================
if (Test-Grupo 'Q7') {
Write-Host ''; Write-Host '=== Q7 — ARGUMENTOS DO BENCHMARK VALIDADOS ANTES DO HARNESS ===' -ForegroundColor Cyan
$Script:FerramentaMedidaT = Join-Path $Script:RaizPacoteT 'Tools\Measure-Desempenho.ps1'
$Script:MotorT = if ($PSVersionTable.PSEdition -eq 'Core') { (Get-Process -Id $PID).Path } else { Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' }
function Invoke-MedidaT { param([string[]]$Argumentos, [string]$Arquivo)
    $enc = [Console]::OutputEncoding
    try {
        [Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)
        $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $Script:FerramentaMedidaT, '-ScriptPath', $ScriptPath) + @($Argumentos)
        if ($Arquivo) { $a += @('-ArquivoResultado', $Arquivo) }
        $saida = @(& $Script:MotorT @a 2>&1 | ForEach-Object { "$_" })
        return [pscustomobject]@{ Codigo = $LASTEXITCODE; Saida = ($saida -join "`n") }
    } finally { [Console]::OutputEncoding = $enc } }
function New-ArqMedidaT { Join-Path $Script:H.TmpBase ('medida-{0}.json' -f [guid]::NewGuid().ToString('N').Substring(0, 8)) }
Test-Caso -Id 'Q7.1' -Tipo Reproducao '-Quantidades abc -Cenarios Misto -SomenteInvariantes => código 2 (argumentos), NENHUM arquivo de medição publicado' {
    $arq = New-ArqMedidaT; $r = Invoke-MedidaT -Argumentos @('-Quantidades', 'abc', '-Cenarios', 'Misto', '-SomenteInvariantes') -Arquivo $arq
    Test-TudoT ([ordered]@{ codigo = ($r.Codigo -eq 2); semArquivo = (-not [IO.File]::Exists($arq)); mensagem = ($r.Saida -match 'abc') }) ("código {0}: {1}" -f $r.Codigo, (($r.Saida -split "`n") | Select-Object -Last 2) -join ' / ') }
Test-Caso -Id 'Q7.2' -Tipo Reproducao 'Quantidade vazia, zero, overflow, lista MISTA, dígitos não ASCII; cenário inexistente ou vazio; repetições não positivas => cada um código 2 e nenhum arquivo' {
    $casos = [ordered]@{
        vazia = @('-Quantidades', ' ', '-Cenarios', 'Misto'); zero = @('-Quantidades', '0', '-Cenarios', 'Misto'); overflow = @('-Quantidades', '99999999999', '-Cenarios', 'Misto')
        mista = @('-Quantidades', '10,abc', '-Cenarios', 'Misto'); unicode = @('-Quantidades', ([string][char]0xFF11 + [string][char]0xFF10), '-Cenarios', 'Misto')
        cenario = @('-Quantidades', '10', '-Cenarios', 'Inexistente'); cenarioVazio = @('-Quantidades', '10', '-Cenarios', ' ')
        repeticoes = @('-Quantidades', '10', '-Cenarios', 'Misto', '-Repeticoes', '0'); repFluxo = @('-Quantidades', '10', '-Cenarios', 'Misto', '-RepeticoesFluxo', '-1') }
    $ruim = @()
    foreach ($k in $casos.Keys) { $arq = New-ArqMedidaT; $r = Invoke-MedidaT -Argumentos (@($casos[$k]) + @('-SomenteInvariantes')) -Arquivo $arq
        if ($r.Codigo -ne 2 -or [IO.File]::Exists($arq)) { $ruim += ('{0}: código {1}, arquivo {2}' -f $k, $r.Codigo, [IO.File]::Exists($arq)) } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'Q7.3' -Tipo Positivo 'Controle: -Quantidades 10 -Cenarios Misto -SomenteInvariantes => código 0, um resultado com as travas aprovadas e o código medido registrado' {
    $arq = New-ArqMedidaT; $r = Invoke-MedidaT -Argumentos @('-Quantidades', '10', '-Cenarios', 'Misto', '-SomenteInvariantes') -Arquivo $arq
    $j = if ([IO.File]::Exists($arq)) { [IO.File]::ReadAllText($arq) | ConvertFrom-Json } else { $null }
    Test-TudoT ([ordered]@{ codigo = ($r.Codigo -eq 0); resultado = $j -and (@($j.Resultados).Count -eq 1) -and (@($j.Resultados | Where-Object { $_.Invariantes.Aprovado -ne $true }).Count -eq 0); hash = $j -and ("$($j.CodigoMedido.CodigoSha256)" -match '^[0-9A-F]{64}$') }) ("código {0}" -f $r.Codigo) }
Test-Caso -Id 'Q7.4' -Tipo Reproducao 'Identidade do módulo medido no PACOTE: o hash vem do CORPO recalculado de cada região — corpo alterado com o cabeçalho preservado é DETECTADO (nunca aceito pelo cabeçalho)' {
    $tk = $null; $er = $null; $ast = [System.Management.Automation.Language.Parser]::ParseFile($Script:FerramentaMedidaT, [ref]$tk, [ref]$er)
    $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Get-IdentidadeModuloMedidaT' }, $true)
    if (-not $f) { return $false }
    . ([scriptblock]::Create($f.Extent.Text))
    $raiz = Join-Path $Script:H.TmpBase ('pacote-falso-' + [guid]::NewGuid().ToString('N').Substring(0, 6)); $dir = Join-Path $raiz 'Modulo\ManutencaoWindows'
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dir -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $raiz 'Manutencao-Windows.ps1'), "# entrada falsa`r`n")
    $corpoOk = "function A { 1 }"; $corpoMudado = "function A { 2 }"
    $hOk = Get-Sha256BytesT ([Text.Encoding]::UTF8.GetBytes($corpoOk))
    [IO.File]::WriteAllText((Join-Path $dir 'ManutencaoWindows.psm1'), ("# bundle falso`r`n#region 01-A.ps1 sha256={0}`r`n{1}`r`n#endregion 01-A.ps1`r`n" -f $hOk, $corpoMudado))
    $id = Get-IdentidadeModuloMedidaT -Entrada (Join-Path $raiz 'Manutencao-Windows.ps1')
    $hMud = Get-Sha256BytesT ([Text.Encoding]::UTF8.GetBytes($corpoMudado))
    Test-TudoT ([ordered]@{ corpo = ("$($id['01-A.ps1'])" -eq $hMud); naoCabecalho = ("$($id['01-A.ps1'])" -ne $hOk) }) ("identidade {0}" -f "$($id['01-A.ps1'])".Substring(0, [Math]::Min(12, "$($id['01-A.ps1'])".Length))) }
}

# =============================================================================
# leitura do operador com FIM DA ENTRADA: Read-Host devolve $null (EOF) nos dois motores. Fila de OBJETOS ($null incluso);
# fila vazia => mais um $null; leitura além do limite => exceção (detecta laço que repete a pergunta depois do fim da entrada)
function Set-LeiturasT { param([object[]]$R = @(), [int]$Limite = 6)
    $Script:FilaLeituraT = New-Object System.Collections.Queue; foreach ($x in @($R)) { $Script:FilaLeituraT.Enqueue($x) }
    $Script:LeiturasT = 0; $Script:LimiteLeiturasT = $Limite
    Set-Mock 'Read-Host' { param($Prompt) $Script:LeiturasT++; Add-Chamada 'Leitura'
        if ($Script:LeiturasT -gt $Script:LimiteLeiturasT) { throw 'LACO: a pergunta foi repetida depois do fim da entrada' }
        if ($Script:FilaLeituraT.Count) { return $Script:FilaLeituraT.Dequeue() }; return $null } }
function Invoke-MenuEofT { param([scriptblock]$Menu, [object[]]$Leituras = @())
    Reset-Cenario; Set-LeiturasT -R $Leituras
    Set-Mock 'Invoke-ComProtecao' { param($Bloco, $Nome) Add-Chamada ('Executou:{0}' -f $Nome) }
    Set-Mock 'Show-TelaPrincipal' { param($Mensagem) $Script:UltimaMensagemT = $Mensagem }
    Set-Mock 'Start-Sleep' { param($Seconds, $Milliseconds) }
    $Script:UltimaMensagemT = $null; $erro = $null
    try { $null = & $Menu 6> $null } catch { $erro = $_.Exception.Message }
    [pscustomobject]@{ Erro = $erro; Leituras = $Script:LeiturasT; Executadas = (Get-Chamadas 'Executou:*'); Log = (Get-LogJ) } }

if (Test-Grupo 'R') {
Write-Host ''; Write-Host '=== R — REFINAMENTOS COMPATÍVEIS (ENCERRAMENTO, ABORTOS, EXCEÇÃO, EOF, ALIAS DO LOG) ===' -ForegroundColor Cyan
Test-Caso -Id 'R1' -Tipo Reproducao 'TODOS os alvos abortados: código 4 e SUCESSO PARCIAL (legado), zero efeitos; o relatório diz "EXECUÇÃO ENCERRADA" (nunca "OPERAÇÃO CONCLUÍDA") e "1 preservado" no resumo de efeitos' {
    $r = Invoke-PoliticaContaT 'TodosAbortados'
    $prim = @($r.Console -split "`n" | Where-Object { $_ -match 'ENCERRADA|CONCLUÍDA' }) | Select-Object -First 1
    Test-TudoT ([ordered]@{ legado = ("$($r.Status)" -eq 'SUCESSO PARCIAL') -and ([int]$r.Codigo -eq 4); zero = ($r.Mut -eq 0) -and ([int]$r.Contadores.Removidos -eq 0)
        cabecalho = ("$prim" -match 'EXECUÇÃO ENCERRADA — SUCESSO PARCIAL') -and ($r.Console -notmatch 'OPERAÇÃO CONCLUÍDA'); efeitos = ($r.Console -match '1 preservado') -and ($r.Console -match '0 removido') }) ("1ª linha: {0}" -f "$prim".Trim()) }
Test-Caso -Id 'R2' -Tipo Reproducao 'Remoção confirmada: SUCESSO, código 0 e o MESMO cabeçalho neutro "EXECUÇÃO ENCERRADA — SUCESSO" (o status continua no cabeçalho e na linha Resultado)' {
    $r = Invoke-PoliticaContaT 'Removido'
    ("$($r.Status)" -eq 'SUCESSO') -and ([int]$r.Codigo -eq 0) -and ($r.Console -match 'EXECUÇÃO ENCERRADA — SUCESSO') -and ($r.Console -match 'Resultado \.+: \[OK\] SUCESSO') }
Test-Caso -Id 'R3' -Tipo Regressao 'Exceção do executor ANTES do resultado tipado: nada aprovado nem removido — ação "Não removido (...)", revalidação NaoRegistrada, 1 falha, módulo FALHOU sem efeito' {
    $r = Invoke-PoliticaContaT 'ExcecaoAntes'
    Test-TudoT ([ordered]@{ acao = ("$($r.Item.Acao)" -like 'Não removido*'); revalidacao = ("$($r.Item.Revalidacao)" -eq 'NaoRegistrada'); contadores = ([int]$r.Contadores.Removidos -eq 0) -and ([int]$r.Contadores.Falhas -eq 1)
        modulo = ("$($r.Modulo.Status)" -eq 'FALHOU') -and ("$($r.Modulo.Efeito)" -eq 'Nenhum') }) ("ação={0} rev={1} módulo={2}/{3}" -f $r.Item.Acao, $r.Item.Revalidacao, $r.Modulo.Status, $r.Modulo.Efeito) }
Test-Caso -Id 'R4' -Tipo Reproducao 'Menu Técnico e menu Doméstico: FIM DA ENTRADA (Read-Host $null) fecha o menu sem executar opção, sem erro e sem repetir a pergunta; o log registra o fim da entrada' {
    $t = Invoke-MenuEofT { Show-MenuTecnico }
    $d = Invoke-MenuEofT { Show-MenuDomestico }
    Test-TudoT ([ordered]@{ tecnico = (-not $t.Erro) -and ($t.Leituras -eq 1) -and ($t.Executadas -eq 0) -and ($t.Log -match 'fim da entrada')
        domestico = (-not $d.Erro) -and ($d.Leituras -eq 1) -and ($d.Executadas -eq 0) }) ("técnico: {0} leitura(s), erro {1} | doméstico: {2} leitura(s), erro {3}" -f $t.Leituras, $t.Erro, $d.Leituras, $d.Erro) }
Test-Caso -Id 'R5' -Tipo Reproducao 'Configurações (opção 10): fim da entrada no menu e em cada pergunta interna (itens 2, 5, 11 e 19) cancela SEM alterar nada, sem exceção e sem laço' {
    $ruim = @()
    foreach ($seq in @(, @($null)) + @(, @('2', $null)) + @(, @('5', $null)) + @(, @('11', $null)) + @(, @('19', $null))) {
        Reset-Cenario; $antes = ($Script:Config | ConvertTo-Json -Depth 4 -Compress); $simAntes = $Script:Estado.Simulacao
        $r = Invoke-MenuEofT { Show-Configuracoes } -Leituras $seq
        $depois = ($Script:Config | ConvertTo-Json -Depth 4 -Compress)
        if ($r.Erro -or $depois -ne $antes -or $Script:Estado.Simulacao -ne $simAntes -or $r.Leituras -gt ($seq.Count + 1)) { $ruim += ('[{0}]: erro={1} alterou={2} leituras={3}' -f (($seq | ForEach-Object { if ($null -eq $_) { 'EOF' } else { $_ } }) -join ','), $r.Erro, ($depois -ne $antes), $r.Leituras) } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'R6' -Tipo Regressao 'Entrada válida continua valendo: "７" (largura total) é opção INVÁLIDA (nada executa) e "0" sai; submenu das políticas com fim da entrada volta (como ENTER)' {
    $t = Invoke-MenuEofT { Show-MenuTecnico } -Leituras @(([string][char]0xFF17), '0'); $msgT = "$($Script:UltimaMensagemT)"
    $p = Invoke-MenuEofT { Show-MenuPoliticas }
    Test-TudoT ([ordered]@{ invalida = (-not $t.Erro) -and ($t.Executadas -eq 0) -and ($t.Leituras -eq 2) -and ($msgT -match 'Opção inválida'); politicas = (-not $p.Erro) -and ($p.Leituras -eq 1) -and ($p.Executadas -eq 0) }) ("técnico: {0} leitura(s), mensagem '{2}' | políticas: {1}" -f $t.Leituras, $p.Leituras, $msgT) }
Test-Caso -Id 'R7' -Tipo Reproducao 'Seletor sem backup e seleção de alvos: fim da entrada CANCELA (nada removido, nenhuma confirmação pedida) em vez de repetir a tela' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT; Set-OperadorT; Set-LeiturasT -R @()
    $erro = $null; try { & { Invoke-SelecaoSemBackup -Origem 'Menu' } *> $null } catch { $erro = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    $sel = $Script:LeiturasT
    Reset-Cenario; Set-LeiturasT -R @(); Set-OperadorT
    $u = @([pscustomobject]@{ Nome = 'x'; SID = $SID_A; Estado = 'Autorizado'; Selecionado = $false; Regra = 'Local180'; Backup = 'Obrigatorio' })
    $erro2 = $null; $res = 'nao-chamado'
    try { $res = & { Show-UserSelection -Usuarios $u -Plano ([pscustomobject]@{ Itens = $u; Contadores = (Get-ContadoresPlano $u) }) } 6> $null } catch { $erro2 = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    Test-TudoT ([ordered]@{ seletor = (-not $erro) -and ($sel -le 2) -and ((Get-Mut) -eq 0); selecao = (-not $erro2) -and ($null -eq $res) -and ($Script:LeiturasT -eq 1) }) ("seletor: {0} leitura(s) {1} | seleção: {2} leitura(s) {3}" -f $sel, $erro, $Script:LeiturasT, $erro2) }
function Import-ConfigT { param([string]$Json, [switch]$Corporativo)
    $arq = Join-Path $Script:H.TmpBase ('cfg-{0}.json' -f [guid]::NewGuid().ToString('N').Substring(0, 8)); [IO.File]::WriteAllText($arq, $Json, (New-Object Text.UTF8Encoding $false))
    $modo = $Script:Estado.ModoEfetivo; $Script:Estado.ModoEfetivo = $(if ($Corporativo) { 'Corporativo' } else { 'Interativo' })
    try { Import-AppConfig -Caminho $arq } finally { $Script:Estado.ModoEfetivo = $modo } }
Test-Caso -Id 'R8' -Tipo Reproducao 'Alias legado TamanhoMaximoLogMB INVÁLIDO ("abc", 99999, 10.5, null) nunca vira o valor da chave canônica: LimiteDetalhamentoLogMB continua o padrão ([int] 10), com o erro de sempre' {
    $ruim = @()
    foreach ($v in '"abc"', '99999', '10.5', 'null') {
        $r = Import-ConfigT ('{{"VersaoConfig":2,"TamanhoMaximoLogMB":{0}}}' -f $v); $x = $r.Config['LimiteDetalhamentoLogMB']
        if (-not ($x -is [int]) -or $x -ne 10 -or @($r.Erros).Count -lt 1) { $ruim += ('{0} => {1} ({2}), erros {3}' -f $v, $x, $(if ($null -ne $x) { $x.GetType().Name } else { 'null' }), @($r.Erros).Count) } }
    $c = Import-ConfigT '{"VersaoConfig":2,"TamanhoMaximoLogMB":20,"LimiteDetalhamentoLogMB":"x"}'; $xc = $c.Config['LimiteDetalhamentoLogMB']
    if (-not ($xc -is [int]) -or $xc -ne 10) { $ruim += ('canônica inválida + alias 20 => {0}' -f $xc) }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'R9' -Tipo Regressao 'Alias VÁLIDO preservado: só o alias (20) aplica 20 com o aviso de sempre; iguais (20/20) sem aviso de conflito; diferentes (20/30) => canônica no Interativo e ERRO no Corporativo' {
    $a = Import-ConfigT '{"VersaoConfig":2,"TamanhoMaximoLogMB":20}'
    $b = Import-ConfigT '{"VersaoConfig":2,"TamanhoMaximoLogMB":20,"LimiteDetalhamentoLogMB":20}'
    $c = Import-ConfigT '{"VersaoConfig":2,"TamanhoMaximoLogMB":20,"LimiteDetalhamentoLogMB":30}'
    $d = Import-ConfigT '{"VersaoConfig":2,"TamanhoMaximoLogMB":20,"LimiteDetalhamentoLogMB":30}' -Corporativo
    Test-TudoT ([ordered]@{ alias = ($a.Config['LimiteDetalhamentoLogMB'] -eq 20) -and (@($a.Avisos) -match 'alias legado').Count -and (@($a.Erros).Count -eq 0) -and ($a.Config['TamanhoMaximoLogMB'] -eq 20)
        iguais = ($b.Config['LimiteDetalhamentoLogMB'] -eq 20) -and (-not (@($b.Avisos) -match 'valores diferentes').Count)
        interativo = ($c.Config['LimiteDetalhamentoLogMB'] -eq 30) -and (@($c.Avisos) -match 'prevalece').Count -and (@($c.Erros).Count -eq 0)
        corporativo = (@($d.Erros) -match 'ambíguo').Count -gt 0 }) }
}

# =============================================================================
if (Test-Grupo 'P') {
Write-Host ''; Write-Host '=== P — PAINEL E RELATÓRIO (RESUMO DE EFEITOS, FILTROS, IMPRESSÃO, 80x25, README) ===' -ForegroundColor Cyan
$Script:FxT = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxT[$f.Nome] = $f }
function Get-TelaP { param([string]$Nome, [int]$L = 80, [int]$A = 25, [hashtable]$Config = @{})
    Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; foreach ($k in $Config.Keys) { $Script:Config[$k] = $Config[$k] }
    Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu (Get-ModeloMenuAtual) -Largura $L -Altura $A -Politicas (Get-ModeloPoliticasAtual) }
function Get-TextoTelaP { param($Tela) ((@($Tela.Linhas) | ForEach-Object { (Get-TextosSegmentos $_) -join '' }) -join "`n") }
Test-Caso -Id 'P1' -Tipo Reproducao '80x25 com JSON e HTML ligados: um indicador CURTO do relatório final continua visível (antes só aparecia com o rodapé completo); a tela cabe e as opções 0–14 continuam (7.3.6+: com as opções 15 e 16 o renderizador antigo precisa de 26 linhas — em 80x25 passa da janela COM o aviso "Janela com 25 linhas … amplie para 26 linhas ou mais"; em 80x26 cabe; o indicador e as opções 0–16, cada uma uma vez, nas duas alturas; 8.0.0+: com 17, 18 e 19, 29 linhas — em 80x25 e 80x28 passa da janela com o aviso, em 80x29 cabe)' {
    $nome = @($Script:FxT.Keys | Sort-Object)[0]
    $t = Get-TelaP $nome 80 25 @{ GerarRelatorioJson = $true; GerarRelatorioHtml = $true }
    $txt = Get-TextoTelaP $t; $ops = @(Get-OpcoesMenuTela -Linhas @($t.Linhas))
    if ($Script:Desde800) {
        # 8.0.0+: com 17, 18 e 19 (três linhas a mais) o renderizador antigo precisa de 29 linhas neste caso (medido): em 80x25 passa
        # da janela COM o aviso "amplie para 29 linhas ou mais"; em 80x28 ainda passa; em 80x29 cabe; o indicador curto e as opções
        # 0–19, cada uma uma vez, em 25 e em 29
        $cfgT = @{ GerarRelatorioJson = $true; GerarRelatorioHtml = $true }
        $t28 = Get-TelaP $nome 80 28 $cfgT; $t29 = Get-TelaP $nome 80 29 $cfgT
        $txt29 = Get-TextoTelaP $t29; $ops29 = @(Get-OpcoesMenuTela -Linhas @($t29.Linhas)); $opsEspT = @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath) -join ','
        return (Test-TudoT ([ordered]@{ indicador = ($txt -match 'JSON\+HTML|JSON \+ HTML') -and ($txt29 -match 'JSON\+HTML|JSON \+ HTML')
            excede25 = [bool]$t.Excede -and ($txt -match 'Janela com 25 linhas: o início da tela rolou') -and ($txt -match 'amplie para 29 linhas ou mais'); excede28 = [bool]$t28.Excede
            cabe29 = (-not $t29.Excede) -and ((@($t29.Linhas).Count + 1) -le 29)
            opcoes = ((@($ops | ForEach-Object { [int]$_.Numero } | Sort-Object) -join ',') -eq $opsEspT) -and ((@($ops29 | ForEach-Object { [int]$_.Numero } | Sort-Object) -join ',') -eq $opsEspT) }) ("fixtura {0}, opções {1}/{2}, excede {3}/{4}/{5}" -f $nome, $ops.Count, $ops29.Count, $t.Excede, $t28.Excede, $t29.Excede))
    }
    if ($Script:Desde736) {
        # 7.3.6+: duas linhas a mais no menu (15 e 16): o renderizador antigo (sem chamador no produto desde a 7.3.3; a tela real
        # pagina) passa a precisar de 26 linhas no nível máximo — exato: em 80x25 passa da janela COM o aviso da altura que falta;
        # em 80x26 cabe; nas duas, o indicador curto e as opções 0–16, cada uma uma vez
        $t26 = Get-TelaP $nome 80 26 @{ GerarRelatorioJson = $true; GerarRelatorioHtml = $true }
        $txt26 = Get-TextoTelaP $t26; $ops26 = @(Get-OpcoesMenuTela -Linhas @($t26.Linhas)); $opsEspT = @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath) -join ','
        return (Test-TudoT ([ordered]@{ indicador = ($txt -match 'JSON\+HTML|JSON \+ HTML') -and ($txt26 -match 'JSON\+HTML|JSON \+ HTML')
            excede25 = [bool]$t.Excede -and ($txt -match 'Janela com 25 linhas: o início da tela rolou') -and ($txt -match 'amplie para 26 linhas ou mais'); cabe26 = (-not $t26.Excede)
            opcoes = ((@($ops | ForEach-Object { [int]$_.Numero } | Sort-Object) -join ',') -eq $opsEspT) -and ((@($ops26 | ForEach-Object { [int]$_.Numero } | Sort-Object) -join ',') -eq $opsEspT) }) ("fixtura {0}, opções {1}/{2}, excede {3}/{4}" -f $nome, $ops.Count, $ops26.Count, $t.Excede, $t26.Excede))
    }
    Test-TudoT ([ordered]@{ indicador = ($txt -match 'JSON\+HTML|JSON \+ HTML'); cabe = (-not $t.Excede); opcoes = ($ops.Count -ge 15) }) ("fixtura {0}, opções {1}" -f $nome, $ops.Count) }
Test-Caso -Id 'P2' -Tipo Regressao '80x25 com o relatório DESLIGADO: nenhum indicador novo ocupa linha; 120x40 mantém a linha completa do relatório (7.10)' {
    $nome = @($Script:FxT.Keys | Sort-Object)[0]
    # Refino 7.3: a fixture DESLIGADO explicita ambas as flags, pois HTML agora liga por padrao.
    $a = Get-TextoTelaP (Get-TelaP $nome 80 25 @{ GerarRelatorioJson = $false; GerarRelatorioHtml = $false }); $b = Get-TextoTelaP (Get-TelaP $nome 120 40 @{ GerarRelatorioJson = $true; GerarRelatorioHtml = $false })
    ($a -notmatch 'JSON\+HTML') -and ($b -match 'Relatório final: JSON ao sair') }
function Get-HtmlJaAusenteT { $r = Invoke-PoliticaContaT 'JaAusente'; $r.Html }
Test-Caso -Id 'P3' -Tipo Reproducao 'HTML: resumo "Efeitos desta execução" (novos, já ausentes, preservados, desconhecidos); filtros por ATENÇÃO e por NATUREZA, com o grupo "Já ausentes"; linhas com data-natureza (valor fixo)' {
    $h = Get-HtmlJaAusenteT
    Test-TudoT ([ordered]@{ resumo = ($h -match 'Efeitos desta execução') -and ($h -match 'Já ausentes'); filtroJa = ($h -match 'data-filtro="jaausente"')
        natureza = ($h -match 'data-filtro-natureza="real"') -and ($h -match 'data-filtro-natureza="simulada"') -and ($h -match 'data-natureza="(real|simulada|leitura)"') }) }
Test-Caso -Id 'P4' -Tipo Reproducao 'HTML: impressão completa e VOLTA dos detalhes (afterprint restaura os <details> que estavam fechados); o script continua fixo e autorizado pelo hash da CSP' {
    $h = Get-HtmlJaAusenteT
    $csp = [regex]::Match($h, "script-src 'sha256-([^']+)'").Groups[1].Value
    $js = [regex]::Match($h, '(?s)<script>(.*?)</script>').Groups[1].Value
    $sha = [Security.Cryptography.SHA256]::Create(); $hj = [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($js))); $sha.Dispose()
    Test-TudoT ([ordered]@{ afterprint = ($js -match 'afterprint'); beforeprint = ($js -match 'beforeprint'); hash = ($csp -and $csp -eq $hj); semExterno = ($h -notmatch '<script[^>]+src=') -and ($h -notmatch 'https?://') }) }
Test-Caso -Id 'P5' -Tipo Regressao 'HTML sem JavaScript: filtros ocultos (só com a classe js), todas as linhas visíveis; nome do alvo com marcação é ESCAPADO; impressão mostra todas as linhas' {
    Reset-Cenario
    $it = [pscustomobject]@{ Nome = '<img src=x onerror=alert(1)>'; SID = $SID_L; Tipo = 'Local'; SemPerfil = $false; Caminho = 'C:\Users\x'; Regra = 'Local180'; Estado = 'Autorizado'; Acao = 'Removido'; Motivos = @(); PosCondicao = [pscustomobject]@{ Completa = $true } }
    $p = [pscustomobject]@{ Escopo = 'Local180'; Modo = 'Remocao'; Origem = 'Teste'; Itens = @($it); Contadores = (Get-ContadoresPlano @($it)); StatusConsultaAD = 'NaoConsultada'; ADConsultado = $false; ColetadaEmSeg = 1 }
    Add-PlanoHistorico -Plano $p; $Script:Estado.StatusFinal = 'SUCESSO'; $Script:Estado.ExitCodeFinal = 0
    $h = ConvertTo-RelatorioHtml -Snapshot (New-SnapshotExecucao)
    ($h -match '\.filtros\{display:none') -and ($h -match '\.js \.filtros\{display:flex') -and ($h -notmatch '<img src=x') -and ($h -match '&lt;img src=x') -and ($h -match 'tr\[data-grupo\]\{display:table-row!important') }
Test-Caso -Id 'P6' -Tipo Reproducao 'JSON: MetricasSessao.Efeitos (RemovidosNovos, JaAusentes, Preservados, Desconhecidos, Simulados) e cada alvo do histórico com a projeção (Categoria/Efeito/Preservacao); campos legados intactos; esquema 5 (7.3.7+: 6 — aqui só o número; que o 6 apenas ACRESCENTA a chave Equipamento, a R2 da Equipamento737 confere)' {
    $r = Invoke-PoliticaContaT 'JaAusente'; $j = $r.Json; $ef = $j.MetricasSessao.Efeitos
    $alvo = @(@($j.HistoricoPoliticas) | ForEach-Object { @($_.Itens) }) | Select-Object -First 1
    # 7.3.7+: o esquema esperado vem dos acréscimos do Harness (Get-AcrescimosContrato); antes da 7.3.7, 5
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath; $esqT = if ($null -ne $acrT.EsquemaSnapshot) { [int]$acrT.EsquemaSnapshot } else { 5 }
    Test-TudoT ([ordered]@{ efeitos = $ef -and ([int]$ef.RemovidosNovos -eq 0) -and ([int]$ef.JaAusentes -eq 1) -and ($null -ne $ef.Preservados) -and ($null -ne $ef.Desconhecidos) -and ($null -ne $ef.Simulados)
        projecao = $alvo -and $alvo.PSObject.Properties['Projecao'] -and ("$($alvo.Projecao.Categoria)" -eq 'JaAusente')
        legado = $alvo -and ("$($alvo.Acao)" -eq 'Já ausente') -and $j.Contains('Metricas') -and $j.Metricas.Contains('UsuariosExcluidos'); esquema = ([int]$j.Esquema -eq $esqT) }) }
Test-Caso -Id 'P7' -Tipo Contrato 'README começa pela estrutura ATUAL: 39 regiões, nove exportações, 67 chaves e o índice Operação / Desenvolvimento / QA, antes de qualquer seção histórica (7.3.6+: 43 regiões e 71 chaves)' {
    $p = Join-Path $Script:RaizPacoteT 'README.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p); $topo = [regex]::Match($t, '(?ms)\A.*?(?=^## 0\.)').Value
    # 7.3.6+: a estrutura atual conta as partes e as chaves que os releases seguintes acrescentaram (Get-AcrescimosContrato, do Harness);
    # antes da 7.3.6, 39 regiões e 67 chaves
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath; $nRegT = 39 + @($acrT.Partes).Count; $nChT = 67 + @($acrT.Chaves).Count
    Test-TudoT ([ordered]@{ regioes = ($topo -match ('{0} regiões' -f $nRegT)); exportacoes = ($topo -match 'nove exportações|9 exportações'); chaves = ($topo -match ('{0} chaves' -f $nChT)); indice = ($topo -match 'Operação') -and ($topo -match 'Desenvolvimento') -and ($topo -match '\bQA\b') }) }
}

# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.10.1 (424 FUNÇÕES, ASSINATURAS, CONSTANTES E ESTRUTURA) ===' -ForegroundColor Cyan
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
$Script:ImpressaoT = $null
$arqImp = Join-Path $raizTestes 'impressao-funcoes-v7.10.1.json'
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
$Script:DeclT = if ($Script:AlteracoesDeclaradasPorVersao.Contains('7.11.0')) { $Script:AlteracoesDeclaradasPorVersao['7.11.0'] } else { [ordered]@{} }
# 7.11.1 — como nas suítes 780–7101: a lista PRÓPRIA continua exata; as declarações das versões POSTERIORES só desculpam mudanças
$Script:PostT = Get-AlteracoesPosteriores -Versao '7.11.0'
Test-Caso -Id 'V1' -Tipo Contrato 'As 424 funções da 7.10.1 existem (inclusive a ANINHADA New-DefNavegador e Confirm-PoliticaInativosAD); nenhuma removida ou renomeada' {
    if (-not $Script:ImpressaoT) { return $false }
    $atual = Get-TextosFuncoesT; $faltam = @($Script:ImpressaoT.Funcoes.PSObject.Properties.Name | Where-Object { -not $atual.ContainsKey($_) })
    $aninhada = @(Get-AstFuncoesT | Where-Object { $_.Name -eq 'New-DefNavegador' } | Where-Object { $p = $_.Parent; $ok = $false; while ($p) { if ($p -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $ok = $true; break }; $p = $p.Parent }; $ok }).Count
    if ($faltam.Count) { Write-Host ('      faltam: {0}' -f ($faltam -join ',')) -ForegroundColor Yellow }
    ([int]$Script:ImpressaoT.Total -eq 424) -and ($faltam.Count -eq 0) -and ($aninhada -ge 1) -and $atual.ContainsKey('Confirm-PoliticaInativosAD') }
Test-Caso -Id 'V2' -Tipo Contrato 'Funções da 7.10.1 alteradas = EXATAMENTE as declaradas para a 7.11.0 (e as das versões posteriores), cada uma com motivo; assinaturas alteradas só entre as declaradas' {
    if (-not $Script:ImpressaoT -or $Script:DeclT.Count -eq 0) { return $false }
    $atual = Get-TextosFuncoesT; $assin = Get-AssinaturasT; $mudaram = @(); $assinMud = @()
    foreach ($p in $Script:ImpressaoT.Funcoes.PSObject.Properties) { if ($atual.ContainsKey($p.Name) -and (Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name } }
    foreach ($p in $Script:ImpressaoT.Assinaturas.PSObject.Properties) { if ($assin.ContainsKey($p.Name) -and $assin[$p.Name] -ne $p.Value) { $assinMud += $p.Name } }
    $naoDecl = @($mudaram | Where-Object { -not $Script:DeclT.Contains($_) -and -not $Script:PostT.Contains($_) }); $semMud = @($Script:DeclT.Keys | Where-Object { $mudaram -notcontains $_ })
    $semMotivo = @($Script:DeclT.Keys | Where-Object { -not "$($Script:DeclT[$_])".Trim() }); $assinNaoDecl = @($assinMud | Where-Object { -not $Script:DeclT.Contains($_) -and -not $Script:PostT.Contains($_) })
    if ($naoDecl.Count -or $semMud.Count -or $semMotivo.Count -or $assinNaoDecl.Count) { Write-Host ('      sem declaração: {0} | declaradas sem mudança: {1} | sem motivo: {2} | assinatura sem declaração: {3}' -f ($naoDecl -join ','), ($semMud -join ','), ($semMotivo -join ','), ($assinNaoDecl -join ',')) -ForegroundColor Yellow }
    ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) -and ($semMotivo.Count -eq 0) -and ($assinNaoDecl.Count -eq 0) }
Test-Caso -Id 'V3' -Tipo Contrato 'Funções NOVAS da 7.11.0 = exatamente as declaradas (auxiliares puros com contexto explícito); nenhuma removida (7.12.0: e as novas DECLARADAS por versões posteriores)' {
    if (-not $Script:ImpressaoT) { return $false }
    $antigas = @($Script:ImpressaoT.Funcoes.PSObject.Properties.Name); $atuais = @((Get-TextosFuncoesT).Keys)
    $decl = if ($Script:FuncoesNovasPorVersao.Contains('7.11.0')) { $Script:FuncoesNovasPorVersao['7.11.0'] } else { [ordered]@{} }
    # 7.12.0 — as novas de versões POSTERIORES também são aceitas, só se DECLARADAS (o mesmo padrão das suítes 780–7101); as da 7.11.0 continuam exatas
    $novasPost = Get-FuncoesNovasPosteriores -Versao '7.11.0'
    $novas = @($atuais | Where-Object { $antigas -notcontains $_ }); $removidas = @($antigas | Where-Object { $atuais -notcontains $_ })
    $naoDecl = @($novas | Where-Object { -not $decl.Contains($_) -and -not $novasPost.Contains($_) }); $declInex = @($decl.Keys | Where-Object { $novas -notcontains $_ })
    if ($naoDecl.Count -or $declInex.Count -or $removidas.Count) { Write-Host ('      novas sem declaração: {0} | declaradas inexistentes: {1} | removidas: {2}' -f ($naoDecl -join ','), ($declInex -join ','), ($removidas -join ',')) -ForegroundColor Yellow }
    ($decl.Count -ge 1) -and ($naoDecl.Count -eq 0) -and ($declInex.Count -eq 0) -and ($removidas.Count -eq 0) }
Test-Caso -Id 'V4' -Tipo Contrato 'Constantes do módulo: alteradas e novas exatamente as declaradas para a 7.11.0; nenhuma removida' {
    if (-not $Script:ImpressaoT -or -not $Script:AtribuicoesPorVersao.Contains('7.11.0')) { return $false }
    $decl = $Script:AtribuicoesPorVersao['7.11.0']
    # Como V2 e as suites posteriores: alteracoes de sucessores so se explicitamente declaradas.
    $post = Get-AtribuicoesPosteriores -Versao '7.11.0'
    $atual = Get-TextosAtribuicoesT; $faltam = @(); $mudaram = @()
    foreach ($p in $Script:ImpressaoT.Atribuicoes.PSObject.Properties) { if (-not $atual.Contains($p.Name)) { $faltam += $p.Name } elseif ((Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name } }
    $doBundle = @('$Script:ModuloEmpacotado', '$Script:ArquivosEmpacotados')
    $novas = @($atual.Keys | Where-Object { -not $Script:ImpressaoT.Atribuicoes.PSObject.Properties[$_] -and $doBundle -notcontains $_ })
    $tocadas = @($mudaram + $novas)
    $naoDecl = @($tocadas | Where-Object { -not $decl.Contains($_) -and -not $post.Contains($_) }); $semMud = @($decl.Keys | Where-Object { $tocadas -notcontains $_ })
    if ($faltam.Count -or $naoDecl.Count -or $semMud.Count) { Write-Host ('      faltam: {0} | sem declaração: {1} | declaradas sem mudança: {2}' -f ($faltam -join ','), ($naoDecl -join ','), ($semMud -join ',')) -ForegroundColor Yellow }
    ($faltam.Count -eq 0) -and ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) }
Test-Caso -Id 'V5' -Tipo Contrato 'Estrutura: os mesmos 39 arquivos da 7.10.1 na mesma ordem de carga; nenhuma parte dividida passa de 600 linhas (7.3.6+: 43 arquivos — os 39 na mesma ordem e, no fim, 25-Rede, 25b-Rede-Acoes-Tela, 26-Impressao e 26b-Impressao-Acoes; o teto de 600 linhas vale também para as quatro)' {
    $psm = [IO.File]::ReadAllText($Script:Psm1T)
    $ordem = if ([IO.Directory]::Exists((Join-Path (Split-Path $Script:Psm1T) 'Privado'))) {
        $bloco = [regex]::Match($psm, '(?s)\$Script:ArquivosModulo\s*=\s*@\((.*?)\)').Groups[1].Value; @([regex]::Matches($bloco, "'([^']+\.ps1)'") | ForEach-Object { $_.Groups[1].Value }) }
        else { @([regex]::Matches($psm, '(?m)^#region (\S+\.ps1) sha256=[0-9A-F]{64}\r?$') | ForEach-Object { $_.Groups[1].Value }) }
    # 7.3.6+: as partes que os releases seguintes acrescentaram (Get-AcrescimosContrato, do Harness) vêm no FIM, na ordem de carga
    # declarada (25-Rede, 25b-Rede-Acoes-Tela, 26-Impressao, 26b-Impressao-Acoes); antes da 7.3.6 nada é acrescentado (os 39 de sempre)
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath; $ordemEsperadaT = @(@($Script:ArquivosModulo7101T) + @($acrT.Partes))
    $igual = (($ordem -join '|') -eq ($ordemEsperadaT -join '|'))
    $partes = @('02-Configuracao.ps1', '02b-Configuracao-Carga.ps1', '02c-Configuracao-Coerencia.ps1', '10-Selecao-Usuarios.ps1', '10d-Backup-Perfil.ps1', '10e-Executor-Exclusao.ps1', '10f-Atalhos-Perfis.ps1',
                '10g-Executor-Etapas.ps1', '10h-Resultado-Exclusao.ps1', '14-Tela-Primitivas.ps1', '14b-Tela-Modelos.ps1', '14c-Tela-Renderizadores.ps1', '14d-Tela-Console.ps1', '14e-Menus.ps1',
                '14f-Tela-Configuracoes.ps1', '14g-Tela-Detalhes.ps1', '20-Snapshot-Relatorio.ps1', '20b-Relatorio-Renderizadores.ps1', '21-Presenca-AD.ps1', '22-Inventario-Perfis.ps1') + @($acrT.Partes)   # 7.3.6+: o teto vale também para as partes novas (nenhuma antes da 7.3.6)
    $grandes = @(foreach ($a in (Get-ArquivosFuncoesModulo -Caminho $ScriptPath)) { $n = [IO.Path]::GetFileName($a); if ($partes -contains $n -and @([IO.File]::ReadAllLines($a)).Count -gt 600) { $n } })
    if (-not $igual -or $grandes.Count) { Write-Host ('      ordem igual: {0} ({1} arquivos; esperados {3}) | grandes: {2}' -f $igual, $ordem.Count, ($grandes -join ','), $ordemEsperadaT.Count) -ForegroundColor Yellow }
    $igual -and ($grandes.Count -eq 0) }
Test-Caso -Id 'V6' -Tipo Contrato 'Inventário público: 9 exportações, 14 parâmetros, 21 tarefas, 11 códigos de saída, 67 chaves, opções 0–14 e Confirm-PoliticaInativosAD com a assinatura da 7.10.1 (7.3.6+: 71 chaves — as 67 e, pelo nome, as quatro da Rede e Impressão — e opções 0–16)' {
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
Write-Host ''; Write-Host '=== A — RELEASE 7.11.0 ===' -ForegroundColor Cyan
Test-Caso -Id 'A1' -Tipo Contrato 'Versão do pacote (7.11.0 ou posterior) COERENTE em todas as fontes: $Script:Versao, manifesto (ModuleVersion; ReleaseNotes -> CHANGELOG da versão, existente), .bat, .ps1 (.NOTES), config.json (_esquema) e config.schema.json; CHANGELOG-v7.11.0.md continua no pacote' {
    $m = Get-ManifestoT; if (-not $m) { return $false }
    # 7.11.1 — antes o literal 7.11.0; agora a versão do pacote, que não pode ser anterior à 7.11.0 (a exigência de coerência é a mesma)
    $v = "$Script:Versao"; $ve = [regex]::Escape($v); $vOk = $false; try { $vOk = (Test-VersaoLinhagem -Versao $v -Minima '7.11.0' -Raiz (Split-Path -Parent $ScriptPath)) } catch { }
    $bat = Join-Path $Script:RaizPacoteT 'Manutencao-Windows.bat'; $cfg = Join-Path $Script:RaizPacoteT 'Config\config.json'; $sch = Join-Path $Script:RaizPacoteT 'Config\config.schema.json'
    $notas = [regex]::Match([IO.File]::ReadAllText($ScriptPath), '(?s)\.NOTES(.*?)#>').Groups[1].Value
    Test-TudoT ([ordered]@{
        script = $vOk; manifesto = ("$($m.ModuleVersion)" -eq $v)
        notas = ("$($m.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT ('CHANGELOG-v{0}.md' -f $v))) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.11.0.md'))
        bat = [IO.File]::Exists($bat) -and ([regex]::Matches([IO.File]::ReadAllText($bat), ('v{0}' -f $ve)).Count -ge 2)
        ps1 = ($notas -match ('Versão \.+: {0}' -f $ve)); config = [IO.File]::Exists($cfg) -and ("$(([IO.File]::ReadAllText($cfg) | ConvertFrom-Json)._esquema)" -match ('v{0}' -f $ve))
        schema = [IO.File]::Exists($sch) -and ("$(([IO.File]::ReadAllText($sch) | ConvertFrom-Json).'$id')" -eq ('manutencao-windows/{0}/config.schema.json' -f $v)) }) }
Test-Caso -Id 'A2' -Tipo Contrato 'Contrato público inalterado desde a 7.10.1 (Compare-Contrato -FalharEmQuebra, só por AST, quando a 7.10.1 está ao lado)' {
    $base = Join-Path (Split-Path $Script:RaizPacoteT) 'Manutencao-Windows-v7.10.1\Manutencao-Windows.ps1'
    $cmp = Join-Path $Script:RaizPacoteT 'Tools\Compare-Contrato.ps1'
    if (-not ([IO.File]::Exists($base) -and [IO.File]::Exists($cmp))) { if ($Detalhado) { Write-Host '      (7.10.1 fora do pacote: V6 confere as contagens)' -ForegroundColor Gray }; return [IO.File]::Exists($cmp) }
    $null = & $cmp -Base $base -Novo $ScriptPath -FalharEmQuebra *> $null
    if ($LASTEXITCODE -ne 0) { Write-Host ('      Compare-Contrato: código {0}' -f $LASTEXITCODE) -ForegroundColor Yellow }
    $LASTEXITCODE -eq 0 }
Test-Caso -Id 'A3' -Tipo Contrato 'CHANGELOG-v7.11.0: Q1–Q7 com causa, correção e evidência; matriz pedido → implementação → teste → limite; mapa de funções; A01–A26; testes antigos alterados; resultados; controle negativo; medições; pacote; NÃO TESTADO; base 7.10.1 identificada' {
    $p = Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.11.0.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p)
    Test-TudoT ([ordered]@{
        q = (@('Q1', 'Q2', 'Q3', 'Q4', 'Q5', 'Q6', 'Q7') | Where-Object { $t -notmatch ('(?m)^### {0}\b' -f $_) }).Count -eq 0
        secoes = (@('Matriz', 'Mapa de funções', 'Aceite', 'Testes antigos alterados', 'Resultados', 'Controle negativo', 'Medições', 'Pacote', 'NÃO TESTADO') | Where-Object { $t -notmatch ('(?m)^## \d+\. {0}' -f [regex]::Escape($_)) }).Count -eq 0
        aceite = (@(1..26 | ForEach-Object { 'A{0:D2}' -f $_ }) | Where-Object { $t -notmatch $_ }).Count -eq 0
        base = ($t -match 'EA426CE9') -and ($t -match $Script:CodigoV7101T.Substring(0, 12)) }) }
Test-Caso -Id 'A4' -Tipo Contrato 'README: título com a versão do pacote (7.11.0 ou posterior) e seção 0.7110 (antes da 0.7101) com as sete correções' {
    $p = Join-Path $Script:RaizPacoteT 'README.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p); $sec = [regex]::Match($t, '(?ms)^## 0\.7110 .*?(?=^## 0\.7101 )').Value
    # 7.11.1 — antes o literal v7.11.0 no título; agora a versão do pacote (não anterior à 7.11.0)
    $tit = [regex]::Match($t, '(?m)^# Manutenção Windows Unificada — v([0-9.]+)\r?$').Groups[1].Value; $titOk = $false; try { $titOk = (Test-VersaoLinhagem -Versao $tit -Minima '7.11.0' -Raiz (Split-Path -Parent $ScriptPath)) -and ($tit -eq "$Script:Versao") } catch { }
    $titOk -and $sec -and ($sec -match 'ProfileList') -and ($sec -match 'Loaded') -and ($sec -match 'RODC') -and ($sec -match 'Já ausente') -and ($sec -match 'preservad') -and ($sec -match 'presença') -and ($sec -match 'Measure-Desempenho') }
Test-Caso -Id 'A5' -Tipo Contrato 'TESTES-MANUAIS: roteiro de laboratório da 7.11.0 (ProfileList com ACL negada, perfil carregado entre a avaliação e o efeito, RODC/tipo desconhecido, conta já ausente, EOF/console real, impressão) com critérios e NÃO TESTADO' {
    $p = Join-Path $raizTestes 'TESTES-MANUAIS.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p); $sec = [regex]::Match($t, '(?ms)^## .*7\.11\.0.*?(?=^## |\z)').Value
    $sec -and ($sec -match 'ProfileList') -and ($sec -match 'carregad') -and ($sec -match 'RODC') -and ($sec -match 'já ausente|Já ausente') -and ($sec -match 'EOF') -and ($sec -match 'impress') -and ($sec -match 'Critério') -and ($sec -match 'NÃO TESTADO') }
Test-Caso -Id 'A6' -Tipo Contrato 'Gate: a suíte 7110 está na lista ÚNICA do gate (Test-RelatorioSuite)' {
    ([IO.File]::ReadAllText((Join-Path $Script:RaizPacoteT 'Tools\Test-RelatorioSuite.ps1')) -match "'Invoke-TestesRevisao7110' = 'Revisao7110'") }
Test-Caso -Id 'A7' -Tipo Contrato 'Medição ANTES desta rodada (Tests\Medidas): o código da 7.10.1 (mesmo SHA-256), 4 cenários x 10/100/600/1000, travas aprovadas, nos dois motores' {
    $dirM = Join-Path $raizTestes 'Medidas'; $ruim = @()
    foreach ($m in 'ps7', 'ps51') {
        $arq = Join-Path $dirM ('medidas-v7.10.1-antes-{0}.json' -f $m)
        if (-not [IO.File]::Exists($arq)) { $ruim += "$m ausente"; continue }
        $j = [IO.File]::ReadAllText($arq) | ConvertFrom-Json; $res = @($j.Resultados)
        $comb = @($res | ForEach-Object { '{0}/{1}' -f $_.Cenario, $_.Alvos } | Sort-Object -Unique)
        if ($comb.Count -ne 16 -or @($res | Where-Object { $_.Invariantes.Aprovado -ne $true }).Count -or $j.SomenteInvariantes -or [int]$j.Repeticoes -lt 5 -or [int]$j.RepeticoesFluxo -lt 3) { $ruim += "$m incompleto" }
        if ("$($j.CodigoMedido.CodigoSha256)" -ne $Script:CodigoV7101T -or "$($j.CodigoMedido.Versao)" -ne '7.10.1') { $ruim += "$m não é o código da 7.10.1" }
        if (-not $(if ($m -eq 'ps7') { "$($j.Ambiente.Edicao)" -eq 'Core' } else { "$($j.Ambiente.Edicao)" -eq 'Desktop' })) { $ruim += "$m motor $($j.Ambiente.Edicao)" } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'A8' -Tipo Contrato 'Inventário de pontos de mutação revisado para a 7.11.0 ou posterior (Tools\pontos-de-mutacao.json): nenhuma mutação nova sem guarda' {
    $p = Join-Path $Script:RaizPacoteT 'Tools\pontos-de-mutacao.json'; if (-not [IO.File]::Exists($p)) { return $false }
    # 7.11.1 — antes o literal 7.11.0; o inventário é revisado a cada versão (Test-Pacote recusa ponto novo ou obsoleto)
    $v = "$(([IO.File]::ReadAllText($p) | ConvertFrom-Json).Versao)"; $ok = $false; try { $ok = (Test-VersaoLinhagem -Versao $v -Minima '7.11.0' -Raiz (Split-Path -Parent $ScriptPath)) } catch { }; $ok }
}

# =============================================================================
# os dublês da fixtura saem ANTES do relatório (Get-FileHash do 5.1 chama Test-Path -PathType Container)
Reset-TodosMocks
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
