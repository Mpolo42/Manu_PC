# Manutenção Windows Unificada — módulo ManutencaoWindows
# 25-Rede
# 7.3.6 — novo: opção [15] Rede do menu Técnico — coleta, decisões puras e as sondas; carregado
# pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é executado ao
# carregar. A ação (cache de DNS), a orquestração e os renderizadores ficam em 25b-Rede-Acoes-Tela;
# o laço do submenu (Show-MenuRede) fica na 14e-Menus, ao lado de Show-MenuPoliticas.
# 8.0.0 — divisão por tamanho (partes com até 600 linhas): 1 função(ões) foram para 25c-Rede-Interpretacao.ps1, com o mesmo texto.

# =============================================================================
#  SEÇÃO 25 — REDE (7.3.6)
#  Três camadas, como a tela principal:
#    COLETA ..... Read-InventarioRede (.NET NetworkInterface, leitura local), Read-WifiAtual
#                 (netsh wlan show interfaces) e Test-SondasRede (tráfego de LEITURA: ICMP ao
#                 gateway, DNS e HTTP do NCSI do Windows, TCP aos alvos do config.json). Só
#                 elas tocam o Windows; nenhuma altera nada.
#    DECISÃO .... ConvertTo-InventarioRede, ConvertFrom-SaidaNetshWlan, Get-PlanoConectividade,
#                 Get-BlocoSondaRede e Get-InterpretacaoConectividade: PURAS (a interpretação
#                 fica, desde a 8.0.0, na 25c-Rede-Interpretacao, dividida em funções menores).
#    AÇÃO ....... Clear-CacheDns (25b), a ÚNICA que altera o sistema.
#  Privacidade: MAC, SSID e nomes de placas ficam só na TELA e no log LOCAL (nível INFO). O
#  relatório JSON — que a telemetria envia sem mascarar esses dados — recebe só texto genérico:
#  Set-StatusModulo (Evidencias, Motivo, Resultado) e os AVISO/ERRO do log. Nenhum nome do
#  cache de DNS é lido.
# =============================================================================

# Nomes dos módulos da opção 15 no relatório (Set-StatusModulo, Register-Solicitacao, Invoke-ComProtecao)
$Script:NomesModuloRede = @{ Inventario = 'Rede (inventário)'; Conectividade = 'Rede (conectividade)'; CacheDns = 'Rede (cache DNS)' }

function Read-InventarioRede {
    <#
      EFEITO (leitura LOCAL; 7.3.6): todas as interfaces pela API .NET
      ([Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) — nenhum pacote é
      enviado e nada é alterado. Por interface: Id, nome, descrição, tipo BRUTO, estado,
      velocidade, MAC, IPv4 com prefixo, IPv6 (todos os unicast; o global é separado pela decisão
      pura), gateways, DNS, DHCP IPv4 e sufixo DNS. Propriedade ilegível fica vazia e a interface
      continua na lista, com Erro. Falha da enumeração => Consultado=$false com Erro (nunca
      "nenhuma placa"). Classificação e ordem: ConvertTo-InventarioRede (pura).
    #>
    try { $todas = @([System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) }
    catch { return [pscustomobject]@{ Consultado = $false; Erro = $_.Exception.Message; Interfaces = @() } }
    $lista = New-Object System.Collections.ArrayList
    foreach ($ni in $todas) {
        $erros = New-Object System.Collections.ArrayList
        $o = [ordered]@{ Id = ''; Nome = ''; Descricao = ''; TipoBruto = ''; Estado = ''; VelocidadeBps = [long]-1; Mac = ''; IPv4 = @(); IPv6 = @()
                         Gateways = @(); Dns = @(); DhcpIPv4 = $null; SufixoDns = ''; Erro = $null }
        try { $o.Id = "$($ni.Id)"; $o.Nome = "$($ni.Name)"; $o.Descricao = "$($ni.Description)"; $o.TipoBruto = "$($ni.NetworkInterfaceType)"; $o.Estado = "$($ni.OperationalStatus)" }
        catch { [void]$erros.Add('identificação: ' + $_.Exception.Message) }
        try { $o.VelocidadeBps = [long]$ni.Speed } catch { <# adaptador sem velocidade informada (desconectado ou virtual): fica sem velocidade #> }
        try { $b = @($ni.GetPhysicalAddress().GetAddressBytes()); if ($b.Count) { $o.Mac = (@($b | ForEach-Object { $_.ToString('X2') }) -join '-') } } catch { <# adaptador sem endereço físico: fica sem MAC #> }
        $ip = $null
        try { $ip = $ni.GetIPProperties() } catch { [void]$erros.Add('propriedades IP: ' + $_.Exception.Message) }
        if ($ip) {
            try {
                $l4 = New-Object System.Collections.ArrayList; $l6 = New-Object System.Collections.ArrayList
                foreach ($ua in @($ip.UnicastAddresses)) {
                    $a = $ua.Address; $fam = "$($a.AddressFamily)"
                    if ($fam -eq 'InterNetwork') { $pl = $null; try { $pl = [int]$ua.PrefixLength } catch { <# prefixo ilegível: mostra só o endereço #> }; [void]$l4.Add($(if ($null -ne $pl) { '{0}/{1}' -f $a, $pl } else { "$a" })) }
                    elseif ($fam -eq 'InterNetworkV6') { [void]$l6.Add("$a") }
                }
                $o.IPv4 = @($l4); $o.IPv6 = @($l6)
                $o.Gateways = @(@($ip.GatewayAddresses) | Where-Object { $_ -and $_.Address -and "$($_.Address)" -notin @('0.0.0.0', '::') } | ForEach-Object { "$($_.Address)" })
                $o.Dns = @(@($ip.DnsAddresses) | Where-Object { $_ } | ForEach-Object { "$_" })
                $o.SufixoDns = "$($ip.DnsSuffix)"
            } catch { [void]$erros.Add('endereços: ' + $_.Exception.Message) }
            try { $o.DhcpIPv4 = [bool]$ip.GetIPv4Properties().IsDhcpEnabled } catch { <# interface sem IPv4: lança (não é erro); o DHCP fica sem valor #> }
        }
        if ($erros.Count) { $o.Erro = (@($erros) -join '; ') }
        [void]$lista.Add([pscustomobject]$o)
    }
    return [pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = @($lista) }
}

function Get-ServidoresDnsUnicos {
    <#
      PURA (8.0.0, B4; extraída de ConvertTo-InventarioRede): os servidores DNS de uma placa, sem espaços nas pontas e
      sem repetição (o mesmo servidor listado uma vez por família ou por leitura aparece uma vez, sem diferenciar
      maiúsculas), na ordem em que vieram; os fec0:0:0:ffff:: (padrão obsoleto do IPv6) ficam de fora.
    #>
    param([object[]]$Dns = @())
    $vistos = @{}; $saida = New-Object System.Collections.ArrayList
    foreach ($d in @(@($Dns) | Where-Object { "$_" -and -not "$_".StartsWith('fec0:0:0:ffff::') } | ForEach-Object { "$_".Trim() })) {
        $k = $d.ToLowerInvariant(); if ($vistos.ContainsKey($k)) { continue }
        $vistos[$k] = $true; [void]$saida.Add($d)
    }
    return @($saida)
}

function ConvertTo-InventarioRede {
    <#
      PURA (7.3.6): inventário bruto (Read-InventarioRede) -> interfaces classificadas e
      ordenadas, a principal e o resumo. Tipo, na ordem: VPN (PPP ou descrição de VPN: TAP,
      WireGuard, Fortinet, AnyConnect, GlobalProtect, OpenVPN…); Virtual (vEthernet, Hyper-V
      Virtual, VMware, VirtualBox, WSL, Docker, Wi-Fi Direct, adaptador de loopback); Outro
      (Bluetooth e os tipos que não são Ethernet nem Wi-Fi: banda larga móvel etc.); Wi-Fi;
      Ethernet. A placa de uma VM ("Microsoft Hyper-V Network Adapter", vmxnet3) é a placa REAL
      dela: Ethernet. Física = Ethernet, Wi-Fi ou Outro. Loopback e túnel (isatap, teredo) ficam
      FORA da lista (contados em Excluidas). IPv6Global = os endereços de 2000::/3 (na forma
      canônica, o 1º grupo tem 4 dígitos e começa por 2 ou 3). Marca APIPA (todo IPv4 em
      169.254/16) e "sem gateway". Ordem: físicas conectadas, VPN conectadas, virtuais
      conectadas, desconectadas (com gateway antes; depois o nome). Principal: a 1ª conectada COM
      gateway (o vEthernet de um comutador externo do Hyper-V leva a configuração da placa
      física); sem nenhuma, a 1ª física conectada com endereço, senão a 1ª física conectada.
      Resumo: Total, Conectadas, FisicasConectadas, ComGateway, Apipa, ServidoresDns (das
      conectadas, sem repetir; os "fec0:0:0:ffff::" de reserva do Windows saem) e Situacao:
      REDE_SEM_INTERFACE, REDE_APIPA, REDE_SEM_GATEWAY (os três primeiros códigos da
      interpretação) ou REDE_LOCAL_OK. Inventário não consultado: Consultado=$false e Situacao
      $null (nunca "sem interface"). Revisão 7.3.6: a interface com leitura INCOMPLETA (Erro de
      Read-InventarioRede) fica na lista com Erro e conta em Resumo.ComErro; havendo alguma que
      possa ter a rede (conectada, ou com o estado não lido), falha local não é afirmada
      (Situacao $null: a leitura incompleta não prova falha); a desconectada com erro só nas
      propriedades IP não muda a situação. Nome, descrição, sufixo DNS (vem do DHCP) e Erro sem
      caracteres de controle (trocados por "?").
    #>
    param($Bruto)
    $vazio = [pscustomobject]@{ Total = 0; Conectadas = 0; FisicasConectadas = 0; ComGateway = 0; Apipa = 0; ServidoresDns = @(); ComErro = 0; Situacao = $null }
    if (-not $Bruto -or $Bruto.Consultado -ne $true) {
        return [pscustomobject]@{ Consultado = $false; Erro = $(if ($Bruto -and $Bruto.Erro) { "$($Bruto.Erro)" -replace '\p{Cc}', '?' } else { 'inventário ausente' }); Interfaces = @(); Excluidas = 0; Principal = $null; Resumo = $vazio }
    }
    $rxVpn = 'TAP-Win|\bTAP\b|WireGuard|Wintun|Fortinet|FortiClient|AnyConnect|Cisco.*VPN|GlobalProtect|PANGP|OpenVPN|Juniper|Pulse Secure|Ivanti|SonicWall|NordLynx|Tailscale|ZeroTier|Check Point|Zscaler|\bVPN\b'
    $rxVirtual = 'Hyper-V Virtual|VMware Virtual|VMware Network Adapter|VMnet|VirtualBox|\bWSL\b|Docker|Loopback Adapter|Wi-Fi Direct|Hosted Network'
    $eth = @('Ethernet', 'Ethernet3Megabit', 'FastEthernetT', 'FastEthernetFx', 'GigabitEthernet')
    $lista = New-Object System.Collections.ArrayList; $excl = 0
    foreach ($i in @($Bruto.Interfaces)) {
        if (-not $i) { continue }
        $tb = "$($i.TipoBruto)"; $txt = '{0} {1}' -f $i.Nome, $i.Descricao
        if ($tb -in @('Loopback', 'Tunnel') -or $txt -match 'isatap|teredo') { $excl++; continue }
        $tipo = if ($tb -eq 'Ppp' -or $txt -match $rxVpn) { 'VPN' } elseif ("$($i.Nome)" -match '^vEthernet' -or $txt -match $rxVirtual) { 'Virtual' }
                elseif ($txt -match 'Bluetooth') { 'Outro' } elseif ($tb -eq 'Wireless80211') { 'Wi-Fi' } elseif ($tb -in $eth) { 'Ethernet' } else { 'Outro' }
        $v4 = @(@($i.IPv4) | Where-Object { "$_" } | ForEach-Object { "$_" })
        $gw = @(@($i.Gateways) | Where-Object { "$_" } | ForEach-Object { "$_" })
        $gw = @(@($gw | Where-Object { -not "$_".Contains(':') }) + @($gw | Where-Object { "$_".Contains(':') }))   # IPv4 antes
        $dns = @(Get-ServidoresDnsUnicos -Dns $i.Dns)   # 8.0.0 (B4): o mesmo servidor DNS aparece uma vez, na ordem
        [void]$lista.Add([pscustomobject]@{
            Id = "$($i.Id)"; Nome = ("$($i.Nome)" -replace '\p{Cc}', '?'); Descricao = ("$($i.Descricao)" -replace '\p{Cc}', '?'); Tipo = $tipo; TipoBruto = $tb; Estado = "$($i.Estado)"; Conectada = ("$($i.Estado)" -eq 'Up')
            Fisica = ($tipo -in @('Ethernet', 'Wi-Fi', 'Outro')); VelocidadeBps = $i.VelocidadeBps; Mac = "$($i.Mac)"; IPv4 = $v4
            Apipa = (($v4.Count -gt 0) -and (@($v4 | Where-Object { -not "$_".StartsWith('169.254.') }).Count -eq 0))
            IPv6Global = @(@($i.IPv6) | Where-Object { "$_" -match '^[23][0-9A-Fa-f]{3}:' } | ForEach-Object { "$_" }); Gateways = $gw; TemGateway = ($gw.Count -gt 0)
            Dns = $dns
            Dhcp = $i.DhcpIPv4; SufixoDns = ("$($i.SufixoDns)" -replace '\p{Cc}', '?'); Erro = $(if ("$($i.Erro)") { "$($i.Erro)" -replace '\p{Cc}', '?' } else { $null }) })
    }
    $ord = @($lista | Sort-Object @{ Expression = { if ($_.Conectada -and $_.Fisica) { 0 } elseif ($_.Conectada -and $_.Tipo -eq 'VPN') { 1 } elseif ($_.Conectada) { 2 } else { 3 } } },
                                  @{ Expression = { -not $_.TemGateway } }, @{ Expression = { $_.Nome } })
    $con = @($ord | Where-Object { $_.Conectada })
    $principal = @($con | Where-Object { $_.TemGateway }) | Select-Object -First 1
    if (-not $principal) { $principal = @($con | Where-Object { $_.Fisica -and (@($_.IPv4).Count -or @($_.IPv6Global).Count) }) | Select-Object -First 1 }
    if (-not $principal) { $principal = @($con | Where-Object { $_.Fisica }) | Select-Object -First 1 }
    $dnsU = @(); foreach ($x in $con) { foreach ($d in @($x.Dns)) { if ($dnsU -notcontains $d) { $dnsU += $d } } }
    $fis = @($con | Where-Object { $_.Fisica }).Count
    $sit = if ($fis -eq 0) { 'REDE_SEM_INTERFACE' } elseif ($principal.Apipa) { 'REDE_APIPA' } elseif (-not $principal.TemGateway) { 'REDE_SEM_GATEWAY' } else { 'REDE_LOCAL_OK' }
    $comErro = @($ord | Where-Object { $_.Erro }).Count
    # revisão: a interface lida pela metade que PODE ter a rede (conectada, ou com o estado não lido) impede afirmar a falha
    # local; a desconectada (estado lido) com erro só nas propriedades IP não muda a situação
    $duvida = @($ord | Where-Object { $_.Erro -and ($_.Conectada -or -not $_.Estado) }).Count
    if ($duvida -and $sit -ne 'REDE_LOCAL_OK') { $sit = $null }
    $resumo = [pscustomobject]@{ Total = $ord.Count; Conectadas = $con.Count; FisicasConectadas = $fis; ComGateway = @($con | Where-Object { $_.TemGateway }).Count
                                 Apipa = @($con | Where-Object { $_.Apipa }).Count; ServidoresDns = @($dnsU); ComErro = $comErro; Situacao = $sit }
    return [pscustomobject]@{ Consultado = $true; Erro = $null; Interfaces = $ord; Excluidas = $excl; Principal = $principal; Resumo = $resumo }
}

function Read-WifiAtual {
    <#
      EFEITO (leitura; 7.3.6): "netsh wlan show interfaces" por Invoke-NativeCommand (a página
      OEM é tratada lá) -> ConvertFrom-SaidaNetshWlan. Não conecta, não desconecta e não lê
      perfis nem senhas.
    #>
    $r = Invoke-NativeCommand -Arquivo 'netsh.exe' -Argumentos @('wlan', 'show', 'interfaces')
    $cod = if ($null -ne $r.Codigo) { [int]$r.Codigo } else { -1 }
    return (ConvertFrom-SaidaNetshWlan -Linhas @($r.Linhas) -Codigo $cod -ErroInicializacao "$($r.ErroInicializacao)")
}

function ConvertFrom-SaidaNetshWlan {
    <#
      PURA (7.3.6): saída de "netsh wlan show interfaces" -> estado do Wi-Fi SEM depender do
      idioma do Windows. Interfaces = linhas "GUID : <guid>" (cada bloco vai até o próximo GUID);
      SSID = a linha cujo rótulo é EXATAMENTE "SSID" (nunca "BSSID", "AP BSSID" nem "BSSID do
      AP"; o valor pode ter ":"); sinal = o 1º valor "NN%" do bloco; permissão de localização
      (Windows 11 24H2+) = a saída contém ms-settings:privacy-location. Um bloco está conectado
      quando tem a linha SSID (o netsh só a escreve com rede). Estados: Conectado, Desconectado,
      SemInterface (nenhum GUID e retorno 0), SemPermissao, Falhou (erro ao iniciar o netsh, ou
      retorno diferente de 0 sem nenhum GUID, com a 1ª linha da saída). BSSID e endereço físico
      NUNCA são guardados; o SSID fica no objeto só para a tela e o log local. Revisão 7.3.6: SSID
      e Erro sem caracteres de controle (trocados por "?"): o nome da rede vem do ponto de acesso.
    #>
    param([string[]]$Linhas = @(), [int]$Codigo = 0, [string]$ErroInicializacao = '')
    $mk = { param([string]$E, [int]$N, $Redes, $Erro)
        $c = @(@($Redes) | Where-Object { $_.Conectada }) | Select-Object -First 1
        [pscustomobject]@{ Estado = $E; Interfaces = $N; Ssid = $(if ($c) { $c.Ssid } else { $null }); SinalPct = $(if ($c) { $c.SinalPct } else { $null })
                           Erro = $(if ($Erro) { "$Erro" -replace '\p{Cc}', '?' } else { $Erro }); Redes = @($Redes) } }
    if ($ErroInicializacao) { return (& $mk 'Falhou' 0 @() $ErroInicializacao) }
    $ls = @(@($Linhas) | ForEach-Object { "$_" })
    $blocos = New-Object System.Collections.ArrayList; $atual = $null
    foreach ($l in $ls) {
        if ($l -notmatch '^\s*(?<r>[^:]+?)\s*:\s*(?<v>.*?)\s*$') { continue }
        $rot = $Matches['r']; $val = $Matches['v']
        if ($rot -ceq 'GUID' -and $val -match '^\{?[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\}?$') {
            $atual = [pscustomobject]@{ Guid = $val; Conectada = $false; Ssid = $null; SinalPct = $null }; [void]$blocos.Add($atual); continue }
        if (-not $atual) { continue }
        if ($rot -ceq 'SSID') { if (-not $atual.Conectada) { $atual.Conectada = $true; $atual.Ssid = $val -replace '\p{Cc}', '?' }; continue }
        if ($null -eq $atual.SinalPct -and $val -match '^(?<p>\d{1,3})\s*%$') { $atual.SinalPct = [int]$Matches['p'] }
    }
    if ((@($ls) -join "`n").Contains('ms-settings:privacy-location')) { return (& $mk 'SemPermissao' $blocos.Count @() $null) }
    if ($blocos.Count -eq 0) {
        if ($Codigo -eq 0) { return (& $mk 'SemInterface' 0 @() $null) }
        $msg = @($ls | ForEach-Object { $_.Trim() } | Where-Object { $_ }) | Select-Object -First 1
        if (-not $msg) { $msg = 'netsh retornou {0}' -f $Codigo } elseif ($msg.Length -gt 160) { $msg = $msg.Substring(0, 160) }
        return (& $mk 'Falhou' 0 @() $msg)
    }
    $estado = if (@($blocos | Where-Object { $_.Conectada }).Count) { 'Conectado' } else { 'Desconectado' }
    return (& $mk $estado $blocos.Count @($blocos) $null)
}

function Get-PlanoConectividade {
    <#
      PURA (7.3.6): inventário (ConvertTo-InventarioRede) + configuração -> as SONDAS do teste,
      na ordem, sem executar nenhuma:
        Gateway   ICMP ao 1º gateway da interface principal (IPv4 antes) — só INFORMATIVA
                  (Decide=$false: muitos roteadores não respondem a ping); sem gateway, não entra;
        DnsNcsi   resolver dns.msftncsi.com (o NCSI do Windows); esperado 131.107.255.255
                  (EsperadoIPv6 fd3e:4f5a:5b81::1, a resposta do NCSI em IPv6, também vale);
        HttpNcsi  GET http://www.msftconnecttest.com/connecttest.txt pelo proxy do sistema;
                  esperado "Microsoft Connect Test";
        Tcp       um por "host:porta" VÁLIDO de AlvosConectividade (sem repetição, sem diferenciar
                  maiúsculas; "[IPv6]:porta" aceito).
      TestarConectividadeExterna=false: só o Gateway. Entradas inválidas (sem porta, porta fora de
      1–65535 ou com algarismo que não seja 0–9, nome com caractere inválido; revisão: endereço
      malformado — entre colchetes só IPv6; nome só de algarismos e pontos, ou que o .NET leria
      como endereço, só como IPv4 canônico, sem zero à esquerda) vão para AlvosInvalidos, à parte
      (quem executa avisa e ignora); nenhuma entrada faz o plano lançar.
      TimeoutSeg = TimeoutConectividadeSegundos, limitado a 1–30. Chave ausente = o padrão do
      esquema.
    #>
    param($Inventario, $Configuracao)
    $ler = { param([string]$K) if ($Configuracao -and $null -ne $Configuracao.$K) { return $Configuracao.$K }; if ($Script:Schema -and $Script:Schema.Contains($K)) { return $Script:Schema[$K].Padrao }; return $null }
    $e = & $ler 'TestarConectividadeExterna'; $ext = if ($null -eq $e) { $true } else { [bool]$e }
    $tv = & $ler 'TimeoutConectividadeSegundos'; $to = if ($null -eq $tv) { 3 } else { [Math]::Min(30, [Math]::Max(1, [int]$tv)) }
    $nova = { param($T, $Rot, $Alvo, $Esp = $null, $Nome = $null, $Porta = $null, [bool]$Decide = $true, $EspV6 = $null)
        [pscustomobject]@{ Tipo = $T; Rotulo = $Rot; Alvo = $Alvo; NomeHost = $Nome; Porta = $Porta; Esperado = $Esp; EsperadoIPv6 = $EspV6; Decide = $Decide } }
    $sondas = New-Object System.Collections.ArrayList; $invalidos = New-Object System.Collections.ArrayList
    $p = if ($Inventario) { $Inventario.Principal } else { $null }
    if ($p -and @($p.Gateways).Count) { $g = "$(@($p.Gateways)[0])"; [void]$sondas.Add((& $nova 'Gateway' 'Gateway' $g $null $g $null $false)) }
    if ($ext) {
        [void]$sondas.Add((& $nova 'DnsNcsi' 'DNS do Windows' 'dns.msftncsi.com' '131.107.255.255' 'dns.msftncsi.com' $null $true 'fd3e:4f5a:5b81::1'))
        [void]$sondas.Add((& $nova 'HttpNcsi' 'HTTP do Windows' 'http://www.msftconnecttest.com/connecttest.txt' 'Microsoft Connect Test' 'www.msftconnecttest.com' 80))
        $vistos = @()
        $rxV4 = '^(?:(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])\.){3}(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])$'   # IPv4 canônico, sem zero à esquerda
        foreach ($a in @(& $ler 'AlvosConectividade')) {
            $t = "$a".Trim(); $h = $null; $po = 0
            # revisão: porta com [0-9], não \d — \d aceita algarismos Unicode (arábicos, de largura total) e o [int] lançaria
            if ($t -match '^\[(?<h>[0-9A-Fa-f:\.]+)\]:(?<p>[0-9]{1,5})$') { $h = $Matches['h']; $po = [int]$Matches['p']
                # revisão: entre colchetes, só IPv6 de verdade ("[1]" o .NET leria como 0.0.0.1)
                $ip6 = $h -as [ipaddress]; if (-not $ip6 -or "$($ip6.AddressFamily)" -ne 'InterNetworkV6') { $h = $null } }
            elseif ($t -match '^(?<h>[A-Za-z0-9](?:[A-Za-z0-9\-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9\-]{0,61}[A-Za-z0-9])?)*):(?<p>[0-9]{1,5})$') { $h = $Matches['h']; $po = [int]$Matches['p']
                # revisão: o .NET lê "192.168.001.010" como 192.168.1.8 (octal), "1.2.3" como 1.2.0.3, "0x7f000001" como 127.0.0.1 e
                # manda "10.0.0.300" ao DNS: nome só de algarismos e pontos, ou que o .NET leria como endereço, só como IPv4 canônico
                if (($h -match '^[0-9.]+$' -or $null -ne ($h -as [ipaddress])) -and $h -notmatch $rxV4) { $h = $null } }
            if (-not $h -or $po -lt 1 -or $po -gt 65535 -or $h.Length -gt 253) { [void]$invalidos.Add($(if ($t) { $t } else { '(vazio)' })); continue }
            $k = $t.ToLowerInvariant(); if ($vistos -contains $k) { continue }; $vistos += $k
            [void]$sondas.Add((& $nova 'Tcp' 'TCP' $t $null $h $po))
        }
    }
    return [pscustomobject]@{ Externos = $ext; TimeoutSeg = $to; Sondas = @($sondas); AlvosInvalidos = @($invalidos) }
}

function Get-BlocoSondaRede {
    <#
      PURA (7.3.6): devolve o bloco AUTÔNOMO que executa UMA sonda do plano só com .NET (Ping,
      Dns, TcpClient, HttpWebRequest) — nenhuma função do módulo e nenhuma variável $Script:,
      porque roda em runspace próprio (Invoke-ComTempoLimite ou ForEach-Object -Parallel).
      Recebe (sonda, prazo em segundos; o prazo vale para a sonda inteira) e devolve UM objeto
      {Sucesso, Detalhe, Enderecos, DuracaoMs, Erro, ErroTipo}; ErroTipo: Timeout, NaoResolvido,
      Recusado ou Outro. Sucesso = houve RESPOSTA (o ping respondeu, o nome resolveu, o HTTP
      respondeu, o TCP conectou); comparar com o esperado é da interpretação. DNS: Enderecos =
      os endereços resolvidos. HTTP: Detalhe = o conteúdo (espaços normalizados, caracteres de
      controle trocados por "?", até 64 caracteres) com HTTP 200, senão "HTTP <código>"; Enderecos = o proxy usado (vazio =
      direto); sem redirecionamento automático; credenciais padrão só para o proxy do sistema.
      TCP: o nome é resolvido no prazo (IPv4 antes) e Enderecos = o endereço tentado. Somente
      leitura: nada é gravado nem alterado.
    #>
    return {
        param($Sonda, $TimeoutSeg)
        # sem trocar $ErrorActionPreference (convenção da 7.12.0, N1.13): o try/catch abaixo captura as exceções do .NET e o erro do New-Object nos dois motores
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $ms = 1000 * [Math]::Max(1, [int]$TimeoutSeg)
        $r = [ordered]@{ Sucesso = $false; Detalhe = ''; Enderecos = @(); DuracaoMs = 0; Erro = $null; ErroTipo = $null }
        $resta = { [int][Math]::Max(1, $ms - $sw.ElapsedMilliseconds) }
        # a causa decide o tipo: percorre as exceções internas até achar uma que classifique
        $classe = { param($E)
            $x = $E; $tipo = 'Outro'
            while ($x) {
                $n = $x.GetType().FullName
                if ($n -in @('System.TimeoutException', 'System.Threading.Tasks.TaskCanceledException', 'System.OperationCanceledException')) { $tipo = 'Timeout'; break }
                if ($n -eq 'System.Net.Sockets.SocketException') {
                    $c = "$($x.SocketErrorCode)"
                    $tipo = if ($c -in @('HostNotFound', 'NoData', 'TryAgain')) { 'NaoResolvido' } elseif ($c -eq 'ConnectionRefused') { 'Recusado' } elseif ($c -eq 'TimedOut') { 'Timeout' } else { 'Outro' }
                    break
                }
                if ($n -eq 'System.Net.WebException') {
                    $s = "$($x.Status)"
                    if ($s -in @('NameResolutionFailure', 'ProxyNameResolutionFailure')) { $tipo = 'NaoResolvido'; break }
                    if ($s -eq 'Timeout') { $tipo = 'Timeout'; break }
                }
                $x = $x.InnerException
            }
            $tipo }
        $resolver = { param($Nome)
            $ar = [System.Net.Dns]::BeginGetHostAddresses("$Nome", $null, $null)
            if (-not $ar.AsyncWaitHandle.WaitOne((& $resta))) { return $null }
            , @([System.Net.Dns]::EndGetHostAddresses($ar)) }
        try {
            switch ("$($Sonda.Tipo)") {
                'Gateway' {
                    $p = New-Object System.Net.NetworkInformation.Ping
                    try { $resp = $p.Send("$($Sonda.Alvo)", (& $resta)) } finally { $p.Dispose() }
                    $st = "$($resp.Status)"
                    if ($st -eq 'Success') { $r.Sucesso = $true; $r.Enderecos = @("$($resp.Address)"); $r.Detalhe = ('respondeu em {0} ms' -f $resp.RoundtripTime) }
                    elseif ($st -eq 'TimedOut') { $r.ErroTipo = 'Timeout'; $r.Erro = 'sem resposta no prazo' }
                    else { $r.ErroTipo = 'Outro'; $r.Erro = $st }
                }
                'DnsNcsi' {
                    $ips = & $resolver $Sonda.Alvo
                    if ($null -eq $ips) { $r.ErroTipo = 'Timeout'; $r.Erro = 'a resolução do nome não terminou no prazo' }
                    elseif (@($ips).Count -eq 0) { $r.ErroTipo = 'NaoResolvido'; $r.Erro = 'nenhum endereço' }
                    else { $r.Sucesso = $true; $r.Enderecos = @(foreach ($a in @($ips)) { "$a" }); $r.Detalhe = ('{0} endereço(s)' -f @($ips).Count) }
                }
                'HttpNcsi' {
                    $u = New-Object System.Uri("$($Sonda.Alvo)")
                    $req = [System.Net.WebRequest]::Create($u)
                    $req.Method = 'GET'; $req.Timeout = (& $resta); $req.ReadWriteTimeout = (& $resta); $req.AllowAutoRedirect = $false; $req.KeepAlive = $false
                    $px = [System.Net.WebRequest]::GetSystemWebProxy()
                    if ($px) {
                        $px.Credentials = [System.Net.CredentialCache]::DefaultCredentials; $req.Proxy = $px
                        if (-not $px.IsBypassed($u)) { $pu = $px.GetProxy($u); if ($pu -and "$($pu.Authority)" -ne "$($u.Authority)") { $r.Enderecos = @("$($pu.Authority)") } }
                    }
                    $resp = $null
                    # resposta de erro HTTP (302 do portal, 407 do proxy...) também é RESPOSTA: vem na WebException
                    try { $resp = $req.GetResponse() }
                    catch {
                        $x = $_.Exception; $we = $null
                        while ($x) { if ($x -is [System.Net.WebException]) { $we = $x; break }; $x = $x.InnerException }
                        if ($we -and $we.Response) { $resp = $we.Response } else { throw }
                    }
                    $cod = 0; $txt = ''
                    try {
                        $cod = [int]$resp.StatusCode
                        if ($cod -eq 200) {
                            $sr = New-Object System.IO.StreamReader($resp.GetResponseStream())
                            try { $buf = New-Object char[] 256; $n = $sr.Read($buf, 0, 256); if ($n -gt 0) { $txt = [string]::new($buf, 0, $n) } } finally { $sr.Dispose() }
                        }
                    } finally { $resp.Close() }
                    $r.Sucesso = $true
                    $t = (($txt -replace '\s+', ' ') -replace '\p{Cc}', '?').Trim(); if ($t.Length -gt 64) { $t = $t.Substring(0, 64) }
                    $r.Detalhe = if ($cod -eq 200) { $t } else { 'HTTP {0}' -f $cod }
                }
                'Tcp' {
                    $ips = & $resolver $Sonda.NomeHost
                    if ($null -eq $ips) { $r.ErroTipo = 'Timeout'; $r.Erro = 'a resolução do nome não terminou no prazo' }
                    else {
                        $ip = $null; foreach ($a in @($ips)) { if ("$($a.AddressFamily)" -eq 'InterNetwork') { $ip = $a; break } }
                        if (-not $ip -and @($ips).Count) { $ip = @($ips)[0] }
                        if (-not $ip) { $r.ErroTipo = 'NaoResolvido'; $r.Erro = 'nenhum endereço' }
                        else {
                            $r.Enderecos = @("$ip")
                            $c = New-Object System.Net.Sockets.TcpClient($ip.AddressFamily)
                            try {
                                $ac = $c.BeginConnect($ip, [int]$Sonda.Porta, $null, $null)
                                if (-not $ac.AsyncWaitHandle.WaitOne((& $resta))) { $r.ErroTipo = 'Timeout'; $r.Erro = 'a conexão não terminou no prazo' }
                                else { $c.EndConnect($ac); $r.Sucesso = $true; $r.Detalhe = 'conectou' }
                            } finally { $c.Close() }
                        }
                    }
                }
                default { $r.ErroTipo = 'Outro'; $r.Erro = ('tipo de sonda desconhecido: {0}' -f $Sonda.Tipo) }
            }
        } catch {
            $e = $_.Exception
            $r.Sucesso = $false; $r.ErroTipo = & $classe $e
            while ($e.InnerException -and $e.GetType().FullName -match 'MethodInvocationException|RuntimeException') { $e = $e.InnerException }
            $r.Erro = $e.Message
        }
        $r.DuracaoMs = [int]$sw.ElapsedMilliseconds
        [pscustomobject]$r
    }
}

function Test-SondasRede {
    <#
      EFEITO (tráfego de rede de LEITURA; 7.3.6): executa as sondas do plano com o bloco
      autônomo de Get-BlocoSondaRede por Invoke-BlocoParalelo — no PowerShell 7 ao mesmo tempo
      (até $Script:LimiteParalelo), no 5.1 em sequência, cada uma em runspace próprio com prazo.
      Devolve, NA ORDEM do plano, {Sonda, Sucesso, Detalhe, Enderecos, DuracaoMs, Erro,
      ErroTipo}. Sonda sem resposta válida do bloco (prazo do runspace esgotado, runspace que
      falhou, saída que não é um resultado): Sucesso=$false com ErroTipo 'Timeout' se o prazo
      esgotou, senão vazio — indeterminado: a interpretação trata como inconclusivo, nunca como
      "sem problemas" nem como falha comprovada.
    #>
    param([Parameter(Mandatory = $true)]$Plano)
    $sondas = @(@($Plano.Sondas) | Where-Object { $_ })
    if ($sondas.Count -eq 0) { return @() }
    $t = [Math]::Min(30, [Math]::Max(1, [int]$Plano.TimeoutSeg))
    $lim = [Math]::Max(1, [int]$Script:LimiteParalelo)
    $prazo = ($t + 2) * [int][Math]::Ceiling($sondas.Count / $lim)   # o bloco respeita $t; a folga cobre a criação do runspace
    $brutos = @(Invoke-BlocoParalelo -Bloco (Get-BlocoSondaRede) -Itens $sondas -ArgumentosExtras @($t) -TimeoutSeg $prazo -Limite $lim)
    return @(for ($k = 0; $k -lt $sondas.Count; $k++) {
        $b = if ($k -lt $brutos.Count) { $brutos[$k] } else { $null }
        $saida = @(if ($b) { $b.Saida })   # sempre matriz: no 5.1 um [pscustomobject] solto não tem .Count
        if ($b -and -not $b.Erro -and $saida.Count -eq 1 -and $saida[0] -and $saida[0].PSObject.Properties['Sucesso']) {
            $o = $saida[0]
            [pscustomobject]@{ Sonda = $sondas[$k]; Sucesso = [bool]$o.Sucesso; Detalhe = "$($o.Detalhe)"; Enderecos = @(@($o.Enderecos) | Where-Object { "$_" } | ForEach-Object { "$_" })
                               DuracaoMs = [int]$o.DuracaoMs; Erro = $(if ($o.Erro) { "$($o.Erro)" } else { $null }); ErroTipo = $(if ($o.ErroTipo) { "$($o.ErroTipo)" } else { $null }) }
        } else {
            $err = if ($b -and $b.Erro) { "$($b.Erro)" } elseif ($b) { 'resultado vazio' } else { 'sonda não executada' }
            [pscustomobject]@{ Sonda = $sondas[$k]; Sucesso = $false; Detalhe = ''; Enderecos = @(); DuracaoMs = 0; Erro = $err
                               ErroTipo = $(if ($err -match 'tempo limite|esgotad|não concluído') { 'Timeout' } else { $null }) }
        }
    })
}
