#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 8.0.0 — PROGRAMAS E INICIALIZAÇÃO (opção 18: Privado\29-Programas-Inicializacao) e ATENDIMENTO E
    HISTÓRICO (opção 19: Privado\29b-Atendimento): decisões puras com fixturas FICTÍCIAS; o CSV (aspas, ";", vírgula
    decimal, fórmula neutralizada) gravado de verdade SÓ na sandbox; Start-ProgramasInicializacao com as leituras
    simuladas (log só INFO, nenhum módulo); o contrato estático das leituras do Registro (nada grava); o atendimento
    (limites, ENTER mantém, "-" apaga, EOF cancela, log sem os valores; E11: o JSON sai mesmo sem pedido) e o histórico
    da máquina lido de uma pasta de logs FICTÍCIA na sandbox.

.DESCRIPTION
    Grupos (suíte própria, Atendimento800, ao lado de Analise800, Qualidade800 e Revisao800):
      P  opção 18: programa do comando (nunca o caminho), data de instalação, classificação (limite de palavra), modelo
         (limites 15 e 15), CSV, gravação na sandbox (BOM, CRLF, .tmp, pasta e junção recusadas), a orquestração com as
         leituras simuladas, a tela nas larguras, o relatório e o HTML (escapado);
      L  leituras do Registro e da pasta de logs: contrato estático (OpenSubKey só de leitura, nenhum método que grava,
         o atalho .lnk lido sem salvar, nenhum comando externo) e o filtro das hives de usuário;
      A  atendimento: texto (controle, espaços, limites 40/60/300), New-Atendimento, Read-DadosAtendimento com a entrada
         simulada, Test-AtendimentoRegistrado e a E11 (JSON publicado na sandbox só com o atendimento), a tela;
      H  histórico: datas, relatório e log, o modelo (relatório vale mais que log), Read-HistoricoMaquina numa pasta
         FICTÍCIA (outro computador, sessão atual, JSON inválido ou grande demais, sem recursão, tetos), a tela e o
         submenu (Show-MenuAtendimento com a entrada simulada);
      S  estrutura das partes 29 e 29b, pureza, guardas e o dublê inerte da opção 18.
    Tipos: Positivo, Regressao, Reproducao (defeito achado nesta rodada: falha sem a correção), Contrato.
    Exige %TEMP% sem nomes curtos 8.3 ("~1") para as junções da sandbox.

.EXAMPLE
    .\Invoke-TestesAtendimento800.ps1
    .\Invoke-TestesAtendimento800.ps1 -Grupos P,H -Detalhado
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('P', 'L', 'A', 'H', 'S'),
    [switch]$Detalhado
)

$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
$Script:H.Suite = 'Atendimento800'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('P', 'L', 'A', 'H', 'S') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw800atend'
# um erro que interrompe a suíte também apaga a sandbox (como no Regressao.Tests.ps1)
trap { Remove-SandboxTmp; break }
. (Join-Path $raizTestes 'TelaObjetos.ps1')
. (Join-Path $raizTestes 'Fixturas-Analise800.ps1')
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
Write-Host ("Script: {0} | importação: {1} ({2} definições) | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $plano.Definicoes, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false; $Modo = 'Interativo'
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $RelatorioHtml = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
$raiz = Split-Path -Parent $ScriptPath
$Script:PrivT = Join-Path $raiz 'Modulo\ManutencaoWindows\Privado'
$Script:Rel800 = '8.0.0-analista-suporte'
# o estado como a importação deixou: cada caso começa dele (nada vaza de um caso para outro)
$Script:EstadoInicialT = [ordered]@{}; foreach ($k in @($Script:Estado.Keys)) { $Script:EstadoInicialT[$k] = $Script:Estado[$k] }
$Script:LimitesAtendimentoOrigT = $Script:LimitesAtendimento

# ---------------------------------------------------------------------------
# Infraestrutura (fixturas FICTÍCIAS de Fixturas-Analise800.ps1; "agora" = $Script:AgoraAnaliseT)
# ---------------------------------------------------------------------------
function Test-TudoT { param([System.Collections.IDictionary]$Partes, [string]$Diag = '')
    $ruins = @($Partes.Keys | Where-Object { -not $Partes[$_] })
    if ($ruins.Count) { Write-Host ('      falhou: {0}{1}' -f ($ruins -join ', '), $(if ($Diag) { ' | ' + $Diag } else { '' })) -ForegroundColor Yellow }
    return ($ruins.Count -eq 0) }
# texto de cada linha pelos SEGMENTOS (Get-TextosSegmentos, TelaObjetos.ps1), nunca -join de .T
function Get-LinhasTextoT { param($Linhas) @(@($Linhas) | ForEach-Object { (Get-TextosSegmentos $_) -join '' }) }
function Get-TextoCorridoT { param($Linhas) ((@(Get-LinhasTextoT $Linhas) -join ' ') -replace '\s+', ' ') }
function Get-LargasT { param($Linhas, [int]$Larg) @(@($Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($Larg - 1) }).Count }
function Get-AchT { param($Lista, [string]$Nivel = '', [string]$Padrao = '') @(@($Lista) | Where-Object { $_ -and (-not $Nivel -or "$($_.Nivel)" -ceq $Nivel) -and (-not $Padrao -or "$($_.Texto)" -cmatch $Padrao) }) }
function Test-AchT { param($Lista, [string]$Nivel = '', [string]$Padrao = '', [int]$Qtd = 1) return (@(Get-AchT $Lista $Nivel $Padrao).Count -eq $Qtd) }
function New-PastaSandboxT { param([string]$Prefixo = 'pasta')
    $d = Join-Path $Script:H.TmpBase ('{0}-{1}' -f $Prefixo, [guid]::NewGuid().ToString('N').Substring(0, 6))
    Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $d -Force | Out-Null; return $d }
# pasta de logs FICTÍCIA na sandbox, com o log desta execução (vazio)
function New-LogPastaT { $d = New-PastaSandboxT 'log'
    $Script:Estado.LogFile = Join-Path $d ('Manutencao_Windows_2026-12-08_120000_{0}.log' -f $Script:Estado.RunId); [IO.File]::WriteAllText($Script:Estado.LogFile, '')
    $Script:Estado.PastaLogEfetiva = $d; return $d }
function Get-ArquivosPastaT { param([string]$Pasta) @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $Pasta -Force | ForEach-Object { $_.Name } | Sort-Object) }
function Get-TextoUtf8BomT { param([string]$Arquivo) $b = [IO.File]::ReadAllBytes($Arquivo)
    [pscustomobject]@{ Bom = ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF); Texto = $(if ($b.Length -ge 3) { [Text.Encoding]::UTF8.GetString($b, 3, $b.Length - 3) } else { '' }) } }
function New-FilaT { param([object[]]$Itens = @()) $q = New-Object System.Collections.Queue; foreach ($x in $Itens) { $q.Enqueue($x) }; , $q }
function Get-NiveisLogT { @($Script:Log | ForEach-Object { if ("$_" -match '^\[([A-Z]+)\]') { $Matches[1] } } | Sort-Object -Unique) }
# AST da função REAL: as leituras com efeito estão guardadas pelo Harness (a guarda só chama Register-Violacao)
function Get-AstRealT { param([string]$F) $sb = $Script:H.Originais["real:$F"]; if (-not $sb) { $sb = (Get-Item "function:$F").ScriptBlock }; $sb.Ast }

function Reset-CenarioT {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear()
    foreach ($k in @($Script:Estado.Keys)) { $Script:Estado[$k] = if ($Script:EstadoInicialT.Contains($k)) { $Script:EstadoInicialT[$k] } else { $null } }
    $Script:Config = Get-DefaultConfig
    $Script:Ambiente = [pscustomobject]@{ Administrador = $true; Computador = 'PC-TESTE'; Usuario = 'tecnico' }
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false; $Script:Estado.RunId = 'TESTE0008000'
    $Script:Estado.LogFile = $null; $Script:Estado.JsonFile = $null; $Script:Estado.PastaLogEfetiva = $null; $Script:Estado.Identidade = $null
    $Script:Estado.Programas = $null; $Script:Estado.Atendimento = $null; $Script:Estado.Analise = $null; $Script:Estado.Equipamento = $null
    $Script:Estado.Publicacoes = New-Object System.Collections.ArrayList
    $Script:Modulos.Clear(); $Script:ModulosDetalhe.Clear(); $Script:Mensagens = @{ Erros = @(); Avisos = @() }
    $Script:NaoPausar = $true; $Script:Silencioso = $true; $Script:LimitesAtendimento = $Script:LimitesAtendimentoOrigT
    $Script:RelogioFixoUtc = $Script:AgoraAnaliseT
    $Script:TelasT = New-Object System.Collections.ArrayList
    Set-Mock 'Write-LinhasTela' { param($Linhas) [void]$Script:TelasT.Add(@($Linhas)) }
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 120; Altura = 40 } }
}
function Get-ModeloProgT { param([switch]$ComArquivos)
    $m = Get-ModeloProgramas -Programas (New-ProgramasT) -Inicializacao (New-InicializacaoT) -AgoraUtc $Script:AgoraAnaliseT
    if ($ComArquivos) { $m.Arquivos = @([pscustomobject]@{ Tipo = 'Programas'; Nome = 'Manutencao_Windows_X_Programas.csv'; Gravado = $true; Erro = $null },
                                       [pscustomobject]@{ Tipo = 'Inicializacao'; Nome = 'Manutencao_Windows_X_Inicializacao.csv'; Gravado = $true; Erro = $null }) }
    return $m }
Reset-CenarioT

# =============================================================================
#  P — OPÇÃO 18: PROGRAMAS E INICIALIZAÇÃO
# =============================================================================
if (Test-Grupo 'P') {
Write-Host ''; Write-Host '=== P — OPÇÃO 18: PROGRAMA DO COMANDO, CLASSIFICAÇÃO, MODELO, CSV, ORQUESTRAÇÃO, TELA E RELATÓRIO ===' -ForegroundColor Cyan

Test-Caso -Id 'P1' -Tipo Positivo 'Get-ProgramaDoComando: só o NOME do programa (com aspas, sem aspas com espaço, aspas sem fim); rundll32, wscript e powershell levam o alvo entre parênteses; nunca o caminho, a unidade nem o nome do usuário que estava no caminho' {
    $u = $Script:UsuarioSecretoT
    $casos = [ordered]@{
        '"C:\Program Files\Fornecedor\App.exe" /min' = 'App.exe'; 'C:\Program Files\Fornecedor\App.exe /min' = 'App.exe'; 'C:\Ferramentas\agente.exe' = 'agente.exe'
        'rundll32.exe C:\Windows\System32\shell32.dll,Control_RunDLL' = 'rundll32.exe (shell32.dll)'
        ('wscript.exe "C:\Users\{0}\AppData\Roaming\script.vbs"' -f $u) = 'wscript.exe (script.vbs)'
        ('"C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe" -WindowStyle Hidden -File "C:\Users\{0}\x.ps1"' -f $u) = 'powershell.exe (x.ps1)'
        '"C:\App\Sem Fim.exe' = 'Sem Fim.exe'; 'mshta.exe' = 'mshta.exe'; '   ' = '' }
    $ruins = @(foreach ($k in $casos.Keys) { $r = Get-ProgramaDoComando $k; if ($r -cne $casos[$k]) { '[{0}] -> [{1}] (esperado [{2}])' -f ($k -replace [regex]::Escape($u), 'USUARIO'), $r, $casos[$k] } })
    $saidas = @($casos.Keys | ForEach-Object { Get-ProgramaDoComando $_ })
    Test-TudoT ([ordered]@{ nomes = ($ruins.Count -eq 0); semCaminho = (@($saidas | Where-Object { $_ -match '[\\/:]' -or $_.IndexOf($u, [StringComparison]::OrdinalIgnoreCase) -ge 0 }).Count -eq 0)
        vazio = ((Get-ProgramaDoComando $null) -ceq '') }) ($ruins -join ' | ') }

Test-Caso -Id 'P2' -Tipo Positivo 'ConvertTo-DataInstalacao: "20261201" = "2026-12-01" (com espaço nas pontas também); outro formato, ano fora de 1990–2100, mês ou dia impossível e vazio = nulo' {
    $ok = [ordered]@{ valida = ((ConvertTo-DataInstalacao '20261201') -ceq '2026-12-01') -and ((ConvertTo-DataInstalacao ' 20260101 ') -ceq '2026-01-01') -and ((ConvertTo-DataInstalacao '19900101') -ceq '1990-01-01') }
    $nulos = @(foreach ($t in @('2026-12-01', '19891231', '21010101', '20261301', '20261232', '20260001', '2026121', '', 'abcdefgh')) { if ($null -ne (ConvertTo-DataInstalacao $t)) { $t } })
    $ok['nulos'] = ($nulos.Count -eq 0)
    Test-TudoT $ok ($nulos -join ',') }

Test-Caso -Id 'P3' -Tipo Contrato 'Classificação dos itens de inicialização ($Script:RegrasInicializacao, a PRIMEIRA regra vale): 11 regras (6 "manter" antes de 5 "pode desativar"), todas sem diferença de maiúsculas; segurança, antivírus, gerenciamento, VPN, driver e Microsoft 365 = manter; jogos, torrent, comunicador pessoal, navegador pré-carregado e limpeza = pode desativar; desconhecido = avaliar; driver antes de jogo' {
    $cl = { param([string]$Nome, [string]$Prog = '') $r = Get-ClassificacaoInicializacao -Nome $Nome -Programa $Prog; '{0}|{1}' -f $r.Classe, $r.Motivo }
    $esp = [ordered]@{
        'SecurityHealth/SecurityHealthSystray.exe' = 'manter|segurança do Windows'; 'Avast Antivirus/AvastUI.exe' = 'manter|antivírus ou proteção da empresa'
        'IntuneManagementExtension/' = 'manter|agente de gerenciamento da TI'; 'GlobalProtect/PanGPA.exe' = 'manter|VPN ou acesso corporativo'
        'RtkAudUService/RtkAudUService64.exe' = 'manter|driver de áudio, vídeo ou touchpad do fabricante'; 'OneDrive/OneDrive.exe' = 'manter|Microsoft 365 da empresa (sincronização e comunicação)'
        'Spotify/Spotify.exe' = 'pode desativar|jogos, música ou vídeo: abre quando o usuário quiser'; 'uTorrent/uTorrent.exe' = 'pode desativar|cliente de torrent'
        'WhatsApp/WhatsApp.exe' = 'pode desativar|comunicador pessoal: abre quando o usuário precisar'
        'MicrosoftEdgeAutoLaunch_0A1B/msedge.exe' = 'pode desativar|navegador pré-carregado: desativar não afeta o uso'; 'CCleaner Smart Cleaning/CCleaner64.exe' = 'pode desativar|utilitário de limpeza de terceiros'
        'AgenteDesconhecido/agente.exe' = 'avaliar|não reconhecido: confira o editor e se o usuário usa'; 'SteamHelper/nvcontainer.exe' = 'manter|driver de áudio, vídeo ou touchpad do fabricante' }
    $ruins = @(foreach ($k in $esp.Keys) { $p2 = $k -split '/', 2; $r = & $cl $p2[0] $p2[1]; if ($r -cne $esp[$k]) { '{0} -> {1}' -f $k, $r } })
    $R = @($Script:RegrasInicializacao)
    $classes = (@($R | ForEach-Object { $_.Classe }) -join ',')
    Test-TudoT ([ordered]@{ exemplos = ($ruins.Count -eq 0); regras = ($R.Count -eq 11) -and ($classes -ceq ((@('manter') * 6 + @('pode desativar') * 5) -join ','))
        semMaiusculas = (@($R | Where-Object { -not "$($_.Padrao)".StartsWith('(?i)') -or -not "$($_.Motivo)".Trim() }).Count -eq 0) }) ($ruins -join ' | ') }

Test-Caso -Id 'P4' -Tipo Reproducao 'Nome curto dentro de outra palavra não classifica (limite de palavra): "TeamSpeak" = avaliar (antes: "manter — Microsoft 365" pelo "teams"); "LeadManager" e "ReadMeViewer" = avaliar (antes: "pode desativar — jogos" pelo "eadm"); Teams (clássico, novo e ms-teams), EADM e EA Desktop continuam reconhecidos' {
    $cl = { param([string]$Nome, [string]$Prog = '') (Get-ClassificacaoInicializacao -Nome $Nome -Programa $Prog).Classe }
    $esp = [ordered]@{ 'TeamSpeak 3 Client/ts3client_win64.exe' = 'avaliar'; 'LeadManager/leadmgr.exe' = 'avaliar'; 'ReadMeViewer/readme.exe' = 'avaliar'
        'com.squirrel.Teams.Teams/Update.exe' = 'manter'; 'MSTeams/ms-teams.exe' = 'manter'; 'Teams/Teams.exe' = 'manter'; 'EADM/EADesktop.exe' = 'pode desativar'; 'EA Desktop/' = 'pode desativar' }
    $ruins = @(foreach ($k in $esp.Keys) { $p2 = $k -split '/', 2; $r = & $cl $p2[0] $p2[1]; if ($r -cne $esp[$k]) { '{0} -> {1}' -f $k, $r } })
    Test-TudoT ([ordered]@{ limiteDePalavra = ($ruins.Count -eq 0) }) ($ruins -join ' | ') }

Test-Caso -Id 'P5' -Tipo Positivo 'Get-ModeloProgramas (fixturas): 6 programas por escopo, os 5 com data como recentes (mais novo primeiro), tamanho em bytes; inicialização na ordem ativos > "pode desativar" > "avaliar" > "manter" > nome, com o desativado no fim; 5 ativos = conforme; 1 pode desativar = informação com o caminho em TEXTO; resumo "nada a corrigir"' {
    $m = Get-ModeloProgT; $p = $m.Programas; $i = $m.Inicializacao; $ach = @($m.Achados)
    $ac = @(Get-AchT $ach 'Info' '^6 programa'); $pd = @(Get-AchT $ach 'Info' '^1 item\(ns\) pode')
    Test-TudoT ([ordered]@{
        programas = ($p.Lido -eq $true) -and ($p.Total -eq 6) -and ($p.UsuariosLidos -eq 1) -and ((@($p.PorEscopo | ForEach-Object { '{0}={1}' -f $_.Nome, $_.Quantidade }) -join ',') -ceq 'Máquina 64 bits=3,Usuário=2,Máquina 32 bits=1')
        recentes = ((@($p.Recentes | ForEach-Object { '{0}={1}' -f $_.Nome, $_.InstaladoEm }) -join '|') -ceq 'Spotify=2026-12-05|Google Chrome=2026-12-01|7-Zip 24.08 (x64)=2026-11-20|Microsoft 365 Apps para Grandes Empresas=2026-10-15|Programa "Com Aspas", e vírgula=2026-01-01')
        bytes = (@($p.Itens | Where-Object { $_.Nome -ceq 'Spotify' })[0].TamanhoBytes -eq 389120000) -and ($null -eq @($p.Itens | Where-Object { $_.Nome -ceq 'Adobe Acrobat Reader' })[0].TamanhoBytes)
        ordem = ((@($i.Itens | ForEach-Object { '{0}:{1}' -f $_.Nome, $_.Classe }) -join ',') -ceq 'Spotify:pode desativar,AgenteDesconhecido:avaliar,OneDrive:manter,RtkAudUService:manter,SecurityHealth:manter,Discord:pode desativar')
        contagens = ('{0},{1},{2},{3},{4}' -f $i.Total, $i.Ativos, $i.Desativados, $i.PodemDesativar, $i.UsuarioDaSessao) -ceq '6,5,1,1,True'
        achados = ($ach.Count -eq 3) -and ($ac.Count -eq 1) -and ("$($ac[0].Evidencia)" -ceq 'Máquina 64 bits (3), Usuário (2), Máquina 32 bits (1) · 1 usuário(s) com sessão carregada') -and
                  (Test-AchT $ach 'Conforme' '^5 item\(ns\) ativo\(s\) na inicialização$') -and ($pd.Count -eq 1) -and ("$($pd[0].Evidencia)" -ceq 'Spotify') -and ("$($pd[0].ProximoPasso)" -cmatch '^Para desativar: Gerenciador de Tarefas \(Ctrl\+Shift\+Esc\) > Aplicativos de inicialização\. A ferramenta não altera nada\.$')
        resumo = ("$($m.Resumo.Nivel)" -ceq 'Conforme') -and ("$($m.Resumo.Texto)" -ceq 'nada a corrigir') -and (@($m.Arquivos).Count -eq 0) -and ($m.ColetadoEmUtc -ceq '2026-12-08T12:00:00.0000000Z') }) }

Test-Caso -Id 'P6' -Tipo Positivo 'Limites da opção 18: 14 itens ativos = conforme, 15 = aviso "logon lento" (ItensAtivosAviso), 15 com 1 desativado = conforme; 7 que podem ser desativados = 5 nomes e "e mais 2"; 20 programas com data = os 15 mais novos (Recentes), empate pelo nome; conta da sessão não lida = informação; erro parcial = "leitura incompleta"; leitura que falhou ou ausente = "não verificado" (nunca "nada instalado")' {
    $it = { param([int]$Qtd, [string]$Nome = 'Item', [string]$Est = 'Ativado') @(1..$Qtd | ForEach-Object { [pscustomobject]@{ Nome = ('{0}{1:00}' -f $Nome, $_); Programa = 'x.exe'; Origem = 'Run (máquina)'; Escopo = 'Máquina'; Estado = $Est } }) }
    $ini = { param([object[]]$Itens, [bool]$Sessao = $true, [string[]]$Erros = @()) [pscustomobject]@{ Lido = $true; Erros = $Erros; Itens = @($Itens); UsuarioDaSessao = $Sessao } }
    $mod = { param($Ini, $Prog = (New-ProgramasT)) Get-ModeloProgramas -Programas $Prog -Inicializacao $Ini -AgoraUtc $Script:AgoraAnaliseT }
    $a14 = @((& $mod (& $ini (& $it 14))).Achados); $a15 = @((& $mod (& $ini (& $it 15))).Achados); $a15d = @((& $mod (& $ini (@(& $it 14) + @(& $it 1 'Off' 'Desativado')))).Achados)
    $sete = @((& $mod (& $ini (& $it 7 'Spotify'))).Achados | Where-Object { "$($_.Texto)" -cmatch '^7 item\(ns\) pode' })
    $vinte = [pscustomobject]@{ Lido = $true; Erros = @(); UsuariosLidos = 0; Itens = @(1..20 | ForEach-Object { [pscustomobject]@{ Nome = ('P{0:00}' -f (21 - $_)); Versao = '1'; Editor = 'E'; InstaladoEm = ('202601{0:00}' -f [Math]::Min($_, 19)); TamanhoKB = 1; Escopo = 'Máquina 64 bits' } }) }
    $rv = @((& $mod (& $ini @()) $vinte).Programas.Recentes)
    $sem = @((& $mod (& $ini (& $it 2) $false)).Achados); $inc = (& $mod (& $ini (& $it 2) $true @('Run (usuário): acesso negado')) ([pscustomobject]@{ Lido = $true; Erros = @('Usuário: chave ilegível'); UsuariosLidos = 0; Itens = @() }))
    $f = Get-ModeloProgramas -Programas (New-ProgramasT -Falha) -Inicializacao (New-InicializacaoT -Falha) -AgoraUtc $Script:AgoraAnaliseT; $z = Get-ModeloProgramas -AgoraUtc $Script:AgoraAnaliseT
    Test-TudoT ([ordered]@{ catorze = Test-AchT $a14 'Conforme' '^14 item\(ns\) ativo\(s\) na inicialização$'; quinze = Test-AchT $a15 'Atencao' '^15 itens ativos na inicialização: o logon fica lento$'
        quinzeComDesativado = Test-AchT $a15d 'Conforme' '^14 item\(ns\) ativo'
        eMais = ($sete.Count -eq 1) -and ("$($sete[0].Evidencia)" -ceq 'Spotify01, Spotify02, Spotify03, Spotify04, Spotify05 e mais 2')
        recentes = ($rv.Count -eq 15) -and ("$($rv[0].InstaladoEm)|$($rv[0].Nome)|$($rv[1].Nome)" -ceq '2026-01-19|P01|P02') -and ("$($rv[14].InstaladoEm)" -ceq '2026-01-06')
        contaExecucao = Test-AchT $sem 'Info' '^Itens do usuário lidos na conta que executa a ferramenta \(a conta da sessão não foi identificada ou não tem a hive carregada\)\.$'
        incompleta = ("$((Get-AchT $inc.Achados 'Info' '^0 programa')[0].Evidencia)" -cmatch ' · leitura incompleta: 1 erro\(s\)$') -and ("$((Get-AchT $inc.Achados 'Conforme')[0].Evidencia)" -cmatch ' · leitura incompleta: 1 erro\(s\)$')
        falha = ((@($f.Achados | ForEach-Object { "$($_.Nivel)|$($_.Texto)" }) -join ' / ') -ceq 'SemDado|Programas instalados: não verificado — exige administrador / SemDado|Itens de inicialização: não verificado — exige administrador') -and
                ("$($f.Resumo.Nivel)" -ceq 'SemDado') -and ($f.Programas.Lido -eq $false) -and ($f.Programas.Total -eq 0)
        ausente = ((@($z.Achados | ForEach-Object { "$($_.Texto)" }) -join ' / ') -ceq 'Programas instalados: não verificado — a consulta falhou: sem resposta / Itens de inicialização: não verificado — a consulta falhou: sem resposta')
        limites = ($Script:LimitesProgramas.ItensAtivosAviso -eq 15) -and ($Script:LimitesProgramas.Recentes -eq 15) }) }

Test-Caso -Id 'P7' -Tipo Contrato 'CSV da opção 18: campo SEMPRE entre aspas (aspas dobradas), quebra e tabulação viram espaço, texto que começa com = + - @ ganha apóstrofo (o Excel não executa); as linhas EXATAS dos dois CSV das fixturas — ";" e vírgula decimal (MB), o desativado no fim' {
    $campos = [ordered]@{ '' = '""'; 'a"b' = '"a""b"'; '=CMD()' = '"''=CMD()"'; '+1' = '"''+1"'; '-x' = '"''-x"'; '@SOMA' = '"''@SOMA"'; "a`r`nb`tc" = '"a b c"'; 'meio=ok' = '"meio=ok"' }
    $ruins = @(foreach ($k in $campos.Keys) { $r = ConvertTo-CampoCsv $k; if ($r -cne $campos[$k]) { '[{0}] -> {1}' -f $k, $r } })
    $csv = Get-LinhasCsvProgramas -Modelo (Get-ModeloProgT)
    $espP = @('"Nome";"Versão";"Editor";"Instalado em";"Tamanho (MB)";"Escopo"', '"7-Zip 24.08 (x64)";"24.08";"Igor Pavlov";"2026-11-20";"5,8";"Máquina 64 bits"',
        '"Adobe Acrobat Reader";"24.004";"Adobe";"";"";"Máquina 32 bits"', '"Google Chrome";"131.0.6778.86";"Google LLC";"2026-12-01";"439,5";"Máquina 64 bits"',
        '"Microsoft 365 Apps para Grandes Empresas";"16.0.18129";"Microsoft Corporation";"2026-10-15";"3125,0";"Máquina 64 bits"',
        '"Programa ""Com Aspas"", e vírgula";"1.0";"Editor; Fictício";"2026-01-01";"0,0";"Usuário"', '"Spotify";"1.2.50";"Spotify AB";"2026-12-05";"371,1";"Usuário"')
    $espI = @('"Nome";"Programa";"Origem";"Escopo";"Estado";"Classificação";"Motivo"',
        '"Spotify";"Spotify.exe";"Run (usuário)";"Usuário";"Ativado";"pode desativar";"jogos, música ou vídeo: abre quando o usuário quiser"',
        '"AgenteDesconhecido";"agente.exe";"Pasta Inicializar (usuário)";"Usuário";"Ativado";"avaliar";"não reconhecido: confira o editor e se o usuário usa"',
        '"OneDrive";"OneDrive.exe";"Run (usuário)";"Usuário";"Ativado";"manter";"Microsoft 365 da empresa (sincronização e comunicação)"',
        '"RtkAudUService";"RtkAudUService64.exe";"Run (máquina)";"Máquina";"Ativado";"manter";"driver de áudio, vídeo ou touchpad do fabricante"',
        '"SecurityHealth";"SecurityHealthSystray.exe";"Run (máquina)";"Máquina";"Ativado";"manter";"segurança do Windows"',
        '"Discord";"Update.exe";"Run (usuário)";"Usuário";"Desativado";"pode desativar";"jogos, música ou vídeo: abre quando o usuário quiser"')
    $difP = @(for ($k = 0; $k -lt [Math]::Max($espP.Count, @($csv.Programas).Count); $k++) { if ("$(@($csv.Programas)[$k])" -cne "$($espP[$k])") { 'P{0}: {1}' -f $k, @($csv.Programas)[$k] } })
    $difI = @(for ($k = 0; $k -lt [Math]::Max($espI.Count, @($csv.Inicializacao).Count); $k++) { if ("$(@($csv.Inicializacao)[$k])" -cne "$($espI[$k])") { 'I{0}: {1}' -f $k, @($csv.Inicializacao)[$k] } })
    $vazio = Get-LinhasCsvProgramas -Modelo (Get-ModeloProgramas -AgoraUtc $Script:AgoraAnaliseT)
    Test-TudoT ([ordered]@{ campos = ($ruins.Count -eq 0); programas = ($difP.Count -eq 0); inicializacao = ($difI.Count -eq 0)
        soCabecalho = (@($vazio.Programas).Count -eq 1) -and (@($vazio.Inicializacao).Count -eq 1) }) ((@($ruins) + @($difP) + @($difI)) -join ' | ') }

Test-Caso -Id 'P8' -Tipo Positivo 'Save-CsvAnalista na SANDBOX: UTF-8 COM BOM, linhas com CRLF (e no fim), nenhum .tmp sobra, sobrescreve; destino que é PASTA ou JUNÇÃO é recusado sem escrever nada dentro; falha no Move-Item = não gravado, com o motivo, e o .tmp apagado' {
    Reset-CenarioT; Use-Original 'Save-CsvAnalista'
    $dir = New-PastaSandboxT 'csv'; $arq = Join-Path $dir 'Manutencao_Windows_T_Programas.csv'
    $r1 = Save-CsvAnalista -Arquivo $arq -Linhas @('"a";"b"', '"c";"ç"'); $t1 = Get-TextoUtf8BomT $arq
    $r2 = Save-CsvAnalista -Arquivo $arq -Linhas @('"x"'); $t2 = Get-TextoUtf8BomT $arq
    $pd = Join-Path $dir 'eh-pasta.csv'; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $pd -Force | Out-Null
    $r3 = Save-CsvAnalista -Arquivo $pd -Linhas @('"x"')
    $alvo = Join-Path $dir 'alvo'; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $alvo -Force | Out-Null; $lk = Join-Path $dir 'link.csv'
    $temLink = New-JunctionSandbox -Link $lk -Destino $alvo
    $r4 = if ($temLink) { Save-CsvAnalista -Arquivo $lk -Linhas @('"x"') } else { $null }
    Set-Mock 'Move-Item' { throw 'movimento simulado' }
    $r5 = Save-CsvAnalista -Arquivo (Join-Path $dir 'falha.csv') -Linhas @('"x"')
    Reset-TodosMocks
    $sobra = @((Get-ArquivosPastaT $dir) | Where-Object { $_ -like '*.tmp' })
    Test-TudoT ([ordered]@{ gravado = $r1.Gravado -and ($null -eq $r1.Erro) -and ($r1.Arquivo -ceq $arq) -and $t1.Bom -and ($t1.Texto -ceq ("`"a`";`"b`"`r`n`"c`";`"ç`"`r`n"))
        sobrescreve = $r2.Gravado -and ($t2.Texto -ceq "`"x`"`r`n")
        pasta = (-not $r3.Gravado) -and ("$($r3.Erro)" -ceq 'o destino existe e é pasta ou link') -and (@(Get-ArquivosPastaT $pd).Count -eq 0)
        juncao = $temLink -and (-not $r4.Gravado) -and ("$($r4.Erro)" -ceq 'o destino existe e é pasta ou link') -and (@(Get-ArquivosPastaT $alvo).Count -eq 0)
        moveFalha = (-not $r5.Gravado) -and ("$($r5.Erro)" -ceq 'movimento simulado') -and (-not (Test-Path -LiteralPath (Join-Path $dir 'falha.csv')))
        semTmp = ($sobra.Count -eq 0) }) ('sobras: ' + ($sobra -join ',')) }

Test-Caso -Id 'P9' -Tipo Positivo 'Start-ProgramasInicializacao (original) com as leituras SIMULADAS: lê programas e inicialização com o SID da sessão; grava os DOIS CSV na pasta de logs da sandbox (Manutencao_Windows_<RunId>_*.csv, BOM, cabeçalho e 6 itens); guarda o modelo no estado; log SÓ INFO (início, os CSV, o resumo), sem nome de usuário; nenhum módulo registrado' {
    Reset-CenarioT; Use-Original 'Start-ProgramasInicializacao'; Use-Original 'Save-CsvAnalista'
    Set-Mock 'Get-SidContaSessao' { param($Identidade) 'S-1-5-21-1-2-3-1001' }
    Set-Mock 'Read-ProgramasInstalados' { Add-Chamada 'Ler:Programas'; New-ProgramasT }
    Set-Mock 'Read-ItensInicializacao' { param([string]$SidUsuario = '') Add-Chamada ('Ler:Inicializacao:' + $SidUsuario); New-InicializacaoT }
    $dir = New-LogPastaT
    $m = Start-ProgramasInicializacao
    $nP = 'Manutencao_Windows_TESTE0008000_Programas.csv'; $nI = 'Manutencao_Windows_TESTE0008000_Inicializacao.csv'
    $cP = Get-TextoUtf8BomT (Join-Path $dir $nP); $cI = Get-TextoUtf8BomT (Join-Path $dir $nI)
    Test-TudoT ([ordered]@{ leituras = ((Get-Chamadas 'Ler:Programas') -eq 1) -and ((Get-Chamadas 'Ler:Inicializacao:S-1-5-21-1-2-3-1001') -eq 1)
        estado = [object]::ReferenceEquals($Script:Estado.Programas, $m) -and ($m.ColetadoEmUtc -ceq '2026-12-08T12:00:00.0000000Z')
        arquivos = ((@($m.Arquivos | ForEach-Object { '{0}:{1}:{2}' -f $_.Tipo, $_.Nome, $_.Gravado }) -join ',') -ceq ('Programas:{0}:True,Inicializacao:{1}:True' -f $nP, $nI)) -and
                   ((@(Get-ArquivosPastaT $dir) -join ',') -ceq ((@($nI, $nP, (Split-Path -Leaf $Script:Estado.LogFile)) | Sort-Object) -join ','))
        conteudo = $cP.Bom -and $cI.Bom -and (@($cP.Texto -split "`r`n").Count -eq 8) -and (@($cI.Texto -split "`r`n").Count -eq 8) -and $cP.Texto.StartsWith('"Nome";"Versão";') -and $cI.Texto.StartsWith('"Nome";"Programa";')
        soInfo = ((Get-NiveisLogT) -join ',') -ceq 'INFO'
        log = ($Script:Log[0] -ceq '[INFO] Programas e inicialização: leitura iniciada (somente leitura; grava só os CSV na pasta de logs).') -and
              (@($Script:Log | Where-Object { $_ -ceq ('[INFO] Programas e inicialização: CSV {0} gravado.' -f $nP) }).Count -eq 1) -and
              ($Script:Log[$Script:Log.Count - 1] -ceq '[INFO] Programas e inicialização: 6 programa(s); 6 item(ns) de inicialização (5 ativo(s)).')
        semUsuario = (@($Script:Log | Where-Object { $_.IndexOf($Script:UsuarioSecretoT, [StringComparison]::OrdinalIgnoreCase) -ge 0 }).Count -eq 0)
        semModulo = ($Script:ModulosDetalhe.Count -eq 0) -and ($Script:Modulos.Count -eq 0) }) ('arquivos: ' + (@($m.Arquivos | ForEach-Object { '{0}:{1}:{2}' -f $_.Tipo, $_.Nome, $_.Gravado }) -join ',') + ' | pasta: ' + (@(Get-ArquivosPastaT $dir) -join ',')) }

Test-Caso -Id 'P10' -Tipo Regressao 'Start-ProgramasInicializacao sem pasta de logs (ou com a pasta ausente) não grava CSV e diz por quê (INFO); leituras que lançam viram "não verificado" (CSV só com o cabeçalho); conta da sessão não identificada = INFO e a leitura na conta de execução (SID vazio) — nada vira erro nem aviso' {
    $prep = { param([switch]$Lanca, [switch]$SidLanca) Reset-CenarioT; Use-Original 'Start-ProgramasInicializacao'; Use-Original 'Save-CsvAnalista'; $Script:LancaPT = [bool]$Lanca; $Script:SidLancaPT = [bool]$SidLanca
        Set-Mock 'Get-SidContaSessao' { param($Identidade) if ($Script:SidLancaPT) { throw 'identidade simulada' }; 'S-1-5-21-1-2-3-1001' }
        Set-Mock 'Read-ProgramasInstalados' { if ($Script:LancaPT) { throw 'registro simulado' }; New-ProgramasT }
        Set-Mock 'Read-ItensInicializacao' { param([string]$SidUsuario = '') Add-Chamada ('Ler:Inicializacao:' + $SidUsuario); if ($Script:LancaPT) { throw 'registro simulado' }; New-InicializacaoT } }
    & $prep; $m1 = Start-ProgramasInicializacao
    $ok = [ordered]@{ semPasta = (@($m1.Arquivos).Count -eq 0) -and (@($Script:Log | Where-Object { $_ -ceq '[INFO] Programas e inicialização: pasta de logs indisponível; os CSV não foram gravados.' }).Count -eq 1) }
    & $prep; $Script:Estado.LogFile = Join-Path $Script:H.TmpBase 'nao-existe\Manutencao_Windows_x.log'; $m2 = Start-ProgramasInicializacao
    $ok['pastaAusente'] = (@($m2.Arquivos).Count -eq 0) -and (-not (Test-Path -LiteralPath (Join-Path $Script:H.TmpBase 'nao-existe')))
    & $prep -Lanca; $dir = New-LogPastaT; $m3 = Start-ProgramasInicializacao
    $ok['lanca'] = ((@($m3.Achados | ForEach-Object { "$($_.Nivel)|$($_.Texto)" }) -join ' / ') -ceq 'SemDado|Programas instalados: não verificado — a consulta falhou: registro simulado / SemDado|Itens de inicialização: não verificado — a consulta falhou: registro simulado') -and
                   ((Get-TextoUtf8BomT (Join-Path $dir 'Manutencao_Windows_TESTE0008000_Programas.csv')).Texto -ceq ('"Nome";"Versão";"Editor";"Instalado em";"Tamanho (MB)";"Escopo"' + "`r`n"))
    & $prep -SidLanca; $null = Start-ProgramasInicializacao
    $ok['contaExecucao'] = ((Get-Chamadas 'Ler:Inicializacao:') -eq 1) -and (@($Script:Log | Where-Object { $_ -ceq '[INFO] Programas e inicialização: a conta da sessão não foi identificada (identidade simulada); os itens do usuário vêm da conta de execução.' }).Count -eq 1)
    $ok['soInfo'] = ((Get-NiveisLogT) -join ',') -ceq 'INFO'
    Test-TudoT $ok }

Test-Caso -Id 'P11' -Tipo Positivo 'Tela da opção 18 (Add-LinhasProgramas) em 60, 80, 120 e 200: nenhuma linha passa de L-1 (modelo completo, leitura que falhou e sem modelo); marcadores [PODE DESATIVAR], [AVALIAR], [MANTER] e [DESATIVADO]; "5 de 6" recentes; o rodapé diz onde estão os CSV, por que não foram gravados ou que não há pasta; Show-ProgramasInicializacao: UMA tela (nada com -Silencioso)' {
    Reset-CenarioT
    $mods = @((Get-ModeloProgT -ComArquivos), (Get-ModeloProgramas -Programas (New-ProgramasT -Falha) -Inicializacao (New-InicializacaoT -Falha) -AgoraUtc $Script:AgoraAnaliseT), $null)
    $larg = @(foreach ($mm in $mods) { foreach ($Lg in @(60, 80, 120, 200)) { $lin = New-Object System.Collections.ArrayList; Add-LinhasProgramas -Destino $lin -Modelo $mm -Largura $Lg; $nl = Get-LargasT $lin $Lg; if ($nl) { '{0}@{1}: {2}' -f $(if ($mm) { $mm.Resumo.Nivel } else { 'nulo' }), $Lg, $nl } } })
    $tela = { param($Mod) $lin = New-Object System.Collections.ArrayList; Add-LinhasProgramas -Destino $lin -Modelo $Mod -Largura 120; , $lin }
    $tx = @(Get-LinhasTextoT (& $tela (Get-ModeloProgT -ComArquivos)))
    $marcas = @($tx | ForEach-Object { if ($_ -cmatch '^ (\[(PODE DESATIVAR|AVALIAR|MANTER|DESATIVADO)\]) +(\S+)') { '{0}{1}' -f $Matches[1], $Matches[3] } })
    $mErro = Get-ModeloProgT; $mErro.Arquivos = @([pscustomobject]@{ Tipo = 'Programas'; Nome = 'a.csv'; Gravado = $false; Erro = 'disco cheio' })
    $ok = [ordered]@{ larguras = ($larg.Count -eq 0)
        marcadores = (($marcas -join ',') -ceq '[PODE DESATIVAR]Spotify,[AVALIAR]AgenteDesconhecido,[MANTER]OneDrive,[MANTER]RtkAudUService,[MANTER]SecurityHealth,[DESATIVADO]Discord')
        recentes = (@($tx | Where-Object { $_ -cmatch '^ --- INSTALADOS RECENTEMENTE ---\s+5 de 6$' }).Count -eq 1)
        csvGravados = ((Get-TextoCorridoT (& $tela (Get-ModeloProgT -ComArquivos))) -match 'Lista completa nos CSV da pasta de logs: Manutencao_Windows_X_Programas\.csv e Manutencao_Windows_X_Inicializacao\.csv\.')
        csvFalha = ((Get-TextoCorridoT (& $tela $mErro)) -match 'Os CSV não foram gravados: disco cheio\.')
        semPasta = ((Get-TextoCorridoT (& $tela (Get-ModeloProgT))) -match 'Sem pasta de logs: os CSV não foram gravados\.')
        semModelo = ((Get-TextoCorridoT (& $tela $null)) -match 'programas e inicialização não lidos nesta sessão \(a opção 18 lê; somente leitura\)') }
    $Script:Estado.Programas = Get-ModeloProgT; Show-ProgramasInicializacao; $ok['silencioso'] = ($Script:TelasT.Count -eq 0)
    $Script:Silencioso = $false; try { Show-ProgramasInicializacao } finally { $Script:Silencioso = $true }
    $ok['umaTela'] = ($Script:TelasT.Count -eq 1) -and ((Get-TextoCorridoT $Script:TelasT[0]) -match '\[PODE DESATIVAR\] Spotify \(Spotify\.exe\)')
    Test-TudoT $ok (($larg -join ' | ') + ' | ' + ($marcas -join ',')) }

Test-Caso -Id 'P12' -Tipo Contrato 'Relatório da opção 18: seção Programas com os campos na ordem, SEM a lista completa de programas (só no CSV), os recentes sem o tamanho, os itens de inicialização classificados, o nome dos CSV e os achados; sem modelo = nulo. HTML: id "programas", 6 itens e 5 recentes, selos warn/info/ok pela classificação, TUDO escapado, nenhum script; sem seção = texto vazio' {
    $r = ConvertTo-ProgramasRelatorio -Modelo (Get-ModeloProgT -ComArquivos)
    $m = Get-ModeloProgT -ComArquivos; $m.Programas.Recentes[0].Nome = '<b>X</b>'; $m.Inicializacao.Itens[0].Nome = '<img src=x onerror=alert(1)>'
    $htm = ConvertTo-SecaoHtmlProgramas -Programas (ConvertTo-ProgramasRelatorio -Modelo $m)
    Test-TudoT ([ordered]@{ campos = ((@($r.PSObject.Properties.Name) -join ',') -ceq 'Versao,ColetadoEmUtc,Resumo,Programas,Inicializacao,Arquivos,Achados')
        semListaCompleta = (-not $r.Programas.PSObject.Properties['Itens']) -and ((@($r.Programas.PSObject.Properties.Name) -join ',') -ceq 'Lido,Total,PorEscopo,UsuariosLidos,Erros,Recentes') -and
                           ((@($r.Programas.Recentes[0].PSObject.Properties.Name) -join ',') -ceq 'Nome,Versao,Editor,InstaladoEm,Escopo') -and (@($r.Programas.Recentes).Count -eq 5)
        inicializacao = (@($r.Inicializacao.Itens).Count -eq 6) -and ((@($r.Inicializacao.Itens[0].PSObject.Properties.Name) -join ',') -ceq 'Nome,Programa,Origem,Escopo,Estado,Classe,Motivo')
        arquivosAchados = (@($r.Arquivos).Count -eq 2) -and (@($r.Achados).Count -eq 3); nulo = ($null -eq (ConvertTo-ProgramasRelatorio -Modelo $null))
        html = $htm.Contains('id="programas"') -and ([regex]::Matches($htm, '<tr><td>').Count -eq 11) -and ([regex]::Matches($htm, 'class="selo warn"').Count -eq 1) -and
               ([regex]::Matches($htm, 'class="selo info"').Count -eq 2) -and ([regex]::Matches($htm, 'class="selo ok"').Count -eq 3) -and $htm.Contains('Lista completa nos CSV da pasta de logs:')
        escapado = (-not $htm.Contains('<b>X</b>')) -and $htm.Contains('&lt;b&gt;X&lt;/b&gt;') -and (-not $htm.Contains('<img src=x')) -and $htm.Contains('&lt;img src=x onerror=alert(1)&gt;')
        semScript = ($htm -notmatch '<script') -and ($htm -notmatch '<[a-z][^>]*\son[a-z]+\s*='); vazio = ((ConvertTo-SecaoHtmlProgramas -Programas $null) -ceq '') }) }
}

# =============================================================================
#  L — LEITURAS (CONTRATO ESTÁTICO)
# =============================================================================
if (Test-Grupo 'L') {
Write-Host ''; Write-Host '=== L — LEITURAS DO REGISTRO E DA PASTA DE LOGS: SÓ LEITURA (AST) ===' -ForegroundColor Cyan

Test-Caso -Id 'L1' -Tipo Contrato 'Leituras das opções 18 e 19 (Read-ProgramasInstalados, Read-ItensInicializacao, Get-AprovacaoInicializacao, Add-ItensRunInicializacao, Add-ItensPastaInicializacao e Read-HistoricoMaquina): OpenSubKey SEMPRE com um argumento (nunca gravável); nenhum método que grava, apaga ou carrega hive (SetValue, CreateSubKey, Delete*, Flush, Save do atalho...); nenhum comando externo nem que escreva; COM só o WScript.Shell' {
    $fs = @('Read-ProgramasInstalados', 'Read-ItensInicializacao', 'Get-AprovacaoInicializacao', 'Add-ItensRunInicializacao', 'Add-ItensPastaInicializacao', 'Read-HistoricoMaquina')
    $metodosProibidos = @('setvalue', 'createsubkey', 'deletevalue', 'deletesubkey', 'deletesubkeytree', 'flush', 'save', 'setaccesscontrol', 'delete', 'moveto', 'copyto', 'writealltext', 'writeallbytes', 'appendalltext', 'create', 'loadkey')
    $cmdOk = @('Get-ChildItem', 'Test-Path', 'Get-Content', 'Get-Command', 'ConvertFrom-Json', 'Where-Object', 'ForEach-Object', 'Sort-Object', 'Select-Object', 'New-Object',
        'Get-AprovacaoInicializacao', 'Add-ItensRunInicializacao', 'Add-ItensPastaInicializacao', 'Get-ProgramaDoComando', 'ConvertFrom-RelatorioHistorico', 'ConvertFrom-LogHistorico', 'Get-ModeloHistorico', 'Format-Bytes')
    $ruins = @(foreach ($f in $fs) {
        $ast = Get-AstRealT $f
        foreach ($mx in @($ast.FindAll({ param($nd) $nd -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true))) {
            $mm = "$($mx.Member)".Trim("'", '"').ToLowerInvariant()
            if ($metodosProibidos -contains $mm) { '{0}: .{1}()' -f $f, $mm }
            if ($mm -eq 'opensubkey' -and @($mx.Arguments).Count -ne 1) { '{0}: OpenSubKey com {1} argumentos' -f $f, @($mx.Arguments).Count } }
        foreach ($c in @($ast.FindAll({ param($nd) $nd -is [System.Management.Automation.Language.CommandAst] }, $true))) {
            $nm = $c.GetCommandName()
            if (-not $nm) { if (-not ($c.InvocationOperator -eq 'Ampersand' -and $c.CommandElements[0] -is [System.Management.Automation.Language.VariableExpressionAst])) { '{0}: invocação dinâmica {1}' -f $f, $c.Extent.Text }; continue }
            if ($cmdOk -notcontains $nm) { '{0}: comando {1}' -f $f, $nm }
            if ($nm -eq 'New-Object' -and $c.Extent.Text -match '-ComObject' -and $c.Extent.Text -notmatch '-ComObject WScript\.Shell\b') { '{0}: COM {1}' -f $f, $c.Extent.Text } } })
    # a AST analisada é a da função REAL: cada leitor abre o Registro, lê valores ou lista a pasta (nunca a guarda vazia)
    $semLeitura = @($fs | Where-Object { $ar = Get-AstRealT $_; @($ar.FindAll({ param($nd) ($nd -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and "$($nd.Member)" -match '^(OpenSubKey|OpenBaseKey|GetValue)$') -or
        ($nd -is [System.Management.Automation.Language.CommandAst] -and $nd.GetCommandName() -eq 'Get-ChildItem') }, $true)).Count -eq 0 })
    Test-TudoT ([ordered]@{ somenteLeitura = ($ruins.Count -eq 0); funcoesReais = ($semLeitura.Count -eq 0) }) ((@($ruins) + @($semLeitura)) -join ' | ') }

Test-Caso -Id 'L2' -Tipo Contrato 'Hives de usuário (Read-ProgramasInstalados): o filtro só aceita contas de pessoa — local ou de domínio (S-1-5-21-...) e Entra (S-1-12-1-...) —, nunca _Classes, .DEFAULT, sistema (S-1-5-18/19/20) nem texto solto; a hive que não está carregada não é aberta (só HKEY_USERS já carregado)' {
    $ast = Get-AstRealT 'Read-ProgramasInstalados'
    $pad = @($ast.FindAll({ param($nd) $nd -is [System.Management.Automation.Language.StringConstantExpressionAst] -and "$($nd.Value)".StartsWith('^S-1-') }, $true) | ForEach-Object { $_.Value })
    $aceita = @('S-1-5-21-1111111111-2222222222-3333333333-1001', 'S-1-12-1-111-222-333-444'); $recusa = @('S-1-5-21-1111111111-2222222222-3333333333-1001_Classes', '.DEFAULT', 'S-1-5-18', 'S-1-5-19', 'S-1-5-20', 'S-1-5-21-x')
    $erro = if ($pad.Count -ne 1) { 'padrões: {0}' -f $pad.Count } else { ((@($aceita | Where-Object { $_ -notmatch $pad[0] }) + @($recusa | Where-Object { $_ -match $pad[0] })) -join ',') }
    $txt = $ast.Extent.Text
    Test-TudoT ([ordered]@{ filtro = ($pad.Count -eq 1) -and (-not $erro); semCarregarHive = ($txt -notmatch '(?i)\breg(\.exe)?\s+load\b|RegLoadKey|LoadKey') }) $erro }
}

# =============================================================================
#  A — ATENDIMENTO (OPÇÃO 19)
# =============================================================================
if (Test-Grupo 'A') {
Write-Host ''; Write-Host '=== A — ATENDIMENTO: TEXTO, LIMITES, ENTRADA DO OPERADOR, E11 E TELA ===' -ForegroundColor Cyan

Test-Caso -Id 'A1' -Tipo Positivo 'ConvertTo-TextoAtendimento e New-Atendimento: controle vira espaço, espaços repetidos viram um, sem espaço nas pontas; chamado até 40, técnico até 60 e observação até 300 caracteres (corte sem espaço no fim); tudo vazio (ou só espaço e controle) = nulo; campo vazio = nulo; registrado em ISO UTC' {
    $c41 = 'C' * 41; $t61 = 'T' * 61; $o301 = 'O' * 301
    $a = New-Atendimento -Chamado $c41 -Tecnico $t61 -Observacao $o301 -AgoraUtc $Script:AgoraAnaliseT
    $soChamado = New-Atendimento -Chamado "  INC-1`t" -AgoraUtc $Script:AgoraAnaliseT
    Test-TudoT ([ordered]@{ controle = ((ConvertTo-TextoAtendimento "a`tb`r`nc") -ceq 'a b c') -and ((ConvertTo-TextoAtendimento "  x    y  ") -ceq 'x y') -and ((ConvertTo-TextoAtendimento $null) -ceq '')
        corte = ((ConvertTo-TextoAtendimento 'abc def' -Maximo 4) -ceq 'abc') -and ((ConvertTo-TextoAtendimento ('z' * 500) -Maximo 0).Length -eq 500)
        limites = ($a.Chamado.Length -eq 40) -and ($a.Tecnico.Length -eq 60) -and ($a.Observacao.Length -eq 300)
        campos = ((@($a.PSObject.Properties.Name) -join ',') -ceq 'Chamado,Tecnico,Observacao,RegistradoEmUtc') -and ($a.RegistradoEmUtc -ceq '2026-12-08T12:00:00.0000000Z')
        parcial = ($soChamado.Chamado -ceq 'INC-1') -and ($null -eq $soChamado.Tecnico) -and ($null -eq $soChamado.Observacao)
        nulo = ($null -eq (New-Atendimento -AgoraUtc $Script:AgoraAnaliseT)) -and ($null -eq (New-Atendimento -Chamado "  `t " -Tecnico "`r`n" -AgoraUtc $Script:AgoraAnaliseT))
        limitesTabela = ('{0},{1},{2},{3},{4},{5}' -f $Script:LimitesAtendimento.Chamado, $Script:LimitesAtendimento.Tecnico, $Script:LimitesAtendimento.Observacao, $Script:LimitesAtendimento.Historico, $Script:LimitesAtendimento.ArquivosLidos, $Script:LimitesAtendimento.JsonMaxBytes) -ceq '40,60,300,10,30,20971520' }) }

Test-Caso -Id 'A2' -Tipo Positivo 'Read-DadosAtendimento com a entrada SIMULADA: pergunta os 3 campos (com o limite e, havendo valor, "ENTER mantém" e "-" apaga); ENTER mantém, "-" apaga, texto novo troca; tudo apagado = nulo; EOF no meio = NADA muda; o log diz só QUAIS campos foram preenchidos (sim/não), nunca os valores' {
    $rodar = { param([object[]]$Entradas) $Script:FilaT = New-FilaT $Entradas
        Set-Mock 'Read-OpcaoOperador' { param([string]$Prompt = '') if ($Script:FilaT.Count) { $Script:FilaT.Dequeue() } else { $null } }
        # o console só pelos REGISTROS de Tests\TelaObjetos.ps1 (Get-RegistrosConsole; regra O1 da 770); o retorno vai para
        # $Script:RetA2T, porque o caso confere a IDENTIDADE do objeto devolvido (o registro guarda só o texto)
        $Script:RetA2T = @()
        $regs = @(Get-RegistrosConsole -ManterSilencioso -Bloco { $Script:RetA2T = @(Read-DadosAtendimento) })
        [pscustomobject]@{ Ret = @($Script:RetA2T); Prompts = @($regs | ForEach-Object { $_.Texto }) } }
    Reset-CenarioT
    $r1 = & $rodar @('INC-SECRETO-800', $Script:UsuarioSecretoT, 'obs secreta'); $e1 = $Script:Estado.Atendimento; $log1 = @($Script:Log)
    $r2 = & $rodar @('', '-', 'nova'); $e2 = $Script:Estado.Atendimento; $log2 = @($Script:Log)
    $r3 = & $rodar @('-', '-', '-'); $e3 = $Script:Estado.Atendimento
    $Script:Estado.Atendimento = $e2; $Script:Log.Clear()
    $r4 = & $rodar @('OUTRO', $null); $e4 = $Script:Estado.Atendimento
    $segredos = @('INC-SECRETO-800', $Script:UsuarioSecretoT, 'obs secreta', 'nova')
    Test-TudoT ([ordered]@{ prompts = ((@($r1.Prompts | ForEach-Object { $_.Trim() }) -join '|') -ceq 'Chamado (até 40 caracteres):|Técnico (até 60 caracteres):|Observação (até 300 caracteres):') -and
                                      ("$($r2.Prompts[0])" -cmatch '^ Chamado \(até 40 caracteres; ENTER mantém "INC-SECRETO-800", "-" apaga\): $')
        registra = ($e1.Chamado -ceq 'INC-SECRETO-800') -and ($e1.Tecnico -ceq $Script:UsuarioSecretoT) -and ($e1.Observacao -ceq 'obs secreta') -and [object]::ReferenceEquals(@($r1.Ret)[0], $e1)
        mantemApagaTroca = ($e2.Chamado -ceq 'INC-SECRETO-800') -and ($null -eq $e2.Tecnico) -and ($e2.Observacao -ceq 'nova')
        tudoApagado = ($null -eq $e3) -and (@($r3.Ret | Where-Object { $null -ne $_ }).Count -eq 0)
        eof = [object]::ReferenceEquals($e4, $e2) -and ($e4.Chamado -ceq 'INC-SECRETO-800') -and (@($Script:Log | Where-Object { $_ -ceq '[INFO] Atendimento: fim da entrada do operador; dados do atendimento NÃO alterados.' }).Count -eq 1)
        logSimNao = (@($log1 | Where-Object { $_ -ceq '[INFO] Atendimento: dados registrados nesta sessão (chamado: sim; técnico: sim; observação: sim); o relatório da sessão os leva.' }).Count -eq 1) -and
                    (@($log2 | Where-Object { $_ -ceq '[INFO] Atendimento: dados registrados nesta sessão (chamado: sim; técnico: não; observação: sim); o relatório da sessão os leva.' }).Count -eq 1)
        logSemValores = (@(@($log1) + @($log2) | Where-Object { $t = $_; @($segredos | Where-Object { $t.IndexOf($_, [StringComparison]::OrdinalIgnoreCase) -ge 0 }).Count }).Count -eq 0) }) }

Test-Caso -Id 'A3' -Tipo Contrato 'E11 — com dados de atendimento o relatório sai mesmo SEM pedido: Write-JsonReport (original, pasta de logs na SANDBOX, sem -RelatorioJson nem GerarRelatorioJson, modo interativo) NÃO publica sem atendimento e PUBLICA com ele (com a seção Atendimento, nenhum .tmp); no Write-FinalReport, o HTML tem a mesma condição (AST); Test-AtendimentoRegistrado segue o estado' {
    $pub = { param($Atend) Reset-CenarioT; $dir = New-LogPastaT; $Script:Config.GerarRelatorioJson = $false; $Script:Config.GerarRelatorioHtml = $false
        $Script:Estado.Inicio = Get-Date; $Script:Estado.Termino = $null; $Script:Estado.StatusFinal = 'SUCESSO'; $Script:Estado.ExitCodeFinal = 0; Set-EvidenciaTemporalTeste -Utc $Script:AgoraAnaliseT
        $Script:Estado.Atendimento = $Atend
        Set-Mock 'Test-Path' { [CmdletBinding()] param([Parameter(Position = 0)][string]$Path, [string]$LiteralPath, [string]$PathType) $c = if ($LiteralPath) { $LiteralPath } else { $Path }; if ($c -match '^(?i)(HK|Registry)') { return $false }
            if ($PathType) { return (Microsoft.PowerShell.Management\Test-Path -LiteralPath $c -PathType $PathType) }; Microsoft.PowerShell.Management\Test-Path -LiteralPath $c }
        $reg = Test-AtendimentoRegistrado
        & { Write-JsonReport } 6> $null *> $null
        $arq = Join-Path $dir 'Manutencao_Windows_TESTE0008000.json'
        [pscustomobject]@{ Registrado = $reg; Existe = (Test-Path -LiteralPath $arq); Json = $(if (Test-Path -LiteralPath $arq) { [IO.File]::ReadAllText($arq) | ConvertFrom-Json } else { $null })
            Pub = @(@($Script:Estado.Publicacoes) | Where-Object { "$($_.Artefato)" -eq 'JSON' }); Tmp = @((Get-ArquivosPastaT $dir) | Where-Object { $_ -like '*.tmp' }).Count } }
    $sem = & $pub $null
    $com = & $pub (New-Atendimento -Chamado 'INC-800' -Tecnico 'Ana' -AgoraUtc $Script:AgoraAnaliseT)
    $ifHtml = @((Get-Item 'function:Write-FinalReport').ScriptBlock.Ast.FindAll({ param($nd) $nd -is [System.Management.Automation.Language.IfStatementAst] -and
        @($nd.Clauses[0].Item2.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] -and $x.GetCommandName() -eq 'Write-HtmlReport' }, $true)).Count }, $true))
    $ifJson = @((Get-Item 'function:Write-JsonReport').ScriptBlock.Ast.FindAll({ param($nd) $nd -is [System.Management.Automation.Language.IfStatementAst] -and "$($nd.Clauses[0].Item1.Extent.Text)" -match 'GerarRelatorioJson' }, $true))
    Test-TudoT ([ordered]@{ semAtendimento = (-not $sem.Registrado) -and (-not $sem.Existe) -and ($sem.Pub.Count -eq 0)
        comAtendimento = $com.Registrado -and $com.Existe -and ($com.Pub.Count -eq 1) -and ("$($com.Pub[0].Estado)" -eq 'Publicado') -and ("$($com.Json.Atendimento.Chamado)" -ceq 'INC-800') -and ($com.Tmp -eq 0)
        htmlMesmaRegra = ($ifHtml.Count -eq 1) -and ("$($ifHtml[0].Clauses[0].Item1.Extent.Text)" -match 'Test-AtendimentoRegistrado')
        jsonRegra = ($ifJson.Count -ge 1) -and ("$($ifJson[0].Clauses[0].Item1.Extent.Text)" -match 'Test-AtendimentoRegistrado') }) }

Test-Caso -Id 'A4' -Tipo Positivo 'Tela da opção 19 (Add-LinhasAtendimento) em 60, 80 e 120: nenhuma linha passa de L-1 (observação longa quebra); com e sem atendimento ("registrado nesta sessão" / "nenhum dado registrado"); campo vazio = "—"; as 3 opções do submenu; a mensagem da última escolha; telemetria: chamado, técnico, observação e dispositivo são campos de identidade (saem mascarados)' {
    $at = New-Atendimento -Chamado 'INC-1' -Tecnico 'Ana' -Observacao ('palavra ' * 40) -AgoraUtc $Script:AgoraAnaliseT
    $tela = { param($Atd, [int]$Lg = 80, [string]$Msg = '') $lin = New-Object System.Collections.ArrayList; Add-LinhasAtendimento -Destino $lin -Atendimento $Atd -Historico $null -Largura $Lg -Mensagem $Msg; , $lin }
    $larg = @(foreach ($x in @($at, $null)) { foreach ($Lg in @(60, 80, 120)) { $nl = Get-LargasT (& $tela $x $Lg 'Opção inválida: ''9''. Digite 0 a 2.') $Lg; if ($nl) { '{0}@{1}: {2}' -f [bool]$x, $Lg, $nl } } })
    $com = @(Get-LinhasTextoT (& $tela (New-Atendimento -Chamado 'INC-1' -Tecnico 'Ana' -AgoraUtc $Script:AgoraAnaliseT) 80 'Opção inválida: ''9''. Digite 0 a 2.')); $sem = @(Get-LinhasTextoT (& $tela $null))
    $camposId = @($Script:CamposIdentidadeTelemetria)
    Test-TudoT ([ordered]@{ larguras = ($larg.Count -eq 0)
        com = ($com[0] -cmatch '^ --- ATENDIMENTO ---\s+registrado nesta sessão$') -and ($com -ccontains ' Chamado     INC-1') -and ($com -ccontains ' Técnico     Ana') -and ($com -ccontains ' Observação  —')
        sem = ($sem[0] -cmatch '^ --- ATENDIMENTO ---\s+nenhum dado registrado$') -and ($sem -ccontains ' Chamado     —')
        opcoes = ((@($com | Where-Object { $_ -cmatch '^ \[ \d\] ' }) -join '|') -ceq ' [ 1] Registrar ou alterar chamado, técnico e observação| [ 2] Ler o histórico de novo| [ 0] Voltar ao menu')
        mensagem = ($com[$com.Count - 1] -ceq " Opção inválida: '9'. Digite 0 a 2.") -and ($sem -notmatch 'Opção inválida')
        telemetria = (@(@('Chamado', 'Tecnico', 'Observacao', 'Dispositivo') | Where-Object { $camposId -cnotcontains $_ }).Count -eq 0) }) ($larg -join ' | ') }
}

# =============================================================================
#  H — HISTÓRICO DA MÁQUINA
# =============================================================================
if (Test-Grupo 'H') {
Write-Host ''; Write-Host '=== H — HISTÓRICO: RELATÓRIO, LOG, MODELO, PASTA FICTÍCIA, TELA E SUBMENU ===' -ForegroundColor Cyan

Test-Caso -Id 'H1' -Tipo Positivo 'Conversões do histórico: data ISO com fuso e carimbo do log = "aaaa-mm-dd hh:mm" (outro formato = ""); relatório JSON = sessão com versão, resultado, código, tarefas, chamado, técnico e saúde (sem RunId = nulo; código ausente = nulo); log = resultado e código do relatório final, ou "sem relatório final" (nome fora do padrão = nulo; RunId em maiúsculas)' {
    $rel = [pscustomobject]@{ RunId = 'aaa111'; Inicio = '2026-12-01T10:00:00-03:00'; Versao = '8.0.0'; Status = 'SUCESSO'; ExitCode = 0; Tarefas = @('Limpeza', '', 'Rede'); Atendimento = [pscustomobject]@{ Chamado = 'INC-9'; Tecnico = 'Ana' }; Saude = [pscustomobject]@{ Indice = 85 } }
    $x = ConvertFrom-RelatorioHistorico -Relatorio $rel -Arquivo 'Manutencao_Windows_AAA111.json'
    $y = ConvertFrom-RelatorioHistorico -Relatorio ([pscustomobject]@{ RunId = 'B1'; Inicio = 'x'; Versao = '7.3.7'; Status = 'FALHA'; ExitCode = $null; Saude = [pscustomobject]@{ Indice = $null } })
    $fim = @('2026-11-30 09:10:00 [INFO] ...', ' Resultado ..........: [AVISO] SUCESSO COM AVISOS ', ' Código de saída ....: 0')
    $lg = ConvertFrom-LogHistorico -Nome 'Manutencao_Windows_2026-11-30_090000_fff666.log' -Linhas $fim
    $ab = ConvertFrom-LogHistorico -Nome 'Manutencao_Windows_2026-11-29_090000_ABC777.log' -Linhas @('2026-11-29 09:00:01 [INFO] início')
    Test-TudoT ([ordered]@{ datas = ((ConvertTo-DataHistorico '2026-12-08T14:20:31-03:00') -ceq '2026-12-08 14:20') -and ((ConvertTo-DataHistorico '2026-12-08_142031') -ceq '2026-12-08 14:20') -and
                                   ((ConvertTo-DataHistorico '08/12/2026 14:20') -ceq '') -and ((ConvertTo-DataHistorico '') -ceq '')
        relatorio = ('{0}|{1}|{2}|{3}|{4}|{5}|{6}|{7}|{8}|{9}' -f $x.Quando, $x.RunId, $x.Versao, $x.Status, $x.CodigoSaida, $x.Tarefas, $x.Chamado, $x.Tecnico, $x.Saude, $x.Fonte) -ceq '2026-12-01 10:00|aaa111|8.0.0|SUCESSO|0|Limpeza, Rede|INC-9|Ana|85/100|relatório'
        relatorioMinimo = ($null -eq $y.CodigoSaida) -and ($y.Saude -ceq '') -and ($y.Chamado -ceq '') -and ($y.Tarefas -ceq '') -and ($y.Quando -ceq '')
        semRunId = ($null -eq (ConvertFrom-RelatorioHistorico -Relatorio ([pscustomobject]@{ Status = 'x' }))) -and ($null -eq (ConvertFrom-RelatorioHistorico -Relatorio $null))
        log = ('{0}|{1}|{2}|{3}|{4}' -f $lg.Quando, $lg.RunId, $lg.Status, $lg.CodigoSaida, $lg.Fonte) -ceq '2026-11-30 09:00|FFF666|SUCESSO COM AVISOS|0|log'
        logAberto = ($ab.Status -ceq 'sem relatório final (interrompida ou aberta)') -and ($null -eq $ab.CodigoSaida)
        nomeForaDoPadrao = ($null -eq (ConvertFrom-LogHistorico -Nome 'Manutencao_Windows_x.log')) -and ($null -eq (ConvertFrom-LogHistorico -Nome 'Outro_2026-11-30_090000_ABC.log')) }) }

Test-Caso -Id 'H2' -Tipo Positivo 'Get-ModeloHistorico: relatório e log da MESMA sessão contam uma vez — vale o relatório, em qualquer ordem e sem diferença de maiúsculas no RunId; mais recente primeiro; Total conta todas e Itens até -Maximo; erros vazios descartados' {
    $e = { param([string]$Q, [string]$R, [string]$F) [pscustomobject]@{ Quando = $Q; RunId = $R; Fonte = $F; Status = $F } }
    $ent = @((& $e '2026-11-30 09:00' 'abc1' 'log'), (& $e '2026-11-30 09:00' 'ABC1' 'relatório'), (& $e '2026-12-01 10:00' 'D2' 'relatório'), (& $e '2026-11-29 08:00' 'E3' 'log'), (& $e '2026-11-28 08:00' 'F4' 'log'))
    $m1 = Get-ModeloHistorico -Entradas $ent -Maximo 2 -Pasta 'P' -Erros @('', 'x.json: inválido')
    $m2 = Get-ModeloHistorico -Entradas @($ent[1], $ent[0])
    Test-TudoT ([ordered]@{ umaVez = ($m1.Total -eq 4) -and ((@($m2.Itens | ForEach-Object { $_.Fonte }) -join ',') -ceq 'relatório')
        ordem = ((@($m1.Itens | ForEach-Object { '{0}:{1}' -f $_.RunId, $_.Fonte }) -join ',') -ceq 'D2:relatório,ABC1:relatório')
        erros = ((@($m1.Erros) -join '|') -ceq 'x.json: inválido') -and ($m1.Lido -eq $true) -and ($m1.Pasta -ceq 'P') }) }

Test-Caso -Id 'H3' -Tipo Positivo 'Read-HistoricoMaquina (original) numa pasta de logs FICTÍCIA da sandbox: relatório deste computador e sem o campo Computador entram; de OUTRO computador, da sessão atual, nome fora do padrão e subpasta ficam fora; JSON inválido e maior que JsonMaxBytes viram erro (não lidos); log com relatório não repete a sessão; log sem relatório final = "interrompida ou aberta"; tetos de arquivos lidos; pasta ausente = "não verificado"' {
    Reset-CenarioT; Use-Original 'Read-HistoricoMaquina'
    $dir = New-PastaSandboxT 'hist'; $agora = Get-Date
    $grava = { param([string]$Nome, [string]$Texto, [double]$HorasAtras) $p = Join-Path $dir $Nome; [IO.File]::WriteAllText($p, $Texto); [IO.File]::SetLastWriteTime($p, $agora.AddHours(-$HorasAtras)) }
    $js = { param([string]$Run, [string]$Comp, [string]$Ini, [string]$St, $Cod) $o = [ordered]@{ RunId = $Run }; if ($Comp) { $o.Computador = $Comp }
        $o.Inicio = $Ini; $o.Versao = '8.0.0'; $o.Status = $St; $o.ExitCode = $Cod; $o.Tarefas = @('Limpeza'); $o.Atendimento = [ordered]@{ Chamado = 'INC-9'; Tecnico = 'Ana' }; $o.Saude = [ordered]@{ Indice = 85 }; ([pscustomobject]$o | ConvertTo-Json -Depth 4) }
    & $grava 'Manutencao_Windows_AAA111.json' (& $js 'AAA111' 'PC-TESTE' '2026-12-01T10:00:00-03:00' 'SUCESSO' 0) 1
    & $grava 'Manutencao_Windows_A1B2C3.json' (& $js 'A1B2C3' '' '2026-11-28T08:00:00-03:00' 'FALHA' 2) 2
    & $grava 'Manutencao_Windows_BBB222.json' (& $js 'BBB222' 'OUTRO-PC' '2026-12-02T08:00:00-03:00' 'SUCESSO' 0) 3
    & $grava 'Manutencao_Windows_CCC333.json' (& $js 'CCC333' 'PC-TESTE' '2026-12-08T12:00:00-03:00' 'SUCESSO' 0) 4
    & $grava 'Manutencao_Windows_DDD444.json' '{ isto não é JSON' 5
    & $grava 'Manutencao_Windows_EEE555.json' ((& $js 'EEE555' 'PC-TESTE' '2026-11-01T08:00:00-03:00' 'SUCESSO' 0) + (' ' * 5000)) 6
    & $grava 'Manutencao_Windows_ZZZ.json' (& $js 'ZZZ' 'PC-TESTE' '2026-11-02T08:00:00-03:00' 'SUCESSO' 0) 7
    & $grava 'Manutencao_Windows_2026-12-01_100000_AAA111.log' 'x' 3
    & $grava 'Manutencao_Windows_2026-11-30_090000_FFF666.log' ("início`r`n Resultado ..........: [AVISO] SUCESSO COM AVISOS`r`n Código de saída ....: 0`r`n") 1
    & $grava 'Manutencao_Windows_2026-11-29_090000_ABC777.log' "início`r`n" 2
    & $grava 'Manutencao_Windows_2026-12-08_120000_CCC333.log' 'atual' 10
    & $grava 'outro.json' '{}' 1; & $grava 'Manutencao_Windows_notas.txt' 'x' 1
    $sub = Join-Path $dir 'antigos'; Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $sub -Force | Out-Null; [IO.File]::WriteAllText((Join-Path $sub 'Manutencao_Windows_999999.json'), (& $js '999999' 'PC-TESTE' '2026-10-01T08:00:00-03:00' 'SUCESSO' 0))
    $lim = $Script:LimitesAtendimentoOrigT
    $Script:LimitesAtendimento = [pscustomobject]@{ Chamado = $lim.Chamado; Tecnico = $lim.Tecnico; Observacao = $lim.Observacao; Historico = $lim.Historico; ArquivosLidos = $lim.ArquivosLidos; JsonMaxBytes = 4096 }
    try { $m = Read-HistoricoMaquina -Pasta $dir -RunIdAtual 'ccc333' -Computador 'pc-teste'
          $Script:LimitesAtendimento = [pscustomobject]@{ Chamado = $lim.Chamado; Tecnico = $lim.Tecnico; Observacao = $lim.Observacao; Historico = $lim.Historico; ArquivosLidos = 1; JsonMaxBytes = 4096 }
          $um = Read-HistoricoMaquina -Pasta $dir -RunIdAtual 'CCC333' -Computador 'PC-TESTE' }
    finally { $Script:LimitesAtendimento = $Script:LimitesAtendimentoOrigT }
    $ausente = Read-HistoricoMaquina -Pasta (Join-Path $dir 'nao-existe') -RunIdAtual 'CCC333'; $vazia = Read-HistoricoMaquina -Pasta ''
    $sessoes = (@($m.Itens | ForEach-Object { '{0}:{1}:{2}:{3}' -f $_.RunId, $_.Fonte, $_.Status, $_.CodigoSaida }) -join ',')
    $erros = @($m.Erros)
    Test-TudoT ([ordered]@{ lido = ($m.Lido -eq $true) -and ($m.Pasta -ceq $dir) -and ($m.Total -eq 4)
        sessoes = ($sessoes -ceq 'AAA111:relatório:SUCESSO:0,FFF666:log:SUCESSO COM AVISOS:0,ABC777:log:sem relatório final (interrompida ou aberta):,A1B2C3:relatório:FALHA:2')
        relatorio = ('{0}|{1}|{2}|{3}' -f $m.Itens[0].Chamado, $m.Itens[0].Tecnico, $m.Itens[0].Saude, $m.Itens[0].Tarefas) -ceq 'INC-9|Ana|85/100|Limpeza'
        erros = ($erros.Count -eq 2) -and ($erros[0] -cmatch '^Manutencao_Windows_DDD444\.json: ') -and ($erros[1] -cmatch '^Manutencao_Windows_EEE555\.json: maior que .+ \(não lido\)$')
        tetoArquivos = ((@($um.Itens | ForEach-Object { '{0}:{1}' -f $_.RunId, $_.Fonte }) -join ',') -ceq 'AAA111:relatório,FFF666:log')
        ausente = ($ausente.Lido -eq $false) -and ((@($ausente.Erros) -join '|') -ceq 'pasta de logs indisponível') -and ($ausente.Total -eq 0) -and ($vazia.Lido -eq $false) }) ($sessoes + ' | ' + ($erros -join ' | ')) }

Test-Caso -Id 'H4' -Tipo Positivo 'Tela do histórico (Add-LinhasHistoricoAtendimento) em 60, 80 e 120: nenhuma linha passa de L-1, nem com uma pasta longa; código 0 = [OK]; código 0 com "avisos", "parcial" ou "pendente" = [AVISO] (nunca verde); código diferente de 0 = [AVISO]; sem código = [SEM DADO]; "e mais N"; arquivos não lidos; leitura que falhou = "não verificado" (nunca "sem histórico"); sem histórico lido; pasta vazia' {
    $e = { param([string]$St, $Cod, [string]$Q = '2026-12-01 10:00') [pscustomobject]@{ Quando = $Q; RunId = 'A'; Versao = '8.0.0'; Status = $St; CodigoSaida = $Cod; Tarefas = 'Limpeza, Rede'; Chamado = 'INC-9'; Tecnico = 'Ana'; Saude = '85/100'; Fonte = 'relatório'; Arquivo = 'a' } }
    $hist = [pscustomobject]@{ Lido = $true; Pasta = 'C:\Logs\Manutencao\Unidade-Centro\Equipamentos-Estacoes-de-Trabalho-Administrativas\2026'; Total = 7
        Itens = @((& $e 'SUCESSO' 0), (& $e 'SUCESSO COM AVISOS' 0), (& $e 'PARCIAL' 0), (& $e 'pendente de reinício' 0), (& $e 'FALHA' 2), (& $e 'sem relatório final (interrompida ou aberta)' $null)); Erros = @('X.json: inválido') }
    $tela = { param($Hs, [int]$Lg = 120) $lin = New-Object System.Collections.ArrayList; Add-LinhasHistoricoAtendimento -Destino $lin -Historico $Hs -Largura $Lg; , $lin }
    $larg = @(foreach ($Lg in @(60, 80, 120)) { $nl = Get-LargasT (& $tela $hist $Lg) $Lg; if ($nl) { '@{0}: {1}' -f $Lg, $nl } })
    $tx = @(Get-LinhasTextoT (& $tela $hist))
    $marcas = @($tx | ForEach-Object { if ($_ -cmatch '^ 2026-12-01 10:00\s+(\[[^\]]+\])') { $Matches[1] } })
    $cor = Get-TextoCorridoT (& $tela $hist)
    Test-TudoT ([ordered]@{ larguras = ($larg.Count -eq 0); niveis = (($marcas -join ',') -ceq '[OK],[AVISO],[AVISO],[AVISO],[AVISO],[SEM DADO]')
        detalhes = ($cor -match '\[OK\] SUCESSO · código 0 · v8\.0\.0 · chamado INC-9 · técnico Ana · saúde 85/100') -and ($cor -match 'tarefas: Limpeza, Rede') -and ($cor -match 'e mais 1 sessão\(ões\) mais antiga\(s\) na pasta de logs') -and
                    ($cor -match '1 arquivo\(s\) não lido\(s\): X\.json: inválido') -and ($cor -match 'Lido de: C:\\Logs\\Manutencao')
        titulo = ($tx[0] -cmatch '^ --- HISTÓRICO DESTA MÁQUINA ---\s+7 sessão\(ões\) anterior\(es\)$')
        naoVerificado = ((Get-TextoCorridoT (& $tela (Get-ModeloHistorico -Lido $false -Erros @('pasta de logs indisponível')))) -match '\[SEM DADO\] histórico não verificado — pasta de logs indisponível') -and
                        ((Get-TextoCorridoT (& $tela (Get-ModeloHistorico -Lido $false))) -match 'histórico não verificado — pasta de logs indisponível')
        semLeitura = ((Get-TextoCorridoT (& $tela $null)) -match 'histórico não lido nesta tela')
        vazio = ((Get-TextoCorridoT (& $tela (Get-ModeloHistorico -Entradas @() -Pasta 'C:\L'))) -match 'nenhuma sessão anterior na pasta de logs desta máquina') }) ($larg -join ' | ') }

Test-Caso -Id 'H5' -Tipo Positivo 'Submenu da opção 19 (Show-MenuAtendimento) com a entrada SIMULADA: lê o histórico ao entrar e no item 2 (pasta de logs, RunId e computador da sessão); 1 = Read-DadosAtendimento; opção inválida = mensagem na tela seguinte (até 12 caracteres e "..."); 0, ENTER e EOF voltam; histórico que lança = "não verificado" na tela (entrada) ou a mensagem (item 2); log só INFO' {
    $prep = { param([object[]]$Entradas, [int]$LancaNa = 0) Reset-CenarioT; $Script:Estado.PastaLogEfetiva = 'C:\Logs\Ficticia'; $Script:Estado.RunId = 'ABCDEF01'
        $Script:HistArgsT = New-Object System.Collections.ArrayList; $Script:LancaNaT = $LancaNa; $Script:SubmenuT = New-Object System.Collections.ArrayList; $Script:FilaT = New-FilaT $Entradas
        Set-Mock 'Read-HistoricoMaquina' { param([string]$Pasta, [string]$RunIdAtual = '', [string]$Computador = '') [void]$Script:HistArgsT.Add(('{0}|{1}|{2}' -f $Pasta, $RunIdAtual, $Computador))
            if ($Script:HistArgsT.Count -eq $Script:LancaNaT) { throw 'leitura simulada' }; Get-ModeloHistorico -Entradas @() -Pasta $Pasta }
        Set-Mock 'Read-DadosAtendimento' { Add-Chamada 'Atendimento:Dados'; $null }
        Set-Mock 'Read-OpcaoSubmenu' { param($Linhas) [void]$Script:SubmenuT.Add((Get-TextoCorridoT $Linhas)); if ($Script:FilaT.Count) { $Script:FilaT.Dequeue() } else { $null } } }
    $argEsp = 'C:\Logs\Ficticia|ABCDEF01|' + $env:COMPUTERNAME
    & $prep @('9', '2', '1', 'opcaomuitolonga123', '0'); Show-MenuAtendimento
    $ok = [ordered]@{ historico = ($Script:HistArgsT.Count -eq 2) -and (@($Script:HistArgsT | Where-Object { $_ -ceq $argEsp }).Count -eq 2)
        dados = ((Get-Chamadas 'Atendimento:Dados') -eq 1); telas = ($Script:SubmenuT.Count -eq 5)
        invalida = ($Script:SubmenuT[1] -match "Opção inválida: '9'\. Digite 0 a 2\.") -and ($Script:SubmenuT[2] -notmatch 'Opção inválida') -and ($Script:SubmenuT[4] -match "Opção inválida: 'opcaomuitolo\.\.\.'\. Digite 0 a 2\.")
        logEntrada = (@($Script:Log | Where-Object { $_ -ceq '[INFO] Atendimento: histórico lido (0 sessão(ões) anterior(es)).' }).Count -eq 1) -and (((Get-NiveisLogT) -join ',') -ceq 'INFO') }
    & $prep @(); Show-MenuAtendimento; $ok['eof'] = ($Script:SubmenuT.Count -eq 1) -and ($Script:HistArgsT.Count -eq 1)
    & $prep @(''); Show-MenuAtendimento; $ok['enter'] = ($Script:SubmenuT.Count -eq 1)
    & $prep @('0') 1; Show-MenuAtendimento
    $ok['lancaEntrada'] = ($Script:SubmenuT[0] -match '\[SEM DADO\] histórico não verificado — leitura simulada') -and (@($Script:Log | Where-Object { $_ -ceq '[INFO] Atendimento: histórico NÃO lido (0 sessão(ões) anterior(es)).' }).Count -eq 1)
    & $prep @('2', '0') 2; Show-MenuAtendimento
    $ok['lancaItem2'] = ($Script:SubmenuT.Count -eq 2) -and ($Script:SubmenuT[1] -match 'O histórico não pôde ser lido: leitura simulada')
    Test-TudoT $ok }
}

# =============================================================================
#  S — ESTRUTURA, PUREZA E GUARDAS
# =============================================================================
if (Test-Grupo 'S') {
Write-Host ''; Write-Host '=== S — ESTRUTURA DAS PARTES 29 E 29b, PUREZA, GUARDAS E O DUBLÊ INERTE ===' -ForegroundColor Cyan
# [parte, nº de funções, atribuições permitidas no nível superior, funções que podem usar Write-Host]
$Script:PartesAtendT = @(@('29-Programas-Inicializacao.ps1', 18, @('$Script:LimitesProgramas', '$Script:RegrasInicializacao'), @()),
    @('29b-Atendimento.ps1', 13, @('$Script:LimitesAtendimento'), @('Read-DadosAtendimento')))

Test-Caso -Id 'S1' -Tipo Contrato 'Estrutura das partes 29 e 29b: até 600 linhas, UTF-8 com BOM e CRLF, o cabeçalho do projeto ("# 8.0.0 — ..."), "Só definições"; no nível superior só funções e as tabelas declaradas; toda função com a ajuda marcada (PURA, EFEITO, TELA, INTERATIVO, LEITURA DO ESTADO); Write-Log só INFO; Write-Host só na pergunta do atendimento (Read-DadosAtendimento)' {
    $r = [ordered]@{}; $funcs = @{}; $writeLog = New-Object System.Collections.ArrayList; $wh = New-Object System.Collections.ArrayList
    $mc = Get-ModuloCodigo -Caminho $ScriptPath; $regioes = [ordered]@{}
    if ($mc.Empacotado) {
        . (Join-Path $raiz 'Tools\New-BundleModulo.ps1') -SomenteFuncoes
        $bPsm = [IO.File]::ReadAllBytes($mc.ModuloRaiz); $tPsm = [Text.Encoding]::UTF8.GetString($bPsm, 3, $bPsm.Length - 3)
        foreach ($g in @(Get-RegioesBundle -Texto (Get-TextoNormalizado $tPsm))) { $regioes[$g.Nome] = "$($g.Texto)" }
    }
    foreach ($arq in $Script:PartesAtendT) {
        if ($mc.Empacotado) {
            if (-not $regioes.Contains($arq[0])) { $r[$arq[0]] = $false; continue }
            $pArq = $null; $b = $bPsm; $txt = $regioes[$arq[0]] + "`r`n"; $txtQ = $tPsm
        } else {
            $pArq = Join-Path $Script:PrivT $arq[0]
            if (-not [IO.File]::Exists($pArq)) { $r[$arq[0]] = $false; continue }
            $b = [IO.File]::ReadAllBytes($pArq); $txt = [Text.Encoding]::UTF8.GetString($b, 3, $b.Length - 3); $txtQ = $txt
        }
        $linhas = @($txt -split "`r`n"); $tk = $null; $er = $null
        $ast = if ($pArq) { [System.Management.Automation.Language.Parser]::ParseFile($pArq, [ref]$tk, [ref]$er) } else { [System.Management.Automation.Language.Parser]::ParseInput($txt, [ref]$tk, [ref]$er) }
        $outros = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] -and
            -not ($_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and @($arq[2]) -contains $_.Left.Extent.Text) })
        $fs = @($ast.FindAll({ param($nd) $nd -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))
        foreach ($f in $fs) { $funcs[$f.Name] = $f }
        $semAjuda = @($fs | Where-Object { $c = if ($_.Body.Extent.Text -match '<#([\s\S]*?)#>') { $Matches[1] } else { '' }; $c -cnotmatch '^\s*(PURA|EFEITO|TELA|INTERATIVO|LEITURA DO ESTADO) \(' } | ForEach-Object { $_.Name })
        foreach ($c in $ast.FindAll({ param($nd) $nd -is [System.Management.Automation.Language.CommandAst] -and $nd.GetCommandName() -in @('Write-Log', 'Write-Host') }, $true)) {
            $dono = $c.Parent; while ($dono -and $dono -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $dono = $dono.Parent }
            if ($c.GetCommandName() -eq 'Write-Host') { if (-not $dono -or @($arq[3]) -notcontains $dono.Name) { [void]$wh.Add("$($arq[0]): $($c.Extent.Text)") }; continue }
            $pos = @($c.CommandElements | Select-Object -Skip 1 | Where-Object { $_ -isnot [System.Management.Automation.Language.CommandParameterAst] })
            if ($pos.Count -lt 2 -or $pos[1] -isnot [System.Management.Automation.Language.StringConstantExpressionAst] -or $pos[1].Value -cne 'INFO') { [void]$writeLog.Add($c.Extent.Text) } }
        $r[$arq[0]] = ($b.Length -gt 3) -and ($b[0] -eq 0xEF) -and ($b[1] -eq 0xBB) -and ($b[2] -eq 0xBF) -and (-not ($txtQ -replace "`r`n", '').Contains("`n")) -and ($linhas.Count -le 601) -and
                      ($linhas[0] -ceq '# Manutenção Windows Unificada — módulo ManutencaoWindows') -and ($linhas[1] -ceq ('# ' + [IO.Path]::GetFileNameWithoutExtension($arq[0]))) -and ($linhas[2] -like '# 8.0.0 — *') -and
                      $txt.Contains('Só definições') -and ($er.Count -eq 0) -and ($outros.Count -eq 0) -and ($semAjuda.Count -eq 0) -and ($fs.Count -eq $arq[1])
        if (-not $r[$arq[0]]) { Write-Host ('      {0}: {1} linhas, {2} funções, sem ajuda: {3}, nível superior: {4}' -f $arq[0], $linhas.Count, $fs.Count, ($semAjuda -join ','), $outros.Count) -ForegroundColor Yellow }
    }
    $r['writeLogInfo'] = ($writeLog.Count -eq 0); $r['writeHostSoNaPergunta'] = ($wh.Count -eq 0)
    $Script:FuncsAtendT = $funcs
    Test-TudoT $r ((@($writeLog) + @($wh) | Select-Object -First 3) -join ' | ') }

Test-Caso -Id 'S2' -Tipo Contrato 'Pureza: as funções declaradas "pura:" das partes 29 e 29b estão em $Script:FuncoesPurasTela e passam por Get-ImpurezasFuncao (sem Windows, $Host nem estado global); o HTML passa com o escape (ConvertTo-TextoHtml) e fica FORA da lista, como as leituras, o gravador do CSV, a orquestração, as telas e a pergunta do atendimento' {
    $funcs = $Script:FuncsAtendT
    if (-not $funcs) { $funcs = @{}; foreach ($c in @(Get-Command -CommandType Function)) { $funcs[$c.Name] = $c.ScriptBlock.Ast } }
    $nd = $Script:FuncoesNovasPorVersao[$Script:Rel800]
    $nasPartes = @($funcs.Keys | Where-Object { $nd -and $nd.Contains($_) })
    $puras = @($nasPartes | Where-Object { "$($nd[$_])" -cmatch '^pura:' }); $outras = @($nasPartes | Where-Object { "$($nd[$_])" -cnotmatch '^pura:' })
    $permitidos = @($Script:FuncoesPurasTela) + @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'Group-Object', 'New-Object', 'Format-Bytes')
    $impuras = @(foreach ($n in $puras) { $x = @(Get-ImpurezasFuncao -Funcao $funcs[$n] -Permitidos $permitidos); if ($x.Count) { '{0}: {1}' -f $n, ($x -join '; ') } })
    $html = @($outras | Where-Object { $_ -match 'Html' })
    $impHtml = @(foreach ($n in $html) { $x = @(Get-ImpurezasFuncao -Funcao $funcs[$n] -Permitidos ($permitidos + @('ConvertTo-TextoHtml'))); if ($x.Count) { '{0}: {1}' -f $n, ($x -join '; ') } })
    Test-TudoT ([ordered]@{ declaradas = ($nasPartes.Count -eq 31); puras = ($puras.Count -ge 15) -and ($impuras.Count -eq 0) -and (@($puras | Where-Object { $Script:FuncoesPurasTela -notcontains $_ }).Count -eq 0)
        foraDaLista = (@($outras | Where-Object { $Script:FuncoesPurasTela -contains $_ }).Count -eq 0); html = ((@($html) -join ',') -ceq 'ConvertTo-SecaoHtmlProgramas') -and ($impHtml.Count -eq 0) }) ('{0} nas partes, {1} puras | {2}' -f $nasPartes.Count, $puras.Count, ((@($impuras) + @($impHtml) | Select-Object -First 3) -join ' | ')) }

Test-Caso -Id 'S3' -Tipo Contrato -EsperaViolacao 'Guardas do Harness: Read-ProgramasInstalados, Read-ItensInicializacao, Read-HistoricoMaquina e Save-CsvAnalista NÃO simulados lançam e registram violação (nada do Registro nem da pasta de logs real é lido ou gravado por engano); estão na lista de guarda' {
    Reset-CenarioT
    $n = 0
    foreach ($b in @({ Read-ProgramasInstalados }, { Read-ItensInicializacao }, { Read-HistoricoMaquina -Pasta 'C:\' }, { Save-CsvAnalista -Arquivo 'C:\x.csv' -Linhas @('x') })) { try { $null = & $b } catch { $n++ } }
    $fora = @(@('Read-ProgramasInstalados', 'Read-ItensInicializacao', 'Read-HistoricoMaquina', 'Save-CsvAnalista') | Where-Object { $Script:FuncoesComEfeito -notcontains $_ })
    ($n -eq 4) -and ($fora.Count -eq 0) }

Test-Caso -Id 'S4' -Tipo Contrato 'Dublê padrão do Harness para Start-ProgramasInicializacao: INERTE (não lê nada, devolve $null, registra "Programas:Inicializacao", não toca $Script:Estado.Programas e NÃO grava CSV na pasta de logs) — as suítes que despacham a opção 18 seguem sem leitura real; o original fica disponível por Use-Original' {
    Reset-CenarioT; $dir = New-LogPastaT; $Script:Estado.Programas = 'SENTINELA'
    $r = Start-ProgramasInicializacao
    $okEstado = ($Script:Estado.Programas -ceq 'SENTINELA'); $Script:Estado.Programas = $null
    Test-TudoT ([ordered]@{ nulo = ($null -eq $r); chamada = ((Get-Chamadas 'Programas:Inicializacao') -eq 1); estado = $okEstado
        semCsv = ((@(Get-ArquivosPastaT $dir) -join ',') -ceq (Split-Path -Leaf $Script:Estado.LogFile)); original = [bool]$Script:H.Originais['real:Start-ProgramasInicializacao'] }) }
}

Reset-TodosMocks
$Script:LimitesAtendimento = $Script:LimitesAtendimentoOrigT
$codigoSaida800b = Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp   # a sandbox da suíte não fica no TEMP de quem roda os testes
exit $codigoSaida800b
