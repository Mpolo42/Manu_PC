#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da revisão geral da v7.4.0-rc4 (achados corrigidos na rc5).
    Portátil: somente mocks, dados fictícios e pasta temporária. Participa do
    código de saída e do gate de empacotamento.

.DESCRIPTION
    Grupos:
      V1  entradas numéricas (config.json, seleção de perfis, Configurações e
          menu) nunca lançam exceção nem expandem listas gigantes;
      V2  a conta de execução do log vem do token, não das variáveis de
          ambiente;
      V3  sessões sem SID (fonte auxiliar query.exe) e colunas do query.exe;
      V4  contagem e status da gestão assistida de perfis por execução;
      V5  interpretação do SFC com número enorme no CBS.log;
      V6  ferramentas de empacotamento: arquivo oculto fora do manifesto,
          validador de resultados da PRÓPRIA ferramenta, parser 5.1 completo,
          ZIP transacional.
    Tipos: Reproducao (falha na 7.4.0-rc4), Regressao (contrato novo da rc5),
    Positivo (guarda: o que precisa continuar funcionando), Contrato
    (estrutura verificada pelo parser).
    V6 executa Tools\Test-Pacote.ps1 num processo filho contra uma cópia
    MÍNIMA do pacote criada na pasta temporária da suíte (nada no pacote real
    é alterado). Com o PowerShell 7 disponível o filho roda nele, para
    exercitar também a análise pelo 5.1.

.EXAMPLE
    .\Invoke-TestesRevisaoRc5.ps1
    .\Invoke-TestesRevisaoRc5.ps1 -ScriptPath <rc4>\Manutencao-Windows.ps1 -RaizFerramentas <rc4>\Tools
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$RaizFerramentas = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Tools'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('V1', 'V2', 'V3', 'V4', 'V5', 'V6'),
    [switch]$Detalhado
)
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'RevisaoRc5'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('V1', 'V2', 'V3', 'V4', 'V5', 'V6') -Solicitados $Grupos   # rc6 — execução filtrada por -Grupos é PARCIAL
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwrc5'
Write-Host ("Script: {0} | ferramentas: {1} | importação: {2} | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), $RaizFerramentas, $plano.Modo, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }

$Script:RaizPerfis = Join-Path $Script:H.TmpBase 'Users'
Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $Script:RaizPerfis -Force | Out-Null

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

# Respostas do operador em fila. Fila vazia registra violação e devolve a
# resposta de SAÍDA da tela em teste (nunca prende um laço interativo).
$Script:RespostaSaida = '0'
function Set-Respostas { param([string[]]$Lista, [string]$Saida = '0')
    $Script:Respostas = New-Object System.Collections.Queue; foreach ($x in $Lista) { $Script:Respostas.Enqueue($x) }
    $Script:RespostaSaida = $Saida; $Script:LeiturasHost = 0
    Set-Mock 'Read-Host' { param($Prompt) Add-Chamada 'Read-Host'; $Script:LeiturasHost++
        if ($Script:LeiturasHost -gt 60) { throw 'Read-Host chamado mais de 60 vezes: laço interativo sem saída' }
        if ($Script:Respostas.Count -eq 0) { Register-Violacao 'Read-Host' 'fila de respostas vazia'; return $Script:RespostaSaida }
        return $Script:Respostas.Dequeue() } }

$Script:StatsIniciais = @{}; foreach ($k in @($Script:Stats.Keys)) { $Script:StatsIniciais[$k] = $Script:Stats[$k] }
function Reset-Cenario {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear(); $Script:RotasCim = @{}
    foreach ($k in @($Script:StatsIniciais.Keys)) { $Script:Stats[$k] = $Script:StatsIniciais[$k] }
    $Script:Modulos.Clear(); $Script:ModulosDetalhe.Clear()
    $Script:Config = Get-DefaultConfig
    $Script:Estado.RunId = 'TESTE0000005'; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.ModulosSolicitados = $null; $Script:Estado.TarefasSolicitadas = @()
    $Script:Estado.Cancelado = $false; $Script:Estado.PoliticaAtiva = 'Manual'; $Script:Estado.PreparacaoConcluida = $true
    $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.MotivoReferenciaTemporal = 'não avaliado'
    $Script:Estado.ReferenciaTemporalValidaAteSeg = $null; $Script:Estado.EvidenciaTemporal = $null
    $Script:ReferenciaTempo = $null; $Script:RelogioFixoUtc = $null; $Script:ContasLocaisCompleto = $true
    $Script:Ambiente = [pscustomobject]@{ Computador = 'PC-TESTE'; Administrador = $true; UsuarioSID = 'S-1-5-21-9-9-9-1001'; PartOfDomain = $false
                                          Sessoes = @(); SessoesCompleto = $true; SessoesResumo = 'nenhuma detectada' }
}
$Script:ContadorArquivo = 0
function New-ConfigTeste { param([string]$Json)
    $Script:ContadorArquivo++
    $arq = Join-Path $Script:H.TmpBase ('config-{0:000}.json' -f $Script:ContadorArquivo)
    Set-Content -LiteralPath $arq -Value $Json -Encoding UTF8
    return $arq }
function New-UsuarioTeste { param([string]$Nome, [bool]$Elegivel, [string]$Sid = 'S-1-5-21-1-1-1-1005')
    [pscustomobject]@{ Nome = $Nome; SID = $Sid; Perfil = (Join-Path $Script:RaizPerfis $Nome); Tipo = 'Local'; Status = 'Conta local ativa'; Admin = 'NÃO'
                       Carregado = $false; ContaLocal = $true; UltimoUsoConfiavel = $null; FonteConfiavel = 'nenhuma'; UltimoUsoAuxiliar = $null; FonteAuxiliar = 'nenhuma'
                       DataConservadora = $null; DiasInatividade = 400; Elegivel = $Elegivel
                       Motivos = $(if ($Elegivel) { @() } else { @('[ADMIN] membro do grupo Administradores') })
                       Motivo = $(if ($Elegivel) { 'ELEGÍVEL' } else { '[ADMIN] membro do grupo Administradores' }); Selecionado = $false } }
function Get-ErrosConfig { param([string]$Json) $r = Import-AppConfig -Caminho (New-ConfigTeste $Json); return [pscustomobject]@{ Texto = (@($r.Erros) -join ' | '); Config = $r.Config } }

# =============================================================================
if (Test-Grupo 'V1') {
Write-Host ''; Write-Host '=== V1 — ENTRADAS NUMÉRICAS ===' -ForegroundColor Cyan

Test-Caso -Id 'V1.1' -Tipo Reproducao 'config.json: DiasInatividade = 99999999999 => erro de configuração (faixa), sem exceção (rc4: [int] lançava e a execução saía com erro geral)' {
    Reset-Cenario
    $r = Get-ErrosConfig '{ "DiasInatividade": 99999999999 }'
    ($r.Texto -match "'DiasInatividade' deve estar entre 1 e 3650") -and ($r.Config.DiasInatividade -eq (Get-DefaultConfig).DiasInatividade) }

Test-Caso -Id 'V1.2' -Tipo Regressao 'config.json: inteiro além de Int64 (BigInteger no 7, decimal no 5.1) => "fora da faixa", não "fracionário"/"sem aspas"' {
    Reset-Cenario
    $r = Get-ErrosConfig '{ "DiasInatividade": 99999999999999999999999 }'
    ($r.Texto -match "'DiasInatividade' deve estar entre 1 e 3650") -and ($r.Texto -notmatch 'fracionário|sem aspas') }

Test-Caso -Id 'V1.3' -Tipo Positivo 'config.json: 3.0 continua "não fracionário"; 90 continua aceito' {
    Reset-Cenario
    $a = Get-ErrosConfig '{ "DiasInatividade": 3.0 }'
    $b = Get-ErrosConfig '{ "DiasInatividade": 90 }'
    ($a.Texto -match 'deve ser inteiro, não fracionário') -and (-not $b.Texto) -and ($b.Config.DiasInatividade -eq 90) }

Test-Caso -Id 'V1.4' -Tipo Reproducao 'Seleção de perfis: "99999999999" e "1-99999999999" não lançam (rc4: [int] lançava)' {
    Reset-Cenario
    $a = @(Expand-Selecao -Texto '99999999999' -Max 5)
    $b = @(Expand-Selecao -Texto '1-99999999999' -Max 3)
    ($a.Count -eq 0) -and (($b -join ',') -eq '1,2,3') }

Test-Caso -Id 'V1.5' -Tipo Reproducao 'Seleção de perfis: intervalo "1-2000000" com 5 perfis é recortado antes de expandir (< 3 s; rc4 montava 2 milhões de itens)' {
    Reset-Cenario
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $r = @(Expand-Selecao -Texto '1-2000000' -Max 5)
    $sw.Stop()
    (($r -join ',') -eq '1,2,3,4,5') -and ($sw.Elapsed.TotalSeconds -lt 3) }

Test-Caso -Id 'V1.6' -Tipo Positivo 'Seleção de perfis: listas, intervalos, recorte, invertido, lixo e duplicatas mantêm o comportamento da rc4' {
    Reset-Cenario
    ((@(Expand-Selecao -Texto '1,3' -Max 5) -join ',') -eq '1,3') -and
    ((@(Expand-Selecao -Texto '2-5' -Max 9) -join ',') -eq '2,3,4,5') -and
    ((@(Expand-Selecao -Texto '0-3' -Max 5) -join ',') -eq '1,2,3') -and
    ((@(Expand-Selecao -Texto '4-99' -Max 5) -join ',') -eq '4,5') -and
    (@(Expand-Selecao -Texto '5-2' -Max 9).Count -eq 0) -and
    (@(Expand-Selecao -Texto '7-9' -Max 5).Count -eq 0) -and
    (@(Expand-Selecao -Texto 'abc' -Max 5).Count -eq 0) -and
    ((@(Expand-Selecao -Texto ' 2 ; 2,3 ' -Max 5) -join ',') -eq '2,3') -and
    ((@(Expand-Selecao -Texto '1,99' -Max 3) -join ',') -eq '1') }

Test-Caso -Id 'V1.7' -Tipo Reproducao 'Tela de seleção: "99999999999" mostra "Entrada inválida" e o operador ainda cancela com X (rc4: exceção reprovava o módulo)' {
    Reset-Cenario
    Set-Respostas @('99999999999', 'X') -Saida 'X'
    $Script:RetSel = 'nao-executado'
    & { $Script:RetSel = Show-UserSelection -Usuarios @((New-UsuarioTeste 'ana' $true), (New-UsuarioTeste 'bia' $false 'S-1-5-21-1-1-1-1006')) } *> $null
    ($null -eq $Script:RetSel) -and ($Script:Estado.Cancelado -eq $true) -and ((Get-Chamadas 'Read-Host') -eq 2) }

# 7.5 — o período da Local >180 dias é FIXO: o item 1 só informa (nenhuma entrada numérica); a entrada
# gigante continua exercitada no item 5 (horas), que ainda recebe número.
Test-Caso -Id 'V1.8' -Tipo Reproducao 'Configurações: "99999999999" em Horas é recusado sem exceção; valor válido aceito; o item 1 (período da Local >180 dias) é FIXO e não muda (rc4: ERRO FATAL, código 1)' {
    Reset-Cenario
    $diasAntes = $Script:Config.DiasInatividade; $horasAntes = $Script:Config.IdadeMinimaArquivoHoras
    Set-Respostas @('5', '99999999999', '5', '24', '1', '0') -Saida '0'
    & { Show-Configuracoes } *> $null
    ($Script:Config.DiasInatividade -eq $diasAntes) -and ($diasAntes -eq 180) -and ($Script:Config.IdadeMinimaArquivoHoras -eq 24) -and ($horasAntes -ne 24) -and
    ((Get-Chamadas 'Start-Sleep') -eq 2) -and ((Get-Chamadas 'Read-Host') -eq 6) }

Test-Caso -Id 'V1.9' -Tipo Positivo 'Configurações: fora da faixa do esquema (0 e 3651 dias; 8761 horas) continua recusado' {
    Reset-Cenario
    $diasAntes = $Script:Config.DiasInatividade; $horasAntes = $Script:Config.IdadeMinimaArquivoHoras
    # 7.5 — item 1 só informa o período FIXO (uma pausa de leitura), sem alterar nada
    Set-Respostas @('1', '5', '8761', '0') -Saida '0'
    & { Show-Configuracoes } *> $null
    ($Script:Config.DiasInatividade -eq $diasAntes) -and ($Script:Config.IdadeMinimaArquivoHoras -eq $horasAntes) -and ((Get-Chamadas 'Start-Sleep') -eq 2) }

Test-Caso -Id 'V1.10' -Tipo Regressao 'Menu técnico: exceção dentro de Configurações (opção 10) vira módulo FALHOU e o menu continua (rc4: encerrava a ferramenta)' {
    Reset-Cenario
    Set-Mock 'Show-TelaPrincipal' { param([string]$Mensagem) Add-Chamada 'Tela' }
    Set-Mock 'Show-Configuracoes' { Add-Chamada 'Configuracoes'; throw 'falha simulada dentro das Configurações' }
    Set-Respostas @('10', '0') -Saida '0'
    & { Show-MenuTecnico } *> $null
    ((Get-Chamadas 'Configuracoes') -eq 1) -and ((Get-Chamadas 'Tela') -eq 2) -and ("$($Script:Modulos['Configurações'])" -eq 'FALHOU') }

Test-Caso -Id 'V1.11' -Tipo Regressao 'ConvertTo-InteiroNaFaixa: faixa, espaços, sinais, notação e tamanho — nunca lança' {
    Reset-Cenario
    if (-not (Test-FuncaoExiste 'ConvertTo-InteiroNaFaixa')) { return $false }
    ((ConvertTo-InteiroNaFaixa -Texto ' 180 ' -Min 1 -Max 3650) -eq 180) -and
    ($null -eq (ConvertTo-InteiroNaFaixa -Texto '0' -Min 1 -Max 3650)) -and
    ($null -eq (ConvertTo-InteiroNaFaixa -Texto '3651' -Min 1 -Max 3650)) -and
    ($null -eq (ConvertTo-InteiroNaFaixa -Texto '-5' -Min 0 -Max 10)) -and
    ($null -eq (ConvertTo-InteiroNaFaixa -Texto '1e3' -Min 0 -Max 5000)) -and
    ($null -eq (ConvertTo-InteiroNaFaixa -Texto '' -Min 0 -Max 10)) -and
    ($null -eq (ConvertTo-InteiroNaFaixa -Texto '000000000000000000007' -Min 0 -Max 10)) -and
    ((ConvertTo-InteiroNaFaixa -Texto '8760' -Min 0 -Max 8760) -eq 8760) -and
    ((ConvertTo-InteiroNaFaixa -Texto '0' -Min 0 -Max 8760) -eq 0) }
}

# =============================================================================
if (Test-Grupo 'V2') {
Write-Host ''; Write-Host '=== V2 — IDENTIDADE DE EXECUÇÃO NO LOG ===' -ForegroundColor Cyan

Test-Caso -Id 'V2.1' -Tipo Reproducao 'Get-SystemInformation: conta de execução do TOKEN mesmo com USERNAME/USERDOMAIN alterados no ambiente do processo' {
    Reset-Cenario
    Set-Mock 'Get-CimInstance' $Script:MockCim
    Set-RotaCim 'Win32_OperatingSystem' { [pscustomobject]@{ Caption = 'Microsoft Windows 11 Pro'; Version = '10.0.26100'; BuildNumber = '26100'; OSArchitecture = '64 bits' } }
    Set-RotaCim 'Win32_ComputerSystem' { [pscustomobject]@{ PartOfDomain = $false; Workgroup = 'WORKGROUP'; DomainRole = 0; Domain = 'WORKGROUP' } }
    Set-Mock 'Invoke-NativeCommand' { param($Arquivo, $Argumentos) Add-Chamada "Nativo:$Arquivo"; [pscustomobject]@{ Codigo = 0; Saida = ''; Linhas = @(); Sucesso = $true; ErroInicializacao = $null } }
    Set-Mock 'Test-Path' { param([string]$Path, [string]$LiteralPath) return $false }   # Registro de MDM: ausente
    Set-Mock 'Get-InventarioSessoes' { [pscustomobject]@{ Sessoes = @(); Completo = $true; Falhas = @() } }
    # rc8 — a coleta passou a ler os endereços IP locais (efeito guardado): simulado
    if (Get-Command Get-EnderecosIP -ErrorAction SilentlyContinue) { Set-Mock 'Get-EnderecosIP' { [pscustomobject]@{ Consultado = $true; Enderecos = @(); Erro = $null } } }
    $antU = $env:USERNAME; $antD = $env:USERDOMAIN
    try { $env:USERNAME = 'conta-falsa-do-ambiente'; $env:USERDOMAIN = 'DOMINIO-FALSO'; $inf = Get-SystemInformation }
    finally { $env:USERNAME = $antU; $env:USERDOMAIN = $antD }
    $tok = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    ($null -ne $inf) -and ("$($inf.ContaExecucao)" -eq $tok) -and (('{0}\{1}' -f $inf.Dominio, $inf.Usuario) -eq $tok) -and ("$($inf.Usuario)" -ne 'conta-falsa-do-ambiente') }

Test-Caso -Id 'V2.2' -Tipo Contrato 'Parser: o cabeçalho do log (Start-Logging) e o diagnóstico usam ContaExecucao; nenhum usa Ambiente.Usuario/Dominio' {
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $tk = $null; $er = $null; $ast = (Get-AstCodigo -Caminho $ScriptPath)
    $ok = $true
    foreach ($fn in 'Start-Logging', 'Start-SystemDiagnostics') {
        $f = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $fn }, $true)
        if (-not $f) { $ok = $false; continue }
        $txt = $f.Extent.Text
        if ($txt -notmatch 'ContaExecucao') { $ok = $false }
        if ($txt -match '\$(Ambiente|a)\.(Usuario|Dominio)\b') { $ok = $false }
    }
    $ok }
}

# =============================================================================
if (Test-Grupo 'V3') {
Write-Host ''; Write-Host '=== V3 — SESSÕES SEM SID E COLUNAS DO QUERY.EXE ===' -ForegroundColor Cyan
function Get-CodigosPerfilSessao { param([string]$Pasta, [object[]]$Sessoes, [string]$Sid = 'S-1-5-21-7-7-7-1100')
    $Script:Ambiente.Sessoes = @($Sessoes); $Script:Ambiente.SessoesCompleto = $true
    $perfil = [pscustomobject]@{ SID = $Sid; LocalPath = (Join-Path $Script:RaizPerfis $Pasta); Special = $false; Loaded = $false }
    $adm = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
    $uso = [pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = (Get-Date).AddDays(-1000) }
    $m = @(Test-ProtectedUser -Perfil $perfil -Admins $adm -ContasLocais @{} -MachineSid 'S-1-5-21-1-1-1' -Uso $uso -Dias 365 -Dependencias (New-DepsCompletas))
    return @(Get-CodigosMotivo $m) }

Test-Caso -Id 'V3.1' -Tipo Reproducao 'Perfil "joao.EMPRESA" com sessão SEM SID de "joao" (query.exe) => [SESSAO] (rc4: só casava nome idêntico à pasta)' {
    Reset-Cenario
    $c = Get-CodigosPerfilSessao 'joao.EMPRESA' @([pscustomobject]@{ Usuario = 'joao'; SID = $null; Sessao = 'rdp-tcp#3'; Estado = 'Disc' })
    $c -contains 'SESSAO' }

Test-Caso -Id 'V3.2' -Tipo Positivo 'Sessão COM SID de outra conta com o mesmo nome e sessão sem SID de nome apenas parecido ("jo") => sem [SESSAO]' {
    Reset-Cenario
    $a = Get-CodigosPerfilSessao 'joao' @([pscustomobject]@{ Usuario = 'joao'; SID = 'S-1-5-21-5-5-5-2000'; Sessao = 'console'; Estado = 'Ativo' })
    $b = Get-CodigosPerfilSessao 'joao.EMPRESA' @([pscustomobject]@{ Usuario = 'jo'; SID = $null; Sessao = 'console'; Estado = 'Ativo' })
    ($a -notcontains 'SESSAO') -and ($b -notcontains 'SESSAO') }

Test-Caso -Id 'V3.3' -Tipo Positivo 'Sessão com o SID do perfil => [SESSAO]; nome igual à pasta sem SID => [SESSAO] (comportamento da rc4 mantido)' {
    Reset-Cenario
    $a = Get-CodigosPerfilSessao 'x' @([pscustomobject]@{ Usuario = 'outro-nome'; SID = 'S-1-5-21-7-7-7-1100'; Sessao = 'console'; Estado = 'Ativo' })
    $b = Get-CodigosPerfilSessao 'maria' @([pscustomobject]@{ Usuario = 'MARIA'; SID = $null; Sessao = 'console'; Estado = 'Ativo' })
    ($a -contains 'SESSAO') -and ($b -contains 'SESSAO') }

Test-Caso -Id 'V3.4' -Tipo Reproducao 'Política 365, conta SEM perfil com sessão sem SID do mesmo nome => [SESSAO] já na lista de alvos (rc4: aparecia como autorizada e só a revalidação barrava)' {
    Reset-Cenario
    $Script:Ambiente.Sessoes = @([pscustomobject]@{ Usuario = 'maria'; SID = $null; Sessao = 'rdp-tcp#1'; Estado = 'Ativo' })
    $conta = [pscustomobject]@{ Nome = 'maria'; LastLogon = (Get-Date).AddDays(-900); Desabilitada = $false; Bloqueada = $false }
    $adm = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
    $m = @(Get-MotivosContaSemPerfil -Sid 'S-1-5-21-1-1-1-1010' -Conta $conta -Admins $adm -Dependencias (New-DepsCompletas))
    @(Get-CodigosMotivo $m) -contains 'SESSAO' }

Test-Caso -Id 'V3.5' -Tipo Reproducao 'query.exe: sessão desconectada (sem SESSIONNAME) => estado "Disc", não o tempo ocioso' {
    Reset-Cenario
    Set-Mock 'Invoke-NativeCommand' { param($Arquivo, $Argumentos) Add-Chamada "Nativo:$Arquivo"
        [pscustomobject]@{ Codigo = 0; Saida = ''; Sucesso = $true; ErroInicializacao = $null; Linhas = @(
            ' USERNAME              SESSIONNAME        ID  STATE   IDLE TIME  LOGON TIME',
            '>mwrc5_ana             console             1  Active      none   27/09/2026 08:00',
            ' mwrc5_bia                                 2  Disc         1:05  26/09/2026 17:00') } }
    $s = @(Get-SessoesQueryUser)
    $ana = @($s | Where-Object { $_.Usuario -eq 'mwrc5_ana' }); $bia = @($s | Where-Object { $_.Usuario -eq 'mwrc5_bia' })
    ($s.Count -eq 2) -and ($ana.Count -eq 1) -and ($ana[0].Estado -eq 'Active') -and ($ana[0].Sessao -eq 'console') -and
    ($bia.Count -eq 1) -and ($bia[0].Estado -eq 'Disc') -and ($bia[0].Sessao -eq '2') }
}

# =============================================================================
if (Test-Grupo 'V4') {
Write-Host ''; Write-Host '=== V4 — GESTÃO ASSISTIDA: CONTAGEM E STATUS ===' -ForegroundColor Cyan
function Invoke-GestaoCenario { param([switch]$FalharNesta)
    Reset-Cenario
    $Script:Config.ExcluirContasLocais = $true
    $Script:Config.CriarBackupPerfil = $true; $Script:Config.DestinoBackup = (Join-Path $Script:H.TmpBase 'bkp')   # rc8: exclusão assistida exige backup
    # 7.5 — a opção 5 legada é a regra Local >180 dias pelo fluxo único: chave da regra + conta local; a
    # avaliação é Get-AvaliacaoPerfis (simulada com UM alvo autorizado) e a pós-condição é conferida à parte
    $Script:Config.PermitirPoliticaLocal180 = $true; $Script:Config.PermitirRemoverContaLocal = $true
    $Script:UsuarioUnico = New-UsuarioTeste 'ana' $true
    $Script:UsuarioUnico | Add-Member -Force -NotePropertyMembers @{ Estado = 'Autorizado'; Regra = 'Local180'; Backup = 'Obrigatorio'; SemPerfil = $false; Caminho = $Script:UsuarioUnico.Perfil; Acao = 'nenhuma'
        Decisao = [pscustomobject]@{ Regra = 'Local180'; Backup = 'Obrigatorio' }; Explicacao = 'teste'; EstadoAD = 'NaoAplicavel'; Acoes = @('BackupVerificado', 'RemoverContaLocal', 'RemoverPerfil') }
    $Script:FalharRemocao = [bool]$FalharNesta
    Set-Mock 'Get-AvaliacaoPerfis' { param($Escopo, [switch]$ConsultarAD, $Origem, $Modo, [switch]$SoAutorizaveis) Add-Chamada 'Levantamento'
        [pscustomobject]@{ Escopo = $Escopo; Modo = $Modo; Falha = $null; ADConsultado = $true; StatusConsultaAD = 'NaoConsultada'; ReferenciaVigente = $true
                           Itens = @($Script:UsuarioUnico); Contadores = (Get-ContadoresPlano @($Script:UsuarioUnico)) } }
    Set-Mock 'Get-PosCondicaoPerfil' { param($Sid, $Caminho, [switch]$VerificarConta) [pscustomobject]@{ Completa = (-not $Script:FalharRemocao) } }
    Set-Mock 'Show-UserSelection' { param($Usuarios) Add-Chamada ('Selecao:{0}' -f @($Usuarios).Count); return @($Script:UsuarioUnico) }
    Set-Mock 'Confirm-UserDeletion' { param($Selecionados) Add-Chamada ('Confirmacao:{0}' -f @($Selecionados).Count); return $true }
    Set-Mock 'Remove-UserProfileControlled' { param($Usuario, $Dias, $Politica, $Decisao) Add-Chamada "Remover:$($Usuario.Nome)"
        if ($Script:FalharRemocao) { $Script:Stats.UsuariosComFalha++; return $false }
        $Script:Stats.UsuariosExcluidos++; return $true }
    # contadores de uma operação ANTERIOR na mesma sessão (ex.: opção 13)
    $Script:Stats.UsuariosComFalha = 1; $Script:Stats.UsuariosAbortados = 1
    # 7.5 — o fluxo único recusa exclusão interativa SEM operador (-NaoPausar/-Silencioso): aqui há operador (seleção/confirmação simuladas)
    $Script:NaoPausar = $false; $Script:Silencioso = $false
    try { & { Invoke-GestaoUsuarios } *> $null } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true } }

Test-Caso -Id 'V4.1' -Tipo Regressao 'UM perfil selecionado => UsuariosSelecionados = 1 (inteiro); rc4 registrava $null no Windows PowerShell 5.1' {
    Invoke-GestaoCenario
    ($Script:Stats.UsuariosSelecionados -is [int]) -and ($Script:Stats.UsuariosSelecionados -eq 1) -and ((Get-Chamadas 'Remover:ana') -eq 1) }

Test-Caso -Id 'V4.2' -Tipo Reproducao 'Status da opção 5 vem do que ELA fez: exclusão bem-sucedida => CONCLUÍDO mesmo com falha anterior na sessão (rc4: PARCIAL)' {
    Invoke-GestaoCenario
    "$($Script:Modulos['Perfis de usuário'])" -eq 'CONCLUÍDO' }

Test-Caso -Id 'V4.3' -Tipo Positivo 'Falha NESTA execução continua FALHOU' {
    Invoke-GestaoCenario -FalharNesta
    "$($Script:Modulos['Perfis de usuário'])" -eq 'FALHOU' }
}

# =============================================================================
if (Test-Grupo 'V5') {
Write-Host ''; Write-Host '=== V5 — SFC: NÚMEROS DO CBS.LOG ===' -ForegroundColor Cyan
function Get-ResultadoSfcTeste { param([string]$Linha)
    $d = [datetime]'2026-09-27T10:00:00'
    $cbs = @('2026-09-27 10:00:01, Info                  CSI    [SR] Beginning Verify and Repair transaction', "2026-09-27 10:00:02, Info                  CSI    [SR] $Linha",
             '2026-09-27 10:00:03, Info                  CSI    [SR] Verify complete')
    return (Get-ResultadoSfc -Codigo 0 -LinhasCbs $cbs -Desde $d -Ate $d.AddMinutes(1)) }

Test-Caso -Id 'V5.1' -Tipo Reproducao 'CBS.log com "Repairing 99999999999 components" => Corrigido, sem exceção (rc4: [int] lançava)' {
    Reset-Cenario
    (Get-ResultadoSfcTeste 'Repairing 99999999999 components').Resultado -eq 'Corrigido' }

Test-Caso -Id 'V5.2' -Tipo Positivo '"Repairing 0 components" e "Repairing 000 components" continuam NÃO sendo reparo' {
    Reset-Cenario
    ((Get-ResultadoSfcTeste 'Repairing 0 components').Resultado -eq 'SemViolacoes') -and ((Get-ResultadoSfcTeste 'Repairing 000 components').Resultado -eq 'SemViolacoes') }
}

# =============================================================================
if (Test-Grupo 'V6') {
Write-Host ''; Write-Host '=== V6 — FERRAMENTAS DE EMPACOTAMENTO ===' -ForegroundColor Cyan
$Script:TestePacote = Join-Path $RaizFerramentas 'Test-Pacote.ps1'
$Script:NovoPacote = Join-Path $RaizFerramentas 'New-Pacote.ps1'
$Script:ExeFerramenta = if (Get-Command -Name pwsh -CommandType Application -ErrorAction SilentlyContinue) { 'pwsh' } else { [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName }
$Script:FerramentaCore = ($Script:ExeFerramenta -eq 'pwsh') -or ($PSVersionTable.PSEdition -eq 'Core')

function New-CopiaPacoteMinimo { param([string]$Nome)
    # Cópia MÍNIMA na pasta temporária: script, launcher, config, um validador
    # de resultados PERMISSIVO dentro do pacote verificado (a ferramenta não
    # pode usá-lo), um relatório do gate inválido, manifesto dos arquivos
    # visíveis e, por último, um arquivo OCULTO fora do manifesto.
    $origem = Split-Path -Parent $ScriptPath
    $dst = Join-Path $Script:H.TmpBase $Nome
    foreach ($d in @('Config', 'Tools', 'Tests\Resultados')) { Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path (Join-Path $dst $d) -Force | Out-Null }
    [IO.File]::Copy($ScriptPath, (Join-Path $dst 'Manutencao-Windows.ps1'))
    [IO.File]::Copy((Join-Path $origem 'Manutencao-Windows.bat'), (Join-Path $dst 'Manutencao-Windows.bat'))
    [IO.File]::Copy((Join-Path $origem 'Config\config.json'), (Join-Path $dst 'Config\config.json'))
    $perm = "function Get-SuitesGate { [ordered]@{} }`r`nfunction Test-PastaResultados { param(`$Diretorio, `$HashScript, `$HashLauncher) return ,(New-Object System.Collections.ArrayList) }`r`n"
    [IO.File]::WriteAllText((Join-Path $dst 'Tools\Test-RelatorioSuite.ps1'), $perm, (New-Object Text.UTF8Encoding($true)))
    [IO.File]::WriteAllText((Join-Path $dst 'Tests\Resultados\Invoke-TestesQA-ps51.json'), '{ "Suite": "QA" }', (New-Object Text.UTF8Encoding($false)))
    $raizN = [IO.Path]::GetFullPath($dst)
    $lin = foreach ($f in @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $raizN -Recurse -File | Sort-Object FullName)) {
        '{0}  ./{1}' -f (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash, ($f.FullName.Substring($raizN.Length + 1) -replace '\\', '/') }
    [IO.File]::WriteAllLines((Join-Path $raizN 'SHA256SUMS.txt'), [string[]]$lin, (New-Object Text.UTF8Encoding($false)))
    $oc = Join-Path $raizN 'oculto.txt'
    [IO.File]::WriteAllText($oc, 'acrescentado depois do manifesto')
    [IO.File]::SetAttributes($oc, [IO.FileAttributes]::Hidden)
    return $raizN }

$Script:ChecksCopia = @(); $Script:ErroCopia = $null
try {
    if (-not (Test-Path -LiteralPath $Script:TestePacote)) { throw "Test-Pacote.ps1 ausente em $RaizFerramentas" }
    $copia = New-CopiaPacoteMinimo 'pacote-minimo'
    $jsonCopia = Join-Path $Script:H.TmpBase 'test-pacote-copia.json'
    $null = & $Script:ExeFerramenta -NoProfile -ExecutionPolicy Bypass -File $Script:TestePacote -Raiz $copia -VerificarManifesto -VerificarResultados -ArquivoResultado $jsonCopia 2>&1
    if (-not (Test-Path -LiteralPath $jsonCopia)) { throw 'Test-Pacote não gravou o resultado da cópia' }
    $Script:ChecksCopia = @(([IO.File]::ReadAllText($jsonCopia) | ConvertFrom-Json).Verificacoes)
} catch { $Script:ErroCopia = $_.Exception.Message; Write-Host ("      preparação de V6: {0}" -f $Script:ErroCopia) -ForegroundColor Yellow }
function Get-CheckCopia { param([string]$Grupo, [string]$Nome) return @($Script:ChecksCopia | Where-Object { $_.Grupo -eq $Grupo -and $_.Nome -eq $Nome }) }

Test-Caso -Id 'V6.1' -Tipo Reproducao 'Test-Pacote -VerificarManifesto: arquivo OCULTO acrescentado ao pacote reprova (rc4: Get-ChildItem sem -Force não o via)' {
    $oc = @(Get-CheckCopia 'MANIFESTO' 'arquivo listado no manifesto: oculto.txt')
    $ps1 = @(Get-CheckCopia 'MANIFESTO' 'hash confere: Manutencao-Windows.ps1')
    (-not $Script:ErroCopia) -and ($ps1.Count -eq 1) -and ($ps1[0].Resultado -eq 'PASS') -and ($oc.Count -eq 1) -and ($oc[0].Resultado -eq 'FAIL') }

Test-Caso -Id 'V6.2' -Tipo Reproducao 'Test-Pacote -VerificarResultados usa o validador da PRÓPRIA ferramenta: validador permissivo dentro do pacote verificado não aprova relatório inválido (rc4: carregava o do pacote)' {
    $r = @($Script:ChecksCopia | Where-Object { $_.Grupo -eq 'RESULTADOS' -and $_.Resultado -eq 'FAIL' })
    (-not $Script:ErroCopia) -and ($r.Count -gt 0) -and (@($r | Where-Object { "$($_.Nome)" -like 'Invoke-TestesQA-ps51.json*' }).Count -ge 1) }

Test-Caso -Id 'V6.3' -Tipo Regressao 'Test-Pacote: a análise pelo Windows PowerShell 5.1 precisa cobrir TODOS os .ps1 (no PowerShell 7 há verificação explícita; rc4 passava em silêncio se o 5.1 não respondesse)' {
    if ($Script:ErroCopia) { return $false }
    if ($Script:FerramentaCore) {
        $c = @(Get-CheckCopia 'PARSER' 'Windows PowerShell 5.1 analisou todos os .ps1')
        return (($c.Count -eq 1) -and ($c[0].Resultado -eq 'PASS') -and ("$($c[0].Detalhe)" -eq '2 de 2'))
    }
    # sem PowerShell 7: a própria edição 5.1 analisa cada arquivo diretamente
    (@($Script:ChecksCopia | Where-Object { $_.Grupo -eq 'PARSER' }).Count -eq 2) }

Test-Caso -Id 'V6.4' -Tipo Contrato 'Parser: New-Pacote cria o ZIP dentro de try cujo catch remove o ZIP criado por esta execução e cujo finally remove o estágio (rc4: ZIP parcial ficava no destino)' {
    if (-not (Test-Path -LiteralPath $Script:NovoPacote)) { return $false }
    $tk = $null; $er = $null; $ast = [System.Management.Automation.Language.Parser]::ParseFile($Script:NovoPacote, [ref]$tk, [ref]$er)
    $abre = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and "$($n.Member)" -eq 'Open' -and $n.Extent.Text -match '\$zip' -and $n.Extent.Text -match 'CreateNew' }, $true)
    if (-not $abre) { return $false }
    $p = $abre.Parent; $try = $null
    while ($p) { if ($p -is [System.Management.Automation.Language.TryStatementAst] -and $p.CatchClauses.Count -gt 0) { $try = $p; break }; $p = $p.Parent }
    if (-not $try) { return $false }
    $catchTxt = ($try.CatchClauses | ForEach-Object { $_.Body.Extent.Text }) -join "`n"
    $corpo = $try.Body.Extent.Text
    ($catchTxt -match 'Remove-Item\s+-LiteralPath\s+\$zip') -and ($catchTxt -match '\$criouZip') -and ($catchTxt -match '\bthrow\b') -and
    ($null -ne $try.Finally) -and ($try.Finally.Extent.Text -match 'Remove-Item\s+-LiteralPath\s+\$stage') -and
    ($corpo -match 'ExtractToDirectory') -and ($corpo -match 'Test-Pacote\.ps1') }
}

# =============================================================================
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
