#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.8.0: reprodução dos defeitos QA-01 a QA-08 da 7.7.0 (deduzidos da
    matriz de aceitação A01–A09 e confirmados pelo solicitante) e as garantias novas
    da 7.8.0.

.DESCRIPTION
    Grupo Q (reprodução; falham na 7.7.0):
      Q1 QA-01 backup: manifestos depois da cópia (origem B, 2ª tentativa, destino)
         incompletos / nuvem / EFS, manifesto indisponível, placeholder de nuvem
         que também é reparse point, vínculo (junction) e reparse desconhecido;
         nada publicado com o nome final, BackupsCriados = 0 nos negativos;
      Q2 QA-02 telemetria: identidades fora da lista (conta AD ≠ pasta, outro
         domínio, DN, DC, SID base, Unicode, nome curto, mensagens) mascaradas;
         JSON válido com chaves e códigos intactos; segredo-canário fora do log,
         do corpo e do motivo; corpo inspecionado SEM envio HTTP;
      Q3 QA-03 simulação: real → simulação → real — arquivos preservados na
         simulação, efeito real depois, métrica simulada nunca soma na real;
      Q4 QA-04 conta local sem perfil com processo vivo ou consulta de processos
         não confiável => preservada (remoção chamada zero vezes);
      Q5 QA-05 prazo do AD: prazo esgotado antes da entrada => zero chamadas de
         topologia/objeto/grupos/lastLogon; expiração ou ESC entre etapas impede
         a seguinte; revalidação com prazo próprio;
      Q6 QA-06 duração monotônica (relógio civil recua, >24 h), console = JSON;
      Q7 QA-07 histórico: execução seguida de avaliação vazia conserva o plano
         executado e os totais da sessão;
      Q8 QA-08 AD parcial com alvos removidos: só os não confirmados aparecem
         como preservados.
    Grupo V (contrato): paridade com a 7.7.0 — toda função da 7.7.0 com o mesmo
      texto, salvo as alterações declaradas em Tests\Alteracoes-Declaradas.ps1.
    Matriz de aceitação A10–A13 (pedido da 7.8.0):
      A10 bordas das políticas (180/365 dias, 9 meses, antes/depois do limite,
          regras sobrepostas, regra vencedora negada, AD ativo + Local365, datas
          nulas/zero/futuras, proteções, conta sem perfil) — decisão única, pura;
      A11 tela pelos objetos (proposta HTML, 0–14, larguras/paginação, nomes
          longos, sessão 0/UAC/Entra/grupo de trabalho/falha do WTS, estados do
          painel, ASCII, NO_COLOR, paleta efetiva; inspeção real NÃO TESTADA);
      A12 relatório final (snapshot único: console = JSON = HTML; nada
          reconsultado; documento grande; impressão; escape e CSP; falha do
          HTML e do JSON obrigatório; cancelado/falha/reinício; distinções;
          privacidade);
      A13 release (versão, arquivos do módulo, exportações, configuração nova,
          codificação, pureza das funções novas).
    Dependências SIMULADAS (AD, perfis, contas, processos, robocopy, relógio,
    rede); arquivos só na pasta temporária da suíte.

.EXAMPLE
    .\Invoke-TestesRevisao780.ps1
    .\Invoke-TestesRevisao780.ps1 -ScriptPath <7.7.0>\Manutencao-Windows.ps1   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('Q', 'V', 'A10', 'A11', 'A12', 'A13'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
. (Join-Path $raizTestes 'TelaObjetos.ps1')
$Script:H.Suite = 'Revisao780'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('Q', 'V', 'A10', 'A11', 'A12', 'A13') -Solicitados $Grupos
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw780'
Write-Host ("Script: {0} | importação: {1} | PowerShell {2}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $RelatorioHtml = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }
function Get-LogJ { return (@($Script:Log) -join "`n") }

# ---- base fictícia (mesmas convenções da suíte 750) ------------------------------
$Script:RaizPerfis = Join-Path $Script:H.TmpBase 'Users'
Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $Script:RaizPerfis -Force | Out-Null
$T0 = [datetime]::SpecifyKind([datetime]'2026-10-03T12:00:00', [DateTimeKind]::Utc)
$LIM9 = Get-LimiteInatividadeMesesUtc -AgoraUtc $T0
$DOM = 'S-1-5-21-7-7-7'; $SID_A = "$DOM-1101"; $SID_B = "$DOM-1102"
$MAQ = 'S-1-5-21-1-1-1'; $SID_L = "$MAQ-1005"
$DCS = @('dc1.empresa.exemplo', 'dc2.empresa.exemplo', 'dc3.empresa.exemplo')
$ADM_OK = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
function New-TopoT { param([string[]]$Dcs = $DCS, [bool]$Completo = $true)
    [pscustomobject]@{ Encontrado = $true; DominioSid = $DOM; DominioDns = 'empresa.exemplo'; Pdc = $Dcs[0]; DCs = @($Dcs | ForEach-Object { [pscustomobject]@{ Nome = $_; Site = 'Sede'; RODC = $false } })
                       Completo = $Completo; Origem = 'floresta'; Erros = @(); RaizFlorestaSid = $DOM; RaizFlorestaDns = 'empresa.exemplo'; DominiosFloresta = 1 } }
function New-ObjT { param([string]$Sid) [pscustomobject]@{ Dn = "CN=$Sid"; Sam = 'conta'; Guid = "g-$Sid"; SidObjeto = $Sid; SidHistorico = @(); Uac = '512'; LastLogonTimestamp = $null; Classes = @('user'); AdminCount = $null; PrimaryGroupId = '513' } }
function ConvertTo-FT { param([datetime]$D) $D.ToFileTimeUtc().ToString() }
function New-LeiT { param([string]$Dc, $Data, [string]$Sid, [bool]$Ok = $true) [pscustomobject]@{ Servidor = $Dc; Sucesso = $Ok; LastLogon = $(if ($Ok -and $Data) { ConvertTo-FT $Data } else { $null }); SidObjeto = $(if ($Ok) { $Sid } else { $null }); Erro = $(if ($Ok) { $null } else { 'tempo limite' }) } }
function Get-AvAD { param([string]$Sid = $SID_A, $Data = $T0.AddDays(-400), [string[]]$SemResposta = @())
    $lim = Get-LimiteInatividadeMesesUtc -AgoraUtc $T0
    $lei = @($DCS | ForEach-Object { if ($SemResposta -contains $_) { New-LeiT -Dc $_ -Data $null -Sid $Sid -Ok $false } else { New-LeiT -Dc $_ -Data $Data -Sid $Sid } })
    Get-AvaliacaoAtividadeAD -Sid $Sid -Topologia (New-TopoT) -Busca ([pscustomobject]@{ Servidor = $DCS[0]; Sucesso = $true; Objetos = @(New-ObjT -Sid $Sid); Erro = $null }) -Leituras $lei -LimiteUtc $lim -AgoraUtc $T0 }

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
function New-DepsT { [pscustomobject]@{ PorSid = @{}; NaoResolvidos = @(); Completo = $true; Mapa = @{}
    Fontes = [ordered]@{ Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null }
                         Tarefas  = [pscustomobject]@{ Nome = 'Tarefas';  Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null } } } }
function Reset-Cenario {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear(); $Script:RotasCim = @{}
    foreach ($k in @($Script:StatsIniciais.Keys)) { $Script:Stats[$k] = $Script:StatsIniciais[$k] }
    foreach ($k in @($Script:Stats.Keys | Where-Object { $Script:StatsIniciais.Keys -notcontains $_ })) { $Script:Stats[$k] = 0 }
    if (Get-Variable -Name StatsSimulados -Scope Script -ErrorAction SilentlyContinue) { foreach ($k in @($Script:StatsSimulados.Keys)) { $Script:StatsSimulados[$k] = 0 } }
    $Script:Modulos.Clear(); $Script:ModulosDetalhe.Clear()
    $Script:Config = Get-DefaultConfig
    $Script:Estado.RunId = 'TESTE0000780'; $Script:Estado.ModoEfetivo = 'Corporativo'; $Script:Estado.Simulacao = $false
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.Cancelado = $false; $Script:Estado.PoliticaAtiva = 'Manual'
    $Script:Estado.ModulosSolicitados = $null; $Script:Estado.TarefasSolicitadas = @(); $Script:Estado.JsonFile = $null; $Script:Estado.LogFile = $null
    foreach ($k in 'PoliticaInativosAD', 'PoliticasPerfis', 'TemaCores') { if ($Script:Estado.Contains($k)) { $Script:Estado[$k] = $null } }
    # 7.8 (A12) — estado do FECHAMENTO de uma execução anterior não vaza para a próxima
    foreach ($k in 'JsonObrigatorioFalhou', 'PreVooCodigo', 'TarefasInvalidas', 'Termino', 'StatusFinal', 'ExitCodeFinal') { if ($Script:Estado.Contains($k)) { $Script:Estado[$k] = $null } }
    foreach ($k in @($Script:Estado.Keys | Where-Object { $Script:EstadoChavesIniciais -notcontains $_ })) { $Script:Estado[$k] = $null }
    if ($Script:Estado.Contains('HistoricoPlanos')) { $Script:Estado.HistoricoPlanos = New-Object System.Collections.ArrayList }
    if (Get-Command -Name Reset-RegistroOperacoes -CommandType Function -ErrorAction SilentlyContinue) { Reset-RegistroOperacoes }
    $Script:Mensagens.Erros = @(); $Script:Mensagens.Avisos = @()
    $Script:ContasLocaisCompleto = $true; $Script:PrazoAvaliacaoADSeg = $null
    $Script:RelogioFixoUtc = $T0; Set-EvidenciaTemporalTeste -Utc $T0
    $Script:Estado.Inicio = Get-Date
    $Script:Ambiente = [pscustomobject]@{ Computador = 'PC-TESTE'; Usuario = 'operador'; Administrador = $true; UsuarioSID = "$MAQ-9001"; PartOfDomain = $true; DominioDNS = 'empresa.exemplo'; Workgroup = $null
                                          IngressoVerificado = $true; Sessoes = @(); SessoesCompleto = $true; SessoesResumo = 'nenhuma'; SO = 'Windows 11 Pro'; Build = 26100; Geracao = 'Windows 11'; TipoIngresso = 'AD' }
    $Script:NaoPausar = $true; $Script:Silencioso = $true
}
function Set-Autorizado { $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirPoliticaLocal180 = $true; $Script:Config.PermitirPoliticaAD9Meses = $true; $Script:Config.PermitirPoliticaLocal365 = $true
    $Script:Config.PermitirRemoverContaLocal = $true; $Script:Config.PermitirRemoverPerfilDominio = $true; $Script:Config.DestinoBackup = (Join-Path $Script:H.TmpBase 'bkp') }
function New-PerfilT { param([string]$Pasta, [string]$Sid, [double]$DiasUso)
    $dir = Join-Path $Script:RaizPerfis $Pasta
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $uso = $T0.AddDays(-$DiasUso); [IO.Directory]::SetLastWriteTimeUtc($dir, $uso)
    [pscustomobject]@{ SID = $Sid; LocalPath = $dir; Special = $false; Loaded = $false; LastUseTime = $uso } }
# $AD[SID] = data do maior logon AD | 'FALHA' (consulta indisponível)
function Set-CenarioT { param([object[]]$Perfis = @(), [hashtable]$Contas = @{}, [hashtable]$AD = @{}, [object[]]$Processos = @(), $ProcConfiavel = $true)
    $Script:PerfisT = New-Object System.Collections.ArrayList; foreach ($p in @($Perfis)) { [void]$Script:PerfisT.Add($p) }
    $Script:ContasT = $Contas; $Script:ADCen = $AD; $Script:ProcT = @($Processos); $Script:ProcConfT = $ProcConfiavel; $Script:ContasRemovidasT = @()
    Set-RotaCim 'Win32_UserProfile' { param($f) if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; @($Script:PerfisT | Where-Object { $_.SID -eq $s }) } else { @($Script:PerfisT) } }
    Set-RotaCim 'Win32_UserAccount' { param($f) if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; if ($Script:ContasT.ContainsKey($s) -and $Script:ContasRemovidasT -notcontains $s) { return @([pscustomobject]@{ SID = $s; Name = $Script:ContasT[$s].Nome }) } }; @() }
    Set-Mock 'Get-CimInstance' $Script:MockCim
    Set-Mock 'Test-Administrator' { $true }
    Set-Mock 'Get-SidsAdministradores' { $ADM_OK }
    Set-Mock 'Get-ContasLocaisMap' { $Script:ContasLocaisCompleto = $true; $m = @{}; foreach ($k in $Script:ContasT.Keys) { if ($Script:ContasRemovidasT -notcontains $k) { $m[$k] = $Script:ContasT[$k] } }; $m }
    Set-Mock 'Get-MachineSid' { $MAQ }
    Set-Mock 'Get-DependenciasDeContas' { New-DepsT }
    Set-Mock 'Update-SessoesAmbiente' { $Script:Ambiente.Sessoes = @(); $Script:Ambiente.SessoesCompleto = $true; [pscustomobject]@{ Sessoes = @(); Completo = $true; Falhas = @() } }
    Set-Mock 'Test-ReferenciaTemporal' { param($Perfis) Set-EvidenciaTemporalTeste -Utc $T0; $true }
    Set-Mock 'Get-PrivilegioContaAD' { param($Sid, $CacheTopologia) Add-Chamada "AD:Privilegio:$Sid"; [pscustomobject]@{ Privilegiada = $false; Codigo = 'AD_SEM_PRIVILEGIO'; Motivo = 'tokenGroups sem grupo protegido (teste)' } }
    Set-Mock 'Get-EvidenciaAtividadeAD' { param($Sid, $LimiteUtc, $AgoraUtc, $CacheTopologia, $Rotulo) Add-Chamada "AD:Atividade:$Sid"
        $v = if ($Script:ADCen.ContainsKey($Sid)) { $Script:ADCen[$Sid] } else { $T0.AddDays(-3) }
        $av = if ("$v" -eq 'FALHA') { Get-AvaliacaoAtividadeAD -Sid $Sid -LimiteUtc $LimiteUtc -AgoraUtc $AgoraUtc -ErroAdaptador 'servidor indisponível (teste)' } else { Get-AvAD -Sid $Sid -Data ([datetime]$v) }
        [pscustomobject]@{ Sid = $Sid; ConsultadoEmSeg = (Get-SegundosMonotonicos); ConsultadoEmParedeUtc = $T0.ToString('o'); OrigemTopologia = 'teste'; IdadeTopologiaSeg = 0; Topologia = $null; Busca = $null; Leituras = @(); Cancelado = $false; Avaliacao = $av } }
    Set-Mock 'Assert-CaminhoPerfil' { param($Caminho, $SidEsperado) $true }
    Set-Mock 'Get-ProcessosPorSid' { param($Sid) Add-Chamada "Processos:$Sid"; [pscustomobject]@{ Confiavel = [bool]$Script:ProcConfT; Processos = @($Script:ProcT); Erro = $(if ($Script:ProcConfT) { $null } else { 'enumeração de processos falhou (teste)' }) } }
    Set-Mock 'Backup-UserProfile' { param($Usuario, $Regra) Add-Chamada "Backup:$($Usuario.SID)"; $Script:Stats.BackupsCriados++; $true }
    # ESPIÕES de mutação
    Set-Mock 'Remove-CimInstance' { [CmdletBinding()] param($InputObject) Add-Chamada "MUT:Remove-CimInstance:$($InputObject.SID)"
        foreach ($x in @($Script:PerfisT | Where-Object { $_.SID -eq $InputObject.SID })) { [void]$Script:PerfisT.Remove($x); if (Microsoft.PowerShell.Management\Test-Path -LiteralPath $x.LocalPath) { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $x.LocalPath -Recurse -Force } } }
    Set-Mock 'Remove-LocalUser' { [CmdletBinding()] param($SID, $Name) Add-Chamada "MUT:Remove-LocalUser:$SID"; $Script:ContasRemovidasT += "$SID" }
    Set-Mock 'Stop-Process' { [CmdletBinding()] param($Id, [switch]$Force) Add-Chamada 'MUT:Stop-Process' }
    Set-Mock 'Invoke-NativeCommand' { param($Arquivo, $Argumentos) Add-Chamada "MUT:Nativo:$Arquivo"; [pscustomobject]@{ Codigo = 0; Saida = ''; Linhas = @(); Sucesso = $true; ErroInicializacao = $null } }
    Set-Mock 'Remove-UserProfileFallbackSafely' { param($CaminhoPerfil, $SidEsperado, [switch]$VinculoPreValidado, $Tipo) Add-Chamada 'MUT:Fallback'; [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0; Completo = $false } }
    Set-Mock 'Remove-OrphanProfileRegistry' { param($Usuario) Add-Chamada "ProfileList:$($Usuario.SID)"; $true }
    Set-Mock 'Test-Path' { param([string]$LiteralPath, [string]$Path) $c = if ($LiteralPath) { $LiteralPath } else { $Path }; if ($c -match '^(?i)(HK|Registry)') { return $false }; Microsoft.PowerShell.Management\Test-Path -LiteralPath $c }
}
function Get-Mut { return (Get-Chamadas 'MUT:*') }
function Invoke-FluxoT { param([string]$Escopo = 'Todas', [string]$Acao = 'Remover')
    try { & { Invoke-PoliticasPerfis -Escopo $Escopo -Acao $Acao -Origem 'Corporativo' -ConsultarAD } *> $null; return $null }
    catch { Write-Host ("      exceção: {0}" -f $_.Exception.Message) -ForegroundColor Yellow; return $_.Exception.Message } }
function Show-DiagT { param([bool]$Ok) if (-not $Ok) {
        Write-Host ("      chamadas: {0}" -f (($Script:Chamadas | Group-Object | ForEach-Object { '{0}x{1}' -f $_.Name, $_.Count }) -join '; ')) -ForegroundColor Yellow
        foreach ($x in @($Script:Log | Where-Object { $_ -match 'ABORTADO|ERRO|BLOQUEADO|BACKUP_' } | Select-Object -First 6)) { Write-Host "      log: $x" -ForegroundColor Yellow } }
    return $Ok }
function New-LogPastaT { $d = Join-Path $Script:H.TmpBase ('log-' + [guid]::NewGuid().ToString('N').Substring(0, 6)); Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $d -Force | Out-Null
    $Script:Estado.LogFile = Join-Path $d ('Manutencao_{0}.log' -f $Script:Estado.RunId); [IO.File]::WriteAllText($Script:Estado.LogFile, ''); return $d }
function Get-JsonRelatorioT { $Script:Config.GerarRelatorioJson = $true; $null = & { Write-JsonReport } 6> $null
    if (-not $Script:Estado.JsonFile -or -not (Microsoft.PowerShell.Management\Test-Path -LiteralPath $Script:Estado.JsonFile)) { return $null }
    return ([IO.File]::ReadAllText($Script:Estado.JsonFile) | ConvertFrom-Json) }

# =============================================================================
if (Test-Grupo 'Q') {
Write-Host ''; Write-Host '=== Q1 — QA-01: BACKUP SÓ COM PROVA COMPLETA ===' -ForegroundColor Cyan
# robocopy SIMULADO: copia a árvore dentro da sandbox (pula os nomes em $Script:NaoCopiarT, como o /XJ pula vínculos)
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
    [IO.File]::WriteAllText((Join-Path $dir 'NTUSER.DAT'), 'hive fictício'); [IO.File]::WriteAllText((Join-Path $dir 'Documents\a.txt'), 'conteúdo A')
    [pscustomobject]@{ Nome = $Nome; SID = $SID_A; Perfil = $dir; Tipo = 'Domínio' } }
function Invoke-BackupT { param($U) $tmpOrig = $env:TEMP; $env:TEMP = Join-Path $env:SystemRoot 'Temp'
    try { return [bool](& { Backup-UserProfile -Usuario $U -Regra 'Local180' } 6> $null) } finally { $env:TEMP = $tmpOrig } }
function Get-BkpRaiz { Join-Path $Script:H.TmpBase ('bkp-' + [guid]::NewGuid().ToString('N').Substring(0, 6)) }
function Get-PublicadosT { @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:Config.DestinoBackup -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike '*.parcial' }) }
function Get-ManifestosT { @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:Config.DestinoBackup -Filter '*.manifesto.json' -ErrorAction SilentlyContinue) }
# manifestos de NÍVEL 0 numerados na ordem do backup (1 = origem A, 2 = origem B, 3 = 2ª tentativa ou destino, ...):
# $Ajustes[n] altera o resultado REAL da n-ésima chamada (simula o que aconteceu no disco depois da cópia)
$Script:ManifestoReal = ${function:Get-ManifestoPasta}
function Set-ManifestoT { param([hashtable]$Ajustes = @{})
    $Script:AjustesManT = $Ajustes; $Script:ContManT = 0
    Set-Mock 'Get-ManifestoPasta' { param([string]$Raiz, [int]$Nivel = 0, [string]$Base = '')
        $r = & $Script:ManifestoReal -Raiz $Raiz -Nivel $Nivel -Base $Base
        if ($Nivel -eq 0) { $Script:ContManT++; Add-Chamada ("Manifesto:{0}" -f $Script:ContManT); if ($Script:AjustesManT.ContainsKey($Script:ContManT)) { & $Script:AjustesManT[$Script:ContManT] $r } }
        $r } }
# atributos FICTÍCIOS de itens do perfil (placeholder de nuvem, junction, reparse desconhecido): o Get-ChildItem do
# produto recebe cópias dos itens reais com Attributes/LinkType trocados; cada pasta listada é registrada
function Set-AtributosT { param([string]$Raiz, [hashtable]$Atributos)
    $Script:RaizAtribT = $Raiz.TrimEnd('\'); $Script:AtribT = $Atributos
    Set-Mock 'Get-ChildItem' { [CmdletBinding()] param([string]$LiteralPath, [string]$Path, [switch]$Force, [string]$Filter, [switch]$Directory, [switch]$File, [switch]$Recurse)
        $c = if ($LiteralPath) { $LiteralPath } else { $Path }
        Add-Chamada ("GCI:{0}" -f $c)
        $p = @{}; foreach ($k in $PSBoundParameters.Keys) { $p[$k] = $PSBoundParameters[$k] }
        $itens = @(Microsoft.PowerShell.Management\Get-ChildItem @p)
        if (-not $c.StartsWith($Script:RaizAtribT, [StringComparison]::OrdinalIgnoreCase)) { return $itens }
        foreach ($i in $itens) {
            $rel = $i.FullName.Substring($Script:RaizAtribT.Length + 1)
            if (-not $Script:AtribT.ContainsKey($rel)) { $i; continue }
            $a = $Script:AtribT[$rel]
            [pscustomobject]@{ Name = $i.Name; FullName = $i.FullName; PSIsContainer = $i.PSIsContainer; Length = $(if ($i.PSIsContainer) { $null } else { $i.Length })
                               LastWriteTimeUtc = $i.LastWriteTimeUtc; LastWriteTime = $i.LastWriteTime; Attributes = ([int]$i.Attributes -bor [int]$a.Atributos); LinkType = $a.LinkType; Target = $a.Alvo } } } }
$NUVEM = [int][IO.FileAttributes]::Offline -bor [int][IO.FileAttributes]::ReparsePoint -bor 0x400000   # Offline | RecallOnDataAccess (0x400000, fora do enum .NET) | ReparsePoint (placeholder OneDrive)

Test-Caso -Id 'Q1.1' -Tipo Positivo 'Controle: manifesto completo => backup publicado, manifesto JSON ao lado e BackupsCriados = 1' {
    Reset-Cenario; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox; Set-ManifestoT
    $ok = Invoke-BackupT (New-PerfilArquivos)
    Show-DiagT ($ok -and ((Get-PublicadosT).Count -eq 1) -and ((Get-ManifestosT).Count -eq 1) -and ($Script:Stats.BackupsCriados -eq 1)) }
Test-Caso -Id 'Q1.2' -Tipo Reproducao 'Origem INCOMPLETA depois da cópia (manifesto B com item inacessível) => backup reprovado; nada publicado; BackupsCriados = 0' {
    Reset-Cenario; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox
    Set-ManifestoT @{ 2 = { param($r) $r.Completo = $false; $r.Inacessiveis += 'Documents\novo-bloqueado.docx (acesso negado)' } }
    $ok = Invoke-BackupT (New-PerfilArquivos)
    Show-DiagT ((-not $ok) -and ((Get-PublicadosT).Count -eq 0) -and ((Get-ManifestosT).Count -eq 0) -and ($Script:Stats.BackupsCriados -eq 0)) }
Test-Caso -Id 'Q1.3' -Tipo Reproducao 'DESTINO incompleto (manifesto da cópia com item inacessível) => backup reprovado; nada publicado' {
    Reset-Cenario; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox
    Set-ManifestoT @{ 3 = { param($r) $r.Completo = $false; $r.Inacessiveis += 'Documents (acesso negado)' } }
    $ok = Invoke-BackupT (New-PerfilArquivos)
    Show-DiagT ((-not $ok) -and ((Get-PublicadosT).Count -eq 0) -and ($Script:Stats.BackupsCriados -eq 0)) }
Test-Caso -Id 'Q1.4' -Tipo Reproducao 'Arquivo que virou SOMENTE NUVEM durante a cópia (manifesto B) => [BACKUP_NUVEM]; nada publicado' {
    Reset-Cenario; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox
    Set-ManifestoT @{ 2 = { param($r) $r.Nuvem += 'Documents\a.txt' } }
    $ok = Invoke-BackupT (New-PerfilArquivos)
    Show-DiagT ((-not $ok) -and ((Get-PublicadosT).Count -eq 0) -and ((Get-LogJ) -match 'BACKUP_NUVEM') -and ($Script:Stats.BackupsCriados -eq 0)) }
Test-Caso -Id 'Q1.5' -Tipo Reproducao 'EFS na CÓPIA (manifesto do destino com arquivo criptografado) => [BACKUP_EFS]; nada publicado' {
    Reset-Cenario; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox
    Set-ManifestoT @{ 3 = { param($r) $r.Criptografados += 'Documents\a.txt' } }
    $ok = Invoke-BackupT (New-PerfilArquivos)
    Show-DiagT ((-not $ok) -and ((Get-PublicadosT).Count -eq 0) -and ((Get-LogJ) -match 'BACKUP_EFS') -and ($Script:Stats.BackupsCriados -eq 0)) }
Test-Caso -Id 'Q1.6' -Tipo Reproducao 'Origem mudou e a SEGUNDA tentativa ficou incompleta (manifesto C inacessível) => backup reprovado; nada publicado' {
    Reset-Cenario; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox
    # origem B com DATAS novas (instável => 2ª cópia); C com as mesmas datas (estável frente a B) mas INCOMPLETA — o conteúdo
    # copiado é o mesmo, então só a completude de C pode reprovar
    $mais1 = { param($r) foreach ($k in @($r.Itens.Keys)) { $r.Itens[$k] = [pscustomobject]@{ Tamanho = $r.Itens[$k].Tamanho; ModificadoUtc = ([datetime]$r.Itens[$k].ModificadoUtc).AddMinutes(1) } } }
    $Script:Mais1T = $mais1
    Set-ManifestoT @{ 2 = { param($r) & $Script:Mais1T $r }; 3 = { param($r) & $Script:Mais1T $r; $r.Completo = $false; $r.Inacessiveis += 'AppData (acesso negado)' } }
    $ok = Invoke-BackupT (New-PerfilArquivos)
    Show-DiagT ((-not $ok) -and ((Get-Chamadas 'Nativo:robocopy.exe') -eq 2) -and ((Get-PublicadosT).Count -eq 0) -and ($Script:Stats.BackupsCriados -eq 0)) }
Test-Caso -Id 'Q1.7' -Tipo Reproducao 'Manifesto JSON sem hash verificável => backup reprovado e a cópia NUNCA é publicada com o nome final' {
    Reset-Cenario; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox; Set-ManifestoT
    $hashReal = ${function:Get-HashArquivo}; $Script:HashRealT = $hashReal
    Set-Mock 'Get-HashArquivo' { param([string]$Caminho) if ($Caminho -like '*manifesto.json*') { return $null }; & $Script:HashRealT -Caminho $Caminho }
    $ok = Invoke-BackupT (New-PerfilArquivos)
    Show-DiagT ((-not $ok) -and ((Get-PublicadosT).Count -eq 0) -and ($Script:Stats.BackupsCriados -eq 0)) }
Test-Caso -Id 'Q1.8' -Tipo Reproducao 'Placeholder de NUVEM que também é reparse point (Offline|RecallOnDataAccess|ReparsePoint) => [BACKUP_NUVEM] antes de copiar; nunca "zero comprovado"' {
    Reset-Cenario; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox; Set-ManifestoT
    $u = New-PerfilArquivos; [IO.File]::WriteAllText((Join-Path $u.Perfil 'Documents\nuvem.docx'), 'placeholder')
    Set-AtributosT -Raiz $u.Perfil -Atributos @{ 'Documents\nuvem.docx' = @{ Atributos = $NUVEM; LinkType = $null; Alvo = $null } }
    $ok = Invoke-BackupT $u
    Show-DiagT ((-not $ok) -and ((Get-Chamadas 'Nativo:*') -eq 0) -and ((Get-LogJ) -match 'BACKUP_NUVEM.*nuvem\.docx') -and ((Get-PublicadosT).Count -eq 0)) }
Test-Caso -Id 'Q1.9' -Tipo Reproducao 'Junction para FORA do perfil: não é seguida (pasta nunca listada) e aparece na evidência (manifesto JSON e log)' {
    Reset-Cenario; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox; Set-ManifestoT
    $u = New-PerfilArquivos; $j = Join-Path $u.Perfil 'Links\Externo'; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $j -Force | Out-Null; [IO.File]::WriteAllText((Join-Path $j 'segredo.txt'), 'fora do perfil')
    Set-AtributosT -Raiz $u.Perfil -Atributos @{ 'Links\Externo' = @{ Atributos = [int][IO.FileAttributes]::ReparsePoint; LinkType = 'Junction'; Alvo = 'D:\Compartilhado' } }
    $Script:NaoCopiarT = @()   # o robocopy simulado copiaria Links inteiro; o /XJ real pula o vínculo
    Set-Mock 'Invoke-NativeCommand' { param($Arquivo, $Argumentos) Add-Chamada "Nativo:$Arquivo"
        $o = $Argumentos[0]; $d = $Argumentos[1]; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $d -Force | Out-Null
        foreach ($i in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $o -Force | Where-Object { $_.Name -ne 'Links' })) { Microsoft.PowerShell.Management\Copy-Item -LiteralPath $i.FullName -Destination $d -Recurse -Force }
        Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path (Join-Path $d 'Links') -Force | Out-Null
        [pscustomobject]@{ Codigo = 1; Saida = ''; Linhas = @(); Sucesso = $true; ErroInicializacao = $null } }
    $ok = Invoke-BackupT $u
    $man = @(Get-ManifestosT); $mj = if ($man.Count) { [IO.File]::ReadAllText($man[0].FullName) | ConvertFrom-Json } else { $null }
    # @(...) por fora: "$x = if (...) { @(um item) }" desdobra o item e no 5.1 ele não tem .Count
    $vinc = @(if ($mj -and $mj.PSObject.Properties['Vinculos']) { @($mj.Vinculos | Where-Object { "$($_.Caminho)" -eq 'Links\Externo' -and "$($_.Tipo)" -eq 'Junction' }) })
    Show-DiagT ($ok -and ((Get-Chamadas "GCI:$j") -eq 0) -and ($vinc.Count -eq 1) -and ((Get-LogJ) -match 'Links\\Externo')) }
Test-Caso -Id 'Q1.10' -Tipo Reproducao 'Reparse point de tipo DESCONHECIDO no perfil => tratado com cautela: backup bloqueado [BACKUP_REPARSE] e o item aparece na evidência' {
    Reset-Cenario; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox; Set-ManifestoT
    $u = New-PerfilArquivos; [IO.File]::WriteAllText((Join-Path $u.Perfil 'Documents\estranho.bin'), 'x')
    Set-AtributosT -Raiz $u.Perfil -Atributos @{ 'Documents\estranho.bin' = @{ Atributos = [int][IO.FileAttributes]::ReparsePoint; LinkType = $null; Alvo = $null } }
    $ok = Invoke-BackupT $u
    Show-DiagT ((-not $ok) -and ((Get-Chamadas 'Nativo:*') -eq 0) -and ((Get-LogJ) -match 'BACKUP_REPARSE.*estranho\.bin') -and ((Get-PublicadosT).Count -eq 0)) }

# -----------------------------------------------------------------------------
Write-Host ''; Write-Host '=== Q2 — QA-02: TELEMETRIA SEM IDENTIDADE EM CLARO ===' -ForegroundColor Cyan
# relatório REAL (Write-JsonReport) com identidades que a 7.7 não conhecia: conta AD ≠ pasta, NetBIOS, outro domínio,
# DN, nomes de DC, SID base do domínio, nome Unicode, nome curto, mensagens livres com identidade
function Set-CenarioTelemetriaT { param([string]$NomeExtra = '')
    Reset-Cenario; $null = New-LogPastaT
    $Script:Ambiente = [pscustomobject]@{ Computador = 'PC-MARIA'; Usuario = 'operador'; Administrador = $true; UsuarioSID = "$MAQ-9001"; PartOfDomain = $true; DominioDNS = 'empresa.exemplo'; Workgroup = $null
                                          IngressoVerificado = $true; Sessoes = @(); SessoesCompleto = $true; SO = 'Windows 11 Pro'; Build = 26100; Geracao = 'Windows 11'; TipoIngresso = 'AD' }
    $ad = { param($dom, $dsid, $dn, $conta, $dcs) [pscustomobject]@{ Estado = 'Inativo'; Codigo = 'AD_INATIVO'; Motivo = ('maior logon em {0}' -f $dcs[0]); Dominio = $dom; DominioSid = $dsid; Objeto = $dn; Conta = $conta
        Habilitada = $true; DcMaiorLastLogon = $dcs[0]; DcsEsperados = @($dcs); DcsRespondentes = @($dcs); DcsSemResposta = @(); Rodcs = @(); CoberturaCompleta = $true } }
    $itens = @(
        [pscustomobject]@{ Nome = 'maria'; SID = "$DOM-1101"; Caminho = 'C:\Users\maria'; Tipo = 'Domínio'; Regra = 'AD9Meses'; Estado = 'Autorizado'; Backup = 'Nenhum'; Acao = 'Removido'; Motivos = @()
                           AD = (& $ad 'empresa.exemplo' $DOM 'CN=Maria da Silva,OU=Usuarios,DC=empresa,DC=exemplo' 'EMPRESA\maria.silva' @('dc2.empresa.exemplo', 'dc1.empresa.exemplo')) }
        [pscustomobject]@{ Nome = 'joão.ção'; SID = 'S-1-5-21-9-9-9-1500'; Caminho = 'C:\Users\joão.ção'; Tipo = 'Domínio'; Regra = 'Nenhuma'; Estado = 'Indeterminado'; Backup = 'Nenhum'; Acao = 'nenhuma'; Motivos = @('[AD_FALHA] OUTRODOM\joao.cao sem resposta em dcx.outro.exemplo')
                           AD = (& $ad 'outro.exemplo' 'S-1-5-21-9-9-9' 'CN=João Ção,DC=outro,DC=exemplo' 'OUTRODOM\joao.cao' @('dcx.outro.exemplo')) }
        [pscustomobject]@{ Nome = 'ab'; SID = "$MAQ-1007"; Caminho = 'C:\Users\ab'; Tipo = 'Local'; Regra = 'Local365'; Estado = 'Preservado'; Backup = 'Nenhum'; Acao = 'nenhuma'; Motivos = @(); AD = $null }
    )
    if ($NomeExtra) { $itens += [pscustomobject]@{ Nome = $NomeExtra; SID = "$MAQ-1008"; Caminho = "C:\Users\$NomeExtra"; Tipo = 'Local'; Regra = 'Nenhuma'; Estado = 'Preservado'; Backup = 'Nenhum'; Acao = 'nenhuma'; Motivos = @(); AD = $null } }
    $Script:Estado.PoliticasPerfis = [pscustomobject]@{ Versao = $Script:Versao; Escopo = 'Todas'; StatusConsultaAD = 'Parcial'; ADConsultado = $true; Itens = $itens; Contadores = (Get-ContadoresPlano @($itens)) }
    $Script:Mensagens.Erros += ('Falha ao ler CN=Maria da Silva,OU=Usuarios,DC=empresa,DC=exemplo em dc2.empresa.exemplo para EMPRESA\maria.silva')
    $Script:Mensagens.Avisos += ('Conta OUTRODOM\joao.cao (S-1-5-21-9-9-9) sem resposta; perfil C:\Users\ab preservado')
    $Script:Config.TelemetriaHabilitada = $true; $Script:Config.TelemetriaUrl = 'https://coletor.exemplo/manutencao/_doc'; $Script:Config.TelemetriaMascararIdentidade = $true
    $Script:Estado.StatusFinal = 'SUCESSO PARCIAL'; $Script:Estado.ExitCodeFinal = 4
    $j = Get-JsonRelatorioT
    return $j }
function Get-CaminhosJsonT { param($O, [string]$P = '$')
    if ($null -eq $O) { return @("$P=null") }
    if ($O -is [string]) { return @("$P=string") }
    if ($O -is [bool]) { return @("$P=bool:$O") }
    if ($O -is [int] -or $O -is [long] -or $O -is [double] -or $O -is [decimal]) { return @("$P=num:$O") }
    if ($O -is [datetime]) { return @("$P=data") }
    if ($O -is [System.Collections.IEnumerable] -and $O -isnot [System.Collections.IDictionary] -and $O -isnot [pscustomobject]) { $i = 0; return @(foreach ($x in $O) { Get-CaminhosJsonT $x ("$P[$i]"); $i++ }) }
    return @(foreach ($pr in $O.PSObject.Properties) { Get-CaminhosJsonT $pr.Value ("$P.$($pr.Name)") }) }
$Script:IdentidadesProibidasT = @('maria', 'silva', 'EMPRESA', 'empresa.exemplo', 'dc1', 'dc2', 'dcx', 'OUTRODOM', 'outro.exemplo', 'joão', 'joao', 'PC-MARIA', 'S-1-5-21-7-7-7', 'S-1-5-21-9-9-9', 'S-1-5-21-1-1-1')
function Get-VazamentosT { param([string]$Corpo)
    $Corpo = [regex]::Replace($Corpo, '\bh[0-9a-f]{8}\b', 'hPSEUDO')   # pseudônimo hexadecimal pode conter "dc1", "ab"... por acaso
    # 7.9 — o mesmo vale para os SHA-256 do relatório (código, configuração): o hash da 7.9 contém "...42DC26..." e casava
    # com "dc2" sem ser identidade; hash não é identidade — neutralizado como o pseudônimo
    $Corpo = [regex]::Replace($Corpo, '\b[0-9A-Fa-f]{64}\b', 'HASH256')
    # 7.3.1 — a pasta da SANDBOX do harness (<rótulo>_<8 hex aleatórios>) aparece nos caminhos do relatório e o sufixo
    # aleatório continha "dc1"/"dc2" em ~0,3% das execuções (falha intermitente no gate do 5.1). Só o nome EXATO da pasta
    # desta execução é neutralizado: pasta criada pelo teste não é identidade; a lista de identidades não muda
    if ($Script:H.TmpBase) { $Corpo = $Corpo.Replace([IO.Path]::GetFileName("$($Script:H.TmpBase)".TrimEnd('\')), 'SANDBOX') }
    $v = @(foreach ($id in $Script:IdentidadesProibidasT) { if ($Corpo.IndexOf($id, [StringComparison]::OrdinalIgnoreCase) -ge 0) { $id } })
    # sobrenome Unicode do alvo fictício: "Ção" com maiúscula (palavras comuns como "simulação"/"SIMULAÇÃO" não contam)
    if ($Corpo.IndexOf('Ção', [StringComparison]::Ordinal) -ge 0) { $v += 'Ção' }
    # nome curto: valor JSON exato ou segmento de caminho
    if ($Corpo -match '"ab"' -or $Corpo -match '\\\\ab(\\\\|")' -or $Corpo -match '\\\\ab ') { $v += 'ab' }
    return @($v) }
Test-Caso -Id 'Q2.1' -Tipo Reproducao 'Corpo MASCARADO sem identidade em claro: conta AD ≠ pasta, NetBIOS, outro domínio, DN, DCs, SIDs base, Unicode, nome curto e mensagens livres' {
    $j = Set-CenarioTelemetriaT
    if (-not $j) { return $false }
    $corpo = Get-PacoteTelemetria
    $vaz = @(Get-VazamentosT $corpo)
    if ($vaz.Count) { Write-Host ("      em claro no corpo: {0}" -f ($vaz -join ', ')) -ForegroundColor Yellow }
    $o = $corpo | ConvertFrom-Json
    ($vaz.Count -eq 0) -and ($o.RunId -eq 'TESTE0000780') }
Test-Caso -Id 'Q2.2' -Tipo Reproducao 'Máscara mantém o JSON: mesmas chaves, mesmos tipos e os MESMOS códigos (StatusFinal, CodigoSaida, Estado, Regra, Codigo), mesmo com uma conta chamada "Status"' {
    $j = Set-CenarioTelemetriaT -NomeExtra 'Status'
    if (-not $j) { return $false }
    $Script:Config.TelemetriaMascararIdentidade = $false; $claro = Get-PacoteTelemetria
    $Script:Config.TelemetriaMascararIdentidade = $true; $masc = Get-PacoteTelemetria
    $oc = $claro | ConvertFrom-Json; $om = $masc | ConvertFrom-Json
    $cc = @(Get-CaminhosJsonT $oc | ForEach-Object { $_ -replace '=string$', '' -replace '=data$', '' }); $cm = @(Get-CaminhosJsonT $om | ForEach-Object { $_ -replace '=string$', '' -replace '=data$', '' })
    $dif = @(Compare-Object $cc $cm | ForEach-Object { $_.InputObject })
    if ($dif.Count) { Write-Host ("      estrutura diferente: {0}" -f (($dif | Select-Object -First 4) -join ' | ')) -ForegroundColor Yellow }
    $codigos = { param($o) @("$($o.StatusFinal)", "$($o.CodigoSaida)", "$($o.Relatorio.Status)", "$($o.Relatorio.ExitCode)") + @($o.Relatorio.PoliticasPerfis.Itens | ForEach-Object { "$($_.Estado)|$($_.Regra)|$($_.Acao)|$($_.AD.Codigo)" }) }
    ($dif.Count -eq 0) -and ((@(& $codigos $oc) -join ';') -ceq (@(& $codigos $om) -join ';')) -and ($om.PSObject.Properties.Name -contains 'StatusFinal') }
Test-Caso -Id 'Q2.3' -Tipo Reproducao 'Segredo-canário do token: nunca no log, no corpo, no motivo devolvido nem no relatório — nem quando o coletor ecoa o cabeçalho no erro (sem HTTP real)' {
    $j = Set-CenarioTelemetriaT
    if (-not $j) { return $false }
    $canario = 'canario-' + [guid]::NewGuid().ToString('N')
    $nomeVar = 'MW_CANARIO_780_' + [guid]::NewGuid().ToString('N').Substring(0, 6)
    [Environment]::SetEnvironmentVariable($nomeVar, $canario, 'Process'); $Script:Config.TelemetriaVariavelToken = $nomeVar
    $Script:CorpoT = $null; $Script:CabT = $null
    Set-Mock 'Invoke-EnvioTelemetria' { param($Url, $Corpo, $Cabecalhos, $TimeoutSeg) $Script:CorpoT = $Corpo; $Script:CabT = $Cabecalhos; throw ("401 Unauthorized: credencial recusada ({0})" -f $Cabecalhos['Authorization']) }
    try { $r = Send-TelemetriaManutencao } finally { [Environment]::SetEnvironmentVariable($nomeVar, $null, 'Process') }
    $rel = [IO.File]::ReadAllText($Script:Estado.JsonFile)
    ($Script:CabT['Authorization'] -eq "Bearer $canario") -and ((Get-LogJ) -notmatch [regex]::Escape($canario)) -and ("$($r.Motivo)" -notmatch [regex]::Escape($canario)) -and
    ("$Script:CorpoT" -notmatch [regex]::Escape($canario)) -and ($rel -notmatch [regex]::Escape($canario)) -and (-not $r.Enviado) }

# -----------------------------------------------------------------------------
Write-Host ''; Write-Host '=== Q3 — QA-03: SIMULADO NUNCA SOMA NO REAL ===' -ForegroundColor Cyan
function New-PastaTempT { param([string]$Nome, [int]$N = 2)
    $d = Join-Path $Script:H.TmpBase ("temp-$Nome-" + [guid]::NewGuid().ToString('N').Substring(0, 4)); Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $d -Force | Out-Null
    foreach ($i in 1..$N) { [IO.File]::WriteAllText((Join-Path $d "f$i.tmp"), ('x' * (100 * $i))) }; return $d }
function Set-LimpezaSandboxT {
    $Script:Config.IdadeMinimaArquivoHoras = 0
    Set-Mock 'Assert-OperationAllowed' { param($Operacao, $Tipo) $true }
    Set-Mock 'Assert-CaminhoTemporario' { param($Caminho, [switch]$Silenciosa) $true }
    Set-Mock 'Assert-NoUnsafeReparsePoint' { param($Caminho, $Rotulo, [switch]$Silenciosa) $true }
    Set-Mock 'Assert-NoUnsafeReparsePointChain' { param($Caminho, $Ancora, $Rotulo, [switch]$ConfirmarResolucao, [switch]$Silenciosa) $true }
    Set-Mock 'Get-AncoraDeCaminho' { param($Caminho) $Script:H.TmpBase } }
Test-Caso -Id 'Q3.1' -Tipo Reproducao 'Sessão real → SIMULAÇÃO (opção 9) → real: arquivos da simulação preservados, o real depois remove, e as métricas REAIS (contadores e relatório JSON) não incluem nada simulado' {
    Reset-Cenario; $Script:Estado.ModoEfetivo = 'Interativo'; $null = New-LogPastaT; Set-LimpezaSandboxT
    $a = New-PastaTempT 'a'; $b = New-PastaTempT 'b'; $c = New-PastaTempT 'c'
    $null = Clear-TargetFolder -Caminho $a -Rotulo 'A' -SemProgresso
    $Script:Estado.Simulacao = $true; $null = Clear-TargetFolder -Caminho $b -Rotulo 'B' -SemProgresso; $Script:Estado.Simulacao = $false
    $null = Clear-TargetFolder -Caminho $c -Rotulo 'C' -SemProgresso
    $bytesReais = 300 + 300
    $j = Get-JsonRelatorioT
    $restA = @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $a -File).Count; $restB = @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $b -File).Count; $restC = @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $c -File).Count
    $ok = ($restA -eq 0) -and ($restB -eq 2) -and ($restC -eq 0) -and ($Script:Stats.ArquivosRemovidos -eq 4) -and ([long]$Script:Stats.EspacoLiberado -eq $bytesReais) -and
          $j -and ($j.Metricas.ArquivosRemovidos -eq 4) -and ([long]$j.Metricas.BytesLiberados -eq $bytesReais)
    if (-not $ok) { Write-Host ("      reais: removidos={0} bytes={1}; JSON: {2}/{3}; restam A={4} B={5} C={6}" -f $Script:Stats.ArquivosRemovidos, $Script:Stats.EspacoLiberado, $j.Metricas.ArquivosRemovidos, $j.Metricas.BytesLiberados, $restA, $restB, $restC) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'Q3.2' -Tipo Reproducao 'Relatório separa SIMULADO de REALIZADO: o JSON traz as métricas simuladas à parte (2 arquivos e os bytes da pasta simulada) — o mesmo valor em todos os formatos' {
    Reset-Cenario; $Script:Estado.ModoEfetivo = 'Interativo'; $null = New-LogPastaT; Set-LimpezaSandboxT
    $b = New-PastaTempT 'b'
    $Script:Estado.Simulacao = $true; $null = Clear-TargetFolder -Caminho $b -Rotulo 'B' -SemProgresso; $Script:Estado.Simulacao = $false
    $j = Get-JsonRelatorioT
    $sim = if ($j -and $j.PSObject.Properties['MetricasSimuladas']) { $j.MetricasSimuladas } else { $null }
    $sim -and ($sim.ArquivosRemovidos -eq 2) -and ([long]$sim.BytesLiberados -eq 300) -and ($j.Metricas.ArquivosRemovidos -eq 0) -and ([long]$j.Metricas.BytesLiberados -eq 0) }
Test-Caso -Id 'Q3.3' -Tipo Reproducao 'Conta local sem perfil removida em SIMULAÇÃO não conta como excluída de verdade (UsuariosExcluidos real = 0; nenhuma mutação)' {
    Reset-Cenario; Set-Autorizado
    Set-CenarioT -Contas @{ $SID_L = [pscustomobject]@{ Nome = 'antigo'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-500) } }
    Set-Mock 'Assert-OperationAllowed' { param($Operacao, $Tipo) $true }
    Set-Mock 'Test-ContaLocalAusentePorSid' { param($Sid) ($Script:ContasRemovidasT -contains $Sid) }
    $Script:Estado.Simulacao = $true
    $r = Remove-ContaLocalSemPerfil -Conta ([pscustomobject]@{ Nome = 'antigo'; SID = $SID_L; LastLogon = $T0.AddDays(-500) })
    $Script:Estado.Simulacao = $false
    Show-DiagT ($r -and ((Get-Mut) -eq 0) -and ($Script:Stats.UsuariosExcluidos -eq 0)) }

# -----------------------------------------------------------------------------
Write-Host ''; Write-Host '=== Q4 — QA-04: CONTA SEM PERFIL COM PROCESSO VIVO ===' -ForegroundColor Cyan
function Invoke-ContaSemPerfilT { param([object[]]$Processos = @(), $Confiavel = $true)
    Reset-Cenario; Set-Autorizado
    Set-CenarioT -Contas @{ $SID_L = [pscustomobject]@{ Nome = 'antigo'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-500) } } -Processos $Processos -ProcConfiavel $Confiavel
    Set-Mock 'Assert-OperationAllowed' { param($Operacao, $Tipo) $true }
    Set-Mock 'Test-ContaLocalAusentePorSid' { param($Sid) ($Script:ContasRemovidasT -contains $Sid) }
    return (Remove-ContaLocalSemPerfil -Conta ([pscustomobject]@{ Nome = 'antigo'; SID = $SID_L; LastLogon = $T0.AddDays(-500) })) }
Test-Caso -Id 'Q4.1' -Tipo Reproducao 'Conta sem perfil com PROCESSO VIVO do SID => preservada; Remove-LocalUser chamado ZERO vezes; nenhum processo encerrado' {
    $r = Invoke-ContaSemPerfilT -Processos @([pscustomobject]@{ Nome = 'servico-legado.exe'; ProcessId = 4242 })
    Show-DiagT (($r -eq $false) -and ((Get-Chamadas 'MUT:Remove-LocalUser:*') -eq 0) -and ((Get-Chamadas 'MUT:Stop-Process') -eq 0) -and ((Get-Chamadas "Processos:$SID_L") -ge 1)) }
Test-Caso -Id 'Q4.2' -Tipo Reproducao 'Consulta de processos NÃO confiável (proprietário indeterminado) => preservada; remoção zero vezes' {
    $r = Invoke-ContaSemPerfilT -Confiavel $false
    Show-DiagT (($r -eq $false) -and ((Get-Chamadas 'MUT:Remove-LocalUser:*') -eq 0) -and ((Get-Chamadas "Processos:$SID_L") -ge 1)) }
Test-Caso -Id 'Q4.3' -Tipo Positivo 'Controle: sem processo e com todas as guardas válidas => removida e confirmada ausente' {
    $r = Invoke-ContaSemPerfilT
    Show-DiagT (($r -eq $true) -and ((Get-Chamadas "MUT:Remove-LocalUser:$SID_L") -eq 1) -and ($Script:Stats.UsuariosExcluidos -eq 1)) }

# -----------------------------------------------------------------------------
Write-Host ''; Write-Host '=== Q5 — QA-05: PRAZO E CANCELAMENTO DO AD EM CADA ETAPA ===' -ForegroundColor Cyan
# relógio monotônico CONTROLADO pelo teste; adaptador LDAP e etapas do AD são espiões
function Set-AdEspiaoT { param([scriptblock]$NaTopologia = $null, [scriptblock]$NoObjeto = $null)
    $Script:MonoT = 1000.0; $Script:NaTopoT = $NaTopologia; $Script:NoObjT = $NoObjeto; $Script:CancelT = $false
    Set-Mock 'Get-SegundosMonotonicos' { $Script:MonoT }
    Set-Mock 'Initialize-AdaptadorLDAP' { [pscustomobject]@{ Disponivel = $true; Erro = $null } }
    Set-Mock 'Test-CancelamentoSolicitado' { [bool]$Script:CancelT }
    Set-Mock 'Get-TopologiaDominioAD' { param($SidDominio, $TimeoutSeg) Add-Chamada 'AD:Topologia'; if ($Script:NaTopoT) { & $Script:NaTopoT }; New-TopoT }
    Set-Mock 'Read-ObjetoADPorSid' { param($Servidor, $DominioDns, $Sid, $TimeoutSeg) Add-Chamada 'AD:Objeto'; if ($Script:NoObjT) { & $Script:NoObjT }; [pscustomobject]@{ Servidor = $Servidor; Sucesso = $true; Objetos = @(New-ObjT -Sid $Sid); Erro = $null } }
    Set-Mock 'Read-GruposTokenAD' { param($Servidor, $ObjectGuid, $TimeoutSeg) Add-Chamada 'AD:Grupos'; [pscustomobject]@{ Sucesso = $true; Sids = @("$DOM-513"); Erro = $null } }
    Set-Mock 'Read-LastLogonDC' { param($Servidor, $ObjectGuid, $TimeoutSeg) Add-Chamada 'AD:LastLogon'; New-LeiT -Dc $Servidor -Data $T0.AddDays(-400) -Sid $SID_A }
    Set-Mock 'Read-LastLogonDCLote' { param($Servidor, $Servidores, $ObjectGuid, $TimeoutSeg) Add-Chamada 'AD:LastLogonLote'; @($Servidores | ForEach-Object { New-LeiT -Dc $_ -Data $T0.AddDays(-400) -Sid $SID_A }) }
    $Script:Config.TimeoutConsultaADSegundos = 5 }
function Get-ChamadasADT { @($Script:Chamadas | Where-Object { $_ -like 'AD:*' }) }
Test-Caso -Id 'Q5.1' -Tipo Reproducao 'Prazo da rodada JÁ esgotado ao entrar na atividade AD => ZERO chamadas (topologia, objeto, lastLogon); evidência indeterminada' {
    Reset-Cenario; Set-AdEspiaoT; $Script:PrazoAvaliacaoADSeg = $Script:MonoT - 1
    $ev = Get-EvidenciaAtividadeAD -Sid $SID_A -LimiteUtc $LIM9 -AgoraUtc $T0
    $Script:PrazoAvaliacaoADSeg = $null
    $ch = @(Get-ChamadasADT); if ($ch.Count) { Write-Host ("      chamadas AD: {0}" -f ($ch -join ', ')) -ForegroundColor Yellow }
    ($ch.Count -eq 0) -and ($ev.Avaliacao.Estado -ne 'Inativo') }
Test-Caso -Id 'Q5.2' -Tipo Reproducao 'Prazo JÁ esgotado ao entrar no privilégio AD => ZERO chamadas (topologia, objeto, grupos); privilégio indeterminado' {
    Reset-Cenario; Set-AdEspiaoT; Use-Original 'Get-PrivilegioContaAD'; $Script:PrazoAvaliacaoADSeg = $Script:MonoT - 1
    $p = Get-PrivilegioContaAD -Sid $SID_A
    $Script:PrazoAvaliacaoADSeg = $null
    $ch = @(Get-ChamadasADT); if ($ch.Count) { Write-Host ("      chamadas AD: {0}" -f ($ch -join ', ')) -ForegroundColor Yellow }
    ($ch.Count -eq 0) -and ($p.Privilegiada -ne $false) }
Test-Caso -Id 'Q5.3' -Tipo Reproducao 'Prazo EXPIRA durante a topologia => busca do objeto e lastLogon NÃO são chamados' {
    Reset-Cenario; Set-AdEspiaoT -NaTopologia { $Script:MonoT += 600 }; $Script:PrazoAvaliacaoADSeg = $Script:MonoT + 60
    $ev = Get-EvidenciaAtividadeAD -Sid $SID_A -LimiteUtc $LIM9 -AgoraUtc $T0
    $Script:PrazoAvaliacaoADSeg = $null
    $ch = @(Get-ChamadasADT)
    Show-DiagT ((@($ch | Where-Object { $_ -eq 'AD:Topologia' }).Count -eq 1) -and (@($ch | Where-Object { $_ -ne 'AD:Topologia' }).Count -eq 0) -and ($ev.Avaliacao.Estado -ne 'Inativo')) }
Test-Caso -Id 'Q5.4' -Tipo Reproducao 'ESC (cancelamento) durante a busca do objeto => grupos/lastLogon NÃO são chamados; privilégio e atividade indeterminados' {
    Reset-Cenario; Set-AdEspiaoT -NoObjeto { $Script:CancelT = $true }; Use-Original 'Get-PrivilegioContaAD'; $Script:PrazoAvaliacaoADSeg = $Script:MonoT + 600
    $p = Get-PrivilegioContaAD -Sid $SID_A
    $g = @(Get-ChamadasADT | Where-Object { $_ -eq 'AD:Grupos' }).Count
    Clear-Chamadas; $Script:CancelT = $false; $Script:NoObjT = { $Script:CancelT = $true }
    $ev = Get-EvidenciaAtividadeAD -Sid $SID_A -LimiteUtc $LIM9 -AgoraUtc $T0
    $Script:PrazoAvaliacaoADSeg = $null
    $l = @(Get-ChamadasADT | Where-Object { $_ -like 'AD:LastLogon*' }).Count
    Show-DiagT (($g -eq 0) -and ($p.Privilegiada -ne $false) -and ($l -eq 0) -and ($ev.Avaliacao.Estado -ne 'Inativo')) }
Test-Caso -Id 'Q5.5' -Tipo Reproducao 'REVALIDAÇÃO antes da remoção tem prazo próprio: se ele expira na topologia, nada mais é consultado e o alvo é abortado' {
    Reset-Cenario; Set-Autorizado
    Set-CenarioT -Perfis @((New-PerfilT 'maria.EMPRESA' $SID_A 10))
    Set-AdEspiaoT -NaTopologia { $Script:MonoT += 100000 }
    Reset-Mock 'Get-EvidenciaAtividadeAD'
    Set-Mock 'Get-PrivilegioContaAD' { param($Sid, $CacheTopologia) Add-Chamada "AD:Privilegio:$Sid"; [pscustomobject]@{ Privilegiada = $false; Codigo = 'AD_SEM_PRIVILEGIO'; Motivo = 'teste' } }
    $u = [pscustomobject]@{ Nome = 'maria.EMPRESA'; SID = $SID_A; Perfil = (Join-Path $Script:RaizPerfis 'maria.EMPRESA'); Tipo = 'Domínio'; ContaLocal = $false }
    $Script:Estado.PoliticaAtiva = 'AD9Meses'
    $rev = Invoke-RevalidacaoImediata -Usuario $u -Dias 0 -Regra 'AD9Meses'
    $ch = @(Get-ChamadasADT | Where-Object { $_ -like 'AD:*' -and $_ -notlike 'AD:Privilegio:*' })
    Show-DiagT (($null -eq $rev) -and (@($ch | Where-Object { $_ -eq 'AD:Topologia' }).Count -eq 1) -and (@($ch | Where-Object { $_ -in 'AD:Objeto', 'AD:LastLogon', 'AD:LastLogonLote' }).Count -eq 0)) }

# -----------------------------------------------------------------------------
Write-Host ''; Write-Host '=== Q6 — QA-06: DURAÇÃO MONOTÔNICA ===' -ForegroundColor Cyan
Test-Caso -Id 'Q6.1' -Tipo Reproducao 'Relógio civil RECUOU 2 h durante a execução (1 h real): duração = 1 h pelo relógio monotônico, nunca negativa; início civil preservado' {
    Reset-Cenario; $null = New-LogPastaT
    $Script:Estado.Inicio = (Get-Date).AddHours(2); $Script:Estado['InicioSeg'] = (Get-SegundosMonotonicos) - 3600
    $j = Get-JsonRelatorioT
    $ok = $j -and ([int]$j.DuracaoSegundos -ge 3595) -and ([int]$j.DuracaoSegundos -le 3700) -and ("$($j.Duration)" -match '^01:0[01]:\d\d$') -and ([datetime]$j.Inicio -gt (Get-Date).AddHours(1))
    if (-not $ok -and $j) { Write-Host ("      Duration={0} DuracaoSegundos={1}" -f $j.Duration, $j.DuracaoSegundos) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'Q6.2' -Tipo Reproducao 'Execução com mais de 24 h: a duração não "dá a volta" (25:01:01 => 1.01:01:01, 90061 s)' {
    Reset-Cenario; $null = New-LogPastaT
    $Script:Estado.Inicio = (Get-Date).AddSeconds(-90061); $Script:Estado['InicioSeg'] = (Get-SegundosMonotonicos) - 90061
    $j = Get-JsonRelatorioT
    $ok = $j -and ([int]$j.DuracaoSegundos -ge 90060) -and ([int]$j.DuracaoSegundos -le 90100) -and ("$($j.Duration)" -match '^1\.01:01:0\d$')
    if (-not $ok -and $j) { Write-Host ("      Duration={0} DuracaoSegundos={1}" -f $j.Duration, $j.DuracaoSegundos) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'Q6.3' -Tipo Reproducao 'Relatório final: console e JSON mostram a MESMA duração (um único fechamento), com o relógio civil recuado' {
    Reset-Cenario; $null = New-LogPastaT; $Script:Config.GerarRelatorioJson = $true
    $Script:Estado.Inicio = (Get-Date).AddHours(2); $Script:Estado['InicioSeg'] = (Get-SegundosMonotonicos) - 3725
    $reg = @(Get-RegistrosConsole -ManterSilencioso { $null = Write-FinalReport })
    $j = if ($Script:Estado.JsonFile) { [IO.File]::ReadAllText($Script:Estado.JsonFile) | ConvertFrom-Json } else { $null }
    $lin = @(Find-RegistroConsole -Registros $reg -Padrao '^\s*Duração \.+: ')
    $txt = if ($lin.Count) { ($lin[0].Texto -replace '^\s*Duração \.+:\s*', '').Trim() } else { '' }
    $ok = $j -and ($txt -ceq "$($j.Duration)") -and ("$($j.Duration)" -match '^01:02:0\d$')
    if (-not $ok) { Write-Host ("      console='{0}' JSON='{1}'" -f $txt, $j.Duration) -ForegroundColor Yellow }
    $ok }

# -----------------------------------------------------------------------------
Write-Host ''; Write-Host '=== Q7 — QA-07: HISTÓRICO DA SESSÃO ===' -ForegroundColor Cyan
Test-Caso -Id 'Q7.1' -Tipo Reproducao 'Execução (perfil removido) seguida de avaliação VAZIA: o relatório conserva o alvo removido e os totais da sessão (analisados 1, excluídos 1)' {
    Reset-Cenario; Set-Autorizado; $null = New-LogPastaT
    Set-CenarioT -Perfis @((New-PerfilT 'maria.EMPRESA' $SID_A 10)) -AD @{ $SID_A = $LIM9.AddDays(-30) }
    $e = Invoke-FluxoT -Escopo 'AD9Meses'
    $rem = @(@($Script:Estado.PoliticasPerfis.Itens) | Where-Object { $_.SID -eq $SID_A -and $_.Acao -eq 'Removido' }).Count
    Set-CenarioT -Perfis @()
    $e2 = Invoke-FluxoT -Escopo 'Todas' -Acao 'Avaliar'
    $j = Get-JsonRelatorioT
    $txt = if ($Script:Estado.JsonFile) { [IO.File]::ReadAllText($Script:Estado.JsonFile) } else { '' }
    $alvoNoRel = @([regex]::Matches($txt, ('"SID":\s*"{0}"' -f [regex]::Escape($SID_A)))).Count -ge 1
    $ok = ($null -eq $e) -and ($rem -eq 1) -and $j -and $alvoNoRel -and ($j.Metricas.UsuariosAnalisados -ge 1) -and ($j.Metricas.UsuariosExcluidos -eq 1)
    if (-not $ok) { Write-Host ("      removido no plano 1: {0}; no relatório: {1}; analisados={2} excluídos={3}" -f $rem, $alvoNoRel, $j.Metricas.UsuariosAnalisados, $j.Metricas.UsuariosExcluidos) -ForegroundColor Yellow }
    Show-DiagT $ok }

# -----------------------------------------------------------------------------
Write-Host ''; Write-Host '=== Q8 — QA-08: AD PARCIAL COM ALVOS REMOVIDOS ===' -ForegroundColor Cyan
Test-Caso -Id 'Q8.1' -Tipo Reproducao 'Cabeçalho: consulta AD PARCIAL com 1 removido e 1 não confirmado => não diz "perfis preservados" para todos; só o não confirmado aparece como preservado' {
    if (-not (Test-FuncaoExiste 'Get-ModeloContextoIdentidade')) { return $false }
    Reset-Cenario
    $itens = @([pscustomobject]@{ Nome = 'a'; SID = $SID_A; Estado = 'Autorizado'; Regra = 'AD9Meses'; Acao = 'Removido'; EstadoAD = 'Inativo' }, [pscustomobject]@{ Nome = 'b'; SID = $SID_B; Estado = 'Indeterminado'; Regra = 'Nenhuma'; Acao = 'nenhuma'; EstadoAD = 'Falha' })
    $plano = [pscustomobject]@{ StatusConsultaAD = 'Parcial'; ColetadaEmSeg = (Get-SegundosMonotonicos); ADConsultado = $true; Itens = $itens; Contadores = (Get-ContadoresPlano $itens) }
    $m = Get-ModeloContextoIdentidade -Ambiente $Script:Ambiente -ConsultaAD $plano -AgoraSeg (Get-SegundosMonotonicos)
    $blocos = @($m | ForEach-Object { $_ } | Where-Object { $_ -and $_.PSObject.Properties['Chave'] -and $_.Chave -eq 'ConsultaAD' })
    if (-not $blocos.Count) { $blocos = @($m | Where-Object { $_ -and "$($_.Rotulo)" -match 'Consulta AD' }) }
    $v = if ($blocos.Count) { "$($blocos[0].Valor)" } else { '' }
    $ok = ($v -match 'PARCIAL') -and ($v -notmatch '— perfis preservados$') -and ($v -match '1 removido') -and ($v -match '1 (preservado|não confirmado)')
    if (-not $ok) { Write-Host ("      bloco: '{0}'" -f $v) -ForegroundColor Yellow }
    $ok }
}

# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.7.0 (ALTERAÇÕES DECLARADAS) ===' -ForegroundColor Cyan
# lista PRÓPRIA da 7.8.0 (exata) + as das versões posteriores (cadeia): Tests\Alteracoes-Declaradas.ps1
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
$Script:AlteracoesDeclaradas = $Script:AlteracoesDeclaradasPorVersao['7.8.0']
function Get-TextosFuncoesT {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $h = @{}; foreach ($f in $ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { $h[$f.Name] = $f.Extent.Text }
    return $h }
function Get-HashTextoT { param([string]$Texto)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return (($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n", "`n"))) | ForEach-Object { $_.ToString('X2') }) -join '') } finally { $sha.Dispose() } }
$Script:ImpressaoT = $null
$arqImp = Join-Path $raizTestes 'impressao-funcoes-v7.7.0.json'
if ([IO.File]::Exists($arqImp)) { $Script:ImpressaoT = [IO.File]::ReadAllText($arqImp) | ConvertFrom-Json }
Test-Caso -Id 'V1' -Tipo Contrato 'PARIDADE com a 7.7.0: toda função da 7.7.0 existe e tem o MESMO texto, salvo as alterações declaradas (e justificadas) da 7.8.0' {
    if (-not $Script:ImpressaoT) { return $false }
    $atual = Get-TextosFuncoesT; $faltam = @(); $mudaram = @()
    foreach ($p in $Script:ImpressaoT.Funcoes.PSObject.Properties) {
        if (-not $atual.ContainsKey($p.Name)) { $faltam += $p.Name; continue }
        if ((Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name }
    }
    $posteriores = Get-AlteracoesPosteriores -Versao '7.8.0'
    $naoDecl = @($mudaram | Where-Object { -not $Script:AlteracoesDeclaradas.Contains($_) -and -not $posteriores.Contains($_) })
    $semMud = @($Script:AlteracoesDeclaradas.Keys | Where-Object { $mudaram -notcontains $_ })
    if ($faltam.Count -or $naoDecl.Count -or $semMud.Count) { Write-Host ("      faltam: {0} | mudaram sem declaração: {1} | declaradas sem mudança: {2}" -f ($faltam -join ','), ($naoDecl -join ','), ($semMud -join ',')) -ForegroundColor Yellow }
    ($faltam.Count -eq 0) -and ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) -and (@($Script:ImpressaoT.Funcoes.PSObject.Properties).Count -ge 320) }
Test-Caso -Id 'V2' -Tipo Contrato 'Declarações da 7.8.0: cada uma com motivo; só funções que EXISTIAM na 7.7.0 (função nova não é "alteração"); as novas aparecem como novas' {
    if (-not $Script:ImpressaoT) { return $false }
    $antigas = @($Script:ImpressaoT.Funcoes.PSObject.Properties | ForEach-Object { $_.Name })
    $semMotivo = @($Script:AlteracoesDeclaradas.Keys | Where-Object { -not "$($Script:AlteracoesDeclaradas[$_])".Trim() })
    $novasDecl = @($Script:AlteracoesDeclaradas.Keys | Where-Object { $antigas -notcontains $_ })
    $novas = @((Get-TextosFuncoesT).Keys | Where-Object { $antigas -notcontains $_ })
    if ($semMotivo.Count -or $novasDecl.Count) { Write-Host ("      sem motivo: {0} | novas declaradas como alteradas: {1}" -f ($semMotivo -join ','), ($novasDecl -join ',')) -ForegroundColor Yellow }
    ($semMotivo.Count -eq 0) -and ($novasDecl.Count -eq 0) -and ($novas -contains 'New-SnapshotExecucao') -and ($novas -contains 'ConvertTo-RelatorioHtml') -and ($novas -contains 'Get-ClasseItemManifesto') }
}

# =============================================================================
if (Test-Grupo 'A10') {
Write-Host ''; Write-Host '=== A10 — BORDAS DAS POLÍTICAS (DECISÃO ÚNICA, PURA) ===' -ForegroundColor Cyan
$Script:Tem10 = (Test-FuncaoExiste 'Get-DecisaoPoliticaPerfil') -and (Test-FuncaoExiste 'Get-AvaliacaoUsoLocal') -and (Test-FuncaoExiste 'Get-AvaliacaoAtividadeAD')
# 7.3.4 — contrato POR RELEASE (decisão do usuário: SEM BACKUP em todas as regras, Local >180 dias inclusive): até a 7.3.3
# a Local >180 dias tem backup obrigatório (Obrigatorio + BackupVerificado); a partir da 7.3.4-sem-travas, nenhum backup
$Script:Desde734 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.4-sem-travas'
$Script:BkL180T = if ($Script:Desde734) { 'Nenhum' } else { 'Obrigatorio' }
# 7.3.5 — contrato POR RELEASE: título "--- SEGURANÇA DO SISTEMA ---" (4 colunas mais curto: em 80 colunas a consulta média cabe ao lado)
$Script:Desde735 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.5-cabecalho-proposta'
$Script:TituloSegT = if ($Script:Desde735) { '--- SEGURANÇA DO SISTEMA ---' } else { '--- SEGURANÇA DO DISPOSITIVO ---' }
$OKA = [pscustomobject]@{ Autorizado = $true; Motivos = @() }
$NEGA = [pscustomobject]@{ Autorizado = $false; Motivos = @('[TRAVA] regra desligada na configuração (teste)') }
function New-PermT { param($L180 = $OKA, $AD9 = $OKA, $L365 = $OKA) [pscustomobject]@{ Local180 = $L180; AD9Meses = $AD9; Local365 = $L365; ExigirContaADDesabilitada = $false } }
$REFT = [pscustomobject]@{ Vigente = $true; AgoraUtc = $T0; Motivo = 'teste' }
# evidência de uso local como Get-UltimoUsoPerfil a monta (fonte confiável + auxiliar; conservadora = a mais recente)
function New-UsoT { param($Confiavel, $Auxiliar = $null)
    $dc = $Confiavel; if ($null -ne $Auxiliar -and ($null -eq $dc -or [datetime]$Auxiliar -gt [datetime]$dc)) { $dc = $Auxiliar }
    [pscustomobject]@{ UltimoUsoConfiavel = $Confiavel; FonteConfiavel = $(if ($null -ne $Confiavel) { 'Win32_UserProfile.LastUseTime' } else { 'nenhuma' })
                       UltimoUsoAuxiliar = $Auxiliar; FonteAuxiliar = $(if ($null -ne $Auxiliar) { 'Pasta do perfil' } else { 'nenhuma' })
                       DataConservadora = $dc; TemFonteConfiavel = ($null -ne $Confiavel) } }
function Get-LocT { param($Confiavel, $Auxiliar = $null) Get-AvaliacaoUsoLocal -Uso (New-UsoT $Confiavel $Auxiliar) -AgoraUtc $T0 }
# avaliação AD com um lastLogon (FILETIME em texto) por DC
function Get-AvADLeiT { param([string[]]$Valores, [string]$Sid = $SID_A)
    $lei = @(for ($k = 0; $k -lt $DCS.Count; $k++) { [pscustomobject]@{ Servidor = $DCS[$k]; Sucesso = $true; LastLogon = $Valores[$k]; SidObjeto = $Sid; Erro = $null } })
    Get-AvaliacaoAtividadeAD -Sid $Sid -Topologia (New-TopoT) -Busca ([pscustomobject]@{ Servidor = $DCS[0]; Sucesso = $true; Objetos = @(New-ObjT -Sid $Sid); Erro = $null }) -Leituras $lei -LimiteUtc $LIM9 -AgoraUtc $T0 }
function Get-DecT { param($Loc, $AD = $null, [string]$Tipo = 'Domínio', [object[]]$Prot = @(), $Perm = (New-PermT), [bool]$SemPerfil = $false)
    Get-DecisaoPoliticaPerfil -Evidencia ([pscustomobject]@{ Tipo = $Tipo; SemPerfil = $SemPerfil; Local = $Loc; AD = $AD; Protecoes = @($Prot) }) -Referencia $REFT -Permissoes $Perm -Escopo 'Todas' }
function Test-DecT { param($D, [string]$Regra, [string]$Backup, [string]$Estado, [string]$Rotulo = '')
    # ação permitida existe SE E SÓ SE o alvo está autorizado
    $ok = $D -and ($D.Regra -eq $Regra) -and ($D.Backup -eq $Backup) -and ($D.Estado -eq $Estado) -and (($D.Estado -eq 'Autorizado') -eq (@($D.AcoesPermitidas).Count -gt 0))
    if (-not $ok) { Write-Host ("      {0}: obtido regra={1} backup={2} estado={3} | {4}" -f $Rotulo, $D.Regra, $D.Backup, $D.Estado, ((@($D.Motivos) | Select-Object -First 2) -join ' / ')) -ForegroundColor Yellow }
    return [bool]$ok }
$ADREC = $null; $ADINAT = $null
if ($Script:Tem10) { $ADREC = Get-AvAD -Data $T0.AddDays(-3); $ADINAT = Get-AvAD -Data $LIM9.AddDays(-30) }
Test-Caso -Id 'A10.1' -Tipo Regressao 'Limite de 180 dias: 180 d + 1 s => Local180 COM backup verificado; exatamente 180 d => preservado (comparação estrita) (7.3.4+: Local180 SEM backup)' {
    if (-not $Script:Tem10) { return $false }
    $a = Get-DecT (Get-LocT $T0.AddDays(-180).AddSeconds(-1)) $ADREC
    $b = Get-DecT (Get-LocT $T0.AddDays(-180)) $ADREC
    (Test-DecT $a 'Local180' $Script:BkL180T 'Autorizado' '180+1s') -and ((@($a.Acoes) -contains 'BackupVerificado') -ne $Script:Desde734) -and (Test-DecT $b 'Nenhuma' 'NaoSeAplica' 'Preservado' '180') }
Test-Caso -Id 'A10.2' -Tipo Regressao 'Limite de 365 dias: 365 d + 1 s => Local365 SEM backup; exatamente 365 d => Local180 com backup (7.3.4+: Local180 SEM backup)' {
    if (-not $Script:Tem10) { return $false }
    $a = Get-DecT (Get-LocT $T0.AddDays(-365).AddSeconds(-1)) $ADREC
    $b = Get-DecT (Get-LocT $T0.AddDays(-365)) $ADREC
    (Test-DecT $a 'Local365' 'Nenhum' 'Autorizado' '365+1s') -and (@($a.Acoes) -notcontains 'BackupVerificado') -and (Test-DecT $b 'Local180' $Script:BkL180T 'Autorizado' '365') }
Test-Caso -Id 'A10.3' -Tipo Regressao 'Limite de 9 meses (calendário): logon AD 1 s ANTES do limite com uso local de 181 d => AD9Meses SEM backup (precede Local180); logon NO limite => Local180 com backup (7.3.4+: Local180 SEM backup)' {
    if (-not $Script:Tem10) { return $false }
    $a = Get-DecT (Get-LocT $T0.AddDays(-181)) (Get-AvAD -Data $LIM9.AddSeconds(-1))
    $b = Get-DecT (Get-LocT $T0.AddDays(-181)) (Get-AvAD -Data $LIM9)
    (Test-DecT $a 'AD9Meses' 'Nenhum' 'Autorizado' 'AD-1s') -and ($a.Origem -eq 'AD') -and (Test-DecT $b 'Local180' $Script:BkL180T 'Autorizado' 'AD=limite') }
Test-Caso -Id 'A10.4' -Tipo Regressao 'AD ATIVO e uso local >365 d => Local365 (precede; o logon recente no AD não impede), SEM backup, só o perfil' {
    if (-not $Script:Tem10) { return $false }
    $d = Get-DecT (Get-LocT $T0.AddDays(-400)) $ADREC
    (Test-DecT $d 'Local365' 'Nenhum' 'Autorizado' 'AD ativo + 400') -and ($d.Regras.AD9Meses.Satisfeita -eq $false) -and ($d.Regras.AD9Meses.Codigo -eq 'AD_RECENTE') -and
    ((@($d.AcoesPermitidas) -join ',') -eq 'RemoverPerfil') }
Test-Caso -Id 'A10.5' -Tipo Regressao 'Regras SOBREPOSTAS (uso local 400 d + AD inativo): UMA regra efetiva (Local365), SEM backup; as outras ficam registradas como satisfeitas, não aplicadas' {
    if (-not $Script:Tem10) { return $false }
    $d = Get-DecT (Get-LocT $T0.AddDays(-400)) $ADINAT
    (Test-DecT $d 'Local365' 'Nenhum' 'Autorizado' 'sobrepostas') -and ($d.Regras.AD9Meses.Satisfeita -eq $true) -and ($d.Regras.Local180.Satisfeita -eq $true) -and (@($d.Acoes) -notcontains 'BackupVerificado') }
Test-Caso -Id 'A10.6' -Tipo Regressao 'Regra VENCEDORA negada => NaoAutorizado, sem cair na seguinte: Local365 negada (Local180 liberada) e AD9Meses negada (Local180 liberada) — nunca vira remoção com backup' {
    if (-not $Script:Tem10) { return $false }
    $a = Get-DecT (Get-LocT $T0.AddDays(-400)) $ADREC -Perm (New-PermT -L365 $NEGA)
    $b = Get-DecT (Get-LocT $T0.AddDays(-200)) $ADINAT -Perm (New-PermT -AD9 $NEGA)
    (Test-DecT $a 'Local365' 'Nenhum' 'NaoAutorizado' 'L365 negada') -and (Test-DecT $b 'AD9Meses' 'Nenhum' 'NaoAutorizado' 'AD9 negada') -and
    ((@($a.Motivos) -join ' ') -match '\[TRAVA\]') -and ((@($b.Motivos) -join ' ') -match '\[TRAVA\]') }
Test-Caso -Id 'A10.7' -Tipo Reproducao 'Datas NULAS e ZERO: sem LastUseTime, LastUseTime 1601-01-01 (FILETIME 0) ou DateTime.MinValue => nunca Local180/Local365 (ausência de prova); lastLogon 0 / "nunca" em todos os DCs => nunca AD9Meses' {
    if (-not $Script:Tem10) { return $false }
    $zero = [datetime]::FromFileTimeUtc(0)
    $locs = [ordered]@{ 'nulo' = (Get-LocT $null); 'FILETIME 0' = (Get-LocT $zero); 'MinValue' = (Get-LocT ([datetime]::MinValue)); 'zero + auxiliar antigo' = (Get-LocT $zero $T0.AddDays(-500)) }
    $ok = $true
    foreach ($k in $locs.Keys) {
        if ($locs[$k].Estado -ne 'SemFonte') { $ok = $false; Write-Host ("      {0}: Estado={1} ({2})" -f $k, $locs[$k].Estado, $locs[$k].Motivo) -ForegroundColor Yellow }
        if (-not (Test-DecT (Get-DecT $locs[$k] $ADREC) 'Nenhuma' 'NaoSeAplica' 'Indeterminado' $k)) { $ok = $false }
    }
    $ad0 = Get-AvADLeiT @('0', '0', '0'); $adMax = Get-AvADLeiT @('9223372036854775807', '9223372036854775807', '9223372036854775807')
    $ok -and ($ad0.Estado -eq 'Desconhecido') -and ($ad0.Codigo -eq 'AD_SEM_LOGON') -and ($adMax.Codigo -eq 'AD_SEM_LOGON') -and
    (Test-DecT (Get-DecT (Get-LocT $T0.AddDays(-10)) $ad0) 'Nenhuma' 'NaoSeAplica' 'Indeterminado' 'AD zero + local recente') -and
    (Test-DecT (Get-DecT (Get-LocT $T0.AddDays(-200)) $adMax) 'Local180' $Script:BkL180T 'Autorizado' 'AD "nunca" + local 200') }   # 7.3.4 — Local180 SEM backup
Test-Caso -Id 'A10.8' -Tipo Regressao 'Datas FUTURAS: uso local no futuro => nenhuma regra (nem AD9Meses, mesmo com AD inativo); lastLogon no futuro num DC => AD inválido, AD9Meses nunca' {
    if (-not $Script:Tem10) { return $false }
    $lf = Get-LocT $T0.AddDays(2)
    $a = Get-DecT $lf $ADINAT
    $adf = Get-AvADLeiT @((ConvertTo-FT $T0.AddDays(2)), (ConvertTo-FT $LIM9.AddDays(-30)), (ConvertTo-FT $LIM9.AddDays(-40)))
    $b = Get-DecT (Get-LocT $T0.AddDays(-10)) $adf
    ($lf.Estado -eq 'Futuro') -and (Test-DecT $a 'Nenhuma' 'NaoSeAplica' 'Indeterminado' 'local futuro') -and ($a.Regras.AD9Meses.Codigo -eq 'LOCAL_DATA_FUTURA') -and
    ($adf.Codigo -eq 'AD_DATA_INVALIDA') -and (Test-DecT $b 'Nenhuma' 'NaoSeAplica' 'Indeterminado' 'AD futuro') }
Test-Caso -Id 'A10.9' -Tipo Regressao 'Proteções valem em QUALQUER regra: administrador, sessão, perfil carregado e conta privilegiada no AD => Bloqueado; privilégio AD (tokenGroups) ou sessões indeterminados => Indeterminado; nenhuma ação permitida' {
    if (-not $Script:Tem10) { return $false }
    $cen = [ordered]@{ L365 = @((Get-LocT $T0.AddDays(-400)), $ADREC); AD9 = @((Get-LocT $T0.AddDays(-10)), $ADINAT); L180 = @((Get-LocT $T0.AddDays(-200)), $ADREC) }
    $def = @('[ADMIN] membro do grupo Administradores', '[SESSAO] sessão ativa/desconectada (Ativa)', '[CARREGADO] perfil carregado (em uso)', '[AD_PRIVILEGIADA] conta administrativa/protegida no AD: Domain Admins (tokenGroups)')
    $ind = @('[AD_PRIVILEGIO_INDET] privilégio da conta no AD não verificado: tokenGroups ilegível', '[SESSAO_INDET] inventário de sessões incompleto')
    $ok = $true
    foreach ($c in $cen.Keys) {
        foreach ($p in $def) { $d = Get-DecT $cen[$c][0] $cen[$c][1] -Prot @($p); if ($d.Estado -ne 'Bloqueado' -or @($d.AcoesPermitidas).Count -or $d.Candidato) { $ok = $false; Write-Host ("      {0} {1}: {2}" -f $c, $p.Substring(0, 12), $d.Estado) -ForegroundColor Yellow } }
        foreach ($p in $ind) { $d = Get-DecT $cen[$c][0] $cen[$c][1] -Prot @($p); if ($d.Estado -ne 'Indeterminado' -or @($d.AcoesPermitidas).Count) { $ok = $false; Write-Host ("      {0} {1}: {2}" -f $c, $p.Substring(0, 12), $d.Estado) -ForegroundColor Yellow } }
    }
    $ok }
Test-Caso -Id 'A10.10' -Tipo Reproducao 'Conta local SEM perfil: só Local365 (365 d + 1 s => remove a CONTA, sem backup); 200 d => preservada; LastLogon zero/sentinela => nunca removível' {
    if (-not $Script:Tem10) { return $false }
    $uso = { param($d) Get-AvaliacaoUsoLocal -Uso ([pscustomobject]@{ TemFonteConfiavel = ($null -ne $d); DataConservadora = $d; FonteConfiavel = 'Conta local (LastLogon do SAM)' }) -AgoraUtc $T0 }
    $a = Get-DecT (& $uso $T0.AddDays(-365).AddSeconds(-1)) -Tipo 'Local' -SemPerfil $true
    $b = Get-DecT (& $uso $T0.AddDays(-200)) -Tipo 'Local' -SemPerfil $true
    $c = Get-DecT (& $uso ([datetime]::FromFileTimeUtc(0))) -Tipo 'Local' -SemPerfil $true
    (Test-DecT $a 'Local365' 'Nenhum' 'Autorizado' 'sem perfil 365+1s') -and ((@($a.AcoesPermitidas) -join ',') -eq 'RemoverContaLocal') -and
    (Test-DecT $b 'Nenhuma' 'NaoSeAplica' 'Preservado' 'sem perfil 200') -and (Test-DecT $c 'Nenhuma' 'NaoSeAplica' 'Indeterminado' 'sem perfil zero') }
}

# =============================================================================
if (Test-Grupo 'A11') {
Write-Host ''; Write-Host '=== A11 — TELA PELOS OBJETOS (PROPOSTA HTML, LARGURAS, CONTEXTOS, ASCII, CORES) ===' -ForegroundColor Cyan
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
$Script:Tem11 = (Test-FuncaoExiste 'ConvertTo-TextoAsciiTela') -and (Test-FuncaoExiste 'Test-TelaAscii')
$Script:FxT = [ordered]@{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxT[$f.Nome] = $f }
function Get-TelaT { param([string]$Nome, [int]$L, [int]$A, [scriptblock]$Ajuste = $null)
    Reset-Cenario
    Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]
    if ($Ajuste) { & $Ajuste }
    Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu (Get-ModeloMenuAtual) -Largura $L -Altura $A -Politicas (Get-ModeloPoliticasAtual) }
function Test-UteisT { param($Linhas, [string[]]$Padroes)   # alguma linha cujos segmentos ÚTEIS casam os padrões, na ordem (subsequência)
    foreach ($l in @($Linhas)) { $u = @(Get-TextosSegmentosUteis $l); $k = 0; foreach ($x in $u) { if ($k -lt $Padroes.Count -and $x -cmatch $Padroes[$k]) { $k++ } }; if ($k -eq $Padroes.Count) { return $true } }
    return $false }
function Test-Opcoes014T { param($Linhas) $op = @(Get-OpcoesMenuTela -Linhas $Linhas); foreach ($n in 0..14) { if (@($op | Where-Object Numero -eq $n).Count -lt 1) { return $false } }; return $true }
$Script:NomeLogT = [IO.Path]::GetFileName($Script:FixturaLog)
Test-Caso -Id 'A11.1' -Tipo Reproducao 'Proposta HTML (80/100/120; 7.3.1: estilo do painel de referência): "PC: PC · Windows 11 · IP · privilégio", "Domínio da máquina:" (DNS) e "Autoridade da sessão:", "Segurança do dispositivo" + "Consulta às … · válida até …", regras regra|backup|nota, rodapé da opção 7 e opções 0–14 (7.3.4+: Local >180 dias SEM BACKUP)' {
    $ok = $true
    foreach ($w in 80, 100, 120) {
        # 7.3.1 — a tela COMPLETA do novo estilo (moldura, seções e linhas em branco) pede ~57 linhas em 80 colunas: com 40 o rodapé do
        # log sai primeiro (regra da rc4); o conteúdo da proposta é conferido na altura em que tudo cabe
        $ls = @((Get-TelaT 'ExecucaoOutraConta' $w 60).Linhas)
        $r = [ordered]@{
            # 7.3.1 — estilo do painel de referência: "PC: <computador> · Windows 11 · IP · privilégio", logo abaixo da moldura
            linha2    = (Test-UteisT $ls @('^PC:$', '^PC-EXEMPLO$', '^·$', '^Windows 11$', '^·$', '^IP ', '^·$', '^Administrador$'))
            # em 80 colunas a linha de contexto não cabe com os rótulos longos: rótulos CURTOS (regra da rc6), valor inteiro
            dominio   = $(if ($w -eq 80) { Test-CampoTela $ls 'Máquina:' 'empresa.exemplo' } else { Test-CampoTela $ls 'Domínio da máquina:' 'empresa.exemplo' })
            conta     = $(if ($w -eq 80) { Test-CampoTela $ls 'Autoridade:' 'EMPRESA' } else { Test-CampoTela $ls 'Autoridade da sessão:' 'EMPRESA' })   # 7.10 (F6) — antes "Sessão:"/"Conta da sessão:"
            # 7.3.1 — título de seção "--- SEGURANÇA DO DISPOSITIVO ---"; em 80 colunas a consulta vem na linha de baixo (nada cortado)
            seguranca = $(if ($w -eq 80 -and -not $Script:Desde735) { $iS = Get-IndiceLinhaTela -Linhas $ls -Texto $Script:TituloSegT; ($iS -ge 0) -and (Test-UteisT @(, $ls[$iS + 1]) @('^Consulta às \d\d:\d\d · há \d+ min · válida até \d\d:\d\d( · somente leitura)?$')) }
                          else { Test-UteisT $ls @(('^' + [regex]::Escape($Script:TituloSegT) + '$'), '^Consulta às \d\d:\d\d · há \d+ min · válida até \d\d:\d\d( · somente leitura)?$') })
            # 7.9 — linhas do painel: a seleção sem backup tem linha própria e AD >9 meses + Local >365 dias (fora do menu) dividem a linha "só por CLI/RMM"
            l365      = (Test-UteisT $ls @('^AD >9m/Local >365$', '^SEM BACKUP$', '^só por CLI/RMM$'))
            ad9       = (Test-UteisT $ls @('^Seleção 364/270d$', '^SEM BACKUP$', '^270 dias exige fora do AD$'))
            # 7.3.4 — Local >180 dias SEM backup (decisão do usuário): a nota passa a ser "uso local comprovado"
            l180      = $(if ($Script:Desde734) { Test-UteisT $ls @('^Local >180 dias$', '^SEM BACKUP$', '^uso local comprovado$') } else { Test-UteisT $ls @('^Local >180 dias$', '^Backup obrigatório$', '^Backup precisa ser verificado$') })
            rodape    = (Test-TextoEmPedacos -Linhas $ls -Texto ($(if(Test-FuncaoExiste 'Get-PlanosUnicosRelatorio'){'Evidências: opção 7 · Log: '}else{'Diagnóstico e evidências completos: opção 7 · Log: '}) + $Script:NomeLogT))
            opcoes    = (Test-Opcoes014T $ls)
        }
        $falhas = @($r.Keys | Where-Object { -not $r[$_] })
        if ($falhas.Count) { $ok = $false; Write-Host ("      {0}: {1}" -f $w, ($falhas -join ', ')) -ForegroundColor Yellow }
    }
    $ok }
Test-Caso -Id 'A11.2' -Tipo Regressao 'Larguras e paginação: todas as fixturas × 40/60/80/100/120 × alturas 16/20/24/40 — nenhuma linha passa da largura (exceto o nome do log em linha própria), opções 0–14 sempre; sem caber, páginas dentro da altura' {
    $ok = $true; $falhas = @()
    foreach ($n in $Script:FxT.Keys) { foreach ($w in 40, 60, 80, 100, 120) { foreach ($h in 16, 20, 24, 40) {
        $t = Get-TelaT $n $w $h; $ls = @($t.Linhas)
        $larga = @($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) -and -not ((@(Get-TextosSegmentosUteis $_) -join '') -ceq $Script:NomeLogT) })
        $pagOk = $true
        # cada página é a LISTA das suas linhas (+1 da linha do prompt)
        if ($t.Excede) { $pags = @($t.Paginas); $pagOk = ($pags.Count -ge 2) -and (@($pags | Where-Object { ($_.Count + 1) -gt $h }).Count -eq 0) }
        if ($larga.Count -or -not (Test-Opcoes014T $ls) -or -not $pagOk) { $ok = $false; $falhas += ('{0} {1}x{2}{3}' -f $n, $w, $h, $(if ($larga.Count) { ' larga' } elseif (-not $pagOk) { ' páginas' } else { ' opções' })) }
    } } }
    if ($falhas) { Write-Host ('      {0}' -f (($falhas | Select-Object -First 6) -join ' | ')) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'A11.3' -Tipo Regressao 'Nomes LONGOS (domínio DNS de 70 caracteres, computador longo, contas de 40+): nada cortado (pedaços dos segmentos) e nada passa da largura em 80/100/120' {
    $dns = 'corp.subdominio-muito-longo-da-organizacao.regiao-sul-sudeste.exemplo'
    $aj = { $Script:Ambiente | Add-Member -NotePropertyName DominioDNS -NotePropertyValue 'corp.subdominio-muito-longo-da-organizacao.regiao-sul-sudeste.exemplo' -Force
            $Script:Ambiente | Add-Member -NotePropertyName PartOfDomain -NotePropertyValue $true -Force; $Script:Ambiente.Computador = 'PC-ESTACAO-FINANCEIRO-0001' }
    $ok = $true
    foreach ($w in 80, 100, 120) {
        $ls = @((Get-TelaT 'IdentidadeLonga' $w 60 -Ajuste $aj).Linhas)
        $r = @((Test-TextoEmPedacos -Linhas $ls -Texto $dns), (Test-TextoEmPedacos -Linhas $ls -Texto 'CONTOSO-CORPORATE-EMEA\maria.conceição.albuquerque.silva'),
               (Test-TextoEmPedacos -Linhas $ls -Texto 'CONTOSO-CORPORATE-EMEA\suporte.nível3.estações.regionais'), (Test-TextoEmPedacos -Linhas $ls -Texto 'PC-ESTACAO-FINANCEIRO-0001'),
               (@($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) }).Count -eq 0))
        if ($r -contains $false) { $ok = $false; Write-Host ("      {0}: {1}" -f $w, ($r -join ',')) -ForegroundColor Yellow }
    }
    $ok }
Test-Caso -Id 'A11.4' -Tipo Regressao 'Contextos: sessão 0 (SYSTEM), falha do WTS, Entra ID, híbrido, grupo de trabalho e ingresso não verificado — rótulos da proposta, valores sem dedução; sem elevação (UAC) => "Sem elevação" e [ADM]' {
    if (-not (Test-FuncaoExiste 'Get-ModeloContextoIdentidade')) { return $false }
    Reset-Cenario; $null = Set-EstadoFixtura -Fixtura $Script:FxT['TodosConformes']
    $amb = { param([hashtable]$H) $a = $Script:Ambiente.PSObject.Copy(); foreach ($k in $H.Keys) { $a | Add-Member -NotePropertyName $k -NotePropertyValue $H[$k] -Force }; $a }
    $ctx = { param($Id, $Amb) $m = @(Get-ModeloContextoIdentidade -Identidade $Id -Ambiente $Amb); @{ Maq = @($m | Where-Object Chave -eq 'Computador')[0]; Aut = @($m | Where-Object Chave -eq 'Autoridade')[0] } }
    $s0 = & $ctx (New-FixturaIdentidade -SessionId 0 -ContaExecucao 'NT AUTHORITY\SYSTEM') $Script:Ambiente
    $wts = & $ctx (New-FixturaIdentidade -ErroWts 'WTSQuerySessionInformation: erro 5') $Script:Ambiente
    $entra = & $ctx (New-FixturaIdentidade -Dominio 'AzureAD' -Usuario 'MariaSilva' -ContaExecucao 'AzureAD\MariaSilva') (& $amb @{ PartOfDomain = $false; EntraJoined = $true })
    $hib = & $ctx (New-FixturaIdentidade -Dominio 'EMPRESA' -Usuario 'maria' -ContaExecucao 'EMPRESA\maria') (& $amb @{ PartOfDomain = $true; EntraJoined = $true; DominioDNS = 'empresa.exemplo' })
    $wg = & $ctx (New-FixturaIdentidade) $Script:Ambiente
    $nv = & $ctx (New-FixturaIdentidade) (& $amb @{ IngressoVerificado = $false; PartOfDomain = $null; EntraJoined = $null })
    $uac = @((Get-TelaT 'AcessoNegado' 100 40).Linhas)
    $r = [ordered]@{
        rotulos = (@($s0, $wts, $entra, $hib, $wg, $nv | Where-Object { $_.Maq.Rotulo -cne 'Domínio da máquina:' -or $_.Aut.Rotulo -cne 'Autoridade da sessão:' }).Count -eq 0)
        sessao0 = ($s0.Aut.Valor -ceq 'sem sessão interativa'); wts = ($wts.Aut.Valor -ceq 'Não identificado')
        entra = ($entra.Maq.Valor -ceq 'Microsoft Entra ID') -and ($entra.Aut.Valor -ceq 'AzureAD (Microsoft Entra ID)')
        hibrido = ($hib.Maq.Valor -ceq 'empresa.exemplo + Microsoft Entra ID (híbrido)'); grupo = ($wg.Maq.Valor -ceq 'grupo de trabalho WORKGROUP')
        naoVerif = ($nv.Maq.Valor -ceq 'ingresso não verificado')
        uac = (Test-UteisT $uac @('^PC:$', '^PC-EXEMPLO$', '^·$', '^Windows 11$', '^·$', '^Sem elevação$')) -and (@(Find-SegmentoTela -Linhas $uac -Padrao '\[ADM\]').Count -ge 1)   # 7.3.1 — linha de campos do novo estilo
    }
    $falhas = @($r.Keys | Where-Object { -not $r[$_] })
    if ($falhas.Count) { Write-Host ("      {0} | entra='{1}'/'{2}' hib='{3}'" -f ($falhas -join ', '), $entra.Maq.Valor, $entra.Aut.Valor, $hib.Maq.Valor) -ForegroundColor Yellow }
    $falhas.Count -eq 0 }
Test-Caso -Id 'A11.5' -Tipo Regressao 'Estados do painel com texto próprio: recente (com validade), ANTIGA (validade vencida), não consultada, falha com dados anteriores e INCOMPLETA; sem consulta nunca há [OK]' {
    $st = { param($n, [scriptblock]$Aj = $null) Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:FxT[$n]; if ($Aj) { & $Aj }; Get-ModeloPainelAtual }
    $rec = & $st 'TodosConformes'; $ant = & $st 'CacheAntigo'; $aus = & $st 'CacheAusente'; $fal = & $st 'FalhaAtualizacao'
    $inc = & $st 'TodosConformes' { $s = $Script:Estado.Seguranca.PSObject.Copy(); $s.Completo = $false; $Script:Estado.Seguranca = $s }
    $r = [ordered]@{
        recente = ($rec.Estado -eq 'Recente') -and ($rec.Status -cmatch '^Consulta às \d\d:\d\d · há 3 min · válida até \d\d:\d\d · somente leitura$')
        antiga = ($ant.Estado -eq 'Antiga') -and ($ant.Status -cmatch '^Consulta ANTIGA: .*validade de \d+ min vencida')
        ausente = ($aus.Estado -eq 'NaoConsultado') -and (@(@($aus.Itens) | Where-Object { $_.Marcador -eq '[OK]' }).Count -eq 0)
        falha = ($fal.Estado -eq 'FalhaAtualizacao') -and ($fal.Status -cmatch 'FALHOU — dados de')
        incompleta = ($inc.Estado -eq 'Incompleta') -and ($inc.Status -cmatch '^Consulta às \d\d:\d\d · .* · válida até \d\d:\d\d · INCOMPLETA$')
    }
    $falhas = @($r.Keys | Where-Object { -not $r[$_] })
    if ($falhas.Count) { Write-Host ("      {0} | rec='{1}' inc='{2}'" -f ($falhas -join ', '), $rec.Status, $inc.Status) -ForegroundColor Yellow }
    $falhas.Count -eq 0 }
Test-Caso -Id 'A11.6' -Tipo Reproducao 'Fallback ASCII: MW_TELA_ASCII=1 ou TelaAscii=true liga; cada símbolo vira UM caractere ASCII (mesma largura por segmento), letras acentuadas ficam; a tela escrita não tem caractere fora do Latin-1' {
    if (-not $Script:Tem11) { return $false }
    $envAnt = $env:MW_TELA_ASCII
    try {
        Reset-Cenario; $env:MW_TELA_ASCII = '1'; $porEnv = Test-TelaAscii
        $env:MW_TELA_ASCII = $null; $Script:Config.TelaAscii = $true; $porCfg = Test-TelaAscii
    } finally { $env:MW_TELA_ASCII = $envAnt }
    $ok = $porEnv -and $porCfg
    # cada símbolo do mapa vira EXATAMENTE um caractere ASCII (senão a linha muda de largura depois do layout)
    foreach ($k in @($Script:MapaAsciiTela.Keys)) { $v = ConvertTo-TextoAsciiTela ([string]$k); if ($v.Length -ne 1 -or [int][char]$v[0] -gt 0x7E) { $ok = $false; Write-Host ("      mapa: U+{0:X4} -> '{1}'" -f [int][char]$k, $v) -ForegroundColor Yellow } }
    $simbolos = @([char]0x2500, [char]0x00B7, [char]0x2022, [char]0x2014, [char]0x2013, [char]0x2026, [char]0x2192, [char]0x2265, [char]0x2264, [char]0x00A0)
    foreach ($n in 'TodosConformes', 'ExecucaoOutraConta', 'IdentidadeLonga', 'AcessoNegado') { foreach ($w in 80, 120) {
        foreach ($l in @((Get-TelaT $n $w 40).Linhas)) { foreach ($s in @(Get-SegmentosLinha $l)) {
            $orig = [string]$s.T; $a = ConvertTo-TextoAsciiTela $orig
            if ($a.Length -ne $orig.Length -or $a.IndexOfAny([char[]]$simbolos) -ge 0 -or @($a.ToCharArray() | Where-Object { [int]$_ -gt 0xFF }).Count) { $ok = $false; Write-Host ("      {0} {1}: '{2}' -> '{3}'" -f $n, $w, $orig, $a) -ForegroundColor Yellow; break }
        } }
    } }
    $Script:Estado.TelaAscii = $true
    try { $reg = @(Get-RegistrosConsole -ManterSilencioso { Write-LinhasTela -Linhas (Get-TelaT 'ExecucaoOutraConta' 100 40).Linhas }) } finally { $Script:Estado.TelaAscii = $false }
    $txt = ($reg | ForEach-Object { $_.Texto }) -join ''
    $ok -and ($txt.Length -gt 0) -and (@($txt.ToCharArray() | Where-Object { [int]$_ -gt 0xFF }).Count -eq 0) -and ($txt.Contains('Consulta às')) -and ($txt.Contains('Domínio da máquina:')) -and ($txt.Contains(' | há ')) }
Test-Caso -Id 'A11.7' -Tipo Regressao 'NO_COLOR e paleta EFETIVA: com NO_COLOR a tela inteira sai na cor do tema; nos modos Claro e Escuro toda cor USADA pela tela da 7.8 tem >= 4,5:1 nas paletas do modo (ou vira a cor do tema)' {
    if (-not (Test-FuncaoExiste 'Get-MapaCores')) { return $false }
    $usadas = @(@(foreach ($n in $Script:FxT.Keys) { foreach ($l in @((Get-TelaT $n 120 40).Linhas)) { foreach ($s in @(Get-SegmentosLinha $l)) { if ($s.C -and $s.C -ne 'Padrao') { "$($s.C)" } } } }) | Select-Object -Unique)
    $ok = ($usadas.Count -ge 3)
    foreach ($modo in 'Claro', 'Escuro') {
        $m = Get-MapaCores -Modo $modo
        foreach ($k in @($Script:PaletasConhecidas.Keys)) {
            $p = $Script:PaletasConhecidas[$k]; if ($p.Tipo -ne $modo) { continue }
            $cores = $p.Cores; if (-not $cores) { $cores = $(if ($k -like 'Tango*') { $Script:PaletasConhecidas['TangoDark'].Cores } else { $Script:PaletasConhecidas['Campbell'].Cores }) }
            foreach ($c in $usadas) { $v = if ($m.Mapa.Contains($c)) { $m.Mapa[$c] } else { 'Padrao' }; if ($v -eq 'Padrao') { continue }
                $raz = Get-RazaoContraste -Rgb1 $cores[$v] -Rgb2 $p.Fundo
                if ($raz -lt 4.5) { $ok = $false; Write-Host ("      {0}/{1}: {2}->{3} = {4:N2}" -f $modo, $k, $c, $v, $raz) -ForegroundColor Yellow } }
        }
    }
    $noColor = $env:NO_COLOR
    try {
        # Get-TelaT reinicia o cenário (e os mocks): primeiro as linhas, depois o fundo simulado
        $linhasT = @((Get-TelaT 'FalhaAtualizacao' 100 40).Linhas)
        Set-Mock 'Get-FundoConsole' { 'Black' }
        $padrao = @(Get-RegistrosConsole -ManterSilencioso { Microsoft.PowerShell.Utility\Write-Host 'p' })[0].Cor
        $Script:Estado.TemaCores = Get-MapaCores -Modo 'Escuro'; $env:NO_COLOR = '1'
        $reg = @(Get-RegistrosConsole -ManterSilencioso { Write-LinhasTela -Linhas $linhasT })
    } finally { $env:NO_COLOR = $noColor; $Script:Estado.TemaCores = $null }
    $ok -and ($reg.Count -gt 20) -and (@($reg | Where-Object { $_.Texto -and $_.Cor -ne $padrao }).Count -eq 0) }
Test-Caso -Id 'A11.8' -Tipo Contrato 'Inspeção REAL do console (conhost e Windows Terminal, claro e escuro, NO_COLOR, ASCII) NÃO TESTADA aqui: roteiro manual da 7.8 presente em TESTES-MANUAIS.md, com cada item marcado NÃO TESTADO' {
    $arq = Join-Path $raizTestes 'TESTES-MANUAIS.md'
    if (-not [IO.File]::Exists($arq)) { return $false }
    $t = [IO.File]::ReadAllText($arq)
    $i = $t.IndexOf('7.8.0', [StringComparison]::Ordinal); if ($i -lt 0) { return $false }
    $sec = $t.Substring($i)
    ($sec -match 'conhost') -and ($sec -match 'Windows Terminal') -and ($sec -match '(?i)claro') -and ($sec -match '(?i)escuro') -and ($sec -match 'NO_COLOR') -and ($sec -match 'MW_TELA_ASCII') -and
    ($sec -match '(?i)impress') -and ([regex]::Matches($sec, 'NÃO TESTADO').Count -ge 5) }
}

# =============================================================================
if (Test-Grupo 'A12') {
Write-Host ''; Write-Host '=== A12 — RELATÓRIO FINAL: SNAPSHOT ÚNICO, CONSOLE = JSON = HTML ===' -ForegroundColor Cyan
$Script:Tem12 = (Test-FuncaoExiste 'Close-SnapshotExecucao') -and (Test-FuncaoExiste 'ConvertTo-RelatorioHtml') -and (Test-FuncaoExiste 'Write-HtmlReport')
$Script:HostilT = '<script>alert(1)</script> "aspas" ''apos'' & </script><img src=x onerror=alert(2)>'
$Script:ContaHostilT = 'conta.secreta' + $Script:HostilT
function Set-RelatorioT { param([int]$Ops = 0, [int]$Alvos = 2, [int]$Erros = 1)
    Reset-Cenario; $null = New-LogPastaT
    $Script:Config.GerarRelatorioJson = $true; $Script:Config.GerarRelatorioHtml = $true
    $Script:Estado.ModoEfetivo = 'Interativo'
    $Script:Estado['InicioSeg'] = (Get-SegundosMonotonicos) - 125
    Set-StatusModulo -Nome 'Limpeza de temporários' -Status 'CONCLUÍDO' -ItensProcessados 3 -BytesLiberados 3072 -DuracaoSegundos 4.2 -Resultado ('pasta ' + $Script:HostilT)
    Set-StatusModulo -Nome 'Certificados UEFI' -Status 'PENDENTE REINICIALIZAÇÃO' -Motivo 'aguardando reinício' -DuracaoSegundos 1
    $Script:Stats.ArquivosRemovidos = 3; $Script:Stats.EspacoLiberado = 3072
    $Script:StatsSimulados.ArquivosRemovidos = 7; $Script:StatsSimulados.EspacoLiberado = 9999
    $null = Add-OperacaoRegistro -Tipo 'Limpeza' -Rotulo ('temp ' + $Script:HostilT) -Modulo 'Limpeza' -Itens 3 -Bytes 3072 -Natureza 'Real' -Resultado 'ok'
    $null = Add-OperacaoRegistro -Tipo 'Limpeza' -Rotulo 'simulada' -Modulo 'Limpeza' -Itens 7 -Bytes 9999 -Natureza 'Simulada' -Resultado 'simulado'
    for ($k = 0; $k -lt $Ops; $k++) { $null = Add-OperacaoRegistro -Tipo 'Leitura' -Rotulo "lote $k" -Modulo 'Teste' -Itens 1 -Natureza 'Leitura' -Resultado 'ok' }
    $itens = @(
        [pscustomobject]@{ Nome = $Script:ContaHostilT; SID = $SID_A; Tipo = 'Domínio'; SemPerfil = $false; Caminho = ('C:\Users\' + $Script:ContaHostilT); Regra = 'AD9Meses'; RegraRotulo = 'AD >9 meses'; Estado = 'Autorizado'; Backup = 'Nenhum'
                           Acao = 'Removido'; BackupResultado = $null; EstadoAD = 'Inativo'; UltimoUsoLocalUtc = $null; UltimoLogonADUtc = $LIM9.AddDays(-30).ToString('o'); PosCondicao = [pscustomobject]@{ Completa = $true }; Motivos = @('motivo ' + $Script:HostilT) }
        [pscustomobject]@{ Nome = 'b'; SID = $SID_B; Tipo = 'Domínio'; SemPerfil = $false; Caminho = 'C:\Users\b'; Regra = 'Nenhuma'; RegraRotulo = 'nenhuma'; Estado = 'Indeterminado'; Backup = 'NaoSeAplica'
                           Acao = 'nenhuma'; BackupResultado = $null; EstadoAD = 'Falha'; UltimoUsoLocalUtc = $null; UltimoLogonADUtc = $null; PosCondicao = $null; Motivos = @('[AD_INDET] sem resposta') }
    )
    for ($k = 2; $k -lt $Alvos; $k++) { $itens += [pscustomobject]@{ Nome = "alvo$k"; SID = ('{0}-{1}' -f $DOM, (5000 + $k)); Tipo = 'Domínio'; SemPerfil = $false; Caminho = "C:\Users\alvo$k"; Regra = 'Nenhuma'; RegraRotulo = 'nenhuma'; Estado = 'Preservado'; Backup = 'NaoSeAplica'; Acao = 'nenhuma'; BackupResultado = $null; EstadoAD = 'Ativo'; UltimoUsoLocalUtc = $null; UltimoLogonADUtc = $null; PosCondicao = $null; Motivos = @() } }
    $plano = [pscustomobject]@{ Escopo = 'Todas'; Origem = 'Menu'; Modo = 'Execucao'; StatusConsultaAD = 'Completa'; ADConsultado = $true; InicioParedeUtc = $T0.ToString('o'); Itens = $itens; Contadores = $null }
    Add-PlanoHistorico -Plano $plano
    $Script:Mensagens.Erros = @(for ($k = 0; $k -lt $Erros; $k++) { "erro $k com $($Script:HostilT)" }); $Script:Mensagens.Avisos = @('aviso & <b>negrito</b>')
    Add-BackupEvidencia -Evidencia ([pscustomobject]@{ Conta = $Script:ContaHostilT; Destino = 'D:\bkp\x'; Arquivos = 12; Manifesto = 'D:\bkp\x.manifesto.json'; HashManifesto = ('AB' * 32); Limites = @('ACLs não copiadas'); Verificacao = 'manifestos conferidos' })
}
function Invoke-RelatorioFinalT {
    $Script:CodigoT = $null
    $reg = @(Get-RegistrosConsole -ManterSilencioso { $Script:CodigoT = Write-FinalReport })
    $pasta = Split-Path $Script:Estado.LogFile -Parent
    $arqJ = Join-Path $pasta ('Manutencao_Windows_{0}.json' -f $Script:Estado.RunId); $arqH = Join-Path $pasta ('Manutencao_Windows_{0}.html' -f $Script:Estado.RunId)
    [pscustomobject]@{ Console = $reg; Texto = (($reg | ForEach-Object { $_.Texto }) -join "`n"); Codigo = $Script:CodigoT
                       Json = $(if ([IO.File]::Exists($arqJ)) { [IO.File]::ReadAllText($arqJ) | ConvertFrom-Json } else { $null }); ArqJson = $arqJ
                       Html = $(if ([IO.File]::Exists($arqH)) { [IO.File]::ReadAllText($arqH) } else { $null }); ArqHtml = $arqH; Pasta = $pasta } }
function Get-LinhaConsoleT { param($R, [string]$Rotulo) $x = @(Find-RegistroConsole -Registros $R.Console -Padrao ('^\s*' + [regex]::Escape($Rotulo) + ' \.+: ')); if ($x.Count) { ($x[0].Texto -replace ('^\s*' + [regex]::Escape($Rotulo) + ' \.+:\s*'), '').Trim() } else { $null } }
Test-Caso -Id 'A12.1' -Tipo Reproducao 'MESMA base nos três formatos: status, código, RunId, duração, reinício pendente e realizado×simulado iguais no console, no JSON e no HTML; snapshot fechado UMA vez (mesmo objeto)' {
    if (-not $Script:Tem12) { return $false }
    Set-RelatorioT; $r = Invoke-RelatorioFinalT; $j = $r.Json; $h = $r.Html; $snap = $Script:Estado.Fechamento
    if (-not $j -or -not $h -or -not $snap) { Write-Host ('      json={0} html={1} snap={2}' -f [bool]$j, [bool]$h, [bool]$snap) -ForegroundColor Yellow; return $false }
    $res = [ordered]@{
        # 7.9 — R3: cada leitura do snapshot fechado é uma CÓPIA destacada (nunca o mesmo objeto); fechado UMA vez = o segundo
        # Close-SnapshotExecucao não refaz nada (mesmo texto canônico e mesmo SHA-256 do fechamento)
        fechado = ($snap.Fechado -eq $true) -and ($(($sha0 = $Script:Estado.FechamentoSha256); $c2 = Close-SnapshotExecucao; ((ConvertTo-TextoCanonicoSnapshot -Snapshot $c2) -ceq $Script:Estado.FechamentoCanonico) -and ($Script:Estado.FechamentoSha256 -ceq $sha0) -and (-not [object]::ReferenceEquals($c2, $snap))))
        status = ($j.Status -ceq $snap.Resultado.Status) -and ((Get-LinhaConsoleT $r 'Resultado') -ceq ('{0} {1}' -f (Get-RotuloStatusRelatorio $j.Status).Marcador, $j.Status)) -and $h.Contains(('{0} {1}</span>' -f (ConvertTo-TextoHtml (Get-RotuloStatusRelatorio $j.Status).Marcador), $j.Status))
        codigo = ([int]$j.ExitCode -eq [int]$r.Codigo) -and ((Get-LinhaConsoleT $r 'Código de saída') -ceq "$($j.ExitCode)") -and $h.Contains(('Código de saída: {0}<' -f $j.ExitCode))
        duracao = ("$($j.Duration)" -match '^00:02:0\d$') -and ((Get-LinhaConsoleT $r 'Duração') -ceq "$($j.Duration)") -and $h.Contains($(if(Test-FuncaoExiste 'Get-PlanosUnicosRelatorio'){("Duração: {0} ({1} s, relógio monotônico)" -f $j.Duration, $j.DuracaoSegundos)}else{("{0} · {1} s" -f $j.Duration, $j.DuracaoSegundos)}))
        runId = ((Get-LinhaConsoleT $r 'RunId') -ceq $j.RunId) -and $h.Contains($j.RunId)
        reinicio = ($j.Resultado.ReinicioPendente -eq $true) -and ((Get-LinhaConsoleT $r 'Reinício pendente') -match '^SIM — Certificados UEFI$') -and $h.Contains('Reinício pendente: SIM — Certificados UEFI')
        realSim = ($j.MetricasSessao.Realizado.ArquivosRemovidos -eq 3) -and ($j.MetricasSessao.Simulado.ArquivosRemovidos -eq 7) -and ($j.Metricas.ArquivosRemovidos -eq 3) -and ($j.MetricasSimuladas.ArquivosRemovidos -eq 7) -and
                  (@(Find-RegistroConsole -Registros $r.Console -Padrao '^\s*Arquivos removidos \.+:\s+3\s+7\s*$').Count -eq 1) -and ($h -match '<td>Arquivos removidos</td><td class="num">3</td><td class="num">7</td>')
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'A12.2' -Tipo Reproducao 'Serializar NÃO consulta de novo: fechar o snapshot e publicar JSON/HTML/console faz ZERO chamadas a coletores (CIM, perfis, AD, sessões, navegadores, diagnóstico)' {
    if (-not $Script:Tem12) { return $false }
    Set-RelatorioT
    foreach ($fn in 'Get-CimInstance', 'Get-AvaliacaoPerfis', 'Get-EvidenciaAtividadeAD', 'Get-PrivilegioContaAD', 'Update-SessoesAmbiente', 'Update-IdentidadeSessao', 'Get-NavegadoresInstalados', 'Start-SystemDiagnostics', 'Get-SystemInformation', 'Get-ProcessosPorSid') {
        if (Get-Command -Name $fn -ErrorAction SilentlyContinue) { Set-Mock $fn ([scriptblock]::Create("Add-Chamada 'Coleta:$fn'")) }
    }
    $r = Invoke-RelatorioFinalT
    $n = Get-Chamadas 'Coleta:*'
    if ($n) { Write-Host ('      chamadas: {0}' -f (($Script:Chamadas | Where-Object { $_ -like 'Coleta:*' }) -join ', ')) -ForegroundColor Yellow }
    ($n -eq 0) -and [bool]$r.Json -and [bool]$r.Html }
Test-Caso -Id 'A12.3' -Tipo Reproducao 'Documento GRANDE sem corte silencioso: 1.500 operações, 600 alvos e 300 erros => TODOS no HTML e no JSON (contagem exata); o console resume e DIZ onde está o resto' {
    if (-not $Script:Tem12) { return $false }
    Set-RelatorioT -Ops 1500 -Alvos 600 -Erros 300; $r = Invoke-RelatorioFinalT; $j = $r.Json; $h = $r.Html
    if (-not $j -or -not $h) { return $false }
    $nOps = $Script:RegistroOperacoes.Count
    $res = [ordered]@{
        jsonOps = (@($j.Operacoes).Count -eq $nOps) -and ($nOps -ge 1502); jsonAlvos = (@($j.HistoricoPoliticas[0].Itens).Count -eq 600); jsonErros = (@($j.Erros).Count -eq 300)
        htmlOps = ([regex]::Matches([regex]::Match($h, '(?s)Histórico das etapas</h2>.*?</table>').Value, '<tr><td class="mono">TESTE0000780-OP\d+</td>').Count -eq $nOps); htmlAlvos = ([regex]::Matches($h, '<tr data-grupo="').Count -eq 600)
        htmlErros = ([regex]::Matches($h, '<strong class="bad">\[ERRO\]</strong>').Count -eq 300); fimHtml = $h.TrimEnd().EndsWith('</html>')
        console = (@(Find-RegistroConsole -Registros $r.Console -Padrao '^\s*Erros: 300 · Avisos: 1 \(primeiros abaixo; todos no log\)').Count -eq 1) -and (@(Find-RegistroConsole -Registros $r.Console -Padrao '^\s*\[ERRO\]').Count -eq 5)
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'A12.4' -Tipo Reproducao 'HTML legível offline e impresso: @page A4, detalhes abertos ao imprimir, filtros só com JavaScript (sem JS tudo visível), foco visível, tabelas com cabeçalho; nenhum recurso externo' {
    if (-not $Script:Tem12) { return $false }
    Set-RelatorioT; $r = Invoke-RelatorioFinalT; $h = $r.Html
    if (-not $h) { return $false }
    $res = [ordered]@{
        a4 = ($h -match '@media print\{') -and ($h -match '@page\{size:A4'); imprimeDetalhes = ($h -match "addEventListener\('beforeprint'") -and ($h -match 'tr\[data-grupo\]\{display:table-row!important\}')
        semJs = ($h -match '\.filtros\{display:none') -and ($h -match '\.js \.filtros\{display:flex\}') -and ($h -notmatch '<tr[^>]*\shidden') -and ($h -match '<details>')
        foco = ($h -match ':focus-visible\{outline:3px'); cabecalhos = ([regex]::Matches($h, '<th scope="col"').Count -ge 10); idioma = ($h -match '<html lang="pt-BR">')
        # dentro de TAGS (o texto escapado "&lt;img src=x" é só texto): nenhum src/href, link, @import ou URL
        # Refino 7.3: href somente para fragmento interno existente; nenhum recurso externo.
        offline = (@([regex]::Matches($h,'\bhref="([^"]*)"')|Where-Object{$_.Groups[1].Value -notmatch '^#[A-Za-z0-9_-]+$' -or @([regex]::Matches($h,'\bid="([^"]+)"')|ForEach-Object{$_.Groups[1].Value}) -cnotcontains $_.Groups[1].Value.Substring(1)}).Count -eq 0) -and ($h -notmatch '(?i)<[^>]*\s(src|action|formaction)\s*=') -and ($h -notmatch '(?i)<link\b') -and ($h -notmatch '(?i)@import') -and ($h -notmatch '(?i)(https?:)?//[a-z0-9.-]+\.[a-z]{2,}/')
        estadoTexto = $h.Contains('[OK] SUCESSO')
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'A12.5' -Tipo Reproducao 'ESCAPE: nomes, caminhos, erros e motivos com <script>, aspas, apóstrofo, & e </script> nunca viram marcação; UM único <script>, fixo e autorizado pelo hash SHA-256 da CSP; nenhum atributo on*=' {
    if (-not $Script:Tem12) { return $false }
    Set-RelatorioT; $r = Invoke-RelatorioFinalT; $h = $r.Html
    if (-not $h) { return $false }
    $abre = [regex]::Matches($h, '(?i)<script'); $fecha = [regex]::Matches($h, '(?i)</script')
    $corpo = if ($abre.Count -eq 1 -and $fecha.Count -eq 1) { $h.Substring($abre[0].Index + 8, $fecha[0].Index - $abre[0].Index - 8) } else { '' }
    $sha = [Security.Cryptography.SHA256]::Create(); try { $hash = [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($corpo))) } finally { $sha.Dispose() }
    $res = [ordered]@{
        umScript = ($abre.Count -eq 1) -and ($fecha.Count -eq 1); fixo = ($corpo -ceq ($Script:ScriptRelatorioHtml -replace "`r`n", "`n")) -and ($corpo.IndexOf('conta.secreta') -lt 0)
        csp = $h.Contains(("script-src 'sha256-{0}'" -f $hash)) -and ($h -match "default-src 'none'")
        escapado = $h.Contains('conta.secreta&lt;script&gt;alert(1)&lt;/script&gt; &quot;aspas&quot; &#39;apos&#39; &amp; &lt;/script&gt;&lt;img src=x onerror=alert(2)&gt;')
        semImg = ($h -notmatch '(?i)<img') -and ($h -notmatch '(?i)<b>negrito'); semOn = ($h -notmatch '(?i)<[^>]+\son[a-z]+\s*=') -and ($h -notmatch '(?i)javascript:')
        jsonIntacto = [bool]$r.Json -and ("$($r.Json.HistoricoPoliticas[0].Itens[0].Nome)" -ceq $Script:ContaHostilT)
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'A12.6' -Tipo Reproducao 'Falha do HTML (destino é diretório; erro na geração) preserva JSON e log, é DECLARADA no console e no log, nunca "publicado"; sem .tmp; status e código iguais aos de uma execução sem HTML' {
    if (-not $Script:Tem12) { return $false }
    Set-RelatorioT; $Script:Config.GerarRelatorioHtml = $false; $base = Invoke-RelatorioFinalT
    $ok = $true
    foreach ($modo in 'diretorio', 'geracao') {
        Set-RelatorioT
        $arqH = Join-Path (Split-Path $Script:Estado.LogFile -Parent) ('Manutencao_Windows_{0}.html' -f $Script:Estado.RunId)
        if ($modo -eq 'diretorio') { Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $arqH -Force | Out-Null } else { Set-Mock 'ConvertTo-RelatorioHtml' { throw 'falha simulada na geração' } }
        $r = Invoke-RelatorioFinalT
        $pub = @($Script:Estado.Publicacoes | Where-Object Artefato -eq 'HTML')
        $lin = @(Find-RegistroConsole -Registros $r.Console -Padrao '^\s*Relatório HTML \.+: ')
        $res = [ordered]@{
            json = [bool]$r.Json -and ($r.Json.Status -ceq $base.Json.Status); log = [IO.File]::Exists($Script:Estado.LogFile) -and ([IO.File]::ReadAllText($Script:Estado.LogFile) -match 'EXECUÇÃO ENCERRADA')
            declarado = ($pub.Count -eq 1) -and ($pub[0].Estado -eq 'Falhou') -and ($lin.Count -eq 1) -and ($lin[0].Texto -match 'FALHOU — ') -and ($lin[0].Texto -notmatch 'publicado') -and ((Get-LogJ) -match 'Relatório HTML NÃO publicado')
            semTmp = -not [IO.File]::Exists("$arqH.tmp"); semArquivo = -not [IO.File]::Exists($arqH)
            mesmoStatus = ([int]$r.Codigo -eq [int]$base.Codigo) -and ((Get-LinhaConsoleT $r 'Resultado') -ceq (Get-LinhaConsoleT $base 'Resultado'))
        }
        $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { $ok = $false; Write-Host ('      {0}: {1}' -f $modo, ($f -join ', ')) -ForegroundColor Yellow }
    }
    $ok }
Test-Caso -Id 'A12.7' -Tipo Reproducao 'JSON OBRIGATÓRIO transacional: publicação falha => nenhum JSON nem .tmp; SUCESSO PARCIAL e código de erro parcial IGUAIS no console e no HTML, com o motivo; o HTML não afirma JSON publicado' {
    if (-not $Script:Tem12) { return $false }
    Set-RelatorioT; $Script:Estado.ModoEfetivo = 'Corporativo'; $Script:Config.ExigirRelatorioJsonNoCorporativo = $true
    $arqJ = Join-Path (Split-Path $Script:Estado.LogFile -Parent) ('Manutencao_Windows_{0}.json' -f $Script:Estado.RunId)
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $arqJ -Force | Out-Null
    $r = Invoke-RelatorioFinalT; $h = $r.Html
    $esp = $Script:ExitCode.ErroParcial
    $res = [ordered]@{
        semJson = -not [IO.File]::Exists($arqJ) -and -not [IO.File]::Exists("$arqJ.tmp"); falhou = ($Script:Estado.JsonObrigatorioFalhou -eq $true)
        console = ((Get-LinhaConsoleT $r 'Resultado') -ceq '[ATENÇÃO] SUCESSO PARCIAL') -and ((Get-LinhaConsoleT $r 'Código de saída') -ceq "$esp") -and ([int]$r.Codigo -eq $esp) -and
                  (@(Find-RegistroConsole -Registros $r.Console -Padrao '^\s*Relatório JSON \.+: FALHOU').Count -eq 1)
        html = [bool]$h -and $h.Contains('SUCESSO PARCIAL</span>') -and $h.Contains(('Código de saída: {0}<' -f $esp)) -and $h.Contains('O relatório JSON obrigatório não pôde ser publicado.') -and ($h -notmatch '(?i)json[^<]{0,40}publicado e conferido')
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'A12.8' -Tipo Reproducao 'CANCELADO, FALHA (tarefa pedida) e reinício pendente (tarefa pedida) refletidos IGUAIS no console, no JSON e no HTML — status, código e motivo' {
    if (-not $Script:Tem12) { return $false }
    $ok = $true
    $casos = [ordered]@{
        cancelado = @{ Prep = { $Script:Estado.Cancelado = $true }; Status = 'CANCELADO'; Motivo = 'Execução CANCELADA pelo operador.' }
        falha     = @{ Prep = { $Script:Estado.ModulosSolicitados = @{ 'Hora' = 'Corporativo' }; Set-StatusModulo -Nome 'Hora' -Status 'FALHOU' -Motivo 'w32tm /resync falhou (teste)' }; Status = 'FALHA'; Motivo = 'Hora: FALHOU (pedido explicitamente) — w32tm /resync falhou (teste)' }
        reinicio  = @{ Prep = { $Script:Estado.ModulosSolicitados = @{ 'Reparo' = 'Corporativo' }; Set-StatusModulo -Nome 'Reparo' -Status 'PENDENTE REINICIALIZAÇÃO' -Motivo 'reparo agendado' }; Status = 'SUCESSO PARCIAL'; Motivo = 'Reparo: PENDENTE REINICIALIZAÇÃO (pedido explicitamente) — reparo agendado' }
    }
    foreach ($k in $casos.Keys) {
        Set-RelatorioT; & $casos[$k].Prep
        $r = Invoke-RelatorioFinalT; $j = $r.Json; $h = $r.Html; $st = $casos[$k].Status
        $mk = (Get-RotuloStatusRelatorio $st).Marcador
        $res = [ordered]@{
            json = [bool]$j -and ($j.Status -ceq $st) -and ([int]$j.ExitCode -eq [int]$r.Codigo) -and (@($j.Resultado.Motivos) -contains $casos[$k].Motivo)
            console = ((Get-LinhaConsoleT $r 'Resultado') -ceq "$mk $st") -and ((Get-LinhaConsoleT $r 'Código de saída') -ceq "$($r.Codigo)") -and (@(Find-RegistroConsole -Registros $r.Console -Padrao ('^\s*- ' + [regex]::Escape($casos[$k].Motivo) + '$')).Count -eq 1)
            html = [bool]$h -and $h.Contains(('{0} {1}</span>' -f (ConvertTo-TextoHtml $mk), $st)) -and $h.Contains(('Código de saída: {0}<' -f $r.Codigo)) -and $h.Contains(('<li>{0}</li>' -f (ConvertTo-TextoHtml $casos[$k].Motivo)))
        }
        if ($k -eq 'reinicio') { $res.reinicio = ($j.Resultado.ReinicioPendente -eq $true) -and ((Get-LinhaConsoleT $r 'Reinício pendente') -match '^SIM — .*Reparo') }
        $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { $ok = $false; Write-Host ('      {0}: {1} (status json={2})' -f $k, ($f -join ', '), $j.Status) -ForegroundColor Yellow }
    }
    $ok }
Test-Caso -Id 'A12.9' -Tipo Reproducao 'Distinções: NÃO avaliado × indisponível × bloqueado × preservado × removido confirmado; PERFIL × CONTA LOCAL; tamanho PROCESSADO × espaço livre (não medido) — no console, no JSON e no HTML' {
    if (-not $Script:Tem12) { return $false }
    Reset-Cenario; $null = New-LogPastaT; $Script:Config.GerarRelatorioHtml = $true
    $r0 = Invoke-RelatorioFinalT
    $txt = @{ ind = (Get-TextoResultadoAlvo ([pscustomobject]@{ Acao = 'nenhuma'; Estado = 'Indeterminado' })); blo = (Get-TextoResultadoAlvo ([pscustomobject]@{ Acao = 'nenhuma'; Estado = 'Bloqueado' }))
              pre = (Get-TextoResultadoAlvo ([pscustomobject]@{ Acao = 'nenhuma'; Estado = 'Preservado' })); remOk = (Get-TextoResultadoAlvo ([pscustomobject]@{ Acao = 'Removido'; PosCondicaoCompleta = $true }))
              remNc = (Get-TextoResultadoAlvo ([pscustomobject]@{ Acao = 'Removido'; PosCondicaoCompleta = $false })); nada = (Get-TextoResultadoAlvo ([pscustomobject]@{ Acao = ''; Estado = '' })) }
    $tot = Get-TotaisPerfisSessao -Planos @([pscustomobject]@{ Itens = @([pscustomobject]@{ SID = 'S-1-5-21-1-1-1-1201'; Acao = 'Removido'; SemPerfil = $true; Tipo = 'Local' }, [pscustomobject]@{ SID = $SID_A; Acao = 'Removido'; SemPerfil = $false; Tipo = 'Domínio' }, [pscustomobject]@{ SID = $SID_B; Acao = 'Simulado'; SemPerfil = $false; Tipo = 'Domínio' }) })
    $res = [ordered]@{
        naoAvaliado = [bool]$r0.Html -and $r0.Html.Contains('Nenhuma avaliação de perfis nesta execução ("não avaliado" não é "nenhum inativo")')
        textos = (@($txt.Values | Select-Object -Unique).Count -eq 6) -and ($txt.ind -match 'indisponível ou incompleta') -and ($txt.blo -match 'bloqueado') -and ($txt.remOk -match 'confirmada') -and ($txt.remNc -match 'NÃO confirmada') -and ($txt.nada -eq 'não avaliado')
        perfilConta = ($tot.PerfisRemovidos -eq 1) -and ($tot.ContasLocaisRemovidas -eq 1) -and ($tot.PerfisSimulados -eq 1) -and ($tot.ContasLocaisSimuladas -eq 0)
        espaco = [bool]$r0.Json -and ("$($r0.Json.MetricasSessao.NotaEspaco)" -match 'não é medida') -and $r0.Html.Contains('a variação real do espaço livre da unidade não é medida') -and
                 (@(Find-RegistroConsole -Registros $r0.Console -Padrao 'tamanho = soma dos arquivos removidos; a variação do espaço livre não é medida').Count -eq 1)
        consoleColunas = (@(Find-RegistroConsole -Registros $r0.Console -Padrao '^\s*Perfis removidos \.+:').Count -eq 1) -and (@(Find-RegistroConsole -Registros $r0.Console -Padrao '^\s*Contas locais removidas \.+:').Count -eq 1)
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'A12.10' -Tipo Reproducao 'Privacidade: JSON e HTML LOCAIS declaram que contêm identidades e o acesso esperado (sem prometer "sem dados pessoais"); backup com verificação, manifesto/hash e limites, restauração NÃO testada; a telemetria é outro corpo, mascarado' {
    if (-not $Script:Tem12) { return $false }
    Set-RelatorioT; $r = Invoke-RelatorioFinalT; $j = $r.Json; $h = $r.Html
    if (-not $j -or -not $h) { return $false }
    $Script:Config.TelemetriaMascararIdentidade = $true
    $corpo = Get-PacoteTelemetria
    $res = [ordered]@{
        declaraJson = ("$($j.Privacidade.Conteudo)" -match 'identidades') -and ("$($j.Privacidade.AcessoEsperado)".Trim().Length -gt 10) -and ("$($j.Privacidade.Telemetria)" -match 'MASCARADAS')
        declaraHtml = $h.Contains('<strong>Privacidade:</strong>') -and ($h -match 'identidades') -and $h.Contains((ConvertTo-TextoHtml $j.Privacidade.AcessoEsperado))
        semPromessa = ((ConvertTo-Json $j -Depth 12) -notmatch '(?i)sem dados pessoais') -and ($h -notmatch '(?i)sem dados pessoais')
        backup = ($h -match 'restauração NÃO testada nesta execução') -and $h.Contains(('AB' * 32)) -and $h.Contains('ACLs não copiadas') -and (@(Find-RegistroConsole -Registros $r.Console -Padrao 'restauração NÃO testada').Count -ge 1) -and (@($j.Backups).Count -eq 1)
        localTemIdentidade = ("$($j.HistoricoPoliticas[0].Itens[0].Nome)" -ceq $Script:ContaHostilT)
        telemetriaMascarada = [bool]$corpo -and ($corpo.IndexOf('conta.secreta', [StringComparison]::OrdinalIgnoreCase) -lt 0) -and ($corpo.IndexOf($SID_A, [StringComparison]::Ordinal) -lt 0) -and [bool]($corpo | ConvertFrom-Json)
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
}

# =============================================================================
if (Test-Grupo 'A13') {
Write-Host ''; Write-Host '=== A13 — RELEASE: VERSÃO, ARQUIVOS, EXPORTAÇÕES, CONFIGURAÇÃO, CODIFICAÇÃO, PUREZA ===' -ForegroundColor Cyan
$Script:RaizPacoteT = Split-Path -Parent ([IO.Path]::GetFullPath($ScriptPath))
$Script:Psd1T = Join-Path $Script:RaizPacoteT 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1'
$Script:Psm1T = Join-Path $Script:RaizPacoteT 'Modulo\ManutencaoWindows\ManutencaoWindows.psm1'
function Get-ManifestoT { if (-not [IO.File]::Exists($Script:Psd1T)) { return $null }; try { return (Import-PowerShellDataFile -LiteralPath $Script:Psd1T) } catch { return $null } }
Test-Caso -Id 'A13.1' -Tipo Contrato 'Versão 7.8.0 em todas as fontes: $Script:Versao, manifesto (ModuleVersion; ReleaseNotes -> CHANGELOG-v7.8.0.md existente), .bat, .ps1 (.NOTES) e config.json (_esquema)' {
    # 7.9 — a coerência é conferida na versão DO PACOTE ($Script:Versao, >= 7.8.0): a 7.9 tem a própria suíte (Revisao790 A15.1)
    $v = $Script:Versao; $ve = [regex]::Escape($v)
    $m = Get-ManifestoT; if (-not $m) { return $false }
    $bat = Join-Path $Script:RaizPacoteT 'Manutencao-Windows.bat'; $cfg = Join-Path $Script:RaizPacoteT 'Config\config.json'
    $notas = [regex]::Match([IO.File]::ReadAllText($ScriptPath), '(?s)\.NOTES(.*?)#>').Groups[1].Value
    $res = [ordered]@{
        script = (Test-VersaoLinhagem -Versao $v -Minima '7.8.0' -Raiz (Split-Path -Parent $ScriptPath)); manifesto = ("$($m.ModuleVersion)" -eq $v)
        notas = ("$($m.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT ('CHANGELOG-v{0}.md' -f $v)))
        bat = [IO.File]::Exists($bat) -and ([regex]::Matches([IO.File]::ReadAllText($bat), ('v{0}' -f $ve)).Count -ge 2)
        ps1 = ($notas -match $ve); config = [IO.File]::Exists($cfg) -and ("$(([IO.File]::ReadAllText($cfg) | ConvertFrom-Json)._esquema)" -match $ve)
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'A13.2' -Tipo Contrato 'Arquivos do módulo: 20-Snapshot-Relatorio.ps1 carregado pelo .psm1 e listado no manifesto, na MESMA ordem; FONTE: todo Privado\*.ps1 listado e nenhum ausente; PACOTE: uma região por arquivo, na mesma ordem, e FileList = .psd1 + .psm1' {
    # 7.8 — vale para a FONTE modular (Privado\ + $Script:ArquivosModulo) e para o PACOTE (módulo empacotado: regiões do .psm1)
    $m = Get-ManifestoT; if (-not $m -or -not [IO.File]::Exists($Script:Psm1T)) { return $false }
    $psm = [IO.File]::ReadAllText($Script:Psm1T)
    $dirPriv = Join-Path (Split-Path $Script:Psm1T) 'Privado'
    if ([IO.Directory]::Exists($dirPriv)) {
        $bloco = [regex]::Match($psm, '(?s)\$Script:ArquivosModulo\s*=\s*@\((.*?)\)').Groups[1].Value
        $carregados = @([regex]::Matches($bloco, "'([^']+\.ps1)'") | ForEach-Object { $_.Groups[1].Value })
        $lista = @(@($m.FileList) | Where-Object { $_ -like 'Privado\*' } | ForEach-Object { $_.Substring(8) })
        $disco = @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $dirPriv -Filter '*.ps1' | ForEach-Object { $_.Name } | Sort-Object)
        $ok = ($carregados -contains '20-Snapshot-Relatorio.ps1') -and (($carregados -join '|') -ceq ($lista -join '|')) -and ((@($carregados | Sort-Object) -join '|') -ceq ($disco -join '|')) -and ([Array]::IndexOf($carregados, '20-Snapshot-Relatorio.ps1') -eq ([Array]::IndexOf($carregados, '19-Telemetria.ps1') + 1))   # 7.9 — 20 logo depois do 19 (21–23 vêm depois)
        if (-not $ok) { Write-Host ('      fonte: psm1={0} | FileList={1} | disco={2}' -f $carregados.Count, $lista.Count, $disco.Count) -ForegroundColor Yellow }
        return $ok
    }
    $regioes = @([regex]::Matches($psm, '(?m)^#region (\S+\.ps1) sha256=[0-9A-F]{64}\r?$') | ForEach-Object { $_.Groups[1].Value })
    $fim = @([regex]::Matches($psm, '(?m)^#endregion (\S+\.ps1)\r?$') | ForEach-Object { $_.Groups[1].Value })
    $ok = ($regioes.Count -ge 22) -and (($regioes -join '|') -ceq ($fim -join '|')) -and (@($regioes | Select-Object -Unique).Count -eq $regioes.Count) -and
          ([Array]::IndexOf($regioes, '20-Snapshot-Relatorio.ps1') -eq ([Array]::IndexOf($regioes, '19-Telemetria.ps1') + 1)) -and   # 7.9 — 20 logo depois do 19
          ((@($m.FileList) -join '|') -ceq 'ManutencaoWindows.psd1|ManutencaoWindows.psm1')
    if (-not $ok) { Write-Host ('      pacote: regiões={0} fim={1} FileList={2}' -f $regioes.Count, $fim.Count, (@($m.FileList) -join ',')) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'A13.3' -Tipo Contrato 'Exportações INALTERADAS desde a 7.7.0: as mesmas 9 funções no manifesto e no Export-ModuleMember; nenhuma função nova da 7.8 é pública' {
    $m = Get-ManifestoT; if (-not $m) { return $false }
    $esperadas = @('Invoke-ManutencaoWindows', 'Get-DecisaoPoliticaPerfil', 'Get-AutorizacaoRegra', 'Get-AvaliacaoUsoLocal', 'Get-LimiteInatividadeMesesUtc', 'Get-AvaliacaoAtividadeAD', 'Get-AvaliacaoPrivilegioAD', 'Get-MapaCores', 'Get-RazaoContraste')
    $psm = [IO.File]::ReadAllText($Script:Psm1T)
    $exp = @([regex]::Matches([regex]::Match($psm, '(?s)Export-ModuleMember\s+-Function\s+@\((.*?)\)').Groups[1].Value, "'([^']+)'") | ForEach-Object { $_.Groups[1].Value })
    (((@($m.FunctionsToExport) | Sort-Object) -join ',') -ceq (($esperadas | Sort-Object) -join ',')) -and (((@($exp) | Sort-Object) -join ',') -ceq (($esperadas | Sort-Object) -join ',')) }
Test-Caso -Id 'A13.4' -Tipo Contrato 'Configuração NÃO destrutiva coerente no padrão, config.json e schema: TelaAscii=false; HTML=false historicamente e true no release derivado 7.3 por solicitação explícita; tipos booleanos e nenhuma marcada como destrutiva' {
    $d = Get-DefaultConfig
    $cfg = [IO.File]::ReadAllText((Join-Path $Script:RaizPacoteT 'Config\config.json')) | ConvertFrom-Json
    $sch = [IO.File]::ReadAllText((Join-Path $Script:RaizPacoteT 'Config\config.schema.json')) | ConvertFrom-Json
    $linhagem = Get-ManifestoLinhagem -Raiz $Script:RaizPacoteT
    # 7.3.1 — o padrão HTML=true vale para o release derivado 7.3.0 e para os DESCENDENTES dele na linhagem (7.3.1-tela-referencia)
    $htmlPadrao = [bool]($linhagem -and ($linhagem.Atual.Id -ceq '7.3.0-refatoracao-7.12.0' -or (Test-AncestralidadeRelease $linhagem $linhagem.Atual.Id '7.3.0-refatoracao-7.12.0' -Estrita)))
    $ok = $true
    foreach ($k in 'GerarRelatorioHtml', 'TelaAscii') {
        $p = $sch.properties.$k
        $esperado = if ($k -eq 'GerarRelatorioHtml') { $htmlPadrao } else { $false }
        $r = @(($d.Contains($k) -and $d[$k] -is [bool] -and $d[$k] -eq $esperado), ([bool]$cfg.PSObject.Properties[$k] -and $cfg.$k -is [bool] -and $cfg.$k -eq $esperado), ([bool]$p -and $p.type -eq 'boolean' -and $p.default -is [bool] -and $p.default -eq $esperado -and "$($p.description)" -notmatch 'ARMA'),
               ($Script:Schema.Contains($k) -and $Script:Schema[$k].Destrutiva -eq $false))
        if ($r -contains $false) { $ok = $false; Write-Host ('      {0}: {1}' -f $k, ($r -join ',')) -ForegroundColor Yellow }
    }
    $ok -and ("$($sch.'$id')" -match [regex]::Escape($Script:Versao)) }   # 7.9 — o $id acompanha a versão do pacote
Test-Caso -Id 'A13.5' -Tipo Contrato 'Codificação: todo .ps1/.psm1/.psd1 do pacote (entrada, módulo, Tests, Tools) em UTF-8 COM BOM e só CRLF (nenhum LF isolado)' {
    $ruins = @()
    foreach ($f in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:RaizPacoteT -Recurse -File | Where-Object { $_.Extension -in '.ps1', '.psm1', '.psd1' -and $_.FullName -notmatch '\\Tests\\Resultados\\' })) {
        $b = [IO.File]::ReadAllBytes($f.FullName)
        $bom = ($b.Length -ge 3) -and ($b[0] -eq 0xEF) -and ($b[1] -eq 0xBB) -and ($b[2] -eq 0xBF)
        $lfSolto = $false; for ($i = 0; $i -lt $b.Length; $i++) { if ($b[$i] -eq 10 -and ($i -eq 0 -or $b[$i - 1] -ne 13)) { $lfSolto = $true; break } }
        if (-not $bom -or $lfSolto) { $ruins += ('{0}{1}{2}' -f $f.FullName.Substring($Script:RaizPacoteT.Length + 1), $(if (-not $bom) { ' (sem BOM)' } else { '' }), $(if ($lfSolto) { ' (LF)' } else { '' })) }
    }
    if ($ruins.Count) { Write-Host ('      {0}' -f (($ruins | Select-Object -First 6) -join ' | ')) -ForegroundColor Yellow }
    $ruins.Count -eq 0 }
Test-Caso -Id 'A13.6' -Tipo Contrato 'Pureza (parser): as funções PURAS novas do relatório e da tela (snapshot -> linhas/HTML, rótulos, totais, ASCII, manifesto) não chamam comando, .NET ou estado global fora da lista revisada' {
    $puras = @('Get-ResumoItemPlano', 'Get-NaturezaPlano', 'Get-TotaisPerfisSessao', 'Get-MotivosResultado', 'Get-ProximoPassoModulo', 'ConvertTo-TextoHtml', 'Get-TextoBytes', 'Get-RotuloStatusRelatorio',
               'Get-ClasseAlvoRelatorio', 'Get-TextoResultadoAlvo', 'Get-LinhasRelatorioFinal', 'ConvertTo-RelatorioHtml', 'ConvertTo-TextoAsciiTela', 'Get-ClasseItemManifesto', 'Get-MotivosManifestoNaoComprovado',
               # 7.9 — seção HTML da seleção sem backup (chamada por ConvertTo-RelatorioHtml): também pura e conferida aqui
               'ConvertTo-SecaoHtmlSelecao', 'Get-TextoPresencaRelatorio',
               # 7.10 (F3) — efeito parcial e etapas tipadas por alvo (chamadas pelo console e pelo HTML): também puras e conferidas aqui
               'Get-TextoEfeitoParcial', 'ConvertTo-TextoEtapasExclusao', 'Get-MotivosEtapasExclusao',
               # 7.11 — projeção central do resultado e resumo de efeitos (chamadas pelo snapshot, console e HTML): também puras e conferidas aqui
               'Get-ProjecaoAlvoExclusao', 'Get-ResumoEfeitosAlvos',
               # 7.12 — texto único do efeito do módulo (N3) e da pós-condição (N1/N2), chamados pelo console e pelo HTML: também puros e conferidos aqui
               'Get-TextoEfeitoModulo', 'Get-TextoPosCondicaoPerfil')
    # 7.3.0: os tres novos auxiliares tambem sao ANALISADOS, nao so autorizados como chamadas.
    if(Test-FuncaoExiste 'Get-PlanosUnicosRelatorio') { $puras += @('Get-PlanosUnicosRelatorio', 'Get-PendenciasRelatorio', 'Get-ContadoresAlvosExclusao') }
    # 7.3.7+ (por release, não pela existência): a seção HTML "Equipamento e Windows" (chamada por ConvertTo-RelatorioHtml) e os
    # auxiliares dela — área, modo e bytes (Format-Bytes, o mesmo texto da tela) — também são ANALISADOS; se faltar, reprova.
    # Revisão 7.3.7 (P7/P8): a seção passou a chamar os três auxiliares de DATA (dias completos do último reinício pelo valor
    # exato e o dia UTC da BIOS); eles também são ANALISADOS aqui (já são puros da tela, em $Script:FuncoesPurasTela)
    if (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.7-diagnosticos-leitura') { $puras += @('ConvertTo-SecaoHtmlEquipamento', 'Get-TextoAreaEquipamento', 'Get-TextoModoEquipamento', 'Format-Bytes',
                                                                                                   'ConvertTo-DataUtcEquipamento', 'Format-DataEquipamento', 'Get-DiasDesdeEquipamento') }
    $ast = Get-AstCodigo -Caminho $ScriptPath
    # 8.0.0+ (por release): ConvertTo-RelatorioHtml passou a montar o documento por SEÇÕES (20d, uma função pura por seção) e
    # ganhou o painel do topo e as seções da análise, dos programas e do atendimento. As funções que ela e as outras daqui
    # chamam, direta ou indiretamente, e que a 7.3.7 ou a 8.0.0 DECLARARAM novas e puras (FuncoesNovasPorVersao, "pura:" ou "pura, fora
    # de") também são ANALISADAS — entram pelo fecho das chamadas (a seção da análise chama Get-ResumoEquipamento, pura da
    # 7.3.7); qualquer outro comando continua reprovando
    if (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte') {
        $novasPuras = Get-FuncoesNovasPosteriores -Versao '7.3.6-rede-impressao'
        $fila = New-Object System.Collections.Queue; foreach ($p in $puras) { $fila.Enqueue($p) }
        while ($fila.Count) {
            $n = $fila.Dequeue()
            $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true); if (-not $f) { continue }
            foreach ($c in $f.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] }, $true)) {
                $nm = $c.GetCommandName()
                if ($nm -and ($puras -notcontains $nm) -and $novasPuras.Contains($nm) -and ("$($novasPuras[$nm])" -match '^[^:]+: (seção HTML \()?pura[:,]')) { $puras += $nm; $fila.Enqueue($nm) } } }
    }
    $permitidos = @($puras) + @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'New-Object')
    # revisado para ESTAS funções: hash do script FIXO (CSP) e StringBuilder local
    $extras = @('estático .net: [security.cryptography.sha256]::create', 'estático .net: [convert]::tobase64string', 'estático .net: [text.encoding]::utf8',
                'método: .append()', 'método: .computehash()', 'método: .getbytes()', 'método: .dispose()')
    $ruim = @()
    foreach ($n in $puras) {
        $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)
        if (-not $f) { $ruim += "$n (ausente)"; continue }
        $ruim += @(Get-ImpurezasFuncao -Funcao $f -Permitidos $permitidos | Where-Object { $extras -notcontains "$_".ToLowerInvariant() } | ForEach-Object { "$n -> $_" })
    }
    if ($ruim.Count) { Write-Host ('      {0}' -f (($ruim | Select-Object -First 8) -join '; ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
}

# =============================================================================
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
