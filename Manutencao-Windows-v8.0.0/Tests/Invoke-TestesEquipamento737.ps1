#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.3.7 — DIAGNÓSTICOS SÓ DE LEITURA da opção 7 (Privado\27-Equipamento-Leituras, 27b-Equipamento-Decisoes e
    27c-Equipamento-Tela-Relatorio): decisões puras com fixturas FICTÍCIAS em todos os limites, leituras com dublês (Registro,
    dsregcmd, blocos com CIM, Storage e COM simulados; execução sequencial e paralela), a orquestração (log só INFO, nenhum
    módulo registrado), a tela, o relatório (snapshot, JSON e HTML) e a telemetria (campos mascarados). Portátil: nada lê o
    Windows de verdade — só pastas da sandbox (estimativa de espaço).

.DESCRIPTION
    Grupos (suíte própria, Equipamento737, ao lado de Revisao737):
      D  decisões puras (27b): datas e estado das fontes, Windows, ficha, discos, dispositivos, rede e contas, Entra ID e
         Intune, Windows Update (política e histórico), espaço do sistema, resumo e o modelo (completo e sem leitura nenhuma);
      L  leituras com dublês (27): Registro (chaves, falhas, ausentes), dsregcmd, execução dos blocos (sequencial e
         paralela), o despachante autônomo com o bloco de ESPAÇO REAL numa árvore da sandbox (links não seguidos), os
         blocos de ficha, discos, dispositivos e Windows Update rodando com CIM, Storage e COM simulados, o contrato
         estático dos blocos e as pastas da estimativa;
      O  orquestração, tela e opção 7: Start-DiagnosticoEquipamento (leituras simuladas, falhas, sem Wi-Fi, UEFI e
         administrador; log só INFO, também pelo Write-Log REAL), o bloco da tela nas larguras (<= L-1), a opção 7 do menu
         Técnico (ordem do despacho) e os detalhes da opção 7;
      R  relatório e privacidade: seção do snapshot/JSON (sem IP, gateway nem DNS), esquema 6, HTML (escapado; "não
         verificado" nunca vira "sem problemas") e telemetria (série, MAC, SSID, locatário, DeviceId, UPN, WSUS, domínio e
         contas mascarados; textos dos achados e do log genéricos);
      S  estrutura, pureza e guardas do Harness;
      V  revisão 7.3.7 antes do gate final: a REPRODUÇÃO de cada achado (P1–P9 e a matrícula engolida) — cada caso falha
         na árvore anterior à correção e passa nesta; roda sozinho (-Grupos V), com as fixturas comuns.
    Tipos: Reproducao, Positivo, Regressao, Contrato. Exige %TEMP% sem nomes curtos 8.3 ("~1") para as junções da sandbox.

.EXAMPLE
    .\Invoke-TestesEquipamento737.ps1
    .\Invoke-TestesEquipamento737.ps1 -Grupos D -Detalhado
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('D', 'L', 'O', 'R', 'S', 'V'),
    [switch]$Detalhado
)

$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
# 8.0.0 — as declarações das versões posteriores (Get-EstruturaPosterior, Get-FuncoesNovasPosteriores), usadas nos casos
# marcados "8.0.0+"; contra uma árvore anterior elas não acrescentam nada
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
$Script:H.Suite = 'Equipamento737'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('D', 'L', 'O', 'R', 'S', 'V') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw737equip'
# revisão 7.3.7: um erro que interrompe a suíte também apaga a sandbox (como no Regressao.Tests.ps1)
trap { Remove-SandboxTmp; break }
. (Join-Path $raizTestes 'TelaObjetos.ps1')
Write-Host ("Script: {0} | importação: {1} ({2} definições) | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $plano.Definicoes, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false; $Modo = 'Interativo'
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $RelatorioHtml = $false; $LogPath = $null; $ConfigPath = $null
$Script:WriteLogRealT = ${function:Write-Log}   # o Write-Log REAL (O2: Stats e $Script:Mensagens, o que vai para o JSON e a telemetria)
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
$raiz = Split-Path -Parent $ScriptPath
$Script:PrivT = Join-Path $raiz 'Modulo\ManutencaoWindows\Privado'
$Script:SegurancaInicialT = $Script:Estado.Seguranca

# ---------------------------------------------------------------------------
# Infraestrutura (fixturas FICTÍCIAS; identificadores "SECRETOS" para a verificação de privacidade)
# ---------------------------------------------------------------------------
$Script:AgoraT = [datetime]::SpecifyKind([datetime]'2026-12-07T12:00:00', 'Utc')
$Script:SerieT = 'SERIE-SECRETA-5CD1234XYZ'; $Script:MacT = 'A4-C3-F0-11-22-33'; $Script:SsidT = 'RedeSecreta-XYZ'; $Script:NomePlacaT = 'Placa-do-Fulano'
$Script:TenantNomeT = 'LocatarioSecreto'; $Script:TenantIdT = '0f1e2d3c-4b5a-6978-8796-a5b4c3d2e1f0'; $Script:DeviceIdT = '9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d'
$Script:UpnT = 'fulano.secreto@empresasecreta.com.br'; $Script:WsusT = 'http://wsus-secreto.empresasecreta.local:8530'; $Script:DominioT = 'empresasecreta.local'
$Script:ContaSessaoT = 'EMPRESASECRETA\fulano.secreto'; $Script:ContaExecT = 'PC-SECRETO\suporte.secreto'
# o que NUNCA sai do computador (telemetria) nem vai para os textos dos achados e do log
$Script:SegredosT = @($Script:SerieT, $Script:MacT, 'a4:c3:f0:11:22:33', $Script:SsidT, $Script:TenantNomeT, $Script:TenantIdT, $Script:DeviceIdT, $Script:UpnT, 'wsus-secreto',
                      $Script:DominioT, 'fulano.secreto', 'suporte.secreto', $Script:NomePlacaT, '10.1.1.20', '192.168.0.10', '7c:10:c9:aa:bb:cc')
$Script:BssidT = '7c:10:c9:aa:bb:cc'
$Script:NetshT = @('', 'Há 1 interface no sistema:', '', '    Nome                   : Wi-Fi', '    Descrição              : Intel(R) Wi-Fi 6 AX201 160MHz',
    '    GUID                   : 9d1c2b3a-4f5e-6d7c-8b9a-0a1b2c3d4e5f', '    Endereço físico        : a4:c3:f0:11:22:33', '    Tipo de interface      : Primary',
    '    Estado                 : conectado', ('    SSID                   : ' + $Script:SsidT), ('    BSSID                  : ' + $Script:BssidT),
    '    Tipo de rede           : Infraestrutura', '    Tipo de rádio          : 802.11ax', '    Autenticação           : WPA2-Personal', '    Codificação            : CCMP',
    '    Modo de conexão        : Conexão automática', '    Banda                  : 5 GHz', '    Canal                  : 149', '    Taxa de recepção (Mbps)  : 866,7',
    '    Taxa de transmissão (Mbps) : 866,7', '    Sinal                  : 78%', ('    Perfil                 : ' + $Script:SsidT), '', '    Status da rede hospedada  : Não disponível')
$Script:PurasEquipT = @('New-AchadoEquipamento', 'Get-PesoNivelEquipamento', 'ConvertTo-DataUtcEquipamento', 'Format-DataEquipamento', 'Get-DiasDesdeEquipamento',
    'ConvertTo-EstadoFonteEquipamento', 'Get-TextoEstadoFonteEquipamento', 'ConvertTo-WindowsEquipamento', 'ConvertTo-SerieEquipamento', 'ConvertTo-FichaEquipamento',
    'ConvertTo-DiscosEquipamento', 'Get-DescricaoCodigoDispositivo', 'ConvertTo-DispositivosEquipamento', 'ConvertFrom-SaidaDsregcmd', 'ConvertTo-IsoEquipamento',
    'ConvertTo-ContasEquipamento', 'ConvertTo-RedeEquipamento', 'ConvertTo-EntraEquipamento', 'ConvertTo-WindowsUpdateEquipamento', 'ConvertTo-EspacoEquipamento',
    'Get-ResumoEquipamento', 'Get-ModeloEquipamento', 'Get-TextoModoEquipamento', 'Get-TextoAreaEquipamento', 'Add-LinhasEquipamento', 'ConvertTo-EquipamentoRelatorio')

function Test-TudoT { param([System.Collections.IDictionary]$Partes, [string]$Diag = '')
    $ruins = @($Partes.Keys | Where-Object { -not $Partes[$_] })
    if ($ruins.Count) { Write-Host ('      falhou: {0}{1}' -f ($ruins -join ', '), $(if ($Diag) { ' | ' + $Diag } else { '' })) -ForegroundColor Yellow }
    return ($ruins.Count -eq 0) }
# texto de cada linha pelos SEGMENTOS (Get-TextosSegmentos, TelaObjetos.ps1), nunca -join de .T
function Get-LinhasTextoT { param($Linhas) @(@($Linhas) | ForEach-Object { (Get-TextosSegmentos $_) -join '' }) }
function Get-TextoCorridoT { param($Linhas) ((@(Get-LinhasTextoT $Linhas) -join ' ') -replace '\s+', ' ') }
function Get-LargasT { param($Linhas, [int]$L) @(@($Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($L - 1) }).Count }
function Get-AchT { param($Lista, [string]$Nivel = '', [string]$Padrao = '') @(@($Lista) | Where-Object { $_ -and (-not $Nivel -or "$($_.Nivel)" -ceq $Nivel) -and (-not $Padrao -or "$($_.Texto)" -cmatch $Padrao) }) }
function Test-AchT { param($Lista, [string]$Nivel = '', [string]$Padrao = '', [int]$N = 1) return (@(Get-AchT $Lista $Nivel $Padrao).Count -eq $N) }
function Get-TodosAchadosT { param($M) @(@($M.Windows.Achados) + @($M.Ficha.Achados) + @($M.Discos.Achados) + @($M.Dispositivos.Achados) + @($M.Rede.Achados) + @($M.Contas.Achados) +
                                     @($M.Entra.Achados) + @($M.WindowsUpdate.Achados) + @($M.Espaco.Achados) | Where-Object { $_ }) }
function Get-VazamentosT { param([string[]]$Textos, [string[]]$Proibidos = $Script:SegredosT)
    @(foreach ($t in @($Textos)) { foreach ($p in @($Proibidos)) { if ("$t".IndexOf($p, [StringComparison]::OrdinalIgnoreCase) -ge 0) { '{0} em "{1}"' -f $p, $t } } }) }

function Set-RespostasT { param([object[]]$R = @())
    $Script:FilaR = New-Object System.Collections.Queue; foreach ($x in @($R)) { $Script:FilaR.Enqueue($x) }
    $Script:LeiturasT = 0
    Set-Mock 'Read-Host' { param($Prompt) $Script:LeiturasT++; Add-Chamada ('Pergunta:{0}' -f $Prompt); if ($Script:LeiturasT -gt 40) { throw 'LACO: perguntas demais' }
        if ($Script:FilaR.Count) { return $Script:FilaR.Dequeue() }; return $null } }   # fila vazia = fim da entrada (EOF)

function Reset-CenarioE {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear()
    $Script:Config = Get-DefaultConfig
    $Script:Ambiente = [pscustomobject]@{ Administrador = $true; Computador = 'PC-TESTE'; Usuario = 'tecnico' }
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false; $Script:Estado.DestrutivoBloqueado = $false; $Script:Estado.ConfigDegradada = $false
    $Script:Estado.LogFile = $null; $Script:Estado.JsonFile = $null; $Script:Estado.ModulosSolicitados = $null; $Script:Estado.Equipamento = $null; $Script:Estado.Identidade = $null
    $Script:Estado.Seguranca = $Script:SegurancaInicialT
    $Script:Modulos.Clear(); $Script:ModulosDetalhe.Clear(); $Script:Mensagens = @{ Erros = @(); Avisos = @() }
    $Script:NaoPausar = $true; $Script:Silencioso = $true
    $Script:RelogioFixoUtc = $Script:AgoraT
    $Script:TelasT = New-Object System.Collections.ArrayList
    Set-Mock 'Write-LinhasTela' { param($Linhas) [void]$Script:TelasT.Add(@($Linhas)) }
    Set-Mock 'Get-DimensoesConsole' { [pscustomobject]@{ Largura = 120; Altura = 40 } }
    Set-RespostasT @()
}

# --- fixturas BRUTAS com os MESMOS campos que os blocos e as leituras da 27 devolvem ---
function New-FichaBrutaT { param([string]$Fab = 'Fabricante Fictício', [string]$Mod = 'Modelo X1', [string]$SerieBios = $Script:SerieT, [string]$SerieChassi = '', [int[]]$Chassi = @(10),
        [object[]]$Pentes = @(@{ Slot = 'DIMM A'; Banco = 'BANK 0'; Bytes = 8GB; Mhz = 3200; TipoSmbios = 26 }, @{ Slot = 'DIMM B'; Banco = 'BANK 1'; Bytes = 8GB; Mhz = 3200; TipoSmbios = 26 }),
        $Utilizavel = (16GB - 300MB), [object[]]$Volumes = @(@{ Letra = 'C:'; Bytes = 500GB; LivreBytes = 200GB; SistemaArquivos = 'NTFS' }),
        [object[]]$Baterias = @(@{ CargaPct = 80; Status = 2 }), $Projeto = 50000, $Carga = 45000, $BootHoras = 30, [string[]]$Erros = @(), [string]$Bios = 'F.20', $BiosData = '2025-03-01T00:00:00.0000000Z')
    [pscustomobject]@{ Fabricante = $Fab; Modelo = $Mod; Familia = 'Linha Y'; MemoriaUtilizavelBytes = $Utilizavel; SerieBios = $SerieBios; SerieChassi = $SerieChassi; ChassiTipos = @($Chassi)
        BiosVersao = $Bios; BiosFabricante = 'BIOS Inc.'; BiosDataUtc = $BiosData
        Processadores = @([pscustomobject]@{ Nome = 'CPU Fictícia 8 núcleos'; Nucleos = 8; Threads = 16; Mhz = 3000 })
        Pentes = @(@($Pentes) | Where-Object { $_ } | ForEach-Object { [pscustomobject]$_ }); SlotsTotal = 4
        SistemaNome = 'Microsoft Windows 11 Pro'; SistemaVersao = '10.0.26100'; SistemaBuild = '26100'
        UltimoBootUtc = $(if ($null -ne $BootHoras) { $Script:AgoraT.AddHours(-[double]$BootHoras).ToString('o') } else { $null }); InstaladoUtc = '2025-01-10T10:00:00.0000000Z'
        Volumes = @(@($Volumes) | Where-Object { $_ } | ForEach-Object { [pscustomobject]$_ }); Baterias = @(@($Baterias) | Where-Object { $_ } | ForEach-Object { [pscustomobject]$_ })
        CapacidadeProjetoMWh = $Projeto; CapacidadeCargaMWh = $Carga; Erros = @($Erros) } }
function New-DiscoBrutoT { param([string]$Nome = 'SSD Fictício 512', [string]$Midia = '4', [string]$Barr = '17', [long]$Bytes = 512GB, [string]$Saude = 'Healthy', [string[]]$Op = @('OK'),
        $Desgaste = 3, $Temp = 38, $ErrL = 0, $ErrE = 0, $Horas = 1200, [switch]$SemContadores, [string]$ErroCont = '')
    [pscustomobject]@{ Nome = $Nome; Midia = $Midia; Barramento = $Barr; Bytes = $Bytes; Saude = $Saude; Operacional = @($Op)
        Contadores = $(if ($SemContadores) { $null } else { [pscustomobject]@{ Desgaste = $Desgaste; Temperatura = $Temp; TemperaturaMax = 70; ErrosLeituraNaoCorrigidos = $ErrL; ErrosEscritaNaoCorrigidos = $ErrE; HorasLigado = $Horas } })
        ErroContadores = $(if ($ErroCont) { $ErroCont } else { $null }) } }
function New-DiscosBrutosT { param([object[]]$Discos = @((New-DiscoBrutoT))) [pscustomobject]@{ SemCmdlet = $false; Erro = $null; Discos = @($Discos) } }
function New-DispBrutosT { param([object[]]$Itens = @()) [pscustomobject]@{ Erro = $null; Itens = @(@($Itens) | Where-Object { $_ } | ForEach-Object { [pscustomobject]$_ }) } }
function New-WuBrutoT { param([object[]]$Hist = @(@{ Dias = 10; Op = 1; Res = 2; HR = 0; Tit = 'Atualização Cumulativa KB5050001' }), $UltInstDias = 10, $UltBuscaDias = 1, $Reinicio = $false,
        [object[]]$Pendentes = @(), [string]$ErroPend = '', [string[]]$Erros = @(), [switch]$PendentesNulos)
    $d = { param($x) if ($null -eq $x) { $null } else { $Script:AgoraT.AddDays(-[double]$x).ToString('o') } }
    $o = [pscustomobject]@{ TotalHistorico = @($Hist).Count
        # revisão 7.3.7: UpdateId e Categorias como o bloco devolve (Id e Cat opcionais na fixtura; o que faltar fica vazio)
        Historico = @(foreach ($h in @($Hist)) { if ($h) { [pscustomobject]@{ DataUtc = (& $d $h.Dias); Operacao = $h.Op; Resultado = $h.Res; HResult = $h.HR; Titulo = $h.Tit
                                                                               UpdateId = $h.Id; Categorias = @(@($h.Cat) | Where-Object { $_ }) } } })
        UltimaBuscaUtc = (& $d $UltBuscaDias); UltimaInstalacaoUtc = (& $d $UltInstDias); ReinicioExigido = $Reinicio; Pendentes = $null
        ErroPendentes = $(if ($ErroPend) { $ErroPend } else { $null }); Erros = @($Erros) }
    if (-not ($PendentesNulos -or $ErroPend)) { $o.Pendentes = @(@($Pendentes) | Where-Object { $_ } | ForEach-Object { [pscustomobject]$_ }) }
    $o }
function New-EspacoBrutoT { param([object[]]$Itens = @(@{ Nome = 'Cache do Windows Update'; Existe = $true; Bytes = 1.5GB; Arquivos = 120 }, @{ Nome = 'Relatórios de erro (WER)'; Existe = $true; Bytes = 20MB; Arquivos = 8 },
        @{ Nome = 'Lixeira'; Existe = $true; Bytes = 300MB; Arquivos = 40 }, @{ Nome = 'Windows.old'; Existe = $false }))
    [pscustomobject]@{ Itens = @(foreach ($i in @($Itens)) { $b = [ordered]@{ Nome = ''; Caminho = 'C:\x'; Existe = $false; Bytes = [long]0; Arquivos = [long]0; Completo = $true; Negados = 0; Links = 0; TempoEsgotado = $false; Erro = $null }
                                                         foreach ($k in @($i.Keys)) { $b[$k] = $i[$k] }; [pscustomobject]$b }); Segundos = 0.8 } }
function New-LeiturasT { param($Ficha = (New-FichaBrutaT), $Discos = (New-DiscosBrutosT), $Disp = (New-DispBrutosT), $Wu = (New-WuBrutoT), $Espaco = (New-EspacoBrutoT), [hashtable]$Erros = @{}, [string]$Modo = 'Sequencial')
    $res = [ordered]@{}
    foreach ($par in @(@('Ficha', $Ficha), @('Discos', $Discos), @('Dispositivos', $Disp), @('WindowsUpdate', $Wu), @('Espaco', $Espaco))) {
        $e = $Erros.ContainsKey($par[0])
        $res[$par[0]] = [pscustomobject]@{ Nome = $par[0]; Prazo = 15; Saida = $(if ($e) { $null } else { $par[1] }); Erro = $(if ($e) { $Erros[$par[0]] } else { $null }) } }
    [pscustomobject]@{ Modo = $Modo; Segundos = 4.2; Resultados = $res } }
function New-MatriculaT { param([string]$Provedor = 'MS DM Server', [string]$Upn = $Script:UpnT) @{ Id = '{E1A2B3C4-0000-4000-8000-000000000001}'; Estado = 1; Provedor = $Provedor; UpnMatriculaIntune = $Upn; Tipo = 6 } }
function New-RegistroT { param($Hiberboot = 1, $Hibernate = 1, [hashtable]$Politica = @{}, [string[]]$Mdm = @(), [object[]]$Matriculas = @(), [object[]]$Omadm = @(), [string[]]$Erros = @(),
        [string]$Recurso = '24H2', [string]$Build = '26100', $Ubr = 2605)
    [pscustomobject]@{ Versao = [pscustomobject]@{ Produto = 'Windows 10 Pro'; Edicao = 'Professional'; VersaoRecurso = $Recurso; ReleaseId = '2009'; Build = $Build; Ubr = $Ubr; Lida = $true }
        InicializacaoRapida = [pscustomobject]@{ HiberbootEnabled = $Hiberboot; HibernateEnabled = $Hibernate; Lida = $true }
        PoliticaWU = [pscustomobject]$Politica; PoliticaWUMdm = @($Mdm); Matriculas = @(@($Matriculas) | Where-Object { $_ } | ForEach-Object { [pscustomobject]$_ })
        Omadm = @(@($Omadm) | Where-Object { $_ } | ForEach-Object { [pscustomobject]$_ }); Erros = @($Erros) } }
function New-RegistroCompletoT { New-RegistroT -Matriculas @(New-MatriculaT) -Omadm @(@{ Conta = '{A1}'; UltimoSucesso = '20261206T120000Z'; UltimoAcesso = '20261206T120500Z' }) }
function New-DsregT { param([hashtable]$Campos = @{}, [switch]$Indisponivel, [string]$Erro = '')
    if ($Indisponivel) { return [pscustomobject]@{ Disponivel = $false; Codigo = $null; Linhas = @(); Erro = 'dsregcmd.exe não encontrado' } }
    $base = [ordered]@{ AzureAdJoined = 'YES'; EnterpriseJoined = 'NO'; DomainJoined = 'NO'; DomainName = ''; DeviceId = $Script:DeviceIdT; TenantName = $Script:TenantNomeT; TenantId = $Script:TenantIdT
        DeviceAuthStatus = 'SUCCESS'; MdmUrl = 'https://enrollment.manage.microsoft.com/enrollmentserver/discovery.svc'; NgcSet = 'YES'; WorkplaceJoined = 'NO'; AzureAdPrt = 'YES'
        AzureAdPrtUpdateTime = '2026-12-07 08:15:30.000 UTC' }
    foreach ($k in @($Campos.Keys)) { $base[$k] = $Campos[$k] }
    $l = New-Object System.Collections.ArrayList
    foreach ($x in @('+----------------------------------------------------------------------+', '| Device State                                                         |',
                     '+----------------------------------------------------------------------+', '')) { [void]$l.Add($x) }
    foreach ($k in @($base.Keys)) { if ($null -ne $base[$k]) { [void]$l.Add(('{0,30} : {1}' -f $k, $base[$k])) } }
    [pscustomobject]@{ Disponivel = $true; Codigo = $(if ($Erro) { 1 } else { 0 }); Linhas = @($l); Erro = $(if ($Erro) { $Erro } else { $null }) } }
function New-IdentidadeT { param([bool]$Mesma = $true, [string]$StatusS = 'Verificada', [string]$StatusE = 'Verificada')
    [pscustomobject]@{ Sessao = [pscustomobject]@{ Status = $StatusS; Conta = $Script:ContaSessaoT }
                       Execucao = [pscustomobject]@{ Status = $StatusE; Conta = $(if ($Mesma) { $Script:ContaSessaoT } else { $Script:ContaExecT }) }; Mesma = $Mesma } }
# inventário de rede BRUTO com os mesmos campos de Read-InventarioRede (como a suíte Rede736)
function New-IfBrutaT { param([string]$Nome, [string]$Desc = '', [string]$Tipo = 'Ethernet', [string]$Estado = 'Up', [string[]]$V4 = @(), [string[]]$V6 = @(), [string[]]$Gw = @(),
                              [string[]]$Dns = @(), $Dhcp = $true, [string]$Mac = '', [long]$Vel = 1000000000, [string]$Sufixo = '')
    [pscustomobject][ordered]@{ Id = ('{' + [guid]::NewGuid().ToString() + '}'); Nome = $Nome; Descricao = $Desc; TipoBruto = $Tipo; Estado = $Estado; VelocidadeBps = $Vel; Mac = $Mac
                                IPv4 = @($V4); IPv6 = @($V6); Gateways = @($Gw); Dns = @($Dns); DhcpIPv4 = $Dhcp; SufixoDns = $Sufixo; Erro = $null } }
function Get-InvBrutoT { param([string]$Caso = 'Wifi')
    $l = switch ($Caso) {
        'Ethernet'     { @(New-IfBrutaT $Script:NomePlacaT 'Realtek PCIe GbE Family Controller' 'Ethernet' 'Up' @('192.168.0.10/24') @() @('192.168.0.1') @('192.168.0.1', '8.8.8.8') $true $Script:MacT) }
        'IpFixo'       { @(New-IfBrutaT 'Ethernet' 'Intel(R) Ethernet I219-LM' 'Ethernet' 'Up' @('10.0.0.5/24') @() @('10.0.0.1') @('10.0.0.1') $false $Script:MacT) }
        'Wifi'         { @(New-IfBrutaT 'Wi-Fi' 'Intel(R) Wi-Fi 6 AX201 160MHz' 'Wireless80211' 'Up' @('10.1.1.20/24') @() @('10.1.1.1') @('10.1.1.1') $true $Script:MacT) }
        'Apipa'        { @(New-IfBrutaT 'Ethernet' 'Realtek' 'Ethernet' 'Up' @('169.254.10.20/16') -Mac $Script:MacT) }
        'SemGateway'   { @(New-IfBrutaT 'Ethernet' 'Realtek' 'Ethernet' 'Up' @('10.0.0.5/24') @() @() @('10.0.0.2') $false $Script:MacT) }
        'Desconectada' { @(New-IfBrutaT 'Ethernet' 'Realtek' 'Ethernet' 'Down' -Mac $Script:MacT) }
        default        { @() }
    }
    [pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = @($l) } }
function Get-InvT { param([string]$Caso = 'Wifi') ConvertTo-InventarioRede -Bruto (Get-InvBrutoT $Caso) }
function Get-WifiT { ConvertFrom-SaidaNetshWlan -Linhas $Script:NetshT -Codigo 0 }
# o MODELO de um computador fictício completo (as leituras de 27 já convertidas pela 27b)
function New-ModeloT { param($Leituras = (New-LeiturasT), $Registro = (New-RegistroCompletoT), $Reinicio = ([pscustomobject]@{ CBS = $false; WindowsUpdate = $false; RenomeacoesPendentes = $false }),
        $Dsreg = (New-DsregT), [string]$Inv = 'Wifi', [string]$Wifi = 'conectado', $Identidade = (New-IdentidadeT), [string]$Uefi = '', [bool]$Admin = $true)
    $iv = if ($Inv) { Get-InvT $Inv } else { $null }
    $wf = if ($Wifi -eq 'conectado') { Get-WifiT } else { $null }
    Get-ModeloEquipamento -Leituras $Leituras -Registro $Registro -Reinicio $Reinicio -Dsreg $Dsreg -Inventario $iv -Wifi $wf -Identidade $Identidade -ResultadoUefi $Uefi `
                          -Administrador $Admin -AgoraUtc $Script:AgoraT -Segundos 4.2 }

if ($Script:H.TmpBase -match '~\d') { Write-Host ('AVISO: %TEMP% com nome curto 8.3 ({0}): rode com TEMP/TMP em forma longa (junções da sandbox).' -f $Script:H.TmpBase) -ForegroundColor Yellow }

# =============================================================================
#  D — DECISÕES PURAS (27b)
# =============================================================================
if (Test-Grupo 'D') {
Write-Host ''; Write-Host '=== D — DECISÕES PURAS: LIMITES, "NÃO VERIFICADO" E O MODELO ===' -ForegroundColor Cyan

Test-Caso -Id 'D1' -Tipo Contrato 'Datas: [datetime] UTC e local, ISO 8601, o formato do dsregcmd ("... UTC", com e sem milissegundos) e o do OMA-DM ("yyyyMMddTHHmmssZ") viram o MESMO instante em UTC; vazio, nulo, texto, dd/MM/aaaa e data impossível = $null (nunca "agora"); dias EXATOS (revisão 7.3.7: 6,9, 7 e 70 min = 0,0486…; sem arredondar), futuro = 0, ilegível = $null; ISO "o" em UTC' {
    $alvo = [datetime]::SpecifyKind([datetime]'2026-12-01T10:15:30', 'Utc')
    $ok = @(foreach ($v in @($alvo, $alvo.ToLocalTime(), '2026-12-01T10:15:30.0000000Z', '2026-12-01 10:15:30.000 UTC', '2026-12-01 10:15:30 UTC', '20261201T101530Z')) {
        $d = ConvertTo-DataUtcEquipamento $v; ($null -ne $d) -and ($d.Kind -eq [DateTimeKind]::Utc) -and ($d -eq $alvo) })
    $nulos = @(foreach ($v in @('', '   ', $null, 'ontem', '01/12/2026', '2026-13-45T00:00:00Z', '20261301T101530Z')) { $null -eq (ConvertTo-DataUtcEquipamento $v) })
    # 9936 min = 6,9 dias EXATOS (AddHours(-165,6) já chega impreciso no PowerShell 7); 70 min = 70/1440 dia, sem arredondar
    $d69 = Get-DiasDesdeEquipamento ($Script:AgoraT.AddMinutes(-9936)) $Script:AgoraT; $d70m = Get-DiasDesdeEquipamento ($Script:AgoraT.AddMinutes(-70)) $Script:AgoraT
    Test-TudoT ([ordered]@{ formatos = ($ok.Count -eq 6) -and (@($ok | Where-Object { -not $_ }).Count -eq 0); ilegiveis = ($nulos.Count -eq 7) -and (@($nulos | Where-Object { -not $_ }).Count -eq 0)
        sete = ((Get-DiasDesdeEquipamento ($Script:AgoraT.AddDays(-7)) $Script:AgoraT) -eq 7); seisNove = ($d69 -is [double]) -and ($d69 -eq 6.9)   # [Math]::Max(0, 6.9) = 7 (Int32): a 7.3.7 usa 0.0
        setentaMin = ($d70m -is [double]) -and ([Math]::Abs($d70m - (70 / 1440)) -lt 1e-12)
        futuro = ((Get-DiasDesdeEquipamento ($Script:AgoraT.AddDays(2)) $Script:AgoraT) -eq 0); ilegivel = ($null -eq (Get-DiasDesdeEquipamento 'x' $Script:AgoraT))
        iso = ((ConvertTo-IsoEquipamento '20261201T101530Z') -ceq '2026-12-01T10:15:30.0000000Z') -and ($null -eq (ConvertTo-IsoEquipamento ''))
        formatoTela = ((Format-DataEquipamento $alvo) -ceq $alvo.ToLocalTime().ToString('dd/MM/yyyy HH:mm', [Globalization.CultureInfo]::InvariantCulture)) -and ((Format-DataEquipamento $null) -ceq '') }) }

Test-Caso -Id 'D2' -Tipo Contrato 'Estado de cada fonte: sem resultado = Falhou ("não executada"); com saída = Consultada (mesmo com erro junto); "tempo limite" = TempoEsgotado; acesso negado (pt e en), 0x80041003 e 0x80070005 = SemPrivilegio; outro erro = Falhou com a mensagem; nem erro nem saída = "sem resposta"; os textos "não verificado — ..." de cada estado' {
    $e = { param($S, $E) ConvertTo-EstadoFonteEquipamento ([pscustomobject]@{ Saida = $S; Erro = $E }) }
    $tab = [ordered]@{ semRes = @((ConvertTo-EstadoFonteEquipamento $null), 'Falhou'); saida = @((& $e ([pscustomobject]@{ A = 1 }) 'x'), 'Consultada')
        tempo = @((& $e $null 'tempo limite de 30 s esgotado (execução paralela)'), 'TempoEsgotado'); negadoPt = @((& $e $null 'Acesso negado.'), 'SemPrivilegio')
        negadoEn = @((& $e $null 'Access is denied.'), 'SemPrivilegio'); wmi = @((& $e $null 'erro 0x80041003'), 'SemPrivilegio'); hr = @((& $e $null 'HRESULT 0x80070005'), 'SemPrivilegio')
        outro = @((& $e $null 'RPC indisponível'), 'Falhou'); vazio = @((& $e $null ''), 'Falhou') }
    $ruins = @(foreach ($k in $tab.Keys) { if ("$($tab[$k][0].Estado)" -cne $tab[$k][1]) { "$k -> $($tab[$k][0].Estado)" } })
    $tx = { param($o) Get-TextoEstadoFonteEquipamento $o }
    Test-TudoT ([ordered]@{ tabela = ($ruins.Count -eq 0)
        textoTempo = ((& $tx $tab.tempo[0]) -ceq 'não verificado — tempo limite esgotado'); textoPriv = ((& $tx $tab.negadoPt[0]) -ceq 'não verificado — exige administrador')
        textoOutro = ((& $tx $tab.outro[0]) -ceq 'não verificado — a consulta falhou: RPC indisponível'); textoVazio = ((& $tx $tab.vazio[0]) -ceq 'não verificado — a consulta falhou: sem resposta')
        textoSemRes = ((& $tx $tab.semRes[0]) -ceq 'não verificado — a consulta falhou: não executada'); textoNulo = ((& $tx $null) -ceq 'não verificado — a consulta falhou')
        naoSeAplica = ((& $tx ([pscustomobject]@{ Estado = 'NaoSeAplica'; Erro = $null })) -ceq 'não verificado — não se aplica') }) ($ruins -join '; ') }

Test-Caso -Id 'D3' -Tipo Reproducao 'Windows: nome pelo CIM sem "Microsoft" (o ProductName do Registro diz "Windows 10" também no 11), 24H2 e build.UBR; último boot há 6,9 dias = Conforme e há 7 = Atencao "ligado há 7 dias sem reiniciar" com o passo Reiniciar (e o aviso da Inicialização Rápida, quando ligada); sem boot = SemDado; Inicialização Rápida: Hiberboot 1 com a hibernação ligada ou não informada = ligada, hibernação 0 ou Hiberboot 0 = desligada, sem valor = sem achado; reinício pendente DO WINDOWS: não lido = SemDado, nenhum = Conforme, os três sinais = Pendente nomeando cada um; Registro ausente e leitura parcial = SemDado' {
    $cw = { param($Reg, $Fic, $Rei) ConvertTo-WindowsEquipamento -Registro $Reg -Ficha $Fic -Reinicio $Rei -AgoraUtc $Script:AgoraT }
    $nada = [pscustomobject]@{ CBS = $false; WindowsUpdate = $false; RenomeacoesPendentes = $false }; $tudo = [pscustomobject]@{ CBS = $true; WindowsUpdate = $true; RenomeacoesPendentes = $true }
    $f69 = New-FichaBrutaT -BootHoras (6 * 24 + 21.6); $f7 = New-FichaBrutaT -BootHoras (7 * 24)
    $a = & $cw (New-RegistroT) $f69 $nada; $b = & $cw (New-RegistroT) $f7 $nada; $c = & $cw (New-RegistroT -Hiberboot 0) $f7 $tudo
    $d = & $cw (New-RegistroT -Hiberboot 1 -Hibernate 0) $null $null; $e = & $cw (New-RegistroT -Hiberboot $null) $f69 $nada; $f = & $cw (New-RegistroT -Hiberboot 1 -Hibernate $null) $f69 $nada
    $g = & $cw $null $null $null; $h = & $cw (New-RegistroT -Erros @('HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion: acesso negado (simulado)')) $f69 $nada
    $bAt = @(Get-AchT $b.Achados 'Atencao' '^ligado há 7 dias sem reiniciar \(desde '); $cAt = @(Get-AchT $c.Achados 'Atencao' '^ligado há 7 dias')
    $cPe = @(Get-AchT $c.Achados 'Pendente')
    Test-TudoT ([ordered]@{ nome = ($a.Nome -ceq 'Windows 11 Pro') -and (Test-AchT $a.Achados 'Info' '^Windows 11 Pro 24H2 \(build 26100\.2605\)$')
        conforme69 = (Test-AchT $a.Achados 'Conforme' '^último reinício há 6 d \(') -and ((Get-AchT $a.Achados 'Atencao').Count -eq 0) -and ($a.DiasLigado -eq 6.9)
        atencao7 = ($bAt.Count -eq 1) -and ($bAt[0].ProximoPasso -ceq 'Reinicie o computador (Iniciar, Energia, Reiniciar): com a Inicialização Rápida ligada, Desligar e ligar NÃO reinicia o Windows.')
        passoSemRapida = ($cAt.Count -eq 1) -and ($cAt[0].ProximoPasso -ceq 'Reinicie o computador (Iniciar, Energia, Reiniciar).')
        rapidaLigada = ($b.InicializacaoRapida -eq $true) -and (Test-AchT $b.Achados 'Info' '^Inicialização Rápida ligada: Desligar não reinicia o Windows; use Reiniciar$')
        rapidaDesligada = ($c.InicializacaoRapida -eq $false) -and (Test-AchT $c.Achados 'Info' '^Inicialização Rápida desligada') -and ($d.InicializacaoRapida -eq $false)
        rapidaSemValor = ($null -eq $e.InicializacaoRapida) -and ((Get-AchT $e.Achados '' 'Inicialização Rápida').Count -eq 0); rapidaSemHibernacao = ($f.InicializacaoRapida -eq $true)
        pendente = ($cPe.Count -eq 1) -and ($cPe[0].Texto -ceq 'reinício pendente do Windows: componentes (CBS), Windows Update, renomeações de arquivos') -and
                   ($cPe[0].ProximoPasso -ceq 'Reinicie o computador para concluir o que o Windows instalou ou atualizou.')
        nenhumPendente = (Test-AchT $a.Achados 'Conforme' '^nenhum reinício pendente do Windows'); naoLido = (Test-AchT $d.Achados 'SemDado' '^reinício pendente do Windows não verificado$') -and (Test-AchT $d.Achados 'SemDado' '^último reinício não verificado$')
        buildDoRegistro = ($d.BuildCompleto -ceq '26100.2605') -and ($d.Nome -ceq 'Windows 10 Pro')
        semNada = ($g.Nome -ceq 'Windows') -and ((Get-AchT $g.Achados 'SemDado').Count -eq 3) -and (Test-AchT $g.Achados 'SemDado' '^versão e Inicialização Rápida não verificadas — a leitura do Registro falhou$') -and ((Get-AchT $g.Achados 'Conforme').Count -eq 0)
        parcial = (Test-AchT $h.Achados 'SemDado' '^leitura parcial do Registro: HKLM:\\SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion: acesso negado \(simulado\)$') }) }

Test-Caso -Id 'D4' -Tipo Contrato 'Ficha: série útil (BIOS, depois chassi; genéricos do fabricante e curtos demais = nenhuma); portátil pelos tipos de chassi 8, 9, 10, 11, 14, 30, 31 e 32 (e só eles); pentes com o tipo SMBIOS (DDR4, DDR5), MHz e slot (o banco quando falta o slot); memória instalada = soma dos pentes; processador; fabricante, modelo e BIOS no achado informativo; ficha não lida = SemDado com o motivo' {
    $series = [ordered]@{ 'Default string' = $null; 'To be filled by O.E.M.' = $null; 'System Serial Number' = $null; 'Chassis Serial Number' = $null; '0000000' = $null; 'ABC' = $null
        'None' = $null; 'N/A' = $null; '1234567890' = $null; 'XXXXXXX' = $null; 'Not Specified' = $null; ' 5CD1234XYZ ' = '5CD1234XYZ' }
    $sRuins = @(foreach ($k in $series.Keys) { $r = ConvertTo-SerieEquipamento $k; if ("$r" -cne "$($series[$k])") { "'$k' -> '$r'" } })
    $cf = { param($B) ConvertTo-FichaEquipamento -Bruto $B -Estado $null }
    $f1 = & $cf (New-FichaBrutaT -SerieBios 'Default string' -SerieChassi 'CHS-998877'); $f2 = & $cf (New-FichaBrutaT -SerieBios 'To be filled by O.E.M.' -SerieChassi '0')
    $port = @(foreach ($t in @(8, 9, 10, 11, 14, 30, 31, 32)) { (& $cf (New-FichaBrutaT -Chassi @($t))).Portatil }); $mesa = @(foreach ($t in @(3, 4, 6, 7, 13, 15, 35)) { (& $cf (New-FichaBrutaT -Chassi @($t))).Portatil })
    $f3 = & $cf (New-FichaBrutaT -Pentes @(@{ Slot = ''; Banco = 'BANK 0'; Bytes = 16GB; Mhz = 0; TipoSmbios = 34 }, @{ Slot = 'DIMM 1'; Banco = 'B1'; Bytes = 8GB; Mhz = 4800; TipoSmbios = 0 }))
    $f4 = ConvertTo-FichaEquipamento -Bruto $null -Estado ([pscustomobject]@{ Estado = 'TempoEsgotado'; Erro = 'tempo limite' })
    $bios = [regex]::Escape((Format-DataEquipamento '2025-03-01T00:00:00.0000000Z' -SoDia))
    Test-TudoT ([ordered]@{ series = ($sRuins.Count -eq 0); serieChassi = ($f1.NumeroSerie -ceq 'CHS-998877'); semSerie = ($null -eq $f2.NumeroSerie); serieBios = ((& $cf (New-FichaBrutaT)).NumeroSerie -ceq $Script:SerieT)
        portateis = ($port.Count -eq 8) -and (@($port | Where-Object { $_ -ne $true }).Count -eq 0); naoPortateis = ($mesa.Count -eq 7) -and (@($mesa | Where-Object { $_ -ne $false }).Count -eq 0)
        misto = ((& $cf (New-FichaBrutaT -Chassi @(3, 10))).Portatil -eq $true) -and ((& $cf (New-FichaBrutaT -Chassi @())).Portatil -eq $false)
        pentes = ($f3.Pentes[0].Slot -ceq 'BANK 0') -and ($null -eq $f3.Pentes[0].Mhz) -and ($f3.Pentes[0].Tipo -ceq 'DDR5') -and ($null -eq $f3.Pentes[1].Tipo) -and ($f3.Pentes[1].Mhz -eq 4800) -and ($f3.Pentes[1].Slot -ceq 'DIMM 1')
        ddr4 = ($f1.Pentes[0].Tipo -ceq 'DDR4'); memoria = ($f3.MemoriaInstaladaBytes -eq 24GB) -and ($f3.SlotsUsados -eq 2) -and ($f3.SlotsTotal -eq 4) -and ($f1.MemoriaUtilizavelBytes -eq (16GB - 300MB))
        cpu = ($f1.Processador -ceq 'CPU Fictícia 8 núcleos') -and ($f1.Nucleos -eq 8) -and ($f1.Threads -eq 16) -and ($f1.Processadores -eq 1) -and ($f1.Lida -eq $true)
        info = (Test-AchT $f1.Achados 'Info' ('^Fabricante Fictício Modelo X1; BIOS F\.20 de ' + $bios + '$'))
        naoLida = ($f4.Lida -eq $false) -and (Test-AchT $f4.Achados 'SemDado' '^ficha do equipamento não verificado — tempo limite esgotado$') -and (@($f4.Achados).Count -eq 1) }) ($sRuins -join '; ') }

Test-Caso -Id 'D5' -Tipo Reproducao 'Ficha nos LIMITES: memória utilizável abaixo de 75% da instalada = Atencao, exatamente 75% (ou sem pentes, ou sem a utilizável) = nada; volume com 9,9% livre = Atencao com o passo da Limpeza de Disco e 10% = Conforme, volume de 0 byte fora; bateria com 59% da capacidade de projeto = Atencao e 60% = Conforme, sem as capacidades = SemDado, sem bateria = não se aplica (sem achado), classe Win32_Battery NÃO lida = "não verificada" (Presente nulo), nunca "sem bateria"; certificados UEFI BloqueadoFirmware/KEKOEMAusente = Atencao com fabricante, modelo e BIOS no passo (outros resultados = nada); erros parciais = SemDado e lista com nulo = nada' {
    $cf = { param($B, [string]$U = '') ConvertTo-FichaEquipamento -Bruto $B -Estado $null -ResultadoUefi $U }
    $m74 = & $cf (New-FichaBrutaT -Utilizavel ([long](16GB * 0.75) - 1)); $m75 = & $cf (New-FichaBrutaT -Utilizavel ([long](16GB * 0.75)))
    $mSemUtil = & $cf (New-FichaBrutaT -Utilizavel $null); $mSemPentes = & $cf (New-FichaBrutaT -Pentes @() -Utilizavel 1GB)
    $memAt = @(Get-AchT $m74.Achados 'Atencao' '^só .+ dos .+ de memória instalada estão utilizáveis$')
    $v = & $cf (New-FichaBrutaT -Volumes @(@{ Letra = 'C:'; Bytes = 1000GB; LivreBytes = 99GB; SistemaArquivos = 'NTFS' }, @{ Letra = 'D:'; Bytes = 1000GB; LivreBytes = 100GB; SistemaArquivos = 'NTFS' },
                                            @{ Letra = 'E:'; Bytes = 0; LivreBytes = 0; SistemaArquivos = '' }))
    $vAt = @(Get-AchT $v.Achados 'Atencao' '^unidade C: com 9[.,]9% livre \(')
    $b59 = & $cf (New-FichaBrutaT -Projeto 50000 -Carga 29500); $b60 = & $cf (New-FichaBrutaT -Projeto 50000 -Carga 30000); $bSem = & $cf (New-FichaBrutaT -Projeto $null)
    $bNao = & $cf (New-FichaBrutaT -Baterias @()); $bErro = & $cf (New-FichaBrutaT -Baterias @() -Erros @('Win32_Battery: Acesso negado'))
    $u1 = & $cf (New-FichaBrutaT) 'BloqueadoFirmware'; $u2 = & $cf (New-FichaBrutaT) 'KEKOEMAusente'; $u3 = & $cf (New-FichaBrutaT) 'Atualizado'; $u4 = & $cf (New-FichaBrutaT) 'PendenteReinicio'
    $u1a = @(Get-AchT $u1.Achados 'Atencao' '^o firmware recusou a atualização dos certificados UEFI$')
    $pErr = & $cf (New-FichaBrutaT -Erros @('Win32_BIOS: tempo limite')); $bNulo = New-FichaBrutaT; $bNulo.Erros = @($null); $pNulo = & $cf $bNulo
    Test-TudoT ([ordered]@{ memoria74 = ($memAt.Count -eq 1) -and ($memAt[0].ProximoPasso -like 'Confira no BIOS/UEFI*'); memoria75 = ((Get-AchT $m75.Achados '' 'memória instalada').Count -eq 0)
        semUtilizavel = ((Get-AchT $mSemUtil.Achados '' 'memória').Count -eq 0); semPentes = ($null -eq $mSemPentes.MemoriaInstaladaBytes) -and ((Get-AchT $mSemPentes.Achados '' 'memória').Count -eq 0)
        volume = ($vAt.Count -eq 1) -and ($vAt[0].ProximoPasso -like '*Limpeza de Disco (cleanmgr)*') -and (@($v.Volumes).Count -eq 2) -and ($v.Volumes[0].Nivel -eq 'Atencao') -and ($v.Volumes[1].Nivel -eq 'Conforme') -and ($v.Volumes[1].PctLivre -eq 10)
        bateria59 = (Test-AchT $b59.Achados 'Atencao' '^bateria com 59% da capacidade de projeto$') -and ($b59.Bateria.Nivel -eq 'Atencao')
        bateria60 = (Test-AchT $b60.Achados 'Conforme' '^bateria com 60% da capacidade de projeto$') -and ((Get-AchT $b60.Achados 'Atencao').Count -eq 0)
        bateriaSemCapacidade = (Test-AchT $bSem.Achados 'SemDado' '^capacidade da bateria não informada pelo firmware$')
        semBateria = ($bNao.Bateria.Presente -eq $false) -and ($bNao.Bateria.Nivel -eq 'Info') -and ((Get-AchT $bNao.Achados '' 'bateria').Count -eq 0)
        bateriaNaoLida = ($null -eq $bErro.Bateria.Presente) -and ($bErro.Bateria.Nivel -eq 'SemDado') -and (Test-AchT $bErro.Achados 'SemDado' '^leitura parcial da ficha: Win32_Battery: Acesso negado$')
        uefiBloqueado = ($u1a.Count -eq 1) -and ($u1a[0].ProximoPasso -cmatch '^Atualize o firmware \(BIOS/UEFI\) pelo suporte do fabricante: Fabricante Fictício Modelo X1, BIOS F\.20 de \d')
        uefiKek = (Test-AchT $u2.Achados 'Atencao' '^falta a KEK do fabricante para os certificados UEFI 2023$')
        uefiOutros = ((Get-AchT $u3.Achados '' 'UEFI').Count -eq 0) -and ((Get-AchT $u4.Achados '' 'UEFI').Count -eq 0)
        parcial = (Test-AchT $pErr.Achados 'SemDado' '^leitura parcial da ficha: Win32_BIOS: tempo limite$'); nulo = ((Get-AchT $pNulo.Achados 'SemDado').Count -eq 0) }) }

Test-Caso -Id 'D6' -Tipo Reproducao 'Discos nos LIMITES: desgaste 69% = Conforme, 70% e 89% = Atencao, 90% = Falha; temperatura 69 °C = Conforme e 70 °C = Atencao; 1 erro de leitura ou de escrita NÃO corrigido = Atencao; saúde Warning (ou código 1) = Atencao, Unhealthy (ou código 2) = Falha, "Predictive Failure" = Falha, Degraded = Atencao; o nível do disco é o MAIS grave; tipo e barramento pelos códigos; passos de backup por nível' {
    $cd = { param([object[]]$D) ConvertTo-DiscosEquipamento -Bruto (New-DiscosBrutosT -Discos $D) -Estado $null -Administrador $true }
    $casos = @(
        @('w69', (New-DiscoBrutoT -Desgaste 69), 'Conforme'), @('w70', (New-DiscoBrutoT -Desgaste 70), 'Atencao'), @('w89', (New-DiscoBrutoT -Desgaste 89), 'Atencao'), @('w90', (New-DiscoBrutoT -Desgaste 90), 'Falha'),
        @('t69', (New-DiscoBrutoT -Temp 69), 'Conforme'), @('t70', (New-DiscoBrutoT -Temp 70), 'Atencao'), @('leitura1', (New-DiscoBrutoT -ErrL 1), 'Atencao'), @('escrita1', (New-DiscoBrutoT -ErrE 1), 'Atencao'),
        @('warning', (New-DiscoBrutoT -Saude 'Warning'), 'Atencao'), @('codigo1', (New-DiscoBrutoT -Saude '1'), 'Atencao'), @('unhealthy', (New-DiscoBrutoT -Saude 'Unhealthy'), 'Falha'),
        @('codigo2', (New-DiscoBrutoT -Saude '2'), 'Falha'), @('preditiva', (New-DiscoBrutoT -Op @('OK', 'Predictive Failure')), 'Falha'), @('degradado', (New-DiscoBrutoT -Op @('Degraded')), 'Atencao'),
        @('pior', (New-DiscoBrutoT -Desgaste 75 -Saude 'Unhealthy'), 'Falha'))
    $ruins = @(foreach ($c in $casos) { $r = & $cd @($c[1]); $n = "$($r.Itens[0].Nivel)"; if ($n -cne $c[2]) { '{0} -> {1}' -f $c[0], $n } })
    $w69 = & $cd @(New-DiscoBrutoT -Desgaste 69); $w90 = & $cd @(New-DiscoBrutoT -Desgaste 90); $w70 = & $cd @(New-DiscoBrutoT -Desgaste 70); $pior = & $cd @(New-DiscoBrutoT -Desgaste 75 -Saude 'Unhealthy')
    $hdd = (& $cd @(New-DiscoBrutoT -Midia '3' -Barr '11')).Itens[0]; $usb = (& $cd @(New-DiscoBrutoT -Midia '0' -Barr '7')).Itens[0]
    $tam = [regex]::Escape((Format-Bytes 512GB))
    Test-TudoT ([ordered]@{ tabela = ($ruins.Count -eq 0)
        textoConforme = (Test-AchT $w69.Achados 'Conforme' ('^SSD Fictício 512 \(SSD, NVMe, ' + $tam + '\): saudável \(desgaste 69%, 38 °C, 1200 h ligado\)$'))
        passoFalha = (@(Get-AchT $w90.Achados 'Falha' 'desgaste de 90% da vida útil$')[0].ProximoPasso -ceq 'Faça backup AGORA e planeje a troca do disco.')
        passoAtencao = (@(Get-AchT $w70.Achados 'Atencao' 'desgaste de 70% da vida útil$')[0].ProximoPasso -ceq 'Faça backup e acompanhe; se piorar, troque o disco.')
        motivos = (@($pior.Itens[0].Motivos).Count -eq 2) -and (Test-AchT $pior.Achados 'Falha' '^.+: o Windows marca o disco com falha; desgaste de 75% da vida útil$')
        codigos = ($hdd.Midia -ceq 'HDD') -and ($hdd.Barramento -ceq 'SATA') -and ($usb.Midia -ceq 'tipo não informado') -and ($usb.Barramento -ceq 'USB') -and ($w69.Itens[0].Midia -ceq 'SSD') -and ($w69.Itens[0].Barramento -ceq 'NVMe') }) ($ruins -join '; ') }

Test-Caso -Id 'D7' -Tipo Reproducao 'Discos SEM contadores nunca viram "sem erros": sem administrador = "exigem administrador", administrador sem erro = "(comum em USB, RAID e máquina virtual)", acesso negado mesmo como administrador = exige administrador; Unhealthy sem contadores continua Falha; saúde desconhecida = SemDado; fonte não lida = SemDado (cmdlet ausente, consulta que falhou, tempo limite); nenhum disco = SemDado' {
    $ce = { param($D, [bool]$Adm = $true) ConvertTo-DiscosEquipamento -Bruto (New-DiscosBrutosT -Discos @($D)) -Estado $null -Administrador $Adm }
    $semAdm = & $ce (New-DiscoBrutoT -SemContadores -ErroCont 'Not supported') $false; $comAdm = & $ce (New-DiscoBrutoT -SemContadores) $true
    $negado = & $ce (New-DiscoBrutoT -SemContadores -ErroCont 'Acesso negado') $true; $unh = & $ce (New-DiscoBrutoT -SemContadores -Saude 'Unhealthy') $true
    $desc = & $ce (New-DiscoBrutoT -Saude 'Unknown') $true
    $sc = ConvertTo-DiscosEquipamento -Bruto ([pscustomobject]@{ SemCmdlet = $true; Erro = 'Get-PhysicalDisk indisponível'; Discos = @() }) -Estado $null
    $er = ConvertTo-DiscosEquipamento -Bruto ([pscustomobject]@{ SemCmdlet = $false; Erro = 'falha simulada'; Discos = @() }) -Estado $null
    $tl = ConvertTo-DiscosEquipamento -Bruto $null -Estado ([pscustomobject]@{ Estado = 'TempoEsgotado'; Erro = 'tempo limite' })
    $vz = ConvertTo-DiscosEquipamento -Bruto (New-DiscosBrutosT -Discos @()) -Estado $null
    Test-TudoT ([ordered]@{ semAdm = ($semAdm.Itens[0].Contadores -eq 'SemPrivilegio') -and ($semAdm.Itens[0].Nivel -eq 'SemDado') -and (Test-AchT $semAdm.Achados 'SemDado' 'contadores não verificados: exigem administrador$')
        comAdm = ($comAdm.Itens[0].Contadores -eq 'Indisponiveis') -and (Test-AchT $comAdm.Achados 'SemDado' 'contadores não verificados \(comum em USB, RAID e máquina virtual\)$')
        negado = ($negado.Itens[0].Contadores -eq 'SemPrivilegio'); unhealthy = ($unh.Itens[0].Nivel -eq 'Falha') -and (Test-AchT $unh.Achados 'Falha' 'o Windows marca o disco com falha$')
        desconhecida = ($desc.Itens[0].Nivel -eq 'SemDado') -and (Test-AchT $desc.Achados 'SemDado' 'saúde não informada$')
        semCmdlet = ($sc.Lidos -eq $false) -and (Test-AchT $sc.Achados 'SemDado' '^discos físicos não verificados — Get-PhysicalDisk indisponível nesta edição do Windows$')
        falhou = (Test-AchT $er.Achados 'SemDado' '^discos físicos não verificados — a consulta falhou: falha simulada$'); tempo = (Test-AchT $tl.Achados 'SemDado' '^discos físicos não verificado — tempo limite esgotado$')
        nenhum = ($vz.Lidos -eq $true) -and (Test-AchT $vz.Achados 'SemDado' '^nenhum disco físico informado pelo Windows$')
        nuncaConforme = ((Get-AchT (@($semAdm.Achados) + @($comAdm.Achados) + @($negado.Achados) + @($sc.Achados) + @($er.Achados) + @($tl.Achados) + @($vz.Achados)) 'Conforme').Count -eq 0) }) }

Test-Caso -Id 'D8' -Tipo Contrato 'Dispositivos com erro: código 45 (desconectado agora) FORA, contado em Ignorados; 22 = Info (desativado); 14 = Pendente (reinício); os demais = Atencao com descrição e passo próprios (código sem tabela = "código N"); agrupados por nome (sem diferenciar maiúsculas) e código, com "(3x)"; ordem: gravidade e depois o nome; nenhum = Conforme "nenhum dispositivo com erro"; consulta que falhou = SemDado' {
    $itens = @(@{ Nome = 'Controlador SM'; Classe = 'Unknown'; Codigo = 28 }, @{ Nome = 'controlador sm'; Classe = 'Unknown'; Codigo = 28 }, @{ Nome = 'Controlador SM'; Classe = 'Unknown'; Codigo = 28 },
               @{ Nome = 'Adaptador Bluetooth'; Classe = 'Bluetooth'; Codigo = 22 }, @{ Nome = 'Placa X'; Classe = 'Net'; Codigo = 14 }, @{ Nome = 'Leitor Y'; Classe = 'USB'; Codigo = 45 },
               @{ Nome = 'Audio Z'; Classe = 'MEDIA'; Codigo = 99 })
    $r = ConvertTo-DispositivosEquipamento -Bruto (New-DispBrutosT -Itens $itens) -Estado $null
    $ordem = (@($r.Grupos) | ForEach-Object { $_.Nome }) -join '|'
    $nenhum = ConvertTo-DispositivosEquipamento -Bruto (New-DispBrutosT -Itens @(@{ Nome = 'Leitor'; Classe = 'USB'; Codigo = 45 })) -Estado $null
    $falhou = ConvertTo-DispositivosEquipamento -Bruto ([pscustomobject]@{ Erro = 'falha simulada'; Itens = @() }) -Estado $null
    # Hashtable (NÃO [ordered]): no OrderedDictionary, $tab[14] com inteiro é a 15ª POSIÇÃO, não a chave 14
    $tab = @{ 1 = 'Atencao'; 3 = 'Atencao'; 10 = 'Atencao'; 12 = 'Atencao'; 14 = 'Pendente'; 18 = 'Atencao'; 19 = 'Atencao'; 21 = 'Atencao'; 22 = 'Info'; 24 = 'Atencao'; 28 = 'Atencao'
        29 = 'Atencao'; 31 = 'Atencao'; 32 = 'Atencao'; 37 = 'Atencao'; 39 = 'Atencao'; 41 = 'Atencao'; 43 = 'Atencao'; 48 = 'Atencao'; 52 = 'Atencao'; 99 = 'Atencao' }
    $cRuins = @(foreach ($k in @($tab.Keys | Sort-Object)) { $x = Get-DescricaoCodigoDispositivo ([int]$k); if ($x.Nivel -cne $tab[$k] -or -not $x.Descricao -or -not $x.ProximoPasso) { "$k -> $($x.Nivel)" } })
    $a28 = @(Get-AchT $r.Achados 'Atencao' '^Controlador SM \(3x\) \[Unknown\] — driver não instalado \(código 28\)$')
    Test-TudoT ([ordered]@{ total = ($r.Total -eq 6) -and ($r.Ignorados -eq 1) -and (@($r.Grupos).Count -eq 4); ordem = ($ordem -ceq 'Audio Z|Controlador SM|Placa X|Adaptador Bluetooth')
        agrupado = ($a28.Count -eq 1) -and ($a28[0].ProximoPasso -ceq 'Instale ou atualize o driver (site do fabricante ou Windows Update) e reinicie.')
        semTabela = (Test-AchT $r.Achados 'Atencao' '^Audio Z \[MEDIA\] — código 99 \(código 99\)$'); pendente = (Test-AchT $r.Achados 'Pendente' '^Placa X \[Net\] — precisa reiniciar o computador \(código 14\)$')
        desativado = (Test-AchT $r.Achados 'Info' '^Adaptador Bluetooth \[Bluetooth\] — desativado \(código 22\)$'); semLeitor45 = ((Get-AchT $r.Achados '' 'Leitor Y').Count -eq 0)
        nenhum = ($nenhum.Total -eq 0) -and ($nenhum.Ignorados -eq 1) -and (Test-AchT $nenhum.Achados 'Conforme' '^nenhum dispositivo com erro$')
        falhou = ($falhou.Lidos -eq $false) -and (Test-AchT $falhou.Achados 'SemDado' '^dispositivos não verificados — a consulta falhou: falha simulada$'); codigos = ($cRuins.Count -eq 0) }) ($cRuins -join '; ') }

Test-Caso -Id 'D9' -Tipo Contrato 'Rede da opção 7 (a situação do inventário da 7.3.6): conectada com gateway = Conforme "rede local configurada: <tipo> com gateway (DHCP|IP fixo)", APIPA e nenhuma placa física conectada = Falha, sem gateway = Atencao, inventário não lido = SemDado com o erro; Wi-Fi conectado = Info com o sinal, sem permissão de localização = Info, consulta que falhou = SemDado; nenhum texto com IP, MAC, SSID ou nome da placa; contas: sessão e execução diferentes = Atencao, iguais = nada, uma não verificada = não comparadas' {
    $cr = { param([string]$Caso, $W = $null) ConvertTo-RedeEquipamento -Inventario $(if ($Caso) { Get-InvT $Caso } else { $null }) -Wifi $W }
    $r1 = & $cr 'Ethernet'; $r2 = & $cr 'Wifi' (Get-WifiT); $r3 = & $cr 'Apipa'; $r4 = & $cr 'SemGateway'; $r5 = & $cr 'Desconectada'; $rf = & $cr 'IpFixo'
    $r6 = ConvertTo-RedeEquipamento -Inventario ([pscustomobject]@{ Consultado = $false; Erro = 'falha simulada'; Interfaces = @() }); $r7 = & $cr ''
    $r8 = & $cr 'Ethernet' ([pscustomobject]@{ Estado = 'SemPermissao' }); $r9 = & $cr 'Ethernet' ([pscustomobject]@{ Estado = 'Falhou'; Erro = 'netsh falhou' })
    $textos = @(foreach ($r in @($r1, $r2, $r3, $r4, $r5, $rf, $r6, $r7, $r8, $r9)) { foreach ($x in @($r.Achados)) { $x.Texto; $x.ProximoPasso } })
    $c1 = ConvertTo-ContasEquipamento (New-IdentidadeT -Mesma $false); $c2 = ConvertTo-ContasEquipamento (New-IdentidadeT); $c3 = ConvertTo-ContasEquipamento (New-IdentidadeT -Mesma $false -StatusS 'NaoVerificada')
    $c4 = ConvertTo-ContasEquipamento $null; $c1a = @(Get-AchT $c1.Achados 'Atencao' '^a ferramenta roda com uma conta diferente da do usuário conectado: o Entra ID \(PRT\)')
    Test-TudoT ([ordered]@{ ethernet = ($r1.Situacao -ceq 'REDE_LOCAL_OK') -and (Test-AchT $r1.Achados 'Conforme' '^rede local configurada: Ethernet com gateway \(DHCP\)$')
        wifi = (Test-AchT $r2.Achados 'Conforme' '^rede local configurada: Wi-Fi com gateway \(DHCP\)$') -and (Test-AchT $r2.Achados 'Info' '^Wi-Fi conectado, sinal de 78%$') -and ($r2.Wifi.Ssid -ceq $Script:SsidT)
        ipFixo = (Test-AchT $rf.Achados 'Conforme' '^rede local configurada: Ethernet com gateway \(IP fixo\)$')
        apipa = (Test-AchT $r3.Achados 'Falha' '^endereço APIPA \(169\.254\.x\.x\): o DHCP não respondeu$'); semGateway = (Test-AchT $r4.Achados 'Atencao' '^a placa principal não tem gateway padrão$')
        semPlaca = (Test-AchT $r5.Achados 'Falha' '^nenhuma placa de rede física conectada$') -and (@(Get-AchT $r5.Achados 'Falha')[0].ProximoPasso -like '*A opção 15 mostra os detalhes*')
        naoLido = ($r6.Consultada -eq $false) -and ($null -eq $r6.Situacao) -and (Test-AchT $r6.Achados 'SemDado' '^rede não verificada — a leitura das interfaces falhou: falha simulada$') -and (Test-AchT $r7.Achados 'SemDado' 'sem resposta$')
        semPermissao = (Test-AchT $r8.Achados 'Info' '^Wi-Fi não lido: a localização está desligada'); wifiFalhou = (Test-AchT $r9.Achados 'SemDado' '^a consulta do Wi-Fi falhou: netsh falhou$')
        textosGenericos = ((Get-VazamentosT $textos).Count -eq 0)
        contasDiferentes = ($c1.Comparadas -eq $true) -and ($c1.Mesma -eq $false) -and ($c1a.Count -eq 1) -and ($c1a[0].ProximoPasso -like '*dsregcmd /status*') -and ($c1.ContaExecucao -ceq $Script:ContaExecT) -and ((Get-VazamentosT @($c1a[0].Texto, $c1a[0].ProximoPasso)).Count -eq 0)
        contasIguais = ($c2.Mesma -eq $true) -and (@($c2.Achados).Count -eq 0); naoComparadas = ($c3.Comparadas -eq $false) -and ($null -eq $c3.Mesma) -and (@($c3.Achados).Count -eq 0) -and ($c4.Comparadas -eq $false) -and ($null -eq $c4.ContaSessao) }) ((Get-VazamentosT $textos) -join ' | ') }

Test-Caso -Id 'D10' -Tipo Reproducao 'Entra ID pelo "dsregcmd /status": molduras e títulos fora, caracteres de controle removidos, o 1º valor de cada campo vale; junção Entra ID, híbrida, só AD e nenhuma; PRT = NO no Entra ID = Atencao com o texto exato (e "— da conta de execução, não da sessão" quando as contas diferem), YES = Conforme, ausente = SemDado, e nenhum achado de PRT fora do Entra ID; DeviceAuthStatus diferente de SUCCESS = Atencao; dsregcmd ausente, com erro ou não executado = SemDado; locatário, TenantId, DeviceId e domínio só nos campos, nunca nos textos' {
    $p = ConvertFrom-SaidaDsregcmd -Linhas @('+-------+', '| Device State |', '', '   AzureAdJoined : YES', '  AzureAdJoined : NO', '  MdmUrl : https://enrollment.manage.microsoft.com/x', ('  Tenant' + [char]7 + 'Name : Contoso'), 'linha sem campo')
    $ce = { param($D, $R = $null, [bool]$O = $false) ConvertTo-EntraEquipamento -Dsreg $D -Registro $R -OutraConta $O -AgoraUtc $Script:AgoraT }
    $e1 = & $ce (New-DsregT -Campos @{ AzureAdPrt = 'NO' }); $e2 = & $ce (New-DsregT -Campos @{ AzureAdPrt = 'NO' }) $null $true; $e3 = & $ce (New-DsregT); $e4 = & $ce (New-DsregT -Campos @{ AzureAdPrt = $null })
    $e5 = & $ce (New-DsregT -Campos @{ DomainJoined = 'YES'; DomainName = $Script:DominioT }); $e6 = & $ce (New-DsregT -Campos @{ AzureAdJoined = 'NO'; DomainJoined = 'YES'; AzureAdPrt = 'NO' })
    $e7 = & $ce (New-DsregT -Campos @{ AzureAdJoined = 'NO'; DomainJoined = 'NO'; WorkplaceJoined = 'YES' }); $e8 = & $ce (New-DsregT -Campos @{ DeviceAuthStatus = 'FAILED. Device is either disabled or deleted' })
    $e9 = & $ce (New-DsregT -Indisponivel); $e10 = & $ce (New-DsregT -Erro 'dsregcmd retornou 1'); $e11 = & $ce $null
    $e1a = @(Get-AchT $e1.Achados 'Atencao' '^PRT = NO'); $todos = @(foreach ($e in @($e1, $e2, $e3, $e4, $e5, $e6, $e7, $e8, $e9, $e10, $e11)) { foreach ($x in @($e.Achados)) { $x.Texto; $x.ProximoPasso } })
    Test-TudoT ([ordered]@{ parser = ($p['AzureAdJoined'] -ceq 'YES') -and ($p['MdmUrl'] -ceq 'https://enrollment.manage.microsoft.com/x') -and ($p['TenantName'] -ceq 'Contoso') -and -not $p.Contains('Device State') -and ($p.Count -eq 3)
        prtNo = ($e1.Juncao -ceq 'EntraID') -and ($e1a.Count -eq 1) -and ($e1a[0].Texto -ceq 'PRT = NO: o SSO do Microsoft 365 pode falhar para esta conta') -and ($e1a[0].ProximoPasso -like '*Win+L*')
        prtOutraConta = (Test-AchT $e2.Achados 'Atencao' '^PRT = NO: o SSO do Microsoft 365 pode falhar para esta conta — da conta de execução, não da sessão$') -and ($e2.PrtDaContaDeExecucao -eq $true)
        prtYes = (Test-AchT $e3.Achados 'Conforme' '^PRT presente: SSO do Microsoft 365 disponível$'); prtAusente = (Test-AchT $e4.Achados 'SemDado' '^PRT não informado pelo dsregcmd')
        hibrido = ($e5.Juncao -ceq 'Hibrido') -and (Test-AchT $e5.Achados 'Info' '^ingressado no Entra ID e no domínio AD \(híbrido\)$') -and ($e5.Dominio -ceq $Script:DominioT)
        soAD = ($e6.Juncao -ceq 'DominioAD') -and ((Get-AchT $e6.Achados '' 'PRT').Count -eq 0)
        nenhuma = ($e7.Juncao -ceq 'Nenhuma') -and (Test-AchT $e7.Achados 'Info' '^não ingressado no Entra ID nem em domínio \(grupo de trabalho\); conta corporativa registrada$')
        autenticacao = (Test-AchT $e8.Achados 'Atencao' '^o dispositivo não se autenticou no Entra ID \(DeviceAuthStatus: FAILED\. Device is either disabled or deleted\)$') -and ((Get-AchT $e3.Achados '' 'autenticou').Count -eq 0)
        ausente = ($e9.Lido -eq $false) -and ($null -eq $e9.Juncao) -and (Test-AchT $e9.Achados 'SemDado' '^Entra ID não verificado — dsregcmd\.exe não encontrado$')
        comErro = (Test-AchT $e10.Achados 'SemDado' '^Entra ID não verificado — dsregcmd retornou 1$'); naoExecutado = (Test-AchT $e11.Achados 'SemDado' '^Entra ID não verificado — dsregcmd não executado$')
        campos = ($e3.TenantNomeEntra -ceq $Script:TenantNomeT) -and ($e3.TenantIdEntra -ceq $Script:TenantIdT) -and ($e3.DeviceIdEntra -ceq $Script:DeviceIdT) -and ($e3.WindowsHello -eq $true) -and
                 ($e3.PrtAtualizadoUtc -ceq '2026-12-07T08:15:30.0000000Z') -and ($e3.AutenticacaoDispositivo -ceq 'SUCCESS') -and ($e3.Lido -eq $true)
        textosGenericos = ((Get-VazamentosT $todos).Count -eq 0) }) ((Get-VazamentosT $todos) -join ' | ') }

Test-Caso -Id 'D11' -Tipo Reproducao 'Intune (MDM): matrícula do provedor "MS DM Server" (as de outros provedores ficam fora) ou o MdmUrl = gerenciado; última sincronização OMA-DM, a mais recente entre as contas: exatamente 7 dias = Conforme e 7,1 = Atencao com o caminho de Sincronizar; sem data = SemDado; sem MDM com as matrículas LIDAS = Info "sem gerenciamento por MDM (Intune)"; matrículas NÃO lidas (Registro ausente ou erro em Enrollments) = SemDado e Mdm nulo, nunca "sem gerenciamento"; o UPN só no campo' {
    $ce = { param($D, $R) ConvertTo-EntraEquipamento -Dsreg $D -Registro $R -OutraConta $false -AgoraUtc $Script:AgoraT }
    $semUrl = New-DsregT -Campos @{ MdmUrl = $null }; $outra = New-MatriculaT -Provedor 'Microsoft Device Management' -Upn 'outro@exemplo.com'
    $i1 = & $ce $semUrl (New-RegistroT -Matriculas @(New-MatriculaT) -Omadm @(@{ Conta = 'A'; UltimoSucesso = '20261130T120000Z' }, @{ Conta = 'B'; UltimoSucesso = '20261101T120000Z' }))
    $i2 = & $ce $semUrl (New-RegistroT -Matriculas @(New-MatriculaT) -Omadm @(@{ Conta = 'A'; UltimoSucesso = '20261130T093600Z' }))
    $i3 = & $ce $semUrl (New-RegistroT -Matriculas @(New-MatriculaT)); $i4 = & $ce $semUrl (New-RegistroT -Matriculas @($outra)); $i5 = & $ce (New-DsregT) (New-RegistroT)
    $i6 = & $ce $semUrl $null; $i7 = & $ce $semUrl (New-RegistroT -Erros @('Enrollments: acesso negado (simulado)')); $i8 = & $ce $null $null
    $i2a = @(Get-AchT $i2.Achados 'Atencao' '^gerenciado pelo Intune, mas a última sincronização foi há 7 dias \(')
    $naoVerif = 'gerenciamento por MDM \(Intune\) não verificado — as matrículas do Registro não foram lidas$'
    $todos = @(foreach ($e in @($i1, $i2, $i3, $i4, $i5, $i6, $i7, $i8)) { foreach ($x in @($e.Achados)) { $x.Texto; $x.ProximoPasso } })
    Test-TudoT ([ordered]@{ seteDias = ($i1.Mdm -eq $true) -and ($i1.DiasSemSincronizar -eq 7) -and (Test-AchT $i1.Achados 'Conforme' '^gerenciado pelo Intune; última sincronização há 7 d \(') -and
                                ($i1.UltimaSincronizacaoUtc -ceq '2026-11-30T12:00:00.0000000Z') -and ($i1.UpnMatriculaIntune -ceq $Script:UpnT)
        seteVirgulaUm = ($i2a.Count -eq 1) -and ($i2a[0].ProximoPasso -like '*Sincronizar.') -and ($i2.DiasSemSincronizar -eq 7.1)
        semData = (Test-AchT $i3.Achados 'SemDado' '^gerenciado por MDM \(Intune\); data da última sincronização não informada$')
        outroProvedor = ($i4.Mdm -eq $false) -and (Test-AchT $i4.Achados 'Info' '^sem gerenciamento por MDM \(Intune\)$') -and ($null -eq $i4.UpnMatriculaIntune)
        porUrl = ($i5.Mdm -eq $true) -and (Test-AchT $i5.Achados 'SemDado' '^gerenciado por MDM \(Intune\); data da última sincronização não informada$')
        registroAusente = ($null -eq $i6.Mdm) -and (Test-AchT $i6.Achados 'SemDado' $naoVerif) -and ((Get-AchT $i6.Achados '' '^sem gerenciamento').Count -eq 0)
        enrollmentsComErro = ($null -eq $i7.Mdm) -and (Test-AchT $i7.Achados 'SemDado' $naoVerif) -and ((Get-AchT $i7.Achados '' '^sem gerenciamento').Count -eq 0)
        nadaLido = ($null -eq $i8.Mdm) -and ((Get-AchT $i8.Achados '' 'MDM').Count -eq 0); upnSoNoCampo = ((Get-VazamentosT $todos).Count -eq 0) }) ((Get-VazamentosT $todos) -join ' | ') }

Test-Caso -Id 'D12' -Tipo Reproducao 'Windows Update — política: WUServer com UseWUServer=1 = WSUS (o endereço só no campo WUServer), sem UseWUServer = a Microsoft; NoAutoUpdate=1 = Atencao; adiamentos (0 = nada), versão fixada, acesso à internet e botão escondidos, MDM (nomes vazios não contam) e "sem política" com o Registro LIDO e vazio; Registro NÃO lido = fonte NaoVerificada e SemDado, nunca "padrão" nem "sem política"' {
    $cu = { param($Pol, [string[]]$Mdm = @()) ConvertTo-WindowsUpdateEquipamento -Bruto (New-WuBrutoT) -Estado $null -Politica $Pol -PoliticaMdm $Mdm -AgoraUtc $Script:AgoraT }
    $w1 = & $cu ([pscustomobject]@{ WUServer = $Script:WsusT; UseWUServer = 1 }); $w2 = & $cu ([pscustomobject]@{ WUServer = $Script:WsusT; UseWUServer = 0 })
    $w3 = & $cu ([pscustomobject]@{ NoAutoUpdate = 1 }); $w4 = & $cu ([pscustomobject]@{ DeferFeatureUpdatesPeriodInDays = 0; DeferQualityUpdatesPeriodInDays = 7 })
    $w5 = & $cu ([pscustomobject]@{ TargetReleaseVersion = 1; TargetReleaseVersionInfo = '24H2'; ProductVersion = 'Windows 11' })
    $w6 = & $cu ([pscustomobject]@{}) @('DeferFeatureUpdatesPeriodInDays', 'ActiveHoursStart'); $w7 = & $cu ([pscustomobject]@{}) @('', ' '); $w8 = & $cu $null
    $w9 = & $cu ([pscustomobject]@{ DoNotConnectToWindowsUpdateInternetLocations = 1; SetDisableUXWUAccess = 1 })
    $todos = @(foreach ($w in @($w1, $w2, $w3, $w4, $w5, $w6, $w7, $w8, $w9)) { foreach ($x in @($w.Achados)) { $x.Texto; $x.ProximoPasso } })
    Test-TudoT ([ordered]@{ wsus = ($w1.Fonte -ceq 'WSUS') -and ($w1.WUServer -ceq $Script:WsusT) -and (Test-AchT $w1.Achados 'Info' '^atualizações por um servidor WSUS definido em política$')
        semUseWUServer = ($w2.Fonte -ceq 'PoliticaGrupo') -and (Test-AchT $w2.Achados 'Info' '^servidor WSUS na política, mas UseWUServer desligado: as atualizações vêm da Microsoft$')
        noAutoUpdate = (Test-AchT $w3.Achados 'Atencao' '^a política DESLIGA as atualizações automáticas \(NoAutoUpdate=1\)$')
        adiamentos = (Test-AchT $w4.Achados 'Info' '^adiamento das atualizações de qualidade: 7 dia\(s\)$') -and ((Get-AchT $w4.Achados '' 'de recurso').Count -eq 0)
        versaoFixada = (Test-AchT $w5.Achados 'Info' '^versão fixada pela política: Windows 11 24H2$')
        mdm = ($w6.Fonte -ceq 'MDM') -and (Test-AchT $w6.Achados 'Info' '^2 configuração\(ões\) de atualização aplicada\(s\) pelo MDM \(Intune\)$')
        mdmVazio = ($w7.Fonte -ceq 'Padrao') -and (Test-AchT $w7.Achados 'Info' '^sem política de atualização \(WSUS, adiamentos ou MDM\)$')
        naoLido = ($w8.Fonte -ceq 'NaoVerificada') -and (Test-AchT $w8.Achados 'SemDado' '^política de atualização não verificada — a leitura do Registro falhou$') -and ((Get-AchT $w8.Achados '' '^sem política').Count -eq 0)
        internetEBotao = (Test-AchT $w9.Achados 'Info' '^a política impede o acesso ao Windows Update na internet$') -and (Test-AchT $w9.Achados 'Info' '^a política esconde do usuário o botão de verificar atualizações$')
        enderecoSoNoCampo = ((Get-VazamentosT $todos).Count -eq 0) }) }

Test-Caso -Id 'D13' -Tipo Reproducao 'Windows Update — histórico nos LIMITES: última instalação há 45 dias = Conforme e 45,1 = Atencao (a mais recente entre o histórico e a data do Windows; resultado 3 também é sucesso); falhas de INSTALAÇÃO (4 ou 5) nos últimos 30 dias (30 conta, 31 não) = Atencao com o código 0x… (HResult negativo vira 0x8…), sem a resolvida depois pela mesma atualização (maiúsculas não importam), sem as de desinstalação, mais de 3 títulos = "e mais N"; busca há 7 dias = nada e há 8 = anotada; reinício exigido = Pendente; disponíveis da última busca (baixadas e críticas contadas) = Pendente, nenhuma = Conforme, os dois com a data da busca; busca que falhou ou leitura parcial = SemDado sem afirmar "nenhuma pendente"; histórico não lido = SemDado' {
    $cu = { param($B, $Est = $null) ConvertTo-WindowsUpdateEquipamento -Bruto $B -Estado $Est -Politica ([pscustomobject]@{}) -PoliticaMdm @() -AgoraUtc $Script:AgoraT }
    $u45 = & $cu (New-WuBrutoT -Hist @() -UltInstDias 45); $u451 = & $cu (New-WuBrutoT -Hist @() -UltInstDias 45.1)
    $uMax = & $cu (New-WuBrutoT -Hist @(@{ Dias = 3; Op = 1; Res = 2; HR = 0; Tit = 'KB1' }) -UltInstDias 60); $uRes3 = & $cu (New-WuBrutoT -Hist @(@{ Dias = 5; Op = 1; Res = 3; HR = 0; Tit = 'KB2' }) -UltInstDias $null)
    $hist = @(@{ Dias = 2; Op = 1; Res = 4; HR = -2145124318; Tit = 'KB-FALHA-A' }, @{ Dias = 1; Op = 1; Res = 2; HR = 0; Tit = 'kb-falha-b' }, @{ Dias = 3; Op = 1; Res = 4; HR = 0x80070643; Tit = 'KB-FALHA-B' },
              @{ Dias = 31; Op = 1; Res = 4; HR = 1; Tit = 'KB-VELHA' }, @{ Dias = 4; Op = 2; Res = 4; HR = 1; Tit = 'KB-DESINSTALA' }, @{ Dias = 5; Op = 1; Res = 5; HR = 0; Tit = 'KB-ABORTADA' },
              @{ Dias = 6; Op = 1; Res = 2; HR = 0; Tit = 'KB-FALHA-C' }, @{ Dias = 4; Op = 1; Res = 4; HR = 5; Tit = 'KB-FALHA-C' }, @{ Dias = 30; Op = 1; Res = 4; HR = 0; Tit = 'KB-30-DIAS' })
    $uF = & $cu (New-WuBrutoT -Hist $hist); $uFa = @(Get-AchT $uF.Achados 'Atencao' 'falha\(s\) de instalação')
    $b7 = & $cu (New-WuBrutoT -UltBuscaDias 7); $b8 = & $cu (New-WuBrutoT -UltBuscaDias 8); $rei = & $cu (New-WuBrutoT -Reinicio $true)
    $pend = & $cu (New-WuBrutoT -Pendentes @(@{ Titulo = 'P1'; Severidade = 'Critical'; Baixada = $true; Tipo = 1 }, @{ Titulo = 'P2'; Severidade = ''; Baixada = $false; Tipo = 1 }, @{ Titulo = 'P3'; Severidade = 'Important'; Baixada = $false; Tipo = 2 }))
    $nenhuma = & $cu (New-WuBrutoT); $ePend = & $cu (New-WuBrutoT -ErroPend 'falha simulada'); $parc = & $cu (New-WuBrutoT -PendentesNulos -Erros @('sessão do Windows Update: COM indisponível'))
    $naoLido = & $cu $null ([pscustomobject]@{ Estado = 'TempoEsgotado'; Erro = 'tempo limite' })
    # revisão 7.3.7: os textos das pendentes levam a data da última busca; a negação (busca que falhou, leitura parcial) vale para QUALQUER data
    $nenhumaTxt = '^nenhuma atualização pendente na última busca do Windows'; $emBusca = ', em ' + [regex]::Escape((Format-DataEquipamento ($Script:AgoraT.AddDays(-1))))
    Test-TudoT ([ordered]@{ quarentaECinco = ($u45.DiasSemInstalar -eq 45) -and (Test-AchT $u45.Achados 'Conforme' '^última atualização instalada há 45 d \(')
        quarentaECincoVirgulaUm = (Test-AchT $u451.Achados 'Atencao' '^nenhuma atualização instalada há 45 dias \(desde ') -and (@(Get-AchT $u451.Achados 'Atencao')[0].ProximoPasso -like '*Verificar atualizações*')
        maisRecente = ($uMax.DiasSemInstalar -eq 3); resultado3 = ($uRes3.DiasSemInstalar -eq 5)
        falhas = ($uF.FalhasRecentes -eq 4) -and ($uFa.Count -eq 1) -and ($uFa[0].Texto -ceq '4 falha(s) de instalação nos últimos 30 dias: KB-FALHA-A (0x80240022); KB-ABORTADA; KB-FALHA-C (0x00000005) e mais 1')
        titulos = ((@($uF.FalhasTitulos) -join '|') -ceq 'KB-FALHA-A (0x80240022)|KB-ABORTADA|KB-FALHA-C (0x00000005)|KB-30-DIAS')
        busca7 = ((Get-AchT $b7.Achados '' '^a última busca').Count -eq 0); busca8 = (Test-AchT $b8.Achados 'Info' '^a última busca por atualizações foi há 8 dias \(')
        reinicio = (Test-AchT $rei.Achados 'Pendente' '^o Windows Update aguarda um reinício para concluir a instalação$')
        pendentes = ($pend.Pendentes -eq 3) -and ($pend.PendentesBaixadas -eq 1) -and ($pend.PendentesCriticas -eq 2) -and
                    (Test-AchT $pend.Achados 'Pendente' ('^3 atualização\(ões\) disponível\(is\) e não instalada\(s\) na última busca do Windows' + $emBusca + ' \(1 já baixada\(s\); 2 crítica\(s\) ou importante\(s\)\)$'))
        nenhuma = (Test-AchT $nenhuma.Achados 'Conforme' ($nenhumaTxt + $emBusca + '$')) -and ($nenhuma.Pendentes -eq 0)
        buscaFalhou = (Test-AchT $ePend.Achados 'SemDado' '^atualizações disponíveis não verificadas — falha simulada$') -and ((Get-AchT $ePend.Achados '' $nenhumaTxt).Count -eq 0)
        parcial = ((Get-AchT $parc.Achados '' $nenhumaTxt).Count -eq 0) -and ($null -eq $parc.Pendentes) -and (Test-AchT $parc.Achados 'SemDado' '^leitura parcial do Windows Update: sessão do Windows Update: COM indisponível$')
        naoLido = ($naoLido.Lido -eq $false) -and (Test-AchT $naoLido.Achados 'SemDado' '^histórico do Windows Update não verificado — tempo limite esgotado$') -and ((Get-AchT $naoLido.Achados 'Conforme').Count -eq 0) }) }

Test-Caso -Id 'D14' -Tipo Contrato 'Espaço do sistema (só contagem): pasta contada inteira, inexistente ("não existe"), não lida ("não lido: …") e contada em parte (tempo limite, pastas sem acesso, links não seguidos) = "pelo menos"; total = soma das existentes, "pelo menos" se alguma ficou em parte; Windows.old com o passo dos 10 dias; achados só Info, com a Limpeza de Disco em TEXTO; fonte não lida = SemDado' {
    $s1 = ConvertTo-EspacoEquipamento -Bruto (New-EspacoBrutoT) -Estado $null
    $s2 = ConvertTo-EspacoEquipamento -Bruto (New-EspacoBrutoT -Itens @(@{ Nome = 'Cache do Windows Update'; Existe = $true; Bytes = 100MB; Arquivos = 10; Completo = $false; TempoEsgotado = $true },
            @{ Nome = 'Relatórios de erro (WER)'; Existe = $true; Bytes = 1MB; Arquivos = 2; Completo = $false; Negados = 2; Links = 1 }, @{ Nome = 'Lixeira'; Existe = $false; Erro = 'acesso negado (simulado)'; Completo = $false },
            @{ Nome = 'Windows.old'; Existe = $true; Bytes = 5GB; Arquivos = 1000 })) -Estado $null
    $s3 = ConvertTo-EspacoEquipamento -Bruto $null -Estado ([pscustomobject]@{ Estado = 'SemPrivilegio'; Erro = 'Acesso negado' })
    $tot1 = [long](1.5GB + 20MB + 300MB); $tot2 = [long](100MB + 1MB + 5GB)
    $total1 = @(Get-AchT $s1.Achados 'Info' '^total estimado nestas pastas: ')
    Test-TudoT ([ordered]@{ total = ($s1.TotalBytes -eq $tot1) -and ($s1.Parcial -eq $false) -and ($total1.Count -eq 1) -and ($total1[0].Texto -ceq ('total estimado nestas pastas: ' + (Format-Bytes $tot1))) -and ($total1[0].ProximoPasso -like '*cleanmgr*Nada é apagado*')
        naoExiste = ((@($s1.Itens) | Where-Object { $_.Nome -eq 'Windows.old' }).Texto -ceq 'não existe'); soInfo = (@($s1.Achados).Count -eq 5) -and ((Get-AchT $s1.Achados 'Info').Count -eq 5)
        parcial = ($s2.Parcial -eq $true) -and ($s2.TotalBytes -eq $tot2) -and (Test-AchT $s2.Achados 'Info' ('^total estimado nestas pastas: pelo menos ' + [regex]::Escape((Format-Bytes $tot2)) + '$'))
        tempo = ($s2.Itens[0].Texto -cmatch '^pelo menos .+ em 10 arquivo\(s\) — contagem interrompida pelo tempo limite$')
        semAcessoELinks = ($s2.Itens[1].Texto -cmatch ' — 2 pasta\(s\) sem acesso \(execute como administrador\); 1 link\(s\) não seguido\(s\)$')
        naoLido = ($s2.Itens[2].Texto -ceq 'não lido: acesso negado (simulado)'); windowsOld = (@(Get-AchT $s2.Achados 'Info' '^Windows\.old: ')[0].ProximoPasso -like '*10 dias*')
        fonte = ($s3.Lido -eq $false) -and (Test-AchT $s3.Achados 'SemDado' '^espaço do sistema não verificado — exige administrador$') }) }

Test-Caso -Id 'D15' -Tipo Contrato 'Resumo: contagem por nível; nível geral = o mais grave; texto "N falha(s) · N aviso(s) · N pendente(s) · N não verificado(s)" só com os presentes (Atencao = [AVISO] na tela, revisão 7.3.7); "nada a corrigir" sem nenhum deles (nível Conforme ou Info); prioritários = Falha, Atencao e Pendente, nessa ordem, mantendo a ordem de chegada dentro do nível; nulos ignorados' {
    $a = { param($N, $T) New-AchadoEquipamento 'X' $N $T }
    $r = Get-ResumoEquipamento -Achados @((& $a 'Atencao' 'A1'), (& $a 'Pendente' 'P1'), (& $a 'Falha' 'F1'), (& $a 'SemDado' 'S1'), (& $a 'Conforme' 'C1'), (& $a 'Info' 'I1'), (& $a 'Atencao' 'A2'), $null)
    $r2 = Get-ResumoEquipamento -Achados @((& $a 'Conforme' 'C1'), (& $a 'Info' 'I1')); $r3 = Get-ResumoEquipamento -Achados @(); $r4 = Get-ResumoEquipamento -Achados @((& $a 'SemDado' 'S1'))
    Test-TudoT ([ordered]@{ nivel = ($r.Nivel -ceq 'Falha'); texto = ($r.Texto -ceq '1 falha(s) · 2 aviso(s) · 1 pendente(s) · 1 não verificado(s)')
        prioritarios = ((@($r.Prioritarios) | ForEach-Object { $_.Texto }) -join ',') -ceq 'F1,A1,A2,P1'; contagens = ($r.Contagens.Conforme -eq 1) -and ($r.Contagens.Info -eq 1) -and ($r.Contagens.Atencao -eq 2)
        soConforme = ($r2.Nivel -ceq 'Conforme') -and ($r2.Texto -ceq 'nada a corrigir') -and (@($r2.Prioritarios).Count -eq 0); vazio = ($r3.Nivel -ceq 'Info') -and ($r3.Texto -ceq 'nada a corrigir')
        soSemDado = ($r4.Nivel -ceq 'SemDado') -and ($r4.Texto -ceq '1 não verificado(s)') }) }

Test-Caso -Id 'D16' -Tipo Positivo 'Modelo de um computador FICTÍCIO completo: versão 1, coletado no "agora" recebido (UTC), modo e segundos; as cinco fontes Consultadas; o resumo conta TODOS os achados das áreas; contas diferentes levam "da conta de execução" ao PRT; UEFI recusado chega à ficha; rede Wi-Fi com o SSID só no campo' {
    $m = New-ModeloT -Dsreg (New-DsregT -Campos @{ AzureAdPrt = 'NO' }) -Identidade (New-IdentidadeT -Mesma $false) -Uefi 'BloqueadoFirmware'
    $todos = Get-TodosAchadosT $m; $c = $m.Resumo.Contagens
    $soma = [int]$c.Falha + [int]$c.Atencao + [int]$c.Pendente + [int]$c.SemDado + [int]$c.Conforme + [int]$c.Info
    $fontes = @($m.Fontes.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value.Estado)" }) -join ','
    Test-TudoT ([ordered]@{ cabecalho = ($m.Versao -eq 1) -and ($m.ColetadoEmUtc -ceq '2026-12-07T12:00:00.0000000Z') -and ($m.Modo -ceq 'Sequencial') -and ($m.Segundos -eq 4.2)
        fontes = ($fontes -ceq 'Ficha=Consultada,Discos=Consultada,Dispositivos=Consultada,WindowsUpdate=Consultada,Espaco=Consultada'); resumoCompleto = ($soma -eq $todos.Count) -and ($todos.Count -ge 15)
        prtDaExecucao = (Test-AchT $m.Entra.Achados 'Atencao' 'da conta de execução, não da sessão$') -and (Test-AchT $m.Contas.Achados 'Atencao')
        uefi = (Test-AchT $m.Ficha.Achados 'Atencao' 'certificados UEFI$'); rede = ($m.Rede.Situacao -ceq 'REDE_LOCAL_OK') -and ($m.Rede.Wifi.Ssid -ceq $Script:SsidT)
        nivel = ($m.Resumo.Nivel -ceq 'Atencao') }) $fontes }

Test-Caso -Id 'D17' -Tipo Reproducao 'Modelo com TODAS as leituras perdidas (nenhum bloco, Registro, reinício, dsregcmd, rede nem identidade): cada área diz "não verificado" (11 SemDado) e NENHUM Conforme nem "sem …"/"nenhum …" é afirmado (sem MDM, sem política, sem bateria, nenhum pendente, nenhum dispositivo com erro); as fontes ficam Falhou; tempo limite e falta de privilégio dizem o motivo' {
    $m = Get-ModeloEquipamento -AgoraUtc $Script:AgoraT
    $todos = Get-TodosAchadosT $m; $sd = @(Get-AchT $todos 'SemDado')
    $afirma = @($todos | Where-Object { "$($_.Texto)" -cmatch '^(sem |nenhum|nada )' })
    $m2 = Get-ModeloEquipamento -Leituras (New-LeiturasT -Erros @{ Ficha = 'tempo limite de 15 s esgotado'; Discos = 'Acesso negado' }) -AgoraUtc $Script:AgoraT
    Test-TudoT ([ordered]@{ semDado = ($sd.Count -eq 11) -and ($m.Resumo.Contagens.SemDado -eq 11) -and ($m.Resumo.Texto -ceq '11 não verificado(s)') -and ($m.Resumo.Nivel -ceq 'SemDado')
        nenhumConforme = ((Get-AchT $todos 'Conforme').Count -eq 0); nadaAfirmado = ($afirma.Count -eq 0)
        fontes = (@($m.Fontes.PSObject.Properties | Where-Object { $_.Value.Estado -ne 'Falhou' }).Count -eq 0) -and ($null -eq $m.Modo)
        motivos = (Test-AchT $m2.Ficha.Achados 'SemDado' '^ficha do equipamento não verificado — tempo limite esgotado$') -and (Test-AchT $m2.Discos.Achados 'SemDado' '^discos físicos não verificado — exige administrador$')
        bateria = ($null -eq $m.Ficha.Bateria); mdm = ($null -eq $m.Entra.Mdm); politica = ($m.WindowsUpdate.Fonte -ceq 'NaoVerificada') }) ((@($afirma) | ForEach-Object { $_.Texto }) -join ' | ') }
}

# =============================================================================
#  L — LEITURAS COM DUBLÊS (27)
# =============================================================================
# fixturas das LEITURAS com dublês (Registro e CIM simulados): usadas pelos grupos L e V (a reprodução da revisão 7.3.7 roda só com -Grupos V)
$Script:ChCV = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'; $Script:ChEnr = 'HKLM:\SOFTWARE\Microsoft\Enrollments'; $Script:ChOma = 'HKLM:\SOFTWARE\Microsoft\Provisioning\OMADM\Accounts'
function ConvertTo-PsPathT { param([string]$C) 'Microsoft.PowerShell.Core\Registry::' + ($C -replace '^HKLM:', 'HKEY_LOCAL_MACHINE') }
function Get-ChavesRegistroT {
    [ordered]@{
        $Script:ChCV = [ordered]@{ ProductName = 'Windows 10 Pro'; EditionID = 'Professional'; DisplayVersion = '24H2'; ReleaseId = '2009'; CurrentBuild = '26100'; UBR = 2605; PSPath = 'x' }
        'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' = [ordered]@{ HiberbootEnabled = 1 }
        'HKLM:\SYSTEM\CurrentControlSet\Control\Power' = [ordered]@{ HibernateEnabled = 1 }
        'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' = [ordered]@{ WUServer = $Script:WsusT; WUStatusServer = $Script:WsusT; DeferQualityUpdatesPeriodInDays = 7; ValorDesconhecido = 'x' }
        'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' = [ordered]@{ UseWUServer = 1; NoAutoUpdate = 0; AUOptions = 4; Outro = 1 }
        'HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Update' = [ordered]@{ PSPath = 'x'; DeferFeatureUpdatesPeriodInDays = 30; DeferFeatureUpdatesPeriodInDays_ProviderSet = 1
                                                                                  DeferFeatureUpdatesPeriodInDays_WinningProvider = 'G'; ActiveHoursStart = 8 }
        ((ConvertTo-PsPathT $Script:ChEnr) + '\{E1}') = [ordered]@{ ProviderID = 'MS DM Server'; EnrollmentState = 1; UPN = $Script:UpnT; EnrollmentType = 6 }
        ((ConvertTo-PsPathT $Script:ChEnr) + '\Status') = [ordered]@{ Algo = 1 }
        ((ConvertTo-PsPathT $Script:ChOma) + '\{ACC1}\Protected\ConnInfo') = [ordered]@{ ServerLastSuccessTime = '20261206T120000Z'; ServerLastAccessTime = '20261206T120500Z' }
    } }
function Set-RegistroSimuladoT { param([System.Collections.IDictionary]$Chaves, [hashtable]$Filhos = @{}, [string[]]$Falhas = @(), [string[]]$FalhasFilhos = @())
    $Script:RegChavesT = $Chaves; $Script:RegFilhosT = $Filhos; $Script:RegFalhasT = @($Falhas); $Script:RegFalhasFilhosT = @($FalhasFilhos); $Script:RegLidosT = New-Object System.Collections.ArrayList
    $Script:RegForaT = New-Object System.Collections.ArrayList
    Use-Original 'Read-RegistroEquipamento'
    Set-Mock 'Test-Path' { [CmdletBinding()] param([string]$LiteralPath, [string]$Path) $c = if ($LiteralPath) { $LiteralPath } else { $Path }
        if ($c -notlike 'HKLM:\*' -and $c -notlike 'Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\*') { [void]$Script:RegForaT.Add($c); return $false }
        return ($Script:RegChavesT.Contains($c) -or $Script:RegFilhosT.ContainsKey($c) -or ($Script:RegFalhasT -contains $c)) }
    Set-Mock 'Get-ItemProperty' { [CmdletBinding()] param([string]$LiteralPath, [string]$Path, [string[]]$Name) $c = if ($LiteralPath) { $LiteralPath } else { $Path }; [void]$Script:RegLidosT.Add($c)
        if ($Script:RegFalhasT -contains $c) { throw (New-Object System.UnauthorizedAccessException 'acesso negado (simulado)') }
        if (-not $Script:RegChavesT.Contains($c)) { throw ('chave inexistente: ' + $c) }
        [pscustomobject]$Script:RegChavesT[$c] }
    Set-Mock 'Get-ChildItem' { [CmdletBinding()] param([string]$LiteralPath, [string]$Path) $c = if ($LiteralPath) { $LiteralPath } else { $Path }; [void]$Script:RegLidosT.Add('GCI:' + $c)
        if ($Script:RegFalhasFilhosT -contains $c) { throw (New-Object System.UnauthorizedAccessException 'acesso negado (simulado)') }
        @(foreach ($n in @($Script:RegFilhosT[$c])) { if ($n) { [pscustomobject]@{ PSChildName = $n; PSPath = ((ConvertTo-PsPathT $c) + '\' + $n) } } }) }
}
$Script:FilhosRegT = @{ $Script:ChEnr = @('{E1}', 'Status'); $Script:ChOma = @('{ACC1}', '{ACC2}') }
function Set-CimSimuladoT { param([hashtable]$Classes, [string[]]$Falhas = @())
    $Script:CimT = $Classes; $Script:CimFalhasT = @($Falhas); $Script:CimPedidosT = New-Object System.Collections.ArrayList
    Set-Mock 'Get-CimInstance' { [CmdletBinding()] param([string]$ClassName, [string]$Namespace = 'root/cimv2', [string]$Filter, [string[]]$Property, [uint32]$OperationTimeoutSec)
        [void]$Script:CimPedidosT.Add([pscustomobject]@{ Classe = $ClassName; Ns = $Namespace; Filtro = $Filter; Props = @($Property); Prazo = $OperationTimeoutSec; TemPrazo = $PSBoundParameters.ContainsKey('OperationTimeoutSec') })
        if ($Script:CimFalhasT -contains $ClassName) { throw ('falha simulada em {0}' -f $ClassName) }
        @(@($Script:CimT[$ClassName]) | Where-Object { $_ } | ForEach-Object { [pscustomobject]$_ }) }
}
$Script:BootLocalT = $Script:AgoraT.AddHours(-30).ToLocalTime(); $Script:BiosLocalT = [datetime]::SpecifyKind([datetime]'2025-03-01T00:00:00', 'Local')
function Get-ClassesFichaT { param([switch]$SemBateria)
    @{ Win32_ComputerSystem = @(@{ Manufacturer = ' Fabricante Fictício '; Model = 'Modelo X1'; SystemFamily = 'Linha Y'; TotalPhysicalMemory = [uint64](16GB - 300MB) })
       Win32_BIOS = @(@{ SerialNumber = $Script:SerieT; SMBIOSBIOSVersion = 'F.20'; Manufacturer = 'BIOS Inc.'; ReleaseDate = $Script:BiosLocalT })
       Win32_SystemEnclosure = @(@{ SerialNumber = 'CHS-1'; ChassisTypes = @([uint16]10) })
       Win32_OperatingSystem = @(@{ Caption = 'Microsoft Windows 11 Pro'; Version = '10.0.26100'; BuildNumber = '26100'; LastBootUpTime = $Script:BootLocalT; InstallDate = [datetime]::SpecifyKind([datetime]'1601-01-01T00:00:00', 'Local') })
       Win32_Processor = @(@{ Name = ' CPU Fictícia '; NumberOfCores = 8; NumberOfLogicalProcessors = 16; MaxClockSpeed = 3000 })
       Win32_PhysicalMemory = @(@{ DeviceLocator = 'DIMM A'; BankLabel = 'BANK 0'; Capacity = [uint64]8GB; ConfiguredClockSpeed = 0; Speed = 3200; SMBIOSMemoryType = 26; Manufacturer = 'M' },
                                @{ DeviceLocator = 'DIMM B'; BankLabel = 'BANK 1'; Capacity = [uint64]8GB; ConfiguredClockSpeed = 2933; Speed = 3200; SMBIOSMemoryType = 26; Manufacturer = 'M' })
       Win32_PhysicalMemoryArray = @(@{ Use = 3; MemoryDevices = 4 }, @{ Use = 6; MemoryDevices = 2 })
       Win32_LogicalDisk = @(@{ DeviceID = 'C:'; DriveType = 3; Size = [uint64]500GB; FreeSpace = [uint64]200GB; FileSystem = 'NTFS' }, @{ DeviceID = 'E:'; DriveType = 2; Size = [uint64]32GB; FreeSpace = [uint64]1GB; FileSystem = 'FAT32' },
                             @{ DeviceID = 'Z:'; DriveType = 4; Size = [uint64]1TB; FreeSpace = [uint64]1GB; FileSystem = 'NTFS' })
       Win32_Battery = $(if ($SemBateria) { @() } else { @(@{ EstimatedChargeRemaining = 87; BatteryStatus = 2 }) })
       BatteryStaticData = @(@{ DesignedCapacity = 50000 }); BatteryFullChargedCapacity = @(@{ FullChargedCapacity = 41000 }) } }

if (Test-Grupo 'L') {
Write-Host ''; Write-Host '=== L — LEITURAS: REGISTRO, DSREGCMD, EXECUÇÃO DOS BLOCOS E OS BLOCOS COM CIM/STORAGE/COM SIMULADOS ===' -ForegroundColor Cyan

Test-Caso -Id 'L1' -Tipo Positivo 'Read-RegistroEquipamento com o Registro SIMULADO: versão (DisplayVersion, build, UBR), Inicialização Rápida e hibernação, política do Windows Update só com os nomes conhecidos (desconhecidos fora), AU (UseWUServer, NoAutoUpdate, AUOptions), as configurações do MDM sem PS*, *_ProviderSet e *_WinningProvider, matrículas COM provedor (as subchaves técnicas ficam fora) e a sincronização OMA-DM das contas que têm ConnInfo; só HKLM lido; nada gravado (guardas)' {
    Reset-CenarioE; Set-RegistroSimuladoT -Chaves (Get-ChavesRegistroT) -Filhos $Script:FilhosRegT
    $r = Read-RegistroEquipamento
    $pol = @($r.PoliticaWU.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object) -join ','
    $mdm = @($r.PoliticaWUMdm | Sort-Object) -join ','
    $lidas = @($Script:RegLidosT | Sort-Object -Unique)
    Test-TudoT ([ordered]@{ versao = ($r.Versao.Lida -eq $true) -and ($r.Versao.VersaoRecurso -ceq '24H2') -and ($r.Versao.Build -ceq '26100') -and ($r.Versao.Ubr -eq 2605) -and ($r.Versao.Produto -ceq 'Windows 10 Pro')
        rapida = ($r.InicializacaoRapida.HiberbootEnabled -eq 1) -and ($r.InicializacaoRapida.HibernateEnabled -eq 1) -and ($r.InicializacaoRapida.Lida -eq $true)
        politica = ($pol -ceq 'AUOptions,DeferQualityUpdatesPeriodInDays,NoAutoUpdate,UseWUServer,WUServer,WUStatusServer') -and ($r.PoliticaWU.WUServer -ceq $Script:WsusT)
        mdm = ($mdm -ceq 'ActiveHoursStart,DeferFeatureUpdatesPeriodInDays')
        matriculas = (@($r.Matriculas).Count -eq 1) -and ($r.Matriculas[0].Id -ceq '{E1}') -and ($r.Matriculas[0].Provedor -ceq 'MS DM Server') -and ($r.Matriculas[0].UpnMatriculaIntune -ceq $Script:UpnT) -and ($r.Matriculas[0].Estado -eq 1) -and ($r.Matriculas[0].Tipo -eq 6)
        omadm = (@($r.Omadm).Count -eq 1) -and ($r.Omadm[0].Conta -ceq '{ACC1}') -and ($r.Omadm[0].UltimoSucesso -ceq '20261206T120000Z')
        semErros = (@($r.Erros).Count -eq 0); soHKLM = ($Script:RegForaT.Count -eq 0) -and (@($lidas | Where-Object { $_ -notmatch '^(GCI:)?(HKLM:\\|Microsoft\.PowerShell\.Core\\Registry::HKEY_LOCAL_MACHINE\\)' }).Count -eq 0)
        chavesLidas = (@($lidas | Where-Object { $_ -like 'GCI:*' }).Count -eq 2) }) ("política: $pol | mdm: $mdm") }

Test-Caso -Id 'L2' -Tipo Reproducao 'Read-RegistroEquipamento com FALHAS e chaves AUSENTES: a chave que falha vai para Erros (com o caminho) e o resto continua lido; Enrollments que falha = "Enrollments: …" (e a decisão diz "MDM não verificado", nunca "sem gerenciamento"); chaves ausentes NÃO são erro (política vazia, sem matrículas, versão e Inicialização Rápida não lidas)' {
    Reset-CenarioE; Set-RegistroSimuladoT -Chaves (Get-ChavesRegistroT) -Filhos $Script:FilhosRegT -Falhas @($Script:ChCV) -FalhasFilhos @($Script:ChEnr)
    $r = Read-RegistroEquipamento
    $e = ConvertTo-EntraEquipamento -Dsreg (New-DsregT -Campos @{ MdmUrl = $null }) -Registro $r -AgoraUtc $Script:AgoraT
    Reset-CenarioE; Set-RegistroSimuladoT -Chaves ([ordered]@{})
    $v = Read-RegistroEquipamento
    Test-TudoT ([ordered]@{ erroVersao = (@($r.Erros | Where-Object { $_ -ceq ($Script:ChCV + ': acesso negado (simulado)') }).Count -eq 1) -and ($r.Versao.Lida -eq $false)
        erroEnrollments = (@($r.Erros | Where-Object { $_ -ceq 'Enrollments: acesso negado (simulado)' }).Count -eq 1) -and (@($r.Matriculas).Count -eq 0)
        restoLido = ($r.InicializacaoRapida.Lida -eq $true) -and ($r.PoliticaWU.WUServer -ceq $Script:WsusT) -and (@($r.Omadm).Count -eq 1)
        decisaoMdm = ($null -eq $e.Mdm) -and (Test-AchT $e.Achados 'SemDado' 'não verificado — as matrículas do Registro não foram lidas$')
        ausentes = (@($v.Erros).Count -eq 0) -and (@($v.PoliticaWU.PSObject.Properties).Count -eq 0) -and (@($v.PoliticaWUMdm).Count -eq 0) -and (@($v.Matriculas).Count -eq 0) -and
                   (@($v.Omadm).Count -eq 0) -and ($v.Versao.Lida -eq $false) -and ($v.InicializacaoRapida.Lida -eq $false) }) ((@($r.Erros) + @($v.Erros)) -join ' | ') }

Test-Caso -Id 'L3' -Tipo Contrato 'Read-EntraDsregcmd: sem o executável = Disponivel falso e NADA roda; com ele, Invoke-NativeCommand UMA vez com "dsregcmd.exe" e EXATAMENTE "/status" (nunca /join, /leave, /refreshprt); código diferente de 0 = "dsregcmd retornou N"; erro de inicialização vira o Erro; as linhas passam' {
    Reset-CenarioE; Use-Original 'Read-EntraDsregcmd'
    Set-Mock 'Test-ComandoDisponivel' { param([string]$Nome) Add-Chamada ('TCD:{0}' -f $Nome); $Script:DsDispT }
    Set-Mock 'Invoke-NativeCommand' { param([string]$Arquivo, [string[]]$Argumentos) Add-Chamada ('NAT:{0}|{1}' -f $Arquivo, (@($Argumentos) -join ' ')); $Script:NatT }
    $Script:DsDispT = $false; $a = Read-EntraDsregcmd; $natA = Get-Chamadas 'NAT:*'
    $Script:DsDispT = $true; $Script:NatT = [pscustomobject]@{ Codigo = 0; Linhas = @((New-DsregT).Linhas); Sucesso = $true; ErroInicializacao = $null }; Clear-Chamadas; $b = Read-EntraDsregcmd
    $natB = @($Script:Chamadas | Where-Object { $_ -like 'NAT:*' })
    $Script:NatT = [pscustomobject]@{ Codigo = 1; Linhas = @(); Sucesso = $false; ErroInicializacao = $null }; $c = Read-EntraDsregcmd
    $Script:NatT = [pscustomobject]@{ Codigo = $null; Linhas = @(); Sucesso = $false; ErroInicializacao = 'arquivo bloqueado (simulado)' }; $d = Read-EntraDsregcmd
    Test-TudoT ([ordered]@{ semExecutavel = ($a.Disponivel -eq $false) -and ($a.Erro -ceq 'dsregcmd.exe não encontrado') -and ($natA -eq 0) -and ((Get-Chamadas 'TCD:dsregcmd.exe') -ge 1)
        soStatus = ($natB.Count -eq 1) -and ($natB[0] -ceq 'NAT:dsregcmd.exe|/status'); lido = ($b.Disponivel -eq $true) -and ($null -eq $b.Erro) -and (@($b.Linhas).Count -eq @((New-DsregT).Linhas).Count) -and ($b.Codigo -eq 0)
        codigo = ($c.Erro -ceq 'dsregcmd retornou 1'); inicializacao = ($d.Erro -ceq 'arquivo bloqueado (simulado)') }) }

function Set-BlocosSimuladosT { param([bool]$Paralelo = $false, [hashtable]$Saidas = @{}, [hashtable]$Erros = @{}, [string[]]$Omitir = @())
    $Script:BlParT = $Paralelo; $Script:BlSaidasT = $Saidas; $Script:BlErrosT = $Erros; $Script:BlOmitirT = @($Omitir); $Script:BlChamadasT = New-Object System.Collections.ArrayList
    Use-Original 'Invoke-LeiturasEquipamento'
    Set-Mock 'Test-ColetaParalelaAtiva' { $Script:BlParT }
    Set-Mock 'Invoke-BlocoParalelo' { param([scriptblock]$Bloco, [object[]]$Itens = @(), [object[]]$ArgumentosExtras = @(), [int]$TimeoutSeg = 15, [int]$Limite = 8, [switch]$Sequencial)
        [void]$Script:BlChamadasT.Add([pscustomobject]@{ Bloco = $Bloco; Itens = @($Itens); Timeout = $TimeoutSeg; Limite = $Limite; Sequencial = [bool]$Sequencial })
        @(foreach ($i in @($Itens)) { if ($Script:BlOmitirT -contains $i.Nome) { continue }
            [pscustomobject]@{ Item = $i; Saida = @(if ($Script:BlSaidasT.ContainsKey($i.Nome)) { $Script:BlSaidasT[$i.Nome] }); Erro = $(if ($Script:BlErrosT.ContainsKey($i.Nome)) { $Script:BlErrosT[$i.Nome] } else { $null }) } }) }
}
$Script:NomesFontesT = 'Ficha,Discos,Dispositivos,WindowsUpdate,Espaco'

Test-Caso -Id 'L4' -Tipo Contrato 'Execução SEQUENCIAL (sem a coleta paralela): Invoke-BlocoParalelo uma vez por fonte, -Sequencial, cada uma com o SEU prazo (15, 20, 15, 30 e 20 s), na ordem; o bloco de cada item é o texto de Get-BlocoLeituraEquipamento; o espaço recebe as pastas como UM argumento e o prazo; saídas e erros passam por fonte; fonte sem resposta = "sem resposta do bloco"; -Fontes escolhe as fontes' {
    Reset-CenarioE; $alvos = @([pscustomobject]@{ Nome = 'Lixeira'; Caminho = 'X:\a' }, [pscustomobject]@{ Nome = 'Windows.old'; Caminho = 'X:\b' })
    Set-BlocosSimuladosT -Saidas @{ Ficha = [pscustomobject]@{ F = 1 }; Discos = [pscustomobject]@{ D = 1 } } -Erros @{ Dispositivos = 'tempo limite de 15 s esgotado' } -Omitir @('Espaco')
    $r = Invoke-LeiturasEquipamento -AlvosEspaco $alvos; $ch = @($Script:BlChamadasT)
    $esp = @($ch | Where-Object { $_.Itens[0].Nome -eq 'Espaco' }) | Select-Object -First 1; $fic = @($ch | Where-Object { $_.Itens[0].Nome -eq 'Ficha' }) | Select-Object -First 1
    $textosOk = @(foreach ($c in $ch) { $i = $c.Itens[0]; $i.Texto -ceq (Get-BlocoLeituraEquipamento -Fonte $i.Nome).ToString() })
    Reset-CenarioE; Set-BlocosSimuladosT; $r2 = Invoke-LeiturasEquipamento -Fontes @('Discos', 'Espaco')
    Test-TudoT ([ordered]@{ modo = ($r.Modo -ceq 'Sequencial'); cincoChamadas = ($ch.Count -eq 5) -and (@($ch | Where-Object { -not $_.Sequencial -or @($_.Itens).Count -ne 1 }).Count -eq 0)
        prazos = ((@($ch | ForEach-Object { '{0}:{1}' -f $_.Itens[0].Nome, $_.Timeout }) -join ',') -ceq 'Ficha:15,Discos:20,Dispositivos:15,WindowsUpdate:30,Espaco:20')
        textos = ($textosOk.Count -eq 5) -and (@($textosOk | Where-Object { -not $_ }).Count -eq 0)
        argumentos = (@($esp.Itens[0].Argumentos).Count -eq 2) -and (@($esp.Itens[0].Argumentos[0]).Count -eq 2) -and ($esp.Itens[0].Argumentos[1] -eq 20) -and (@($fic.Itens[0].Argumentos).Count -eq 1) -and ($fic.Itens[0].Argumentos[0] -eq 15)
        ordem = ((@($r.Resultados.Keys) -join ',') -ceq $Script:NomesFontesT); saida = ($r.Resultados['Ficha'].Saida.F -eq 1) -and ($null -eq $r.Resultados['Ficha'].Erro) -and ($r.Resultados['Ficha'].Prazo -eq 15)
        erro = ($null -eq $r.Resultados['Dispositivos'].Saida) -and ($r.Resultados['Dispositivos'].Erro -ceq 'tempo limite de 15 s esgotado')
        semResposta = ($r.Resultados['Espaco'].Erro -ceq 'sem resposta do bloco') -and ($null -eq $r.Resultados['Espaco'].Saida)
        fontes = ((@($r2.Resultados.Keys) -join ',') -ceq 'Discos,Espaco') -and ($Script:BlChamadasT.Count -eq 2) }) }

Test-Caso -Id 'L5' -Tipo Contrato 'Execução PARALELA (coleta paralela ativa): UMA chamada com as cinco fontes, prazo = o maior (30 s) e limite = 5, sem -Sequencial; modo "Paralelo"; o item que não respondeu no prazo vira "tempo limite" e a decisão faz dele TempoEsgotado ("não verificado — tempo limite esgotado")' {
    Reset-CenarioE; Set-BlocosSimuladosT -Paralelo $true -Saidas @{ Ficha = (New-FichaBrutaT) } -Erros @{ WindowsUpdate = 'tempo limite de 30 s esgotado (execução paralela)' }
    $r = Invoke-LeiturasEquipamento; $c = @($Script:BlChamadasT)
    $m = Get-ModeloEquipamento -Leituras $r -AgoraUtc $Script:AgoraT
    Test-TudoT ([ordered]@{ umaChamada = ($c.Count -eq 1) -and (@($c[0].Itens).Count -eq 5) -and ($c[0].Timeout -eq 30) -and ($c[0].Limite -eq 5) -and -not $c[0].Sequencial; modo = ($r.Modo -ceq 'Paralelo')
        tempoLimite = ($m.Fontes.WindowsUpdate.Estado -ceq 'TempoEsgotado') -and (Test-AchT $m.WindowsUpdate.Achados 'SemDado' '^histórico do Windows Update não verificado — tempo limite esgotado$')
        fichaLida = ($m.Fontes.Ficha.Estado -ceq 'Consultada') -and ($m.Ficha.Lida -eq $true) }) }

function New-ArvoreEspacoT {
    $b = Join-Path $Script:H.TmpBase 'espaco'
    if ([IO.Directory]::Exists($b)) { foreach ($j in @((Join-Path $b 'A\link'), (Join-Path $b 'C'))) { if ([IO.Directory]::Exists($j)) { [IO.Directory]::Delete($j) } }; [IO.Directory]::Delete($b, $true) }
    foreach ($p in @('A\sub', 'B')) { $null = [IO.Directory]::CreateDirectory((Join-Path $b $p)) }
    [IO.File]::WriteAllBytes((Join-Path $b 'A\a1.bin'), (New-Object byte[] 10)); [IO.File]::WriteAllBytes((Join-Path $b 'A\a2.bin'), (New-Object byte[] 20))
    [IO.File]::WriteAllBytes((Join-Path $b 'A\sub\s1.bin'), (New-Object byte[] 30)); [IO.File]::WriteAllBytes((Join-Path $b 'B\grande.bin'), (New-Object byte[] 1000))
    $j1 = New-JunctionSandbox -Link (Join-Path $b 'A\link') -Destino (Join-Path $b 'B'); $j2 = New-JunctionSandbox -Link (Join-Path $b 'C') -Destino (Join-Path $b 'B')
    [pscustomobject]@{ Base = $b; Juncoes = ($j1 -and $j2)
        Alvos = @([pscustomobject]@{ Nome = 'Pasta A'; Caminho = (Join-Path $b 'A') }, [pscustomobject]@{ Nome = 'Junção C'; Caminho = (Join-Path $b 'C') }, [pscustomobject]@{ Nome = 'Ausente'; Caminho = (Join-Path $b 'D') },
                  [pscustomobject]@{ Nome = 'Caminho vazio'; Caminho = '' }) } }
function Remove-ArvoreEspacoT { param([string]$Base) foreach ($j in @((Join-Path $Base 'A\link'), (Join-Path $Base 'C'))) { if ([IO.Directory]::Exists($j)) { [IO.Directory]::Delete($j) } } }

Test-Caso -Id 'L6' -Tipo Positivo 'O despachante AUTÔNOMO recria o bloco a partir do texto e roda o bloco de ESPAÇO REAL numa árvore da SANDBOX: soma bytes e arquivos das subpastas (60 bytes em 3 arquivos), NUNCA segue a junção de dentro (o arquivo de 1000 bytes do destino não entra; contada em Links), a pasta que É uma junção não é seguida (Erro, parcial), a ausente = não existe, o caminho inválido = "não lido" com a mensagem ORIGINAL (sem o embrulho "Exception calling .ctor"); a decisão escreve "pelo menos" e o total' {
    Reset-CenarioE; $arv = New-ArvoreEspacoT
    try {
        Set-BlocosSimuladosT; $null = Invoke-LeiturasEquipamento -Fontes @('Espaco') -AlvosEspaco $arv.Alvos
        $c = @($Script:BlChamadasT)[0]; $saida = @(& $c.Bloco $c.Itens[0]) | Select-Object -First 1
        $it = @($saida.Itens); $a = $it[0]; $j = $it[1]; $d = $it[2]; $vz = $it[3]
        $dec = ConvertTo-EspacoEquipamento -Bruto $saida -Estado $null
        Test-TudoT ([ordered]@{ juncoesCriadas = $arv.Juncoes; pastaA = ($a.Existe -eq $true) -and ($a.Bytes -eq 60) -and ($a.Arquivos -eq 3) -and ($a.Links -eq 1) -and ($a.Completo -eq $true) -and ($a.Negados -eq 0) -and ($a.TempoEsgotado -eq $false)
            juncao = ($j.Existe -eq $true) -and ($j.Links -eq 1) -and ($j.Completo -eq $false) -and ($j.Bytes -eq 0) -and ($j.Erro -ceq 'a pasta é um link ou junção: não foi seguida')
            ausente = ($d.Existe -eq $false) -and ($null -eq $d.Erro) -and ($d.Bytes -eq 0); segundos = ($null -ne $saida.Segundos)
            caminhoVazio = ($vz.Existe -eq $false) -and ($vz.Completo -eq $false) -and ("$($vz.Erro)".Trim().Length -gt 0) -and ("$($vz.Erro)" -notmatch '\.ctor|Exception calling|Exceção ao chamar')
            decisao = ($dec.TotalBytes -eq 60) -and ($dec.Parcial -eq $true) -and ($dec.Itens[0].Texto -cmatch ' em 3 arquivo\(s\) — 1 link\(s\) não seguido\(s\)$') -and ($dec.Itens[2].Texto -ceq 'não existe') -and
                      ($dec.Itens[3].Texto -ceq ('não lido: ' + $vz.Erro)) }) ('itens: ' + ((@($it) | ForEach-Object { '{0}={1}b/{2}a/L{3}/E:{4}' -f $_.Nome, $_.Bytes, $_.Arquivos, $_.Links, $_.Erro }) -join ', '))
    } finally { Remove-ArvoreEspacoT $arv.Base } }


Test-Caso -Id 'L7' -Tipo Positivo 'Bloco da FICHA com o CIM SIMULADO: cada classe com -OperationTimeoutSec (prazo - 2; 8.0.0+, B2: 12 classes — mais Win32_LogicalDiskToPartition, que marca a unidade virtual), textos aparados, datas em ISO UTC (1601 = nula), MHz configurado ou o nominal, slots só da memória do sistema (Use 3), só volumes fixos (DriveType 3), bateria e capacidades (root/wmi SÓ com bateria); classe que falha vai para Erros e o resto continua (e a decisão não afirma "sem bateria")' {
    $d800 = (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte')
    Reset-CenarioE; Set-CimSimuladoT -Classes (Get-ClassesFichaT); $bl = Get-BlocoLeituraEquipamento -Fonte Ficha
    $o = & $bl 15; $ped = @($Script:CimPedidosT)
    Reset-CenarioE; Set-CimSimuladoT -Classes (Get-ClassesFichaT -SemBateria); $o2 = & $bl 15; $ped2 = @($Script:CimPedidosT)
    Reset-CenarioE; Set-CimSimuladoT -Classes (Get-ClassesFichaT) -Falhas @('Win32_BIOS', 'Win32_Battery'); $o3 = & $bl 1; $ped3 = @($Script:CimPedidosT)
    $f3 = ConvertTo-FichaEquipamento -Bruto $o3 -Estado $null
    Test-TudoT ([ordered]@{ prazo = ($ped.Count -eq $(if ($d800) { 12 } else { 11 })) -and (-not $d800 -or (@($ped | Where-Object { $_.Classe -ceq 'Win32_LogicalDiskToPartition' }).Count -eq 1)) -and (@($ped | Where-Object { -not $_.TemPrazo -or $_.Prazo -ne 13 }).Count -eq 0) -and (@($ped3 | Where-Object { $_.Prazo -ne 1 }).Count -eq 0)
        wmiSoComBateria = (@($ped | Where-Object { $_.Ns -eq 'root/wmi' }).Count -eq 2) -and (@($ped2 | Where-Object { $_.Ns -eq 'root/wmi' }).Count -eq 0) -and ($null -eq $o2.CapacidadeProjetoMWh) -and (@($o2.Baterias).Count -eq 0)
        textos = ($o.Fabricante -ceq 'Fabricante Fictício') -and ($o.Modelo -ceq 'Modelo X1') -and ($o.SerieBios -ceq $Script:SerieT) -and ($o.SerieChassi -ceq 'CHS-1') -and ($o.Processadores[0].Nome -ceq 'CPU Fictícia')
        datas = ($o.BiosDataUtc -ceq $Script:BiosLocalT.ToUniversalTime().ToString('o')) -and ($o.UltimoBootUtc -ceq $Script:BootLocalT.ToUniversalTime().ToString('o')) -and ($null -eq $o.InstaladoUtc)
        pentes = (@($o.Pentes).Count -eq 2) -and ($o.Pentes[0].Mhz -eq 3200) -and ($o.Pentes[1].Mhz -eq 2933) -and ($o.Pentes[0].TipoSmbios -eq 26) -and ($o.Pentes[0].Bytes -eq 8GB) -and ($o.SlotsTotal -eq 4)
        volumes = (@($o.Volumes).Count -eq 1) -and ($o.Volumes[0].Letra -ceq 'C:') -and ($o.Volumes[0].LivreBytes -eq 200GB)
        bateria = (@($o.Baterias).Count -eq 1) -and ($o.Baterias[0].CargaPct -eq 87) -and ($o.CapacidadeProjetoMWh -eq 50000) -and ($o.CapacidadeCargaMWh -eq 41000) -and ($o.ChassiTipos[0] -eq 10)
        memoria = ($o.MemoriaUtilizavelBytes -eq (16GB - 300MB)) -and ($o.SistemaNome -ceq 'Microsoft Windows 11 Pro') -and ($o.SistemaBuild -ceq '26100') -and (@($o.Erros).Count -eq 0)
        falhas = (@($o3.Erros).Count -eq 2) -and ($o3.Erros[0] -ceq 'Win32_BIOS: falha simulada em Win32_BIOS') -and ($null -eq $o3.SerieBios) -and ($o3.Fabricante -ceq 'Fabricante Fictício')
        decisao = ($null -eq $f3.Bateria.Presente) -and ($f3.NumeroSerie -ceq 'CHS-1') -and (Test-AchT $f3.Achados 'SemDado' '^leitura parcial da ficha: Win32_BIOS: .+ \| Win32_Battery: ') }) }

Test-Caso -Id 'L8' -Tipo Positivo 'Blocos de DISCOS (Storage simulado) e de DISPOSITIVOS (CIM simulado): discos com nome aparado, tipo, barramento, tamanho, saúde e estado; contadores lidos (nulos ficam nulos) e o erro POR DISCO quando falham (o resto continua); Get-PhysicalDisk que falha = Erro; dispositivos pedidos SÓ com o filtro de erro e as propriedades Name, PNPClass e ConfigManagerErrorCode (o identificador da instância nunca é lido), com prazo; consulta que falha = Erro' {
    Reset-CenarioE
    $Script:GpdT = @([pscustomobject]@{ FriendlyName = ' NVMe Fictício '; MediaType = 'SSD'; BusType = 'NVMe'; Size = [uint64]512GB; HealthStatus = 'Healthy'; OperationalStatus = @('OK') },
                     [pscustomobject]@{ FriendlyName = 'USB Fictício'; MediaType = 'Unspecified'; BusType = 'USB'; Size = [uint64]64GB; HealthStatus = 'Healthy'; OperationalStatus = 'OK' })
    $Script:SrcT = @{ ' NVMe Fictício ' = [pscustomobject]@{ Wear = 3; Temperature = 38; TemperatureMax = 70; ReadErrorsUncorrected = 0; WriteErrorsUncorrected = $null; PowerOnHours = 1200 } }
    $Script:GpdFalhaT = $false
    Set-Mock 'Get-PhysicalDisk' { [CmdletBinding()] param() Add-Chamada 'GPD'; if ($Script:GpdFalhaT) { throw 'falha simulada' }; @($Script:GpdT) }
    Set-Mock 'Get-StorageReliabilityCounter' { [CmdletBinding()] param([Parameter(ValueFromPipeline = $true)]$PhysicalDisk)
        process { Add-Chamada ('SRC:{0}' -f $PhysicalDisk.FriendlyName); if (-not $Script:SrcT.ContainsKey($PhysicalDisk.FriendlyName)) { throw 'Acesso negado.' }; $Script:SrcT[$PhysicalDisk.FriendlyName] } }
    $bd = Get-BlocoLeituraEquipamento -Fonte Discos; $o = & $bd 20
    $Script:GpdFalhaT = $true; $oF = & $bd 20
    $dec = ConvertTo-DiscosEquipamento -Bruto $o -Estado $null -Administrador $true
    Set-CimSimuladoT -Classes @{ Win32_PnPEntity = @(@{ Name = ' Controlador SM '; PNPClass = 'Unknown'; ConfigManagerErrorCode = 28 }) }
    $bv = Get-BlocoLeituraEquipamento -Fonte Dispositivos; $v = & $bv 15; $pv = @($Script:CimPedidosT)
    Set-CimSimuladoT -Classes @{} -Falhas @('Win32_PnPEntity'); $vF = & $bv 15
    Test-TudoT ([ordered]@{ discos = (@($o.Discos).Count -eq 2) -and ($o.Discos[0].Nome -ceq 'NVMe Fictício') -and ($o.Discos[0].Midia -ceq 'SSD') -and ($o.Discos[0].Barramento -ceq 'NVMe') -and ($o.Discos[0].Bytes -eq 512GB) -and ($o.SemCmdlet -eq $false) -and ($null -eq $o.Erro)
        contadores = ($o.Discos[0].Contadores.Desgaste -eq 3) -and ($o.Discos[0].Contadores.HorasLigado -eq 1200) -and ($null -eq $o.Discos[0].Contadores.ErrosEscritaNaoCorrigidos) -and ($null -eq $o.Discos[0].ErroContadores)
        erroPorDisco = ($null -eq $o.Discos[1].Contadores) -and ($o.Discos[1].ErroContadores -ceq 'Acesso negado.') -and ((@($o.Discos[1].Operacional) -join ',') -ceq 'OK')
        decisao = ($dec.Itens[0].Nivel -ceq 'Conforme') -and ($dec.Itens[1].Contadores -ceq 'SemPrivilegio')
        falhou = ($oF.Erro -ceq 'falha simulada') -and (@($oF.Discos).Count -eq 0) -and ($oF.SemCmdlet -eq $false)
        pedidoDispositivos = ($pv.Count -eq 1) -and ($pv[0].Classe -ceq 'Win32_PnPEntity') -and ($pv[0].Filtro -ceq 'ConfigManagerErrorCode <> 0') -and ((@($pv[0].Props | Sort-Object) -join ',') -ceq 'ConfigManagerErrorCode,Name,PNPClass') -and ($pv[0].Prazo -eq 13)
        dispositivos = ($null -eq $v.Erro) -and (@($v.Itens).Count -eq 1) -and ($v.Itens[0].Nome -ceq 'Controlador SM') -and ($v.Itens[0].Codigo -eq 28) -and ($v.Itens[0].Classe -ceq 'Unknown')
        dispositivosFalhou = ($vF.Erro -ceq 'falha simulada em Win32_PnPEntity') -and (@($vF.Itens).Count -eq 0) }) }

function Set-ComWuT { param([int]$Total = 3, [switch]$FalhaHistorico, [switch]$FalhaBusca, [switch]$FalhaSessao)
    $Script:ComLogT = New-Object System.Collections.ArrayList; $Script:ComFalhaSessaoT = [bool]$FalhaSessao
    # revisão 7.3.7: a 1ª entrada com a categoria das definições (maiúsculas, com espaços e um nulo) e o UpdateID com espaços; a 2ª SEM as
    # duas propriedades; as demais com Categories nulo
    $hist = @(1..$Total | ForEach-Object { $x = [pscustomobject]@{ Date = [datetime]'2026-12-01T10:00:00'; Operation = 1; ResultCode = 2; HResult = 0; Title = (' KB{0} ' -f $_) }
        if ($_ -eq 1) { $x | Add-Member -NotePropertyName Categories -NotePropertyValue @([pscustomobject]@{ CategoryID = ' E0789628-CE08-4437-BE74-2495B842F43B ' }, $null)
                        $x | Add-Member -NotePropertyName UpdateIdentity -NotePropertyValue ([pscustomobject]@{ UpdateID = ' 0a1b2c3d-0000-4000-8000-00000000abcd '; RevisionNumber = 200 }) }
        elseif ($_ -gt 2) { $x | Add-Member -NotePropertyName Categories -NotePropertyValue $null }
        $x })
    $s = [pscustomobject]@{ Online = $true; Hist = $hist; FalhaH = [bool]$FalhaHistorico; FalhaB = [bool]$FalhaBusca }
    $s | Add-Member -MemberType ScriptMethod -Name GetTotalHistoryCount -Value { [void]$Script:ComLogT.Add('GetTotalHistoryCount'); if ($this.FalhaH) { throw 'histórico indisponível (simulado)' }; @($this.Hist).Count }
    $s | Add-Member -MemberType ScriptMethod -Name QueryHistory -Value { param($i, $n) [void]$Script:ComLogT.Add(('QueryHistory:{0}:{1}' -f $i, $n)); @($this.Hist | Select-Object -Skip $i -First $n) }
    $s | Add-Member -MemberType ScriptMethod -Name Search -Value { param($q) [void]$Script:ComLogT.Add(('Search:{0}:Online={1}' -f $q, $this.Online)); if ($this.FalhaB) { throw 'busca indisponível (simulado)' }
        [pscustomobject]@{ Updates = @([pscustomobject]@{ Title = ' P1 '; MsrcSeverity = 'Critical'; IsDownloaded = $true; Type = 1 }) } }
    $Script:ComSessaoT = [pscustomobject]@{ S = $s }
    $Script:ComSessaoT | Add-Member -MemberType ScriptMethod -Name CreateUpdateSearcher -Value { [void]$Script:ComLogT.Add('CreateUpdateSearcher'); $this.S }
    $Script:ComAutoT = [pscustomobject]@{ Results = [pscustomobject]@{ LastSearchSuccessDate = [datetime]'2026-12-06T08:00:00'; LastInstallationSuccessDate = [datetime]'2026-12-01T10:05:00' } }
    $Script:ComSysT = [pscustomobject]@{ RebootRequired = $true }
    # New-Object SIMULADO: -ComObject devolve os dublês acima (nunca o COM real); o resto vai ao cmdlet (",": a coleção vazia não se desenrola)
    Set-Mock 'New-Object' { [CmdletBinding()] param([Parameter(Position = 0)][string]$TypeName, [Parameter(Position = 1)][object[]]$ArgumentList, [string]$ComObject, [hashtable]$Property)
        if ($ComObject) { [void]$Script:ComLogT.Add('COM:' + $ComObject)
            switch ($ComObject) { 'Microsoft.Update.Session' { if ($Script:ComFalhaSessaoT) { throw 'COM indisponível (simulado)' }; return $Script:ComSessaoT }
                                  'Microsoft.Update.AutoUpdate' { return $Script:ComAutoT } 'Microsoft.Update.SystemInfo' { return $Script:ComSysT } default { throw ('COM inesperado: ' + $ComObject) } } }
        if ($PSBoundParameters.ContainsKey('ArgumentList')) { return , (Microsoft.PowerShell.Utility\New-Object -TypeName $TypeName -ArgumentList $ArgumentList) }
        return , (Microsoft.PowerShell.Utility\New-Object -TypeName $TypeName) }
}

Test-Caso -Id 'L9' -Tipo Contrato 'Bloco do WINDOWS UPDATE com o COM SIMULADO (o Windows Update real nunca é tocado): histórico até 200 entradas (títulos aparados, data COM tratada como UTC; revisão 7.3.7: as categorias em minúsculas e o UpdateID aparado de cada entrada, o que faltar fica vazio); disponíveis pela busca OFFLINE ("Online" = falso ANTES de "IsInstalled=0 and IsHidden=0"); datas da última busca e instalação e o reinício exigido; histórico que falha, busca que falha (ErroPendentes, pendentes nulos) e sessão COM indisponível (só as datas e o reinício) — e a decisão não afirma "nenhuma pendente" sem a busca' {
    Reset-CenarioE; $bw = Get-BlocoLeituraEquipamento -Fonte WindowsUpdate
    Set-ComWuT; $o = & $bw 30; $log1 = @($Script:ComLogT) -join ' > '
    Set-ComWuT -Total 500; $o500 = & $bw 30; $log500 = @($Script:ComLogT)
    Set-ComWuT -FalhaHistorico; $oH = & $bw 30
    Set-ComWuT -FalhaBusca; $oB = & $bw 30
    Set-ComWuT -FalhaSessao; $oS = & $bw 30; $logS = @($Script:ComLogT)
    Reset-TodosMocks
    $dS = ConvertTo-WindowsUpdateEquipamento -Bruto $oS -Estado $null -Politica ([pscustomobject]@{}) -AgoraUtc $Script:AgoraT
    Test-TudoT ([ordered]@{ sequencia = ($log1 -ceq 'COM:Microsoft.Update.Session > CreateUpdateSearcher > GetTotalHistoryCount > QueryHistory:0:3 > CreateUpdateSearcher > Search:IsInstalled=0 and IsHidden=0:Online=False > COM:Microsoft.Update.AutoUpdate > COM:Microsoft.Update.SystemInfo')
        historico = ($o.TotalHistorico -eq 3) -and (@($o.Historico).Count -eq 3) -and ($o.Historico[0].Titulo -ceq 'KB1') -and ($o.Historico[0].DataUtc -ceq '2026-12-01T10:00:00.0000000Z') -and ($o.Historico[0].Operacao -eq 1) -and ($o.Historico[0].Resultado -eq 2)
        limite200 = (@($log500 | Where-Object { $_ -ceq 'QueryHistory:0:200' }).Count -eq 1) -and ($o500.TotalHistorico -eq 500)
        categoriasEId = ((@($o.Historico[0].Categorias) -join ',') -ceq 'e0789628-ce08-4437-be74-2495b842f43b') -and ($o.Historico[0].UpdateId -ceq '0a1b2c3d-0000-4000-8000-00000000abcd') -and
                        (@($o.Historico[1].Categorias).Count -eq 0) -and ($null -eq $o.Historico[1].UpdateId) -and (@($o.Historico[2].Categorias).Count -eq 0) -and ($null -eq $o.Historico[2].UpdateId)
        pendentes = (@($o.Pendentes).Count -eq 1) -and ($o.Pendentes[0].Titulo -ceq 'P1') -and ($o.Pendentes[0].Severidade -ceq 'Critical') -and ($o.Pendentes[0].Baixada -eq $true) -and ($null -eq $o.ErroPendentes)
        datas = ($o.UltimaBuscaUtc -ceq '2026-12-06T08:00:00.0000000Z') -and ($o.UltimaInstalacaoUtc -ceq '2026-12-01T10:05:00.0000000Z') -and ($o.ReinicioExigido -eq $true) -and (@($o.Erros).Count -eq 0)
        # o erro do MÉTODO COM chega desembrulhado (sem 'Exception calling "Search" with "1" argument(s)')
        historicoFalhou = ((@($oH.Erros) -join '|') -ceq 'histórico: histórico indisponível (simulado)') -and (@($oH.Pendentes).Count -eq 1)
        buscaFalhou = ($oB.ErroPendentes -ceq 'busca indisponível (simulado)') -and ($null -eq $oB.Pendentes) -and (@($oB.Historico).Count -eq 3) -and (@($oB.Erros).Count -eq 0)
        sessaoFalhou = ((@($oS.Erros) -join '|') -ceq 'sessão do Windows Update: COM indisponível (simulado)') -and (@($logS | Where-Object { $_ -like 'Search*' }).Count -eq 0) -and ($oS.ReinicioExigido -eq $true) -and ($null -eq $oS.Pendentes)
        decisaoSemBusca = ((Get-AchT $dS.Achados '' '^nenhuma atualização pendente').Count -eq 0) -and (Test-AchT $dS.Achados 'SemDado' '^leitura parcial do Windows Update: sessão do Windows Update: ') }) $log1 }

Test-Caso -Id 'L10' -Tipo Contrato 'Contrato ESTÁTICO dos blocos (AST): autônomos (nenhuma variável $Script:/$Global:/$using: nem função do módulo), só os comandos revisados (CIM, Storage, Get-Command, New-Object e o pipeline), todo Get-CimInstance com -OperationTimeoutSec, "Online" só recebe $false, nenhum método de instalação/download/alteração; dispositivos sem o identificador da instância; nas três partes, SÓ o que foi revisado (revisão 7.3.7: comandos e funções do módulo, "&" com variável local, métodos, chamadas estáticas e tipos do New-Object; atribuição só a variável local, exceto a tabela $Script:FontesEquipamento e $Script:Estado.Equipamento; nenhum redirecionamento) — e o verificador acusa as 11 violações de um trecho de controle —, Invoke-NativeCommand só com dsregcmd.exe e /status, nenhum argumento /join, /leave ou /refreshprt e nenhum BSSID lido' {
    $L = 'System.Management.Automation.Language'
    $permitidos = @('Get-CimInstance', 'Get-PhysicalDisk', 'Get-StorageReliabilityCounter', 'Get-Command', 'New-Object', 'Select-Object', 'Where-Object', 'ForEach-Object', 'Measure-Object')
    $metProibidos = @('install', 'download', 'commit', 'createupdatedownloader', 'createupdateinstaller', 'createupdateservicemanager', 'addservice2', 'detectnow', 'enableservice', 'delete', 'deletevalue', 'setvalue', 'kill', 'start', 'invokemethod')
    $ruins = New-Object System.Collections.ArrayList
    foreach ($f in @('Ficha', 'Discos', 'Dispositivos', 'WindowsUpdate', 'Espaco')) {
        $tk = $null; $er = $null; $ast = [System.Management.Automation.Language.Parser]::ParseInput((Get-BlocoLeituraEquipamento -Fonte $f).ToString(), [ref]$tk, [ref]$er)
        if ($er.Count) { [void]$ruins.Add("$f`: não analisa") }
        foreach ($c in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) { $nm = $c.GetCommandName()
            if ($nm -and $permitidos -notcontains $nm) { [void]$ruins.Add("$f`: comando $nm") }
            if ($nm -eq 'Get-CimInstance' -and -not @($c.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq 'OperationTimeoutSec' }).Count) { [void]$ruins.Add("$f`: Get-CimInstance sem prazo") } }
        foreach ($v in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] }, $true)) { if ("$($v.VariablePath.UserPath)" -match '^(?i)(script|global|using):') { [void]$ruins.Add("$f`: variável $($v.Extent.Text)") } }
        foreach ($m in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true)) { if ($metProibidos -contains "$($m.Member)".ToLowerInvariant()) { [void]$ruins.Add("$f`: método $($m.Member)") } }
        foreach ($a in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left -is [System.Management.Automation.Language.MemberExpressionAst] -and "$($n.Left.Member)" -eq 'Online' }, $true)) {
            if ($a.Right.Extent.Text -ne '$false') { [void]$ruins.Add("$f`: Online = $($a.Right.Extent.Text)") } }
        if ($f -eq 'Dispositivos' -and (Get-BlocoLeituraEquipamento -Fonte $f).ToString() -match '(?i)PNPDeviceID|DeviceID|HardwareID|InstanceId') { [void]$ruins.Add('Dispositivos: identificador da instância') }
    }
    # revisão 7.3.7 (T2): nas três partes, a LISTA DO QUE É PERMITIDO (antes, uma lista de proibidos — o que ela não previa passava):
    # comandos revisados e as funções do módulo que as partes chamam (e as delas), "&" só com variável LOCAL (nunca ".", nunca
    # $Script:/$Global:), métodos e chamadas estáticas revisados (método nenhum em objeto do módulo), New-Object só dos tipos
    # revisados, atribuição só a variável local (exceto a tabela $Script:FontesEquipamento e $Script:Estado.Equipamento), "Online"
    # só recebe $false e nenhum redirecionamento para arquivo
    $cmdPartes = @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'New-Object', 'Join-Path', 'Test-Path', 'Get-ChildItem', 'Get-ItemProperty',
                   'Get-CimInstance', 'Get-Command', 'Get-PhysicalDisk', 'Get-StorageReliabilityCounter',
                   'Get-RaizSistemaWindows', 'Invoke-BlocoParalelo', 'Invoke-NativeCommand', 'Test-ColetaParalelaAtiva', 'Test-ComandoDisponivel', 'Format-Bytes', 'Format-IdadeTexto',
                   'Add-LinhasQuebradas', 'Add-LinhaTela', 'Add-LinhaTituloSecao', 'ConvertFrom-SaidaNetshWlan', 'ConvertTo-InventarioRede', 'ConvertTo-TextoHtml', 'Get-CorNivel',
                   'Get-RelogioParedeUtc', 'Get-SegundosMonotonicos', 'New-SegmentoTela', 'Read-InventarioRede', 'Read-WifiAtual', 'Test-ReinicializacaoPendente', 'Write-Log')
    $metPartes = @('Add', 'Contains', 'ContainsKey', 'CreateUpdateSearcher', 'EnumerateFileSystemInfos', 'GetTotalHistoryCount', 'PadRight', 'Pop', 'Push', 'QueryHistory', 'Replace', 'Search',
                   'Substring', 'ToLocalTime', 'ToLowerInvariant', 'ToString', 'ToUniversalTime', 'Trim')
    # 8.0.0 (B2): a letra da unidade normalizada com ToUpperInvariant — método de texto sem efeito, como o ToLowerInvariant
    if (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte') { $metPartes += 'ToUpperInvariant' }
    $estPartes = @('datetime::SpecifyKind', 'datetime::Parse', 'Diagnostics.Stopwatch::StartNew', 'Math::Max', 'Math::Min', 'Math::Round', 'Math::Floor', 'scriptblock::Create', 'object::ReferenceEquals')
    $tiposPartes = @('System.Collections.ArrayList', 'System.Collections.Stack', 'IO.DirectoryInfo', 'Microsoft.Update.Session', 'Microsoft.Update.AutoUpdate', 'Microsoft.Update.SystemInfo')
    $ehLocal ={ param($x) ($x -is [System.Management.Automation.Language.VariableExpressionAst]) -and ("$($x.VariablePath.UserPath)" -notmatch ':') }
    $auditar = { param($Ast, [string]$Rot, [string[]]$Proprias)
        $v = New-Object System.Collections.ArrayList
        foreach ($c in $Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) { $nm = $c.GetCommandName(); $e0 = $c.CommandElements[0]
            if ($c.InvocationOperator -eq [System.Management.Automation.Language.TokenKind]::Dot) { [void]$v.Add("$Rot`: dot-source $($c.Extent.Text)") }
            elseif ($nm) { if ($cmdPartes -notcontains $nm -and $Proprias -notcontains $nm) { [void]$v.Add("$Rot`: comando $nm") } }
            elseif (-not (& $ehLocal $e0)) { [void]$v.Add("$Rot`: invocação dinâmica $($e0.Extent.Text)") }
            if ($nm -eq 'New-Object') { $tp = @(@($c.CommandElements | Select-Object -Skip 1) | Where-Object { $_ -is [System.Management.Automation.Language.StringConstantExpressionAst] } | Select-Object -First 1)
                if (-not $tp.Count -or $tiposPartes -notcontains "$($tp[0].Value)") { [void]$v.Add("$Rot`: $($c.Extent.Text)") } } }
        foreach ($m in $Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true)) { $mb = "$($m.Member.Extent.Text)"
            if ($m.Static) { $k = '{0}::{1}' -f $m.Expression.TypeName.FullName, $mb; if ($estPartes -notcontains $k) { [void]$v.Add("$Rot`: [$k]") } }
            elseif ($metPartes -notcontains $mb) { [void]$v.Add("$Rot`: método $mb") }
            elseif ($m.Expression.Extent.Text -match '^\$(?i:script|global):') { [void]$v.Add("$Rot`: método em objeto do módulo $($m.Extent.Text)") } }
        $alvos = New-Object System.Collections.ArrayList   # (alvo, valor) de cada atribuição e de cada ++/--
        foreach ($a in $Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)) {
            foreach ($l in @(if ($a.Left -is [System.Management.Automation.Language.ArrayLiteralAst]) { $a.Left.Elements } else { $a.Left })) { [void]$alvos.Add(@($l, $a.Right)) } }
        foreach ($u in $Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.UnaryExpressionAst] -and "$($n.TokenKind)" -match 'PlusPlus|MinusMinus' }, $true)) { [void]$alvos.Add(@($u.Child, $null)) }
        foreach ($par in $alvos) { $l = $par[0]; while ($l -is [System.Management.Automation.Language.ConvertExpressionAst] -or $l -is [System.Management.Automation.Language.AttributedExpressionAst]) { $l = $l.Child }
            if ($l -is [System.Management.Automation.Language.VariableExpressionAst]) { if (-not (& $ehLocal $l) -and $l.Extent.Text -ne '$Script:FontesEquipamento') { [void]$v.Add("$Rot`: atribuição a $($l.Extent.Text)") }; continue }
            $raiz = $l; while ($raiz -is [System.Management.Automation.Language.MemberExpressionAst] -or $raiz -is [System.Management.Automation.Language.IndexExpressionAst]) { $raiz = if ($raiz -is [System.Management.Automation.Language.MemberExpressionAst]) { $raiz.Expression } else { $raiz.Target } }
            if (-not (& $ehLocal $raiz) -and $l.Extent.Text -cne '$Script:Estado.Equipamento') { [void]$v.Add("$Rot`: atribuição a $($l.Extent.Text)") }
            if ($l -is [System.Management.Automation.Language.MemberExpressionAst] -and "$($l.Member)" -eq 'Online' -and "$($par[1].Extent.Text)" -ne '$false') { [void]$v.Add("$Rot`: Online = $($par[1].Extent.Text)") } }
        foreach ($r in $Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FileRedirectionAst] }, $true)) { if ($r.Location.Extent.Text -ne '$null') { [void]$v.Add("$Rot`: redirecionamento $($r.Extent.Text)") } }
        return , $v }   # a lista inteira como UM objeto (vazia inclusive)
    $nativos = 0; $partes = 0
    $asts = New-Object System.Collections.ArrayList   # (nome, AST) de cada parte; no pacote, o .psm1 único (S1 confere as regiões)
    # 8.0.0 — as partes NOVAS que receberam funções destas (EstruturaPorVersao: a 27d, com ConvertTo-WindowsUpdateEquipamento)
    # passam pela mesma lista do que é permitido; as funções novas declaradas depois da 7.3.7 entram na conta
    $partes737 = @('27-Equipamento-Leituras.ps1', '27b-Equipamento-Decisoes.ps1', '27c-Equipamento-Tela-Relatorio.ps1')
    $estP = Get-EstruturaPosterior -Versao '7.3.7-diagnosticos-leitura'; $postNovas = Get-FuncoesNovasPosteriores -Versao '7.3.7-diagnosticos-leitura'
    $partesPost = @($estP.ArquivosNovos.Keys | Where-Object { $x = $_; @($estP.Movidas.Values | Where-Object { $partes737 -contains "$($_.De)" -and "$($_.Para)" -ceq $x }).Count })
    foreach ($p in @($partes737 + $partesPost)) {
        $tk = $null; $er = $null; $arq = Join-Path $Script:PrivT $p
        if ([IO.File]::Exists($arq)) { [void]$asts.Add(@($p, [System.Management.Automation.Language.Parser]::ParseFile($arq, [ref]$tk, [ref]$er))) } }
    $proprias = @(foreach ($x in $asts) { $x[1].FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name } })
    foreach ($x in $asts) { $p = $x[0]; $ast = $x[1]; $partes++
        foreach ($z in (& $auditar $ast $p $proprias)) { [void]$ruins.Add($z) }
        foreach ($c in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) { $nm = $c.GetCommandName()
            if ($nm -eq 'Invoke-NativeCommand') { $nativos++; if ($c.Extent.Text -notmatch "-Arquivo 'dsregcmd\.exe' -Argumentos @\('/status'\)") { [void]$ruins.Add("$p`: $($c.Extent.Text)") } } }
        foreach ($m in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true)) { if ($metProibidos -contains "$($m.Member)".ToLowerInvariant()) { [void]$ruins.Add("$p`: método $($m.Member)") } }
        foreach ($s in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $n -is [System.Management.Automation.Language.ExpandableStringExpressionAst] }, $true)) {
            if ("$($s.Value)" -match '(?i)^/(join|leave|refreshprt|cleanupaccounts|forcerecovery)$') { [void]$ruins.Add("$p`: argumento $($s.Value)") } }
        foreach ($m in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.MemberExpressionAst] }, $true)) { if ("$($m.Member)" -match '(?i)bssid') { [void]$ruins.Add("$p`: BSSID") } }
    }
    # CONTROLE: o próprio verificador acusa cada uma das 11 linhas abaixo (uma violação por linha) — não é uma lista que aprova tudo
    $ctlTxt = @(
        'Set-ItemProperty -Path ''HKLM:\X'' -Name A -Value 1', '& $Script:Fn', '. $local', '[IO.File]::WriteAllText(''x'', ''y'')', '$o.Delete()', '$Script:Estado.Seguranca = $null',
        '$Script:Config = $null', '$x.Online = $true', '$Script:Contador++', 'New-Object -ComObject ''Microsoft.Update.Installer''', 'Write-Log ''x'' > ''arquivo.txt''') -join "`n"
    $tk = $null; $er = $null; $ctl = & $auditar ([System.Management.Automation.Language.Parser]::ParseInput($ctlTxt, [ref]$tk, [ref]$er)) 'controle' @()
    $ctlLinhas = @($ctl | ForEach-Object { "$_" -replace '^controle: ', '' })
    Test-TudoT ([ordered]@{ blocosEPartes = ($ruins.Count -eq 0); dsregcmdUmaVez = (($nativos -eq 1) -or -not [IO.File]::Exists((Join-Path $Script:PrivT '27-Equipamento-Leituras.ps1')))
        partesLidas = (($partes -eq (3 + $partesPost.Count)) -and ($proprias.Count -eq (33 + @($proprias | Where-Object { $postNovas.Contains($_) }).Count))) -or -not [IO.File]::Exists((Join-Path $Script:PrivT '27-Equipamento-Leituras.ps1'))
        controle = ($ctl.Count -eq 11) }) ((@($ruins) + @('controle: ' + ($ctlLinhas -join ' ; '))) -join ' | ') }

Test-Caso -Id 'L11' -Tipo Contrato 'Pastas da estimativa de espaço (Get-AlvosEspacoEquipamento): da mais leve à mais pesada — cache do Windows Update (pela raiz do Windows), relatórios de erro (ProgramData\Microsoft\Windows\WER), Lixeira e Windows.old na unidade do Windows' {
    Reset-CenarioE; $Script:RaizWinT = Join-Path $Script:H.TmpBase 'Windows'; Set-Mock 'Get-RaizSistemaWindows' { $Script:RaizWinT }
    $a = @(Get-AlvosEspacoEquipamento); $u = $Script:RaizWinT.Substring(0, 2)
    $pd = if ($env:ProgramData) { $env:ProgramData } else { Join-Path $u 'ProgramData' }
    Test-TudoT ([ordered]@{ nomes = ((@($a | ForEach-Object { $_.Nome }) -join '|') -ceq 'Cache do Windows Update|Relatórios de erro (WER)|Lixeira|Windows.old')
        caminhos = ($a[0].Caminho -ceq (Join-Path $Script:RaizWinT 'SoftwareDistribution\Download')) -and ($a[1].Caminho -ceq (Join-Path $pd 'Microsoft\Windows\WER')) -and
                   ($a[2].Caminho -ceq (Join-Path $u '$Recycle.Bin')) -and ($a[3].Caminho -ceq (Join-Path $u 'Windows.old')) }) }
}

# =============================================================================
#  O — ORQUESTRAÇÃO, TELA E OPÇÃO 7
# =============================================================================
if (Test-Grupo 'O') {
Write-Host ''; Write-Host '=== O — ORQUESTRAÇÃO (LOG SÓ INFO), TELA NAS LARGURAS E A OPÇÃO 7 ===' -ForegroundColor Cyan
function Invoke-DgT { param([string]$N) Add-Chamada ('Dg:' + $N); if ($Script:DgFalhasT -contains $N) { throw ('falha simulada em ' + $N) } }
function Set-DiagnosticoSimuladoT { param([string]$Inv = 'Wifi', [string[]]$Falhas = @(), [switch]$InvNaoConsultado)
    $Script:DgFalhasT = @($Falhas); $Script:DgInvT = if ($InvNaoConsultado) { [pscustomobject]@{ Consultado = $false; Erro = 'falha simulada'; Interfaces = @() } } else { Get-InvBrutoT $Inv }
    $Script:DgLeitT = New-LeiturasT -Disp (New-DispBrutosT -Itens @(@{ Nome = 'Controlador SM'; Classe = 'Unknown'; Codigo = 28 })); $Script:DgRegT = New-RegistroCompletoT
    $Script:DgDsT = New-DsregT -Campos @{ AzureAdPrt = 'NO' }; $Script:MonoT = 100.0
    Use-Original 'Start-DiagnosticoEquipamento'
    Set-Mock 'Read-RegistroEquipamento' { Invoke-DgT 'Registro'; $Script:DgRegT }
    Set-Mock 'Test-ReinicializacaoPendente' { Invoke-DgT 'Reinicio'; [pscustomobject]@{ CBS = $false; WindowsUpdate = $true; RenomeacoesPendentes = $false; Servicing = $false } }
    Set-Mock 'Read-EntraDsregcmd' { Invoke-DgT 'Dsreg'; $Script:DgDsT }
    Set-Mock 'Read-InventarioRede' { Invoke-DgT 'Rede'; $Script:DgInvT }
    Set-Mock 'Read-WifiAtual' { Invoke-DgT 'Wifi'; Get-WifiT }
    Set-Mock 'Get-AlvosEspacoEquipamento' { Invoke-DgT 'Alvos'; @([pscustomobject]@{ Nome = 'Lixeira'; Caminho = 'C:\$Recycle.Bin' }) }
    Set-Mock 'Invoke-LeiturasEquipamento' { param([string[]]$Fontes = @(), [object[]]$AlvosEspaco = @()) Invoke-DgT 'Leituras'; $Script:DgAlvosT = @($AlvosEspaco); $Script:DgLeitT }
    Set-Mock 'Get-SegundosMonotonicos' { $Script:MonoT += 2.5; $Script:MonoT }
    $Script:Estado.Identidade = New-IdentidadeT
}
function Get-NiveisLogT { @($Script:Log | ForEach-Object { if ("$_" -match '^\[([A-Z]+)\]') { $Matches[1] } } | Sort-Object -Unique) }

Test-Caso -Id 'O1' -Tipo Positivo 'Start-DiagnosticoEquipamento com TODAS as leituras simuladas: cada leitura uma vez (o Wi-Fi porque há placa Wi-Fi), as pastas do espaço chegam às leituras com prazo, o modelo vai para $Script:Estado.Equipamento com "agora" e os segundos medidos; o log recebe SÓ INFO (início com o teto do modo usado — em sequência a soma dos prazos, 100 s; em paralelo o maior, 30 s —, um por achado prioritário com o marcador e o fim com o resumo), sem série, MAC, SSID, locatário, conta nem domínio; nenhum módulo registrado' {
    Reset-CenarioE; Set-DiagnosticoSimuladoT; Set-Mock 'Test-ColetaParalelaAtiva' { $false }
    $m = Start-DiagnosticoEquipamento
    $prio = @($m.Resumo.Prioritarios); $linhasPrio = @($Script:Log | Where-Object { $_ -like '`[INFO`] Equipamento `[*' })
    $chamadas = (@('Registro', 'Reinicio', 'Dsreg', 'Rede', 'Wifi', 'Alvos', 'Leituras') | ForEach-Object { '{0}={1}' -f $_, (Get-Chamadas ('Dg:' + $_)) }) -join ','
    $ok = [ordered]@{ chamadas = ($chamadas -ceq 'Registro=1,Reinicio=1,Dsreg=1,Rede=1,Wifi=1,Alvos=1,Leituras=1'); alvos = (@($Script:DgAlvosT).Count -eq 1)
        estado = [object]::ReferenceEquals($Script:Estado.Equipamento, $m) -and ($m.ColetadoEmUtc -ceq '2026-12-07T12:00:00.0000000Z') -and ($m.Segundos -eq 2.5) -and ($m.Modo -ceq 'Sequencial')
        soInfo = ((Get-NiveisLogT) -join ',') -ceq 'INFO'
        inicio = ($Script:Log[0] -ceq '[INFO] Diagnóstico do equipamento e do Windows: leitura iniciada (somente leitura; consultas com prazo: até 100 s em sequência).')
        prioritarios = ($prio.Count -ge 3) -and ($linhasPrio.Count -eq $prio.Count) -and (@($linhasPrio | Where-Object { $_ -ceq '[INFO] Equipamento [AVISO] Entra: PRT = NO: o SSO do Microsoft 365 pode falhar para esta conta' }).Count -eq 1) -and
                       (@($linhasPrio | Where-Object { $_ -ceq '[INFO] Equipamento [ATENÇÃO] Windows: reinício pendente do Windows: Windows Update' }).Count -eq 1)
        fim = ($Script:Log[$Script:Log.Count - 1] -cmatch ('^\[INFO\] Diagnóstico do equipamento e do Windows: ' + [regex]::Escape($m.Resumo.Texto) + ' \(2[.,]5 s; leituras em sequência\)\.$'))
        logGenerico = ((Get-VazamentosT @($Script:Log)).Count -eq 0); semModulo = ($Script:ModulosDetalhe.Count -eq 0) -and ($Script:Modulos.Count -eq 0) }
    $det = "$chamadas | " + ((Get-VazamentosT @($Script:Log)) -join ' | ')
    # 7.3.7 — com a coleta paralela ativa o teto anunciado é o MAIOR prazo (30 s), não a soma (antes: "até 30 s" nos dois modos)
    Reset-CenarioE; Set-DiagnosticoSimuladoT; Set-Mock 'Test-ColetaParalelaAtiva' { $true }
    $null = Start-DiagnosticoEquipamento
    $ok['inicioParalelo'] = ($Script:Log[0] -ceq '[INFO] Diagnóstico do equipamento e do Windows: leitura iniciada (somente leitura; consultas com prazo: até 30 s em paralelo).')
    Test-TudoT $ok $det }

Test-Caso -Id 'O2' -Tipo Reproducao 'Diagnóstico pelo Write-Log REAL: nenhum aviso nem erro em $Script:Mensagens (o que vai para o JSON e a telemetria) e os contadores de erro/aviso não mudam — o status final e o código de saída não dependem da opção 7; o diagnóstico também não registra módulo' {
    Reset-CenarioE; Set-DiagnosticoSimuladoT; Set-Mock 'Write-Log' $Script:WriteLogRealT
    $e0 = $Script:Stats.Erros; $a0 = $Script:Stats.Avisos
    try { $null = & { Start-DiagnosticoEquipamento } 6> $null } finally { Reset-Mock 'Write-Log' }
    Test-TudoT ([ordered]@{ semMensagens = (@($Script:Mensagens.Erros).Count -eq 0) -and (@($Script:Mensagens.Avisos).Count -eq 0); contadores = ($Script:Stats.Erros -eq $e0) -and ($Script:Stats.Avisos -eq $a0)
        modelo = ($null -ne $Script:Estado.Equipamento); semModulo = ($Script:ModulosDetalhe.Count -eq 0) }) }

Test-Caso -Id 'O3' -Tipo Reproducao 'Cada leitura que FALHA (Registro, reinício, dsregcmd, rede, pastas do espaço e as leituras com prazo) vira uma linha INFO "<leitura> falhou (…)" e "não verificado" no modelo; nada escapa, o modelo é gravado e nenhuma afirmação "sem problemas" sai das leituras perdidas; o Wi-Fi não é lido sem o inventário' {
    Reset-CenarioE; Set-DiagnosticoSimuladoT -Falhas @('Registro', 'Reinicio', 'Dsreg', 'Rede', 'Alvos', 'Leituras')
    $m = $null; $exc = $null; try { $m = Start-DiagnosticoEquipamento } catch { $exc = $_.Exception.Message }
    $falhas = @($Script:Log | Where-Object { $_ -like '`[INFO`] Diagnóstico do equipamento: * falhou (falha simulada em *' })
    $todos = Get-TodosAchadosT $m
    Test-TudoT ([ordered]@{ semExcecao = ($null -eq $exc) -and ($null -ne $m) -and [object]::ReferenceEquals($Script:Estado.Equipamento, $m); seisFalhas = ($falhas.Count -eq 6)
        soInfo = ((Get-NiveisLogT) -join ',') -ceq 'INFO'; semWifi = ((Get-Chamadas 'Dg:Wifi') -eq 0); leiturasTentadas = ((Get-Chamadas 'Dg:Leituras') -eq 1)
        naoVerificado = ($m.Rede.Consultada -eq $false) -and ($m.Entra.Lido -eq $false) -and ($m.WindowsUpdate.Fonte -ceq 'NaoVerificada') -and ($m.Ficha.Lida -eq $false) -and ($m.Resumo.Nivel -ceq 'SemDado')
        nenhumConforme = ((Get-AchT $todos 'Conforme').Count -eq 0) }) (@($falhas) -join ' | ') }

Test-Caso -Id 'O4' -Tipo Positivo 'Sem placa Wi-Fi o Wi-Fi NÃO é consultado (nada roda) e o modelo leva o estado "sem Wi-Fi"; inventário NÃO consultado = rede "não verificada" com o erro e sem Wi-Fi; certificados UEFI do diagnóstico (consulta realizada, KEKOEMAusente) chegam à ficha e a consulta NÃO realizada não; sem administrador, os contadores dos discos dizem "exigem administrador"' {
    Reset-CenarioE; Set-DiagnosticoSimuladoT -Inv 'Ethernet'; $m1 = Start-DiagnosticoEquipamento; $w1 = Get-Chamadas 'Dg:Wifi'
    Reset-CenarioE; Set-DiagnosticoSimuladoT -InvNaoConsultado; $m2 = Start-DiagnosticoEquipamento; $w2 = Get-Chamadas 'Dg:Wifi'
    Reset-CenarioE; Set-DiagnosticoSimuladoT; $Script:DgLeitT = New-LeiturasT -Discos (New-DiscosBrutosT -Discos @(New-DiscoBrutoT -SemContadores -ErroCont 'Not supported'))
    $Script:Ambiente.Administrador = $false
    $Script:Estado.Seguranca = [pscustomobject]@{ CertificadosUEFI = [pscustomobject]@{ ConsultaRealizada = $true; Estado = [pscustomobject]@{ Resultado = 'KEKOEMAusente' } } }
    $m3 = Start-DiagnosticoEquipamento
    $Script:Estado.Seguranca = [pscustomobject]@{ CertificadosUEFI = [pscustomobject]@{ ConsultaRealizada = $false; Estado = [pscustomobject]@{ Resultado = 'KEKOEMAusente' } } }
    $m4 = Start-DiagnosticoEquipamento
    Test-TudoT ([ordered]@{ semPlacaWifi = ($w1 -eq 0) -and ($m1.Rede.Situacao -ceq 'REDE_LOCAL_OK') -and ($null -ne $m1.Rede.Wifi) -and ("$($m1.Rede.Wifi.Estado)" -ne 'Conectado')
        invNaoConsultado = ($w2 -eq 0) -and ($m2.Rede.Consultada -eq $false) -and (Test-AchT $m2.Rede.Achados 'SemDado' 'falha simulada$') -and ($null -eq $m2.Rede.Wifi)
        uefi = (Test-AchT $m3.Ficha.Achados 'Atencao' '^falta a KEK do fabricante') -and ((Get-AchT $m4.Ficha.Achados '' 'KEK').Count -eq 0)
        semAdministrador = (Test-AchT $m3.Discos.Achados 'SemDado' 'exigem administrador$') }) }

Test-Caso -Id 'O5' -Tipo Positivo 'Tela da opção 7 (Add-LinhasEquipamento) nas larguras 120, 80, 60 e 40: nenhuma linha passa de L-1; com o modelo, os títulos das áreas, o resumo, a ficha (série, processador, memória, pentes, unidades, bateria), "e mais N (o relatório lista todos)" depois de 12 dispositivos, os desconectados (código 45), locatário/domínio/matrícula na linha de detalhe, a fonte do Windows Update, o espaço "pelo menos", os próximos passos "->" e o rodapé "Somente leitura"; sem BSSID; sem modelo = "[--] … não executado nesta sessão"' {
    $disp = @(1..14 | ForEach-Object { @{ Nome = ('Dispositivo {0:00}' -f $_); Classe = 'Unknown'; Codigo = 28 } }) + @(@{ Nome = 'Leitor'; Classe = 'USB'; Codigo = 45 })
    $esp = New-EspacoBrutoT -Itens @(@{ Nome = 'Lixeira'; Existe = $true; Bytes = 10MB; Arquivos = 3; Completo = $false; TempoEsgotado = $true })
    $m = New-ModeloT -Leituras (New-LeiturasT -Disp (New-DispBrutosT -Itens $disp) -Espaco $esp) -Registro (New-RegistroT -Politica @{ WUServer = $Script:WsusT; UseWUServer = 1 } -Matriculas @(New-MatriculaT)) `
                     -Dsreg (New-DsregT -Campos @{ DomainJoined = 'YES'; DomainName = $Script:DominioT })
    $largas = @(foreach ($L in @(120, 80, 60, 40)) { $d = New-Object System.Collections.ArrayList; Add-LinhasEquipamento -Destino $d -Modelo $m -Largura $L; '{0}:{1}' -f $L, (Get-LargasT $d $L) })
    $d = New-Object System.Collections.ArrayList; Add-LinhasEquipamento -Destino $d -Modelo $m -Largura 120; $t = Get-TextoCorridoT $d
    $v = New-Object System.Collections.ArrayList; Add-LinhasEquipamento -Destino $v -Modelo $null -Largura 40; $tv = Get-TextoCorridoT $v
    $pente = 'DIMM A: {0} DDR4 3200 MHz' -f (Format-Bytes 8GB)
    $esperados = @('EQUIPAMENTO E WINDOWS', $m.Resumo.Texto, 'DISCOS FÍSICOS', 'DISPOSITIVOS COM ERRO', '14 com erro', 'ENTRA ID E INTUNE', 'WINDOWS UPDATE', 'ESPAÇO DO SISTEMA', ('Número de série: ' + $Script:SerieT),
                   'Processador: CPU Fictícia 8 núcleos · 8 núcleo(s), 16 thread(s)', $pente, 'Unidade C: (NTFS):', 'Bateria: carga atual de 80%', 'e mais 2 (o relatório lista todos)',
                   '1 dispositivo(s) desconectado(s) agora (código 45) ficaram fora da lista', ('locatário ' + $Script:TenantNomeT), ('domínio ' + $Script:DominioT), ('matrícula no Intune: ' + $Script:UpnT),
                   'WSUS', 'pelo menos', '-> ', 'Somente leitura: nada foi alterado.', 'portátil')
    $faltam = @($esperados | Where-Object { $t.IndexOf($_, [StringComparison]::OrdinalIgnoreCase) -lt 0 })
    Test-TudoT ([ordered]@{ larguras = (@($largas | Where-Object { $_ -notmatch ':0$' }).Count -eq 0); conteudo = ($faltam.Count -eq 0); semBssid = ($t.IndexOf($Script:BssidT, [StringComparison]::OrdinalIgnoreCase) -lt 0)
        dozeDispositivos = (@(@(Get-LinhasTextoT $d) | Where-Object { $_ -match 'Dispositivo \d\d' }).Count -eq 12)
        semModelo = $tv.Contains('[--]') -and $tv.Contains('diagnóstico do equipamento não executado nesta sessão (a opção 7 executa; somente leitura)') -and ((Get-LargasT $v 40) -eq 0) }) ("larguras: $($largas -join ' ') | faltam: $($faltam -join ' ; ')") }

Test-Caso -Id 'O6' -Tipo Contrato 'Opção 7 do menu Técnico: identidade, IP, diagnóstico, o diagnóstico do EQUIPAMENTO (uma vez) e só então os detalhes e a pausa, nessa ordem; o diagnóstico do equipamento que lança é contido por Invoke-ComProtecao (ERRO no log com o nome do módulo, como qualquer falha interna) e os detalhes aparecem mesmo assim' {
    $rodar = { param([bool]$Falha)
        Reset-CenarioE; $Script:Silencioso = $false; $Script:FalhaEqT = $Falha
        Set-Mock 'Start-SystemDiagnostics' { param([switch]$Forcar, $Origem, [switch]$SemResumo) Add-Chamada 'Ordem:Diag' }
        Set-Mock 'Update-IdentidadeSessao' { Add-Chamada 'Ordem:Identidade' }; Set-Mock 'Update-EnderecosAmbiente' { Add-Chamada 'Ordem:IP' }
        Set-Mock 'Show-DetalhesDiagnostico' { Add-Chamada 'Ordem:Detalhes' }; Set-Mock 'Wait-Enter' { Add-Chamada 'Ordem:Pausa' }
        Set-Mock 'Start-DiagnosticoEquipamento' { Add-Chamada 'Ordem:Equipamento'; if ($Script:FalhaEqT) { throw 'falha interna simulada' } }
        Set-RespostasT @('7', '0')
        try { $null = & { Show-MenuTecnico } *> $null } finally { $Script:Silencioso = $true }
        [pscustomobject]@{ Ordem = (@($Script:Chamadas | Where-Object { $_ -like 'Ordem:*' }) -join ','); Erros = @($Script:Log | Where-Object { $_ -like '`[ERRO`]*' }) } }
    $ok = & $rodar $false; $f = & $rodar $true
    Test-TudoT ([ordered]@{ ordem = ($ok.Ordem -ceq 'Ordem:Identidade,Ordem:IP,Ordem:Diag,Ordem:Equipamento,Ordem:Detalhes,Ordem:Pausa'); semErro = ($ok.Erros.Count -eq 0)
        falhaContida = ($f.Ordem -ceq 'Ordem:Identidade,Ordem:IP,Ordem:Diag,Ordem:Equipamento,Ordem:Detalhes,Ordem:Pausa') -and (@($f.Erros | Where-Object { $_ -like "*Falha no módulo 'Diagnóstico do equipamento': *falha interna simulada*" }).Count -eq 1) }) ("ok: $($ok.Ordem) | falha: $($f.Ordem)") }

Test-Caso -Id 'O7' -Tipo Positivo 'Detalhes da opção 7 (Show-DetalhesDiagnostico): o bloco "Equipamento e Windows" do estado vem depois dos detalhes do diagnóstico e antes de "Políticas de perfis"; sem o diagnóstico do equipamento, a linha "[--]"; nada é coletado aqui (só leitura do estado)' {
    Reset-CenarioE; $Script:Silencioso = $false
    $Script:Estado.Equipamento = New-ModeloT
    try { Show-DetalhesDiagnostico } finally { $Script:Silencioso = $true }
    $l1 = @(foreach ($t in @($Script:TelasT)) { Get-LinhasTextoT $t })
    $iEq = [Array]::FindIndex([string[]]$l1, [Predicate[string]] { param($x) $x -match 'EQUIPAMENTO E WINDOWS' }); $iPol = [Array]::FindIndex([string[]]$l1, [Predicate[string]] { param($x) $x -match 'POLÍTICAS' })
    Reset-CenarioE; $Script:Silencioso = $false
    try { Show-DetalhesDiagnostico } finally { $Script:Silencioso = $true }
    $l2 = @(foreach ($t in @($Script:TelasT)) { Get-LinhasTextoT $t })
    Test-TudoT ([ordered]@{ ordem = ($iEq -gt 0) -and ($iPol -gt $iEq); semColeta = ((Get-Chamadas 'Equipamento:Diagnostico') -eq 0)
        semModelo = (@($l2 | Where-Object { $_ -like '*[--]*diagnóstico do equipamento não executado nesta sessão*' }).Count -eq 1) }) ("eq=$iEq pol=$iPol") }
}

# =============================================================================
#  R — RELATÓRIO E PRIVACIDADE
# =============================================================================
if (Test-Grupo 'R') {
Write-Host ''; Write-Host '=== R — RELATÓRIO (SNAPSHOT 6, JSON, HTML) E TELEMETRIA ===' -ForegroundColor Cyan
function New-ModeloSecretoT { New-ModeloT -Registro (New-RegistroT -Politica @{ WUServer = $Script:WsusT; UseWUServer = 1 } -Matriculas @(New-MatriculaT) -Omadm @(@{ Conta = '{A1}'; UltimoSucesso = '20261206T120000Z' })) `
                                           -Dsreg (New-DsregT -Campos @{ DomainJoined = 'YES'; DomainName = $Script:DominioT; AzureAdPrt = 'NO' }) -Identidade (New-IdentidadeT -Mesma $false) }

Test-Caso -Id 'R1' -Tipo Contrato 'Seção Equipamento do snapshot e do JSON (ConvertTo-EquipamentoRelatorio): sem modelo = nula; as áreas na ordem; da rede só a situação, as contagens, a placa principal (tipo, DHCP, gateway, APIPA e MAC) e o Wi-Fi (estado, SSID e sinal) — NENHUM endereço IP, gateway, servidor DNS, nome nem descrição de placa e nenhum BSSID; os identificadores só nos campos próprios; os achados de todas as áreas com Área, Nível, Texto e Próximo passo; os textos dos achados genéricos' {
    $m = New-ModeloSecretoT; $s = ConvertTo-EquipamentoRelatorio -Modelo $m; $j = $s | ConvertTo-Json -Depth 12 -Compress
    $props = (@($s.PSObject.Properties | ForEach-Object { $_.Name }) -join ',')
    $redeProibidos = @('10.1.1.20', '10.1.1.1', 'Intel(R) Wi-Fi 6', $Script:BssidT, '"Interfaces":[', 'Gateways', 'ServidoresDns', 'IPv4')
    $vazRede = @($redeProibidos | Where-Object { $j.IndexOf($_, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
    $textos = @(foreach ($x in @($s.Achados)) { $x.Texto; $x.ProximoPasso })
    $camposAch = @(@($s.Achados) | ForEach-Object { (@($_.PSObject.Properties | ForEach-Object { $_.Name }) -join ',') } | Sort-Object -Unique)
    Test-TudoT ([ordered]@{ nula = ($null -eq (ConvertTo-EquipamentoRelatorio -Modelo $null))
        ordem = ($props -ceq 'Versao,ColetadoEmUtc,Modo,Segundos,Resumo,Fontes,Windows,Ficha,Discos,Dispositivos,Rede,Contas,Entra,WindowsUpdate,Espaco,Achados')
        rede = ($s.Rede.Consultada -eq $true) -and ($s.Rede.Situacao -ceq 'REDE_LOCAL_OK') -and ($s.Rede.Interfaces -eq 1) -and ($s.Rede.Conectadas -eq 1) -and ($s.Rede.ComGateway -eq 1) -and
               ((@($s.Rede.Principal.PSObject.Properties | ForEach-Object { $_.Name }) -join ',') -ceq 'Tipo,Dhcp,TemGateway,Apipa,Mac') -and ($s.Rede.Principal.Mac -ceq $Script:MacT) -and
               ((@($s.Rede.Wifi.PSObject.Properties | ForEach-Object { $_.Name }) -join ',') -ceq 'Estado,Ssid,SinalPct') -and ($s.Rede.Wifi.Ssid -ceq $Script:SsidT)
        semEnderecos = ($vazRede.Count -eq 0); camposProprios = ($s.Ficha.NumeroSerie -ceq $Script:SerieT) -and ($s.Entra.TenantNomeEntra -ceq $Script:TenantNomeT) -and ($s.Entra.UpnMatriculaIntune -ceq $Script:UpnT) -and
                                                   ($s.WindowsUpdate.WUServer -ceq $Script:WsusT) -and ($s.Contas.ContaExecucao -ceq $Script:ContaExecT) -and ($s.Entra.Dominio -ceq $Script:DominioT)
        achados = (@($s.Achados).Count -eq (Get-TodosAchadosT $m).Count) -and ($camposAch.Count -eq 1) -and ($camposAch[0] -ceq 'Area,Nivel,Texto,ProximoPasso')
        resumo = ((@($s.Resumo.PSObject.Properties | ForEach-Object { $_.Name }) -join ',') -ceq 'Nivel,Texto,Contagens'); textosGenericos = ((Get-VazamentosT $textos).Count -eq 0) }) ("rede: $($vazRede -join ',') | textos: $((Get-VazamentosT $textos) -join ' | ')") }

function Reset-CenarioRelT {
    Reset-CenarioE
    $Script:Estado.RunId = 'TESTE0007370'; $Script:Estado.Inicio = Get-Date; $Script:Estado.Termino = $null; $Script:Estado.StatusFinal = $null
    Set-EvidenciaTemporalTeste -Utc $Script:AgoraT
}
Test-Caso -Id 'R2' -Tipo Contrato 'Snapshot ESQUEMA 6 (só acréscimos; 8.0.0+: ESQUEMA 7, também só acréscimos — com a opção 7, o índice de saúde Saude vem depois de Equipamento): com o diagnóstico da opção 7, a seção Equipamento (a mesma do ConvertTo-EquipamentoRelatorio) no snapshot e no objeto do JSON; sem ele, Equipamento nulo no snapshot e AUSENTE do JSON; as chaves do JSON são EXATAMENTE as da 7.3.6, na mesma ordem, mais Equipamento no fim (revisão 7.3.7: o objeto é um dicionário ordenado — PSObject.Properties não enxergava a chave)' {
    $d800 = (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte')
    Reset-CenarioRelT; $Script:Estado.Equipamento = New-ModeloT
    $snap = New-SnapshotExecucao; $j = ConvertTo-ObjetoRelatorioJson -Snapshot $snap
    # a seção do snapshot é EXATAMENTE a conversão do modelo do estado (mesmo JSON), não só "alguma seção"
    $espEq = (ConvertTo-EquipamentoRelatorio -Modelo $Script:Estado.Equipamento) | ConvertTo-Json -Depth 12 -Compress
    Reset-CenarioRelT; $snap2 = New-SnapshotExecucao; $j2 = ConvertTo-ObjetoRelatorioJson -Snapshot $snap2
    # as chaves do JSON da 7.3.6 (sem seleção de módulos), na ordem: a 7.3.7 só acrescenta Equipamento
    $chaves736 = @('RunId', 'Esquema', 'Versao', 'ScriptHash', 'ConfigHash', 'Computador', 'SistemaOperacional', 'Geracao', 'TipoIngresso', 'Modo', 'Interface', 'Simulacao', 'ContextoElevado',
        'Identidade', 'ConfigOrigem', 'ConfigDegradada', 'Tarefas', 'SimulacaoNaSessao', 'Inicio', 'Termino', 'StartTime', 'EndTime', 'Duration', 'DuracaoSegundos', 'Status', 'ExitCode', 'Modulos',
        'ModulosDetalhe', 'Metricas', 'MetricasSimuladas', 'MetricasSessao', 'Resultado', 'Tempo', 'Operacoes', 'HistoricoPoliticas', 'Backups', 'Privacidade', 'Assinatura', 'Navegadores',
        'PoliticaInativosAD', 'PoliticasPerfis', 'ConfigVersao', 'PreVoo', 'ReferenciaTemporal', 'PastaLogControlada', 'Erros', 'Avisos', 'Log', 'Artefatos') -join ','
    $kj = @($j.Keys) -join ','; $kj2 = @($j2.Keys) -join ','
    Test-TudoT ([ordered]@{ esquema = ([int]$Script:EsquemaSnapshot -eq $(if ($d800) { 7 } else { 6 })) -and ([int]$snap.Esquema -eq $(if ($d800) { 7 } else { 6 }))
        comSecao = ($null -ne $snap.Equipamento) -and (($snap.Equipamento | ConvertTo-Json -Depth 12 -Compress) -ceq $espEq) -and ($snap.Equipamento.Versao -eq 1)
        noJson = $j.Contains('Equipamento') -and ($null -ne $j.Equipamento) -and ($j.Equipamento.Rede.Situacao -ceq 'REDE_LOCAL_OK')
        semSecao = ($null -eq $snap2.Equipamento) -and ($j2 -is [System.Collections.IDictionary]) -and -not $j2.Contains('Equipamento')
        chavesSemSecao = ($kj2 -ceq $chaves736); chavesComSecao = ($kj -ceq ($chaves736 + ',Equipamento' + $(if ($d800) { ',Saude' } else { '' }))) }) ("sem: $kj2 | com: $kj") }

Test-Caso -Id 'R3' -Tipo Contrato 'HTML (ConvertTo-SecaoHtmlEquipamento e o relatório): tudo escapado (fabricante, dispositivo e disco hostis), classes ok/warn/bad pelos níveis, "não verificado" para o que não foi lido (ficha, bateria não lida, MDM não verificado, política não lida), "sem bateria (não se aplica)" só com a classe lida, "nenhum" MDM só com as matrículas lidas, a fonte "política não verificada"; sem seção = texto vazio; o relatório inteiro leva a seção só quando houve diagnóstico' {
    $hostil = New-FichaBrutaT -Fab '<script>alert(1)</script>' -Mod 'X & "Y"'
    $m = New-ModeloT -Leituras (New-LeiturasT -Ficha $hostil -Discos (New-DiscosBrutosT -Discos @(New-DiscoBrutoT -Nome '<img src=x>' -Desgaste 95)) -Disp (New-DispBrutosT -Itens @(@{ Nome = 'Disp <b>X</b>'; Classe = 'Net'; Codigo = 28 })))
    $h = ConvertTo-SecaoHtmlEquipamento -Equipamento (ConvertTo-EquipamentoRelatorio -Modelo $m)
    $mBat = New-ModeloT -Leituras (New-LeiturasT -Ficha (New-FichaBrutaT -Baterias @() -Erros @('Win32_Battery: Acesso negado'))) -Registro $null -Dsreg (New-DsregT -Campos @{ MdmUrl = $null })
    $hBat = ConvertTo-SecaoHtmlEquipamento -Equipamento (ConvertTo-EquipamentoRelatorio -Modelo $mBat)
    $mSem = New-ModeloT -Leituras (New-LeiturasT -Ficha (New-FichaBrutaT -Baterias @())) -Registro (New-RegistroT) -Dsreg (New-DsregT -Campos @{ MdmUrl = $null })
    $hSem = ConvertTo-SecaoHtmlEquipamento -Equipamento (ConvertTo-EquipamentoRelatorio -Modelo $mSem)
    $mNada = Get-ModeloEquipamento -AgoraUtc $Script:AgoraT; $hNada = ConvertTo-SecaoHtmlEquipamento -Equipamento (ConvertTo-EquipamentoRelatorio -Modelo $mNada)
    $fato = { param([string]$H, [string]$Dt) if ($H -match ('<div><dt>' + [regex]::Escape($Dt) + '</dt><dd>(.*?)</dd></div>')) { $Matches[1] } else { '<ausente>' } }
    $nv = '<span class="meta">não verificado</span>'
    Reset-CenarioRelT; $Script:Estado.Equipamento = $m; $rel = ConvertTo-RelatorioHtml -Snapshot (New-SnapshotExecucao)
    Reset-CenarioRelT; $rel2 = ConvertTo-RelatorioHtml -Snapshot (New-SnapshotExecucao)
    Test-TudoT ([ordered]@{ titulo = $h.Contains('<h2 id="equipamento">Equipamento e Windows</h2>'); escapado = -not ($h.Contains('<script>') -or $h.Contains('<img') -or $h.Contains('<b>X')) -and $h.Contains('&lt;script&gt;') -and $h.Contains('&lt;img src=x&gt;')
        classes = $h.Contains('class="bad"') -and $h.Contains('class="warn"') -and $h.Contains('class="ok"')
        bateriaNaoLida = ((& $fato $hBat 'Bateria') -ceq $nv); mdmNaoVerificado = ((& $fato $hBat 'Gerenciamento (MDM)') -ceq $nv); politicaNaoLida = ((& $fato $hBat 'Windows Update') -like 'política não verificada*')
        semBateria = ((& $fato $hSem 'Bateria') -ceq 'sem bateria (não se aplica)'); mdmNenhum = ((& $fato $hSem 'Gerenciamento (MDM)') -ceq 'nenhum')
        fichaNaoLida = ((& $fato $hNada 'Fabricante e modelo') -ceq $nv) -and ((& $fato $hNada 'Número de série') -ceq $nv) -and ((& $fato $hNada 'Junção') -ceq $nv)
        vazio = ((ConvertTo-SecaoHtmlEquipamento -Equipamento $null) -ceq ''); relatorio = $rel.Contains('<h2 id="equipamento">') -and -not $rel2.Contains('id="equipamento"') }) }

Test-Caso -Id 'R4' -Tipo Contrato 'Telemetria (Get-PacoteTelemetria, com o relatório JSON da sessão na sandbox): série, MAC, SSID, locatário, TenantId, DeviceId, UPN da matrícula, servidor WSUS, domínio e as contas da sessão e da execução NÃO saem (viram pseudônimos h…); os códigos (níveis, estados, situação) ficam como estão; o relatório LOCAL guarda os valores (controle)' {
    Reset-CenarioE; $rel = [pscustomobject]@{ Equipamento = (ConvertTo-EquipamentoRelatorio -Modelo (New-ModeloSecretoT)) }
    $arq = Join-Path $Script:H.TmpBase 'relatorio-737.json'; [IO.File]::WriteAllText($arq, ($rel | ConvertTo-Json -Depth 14), (New-Object System.Text.UTF8Encoding $false))
    $Script:Estado.JsonFile = $arq; $Script:Config.TelemetriaMascararIdentidade = $true
    $p = Get-PacoteTelemetria; $o = $p | ConvertFrom-Json; $e = $o.Relatorio.Equipamento
    $local = [IO.File]::ReadAllText($arq)
    $vaz = @($Script:SegredosT | Where-Object { $p.IndexOf($_, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
    $pseud = @($e.Ficha.NumeroSerie, $e.Rede.Principal.Mac, $e.Rede.Wifi.Ssid, $e.Entra.TenantNomeEntra, $e.Entra.TenantIdEntra, $e.Entra.DeviceIdEntra, $e.Entra.UpnMatriculaIntune, $e.Entra.Dominio,
               $e.WindowsUpdate.WUServer, $e.Contas.ContaSessao, $e.Contas.ContaExecucao)
    Test-TudoT ([ordered]@{ semSegredos = ($vaz.Count -eq 0); pseudonimos = (@($pseud | Where-Object { "$_" -notmatch '^h[0-9a-f]{8}$' }).Count -eq 0)
        codigos = ($e.Resumo.Nivel -ceq 'Atencao') -and ($e.Rede.Situacao -ceq 'REDE_LOCAL_OK') -and ($e.Fontes.Ficha.Estado -ceq 'Consultada') -and (@($e.Achados | Where-Object { $_.Nivel -ceq 'Atencao' }).Count -ge 1)
        controleLocal = $local.Contains($Script:SerieT) -and $local.Contains($Script:UpnT) -and $local.Contains($Script:TenantNomeT) }) ("vazou: $($vaz -join ', ') | não pseudônimo: $((@($pseud | Where-Object { "$_" -notmatch '^h[0-9a-f]{8}$' })) -join ', ')") }
}

# =============================================================================
#  V — REVISÃO 7.3.7: REPRODUÇÃO DOS ACHADOS (cada caso falha na árvore anterior à correção)
# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — REVISÃO 7.3.7: REPRODUÇÃO DOS ACHADOS P1–P9 E DA MATRÍCULA ENGOLIDA ===' -ForegroundColor Cyan
# as linhas da tela ANTES do rodapé (o rodapé cita "[SEM DADO]" e, quebrado, uma linha dele pode começar por esse texto)
function Get-CorpoTelaT { param($Linhas) $tx = @(Get-LinhasTextoT $Linhas); $ult = -1
    for ($i = $tx.Count - 1; $i -ge 0; $i--) { if (-not "$($tx[$i])".Trim()) { $ult = $i; break } }
    if ($ult -lt 0) { return $tx }; return @($tx | Select-Object -First $ult) }
# linhas com o marcador de cada nível (" [AVISO] texto"; as de detalhe começam com o recuo)
function Get-MarcasTelaT { param([string[]]$Corpo) $mk = $Script:PainelMarcadores; $r = [ordered]@{}
    foreach ($n in @('Falha', 'Atencao', 'Pendente', 'SemDado', 'Conforme', 'Info')) { $pre = ' ' + $mk[$n] + ' '; $r[$n] = @($Corpo | Where-Object { "$_".StartsWith($pre, [StringComparison]::Ordinal) }).Count }
    $r }
function Get-TelaT { param($M, [int]$L = 120) $d = New-Object System.Collections.ArrayList; Add-LinhasEquipamento -Destino $d -Modelo $M -Largura $L; , $d }
function Get-SecaoHtmlT { param($M) ConvertTo-SecaoHtmlEquipamento -Equipamento (ConvertTo-EquipamentoRelatorio -Modelo $M) }
function Get-FatoHtmlT { param([string]$H, [string]$Dt) if ($H -match ('<div><dt>' + [regex]::Escape($Dt) + '</dt><dd>(.*?)</dd></div>')) { $Matches[1] } else { '<ausente>' } }

Test-Caso -Id 'V1' -Tipo Reproducao 'Revisão 7.3.7 (P1): na tela da opção 7, TODO marcador é um achado contado no resumo — por nível, as linhas [FALHA], [AVISO], [ATENÇÃO], [SEM DADO], [OK] e [INFO] somam exatamente as contagens do resumo, sem nenhum outro marcador, nas larguras 120 e 60 (Ethernet, nenhuma placa conectada, APIPA, Wi-Fi sem permissão de localização, tudo perdido e o computador completo), e cada achado aparece com o seu texto; "nenhuma placa de rede física conectada" sai como [FALHA] seguido de "-> Confira o cabo ou o Wi-Fi."; as placas conectadas (IPv4, gateway e DNS) e a rede Wi-Fi ficam SEM marcador (antes a tela da opção 15 entrava inteira, com um marcador por placa, e o [FALHA] do resumo não aparecia)' {
    $semPerm = Get-ModeloEquipamento -Leituras (New-LeiturasT) -Registro (New-RegistroCompletoT) -Dsreg (New-DsregT) -Inventario (Get-InvT 'Wifi') -Wifi ([pscustomobject]@{ Estado = 'SemPermissao' }) `
                                     -Identidade (New-IdentidadeT) -Administrador $true -AgoraUtc $Script:AgoraT -Segundos 1
    $modelos = [ordered]@{ ethernet = (New-ModeloT -Inv 'Ethernet' -Wifi ''); desconectada = (New-ModeloT -Inv 'Desconectada' -Wifi ''); apipa = (New-ModeloT -Inv 'Apipa' -Wifi '')
        wifiSemPermissao = $semPerm; tudoPerdido = (Get-ModeloEquipamento -AgoraUtc $Script:AgoraT)
        completo = (New-ModeloT -Dsreg (New-DsregT -Campos @{ AzureAdPrt = 'NO' }) -Identidade (New-IdentidadeT -Mesma $false) -Uefi 'BloqueadoFirmware') }
    $ok = [ordered]@{}; $det = New-Object System.Collections.ArrayList; $telas = @{}
    foreach ($k in @($modelos.Keys)) { $m = $modelos[$k]; $c = $m.Resumo.Contagens
        foreach ($L in @(120, 60)) {
            $corpo = @(Get-CorpoTelaT (Get-TelaT $m $L)); $mc = Get-MarcasTelaT $corpo
            $dif = @(foreach ($n in @($mc.Keys)) { if ($mc[$n] -ne [int]$c.$n) { '{0}: tela {1}, resumo {2}' -f $n, $mc[$n], [int]$c.$n } })
            $soma = 0; foreach ($n in @($mc.Keys)) { $soma += [int]$c.$n }
            $todas = @($corpo | Where-Object { $_ -cmatch '^ \[[^\]]+\] ' }).Count; if ($todas -ne $soma) { $dif += ('marcadores {0}, achados {1}' -f $todas, $soma) }
            if ($L -eq 120) { $telas[$k] = $corpo; $corrido = (($corpo -join ' ') -replace '\s+', ' ')
                foreach ($a in @(Get-TodosAchadosT $m)) { $t = ("$($a.Texto)" -replace '\s+', ' ').Trim(); if ($corrido.IndexOf($t, [StringComparison]::Ordinal) -lt 0) { $dif += ('sem o texto: ' + $t) } } }
            $ok["$k$L"] = ($dif.Count -eq 0); if ($dif.Count) { [void]$det.Add(('{0}@{1}: {2}' -f $k, $L, ($dif -join '; '))) } } }
    $dl = @($telas['desconectada']); $iF = -1
    for ($i = 0; $i -lt $dl.Count; $i++) { if ($dl[$i] -cmatch '^ \[FALHA\]\s+nenhuma placa de rede física conectada$') { $iF = $i; break } }
    $ok['falhaComPasso'] = ($iF -ge 0) -and ($iF + 1 -lt $dl.Count) -and ($dl[$iF + 1] -cmatch '^\s{2,}-> Confira o cabo ou o Wi-Fi\. ')
    # a linha da placa começa SEM marcador (recuo) e, quebrada em 120 colunas, o texto corrido traz IPv4, gateway e DNS
    $eth = @($telas['ethernet']); $nomeP = [regex]::Escape($Script:NomePlacaT); $corrEth = (($eth -join ' ') -replace '\s+', ' ')
    $ok['placaSemMarcador'] = (@($eth | Where-Object { $_ -cmatch ('^\s{2,}' + $nomeP + ' \([^)]+, principal\): IPv4 192\.168\.0\.10') }).Count -eq 1) -and
                              ($corrEth -cmatch ($nomeP + ' \([^)]+, principal\): IPv4 192\.168\.0\.10\S* \(DHCP\) · gateway 192\.168\.0\.1 · DNS 192\.168\.0\.1, 8\.8\.8\.8( |$)')) -and
                              (@($eth | Where-Object { ($_ -cmatch '^ \[[^\]]+\] ') -and $_.Contains($Script:NomePlacaT) }).Count -eq 0)
    if (-not $ok['placaSemMarcador']) { [void]$det.Add('placa: ' + (@($eth | Where-Object { $_.Contains($Script:NomePlacaT) -or $_ -match 'gateway|DNS' }) -join ' / ')) }
    $wl = @(Get-CorpoTelaT (Get-TelaT (New-ModeloT) 120))
    $ok['wifiSemMarcador'] = (@($wl | Where-Object { $_ -cmatch ('^\s{2,}rede Wi-Fi: "' + [regex]::Escape($Script:SsidT) + '"$') }).Count -eq 1)
    Test-TudoT $ok (@($det) -join ' | ') }

Test-Caso -Id 'V2' -Tipo Reproducao 'Revisão 7.3.7 (P2): classe do CIM que FALHA não vira item "fantasma" — sem Win32_Processor, Win32_PhysicalMemory e Win32_PhysicalMemoryArray o bloco devolve listas VAZIAS e SlotsTotal nulo (antes: 1 processador sem nome, 1 pente de 0 byte e 0 slot); a decisão deixa processadores, memória instalada e slots NULOS e diz por quê; tela e HTML mostram "n/d"; sem BatteryStaticData a bateria fica "capacidade não verificada — a consulta ao firmware falhou", nunca "não informada pelo firmware"' {
    Reset-CenarioE; Set-CimSimuladoT -Classes (Get-ClassesFichaT) -Falhas @('Win32_Processor', 'Win32_PhysicalMemory', 'Win32_PhysicalMemoryArray', 'BatteryStaticData')
    $o = & (Get-BlocoLeituraEquipamento -Fonte Ficha) 15
    $f = ConvertTo-FichaEquipamento -Bruto $o -Estado $null
    $m = New-ModeloT -Leituras (New-LeiturasT -Ficha $o); $corpo = @(Get-CorpoTelaT (Get-TelaT $m 120))
    $memL = @($corpo | Where-Object { $_ -match 'Memória: ' }); $h = Get-SecaoHtmlT $m
    Test-TudoT ([ordered]@{ bloco = (@($o.Processadores).Count -eq 0) -and (@($o.Pentes).Count -eq 0) -and ($null -eq $o.SlotsTotal) -and ($null -eq $o.CapacidadeProjetoMWh) -and ($o.CapacidadeCargaMWh -eq 41000) -and (@($o.Erros).Count -eq 4)
        decisao = ($null -eq $f.Processadores) -and ($null -eq $f.Processador) -and ($null -eq $f.MemoriaInstaladaBytes) -and ($null -eq $f.SlotsUsados) -and ($null -eq $f.SlotsTotal) -and (@($f.Pentes).Count -eq 0)
        motivo = (Test-AchT $f.Achados 'SemDado' '^leitura parcial da ficha: Win32_Processor: ')
        bateria = ($f.Bateria.Nivel -eq 'SemDado') -and (Test-AchT $f.Achados 'SemDado' $(if (Test-ReleaseAtualDesde -ScriptPath $ScriptPath -Id '8.0.0-analista-suporte') { '^capacidade da bateria não verificada — a consulta ao firmware falhou \(falha simulada em BatteryStaticData\)$' } else { '^capacidade da bateria não verificada — a consulta ao firmware falhou$' })) -and ((Get-AchT $f.Achados '' 'não informada pelo firmware').Count -eq 0)
        tela = ($memL.Count -eq 1) -and ($memL[0] -cmatch 'Memória: n/d instalada · .+ utilizável · n/d de n/d slot\(s\) em uso$') -and (@($corpo | Where-Object { $_ -match 'Processador:|Pentes:' }).Count -eq 0)
        html = ((Get-FatoHtmlT $h 'Memória (instalada / utilizável)') -cmatch '^n/d / .+ · n/d de n/d slot\(s\) em uso$') -and ((Get-FatoHtmlT $h 'Processador') -ceq '<span class="meta">não verificado</span>') }) (@($memL) -join ' | ') }

Test-Caso -Id 'V3' -Tipo Reproducao 'Revisão 7.3.7 (P3): as DEFINIÇÕES do antivírus (a categoria E0789628-…, em qualquer caixa, ou o título/KB das definições) não contam como "última atualização instalada" — com elas recentes e a última atualização de verdade há 60 dias = Atencao (a data do próprio Windows, que conta as definições, só vale sem elas no histórico); histórico só de definições desde 92 dias = Atencao "há pelo menos 92 dias", desde 20 dias = SemDado, nunca Conforme; a falha se resolve com um sucesso POSTERIOR do mesmo UpdateID (caixa não importa), do mesmo KB ou do mesmo título sem a "(Versão …)" — a definição 1.421.5.0 que falhou some com a 1.421.6.0 instalada depois; sem nada em comum, continua falha' {
    $cu = { param($B) ConvertTo-WindowsUpdateEquipamento -Bruto $B -Estado $null -Politica ([pscustomobject]@{}) -PoliticaMdm @() -AgoraUtc $Script:AgoraT }
    $def = { param($Dias, [int]$Res = 2, [string]$Ver = '1.421.6.0') @{ Dias = $Dias; Op = 1; Res = $Res; HR = $(if ($Res -eq 4) { -2147023293 } else { 0 })
        Tit = ('Atualização de Inteligência de Segurança para Microsoft Defender Antivírus - KB2267602 (Versão {0})' -f $Ver) } }
    $defCat = @{ Dias = 2; Op = 1; Res = 2; HR = 0; Tit = 'Atualização Fictícia Z'; Cat = @('E0789628-CE08-4437-BE74-2495B842F43B') }
    $u60 = & $cu (New-WuBrutoT -Hist @((& $def 1), (& $def 2), $defCat, @{ Dias = 60; Op = 1; Res = 2; HR = 0; Tit = '2026-10 Atualização Cumulativa para Windows 11 (KB5050001)' }) -UltInstDias 1)
    $u92 = & $cu (New-WuBrutoT -Hist @((& $def 1), (& $def 50), (& $def 92)) -UltInstDias 1); $u20 = & $cu (New-WuBrutoT -Hist @((& $def 1), (& $def 20)) -UltInstDias 1)
    $uCat = & $cu (New-WuBrutoT -Hist @($defCat) -UltInstDias 1)   # só a categoria marca a definição (título qualquer)
    $uF = & $cu (New-WuBrutoT -UltInstDias 5 -Hist @(
        (& $def 3 4 '1.421.5.0'), (& $def 2 2 '1.421.6.0'),
        @{ Dias = 10; Op = 1; Res = 4; HR = 5; Tit = 'Driver Fictício A'; Id = 'ID-AAA-1' }, @{ Dias = 9; Op = 1; Res = 2; HR = 0; Tit = 'Driver Fictício A (revisado)'; Id = 'id-aaa-1' },
        @{ Dias = 8; Op = 1; Res = 4; HR = 5; Tit = '2026-11 Atualização Cumulativa (KB5050002)' }, @{ Dias = 7; Op = 1; Res = 2; HR = 0; Tit = 'Atualização Cumulativa 2026-11 para Windows 11 (KB5050002)' },
        @{ Dias = 6; Op = 1; Res = 4; HR = 5; Tit = 'Driver Fictício B'; Id = 'ID-B-1' }, @{ Dias = 5; Op = 1; Res = 2; HR = 0; Tit = 'Driver Fictício C'; Id = 'ID-C-1' }))
    $fa = @(Get-AchT $uF.Achados 'Atencao' 'falha\(s\) de instalação')
    Test-TudoT ([ordered]@{ sessenta = ($u60.DiasSemInstalar -eq 60) -and (Test-AchT $u60.Achados 'Atencao' '^nenhuma atualização instalada há 60 dias \(desde ') -and ((Get-AchT $u60.Achados 'Conforme' '^última atualização').Count -eq 0)
        soDefinicoes92 = ($null -eq $u92.DiasSemInstalar) -and (Test-AchT $u92.Achados 'Atencao' '^nenhuma atualização do Windows instalada há pelo menos 92 dias: o histórico lido \(desde .+\) só tem definições do antivírus$')
        soDefinicoes20 = (Test-AchT $u20.Achados 'SemDado' '^data da última atualização do Windows não encontrada: o histórico lido só tem definições do antivírus$') -and ((Get-AchT $u20.Achados 'Conforme' '^última atualização').Count -eq 0)
        categoria = ($null -eq $uCat.DiasSemInstalar) -and (Test-AchT $uCat.Achados 'SemDado' 'só tem definições do antivírus$')
        resolvidas = ($uF.FalhasRecentes -eq 1) -and ($fa.Count -eq 1) -and ($fa[0].Texto -ceq '1 falha(s) de instalação nos últimos 30 dias: Driver Fictício B (0x00000005)') -and ($uF.DiasSemInstalar -eq 5) }) (@($uF.FalhasTitulos) -join ' | ') }

Test-Caso -Id 'V4' -Tipo Reproducao 'Revisão 7.3.7 (P4): contadores do disco com TODOS os valores nulos (comum sem administrador, em USB e em VM) = "não verificado", nunca "saudável" com 0 erro: com administrador "(comum em USB, RAID e máquina virtual)", sem ele "exigem administrador"; erros, desgaste e temperatura NULOS no modelo e no JSON e "não verificado" no HTML; um valor lido basta para "Lidos", e o que faltar fica nulo ("n/d" no HTML), sem inventar 0 erro' {
    $ce = { param($D, [bool]$Adm) ConvertTo-DiscosEquipamento -Bruto (New-DiscosBrutosT -Discos @($D)) -Estado $null -Administrador $Adm }
    $nulos = New-DiscoBrutoT -Desgaste $null -Temp $null -ErrL $null -ErrE $null -Horas $null; $parc = New-DiscoBrutoT -Desgaste $null -Temp 41 -ErrL $null -ErrE $null -Horas $null
    $a = & $ce $nulos $true; $b = & $ce $nulos $false; $p = & $ce $parc $true
    $mA = New-ModeloT -Leituras (New-LeiturasT -Discos (New-DiscosBrutosT -Discos @($nulos))); $mP = New-ModeloT -Leituras (New-LeiturasT -Discos (New-DiscosBrutosT -Discos @($parc)))
    $hA = Get-SecaoHtmlT $mA; $hP = Get-SecaoHtmlT $mP; $nv = '<td class="num">não verificado</td>'
    Test-TudoT ([ordered]@{ administrador = ($a.Itens[0].Contadores -ceq 'Indisponiveis') -and ($a.Itens[0].Nivel -ceq 'SemDado') -and ($null -eq $a.Itens[0].ErrosNaoCorrigidos) -and ($null -eq $a.Itens[0].Desgaste) -and
                                            (Test-AchT $a.Achados 'SemDado' 'contadores não verificados \(comum em USB, RAID e máquina virtual\)$') -and ((Get-AchT $a.Achados 'Conforme').Count -eq 0)
        semAdministrador = ($b.Itens[0].Contadores -ceq 'SemPrivilegio') -and (Test-AchT $b.Achados 'SemDado' 'contadores não verificados: exigem administrador$')
        json = ($null -eq (ConvertTo-EquipamentoRelatorio -Modelo $mA).Discos.Itens[0].ErrosNaoCorrigidos) -and ((ConvertTo-EquipamentoRelatorio -Modelo $mA).Discos.Itens[0].Contadores -ceq 'Indisponiveis')
        htmlNaoVerificado = $hA.Contains(($nv * 4) + '</tr>')
        parcial = ($p.Itens[0].Contadores -ceq 'Lidos') -and ($p.Itens[0].Temperatura -eq 41) -and ($null -eq $p.Itens[0].ErrosNaoCorrigidos) -and ($null -eq $p.Itens[0].Desgaste) -and ($p.Itens[0].Nivel -ceq 'Conforme') -and
                  -not ("$($p.Achados[0].Texto)" -match '\berro')
        htmlParcial = $hP.Contains('<td class="num">n/d</td><td class="num">41 °C</td><td class="num">n/d</td><td class="num">n/d</td></tr>') }) }

Test-Caso -Id 'V5' -Tipo Reproducao 'Revisão 7.3.7 (P5 e a matrícula engolida): a chave da política do Windows Update que FALHA deixa PoliticaWU NULA — a fonte fica "não verificada", nunca "sem política"/"padrão" —, e as chaves AUSENTES continuam política vazia ("sem política"); a matrícula de MDM cuja subchave não pôde ser lida vai para Erros ("Enrollments: …") e o Intune fica "não verificado", nunca "sem gerenciamento"' {
    $chWu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    Reset-CenarioE; Set-RegistroSimuladoT -Chaves ([ordered]@{ $chWu = [ordered]@{ WUServer = $Script:WsusT } }) -Falhas @($chWu); $r1 = Read-RegistroEquipamento
    Reset-CenarioE; Set-RegistroSimuladoT -Chaves ([ordered]@{}); $r2 = Read-RegistroEquipamento
    Reset-CenarioE; Set-RegistroSimuladoT -Chaves (Get-ChavesRegistroT) -Filhos $Script:FilhosRegT -Falhas @((ConvertTo-PsPathT $Script:ChEnr) + '\{E1}'); $r3 = Read-RegistroEquipamento
    $cu = { param($R) ConvertTo-WindowsUpdateEquipamento -Bruto (New-WuBrutoT) -Estado $null -Politica $R.PoliticaWU -PoliticaMdm @($R.PoliticaWUMdm) -AgoraUtc $Script:AgoraT }
    $w1 = & $cu $r1; $w2 = & $cu $r2
    $e3 = ConvertTo-EntraEquipamento -Dsreg (New-DsregT -Campos @{ MdmUrl = $null }) -Registro $r3 -AgoraUtc $Script:AgoraT
    Test-TudoT ([ordered]@{ politicaNula = ($null -eq $r1.PoliticaWU) -and (@($r1.Erros | Where-Object { $_ -ceq ($chWu + ': acesso negado (simulado)') }).Count -eq 1)
        naoVerificada = ($w1.Fonte -ceq 'NaoVerificada') -and (Test-AchT $w1.Achados 'SemDado' '^política de atualização não verificada — a leitura do Registro falhou$') -and ((Get-AchT $w1.Achados '' '^sem política').Count -eq 0)
        ausenteVazia = ($null -ne $r2.PoliticaWU) -and (@($r2.Erros).Count -eq 0) -and ($w2.Fonte -ceq 'Padrao') -and (Test-AchT $w2.Achados 'Info' '^sem política de atualização')
        matriculaErro = (@($r3.Erros | Where-Object { $_ -ceq 'Enrollments: acesso negado (simulado)' }).Count -eq 1) -and (@($r3.Matriculas).Count -eq 0)
        mdmNaoVerificado = ($null -eq $e3.Mdm) -and (Test-AchT $e3.Achados 'SemDado' 'não verificado — as matrículas do Registro não foram lidas$') -and ((Get-AchT $e3.Achados '' '^sem gerenciamento').Count -eq 0) }) ((@($r1.Erros) + @($r3.Erros)) -join ' | ') }

Test-Caso -Id 'V6' -Tipo Reproducao 'Revisão 7.3.7 (P6 e P9): as pendentes dizem DE QUANDO é a última busca (", em <data>"; sem a data, "(o Windows não informou a data dela)") e o HTML traz a "última busca" ao lado da última instalação; o resumo e o HTML chamam o nível Atencao de "aviso" — o mesmo [AVISO] da tela —, nunca "atenção" (o [ATENÇÃO] é o das pendentes)' {
    $cu = { param($B) ConvertTo-WindowsUpdateEquipamento -Bruto $B -Estado $null -Politica ([pscustomobject]@{}) -PoliticaMdm @() -AgoraUtc $Script:AgoraT }
    $em = ', em ' + (Format-DataEquipamento ($Script:AgoraT.AddDays(-2)))
    $p = & $cu (New-WuBrutoT -UltBuscaDias 2 -Pendentes @(@{ Titulo = 'P1'; Severidade = 'Important'; Baixada = $false; Tipo = 1 })); $n = & $cu (New-WuBrutoT -UltBuscaDias 2); $s = & $cu (New-WuBrutoT -UltBuscaDias $null)
    $pa = @(Get-AchT $p.Achados 'Pendente' '^1 atualização')
    $m = New-ModeloT -Leituras (New-LeiturasT -Discos (New-DiscosBrutosT -Discos @(New-DiscoBrutoT -Desgaste 75)))
    $h = Get-SecaoHtmlT $m; $wuFato = Get-FatoHtmlT $h 'Windows Update'
    $r = Get-ResumoEquipamento -Achados @((New-AchadoEquipamento 'X' 'Atencao' 'A1'), (New-AchadoEquipamento 'X' 'Pendente' 'P1'))
    Test-TudoT ([ordered]@{ pendenteComData = ($pa.Count -eq 1) -and ($pa[0].Texto -ceq ('1 atualização(ões) disponível(is) e não instalada(s) na última busca do Windows' + $em + ' (0 já baixada(s); 1 crítica(s) ou importante(s))'))
        nenhumaComData = (Test-AchT $n.Achados 'Conforme' ('^nenhuma atualização pendente na última busca do Windows' + [regex]::Escape($em) + '$'))
        semData = (Test-AchT $s.Achados 'Conforme' '^nenhuma atualização pendente na última busca do Windows \(o Windows não informou a data dela\)$')
        htmlBusca = $wuFato.Contains('; última instalação ') -and $wuFato.EndsWith('; última busca ' + $m.WindowsUpdate.UltimaBuscaUtc + ' UTC')
        resumoAviso = ($r.Texto -ceq '1 aviso(s) · 1 pendente(s)') -and ($m.Resumo.Texto -cmatch '\d+ aviso\(s\)') -and -not $m.Resumo.Texto.Contains('atenção')
        htmlAviso = $h.Contains('<td class="warn">Aviso</td>') -and -not $h.Contains('>Atenção<') }) $wuFato }

Test-Caso -Id 'V7' -Tipo Reproducao 'Revisão 7.3.7 (P7 e P8): os limites e as idades usam os dias EXATOS (antes, arredondados a 1 casa): ligado há 70 min = "há 1 h 10 min" (não "há menos de 1 min"), há 6,96 dias = Conforme (não "7 dias sem reiniciar"); última atualização há 45,04 dias = Atencao; Intune sem sincronizar há 7,04 dias = Atencao; o HTML conta os dias COMPLETOS do último reinício (6,96 = 6); a data da BIOS é o DIA em UTC, sem converter para o fuso (meia-noite e 23h30 UTC de 01/03/2025 = 01/03/2025) — nos achados, na tela e no HTML' {
    $nada = [pscustomobject]@{ CBS = $false; WindowsUpdate = $false; RenomeacoesPendentes = $false }
    $cw = { param($Fic) ConvertTo-WindowsEquipamento -Registro (New-RegistroT) -Ficha $Fic -Reinicio $nada -AgoraUtc $Script:AgoraT }
    $f70 = New-FichaBrutaT; $f70.UltimoBootUtc = $Script:AgoraT.AddMinutes(-70).ToString('o')
    $f696 = New-FichaBrutaT; $f696.UltimoBootUtc = $Script:AgoraT.AddSeconds(-601344).ToString('o')   # 6,96 dias
    $w70 = & $cw $f70; $w696 = & $cw $f696
    $bWu = New-WuBrutoT -Hist @() -UltInstDias $null; $bWu.UltimaInstalacaoUtc = $Script:AgoraT.AddSeconds(-3891456).ToString('o')   # 45,04 dias
    $u = ConvertTo-WindowsUpdateEquipamento -Bruto $bWu -Estado $null -Politica ([pscustomobject]@{}) -PoliticaMdm @() -AgoraUtc $Script:AgoraT
    $sync = $Script:AgoraT.AddSeconds(-608256).ToString('yyyyMMddTHHmmssZ', [Globalization.CultureInfo]::InvariantCulture)   # 7,04 dias
    $e = ConvertTo-EntraEquipamento -Dsreg (New-DsregT -Campos @{ MdmUrl = $null }) -Registro (New-RegistroT -Matriculas @(New-MatriculaT) -Omadm @(@{ Conta = 'A'; UltimoSucesso = $sync })) -OutraConta $false -AgoraUtc $Script:AgoraT
    $h696 = Get-SecaoHtmlT (New-ModeloT -Leituras (New-LeiturasT -Ficha $f696))
    $cf = { param([string]$Bd) ConvertTo-FichaEquipamento -Bruto (New-FichaBrutaT -BiosData $Bd) -Estado $null }
    $b0 = & $cf '2025-03-01T00:00:00.0000000Z'; $b23 = & $cf '2025-03-01T23:30:00.0000000Z'
    $mB = New-ModeloT -Leituras (New-LeiturasT -Ficha (New-FichaBrutaT -BiosData '2025-03-01T00:00:00.0000000Z')); $hB = Get-SecaoHtmlT $mB
    $tB = ((@(Get-CorpoTelaT (Get-TelaT $mB 120)) -join ' ') -replace '\s+', ' ')
    $biosInfo = '^Fabricante Fictício Modelo X1; BIOS F\.20 de 01/03/2025$'
    Test-TudoT ([ordered]@{ setentaMin = (Test-AchT $w70.Achados 'Conforme' '^último reinício há 1 h 10 min \(')
        seisNoventaSeis = (Test-AchT $w696.Achados 'Conforme' '^último reinício há 6 d \(') -and ((Get-AchT $w696.Achados 'Atencao' 'sem reiniciar').Count -eq 0)
        quarentaECinco = (Test-AchT $u.Achados 'Atencao' '^nenhuma atualização instalada há 45 dias \(desde ')
        intune = (Test-AchT $e.Achados 'Atencao' '^gerenciado pelo Intune, mas a última sincronização foi há 7 dias \(') -and ((Get-AchT $e.Achados 'Conforme' 'Intune').Count -eq 0)
        htmlDiasCompletos = ((Get-FatoHtmlT $h696 'Último reinício (UTC)') -cmatch ' \(6 dia\(s\)\)$')
        biosDiaUtc = (Test-AchT $b0.Achados 'Info' $biosInfo) -and (Test-AchT $b23.Achados 'Info' $biosInfo)
        biosHtmlETela = ((Get-FatoHtmlT $hB 'BIOS') -ceq 'F.20 de 01/03/2025') -and $tB.Contains('BIOS F.20 de 01/03/2025') }) ('html: ' + (Get-FatoHtmlT $h696 'Último reinício (UTC)') + ' | bios: ' + (Get-FatoHtmlT $hB 'BIOS')) }
}

# =============================================================================
#  S — ESTRUTURA, PUREZA E GUARDAS
# =============================================================================
if (Test-Grupo 'S') {
Write-Host ''; Write-Host '=== S — ESTRUTURA, PUREZA E GUARDAS DO HARNESS ===' -ForegroundColor Cyan

Test-Caso -Id 'S1' -Tipo Contrato 'Estrutura: 27-Equipamento-Leituras, 27b-Equipamento-Decisoes e 27c-Equipamento-Tela-Relatorio (8.0.0+: e a 27d, que recebeu funções delas; contagens com as movidas e as novas declaradas) com no máximo 600 linhas, UTF-8 com BOM e CRLF, cabeçalho do projeto e "Só definições"; no nível superior só funções e a tabela $Script:FontesEquipamento; toda função com a ajuda PURA/EFEITO; carregadas pelo .psm1 logo depois da 26b (27, 27b, 27c); 5 + 22 + 6 = 33 funções; todo Write-Log das três partes em INFO (o diagnóstico não muda o status final)' {
    # como a Impressao736 I27: no PACOTE o módulo é um .psm1 só (as partes são as regiões dele, na ordem de carga)
    $r = [ordered]@{}; $funcs = @{}; $porParte = [ordered]@{}; $writeLog = New-Object System.Collections.ArrayList
    $mc = Get-ModuloCodigo -Caminho $ScriptPath; $regioes = [ordered]@{}
    if ($mc.Empacotado) {
        . (Join-Path $raiz 'Tools\New-BundleModulo.ps1') -SomenteFuncoes
        $bPsm = [IO.File]::ReadAllBytes($mc.ModuloRaiz); $tPsm = [Text.Encoding]::UTF8.GetString($bPsm, 3, $bPsm.Length - 3)
        foreach ($g in @(Get-RegioesBundle -Texto (Get-TextoNormalizado $tPsm))) { $regioes[$g.Nome] = "$($g.Texto)" }
    }
    # 8.0.0 — mudanças DECLARADAS (EstruturaPorVersao e FuncoesNovasPorVersao): funções que SAÍRAM destas partes para partes
    # novas (ConvertTo-WindowsUpdateEquipamento -> 27d), funções NOVAS nelas e as partes novas que receberam funções delas (27d,
    # com a marca da própria versão na linha 3). Contagem de cada parte = a da 7.3.7 - as que saíram + as novas declaradas nela.
    $estP = Get-EstruturaPosterior -Versao '7.3.7-diagnosticos-leitura'; $postNovas = Get-FuncoesNovasPosteriores -Versao '7.3.7-diagnosticos-leitura'
    $base737 = @(@('27-Equipamento-Leituras.ps1', '# 27-Equipamento-Leituras', 5), @('27b-Equipamento-Decisoes.ps1', '# 27b-Equipamento-Decisoes', 22), @('27c-Equipamento-Tela-Relatorio.ps1', '# 27c-Equipamento-Tela-Relatorio', 6))
    $nomes737 = @($base737 | ForEach-Object { $_[0] })
    $partesPost = @($estP.ArquivosNovos.Keys | Where-Object { $x = $_; @($estP.Movidas.Values | Where-Object { $nomes737 -contains "$($_.De)" -and "$($_.Para)" -ceq $x }).Count })
    $listaS1 = @(@($base737 | ForEach-Object { $pn = $_[0]; , @($pn, $_[1], ($_[2] - @($estP.Movidas.Keys | Where-Object { "$($estP.Movidas[$_].De)" -ceq $pn }).Count), '# 7.3.7 — *') }) +
                 @($partesPost | ForEach-Object { $pn = $_; , @($pn, ('# ' + [IO.Path]::GetFileNameWithoutExtension($pn)), @($estP.Movidas.Keys | Where-Object { "$($estP.Movidas[$_].Para)" -ceq $pn }).Count, '# [0-9]*.[0-9]*.[0-9]* — *') }))
    foreach ($arq in $listaS1) {
        if ($mc.Empacotado) {
            if (-not $regioes.Contains($arq[0])) { $r[$arq[0]] = $false; continue }
            $p = $null; $b = $bPsm; $txt = $regioes[$arq[0]] + "`r`n"; $txtQ = $tPsm
        } else {
            $p = Join-Path $Script:PrivT $arq[0]
            if (-not [IO.File]::Exists($p)) { $r[$arq[0]] = $false; continue }
            $b = [IO.File]::ReadAllBytes($p); $txt = [Text.Encoding]::UTF8.GetString($b, 3, $b.Length - 3); $txtQ = $txt
        }
        $linhas = @($txt -split "`r`n")
        $tk = $null; $er = $null
        $ast = if ($p) { [System.Management.Automation.Language.Parser]::ParseFile($p, [ref]$tk, [ref]$er) } else { [System.Management.Automation.Language.Parser]::ParseInput($txt, [ref]$tk, [ref]$er) }
        $outros = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] -and
            -not ($_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -ceq '$Script:FontesEquipamento') })
        $fs = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))
        foreach ($f in $fs) { $funcs[$f.Name] = $f }
        $porParte[$arq[0]] = $fs.Count
        $semAjuda = @($fs | Where-Object { $c = if ($_.Body.Extent.Text -match '<#([\s\S]*?)#>') { $Matches[1] } else { '' }; $c -cnotmatch '(PURA|EFEITO|AÇÃO) \(' } | ForEach-Object { $_.Name })
        foreach ($c in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Write-Log' }, $true)) {
            $pos = @($c.CommandElements | Select-Object -Skip 1 | Where-Object { $_ -isnot [System.Management.Automation.Language.CommandParameterAst] })
            if ($pos.Count -lt 2 -or $pos[1] -isnot [System.Management.Automation.Language.StringConstantExpressionAst] -or $pos[1].Value -cne 'INFO') { [void]$writeLog.Add($c.Extent.Text) } }
        $r[$arq[0]] = ($b.Length -gt 3) -and ($b[0] -eq 0xEF) -and ($b[1] -eq 0xBB) -and ($b[2] -eq 0xBF) -and (-not ($txtQ -replace "`r`n", '').Contains("`n")) -and ($linhas.Count -le 601) -and
                      ($linhas[0] -ceq '# Manutenção Windows Unificada — módulo ManutencaoWindows') -and ($linhas[1] -ceq $arq[1]) -and ($linhas[2] -like $arq[3]) -and
                      $txt.Contains('Só definições') -and ($er.Count -eq 0) -and ($outros.Count -eq 0) -and ($semAjuda.Count -eq 0) -and ($fs.Count -eq ($arq[2] + @($fs | Where-Object { $postNovas.Contains($_.Name) }).Count))
        if (-not $r[$arq[0]]) { Write-Host ('      {0}: {1} linhas, {2} funções, sem ajuda: {3}, nível superior: {4}' -f $arq[0], $linhas.Count, $fs.Count, ($semAjuda -join ','), $outros.Count) -ForegroundColor Yellow }
    }
    if ($mc.Empacotado) { $lista = @($regioes.Keys) } else {
        $tk = $null; $er = $null; $psm = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $raiz 'Modulo\ManutencaoWindows\ManutencaoWindows.psm1'), [ref]$tk, [ref]$er)
        $at = $psm.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$Script:ArquivosModulo' }, $true)
        $lista = @($at.Right.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value }) }
    $i26b = [Array]::IndexOf($lista, '26b-Impressao-Acoes.ps1')
    $r['psm1'] = ($i26b -ge 0) -and ($lista[$i26b + 1] -ceq '27-Equipamento-Leituras.ps1') -and ($lista[$i26b + 2] -ceq '27b-Equipamento-Decisoes.ps1') -and ($lista[$i26b + 3] -ceq '27c-Equipamento-Tela-Relatorio.ps1')
    $r['trintaETresFuncoes'] = ($funcs.Count -eq (33 + @($funcs.Keys | Where-Object { $postNovas.Contains($_) }).Count))
    $r['writeLogInfo'] = ($writeLog.Count -eq 0)
    $Script:FuncsEquipT = $funcs
    Test-TudoT $r ((@($writeLog) | Select-Object -First 3) -join ' | ') }

Test-Caso -Id 'S2' -Tipo Contrato 'Pureza: as 26 funções PURAS da 7.3.7 (22 da 27b e 4 da 27c) estão em $Script:FuncoesPurasTela e passam por Get-ImpurezasFuncao (sem Windows, $Host nem estado global); a seção HTML passa com ConvertTo-TextoHtml e fica FORA da lista (como as do relatório); o bloco de leitura e as funções EFEITO ficam fora' {
    $funcs = $Script:FuncsEquipT
    if (-not $funcs) { $funcs = @{}; foreach ($n in @($Script:PurasEquipT + @('ConvertTo-SecaoHtmlEquipamento'))) { $c = Get-Command -Name $n -CommandType Function -ErrorAction SilentlyContinue; if ($c) { $funcs[$n] = $c.ScriptBlock.Ast } } }
    $permitidos = @($Script:FuncoesPurasTela) + @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'New-Object', 'Format-Bytes')
    $impuras = @(foreach ($n in $Script:PurasEquipT) { if (-not $funcs.ContainsKey($n)) { "$n ausente" } else { $x = @(Get-ImpurezasFuncao -Funcao $funcs[$n] -Permitidos $permitidos); if ($x.Count) { '{0}: {1}' -f $n, ($x -join '; ') } } })
    $html = if ($funcs.ContainsKey('ConvertTo-SecaoHtmlEquipamento')) { @(Get-ImpurezasFuncao -Funcao $funcs['ConvertTo-SecaoHtmlEquipamento'] -Permitidos ($permitidos + @('ConvertTo-TextoHtml'))) } else { @('ausente') }
    $foraDaLista = @('ConvertTo-SecaoHtmlEquipamento', 'Get-BlocoLeituraEquipamento', 'Start-DiagnosticoEquipamento', 'Invoke-LeiturasEquipamento', 'Read-RegistroEquipamento', 'Read-EntraDsregcmd', 'Get-AlvosEspacoEquipamento')
    Test-TudoT ([ordered]@{ vinteESeis = ($Script:PurasEquipT.Count -eq 26) -and (@($Script:PurasEquipT | Where-Object { $Script:FuncoesPurasTela -notcontains $_ }).Count -eq 0)
        puras = ($impuras.Count -eq 0); htmlPura = ($html.Count -eq 0); foraDaLista = (@($foraDaLista | Where-Object { $Script:FuncoesPurasTela -contains $_ }).Count -eq 0) }) ((@($impuras) + @($html) | Select-Object -First 3) -join ' | ') }

Test-Caso -Id 'S3' -Tipo Contrato -EsperaViolacao 'Guardas do Harness: Get-PhysicalDisk, Get-StorageReliabilityCounter, Get-Disk, Get-Volume, Get-PnpDevice, Get-ScheduledTaskInfo, Get-CimInstance, Invoke-LeiturasEquipamento, Read-RegistroEquipamento e Read-EntraDsregcmd NÃO simulados lançam e registram violação (nada real é lido pelos testes); estão nas listas GuardasBloqueio e FuncoesComEfeito' {
    Reset-CenarioE
    $n = 0
    foreach ($b in @({ Get-PhysicalDisk }, { Get-StorageReliabilityCounter }, { Get-Disk }, { Get-Volume }, { Get-PnpDevice }, { Get-ScheduledTaskInfo }, { Get-CimInstance -ClassName Win32_BIOS },
                     { Invoke-LeiturasEquipamento }, { Read-RegistroEquipamento }, { Read-EntraDsregcmd })) { try { $null = & $b } catch { $n++ } }
    $listas = @(@('Get-PhysicalDisk', 'Get-StorageReliabilityCounter', 'Get-Disk', 'Get-Volume', 'Get-PnpDevice', 'Get-ScheduledTaskInfo') | Where-Object { $Script:GuardasBloqueio -notcontains $_ }) +
              @(@('Invoke-LeiturasEquipamento', 'Read-RegistroEquipamento', 'Read-EntraDsregcmd') | Where-Object { $Script:FuncoesComEfeito -notcontains $_ })
    ($n -eq 10) -and ($listas.Count -eq 0) }

Test-Caso -Id 'S4' -Tipo Contrato 'Dublê padrão do Harness para Start-DiagnosticoEquipamento: INERTE (não lê nada, devolve $null, registra "Equipamento:Diagnostico" e não toca $Script:Estado.Equipamento) — as suítes antigas que despacham a opção 7 continuam sem leitura real; o original fica disponível por Use-Original' {
    Reset-CenarioE; $Script:Estado.Equipamento = 'SENTINELA'
    $r = Start-DiagnosticoEquipamento
    $okEstado = ($Script:Estado.Equipamento -ceq 'SENTINELA'); $Script:Estado.Equipamento = $null
    Test-TudoT ([ordered]@{ nulo = ($null -eq $r); chamada = ((Get-Chamadas 'Equipamento:Diagnostico') -eq 1); estado = $okEstado; original = [bool]$Script:H.Originais['real:Start-DiagnosticoEquipamento'] }) }
}

Reset-TodosMocks
$codigoSaida737e = Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp   # a sandbox da suíte não fica no TEMP de quem roda os testes
exit $codigoSaida737e
