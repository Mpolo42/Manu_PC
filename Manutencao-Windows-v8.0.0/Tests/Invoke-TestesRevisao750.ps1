#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.5.0: políticas de perfis pela DECISÃO ÚNICA (Local365 > AD9Meses >
    Local180 > preservar), backup pela regra, privilégio no AD por associação
    transitiva, cobertura AD separada da atividade, migração da configuração,
    backup verificado, contraste e tela 7.5. Portátil: somente mocks, espiões e
    dados FICTÍCIOS (nenhuma exclusão, cópia de perfil real, LDAP ou relógio).

.DESCRIPTION
    Grupos:
      A1  matriz de aceite e bordas da decisão PURA (limites exatos, fim de mês,
          fevereiro/bissexto, UTC, 9 meses ≠ 270 dias, consultas incompletas, SID
          divergente, data futura, referência não vigente, escopo, sem fallback);
      A2  fluxo e executor com ESPIÕES de backup, remoção local e mutação: backup
          que falha, administrador/privilégio indeterminado, logon/sessão/processo
          novos, mudança de regra ([REPLANEJAR]), WhatIf, chamada direta, contas
          sem perfil, lote misto, manutenção completa e abertura sem exclusão;
      A3  privilégio no AD (tokenGroups transitivo, grupo primário, adminCount só
          veta, floresta, SIDs adicionais, erro de leitura) — defeito da rc8;
      A4  cobertura AD separada da atividade — defeito da rc8;
      A5  configuração versionada e migração (config antiga não é consentimento),
          chaves legadas, tarefas legadas e novas;
      A6  backup verificado da Local180 (pasta provisória, manifesto, espaço,
          nuvem, EFS, falha sem cópia válida, simulação sem cópia);
      A7  contraste (WCAG 4,5:1 contra a paleta efetiva; Claro/Escuro/Sem cores;
          terminal nunca alterado — desde a 7.3.2, salvo pelo tema Azul opcional,
          num único ponto: A7.5) — defeito da rc8 (#E4C07A em #FAFAFA);
      A8  tela 7.5 (título, resumo das políticas, tabela 80/100/120, paginação
          x/y, "(+N: ver 7)", renderização pura).
    Tipos: Reproducao (falha na 7.4.0-rc8), Regressao (contrato novo), Positivo
    (guarda), Contrato (estrutura verificada pelo parser).
    Integração real com AD, restauração e exclusão real: NÃO TESTADAS aqui (ver
    Tests\TESTES-MANUAIS.md, seção V — laboratório descartável).

.EXAMPLE
    .\Invoke-TestesRevisao750.ps1
    .\Invoke-TestesRevisao750.ps1 -ScriptPath <rc8>\Manutencao-Windows.ps1   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('A1', 'A2', 'A3', 'A4', 'A5', 'A6', 'A7', 'A8'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
# 7.7 — a tela é verificada pelos OBJETOS (segmentos {T, C}, palavras dos segmentos): Tests\TelaObjetos.ps1
. (Join-Path $raizTestes 'TelaObjetos.ps1')
$Script:H.Suite = 'Revisao750'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('A1', 'A2', 'A3', 'A4', 'A5', 'A6', 'A7', 'A8') -Solicitados $Grupos
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw750'
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
Write-Host ("Script: {0} | importação: {1} | PowerShell {2}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }
$Script:Tem75 = (Test-FuncaoExiste 'Get-DecisaoPoliticaPerfil') -and (Test-FuncaoExiste 'Invoke-PoliticasPerfis') -and (Test-FuncaoExiste 'Get-AutorizacaoRegra')
# 7.3.4 — contrato POR RELEASE (decisão do usuário: exclusão de perfis sem travas de configuração e SEM BACKUP, Local >180
# dias inclusive): até a 7.3.3 vale o contrato antigo dos casos marcados "7.3.4+"; a partir da 7.3.4-sem-travas, o novo
$Script:Desde734 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.4-sem-travas'
# 7.3.6 — contrato POR RELEASE nos casos marcados "7.3.6+" (opções 15 e 16 no menu Técnico, duas linhas a mais): até a 7.3.5
# vale o contrato antigo (Test-ReleaseAtualDesde e Get-OpcoesMenuContrato, do Harness)
$Script:Desde736 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.6-rede-impressao'
# 8.0.0 — contrato POR RELEASE nos casos marcados "8.0.0+" (opções 17, 18 e 19: três linhas a mais na coluna única do menu em
# 80 colunas e o título "--- ATENDIMENTO ---"; alturas MEDIDAS na rodada da 8.0.0); até a 7.3.7 vale o contrato acima
$Script:Desde800 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte'
$Script:OpcoesMenuT = @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath)
$Script:BkL180 = if ($Script:Desde734) { 'Nenhum' } else { 'Obrigatorio' }   # backup da regra Local >180 dias no release em teste
function Get-LogJ { return (@($Script:Log) -join "`n") }
# texto de um trecho SEM comentários (os contratos por parser valem para o código, não para a documentação)
function Get-CodigoSemComentarios { param([string]$Texto)
    $tk = $null; $er = $null; [void][System.Management.Automation.Language.Parser]::ParseInput($Texto, [ref]$tk, [ref]$er)
    $sb = New-Object System.Text.StringBuilder; $pos = 0
    foreach ($x in @($tk | Where-Object { $_.Kind -eq 'Comment' })) { [void]$sb.Append($Texto.Substring($pos, $x.Extent.StartOffset - $pos)); $pos = $x.Extent.EndOffset }
    [void]$sb.Append($Texto.Substring($pos)); return $sb.ToString() }

$Script:RaizPerfis = Join-Path $Script:H.TmpBase 'Users'
Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $Script:RaizPerfis -Force | Out-Null
$T0 = [datetime]::SpecifyKind([datetime]'2026-09-28T12:00:00', [DateTimeKind]::Utc)
$LIM9 = if ($Script:Tem75) { Get-LimiteInatividadeMesesUtc -AgoraUtc $T0 } else { $T0.AddMonths(-9) }
$DOM = 'S-1-5-21-7-7-7'; $SID_A = "$DOM-1101"; $SID_B = "$DOM-1102"; $SID_C = "$DOM-1103"; $SID_D = "$DOM-1104"
$MAQ = 'S-1-5-21-1-1-1'; $SID_L = "$MAQ-1005"; $SID_SP = "$MAQ-1010"; $SID_SP2 = "$MAQ-1011"; $SID_SP3 = "$MAQ-1012"
$DCS = @('dc1.empresa.exemplo', 'dc2.empresa.exemplo', 'dc3.empresa.exemplo')
$ADM_OK = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
$OKA = [pscustomobject]@{ Autorizado = $true; Motivos = @() }
$PERM_TODAS = [pscustomobject]@{ Local180 = $OKA; AD9Meses = $OKA; Local365 = $OKA; ExigirContaADDesabilitada = $false }
$REF = [pscustomobject]@{ Vigente = $true; AgoraUtc = $T0; Motivo = 'teste' }

# ---- evidências fictícias -------------------------------------------------
function New-Loc { param([double]$Dias, [datetime]$Agora = $T0) [pscustomobject]@{ Estado = 'Valido'; UltimoUsoUtc = $Agora.AddDays(-$Dias); Fonte = 'teste'; Confiabilidade = 'Confiavel'; Motivo = '' } }
function New-TopoT { param([string[]]$Dcs = $DCS, [bool]$Completo = $true, [string]$Raiz = $DOM, $NDom = 1)
    [pscustomobject]@{ Encontrado = $true; DominioSid = $DOM; DominioDns = 'empresa.exemplo'; Pdc = $Dcs[0]; DCs = @($Dcs | ForEach-Object { [pscustomobject]@{ Nome = $_; Site = 'Sede'; RODC = $false } })
                       Completo = $Completo; Origem = 'floresta'; Erros = @(); RaizFlorestaSid = $Raiz; RaizFlorestaDns = 'empresa.exemplo'; DominiosFloresta = $NDom } }
function New-ObjT { param([string]$Sid, $Ac = $null, [string]$Pg = '513', $Uac = 512, $Llt = $null)
    [pscustomobject]@{ Dn = "CN=$Sid"; Sam = 'conta'; Guid = "g-$Sid"; SidObjeto = $Sid; SidHistorico = @(); Uac = "$Uac"; LastLogonTimestamp = $Llt; Classes = @('user'); AdminCount = $Ac; PrimaryGroupId = $Pg } }
function New-BuscaT { param([object[]]$Obj) [pscustomobject]@{ Servidor = $DCS[0]; Sucesso = $true; Objetos = @($Obj); Erro = $null } }
function ConvertTo-FT { param([datetime]$D) $D.ToFileTimeUtc().ToString() }
function New-LeiT { param([string]$Dc, $Data, [string]$Sid, [bool]$Ok = $true) [pscustomobject]@{ Servidor = $Dc; Sucesso = $Ok; LastLogon = $(if ($Ok -and $Data) { ConvertTo-FT $Data } else { $null }); SidObjeto = $(if ($Ok) { $Sid } else { $null }); Erro = $(if ($Ok) { $null } else { 'tempo limite' }) } }
function Get-AvAD { param([string]$Sid = $SID_A, $Data = $T0.AddDays(-400), [datetime]$Agora = $T0, [string[]]$SemResposta = @(), $Topo = (New-TopoT), [string]$SidDivergente = '', $Uac = 512, $Llt = $null)
    $lim = Get-LimiteInatividadeMesesUtc -AgoraUtc $Agora
    $lei = @($DCS | ForEach-Object { if ($SemResposta -contains $_) { New-LeiT -Dc $_ -Data $null -Sid $Sid -Ok $false } else { New-LeiT -Dc $_ -Data $Data -Sid $(if ($SidDivergente -and $_ -eq $DCS[1]) { $SidDivergente } else { $Sid }) } })
    Get-AvaliacaoAtividadeAD -Sid $Sid -Topologia $Topo -Busca (New-BuscaT @(New-ObjT -Sid $Sid -Uac $Uac -Llt $Llt)) -Leituras $lei -LimiteUtc $lim -AgoraUtc $Agora }
function Get-Dec { param($Loc, $AD = $null, [string]$Tipo = 'Domínio', [object[]]$Prot = @(), $Perm = $PERM_TODAS, [string]$Escopo = 'Todas', $Ref = $REF, [bool]$SemPerfil = $false)
    Get-DecisaoPoliticaPerfil -Evidencia ([pscustomobject]@{ Tipo = $Tipo; SemPerfil = $SemPerfil; Local = $Loc; AD = $AD; Protecoes = @($Prot) }) -Referencia $Ref -Permissoes $Perm -Escopo $Escopo }
function Test-Dec { param($D, [string]$Regra, [string]$Backup, [string]$Estado = '')
    $ok = ($D.Regra -eq $Regra) -and ($D.Backup -eq $Backup) -and (-not $Estado -or $D.Estado -eq $Estado)
    if (-not $ok) { Write-Host ("      obtido: regra={0} backup={1} estado={2} | {3}" -f $D.Regra, $D.Backup, $D.Estado, (@($D.Motivos) -join ' / ')) -ForegroundColor Yellow }
    return $ok }

# ---- cenário integrado (espiões) ----------------------------------------------
$Script:RotasCim = @{}
function Set-RotaCim { param([string]$Chave, [scriptblock]$Corpo) $Script:RotasCim[$Chave] = $Corpo }
$Script:MockCim = {
    [CmdletBinding()] param([string]$ClassName, [string]$Filter, [string]$Namespace, [string]$Query)
    $chave = if ($Query) { 'QUERY' } else { $ClassName }
    if ($Script:RotasCim.ContainsKey($chave)) { return (& $Script:RotasCim[$chave] $Filter $Namespace $Query) }
    Register-Violacao 'Get-CimInstance' "classe não roteada: $chave"; throw "Get-CimInstance não roteado no teste: $chave"
}
$Script:StatsIniciais = @{}; foreach ($k in @($Script:Stats.Keys)) { $Script:StatsIniciais[$k] = $Script:Stats[$k] }
function New-DepsT { [pscustomobject]@{ PorSid = @{}; NaoResolvidos = @(); Completo = $true; Mapa = @{}
    Fontes = [ordered]@{ Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null }
                         Tarefas  = [pscustomobject]@{ Nome = 'Tarefas';  Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null } } } }
function Reset-Cenario {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear(); $Script:RotasCim = @{}
    foreach ($k in @($Script:StatsIniciais.Keys)) { $Script:Stats[$k] = $Script:StatsIniciais[$k] }
    $Script:Modulos.Clear(); $Script:ModulosDetalhe.Clear()
    $Script:Config = Get-DefaultConfig
    $Script:Estado.RunId = 'TESTE0000750'; $Script:Estado.ModoEfetivo = 'Corporativo'; $Script:Estado.Simulacao = $false
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.Cancelado = $false; $Script:Estado.PoliticaAtiva = 'Manual'
    $Script:Estado.ModulosSolicitados = $null; $Script:Estado.TarefasSolicitadas = @()
    foreach ($k in 'PoliticaInativosAD', 'PoliticasPerfis', 'TemaCores') { if ($Script:Estado.Contains($k)) { $Script:Estado[$k] = $null } }
    $Script:ContasLocaisCompleto = $true
    $Script:RelogioFixoUtc = $T0; Set-EvidenciaTemporalTeste -Utc $T0
    $Script:Ambiente = [pscustomobject]@{ Computador = 'PC-TESTE'; Administrador = $true; UsuarioSID = "$MAQ-9001"; PartOfDomain = $true; DominioDNS = 'empresa.exemplo'
                                          IngressoVerificado = $true; Sessoes = @(); SessoesCompleto = $true; SessoesResumo = 'nenhuma' }
    $Script:NaoPausar = $true; $Script:Silencioso = $true
}
function Set-Autorizado75 { param([bool]$L180 = $true, [bool]$AD9 = $true, [bool]$L365 = $true, [bool]$Conta = $true, [bool]$Dominio = $true)
    $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirPoliticaLocal180 = $L180; $Script:Config.PermitirPoliticaAD9Meses = $AD9; $Script:Config.PermitirPoliticaLocal365 = $L365
    $Script:Config.PermitirRemoverContaLocal = $Conta; $Script:Config.PermitirRemoverPerfilDominio = $Dominio
    $Script:Config.DestinoBackup = (Join-Path $Script:H.TmpBase 'bkp') }
function New-PerfilT { param([string]$Pasta, [string]$Sid, [double]$DiasUso, [bool]$Loaded = $false)
    $dir = Join-Path $Script:RaizPerfis $Pasta
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $uso = $T0.AddDays(-$DiasUso)
    [IO.Directory]::SetLastWriteTimeUtc($dir, $uso)
    [pscustomobject]@{ SID = $Sid; LocalPath = $dir; Special = $false; Loaded = $Loaded; LastUseTime = $uso } }
# $ADCen[SID] = data do maior logon AD | 'FALHA'; $ADDepois[SID] = valor a partir da 2ª consulta do SID
function Set-CenarioT { param([object[]]$Perfis, [hashtable]$Contas = @{}, $Admins = $ADM_OK, [hashtable]$AD = @{}, [hashtable]$ADDepois = @{}, $Priv = $null, [object[]]$Processos = @(), [bool]$BackupOk = $true)
    $Script:PerfisT = New-Object System.Collections.ArrayList; foreach ($p in @($Perfis)) { [void]$Script:PerfisT.Add($p) }
    $Script:ContasT = $Contas; $Script:AdminsT = $Admins; $Script:ADCen = $AD; $Script:ADDepois = $ADDepois; $Script:PrivT = $Priv; $Script:ProcT = @($Processos)
    $Script:BackupOkT = $BackupOk; $Script:ContAD = @{}; $Script:SessoesDepois = $null; $Script:ContSess = 0; $Script:HookBackupT = $null; $Script:ContasRemovidasT = @()
    Set-RotaCim 'Win32_UserProfile' { param($f) if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; @($Script:PerfisT | Where-Object { $_.SID -eq $s }) } else { @($Script:PerfisT) } }
    Set-RotaCim 'Win32_UserAccount' { param($f) if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; if ($Script:ContasT.ContainsKey($s) -and $Script:ContasRemovidasT -notcontains $s) { return @([pscustomobject]@{ SID = $s; Name = $Script:ContasT[$s].Nome }) } }; @() }
    Set-Mock 'Get-CimInstance' $Script:MockCim
    Set-Mock 'Test-Administrator' { $true }
    Set-Mock 'Get-SidsAdministradores' { $Script:AdminsT }
    Set-Mock 'Get-ContasLocaisMap' { $Script:ContasLocaisCompleto = $true; $m = @{}; foreach ($k in $Script:ContasT.Keys) { if ($Script:ContasRemovidasT -notcontains $k) { $m[$k] = $Script:ContasT[$k] } }; $m }
    Set-Mock 'Get-MachineSid' { $MAQ }
    Set-Mock 'Get-DependenciasDeContas' { New-DepsT }
    Set-Mock 'Update-SessoesAmbiente' { $Script:ContSess++
        $s = if ($Script:SessoesDepois -and $Script:ContSess -gt 1) { @($Script:SessoesDepois) } else { @() }
        $Script:Ambiente.Sessoes = $s; $Script:Ambiente.SessoesCompleto = $true; [pscustomobject]@{ Sessoes = $s; Completo = $true; Falhas = @() } }
    Set-Mock 'Test-ReferenciaTemporal' { param($Perfis) Set-EvidenciaTemporalTeste -Utc $T0; $true }
    Set-Mock 'Get-PrivilegioContaAD' { param($Sid, $CacheTopologia) Add-Chamada "AD:Privilegio:$Sid"
        if ($Script:PrivT -is [hashtable] -and $Script:PrivT.ContainsKey($Sid)) { return $Script:PrivT[$Sid] }
        [pscustomobject]@{ Privilegiada = $false; Codigo = 'AD_SEM_PRIVILEGIO'; Motivo = 'tokenGroups sem grupo protegido (teste)' } }
    Set-Mock 'Get-EvidenciaAtividadeAD' { param($Sid, $LimiteUtc, $AgoraUtc, $CacheTopologia, $Rotulo) Add-Chamada "AD:Atividade:$Sid"
        if (-not $Script:ContAD.ContainsKey($Sid)) { $Script:ContAD[$Sid] = 0 }; $Script:ContAD[$Sid]++
        $v = if ($Script:ContAD[$Sid] -gt 1 -and $Script:ADDepois.ContainsKey($Sid)) { $Script:ADDepois[$Sid] } elseif ($Script:ADCen.ContainsKey($Sid)) { $Script:ADCen[$Sid] } else { $T0.AddDays(-3) }
        $av = if ("$v" -eq 'FALHA') { Get-AvaliacaoAtividadeAD -Sid $Sid -LimiteUtc $LimiteUtc -AgoraUtc $AgoraUtc -ErroAdaptador 'servidor indisponível (teste)' } else { Get-AvAD -Sid $Sid -Data ([datetime]$v) }
        [pscustomobject]@{ Sid = $Sid; ConsultadoEmSeg = (Get-SegundosMonotonicos); ConsultadoEmParedeUtc = $T0.ToString('o'); OrigemTopologia = 'teste'; IdadeTopologiaSeg = 0; Topologia = $null; Busca = $null; Leituras = @(); Cancelado = $false; Avaliacao = $av } }
    Set-Mock 'Assert-CaminhoPerfil' { param($Caminho, $SidEsperado) $true }
    Set-Mock 'Get-ProcessosPorSid' { param($Sid) [pscustomobject]@{ Confiavel = $true; Processos = @($Script:ProcT); Erro = $null } }
    Set-Mock 'Backup-UserProfile' { param($Usuario, $Regra) Add-Chamada "Backup:$($Usuario.SID)"; if ($Script:HookBackupT) { & $Script:HookBackupT }
        if ($Script:BackupOkT) { $Script:Stats.BackupsCriados++ }; $Script:BackupOkT }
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
function Get-ItemT { param([string]$Sid) @(@($Script:Estado.PoliticasPerfis.Itens) | Where-Object { $_.SID -eq $Sid }) | Select-Object -First 1 }
function Show-DiagT { param([bool]$Ok) if (-not $Ok) {
        foreach ($i in @($Script:Estado.PoliticasPerfis.Itens)) { Write-Host ("      alvo {0}: {1}/{2} | ação {3} | backup {4} | {5}" -f $i.Nome, $i.Estado, $i.Regra, $i.Acao, $i.BackupResultado, (@($i.Motivos) -join ' / ')) -ForegroundColor Yellow }
        Write-Host ("      chamadas: {0}" -f (($Script:Chamadas | Group-Object | ForEach-Object { '{0}x{1}' -f $_.Name, $_.Count }) -join '; ')) -ForegroundColor Yellow
        foreach ($x in @($Script:Log | Where-Object { $_ -match 'ABORTADO|ERRO|BLOQUEADO|REPLANEJAR' } | Select-Object -First 5)) { Write-Host "      log: $x" -ForegroundColor Yellow } }
    return $Ok }

# =============================================================================
if (Test-Grupo 'A1') {
Write-Host ''; Write-Host '=== A1 — MATRIZ DE ACEITE (DECISÃO ÚNICA, PURA) ===' -ForegroundColor Cyan
$recente = $T0.AddDays(-10)
Test-Caso -Id 'A1.1' -Tipo Reproducao 'Local EXATAMENTE 180 dias, AD sem qualificar => preservar' {
    if (-not $Script:Tem75) { return $false }; Test-Dec (Get-Dec (New-Loc 180) (Get-AvAD -Data $recente)) 'Nenhuma' 'NaoSeAplica' 'Preservado' }
Test-Caso -Id 'A1.2' -Tipo Reproducao 'Local 181 dias, AD recente => Local180 com backup verificado (7.3.4+: Local180 SEM backup)' {
    if (-not $Script:Tem75) { return $false }; Test-Dec (Get-Dec (New-Loc 181) (Get-AvAD -Data $recente)) 'Local180' $Script:BkL180 'Autorizado' }
Test-Caso -Id 'A1.3' -Tipo Reproducao 'Local EXATAMENTE 365 dias, AD recente => Local180 com backup (7.3.4+: SEM backup)' {
    if (-not $Script:Tem75) { return $false }; Test-Dec (Get-Dec (New-Loc 365) (Get-AvAD -Data $recente)) 'Local180' $Script:BkL180 }
Test-Caso -Id 'A1.4' -Tipo Reproducao 'Local 366 dias, AD recente => Local365 SEM backup' {
    if (-not $Script:Tem75) { return $false }; Test-Dec (Get-Dec (New-Loc 366) (Get-AvAD -Data $recente)) 'Local365' 'Nenhum' }
Test-Caso -Id 'A1.5' -Tipo Reproducao 'Local 200 dias, AD >9 meses => AD9Meses SEM backup (explica que veio do AD)' {
    if (-not $Script:Tem75) { return $false }; $d = Get-Dec (New-Loc 200) (Get-AvAD -Data $LIM9.AddDays(-1))
    (Test-Dec $d 'AD9Meses' 'Nenhum') -and ($d.Origem -eq 'AD') -and ($d.Explicacao -match 'classificação pelo AD') -and ($null -ne $d.Datas.LocalUtc) -and ($null -ne $d.Datas.ADUtc) }
Test-Caso -Id 'A1.6' -Tipo Reproducao 'Local 400 dias, AD >9 meses => Local365 (precedência), UMA regra, SEM backup' {
    if (-not $Script:Tem75) { return $false }; $d = Get-Dec (New-Loc 400) (Get-AvAD -Data $LIM9.AddDays(-1))
    (Test-Dec $d 'Local365' 'Nenhum') -and ($d.Regras.AD9Meses.Satisfeita -eq $true) -and (@($d.Acoes) -join ',') -eq 'RemoverPerfil' }
Test-Caso -Id 'A1.7' -Tipo Reproducao 'AD EXATAMENTE 9 meses, local 181 => Local180 com backup (7.3.4+: SEM backup)' {
    if (-not $Script:Tem75) { return $false }; Test-Dec (Get-Dec (New-Loc 181) (Get-AvAD -Data $LIM9)) 'Local180' $Script:BkL180 }
Test-Caso -Id 'A1.8' -Tipo Reproducao 'AD >9 meses e uso local RECENTE (10 dias) => AD9Meses (independente do uso local); sessão/carregado continuam bloqueando' {
    if (-not $Script:Tem75) { return $false }
    $a = Get-Dec (New-Loc 10) (Get-AvAD -Data $LIM9.AddDays(-30))
    $b = Get-Dec (New-Loc 10) (Get-AvAD -Data $LIM9.AddDays(-30)) -Prot @('[SESSAO] sessão ativa/desconectada (Disc)')
    $c = Get-Dec (New-Loc 10) (Get-AvAD -Data $LIM9.AddDays(-30)) -Prot @('[CARREGADO] perfil carregado (em uso)')
    (Test-Dec $a 'AD9Meses' 'Nenhum' 'Autorizado') -and ($b.Estado -eq 'Bloqueado') -and ($c.Estado -eq 'Bloqueado') -and (@($b.AcoesPermitidas).Count -eq 0) }
Test-Caso -Id 'A1.9' -Tipo Reproducao 'Falha do AD, local 181 => Local180 só com a prova local (AD indisponível NÃO é inativo) (7.3.4+: SEM backup)' {
    if (-not $Script:Tem75) { return $false }
    $falha = Get-AvaliacaoAtividadeAD -Sid $SID_A -LimiteUtc $LIM9 -AgoraUtc $T0 -ErroAdaptador 'indisponível'
    $d = Get-Dec (New-Loc 181) $falha
    (Test-Dec $d 'Local180' $Script:BkL180) -and ($d.Regras.AD9Meses.Satisfeita -eq $false) -and ($d.Regras.AD9Meses.Indeterminada -eq $true) }
Test-Caso -Id 'A1.10' -Tipo Reproducao 'Local desconhecido e AD sem prova => preservar (Indeterminado), nenhuma ação' {
    if (-not $Script:Tem75) { return $false }
    $d = Get-Dec ([pscustomobject]@{ Estado = 'SemFonte' }) (Get-AvAD -Data $LIM9.AddDays(-30) -SemResposta @($DCS[2]))
    (Test-Dec $d 'Nenhuma' 'NaoSeAplica' 'Indeterminado') -and (@($d.AcoesPermitidas).Count -eq 0) }
Test-Caso -Id 'A1.11' -Tipo Reproducao 'Regra satisfeita SEM permissão => bloqueio explícito (NaoAutorizado), SEM cair em outra regra' {
    if (-not $Script:Tem75) { return $false }
    $perm = [pscustomobject]@{ Local180 = $OKA; AD9Meses = $OKA; Local365 = [pscustomobject]@{ Autorizado = $false; Motivos = @('[TRAVA] política Local >365 dias desligada') }; ExigirContaADDesabilitada = $false }
    $d = Get-Dec (New-Loc 400) (Get-AvAD -Data $LIM9.AddDays(-30)) -Perm $perm
    (Test-Dec $d 'Local365' 'Nenhum' 'NaoAutorizado') -and (@($d.AcoesPermitidas).Count -eq 0) -and ((@($d.Motivos) -join ' ') -match 'TRAVA') }
Test-Caso -Id 'A1.12' -Tipo Reproducao 'Escopo só FILTRA: opção Local180 com alvo Local365 => ForaDoEscopo e o backup continua o da regra (Nenhum)' {
    if (-not $Script:Tem75) { return $false }
    $d = Get-Dec (New-Loc 400) (Get-AvAD -Data $recente) -Escopo 'Local180'
    (Test-Dec $d 'Local365' 'Nenhum' 'ForaDoEscopo') -and ((Get-CodigosMotivo $d.Motivos) -contains 'REGRA_EFETIVA') }
Test-Caso -Id 'A1.13' -Tipo Regressao 'Fim de mês: agora 31/03 => limite de 9 meses 30/06 (calendário); logon 1 s antes do limite é inativo, no limite não' {
    if (-not $Script:Tem75) { return $false }
    $ag = [datetime]::SpecifyKind([datetime]'2026-03-31T12:00:00', [DateTimeKind]::Utc); $lim = Get-LimiteInatividadeMesesUtc -AgoraUtc $ag
    $ref = [pscustomobject]@{ Vigente = $true; AgoraUtc = $ag; Motivo = 't' }
    $a = Get-Dec (New-Loc 10 -Agora $ag) (Get-AvAD -Data $lim.AddSeconds(-1) -Agora $ag) -Ref $ref
    $b = Get-Dec (New-Loc 10 -Agora $ag) (Get-AvAD -Data $lim -Agora $ag) -Ref $ref
    ($lim -eq [datetime]::SpecifyKind([datetime]'2025-06-30T12:00:00', [DateTimeKind]::Utc)) -and ($a.Regra -eq 'AD9Meses') -and ($b.Regra -eq 'Nenhuma') }
Test-Caso -Id 'A1.14' -Tipo Regressao 'Fevereiro e ano bissexto: 30/11/2028 => 29/02/2028; 30/11/2029 => 28/02/2029' {
    if (-not $Script:Tem75) { return $false }
    $u = { param($s) [datetime]::SpecifyKind([datetime]$s, [DateTimeKind]::Utc) }
    ((Get-LimiteInatividadeMesesUtc -AgoraUtc (& $u '2028-11-30T00:00:00')) -eq (& $u '2028-02-29T00:00:00')) -and
    ((Get-LimiteInatividadeMesesUtc -AgoraUtc (& $u '2029-11-30T00:00:00')) -eq (& $u '2029-02-28T00:00:00')) }
Test-Caso -Id 'A1.15' -Tipo Regressao '9 meses NÃO são 270 dias: logon há 272 dias (> 270, < 9 meses de calendário) => não é AD9Meses' {
    if (-not $Script:Tem75) { return $false }
    $d = Get-Dec (New-Loc 10) (Get-AvAD -Data $T0.AddDays(-272))
    (($T0 - $LIM9).TotalDays -gt 272) -and ($d.Regra -eq 'Nenhuma') -and ($d.Regras.AD9Meses.Codigo -eq 'AD_RECENTE') }
Test-Caso -Id 'A1.16' -Tipo Regressao 'UTC: "agora" com Kind Local é convertido; mesma decisão que em UTC' {
    if (-not $Script:Tem75) { return $false }
    $refL = [pscustomobject]@{ Vigente = $true; AgoraUtc = $T0.ToLocalTime(); Motivo = 't' }
    $a = Get-Dec (New-Loc 181) (Get-AvAD -Data $recente); $b = Get-Dec (New-Loc 181) (Get-AvAD -Data $recente) -Ref $refL
    ($a.Regra -eq $b.Regra) -and ($b.Regra -eq 'Local180') -and ($b.Datas.AgoraUtc.Kind -eq [DateTimeKind]::Utc) -and ($b.Datas.AgoraUtc -eq $T0) }
Test-Caso -Id 'A1.17' -Tipo Reproducao 'Consulta AD incompleta (1 DC sem resposta) com logons antigos => sem AD9Meses (Indeterminado); nunca "inativo"' {
    if (-not $Script:Tem75) { return $false }
    $d = Get-Dec (New-Loc 10) (Get-AvAD -Data $LIM9.AddDays(-60) -SemResposta @($DCS[1]))
    ($d.Regra -eq 'Nenhuma') -and ($d.Estado -eq 'Indeterminado') -and ($d.Regras.AD9Meses.Codigo -eq 'AD_COBERTURA_INCOMPLETA') }
Test-Caso -Id 'A1.18' -Tipo Regressao 'SID divergente num DC => sem AD9Meses; data futura local => nenhuma regra (inconsistência)' {
    if (-not $Script:Tem75) { return $false }
    $a = Get-Dec (New-Loc 10) (Get-AvAD -Data $LIM9.AddDays(-60) -SidDivergente "$DOM-9999")
    $b = Get-Dec ([pscustomobject]@{ Estado = 'Futuro'; UltimoUsoUtc = $T0.AddDays(2); Fonte = 't'; Motivo = 'futuro' }) (Get-AvAD -Data $LIM9.AddDays(-60))
    ($a.Regras.AD9Meses.Codigo -eq 'AD_SID_DIVERGENTE') -and ($a.Regra -eq 'Nenhuma') -and ($b.Regra -eq 'Nenhuma') -and ($b.Estado -eq 'Indeterminado') -and ($b.Regras.AD9Meses.Codigo -eq 'LOCAL_DATA_FUTURA') }
Test-Caso -Id 'A1.19' -Tipo Regressao 'Só lastLogonTimestamp (nenhum DC com lastLogon) não prova AD9Meses; conta DESABILITADA com logon recente não é inativa' {
    if (-not $Script:Tem75) { return $false }
    $a = Get-Dec (New-Loc 10) (Get-AvAD -Data $null -Llt (ConvertTo-FT $LIM9.AddDays(-90)))
    $b = Get-Dec (New-Loc 10) (Get-AvAD -Data $T0.AddDays(-2) -Uac 514)
    ($a.Regra -eq 'Nenhuma') -and ($a.Regras.AD9Meses.Codigo -eq 'AD_SEM_LOGON') -and ($b.Regra -eq 'Nenhuma') -and ($b.Regras.AD9Meses.Codigo -eq 'AD_RECENTE') }
Test-Caso -Id 'A1.20' -Tipo Regressao 'Referência temporal NÃO vigente => nenhuma regra, [RELOGIO], Indeterminado' {
    if (-not $Script:Tem75) { return $false }
    $d = Get-Dec (New-Loc 400) (Get-AvAD -Data $LIM9.AddDays(-60)) -Ref ([pscustomobject]@{ Vigente = $false; AgoraUtc = $T0; Motivo = 'sem prova' })
    ($d.Regra -eq 'Nenhuma') -and ($d.Estado -eq 'Indeterminado') -and ((Get-CodigosMotivo $d.Motivos) -contains 'RELOGIO') }
Test-Caso -Id 'A1.21' -Tipo Reproducao 'Conta local SEM perfil: só Local365 com LastLogon confiável; 200 dias => nada (nunca backup fictício); sem LastLogon => nada' {
    if (-not $Script:Tem75) { return $false }
    $a = Get-Dec (New-Loc 500) $null -Tipo 'Local' -SemPerfil $true
    $b = Get-Dec (New-Loc 200) $null -Tipo 'Local' -SemPerfil $true
    $c = Get-Dec ([pscustomobject]@{ Estado = 'SemFonte' }) $null -Tipo 'Local' -SemPerfil $true
    (Test-Dec $a 'Local365' 'Nenhum') -and ((@($a.Acoes) -join ',') -eq 'RemoverContaLocal') -and ($b.Regra -eq 'Nenhuma') -and ($b.Regras.Local180.Codigo -eq 'SEM_PERFIL') -and ($c.Regra -eq 'Nenhuma') }
Test-Caso -Id 'A1.22' -Tipo Regressao 'Identidade LOCAL com perfil: ações mostram CONTA + perfil; domínio: só o perfil (AD preservado) (7.3.4+: sem a ação BackupVerificado)' {
    if (-not $Script:Tem75) { return $false }
    $a = Get-Dec (New-Loc 200) $null -Tipo 'Local'; $b = Get-Dec (New-Loc 10) (Get-AvAD -Data $LIM9.AddDays(-9))
    ((@($a.Acoes) -join ',') -eq $(if ($Script:Desde734) { 'RemoverContaLocal,RemoverPerfil' } else { 'BackupVerificado,RemoverContaLocal,RemoverPerfil' })) -and ((@($b.Acoes) -join ',') -eq 'RemoverPerfil') }
}

# =============================================================================
if (Test-Grupo 'A2') {
Write-Host ''; Write-Host '=== A2 — FLUXO E EXECUTOR COM ESPIÕES ===' -ForegroundColor Cyan
Test-Caso -Id 'A2.1' -Tipo Reproducao 'Local180: backup que FALHA => zero remoções (nenhum Remove-CimInstance, conta ou nativo) (7.3.4+: SEM backup — nunca chamado; remove só o perfil de domínio)' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-Autorizado75
    Set-CenarioT -Perfis @((New-PerfilT 'maria.EMPRESA' $SID_A 200)) -AD @{ $SID_A = $T0.AddDays(-5) } -BackupOk $false
    $e = Invoke-FluxoT -Escopo 'Local180'
    if ($Script:Desde734) { Show-DiagT (($null -eq $e) -and ((Get-Chamadas 'Backup:*') -eq 0) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_A") -eq 1) -and ((Get-ItemT $SID_A).Acao -eq 'Removido') -and ((Get-ItemT $SID_A).BackupResultado -eq 'SEM BACKUP')) }
    else { Show-DiagT (($null -eq $e) -and ((Get-Chamadas "Backup:$SID_A") -eq 1) -and ((Get-Mut) -eq 0) -and ((Get-ItemT $SID_A).Acao -like 'Falha*')) } }
Test-Caso -Id 'A2.2' -Tipo Reproducao 'Administrador local, privilégio AD indeterminado e conta privilegiada no AD => zero remoções e zero backups' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-Autorizado75
    $adm = [pscustomobject]@{ Sids = @($SID_A); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
    $priv = @{ $SID_B = [pscustomobject]@{ Privilegiada = $null; Codigo = 'AD_GRUPOS_NAO_VERIFICADOS'; Motivo = 'tokenGroups não lido' }; $SID_C = [pscustomobject]@{ Privilegiada = $true; Codigo = 'AD_PRIVILEGIADA'; Motivo = 'Domain Admins' } }
    Set-CenarioT -Perfis @((New-PerfilT 'a' $SID_A 400), (New-PerfilT 'b' $SID_B 400), (New-PerfilT 'c' $SID_C 200)) -Admins $adm -Priv $priv -AD @{ $SID_C = $LIM9.AddDays(-30) }
    $e = Invoke-FluxoT
    $ia = Get-ItemT $SID_A; $ib = Get-ItemT $SID_B; $ic = Get-ItemT $SID_C
    Show-DiagT (($null -eq $e) -and ((Get-Mut) -eq 0) -and ((Get-Chamadas 'Backup:*') -eq 0) -and ($ia.Estado -eq 'Bloqueado') -and ($ib.Estado -eq 'Indeterminado') -and ($ic.Estado -eq 'Bloqueado') -and
        ((Get-CodigosMotivo $ic.Motivos) -contains 'AD_PRIVILEGIADA')) }
Test-Caso -Id 'A2.3' -Tipo Reproducao 'AD9Meses: logon NOVO no AD depois da confirmação (revalidação) => aborta; zero mutações' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-Autorizado75
    Set-CenarioT -Perfis @((New-PerfilT 'maria.EMPRESA' $SID_A 10)) -AD @{ $SID_A = $LIM9.AddDays(-30) } -ADDepois @{ $SID_A = $T0.AddMinutes(-2) }
    $e = Invoke-FluxoT -Escopo 'AD9Meses'
    Show-DiagT (($null -eq $e) -and ((Get-ItemT $SID_A).Regra -eq 'AD9Meses') -and ((Get-Mut) -eq 0) -and ((Get-ItemT $SID_A).Acao -eq 'Abortado na revalidação')) }
Test-Caso -Id 'A2.4' -Tipo Regressao 'Sessão que surge depois da avaliação e processo do SID => abortam; nunca encerra processo nas regras sem backup' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-Autorizado75
    Set-CenarioT -Perfis @((New-PerfilT 'maria.EMPRESA' $SID_A 10)) -AD @{ $SID_A = $LIM9.AddDays(-30) }
    $Script:SessoesDepois = @([pscustomobject]@{ Usuario = 'maria'; SID = $SID_A; Sessao = 'rdp-tcp#3'; Estado = 'Ativa' })
    $e1 = Invoke-FluxoT -Escopo 'AD9Meses'; $m1 = Get-Mut
    Reset-Cenario; Set-Autorizado75; $Script:Config.ForcarEncerramentoProcessos = $true
    Set-CenarioT -Perfis @((New-PerfilT 'maria.EMPRESA' $SID_A 10)) -AD @{ $SID_A = $LIM9.AddDays(-30) } -Processos @([pscustomobject]@{ Nome = 'explorer.exe'; ProcessId = 4242 })
    $e2 = Invoke-FluxoT -Escopo 'AD9Meses'
    Show-DiagT (($null -eq $e1) -and ($null -eq $e2) -and ($m1 -eq 0) -and ((Get-Mut) -eq 0) -and ((Get-LogJ) -match 'NUNCA encerram processos')) }
Test-Caso -Id 'A2.5' -Tipo Reproducao 'Regra muda entre confirmação e revalidação (Local180 -> AD9Meses): [REPLANEJAR], NENHUM backup e zero mutações' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-Autorizado75
    Set-CenarioT -Perfis @((New-PerfilT 'maria.EMPRESA' $SID_A 200)) -AD @{ $SID_A = 'FALHA' } -ADDepois @{ $SID_A = $LIM9.AddDays(-30) }
    $e = Invoke-FluxoT -Escopo 'Todas'
    Show-DiagT (($null -eq $e) -and ((Get-ItemT $SID_A).Regra -eq 'Local180') -and ((Get-Chamadas 'Backup:*') -eq 0) -and ((Get-Mut) -eq 0) -and ((Get-LogJ) -match 'ABORTADO \[REPLANEJAR\]: a regra efetiva mudou de Local >180 dias para AD >9 meses')) }
Test-Caso -Id 'A2.6' -Tipo Reproducao 'Regra muda DURANTE o backup (Local180 confirmada): revalidação pós-backup aborta; remoção com backup nunca vira sem backup (7.3.4+: regra muda ANTES da revalidação final => [REPLANEJAR]; nenhum backup)' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-Autorizado75
    Set-CenarioT -Perfis @((New-PerfilT 'maria.EMPRESA' $SID_A 200)) -AD @{ $SID_A = $T0.AddDays(-5) }
    if ($Script:Desde734) {
        # 7.3.4 — sem backup não há a janela "durante o backup": a regra muda entre a avaliação e a revalidação (o AD passa a
        # dar a AD >9 meses) e a revalidação aborta [REPLANEJAR] — uma regra nunca vira outra em silêncio
        $Script:ADDepois[$SID_A] = $LIM9.AddDays(-30)
        $e = Invoke-FluxoT -Escopo 'Local180'
        Show-DiagT (($null -eq $e) -and ((Get-Chamadas 'Backup:*') -eq 0) -and ((Get-Mut) -eq 0) -and ((Get-LogJ) -match 'REPLANEJAR')) }
    else {
        $Script:HookBackupT = { $Script:ADCen[$SID_A] = $LIM9.AddDays(-30); $Script:ADDepois[$SID_A] = $LIM9.AddDays(-30) }
        $e = Invoke-FluxoT -Escopo 'Local180'
        Show-DiagT (($null -eq $e) -and ((Get-Chamadas 'Backup:*') -eq 1) -and ((Get-Mut) -eq 0) -and ((Get-LogJ) -match 'REPLANEJAR')) } }
Test-Caso -Id 'A2.7' -Tipo Reproducao 'WhatIf com as TRÊS regras e conta sem perfil: zero cópias, zero remoções, zero comandos nativos; cada alvo "Simulado"' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-Autorizado75; $Script:Estado.Simulacao = $true
    $contas = @{ $SID_SP = [pscustomobject]@{ Nome = 'semperfil'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-500) } }
    Set-CenarioT -Perfis @((New-PerfilT 'p180' $SID_A 200), (New-PerfilT 'pad' $SID_B 10), (New-PerfilT 'p365' $SID_C 400)) -Contas $contas -AD @{ $SID_A = $T0.AddDays(-5); $SID_B = $LIM9.AddDays(-30); $SID_C = $T0.AddDays(-5) }
    Reset-Mock 'Backup-UserProfile'   # o backup REAL em simulação: valida o destino, nada é copiado
    $tmpOrig = $env:TEMP; $env:TEMP = Join-Path $env:SystemRoot 'Temp'
    try { $e = Invoke-FluxoT -Escopo 'Todas' } finally { $env:TEMP = $tmpOrig }
    $itens = @(@($Script:Estado.PoliticasPerfis.Itens) | Where-Object { $_.Estado -eq 'Autorizado' })
    Show-DiagT (($null -eq $e) -and ($itens.Count -eq 4) -and (@($itens | Where-Object { $_.Acao -ne 'Simulado' }).Count -eq 0) -and ((Get-Mut) -eq 0) -and
        (-not (Microsoft.PowerShell.Management\Test-Path -LiteralPath (Join-Path $Script:H.TmpBase 'bkp'))) -and ($Script:Stats.BackupsCriados -eq 0) -and ("$($Script:Modulos[$Script:NomesModuloRegra['Todas']])" -eq 'SIMULADO')) }
Test-Caso -Id 'A2.8' -Tipo Reproducao 'Chamada DIRETA ao executor com a política antiga "Manual" num alvo cuja regra efetiva é Local365 => aborta (REPLANEJAR); zero backup e mutação' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-Autorizado75
    Set-CenarioT -Perfis @((New-PerfilT 'joao.EMPRESA' $SID_A 400)) -AD @{ $SID_A = $T0.AddDays(-5) }
    $u = [pscustomobject]@{ Nome = 'joao.EMPRESA'; SID = $SID_A; Perfil = (Join-Path $Script:RaizPerfis 'joao.EMPRESA'); Tipo = 'Domínio' }
    $r = & { Remove-UserProfileControlled -Usuario $u -Dias 180 -Politica 'Manual' } 6> $null
    Show-DiagT (($r -eq $false) -and ((Get-Chamadas 'Backup:*') -eq 0) -and ((Get-Mut) -eq 0) -and ((Get-LogJ) -match 'REPLANEJAR.*Local >180 dias para Local >365 dias')) }
Test-Caso -Id 'A2.9' -Tipo Regressao 'Contas locais sem perfil: LastLogon >365 removida (conta, sem backup); LastLogon de 200 dias e sem LastLogon NUNCA' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-Autorizado75
    $contas = @{ $SID_SP = [pscustomobject]@{ Nome = 'velha'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-500) }
                 $SID_SP2 = [pscustomobject]@{ Nome = 'media'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-200) }
                 $SID_SP3 = [pscustomobject]@{ Nome = 'nunca'; Desabilitada = $false; Bloqueada = $false; LastLogon = $null } }
    Set-CenarioT -Perfis @() -Contas $contas
    Set-Mock 'Test-ComandoDisponivel' { param($Nome) $true }
    $e = Invoke-FluxoT -Escopo 'Todas'
    $n = @(Get-Chamadas 'MUT:Remove-LocalUser:*')
    Show-DiagT (($null -eq $e) -and ((Get-Chamadas "MUT:Remove-LocalUser:$SID_SP") -eq 1) -and ((Get-Chamadas 'MUT:Remove-LocalUser:*') -eq 1) -and ((Get-Chamadas 'Backup:*') -eq 0) -and
        ((Get-ItemT $SID_SP2).Regra -eq 'Nenhuma') -and ((Get-ItemT $SID_SP3).Estado -eq 'Indeterminado')) }
Test-Caso -Id 'A2.10' -Tipo Reproducao 'Lote MISTO (Local180 + AD9Meses + Local365): uma execução por SID, backup só na Local180, regra certa a cada alvo e totais com/sem backup (7.3.4+: nenhum backup; totais "todos SEM BACKUP")' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-Autorizado75
    Set-CenarioT -Perfis @((New-PerfilT 'p180' $SID_A 200), (New-PerfilT 'pad' $SID_B 10), (New-PerfilT 'p365' $SID_C 400)) -AD @{ $SID_A = $T0.AddDays(-5); $SID_B = $LIM9.AddDays(-30); $SID_C = $LIM9.AddDays(-30) }
    $e = Invoke-FluxoT -Escopo 'Todas'
    $txt = Get-TextoTotaisSelecao -Itens @(@($Script:Estado.PoliticasPerfis.Itens) | Where-Object { $_.Estado -eq 'Autorizado' })
    $bk = if ($Script:Desde734) { ((Get-Chamadas 'Backup:*') -eq 0) -and ($txt -match '3 alvo\(s\) — todos SEM BACKUP \(Local >180 dias: 1 · AD >9 meses: 1 · Local >365 dias: 1\)') }
          else { ((Get-Chamadas 'Backup:*') -eq 1) -and ((Get-Chamadas "Backup:$SID_A") -eq 1) -and ($txt -match '3 alvo\(s\) — 1 com backup verificado \(Local >180 dias\) · 2 SEM BACKUP \(AD >9 meses: 1 · Local >365 dias: 1\)') }
    Show-DiagT (($null -eq $e) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_A") -eq 1) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_B") -eq 1) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_C") -eq 1) -and
        $bk -and ((Get-ItemT $SID_C).Regra -eq 'Local365') -and ((Get-ItemT $SID_B).Regra -eq 'AD9Meses')) }
Test-Caso -Id 'A2.11' -Tipo Regressao 'Manutenção completa e abertura: só AVALIAÇÃO (nunca Remover); preparação inicial não chama políticas nem executores' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; $Script:Estado.ModoEfetivo = 'Interativo'
    Set-Mock 'Invoke-PoliticasPerfis' { param($Escopo, $Acao, $Origem, [switch]$ConsultarAD, $NomeModulo) Add-Chamada ("Politicas:{0}:{1}:{2}" -f $Escopo, $Acao, [bool]$ConsultarAD) }
    Set-Mock 'Invoke-PreparacaoInicial' { Add-Chamada 'Preparacao' }
    Set-Mock 'Start-ServicingSistema' { [CmdletBinding()] param($Origem) }
    Set-Mock 'Start-Cleanup' { [CmdletBinding()] param([switch]$Rapida) }
    & { Start-FullMaintenance -Origem 'Menu' } *> $null
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $tk = $null; $er = $null; $ast = (Get-AstCodigo -Caminho $ScriptPath)
    $txt = @(foreach ($n in 'Invoke-PreparacaoInicial', 'Initialize-Application') { $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true); if ($f) { $f.Extent.Text } else { '<ausente>' } }) -join "`n"
    ((Get-Chamadas 'Politicas:Todas:Avaliar:False') -eq 1) -and ((Get-Chamadas 'Politicas:*:Remover:*') -eq 0) -and ($txt -notmatch '<ausente>') -and
    ($txt -notmatch 'Invoke-PoliticasPerfis|Remove-UserProfileControlled|Remove-ContaLocalSemPerfil|Invoke-GestaoUsuarios|Invoke-PoliticaInativos') }
Test-Caso -Id 'A2.12' -Tipo Regressao 'Avaliar (mesmo com tudo autorizado) nunca copia nem remove' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-Autorizado75
    Set-CenarioT -Perfis @((New-PerfilT 'p180' $SID_A 200), (New-PerfilT 'p365' $SID_C 400)) -AD @{ $SID_A = $T0.AddDays(-5) }
    $e = Invoke-FluxoT -Escopo 'Todas' -Acao 'Avaliar'
    Show-DiagT (($null -eq $e) -and ((Get-Mut) -eq 0) -and ((Get-Chamadas 'Backup:*') -eq 0) -and ($Script:Estado.PoliticasPerfis.Contadores.Autorizados -eq 2) -and ($Script:Estado.PoliticasPerfis.Modo -eq 'Avaliacao')) }
Test-Caso -Id 'A2.13' -Tipo Contrato 'Parser: nenhuma escrita LDAP ou cmdlet AD de alteração no CÓDIGO do script (comentários excluídos); AD só por leitura (Search/Bind)' {
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $txt = Get-CodigoSemComentarios ((Get-TextoCodigo -Caminho $ScriptPath))
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $tk = $null; $er = $null; $ast = (Get-AstCodigo -Caminho $ScriptPath)
    $cmds = @($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ -match '^(Set|Remove|Disable|Enable|New|Move|Rename|Unlock|Add|Clear)-AD' })
    $membros = @($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true) | ForEach-Object { "$($_.Member)" } | Where-Object { $_ -in @('CommitChanges', 'DeleteTree', 'Put', 'PutEx', 'InvokeSet', 'SetPassword', 'Rename', 'MoveTo') })
    ($txt -notmatch 'ModifyRequest|AddRequest|DeleteRequest|ModifyDNRequest') -and ($cmds.Count -eq 0) -and ($membros.Count -eq 0) -and ($txt -match 'SearchRequest') }
Test-Caso -Id 'A2.14' -Tipo Reproducao 'Automação SEM autorização da regra: BLOQUEADO; menu SEM autorização: só avaliação (7.3.4+: sem chave a regra não fica sem autorização — a tarefa remove; o menu sem operador recusa a confirmação)' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-Autorizado75 -AD9 $false
    Set-CenarioT -Perfis @((New-PerfilT 'pad' $SID_B 10)) -AD @{ $SID_B = $LIM9.AddDays(-30) }
    $e1 = Invoke-FluxoT -Escopo 'AD9Meses'
    $st1 = "$($Script:Modulos[$Script:NomesModuloRegra['AD9Meses']])"; $mut1 = Get-Chamadas "MUT:Remove-CimInstance:$SID_B"
    Reset-Cenario; Set-Autorizado75 -AD9 $false; $Script:Estado.ModoEfetivo = 'Interativo'
    Set-CenarioT -Perfis @((New-PerfilT 'pad' $SID_B 10)) -AD @{ $SID_B = $LIM9.AddDays(-30) }
    try { & { Invoke-PoliticasPerfis -Escopo 'AD9Meses' -Acao 'Remover' -Origem 'Menu' -ConsultarAD } *> $null } catch { }
    if ($Script:Desde734) { Show-DiagT (($null -eq $e1) -and ($st1 -ne 'BLOQUEADO') -and ($mut1 -eq 1) -and ($Script:Estado.PoliticasPerfis.Modo -eq 'Remocao') -and ((Get-ItemT $SID_B).Estado -eq 'Autorizado') -and ((Get-Mut) -eq 0)) }
    else { ($null -eq $e1) -and ($st1 -eq 'BLOQUEADO') -and ($Script:Estado.PoliticasPerfis.Modo -eq 'Avaliacao') -and ((Get-ItemT $SID_B).Estado -eq 'NaoAutorizado') -and ((Get-Mut) -eq 0) } }
}

# =============================================================================
if (Test-Grupo 'A3') {
Write-Host ''; Write-Host '=== A3 — PRIVILÉGIO NO AD (ASSOCIAÇÃO TRANSITIVA) ===' -ForegroundColor Cyan
function Get-PrivT { param($Ac = $null, [string]$Pg = '513', [string[]]$TG = @("$DOM-513"), [bool]$Leu = $true, $Topo = (New-TopoT), [string[]]$Extra = @(), [string]$SidLido = $SID_A)
    $g = if ($Leu) { [pscustomobject]@{ Servidor = $DCS[0]; Sucesso = $true; TokenGroups = @($TG); SidObjeto = $SidLido; Erro = $null } } else { [pscustomobject]@{ Servidor = $DCS[0]; Sucesso = $false; TokenGroups = @(); SidObjeto = $null; Erro = 'acesso negado' } }
    $a = @{ Sid = $SID_A; Topologia = $Topo; Busca = (New-BuscaT @(New-ObjT -Sid $SID_A -Ac $Ac -Pg $Pg)) }
    if ((Get-Command Get-AvaliacaoPrivilegioAD).Parameters.ContainsKey('Grupos')) { $a.Grupos = $g; $a.SidsProtegidosAdicionais = $Extra }
    Get-AvaliacaoPrivilegioAD @a }
Test-Caso -Id 'A3.1' -Tipo Reproducao 'Sonda da rc8: adminCount=0 e membro de Schema Admins (raiz da floresta) => PRIVILEGIADA (a rc8 dizia AD_SEM_PRIVILEGIO)' {
    $r = Get-PrivT -Ac '0' -TG @("$DOM-513", "$DOM-518")
    ($r.Privilegiada -eq $true) -and ($r.Codigo -eq 'AD_PRIVILEGIADA') }
Test-Caso -Id 'A3.2' -Tipo Reproducao 'Recém-promovido (adminCount ainda ausente) a Domain Admins => PRIVILEGIADA' {
    (Get-PrivT -Ac $null -TG @("$DOM-513", "$DOM-512")).Privilegiada -eq $true }
Test-Caso -Id 'A3.3' -Tipo Reproducao 'Aninhamento (grupo G1 dentro de Domain Admins => 512 no tokenGroups) e builtin Backup Operators => PRIVILEGIADA' {
    ((Get-PrivT -TG @("$DOM-513", "$DOM-4001", "$DOM-512")).Privilegiada -eq $true) -and ((Get-PrivT -TG @("$DOM-513", 'S-1-5-32-551')).Privilegiada -eq $true) }
Test-Caso -Id 'A3.4' -Tipo Reproducao 'GRUPO PRIMÁRIO 512 (mesmo ausente do tokenGroups lido) => PRIVILEGIADA; primaryGroupID ilegível => indeterminado' {
    ((Get-PrivT -Pg '512' -TG @("$DOM-4001")).Privilegiada -eq $true) -and ($null -eq (Get-PrivT -Pg '').Privilegiada) }
Test-Caso -Id 'A3.5' -Tipo Reproducao 'Erro de leitura do tokenGroups ou SID divergente => INDETERMINADO (nunca "sem privilégio")' {
    ($null -eq (Get-PrivT -Leu $false).Privilegiada) -and ($null -eq (Get-PrivT -SidLido "$DOM-9999").Privilegiada) }
Test-Caso -Id 'A3.6' -Tipo Reproducao 'Floresta com vários domínios ou raiz desconhecida => INDETERMINADO; domínio único verificado => sem privilégio ($false)' {
    ($null -eq (Get-PrivT -Topo (New-TopoT -NDom 2)).Privilegiada) -and ($null -eq (Get-PrivT -Topo (New-TopoT -Raiz 'S-1-5-21-5-5-5' -NDom 2)).Privilegiada) -and
    ($null -eq (Get-PrivT -Topo (New-TopoT -Raiz '')).Privilegiada) -and ((Get-PrivT).Privilegiada -eq $false) }
Test-Caso -Id 'A3.7' -Tipo Regressao 'adminCount=1 continua VETO; SID protegido ADICIONAL (configuração) no tokenGroups => PRIVILEGIADA' {
    ((Get-PrivT -Ac '1').Privilegiada -eq $true) -and ((Get-PrivT -TG @("$DOM-513", 'S-1-5-21-3-3-3-777') -Extra @('S-1-5-21-3-3-3-777')).Privilegiada -eq $true) }
Test-Caso -Id 'A3.8' -Tipo Regressao 'SidsProtegidosAdicionais: SID da própria conta => [PROTEGIDO_CONFIG] em qualquer regra; SID inválido na configuração => erro' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; $Script:Config.SidsProtegidosAdicionais = @($SID_L)
    $p = [pscustomobject]@{ SID = $SID_L; LocalPath = (Join-Path $Script:RaizPerfis 'x'); Special = $false; Loaded = $false }
    $m = @(Get-CodigosMotivo @(Get-MotivosProtecaoPerfil -Perfil $p -Admins $ADM_OK -ContasLocais @{} -MachineSid $MAQ -Dependencias (New-DepsT) -Tipo 'Local'))
    $cfg = Join-Path $Script:H.TmpBase 'cfg-sid.json'
    [IO.File]::WriteAllText($cfg, '{ "VersaoConfig": 2, "SidsProtegidosAdicionais": ["S-1-5-21-1-2", "nao-e-sid"] }')
    $r = Import-AppConfig -Caminho $cfg
    ($m -contains 'PROTEGIDO_CONFIG') -and ((@($r.Erros) -join ' ') -match "SID inválido 'nao-e-sid'") }
Test-Caso -Id 'A3.9' -Tipo Contrato 'Parser: tokenGroups lido em busca de escopo Base; primaryGroupID pedido na busca do objeto; nenhuma escrita LDAP' {
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $tk = $null; $er = $null; $ast = (Get-AstCodigo -Caminho $ScriptPath)
    $f1 = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Read-GruposTokenAD' }, $true)
    $f2 = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Read-ObjetoADPorSid' }, $true)
    $f1 -and $f2 -and ($f1.Extent.Text -match "'tokenGroups'") -and ($f1.Extent.Text -match 'SearchScope\]::Base') -and ($f2.Extent.Text -match "'primaryGroupID'") -and
    ($f1.Extent.Text -notmatch 'ModifyRequest|AddRequest|DeleteRequest') }
}

# =============================================================================
if (Test-Grupo 'A4') {
Write-Host ''; Write-Host '=== A4 — COBERTURA AD SEPARADA DA ATIVIDADE ===' -ForegroundColor Cyan
Test-Caso -Id 'A4.1' -Tipo Reproducao 'TODOS os DCs responderam com logon RECENTE => AtivoRecente com cobertura COMPLETA (a rc8 dava Completo=false/"Parcial")' {
    $av = Get-AvAD -Data $T0.AddDays(-3)
    ($av.Estado -eq 'AtivoRecente') -and ($av.Completo -eq $true) -and ((Get-StatusConsultaAD -Avaliacoes @($av)) -eq 'Completa') }
Test-Caso -Id 'A4.2' -Tipo Regressao 'Resposta PARCIAL com atividade recente => preserva (AtivoRecente) e a cobertura continua parcial' {
    $av = Get-AvAD -Data $T0.AddDays(-3) -SemResposta @($DCS[2])
    ($av.Estado -eq 'AtivoRecente') -and ($av.Completo -eq $false) -and ((Get-StatusConsultaAD -Avaliacoes @($av)) -eq 'Parcial') -and ($av.Cobertura -eq 'Parcial') }
Test-Caso -Id 'A4.3' -Tipo Reproducao 'Dimensões separadas: Cobertura, DadosValidos e Atividade no resumo; inativo com cobertura completa => Inativa/Completa' {
    $a = Get-AvAD -Data $LIM9.AddDays(-30); $b = Get-AvAD -Data $T0.AddDays(-3)
    $r = ConvertTo-ResumoEvidenciaAD -Evidencia ([pscustomobject]@{ Avaliacao = $b; OrigemTopologia = 't'; IdadeTopologiaSeg = 0; ConsultadoEmParedeUtc = 'x'; ConsultadoEmSeg = 0; Cancelado = $false })
    ($a.Atividade -eq 'Inativa') -and ($a.Cobertura -eq 'Completa') -and ($a.DadosValidos -eq $true) -and ($b.Atividade -eq 'Recente') -and ($r.Cobertura -eq 'Completa') -and ($r.Atividade -eq 'Recente') }
}

# =============================================================================
if (Test-Grupo 'A5') {
Write-Host ''; Write-Host '=== A5 — CONFIGURAÇÃO VERSIONADA, MIGRAÇÃO E TAREFAS ===' -ForegroundColor Cyan
function New-CfgT { param([string]$Json) $c = Join-Path $Script:H.TmpBase ('cfg-{0}.json' -f [guid]::NewGuid().ToString('N').Substring(0, 6)); [IO.File]::WriteAllText($c, $Json); $c }
Test-Caso -Id 'A5.1' -Tipo Reproducao 'config.json ANTIGO (sem VersaoConfig) com as chaves da rc8 ligadas: VersaoConfig=1, aviso de migração e TODAS as regras bloqueadas [MIGRACAO] (7.3.4+: VersaoConfig=1 não bloqueia nada — regras liberadas, sem [MIGRACAO])' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; $Script:Estado.ModoEfetivo = 'Interativo'
    $r = Import-AppConfig -Caminho (New-CfgT '{ "ExcluirContasLocais": true, "ExcluirInativos365SemBackup": true, "PermitirRemoverPerfisInativosAD": true, "PermitirRemoverPerfilDominio": true, "CriarBackupPerfil": true, "DestinoBackup": "D:\\Bkp" }')
    $Script:Config = $r.Config
    $m = @(foreach ($k in 'Local180', 'AD9Meses', 'Local365') { (Get-DecisaoAutorizacaoExclusao -Politica $k -Tipo 'Domínio').Motivos })
    $mig = @(Get-CodigosMotivo $m | Where-Object { $_ -eq 'MIGRACAO' }).Count
    $l365 = (Get-DecisaoAutorizacaoExclusao -Politica 'Local365' -Tipo 'Local').Autorizado; $ad9 = (Get-DecisaoAutorizacaoExclusao -Politica 'AD9Meses' -Tipo 'Domínio').Autorizado
    ($r.Config.VersaoConfig -eq 1) -and ((@($r.Avisos) -join ' ') -match 'sem VersaoConfig') -and
    $(if ($Script:Desde734) { ($mig -eq 0) -and $l365 -and $ad9 -and (@($r.Erros).Count -eq 0) } else { ($mig -ge 1) -and (-not $l365) -and (-not $ad9) }) }
Test-Caso -Id 'A5.2' -Tipo Reproducao 'VersaoConfig 2: chaves LEGADAS não autorizam (ExcluirInativos365SemBackup / PermitirRemoverPerfisInativosAD); as novas sim (7.3.4+: nenhuma chave decide — autorizado com ou sem a chave da regra)' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario
    $r = Import-AppConfig -Caminho (New-CfgT '{ "VersaoConfig": 2, "ExcluirContasLocais": true, "ExcluirInativos365SemBackup": true, "PermitirRemoverPerfisInativosAD": true, "PermitirRemoverPerfilDominio": true }')
    $Script:Config = $r.Config
    $a = Get-DecisaoAutorizacaoExclusao -Politica 'AD9Meses' -Tipo 'Domínio'
    $Script:Config.PermitirPoliticaAD9Meses = $true
    $b = Get-DecisaoAutorizacaoExclusao -Politica 'AD9Meses' -Tipo 'Domínio'
    $(if ($Script:Desde734) { $a.Autorizado -and $b.Autorizado } else { (-not $a.Autorizado) -and ($b.Autorizado) }) -and ((@($r.Avisos) -join ' ') -match "Chave LEGADA 'ExcluirInativos365SemBackup'") }
Test-Caso -Id 'A5.3' -Tipo Reproducao 'DiasInatividade legado ≠ 180 (arquivo ou -DiasInatividade) => Local180 BLOQUEADA [MIGRACAO] com aviso; 180 => liberada (7.3.4+: o valor é ignorado — liberada, aviso de chave legada na carga)' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-Autorizado75; $Script:Config.DiasInatividade = 90
    $a = Get-DecisaoAutorizacaoExclusao -Politica 'Local180' -Tipo 'Domínio'
    $av = @((Test-ConfigCoerencia -Config $Script:Config).Avisos) -join ' '
    $Script:Config.DiasInatividade = 180
    $b = Get-DecisaoAutorizacaoExclusao -Politica 'Local180' -Tipo 'Domínio'
    if ($Script:Desde734) {
        $c = Import-AppConfig -Caminho (New-CfgT '{ "VersaoConfig": 2, "DiasInatividade": 90 }')
        ((Get-CodigosMotivo $a.Motivos) -notcontains 'MIGRACAO') -and $a.Autorizado -and $b.Autorizado -and (@($c.Erros).Count -eq 0) -and ((@($c.Avisos) -join ' ') -match "Chave LEGADA 'DiasInatividade' = 90") }
    else { ((Get-CodigosMotivo $a.Motivos) -contains 'MIGRACAO') -and ($av -match 'DiasInatividade=90') -and ($b.Autorizado) } }
Test-Caso -Id 'A5.4' -Tipo Regressao 'PerfisInativosADSemBackup=false (legado, pedia backup) => AD9Meses [MIGRACAO]; CriarBackupPerfil não liga backup em AD9Meses/Local365 nem desliga na Local180 (7.3.4+: sem [MIGRACAO] e nenhuma regra com backup)' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-Autorizado75; $Script:Config.PerfisInativosADSemBackup = $false
    $a = Get-DecisaoAutorizacaoExclusao -Politica 'AD9Meses' -Tipo 'Domínio'
    $Script:Config.PerfisInativosADSemBackup = $true; $Script:Config.CriarBackupPerfil = $false
    $d180 = Get-Dec (New-Loc 200) (Get-AvAD -Data $T0.AddDays(-3)); $Script:Config.CriarBackupPerfil = $true
    $d365 = Get-Dec (New-Loc 400) $null -Tipo 'Local'
    $(if ($Script:Desde734) { ((Get-CodigosMotivo $a.Motivos) -notcontains 'MIGRACAO') -and $a.Autorizado } else { (Get-CodigosMotivo $a.Motivos) -contains 'MIGRACAO' }) -and ($d180.Backup -eq $Script:BkL180) -and ($d365.Backup -eq 'Nenhum') }
Test-Caso -Id 'A5.5' -Tipo Regressao 'Esquema: VersaoConfig 3 => erro; TemaCores inválido => erro; TemaCores em caixa diferente => forma canônica' {
    if (-not $Script:Tem75) { return $false }
    $a = Import-AppConfig -Caminho (New-CfgT '{ "VersaoConfig": 3 }'); $b = Import-AppConfig -Caminho (New-CfgT '{ "VersaoConfig": 2, "TemaCores": "Roxo" }'); $c = Import-AppConfig -Caminho (New-CfgT '{ "VersaoConfig": 2, "TemaCores": "claro" }')
    (@($a.Erros).Count -ge 1) -and (@($b.Erros).Count -ge 1) -and ($c.Config.TemaCores -ceq 'Claro') -and (@($c.Erros).Count -eq 0) }
Test-Caso -Id 'A5.6' -Tipo Regressao 'Tarefas: novas válidas; legadas mapeadas com registro explícito (semântica 7.5); ExclusaoUsuarios continua recusada' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; $Script:Estado.ModoEfetivo = 'Corporativo'
    $n = Get-TarefasNormalizadas -Entrada @('AvaliarPerfisInativos;RemoverPerfisLocal180;RemoverPerfisAD9Meses;RemoverPerfisLocal365;RemoverPerfisInativosAD;ExcluirInativos365')
    $x = Get-TarefasNormalizadas -Entrada @('ExclusaoUsuarios')
    Set-Mock 'Invoke-PoliticasPerfis' { param($Escopo, $Acao, $Origem, [switch]$ConsultarAD, $NomeModulo) Add-Chamada ("P:{0}:{1}:{2}" -f $Escopo, $Acao, $Origem) }
    $Tarefas = @('RemoverPerfisInativosAD', 'ExcluirInativos365', 'AvaliarPerfisInativos', 'RemoverPerfisLocal180')
    & { Start-CorporateRun } *> $null
    $Tarefas = @()
    (@($n.Erros).Count -eq 0) -and (@($x.Erros).Count -ge 1) -and ((Get-Chamadas 'P:AD9Meses:Remover:Corporativo') -eq 1) -and ((Get-Chamadas 'P:Local365:Remover:Corporativo') -eq 1) -and
    ((Get-Chamadas 'P:Todas:Avaliar:Corporativo') -eq 1) -and ((Get-Chamadas 'P:Local180:Remover:Corporativo') -eq 1) -and ((Get-LogJ) -match "Tarefa legada 'RemoverPerfisInativosAD' = RemoverPerfisAD9Meses") }
Test-Caso -Id 'A5.7' -Tipo Regressao 'config.json ENTREGUE: VersaoConfig=2, regras e conta local desligadas, sem chaves legadas; carrega sem erro nem aviso de legada' {
    if (-not $Script:Tem75) { return $false }
    $arq = Join-Path (Split-Path -Parent $ScriptPath) 'Config\config.json'
    Reset-Cenario; $Script:Estado.ModoEfetivo = 'Corporativo'
    $r = Import-AppConfig -Caminho $arq
    $j = [IO.File]::ReadAllText($arq) | ConvertFrom-Json
    $leg = @($Script:Schema.Keys | Where-Object { $Script:Schema[$_].Contains('Legada') -and ($j.PSObject.Properties.Name -contains $_) })
    (@($r.Erros).Count -eq 0) -and ($r.Config.VersaoConfig -eq 2) -and ($leg.Count -eq 0) -and ((@($r.Avisos) -join ' ') -notmatch 'legad') -and
    ($r.Config.PermitirPoliticaLocal180 -eq $false) -and ($r.Config.PermitirPoliticaAD9Meses -eq $false) -and ($r.Config.PermitirPoliticaLocal365 -eq $false) -and ($r.Config.PermitirRemoverContaLocal -eq $false) }
}

# =============================================================================
if (Test-Grupo 'A6') {
Write-Host ''; Write-Host '=== A6 — BACKUP VERIFICADO DA LOCAL180 ===' -ForegroundColor Cyan
# robocopy SIMULADO: copia a árvore dentro da sandbox (Copy-Item) e devolve o código pedido
function Set-BackupSandbox { param([int]$Codigo = 1, [bool]$Copiar = $true)
    $Script:RoboCodigo = $Codigo; $Script:RoboCopiar = $Copiar
    Set-Mock 'Invoke-NativeCommand' { param($Arquivo, $Argumentos) Add-Chamada "Nativo:$Arquivo"
        if ($Script:RoboCopiar) { $o = $Argumentos[0]; $d = $Argumentos[1]; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $d -Force | Out-Null
            foreach ($i in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $o -Force)) { Microsoft.PowerShell.Management\Copy-Item -LiteralPath $i.FullName -Destination $d -Recurse -Force } }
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
Test-Caso -Id 'A6.1' -Tipo Reproducao 'Sucesso: cópia numa pasta PROVISÓRIA publicada com o nome final, manifesto JSON ao lado (arquivos/limites) e SHA-256 no log; nada ".parcial" sobra' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox
    $u = New-PerfilArquivos
    $ok = Invoke-BackupT $u
    $final = @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:Config.DestinoBackup -Directory | Where-Object { $_.Name -notlike '*.parcial' })
    $parcial = @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:Config.DestinoBackup -Directory | Where-Object { $_.Name -like '*.parcial' })
    $man = @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:Config.DestinoBackup -Filter '*.manifesto.json')
    $j = if ($man.Count) { [IO.File]::ReadAllText($man[0].FullName) | ConvertFrom-Json } else { $null }
    Show-DiagT ($ok -and ($final.Count -eq 1) -and ($parcial.Count -eq 0) -and ($man.Count -eq 1) -and ($j.Arquivos -eq 2) -and (@($j.Itens).Count -eq 2) -and (@($j.Limites) -join ' ') -match 'ACLs' -and
        ((Get-LogJ) -match 'Backup VÁLIDO .*SHA-256 [0-9A-F]{64}') -and ((Get-Chamadas 'Nativo:robocopy.exe') -eq 1) -and ($Script:Stats.BackupsCriados -eq 1)) }
Test-Caso -Id 'A6.2' -Tipo Reproducao 'Espaço livre DESCONHECIDO do destino => bloqueia ANTES de copiar (antes seguia "com risco")' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox
    Set-Mock 'Get-EspacoLivreDestino' { param($Caminho) [pscustomobject]@{ Bytes = 0.0; Conhecido = $false; Tipo = 'UNC (espaço desconhecido)' } }
    $ok = Invoke-BackupT (New-PerfilArquivos)
    (-not $ok) -and ((Get-Chamadas 'Nativo:*') -eq 0) -and ((Get-LogJ) -match 'espaço livre do destino .*não pôde ser determinado') }
Test-Caso -Id 'A6.3' -Tipo Reproducao 'Tamanho da origem INDETERMINADO (itens inacessíveis) => bloqueia antes de copiar' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox
    Set-Mock 'Measure-FolderExact' { param($Caminho, $Nivel) [pscustomobject]@{ Arquivos = 3; Bytes = 30.0; Inacessiveis = 1; Exato = $false } }
    $ok = Invoke-BackupT (New-PerfilArquivos)
    (-not $ok) -and ((Get-Chamadas 'Nativo:*') -eq 0) }
Test-Caso -Id 'A6.4' -Tipo Reproducao 'Arquivo SOMENTE NA NUVEM (atributo Offline) ou criptografado com EFS => backup bloqueado, nada copiado' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox
    $u = New-PerfilArquivos
    $f = Join-Path $u.Perfil 'Documents\nuvem.docx'; [IO.File]::WriteAllText($f, 'x'); [IO.File]::SetAttributes($f, ([IO.File]::GetAttributes($f) -bor [IO.FileAttributes]::Offline))
    $a = Invoke-BackupT $u; $n1 = Get-Chamadas 'Nativo:*'
    [IO.File]::SetAttributes($f, [IO.FileAttributes]::Normal)
    Set-Mock 'Get-ManifestoPasta' { param($Raiz, $Nivel, $Base) [pscustomobject]@{ Itens = @{}; Bytes = 1.0; Arquivos = 1; Inacessiveis = @(); Completo = $true; Nuvem = @(); Criptografados = @('Documents\segredo.xlsx') } }
    $b = Invoke-BackupT $u
    (-not $a) -and (-not $b) -and ($n1 -eq 0) -and ((Get-Chamadas 'Nativo:*') -eq 0) -and ((Get-LogJ) -match 'BACKUP_NUVEM') -and ((Get-LogJ) -match 'BACKUP_EFS') }
Test-Caso -Id 'A6.5' -Tipo Reproducao 'robocopy FALHA => nenhum backup válido: pasta final inexistente, provisória marcada ".parcial", sem manifesto' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox -Codigo 8
    $ok = Invoke-BackupT (New-PerfilArquivos)
    $dirs = @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:Config.DestinoBackup -Directory)
    (-not $ok) -and (@($dirs | Where-Object { $_.Name -notlike '*.parcial' }).Count -eq 0) -and (@(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Script:Config.DestinoBackup -Filter '*.manifesto.json').Count -eq 0) -and
    ((Get-LogJ) -match 'INCOMPLETA e não é backup') }
Test-Caso -Id 'A6.6' -Tipo Regressao 'Simulação: nenhuma pasta criada, nenhuma cópia (WhatIf)' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; $Script:Estado.Simulacao = $true; $Script:Config.DestinoBackup = (Get-BkpRaiz); Set-BackupSandbox
    $ok = Invoke-BackupT (New-PerfilArquivos)
    $ok -and ((Get-Chamadas 'Nativo:*') -eq 0) -and (-not (Microsoft.PowerShell.Management\Test-Path -LiteralPath $Script:Config.DestinoBackup)) }
Test-Caso -Id 'A6.7' -Tipo Contrato 'Parser: backup não depende de CriarBackupPerfil (legada); robocopy /COPY:DAT /XJ; pasta provisória ".parcial"' {
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $tk = $null; $er = $null; $ast = (Get-AstCodigo -Caminho $ScriptPath)
    $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Backup-UserProfile' }, $true)
    $b = Get-CodigoSemComentarios $f.Body.Extent.Text
    $f -and ($b -notmatch 'CriarBackupPerfil') -and ($b -match "'/COPY:DAT'") -and ($b -match "'/XJ'") -and ($b -match '\.parcial') -and ($b -match 'manifesto\.json') }
}

# =============================================================================
if (Test-Grupo 'A7') {
Write-Host ''; Write-Host '=== A7 — CONTRASTE (WCAG 4,5:1) E TEMAS ===' -ForegroundColor Cyan
Test-Caso -Id 'A7.1' -Tipo Reproducao 'Captura clara da rc8: amarelo #E4C07A em #FAFAFA ≈ 1,66:1 (reprovado); no modo Claro o amarelo nunca é usado sem 4,5:1' {
    if (-not (Test-FuncaoExiste 'Get-MapaCores')) { return $false }
    $r = Get-RazaoContraste -Rgb1 @(228, 192, 122) -Rgb2 @(250, 250, 250)
    $m = Get-MapaCores -Modo 'Claro'
    ([Math]::Round($r, 2) -ge 1.6) -and ([Math]::Round($r, 2) -le 1.7) -and ($m.Mapa['Yellow'] -ne 'Yellow') }
Test-Caso -Id 'A7.2' -Tipo Reproducao 'Modo Claro/Escuro: TODA cor mapeada tem >= 4,5:1 em TODAS as paletas do modo; o resto vira a cor padrão do tema' {
    if (-not (Test-FuncaoExiste 'Get-MapaCores')) { return $false }
    $ok = $true
    foreach ($modo in 'Claro', 'Escuro') {
        $m = Get-MapaCores -Modo $modo
        foreach ($k in @($Script:PaletasConhecidas.Keys)) {
            $p = $Script:PaletasConhecidas[$k]; if ($p.Tipo -ne $modo) { continue }
            $cores = $p.Cores; if (-not $cores) { $cores = $(if ($k -like 'Tango*') { $Script:PaletasConhecidas['TangoDark'].Cores } else { $Script:PaletasConhecidas['Campbell'].Cores }) }
            foreach ($c in @($m.Mapa.Keys)) { $v = $m.Mapa[$c]; if ($v -eq 'Padrao') { continue }
                $raz = Get-RazaoContraste -Rgb1 $cores[$v] -Rgb2 $p.Fundo
                if ($raz -lt 4.5) { $ok = $false; Write-Host ("      {0}/{1}: {2}->{3} = {4:N2}" -f $modo, $k, $c, $v, $raz) -ForegroundColor Yellow } }
        }
    }
    $ok }
Test-Caso -Id 'A7.3' -Tipo Regressao 'Auto: com a paleta EFETIVA do console valida contra ela (Campbell/preto: amarelo mantido; branco: trocado); sem paleta verificável => sem cores' {
    if (-not (Test-FuncaoExiste 'Get-MapaCores')) { return $false }
    $pal = $Script:PaletasConhecidas['Campbell'].Cores
    $a = Get-MapaCores -Modo 'Auto' -Paleta $pal -Fundo 'Black'; $b = Get-MapaCores -Modo 'Auto' -Paleta $pal -Fundo 'White'; $c = Get-MapaCores -Modo 'Auto'
    ($a.Mapa['Yellow'] -eq 'Yellow') -and ($b.Mapa['Yellow'] -ne 'Yellow') -and ($c.Efetivo -eq 'SemCores') -and (@($c.Mapa.Values | Where-Object { $_ -ne 'Padrao' }).Count -eq 0) }
Test-Caso -Id 'A7.4' -Tipo Regressao 'Adaptador Write-Host usa o mapa (cor sem contraste => cor do tema); SemCores tira todas; NO_COLOR vence' {
    # 7.7 — REGISTROS de console como objetos (Get-RegistrosConsole: um por Write-Host, com a cor)
    if (-not (Test-FuncaoExiste 'Get-MapaCores')) { return $false }
    Reset-Cenario
    $noColor = $env:NO_COLOR; $env:NO_COLOR = $null
    $Script:CapturaT = New-Object System.Collections.ArrayList
    Set-Mock 'Get-FundoConsole' { 'Black' }
    $Script:Estado.TemaCores = Get-MapaCores -Modo 'Claro'
    # sem -ForegroundColor o registro traz a cor ATUAL do console (a do tema): é a referência de "cor padrão"
    try {
        $padrao = @(Get-RegistrosConsole -ManterSilencioso { Microsoft.PowerShell.Utility\Write-Host 'p' })[0].Cor
        $o = @(Get-RegistrosConsole -ManterSilencioso { Write-Host 'x' -ForegroundColor Yellow; Write-Host 'y' -ForegroundColor DarkMagenta })
        $Script:Estado.TemaCores = Get-MapaCores -Modo 'SemCores'
        $o2 = @(Get-RegistrosConsole -ManterSilencioso { Write-Host 'z' -ForegroundColor Red })
        $Script:Estado.TemaCores = Get-MapaCores -Modo 'Escuro'; $env:NO_COLOR = '1'
        $o3 = @(Get-RegistrosConsole -ManterSilencioso { Write-Host 'w' -ForegroundColor Green })
    } finally { $env:NO_COLOR = $noColor; $Script:Estado.TemaCores = $null }
    ($null -ne $padrao) -and ($o.Count -eq 2) -and ($o[0].Cor -eq $padrao) -and ($o[1].Cor -eq 'DarkMagenta') -and ($o2[0].Cor -eq $padrao) -and ($o3[0].Cor -eq $padrao) -and ($padrao -ne 'DarkMagenta') }
Test-Caso -Id 'A7.5' -Tipo Contrato 'Parser: o terminal só muda pelo tema Azul (7.3.2; padrão desde a 7.3.3) — cores atribuídas SÓ em Set-CoresConsole, chamada só por Enable-FundoAzul/Restore-CoresConsole; sem SetConsole*; a ÚNICA sequência de escape (OSC 4/104 da cor DarkBlue, 7.3.3) só em Get-SequenciaPaletaConsole, chamada só por Set-CoresConsole; paleta lida por GetConsoleScreenBufferInfoEx' {
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    # 7.3.2 — contrato REVISTO por decisão do usuário (fundo azul da referência, opcional e desfeito ao sair): até a 7.3.1
    # nenhuma atribuição às cores do RawUI era aceita; agora existe UM ponto (Set-CoresConsole), alcançável só pelo tema Azul
    # (Enable-FundoAzul) e pela volta às cores originais (Restore-CoresConsole). Continua proibido: SetConsole* (paleta,
    # atributos, modo), ANSI/OSC, [Console]::*Color = e set_*Color(). O comportamento (padrão Auto não toca o console;
    # Azul só com contraste comprovado; cores devolvidas ao sair) é provado na Revisao732.
    # 7.3.3 — contrato REVISTO de novo por decisão do usuário ("Igual à imagem": fundo azul-marinho #012456 por padrão):
    # a cor DarkBlue da paleta do terminal pode ser redefinida por OSC 4 e devolvida por OSC 104 — a ÚNICA sequência de
    # escape do código, montada por Get-SequenciaPaletaConsole (pura) e escrita só por Set-CoresConsole (o mesmo ponto
    # único). Continua proibido: SetConsole*, outra sequência de escape em qualquer outra função, [Console]::*Color = e
    # set_*Color(). O comportamento (padrão Azul, decisão, devolução) é provado na Revisao733 (A1–A9).
    $txt = (Get-TextoCodigo -Caminho $ScriptPath); $ast = Get-AstCodigo -Caminho $ScriptPath
    $dono = { param($n) $p = $n.Parent; while ($p -and $p -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $p = $p.Parent }; if ($p) { $p.Name } else { '(nível superior)' } }
    $escs = @($ast.FindAll({ param($n) ($n -is [System.Management.Automation.Language.ConvertExpressionAst] -and $n.Type.TypeName.Name -eq 'char' -and $n.Child.Extent.Text -match '^(27|0x1[bB])$') -or
                                      ($n -is [System.Management.Automation.Language.StringConstantExpressionAst] -and ($n.Value.Contains([string][char]27) -or $n.Extent.Text -match '`e|\\x1b|\\u001b')) -or
                                      ($n -is [System.Management.Automation.Language.ExpandableStringExpressionAst] -and ($n.Value.Contains([string][char]27) -or $n.Extent.Text -match '`e')) }, $true))
    $escFora = @($escs | Where-Object { (& $dono $_) -cne 'Get-SequenciaPaletaConsole' } | ForEach-Object { '{0}: {1}' -f (& $dono $_), $_.Extent.Text })
    $seqFora = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Get-SequenciaPaletaConsole' }, $true) | Where-Object { (& $dono $_) -cne 'Set-CoresConsole' } | ForEach-Object { & $dono $_ })
    $atrib = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -match '(?i)(ForegroundColor|BackgroundColor)\s*$' }, $true))
    $foraAtrib = @($atrib | Where-Object { (& $dono $_) -cne 'Set-CoresConsole' } | ForEach-Object { '{0}: {1}' -f (& $dono $_), $_.Extent.Text })
    $cham = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Set-CoresConsole' }, $true))
    $foraCham = @($cham | Where-Object { @('Enable-FundoAzul', 'Restore-CoresConsole') -notcontains (& $dono $_) } | ForEach-Object { & $dono $_ })
    $setters = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and "$($n.Member)" -match '(?i)^set_(Fore|Back)groundColor$' }, $true))
    if ($foraAtrib.Count -or $foraCham.Count -or $setters.Count -or $escFora.Count -or $seqFora.Count) { Write-Host ('      atribuições fora: {0} | chamadas fora: {1} | set_*: {2} | escape fora: {3} | sequência fora: {4}' -f ($foraAtrib -join '; '), ($foraCham -join ','), $setters.Count, ($escFora -join '; '), ($seqFora -join ',')) -ForegroundColor Yellow }
    ($txt -notmatch 'SetConsoleScreenBufferInfoEx|SetConsoleTextAttribute|SetConsoleMode') -and ($txt -notmatch '\x1b\[|\\e\[|`e\[|\x1b\]') -and
    ($txt -notmatch '\[Console\]::(Fore|Back)groundColor\s*=') -and ($txt -match 'GetConsoleScreenBufferInfoEx') -and
    ($foraAtrib.Count -eq 0) -and ($foraCham.Count -eq 0) -and ($setters.Count -eq 0) -and ($escFora.Count -eq 0) -and ($seqFora.Count -eq 0) }
}

# =============================================================================
if (Test-Grupo 'A8') {
Write-Host ''; Write-Host '=== A8 — TELA 7.5 ===' -ForegroundColor Cyan
$Script:FxA = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxA[$f.Nome] = $f }
function Get-TelaA { param([string]$Nome, [int]$L, [int]$A)
    Set-EstadoFixtura -Fixtura $Script:FxA[$Nome]
    $pol = if (Test-FuncaoExiste 'Get-ModeloPoliticasAtual') { Get-ModeloPoliticasAtual } else { $null }
    $sp = @{ Cabecalho = (Get-ModeloCabecalhoAtual); Painel = (Get-ModeloPainelAtual); Menu = (Get-ModeloMenuAtual); Largura = $L; Altura = $A }
    if ((Get-Command Format-TelaPrincipal).Parameters.ContainsKey('Politicas')) { $sp.Politicas = $pol }
    Format-TelaPrincipal @sp }
Test-Caso -Id 'A8.1' -Tipo Reproducao 'Título "Manutenção Windows" (7.3.1: na faixa da moldura, "MANUTENÇÃO WINDOWS  |  PAINEL TÉCNICO"; versão completa uma vez, à direita) em 80/100/120 (8.0.0+: em 80 colunas na altura 44, a menor do nível 3 — a faixa só existe nos níveis 0–3)' {
    # 7.7 — sobre os OBJETOS: 1º segmento útil = título, último = versão completa, margem 1, largura da janela
    Reset-Cenario; $ok = $true
    # 7.6 — o título acompanha a versão (major.minor à esquerda, completa à direita): o esperado vem de $Script:Versao
    $mm = ($Script:Versao -split '\.')[0..1] -join '.'
    # 7.8 — separador "·" da proposta HTML ("v<versão> · Interface técnica")
    # 7.3.1 — estilo do painel de referência: o título está na FAIXA da moldura (2ª linha, caixa alta, centralizada) e a versão completa
    # aparece UMA vez ("v<versão> · Interface técnica · <modo>"), à direita da linha "PC: ..." ou na linha seguinte
    # 8.0.0+: com 17, 18 e 19, em 80x40 o renderizador antigo fica no nível 5 (sem moldura): em 80 colunas a faixa é conferida em
    # 80x44, a menor altura do nível 3 (medido: 80x43 no nível 4); 100 e 120 continuam em 40 linhas
    foreach ($L in 80, 100, 120) { $ls0 = @((Get-TelaA 'TodosConformes' $L $(if ($Script:Desde800 -and $L -eq 80) { 44 } else { 40 })).Linhas); $fx = @(Find-SegmentoTela -Linhas @(, $ls0[1]) -Texto 'MANUTENÇÃO WINDOWS  |  PAINEL TÉCNICO' -Cor 'Cyan'); $vs = @(Find-SegmentoTela -Linhas $ls0 -Texto ("v{0} · Interface técnica · Interativo" -f $Script:Versao))
        if ($fx.Count -ne 1 -or $vs.Count -ne 1 -or $vs[0].Linha -notin 3, 4) { $ok = $false; Write-Host ("      {0} : faixa {1}, versão {2}" -f $L, $fx.Count, $vs.Count) -ForegroundColor Yellow } }
    if ($Script:Desde800) { $n44 = (Get-TelaA 'TodosConformes' 80 44).Nivel; $n43 = (Get-TelaA 'TodosConformes' 80 43).Nivel
        if ("$n44" -ne '3' -or "$n43" -ne '4') { $ok = $false; Write-Host ("      80x44 nível {0}, 80x43 nível {1}" -f $n44, $n43) -ForegroundColor Yellow } }
    $ok }
Test-Caso -Id 'A8.2' -Tipo Reproducao 'Resumo das políticas: três regras com o backup de cada uma, precedência e modo "avaliação · exclusão bloqueada"; "SEM BACKUP" nunca some em NENHUMA altura (7.3.4+: modo "exclusão HABILITADA" e a Local >180 dias também SEM BACKUP; 7.3.6+: em toda altura cada regra seguida de "SEM BACKUP", com ou sem o ":" do rótulo)' {
    # 7.7 — sobre os OBJETOS: palavras dos segmentos em ordem de leitura (o texto pode quebrar entre linhas) e segmentos da linha
    Reset-Cenario; $ok = $true
    foreach ($d in @(@(120, 40), @(100, 30), @(80, 25), @(80, 24), @(80, 14), @(40, 30), @(25, 40))) {
        $p = @(Get-PalavrasTela (Get-TelaA 'AcessoNegado' $d[0] $d[1]).Linhas)
        # 7.9 — linhas do painel: Local >180 dias · Seleção 364/270d · AD >9m/Local >365 (só CLI/RMM); as duas sem backup com "SEM BACKUP"
        # 7.3.6+: com as duas linhas a mais do menu, em 100x30 o renderizador antigo chega ao nível 5, de políticas COMPACTAS
        # ("Local >180 dias: SEM BACKUP · …", o rótulo com ":"): exato e mais forte — CADA regra seguida de "SEM BACKUP" em toda altura
        # (só o ":" final do rótulo é ignorado, -IgnorarDoisPontos); antes da 7.3.6, as três regras e "sem backup" ao menos duas vezes
        $okD = if ($Script:Desde736) { ((Find-SequenciaPalavras $p 'Local >180 dias SEM BACKUP' -IgnorarDoisPontos) -ge 1) -and ((Find-SequenciaPalavras $p 'Seleção 364/270d SEM BACKUP' -IgnorarDoisPontos) -ge 1) -and
                                       ((Find-SequenciaPalavras $p 'AD >9m/Local >365 SEM BACKUP' -IgnorarDoisPontos) -ge 1) -and ((Find-SequenciaPalavras $p 'sem backup' -SemCaixa) -ge 2) }
               else { ((Find-SequenciaPalavras $p 'Local >180 dias') -ge 1) -and ((Find-SequenciaPalavras $p 'Seleção 364/270d') -ge 1) -and ((Find-SequenciaPalavras $p 'AD >9m/Local >365') -ge 1) -and ((Find-SequenciaPalavras $p 'sem backup' -SemCaixa) -ge 2) }
        if (-not $okD) { $ok = $false; Write-Host ("      {0}x{1}" -f $d[0], $d[1]) -ForegroundColor Yellow }
    }
    $tc = Get-TelaA 'TodosConformes' 120 40; $lc = @($tc.Linhas)
    # 7.8 — proposta HTML: "Modo: avaliação · exclusão bloqueada"; colunas regra | backup ("SEM BACKUP") | nota ("Precede as demais regras")
    # 7.3.4 — sem travas o modo é "exclusão HABILITADA" e a linha da Local >180 dias também é SEM BACKUP
    $modoRe = if ($Script:Desde734) { '^Modo: exclusão HABILITADA' } else { '^Modo: avaliação · exclusão bloqueada' }
    $pol = @($lc | Where-Object { $u = @(Get-TextosSegmentosUteis $_); ($u.Count -ge 2) -and ($u[0] -ceq '--- POLÍTICAS DE PERFIS ---') -and ($u[-1] -cmatch $modoRe) })
    if ($Script:Desde734 -and $pol.Count -eq 0) {
        # o modo habilitado lista as regras e não cabe ao lado do título em 120 colunas: vai para a linha de baixo (Add-LinhaTituloSecao)
        $iT = @(for ($i = 0; $i -lt $lc.Count - 1; $i++) { $u = @(Get-TextosSegmentosUteis $lc[$i]); if (($u.Count -eq 1) -and ($u[0] -ceq '--- POLÍTICAS DE PERFIS ---')) { $i } })
        $pol = @($iT | Where-Object { $u2 = @(Get-TextosSegmentosUteis $lc[$_ + 1]); ($u2.Count -ge 1) -and ($u2[0] -cmatch $modoRe) }) }
    if ($Script:Desde734) { $ok = $ok -and (@($lc | Where-Object { $u = @(Get-TextosSegmentosUteis $_); ($u.Count -ge 3) -and ($u[0] -ceq 'Local >180 dias') -and ($u[1] -ceq 'SEM BACKUP') -and ($u[2] -ceq 'uso local comprovado') }).Count -eq 1) }
    # 7.9 — a linha "Local >365 dias · Precede" virou "AD >9m/Local >365 · só por CLI/RMM" (as duas regras saíram do menu); a seleção tem linha própria
    $l365 = @($lc | Where-Object { $u = @(Get-TextosSegmentosUteis $_); ($u.Count -ge 3) -and ($u[0] -ceq 'AD >9m/Local >365') -and ($u[1] -ceq 'SEM BACKUP') -and ($u[2] -ceq 'só por CLI/RMM') })
    $lSel = @($lc | Where-Object { $u = @(Get-TextosSegmentosUteis $_); ($u.Count -ge 3) -and ($u[0] -ceq 'Seleção 364/270d') -and ($u[1] -ceq 'SEM BACKUP') -and ($u[2] -ceq '270 dias exige fora do AD') })
    $ok -and ($pol.Count -eq 1) -and ($l365.Count -eq 1) -and ($lSel.Count -eq 1) -and (@(Find-SegmentoTela -Linhas $tc.Linhas -Padrao '^Última avaliação: nenhuma nesta execução').Count -eq 1) }
Test-Caso -Id 'A8.3' -Tipo Regressao 'Todas as fixturas cabem em 80x24, 100x30 e 120x40 sem passar da largura (com o bloco de políticas; 7.3.6+: com as duas linhas a mais do menu, 80x26 no lugar de 80x24 — em 80x24 nenhuma cabe e cada uma avisa a menor altura em que cabe, 25 ou 26 linhas; 8.0.0+: com 17, 18 e 19, 80x29 — em 80x24 cada uma avisa 28 ou 29 linhas)' {
    # 7.7 — sobre os OBJETOS: Excede da tela e largura de cada linha (soma dos segmentos)
    Reset-Cenario; $ok = $true
    # 7.3.6+: com as opções 15 e 16 o renderizador antigo (sem chamador no produto desde a 7.3.3; a tela real pagina) precisa de duas
    # linhas a mais: cabe em 80x26 (no lugar de 80x24), 100x30 e 120x40; em 80x24, exato, NENHUMA fixtura cabe e cada uma passa da
    # janela COM o aviso "Janela com 24 linhas", pedindo a MENOR altura em que cabe (25 ou 26: nela cabe, na anterior não), sem
    # passar da largura; antes da 7.3.6 tudo cabe em 80x24
    # 8.0.0+: com 17, 18 e 19 (três linhas a mais), 80x29 no lugar de 80x26 e, em 80x24, a menor altura pedida é 28 ou 29 (medido)
    $tamT = if ($Script:Desde800) { @(@(80, 29), @(100, 30), @(120, 40)) } elseif ($Script:Desde736) { @(@(80, 26), @(100, 30), @(120, 40)) } else { @(@(80, 24), @(100, 30), @(120, 40)) }
    foreach ($n in $Script:FxA.Keys) { foreach ($d in $tamT) {
        $t = Get-TelaA $n $d[0] $d[1]
        if ($t.Excede -or @(@($t.Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($d[0] - 1) }).Count) { $ok = $false; Write-Host ("      {0} {1}x{2}" -f $n, $d[0], $d[1]) -ForegroundColor Yellow } }
        if ($Script:Desde736) {
            $t24 = Get-TelaA $n 80 24; $nec = [int]$t24.AlturaNecessaria; $p24 = @(Get-PalavrasTela $t24.Linhas)
            $okAv = ($t24.Excede -eq $true) -and ($nec -in $(if ($Script:Desde800) { @(28, 29) } else { @(25, 26) })) -and ((Find-SequenciaPalavras $p24 -Padroes @('Janela', 'com', '24', 'linhas:?') -SemCaixa) -ge 1) -and
                    ((Find-SequenciaPalavras $p24 -Padroes @('amplie', 'para', "$nec", 'linhas') -SemCaixa) -ge 1) -and (@(@($t24.Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt 79 }).Count -eq 0)
            if ($okAv) { $okAv = (-not (Get-TelaA $n 80 $nec).Excede) -and (($nec -eq 25) -or [bool](Get-TelaA $n 80 ($nec - 1)).Excede) }
            if (-not $okAv) { $ok = $false; Write-Host ("      {0} 80x24: excede {1}, altura pedida {2}" -f $n, $t24.Excede, $t24.AlturaNecessaria) -ForegroundColor Yellow }
        } }
    $ok }
Test-Caso -Id 'A8.4' -Tipo Reproducao 'Sem "(+N)" ambíguo: notas curtas e IP extra dizem ONDE ver o resto ("(+N: ver 7)")' {
    # 7.7 — sobre os OBJETOS: nenhum segmento com "(+N)" solto; o do IP e algum "(+N: ver 7)"
    Reset-Cenario
    $t = Get-TelaA 'DominioDiferente' 120 40
    (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao '\(\+\d+\)').Count -eq 0) -and (@(Find-SegmentoTela -Linhas $t.Linhas -Texto 'IP 10.20.30.40 (+1: ver 7)').Count -eq 1) -and (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao '\(\+\d+: ver 7\)').Count -ge 1) }
Test-Caso -Id 'A8.5' -Tipo Reproducao 'Opção 5 diz se SÓ AVALIA ou pode remover (e quais regras sem backup); submenu mostra avaliar x remover por regra (7.3.4+: sem chave a 5 já nasce HABILITADA; só a trava destrutiva da execução a deixa em avaliação)' {
    # 7.7 — modelo do menu (nota da opção 5) e itens do submenu pelos OBJETOS (número, rótulo e nota na linha seguinte)
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario
    $m1 = Get-ModeloMenuAtual; $n1 = (@($m1.Grupos | ForEach-Object { $_.Itens }) | Where-Object Numero -eq '5').Nota
    Set-Autorizado75 -L180 $false
    # 7.9 — no submenu, a remoção sem backup é a SELEÇÃO (consentimento próprio): ligada aqui para a 5 poder ficar habilitada
    $Script:Config.PermitirSelecaoSemBackup = $true; $Script:Config.VersaoRegraSelecaoSemBackup = 1
    $m2 = Get-ModeloMenuAtual; $n2 = (@($m2.Grupos | ForEach-Object { $_.Itens }) | Where-Object Numero -eq '5').Nota
    $l = New-Object System.Collections.ArrayList; Add-LinhasMenuPoliticas -Destino $l -Modelo (Get-ModeloPoliticasAtual) -Largura 100
    if ($Script:Desde734) {
        # 7.3.4 — as chaves não decidem: a 5 já nasce habilitada (Local >180 dias SEM BACKUP + seleção); com a trava destrutiva da execução, só avaliação
        $Script:Estado.DestrutivoBloqueado = $true; $m3 = Get-ModeloMenuAtual; $n3 = (@($m3.Grupos | ForEach-Object { $_.Itens }) | Where-Object Numero -eq '5').Nota
        $l3 = New-Object System.Collections.ArrayList; Add-LinhasMenuPoliticas -Destino $l3 -Modelo (Get-ModeloPoliticasAtual) -Largura 100; $Script:Estado.DestrutivoBloqueado = $false
        ($n1.Marcador -eq '[HABILITADA]') -and ($n1.Texto -match '>180d local SEM BACKUP') -and ($n1.Texto -match 'seleção SEM BACKUP') -and ($n2.Marcador -eq '[HABILITADA]') -and ($n2.Texto -notmatch 'AD >9m') -and
        ($n3.Marcador -eq '[SÓ AVALIAÇÃO]') -and ($n3.TextoCurto -match '^Avaliação disponível; remoção bloqueada') -and
        (Test-ItemSubmenu -Linhas $l -Numero '1' -Rotulo 'Avaliar todas as políticas' -NotaPadrao '^\[SOMENTE LEITURA\]') -and
        (Test-ItemSubmenu -Linhas $l -Numero '2' -Rotulo 'Remover — Local >180 dias (SEM BACKUP)' -NotaPadrao '^\[HABILITADA\]') -and
        (Test-ItemSubmenu -Linhas $l3 -Numero '2' -Rotulo 'Remover — Local >180 dias (SEM BACKUP)' -NotaPadrao '^\[BLOQUEADO\] só avalia') -and
        (Test-ItemSubmenu -Linhas $l -Numero '3' -Rotulo 'Selecionar perfis — SEM BACKUP (364 dias ou mais, ou 270 dias ou mais fora do AD)' -NotaPadrao '^\[HABILITADA\]') }
    else {
    ($n1.Marcador -eq '[SÓ AVALIAÇÃO]') -and ($n1.TextoCurto -match '^Avaliação disponível; remoção bloqueada') -and ($n2.Marcador -eq '[HABILITADA]') -and ($n2.Texto -match 'seleção SEM BACKUP') -and ($n2.Texto -notmatch '>180d') -and ($n2.Texto -notmatch 'AD >9m') -and
    (Test-ItemSubmenu -Linhas $l -Numero '1' -Rotulo 'Avaliar todas as políticas' -NotaPadrao '^\[SOMENTE LEITURA\]') -and
    (Test-ItemSubmenu -Linhas $l -Numero '2' -Rotulo 'Remover — Local >180 dias (backup obrigatório)' -NotaPadrao '^\[BLOQUEADO\] só avalia') -and
    (Test-ItemSubmenu -Linhas $l -Numero '3' -Rotulo 'Selecionar perfis — SEM BACKUP (364 dias ou mais, ou 270 dias ou mais fora do AD)' -NotaPadrao '^\[HABILITADA\]') } }   # 7.9 — item 3 = seleção sem backup
Test-Caso -Id 'A8.6' -Tipo Reproducao 'Tabela de candidatos: colunas por largura (>=100: local/AD/política/backup/estado; 80: SID e datas na 2ª linha), grupos por estado, motivo COMPLETO, sem passar da largura' {
    # 7.7 — sobre os OBJETOS: segmentos da tabela (cabeçalho, grupos, conteúdo) e largura de cada linha
    if (-not $Script:Tem75) { return $false }
    $mk = { param($n, $s, $est, $r, $bk, $loc, $ad, $mot) [pscustomobject]@{ Nome = $n; SID = $s; Estado = $est; Regra = $r; Backup = $bk; UltimoUsoLocalUtc = $loc; UltimoLogonADUtc = $ad; EstadoAD = $(if ($ad) { 'InativoConfirmado' } else { 'NaoConsultado' }); Motivos = @($mot); Explicacao = 'explicação da regra'; Acao = 'nenhuma'; Selecionado = $false } }
    $it = @((& $mk 'maria.silva.com.nome.muito.longo' $SID_A 'Autorizado' 'AD9Meses' 'Nenhum' $T0.AddDays(-10).ToString('o') $LIM9.AddDays(-20).ToString('o') $null),
            (& $mk 'joao' $SID_B 'Bloqueado' 'Local365' 'Nenhum' $T0.AddDays(-400).ToString('o') $null '[ADMIN] membro do grupo Administradores'),
            (& $mk 'ana' $SID_C 'Indeterminado' 'Nenhuma' 'NaoSeAplica' $null $null '[AD_NAO_CONSULTADO] AD >9 meses: não consultado'))
    $ok = $true
    foreach ($L in 80, 100, 120) {
        $dst = New-Object System.Collections.ArrayList; Add-LinhasTabelaPerfis -Destino $dst -Itens $it -Largura $L
        $tem = { param($re) @(Find-SegmentoTela -Linhas $dst -Padrao $re).Count -ge 1 }
        if (@(@($dst) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($L - 1) }).Count) { $ok = $false; Write-Host "      $L passou da largura" -ForegroundColor Yellow }
        if (-not ((& $tem '^Autorizados — .*\(1\)$') -and (& $tem '^Bloqueados — proteção ativa \(1\)$') -and (& $tem '^Indeterminados — .*\(1\)$'))) { $ok = $false; Write-Host "      $L grupos" -ForegroundColor Yellow }
        if (-not ((& $tem ([regex]::Escape("SID $SID_A"))) -and (& $tem 'maria\.silva\.com\.nome\.muito\.longo') -and (& $tem '^\[ADMIN\] membro do grupo Administradores$'))) { $ok = $false; Write-Host "      $L conteúdo" -ForegroundColor Yellow }
        if ($L -ge 100 -and -not (& $tem 'Último local +Último AD +Política +Backup +Estado')) { $ok = $false; Write-Host "      $L cabeçalho" -ForegroundColor Yellow }
        if ($L -lt 100 -and -not (& $tem '^Local .* · AD .* · .*SID')) { $ok = $false; Write-Host "      $L datas" -ForegroundColor Yellow }
    }
    $ok }
Test-Caso -Id 'A8.7' -Tipo Regressao 'Plano de exclusão: um bloco por SID, conta local + perfil nas ações, backup da regra, totais com/sem backup; nada omitido a 80 colunas (7.3.4+: todo alvo SEM BACKUP; totais "todos SEM BACKUP")' {
    # 7.7 — sobre os OBJETOS: segmentos do plano (cada ação, backup e totais) e largura de cada linha
    if (-not $Script:Tem75) { return $false }
    $a = [pscustomobject]@{ Nome = 'ana'; SID = $SID_L; Tipo = 'Local'; Regra = 'Local180'; Backup = 'Obrigatorio'; Acoes = @('BackupVerificado', 'RemoverContaLocal', 'RemoverPerfil'); Caminho = 'C:\Users\ana'; Explicacao = 'Local >180 dias: uso local há 200 dias' }
    $b = [pscustomobject]@{ Nome = 'maria'; SID = $SID_A; Tipo = 'Domínio'; Regra = 'AD9Meses'; Backup = 'Nenhum'; Acoes = @('RemoverPerfil'); Caminho = 'C:\Users\maria'; Explicacao = 'AD >9 meses (classificação pelo AD, independente do uso local)' }
    $l = New-Object System.Collections.ArrayList; Add-LinhasPlanoExclusao -Destino $l -Itens @($a, $b) -Largura 80 -DestinoBackup 'D:\Bkp'
    $tem = { param($re) @(Find-SegmentoTela -Linhas $l -Padrao $re).Count -ge 1 }
    $bk = if ($Script:Desde734) { (& $tem '^SEM BACKUP \(regra Local >180 dias\)') -and (& $tem '^SEM BACKUP \(regra AD >9 meses\)') -and (-not (& $tem 'VERIFICADO')) -and (& $tem '2 alvo\(s\) — todos SEM BACKUP') }
          else { (& $tem '^Backup VERIFICADO antes de remover, em D:\\Bkp') -and (& $tem '^SEM BACKUP \(regra AD >9 meses\)$') -and (& $tem '2 alvo\(s\) — 1 com backup verificado') }
    $ok = (@(@($l) | Where-Object { (Get-LarguraLinhaObj $_) -gt 79 }).Count -eq 0) -and (& $tem '^\[X\] CONTA LOCAL do Windows') -and (& $tem '^\[ \] conta no Active Directory — PRESERVADA') -and
    $bk -and (& $tem 'classificação pelo AD')
    if (-not $ok) { Write-Host ("      linhas: {0}" -f @($l).Count) -ForegroundColor Yellow }; $ok }
Test-Caso -Id 'A8.8' -Tipo Regressao 'Paginação: "[Página x/y]" com navegação e SAÍDA visíveis; as páginas somam todas as linhas' {
    # 7.7 — sobre os OBJETOS: cada página é uma lista de linhas; conteúdo e rodapé pelos segmentos
    if (-not $Script:Tem75) { return $false }
    $linhas = New-Object System.Collections.ArrayList; for ($k = 1; $k -le 50; $k++) { Add-LinhaTela -Destino $linhas -Segmentos @(New-SegmentoTela ("linha {0}" -f $k) 'Padrao') }
    $lista = Split-LinhasEmPaginas -Linhas @($linhas) -Altura 20 -Largura 80 -Titulo 'TESTE'
    $pags = @($lista)
    $conteudo = 0; foreach ($p in $pags) { $conteudo += @(Find-SegmentoTela -Linhas @($p) -Padrao '^linha \d+$').Count }
    $rodOk = @($pags | Where-Object { $u = @(Get-TextosSegmentosUteis @($_)[-1]); -not (($u.Count -eq 1) -and ($u[0] -cmatch '^\[Página \d+/\d+\] P próxima · A anterior · ENTER continua · 0 sai$')) }).Count -eq 0
    ($pags.Count -ge 3) -and ($conteudo -eq 50) -and $rodOk -and (@(Find-SegmentoTela -Linhas (Get-TelaA 'IdentidadeLonga' 80 12).Linhas -Padrao 'P = próxima').Count -eq 0) }
Test-Caso -Id 'A8.9' -Tipo Regressao 'Redesenho PURO: Show-TelaPrincipal não consulta WTS, IP, AD, CIM, TPM nem disco (espiões com zero chamadas)' {
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:FxA['DominioDiferente']
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 40 } }
    Set-Mock 'Write-LinhasTela' { param($Linhas) }
    foreach ($f in 'Get-PrivilegioContaAD', 'Get-EvidenciaAtividadeAD', 'Get-AvaliacaoPerfis', 'Start-SystemDiagnostics', 'Update-SessoesAmbiente') { Set-Mock $f ([scriptblock]::Create("Add-Chamada 'COLETA:$f'")) }
    Clear-Chamadas
    $Script:Silencioso = $false
    try { & { Show-TelaPrincipal } *> $null } finally { $Script:Silencioso = $true }
    ((Get-Chamadas 'COLETA:*') -eq 0) -and ((Get-Chamadas 'Rede:IP') -eq 0) -and ((Get-Chamadas 'Identidade:*') -eq 0) }
Test-Caso -Id 'A8.10' -Tipo Contrato 'Parser: funções novas de decisão e tela declaradas PURAS e aprovadas pelo detector de pureza' {
    if (-not $Script:Tem75) { return $false }
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $tk = $null; $er = $null; $ast = (Get-AstCodigo -Caminho $ScriptPath)
    $novas = @('Get-DecisaoPoliticaPerfil', 'Get-AutorizacaoRegra', 'Get-AvaliacaoUsoLocal', 'Add-LinhasTabelaPerfis', 'Add-LinhasPlanoExclusao', 'Get-ModeloPoliticas', 'Add-LinhasPoliticas', 'Split-LinhasEmPaginas', 'Get-MapaCores', 'Get-RazaoContraste')
    $puras = @($Script:FuncoesPurasTela)
    $permitidos = @($puras) + @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'New-Object', 'Format-Bytes')
    $ruim = @()
    foreach ($n in $novas) {
        if ($puras -notcontains $n) { $ruim += "$n (não declarada)"; continue }
        $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)
        $ruim += @(Get-ImpurezasFuncao -Funcao $f -Permitidos $permitidos | ForEach-Object { "$n -> $_" })
    }
    if ($ruim.Count) { Write-Host ('      {0}' -f ($ruim -join '; ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'A8.11' -Tipo Reproducao 'Quebra de texto: pontuação colada a rótulo indivisível não ganha espaço ("(regra AD >9 meses)", "(SEM BACKUP)"); rótulos continuam inteiros' {
    $a = @(Split-TextoPainel -Texto 'SEM BACKUP (regra AD >9 meses)' -Largura 60) -join '|'
    $b = @(Split-TextoPainel -Texto 'Local >365 dias (SEM BACKUP), [HABILITADA].' -Largura 60) -join '|'
    $c = @(Split-TextoPainel -Texto 'xxxxxxxxxxxxxxxxxxxxxx AD >9 meses: yyyy' -Largura 30) -join '|'
    ($a -ceq 'SEM BACKUP (regra AD >9 meses)') -and ($b -ceq 'Local >365 dias (SEM BACKUP), [HABILITADA].') -and ($c -ceq 'xxxxxxxxxxxxxxxxxxxxxx AD|>9 meses: yyyy') }
Test-Caso -Id 'A8.12' -Tipo Regressao 'Plano paginado: TODA página começa pelo título "PLANO DE EXCLUSÃO" (o paginador limpa a tela); plano de uma página mostra o título inteiro, mesmo quebrado' {
    # 7.7 — o dublê de Write-LinhasTela guarda as LINHAS (objetos); "limpar a tela" separa as páginas; título pelas palavras dos segmentos
    if (-not $Script:Tem75) { return $false }
    Reset-Cenario; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Silencioso = $false; $Silencioso = $false; $NaoPausar = $false; $Script:NaoPausar = $false
    $Script:TelasT = New-Object System.Collections.ArrayList; $Script:DimT = [pscustomobject]@{ Largura = 80; Altura = 14 }
    $Script:LimpaT = [pscustomobject]@{ Marca = 'LIMPA' }
    Set-Mock 'Get-DimensoesConsole' { $Script:DimT }
    Set-Mock 'Clear-Host' { [void]$Script:TelasT.Add($Script:LimpaT) }
    Set-Mock 'Write-LinhasTela' { param($Linhas) foreach ($x in @($Linhas)) { [void]$Script:TelasT.Add($x) } }
    $Script:FilaT = New-Object System.Collections.Queue; foreach ($x in '', '', '', '', '', 'X') { $Script:FilaT.Enqueue($x) }
    Set-Mock 'Read-Host' { param($Prompt) if ($Script:FilaT.Count) { $Script:FilaT.Dequeue() } else { 'X' } }
    $mk = { param($n, $s) [pscustomobject]@{ Nome = $n; SID = $s; Tipo = 'Domínio'; Regra = 'AD9Meses'; Backup = 'Nenhum'; Acoes = @('RemoverPerfil'); Caminho = "C:\Users\$n"; Explicacao = 'AD >9 meses (classificação pelo AD, independente do uso local)'; Estado = 'Autorizado' } }
    try {
        $r1 = & { Confirm-UserDeletion -Selecionados @((& $mk 'a' $SID_A), (& $mk 'b' $SID_B), (& $mk 'c' $SID_C), (& $mk 'd' $SID_D)) } 6> $null
        $pags = New-Object System.Collections.ArrayList; $cur = $null
        foreach ($x in $Script:TelasT) { if ([object]::ReferenceEquals($x, $Script:LimpaT)) { if ($null -ne $cur) { [void]$pags.Add($cur) }; $cur = New-Object System.Collections.ArrayList } elseif ($null -ne $cur) { [void]$cur.Add($x) } }
        if ($null -ne $cur) { [void]$pags.Add($cur) }
        $comConteudo = @($pags | Where-Object { @(Find-SegmentoTela -Linhas $_ -Padrao '\[Página \d+/\d+\]').Count })
        $semTitulo = @($comConteudo | Where-Object { $p = $_; $pri = @(@($p) | Where-Object { @(Get-SegmentosUteis $_).Count })[0]; -not ($pri -and (@(Get-TextosSegmentosUteis $pri)[0] -cmatch 'PLANO DE EXCLUSÃO')) })
        $Script:TelasT.Clear(); $Script:DimT = [pscustomobject]@{ Largura = 40; Altura = 60 }
        $r2 = & { Confirm-UserDeletion -Selecionados @((& $mk 'a' $SID_A)) } 6> $null
        $pal2 = @(Get-PalavrasTela @($Script:TelasT | Where-Object { -not [object]::ReferenceEquals($_, $Script:LimpaT) }))
    } finally { $Script:Silencioso = $true; $Silencioso = $true; $NaoPausar = $true; $Script:NaoPausar = $true }
    $ok = ($comConteudo.Count -ge 2) -and ($semTitulo.Count -eq 0) -and ((Find-SequenciaPalavras $pal2 'PLANO DE EXCLUSÃO — CONFIRA ANTES DE CONFIRMAR') -ge 1) -and ($r1 -eq $false) -and ($r2 -eq $false)
    if (-not $ok) { Write-Host ("      páginas com rodapé {0}; sem título {1}; palavras 40 col: {2}" -f $comConteudo.Count, $semTitulo.Count, $pal2.Count) -ForegroundColor Yellow }
    $ok }
}

# =============================================================================
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
