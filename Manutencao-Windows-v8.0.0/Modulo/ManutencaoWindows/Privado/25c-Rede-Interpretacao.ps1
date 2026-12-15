# Manutenção Windows Unificada — módulo ManutencaoWindows
# 25c-Rede-Interpretacao
# 8.0.0 — parte nova da DIVISÃO de 25-Rede.ps1 (as partes do módulo ficam com até 600 linhas): a interpretação da
# conectividade da opção [15], PURA. Get-InterpretacaoConectividade veio da 25 (EstruturaPorVersao.Movidas) e foi
# dividida (AlteracoesPorVersao) em funções puras menores com o MESMO resultado para a mesma entrada — conferido contra
# a 7.3.7 por execução lado a lado (ferramenta da rodada Test-EquivalenciaPura); as funções novas estão em
# FuncoesNovasPorVersao. Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

# =============================================================================
#  SEÇÃO 25c — REDE: INTERPRETAÇÃO DA CONECTIVIDADE (pura; 7.3.6, dividida na 8.0.0)
#    SONDAS ...... ConvertTo-LeiturasSondasRede pareia cada sonda do plano com o seu resultado e monta a leitura
#                  (ConvertTo-LeituraSondaRede: o estado em Get-EstadoSondaRede, o texto em Get-TextoSondaRede)
#    CÓDIGO ...... Get-SituacaoConectividade (o que decide) -> Get-CodigoConectividade (vale a 1ª regra, na ordem)
#    TEXTOS ...... Get-TextoConectividade (com Get-TextoServicoFalhouRede e Get-TextoInconclusivoRede)
#    EVIDÊNCIAS .. Get-EvidenciasConectividade (genéricas: sem MAC, SSID, nome de placa nem IP)
# =============================================================================

function Get-InterpretacaoConectividade {
    <#
      PURA (7.3.6): inventário + plano + resultados das sondas -> diagnóstico {Codigo, Nivel,
      Titulo, Texto, ProximoPasso, Evidencias, OferecerLimpezaDns, Sondas}. Sondas = a leitura de
      cada sonda do plano, na ordem: Ok; Diferente (DNS ou HTTP com outra resposta); Falhou
      (comprovada: NaoResolvido, Recusado, Outro); Esgotado (Timeout, sem resultado, não
      executada). Vale a 1ª regra, NA ORDEM:
        REDE_SEM_INTERFACE     Falha     nenhuma placa física conectada
        REDE_APIPA             Falha     a principal só tem 169.254.x.x (o DHCP não respondeu)
        REDE_SEM_GATEWAY       Atencao   a principal não tem gateway padrão
        REDE_EXTERNO_DESLIGADO Info      TestarConectividadeExterna=false (só local e gateway)
        REDE_DNS_FALHOU        Falha     o DNS do NCSI falhou de forma comprovada (oferece limpar o cache)
        REDE_DNS_DIVERGENTE    Atencao   o DNS do NCSI respondeu outro endereço
        REDE_PORTAL_CATIVO     Atencao   o HTTP do NCSI devolveu outro conteúdo
        REDE_PROXY             Atencao   o HTTP funcionou PELO PROXY do sistema e TODO alvo TCP foi tentado sem
                                         conectar (falha comprovada ou tempo esgotado; sem resultado não conta)
        REDE_SAIDA_BLOQUEADA   Falha     DNS ok, mas o HTTP e todos os TCP falharam de forma comprovada
        REDE_SERVICO_FALHOU    Atencao   a internet responde (HTTP ou algum TCP), mas o HTTP ou um alvo falhou de forma comprovada
        REDE_OK                Conforme  DNS, HTTP e todos os alvos TCP responderam
        REDE_INCONCLUSIVO      SemDado   o resto: tempo esgotado (ou sem resultado) numa sonda que decide
      O ping ao gateway é só INFORMATIVO: sem resposta nunca vira "sem rede". Tempo esgotado
      nunca prova falha nem sucesso. Sem inventário ou sem plano: REDE_INCONCLUSIVO (nunca OK).
      Evidencias: texto GENÉRICO (tipos, contagens, o estado de cada sonda e os alvos do
      config.json) — sem MAC, SSID, nome de placa nem IP. Texto e ProximoPasso (tela e log
      local) podem citar endereços, o proxy e o começo da página interceptada. Revisão 7.3.6: o
      que veio da rede (conteúdo, erro, endereços) entra sem caracteres de controle (trocados
      por "?"); interfaces com leitura incompleta contam nas Evidencias; sonda SEM resultado
      (runspace que falhou, não executada, não refeita depois da limpeza do cache de DNS) não é
      tempo esgotado: não prova o proxy, e os textos separam "sem resposta (no prazo)" de "sem
      resultado".
      8.0.0: dividida em funções puras menores (a seção 25c, acima), com o MESMO resultado para a mesma entrada.
    #>
    param($Inventario, $Plano, [object[]]$Resultados = @())
    $to = if ($Plano -and $Plano.TimeoutSeg) { [int]$Plano.TimeoutSeg } else { 0 }
    $leituras = @(ConvertTo-LeiturasSondasRede -Plano $Plano -Resultados $Resultados -TimeoutSeg $to)
    $sit = Get-SituacaoConectividade -Inventario $Inventario -Plano $Plano -Leituras $leituras
    $cod = Get-CodigoConectividade -Situacao $sit
    $txt = Get-TextoConectividade -Codigo $cod -Situacao $sit -TimeoutSeg $to
    $ev = @(Get-EvidenciasConectividade -Inventario $Inventario -Plano $Plano -Situacao $sit)
    return [pscustomobject]@{ Codigo = $cod; Nivel = $txt.Nivel; Titulo = $txt.Titulo; Texto = $txt.Texto; ProximoPasso = $txt.ProximoPasso; Evidencias = @($ev)
                              OferecerLimpezaDns = ($cod -eq 'REDE_DNS_FALHOU'); Sondas = @($leituras) }
}

function ConvertTo-LeiturasSondasRede {
    <#
      PURA (8.0.0, da Get-InterpretacaoConectividade da 7.3.6): plano + resultados -> a leitura de cada sonda do plano,
      NA ORDEM do plano (ConvertTo-LeituraSondaRede). Cada resultado vale para UMA sonda: a 1ª do mesmo Tipo e Alvo que
      ainda não tem resultado; resultado sem Sonda é ignorado; sonda sem resultado fica Esgotado. Sem plano: nenhuma.
    #>
    param($Plano, [object[]]$Resultados = @(), [int]$TimeoutSeg = 0)
    $res = @(@($Resultados) | Where-Object { $_ -and $_.Sonda })
    $usados = @{}; $leituras = New-Object System.Collections.ArrayList
    $sondas = @(if ($Plano) { @($Plano.Sondas) | Where-Object { $_ } })
    foreach ($s in $sondas) {
        $r = $null
        for ($j = 0; $j -lt $res.Count; $j++) {
            if (-not $usados.ContainsKey($j) -and "$($res[$j].Sonda.Tipo)" -eq "$($s.Tipo)" -and "$($res[$j].Sonda.Alvo)" -eq "$($s.Alvo)") { $r = $res[$j]; $usados[$j] = $true; break }
        }
        [void]$leituras.Add((ConvertTo-LeituraSondaRede -Sonda $s -Resultado $r -TimeoutSeg $TimeoutSeg))
    }
    return @($leituras)
}

function ConvertTo-LeituraSondaRede {
    <#
      PURA (8.0.0, da Get-InterpretacaoConectividade da 7.3.6): uma sonda do plano + o seu resultado ($null = sem
      resultado) -> {Tipo, Rotulo, Alvo, Estado, Nivel, Texto, Enderecos, DuracaoMs, ErroTipo}. Os endereços que vieram
      da rede entram sem caracteres de controle (trocados por "?"). Nível: Ok = Conforme; gateway sem resposta = Info
      (só informativo); Diferente = Atencao; Falhou = Falha; o resto = SemDado.
    #>
    param($Sonda, $Resultado = $null, [int]$TimeoutSeg = 0)
    $s = $Sonda; $r = $Resultado
    $tipo = "$($s.Tipo)"; $end = @(if ($r) { @($r.Enderecos) | Where-Object { "$_" } | ForEach-Object { "$_" -replace '\p{Cc}', '?' } })
    $est = Get-EstadoSondaRede -Sonda $s -Resultado $r -Enderecos $end
    $txt = Get-TextoSondaRede -Sonda $s -Resultado $r -Estado $est -Enderecos $end -TimeoutSeg $TimeoutSeg
    $niv = if ($est -eq 'Ok') { 'Conforme' } elseif ($tipo -eq 'Gateway') { 'Info' } elseif ($est -eq 'Diferente') { 'Atencao' } elseif ($est -eq 'Falhou') { 'Falha' } else { 'SemDado' }
    return [pscustomobject]@{ Tipo = $tipo; Rotulo = "$($s.Rotulo)"; Alvo = "$($s.Alvo)"; Estado = $est; Nivel = $niv; Texto = $txt; Enderecos = $end
                              DuracaoMs = $(if ($r) { [int]$r.DuracaoMs } else { 0 }); ErroTipo = $(if ($r -and $r.ErroTipo) { "$($r.ErroTipo)" } else { $null }) }
}

function Get-EstadoSondaRede {
    <#
      PURA (8.0.0, da Get-InterpretacaoConectividade da 7.3.6): o estado de uma sonda — Ok; Diferente (o DNS do NCSI
      sem o endereço esperado, em IPv4 ou IPv6, ou o HTTP do NCSI com outro conteúdo; maiúsculas contam); Falhou
      (comprovada: NaoResolvido, Recusado, Outro); Esgotado (Timeout, outro erro ou sem resultado). -Enderecos: os do
      resultado, já sem caracteres de controle.
    #>
    param($Sonda, $Resultado = $null, [object[]]$Enderecos = @())
    $s = $Sonda; $r = $Resultado; $tipo = "$($s.Tipo)"; $end = $Enderecos
    $espDns = @("$($s.Esperado)", "$($s.EsperadoIPv6)" | Where-Object { $_ })
    $est = if (-not $r) { 'Esgotado' }
           elseif ($r.Sucesso -eq $true) {
               if ($tipo -eq 'DnsNcsi') { if (@($end | Where-Object { $espDns -contains $_ }).Count) { 'Ok' } else { 'Diferente' } }
               elseif ($tipo -eq 'HttpNcsi') { if ("$($r.Detalhe)".Trim() -ceq "$($s.Esperado)") { 'Ok' } else { 'Diferente' } }
               else { 'Ok' } }
           elseif ("$($r.ErroTipo)" -in @('NaoResolvido', 'Recusado', 'Outro')) { 'Falhou' }
           else { 'Esgotado' }
    return $est
}

function Get-TextoSondaRede {
    <#
      PURA (8.0.0, da Get-InterpretacaoConectividade da 7.3.6): o texto de uma sonda pelo estado — o tempo de resposta,
      o endereço esperado, o proxy, o conteúdo diferente ou o motivo da falha (o que veio da rede entra sem caracteres
      de controle); tempo esgotado ("prazo de N s") separado de "sem resultado". Gateway sem resposta é só informativo.
    #>
    param($Sonda, $Resultado = $null, [string]$Estado = '', [object[]]$Enderecos = @(), [int]$TimeoutSeg = 0)
    $s = $Sonda; $r = $Resultado; $tipo = "$($s.Tipo)"; $end = $Enderecos; $est = $Estado; $to = $TimeoutSeg
    $falha = @{ NaoResolvido = 'nome não resolvido'; Recusado = 'conexão recusada'; Outro = 'erro' }
    $porque = if ($r -and "$($r.Erro)") { "$($r.Erro)" -replace '\p{Cc}', '?' } else { '' }   # revisão: o que veio da rede não leva sequência de escape à tela nem ao log
    $txt = switch ($est) {
        'Ok' { if ($tipo -eq 'Gateway') { 'respondeu ao ping ({0} ms)' -f $r.DuracaoMs } elseif ($tipo -eq 'DnsNcsi') { 'resolveu o endereço esperado ({0})' -f $s.Esperado }
               elseif ($tipo -eq 'HttpNcsi') { 'conteúdo esperado{0}' -f $(if ($end.Count) { ' (pelo proxy {0})' -f $end[0] } else { ' (direto)' }) } else { 'conectou ({0} ms)' -f $r.DuracaoMs } }
        'Diferente' { if ($tipo -eq 'DnsNcsi') { 'respondeu {0} (esperado {1})' -f ($end -join ', '), $s.Esperado } else { 'outro conteúdo: "{0}"' -f ("$($r.Detalhe)" -replace '\p{Cc}', '?') } }
        'Falhou' { '{0}{1}' -f $falha["$($r.ErroTipo)"], $(if ($porque) { ': ' + $porque } else { '' }) }
        default { if ($r -and "$($r.ErroTipo)" -eq 'Timeout') { 'tempo esgotado ({0} s)' -f $to } elseif ($porque) { 'sem resultado: {0}' -f $porque } else { 'sem resultado' } }
    }
    if ($tipo -eq 'Gateway' -and $est -ne 'Ok') { $txt = 'sem resposta ao ping — informativo: muitos roteadores não respondem ({0})' -f $txt }
    return $txt
}

function Get-SituacaoConectividade {
    <#
      PURA (8.0.0, da Get-InterpretacaoConectividade da 7.3.6): inventário + plano + leituras das sondas -> o que decide
      o código: {OkInv, Situacao, Principal, TemPlano, Externos, Leituras, Dns, Http, Gateway, Tcp, EstadoDns,
      EstadoHttp (Ausente = sem a sonda), TcpOk, TcpFalhou, TcpEsgotado, TcpTimeout, ViaProxy, Internet}. TcpTimeout:
      tentado, sem resposta no prazo (o resto do TcpEsgotado é sem resultado). Internet: o HTTP ou algum TCP respondeu.
    #>
    param($Inventario, $Plano, [object[]]$Leituras = @())
    $ls = @($Leituras)
    $uma = { param([string]$T) @($ls | Where-Object { $_.Tipo -eq $T }) | Select-Object -First 1 }
    $dns = & $uma 'DnsNcsi'; $http = & $uma 'HttpNcsi'; $gwL = & $uma 'Gateway'
    $tcp = @($ls | Where-Object { $_.Tipo -eq 'Tcp' })
    $eD = if ($dns) { $dns.Estado } else { 'Ausente' }; $eH = if ($http) { $http.Estado } else { 'Ausente' }
    $tOk = @($tcp | Where-Object { $_.Estado -eq 'Ok' }).Count; $tFal = @($tcp | Where-Object { $_.Estado -eq 'Falhou' }).Count
    $tEsg = @($tcp | Where-Object { $_.Estado -eq 'Esgotado' }).Count
    $tTo = @($tcp | Where-Object { $_.Estado -eq 'Esgotado' -and $_.ErroTipo -eq 'Timeout' }).Count   # revisão: tentado, sem resposta no prazo (o resto do Esgotado é sem resultado)
    $okInv = [bool]($Inventario -and $Inventario.Consultado -eq $true -and $Inventario.Resumo)
    return [pscustomobject]@{
        OkInv = $okInv; Situacao = $(if ($okInv) { "$($Inventario.Resumo.Situacao)" } else { '' }); Principal = $(if ($okInv) { $Inventario.Principal } else { $null })
        TemPlano = [bool]$Plano; Externos = [bool]($Plano -and $Plano.Externos -eq $true); Leituras = $ls
        Dns = $dns; Http = $http; Gateway = $gwL; Tcp = $tcp; EstadoDns = $eD; EstadoHttp = $eH
        TcpOk = $tOk; TcpFalhou = $tFal; TcpEsgotado = $tEsg; TcpTimeout = $tTo
        ViaProxy = [bool]($http -and $eH -eq 'Ok' -and @($http.Enderecos).Count); Internet = (($eH -eq 'Ok') -or ($tOk -gt 0))
    }
}

function Get-CodigoConectividade {
    <#
      PURA (8.0.0, da Get-InterpretacaoConectividade da 7.3.6): a situação (Get-SituacaoConectividade) -> o código
      REDE_*; vale a 1ª regra, NA ORDEM da ajuda de Get-InterpretacaoConectividade. Sem inventário ou sem plano:
      REDE_INCONCLUSIVO (nunca OK).
    #>
    param($Situacao)
    $x = $Situacao; $eD = $x.EstadoDns; $eH = $x.EstadoHttp; $nTcp = @($x.Tcp).Count
    $cod = if (-not $x.OkInv -or -not $x.TemPlano) { 'REDE_INCONCLUSIVO' }
           elseif ($x.Situacao -in @('REDE_SEM_INTERFACE', 'REDE_APIPA', 'REDE_SEM_GATEWAY')) { $x.Situacao }
           elseif (-not $x.Externos) { 'REDE_EXTERNO_DESLIGADO' }
           elseif ($eD -eq 'Falhou') { 'REDE_DNS_FALHOU' }
           elseif ($eD -eq 'Diferente') { 'REDE_DNS_DIVERGENTE' }
           elseif ($eH -eq 'Diferente') { 'REDE_PORTAL_CATIVO' }
           elseif ($x.ViaProxy -and $nTcp -gt 0 -and ($x.TcpFalhou + $x.TcpTimeout) -eq $nTcp) { 'REDE_PROXY' }   # revisão: sonda sem resultado não prova que o direto não conecta
           elseif ($eD -eq 'Ok' -and $eH -eq 'Falhou' -and $x.TcpFalhou -eq $nTcp) { 'REDE_SAIDA_BLOQUEADA' }
           elseif ($x.Internet -and ($x.TcpFalhou -gt 0 -or $eH -eq 'Falhou')) { 'REDE_SERVICO_FALHOU' }
           elseif ($eD -eq 'Ok' -and $eH -eq 'Ok' -and $x.TcpOk -eq $nTcp) { 'REDE_OK' }
           else { 'REDE_INCONCLUSIVO' }
    return $cod
}

function Get-TextoConectividade {
    <#
      PURA (8.0.0, da Get-InterpretacaoConectividade da 7.3.6): código + situação -> {Nivel, Titulo, Texto,
      ProximoPasso} para a tela e o log local (podem citar endereços, o proxy e o começo da página interceptada).
      REDE_SERVICO_FALHOU e REDE_INCONCLUSIVO montam o texto em Get-TextoServicoFalhouRede e Get-TextoInconclusivoRede.
    #>
    param([string]$Codigo = '', $Situacao, [int]$TimeoutSeg = 0)
    $x = $Situacao; $p = $x.Principal; $tcp = @($x.Tcp); $dns = $x.Dns; $http = $x.Http; $gwL = $x.Gateway
    $tipoP = if ($p) { "$($p.Tipo)" } else { 'placa' }
    $gwTxt = if (-not $gwL) { 'não testado (sem gateway)' } elseif ($gwL.Estado -eq 'Ok') { 'respondeu ao ping' } else { 'não respondeu ao ping (informativo)' }
    $dica = 'Conexões de Rede: Win+R, ncpa.cpl'
    switch ($Codigo) {
        'REDE_SEM_INTERFACE' { $niv = 'Falha'; $tit = 'Nenhuma placa de rede conectada'
            $tx = 'Nenhuma placa física (cabo, Wi-Fi ou banda larga móvel) está conectada; adaptadores virtuais e de VPN não contam.'
            $pp = 'Confira o cabo ou ligue o Wi-Fi e conecte-se a uma rede ({0}).' -f $dica }
        'REDE_APIPA' { $niv = 'Falha'; $tit = 'Sem endereço do DHCP (APIPA)'
            $tx = 'A placa principal ({0}) ficou só com endereço 169.254.x.x: o roteador ou o servidor DHCP não respondeu.' -f $tipoP
            $pp = 'Reinicie o roteador ou reconecte o cabo ou o Wi-Fi; se continuar, verifique o servidor DHCP ({0}).' -f $dica }
        'REDE_SEM_GATEWAY' { $niv = 'Atencao'; $tit = 'Sem gateway padrão'
            $tx = 'A placa principal ({0}) não tem gateway padrão: sem ele o computador não sai da rede local (salvo por um proxy na própria rede).' -f $tipoP
            $pp = 'Confira o gateway na configuração IPv4 da placa ou a concessão do DHCP ({0}; Propriedades; Protocolo IP versão 4).' -f $dica }
        'REDE_EXTERNO_DESLIGADO' { $niv = 'Info'; $tit = 'Testes externos desligados'
            $tx = 'TestarConectividadeExterna=false no Config\config.json: só a configuração local e o gateway foram verificados. Gateway: {0}.' -f $gwTxt
            $pp = 'Para testar DNS, HTTP e os alvos, ligue TestarConectividadeExterna no config.json.' }
        'REDE_DNS_FALHOU' { $niv = 'Falha'; $tit = 'O DNS não resolve nomes'
            $tx = 'O nome de teste do Windows (dns.msftncsi.com) não foi resolvido: {0}.{1}' -f $dns.Texto, $(if ($x.ViaProxy) { ' O HTTP pelo proxy do sistema funcionou: programas que usam o proxy podem navegar.' } else { '' })
            $pp = 'Limpe o cache de DNS (item 3 deste menu) e teste de novo; se continuar, confira os servidores DNS da placa ou do roteador.' }
        'REDE_DNS_DIVERGENTE' { $niv = 'Atencao'; $tit = 'O DNS respondeu outro endereço'
            $tx = 'O nome de teste do Windows (dns.msftncsi.com) {0}: portal cativo (hotel, aeroporto) ou DNS filtrado.' -f $dns.Texto
            $pp = 'Abra um navegador para concluir o login do portal; em rede corporativa, confirme se o DNS é filtrado.' }
        'REDE_PORTAL_CATIVO' { $niv = 'Atencao'; $tit = 'Página interceptada (portal cativo ou filtro)'
            $tx = 'O teste HTTP do Windows devolveu {0}: portal cativo, proxy com autenticação ou filtro de conteúdo.' -f $http.Texto
            $pp = 'Abra um navegador e conclua o login do portal; em rede corporativa, confira o proxy.' }
        'REDE_PROXY' { $niv = 'Atencao'; $tit = 'A rede exige proxy'
            $tx = 'O HTTP do Windows funcionou pelo proxy do sistema, mas nenhum alvo TCP conectou direto ({0}): a rede provavelmente só permite saída pelo proxy.' -f (@($tcp | ForEach-Object { '{0} ({1})' -f $_.Alvo, $_.Estado.ToLowerInvariant() }) -join '; ')
            $pp = 'Programas que não usam o proxy do sistema podem falhar: confira o proxy (Win+I, Rede e Internet, Proxy) ou libere os destinos no firewall.' }
        'REDE_SAIDA_BLOQUEADA' { $niv = 'Falha'; $tit = 'Saída para a internet bloqueada'
            $tx = 'O DNS funciona, mas {0}: firewall, proxy obrigatório não configurado ou falta de rota para a internet.' -f $(if ($tcp.Count) { 'o HTTP do Windows e todos os alvos TCP falharam' } else { 'o HTTP do Windows falhou' })
            $pp = 'Confira o firewall e o proxy; teste em outra rede para isolar o problema.' }
        'REDE_SERVICO_FALHOU' { $niv = 'Atencao'; $tit = 'Um serviço não respondeu'
            $tx = Get-TextoServicoFalhouRede -Situacao $x
            $pp = 'Verifique a situação do serviço (página de status do provedor) ou se o firewall bloqueia esse destino.' }
        'REDE_OK' { $niv = 'Conforme'; $tit = 'Conectividade OK'
            $tx = 'DNS e HTTP do Windows e {0} alvo(s) TCP responderam. Gateway: {1}.' -f $tcp.Count, $gwTxt
            $pp = '' }
        default { $niv = 'SemDado'; $tit = 'Resultado inconclusivo'
            $inc = Get-TextoInconclusivoRede -Situacao $x -TimeoutSeg $TimeoutSeg
            $tx = $inc.Texto; $pp = $inc.ProximoPasso }
    }
    return [pscustomobject]@{ Nivel = $niv; Titulo = $tit; Texto = $tx; ProximoPasso = $pp }
}

function Get-TextoServicoFalhouRede {
    <#
      PURA (8.0.0, da Get-InterpretacaoConectividade da 7.3.6): o texto de REDE_SERVICO_FALHOU — o HTTP que falhou, os
      alvos que não conectaram, os sem resposta no prazo e os sem resultado, cada grupo em separado.
    #>
    param($Situacao)
    $x = $Situacao; $tcp = @($x.Tcp)
    $alvosEm = { param([string]$E) @($tcp | Where-Object { $_.Estado -eq $E } | ForEach-Object { $_.Alvo }) -join '; ' }
    $pt = @()
    if ($x.EstadoHttp -eq 'Falhou') { $pt += ('o teste HTTP do Windows (porta 80) falhou ({0}) — o ícone de rede pode mostrar "sem internet"' -f $x.Http.Texto) }
    if ($x.TcpFalhou) { $pt += ('não conectou: {0}' -f (& $alvosEm 'Falhou')) }
    $esgT = @($tcp | Where-Object { $_.Estado -eq 'Esgotado' })   # revisão: tempo esgotado e sem resultado em separado
    if ($x.TcpTimeout) { $pt += ('sem resposta no prazo: {0}' -f (@($esgT | Where-Object { $_.ErroTipo -eq 'Timeout' } | ForEach-Object { $_.Alvo }) -join '; ')) }
    if ($x.TcpEsgotado -gt $x.TcpTimeout) { $pt += ('sem resultado: {0}' -f (@($esgT | Where-Object { $_.ErroTipo -ne 'Timeout' } | ForEach-Object { $_.Alvo }) -join '; ')) }
    return ('A internet responde, mas {0}.' -f ($pt -join '; '))
}

function Get-TextoInconclusivoRede {
    <#
      PURA (8.0.0, da Get-InterpretacaoConectividade da 7.3.6): texto e próximo passo de REDE_INCONCLUSIVO -> {Texto,
      ProximoPasso}: sem inventário, sem plano ou as sondas que decidem sem resposta no prazo (tentadas) e sem resultado
      (runspace que falhou, não executada, não refeita), em separado — nenhum dos dois prova falha nem sucesso.
    #>
    param($Situacao, [int]$TimeoutSeg = 0)
    $x = $Situacao; $to = $TimeoutSeg
    # revisão: tempo esgotado (tentada, sem resposta no prazo) e sem resultado (runspace que falhou, não executada, não refeita) em separado
    $esg = @(@($x.Leituras) | Where-Object { $_.Tipo -ne 'Gateway' -and $_.Estado -eq 'Esgotado' })
    $esgPrazo = @($esg | Where-Object { $_.ErroTipo -eq 'Timeout' } | ForEach-Object { '{0} {1}' -f $_.Rotulo, $_.Alvo })
    $esgSem = @($esg | Where-Object { $_.ErroTipo -ne 'Timeout' } | ForEach-Object { '{0} {1}' -f $_.Rotulo, $_.Alvo })
    $pt = @(); if ($esgPrazo.Count) { $pt += ('sem resposta (prazo de {0} s): {1}' -f $to, ($esgPrazo -join '; ')) }
    if ($esgSem.Count -or -not $esgPrazo.Count) { $pt += $(if ($esgSem.Count) { 'sem resultado: {0}' -f ($esgSem -join '; ') } else { 'sem resultado' }) }
    $nota = if ($esgPrazo.Count -and $esgSem.Count) { 'Tempo esgotado e sonda sem resultado não provam falha nem sucesso.' } elseif ($esgPrazo.Count) { 'Tempo esgotado não prova falha nem sucesso.' } else { 'Sonda sem resultado não prova falha nem sucesso.' }
    $tx = if (-not $x.OkInv) { 'O inventário de rede não está disponível: nada foi concluído.' } elseif (-not $x.TemPlano) { 'Sem plano de sondas: nada foi concluído.' }
          else { '{0}{1}. {2}' -f $(if ($x.Internet) { 'A internet responde, mas ' } else { 'Sondas ' }), ($pt -join '; '), $nota }
    $pp = if (-not $x.OkInv -or -not $x.TemPlano -or -not $esgPrazo.Count) { 'Repita o teste; se repetir, confira o log desta execução.' }
          else { 'Repita o teste; se repetir, confira o firewall e o proxy (um bloqueio que descarta pacotes só aparece como tempo esgotado) ou aumente TimeoutConectividadeSegundos (até 30) no config.json.' }
    return [pscustomobject]@{ Texto = $tx; ProximoPasso = $pp }
}

function Get-EvidenciasConectividade {
    <#
      PURA (8.0.0, da Get-InterpretacaoConectividade da 7.3.6): as evidências GENÉRICAS do diagnóstico — tipos,
      contagens, o estado de cada sonda e os alvos do config.json; sem MAC, SSID, nome de placa nem IP. Interfaces com
      leitura incompleta contam; testes externos desligados e alvos inválidos ignorados aparecem.
    #>
    param($Inventario, $Plano, $Situacao)
    $x = $Situacao; $p = $x.Principal
    $ev = New-Object System.Collections.ArrayList
    if ($x.OkInv) {
        $rs = $Inventario.Resumo
        [void]$ev.Add(('interfaces: {0} conectada(s), {1} física(s) conectada(s), {2} com gateway' -f $rs.Conectadas, $rs.FisicasConectadas, $rs.ComGateway))
        if ($p) { [void]$ev.Add(('principal: {0}; DHCP {1}; gateway {2}; APIPA {3}' -f $p.Tipo, (ConvertTo-TextoSimNao $p.Dhcp), (ConvertTo-TextoSimNao $p.TemGateway), (ConvertTo-TextoSimNao $p.Apipa))) }
        [void]$ev.Add(('servidores DNS: {0}' -f @($rs.ServidoresDns).Count))
        if ($rs.ComErro) { [void]$ev.Add(('interfaces com leitura incompleta: {0}' -f $rs.ComErro)) }
    } else { [void]$ev.Add('inventário de rede: indisponível') }
    if ($Plano -and -not $x.Externos) { [void]$ev.Add('testes externos: desligados na configuração') }
    foreach ($l in @($x.Leituras)) {
        $q = if ($l.Tipo -eq 'Gateway') { 'gateway' } elseif ($l.Tipo -eq 'DnsNcsi') { 'dns ncsi' } elseif ($l.Tipo -eq 'HttpNcsi') { 'http ncsi' } else { 'tcp {0}' -f $l.Alvo }
        [void]$ev.Add(('{0}: {1}{2}' -f $q, $l.Estado, $(if ($l.Estado -in @('Falhou', 'Esgotado') -and $l.ErroTipo) { ' ({0})' -f $l.ErroTipo } elseif ($l.Tipo -eq 'HttpNcsi' -and $l.Estado -eq 'Ok' -and @($l.Enderecos).Count) { ' (proxy)' } else { '' })))
    }
    if ($Plano -and @($Plano.AlvosInvalidos).Count) { [void]$ev.Add(('alvos inválidos ignorados: {0}' -f @($Plano.AlvosInvalidos).Count)) }
    return @($ev)
}
