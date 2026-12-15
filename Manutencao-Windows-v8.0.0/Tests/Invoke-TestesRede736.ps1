#Requires -Version 5.1
<#
.SYNOPSIS
    Suíte da 7.3.6 (7.3.6-rede-impressao), parte REDE — Privado\25-Rede.ps1 e
    Privado\25b-Rede-Acoes-Tela.ps1 (opção [15] Rede do menu Técnico; o laço do submenu, Show-MenuRede, fica na
    14e-Menus). Suíte própria (Rede736), ao lado de Impressao736 e Revisao736. Portátil: só fixturas, dublês e AST — nenhuma sonda de
    rede, netsh, cache de DNS ou interface real (os guardas do Harness reprovam o que vazar).

.DESCRIPTION
    Grupo R (rede):
      R1–R5    inventário por tabela: Ethernet DHCP com gateway, Wi-Fi, APIPA, VPN, virtual, a placa
               de uma VM, Bluetooth e Wi-Fi Direct, desconectada, só IPv6, IPv6 global (2000::/3)
               separado de link-local/ULA, loopback/túnel excluídos, Hyper-V externo, ordem,
               principal e resumo;
      R6–R9    netsh com fixturas pt-BR, en-US e es-ES (conectado, desconectado, sem interface,
               permissão de localização); BSSID nunca vira SSID; falhas;
      R10–R13  plano: padrão, alvos inválidos, externos desligados, sem gateway, prazo, chaves ausentes;
      R14–R18  interpretação por tabela: um caso por código, ping sem resposta, tempo esgotado, sem
               resultado, fronteiras (proxy de fato, falha comprovada x tempo esgotado), evidências
               genéricas, oferta da limpeza só no DNS_FALHOU;
      R19–R23  Get-BlocoSondaRede AUTÔNOMO (AST e runspace novo, sem rede), Test-SondasRede e
               Read-WifiAtual com dublês, contrato de Read-InventarioRede (AST), guardas do Harness;
      R24–R29  orquestração com dublês (Invoke-TesteConectividade, Show-ConfiguracaoRede): destinos
               antes das sondas, evidências sem MAC/SSID/nome/IP, oferta de limpar o DNS só com
               REDE_DNS_FALHOU e operador, Wi-Fi que falha = PARCIAL;
      R30–R34  Clear-CacheDns: modos na ordem pedida, confirmação S/N, sucesso, falha, ipconfig;
      R35–R38  renderizadores: largura <= L-1 de 20 a 160 colunas, conteúdo e pureza;
      R39–R41  submenu: 1, 2, 3, 0, '', EOF e opção inválida;
      R42–R45  contrato: configuração (3 chaves), guardas do Harness, estrutura das partes e
               privacidade de ponta a ponta (o que vai para o relatório JSON);
      R46–R49  revisão (04/12): precedências e fronteiras que mutantes simples atravessavam (DNS x
               portal, proxy sem alvo TCP, falha local x externos desligados, prazo por ondas,
               contagem igual do cache), texto da rede sem caractere de controle e interface com
               leitura incompleta;
      R50      revisão: a leitura incompleta só impede afirmar a falha local quando a interface PODE
               ter a rede (conectada ou com o estado não lido);
      R51      revisão: porta de alvo com algarismo Unicode (arábico, de largura total) é alvo
               inválido — o plano não lança e o teste segue com AVISO;
      R52      revisão: fronteiras do inventário (APIPA só com TODO IPv4 em 169.254; principal sem
               gateway = a 1ª física conectada COM endereço);
      R53      revisão: depois da limpeza do cache de DNS, a falha de NOME das sondas que não foram
               refeitas não é prova (nada de SAIDA_BLOQUEADA, PROXY ou SERVICO_FALHOU por ela);
      R54      revisão: sonda SEM resultado não é tempo esgotado (REDE_PROXY exige todo alvo TCP
               tentado; o texto separa "sem resposta no prazo" de "sem resultado"); o texto do
               REDE_SAIDA_BLOQUEADA concorda no plural;
      R55      revisão: endereço malformado no alvo (zero à esquerda, forma curta, hexadecimal, IPv4
               entre colchetes, IPv6 inválido) é alvo inválido — nunca sonda a outro destino.
    Tipos: Positivo, Regressao, Contrato (código novo: não há "Reproducao" contra a 7.3.5).

.EXAMPLE
    .\Invoke-TestesRede736.ps1
    .\Invoke-TestesRede736.ps1 -Grupos R -Detalhado
#>
param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Manutencao-Windows.ps1'),
    [string]$ArquivoResultado,
    [string[]]$Grupos = @('R'),
    [switch]$Detalhado
)

$Grupos = @($Grupos | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
$raizTestes = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $raizTestes 'Harness.ps1')
# 8.0.0 — as declarações das versões posteriores (Get-EstruturaPosterior, Get-FuncoesNovasPosteriores), usadas nos casos
# marcados "8.0.0+"; contra uma árvore anterior elas não acrescentam nada
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
$Script:H.Suite = 'Rede736'; $Script:H.Detalhado = [bool]$Detalhado
Set-ExecucaoSuite -Disponiveis @('R') -Solicitados $Grupos
$ScriptPath = [IO.Path]::GetFullPath($ScriptPath)
$plano = Get-PlanoImportacao -Caminho $ScriptPath
if ($plano.Modo -eq 'DotSource') { . $plano.Caminho } else { . $plano.Bloco }
Initialize-Sandbox -Rotulo 'mw736rede'
. (Join-Path $raizTestes 'TelaObjetos.ps1')
Write-Host ("Script: {0} | importação: {1} ({2} definições) | PowerShell {3}" -f (Split-Path $ScriptPath -Leaf), $plano.Modo, $plano.Definicoes, $PSVersionTable.PSVersion) -ForegroundColor Gray

$Interface = 'Tecnico'; $NaoPausar = $true; $Silencioso = $true; $Elevado = $false; $Modo = 'Interativo'
$Tarefas = @(); $Simular = $false; $RelatorioJson = $false; $RelatorioHtml = $false; $LogPath = $null; $ConfigPath = $null
Set-Item -Path 'function:script:Write-Log' -Value { param([string]$Mensagem, [string]$Nivel = 'INFO', [switch]$SemConsole) [void]$Script:Log.Add("[$Nivel] $Mensagem") }
Set-Item -Path 'function:script:Write-Titulo' -Value { param([string]$Texto) }
$Script:H.Originais['Write-Log'] = ${function:Write-Log}; $Script:H.Originais['Write-Titulo'] = ${function:Write-Titulo}
function Test-Grupo { param([string]$G) return ($Grupos -contains $G) }
$raiz = Split-Path -Parent $ScriptPath
$Script:FuncoesRede = @('Read-InventarioRede', 'ConvertTo-InventarioRede', 'Read-WifiAtual', 'ConvertFrom-SaidaNetshWlan', 'Get-PlanoConectividade', 'Get-BlocoSondaRede',
    'Test-SondasRede', 'Get-InterpretacaoConectividade', 'Invoke-TesteConectividade', 'Clear-CacheDns', 'Show-ConfiguracaoRede', 'Add-LinhasMenuRede',
    'Add-LinhasConfiguracaoRede', 'Add-LinhasResultadoConectividade', 'Show-MenuRede')
$Script:PurasRede = @('ConvertTo-InventarioRede', 'ConvertFrom-SaidaNetshWlan', 'Get-PlanoConectividade', 'Get-InterpretacaoConectividade', 'Add-LinhasMenuRede',
    'Add-LinhasConfiguracaoRede', 'Add-LinhasResultadoConectividade')
$Script:CodigosRede = @('REDE_SEM_INTERFACE', 'REDE_APIPA', 'REDE_SEM_GATEWAY', 'REDE_EXTERNO_DESLIGADO', 'REDE_DNS_FALHOU', 'REDE_DNS_DIVERGENTE', 'REDE_PORTAL_CATIVO',
    'REDE_PROXY', 'REDE_SAIDA_BLOQUEADA', 'REDE_SERVICO_FALHOU', 'REDE_INCONCLUSIVO', 'REDE_OK')

# --- dados que identificam a pessoa ou o equipamento: só na tela e no log local, NUNCA no relatório ---
$Script:MacT = 'A4-C3-F0-11-22-33'; $Script:MacT2 = '00-15-5D-01-02-03'; $Script:NomeT = 'Placa-do-Fulano'; $Script:SsidT = 'RedeSecreta-XYZ'
$Script:ProibidosT = @($Script:MacT, $Script:MacT2, $Script:NomeT, $Script:SsidT, '192.168.0.10', '192.168.0.1', 'a4:c3:f0:11:22:33', '7c:10:c9:aa:bb:cc', 'proxy.empresa.local')

function Test-TudoT { param([System.Collections.IDictionary]$Partes, [string]$Diag = '')
    $ruins = @($Partes.Keys | Where-Object { -not $Partes[$_] })
    if ($ruins.Count) { Write-Host ('      falhou: {0}{1}' -f ($ruins -join ', '), $(if ($Diag) { ' | ' + $Diag } else { '' })) -ForegroundColor Yellow }
    return ($ruins.Count -eq 0) }
# texto de cada linha (os segmentos da MESMA linha, na ordem) pelo leitor de objetos Get-TextosSegmentos (770 O1)
function Get-LinhasTextoT { param($Linhas) @(@($Linhas) | ForEach-Object { (Get-TextosSegmentos $_) -join '' }) }
function Get-TextoTelaT { param($Linhas) ((@(Get-LinhasTextoT $Linhas) -join ' ') -replace '\s+', ' ') }
function Get-LargasT { param($Linhas, [int]$L) @(@($Linhas) | Where-Object { (Get-LarguraLinhaObj $_) -gt ($L - 1) }) }
function Get-VazamentosT { param([string[]]$Textos) @(foreach ($t in @($Textos)) { foreach ($p in $Script:ProibidosT) { if ("$t".Contains($p)) { '{0} em "{1}"' -f $p, $t } } }) }

function Reset-CenarioR {
    Reset-TodosMocks; Clear-Chamadas; $Script:Log.Clear()
    $Script:Config = Get-DefaultConfig
    $Script:Ambiente = [pscustomobject]@{ Administrador = $true; Computador = 'PC-TESTE'; Usuario = 'tecnico' }
    $Script:Estado.ModoEfetivo = 'Interativo'; $Script:Estado.Simulacao = $false; $Script:Estado.ModulosSolicitados = $null
    $Script:Modulos.Clear(); $Script:ModulosDetalhe.Clear()
    $Script:NaoPausar = $true; $Script:Silencioso = $true
    $Script:LinhasR = New-Object System.Collections.ArrayList; $Script:TelasR = 0
    Set-Mock 'Write-LinhasTela' { param($Linhas) $Script:TelasR++; Add-Chamada 'Tela'; foreach ($x in @($Linhas)) { [void]$Script:LinhasR.Add($x) } }
    $Script:DimR = [pscustomobject]@{ Largura = 100; Altura = 40 }
    Set-Mock 'Get-DimensoesConsole' { $Script:DimR }
    $Script:RespostasR = New-Object System.Collections.Queue
    Set-Mock 'Read-Host' { param($Prompt) Add-Chamada ('Read-Host:{0}' -f $Prompt); if ($Script:RespostasR.Count) { $Script:RespostasR.Dequeue() } else { $null } }
}
function Add-RespostasR { param([object[]]$Respostas) foreach ($r in $Respostas) { $Script:RespostasR.Enqueue($r) } }

# --- fixturas: inventário BRUTO com os MESMOS campos de Read-InventarioRede (R22 confere pelo AST) ---
function New-IfBrutaT { param([string]$Nome, [string]$Desc = '', [string]$Tipo = 'Ethernet', [string]$Estado = 'Up', [string[]]$V4 = @(), [string[]]$V6 = @(), [string[]]$Gw = @(),
                              [string[]]$Dns = @(), $Dhcp = $true, [string]$Mac = '', [long]$Vel = 1000000000, [string]$Sufixo = '')
    [pscustomobject][ordered]@{ Id = ('{' + [guid]::NewGuid().ToString() + '}'); Nome = $Nome; Descricao = $Desc; TipoBruto = $Tipo; Estado = $Estado; VelocidadeBps = $Vel; Mac = $Mac
                                IPv4 = @($V4); IPv6 = @($V6); Gateways = @($Gw); Dns = @($Dns); DhcpIPv4 = $Dhcp; SufixoDns = $Sufixo; Erro = $null } }
function Get-BrutoT { param([string]$Nome)
    $lo = New-IfBrutaT 'Loopback Pseudo-Interface 1' 'Software Loopback Interface 1' 'Loopback' 'Up' @('127.0.0.1/8') @('::1') -Dhcp $null
    $te = New-IfBrutaT 'Teredo Tunneling Pseudo-Interface' 'Microsoft Teredo Tunneling Adapter' 'Tunnel' 'Up' -V6 @('2001:0:2851:782c::1') -Dhcp $null
    $is = New-IfBrutaT 'isatap.{4A1B}' 'Microsoft ISATAP Adapter' 'Tunnel' 'Down' -Dhcp $null
    $eth = New-IfBrutaT $Script:NomeT 'Realtek PCIe GbE Family Controller' 'Ethernet' 'Up' @('192.168.0.10/24') @('fe80::1c2d:3e4f:5a6b:7c8d%12') @('192.168.0.1') @('192.168.0.1', '8.8.8.8') $true $Script:MacT 1000000000 'home'
    $l = switch ($Nome) {
        'Ethernet'      { @($lo, $te, $is, $eth) }
        'Wifi'          { @((New-IfBrutaT 'Ethernet' 'Realtek PCIe GbE' 'Ethernet' 'Down' -Mac '11-22-33-44-55-66'),
                            (New-IfBrutaT 'Wi-Fi' 'Intel(R) Wi-Fi 6 AX201 160MHz' 'Wireless80211' 'Up' @('10.1.1.20/24') @('2804:14c:65:1::20', 'fe80::aaaa:bbbb%7', 'fd00::5', '2::1', '3fff:1::9') @('10.1.1.1') `
                                @('10.1.1.1', 'fec0:0:0:ffff::1%1') $true $Script:MacT 866700000), $lo) }
        'Apipa'         { @((New-IfBrutaT 'Ethernet' 'Realtek' 'Ethernet' 'Up' @('169.254.10.20/16') -Mac $Script:MacT), $lo) }
        'SemGateway'    { @((New-IfBrutaT 'Ethernet' 'Realtek' 'Ethernet' 'Up' @('10.0.0.5/24') @() @() @('10.0.0.2') $false $Script:MacT)) }
        'Vpn'           { @($eth, (New-IfBrutaT 'Ethernet 3' 'Fortinet SSL VPN Virtual Ethernet Adapter' 'Ethernet' 'Up' @('10.212.134.200/32') -Dns @('10.0.0.53')),
                            (New-IfBrutaT 'Conexão VPN' 'WAN Miniport (PPTP)' 'Ppp' 'Up' @('192.168.99.2/32')), (New-IfBrutaT 'OpenVPN TAP' 'TAP-Windows Adapter V9' 'Ethernet' 'Down')) }
        'Virtual'       { @((New-IfBrutaT 'vEthernet (Default Switch)' 'Hyper-V Virtual Ethernet Adapter' 'Ethernet' 'Up' @('172.20.0.1/20')),
                            (New-IfBrutaT 'VMware Network Adapter VMnet8' 'VMware Virtual Ethernet Adapter for VMnet8' 'Ethernet' 'Up' @('192.168.86.1/24')),
                            (New-IfBrutaT 'vEthernet (WSL)' 'Hyper-V Virtual Ethernet Adapter #2' 'Ethernet' 'Up' @('172.29.0.1/20')),
                            (New-IfBrutaT 'Ethernet' 'Microsoft Hyper-V Network Adapter' 'Ethernet' 'Up' @('192.168.1.50/24') @() @('192.168.1.1') @('192.168.1.1'))) }
        'Radios'        { @((New-IfBrutaT 'Conexão de Rede Bluetooth' 'Bluetooth Device (Personal Area Network)' 'Ethernet' 'Up' @('192.168.44.2/24')),
                            (New-IfBrutaT 'Conexão Local* 2' 'Microsoft Wi-Fi Direct Virtual Adapter #2' 'Wireless80211' 'Up' @('192.168.137.1/24')),
                            (New-IfBrutaT 'Ethernet' 'Intel(R) Ethernet I219-LM' 'Ethernet' 'Up' @('10.5.5.5/24') @() @('10.5.5.1') @('10.5.5.1') $true $Script:MacT)) }
        'Desconectada'  { @((New-IfBrutaT 'Ethernet' 'Realtek' 'Ethernet' 'Down' -Mac $Script:MacT), (New-IfBrutaT 'Wi-Fi' 'Intel Wi-Fi' 'Wireless80211' 'Down'), $lo,
                            (New-IfBrutaT 'vEthernet (Default Switch)' 'Hyper-V Virtual Ethernet Adapter' 'Ethernet' 'Up' @('172.20.0.1/20'))) }
        'SoIPv6'        { @((New-IfBrutaT 'Ethernet' 'Intel I219-V' 'Ethernet' 'Up' @() @('2001:db8:1::10', 'fe80::10%12') @('fe80::1%12') @('2001:db8:1::53') $null $Script:MacT)) }
        'HyperVExterno' { @((New-IfBrutaT 'Ethernet' 'Intel(R) Ethernet Connection I219-LM' 'Ethernet' 'Up' -Dhcp $null -Mac $Script:MacT),
                            (New-IfBrutaT 'vEthernet (Externo)' 'Hyper-V Virtual Ethernet Adapter' 'Ethernet' 'Up' @('192.168.1.20/24') @() @('192.168.1.1') @('192.168.1.1') $true $Script:MacT2)) }
        'HyperVApipa'   { @((New-IfBrutaT 'vEthernet (Default Switch)' 'Hyper-V Virtual Ethernet Adapter' 'Ethernet' 'Up' @('172.20.0.1/20')),
                            (New-IfBrutaT 'Wi-Fi' 'Intel Wi-Fi' 'Wireless80211' 'Up' -Dhcp $null -Mac $Script:MacT),
                            (New-IfBrutaT 'Ethernet' 'Realtek' 'Ethernet' 'Up' @('169.254.7.7/16') -Mac $Script:MacT2)) }
        'BandaLarga'    { @((New-IfBrutaT 'Celular' 'Qualcomm Snapdragon X55 5G' 'Wwanpp' 'Up' @('100.64.10.2/30') @() @('100.64.10.1') @('100.64.10.1') $true)) }
        'Longa'         { @((New-IfBrutaT ('Placa com um nome muito comprido demais para a janela ' + $Script:NomeT) ('Adaptador de rede com descrição bem longa, ' * 3) 'Ethernet' 'Up' `
                                @('192.168.0.10/24', '10.20.30.40/8') @('2804:14c:65:1:aaaa:bbbb:cccc:dddd', '2804:14c:65:1::99') @('192.168.0.1', 'fe80::1%12') `
                                @('192.168.0.1', '8.8.8.8', '2001:4860:4860::8888') $true $Script:MacT 2500000000 'empresa.exemplo.local'), $te) }
        default         { @() }
    }
    [pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = @($l) } }
function Get-InvT { param([string]$Nome) ConvertTo-InventarioRede -Bruto (Get-BrutoT $Nome) }
function Get-IfT { param($Inv, [string]$Nome) @(@($Inv.Interfaces) | Where-Object { $_.Nome -ceq $Nome }) | Select-Object -First 1 }

# --- fixturas do netsh (pt-BR, en-US, es-ES) ---
$Script:NetshT = @{
    'en-US conectado' = @('', 'There is 1 interface on the system:', '', '    Name                   : Wi-Fi', '    Description            : Intel(R) Wi-Fi 6 AX201 160MHz',
        '    GUID                   : 3f8a6b0c-1234-4c5d-9e8f-0a1b2c3d4e5f', '    Physical address       : a4:c3:f0:11:22:33', '    Interface type         : Primary',
        '    State                  : connected', '    SSID                   : Rede:Casa 5G', '    AP BSSID               : 7c:10:c9:aa:bb:cc', '    Band                   : 5 GHz',
        '    Channel                : 44', '    Network type           : Infrastructure', '    Radio type             : 802.11ax', '    Authentication         : WPA2-Personal',
        '    Cipher                 : CCMP', '    Connection mode        : Auto Connect', '    Receive rate (Mbps)    : 1201', '    Transmit rate (Mbps)   : 1201',
        '    Signal                 : 92%', '    Profile                : Rede:Casa 5G', '    QoS MSCS Configured         : 0', '', '    Hosted network status  : Not available', '')
    'pt-BR conectado' = @('', 'Há 1 interface no sistema:', '', '    Nome                   : Wi-Fi', '    Descrição              : Realtek RTL8822CE 802.11ac PCIe Adapter',
        '    GUID                   : 9d1c2b3a-4f5e-6d7c-8b9a-0a1b2c3d4e5f', '    Endereço físico        : a4:c3:f0:11:22:33', '    Tipo de interface      : Primary',
        '    Estado                 : conectado', ('    SSID                   : ' + $Script:SsidT), '    BSSID                  : 7c:10:c9:aa:bb:cc',
        '    Tipo de rede           : Infraestrutura', '    Tipo de rádio          : 802.11ac', '    Autenticação           : WPA2-Personal', '    Codificação            : CCMP',
        '    Modo de conexão        : Conexão automática', '    Banda                  : 5 GHz', '    Canal                  : 149', '    Taxa de recepção (Mbps)  : 866,7',
        '    Taxa de transmissão (Mbps) : 866,7', '    Sinal                  : 78%', ('    Perfil                 : ' + $Script:SsidT), '', '    Status da rede hospedada  : Não disponível')
    'es-ES conectado' = @('', 'Hay 1 interfaz en el sistema:', '', '    Nombre                 : Wi-Fi', '    Descripción            : Intel(R) Dual Band Wireless-AC 8265',
        '    GUID                   : 0a1b2c3d-4e5f-6a7b-8c9d-0e1f2a3b4c5d', '    Dirección física       : 00:21:6a:77:88:99', '    Estado                 : conectado',
        '    SSID                   : MiRed_Oficina', '    BSSID                  : f0:9f:c2:10:20:30', '    Tipo de red            : Infraestructura', '    Tipo de radio          : 802.11ac',
        '    Autenticación          : WPA2-Enterprise', '    Cifrado                : CCMP', '    Modo de conexión       : Conectar automáticamente', '    Canal                  : 36',
        '    Velocidad de recepción (Mbps)  : 400', '    Velocidad de transmisión (Mbps) : 400', '    Señal                  : 65%', '    Perfil                 : MiRed_Oficina', '')
    'en-US desconectado' = @('', 'There is 1 interface on the system:', '', '    Name                   : Wi-Fi', '    Description            : Intel(R) Wi-Fi 6 AX201 160MHz',
        '    GUID                   : 3f8a6b0c-1234-4c5d-9e8f-0a1b2c3d4e5f', '    Physical address       : a4:c3:f0:11:22:33', '    Interface type         : Primary',
        '    State                  : disconnected', '    Radio status           : Hardware On', '                             Software On', '', '    Hosted network status  : Not available')
    'pt-BR desconectado' = @('', 'Há 1 interface no sistema:', '', '    Nome                   : Wi-Fi', '    Descrição              : Realtek RTL8822CE 802.11ac PCIe Adapter',
        '    GUID                   : 9d1c2b3a-4f5e-6d7c-8b9a-0a1b2c3d4e5f', '    Endereço físico        : a4:c3:f0:11:22:33', '    Estado                 : desconectado',
        '    Status do rádio        : Hardware Ligado', '                             Software Ligado', '')
    'es-ES desconectado' = @('', 'Hay 1 interfaz en el sistema:', '', '    Nombre                 : Wi-Fi', '    Descripción            : Intel(R) Dual Band Wireless-AC 8265',
        '    GUID                   : 0a1b2c3d-4e5f-6a7b-8c9d-0e1f2a3b4c5d', '    Dirección física       : 00:21:6a:77:88:99', '    Estado                 : desconectado',
        '    Estado de radio        : Hardware Activado', '                             Software Activado', '')
    'en-US sem interface' = @('', 'There is no wireless interface on the system.', '')
    'pt-BR sem interface' = @('', 'Não há nenhuma interface sem fio no sistema.', '')
    'es-ES sem interface' = @('', 'No hay ninguna interfaz inalámbrica en el sistema.', '')
    'en-US permissão' = @('Network shell commands need location permission to access WLAN information. Turn on Location services on the Location page in Privacy & security settings.', '',
        'Here is the URI for the Location page in the Settings app:', 'ms-settings:privacy-location',
        'To open the Location page in the Settings app, hold down the Ctrl key and select the link, or run the following command:', 'start ms-settings:privacy-location', '',
        'Function WlanQueryInterface returns error 5:', 'Access is denied.')
    'pt-BR permissão' = @('Há 1 interface no sistema:', '', '    Nome                   : Wi-Fi', '    GUID                   : 9d1c2b3a-4f5e-6d7c-8b9a-0a1b2c3d4e5f',
        'Os comandos do shell de rede precisam de permissão de localização para acessar informações de WLAN. Ative os serviços de localização na página Localização nas configurações de Privacidade e segurança.',
        '', 'Este é o URI da página Localização no aplicativo Configurações:', 'ms-settings:privacy-location', 'A função WlanQueryInterface retorna o erro 5:', 'Acesso negado.')
    'es-ES permissão' = @('Los comandos de shell de red necesitan permiso de ubicación para acceder a la información de WLAN. Active los servicios de ubicación en la página Ubicación de la configuración de Privacidad y seguridad.',
        '', 'Este es el URI de la página Ubicación en la aplicación Configuración:', 'ms-settings:privacy-location', 'La función WlanQueryInterface devuelve el error 5:', 'Acceso denegado.')
}

# --- resultados SIMULADOS das sondas (Test-SondasRede): por Tipo ou por alvo; padrão 'ok' ---
function New-ResultadoSimT { param($Sonda, [hashtable]$Especificacao = @{})
    $e = if ($Especificacao.ContainsKey("$($Sonda.Alvo)")) { $Especificacao["$($Sonda.Alvo)"] } elseif ($Especificacao.ContainsKey("$($Sonda.Tipo)")) { $Especificacao["$($Sonda.Tipo)"] } else { 'ok' }
    $mk = { param([bool]$Ok, [string]$Det = '', [string[]]$End = @(), $Tipo = $null, $Erro = $null)
        [pscustomobject]@{ Sonda = $Sonda; Sucesso = $Ok; Detalhe = $Det; Enderecos = @($End); DuracaoMs = 7; Erro = $Erro; ErroTipo = $Tipo } }
    $t = "$($Sonda.Tipo)"
    switch ($e) {
        'ok'            { if ($t -eq 'DnsNcsi') { & $mk $true '2 endereço(s)' @('131.107.255.255', 'fd3e:4f5a:5b81::1') } elseif ($t -eq 'HttpNcsi') { & $mk $true 'Microsoft Connect Test' }
                          elseif ($t -eq 'Gateway') { & $mk $true 'respondeu em 1 ms' @("$($Sonda.Alvo)") } else { & $mk $true 'conectou' @('52.96.0.1') } }
        'okv6'          { & $mk $true '1 endereço(s)' @('fd3e:4f5a:5b81::1') }
        'okproxy'       { & $mk $true 'Microsoft Connect Test' @('proxy.empresa.local:8080') }
        'dif'           { if ($t -eq 'DnsNcsi') { & $mk $true '1 endereço(s)' @('10.0.0.1') } else { & $mk $true '<html><head><title>Login do hotel</title>' } }
        'portalssid'    { & $mk $true ('<html><title>Bem-vindo à ' + $Script:SsidT + '</title>') }
        'falhou'        { & $mk $false '' @() $(if ($t -eq 'DnsNcsi') { 'NaoResolvido' } elseif ($t -eq 'Gateway') { 'Outro' } else { 'Recusado' }) 'erro simulado' }
        'naoresolvido'  { & $mk $false '' @() 'NaoResolvido' 'nome não resolvido (simulado)' }   # revisão (R53): falha de NOME de HTTP ou TCP
        'esgotado'      { & $mk $false '' @() 'Timeout' 'tempo esgotado (simulado)' }
        'indeterminado' { & $mk $false '' @() $null 'runspace falhou (simulado)' }
        'ausente'       { }
    } }
function Get-InterpT { param([string]$Inv = 'Ethernet', [hashtable]$Sondas = @{}, [hashtable]$Cfg = @{})
    $c = Get-DefaultConfig; foreach ($k in @($Cfg.Keys)) { $c[$k] = $Cfg[$k] }
    $iv = Get-InvT $Inv; $pl = Get-PlanoConectividade -Inventario $iv -Configuracao $c   # $iv: "$inv" seria o MESMO parâmetro [string]$Inv (nomes sem caixa)
    $res = @(foreach ($s in @($pl.Sondas)) { New-ResultadoSimT $s $Sondas })
    Get-InterpretacaoConectividade -Inventario $iv -Plano $pl -Resultados $res }
# rede simulada para a orquestração: inventário bruto e sondas (1ª chamada; -Depois = chamadas seguintes)
function Set-RedeSimuladaT { param([string]$Inventario = 'Ethernet', [hashtable]$Sondas = @{}, [hashtable]$Depois = $null)
    $Script:BrutoT = Get-BrutoT $Inventario; $Script:SondasT = $Sondas; $Script:SondasDepoisT = $Depois; $Script:ChamadasSondasT = 0
    Set-Mock 'Read-InventarioRede' { Add-Chamada 'Read-InventarioRede'; $Script:BrutoT }
    Set-Mock 'Test-SondasRede' { param($Plano) $Script:ChamadasSondasT++
        Add-Chamada ('Test-SondasRede:' + ((@($Plano.Sondas) | ForEach-Object { $_.Tipo }) -join ','))
        $esp = if ($Script:ChamadasSondasT -ge 2 -and $null -ne $Script:SondasDepoisT) { $Script:SondasDepoisT } else { $Script:SondasT }
        @(foreach ($s in @($Plano.Sondas)) { New-ResultadoSimT $s $esp }) } }
# cache de DNS simulado: contagens antes/depois, falhas e a presença do cmdlet (Test-ComandoDisponivel)
function Set-CacheDnsSimuladoT { param([int]$Antes = 12, [int]$Depois = 3, [switch]$FalhaLimpar, [switch]$FalhaReler, [bool]$TemCmdlet = $true)
    $Script:CacheT = @($Antes, $Depois); $Script:CacheIdxT = 0; $Script:FalhaLimparT = [bool]$FalhaLimpar; $Script:FalhaRelerT = [bool]$FalhaReler; $Script:TemCmdletT = $TemCmdlet
    Set-Mock 'Test-ComandoDisponivel' { param([string]$Nome) Add-Chamada ('TemComando:{0}' -f $Nome); if ($Nome -eq 'Clear-DnsClientCache') { $Script:TemCmdletT } else { $true } }
    Set-Mock 'Get-DnsClientCache' { [CmdletBinding()] param() Add-Chamada 'Get-DnsClientCache'
        if ($Script:CacheIdxT -ge 1 -and $Script:FalhaRelerT) { throw 'releitura falhou (simulado)' }
        $n = $Script:CacheT[[Math]::Min($Script:CacheIdxT, 1)]; $Script:CacheIdxT++; @(for ($k = 1; $k -le $n; $k++) { [pscustomobject]@{ Entry = "nome$k.exemplo" } }) }
    Set-Mock 'Clear-DnsClientCache' { [CmdletBinding()] param() Add-Chamada 'Clear-DnsClientCache'; if ($Script:FalhaLimparT) { throw (New-Object System.UnauthorizedAccessException('acesso negado (simulado)')) } } }
function Get-StatusT { param([string]$Nome) if ($Script:ModulosDetalhe.Contains($Nome)) { $Script:ModulosDetalhe[$Nome] } else { $null } }
function Get-TextosStatusT { param([string]$Nome) $d = Get-StatusT $Nome; if (-not $d) { return @() }; @(@($d.Evidencias) + @("$($d.Motivo)", "$($d.Resultado)")) }
function Get-LogT { param([string]$Padrao) @($Script:Log | Where-Object { $_ -match $Padrao }) }

if (Test-Grupo 'R') {
# =============================================================================
#  R — REDE: INVENTÁRIO
# =============================================================================
Write-Host ''; Write-Host '=== R — REDE (opção 15): inventário, netsh, plano, interpretação, ações, telas e submenu ===' -ForegroundColor Cyan
Reset-CenarioR

Test-Caso -Id 'R1' -Tipo Positivo 'Inventário: Ethernet DHCP com gateway; loopback e túnel (teredo, isatap) FORA da lista e contados; link-local não é IPv6 global; principal, resumo e situação REDE_LOCAL_OK' {
    $inv = Get-InvT 'Ethernet'; $x = @($inv.Interfaces)[0]
    Test-TudoT ([ordered]@{ consultado = ($inv.Consultado -eq $true); uma = (@($inv.Interfaces).Count -eq 1); excluidas = ($inv.Excluidas -eq 3)
        tipo = ($x.Tipo -ceq 'Ethernet') -and $x.Fisica -and $x.Conectada; dhcp = ($x.Dhcp -eq $true); gateway = $x.TemGateway -and ((@($x.Gateways) -join ',') -eq '192.168.0.1')
        ipv4 = ((@($x.IPv4) -join ',') -eq '192.168.0.10/24') -and -not $x.Apipa; semV6Global = (@($x.IPv6Global).Count -eq 0); principal = [object]::ReferenceEquals($inv.Principal, $x)
        resumo = ($inv.Resumo.Conectadas -eq 1) -and ($inv.Resumo.FisicasConectadas -eq 1) -and ($inv.Resumo.ComGateway -eq 1) -and ((@($inv.Resumo.ServidoresDns) -join ',') -eq '192.168.0.1,8.8.8.8')
        situacao = ($inv.Resumo.Situacao -ceq 'REDE_LOCAL_OK') }) }
Test-Caso -Id 'R2' -Tipo Positivo 'Inventário: Wi-Fi conectada vem ANTES da Ethernet desconectada; IPv6 global = só 2000::/3 (fora link-local, ULA e "2::1"); DNS de reserva fec0:0:0:ffff:: fora; banda larga móvel (Wwanpp) é física (Outro)' {
    $inv = Get-InvT 'Wifi'; $l = @($inv.Interfaces); $bl = Get-InvT 'BandaLarga'
    Test-TudoT ([ordered]@{ ordem = ((@($l | ForEach-Object { $_.Nome }) -join ',') -ceq 'Wi-Fi,Ethernet'); wifi = ($l[0].Tipo -ceq 'Wi-Fi') -and $l[0].Fisica -and $l[0].Conectada
        desconectada = -not $l[1].Conectada; ipv6 = ((@($l[0].IPv6Global) -join ',') -eq '2804:14c:65:1::20,3fff:1::9'); dnsSemReserva = ((@($l[0].Dns) -join ',') -eq '10.1.1.1')
        principal = ($inv.Principal.Nome -ceq 'Wi-Fi'); situacao = ($inv.Resumo.Situacao -ceq 'REDE_LOCAL_OK')
        bandaLarga = (@($bl.Interfaces)[0].Tipo -ceq 'Outro') -and @($bl.Interfaces)[0].Fisica -and ($bl.Resumo.Situacao -ceq 'REDE_LOCAL_OK') }) ((@($l[0].IPv6Global) -join ',')) }
Test-Caso -Id 'R3' -Tipo Positivo 'Inventário: APIPA (todo IPv4 em 169.254/16) => REDE_APIPA; IPv4 fixo sem gateway => REDE_SEM_GATEWAY (DHCP não)' {
    $a = Get-InvT 'Apipa'; $s = Get-InvT 'SemGateway'
    Test-TudoT ([ordered]@{ apipa = @($a.Interfaces)[0].Apipa -and -not @($a.Interfaces)[0].TemGateway -and ($a.Resumo.Apipa -eq 1) -and ($a.Resumo.Situacao -ceq 'REDE_APIPA')
        semGw = -not @($s.Interfaces)[0].Apipa -and -not @($s.Interfaces)[0].TemGateway -and (@($s.Interfaces)[0].Dhcp -eq $false) -and ($s.Resumo.Situacao -ceq 'REDE_SEM_GATEWAY') }) }
Test-Caso -Id 'R4' -Tipo Positivo 'Inventário: VPN por PPP e por descrição (Fortinet, TAP); virtual por vEthernet, Hyper-V Virtual, VMware, WSL e Wi-Fi Direct; Bluetooth é Outro (física); a placa de uma VM (Microsoft Hyper-V Network Adapter) é Ethernet; físicas primeiro' {
    $v = Get-InvT 'Vpn'; $vl = @($v.Interfaces); $w = Get-InvT 'Virtual'; $wl = @($w.Interfaces); $ra = Get-InvT 'Radios'
    $tipoDe = { param($Inv, $N) (Get-IfT $Inv $N).Tipo }
    Test-TudoT ([ordered]@{ fortinet = ((& $tipoDe $v 'Ethernet 3') -ceq 'VPN'); ppp = ((& $tipoDe $v 'Conexão VPN') -ceq 'VPN'); tap = ((& $tipoDe $v 'OpenVPN TAP') -ceq 'VPN')
        ordemVpn = ((@($vl | ForEach-Object { $_.Nome }) -join '|') -ceq ($Script:NomeT + '|Conexão VPN|Ethernet 3|OpenVPN TAP')) -and ($v.Principal.Nome -ceq $Script:NomeT)
        virtuais = (@('vEthernet (Default Switch)', 'VMware Network Adapter VMnet8', 'vEthernet (WSL)' | Where-Object { (& $tipoDe $w $_) -cne 'Virtual' }).Count -eq 0)
        placaDaVm = ((& $tipoDe $w 'Ethernet') -ceq 'Ethernet') -and ($wl[0].Nome -ceq 'Ethernet') -and ($w.Principal.Nome -ceq 'Ethernet') -and ($w.Resumo.FisicasConectadas -eq 1)
        bluetooth = ((& $tipoDe $ra 'Conexão de Rede Bluetooth') -ceq 'Outro') -and (Get-IfT $ra 'Conexão de Rede Bluetooth').Fisica
        wifiDirect = ((& $tipoDe $ra 'Conexão Local* 2') -ceq 'Virtual') -and -not (Get-IfT $ra 'Conexão Local* 2').Fisica -and ($ra.Principal.Nome -ceq 'Ethernet')
        situacao = ($v.Resumo.Situacao -ceq 'REDE_LOCAL_OK') -and ($w.Resumo.Situacao -ceq 'REDE_LOCAL_OK') -and ($ra.Resumo.Situacao -ceq 'REDE_LOCAL_OK') }) }
Test-Caso -Id 'R5' -Tipo Positivo 'Inventário: só desconectadas (e um vEthernet ativo) => REDE_SEM_INTERFACE; só IPv6 com gateway IPv6 => REDE_LOCAL_OK; Hyper-V externo => principal é o vEthernet; sem gateway em nenhuma: principal = física COM endereço (APIPA); falha => Consultado $false, sem situação' {
    $d = Get-InvT 'Desconectada'; $s6 = Get-InvT 'SoIPv6'; $h = Get-InvT 'HyperVExterno'; $ha = Get-InvT 'HyperVApipa'
    $f = ConvertTo-InventarioRede -Bruto ([pscustomobject]@{ Consultado = $false; Erro = 'acesso negado (simulado)'; Interfaces = @() }); $n = ConvertTo-InventarioRede -Bruto $null
    Test-TudoT ([ordered]@{ semInterface = ($d.Resumo.FisicasConectadas -eq 0) -and ($d.Resumo.Conectadas -eq 1) -and ($d.Resumo.Situacao -ceq 'REDE_SEM_INTERFACE') -and ($null -eq $d.Principal)
        ultimaDesconectada = (-not @($d.Interfaces)[-1].Conectada) -and (@($d.Interfaces)[0].Tipo -ceq 'Virtual')
        soIPv6 = (@(@($s6.Interfaces)[0].IPv4).Count -eq 0) -and -not @($s6.Interfaces)[0].Apipa -and @($s6.Interfaces)[0].TemGateway -and ($s6.Resumo.Situacao -ceq 'REDE_LOCAL_OK') -and ((@(@($s6.Interfaces)[0].IPv6Global) -join ',') -eq '2001:db8:1::10')
        hyperV = ($h.Principal.Nome -ceq 'vEthernet (Externo)') -and ($h.Resumo.Situacao -ceq 'REDE_LOCAL_OK')
        principalComEndereco = ($ha.Principal.Nome -ceq 'Ethernet') -and ($ha.Resumo.Situacao -ceq 'REDE_APIPA')
        falhou = ($f.Consultado -eq $false) -and ($f.Erro -ceq 'acesso negado (simulado)') -and ($null -eq $f.Resumo.Situacao) -and ($null -eq $f.Principal) -and ($n.Consultado -eq $false) -and ($n.Erro -ceq 'inventário ausente') }) }

# =============================================================================
#  R — netsh wlan show interfaces (pt-BR, en-US, es-ES)
# =============================================================================
Test-Caso -Id 'R6' -Tipo Positivo 'netsh conectado nos três idiomas: SSID pela linha "SSID" EXATA (valor com ":" inteiro), sinal NN%, uma interface' {
    $ruins = New-Object System.Collections.ArrayList
    foreach ($c in @(@('en-US conectado', 'Rede:Casa 5G', 92), @('pt-BR conectado', $Script:SsidT, 78), @('es-ES conectado', 'MiRed_Oficina', 65))) {
        $w = ConvertFrom-SaidaNetshWlan -Linhas $Script:NetshT[$c[0]] -Codigo 0
        if ($w.Estado -cne 'Conectado' -or $w.Ssid -cne $c[1] -or $w.SinalPct -ne $c[2] -or $w.Interfaces -ne 1 -or -not @($w.Redes)[0].Conectada) { [void]$ruins.Add(('{0}: {1} "{2}" {3}%' -f $c[0], $w.Estado, $w.Ssid, $w.SinalPct)) } }
    Test-TudoT ([ordered]@{ tres = ($ruins.Count -eq 0) }) ($ruins -join ' | ') }
Test-Caso -Id 'R7' -Tipo Positivo 'netsh desconectado (sem SSID) => Desconectado; sem interface (nenhum GUID, retorno 0) => SemInterface; nos três idiomas' {
    $ruins = New-Object System.Collections.ArrayList
    foreach ($i in 'en-US', 'pt-BR', 'es-ES') {
        $d = ConvertFrom-SaidaNetshWlan -Linhas $Script:NetshT["$i desconectado"] -Codigo 0
        if ($d.Estado -cne 'Desconectado' -or $null -ne $d.Ssid -or $d.Interfaces -ne 1) { [void]$ruins.Add("$i desconectado: $($d.Estado)") }
        $s = ConvertFrom-SaidaNetshWlan -Linhas $Script:NetshT["$i sem interface"] -Codigo 0
        if ($s.Estado -cne 'SemInterface' -or $s.Interfaces -ne 0) { [void]$ruins.Add("$i sem interface: $($s.Estado)") } }
    Test-TudoT ([ordered]@{ tres = ($ruins.Count -eq 0) }) ($ruins -join ' | ') }
Test-Caso -Id 'R8' -Tipo Positivo 'netsh sem permissão de localização (ms-settings:privacy-location) => SemPermissao nos três idiomas, com ou sem linhas GUID e com retorno 0 ou 1; nenhum SSID' {
    $ruins = New-Object System.Collections.ArrayList
    foreach ($i in 'en-US', 'pt-BR', 'es-ES') { foreach ($cod in 0, 1) {
        $p = ConvertFrom-SaidaNetshWlan -Linhas $Script:NetshT["$i permissão"] -Codigo $cod
        if ($p.Estado -cne 'SemPermissao' -or $null -ne $p.Ssid) { [void]$ruins.Add(('{0}/{1}: {2}' -f $i, $cod, $p.Estado)) } } }
    Test-TudoT ([ordered]@{ tres = ($ruins.Count -eq 0); comGuid = ((ConvertFrom-SaidaNetshWlan -Linhas $Script:NetshT['pt-BR permissão'] -Codigo 1).Interfaces -eq 1) }) ($ruins -join ' | ') }
Test-Caso -Id 'R9' -Tipo Positivo 'BSSID nunca vira SSID ("AP BSSID", "BSSID", "BSSID do AP", "ssid" minúsculo, antes ou sem a linha SSID); BSSID e endereço físico não ficam no objeto; erro ao iniciar e retorno 1 sem GUID => Falhou' {
    $semSsid = @('There is 1 interface on the system:', '    Name : Wi-Fi', '    GUID : 3f8a6b0c-1234-4c5d-9e8f-0a1b2c3d4e5f', '    Physical address : a4:c3:f0:11:22:33',
                 '    State : associating', '    BSSID do AP : 7c:10:c9:aa:bb:cc', '    AP BSSID : 7c:10:c9:aa:bb:cc', '    BSSID : 7c:10:c9:aa:bb:cc', '    ssid : minusculo', '    Signal : 40%')
    $antes = @('    GUID : 3f8a6b0c-1234-4c5d-9e8f-0a1b2c3d4e5f', '    BSSID : 7c:10:c9:aa:bb:cc', '    SSID : Certa', '    AP BSSID : 11:22:33:44:55:66')
    $a = ConvertFrom-SaidaNetshWlan -Linhas $semSsid -Codigo 0; $b = ConvertFrom-SaidaNetshWlan -Linhas $antes -Codigo 0
    $todos = @(foreach ($k in @($Script:NetshT.Keys)) { ConvertFrom-SaidaNetshWlan -Linhas $Script:NetshT[$k] -Codigo 0 }) + @($a, $b)
    $json = ($todos | ConvertTo-Json -Depth 6)
    $f1 = ConvertFrom-SaidaNetshWlan -Linhas @() -Codigo -1 -ErroInicializacao 'netsh.exe não encontrado'
    $f2 = ConvertFrom-SaidaNetshWlan -Linhas @('The Wireless AutoConfig Service (wlansvc) is not running.') -Codigo 1
    Test-TudoT ([ordered]@{ semSsid = ($a.Estado -ceq 'Desconectado') -and ($null -eq $a.Ssid) -and ($a.SinalPct -eq $null); antes = ($b.Ssid -ceq 'Certa')
        nadaGuardado = -not $json.Contains('7c:10:c9') -and -not $json.Contains('11:22:33:44:55:66') -and -not $json.Contains('a4:c3:f0') -and -not $json.Contains('f0:9f:c2')
        falhaInicio = ($f1.Estado -ceq 'Falhou') -and ($f1.Erro -ceq 'netsh.exe não encontrado')
        falhaRetorno = ($f2.Estado -ceq 'Falhou') -and ($f2.Erro -ceq 'The Wireless AutoConfig Service (wlansvc) is not running.') }) }

# =============================================================================
#  R — PLANO DAS SONDAS
# =============================================================================
Test-Caso -Id 'R10' -Tipo Positivo 'Plano padrão: Gateway (informativo) ao 1º gateway da principal, DNS e HTTP do NCSI com o esperado (IPv4 e IPv6 do DNS), um TCP por alvo padrão; prazo 3 s; nada inválido' {
    $pl = Get-PlanoConectividade -Inventario (Get-InvT 'Ethernet') -Configuracao (Get-DefaultConfig); $s = @($pl.Sondas)
    Test-TudoT ([ordered]@{ tipos = ((@($s | ForEach-Object { $_.Tipo }) -join ',') -ceq 'Gateway,DnsNcsi,HttpNcsi,Tcp,Tcp')
        gateway = ($s[0].Alvo -ceq '192.168.0.1') -and ($s[0].Decide -eq $false)
        dns = ($s[1].Alvo -ceq 'dns.msftncsi.com') -and ($s[1].Esperado -ceq '131.107.255.255') -and ($s[1].EsperadoIPv6 -ceq 'fd3e:4f5a:5b81::1') -and $s[1].Decide
        http = ($s[2].Alvo -ceq 'http://www.msftconnecttest.com/connecttest.txt') -and ($s[2].Esperado -ceq 'Microsoft Connect Test') -and ($s[2].Porta -eq 80)
        tcp = ($s[3].Alvo -ceq 'outlook.office365.com:443') -and ($s[3].NomeHost -ceq 'outlook.office365.com') -and ($s[3].Porta -eq 443) -and ($s[4].Alvo -ceq 'login.microsoftonline.com:443')
        prazo = ($pl.TimeoutSeg -eq 3); externos = ($pl.Externos -eq $true); semInvalidos = (@($pl.AlvosInvalidos).Count -eq 0) }) }
Test-Caso -Id 'R11' -Tipo Positivo 'Plano: alvos inválidos (sem porta, porta 0 e 70000, espaço, sem nome, "_", hífen no início) listados À PARTE; [IPv6]:porta aceito; repetido (sem diferenciar maiúsculas) uma vez só' {
    $c = Get-DefaultConfig
    $c['AlvosConectividade'] = @('ok.example.com:443', 'semporta', 'host:0', 'host:70000', 'a b:443', ':443', '[2001:db8::1]:8443', 'OK.example.com:443', 'host_sub:80', '-inicio.com:443', ' espaco.example.com:80 ')
    $pl = Get-PlanoConectividade -Inventario (Get-InvT 'Ethernet') -Configuracao $c
    $tcp = @(@($pl.Sondas) | Where-Object { $_.Tipo -eq 'Tcp' })
    Test-TudoT ([ordered]@{ validos = ((@($tcp | ForEach-Object { $_.Alvo }) -join ',') -ceq 'ok.example.com:443,[2001:db8::1]:8443,espaco.example.com:80')
        ipv6 = ($tcp[1].NomeHost -ceq '2001:db8::1') -and ($tcp[1].Porta -eq 8443)
        invalidos = ((@($pl.AlvosInvalidos) -join ',') -ceq 'semporta,host:0,host:70000,a b:443,:443,host_sub:80,-inicio.com:443') }) ((@($pl.AlvosInvalidos) -join ',')) }
Test-Caso -Id 'R12' -Tipo Positivo 'Plano: TestarConectividadeExterna=false => só o Gateway; sem gateway => sem a sonda do Gateway (DNS, HTTP e TCP continuam)' {
    $c = Get-DefaultConfig; $c['TestarConectividadeExterna'] = $false
    $a = Get-PlanoConectividade -Inventario (Get-InvT 'Ethernet') -Configuracao $c
    $b = Get-PlanoConectividade -Inventario (Get-InvT 'SemGateway') -Configuracao (Get-DefaultConfig)
    Test-TudoT ([ordered]@{ soGateway = ((@(@($a.Sondas) | ForEach-Object { $_.Tipo }) -join ',') -ceq 'Gateway') -and ($a.Externos -eq $false)
        semGateway = ((@(@($b.Sondas) | ForEach-Object { $_.Tipo }) -join ',') -ceq 'DnsNcsi,HttpNcsi,Tcp,Tcp') }) }
Test-Caso -Id 'R13' -Tipo Regressao 'Plano: prazo limitado a 1–30 s; chaves AUSENTES = padrões do esquema; sem inventário => nenhuma sonda do Gateway' {
    $c = Get-DefaultConfig; $c['TimeoutConectividadeSegundos'] = 99; $alto = Get-PlanoConectividade -Inventario (Get-InvT 'Ethernet') -Configuracao $c
    $c['TimeoutConectividadeSegundos'] = 0; $baixo = Get-PlanoConectividade -Inventario (Get-InvT 'Ethernet') -Configuracao $c
    $vazio = Get-PlanoConectividade -Inventario $null -Configuracao @{}
    Test-TudoT ([ordered]@{ alto = ($alto.TimeoutSeg -eq 30); baixo = ($baixo.TimeoutSeg -eq 1)
        padroes = ($vazio.TimeoutSeg -eq 3) -and ($vazio.Externos -eq $true) -and ((@(@($vazio.Sondas) | ForEach-Object { $_.Tipo }) -join ',') -ceq 'DnsNcsi,HttpNcsi,Tcp,Tcp') }) }

# =============================================================================
#  R — INTERPRETAÇÃO (tabela)
# =============================================================================
$Script:TabelaInterpT = @(
    @('REDE_SEM_INTERFACE', 'Falha', 'Desconectada', @{}, @{}),
    @('REDE_APIPA', 'Falha', 'Apipa', @{}, @{}),
    @('REDE_SEM_GATEWAY', 'Atencao', 'SemGateway', @{}, @{}),
    @('REDE_EXTERNO_DESLIGADO', 'Info', 'Ethernet', @{ Gateway = 'esgotado' }, @{ TestarConectividadeExterna = $false }),
    @('REDE_DNS_FALHOU', 'Falha', 'Ethernet', @{ DnsNcsi = 'falhou' }, @{}),
    @('REDE_DNS_DIVERGENTE', 'Atencao', 'Ethernet', @{ DnsNcsi = 'dif' }, @{}),
    @('REDE_PORTAL_CATIVO', 'Atencao', 'Ethernet', @{ HttpNcsi = 'dif' }, @{}),
    @('REDE_PROXY', 'Atencao', 'Ethernet', @{ HttpNcsi = 'okproxy'; Tcp = 'esgotado' }, @{}),
    @('REDE_SAIDA_BLOQUEADA', 'Falha', 'Ethernet', @{ HttpNcsi = 'falhou'; Tcp = 'falhou' }, @{}),
    @('REDE_SERVICO_FALHOU', 'Atencao', 'Ethernet', @{ 'login.microsoftonline.com:443' = 'falhou' }, @{}),
    @('REDE_INCONCLUSIVO', 'SemDado', 'Ethernet', @{ DnsNcsi = 'esgotado'; HttpNcsi = 'esgotado'; Tcp = 'esgotado' }, @{}),
    @('REDE_OK', 'Conforme', 'Ethernet', @{}, @{}))
Test-Caso -Id 'R14' -Tipo Contrato 'Interpretação por tabela: um caso por código (12, na ordem da especificação) com o nível certo; título, texto e próximo passo preenchidos; OferecerLimpezaDns SÓ no REDE_DNS_FALHOU' {
    $ruins = New-Object System.Collections.ArrayList; $vistos = @()
    foreach ($c in $Script:TabelaInterpT) {
        $i = Get-InterpT -Inv $c[2] -Sondas $c[3] -Cfg $c[4]; $vistos += $i.Codigo
        if ($i.Codigo -cne $c[0] -or $i.Nivel -cne $c[1] -or -not $i.Titulo -or -not $i.Texto -or ($i.OferecerLimpezaDns -ne ($c[0] -eq 'REDE_DNS_FALHOU')) -or
            ($c[0] -ne 'REDE_OK' -and -not $i.ProximoPasso)) { [void]$ruins.Add(('{0}: {1}/{2} oferta={3}' -f $c[0], $i.Codigo, $i.Nivel, $i.OferecerLimpezaDns)) } }
    Test-TudoT ([ordered]@{ todos = ($ruins.Count -eq 0); doze = ((@($vistos) -join ',') -ceq ($Script:CodigosRede -join ',')) }) ($ruins -join ' | ') }
Test-Caso -Id 'R15' -Tipo Contrato 'Ping ao gateway sem resposta NUNCA vira "sem rede": com o resto respondendo => REDE_OK (a leitura do gateway é Info e diz "informativo"); com o resto esgotado => REDE_INCONCLUSIVO' {
    $ok = Get-InterpT -Sondas @{ Gateway = 'esgotado' }; $ok2 = Get-InterpT -Sondas @{ Gateway = 'falhou' }
    $inc = Get-InterpT -Sondas @{ Gateway = 'falhou'; DnsNcsi = 'esgotado'; HttpNcsi = 'esgotado'; Tcp = 'esgotado' }
    $gw = @($ok.Sondas)[0]
    Test-TudoT ([ordered]@{ ok = ($ok.Codigo -ceq 'REDE_OK') -and ($ok.Nivel -ceq 'Conforme') -and ($ok2.Codigo -ceq 'REDE_OK')
        informativo = ($gw.Tipo -ceq 'Gateway') -and ($gw.Nivel -ceq 'Info') -and $gw.Texto.Contains('informativo') -and $ok.Texto.Contains('não respondeu ao ping (informativo)')
        inconclusivo = ($inc.Codigo -ceq 'REDE_INCONCLUSIVO') -and ($inc.Nivel -ceq 'SemDado') }) }
Test-Caso -Id 'R16' -Tipo Contrato 'Tempo esgotado sem outra prova = REDE_INCONCLUSIVO (DNS, HTTP ou alvo esgotado; sonda sem resultado ou indeterminada); sem inventário, sem plano ou sem resultados: inconclusivo, NUNCA OK' {
    $c = @(@{ DnsNcsi = 'esgotado' }, @{ HttpNcsi = 'esgotado'; Tcp = 'esgotado' }, @{ HttpNcsi = 'falhou'; 'outlook.office365.com:443' = 'esgotado'; 'login.microsoftonline.com:443' = 'falhou' },
           @{ DnsNcsi = 'ausente' }, @{ HttpNcsi = 'indeterminado'; Tcp = 'indeterminado' }, @{ HttpNcsi = 'esgotado' }, @{ 'outlook.office365.com:443' = 'esgotado' }, @{ Tcp = 'esgotado' })
    $cods = @(foreach ($x in $c) { (Get-InterpT -Sondas $x).Codigo })
    $inv = Get-InvT 'Ethernet'; $pl = Get-PlanoConectividade -Inventario $inv -Configuracao (Get-DefaultConfig)
    $semRes = Get-InterpretacaoConectividade -Inventario $inv -Plano $pl -Resultados @()
    $semInv = Get-InterpretacaoConectividade -Inventario (ConvertTo-InventarioRede -Bruto $null) -Plano $pl -Resultados @()
    $semPlano = Get-InterpretacaoConectividade -Inventario $inv -Plano $null -Resultados @()
    $txt = (Get-InterpT -Sondas @{ Tcp = 'esgotado' }).Texto
    Test-TudoT ([ordered]@{ esgotados = (@($cods | Where-Object { $_ -cne 'REDE_INCONCLUSIVO' }).Count -eq 0); semResultados = ($semRes.Codigo -ceq 'REDE_INCONCLUSIVO') -and (@($semRes.Sondas).Count -eq 5)
        semInventario = ($semInv.Codigo -ceq 'REDE_INCONCLUSIVO'); semPlano = ($semPlano.Codigo -ceq 'REDE_INCONCLUSIVO')
        texto = $txt.StartsWith('A internet responde, mas sem resposta') -and $txt.Contains('Tempo esgotado não prova falha nem sucesso') }) ($cods -join ',') }
Test-Caso -Id 'R17' -Tipo Regressao 'Fronteiras: HTTP falhou e TCP ok => SERVICO; HTTP ok DIRETO e todo TCP falhou => SERVICO (não proxy); proxy de fato com TCP esgotado ou falho => PROXY, também com DNS esgotado; HTTP falhou sem alvos => SAIDA; HTTP ok sem alvos => OK; DNS só com o esperado IPv6 => OK; DNS falhou vence PROXY' {
    $semAlvos = @{ AlvosConectividade = @() }
    Test-TudoT ([ordered]@{ http80 = ((Get-InterpT -Sondas @{ HttpNcsi = 'falhou' }).Codigo -ceq 'REDE_SERVICO_FALHOU')
        diretoSemTcp = ((Get-InterpT -Sondas @{ Tcp = 'falhou' }).Codigo -ceq 'REDE_SERVICO_FALHOU')
        proxyEsgotado = ((Get-InterpT -Sondas @{ HttpNcsi = 'okproxy'; Tcp = 'esgotado' }).Codigo -ceq 'REDE_PROXY')
        proxyFalhou = ((Get-InterpT -Sondas @{ HttpNcsi = 'okproxy'; Tcp = 'falhou' }).Codigo -ceq 'REDE_PROXY')
        proxySemDns = ((Get-InterpT -Sondas @{ DnsNcsi = 'esgotado'; HttpNcsi = 'okproxy'; Tcp = 'esgotado' }).Codigo -ceq 'REDE_PROXY')
        proxyComTcpOk = ((Get-InterpT -Sondas @{ HttpNcsi = 'okproxy' }).Codigo -ceq 'REDE_OK')
        saidaSemAlvos = ((Get-InterpT -Sondas @{ HttpNcsi = 'falhou' } -Cfg $semAlvos).Codigo -ceq 'REDE_SAIDA_BLOQUEADA')
        okSemAlvos = ((Get-InterpT -Cfg $semAlvos).Codigo -ceq 'REDE_OK'); dnsV6 = ((Get-InterpT -Sondas @{ DnsNcsi = 'okv6' }).Codigo -ceq 'REDE_OK')
        portal = ((Get-InterpT -Sondas @{ DnsNcsi = 'esgotado'; HttpNcsi = 'dif' }).Codigo -ceq 'REDE_PORTAL_CATIVO')
        dnsAntesProxy = ((Get-InterpT -Sondas @{ DnsNcsi = 'falhou'; HttpNcsi = 'okproxy'; Tcp = 'falhou' }).Codigo -ceq 'REDE_DNS_FALHOU') -and (Get-InterpT -Sondas @{ DnsNcsi = 'falhou'; HttpNcsi = 'okproxy' }).Texto.Contains('pelo proxy do sistema funcionou')
        servicoMisto = (Get-InterpT -Sondas @{ 'outlook.office365.com:443' = 'falhou'; 'login.microsoftonline.com:443' = 'esgotado' }).Texto.Contains('sem resposta no prazo: login.microsoftonline.com:443')
        proxyTexto = (Get-InterpT -Sondas @{ HttpNcsi = 'okproxy'; Tcp = 'falhou' }).Texto.Contains('pelo proxy do sistema') }) }
Test-Caso -Id 'R18' -Tipo Contrato 'Evidências GENÉRICAS (tipos, contagens, estado de cada sonda e os alvos do config.json): sem MAC, SSID, nome de placa, IP nem proxy, em todos os códigos; uma leitura por sonda, na ordem do plano' {
    $vaz = New-Object System.Collections.ArrayList
    foreach ($c in $Script:TabelaInterpT) {
        $i = Get-InterpT -Inv $c[2] -Sondas $c[3] -Cfg $c[4]
        foreach ($v in (Get-VazamentosT -Textos @(@($i.Evidencias) + @($i.Titulo)))) { [void]$vaz.Add("$($c[0]): $v") }
        if (@($i.Evidencias).Count -lt 3) { [void]$vaz.Add("$($c[0]): poucas evidências") } }
    $i = Get-InterpT -Sondas @{ 'login.microsoftonline.com:443' = 'falhou' }
    $ordem = ((@(@($i.Sondas) | ForEach-Object { $_.Tipo }) -join ',') -ceq 'Gateway,DnsNcsi,HttpNcsi,Tcp,Tcp')
    $ev = @($i.Evidencias) -join ' | '; $evP = @((Get-InterpT -Sondas @{ HttpNcsi = 'okproxy' }).Evidencias) -join ' | '
    Test-TudoT ([ordered]@{ semVazamento = ($vaz.Count -eq 0); ordem = $ordem; proxyGenerico = $evP.Contains('http ncsi: Ok (proxy)')
        conteudo = $ev.Contains('principal: Ethernet') -and $ev.Contains('gateway: Ok') -and $ev.Contains('tcp login.microsoftonline.com:443: Falhou (Recusado)') -and $ev.Contains('dns ncsi: Ok') }) (($vaz | Select-Object -First 3) -join ' | ') }

# =============================================================================
#  R — BLOCO AUTÔNOMO, EFEITOS COM DUBLÊS E GUARDAS
# =============================================================================
Test-Caso -Id 'R19' -Tipo Contrato 'Get-BlocoSondaRede AUTÔNOMO: pelo AST nenhum comando é função do módulo (só New-Object) e nenhum $Script:/$Global:/$using:; num runspace NOVO (sem o módulo) devolve os 6 campos — tipo desconhecido e URL inválida, sem tocar a rede' {
    $b = Get-BlocoSondaRede
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $doModulo = @($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
    $cmds = @($b.Ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Select-Object -Unique)
    $escopo = @($b.Ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.UsingExpressionAst] -or ($x -is [System.Management.Automation.Language.VariableExpressionAst] -and "$($x.VariablePath.UserPath)" -match '^(?i)(script|global|using):') }, $true))
    $roda = { param($Sonda)
        $ps = [powershell]::Create()
        try { [void]$ps.AddScript($b.ToString()); [void]$ps.AddArgument($Sonda); [void]$ps.AddArgument(1); @($ps.Invoke()) } finally { $ps.Dispose() } }
    $o1 = @(& $roda ([pscustomobject]@{ Tipo = 'Desconhecido'; Alvo = 'x' })); $o2 = @(& $roda ([pscustomobject]@{ Tipo = 'HttpNcsi'; Alvo = 'isto nao e uma url' }))
    $campos = 'Sucesso,Detalhe,Enderecos,DuracaoMs,Erro,ErroTipo'
    Test-TudoT ([ordered]@{ semFuncaoDoModulo = (@($cmds | Where-Object { $doModulo -contains $_ }).Count -eq 0); soNewObject = ((@($cmds) -join ',') -ceq 'New-Object')
        semEscopo = ($escopo.Count -eq 0)
        desconhecido = ($o1.Count -eq 1) -and ((@($o1[0].PSObject.Properties.Name) -join ',') -ceq $campos) -and ($o1[0].Sucesso -eq $false) -and ($o1[0].ErroTipo -ceq 'Outro')
        urlInvalida = ($o2.Count -eq 1) -and ((@($o2[0].PSObject.Properties.Name) -join ',') -ceq $campos) -and ($o2[0].Sucesso -eq $false) -and ($o2[0].ErroTipo -ceq 'Outro') -and "$($o2[0].Erro)" }) ('comandos: {0}' -f ($cmds -join ',')) }
Test-Caso -Id 'R20' -Tipo Positivo 'Test-SondasRede (Invoke-BlocoParalelo simulado): o bloco de Get-BlocoSondaRede, prazo t+2, limite do módulo, ordem do plano; tempo esgotado => Timeout; runspace que falha, saída inválida e sonda sem resposta => indeterminado (nunca OK); plano vazio não chama nada' {
    Reset-CenarioR; Use-Original 'Test-SondasRede'
    Set-Mock 'Invoke-BlocoParalelo' { param([scriptblock]$Bloco, [object[]]$Itens = @(), [object[]]$ArgumentosExtras = @(), [int]$TimeoutSeg = 15, [int]$Limite = 8, [switch]$Sequencial)
        Add-Chamada 'Invoke-BlocoParalelo'
        $Script:ArgsBlocoT = [pscustomobject]@{ Bloco = $Bloco; Itens = @($Itens); Extras = @($ArgumentosExtras); TimeoutSeg = $TimeoutSeg; Limite = $Limite }
        $ok = { param($s) [pscustomobject]@{ Sucesso = $true; Detalhe = 'ok'; Enderecos = @('203.0.113.1', ''); DuracaoMs = 5; Erro = $null; ErroTipo = $null } }
        @(for ($k = 0; $k -lt @($Itens).Count; $k++) { $s = @($Itens)[$k]
            switch ($k) {
                0 { [pscustomobject]@{ Item = $s; Saida = @(& $ok $s); Erro = $null } }
                1 { [pscustomobject]@{ Item = $s; Saida = @(); Erro = 'tempo limite de 5 s esgotado' } }
                2 { [pscustomobject]@{ Item = $s; Saida = @(); Erro = 'falha ao criar o runspace' } }
                3 { [pscustomobject]@{ Item = $s; Saida = @((& $ok $s), (& $ok $s)); Erro = $null } }
            } }) }
    $pl = Get-PlanoConectividade -Inventario (Get-InvT 'Ethernet') -Configuracao (Get-DefaultConfig)
    $r = @(Test-SondasRede -Plano $pl); $a = $Script:ArgsBlocoT
    $vazio = @(Test-SondasRede -Plano ([pscustomobject]@{ Sondas = @(); TimeoutSeg = 3 }))
    $i = Get-InterpretacaoConectividade -Inventario (Get-InvT 'Ethernet') -Plano $pl -Resultados $r
    Test-TudoT ([ordered]@{ cinco = ($r.Count -eq 5); ordem = (@(0..4 | Where-Object { -not [object]::ReferenceEquals($r[$_].Sonda, @($pl.Sondas)[$_]) }).Count -eq 0)
        bloco = ($a.Bloco.ToString() -ceq (Get-BlocoSondaRede).ToString()); prazo = ($a.TimeoutSeg -eq 5) -and ((@($a.Extras) -join ',') -eq '3') -and ($a.Limite -eq $Script:LimiteParalelo)
        ok = ($r[0].Sucesso -eq $true) -and ((@($r[0].Enderecos) -join ',') -ceq '203.0.113.1'); timeout = ($r[1].Sucesso -eq $false) -and ($r[1].ErroTipo -ceq 'Timeout')
        runspace = ($r[2].Sucesso -eq $false) -and ($null -eq $r[2].ErroTipo) -and ($r[2].Erro -ceq 'falha ao criar o runspace')
        saidaInvalida = ($r[3].Sucesso -eq $false) -and ($null -eq $r[3].ErroTipo) -and ($r[3].Erro -ceq 'resultado vazio')
        semResposta = ($r[4].Sucesso -eq $false) -and ($null -eq $r[4].ErroTipo) -and ($r[4].Erro -ceq 'sonda não executada')
        nuncaOk = ($i.Codigo -ceq 'REDE_INCONCLUSIVO'); vazio = ($vazio.Count -eq 0) -and ((Get-Chamadas 'Invoke-BlocoParalelo') -eq 1) }) }
Test-Caso -Id 'R21' -Tipo Positivo 'Read-WifiAtual (Invoke-NativeCommand simulado): "netsh.exe wlan show interfaces"; saída => ConvertFrom-SaidaNetshWlan; erro ao iniciar => Falhou' {
    Reset-CenarioR; Use-Original 'Read-WifiAtual'
    $Script:NativoT = [pscustomobject]@{ Codigo = 0; Linhas = $Script:NetshT['pt-BR conectado']; Sucesso = $true; ErroInicializacao = $null }
    Set-Mock 'Invoke-NativeCommand' { param([string]$Arquivo, [string[]]$Argumentos = @()) Add-Chamada ('Nativo:{0} {1}' -f $Arquivo, ($Argumentos -join ' ')); $Script:NativoT }
    $w = Read-WifiAtual
    $Script:NativoT = [pscustomobject]@{ Codigo = -1; Linhas = @(); Sucesso = $false; ErroInicializacao = 'executável não encontrado' }
    $f = Read-WifiAtual
    Test-TudoT ([ordered]@{ comando = ((Get-Chamadas 'Nativo:netsh.exe wlan show interfaces') -eq 2); conectado = ($w.Estado -ceq 'Conectado') -and ($w.Ssid -ceq $Script:SsidT) -and ($w.SinalPct -eq 78)
        falhou = ($f.Estado -ceq 'Falhou') -and ($f.Erro -ceq 'executável não encontrado') }) }
Test-Caso -Id 'R22' -Tipo Contrato 'Read-InventarioRede (efeito de LEITURA, sem execução real aqui), pelo AST: fonte GetAllNetworkInterfaces; a falha da enumeração devolve Consultado=$false; nenhum envio de pacote nem comando que altere; os campos são os das fixturas desta suíte' {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Read-InventarioRede' }, $true)
    $txt = $f.Body.Extent.Text
    $cmds = @($f.FindAll({ param($x) $x -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Select-Object -Unique)
    $tryEnum = @($f.FindAll({ param($x) $x -is [System.Management.Automation.Language.TryStatementAst] -and $x.Body.Extent.Text.Contains('GetAllNetworkInterfaces') }, $true)) | Select-Object -First 1
    $catchTxt = if ($tryEnum) { @($tryEnum.CatchClauses)[0].Body.Extent.Text } else { '' }
    $hash = @($f.FindAll({ param($x) $x -is [System.Management.Automation.Language.AssignmentStatementAst] -and $x.Left.Extent.Text -eq '$o' }, $true)) | Select-Object -First 1
    $chaves = @(if ($hash) { $hash.Right.Find({ param($x) $x -is [System.Management.Automation.Language.HashtableAst] }, $true).KeyValuePairs | ForEach-Object { $_.Item1.Extent.Text } })
    $fixt = @((New-IfBrutaT 'x').PSObject.Properties.Name)
    Test-TudoT ([ordered]@{ fonte = $txt.Contains('[System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()')
        falha = $catchTxt.Contains('Consultado = $false') -and $catchTxt.Contains('Erro = $_.Exception.Message')
        soLeitura = ((@($cmds | Sort-Object) -join ',') -ceq 'ForEach-Object,New-Object,Where-Object') -and ($txt -notmatch '(?i)\.Send\(|Ping|TcpClient|WebRequest|Dns\]::')
        camposIguais = ((@($chaves) -join ',') -ceq (@($fixt) -join ',')); guardada = ($Script:FuncoesComEfeito -contains 'Read-InventarioRede') }) ('comandos: {0} | campos: {1}' -f ($cmds -join ','), ($chaves -join ',')) }
Test-Caso -Id 'R23' -Tipo Contrato 'Guardas do Harness: Read-InventarioRede, Read-WifiAtual, Test-SondasRede, Get-DnsClientCache e Clear-DnsClientCache SEM dublê são violação da sandbox (nada real é chamado)' -EsperaViolacao {
    Reset-CenarioR
    $antes = $Script:H.Violacoes.Count; $lancou = 0
    foreach ($n in 'Read-InventarioRede', 'Read-WifiAtual', 'Test-SondasRede', 'Get-DnsClientCache', 'Clear-DnsClientCache') { try { $null = & $n } catch { $lancou++ } }
    $novas = @($Script:H.Violacoes | Select-Object -Skip $antes | ForEach-Object { $_.Nome })
    ($lancou -eq 5) -and ((@($novas) -join ',') -ceq 'Read-InventarioRede,Read-WifiAtual,Test-SondasRede,Get-DnsClientCache,Clear-DnsClientCache') }

# =============================================================================
#  R — ORQUESTRAÇÃO COM DUBLÊS
# =============================================================================
Test-Caso -Id 'R24' -Tipo Positivo 'Invoke-TesteConectividade REDE_OK: os destinos na tela ANTES das sondas, uma linha de log por sonda, CONCLUÍDO com o código e o título; evidências, motivo e AVISO/ERRO sem MAC, nome de placa nem IP; nenhuma pergunta' {
    Reset-CenarioR; $Script:Silencioso = $false; Set-RedeSimuladaT -Inventario 'Ethernet'
    $i = Invoke-TesteConectividade
    $d = Get-StatusT 'Rede (conectividade)'
    $vaz = @(Get-VazamentosT -Textos (@(Get-TextosStatusT 'Rede (conectividade)') + @(Get-LogT '^\[(AVISO|ERRO)\]')))
    $tela = Get-TextoTelaT $Script:LinhasR; $ch = @($Script:Chamadas)
    $iTela = [Array]::IndexOf($ch, 'Tela'); $iSonda = -1; for ($k = 0; $k -lt $ch.Count; $k++) { if ("$($ch[$k])" -like 'Test-SondasRede:*') { $iSonda = $k; break } }
    Test-TudoT ([ordered]@{ codigo = ($i.Codigo -ceq 'REDE_OK'); status = ($d.Status -ceq 'CONCLUÍDO') -and ($d.Resultado -ceq 'REDE_OK') -and ($d.Realizado -eq $true) -and ($d.Motivo -ceq 'Conectividade OK')
        destinosAntes = ($iTela -ge 0) -and ($iSonda -gt $iTela) -and ($Script:TelasR -eq 2) -and $tela.Contains('Destinos (somente leitura') -and $tela.Contains('dns.msftncsi.com')
        logPorSonda = (@(Get-LogT '^\[INFO\] Sonda ').Count -eq 5) -and (@(Get-LogT '^\[OK\] Conectividade: REDE_OK').Count -eq 1)
        semVazamento = ($vaz.Count -eq 0); semPergunta = ((Get-Chamadas 'Read-Host:*') -eq 0); umaRodada = ((Get-Chamadas 'Test-SondasRede:*') -eq 1)
        telaMostraGateway = $tela.Contains('192.168.0.1') }) ($vaz -join ' | ') }
Test-Caso -Id 'R25' -Tipo Positivo 'Falha da coleta = FALHOU (nunca "sem problemas"): inventário que falha => FALHOU sem nenhuma sonda; sondas que lançam => FALHOU' {
    Reset-CenarioR; Set-RedeSimuladaT
    Set-Mock 'Read-InventarioRede' { [pscustomobject]@{ Consultado = $false; Erro = 'falha simulada'; Interfaces = @() } }
    $a = Invoke-TesteConectividade; $da = Get-StatusT 'Rede (conectividade)'; $sem = (Get-Chamadas 'Test-SondasRede:*') -eq 0; $erroA = @(Get-LogT '^\[ERRO\] Teste de conectividade: a leitura').Count
    Reset-CenarioR; Set-RedeSimuladaT
    Set-Mock 'Test-SondasRede' { param($Plano) throw 'runspace indisponível (simulado)' }
    $b = Invoke-TesteConectividade; $db = Get-StatusT 'Rede (conectividade)'
    Test-TudoT ([ordered]@{ inventario = ($null -eq $a) -and ($da.Status -ceq 'FALHOU') -and ($da.Realizado -eq $false) -and $sem -and ($erroA -eq 1)
        sondas = ($null -eq $b) -and ($db.Status -ceq 'FALHOU') -and ($db.Motivo -ceq 'as sondas de rede não puderam ser executadas') -and (@(Get-LogT '^\[ERRO\] Teste de conectividade: as sondas').Count -eq 1) }) }
Test-Caso -Id 'R26' -Tipo Positivo 'Alvos inválidos do config.json: um AVISO por entrada (ignorada), o teste segue com os válidos e a evidência conta os ignorados' {
    Reset-CenarioR; Set-RedeSimuladaT; $Script:Config['AlvosConectividade'] = @('valido.example.com:443', 'semporta', 'x:0')
    $i = Invoke-TesteConectividade
    $av = @(Get-LogT "^\[AVISO\] AlvosConectividade: entrada inválida ignorada: '(semporta|x:0)'")
    Test-TudoT ([ordered]@{ avisos = ($av.Count -eq 2); segue = ($i.Codigo -ceq 'REDE_OK') -and ((Get-Chamadas 'Test-SondasRede:Gateway,DnsNcsi,HttpNcsi,Tcp') -eq 1)
        evidencia = (@($i.Evidencias) -contains 'alvos inválidos ignorados: 2') }) }
Test-Caso -Id 'R27' -Tipo Positivo 'Oferta da limpeza: REDE_DNS_FALHOU com operador e administrador => pergunta S/N; "S" registra a solicitação, chama Clear-CacheDns -Confirmado (UMA pergunta), refaz SÓ a sonda DNS e registra o novo código; "N" e EOF não limpam' {
    Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false
    Set-RedeSimuladaT -Sondas @{ DnsNcsi = 'falhou' } -Depois @{}; Set-CacheDnsSimuladoT -Antes 12 -Depois 2
    Add-RespostasR @('S')
    $i = Invoke-TesteConectividade
    $sim = [pscustomobject]@{ Codigo = $i.Codigo; Perguntas = (Get-Chamadas 'Read-Host:*'); Rodadas = @($Script:Chamadas | Where-Object { $_ -like 'Test-SondasRede:*' }); Limpou = (Get-Chamadas 'Clear-DnsClientCache')
                              Status = (Get-StatusT 'Rede (conectividade)').Resultado; Dns = (Get-StatusT 'Rede (cache DNS)').Status; Pedido = [bool]($Script:Estado.ModulosSolicitados -and $Script:Estado.ModulosSolicitados.Contains('Rede (cache DNS)'))
                              Log = @(Get-LogT '^\[OK\] Depois da limpeza do cache de DNS: Conectividade: REDE_OK').Count }
    $nao = foreach ($resp in @('N', $null)) {
        Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false; Set-RedeSimuladaT -Sondas @{ DnsNcsi = 'falhou' } -Depois @{}; Set-CacheDnsSimuladoT
        Add-RespostasR @(, $resp); $x = Invoke-TesteConectividade
        [pscustomobject]@{ Codigo = $x.Codigo; Limpou = (Get-Chamadas 'Clear-DnsClientCache'); Rodadas = (Get-Chamadas 'Test-SondasRede:*'); Perguntas = (Get-Chamadas 'Read-Host:*'); Status = (Get-StatusT 'Rede (conectividade)').Resultado
                           SemStatusDns = ($null -eq (Get-StatusT 'Rede (cache DNS)')) } }
    Test-TudoT ([ordered]@{ sim = ($sim.Codigo -ceq 'REDE_OK') -and ($sim.Perguntas -eq 1) -and ($sim.Limpou -eq 1) -and ($sim.Status -ceq 'REDE_OK') -and ($sim.Dns -ceq 'CONCLUÍDO') -and $sim.Pedido -and ($sim.Log -eq 1)
        soDns = (@($sim.Rodadas).Count -eq 2) -and (@($sim.Rodadas)[1] -ceq 'Test-SondasRede:DnsNcsi')
        naoEEof = (@($nao | Where-Object { $_.Codigo -cne 'REDE_DNS_FALHOU' -or $_.Limpou -ne 0 -or $_.Rodadas -ne 1 -or $_.Perguntas -ne 1 -or $_.Status -cne 'REDE_DNS_FALHOU' -or -not $_.SemStatusDns }).Count -eq 0) }) }
Test-Caso -Id 'R28' -Tipo Positivo 'Sem pergunta: sem operador (NaoPausar ou Silencioso), modo Auditoria, sem administrador fora da Simulação ou outro código (DNS divergente) => nada é perguntado nem limpo (só a orientação no log); Simulação, com ou sem administrador, pergunta e vira SIMULADO, sem refazer a sonda' {
    $ruins = New-Object System.Collections.ArrayList
    foreach ($c in @('naoPausar', 'silencioso', 'auditoria', 'semAdm', 'divergente')) {
        Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false
        Set-RedeSimuladaT -Sondas $(if ($c -eq 'divergente') { @{ DnsNcsi = 'dif' } } else { @{ DnsNcsi = 'falhou' } }); Set-CacheDnsSimuladoT
        switch ($c) { 'naoPausar' { $Script:NaoPausar = $true } 'silencioso' { $Script:Silencioso = $true } 'auditoria' { $Script:Estado.ModoEfetivo = 'Auditoria' } 'semAdm' { $Script:Ambiente.Administrador = $false } }
        Add-RespostasR @('S'); $null = Invoke-TesteConectividade
        if ((Get-Chamadas 'Read-Host:*') -ne 0 -or (Get-Chamadas 'Clear-DnsClientCache') -ne 0 -or $null -ne (Get-StatusT 'Rede (cache DNS)')) { [void]$ruins.Add($c) }
        if ($c -ne 'divergente' -and @(Get-LogT '^\[INFO\] Limpar o cache de DNS pode resolver').Count -ne 1) { [void]$ruins.Add("$c sem orientação") } }
    $simul = foreach ($adm in $true, $false) {
        Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false; $Script:Estado.Simulacao = $true; $Script:Ambiente.Administrador = $adm
        Set-RedeSimuladaT -Sondas @{ DnsNcsi = 'falhou' }; Set-CacheDnsSimuladoT
        Add-RespostasR @('S'); $s = Invoke-TesteConectividade
        ($s.Codigo -ceq 'REDE_DNS_FALHOU') -and ((Get-Chamadas 'Read-Host:*') -eq 1) -and ((Get-StatusT 'Rede (cache DNS)').Status -ceq 'SIMULADO') -and ((Get-Chamadas 'Clear-DnsClientCache') -eq 0) -and ((Get-Chamadas 'Test-SondasRede:*') -eq 1) }
    Test-TudoT ([ordered]@{ semPergunta = ($ruins.Count -eq 0); simulacao = (@($simul | Where-Object { -not $_ }).Count -eq 0) }) ($ruins -join ',') }
Test-Caso -Id 'R29' -Tipo Positivo 'Show-ConfiguracaoRede: MAC e SSID na TELA e no log local (INFO); CONCLUÍDO com a situação e evidências sem eles; netsh só com placa Wi-Fi; APIPA => REDE_APIPA; Wi-Fi que falha => PARCIAL (AVISO genérico); leitura que falha => FALHOU' {
    Reset-CenarioR; $Script:Silencioso = $false; Set-RedeSimuladaT -Inventario 'Wifi'
    Set-Mock 'Read-WifiAtual' { Add-Chamada 'Read-WifiAtual'; ConvertFrom-SaidaNetshWlan -Linhas $Script:NetshT['pt-BR conectado'] -Codigo 0 }
    $inv = Show-ConfiguracaoRede; $tela = Get-TextoTelaT $Script:LinhasR; $d = Get-StatusT 'Rede (inventário)'
    $vaz = @(Get-VazamentosT -Textos (@(Get-TextosStatusT 'Rede (inventário)') + @(Get-LogT '^\[(AVISO|ERRO)\]')))
    $logLocal = (@(Get-LogT ('^\[INFO\] Rede: .*' + [regex]::Escape($Script:MacT))).Count -ge 1) -and (@(Get-LogT ('^\[INFO\] Rede: Wi-Fi Conectado .*' + [regex]::Escape($Script:SsidT))).Count -eq 1)
    $wifiChamado = Get-Chamadas 'Read-WifiAtual'
    Reset-CenarioR; $Script:Silencioso = $false; Set-RedeSimuladaT -Inventario 'Apipa'; Set-Mock 'Read-WifiAtual' { Add-Chamada 'Read-WifiAtual'; $null }
    $null = Show-ConfiguracaoRede; $dA = Get-StatusT 'Rede (inventário)'; $telaA = Get-TextoTelaT $Script:LinhasR; $wifiA = Get-Chamadas 'Read-WifiAtual'
    Reset-CenarioR; Set-RedeSimuladaT -Inventario 'Wifi'; Set-Mock 'Read-WifiAtual' { ConvertFrom-SaidaNetshWlan -Linhas @('O serviço WLAN AutoConfig não está em execução.') -Codigo 1 }
    $null = Show-ConfiguracaoRede; $dW = Get-StatusT 'Rede (inventário)'; $avW = @(Get-LogT '^\[AVISO\] Configuração de rede: a consulta do Wi-Fi falhou')
    Reset-CenarioR; Set-RedeSimuladaT; Set-Mock 'Read-InventarioRede' { [pscustomobject]@{ Consultado = $false; Erro = 'falha simulada'; Interfaces = @() } }; Set-Mock 'Read-WifiAtual' { Add-Chamada 'Read-WifiAtual' }
    $f = Show-ConfiguracaoRede; $dF = Get-StatusT 'Rede (inventário)'
    Test-TudoT ([ordered]@{ tela = $tela.Contains($Script:SsidT) -and $tela.Contains($Script:MacT) -and $tela.Contains('sinal 78%'); logLocal = $logLocal; inventario = ($inv.Resumo.Situacao -ceq 'REDE_LOCAL_OK')
        status = ($d.Status -ceq 'CONCLUÍDO') -and ($d.Resultado -ceq 'REDE_LOCAL_OK') -and (@($d.Evidencias) -contains 'wi-fi: Conectado (sinal 78%)'); semVazamento = ($vaz.Count -eq 0); netsh = ($wifiChamado -eq 1)
        apipa = ($dA.Resultado -ceq 'REDE_APIPA') -and ($wifiA -eq 0) -and $telaA.Contains('nenhuma placa Wi-Fi ativa') -and $telaA.Contains('APIPA')
        wifiFalhou = ($dW.Status -ceq 'PARCIAL') -and ($dW.Resultado -ceq 'REDE_LOCAL_OK') -and ($dW.Motivo -ceq 'a consulta do Wi-Fi falhou') -and ($avW.Count -eq 1) -and (@($dW.Evidencias) -contains 'wi-fi: Falhou')
        falhou = ($null -eq $f) -and ($dF.Status -ceq 'FALHOU') -and ((Get-Chamadas 'Read-WifiAtual') -eq 0) }) ($vaz -join ' | ') }

# =============================================================================
#  R — Clear-CacheDns
# =============================================================================
Test-Caso -Id 'R30' -Tipo Contrato 'Clear-CacheDns, modos NA ORDEM pedida: Auditoria => NÃO APLICÁVEL; Simulação (com ou sem administrador) => SIMULADO com "[SIMULAÇÃO] Seria executado"; sem operador (NaoPausar ou Silencioso, também sem administrador) => BLOQUEADO "exige operador presente"; sem administrador => BLOQUEADO — nada lido, perguntado nem limpo' {
    $ruins = New-Object System.Collections.ArrayList
    foreach ($c in @(@('auditoria', 'NÃO APLICÁVEL', 'auditoria'), @('auditoriaSemAdm', 'NÃO APLICÁVEL', 'auditoria'), @('auditoriaSimulacao', 'NÃO APLICÁVEL', 'auditoria'),
                     @('simulacao', 'SIMULADO', ''), @('simulacaoSemAdm', 'SIMULADO', ''), @('naoPausar', 'BLOQUEADO', 'exige operador presente'),
                     @('silencioso', 'BLOQUEADO', 'exige operador presente'), @('naoPausarSemAdm', 'BLOQUEADO', 'exige operador presente'), @('semAdm', 'BLOQUEADO', 'exige administrador'))) {
        Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false; Set-CacheDnsSimuladoT; Add-RespostasR @('S')
        if ($c[0] -like 'auditoria*') { $Script:Estado.ModoEfetivo = 'Auditoria' }
        if ($c[0] -like '*SemAdm' -or $c[0] -eq 'semAdm') { $Script:Ambiente.Administrador = $false }
        if ($c[0] -like '*imulacao*') { $Script:Estado.Simulacao = $true }
        if ($c[0] -like 'naoPausar*') { $Script:NaoPausar = $true }; if ($c[0] -eq 'silencioso') { $Script:Silencioso = $true }
        $r = Clear-CacheDns; $d = Get-StatusT 'Rede (cache DNS)'
        if ($r.Status -cne $c[1] -or $d.Status -cne $c[1] -or $d.Motivo -cne $c[2] -or $d.Realizado -or (Get-Chamadas 'Read-Host:*') -or (Get-Chamadas 'Get-DnsClientCache') -or (Get-Chamadas 'Clear-DnsClientCache')) { [void]$ruins.Add(('{0}: {1} "{2}"' -f $c[0], $d.Status, $d.Motivo)) }
        if ($c[0] -like 'simulacao*' -and @(Get-LogT '^\[SIM\] \[SIMULAÇÃO\] Seria executado: Clear-DnsClientCache').Count -ne 1) { [void]$ruins.Add("$($c[0]) sem log") } }
    Test-TudoT ([ordered]@{ modos = ($ruins.Count -eq 0) }) ($ruins -join ' | ') }
Test-Caso -Id 'R31' -Tipo Contrato 'Clear-CacheDns, confirmação S/N: "S", "s" e " S " limpam; "N", vazio, "sim", "SS" e EOF => IGNORADO "cancelado pelo operador" sem ler nem limpar; -Confirmado não pergunta' {
    $ruins = New-Object System.Collections.ArrayList
    foreach ($c in @(@('S', 'CONCLUÍDO'), @('s', 'CONCLUÍDO'), @(' S ', 'CONCLUÍDO'), @('N', 'IGNORADO'), @('', 'IGNORADO'), @('sim', 'IGNORADO'), @('SS', 'IGNORADO'), @($null, 'IGNORADO'))) {
        Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false; Set-CacheDnsSimuladoT; Add-RespostasR @(, $c[0])
        $r = Clear-CacheDns; $d = Get-StatusT 'Rede (cache DNS)'; $limpou = Get-Chamadas 'Clear-DnsClientCache'
        $ok = ($r.Status -ceq $c[1]) -and ((Get-Chamadas 'Read-Host:*') -eq 1) -and $(if ($c[1] -eq 'IGNORADO') { ($limpou -eq 0) -and ($d.Motivo -ceq 'cancelado pelo operador') -and ((Get-Chamadas 'Get-DnsClientCache') -eq 0) } else { $limpou -eq 1 })
        if (-not $ok) { [void]$ruins.Add(('"{0}": {1}' -f $c[0], $r.Status)) } }
    Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false; Set-CacheDnsSimuladoT
    $k = Clear-CacheDns -Confirmado
    Test-TudoT ([ordered]@{ respostas = ($ruins.Count -eq 0); confirmado = ($k.Status -ceq 'CONCLUÍDO') -and ((Get-Chamadas 'Read-Host:*') -eq 0) -and ((Get-Chamadas 'Clear-DnsClientCache') -eq 1) }) ($ruins -join ' | ') }
Test-Caso -Id 'R32' -Tipo Positivo 'Clear-CacheDns, sucesso: contagem antes (12) e depois (3) relida, CONCLUÍDO com Realizado, evidências só com contagens e o método, log OK; releitura que falha ou depois > antes => CONCLUÍDO sem confirmar (Realizado $false, AVISO)' {
    Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false; Set-CacheDnsSimuladoT -Antes 12 -Depois 3
    $r = Clear-CacheDns -Confirmado; $d = Get-StatusT 'Rede (cache DNS)'
    $evOk = ((@($d.Evidencias) -join '|') -ceq 'método: Clear-DnsClientCache|entradas antes: 12|entradas depois: 3') -and -not ((@($d.Evidencias) -join '|').Contains('nome1'))
    $logOk = @(Get-LogT '^\[OK\] Cache de DNS esvaziado \(Clear-DnsClientCache\): entradas antes 12, depois 3\.').Count -eq 1
    Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false; Set-CacheDnsSimuladoT -FalhaReler
    $s = Clear-CacheDns -Confirmado; $ds = Get-StatusT 'Rede (cache DNS)'
    Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false; Set-CacheDnsSimuladoT -Antes 2 -Depois 9
    $m = Clear-CacheDns -Confirmado
    Test-TudoT ([ordered]@{ sucesso = ($r.Status -ceq 'CONCLUÍDO') -and $r.Realizado -and ($r.EntradasAntes -eq 12) -and ($r.EntradasDepois -eq 3) -and ($d.Status -ceq 'CONCLUÍDO') -and ($d.Realizado -eq $true) -and ($d.Tentado -eq $true)
        evidencias = $evOk; log = $logOk
        semConfirmar = ($s.Status -ceq 'CONCLUÍDO') -and -not $s.Realizado -and ($ds.Realizado -eq $false) -and ($ds.Motivo -ceq 'cache de DNS esvaziado; a releitura não confirmou') -and (@(Get-LogT '^\[AVISO\] Cache de DNS esvaziado').Count -eq 1)
        maisDepois = ($m.Status -ceq 'CONCLUÍDO') -and -not $m.Realizado }) }
Test-Caso -Id 'R33' -Tipo Positivo 'Clear-CacheDns, falha: o cmdlet lança => FALHOU (Realizado $false, Tentado), ERRO no log com a descrição, sem releitura' {
    Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false; Set-CacheDnsSimuladoT -FalhaLimpar
    $r = Clear-CacheDns -Confirmado; $d = Get-StatusT 'Rede (cache DNS)'
    Test-TudoT ([ordered]@{ falhou = ($r.Status -ceq 'FALHOU') -and -not $r.Realizado -and ($d.Status -ceq 'FALHOU') -and ($d.Realizado -eq $false) -and ($d.Tentado -eq $true)
        motivo = ($d.Motivo -ceq 'limpeza do cache falhou: permissão negada'); log = (@(Get-LogT '^\[ERRO\] A limpeza do cache de DNS falhou \(Clear-DnsClientCache\): permissão negada').Count -eq 1)
        semReleitura = ((Get-Chamadas 'Get-DnsClientCache') -eq 1) }) }
Test-Caso -Id 'R34' -Tipo Positivo 'Clear-CacheDns sem o cmdlet (Test-ComandoDisponivel): "ipconfig /flushdns" por Invoke-NativeCommand — retorno 0 => CONCLUÍDO (contagem "não lidas"); retorno 1 => FALHOU; o cache não é lido' {
    $res = foreach ($cod in 0, 1) {
        Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false; Set-CacheDnsSimuladoT -TemCmdlet $false; $Script:CodNatT = $cod
        Set-Mock 'Invoke-NativeCommand' { param([string]$Arquivo, [string[]]$Argumentos = @()) Add-Chamada ('Nativo:{0} {1}' -f $Arquivo, ($Argumentos -join ' '))
            [pscustomobject]@{ Codigo = $Script:CodNatT; Linhas = @(); Saida = ''; Sucesso = ($Script:CodNatT -eq 0); ErroInicializacao = $null } }
        $r = Clear-CacheDns -Confirmado; $d = Get-StatusT 'Rede (cache DNS)'
        [pscustomobject]@{ Status = $r.Status; Metodo = $r.Metodo; Realizado = $r.Realizado; StatusMod = $d.Status; Codigo = $d.CodigoNativo; Motivo = $d.Motivo; Ev = (@($d.Evidencias) -join '|')
                           Nativo = (Get-Chamadas 'Nativo:ipconfig.exe /flushdns'); Leu = (Get-Chamadas 'Get-DnsClientCache'); Limpou = (Get-Chamadas 'Clear-DnsClientCache'); Perguntou = (Get-Chamadas 'TemComando:Clear-DnsClientCache') } }
    $a = @($res)[0]; $b = @($res)[1]
    Test-TudoT ([ordered]@{ ok = ($a.Status -ceq 'CONCLUÍDO') -and ($a.Metodo -ceq 'ipconfig /flushdns') -and $a.Realizado -and ($a.Codigo -eq 0) -and ($a.Ev -ceq 'método: ipconfig /flushdns|entradas antes: não lidas|entradas depois: não lidas')
        falhou = ($b.Status -ceq 'FALHOU') -and ($b.StatusMod -ceq 'FALHOU') -and ($b.Codigo -eq 1) -and ($b.Motivo -ceq 'limpeza do cache falhou: ipconfig retornou 1')
        soNativo = (@($res | Where-Object { $_.Nativo -ne 1 -or $_.Leu -ne 0 -or $_.Limpou -ne 0 -or $_.Perguntou -ne 1 }).Count -eq 0) }) }

# =============================================================================
#  R — RENDERIZADORES (largura, conteúdo, pureza)
# =============================================================================
function Get-InterpretacoesTelaT { @(foreach ($c in $Script:TabelaInterpT) { Get-InterpT -Inv $c[2] -Sondas $c[3] -Cfg $c[4] }) }
Test-Caso -Id 'R35' -Tipo Contrato 'Submenu (Add-LinhasMenuRede): toda linha com largura de exibição <= L-1 de 20 a 160 colunas, com e sem administrador, Auditoria, Simulação, externos desligados e mensagem' {
    $ruins = New-Object System.Collections.ArrayList
    $vars = @(@{ Administrador = $true }, @{ Administrador = $false }, @{ Administrador = $true; Modo = 'Auditoria' }, @{ Administrador = $true; Simulacao = $true; TestarExternos = $false },
              @{ Administrador = $false; Mensagem = "Opção inválida: 'abcdefghijkl...'. Digite 0 a 3." })
    for ($L = 20; $L -le 160; $L++) { $k = 0; foreach ($v in $vars) { $k++
        $d = New-Object System.Collections.ArrayList; Add-LinhasMenuRede -Destino $d -Largura $L @v
        if (@(Get-LargasT $d $L).Count) { [void]$ruins.Add("L=$L v$k") } } }
    Test-TudoT ([ordered]@{ largura = ($ruins.Count -eq 0) }) (($ruins | Select-Object -First 5) -join ' | ') }
Test-Caso -Id 'R36' -Tipo Contrato 'Configuração e resultado: toda linha <= L-1 de 20 a 160 colunas — inventários (longo, VPN, APIPA, falha) com os estados do Wi-Fi, o plano (com alvos inválidos) e a interpretação de cada um dos 12 códigos' {
    $ruins = New-Object System.Collections.ArrayList
    $w = @((ConvertFrom-SaidaNetshWlan -Linhas $Script:NetshT['pt-BR conectado'] -Codigo 0), (ConvertFrom-SaidaNetshWlan -Linhas $Script:NetshT['en-US permissão'] -Codigo 1),
           (ConvertFrom-SaidaNetshWlan -Linhas @('falha muito longa do serviço de WLAN que não estava em execução neste computador') -Codigo 1), (ConvertFrom-SaidaNetshWlan -Linhas $Script:NetshT['es-ES desconectado'] -Codigo 0))
    $invs = @((Get-InvT 'Longa'), (Get-InvT 'Vpn'), (Get-InvT 'Apipa'), (ConvertTo-InventarioRede -Bruto ([pscustomobject]@{ Consultado = $false; Erro = 'falha simulada da leitura das interfaces'; Interfaces = @() })))
    $c = Get-DefaultConfig; $c['AlvosConectividade'] = @('servidor-de-arquivos-muito-longo.exemplo.empresa.local:445', 'invalido sem porta', 'outro:0')
    $pl = Get-PlanoConectividade -Inventario (Get-InvT 'Longa') -Configuracao $c
    $ints = Get-InterpretacoesTelaT
    for ($L = 20; $L -le 160; $L++) {
        for ($k = 0; $k -lt $invs.Count; $k++) { $d = New-Object System.Collections.ArrayList; Add-LinhasConfiguracaoRede -Destino $d -Inventario $invs[$k] -Wifi $w[$k] -Largura $L; if (@(Get-LargasT $d $L).Count) { [void]$ruins.Add("config L=$L i$k") } }
        $d = New-Object System.Collections.ArrayList; Add-LinhasResultadoConectividade -Destino $d -Plano $pl -Largura $L; if (@(Get-LargasT $d $L).Count) { [void]$ruins.Add("plano L=$L") }
        foreach ($i in $ints) { $d = New-Object System.Collections.ArrayList; Add-LinhasResultadoConectividade -Destino $d -Plano $pl -Interpretacao $i -Largura $L; if (@(Get-LargasT $d $L).Count) { [void]$ruins.Add("$($i.Codigo) L=$L") } } }
    Test-TudoT ([ordered]@{ largura = ($ruins.Count -eq 0) }) (($ruins | Select-Object -First 5) -join ' | ') }
Test-Caso -Id 'R37' -Tipo Positivo 'Conteúdo a 100 colunas: submenu com [ 1] [ 2] [ 3] e [ 0] separado; nota do item 3 na ordem das regras ([BLOQUEADO] Auditoria, [SIMULADO], [ADM], [HABILITADA]); dica ncpa.cpl em texto; configuração com SSID e MAC; resultado com o código à direita e um marcador por sonda' {
    $nota = { param([hashtable]$V) $d = New-Object System.Collections.ArrayList; Add-LinhasMenuRede -Destino $d -Largura 100 @V; Get-TextoTelaT $d }
    $m = New-Object System.Collections.ArrayList; Add-LinhasMenuRede -Destino $m -Administrador $false -Largura 100 -Mensagem 'teste de mensagem'
    $nums = @(Find-SegmentoTela -Linhas $m -Padrao '^\[ ?\d\]$' | ForEach-Object { $_.T.Trim() })
    $tm = Get-TextoTelaT $m; $vazia = @(Get-LinhasTextoT $m); $i0 = -1; for ($k = 0; $k -lt $vazia.Count; $k++) { if ($vazia[$k].Contains('[ 0] Voltar')) { $i0 = $k; break } }
    $cfg = New-Object System.Collections.ArrayList; Add-LinhasConfiguracaoRede -Destino $cfg -Inventario (Get-InvT 'Wifi') -Wifi (ConvertFrom-SaidaNetshWlan -Linhas $Script:NetshT['pt-BR conectado'] -Codigo 0) -Largura 100
    $tc = Get-TextoTelaT $cfg
    $i = Get-InterpT -Sondas @{ DnsNcsi = 'falhou'; Gateway = 'esgotado' }
    $res = New-Object System.Collections.ArrayList; Add-LinhasResultadoConectividade -Destino $res -Plano $null -Interpretacao $i -Largura 100
    $cod = @(Find-SegmentoTela -Linhas $res -Texto 'REDE_DNS_FALHOU')
    Test-TudoT ([ordered]@{ numeros = ((@($nums) -join ',') -ceq '[ 1],[ 2],[ 3],[ 0]'); zeroSeparado = ($i0 -gt 0) -and ($vazia[$i0 - 1].Trim() -eq '')
        notas = (& $nota @{ Administrador = $false; Modo = 'Auditoria'; Simulacao = $true }).Contains('[BLOQUEADO] o modo Auditoria não altera nada') -and
                (& $nota @{ Administrador = $false; Simulacao = $true }).Contains('[SIMULADO] só registra o que faria') -and $tm.Contains('[ADM] exige administrador') -and
                (& $nota @{ Administrador = $true }).Contains('[HABILITADA] esvazia o cache de DNS')
        dica = $tm.Contains('Win+R, ncpa.cpl') -and $tm.Contains('Nada é aberto'); mensagem = $tm.Contains('teste de mensagem')
        config = $tc.Contains('"' + $Script:SsidT + '"') -and $tc.Contains('MAC ' + $Script:MacT) -and $tc.Contains('(Wi-Fi, principal)') -and $tc.Contains('desconectada') -and $tc.Contains('IPv6 2804:14c:65:1::20, 3fff:1::9')
        codigo = ($cod.Count -eq 1) -and ($cod[0].Linha -eq 0) -and ($cod[0].C -ceq 'Red')
        marcadores = (@(Find-SegmentoTela -Linhas $res -Padrao '^\[(OK|AVISO|FALHA|SEM DADO|INFO)\]\s*$').Count -eq 6) -and (Get-TextoTelaT $res).Contains('informativo') }) }
Test-Caso -Id 'R38' -Tipo Contrato 'Pureza: as 7 funções puras de decisão e tela passam no detector do Harness (Get-ImpurezasFuncao) com a lista de pureza da tela — sem Windows, $Host, estado global nem .NET fora da lista revisada' {
    $ast = Get-AstCodigo -Caminho $ScriptPath
    $perm = @($Script:FuncoesPurasTela) + @($Script:PurasRede) + @('ForEach-Object', 'Where-Object', 'Select-Object', 'Sort-Object', 'Measure-Object', 'New-Object', 'Format-Bytes')
    $ruins = New-Object System.Collections.ArrayList
    foreach ($n in $Script:PurasRede) {
        $f = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)
        if (-not $f) { [void]$ruins.Add("$n ausente"); continue }
        foreach ($p in @(Get-ImpurezasFuncao -Funcao $f -Permitidos $perm)) { [void]$ruins.Add("${n}: $p") } }
    Test-TudoT ([ordered]@{ puras = ($ruins.Count -eq 0) }) (($ruins | Select-Object -First 5) -join ' | ') }

# =============================================================================
#  R — SUBMENU (Show-MenuRede)
# =============================================================================
function Invoke-MenuRedeT { param([object[]]$Respostas, [bool]$Admin = $true)
    Reset-CenarioR; $Script:Silencioso = $false; $Script:Ambiente.Administrador = $Admin
    Set-Mock 'Show-ConfiguracaoRede' { Add-Chamada 'Acao:inventario' }
    Set-Mock 'Invoke-TesteConectividade' { Add-Chamada 'Acao:conectividade' }
    Set-Mock 'Clear-CacheDns' { param([switch]$Confirmado) Add-Chamada 'Acao:dns' }
    Add-RespostasR $Respostas
    $null = & { Show-MenuRede } 6> $null
    [pscustomobject]@{ Telas = $Script:TelasR; Inv = (Get-Chamadas 'Acao:inventario'); Con = (Get-Chamadas 'Acao:conectividade'); Dns = (Get-Chamadas 'Acao:dns'); Leituras = (Get-Chamadas 'Read-Host:*')
                       Pedidos = @(if ($Script:Estado.ModulosSolicitados) { @($Script:Estado.ModulosSolicitados.Keys) }); Tela = (Get-TextoTelaT $Script:LinhasR) } }
Test-Caso -Id 'R39' -Tipo Positivo 'Submenu: 1, 2 e 3 despacham (registrando a solicitação de cada módulo) e voltam ao submenu; 0 sai' {
    $r = Invoke-MenuRedeT -Respostas @('1', '2', '3', '0')
    Test-TudoT ([ordered]@{ despachos = ($r.Inv -eq 1) -and ($r.Con -eq 1) -and ($r.Dns -eq 1); voltas = ($r.Telas -eq 4) -and ($r.Leituras -eq 4)
        solicitacoes = ((@($r.Pedidos) -join ',') -ceq 'Rede (inventário),Rede (conectividade),Rede (cache DNS)') }) }
Test-Caso -Id 'R40' -Tipo Positivo 'Submenu: "0", ENTER vazio e o fim da entrada (EOF) saem na hora, sem executar nada' {
    $ruins = New-Object System.Collections.ArrayList
    foreach ($resp in @('0', '', $null)) { $r = Invoke-MenuRedeT -Respostas @(, $resp)
        if ($r.Telas -ne 1 -or $r.Leituras -ne 1 -or ($r.Inv + $r.Con + $r.Dns) -ne 0 -or @($r.Pedidos).Count) { [void]$ruins.Add(('"{0}"' -f $resp)) } }
    Test-TudoT ([ordered]@{ saem = ($ruins.Count -eq 0) }) ($ruins -join ',') }
Test-Caso -Id 'R41' -Tipo Positivo 'Submenu: opção inválida => "Opção inválida ... Digite 0 a 3." na próxima tela (texto longo cortado em 12 + "..."), nada executado; abre SEM administrador, com [ADM] no item 3' {
    $r = Invoke-MenuRedeT -Respostas @('7', 'abcdefghijklmnopq', '0') -Admin $false
    Test-TudoT ([ordered]@{ telas = ($r.Telas -eq 3); nada = (($r.Inv + $r.Con + $r.Dns) -eq 0)
        mensagem = $r.Tela.Contains("Opção inválida: '7'. Digite 0 a 3.") -and $r.Tela.Contains("Opção inválida: 'abcdefghijkl...'. Digite 0 a 3.")
        semAdm = $r.Tela.Contains('[ADM] exige administrador') }) }

# =============================================================================
#  R — CONTRATO: configuração, Harness, estrutura e privacidade
# =============================================================================
Test-Caso -Id 'R42' -Tipo Contrato 'Configuração: TestarConectividadeExterna (bool, true), AlvosConectividade (array<string>, os 2 alvos) e TimeoutConectividadeSegundos (int 3, 1–30) no esquema, não destrutivas, no config.json com os padrões; 67 chaves da 7.3.5 + as novas; validação recusa 0, 31, "false" e alvo repetido' {
    $s = $Script:Schema; $cfg = [IO.File]::ReadAllText((Join-Path $raiz 'Config\config.json')) | ConvertFrom-Json
    $val = { param($N, $V) (ConvertFrom-ValorConfig -Nome $N -Definicao $s[$N] -Valor $V).Aplicar }
    $novas = @('TestarConectividadeExterna', 'AlvosConectividade', 'TimeoutConectividadeSegundos', 'MinutosTrabalhoTravado' | Where-Object { $s.Contains($_) })
    Test-TudoT ([ordered]@{ externa = ($s['TestarConectividadeExterna'].Tipo -ceq 'bool') -and ($s['TestarConectividadeExterna'].Padrao -eq $true) -and ($s['TestarConectividadeExterna'].Destrutiva -eq $false)
        alvos = ($s['AlvosConectividade'].Tipo -ceq 'array<string>') -and ((@($s['AlvosConectividade'].Padrao) -join ',') -ceq 'outlook.office365.com:443,login.microsoftonline.com:443') -and ($s['AlvosConectividade'].Destrutiva -eq $false)
        prazo = ($s['TimeoutConectividadeSegundos'].Tipo -ceq 'int') -and ($s['TimeoutConectividadeSegundos'].Padrao -eq 3) -and ($s['TimeoutConectividadeSegundos'].Min -eq 1) -and ($s['TimeoutConectividadeSegundos'].Max -eq 30) -and ($s['TimeoutConectividadeSegundos'].Destrutiva -eq $false)
        json = ($cfg.TestarConectividadeExterna -eq $true) -and ((@($cfg.AlvosConectividade) -join ',') -ceq 'outlook.office365.com:443,login.microsoftonline.com:443') -and ($cfg.TimeoutConectividadeSegundos -eq 3) -and [bool]$cfg._rede
        padroes = ((Get-DefaultConfig).TimeoutConectividadeSegundos -eq 3); contagem = ($novas.Count -ge 3) -and ($s.Count -eq (67 + $novas.Count))
        validacao = (& $val 'TimeoutConectividadeSegundos' 30) -and -not (& $val 'TimeoutConectividadeSegundos' 0) -and -not (& $val 'TimeoutConectividadeSegundos' 31) -and
                    -not (& $val 'TestarConectividadeExterna' 'false') -and -not (& $val 'AlvosConectividade' @('a.b:1', 'a.b:1')) -and (& $val 'AlvosConectividade' @('a.b:1')) }) ('chaves: {0}' -f $s.Count) }
Test-Caso -Id 'R43' -Tipo Contrato 'Harness: Get-DnsClientCache e Clear-DnsClientCache em GuardasBloqueio; Read-InventarioRede, Read-WifiAtual e Test-SondasRede em FuncoesComEfeito' {
    (@('Get-DnsClientCache', 'Clear-DnsClientCache' | Where-Object { $Script:GuardasBloqueio -notcontains $_ }).Count -eq 0) -and
    (@('Read-InventarioRede', 'Read-WifiAtual', 'Test-SondasRede' | Where-Object { $Script:FuncoesComEfeito -notcontains $_ }).Count -eq 0) }
Test-Caso -Id 'R44' -Tipo Contrato 'Estrutura: 25-Rede e 25b-Rede-Acoes-Tela no psm1 logo depois da 23; cada uma com até 600 linhas, UTF-8 com BOM e CRLF, o cabeçalho do módulo e só definições; as 14 funções nelas e o laço do submenu (Show-MenuRede) na 14e-Menus, uma vez (8.0.0+: mais as partes posteriores que receberam funções delas — EstruturaPorVersao, a 25c — com a marca da própria versão na linha 3, e as funções novas declaradas depois da 7.3.6, cada uma com a marca da declaração) só; ajuda em português marcando PURA, EFEITO ou AÇÃO; $Script:NomesModuloRede com os 3 módulos' {
    # 7.3.6 (antes do gate final) — no PACOTE o módulo vem num .psm1 só e Privado\ não existe: as partes são as regiões do
    # .psm1 (o texto de cada arquivo, conferido pelo SHA-256 na montagem), na ordem de carga, e o BOM e as quebras são os do
    # .psm1 entregue. As mesmas asserções nos dois, como a Revisao735 V4 e a Revisao736 V4; na fonte, como antes.
    $priv = Join-Path $raiz 'Modulo\ManutencaoWindows\Privado'
    $mc = Get-ModuloCodigo -Caminho $ScriptPath; $regioes = [ordered]@{}
    if ($mc.Empacotado) {
        . (Join-Path $raiz 'Tools\New-BundleModulo.ps1') -SomenteFuncoes
        $bPsm = [IO.File]::ReadAllBytes($mc.ModuloRaiz); $tPsm = [IO.File]::ReadAllText($mc.ModuloRaiz)
        foreach ($g in @(Get-RegioesBundle -Texto (Get-TextoNormalizado $tPsm))) { $regioes[$g.Nome] = "$($g.Texto)" }
        $lista = @($regioes.Keys)
    } else { $lista = @($mc.Arquivos | ForEach-Object { Split-Path $_ -Leaf }) }
    $i23 = [Array]::IndexOf($lista, '23-Selecao-SemBackup.ps1')
    $marcas = @{ 'Read-InventarioRede' = 'EFEITO'; 'ConvertTo-InventarioRede' = 'PURA'; 'Read-WifiAtual' = 'EFEITO'; 'ConvertFrom-SaidaNetshWlan' = 'PURA'; 'Get-PlanoConectividade' = 'PURA'
                 'Get-BlocoSondaRede' = 'PURA'; 'Test-SondasRede' = 'EFEITO'; 'Get-InterpretacaoConectividade' = 'PURA'; 'Invoke-TesteConectividade' = 'EFEITO'; 'Clear-CacheDns' = 'AÇÃO'
                 'Show-ConfiguracaoRede' = 'EFEITO'; 'Add-LinhasMenuRede' = 'PURA'; 'Add-LinhasConfiguracaoRede' = 'PURA'; 'Add-LinhasResultadoConectividade' = 'PURA'; 'Show-MenuRede' = 'EFEITO' }
    $ruins = New-Object System.Collections.ArrayList; $fns = @()
    # 8.0.0 — partes NOVAS posteriores que receberam funções da 25/25b (EstruturaPorVersao: a 25c, com a interpretação da
    # conectividade) e funções NOVAS declaradas depois da 7.3.6 nessas partes (Get-ServidoresDnsUnicos, B4; as divisões da
    # interpretação), cada uma com a marca da declaração ("pura:" = PURA). As 15 da 7.3.6 continuam obrigatórias.
    # 8.0.0 (pacote) — esta lista não pode se chamar $origem: no pacote o caso faz dot-source do New-BundleModulo,
    # cujo parâmetro [string]$Origem fica neste escopo e juntava a lista num texto só (a 2ª tentativa de empacotamento
    # caiu assim; na fonte não há dot-source e a suíte passava)
    $origemRede = @('25-Rede.ps1', '25b-Rede-Acoes-Tela.ps1')
    $estP = Get-EstruturaPosterior -Versao '7.3.6-rede-impressao'; $postNovas = Get-FuncoesNovasPosteriores -Versao '7.3.6-rede-impressao'
    $arqsRede = @($origemRede) + @($estP.ArquivosNovos.Keys | Where-Object { $x = $_; @($estP.Movidas.Values | Where-Object { $origemRede -contains "$($_.De)" -and "$($_.Para)" -ceq $x }).Count })
    $marcaDe = { param($N) if ($marcas.Contains($N)) { $marcas[$N] } elseif ($postNovas.Contains($N)) { if ("$($postNovas[$N])" -match ': pura:') { 'PURA' } else { 'EFEITO|AÇÃO' } } else { '(sem declaração)' } }
    foreach ($a in $arqsRede) {
        if ($mc.Empacotado) {
            if (-not $regioes.Contains($a)) { [void]$ruins.Add("$a sem região no .psm1"); continue }
            $p = $null; $b = $bPsm; $t = $regioes[$a]; $tq = $tPsm; $ls = @($t -split "`r`n")
        } else { $p = Join-Path $priv $a; $b = [IO.File]::ReadAllBytes($p); $t = [IO.File]::ReadAllText($p); $tq = $t; $ls = @([IO.File]::ReadAllLines($p)) }
        if (-not ($b.Length -gt 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF)) { [void]$ruins.Add("$a sem BOM") }
        if (($tq -replace "`r`n", '').Contains("`n") -or ($tq -replace "`r`n", '').Contains("`r")) { [void]$ruins.Add("$a com quebra que não é CRLF") }
        if ($ls.Count -gt 600) { [void]$ruins.Add("$a com $($ls.Count) linhas") }
        if ($ls[0] -cne '# Manutenção Windows Unificada — módulo ManutencaoWindows' -or $ls[1] -cne ('# ' + [IO.Path]::GetFileNameWithoutExtension($a)) -or $ls[2] -notmatch $(if ($origemRede -contains $a) { '^# 7\.3\.6 — ' } else { '^# \d+\.\d+\.\d+ — ' }) -or -not $t.Contains($(if ($origemRede -contains $a) { 'Só definições: nada é executado' } else { 'Só definições' }))) { [void]$ruins.Add("$a sem o cabeçalho") }
        $tk = $null; $er = $null
        $ast = if ($p) { [System.Management.Automation.Language.Parser]::ParseFile($p, [ref]$tk, [ref]$er) } else { [System.Management.Automation.Language.Parser]::ParseInput($t, [ref]$tk, [ref]$er) }
        try { $null = Test-DefinicoesSemEfeito -Ast $ast -Rotulo $a } catch { [void]$ruins.Add("$a executa algo: $($_.Exception.Message)") }
        foreach ($f in @($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))) {
            $fns += $f.Name
            if ($f.Body.Extent.Text -notmatch '<#\s*(PURA|EFEITO|AÇÃO)' -or $Matches[1] -cnotmatch ('^(' + (& $marcaDe $f.Name) + ')$')) { [void]$ruins.Add("$($f.Name) sem a marca $(& $marcaDe $f.Name)") } } }
    # 7.3.6 (integração) — o laço do submenu fica na 14e-Menus, ao lado de Show-MenuPoliticas: entra na conta das 15 (ausente ou repetido = falha)
    $tk = $null; $er = $null
    $a14 = if ($mc.Empacotado) { [System.Management.Automation.Language.Parser]::ParseInput("$($regioes['14e-Menus.ps1'])", [ref]$tk, [ref]$er) } else { [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $priv '14e-Menus.ps1'), [ref]$tk, [ref]$er) }
    foreach ($f in @($a14.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -ceq 'Show-MenuRede' }, $false))) {
        $fns += $f.Name
        if ($f.Body.Extent.Text -notmatch '<#\s*(PURA|EFEITO|AÇÃO)' -or $Matches[1] -cne $marcas[$f.Name]) { [void]$ruins.Add("$($f.Name) sem a marca $($marcas[$f.Name])") } }
    $nm = $Script:NomesModuloRede
    Test-TudoT ([ordered]@{ psm1 = ($i23 -ge 0) -and ($lista[$i23 + 1] -ceq '25-Rede.ps1') -and ($lista[$i23 + 2] -ceq '25b-Rede-Acoes-Tela.ps1')
        arquivos = ($ruins.Count -eq 0); quinze = ((@($fns | Sort-Object) -join ',') -ceq (@(@($Script:FuncoesRede) + @($fns | Where-Object { $postNovas.Contains($_) -and $Script:FuncoesRede -notcontains $_ }) | Sort-Object) -join ','))
        nomes = ($nm.Count -eq 3) -and ($nm['Inventario'] -ceq 'Rede (inventário)') -and ($nm['Conectividade'] -ceq 'Rede (conectividade)') -and ($nm['CacheDns'] -ceq 'Rede (cache DNS)') }) ($ruins -join ' | ') }
Test-Caso -Id 'R45' -Tipo Contrato 'Privacidade de ponta a ponta: depois da configuração (com SSID e MAC), do teste com a página do portal ecoando o SSID e da limpeza do cache, o que vai para o relatório JSON (registros dos módulos, AVISO/ERRO) não tem MAC, SSID, nome de placa, IP, proxy nem nome do cache; a tela e o log INFO têm o SSID' {
    Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false; Set-RedeSimuladaT -Inventario 'Wifi' -Sondas @{ HttpNcsi = 'portalssid' }
    Set-Mock 'Read-WifiAtual' { ConvertFrom-SaidaNetshWlan -Linhas $Script:NetshT['pt-BR conectado'] -Codigo 0 }
    $null = Show-ConfiguracaoRede; $p = Invoke-TesteConectividade
    Set-RedeSimuladaT -Inventario 'Wifi' -Sondas @{ DnsNcsi = 'falhou'; HttpNcsi = 'okproxy' } -Depois @{}; Set-CacheDnsSimuladoT; Add-RespostasR @('S')
    $d = Invoke-TesteConectividade
    $json = (@($Script:ModulosDetalhe.Values) | ConvertTo-Json -Depth 6)
    $textos = @($json) + @(Get-LogT '^\[(AVISO|ERRO)\]')
    $vaz = @(Get-VazamentosT -Textos $textos) + @(if ($json.Contains('nome1.exemplo')) { 'nome do cache' })
    Test-TudoT ([ordered]@{ portal = ($p.Codigo -ceq 'REDE_PORTAL_CATIVO') -and $p.Texto.Contains($Script:SsidT); limpeza = ($d.Codigo -ceq 'REDE_OK')
        tresModulos = ($Script:ModulosDetalhe.Contains('Rede (inventário)') -and $Script:ModulosDetalhe.Contains('Rede (conectividade)') -and $Script:ModulosDetalhe.Contains('Rede (cache DNS)'))
        semVazamento = ($vaz.Count -eq 0); telaELogLocal = (Get-TextoTelaT $Script:LinhasR).Contains($Script:SsidT) -and (@(Get-LogT ('^\[INFO\] .*' + [regex]::Escape($Script:SsidT))).Count -ge 2) }) (($vaz | Select-Object -First 3) -join ' | ') }

# =============================================================================
#  R — REVISÃO (04/12): os casos que pegam os mutantes sobreviventes e os defeitos corrigidos
# =============================================================================
Test-Caso -Id 'R46' -Tipo Regressao 'Revisão: precedência nas fronteiras da tabela — DNS e HTTP com outra resposta => REDE_DNS_DIVERGENTE (vem antes do portal); HTTP pelo proxy SEM alvos TCP => REDE_OK (proxy exige alvo TCP que não conectou); falha local com os testes externos desligados => o código local (SEM_INTERFACE, APIPA e SEM_GATEWAY vêm antes de EXTERNO_DESLIGADO)' {
    $ambos = Get-InterpT -Sondas @{ DnsNcsi = 'dif'; HttpNcsi = 'dif' }
    $proxySemTcp = Get-InterpT -Sondas @{ HttpNcsi = 'okproxy' } -Cfg @{ AlvosConectividade = @() }
    $locais = @(foreach ($p in @(@('Desconectada', 'REDE_SEM_INTERFACE'), @('Apipa', 'REDE_APIPA'), @('SemGateway', 'REDE_SEM_GATEWAY'))) {
        $c = (Get-InterpT -Inv $p[0] -Cfg @{ TestarConectividadeExterna = $false }).Codigo; if ($c -cne $p[1]) { '{0}: {1}' -f $p[0], $c } })
    Test-TudoT ([ordered]@{ dnsAntesDoPortal = ($ambos.Codigo -ceq 'REDE_DNS_DIVERGENTE') -and ($ambos.Nivel -ceq 'Atencao')
        proxySemAlvos = ($proxySemTcp.Codigo -ceq 'REDE_OK') -and $proxySemTcp.Texto.Contains('0 alvo(s) TCP')
        localAntesDoExterno = ($locais.Count -eq 0) }) ($locais -join ' | ') }
Test-Caso -Id 'R47' -Tipo Regressao 'Revisão: fronteiras com dublês — mais sondas que o limite paralelo => prazo do lote = (t+2) x ondas (5 sondas, limite 2: 3 ondas = 15 s; t=7: 27 s; limite 5: 5 s); cache de DNS com a MESMA contagem antes e depois (o hosts volta na hora) => CONCLUÍDO com Realizado' {
    Reset-CenarioR; Use-Original 'Test-SondasRede'; $limOrig = $Script:LimiteParalelo
    Set-Mock 'Invoke-BlocoParalelo' { param([scriptblock]$Bloco, [object[]]$Itens = @(), [object[]]$ArgumentosExtras = @(), [int]$TimeoutSeg = 15, [int]$Limite = 8, [switch]$Sequencial)
        $Script:ArgsBlocoT = [pscustomobject]@{ TimeoutSeg = $TimeoutSeg; Limite = $Limite; Itens = @($Itens).Count; Extras = @($ArgumentosExtras) }
        @(foreach ($s in @($Itens)) { [pscustomobject]@{ Item = $s; Saida = @([pscustomobject]@{ Sucesso = $true; Detalhe = 'ok'; Enderecos = @(); DuracaoMs = 1; Erro = $null; ErroTipo = $null }); Erro = $null } }) }
    try {
        $Script:LimiteParalelo = 2
        $r3 = @(Test-SondasRede -Plano (Get-PlanoConectividade -Inventario (Get-InvT 'Ethernet') -Configuracao (Get-DefaultConfig))); $a3 = $Script:ArgsBlocoT
        $c7 = Get-DefaultConfig; $c7['TimeoutConectividadeSegundos'] = 7
        $null = @(Test-SondasRede -Plano (Get-PlanoConectividade -Inventario (Get-InvT 'Ethernet') -Configuracao $c7)); $a7 = $Script:ArgsBlocoT
        $Script:LimiteParalelo = 5
        $null = @(Test-SondasRede -Plano (Get-PlanoConectividade -Inventario (Get-InvT 'Ethernet') -Configuracao (Get-DefaultConfig))); $a1 = $Script:ArgsBlocoT
    } finally { $Script:LimiteParalelo = $limOrig }
    Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false; Set-CacheDnsSimuladoT -Antes 4 -Depois 4
    $q = Clear-CacheDns -Confirmado; $dq = Get-StatusT 'Rede (cache DNS)'
    Test-TudoT ([ordered]@{ tresOndas = ($r3.Count -eq 5) -and ($a3.Itens -eq 5) -and ($a3.Limite -eq 2) -and ($a3.TimeoutSeg -eq 15) -and ((@($a3.Extras) -join ',') -eq '3')
        prazo7 = ($a7.TimeoutSeg -eq 27) -and ((@($a7.Extras) -join ',') -eq '7'); umaOnda = ($a1.TimeoutSeg -eq 5) -and ($a1.Limite -eq 5)
        cacheIgual = ($q.Status -ceq 'CONCLUÍDO') -and $q.Realizado -and ($dq.Realizado -eq $true) -and ($dq.Motivo -ceq 'cache de DNS esvaziado') -and (@(Get-LogT '^\[OK\] Cache de DNS esvaziado .*antes 4, depois 4\.$').Count -eq 1) }) }
# resultados de sondas HOSTIS (o que um portal ou um ponto de acesso controla): página com OSC 52 e erro com ESC
function New-ResultadosHostisT { param($Plano)
    $esc = [string][char]27; $bel = [string][char]7
    @(foreach ($s in @($Plano.Sondas)) {
        switch ("$($s.Tipo)") {
            'HttpNcsi' { [pscustomobject]@{ Sonda = $s; Sucesso = $true; Detalhe = ($esc + ']52;c;Y2FsYw==' + $bel + 'Login'); Enderecos = @(); DuracaoMs = 5; Erro = $null; ErroTipo = $null } }
            'Tcp' { [pscustomobject]@{ Sonda = $s; Sucesso = $false; Detalhe = ''; Enderecos = @(); DuracaoMs = 5; Erro = ('recusada' + $esc + '[2J'); ErroTipo = 'Recusado' } }
            default { New-ResultadoSimT $s @{} } } }) }
Test-Caso -Id 'R48' -Tipo Regressao 'Revisão: texto vindo da rede SEM caractere de controle — SSID (ESC, BEL e CSI C1), erro do netsh, nome, descrição e sufixo DNS da placa, conteúdo da página interceptada e erro de sonda trocam o controle por "?" no objeto, na tela e no log local: nenhuma sequência de escape (OSC 52, limpar a tela) chega ao console' {
    $esc = [string][char]27; $bel = [string][char]7; $csi = [string][char]0x9B; $cc = '\p{Cc}'
    $Script:LinhasHostisT = @('    GUID                   : 3f8a6b0c-1234-4c5d-9e8f-0a1b2c3d4e5f', ('    SSID                   : Hotel' + $esc + ']52;c;Y2FsYw==' + $bel + 'Wi-Fi' + $csi + '2J'), '    Signal                 : 50%')
    $w = ConvertFrom-SaidaNetshWlan -Linhas $Script:LinhasHostisT -Codigo 0
    $wf = ConvertFrom-SaidaNetshWlan -Linhas @(('netsh: erro ' + $esc + '[2J fim')) -Codigo 1
    $Script:BrutoHostilT = [pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = @((New-IfBrutaT ('Wi-Fi' + $esc + '[31m') ('Intel' + $bel) 'Wireless80211' 'Up' @('10.1.1.20/24') @() @('10.1.1.1') @('10.1.1.1') $true $Script:MacT 866700000 ('hotel' + $esc + ']0;titulo' + $bel))) }
    $inv = ConvertTo-InventarioRede -Bruto $Script:BrutoHostilT; $x = @($inv.Interfaces)[0]
    $pl = Get-PlanoConectividade -Inventario $inv -Configuracao (Get-DefaultConfig)
    $i = Get-InterpretacaoConectividade -Inventario $inv -Plano $pl -Resultados (New-ResultadosHostisT $pl)
    $l = New-Object System.Collections.ArrayList
    Add-LinhasConfiguracaoRede -Destino $l -Inventario $inv -Wifi $w -Largura 100; Add-LinhasConfiguracaoRede -Destino $l -Inventario $inv -Wifi $wf -Largura 100
    Add-LinhasResultadoConectividade -Destino $l -Plano $pl -Interpretacao $i -Largura 100
    $telaPura = @(Get-LinhasTextoT $l)
    Reset-CenarioR; $Script:Silencioso = $false
    Set-Mock 'Read-InventarioRede' { $Script:BrutoHostilT }
    Set-Mock 'Read-WifiAtual' { ConvertFrom-SaidaNetshWlan -Linhas $Script:LinhasHostisT -Codigo 0 }
    Set-Mock 'Test-SondasRede' { param($Plano) New-ResultadosHostisT $Plano }
    $null = Show-ConfiguracaoRede; $e = Invoke-TesteConectividade
    $tela = @(Get-LinhasTextoT $Script:LinhasR); $log = @($Script:Log)
    $comCc = { param([string[]]$T) @(@($T) | Where-Object { $_ -match $cc }).Count }
    Test-TudoT ([ordered]@{ ssid = ($w.Estado -ceq 'Conectado') -and ($w.Ssid -ceq 'Hotel?]52;c;Y2FsYw==?Wi-Fi?2J')
        erroNetsh = ($wf.Estado -ceq 'Falhou') -and ($wf.Erro -ceq 'netsh: erro ?[2J fim')
        placa = ($x.Nome -ceq 'Wi-Fi?[31m') -and ($x.Descricao -ceq 'Intel?') -and ($x.SufixoDns -ceq 'hotel?]0;titulo?') -and ($x.Tipo -ceq 'Wi-Fi')
        interpretacao = ($i.Codigo -ceq 'REDE_PORTAL_CATIVO') -and $i.Texto.Contains('"?]52;c;Y2FsYw==?Login"') -and ((& $comCc (@($i.Texto, $i.ProximoPasso) + @($i.Sondas | ForEach-Object { $_.Texto }))) -eq 0) -and
                        (@($i.Sondas | Where-Object { $_.Tipo -eq 'Tcp' -and $_.Texto -ceq 'conexão recusada: recusada?[2J' }).Count -eq 2)
        telaPura = ((& $comCc $telaPura) -eq 0) -and ($telaPura -join ' ').Contains('Hotel?]52')
        pontaAPonta = ($e.Codigo -ceq 'REDE_PORTAL_CATIVO') -and ((& $comCc $tela) -eq 0) -and ((& $comCc $log) -eq 0) -and ($log -join ' ').Contains('?]52;c;Y2FsYw==?Login') -and ($tela -join ' ').Contains('Hotel?]52') }) }
Test-Caso -Id 'R49' -Tipo Regressao 'Revisão: interface com leitura INCOMPLETA (Erro de Read-InventarioRede) não vira "sem gateway" nem "nenhuma placa": fica na lista com Erro e em Resumo.ComErro, a falha local não é afirmada (Situacao $null; as sondas decidem), a tela mostra [SEM DADO] "leitura incompleta" e "não lido", e Show-ConfiguracaoRede fica PARCIAL com AVISO genérico; erro numa interface que não muda nada mantém REDE_LOCAL_OK' {
    $ifE = New-IfBrutaT $Script:NomeT 'Realtek PCIe GbE' 'Ethernet' 'Up' -Mac $Script:MacT; $ifE.Erro = 'propriedades IP: falha simulada'
    $Script:BrutoIncT = [pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = @($ifE) }
    $inv = ConvertTo-InventarioRede -Bruto $Script:BrutoIncT; $x = @($inv.Interfaces)[0]
    $pl = Get-PlanoConectividade -Inventario $inv -Configuracao (Get-DefaultConfig)
    $ok = Get-InterpretacaoConectividade -Inventario $inv -Plano $pl -Resultados @(foreach ($s in @($pl.Sondas)) { New-ResultadoSimT $s @{} })
    $cDesl = Get-DefaultConfig; $cDesl['TestarConectividadeExterna'] = $false
    $desl = Get-InterpretacaoConectividade -Inventario $inv -Plano (Get-PlanoConectividade -Inventario $inv -Configuracao $cDesl) -Resultados @()
    $ifI = New-IfBrutaT '' '' '' ''; $ifI.Erro = 'identificação: falha simulada'
    $semId = ConvertTo-InventarioRede -Bruto ([pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = @($ifI) })
    $vpnE = New-IfBrutaT 'OpenVPN TAP' 'TAP-Windows Adapter V9' 'Ethernet' 'Down'; $vpnE.Erro = 'propriedades IP: falha simulada'
    $ok2 = ConvertTo-InventarioRede -Bruto ([pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = @(@((Get-BrutoT 'Ethernet').Interfaces) + @($vpnE)) })
    $l = New-Object System.Collections.ArrayList; Add-LinhasConfiguracaoRede -Destino $l -Inventario $inv -Largura 100; $tela = Get-TextoTelaT $l
    $largas = @(foreach ($L in 20, 33, 80, 160) { $d = New-Object System.Collections.ArrayList; Add-LinhasConfiguracaoRede -Destino $d -Inventario $semId -Largura $L; Add-LinhasConfiguracaoRede -Destino $d -Inventario $inv -Largura $L; Get-LargasT $d $L })
    Reset-CenarioR; $Script:Silencioso = $false; Set-Mock 'Read-InventarioRede' { $Script:BrutoIncT }
    $r = Show-ConfiguracaoRede; $st = Get-StatusT 'Rede (inventário)'
    $vaz = @(Get-VazamentosT -Textos (@(Get-TextosStatusT 'Rede (inventário)') + @(Get-LogT '^\[(AVISO|ERRO)\]')))
    Test-TudoT ([ordered]@{ naLista = ($x.Erro -ceq 'propriedades IP: falha simulada') -and ($inv.Resumo.ComErro -eq 1) -and ($null -eq $inv.Resumo.Situacao)
        sondasDecidem = ($ok.Codigo -ceq 'REDE_OK') -and (@($ok.Evidencias) -contains 'interfaces com leitura incompleta: 1') -and ($desl.Codigo -ceq 'REDE_EXTERNO_DESLIGADO')
        semIdentificacao = ($semId.Resumo.ComErro -eq 1) -and ($null -eq $semId.Resumo.Situacao) -and ($semId.Resumo.FisicasConectadas -eq 0)
        outraInterface = ($ok2.Resumo.ComErro -eq 1) -and ($ok2.Resumo.Situacao -ceq 'REDE_LOCAL_OK')
        tela = $tela.Contains('leitura incompleta: propriedades IP: falha simulada') -and $tela.Contains('gateway não lido') -and -not $tela.Contains('gateway nenhum') -and
               $tela.Contains(("$($Script:PainelMarcadores['SemDado'])").Trim()) -and ($largas.Count -eq 0)
        parcial = ($null -ne $r) -and ($st.Status -ceq 'PARCIAL') -and ($st.Motivo -ceq 'a leitura de 1 interface(s) ficou incompleta') -and ($st.Realizado -eq $false) -and (@($st.Evidencias) -contains 'interfaces com leitura incompleta: 1')
        avisoGenerico = (@(Get-LogT '^\[AVISO\] Configuração de rede: a leitura de 1 interface\(s\) ficou incompleta').Count -eq 1) -and ($vaz.Count -eq 0) -and
                        (@(Get-LogT '^\[INFO\] Rede: .*\| leitura incompleta: propriedades IP: falha simulada$').Count -eq 1) }) ($vaz -join ' | ') }
Test-Caso -Id 'R50' -Tipo Regressao 'Revisão: a leitura incompleta só impede afirmar a falha local quando a interface PODE ter a rede (conectada ou com o estado não lido): APIPA, sem gateway e nenhuma placa continuam PROVADOS com uma placa DESCONECTADA (estado lido) com erro nas propriedades IP — sem virar REDE_DNS_FALHOU nem oferecer a limpeza do cache; Show-ConfiguracaoRede fica PARCIAL com a situação provada' {
    $comErroT = { param($If, [string]$Erro) $If.Erro = $Erro; $If }
    $tapDown = & $comErroT (New-IfBrutaT 'OpenVPN TAP' 'TAP-Windows Adapter V9' 'Ethernet' 'Down') 'propriedades IP: falha simulada'
    $Script:BrutoApipaT = [pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = @((New-IfBrutaT 'Ethernet' 'Realtek' 'Ethernet' 'Up' @('169.254.10.20/16') -Mac $Script:MacT), $tapDown) }
    $apipa = ConvertTo-InventarioRede -Bruto $Script:BrutoApipaT
    $pl = Get-PlanoConectividade -Inventario $apipa -Configuracao (Get-DefaultConfig)
    $i = Get-InterpretacaoConectividade -Inventario $apipa -Plano $pl -Resultados @(foreach ($s in @($pl.Sondas)) { New-ResultadoSimT $s @{ DnsNcsi = 'falhou'; HttpNcsi = 'falhou'; Tcp = 'falhou'; Gateway = 'falhou' } })
    $semGw = ConvertTo-InventarioRede -Bruto ([pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = @((New-IfBrutaT 'Ethernet' 'Realtek' 'Ethernet' 'Up' @('10.0.0.5/24') @() @() @('10.0.0.2') $false $Script:MacT),
        (& $comErroT (New-IfBrutaT 'Conexão de Rede Bluetooth' 'Bluetooth Device (Personal Area Network)' 'Ethernet' 'Down') 'endereços: falha simulada')) })
    $nenhuma = ConvertTo-InventarioRede -Bruto ([pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = @((New-IfBrutaT 'Ethernet' 'Realtek' 'Ethernet' 'Down' -Mac $Script:MacT),
        (& $comErroT (New-IfBrutaT 'Wi-Fi' 'Intel Wi-Fi' 'Wireless80211' 'Down') 'propriedades IP: falha simulada')) })
    $estadoNaoLido = ConvertTo-InventarioRede -Bruto ([pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = @((New-IfBrutaT 'Ethernet' 'Realtek' 'Ethernet' 'Up' @('169.254.10.20/16') -Mac $Script:MacT),
        (& $comErroT (New-IfBrutaT '' '' '' '') 'identificação: falha simulada')) })
    $conectadaIncompleta = ConvertTo-InventarioRede -Bruto ([pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = @((New-IfBrutaT 'Ethernet' 'Realtek' 'Ethernet' 'Up' @('169.254.10.20/16') -Mac $Script:MacT),
        (& $comErroT (New-IfBrutaT 'Wi-Fi' 'Intel Wi-Fi' 'Wireless80211' 'Up') 'propriedades IP: falha simulada')) })
    Reset-CenarioR; $Script:Silencioso = $false; Set-Mock 'Read-InventarioRede' { $Script:BrutoApipaT }
    $null = Show-ConfiguracaoRede; $st = Get-StatusT 'Rede (inventário)'
    Test-TudoT ([ordered]@{ apipa = ($apipa.Resumo.Situacao -ceq 'REDE_APIPA') -and ($apipa.Resumo.ComErro -eq 1)
        interpretacao = ($i.Codigo -ceq 'REDE_APIPA') -and (-not $i.OferecerLimpezaDns) -and (@($i.Evidencias) -contains 'interfaces com leitura incompleta: 1')
        semGateway = ($semGw.Resumo.Situacao -ceq 'REDE_SEM_GATEWAY') -and ($semGw.Resumo.ComErro -eq 1)
        nenhuma = ($nenhuma.Resumo.Situacao -ceq 'REDE_SEM_INTERFACE') -and ($nenhuma.Resumo.ComErro -eq 1)
        estadoNaoLido = ($null -eq $estadoNaoLido.Resumo.Situacao); conectadaIncompleta = ($null -eq $conectadaIncompleta.Resumo.Situacao)
        parcialProvado = ($st.Status -ceq 'PARCIAL') -and ($st.Resultado -ceq 'REDE_APIPA') -and ($st.Motivo -ceq 'a leitura de 1 interface(s) ficou incompleta') }) }
Test-Caso -Id 'R51' -Tipo Regressao 'Revisão: porta de alvo com algarismo Unicode (arábico-índico ou de largura total; com nome e com [IPv6]) é alvo INVÁLIDO — Get-PlanoConectividade não lança, lista à parte e mantém os válidos; Invoke-TesteConectividade segue com um AVISO por entrada (antes, o [int] lançava e o teste inteiro caía)' {
    $dig = { param([int[]]$C) -join @($C | ForEach-Object { [string][char]$_ }) }
    $arabe = 'host.example.com:' + (& $dig 0x0664, 0x0664, 0x0663); $larga = 'host.example.com:' + (& $dig 0xFF14, 0xFF14, 0xFF13)
    $v6 = '[2001:db8::1]:' + (& $dig 0xFF18, 0xFF14, 0xFF14, 0xFF13)
    $c = Get-DefaultConfig; $c['AlvosConectividade'] = @('ok.example.com:443', $arabe, $larga, $v6)
    $pl = $null; $erro = ''
    try { $pl = Get-PlanoConectividade -Inventario (Get-InvT 'Ethernet') -Configuracao $c } catch { $erro = $_.Exception.Message }
    $tcp = @(if ($pl) { @($pl.Sondas) | Where-Object { $_.Tipo -eq 'Tcp' } })
    Reset-CenarioR; Set-RedeSimuladaT; $Script:Config['AlvosConectividade'] = @('valido.example.com:443', $arabe, $larga)
    $i = $null; $erroT = ''
    try { $i = Invoke-TesteConectividade } catch { $erroT = $_.Exception.Message }
    $av = @(Get-LogT "^\[AVISO\] AlvosConectividade: entrada inválida ignorada: 'host\.example\.com:")
    Test-TudoT ([ordered]@{ semExcecao = (-not $erro) -and ($null -ne $pl)
        invalidos = ($null -ne $pl) -and ((@($pl.AlvosInvalidos) -join '|') -ceq (@($arabe, $larga, $v6) -join '|'))
        validos = ((@($tcp | ForEach-Object { $_.Alvo }) -join ',') -ceq 'ok.example.com:443')
        testeSegue = (-not $erroT) -and ($null -ne $i) -and ($i.Codigo -ceq 'REDE_OK') -and ($av.Count -eq 2) -and (@($i.Evidencias) -contains 'alvos inválidos ignorados: 2') }) ("$erro $erroT".Trim()) }
Test-Caso -Id 'R52' -Tipo Regressao 'Revisão: fronteiras do inventário que mutantes simples atravessavam — APIPA só quando TODO IPv4 está em 169.254/16 (placa com endereço do DHCP e um 169.254 a mais = REDE_LOCAL_OK, sem a marca APIPA na tela); sem nenhuma conectada com gateway, a principal é a 1ª física conectada COM endereço (o Bluetooth sem endereço, antes na ordem por nome, não vira a principal: REDE_APIPA, não REDE_SEM_GATEWAY)' {
    $misto = ConvertTo-InventarioRede -Bruto ([pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = @(
        (New-IfBrutaT 'Ethernet' 'Realtek' 'Ethernet' 'Up' @('192.168.0.10/24', '169.254.7.8/16') @() @('192.168.0.1') @('192.168.0.1') $true $Script:MacT)) })
    $semEnd = ConvertTo-InventarioRede -Bruto ([pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = @(
        (New-IfBrutaT 'Conexão de Rede Bluetooth' 'Bluetooth Device (Personal Area Network)' 'Ethernet' 'Up'),
        (New-IfBrutaT 'Ethernet' 'Realtek' 'Ethernet' 'Up' @('169.254.10.20/16') -Mac $Script:MacT)) })
    $l = New-Object System.Collections.ArrayList; Add-LinhasConfiguracaoRede -Destino $l -Inventario $misto -Largura 100; $tela = Get-TextoTelaT $l
    Test-TudoT ([ordered]@{ mistoSemApipa = (-not @($misto.Interfaces)[0].Apipa) -and ($misto.Resumo.Apipa -eq 0) -and ($misto.Resumo.Situacao -ceq 'REDE_LOCAL_OK') -and -not $tela.Contains('APIPA')
        ordem = ((@(@($semEnd.Interfaces) | ForEach-Object { $_.Nome }) -join '|') -ceq 'Conexão de Rede Bluetooth|Ethernet')
        principalComEndereco = ($semEnd.Principal.Nome -ceq 'Ethernet') -and ($semEnd.Resumo.Situacao -ceq 'REDE_APIPA') }) }
Test-Caso -Id 'R53' -Tipo Regressao 'Revisão: depois da limpeza do cache de DNS só a sonda DNS é refeita — a falha de NOME (NaoResolvido) das outras sondas é de ANTES da limpeza e não prova mais nada: com o DNS resolvendo, o resultado NÃO vira REDE_SAIDA_BLOQUEADA, REDE_PROXY nem REDE_SERVICO_FALHOU por ela (cada uma aparece como "não refeita", sem resultado); a falha comprovada de outro tipo (conexão recusada) continua valendo; o DNS que continua falhando segue REDE_DNS_FALHOU, sem nova pergunta' {
    $rodar = { param([hashtable]$Antes, [hashtable]$Depois)
        Reset-CenarioR; $Script:Silencioso = $false; $Script:NaoPausar = $false
        Set-RedeSimuladaT -Sondas $Antes -Depois $Depois; Set-CacheDnsSimuladoT -Antes 12 -Depois 2; Add-RespostasR @('S')
        $x = Invoke-TesteConectividade
        [pscustomobject]@{ I = $x; Status = (Get-StatusT 'Rede (conectividade)'); Perguntas = (Get-Chamadas 'Read-Host:*'); Rodadas = @($Script:Chamadas | Where-Object { $_ -like 'Test-SondasRede:*' }) } }
    $direto = & $rodar @{ DnsNcsi = 'falhou'; HttpNcsi = 'naoresolvido'; Tcp = 'naoresolvido' } @{}
    $proxy = & $rodar @{ DnsNcsi = 'falhou'; HttpNcsi = 'okproxy'; Tcp = 'naoresolvido' } @{}
    $misto = & $rodar @{ DnsNcsi = 'falhou'; 'outlook.office365.com:443' = 'falhou'; 'login.microsoftonline.com:443' = 'naoresolvido' } @{}
    $ainda = & $rodar @{ DnsNcsi = 'falhou'; HttpNcsi = 'naoresolvido'; Tcp = 'naoresolvido' } @{ DnsNcsi = 'falhou' }
    $naoRefeitas = { param($R) @(@($R.I.Sondas) | Where-Object { $_.Tipo -in @('HttpNcsi', 'Tcp') -and $_.Estado -ceq 'Esgotado' -and $_.Nivel -ceq 'SemDado' -and $_.Texto.Contains('não refeita depois da limpeza do cache de DNS') }).Count }
    $dnsRefeito = { param($R) (@(@($R.I.Sondas) | Where-Object { $_.Tipo -eq 'DnsNcsi' -and $_.Estado -ceq 'Ok' }).Count -eq 1) -and ((@($R.Rodadas) -join '|') -ceq 'Test-SondasRede:Gateway,DnsNcsi,HttpNcsi,Tcp,Tcp|Test-SondasRede:DnsNcsi') }
    Test-TudoT ([ordered]@{
        direto = (& $dnsRefeito $direto) -and ($direto.I.Codigo -ceq 'REDE_INCONCLUSIVO') -and ($direto.Status.Resultado -ceq 'REDE_INCONCLUSIVO') -and ((& $naoRefeitas $direto) -eq 3) -and
                 $direto.I.Texto.Contains('sem resultado: HTTP do Windows') -and -not $direto.I.Texto.Contains('sem resposta (prazo')
        proxy = (& $dnsRefeito $proxy) -and ($proxy.I.Codigo -ceq 'REDE_INCONCLUSIVO') -and ($proxy.Status.Resultado -ceq 'REDE_INCONCLUSIVO') -and ((& $naoRefeitas $proxy) -eq 2)
        misto = (& $dnsRefeito $misto) -and ($misto.I.Codigo -ceq 'REDE_SERVICO_FALHOU') -and $misto.I.Texto.Contains('não conectou: outlook.office365.com:443') -and
                $misto.I.Texto.Contains('sem resultado: login.microsoftonline.com:443') -and -not $misto.I.Texto.Contains('outlook.office365.com:443; login.microsoftonline.com:443') -and ((& $naoRefeitas $misto) -eq 1)
        dnsAindaFalha = ($ainda.I.Codigo -ceq 'REDE_DNS_FALHOU') -and ($ainda.Status.Resultado -ceq 'REDE_DNS_FALHOU') -and ($ainda.Perguntas -eq 1) -and (@($ainda.Rodadas).Count -eq 2) }) `
        ('{0} | {1} | {2} | {3}' -f $direto.I.Codigo, $proxy.I.Codigo, $misto.I.Codigo, $ainda.I.Codigo) }
Test-Caso -Id 'R54' -Tipo Regressao 'Revisão: sonda SEM resultado (runspace que falhou, não executada, não refeita) não é tempo esgotado — REDE_PROXY exige que TODO alvo TCP tenha sido tentado (falha comprovada ou tempo esgotado): HTTP pelo proxy com TCP sem resultado => REDE_INCONCLUSIVO; com TCP esgotado ou falho continua REDE_PROXY; os textos do INCONCLUSIVO e do SERVICO_FALHOU separam "sem resposta (no prazo)" de "sem resultado" (aumentar o prazo só é sugerido quando houve tempo esgotado); o texto do REDE_SAIDA_BLOQUEADA concorda no plural ("o HTTP do Windows e todos os alvos TCP falharam")' {
    $semRes = Get-InterpT -Sondas @{ HttpNcsi = 'okproxy'; Tcp = 'indeterminado' }
    $mistoP = Get-InterpT -Sondas @{ HttpNcsi = 'okproxy'; 'outlook.office365.com:443' = 'esgotado'; 'login.microsoftonline.com:443' = 'indeterminado' }
    $esgot = Get-InterpT -Sondas @{ HttpNcsi = 'okproxy'; Tcp = 'esgotado' }
    $falhou = Get-InterpT -Sondas @{ HttpNcsi = 'okproxy'; 'outlook.office365.com:443' = 'esgotado'; 'login.microsoftonline.com:443' = 'falhou' }
    $iS = Get-InterpT -Sondas @{ HttpNcsi = 'indeterminado'; Tcp = 'indeterminado' }; $txtS = $iS.Texto
    $txtM = (Get-InterpT -Sondas @{ DnsNcsi = 'esgotado'; HttpNcsi = 'indeterminado' }).Texto
    $iT = Get-InterpT -Sondas @{ HttpNcsi = 'esgotado'; Tcp = 'esgotado' }; $txtT = $iT.Texto
    $serv = Get-InterpT -Sondas @{ 'outlook.office365.com:443' = 'falhou'; 'login.microsoftonline.com:443' = 'indeterminado' }
    $saida = Get-InterpT -Sondas @{ HttpNcsi = 'falhou'; Tcp = 'falhou' }; $saidaSemAlvos = Get-InterpT -Sondas @{ HttpNcsi = 'falhou' } -Cfg @{ AlvosConectividade = @() }
    Test-TudoT ([ordered]@{ proxySemResultado = ($semRes.Codigo -ceq 'REDE_INCONCLUSIVO') -and ($mistoP.Codigo -ceq 'REDE_INCONCLUSIVO')
        proxyTentado = ($esgot.Codigo -ceq 'REDE_PROXY') -and ($falhou.Codigo -ceq 'REDE_PROXY')
        textoSemResultado = $txtS.StartsWith('Sondas sem resultado: HTTP do Windows') -and -not $txtS.Contains('prazo de') -and $txtS.Contains('sem resultado não prova falha nem sucesso') -and
                            -not $iS.ProximoPasso.Contains('TimeoutConectividadeSegundos') -and $iT.ProximoPasso.Contains('TimeoutConectividadeSegundos')
        textoMisto = $txtM.Contains('sem resposta (prazo de 3 s): DNS do Windows dns.msftncsi.com') -and $txtM.Contains('sem resultado: HTTP do Windows') -and -not $txtM.Contains('dns.msftncsi.com; HTTP')
        textoSoTempo = $txtT.StartsWith('Sondas sem resposta (prazo de 3 s): HTTP do Windows') -and $txtT.Contains('Tempo esgotado não prova falha nem sucesso') -and -not $txtT.Contains('sem resultado')
        servico = ($serv.Codigo -ceq 'REDE_SERVICO_FALHOU') -and $serv.Texto.Contains('não conectou: outlook.office365.com:443') -and $serv.Texto.Contains('sem resultado: login.microsoftonline.com:443') -and -not $serv.Texto.Contains('sem resposta no prazo')
        textoSaida = ($saida.Codigo -ceq 'REDE_SAIDA_BLOQUEADA') -and $saida.Texto.Contains('o HTTP do Windows e todos os alvos TCP falharam:') -and
                     ($saidaSemAlvos.Codigo -ceq 'REDE_SAIDA_BLOQUEADA') -and $saidaSemAlvos.Texto.Contains('o HTTP do Windows falhou:') }) `
        ('{0} | {1} | {2}' -f $semRes.Codigo, $txtS, $serv.Texto) }
Test-Caso -Id 'R55' -Tipo Regressao 'Revisão: endereço malformado em AlvosConectividade é alvo INVÁLIDO (AVISO e ignorado), não sonda a outro destino — o .NET leria "192.168.001.010" como 192.168.1.8, "010.0.0.1" como 8.0.0.1, "1.2.3" como 1.2.0.3, "123" como 0.0.0.123, "0x7f000001" como 127.0.0.1 e "[1]" como 0.0.0.1; "10.0.0.300", "[:]" e "[2001:db8::1::2]" iriam ao DNS. Entre colchetes só IPv6; nome só de algarismos e pontos (ou que o .NET leria como endereço) só como IPv4 canônico; IPv6, IPv4 canônico e nomes comuns (até com algarismos, como 1e100.net) continuam valendo' {
    $ruins = @('[1]:443', '[1.2.3.4]:443', '[:]:443', '[2001:db8::1::2]:443', '010.0.0.1:443', '192.168.001.010:443', '1.2.3:443', '123:443', '0x7f000001:443', '10.0.0.300:443')
    $bons = @('[::1]:443', '[2001:db8::1]:8443', '[::ffff:192.0.2.1]:443', '192.168.0.1:443', '10.0.0.1:443', '1e100.net:443', 'host-1.example.com:8443')
    $c = Get-DefaultConfig; $c['AlvosConectividade'] = @($ruins + $bons)
    $erro = $null; $pl = $null
    try { $pl = Get-PlanoConectividade -Inventario (Get-InvT 'Ethernet') -Configuracao $c } catch { $erro = $_.Exception.Message }
    $tcp = @(if ($pl) { @($pl.Sondas) | Where-Object { $_.Tipo -eq 'Tcp' } })
    Test-TudoT ([ordered]@{ semErro = (-not $erro) -and ($null -ne $pl)
        invalidos = ((@(if ($pl) { $pl.AlvosInvalidos }) -join '|') -ceq ($ruins -join '|'))
        validos = ((@($tcp | ForEach-Object { $_.Alvo }) -join '|') -ceq ($bons -join '|'))
        nomes = ((@($tcp | ForEach-Object { $_.NomeHost }) -join '|') -ceq '::1|2001:db8::1|::ffff:192.0.2.1|192.168.0.1|10.0.0.1|1e100.net|host-1.example.com') }) `
        ('{0} inválidos: {1} / válidos: {2}' -f $erro, (@(if ($pl) { $pl.AlvosInvalidos }) -join ' '), (@($tcp | ForEach-Object { $_.Alvo }) -join ' ')).Trim() }
}

Reset-TodosMocks
$codigoSaidaRede = Write-ResumoSuite -ArquivoResultado $ArquivoResultado
Remove-SandboxTmp   # a sandbox da suíte não fica no TEMP de quem roda os testes
exit $codigoSaidaRede
