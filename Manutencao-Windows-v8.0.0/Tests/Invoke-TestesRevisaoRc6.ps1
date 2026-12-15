#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da rc6: política Inativos9MesesAD, contexto de identidade na tela e
    contrato de casos do gate. Portátil: somente mocks, dados FICTÍCIOS e pasta
    temporária — nenhuma consulta real ao AD, nenhuma exclusão real.

.DESCRIPTION
    Grupos:
      W1  regra temporal: 9 meses de CALENDÁRIO (não 270 dias), limite estrito,
          fim de mês, fevereiro, ano bissexto, relógio sem prova, datas futuras;
      W2  combinações local x AD (e Enabled separado de inatividade);
      W3  evidência AD (pura): maior lastLogon entre DCs, timestamp replicado,
          DC indisponível/timeout/acesso negado, DNS, adaptador ausente, RODC,
          trust não resolvido, zero/nulo, nunca logada, objeto ausente, SID
          divergente, SIDHistory, homônimos, conta renomeada, escopo;
      W4  orquestração da consulta: topologia uma vez por rodada, PDC primeiro,
          limite de DCs, tempo-limite, cancelamento, revalidação sem cache;
      W5  política integrada com ESPIÕES de mutação: levantamento, remoção
          autorizada (só o perfil), WhatIf, atividade nova na revalidação e
          durante o backup, evidência vencida, sessão, proteções, bypass pelo
          executor, configuração antiga, backup, processos, idempotência,
          menu/CLI/relatório;
      W6  tela: contexto (autoridade, ingresso, consulta AD), cenários RunAs,
          SYSTEM, AD offline, domínio diferente, nomes longos/Unicode,
          80x25/100x30/120x40, paginação, redesenho sem rede, silencioso;
      W7  gate: suíte parcial com contadores coerentes, DataUtc inválida,
          Casos como objeto, Execucao, contrato; controles positivos.
    Tipos: Reproducao (falha na 7.4.0-rc5), Regressao (contrato novo da rc6),
    Positivo (guarda), Contrato (estrutura verificada pelo parser).

.EXAMPLE
    .\Invoke-TestesRevisaoRc6.ps1
    .\Invoke-TestesRevisaoRc6.ps1 -ScriptPath <rc5>\Manutencao-Windows.ps1 -RaizFerramentas <rc5>\Tools
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$RaizFerramentas = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Tools'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('W1', 'W2', 'W3', 'W4', 'W5', 'W6', 'W7'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'RevisaoRc6'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('W1', 'W2', 'W3', 'W4', 'W5', 'W6', 'W7') -Solicitados $Grupos
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwrc6'
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
Write-Host ("Script: {0} | ferramentas: {1} | importação: {2} | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), $RaizFerramentas, $plano.Modo, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }
$Script:TemRc6 = (Test-FuncaoExiste 'Get-AvaliacaoAtividadeAD') -and (Test-FuncaoExiste 'Invoke-PoliticaInativos9MesesAD')
# 7.3.4 — contrato POR RELEASE (decisão do usuário: exclusão de perfis sem travas de configuração e sem backup): até a
# 7.3.3 vale o contrato antigo dos casos marcados "7.3.4+"; a partir da 7.3.4-sem-travas, o novo (Test-ReleaseAtualDesde)
$Script:Desde734 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.4-sem-travas'

$Script:RaizPerfis = Join-Path $Script:H.TmpBase 'Users'
Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $Script:RaizPerfis -Force | Out-Null
$T0 = [datetime]::SpecifyKind([datetime]'2026-09-27T12:00:00', [DateTimeKind]::Utc)
$LIM = [datetime]::SpecifyKind([datetime]'2025-12-27T12:00:00', [DateTimeKind]::Utc)   # T0 - 9 meses de calendário
$SID_A = 'S-1-5-21-7-7-7-1100'; $SID_B = 'S-1-5-21-7-7-7-1200'; $SID_LOCAL = 'S-1-5-21-1-1-1-1001'
$DCS = @('dc1.empresa.exemplo', 'dc2.empresa.exemplo', 'dc3.empresa.exemplo')
function ConvertTo-FT { param([datetime]$Data) return ([datetime]::SpecifyKind($Data, [DateTimeKind]::Utc)).ToFileTimeUtc().ToString() }

$Script:RotasCim = @{}
function Set-RotaCim { param([string]$Chave, [scriptblock]$Corpo) $Script:RotasCim[$Chave] = $Corpo }
$Script:MockCim = {
    [CmdletBinding()] param([string]$ClassName, [string]$Filter, [string]$Namespace, [string]$Query)
    $chave = if ($Query) { 'QUERY' } else { $ClassName }
    if ($Script:RotasCim.ContainsKey($chave)) { return (& $Script:RotasCim[$chave] $Filter $Namespace $Query) }
    Register-Violacao 'Get-CimInstance' "classe não roteada: $chave"; throw "Get-CimInstance não roteado no teste: $chave"
}
function New-DepsCompletas { [pscustomobject]@{ PorSid = @{}; NaoResolvidos = @(); Completo = $true; Mapa = @{}
    Fontes = [ordered]@{ Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null }
                         Tarefas  = [pscustomobject]@{ Nome = 'Tarefas';  Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null } } } }
function New-AdminsOk { [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true } }

$Script:StatsIniciais = @{}; foreach ($k in @($Script:Stats.Keys)) { $Script:StatsIniciais[$k] = $Script:Stats[$k] }
function Reset-Cenario {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear(); $Script:RotasCim = @{}
    foreach ($k in @($Script:StatsIniciais.Keys)) { $Script:Stats[$k] = $Script:StatsIniciais[$k] }
    $Script:Modulos.Clear(); $Script:ModulosDetalhe.Clear()
    $Script:Config = Get-DefaultConfig
    $Script:Estado.RunId = 'TESTE0000006'; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.ModulosSolicitados = $null; $Script:Estado.TarefasSolicitadas = @()
    $Script:Estado.Cancelado = $false; $Script:Estado.PoliticaAtiva = 'Manual'; $Script:Estado.PreparacaoConcluida = $true
    $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.MotivoReferenciaTemporal = 'não avaliado'
    $Script:Estado.ReferenciaTemporalValidaAteSeg = $null; $Script:Estado.EvidenciaTemporal = $null
    if ($Script:Estado.Contains('PoliticaInativosAD')) { $Script:Estado.PoliticaInativosAD = $null }
    $Script:ReferenciaTempo = $null; $Script:ContasLocaisCompleto = $true
    $Script:RelogioFixoUtc = $T0; Set-EvidenciaTemporalTeste -Utc $T0   # relógio de parede = referência validada (sem salto)
    $Script:Ambiente = [pscustomobject]@{ Computador = 'PC-TESTE'; Administrador = $false; UsuarioSID = 'S-1-5-21-9-9-9-1001'; PartOfDomain = $true; DominioDNS = 'empresa.exemplo'
                                          IngressoVerificado = $true; Sessoes = @(); SessoesCompleto = $true; SessoesResumo = 'nenhuma detectada' }
}
function Set-TravasAD { param([bool]$Nova = $true, [bool]$Global = $true, [bool]$Dominio = $true, [bool]$Backup = $true, [bool]$SemBackup = $false)
    $Script:Config.PermitirRemoverPerfisInativosAD = $Nova; $Script:Config.PermitirPoliticaAD9Meses = $Nova; $Script:Config.ExcluirContasLocais = $Global; $Script:Config.PermitirRemoverPerfilDominio = $Dominio   # 7.5: cada regra tem chave PRÓPRIA (a legada não autoriza) e identidade local exige PermitirRemoverContaLocal
    $Script:Config.CriarBackupPerfil = $Backup; $Script:Config.DestinoBackup = $(if ($Backup) { Join-Path $Script:H.TmpBase 'backup' } else { '' }); $Script:Config.PerfisInativosADSemBackup = $true }   # 7.5: chave LEGADA (false explícito conflita com a AD >9 meses, que nunca faz backup)

# ---- adaptador AD simulado (usado por W4 e W5) ----
function Set-MocksAdaptador {
    param($Topo = (New-TopoTeste), [hashtable]$LL = $null, [bool]$Cancelar = $false)
    $Script:TopoCen = $Topo; $Script:CancelarCen = $Cancelar
    $Script:LLCen = if ($LL) { $LL } else { $m = @{}; foreach ($d in $DCS) { $m[$d] = (ConvertTo-FT $LIM.AddDays(-30)) }; $m }
    Set-Mock 'Initialize-AdaptadorLDAP' { Add-Chamada 'AD:Adaptador'; [pscustomobject]@{ Disponivel = $true; Erro = $null } }
    # 7.5 — privilégio no AD vem de Get-PrivilegioContaAD (tokenGroups transitivo; adminCount só veta):
    # nesta suíte a conta fictícia é VERIFICADA sem privilégio (os casos de privilégio estão na Revisao750)
    Set-Mock 'Get-PrivilegioContaAD' { param($Sid, $CacheTopologia) Add-Chamada "AD:Privilegio:$Sid"
        [pscustomobject]@{ Privilegiada = $false; Codigo = 'AD_SEM_PRIVILEGIO'; Motivo = 'tokenGroups sem grupo protegido (teste)'; Conta = 'maria'; Dominio = 'empresa.exemplo'; GruposProtegidos = @(); Fonte = 'tokenGroups' } }
    Set-Mock 'Get-TopologiaDominioAD' { param($SidDominio, $TimeoutSeg) Add-Chamada "AD:Topologia:$SidDominio"; $Script:TopoCen }
    Set-Mock 'Read-ObjetoADPorSid' { param($Servidor, $DominioDns, $Sid, $TimeoutSeg) Add-Chamada "AD:Objeto:$Servidor"
        if ($Script:ObjetoFalhaEm -and $Servidor -eq $Script:ObjetoFalhaEm) { return (New-BuscaTeste -Sucesso $false -Erro 'LDAP: servidor indisponível' -Objetos @()) }
        New-BuscaTeste -Objetos @((New-ObjTeste -Sid $Sid)) }
    Set-Mock 'Read-LastLogonDC' { param($Servidor, $ObjectGuid, $TimeoutSeg) Add-Chamada "AD:LastLogon:$Servidor"
        if ($Script:HookLeitura) { return (& $Script:HookLeitura $Servidor $ObjectGuid) }
        $v = $Script:LLCen[$Servidor]
        if ($v -eq 'FALHA') { return (New-LeituraTeste -Dc $Servidor -LastLogon $null -Sucesso $false -Erro 'tempo limite de 15 s esgotado') }
        New-LeituraTeste -Dc $Servidor -LastLogon $v -Sid ($ObjectGuid -replace '^g-', '') }
    Set-Mock 'Test-CancelamentoSolicitado' { Add-Chamada 'AD:Cancelamento?'; $Script:CancelarCen }
}
$Script:ObjetoFalhaEm = $null; $Script:HookLeitura = $null

# ---- construtores de evidência AD (fictícia) ----
function New-TopoTeste { param([string[]]$Dcs = $DCS, [string[]]$Rodcs = @(), [bool]$Encontrado = $true, [bool]$Completo = $true, [string]$Pdc = 'dc1.empresa.exemplo', [string[]]$Erros = @())
    [pscustomobject]@{ Encontrado = $Encontrado; DominioSid = 'S-1-5-21-7-7-7'; DominioDns = $(if ($Encontrado) { 'empresa.exemplo' } else { $null }); Pdc = $Pdc
                       DCs = @($Dcs | ForEach-Object { [pscustomobject]@{ Nome = $_; Site = 'Sede'; RODC = ($Rodcs -contains $_) } }); Completo = $Completo; Origem = 'floresta'; Erros = @($Erros) } }
function New-ObjTeste { param([string]$Sid = $SID_A, [string]$Sam = 'maria', $Uac = 512, $Llt = $null, [string[]]$Hist = @())
    [pscustomobject]@{ Dn = "CN=$Sam,OU=Usuarios,DC=empresa,DC=exemplo"; Sam = $Sam; Guid = ('g-' + $Sid); SidObjeto = $Sid; SidHistorico = @($Hist); Uac = "$Uac"; LastLogonTimestamp = $Llt; Classes = @('user') } }
function New-BuscaTeste { param([object[]]$Objetos = @((New-ObjTeste)), [bool]$Sucesso = $true, [string]$Erro = $null)
    [pscustomobject]@{ Servidor = 'dc1.empresa.exemplo'; Sucesso = $Sucesso; Objetos = @($Objetos); Erro = $Erro } }
function New-LeituraTeste { param([string]$Dc, $LastLogon, [string]$Sid = $SID_A, [bool]$Sucesso = $true, [string]$Erro = $null)
    [pscustomobject]@{ Servidor = $Dc; Sucesso = $Sucesso; LastLogon = $LastLogon; SidObjeto = $(if ($Sucesso) { $Sid } else { $null }); Erro = $Erro } }
function New-LeiturasTeste { param([datetime]$Data = $LIM.AddDays(-30), [string]$Sid = $SID_A) @($DCS | ForEach-Object { New-LeituraTeste -Dc $_ -LastLogon (ConvertTo-FT $Data) -Sid $Sid }) }
function Get-AvTeste { param($Topo = (New-TopoTeste), $Busca = (New-BuscaTeste), [object[]]$Leituras = (New-LeiturasTeste), [datetime]$Limite = $LIM, [bool]$Cancelado = $false, [string]$ErroAd = '', [string]$Sid = $SID_A)
    Get-AvaliacaoAtividadeAD -Sid $Sid -Topologia $Topo -Busca $Busca -Leituras $Leituras -LimiteUtc $Limite -AgoraUtc $T0 -Cancelado $Cancelado -ErroAdaptador $ErroAd }
function Get-CodAD { param([datetime]$Local = $LIM.AddDays(-60), $Av = $null, [switch]$SemEvidencia, $Limite = $LIM, [string]$Sid = $SID_A, [string]$Pasta = 'maria.EMPRESA', [bool]$Loaded = $false, $Admins = (New-AdminsOk), $Deps = (New-DepsCompletas))
    $perfil = [pscustomobject]@{ SID = $Sid; LocalPath = (Join-Path $Script:RaizPerfis $Pasta); Special = $false; Loaded = $Loaded }
    $uso = [pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = $Local; FonteConfiavel = 'Win32_UserProfile.LastUseTime' }
    if (-not $SemEvidencia -and -not $Av) { $Av = Get-AvTeste }
    $ev = if ($SemEvidencia) { $null } else { [pscustomobject]@{ Avaliacao = $Av } }
    # 7.5 — privilégio VERIFICADO (tokenGroups) sem grupo protegido: adminCount ausente não prova nada sozinho
    $semPriv = [pscustomobject]@{ Privilegiada = $false; Codigo = 'AD_SEM_PRIVILEGIO'; Motivo = 'tokenGroups sem grupo protegido (teste)' }
    return @(Get-CodigosMotivo @(Test-ProtectedUser -Perfil $perfil -Admins $Admins -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1' -Uso $uso -Dias 0 -Politica 'Inativos9MesesAD' -Dependencias $Deps -LimiteUtc $Limite -EvidenciaAD $ev -PrivilegioAD $semPriv)) }

function Test-SemMotivos { <# vazio => $true; senão mostra os códigos (diagnóstico do FAIL) #> param([object[]]$Codigos)
    $c = @($Codigos | Where-Object { $_ }); if ($c.Count) { Write-Host ("      motivos: {0} | relógio: {1}" -f ($c -join ', '), $Script:Estado.MotivoReferenciaTemporal) -ForegroundColor Yellow }; return ($c.Count -eq 0) }
# =============================================================================
if (Test-Grupo 'W1') {
Write-Host ''; Write-Host '=== W1 — REGRA TEMPORAL (9 MESES DE CALENDÁRIO) ===' -ForegroundColor Cyan

Test-Caso -Id 'W1.1' -Tipo Regressao 'Limite = agora − 9 meses de calendário: fim de mês, fevereiro e ano bissexto' {
    if (-not $Script:TemRc6) { return $false }
    $u = { param($s) [datetime]::SpecifyKind([datetime]$s, [DateTimeKind]::Utc) }
    ((Get-LimiteInatividadeMesesUtc -AgoraUtc (& $u '2026-11-30T12:00:00')) -eq (& $u '2026-02-28T12:00:00')) -and
    ((Get-LimiteInatividadeMesesUtc -AgoraUtc (& $u '2026-03-31T00:00:00')) -eq (& $u '2025-06-30T00:00:00')) -and
    ((Get-LimiteInatividadeMesesUtc -AgoraUtc (& $u '2024-11-29T00:00:00')) -eq (& $u '2024-02-29T00:00:00')) -and
    ((Get-LimiteInatividadeMesesUtc -AgoraUtc (& $u '2025-11-29T00:00:00')) -eq (& $u '2025-02-28T00:00:00')) -and
    ((Get-LimiteInatividadeMesesUtc -AgoraUtc $T0) -eq $LIM) -and ((Get-LimiteInatividadeMesesUtc -AgoraUtc $T0).Kind -eq [DateTimeKind]::Utc) }

Test-Caso -Id 'W1.2' -Tipo Regressao 'Nove meses NÃO são 270 dias: uso local há 272 dias (anterior a 270 d, posterior ao limite de 9 meses) é preservado' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-EvidenciaTemporalTeste -Utc $T0
    $r = Get-AvaliacaoUsoLocalLimite -Uso ([pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = $T0.AddDays(-272); FonteConfiavel = 'x' }) -LimiteUtc $LIM -AgoraUtc $T0
    ((($T0 - $LIM).TotalDays) -ne 270) -and (-not $r.Anterior) -and ($r.Codigo -eq 'LOCAL_RECENTE') }

Test-Caso -Id 'W1.3' -Tipo Regressao 'Uso local: um instante antes do limite => anterior; exatamente no limite ou depois => preserva (comparação estrita)' {
    if (-not $Script:TemRc6) { return $false }
    $av = { param($d) Get-AvaliacaoUsoLocalLimite -Uso ([pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = $d; FonteConfiavel = 'x' }) -LimiteUtc $LIM -AgoraUtc $T0 }
    ((& $av $LIM.AddTicks(-1)).Anterior -eq $true) -and ((& $av $LIM).Anterior -eq $false) -and ((& $av $LIM.AddSeconds(1)).Anterior -eq $false) }

Test-Caso -Id 'W1.4' -Tipo Regressao 'Logon AD: maior lastLogon um instante antes do limite => InativoConfirmado; exatamente no limite ou depois => AtivoRecente' {
    if (-not $Script:TemRc6) { return $false }
    $a = Get-AvTeste -Leituras (New-LeiturasTeste -Data $LIM.AddSeconds(-1))
    $b = Get-AvTeste -Leituras (New-LeiturasTeste -Data $LIM)
    $c = Get-AvTeste -Leituras (New-LeiturasTeste -Data $LIM.AddDays(1))
    ($a.Estado -eq 'InativoConfirmado') -and ($b.Estado -eq 'AtivoRecente') -and ($c.Estado -eq 'AtivoRecente') }

Test-Caso -Id 'W1.5' -Tipo Regressao 'Datas futuras e sem fonte: uso local futuro, sem fonte confiável e lastLogon no futuro impedem a elegibilidade' {
    if (-not $Script:TemRc6) { return $false }
    $f = Get-AvaliacaoUsoLocalLimite -Uso ([pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = $T0.AddDays(2); FonteConfiavel = 'x' }) -LimiteUtc $LIM -AgoraUtc $T0
    $s = Get-AvaliacaoUsoLocalLimite -Uso ([pscustomobject]@{ TemFonteConfiavel = $false; DataConservadora = $null; FonteConfiavel = 'nenhuma' }) -LimiteUtc $LIM -AgoraUtc $T0
    $ll = @(New-LeituraTeste -Dc $DCS[0] -LastLogon (ConvertTo-FT $T0.AddDays(10))) + @(New-LeiturasTeste | Select-Object -Skip 1)
    $ad = Get-AvTeste -Leituras $ll
    ($f.Codigo -eq 'LOCAL_DATA_FUTURA') -and ($s.Codigo -eq 'LOCAL_SEM_FONTE') -and ($ad.Estado -ne 'InativoConfirmado') }

# 7.5 — o limite vem SÓ da referência validada (fonte única da decisão); -LimiteUtc
# ficou por compatibilidade. O caso agora remove a referência de verdade.
Test-Caso -Id 'W1.6' -Tipo Regressao 'Relógio sem prova: sem referência temporal vigente o limite não é calculado e o perfil é bloqueado por [RELOGIO]' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-TravasAD
    $Script:ReferenciaTempo = $null; $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.ReferenciaTemporalValidaAteSeg = $null
    $c = Get-CodAD -Limite $null
    ($c -contains 'RELOGIO') }
}

# =============================================================================
if (Test-Grupo 'W2') {
Write-Host ''; Write-Host '=== W2 — LOCAL x AD (CUMULATIVO) E ENABLED ===' -ForegroundColor Cyan
Test-Caso -Id 'W2.1' -Tipo Regressao 'Local antigo + AD antigo, tudo autorizado => candidato sem motivos' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-TravasAD; Set-EvidenciaTemporalTeste -Utc $T0
    Test-SemMotivos (Get-CodAD) }
Test-Caso -Id 'W2.2' -Tipo Regressao 'Local antigo + AD RECENTE => preservado [AD_RECENTE]' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-TravasAD; Set-EvidenciaTemporalTeste -Utc $T0
    (Get-CodAD -Av (Get-AvTeste -Leituras (New-LeiturasTeste -Data $T0.AddDays(-5)))) -contains 'AD_RECENTE' }
# 7.5 — CONTRATO NOVO (pedido do solicitante): a AD >9 meses é INDEPENDENTE do uso
# local. Uso local recente não preserva mais; sessão, perfil carregado, processos e
# demais proteções continuam bloqueando (W5.8, W5.13, Revisao750).
Test-Caso -Id 'W2.3' -Tipo Regressao 'Local RECENTE + AD antigo => AD >9 meses satisfeita (7.5: independente do uso local), sem [LOCAL_RECENTE]' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-TravasAD; Set-EvidenciaTemporalTeste -Utc $T0
    $c = @(Get-CodAD -Local $T0.AddDays(-10))
    ($c -notcontains 'LOCAL_RECENTE') -and (Test-SemMotivos $c) }
Test-Caso -Id 'W2.4' -Tipo Regressao 'Conta AD DESABILITADA com logon recente => preservada (desabilitada não é sinônimo de inativa); Enabled registrado à parte' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-TravasAD; Set-EvidenciaTemporalTeste -Utc $T0
    $av = Get-AvTeste -Busca (New-BuscaTeste -Objetos @((New-ObjTeste -Uac 514))) -Leituras (New-LeiturasTeste -Data $T0.AddDays(-3))
    ($av.Habilitada -eq $false) -and ($av.Estado -eq 'AtivoRecente') -and ((Get-CodAD -Av $av) -contains 'AD_RECENTE') }
Test-Caso -Id 'W2.5' -Tipo Regressao 'ExigirContaADDesabilitada ACRESCENTA condição: habilitada => [AD_HABILITADA]; desabilitada e inativa => candidato' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-TravasAD; Set-EvidenciaTemporalTeste -Utc $T0; $Script:Config.ExigirContaADDesabilitada = $true
    $hab = Get-CodAD
    $des = Get-CodAD -Av (Get-AvTeste -Busca (New-BuscaTeste -Objetos @((New-ObjTeste -Uac 514))))
    ($hab -contains 'AD_HABILITADA') -and (Test-SemMotivos $des) }
# 7.5 — CONTRATO NOVO: ExigirContaADDesabilitada continua condição ADICIONAL (nunca
# substitui a de tempo do AD); o uso local não entra mais na AD >9 meses.
Test-Caso -Id 'W2.6' -Tipo Regressao 'ExigirContaADDesabilitada é condição ADICIONAL: AD antigo + desabilitada => satisfeita (mesmo com uso local recente, 7.5); AD RECENTE + desabilitada => preservada' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-TravasAD; Set-EvidenciaTemporalTeste -Utc $T0; $Script:Config.ExigirContaADDesabilitada = $true
    $a = @(Get-CodAD -Local $T0.AddDays(-1) -Av (Get-AvTeste -Busca (New-BuscaTeste -Objetos @((New-ObjTeste -Uac 514)))))
    $b = @(Get-CodAD -Local $T0.AddDays(-1) -Av (Get-AvTeste -Busca (New-BuscaTeste -Objetos @((New-ObjTeste -Uac 514))) -Leituras (New-LeiturasTeste -Data $T0.AddDays(-3))))
    (Test-SemMotivos $a) -and ($b -contains 'AD_RECENTE') }
Test-Caso -Id 'W2.7' -Tipo Regressao 'Sem evidência AD => [AD_NAO_CONSULTADO] (nunca elegível só pelo uso local)' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-TravasAD; Set-EvidenciaTemporalTeste -Utc $T0
    (Get-CodAD -SemEvidencia) -contains 'AD_NAO_CONSULTADO' }
}

# =============================================================================
if (Test-Grupo 'W3') {
Write-Host ''; Write-Host '=== W3 — EVIDÊNCIA AD (PURA) ===' -ForegroundColor Cyan
Test-Caso -Id 'W3.1' -Tipo Regressao 'Maior lastLogon em DC diferente do PDC/primeiro: vale o MAIOR (dc3) e decide' {
    if (-not $Script:TemRc6) { return $false }
    $l = @((New-LeituraTeste $DCS[0] (ConvertTo-FT $LIM.AddDays(-200))), (New-LeituraTeste $DCS[1] (ConvertTo-FT $LIM.AddDays(-100))), (New-LeituraTeste $DCS[2] (ConvertTo-FT $T0.AddDays(-2))))
    $a = Get-AvTeste -Leituras $l
    ($a.DcMaiorLastLogon -eq $DCS[2]) -and ($a.Estado -eq 'AtivoRecente') -and ($a.MaiorLastLogonUtc -eq $T0.AddDays(-2)) }
Test-Caso -Id 'W3.2' -Tipo Regressao 'lastLogonTimestamp (replicado) antigo e lastLogon recente num DC => AtivoRecente' {
    if (-not $Script:TemRc6) { return $false }
    $l = @((New-LeituraTeste $DCS[0] (ConvertTo-FT $LIM.AddDays(-40))), (New-LeituraTeste $DCS[1] (ConvertTo-FT $T0.AddDays(-1))), (New-LeituraTeste $DCS[2] '0'))
    (Get-AvTeste -Busca (New-BuscaTeste -Objetos @((New-ObjTeste -Llt (ConvertTo-FT $LIM.AddDays(-90))))) -Leituras $l).Estado -eq 'AtivoRecente' }
Test-Caso -Id 'W3.3' -Tipo Regressao 'lastLogonTimestamp recente basta para PRESERVAR mesmo com lastLogon antigo em todos os DCs' {
    if (-not $Script:TemRc6) { return $false }
    (Get-AvTeste -Busca (New-BuscaTeste -Objetos @((New-ObjTeste -Llt (ConvertTo-FT $T0.AddDays(-4)))))).Estado -eq 'AtivoRecente' }
Test-Caso -Id 'W3.4' -Tipo Regressao 'DC indisponível, tempo esgotado ou acesso negado => cobertura INCOMPLETA (Desconhecido), nunca inativo' {
    if (-not $Script:TemRc6) { return $false }
    $ok = $true
    foreach ($err in 'LDAP: servidor indisponível', 'tempo limite de 15 s esgotado', 'Acesso negado') {
        $l = @(New-LeiturasTeste | Select-Object -First 2) + @(New-LeituraTeste -Dc $DCS[2] -LastLogon $null -Sucesso $false -Erro $err)
        $a = Get-AvTeste -Leituras $l
        if ($a.Estado -ne 'Desconhecido' -or $a.Codigo -ne 'AD_COBERTURA_INCOMPLETA' -or $a.Completo) { $ok = $false } }
    $ok }
Test-Caso -Id 'W3.5' -Tipo Regressao 'DNS/descoberta falhando e domínio/trust não resolvido => Falha; descoberta incompleta => Desconhecido' {
    if (-not $Script:TemRc6) { return $false }
    $a = Get-AvTeste -Topo (New-TopoTeste -Encontrado $false -Erros @('floresta atual: o servidor não está operacional (DNS)'))
    $b = Get-AvTeste -Topo (New-TopoTeste -Completo $false -Erros @('controladores do domínio: acesso negado'))
    ($a.Estado -eq 'Falha') -and ($a.Codigo -eq 'AD_DOMINIO_NAO_RESOLVIDO') -and ($b.Estado -eq 'Desconhecido') -and ($b.Codigo -eq 'AD_DESCOBERTA_INCOMPLETA') }
Test-Caso -Id 'W3.6' -Tipo Regressao 'Adaptador LDAP ausente => Falha com diagnóstico claro (RSAT não exigido; nada instalado)' {
    if (-not $Script:TemRc6) { return $false }
    $a = Get-AvTeste -ErroAd 'Não foi possível carregar System.DirectoryServices.Protocols'
    ($a.Estado -eq 'Falha') -and ($a.Codigo -eq 'AD_ADAPTADOR') -and ($a.Motivo -match 'RSAT não é exigido') }
Test-Caso -Id 'W3.7' -Tipo Regressao 'RODC relevante: logon recente só no RODC => AtivoRecente; RODC sem resposta => incompleta' {
    if (-not $Script:TemRc6) { return $false }
    $dcs4 = @($DCS) + @('rodc1.filial.empresa.exemplo')
    $topo = New-TopoTeste -Dcs $dcs4 -Rodcs @('rodc1.filial.empresa.exemplo')
    $l1 = @(New-LeiturasTeste) + @(New-LeituraTeste 'rodc1.filial.empresa.exemplo' (ConvertTo-FT $T0.AddDays(-6)))
    $l2 = @(New-LeiturasTeste) + @(New-LeituraTeste -Dc 'rodc1.filial.empresa.exemplo' -LastLogon $null -Sucesso $false -Erro 'tempo limite')
    $a = Get-AvTeste -Topo $topo -Leituras $l1; $b = Get-AvTeste -Topo $topo -Leituras $l2
    ($a.Estado -eq 'AtivoRecente') -and (@($a.Rodcs) -contains 'rodc1.filial.empresa.exemplo') -and ($b.Codigo -eq 'AD_COBERTURA_INCOMPLETA') }
Test-Caso -Id 'W3.8' -Tipo Regressao 'Zero/nulo e "nunca" (0x7FFFFFFFFFFFFFFF) em todos os DCs => AD_SEM_LOGON (ausência de prova, não inatividade)' {
    if (-not $Script:TemRc6) { return $false }
    $z = @($DCS | ForEach-Object { New-LeituraTeste $_ '0' })
    $n = @($DCS | ForEach-Object { New-LeituraTeste $_ '9223372036854775807' })
    $v = @($DCS | ForEach-Object { New-LeituraTeste $_ $null })
    ((Get-AvTeste -Leituras $z).Codigo -eq 'AD_SEM_LOGON') -and ((Get-AvTeste -Leituras $n).Codigo -eq 'AD_SEM_LOGON') -and ((Get-AvTeste -Leituras $v).Codigo -eq 'AD_SEM_LOGON') }
Test-Caso -Id 'W3.9' -Tipo Regressao 'Objeto ausente, SID divergente num DC, SIDHistory e homônimos (2 objetos) => Desconhecido, perfil preservado' {
    if (-not $Script:TemRc6) { return $false }
    $aus = Get-AvTeste -Busca (New-BuscaTeste -Objetos @())
    $div = Get-AvTeste -Leituras (@(New-LeiturasTeste | Select-Object -First 2) + @(New-LeituraTeste -Dc $DCS[2] -LastLogon (ConvertTo-FT $LIM.AddDays(-30)) -Sid 'S-1-5-21-7-7-7-9999'))
    $his = Get-AvTeste -Busca (New-BuscaTeste -Objetos @((New-ObjTeste -Sid 'S-1-5-21-8-8-8-3000' -Hist @($SID_A))))
    $hom = Get-AvTeste -Busca (New-BuscaTeste -Objetos @((New-ObjTeste), (New-ObjTeste -Sid 'S-1-5-21-8-8-8-1100' -Hist @($SID_A))))
    ($aus.Codigo -eq 'AD_OBJETO_AUSENTE') -and ($div.Codigo -eq 'AD_SID_DIVERGENTE') -and ($his.Codigo -eq 'AD_SIDHISTORY') -and ($hom.Estado -eq 'Desconhecido') -and
    (@($aus, $div, $his, $hom) | Where-Object { $_.Estado -eq 'InativoConfirmado' }).Count -eq 0 }
Test-Caso -Id 'W3.10' -Tipo Regressao 'Conta RENOMEADA (sAMAccountName diferente da pasta) continua identificada pelo SID: decisão igual' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-TravasAD; Set-EvidenciaTemporalTeste -Utc $T0
    $av = Get-AvTeste -Busca (New-BuscaTeste -Objetos @((New-ObjTeste -Sam 'maria.nova')))
    ($av.Estado -eq 'InativoConfirmado') -and ($av.Conta -eq 'maria.nova') -and (Test-SemMotivos (Get-CodAD -Av $av -Pasta 'maria.EMPRESA')) }
Test-Caso -Id 'W3.11' -Tipo Regressao 'Escopo: perfis local, órfão e Entra ID ficam FORA da política AD ([ESCOPO])' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-TravasAD; Set-EvidenciaTemporalTeste -Utc $T0
    $ok = $true
    foreach ($tipo in 'Local', 'Órfão local', 'EntraID') { if (@(@((Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo $tipo).Motivos) -match '^\[ESCOPO\]').Count -ne 1) { $ok = $false } }
    $entra = Get-CodAD -Sid 'S-1-12-1-1111-2222-3333-4444'
    $ok -and ($entra -contains 'ESCOPO') }
Test-Caso -Id 'W3.12' -Tipo Regressao 'Cancelamento pelo operador => Desconhecido [AD_CANCELADO]; data ilegível => [AD_DATA_INVALIDA]' {
    if (-not $Script:TemRc6) { return $false }
    $c = Get-AvTeste -Cancelado $true -Leituras (@(New-LeiturasTeste | Select-Object -First 1) + @($DCS | Select-Object -Skip 1 | ForEach-Object { New-LeituraTeste -Dc $_ -LastLogon $null -Sucesso $false -Erro 'não consultado: cancelado pelo operador' }))
    $d = Get-AvTeste -Leituras (@(New-LeiturasTeste | Select-Object -First 2) + @(New-LeituraTeste $DCS[2] 'abc'))
    ($c.Codigo -eq 'AD_CANCELADO') -and ($d.Codigo -eq 'AD_DATA_INVALIDA') }
Test-Caso -Id 'W3.13' -Tipo Positivo 'Linha de base: identidade exata, 3/3 DCs, carimbos anteriores ao limite => InativoConfirmado, cobertura completa' {
    if (-not $Script:TemRc6) { return $false }
    $a = Get-AvTeste
    ($a.Estado -eq 'InativoConfirmado') -and $a.Completo -and (@($a.DcsRespondentes).Count -eq 3) -and ($a.Habilitada -eq $true) }
Test-Caso -Id 'W3.14' -Tipo Regressao 'Status agregado da consulta AD: não consultada, completa, parcial, indisponível e falha (nunca inferido)' {
    if (-not $Script:TemRc6) { return $false }
    $ok = Get-AvTeste; $inc = Get-AvTeste -Leituras (@(New-LeiturasTeste | Select-Object -First 2)); $ind = Get-AvTeste -ErroAd 'x'
    $fal = Get-AvTeste -Busca (New-BuscaTeste -Sucesso $false -Erro 'LDAP' -Objetos @())
    ((Get-StatusConsultaAD -Avaliacoes @()) -eq 'NaoConsultada') -and ((Get-StatusConsultaAD -Avaliacoes @($ok, $ok)) -eq 'Completa') -and
    ((Get-StatusConsultaAD -Avaliacoes @($ok, $inc)) -eq 'Parcial') -and ((Get-StatusConsultaAD -Avaliacoes @($ind)) -eq 'Indisponivel') -and
    ((Get-StatusConsultaAD -Avaliacoes @($fal)) -eq 'Falha') -and ((Get-StatusConsultaAD -Avaliacoes @($ok, $fal)) -eq 'Parcial') }
}

# =============================================================================
if (Test-Grupo 'W4') {
Write-Host ''; Write-Host '=== W4 — ORQUESTRAÇÃO DA CONSULTA AD ===' -ForegroundColor Cyan

Test-Caso -Id 'W4.1' -Tipo Regressao 'Topologia descoberta UMA vez por rodada (cache por domínio do SID, com origem e idade); sem cache => nova descoberta' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-EvidenciaTemporalTeste -Utc $T0; Set-MocksAdaptador
    $cache = @{}
    $a = Get-EvidenciaAtividadeAD -Sid $SID_A -LimiteUtc $LIM -AgoraUtc $T0 -CacheTopologia $cache
    $b = Get-EvidenciaAtividadeAD -Sid $SID_B -LimiteUtc $LIM -AgoraUtc $T0 -CacheTopologia $cache
    $n1 = Get-Chamadas 'AD:Topologia:*'
    $c = Get-EvidenciaAtividadeAD -Sid $SID_A -LimiteUtc $LIM -AgoraUtc $T0
    ($n1 -eq 1) -and ((Get-Chamadas 'AD:Topologia:*') -eq 2) -and ($a.OrigemTopologia -eq 'descoberta') -and ($b.OrigemTopologia -eq 'cache da rodada') -and ($null -ne $b.IdadeTopologiaSeg) -and
    ($c.OrigemTopologia -eq 'descoberta') -and ($a.Avaliacao.Estado -eq 'InativoConfirmado') -and ((Get-Chamadas 'AD:LastLogon:*') -eq 9) }
Test-Caso -Id 'W4.2' -Tipo Regressao 'Busca do objeto: PDC primeiro; se falhar, UM outro DC (sem repetição ilimitada)' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-EvidenciaTemporalTeste -Utc $T0; Set-MocksAdaptador; $Script:ObjetoFalhaEm = 'dc1.empresa.exemplo'
    $e = Get-EvidenciaAtividadeAD -Sid $SID_A -LimiteUtc $LIM -AgoraUtc $T0
    $Script:ObjetoFalhaEm = $null
    ((Get-Chamadas 'AD:Objeto:dc1.empresa.exemplo') -eq 1) -and ((Get-Chamadas 'AD:Objeto:*') -eq 2) -and ($e.Busca.Sucesso -eq $true) }
Test-Caso -Id 'W4.3' -Tipo Regressao 'MaxControladoresConsultaAD menor que o nº de DCs => DCs além do limite não consultados => cobertura incompleta' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-EvidenciaTemporalTeste -Utc $T0; Set-MocksAdaptador; $Script:Config.MaxControladoresConsultaAD = 2
    $e = Get-EvidenciaAtividadeAD -Sid $SID_A -LimiteUtc $LIM -AgoraUtc $T0
    ((Get-Chamadas 'AD:LastLogon:*') -eq 2) -and ($e.Avaliacao.Codigo -eq 'AD_COBERTURA_INCOMPLETA') }
Test-Caso -Id 'W4.4' -Tipo Regressao 'Tempo-limite num DC => incompleta; cancelamento (ESC) => nenhum DC depois dele é consultado' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Set-EvidenciaTemporalTeste -Utc $T0
    $m = @{}; foreach ($d in $DCS) { $m[$d] = (ConvertTo-FT $LIM.AddDays(-30)) }; $m[$DCS[1]] = 'FALHA'
    Set-MocksAdaptador -LL $m
    $t = Get-EvidenciaAtividadeAD -Sid $SID_A -LimiteUtc $LIM -AgoraUtc $T0
    Clear-Chamadas; Set-MocksAdaptador -Cancelar $true
    $c = Get-EvidenciaAtividadeAD -Sid $SID_A -LimiteUtc $LIM -AgoraUtc $T0
    ($t.Avaliacao.Codigo -eq 'AD_COBERTURA_INCOMPLETA') -and ((Get-Chamadas 'AD:LastLogon:*') -eq 0) -and $c.Cancelado -and ($c.Avaliacao.Codigo -eq 'AD_CANCELADO') }
Test-Caso -Id 'W4.5' -Tipo Positivo 'Tempo-limite REAL do runspace: bloco que dorme 20 s volta em poucos segundos como não concluído; bloco rápido devolve o resultado' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Use-Original 'Invoke-ComTempoLimite'
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $lento = Invoke-ComTempoLimite -Bloco { Start-Sleep -Seconds 20; 'tarde' } -TimeoutSeg 1
    $seg = $sw.Elapsed.TotalSeconds
    $rapido = Invoke-ComTempoLimite -Bloco { param($a, $b) $a + $b } -Argumentos @(2, 3) -TimeoutSeg 10
    (-not $lento.Concluido) -and ($lento.Erro -match 'tempo limite') -and ($seg -lt 8) -and $rapido.Concluido -and (@($rapido.Resultado)[0] -eq 5) }
Test-Caso -Id 'W4.6' -Tipo Positivo 'Adaptador LDAP do próprio .NET carrega nas duas edições sem instalar nada (sem consulta de rede)' {
    if (-not $Script:TemRc6) { return $false }
    Reset-Cenario; Use-Original 'Initialize-AdaptadorLDAP'
    $r = Initialize-AdaptadorLDAP
    $r.Disponivel -eq $true }
Test-Caso -Id 'W4.7' -Tipo Contrato 'Parser: o adaptador só LÊ (nenhuma escrita LDAP, Remove-AD*/Disable-AD*/Set-AD*), usa assinatura+selagem e não desativa validação' {
    if (-not $Script:TemRc6) { return $false }
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $tk = $null; $er = $null; $ast = (Get-AstCodigo -Caminho $ScriptPath)
    $txt = @(foreach ($n in 'Get-TopologiaDominioAD', 'Read-ObjetoADPorSid', 'Read-LastLogonDC', 'Get-EvidenciaAtividadeAD', 'Invoke-PoliticaInativos9MesesAD') {
        $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true); if ($f) { $f.Extent.Text } else { '<ausente>' } }) -join "`n"
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $todo = (Get-TextoCodigo -Caminho $ScriptPath)
    ($txt -notmatch '<ausente>') -and ($txt -notmatch 'ModifyRequest|AddRequest|DeleteRequest|ModifyDNRequest|CommitChanges|DeleteTree|\.Delete\(') -and
    ($todo -notmatch '(?m)^[^#]*\b(Remove-ADUser|Disable-ADAccount|Set-ADUser|Remove-ADObject|Set-ADAccountControl)\b') -and
    ($txt -match 'Signing = \$true') -and ($txt -match 'Sealing = \$true') -and ($txt -notmatch 'VerifyServerCertificate') }
}

# =============================================================================
if (Test-Grupo 'W5') {
Write-Host ''; Write-Host '=== W5 — POLÍTICA INTEGRADA COM ESPIÕES DE MUTAÇÃO ===' -ForegroundColor Cyan
function New-PerfilDisco {
    param([string]$Pasta, [string]$Sid, [datetime]$Uso, [bool]$Loaded = $false)
    $dir = Join-Path $Script:RaizPerfis $Pasta
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $nt = Join-Path $dir 'NTUSER.DAT'
    [IO.File]::WriteAllText($nt, 'perfil fictício')
    [IO.File]::SetLastWriteTimeUtc($nt, $Uso); [IO.Directory]::SetLastWriteTimeUtc($dir, $Uso)
    return [pscustomobject]@{ SID = $Sid; LocalPath = $dir; Special = $false; Loaded = $Loaded; LastUseTime = $Uso }
}
function Set-CenarioPolitica {
    param([object[]]$Perfis, [string]$Modo = 'Corporativo', [object[]]$Sessoes = @(), [object[]]$Processos = @(), [bool]$RelogioOk = $true, $Admins = (New-AdminsOk), $Deps = $null)
    $Script:Estado.ModoEfetivo = $Modo
    $Script:PerfisCim = New-Object System.Collections.ArrayList; foreach ($p in @($Perfis)) { [void]$Script:PerfisCim.Add($p) }
    $Script:SessoesCen = @($Sessoes); $Script:ProcessosCen = @($Processos); $Script:RelogioOk = $RelogioOk; $Script:AdminsCen = $Admins
    $Script:DepsCen = if ($Deps) { $Deps } else { New-DepsCompletas }
    $Script:HookBackup = $null; $Script:HookLeitura = $null; $Script:ObjetoFalhaEm = $null
    Set-RotaCim 'Win32_UserProfile' { param($f) if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]; @($Script:PerfisCim | Where-Object { $_.SID -eq $s }) } else { @($Script:PerfisCim) } }
    Set-RotaCim 'Win32_UserAccount' { param($f) @() }
    Set-Mock 'Get-CimInstance' $Script:MockCim
    Set-Mock 'Test-Administrator' { $true }; $Script:Ambiente.Administrador = $true
    Set-Mock 'Get-SidsAdministradores' { $Script:AdminsCen }
    Set-Mock 'Get-ContasLocaisMap' { $Script:ContasLocaisCompleto = $true; @{} }
    Set-Mock 'Get-MachineSid' { 'S-1-5-21-1-1-1' }
    Set-Mock 'Get-DependenciasDeContas' { $Script:DepsCen }
    Set-Mock 'Update-SessoesAmbiente' { $Script:Ambiente.Sessoes = @($Script:SessoesCen); $Script:Ambiente.SessoesCompleto = $true; [pscustomobject]@{ Sessoes = @($Script:SessoesCen); Completo = $true; Falhas = @() } }
    Set-Mock 'Test-ReferenciaTemporal' { param($Perfis) Add-Chamada 'Relogio'
        if ($Script:RelogioOk) { Set-EvidenciaTemporalTeste -Utc $Script:T0; $Script:RelogioFixoUtc = $Script:T0; return $true }
        $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.ReferenciaTemporalValidaAteSeg = $null; $Script:Estado.MotivoReferenciaTemporal = '[SEM_PROVA] teste'; return $false }
    Set-Mock 'Assert-CaminhoPerfil' { param($Caminho, $SidEsperado) Add-Chamada 'AssertCaminho'; $true }
    Set-Mock 'Get-ProcessosPorSid' { param($Sid) [pscustomobject]@{ Confiavel = $true; Processos = @($Script:ProcessosCen); Erro = $null } }
    Set-Mock 'Backup-UserProfile' { param($Usuario) Add-Chamada "Backup:$($Usuario.Nome)"; if ($Script:HookBackup) { & $Script:HookBackup }
        if (-not $Script:Estado.Simulacao -and $Script:Config.CriarBackupPerfil) { $Script:Stats.BackupsCriados++ }; $true }
    # ESPIÕES de mutação: qualquer chamada é registrada como MUT:*
    Set-Mock 'Remove-CimInstance' { [CmdletBinding()] param($InputObject) Add-Chamada "MUT:Remove-CimInstance:$($InputObject.SID)"
        $alvo = @($Script:PerfisCim | Where-Object { $_.SID -eq $InputObject.SID })
        foreach ($x in $alvo) { [void]$Script:PerfisCim.Remove($x); if (Microsoft.PowerShell.Management\Test-Path -LiteralPath $x.LocalPath) { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $x.LocalPath -Recurse -Force } } }
    Set-Mock 'Remove-LocalUser' { [CmdletBinding()] param($SID, $Name) Add-Chamada 'MUT:Remove-LocalUser' }
    Set-Mock 'Stop-Process' { [CmdletBinding()] param($Id, [switch]$Force) Add-Chamada 'MUT:Stop-Process' }
    Set-Mock 'Invoke-NativeCommand' { param($Arquivo, $Argumentos) Add-Chamada "MUT:Nativo:$Arquivo"; [pscustomobject]@{ Codigo = 0; Saida = ''; Linhas = @(); Sucesso = $true; ErroInicializacao = $null } }
    Set-Mock 'Remove-UserProfileFallbackSafely' { param($CaminhoPerfil, $SidEsperado, [switch]$VinculoPreValidado, $Tipo) Add-Chamada 'MUT:Fallback'; [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0; Completo = $false } }
    Set-Mock 'Test-Path' { param([string]$LiteralPath, [string]$Path) $c = if ($LiteralPath) { $LiteralPath } else { $Path }
        if ($c -match '^(?i)(HK|Registry)') { return $false }; Microsoft.PowerShell.Management\Test-Path -LiteralPath $c }
    Set-Mock 'Get-PosCondicaoPerfil' { param($Sid, $Caminho)
        $pa = (@($Script:PerfisCim | Where-Object { $_.SID -eq $Sid }).Count -eq 0); $da = -not (Microsoft.PowerShell.Management\Test-Path -LiteralPath $Caminho)
        [pscustomobject]@{ PerfilAusente = $pa; PastaAusente = $da; ChaveAusente = $true; Completa = ($pa -and $da) } }
    Set-MocksAdaptador
}
function Write-DiagPolitica { <# diagnóstico impresso só quando o caso falha #>
    $r = $Script:Estado.PoliticaInativosAD
    Write-Host ("      modo={0} status={1} contadores={2}" -f $r.Modo, $Script:Modulos[$Script:NomeModuloInativosAD], ($r.Contadores | ConvertTo-Json -Compress)) -ForegroundColor Yellow
    foreach ($a in @($r.Alvos)) { Write-Host ("      alvo {0}: {1} | ação {2} | backup {3} | {4}" -f $a.Nome, $a.Estado, $a.Acao, $a.Backup, (@($a.Motivos) -join ' / ')) -ForegroundColor Yellow }
    Write-Host ("      chamadas: {0}" -f (($Script:Chamadas | Group-Object | ForEach-Object { '{0}x{1}' -f $_.Name, $_.Count }) -join '; ')) -ForegroundColor Yellow
    foreach ($x in @($Script:Log | Where-Object { $_ -match 'ABORTADO|ERRO|BLOQUEADO' } | Select-Object -First 6)) { Write-Host "      log: $x" -ForegroundColor Yellow } }
function Test-ComDiag { param([bool]$Ok) if (-not $Ok) { Write-DiagPolitica }; return $Ok }
function Get-Mutacoes { return (Get-Chamadas 'MUT:*') }
function Get-AlvoRel { param([string]$Sid) @(@($Script:Estado.PoliticaInativosAD.Alvos) | Where-Object { $_.SID -eq $Sid }) | Select-Object -First 1 }
function New-TresPerfis { @((New-PerfilDisco -Pasta 'maria.EMPRESA' -Sid $SID_A -Uso $LIM.AddDays(-60)),
                            # 7.5 — joao (uso local recente) seria candidato da AD >9 meses, que ficou
                            # INDEPENDENTE do uso local; aqui ele fica CARREGADO para manter um único
                            # alvo nos casos de integração (a independência tem casos próprios: W2.3, Revisao750)
                            (New-PerfilDisco -Pasta 'joao.EMPRESA' -Sid $SID_B -Uso $T0.AddDays(-3) -Loaded $true),
                            (New-PerfilDisco -Pasta 'ana' -Sid $SID_LOCAL -Uso $LIM.AddDays(-400))) }

$Script:W5Ok = $Script:TemRc6
function Invoke-PoliticaW {
    <# Executa a política DENTRO do caso (violações da sandbox ficam atribuídas a ele); devolve o erro inesperado ou $null. #>
    param([string]$Origem = 'Corporativo', [switch]$SomenteLevantamento)
    try { & { Invoke-PoliticaInativos9MesesAD -Origem $Origem -SomenteLevantamento:$SomenteLevantamento } *> $null; return $null }
    catch { Write-Host ("      exceção: {0}" -f $_.Exception.Message) -ForegroundColor Yellow; return $_.Exception.Message } }
Test-Caso -Id 'W5.1' -Tipo Regressao 'Menu com remoção desligada: só AVALIA; AD consultado só para o candidato local; zero mutações; contadores distintos (7.3.4+: sem chave a remoção não é desligada — sem operador presente a confirmação é recusada; zero mutações)' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario; Set-CenarioPolitica -Perfis (New-TresPerfis) -Modo 'Interativo'
    if (Invoke-PoliticaW -Origem 'Menu') { return $false }
    $r = $Script:Estado.PoliticaInativosAD; $a = Get-AlvoRel $SID_A; $b = Get-AlvoRel $SID_B; $c = Get-AlvoRel $SID_LOCAL
    # 7.3.4 — sem travas o candidato é AUTORIZADO e a opção entra em modo de remoção; o menu sem operador recusa a confirmação
    $modoEsp = if ($Script:Desde734) { 'Remocao' } else { 'Avaliacao' }; $estA = if ($Script:Desde734) { 'Autorizado' } else { 'NaoAutorizado' }
    $autEsp = if ($Script:Desde734) { 1 } else { 0 }; $stEsp = if ($Script:Desde734) { 'BLOQUEADO' } else { 'CONCLUÍDO' }
    Test-ComDiag (((Get-Mutacoes) -eq 0) -and ((Get-Chamadas 'Backup:*') -eq 0) -and ($r.Modo -eq $modoEsp) -and ((Get-Chamadas 'AD:Topologia:*') -eq 1) -and ((Get-Chamadas 'AD:LastLogon:*') -eq 3) -and
    ($a.Estado -eq $estA) -and ($b.Estado -eq 'Bloqueado') -and ($null -eq $b.AD) -and ($c.Estado -eq 'ForaDoEscopo') -and   # 7.5: "Candidato" sem permissão = NaoAutorizado
    ($r.Contadores.Candidatos -eq 1) -and ($r.Contadores.Autorizados -eq $autEsp) -and ($r.Contadores.ForaDoEscopo -eq 1) -and ($r.Contadores.Bloqueados -eq 1) -and
    ($r.StatusConsultaAD -eq 'Completa') -and ("$($Script:Modulos[$Script:NomeModuloInativosAD])" -eq $stEsp)) }
# 7.5 — CONTRATO NOVO: a AD >9 meses NUNCA faz backup (mesmo com CriarBackupPerfil=true,
# legada); por isso há duas revalidações (antes da primeira mutação e final), não três.
Test-Caso -Id 'W5.2' -Tipo Regressao 'Autorizado (Corporativo): remove SÓ o perfil aprovado (Remove-CimInstance 1x), SEM backup (AD >9 meses); nunca conta local, processo ou comando nativo; pós-condição confirmada' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario; Set-TravasAD; Set-CenarioPolitica -Perfis (New-TresPerfis)
    if (Invoke-PoliticaW) { return $false }
    $a = Get-AlvoRel $SID_A
    Test-ComDiag (((Get-Chamadas "MUT:Remove-CimInstance:$SID_A") -eq 1) -and ((Get-Chamadas 'MUT:Remove-CimInstance:*') -eq 1) -and ((Get-Chamadas 'MUT:Remove-LocalUser') -eq 0) -and
    ((Get-Chamadas 'MUT:Stop-Process') -eq 0) -and ((Get-Chamadas 'MUT:Nativo:*') -eq 0) -and ((Get-Chamadas 'Backup:*') -eq 0) -and
    ($a.Acao -eq 'Removido') -and ($a.PosCondicao.Completa -eq $true) -and ($a.Backup -eq 'Nenhum') -and ($a.BackupResultado -eq 'SEM BACKUP') -and ($Script:Estado.PoliticaInativosAD.Contadores.Removidos -eq 1) -and
    ((Get-Chamadas 'AD:Topologia:*') -eq 3)) }   # avaliação + 2 revalidações (primeira e final), todas sem cache
Test-Caso -Id 'W5.3' -Tipo Regressao 'WhatIf (simulação): percorre a decisão e as revalidações, mas ZERO mutações e nenhum backup real' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario; Set-TravasAD; Set-CenarioPolitica -Perfis (New-TresPerfis); $Script:Estado.Simulacao = $true
    if (Invoke-PoliticaW) { return $false }
    $a = Get-AlvoRel $SID_A
    Test-ComDiag (((Get-Mutacoes) -eq 0) -and ($a.Acao -eq 'Simulado') -and ($Script:Stats.BackupsCriados -eq 0) -and ($Script:Estado.PoliticaInativosAD.Contadores.Simulados -eq 1) -and
    ("$($Script:Modulos[$Script:NomeModuloInativosAD])" -eq 'SIMULADO') -and ((Get-Chamadas 'AD:Topologia:*') -ge 2)) }

function Invoke-PoliticaComHook { param([scriptblock]$Hook, [string]$Tipo = 'Leitura')
    Reset-Cenario; Set-TravasAD; Set-CenarioPolitica -Perfis (New-TresPerfis)
    if ($Tipo -eq 'Leitura') { $Script:HookLeitura = $Hook } else { $Script:HookBackup = $Hook }
    $Script:ContLeitura = 0
    try { & { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } *> $null; return $null } catch { return $_.Exception.Message } }
Test-Caso -Id 'W5.4' -Tipo Regressao 'Atividade que SURGE entre o levantamento e a revalidação (logon novo num DC) interrompe o alvo: zero mutações' {
    if (-not $Script:W5Ok) { return $false }
    $e = Invoke-PoliticaComHook -Hook { param($srv, $g) $Script:ContLeitura++; $d = if ($Script:ContLeitura -le 3) { $Script:LIM.AddDays(-30) } else { $Script:T0.AddMinutes(-5) }
        New-LeituraTeste -Dc $srv -LastLogon (ConvertTo-FT $d) -Sid ($g -replace '^g-', '') }
    ($null -eq $e) -and ((Get-Mutacoes) -eq 0) -and ((Get-AlvoRel $SID_A).Acao -eq 'Abortado na revalidação') }
Test-Caso -Id 'W5.5' -Tipo Regressao 'DC que deixa de responder na revalidação interrompe o alvo (ausência de atividade não comprovada)' {
    if (-not $Script:W5Ok) { return $false }
    $e = Invoke-PoliticaComHook -Hook { param($srv, $g) $Script:ContLeitura++
        if ($Script:ContLeitura -gt 3 -and $srv -eq $Script:DCS[2]) { return (New-LeituraTeste -Dc $srv -LastLogon $null -Sucesso $false -Erro 'tempo limite') }
        New-LeituraTeste -Dc $srv -LastLogon (ConvertTo-FT $Script:LIM.AddDays(-30)) -Sid ($g -replace '^g-', '') }
    Test-ComDiag (($null -eq $e) -and ((Get-Mutacoes) -eq 0)) }
# 7.5 — só a Local >180 dias faz backup: o caso da mudança DURANTE o backup passa a usar
# essa regra (domínio com uso local de 200 dias e logon AD recente => Local180).
Test-Caso -Id 'W5.6' -Tipo Regressao 'Mudança DURANTE o backup (logon local registrado) na Local >180 dias: revalidação pós-backup aborta; zero mutações (7.3.4+: Local >180 dias SEM backup — não há janela de backup; remove só o perfil, sem copiar)' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario; Set-TravasAD; $Script:Config.PermitirPoliticaLocal180 = $true
    $p = New-PerfilDisco -Pasta 'maria.EMPRESA' -Sid $SID_A -Uso $T0.AddDays(-200)
    $recente = @{}; foreach ($d in $DCS) { $recente[$d] = (ConvertTo-FT $T0.AddDays(-5)) }
    Set-CenarioPolitica -Perfis @($p); Set-MocksAdaptador -LL $recente
    $Script:PerfilW56 = $p
    $Script:HookBackup = { $Script:PerfilW56.LastUseTime = $Script:T0.AddMinutes(-1); [IO.File]::SetLastWriteTimeUtc((Join-Path $Script:PerfilW56.LocalPath 'NTUSER.DAT'), $Script:T0.AddMinutes(-1)) }
    try { & { Invoke-PoliticasPerfis -Escopo 'Local180' -Acao 'Remover' -Origem 'Corporativo' -ConsultarAD } *> $null } catch { Write-Host "      exceção: $($_.Exception.Message)" -ForegroundColor Yellow }
    if ($Script:Desde734) { Test-ComDiag (((Get-Chamadas 'Backup:*') -eq 0) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_A") -eq 1) -and ((Get-Chamadas 'MUT:Remove-LocalUser') -eq 0) -and ((@($Script:Log) -join "`n") -match 'Regra Local >180 dias: SEM BACKUP')) }
    else { Test-ComDiag (((Get-Chamadas 'Backup:*') -eq 1) -and ((Get-Mutacoes) -eq 0) -and ((@($Script:Log) -join "`n") -match 'ABORTADO')) } }
Test-Caso -Id 'W5.7' -Tipo Regressao 'Evidência temporal vencida na revalidação: aborta [RELOGIO]; zero mutações' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario; Set-TravasAD; Set-CenarioPolitica -Perfis (New-TresPerfis)
    # 7.5 — a AD >9 meses não faz backup: a evidência temporal vence na PRIMEIRA revalidação
    # (2ª consulta de privilégio) e a revalidação FINAL precisa abortar por [RELOGIO].
    $Script:ContPrivW57 = 0
    Set-Mock 'Get-PrivilegioContaAD' { param($Sid, $CacheTopologia) $Script:ContPrivW57++
        if ($Script:ContPrivW57 -eq 2) { $Script:RelogioOk = $false; $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.ReferenciaTemporalValidaAteSeg = $null }
        [pscustomobject]@{ Privilegiada = $false; Codigo = 'AD_SEM_PRIVILEGIO'; Motivo = 'teste' } }
    try { & { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } *> $null } catch { }
    ((Get-Mutacoes) -eq 0) -and ((@($Script:Log) -join "`n") -match 'ABORTADO \[RELOGIO\]') }
Test-Caso -Id 'W5.8' -Tipo Regressao 'Sessão RDP desconectada, perfil carregado, administrador aninhado não expandido e dependência não resolvida: bloqueados ANTES da consulta AD' {
    if (-not $Script:W5Ok) { return $false }
    $ok = $true
    $casos = @(
        @{ Sessoes = @([pscustomobject]@{ Usuario = 'maria'; SID = $SID_A; Sessao = 'rdp-tcp#2'; Estado = 'Disc' }); Codigo = 'SESSAO' },
        @{ Loaded = $true; Codigo = 'CARREGADO' },
        @{ Admins = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $false }; Codigo = 'ADMIN_INDET' },
        @{ Deps = [pscustomobject]@{ PorSid = @{}; Completo = $false; Mapa = @{}; NaoResolvidos = @([pscustomobject]@{ Fonte = 'Tarefas'; Item = 'tarefa X'; Principal = 'maria'; Escopo = 'Qualquer'; Erro = 'x' })
                                      Fontes = (New-DepsCompletas).Fontes }; Codigo = 'DEPENDENCIA_INDET' })
    foreach ($c in $casos) {
        Reset-Cenario; Set-TravasAD
        $p = New-PerfilDisco -Pasta 'maria.EMPRESA' -Sid $SID_A -Uso $LIM.AddDays(-60) -Loaded ([bool]$c.Loaded)
        $args1 = @{ Perfis = @($p) }; if ($c.Sessoes) { $args1.Sessoes = $c.Sessoes }; if ($c.Admins) { $args1.Admins = $c.Admins }; if ($c.Deps) { $args1.Deps = $c.Deps }
        Set-CenarioPolitica @args1
        try { & { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } *> $null } catch { $ok = $false }
        $a = Get-AlvoRel $SID_A
        # 7.5 — proteção só INDETERMINADA (*_INDET) aparece como "Indeterminado"; as comprovadas como "Bloqueado" (ambos: zero mutações)
        $estEsp = if ($c.Codigo -match '_INDET$') { 'Indeterminado' } else { 'Bloqueado' }
        if ((Get-Mutacoes) -ne 0 -or (Get-Chamadas 'AD:LastLogon:*') -ne 0 -or $a.Estado -ne $estEsp -or (@(Get-CodigosMotivo @($a.Motivos)) -notcontains $c.Codigo)) { $ok = $false; Write-Host ("      caso {0}: {1} | {2}" -f $c.Codigo, $a.Estado, ($a.Motivos -join ' / ')) -ForegroundColor Yellow }
    }
    $ok }
Test-Caso -Id 'W5.9' -Tipo Regressao 'Caminho fora da raiz de perfis (reparse/caminho inválido) => [CAMINHO], sem consulta AD e sem mutação' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario; Set-TravasAD
    $fora = Join-Path $Script:H.TmpBase 'fora\maria'; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $fora -Force | Out-Null
    Set-CenarioPolitica -Perfis @([pscustomobject]@{ SID = $SID_A; LocalPath = $fora; Special = $false; Loaded = $false; LastUseTime = $LIM.AddDays(-90) })
    try { & { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } *> $null } catch { }
    ((Get-Mutacoes) -eq 0) -and ((Get-Chamadas 'AD:LastLogon:*') -eq 0) -and (@(Get-CodigosMotivo @((Get-AlvoRel $SID_A).Motivos)) -contains 'CAMINHO') }
Test-Caso -Id 'W5.10' -Tipo Regressao 'Bypass: executor chamado DIRETAMENTE com a política AD e a chave desligada (estado global "Manual") => aborta; tipo Local => [ESCOPO]; zero mutações (7.3.4+: sem chave o domínio segue a revalidação completa da regra AD; tipo Local continua [ESCOPO] sem mutação)' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario; Set-TravasAD -Nova $false; Set-CenarioPolitica -Perfis (New-TresPerfis); $Script:Estado.PoliticaAtiva = 'Manual'
    $u = [pscustomobject]@{ Nome = 'maria.EMPRESA'; SID = $SID_A; Perfil = (Join-Path $Script:RaizPerfis 'maria.EMPRESA'); Tipo = 'Domínio' }
    $r1 = & { Remove-UserProfileControlled -Usuario $u -Dias 0 -Politica 'Inativos9MesesAD' } 6> $null
    $mutA = Get-Chamadas "MUT:Remove-CimInstance:$SID_A"; $pol1 = $Script:Estado.PoliticaAtiva
    Set-TravasAD
    $ul = [pscustomobject]@{ Nome = 'ana'; SID = $SID_LOCAL; Perfil = (Join-Path $Script:RaizPerfis 'ana'); Tipo = 'Local' }
    $r2 = & { Remove-UserProfileControlled -Usuario $ul -Dias 0 -Politica 'Inativos9MesesAD' } 6> $null
    $escopo = ((@($Script:Log) -join "`n") -match 'ABORTADO \[ESCOPO\]'); $semMutLocal = ((Get-Chamadas "MUT:Remove-CimInstance:$SID_LOCAL") -eq 0) -and ((Get-Chamadas 'MUT:Remove-LocalUser') -eq 0)
    if ($Script:Desde734) { Test-ComDiag (($r1 -eq $true) -and ($mutA -eq 1) -and ($pol1 -eq 'Manual') -and ($r2 -eq $false) -and $semMutLocal -and ($Script:Estado.PoliticaAtiva -eq 'Manual') -and $escopo) }
    else { ($r1 -eq $false) -and ($r2 -eq $false) -and ((Get-Mutacoes) -eq 0) -and ($Script:Estado.PoliticaAtiva -eq 'Manual') -and $escopo } }
Test-Caso -Id 'W5.11' -Tipo Regressao 'Configuração ANTIGA (365 ligada + trava global + domínio) não ativa a política AD: menu só avalia, Corporativo BLOQUEADO, zero mutações (7.3.4+: chaves legadas não mudam nada — menu sem operador recusa a confirmação; Corporativo remove pela tarefa explícita)' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario; $Script:Config.ExcluirInativos365SemBackup = $true; $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirRemoverPerfilDominio = $true
    Set-CenarioPolitica -Perfis (New-TresPerfis) -Modo 'Interativo'
    try { & { Invoke-PoliticaInativos9MesesAD -Origem 'Menu' } *> $null } catch { }
    $m1 = $Script:Estado.PoliticaInativosAD.Modo; $mut1 = Get-Mutacoes
    Reset-Cenario; $Script:Config.ExcluirInativos365SemBackup = $true; $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirRemoverPerfilDominio = $true
    Set-CenarioPolitica -Perfis (New-TresPerfis)
    try { & { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } *> $null } catch { }
    if ($Script:Desde734) { Test-ComDiag (($m1 -eq 'Remocao') -and ($mut1 -eq 0) -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_A") -eq 1) -and ((Get-Chamadas 'MUT:Remove-CimInstance:*') -eq 1) -and ("$($Script:Modulos[$Script:NomeModuloInativosAD])" -ne 'BLOQUEADO')) }
    else { ($m1 -eq 'Avaliacao') -and ($mut1 -eq 0) -and ((Get-Mutacoes) -eq 0) -and ("$($Script:Modulos[$Script:NomeModuloInativosAD])" -eq 'BLOQUEADO') } }
# 7.5 — CONTRATO NOVO: a AD >9 meses NUNCA faz backup e não depende de chave de backup;
# PerfisInativosADSemBackup=false (legada, pedia backup) CONFLITA e bloqueia [MIGRACAO].
Test-Caso -Id 'W5.12' -Tipo Regressao 'Backup da AD >9 meses: nunca feito (sem depender de CriarBackupPerfil); PerfisInativosADSemBackup=false legado => [MIGRACAO] bloqueia; rotulado SEM BACKUP (7.3.4+: a chave legada não bloqueia — remove sem backup)' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario; Set-TravasAD -Backup $false; $Script:Config.PerfisInativosADSemBackup = $false; Set-CenarioPolitica -Perfis (New-TresPerfis)
    try { & { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } *> $null } catch { }
    $bloq = if ($Script:Desde734) { ("$($Script:Modulos[$Script:NomeModuloInativosAD])" -ne 'BLOQUEADO') -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_A") -eq 1) -and ((Get-Chamadas 'Backup:*') -eq 0) -and ((@($Script:Log) -join "`n") -notmatch 'MIGRACAO') }
            else { ("$($Script:Modulos[$Script:NomeModuloInativosAD])" -eq 'BLOQUEADO') -and ((Get-Mutacoes) -eq 0) -and ((@($Script:Log) -join "`n") -match 'MIGRACAO') }
    Reset-Cenario; Set-TravasAD -Backup $true; Set-CenarioPolitica -Perfis (New-TresPerfis)
    try { & { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } *> $null } catch { }
    $a = Get-AlvoRel $SID_A
    $bloq -and ((Get-Chamadas "MUT:Remove-CimInstance:$SID_A") -eq 1) -and ((Get-Chamadas 'Backup:*') -eq 0) -and ($a.BackupResultado -eq 'SEM BACKUP') -and ($Script:Estado.PoliticaInativosAD.Backup -match 'SEM BACKUP') }
Test-Caso -Id 'W5.13' -Tipo Regressao 'Processos do SID: a política NUNCA encerra processos (aborta o alvo)' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario; Set-TravasAD; $Script:Config.ForcarEncerramentoProcessos = $true
    Set-CenarioPolitica -Perfis (New-TresPerfis) -Processos @([pscustomobject]@{ Nome = 'explorer.exe'; ProcessId = 4242 })
    try { & { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } *> $null } catch { }
    ((Get-Mutacoes) -eq 0) -and ((Get-AlvoRel $SID_A).Acao -eq 'Abortado na revalidação') }
Test-Caso -Id 'W5.14' -Tipo Regressao 'Idempotente: segunda execução depois da remoção não encontra o alvo e não muta nada' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario; Set-TravasAD; Set-CenarioPolitica -Perfis (New-TresPerfis)
    try { & { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } *> $null } catch { }
    $m1 = Get-Chamadas 'MUT:Remove-CimInstance:*'
    Clear-Chamadas
    try { & { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } *> $null } catch { }
    ($m1 -eq 1) -and ((Get-Mutacoes) -eq 0) -and ($null -eq (Get-AlvoRel $SID_A)) }
Test-Caso -Id 'W5.15' -Tipo Regressao 'Menu (13), CLI (tarefas) e manutenção completa concordam: 13 chama a política AD; AvaliarInativosAD só avalia; a 365 não é chamada pelo menu' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario
    Set-Mock 'Show-TelaPrincipal' { param([string]$Mensagem) }
    Set-Mock 'Show-ExplicacaoOpcao' { param($Numero) }
    Set-Mock 'Invoke-PoliticaInativos9MesesAD' { param($Origem, [switch]$SomenteLevantamento) Add-Chamada ("P9:{0}:{1}" -f $Origem, [bool]$SomenteLevantamento) }
    Set-Mock 'Invoke-PoliticaInativos365' { param($Origem, [switch]$SomenteLevantamento) Add-Chamada 'P365' }
    # 7.9 — a 13 abre a SELEÇÃO sem backup (a política AD >9 meses continua pelas tarefas de CLI/RMM, conferidas abaixo)
    Set-Mock 'Invoke-SelecaoSemBackup' { param($Origem) Add-Chamada ("SEL:{0}" -f $Origem) }
    $Script:Respostas = New-Object System.Collections.Queue; foreach ($x in '13', '0') { $Script:Respostas.Enqueue($x) }
    Set-Mock 'Read-Host' { param($Prompt) if ($Script:Respostas.Count) { $Script:Respostas.Dequeue() } else { '0' } }
    # 7.6 — opção [ADM] (13) sem elevação agora oferece o UAC e, sem operador, é CANCELADA: o cenário do menu
    # precisa estar elevado para chegar à política (a elevação em si é testada na Revisao760, grupo E)
    $Script:Ambiente | Add-Member -NotePropertyName Administrador -NotePropertyValue $true -Force
    & { Show-MenuTecnico } *> $null
    $menu = ((Get-Chamadas 'SEL:Menu') -eq 1) -and ((Get-Chamadas 'P9:Menu:*') -eq 0) -and ((Get-Chamadas 'P365') -eq 0)   # 7.9 — 13 = seleção; nem AD9Meses nem 365 pelo menu
    $n = Get-TarefasNormalizadas -Entrada @('AvaliarInativosAD', 'RemoverPerfisInativosAD')
    $Tarefas = @('AvaliarInativosAD'); $Script:Estado.ModoEfetivo = 'Corporativo'
    & { Start-CorporateRun } *> $null
    $Tarefas = @('RemoverPerfisInativosAD'); & { Start-CorporateRun } *> $null
    $Tarefas = @()
    $mod = @(Get-ModulosDaTarefa -Tarefa 'RemoverPerfisInativosAD')
    $menu -and (@($n.Erros).Count -eq 0) -and ((Get-Chamadas 'P9:Corporativo:True') -eq 1) -and ((Get-Chamadas 'P9:Corporativo:False') -eq 1) -and ($mod -contains $Script:NomeModuloInativosAD) }
Test-Caso -Id 'W5.16' -Tipo Regressao 'Relatório por alvo: SID, domínio, caminho, limite, último uso local, maior logon AD, DCs, Enabled, decisão, backup, ação e pós-condição; serializa em JSON' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario; Set-TravasAD; Set-CenarioPolitica -Perfis (New-TresPerfis)
    try { & { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } *> $null } catch { }
    $a = Get-AlvoRel $SID_A
    $j = ConvertTo-Json -InputObject $Script:Estado.PoliticaInativosAD -Depth 8 | ConvertFrom-Json
    $ja = @($j.Alvos | Where-Object { $_.SID -eq $SID_A }) | Select-Object -First 1
    $campos = @('SID', 'Caminho', 'Tipo', 'LimiteUtc', 'UltimoUsoLocalUtc', 'Estado', 'Motivos', 'AD', 'Backup', 'Acao', 'PosCondicao')
    (@($campos | Where-Object { @($a.PSObject.Properties.Name) -notcontains $_ }).Count -eq 0) -and ($a.AD.Dominio -eq 'empresa.exemplo') -and ($a.AD.OrigemDominio -eq 'floresta') -and (@($a.AD.DcsRespondentes).Count -eq 3) -and
    ($null -ne $a.AD.MaiorLogonUtc) -and ($a.AD.Habilitada -eq $true) -and ($ja.AD.Estado -eq 'InativoConfirmado') -and ("$($j.Janela)" -match 'NÃO são atômicas') -and
    ($null -ne $j.Contadores.Removidos) -and ($null -ne $j.Contadores.Desconhecidos) }
Test-Caso -Id 'W5.17' -Tipo Regressao 'AD inacessível para o candidato: Desconhecido (nunca "inativo"), status da consulta Indisponível, zero mutações' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario; Set-TravasAD; Set-CenarioPolitica -Perfis (New-TresPerfis)
    $Script:TopoCen = New-TopoTeste -Encontrado $false -Erros @('floresta atual: o servidor não está operacional')
    try { & { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } *> $null } catch { }
    $a = Get-AlvoRel $SID_A
    # 7.5 — AD indisponível NUNCA vira AD >9 meses; com prova local própria (uso há mais de 180 dias) a regra
    # efetiva passa a ser a Local >180 dias, fora do escopo deste atalho (matriz de aceite: "falha AD, local 181").
    Test-ComDiag (((Get-Mutacoes) -eq 0) -and ($a.Regra -ne 'AD9Meses') -and ($a.Estado -in @('Indeterminado', 'ForaDoEscopo')) -and ($a.AD.Estado -eq 'Falha') -and ($Script:Estado.PoliticaInativosAD.StatusConsultaAD -eq 'Indisponivel')) }
Test-Caso -Id 'W5.18' -Tipo Regressao 'Relógio sem prova na avaliação: nenhum limite calculado, nenhuma consulta AD, nenhum candidato' {
    if (-not $Script:W5Ok) { return $false }
    Reset-Cenario; Set-TravasAD; Set-CenarioPolitica -Perfis (New-TresPerfis) -RelogioOk $false
    try { & { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } *> $null } catch { }
    ((Get-Mutacoes) -eq 0) -and ((Get-Chamadas 'AD:*') -eq 0) -and ($null -eq $Script:Estado.PoliticaInativosAD.LimiteUtc) -and ($Script:Estado.PoliticaInativosAD.Contadores.Candidatos -eq 0) }
Test-Caso -Id 'W5.19' -Tipo Regressao 'Pasta do perfil é JUNCTION para fora da raiz de perfis: a verificação REAL de cadeia de reparse aborta antes da remoção; zero mutações' {
    # A junction nasce com carimbo "agora" (e o carimbo da pasta é fonte auxiliar
    # do uso local): com a referência fixa do teste ela seria "uso futuro" e
    # pararia antes. Aqui a referência FICTÍCIA fica 10 meses à frente para o alvo
    # chegar ao executor e exercitar Assert-NoUnsafeReparsePointChain de verdade.
    if (-not $Script:W5Ok) { return $false }
    $t0Orig = $Script:T0; $limOrig = $Script:LIM; $link = Join-Path $Script:RaizPerfis 'maria.EMPRESA'
    try {
        $Script:T0 = [datetime]::SpecifyKind([DateTime]::UtcNow.Date.AddMonths(10), [DateTimeKind]::Utc); $Script:LIM = $Script:T0.AddMonths(-9)
        Reset-Cenario; Set-TravasAD
        $externo = Join-Path $Script:H.TmpBase 'externo\maria'; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $externo -Force | Out-Null
        $nt = Join-Path $externo 'NTUSER.DAT'; [IO.File]::WriteAllText($nt, 'fictício'); [IO.File]::SetLastWriteTimeUtc($nt, $Script:LIM.AddMonths(-3)); [IO.Directory]::SetLastWriteTimeUtc($externo, $Script:LIM.AddMonths(-3))
        if (Microsoft.PowerShell.Management\Test-Path -LiteralPath $link) { [IO.Directory]::Delete($link, $true) }
        if (-not (New-JunctionSandbox -Link $link -Destino $externo)) { Write-Host '      junction não criada neste ambiente' -ForegroundColor Yellow; return $false }
        Set-CenarioPolitica -Perfis @([pscustomobject]@{ SID = $SID_A; LocalPath = $link; Special = $false; Loaded = $false; LastUseTime = $Script:LIM.AddMonths(-3) })
        $e = Invoke-PoliticaW
        $a = Get-AlvoRel $SID_A
        Test-ComDiag (($null -eq $e) -and ((Get-Mutacoes) -eq 0) -and ($a.Estado -eq 'Autorizado') -and ($a.Acao -match '^Falha') -and
                      ((@($Script:Log) -join "`n") -match 'cadeia de caminho do perfil deixou de ser segura') -and (Microsoft.PowerShell.Management\Test-Path -LiteralPath $nt))
    } finally {
        $Script:T0 = $t0Orig; $Script:LIM = $limOrig
        if (Microsoft.PowerShell.Management\Test-Path -LiteralPath $link) { [IO.Directory]::Delete($link) }
    } }
}

# =============================================================================
if (Test-Grupo 'W6') {
Write-Host ''; Write-Host '=== W6 — TELA: CONTEXTO DA IDENTIDADE E NAVEGAÇÃO ===' -ForegroundColor Cyan
$Script:FxW = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxW[$f.Nome] = $f }
function Get-TelaW { param([string]$Nome, [int]$L, [int]$A)
    Set-EstadoFixtura -Fixtura $Script:FxW[$Nome]
    $menu = Get-ModeloMenuTecnico -Administrador ([bool]$Script:Ambiente.Administrador) -PermitirUEFI ([bool]$Script:Config.PermitirAtualizacaoCertificadosUEFI) -Simulacao ([bool]$Script:Estado.Simulacao) `
                                  -Autorizacao365 (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos365') -AutorizacaoManual (Get-DecisaoAutorizacaoExclusao -Politica 'Manual') `
                                  -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio')
    Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu -Largura $L -Altura $A }
# 7.7 — a tela é verificada pelos OBJETOS (segmentos {T, C}, campos rótulo -> palavras do valor): Tests\TelaObjetos.ps1
. (Join-Path $raizTestes 'TelaObjetos.ps1')
$Script:W6Ok = $Script:TemRc6 -and (Test-FuncaoExiste 'Get-ModeloContextoIdentidade') -and $Script:FxW.ContainsKey('AdIndisponivel')

Test-Caso -Id 'W6.1' -Tipo Regressao 'Contexto a 120 colunas: sessão, domínio/autoridade, computador no AD (DNS coletado) e consulta AD, em linhas distintas da identidade' {
    # 7.7 — sobre os OBJETOS: cada CAMPO (segmento rótulo -> palavras do valor)
    # 7.8 — rótulos da proposta HTML: "Domínio da máquina:" (valor = domínio DNS); 7.10 (F6): a autoridade é "Autoridade da sessão:" e "Conta da sessão:" a identidade completa
    if (-not $Script:W6Ok) { return $false }
    Reset-Cenario
    $t = Get-TelaW 'ExecucaoOutraConta' 120 40
    (Test-CampoTela $t.Linhas 'Conta da sessão:' 'EMPRESA\maria') -and (Test-CampoTela $t.Linhas 'Conta de execução:' 'EMPRESA\suporte.admin') -and (Test-CampoTela $t.Linhas 'Autoridade da sessão:' 'EMPRESA') -and
    (Test-CampoTela $t.Linhas 'Domínio da máquina:' 'empresa.exemplo') -and (Test-CampoTela $t.Linhas 'Consulta AD:' 'não feita') }
Test-Caso -Id 'W6.2' -Tipo Regressao 'Conta LOCAL em máquina do AD: autoridade local explícita; consulta AD completa não altera a identidade' {
    # 7.7 — sobre os OBJETOS: campos da identidade e do contexto
    if (-not $Script:W6Ok) { return $false }
    Reset-Cenario
    $t = Get-TelaW 'ContaLocalEmMaquinaAD' 120 40
    # 7.8 — "Domínio da máquina: empresa.exemplo" (sem o prefixo "AD ", o rótulo já diz)
    (@(Find-SegmentoTela -Linhas $t.Linhas -Texto 'PC-EXEMPLO (conta local)').Count -ge 1) -and (Test-CampoTela $t.Linhas 'Domínio da máquina:' 'empresa.exemplo') -and
    (Test-CampoTela $t.Linhas 'Consulta AD:' 'completa') -and (Test-CampoTela $t.Linhas 'Conta (sessão e execução):' 'PC-EXEMPLO\tecnico') }
Test-Caso -Id 'W6.3' -Tipo Regressao 'AD offline (logon em cache): identidade continua válida e a consulta AD aparece separada como indisponível' {
    # 7.7 — sobre os OBJETOS: campos e o segmento "perfis preservados"
    if (-not $Script:W6Ok) { return $false }
    Reset-Cenario
    $t = Get-TelaW 'AdIndisponivel' 120 40
    (Test-CampoTela $t.Linhas 'Conta (sessão e execução):' 'EMPRESA\maria') -and (Test-CampoTela $t.Linhas 'Consulta AD:' 'indisponível') -and (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao 'perfis preservados').Count -ge 1) }
Test-Caso -Id 'W6.4' -Tipo Regressao 'SYSTEM na sessão 0: "sem sessão interativa"; nenhum usuário de outra sessão; execução NT AUTHORITY\SYSTEM' {
    # 7.7 — sobre os OBJETOS: campos e ausência do segmento "Conta da sessão" (7.10, F6: antes "Usuário da sessão")
    if (-not $Script:W6Ok) { return $false }
    Reset-Cenario
    $t = Get-TelaW 'SessaoSistema' 120 40
    (Test-CampoTela $t.Linhas 'Sessão interativa:' 'não disponível') -and (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao 'sem sessão interativa').Count -ge 1) -and
    (Test-CampoTela $t.Linhas 'Conta de execução:' 'NT AUTHORITY\SYSTEM') -and (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao 'Conta da sessão').Count -eq 0) }
Test-Caso -Id 'W6.5' -Tipo Regressao 'Domínio da conta diferente do da máquina: PARCEIRO (sessão) x AD empresa.exemplo (máquina); consulta parcial marcada' {
    # 7.7 — sobre os OBJETOS: campo da autoridade e segmentos da máquina e da consulta
    if (-not $Script:W6Ok) { return $false }
    Reset-Cenario
    $t = Get-TelaW 'DominioDiferente' 120 40
    # 7.8 — rótulos da proposta HTML; 7.10 (F6): "Autoridade da sessão:" / "Domínio da máquina:"
    (Test-CampoTela $t.Linhas 'Autoridade da sessão:' 'PARCEIRO') -and (Test-CampoTela $t.Linhas 'Domínio da máquina:' 'empresa.exemplo') -and (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao 'PARCIAL').Count -ge 1) }
Test-Caso -Id 'W6.6' -Tipo Regressao 'Nunca inventa FQDN: máquina no AD sem DNS coletado => "(DNS não informado)"; ingresso não verificado => dito assim' {
    if (-not $Script:W6Ok) { return $false }
    $id = New-FixturaIdentidade -Dominio 'EMPRESA' -Usuario 'maria' -ContaExecucao 'EMPRESA\maria'
    $a = @(Get-ModeloContextoIdentidade -Identidade $id -Ambiente ([pscustomobject]@{ Computador = 'PC'; PartOfDomain = $true; DominioDNS = $null; IngressoVerificado = $true }))
    $b = @(Get-ModeloContextoIdentidade -Identidade $id -Ambiente ([pscustomobject]@{ Computador = 'PC'; PartOfDomain = $false; IngressoVerificado = $false }))
    (($a | Where-Object Chave -eq 'Computador').Valor -eq 'AD (DNS não informado)') -and (($b | Where-Object Chave -eq 'Computador').Valor -eq 'ingresso não verificado') -and
    (@($a | Where-Object { $_.Valor -match 'empresa\.' }).Count -eq 0) }
Test-Caso -Id 'W6.7' -Tipo Regressao 'Todos os cenários x 80x25 / 100x30 / 120x40: sem passar da largura, opções 0–14, identidade presente; o que não cabe é paginado' {
    # 7.7 — sobre os OBJETOS: largura por segmento, opções pela estrutura, segmentos da identidade, nº de linhas/páginas
    if (-not $Script:W6Ok) { return $false }
    Reset-Cenario
    $ok = $true
    foreach ($n in $Script:FxW.Keys) { foreach ($d in @(@(80, 25), @(100, 30), @(120, 40))) {
        $t = Get-TelaW $n $d[0] $d[1]; $ls = @($t.Linhas)
        $largOk = (@($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt ($d[0] - 1) }).Count -eq 0)
        $op = @(Get-OpcoesMenuTela -Linhas $t.Linhas)
        $ops = (@(0..14 | Where-Object { $n0 = $_; @($op | Where-Object Numero -eq $n0).Count -ne 1 }).Count -eq 0)
        $idOk = (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao 'Conta da sessão|Conta \(sessão|Sessão interativa').Count -ge 1) -and (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao 'Conta de execução|Conta \(sessão e execução\)').Count -ge 1)
        $cabe = (($ls.Count + 1) -le $d[1]) -or ($t.Excede -and @($t.Paginas).Count -gt 1)
        if (-not ($largOk -and $ops -and $idOk -and $cabe)) { $ok = $false; Write-Host ("      {0} {1}x{2} larg={3} ops={4} id={5} cabe={6}" -f $n, $d[0], $d[1], $largOk, $ops, $idOk, $cabe) -ForegroundColor Yellow } } }
    $ok }
Test-Caso -Id 'W6.8' -Tipo Regressao 'Paginação em janela baixa: cabeçalho/identidade e alertas FIXOS em cada página, toda opção 0–14 em alguma página, cada página cabe' {
    # 7.7 — sobre os OBJETOS: cada PÁGINA é uma lista de linhas (segmentos)
    if (-not $Script:W6Ok) { return $false }
    Reset-Cenario
    $t = Get-TelaW 'ModoSimulacao' 80 14
    $pags = @($t.Paginas)
    $op = @(foreach ($p in $pags) { Get-OpcoesMenuTela -Linhas @($p) })
    $ops = (@(0..14 | Where-Object { $n0 = $_; @($op | Where-Object Numero -eq $n0).Count -lt 1 }).Count -eq 0)
    $semFixos = @($pags | Where-Object { (@(Find-SegmentoTela -Linhas @($_) -Padrao '\[SIMULADO\]').Count -eq 0) -or (@(Find-SegmentoTela -Linhas @($_) -Padrao '^Conta (da sessão|de execução|\(sessão)').Count -eq 0) -or (@(Find-SegmentoTela -Linhas @($_) -Padrao 'Página \d/\d').Count -eq 0) })
    ($pags.Count -ge 2) -and $ops -and ($semFixos.Count -eq 0) -and (@($pags | Where-Object { (@($_).Count + 1) -gt 14 }).Count -eq 0) }
Test-Caso -Id 'W6.9' -Tipo Regressao 'Navegação: "P" avança a página no menu sem despachar opção; números valem em qualquer página' {
    # 7.7 — o dublê de Write-LinhasTela guarda as LINHAS (objetos) de cada desenho
    if (-not $Script:W6Ok) { return $false }
    Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:FxW['TodosConformes']
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 80; Altura = 14 } }
    Set-Mock 'Clear-Host' { }
    $Script:PaginasVistas = New-Object System.Collections.ArrayList
    Set-Mock 'Write-LinhasTela' { param($Linhas) [void]$Script:PaginasVistas.Add(@($Linhas)) }
    Set-Mock 'Start-SystemDiagnostics' { param([switch]$Forcar, $Origem, [switch]$SemResumo) Add-Chamada 'Despacho:7' }
    Set-Mock 'Update-IdentidadeSessao' { Add-Chamada 'Identidade' }
    Set-Mock 'Show-DetalhesDiagnostico' { }
    $Script:Respostas = New-Object System.Collections.Queue; foreach ($x in 'P', '7', '0') { $Script:Respostas.Enqueue($x) }
    Set-Mock 'Read-Host' { param($Prompt) if ($Script:Respostas.Count) { $Script:Respostas.Dequeue() } else { '0' } }
    $Script:Silencioso = $false
    try { & { Show-MenuTecnico } *> $null } finally { $Script:Silencioso = $true }
    $p = @($Script:PaginasVistas | Where-Object { @(Find-SegmentoTela -Linhas $_ -Padrao 'Página').Count -ge 1 })
    ($p.Count -ge 2) -and (@(Find-SegmentoTela -Linhas $p[0] -Padrao 'Página 1/').Count -ge 1) -and (@(Find-SegmentoTela -Linhas $p[1] -Padrao 'Página 2/').Count -ge 1) -and ((Get-Chamadas 'Despacho:7') -eq 1) }
Test-Caso -Id 'W6.10' -Tipo Regressao 'Redesenho não consulta WTS, AD, TPM nem rede (guardas do adaptador AD intactas)' {
    if (-not $Script:W6Ok) { return $false }
    Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:FxW['AdIndisponivel']
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 120; Altura = 40 } }
    $antes = $Script:H.Violacoes.Count
    $Script:Silencioso = $false
    try { & { Show-TelaPrincipal } *> $null } finally { $Script:Silencioso = $true }
    ($Script:H.Violacoes.Count -eq $antes) -and ((Get-Chamadas 'Identidade:*') -eq 0) }
Test-Caso -Id 'W6.11' -Tipo Regressao 'Silencioso: só o menu (sem cabeçalho, identidade nem contexto AD); opção 13 com o rótulo novo' {
    # 7.7 — sobre os OBJETOS: nenhum segmento de cabeçalho/identidade/contexto; opção 13 pela estrutura
    if (-not $Script:W6Ok) { return $false }
    Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:FxW['ExecucaoOutraConta']
    $menu = Get-ModeloMenuTecnico -Administrador $true -PermitirUEFI $false -Simulacao $false -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio')
    $t = Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu -Largura 100 -Altura 40 -SomenteMenu
    (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao 'Usuário|Executando|Autoridade|Consulta AD|Segurança').Count -eq 0) -and (@(Find-SegmentoTela -Linhas $t.Linhas -Padrao 'Políticas de perfis').Count -eq 0) -and
    (@(Get-OpcoesMenuTela -Linhas $t.Linhas | Where-Object { $_.Numero -eq 13 -and $_.Rotulo -cmatch '^Perfis SEM BACKUP' }).Count -eq 1) }   # 7.5: rótulo curto do atalho 13; 7.9 — a 13 é a seleção sem backup
Test-Caso -Id 'W6.12' -Tipo Regressao 'Opção 13 descreve a política NOVA: rótulo, nota de bloqueio com motivos e explicação sobre conta AD preservada; nunca "SEM BACKUP" por padrão' {
    # 7.7 — sobre os OBJETOS: rótulo da opção 13 (estrutura) e a nota "[BLOQUEADO]" seguida de "Só avalia"; a explicação vem do modelo
    # 7.10 (F6) — a nota é "[SÓ AVALIAÇÃO]" + "Avaliação disponível; remoção bloqueada" (ou a forma mínima "Remoção bloqueada"): a opção abre e avalia
    if (-not $Script:W6Ok) { return $false }
    Reset-Cenario
    $t = Get-TelaW 'TodosConformes' 120 40
    $e = @($Script:ExplicacoesMenu['13']) -join ' '
    # 7.5 — a nota da 13 começa por "Só avalia" (o que a opção faz nunca some na forma curta); a explicação diz SEM BACKUP
    # 7.9 — a 13 é a seleção sem backup: mesmo contrato (bloqueada por padrão, "Só avalia" primeiro; explicação com conta PRESERVADA, SEM BACKUP, EXCLUIR e a AD >9 meses agora só por CLI/RMM)
    (@(Get-OpcoesMenuTela -Linhas $t.Linhas | Where-Object { $_.Numero -eq 13 -and $_.Rotulo -ceq 'Perfis SEM BACKUP — seleção' }).Count -eq 1) -and (Test-SegmentosConsecutivos -Linhas $t.Linhas -A '[SÓ AVALIAÇÃO]' -PadraoB '^(Avaliação disponível|Remoção bloqueada)') -and   # o resumo das políticas (com o backup de cada regra) é coberto na Revisao750
    ($e -match 'PRESERVADA') -and ($e -match '9 meses') -and ($e -match 'EXCLUIR <quantidade>') -and ($e -match 'SEM BACKUP') }
Test-Caso -Id 'W6.13' -Tipo Regressao 'Nomes longos e Unicode a 80 colunas: contas inteiras (quebradas, nunca cortadas) e contexto completo nos detalhes' {
    # 7.7 — sobre os OBJETOS: valor de cada campo como lista de palavras (com as linhas de continuação)
    if (-not $Script:W6Ok) { return $false }
    Reset-Cenario
    $t = Get-TelaW 'IdentidadeLonga' 80 40
    Set-EstadoFixtura -Fixtura $Script:FxW['IdentidadeLonga']
    $d = New-Object System.Collections.ArrayList
    Add-LinhasDetalhes -Destino $d -Seguranca $Script:Estado.Seguranca -Painel (Get-ModeloPainelAtual) -Tentativa $null -SolicitacaoUEFI $null -LogCompleto $Script:FixturaLog -Largura 80 `
                       -Identidade $Script:Estado.Identidade -Contexto (Get-ModeloCabecalhoAtual).Contexto -ConsultaAD $null
    (Test-CampoTela $t.Linhas 'Conta da sessão:' 'CONTOSO-CORPORATE-EMEA\maria.conceição.albuquerque.silva') -and (Test-CampoTela $t.Linhas 'Conta de execução:' 'CONTOSO-CORPORATE-EMEA\suporte.nível3.estações.regionais') -and
    (Test-CampoTela $d 'Autoridade da sessão' 'CONTOSO-CORPORATE-EMEA') -and (Test-CampoTela $d 'Domínio da máquina' 'corp.contoso-corporate-emea.exemplo') }   # 7.8 — rótulos da proposta HTML# rc7: notas inteiras em amarelo (proposta visual) — o texto equivalente é o marcador
# "[...]" da MESMA linha ou da linha anterior (nota quebrada); ciano só nos títulos e
# na ação de consulta (7), como pede o QA da rc5.
Test-Caso -Id 'W6.14' -Tipo Regressao 'Cor nunca é a única informação: amarelo/vermelho sempre com marcador ou texto equivalente; ciano só em títulos e na ação de consulta (7)' {
    if (-not $Script:W6Ok) { return $false }
    Reset-Cenario
    $ok = $true
    # 7.5 — títulos novos: "Manutenção Windows 7.5" e "Políticas de perfis"
    # 7.8 — título "Segurança do dispositivo" (proposta HTML)
    # 7.3.1 — estilo do painel de referência: moldura "=", faixa "MANUTENÇÃO WINDOWS  |  PAINEL ..." e títulos de seção "--- TÍTULO ---" (só títulos)
    $ciano = '^(Manutenção Windows( Unificada)?( \d+\.\d+)?( v\S+)?|Segurança( do sistema| do dispositivo)?|Políticas( de perfis)?|Manutenção e diagnóstico|Configuração e operações avançadas|\s?7|Atualizar diagnóstico / detalhes|Diagnóstico e detalhes|=+|MANUTENÇÃO WINDOWS  \|  PAINEL (TÉCNICO|DOMÉSTICO)|--- [^-].* ---)$'
    foreach ($n in 'AdIndisponivel', 'DominioDiferente', 'ContaLocalEmMaquinaAD', 'AcessoNegado', 'ModoSimulacao') { foreach ($d in @(@(120, 40), @(80, 25))) {
        $t = Get-TelaW $n $d[0] $d[1]
        $linhas = @($t.Linhas); $antMarc = $false
        for ($k = 0; $k -lt $linhas.Count; $k++) {
            $segs = @(@($linhas[$k]) | Where-Object { $_ })
            $marc = @($segs | Where-Object { "$($_.T)" -match '\[[^\]]+\]' }).Count -gt 0
            foreach ($s in $segs) {
                if ($s.C -in @('Yellow', 'Red') -and "$($s.T)".Trim() -and -not $marc -and -not $antMarc -and "$($s.T)" -notmatch 'PARCIAL|FALHOU|indisponível|perfis preservados|requer|Janela|Página|SEM|INCOMPLETA|ANTIGA') { $ok = $false; Write-Host ("      cor sem texto equivalente ({0}): '{1}'" -f $n, $s.T) -ForegroundColor Yellow }
                if ($s.C -eq 'Cyan' -and "$($s.T)".Trim() -and "$($s.T)" -notmatch $ciano) { $ok = $false; Write-Host ("      ciano fora de título/consulta ({0}): '{1}'" -f $n, $s.T) -ForegroundColor Yellow }
            }
            $antMarc = $marc -and (@($segs | Where-Object { $_.C -in @('Yellow', 'Red') }).Count -gt 0)
        } } }
    $ok }
Test-Caso -Id 'W6.15' -Tipo Regressao 'Abreviação do menu ("1º motivo (+N)") tem o valor COMPLETO nos detalhes da opção 7, com as chaves de configuração (7.3.4+: sem travas não há chave a mostrar — com a trava destrutiva da execução, o motivo completo [DESTRUTIVO])' {
    # 7.7 — sobre os OBJETOS: campo "Opção 13" dos detalhes (palavras do valor, com as continuações) e segmentos das chaves
    if (-not $Script:W6Ok -or -not (Test-FuncaoExiste 'Get-ModeloMenuAtual')) { return $false }
    Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:FxW['TodosConformes']
    # 7.3.4 — sem travas de configuração a 13 nasce habilitada: o motivo abreviado só existe com a trava destrutiva da execução
    if ($Script:Desde734) { $Script:Estado.DestrutivoBloqueado = $true }
    $menu = Get-ModeloMenuAtual
    $n13 = (@($menu.Grupos | ForEach-Object { $_.Itens }) | Where-Object Numero -eq '13').Nota
    $d = New-Object System.Collections.ArrayList
    Add-LinhasDetalhes -Destino $d -Seguranca $Script:Estado.Seguranca -Painel (Get-ModeloPainelAtual) -Tentativa $null -SolicitacaoUEFI $null -LogCompleto $Script:FixturaLog -Largura 100 `
                       -Identidade $Script:Estado.Identidade -Contexto (Get-ModeloCabecalhoAtual).Contexto -ConsultaAD $null -Menu $menu -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio')
    $Script:Estado.DestrutivoBloqueado = $false
    # 7.5 — forma curta diz ONDE estão os demais motivos ("(+N: ver 7)"); chave própria da regra: PermitirPoliticaAD9Meses
    $chaves = { param([string]$K) @(Find-SegmentoTela -Linhas $d -Padrao ('{0}=false' -f $K)).Count }
    if ($Script:Desde734) {
        ($n13.TextoCurto -match '\(\+\d+: ver 7\)') -and (Test-CampoTela $d 'Opção 13' ('[SÓ AVALIAÇÃO] ' + $n13.Texto)) -and
        (@(Find-SegmentoTela -Linhas $d -Padrao 'operações destrutivas travadas nesta execução').Count -ge 1) -and
        ((& $chaves 'ExcluirContasLocais') -eq 0) -and ((& $chaves 'PermitirPoliticaAD9Meses') -eq 0) -and ((& $chaves 'PermitirRemoverPerfilDominio') -eq 0) }
    else {
        ($n13.TextoCurto -match '\(\+\d+: ver 7\)') -and (Test-CampoTela $d 'Opção 13' ('[SÓ AVALIAÇÃO] ' + $n13.Texto)) -and
        ((& $chaves 'ExcluirContasLocais') -ge 1) -and ((& $chaves 'PermitirPoliticaAD9Meses') -ge 1) -and ((& $chaves 'PermitirRemoverPerfilDominio') -ge 1) } }
Test-Caso -Id 'W6.16' -Tipo Regressao 'Saída redirecionada (Clear-Host lança "identificador inválido"): a tela principal é desenhada mesmo assim, com o contexto' {
    # 7.7 — o dublê de Write-LinhasTela guarda as LINHAS (objetos); campo da consulta AD e opção 13 pela estrutura
    if (-not $Script:W6Ok) { return $false }
    Reset-Cenario; Set-EstadoFixtura -Fixtura $Script:FxW['AdIndisponivel']
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 80; Altura = 25 } }
    Set-Mock 'Clear-Host' { throw 'O identificador é inválido.' }
    $Script:TelaW616 = New-Object System.Collections.ArrayList
    Set-Mock 'Write-LinhasTela' { param($Linhas) foreach ($x in @($Linhas)) { [void]$Script:TelaW616.Add($x) } }
    $Script:Silencioso = $false
    try { & { Show-TelaPrincipal } *> $null } finally { $Script:Silencioso = $true }
    (Test-CampoTela $Script:TelaW616 'Consulta AD:' 'indisponível') -and (@(Get-OpcoesMenuTela -Linhas $Script:TelaW616 | Where-Object { $_.Numero -eq 13 -and $_.Rotulo -cmatch '^Perfis SEM BACKUP' }).Count -eq 1) }   # 7.5: rótulo curto do atalho 13; 7.9 — seleção
}

# =============================================================================
if (Test-Grupo 'W7') {
Write-Host ''; Write-Host '=== W7 — GATE: EXECUÇÃO COMPLETA, DATA E ESTRUTURA ===' -ForegroundColor Cyan
$validador = Join-Path $RaizFerramentas 'Test-RelatorioSuite.ps1'
$Script:ValOk = [bool](Microsoft.PowerShell.Management\Test-Path -LiteralPath $validador)
if ($Script:ValOk) { . $validador }
$Script:TemContrato = $Script:ValOk -and [bool](Get-Command -Name 'Test-ExecucaoContrato' -CommandType Function -ErrorAction SilentlyContinue)
function New-RelW { param([int]$N = 27, [string]$DataUtc = '2026-09-27T12:00:00.0000000Z', [bool]$Completa = $true, [switch]$SemExecucao)
    $casos = @(for ($i = 1; $i -le $N; $i++) { [ordered]@{ Suite = 'RevisaoRc5'; Id = ('V{0}' -f $i); Tipo = 'Regressao'; Nome = ('caso {0}' -f $i); Resultado = 'PASS'; Detalhe = '' } })
    $o = [ordered]@{ Suite = 'RevisaoRc5'; Script = 'Manutencao-Windows.ps1'; ScriptSha256 = ('A' * 64); DataUtc = $DataUtc; SO = 'Microsoft Windows NT 10.0.26100.0'
                     Importacao = 'DotSource'; PowerShell = '7.6.6'; Edicao = 'Core'; Passou = $N; Falhou = 0; Total = $N }
    if (-not $SemExecucao) { $o.Execucao = [ordered]@{ Completa = $Completa; GruposDisponiveis = @('V1'); GruposSolicitados = $(if ($Completa) { @('V1') } else { @() }) } }
    $o.Casos = $casos
    return (ConvertTo-Json -InputObject $o -Depth 6) }
$Script:ContratoW = [pscustomobject]@{ Suite = 'RevisaoRc5'; Arquivo = 'Invoke-TestesRevisaoRc5.ps1'; ArquivoSha256 = ('0' * 64); Grupos = @('V1'); Extras = [pscustomobject]@{}; Casos = @(for ($i = 1; $i -le 27; $i++) { 'V{0}' -f $i }) }
function Test-RelW { param([string]$Json, [switch]$ComContrato)
    $o = $Json | ConvertFrom-Json
    $arg = @{ Relatorio = $o; SuiteEsperada = 'RevisaoRc5'; EdicaoEsperada = 'ps7'; ScriptEsperado = 'Manutencao-Windows.ps1'; HashEsperado = ('A' * 64); ExigirSemFalhas = $true }
    if ($ComContrato) { $arg.Contrato = $Script:ContratoW } elseif ((Get-Command Test-RelatorioSuite).Parameters.ContainsKey('SemContrato')) { $arg.SemContrato = $true }   # rc7: checagem só de esquema, declarada
    @(Test-RelatorioSuite @arg) }

Test-Caso -Id 'W7.1' -Tipo Positivo 'Controle positivo: relatório completo (27 casos, Execucao completa, DataUtc ISO UTC) passa com o contrato' {
    if (-not $Script:TemContrato) { return $false }
    @(Test-RelW (New-RelW) -ComContrato).Count -eq 0 }
Test-Caso -Id 'W7.2' -Tipo Reproducao 'Suíte reduzida a 1 PASS com contadores coerentes (sonda do QA da rc5) => REPROVADA pelo contrato (26 ausentes)' {
    if (-not $Script:TemContrato) { return $false }
    $p = @(Test-RelW (New-RelW -N 1) -ComContrato) -join ' | '
    $p -match '26 de 27 caso\(s\) do contrato AUSENTE' }
Test-Caso -Id 'W7.3' -Tipo Reproducao 'DataUtc = "isto-nao-e-data" => reprovado (sem contrato também)' {
    if (-not $Script:ValOk) { return $false }
    (@(Test-RelW (New-RelW -DataUtc 'isto-nao-e-data')) -join ' | ') -match "DataUtc' não é data ISO 8601" }
Test-Caso -Id 'W7.4' -Tipo Regressao 'DataUtc inexistente (30/02), sem fuso (sem Z) e com deslocamento (-03:00) => reprovados; com Z => aceito' {
    if (-not $Script:ValOk) { return $false }
    $a = @(Test-RelW (New-RelW -DataUtc '2026-02-30T12:00:00Z')) -join ' '
    $b = @(Test-RelW (New-RelW -DataUtc '2026-09-27T12:00:00')) -join ' '
    $c = @(Test-RelW (New-RelW -DataUtc '2026-09-27T09:00:00-03:00')) -join ' '
    $d = @(Test-RelW (New-RelW -DataUtc '2026-09-27T12:00:00Z'))
    ($a -match 'DataUtc') -and ($b -match 'DataUtc') -and ($c -match 'DataUtc') -and ($d.Count -eq 0) }
Test-Caso -Id 'W7.5' -Tipo Reproducao '"Casos" como objeto único (não lista) => reprovado; lista de UM caso legítima => aceita' {
    if (-not $Script:ValOk) { return $false }
    $obj = (New-RelW -N 1) -replace '"Casos":\s*\[', '"Casos": ' -replace '\]\s*\}\s*$', '}'
    $o = $obj | ConvertFrom-Json
    $um = @(Test-RelW (New-RelW -N 1))
    ($o.PSObject.Properties['Casos'].Value -isnot [array]) -and ((@(Test-RelW $obj) -join ' ') -match "'Casos' não é lista JSON") -and ($um.Count -eq 0) }
Test-Caso -Id 'W7.6' -Tipo Regressao 'Execução filtrada (Completa=false) ou sem marcação Execucao => reprovada no gate' {
    if (-not $Script:TemContrato) { return $false }
    ((@(Test-RelW (New-RelW -Completa $false) -ComContrato) -join ' ') -match 'PARCIAL') -and ((@(Test-RelW (New-RelW -SemExecucao) -ComContrato) -join ' ') -match 'Execucao ausente') }
Test-Caso -Id 'W7.7' -Tipo Regressao 'Não confia só em "Completa=true": caso extra, caso trocado e duplicado (por nome) são reprovados pelo contrato' {
    if (-not $Script:TemContrato) { return $false }
    $o = (New-RelW) | ConvertFrom-Json
    $o.Casos[5].Id = 'OUTRO'
    $a = @(Test-RelatorioSuite -Relatorio $o -Contrato $Script:ContratoW) -join ' '
    $c2 = [pscustomobject]@{ Suite = 'X'; Grupos = @(); Extras = [pscustomobject]@{}; Casos = @('nome:a', 'nome:b') }
    $rel2 = [pscustomobject]@{ Execucao = [pscustomobject]@{ Completa = $true; GruposSolicitados = @() } }
    $casos2 = @([pscustomobject]@{ Id = ''; Nome = 'a' }, [pscustomobject]@{ Id = ''; Nome = 'a' }, [pscustomobject]@{ Id = ''; Nome = 'b' })
    $b = @(Test-ExecucaoContrato -Relatorio $rel2 -Contrato $c2 -Casos $casos2) -join ' '
    ($a -match 'AUSENTE') -and ($a -match 'FORA do contrato') -and ($b -match 'duplicado') }
Test-Caso -Id 'W7.8' -Tipo Regressao 'Parâmetros fixos da execução (Extras, ex.: sementes da tela aleatória) conferidos contra o contrato' {
    if (-not $Script:TemContrato) { return $false }
    $c = [pscustomobject]@{ Suite = 'X'; Grupos = @(); Extras = [pscustomobject]@{ Sementes = @(1, 2); CombinacoesPorSemente = 800 }; Casos = @() }
    $ok = [pscustomobject]@{ Execucao = [pscustomobject]@{ Completa = $true }; Sementes = @(1, 2); CombinacoesPorSemente = 800 }
    $ruim = [pscustomobject]@{ Execucao = [pscustomobject]@{ Completa = $true }; Sementes = @(1); CombinacoesPorSemente = 5 }
    (@(Test-ExecucaoContrato -Relatorio $ok -Contrato $c).Count -eq 0) -and ((@(Test-ExecucaoContrato -Relatorio $ruim -Contrato $c) -join ' ') -match "parâmetro 'Sementes'") }
Test-Caso -Id 'W7.9' -Tipo Positivo 'Negativos antigos continuam reprovados junto com o contrato: FAIL oculto, contador nulo, edição e hash incorretos' {
    if (-not $Script:TemContrato) { return $false }
    $o1 = (New-RelW) | ConvertFrom-Json; $o1.Casos[1].Resultado = 'FAIL'
    $o2 = (New-RelW) | ConvertFrom-Json; $o2.Falhou = $null
    $o3 = (New-RelW) | ConvertFrom-Json; $o3.Edicao = 'Desktop'
    $o4 = (New-RelW) | ConvertFrom-Json; $o4.ScriptSha256 = ('B' * 64)
    $t = { param($o) @(Test-RelatorioSuite -Relatorio $o -SuiteEsperada 'RevisaoRc5' -EdicaoEsperada 'ps7' -HashEsperado ('A' * 64) -ExigirSemFalhas -Contrato $Script:ContratoW) -join ' ' }
    ((& $t $o1) -match 'falha oculta') -and ((& $t $o2) -match "'Falhou' nulo") -and ((& $t $o3) -match 'edição registrada') -and ((& $t $o4) -match 'SHA-256 registrado') }
Test-Caso -Id 'W7.10' -Tipo Regressao 'Pasta do gate SEM contrato => todo relatório do gate reprova (fail-closed)' {
    if (-not $Script:TemContrato) { return $false }
    $dir = Join-Path $Script:H.TmpBase 'w7gate'; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Microsoft.PowerShell.Management\Set-Content -LiteralPath (Join-Path $dir 'Invoke-TestesRevisaoRc5-ps51.json') -Value (New-RelW) -Encoding UTF8
    $r = Test-PastaResultados -Diretorio $dir -HashScript ('A' * 64) -HashLauncher ('B' * 64) -Contrato $null
    $x = @($r | Where-Object { $_.Arquivo -eq 'Invoke-TestesRevisaoRc5-ps51.json' }) | Select-Object -First 1
    ($x -and ((@($x.Problemas) -join ' ') -match 'contrato de casos')) }
Test-Caso -Id 'W7.11' -Tipo Contrato 'Harness grava Execucao (Completa + grupos); Test-Pacote confere o contrato (existência, versão, SHA-256 das suítes, IDs literais); CLI do gate usa o contrato por padrão' {
    # A EXISTÊNCIA do contrato é verificada pelo Test-Pacote (grupo CONTRATO) e
    # pelo gate — não aqui: o contrato só pode ser gerado depois de uma
    # execução completa e verde desta própria suíte.
    if (-not $Script:TemContrato) { return $false }
    $hz = [IO.File]::ReadAllText((Join-Path $raizTestes 'Harness.ps1'))
    $tp = [IO.File]::ReadAllText((Join-Path $RaizFerramentas 'Test-Pacote.ps1'))
    $vr = [IO.File]::ReadAllText((Join-Path $RaizFerramentas 'Test-RelatorioSuite.ps1'))
    ($hz -match 'Execucao = \[ordered\]@\{') -and ($hz -match 'Completa = ') -and
    ($tp -match "Add-Check 'CONTRATO' 'Tests\\contrato-suites\.json existe") -and ($tp -match 'SHA-256 do arquivo da suíte = contrato') -and ($tp -match 'literal\(is\) do código presentes no contrato') -and
    ($vr -match "contrato-suites\.json") -and (@((Get-SuitesGate).Keys) -contains 'Invoke-TestesRevisaoRc6') }
Test-Caso -Id 'W7.12' -Tipo Reproducao 'Update-ContratoSuites (processo real) grava um contrato JSON LEGÍVEL num pacote fictício: 10 suítes, casos, SHA-256 dos arquivos e versão' {
    # Achado da própria rc6: o validador dot-sourced declara param([string]$Contrato)
    # e a variável tipada convertia o contrato em "System.Collections.Specialized.OrderedDictionary".
    if (-not $Script:TemContrato) { return $false }
    $upd = Join-Path $RaizFerramentas 'Update-ContratoSuites.ps1'
    if (-not (Microsoft.PowerShell.Management\Test-Path -LiteralPath $upd)) { return $false }
    $pk = Join-Path $Script:H.TmpBase 'pkgcontrato'
    foreach ($d in @($pk, (Join-Path $pk 'Tools'), (Join-Path $pk 'Tests\Resultados'))) { Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $d -Force | Out-Null }
    $utf8 = New-Object Text.UTF8Encoding($true)
    [IO.File]::WriteAllText((Join-Path $pk 'Manutencao-Windows.ps1'), "`$Script:Versao = '9.9.9-teste'`r`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $pk 'Manutencao-Windows.bat'), "@echo off`r`n", (New-Object Text.ASCIIEncoding))
    # 7.6 — as ferramentas dependem de Tools\CodigoFonte.ps1 (visão do código entrada + módulo): o pacote fictício a leva junto
    foreach ($x in 'Update-ContratoSuites.ps1', 'Test-RelatorioSuite.ps1', 'CodigoFonte.ps1', 'LinhagemRelease.ps1') { [IO.File]::WriteAllText((Join-Path $pk "Tools\$x"), [IO.File]::ReadAllText((Join-Path $RaizFerramentas $x)), $utf8) }
    $hs = (Get-FileHash -LiteralPath (Join-Path $pk 'Manutencao-Windows.ps1') -Algorithm SHA256).Hash; $hl = (Get-FileHash -LiteralPath (Join-Path $pk 'Manutencao-Windows.bat') -Algorithm SHA256).Hash
    $gate = Get-SuitesGate
    foreach ($arq in @($gate.Keys)) {
        [IO.File]::WriteAllText((Join-Path $pk "Tests\$arq.ps1"), "# suíte FICTÍCIA $arq`r`n", $utf8)
        # 7.7 — suíte em Pester: o corpo (Tests\<nome>.Tests.ps1) também entra no contrato
        foreach ($extra in @(Get-ArquivosSuite -Raiz $pk -Arquivo $arq | Select-Object -Skip 1)) { [IO.File]::WriteAllText($extra, "# corpo FICTÍCIO $arq`r`n", $utf8) }
        $ehL = ($arq -eq 'Test-Launcher')
        $casos = @(foreach ($i in 1, 2) { [ordered]@{ Suite = $gate[$arq]; Id = "C$i"; Tipo = 'Regressao'; Nome = "caso $i"; Resultado = 'PASS'; Detalhe = '' } })
        $o = [ordered]@{ Suite = $gate[$arq]; Script = $(if ($ehL) { 'Manutencao-Windows.bat' } else { 'Manutencao-Windows.ps1' }); ScriptSha256 = $(if ($ehL) { $hl } else { $hs })
                         DataUtc = '2026-09-27T12:00:00.0000000Z'; SO = 'Microsoft Windows NT 10.0.26100.0'; Importacao = 'DotSource'; PowerShell = '5.1.26100.1'; Edicao = 'Desktop'
                         Passou = 2; Falhou = 0; Total = 2; Execucao = [ordered]@{ Completa = $true; GruposDisponiveis = @(); GruposSolicitados = @() }; Casos = $casos }
        [IO.File]::WriteAllText((Join-Path $pk "Tests\Resultados\$arq-ps51.json"), (ConvertTo-Json -InputObject $o -Depth 6), (New-Object Text.UTF8Encoding($false)))
    }
    $exe = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    $saida = @(& $exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $pk 'Tools\Update-ContratoSuites.ps1') -Raiz $pk 2>&1 | ForEach-Object { "$_" }); $cod = $LASTEXITCODE
    $doc = $null; try { $doc = [IO.File]::ReadAllText((Join-Path $pk 'Tests\contrato-suites.json')) | ConvertFrom-Json } catch { }
    $ok = ($cod -eq 0) -and ($doc -is [System.Management.Automation.PSCustomObject]) -and ("$($doc.Versao)" -eq '9.9.9-teste') -and (@($doc.Suites).Count -eq @($gate.Keys).Count) -and
          (@($doc.Suites | Where-Object { (@($_.Casos) -join ',') -ne 'C1,C2' }).Count -eq 0) -and
          (@($doc.Suites | Where-Object { "$($_.ArquivoSha256)" -ne (Get-HashSuite -Raiz $pk -Arquivo ([IO.Path]::GetFileNameWithoutExtension($_.Arquivo))) }).Count -eq 0)   # 7.7 — runner + .Tests.ps1 nas suítes em Pester
    if (-not $ok) { Write-Host ("      código {0}; saída: {1}" -f $cod, (($saida | Select-Object -Last 4) -join ' | ')) -ForegroundColor Yellow }
    $ok }
Test-Caso -Id 'W7.13' -Tipo Contrato 'Parser: quem dot-sourcia o validador não atribui variável com o nome de um parâmetro dele (tipado [string]; nomes sem distinção de caixa)' {
    if (-not $Script:ValOk) { return $false }
    $tk = $null; $er = $null
    $astV = [System.Management.Automation.Language.Parser]::ParseFile($validador, [ref]$tk, [ref]$er)
    $params = @($astV.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath.ToLowerInvariant() })
    $raizPac = Split-Path -Parent $RaizFerramentas
    $ruins = @()
    foreach ($arq in @(Get-ChildItem -LiteralPath $RaizFerramentas -Filter '*.ps1' -File) + @(Get-ChildItem -LiteralPath (Join-Path $raizPac 'Tests') -Filter '*.ps1' -File)) {
        $txt = [IO.File]::ReadAllText($arq.FullName)
        if ($arq.Name -eq 'Test-RelatorioSuite.ps1' -or $txt -notmatch 'Test-RelatorioSuite\.ps1') { continue }
        $a = [System.Management.Automation.Language.Parser]::ParseFile($arq.FullName, [ref]$tk, [ref]$er)
        foreach ($x in $a.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left -is [System.Management.Automation.Language.VariableExpressionAst] }, $true)) {
            $nm = $x.Left.VariablePath.UserPath.ToLowerInvariant() -replace '^script:', ''
            if ($params -contains $nm) { $ruins += ('{0}:{1} ${2}' -f $arq.Name, $x.Extent.StartLineNumber, $nm) }
        }
    }
    if ($ruins.Count) { Write-Host ("      {0}" -f ($ruins -join '; ')) -ForegroundColor Yellow }
    ($params.Count -ge 4) -and ($ruins.Count -eq 0) }}

# =============================================================================
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
