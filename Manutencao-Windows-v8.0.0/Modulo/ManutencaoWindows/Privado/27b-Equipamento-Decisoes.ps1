# Manutenção Windows Unificada — módulo ManutencaoWindows
# 27b-Equipamento-Decisoes
# 7.3.7 — novo: as DECISÕES (puras) dos diagnósticos só de leitura da opção 7: cada fonte bruta (27) vira um modelo
# com os achados — nível, texto genérico (sem série, MAC, SSID, locatário, DeviceId nem conta) e o próximo passo em
# TEXTO. Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.
# 8.0.0 — divisão por tamanho (partes com até 600 linhas): 1 função(ões) foram para 27d-Equipamento-WindowsUpdate.ps1, com o mesmo texto.

# =============================================================================
#  SEÇÃO 27b — EQUIPAMENTO E WINDOWS: DECISÕES PURAS (7.3.7)
#  Regras: fonte que falhou, esgotou o prazo ou não teve privilégio é "não verificado" ([SEM DADO]), nunca "sem
#  problemas"; nada aqui lê o Windows, o relógio ou o estado global ("agora" vem por parâmetro).
#  Níveis (os do painel): Falha > Atencao > Pendente > SemDado > Conforme > Info.
# =============================================================================

function New-AchadoEquipamento {
    <# PURA (7.3.7): um achado — área, nível do painel, texto genérico e o próximo passo (texto; nada é aberto). #>
    param([string]$Area, [string]$Nivel, [string]$Texto, [string]$ProximoPasso = '')
    return [pscustomobject]@{ Area = $Area; Nivel = $Nivel; Texto = $Texto; ProximoPasso = $(if ($ProximoPasso) { $ProximoPasso } else { $null }) }
}

function Get-PesoNivelEquipamento {
    <# PURA (7.3.7): gravidade do nível para ordenar e resumir (Falha 5 … Info 0). #>
    param([string]$Nivel)
    switch ($Nivel) { 'Falha' { return 5 } 'Atencao' { return 4 } 'Pendente' { return 3 } 'SemDado' { return 2 } 'Conforme' { return 1 } default { return 0 } }
}

function ConvertTo-DataUtcEquipamento {
    <#
      PURA (7.3.7): data em UTC a partir de [datetime], ISO 8601 ("o"), o formato do dsregcmd ("2026-12-01
      10:15:30.000 UTC") ou o do OMA-DM ("20261201T101530Z"). Ilegível ou vazio = $null (nunca "agora").
    #>
    param($Valor)
    if ($null -eq $Valor) { return $null }
    if ($Valor -is [datetime]) { if ($Valor.Kind -eq [DateTimeKind]::Utc) { return $Valor }; return $Valor.ToUniversalTime() }
    $t = "$Valor".Trim()
    if (-not $t) { return $null }
    if ($t -match '^(?<a>\d{4})(?<m>\d{2})(?<d>\d{2})T(?<h>\d{2})(?<n>\d{2})(?<s>\d{2})Z$') { $t = '{0}-{1}-{2}T{3}:{4}:{5}Z' -f $Matches['a'], $Matches['m'], $Matches['d'], $Matches['h'], $Matches['n'], $Matches['s'] }
    elseif ($t -match '^(?<d>\d{4}-\d{2}-\d{2})[ T](?<h>\d{2}:\d{2}:\d{2})(?:\.\d+)?\s*UTC$') { $t = '{0}T{1}Z' -f $Matches['d'], $Matches['h'] }
    elseif ($t -notmatch '^\d{4}-\d{2}-\d{2}') { return $null }
    try { return ([datetime]::Parse($t, [Globalization.CultureInfo]::InvariantCulture)).ToUniversalTime() } catch { return $null }
}

function Format-DataEquipamento {
    <# PURA (7.3.7): data UTC -> "dd/MM/yyyy HH:mm" no fuso local; -SoDia: "dd/MM/yyyy" do dia em UTC, sem converter (revisão
       7.3.7: a data da BIOS é meia-noite UTC e no fuso local cairia no dia anterior a oeste de Greenwich); $null = "". #>
    param($Utc, [switch]$SoDia)
    $d = ConvertTo-DataUtcEquipamento $Utc
    if ($null -eq $d) { return '' }
    if ($SoDia) { return $d.ToString('dd/MM/yyyy', [Globalization.CultureInfo]::InvariantCulture) }
    return $d.ToLocalTime().ToString('dd/MM/yyyy HH:mm', [Globalization.CultureInfo]::InvariantCulture)
}

function Get-DiasDesdeEquipamento {
    <# PURA (7.3.7): dias EXATOS entre a data e -AgoraUtc ($null se ilegível; futuro = 0). Revisão 7.3.7: as decisões usam o valor
       exato (arredondado a 0,1 dia, 6,96 já valia 7 e 70 min viravam "menos de 1 min"); ticks em [decimal]: igual no 5.1 e no 7. #>
    param($Utc, [datetime]$AgoraUtc)
    $d = ConvertTo-DataUtcEquipamento $Utc
    if ($null -eq $d) { return $null }
    return [Math]::Max(0.0, [double]([decimal]($AgoraUtc.ToUniversalTime() - $d).Ticks / [decimal]864000000000))   # 0.0: com 0 o PowerShell escolhe Max(int, int) e 6,9 vira 7
}

function ConvertTo-EstadoFonteEquipamento {
    <#
      PURA (7.3.7): resultado de um bloco (Invoke-LeiturasEquipamento) -> Consultada, TempoEsgotado, SemPrivilegio
      ou Falhou, com o erro. Saída presente = Consultada (os erros parciais ficam dentro dela).
    #>
    param($Resultado)
    if (-not $Resultado) { return [pscustomobject]@{ Estado = 'Falhou'; Erro = 'não executada' } }
    if ($null -ne $Resultado.Saida) { return [pscustomobject]@{ Estado = 'Consultada'; Erro = $null } }
    $e = "$($Resultado.Erro)"
    if ($e -match '(?i)tempo limite') { return [pscustomobject]@{ Estado = 'TempoEsgotado'; Erro = $e } }
    if ($e -match '(?i)acesso negado|access (is )?denied|0x80041003|0x80070005') { return [pscustomobject]@{ Estado = 'SemPrivilegio'; Erro = $e } }
    return [pscustomobject]@{ Estado = 'Falhou'; Erro = $(if ($e) { $e } else { 'sem resposta' }) }
}

function Get-TextoEstadoFonteEquipamento {
    <# PURA (7.3.7): texto do estado de uma fonte que NÃO foi lida ("não verificado — ..."). #>
    param($Estado)
    $e = if ($Estado) { "$($Estado.Estado)" } else { 'Falhou' }
    $m = switch ($e) { 'TempoEsgotado' { 'tempo limite esgotado' } 'SemPrivilegio' { 'exige administrador' } 'NaoSeAplica' { 'não se aplica' } default { 'a consulta falhou' } }
    return ('não verificado — {0}{1}' -f $m, $(if ($Estado -and $Estado.Erro -and $e -eq 'Falhou') { ': ' + $Estado.Erro } else { '' }))
}

function ConvertTo-WindowsEquipamento {
    <#
      PURA (7.3.7): estado do Windows — versão de recurso e build.UBR (Registro; o nome vem do CIM, pois o
      ProductName do Registro diz "Windows 10" também no 11), último boot "há N dias" (7 ou mais = Atencao: peça
      para REINICIAR), Inicialização Rápida (HiberbootEnabled=1 com a hibernação ligada: Desligar não reinicia) e o
      reinício pendente DO WINDOWS, cada sinal separado (CBS, Windows Update, renomeações) — fato separado do
      "Reinício pendente" da execução, que não muda. -Reinicio $null = não verificado.
    #>
    param($Registro, $Ficha, $Reinicio, [datetime]$AgoraUtc)
    $v = if ($Registro) { $Registro.Versao } else { $null }
    $nome = if ($Ficha -and $Ficha.SistemaNome) { ("$($Ficha.SistemaNome)" -replace '^Microsoft\s+', '') } elseif ($v -and $v.Produto) { "$($v.Produto)" } else { 'Windows' }
    $rec = if ($v -and $v.VersaoRecurso) { "$($v.VersaoRecurso)" } elseif ($v -and $v.ReleaseId) { "$($v.ReleaseId)" } else { $null }
    $build = if ($v -and $v.Build) { "$($v.Build)" } elseif ($Ficha -and $Ficha.SistemaBuild) { "$($Ficha.SistemaBuild)" } else { $null }
    $bc = if ($build -and $v -and $null -ne $v.Ubr) { '{0}.{1}' -f $build, $v.Ubr } else { $build }
    $boot = if ($Ficha) { $Ficha.UltimoBootUtc } else { $null }
    $dias = Get-DiasDesdeEquipamento $boot $AgoraUtc
    $fr = if ($Registro) { $Registro.InicializacaoRapida } else { $null }
    $rapida = if (-not $fr -or $null -eq $fr.HiberbootEnabled) { $null } else { ([int]$fr.HiberbootEnabled -eq 1) -and ($null -eq $fr.HibernateEnabled -or [int]$fr.HibernateEnabled -ne 0) }
    $rp = if ($Reinicio) { [pscustomobject]@{ Lido = $true; CBS = [bool]$Reinicio.CBS; WindowsUpdate = [bool]$Reinicio.WindowsUpdate; Renomeacoes = [bool]$Reinicio.RenomeacoesPendentes } }
          else { [pscustomobject]@{ Lido = $false; CBS = $null; WindowsUpdate = $null; Renomeacoes = $null } }
    $a = New-Object System.Collections.ArrayList
    [void]$a.Add((New-AchadoEquipamento 'Windows' 'Info' ('{0}{1}{2}' -f $nome, $(if ($rec) { ' ' + $rec } else { '' }), $(if ($bc) { ' (build {0})' -f $bc } else { '' }))))
    $dicaRap = if ($rapida -eq $true) { ': com a Inicialização Rápida ligada, Desligar e ligar NÃO reinicia o Windows' } else { '' }
    if ($null -eq $dias) { [void]$a.Add((New-AchadoEquipamento 'Windows' 'SemDado' 'último reinício não verificado')) }
    elseif ($dias -ge 7) { [void]$a.Add((New-AchadoEquipamento 'Windows' 'Atencao' ('ligado há {0} dias sem reiniciar (desde {1})' -f [Math]::Floor($dias), (Format-DataEquipamento $boot)) ('Reinicie o computador (Iniciar, Energia, Reiniciar){0}.' -f $dicaRap))) }
    else { [void]$a.Add((New-AchadoEquipamento 'Windows' 'Conforme' ('último reinício {0} ({1})' -f (Format-IdadeTexto -Segundos ([Math]::Round($dias * 86400))), (Format-DataEquipamento $boot)))) }
    if ($rapida -eq $true) { [void]$a.Add((New-AchadoEquipamento 'Windows' 'Info' 'Inicialização Rápida ligada: Desligar não reinicia o Windows; use Reiniciar')) }
    elseif ($rapida -eq $false) { [void]$a.Add((New-AchadoEquipamento 'Windows' 'Info' 'Inicialização Rápida desligada: Desligar e ligar também reinicia o Windows')) }
    if (-not $rp.Lido) { [void]$a.Add((New-AchadoEquipamento 'Windows' 'SemDado' 'reinício pendente do Windows não verificado')) }
    else {
        $sinais = @(@(if ($rp.CBS) { 'componentes (CBS)' }) + @(if ($rp.WindowsUpdate) { 'Windows Update' }) + @(if ($rp.Renomeacoes) { 'renomeações de arquivos' }))
        if ($sinais.Count) { [void]$a.Add((New-AchadoEquipamento 'Windows' 'Pendente' ('reinício pendente do Windows: {0}' -f ($sinais -join ', ')) 'Reinicie o computador para concluir o que o Windows instalou ou atualizou.')) }
        else { [void]$a.Add((New-AchadoEquipamento 'Windows' 'Conforme' 'nenhum reinício pendente do Windows (componentes, Windows Update, renomeações)')) }
    }
    if (-not $Registro) { [void]$a.Add((New-AchadoEquipamento 'Windows' 'SemDado' 'versão e Inicialização Rápida não verificadas — a leitura do Registro falhou')) }
    elseif (@(@($Registro.Erros) | Where-Object { $_ }).Count) { [void]$a.Add((New-AchadoEquipamento 'Windows' 'SemDado' ('leitura parcial do Registro: {0}' -f (@(@($Registro.Erros) | Where-Object { $_ }) -join ' | ')))) }
    return [pscustomobject]@{ Nome = $nome; VersaoRecurso = $rec; Build = $build; BuildCompleto = $bc; UltimoBootUtc = $boot
                              DiasLigado = $(if ($null -ne $dias) { [Math]::Round($dias, 1) } else { $null })   # 1 casa só para exibição: a decisão usou o valor exato
                              InicializacaoRapida = $rapida; ReinicioPendente = $rp; Achados = @($a) }
}

function ConvertTo-SerieEquipamento {
    <# PURA (7.3.7): número de série útil, ou $null para os genéricos que o fabricante deixa ("Default string", "To be filled by O.E.M.", só zeros…) e os curtos demais. #>
    param([string]$Texto)
    $t = "$Texto".Trim()
    if ($t.Length -lt 4) { return $null }
    if ($t -match '(?i)^(default string|to be filled.*|system serial number|chassis serial number|not (specified|applicable|available)|none|n/?a|invalid|empty|0+|1234567890?|x+|serial ?number)$') { return $null }
    return $t
}

function ConvertTo-FichaEquipamento {
    <#
      PURA (7.3.7): ficha do equipamento — fabricante, modelo, série (só no relatório LOCAL; a telemetria mascara
      NumeroSerie), BIOS (versão e data), CPU, memória instalada (soma dos pentes) × utilizável e os pentes (slot,
      tamanho, velocidade, tipo; slots usados/total), volumes fixos (menos de 10% livre = Atencao), bateria (menos
      de 60% da capacidade de projeto = Atencao; sem bateria = não se aplica, mas só com a classe Win32_Battery LIDA:
      se ela falhou, Presente = $null, "não verificada") e a sinergia com os certificados UEFI
      (-ResultadoUefi BloqueadoFirmware ou KEKOEMAusente: o próximo passo cita fabricante, modelo e BIOS). Revisão
      7.3.7: a classe que NÃO foi lida (Win32_Processor, Win32_PhysicalMemory, Win32_PhysicalMemoryArray) deixa o
      número nulo ("n/d") — nunca 0 byte instalado, 1 slot em uso ou 1 processador de uma leitura perdida.
    #>
    param($Bruto, $Estado, [string]$ResultadoUefi = '')
    $a = New-Object System.Collections.ArrayList
    if (-not $Bruto) {
        [void]$a.Add((New-AchadoEquipamento 'Equipamento' 'SemDado' ('ficha do equipamento {0}' -f (Get-TextoEstadoFonteEquipamento $Estado))))
        return [pscustomobject]@{ Lida = $false; Pentes = @(); Volumes = @(); Bateria = $null; Achados = @($a) }
    }
    $errosF = @(@($Bruto.Erros) | Where-Object { $_ } | ForEach-Object { "$_".Trim() })   # 8.0.0 (B3): sem espaço no fim
    $falhou = { param([string]$Classe) [bool](@($errosF | Where-Object { "$_" -like ($Classe + ':*') }).Count) }
    $memLida = -not (& $falhou 'Win32_PhysicalMemory'); $cpuLida = -not (& $falhou 'Win32_Processor'); $arrLido = -not (& $falhou 'Win32_PhysicalMemoryArray')
    $tipos = @{ 20 = 'DDR'; 21 = 'DDR2'; 22 = 'DDR2 FB-DIMM'; 24 = 'DDR3'; 26 = 'DDR4'; 27 = 'LPDDR'; 28 = 'LPDDR2'; 29 = 'LPDDR3'; 30 = 'LPDDR4'; 34 = 'DDR5'; 35 = 'LPDDR5' }
    $pentes = @(if ($memLida) { @($Bruto.Pentes) | Where-Object { $_ } | ForEach-Object {
        [pscustomobject]@{ Slot = $(if ($_.Slot) { $_.Slot } else { $_.Banco }); Bytes = [long]$_.Bytes; Mhz = $(if ([int]$_.Mhz -gt 0) { [int]$_.Mhz } else { $null })
                           Tipo = $(if ($tipos.ContainsKey([int]$_.TipoSmbios)) { $tipos[[int]$_.TipoSmbios] } else { $null }) } } })
    $inst = if ($pentes.Count) { [long](@($pentes | ForEach-Object { $_.Bytes }) | Measure-Object -Sum).Sum } else { $null }
    $util = if ($null -ne $Bruto.MemoriaUtilizavelBytes) { [long]$Bruto.MemoriaUtilizavelBytes } else { $null }
    $cpus = @(if ($cpuLida) { @($Bruto.Processadores) | Where-Object { $_ } })
    $cpu = $cpus | Select-Object -First 1
    $serie = ConvertTo-SerieEquipamento $Bruto.SerieBios
    if (-not $serie) { $serie = ConvertTo-SerieEquipamento $Bruto.SerieChassi }
    $port = [bool](@(@($Bruto.ChassiTipos) | Where-Object { [int]$_ -in @(8, 9, 10, 11, 14, 30, 31, 32) }).Count)   # portátil, laptop, notebook, de mão, subnotebook, tablet, conversível, destacável
    # 8.0.0 (B2): unidade virtual (sem partição em disco) fica fora da ficha e é contada à parte (ConvertTo-VolumesFichaEquipamento)
    $fv = ConvertTo-VolumesFichaEquipamento -Volumes $Bruto.Volumes
    $vols = $fv.Volumes; $virtuais = $fv.Virtuais
    $bats = @(@($Bruto.Baterias) | Where-Object { $_ })
    $batLida = -not (& $falhou 'Win32_Battery')   # classe não lida: bateria "não verificada", nunca "sem bateria"
    $capLida = -not ((& $falhou 'BatteryStaticData') -or (& $falhou 'BatteryFullChargedCapacity'))
    $saude = if ($bats.Count -and [double]$Bruto.CapacidadeProjetoMWh -gt 0 -and [double]$Bruto.CapacidadeCargaMWh -gt 0) { [Math]::Round(100.0 * [double]$Bruto.CapacidadeCargaMWh / [double]$Bruto.CapacidadeProjetoMWh, 0) } else { $null }
    $carga = if ($bats.Count) { @($bats | Where-Object { $null -ne $_.CargaPct } | ForEach-Object { [int]$_.CargaPct }) | Select-Object -First 1 } else { $null }
    $bat = [pscustomobject]@{ Presente = $(if ($bats.Count) { $true } elseif ($batLida) { $false } else { $null }); SaudePct = $saude; CargaPct = $carga
                              Nivel = $(if (-not $bats.Count) { $(if ($batLida) { 'Info' } else { 'SemDado' }) } elseif ($null -eq $saude) { 'SemDado' } elseif ($saude -lt 60) { 'Atencao' } else { 'Conforme' }) }
    $fabMod = ('{0} {1}' -f $Bruto.Fabricante, $Bruto.Modelo).Trim()
    $bios = '{0}{1}' -f $(if ($Bruto.BiosVersao) { 'BIOS ' + $Bruto.BiosVersao } else { 'BIOS não lida' }), $(if ($Bruto.BiosDataUtc) { ' de ' + (Format-DataEquipamento $Bruto.BiosDataUtc -SoDia) } else { '' })
    [void]$a.Add((New-AchadoEquipamento 'Equipamento' 'Info' ('{0}; {1}' -f $(if ($fabMod) { $fabMod } else { 'fabricante e modelo não informados' }), $bios)))
    if ($null -ne $inst -and $null -ne $util -and $inst -gt 0 -and $util -lt (0.75 * $inst)) {
        [void]$a.Add((New-AchadoEquipamento 'Equipamento' 'Atencao' ('só {0} dos {1} de memória instalada estão utilizáveis' -f (Format-Bytes $util), (Format-Bytes $inst)) 'Confira no BIOS/UEFI o remapeamento de memória e a memória reservada ao vídeo; se continuar, teste os pentes.'))
    }
    foreach ($v in @($vols | Where-Object { $_.Nivel -eq 'Atencao' })) {
        [void]$a.Add((New-AchadoEquipamento 'Equipamento' 'Atencao' ('unidade {0} com {1}% livre ({2} de {3})' -f $v.Letra, $v.PctLivre, (Format-Bytes $v.LivreBytes), (Format-Bytes $v.Bytes)) 'Libere espaço: a seção "Espaço do sistema" mostra o que a Limpeza de Disco (cleanmgr) pode remover.'))
    }
    if ($virtuais.Count) { [void]$a.Add((New-AchadoEquipamento 'Equipamento' 'Info' ('{0} unidade(s) virtual(is) fora da ficha (sem partição em disco, como a do Google Drive): {1}' -f $virtuais.Count, ($virtuais -join ', ')))) }
    # 8.0.0 (B3): a falha das classes da bateria vai numa linha só (a da bateria, com o motivo), não também na "leitura parcial"
    $rxBat = '^(BatteryStaticData|BatteryFullChargedCapacity):'
    $erroBat = @($errosF | Where-Object { "$_" -match $rxBat }) | Select-Object -First 1
    $errosF = @($errosF | Where-Object { "$_" -notmatch $rxBat })
    if ($bats.Count) {
        if ($null -eq $saude) { [void]$a.Add((New-AchadoEquipamento 'Equipamento' 'SemDado' $(if ($capLida) { 'capacidade da bateria não informada pelo firmware' } else { 'capacidade da bateria não verificada — a consulta ao firmware falhou ({0})' -f ("$erroBat" -replace $rxBat, '').Trim() }))) }
        elseif ($saude -lt 60) { [void]$a.Add((New-AchadoEquipamento 'Equipamento' 'Atencao' ('bateria com {0}% da capacidade de projeto' -f $saude) 'Considere a troca da bateria (assistência do fabricante).')) }
        else { [void]$a.Add((New-AchadoEquipamento 'Equipamento' 'Conforme' ('bateria com {0}% da capacidade de projeto' -f $saude))) }
    }
    if ($ResultadoUefi -in @('BloqueadoFirmware', 'KEKOEMAusente')) {
        $motivo = if ($ResultadoUefi -eq 'BloqueadoFirmware') { 'o firmware recusou a atualização dos certificados UEFI' } else { 'falta a KEK do fabricante para os certificados UEFI 2023' }
        [void]$a.Add((New-AchadoEquipamento 'Equipamento' 'Atencao' $motivo ('Atualize o firmware (BIOS/UEFI) pelo suporte do fabricante: {0}, {1}.' -f $(if ($fabMod) { $fabMod } else { 'fabricante e modelo não informados' }), $bios)))
    }
    if ($errosF.Count) { [void]$a.Add((New-AchadoEquipamento 'Equipamento' 'SemDado' ('leitura parcial da ficha: {0}' -f ($errosF -join ' | ')))) }
    return [pscustomobject]@{
        Lida = $true; Fabricante = $Bruto.Fabricante; Modelo = $Bruto.Modelo; Familia = $Bruto.Familia; NumeroSerie = $serie; Portatil = $port
        BiosVersao = $Bruto.BiosVersao; BiosDataUtc = $Bruto.BiosDataUtc
        Processador = $(if ($cpu) { $cpu.Nome } else { $null }); Nucleos = $(if ($cpu) { $cpu.Nucleos } else { $null }); Threads = $(if ($cpu) { $cpu.Threads } else { $null })
        Processadores = $(if ($cpuLida) { $cpus.Count } else { $null })
        MemoriaInstaladaBytes = $inst; MemoriaUtilizavelBytes = $util; Pentes = $pentes; SlotsUsados = $(if ($memLida) { $pentes.Count } else { $null }); SlotsTotal = $(if ($arrLido) { $Bruto.SlotsTotal } else { $null })
        Volumes = $vols; Bateria = $bat; Achados = @($a)
    }
}

function ConvertTo-VolumesFichaEquipamento {
    <#
      PURA (8.0.0, extraída de ConvertTo-FichaEquipamento): os volumes fixos da ficha — {Volumes, Virtuais}. Volumes:
      letra, tamanho, livre, % livre (1 casa), sistema de arquivos e o nível (menos de 10% livre = Atencao), só os com
      tamanho; Virtuais (B2): as letras das unidades virtuais (sem partição em disco, como a do Google Drive), que
      ficam FORA da ficha e são contadas à parte.
    #>
    param([object[]]$Volumes = @())
    $virtuais = @(@($Volumes) | Where-Object { $_ -and $_.Virtual -eq $true } | ForEach-Object { "$($_.Letra)" })
    $vols = @(@($Volumes) | Where-Object { $_ -and [long]$_.Bytes -gt 0 -and $_.Virtual -ne $true } | ForEach-Object {
        $pct = [Math]::Round(100.0 * [double]$_.LivreBytes / [double]$_.Bytes, 1)
        [pscustomobject]@{ Letra = "$($_.Letra)"; Bytes = [long]$_.Bytes; LivreBytes = [long]$_.LivreBytes; PctLivre = $pct; SistemaArquivos = "$($_.SistemaArquivos)"; Nivel = $(if ($pct -lt 10) { 'Atencao' } else { 'Conforme' }) } })
    return [pscustomobject]@{ Volumes = $vols; Virtuais = $virtuais }
}

function ConvertTo-DiscosEquipamento {
    <#
      PURA (7.3.7): saúde física dos discos — saúde e estado do Windows, desgaste, temperatura, erros NÃO corrigidos e
      horas ligado. Unhealthy ou "Predictive Failure" = Falha; Warning, Degraded, erro não corrigido, desgaste de 70%
      ou mais ou temperatura de 70 °C ou mais = Atencao; desgaste de 90% ou mais = Falha. Sem contadores — ou com
      todos nulos (revisão 7.3.7) — (USB, RAID, VM, sem administrador): "não verificado", nunca "sem erros".
    #>
    param($Bruto, $Estado, [bool]$Administrador = $false)
    $a = New-Object System.Collections.ArrayList
    if (-not $Bruto -or $Bruto.Erro) {
        $txt = if ($Bruto -and $Bruto.SemCmdlet) { 'discos físicos não verificados — Get-PhysicalDisk indisponível nesta edição do Windows' }
               elseif ($Bruto -and $Bruto.Erro) { 'discos físicos não verificados — a consulta falhou: {0}' -f $Bruto.Erro } else { 'discos físicos {0}' -f (Get-TextoEstadoFonteEquipamento $Estado) }
        [void]$a.Add((New-AchadoEquipamento 'Discos' 'SemDado' $txt))
        return [pscustomobject]@{ Lidos = $false; Itens = @(); Achados = @($a) }
    }
    $midias = @{ '0' = 'tipo não informado'; 'Unspecified' = 'tipo não informado'; '3' = 'HDD'; '4' = 'SSD'; '5' = 'SCM' }
    $barr = @{ '1' = 'SCSI'; '3' = 'ATA'; '7' = 'USB'; '8' = 'RAID'; '9' = 'iSCSI'; '10' = 'SAS'; '11' = 'SATA'; '12' = 'SD'; '13' = 'MMC'; '15' = 'File Backed Virtual'; '16' = 'Storage Spaces'; '17' = 'NVMe' }
    $saudes = @{ '0' = 'Healthy'; '1' = 'Warning'; '2' = 'Unhealthy'; '5' = 'Unknown' }
    $nomeS = @{ 'Healthy' = 'saudável'; 'Warning' = 'com aviso'; 'Unhealthy' = 'com falha'; 'Unknown' = 'saúde desconhecida' }
    $itens = foreach ($d in @(@($Bruto.Discos) | Where-Object { $_ })) {
        $m = "$($d.Midia)"; if ($midias.ContainsKey($m)) { $m = $midias[$m] }
        $b = "$($d.Barramento)"; if ($barr.ContainsKey($b)) { $b = $barr[$b] }
        $s = "$($d.Saude)"; if ($saudes.ContainsKey($s)) { $s = $saudes[$s] }
        $op = @(@($d.Operacional) | ForEach-Object { "$_" } | Where-Object { $_ })
        $c = $d.Contadores
        $pares = New-Object System.Collections.ArrayList   # (nível, motivo); o nível do disco é o mais grave
        if ($s -eq 'Unhealthy') { [void]$pares.Add(@('Falha', 'o Windows marca o disco com falha')) }
        elseif ($s -eq 'Warning') { [void]$pares.Add(@('Atencao', 'o Windows marca o disco com aviso')) }
        elseif ($s -ne 'Healthy') { [void]$pares.Add(@('SemDado', 'saúde não informada')) }
        if (@($op | Where-Object { $_ -match '(?i)predictive' }).Count) { [void]$pares.Add(@('Falha', 'falha prevista pelo próprio disco (SMART)')) }
        elseif (@($op | Where-Object { $_ -match '(?i)degraded|lost comm|error' }).Count) { [void]$pares.Add(@('Atencao', ('estado: {0}' -f ($op -join ', ')))) }
        # revisão 7.3.7: contadores LIDOS = algum valor presente; todos nulos (comum sem administrador) = "não verificado", nunca "0 erro"
        $temC = [bool]($c -and @(@($c.Desgaste, $c.Temperatura, $c.ErrosLeituraNaoCorrigidos, $c.ErrosEscritaNaoCorrigidos, $c.HorasLigado) | Where-Object { $null -ne $_ }).Count)
        $estC = if ($temC) { 'Lidos' } elseif ("$($d.ErroContadores)" -match '(?i)acesso negado|access (is )?denied|0x80070005' -or -not $Administrador) { 'SemPrivilegio' } else { 'Indisponiveis' }
        $des = if ($temC -and $null -ne $c.Desgaste) { [double]$c.Desgaste } else { $null }
        $tmp = if ($temC -and [double]$c.Temperatura -gt 0) { [double]$c.Temperatura } else { $null }
        $err = if ($temC -and ($null -ne $c.ErrosLeituraNaoCorrigidos -or $null -ne $c.ErrosEscritaNaoCorrigidos)) { [double]$c.ErrosLeituraNaoCorrigidos + [double]$c.ErrosEscritaNaoCorrigidos } else { $null }
        if ($null -ne $des -and $des -ge 90) { [void]$pares.Add(@('Falha', ('desgaste de {0}% da vida útil' -f $des))) } elseif ($null -ne $des -and $des -ge 70) { [void]$pares.Add(@('Atencao', ('desgaste de {0}% da vida útil' -f $des))) }
        if ($null -ne $tmp -and $tmp -ge 70) { [void]$pares.Add(@('Atencao', ('temperatura de {0} °C' -f $tmp))) }
        if ($null -ne $err -and $err -gt 0) { [void]$pares.Add(@('Atencao', ('{0} erro(s) de leitura/escrita NÃO corrigido(s)' -f $err))) }
        $niv = 'Conforme'
        foreach ($x in $pares) { if ((Get-PesoNivelEquipamento $x[0]) -gt (Get-PesoNivelEquipamento $niv)) { $niv = $x[0] } }
        $motivos = New-Object System.Collections.ArrayList
        foreach ($x in $pares) { [void]$motivos.Add($x[1]) }
        if ($estC -ne 'Lidos' -and $niv -eq 'Conforme') { $niv = 'SemDado'; [void]$motivos.Add($(if ($estC -eq 'SemPrivilegio') { 'contadores não verificados: exigem administrador' } else { 'contadores não verificados (comum em USB, RAID e máquina virtual)' })) }
        [pscustomobject]@{ Nome = "$($d.Nome)"; Midia = $m; Barramento = $b; Bytes = [long]$d.Bytes; Saude = $s; SaudeTexto = $(if ($nomeS.ContainsKey($s)) { $nomeS[$s] } else { $s })
                           Operacional = $op; Contadores = $estC; Desgaste = $des; Temperatura = $tmp; ErrosNaoCorrigidos = $err
                           HorasLigado = $(if ($c -and [double]$c.HorasLigado -gt 0) { [double]$c.HorasLigado } else { $null }); Nivel = $niv; Motivos = @($motivos) }
    }
    $itens = @($itens)
    if ($itens.Count -eq 0) { [void]$a.Add((New-AchadoEquipamento 'Discos' 'SemDado' 'nenhum disco físico informado pelo Windows')) }
    foreach ($i in $itens) {
        $rot = '{0} ({1}, {2}, {3})' -f $(if ($i.Nome) { $i.Nome } else { 'disco' }), $i.Midia, $i.Barramento, (Format-Bytes $i.Bytes)
        $pp = switch ($i.Nivel) { 'Falha' { 'Faça backup AGORA e planeje a troca do disco.' } 'Atencao' { 'Faça backup e acompanhe; se piorar, troque o disco.' } default { '' } }
        $cont = @(@(if ($null -ne $i.Desgaste) { 'desgaste {0}%' -f $i.Desgaste }) + @(if ($null -ne $i.Temperatura) { '{0} °C' -f $i.Temperatura }) + @(if ($null -ne $i.HorasLigado) { '{0} h ligado' -f [Math]::Round($i.HorasLigado) }))
        $txt = if (@($i.Motivos).Count) { @($i.Motivos) -join '; ' } else { '{0}{1}' -f $i.SaudeTexto, $(if ($cont.Count) { ' (' + ($cont -join ', ') + ')' } else { '' }) }
        [void]$a.Add((New-AchadoEquipamento 'Discos' $i.Nivel ('{0}: {1}' -f $rot, $txt) $pp))
    }
    return [pscustomobject]@{ Lidos = $true; Itens = $itens; Achados = @($a) }
}

function Get-DescricaoCodigoDispositivo {
    <# PURA (7.3.7): código do Gerenciador de Dispositivos -> descrição, nível e o próximo passo (texto). 22 = Info (desativado); 14 = Pendente (reinício). #>
    param([int]$Codigo)
    $drv = 'Instale ou atualize o driver (site do fabricante ou Windows Update) e reinicie.'
    $t = switch ($Codigo) {
        1 { 'não está configurado corretamente', $drv } 3 { 'driver corrompido ou sem memória', $drv } 10 { 'não pode ser iniciado', 'Reconecte o dispositivo e reinicie; se continuar, atualize o driver.' }
        12 { 'sem recursos livres suficientes', 'Desative outro dispositivo que conflite ou atualize o BIOS/UEFI.' } 14 { 'precisa reiniciar o computador', 'Reinicie o computador.' }
        18 { 'drivers precisam ser reinstalados', $drv } 19 { 'configuração do Registro incompleta ou danificada', $drv } 21 { 'o Windows está removendo o dispositivo', 'Aguarde e reinicie.' }
        22 { 'desativado', 'Se não foi de propósito, reative no Gerenciador de Dispositivos (Win+X, Gerenciador de Dispositivos).' }
        24 { 'ausente ou sem driver', $drv } 28 { 'driver não instalado', $drv } 29 { 'desativado pelo firmware', 'Ative o dispositivo no BIOS/UEFI.' } 31 { 'o Windows não carregou o driver', $drv }
        32 { 'o serviço do driver está desativado', $drv } 37 { 'o driver falhou ao iniciar', $drv } 39 { 'driver ausente ou corrompido', $drv } 41 { 'o driver carregou mas o hardware não foi achado', 'Reconecte o dispositivo e reinicie.' }
        43 { 'parado por ter informado problemas', 'Reconecte o dispositivo e reinicie; se continuar, atualize o driver ou o firmware.' } 48 { 'driver bloqueado por incompatibilidade', 'Atualize o driver pelo site do fabricante.' }
        52 { 'assinatura digital do driver não verificada', 'Instale o driver assinado do fabricante.' } default { ('código {0}' -f $Codigo), 'Veja o código no Gerenciador de Dispositivos (Win+X, Gerenciador de Dispositivos).' }
    }
    return [pscustomobject]@{ Descricao = $t[0]; ProximoPasso = $t[1]; Nivel = $(if ($Codigo -eq 22) { 'Info' } elseif ($Codigo -eq 14) { 'Pendente' } else { 'Atencao' }) }
}

function ConvertTo-DispositivosEquipamento {
    <#
      PURA (7.3.7): dispositivos com erro, agrupados por nome e código com a contagem. Código 45 (não conectado agora)
      fica FORA (contado em Ignorados); 22 (desativado) é só informativo. Nenhum com erro = Conforme.
    #>
    param($Bruto, $Estado)
    $a = New-Object System.Collections.ArrayList
    if (-not $Bruto -or $Bruto.Erro) {
        [void]$a.Add((New-AchadoEquipamento 'Dispositivos' 'SemDado' $(if ($Bruto -and $Bruto.Erro) { 'dispositivos não verificados — a consulta falhou: {0}' -f $Bruto.Erro } else { 'dispositivos {0}' -f (Get-TextoEstadoFonteEquipamento $Estado) })))
        return [pscustomobject]@{ Lidos = $false; Grupos = @(); Total = 0; Ignorados = 0; Achados = @($a) }
    }
    $todos = @(@($Bruto.Itens) | Where-Object { $_ })
    $ign = @($todos | Where-Object { [int]$_.Codigo -eq 45 }).Count
    $g = [ordered]@{}
    foreach ($d in @($todos | Where-Object { [int]$_.Codigo -ne 45 })) {
        $k = '{0}|{1}' -f "$($d.Nome)".ToLowerInvariant(), [int]$d.Codigo
        if ($g.Contains($k)) { $g[$k].Quantidade++ } else {
            $x = Get-DescricaoCodigoDispositivo ([int]$d.Codigo)
            $g[$k] = [pscustomobject]@{ Nome = $(if ($d.Nome) { "$($d.Nome)" } else { 'dispositivo sem nome' }); Classe = "$($d.Classe)"; Codigo = [int]$d.Codigo; Quantidade = 1; Descricao = $x.Descricao; Nivel = $x.Nivel; ProximoPasso = $x.ProximoPasso }
        }
    }
    $grupos = @(@($g.Values) | Sort-Object @{ Expression = { - (Get-PesoNivelEquipamento $_.Nivel) } }, @{ Expression = { $_.Nome } })
    if ($grupos.Count -eq 0) { [void]$a.Add((New-AchadoEquipamento 'Dispositivos' 'Conforme' 'nenhum dispositivo com erro')) }
    foreach ($x in $grupos) {
        [void]$a.Add((New-AchadoEquipamento 'Dispositivos' $x.Nivel ('{0}{1}{2} — {3} (código {4})' -f $x.Nome, $(if ($x.Quantidade -gt 1) { ' ({0}x)' -f $x.Quantidade } else { '' }), $(if ($x.Classe) { ' [' + $x.Classe + ']' } else { '' }), $x.Descricao, $x.Codigo) $x.ProximoPasso))
    }
    return [pscustomobject]@{ Lidos = $true; Grupos = $grupos; Total = @($todos | Where-Object { [int]$_.Codigo -ne 45 }).Count; Ignorados = $ign; Achados = @($a) }
}

function ConvertFrom-SaidaDsregcmd {
    <# PURA (7.3.7): linhas do "dsregcmd /status" -> campo: valor (o 1º de cada campo; molduras e títulos de seção ficam fora). #>
    param([string[]]$Linhas = @())
    $h = [ordered]@{}
    foreach ($l in @($Linhas)) {
        $t = "$l" -replace '\p{Cc}', ''
        if ($t -notmatch '^\s*(?<k>[A-Za-z][A-Za-z0-9 \-]{0,60}?)\s*:\s?(?<v>.*)$') { continue }
        $k = $Matches['k'].Trim(); $v = $Matches['v'].Trim()
        if (-not $h.Contains($k)) { $h[$k] = $v }
    }
    return $h
}

function ConvertTo-IsoEquipamento {
    <# PURA (7.3.7): data -> texto ISO 8601 em UTC ("o"); ilegível = $null. #>
    param($Valor)
    $d = ConvertTo-DataUtcEquipamento $Valor
    if ($null -eq $d) { return $null }
    return $d.ToString('o', [Globalization.CultureInfo]::InvariantCulture)
}

function ConvertTo-ContasEquipamento {
    <#
      PURA (7.3.7): a conta da SESSÃO (usuário conectado) e a de EXECUÇÃO (token da ferramenta), do modelo de
      identidade (ConvertTo-IdentidadeSessao). Diferentes = Atencao: o PRT e o que é por usuário, lidos aqui, são da
      conta de execução. Contas só nos campos ContaSessao e ContaExecucao (a telemetria os mascara).
    #>
    param($Identidade)
    $a = New-Object System.Collections.ArrayList
    if (-not $Identidade -or -not $Identidade.Sessao -or -not $Identidade.Execucao) { return [pscustomobject]@{ Comparadas = $false; Mesma = $null; ContaSessao = $null; ContaExecucao = $null; Achados = @() } }
    $comp = ("$($Identidade.Sessao.Status)" -eq 'Verificada') -and ("$($Identidade.Execucao.Status)" -eq 'Verificada')
    $mesma = if ($comp) { [bool]$Identidade.Mesma } else { $null }
    if ($mesma -eq $false) {
        [void]$a.Add((New-AchadoEquipamento 'Contas' 'Atencao' 'a ferramenta roda com uma conta diferente da do usuário conectado: o Entra ID (PRT) e o que é por usuário, lidos aqui, são da conta de execução' 'Para ver o PRT do usuário: na sessão dele, sem elevar, rode "dsregcmd /status".'))
    }
    return [pscustomobject]@{ Comparadas = $comp; Mesma = $mesma; ContaSessao = $Identidade.Sessao.Conta; ContaExecucao = $Identidade.Execucao.Conta; Achados = @($a) }
}

function ConvertTo-RedeEquipamento {
    <#
      PURA (7.3.7): rede local para o resumo da opção 7 — a situação do inventário da 7.3.6 (ConvertTo-InventarioRede:
      sem placa física conectada ou APIPA = Falha, sem gateway = Atencao, ok = Conforme, dúvida = SemDado) e o Wi-Fi
      (ConvertFrom-SaidaNetshWlan). Os textos não têm endereço, MAC nem SSID; Inventario e Wifi ficam no modelo só
      para as linhas de detalhe da tela (Add-LinhasEquipamento), e o relatório leva o resumo (ConvertTo-EquipamentoRelatorio).
    #>
    param($Inventario, $Wifi = $null)
    $a = New-Object System.Collections.ArrayList
    if (-not $Inventario -or $Inventario.Consultado -ne $true) {
        [void]$a.Add((New-AchadoEquipamento 'Rede' 'SemDado' ('rede não verificada — a leitura das interfaces falhou: {0}' -f $(if ($Inventario -and $Inventario.Erro) { $Inventario.Erro } else { 'sem resposta' }))))
        return [pscustomobject]@{ Consultada = $false; Situacao = $null; Inventario = $Inventario; Wifi = $Wifi; Achados = @($a) }
    }
    $rs = $Inventario.Resumo; $p = $Inventario.Principal
    $pp = 'A opção 15 mostra os detalhes e testa a conectividade.'
    switch ("$($rs.Situacao)") {
        'REDE_SEM_INTERFACE' { [void]$a.Add((New-AchadoEquipamento 'Rede' 'Falha' 'nenhuma placa de rede física conectada' ('Confira o cabo ou o Wi-Fi. {0}' -f $pp))) }
        'REDE_APIPA'         { [void]$a.Add((New-AchadoEquipamento 'Rede' 'Falha' 'endereço APIPA (169.254.x.x): o DHCP não respondeu' ('Reconecte o cabo ou o Wi-Fi e confira o roteador. {0}' -f $pp))) }
        'REDE_SEM_GATEWAY'   { [void]$a.Add((New-AchadoEquipamento 'Rede' 'Atencao' 'a placa principal não tem gateway padrão' ('Confira a configuração IP da placa (DHCP). {0}' -f $pp))) }
        'REDE_LOCAL_OK'      { [void]$a.Add((New-AchadoEquipamento 'Rede' 'Conforme' ('rede local configurada: {0} com gateway{1}' -f $(if ($p) { $p.Tipo } else { 'placa' }), $(if ($p -and $p.Dhcp -eq $true) { ' (DHCP)' } elseif ($p -and $p.Dhcp -eq $false) { ' (IP fixo)' } else { '' })))) }
        default              { [void]$a.Add((New-AchadoEquipamento 'Rede' 'SemDado' 'situação da rede local não afirmada: leitura incompleta de uma interface' $pp)) }
    }
    $e = if ($Wifi) { "$($Wifi.Estado)" } else { '' }
    if ($e -eq 'Conectado') { [void]$a.Add((New-AchadoEquipamento 'Rede' 'Info' ('Wi-Fi conectado{0}' -f $(if ($null -ne $Wifi.SinalPct) { ', sinal de {0}%' -f $Wifi.SinalPct } else { '' })))) }
    elseif ($e -eq 'SemPermissao') { [void]$a.Add((New-AchadoEquipamento 'Rede' 'Info' 'Wi-Fi não lido: a localização está desligada para aplicativos da área de trabalho')) }
    elseif ($e -eq 'Falhou') { [void]$a.Add((New-AchadoEquipamento 'Rede' 'SemDado' ('a consulta do Wi-Fi falhou: {0}' -f $Wifi.Erro))) }
    return [pscustomobject]@{ Consultada = $true; Situacao = $rs.Situacao; Inventario = $Inventario; Wifi = $Wifi; Achados = @($a) }
}

function ConvertTo-EntraEquipamento {
    <#
      PURA (7.3.7): junção do computador (Entra ID, híbrido, só domínio AD ou nenhuma) e o estado do Entra ID pelo
      "dsregcmd /status" — autenticação do dispositivo, PRT (SSO do Microsoft 365; NO no Entra ID = Atencao) e Windows
      Hello — e o gerenciamento por MDM (Intune): matrículas do Registro (provedor "MS DM Server") ou MdmUrl, e a
      última sincronização OMA-DM (mais de 7 dias = Atencao); "sem gerenciamento" só com as matrículas LIDAS (senão
      SemDado e Mdm = $null). -OutraConta: o PRT lido é o da conta de execução.
      Locatário, DeviceId e UPN só em TenantNomeEntra, TenantIdEntra, DeviceIdEntra e UpnMatriculaIntune (a
      telemetria os mascara; o domínio vai em Dominio, já mascarado); os textos dos achados não os citam.
    #>
    param($Dsreg, $Registro, [bool]$OutraConta = $false, [datetime]$AgoraUtc)
    $a = New-Object System.Collections.ArrayList
    $c = if ($Dsreg -and $Dsreg.Disponivel -and -not $Dsreg.Erro) { ConvertFrom-SaidaDsregcmd -Linhas @($Dsreg.Linhas) } else { $null }
    $campo = { param([string]$k) if ($c -and $c.Contains($k) -and "$($c[$k])".Trim()) { return "$($c[$k])".Trim() }; return $null }
    $sim = { param([string]$k) $v = & $campo $k; if ($null -eq $v) { return $null }; return ($v -ieq 'YES') }
    $aad = & $sim 'AzureAdJoined'; $dom = & $sim 'DomainJoined'; $prt = & $sim 'AzureAdPrt'; $auth = & $campo 'DeviceAuthStatus'
    $juncao = if (-not $c) { $null } elseif ($aad -and $dom) { 'Hibrido' } elseif ($aad) { 'EntraID' } elseif ($dom) { 'DominioAD' } else { 'Nenhuma' }
    if (-not $c) {
        [void]$a.Add((New-AchadoEquipamento 'Entra' 'SemDado' ('Entra ID não verificado — {0}' -f $(if ($Dsreg -and $Dsreg.Erro) { $Dsreg.Erro } else { 'dsregcmd não executado' }))))
    } else {
        $jt = switch ($juncao) { 'Hibrido' { 'ingressado no Entra ID e no domínio AD (híbrido)' } 'EntraID' { 'ingressado no Entra ID' } 'DominioAD' { 'ingressado só no domínio AD' } default { 'não ingressado no Entra ID nem em domínio (grupo de trabalho)' } }
        [void]$a.Add((New-AchadoEquipamento 'Entra' 'Info' ('{0}{1}' -f $jt, $(if ((& $sim 'WorkplaceJoined') -eq $true) { '; conta corporativa registrada' } else { '' }))))
        if ($auth -and $auth -notmatch '^(?i)SUCCESS') { [void]$a.Add((New-AchadoEquipamento 'Entra' 'Atencao' ('o dispositivo não se autenticou no Entra ID (DeviceAuthStatus: {0})' -f $auth) 'Confira no Entra ID se o dispositivo está ativo; pode ser preciso ingressá-lo de novo (suporte).')) }
        $quem = if ($OutraConta) { ' — da conta de execução, não da sessão' } else { '' }
        if ($aad -eq $true) {
            if ($prt -eq $false) { [void]$a.Add((New-AchadoEquipamento 'Entra' 'Atencao' ('PRT = NO: o SSO do Microsoft 365 pode falhar para esta conta{0}' -f $quem) 'Bloqueie e desbloqueie a sessão (Win+L) com a conta do usuário e confira de novo; se continuar, leve o "dsregcmd /status" ao suporte.')) }
            elseif ($prt -eq $true) { [void]$a.Add((New-AchadoEquipamento 'Entra' 'Conforme' ('PRT presente: SSO do Microsoft 365 disponível{0}' -f $quem))) }
            else { [void]$a.Add((New-AchadoEquipamento 'Entra' 'SemDado' ('PRT não informado pelo dsregcmd (conta local, de serviço ou sem sessão do Entra ID){0}' -f $quem))) }
        }
    }
    $mdmUrl = & $campo 'MdmUrl'
    $matr = @(@(if ($Registro) { $Registro.Matriculas }) | Where-Object { $_ -and "$($_.Provedor)" -eq 'MS DM Server' })
    $gerido = [bool]($mdmUrl -or $matr.Count)
    $matrLidas = [bool]($Registro -and -not @(@($Registro.Erros) | Where-Object { "$_" -like 'Enrollments:*' }).Count)   # "sem MDM" só com as matrículas LIDAS
    $upn = @($matr | Where-Object { "$($_.UpnMatriculaIntune)".Trim() } | ForEach-Object { "$($_.UpnMatriculaIntune)".Trim() }) | Select-Object -First 1
    $sync = @(@(if ($Registro) { $Registro.Omadm }) | Where-Object { $_ } | ForEach-Object { ConvertTo-DataUtcEquipamento $_.UltimoSucesso } | Where-Object { $null -ne $_ } | Sort-Object -Descending) | Select-Object -First 1
    $diasSync = if ($null -ne $sync) { Get-DiasDesdeEquipamento $sync $AgoraUtc } else { $null }
    if ($gerido) {
        if ($null -eq $diasSync) { [void]$a.Add((New-AchadoEquipamento 'Entra' 'SemDado' 'gerenciado por MDM (Intune); data da última sincronização não informada')) }
        elseif ($diasSync -gt 7) { [void]$a.Add((New-AchadoEquipamento 'Entra' 'Atencao' ('gerenciado pelo Intune, mas a última sincronização foi há {0} dias ({1})' -f [Math]::Floor($diasSync), (Format-DataEquipamento $sync)) 'Sincronize: Win+I, Contas, Acessar trabalho ou escola, a conta, Informações, Sincronizar.')) }
        else { [void]$a.Add((New-AchadoEquipamento 'Entra' 'Conforme' ('gerenciado pelo Intune; última sincronização {0} ({1})' -f (Format-IdadeTexto -Segundos ([Math]::Round($diasSync * 86400))), (Format-DataEquipamento $sync)))) }
    } elseif ($matrLidas) { [void]$a.Add((New-AchadoEquipamento 'Entra' 'Info' 'sem gerenciamento por MDM (Intune)')) }
    elseif ($c -or $Registro) { [void]$a.Add((New-AchadoEquipamento 'Entra' 'SemDado' 'gerenciamento por MDM (Intune) não verificado — as matrículas do Registro não foram lidas')) }
    return [pscustomobject]@{
        Lido = [bool]$c; Juncao = $juncao; EntraId = $aad; DominioAD = $dom; Dominio = (& $campo 'DomainName'); TenantNomeEntra = (& $campo 'TenantName')
        TenantIdEntra = (& $campo 'TenantId'); DeviceIdEntra = (& $campo 'DeviceId'); AutenticacaoDispositivo = $auth; Prt = $prt
        PrtAtualizadoUtc = (ConvertTo-IsoEquipamento (& $campo 'AzureAdPrtUpdateTime')); WindowsHello = (& $sim 'NgcSet'); PrtDaContaDeExecucao = $OutraConta
        Mdm = $(if ($gerido) { $true } elseif ($matrLidas) { $false } else { $null }); UpnMatriculaIntune = $upn; UltimaSincronizacaoUtc = (ConvertTo-IsoEquipamento $sync)
        DiasSemSincronizar = $(if ($null -ne $diasSync) { [Math]::Round($diasSync, 1) } else { $null }); Achados = @($a)
    }
}

function ConvertTo-EspacoEquipamento {
    <#
      PURA (7.3.7): estimativa do espaço do sistema (cache do Windows Update, WER, Lixeira e Windows.old) — só
      CONTAGEM: nada é apagado. Pasta contada em parte (tempo, acesso negado) = "pelo menos"; links e junções nunca
      são seguidos. Achados informativos, com o caminho da Limpeza de Disco em TEXTO.
    #>
    param($Bruto, $Estado)
    $a = New-Object System.Collections.ArrayList
    if (-not $Bruto) {
        [void]$a.Add((New-AchadoEquipamento 'Espaco' 'SemDado' ('espaço do sistema {0}' -f (Get-TextoEstadoFonteEquipamento $Estado))))
        return [pscustomobject]@{ Lido = $false; Itens = @(); TotalBytes = $null; Parcial = $null; Achados = @($a) }
    }
    $itens = @(foreach ($i in @(@($Bruto.Itens) | Where-Object { $_ })) {
        $obs = @(@(if ($i.TempoEsgotado) { 'contagem interrompida pelo tempo limite' }) + @(if ([int]$i.Negados -gt 0) { '{0} pasta(s) sem acesso (execute como administrador)' -f $i.Negados }) +
                 @(if ([int]$i.Links -gt 0) { '{0} link(s) não seguido(s)' -f $i.Links }) + @(if ($i.Erro) { "$($i.Erro)" }))
        $txt = if (-not $i.Existe) { $(if ($i.Erro) { 'não lido: ' + $i.Erro } else { 'não existe' }) }
               else { '{0}{1} em {2} arquivo(s){3}' -f $(if ($i.Completo) { '' } else { 'pelo menos ' }), (Format-Bytes ([long]$i.Bytes)), [long]$i.Arquivos, $(if ($obs.Count) { ' — ' + ($obs -join '; ') } else { '' }) }
        [pscustomobject]@{ Nome = "$($i.Nome)"; Existe = [bool]$i.Existe; Bytes = [long]$i.Bytes; Arquivos = [long]$i.Arquivos; Completo = [bool]$i.Completo; Texto = $txt } })
    $exist = @($itens | Where-Object { $_.Existe })
    $tot = [long](@($exist | ForEach-Object { $_.Bytes }) | Measure-Object -Sum).Sum
    $parcial = [bool](@($exist | Where-Object { -not $_.Completo }).Count)
    foreach ($i in $itens) {
        $pp = if ($i.Nome -eq 'Windows.old' -and $i.Existe) { 'Instalação anterior do Windows: a Limpeza de Disco a remove ("Limpar arquivos do sistema"); o Windows a apaga sozinho depois de 10 dias.' } else { '' }
        [void]$a.Add((New-AchadoEquipamento 'Espaco' 'Info' ('{0}: {1}' -f $i.Nome, $i.Texto) $pp))
    }
    [void]$a.Add((New-AchadoEquipamento 'Espaco' 'Info' ('total estimado nestas pastas: {0}{1}' -f $(if ($parcial) { 'pelo menos ' } else { '' }), (Format-Bytes $tot)) 'Limpeza de Disco: Win+R, cleanmgr, "Limpar arquivos do sistema". Nada é apagado por esta ferramenta.'))
    return [pscustomobject]@{ Lido = $true; Itens = $itens; TotalBytes = $tot; Parcial = $parcial; Segundos = $Bruto.Segundos; Achados = @($a) }
}

function Get-ResumoEquipamento {
    <# PURA (7.3.7): contagem por nível, o nível geral (o mais grave), o texto curto e os prioritários (Falha, Atencao e Pendente, nessa
       ordem). Revisão 7.3.7: Atencao (marcador [AVISO]) conta como "aviso(s)"; "atenção" é a palavra do [ATENÇÃO], o Pendente. #>
    param([object[]]$Achados = @())
    $todos = @(@($Achados) | Where-Object { $_ })
    $cont = [ordered]@{ Falha = 0; Atencao = 0; Pendente = 0; SemDado = 0; Conforme = 0; Info = 0 }
    foreach ($x in $todos) { $k = "$($x.Nivel)"; if ($cont.Contains($k)) { $cont[$k]++ } }
    $niv = 'Info'; foreach ($k in @('Falha', 'Atencao', 'Pendente', 'SemDado', 'Conforme')) { if ($cont[$k] -gt 0) { $niv = $k; break } }
    $partes = @(@(if ($cont.Falha) { '{0} falha(s)' -f $cont.Falha }) + @(if ($cont.Atencao) { '{0} aviso(s)' -f $cont.Atencao }) + @(if ($cont.Pendente) { '{0} pendente(s)' -f $cont.Pendente }) +
                @(if ($cont.SemDado) { '{0} não verificado(s)' -f $cont.SemDado }))
    $prio = @(foreach ($k in @('Falha', 'Atencao', 'Pendente')) { foreach ($x in $todos) { if ("$($x.Nivel)" -eq $k) { $x } } })
    return [pscustomobject]@{ Nivel = $niv; Contagens = [pscustomobject]$cont; Texto = $(if ($partes.Count) { $partes -join ' · ' } else { 'nada a corrigir' }); Prioritarios = $prio }
}

function Get-ModeloEquipamento {
    <#
      PURA (7.3.7): o modelo dos diagnósticos só de leitura (opção 7 e relatório) a partir das leituras brutas de
      Start-DiagnosticoEquipamento — blocos (Invoke-LeiturasEquipamento), Registro, sinais de reinício
      (Test-ReinicializacaoPendente), dsregcmd, inventário de rede e Wi-Fi, identidade, o resultado dos
      certificados UEFI e "agora" (-AgoraUtc). Cada fonte tem o seu estado (Consultada, TempoEsgotado,
      SemPrivilegio, Falhou); a que não foi lida aparece como "não verificado", nunca como "sem problemas".
    #>
    param($Leituras = $null, $Registro = $null, $Reinicio = $null, $Dsreg = $null, $Inventario = $null, $Wifi = $null, $Identidade = $null,
          [string]$ResultadoUefi = '', [bool]$Administrador = $false, [datetime]$AgoraUtc, [double]$Segundos = 0)
    $res = if ($Leituras -and $Leituras.Resultados) { $Leituras.Resultados } else { [ordered]@{} }
    $fonte = { param([string]$n) if ($res.Contains($n)) { return $res[$n] }; return $null }
    $est = [ordered]@{}; foreach ($n in @('Ficha', 'Discos', 'Dispositivos', 'WindowsUpdate', 'Espaco')) { $est[$n] = ConvertTo-EstadoFonteEquipamento (& $fonte $n) }
    $bruto = { param([string]$n) $r = & $fonte $n; if ($r) { return $r.Saida }; return $null }
    $contas = ConvertTo-ContasEquipamento -Identidade $Identidade
    $win = ConvertTo-WindowsEquipamento -Registro $Registro -Ficha (& $bruto 'Ficha') -Reinicio $Reinicio -AgoraUtc $AgoraUtc
    $ficha = ConvertTo-FichaEquipamento -Bruto (& $bruto 'Ficha') -Estado $est['Ficha'] -ResultadoUefi $ResultadoUefi
    $disc = ConvertTo-DiscosEquipamento -Bruto (& $bruto 'Discos') -Estado $est['Discos'] -Administrador $Administrador
    $disp = ConvertTo-DispositivosEquipamento -Bruto (& $bruto 'Dispositivos') -Estado $est['Dispositivos']
    $rede = ConvertTo-RedeEquipamento -Inventario $Inventario -Wifi $Wifi
    $entra = ConvertTo-EntraEquipamento -Dsreg $Dsreg -Registro $Registro -OutraConta ($contas.Mesma -eq $false) -AgoraUtc $AgoraUtc
    $wu = ConvertTo-WindowsUpdateEquipamento -Bruto (& $bruto 'WindowsUpdate') -Estado $est['WindowsUpdate'] -Politica $(if ($Registro) { $Registro.PoliticaWU } else { $null }) `
                                             -PoliticaMdm $(if ($Registro) { @($Registro.PoliticaWUMdm) } else { @() }) -AgoraUtc $AgoraUtc
    $esp = ConvertTo-EspacoEquipamento -Bruto (& $bruto 'Espaco') -Estado $est['Espaco']
    $todos = @($win.Achados) + @($ficha.Achados) + @($disc.Achados) + @($disp.Achados) + @($rede.Achados) + @($contas.Achados) + @($entra.Achados) + @($wu.Achados) + @($esp.Achados)
    return [pscustomobject]@{
        Versao = 1; ColetadoEmUtc = $AgoraUtc.ToUniversalTime().ToString('o', [Globalization.CultureInfo]::InvariantCulture); Modo = $(if ($Leituras) { "$($Leituras.Modo)" } else { $null }); Segundos = $Segundos
        Fontes = [pscustomobject]$est; Windows = $win; Ficha = $ficha; Discos = $disc; Dispositivos = $disp; Rede = $rede; Contas = $contas; Entra = $entra; WindowsUpdate = $wu; Espaco = $esp
        Resumo = (Get-ResumoEquipamento -Achados $todos)
    }
}
