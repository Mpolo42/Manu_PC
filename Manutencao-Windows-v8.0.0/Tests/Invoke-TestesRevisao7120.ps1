#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.12.0: achados N1–N4 da QA da 7.11.1, refinamentos (manifesto de
    backup verificável, publicação conferida, relatório HTML, painel, medição),
    paridade com a 7.11.1 e release.

.DESCRIPTION
    Grupos:
      N1  erro de leitura da pasta, da chave ProfileList ou do provedor CIM nunca
          é "ausência confirmada" (leitor em três estados, -ErrorAction Stop e
          catch local), no executor, nos adaptadores e na chave órfã;
      N2  a chave EXATA ProfileList\<SID>.bak entra na prova de ausência
          (resíduo ou leitura desconhecida impedem o sucesso idempotente);
      N3  "concluído sem efeito novo" nunca esconde um efeito NÃO confirmado
          (módulo, console, HTML e JSON; semânticas legadas intactas);
      N4  atenção é dimensão INDEPENDENTE nos filtros do HTML (script real num
          DOM mínimo pelo JScript do Windows; produto cartesiano com natureza,
          categoria e busca, nas duas tabelas);
      H   relatório HTML: cabeçalho, pendências e próximos passos, efeitos
          separados, histórico por OperationId, acessibilidade e impressão;
      R   manifesto do backup com SHA-256 por arquivo no modo estrito e
          verificação offline; publicação JSON/HTML conferida pelo hash;
          transições do executor documentadas;
      P   painel: tamanhos, identidade, versão de fonte única, diagnóstico
          desatualizado, desenho sem coleta e seletor;
      T   ferramenta de medição: etapas separadas e memória declarada;
      V   paridade com a 7.11.1 (funções, assinaturas, constantes e estrutura);
      A   release 7.12.0 (versão, contrato público, documentação, gate,
          mutações, medição intercalada no pacote, ferramenta só de leitura).
    Dependências SIMULADAS (AD, perfis, contas, processos, Registro, relógio);
    arquivos só na pasta temporária da suíte. Nenhum DC real é consultado,
    nenhum perfil ou conta real é tocado, nenhuma telemetria é enviada.

.EXAMPLE
    .\Invoke-TestesRevisao7120.ps1
    .\Invoke-TestesRevisao7120.ps1 -ScriptPath <7.11.1>\Manutencao-Windows.ps1 -Grupos N1,N2,N3,N4,H,R,P,T   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('N1', 'N2', 'N3', 'N4', 'H', 'R', 'P', 'T', 'V', 'A'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
. (Join-Path $raizTestes 'TelaObjetos.ps1')   # tela verificada SOBRE OBJETOS (regra da 7.7)
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
$Script:H.Suite = 'Revisao7120'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('N1', 'N2', 'N3', 'N4', 'H', 'R', 'P', 'T', 'V', 'A') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw7120'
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

# ---- insumos da 7.11.1 (dados conferidos, não instruções) ---------------------------
# código da FONTE da 7.11.1 (Get-HashCodigo da entrada + manifesto + módulo), código do PACOTE e SHA-256 do ZIP entregue
$Script:CodigoV7111T = '8CFF8A61D19DAFEFA8FEA594F569A8153A721BFCE82A7B3F02BC3A45602A0CBD'
$Script:CodigoPacoteV7111T = '3EC18848DA4D9676A5982147DD0C8D83ED4EDE241AF222CBA9E6918B9DCD75F7'
$Script:ZipV7111T = '805223EB0FD8EFBB112E9FD305800F462104EA4434A23D3F2624DAB79A1A886F'
# arquivos do módulo da 7.11.1, na ordem de carga (a 7.12.0 não acrescenta nem remove arquivos; só MOVE funções declaradas)
$Script:ArquivosModulo7111T = @('01-Identidade-Estado.ps1', '02-Configuracao.ps1', '02b-Configuracao-Carga.ps1', '02c-Configuracao-Coerencia.ps1', '03-Log-Relatorio.ps1', '04-Ambiente-Privilegios.ps1',
    '05-Seguranca-Caminhos.ps1', '06-Motor-Limpeza.ps1', '07-Fallback-Perfil.ps1', '08-Limpeza.ps1', '09-Identidade-Perfis.ps1', '10-Selecao-Usuarios.ps1', '10b-Politica-AD9Meses.ps1',
    '10c-Decisao-Unica.ps1', '10d-Backup-Perfil.ps1', '10e-Executor-Exclusao.ps1', '10f-Atalhos-Perfis.ps1', '10g-Executor-Etapas.ps1', '10h-Resultado-Exclusao.ps1', '11-Diagnostico.ps1',
    '12-Data-Hora.ps1', '13-Orquestracao.ps1', '14-Tela-Primitivas.ps1', '14b-Tela-Modelos.ps1', '14c-Tela-Renderizadores.ps1', '14d-Tela-Console.ps1', '14e-Menus.ps1', '14f-Tela-Configuracoes.ps1',
    '14g-Tela-Detalhes.ps1', '15-Corporativo.ps1', '16-Inicializacao.ps1', '17-PreVoo-Elevacao.ps1', '18-Coleta-Paralela.ps1', '19-Telemetria.ps1', '20-Snapshot-Relatorio.ps1',
    '20b-Relatorio-Renderizadores.ps1', '21-Presenca-AD.ps1', '22-Inventario-Perfis.ps1', '23-Selecao-SemBackup.ps1')

# ---- fixturas da seleção (copiadas da Revisao7111, que as trouxe da Revisao7110/7101/7100/790: mesma base fictícia, espiões e operador) ----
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
    $Script:Estado.RunId = 'TESTE0007120'; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false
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


# ---- auxiliares da 7.11.1 (trazidos da Revisao7111) ----------------------------------
function Get-MotRevT { param($R) if ($R.Res.Contains('Etapas')) { (@($R.Res.Etapas.Revalidacao.Motivos) + @($R.Res.Etapas.Efeito.Motivos) + @($R.Res.Etapas.PosCondicao.Motivos)) -join ' | ' } else { '' } }
function Get-ContaLocalT { param([double]$Dias) [pscustomobject]@{ Nome = 'antigo'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-$Dias); Origem = 'Local' } }
# perfil LOCAL sem LastUseTime (o provedor não o informa): a idade vem do LastLogon da conta local (fonte confiável) e da pasta
function New-PerfilSemUsoT { param([string]$Pasta = 'antigo', [string]$Sid = $SID_L, [double]$Dias = 400)
    $p = New-PerfilT $Pasta $Sid $Dias; $p.LastUseTime = $null; return $p }
# tira o perfil do provedor fictício (e, salvo -ManterPasta, apaga a pasta da sandbox): "removido por outro processo"
function Remove-PerfilFixturaT { param($P, [switch]$ManterPasta)
    foreach ($x in @($Script:PerfisT | Where-Object { $_.SID -eq $P.SID })) { [void]$Script:PerfisT.Remove($x) }
    if (-not $ManterPasta -and (Microsoft.PowerShell.Management\Test-Path -LiteralPath $P.LocalPath)) { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $P.LocalPath -Recurse -Force } }


# ---- auxiliares próprios da 7.12.0 -----------------------------------------------------
$Script:RaizPLT = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'
# Test-Path com leituras NEGADAS (ErrorRecord PermissionDenied NÃO terminante, como o do provedor) e chaves FICTÍCIAS do
# Registro presentes; pastas: as reais da sandbox. Cada caminho lido fica em $Script:LeiturasT (prova de QUAIS fontes foram lidas)
function Set-TestPathT { param([string[]]$Negar = @(), [string[]]$RegPresente = @())
    $Script:NegarT = @($Negar); $Script:RegPresenteT = @($RegPresente); $Script:LeiturasT = New-Object System.Collections.ArrayList
    Set-Mock 'Test-Path' { [CmdletBinding()] param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath, [string]$PathType)
        $c = if ($LiteralPath) { $LiteralPath } else { $Path }
        [void]$Script:LeiturasT.Add($c)
        if ($Script:NegarT -contains $c) {
            $rec = New-Object System.Management.Automation.ErrorRecord((New-Object UnauthorizedAccessException('acesso negado (teste)')), 'TesteLeituraNegada', ([System.Management.Automation.ErrorCategory]::PermissionDenied), $c)
            $PSCmdlet.WriteError($rec); return $false }
        if ($c -match '^(?i)(HK|Registry)') { return ($Script:RegPresenteT -contains $c) }
        if ($PathType) { return (Microsoft.PowerShell.Management\Test-Path -LiteralPath $c -PathType $PathType) }
        Microsoft.PowerShell.Management\Test-Path -LiteralPath $c } }
function Get-LeiturasT { param([string]$Exato) @(@($Script:LeiturasT) | Where-Object { $_ -eq $Exato }).Count }
# o executor como a seleção o chama, com a PREFERÊNCIA de erro pedida (padrão do PowerShell: Continue; a execução real: Stop)
function Invoke-ExecutorPrefT { param($Alvo, [string]$Preferencia = 'Continue')
    $res = @{}; $a = @{ Usuario = (Get-UsuarioT $Alvo); Dias = 0; Politica = 'SemBackupSelecao'; Decisao = $Alvo.Decisao }
    if (Test-ParamT 'Remove-UserProfileControlled' 'Resultado') { $a.Resultado = $res }
    $ok = $null; $erro = $null; $ant = $ErrorActionPreference
    try { $ErrorActionPreference = $Preferencia; $ok = & { Remove-UserProfileControlled @a } 6> $null 2> $null } catch { $erro = $_.Exception.Message } finally { $ErrorActionPreference = $ant }
    [pscustomobject]@{ Ok = $ok; Res = $res; Erro = $erro; Mut = (Get-Chamadas "MUT:Remove-CimInstance:$($Alvo.SID)") } }
# alvo de domínio (400 dias, ramo 364) AVALIADO e AUTORIZADO; depois "removido por outro processo" (provedor e pasta)
function New-AlvoSumiuT { $alvo = New-AlvoF1T; Remove-PerfilFixturaT $Script:PerfilA; return $alvo }
function Get-UsuarioPosT { [pscustomobject]@{ Nome = 'maria'; SID = $SID_A; Perfil = $Script:PerfilA.LocalPath; Tipo = 'Domínio' } }
# adaptador da pós-condição do executor chamado com a preferência pedida; exceção => objeto com o erro
function Invoke-PosExecutorT { param([string]$Preferencia = 'Continue', [string]$Regra = 'SemBackupSelecao', [string]$Tipo = 'Domínio')
    $ant = $ErrorActionPreference
    try { $ErrorActionPreference = $Preferencia; $p = & { Test-PosCondicaoExclusaoPerfil -Usuario (Get-UsuarioPosT) -Rev ([pscustomobject]@{ Tipo = $Tipo }) -Regra $Regra } 2> $null; return [pscustomobject]@{ P = $p; Erro = $null } }
    catch { return [pscustomobject]@{ P = $null; Erro = $_.Exception.Message } } finally { $ErrorActionPreference = $ant } }
function Invoke-PosRelatorioT { param([string]$Preferencia = 'Continue')
    $ant = $ErrorActionPreference
    try { $ErrorActionPreference = $Preferencia; $p = & { Get-PosCondicaoPerfil -Sid $SID_A -Caminho $Script:PerfilA.LocalPath } 2> $null; return [pscustomobject]@{ P = $p; Erro = $null } }
    catch { return [pscustomobject]@{ P = $null; Erro = $_.Exception.Message } } finally { $ErrorActionPreference = $ant } }
function Get-TextoMotivosT { param($P) if ($P -and $P.PSObject.Properties['Motivos']) { (@($P.Motivos) | ForEach-Object { "$_" }) -join ' | ' } else { '' } }
function Get-FonteT { param($P, [string]$F) if ($P -and $P.PSObject.Properties['Fontes'] -and $P.Fontes -and $P.Fontes.PSObject.Properties[$F]) { "$($P.Fontes.$F)" } else { '' } }

# =============================================================================
if (Test-Grupo 'N1') {
Write-Host ''; Write-Host '=== N1 — ERRO DE LEITURA (PASTA, REGISTRO, CIM) NUNCA É AUSÊNCIA CONFIRMADA ===' -ForegroundColor Cyan
Test-Caso -Id 'N1.1' -Tipo Reproducao 'Executor (preferência Continue, o padrão do PowerShell): perfil fora do provedor e a leitura da PASTA negada (PermissionDenied não terminante) => NÃO é "já ausente": aborto com o motivo da leitura desconhecida, zero remoções (antes: JaAusente, $true)' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoSumiuT; Set-TestPathT -Negar @($Script:PerfilA.LocalPath)
    $r = Invoke-ExecutorPrefT $alvo 'Continue'; $mot = Get-MotRevT $r
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); naoOk = ($r.Ok -ne $true); acao = ("$($r.Res.Acao)" -eq 'Abortado'); rev = ("$($r.Res.Etapas.Revalidacao.Estado)" -eq 'Reprovada')
        motivo = ($mot -match 'pasta do perfil') -and ($mot -match 'DESCONHECIDA'); semMutacao = ((Get-Mut) -eq 0); abortado = ([int]$Script:Stats.UsuariosAbortados -eq 1) }) ("ok={0} ação={1} motivos={2} erro={3}" -f $r.Ok, $r.Res.Acao, $mot, $r.Erro) }
Test-Caso -Id 'N1.2' -Tipo Reproducao 'Mesmo cenário com a preferência Stop (a da execução real): o leitor captura o erro LOCALMENTE — nenhuma exceção escapa do executor, o alvo é abortado com o diagnóstico (antes: exceção "acesso negado" e etapa Erro)' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoSumiuT; Set-TestPathT -Negar @($Script:PerfilA.LocalPath)
    $r = Invoke-ExecutorPrefT $alvo 'Stop'; $mot = Get-MotRevT $r
    Test-TudoT ([ordered]@{ semExcecao = (-not $r.Erro); naoOk = ($r.Ok -ne $true); acao = ("$($r.Res.Acao)" -eq 'Abortado'); motivo = ($mot -match 'DESCONHECIDA'); semMutacao = ((Get-Mut) -eq 0) }) ("ok={0} ação={1} erro={2}" -f $r.Ok, $r.Res.Acao, $r.Erro) }
Test-Caso -Id 'N1.3' -Tipo Reproducao 'Executor: leitura da chave ProfileList\<SID> negada (pasta e provedor ausentes) => não é "já ausente" (aborto com o motivo), nas duas preferências' {
    if (-not $Script:Tem79) { return $false }
    $res = [ordered]@{}
    foreach ($pref in 'Continue', 'Stop') {
        $alvo = New-AlvoSumiuT; Set-TestPathT -Negar @("$Script:RaizPLT\$SID_A")
        $r = Invoke-ExecutorPrefT $alvo $pref; $mot = Get-MotRevT $r
        $res[$pref] = (-not $r.Erro) -and ($r.Ok -ne $true) -and ("$($r.Res.Acao)" -eq 'Abortado') -and ($mot -match 'ProfileList') -and ((Get-Mut) -eq 0)
    }
    Test-TudoT $res }
Test-Caso -Id 'N1.4' -Tipo Reproducao 'Test-PosCondicaoExclusaoPerfil (adaptador do executor): pasta ilegível => Ok=$false, Fontes.Pasta=Desconhecido e o motivo; o retorno continua o objeto {Ok} (campos acrescentados, nunca consumido como booleano)' {
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel; $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400; Set-CenarioSel -Perfis @()
    Remove-PerfilFixturaT $Script:PerfilA; Set-TestPathT -Negar @($Script:PerfilA.LocalPath)
    $x = Invoke-PosExecutorT 'Continue'; $p = $x.P
    Test-TudoT ([ordered]@{ semErro = (-not $x.Erro); objeto = $p -and $p.PSObject.Properties['Ok']; ok = $p -and ($p.Ok -eq $false); fonte = ((Get-FonteT $p 'Pasta') -eq 'Desconhecido')
        motivo = ((Get-TextoMotivosT $p) -match 'pasta do perfil') }) ("ok={0} pasta={1} motivos={2} erro={3}" -f $(if ($p) { $p.Ok }), (Get-FonteT $p 'Pasta'), (Get-TextoMotivosT $p), $x.Erro) }
Test-Caso -Id 'N1.5' -Tipo Reproducao 'Get-PosCondicaoPerfil (adaptador do relatório): pasta ilegível => Completa=$false e PastaAusente NULO (desconhecido, como PerfilAusente já era), com o motivo; campos de sempre presentes' {
    Reset-Cenario; Clear-PerfisT; $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400; Set-CenarioSel -Perfis @()
    Remove-PerfilFixturaT $Script:PerfilA; Set-TestPathT -Negar @($Script:PerfilA.LocalPath)
    $x = Invoke-PosRelatorioT 'Continue'; $p = $x.P
    $campos = $p -and (@('PerfilAusente', 'PastaAusente', 'ChaveAusente', 'ContaAusente', 'Completa') | Where-Object { -not $p.PSObject.Properties[$_] }).Count -eq 0
    Test-TudoT ([ordered]@{ semErro = (-not $x.Erro); campos = $campos; completa = $p -and ($p.Completa -eq $false); pasta = $p -and ($null -eq $p.PastaAusente); motivo = ((Get-TextoMotivosT $p) -match 'pasta do perfil') }) ("completa={0} pasta=[{1}] erro={2}" -f $(if ($p) { $p.Completa }), $(if ($p) { $p.PastaAusente }), $x.Erro) }
Test-Caso -Id 'N1.6' -Tipo Regressao 'Controle: falha do provedor CIM (Win32_UserProfile lança) => pós-condição NÃO confirmada nos dois adaptadores (Ok/Completa falsos; PerfilAusente nulo)' {
    Reset-Cenario; Clear-PerfisT; $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400; Set-CenarioSel -Perfis @()
    Remove-PerfilFixturaT $Script:PerfilA; Set-TestPathT
    Set-RotaCim 'Win32_UserProfile' { param($f) throw 'provedor de perfis indisponível (teste)' }
    $a = Invoke-PosExecutorT 'Continue'; $b = Invoke-PosRelatorioT 'Continue'
    Test-TudoT ([ordered]@{ semErro = (-not $a.Erro) -and (-not $b.Erro); executor = $a.P -and ($a.P.Ok -eq $false); relatorio = $b.P -and ($b.P.Completa -eq $false) -and ($null -eq $b.P.PerfilAusente) }) }
Test-Caso -Id 'N1.7' -Tipo Positivo 'Controle: ausência LIMPA (provedor, pasta, ProfileList e .bak ausentes, todas legíveis) => JaAusente idempotente nas duas preferências (D2 da 7.11.1 preservado)' {
    if (-not $Script:Tem79) { return $false }
    $res = [ordered]@{}
    foreach ($pref in 'Continue', 'Stop') {
        $alvo = New-AlvoSumiuT; Set-TestPathT
        $r = Invoke-ExecutorPrefT $alvo $pref
        $res[$pref] = (-not $r.Erro) -and ($r.Ok -eq $true) -and ("$($r.Res.Acao)" -eq 'JaAusente') -and ("$($r.Res.Etapas.Efeito.Estado)" -eq 'NaoIniciada') -and ((Get-Mut) -eq 0) -and ([int]$Script:Stats.UsuariosAbortados -eq 0)
    }
    Test-TudoT $res }
Test-Caso -Id 'N1.8' -Tipo Regressao 'Controles: resíduo de PASTA ou da chave ProfileList\<SID> (legíveis) => aborto como antes, zero remoções' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T; Remove-PerfilFixturaT $Script:PerfilA -ManterPasta; Set-TestPathT
    $a = Invoke-ExecutorPrefT $alvo 'Continue'
    $alvo2 = New-AlvoSumiuT; Set-TestPathT -RegPresente @("$Script:RaizPLT\$SID_A")
    $b = Invoke-ExecutorPrefT $alvo2 'Continue'
    Test-TudoT ([ordered]@{ pasta = ($a.Ok -ne $true) -and ("$($a.Res.Acao)" -eq 'Abortado'); chave = ($b.Ok -ne $true) -and ("$($b.Res.Acao)" -eq 'Abortado'); semMutacao = ((Get-Mut) -eq 0) }) }
# Remove-OrphanProfileRegistry REAL (chave órfã da ProfileList) com leituras fictícias e Remove-Item ESPIÃO
function Invoke-OrfaT { param([string[]]$Negar = @(), [string[]]$RegPresente = @(), [string]$Preferencia = 'Continue', [switch]$PastaPresente)
    Reset-Cenario; Clear-PerfisT; $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400; if (-not $PastaPresente) { Remove-PerfilFixturaT $Script:PerfilA }
    Set-TestPathT -Negar $Negar -RegPresente $RegPresente
    $Script:ImgT = $Script:PerfilA.LocalPath
    Set-Mock 'Get-ItemProperty' { [CmdletBinding()] param([string]$LiteralPath, [string[]]$Name) Add-Chamada ("GIP:{0}" -f $LiteralPath); [pscustomobject]@{ ProfileImagePath = $Script:ImgT } }
    Set-Mock 'Remove-Item' { [CmdletBinding()] param([string]$LiteralPath, [switch]$Recurse, [switch]$Force) Add-Chamada ("MUT:Remove-Item:{0}" -f $LiteralPath) }
    Set-Mock 'Assert-OperationAllowed' { param($Operacao, [switch]$Silenciosa, [string]$Tipo) $true }
    $ok = $null; $erro = $null; $ant = $ErrorActionPreference
    try { $ErrorActionPreference = $Preferencia; $ok = & { Remove-OrphanProfileRegistry -Usuario (Get-UsuarioPosT) } 6> $null 2> $null } catch { $erro = $_.Exception.Message } finally { $ErrorActionPreference = $ant }
    [pscustomobject]@{ Ok = $ok; Erro = $erro; Mut = (Get-Chamadas 'MUT:Remove-Item:*') } }
Test-Caso -Id 'N1.9' -Tipo Reproducao 'Remove-OrphanProfileRegistry: chave presente e a PASTA do perfil ilegível => a chave é PRESERVADA (nada removido, $false, motivo no log) — antes a leitura negada valia "pasta ausente" e a associação era apagada' {
    $r = Invoke-OrfaT -Negar @($Script:RaizPerfis + '\maria.EMPRESA') -RegPresente @("$Script:RaizPLT\$SID_A")
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); naoOk = ($r.Ok -ne $true); preservada = ($r.Mut -eq 0); log = ((Get-LogJ) -match 'PRESERVADA') -and ((Get-LogJ) -match 'não pôde ser lida') }) ("ok={0} remoções={1} erro={2}" -f $r.Ok, $r.Mut, $r.Erro) }
Test-Caso -Id 'N1.10' -Tipo Reproducao 'Remove-OrphanProfileRegistry: leitura da CHAVE negada => não declara "já removida pelo Windows" (devolve $false com o motivo), nada removido' {
    $r = Invoke-OrfaT -Negar @("$Script:RaizPLT\$SID_A")
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); naoOk = ($r.Ok -ne $true); semRemocao = ($r.Mut -eq 0); semAlegacao = ((Get-LogJ) -notmatch 'já removida pelo Windows'); motivo = ((Get-LogJ) -match 'não pôde ser lida') }) ("ok={0} log={1}" -f $r.Ok, ((Get-LogJ) -replace "`n", ' / ')) }
Test-Caso -Id 'N1.11' -Tipo Regressao 'Remove-OrphanProfileRegistry (controles): chave órfã legível com a pasta ausente => removida (só a chave EXATA do SID); pasta presente => preservada; chave ausente => "já removida"' {
    $a = Invoke-OrfaT -RegPresente @("$Script:RaizPLT\$SID_A"); $exata = @($Script:Chamadas | Where-Object { $_ -eq ("MUT:Remove-Item:$Script:RaizPLT\$SID_A") }).Count
    $b = Invoke-OrfaT -RegPresente @("$Script:RaizPLT\$SID_A") -PastaPresente
    $c = Invoke-OrfaT
    Test-TudoT ([ordered]@{ orfa = ($a.Ok -eq $true) -and ($a.Mut -eq 1) -and ($exata -eq 1); pasta = ($b.Ok -ne $true) -and ($b.Mut -eq 0); ausente = ($c.Ok -eq $true) -and ($c.Mut -eq 0) }) }
# executor com a revalidação SIMULADA (aprovada) e a pasta ilegível SÓ depois dela: a guarda imediatamente antes do mecanismo
function Invoke-ExecutorPastaIlegivelT {
    $alvo = New-AlvoF1T; Set-TestPathT -Negar @($Script:PerfilA.LocalPath)
    $Script:PerfilRevT = $Script:PerfilA
    Set-Mock 'Invoke-RevalidacaoImediata' { param($Usuario, [int]$Dias, [string]$Regra = '', [string]$Ramo = '', [hashtable]$Diagnostico = $null) Add-Chamada 'Revalidacao'
        [pscustomobject]@{ Perfil = $Script:PerfilRevT; Processos = @(); Uso = $null; Tipo = 'Domínio'; ContasLocais = @{}; EvidenciaAD = $null; LimiteUtc = $null
                           Decisao = [pscustomobject]@{ Regra = 'SemBackupSelecao'; Ramo = 'Local364' }; PrivilegioAD = $null; PresencaAD = $null } }
    Invoke-ExecutorPrefT $alvo 'Continue' }
Test-Caso -Id 'N1.12' -Tipo Reproducao 'Executor: a pasta do perfil fica ILEGÍVEL entre a revalidação final e o mecanismo => a guarda imediatamente antes da mutação aborta ([CAMINHO_INDET]); Remove-CimInstance NÃO é chamado (antes: a guarda de reparse era pulada e o perfil removido)' {
    if (-not $Script:Tem79) { return $false }
    $r = Invoke-ExecutorPastaIlegivelT; $mot = Get-MotRevT $r
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); naoOk = ($r.Ok -ne $true); semMecanismo = ($r.Mut -eq 0) -and ((Get-Mut) -eq 0); motivo = ($mot -match 'CAMINHO_INDET') }) ("ok={0} mut={1} ação={2} motivos={3} erro={4}" -f $r.Ok, $r.Mut, $r.Res.Acao, $mot, $r.Erro) }
Test-Caso -Id 'N1.13' -Tipo Contrato 'Leitor diagnosticável: Get-EstadoLeituraCaminho e Get-LeituraAusenciaPerfil usam -ErrorAction Stop com catch LOCAL (nenhum SilentlyContinue/Ignore, nenhuma troca de $ErrorActionPreference); o módulo não ganhou nenhuma atribuição de $ErrorActionPreference' {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $fs = @('Get-EstadoLeituraCaminho', 'Get-LeituraAusenciaPerfil' | ForEach-Object { $n = $_; $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true) })
    if (@($fs | Where-Object { $_ }).Count -ne 2) { return $false }
    $txt = ($fs | ForEach-Object { $_.Body.EndBlock.Extent.Text }) -join "`n"   # o código, sem a ajuda (que explica a preferência)
    $atrib = @($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.AssignmentStatementAst] -and $x.Left.Extent.Text -match '^\$ErrorActionPreference$' }, $true)).Count
    Test-TudoT ([ordered]@{ stop = ($txt -match '-ErrorAction Stop'); catch = ([regex]::Matches($txt, '\bcatch\b').Count -ge 2); semSilencio = ($txt -notmatch 'SilentlyContinue|ErrorAction Ignore|ErrorActionPreference')
        atribuicoes = ($atrib -eq 9) }) ("atribuições de `$ErrorActionPreference no módulo: {0} (7.11.1: 9)" -f $atrib) }
Test-Caso -Id 'N1.14' -Tipo Reproducao 'Orquestrador (seleção sem backup): a pós-condição INDEPENDENTE com a pasta ilegível não é "Removido" e o diagnóstico por fonte NÃO se perde — fica no alvo, no snapshot (Selecao) e no HTML' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT
    $Script:NegarPosT = $Script:PerfilA.LocalPath
    # executor FICTÍCIO que "remove" (efeito concluído); a leitura NEGADA só vale para a pós-condição do orquestrador, depois dele
    Set-Mock 'Remove-UserProfileControlled' { param($Usuario, [int]$Dias, [string]$Politica, $Decisao, [hashtable]$Resultado)
        $r = New-ResultadoExclusaoAlvo -Destino $Resultado -Sid "$($Usuario.SID)" -Regra 'SemBackupSelecao' -Ramo "$($Usuario.Ramo)"
        Set-EtapaExclusao -Resultado $r -Etapa 'Revalidacao' -Estado 'Aprovada'
        $p = @($Script:PerfisT | Where-Object { $_.SID -eq $Usuario.SID }) | Select-Object -First 1; if ($p) { Remove-PerfilFixturaT $p }
        Add-Chamada "MUT:Remove-CimInstance:$($Usuario.SID)"; Set-EtapaExclusao -Resultado $r -Etapa 'Efeito' -Estado 'Concluido'
        Set-EtapaExclusao -Resultado $r -Etapa 'PosCondicao' -Estado 'Confirmada' -Acao 'Removido'; $r.Sucesso = $true
        if ("$($Usuario.SID)" -eq $SID_A) { Set-TestPathT -Negar @($Script:NegarPosT) }
        return $true }
    $e = Invoke-SelecaoT -Respostas @('C', 'EXCLUIR 2')
    $i = Get-ItemExecT $SID_A
    $snap = New-SnapshotExecucao; $html = ConvertTo-RelatorioHtml -Snapshot $snap
    $alvoSnap = @(@($snap.Selecao) | ForEach-Object { @($_.Alvos) } | Where-Object { $_.SID -eq $SID_A }) | Select-Object -First 1
    $motItem = if ($i -and $i.PosCondicao -and $i.PosCondicao.PSObject.Properties['Motivos']) { @($i.PosCondicao.Motivos) -join ' | ' } else { '' }
    $motSnap = if ($alvoSnap -and $alvoSnap.PosCondicao -and $alvoSnap.PosCondicao.PSObject.Properties['Motivos']) { @($alvoSnap.PosCondicao.Motivos) -join ' | ' } else { '' }
    Test-TudoT ([ordered]@{ semErro = (-not $e); naoRemovido = $i -and ("$($i.Acao)" -ne 'Removido') -and ($i.PosCondicao.Completa -eq $false); item = ($motItem -match 'pasta do perfil') -and ($motItem -match 'DESCONHECIDA')
        snapshot = ($motSnap -match 'DESCONHECIDA'); html = ($html -match 'leitura DESCONHECIDA') }) ("ação={0} motivos={1}" -f $(if ($i) { $i.Acao }), $motItem) }
}

# =============================================================================
if (Test-Grupo 'N2') {
Write-Host ''; Write-Host '=== N2 — A CHAVE EXATA ProfileList\<SID>.bak ENTRA NA PROVA DE AUSÊNCIA ===' -ForegroundColor Cyan
Test-Caso -Id 'N2.1' -Tipo Reproducao 'Executor: provedor, pasta e ProfileList\<SID> ausentes mas ProfileList\<SID>.bak PRESENTE => não é "já ausente": aborto com o motivo do .bak; a chave .bak é CONSULTADA e nunca removida' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoSumiuT; $bak = "$Script:RaizPLT\$SID_A.bak"; Set-TestPathT -RegPresente @($bak)
    $r = Invoke-ExecutorPrefT $alvo 'Continue'; $mot = Get-MotRevT $r
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); naoOk = ($r.Ok -ne $true); acao = ("$($r.Res.Acao)" -eq 'Abortado'); motivo = ($mot -match '\.bak'); consultada = ((Get-LeiturasT $bak) -ge 1)
        semMutacao = ((Get-Mut) -eq 0) -and (@($Script:Chamadas | Where-Object { $_ -like 'MUT:*bak*' -or $_ -like 'ProfileList:Remover*' }).Count -eq 0) }) ("ok={0} ação={1} .bak lido {2}x motivos={3}" -f $r.Ok, $r.Res.Acao, (Get-LeiturasT $bak), $mot) }
Test-Caso -Id 'N2.2' -Tipo Reproducao 'Adaptadores: .bak presente => Test-PosCondicaoExclusaoPerfil Ok=$false e Get-PosCondicaoPerfil Completa=$false com ChaveBakAusente=$false e o motivo; ChaveAusente continua dizendo só da chave do SID (ausente)' {
    Reset-Cenario; Clear-PerfisT; $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400; Set-CenarioSel -Perfis @(); Remove-PerfilFixturaT $Script:PerfilA
    Set-TestPathT -RegPresente @("$Script:RaizPLT\$SID_A.bak")
    $a = Invoke-PosExecutorT 'Continue'; $b = Invoke-PosRelatorioT 'Continue'
    Test-TudoT ([ordered]@{ executor = $a.P -and ($a.P.Ok -eq $false) -and ((Get-FonteT $a.P 'ChaveBak') -eq 'Presente'); relatorio = $b.P -and ($b.P.Completa -eq $false) -and $b.P.PSObject.Properties['ChaveBakAusente'] -and ($b.P.ChaveBakAusente -eq $false)
        chaveSid = $b.P -and ($b.P.ChaveAusente -eq $true); motivo = ((Get-TextoMotivosT $b.P) -match '\.bak') }) ("executor={0} completa={1} bak={2}" -f $(if ($a.P) { $a.P.Ok }), $(if ($b.P) { $b.P.Completa }), $(if ($b.P -and $b.P.PSObject.Properties['ChaveBakAusente']) { $b.P.ChaveBakAusente } else { '(sem campo)' })) }
Test-Caso -Id 'N2.3' -Tipo Reproducao '.bak ILEGÍVEL (leitura negada só nela) => ausência NÃO confirmada (executor aborta; relatório Completa=$false com ChaveBakAusente nulo)' {
    if (-not $Script:Tem79) { return $false }
    $bak = "$Script:RaizPLT\$SID_A.bak"
    $alvo = New-AlvoSumiuT; Set-TestPathT -Negar @($bak); $r = Invoke-ExecutorPrefT $alvo 'Continue'
    Set-TestPathT -Negar @($bak); $b = Invoke-PosRelatorioT 'Continue'
    Test-TudoT ([ordered]@{ executor = (-not $r.Erro) -and ($r.Ok -ne $true) -and ("$($r.Res.Acao)" -eq 'Abortado'); relatorio = $b.P -and ($b.P.Completa -eq $false) -and $b.P.PSObject.Properties['ChaveBakAusente'] -and ($null -eq $b.P.ChaveBakAusente) }) }
Test-Caso -Id 'N2.4' -Tipo Reproducao 'Só a chave EXATA: chaves de PREFIXO parecido (<SID>0, <SID>.bak2, <SID>.bak.old, outro SID .bak) presentes não impedem a ausência confirmada e a ProfileList não é enumerada nem pesquisada por prefixo' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoSumiuT
    Set-TestPathT -RegPresente @("$Script:RaizPLT\${SID_A}0", "$Script:RaizPLT\$SID_A.bak2", "$Script:RaizPLT\$SID_A.bak.old", "$Script:RaizPLT\$SID_B.bak")
    $Script:EnumPLT = 0
    Set-Mock 'Get-ChildItem' { [CmdletBinding()] param([string]$LiteralPath, [string]$Path, [switch]$Force, [string]$Filter, [switch]$Directory, [switch]$File, [switch]$Recurse)
        $c = if ($LiteralPath) { $LiteralPath } else { $Path }; if ($c -match 'ProfileList') { $Script:EnumPLT++ }
        $p = @{}; foreach ($k in $PSBoundParameters.Keys) { $p[$k] = $PSBoundParameters[$k] }; Microsoft.PowerShell.Management\Get-ChildItem @p }
    $r = Invoke-ExecutorPrefT $alvo 'Continue'
    $lidas = @(@($Script:LeiturasT) | Where-Object { $_ -like "$Script:RaizPLT\*" } | Select-Object -Unique)
    $esperadas = @("$Script:RaizPLT\$SID_A", "$Script:RaizPLT\$SID_A.bak")
    Test-TudoT ([ordered]@{ jaAusente = ($r.Ok -eq $true) -and ("$($r.Res.Acao)" -eq 'JaAusente'); exatas = (@($lidas | Where-Object { $esperadas -notcontains $_ }).Count -eq 0) -and ((Get-LeiturasT "$Script:RaizPLT\$SID_A.bak") -ge 1)
        semEnumeracao = ($Script:EnumPLT -eq 0) }) ("ação={0} lidas={1} enumerações={2}" -f $r.Res.Acao, ($lidas -join ', '), $Script:EnumPLT) }
Test-Caso -Id 'N2.5' -Tipo Reproducao 'Pós-condição FINAL (depois do efeito) com o .bak presente: NaoConfirmada com o motivo do .bak e ação Falha; nada apaga o .bak (a remoção da ProfileList é só a chave exata do SID)' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T; $bak = "$Script:RaizPLT\$SID_A.bak"; Set-TestPathT -RegPresente @($bak)
    $r = Invoke-ExecutorPrefT $alvo 'Continue'; $mot = Get-MotRevT $r
    $f = Get-AstCodigo -Caminho $ScriptPath; $orf = $f.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Remove-OrphanProfileRegistry' }, $true)
    $remocoes = @($orf.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] -and $x.GetCommandName() -eq 'Remove-Item' }, $true) | ForEach-Object { $_.Extent.Text })
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); efeito = ($r.Mut -eq 1); pos = ("$($r.Res.Etapas.PosCondicao.Estado)" -eq 'NaoConfirmada') -and ($mot -match '\.bak'); acao = ("$($r.Res.Acao)" -eq 'Falha'); naoOk = ($r.Ok -ne $true)
        bakIntacta = (@($Script:Chamadas | Where-Object { $_ -like '*bak*' }).Count -eq 0); soChaveSid = ($remocoes.Count -eq 1) -and ($remocoes[0] -match '-LiteralPath \$chave\b') }) ("pós={0} ação={1} motivos={2}" -f $r.Res.Etapas.PosCondicao.Estado, $r.Res.Acao, $mot) }
Test-Caso -Id 'N2.6' -Tipo Regressao 'Proteção do inventário preservada: .bak do alvo continua [INVENTARIO_BAK] na avaliação (Merge-InventarioPerfis) e o perfil fica bloqueado' {
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel; $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400
    Set-CenarioSel -Perfis @($Script:PerfilA) -ProfileListExtra @([pscustomobject]@{ Chave = "$SID_A.bak"; Sid = $SID_A; Bak = $true; Caminho = $Script:PerfilA.LocalPath })
    $p = Get-PlanoSelT; $i = Get-ItemT $p $SID_A
    Test-TudoT ([ordered]@{ item = [bool]$i; bloqueado = $i -and ("$($i.Estado)" -ne 'Autorizado') -and (-not $i.Elegivel); motivo = $i -and ((@($i.Motivos) -join ' ') -match 'INVENTARIO_BAK') }) ("estado={0} motivos={1}" -f $(if ($i) { $i.Estado }), $(if ($i) { @($i.Motivos) -join ' / ' })) }
}

# =============================================================================
# orquestrador REAL (Invoke-PoliticasPerfis, Local >365 dias, conta local sem perfil) com avaliação e executor FICTÍCIOS (trazido da
# Revisao7110 com o caso novo): AusenteEfeitoNaoConfirmado = o comando falha (ERRO no log, contado como o Write-Log real conta),
# a etapa Efeito fica Falhou e a pós-condição INDEPENDENTE confirma a ausência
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
        if ($Script:CasoT -eq 'AusenteEfeitoNaoConfirmado') {
            # o Write-Log real conta o ERRO (Stats.Erros e Mensagens.Erros); o dublê da suíte só guarda o texto — o espião faz o mesmo que o real
            $Script:Stats.Erros++; $Script:Mensagens.Erros += 'Falha ao remover a conta: comando falhou (teste)'
            Set-EtapaExclusao -Resultado $r -Etapa 'Efeito' -Estado 'Falhou' -Motivos @('[CONTA] o comando de remoção da conta falhou (teste)')
        } else { $Script:MutContaT++; Set-EtapaExclusao -Resultado $r -Etapa 'Efeito' -Estado 'Concluido' }
        $Script:Stats.UsuariosExcluidos++
        Set-EtapaExclusao -Resultado $r -Etapa 'PosCondicao' -Estado 'Confirmada' -Acao 'Removido'; $r.Sucesso = $true; return $true }
    Set-Mock 'Test-ContaLocalAusentePorSid' { param($Sid) $Script:CasoT -ne 'TodosAbortados' }
    $erro = $null
    try { & { Invoke-PoliticasPerfis -Escopo 'Local365' -Acao 'Remover' -Origem 'Corporativo' } *> $null } catch { $erro = $_.Exception.Message }
    $Script:Estado.StatusFinal = Get-StatusFinal; $Script:Estado.ExitCodeFinal = Get-ExitCodeFinal $Script:Estado.StatusFinal
    $snap = New-SnapshotExecucao
    $item = @($Script:Estado.PoliticasPerfis.Itens)[0]
    [pscustomobject]@{ Erro = $erro; Item = $item; Contadores = $Script:Estado.PoliticasPerfis.Contadores; Modulo = $Script:ModulosDetalhe[$Script:NomesModuloRegra['Local365']]
                       Snap = $snap; Json = (ConvertTo-ObjetoRelatorioJson -Snapshot $snap); Html = (ConvertTo-RelatorioHtml -Snapshot $snap)
                       Console = ((@(Get-LinhasRelatorioFinal -Snapshot $snap) | ForEach-Object { $_.Texto }) -join "`n"); Status = $Script:Estado.StatusFinal; Codigo = $Script:Estado.ExitCodeFinal; Mut = $Script:MutContaT } }
function Get-LinhaModuloT { param($R) $nm = $Script:NomesModuloRegra['Local365']; @(($R.Console -split "`n") | Where-Object { $_.StartsWith($nm) }) | Select-Object -First 1 }
function Get-LinhaModuloHtmlT { param($R) $nm = [regex]::Escape((ConvertTo-TextoHtml $Script:NomesModuloRegra['Local365'])); [regex]::Match($R.Html, ('<tr><td>{0}</td>.*?</tr>' -f $nm)).Value }
function Get-ModJsonT { param($R) @(@($R.Json.ModulosDetalhe) | Where-Object { "$($_.Modulo)" -eq $Script:NomesModuloRegra['Local365'] }) | Select-Object -First 1 }

if (Test-Grupo 'N3') {
Write-Host ''; Write-Host '=== N3 — "SEM EFEITO NOVO" NUNCA ESCONDE UM EFEITO NÃO CONFIRMADO ===' -ForegroundColor Cyan
Test-Caso -Id 'N3.1' -Tipo Reproducao 'Comando falhou e a pós-condição confirma a ausência (Ausente — efeito não confirmado): o módulo diz a INCERTEZA, a quantidade e o próximo passo no console, no HTML e no JSON — nunca "concluído sem efeito novo"' {
    $r = Invoke-PoliticaContaT 'AusenteEfeitoNaoConfirmado'
    $lc = Get-LinhaModuloT $r; $lh = Get-LinhaModuloHtmlT $r; $mj = Get-ModJsonT $r
    $mjNc = if ($mj -and $mj.PSObject.Properties['EfeitosNaoConfirmados']) { [int]$mj.EfeitosNaoConfirmados } else { -1 }
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); acao = ("$($r.Item.Acao)" -like 'Ausente (efeito*'); console = $lc -and ($lc -notmatch 'sem efeito novo') -and ($lc -match 'NÃO confirmado') -and ($lc -match '\b1 alvo')
        html = $lh -and ($lh -notmatch 'sem efeito novo') -and ($lh -match 'NÃO confirmado') -and ($lh -match 'Próximo passo'); json = ($mjNc -eq 1) -and $mj -and ("$($mj.ProximoPasso)" -match 'não confirmado')
        proximoPassoConsole = ($r.Console -match '->\s.*não confirmado') }) ("console: {0} | json nc={1}" -f $lc, $mjNc) }
Test-Caso -Id 'N3.2' -Tipo Regressao 'Semânticas legadas inalteradas no mesmo caso: módulo CONCLUÍDO, Realizado=$true, Efeito=Nenhum, EfeitosConfirmados=0; contadores Removidos=0, Falhas=0, NaoConfirmados=1 (não fundidos); global SUCESSO PARCIAL, código 4' {
    $r = Invoke-PoliticaContaT 'AusenteEfeitoNaoConfirmado'; $m = $r.Modulo; $c = $r.Contadores
    Test-TudoT ([ordered]@{ status = $m -and ("$($m.Status)" -eq 'CONCLUÍDO') -and ($m.Realizado -eq $true) -and ("$($m.Efeito)" -eq 'Nenhum') -and ([int]$m.EfeitosConfirmados -eq 0)
        contadores = ([int]$c.Removidos -eq 0) -and ([int]$c.Falhas -eq 0) -and ([int]$c.NaoConfirmados -eq 1); global = ("$($r.Status)" -eq 'SUCESSO PARCIAL') -and ([int]$r.Codigo -eq 4)
        json = ("$($r.Json.Status)" -eq 'SUCESSO PARCIAL') -and ([int]$r.Json.ExitCode -eq 4) }) ("módulo {0}/{1}/{2} global {3}/{4}" -f $m.Status, $m.Realizado, $m.Efeito, $r.Status, $r.Codigo) }
Test-Caso -Id 'N3.3' -Tipo Regressao 'Controles: JÁ AUSENTE continua "concluído sem efeito novo" (SUCESSO, 0); remoção confirmada continua "realizado" (SUCESSO, 0); todos abortados PARCIAL (código 4); exceção antes da revalidação FALHA (código 6)' {
    $j = Invoke-PoliticaContaT 'JaAusente'; $lj = Get-LinhaModuloT $j
    $k = Invoke-PoliticaContaT 'Removido'; $lk = Get-LinhaModuloT $k
    $t = Invoke-PoliticaContaT 'TodosAbortados'; $x = Invoke-PoliticaContaT 'ExcecaoAntes'
    Test-TudoT ([ordered]@{ jaAusente = ($lj -match 'concluído sem efeito novo') -and ("$($j.Status)" -eq 'SUCESSO') -and ([int]$j.Codigo -eq 0)
        removido = ($lk -match '\| realizado') -and ($lk -notmatch 'NÃO confirmado') -and ("$($k.Status)" -eq 'SUCESSO') -and ([int]$k.Codigo -eq 0)
        abortados = ("$($t.Status)" -eq 'SUCESSO PARCIAL') -and ([int]$t.Codigo -eq 4); excecao = ("$($x.Status)" -eq 'FALHA') -and ([int]$x.Codigo -eq 6) }) ("já: {0} | rem: {1} | abort {2}/{3} | exc {4}/{5}" -f $lj, $lk, $t.Status, $t.Codigo, $x.Status, $x.Codigo) }
Test-Caso -Id 'N3.4' -Tipo Reproducao 'Pendências antes do detalhe: o resumo do resultado (console e HTML) cita o efeito não confirmado do módulo com a quantidade; sem efeito não confirmado nada é acrescentado' {
    $r = Invoke-PoliticaContaT 'AusenteEfeitoNaoConfirmado'; $j = Invoke-PoliticaContaT 'JaAusente'
    $mot = @($r.Snap.Resultado.Motivos) -join ' | '; $motJ = @($j.Snap.Resultado.Motivos) -join ' | '
    # Refino 7.3: alertas e proximos passos foram reunidos na mesma secao, antes do detalhe.
    $iAt = $r.Html.IndexOf('Pendências e próximos passos'); $iMod = $r.Html.IndexOf('Resultado por módulo')
    Test-TudoT ([ordered]@{ motivo = ($mot -match 'NÃO confirmado') -and ($mot -match '\b1 alvo'); controle = ($motJ -notmatch 'NÃO confirmado'); antesDoDetalhe = ($iAt -ge 0) -and ($iAt -lt $iMod) }) ("motivos: {0}" -f $mot) }
# seleção sem backup: executor FICTÍCIO que falha no efeito mas o perfil some (outro processo): pós-condição completa => "Ausente (efeito não confirmado)"
Test-Caso -Id 'N3.5' -Tipo Reproducao 'Seleção sem backup com um alvo "Ausente (efeito não confirmado)": módulo da seleção com EfeitosNaoConfirmados=1, texto com a incerteza (console/HTML) e próximo passo; contadores de sempre intactos' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT
    Set-Mock 'Remove-UserProfileControlled' { param($Usuario, [int]$Dias, [string]$Politica, $Decisao, [hashtable]$Resultado)
        $r = New-ResultadoExclusaoAlvo -Destino $Resultado -Sid "$($Usuario.SID)" -Regra 'SemBackupSelecao' -Ramo "$($Usuario.Ramo)"
        Set-EtapaExclusao -Resultado $r -Etapa 'Revalidacao' -Estado 'Aprovada'
        $p = @($Script:PerfisT | Where-Object { $_.SID -eq $Usuario.SID }) | Select-Object -First 1; if ($p) { Remove-PerfilFixturaT $p }
        if ("$($Usuario.SID)" -eq $SID_A) { Set-EtapaExclusao -Resultado $r -Etapa 'Efeito' -Estado 'Falhou' -Motivos @('[PERFIL] mecanismo falhou (teste)') } else { Add-Chamada "MUT:Remove-CimInstance:$($Usuario.SID)"; Set-EtapaExclusao -Resultado $r -Etapa 'Efeito' -Estado 'Concluido' }
        Set-EtapaExclusao -Resultado $r -Etapa 'PosCondicao' -Estado 'Confirmada' -Acao 'Removido'; $r.Sucesso = $true; return $true }
    $e = Invoke-SelecaoT -Respostas @('C', 'EXCLUIR 2')
    $m = $Script:ModulosDetalhe[$Script:NomeModuloSelecaoSemBackup]
    $snap = New-SnapshotExecucao; $con = (@(Get-LinhasRelatorioFinal -Snapshot $snap) | ForEach-Object { $_.Texto }) -join "`n"; $html = ConvertTo-RelatorioHtml -Snapshot $snap
    $lc = @(($con -split "`n") | Where-Object { $_.StartsWith($Script:NomeModuloSelecaoSemBackup) }) | Select-Object -First 1
    $nc = if ($m -and $m.Contains('EfeitosNaoConfirmados')) { [int]$m.EfeitosNaoConfirmados } else { -1 }
    Test-TudoT ([ordered]@{ semErro = (-not $e); campo = ($nc -eq 1); legado = $m -and ("$($m.Resultado)" -match 'removidos=1; abortados=0; falhas=0; simulados=0; efeito não confirmado=1') -and ("$($m.Efeito)" -eq 'Confirmado')
        console = $lc -and ($lc -match 'NÃO confirmado') -and ($lc -notmatch 'sem efeito novo'); html = ($html -match 'NÃO confirmado'); passo = $m -and ("$((Get-ProximoPassoModulo ([pscustomobject]$m)))" -match 'não confirmado') }) ("módulo: {0} nc={1} | console: {2}" -f $m.Resultado, $nc, $lc) }
Test-Caso -Id 'N3.6' -Tipo Contrato 'Fonte ÚNICA do texto do efeito do módulo: Get-TextoEfeitoModulo (pura) — console e HTML mostram o MESMO texto para cada combinação (simulado, realizado, sem efeito, efeito não confirmado, parcial, tentado, não executado)' {
    if (-not (Test-FuncaoExiste 'Get-TextoEfeitoModulo')) { return $false }
    $mods = @(
        [pscustomobject]@{ Modulo = 'm1'; Status = 'SIMULADO'; Simulado = $true; Realizado = $false; Efeito = 'Nenhum'; Tentado = $false }
        [pscustomobject]@{ Modulo = 'm2'; Status = 'CONCLUÍDO'; Simulado = $false; Realizado = $true; Efeito = 'Confirmado'; Tentado = $true; EfeitosConfirmados = 2; EfeitosNaoConfirmados = 0 }
        [pscustomobject]@{ Modulo = 'm3'; Status = 'CONCLUÍDO'; Simulado = $false; Realizado = $true; Efeito = 'Nenhum'; Tentado = $true; EfeitosConfirmados = 0; EfeitosNaoConfirmados = 0 }
        [pscustomobject]@{ Modulo = 'm4'; Status = 'CONCLUÍDO'; Simulado = $false; Realizado = $true; Efeito = 'Nenhum'; Tentado = $true; EfeitosConfirmados = 0; EfeitosNaoConfirmados = 2 }
        [pscustomobject]@{ Modulo = 'm5'; Status = 'CONCLUÍDO'; Simulado = $false; Realizado = $true; Efeito = 'Confirmado'; Tentado = $true; EfeitosConfirmados = 3; EfeitosNaoConfirmados = 1 }
        [pscustomobject]@{ Modulo = 'm6'; Status = 'PARCIAL'; Simulado = $false; Realizado = $false; Efeito = 'Parcial'; Tentado = $true; EfeitosConfirmados = 1; EfeitosNaoRealizados = 1 }
        [pscustomobject]@{ Modulo = 'm7'; Status = 'FALHOU'; Simulado = $false; Realizado = $false; Efeito = 'Nenhum'; Tentado = $true }
        [pscustomobject]@{ Modulo = 'm8'; Status = 'NÃO EXECUTADO'; Simulado = $false; Realizado = $false; Efeito = 'Nenhum'; Tentado = $false })
    Reset-Cenario; $snap = New-SnapshotExecucao; $snap.Modulos = @($mods | ForEach-Object { $_ | Add-Member -Force -NotePropertyName ProximoPasso -NotePropertyValue '' -PassThru })
    $con = @(Get-LinhasRelatorioFinal -Snapshot $snap | ForEach-Object { $_.Texto }); $html = ConvertTo-RelatorioHtml -Snapshot $snap
    $ruim = @(foreach ($m in $mods) { $tc = Get-TextoEfeitoModulo -Modulo $m; $th = Get-TextoEfeitoModulo -Modulo $m -Detalhado
        $lc = @($con | Where-Object { $_ -match ('^{0}\s' -f $m.Modulo) }) | Select-Object -First 1
        if (-not $lc -or $lc -notmatch [regex]::Escape(" | $tc")) { "console $($m.Modulo): [$lc] sem [$tc]" }
        if ($html -notmatch [regex]::Escape(('<td>{0}</td>' -f (ConvertTo-TextoHtml $th)))) { "html $($m.Modulo): sem [$th]" } })
    $nc4 = Get-TextoEfeitoModulo -Modulo $mods[3]; $nc5 = Get-TextoEfeitoModulo -Modulo $mods[4]
    $f = Get-AstCodigo -Caminho $ScriptPath; $fn = $f.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Get-TextoEfeitoModulo' }, $true)
    $imp = @(Get-ImpurezasFuncao -Funcao $fn -Permitidos @('Get-TextoEfeitoParcial', 'ForEach-Object', 'Where-Object'))
    if ($ruim.Count) { Write-Host ('      {0}' -f ($ruim -join ' | ')) -ForegroundColor Yellow }
    Test-TudoT ([ordered]@{ coerente = ($ruim.Count -eq 0); incerteza = ($nc4 -match 'NÃO confirmado') -and ($nc4 -match '\b2 alvo') -and ($nc4 -notmatch 'sem efeito novo'); parcialConfirmado = ($nc5 -match '3') -and ($nc5 -match '1') -and ($nc5 -match 'NÃO confirmado')
        semEfeito = ((Get-TextoEfeitoModulo -Modulo $mods[2]) -eq 'concluído sem efeito novo'); pura = ($imp.Count -eq 0) }) ("impurezas: {0}" -f ($imp -join ', ')) }
}

# =============================================================================
# relatório com alvos de TODAS as categorias nas DUAS tabelas (políticas e seleção), real e simulado; dados fictícios
function New-ItemPlanoT { param([string]$Nome, [string]$Sid, [string]$Acao, [string]$Estado = 'Autorizado', [string]$Regra = 'Local180')
    [pscustomobject]@{ Nome = $Nome; SID = $Sid; Tipo = 'Domínio'; SemPerfil = $false; Caminho = "C:\Users\$Nome"; Regra = $Regra; RegraRotulo = 'regra (teste)'; Estado = $Estado; Backup = 'Nenhum'
                       Acao = $Acao; BackupResultado = 'SEM BACKUP'; EstadoAD = 'NaoConsultado'; UltimoUsoLocalUtc = '2025-01-01T00:00:00Z'; UltimoLogonADUtc = $null; Motivos = @('motivo (teste)')
                       PosCondicao = $(if ($Acao -in @('Removido', 'Já ausente')) { [pscustomobject]@{ Completa = $true } } else { $null }); Revalidacao = 'Aprovada'; ResultadoExecucao = $null } }
function New-ItemSelT { param([string]$Nome, [string]$Sid, [string]$Acao, [string]$Estado = 'Autorizado')
    [pscustomobject]@{ Chave = "$Sid|C:\Users\$Nome"; Nome = $Nome; SID = $Sid; Caminho = "C:\Users\$Nome"; Tipo = 'Domínio'; Autoridade = 'EMPRESA'; Inventario = 'Consistente'; Estado = $Estado; Elegivel = ($Estado -eq 'Autorizado')
                       Ramo = 'Local364'; DiasSemUsoLocal = 400; UltimoUsoLocalUtc = '2025-09-01T00:00:00Z'; FonteLocal = 'Win32_UserProfile.LastUseTime'; PresencaAD = $null; PreSelecionado = $true; Selecionado = $true
                       EscolhaOperador = $null; Motivos = @(); Revalidacao = 'Aprovada'; Acao = $Acao; Backup = 'Nenhum (regra)'; PosCondicao = $null; ResultadoExecucao = $null } }
function Set-RelatorioN4T {
    Reset-Cenario
    $Script:ItensN4T = [ordered]@{
        'maria.removida' = New-ItemPlanoT 'maria.removida' "$DOM-2001" 'Removido'
        'joao.erro'      = New-ItemPlanoT 'joao.erro' "$DOM-2002" 'Erro (etapa Efeito)'
        'ana.ja'         = New-ItemPlanoT 'ana.ja' "$DOM-2003" 'Já ausente'
        'carlos.bloq'    = New-ItemPlanoT 'carlos.bloq' "$DOM-2004" 'nenhuma' 'Bloqueado'
        'hostil'         = New-ItemPlanoT '<img src=x onerror=alert(1)>' "$DOM-2005" 'Abortado na revalidação'
        'sim.erro'       = New-ItemPlanoT 'sim.erro' "$DOM-2006" 'Erro (simulação, etapa Efeito)'
        'sim.ok'         = New-ItemPlanoT 'sim.ok' "$DOM-2007" 'Simulado'
        'sel.removido'   = New-ItemSelT 'sel.removido' "$DOM-2008" 'Removido'
        'sel.abortado'   = New-ItemSelT 'sel.abortado' "$DOM-2009" 'Abortado na revalidação'
        'sel.ausente'    = New-ItemSelT 'sel.ausente' "$DOM-2010" 'Ausente (efeito não confirmado)' }
    $i = $Script:ItensN4T
    $p1 = [pscustomobject]@{ OperationId = 'TESTE-OP-REAL'; Escopo = 'Local180'; Modo = 'Remocao'; Origem = 'Teste'; Itens = @($i['maria.removida'], $i['joao.erro'], $i['ana.ja'], $i['carlos.bloq'], $i['hostil']); StatusConsultaAD = 'NaoConsultada'; ADConsultado = $false; ColetadaEmSeg = 1 }
    $p2 = [pscustomobject]@{ OperationId = 'TESTE-OP-SIM'; Escopo = 'Local180'; Modo = 'Simulacao'; Origem = 'Teste'; Itens = @($i['sim.erro'], $i['sim.ok']); StatusConsultaAD = 'NaoConsultada'; ADConsultado = $false; ColetadaEmSeg = 2 }
    $p3 = [pscustomobject]@{ OperationId = 'TESTE-OP-AVSEL'; Escopo = 'SemBackupSelecao'; Modo = 'Remocao'; Origem = 'Teste'; Itens = @($i['sel.removido'], $i['sel.abortado'], $i['sel.ausente']); StatusConsultaAD = 'Completa'; ADConsultado = $true; ColetadaEmSeg = 3
                             VersaoRegra = 1; Criterio = 'critério (teste)'; ReferenciaUtc = '2026-10-03T12:00:00Z'; Limites = $null; Autorizada = $true; MotivosAutorizacao = @(); Inventario = $null; Omitidos = @() }
    foreach ($p in $p1, $p2, $p3) { $p | Add-Member -Force -NotePropertyName Contadores -NotePropertyValue (Get-ContadoresPlano @($p.Itens)); Add-PlanoHistorico -Plano $p }
    $p3.Contadores = Get-ContadoresSelecao -Itens @($p3.Itens)
    [void]$Script:Estado.SelecoesSemBackup.Add([pscustomobject]@{ Plano = $p3; Natureza = 'Real'; PreSelecao = @(); SelecaoFinal = @(); Confirmacao = 'Confirmada'; OperationId = 'TESTE-OP-SEL'; Origem = 'Teste' })
    $Script:Estado.StatusFinal = 'SUCESSO PARCIAL'; $Script:Estado.ExitCodeFinal = 4
    $Script:SnapN4T = New-SnapshotExecucao
    return (ConvertTo-RelatorioHtml -Snapshot $Script:SnapN4T) }
# linhas filtráveis do HTML gerado (na ordem do documento): grupo do <tr>, atributos da célula de resultado, tabela e texto
function Get-LinhasHtmlT { param([string]$Html)
    $iSel = $Html.IndexOf('<h2>Seleção de perfis SEM BACKUP</h2>')
    @(foreach ($m in [regex]::Matches($Html, '(?s)<tr data-grupo="([a-z]+)">(.*?)</tr>')) {
        $corpo = $m.Groups[2].Value
        $td = [regex]::Match($corpo, '<td data-natureza="([a-z]*)"([^>]*)>')
        $at = [regex]::Match($td.Groups[2].Value, 'data-atencao="([a-z]*)"').Groups[1].Value
        $sid = [regex]::Match($corpo, 'SID (S-1-[0-9-]+)').Groups[1].Value
        $txt = ([Net.WebUtility]::HtmlDecode(([regex]::Replace($corpo, '<[^>]+>', ' '))) -replace '\s+', ' ').Trim()
        [pscustomobject]@{ Grupo = $m.Groups[1].Value; Natureza = $td.Groups[1].Value; Atencao = $at; Sid = $sid; Texto = $txt; Tabela = $(if ($iSel -ge 0 -and $m.Index -gt $iSel) { 'selecao' } else { 'politicas' }) } }) }
# oráculo: a PROJEÇÃO CENTRAL do item (nunca o HTML) diz atenção, grupo e natureza esperados de cada linha
function Get-EsperadoLinhaT { param([string]$Sid) $it = @($Script:ItensN4T.Values | Where-Object { $_.SID -eq $Sid }) | Select-Object -First 1
    $p = Get-ProjecaoAlvoExclusao -Item $it; [pscustomobject]@{ Atencao = [bool]$p.Atencao; Grupo = "$($p.Grupo)"; Natureza = "$($p.Natureza)".ToLowerInvariant(); Nome = "$($it.Nome)" } }
# executa o script FIXO extraído do HTML num DOM MÍNIMO fictício (JScript do Windows, ES3) e devolve as linhas visíveis por combinação
function Invoke-DomRelatorioT { param([string]$Html, [object[]]$Combinacoes, [switch]$Impressao)
    $linhas = @(Get-LinhasHtmlT $Html)
    $js = [regex]::Match($Html, '(?s)<script>(.*?)</script>').Groups[1].Value
    $esc = { param([string]$s) '"' + (($s -replace '\\', '\\') -replace '"', '\"' -replace "`r", '' -replace "`n", ' ') + '"' }
    $botoes = @([regex]::Matches($Html, '<button type="button" (data-filtro(?:-natureza)?)="([a-z]+)"') | ForEach-Object { '[{0},{1}]' -f (& $esc $_.Groups[1].Value), (& $esc $_.Groups[2].Value) })
    $temBusca = ($Html -match 'id="busca-alvos"')
    $lin = @($linhas | ForEach-Object { '{{g:{0},n:{1},a:{2},t:{3},tab:{4}}}' -f (& $esc $_.Grupo), (& $esc $_.Natureza), (& $esc $_.Atencao), (& $esc $_.Texto.ToLowerInvariant()), (& $esc $_.Tabela) })
    $comb = @($Combinacoes | ForEach-Object { '[{0},{1},{2}]' -f (& $esc $_[0]), (& $esc $_[1]), (& $esc $_[2]) })
    $dom = @'
function El(tag,at){this.tagName=tag;this.at=at||{};this.hidden=false;this.ls={};this.textContent='';this.open=false;this.filhos=[];this.parentNode=null;this.value='';this.className=''}
El.prototype.getAttribute=function(k){return this.at.hasOwnProperty(k)?this.at[k]:null};
El.prototype.setAttribute=function(k,v){this.at[k]=String(v)};
El.prototype.addEventListener=function(t,f){if(!this.ls[t]){this.ls[t]=[]}this.ls[t].push(f)};
El.prototype.dispara=function(t){var l=this.ls[t]||[];for(var i=0;i<l.length;i++){l[i].call(this,{type:t})}};
function casa(e,sel){var m=/^([a-z]*)(\[([a-z-]+)\])?$/.exec(sel);if(!m){throw new Error('seletor nao suportado: '+sel)}if(m[1]&&e.tagName!==m[1]){return false}if(m[3]&&e.getAttribute(m[3])===null){return false}return true}
function todos(raiz,sel,o){for(var i=0;i<raiz.filhos.length;i++){var f=raiz.filhos[i];if(casa(f,sel)){o.push(f)}todos(f,sel,o)}return o}
El.prototype.querySelectorAll=function(sel){return todos(this,sel,[])};
El.prototype.querySelector=function(sel){var r=this.querySelectorAll(sel);return r.length?r[0]:null};
function filho(p,e){e.parentNode=p;p.filhos.push(e);return e}
var raiz=new El('html',{});var ids={};
var document={documentElement:raiz,querySelectorAll:function(s){return raiz.querySelectorAll(s)},querySelector:function(s){return raiz.querySelector(s)},getElementById:function(i){return ids.hasOwnProperty(i)?ids[i]:null}};
var window={ls:{},addEventListener:function(t,f){if(!this.ls[t]){this.ls[t]=[]}this.ls[t].push(f)},dispara:function(t){var l=this.ls[t]||[];for(var i=0;i<l.length;i++){l[i].call(this,{type:t})}}};
var tb={politicas:filho(raiz,new El('tbody',{'data-tabela':'politicas'})),selecao:filho(raiz,new El('tbody',{'data-tabela':'selecao'}))};
for(var i=0;i<BOTOES.length;i++){var at={};at[BOTOES[i][0]]=BOTOES[i][1];at['aria-pressed']=(BOTOES[i][1]==='todos'||BOTOES[i][1]==='todas')?'true':'false';filho(raiz,new El('button',at))}
for(var i=0;i<LINHAS.length;i++){var L=LINHAS[i];var tr=filho(tb[L.tab],new El('tr',{'data-grupo':L.g}));var ta={'data-natureza':L.n};if(L.a!==''){ta['data-atencao']=L.a}filho(tr,new El('td',{}));filho(tr,new El('td',ta));tr.textContent=L.t}
var cont=filho(raiz,new El('span',{id:'contagem-alvos'}));ids['contagem-alvos']=cont;
if(TEM_BUSCA){var bu=filho(raiz,new El('input',{id:'busca-alvos'}));ids['busca-alvos']=bu}
var dts=[filho(raiz,new El('details',{})),filho(raiz,new El('details',{})),filho(raiz,new El('details',{}))];dts[1].open=true;
'@
    $driver = @'
function clica(a,v){var l=document.querySelectorAll('['+a+']');for(var i=0;i<l.length;i++){if(l[i].getAttribute(a)===v){l[i].dispara('click');return true}}return false}
function vis(){var r=document.querySelectorAll('tr[data-grupo]'),o=[];for(var i=0;i<r.length;i++){if(!r[i].hidden){o.push(i)}}return o.join(',')}
function pres(a){var l=document.querySelectorAll('['+a+']'),o=[];for(var i=0;i<l.length;i++){if(l[i].getAttribute('aria-pressed')==='true'){o.push(l[i].getAttribute(a))}}return o.join(',')}
var c0=document.getElementById('contagem-alvos');
for(var k=0;k<COMB.length;k++){var C=COMB[k];var ok1=clica('data-filtro',C[0]);var ok2=clica('data-filtro-natureza',C[1]);var b=document.getElementById('busca-alvos');var ok3=true;
 if(b){b.value=C[2];b.dispara('input')}else{ok3=(C[2]==='')}
 var n=/^([0-9]+)/.exec(c0.textContent||'');WScript.Echo('C|'+k+'|'+(ok1&&ok2&&ok3?1:0)+'|'+vis()+'|'+(n?n[1]:'?')+'|'+pres('data-filtro')+'|'+pres('data-filtro-natureza'))}
if(IMPRESSAO){var a0=[dts[0].open,dts[1].open,dts[2].open].join(',');window.dispara('beforeprint');var a1=[dts[0].open,dts[1].open,dts[2].open].join(',');window.dispara('afterprint');var a2=[dts[0].open,dts[1].open,dts[2].open].join(',');WScript.Echo('P|'+a0+'|'+a1+'|'+a2)}
WScript.Echo('FIM')
'@
    $texto = 'var LINHAS=[{0}];var BOTOES=[{1}];var COMB=[{2}];var TEM_BUSCA={3};var IMPRESSAO={4};' -f ($lin -join ','), ($botoes -join ','), ($comb -join ','), $(if ($temBusca) { 'true' } else { 'false' }), $(if ($Impressao) { 'true' } else { 'false' })
    $arq = Join-Path $Script:H.TmpBase ('dom-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.js')
    [IO.File]::WriteAllText($arq, ($texto + "`r`n" + $dom + "`r`n" + $js + "`r`n" + $driver), (New-Object Text.UnicodeEncoding($false, $true)))
    $cs = Join-Path $env:SystemRoot 'System32\cscript.exe'
    $saida = @(& $cs //Nologo //E:jscript $arq 2>&1 | ForEach-Object { "$_" })
    $res = @{}; foreach ($l in $saida) { if ($l -match '^C\|(\d+)\|(\d)\|([0-9,]*)\|([0-9?]+)\|([a-z,]*)\|([a-z,]*)$') { $res[[int]$Matches[1]] = [pscustomobject]@{ Ok = ($Matches[2] -eq '1'); Visiveis = @(if ($Matches[3]) { $Matches[3] -split ',' | ForEach-Object { [int]$_ } }); Contador = $Matches[4]; Filtro = $Matches[5]; Natureza = $Matches[6] } } }
    $imp = @($saida | Where-Object { $_ -like 'P|*' }) | Select-Object -First 1
    [pscustomobject]@{ Linhas = $linhas; Resultados = $res; Impressao = $imp; Fim = ($saida -contains 'FIM'); Saida = $saida } }
# visibilidade ESPERADA (oráculo da projeção) de cada linha numa combinação filtro × natureza × busca
function Get-VisiveisEsperadasT { param([object[]]$Linhas, [string]$F, [string]$N, [string]$B)
    @(for ($i = 0; $i -lt $Linhas.Count; $i++) { $e = Get-EsperadoLinhaT $Linhas[$i].Sid
        $vf = ($F -eq 'todos') -or (($F -eq 'atencao') -and $e.Atencao) -or (($F -ne 'atencao') -and ($e.Grupo -eq $F))
        $vn = ($N -eq 'todas') -or ($e.Natureza -eq $N)
        $vb = (-not $B) -or ($Linhas[$i].Texto.ToLowerInvariant().Contains($B.ToLowerInvariant()))
        if ($vf -and $vn -and $vb) { $i } }) }

if (Test-Grupo 'N4') {
Write-Host ''; Write-Host '=== N4 — ATENÇÃO É DIMENSÃO INDEPENDENTE NOS FILTROS DO HTML ===' -ForegroundColor Cyan
$Script:HtmlN4T = Set-RelatorioN4T
$Script:CscriptT = [IO.File]::Exists((Join-Path $env:SystemRoot 'System32\cscript.exe'))
Test-Caso -Id 'N4.1' -Tipo Reproducao 'Script REAL do relatório num DOM mínimo (JScript do Windows): "Exigem atenção" mostra o ERRO DE SIMULAÇÃO; atenção + Simulação mostra só ele; só Simulação mostra os simulados; atenção + Execução real mostra os de atenção reais (antes: atenção + simulação = zero linhas)' {
    if (-not $Script:CscriptT) { Write-Host '      cscript.exe ausente: o caso NÃO foi executado (não conta como aprovado)' -ForegroundColor Yellow; return $false }
    $comb = @(, @('atencao', 'todas', '')) + @(, @('atencao', 'simulada', '')) + @(, @('simulado', 'todas', '')) + @(, @('atencao', 'real', ''))
    $d = Invoke-DomRelatorioT $Script:HtmlN4T $comb
    $L = @($d.Linhas); $idx = { param([string]$nome) for ($i = 0; $i -lt $L.Count; $i++) { if ((Get-EsperadoLinhaT $L[$i].Sid).Nome -eq $nome) { return $i } }; -1 }
    $sim = & $idx 'sim.erro'; $joao = & $idx 'joao.erro'
    $r0 = $d.Resultados[0]; $r1 = $d.Resultados[1]; $r2 = $d.Resultados[2]; $r3 = $d.Resultados[3]
    Test-TudoT ([ordered]@{ executou = $d.Fim -and ($d.Resultados.Count -eq 4); atencao = $r0 -and ($r0.Visiveis -contains $sim) -and ($r0.Visiveis -contains $joao)
        atencaoSimulacao = $r1 -and (($r1.Visiveis -join ',') -eq "$sim"); simulacao = $r2 -and ($r2.Visiveis -contains $sim); atencaoReal = $r3 -and ($r3.Visiveis -contains $joao) -and ($r3.Visiveis -notcontains $sim) }) ("sim.erro=#{0}: atenção [{1}] atenção+sim [{2}] | saída: {3}" -f $sim, $(if ($r0) { $r0.Visiveis -join ',' }), $(if ($r1) { $r1.Visiveis -join ',' }), (($d.Saida | Select-Object -Last 2) -join ' / ')) }
Test-Caso -Id 'N4.2' -Tipo Reproducao 'Marcação: TODA linha filtrável das DUAS tabelas tem na célula de resultado data-atencao (sim/nao) IGUAL à projeção central e data-natureza; o grupo do <tr> continua o de sempre (a atenção não muda Grupo nem Natureza)' {
    $L = @(Get-LinhasHtmlT $Script:HtmlN4T)
    $ruim = @(foreach ($x in $L) { $e = Get-EsperadoLinhaT $x.Sid
        if ($x.Atencao -ne $(if ($e.Atencao) { 'sim' } else { 'nao' })) { "$($e.Nome): atenção [$($x.Atencao)] esperado $($e.Atencao)" }
        if ($x.Grupo -ne $e.Grupo) { "$($e.Nome): grupo $($x.Grupo) esperado $($e.Grupo)" }
        if ($x.Natureza -ne $e.Natureza) { "$($e.Nome): natureza $($x.Natureza) esperado $($e.Natureza)" } })
    if ($ruim.Count) { Write-Host ('      {0}' -f (($ruim | Select-Object -First 5) -join ' | ')) -ForegroundColor Yellow }
    Test-TudoT ([ordered]@{ linhas = ($L.Count -eq 10); duasTabelas = (@($L | Where-Object Tabela -eq 'selecao').Count -eq 3); coerente = ($ruim.Count -eq 0) }) }
Test-Caso -Id 'N4.3' -Tipo Reproducao 'Produto cartesiano filtro (5) × natureza (4) × busca (4, inclusive SID e texto inexistente) = 80 combinações nas duas tabelas: linhas visíveis e contador IGUAIS ao oráculo da projeção; aria-pressed acompanha os botões' {
    if (-not $Script:CscriptT) { Write-Host '      cscript.exe ausente: o caso NÃO foi executado (não conta como aprovado)' -ForegroundColor Yellow; return $false }
    $buscas = @('', 'maria', "$DOM-2006", 'zzz-inexistente')
    $comb = @(foreach ($f in 'todos', 'atencao', 'removido', 'jaausente', 'simulado') { foreach ($n in 'todas', 'real', 'simulada', 'leitura') { foreach ($b in $buscas) { , @($f, $n, $b) } } })
    $d = Invoke-DomRelatorioT $Script:HtmlN4T $comb
    $L = @($d.Linhas); $ruim = @()
    for ($k = 0; $k -lt $comb.Count; $k++) { $c = $comb[$k]; $r = $d.Resultados[$k]; $esp = @(Get-VisiveisEsperadasT $L $c[0] $c[1] $c[2])
        if (-not $r -or -not $r.Ok) { $ruim += "#$k sem resultado/controle ausente"; continue }
        if (($r.Visiveis -join ',') -ne ($esp -join ',')) { $ruim += ('#{0} {1}/{2}/{3}: visíveis [{4}] esperado [{5}]' -f $k, $c[0], $c[1], $c[2], ($r.Visiveis -join ','), ($esp -join ',')) }
        if ("$($r.Contador)" -ne "$($esp.Count)") { $ruim += ('#{0}: contador {1} esperado {2}' -f $k, $r.Contador, $esp.Count) }
        if ($r.Filtro -ne $c[0] -or $r.Natureza -ne $c[1]) { $ruim += ('#{0}: aria-pressed {1}/{2}' -f $k, $r.Filtro, $r.Natureza) } }
    if ($ruim.Count) { Write-Host ('      {0} divergência(s): {1}' -f $ruim.Count, (($ruim | Select-Object -First 4) -join ' | ')) -ForegroundColor Yellow }
    Test-TudoT ([ordered]@{ executou = $d.Fim -and ($d.Resultados.Count -eq 80); combinacoes = ($ruim.Count -eq 0) }) }
Test-Caso -Id 'N4.4' -Tipo Regressao 'Sem JavaScript: filtros e busca ocultos (só com a classe js), todas as linhas visíveis (nenhum hidden), nome hostil ESCAPADO; um único script, fixo e autorizado pelo hash da CSP; nenhum recurso externo' {
    $h = $Script:HtmlN4T
    $js = [regex]::Match($h, '(?s)<script>(.*?)</script>').Groups[1].Value
    $sha = [Security.Cryptography.SHA256]::Create(); $hj = [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($js))); $sha.Dispose()
    $csp = [regex]::Match($h, "script-src 'sha256-([^']+)'").Groups[1].Value
    # Refino 7.3: navegacao interna e permitida, recurso externo continua proibido.
    # Cada href precisa ser fragmento local e resolver um id existente; nunca URL ou javascript.
    $idsLocais730=@([regex]::Matches($h,'\bid="([^"]+)"')|ForEach-Object{$_.Groups[1].Value})
    $refsLocais730=@([regex]::Matches($h,'\bhref="([^"]*)"')|ForEach-Object{$_.Groups[1].Value})
    $refsRuins730=@($refsLocais730|Where-Object{$_ -notmatch '^#[A-Za-z0-9_-]+$' -or $idsLocais730 -cnotcontains $_.Substring(1)})
    Test-TudoT ([ordered]@{ semJs = ($h -match '\.filtros\{display:none') -and ($h -match '\.js \.filtros\{display:flex') -and ($h -notmatch '<tr[^>]*\shidden'); escape = ($h -notmatch '<img src=x') -and ($h -match '&lt;img src=x')
        unico = ([regex]::Matches($h, '<script').Count -eq 1) -and ($js -ceq ($Script:ScriptRelatorioHtml -replace "`r`n", "`n")); csp = ($csp -and $csp -eq $hj); externo = ($h -notmatch 'https?://') -and ($h -notmatch '<link') -and ($h -notmatch '<[^>]*\s(src|action|formaction)\s*=') -and ($refsRuins730.Count -eq 0) -and ([regex]::Matches($h,'\bhref\s*=').Count -eq $refsLocais730.Count) -and ($h -notmatch '<[^>]*\son[a-z]+\s*=') }) }
Test-Caso -Id 'N4.5' -Tipo Reproducao 'Busca acessível e combinada: campo de busca com rótulo (aria-label) dentro dos filtros (oculto sem JS), contador com aria-live e a quebra por tabela (políticas · seleção) quando as duas têm linhas' {
    if (-not $Script:CscriptT) { Write-Host '      cscript.exe ausente: o caso NÃO foi executado (não conta como aprovado)' -ForegroundColor Yellow; return $false }
    $h = $Script:HtmlN4T
    $campo = [regex]::Match($h, '<input type="search" id="busca-alvos"[^>]*>').Value
    $filtros = [regex]::Match($h, '(?s)<div class="filtros"[^>]*>(?:(?!</div>).)*id="busca-alvos"').Success
    $txt = [regex]::Match($Script:ScriptRelatorioHtml, "seleção: '").Success
    Test-TudoT ([ordered]@{ campo = [bool]$campo -and ($campo -match 'aria-label="[^"]+"'); dentroDosFiltros = $filtros; live = ($h -match 'id="contagem-alvos"[^>]*aria-live="polite"'); quebra = $txt; tbody = ($h -match '<tbody data-tabela="selecao">') -and ($h -match '<tbody data-tabela="politicas">') }) }
Test-Caso -Id 'N4.6' -Tipo Regressao 'Impressão: antes de imprimir os <details> fechados abrem; depois voltam como estavam (o aberto continua aberto); CSS de impressão mostra todas as linhas e esconde os controles' {
    if (-not $Script:CscriptT) { Write-Host '      cscript.exe ausente: o caso NÃO foi executado (não conta como aprovado)' -ForegroundColor Yellow; return $false }
    $d = Invoke-DomRelatorioT $Script:HtmlN4T @() -Impressao
    $h = $Script:HtmlN4T
    Test-TudoT ([ordered]@{ executou = $d.Fim; detalhes = ("$($d.Impressao)" -eq 'P|false,true,false|true,true,true|false,true,false'); linhas = ($h -match 'tr\[data-grupo\]\{display:table-row!important\}'); controles = ($h -match '\.filtros(?:,\.atalhos)?\{display:none!important\}') }) ("impressão: {0}" -f $d.Impressao) }
}

# =============================================================================
if (Test-Grupo 'H') {
Write-Host ''; Write-Host '=== H — RELATÓRIO HTML: RESUMO, PENDÊNCIAS, EFEITOS, HISTÓRICO, ACESSIBILIDADE E IMPRESSÃO ===' -ForegroundColor Cyan
if (-not $Script:HtmlN4T) { $Script:HtmlN4T = Set-RelatorioN4T }
Test-Caso -Id 'H1' -Tipo Reproducao 'Cabeçalho abre com o resultado global, o código, o MODO (real/simulação), a DURAÇÃO e as identidades (conta da sessão e conta de execução) — antes modo, duração e identidades só no bloco de fatos' {
    Reset-Cenario
    $Script:Estado.Identidade = [pscustomobject]@{ Sessao = [pscustomobject]@{ Conta = 'EMPRESA\maria' }; Execucao = [pscustomobject]@{ Conta = 'EMPRESA\suporte.admin' } }
    $Script:Estado.StatusFinal = 'SUCESSO'; $Script:Estado.ExitCodeFinal = 0
    $h = ConvertTo-RelatorioHtml -Snapshot (New-SnapshotExecucao)
    $cab = [regex]::Match($h, '(?s)<header\b[^>]*>.*?</header>').Value
    Test-TudoT ([ordered]@{ resultado = ($cab -match 'SUCESSO') -and ($cab -match 'Código de saída: 0'); modo = ($cab -match 'Modo: Interativo'); duracao = ($cab -match 'Duração: '); sessao = ($cab -match 'EMPRESA\\maria'); execucao = ($cab -match 'EMPRESA\\suporte\.admin') }) ($cab -replace '<[^>]+>', ' ' -replace '\s+', ' ') }
Test-Caso -Id 'H2' -Tipo Reproducao 'Pendências e próximos passos ANTES do detalhe: seção própria com o próximo passo de cada módulo que tem um, a contagem de alvos que exigem atenção e de efeitos não confirmados; vem antes de "Resultado por módulo" e de "Detalhes por alvo"' {
    $h = $Script:HtmlN4T
    $i = $h.IndexOf('<h2>Pendências e próximos passos</h2>'); $iMod = $h.IndexOf('<h2>Resultado por módulo</h2>'); $iDet = $h.IndexOf('<h2>Detalhes por alvo</h2>')
    $sec = if ($i -ge 0) { $h.Substring($i, [Math]::Max(0, $iMod - $i)) } else { '' }
    $nAt = @($Script:ItensN4T.Values | Where-Object { (Get-ProjecaoAlvoExclusao -Item $_).Atencao }).Count; $nNc = [int]$Script:SnapN4T.Metricas.Efeitos.Desconhecidos
    Test-TudoT ([ordered]@{ secao = ($i -ge 0); antes = ($i -ge 0) -and ($i -lt $iMod) -and ($i -lt $iDet); atencao = ($nAt -eq 6) -and ($sec -match ('{0} alvo\(s\) exigem atenção' -f $nAt)); naoConfirmado = ($nNc -eq 2) -and ($sec -match ('{0} alvo\(s\) com efeito ou pós-condição NÃO confirmados' -f $nNc)) }) ("seção: {0}" -f (($sec -replace '<[^>]+>', ' ' -replace '\s+', ' ').Trim())) }
Test-Caso -Id 'H3' -Tipo Reproducao 'Efeitos separados: a tabela "Efeitos desta execução" distingue removidos nesta execução, já ausentes, preservados, efeito NÃO confirmado, simulados e NÃO executados (avaliados/autorizados), com a mesma contagem da projeção (Get-ResumoEfeitosAlvos)' {
    $h = $Script:HtmlN4T; $ef = $Script:SnapN4T.Metricas.Efeitos
    $tab = [regex]::Match($h, '(?s)<h2>Efeitos desta execução</h2>.*?</table>').Value
    $linha = { param([string]$r) [regex]::Match($tab, ('<tr><td>{0}</td><td class="num[^"]*">(\d+)</td>' -f [regex]::Escape($r))).Groups[1].Value }
    Test-TudoT ([ordered]@{ removidos = ((& $linha 'Removidos nesta execução') -eq "$($ef.RemovidosNovos)"); ja = ((& $linha 'Já ausentes') -eq "$($ef.JaAusentes)"); preservados = ((& $linha 'Preservados') -eq "$($ef.Preservados)")
        naoConfirmado = ((& $linha 'Efeito não confirmado (desconhecido)') -eq "$($ef.Desconhecidos)"); simulados = ((& $linha 'Simulados') -eq "$($ef.Simulados)"); naoExecutados = ((& $linha 'Não executados (avaliados ou autorizados)') -eq "$($ef.NaoExecutados)") }) ($tab -replace '<[^>]+>', ' ' -replace '\s+', ' ') }
Test-Caso -Id 'H4' -Tipo Regressao 'Histórico por OperationId preservado: uma linha por operação registrada com o OperationId em fonte mono; as etapas da política e da seleção mostram o OperationId' {
    Reset-Cenario; $null = Add-OperacaoRegistro -Tipo 'Teste' -Rotulo 'operação A' -Modulo 'Perfis' -Itens 1 -Ignorados 0 -InicioSeg 1 -Resultado 'ok'; $null = Add-OperacaoRegistro -Tipo 'Teste' -Rotulo 'operação B' -Modulo 'Perfis' -Itens 2 -Ignorados 0 -InicioSeg 2 -Resultado 'ok'
    $h = ConvertTo-RelatorioHtml -Snapshot (New-SnapshotExecucao); $n = $Script:RegistroOperacoes.Count
    $hist = [regex]::Match($h, '(?s)Histórico das etapas</h2>.*?</table>').Value
    Test-TudoT ([ordered]@{ linhas = ([regex]::Matches($hist, '<tr><td class="mono">[^<]+</td>').Count -eq $n) -and ($n -ge 2); n4 = ($Script:HtmlN4T -match 'TESTE-OP-REAL') -and ($Script:HtmlN4T -match 'TESTE-OP-SEL') }) }
Test-Caso -Id 'H5' -Tipo Reproducao 'Acessibilidade e impressão A4: fonte do SISTEMA (system-ui), foco visível também no campo de busca, cabeçalho da tabela REPETIDO em cada página impressa, linhas sem quebra interna, controles fora da impressão, todos os detalhes visíveis' {
    $h = $Script:HtmlN4T; $css = [regex]::Match($h, '(?s)<style>(.*?)</style>').Groups[1].Value
    Test-TudoT ([ordered]@{ fonte = ($css -match 'font:[^;]*system-ui'); foco = ($css -match 'input:focus-visible') -and ($css -match ':focus-visible\{outline:3px'); thead = ($css -match '@media print\{[^@]*thead\{display:table-header-group\}')
        linha = ($css -match 'tr\{break-inside:avoid\}'); controles = ($css -match '\.filtros(?:,\.atalhos)?\{display:none!important\}'); detalhes = ($css -match 'details>\*\{display:block\}'); a4 = ($css -match '@page\{size:A4') }) }
Test-Caso -Id 'H6' -Tipo Regressao 'Documento longo: 1000 alvos com nomes e caminhos LONGOS e acentuados — todas as linhas presentes com data-atencao, nada cortado, escape preservado e o documento fecha (</html>)' {
    Reset-Cenario
    $its = @(for ($k = 1; $k -le 1000; $k++) { New-ItemPlanoT ('usuário.com.nome.muito.longo.{0:0000}.ção' -f $k) ('{0}-{1}' -f $DOM, (30000 + $k)) $(if ($k % 3) { 'Removido' } else { 'Erro (etapa Efeito)' }) })
    foreach ($x in $its) { $x.Caminho = 'C:\Users\' + ('pasta-com-caminho-extenso-' * 4) + $x.Nome }
    $p = [pscustomobject]@{ OperationId = 'TESTE-OP-LONGO'; Escopo = 'Local180'; Modo = 'Remocao'; Origem = 'Teste'; Itens = $its; Contadores = (Get-ContadoresPlano $its); StatusConsultaAD = 'NaoConsultada'; ADConsultado = $false; ColetadaEmSeg = 1 }
    Add-PlanoHistorico -Plano $p; $Script:Estado.StatusFinal = 'SUCESSO PARCIAL'; $Script:Estado.ExitCodeFinal = 4
    $h = ConvertTo-RelatorioHtml -Snapshot (New-SnapshotExecucao)
    Test-TudoT ([ordered]@{ linhas = ([regex]::Matches($h, '<tr data-grupo="').Count -eq 1000); atencao = ([regex]::Matches($h, 'data-atencao="(sim|nao)"').Count -eq 1000); caminho = ($h -match [regex]::Escape(('pasta-com-caminho-extenso-' * 4) + 'usuário.com.nome.muito.longo.0999.ção')); fim = $h.TrimEnd().EndsWith('</html>') }) }
}

# =============================================================================
# backup na SANDBOX (trazido da Revisao780): robocopy SIMULADO copia a árvore dentro da pasta temporária da suíte
function Set-BackupSandbox { param([int]$Codigo = 1)
    $Script:RoboCodigo = $Codigo; $Script:NaoCopiarT = @()
    Set-Mock 'Invoke-NativeCommand' { param($Arquivo, $Argumentos) Add-Chamada "Nativo:$Arquivo"
        $o = $Argumentos[0]; $d = $Argumentos[1]; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $d -Force | Out-Null
        foreach ($i in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $o -Force | Where-Object { $Script:NaoCopiarT -notcontains $_.Name })) { Microsoft.PowerShell.Management\Copy-Item -LiteralPath $i.FullName -Destination $d -Recurse -Force }
        [pscustomobject]@{ Codigo = $Script:RoboCodigo; Saida = ''; Linhas = @(); Sucesso = ($Script:RoboCodigo -lt 8); ErroInicializacao = $null } }
    Set-RotaCim 'Win32_LogicalDisk' { param($f) [pscustomobject]@{ DeviceID = 'C:'; FreeSpace = [double]500GB; Size = [double]1TB; FileSystem = 'NTFS' } }
    Set-Mock 'Get-CimInstance' $Script:MockCim }
function New-PerfilArquivos { param([string]$Nome = 'maria')
    $dir = Join-Path $Script:RaizPerfis $Nome
    if (Microsoft.PowerShell.Management\Test-Path -LiteralPath $dir) { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $dir -Recurse -Force }
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path (Join-Path $dir 'Documents') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $dir 'NTUSER.DAT'), 'hive fictício'); [IO.File]::WriteAllText((Join-Path $dir 'Documents\a.txt'), 'conteúdo A'); [IO.File]::WriteAllText((Join-Path $dir 'Documents\b.txt'), 'conteúdo B mais longo')
    [pscustomobject]@{ Nome = $Nome; SID = $SID_A; Perfil = $dir; Tipo = 'Domínio' } }
function Invoke-BackupT { param($U) $tmpOrig = $env:TEMP; $env:TEMP = Join-Path $env:SystemRoot 'Temp'
    try { return [bool](& { Backup-UserProfile -Usuario $U -Regra 'Local180' } 6> $null) } finally { $env:TEMP = $tmpOrig } }
function Get-BkpRaiz { Join-Path $Script:H.TmpBase ('bkp-' + [guid]::NewGuid().ToString('N').Substring(0, 6)) }
function Get-ManifestosT { @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:Config.DestinoBackup -Filter '*.manifesto.json' -ErrorAction SilentlyContinue) }
$Script:HashOriginalT = ${function:Get-HashArquivo}
# backup completo na sandbox; cada SHA-256 de arquivo pedido pelo produto é contado (o manifesto à parte)
function New-BackupT { param([bool]$Estrito)
    Reset-Cenario; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Config.DestinoBackup = (Get-BkpRaiz); $Script:Config.VerificarIntegridadeBackupPorHash = $Estrito
    Set-BackupSandbox
    Set-Mock 'Get-HashArquivo' { param([string]$Caminho) Add-Chamada ('Hash:{0}' -f $(if ($Caminho -like '*.manifesto.json*') { 'manifesto' } else { 'arquivo' })); & $Script:HashOriginalT -Caminho $Caminho }
    $ok = Invoke-BackupT (New-PerfilArquivos)
    $man = @(Get-ManifestosT) | Select-Object -First 1
    $j = if ($man) { [IO.File]::ReadAllText($man.FullName) | ConvertFrom-Json } else { $null }
    [pscustomobject]@{ Ok = $ok; Manifesto = $(if ($man) { $man.FullName } else { $null }); Json = $j; Destino = $(if ($j) { "$($j.Destino)" } else { $null }); HashesArquivo = (Get-Chamadas 'Hash:arquivo') } }
$Script:FerramentaManT = Join-Path $Script:RaizPacoteT 'Tools\Test-ManifestoBackup.ps1'
function Invoke-FerramentaManT { param([string]$Manifesto, [string]$Pasta = '')
    if (-not [IO.File]::Exists($Script:FerramentaManT)) { return [pscustomobject]@{ Codigo = -1; Saida = 'ferramenta ausente' } }
    # outro processo do MESMO motor: a saída (Write-Host) chega como texto, sem juntar fluxos nesta suíte (Revisao770 O1)
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $Script:FerramentaManT, '-Manifesto', $Manifesto); if ($Pasta) { $a += @('-Pasta', $Pasta) }
    $s = @(& (Get-Process -Id $PID).Path @a 2>&1 | ForEach-Object { "$_" }); [pscustomobject]@{ Codigo = $LASTEXITCODE; Saida = ($s -join "`n") } }
function Get-FotoPastaT { param([string]$Dir) @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Dir -Recurse -Force -File | Sort-Object FullName | ForEach-Object { '{0}|{1}|{2}' -f $_.FullName, $_.Length, (Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash }) -join "`n" }

if (Test-Grupo 'R') {
Write-Host ''; Write-Host '=== R — REFINAMENTOS: MANIFESTO VERIFICÁVEL, PUBLICAÇÃO CONFERIDA, TRANSIÇÕES DO EXECUTOR ===' -ForegroundColor Cyan
Test-Caso -Id 'R1' -Tipo Reproducao 'Backup com a verificação ESTRITA por hash (VerificarIntegridadeBackupPorHash=true): o manifesto guarda o SHA-256 de CADA arquivo (os já calculados), igual ao do arquivo copiado, e declara HashPorArquivo=true' {
    $b = New-BackupT -Estrito $true
    if (-not $b.Ok -or -not $b.Json) { return $false }
    $itens = @($b.Json.Itens); $ruim = @(foreach ($i in $itens) { $f = Join-Path $b.Destino $i.Caminho
        $h = (Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash
        if (-not $i.PSObject.Properties['Sha256'] -or "$($i.Sha256)" -ne $h) { $i.Caminho } })
    Test-TudoT ([ordered]@{ itens = ($itens.Count -eq 3); hashes = ($ruim.Count -eq 0); declarado = $b.Json.PSObject.Properties['HashPorArquivo'] -and ($b.Json.HashPorArquivo -eq $true) }) ("sem hash ou diferente: {0}" -f ($ruim -join ', ')) }
Test-Caso -Id 'R2' -Tipo Regressao 'Backup no modo PADRÃO: nenhum SHA-256 de arquivo é calculado só para o manifesto (0 leituras integrais; só o hash do manifesto), os itens continuam com caminho, tamanho e data, HashPorArquivo=false quando declarado' {
    $b = New-BackupT -Estrito $false
    if (-not $b.Ok -or -not $b.Json) { return $false }
    $itens = @($b.Json.Itens)
    Test-TudoT ([ordered]@{ semLeitura = ($b.HashesArquivo -eq 0); campos = (@($itens | Where-Object { -not ($_.PSObject.Properties['Caminho'] -and $_.PSObject.Properties['Tamanho'] -and $_.PSObject.Properties['ModificadoUtc']) }).Count -eq 0)
        semSha = (@($itens | Where-Object { $_.PSObject.Properties['Sha256'] }).Count -eq 0); declarado = (-not $b.Json.PSObject.Properties['HashPorArquivo']) -or ($b.Json.HashPorArquivo -eq $false) }) ("leituras de hash de arquivo: {0}" -f $b.HashesArquivo) }
Test-Caso -Id 'R3' -Tipo Reproducao 'Verificação OFFLINE (Tools\Test-ManifestoBackup.ps1, sem a origem): conferido por SHA-256 => 0; conteúdo trocado com o MESMO tamanho => 1 (HASH DIVERGENTE); arquivo faltando => 1; manifesto sem hash por arquivo => 4 (só tamanho); manifesto inválido ou com caminho fora da pasta => 2; nada é gravado' {
    $b = New-BackupT -Estrito $true
    if (-not $b.Ok -or -not $b.Json) { return $false }
    $antes = Get-FotoPastaT $b.Destino
    $ok0 = Invoke-FerramentaManT $b.Manifesto
    $semEscrita = ((Get-FotoPastaT $b.Destino) -eq $antes)
    $alvo = Join-Path $b.Destino 'Documents\a.txt'; $bytes = [IO.File]::ReadAllBytes($alvo); $bytes[0] = [byte](($bytes[0] + 1) % 256); [IO.File]::WriteAllBytes($alvo, $bytes)
    $trocado = Invoke-FerramentaManT $b.Manifesto
    Microsoft.PowerShell.Management\Remove-Item -LiteralPath $alvo -Force; $faltando = Invoke-FerramentaManT $b.Manifesto
    $p = New-BackupT -Estrito $false; $soTamanho = Invoke-FerramentaManT $p.Manifesto
    $inv = Join-Path $Script:H.TmpBase ('man-invalido-' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.manifesto.json'); [IO.File]::WriteAllText($inv, '{ isto não é JSON')
    $invalido = Invoke-FerramentaManT $inv $p.Destino
    $j = [IO.File]::ReadAllText($p.Manifesto) | ConvertFrom-Json; $j.Itens[0].Caminho = '..\..\fora.txt'
    $trav = Join-Path $Script:H.TmpBase ('man-travessia-' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.manifesto.json'); [IO.File]::WriteAllText($trav, ($j | ConvertTo-Json -Depth 5))
    $travessia = Invoke-FerramentaManT $trav $p.Destino
    Test-TudoT ([ordered]@{ conferido = ($ok0.Codigo -eq 0); semEscrita = $semEscrita; trocado = ($trocado.Codigo -eq 1) -and ($trocado.Saida -match 'HASH DIVERGENTE'); faltando = ($faltando.Codigo -eq 1) -and ($faltando.Saida -match 'FALTANDO')
        soTamanho = ($soTamanho.Codigo -eq 4) -and ($soTamanho.Saida -match 'sem SHA-256 por arquivo'); invalido = ($invalido.Codigo -eq 2); travessia = ($travessia.Codigo -eq 2) -and ($travessia.Saida -match 'fora da pasta') }) ("códigos: {0}/{1}/{2}/{3}/{4}/{5}" -f $ok0.Codigo, $trocado.Codigo, $faltando.Codigo, $soTamanho.Codigo, $invalido.Codigo, $travessia.Codigo) }
# publicação do JSON e do HTML com a conferência do arquivo final (SHA-256 do .tmp gravado × do publicado)
function Invoke-PublicacaoT { param([scriptblock]$Hash, [string]$Modo = 'Interativo', [switch]$Exigir)
    Reset-Cenario; $Script:Estado.ModoEfetivo = $Modo; $null = New-LogPastaT; $Script:Config.GerarRelatorioJson = $true; $Script:Config.ExigirRelatorioJsonNoCorporativo = [bool]$Exigir
    if (-not $Script:Estado.Contains('Publicacoes') -or $null -eq $Script:Estado.Publicacoes) { $Script:Estado.Publicacoes = New-Object System.Collections.ArrayList } else { $Script:Estado.Publicacoes.Clear() }
    Set-Mock 'Test-Path' { [CmdletBinding()] param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath, [string]$PathType) $c = if ($LiteralPath) { $LiteralPath } else { $Path }; if ($c -match '^(?i)(HK|Registry)') { return $false }
        if ($PathType) { return (Microsoft.PowerShell.Management\Test-Path -LiteralPath $c -PathType $PathType) }; Microsoft.PowerShell.Management\Test-Path -LiteralPath $c }
    if ($Hash) { Set-Mock 'Get-HashArquivo' $Hash }
    $Script:Estado.StatusFinal = 'SUCESSO'; $Script:Estado.ExitCodeFinal = 0
    $snap = New-SnapshotExecucao
    & { Write-JsonReport } 6> $null *> $null
    & { Write-HtmlReport -Snapshot $snap -Publicacoes @($Script:Estado.Publicacoes) } *> $null
    $pub = @{}; foreach ($p in @($Script:Estado.Publicacoes)) { $pub["$($p.Artefato)"] = $p }
    $con = (@(Get-LinhasRelatorioFinal -Snapshot $snap -Publicacoes @($Script:Estado.Publicacoes)) | ForEach-Object { $_.Texto }) -join "`n"
    $tmp = @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath (Split-Path $Script:Estado.LogFile -Parent) -Filter '*.tmp' -ErrorAction SilentlyContinue).Count
    [pscustomobject]@{ Json = $pub['JSON']; Html = $pub['HTML']; Console = $con; Tmp = $tmp; JsonObrigatorioFalhou = [bool]$Script:Estado.JsonObrigatorioFalhou } }
Test-Caso -Id 'R4' -Tipo Reproducao 'Hash do publicado INDISPONÍVEL (Get-HashArquivo devolve nulo): JSON e HTML continuam publicados, mas o registro diz "integridade NÃO verificada" (SHA-256 nulo explícito) e o console nunca diz "publicado e conferido" para eles' {
    $r = Invoke-PublicacaoT -Hash { param([string]$Caminho) $null }
    $lin = @(($r.Console -split "`n") | Where-Object { $_ -match '^Relatório (JSON|HTML)' })
    Test-TudoT ([ordered]@{ publicados = $r.Json -and $r.Html -and ("$($r.Json.Estado)" -eq 'Publicado') -and ("$($r.Html.Estado)" -eq 'Publicado'); nulo = $r.Json -and (-not $r.Json.Sha256) -and (-not $r.Html.Sha256)
        motivo = $r.Json -and ("$($r.Json.Motivo)" -match 'NÃO verificada') -and ("$($r.Html.Motivo)" -match 'NÃO verificada'); console = ($lin.Count -eq 2) -and (@($lin | Where-Object { $_ -match 'publicado e conferido' }).Count -eq 0) -and (@($lin | Where-Object { $_ -match 'NÃO verificada' }).Count -eq 2) }) ($lin -join ' / ') }
Test-Caso -Id 'R5' -Tipo Reproducao 'Arquivo PUBLICADO diferente do gravado (SHA-256 do final × do .tmp): publicação FALHA com o motivo, nenhum .tmp sobra; sem exigência, o status não muda; no corporativo com o JSON obrigatório, a falha é a de sempre (JsonObrigatorioFalhou)' {
    $Script:ContaHashT = 0
    $dif = { param([string]$Caminho) $Script:ContaHashT++; if ($Caminho -like '*.tmp') { 'A' * 64 } else { 'B' * 64 } }
    $r = Invoke-PublicacaoT -Hash $dif
    $c = Invoke-PublicacaoT -Hash $dif -Modo 'Corporativo' -Exigir
    Test-TudoT ([ordered]@{ jsonFalhou = $r.Json -and ("$($r.Json.Estado)" -eq 'Falhou') -and ("$($r.Json.Motivo)" -match 'difere'); htmlFalhou = $r.Html -and ("$($r.Html.Estado)" -eq 'Falhou'); semTmp = ($r.Tmp -eq 0)
        statusIntacto = (-not $r.JsonObrigatorioFalhou); obrigatorio = $c.JsonObrigatorioFalhou }) ("json={0}/{1} html={2} tmp={3}" -f $(if ($r.Json) { $r.Json.Estado }), $(if ($r.Json) { $r.Json.Motivo }), $(if ($r.Html) { $r.Html.Estado }), $r.Tmp) }
Test-Caso -Id 'R6' -Tipo Regressao 'Publicação normal: JSON e HTML publicados e conferidos com o SHA-256 REAL do arquivo final; o console mostra "publicado e conferido (SHA-256 ...)"' {
    $r = Invoke-PublicacaoT
    $hj = if ($r.Json -and $r.Json.Caminho) { (Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath $r.Json.Caminho -Algorithm SHA256).Hash } else { '' }
    Test-TudoT ([ordered]@{ json = $r.Json -and ("$($r.Json.Estado)" -eq 'Publicado') -and ("$($r.Json.Sha256)" -eq $hj); html = $r.Html -and ("$($r.Html.Estado)" -eq 'Publicado') -and [bool]$r.Html.Sha256
        console = ($r.Console -match 'publicado e conferido \(SHA-256 [0-9A-F]{64}\)') }) }
Test-Caso -Id 'R7' -Tipo Contrato 'Tabela de TRANSIÇÕES do executor documentada (10h): Revalidação -> Backup -> Efeito -> Pós-condição com os estados, a ação e as guardas imediatamente antes de cada mutação' {
    $arq = @(Get-ArquivosFuncoesModulo -Caminho $ScriptPath | Where-Object { [IO.Path]::GetFileName($_) -eq '10h-Resultado-Exclusao.ps1' }) | Select-Object -First 1
    $t = if ($arq) { [IO.File]::ReadAllText($arq) } elseif ([IO.File]::Exists($Script:Psm1T)) { [regex]::Match([IO.File]::ReadAllText($Script:Psm1T), '(?s)#region 10h-Resultado-Exclusao\.ps1.*?#endregion 10h-Resultado-Exclusao\.ps1').Value } else { '' }
    Test-TudoT ([ordered]@{ tabela = ($t -match 'TRANSIÇÕES DO EXECUTOR'); etapas = ($t -match 'Revalidacao\s*->\s*Backup\s*->\s*Efeito\s*->\s*PosCondicao'); guardas = ($t -match 'imediatamente antes') -and ($t -match 'JaAusente') }) }
}

# =============================================================================
$Script:FxT = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxT[$f.Nome] = $f }
function Get-TelaP { param([string]$Nome, [int]$L = 80, [int]$A = 25, [hashtable]$Config = @{})
    Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; foreach ($k in $Config.Keys) { $Script:Config[$k] = $Config[$k] }
    Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu (Get-ModeloMenuAtual) -Largura $L -Altura $A -Politicas (Get-ModeloPoliticasAtual) }
function Get-TextoTelaP { param($Tela) ((@($Tela.Linhas) | ForEach-Object { (Get-TextosSegmentos $_) -join '' }) -join "`n") }
function Get-DetalhesP { param([string]$Nome, [int]$L = 80)
    Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; $Script:TelaDetT = New-Object System.Collections.ArrayList; $Script:LargDetT = $L
    Set-Mock 'Get-DimensoesConsole' { ConvertTo-DimensoesConsole -LarguraJanela $Script:LargDetT -LarguraBuffer $Script:LargDetT -AlturaJanela 40 }
    Set-Mock 'Write-LinhasTela' { param($Linhas) foreach ($l in @($Linhas)) { [void]$Script:TelaDetT.Add($l) } }
    $ant = $Silencioso; $Script:Silencioso = $false; Set-Variable -Name Silencioso -Value $false -Scope Script
    try { Show-DetalhesDiagnostico } finally { $Script:Silencioso = $ant; Set-Variable -Name Silencioso -Value $ant -Scope Script }
    ((@($Script:TelaDetT) | ForEach-Object { (Get-TextosSegmentos $_) -join '' }) -join "`n") }

if (Test-Grupo 'P') {
Write-Host ''; Write-Host '=== P — PAINEL: TAMANHOS, IDENTIDADE, DIAGNÓSTICO, VERSÃO E SELETOR (DADOS FICTÍCIOS) ===' -ForegroundColor Cyan
Test-Caso -Id 'P1' -Tipo Regressao 'Tamanhos 80x25, 80x45, 120x25, 120x45, 60x20 e 40x16: nenhuma linha passa da largura, as opções 0–14 continuam (todas as páginas) e o resumo da opção 7 (TPM, Secure Boot, UEFI) aparece' {
    $ruim = @()
    foreach ($d in @(@(80, 25), @(80, 45), @(120, 25), @(120, 45), @(60, 20), @(40, 16))) {
        foreach ($n in 'TodosConformes', 'ExecucaoOutraConta', 'UefiAguardandoReinicio') {
            $t = Get-TelaP $n $d[0] $d[1]; $ls = @($t.Linhas)
            $larg = @($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt ($d[0] - 1) }).Count
            $paginas = @(if ($t.PSObject.Properties['Paginas'] -and $t.Paginas) { @($t.Paginas) } else { , $ls })
            $nums = @(foreach ($pg in $paginas) { Get-OpcoesMenuTela -Linhas @($pg) | ForEach-Object { $_.Numero } }) + @(Get-OpcoesMenuTela -Linhas $ls | ForEach-Object { $_.Numero }) | Sort-Object -Unique
            $txt = Get-TextoTelaP $t
            if ($larg) { $ruim += "$n $($d -join 'x'): $larg linha(s) larga(s)" }
            if (@(0..14 | Where-Object { $nums -notcontains $_ }).Count -and $d[0] -ge 60) { $ruim += "$n $($d -join 'x'): opções [$($nums -join ',')]" }
            if ($d[0] -ge 60 -and -not (($txt -match 'TPM') -and ($txt -match 'Secure Boot') -and ($txt -match 'UEFI'))) { $ruim += "$n $($d -join 'x'): sem resumo de segurança" } } }
    if ($ruim.Count) { Write-Host ('      {0}' -f (($ruim | Select-Object -First 5) -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'P2' -Tipo Regressao 'Identidade: "Conta da sessão" e "Conta de execução" (o "executando como") distintas quando diferem; domínio da máquina e autoridade nos detalhes da opção 7 COMPLETOS mesmo quando o painel compacto os abrevia; SYSTEM sem sessão interativa' {
    $a = Get-TextoTelaP (Get-TelaP 'ExecucaoOutraConta' 80 25); $det = Get-DetalhesP 'ExecucaoOutraConta' 80
    $s = Get-TextoTelaP (Get-TelaP 'SessaoSistema' 120 40)
    Test-TudoT ([ordered]@{ sessao = ($a -match 'Conta da sessão:\s+EMPRESA\\maria'); execucao = ($a -match 'Conta de execução:\s+EMPRESA\\suporte\.admin'); dominioCompleto = ($det -match 'Domínio da máquina:?\s+empresa\.exemplo')
        autoridade = ($det -match 'Autoridade da sessão:?\s+EMPRESA'); sistema = ($s -match 'NT AUTHORITY\\SYSTEM') -and ($s -match 'sem sessão interativa') }) ("detalhes: {0}" -f ((@($det -split "`n") | Where-Object { $_ -match 'omínio|utoridade|áquina|ssão' }) -join ' / ')) }
Test-Caso -Id 'P3' -Tipo Regressao 'Versão de FONTE ÚNICA: nome sem versão duplicada e versão completa à direita saem de $Script:Versao (9.8.7 => "Manutenção Windows" e "v9.8.7 ·" uma vez); refinamento visual 7.3' {
    $v0 = $Script:Versao
    # 7.3.1 — estilo do painel de referência: o NOME está na faixa da moldura (sem versão) e a versão completa aparece uma vez na tela
    try { $Script:Versao = '9.8.7'; $t = Get-TelaP 'TodosConformes' 120 40; $ls = @($t.Linhas) } finally { $Script:Versao = $v0 }
    $fx = @(Find-SegmentoTela -Linhas @(, $ls[1]) -Texto 'MANUTENÇÃO WINDOWS  |  PAINEL TÉCNICO')
    ($fx.Count -eq 1) -and (@(Find-SegmentoTela -Linhas $ls -Padrao 'v9\.8\.7 ·').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '9\.8').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $ls -Padrao ([regex]::Escape($v0))).Count -eq 0) }
Test-Caso -Id 'P4' -Tipo Reproducao 'Diagnóstico: consulta AD COMPLETA porém ANTIGA (mais de 30 min) aparece como DESATUALIZADA (atenção), com a idade; recente continua "completa" sem marca; parcial, indisponível, falha e não feita continuam distintas e nunca "completa"' {
    $f = $Script:FxT['ContaLocalEmMaquinaAD']
    $ctx = { param([string]$Status, [double]$Idade) $c = [pscustomobject]@{ StatusConsultaAD = $Status; ColetadaEmSeg = 1000.0; Itens = @() }
        @(Get-ModeloContextoIdentidade -Identidade $f.Identidade -Ambiente ([pscustomobject]@{ Computador = 'PC-EXEMPLO'; PartOfDomain = $true; DominioDNS = 'empresa.exemplo'; IngressoVerificado = $true }) -ConsultaAD $c -AgoraSeg (1000.0 + $Idade)) | Where-Object { $_.Chave -eq 'ConsultaAD' } | Select-Object -First 1 }
    $velha = & $ctx 'Completa' 7200; $nova = & $ctx 'Completa' 60
    $outros = @('Parcial', 'Indisponivel', 'Falha', 'NaoConsultada' | ForEach-Object { & $ctx $_ 60 })
    Test-TudoT ([ordered]@{ velha = $velha -and ($velha.Valor -match 'DESATUALIZADA') -and ($velha.Valor -match 'completa') -and ($velha.Nivel -eq 'Atencao'); nova = $nova -and ($nova.Valor -notmatch 'DESATUALIZADA') -and ($nova.Nivel -eq 'Info')
        distintos = (@($outros | ForEach-Object { ($_.Valor -split '\s')[0] } | Sort-Object -Unique).Count -eq 4) -and (@($outros | Where-Object { $_.Valor -match '^completa' }).Count -eq 0) }) ("velha: {0} [{1}] | nova: {2}" -f $velha.Valor, $velha.Nivel, $nova.Valor) }
Test-Caso -Id 'P5' -Tipo Regressao 'Desenhar NUNCA coleta: tela principal, detalhes da opção 7 e seletor com CIM, processos nativos e AD como guardas que só registram — zero chamadas' {
    Set-EstadoFixtura -Fixtura $Script:FxT['ExecucaoOutraConta']
    $Script:ColetasT = 0
    Set-Mock 'Get-CimInstance' { [CmdletBinding()] param($ClassName, $Filter, $Namespace, $Query) $Script:ColetasT++; @() }
    Set-Mock 'Invoke-NativeCommand' { param($Arquivo, $Argumentos) $Script:ColetasT++; [pscustomobject]@{ Codigo = 0; Saida = ''; Linhas = @(); Sucesso = $true; ErroInicializacao = $null } }
    Set-Mock 'Read-ObjetoADPorSid' { param($Servidor, $DominioDns, $Sid, $TimeoutSeg) $Script:ColetasT++; $null }
    $null = Get-TelaP 'ExecucaoOutraConta' 120 40; $null = Get-DetalhesP 'ExecucaoOutraConta' 100
    $Script:ColetasT -eq 0 }
Test-Caso -Id 'P6' -Tipo Regressao 'Seletor: nome, dias locais (s/prova quando sem prova), presença no AD, elegibilidade e motivo visíveis; bloqueado aparece [bloq] e não é selecionável; SID e caminho nos detalhes; confirmação "EXCLUIR <n>" no plano' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT
    $Script:PerfilB = New-PerfilT 'carregado.EMPRESA' $SID_B 500 -Carregado; [void]$Script:PerfisT.Add($Script:PerfilB)
    $p = Get-PlanoSelT; $m = New-ModeloSelecao -Itens @($p.Itens)
    $r = Add-LinhasSeletorSemBackup -Modelo $m -Plano $p -Largura 120 -Altura 40
    $txt = ((@($r.Linhas) | ForEach-Object { (Get-TextosSegmentos $_) -join '' }) -join "`n")
    $ib = @($p.Itens | Where-Object { $_.SID -eq $SID_B }) | Select-Object -First 1
    $null = Set-ItemSelecao -Modelo $m -Numeros @([int]$ib.Numero)
    $selB = @(Get-ItensSelecionados -Modelo $m | Where-Object { $_.SID -eq $SID_B }).Count
    Test-TudoT ([ordered]@{ colunas = ($txt -match 'Perfil / autoridade') -and ($txt -match 'Dias') -and ($txt -match 'AD'); elegivel = ($txt -match 'ELEGÍVEL: 364 dias ou mais'); bloq = ($txt -match '\[bloq\]'); naoSelecionavel = ($selB -eq 0)
        confirmacao = ([regex]::Matches((Get-AstCodigo -Caminho $ScriptPath).Extent.Text, "\`$esperado = 'EXCLUIR \{0\}' -f \`$sel\.Count").Count -ge 2) }) }
}

# =============================================================================
$Script:MotorT = (Get-Process -Id $PID).Path
$Script:MedidorT = Join-Path $Script:RaizPacoteT 'Tools\Measure-Desempenho.ps1'
if (Test-Grupo 'T') {
Write-Host ''; Write-Host '=== T — FERRAMENTA DE MEDIÇÃO: ETAPAS SEPARADAS, MEMÓRIA DECLARADA E ARGUMENTOS ===' -ForegroundColor Cyan
Test-Caso -Id 'T1' -Tipo Reproducao 'Measure-Desempenho (10 alvos, 1 repetição, outro processo do mesmo motor): o relatório sai em snapshot, JSON e HTML SEPARADOS (além do total de sempre) e o fluxo com efeitos fictícios traz o tempo INCLUSIVO de coleta, revalidação, decisão e pós-condição; heap e pico do processo declarados à parte' {
    if (-not [IO.File]::Exists($Script:MedidorT)) { return $false }
    $saida = Join-Path $Script:H.TmpBase ('medida-' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.json')
    $null = & $Script:MotorT -NoProfile -ExecutionPolicy Bypass -File $Script:MedidorT -Quantidades 10 -Repeticoes 1 -RepeticoesFluxo 1 -Cenarios 'Misto,EfeitosFicticios' -ArquivoResultado $saida 2>&1
    $cod = $LASTEXITCODE
    if ($cod -ne 0 -or -not [IO.File]::Exists($saida)) { Write-Host ("      código {0}" -f $cod) -ForegroundColor Yellow; return $false }
    $j = [IO.File]::ReadAllText($saida) | ConvertFrom-Json
    $mi = @($j.Resultados | Where-Object { $_.Cenario -eq 'Misto' }) | Select-Object -First 1; $ef = @($j.Resultados | Where-Object { $_.Cenario -eq 'EfeitosFicticios' }) | Select-Object -First 1
    $tem = { param($o, [string[]]$k) $o -and (@($k | Where-Object { -not $o.PSObject.Properties[$_] }).Count -eq 0) }
    Test-TudoT ([ordered]@{ total = (& $tem $mi @('Relatorio')); separados = (& $tem $mi @('RelatorioSnapshot', 'RelatorioJson', 'RelatorioHtml')) -and ([double]$mi.RelatorioHtml.MedianaMs -ge 0)
        etapas = $ef -and $ef.PSObject.Properties['EtapasMs'] -and (& $tem $ef.EtapasMs @('Coleta', 'Revalidacao', 'Decisao', 'PosCondicao')) -and ([double]$ef.EtapasMs.Revalidacao -gt 0)
        memoria = $j.PSObject.Properties['Memoria'] -and ("$($j.Memoria.Heap)" -match 'heap') -and ([double]$j.Memoria.PicoProcessoMB -gt 0) }) ("campos Misto: {0}" -f (($mi.PSObject.Properties.Name) -join ',')) }
Test-Caso -Id 'T2' -Tipo Regressao 'Argumentos inválidos continuam recusados ANTES de medir (código 2, nada publicado): quantidade 0, acima do teto operacional de 100000 e cenário desconhecido' {
    if (-not [IO.File]::Exists($Script:MedidorT)) { return $false }
    $c = foreach ($a in @(@('-Quantidades', '0'), @('-Quantidades', '100001'), @('-Cenarios', 'Inexistente'))) { $null = & $Script:MotorT -NoProfile -ExecutionPolicy Bypass -File $Script:MedidorT @a 2>&1; $LASTEXITCODE }
    (@($c | Where-Object { $_ -ne 2 }).Count -eq 0) }
}

# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.11.1 (429 FUNÇÕES, ASSINATURAS, CONSTANTES E ESTRUTURA) ===' -ForegroundColor Cyan
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
$Script:ImpressaoT = $null
$arqImp = Join-Path $raizTestes 'impressao-funcoes-v7.11.1.json'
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
$Script:DeclT = if ($Script:AlteracoesDeclaradasPorVersao.Contains('7.12.0')) { $Script:AlteracoesDeclaradasPorVersao['7.12.0'] } else { [ordered]@{} }
$Script:PostT = Get-AlteracoesPosteriores -Versao '7.12.0'
Test-Caso -Id 'V1' -Tipo Contrato 'As 429 funções da 7.11.1 existem (inclusive a ANINHADA New-DefNavegador e Confirm-PoliticaInativosAD); nenhuma removida, renomeada ou trocada por stub' {
    if (-not $Script:ImpressaoT) { return $false }
    $atual = Get-TextosFuncoesT; $faltam = @($Script:ImpressaoT.Funcoes.PSObject.Properties.Name | Where-Object { -not $atual.ContainsKey($_) })
    $aninhada = @(Get-AstFuncoesT | Where-Object { $_.Name -eq 'New-DefNavegador' } | Where-Object { $p = $_.Parent; $ok = $false; while ($p) { if ($p -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $ok = $true; break }; $p = $p.Parent }; $ok }).Count
    # stub: corpo sem nenhum comando/atribuição (só param/return de constante) numa função que tinha conteúdo
    $stubs = @($Script:DeclT.Keys | Where-Object { $atual.ContainsKey($_) -and (($atual[$_] -split "`n").Count -lt 4) })
    if ($faltam.Count -or $stubs.Count) { Write-Host ('      faltam: {0} | possíveis stubs: {1}' -f ($faltam -join ','), ($stubs -join ',')) -ForegroundColor Yellow }
    ([int]$Script:ImpressaoT.Total -eq 429) -and ($faltam.Count -eq 0) -and ($aninhada -ge 1) -and $atual.ContainsKey('Confirm-PoliticaInativosAD') -and ($stubs.Count -eq 0) }
Test-Caso -Id 'V2' -Tipo Contrato 'Funções da 7.11.1 alteradas = EXATAMENTE as declaradas para a 7.12.0 (e as de versões posteriores), cada uma com motivo; NENHUMA assinatura existente alterada' {
    if (-not $Script:ImpressaoT -or $Script:DeclT.Count -eq 0) { return $false }
    $atual = Get-TextosFuncoesT; $assin = Get-AssinaturasT; $mudaram = @(); $assinMud = @()
    foreach ($p in $Script:ImpressaoT.Funcoes.PSObject.Properties) { if ($atual.ContainsKey($p.Name) -and (Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name } }
    foreach ($p in $Script:ImpressaoT.Assinaturas.PSObject.Properties) { if ($assin.ContainsKey($p.Name) -and $assin[$p.Name] -ne $p.Value) { $assinMud += $p.Name } }
    $naoDecl = @($mudaram | Where-Object { -not $Script:DeclT.Contains($_) -and -not $Script:PostT.Contains($_) }); $semMud = @($Script:DeclT.Keys | Where-Object { $mudaram -notcontains $_ })
    $semMotivo = @($Script:DeclT.Keys | Where-Object { -not "$($Script:DeclT[$_])".Trim() })
    if ($naoDecl.Count -or $semMud.Count -or $semMotivo.Count -or $assinMud.Count) { Write-Host ('      sem declaração: {0} | declaradas sem mudança: {1} | sem motivo: {2} | assinaturas alteradas: {3}' -f ($naoDecl -join ','), ($semMud -join ','), ($semMotivo -join ','), ($assinMud -join ',')) -ForegroundColor Yellow }
    ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) -and ($semMotivo.Count -eq 0) -and ($assinMud.Count -eq 0) }
Test-Caso -Id 'V3' -Tipo Contrato 'Funções NOVAS da 7.12.0 = exatamente as declaradas (auxiliares, cada uma com motivo); nenhuma removida' {
    if (-not $Script:ImpressaoT) { return $false }
    $antigas = @($Script:ImpressaoT.Funcoes.PSObject.Properties.Name); $atuais = @((Get-TextosFuncoesT).Keys)
    $decl = if ($Script:FuncoesNovasPorVersao.Contains('7.12.0')) { $Script:FuncoesNovasPorVersao['7.12.0'] } else { [ordered]@{} }
    $novasPost = Get-FuncoesNovasPosteriores -Versao '7.12.0'
    $novas = @($atuais | Where-Object { $antigas -notcontains $_ }); $removidas = @($antigas | Where-Object { $atuais -notcontains $_ })
    $naoDecl = @($novas | Where-Object { -not $decl.Contains($_) -and -not $novasPost.Contains($_) }); $declInex = @($decl.Keys | Where-Object { $novas -notcontains $_ })
    if ($naoDecl.Count -or $declInex.Count -or $removidas.Count) { Write-Host ('      novas sem declaração: {0} | declaradas inexistentes: {1} | removidas: {2}' -f ($naoDecl -join ','), ($declInex -join ','), ($removidas -join ',')) -ForegroundColor Yellow }
    ($decl.Count -ge 1) -and ($naoDecl.Count -eq 0) -and ($declInex.Count -eq 0) -and ($removidas.Count -eq 0) }
Test-Caso -Id 'V4' -Tipo Contrato 'Constantes do módulo: alteradas e novas exatamente as declaradas para a 7.12.0 (e as das versões posteriores); nenhuma removida' {
    if (-not $Script:ImpressaoT -or -not $Script:AtribuicoesPorVersao.Contains('7.12.0')) { return $false }
    $decl = $Script:AtribuicoesPorVersao['7.12.0']; $post = Get-AtribuicoesPosteriores -Versao '7.12.0'
    $atual = Get-TextosAtribuicoesT; $faltam = @(); $mudaram = @()
    foreach ($p in $Script:ImpressaoT.Atribuicoes.PSObject.Properties) { if (-not $atual.Contains($p.Name)) { $faltam += $p.Name } elseif ((Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name } }
    $doBundle = @('$Script:ModuloEmpacotado', '$Script:ArquivosEmpacotados')
    $novas = @($atual.Keys | Where-Object { -not $Script:ImpressaoT.Atribuicoes.PSObject.Properties[$_] -and $doBundle -notcontains $_ })
    $tocadas = @($mudaram + $novas)
    $naoDecl = @($tocadas | Where-Object { -not $decl.Contains($_) -and -not $post.Contains($_) }); $semMud = @($decl.Keys | Where-Object { $tocadas -notcontains $_ })
    if ($faltam.Count -or $naoDecl.Count -or $semMud.Count) { Write-Host ('      faltam: {0} | sem declaração: {1} | declaradas sem mudança: {2}' -f ($faltam -join ','), ($naoDecl -join ','), ($semMud -join ',')) -ForegroundColor Yellow }
    ($faltam.Count -eq 0) -and ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) }
Test-Caso -Id 'V5' -Tipo Contrato 'Estrutura: os mesmos 39 arquivos da 7.11.1 na mesma ordem de carga; funções MOVIDAS exatamente as declaradas (e no arquivo declarado); nenhuma parte dividida passa de 600 linhas (7.3.6+: 43 arquivos — os 39 na mesma ordem e, no fim, 25-Rede, 25b-Rede-Acoes-Tela, 26-Impressao e 26b-Impressao-Acoes; o teto de 600 linhas vale também para as quatro)' {
    $psm = [IO.File]::ReadAllText($Script:Psm1T)
    $ordem = if ([IO.Directory]::Exists((Join-Path (Split-Path $Script:Psm1T) 'Privado'))) {
        $bloco = [regex]::Match($psm, '(?s)\$Script:ArquivosModulo\s*=\s*@\((.*?)\)').Groups[1].Value; @([regex]::Matches($bloco, "'([^']+\.ps1)'") | ForEach-Object { $_.Groups[1].Value }) }
        else { @([regex]::Matches($psm, '(?m)^#region (\S+\.ps1) sha256=[0-9A-F]{64}\r?$') | ForEach-Object { $_.Groups[1].Value }) }
    # 7.3.6+: as partes que os releases seguintes acrescentaram (Get-AcrescimosContrato, do Harness) vêm no FIM, na ordem de carga
    # declarada (25-Rede, 25b-Rede-Acoes-Tela, 26-Impressao, 26b-Impressao-Acoes); antes da 7.3.6 nada é acrescentado (os 39 de sempre)
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath; $ordemEsperadaT = @(@($Script:ArquivosModulo7111T) + @($acrT.Partes))
    $igual = (($ordem -join '|') -eq ($ordemEsperadaT -join '|'))
    $mov = if ($Script:EstruturaPorVersao.Contains('7.12.0')) { $Script:EstruturaPorVersao['7.12.0'].Movidas } else { [ordered]@{} }
    $movRuim = @(foreach ($fn in $mov.Keys) { $a = Get-ArquivoDaFuncao -Caminho $ScriptPath -Nome $fn
        $esperado = $mov[$fn].Para; $ok = if ([IO.Directory]::Exists((Join-Path (Split-Path $Script:Psm1T) 'Privado'))) { $a -and ([IO.Path]::GetFileName($a) -eq $esperado) } else { [regex]::Match($psm, ('(?s)#region {0} sha256=.*?#endregion {0}' -f [regex]::Escape($esperado))).Value -match ('(?m)^function {0} ' -f [regex]::Escape($fn)) }
        if (-not $ok) { "$fn fora de $esperado" } })
    $partes = @('02-Configuracao.ps1', '02b-Configuracao-Carga.ps1', '02c-Configuracao-Coerencia.ps1', '10-Selecao-Usuarios.ps1', '10d-Backup-Perfil.ps1', '10e-Executor-Exclusao.ps1', '10f-Atalhos-Perfis.ps1',
                '10g-Executor-Etapas.ps1', '10h-Resultado-Exclusao.ps1', '14-Tela-Primitivas.ps1', '14b-Tela-Modelos.ps1', '14c-Tela-Renderizadores.ps1', '14d-Tela-Console.ps1', '14e-Menus.ps1',
                '14f-Tela-Configuracoes.ps1', '14g-Tela-Detalhes.ps1', '20-Snapshot-Relatorio.ps1', '20b-Relatorio-Renderizadores.ps1', '21-Presenca-AD.ps1', '22-Inventario-Perfis.ps1') + @($acrT.Partes)   # 7.3.6+: o teto vale também para as partes novas (nenhuma antes da 7.3.6)
    $grandes = @(foreach ($a in (Get-ArquivosFuncoesModulo -Caminho $ScriptPath)) { $n = [IO.Path]::GetFileName($a); if ($partes -contains $n -and @([IO.File]::ReadAllLines($a)).Count -gt 600) { $n } })
    if (-not $igual -or $grandes.Count -or $movRuim.Count) { Write-Host ('      ordem igual: {0} ({1} arquivos; esperados {4}) | grandes: {2} | movidas: {3}' -f $igual, $ordem.Count, ($grandes -join ','), ($movRuim -join ','), $ordemEsperadaT.Count) -ForegroundColor Yellow }
    $igual -and ($grandes.Count -eq 0) -and ($movRuim.Count -eq 0) }
Test-Caso -Id 'V6' -Tipo Contrato 'Inventário público: 9 exportações, 14 parâmetros, 21 tarefas, 11 códigos de saída, 67 chaves, opções 0–14, esquema 5 do snapshot e Confirm-PoliticaInativosAD com a assinatura da 7.11.1 (7.3.6+: 71 chaves — as 67 e, pelo nome, as quatro da Rede e Impressão — e opções 0–16; 7.3.7+: esquema 6)' {
    $m = Get-ManifestoT; if (-not $m) { return $false }
    $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$tk, [ref]$er)
    $params = @($a.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
    $menu = Get-ModeloMenuAtual; $nums = @(@($menu.Grupos) | ForEach-Object { @($_.Itens) } | ForEach-Object { [int]"$($_.Numero)" } | Sort-Object -Unique)
    # 7.3.6+: o contrato cresce pelo que os releases seguintes acrescentaram (Get-AcrescimosContrato e Get-OpcoesMenuContrato, do
    # Harness): as chaves novas pelo NOME e as opções exatas; antes da 7.3.6 nada é acrescentado (67 chaves, opções 0–14)
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath; $opcoesT = @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath)
    $chavesOkT = ($Script:Schema.Count -eq (67 + @($acrT.Chaves).Count)) -and (@(@($acrT.Chaves) | Where-Object { -not $Script:Schema.Contains($_) }).Count -eq 0)
    $assin = (Get-AssinaturasT)['Confirm-PoliticaInativosAD']
    # 7.3.7+: o esquema do snapshot vem dos acréscimos do Harness (6, só com o campo Equipamento); antes, 5
    $esqT = if ($null -ne $acrT.EsquemaSnapshot) { [int]$acrT.EsquemaSnapshot } else { 5 }
    Test-TudoT ([ordered]@{ exportacoes = (@($m.FunctionsToExport).Count -eq 9); parametros = ($params.Count -eq 14); tarefas = (@(Get-TarefasValidas).Count -eq 21); codigos = (@($Script:ExitCode.Keys).Count -eq 11)
        chaves = $chavesOkT; opcoes = (($nums -join ',') -eq ($opcoesT -join ',')); esquema = ([int]$Script:EsquemaSnapshot -eq $esqT); confirm = $Script:ImpressaoT -and ($assin -eq $Script:ImpressaoT.Assinaturas.'Confirm-PoliticaInativosAD') }) ("tarefas {0} códigos {1} opções {2}" -f @(Get-TarefasValidas).Count, @($Script:ExitCode.Keys).Count, ($nums -join ',')) }
}

# =============================================================================
if (Test-Grupo 'A') {
Write-Host ''; Write-Host '=== A — RELEASE 7.12.0 ===' -ForegroundColor Cyan
Test-Caso -Id 'A1' -Tipo Contrato 'Versão do pacote (7.12.0 ou posterior) COERENTE em todas as fontes: $Script:Versao, manifesto (ModuleVersion; ReleaseNotes -> CHANGELOG da versão, existente), .bat, .ps1 (.NOTES), config.json (_esquema) e config.schema.json; CHANGELOG-v7.12.0.md continua no pacote' {
    $m = Get-ManifestoT; if (-not $m) { return $false }
    $v = "$Script:Versao"; $ve = [regex]::Escape($v); $vOk = $false; try { $vOk = (Test-VersaoLinhagem -Versao $v -Minima '7.12.0' -Raiz (Split-Path -Parent $ScriptPath)) } catch { }
    $bat = Join-Path $Script:RaizPacoteT 'Manutencao-Windows.bat'; $cfg = Join-Path $Script:RaizPacoteT 'Config\config.json'; $sch = Join-Path $Script:RaizPacoteT 'Config\config.schema.json'
    $notas = [regex]::Match([IO.File]::ReadAllText($ScriptPath), '(?s)\.NOTES(.*?)#>').Groups[1].Value
    Test-TudoT ([ordered]@{
        script = $vOk; manifesto = ("$($m.ModuleVersion)" -eq $v)
        notas = ("$($m.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT ('CHANGELOG-v{0}.md' -f $v))) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.12.0.md'))
        bat = [IO.File]::Exists($bat) -and ([regex]::Matches([IO.File]::ReadAllText($bat), ('v{0}' -f $ve)).Count -ge 2)
        ps1 = ($notas -match ('Versão \.+: {0}' -f $ve)); config = [IO.File]::Exists($cfg) -and ("$(([IO.File]::ReadAllText($cfg) | ConvertFrom-Json)._esquema)" -match ('v{0}' -f $ve))
        schema = [IO.File]::Exists($sch) -and ("$(([IO.File]::ReadAllText($sch) | ConvertFrom-Json).'$id')" -eq ('manutencao-windows/{0}/config.schema.json' -f $v)) }) }
Test-Caso -Id 'A2' -Tipo Contrato 'Contrato público inalterado desde a 7.11.1 (Compare-Contrato -FalharEmQuebra, só por AST, quando a 7.11.1 está ao lado)' {
    $base = Join-Path (Split-Path $Script:RaizPacoteT) 'Manutencao-Windows-v7.11.1\Manutencao-Windows.ps1'
    $cmp = Join-Path $Script:RaizPacoteT 'Tools\Compare-Contrato.ps1'
    if (-not ([IO.File]::Exists($base) -and [IO.File]::Exists($cmp))) { if ($Detalhado) { Write-Host '      (7.11.1 fora do pacote: V6 confere as contagens)' -ForegroundColor Gray }; return [IO.File]::Exists($cmp) }
    $null = & $cmp -Base $base -Novo $ScriptPath -FalharEmQuebra *> $null
    if ($LASTEXITCODE -ne 0) { Write-Host ('      Compare-Contrato: código {0}' -f $LASTEXITCODE) -ForegroundColor Yellow }
    $LASTEXITCODE -eq 0 }
Test-Caso -Id 'A3' -Tipo Contrato 'CHANGELOG-v7.12.0: N1–N4 com causa, correção e evidência; refinamentos; mapa de funções; testes antigos alterados; resultados; controle negativo; medições; pacote; decisões; NÃO TESTADO; base 7.11.1 identificada (ZIP e código)' {
    $p = Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.12.0.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p)
    Test-TudoT ([ordered]@{
        n = (@('N1', 'N2', 'N3', 'N4') | Where-Object { $t -notmatch ('(?m)^### {0}\b' -f $_) }).Count -eq 0
        secoes = (@('Refinamentos', 'Mapa de funções', 'Testes antigos alterados', 'Resultados', 'Controle negativo', 'Medições', 'Pacote', 'Decisões', 'NÃO TESTADO') | Where-Object { $t -notmatch ('(?m)^## \d+\. {0}' -f [regex]::Escape($_)) }).Count -eq 0
        base = ($t -match '805223EB0FD8') -and ($t -match '3EC18848DA4D') }) }
Test-Caso -Id 'A4' -Tipo Contrato 'README: título com a versão do pacote (7.12.0 ou posterior), estrutura atual no topo e seção 0.7120 (antes da 0.7111) com as quatro correções e os refinamentos' {
    $p = Join-Path $Script:RaizPacoteT 'README.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p); $sec = [regex]::Match($t, '(?ms)^## 0\.7120 .*?(?=^## 0\.7111 )').Value
    $tit = [regex]::Match($t, '(?m)^# Manutenção Windows Unificada — v([0-9.]+)\r?$').Groups[1].Value; $vOk = $false; try { $vOk = (Test-VersaoLinhagem -Versao $tit -Minima '7.12.0' -Raiz (Split-Path -Parent $ScriptPath)) } catch { }
    Test-TudoT ([ordered]@{ titulo = $vOk -and ($tit -eq "$Script:Versao"); estrutura = ($t -match ('(?m)^## Estrutura atual \({0}\) e índice' -f [regex]::Escape("$Script:Versao")))
        secao = [bool]$sec; n1 = ($sec -match 'leitura') -and ($sec -match 'desconhecid'); n2 = ($sec -match '\.bak'); n3 = ($sec -match 'não confirmado'); n4 = ($sec -match 'atenção') -and ($sec -match 'filtro'); manifesto = ($sec -match 'Test-ManifestoBackup') }) ("título {0}" -f $tit) }
Test-Caso -Id 'A5' -Tipo Contrato 'TESTES-MANUAIS: roteiro de laboratório da 7.12.0 (ACL real negando a pasta/chave, .bak real, navegador real com filtros e impressão, verificação offline do backup) com critérios e NÃO TESTADO' {
    $p = Join-Path $raizTestes 'TESTES-MANUAIS.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p); $sec = [regex]::Match($t, '(?ms)^## .*7\.12\.0.*?(?=^## |\z)').Value
    Test-TudoT ([ordered]@{ secao = [bool]$sec; acl = ($sec -match 'ACL'); bak = ($sec -match '\.bak'); navegador = ($sec -match 'navegador') -and ($sec -match 'impress'); offline = ($sec -match 'Test-ManifestoBackup'); criterio = ($sec -match 'Critério'); naoTestado = ($sec -match 'NÃO TESTADO') }) }
Test-Caso -Id 'A6' -Tipo Contrato 'Gate: a suíte 7120 está na lista ÚNICA do gate (Test-RelatorioSuite)' {
    ([IO.File]::ReadAllText((Join-Path $Script:RaizPacoteT 'Tools\Test-RelatorioSuite.ps1')) -match "'Invoke-TestesRevisao7120' = 'Revisao7120'") }
Test-Caso -Id 'A7' -Tipo Contrato 'Inventário de pontos de mutação revisado para a 7.12.0 ou posterior; a guarda da chave órfã da ProfileList cita a leitura em três estados (pasta/chave ilegível preserva a chave)' {
    $p = Join-Path $Script:RaizPacoteT 'Tools\pontos-de-mutacao.json'; if (-not [IO.File]::Exists($p)) { return $false }
    $j = [IO.File]::ReadAllText($p) | ConvertFrom-Json; $vOk = $false; try { $vOk = (Test-VersaoLinhagem -Versao "$($j.Versao)" -Minima '7.12.0' -Raiz (Split-Path -Parent $ScriptPath)) } catch { }
    $orf = @(@($j.Pontos) | Where-Object { "$($_.Funcao)" -eq 'Remove-OrphanProfileRegistry' }) | Select-Object -First 1
    Test-TudoT ([ordered]@{ versao = $vOk; guarda = $orf -and ("$($orf.Guarda)" -match 'ilegível') -and ("$($orf.Guarda)" -match 'três estados') }) ("versão {0}" -f $j.Versao) }
Test-Caso -Id 'A8' -Tipo Contrato 'Medição intercalada da rodada NO PACOTE: manifesto (ordem, horário, versão, código, SHA-256 de cada saída bruta, repetições, falhas e host) e as saídas brutas que ele lista, com o hash conferido; confirmações ABBA quando houver' {
    $d = Join-Path $raizTestes 'Medidas\intercalado-v7.12.0'; $man = Join-Path $d 'manifesto.json'
    if (-not [IO.File]::Exists($man)) { return $false }
    $j = [IO.File]::ReadAllText($man) | ConvertFrom-Json
    $ex = @($j.Execucoes)
    $ruim = @(foreach ($e in $ex) { $f = Join-Path $d $e.Arquivo
        if (-not [IO.File]::Exists($f)) { "$($e.Arquivo) ausente"; continue }
        # SHA-256 pelo .NET: o Get-FileHash do 5.1 chama Test-Path -PathType Container, que aqui ainda pode ser um dublê de outro grupo
        if ((Get-Sha256BytesT ([IO.File]::ReadAllBytes($f))) -ne "$($e.Sha256)") { "$($e.Arquivo) hash" } })
    $campos = @('Ordem', 'Motor', 'Versao', 'CodigoSha256', 'Arquivo', 'Sha256', 'InicioUtc', 'FimUtc', 'CodigoSaida')
    $semCampo = @($ex | Where-Object { $e = $_; @($campos | Where-Object { -not $e.PSObject.Properties[$_] }).Count })
    if ($ruim.Count) { Write-Host ('      {0}' -f (($ruim | Select-Object -First 4) -join ' | ')) -ForegroundColor Yellow }
    Test-TudoT ([ordered]@{ execucoes = ($ex.Count -ge 64); arquivos = ($ruim.Count -eq 0); campos = ($semCampo.Count -eq 0); host = $j.PSObject.Properties['Host'] -and $j.PSObject.Properties['Metodo'] -and $j.PSObject.Properties['Repeticoes'] }) ("execuções {0}" -f $ex.Count) }
Test-Caso -Id 'A9' -Tipo Contrato 'Tools\Test-ManifestoBackup.ps1 é SOMENTE LEITURA (parser): nenhum comando de gravação, remoção, cópia ou movimentação e nenhuma escrita .NET' {
    $p = Join-Path $Script:RaizPacoteT 'Tools\Test-ManifestoBackup.ps1'; if (-not [IO.File]::Exists($p)) { return $false }
    $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseFile($p, [ref]$tk, [ref]$er)
    $cmds = @($a.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { "$($_.GetCommandName())" -replace '^.*\\', '' })
    $proib = @('Set-Content', 'Add-Content', 'Out-File', 'Remove-Item', 'Move-Item', 'Copy-Item', 'New-Item', 'Rename-Item', 'Clear-Content', 'Set-ItemProperty', 'Remove-ItemProperty')
    $txt = [IO.File]::ReadAllText($p)
    Test-TudoT ([ordered]@{ parser = ($er.Count -eq 0); comandos = (@($cmds | Where-Object { $proib -contains $_ }).Count -eq 0); dotnet = ($txt -notmatch '(?i)\]::(WriteAll|Delete|Move|Copy|Create\()|AppendAll') }) ("comandos: {0}" -f (($cmds | Sort-Object -Unique) -join ',')) }
}

# =============================================================================
# os dublês da fixtura saem ANTES do relatório (Get-FileHash do 5.1 chama Test-Path -PathType Container)
Reset-TodosMocks
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
