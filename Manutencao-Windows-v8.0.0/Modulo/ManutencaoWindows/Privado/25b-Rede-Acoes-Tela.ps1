# Manutenção Windows Unificada — módulo ManutencaoWindows
# 25b-Rede-Acoes-Tela
# 7.3.6 — novo: a ação da opção [15] Rede (limpar o cache de DNS), a orquestração do teste de
# conectividade e da configuração de rede e os renderizadores PUROS (o laço do submenu fica na 14e; a 25 tem
# a coleta, as decisões puras e as sondas); carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 25b — REDE: AÇÃO, TELAS E SUBMENU (7.3.6)
#  Submenu da opção 15 (Show-MenuRede, na 14e-Menus):
#    1 configuração de rede (somente leitura)   módulo 'Rede (inventário)'
#    2 teste de conectividade (somente leitura)  módulo 'Rede (conectividade)'
#    3 limpar o cache de DNS (altera o sistema)  módulo 'Rede (cache DNS)'
#    0 voltar
#  Abrir a opção não exige administrador; só a limpeza do cache exige. As dicas são TEXTO
#  ("Conexões de Rede: Win+R, ncpa.cpl"): nada é aberto.
# =============================================================================

function Clear-CacheDns {
    <#
      AÇÃO (7.3.6, módulo 'Rede (cache DNS)'): esvazia o cache do cliente DNS deste computador
      (Clear-DnsClientCache; sem o cmdlet — Test-ComandoDisponivel —, "ipconfig /flushdns" por
      Invoke-NativeCommand). Não é destrutivo (o Windows refaz as consultas), mas altera o
      sistema. Regras do modelo de Request-ReparoOfflineVolume, NESTA ordem: Auditoria => NÃO
      APLICÁVEL; Simulação => SIMULADO ("[SIMULAÇÃO] Seria executado: ..." no log); sem operador
      ($Silencioso ou $NaoPausar) => BLOQUEADO; sem administrador => BLOQUEADO; confirmação S/N
      ("S" ou "s"; qualquer outra resposta, vazio ou fim da entrada => IGNORADO). -Confirmado:
      quem chama JÁ fez a mesma pergunta S/N ao operador (a oferta do teste de conectividade);
      as demais regras continuam valendo. Efeito RELIDO: a QUANTIDADE de entradas do cache antes
      e depois (Get-DnsClientCache; os nomes não são lidos para log, JSON nem tela; pelo ipconfig
      não há contagem). Status: CONCLUÍDO (Realizado quando a releitura é coerente — depois <=
      antes —, ou pelo retorno 0 do ipconfig) ou FALHOU. Devolve {Status, Metodo, EntradasAntes,
      EntradasDepois, Realizado, Erro}.
    #>
    param([switch]$Confirmado)
    $nome = $Script:NomesModuloRede['CacheDns']
    $r = [ordered]@{ Status = $null; Metodo = $null; EntradasAntes = $null; EntradasDepois = $null; Realizado = $false; Erro = $null }
    $fim = { param([string]$St, [string]$Mot = '') $r.Status = $St; Set-StatusModulo $nome $St -Motivo $Mot -Realizado $false; [pscustomobject]$r }
    if ($Script:Estado.ModoEfetivo -eq 'Auditoria') { return (& $fim 'NÃO APLICÁVEL' 'auditoria') }
    $temCmdlet = [bool](Test-ComandoDisponivel -Nome 'Clear-DnsClientCache')
    $r.Metodo = if ($temCmdlet) { 'Clear-DnsClientCache' } else { 'ipconfig /flushdns' }
    if ($Script:Estado.Simulacao) { Write-Log ('[SIMULAÇÃO] Seria executado: {0} (esvaziar o cache de DNS deste computador).' -f $r.Metodo) 'SIM'; return (& $fim 'SIMULADO') }
    if ($Silencioso -or $NaoPausar) { return (& $fim 'BLOQUEADO' 'exige operador presente') }
    if (-not $Script:Ambiente.Administrador) { return (& $fim 'BLOQUEADO' 'exige administrador') }
    if (-not $Confirmado) {
        Write-TextoTela -Texto 'O cache de DNS deste computador será esvaziado: as próximas consultas de nomes vão direto aos servidores DNS. Nada mais é alterado.' -Cor 'Yellow' -Recuo 2
        $resp = Read-OpcaoOperador '  Confirma a limpeza do cache de DNS? (S/N)'
        if ($null -eq $resp -or $resp -cnotmatch '^[Ss]$') { return (& $fim 'IGNORADO' 'cancelado pelo operador') }
    }
    $sw = [Diagnostics.Stopwatch]::StartNew(); $ini = Get-Date; $ok = $false; $codNat = $null
    if ($temCmdlet) {
        try { $r.EntradasAntes = @(Get-DnsClientCache -ErrorAction Stop).Count } catch { Write-Log ('Cache de DNS: a contagem antes da limpeza falhou ({0}).' -f (Get-ErroDescricao $_)) 'INFO' }
        try { Clear-DnsClientCache -ErrorAction Stop; $ok = $true } catch { $r.Erro = Get-ErroDescricao $_ }
        if ($ok) { try { $r.EntradasDepois = @(Get-DnsClientCache -ErrorAction Stop).Count } catch { Write-Log ('Cache de DNS: a releitura depois da limpeza falhou ({0}).' -f (Get-ErroDescricao $_)) 'INFO' } }
        # o arquivo hosts volta ao cache na hora e outros programas consultam nomes: "depois" pode não ser zero, mas não maior que "antes"
        $r.Realizado = $ok -and ($null -ne $r.EntradasDepois) -and (($null -eq $r.EntradasAntes) -or ($r.EntradasDepois -le $r.EntradasAntes))
    } else {
        $n = Invoke-NativeCommand -Arquivo 'ipconfig.exe' -Argumentos @('/flushdns')
        $codNat = $n.Codigo; $ok = [bool]$n.Sucesso; $r.Realizado = $ok
        if (-not $ok) { $r.Erro = if ($n.ErroInicializacao) { "$($n.ErroInicializacao)" } else { 'ipconfig retornou {0}' -f $n.Codigo } }
    }
    $qt = { param($v) if ($null -ne $v) { "$v" } else { 'não lidas' } }
    $ev = @(('método: {0}' -f $r.Metodo), ('entradas antes: {0}' -f (& $qt $r.EntradasAntes)), ('entradas depois: {0}' -f (& $qt $r.EntradasDepois)))
    if ($ok) {
        $r.Status = 'CONCLUÍDO'
        Write-Log ('Cache de DNS esvaziado ({0}): entradas antes {1}, depois {2}{3}.' -f $r.Metodo, (& $qt $r.EntradasAntes), (& $qt $r.EntradasDepois), $(if ($r.Realizado) { '' } else { ' — a releitura não confirmou' })) $(if ($r.Realizado) { 'OK' } else { 'AVISO' })
        Set-StatusModulo $nome 'CONCLUÍDO' -Motivo $(if ($r.Realizado) { 'cache de DNS esvaziado' } else { 'cache de DNS esvaziado; a releitura não confirmou' }) -Realizado $r.Realizado -Tentado $true `
                         -CodigoNativo $codNat -Evidencias $ev -Inicio $ini -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds
    } else {
        $r.Status = 'FALHOU'
        Write-Log ('A limpeza do cache de DNS falhou ({0}): {1}' -f $r.Metodo, $r.Erro) 'ERRO'
        Set-StatusModulo $nome 'FALHOU' -Motivo ('limpeza do cache falhou: {0}' -f $r.Erro) -Realizado $false -Tentado $true -CodigoNativo $codNat -Evidencias $ev -Inicio $ini -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds
    }
    return [pscustomobject]$r
}

function Invoke-TesteConectividade {
    <#
      EFEITO (orquestração só de LEITURA; 7.3.6): teste de conectividade GUIADO (opção 15, item
      2), módulo 'Rede (conectividade)':
        1. inventário (Read-InventarioRede), plano (Get-PlanoConectividade) e a lista dos
           destinos na tela — sem confirmação: é só leitura; alvo inválido do config.json vira
           AVISO e é ignorado;
        2. sondas (Test-SondasRede), interpretação (Get-InterpretacaoConectividade), tela e log
           (uma linha por sonda, INFO, só no log local);
        3. Set-StatusModulo CONCLUÍDO com Resultado = o código, Motivo = o título (texto fixo) e
           Evidencias genéricas; falha da coleta (inventário ou sondas) = FALHOU — nunca "sem
           problemas";
        4. REDE_DNS_FALHOU com operador: pergunta S/N quando a limpeza pode valer (fora da
           Auditoria; com administrador, ou na Simulação, que só registra); "S" registra a
           solicitação, chama Clear-CacheDns -Confirmado (com as regras de modo dela) e, se o
           cache foi esvaziado, refaz SÓ a sonda DNS, reinterpreta e registra de novo. Revisão:
           a falha de NOME (NaoResolvido) das sondas que não foram refeitas é de antes da
           limpeza e entra como "não refeita" (sem resultado) — não prova bloqueio, proxy nem
           serviço fora. Sem essas condições, só a orientação no log — nenhuma pergunta inútil.
      Roda em todos os modos (não altera nada). Devolve a interpretação ($null na falha).
    #>
    $nome = $Script:NomesModuloRede['Conectividade']
    Write-Titulo 'TESTE DE CONECTIVIDADE'
    $sw = [Diagnostics.Stopwatch]::StartNew(); $ini = Get-Date
    $bruto = Read-InventarioRede
    if (-not $bruto -or $bruto.Consultado -ne $true) {
        Write-Log ('Teste de conectividade: a leitura das interfaces de rede falhou ({0}); nenhuma sonda foi feita.' -f $(if ($bruto -and $bruto.Erro) { $bruto.Erro } else { 'sem resposta' })) 'ERRO'
        Set-StatusModulo $nome 'FALHOU' -Motivo 'leitura das interfaces de rede falhou' -Realizado $false -Tentado $true
        return $null
    }
    $inv = ConvertTo-InventarioRede -Bruto $bruto
    $plano = Get-PlanoConectividade -Inventario $inv -Configuracao $Script:Config
    foreach ($x in @($plano.AlvosInvalidos)) { Write-Log ("AlvosConectividade: entrada inválida ignorada: '{0}' (formato host:porta, porta de 1 a 65535)." -f $x) 'AVISO' }
    $larg = (Get-DimensoesConsole).Largura
    if (-not $Silencioso) { $l = New-Object System.Collections.ArrayList; Add-LinhasResultadoConectividade -Destino $l -Plano $plano -Largura $larg; Write-LinhasTela -Linhas $l }
    $sondar = { param($P) try { , @(Test-SondasRede -Plano $P) } catch {
            Write-Log ('Teste de conectividade: as sondas não puderam ser executadas ({0}).' -f (Get-ErroDescricao $_)) 'ERRO'
            Set-StatusModulo $nome 'FALHOU' -Motivo 'as sondas de rede não puderam ser executadas' -Realizado $false -Tentado $true; $null } }
    $publicar = { param($I, [string]$Prefixo = '')
        foreach ($s in @($I.Sondas)) { Write-Log ('{0}Sonda {1} {2}: {3} — {4} ({5} ms)' -f $Prefixo, $s.Rotulo, $s.Alvo, $s.Estado, $s.Texto, $s.DuracaoMs) 'INFO' -SemConsole }
        $nv = if ("$($I.Nivel)" -eq 'Conforme') { 'OK' } elseif ("$($I.Nivel)" -eq 'Info') { 'INFO' } else { 'AVISO' }   # achado de rede: no máximo AVISO (ERRO é falha da ferramenta)
        Write-Log ('{0}Conectividade: {1} — {2}' -f $Prefixo, $I.Codigo, $I.Titulo) $nv -SemConsole
        if (-not $Silencioso) { $l = New-Object System.Collections.ArrayList; Add-LinhasResultadoConectividade -Destino $l -Plano $plano -Interpretacao $I -Largura $larg; Write-LinhasTela -Linhas $l }
        Set-StatusModulo $nome 'CONCLUÍDO' -Resultado "$($I.Codigo)" -Motivo "$($I.Titulo)" -Evidencias @($I.Evidencias) -Realizado $true -Tentado $true -Inicio $ini -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds }
    $res = & $sondar $plano
    if ($null -eq $res) { return $null }
    $i = Get-InterpretacaoConectividade -Inventario $inv -Plano $plano -Resultados @($res)
    & $publicar $i
    if (-not $i.OferecerLimpezaDns) { return $i }
    $semOferta = if ($Silencioso -or $NaoPausar) { 'sem operador' } elseif ($Script:Estado.ModoEfetivo -eq 'Auditoria') { 'o modo Auditoria não altera nada' }
                 elseif (-not $Script:Estado.Simulacao -and -not $Script:Ambiente.Administrador) { 'exige administrador' } else { '' }
    if ($semOferta) { Write-Log ('Limpar o cache de DNS pode resolver (REDE_DNS_FALHOU), mas nada foi feito: {0} — use a opção 15, item 3.' -f $semOferta) 'INFO'; return $i }
    $resp = Read-OpcaoOperador '   Limpar o cache de DNS agora e testar o DNS de novo? (S/N)'
    if ($null -eq $resp -or $resp -cnotmatch '^[Ss]$') { Write-Log 'Limpeza do cache de DNS oferecida e recusada pelo operador.' 'INFO'; return $i }
    Register-Solicitacao -Modulos @($Script:NomesModuloRede['CacheDns']) -Origem 'Menu'
    $lc = Clear-CacheDns -Confirmado
    if (-not $lc -or "$($lc.Status)" -ne 'CONCLUÍDO') { return $i }
    $pDns = [pscustomobject]@{ Externos = $plano.Externos; TimeoutSeg = $plano.TimeoutSeg; Sondas = @(@($plano.Sondas) | Where-Object { "$($_.Tipo)" -eq 'DnsNcsi' }); AlvosInvalidos = @() }
    $novo = & $sondar $pDns
    if ($null -eq $novo) { return $null }
    # revisão: só o DNS foi refeito — a falha de NOME das outras sondas é de antes da limpeza e não prova mais nada
    $res2 = @(foreach ($x in @($res)) {
        if ("$($x.Sonda.Tipo)" -eq 'DnsNcsi') { if (@($novo).Count) { @($novo)[0] } else { $x } }
        elseif ("$($x.ErroTipo)" -eq 'NaoResolvido') {
            [pscustomobject]@{ Sonda = $x.Sonda; Sucesso = $false; Detalhe = ''; Enderecos = @(); DuracaoMs = 0; Erro = 'não refeita depois da limpeza do cache de DNS (antes: nome não resolvido)'; ErroTipo = $null } }
        else { $x } })
    $i = Get-InterpretacaoConectividade -Inventario $inv -Plano $plano -Resultados $res2
    & $publicar $i 'Depois da limpeza do cache de DNS: '
    return $i
}

function Show-ConfiguracaoRede {
    <#
      EFEITO (leitura, tela e log; 7.3.6): opção 15, item 1, módulo 'Rede (inventário)':
      interfaces (Read-InventarioRede + ConvertTo-InventarioRede) e o Wi-Fi atual (Read-WifiAtual;
      o netsh só roda se houver placa Wi-Fi ativa — sem ela, "SemInterface" sem rodar nada), na
      tela (Add-LinhasConfiguracaoRede) e no log LOCAL (uma linha por interface, com MAC, e a do
      Wi-Fi, com SSID — nível INFO, sem console). Set-StatusModulo com Resultado = a situação
      local (REDE_SEM_INTERFACE, REDE_APIPA, REDE_SEM_GATEWAY ou REDE_LOCAL_OK) e Evidencias
      genéricas: CONCLUÍDO; PARCIAL quando a consulta do Wi-Fi falhou (o resto foi lido) ou,
      revisão 7.3.6, quando alguma interface ficou com leitura incompleta (Resumo.ComErro; a
      situação local então não é afirmada); leitura das interfaces que falha = FALHOU. Só
      leitura: roda em todos os modos. Devolve o inventário ($null na falha).
    #>
    $nome = $Script:NomesModuloRede['Inventario']
    Write-Titulo 'CONFIGURAÇÃO DE REDE'
    $bruto = Read-InventarioRede
    if (-not $bruto -or $bruto.Consultado -ne $true) {
        Write-Log ('Configuração de rede: a leitura das interfaces falhou ({0}).' -f $(if ($bruto -and $bruto.Erro) { $bruto.Erro } else { 'sem resposta' })) 'ERRO'
        Set-StatusModulo $nome 'FALHOU' -Motivo 'leitura das interfaces de rede falhou' -Realizado $false -Tentado $true
        return $null
    }
    $inv = ConvertTo-InventarioRede -Bruto $bruto
    $temWifi = @(@($inv.Interfaces) | Where-Object { $_.Tipo -eq 'Wi-Fi' }).Count -gt 0
    $wifi = if ($temWifi) { Read-WifiAtual } else { ConvertFrom-SaidaNetshWlan -Linhas @() -Codigo 0 }
    if (-not $wifi) { $wifi = ConvertFrom-SaidaNetshWlan -Linhas @() -Codigo -1 -ErroInicializacao 'sem resposta' }
    foreach ($x in @($inv.Interfaces)) {
        Write-Log ('Rede: {0} [{1}] {2} — {3} | IPv4 {4} | gateway {5} | DNS {6} | DHCP {7} | MAC {8}{9}' -f $x.Nome, $x.Tipo, $x.Descricao, $(if ($x.Conectada) { 'conectada' } else { 'desconectada' }),
            $(if (@($x.IPv4).Count) { @($x.IPv4) -join ', ' } else { '-' }), $(if ($x.TemGateway) { @($x.Gateways) -join ', ' } else { '-' }), $(if (@($x.Dns).Count) { @($x.Dns) -join ', ' } else { '-' }),
            (ConvertTo-TextoSimNao $x.Dhcp), $(if ($x.Mac) { $x.Mac } else { '-' }), $(if ($x.Erro) { ' | leitura incompleta: ' + $x.Erro } else { '' })) 'INFO' -SemConsole
    }
    Write-Log ('Rede: Wi-Fi {0}{1}{2}{3}' -f $wifi.Estado, $(if ($wifi.Ssid) { ' — rede "{0}"' -f $wifi.Ssid } else { '' }), $(if ($null -ne $wifi.SinalPct) { ' — sinal {0}%' -f $wifi.SinalPct } else { '' }),
        $(if ($wifi.Erro) { ' — {0}' -f $wifi.Erro } else { '' })) 'INFO' -SemConsole
    if (-not $Silencioso) { $l = New-Object System.Collections.ArrayList; Add-LinhasConfiguracaoRede -Destino $l -Inventario $inv -Wifi $wifi -Largura (Get-DimensoesConsole).Largura; Write-LinhasTela -Linhas $l }
    $rs = $inv.Resumo; $p = $inv.Principal; $todas = @($inv.Interfaces)
    $ev = @(('interfaces: {0} ({1} conectada(s): {2} física(s), {3} VPN, {4} virtual(is))' -f $todas.Count, $rs.Conectadas, $rs.FisicasConectadas,
                 @($todas | Where-Object { $_.Conectada -and $_.Tipo -eq 'VPN' }).Count, @($todas | Where-Object { $_.Conectada -and $_.Tipo -eq 'Virtual' }).Count),
            $(if ($p) { 'principal: {0}; DHCP {1}; gateway {2}; APIPA {3}' -f $p.Tipo, (ConvertTo-TextoSimNao $p.Dhcp), (ConvertTo-TextoSimNao $p.TemGateway), (ConvertTo-TextoSimNao $p.Apipa) } else { 'principal: nenhuma' }),
            ('servidores DNS: {0}' -f @($rs.ServidoresDns).Count), ('wi-fi: {0}{1}' -f $wifi.Estado, $(if ($null -ne $wifi.SinalPct) { ' (sinal {0}%)' -f $wifi.SinalPct } else { '' })),
            ('fora da lista (loopback e túnel): {0}' -f $inv.Excluidas))
    $parcial = @()
    if ("$($wifi.Estado)" -eq 'Falhou') {
        Write-Log 'Configuração de rede: a consulta do Wi-Fi falhou (o detalhe está na linha "Rede: Wi-Fi" deste log); as interfaces foram lidas.' 'AVISO'
        $parcial += 'a consulta do Wi-Fi falhou' }
    if ($rs.ComErro) {   # revisão: leitura incompleta de uma interface não passa por leitura completa
        Write-Log ('Configuração de rede: a leitura de {0} interface(s) ficou incompleta (o detalhe está nas linhas "Rede:" deste log).' -f $rs.ComErro) 'AVISO'
        $ev += ('interfaces com leitura incompleta: {0}' -f $rs.ComErro); $parcial += ('a leitura de {0} interface(s) ficou incompleta' -f $rs.ComErro) }
    if ($parcial.Count) { Set-StatusModulo $nome 'PARCIAL' -Resultado "$($rs.Situacao)" -Motivo ($parcial -join '; ') -Evidencias $ev -Realizado $false -Tentado $true }
    else { Set-StatusModulo $nome 'CONCLUÍDO' -Resultado "$($rs.Situacao)" -Evidencias $ev -Realizado $true -Tentado $true }
    return $inv
}

function Add-LinhasMenuRede {
    <#
      PURA (7.3.6): submenu da opção 15 — "--- REDE ---" com o modo à direita e:
        1 ver a configuração de rede [SOMENTE LEITURA]
        2 testar a conectividade [SOMENTE LEITURA] (com os testes externos desligados, só a
          configuração local e o gateway)
        3 limpar o cache de DNS — altera o sistema; nota na ordem das regras de Clear-CacheDns:
          [BLOQUEADO] no modo Auditoria; [SIMULADO] na Simulação; [ADM] sem elevação;
          [HABILITADA] (confirmação S/N)
        0 voltar
      A dica é TEXTO ("Conexões de Rede: Win+R, ncpa.cpl"): nada é aberto. -Mensagem (opção
      inválida etc.) em amarelo no fim.
    #>
    param([System.Collections.ArrayList]$Destino, [bool]$Administrador = $false, [string]$Modo = 'Interativo', [bool]$Simulacao = $false, [bool]$TestarExternos = $true,
          [int]$Largura = 80, [string]$Mensagem = '')
    $sp = New-SegmentoTela ' ' 'Padrao'
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Rede' -Direita ('Modo: {0}{1}' -f $Modo, $(if ($Simulacao) { ' · SIMULAÇÃO' } else { '' })) -DireitaMedia $Modo -Largura $Largura
    $n3 = if ($Modo -eq 'Auditoria') { @('[BLOQUEADO] o modo Auditoria não altera nada', 'Info') }
          elseif ($Simulacao) { @('[SIMULADO] só registra o que faria', 'Info') }
          elseif (-not $Administrador) { @('[ADM] exige administrador: sem elevação a limpeza é bloqueada', 'Atencao') }
          else { @('[HABILITADA] esvazia o cache de DNS do computador; pede confirmação S/N', 'Atencao') }
    $ops = @(
        [pscustomobject]@{ N = '1'; T = 'Ver a configuração de rede'; Nota = '[SOMENTE LEITURA] placas, endereços, gateway, DNS e Wi-Fi; nada é alterado'; Nivel = 'Info' },
        [pscustomobject]@{ N = '2'; T = 'Testar a conectividade'; Nivel = 'Info'
                           Nota = $(if ($TestarExternos) { '[SOMENTE LEITURA] gateway, DNS e HTTP do Windows e os alvos do config.json' } else { '[SOMENTE LEITURA] só a configuração local e o gateway (TestarConectividadeExterna=false)' }) },
        [pscustomobject]@{ N = '3'; T = 'Limpar o cache de DNS'; Nota = $n3[0]; Nivel = $n3[1] },
        [pscustomobject]@{ N = '0'; T = 'Voltar'; Nota = $null; Nivel = 'Info' })
    foreach ($o in $ops) {
        if ($o.N -eq '0') { Add-LinhaTela -Destino $Destino -Segmentos @() }   # "[ 0] Voltar" separado, como no submenu das políticas
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, $sp, (New-SegmentoTela (Format-NumeroOpcaoTela $o.N) 'Padrao'), $sp) -Texto $o.T -Cor 'Padrao' -Largura $Largura -Recuo 7
        if ($o.Nota) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '       ' 'Padrao') -Texto $o.Nota -Cor $(if ($o.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $o.Nivel }) -Largura $Largura -Recuo 9 }
    }
    Add-LinhaTela -Destino $Destino -Segmentos @()
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Dica: Conexões de Rede: Win+R, ncpa.cpl · Rede e Internet: Win+I. Nada é aberto por esta ferramenta.' -Cor 'DarkGray' -Largura $Largura -Recuo 1
    if ($Mensagem) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $Mensagem -Cor 'Yellow' -Largura $Largura -Recuo 3 }
}

function Add-LinhasConfiguracaoRede {
    <#
      PURA (7.3.6): tela da configuração de rede (opção 15, item 1). "--- INTERFACES DE REDE ---"
      com o resumo à direita; por interface, o marcador do nível ([OK] com gateway, [AVISO] física
      sem gateway, [FALHA] APIPA, [INFO] virtual, VPN sem gateway ou desconectada), nome, tipo
      (", principal") e descrição; conectada: velocidade e MAC, IPv4 (DHCP ou fixo) e gateway,
      IPv6 global, DNS e sufixo; desconectada: uma linha; leitura incompleta (revisão 7.3.6):
      [SEM DADO] e a linha "leitura incompleta: <erro>". "--- WI-FI ---": rede (SSID) e sinal, ou
      o estado (sem placa ativa, desconectado, sem permissão de localização — com o caminho das
      Configurações —, consulta que falhou). Rodapé: interfaces fora da lista e a dica em TEXTO.
      MAC e SSID só aparecem aqui e no log local.
    #>
    param([System.Collections.ArrayList]$Destino, $Inventario, $Wifi = $null, [int]$Largura = 80)
    $sp = New-SegmentoTela ' ' 'Padrao'; $mk = $Script:PainelMarcadores; $cz = 'DarkGray'
    $rd = [Math]::Max(2, [Math]::Min(12, $Largura - 15))   # recuo das linhas de detalhe (alinhado ao texto do marcador); sobram ao menos 14 colunas
    $marca = { param([string]$Niv, [string]$Texto, [string]$Cor = 'Padrao')
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ("$($mk[$Niv])".PadRight([Math]::Max(8, $rd - 2))) (Get-CorNivel $Niv)), $sp) -Texto $Texto -Cor $Cor -Largura $Largura -Recuo $rd }
    $det = { param([string]$Texto, [string]$Cor = 'Padrao') Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela (' ' * $rd) 'Padrao') -Texto $Texto -Cor $Cor -Largura $Largura -Recuo $rd }
    if (-not $Inventario -or $Inventario.Consultado -ne $true) {
        Add-LinhaTituloSecao -Destino $Destino -Titulo 'Interfaces de rede' -Largura $Largura
        & $marca 'SemDado' ('a leitura das interfaces falhou: {0}' -f $(if ($Inventario -and $Inventario.Erro) { $Inventario.Erro } else { 'sem resposta' })) (Get-CorNivel 'SemDado')
    } else {
        $rs = $Inventario.Resumo
        Add-LinhaTituloSecao -Destino $Destino -Titulo 'Interfaces de rede' -Direita ('{0} conectada(s) · {1} com gateway · {2} DNS' -f $rs.Conectadas, $rs.ComGateway, @($rs.ServidoresDns).Count) `
                             -DireitaMedia ('{0} conectada(s)' -f $rs.Conectadas) -Largura $Largura
        if (@($Inventario.Interfaces).Count -eq 0) { & $marca 'Info' 'nenhuma interface de rede além de loopback e túnel' }
        foreach ($x in @($Inventario.Interfaces)) {
            $ehP = [bool]($Inventario.Principal -and [object]::ReferenceEquals($x, $Inventario.Principal))
            $niv = if ($x.Erro) { 'SemDado' } elseif (-not $x.Conectada) { 'Info' } elseif ($x.Apipa) { 'Falha' } elseif ($x.Fisica -and -not $x.TemGateway) { 'Atencao' } elseif ($x.TemGateway) { 'Conforme' } else { 'Info' }
            $cab = '{0} ({1}{2}){3}' -f $x.Nome, $x.Tipo, $(if ($ehP) { ', principal' } else { '' }), $(if ($x.Descricao -and $x.Descricao -ne $x.Nome) { ' — ' + $x.Descricao } else { '' })
            $inc = if ($x.Erro) { 'leitura incompleta: {0}' -f $x.Erro } else { '' }   # revisão: o que não foi lido não vira "sem gateway"
            if (-not $x.Conectada) { & $marca $niv ('{0} — {1}' -f $cab, $(if ($inc) { $inc } else { 'desconectada' })); continue }
            & $marca $niv $cab
            if ($inc) { & $det $inc (Get-CorNivel 'SemDado') }
            $v = [double]$x.VelocidadeBps
            $vel = if ($v -ge 1000000000) { '{0} Gbps' -f [Math]::Round($v / 1000000000, 1) } elseif ($v -ge 1000000) { '{0} Mbps' -f [Math]::Round($v / 1000000) } elseif ($v -gt 0) { '{0} kbps' -f [Math]::Round($v / 1000) } else { '' }
            & $det ((@('conectada', $vel, $(if ($x.Mac) { 'MAC ' + $x.Mac } else { '' })) | Where-Object { $_ }) -join ' · ')
            $nada = if ($inc) { 'não lido' } else { 'nenhum' }
            $v4 = if (@($x.IPv4).Count) { 'IPv4 {0} ({1})' -f (@($x.IPv4) -join ', '), $(if ($x.Dhcp -eq $true) { 'DHCP' } elseif ($x.Dhcp -eq $false) { 'fixo' } else { 'DHCP n/d' }) } elseif ($inc) { 'IPv4 não lido' } else { 'sem IPv4' }
            & $det ('{0} · gateway {1}{2}' -f $v4, $(if ($x.TemGateway) { @($x.Gateways) -join ', ' } else { $nada }), $(if ($x.Apipa) { ' · APIPA: o DHCP não respondeu' } else { '' })) `
                   $(if ($x.Apipa) { Get-CorNivel 'Falha' } elseif ($x.Fisica -and -not $x.TemGateway -and -not $inc) { Get-CorNivel 'Atencao' } else { 'Padrao' })
            if (@($x.IPv6Global).Count) { & $det ('IPv6 {0}' -f (@($x.IPv6Global) -join ', ')) }
            & $det ('DNS {0}{1}' -f $(if (@($x.Dns).Count) { @($x.Dns) -join ', ' } else { $nada }), $(if ($x.SufixoDns) { ' · sufixo ' + $x.SufixoDns } else { '' }))
        }
    }
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Wi-Fi' -Largura $Largura
    $e = if ($Wifi) { "$($Wifi.Estado)" } else { '' }
    switch ($e) {
        'Conectado'    { & $marca 'Conforme' ('conectado à rede "{0}"{1}' -f $Wifi.Ssid, $(if ($null -ne $Wifi.SinalPct) { ' · sinal {0}%' -f $Wifi.SinalPct } else { '' })) }
        'Desconectado' { & $marca 'Info' ('{0} placa(s) Wi-Fi, nenhuma conectada a uma rede' -f $Wifi.Interfaces) }
        'SemInterface' { & $marca 'Info' 'nenhuma placa Wi-Fi ativa neste computador (ausente ou desativada)' }
        'SemPermissao' { & $marca 'Atencao' 'o Windows não deixou ler o Wi-Fi: a localização está desligada para aplicativos da área de trabalho. Para ver a rede e o sinal: Win+I, Privacidade e segurança, Localização (ms-settings:privacy-location).' (Get-CorNivel 'Atencao') }
        'Falhou'       { & $marca 'SemDado' ('a consulta do Wi-Fi falhou: {0}' -f $Wifi.Erro) (Get-CorNivel 'SemDado') }
        default        { & $marca 'Info' 'Wi-Fi não consultado' }
    }
    Add-LinhaTela -Destino $Destino -Segmentos @()
    if ($Inventario -and $Inventario.Excluidas) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto ('Fora da lista: {0} interface(s) de loopback e túnel (isatap, teredo).' -f $Inventario.Excluidas) -Cor $cz -Largura $Largura -Recuo 1 }
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Dica: Conexões de Rede: Win+R, ncpa.cpl. Nada é aberto por esta ferramenta.' -Cor $cz -Largura $Largura -Recuo 1
}

function Add-LinhasResultadoConectividade {
    <#
      PURA (7.3.6): tela do teste de conectividade. Sem -Interpretacao: os DESTINOS do plano (o
      que vai ser testado e o prazo, antes das sondas — é só leitura, sem confirmação), o aviso
      dos testes externos desligados e os alvos inválidos ignorados. Com -Interpretacao: o
      diagnóstico (marcador do nível, título e o código à direita), a explicação, o próximo
      passo e uma linha por sonda (marcador, rótulo, destino e resultado; o ping ao gateway é
      informativo).
    #>
    param([System.Collections.ArrayList]$Destino, $Plano, $Interpretacao = $null, [int]$Largura = 80)
    $sp = New-SegmentoTela ' ' 'Padrao'; $mk = $Script:PainelMarcadores; $cz = 'DarkGray'
    $rd = [Math]::Max(2, [Math]::Min(12, $Largura - 15))
    $alerta = @('Atencao', 'Falha', 'SemDado')
    $marca = { param([string]$Niv, [string]$Texto, [string]$Cor = 'Padrao')
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ("$($mk[$Niv])".PadRight([Math]::Max(8, $rd - 2))) (Get-CorNivel $Niv)), $sp) -Texto $Texto -Cor $Cor -Largura $Largura -Recuo $rd }
    $det = { param([string]$Texto, [string]$Cor = 'Padrao') Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela (' ' * $rd) 'Padrao') -Texto $Texto -Cor $Cor -Largura $Largura -Recuo $rd }
    $sondas = @(if ($Plano) { @($Plano.Sondas) | Where-Object { $_ } })
    $invalidos = @(if ($Plano) { @($Plano.AlvosInvalidos) | Where-Object { $_ } })
    if (-not $Interpretacao) {
        $to = if ($Plano) { [int]$Plano.TimeoutSeg } else { 0 }
        Add-LinhaTituloSecao -Destino $Destino -Titulo 'Teste de conectividade' -Direita ('prazo de {0} s por sonda' -f $to) -DireitaMedia ('{0} s' -f $to) -CorDireita $cz -Largura $Largura
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, $sp) -Texto 'Destinos (somente leitura: nada é alterado):' -Cor 'Padrao' -Largura $Largura -Recuo 2
        foreach ($s in $sondas) {
            $t = switch ("$($s.Tipo)") { 'Gateway' { 'gateway {0} (ping; informativo)' -f $s.Alvo } 'DnsNcsi' { 'DNS do Windows: {0}' -f $s.Alvo } 'HttpNcsi' { 'HTTP do Windows: {0} (proxy do sistema)' -f $s.Alvo } default { 'TCP: {0}' -f $s.Alvo } }
            Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '   · ' 'Padrao') -Texto $t -Cor 'Padrao' -Largura $Largura -Recuo 5
        }
        if ($sondas.Count -eq 0) { & $det 'nenhuma sonda: sem gateway e com os testes externos desligados' }
        if ($Plano -and -not $Plano.Externos) { & $det 'Testes externos desligados (TestarConectividadeExterna=false): só a configuração local e o gateway.' $cz }
    } else {
        $i = $Interpretacao; $ci = if ("$($i.Nivel)" -in @('Info', '')) { 'Padrao' } else { Get-CorNivel $i.Nivel }
        Add-LinhaTituloSecao -Destino $Destino -Titulo 'Resultado da conectividade' -Direita "$($i.Codigo)" -CorDireita $ci -Largura $Largura
        & $marca "$($i.Nivel)" "$($i.Titulo)" $ci
        if ($i.Texto) { & $det "$($i.Texto)" }
        if ($i.ProximoPasso) { & $det ('Próximo passo: {0}' -f $i.ProximoPasso) }
        Add-LinhaTituloSecao -Destino $Destino -Titulo 'Sondas' -Largura $Largura
        foreach ($s in @($i.Sondas)) { & $marca "$($s.Nivel)" ('{0} {1}: {2}' -f $s.Rotulo, $s.Alvo, $s.Texto) $(if ("$($s.Nivel)" -in $alerta) { Get-CorNivel $s.Nivel } else { 'Padrao' }) }
        if (@($i.Sondas).Count -eq 0) { & $marca 'Info' 'nenhuma sonda executada' }
    }
    if ($invalidos.Count) { & $det ('Ignorados (formato host:porta inválido): {0}' -f ($invalidos -join ', ')) (Get-CorNivel 'Atencao') }
}
