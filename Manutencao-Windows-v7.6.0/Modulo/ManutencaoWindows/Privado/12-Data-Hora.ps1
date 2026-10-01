# Manutenção Windows Unificada — módulo ManutencaoWindows (7.6.0)
# 12-Data-Hora
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 12 — DATA E HORA
# =============================================================================

function Get-FonteHoraAtual {
    <# Fonte de tempo atual segundo o W32Time (w32tm /query /source). #>
    $r = Invoke-NativeCommand -Arquivo 'w32tm.exe' -Argumentos @('/query', '/source')
    if ($r.ErroInicializacao) { return $null }
    return "$($r.Saida)".Trim()
}

function Test-FonteHoraDeRede {
    <#
      A fonte indica sincronização externa? "Local CMOS Clock" e
      "Free-running System Clock" (e equivalentes localizados) significam que a
      máquina NÃO está sincronizando. O provedor de integração de VM (Hyper-V)
      conta como fonte válida (relógio do host).
    #>
    param([string]$Fonte)
    # 7.4.0 — identificação POSITIVA, independente de idioma: é externa quando
    # a fonte é um host/IP (com ou sem ",0xN") ou o provedor de integração de
    # VM. Antes, a lista negativa ("CMOS", "Free-running", "Execução Livre")
    # falhava com texto localizado corrompido ("Execu��o Livre") e aceitava
    # qualquer frase desconhecida como fonte de rede.
    if ([string]::IsNullOrWhiteSpace($Fonte)) { return $false }
    $f = $Fonte.Trim()
    if ($f -match '^VM IC Time Synchronization Provider$') { return $true }
    if ($f -match '\s') { return $false }                        # frases (CMOS, execução livre, erros)
    if ($f -match '0x8007[0-9A-Fa-f]{4}') { return $false }
    $h = ($f -replace ',0x[0-9A-Fa-f]{1,8}$', '')
    if ($h -match '^\d{1,3}(\.\d{1,3}){3}$') { return $true }    # IPv4
    if ($h -match '^\[?[0-9A-Fa-f:]+\]?$' -and $h -match ':') { return $true }   # IPv6
    return ($h -match '^[A-Za-z0-9]([A-Za-z0-9\-]{0,62})(\.[A-Za-z0-9]([A-Za-z0-9\-]{0,62}))*$')
}

function Get-DecisaoSincronizacaoHora {
    <#
      Função PURA de decisão (testável): Realizado só com resync bem-sucedido E
      fonte posterior de rede. Retorno 0 com fonte local => PARCIAL.
    #>
    param([object]$CodigoResync, [string]$FonteDepois, [string]$ErroInicializacao)
    if ($ErroInicializacao) { return [pscustomobject]@{ Realizado = $false; Status = 'FALHOU'; Motivo = "w32tm não pôde ser iniciado: $ErroInicializacao" } }
    # Contrato mantido desde a 7.2.2: resync com retorno não zero => PARCIAL
    # (a execução segue; o resultado global fica SUCESSO PARCIAL / código 4).
    if ($CodigoResync -ne 0) { return [pscustomobject]@{ Realizado = $false; Status = 'PARCIAL'; Motivo = "w32tm /resync retornou $CodigoResync" } }
    if (-not (Test-FonteHoraDeRede -Fonte $FonteDepois)) {
        return [pscustomobject]@{ Realizado = $false; Status = 'PARCIAL'; Motivo = ("resync retornou 0, mas a fonte posterior não é externa ('{0}')" -f $FonteDepois) }
    }
    return [pscustomobject]@{ Realizado = $true; Status = 'CONCLUÍDO'; Motivo = "sincronizado com '$FonteDepois'" }
}

function Test-HoraGerenciadaPorPolitica {
    <#
      W32Time configurado por GPO/MDM: peers nunca são sobrescritos pela ferramenta.
      7.4.0 — falha ao LER a política não é "sem política": é tratada como
      gerenciada (peers preservados). Antes o erro era engolido e virava $false.
    #>
    foreach ($k in @('HKLM:\SOFTWARE\Policies\Microsoft\W32Time\Parameters', 'HKLM:\SOFTWARE\Policies\Microsoft\W32Time\TimeProviders\NtpClient')) {
        try {
            if (Test-Path -LiteralPath $k -ErrorAction Stop) {
                $p = Get-ItemProperty -LiteralPath $k -ErrorAction Stop
                if ($p.PSObject.Properties.Name -contains 'NtpServer' -or $p.PSObject.Properties.Name -contains 'Type' -or $p.PSObject.Properties.Name -contains 'Enabled') { return $true }
            }
        } catch {
            Write-Log ("Política do W32Time não verificável ({0}: {1}) — tratada como gerenciada; peers preservados." -f $k, (Get-ErroDescricao $_)) 'AVISO'
            return $true
        }
    }
    return $false
}

function Sync-SystemTime {
    <#
      7.3.0 — SINCRONIZAR é separado de RECONFIGURAR:
        - por padrão apenas sincroniza, preservando peers, GPO e hierarquia de
          domínio; peers só mudam com ReconfigurarPeersNTP=true e sem GPO;
        - sintaxe documentada: w32tm /resync /rediscover (o /force usado antes
          não consta da documentação oficial consultada);
        - Realizado exige resync 0 E fonte posterior externa;
        - flag por RunId: não repete no mesmo processo, exceto -ForcarNovaTentativa;
        - duração por Stopwatch (o relógio pode mudar no meio da operação);
        - nunca altera fuso horário nem vira fonte confiável sem as regras.
    #>
    param([string]$Origem = 'Menu', [switch]$ForcarNovaTentativa)

    Write-Titulo 'SINCRONIZAÇÃO DE DATA E HORA'
    $h = $Script:Estado.Hora
    if ($h -and $h.RunId -eq $Script:Estado.RunId -and $h.Realizado -and -not $ForcarNovaTentativa) {
        Write-Log ('Hora já sincronizada nesta execução (RunId {0}) às {1} — etapa não repetida.' -f $h.RunId, $h.Fim) 'INFO'
        return
    }

    $sw = [Diagnostics.Stopwatch]::StartNew()
    $inicio = Get-Date
    $registro = [ordered]@{ RunId = $Script:Estado.RunId; Origem = $Origem; Tentado = $false; Realizado = $false; Simulado = $false; ValidadoUtc = $null
                            FonteAntes = $null; FonteDepois = $null; CodigoResync = $null; Alteracoes = @()
                            Inicio = $inicio.ToString('o'); Fim = $null; DuracaoSegundos = 0
                            Tentativas = $(if ($h -and $h.RunId -eq $Script:Estado.RunId) { [int]$h.Tentativas + 1 } else { 1 }) }

    $fonteAntes = Get-FonteHoraAtual
    $registro.FonteAntes = $fonteAntes
    Write-Log ('Fonte de tempo atual: {0}' -f $(if ($fonteAntes) { $fonteAntes } else { 'indisponível' })) 'INFO'

    if ($Script:Estado.ModoEfetivo -eq 'Auditoria') {
        Write-Log 'Modo Auditoria: nenhuma alteração em serviços, peers ou relógio.' 'SKIP'
        Set-StatusModulo 'Data/hora' 'NÃO APLICÁVEL' -Motivo 'auditoria: somente leitura da fonte' -Realizado $false -Evidencias @("fonte: $fonteAntes")
        return
    }
    if (-not $Script:Ambiente.Administrador) {
        Write-Log 'Sincronização exige elevação — NÃO realizada.' 'SKIP'
        Set-StatusModulo 'Data/hora' 'BLOQUEADO' -Motivo 'privilégios insuficientes' -Realizado $false
        $registro.Fim = (Get-Date).ToString('o'); $Script:Estado.Hora = [pscustomobject]$registro
        return
    }

    $gerenciadoPolitica = Test-HoraGerenciadaPorPolitica
    $emDominio = [bool]$Script:Ambiente.PartOfDomain
    $reconfigurar = [bool]$Script:Config.ReconfigurarPeersNTP -and -not $gerenciadoPolitica -and ((-not $emDominio) -or [bool]$Script:Config.ConfigurarNTPEmDominio)
    $reliable = [bool]$Script:Config.MarcarComoFonteConfiavel -and ($Script:Ambiente.PapelMaquina -ge 4)

    if ($gerenciadoPolitica) { Write-Log 'W32Time configurado por política (GPO/MDM): peers preservados.' 'INFO' }
    elseif (-not $Script:Config.ReconfigurarPeersNTP) { Write-Log 'ReconfigurarPeersNTP=false: configuração efetiva de peers preservada; apenas sincronização.' 'INFO' }
    if ($Script:Config.MarcarComoFonteConfiavel -and -not $reliable) {
        Write-Log ("RECUSADO: /reliable:YES não faz sentido em '{0}'." -f $Script:Ambiente.PapelMaquinaTexto) 'AVISO'
    }

    if ($Script:Estado.Simulacao) {
        Write-Log '[SIMULAÇÃO] Seria verificado o serviço w32time (sem alterar tipo de inicialização salvo se desabilitado).' 'SIM'
        if ($reconfigurar) { Write-Log ("[SIMULAÇÃO] Peers seriam definidos: {0}" -f $Script:Config.ServidoresNTP) 'SIM' }
        if ($reliable) { Write-Log '[SIMULAÇÃO] /reliable:YES seria aplicado (controlador de domínio).' 'SIM' }
        Write-Log '[SIMULAÇÃO] Seria executado: w32tm /resync /rediscover' 'SIM'
        $registro.Simulado = $true; $registro.Fim = (Get-Date).ToString('o'); $registro.DuracaoSegundos = [Math]::Round($sw.Elapsed.TotalSeconds, 1)
        $Script:Estado.Hora = [pscustomobject]$registro   # Simulado não impede execução real posterior
        Set-StatusModulo 'Data/hora' 'SIMULADO' -Motivo 'simulação' -Realizado $false
        return
    }

    $registro.Tentado = $true
    $alterouConfig = $false

    # Serviço: só muda o tipo de inicialização se estiver DESABILITADO.
    try {
        $svc = Get-Service -Name w32time -ErrorAction Stop
        $tipo = $null
        try { $tipo = (Get-CimInstance -ClassName Win32_Service -Filter "Name='w32time'" -ErrorAction Stop).StartMode } catch { }
        if ($tipo -eq 'Disabled') {
            $r = Invoke-NativeCommand -Arquivo 'sc.exe' -Argumentos @('config', 'w32time', 'start=', 'demand')
            if ($r.Sucesso) { $registro.Alteracoes += 'w32time: Disabled -> Manual'; Write-Log 'ALTERAÇÃO: w32time estava DESABILITADO; passou para inicialização manual.' 'AVISO' }
            else { Write-Log ('Falha ao habilitar o w32time (código {0}).' -f $r.Codigo) 'ERRO' }
        }
        if ($svc.Status -ne 'Running') {
            Start-Service -Name w32time -ErrorAction Stop
            $registro.Alteracoes += 'w32time iniciado'
            Write-Log 'Serviço w32time iniciado.' 'OK'
        }
    } catch {
        Write-Log ('Não foi possível preparar o w32time: {0}' -f (Get-ErroDescricao $_)) 'ERRO'
        $registro.Fim = (Get-Date).ToString('o'); $registro.DuracaoSegundos = [Math]::Round($sw.Elapsed.TotalSeconds, 1)
        $Script:Estado.Hora = [pscustomobject]$registro
        Set-StatusModulo 'Data/hora' 'FALHOU' -Motivo 'serviço w32time indisponível' -Realizado $false -Tentado $true -DuracaoSegundos $sw.Elapsed.TotalSeconds
        return
    }

    if ($reconfigurar) {
        $r = Invoke-NativeCommand -Arquivo 'w32tm.exe' -Argumentos @('/config', "/manualpeerlist:$($Script:Config.ServidoresNTP)", '/syncfromflags:manual', '/update')
        if ($r.Sucesso) { $alterouConfig = $true; $registro.Alteracoes += "peers: $($Script:Config.ServidoresNTP)"; Write-Log ("ALTERAÇÃO: peers NTP definidos como '{0}'." -f $Script:Config.ServidoresNTP) 'OK' }
        else { Write-Log ('Falha ao configurar peers (código {0}): {1}' -f $r.Codigo, $r.Saida) 'ERRO' }
    }
    if ($reliable) {
        $r = Invoke-NativeCommand -Arquivo 'w32tm.exe' -Argumentos @('/config', '/reliable:YES', '/update')
        if ($r.Sucesso) { $alterouConfig = $true; $registro.Alteracoes += '/reliable:YES'; Write-Log 'ALTERAÇÃO: /reliable:YES aplicado.' 'OK' }
        else { Write-Log ('Falha ao aplicar /reliable:YES (código {0}).' -f $r.Codigo) 'ERRO' }
    }
    if ($alterouConfig) {
        try { Restart-Service -Name w32time -Force -ErrorAction Stop; Write-Log 'w32time reiniciado para aplicar a configuração.' 'INFO' }
        catch { Write-Log ('Falha ao reiniciar o w32time após alterar a configuração: {0}' -f (Get-ErroDescricao $_)) 'ERRO' }
    }

    $rs = Invoke-NativeCommand -Arquivo 'w32tm.exe' -Argumentos @('/resync', '/rediscover')
    $registro.CodigoResync = $rs.Codigo
    $fonteDepois = Get-FonteHoraAtual
    $registro.FonteDepois = $fonteDepois

    $dec = Get-DecisaoSincronizacaoHora -CodigoResync $rs.Codigo -FonteDepois $fonteDepois -ErroInicializacao $rs.ErroInicializacao
    $registro.Realizado = $dec.Realizado
    # 7.4.0 — momento MONOTÔNICO da sincronização: base da validade da evidência.
    $registro.ConcluidoEmSeg = Get-SegundosMonotonicos
    # rc3 — UTC VALIDADO pela sincronização, lido junto com o instante monotônico:
    # os dois formam a prova usada como âncora (Get-AvaliacaoAncoraTemporal).
    # Sem sincronização realizada, não há UTC validado.
    $registro.ValidadoUtc = $(if ($dec.Realizado) { Get-RelogioParedeUtc } else { $null })
    $sw.Stop()
    $registro.Fim = (Get-Date).ToString('o'); $registro.DuracaoSegundos = [Math]::Round($sw.Elapsed.TotalSeconds, 1)
    $Script:Estado.Hora = [pscustomobject]$registro

    Write-Log ('Resultado: {0} — {1}' -f $dec.Status, $dec.Motivo) $(if ($dec.Realizado) { 'OK' } else { 'AVISO' })
    Write-Log ('Fonte depois: {0}' -f $(if ($fonteDepois) { $fonteDepois } else { 'INDISPONÍVEL' })) $(if ($fonteDepois) { 'INFO' } else { 'AVISO' })
    Set-StatusModulo 'Data/hora' $dec.Status -Motivo $dec.Motivo -Realizado $dec.Realizado -Tentado $true -CodigoNativo $rs.Codigo `
        -Evidencias @("fonte antes: $fonteAntes", "fonte depois: $fonteDepois", ("alterações: {0}" -f (($registro.Alteracoes) -join '; '))) `
        -Inicio $inicio -Fim (Get-Date) -DuracaoSegundos $registro.DuracaoSegundos

    if (-not $Silencioso) {
        $agora = Get-Date
        Write-Host ''
        Write-Host ("   Data ..: {0}" -f $agora.ToString('dd/MM/yyyy')) -ForegroundColor $(if ($dec.Realizado) { 'Green' } else { 'Yellow' })
        Write-Host ("   Hora ..: {0}" -f $agora.ToString('HH:mm:ss')) -ForegroundColor $(if ($dec.Realizado) { 'Green' } else { 'Yellow' })
        Write-Host ("   Fonte .: {0}" -f $(if ($fonteDepois) { $fonteDepois } else { 'indisponível' })) -ForegroundColor $(if ($dec.Realizado) { 'Green' } else { 'Yellow' })
    }
}

function Get-DecisaoReferenciaTemporal {
    <#
      Função PURA (7.4.0): o relógio pode sustentar uma exclusão POR IDADE?
      Só há evidência válida quando, dentro da janela de validade (medida em
      tempo monotônico):
        (a) houve sincronização REALIZADA nesta execução (resync 0 e fonte
            posterior externa), ou
        (b) o desvio foi MEDIDO contra um servidor de tempo e |desvio| <= limite.
      "Fonte de rede configurada" NÃO é evidência (era aceita pela 7.3.0).
      Bloqueia sempre: ano anterior ao mínimo, perfil com uso no futuro,
      desvio medido acima do limite, evidência expirada.
      Limites padrão (configuráveis e documentados): desvio 300 s (tolerância
      padrão do Kerberos); validade 60 min.
    #>
    param(
        [datetime]$AgoraUtc,
        [int]$AnoMinimo = 2026,
        [int]$PerfisFuturos = 0,
        [bool]$SincRealizada = $false,
        [object]$SincIdadeSeg = $null,
        [object]$DesvioSeg = $null,
        [object]$DesvioIdadeSeg = $null,
        [string]$Servidor = '',
        [int]$LimiteDesvioSeg = 300,
        [int]$ValidadeSeg = 3600
    )
    $saida = { param($Ok, $Cod, $Mot, $Ev = $null, $Rest = 0) [pscustomobject]@{ Confiavel = [bool]$Ok; Codigo = $Cod; Motivo = $Mot; Evidencia = $Ev; RestanteSeg = [double]$Rest } }
    if ($AgoraUtc.Year -lt $AnoMinimo) { return (& $saida $false 'ATRASADO' ('ano {0} anterior a {1} — relógio atrasado' -f $AgoraUtc.Year, $AnoMinimo)) }
    if ($PerfisFuturos -gt 0) { return (& $saida $false 'ATRASADO' ('{0} perfil(is) com último uso no futuro — relógio possivelmente atrasado' -f $PerfisFuturos)) }
    if ($null -ne $DesvioSeg -and $null -ne $DesvioIdadeSeg -and [double]$DesvioIdadeSeg -le $ValidadeSeg) {
        $abs = [Math]::Abs([double]$DesvioSeg)
        if ($abs -gt $LimiteDesvioSeg) {
            return (& $saida $false 'DESVIO' ('desvio medido de {0:N1} s em relação a {1} excede o limite de {2} s' -f [double]$DesvioSeg, $Servidor, $LimiteDesvioSeg))
        }
        return (& $saida $true 'MEDIDO' ('desvio medido de {0:N3} s em relação a {1} (limite {2} s)' -f [double]$DesvioSeg, $Servidor, $LimiteDesvioSeg) 'Desvio' ($ValidadeSeg - [double]$DesvioIdadeSeg))
    }
    if ($SincRealizada -and $null -ne $SincIdadeSeg -and [double]$SincIdadeSeg -le $ValidadeSeg) {
        return (& $saida $true 'SINCRONIZADO' 'sincronização realizada nesta execução' 'Sincronizacao' ($ValidadeSeg - [double]$SincIdadeSeg))
    }
    if ($SincRealizada -or $null -ne $DesvioSeg) { return (& $saida $false 'EXPIRADA' ('evidência temporal mais antiga que {0} min' -f [int]($ValidadeSeg / 60))) }
    return (& $saida $false 'SEM_PROVA' 'sem sincronização realizada nem desvio medido — fonte configurada não comprova o horário')
}

function Measure-DesvioRelogio {
    <#
      Efeito de REDE, somente leitura (7.4.0): mede o desvio do relógio local
      com "w32tm /stripchart /dataonly" (não altera o relógio nem o W32Time).
      Servidores: a fonte atual, se for de rede, e depois os de ServidoresNTP.
      rc4 — cada amostra é uma chamada própria (/samples:1), VINCULADA ao
      relógio de parede e ao monotônico lidos imediatamente antes e depois
      dela (AmostrasDetalhe). A medição só descreve o relógio; quem decide se
      ela vale como evidência é Get-AvaliacaoMedicaoDesvio (continuidade,
      concordância das amostras, limite).
      Retorna Medido, DesvioSegundos (mediana), Servidor, Amostras (quantidade),
      AmostrasDetalhe, Erro.
    #>
    $servidores = @()
    $fonte = Get-FonteHoraAtual
    if (Test-FonteHoraDeRede -Fonte $fonte) { $servidores += ($fonte.Trim() -replace ',0x[0-9A-Fa-f]{1,8}$', '') }
    foreach ($p in (@("$($Script:Config.ServidoresNTP)" -split '\s+') | Where-Object { $_ })) { $servidores += ($p -replace ',0x[0-9A-Fa-f]{1,8}$', '') }
    $servidores = @($servidores | Where-Object { $_ -and $_ -notmatch 'VM IC' } | Select-Object -Unique)
    $minimo = [Math]::Max(1, [int]$Script:MinimoAmostrasDesvio)
    $erros = @()
    foreach ($s in $servidores) {
        $det = @()
        for ($k = 1; $k -le 3; $k++) {
            $pa = Get-RelogioParedeUtc; $ma = Get-SegundosMonotonicos
            $r = Invoke-NativeCommand -Arquivo 'w32tm.exe' -Argumentos @('/stripchart', "/computer:$s", '/dataonly', '/samples:1')
            $pd = Get-RelogioParedeUtc; $md = Get-SegundosMonotonicos
            if ($r.ErroInicializacao) { $erros += "$s`: $($r.ErroInicializacao)"; break }
            $v = $null
            foreach ($l in @($r.Linhas)) {
                if ("$l" -match '^\s*\d{1,2}:\d{2}:\d{2}\s*,\s*([+-]?\d+(?:[.,]\d+)?)s\s*$') {
                    $v = [double]::Parse(($Matches[1] -replace ',', '.'), [Globalization.CultureInfo]::InvariantCulture); break
                }
            }
            if ($null -eq $v) { $erros += "$s`: amostra $k sem valor válido (código $($r.Codigo))"; break }
            $det += [pscustomobject]@{ Indice = $k; DesvioSeg = $v; ParedeAntesUtc = $pa; MonoAntes = $ma; ParedeDepoisUtc = $pd; MonoDepois = $md }
        }
        if ($det.Count -ge $minimo) {
            $ord = @($det | ForEach-Object { $_.DesvioSeg } | Sort-Object)
            $mediana = $ord[[int][Math]::Floor(($ord.Count - 1) / 2)]
            return [pscustomobject]@{ Medido = $true; DesvioSegundos = $mediana; Servidor = $s; Amostras = $det.Count; AmostrasDetalhe = @($det)
                                      Erro = $(if ($erros) { $erros -join ' | ' } else { $null }) }
        }
        if ($det.Count) { $erros += "$s`: só $($det.Count) amostra(s)" }
    }
    return [pscustomobject]@{ Medido = $false; DesvioSegundos = $null; Servidor = $null; Amostras = 0; AmostrasDetalhe = @()
                              Erro = $(if ($erros) { $erros -join ' | ' } else { 'nenhum servidor de tempo disponível' }) }
}

function Get-AvaliacaoAncoraTemporal {
    <#
      Função PURA (rc3): a âncora armazenada ou a prova de sincronização desta
      execução ainda sustentam a referência temporal AGORA — sem medir nada?
      Candidatos, em ordem: (1) âncora armazenada; (2) prova de sincronização
      (Estado.Hora com RunId, Realizado, ConcluidoEmSeg e ValidadoUtc).
      Um candidato só é VIGENTE quando: é desta execução (RunId), o instante
      monotônico da prova não está no futuro, está dentro da validade e o
      relógio de parede está a no máximo LimiteDesvioSeg da referência
      validada (Utc + tempo monotônico decorrido desde a prova).
      Códigos: VIGENTE | SALTO | INCOERENTE | INCOMPLETA | EXPIRADA | RUNID | SEM_PROVA.
      Nunca cria referência a partir do relógio de parede.
    #>
    param($Ancora, $Hora, [string]$RunId, [datetime]$ParedeUtc, [double]$AgoraSeg, [int]$LimiteDesvioSeg = 300, [int]$ValidadeSeg = 3600)
    $avaliar = { param($C)
        if ("$($C.RunId)" -ne $RunId) { return [pscustomobject]@{ Codigo = 'RUNID'; Motivo = ('evidência de outra execução (RunId {0})' -f $C.RunId); ReferenciaUtc = $null; SaltoSeg = $null } }
        if ([double]$C.Seg -gt ($AgoraSeg + 1)) {
            return [pscustomobject]@{ Codigo = 'INCOERENTE'; Motivo = ('instante monotônico da evidência ({0:N1} s) posterior ao atual ({1:N1} s)' -f [double]$C.Seg, $AgoraSeg); ReferenciaUtc = $null; SaltoSeg = $null } }
        if ($null -eq $C.ValidoAteSeg -or $AgoraSeg -gt [double]$C.ValidoAteSeg) {
            return [pscustomobject]@{ Codigo = 'EXPIRADA'; Motivo = ('evidência ({0}) expirada' -f $C.Origem); ReferenciaUtc = $null; SaltoSeg = $null } }
        $ref = ([datetime]$C.Utc).AddSeconds($AgoraSeg - [double]$C.Seg)
        $salto = ($ParedeUtc - $ref).TotalSeconds
        if ([Math]::Abs($salto) -gt $LimiteDesvioSeg) {
            return [pscustomobject]@{ Codigo = 'SALTO'; ReferenciaUtc = $ref; SaltoSeg = $salto
                Motivo = ('relógio do sistema {0} {1:N0} s em relação à referência validada ({2:yyyy-MM-dd HH:mm:ss} UTC) — acima do limite de {3} s' -f $(if ($salto -gt 0) { 'adiantou' } else { 'atrasou' }), [Math]::Abs($salto), $ref, $LimiteDesvioSeg) } }
        return [pscustomobject]@{ Codigo = 'VIGENTE'; Motivo = ('referência validada ({0}) vigente; relógio do sistema a {1:N1} s' -f $C.Origem, $salto); ReferenciaUtc = $ref; SaltoSeg = $salto }
    }
    $campos = { param($O) if ($O -is [System.Collections.IDictionary]) { @($O.Keys) } else { @($O.PSObject.Properties.Name) } }
    $candidatos = @(); $problemas = @()
    if ($Ancora) {
        $cp = & $campos $Ancora
        if (@('Utc', 'Seg', 'RunId') | Where-Object { $cp -notcontains $_ -or $null -eq $Ancora.$_ }) {
            $problemas += [pscustomobject]@{ Codigo = 'INCOERENTE'; Motivo = 'âncora temporal incompleta (Utc, Seg e RunId são obrigatórios)'; ReferenciaUtc = $null; SaltoSeg = $null }
        } else {
            $candidatos += [pscustomobject]@{ Utc = [datetime]$Ancora.Utc; Seg = [double]$Ancora.Seg; Origem = "$($Ancora.Origem)"; RunId = "$($Ancora.RunId)"
                                              ValidoAteSeg = $(if ($cp -contains 'ValidoAteSeg') { $Ancora.ValidoAteSeg } else { $null })
                                              DesvioSeg = $(if ($cp -contains 'DesvioSeg') { $Ancora.DesvioSeg } else { $null }); Servidor = $(if ($cp -contains 'Servidor') { $Ancora.Servidor } else { $null }) }
        }
    }
    if ($Hora -and $Hora.Realizado -eq $true) {
        $ch = & $campos $Hora
        if (($ch -notcontains 'ValidadoUtc') -or ($null -eq $Hora.ValidadoUtc) -or ($ch -notcontains 'ConcluidoEmSeg') -or ($null -eq $Hora.ConcluidoEmSeg)) {
            $problemas += [pscustomobject]@{ Codigo = 'INCOMPLETA'; Motivo = 'prova de sincronização sem UTC validado ou sem instante monotônico'; ReferenciaUtc = $null; SaltoSeg = $null }
        } else {
            $candidatos += [pscustomobject]@{ Utc = [datetime]$Hora.ValidadoUtc; Seg = [double]$Hora.ConcluidoEmSeg; Origem = 'Sincronizacao'; RunId = "$($Hora.RunId)"
                                              ValidoAteSeg = [double]$Hora.ConcluidoEmSeg + $ValidadeSeg; DesvioSeg = $null; Servidor = "$($Hora.FonteDepois)" }
        }
    }
    foreach ($c in $candidatos) {
        $r = & $avaliar $c
        if ($r.Codigo -eq 'VIGENTE') {
            return [pscustomobject]@{ Utilizavel = $true; Codigo = 'VIGENTE'; Motivo = $r.Motivo; Ancora = $c; ReferenciaUtc = $r.ReferenciaUtc; SaltoSeg = $r.SaltoSeg }
        }
        $problemas += $r
    }
    if ($problemas.Count -eq 0) {
        return [pscustomobject]@{ Utilizavel = $false; Codigo = 'SEM_PROVA'; Motivo = 'nenhuma âncora nem prova de sincronização desta execução'; Ancora = $null; ReferenciaUtc = $null; SaltoSeg = $null }
    }
    foreach ($cod in 'SALTO', 'INCOERENTE', 'INCOMPLETA', 'EXPIRADA', 'RUNID') {
        $p = @($problemas | Where-Object { $_.Codigo -eq $cod })
        if ($p.Count) { return [pscustomobject]@{ Utilizavel = $false; Codigo = $cod; Motivo = $p[0].Motivo; Ancora = $null; ReferenciaUtc = $p[0].ReferenciaUtc; SaltoSeg = $p[0].SaltoSeg } }
    }
}

function Get-DescontinuidadeRelogio {
    <#
      PURA (rc4): entre duas leituras (relógio de PAREDE em UTC, relógio
      MONOTÔNICO em segundos), o relógio de parede avançou o mesmo que o
      monotônico, dentro de ToleranciaSeg? Devolve $null quando contínuo;
      senão Tipo 'SALTO' (SaltoSeg = avanço da parede - avanço do monotônico;
      positivo = adiantou) ou 'INCOERENTE' (o monotônico voltou).
    #>
    param([datetime]$ParedeA, [double]$MonoA, [datetime]$ParedeB, [double]$MonoB, [double]$ToleranciaSeg = 2.0)
    $dm = $MonoB - $MonoA
    if ($dm -lt -0.001) { return [pscustomobject]@{ Tipo = 'INCOERENTE'; SaltoSeg = $null; DeltaMonoSeg = $dm } }
    $salto = ($ParedeB - $ParedeA).TotalSeconds - $dm
    if ([Math]::Abs($salto) -gt $ToleranciaSeg) { return [pscustomobject]@{ Tipo = 'SALTO'; SaltoSeg = $salto; DeltaMonoSeg = $dm } }
    return $null
}

function Get-AvaliacaoMedicaoDesvio {
    <#
      PURA (rc4): a medição de desvio (Measure-DesvioRelogio) pode virar
      evidência temporal? Corrige a associação temporal da rc3, que ligava o
      desvio a uma leitura do relógio de parede feita DEPOIS da coleta, sem
      comprovar continuidade (um salto durante a coleta virava referência).
      Cadeia de leituras (parede UTC, monotônico): antes da coleta -> antes e
      depois de CADA amostra -> depois da coleta. Entre pontos consecutivos o
      relógio de parede precisa avançar o mesmo que o monotônico (tolerância
      ToleranciaSeg) e o monotônico nunca volta. Além disso: pelo menos
      MinAmostras amostras vinculadas, TODAS com |desvio| <= LimiteDesvioSeg e
      concordantes entre si (amplitude <= ToleranciaSeg) — amostras de antes de
      um salto não "salvam" a mediana. Só então a âncora é o ÚLTIMO ponto
      verificado (depois da coleta); quem cria a âncora ainda confere a
      continuidade até o instante da criação (Test-ReferenciaTemporal).
      O horário de retorno da medição nunca é usado como prova.
      Códigos: MEDIDO | SEM_MEDICAO | AMOSTRA_SEM_VINCULO | AMOSTRAS_INSUFICIENTES
               | SALTO_MEDICAO | INCOERENTE | DESVIO | AMOSTRAS_DIVERGENTES
    #>
    param($Medicao, [datetime]$ParedeAntesUtc, [double]$MonoAntes, [datetime]$ParedeDepoisUtc, [double]$MonoDepois,
          [int]$LimiteDesvioSeg = 300, [double]$ToleranciaSeg = 2.0, [int]$MinAmostras = 2)
    $servidor = if ($Medicao) { "$($Medicao.Servidor)" } else { '' }
    $saida = { param($Ok, $Cod, $Mot, $Desvio = $null, $N = 0)
        [pscustomobject]@{ Aceita = [bool]$Ok; Codigo = $Cod; Motivo = $Mot; DesvioSeg = $Desvio; Amostras = $N; Servidor = $servidor
                           AncoraUtc = $(if ($Ok) { $ParedeDepoisUtc } else { $null }); AncoraSeg = $(if ($Ok) { $MonoDepois } else { $null }) } }
    if (-not $Medicao -or $Medicao.Medido -ne $true) {
        return (& $saida $false 'SEM_MEDICAO' ('medição de desvio indisponível{0}' -f $(if ($Medicao -and $Medicao.Erro) { ': ' + $Medicao.Erro } else { '' })))
    }
    $ehNumero = { param($x) ($x -is [double]) -or ($x -is [int]) -or ($x -is [long]) -or ($x -is [decimal]) -or ($x -is [single]) }
    $temDetalhe = if ($Medicao -is [System.Collections.IDictionary]) { $Medicao.Contains('AmostrasDetalhe') } else { @($Medicao.PSObject.Properties.Name) -contains 'AmostrasDetalhe' }
    $det = @(); if ($temDetalhe) { $det = @($Medicao.AmostrasDetalhe | Where-Object { $null -ne $_ }) }
    foreach ($a in $det) {
        if (-not (& $ehNumero $a.DesvioSeg) -or -not ($a.ParedeAntesUtc -is [datetime]) -or -not ($a.ParedeDepoisUtc -is [datetime]) -or
            -not (& $ehNumero $a.MonoAntes) -or -not (& $ehNumero $a.MonoDepois)) {
            return (& $saida $false 'AMOSTRA_SEM_VINCULO' 'amostra de desvio sem o relógio de parede e o monotônico correspondentes — não comprova o horário')
        }
    }
    if ($det.Count -lt $MinAmostras) {
        return (& $saida $false 'AMOSTRAS_INSUFICIENTES' ('{0} amostra(s) de desvio vinculada(s) ao relógio; mínimo {1}' -f $det.Count, $MinAmostras) $null $det.Count)
    }
    $pontos = New-Object System.Collections.ArrayList
    [void]$pontos.Add([pscustomobject]@{ P = $ParedeAntesUtc; M = $MonoAntes; Rotulo = 'o início da coleta' })
    $i = 0
    foreach ($a in $det) {
        $i++
        [void]$pontos.Add([pscustomobject]@{ P = [datetime]$a.ParedeAntesUtc; M = [double]$a.MonoAntes; Rotulo = ('o início da amostra {0}' -f $i) })
        [void]$pontos.Add([pscustomobject]@{ P = [datetime]$a.ParedeDepoisUtc; M = [double]$a.MonoDepois; Rotulo = ('o fim da amostra {0}' -f $i) })
    }
    [void]$pontos.Add([pscustomobject]@{ P = $ParedeDepoisUtc; M = $MonoDepois; Rotulo = 'o fim da coleta' })
    for ($j = 1; $j -lt $pontos.Count; $j++) {
        $d = Get-DescontinuidadeRelogio -ParedeA $pontos[$j - 1].P -MonoA $pontos[$j - 1].M -ParedeB $pontos[$j].P -MonoB $pontos[$j].M -ToleranciaSeg $ToleranciaSeg
        if (-not $d) { continue }
        $trecho = 'entre {0} e {1}' -f $pontos[$j - 1].Rotulo, $pontos[$j].Rotulo
        if ($d.Tipo -eq 'INCOERENTE') {
            return (& $saida $false 'INCOERENTE' ('relógio monotônico voltou {0:N1} s {1} — leituras incoerentes' -f [Math]::Abs($d.DeltaMonoSeg), $trecho) $null $det.Count)
        }
        return (& $saida $false 'SALTO_MEDICAO' ('relógio do sistema {0} {1:N0} s {2} (tolerância {3} s) — a medição não descreve o relógio atual' -f $(if ($d.SaltoSeg -gt 0) { 'adiantou' } else { 'atrasou' }), [Math]::Abs($d.SaltoSeg), $trecho, $ToleranciaSeg) $null $det.Count)
    }
    # Acumulado: passos pequenos (cada um dentro da tolerância) não podem somar
    # um salto — cada ponto é comparado também com o início da coleta.
    for ($j = 2; $j -lt $pontos.Count; $j++) {
        $d = Get-DescontinuidadeRelogio -ParedeA $pontos[0].P -MonoA $pontos[0].M -ParedeB $pontos[$j].P -MonoB $pontos[$j].M -ToleranciaSeg $ToleranciaSeg
        if ($d -and $d.Tipo -eq 'SALTO') {
            return (& $saida $false 'SALTO_MEDICAO' ('relógio do sistema {0} {1:N1} s acumulados entre o início da coleta e {2} (tolerância {3} s)' -f $(if ($d.SaltoSeg -gt 0) { 'adiantou' } else { 'atrasou' }), [Math]::Abs($d.SaltoSeg), $pontos[$j].Rotulo, $ToleranciaSeg) $null $det.Count)
        }
    }
    $vals = @($det | ForEach-Object { [double]$_.DesvioSeg })
    $fora = @($vals | Where-Object { [Math]::Abs($_) -gt $LimiteDesvioSeg })
    if ($fora.Count) {
        return (& $saida $false 'DESVIO' ('amostra com desvio de {0:N1} s em relação a {1} excede o limite de {2} s' -f $fora[0], $servidor, $LimiteDesvioSeg) $null $det.Count)
    }
    $ord = @($vals | Sort-Object)
    $amplitude = $ord[$ord.Count - 1] - $ord[0]
    if ($amplitude -gt $ToleranciaSeg) {
        return (& $saida $false 'AMOSTRAS_DIVERGENTES' ('amostras de desvio divergem {0:N1} s entre si (tolerância {1} s) — possível mudança do relógio durante a coleta' -f $amplitude, $ToleranciaSeg) $null $det.Count)
    }
    $mediana = $ord[[int][Math]::Floor(($ord.Count - 1) / 2)]
    return (& $saida $true 'MEDIDO' ('desvio medido de {0:N3} s em relação a {1} ({2} amostras vinculadas ao relógio; limite {3} s)' -f $mediana, $servidor, $det.Count, $LimiteDesvioSeg) $mediana $det.Count)
}

function Test-ReferenciaTemporal {
    <#
      Coleta a evidência temporal e decide com Get-DecisaoReferenciaTemporal.
      rc3 — corrige o QA-01 (a rc2 reassociava a prova de sincronização ao
      relógio de parede do momento; um salto de +2 anos virava âncora
      "confiável" sem nenhuma medição):
        1. Get-AvaliacaoAncoraTemporal verifica se a âncora armazenada ou a
           prova de sincronização desta execução continuam vigentes AGORA
           (RunId, coerência monotônica, validade e relógio de parede dentro
           de LimiteDesvioRelogioSegundos da referência validada);
        2. vigente => a referência validada avança pelo tempo monotônico e a
           âncora é MANTIDA (nunca recriada com o relógio de parede);
        3. salto, incoerência, prova incompleta, expiração ou ausência =>
           NOVA evidência: desvio medido (Measure-DesvioRelogio, somente
           leitura). rc4: a medição só vale se Get-AvaliacaoMedicaoDesvio
           comprovar a continuidade do relógio antes, durante (cada amostra)
           e depois da coleta, com amostras concordantes dentro do limite; a
           âncora nova é o último ponto verificado, e a continuidade é conferida
           de novo até o instante da criação. Sem nova evidência, a exclusão por
           idade fica bloqueada. A hora do sistema nunca é alterada aqui.
      Resultado em $Script:Estado.ReferenciaTemporal* e EvidenciaTemporal.
    #>
    param($Perfis = $null)
    $validade = [int]$Script:Config.ValidadeEvidenciaTemporalMinutos * 60
    if ($validade -le 0) { $validade = 3600 }
    $limite = [int]$Script:Config.LimiteDesvioRelogioSegundos
    if ($limite -le 0) { $limite = 300 }
    $agoraSeg = Get-SegundosMonotonicos
    $parede = Get-RelogioParedeUtc

    $av = Get-AvaliacaoAncoraTemporal -Ancora $Script:ReferenciaTempo -Hora $Script:Estado.Hora -RunId $Script:Estado.RunId -ParedeUtc $parede `
                                      -AgoraSeg $agoraSeg -LimiteDesvioSeg $limite -ValidadeSeg $validade
    $ref = if ($av.Utilizavel) { [datetime]$av.ReferenciaUtc } else { $parede }
    $futuros = @(@($Perfis) | Where-Object { $_ -and $_.LastUseTime -and (([datetime]$_.LastUseTime).ToUniversalTime() -gt $ref.AddDays(1)) }).Count

    $med = $null; $nova = $null; $segRef = $agoraSeg; $desvio = $null; $avMed = $null
    if ($av.Utilizavel) {
        $anc = $av.Ancora
        $ehSinc = ("$($anc.Origem)" -eq 'Sincronizacao')
        $idade = $agoraSeg - [double]$anc.Seg
        $dec = Get-DecisaoReferenciaTemporal -AgoraUtc $ref -PerfisFuturos $futuros -SincRealizada $ehSinc -SincIdadeSeg $(if ($ehSinc) { $idade } else { $null }) `
                                             -DesvioSeg $(if (-not $ehSinc) { $anc.DesvioSeg } else { $null }) -DesvioIdadeSeg $(if (-not $ehSinc) { $idade } else { $null }) `
                                             -Servidor "$($anc.Servidor)" -LimiteDesvioSeg $limite -ValidadeSeg $validade
        if ($dec.Confiavel) { $nova = [pscustomobject]@{ Utc = [datetime]$anc.Utc; Seg = [double]$anc.Seg; Origem = $anc.Origem; RunId = $Script:Estado.RunId
                                                        ValidoAteSeg = [double]$anc.ValidoAteSeg; DesvioSeg = $anc.DesvioSeg; Servidor = $anc.Servidor } }
    } else {
        $paredeMed = $parede
        if ($parede.Year -ge 2026 -and $futuros -eq 0) {
            # rc4 — leituras (parede, monotônico) imediatamente antes e depois da
            # coleta; cada amostra traz as suas. A avaliação exige continuidade na
            # cadeia inteira: a leitura posterior sozinha não prova nada.
            $pAntes = Get-RelogioParedeUtc; $mAntes = Get-SegundosMonotonicos
            $med = Measure-DesvioRelogio
            $pDepois = Get-RelogioParedeUtc; $mDepois = Get-SegundosMonotonicos
            $avMed = Get-AvaliacaoMedicaoDesvio -Medicao $med -ParedeAntesUtc $pAntes -MonoAntes $mAntes -ParedeDepoisUtc $pDepois -MonoDepois $mDepois `
                                                -LimiteDesvioSeg $limite -ToleranciaSeg $Script:ToleranciaContinuidadeRelogioSeg -MinAmostras $Script:MinimoAmostrasDesvio
            $segRef = $mDepois; $paredeMed = $pDepois
        }
        if ($avMed -and $avMed.Aceita) { $desvio = [double]$avMed.DesvioSeg }
        $dec = Get-DecisaoReferenciaTemporal -AgoraUtc $paredeMed -PerfisFuturos $futuros -DesvioSeg $desvio -DesvioIdadeSeg $(if ($null -ne $desvio) { 0.0 } else { $null }) `
                                             -Servidor $(if ($med) { "$($med.Servidor)" } else { '' }) -LimiteDesvioSeg $limite -ValidadeSeg $validade
        if (-not $dec.Confiavel -and $avMed -and -not $avMed.Aceita -and $avMed.Codigo -ne 'SEM_MEDICAO' -and
            ($dec.Codigo -ne 'ATRASADO' -or $avMed.Codigo -in @('SALTO_MEDICAO', 'INCOERENTE', 'AMOSTRAS_DIVERGENTES'))) {
            # rc4 — medição recusada (salto, vínculo, amostras): o motivo é o da
            # avaliação; uma quebra de continuidade vem antes do "ano atrasado".
            $motMed = if ($dec.Codigo -eq 'ATRASADO') { '{0}; {1}' -f $avMed.Motivo, $dec.Motivo } else { $avMed.Motivo }
            $dec = [pscustomobject]@{ Confiavel = $false; Codigo = $avMed.Codigo; Motivo = $motMed; Evidencia = $null; RestanteSeg = 0 }
        }
        if ($dec.Confiavel) {
            # rc4 — continuidade também entre a última leitura verificada e a criação da âncora
            $pAnc = Get-RelogioParedeUtc; $mAnc = Get-SegundosMonotonicos
            $desc = Get-DescontinuidadeRelogio -ParedeA $paredeMed -MonoA $segRef -ParedeB $pAnc -MonoB $mAnc -ToleranciaSeg $Script:ToleranciaContinuidadeRelogioSeg
            if (-not $desc) { $desc = Get-DescontinuidadeRelogio -ParedeA $pAntes -MonoA $mAntes -ParedeB $pAnc -MonoB $mAnc -ToleranciaSeg $Script:ToleranciaContinuidadeRelogioSeg }   # acumulado desde o início da coleta
            if ($desc) {
                $motDesc = if ($desc.Tipo -eq 'INCOERENTE') { 'relógio monotônico voltou entre a medição e a criação da âncora' }
                           else { 'relógio do sistema {0} {1:N0} s entre a medição e a criação da âncora (tolerância {2} s)' -f $(if ($desc.SaltoSeg -gt 0) { 'adiantou' } else { 'atrasou' }), [Math]::Abs($desc.SaltoSeg), $Script:ToleranciaContinuidadeRelogioSeg }
                $dec = [pscustomobject]@{ Confiavel = $false; Codigo = $(if ($desc.Tipo -eq 'INCOERENTE') { 'INCOERENTE' } else { 'SALTO_MEDICAO' }); Motivo = $motDesc; Evidencia = $null; RestanteSeg = 0 }
            } else {
                $nova = [pscustomobject]@{ Utc = $paredeMed; Seg = $segRef; Origem = 'Desvio'; RunId = $Script:Estado.RunId; ValidoAteSeg = $segRef + $validade; DesvioSeg = $desvio; Servidor = $med.Servidor }
            }
        } elseif ($dec.Codigo -eq 'SEM_PROVA' -and $av.Codigo -ne 'SEM_PROVA') {
            # sem evidência nova: o motivo é o da avaliação (salto, incoerência, expiração...)
            $dec = [pscustomobject]@{ Confiavel = $false; Codigo = $av.Codigo; Motivo = $av.Motivo; Evidencia = $null; RestanteSeg = 0 }
        }
    }
    $motivo = $dec.Motivo
    if (-not $av.Utilizavel -and $av.Codigo -in @('SALTO', 'INCOERENTE', 'INCOMPLETA') -and $dec.Codigo -ne $av.Codigo) { $motivo = '{0}; {1}' -f $av.Motivo, $motivo }
    if ($med -and -not $med.Medido) { $motivo = '{0}; medição de desvio falhou: {1}' -f $motivo, $med.Erro }

    if ($dec.Confiavel) { $Script:ReferenciaTempo = $nova }
    elseif ($av.Codigo -in @('INCOERENTE', 'RUNID')) { $Script:ReferenciaTempo = $null }   # conjunto inválido: descartado
    # SALTO/EXPIRADA: a âncora anterior (coerente) é mantida como melhor
    # estimativa de "agora", mas NÃO sustenta decisão: a evidência não é vigente.

    $Script:Estado.ReferenciaTemporalConfiavel = [bool]$dec.Confiavel
    $Script:Estado.MotivoReferenciaTemporal = "[$($dec.Codigo)] $motivo"
    $Script:Estado.ReferenciaTemporalValidaAteSeg = $(if ($dec.Confiavel) { [double]$nova.ValidoAteSeg } else { $null })
    $Script:Estado.EvidenciaTemporal = [pscustomobject]@{
        Codigo = $dec.Codigo; Evidencia = $(if ($nova) { $nova.Origem } else { $null }); DesvioSegundos = $desvio
        Servidor = $(if ($med) { $med.Servidor } elseif ($nova) { $nova.Servidor } else { $null }); LimiteDesvioSegundos = $limite; ValidadeSegundos = $validade
        AvaliacaoAncora = $av.Codigo; SaltoSegundos = $av.SaltoSeg; ParedeUtc = $parede.ToString('o'); RunId = $Script:Estado.RunId
        AncoraUtc = $(if ($nova) { ([datetime]$nova.Utc).ToString('o') } else { $null }); AncoraSeg = $(if ($nova) { $nova.Seg } else { $null })
        AvaliacaoMedicao = $(if ($avMed) { $avMed.Codigo } else { $null }); AmostrasMedicao = $(if ($avMed) { $avMed.Amostras } else { 0 })
        ToleranciaContinuidadeSegundos = $Script:ToleranciaContinuidadeRelogioSeg
        ReferenciaUtc = $(if ($nova) { ([datetime]$nova.Utc).AddSeconds((Get-SegundosMonotonicos) - [double]$nova.Seg).ToString('o') } else { $null })
    }
    Write-Log ('Referência temporal {0}: {1}' -f $(if ($dec.Confiavel) { 'CONFIÁVEL' } else { 'NÃO confiável' }), $Script:Estado.MotivoReferenciaTemporal) $(if ($dec.Confiavel) { 'INFO' } else { 'AVISO' })
    return [bool]$dec.Confiavel
}

function Test-ReferenciaTemporalVigente {
    <#
      A evidência temporal aceita ainda sustenta decisão AGORA?
      rc3: além de aceita e dentro da validade (tempo monotônico), exige
      âncora coerente desta execução e relógio de parede a no máximo
      LimiteDesvioRelogioSegundos da referência validada. Salto detectado aqui
      INVALIDA a evidência (registrado em MotivoReferenciaTemporal): quem
      chama pede nova avaliação (Test-ReferenciaTemporal) ou bloqueia.
    #>
    if (-not $Script:Estado.ReferenciaTemporalConfiavel) { return $false }
    if ($null -eq $Script:Estado.ReferenciaTemporalValidaAteSeg) { return $false }
    $agoraSeg = Get-SegundosMonotonicos
    if ($agoraSeg -gt [double]$Script:Estado.ReferenciaTemporalValidaAteSeg) { return $false }
    $a = Get-AncoraTemporalCoerente -AgoraSeg $agoraSeg
    if (-not $a) {
        $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.ReferenciaTemporalValidaAteSeg = $null
        $Script:Estado.MotivoReferenciaTemporal = '[INCOERENTE] evidência aceita sem âncora validada coerente desta execução'
        return $false
    }
    $limite = [int]$Script:Config.LimiteDesvioRelogioSegundos
    if ($limite -le 0) { $limite = 300 }
    $ref = ([datetime]$a.Utc).AddSeconds($agoraSeg - [double]$a.Seg)
    $salto = ((Get-RelogioParedeUtc) - $ref).TotalSeconds
    if ([Math]::Abs($salto) -gt $limite) {
        $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.ReferenciaTemporalValidaAteSeg = $null
        $Script:Estado.MotivoReferenciaTemporal = ('[SALTO] relógio do sistema {0} {1:N0} s desde a validação (limite {2} s) — exclusão por idade bloqueada até nova evidência' -f $(if ($salto -gt 0) { 'adiantou' } else { 'atrasou' }), [Math]::Abs($salto), $limite)
        Write-Log $Script:Estado.MotivoReferenciaTemporal 'AVISO'
        return $false
    }
    return $true
}
