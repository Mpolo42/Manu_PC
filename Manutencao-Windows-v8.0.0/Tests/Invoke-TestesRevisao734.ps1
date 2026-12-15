#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.3.4 — pedido do usuário: "retire o bloqueio de exclusão de perfis e backup, e coloque as informações
    que tinham de cabeçalho antes". Decisões dele: REMOVER AS TRAVAS DO CÓDIGO; tipos removíveis DOMÍNIO e CONTA
    LOCAL (Entra ID continua sempre preservado); SEM BACKUP em todas as regras (Local >180 dias inclusive); AD >9
    meses e Local >365 dias também liberadas, sem backup. A tela principal enxuta volta a ter o cabeçalho COMPLETO.
    Portátil: só fixturas, dublês e AST; nada real é removido, copiado nem alterado.

.DESCRIPTION
    Grupos:
      V  paridade com a 7.3.3 (impressao-funcoes-v7.3.3.json): 455 funções; assinaturas iguais salvo a declarada
         ("ASSINATURA:" — Get-ModeloEstadoTela sem -Administrador); corpos alterados e constantes EXATAMENTE os
         declarados para 7.3.4-sem-travas; esquema com as mesmas 67 chaves e as antigas travas LEGADAS;
      L  linhagem (7.3.4 deriva da 7.3.3-tela-imagem; ZIP de origem com hash exato) e versão coerente;
      C  cabeçalho completo de volta na tela principal (moldura e faixa, "PC: ... · privilégio" com a versão,
         identidade, contexto do domínio/consulta AD) e a linha de estado sem os blocos que voltaram ao
         cabeçalho; larguras 20–160 e alturas 14–50 sem linha maior que a janela e com 0–14 sempre;
      A  autorização SEM TRAVAS: nenhuma chave decide; domínio, conta local e órfão local liberados; Entra ID e
         identidade indeterminada nunca; AD >9 meses só domínio; trava destrutiva da execução e Auditoria
         continuam bloqueando; nenhum código de motivo das travas sobrou no código (parser);
      B  SEM BACKUP: decisão (Backup Nenhum, sem BackupVerificado), executor (Backup-UserProfile nunca chamado,
         etapa Backup NaoSeAplica, uma revalidação a menos), plano e totais "SEM BACKUP"; nenhum chamador de
         Backup-UserProfile no código (parser);
      K  configuração: config antigo com as travas carrega SEM erro (chaves legadas com aviso), DestinoBackup
         não gera mais erro de coerência, config.json entregue sem as chaves, esquema JSON com deprecated;
         configuração inválida continua travando as operações destrutivas; tipo inválido continua erro;
      P  proteções intactas: proteção comprovada bloqueia, Entra ID preservado, "EXCLUIR <n>" exato, revalidação
         aborta com a trava destrutiva antes de consultar o perfil, Auditoria só avalia;
      T  telas: Configurações sem os itens 7, 8, 9, 11, 14–18 (digitá-los explica o porquê; nada muda), notas
         e painel de políticas "HABILITADA"/"SEM BACKUP", ajuda da opção 13 e cabeçalho do log sem as chaves.
    Tipos: Reproducao (falha na 7.3.3 — controle negativo), Positivo, Regressao, Contrato. Read-Host,
    Clear-Host, as gravações, o executor e o mecanismo de remoção são dublês; dados fictícios.

.EXAMPLE
    .\Invoke-TestesRevisao734.ps1
    .\Invoke-TestesRevisao734.ps1 -ScriptPath ..\..\Manutencao-Windows-v7.3.3\Manutencao-Windows.ps1   # controle negativo
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('V', 'L', 'C', 'A', 'B', 'K', 'P', 'T'),
    [switch]$Detalhado
)

$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Revisao734'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('V', 'L', 'C', 'A', 'B', 'K', 'P', 'T') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw734semtravas'
. (Join-Path $raizTestes 'Fixturas-Painel.ps1')
. (Join-Path $raizTestes 'TelaObjetos.ps1')
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
Write-Host ("Script: {0} | importação: {1} ({2} definições) | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $plano.Definicoes, $PSVersionTable.PSVersion) -ForegroundColor Gray

# Parâmetros da entrada lidos pelas funções (escopo da suíte, como na importação real)
$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false; $Modo = 'Interativo'
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $RelatorioHtml = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
function Test-FuncaoExiste { param([string]$Nome) return [bool](Get-Command -Name $Nome -CommandType Function -ErrorAction SilentlyContinue) }
function Get-LogJ { return (@($Script:Log) -join "`n") }
$raiz = Split-Path -Parent $ScriptPath
$Script:FxT = @{}; foreach ($f in (Get-FixturasPainel)) { $Script:FxT[$f.Nome] = $f }
$Script:Rel734 = '7.3.4-sem-travas'
# 7.3.5 — contrato POR RELEASE: a partir da 7.3.5-cabecalho-proposta o cabeçalho segue a proposta visual (título e versão na mesma linha,
# "Windows | PC | IP | privilégio", conta e contexto em cinza, bloco "Segurança do sistema"); contra a 7.3.4, o contrato da 7.3.4
$Script:Desde735 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.5-cabecalho-proposta'
# as chaves das antigas travas e do backup (7.3.4: LEGADAS — aceitas, sem efeito)
$Script:ChavesTravaT = @('ExcluirContasLocais', 'PermitirPoliticaLocal180', 'PermitirPoliticaAD9Meses', 'PermitirPoliticaLocal365', 'PermitirSelecaoSemBackup',
                         'VersaoRegraSelecaoSemBackup', 'PermitirRemoverPerfilDominio', 'PermitirRemoverContaLocal', 'PermitirRemoverPerfilEntraID',
                         'DestinoBackup', 'VerificarIntegridadeBackupPorHash')
$Script:OrdemAprovadaT = @(1, 2, 3, 4, 6, 7, 9, 8, 11, 12, 14, 5, 13, 10, 0)
$Script:SecoesT = @('--- LIMPEZA E MANUTENÇÃO ---', '--- DIAGNÓSTICO ---', '--- SISTEMA E SEGURANÇA ---', '--- PERFIS DE USUÁRIO ---', '--- CONFIGURAÇÃO ---')
# 7.3.6 — contrato POR RELEASE nos casos marcados "7.3.6+": o grupo "Rede e impressão" (15 Rede, 16 Impressão) entra antes de
# "Configuração" — na ordem aprovada e como 6ª seção —; até a 7.3.5 valem as listas acima (Test-ReleaseAtualDesde, do Harness)
$Script:Desde736 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '7.3.6-rede-impressao'
if ($Script:Desde736) {
    $Script:OrdemAprovadaT = @(1, 2, 3, 4, 6, 7, 9, 8, 11, 12, 14, 5, 13, 15, 16, 10, 0)
    $Script:SecoesT = @('--- LIMPEZA E MANUTENÇÃO ---', '--- DIAGNÓSTICO ---', '--- SISTEMA E SEGURANÇA ---', '--- PERFIS DE USUÁRIO ---', '--- REDE E IMPRESSÃO ---', '--- CONFIGURAÇÃO ---')
}
# 8.0.0 — contrato POR RELEASE nos casos marcados "8.0.0+": o grupo "Atendimento" (17 Análise de problemas, 18 Programas e
# inicialização, 19 Atendimento) entra depois de "Rede e impressão" e antes de "Configuração" — na ordem aprovada e como 7ª
# seção (Get-AcrescimosContrato, do Harness) —; com ele, a tela principal fica mais alta (MUDANÇA DE CONTRATO medida na revisão
# da rodada, Revisao800 M6): em 120 colunas a menor altura do nível 0 passa a 51 (título, três opções e a linha em branco a
# mais) e, em 80 colunas, a menor altura sem páginas passa a 28
$Script:Desde800 = Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte'
if ($Script:Desde800) {
    $Script:OrdemAprovadaT = @(1, 2, 3, 4, 6, 7, 9, 8, 11, 12, 14, 5, 13, 15, 16, 17, 18, 19, 10, 0)
    $Script:SecoesT = @('--- LIMPEZA E MANUTENÇÃO ---', '--- DIAGNÓSTICO ---', '--- SISTEMA E SEGURANÇA ---', '--- PERFIS DE USUÁRIO ---', '--- REDE E IMPRESSÃO ---', '--- ATENDIMENTO ---', '--- CONFIGURAÇÃO ---')
}
$Script:AltCompletaT = if ($Script:Desde800) { 51 } else { 50 }   # 120 colunas: tela completa (nível 0)
$Script:AltOitentaT = if ($Script:Desde800) { 28 } else { 25 }    # 80 colunas: as opções todas, sem moldura e sem páginas
$Script:OpcoesMenuT = @(Get-OpcoesMenuContrato -ScriptPath $ScriptPath)   # 0–14 até a 7.3.5; 0–16 desde a 7.3.6 (Harness)

function Reset-CenarioT {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear()
    Set-EstadoFixtura -Fixtura $Script:FxT['TodosConformes']
    $Script:NaoPausar = $true; $Script:Silencioso = $true; $Script:PaginaTela = 0
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false; $Script:Estado.PoliticaAtiva = 'Manual'
    Set-Mock 'Start-Sleep' { param($Seconds, $Milliseconds) Add-Chamada 'Pausa' }
    Set-Mock 'Clear-Host' { Add-Chamada 'Limpou' }
    Set-Mock 'Set-Content' { Add-Chamada 'Gravou:Set-Content' }; Set-Mock 'Out-File' { Add-Chamada 'Gravou:Out-File' }
    Set-LarguraT 120 40
}
function Set-LarguraT { param([int]$L, [int]$A = 40)
    $Script:DimT = [pscustomobject]@{ Largura = $L; Altura = $A }
    Set-Mock 'Get-DimensoesConsole' { $Script:DimT } }
function Set-RespostasT { param([object[]]$R = @())
    $Script:FilaT = New-Object System.Collections.Queue; foreach ($x in @($R)) { $Script:FilaT.Enqueue($x) }
    $Script:LeiturasT = 0
    Set-Mock 'Read-Host' { param($Prompt) $Script:LeiturasT++; Add-Chamada ('Pergunta:{0}' -f $Prompt); if ($Script:LeiturasT -gt 40) { throw 'LACO: perguntas demais' }
        if ($Script:FilaT.Count) { return $Script:FilaT.Dequeue() }; return '0' } }
function Set-OperadorT { $Script:NaoPausar = $false; $Script:Silencioso = $false }
function Test-TudoT { param([System.Collections.IDictionary]$Partes, [string]$Diag = '')
    $ruins = @($Partes.Keys | Where-Object { -not $Partes[$_] })
    if ($ruins.Count) { Write-Host ('      falhou: {0}{1}' -f ($ruins -join ', '), $(if ($Diag) { ' | ' + $Diag } else { '' })) -ForegroundColor Yellow }
    return ($ruins.Count -eq 0) }
# texto de cada linha da tela (os segmentos da MESMA linha, na ordem; nunca entre linhas) — pelo leitor de objetos
# Get-TextosSegmentos (Tests\TelaObjetos.ps1), como Get-TextoTelaT/Get-TextoTelaP das suítes 7101–7120 (770 O1)
function Get-LinhasTextoT { param($Linhas) @(@($Linhas) | ForEach-Object { (Get-TextosSegmentos $_) -join '' }) }
# Tela principal ENXUTA de uma fixtura (os mesmos modelos de Show-TelaPrincipal). -Administrador só se o release em teste ainda o aceitar (7.3.3).
function Get-TelaE { param([string]$Nome, [int]$L, [int]$A, [switch]$SemAdm, [scriptblock]$Preparar = {})
    Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; if ($SemAdm) { $Script:Ambiente.Administrador = $false }; & $Preparar
    $cab = Get-ModeloCabecalhoAtual
    $argsE = @{ Painel = (Get-ModeloPainelAtual); Politicas = (Get-ModeloPoliticasAtual); Cabecalho = $cab; Simulacao = ([bool]$Script:Estado.Simulacao) }
    if ((Get-Command Get-ModeloEstadoTela).Parameters.ContainsKey('Administrador')) { $argsE.Administrador = [bool]$Script:Ambiente.Administrador }
    # 8.0.0+: como Show-TelaPrincipal, o estado leva o índice de saúde (o bloco "Saúde:" da linha de estado) — a tela real
    if ((Get-Command Get-ModeloEstadoTela).Parameters.ContainsKey('Saude')) { $argsE.Saude = Get-ModeloSaudeAtual }
    $est = Get-ModeloEstadoTela @argsE
    Format-TelaPrincipalEnxuta -Cabecalho $cab -Menu (Get-ModeloMenuAtual) -Estado $est -Largura $L -Altura $A }
# Tela pelo caminho REAL (Show-TelaPrincipal) com o tamanho simulado
function Get-TelaRealT { param([string]$Nome, [int]$L, [int]$A, [switch]$SemAdm)
    Reset-CenarioT; Set-EstadoFixtura -Fixtura $Script:FxT[$Nome]; if ($SemAdm) { $Script:Ambiente.Administrador = $false }; Set-LarguraT $L $A
    $Script:Silencioso = $false
    try { $null = & { Show-TelaPrincipal } 6> $null } finally { $Script:Silencioso = $true }
    $Script:UltimaTela }
# evidência e referência FICTÍCIAS para a decisão única (agora fixo, UTC)
$Script:AgoraT = [datetime]::SpecifyKind([datetime]'2026-11-23T12:00:00', 'Utc')
$Script:RefT = [pscustomobject]@{ Vigente = $true; AgoraUtc = $Script:AgoraT; Motivo = '' }
function New-LocalT { param([double]$Dias) [pscustomobject]@{ Estado = 'Valido'; UltimoUsoUtc = $Script:AgoraT.AddDays(-$Dias); Fonte = 'Win32_UserProfile.LastUseTime'; Confiabilidade = 'Confiavel'; AuxiliarMaisRecente = $false; Motivo = '' } }
function New-EvidenciaT { param([string]$Tipo = 'Local', [double]$Dias = 200, [string[]]$Protecoes = @(), [switch]$SemPerfil)
    [pscustomobject]@{ Tipo = $Tipo; SemPerfil = [bool]$SemPerfil; Local = (New-LocalT $Dias); AD = $null; Protecoes = @($Protecoes) } }
function Get-PermT { param([string]$Tipo, $Config = (Get-DefaultConfig), [bool]$Destrutivo = $false, [string]$ModoEf = 'Interativo', [bool]$SemPerfil = $false)
    $p = [ordered]@{}; foreach ($r in 'Local180', 'AD9Meses', 'Local365', 'SemBackupSelecao') { $p[$r] = Get-AutorizacaoRegra -Regra $r -Tipo $Tipo -Config $Config -ModoEfetivo $ModoEf -DestrutivoBloqueado $Destrutivo -SemPerfil $SemPerfil }
    [pscustomobject]$p }
# config com TODAS as antigas travas num valor (para provar que nenhum valor decide)
function New-ConfigTravasT { param([bool]$Valor)
    $c = Get-DefaultConfig
    foreach ($k in $Script:ChavesTravaT) { if ($Script:Schema[$k].Tipo -eq 'bool') { $c[$k] = $Valor } }
    $c.VersaoRegraSelecaoSemBackup = $(if ($Valor) { 1 } else { 0 }); $c.DestinoBackup = $(if ($Valor) { 'D:\Backups\Perfis' } else { '' })
    $c.VersaoConfig = $(if ($Valor) { 2 } else { 1 }); $c.DiasInatividade = $(if ($Valor) { 180 } else { 90 }); $c.PerfisInativosADSemBackup = $Valor
    return $c }

# =============================================================================
#  V — PARIDADE COM A 7.3.3
# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.3.3 (455 FUNÇÕES, ASSINATURAS, CONSTANTES, ESQUEMA) ===' -ForegroundColor Cyan
$Script:ImpressaoBase734 = [IO.File]::ReadAllText((Join-Path $raizTestes 'impressao-funcoes-v7.3.3.json')) | ConvertFrom-Json
function Get-HashTexto734T { param([string]$Texto)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($Texto -replace "`r`n", "`n"))))).Replace('-', '') } finally { $sha.Dispose() } }
function Get-ImpressaoAtual734T {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $fn = [ordered]@{}; $assin = [ordered]@{}; $atrTextos = [ordered]@{}; $atr = [ordered]@{}
    foreach ($f in @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))) {
        $fn[$f.Name] = Get-HashTexto734T $f.Extent.Text
        $p = if ($f.Body.ParamBlock) { @($f.Body.ParamBlock.Parameters) } else { @($f.Parameters) }
        $assin[$f.Name] = Get-HashTexto734T ((@($p | ForEach-Object { $_.Extent.Text -replace '\s+', ' ' })) -join ' | ')
    }
    foreach ($a in @(Get-ArquivosFuncoesModulo -Caminho $ScriptPath)) {
        $tk = $null; $er = $null; $arq = [System.Management.Automation.Language.Parser]::ParseFile($a, [ref]$tk, [ref]$er)
        foreach ($s in $arq.EndBlock.Statements) {
            if ($s -isnot [System.Management.Automation.Language.AssignmentStatementAst]) { continue }
            $k = $s.Left.Extent.Text
            if ($k -in @('$Script:ModuloEmpacotado', '$Script:ArquivosEmpacotados')) { continue }
            if ($atrTextos.Contains($k)) { $atrTextos[$k] += "`n" + $s.Extent.Text } else { $atrTextos[$k] = $s.Extent.Text }
        }
    }
    foreach ($k in $atrTextos.Keys) { $atr[$k] = Get-HashTexto734T $atrTextos[$k] }
    [pscustomobject]@{ Funcoes = $fn; Assinaturas = $assin; Atribuicoes = $atr }
}
$Script:ImpressaoAtual734 = Get-ImpressaoAtual734T
$Script:Decl734 = $Script:AlteracoesDeclaradasPorVersao[$Script:Rel734]

Test-Caso -Id 'V1' -Tipo Contrato 'Todas as 455 funções da 7.3.3 continuam presentes; assinaturas IGUAIS, salvo exatamente a declarada com "ASSINATURA:" (Get-ModeloEstadoTela sem -Administrador)' {
    $base = $Script:ImpressaoBase734; $atual = $Script:ImpressaoAtual734
    if (-not $Script:Decl734) { return $false }
    $faltam = @($base.Funcoes.PSObject.Properties.Name | Where-Object { -not $atual.Funcoes.Contains($_) })
    $assin = @($base.Assinaturas.PSObject.Properties | Where-Object { $atual.Assinaturas.Contains($_.Name) -and $atual.Assinaturas[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name } | Sort-Object)
    $declAssin = @($Script:Decl734.Keys | Where-Object { "$($Script:Decl734[$_])" -cmatch '^ASSINATURA:' } | Sort-Object)
    $postAlt = Get-AlteracoesPosteriores -Versao $Script:Rel734
    $fora = @($assin | Where-Object { $declAssin -notcontains $_ -and -not $postAlt.Contains($_) })
    Test-TudoT ([ordered]@{ base455 = ($base.Total -eq 455) -and (@($base.Funcoes.PSObject.Properties).Count -eq 455); nenhumaFalta = ($faltam.Count -eq 0)
        assinaturasDeclaradas = ($fora.Count -eq 0) -and (@($declAssin | Where-Object { $assin -notcontains $_ }).Count -eq 0); uma = ((@($declAssin) -join ',') -ceq 'Get-ModeloEstadoTela')
        aninhada = $atual.Funcoes.Contains('New-DefNavegador') }) ('faltam: {0} | assinaturas: {1}' -f ($faltam -join ','), ($assin -join ',')) }
Test-Caso -Id 'V2' -Tipo Contrato 'Corpos alterados contra a 7.3.3 = EXATAMENTE os 38 declarados para 7.3.4-sem-travas, cada um com motivo; nenhuma função nova; 455 funções' {
    $base = $Script:ImpressaoBase734; $atual = $Script:ImpressaoAtual734
    $decl = $Script:Decl734; $novasDecl = $Script:FuncoesNovasPorVersao[$Script:Rel734]
    if (-not $decl -or $null -eq $novasDecl) { return $false }
    $mudaram = @($base.Funcoes.PSObject.Properties | Where-Object { $atual.Funcoes.Contains($_.Name) -and $atual.Funcoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name })
    $novas = @($atual.Funcoes.Keys | Where-Object { -not $base.Funcoes.PSObject.Properties[$_] })
    $postAlt = Get-AlteracoesPosteriores -Versao $Script:Rel734; $postNovas = Get-FuncoesNovasPosteriores -Versao $Script:Rel734
    $ruins = @($mudaram | Where-Object { -not $decl.Contains($_) -and -not $postAlt.Contains($_) }) + @($decl.Keys | Where-Object { $mudaram -notcontains $_ -or -not "$($decl[$_])".Trim() }) +
             @($novas | Where-Object { -not $novasDecl.Contains($_) -and -not $postNovas.Contains($_) })
    Test-TudoT ([ordered]@{ declaradas = ($ruins.Count -eq 0); trintaOito = ($decl.Count -eq 38); nenhumaNova = ($novasDecl.Count -eq 0)
        total455 = ($atual.Funcoes.Count -eq (455 + @($postNovas.Keys | Where-Object { $novas -contains $_ }).Count)) }) ('divergentes: {0}' -f ($ruins -join ',')) }
Test-Caso -Id 'V3' -Tipo Contrato 'Constantes de primeiro nível: nenhuma removida; alteradas/novas = exatamente as cinco declaradas ($Script:Versao, $Script:Schema, $Script:ExplicacoesMenu, $Script:TarefasLegadasMapeadas, $Script:TarefasDescontinuadas)' {
    $base = $Script:ImpressaoBase734; $atual = $Script:ImpressaoAtual734
    $decl = $Script:AtribuicoesPorVersao[$Script:Rel734]; if (-not $decl) { return $false }
    $faltam = @($base.Atribuicoes.PSObject.Properties.Name | Where-Object { -not $atual.Atribuicoes.Contains($_) })
    $tocadas = @($base.Atribuicoes.PSObject.Properties | Where-Object { $atual.Atribuicoes.Contains($_.Name) -and $atual.Atribuicoes[$_.Name] -cne $_.Value } | ForEach-Object { $_.Name }) +
               @($atual.Atribuicoes.Keys | Where-Object { -not $base.Atribuicoes.PSObject.Properties[$_] })
    $postAtr = Get-AtribuicoesPosteriores -Versao $Script:Rel734
    $ruins = @($tocadas | Where-Object { -not $decl.Contains($_) -and -not $postAtr.Contains($_) }) + @($decl.Keys | Where-Object { $tocadas -notcontains $_ -or -not "$($decl[$_])".Trim() })
    Test-TudoT ([ordered]@{ nenhumaFalta = ($faltam.Count -eq 0); exatas = ($ruins.Count -eq 0); cinco = ($decl.Count -eq 5) }) ('faltam: {0} | divergentes: {1}' -f ($faltam -join ','), ($ruins -join ',')) }
Test-Caso -Id 'V4' -Tipo Reproducao 'Esquema: as MESMAS 67 chaves, tipos e padrões; as 11 chaves das antigas travas e do backup são LEGADAS (motivo citando a 7.3.4); 16 legadas no total; config.schema.json as marca deprecated (7.3.6+: 71 chaves — as 67 e, pelo nome, as quatro da Rede e Impressão)' {
    $sch = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.schema.json')) | ConvertFrom-Json
    $leg = @($Script:Schema.Keys | Where-Object { $Script:Schema[$_].Contains('Legada') })
    $semLeg = @($Script:ChavesTravaT | Where-Object { -not $Script:Schema[$_].Contains('Legada') -or "$($Script:Schema[$_].Legada)" -notmatch '7\.3\.4|ignorad|SEMPRE preservados' })
    $padroes = @($Script:ChavesTravaT | Where-Object { $d = $Script:Schema[$_]; ($d.Tipo -eq 'bool' -and $d.Padrao -ne $false) -or ($_ -eq 'VersaoRegraSelecaoSemBackup' -and $d.Padrao -ne 0) -or ($_ -eq 'DestinoBackup' -and "$($d.Padrao)" -ne '') })
    $depr = @($Script:ChavesTravaT | Where-Object { -not ($sch.properties.$_ -and $sch.properties.$_.deprecated -eq $true) })
    # 7.3.6+: as chaves que os releases seguintes acrescentaram (Get-AcrescimosContrato, do Harness) entram pelo NOME; antes da 7.3.6, as 67
    $acrT = Get-AcrescimosContrato -ScriptPath $ScriptPath
    $chavesOkT = ($Script:Schema.Count -eq (67 + @($acrT.Chaves).Count)) -and (@(@($acrT.Chaves) | Where-Object { -not $Script:Schema.Contains($_) }).Count -eq 0)
    Test-TudoT ([ordered]@{ chaves = $chavesOkT; onzeLegadas = ($semLeg.Count -eq 0); dezesseis = ($leg.Count -eq 16)
        padroes = ($padroes.Count -eq 0); deprecated = ($depr.Count -eq 0); forcar = (-not $Script:Schema.ForcarEncerramentoProcessos.Contains('Legada')) }) ('sem legada: {0} | deprecated faltando: {1}' -f ($semLeg -join ','), ($depr -join ',')) }
}

# =============================================================================
#  L — LINHAGEM E VERSÃO
# =============================================================================
if (Test-Grupo 'L') {
Write-Host ''; Write-Host '=== L — LINHAGEM E VERSÃO 7.3.4 ===' -ForegroundColor Cyan
Test-Caso -Id 'L1' -Tipo Contrato 'Linhagem: 7.3.4-sem-travas (pai 7.3.3-tela-imagem) no manifesto; o atual é ele ou um descendente estrito; com a 7.3.4 atual, a origem é o ZIP da 7.3.3 com hash; descende da 7.3.3, 7.3.2, 7.3.1, 7.3.0-refatoracao e 7.12.0' {
    $m = Get-ManifestoLinhagem $raiz
    if (-not $m) { return $false }
    $no = @($m.Releases | Where-Object { $_.Id -ceq $Script:Rel734 }); $eh = ($m.Atual.Id -ceq $Script:Rel734)
    Test-TudoT ([ordered]@{
        no734 = ($no.Count -eq 1) -and ($no[0].Versao -ceq '7.3.4') -and ($no[0].Pai -ceq '7.3.3-tela-imagem')
        atual = $eh -or (Test-AncestralidadeRelease $m $m.Atual.Id $Script:Rel734 -Estrita)
        origem = ("$($m.OrigemAtual.Id)" -ceq "$($m.Atual.Pai)") -and ("$($m.OrigemAtual.ZipSha256)" -cmatch '^[0-9A-F]{64}$') -and $(if ($eh) { ("$($m.OrigemAtual.Arquivo)" -ceq 'Manutencao-Windows-v7.3.3.zip') -and ("$($m.OrigemAtual.Versao)" -ceq '7.3.3') } else { $true })
        descende = (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.3-tela-imagem' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.2-ajustes-visuais' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.1-tela-referencia' -Estrita) -and
                   (Test-AncestralidadeRelease $m $m.Atual.Id '7.3.0-refatoracao-7.12.0' -Estrita) -and (Test-AncestralidadeRelease $m $m.Atual.Id '7.12.0' -Estrita)
        historica = ($null -eq (Resolve-IdLinhagem $m '7.3.0')) }) ('origem: {0} {1}' -f $m.OrigemAtual.Id, $m.OrigemAtual.Arquivo) }
Test-Caso -Id 'L2' -Tipo Contrato 'Versão do release atual (7.3.4 ou descendente) coerente: $Script:Versao, manifesto (ModuleVersion, ReleaseIdentity, ReleaseNotes -> CHANGELOG existente), .bat (2x), config.json, README e .NOTES' {
    $v = "$Script:Versao"; $ve = [regex]::Escape($v); $m = Get-ManifestoLinhagem $raiz
    $man = Import-PowerShellDataFile -LiteralPath (Join-Path $raiz 'Modulo\ManutencaoWindows\ManutencaoWindows.psd1')
    $bat = [IO.File]::ReadAllText((Join-Path $raiz 'Manutencao-Windows.bat')); $cfg = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.json'))
    $ps1 = [IO.File]::ReadAllText($ScriptPath); $rd = @([IO.File]::ReadAllLines((Join-Path $raiz 'README.md')))[0]
    Test-TudoT ([ordered]@{ versao = [bool]$m -and ($v -ceq "$($m.Atual.Versao)") -and (($m.Atual.Id -ceq $Script:Rel734) -or (Test-AncestralidadeRelease $m $m.Atual.Id $Script:Rel734 -Estrita))
        modulo = ("$($man.ModuleVersion)" -ceq $v) -and [bool]$m -and ("$($man.PrivateData.PSData.ReleaseIdentity)" -ceq "$($m.Atual.Id)")
        notas = ("$($man.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $raiz ('CHANGELOG-v{0}.md' -f $v)))
        bat = ($bat -match "LAUNCHER\s+v$ve(\s|$)") -and ($bat -match "Unificada v$ve - launcher"); config = ($cfg -match "Unificada v$ve "); readme = ($rd -match "v$ve(\s|$)")
        notes = ($ps1 -match "Versão \.+:\s*$ve(\s|$)") }) }
}

# =============================================================================
#  C — CABEÇALHO COMPLETO DE VOLTA
# =============================================================================
if (Test-Grupo 'C') {
Write-Host ''; Write-Host '=== C — CABEÇALHO COMPLETO DE ANTES NA TELA PRINCIPAL ===' -ForegroundColor Cyan
$Script:PadraoIdT = '^(Conta \(sessão e execução\):|Conta da sessão:|Conta de execução:|Sessão interativa:|Usuário logado:)'
Test-Caso -Id 'C1' -Tipo Reproducao 'Tela principal REAL (Show-TelaPrincipal) em 120x50: moldura e faixa, "PC: PC-EXEMPLO · Windows 11 · IP 192.168.0.10 · Administrador" com "v<versão> · Interface técnica · Interativo", "Conta (sessão e execução):", "Domínio da máquina:" e a linha de estado SEM "Privilégio:"; menu, seções e "[ 0] Sair" como na 7.3.3 (7.3.6+: seis seções — "--- REDE E IMPRESSÃO ---" antes de "--- CONFIGURAÇÃO ---" — e 15 e 16 antes de 10 na ordem)' {
    $t = Get-TelaRealT 'TodosConformes' 120 $Script:AltCompletaT   # 8.0.0+: 120x51, a menor altura do nível 0 (exata)
    if (-not $t) { return $false }
    $ls = @($t.Linhas); $tx = @(Get-LinhasTextoT $ls); $op = @(Get-OpcoesMenuTela -Linhas $ls | Sort-Object Linha)
    $iPc = @(for ($i = 0; $i -lt $tx.Count; $i++) { if ($tx[$i] -cmatch $(if ($Script:Desde735) { '^ Windows 11 \| PC-EXEMPLO \| IP 192\.168\.0\.10 \| Administrador$' } else { '^ PC: PC-EXEMPLO · Windows 11 · IP 192\.168\.0\.10 · Administrador\s' })) { $i } })   # 7.3.5+: linha do sistema da proposta
    $iEst = @(for ($i = 0; $i -lt $tx.Count; $i++) { if ($tx[$i] -cmatch $(if ($Script:Desde800) { '^ Saúde: ' } elseif ($Script:Desde735) { '^ Perfis: ' } else { '^ Segurança: ' })) { $i } })   # 7.3.5+: a linha de estado não repete o bloco "Segurança do sistema"
    # 8.0.0+: o bloco "Saúde:" (Get-BlocoSaudeTela) abre a linha de estado, logo antes de "Perfis:" (com o bloco na tela a
    # Segurança não se repete no estado); sem avaliação, "não avaliada (opções 7 e 17)" — exato, na mesma linha
    $iSec = @(foreach ($s in $Script:SecoesT) { Get-IndiceLinhaTela -Linhas $ls -Texto $s })
    $o0 = @($op | Where-Object Numero -eq 0)
    Test-TudoT ([ordered]@{ layout = ("$($t.Layout)" -ceq 'Enxuta') -and ($t.Nivel -eq 0) -and (-not $t.Excede) -and ((-not $Script:Desde800) -or ((@($t.Linhas).Count + 1) -eq 51))
        moldura = if ($Script:Desde735) { (@(Find-SegmentoTela -Linhas $ls -Padrao '^={20,}$').Count -eq 0) -and (@(Find-SegmentoTela -Linhas @(, $ls[0]) -Texto 'Manutenção Windows' -Cor 'Cyan').Count -eq 1) } else { (@(Find-SegmentoTela -Linhas @($ls[0], $ls[2]) -Padrao '^={60,}$' -Cor 'Cyan').Count -eq 2) -and (@(Find-SegmentoTela -Linhas @(, $ls[1]) -Texto 'MANUTENÇÃO WINDOWS  |  PAINEL TÉCNICO' -Cor 'Cyan').Count -eq 1) }
        pc = ($iPc.Count -eq 1) -and $(if ($Script:Desde735) { $tx[0] -cmatch ('^ Manutenção Windows\s{{2,}}v{0} · Interface técnica · Interativo$' -f [regex]::Escape("$Script:Versao")) } else { $tx[$iPc[0]] -cmatch ('v{0} · Interface técnica · Interativo\s*$' -f [regex]::Escape("$Script:Versao")) })
        identidade = (@($tx | Where-Object { $_ -cmatch '^ Conta \(sessão e execução\): PC-EXEMPLO\\tecnico\s*$' }).Count -eq 1) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '^Usuário logado:').Count -eq 0)
        contexto = (@($tx | Where-Object { $_ -cmatch '^ Domínio da máquina: grupo de trabalho WORKGROUP \| Autoridade da sessão: PC-EXEMPLO \(conta local\)' }).Count -eq 1)
        estado = ($iEst.Count -eq 1) -and ($iEst[0] -gt $iPc[0]) -and ($tx[$iEst[0]] -cmatch 'Perfis: exclusão habilitada') -and ($tx[$iEst[0]] -cmatch 'Simulação: não') -and ($tx[$iEst[0]] -cnotmatch 'Privilégio:') -and
                 ((-not $Script:Desde800) -or ($tx[$iEst[0]] -cmatch '^ Saúde: não avaliada \(opções 7 e 17\)   Perfis: '))
        secoes = (@($iSec | Where-Object { $_ -lt 0 }).Count -eq 0) -and ((@($iSec) -join ',') -ceq (@($iSec | Sort-Object) -join ','))
        ordem = ((@($op | ForEach-Object Numero) -join ',') -ceq ($Script:OrdemAprovadaT -join ','))
        sair = ($o0.Count -eq 1) -and ($o0[0].Rotulo -ceq 'Sair') }) ('nível {0}, linhas {1}, pc {2}, estado {3}' -f $t.Nivel, $ls.Count, ($iPc -join ','), ($iEst -join ',')) }
Test-Caso -Id 'C2' -Tipo Reproducao 'Os blocos que voltaram ao CABEÇALHO saíram da linha de estado: consulta AD no contexto (acima do estado), contas diferentes com os rótulos inequívocos, sem elevação "Sem elevação" na linha do PC e "[ADM] = requer administrador" no estado' {
    Reset-CenarioT
    $ad = @(Get-LinhasTextoT (Get-TelaE 'AdIndisponivel' 120 50).Linhas)
    $outra = @(Get-LinhasTextoT (Get-TelaE 'ExecucaoOutraConta' 120 50).Linhas)
    $semAdm = Get-TelaE 'TodosConformes' 120 50 -SemAdm; $sa = @(Get-LinhasTextoT $semAdm.Linhas)
    $iAd = @(for ($i = 0; $i -lt $ad.Count; $i++) { if ($ad[$i] -cmatch 'Consulta AD: indisponível') { $i } }); $iEst = @(for ($i = 0; $i -lt $ad.Count; $i++) { if ($ad[$i] -cmatch $(if ($Script:Desde800) { '^ Saúde: ' } elseif ($Script:Desde735) { '^ Perfis: ' } else { '^ Segurança: ' })) { $i } })
    Test-TudoT ([ordered]@{ consultaAD = ($iAd.Count -eq 1) -and ($iEst.Count -eq 1) -and ($iAd[0] -lt $iEst[0]) -and ($ad[$iEst[0]] -cnotmatch 'Consulta AD')
        contas = (@($outra | Where-Object { $_ -cmatch '^ Conta da sessão: EMPRESA\\maria' }).Count -eq 1) -and (@($outra | Where-Object { $_ -cmatch '^ Conta de execução: EMPRESA\\suporte\.admin' }).Count -eq 1)
        semElevacao = (@($sa | Where-Object { $_ -cmatch $(if ($Script:Desde735) { '^ Windows 11 \| PC-EXEMPLO \| .*\| Sem elevação$' } else { '^ PC: PC-EXEMPLO .*· Sem elevação\s' }) }).Count -eq 1) -and (@(Find-SegmentoTela -Linhas $semAdm.Linhas -Padrao 'Sem elevação' -Cor 'Yellow').Count -ge 1) -and
                      (@(Find-SegmentoTela -Linhas $semAdm.Linhas -Texto '[ADM] = requer administrador' -Cor 'Yellow').Count -eq 1)
        semPrivilegio = (@(@($ad) + @($outra) + @($sa) | Where-Object { $_ -cmatch 'Privilégio:' }).Count -eq 0) }) }
Test-Caso -Id 'C3' -Tipo Contrato 'Larguras 20–160 x alturas 14–50 (seis fixturas, com e sem elevação): nenhuma linha passa da janela; opções 0–14 sempre — 7.3.6+: 0–16 — (páginas quando não cabe, cada página cabe); identidade e versão presentes; "SEM BACKUP" nunca partido' {
    $ruim = @()
    foreach ($n in 'TodosConformes', 'AdIndisponivel', 'ModoSimulacao', 'ExecucaoOutraConta', 'IdentidadeLonga', 'SessaoSistema') { foreach ($w in 20, 30, 40, 60, 80, 120, 160) { foreach ($a in 14, 25, 50) { foreach ($sa in $false, $true) {
        $t = Get-TelaE $n $w $a -SemAdm:$sa; $ls = @($t.Linhas)
        $pags = @(if (@($t.Paginas).Count -gt 1) { @($t.Paginas) } else { , @($ls) })
        $op = @(foreach ($pg in $pags) { Get-OpcoesMenuTela -Linhas @($pg) }); $num = @($op | ForEach-Object Numero | Sort-Object -Unique)
        $largas = @($ls | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) }).Count + @(foreach ($pg in $pags) { @($pg) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) } }).Count
        $cabe = if (@($t.Paginas).Count -gt 1) { @($pags | Where-Object { (@($_).Count + 1) -gt $a }).Count -eq 0 } else { ($ls.Count + 1) -le $a -or $t.Excede }
        $ops = ((@($num) -join ',') -ceq ($Script:OpcoesMenuT -join ','))   # 7.3.6+: 0–16 (Get-OpcoesMenuContrato)
        $sb = (@(Find-SegmentoTela -Linhas $ls -Padrao 'SEM BACKUP').Count -ge 1) -and (@(Find-SegmentoTela -Linhas $ls -Padrao '(^|\s)SEM$|^BACKUP').Count -eq 0)
        # (em 20–30 colunas o rótulo quebra: "Conta (sessão e" / "execução):" — basta o começo dele)
        $id = (@(Find-SegmentoTela -Linhas $ls -Padrao '(Conta \(sessão|Conta da sessão|Conta de execução|Sessão interativa|Usuário logado)').Count -ge 1)
        $ver = (@(Find-SegmentoTela -Linhas $ls -Padrao ([regex]::Escape("$Script:Versao"))).Count -ge 1) -or ($w -lt 40)
        if ($largas -or -not $cabe -or -not $ops -or -not $sb -or -not $id -or -not $ver) { $ruim += ('{0} {1}x{2}{3}: largas {4} cabe {5} ops {6} sb {7} id {8} versão {9}' -f $n, $w, $a, $(if ($sa) { ' sem adm' } else { '' }), $largas, $cabe, $ops, $sb, $id, $ver) } } } } }
    if ($ruim.Count) { Write-Host ('      ' + (($ruim | Select-Object -First 4) -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
}

# =============================================================================
#  A — AUTORIZAÇÃO SEM TRAVAS
# =============================================================================
if (Test-Grupo 'A') {
Write-Host ''; Write-Host '=== A — AUTORIZAÇÃO SEM TRAVAS (NENHUMA CHAVE DECIDE) ===' -ForegroundColor Cyan
Test-Caso -Id 'A1' -Tipo Reproducao 'Com a configuração PADRÃO (todas as antigas travas desligadas): Local >180, Local >365 e a seleção AUTORIZAM domínio, conta local e órfão local; AD >9 meses autoriza domínio; Entra ID e identidade indeterminada NUNCA; nenhum motivo [TRAVA]/[MIGRACAO]/[BACKUP]/[CONSENTIMENTO]/[DOMINIO]/[CONTA_LOCAL]' {
    $cfg = Get-DefaultConfig; $ruim = @(); $codigosVelhos = @()
    foreach ($r in 'Local180', 'Local365', 'SemBackupSelecao', 'AD9Meses') { foreach ($t in 'Domínio', 'Local', 'Órfão local', 'EntraID', 'Indeterminado') {
        $a = Get-AutorizacaoRegra -Regra $r -Tipo $t -Config $cfg
        $esperado = ($t -in @('Domínio', 'Local', 'Órfão local')) -and ($r -ne 'AD9Meses' -or $t -eq 'Domínio')
        if ([bool]$a.Autorizado -ne $esperado) { $ruim += ('{0}/{1}: {2} ({3})' -f $r, $t, $a.Autorizado, (@($a.Motivos) -join ' / ')) }
        $codigosVelhos += @(@($a.Motivos) | Where-Object { "$_" -cmatch '^\[(TRAVA|MIGRACAO|BACKUP|CONSENTIMENTO|DOMINIO|CONTA_LOCAL)\]' }) } }
    $entra = Get-AutorizacaoRegra -Regra 'Local365' -Tipo 'EntraID' -Config $cfg
    if ($ruim.Count) { Write-Host ('      ' + (($ruim | Select-Object -First 5) -join ' | ')) -ForegroundColor Yellow }
    Test-TudoT ([ordered]@{ matriz = ($ruim.Count -eq 0); semCodigosVelhos = ($codigosVelhos.Count -eq 0)
        entra = (-not $entra.Autorizado) -and ((@($entra.Motivos) -join ' ') -cmatch '^\[ENTRA\] .*sempre preservado') }) }
Test-Caso -Id 'A2' -Tipo Reproducao 'Nenhum valor das antigas chaves decide: todas LIGADAS, todas DESLIGADAS (inclusive VersaoConfig=1, DiasInatividade=90, PerfisInativosADSemBackup=false) ou configuração ausente dão o MESMO resultado em todas as regras e tipos' {
    $ligadas = New-ConfigTravasT $true; $deslig = New-ConfigTravasT $false; $dif = @()
    foreach ($r in 'Local180', 'AD9Meses', 'Local365', 'SemBackupSelecao') { foreach ($t in 'Domínio', 'Local', 'Órfão local', 'EntraID', 'Indeterminado', '') {
        $x = @(foreach ($c in @($ligadas, $deslig, $null)) { $a = Get-AutorizacaoRegra -Regra $r -Tipo $t -Config $c; '{0}|{1}' -f $a.Autorizado, (@($a.Motivos) -join '/') })
        if (@($x | Select-Object -Unique).Count -ne 1) { $dif += ('{0}/{1}: {2}' -f $r, $t, ($x -join ' ≠ ')) } } }
    if ($dif.Count) { Write-Host ('      ' + (($dif | Select-Object -First 3) -join ' | ')) -ForegroundColor Yellow }
    $dif.Count -eq 0 }
Test-Caso -Id 'A3' -Tipo Positivo 'Continuam bloqueando: operações destrutivas travadas e modo Auditoria ([DESTRUTIVO]) em toda regra e tipo; escopo: conta sem perfil na Local >180 e na seleção, AD >9 meses fora de domínio; a Local >365 dias remove conta local SEM perfil' {
    $cfg = Get-DefaultConfig; $ruim = @()
    foreach ($r in 'Local180', 'AD9Meses', 'Local365', 'SemBackupSelecao') { foreach ($t in 'Domínio', 'Local', '') {
        $d = Get-AutorizacaoRegra -Regra $r -Tipo $t -Config $cfg -DestrutivoBloqueado $true; $au = Get-AutorizacaoRegra -Regra $r -Tipo $t -Config $cfg -ModoEfetivo 'Auditoria'
        if ($d.Autorizado -or ((@($d.Motivos) -join ' ') -cnotmatch '\[DESTRUTIVO\] operações destrutivas travadas')) { $ruim += "destrutivo $r/$t" }
        if ($au.Autorizado -or ((@($au.Motivos) -join ' ') -cnotmatch '\[DESTRUTIVO\] modo Auditoria')) { $ruim += "auditoria $r/$t" } } }
    $sp180 = Get-AutorizacaoRegra -Regra 'Local180' -Tipo 'Local' -Config $cfg -SemPerfil $true
    $spSel = Get-AutorizacaoRegra -Regra 'SemBackupSelecao' -Tipo 'Local' -Config $cfg -SemPerfil $true
    $sp365 = Get-AutorizacaoRegra -Regra 'Local365' -Tipo 'Local' -Config $cfg -SemPerfil $true
    $adLoc = Get-AutorizacaoRegra -Regra 'AD9Meses' -Tipo 'Local' -Config $cfg
    Test-TudoT ([ordered]@{ travaExecucao = ($ruim.Count -eq 0)
        escopo180 = (-not $sp180.Autorizado) -and ((@($sp180.Motivos) -join ' ') -cmatch '^\[ESCOPO\] conta sem perfil'); escopoSel = (-not $spSel.Autorizado) -and ((@($spSel.Motivos) -join ' ') -cmatch '^\[ESCOPO\]')
        contaSemPerfil365 = [bool]$sp365.Autorizado; adSoDominio = (-not $adLoc.Autorizado) -and ((@($adLoc.Motivos) -join ' ') -cmatch '^\[ESCOPO\] a AD >9 meses só remove perfis de conta de DOMÍNIO') }) ($ruim -join ', ') }
Test-Caso -Id 'A4' -Tipo Reproducao 'Autorização CENTRAL com o estado da sessão (Get-DecisaoAutorizacaoExclusao, Assert-OperationAllowed e Get-PermissoesPoliticas) com a configuração padrão: as três regras e a seleção liberadas; trava destrutiva da execução bloqueia tudo' {
    Reset-CenarioT; Set-Mock 'Test-Administrator' { $true }
    $todas = @(foreach ($p in 'Local180', 'AD9Meses', 'Local365', 'SemBackupSelecao', 'Manual', 'Inativos365', 'Inativos9MesesAD') { Get-DecisaoAutorizacaoExclusao -Politica $p })
    $perm = Get-PermissoesPoliticas -Tipo 'Domínio'
    $Script:Estado.PoliticaAtiva = 'Local180'; $assertPerfil = [bool](Assert-OperationAllowed -Operacao Perfil -Tipo 'Domínio'); $assertConta = [bool](Assert-OperationAllowed -Operacao Conta -Tipo 'Local')
    $Script:Estado.DestrutivoBloqueado = $true
    $bloq = @(foreach ($p in 'Local180', 'AD9Meses', 'Local365', 'SemBackupSelecao') { Get-DecisaoAutorizacaoExclusao -Politica $p })
    $assertBloq = [bool](Assert-OperationAllowed -Operacao Perfil -Tipo 'Domínio')
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.PoliticaAtiva = 'Manual'
    Test-TudoT ([ordered]@{ liberadas = (@($todas | Where-Object { -not $_.Autorizado }).Count -eq 0)
        permissoes = [bool]($perm.Local180.Autorizado -and $perm.AD9Meses.Autorizado -and $perm.Local365.Autorizado)
        assert = $assertPerfil -and $assertConta
        travaExecucao = (@($bloq | Where-Object { $_.Autorizado }).Count -eq 0) -and (-not $assertBloq) }) ((@($todas | Where-Object { -not $_.Autorizado } | ForEach-Object { @($_.Motivos) -join '/' }) | Select-Object -First 2) -join ' | ') }
Test-Caso -Id 'A5' -Tipo Contrato 'Parser: nenhum texto do código produz os códigos das antigas travas ([TRAVA], [MIGRACAO], [BACKUP], [CONSENTIMENTO], [DOMINIO], [CONTA_LOCAL]); Get-AutorizacaoRegra não lê nenhuma chave de configuração' {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $strs = @($ast.FindAll({ param($n) ($n -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $n -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) -and "$($n.Value)" -cmatch '\[(TRAVA|MIGRACAO|BACKUP|CONSENTIMENTO|DOMINIO|CONTA_LOCAL)\]' }, $true))
    $f = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-AutorizacaoRegra' }, $true)
    $leituras = if ($f) { @($f.Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.MemberExpressionAst] -and $n.Expression.Extent.Text -match '^\$(Script:)?Config$' }, $true)) } else { @('ausente') }
    if ($strs.Count) { Write-Host ('      ' + ((@($strs | Select-Object -First 3) | ForEach-Object { '{0}: {1}' -f $_.Extent.StartLineNumber, "$($_.Value)".Substring(0, [Math]::Min(60, "$($_.Value)".Length)) }) -join ' | ')) -ForegroundColor Yellow }
    Test-TudoT ([ordered]@{ semCodigos = ($strs.Count -eq 0); semChaves = ($leituras.Count -eq 0) }) ('textos: {0} | leituras de chave: {1}' -f $strs.Count, $leituras.Count) }
}

# =============================================================================
#  B — SEM BACKUP
# =============================================================================
if (Test-Grupo 'B') {
Write-Host ''; Write-Host '=== B — SEM BACKUP EM TODAS AS REGRAS ===' -ForegroundColor Cyan
Test-Caso -Id 'B1' -Tipo Reproducao 'Decisão única: Local >180 dias com Backup Nenhum, sem a ação BackupVerificado (conta local: RemoverContaLocal + RemoverPerfil; domínio: RemoverPerfil), explicação "SEM backup"; as três regras sem backup; autorização ausente continua NÃO autorizada' {
    $ruim = @()
    $l180 = Get-DecisaoPoliticaPerfil -Evidencia (New-EvidenciaT 'Local' 200) -Referencia $Script:RefT -Permissoes (Get-PermT 'Local')
    $d180 = Get-DecisaoPoliticaPerfil -Evidencia (New-EvidenciaT 'Domínio' 200) -Referencia $Script:RefT -Permissoes (Get-PermT 'Domínio')
    $l365 = Get-DecisaoPoliticaPerfil -Evidencia (New-EvidenciaT 'Local' 400) -Referencia $Script:RefT -Permissoes (Get-PermT 'Local')
    $sem = Get-DecisaoPoliticaPerfil -Evidencia (New-EvidenciaT 'Local' 200) -Referencia $Script:RefT -Permissoes $null
    Test-TudoT ([ordered]@{ local180 = ($l180.Regra -ceq 'Local180') -and ($l180.Estado -ceq 'Autorizado') -and ("$($l180.Backup)" -ceq 'Nenhum') -and ((@($l180.Acoes) -join ',') -ceq 'RemoverContaLocal,RemoverPerfil') -and ($l180.Explicacao -cmatch 'SEM backup\.$')
        dominio180 = ($d180.Regra -ceq 'Local180') -and ($d180.Estado -ceq 'Autorizado') -and ("$($d180.Backup)" -ceq 'Nenhum') -and ((@($d180.Acoes) -join ',') -ceq 'RemoverPerfil')
        semAcaoBackup = (@(@($l180.Acoes) + @($d180.Acoes) + @($l365.Acoes)) -notcontains 'BackupVerificado')
        local365 = ($l365.Regra -ceq 'Local365') -and ("$($l365.Backup)" -ceq 'Nenhum')
        failClosed = ($sem.Estado -ceq 'NaoAutorizado') -and (-not $sem.Autorizado) }) ('180: {0}/{1}/{2} | sem: {3}' -f $l180.Estado, $l180.Backup, (@($l180.Acoes) -join ','), $sem.Estado) }
# executor em SIMULAÇÃO com dublês: revalidação aprovada, autorização e mecanismo anotados; Backup-UserProfile anota se for chamado
function Invoke-ExecutorSimT { param([string]$Regra, [string]$Tipo)
    Reset-CenarioT; $Script:Estado.Simulacao = $true
    $u = [pscustomobject]@{ Nome = 'antigo'; SID = 'S-1-5-21-111-222-333-1005'; Perfil = 'C:\Users\antigo'; Tipo = $Tipo; ContaLocal = ($Tipo -eq 'Local') }
    $dec = [pscustomobject]@{ Regra = $Regra; Estado = 'Autorizado'; Backup = 'Nenhum'; Acoes = @('RemoverPerfil') }
    Set-Mock 'Invoke-RevalidacaoImediata' { param($Usuario, [int]$Dias, [string]$Regra = '', [string]$Ramo = '', [hashtable]$Diagnostico = $null) Add-Chamada ('Revalidou:' + $Regra)
        [pscustomobject]@{ Perfil = [pscustomobject]@{ LocalPath = $Usuario.Perfil; SID = $Usuario.SID }; Processos = @(); Uso = $null; Tipo = $Usuario.Tipo; ContasLocais = @{}; EvidenciaAD = $null; LimiteUtc = $null; Decisao = $null; PrivilegioAD = $null } }
    Set-Mock 'Backup-UserProfile' { param($Usuario, $Regra) Add-Chamada 'BACKUP'; $true }
    Set-Mock 'Assert-OperationAllowed' { param($Operacao, $Tipo) Add-Chamada ('Autorizou:' + $Operacao); $true }
    Set-Mock 'Invoke-RemocaoPerfilMecanismo' { param($Usuario, $Rev) Add-Chamada 'Mecanismo'; [pscustomobject]@{ PerfilRemovido = $true } }
    Set-Mock 'Remove-ContaLocalDoAlvo' { param($Usuario, $Rev) Add-Chamada 'Conta'; [pscustomobject]@{ Removida = $true; Motivo = '' } }
    $res = @{}; $ok = $null; $erro = $null
    try { $ok = & { Remove-UserProfileControlled -Usuario $u -Dias 0 -Politica $Regra -Decisao $dec -Resultado $res } 6> $null } catch { $erro = $_.Exception.Message }
    $Script:Estado.Simulacao = $false
    [pscustomobject]@{ Ok = $ok; Erro = $erro; Backup = $(if ($res.Contains('Etapas')) { "$($res.Etapas.Backup.Estado)" } else { '' }); Backups = (Get-Chamadas 'BACKUP'); Revalidacoes = (Get-Chamadas 'Revalidou:*'); Log = (Get-LogJ) } }
Test-Caso -Id 'B2' -Tipo Reproducao 'Executor (simulação, dublês): a Local >180 dias de conta local e de domínio NÃO chama Backup-UserProfile, a etapa Backup fica NaoSeAplica, há DUAS revalidações (antes do efeito e a final) e o log diz SEM BACKUP; AD >9 meses e Local >365 dias iguais' {
    $c = @(@{ R = 'Local180'; T = 'Local' }, @{ R = 'Local180'; T = 'Domínio' }, @{ R = 'AD9Meses'; T = 'Domínio' }, @{ R = 'Local365'; T = 'Local' })
    $ruim = @()
    foreach ($x in $c) {
        $r = Invoke-ExecutorSimT -Regra $x.R -Tipo $x.T
        if ($r.Ok -ne $true -or $r.Erro -or $r.Backups -ne 0 -or $r.Backup -cne 'NaoSeAplica' -or $r.Revalidacoes -ne 2 -or $r.Log -cnotmatch 'SEM BACKUP \(BackupRealizado=false') {
            $ruim += ('{0}/{1}: ok={2} backups={3} etapa={4} revalidações={5} erro={6}' -f $x.R, $x.T, $r.Ok, $r.Backups, $r.Backup, $r.Revalidacoes, $r.Erro) } }
    if ($ruim.Count) { Write-Host ('      ' + ($ruim -join ' | ')) -ForegroundColor Yellow }
    $ruim.Count -eq 0 }
Test-Caso -Id 'B3' -Tipo Contrato 'Parser: NENHUM chamador de Backup-UserProfile no código (a biblioteca de backup continua definida, sem uso pelas regras); New-ResultadoExclusaoAlvo continua aceitando -ComBackup (compatibilidade)' {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $chamadas = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Backup-UserProfile' }, $true))
    $def = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Backup-UserProfile' }, $true))
    $nr = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'New-ResultadoExclusaoAlvo' }, $true)
    $comBackup = [bool]($nr -and $nr.Body.ParamBlock -and @($nr.Body.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'ComBackup' }).Count)
    Test-TudoT ([ordered]@{ semChamador = ($chamadas.Count -eq 0); biblioteca = ($def.Count -eq 1); compatibilidade = $comBackup }) ('chamadas: {0}' -f (@($chamadas | ForEach-Object { $_.Extent.StartLineNumber }) -join ',')) }
Test-Caso -Id 'B4' -Tipo Reproducao 'Plano e totais: cada alvo da Local >180 dias mostra "SEM BACKUP (regra Local >180 dias)" (nunca "Backup VERIFICADO"); total "todos SEM BACKUP" com as regras; painel de políticas com as três linhas SEM BACKUP' {
    Reset-CenarioT
    $it = @([pscustomobject]@{ Nome = 'antigo'; Tipo = 'Local'; SID = 'S-1-5-21-111-222-333-1005'; Caminho = 'C:\Users\antigo'; Regra = 'Local180'; Explicacao = 'uso local há 200 dias'; Acoes = @('RemoverContaLocal', 'RemoverPerfil'); Backup = 'Nenhum' },
           [pscustomobject]@{ Nome = 'maria'; Tipo = 'Domínio'; SID = 'S-1-5-21-9-8-7-1101'; Caminho = 'C:\Users\maria'; Regra = 'Local365'; Explicacao = 'uso local há 400 dias'; Acoes = @('RemoverPerfil'); Backup = 'Nenhum' })
    $l = New-Object System.Collections.ArrayList
    Add-LinhasPlanoExclusao -Destino $l -Itens $it -Largura 120
    $tx = (@(Get-LinhasTextoT $l) -join "`n")
    $tot = Get-TextoTotaisSelecao -Itens $it
    $pol = Get-ModeloPoliticas -Autorizacoes ([pscustomobject]@{ Local180 = (Get-DecisaoAutorizacaoExclusao -Politica 'Local180'); AD9Meses = (Get-DecisaoAutorizacaoExclusao -Politica 'AD9Meses' -Tipo 'Domínio'); Local365 = (Get-DecisaoAutorizacaoExclusao -Politica 'Local365'); SemBackupSelecao = (Get-DecisaoAutorizacaoExclusao -Politica 'SemBackupSelecao') })
    Test-TudoT ([ordered]@{ plano = ($tx -cmatch 'Backup: SEM BACKUP \(regra Local >180 dias\)') -and ($tx -cnotmatch 'Backup VERIFICADO') -and ($tx -cnotmatch 'depois do backup')
        totais = ($tot -ceq '2 alvo(s) — todos SEM BACKUP (Local >180 dias: 1 · Local >365 dias: 1)')
        painel = (@($pol.Linhas | Where-Object { -not $_.SemBackup -or "$($_.Backup)" -cne 'SEM BACKUP' }).Count -eq 0) -and ("$($pol.ModoCurto)" -ceq 'exclusão habilitada') }) ('totais: {0}' -f $tot) }
}

# =============================================================================
#  K — CONFIGURAÇÃO (CHAVES LEGADAS)
# =============================================================================
if (Test-Grupo 'K') {
Write-Host ''; Write-Host '=== K — CONFIGURAÇÃO: ANTIGAS TRAVAS LEGADAS ===' -ForegroundColor Cyan
function New-ArquivoCfgT { param([string]$Nome, [string]$Json) $a = Join-Path $Script:H.TmpBase $Nome; [IO.File]::WriteAllText($a, $Json, (New-Object Text.UTF8Encoding($false))); return $a }
$Script:CfgAntigaT = '{ "VersaoConfig": 2, "ExcluirContasLocais": true, "PermitirPoliticaLocal180": true, "PermitirPoliticaAD9Meses": false, "PermitirPoliticaLocal365": true, "PermitirSelecaoSemBackup": true, "VersaoRegraSelecaoSemBackup": 0, "PermitirRemoverPerfilDominio": false, "PermitirRemoverContaLocal": true, "PermitirRemoverPerfilEntraID": true, "DestinoBackup": "C:\\Users", "VerificarIntegridadeBackupPorHash": true, "CriarBackupPerfil": true, "PerfisInativosADSemBackup": false, "DiasInatividade": 90 }'
Test-Caso -Id 'K1' -Tipo Reproducao 'config.json ANTIGO com as travas (DestinoBackup = raiz de perfis, CriarBackupPerfil sem destino válido, DiasInatividade=90, PerfisInativosADSemBackup=false, consentimento desatualizado): ZERO erros na carga e na coerência (Interativo e Corporativo), aviso "Chave LEGADA" por chave e a exclusão continua LIBERADA' {
    $arq = New-ArquivoCfgT 'cfg-antiga-734.json' $Script:CfgAntigaT; $res = @{}
    foreach ($m in 'Interativo', 'Corporativo') {
        Reset-CenarioT; $Script:Estado.ModoEfetivo = $m
        $c = Import-AppConfig -Caminho $arq; $co = Test-ConfigCoerencia -Config $c.Config -Ambiente $Script:Ambiente
        $res[$m] = [pscustomobject]@{ Erros = @(@($c.Erros) + @($co.Erros)); Avisos = @($c.Avisos); Config = $c.Config } }
    $av = (@($res.Interativo.Avisos) -join "`n")
    $faltaAviso = @('ExcluirContasLocais', 'PermitirPoliticaLocal180', 'PermitirPoliticaLocal365', 'PermitirSelecaoSemBackup', 'PermitirRemoverContaLocal', 'PermitirRemoverPerfilEntraID', 'DestinoBackup', 'VerificarIntegridadeBackupPorHash', 'CriarBackupPerfil', 'PerfisInativosADSemBackup', 'DiasInatividade') | Where-Object { $av -cnotmatch ("Chave LEGADA '{0}'" -f $_) }
    Reset-CenarioT; $Script:Config = $res.Corporativo.Config
    $perm = Get-PermissoesPoliticas -Tipo 'Domínio'; $permL = Get-PermissoesPoliticas -Tipo 'Local'
    Test-TudoT ([ordered]@{ semErros = (@($res.Interativo.Erros).Count -eq 0) -and (@($res.Corporativo.Erros).Count -eq 0); avisos = (@($faltaAviso).Count -eq 0)
        liberada = [bool]($perm.Local180.Autorizado -and $perm.AD9Meses.Autorizado -and $perm.Local365.Autorizado -and $permL.Local180.Autorizado -and $permL.Local365.Autorizado)
        naoTravou = (-not $Script:Estado.DestrutivoBloqueado) }) ('erros: {0} | sem aviso: {1}' -f ((@($res.Interativo.Erros) + @($res.Corporativo.Erros) | Select-Object -First 2) -join ' / '), (@($faltaAviso) -join ',')) }
Test-Caso -Id 'K2' -Tipo Positivo 'config.json ENTREGUE: sem nenhuma das 11 chaves das antigas travas/backup, carrega no Corporativo sem erro e sem aviso; arquivo SEM VersaoConfig carrega sem erro e o aviso diz que nada fica bloqueado' {
    Reset-CenarioT; $Script:Estado.ModoEfetivo = 'Corporativo'
    $arq = Join-Path $raiz 'Config\config.json'
    $j = [IO.File]::ReadAllText($arq) | ConvertFrom-Json; $c = Import-AppConfig -Caminho $arq
    $presentes = @($Script:ChavesTravaT | Where-Object { $j.PSObject.Properties.Name -contains $_ })
    $sv = Import-AppConfig -Caminho (New-ArquivoCfgT 'cfg-sem-versao-734.json' '{ "LimparPrefetch": false }')
    $avSv = (@($sv.Avisos) -join ' ')
    Test-TudoT ([ordered]@{ semChaves = ($presentes.Count -eq 0); limpo = (@($c.Erros).Count -eq 0) -and (@($c.Avisos).Count -eq 0)
        semVersao = (@($sv.Erros).Count -eq 0) -and ($sv.Config.VersaoConfig -eq 1) -and ($avSv -cmatch 'sem VersaoConfig') -and ($avSv -cnotmatch 'BLOQUEAD') -and ($avSv -cmatch 'LEGADAS') }) ('presentes: {0} | avisos: {1}' -f ($presentes -join ','), (@($c.Avisos) -join ' / ')) }
Test-Caso -Id 'K3' -Tipo Regressao 'Configuração DEGRADADA (Disable-OperacoesDestrutivas) continua travando a exclusão: DestrutivoBloqueado e [DESTRUTIVO] em todas as regras, mesmo sem chave de trava' {
    Reset-CenarioT
    $Script:Config = Disable-OperacoesDestrutivas -Config (Get-DefaultConfig) -Motivo 'teste'
    $auts = @(foreach ($p in 'Local180', 'AD9Meses', 'Local365', 'SemBackupSelecao') { Get-DecisaoAutorizacaoExclusao -Politica $p -Tipo 'Domínio' })
    $ok = [bool]$Script:Estado.DestrutivoBloqueado -and (@($auts | Where-Object { $_.Autorizado -or ((@($_.Motivos) -join ' ') -cnotmatch '\[DESTRUTIVO\]') }).Count -eq 0)
    $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.ConfigDegradada = $false
    $ok }
Test-Caso -Id 'K4' -Tipo Regressao 'Chave legada com TIPO inválido continua ERRO (fail-closed da carga): "ExcluirContasLocais": "true" (texto) e "VersaoRegraSelecaoSemBackup": 5' {
    Reset-CenarioT
    $a = Import-AppConfig -Caminho (New-ArquivoCfgT 'cfg-tipo-734.json' '{ "VersaoConfig": 2, "ExcluirContasLocais": "true" }')
    $b = Import-AppConfig -Caminho (New-ArquivoCfgT 'cfg-faixa-734.json' '{ "VersaoConfig": 2, "VersaoRegraSelecaoSemBackup": 5 }')
    (@($a.Erros).Count -ge 1) -and (@($b.Erros).Count -ge 1) }
}

# =============================================================================
#  P — PROTEÇÕES INTACTAS
# =============================================================================
if (Test-Grupo 'P') {
Write-Host ''; Write-Host '=== P — PROTEÇÕES INTACTAS ===' -ForegroundColor Cyan
Test-Caso -Id 'P1' -Tipo Regressao 'Proteção COMPROVADA bloqueia com a autorização liberada (administrador, sessão, perfil carregado) e proteção indeterminada deixa Indeterminado — em todas as regras' {
    $ruim = @()
    foreach ($d in 200, 400) {
        $b = Get-DecisaoPoliticaPerfil -Evidencia (New-EvidenciaT 'Local' $d @('[ADMINISTRADOR] membro de Administradores', '[SESSAO] sessão ativa')) -Referencia $Script:RefT -Permissoes (Get-PermT 'Local')
        $i = Get-DecisaoPoliticaPerfil -Evidencia (New-EvidenciaT 'Domínio' $d @('[SESSAO_INDET] inventário de sessões incompleto')) -Referencia $Script:RefT -Permissoes (Get-PermT 'Domínio')
        if ($b.Estado -cne 'Bloqueado' -or $b.Autorizado -or @($b.AcoesPermitidas).Count) { $ruim += "comprovada $d" }
        if ($i.Estado -cne 'Indeterminado' -or $i.Autorizado) { $ruim += "indeterminada $d" } }
    $ruim.Count -eq 0 }
Test-Caso -Id 'P2' -Tipo Regressao 'Entra ID SEMPRE preservado: decisão das políticas e da seleção sem backup NaoAutorizado com [ENTRA], mesmo com a antiga PermitirRemoverPerfilEntraID=true' {
    $cfg = Get-DefaultConfig; $cfg.PermitirRemoverPerfilEntraID = $true
    $p = Get-DecisaoPoliticaPerfil -Evidencia (New-EvidenciaT 'EntraID' 400) -Referencia $Script:RefT -Permissoes (Get-PermT 'EntraID' $cfg)
    $s = Get-DecisaoPoliticaPerfil -Evidencia ([pscustomobject]@{ Tipo = 'EntraID'; SemPerfil = $false; Local = (New-LocalT 400); PresencaAD = $null; Protecoes = @() }) -Referencia $Script:RefT -Permissoes (Get-PermT 'EntraID' $cfg) -Contexto 'SemBackupSelecao'
    Test-TudoT ([ordered]@{ politicas = ($p.Estado -ceq 'NaoAutorizado') -and ((@($p.Motivos) -join ' ') -cmatch '\[ENTRA\]')
        selecao = ($s.Estado -ceq 'NaoAutorizado') -and ((@($s.Motivos) -join ' ') -cmatch '\[ENTRA\]') }) ('{0} / {1}' -f $p.Estado, $s.Estado) }
Test-Caso -Id 'P3' -Tipo Regressao 'Confirmação continua EXATA: "excluir 1" e ENTER cancelam; "EXCLUIR 1" confirma; sem operador recusa sem perguntar; o plano mostra SEM BACKUP' {
    $it = @([pscustomobject]@{ Nome = 'antigo'; Tipo = 'Local'; SID = 'S-1-5-21-111-222-333-1005'; Caminho = 'C:\Users\antigo'; Regra = 'Local180'; Explicacao = 'x'; Acoes = @('RemoverContaLocal', 'RemoverPerfil'); Backup = 'Nenhum'; Estado = 'Autorizado' })
    # (resultado por POSIÇÃO: as chaves de uma hashtable não diferenciam maiúsculas — "excluir 1" e "EXCLUIR 1" seriam a mesma)
    $resp = New-Object System.Collections.ArrayList
    foreach ($r in 'excluir 1', '', 'EXCLUIR 1') {
        Reset-CenarioT; Set-OperadorT; $Script:TelaPlanoT = New-Object System.Collections.ArrayList
        Set-Mock 'Show-LinhasPaginadas' { param($Linhas, $Titulo) foreach ($x in @($Linhas)) { [void]$Script:TelaPlanoT.Add($x) } }
        Set-RespostasT @($r)
        try { [void]$resp.Add([bool](& { Confirm-UserDeletion -Selecionados $it } 6> $null)) } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true } }
    $planoTx = (@(Get-LinhasTextoT $Script:TelaPlanoT) -join ' ')
    Reset-CenarioT; Set-RespostasT @('EXCLUIR 1'); $semOp = [bool](& { Confirm-UserDeletion -Selecionados $it } 6> $null); $perguntou = Get-Chamadas 'Pergunta:*'
    Test-TudoT ([ordered]@{ minusculas = (-not $resp[0]); enter = (-not $resp[1]); exato = $resp[2]; semOperador = (-not $semOp) -and ($perguntou -eq 0)
        plano = ($planoTx -cmatch 'SEM BACKUP') -and ($planoTx -cnotmatch 'VERIFICADO') }) }
Test-Caso -Id 'P4' -Tipo Regressao 'Revalidação imediata ABORTA com a trava destrutiva da execução antes de consultar o perfil (nada é lido do Windows); o motivo é [DESTRUTIVO]' {
    Reset-CenarioT
    Set-Mock 'Test-Administrator' { $true }
    Set-Mock 'Get-CimInstance' { param($ClassName, $Filter) Add-Chamada ('CIM:' + $ClassName); $null }
    $Script:Estado.DestrutivoBloqueado = $true
    $u = [pscustomobject]@{ Nome = 'antigo'; SID = 'S-1-5-21-111-222-333-1005'; Perfil = 'C:\Users\antigo'; Tipo = 'Local' }
    $r = & { Invoke-RevalidacaoImediata -Usuario $u -Dias 0 -Regra 'Local180' } 6> $null
    $Script:Estado.DestrutivoBloqueado = $false
    Test-TudoT ([ordered]@{ abortou = ($null -eq $r); motivo = ((Get-LogJ) -cmatch 'ABORTADO.*\[DESTRUTIVO\]'); nadaLido = ((Get-Chamadas 'CIM:*') -eq 0) }) }
Test-Caso -Id 'P5' -Tipo Regressao 'Modo Auditoria e configuração degradada deixam as opções 5 e 13 em [SÓ AVALIAÇÃO] e o painel "só avaliação"; com a sessão normal, [HABILITADA]' {
    Reset-CenarioT
    $nota = { param([string]$N) $m = Get-ModeloMenuAtual; @(@($m.Grupos) | ForEach-Object { @($_.Itens) } | Where-Object { "$($_.Numero)" -eq $N })[0].Nota }
    $n5 = & $nota '5'; $n13 = & $nota '13'; $pol = Get-ModeloPoliticasAtual
    $Script:Estado.ModoEfetivo = 'Auditoria'; $a5 = & $nota '5'; $a13 = & $nota '13'; $aPol = Get-ModeloPoliticasAtual
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.DestrutivoBloqueado = $true; $d5 = & $nota '5'; $d13 = & $nota '13'
    $Script:Estado.DestrutivoBloqueado = $false
    Test-TudoT ([ordered]@{ habilitada = ("$($n5.Marcador)" -ceq '[HABILITADA]') -and ("$($n13.Marcador)" -ceq '[HABILITADA]') -and ("$($pol.ModoCurto)" -ceq 'exclusão habilitada')
        auditoria = ("$($a5.Marcador)" -ceq '[SÓ AVALIAÇÃO]') -and ("$($a13.Marcador)" -ceq '[SÓ AVALIAÇÃO]') -and ("$($aPol.ModoCurto)" -ceq 'só avaliação')
        degradada = ("$($d5.Marcador)" -ceq '[SÓ AVALIAÇÃO]') -and ("$($d13.Marcador)" -ceq '[SÓ AVALIAÇÃO]') }) ('{0} {1} | {2} {3}' -f $n5.Marcador, $n13.Marcador, $a5.Marcador, $d5.Marcador) }
}

# =============================================================================
#  T — TELAS E TEXTOS
# =============================================================================
if (Test-Grupo 'T') {
Write-Host ''; Write-Host '=== T — TELAS E TEXTOS SEM AS TRAVAS ===' -ForegroundColor Cyan
Test-Caso -Id 'T1' -Tipo Reproducao 'Configurações (modelo e tela 80/120): SEM os itens 7, 8, 9, 11, 14, 15, 16, 17 e 18; os demais números iguais; linha informativa "Exclusão de perfis: SEM TRAVAS e SEM BACKUP" com Entra ID preservado; nenhuma linha passa da janela' {
    Reset-CenarioT
    $m = Get-ModeloConfiguracoesAtual
    $nums = @($m.Secoes | ForEach-Object { @($_.Itens) } | ForEach-Object { "$($_.Numero)" } | Where-Object { $_ })
    $info = @($m.Secoes | ForEach-Object { @($_.Itens) } | Where-Object { -not "$($_.Numero)" -and "$($_.Rotulo)" -ceq 'Exclusão de perfis' })
    $largas = 0; foreach ($w in 80, 120) { $t = Format-TelaConfiguracoes -Modelo $m -Largura $w; $largas += @(@($t.Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($w - 1) }).Count }
    Test-TudoT ([ordered]@{ removidos = (@($nums | Where-Object { $_ -in @('7', '8', '9', '11', '14', '15', '16', '17', '18') }).Count -eq 0)
        demais = ((@($nums | Sort-Object) -join ',') -ceq (@('1', '2', '3', '4', '4b', '5', '6', '13', '19', '10', '12') | Sort-Object) -join ',')
        informativa = ($info.Count -eq 1) -and ("$($info[0].Valor)" -ceq 'SEM TRAVAS e SEM BACKUP') -and ("$($info[0].Detalhe)" -cmatch 'Entra ID sempre preservado')
        largura = ($largas -eq 0) }) ('números: {0}' -f ($nums -join ',')) }
Test-Caso -Id 'T2' -Tipo Reproducao 'Configurações REAL: digitar 7, 11, 14 e 18 mostra na tela seguinte "Item <n> removido na 7.3.4" e NADA muda (nenhuma pergunta de DESTRAVAR/SIM/SEM BACKUP; configuração idêntica)' {
    Reset-CenarioT; Set-OperadorT
    $Script:TelasCfgT = New-Object System.Collections.ArrayList
    Set-Mock 'Show-Cabecalho' { Add-Chamada 'Cabecalho' }
    Set-Mock 'Write-LinhasTela' { param($Linhas) [void]$Script:TelasCfgT.Add(@(Get-LinhasTextoT $Linhas) -join "`n") }
    $antes = ($Script:Config | ConvertTo-Json -Depth 4 -Compress)
    Set-RespostasT @('7', '11', '14', '18', '0')
    try { & { Show-Configuracoes } 6> $null } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    $depois = ($Script:Config | ConvertTo-Json -Depth 4 -Compress)
    $tudo = (@($Script:TelasCfgT) -join "`n")
    $faltam = @('7', '11', '14', '18' | Where-Object { $tudo -cnotmatch ("Item {0} removido na 7\.3\.4" -f $_) })
    $perguntas = @($Script:Chamadas | Where-Object { $_ -like 'Pergunta:*' -and $_ -notlike 'Pergunta:*Opção*' })
    Test-TudoT ([ordered]@{ mensagens = ($faltam.Count -eq 0); semPerguntas = ($perguntas.Count -eq 0); inalterada = ($antes -ceq $depois) }) ('faltam: {0} | perguntas: {1}' -f ($faltam -join ','), ($perguntas -join ' / ')) }
Test-Caso -Id 'T3' -Tipo Reproducao 'Menu e painel: nota da opção 5 [HABILITADA] com ">180d local SEM BACKUP"; opção 13 [HABILITADA] "SEM BACKUP"; painel de políticas "exclusão HABILITADA" com as três linhas SEM BACKUP' {
    Reset-CenarioT
    $m = Get-ModeloMenuAtual; $it = @(@($m.Grupos) | ForEach-Object { @($_.Itens) })
    $n5 = @($it | Where-Object { "$($_.Numero)" -eq '5' })[0].Nota; $n13 = @($it | Where-Object { "$($_.Numero)" -eq '13' })[0].Nota
    $pol = Get-ModeloPoliticasAtual
    Test-TudoT ([ordered]@{ opcao5 = ("$($n5.Marcador)" -ceq '[HABILITADA]') -and ("$($n5.Texto)" -cmatch '>180d local SEM BACKUP') -and ("$($n5.Texto)" -cnotmatch 'com backup')
        opcao13 = ("$($n13.Marcador)" -ceq '[HABILITADA]') -and ("$($n13.Texto)" -cmatch 'SEM BACKUP')
        painel = ("$($pol.Modo)" -cmatch '^Modo: exclusão HABILITADA') -and (@($pol.Linhas | Where-Object { "$($_.Backup)" -cne 'SEM BACKUP' -or -not $_.Habilitada }).Count -eq 0) }) ('5: {0} {1} | modo: {2}' -f $n5.Marcador, $n5.Texto, $pol.Modo) }
Test-Caso -Id 'T4' -Tipo Contrato 'Textos sem as antigas chaves: ajuda da opção 13, tarefas legadas e descontinuadas, cabeçalho do log (Start-Logging) com "Exclusão de perfis .:" SEM TRAVAS e SEM BACKUP e sem "Dias de inatividade"/trava global' {
    $aj = (@($Script:ExplicacoesMenu['13']) -join ' ')
    $tar = (@($Script:TarefasLegadasMapeadas.Values) + @($Script:TarefasDescontinuadas.Values)) -join ' '
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $sl = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Start-Logging' }, $true)
    $txl = if ($sl) { $sl.Extent.Text } else { '' }
    Test-TudoT ([ordered]@{ ajuda13 = ($aj -cnotmatch 'Permitir|ExcluirContasLocais|VersaoRegra|VersaoConfig=2') -and ($aj -cmatch 'Entra ID fica sempre preservado')
        tarefas = ($tar -cnotmatch 'Autorização: Permitir|exige ExcluirContasLocais') -and ($tar -cmatch 'sem travas de configuração')
        log = ($txl -cmatch [regex]::Escape(' Exclusão de perfis .: ')) -and ($txl -cmatch 'SEM TRAVAS e SEM BACKUP') -and ($txl -cnotmatch 'Dias de inatividade') -and ($txl -cnotmatch 'trava global ExcluirContasLocais') }) }
}

Reset-TodosMocks
$codigoSaida734 = Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp   # a sandbox da suíte não fica no TEMP de quem roda os testes (como nas suítes 731–733)
exit $codigoSaida734
