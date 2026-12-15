# Manutenção Windows Unificada — módulo ManutencaoWindows
# 27c-Equipamento-Tela-Relatorio
# 7.3.7 — novo: a opção 7 com os diagnósticos só de leitura do equipamento e do Windows — a coleta (EFEITO: só
# leitura, estado e log), o bloco da tela (PURA), a seção do snapshot e do JSON (PURA) e a do HTML (PURA).
# Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.
# 8.0.0 — o texto da origem das atualizações (Get-TextoFonteWindowsUpdate, nova, antes repetido aqui em dois switch) fica na 27d-Equipamento-WindowsUpdate.

# =============================================================================
#  SEÇÃO 27c — EQUIPAMENTO E WINDOWS: OPÇÃO 7, RELATÓRIO E HTML (7.3.7)
#  A coleta roda na opção 7 (Start-DiagnosticoEquipamento) e guarda o modelo em $Script:Estado.Equipamento; a
#  tela (Show-DetalhesDiagnostico) e o relatório só LEEM esse modelo. Nada aqui altera o Windows, registra
#  módulo ou muda o status final e o código de saída: o log recebe só linhas INFO.
# =============================================================================

function Start-DiagnosticoEquipamento {
    <#
      EFEITO (somente leitura, estado e log; 7.3.7): opção 7 — lê o Registro (Read-RegistroEquipamento), os sinais de
      reinício (Test-ReinicializacaoPendente), o Entra ID (Read-EntraDsregcmd), a rede (Read-InventarioRede +
      ConvertTo-InventarioRede; o Wi-Fi só com placa Wi-Fi, como na opção 15) e os blocos com prazo
      (Invoke-LeiturasEquipamento: ficha, discos, dispositivos, Windows Update e espaço do sistema). Cada leitura no
      próprio try: a que falha vira "não verificado" no modelo (Get-ModeloEquipamento) e as outras seguem. O modelo vai
      para $Script:Estado.Equipamento; o log recebe o resumo e os achados que pedem ação (Falha, Atencao, Pendente),
      com textos GENÉRICOS (sem série, MAC, SSID, locatário nem conta) e SEMPRE em INFO — aviso ou erro no log mudariam
      o status final. Não registra módulo. Devolve o modelo. O início do log anuncia o teto das consultas com prazo no
      modo que Invoke-LeiturasEquipamento vai usar (Test-ColetaParalelaAtiva): em paralelo, o maior prazo (30 s); uma
      depois da outra, a SOMA dos prazos (100 s).
    #>
    $t0 = Get-SegundosMonotonicos
    $par = [bool](Test-ColetaParalelaAtiva); $pz = @($Script:FontesEquipamento | ForEach-Object { [int]$_.Prazo })
    $teto = if ($par) { [int]($pz | Measure-Object -Maximum).Maximum } else { [int]($pz | Measure-Object -Sum).Sum }
    Write-Log ('Diagnóstico do equipamento e do Windows: leitura iniciada (somente leitura; consultas com prazo: até {0} s {1}).' -f $teto, (Get-TextoModoEquipamento $(if ($par) { 'Paralelo' } else { 'Sequencial' }))) 'INFO'
    $falhou = { param([string]$O, $E) Write-Log ('Diagnóstico do equipamento: {0} falhou ({1}).' -f $O, $E.Exception.Message) 'INFO' -SemConsole }
    $reg = $null; try { $reg = Read-RegistroEquipamento } catch { & $falhou 'a leitura do Registro' $_ }
    $rp = $null; try { $rp = Test-ReinicializacaoPendente } catch { & $falhou 'a leitura do reinício pendente' $_ }
    $ds = $null; try { $ds = Read-EntraDsregcmd } catch { & $falhou 'o dsregcmd /status' $_ }
    $inv = $null; $wifi = $null
    try {
        $b = Read-InventarioRede
        $inv = if ($b -and $b.Consultado -eq $true) { ConvertTo-InventarioRede -Bruto $b }
               else { [pscustomobject]@{ Consultado = $false; Erro = $(if ($b -and $b.Erro) { "$($b.Erro)" } else { 'sem resposta' }); Interfaces = @() } }
    } catch { & $falhou 'a leitura da rede' $_ }
    if ($inv -and $inv.Consultado -eq $true) {
        if (@(@($inv.Interfaces) | Where-Object { $_.Tipo -eq 'Wi-Fi' }).Count) { try { $wifi = Read-WifiAtual } catch { & $falhou 'a consulta do Wi-Fi' $_ } }
        else { $wifi = ConvertFrom-SaidaNetshWlan -Linhas @() -Codigo 0 }   # sem placa Wi-Fi: nada roda
    }
    $alvos = @(); try { $alvos = @(Get-AlvosEspacoEquipamento) } catch { & $falhou 'a lista de pastas do espaço do sistema' $_ }
    $leit = $null; try { $leit = Invoke-LeiturasEquipamento -AlvosEspaco $alvos } catch { & $falhou 'as leituras com prazo' $_ }
    $uefi = ''
    try { $c = $Script:Estado.Seguranca.CertificadosUEFI; if ($c -and $c.ConsultaRealizada -eq $true -and $c.Estado) { $uefi = "$($c.Estado.Resultado)" } } catch { <# consulta UEFI sem estado legível: fica vazio #> }
    $adm = [bool]($Script:Ambiente -and $Script:Ambiente.Administrador)
    $m = Get-ModeloEquipamento -Leituras $leit -Registro $reg -Reinicio $rp -Dsreg $ds -Inventario $inv -Wifi $wifi -Identidade $Script:Estado.Identidade `
                               -ResultadoUefi $uefi -Administrador $adm -AgoraUtc (Get-RelogioParedeUtc) -Segundos ([Math]::Round((Get-SegundosMonotonicos) - $t0, 1))
    $Script:Estado.Equipamento = $m
    foreach ($x in @($m.Resumo.Prioritarios)) { Write-Log ('Equipamento {0} {1}: {2}' -f $Script:PainelMarcadores["$($x.Nivel)"], $x.Area, $x.Texto) 'INFO' -SemConsole }
    Write-Log ('Diagnóstico do equipamento e do Windows: {0} ({1} s; leituras {2}).' -f $m.Resumo.Texto, $m.Segundos, (Get-TextoModoEquipamento $m.Modo)) 'INFO'
    return $m
}

function Get-TextoModoEquipamento {
    <# PURA (7.3.7): modo das leituras com prazo em texto (em paralelo, em sequência ou não executadas). #>
    param([string]$Modo)
    switch ($Modo) { 'Paralelo' { return 'em paralelo' } 'Sequencial' { return 'em sequência' } default { return 'não executadas' } }
}

function Get-TextoAreaEquipamento {
    <# PURA (7.3.7): nome da área de um achado para a tela e o relatório. #>
    param([string]$Area)
    switch ($Area) { 'Entra' { return 'Entra ID e Intune' } 'WindowsUpdate' { return 'Windows Update' } 'Espaco' { return 'Espaço do sistema' } 'Equipamento' { return 'Equipamento' } default { return $Area } }
}

function Add-LinhasEquipamento {
    <#
      PURA (7.3.7): bloco da opção 7 com os diagnósticos só de leitura — "--- EQUIPAMENTO E WINDOWS ---" com o resumo
      à direita e, por área, os achados com o marcador do nível ([OK], [AVISO], [ATENÇÃO], [FALHA], [SEM DADO],
      [INFO]) e o próximo passo em TEXTO ("-> ..."; nada é aberto): Windows; equipamento (série, processador,
      memória e pentes, unidades); discos físicos; dispositivos com erro (até 12; o relatório lista todos); a rede
      (revisão 7.3.7: o diagnóstico que o resumo conta e, sem marcador, as placas conectadas — IPv4, gateway e DNS —
      e a rede Wi-Fi; a tela completa fica na opção 15); Entra ID e Intune (o locatário e o UPN só aqui e no
      relatório local); Windows Update; espaço do sistema. Todo marcador da tela é um achado contado no resumo.
      Sem modelo: "[--] não executado nesta sessão".
    #>
    param([System.Collections.ArrayList]$Destino, $Modelo = $null, [int]$Largura = 80)
    $sp = New-SegmentoTela ' ' 'Padrao'; $mk = $Script:PainelMarcadores; $cz = 'DarkGray'
    $rd = [Math]::Max(2, [Math]::Min(12, $Largura - 15))   # recuo das linhas de detalhe, como na tela da rede
    $marca = { param([string]$Niv, [string]$Texto)
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ("$($mk[$Niv])".PadRight([Math]::Max(8, $rd - 2))) (Get-CorNivel $Niv)), $sp) -Texto $Texto -Cor 'Padrao' -Largura $Largura -Recuo $rd }
    $det = { param([string]$Texto, [string]$Cor = 'Padrao') Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela (' ' * $rd) 'Padrao') -Texto $Texto -Cor $Cor -Largura $Largura -Recuo $rd }
    $lista = { param([object[]]$L) foreach ($x in @(@($L) | Where-Object { $_ })) { & $marca "$($x.Nivel)" "$($x.Texto)"; if ($x.ProximoPasso) { & $det ('-> {0}' -f $x.ProximoPasso) $cz } } }
    if (-not $Modelo) {
        Add-LinhaTituloSecao -Destino $Destino -Titulo 'Equipamento e Windows' -Largura $Largura
        & $marca 'NaoConsultado' 'diagnóstico do equipamento não executado nesta sessão (a opção 7 executa; somente leitura)'
        return
    }
    $r = $Modelo.Resumo
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Equipamento e Windows' -Direita ("$($r.Texto)") -CorDireita (Get-CorNivel "$($r.Nivel)") -Largura $Largura
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Windows' -Largura $Largura
    & $lista $Modelo.Windows.Achados
    $f = $Modelo.Ficha
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Equipamento' -Direita $(if ($f.Lida -and $f.Portatil) { 'portátil' } else { '' }) -Largura $Largura
    & $lista @(@($f.Achados) | Where-Object { $_ -and $_.Nivel -eq 'Info' })   # fabricante, modelo e BIOS antes dos detalhes
    if ($f.Lida) {
        & $det ('Número de série: {0}' -f $(if ($f.NumeroSerie) { $f.NumeroSerie } else { 'não informado pelo fabricante' }))
        if ($f.Processador) { & $det ('Processador: {0}{1}' -f $f.Processador, $(if ($f.Nucleos) { ' · {0} núcleo(s), {1} thread(s)' -f $f.Nucleos, $f.Threads } else { '' })) }
        & $det ('Memória: {0} instalada · {1} utilizável · {2} de {3} slot(s) em uso' -f $(if ($null -ne $f.MemoriaInstaladaBytes) { Format-Bytes $f.MemoriaInstaladaBytes } else { 'n/d' }),
            $(if ($null -ne $f.MemoriaUtilizavelBytes) { Format-Bytes $f.MemoriaUtilizavelBytes } else { 'n/d' }), $(if ($null -ne $f.SlotsUsados) { $f.SlotsUsados } else { 'n/d' }), $(if ($f.SlotsTotal) { $f.SlotsTotal } else { 'n/d' }))
        $pt = @(@($f.Pentes) | Where-Object { $_ } | ForEach-Object { '{0}: {1}{2}{3}' -f $(if ($_.Slot) { $_.Slot } else { 'slot' }), (Format-Bytes $_.Bytes), $(if ($_.Tipo) { ' ' + $_.Tipo } else { '' }), $(if ($_.Mhz) { ' {0} MHz' -f $_.Mhz } else { '' }) })
        if ($pt.Count) { & $det ('Pentes: {0}' -f ($pt -join '; ')) }
        foreach ($v in @(@($f.Volumes) | Where-Object { $_ })) {
            & $det ('Unidade {0} ({1}): {2} livres de {3} ({4}%)' -f $v.Letra, $(if ($v.SistemaArquivos) { $v.SistemaArquivos } else { 'n/d' }), (Format-Bytes $v.LivreBytes), (Format-Bytes $v.Bytes), $v.PctLivre) $(if ($v.Nivel -eq 'Atencao') { Get-CorNivel 'Atencao' } else { 'Padrao' }) }
        if ($f.Bateria -and $f.Bateria.Presente -and $null -ne $f.Bateria.CargaPct) { & $det ('Bateria: carga atual de {0}%' -f $f.Bateria.CargaPct) }
    }
    & $lista @(@($f.Achados) | Where-Object { $_ -and $_.Nivel -ne 'Info' })
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Discos físicos' -Largura $Largura
    & $lista $Modelo.Discos.Achados
    $dv = $Modelo.Dispositivos; $ld = @(@($dv.Achados) | Where-Object { $_ }); $max = 12
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Dispositivos com erro' -Direita $(if ($dv.Lidos) { '{0} com erro' -f $dv.Total } else { '' }) -Largura $Largura
    & $lista @($ld | Select-Object -First $max)
    if ($ld.Count -gt $max) { & $det ('e mais {0} (o relatório lista todos)' -f ($ld.Count - $max)) $cz }
    if ($dv.Ignorados) { & $det ('{0} dispositivo(s) desconectado(s) agora (código 45) ficaram fora da lista' -f $dv.Ignorados) $cz }
    # revisão 7.3.7: o DIAGNÓSTICO da rede (o que o resumo conta, com o marcador do nível) e, sem marcador, as placas conectadas e a
    # rede Wi-Fi — antes a tela da opção 15 entrava inteira, com os marcadores por placa, e o [FALHA] do resumo não aparecia
    $rd0 = $Modelo.Rede; $inv0 = if ($rd0) { $rd0.Inventario } else { $null }; $okInv0 = [bool]($inv0 -and $inv0.Consultado -eq $true)
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Rede' -Direita $(if ($okInv0) { '{0} conectada(s) · {1} com gateway' -f $inv0.Resumo.Conectadas, $inv0.Resumo.ComGateway } else { '' }) -Largura $Largura
    & $lista $(if ($rd0) { $rd0.Achados } else { @() })
    if ($okInv0) {
        foreach ($x in @(@($inv0.Interfaces) | Where-Object { $_ -and $_.Conectada })) {
            $cab = '{0} ({1}{2})' -f $x.Nome, $x.Tipo, $(if ($inv0.Principal -and [object]::ReferenceEquals($x, $inv0.Principal)) { ', principal' } else { '' })
            if ($x.Erro) { & $det ('{0}: leitura incompleta: {1}' -f $cab, $x.Erro); continue }
            $v4 = if (@($x.IPv4).Count) { 'IPv4 {0} ({1})' -f (@($x.IPv4) -join ', '), $(if ($x.Dhcp -eq $true) { 'DHCP' } elseif ($x.Dhcp -eq $false) { 'fixo' } else { 'DHCP n/d' }) } else { 'sem IPv4' }
            & $det ('{0}: {1} · gateway {2} · DNS {3}{4}' -f $cab, $v4, $(if ($x.TemGateway) { @($x.Gateways) -join ', ' } else { 'nenhum' }), $(if (@($x.Dns).Count) { @($x.Dns) -join ', ' } else { 'nenhum' }), $(if ($x.Apipa) { ' · APIPA' } else { '' }))
        }
    }
    if ($rd0 -and $rd0.Wifi -and "$($rd0.Wifi.Estado)" -eq 'Conectado' -and $rd0.Wifi.Ssid) { & $det ('rede Wi-Fi: "{0}"' -f $rd0.Wifi.Ssid) }
    if ($okInv0 -and -not @(@($rd0.Achados) | Where-Object { $_ -and $_.ProximoPasso }).Count) { & $det 'A opção 15 mostra todos os detalhes (MAC, IPv6, velocidade) e testa a conectividade.' $cz }
    $e = $Modelo.Entra
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Entra ID e Intune' -Largura $Largura
    & $lista (@($Modelo.Contas.Achados) + @($e.Achados))
    $idt = @(@(if ($e.TenantNomeEntra) { 'locatário ' + $e.TenantNomeEntra }) + @(if ($e.Dominio) { 'domínio ' + $e.Dominio }) + @(if ($e.UpnMatriculaIntune) { 'matrícula no Intune: ' + $e.UpnMatriculaIntune }))
    if ($idt.Count) { & $det ($idt -join ' · ') $cz }
    $w = $Modelo.WindowsUpdate
    $fw = Get-TextoFonteWindowsUpdate "$($w.Fonte)"   # 8.0.0: texto único (B5)
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Windows Update' -Direita $fw -Largura $Largura
    & $lista $w.Achados
    $s = $Modelo.Espaco
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Espaço do sistema' -Direita $(if ($s.Lido) { '{0}{1}' -f $(if ($s.Parcial) { 'pelo menos ' } else { '' }), (Format-Bytes $s.TotalBytes) } else { '' }) -Largura $Largura
    & $lista $s.Achados
    Add-LinhaTela -Destino $Destino -Segmentos @()
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Cor $cz -Largura $Largura -Recuo 1 `
        -Texto ('Somente leitura: nada foi alterado. Leituras {0} ({1} s); o que não pôde ser lido aparece como [SEM DADO] ("não verificado"), nunca como "sem problemas". O relatório da sessão leva esta seção.' -f (Get-TextoModoEquipamento $Modelo.Modo), $Modelo.Segundos)
}

function Select-CamposRelatorio {
    <#
      PURA (8.0.0): cópia rasa de -Objeto só com os -Campos pedidos, na ordem pedida (campo ausente = $null); objeto
      nulo = $null. O seletor comum das seções do relatório (ConvertTo-EquipamentoRelatorio e, na 28c,
      ConvertTo-AnaliseRelatorio): o que não está na lista não vai para o snapshot, o JSON nem a telemetria.
    #>
    param($Objeto, [string[]]$Campos)
    if (-not $Objeto) { return $null }
    $h = [ordered]@{}
    foreach ($c in $Campos) { $h[$c] = $(if ($Objeto.PSObject.Properties[$c]) { $Objeto.$c } else { $null }) }
    return [pscustomobject]$h
}

function ConvertTo-EquipamentoRelatorio {
    <#
      PURA (7.3.7): a seção Equipamento do snapshot (esquema 6) e do JSON, a partir do modelo — campos e achados, sem
      o inventário de rede bruto: da rede vão a situação, as contagens, a placa principal (tipo, DHCP, gateway, APIPA
      e MAC) e o Wi-Fi (estado, SSID e sinal); endereços IP, gateway e DNS ficam só na tela, como na opção 15.
      Identificadores só em campos próprios (NumeroSerie, Mac, Ssid, TenantNomeEntra, TenantIdEntra, DeviceIdEntra,
      UpnMatriculaIntune, WUServer, Dominio, ContaSessao, ContaExecucao), que a telemetria mascara. Sem modelo: $null.
      8.0.0: o seletor de campos é o comum (Select-CamposRelatorio), o mesmo da seção Analise.
    #>
    param($Modelo)
    if (-not $Modelo) { return $null }
    $sel = { param($O, [string[]]$Campos) Select-CamposRelatorio -Objeto $O -Campos $Campos }
    $rede = $Modelo.Rede; $inv = if ($rede) { $rede.Inventario } else { $null }
    $okInv = [bool]($inv -and $inv.Consultado -eq $true)
    $ach = @(@($Modelo.Windows.Achados) + @($Modelo.Ficha.Achados) + @($Modelo.Discos.Achados) + @($Modelo.Dispositivos.Achados) + @($rede.Achados) + @($Modelo.Contas.Achados) +
             @($Modelo.Entra.Achados) + @($Modelo.WindowsUpdate.Achados) + @($Modelo.Espaco.Achados) | Where-Object { $_ } | ForEach-Object { & $sel $_ @('Area', 'Nivel', 'Texto', 'ProximoPasso') })
    return [pscustomobject][ordered]@{
        Versao = $Modelo.Versao; ColetadoEmUtc = $Modelo.ColetadoEmUtc; Modo = $Modelo.Modo; Segundos = $Modelo.Segundos
        Resumo = (& $sel $Modelo.Resumo @('Nivel', 'Texto', 'Contagens')); Fontes = $Modelo.Fontes
        Windows = (& $sel $Modelo.Windows @('Nome', 'VersaoRecurso', 'BuildCompleto', 'UltimoBootUtc', 'DiasLigado', 'InicializacaoRapida', 'ReinicioPendente'))
        Ficha = (& $sel $Modelo.Ficha @('Lida', 'Fabricante', 'Modelo', 'Familia', 'NumeroSerie', 'Portatil', 'BiosVersao', 'BiosDataUtc', 'Processador', 'Nucleos', 'Threads', 'Processadores',
                                         'MemoriaInstaladaBytes', 'MemoriaUtilizavelBytes', 'SlotsUsados', 'SlotsTotal', 'Pentes', 'Volumes', 'Bateria'))
        Discos = [pscustomobject][ordered]@{ Lidos = [bool]$Modelo.Discos.Lidos
            Itens = @(@($Modelo.Discos.Itens) | Where-Object { $_ } | ForEach-Object { & $sel $_ @('Nome', 'Midia', 'Barramento', 'Bytes', 'Saude', 'Operacional', 'Contadores', 'Desgaste', 'Temperatura', 'ErrosNaoCorrigidos', 'HorasLigado', 'Nivel') }) }
        Dispositivos = [pscustomobject][ordered]@{ Lidos = [bool]$Modelo.Dispositivos.Lidos; Total = $Modelo.Dispositivos.Total; Ignorados = $Modelo.Dispositivos.Ignorados
            Grupos = @(@($Modelo.Dispositivos.Grupos) | Where-Object { $_ } | ForEach-Object { & $sel $_ @('Nome', 'Classe', 'Codigo', 'Quantidade', 'Descricao', 'Nivel') }) }
        Rede = [pscustomobject][ordered]@{ Consultada = [bool]($rede -and $rede.Consultada); Situacao = $(if ($rede) { $rede.Situacao } else { $null })
            Interfaces = $(if ($okInv) { @($inv.Interfaces).Count } else { $null }); Conectadas = $(if ($okInv) { $inv.Resumo.Conectadas } else { $null }); ComGateway = $(if ($okInv) { $inv.Resumo.ComGateway } else { $null })
            Principal = $(if ($okInv) { & $sel $inv.Principal @('Tipo', 'Dhcp', 'TemGateway', 'Apipa', 'Mac') } else { $null }); Wifi = $(if ($rede) { & $sel $rede.Wifi @('Estado', 'Ssid', 'SinalPct') } else { $null }) }
        Contas = (& $sel $Modelo.Contas @('Comparadas', 'Mesma', 'ContaSessao', 'ContaExecucao'))
        Entra = (& $sel $Modelo.Entra @('Lido', 'Juncao', 'EntraId', 'DominioAD', 'Dominio', 'TenantNomeEntra', 'TenantIdEntra', 'DeviceIdEntra', 'AutenticacaoDispositivo', 'Prt', 'PrtAtualizadoUtc',
                                         'WindowsHello', 'PrtDaContaDeExecucao', 'Mdm', 'UpnMatriculaIntune', 'UltimaSincronizacaoUtc', 'DiasSemSincronizar'))
        WindowsUpdate = (& $sel $Modelo.WindowsUpdate @('Lido', 'Fonte', 'WUServer', 'UltimaInstalacaoUtc', 'DiasSemInstalar', 'UltimaBuscaUtc', 'DiasSemBuscar', 'FalhasRecentes', 'FalhasTitulos',
                                                         'ReinicioExigido', 'Pendentes', 'PendentesBaixadas', 'PendentesCriticas'))
        Espaco = [pscustomobject][ordered]@{ Lido = [bool]$Modelo.Espaco.Lido; TotalBytes = $Modelo.Espaco.TotalBytes; Parcial = $Modelo.Espaco.Parcial
            Itens = @(@($Modelo.Espaco.Itens) | Where-Object { $_ } | ForEach-Object { & $sel $_ @('Nome', 'Existe', 'Bytes', 'Arquivos', 'Completo', 'Texto') }) }
        Achados = $ach
    }
}

function ConvertTo-SecaoHtmlEquipamento {
    <#
      PURA (7.3.7): seção HTML "Equipamento e Windows" a partir da seção do snapshot (ConvertTo-EquipamentoRelatorio):
      o resumo, os fatos (Windows, último reinício, Inicialização Rápida, fabricante e modelo, série, BIOS,
      processador, memória, bateria, junção, MDM e Windows Update), os achados com o próximo passo, os discos, as
      unidades e o espaço do sistema. TUDO escapado (ConvertTo-TextoHtml); "não verificado" nunca vira "sem problemas".
      Sem seção: texto vazio.
    #>
    param($Equipamento)
    if (-not $Equipamento) { return '' }
    $e = { param($v) ConvertTo-TextoHtml $v }
    $cls = { param([string]$n) switch ($n) { 'Falha' { return 'bad' } 'Conforme' { return 'ok' } 'Info' { return '' } default { return 'warn' } } }
    $rot = { param([string]$n) switch ($n) { 'Falha' { return 'Falha' } 'Atencao' { return 'Aviso' } 'Pendente' { return 'Pendente' } 'SemDado' { return 'Não verificado' } 'Conforme' { return 'OK' } default { return 'Informação' } } }   # Atencao = [AVISO] (revisão 7.3.7)
    $sn = { param($v) if ($null -eq $v) { return 'não verificado' }; if ($v -eq $true) { return 'sim' }; return 'não' }
    $h = New-Object System.Collections.ArrayList
    $w = { param([string]$t) [void]$h.Add($t) }
    $q = $Equipamento
    & $w '<h2 id="equipamento">Equipamento e Windows</h2>'
    & $w ('<p class="meta">Diagnóstico SOMENTE DE LEITURA da opção 7, coletado em {0} UTC (leituras {1}, {2} s): nada foi alterado. O que não pôde ser lido aparece como "não verificado", nunca como "sem problemas".</p>' -f (& $e $q.ColetadoEmUtc), (& $e (Get-TextoModoEquipamento $q.Modo)), (& $e $q.Segundos))
    $rs = $q.Resumo
    & $w ('<p><strong class="{0}">{1}</strong></p>' -f (& $cls "$($rs.Nivel)"), (& $e $rs.Texto))
    $wi = $q.Windows; $f = $q.Ficha; $en = $q.Entra; $wu = $q.WindowsUpdate
    $agoraQ = ConvertTo-DataUtcEquipamento $q.ColetadoEmUtc   # revisão 7.3.7: dias COMPLETOS pelo valor exato (o campo tem 1 casa e 6,96 viraria 7)
    $diasQ = if ($wi -and $null -ne $agoraQ) { Get-DiasDesdeEquipamento $wi.UltimoBootUtc $agoraQ } else { $null }
    $fatos = @(
        , @('Windows', $(if ($wi) { '{0}{1}{2}' -f $wi.Nome, $(if ($wi.VersaoRecurso) { ' ' + $wi.VersaoRecurso } else { '' }), $(if ($wi.BuildCompleto) { ' (build {0})' -f $wi.BuildCompleto } else { '' }) } else { '' }))
        , @('Último reinício (UTC)', $(if ($wi -and $wi.UltimoBootUtc) { '{0} ({1} dia(s))' -f $wi.UltimoBootUtc, $(if ($null -ne $diasQ) { [Math]::Floor($diasQ) } else { $wi.DiasLigado }) } else { '' }))
        , @('Inicialização Rápida', $(if ($wi) { & $sn $wi.InicializacaoRapida } else { '' }))
        , @('Fabricante e modelo', $(if ($f -and $f.Lida) { ('{0} {1}' -f $f.Fabricante, $f.Modelo).Trim() } else { '' }))
        , @('Número de série', $(if ($f -and $f.Lida) { $(if ($f.NumeroSerie) { $f.NumeroSerie } else { 'não informado pelo fabricante' }) } else { '' }))
        , @('BIOS', $(if ($f -and $f.BiosVersao) { '{0}{1}' -f $f.BiosVersao, $(if ($f.BiosDataUtc) { ' de ' + (Format-DataEquipamento $f.BiosDataUtc -SoDia) } else { '' }) } else { '' }))
        , @('Processador', $(if ($f -and $f.Processador) { '{0}{1}' -f $f.Processador, $(if ($f.Nucleos) { ' ({0} núcleo(s), {1} thread(s))' -f $f.Nucleos, $f.Threads } else { '' }) } else { '' }))
        , @('Memória (instalada / utilizável)', $(if ($f -and $f.Lida) { '{0} / {1} · {2} de {3} slot(s) em uso' -f $(if ($null -ne $f.MemoriaInstaladaBytes) { Format-Bytes $f.MemoriaInstaladaBytes } else { 'n/d' }), $(if ($null -ne $f.MemoriaUtilizavelBytes) { Format-Bytes $f.MemoriaUtilizavelBytes } else { 'n/d' }), $(if ($null -ne $f.SlotsUsados) { $f.SlotsUsados } else { 'n/d' }), $(if ($f.SlotsTotal) { $f.SlotsTotal } else { 'n/d' }) } else { '' }))
        , @('Bateria', $(if ($f -and $f.Bateria) { $(if ($f.Bateria.Presente -eq $false) { 'sem bateria (não se aplica)' } elseif ($null -eq $f.Bateria.Presente) { '' } elseif ($null -ne $f.Bateria.SaudePct) { '{0}% da capacidade de projeto' -f $f.Bateria.SaudePct } else { 'capacidade não informada' }) } else { '' }))
        , @('Junção', $(if ($en -and $en.Lido) { switch ("$($en.Juncao)") { 'Hibrido' { 'Entra ID + domínio AD (híbrido)' } 'EntraID' { 'Entra ID' } 'DominioAD' { 'domínio AD' } default { 'nenhuma (grupo de trabalho)' } } } else { '' }))
        , @('Gerenciamento (MDM)', $(if ($en) { $(if ($en.Mdm -eq $true) { 'Intune{0}' -f $(if ($en.UltimaSincronizacaoUtc) { '; última sincronização ' + $en.UltimaSincronizacaoUtc + ' UTC' } else { '' }) } elseif ($en.Mdm -eq $false) { 'nenhum' } else { '' }) } else { '' }))
        , @('Windows Update', $(if ($wu) { '{0}{1}{2}' -f (Get-TextoFonteWindowsUpdate "$($wu.Fonte)"), $(if ($wu.UltimaInstalacaoUtc) { '; última instalação ' + $wu.UltimaInstalacaoUtc + ' UTC' } else { '' }), $(if ($wu.UltimaBuscaUtc) { '; última busca ' + $wu.UltimaBuscaUtc + ' UTC' } else { '' }) } else { '' }))
    )
    & $w '<dl class="fatos">'
    foreach ($par in $fatos) { & $w ('<div><dt>{0}</dt><dd>{1}</dd></div>' -f (& $e $par[0]), $(if ("$($par[1])") { & $e $par[1] } else { '<span class="meta">não verificado</span>' })) }
    & $w '</dl>'
    $ach = @(@($q.Achados) | Where-Object { $_ })
    & $w '<div class="rolagem"><table><thead><tr><th scope="col">Área</th><th scope="col">Situação</th><th scope="col">Achado</th><th scope="col">Próximo passo</th></tr></thead><tbody>'
    foreach ($x in $ach) { & $w ('<tr><td>{0}</td><td class="{1}">{2}</td><td>{3}</td><td>{4}</td></tr>' -f (& $e (Get-TextoAreaEquipamento "$($x.Area)")), (& $cls "$($x.Nivel)"), (& $e (& $rot "$($x.Nivel)")), (& $e $x.Texto), (& $e $x.ProximoPasso)) }
    & $w '</tbody></table></div>'
    $dk = @(if ($q.Discos) { @($q.Discos.Itens) | Where-Object { $_ } })
    if ($dk.Count) {
        & $w '<h3>Discos físicos</h3><div class="rolagem"><table><thead><tr><th scope="col">Disco</th><th scope="col">Tipo</th><th scope="col" class="num">Tamanho</th><th scope="col">Saúde</th><th scope="col" class="num">Desgaste</th><th scope="col" class="num">Temperatura</th><th scope="col" class="num">Erros não corrigidos</th><th scope="col" class="num">Horas ligado</th></tr></thead><tbody>'
        foreach ($d in $dk) {
            $nd = if ("$($d.Contadores)" -eq 'Lidos') { 'n/d' } else { 'não verificado' }   # revisão 7.3.7: contador lido em parte = n/d, nunca célula vazia nem 0
            & $w ('<tr><td>{0}</td><td>{1}</td><td class="num">{2}</td><td class="{3}">{4}</td><td class="num">{5}</td><td class="num">{6}</td><td class="num">{7}</td><td class="num">{8}</td></tr>' -f (& $e $d.Nome), (& $e ('{0}, {1}' -f $d.Midia, $d.Barramento)), (& $e (Format-Bytes $d.Bytes)),
                (& $cls "$($d.Nivel)"), (& $e $d.Saude), (& $e $(if ($null -ne $d.Desgaste) { '{0}%' -f $d.Desgaste } else { $nd })), (& $e $(if ($null -ne $d.Temperatura) { '{0} °C' -f $d.Temperatura } else { $nd })),
                (& $e $(if ($null -ne $d.ErrosNaoCorrigidos) { $d.ErrosNaoCorrigidos } else { $nd })), (& $e $(if ($null -ne $d.HorasLigado) { [Math]::Round($d.HorasLigado) } else { $nd })))
        }
        & $w '</tbody></table></div>'
    }
    $vl = @(if ($f) { @($f.Volumes) | Where-Object { $_ } })
    if ($vl.Count) {
        & $w '<h3>Unidades</h3><div class="rolagem"><table><thead><tr><th scope="col">Unidade</th><th scope="col">Sistema de arquivos</th><th scope="col" class="num">Livre</th><th scope="col" class="num">Total</th><th scope="col" class="num">% livre</th></tr></thead><tbody>'
        foreach ($v in $vl) { & $w ('<tr><td>{0}</td><td>{1}</td><td class="num">{2}</td><td class="num">{3}</td><td class="num {4}">{5}</td></tr>' -f (& $e $v.Letra), (& $e $v.SistemaArquivos), (& $e (Format-Bytes $v.LivreBytes)), (& $e (Format-Bytes $v.Bytes)), (& $cls "$($v.Nivel)"), (& $e $v.PctLivre)) }
        & $w '</tbody></table></div>'
    }
    $ei = @(if ($q.Espaco) { @($q.Espaco.Itens) | Where-Object { $_ } })
    if ($ei.Count) {
        & $w '<h3>Espaço do sistema (estimativa)</h3><div class="rolagem"><table><thead><tr><th scope="col">Pasta</th><th scope="col">Situação</th></tr></thead><tbody>'
        foreach ($i in $ei) { & $w ('<tr><td>{0}</td><td>{1}</td></tr>' -f (& $e $i.Nome), (& $e $i.Texto)) }
        & $w ('</tbody></table></div><p class="meta">Total estimado: {0}{1}. Só contagem: nada foi apagado. Limpeza de Disco: Win+R, cleanmgr, "Limpar arquivos do sistema".</p>' -f $(if ($q.Espaco.Parcial) { 'pelo menos ' } else { '' }), (& $e (Format-Bytes $q.Espaco.TotalBytes)))
    }
    return ($h -join '')
}
