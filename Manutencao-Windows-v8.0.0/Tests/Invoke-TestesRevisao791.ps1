#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.9.1: divisão das seções 2, 10, 14 e 20 por responsabilidade (só
    MOVE definições), paridade com a 7.9.0 e as lacunas achadas na revalidação
    da 7.9.0 (A10 no executor, configuração antiga, tema, HTML grande, ajuda e
    motivo do privilégio interrompido).

.DESCRIPTION
    Grupos:
      D    divisão: mapa arquivo -> funções e constantes, tamanho das partes,
           camadas PURAS da tela, definição única, carga sem efeito e ordem de
           carga (fonte modular e pacote empacotado);
      V    paridade com a 7.9.0: funções e constantes de primeiro nível com o
           MESMO texto, salvo as alterações declaradas da 7.9.1;
      E    A10 complementar no executor: serviço novo, caminho mudou, identidade
           mudou, falha da remoção, parcial por aborto e falha total registrados;
      C    configuração ANTIGA: o config.json real da 7.8.0 (SHA-256 conferido)
           pelo carregador de verdade (Import-AppConfig);
      T    seletor em tema CLARO e ESCURO (contraste das cores usadas) e sem cores;
      H    relatório HTML e JSON com 1000 alvos na seleção (nada cortado);
      G    ajuda (Get-Help, lida pelo parser) e motivo do privilégio interrompido;
      A15  release 7.9.1 (versão, exportações, codificação, mutações, CHANGELOG, README).
    Dependências SIMULADAS (AD, perfis, contas, processos, Registro, relógio);
    arquivos só na pasta temporária da suíte. Nenhum DC real é consultado.

.EXAMPLE
    .\Invoke-TestesRevisao791.ps1
    .\Invoke-TestesRevisao791.ps1 -ScriptPath <7.9.0>\Manutencao-Windows.ps1   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('D', 'V', 'E', 'C', 'T', 'H', 'G', 'A15'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
. (Join-Path $raizTestes 'TelaObjetos.ps1')   # tela verificada SOBRE OBJETOS (regra da 7.7: nenhuma suíte achata a tela)
$Script:H.Suite = 'Revisao791'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('D', 'V', 'E', 'C', 'T', 'H', 'G', 'A15') -Solicitados $Grupos
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw791'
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
$Script:RaizPacoteT = Split-Path -Parent ([IO.Path]::GetFullPath($ScriptPath))
$Script:Psd1T = Join-Path $Script:RaizPacoteT 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1'
$Script:Psm1T = Join-Path $Script:RaizPacoteT 'Modulo\ManutencaoWindows\ManutencaoWindows.psm1'
function Get-ManifestoT { if (-not [IO.File]::Exists($Script:Psd1T)) { return $null }; try { return (Import-PowerShellDataFile -LiteralPath $Script:Psd1T) } catch { return $null } }
function Get-Sha256BytesT { param([byte[]]$B) $s = [Security.Cryptography.SHA256]::Create(); try { return (($s.ComputeHash($B) | ForEach-Object { $_.ToString('X2') }) -join '') } finally { $s.Dispose() } }
function Get-HashTextoT { param([string]$Texto) Get-Sha256BytesT ([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n", "`n"))) }

# ---- base fictícia (a mesma da suíte 7.9.0) -----------------------------------------
$Script:RaizPerfis = Join-Path $Script:H.TmpBase 'Users'
Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $Script:RaizPerfis -Force | Out-Null
$T0 = [datetime]::SpecifyKind([datetime]'2026-10-03T12:00:00', [DateTimeKind]::Utc)
$DOM = 'S-1-5-21-7-7-7'; $SID_A = "$DOM-1101"; $SID_B = "$DOM-1102"; $SID_C = "$DOM-1103"
$MAQ = 'S-1-5-21-1-1-1'; $SID_L = "$MAQ-1005"
$DCS = @('dc1.empresa.exemplo', 'dc2.empresa.exemplo')
$ADM_OK = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
function New-TopoT { param([string[]]$Dcs = $DCS, [bool]$Completo = $true, [int]$Dominios = 1, [string]$DomSid = $DOM)
    [pscustomobject]@{ Encontrado = $true; DominioSid = $DomSid; DominioDns = 'empresa.exemplo'; Pdc = $Dcs[0]; DCs = @($Dcs | ForEach-Object { [pscustomobject]@{ Nome = $_; Site = 'Sede'; RODC = $false } })
                       Completo = $Completo; Origem = 'floresta'; Erros = @(); RaizFlorestaSid = $DomSid; RaizFlorestaDns = 'empresa.exemplo'; DominiosFloresta = $Dominios } }
function New-ObjT { param([string]$Sid, [string]$Uac = '512')
    [pscustomobject]@{ Dn = "CN=$Sid,DC=empresa"; Sam = 'conta'; Guid = "g-$Sid"; SidObjeto = $Sid; SidHistorico = @(); Uac = $Uac; LastLogonTimestamp = $null; Classes = @('user'); AdminCount = $null; PrimaryGroupId = '513' } }
function New-BuscaT { param([object[]]$Objetos = @(), [bool]$Ok = $true) [pscustomobject]@{ Servidor = $DCS[0]; Sucesso = $Ok; Objetos = @($Objetos); Erro = $(if ($Ok) { $null } else { 'falha (teste)' }) } }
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
    $Script:Estado.RunId = 'TESTE0000791'; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false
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
function New-PerfilT { param([string]$Pasta, [string]$Sid, [double]$DiasUso)
    $dir = Join-Path $Script:RaizPerfis $Pasta
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $uso = $T0.AddDays(-$DiasUso); [IO.Directory]::SetLastWriteTimeUtc($dir, $uso)
    [pscustomobject]@{ SID = $Sid; LocalPath = $dir; Special = $false; Loaded = $false; LastUseTime = $uso } }
function Clear-PerfisT { foreach ($d in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:RaizPerfis -Force -ErrorAction SilentlyContinue)) { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $d.FullName -Recurse -Force } }
function Set-AdT { param([hashtable]$AD = @{})
    $Script:ADPres = $AD
    if (-not (Get-Variable -Name MonoT -Scope Script -ErrorAction SilentlyContinue) -or $null -eq $Script:MonoT) { $Script:MonoT = 1000.0 }
    $Script:CancelT = $false
    Set-Mock 'Get-SegundosMonotonicos' { $Script:MonoT }
    Set-Mock 'Initialize-AdaptadorLDAP' { [pscustomobject]@{ Disponivel = $true; Erro = $null } }
    Set-Mock 'Test-CancelamentoSolicitado' { [bool]$Script:CancelT }
    Set-Mock 'Get-TopologiaDominioAD' { param($SidDominio, $TimeoutSeg) Add-Chamada ("AD:Topologia:{0}" -f $TimeoutSeg); New-TopoT }
    Set-Mock 'Read-ObjetoADPorSid' { param($Servidor, $DominioDns, $Sid, $TimeoutSeg) Add-Chamada ("AD:Objeto:{0}" -f $Sid)
        $e = if ($Script:ADPres.ContainsKey($Sid)) { $Script:ADPres[$Sid] } else { 'Presente' }
        switch ($e) { 'Ausente' { New-BuscaT } 'Falha' { New-BuscaT -Ok $false } default { New-BuscaT -Objetos @(New-ObjT -Sid $Sid) } } }
    Set-Mock 'Read-GruposTokenAD' { param($Servidor, $ObjectGuid, $TimeoutSeg) Add-Chamada 'AD:Grupos'; [pscustomobject]@{ Sucesso = $true; Sids = @("$DOM-513"); Erro = $null } }
    $Script:Config.TimeoutConsultaADSegundos = 5 }
# cenário completo da seleção: perfis (Win32_UserProfile), ProfileList, contas, processos, dependências; ESPIÕES de mutação
function Set-CenarioSel { param([object[]]$Perfis = @(), [hashtable]$Contas = @{}, $Admins = $ADM_OK, $Deps = $null, [hashtable]$Processos = @{})
    $Script:PerfisT = New-Object System.Collections.ArrayList; foreach ($p in @($Perfis)) { [void]$Script:PerfisT.Add($p) }
    $Script:ContasT = $Contas; $Script:AdminsT = $Admins; $Script:DepsT = $(if ($Deps) { $Deps } else { New-DepsT }); $Script:ProcMapT = $Processos; $Script:ProcConfT = $true
    $Script:ContasRemovidasT = @(); $Script:FalhaRemocaoT = @()
    Set-RotaCim 'Win32_UserProfile' { param($f) if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; @($Script:PerfisT | Where-Object { $_.SID -eq $s }) } else { @($Script:PerfisT) } }
    Set-RotaCim 'Win32_UserAccount' { param($f) if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; if ($Script:ContasT.ContainsKey($s) -and $Script:ContasRemovidasT -notcontains $s) { return @([pscustomobject]@{ SID = $s; Name = $Script:ContasT[$s].Nome }) } }; @() }
    Set-Mock 'Get-CimInstance' $Script:MockCim
    Set-Mock 'Test-Administrator' { $true }
    Set-Mock 'Get-SidsAdministradores' { $Script:AdminsT }
    Set-Mock 'Get-ContasLocaisMap' { $Script:ContasLocaisCompleto = $true; $m = @{}; foreach ($k in $Script:ContasT.Keys) { if ($Script:ContasRemovidasT -notcontains $k) { $m[$k] = $Script:ContasT[$k] } }; $m }
    Set-Mock 'Get-MachineSid' { $MAQ }
    Set-Mock 'Get-DependenciasDeContas' { $Script:DepsT }
    Set-Mock 'Get-MapaProcessosPorSid' { Add-Chamada 'Processos:Mapa'; [pscustomobject]@{ Confiavel = $Script:ProcConfT; Mapa = $Script:ProcMapT; Erro = $null } }
    Set-Mock 'Get-ProcessosPorSid' { param($Sid) Add-Chamada "Processos:$Sid"; $l = @(if ($Script:ProcMapT.ContainsKey($Sid)) { @($Script:ProcMapT[$Sid]) }); [pscustomobject]@{ Confiavel = $Script:ProcConfT; Processos = $l; Erro = $null } }
    Set-Mock 'Read-ProfileListRegistro' { Add-Chamada 'ProfileList:Leitura'
        [pscustomobject]@{ Completo = $true; Erro = $null; Entradas = @(@($Script:PerfisT | ForEach-Object { [pscustomobject]@{ Chave = $_.SID; Sid = $_.SID; Bak = $false; Caminho = $_.LocalPath } })) } }
    Set-Mock 'Update-SessoesAmbiente' { $Script:Ambiente.SessoesCompleto = $true; [pscustomobject]@{ Sessoes = @($Script:Ambiente.Sessoes); Completo = $true; Falhas = @() } }
    Set-Mock 'Test-ReferenciaTemporal' { param($Perfis) Set-EvidenciaTemporalTeste -Utc $T0; $true }
    Set-Mock 'Get-PrivilegioContaAD' { param($Sid, $CacheTopologia) Add-Chamada "AD:Privilegio:$Sid"; [pscustomobject]@{ Privilegiada = $false; Codigo = 'AD_SEM_PRIVILEGIO'; Motivo = 'tokenGroups sem grupo protegido (teste)' } }
    Set-Mock 'Assert-CaminhoPerfil' { param($Caminho, $SidEsperado) $true }
    # ESPIÕES de mutação; $Script:FalhaRemocaoT = SIDs cuja remoção OFICIAL o provedor recusa
    Set-Mock 'Remove-CimInstance' { [CmdletBinding()] param($InputObject) Add-Chamada "MUT:Remove-CimInstance:$($InputObject.SID)"
        if ($Script:FalhaRemocaoT -contains "$($InputObject.SID)") { throw 'Acesso negado (teste): o provedor recusou a exclusão do perfil' }
        foreach ($x in @($Script:PerfisT | Where-Object { $_.SID -eq $InputObject.SID })) { [void]$Script:PerfisT.Remove($x); if (Microsoft.PowerShell.Management\Test-Path -LiteralPath $x.LocalPath) { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $x.LocalPath -Recurse -Force } } }
    Set-Mock 'Remove-LocalUser' { [CmdletBinding()] param($SID, $Name) Add-Chamada "MUT:Remove-LocalUser:$SID"; $Script:ContasRemovidasT += "$SID" }
    Set-Mock 'Stop-Process' { [CmdletBinding()] param($Id, [switch]$Force) Add-Chamada 'MUT:Stop-Process' }
    Set-Mock 'Invoke-NativeCommand' { param($Arquivo, $Argumentos) Add-Chamada "MUT:Nativo:$Arquivo"; [pscustomobject]@{ Codigo = 0; Saida = ''; Linhas = @(); Sucesso = $true; ErroInicializacao = $null } }
    Set-Mock 'Backup-UserProfile' { param($Usuario, $Regra) Add-Chamada "MUT:Backup:$($Usuario.SID)"; $true }
    Set-Mock 'Remove-UserProfileFallbackSafely' { param($CaminhoPerfil, $SidEsperado, [switch]$VinculoPreValidado, $Tipo) Add-Chamada 'MUT:Fallback'; [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0; Completo = $false } }
    Set-Mock 'Remove-OrphanProfileRegistry' { param($Usuario) Add-Chamada "ProfileList:Remover:$($Usuario.SID)"; $true }
    Set-Mock 'Test-Path' { param([string]$LiteralPath, [string]$Path) $c = if ($LiteralPath) { $LiteralPath } else { $Path }; if ($c -match '^(?i)(HK|Registry)') { return $false }; Microsoft.PowerShell.Management\Test-Path -LiteralPath $c }
    Set-Mock 'Get-DimensoesConsole' { ConvertTo-DimensoesConsole -LarguraJanela 100 -LarguraBuffer 100 -AlturaJanela 40 }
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
        foreach ($x in @($Script:Log | Where-Object { $_ -match 'ABORTADO|ERRO|BLOQUEADO|REPLANEJAR|Falha|FALHA' } | Select-Object -First 6)) { Write-Host "      log: $x" -ForegroundColor Yellow } }
    return $Ok }
function Get-PlanoSelT { & { Get-AvaliacaoSelecaoSemBackup -ConsultarAD -Origem 'Teste' } 6> $null }
function Get-ItemT { param($Plano, [string]$Sid) @($Plano.Itens | Where-Object { $_.SID -eq $Sid }) | Select-Object -First 1 }
function Get-UsuarioT { param($Item) [pscustomobject]@{ Nome = $Item.Nome; SID = $Item.SID; Perfil = $Item.Caminho; Tipo = $Item.Tipo; ContaLocal = $false; Ramo = $Item.Ramo } }
function New-LogPastaT { $d = Join-Path $Script:H.TmpBase ('log-' + [guid]::NewGuid().ToString('N').Substring(0, 6)); Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $d -Force | Out-Null
    $Script:Estado.LogFile = Join-Path $d ('Manutencao_{0}.log' -f $Script:Estado.RunId); [IO.File]::WriteAllText($Script:Estado.LogFile, ''); return $d }
# A = domínio 400 dias (ramo 364), L = conta LOCAL 280 dias (ramo 270 por identidade local), C = domínio 10 dias (preservado)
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

# ---- definições por arquivo do módulo (fonte: Privado\*.ps1; pacote: regiões do .psm1 empacotado) --------
function Get-DefinicoesT {
    $res = [ordered]@{}
    $arqs = @(Get-ArquivosFuncoesModulo -Caminho $ScriptPath)
    $blocos = @()
    if ($arqs.Count -eq 1 -and $arqs[0] -like '*.psm1') {
        . (Join-Path $Script:RaizPacoteT 'Tools\New-BundleModulo.ps1') -SomenteFuncoes
        $blocos = @(Get-RegioesBundle -Texto (Get-TextoNormalizado ([IO.File]::ReadAllText($arqs[0]))) | ForEach-Object { [pscustomobject]@{ Nome = $_.Nome; Texto = $_.Texto } })
    } else {
        $blocos = @($arqs | ForEach-Object { [pscustomobject]@{ Nome = [IO.Path]::GetFileName($_); Texto = [IO.File]::ReadAllText($_) } })
    }
    $L = 'System.Management.Automation.Language'
    foreach ($b in $blocos) {
        $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseInput($b.Texto, [ref]$tk, [ref]$er)
        $st = @($a.EndBlock.Statements)
        $res[$b.Nome] = [pscustomobject]@{
            Funcoes     = @($st | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] } | ForEach-Object { $_.Name })
            Atribuicoes = @($st | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] } | ForEach-Object { $_.Left.Extent.Text })
            # carga sem efeito: só funções e atribuições SEM comando
            ComEfeito   = @($st | Where-Object { -not ($_ -is [System.Management.Automation.Language.FunctionDefinitionAst]) -and -not ($_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and -not $_.Right.Find({ param($x) $x -is [System.Management.Automation.Language.CommandAst] }, $true)) } |
                            ForEach-Object { $_.Extent.Text.Substring(0, [Math]::Min(50, $_.Extent.Text.Length)) })
            Linhas      = @(("$($b.Texto)".TrimEnd("`r", "`n") -split "`r?`n")).Count
            Erros       = $er.Count
            Ast         = $a
        }
    }
    return $res }
# ordem de carga declarada: fonte = $Script:ArquivosModulo do .psm1; pacote = regiões do .psm1 empacotado
function Get-OrdemCargaT {
    $psm = [IO.File]::ReadAllText($Script:Psm1T)
    if ([IO.Directory]::Exists((Join-Path (Split-Path $Script:Psm1T) 'Privado'))) {
        $bloco = [regex]::Match($psm, '(?s)\$Script:ArquivosModulo\s*=\s*@\((.*?)\)').Groups[1].Value
        return @([regex]::Matches($bloco, "'([^']+\.ps1)'") | ForEach-Object { $_.Groups[1].Value }) }
    return @([regex]::Matches($psm, '(?m)^#region (\S+\.ps1) sha256=[0-9A-F]{64}\r?$') | ForEach-Object { $_.Groups[1].Value }) }

# MAPA da divisão da 7.9.1 (responsabilidade -> definições). Fonte única desta suíte, do CHANGELOG-v7.9.1 e do README (0.791).
$Script:MapaDivisaoT = [ordered]@{
    '02-Configuracao.ps1'              = @('Get-DefaultConfig', 'Test-CaminhoSintaxeValida', 'Test-ListaNTPValida')
    '02b-Configuracao-Carga.ps1'       = @('Import-AppConfig')
    '02c-Configuracao-Coerencia.ps1'   = @('Test-ConfigCoerencia', 'Disable-OperacoesDestrutivas')
    '10-Selecao-Usuarios.ps1'          = @('Limit-Texto', 'Show-UserTable', 'ConvertTo-ItensTabela', 'ConvertTo-InteiroNaFaixa', 'Expand-Selecao', 'Show-UserSelection', 'Confirm-UserDeletion')
    '10d-Backup-Perfil.ps1'            = @('Measure-FolderExact', 'Get-ClasseItemManifesto', 'Get-ManifestoPasta', 'Test-ManifestoEstavel', 'Test-IntegridadeBackup', 'Get-InterpretacaoRobocopy',
                                           'Get-EspacoLivreDestino', 'Test-BackupDestino', 'Get-MotivosManifestoNaoComprovado', 'Test-ManifestoComprovaBackup', 'Backup-UserProfile')
    '10e-Executor-Exclusao.ps1'        = @('Get-ProcessosPorSid', 'Invoke-RevalidacaoImediata', 'Remove-OrphanProfileRegistry', 'Remove-UserProfileControlled', 'Remove-ContaLocalSemPerfil', 'Get-MotivosContaSemPerfil')
    '10f-Atalhos-Perfis.ps1'           = @('Confirm-PoliticaInativos365', 'Invoke-PoliticaInativos365', 'Invoke-GestaoUsuarios')
    '14-Tela-Primitivas.ps1'           = @('New-SegmentoTela', 'Get-TextoLinhaTela', 'Get-CorNivel', 'Format-IdadeTexto', 'Get-LarguraExibicao', 'Split-TextoPainel', 'ConvertTo-MotivosCurtos',
                                           'ConvertTo-TextoSimNao', 'Split-TelaEmPaginas', 'Add-LinhaTela', 'Add-LinhasQuebradas', 'Add-LinhaSeparadora', 'Add-LinhaFluida', 'ConvertTo-DimensoesConsole')
    '14b-Tela-Modelos.ps1'             = @('Get-ModeloPainel', 'ConvertTo-IdentidadeSessao', 'Get-ModeloIdentidade', 'ConvertTo-CampoIP', 'Get-ModeloCabecalho', 'Get-ModeloContextoIdentidade',
                                           'Get-ModeloMenuTecnico', 'Get-ModeloPoliticas')
    '14c-Tela-Renderizadores.ps1'      = @('Add-LinhasContexto', 'Add-LinhasIdentidade', 'Add-LinhasCabecalho', 'Add-LinhasPainel', 'Add-LinhasPoliticas', 'Add-CelulasItemMenu', 'Add-LinhasMenu',
                                           'Format-TelaPrincipal', 'Add-LinhasDetalhes', 'Add-LinhasExplicacao', 'Add-LinhasMenuPoliticas')
    '14d-Tela-Console.ps1'             = @('Get-DimensoesConsole', 'ConvertTo-TextoAsciiTela', 'Test-TelaAscii', 'Write-LinhasTela', 'Get-ModeloPainelAtual', 'Get-ModeloCabecalhoAtual',
                                           'Get-AutorizacoesPoliticasAtual', 'Get-ModeloPoliticasAtual', 'Get-ModeloMenuAtual', 'Show-TelaPrincipal', 'Show-DetalhesDiagnostico', 'Show-Cabecalho', 'Wait-Enter')
    '14e-Menus.ps1'                    = @('Show-ExplicacaoOpcao', 'Show-MenuDomestico', 'Show-MenuTecnico', 'Show-MenuPoliticas', 'Show-NavegadoresDetectados')
    '14f-Tela-Configuracoes.ps1'       = @('Show-Configuracoes')
    '20-Snapshot-Relatorio.ps1'        = @('Reset-RegistroOperacoes', 'Get-NaturezaAtual', 'Add-ContadorExecucao', 'Add-OperacaoRegistro', 'Get-DuracaoExecucao', 'Add-PlanoHistorico', 'Add-SelecaoSessao',
                                           'Add-BackupEvidencia', 'Register-Publicacao', 'Get-ResumoItemPlano', 'Get-NaturezaPlano', 'Get-TotaisPerfisSessao', 'Get-MotivosResultado', 'Get-ProximoPassoModulo',
                                           'New-SnapshotExecucao', 'Copy-ObjetoProfundo', 'ConvertTo-TextoCanonicoSnapshot', 'Get-HashTextoSnapshot', 'Close-SnapshotExecucao', 'Get-SnapshotFechado', 'ConvertTo-ObjetoRelatorioJson')
    '20b-Relatorio-Renderizadores.ps1' = @('ConvertTo-TextoHtml', 'Get-TextoBytes', 'Get-RotuloStatusRelatorio', 'Get-ClasseAlvoRelatorio', 'Get-TextoResultadoAlvo', 'Get-LinhasRelatorioFinal',
                                           'Get-TextoPresencaRelatorio', 'ConvertTo-SecaoHtmlSelecao', 'ConvertTo-RelatorioHtml', 'Write-HtmlReport')
}
$Script:ConstantesDivisaoT = [ordered]@{
    '02-Configuracao.ps1'              = @('$Script:Schema')
    '10e-Executor-Exclusao.ps1'        = @('$Script:DiasPoliticaInativos', '$Script:CodigosAutorizacao')
    '14-Tela-Primitivas.ps1'           = @('$Script:PainelCacheAntigoSeg', '$Script:TelaLarguraMinima', '$Script:TelaLarguraAbsoluta', '$Script:PainelMarcadores', '$Script:PainelCores', '$Script:FuncoesPurasTela')
    '14d-Tela-Console.ps1'             = @('$Script:MapaAsciiTela', '$Script:PaginaTela')
    '14e-Menus.ps1'                    = @('$Script:ExplicacoesMenu')
    '20-Snapshot-Relatorio.ps1'        = @('$Script:EsquemaSnapshot')
    '20b-Relatorio-Renderizadores.ps1' = @('$Script:ScriptRelatorioHtml')
}
$Script:ArquivosAntigosT = @('10-Selecao-Backup-Exclusao.ps1', '14-Interfaces.ps1')
# 7.10 — o mapa acima é o da 7.9.1; versões POSTERIORES declaram (Alteracoes-Declaradas.ps1) arquivos novos, funções movidas e
# funções novas, cada um com motivo. O mapa EFETIVO aplica só o que foi declarado — qualquer outra diferença continua reprovando.
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
$Script:EstruturaPostT = Get-EstruturaPosterior -Versao '7.9.1'
# 7.3.6 — as partes que os releases seguintes acrescentaram (Get-AcrescimosContrato, do Harness) contam só quando a árvore testada é
# desse release ou descende dele: contra uma árvore anterior (controle), as declarações da 7.3.6 não exigem as quatro partes novas
$Script:AcrT = Get-AcrescimosContrato -ScriptPath $ScriptPath
foreach ($k in @($Script:AcrescimosPorRelease | ForEach-Object { @($_.Partes) } | Where-Object { @($Script:AcrT.Partes) -notcontains $_ })) { if ($Script:EstruturaPostT.ArquivosNovos.Contains($k)) { $Script:EstruturaPostT.ArquivosNovos.Remove($k) } }
# 7.3.6+: a constante NOVA da 7.3.6 ($Script:NomesModuloRede, declarada "nova" em $Script:AtribuicoesPorVersao) fica na parte da
# opção 15; sem a declaração, nada é aceito (D1 reprova a sobra)
if ((@($Script:AcrT.Partes) -contains '25-Rede.ps1') -and (Get-AtribuicoesPosteriores -Versao '7.9.1').Contains('$Script:NomesModuloRede')) { $Script:ConstantesDivisaoT['25-Rede.ps1'] = @('$Script:NomesModuloRede') }
# 7.3.7+: a constante NOVA da 7.3.7 ($Script:FontesEquipamento, declarada "nova" em $Script:AtribuicoesPorVersao) fica na parte das
# leituras (27); a 27b e a 27c não têm constante. Sem a declaração, nada é aceito (D1 reprova a sobra)
if ((@($Script:AcrT.Partes) -contains '27-Equipamento-Leituras.ps1') -and (Get-AtribuicoesPosteriores -Versao '7.9.1').Contains('$Script:FontesEquipamento')) { $Script:ConstantesDivisaoT['27-Equipamento-Leituras.ps1'] = @('$Script:FontesEquipamento') }
$Script:NovasPostT = Get-FuncoesNovasPosteriores -Versao '7.9.1'
# 7.3.6+: nas partes que um release ACRESCENTOU (Get-AcrescimosContrato), a sobra aceita no D1 é só a das funções novas declaradas
# por ESSE release (não as de qualquer versão posterior à 7.9.1); contra uma árvore anterior a lista fica vazia e nada muda
$Script:NovasDaParteT = @{}
foreach ($rel in @($Script:AcrescimosPorRelease)) { foreach ($p in @($rel.Partes)) { if (@($Script:AcrT.Partes) -contains $p) {
    $Script:NovasDaParteT[$p] = @(if ($Script:FuncoesNovasPorVersao.Contains($rel.Id)) { @($Script:FuncoesNovasPorVersao[$rel.Id].Keys) }) } } }
# 8.0.0+: numa parte acrescentada por um release, também as funções novas declaradas por releases POSTERIORES a ele, quando a
# árvore testada é desse release posterior ou descende dele (a 8.0.0 acrescentou funções à 25, à 27, à 27b e à 27c); contra uma
# árvore anterior nada muda
foreach ($rel in @($Script:AcrescimosPorRelease)) { foreach ($p in @($rel.Partes)) { if ($Script:NovasDaParteT.ContainsKey($p)) {
    foreach ($v in @($Script:FuncoesNovasPorVersao.Keys)) {
        if ((Test-DeclaracaoPosterior -Candidata $v -Base $rel.Id) -and (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id $v)) {
            $Script:NovasDaParteT[$p] = @(@($Script:NovasDaParteT[$p]) + @($Script:FuncoesNovasPorVersao[$v].Keys)) } } } } }
$Script:MapaEfetivoT = [ordered]@{}
foreach ($k in $Script:MapaDivisaoT.Keys) { $Script:MapaEfetivoT[$k] = @($Script:MapaDivisaoT[$k] | Where-Object { -not $Script:EstruturaPostT.Movidas.Contains($_) }) }
foreach ($k in $Script:EstruturaPostT.ArquivosNovos.Keys) { if (-not $Script:MapaEfetivoT.Contains($k)) { $Script:MapaEfetivoT[$k] = @() } }
foreach ($fn in $Script:EstruturaPostT.Movidas.Keys) { $para = $Script:EstruturaPostT.Movidas[$fn].Para; $Script:MapaEfetivoT[$para] = @(@($Script:MapaEfetivoT[$para]) + $fn) }
# 8.0.0+: cada constante NOVA declarada com a parte ("nova (28b): …", $Script:AtribuicoesPorVersao) fica EXATAMENTE nessa parte
# (a do mapa efetivo cujo nome começa pelo código); só as declarações de releases que a árvore testada já alcançou
# (Test-ReleaseAtualDesde) — contra uma árvore anterior nada muda; constante sem declaração continua reprovando no D1
$atribPostT = Get-AtribuicoesPosteriores -Versao '7.9.1'
foreach ($c in @($atribPostT.Keys)) {
    $m = [regex]::Match("$($atribPostT[$c])", '^(?<v>[^:]+): nova \((?<p>[0-9]+[a-z]?)\)')
    if (-not $m.Success -or -not (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id $m.Groups['v'].Value)) { continue }
    $parteC = @($Script:MapaEfetivoT.Keys | Where-Object { $_ -like ($m.Groups['p'].Value + '-*') })
    if ($parteC.Count -eq 1) { $Script:ConstantesDivisaoT[$parteC[0]] = @(@(if ($Script:ConstantesDivisaoT.Contains($parteC[0])) { $Script:ConstantesDivisaoT[$parteC[0]] }) + $c) } }

# =============================================================================
if (Test-Grupo 'D') {
Write-Host ''; Write-Host '=== D — DIVISÃO DAS SEÇÕES 2, 10, 14 E 20 POR RESPONSABILIDADE ===' -ForegroundColor Cyan
$Script:DefT = Get-DefinicoesT
Test-Caso -Id 'D1' -Tipo Contrato 'Mapa da divisão: cada parte define EXATAMENTE as funções e constantes da sua responsabilidade (configuração: esquema/carga/coerência; perfis: seleção manual/backup/executor/atalhos; tela: primitivas/modelos/renderizadores/console/menus/configurações; relatório: snapshot/renderizadores) (7.3.6+: as quatro partes da Rede e Impressão só com as funções novas declaradas na 7.3.6; a 25-Rede com a constante nova $Script:NomesModuloRede e as outras três sem constante; 7.3.7+: as três partes do equipamento só com as funções novas da 7.3.7, a 27 com a constante nova $Script:FontesEquipamento e a 27b e a 27c sem constante)' {
    $ruim = @()
    foreach ($arq in $Script:MapaEfetivoT.Keys) {
        if (-not $Script:DefT.Contains($arq)) { $ruim += "$arq ausente"; continue }
        # 7.10 — sobra aceita SÓ se for função NOVA declarada (com motivo) por versão posterior
        $f = @($Script:DefT[$arq].Funcoes); $e = @($Script:MapaEfetivoT[$arq])
        $falta = @($e | Where-Object { $f -notcontains $_ })
        # 7.3.6+: numa parte acrescentada por um release, só as funções novas DESSE release (Get-AcrescimosContrato + Alteracoes-Declaradas)
        $sobra = @(if ($Script:NovasDaParteT.ContainsKey($arq)) { $f | Where-Object { $e -notcontains $_ -and $Script:NovasDaParteT[$arq] -notcontains $_ } }
                   else { $f | Where-Object { $e -notcontains $_ -and -not $Script:NovasPostT.Contains($_) } })
        if ($falta.Count -or $sobra.Count) { $ruim += ('{0}: faltam [{1}] sobram [{2}]' -f $arq, ($falta -join ','), ($sobra -join ',')) }
        $ce = @(if ($Script:ConstantesDivisaoT.Contains($arq)) { $Script:ConstantesDivisaoT[$arq] }); $ca = @($Script:DefT[$arq].Atribuicoes)
        if ((@($ce | Sort-Object) -join '|') -ne (@($ca | Sort-Object) -join '|')) { $ruim += ('{0}: constantes [{1}], esperado [{2}]' -f $arq, ($ca -join ','), ($ce -join ',')) }
    }
    if ($ruim.Count) { Write-Host ('      {0}' -f (($ruim | Select-Object -First 6) -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'D2' -Tipo Contrato 'Tamanho e completude: os arquivos antigos (10-Selecao-Backup-Exclusao, 14-Interfaces) não existem mais; as 15 partes somam as 116 funções das quatro seções; nenhuma parte passa de 600 linhas' {
    $antigos = @($Script:ArquivosAntigosT | Where-Object { $Script:DefT.Contains($_) })
    # 7.10 — as partes do mapa EFETIVO (as 15 da 7.9.1 + os arquivos novos declarados) somam as 116 funções da 7.9.1 mais as
    # NOVAS declaradas que estão nelas; o teto de 600 linhas vale para TODAS (inclusive as novas)
    $tot = 0; $novasAqui = 0; $grandes = @()
    foreach ($arq in $Script:MapaEfetivoT.Keys) {
        if (-not $Script:DefT.Contains($arq)) { continue }
        $tot += @($Script:DefT[$arq].Funcoes).Count
        $novasAqui += @($Script:DefT[$arq].Funcoes | Where-Object { $Script:NovasPostT.Contains($_) }).Count
        if ($Script:DefT[$arq].Linhas -gt 600) { $grandes += ('{0} ({1})' -f $arq, $Script:DefT[$arq].Linhas) }
    }
    $presentes = @($Script:MapaDivisaoT.Keys | Where-Object { $Script:DefT.Contains($_) }).Count
    # 8.0.0+: a DIVISÃO por tamanho moveu para partes novas (do mapa efetivo) funções de partes que NÃO são do mapa (03, 08, 09,
    # 11, 12, 13, 23 …): elas entram na soma pelo que foi DECLARADO (EstruturaPorVersao, Movidas); as que saíssem do mapa, saem.
    # As NOVAS posteriores à 7.9.1 já contam em $novasAqui (onde estão agora): a movida que também é nova (a 03 tinha três,
    # novas da 7.12.0, da 7.3.2 e da 7.3.3) não conta de novo
    $entram = @($Script:EstruturaPostT.Movidas.Keys | Where-Object { -not $Script:NovasPostT.Contains($_) -and -not $Script:MapaEfetivoT.Contains("$($Script:EstruturaPostT.Movidas[$_].De)") -and $Script:MapaEfetivoT.Contains("$($Script:EstruturaPostT.Movidas[$_].Para)") }).Count
    $saem = @($Script:EstruturaPostT.Movidas.Keys | Where-Object { -not $Script:NovasPostT.Contains($_) -and $Script:MapaEfetivoT.Contains("$($Script:EstruturaPostT.Movidas[$_].De)") -and -not $Script:MapaEfetivoT.Contains("$($Script:EstruturaPostT.Movidas[$_].Para)") }).Count
    $novosArq = @($Script:EstruturaPostT.ArquivosNovos.Keys | Where-Object { $Script:DefT.Contains($_) }).Count
    if ($antigos.Count -or $grandes.Count -or $tot -ne (116 + $novasAqui + $entram - $saem)) { Write-Host ('      antigos: {0} | grandes: {1} | funções: {2} (116 + {3} novas declaradas + {6} movidas para dentro - {7} para fora) | partes: {4} + {5} novas' -f ($antigos -join ','), ($grandes -join ','), $tot, $novasAqui, $presentes, $novosArq, $entram, $saem) -ForegroundColor Yellow }
    ($antigos.Count -eq 0) -and ($grandes.Count -eq 0) -and ($tot -eq (116 + $novasAqui + $entram - $saem)) -and ($presentes -eq 15) -and ($novosArq -eq $Script:EstruturaPostT.ArquivosNovos.Count) }
Test-Caso -Id 'D3' -Tipo Contrato 'Camadas PURAS da tela: 14-Tela-Primitivas, 14b-Tela-Modelos e 14c-Tela-Renderizadores só têm funções de $Script:FuncoesPurasTela, todas sem impureza (parser); nenhuma função pura ficou nas partes de console, menus e configurações (14d–14f)' {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $atrib = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$Script:FuncoesPurasTela' }, $true) | Select-Object -First 1
    $puras = @(if ($atrib) { $atrib.Right.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value } })
    $permitidos = @($puras) + @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'New-Object', 'Format-Bytes')   # a mesma lista do Test-Pacote (PUREZA)
    $ruim = @()
    foreach ($arq in '14-Tela-Primitivas.ps1', '14b-Tela-Modelos.ps1', '14c-Tela-Renderizadores.ps1') {
        if (-not $Script:DefT.Contains($arq)) { $ruim += "$arq ausente"; continue }
        foreach ($n in $Script:DefT[$arq].Funcoes) {
            if ($puras -notcontains $n) { $ruim += "$arq/$n fora da lista de puras"; continue }
            $f = $Script:DefT[$arq].Ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $false)
            $ruim += @(Get-ImpurezasFuncao -Funcao $f -Permitidos $permitidos | ForEach-Object { "$n -> $_" })
        }
    }
    foreach ($arq in '14d-Tela-Console.ps1', '14e-Menus.ps1', '14f-Tela-Configuracoes.ps1') {
        if (-not $Script:DefT.Contains($arq)) { $ruim += "$arq ausente"; continue }
        $ruim += @($Script:DefT[$arq].Funcoes | Where-Object { $puras -contains $_ } | ForEach-Object { "$arq/$_ é pura (deveria estar em 14/14b/14c)" })
    }
    if ($ruim.Count) { Write-Host ('      {0}' -f (($ruim | Select-Object -First 6) -join ' | ')) -ForegroundColor Yellow }
    ($ruim.Count -eq 0) -and ($puras.Count -ge 89) }   # 89 = tamanho da lista na 7.9.0
Test-Caso -Id 'D4' -Tipo Contrato 'Definição ÚNICA e carga sem efeito: nenhuma função é definida em mais de um arquivo do módulo; as 15 partes só têm funções e atribuições sem comando; nenhum erro de parser' {
    $cont = @{}
    foreach ($arq in $Script:DefT.Keys) { foreach ($n in $Script:DefT[$arq].Funcoes) { $cont[$n] = 1 + [int]$cont[$n] } }
    $dup = @($cont.Keys | Where-Object { $cont[$_] -gt 1 })
    $efeito = @(); $erros = 0
    foreach ($arq in $Script:MapaDivisaoT.Keys) { if ($Script:DefT.Contains($arq)) { $efeito += @($Script:DefT[$arq].ComEfeito | ForEach-Object { "${arq}: $_" }) } }
    foreach ($arq in $Script:DefT.Keys) { $erros += $Script:DefT[$arq].Erros }
    if ($dup.Count -or $efeito.Count -or $erros) { Write-Host ('      duplicadas: {0} | com efeito: {1} | erros: {2}' -f ($dup -join ','), ($efeito -join ' / '), $erros) -ForegroundColor Yellow }
    ($dup.Count -eq 0) -and ($efeito.Count -eq 0) -and ($erros -eq 0) -and ($cont.Count -ge 400) }
Test-Caso -Id 'D5' -Tipo Contrato 'Ordem de carga: partes de cada seção logo depois da principal (02 -> 02b -> 02c; 10c -> 10d -> 10e -> 10f; 14 -> 14b … 14f; 20 -> 20b), 20 logo depois do 19, 21–23 por último; FONTE: .psm1 = FileList = disco (7.3.6+: 21–23 e, logo depois delas, 25-Rede, 25b-Rede-Acoes-Tela, 26-Impressao e 26b-Impressao-Acoes, por último — 43 partes)' {
    $o = @(Get-OrdemCargaT); $i = { param($n) [Array]::IndexOf($o, $n) }
    $seq = { param([string[]]$Nomes) $ok = $true; for ($k = 1; $k -lt $Nomes.Count; $k++) { if ((& $i $Nomes[$k]) -lt 0 -or (& $i $Nomes[$k]) -ne (& $i $Nomes[$k - 1]) + 1) { $ok = $false } }; $ok }
    $res = [ordered]@{
        config = (& $seq @('02-Configuracao.ps1', '02b-Configuracao-Carga.ps1', '02c-Configuracao-Coerencia.ps1'))
        perfis = ((& $i '10-Selecao-Usuarios.ps1') -ge 0) -and ((& $i '10-Selecao-Usuarios.ps1') -lt (& $i '10b-Politica-AD9Meses.ps1')) -and (& $seq @('10b-Politica-AD9Meses.ps1', '10c-Decisao-Unica.ps1', '10d-Backup-Perfil.ps1', '10e-Executor-Exclusao.ps1', '10f-Atalhos-Perfis.ps1'))
        tela   = (& $seq @('14-Tela-Primitivas.ps1', '14b-Tela-Modelos.ps1', '14c-Tela-Renderizadores.ps1', '14d-Tela-Console.ps1', '14e-Menus.ps1', '14f-Tela-Configuracoes.ps1'))
        relat  = (& $seq @('19-Telemetria.ps1', '20-Snapshot-Relatorio.ps1', '20b-Relatorio-Renderizadores.ps1'))
        # 7.3.6+: depois de 21–23 vêm, por último, as partes que os releases seguintes acrescentaram, na ordem declarada; antes, 21–23
        ultimos = ((@($o | Select-Object -Last (3 + @($Script:AcrT.Partes).Count)) -join '|') -ceq ((@('21-Presenca-AD.ps1', '22-Inventario-Perfis.ps1', '23-Selecao-SemBackup.ps1') + @($Script:AcrT.Partes)) -join '|'))
        antigos = (@($Script:ArquivosAntigosT | Where-Object { $o -contains $_ }).Count -eq 0)
        # 7.10 — arquivos novos declarados, cada um logo depois do declarado (10f -> 10g -> 10h; 14f -> 14g)
        novos  = (@($Script:EstruturaPostT.ArquivosNovos.Keys | Where-Object { (& $i $_) -lt 0 -or (& $i $_) -ne (& $i $Script:EstruturaPostT.ArquivosNovos[$_].Depois) + 1 }).Count -eq 0)
        total  = ($o.Count -eq (36 + $Script:EstruturaPostT.ArquivosNovos.Count))
    }
    $dirPriv = Join-Path (Split-Path $Script:Psm1T) 'Privado'
    if ([IO.Directory]::Exists($dirPriv)) {
        $m = Get-ManifestoT
        $lista = @(@($m.FileList) | Where-Object { $_ -like 'Privado\*' } | ForEach-Object { $_.Substring(8) })
        $disco = @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $dirPriv -Filter '*.ps1' | ForEach-Object { $_.Name } | Sort-Object)
        $res.fonte = (($o -join '|') -ceq ($lista -join '|')) -and ((@($o | Sort-Object) -join '|') -ceq ($disco -join '|'))
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0} | ordem: {1}' -f ($f -join ', '), ($o -join ',')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
}

# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.9.0 (ALTERAÇÕES DECLARADAS) ===' -ForegroundColor Cyan
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
$Script:AlteracoesDeclaradas = $Script:AlteracoesDeclaradasPorVersao['7.9.1']
# constantes (atribuições de primeiro nível) alteradas DE PROPÓSITO na 7.9.1
$Script:AtribuicoesAlteradasT = [ordered]@{ '$Script:Versao' = 'versão do pacote: 7.9.1' }
$Script:ImpressaoT = $null
$arqImp = Join-Path $raizTestes 'impressao-funcoes-v7.9.0.json'
if ([IO.File]::Exists($arqImp)) { $Script:ImpressaoT = [IO.File]::ReadAllText($arqImp) | ConvertFrom-Json }
function Get-TextosFuncoesT {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $h = @{}; foreach ($f in $ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { $h[$f.Name] = $f.Extent.Text }
    return $h }
function Get-TextosAtribuicoesT {
    $h = [ordered]@{}
    foreach ($arq in (Get-ArquivosFuncoesModulo -Caminho $ScriptPath)) {
        $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseFile($arq, [ref]$tk, [ref]$er)
        foreach ($s in $a.EndBlock.Statements) {
            if ($s -isnot [System.Management.Automation.Language.AssignmentStatementAst]) { continue }
            $k = $s.Left.Extent.Text
            if ($h.Contains($k)) { $h[$k] += "`n" + $s.Extent.Text } else { $h[$k] = $s.Extent.Text }
        }
    }
    return $h }
Test-Caso -Id 'V1' -Tipo Contrato 'PARIDADE com a 7.9.0: toda função existe e tem o MESMO texto (a divisão só move), salvo as alterações declaradas (e justificadas) da 7.9.1' {
    if (-not $Script:ImpressaoT -or -not $Script:AlteracoesDeclaradas) { return $false }
    $atual = Get-TextosFuncoesT; $faltam = @(); $mudaram = @()
    foreach ($p in $Script:ImpressaoT.Funcoes.PSObject.Properties) {
        if (-not $atual.ContainsKey($p.Name)) { $faltam += $p.Name; continue }
        if ((Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name }
    }
    $posteriores = Get-AlteracoesPosteriores -Versao '7.9.1'
    $naoDecl = @($mudaram | Where-Object { -not $Script:AlteracoesDeclaradas.Contains($_) -and -not $posteriores.Contains($_) })
    $semMud = @($Script:AlteracoesDeclaradas.Keys | Where-Object { $mudaram -notcontains $_ })
    if ($faltam.Count -or $naoDecl.Count -or $semMud.Count) { Write-Host ("      faltam: {0} | mudaram sem declaração: {1} | declaradas sem mudança: {2}" -f ($faltam -join ','), ($naoDecl -join ','), ($semMud -join ',')) -ForegroundColor Yellow }
    ($faltam.Count -eq 0) -and ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) -and (@($Script:ImpressaoT.Funcoes.PSObject.Properties).Count -eq 404) }
Test-Caso -Id 'V2' -Tipo Contrato 'Declarações da 7.9.1: cada uma com motivo e só de funções da 7.9.0; NENHUMA função nova da 7.9.1 e nenhuma removida (7.10: só as novas DECLARADAS por versões posteriores)' {
    if (-not $Script:ImpressaoT -or -not $Script:AlteracoesDeclaradas) { return $false }
    $antigas = @($Script:ImpressaoT.Funcoes.PSObject.Properties | ForEach-Object { $_.Name })
    $semMotivo = @($Script:AlteracoesDeclaradas.Keys | Where-Object { -not "$($Script:AlteracoesDeclaradas[$_])".Trim() })
    $novasDecl = @($Script:AlteracoesDeclaradas.Keys | Where-Object { $antigas -notcontains $_ })
    $atuais = @((Get-TextosFuncoesT).Keys)
    # 7.10 — funções novas DECLARADAS (com motivo) por versões posteriores são aceitas; qualquer outra nova continua reprovando
    $novasPost = Get-FuncoesNovasPosteriores -Versao '7.9.1'
    $novas = @($atuais | Where-Object { $antigas -notcontains $_ -and -not $novasPost.Contains($_) }); $removidas = @($antigas | Where-Object { $atuais -notcontains $_ })
    if ($semMotivo.Count -or $novasDecl.Count -or $novas.Count -or $removidas.Count) { Write-Host ("      sem motivo: {0} | declaradas inexistentes: {1} | novas: {2} | removidas: {3}" -f ($semMotivo -join ','), ($novasDecl -join ','), ($novas -join ','), ($removidas -join ',')) -ForegroundColor Yellow }
    ($semMotivo.Count -eq 0) -and ($novasDecl.Count -eq 0) -and ($novas.Count -eq 0) -and ($removidas.Count -eq 0) -and ($Script:AlteracoesDeclaradas.Count -ge 1) }
Test-Caso -Id 'V3' -Tipo Contrato 'Constantes do módulo (atribuições de primeiro nível, 93 na 7.9.0) com o MESMO texto depois da troca de arquivo, salvo as declaradas ($Script:Versao; 7.10: e as das versões posteriores)' {
    if (-not $Script:ImpressaoT -or -not $Script:ImpressaoT.PSObject.Properties['Atribuicoes']) { return $false }
    $atual = Get-TextosAtribuicoesT; $faltam = @(); $mudaram = @()
    foreach ($p in $Script:ImpressaoT.Atribuicoes.PSObject.Properties) {
        if (-not $atual.Contains($p.Name)) { $faltam += $p.Name; continue }
        if ((Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name }
    }
    $atrPost = Get-AtribuicoesPosteriores -Versao '7.9.1'
    $naoDecl = @($mudaram | Where-Object { -not $Script:AtribuicoesAlteradasT.Contains($_) -and -not $atrPost.Contains($_) })
    # a declarada da 7.9.1 ($Script:Versao) também muda na 7.10: "sem mudança" só reprova se nenhuma versão a alterou
    $semMud = @($Script:AtribuicoesAlteradasT.Keys | Where-Object { $mudaram -notcontains $_ })
    if ($faltam.Count -or $naoDecl.Count -or $semMud.Count) { Write-Host ("      faltam: {0} | mudaram sem declaração: {1} | declaradas sem mudança: {2}" -f ($faltam -join ','), ($naoDecl -join ','), ($semMud -join ',')) -ForegroundColor Yellow }
    ($faltam.Count -eq 0) -and ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) -and (@($Script:ImpressaoT.Atribuicoes.PSObject.Properties).Count -eq 93) }
}

# =============================================================================
if (Test-Grupo 'E') {
Write-Host ''; Write-Host '=== E — A10 COMPLEMENTAR: REVALIDAÇÃO, FALHA E RESULTADO PARCIAL NO EXECUTOR ===' -ForegroundColor Cyan
# um alvo de domínio com 400 dias (ramo 364), avaliado e AUTORIZADO; depois o mundo muda e o executor é chamado
function New-AlvoRevT {
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400
    Set-CenarioSel -Perfis @($Script:PerfilA)
    $p = Get-PlanoSelT
    return (Get-ItemT $p $SID_A) }
function Invoke-ExecutorT { param($Alvo) & { Remove-UserProfileControlled -Usuario (Get-UsuarioT $Alvo) -Dias 0 -Politica 'SemBackupSelecao' -Decisao $Alvo.Decisao } 6> $null }
Test-Caso -Id 'E1' -Tipo Reproducao 'A10: SERVIÇO/tarefa novo do SID entre a seleção e a execução => [DEPENDENCIA] na revalidação, alvo abortado, zero remoção' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoRevT
    $Script:DepsT = New-DepsT -PorSid @{ $SID_A = @('serviço AgenteFolha (StartName)') }
    $ok = Invoke-ExecutorT $alvo
    Show-DiagT (($alvo.Estado -eq 'Autorizado') -and ($ok -eq $false) -and ((Get-Mut) -eq 0) -and ($Script:Stats.UsuariosAbortados -eq 1) -and ((Get-LogJ) -match 'ABORTADO na revalidação: \[DEPENDENCIA\]')) }
Test-Caso -Id 'E2' -Tipo Reproducao 'A10: CAMINHO do perfil mudou no provedor (mesmo SID, outra pasta) => abortado "o caminho do perfil mudou", zero remoção; nenhuma das duas pastas é tocada' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoRevT
    $velho = $Script:PerfilA.LocalPath; $novo = Join-Path $Script:RaizPerfis 'maria.EMPRESA.NOVO'
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $novo -Force | Out-Null
    $Script:PerfilA.LocalPath = $novo
    $ok = Invoke-ExecutorT $alvo
    Show-DiagT (($alvo.Estado -eq 'Autorizado') -and ($ok -eq $false) -and ((Get-Mut) -eq 0) -and ($Script:Stats.UsuariosAbortados -eq 1) -and ((Get-LogJ) -match 'o caminho do perfil mudou') -and
               (Microsoft.PowerShell.Management\Test-Path -LiteralPath $velho) -and (Microsoft.PowerShell.Management\Test-Path -LiteralPath $novo)) }
Test-Caso -Id 'E3' -Tipo Reproducao 'A10: IDENTIDADE mudou — o perfil sumiu do provedor; o SID passou a ser de OUTRO tipo (conta da máquina) => abortado nos dois casos, zero remoção' {
    if (-not $Script:Tem79) { return $false }
    $res = [ordered]@{}
    $alvo = New-AlvoRevT
    [void]$Script:PerfisT.Remove($Script:PerfilA)
    $ok = Invoke-ExecutorT $alvo
    $res.sumiu = ($ok -eq $false) -and ((Get-Mut) -eq 0) -and ((Get-LogJ) -match 'perfil não existe mais')
    $alvo = New-AlvoRevT
    Set-Mock 'Get-MachineSid' { $DOM }   # o SID do alvo passa a ser da MÁQUINA: tipo de identidade diferente do confirmado
    $ok = Invoke-ExecutorT $alvo
    $res.tipo = ($ok -eq $false) -and ((Get-Mut) -eq 0) -and ((Get-LogJ) -match 'tipo de identidade mudou')
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      falhou: {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'E4' -Tipo Reproducao 'A10: FALHA da remoção oficial (o provedor recusa) => fallback controlado tentado, pós-condição NÃO confirmada => "Falha"; o outro alvo removido; status PARCIAL; os dois resultados no log com o MESMO OperationId' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT; $Script:FalhaRemocaoT = @($SID_A)
    $e = Invoke-SelecaoT -Respostas @('C', 'EXCLUIR 2')
    $s = $Script:Estado.SelecaoSemBackup; $p = $s.Plano; $a = Get-ItemT $p $SID_A; $l = Get-ItemT $p $SID_L
    $linhas = @($Script:Log | Where-Object { $_ -match ('SELECAO-RESULTADO \| ' + [regex]::Escape("$($s.OperationId)") + ' \|') })
    Show-DiagT (($null -eq $e) -and ("$($a.Acao)" -like 'Falha*') -and ($l.Acao -eq 'Removido') -and ($p.Contadores.Falhas -eq 1) -and ($p.Contadores.Removidos -eq 1) -and
               ($Script:Modulos[$Script:NomeModuloSelecaoSemBackup] -eq 'PARCIAL') -and ($linhas.Count -eq 2) -and ((Get-Chamadas 'MUT:Fallback') -eq 1) -and ((Get-Chamadas 'MUT:Remove-LocalUser:*') -eq 0) -and
               ($a.PosCondicao) -and ($a.PosCondicao.Completa -eq $false) -and (Microsoft.PowerShell.Management\Test-Path -LiteralPath $Script:PerfilA.LocalPath)) }
Test-Caso -Id 'E5' -Tipo Reproducao 'A10: PARCIAL por aborto — processo NOVO do 1º alvo na revalidação (nenhum processo encerrado) => "Abortado na revalidação"; o 2º removido; status PARCIAL; abortado e removido registrados' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT
    Set-Mock 'Get-ProcessosPorSid' { param($Sid) Add-Chamada "Processos:$Sid"; $l = @(if ($Sid -eq $SID_A) { [pscustomobject]@{ Nome = 'explorer.exe'; ProcessId = 4321 } }); [pscustomobject]@{ Confiavel = $true; Processos = $l; Erro = $null } }
    $e = Invoke-SelecaoT -Respostas @('C', 'EXCLUIR 2')
    $s = $Script:Estado.SelecaoSemBackup; $p = $s.Plano; $a = Get-ItemT $p $SID_A; $l = Get-ItemT $p $SID_L
    $linhas = @($Script:Log | Where-Object { $_ -match ('SELECAO-RESULTADO \| ' + [regex]::Escape("$($s.OperationId)") + ' \|') })
    Show-DiagT (($null -eq $e) -and ($a.Acao -eq 'Abortado na revalidação') -and ($l.Acao -eq 'Removido') -and ($p.Contadores.Abortados -eq 1) -and ($p.Contadores.Removidos -eq 1) -and
               ($Script:Modulos[$Script:NomeModuloSelecaoSemBackup] -eq 'PARCIAL') -and ($linhas.Count -eq 2) -and ((Get-Chamadas 'MUT:Stop-Process') -eq 0) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_A") -eq 0)) }
Test-Caso -Id 'E6' -Tipo Reproducao 'A10: FALHA TOTAL — o provedor recusa os dois alvos => status FALHOU (nenhum sucesso declarado), zero perfis excluídos nas métricas, um resultado por alvo' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT; $Script:FalhaRemocaoT = @($SID_A, $SID_L)
    $e = Invoke-SelecaoT -Respostas @('C', 'EXCLUIR 2')
    $s = $Script:Estado.SelecaoSemBackup; $p = $s.Plano
    $linhas = @($Script:Log | Where-Object { $_ -match ('SELECAO-RESULTADO \| ' + [regex]::Escape("$($s.OperationId)") + ' \|') })
    Show-DiagT (($null -eq $e) -and ($p.Contadores.Falhas -eq 2) -and ($p.Contadores.Removidos -eq 0) -and ($Script:Modulos[$Script:NomeModuloSelecaoSemBackup] -eq 'FALHOU') -and
               ($Script:Stats.UsuariosExcluidos -eq 0) -and ($linhas.Count -eq 2) -and ((Get-Chamadas 'MUT:Remove-LocalUser:*') -eq 0)) }
}

# =============================================================================
if (Test-Grupo 'C') {
Write-Host ''; Write-Host '=== C — CONFIGURAÇÃO ANTIGA: O config.json REAL DA 7.8.0 ===' -ForegroundColor Cyan
# Config\config.json da 7.8.0 — bytes exatos (o arquivo tem quebras de linha mistas), conferidos por SHA-256
$Script:Cfg78Sha = '1C86222A6FF897D01BABFB34B7D4C8CD61D0F2A8A6163D8E5ACC499C774FF2CD'
$Script:Cfg78B64 = (@(
    'ewogICJfZXNxdWVtYSI6ICJNYW51dGVuY2FvIFdpbmRvd3MgVW5pZmljYWRhIHY3LjguMCAtIHRvZGFzIGFzIGNoYXZlcyBhYmFpeG8gc2FvIGVmZXRpdmFt',
    'ZW50ZSBjb25zdW1pZGFzIHBlbG8gY29kaWdvLiBCb29sZWFub3MgcHJlY2lzYW0gc2VyIHRydWUvZmFsc2UgU0VNIGFzcGFzOyBudW1lcm9zIHNlbSBhc3Bh',
    'czsgbGlzdGFzIGVtIGNvbGNoZXRlcy4gQ2hhdmUgZGVzY29uaGVjaWRhID0gRVJSTyBubyBtb2RvIENvcnBvcmF0aXZvIChmYWlsLWNsb3NlZCkgZSBBVklT',
    'TyBub3MgZGVtYWlzLiBPcyB2YWxvcmVzIGRlc3RlIGFycXVpdm8gc2FvIElHVUFJUyBhb3MgcGFkcm9lcyBpbnRlcm5vcyAoY29uZmlnIGF1c2VudGUgPSBt',
    'ZXNtbyBjb21wb3J0YW1lbnRvKS4iLAoKICAiX3ZlcnNhbyI6ICI3LjU6IFZlcnNhb0NvbmZpZz0yIGUgbyBmb3JtYXRvIGF0dWFsLiBBcnF1aXZvIFNFTSBW',
    'ZXJzYW9Db25maWcgZSB0cmF0YWRvIGNvbW8gY29uZmlndXJhY2FvIGFudGVyaW9yIGEgNy41OiBkaWFnbm9zdGljbywgbGltcGV6YSBlIGF2YWxpYWNhbyBm',
    'dW5jaW9uYW0sIG1hcyBhcyBleGNsdXNvZXMgZGUgcGVyZmlzIGZpY2FtIEJMT1FVRUFEQVMgW01JR1JBQ0FPXSAoY29uZmlndXJhY2FvIGFudGlnYSBuYW8g',
    'ZSBjb25zZW50aW1lbnRvKS4gQ2hhdmVzIGxlZ2FkYXMgKERpYXNJbmF0aXZpZGFkZSwgQ3JpYXJCYWNrdXBQZXJmaWwsIEV4Y2x1aXJJbmF0aXZvczM2NVNl',
    'bUJhY2t1cCwgUGVybWl0aXJSZW1vdmVyUGVyZmlzSW5hdGl2b3NBRCwgUGVyZmlzSW5hdGl2b3NBRFNlbUJhY2t1cCkgc2FvIGFjZWl0YXMgY29tIGF2aXNv',
    'IGUgbmFvIGF1dG9yaXphbSBuYWRhOyBjb20gdmFsb3IgYW50aWdvIChEaWFzSW5hdGl2aWRhZGUgZGlmZXJlbnRlIGRlIDE4MCwgUGVyZmlzSW5hdGl2b3NB',
    'RFNlbUJhY2t1cD1mYWxzZSkgQkxPUVVFSUFNIGEgcmVncmEgY29ycmVzcG9uZGVudGUgW01JR1JBQ0FPXSBhdGUgc2VyZW0gcmVtb3ZpZGFzLiBFc3F1ZW1h',
    'IHBhcmEgZWRpdG9yZXM6IENvbmZpZ1xcY29uZmlnLnNjaGVtYS5qc29uLiIsCiAgIlZlcnNhb0NvbmZpZyI6IDIsCgogICJfbGltcGV6YSI6ICI3LjQuMDog',
    'TGltcGFyUHJlZmV0Y2ggdm9sdG91IGEgRkFMU0UgcG9yIHBhZHJhbyAobmFvIGUgcmVjb21lbmRhZG8gY29tbyByb3RpbmE7IG8gV2luZG93cyByZWNyaWEg',
    'byBjYWNoZSBlIGEgcHJpbWVpcmEgYWJlcnR1cmEgZGUgY2FkYSBhcGxpY2F0aXZvIGZpY2EgbWFpcyBsZW50YSkuIENvbnRpbnVhIGRpc3Bvbml2ZWwgY29t',
    'byBvcHQtaW4uIiwKICAiTGltcGFyV2luZG93c1RlbXAiOiB0cnVlLAogICJMaW1wYXJQcmVmZXRjaCI6IGZhbHNlLAogICJMaW1wYXJVc2VyVGVtcCI6IHRy',
    'dWUsCiAgIklkYWRlTWluaW1hQXJxdWl2b0hvcmFzIjogMCwKICAiUHJvZnVuZGlkYWRlTWF4aW1hIjogMTIsCgogICJfbmF2ZWdhZG9yZXMiOiAiQ2hyb21l',
    'LCBFZGdlIGUgRmlyZWZveCBtYW50ZW0gY2hhdmVzIHByb3ByaWFzIChjb21wYXRpYmlsaWRhZGUgNy4xLngpLiBPcyBkZW1haXMgZW50cmFtIHBlbG8gY2F0',
    'YWxvZ28sIHNvbWVudGUgQ0FDSEUgLSBzZW5oYXMsIGNvb2tpZXMsIGZhdm9yaXRvcywgaGlzdG9yaWNvLCBleHRlbnNvZXMgZSBzZXNzb2VzIG51bmNhIHNh',
    'byB0b2NhZG9zLiBWYWxvcmVzIGFjZWl0b3M6IEJyYXZlLCBPcGVyYSwgT3BlcmFHWCwgVml2YWxkaSwgQ2hyb21pdW0sIFlhbmRleCwgV2F0ZXJmb3gsIExp',
    'YnJlV29sZiwgUGFsZU1vb24sIFRvckJyb3dzZXIsIEF2YXN0U2VjdXJlLCBBVkdTZWN1cmUuIiwKICAiTGltcGFyQ2hyb21lIjogdHJ1ZSwKICAiTGltcGFy',
    'RWRnZSI6IHRydWUsCiAgIkxpbXBhckZpcmVmb3giOiB0cnVlLAogICJMaW1wYXJPdXRyb3NOYXZlZ2Fkb3JlcyI6IHRydWUsCiAgIk5hdmVnYWRvcmVzQWRp',
    'Y2lvbmFpc0hhYmlsaXRhZG9zIjogWwogICAgIkJyYXZlIiwKICAgICJPcGVyYSIsCiAgICAiT3BlcmFHWCIsCiAgICAiVml2YWxkaSIsCiAgICAiQ2hyb21p',
    'dW0iLAogICAgIllhbmRleCIsCiAgICAiV2F0ZXJmb3giLAogICAgIkxpYnJlV29sZiIsCiAgICAiUGFsZU1vb24iLAogICAgIlRvckJyb3dzZXIiLAogICAg',
    'IkF2YXN0U2VjdXJlIiwKICAgICJBVkdTZWN1cmUiCiAgXSwKICAiSWdub3Jhck5hdmVnYWRvcmVzRW1Vc28iOiB0cnVlLAoKICAiX3BvcnRhdGVpcyI6ICJO',
    'YXZlZ2Fkb3JlcyBwb3J0YXRlaXMgTlVOQ0Egc2FvIGRlc2NvYmVydG9zIHBvciB2YXJyZWR1cmEuIFRvckJyb3dzZXIgYXBhcmVjZSBlbSBOYXZlZ2Fkb3Jl',
    'c0FkaWNpb25haXNIYWJpbGl0YWRvcywgbWFzIGEgdHJhdmEgUkVBTCBkZSBhdGl2YWNhbyBlIGEgcmFpeiBleHBsaWNpdGE6IGNvbSBhcyBkdWFzIGxpc3Rh',
    'cyBhYmFpeG8gdmF6aWFzLCBlbGUgbmFvIGUgcHJvY3VyYWRvIG5lbSBsaW1wby4gUHJlZmlyYSBvIGZvcm1hdG8gZXN0cnV0dXJhZG8gTmF2ZWdhZG9yZXNQ',
    'b3J0YXRlaXNDb25maWd1cmFkb3MuIFJhaXplc05hdmVnYWRvcmVzUG9ydGF0ZWlzIGNvbnRpbnVhIGFjZWl0byBjb21vIGZvcm1hdG8gbGVnYWRvLiIsCiAg',
    'Ik5hdmVnYWRvcmVzUG9ydGF0ZWlzQ29uZmlndXJhZG9zIjogW10sCiAgIlJhaXplc05hdmVnYWRvcmVzUG9ydGF0ZWlzIjogW10sCgogICJfYXZhbmNhZG9f',
    'ZGFkb3NfcGVzc29haXMiOiAiU29tZW50ZSBGaXJlZm94LiBwbGFjZXMuc3FsaXRlIGNvbnRlbSBISVNUT1JJQ08gZSBGQVZPUklUT1M7IGNvb2tpZXMuc3Fs',
    'aXRlIGVuY2VycmEgc2Vzc29lcyBhYmVydGFzLiBTZW5oYXMgKGxvZ2lucy5qc29uL2tleTQuZGIpIE5VTkNBIHNhbyByZW1vdmlkYXMuIEV4aWdlIGNvbmZp',
    'cm1hY2FvIGRpZ2l0YWRhLCBuYW8gcm9kYSBjb20gbyBGaXJlZm94IGFiZXJ0bywgbnVuY2EgZW0gbW9kbyBDb3Jwb3JhdGl2byBlIG51bmNhIGZheiBwYXJ0',
    'ZSBkZSAnVHVkbycuIiwKICAiTGltcGFyRGFkb3NQZXNzb2Fpc0ZpcmVmb3giOiBmYWxzZSwKCiAgIl9hdmFuY2Fkb19wZXJmaXMiOiAiRXhjbHVpckNvbnRh',
    'c0xvY2FpcyBlIGEgVFJBVkEgR0xPQkFMIGRlIFRPREFTIGFzIGV4Y2x1c29lcyAoc2VsZWNhbyBhc3Npc3RpZGEgRSBwb2xpdGljYSBhdXRvbWF0aWNhIGRl',
    'IDM2NSBkaWFzKTogY29tIGZhbHNlLCBuZW5odW1hIGNvbnRhL3BlcmZpbCBlIGV4Y2x1aWRvIGVtIG5lbmh1bSBtb2RvLiBEb21pbmlvL0VudHJhSUQgcmVt',
    'b3ZlbSBTT01FTlRFIG8gcGVyZmlsIGxvY2FsIGUgZXhpZ2VtIGFzIHBlcm1pc3NvZXMgYWJhaXhvIGVtIFFVQUxRVUVSIHBvbGl0aWNhLiBBZG1pbmlzdHJh',
    'ZG9yZXMgTkFPIHBvc3N1ZW0gY2hhdmU6IHNhbyBzZW1wcmUgcHJvdGVnaWRvcywgaW5jbHVzaXZlIHBvciBncnVwbyBhbmluaGFkby4iLAogICJFeGNsdWly',
    'Q29udGFzTG9jYWlzIjogZmFsc2UsCiAgIlBlcm1pdGlyUmVtb3ZlclBlcmZpbERvbWluaW8iOiBmYWxzZSwKICAiUGVybWl0aXJSZW1vdmVyUGVyZmlsRW50',
    'cmFJRCI6IGZhbHNlLAogICJQZXJtaXRpclJlbW92ZXJDb250YUxvY2FsIjogZmFsc2UsCiAgIkZvcmNhckVuY2VycmFtZW50b1Byb2Nlc3NvcyI6IGZhbHNl',
    'LAoKICAiX2JhY2t1cCI6ICI3LjU6IG8gYmFja3VwIGUgZGVjaWRpZG8gcGVsYSBSRUdSQSBlZmV0aXZhOiBMb2NhbCA+MTgwIGRpYXMgU0VNUFJFIGNvbSBi',
    'YWNrdXAgdmVyaWZpY2FkbyAocGFzdGEgcHJvdmlzb3JpYSAucGFyY2lhbCwgbWFuaWZlc3RvIEpTT04gY29tIGhhc2ggbm8gbG9nOyBlc3BhY28gZGVzY29u',
    'aGVjaWRvLCBhcnF1aXZvcyBzbyBuYSBudXZlbSBvdSBFRlMgYmxvcXVlaWFtKTsgQUQgPjkgbWVzZXMgZSBMb2NhbCA+MzY1IGRpYXMgTlVOQ0EgZmF6ZW0g',
    'YmFja3VwLiBEZXN0aW5vQmFja3VwIGUgb2JyaWdhdG9yaW8gcGFyYSBhIExvY2FsID4xODAgZGlhcy4gVmVyaWZpY2FySW50ZWdyaWRhZGVCYWNrdXBQb3JI',
    'YXNoIGFkaWNpb25hIFNIQS0yNTYgZGUgdG9kb3Mgb3MgYXJxdWl2b3MgKG1haXMgbGVudG8pLiIsDQogICJEZXN0aW5vQmFja3VwIjogIiIsCiAgIlZlcmlm',
    'aWNhckludGVncmlkYWRlQmFja3VwUG9ySGFzaCI6IGZhbHNlLAoKICAiX2V4ZWN1Y2FvX2VfbG9nIjogIlBhc3RhTG9ncyB2YXppbyA9IERvd25sb2FkcyAo',
    'aW50ZXJhdGl2bykgb3UgJVByb2dyYW1EYXRhJVxcTWFudXRlbmNhby1XaW5kb3dzXFxMb2dzIChjb3Jwb3JhdGl2bzsgY3JpYWRhIGNvbSBBQ0wgcHJvdGVn',
    'aWRhIHF1YW5kbyBvIHByb2Nlc3NvIGUgZWxldmFkbykuIExpbWl0ZURldGFsaGFtZW50b0xvZ01CIGRlc2xpZ2EgbyBkZXRhbGhhbWVudG8gaXRlbSBhIGl0',
    'ZW0gYW8gc2VyIGF0aW5naWRvOyBOQU8gdHJ1bmNhIG5lbSByb3RhY2lvbmEuIiwKICAiTW9kb1NpbXVsYWNhbyI6IGZhbHNlLAogICJQYXN0YUxvZ3MiOiAi',
    'IiwKICAiRGV0YWxoYXJJdGVuc05vTG9nIjogdHJ1ZSwKICAiR2VyYXJSZWxhdG9yaW9Kc29uIjogZmFsc2UsCiAgIkdlcmFyUmVsYXRvcmlvSHRtbCI6IGZh',
    'bHNlLAogICJUZWxhQXNjaWkiOiBmYWxzZSwKICAiRXhpZ2lyUmVsYXRvcmlvSnNvbk5vQ29ycG9yYXRpdm8iOiBmYWxzZSwKICAiUmV0ZW5jYW9Mb2dzRGlh',
    'cyI6IDMwLAogICJMaW1pdGVEZXRhbGhhbWVudG9Mb2dNQiI6IDEwLAoKICAiX2Fzc2luYXR1cmEiOiAiT3BjaW9uYWwgZSBjb3Jwb3JhdGl2by4gQ29tIHRy',
    'dWUsIGFzc2luYXR1cmEgQXV0aGVudGljb2RlIGludmFsaWRhIG91IGF1c2VudGUgZW5jZXJyYSBhIGV4ZWN1Y2FvIGNvbSBjb2RpZ28gOS4gTWFudGlkbyBm',
    'YWxzZSBwb3IgcGFkcmFvIHBhcmEgbmFvIHF1ZWJyYXIgbyB1c28gZG9tZXN0aWNvL3BvcnRhdGlsLiIsCiAgIkV4aWdpckFzc2luYXR1cmFWYWxpZGEiOiBm',
    'YWxzZSwKCiAgIl9jb3JlcyI6ICI3LjU6IFRlbWFDb3JlcyA9IEF1dG8gKHZhbGlkYSBhIHBhbGV0YSBFRkVUSVZBIGRvIGNvbnNvbGUgY2xhc3NpY28gZSBz',
    'byB1c2EgY29yZXMgY29tIGNvbnRyYXN0ZSA+PSA0LDU6MTsgc2VtIHBhbGV0YSB2ZXJpZmljYXZlbCwgY29tbyBubyBXaW5kb3dzIFRlcm1pbmFsLCB1c2Eg',
    'YSBjb3IgcGFkcmFvIGRvIHRlbWEpLCBDbGFybywgRXNjdXJvIG91IFNlbUNvcmVzLiBOT19DT0xPUiB0YW1iZW0gZGVzbGlnYSBhcyBjb3Jlcy4gTyB0ZXJt',
    'aW5hbCBudW5jYSBlIGFsdGVyYWRvOyBvIGVzdGFkbyBzZW1wcmUgYXBhcmVjZSBlbSBtYXJjYWRvcmVzIGRlIHRleHRvLiIsCiAgIlRlbWFDb3JlcyI6ICJB',
    'dXRvIiwKCiAgIl9ob3JhcmlvIjogIkVtIG1hcXVpbmFzIGRlIGRvbWluaW8gYSBoaWVyYXJxdWlhIGRlIHRlbXBvIGRvIEFEIGUgcmVzcGVpdGFkYS4gTWFy',
    'Y2FyQ29tb0ZvbnRlQ29uZmlhdmVsIHNvIGUgYWNlaXRvIGVtIGNvbnRyb2xhZG9yIGRlIGRvbWluaW8uIEEgaG9yYSBlIHNpbmNyb25pemFkYSBubyBpbmlj',
    'aW8gZGUgY2FkYSBleGVjdWNhbyBvcGVyYWNpb25hbCBTRU0gcmVlc2NyZXZlciBwZWVyczsgU2Vydmlkb3Jlc05UUCBzbyBlIGFwbGljYWRvIGNvbSBSZWNv',
    'bmZpZ3VyYXJQZWVyc05UUD10cnVlIGUgbnVuY2Egc29icmUgR1BPIChwb2xpdGljYSBpbGVnaXZlbCA9IHRyYXRhZGEgY29tbyBHUE8pLiIsCiAgIlNlcnZp',
    'ZG9yZXNOVFAiOiAicG9vbC5udHAub3JnLDB4OCB0aW1lLndpbmRvd3MuY29tLDB4OCIsCiAgIlNpbmNyb25pemFySG9yYU5vSW5pY2lvIjogdHJ1ZSwKICAi',
    'UmVjb25maWd1cmFyUGVlcnNOVFAiOiBmYWxzZSwKICAiQ29uZmlndXJhck5UUEVtRG9taW5pbyI6IGZhbHNlLAogICJNYXJjYXJDb21vRm9udGVDb25maWF2',
    'ZWwiOiBmYWxzZSwKCiAgIl9ldmlkZW5jaWFfdGVtcG9yYWwiOiAiNy40LjA6IHRvZGEgZXhjbHVzYW8gUE9SIElEQURFIGV4aWdlIGV2aWRlbmNpYSB0ZW1w',
    'b3JhbCBWSUdFTlRFOiBzaW5jcm9uaXphY2FvIHJlYWxpemFkYSBuZXN0YSBleGVjdWNhbyBvdSBkZXN2aW8gbWVkaWRvICh3MzJ0bSAvc3RyaXBjaGFydCwg',
    'c29tZW50ZSBsZWl0dXJhKSBkZW50cm8gZG8gbGltaXRlLiBGb250ZSBjb25maWd1cmFkYSBuYW8gYmFzdGEuIFZhbGlkYWRlIG1lZGlkYSBlbSB0ZW1wbyBt',
    'b25vdG9uaWNvLiIsCiAgIkxpbWl0ZURlc3Zpb1JlbG9naW9TZWd1bmRvcyI6IDMwMCwKICAiVmFsaWRhZGVFdmlkZW5jaWFUZW1wb3JhbE1pbnV0b3MiOiA2',
    'MCwKCiAgIl9zZWd1cmFuY2EiOiAiVmVyaWZpY2FjYW8gaW5pY2lhbCBkZSBUUE0sIFNlY3VyZSBCb290IGUgY2VydGlmaWNhZG9zIFVFRkkgKHNvbWVudGUg',
    'bGVpdHVyYSkuIEEgQVRVQUxJWkFDQU8gZG9zIGNlcnRpZmljYWRvcyBlIHVtIG1vZHVsbyBzZXBhcmFkbyBlIE9QVC1JTiAobWVudSBUZWNuaWNvIDEyIC8g',
    'dGFyZWZhIEF0dWFsaXphckNlcnRpZmljYWRvc1VFRkkpLCBwZWxvIHByb2NlZGltZW50byBvZmljaWFsIChBdmFpbGFibGVVcGRhdGVzPTB4NTk0NCArIHRh',
    'cmVmYSBTZWN1cmUtQm9vdC1VcGRhdGUpOyBudW5jYSByZWluaWNpYSBhIG1hcXVpbmEuIENvbSBCaXRMb2NrZXIgYXRpdm8sIG8gbW9kbyBDb3Jwb3JhdGl2',
    'byBzbyBzb2xpY2l0YSBjb20gQXRlc3RhclJlY3VwZXJhY2FvQml0TG9ja2VyRXh0ZXJuYT10cnVlIChvIGFkbWluaXN0cmFkb3IgZGVjbGFyYSBxdWUgYSBz',
    'ZW5oYSBkZSByZWN1cGVyYWNhbyBlc3RhIGN1c3RvZGlhZGEgZm9yYSBkYSBtYXF1aW5hKS4iLAogICJWZXJpZmljYXJTZWd1cmFuY2FOb0luaWNpbyI6IHRy',
    'dWUsCiAgIlBlcm1pdGlyQXR1YWxpemFjYW9DZXJ0aWZpY2Fkb3NVRUZJIjogZmFsc2UsCiAgIkF0ZXN0YXJSZWN1cGVyYWNhb0JpdExvY2tlckV4dGVybmEi',
    'OiBmYWxzZSwKCiAgIl9zZXJ2aWNpbmciOiAiTWFudXRlbmNhbyBjb21wbGV0YSAoaW50ZXJmYWNlIFRlY25pY2EpOiBDSEtEU0sgL3NjYW4gLT4gRElTTSBS',
    'ZXN0b3JlSGVhbHRoIC0+IFNGQyAtPiBESVNNIEFuYWx5emUvU3RhcnRDb21wb25lbnRDbGVhbnVwLiBDb20gTGltcGFyQ29tcG9uZW50ZXNTb21lbnRlU2VS',
    'ZWNvbWVuZGFkbz10cnVlIGEgbGltcGV6YSBzbyByb2RhIHNlIGEgYW5hbGlzZSByZWNvbWVuZGFyLiIsCiAgIkV4ZWN1dGFyU2VydmljaW5nTmFNYW51dGVu',
    'Y2FvQ29tcGxldGEiOiB0cnVlLAogICJMaW1wYXJDb21wb25lbnRlc1NvbWVudGVTZVJlY29tZW5kYWRvIjogdHJ1ZSwKCiAgIl9wb2xpdGljYXNfcGVyZmlz',
    'IjogIjcuNSAtIERFQ0lTQU8gVU5JQ0EuIFByZWNlZGVuY2lhOiBMb2NhbCA+MzY1IGRpYXMgKHVzbyBsb2NhbCBoYSBtYWlzIGRlIDM2NSBkaWFzLCBTRU0g',
    'YmFja3VwKSA+IEFEID45IG1lc2VzICh1bHRpbW8gbG9nb24gbm8gQUQsIGVtIFRPRE9TIG9zIERDcyBkbyBkb21pbmlvIGRvIFNJRCwgaGEgbWFpcyBkZSA5',
    'IG1lc2VzIGRlIENBTEVOREFSSU8sIGluZGVwZW5kZW50ZSBkbyB1c28gbG9jYWw7IHJlbW92ZSBzbyBvIHBlcmZpbCBsb2NhbDsgYSBjb250YSBubyBBRCBl',
    'IHByZXNlcnZhZGE7IFNFTSBiYWNrdXApID4gTG9jYWwgPjE4MCBkaWFzICh1c28gbG9jYWwgaGEgbWFpcyBkZSAxODAgZGlhcywgYmFja3VwIFZFUklGSUNB',
    'RE8gb2JyaWdhdG9yaW8pID4gcHJlc2VydmFyLiBQZXJpb2RvcyBGSVhPUy4gQ2FkYSByZWdyYSBleGlnZSBhIFNVQSBjaGF2ZSArIEV4Y2x1aXJDb250YXNM',
    'b2NhaXM9dHJ1ZTsgZG9taW5pbyBleGlnZSBQZXJtaXRpclJlbW92ZXJQZXJmaWxEb21pbmlvOyBpZGVudGlkYWRlIExPQ0FMIGV4aWdlIFBlcm1pdGlyUmVt',
    'b3ZlckNvbnRhTG9jYWwgKHJlbW92ZSBjb250YSBFIHBlcmZpbCkuIEFkbWluaXN0cmFkb3JlcywgY29udGFzIHByaXZpbGVnaWFkYXMgbm8gQUQgKGFzc29j',
    'aWFjYW8gdHJhbnNpdGl2YSBhIGdydXBvcyBwcm90ZWdpZG9zOyBhZG1pbkNvdW50IHNvIHZldGEpLCBzZXNzb2VzLCBwZXJmaXMgY2FycmVnYWRvcyBlIHBy',
    'b2Nlc3NvcyBzZW1wcmUgYmxvcXVlaWFtLiBBRCBpbmRpc3Bvbml2ZWwgTkFPIGUgQUQgaW5hdGl2by4gTmFkYSBlIGdyYXZhZG8gbm8gQUQuIFRhcmVmYXM6',
    'IEF2YWxpYXJQZXJmaXNJbmF0aXZvcywgUmVtb3ZlclBlcmZpc0xvY2FsMTgwLCBSZW1vdmVyUGVyZmlzQUQ5TWVzZXMsIFJlbW92ZXJQZXJmaXNMb2NhbDM2',
    'NSAobGVnYWRhcyBFeGNsdWlySW5hdGl2b3MzNjUgZSBSZW1vdmVyUGVyZmlzSW5hdGl2b3NBRCBtYXBlYWRhcykuIFNpZHNQcm90ZWdpZG9zQWRpY2lvbmFp',
    'czogU0lEcyBkZSBjb250YXMvZ3J1cG9zIHNlbXByZSBwcm90ZWdpZG9zLiIsDQogICJQZXJtaXRpclBvbGl0aWNhTG9jYWwxODAiOiBmYWxzZSwNCiAgIlBl',
    'cm1pdGlyUG9saXRpY2FBRDlNZXNlcyI6IGZhbHNlLA0KICAiUGVybWl0aXJQb2xpdGljYUxvY2FsMzY1IjogZmFsc2UsDQogICJTaWRzUHJvdGVnaWRvc0Fk',
    'aWNpb25haXMiOiBbXSwNCiAgIkV4aWdpckNvbnRhQUREZXNhYmlsaXRhZGEiOiBmYWxzZSwKICAiVGltZW91dENvbnN1bHRhQURTZWd1bmRvcyI6IDE1LAog',
    'ICJNYXhDb250cm9sYWRvcmVzQ29uc3VsdGFBRCI6IDUwLA0KICAiQ29sZXRhUGFyYWxlbGEiOiB0cnVlLA0KICAiVGVsZW1ldHJpYUhhYmlsaXRhZGEiOiBm',
    'YWxzZSwNCiAgIlRlbGVtZXRyaWFVcmwiOiAiIiwNCiAgIlRlbGVtZXRyaWFWYXJpYXZlbFRva2VuIjogIk1XX1RFTEVNRVRSSUFfVE9LRU4iLA0KICAiVGVs',
    'ZW1ldHJpYU1hc2NhcmFySWRlbnRpZGFkZSI6IHRydWUsDQogICJUZWxlbWV0cmlhVGltZW91dFNlZ3VuZG9zIjogMiwKICAiVGVtcG9NYXhpbW9BdmFsaWFj',
    'YW9BRE1pbnV0b3MiOiAzMAp9Cg=='
) -join '')
function Get-Cfg78BytesT { [Convert]::FromBase64String($Script:Cfg78B64) }
function New-Cfg78T { param([scriptblock]$Ajuste = $null)
    $b = Get-Cfg78BytesT
    $arq = Join-Path $Script:H.TmpBase ('cfg78-' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.json')
    if ($Ajuste) { $j = [Text.Encoding]::UTF8.GetString($b) | ConvertFrom-Json; & $Ajuste $j; [IO.File]::WriteAllText($arq, ($j | ConvertTo-Json -Depth 8), (New-Object Text.UTF8Encoding $false)) }
    else { [IO.File]::WriteAllBytes($arq, $b) }
    return $arq }
function Get-AutSelCfgT { param($Config, [string]$Tipo) Get-AutorizacaoRegra -Regra 'SemBackupSelecao' -Tipo $Tipo -Config $Config -ModoEfetivo 'Interativo' -DestrutivoBloqueado $false }
# 7.3.4 — contrato POR RELEASE (decisão do usuário: sem travas de configuração, inclusive o consentimento da seleção): até a
# 7.3.3 a seleção nasce [TRAVA]/[CONSENTIMENTO]; a partir da 7.3.4-sem-travas, nasce autorizada (chaves legadas)
$Script:Desde734 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.4-sem-travas'
function Set-ChaveT { param($J, [string]$K, $V) if ($J.PSObject.Properties[$K]) { $J.$K = $V } else { $J | Add-Member -NotePropertyName $K -NotePropertyValue $V } }
Test-Caso -Id 'C1' -Tipo Reproducao 'config.json REAL da 7.8.0 (SHA-256 conferido, sem as chaves novas) pelo Import-AppConfig: sem erro; chaves novas nos padrões false/0; a seleção nasce [TRAVA] para conta local e de domínio (7.3.4+: chaves legadas — a seleção nasce autorizada para as duas)' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario
    $b = Get-Cfg78BytesT
    $j = [Text.Encoding]::UTF8.GetString($b) | ConvertFrom-Json
    $semChaves = (-not $j.PSObject.Properties['PermitirSelecaoSemBackup']) -and (-not $j.PSObject.Properties['VersaoRegraSelecaoSemBackup']) -and ("$($j._esquema)" -match 'v7\.8\.0')
    $imp = Import-AppConfig -Caminho (New-Cfg78T)
    $ad = Get-AutSelCfgT $imp.Config 'Domínio'; $lo = Get-AutSelCfgT $imp.Config 'Local'
    if ($Detalhado) { Write-Host ('      erros: {0} | avisos: {1} | dom: {2} | local: {3}' -f @($imp.Erros).Count, @($imp.Avisos).Count, ((Get-CodigosMotivo @($ad.Motivos)) -join ','), ((Get-CodigosMotivo @($lo.Motivos)) -join ',')) }
    ((Get-Sha256BytesT $b) -eq $Script:Cfg78Sha) -and $semChaves -and (@($imp.Erros).Count -eq 0) -and ($imp.Config.PermitirSelecaoSemBackup -eq $false) -and ([int]$imp.Config.VersaoRegraSelecaoSemBackup -eq 0) -and
    $(if ($Script:Desde734) { $ad.Autorizado -and $lo.Autorizado -and ((Get-CodigosMotivo @($lo.Motivos)) -notcontains 'TRAVA') }
      else { (-not $ad.Autorizado) -and (-not $lo.Autorizado) -and ((Get-CodigosMotivo @($lo.Motivos)) -contains 'TRAVA') -and ((Get-CodigosMotivo @($ad.Motivos)) -contains 'TRAVA') }) }
Test-Caso -Id 'C2' -Tipo Reproducao 'config da 7.8.0 com TODAS as permissões antigas ligadas (Local365, AD9Meses, Local180, domínio, conta local, trava global) => a regra antiga fica autorizada, a seleção continua [TRAVA] (7.3.4+: chaves legadas — regra e seleção autorizadas)' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario
    $arq = New-Cfg78T -Ajuste { param($j) foreach ($k in 'ExcluirContasLocais', 'PermitirPoliticaLocal365', 'PermitirPoliticaAD9Meses', 'PermitirPoliticaLocal180', 'PermitirRemoverPerfilDominio', 'PermitirRemoverContaLocal') { Set-ChaveT $j $k $true } }
    $imp = Import-AppConfig -Caminho $arq
    $l365 = Get-AutorizacaoRegra -Regra 'Local365' -Tipo 'Local' -Config $imp.Config -ModoEfetivo 'Interativo' -DestrutivoBloqueado $false
    $ad = Get-AutSelCfgT $imp.Config 'Domínio'; $lo = Get-AutSelCfgT $imp.Config 'Local'
    (@($imp.Erros).Count -eq 0) -and $l365.Autorizado -and $(if ($Script:Desde734) { $ad.Autorizado -and $lo.Autorizado } else { (-not $ad.Autorizado) -and (-not $lo.Autorizado) -and ((Get-CodigosMotivo @($lo.Motivos)) -contains 'TRAVA') }) }
Test-Caso -Id 'C3' -Tipo Reproducao 'config da 7.8.0 + PermitirSelecaoSemBackup=true SEM a versão da regra => [CONSENTIMENTO] e aviso da validação; com VersaoRegraSelecaoSemBackup=1 a seleção fica autorizada (migração EXPLÍCITA) (7.3.4+: sem consentimento — autorizada nas duas, sem aviso de coerência)' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario
    $imp1 = Import-AppConfig -Caminho (New-Cfg78T -Ajuste { param($j) Set-ChaveT $j 'ExcluirContasLocais' $true; Set-ChaveT $j 'PermitirSelecaoSemBackup' $true })
    $a1 = Get-AutSelCfgT $imp1.Config 'Local'
    $av = @((Test-ConfigCoerencia -Config $imp1.Config -Ambiente $Script:Ambiente).Avisos)
    $imp2 = Import-AppConfig -Caminho (New-Cfg78T -Ajuste { param($j) Set-ChaveT $j 'ExcluirContasLocais' $true; Set-ChaveT $j 'PermitirSelecaoSemBackup' $true; Set-ChaveT $j 'VersaoRegraSelecaoSemBackup' 1 })
    $a2 = Get-AutSelCfgT $imp2.Config 'Local'
    if ($Detalhado) { Write-Host ('      a1: {0} | a2: {1} | avisos: {2}' -f ((Get-CodigosMotivo @($a1.Motivos)) -join ','), ((Get-CodigosMotivo @($a2.Motivos)) -join ','), ($av -join ' / ')) }
    $c1 = if ($Script:Desde734) { $a1.Autorizado -and ((Get-CodigosMotivo @($a1.Motivos)) -notcontains 'CONSENTIMENTO') -and (@($av | Where-Object { "$_" -match 'VersaoRegraSelecaoSemBackup' }).Count -eq 0) }
          else { (-not $a1.Autorizado) -and ((Get-CodigosMotivo @($a1.Motivos)) -contains 'CONSENTIMENTO') -and (@($av | Where-Object { "$_" -match 'VersaoRegraSelecaoSemBackup' }).Count -ge 1) }
    (@($imp1.Erros).Count -eq 0) -and $c1 -and (@($imp2.Erros).Count -eq 0) -and $a2.Autorizado }
}

# =============================================================================
if (Test-Grupo 'T') {
Write-Host ''; Write-Host '=== T — SELETOR EM TEMA CLARO, ESCURO E SEM CORES ===' -ForegroundColor Cyan
function New-PlanoTelaT { param([int]$N = 12)
    $nomes = @('maria.silva', 'joão.conceição', ('nome-muito-longo-sem-espacos-' + ('y' * 50)), '山田太郎', 'ana', 'Ñandú Øresund Ærø')
    $itens = @(for ($k = 0; $k -lt $N; $k++) {
        $e = @('Autorizado', 'Autorizado', 'Bloqueado', 'Indeterminado', 'Preservado', 'NaoAutorizado')[$k % 6]
        [pscustomobject]@{ Chave = ("{0}-{1}|c:\users\n{1}" -f $DOM, $k); Numero = 0; Nome = $nomes[$k % $nomes.Count] + $(if ($k -ge $nomes.Count) { "-$k" } else { '' }); Autoridade = 'empresa.exemplo'; SID = "$DOM-$(3000 + $k)"
                           Caminho = "C:\Users\n$k"; Tipo = 'Domínio'; Estado = $e; Elegivel = ($e -in @('Autorizado', 'NaoAutorizado')); Ramo = $(if ($e -in @('Autorizado', 'NaoAutorizado')) { @('Local364', 'Local270ForaAD')[$k % 2] } else { $null })
                           Motivos = @($(switch ($e) { 'Bloqueado' { '[ADMIN] membro do grupo Administradores' } 'Indeterminado' { '[AD_AUSENCIA_NAO_COMPROVADA] ausência no AD não comprovada' } 'Preservado' { '[ABAIXO_LIMITE] uso local há 12 dia(s)' } 'NaoAutorizado' { '[TRAVA] seleção sem backup desligada' } default { $null } }) | Where-Object { $_ })
                           DiasSemUsoLocal = 400 - $k; UltimoUsoLocalUtc = $T0.AddDays(-400 + $k).ToString('o'); FonteLocal = 'Win32_UserProfile.LastUseTime'; EstadoAD = @('Presente', 'AusenteComprovado', 'NaoConsultado', 'Erro', 'Timeout', 'LocalConfirmada')[$k % 6]
                           PresencaAD = $null; Inventario = 'Registrado'; FontesInventario = @('Win32_UserProfile', 'ProfileList', 'Pasta'); LocalEstado = 'Valido'; Explicacao = 'teste'; Privilegio = $null; PreSelecionado = $false; Selecionado = $false } })
    [pscustomobject]@{ VersaoRegra = 1; ReferenciaUtc = $T0.ToString('o'); Contadores = (Get-ContadoresSelecao -Itens $itens -Omitidos @([pscustomobject]@{ Categoria = 'Administrador' }))
                       StatusConsultaAD = 'Parcial'; MotivosAutorizacao = @('[TRAVA] seleção sem backup desligada'); Itens = $itens; Autorizada = $true } }
# todas as telas da seleção: seletor (habilitado e bloqueado, 80 e 120 colunas, com mensagem), plano final e detalhes
function Get-LinhasSelecaoT {
    $p = New-PlanoTelaT
    $l = New-Object System.Collections.ArrayList
    foreach ($hab in $true, $false) {
        $m = New-ModeloSelecao -Itens @($p.Itens) -Habilitada $hab
        if ($hab) { $null = Set-ItemSelecao -Modelo $m -Numeros @(1) }   # um elegível DESMARCADO: "[ ]"
        foreach ($w in 80, 120) { foreach ($x in (Add-LinhasSeletorSemBackup -Modelo $m -Plano $p -Largura $w -Altura 60 -Mensagem 'Reconsulta: teste').Linhas) { [void]$l.Add($x) } }
    }
    $sel = @(Get-ItensSelecionados -Modelo (New-ModeloSelecao -Itens @($p.Itens) -Habilitada $true))
    Add-LinhasPlanoSelecao -Destino $l -Itens $sel -Largura 100
    Add-LinhasDetalheItemSelecao -Destino $l -Item $p.Itens[0] -Largura 100
    return $l }
function Get-CoresLinhasT { param($Linhas) @(@($Linhas) | ForEach-Object { @($_) } | ForEach-Object { "$($_.C)" } | Select-Object -Unique) }
function Test-MarcasTextoT { param($Linhas) (@(Find-SegmentoTela -Linhas $Linhas -Texto '[x]').Count -ge 1) -and (@(Find-SegmentoTela -Linhas $Linhas -Texto '[ ]').Count -ge 1) -and (@(Find-SegmentoTela -Linhas $Linhas -Texto '[bloq]').Count -ge 1) }
Test-Caso -Id 'T1' -Tipo Contrato 'A14: seletor, plano e detalhes em tema CLARO e ESCURO — toda cor usada vira cor com contraste >= 4,5:1 em TODAS as paletas conhecidas do tema, ou a cor padrão do tema; segmento sem cor de fundo; estado sempre em TEXTO ([x], [ ], [bloq])' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario
    $l = Get-LinhasSelecaoT; $cores = @(Get-CoresLinhasT $l)
    $ruim = @(); $mapeadas = 0
    foreach ($modo in 'Claro', 'Escuro') {
        $mp = Get-MapaCores -Modo $modo
        if (@($mp.Alvos).Count -eq 0) { $ruim += "${modo}: sem paletas-alvo"; continue }
        # paletas-alvo do modo, pelos NOMES que o mapa devolve (Alvos), reconstruídas de $Script:PaletasConhecidas
        # (sem cores próprias: as da Campbell, ou as da TangoDark para as Tango — a mesma regra de Get-MapaCores)
        $alvos = @(foreach ($nm in @($mp.Alvos)) {
            $pk = $Script:PaletasConhecidas[$nm]; if (-not $pk) { continue }
            $cs = $pk.Cores; if (-not $cs) { $cs = $(if ("$nm" -like 'Tango*') { $Script:PaletasConhecidas['TangoDark'].Cores } else { $Script:PaletasConhecidas['Campbell'].Cores }) }
            [pscustomobject]@{ Nome = $nm; Cores = $cs; Fundo = $pk.Fundo } })
        if ($alvos.Count -ne @($mp.Alvos).Count) { $ruim += "${modo}: paleta-alvo desconhecida"; continue }
        foreach ($c in $cores) {
            if ($c -eq 'Padrao') { continue }
            if (-not $mp.Mapa.ContainsKey($c)) { $ruim += "${modo}: cor desconhecida '$c'"; continue }
            $esc = $mp.Mapa[$c]
            if ($esc -eq 'Padrao') { continue }
            $mapeadas++
            foreach ($al in $alvos) {
                $r = Get-RazaoContraste -Rgb1 @($al.Cores[$esc]) -Rgb2 @($al.Fundo)
                if ($r -lt 4.5) { $ruim += ('{0}/{1}: {2} -> {3} = {4:N2}:1' -f $modo, $al.Nome, $c, $esc, $r) }
            }
        }
    }
    $fundo = @(@($l) | ForEach-Object { @($_) } | Where-Object { @($_.PSObject.Properties | Where-Object { $_.Name -notin @('T', 'C') }).Count }).Count
    if ($ruim.Count -or $Detalhado) { Write-Host ('      cores: {0} | mapeadas: {1} | {2}' -f ($cores -join ','), $mapeadas, (($ruim | Select-Object -First 6) -join ' | ')) -ForegroundColor Yellow }
    ($ruim.Count -eq 0) -and ($fundo -eq 0) -and (Test-MarcasTextoT $l) -and (@($cores | Where-Object { $_ -ne 'Padrao' }).Count -ge 3) -and ($mapeadas -ge 1) }
Test-Caso -Id 'T2' -Tipo Contrato 'A14: SEM CORES (TemaCores=SemCores e NO_COLOR): mapa todo na cor padrão do tema; o estado e o critério continuam em TEXTO ([x]/[ ]/[bloq], "SEM BACKUP")' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario
    $mp = Get-MapaCores -Modo 'SemCores'
    $anterior = $env:NO_COLOR
    try { $env:NO_COLOR = '1'; Initialize-TemaCores; $nc = $Script:Estado.TemaCores } finally { $env:NO_COLOR = $anterior }
    $l = Get-LinhasSelecaoT
    $sb = (Find-SequenciaPalavras -Palavras (Get-PalavrasTela -Linhas $l) -Texto 'SEM BACKUP') -ge 1
    (@($mp.Mapa.Values | Where-Object { $_ -ne 'Padrao' }).Count -eq 0) -and ($mp.Efetivo -eq 'SemCores') -and ($nc.Efetivo -eq 'SemCores') -and (@($nc.Mapa.Values | Where-Object { $_ -ne 'Padrao' }).Count -eq 0) -and
    (Test-MarcasTextoT $l) -and $sb }
}

# =============================================================================
if (Test-Grupo 'H') {
Write-Host ''; Write-Host '=== H — RELATÓRIO GRANDE: 1000 ALVOS NA SELEÇÃO ===' -ForegroundColor Cyan
function New-SessaoGrandeT { param([int]$N = 1000)
    $itens = @(for ($i = 1; $i -le $N; $i++) {
        [pscustomobject]@{ Chave = ('{0}-{1}|c:\users\u{2}' -f $DOM, (5000 + $i), $i); Numero = $i; Nome = ('u{0}<b>' -f $i); SID = ('{0}-{1}' -f $DOM, (5000 + $i)); Caminho = ('C:\Users\u{0}' -f $i); Tipo = 'Domínio'; Autoridade = 'empresa.exemplo'
            Inventario = 'Registrado'; FontesInventario = @('Win32_UserProfile', 'ProfileList', 'Pasta'); Estado = 'Autorizado'; Elegivel = $true; Ramo = 'Local364'; DiasSemUsoLocal = 400; UltimoUsoLocalUtc = $T0.AddDays(-400).ToString('o')
            FonteLocal = 'Win32_UserProfile.LastUseTime'; LocalEstado = 'Valido'; EstadoAD = 'Presente'
            PresencaAD = [pscustomobject]@{ Estado = 'Presente'; ForaAD = $false; Codigo = 'PRESENCA_OBJETO'; Motivo = 'objeto encontrado (teste)'; Fonte = 'LDAP'; Cobertura = 'Completa'; DominioDns = 'empresa.exemplo'; Servidor = 'dc1'; Habilitada = $true; ConsultadoEmUtc = $T0.ToString('o'); IdadeSeg = 5 }
            PreSelecionado = $true; Selecionado = $true; EscolhaOperador = 'manteve pré-seleção'; Motivos = @(('[TESTE] motivo <i>{0}</i>' -f $i)); Revalidacao = 'aprovada'; Acao = 'Removido'
            PosCondicao = [pscustomobject]@{ Completa = $true; PerfilAusente = $true; PastaAusente = $true; ChaveAusente = $true } } })
    $plano = [pscustomobject]@{ VersaoRegra = 1; Criterio = 'uso local há 364 dias ou mais (teste)'; ReferenciaUtc = $T0.ToString('o'); Limites = $null; Modo = 'Remocao'; Autorizada = $true; MotivosAutorizacao = @()
        StatusConsultaAD = 'Completa'; Inventario = [pscustomobject]@{ Completo = $true; Motivos = @(); Perfis = $N; EntradasProfileList = $N; Pastas = $N }; Contadores = (Get-ContadoresSelecao -Itens $itens); Omitidos = @(); Itens = $itens; OperationId = 'TESTE0000791-OP001' }
    [pscustomobject]@{ Plano = $plano; Natureza = 'Real'; PreSelecao = @($itens | ForEach-Object { $_.Chave }); SelecaoFinal = @($itens | ForEach-Object { $_.Chave }); Confirmacao = 'Confirmada'; OperationId = 'TESTE0000791-OP002'; Origem = 'Menu' } }
Test-Caso -Id 'H1' -Tipo Positivo 'A14: relatório com 1000 alvos na seleção — o HTML traz TODOS (contagem exata, do primeiro ao último), nomes e motivos ESCAPADOS, impressão com os detalhes abertos (CSS e beforeprint), nenhum script externo; o JSON do MESMO snapshot traz os 1000' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; $null = New-LogPastaT
    [void]$Script:Estado.SelecoesSemBackup.Add((New-SessaoGrandeT -N 1000))
    $s = Copy-ObjetoProfundo -Valor (New-SnapshotExecucao)
    $h = ConvertTo-RelatorioHtml -Snapshot $s
    $i0 = $h.IndexOf('<h2>Seleção de perfis SEM BACKUP</h2>'); $i1 = if ($i0 -ge 0) { $h.IndexOf('<h2>', $i0 + 10) } else { -1 }
    $sec = if ($i0 -lt 0) { '' } elseif ($i1 -gt $i0) { $h.Substring($i0, $i1 - $i0) } else { $h.Substring($i0) }
    $sids = @([regex]::Matches($sec, '<div class="mono">SID S-1-5-21-7-7-7-(\d+)</div>') | ForEach-Object { [int]$_.Groups[1].Value })
    $j = ConvertTo-ObjetoRelatorioJson -Snapshot $s
    $nj = if ($j -and $j.Contains('Selecao')) { @(@($j.Selecao)[0].Alvos).Count } else { 0 }
    if ($Detalhado -or $sids.Count -ne 1000) { Write-Host ('      SIDs: {0} | únicos: {1} | JSON: {2} | HTML: {3} KB' -f $sids.Count, @($sids | Select-Object -Unique).Count, $nj, [Math]::Round($h.Length / 1KB)) -ForegroundColor Yellow }
    ($sids.Count -eq 1000) -and (@($sids | Select-Object -Unique).Count -eq 1000) -and ($sids[0] -eq 5001) -and ($sids[-1] -eq 6000) -and ($sec -notmatch '<b>|<i>') -and
    ([regex]::Matches($sec, '&lt;b&gt;').Count -ge 1000) -and ([regex]::Matches($sec, '&lt;i&gt;').Count -ge 1000) -and ($h -match "addEventListener\('beforeprint'") -and ($h -match 'details>\*\{display:block\}') -and
    ($h -notmatch '(?i)<script[^>]*src=') -and ($nj -eq 1000) }
}

# =============================================================================
if (Test-Grupo 'G') {
Write-Host ''; Write-Host '=== G — AJUDA (Get-Help) E MOTIVO DO PRIVILÉGIO INTERROMPIDO ===' -ForegroundColor Cyan
Test-Caso -Id 'G1' -Tipo Reproducao 'Ajuda (lida pelo PARSER, nada é executado): a DESCRIÇÃO explica a seleção sem backup (364/270 dias, só o perfil, "EXCLUIR <quantidade>", consentimento próprio) e -Tarefas diz que AD >9 meses/Local >365 são só CLI/RMM e que a seleção NÃO tem tarefa' {
    $tk = $null; $er = $null; $ast = [System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$tk, [ref]$er)
    $hc = $ast.GetHelpContent(); if (-not $hc) { return $false }
    $desc = "$($hc.Description)"; $tar = ''
    foreach ($k in @($hc.Parameters.Keys)) { if ("$k" -ieq 'Tarefas') { $tar = "$($hc.Parameters[$k])" } }
    $res = [ordered]@{
        selecao = ($desc -cmatch 'SELEÇÃO') -and ($desc -match '364 dias ou mais') -and ($desc -match '270 dias ou mais') -and ($desc -match 'FORA do AD')
        efeito = ($desc -match 'só o PERFIL') -and ($desc -match 'EXCLUIR <quantidade>') -and ($desc -match 'revalidado sem cache')
        consentimento = ($desc -match 'PermitirSelecaoSemBackup=true') -and ($desc -match 'VersaoRegraSelecaoSemBackup=1')
        tarefas = ($tar -match 'só por CLI/RMM') -and ($tar -match 'NÃO tem tarefa de CLI')
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
# relógio monotônico controlado (como na suíte 7.9.0, R2): cada etapa CONSOME tempo; ESC depois da topologia
function Set-OrcamentoT { param([double]$Saldo, [hashtable]$Custo = @{}, [scriptblock]$DepoisTopo = $null)
    Reset-Cenario
    $Script:MonoT = 1000.0; $Script:CustoT = $Custo; $Script:DepoisTopoT = $DepoisTopo; $Script:CancelT = $false
    Set-Mock 'Get-SegundosMonotonicos' { $Script:MonoT }
    Set-Mock 'Initialize-AdaptadorLDAP' { [pscustomobject]@{ Disponivel = $true; Erro = $null } }
    Set-Mock 'Test-CancelamentoSolicitado' { [bool]$Script:CancelT }
    Set-Mock 'Get-TopologiaDominioAD' { param($SidDominio, $TimeoutSeg) Add-Chamada ("AD:Topologia:{0}" -f $TimeoutSeg); $Script:MonoT += [double]("0$($Script:CustoT['Topologia'])"); if ($Script:DepoisTopoT) { & $Script:DepoisTopoT }; New-TopoT }
    Set-Mock 'Read-ObjetoADPorSid' { param($Servidor, $DominioDns, $Sid, $TimeoutSeg) Add-Chamada ("AD:Objeto:{0}" -f $TimeoutSeg); New-BuscaT -Objetos @(New-ObjT -Sid $Sid) }
    Set-Mock 'Read-GruposTokenAD' { param($Servidor, $ObjectGuid, $TimeoutSeg) Add-Chamada ("AD:Grupos:{0}" -f $TimeoutSeg); [pscustomobject]@{ Sucesso = $true; Sids = @("$DOM-513"); Erro = $null } }
    Use-Original 'Get-PrivilegioContaAD'
    $Script:Config.TimeoutConsultaADSegundos = 15
    $Script:PrazoAvaliacaoADSeg = $Script:MonoT + $Saldo }
Test-Caso -Id 'G2' -Tipo Reproducao 'Privilégio no AD interrompido por PRAZO ou por ESC: código AD_PRAZO_ESGOTADO / AD_CANCELADO, privilégio indeterminado e motivo que descreve a INTERRUPÇÃO (não mais "adaptador LDAP indisponível", texto herdado da 7.8)' {
    if (-not $Script:Tem79) { return $false }
    Set-OrcamentoT -Saldo 1 -Custo @{ Topologia = 1 }
    $p = Get-PrivilegioContaAD -Sid $SID_A
    Set-OrcamentoT -Saldo 600 -DepoisTopo { $Script:CancelT = $true }
    $c = Get-PrivilegioContaAD -Sid $SID_A
    $Script:PrazoAvaliacaoADSeg = $null
    if ($Detalhado) { Write-Host ('      prazo: [{0}] {1} | ESC: [{2}] {3}' -f $p.Codigo, $p.Motivo, $c.Codigo, $c.Motivo) }
    ($null -eq $p.Privilegiada) -and ($p.Codigo -eq 'AD_PRAZO_ESGOTADO') -and ("$($p.Motivo)" -match 'interrompida') -and ("$($p.Motivo)" -notmatch 'adaptador') -and
    ($null -eq $c.Privilegiada) -and ($c.Codigo -eq 'AD_CANCELADO') -and ("$($c.Motivo)" -match 'interrompida') -and ("$($c.Motivo)" -notmatch 'adaptador') }
}

# =============================================================================
if (Test-Grupo 'A15') {
Write-Host ''; Write-Host '=== A15 — RELEASE 7.9.1 ===' -ForegroundColor Cyan
Test-Caso -Id 'A15.1' -Tipo Contrato 'Versão 7.9.1 em todas as fontes: $Script:Versao, manifesto (ModuleVersion; ReleaseNotes -> CHANGELOG-v7.9.1.md existente), .bat, .ps1 (.NOTES) e config.json (_esquema)' {
    # 7.10 — a 7.9.1 foi etapa interna, incorporada à 7.10.0: a coerência é conferida na versão DO PACOTE (>= 7.9.1), como a
    # 790 A15.1 faz desde a 7.9.1; o CHANGELOG-v7.9.1.md continua no pacote (registro da etapa). A 7100 exige a 7.10.0 literal.
    $v = $Script:Versao; $ve = [regex]::Escape($v)
    $m = Get-ManifestoT; if (-not $m) { return $false }
    $bat = Join-Path $Script:RaizPacoteT 'Manutencao-Windows.bat'; $cfg = Join-Path $Script:RaizPacoteT 'Config\config.json'
    $notas = [regex]::Match([IO.File]::ReadAllText($ScriptPath), '(?s)\.NOTES(.*?)#>').Groups[1].Value
    $res = [ordered]@{
        script = (Test-VersaoLinhagem -Versao $v -Minima '7.9.1' -Raiz (Split-Path -Parent $ScriptPath)); manifesto = ("$($m.ModuleVersion)" -eq $v)
        notas = ("$($m.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT ('CHANGELOG-v{0}.md' -f $v))) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.9.1.md'))
        bat = [IO.File]::Exists($bat) -and ([regex]::Matches([IO.File]::ReadAllText($bat), ('v{0}' -f $ve)).Count -ge 2)
        ps1 = ($notas -match $ve); config = [IO.File]::Exists($cfg) -and ("$(([IO.File]::ReadAllText($cfg) | ConvertFrom-Json)._esquema)" -match $ve)
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0}' -f ($f -join ', ')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'A15.2' -Tipo Contrato 'Exportações INALTERADAS desde a 7.7.0: as mesmas 9 funções no manifesto e no Export-ModuleMember (a divisão não expõe nada)' {
    $m = Get-ManifestoT; if (-not $m) { return $false }
    $esperadas = @('Invoke-ManutencaoWindows', 'Get-DecisaoPoliticaPerfil', 'Get-AutorizacaoRegra', 'Get-AvaliacaoUsoLocal', 'Get-LimiteInatividadeMesesUtc', 'Get-AvaliacaoAtividadeAD', 'Get-AvaliacaoPrivilegioAD', 'Get-MapaCores', 'Get-RazaoContraste')
    $psm = [IO.File]::ReadAllText($Script:Psm1T)
    $exp = @([regex]::Matches([regex]::Match($psm, '(?s)Export-ModuleMember\s+-Function\s+@\((.*?)\)').Groups[1].Value, "'([^']+)'") | ForEach-Object { $_.Groups[1].Value })
    (((@($m.FunctionsToExport) | Sort-Object) -join ',') -ceq (($esperadas | Sort-Object) -join ',')) -and (((@($exp) | Sort-Object) -join ',') -ceq (($esperadas | Sort-Object) -join ',')) }
Test-Caso -Id 'A15.3' -Tipo Contrato 'Codificação: todo .ps1/.psm1/.psd1 (entrada, módulo e as 15 partes, Tests, Tools) em UTF-8 COM BOM e só CRLF; README, CHANGELOG-v7.9.1 e TESTES-MANUAIS sem BOM e só CRLF' {
    $ruins = @()
    foreach ($f in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:RaizPacoteT -Recurse -File | Where-Object { $_.Extension -in '.ps1', '.psm1', '.psd1' -and $_.FullName -notmatch '\\Tests\\Resultados\\' })) {
        $b = [IO.File]::ReadAllBytes($f.FullName)
        $bom = ($b.Length -ge 3) -and ($b[0] -eq 0xEF) -and ($b[1] -eq 0xBB) -and ($b[2] -eq 0xBF)
        $lf = $false; for ($i = 0; $i -lt $b.Length; $i++) { if ($b[$i] -eq 10 -and ($i -eq 0 -or $b[$i - 1] -ne 13)) { $lf = $true; break } }
        if (-not $bom -or $lf) { $ruins += ('{0}{1}{2}' -f $f.FullName.Substring($Script:RaizPacoteT.Length + 1), $(if (-not $bom) { ' (sem BOM)' } else { '' }), $(if ($lf) { ' (LF)' } else { '' })) }
    }
    foreach ($rel in 'README.md', 'CHANGELOG-v7.9.1.md', 'Tests\TESTES-MANUAIS.md') {
        $p = Join-Path $Script:RaizPacoteT $rel
        if (-not [IO.File]::Exists($p)) { $ruins += "$rel ausente"; continue }
        $b = [IO.File]::ReadAllBytes($p)
        $bom = ($b.Length -ge 3) -and ($b[0] -eq 0xEF) -and ($b[1] -eq 0xBB) -and ($b[2] -eq 0xBF)
        $lf = $false; for ($i = 0; $i -lt $b.Length; $i++) { if ($b[$i] -eq 10 -and ($i -eq 0 -or $b[$i - 1] -ne 13)) { $lf = $true; break } }
        if ($bom -or $lf) { $ruins += ('{0}{1}{2}' -f $rel, $(if ($bom) { ' (com BOM)' } else { '' }), $(if ($lf) { ' (LF)' } else { '' })) }
    }
    if ($ruins.Count) { Write-Host ('      {0}' -f (($ruins | Select-Object -First 6) -join ' | ')) -ForegroundColor Yellow }
    $ruins.Count -eq 0 }
Test-Caso -Id 'A15.4' -Tipo Contrato 'Inventário de mutações INALTERADO desde a 7.9.0 (mesmo SHA-256): a divisão só move funções e a correção do motivo não acrescenta comando com efeito — o Test-Pacote recalcula os pontos e recusa ponto novo ou obsoleto' {
    $arq = Join-Path $Script:RaizPacoteT 'Tools\pontos-de-mutacao.json'
    if (-not [IO.File]::Exists($arq)) { return $false }
    # 7.10 — na 7.9.1 o inventário é o da 7.9.0 (mesmo SHA-256); uma versão POSTERIOR que mova pontos (a 7.10 moveu quatro para as
    # etapas do executor) só passa com o inventário REVISADO por ela (Versao = a do pacote) — o Test-Pacote recalcula os pontos
    if ($Script:Versao -eq '7.9.1') { return ((Get-Sha256BytesT ([IO.File]::ReadAllBytes($arq))) -eq '07BDE051006C7EB15E01D3B36BE20CBA314E2849C7CB6AFAA110FCD347D9419E') }
    $inv = [IO.File]::ReadAllText($arq) | ConvertFrom-Json
    (Test-VersaoLinhagem -Versao $Script:Versao -Minima '7.9.1' -Raiz (Split-Path -Parent $ScriptPath) -Estrita) -and ("$($inv.Versao)" -eq $Script:Versao) }
Test-Caso -Id 'A15.5' -Tipo Contrato 'CHANGELOG-v7.9.1: matriz pedido × entrega × evidência, mapa da divisão com as 15 partes, o que NÃO foi feito (DTO da telemetria, duplicação plano × histórico), Get-ContratoPublico, errata da 7.9.0 e NÃO TESTADO' {
    $p = Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.9.1.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p)
    $faltam = @($Script:MapaDivisaoT.Keys | Where-Object { -not $t.Contains($_) })
    $res = [ordered]@{
        matriz = ($t -match '(?m)^## 0\. Pedido × entrega × evidência'); partes = ($faltam.Count -eq 0)
        naoFeito = ($t -match '(?m)^## .*NÃO foi feito') -and ($t -match 'telemetria') -and ($t -match 'duplicação')
        contrato = ($t -match 'Get-ContratoPublico'); errata = ($t -match '(?m)^## .*Errata da 7\.9\.0'); naoTestado = ($t -match 'NÃO TESTADO')
    }
    $f = @($res.Keys | Where-Object { -not $res[$_] }); if ($f.Count) { Write-Host ('      {0} | partes ausentes: {1}' -f ($f -join ', '), ($faltam -join ',')) -ForegroundColor Yellow }
    $f.Count -eq 0 }
Test-Caso -Id 'A15.6' -Tipo Contrato 'README: título v7.9.1, seção 0.791 com o mapa da divisão (as 15 partes) e a estrutura (seção 1) atualizada' {
    $p = Join-Path $Script:RaizPacoteT 'README.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p)
    $sec = [regex]::Match($t, '(?ms)^## 0\.791 .*?(?=^## 0\.79 )').Value
    $est = [regex]::Match($t, '(?ms)^## 1\. Estrutura\s*$(.*?)^## ').Groups[1].Value
    $faltam = @($Script:MapaDivisaoT.Keys | Where-Object { -not $sec.Contains($_) })
    # 7.10 — título na versão DO PACOTE; a seção 0.791 (mapa da divisão) continua
    ($t -match ('^# Manutenção Windows Unificada — v{0}' -f [regex]::Escape($Script:Versao))) -and $sec -and ($faltam.Count -eq 0) -and ($est -match '7\.9\.1') -and ($est -match '02b') -and ($est -match '20b') }
}

# =============================================================================
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
