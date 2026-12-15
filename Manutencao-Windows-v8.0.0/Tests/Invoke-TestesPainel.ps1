#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da revisão 7.4.0-rc2 — lacunas finais de segurança e painel no console
    (portátil, somente mocks e dados fictícios).

.DESCRIPTION
    Grupos:
      G1  dependências: fonte com erro de processamento nunca é "completa"
          (produtor E consumidor);
      G2  SFC: ordem das transações — transação posterior sem conclusão
          impede sucesso;
      G3  diagnóstico: agregado derivado das fontes e apresentação honesta;
      P   modelo do painel (cenários exigidos; desconhecido nunca vira OK);
      R   renderização pura em 80/100/120 colunas e alturas 24/30/40;
      M   laço do menu: redesenhar = zero consultas; opção 7 = uma rodada;
          opção 12 invalida o painel; despachos 0–14 preservados;
      W   automação (silencioso) e pureza do renderizador (parser).
    Tipos: Reproducao (falha na 7.4.0-rc1 — prova do defeito), Positivo
    (cenário válido continua funcionando), Regressao (contrato novo da rc2;
    na rc1 falha por ausência), Contrato.

.EXAMPLE
    .\Invoke-TestesPainel.ps1
    .\Invoke-TestesPainel.ps1 -ScriptPath ..\..\ref\rc1\...\Manutencao-Windows.ps1 -Grupos G1,G2,G3
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('G1', 'G2', 'G3', 'P', 'R', 'M', 'W'),
    [switch]$Detalhado
)

# "-Grupos G1,G2" chega como UMA string quando a suíte é chamada com -File
$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Painel'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('G1', 'G2', 'G3', 'P', 'R', 'M', 'W') -Solicitados $Grupos   # rc6 — execução filtrada por -Grupos é PARCIAL
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mwpainel'
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
# 7.3.5 — contrato POR RELEASE (cabeçalho da proposta visual): contra o release antigo, o contrato antigo; a partir da 7.3.5, o novo
$Script:Desde735 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.5-cabecalho-proposta'
# 7.3.6 — contrato POR RELEASE nos casos marcados "7.3.6+" (opções 15 e 16 no menu Técnico, duas linhas a mais): até a 7.3.5
# vale o contrato antigo (Test-ReleaseAtualDesde e Get-OpcoesMenuContrato, do Harness)
$Script:Desde736 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.6-rede-impressao'
# 8.0.0 — contrato POR RELEASE nos casos marcados "8.0.0+" (opções 17, 18 e 19: três linhas a mais na coluna única do menu em
# 80 colunas e o título "--- ATENDIMENTO ---"; alturas MEDIDAS na rodada da 8.0.0); até a 7.3.7 vale o contrato acima
$Script:Desde800 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte'
$Script:OpcoesMenuT = @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath)
Write-Host ("Script: {0} | importação: {1} ({2} definições) | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $plano.Definicoes, $PSVersionTable.PSVersion) -ForegroundColor Gray

# Parâmetros do script principal lidos pelas funções
$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
$COMP = $env:COMPUTERNAME
$SID_JOAO = 'S-1-5-21-1-1-1-1005'; $SID_MARIA = 'S-1-5-21-1-1-1-1006'
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }

$Script:RotasCim = @{}
function Set-RotaCim { param([string]$Chave, [scriptblock]$Corpo) $Script:RotasCim[$Chave] = $Corpo }
$Script:MockCim = {
    [CmdletBinding()] param([string]$ClassName, [string]$Filter, [string]$Namespace, [string]$Query)
    $chave = if ($Query) { 'QUERY' } else { $ClassName }
    Add-Chamada "CIM:$chave"
    if ($Script:RotasCim.ContainsKey($chave)) { return (& $Script:RotasCim[$chave] $Filter $Namespace $Query) }
    Register-Violacao 'Get-CimInstance' "classe não roteada: $chave"
    throw "Get-CimInstance não roteado no teste: $chave"
}
function Reset-Cenario {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear(); $Script:RotasCim = @{}
    $Script:Estado.RunId = 'TESTE0000001'; $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.ModulosSolicitados = $null; $Script:Estado.TarefasSolicitadas = @()
    $Script:Estado.PoliticaAtiva = 'Manual'; $Script:Estado.PreparacaoConcluida = $true; $Script:Estado.Seguranca = $null; $Script:Estado.Hora = $null
    foreach ($k in @('DiagnosticoTentativa', 'SolicitacaoUEFI')) { if ($Script:Estado.Contains($k)) { $Script:Estado[$k] = $null } }
    if ($Script:Estado.Contains('DiagnosticoRodadas')) { $Script:Estado.DiagnosticoRodadas = 0 }
    $Script:Modulos = [ordered]@{}; $Script:ModulosDetalhe = [ordered]@{}
    foreach ($k in @($Script:Stats.Keys)) { $Script:Stats[$k] = 0 }
    $Script:Config = Get-DefaultConfig
    $Script:Ambiente = [pscustomobject]@{
        Administrador = $true; UsuarioSID = 'S-1-5-21-9-9-9-1001'; Usuario = 'tester'; Sessoes = @(); SessoesCompleto = $true
        PartOfDomain = $false; PapelMaquina = 1; PapelMaquinaTexto = 'Estação'; Computador = 'PC-TESTE'; PerfilAmbiente = 'Teste'
        SO = 'Windows'; Versao = '10.0'; Build = 26100; Arquitetura = '64 bits'; Geracao = 'Windows 11'; TipoIngresso = 'Workgroup'
    }
    $Script:Estado.LogFile = $Script:FixturaLog
    $Script:Silencioso = $true; $Script:NaoPausar = $true
    Set-Mock 'Get-CimInstance' $Script:MockCim
    Set-Mock 'Test-Administrator' { return $true }
}
# Saída de console (Write-Host = fluxo de informação 6) remontada em LINHAS:
# segmentos com -NoNewline são concatenados até a quebra de linha.
# 7.7 — a saída é verificada como OBJETOS (Tests\TelaObjetos.ps1): as linhas entregues ao Write-LinhasTela (segmentos
# {T, C}) e cada Write-Host direto como registro (texto, cor). Nada é remontado em texto de console.
. (Join-Path $raizTestes 'TelaObjetos.ps1')
function Get-SaidaObjetos { param([scriptblock]$Bloco, [switch]$ManterSilencioso)
    $Script:LinhasCapturadas = New-Object System.Collections.ArrayList
    Set-Mock 'Write-LinhasTela' { param($Linhas) foreach ($x in @($Linhas)) { [void]$Script:LinhasCapturadas.Add($x) } }
    $reg = @()
    try { $reg = @(Get-RegistrosConsole -ManterSilencioso:$ManterSilencioso $Bloco) } finally { Reset-Mock 'Write-LinhasTela'; $Script:Silencioso = $true }
    return [pscustomobject]@{ Linhas = @($Script:LinhasCapturadas); Registros = $reg } }
function Get-QtdComSegmento { param($Saida, [string]$Padrao) @(@($Saida.Linhas) | Where-Object { @(Find-SegmentoTela -Linhas @(, $_) -Padrao $Padrao).Count }).Count + @(Find-RegistroConsole -Registros $Saida.Registros -Padrao $Padrao).Count }
function Test-LinhaComUteis { param($Linhas, [string[]]$Padroes) foreach ($l in @($Linhas)) { $u = @(Get-TextosSegmentosUteis $l); $k = 0; foreach ($x in $u) { if ($k -lt $Padroes.Count -and $x -cmatch $Padroes[$k]) { $k++ } }; if ($k -eq $Padroes.Count) { return $true } }; return $false }
# =============================================================================
if (Test-Grupo 'G1') {
Write-Host ''; Write-Host '=== G1 — DEPENDÊNCIAS: FONTE COM ERRO NUNCA É COMPLETA ===' -ForegroundColor Cyan
function Set-FontesDeps {
    param([object[]]$Servicos = @(), [object[]]$TarefasAgendadas = @(), [switch]$SemCmdletTarefas, [string]$ErroTarefas, [string]$ErroServicos, [string[]]$PrincipaisQuebrados = @())
    $Script:FS = @($Servicos); $Script:FT = @($TarefasAgendadas); $Script:ErrT = $ErroTarefas; $Script:ErrS = $ErroServicos; $Script:SemT = [bool]$SemCmdletTarefas
    $Script:Quebrados = @($PrincipaisQuebrados)
    Set-RotaCim 'Win32_Service' { param($f) if ($Script:ErrS) { throw $Script:ErrS }; return $Script:FS }
    Set-Mock 'Get-ScheduledTask' { [CmdletBinding()] param($TaskPath, $TaskName) Add-Chamada 'Get-ScheduledTask'; if ($Script:ErrT) { throw (New-Object System.UnauthorizedAccessException($Script:ErrT)) }; return $Script:FT }
    Set-Mock 'Test-ComandoDisponivel' { param([string]$Nome) if ($Nome -eq 'Get-ScheduledTask' -and $Script:SemT) { return $false }; return $true }
    $Script:Principais = @{ "$COMP\joao" = @($SID_JOAO); 'joao' = @($SID_JOAO); "$COMP\maria" = @($SID_MARIA); 'maria' = @($SID_MARIA); 'SISTEMA' = @('S-1-5-18') }
    Set-Mock 'Resolve-PrincipalParaSid' { [CmdletBinding()] param($Principal)
        Add-Chamada ("Resolver:{0}" -f $Principal.Nome)
        # exceção INESPERADA durante a resolução/processamento de um principal
        if ($Script:Quebrados -contains $Principal.Nome) { throw (New-Object System.InvalidOperationException("falha simulada ao resolver '$($Principal.Nome)'")) }
        $tent = switch ($Principal.Escopo) { 'Local' { @("$($Principal.Dominio)\$($Principal.Nome)") } 'Dominio' { @("$($Principal.Dominio)\$($Principal.Nome)") } default { @("$env:COMPUTERNAME\$($Principal.Nome)", $Principal.Nome) } }
        $s = @(); foreach ($n in $tent) { if ($Script:Principais.ContainsKey($n)) { $s += $Script:Principais[$n] } }
        $s = @($s | Select-Object -Unique)
        [pscustomobject]@{ Sids = $s; Resolvido = ($s.Count -gt 0); Erros = @() } }
}
function New-Tarefa { param([string]$U, [string]$Nome = 'T1') [pscustomobject]@{ TaskPath = '\'; TaskName = $Nome; Principal = [pscustomobject]@{ UserId = $U; GroupId = $null; LogonType = 'Password' } } }
function New-Servico { param([string]$Nome, [string]$Conta) [pscustomobject]@{ Name = $Nome; StartName = $Conta } }
function Get-MotivosDep { param($Deps, [string]$Sid = $SID_JOAO, [string]$Tipo = 'Local') @(Get-BloqueioDependencia -Dependencias $Deps -Sid $Sid -Tipo $Tipo) }
function Test-TemFonte { param([string[]]$Motivos) return [bool](@($Motivos | Where-Object { $_ -like '*DEPENDENCIA_FONTE*' }).Count -gt 0) }

# Cenário exigido: consulta de serviços devolve UM serviço; o processamento
# lança exceção; a consulta de tarefas é bem-sucedida e vazia.
Reset-Cenario; Set-FontesDeps -Servicos @((New-Servico 'SvcQuebra' 'CORP\quebra')) -TarefasAgendadas @() -PrincipaisQuebrados @('quebra')
$dParcial = Get-DependenciasDeContas
Test-Caso -Id 'G1.1' -Tipo Reproducao 'Erro no processamento de um serviço => inventário NÃO completo' { -not $dParcial.Completo }
Test-Caso -Id 'G1.2' -Tipo Reproducao 'Erro no processamento de um serviço => Get-BloqueioDependencia devolve [DEPENDENCIA_FONTE]' { Test-TemFonte (Get-MotivosDep $dParcial) }
Test-Caso -Id 'G1.3' -Tipo Reproducao 'Fonte interrompida no processamento fica Consultada=false, com o erro registrado' {
    ($dParcial.Fontes.Servicos.Consultada -eq $false) -and ([bool]$dParcial.Fontes.Servicos.Erro) -and ((Get-Chamadas 'Resolver:quebra') -eq 1) }
Test-Caso -Id 'G1.4' -Tipo Reproducao 'Ponta a ponta: Test-ProtectedUser recusa a conta com inventário parcial ([DEPENDENCIA_FONTE])' {
    $dir = Join-Path $Script:H.TmpBase 'Users\joao'; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $perfil = [pscustomobject]@{ SID = $SID_JOAO; LocalPath = $dir; Loaded = $false; Special = $false; LastUseTime = (Get-Date).AddDays(-400) }
    $contas = @{ $SID_JOAO = [pscustomobject]@{ Nome = 'joao'; Desabilitada = $false; Bloqueada = $false; LastLogon = (Get-Date).AddDays(-400) } }
    $uso = [pscustomobject]@{ TemFonteConfiavel = $true; DataConservadora = (Get-Date).AddDays(-400); DiasInatividade = 400; DiasInatividadeExato = 400.0; FonteConfiavel = 'teste' }
    $adm = [pscustomobject]@{ Sids = @(); SidsGrupos = @(); Confiavel = $true; AninhadosCompletos = $true }
    $cod = @(Get-CodigosMotivo (Test-ProtectedUser -Perfil $perfil -Admins $adm -ContasLocais $contas -MachineSid 'S-1-5-21-1-1-1' -Uso $uso -Dias 365 -Politica 'Manual' -Dependencias $dParcial))
    $cod -contains 'DEPENDENCIA_FONTE' }
# Consumidor isolado: produtor antigo (rc1) que marcou Consultada cedo demais
$dRc1 = [pscustomobject]@{ PorSid = @{}; NaoResolvidos = @(); Completo = $true; Mapa = @{}
    Fontes = [ordered]@{ Servicos = [pscustomobject]@{ Nome = 'Servicos'; Disponivel = $true; Consultada = $true; Itens = 1; Erro = 'Win32_Service: falha no processamento' }
                         Tarefas  = [pscustomobject]@{ Nome = 'Tarefas'; Disponivel = $true; Consultada = $true; Itens = 0; Erro = $null } } }
Test-Caso -Id 'G1.5' -Tipo Reproducao 'Consumidor: Consultada=true COM Erro registrado bloqueia ([DEPENDENCIA_FONTE])' { Test-TemFonte (Get-MotivosDep $dRc1) }
Test-Caso -Id 'G1.6' -Tipo Reproducao 'Consumidor: inventário sem nenhuma fonte bloqueia' {
    Test-TemFonte (Get-MotivosDep ([pscustomobject]@{ PorSid = @{}; NaoResolvidos = @(); Completo = $true; Mapa = @{}; Fontes = [ordered]@{} })) }
Reset-Cenario; Set-FontesDeps -Servicos @() -TarefasAgendadas @((New-Tarefa 'quebra' 'TQ')) -PrincipaisQuebrados @('quebra')
$dTar = Get-DependenciasDeContas
Test-Caso -Id 'G1.7' -Tipo Reproducao 'Erro no processamento de uma TAREFA => incompleto e bloqueado' { (-not $dTar.Completo) -and ($dTar.Fontes.Tarefas.Consultada -eq $false) -and (Test-TemFonte (Get-MotivosDep $dTar)) }
Reset-Cenario; Set-FontesDeps -SemCmdletTarefas
$d = Get-DependenciasDeContas
Test-Caso -Id 'G1.8' -Tipo Positivo 'Comando Get-ScheduledTask indisponível => incompleto e bloqueado' { (-not $d.Completo) -and (Test-TemFonte (Get-MotivosDep $d)) -and ((Get-Chamadas 'Get-ScheduledTask') -eq 0) }
Reset-Cenario; Set-FontesDeps -ErroTarefas 'Acesso negado.'
$d = Get-DependenciasDeContas
Test-Caso -Id 'G1.9' -Tipo Positivo 'Acesso negado às tarefas => incompleto, bloqueado, erro registrado' { (-not $d.Completo) -and (Test-TemFonte (Get-MotivosDep $d)) -and ([bool]$d.Fontes.Tarefas.Erro) }
Reset-Cenario; Set-FontesDeps
$d = Get-DependenciasDeContas
Test-Caso -Id 'G1.10' -Tipo Positivo 'Consulta vazia bem-sucedida => completa e SEM bloqueio' { $d.Completo -and (@(Get-MotivosDep $d).Count -eq 0) -and $d.Fontes.Servicos.Consultada -and $d.Fontes.Tarefas.Consultada }
Reset-Cenario; Set-FontesDeps -TarefasAgendadas @((New-Tarefa $SID_JOAO 'TJ'))
$d = Get-DependenciasDeContas
Test-Caso -Id 'G1.11' -Tipo Positivo 'Dependência resolvida por SID: bloqueia só o dono ([DEPENDENCIA]); inventário completo' {
    $mj = @(Get-MotivosDep $d -Sid $SID_JOAO); $mm = @(Get-MotivosDep $d -Sid $SID_MARIA)
    $d.Completo -and (@($mj | Where-Object { $_ -like '`[DEPENDENCIA`]*' }).Count -eq 1) -and ($mm.Count -eq 0) }
Reset-Cenario; Set-FontesDeps -Servicos @((New-Servico 'SvcMaria' "$COMP\maria"), (New-Servico 'SvcQuebra' 'CORP\quebra')) -PrincipaisQuebrados @('quebra')
$d = Get-DependenciasDeContas
Test-Caso -Id 'G1.12' -Tipo Regressao 'Dependência registrada antes da exceção é mantida E todas as contas ficam bloqueadas pela fonte' {
    $d.PorSid.ContainsKey($SID_MARIA) -and (Test-TemFonte (Get-MotivosDep $d -Sid $SID_JOAO)) -and ("$($d.Fontes.Servicos.Erro)" -match 'SvcQuebra') }
}

# =============================================================================
if (Test-Grupo 'G2') {
Write-Host ''; Write-Host '=== G2 — SFC: ORDEM DAS TRANSAÇÕES ===' -ForegroundColor Cyan
Reset-Cenario
$desde = [datetime]'2026-09-25 10:00:00'
function L { param([string]$Hora, [string]$Texto) "2026-09-25 $Hora, Info                  CSI    00000001 [SR] $Texto" }
$lote = { param($h1, $h2) @((L $h1 'Verifying 100 components'), (L $h1 'Beginning Verify and Repair transaction'), (L $h2 'Verify complete')) }
Test-Caso -Id 'G2.1' -Tipo Reproducao 'Código 0 + [início, Verify complete, NOVO início sem conclusão] => NÃO é CONCLUÍDO' {
    $r = Get-ResultadoSfc -Codigo 0 -LinhasCbs @((L '10:00:05' 'Beginning Verify and Repair transaction'), (L '10:05:00' 'Verify complete'), (L '10:06:00' 'Beginning Verify and Repair transaction')) -Desde $desde
    ($r.Status -ne 'CONCLUÍDO') -and (-not $r.Realizado) }
Test-Caso -Id 'G2.2' -Tipo Reproducao 'Mesmo cenário: resultado PARCIAL/VerificacaoIncompleta (nunca SemViolacoes)' {
    $r = Get-ResultadoSfc -Codigo 0 -LinhasCbs @((L '10:00:05' 'Beginning Verify and Repair transaction'), (L '10:05:00' 'Verify complete'), (L '10:06:00' 'Beginning Verify and Repair transaction')) -Desde $desde
    ($r.Status -eq 'PARCIAL') -and ($r.Resultado -eq 'VerificacaoIncompleta') }
Test-Caso -Id 'G2.3' -Tipo Reproducao 'Lote posterior aberto por "Verifying N components" sem conclusão => NÃO é CONCLUÍDO' {
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs (@(& $lote '10:00:05' '10:04:00') + @((L '10:04:01' 'Verifying 100 components'))) -Desde $desde).Status -ne 'CONCLUÍDO' }
Test-Caso -Id 'G2.4' -Tipo Reproducao 'Reparo registrado + transação posterior sem conclusão => NÃO é CONCLUÍDO/Corrigido' {
    $ls = @((L '10:00:05' 'Beginning Verify and Repair transaction'), (L '10:02:00' 'Repairing corrupted file \??\C:\Windows\x.dll from store'), (L '10:03:00' 'Verify complete'), (L '10:04:00' 'Beginning Verify and Repair transaction'))
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs $ls -Desde $desde).Status -ne 'CONCLUÍDO' }
Test-Caso -Id 'G2.5' -Tipo Reproducao 'Formato com contador hexadecimal ("Verifying 100 (0x64) components") abre transação' {
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs (@(& $lote '10:00:05' '10:04:00') + @((L '10:04:01' 'Verifying 100 (0x0000000000000064) components'))) -Desde $desde).Status -ne 'CONCLUÍDO' }
Test-Caso -Id 'G2.6' -Tipo Positivo 'Vários lotes completos + encerramento (Repair complete), código 0 => CONCLUÍDO/SemViolacoes' {
    $ls = @(& $lote '10:00:05' '10:01:00') + @(& $lote '10:01:01' '10:02:00') + @(& $lote '10:02:01' '10:03:00') +
          @((L '10:03:01' 'Repairing 0 components'), (L '10:03:01' 'Beginning Verify and Repair transaction'), (L '10:03:02' 'Verify complete'),
            (L '10:03:03' 'Repairing 0 components'), (L '10:03:03' 'Beginning Verify and Repair transaction'), (L '10:03:04' 'Repair complete'))
    $r = Get-ResultadoSfc -Codigo 0 -LinhasCbs $ls -Desde $desde; ($r.Status -eq 'CONCLUÍDO') -and ($r.Resultado -eq 'SemViolacoes') -and $r.Realizado }
Test-Caso -Id 'G2.7' -Tipo Positivo '"Verifying N components" + "Beginning..." no MESMO lote são uma transação só' {
    $r = Get-ResultadoSfc -Codigo 0 -LinhasCbs (& $lote '10:00:05' '10:09:00') -Desde $desde; ($r.Status -eq 'CONCLUÍDO') -and ($r.Resultado -eq 'SemViolacoes') }
Test-Caso -Id 'G2.8' -Tipo Positivo 'Reparo concluído e última transação fechada => CONCLUÍDO/Corrigido' {
    $ls = @((L '10:00:05' 'Beginning Verify and Repair transaction'), (L '10:02:00' 'Repairing corrupted file \??\C:\Windows\x.dll from store'), (L '10:03:00' 'Verify complete'))
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs $ls -Desde $desde).Resultado -eq 'Corrigido' }
Test-Caso -Id 'G2.9' -Tipo Positivo '"Cannot repair" num lote anterior continua CorrupcaoNaoCorrigida mesmo com lotes limpos depois' {
    $ls = @((L '10:00:05' 'Beginning Verify and Repair transaction'), (L '10:01:00' 'Cannot repair member file [l:10]"x.dll"'), (L '10:02:00' 'Verify complete')) + @(& $lote '10:02:01' '10:03:00')
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs $ls -Desde $desde).Resultado -eq 'CorrupcaoNaoCorrigida' }
Test-Caso -Id 'G2.10' -Tipo Positivo 'Conclusão órfã (sem início) não prova nada: só "Verify complete" => não é CONCLUÍDO' {
    (Get-ResultadoSfc -Codigo 0 -LinhasCbs @((L '10:02:00' 'Verify complete')) -Desde $desde).Status -ne 'CONCLUÍDO' }
Test-Caso -Id 'G2.11' -Tipo Regressao 'Evidências registram contagem de transações e última transação aberta' {
    $r = Get-ResultadoSfc -Codigo 0 -LinhasCbs @((L '10:00:05' 'Beginning Verify and Repair transaction'), (L '10:05:00' 'Verify complete'), (L '10:06:00' 'Beginning Verify and Repair transaction')) -Desde $desde
    (@($r.Evidencias) -contains 'transações [SR]: 2') -and (@($r.Evidencias) -contains 'última transação sem encerramento: True') }
}

# =============================================================================
if (Test-Grupo 'G3') {
Write-Host ''; Write-Host '=== G3 — DIAGNÓSTICO: AGREGADO DERIVADO DAS FONTES ===' -ForegroundColor Cyan
function Set-MocksColeta {
    param($TPM, $SecureBoot, $Uefi, [switch]$DiscoFalha, [switch]$UefiLanca)
    $Script:MTpm = $TPM; $Script:MSb = $SecureBoot; $Script:MUefi = $Uefi; $Script:MUefiLanca = [bool]$UefiLanca
    Set-Mock 'Test-TPM' { Add-Chamada 'Coleta:TPM'; return $Script:MTpm }
    Set-Mock 'Test-SecureBoot' { Add-Chamada 'Coleta:SecureBoot'; return $Script:MSb }
    Set-Mock 'Get-InventarioCertificadosUEFI' { Add-Chamada 'Coleta:UEFI'; if ($Script:MUefiLanca) { throw 'tempo esgotado (simulado)' }; return $Script:MUefi }
    $Script:MDiscoFalha = [bool]$DiscoFalha
    Set-RotaCim 'Win32_LogicalDisk' { param($f) if ($Script:MDiscoFalha) { throw (New-Object System.UnauthorizedAccessException('negado')) }; return [pscustomobject]@{ DeviceID = 'C:'; Size = [double]200GB; FreeSpace = [double]82GB } }
}
Reset-Cenario; Set-MocksColeta -TPM (New-FixturaTPM 'Falhou') -SecureBoot (New-FixturaSecureBoot 'Ativo') -Uefi (New-FixturaUEFI -Status 'Updated')
$saidaG3 = Get-SaidaObjetos { $null = Start-SystemDiagnostics -Forcar -Origem 'Menu' }   # 7.7 — objetos
Test-Caso -Id 'G3.1' -Tipo Reproducao 'Fonte TPM com falha => módulo Diagnóstico NÃO é CONCLUÍDO nem Realizado' {
    ($Script:Modulos['Diagnóstico'] -ne 'CONCLUÍDO') -and ($Script:ModulosDetalhe['Diagnóstico'].Realizado -eq $false) }
Test-Caso -Id 'G3.2' -Tipo Reproducao 'Saída não afirma "consulta realizada" para a fonte que falhou' {
    # 7.7 — sobre os OBJETOS: linhas (segmentos) e registros de console que citam o TPM
    $tpmLinhas = @(@($saidaG3.Linhas) | Where-Object { @(Find-SegmentoTela -Linhas @(, $_) -Padrao '\bTPM\b').Count })
    $tpmReg = @(Find-RegistroConsole -Registros $saidaG3.Registros -Padrao '\bTPM\b')
    (($tpmLinhas.Count + $tpmReg.Count) -ge 1) -and (@($tpmLinhas | Where-Object { @(Find-SegmentoTela -Linhas @(, $_) -Padrao '(?i)consulta realizada').Count }).Count -eq 0) -and (@($tpmReg | Where-Object { $_.Texto -match 'consulta realizada' }).Count -eq 0) }
Test-Caso -Id 'G3.3' -Tipo Regressao 'Agregado PARCIAL cita a fonte pendente e a saída mostra "Não foi possível verificar"' {
    ($Script:Modulos['Diagnóstico'] -eq 'PARCIAL') -and ("$($Script:ModulosDetalhe['Diagnóstico'].Motivo)" -match 'TPM') -and (Test-LinhaComUteis $saidaG3.Linhas @('^TPM', '(?i)Não foi possível verificar')) }   # 7.7 — segmentos da linha do TPM, em ordem
Reset-Cenario; Set-MocksColeta -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Ativo') -Uefi (New-FixturaUEFI -Status 'Updated')
$null = Start-SystemDiagnostics -Forcar -Origem 'Menu'
Test-Caso -Id 'G3.4' -Tipo Positivo 'Todas as fontes consultadas => Diagnóstico CONCLUÍDO e Realizado' {
    ($Script:Modulos['Diagnóstico'] -eq 'CONCLUÍDO') -and ($Script:ModulosDetalhe['Diagnóstico'].Realizado -eq $true) }
Test-Caso -Id 'G3.5' -Tipo Regressao 'Metadados: ColetadoEmUtc (UTC), ColetadoEmSeg, Origem, Rodada=1, estado por fonte' {
    $s = $Script:Estado.Seguranca
    ($s.ColetadoEmUtc.Kind -eq [DateTimeKind]::Utc) -and ($s.ColetadoEmSeg -is [double]) -and ($s.Origem -eq 'Menu') -and ($s.Rodada -eq 1) -and
    ($s.Fontes.TPM.Estado -eq 'Consultada') -and ($s.Fontes.CertificadosUEFI.Estado -eq 'Consultada') -and ($s.Completo -eq $true) }
Reset-Cenario; Set-MocksColeta -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Desativado') -Uefi (New-FixturaUEFI -Status 'NotStarted')
$saidaSb = Get-SaidaObjetos { $null = Start-SystemDiagnostics -Forcar -Origem 'Menu' }   # 7.7 — objetos
Test-Caso -Id 'G3.6' -Tipo Regressao 'Consulta completa de equipamento NÃO conforme: agregado CONCLUÍDO (execução) e item [AVISO] (conformidade)' {
    ($Script:Modulos['Diagnóstico'] -eq 'CONCLUÍDO') -and ($Script:ModulosDetalhe['Secure Boot'].Resultado -eq 'Desativado') -and
    # 7.8 — ordem da proposta HTML: item, depois o estado; [OK] proibido em qualquer ordem
    (@(@($saidaSb.Linhas) | Where-Object { Test-LinhaComUteis @(, $_) @('^Secure Boot', '^\[AVISO\]$', 'Desativado') }).Count -eq 1) -and (@(@($saidaSb.Linhas) | Where-Object { (Test-LinhaComUteis @(, $_) @('^\[OK\]$', '^Secure Boot')) -or (Test-LinhaComUteis @(, $_) @('^Secure Boot', '^\[OK\]$')) }).Count -eq 0) }   # 7.7 — segmentos em ordem
Reset-Cenario; Set-MocksColeta -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Ativo') -Uefi (New-FixturaUEFI -Status 'Updated') -DiscoFalha
$null = Start-SystemDiagnostics -Forcar -Origem 'Menu'
Test-Caso -Id 'G3.7' -Tipo Regressao 'Falha do disco (complementar) é registrada na fonte, sem tornar a segurança incompleta' {
    ($Script:Estado.Seguranca.Fontes.Disco.Estado -eq 'Falhou') -and ($Script:Modulos['Diagnóstico'] -eq 'CONCLUÍDO') }
Reset-Cenario; Set-MocksColeta -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Ativo') -Uefi (New-FixturaUEFI -Status 'Updated')
$null = Start-SystemDiagnostics -Forcar -Origem 'Preparacao'
$anterior = $Script:Estado.Seguranca
Set-MocksColeta -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Ativo') -Uefi $null -UefiLanca
Invoke-ComProtecao { $null = Start-SystemDiagnostics -Forcar -Origem 'Menu' } 'Diagnóstico'
Test-Caso -Id 'G3.8' -Tipo Regressao 'Exceção na coleta: dados anteriores preservados, tentativa registrada como NÃO concluída, módulo FALHOU' {
    ([object]::ReferenceEquals($Script:Estado.Seguranca, $anterior)) -and ($Script:Estado.DiagnosticoTentativa.Concluida -eq $false) -and
    ([bool]$Script:Estado.DiagnosticoTentativa.Erro) -and ($Script:Modulos['Diagnóstico'] -eq 'FALHOU') }
Test-Caso -Id 'G3.9' -Tipo Regressao 'Painel depois da falha: título "FALHOU" e dados identificados como da consulta anterior' {
    $p = Get-ModeloPainelAtual; ($p.Estado -eq 'FalhaAtualizacao') -and ($p.Status -match 'FALHOU') -and ($p.Status -match 'dados de') }
Test-Caso -Id 'G3.10' -Tipo Contrato 'Opção 7 / diagnóstico nunca toca escrita UEFI (Set-ItemProperty, Start-ScheduledTask = 0)' {
    ((Get-Chamadas 'MUT:*') -eq 0) }
Reset-Cenario; Set-MocksColeta -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Ativo') -Uefi (New-FixturaUEFI -Status 'Updated')
Test-Caso -Id 'G3.11' -Tipo Regressao 'Fora da opção 7 (preparação, interface doméstica) o resumo do painel continua sendo impresso; -SemResumo o omite' {
    if (-not (Test-FuncaoExiste 'Get-ModeloPainel')) { return $false }
    $com = Get-SaidaObjetos { $null = Start-SystemDiagnostics -Forcar -Origem 'Preparacao' }   # 7.7 — objetos
    $sem = Get-SaidaObjetos { $null = Start-SystemDiagnostics -Forcar -Origem 'Menu' -SemResumo }
    # 7.8 — título da proposta HTML ("Segurança do dispositivo"); 7.3.5+ — "Segurança do sistema" (proposta visual do cabeçalho)
    $tit = if ($Script:Desde735) { '(?i)SEGURANÇA DO SISTEMA' } else { '(?i)SEGURANÇA DO DISPOSITIVO' }
    ((Get-QtdComSegmento $com $tit) -eq 1) -and ((Get-QtdComSegmento $sem $tit) -eq 0) }
}

# =============================================================================
if (Test-Grupo 'P') {
Write-Host ''; Write-Host '=== P — MODELO DO PAINEL (CENÁRIOS FICTÍCIOS) ===' -ForegroundColor Cyan
Reset-Cenario
$Script:Fx = @{}
if (Test-FuncaoExiste 'Get-FontesDiagnostico') { foreach ($f in (Get-FixturasPainel)) { $Script:Fx[$f.Nome] = $f } }
function Get-ModeloFx { param([string]$Nome)
    $f = $Script:Fx[$Nome]
    Get-ModeloPainel -Seguranca $f.Seguranca -Tentativa $f.Tentativa -SolicitacaoUEFI $f.SolicitacaoUEFI -Hora $f.Hora -Administrador $f.Administrador -VerificacaoInicial $f.VerificacaoInicial -AgoraSeg $f.AgoraSeg }
function Get-Item3 { param($M, [string]$Chave) @($M.Itens | Where-Object { $_.Chave -eq $Chave })[0] }
Test-Caso -Id 'P1' -Tipo Regressao 'Todos conformes: três [OK] e título neutro com a idade' {
    $m = Get-ModeloFx 'TodosConformes'; (@($m.Itens | Where-Object { $_.Nivel -eq 'Conforme' }).Count -eq 3) -and ($m.Estado -eq 'Recente') -and ($m.Status -match 'há 3 min') }
Test-Caso -Id 'P2' -Tipo Regressao 'TPM não pronto: [AVISO] "NÃO pronto" (nunca OK)' { $i = Get-Item3 (Get-ModeloFx 'TpmNaoPronto') 'TPM'; ($i.Nivel -eq 'Atencao') -and ($i.Texto -match 'NÃO pronto') }
Test-Caso -Id 'P3' -Tipo Regressao 'Secure Boot desativado: [AVISO] "Desativado"; certificados não iniciados' {
    $m = Get-ModeloFx 'SecureBootDesativado'; ((Get-Item3 $m 'SecureBoot').Texto -eq 'Desativado') -and ((Get-Item3 $m 'SecureBoot').Nivel -eq 'Atencao') -and ((Get-Item3 $m 'CertificadosUEFI').Nivel -eq 'Atencao') }
# rc7: texto da proposta visual ("Aguardando reinício", caixa normal) — a palavra continua obrigatória
Test-Caso -Id 'P4' -Tipo Regressao 'UEFI aguardando reinício: [PENDENTE] com "reinício" (7.3.5+: [ATENÇÃO], como na proposta visual)' { $i = Get-Item3 (Get-ModeloFx 'UefiAguardandoReinicio') 'CertificadosUEFI'; ($i.Nivel -eq 'Pendente') -and ($i.Marcador -eq $(if ($Script:Desde735) { '[ATENÇÃO]' } else { '[PENDENTE]' })) -and ($i.Texto -cmatch '^Aguardando reinício') }
Test-Caso -Id 'P5' -Tipo Regressao 'Gerenciado por política: pendente e "gerenciado por política"' { $i = Get-Item3 (Get-ModeloFx 'GerenciadoPorPolitica') 'CertificadosUEFI'; ($i.Nivel -eq 'Pendente') -and ($i.Texto -match 'política') }
# rc3 (contrato QA): consulta não realizada/acesso negado é [SEM DADO], não [FALHA].
Test-Caso -Id 'P6' -Tipo Regressao 'Acesso negado: "Não foi possível verificar" ([SEM DADO]), título INCOMPLETA, nenhum OK' {
    $m = Get-ModeloFx 'AcessoNegado'
    ((Get-Item3 $m 'TPM').Texto -match 'Não foi possível verificar') -and ((Get-Item3 $m 'SecureBoot').Texto -match 'acesso negado') -and
    ((Get-Item3 $m 'CertificadosUEFI').Nivel -eq 'SemDado') -and ($m.Estado -eq 'Incompleta') -and ($m.Status -match 'INCOMPLETA') -and (@($m.Itens | Where-Object { $_.Nivel -eq 'Conforme' }).Count -eq 0) }
Test-Caso -Id 'P7' -Tipo Regressao 'Cache ausente: "Não consultado — opção 7" nos três itens; verificação inicial desativada no título' {
    $m = Get-ModeloFx 'CacheAusente'; (@($m.Itens | Where-Object { $_.Nivel -eq 'NaoConsultado' -and $_.Texto -eq 'Não consultado — opção 7' }).Count -eq 3) -and ($m.Status -match 'desativada') }
Test-Caso -Id 'P8' -Tipo Regressao 'Cache antigo (3 h): título "ANTIGA" com a idade' { $m = Get-ModeloFx 'CacheAntigo'; ($m.Estado -eq 'Antiga') -and ($m.Status -cmatch 'ANTIGA') -and ($m.Status -match 'há 3 h') }
Test-Caso -Id 'P9' -Tipo Regressao 'Atualização que falhou: título "FALHOU — dados de ..."; dados NÃO aparecem como recentes' {
    $m = Get-ModeloFx 'FalhaAtualizacao'; ($m.Estado -eq 'FalhaAtualizacao') -and ($m.StatusNivel -eq 'SemDado') -and ($m.Status -match 'FALHOU') -and ($m.Status -match 'dados de') }
Test-Caso -Id 'P10' -Tipo Regressao 'Após opção 12 (solicitação registrada depois da coleta): item UEFI [PENDENTE] "não confirmado", nunca OK' {
    $i = Get-Item3 (Get-ModeloFx 'AposOpcao12') 'CertificadosUEFI'; ($i.Nivel -eq 'Pendente') -and ($i.Texto -match 'não confirmado') }
Test-Caso -Id 'P11' -Tipo Regressao 'Solicitação ANTERIOR à coleta não invalida o item (a nova consulta vale)' {
    $f = $Script:Fx['AposOpcao12']; $sol = [pscustomobject]@{ TentadaEmUtc = $f.Seguranca.ColetadoEmUtc.AddMinutes(-5); TentadaEmSeg = $f.Seguranca.ColetadoEmSeg - 300; Registrada = $true; Resultado = 'NaoIniciado' }
    $m = Get-ModeloPainel -Seguranca $f.Seguranca -SolicitacaoUEFI $sol -Hora $f.Hora -Administrador $true -AgoraSeg $f.AgoraSeg
    (Get-Item3 $m 'CertificadosUEFI').Texto -match 'não iniciada' }
Test-Caso -Id 'P12' -Tipo Contrato 'Desconhecido NUNCA vira OK: varredura de resultados reais, vazios e inventados' {
    $viol = 0
    $tpmRes = @('Conforme', 'ConsultaFalhou', 'Ausente', 'VersaoNaoConforme', 'NaoPronto', 'PresenteVersaoDesconhecida', 'Indeterminado', '', 'Xyz', $null)
    $sbRes = @('Ativo', 'Desativado', 'NaoSuportado', 'SemPrivilegio', 'ConsultaFalhou', '', 'Talvez', $null)
    $uefiRes = @('Atualizado', 'PendenteReinicio', 'EmAndamento', 'NaoIniciado', 'MigracaoIncompleta', 'BloqueadoBitLocker', 'BloqueadoFirmware', 'KEKOEMAusente', 'BloqueadoPreRequisito', 'Erro', 'Indeterminado', '', 'Novo2027', $null)
    # os três itens são independentes: cada índice combina um valor de cada lista
    foreach ($cr in @($true, $false, $null)) { foreach ($cf in @($true, $false, $null)) {
        for ($k = 0; $k -lt $uefiRes.Count; $k++) { $rt = $tpmRes[$k % $tpmRes.Count]; $rs = $sbRes[$k % $sbRes.Count]; $ru = $uefiRes[$k]
            $seg =[pscustomobject]@{ TPM = [pscustomobject]@{ ConsultaRealizada = $cr; Resultado = $rt; Conforme = $cf; Presente = $cf; Versao = '2.0'; Habilitado = $null; Ativado = $null; Pronto = $null }
                                      SecureBoot = [pscustomobject]@{ ConsultaRealizada = $cr; Resultado = $rs; Ativo = $cf }
                                      CertificadosUEFI = [pscustomobject]@{ ConsultaRealizada = $cr; Estado = [pscustomobject]@{ Resultado = $ru; Conforme = $cf; GerenciadoPorPolitica = $false } }
                                      ColetadoEmSeg = 10.0; ColetadoEmUtc = [datetime]::UtcNow; Completo = $true }
            $m = Get-ModeloPainel -Seguranca $seg -Administrador $true -AgoraSeg 20
            $ok = @($m.Itens | Where-Object { $_.Nivel -eq 'Conforme' })
            foreach ($i in $ok) {
                $valido = ($cr -eq $true) -and ($cf -eq $true) -and ((($i.Chave -eq 'TPM') -and ($rt -eq 'Conforme')) -or (($i.Chave -eq 'SecureBoot') -and ($rs -eq 'Ativo')) -or (($i.Chave -eq 'CertificadosUEFI') -and ($ru -eq 'Atualizado')))
                if (-not $valido) { $viol++ }
            }
        }
    } }
    $viol -eq 0 }
Test-Caso -Id 'P13' -Tipo Contrato 'Agregado parcial nunca é exibido como concluído: Completo=false => título INCOMPLETA (ou ANTIGA/FALHOU)' {
    $f = $Script:Fx['TodosConformes']; $s = $f.Seguranca.PSObject.Copy(); $s.Completo = $false
    $m = Get-ModeloPainel -Seguranca $s -Hora $f.Hora -Administrador $true -AgoraSeg $f.AgoraSeg
    ($m.Estado -ne 'Recente') -and ($m.Status -match 'INCOMPLETA') }
Test-Caso -Id 'P14' -Tipo Contrato 'Seguranca sem metadados (formato rc1) => ANTIGA, nunca "recente"' {
    $f = $Script:Fx['TodosConformes']; $s = [pscustomobject]@{ RunId = 'X'; TPM = $f.Seguranca.TPM; SecureBoot = $f.Seguranca.SecureBoot; CertificadosUEFI = $f.Seguranca.CertificadosUEFI }
    (Get-ModeloPainel -Seguranca $s -Administrador $true -AgoraSeg 5000).Estado -eq 'Antiga' }
# rc3 (contrato QA): conformidade antiga usa o marcador [ANTERIOR] e o texto "(anterior)".
Test-Caso -Id 'P18' -Tipo Contrato 'Dado antigo ou de antes de atualização que falhou nunca aparece como conformidade atual ([ANTERIOR], nunca [OK]; "(anterior)")' {
    $ok = $true
    foreach ($n in 'CacheAntigo', 'FalhaAtualizacao') { $m = Get-ModeloFx $n
        if (@($m.Itens | Where-Object { $_.Nivel -eq 'Conforme' }).Count -ne 0) { $ok = $false }
        if (@($m.Itens | Where-Object { $_.Nivel -eq 'Anterior' -and $_.Marcador -eq '[ANTERIOR]' -and $_.Texto -match '\(anterior\)$' }).Count -ne 3) { $ok = $false }
        if ((Get-CorNivel 'Anterior') -eq 'Green') { $ok = $false } }
    $ok }
Test-Caso -Id 'P20' -Tipo Regressao 'Primeira consulta falhou (sem dados anteriores): título "FALHOU — sem dados" e os três itens "Não foi possível verificar"' {
    $tent = [pscustomobject]@{ InicioUtc = $Script:FixturaColetaUtc; InicioSeg = 10.0; Origem = 'Preparacao'; Concluida = $false; Erro = 'simulado' }
    $m = Get-ModeloPainel -Seguranca $null -Tentativa $tent -Administrador $true -AgoraSeg 20
    ($m.Estado -eq 'FalhaSemDados') -and ($m.Status -match 'FALHOU — sem dados') -and (@($m.Itens | Where-Object { $_.Nivel -eq 'SemDado' -and $_.Texto -match 'Não foi possível verificar' }).Count -eq 3) }   # rc3: [SEM DADO]
Test-Caso -Id 'P19' -Tipo Contrato 'Idade negativa (relógio inconsistente) é desconhecida: título ANTIGA, nunca "recente" com [OK] verde' {
    $f = $Script:Fx['TodosConformes']
    $m = Get-ModeloPainel -Seguranca $f.Seguranca -Hora $f.Hora -Administrador $true -AgoraSeg ($f.Seguranca.ColetadoEmSeg - 50)
    ($m.Estado -eq 'Antiga') -and (@($m.Itens | Where-Object { $_.Nivel -eq 'Conforme' }).Count -eq 0) }
Test-Caso -Id 'P17' -Tipo Regressao 'Data e hora: sincronizada, bloqueada (sem elevação), simulada e ausente têm níveis/textos próprios' {
    $txt = @{}; foreach ($t in 'Sincronizada', 'Bloqueada', 'Simulada', 'Nenhuma') {
        $i = @((Get-ModeloPainel -Seguranca $null -Hora (New-FixturaHora $t) -Administrador $true -AgoraSeg 1).Complementares | Where-Object Chave -eq 'Relogio')[0]; $txt[$t] = $i }
    # 7.3.5+ — com a DATA ("Sincronizado às HH:mm de dd/MM (fonte)"): o horário sozinho parecia ser de hoje
    ($txt.Sincronizada.Nivel -eq 'Conforme') -and ($txt.Sincronizada.Texto -match $(if ($Script:Desde735) { 'Sincronizado às \d\d:\d\d de \d\d/\d\d \(a\.ntp\.exemplo\)' } else { 'Sincronizado às \d\d:\d\d \(a\.ntp\.exemplo\)' })) -and
    ($txt.Bloqueada.Nivel -eq 'Atencao') -and ($txt.Bloqueada.Texto -match 'administrador') -and ($txt.Simulada.Nivel -eq 'Info') -and ($txt.Nenhuma.Nivel -eq 'NaoConsultado') }
Test-Caso -Id 'P15' -Tipo Regressao 'Estados distintos: TPM ausente, desativado e não verificado têm textos diferentes' {
    $txt = foreach ($t in 'Ausente', 'Desativado', 'Falhou') { (Get-Item3 (Get-ModeloPainel -Seguranca ([pscustomobject]@{ TPM = (New-FixturaTPM $t); ColetadoEmSeg = 1.0; Completo = $true }) -Administrador $true -AgoraSeg 2) 'TPM').Texto }
    (@($txt | Select-Object -Unique).Count -eq 3) }
Test-Caso -Id 'P16' -Tipo Regressao 'Secure Boot: desativado, não suportado e acesso negado têm textos diferentes' {
    $txt = foreach ($t in 'Desativado', 'NaoSuportado', 'SemPrivilegio') { (Get-Item3 (Get-ModeloPainel -Seguranca ([pscustomobject]@{ SecureBoot = (New-FixturaSecureBoot $t); ColetadoEmSeg = 1.0; Completo = $true }) -Administrador $true -AgoraSeg 2) 'SecureBoot').Texto }
    (@($txt | Select-Object -Unique).Count -eq 3) }
}

# =============================================================================
if (Test-Grupo 'R') {
Write-Host ''; Write-Host '=== R — RENDERIZAÇÃO PURA (80/100/120 COLUNAS) ===' -ForegroundColor Cyan
Reset-Cenario
$Script:Telas = New-Object System.Collections.ArrayList
$renderOk = (Test-FuncaoExiste 'Format-TelaPrincipal')
if ($renderOk) {
    foreach ($f in (Get-FixturasPainel)) {
        Set-EstadoFixtura -Fixtura $f
        $menu = Get-ModeloMenuTecnico -Administrador $f.Administrador -PermitirUEFI ([bool]$Script:Config.PermitirAtualizacaoCertificadosUEFI) -Simulacao $f.Simulacao `
                                      -Autorizacao365 (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos365') -AutorizacaoManual (Get-DecisaoAutorizacaoExclusao -Politica 'Manual') -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio')
        $cab = Get-ModeloCabecalhoAtual; $pai = Get-ModeloPainelAtual
        foreach ($larg in 80, 100, 120) { foreach ($alt in 24, 30, 40) {
            $t = Format-TelaPrincipal -Cabecalho $cab -Painel $pai -Menu $menu -Largura $larg -Altura $alt -Mensagem $(if ($f.Nome -eq 'CacheAntigo') { "Opção inválida: 'x'. Digite um número de 0 a 14." } else { $null })
            [void]$Script:Telas.Add([pscustomobject]@{ Fx = $f.Nome; L = $larg; A = $alt; Tela = $t; Menu = $menu })   # 7.7 — só a tela (objeto)
        } }
    }
    Reset-Cenario
}
Test-Caso -Id 'R1' -Tipo Regressao 'Nenhuma linha passa de largura-1 (sem quebra automática nem rolagem horizontal)' {
    # 7.7 — sobre os OBJETOS: largura de cada linha = soma dos segmentos
    $renderOk -and (@($Script:Telas | Where-Object { $tl = $_; @(@($tl.Tela.Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($tl.L - 1) }).Count -gt 0 }).Count -eq 0) }
Test-Caso -Id 'R2' -Tipo Regressao 'Todas as opções 0–14 aparecem exatamente uma vez em toda largura, altura e cenário (7.3.6+: 0–16)' {
    # 7.7 — sobre os OBJETOS: cada opção é a estrutura número / "  " / rótulo (Get-OpcoesMenuTela)
    $falhas = 0
    foreach ($tl in $Script:Telas) { $op = @(Get-OpcoesMenuTela -Linhas $tl.Tela.Linhas)
        # 7.3.6+: as opções do contrato (0–16, Get-OpcoesMenuContrato); antes da 7.3.6, 0–14
        foreach ($n in $Script:OpcoesMenuT) { if (@($op | Where-Object Numero -eq $n).Count -ne 1) { $falhas++ } } }
    $renderOk -and ($falhas -eq 0) }
Test-Caso -Id 'R3' -Tipo Regressao 'Prompt sempre cabe: linhas + 1 <= altura em 24, 30 e 40 linhas (8.0.0+: menos em 80x24, onde nenhuma fixtura cabe — cada uma passa da janela com o aviso da menor altura em que cabe, de 25 a 27 linhas, e nela cabe)' {
    if (-not $renderOk) { return $false }
    # 7.7 — nº de linhas do objeto. 8.0.0+: com 17, 18 e 19 (três linhas a mais na coluna única do menu em 80 colunas) o renderizador
    # antigo (sem chamador no produto desde a 7.3.3; a tela real pagina) não cabe em 80x24: ali, exato, cada tela passa da janela COM
    # o aviso e pede a MENOR altura em que cabe (de 25 a 27, medido: nela cabe, na anterior não); nas demais alturas, como antes
    $fora = @($Script:Telas | Where-Object { ((@($_.Tela.Linhas).Count + 1) -gt $_.A) -and -not ($Script:Desde800 -and ($_.L -eq 80) -and ($_.A -eq 24)) })
    $ruim = @()
    if ($Script:Desde800) {
        foreach ($x in @($Script:Telas | Where-Object { ($_.L -eq 80) -and ($_.A -eq 24) })) {
            $nec = [int]$x.Tela.AlturaNecessaria; $msgR = if ($x.Fx -eq 'CacheAntigo') { "Opção inválida: 'x'. Digite um número de 0 a 14." } else { $null }
            $okX = ($x.Tela.Excede -eq $true) -and ($nec -ge 25) -and ($nec -le 27) -and
                   ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela $x.Tela.Linhas) -Padroes @('amplie', 'para', "$nec", 'linhas') -SemCaixa) -ge 1)
            if ($okX) {
                Set-EstadoFixtura -Fixtura (@(Get-FixturasPainel | Where-Object { $_.Nome -eq $x.Fx })[0])
                $tn = Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $x.Menu -Largura 80 -Altura $nec -Mensagem $msgR
                $tm = Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $x.Menu -Largura 80 -Altura ($nec - 1) -Mensagem $msgR
                $okX = ($tn.Excede -ne $true) -and ((@($tn.Linhas).Count + 1) -le $nec) -and (($nec -eq 25) -or ($tm.Excede -eq $true)) }
            if (-not $okX) { $ruim += ('{0} 80x24: excede {1}, altura pedida {2}' -f $x.Fx, $x.Tela.Excede, $x.Tela.AlturaNecessaria) } }
        Reset-Cenario }
    if ($fora.Count -or $ruim.Count) { Write-Host ('      {0}' -f ((@(@($fora | ForEach-Object { '{0} {1}x{2}' -f $_.Fx, $_.L, $_.A }) + @($ruim)) | Select-Object -First 6) -join ' | ')) -ForegroundColor Yellow }
    ($fora.Count -eq 0) -and ($ruim.Count -eq 0) }
Test-Caso -Id 'R4' -Tipo Regressao 'Duas colunas agrupadas em >=100 colunas; uma coluna em 80' {
    $renderOk -and (@($Script:Telas | Where-Object { ($_.L -ge 100 -and $_.Tela.Layout -ne 'DuasColunas') -or ($_.L -lt 100 -and $_.Tela.Layout -ne 'UmaColuna') }).Count -eq 0) }
# rc7: a opção 14 da proposta visual é "Agendar reparo no próximo início" — "próximo início" (o reparo exige reiniciar) é o rótulo crítico indivisível
Test-Caso -Id 'R5' -Tipo Regressao 'Rótulos críticos inteiros: ">9 meses" (opção 13, rc6), "BLOQUEADO" (padrão) e "próximo início" (opção 14, rc7) em toda tela' {
    # 7.7 — sobre os OBJETOS: cada rótulo crítico dentro de UM segmento (inteiro)
    # 7.9 — o rótulo crítico da 13 é "Perfis SEM BACKUP — seleção": palavras em sequência e "SEM BACKUP" dentro de UM segmento (nunca partido)
    $renderOk -and (@($Script:Telas | Where-Object { $ls = $_.Tela.Linhas; -not (((Find-SequenciaPalavras -Palavras (Get-PalavrasTela $ls) -Texto 'Perfis SEM BACKUP — seleção') -ge 1) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '(^|\s)SEM\s*$').Count -eq 0) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '\[(BLOQUEADO|SÓ AVALIAÇÃO|SEM ACESSO)\]').Count) -and (@(Find-SegmentoTela -Linhas $ls -Padrao 'próximo início').Count)) }).Count -eq 0) }   # 7.10 (F6): o marcador da remoção bloqueada nas opções 5/13 é "[SÓ AVALIAÇÃO]" (ou "[SEM ACESSO]" sem elevação)
# rc3 (contrato QA): a nota da 13 foi encurtada ("trava global + política 365").
Test-Caso -Id 'R6' -Tipo Regressao 'Motivo legível de 12 (desativado na configuração) e 13 (trava global) nas telas com padrões' {
    # 7.7 — sobre os OBJETOS
    $t = @($Script:Telas | Where-Object { $_.Fx -eq 'TodosConformes' })
    # 7.5 — a nota da 13 começa por "Só avalia" (o que a opção faz); os motivos completos ficam na opção 7
    $renderOk -and (@($t | Where-Object { $ls = $_.Tela.Linhas; -not ((@(Find-SegmentoTela -Linhas $ls -Padrao '(?i)desativado na configuração').Count) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '(?i)Só avalia').Count)) }).Count -eq 0) }
Test-Caso -Id 'R7' -Tipo Contrato 'Sem códigos ANSI e marcadores só em ASCII (7.3.5+: exceto a pendência "[ATENÇÃO]", decisão do usuário; o recurso ASCII escreve "[ATENCAO]")' {
    # 7.7 — sobre os OBJETOS: nenhum segmento com ESC
    # 7.3.5 — a ÚNICA exceção é o marcador da pendência, exatamente "[ATENÇÃO]" (proposta visual), com o equivalente ASCII de mesma largura
    $excecao = if ($Script:Desde735) { @($Script:PainelMarcadores.Keys | Where-Object { "$($Script:PainelMarcadores[$_])" -ceq '[ATENÇÃO]' }) } else { @() }
    $asciiOk = (-not $Script:Desde735) -or (((@($excecao) -join ',') -ceq 'Pendente') -and ((ConvertTo-TextoAsciiTela '[ATENÇÃO]') -ceq '[ATENCAO]'))
    $renderOk -and $asciiOk -and (@($Script:Telas | Where-Object { @(Find-SegmentoTela -Linhas $_.Tela.Linhas -Padrao ([regex]::Escape([string][char]27))).Count }).Count -eq 0) -and
    (@($Script:PainelMarcadores.Keys | Where-Object { $v = "$($Script:PainelMarcadores[$_])"; $v -and ($v -notmatch '^\[[A-Z -]+\]$') -and -not ($excecao -contains $_) }).Count -eq 0) }
Test-Caso -Id 'R8' -Tipo Regressao 'Compactação por altura: em 30 linhas o layout mantém mais informação que em 24' {
    $a = @($Script:Telas | Where-Object { $_.Fx -eq 'TodosConformes' -and $_.L -eq 80 })
    $renderOk -and (($a | Where-Object A -eq 24).Tela.Nivel -gt ($a | Where-Object A -eq 40).Tela.Nivel) }
Test-Caso -Id 'R9' -Tipo Regressao 'Log com nome curto na tela principal (caminho completo só nos detalhes; 7.3.6+: em 80x40 o nível 2, sem o rodapé do log e sem caminho completo — o nome curto em 80x42, a menor altura do nível 1, e em 100x40 e 120x40; 8.0.0+: com 17, 18 e 19, em 80x40 o nível 3 — o nome curto em 80x46, a menor altura do nível 1)' {
    # 7.7 — sobre os OBJETOS: segmento do rodapé com o nome; nenhum segmento com C:\ProgramData
    # 7.8 — rodapé da proposta HTML ("Diagnóstico e evidências completos: opção 7 · Log: <nome>"), que pode
    # quebrar entre linhas: o trecho "opção 7 · Log: <nome>" inteiro, em pedaços dos segmentos
    $t = @($Script:Telas | Where-Object { $_.Fx -eq 'TodosConformes' -and $_.A -eq 40 }); $ok9 = $true
    if ($Script:Desde736 -and $renderOk) {
        # 7.3.6+: com as duas linhas a mais do menu (15 e 16), em 80x40 o renderizador antigo sobe ao nível 2, que não tem o rodapé de
        # evidências (como em qualquer tela no nível 2): ali, exato, nível 2, nenhum caminho completo e o rodapé AUSENTE (o mesmo texto
        # que a presença confere nas outras alturas); o rodapé com o nome curto é
        # conferido na MENOR altura do nível 1 em 80 colunas — 80x42, 41 linhas + o prompt — e, como antes, em 100x40 e 120x40
        # 8.0.0+: com 17, 18 e 19 (três linhas a mais), em 80x40 o nível 3 (também sem o rodapé) e o nível 1 a partir de 80x46 — 45
        # linhas + o prompt (medido: de 80x42 a 80x45 o nível 2)
        $n40T = if ($Script:Desde800) { '3' } else { '2' }; $a1T = if ($Script:Desde800) { 46 } else { 42 }
        $t80 = @($t | Where-Object { $_.L -eq 80 })
        $fx9 = @(Get-FixturasPainel | Where-Object { $_.Nome -eq 'TodosConformes' })[0]; Set-EstadoFixtura -Fixtura $fx9
        $menu9 = Get-ModeloMenuTecnico -Administrador $fx9.Administrador -PermitirUEFI ([bool]$Script:Config.PermitirAtualizacaoCertificadosUEFI) -Simulacao $fx9.Simulacao `
                     -Autorizacao365 (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos365') -AutorizacaoManual (Get-DecisaoAutorizacaoExclusao -Politica 'Manual') -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio')
        $t42 = Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu9 -Largura 80 -Altura $a1T
        Reset-Cenario
        $ok9 = ($t80.Count -eq 1) -and ("$($t80[0].Tela.Nivel)" -eq $n40T) -and (@(Find-SegmentoTela -Linhas $t80[0].Tela.Linhas -Padrao ([regex]::Escape('C:\ProgramData'))).Count -eq 0) -and
               (-not (Test-TextoEmPedacos -Linhas $t80[0].Tela.Linhas -Texto ('opção 7 · Log: ' + [IO.Path]::GetFileName($Script:FixturaLog)))) -and
               ("$($t42.Nivel)" -eq '1') -and ($t42.Excede -ne $true) -and ((@($t42.Linhas).Count + 1) -eq $a1T)
        if (-not $ok9) { Write-Host ('      80x40 nível {0}; 80x{3} nível {1}, {2} linhas' -f $(if ($t80.Count) { $t80[0].Tela.Nivel }), $t42.Nivel, @($t42.Linhas).Count, $a1T) -ForegroundColor Yellow }
        $t = @(@($t | Where-Object { $_.L -ne 80 }) + @([pscustomobject]@{ Fx = 'TodosConformes'; L = 80; A = $a1T; Tela = $t42 }))
    }
    $renderOk -and $ok9 -and (@($t | Where-Object { $ls = $_.Tela.Linhas; -not (Test-TextoEmPedacos -Linhas $ls -Texto ('opção 7 · Log: ' + [IO.Path]::GetFileName($Script:FixturaLog))) -or (@(Find-SegmentoTela -Linhas $ls -Padrao ([regex]::Escape('C:\ProgramData'))).Count) }).Count -eq 0) }
Test-Caso -Id 'R10' -Tipo Regressao 'Mensagem de opção inválida aparece em toda altura' { $renderOk -and (@($Script:Telas | Where-Object { $_.Fx -eq 'CacheAntigo' -and -not (@(Find-SegmentoTela -Linhas $_.Tela.Linhas -Padrao '(?i)Opção inválida').Count) }).Count -eq 0) }   # 7.7 — segmento da mensagem
Test-Caso -Id 'R11' -Tipo Regressao 'Sem elevação: [ADM] nas opções administrativas e legenda explicativa' {
    # 7.7 — sobre os OBJETOS
    $t = @($Script:Telas | Where-Object { $_.Fx -eq 'AcessoNegado' })
    $renderOk -and (@($t | Where-Object { $ls = $_.Tela.Linhas; -not ((@(Find-SegmentoTela -Linhas $ls -Padrao '\[ADM\]').Count) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '(?i)requer administrador').Count)) }).Count -eq 0) }
Test-Caso -Id 'R12' -Tipo Regressao 'Simulação: marca [SIMULADO] no cabeçalho em toda tela do cenário' {
    $renderOk -and (@($Script:Telas | Where-Object { $_.Fx -eq 'ModoSimulacao' -and -not (@(Find-SegmentoTela -Linhas $_.Tela.Linhas -Padrao '\[SIMULADO\]').Count) }).Count -eq 0) }   # 7.7 — segmento do marcador
Test-Caso -Id 'R14' -Tipo Regressao 'Os títulos de grupo aparecem sempre que o layout mantém títulos (7.3.1: as CINCO seções "--- TÍTULO ---" por assunto, até o nível 6)' {
    # 7.7 — sobre os OBJETOS: segmentos dos títulos
    # 7.3.1 — menu por assunto no estilo do painel de referência; os títulos de seção só saem no nível 7 (antes, os dois grupos saíam no 4)
    $titulos = @('--- LIMPEZA E MANUTENÇÃO ---', '--- DIAGNÓSTICO ---', '--- SISTEMA E SEGURANÇA ---', '--- PERFIS DE USUÁRIO ---', '--- CONFIGURAÇÃO ---')
    $renderOk -and (@($Script:Telas | Where-Object { $ls = $_.Tela.Linhas; $_.Tela.Layout -ne 'Minima' -and $_.Tela.Nivel -lt 7 -and @($titulos | Where-Object { @(Find-SegmentoTela -Linhas $ls -Texto $_).Count -ne 1 }).Count }).Count -eq 0) }
Test-Caso -Id 'R15' -Tipo Regressao 'Janelas estreitas (40–59 colunas): nenhuma linha da tela principal ou dos detalhes passa da largura (exceto o caminho do log, em linha própria)' {
    if (-not $renderOk) { return $false }
    $ruins = @()
    foreach ($f in (Get-FixturasPainel)) {
        Set-EstadoFixtura -Fixtura $f
        $menu = Get-ModeloMenuTecnico -Administrador $f.Administrador -PermitirUEFI ([bool]$Script:Config.PermitirAtualizacaoCertificadosUEFI) -Simulacao $f.Simulacao `
                                      -Autorizacao365 (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos365') -AutorizacaoManual (Get-DecisaoAutorizacaoExclusao -Politica 'Manual') -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio')
        foreach ($larg in 40, 41, 45, 50, 59) {
            $tx = @((Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu -Largura $larg -Altura 40).Linhas)   # 7.7 — linhas (objetos)
            $d = New-Object System.Collections.ArrayList
            Add-LinhasDetalhes -Destino $d -Seguranca $f.Seguranca -Painel (Get-ModeloPainelAtual) -Tentativa $f.Tentativa -SolicitacaoUEFI $f.SolicitacaoUEFI -LogCompleto $Script:FixturaLog -Largura $larg
            $tx += @(@($d) | Where-Object { -not (@(Find-SegmentoTela -Linhas @(, $_) -Padrao ([regex]::Escape($Script:FixturaLog))).Count) })   # linha do caminho do log: própria, pode passar
            $ruins += @($tx | Where-Object { (Get-LarguraLinhaObj $_) -gt ($larg - 1) } | ForEach-Object { "$($f.Nome)@$larg" })
            # 7.9 — a 13 é "Perfis SEM BACKUP — seleção" (inteiro em palavras; "SEM BACKUP" nunca partido)
            if ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela $tx) -Texto 'Perfis SEM BACKUP — seleção') -lt 1 -or @(Find-SegmentoTela -Linhas $tx -Padrao '(^|\s)SEM\s*$').Count) { $ruins += "$($f.Nome)@$larg sem o rótulo da 13" }
        }
    }
    Reset-Cenario
    if ($ruins.Count) { Write-Host ('      ' + (($ruins | Select-Object -Unique | Select-Object -First 5) -join '; ')) -ForegroundColor Yellow }
    $ruins.Count -eq 0 }
Test-Caso -Id 'R13' -Tipo Regressao 'Largura estreita (60) cai em uma coluna, sem linhas acima da largura' {
    if (-not $renderOk) { return $false }
    Set-EstadoFixtura -Fixtura (@(Get-FixturasPainel) | Where-Object Nome -eq 'AcessoNegado')
    $menu = Get-ModeloMenuTecnico -Administrador $false -PermitirUEFI $false -Simulacao $false -Autorizacao365 (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos365') -AutorizacaoManual (Get-DecisaoAutorizacaoExclusao -Politica 'Manual') -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio')
    $t = Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu -Largura 60 -Altura 40
    Reset-Cenario   # 7.7 — sobre os OBJETOS
    ($t.Layout -eq 'UmaColuna') -and (@(@($t.Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt 59 }).Count -eq 0) -and ((Find-SequenciaPalavras -Palavras (Get-PalavrasTela $t.Linhas) -Texto 'Perfis SEM BACKUP — seleção') -ge 1) }   # 7.9 — rótulo da 13
}

# =============================================================================
if (Test-Grupo 'M') {
Write-Host ''; Write-Host '=== M — LAÇO DO MENU (CACHE, OPÇÃO 7, OPÇÃO 12, DESPACHOS) ===' -ForegroundColor Cyan
function Set-MocksContadores {
    Set-Mock 'Test-TPM' { Add-Chamada 'Coleta:TPM'; return (New-FixturaTPM 'Conforme') }
    Set-Mock 'Test-SecureBoot' { Add-Chamada 'Coleta:SecureBoot'; return (New-FixturaSecureBoot 'Ativo') }
    Set-Mock 'Get-InventarioCertificadosUEFI' { Add-Chamada 'Coleta:UEFI'; return (New-FixturaUEFI -Status 'Updated') }
    Set-RotaCim 'Win32_LogicalDisk' { param($f) [pscustomobject]@{ DeviceID = 'C:'; Size = [double]200GB; FreeSpace = [double]82GB } }
    foreach ($n in 'Get-WinEvent', 'Get-ScheduledTask', 'Get-Tpm', 'Confirm-SecureBootUEFI', 'Get-SecureBootUEFI', 'Get-Service', 'Invoke-NativeCommand', 'Get-ItemProperty') {
        Set-Mock $n ([scriptblock]::Create("Add-Chamada 'Windows:$n'; throw 'não deveria ser chamado'"))
    }
    Set-Mock 'Invoke-AtualizacaoCertificadosUEFI' { [CmdletBinding()] param($Origem) Add-Chamada 'Acao:AtualizarUEFI' }
    Set-Mock 'Set-ItemProperty' { [CmdletBinding()] param($LiteralPath, $Name, $Value, $Type) Add-Chamada 'MUT:Set-ItemProperty' }
    Set-Mock 'Start-ScheduledTask' { [CmdletBinding()] param($TaskPath, $TaskName) Add-Chamada 'MUT:Start-ScheduledTask' }
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 30 } }
}
function Set-Respostas { param([string[]]$Lista) $Script:Respostas = New-Object System.Collections.Queue; foreach ($r in $Lista) { $Script:Respostas.Enqueue($r) }
    Set-Mock 'Read-Host' { param($Prompt) Add-Chamada 'Read-Host'; if ($Script:Respostas.Count -eq 0) { Register-Violacao 'Read-Host' 'fila vazia'; return '0' }; return $Script:Respostas.Dequeue() } }
$menuOk = (Test-FuncaoExiste 'Show-TelaPrincipal')

Reset-Cenario; Set-MocksContadores
if ($menuOk) { Set-EstadoFixtura -Fixtura (@(Get-FixturasPainel) | Where-Object Nome -eq 'TodosConformes'); Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 30 } } }
$rodadaAntes = if ($Script:Estado.Contains('DiagnosticoRodadas')) { $Script:Estado.DiagnosticoRodadas } else { 0 }
Set-Respostas @('', 'x', '99', '', '0')
$saidaM1 = Get-SaidaObjetos { Show-MenuTecnico }   # 7.7 — objetos
Test-Caso -Id 'M1' -Tipo Regressao 'Redesenhar o menu 5 vezes: ZERO consultas de diagnóstico ao Windows' {
    $menuOk -and ((Get-Chamadas 'Coleta:*') -eq 0) -and ((Get-Chamadas 'Windows:*') -eq 0) -and ((Get-Chamadas 'CIM:*') -eq 0) -and ((Get-Chamadas 'Read-Host') -eq 5) }
Test-Caso -Id 'M2' -Tipo Regressao 'Painel desenhado a partir do cache em cada tela (7.3.3: a linha de estado "Segurança:", resumo do painel, presente 5 vezes)' {
    # 7.3.3 — tela principal enxuta (decisão do usuário: igual à imagem de referência): o painel de segurança foi para a
    # opção 7 e a tela principal o resume na linha de estado; o caso continua exigindo o resumo em CADA redesenho (5),
    # vindo do cache (M1: zero consultas). Antes: o título "SEGURANÇA DO DISPOSITIVO" 5 vezes.
    # 7.3.5+ — o bloco "Segurança do sistema" voltou ao CABEÇALHO (decisão do usuário): o título do bloco em CADA redesenho (5),
    # do cache, e a linha de estado não repete "Segurança:"
    if ($Script:Desde735) { $menuOk -and ((Get-QtdComSegmento $saidaM1 '^Segurança do sistema$') -eq 5) -and ((Get-QtdComSegmento $saidaM1 '^Segurança: $') -eq 0) }
    else { $menuOk -and ((Get-QtdComSegmento $saidaM1 '^Segurança: $') -eq 5) -and ((Get-QtdComSegmento $saidaM1 '(?i)SEGURANÇA DO DISPOSITIVO') -eq 0) } }
Test-Caso -Id 'M3' -Tipo Regressao 'Opção inválida mostra mensagem curta (e ENTER vazio não)' { $menuOk -and ((Get-QtdComSegmento $saidaM1 "Opção inválida: 'x'") -eq 1) -and ((Get-QtdComSegmento $saidaM1 "Opção inválida: '99'") -eq 1) -and ((Get-QtdComSegmento $saidaM1 "Opção inválida: ''") -eq 0) }

Reset-Cenario; Set-MocksContadores
if ($menuOk) { Set-EstadoFixtura -Fixtura (@(Get-FixturasPainel) | Where-Object Nome -eq 'CacheAntigo'); Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 30 } } }
$Script:SegAntes = $Script:Estado.Seguranca
Set-Respostas @('7', '', '0')
$saidaM4 = Get-SaidaObjetos { Show-MenuTecnico }   # 7.7 — objetos
Test-Caso -Id 'M4' -Tipo Regressao 'Opção 7: exatamente UMA rodada de coleta (TPM, Secure Boot, UEFI, disco = 1 cada)' {
    $menuOk -and ((Get-Chamadas 'Coleta:TPM') -eq 1) -and ((Get-Chamadas 'Coleta:SecureBoot') -eq 1) -and ((Get-Chamadas 'Coleta:UEFI') -eq 1) -and ((Get-Chamadas 'CIM:Win32_LogicalDisk') -eq 1) }
Test-Caso -Id 'M5' -Tipo Regressao 'Opção 7 atualiza os metadados (rodada +1, coleta nova) e o painel deixa de ser ANTIGO' {
    $s = $Script:Estado.Seguranca
    $menuOk -and -not [object]::ReferenceEquals($s, $Script:SegAntes) -and ($s.Rodada -eq 1) -and ($s.Origem -eq 'Menu') -and ((Get-ModeloPainelAtual).Estado -eq 'Recente') }
Test-Caso -Id 'M6' -Tipo Contrato 'Opção 7 nunca aciona atualização de certificados nem escrita' {
    $menuOk -and ((Get-Chamadas 'Acao:AtualizarUEFI') -eq 0) -and ((Get-Chamadas 'MUT:*') -eq 0) }
Test-Caso -Id 'M17' -Tipo Regressao 'Opção 7 mostra o painel UMA vez (nos detalhes), sem repetir o resumo da coleta' {
    # 7.3.3 — o painel completo só existe nos detalhes da opção 7: 1 título (antes 4 = 3 telas do menu + 1 nos detalhes);
    # as 3 telas do menu ("7", "" e "0") trazem só a linha de estado
    # 7.3.5+ — o painel COMPLETO continua UMA vez, nos detalhes ("--- SEGURANÇA DO SISTEMA ---"); as 3 telas do menu trazem o bloco do cabeçalho
    if ($Script:Desde735) { $menuOk -and ((Get-QtdComSegmento $saidaM4 '^--- SEGURANÇA DO SISTEMA ---$') -eq 1) -and ((Get-QtdComSegmento $saidaM4 '^Segurança do sistema$') -eq 3) -and ((Get-QtdComSegmento $saidaM4 '^Segurança: $') -eq 0) }
    else { $menuOk -and ((Get-QtdComSegmento $saidaM4 '(?i)SEGURANÇA DO DISPOSITIVO') -eq 1) -and ((Get-QtdComSegmento $saidaM4 '^Segurança: $') -eq 3) } }
Test-Caso -Id 'M7' -Tipo Regressao 'Opção 7 mostra detalhes com o caminho COMPLETO do log' {
    $menuOk -and ((Get-QtdComSegmento $saidaM4 '(?i)DETALHES DO DIAGNÓSTICO') -eq 1) -and (Test-TextoEmPedacos -Linhas $saidaM4.Linhas -Texto $Script:FixturaLog) }   # 7.7 — o caminho em pedaços dos segmentos

# Verificação inicial desativada: preparação não coleta; painel aguarda a opção 7
Reset-Cenario; Set-MocksContadores
$Script:Config.VerificarSegurancaNoInicio = $false; $Script:Config.SincronizarHoraNoInicio = $false; $Script:Estado.PreparacaoConcluida = $false
Invoke-PreparacaoInicial
Test-Caso -Id 'M8' -Tipo Positivo 'VerificarSegurancaNoInicio=false é respeitado: zero coletas na preparação' { ((Get-Chamadas 'Coleta:*') -eq 0) -and ($null -eq $Script:Estado.Seguranca) }
Test-Caso -Id 'M9' -Tipo Regressao 'Painel mostra "Não consultado — opção 7" e o motivo (verificação inicial desativada)' {
    $menuOk -and ((@((Get-ModeloPainelAtual).Itens) | Where-Object { $_.Texto -eq 'Não consultado — opção 7' }).Count -eq 3) -and ((Get-ModeloPainelAtual).Status -match 'desativada') }

# Opção 12 com a escrita real simulada: invalida o item UEFI do painel
Reset-Cenario; Set-MocksContadores; Reset-Mock 'Invoke-AtualizacaoCertificadosUEFI'; Reset-Mock 'Get-ItemProperty'
if ($menuOk) { Set-EstadoFixtura -Fixtura (@(Get-FixturasPainel) | Where-Object Nome -eq 'SecureBootDesativado'); Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 30 } } }
$Script:Estado.Seguranca = New-FixturaSeguranca -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Ativo') -CertificadosUEFI (New-FixturaUEFI -Status 'NotStarted')
$Script:Config.PermitirAtualizacaoCertificadosUEFI = $true; $Script:Ambiente.Administrador = $true
$Script:FixturaAgoraSeg = $Script:FixturaColetaSeg + 120
$Script:PreOk = [pscustomobject]@{ Permitido = $true; Administrador = $true; SecureBoot = (New-FixturaSecureBoot 'Ativo'); Inventario = (New-FixturaUEFI -Status 'NotStarted')
                                   BitLocker = [pscustomobject]@{ Verificado = $true; Protegido = $false; TemRecuperacao = $null; IdsRecuperacao = @(); Codigo = 'Desligado'; Motivo = 'mock' } }
Set-Mock 'Get-PreCondicoesUEFI' { Add-Chamada 'Pre'; return $Script:PreOk }
Set-Mock 'Get-ItemProperty' { [CmdletBinding()] param([string]$LiteralPath, $Name) [pscustomobject]@{ AvailableUpdates = 0 } }
Set-Mock 'Initialize-PastaProgramData' { param($Subpasta) return $null }
Set-Mock 'Get-InventarioCertificadosUEFI' { Add-Chamada 'Coleta:UEFI'; return (New-FixturaUEFI -Status 'InProgress' -AvailableUpdates 0x4100 -Eventos @(1800)) }
Set-Respostas @('12', '', '0')
$null = Get-SaidaObjetos { Show-MenuTecnico }
Test-Caso -Id 'M10' -Tipo Regressao 'Opção 12 com solicitação registrada: SolicitacaoUEFI.Registrada e item UEFI pendente de confirmação' {
    $i = @((Get-ModeloPainelAtual).Itens | Where-Object Chave -eq 'CertificadosUEFI')[0]
    $menuOk -and ((Get-Chamadas 'MUT:Set-ItemProperty') -eq 1) -and ($Script:Estado.SolicitacaoUEFI.Registrada -eq $true) -and ($i.Nivel -eq 'Pendente') -and ($i.Texto -match 'confirme na 7') }
Test-Caso -Id 'M11' -Tipo Contrato 'Solicitação registrada NÃO é atualização concluída: o painel nunca mostra OK para UEFI depois da 12' {
    $menuOk -and (@((Get-ModeloPainelAtual).Itens | Where-Object { $_.Chave -eq 'CertificadosUEFI' -and $_.Nivel -eq 'Conforme' }).Count -eq 0) }

Reset-Cenario; Set-MocksContadores; Reset-Mock 'Invoke-AtualizacaoCertificadosUEFI'
if ($menuOk) { Set-EstadoFixtura -Fixtura (@(Get-FixturasPainel) | Where-Object Nome -eq 'TodosConformes'); Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 30 } } }
$Script:SegAntes = $Script:Estado.Seguranca
$Script:PreBloq = [pscustomobject]@{ Permitido = $false; Administrador = $true; SecureBoot = $null; Inventario = $null; BitLocker = $null }
Set-Mock 'Get-PreCondicoesUEFI' { Add-Chamada 'Pre'; return $Script:PreBloq }
Set-Respostas @('12', '', '0')
$null = Get-SaidaObjetos { Show-MenuTecnico }
Test-Caso -Id 'M12' -Tipo Positivo 'Opção 12 bloqueada pela configuração: nada escrito, painel inalterado (cache continua válido)' {
    $menuOk -and ((Get-Chamadas 'MUT:*') -eq 0) -and ($null -eq $Script:Estado.SolicitacaoUEFI) -and ([object]::ReferenceEquals($Script:Estado.Seguranca, $Script:SegAntes)) -and ($Script:Modulos['Certificados UEFI (atualização)'] -eq 'BLOQUEADO') }

# Opção 12: falha no ACOMPANHAMENTO depois da escrita x falha ANTES da escrita
Reset-Cenario; Set-MocksContadores; Reset-Mock 'Invoke-AtualizacaoCertificadosUEFI'; Reset-Mock 'Get-ItemProperty'
if ($menuOk) { Set-EstadoFixtura -Fixtura (@(Get-FixturasPainel) | Where-Object Nome -eq 'SecureBootDesativado'); Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 30 } } }
$Script:Estado.Seguranca = New-FixturaSeguranca -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Ativo') -CertificadosUEFI (New-FixturaUEFI -Status 'NotStarted')
$Script:Config.PermitirAtualizacaoCertificadosUEFI = $true; $Script:Ambiente.Administrador = $true; $Script:FixturaAgoraSeg = $Script:FixturaColetaSeg + 120
Set-Mock 'Get-PreCondicoesUEFI' { Add-Chamada 'Pre'; return $Script:PreOk }
Set-Mock 'Get-ItemProperty' { [CmdletBinding()] param([string]$LiteralPath, $Name) [pscustomobject]@{ AvailableUpdates = 0 } }
Set-Mock 'Initialize-PastaProgramData' { param($Subpasta) return $null }
Set-Mock 'Get-InventarioCertificadosUEFI' { Add-Chamada 'Coleta:UEFI'; throw 'acompanhamento indisponível (simulado)' }
Set-Respostas @('12', '', '0')
$null = Get-SaidaObjetos { Show-MenuTecnico }
Test-Caso -Id 'M15' -Tipo Regressao 'Opção 12: escrita feita e acompanhamento falhou => motivo diz "REGISTRADA" (não "falha ao registrar"); painel pendente' {
    $d = $Script:ModulosDetalhe['Certificados UEFI (atualização)']; $i = @((Get-ModeloPainelAtual).Itens | Where-Object Chave -eq 'CertificadosUEFI')[0]
    $menuOk -and ((Get-Chamadas 'MUT:Set-ItemProperty') -eq 1) -and ($d.Status -eq 'FALHOU') -and ("$($d.Motivo)" -match 'REGISTRADA') -and ($i.Nivel -eq 'Pendente') }
Reset-Cenario; Set-MocksContadores; Reset-Mock 'Invoke-AtualizacaoCertificadosUEFI'
if ($menuOk) { Set-EstadoFixtura -Fixtura (@(Get-FixturasPainel) | Where-Object Nome -eq 'SecureBootDesativado'); Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 30 } } }
$Script:Estado.Seguranca = New-FixturaSeguranca -TPM (New-FixturaTPM 'Conforme') -SecureBoot (New-FixturaSecureBoot 'Ativo') -CertificadosUEFI (New-FixturaUEFI -Status 'NotStarted')
$Script:Config.PermitirAtualizacaoCertificadosUEFI = $true; $Script:Ambiente.Administrador = $true; $Script:FixturaAgoraSeg = $Script:FixturaColetaSeg + 120
# registro de uma execução ANTERIOR da opção 12 ainda no estado
$Script:Estado.SolicitacaoUEFI = [pscustomobject]@{ TentadaEmUtc = $Script:FixturaColetaUtc.AddMinutes(1); TentadaEmSeg = $Script:FixturaColetaSeg + 60; Registrada = $true; Resultado = 'PendenteReinicio' }
Set-Mock 'Get-PreCondicoesUEFI' { Add-Chamada 'Pre'; return $Script:PreOk }
Set-Respostas @('12', '', '0')
$null = Get-SaidaObjetos { Show-MenuTecnico }   # Get-ItemProperty (leitura final) lança antes da escrita
Test-Caso -Id 'M16' -Tipo Regressao 'Opção 12: falha ANTES da escrita, com registro anterior no estado => "falha ao registrar"; nada escrito' {
    $d = $Script:ModulosDetalhe['Certificados UEFI (atualização)']
    $menuOk -and ((Get-Chamadas 'MUT:*') -eq 0) -and ($d.Status -eq 'FALHOU') -and ("$($d.Motivo)" -eq 'falha ao registrar a solicitação') -and ($Script:Estado.SolicitacaoUEFI.TentadaEmSeg -eq ($Script:FixturaColetaSeg + 60)) }

# Despachos 0–14 preservados (comportamento): cada opção chama o executor da rc1
# 7.5 — exceção DOCUMENTADA: a 5 abre o submenu das políticas (Show-MenuPoliticas), que despacha para o fluxo único
Reset-Cenario; Set-MocksContadores
if ($menuOk) { Set-EstadoFixtura -Fixtura (@(Get-FixturasPainel) | Where-Object Nome -eq 'TodosConformes'); Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 120; Altura = 40 } } }
$Script:Despachos = [ordered]@{ '1' = 'Start-Cleanup'; '2' = 'Start-FullMaintenance'; '3' = 'Clear-WindowsTemp'; '4' = 'Clear-BrowserCaches'; '5' = 'Show-MenuPoliticas'; '6' = 'Start-Audit'
    '7' = 'Start-SystemDiagnostics'; '8' = 'Sync-SystemTime'; '9' = 'Start-Simulation'; '10' = 'Show-Configuracoes'; '11' = 'Start-ServicingSistema'
    # 7.9 — exceção DOCUMENTADA: a 13 abre a SELEÇÃO sem backup (o mesmo fluxo do item 3 da opção 5); AD >9 meses só por CLI/RMM
    '12' = 'Invoke-AtualizacaoCertificadosUEFI'; '13' = 'Invoke-SelecaoSemBackup'; '14' = 'Request-ReparoOfflineVolume' }
foreach ($fn in @($Script:Despachos.Values) + @('Clear-Prefetch', 'Clear-UserTemp', 'Show-NavegadoresDetectados')) { Set-Mock $fn ([scriptblock]::Create("[CmdletBinding()] param([Parameter(ValueFromRemainingArguments = `$true)]`$Resto, [switch]`$Rapida, [switch]`$Forcar, [switch]`$ForcarNovaTentativa, `$Origem) Add-Chamada 'Despacho:$fn'")) }
Set-Respostas (@($Script:Despachos.Keys) + @('0'))
$null = Get-SaidaObjetos { Show-MenuTecnico }
Test-Caso -Id 'M13' -Tipo Contrato 'Opções 1–14 chamam o mesmo executor da rc1 (uma vez cada) e 0 sai' {
    $falta = @($Script:Despachos.Keys | Where-Object { (Get-Chamadas ("Despacho:{0}" -f $Script:Despachos[$_])) -ne 1 })
    $menuOk -and ($falta.Count -eq 0) -and ((Get-Chamadas 'Read-Host') -eq 15) -and ((Get-Chamadas 'Despacho:Invoke-AtualizacaoCertificadosUEFI') -eq 1) }
Test-Caso -Id 'M14' -Tipo Contrato 'Parser: a cláusula "7" do menu técnico não referencia Invoke-AtualizacaoCertificadosUEFI' {
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $tk = $null; $er = $null; $ast = (Get-AstCodigo -Caminho $ScriptPath)
    $fn = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Show-MenuTecnico' }, $true)
    $sw = $fn.Find({ param($n) $n -is [System.Management.Automation.Language.SwitchStatementAst] }, $true)
    $c7 = @($sw.Clauses | Where-Object { $_.Item1.Extent.Text.Trim("'") -eq '7' })
    ($c7.Count -eq 1) -and ($c7[0].Item2.Extent.Text -notmatch 'Invoke-AtualizacaoCertificadosUEFI') -and ($c7[0].Item2.Extent.Text -match 'Start-SystemDiagnostics') }
}

# =============================================================================
if (Test-Grupo 'W') {
Write-Host ''; Write-Host '=== W — AUTOMAÇÃO E PUREZA ===' -ForegroundColor Cyan
Reset-Cenario
$wOk = (Test-FuncaoExiste 'Show-TelaPrincipal')
Set-Mock 'Test-TPM' { Add-Chamada 'Coleta:TPM'; return (New-FixturaTPM 'Conforme') }
Set-Mock 'Test-SecureBoot' { Add-Chamada 'Coleta:SecureBoot'; return (New-FixturaSecureBoot 'Ativo') }
Set-Mock 'Get-InventarioCertificadosUEFI' { Add-Chamada 'Coleta:UEFI'; return (New-FixturaUEFI -Status 'Updated') }
Set-RotaCim 'Win32_LogicalDisk' { param($f) [pscustomobject]@{ DeviceID = 'C:'; Size = [double]200GB; FreeSpace = [double]82GB } }
$Script:Silencioso = $true
$w1 = @(Get-RegistrosConsole -ManterSilencioso { $null = Start-SystemDiagnostics -Forcar -Origem 'Corporativo' })   # 7.7 — registros de console (objetos)
Test-Caso -Id 'W1' -Tipo Positivo 'Silencioso (automação): diagnóstico sem nenhuma saída decorativa no console' { $w1.Count -eq 0 }
$w2 = @(Get-RegistrosConsole -ManterSilencioso { Show-Cabecalho })
Test-Caso -Id 'W2' -Tipo Positivo 'Silencioso: cabeçalho não é desenhado' { $w2.Count -eq 0 }
Test-Caso -Id 'W3' -Tipo Regressao 'Silencioso: a tela principal só lista o menu (sem cabeçalho nem painel)' {
    if (-not $wOk) { return $false }
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 100; Altura = 30 } }
    $o = Get-SaidaObjetos { Show-TelaPrincipal } -ManterSilencioso   # 7.7 — objetos
    (@(Get-OpcoesMenuTela -Linhas $o.Linhas | Where-Object { $_.Rotulo -ceq 'Perfis SEM BACKUP — seleção' }).Count -ge 1) -and   # 7.9 — rótulo da 13
    ((Get-QtdComSegmento $o '(?i)SEGURANÇA DO SISTEMA') -eq 0) -and ((Get-QtdComSegmento $o ('(?i)' + [regex]::Escape($Script:AppNome))) -eq 0) -and ((Get-QtdComSegmento $o '(?i)Políticas de perfis') -eq 0) }   # 7.5: rótulo do atalho 13; resumo das políticas só na tela completa
Test-Caso -Id 'W4' -Tipo Contrato 'Parser: renderizador e modelos só chamam funções puras (sem CIM, Registro, TPM, serviços, NTP, tarefas, $Host, estado global)' {
    if (-not $wOk) { return $false }
    # 7.6 — o código sob teste é a entrada + o módulo (Tools\CodigoFonte.ps1), não só a entrada
    $tk = $null; $er = $null; $ast = (Get-AstCodigo -Caminho $ScriptPath)
    # lista declarada no próprio script (fonte única com Tools\Test-Pacote.ps1, grupo PUREZA)
    $puras = @($Script:FuncoesPurasTela)
    if ((@('Get-ModeloPainel', 'Get-ModeloMenuTecnico', 'Format-TelaPrincipal', 'Add-LinhasPainel', 'Add-LinhasMenu', 'Get-StatusAgregadoDiagnostico') | Where-Object { $puras -notcontains $_ }).Count) { return $false }
    $permitidos = @($puras) + @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'New-Object', 'Format-Bytes')
    $ruim = @()
    foreach ($n in $puras) {
        $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)
        if (-not $f) { $ruim += "$n (ausente)"; continue }
        # rc3 — detector único do harness (o mesmo do Tools\Test-Pacote.ps1)
        $ruim += @(Get-ImpurezasFuncao -Funcao $f -Permitidos $permitidos | ForEach-Object { "$n -> $_" })
    }
    if ($ruim.Count) { Write-Host ('      impurezas: {0}' -f ($ruim -join '; ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'W5' -Tipo Contrato 'Renderização direta sob a sandbox não gera violação nem chamada ao Windows' {
    if (-not $wOk) { return $false }
    Clear-Chamadas
    foreach ($f in (Get-FixturasPainel)) { Set-EstadoFixtura -Fixtura $f
        $m = Get-ModeloMenuTecnico -Administrador $f.Administrador -PermitirUEFI $true -Simulacao $f.Simulacao -Autorizacao365 (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos365') -AutorizacaoManual (Get-DecisaoAutorizacaoExclusao -Politica 'Manual') -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio')
        $null = Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $m -Largura 100 -Altura 30
        $l = New-Object System.Collections.ArrayList; Add-LinhasDetalhes -Destino $l -Seguranca $f.Seguranca -Painel (Get-ModeloPainelAtual) -Tentativa $f.Tentativa -SolicitacaoUEFI $f.SolicitacaoUEFI -LogCompleto $Script:FixturaLog -Largura 80 }
    Reset-Cenario
    ((Get-Chamadas 'Coleta:*') -eq 0) -and ((Get-Chamadas 'CIM:*') -eq 0) }
}

# =============================================================================
Remove-SandboxTmp
exit (Write-ResumoSuite -ArquivoResultado $ArquivoResultado)
