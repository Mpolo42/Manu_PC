# Manutenção Windows Unificada — módulo ManutencaoWindows
# 27d-Equipamento-WindowsUpdate
# 8.0.0 — parte nova da DIVISÃO de 27b-Equipamento-Decisoes.ps1 (as partes do módulo ficam com até 600 linhas): Windows Update SÓ DE LEITURA na opção 7 (política e histórico, com as correções B1 e B5 da 8.0.0).
# ConvertTo-WindowsUpdateEquipamento veio da 27b (EstruturaPorVersao.Movidas) e recebeu B1 e B5 (AlteracoesPorVersao), com a
# origem da política e o teste "aplicativo da Store" em funções puras próprias; as funções novas estão em FuncoesNovasPorVersao.
# Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

function ConvertTo-WindowsUpdateEquipamento {
    <#
      PURA (7.3.7): Windows Update SÓ DE LEITURA — a política (WSUS, adiamentos, versão-alvo, NoAutoUpdate = Atencao,
      MDM) e o histórico: última instalação (mais de 45 dias = Atencao), falhas de instalação nos últimos 30 dias sem
      sucesso posterior da mesma atualização (Atencao, com o código 0x…), última busca (mais de 7 dias: anotada),
      reinício exigido (Pendente) e as disponíveis da ÚLTIMA busca do próprio Windows (busca offline; Pendente).
      O endereço do WSUS só no campo WUServer (a telemetria o mascara). -Politica $null (Registro não lido): fonte
      NaoVerificada (SemDado), nunca "padrão". Revisão 7.3.7: as definições do antivírus (categoria Definition
      Updates, KB2267602 e afins) ficam FORA da última instalação — com só elas no histórico lido, o registro mais
      antigo dá o limite ("há pelo menos N dias") —; a "mesma atualização" é o mesmo UpdateID, o mesmo KB ou o mesmo
      título sem a versão; as pendentes e o "nenhuma pendente" dizem a data da última busca; os dias são exatos.
    #>
    param($Bruto, $Estado, $Politica = $null, [string[]]$PoliticaMdm = @(), [datetime]$AgoraUtc)
    $a = New-Object System.Collections.ArrayList
    $mdm = @(@($PoliticaMdm) | Where-Object { "$_".Trim() })   # @($null).Count = 1: só nomes de verdade
    $errosWu = @(if ($Bruto) { @($Bruto.Erros) | Where-Object { $_ } })
    $pv = { param([string]$n) if ($Politica -and $Politica.PSObject.Properties[$n]) { return $Politica.$n }; return $null }
    # -Politica $null = o Registro NÃO foi lido: a fonte fica "não verificada", nunca "padrão" nem "sem política".
    # 8.0.0: a ORIGEM (WSUS, MDM, não verificada, agendamento — B5 —, política de grupo ou padrão) vem de Get-OrigemPoliticaWU
    $org = Get-OrigemPoliticaWU -Politica $Politica -Mdm $mdm
    $srv = $org.Servidor; $usa = $org.UsaServidor; $fonte = $org.Fonte
    if ($org.TextoAgenda) { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Info' $org.TextoAgenda)) }
    if ($srv -and $usa) { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Info' 'atualizações por um servidor WSUS definido em política')) }
    elseif ($srv) { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Info' 'servidor WSUS na política, mas UseWUServer desligado: as atualizações vêm da Microsoft')) }
    if ("$(& $pv 'NoAutoUpdate')" -eq '1') { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Atencao' 'a política DESLIGA as atualizações automáticas (NoAutoUpdate=1)' 'Confira a política de grupo com o administrador (gpresult /h relatorio.html).')) }
    if ("$(& $pv 'DoNotConnectToWindowsUpdateInternetLocations')" -eq '1') { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Info' 'a política impede o acesso ao Windows Update na internet')) }
    if ("$(& $pv 'SetDisableUXWUAccess')" -eq '1') { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Info' 'a política esconde do usuário o botão de verificar atualizações')) }
    foreach ($par in @(@('DeferFeatureUpdatesPeriodInDays', 'de recurso'), @('DeferQualityUpdatesPeriodInDays', 'de qualidade'))) {
        $d = & $pv $par[0]; if ($null -ne $d -and "$d" -ne '0') { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Info' ('adiamento das atualizações {0}: {1} dia(s)' -f $par[1], $d))) } }
    if ("$(& $pv 'TargetReleaseVersion')" -eq '1' -and (& $pv 'TargetReleaseVersionInfo')) { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Info' ('versão fixada pela política: {0} {1}' -f (& $pv 'ProductVersion'), (& $pv 'TargetReleaseVersionInfo')).Replace('  ', ' '))) }
    if ($mdm.Count) { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Info' ('{0} configuração(ões) de atualização aplicada(s) pelo MDM (Intune)' -f $mdm.Count))) }
    if ($fonte -eq 'Padrao') { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Info' 'sem política de atualização (WSUS, adiamentos ou MDM)')) }
    elseif ($fonte -eq 'NaoVerificada') { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'SemDado' 'política de atualização não verificada — a leitura do Registro falhou')) }
    $m = [ordered]@{ Lido = [bool]$Bruto; Fonte = $fonte; WUServer = $(if ($srv) { "$srv" } else { $null }); UltimaInstalacaoUtc = $null; DiasSemInstalar = $null; UltimaBuscaUtc = $null
                     DiasSemBuscar = $null; FalhasRecentes = $null; FalhasTitulos = @(); ReinicioExigido = $null; Pendentes = $null; PendentesBaixadas = $null; PendentesCriticas = $null
                     AppsStore = $null }   # 8.0.0 (B1)
    if (-not $Bruto) {
        [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'SemDado' ('histórico do Windows Update {0}' -f (Get-TextoEstadoFonteEquipamento $Estado))))
        $m.Achados = @($a); return [pscustomobject]$m
    }
    # revisão 7.3.7: as DEFINIÇÕES do antivírus vêm várias vezes por dia e ficam FORA da última instalação (com elas o "mais de 45 dias"
    # nunca disparava); a falha se resolve com um sucesso POSTERIOR do mesmo UpdateID, do mesmo KB ou do mesmo título sem a "(Versão …)"
    $ehDef = { param($x) [bool](@(@($x.Categorias) | Where-Object { "$_" -ieq 'e0789628-ce08-4437-be74-2495b842f43b' }).Count) -or
               ("$($x.Titulo)" -match '(?i)\bKB(2267602|2461484|915597)\b|Security Intelligence Update|Definition Update|Intelig[eê]ncia de Seguran[cç]a|Atualiza[cç][aã]o de defini[cç][aã]o') }
    $chaves = { param($x) $t = "$($x.Titulo)"; $sv = ($t -replace '(?i)\s*\((vers[aã]o|version)\b[^)]*\)', '').Trim().ToLowerInvariant()
        @(@(if ("$($x.UpdateId)".Trim()) { 'id:' + "$($x.UpdateId)".Trim().ToLowerInvariant() }) + @(if ($t -match '(?i)\bKB(\d{6,8})\b') { 'kb:' + $Matches[1] }) + @(if ($sv) { 't:' + $sv })) }
    # 8.0.0 (B1): os APLICATIVOS da Microsoft Store também passam pelo histórico do Windows Update (Test-RegistroStoreWU);
    # ficam FORA da última instalação e das falhas e são contados à parte
    $hist = @(@($Bruto.Historico) | Where-Object { $_ })
    $store = @($hist | Where-Object { [int]$_.Operacao -eq 1 -and (Test-RegistroStoreWU $_) })
    $hist = @($hist | Where-Object { -not (Test-RegistroStoreWU $_) })
    $inst = @($hist | Where-Object { [int]$_.Operacao -eq 1 })
    $okT = @{}; $datasOk = New-Object System.Collections.ArrayList
    foreach ($x in @($inst | Where-Object { [int]$_.Resultado -in @(2, 3) })) {
        $d = ConvertTo-DataUtcEquipamento $x.DataUtc; if ($null -eq $d) { continue }
        if (-not (& $ehDef $x)) { [void]$datasOk.Add($d) }
        foreach ($k in @(& $chaves $x)) { if (-not $okT.ContainsKey($k) -or $d -gt $okT[$k]) { $okT[$k] = $d } } }
    $temDef = [bool](@($inst | Where-Object { & $ehDef $_ }).Count)
    $ult = @($datasOk | Sort-Object -Descending) | Select-Object -First 1
    $ultW = ConvertTo-DataUtcEquipamento $Bruto.UltimaInstalacaoUtc   # a data do próprio Windows conta as definições: só vale sem elas no histórico
    # 8.0.0 (B1): a data do Windows também conta os aplicativos da Store: só vale sem eles no histórico lido
    if (-not $temDef -and -not $store.Count -and $null -ne $ultW -and ($null -eq $ult -or $ultW -gt $ult)) { $ult = $ultW }
    $falhas = @(foreach ($x in @($inst | Where-Object { [int]$_.Resultado -in @(4, 5) })) {
        $d = ConvertTo-DataUtcEquipamento $x.DataUtc; if ($null -eq $d) { continue }
        if ((Get-DiasDesdeEquipamento $d $AgoraUtc) -gt 30) { continue }
        if (@(@(& $chaves $x) | Where-Object { $okT.ContainsKey($_) -and $okT[$_] -gt $d }).Count) { continue }   # resolvida depois
        $x })
    $tits = New-Object System.Collections.ArrayList
    foreach ($f in $falhas) { $t = '{0}{1}' -f $f.Titulo, $(if ([long]$f.HResult) { ' (0x{0:X8})' -f ([long]$f.HResult -band [long]4294967295) } else { '' }); if (-not $tits.Contains($t)) { [void]$tits.Add($t) } }
    $diasInst = if ($null -ne $ult) { Get-DiasDesdeEquipamento $ult $AgoraUtc } else { $null }
    $diasBusca = Get-DiasDesdeEquipamento $Bruto.UltimaBuscaUtc $AgoraUtc
    $m.UltimaInstalacaoUtc = ConvertTo-IsoEquipamento $ult; $m.DiasSemInstalar = $(if ($null -ne $diasInst) { [Math]::Round($diasInst, 1) } else { $null })   # 1 casa só para exibição
    $m.UltimaBuscaUtc = ConvertTo-IsoEquipamento $Bruto.UltimaBuscaUtc; $m.DiasSemBuscar = $(if ($null -ne $diasBusca) { [Math]::Round($diasBusca, 1) } else { $null })
    $m.FalhasRecentes = $falhas.Count; $m.FalhasTitulos = @($tits); $m.ReinicioExigido = $Bruto.ReinicioExigido; $m.AppsStore = $store.Count
    if ($store.Count) { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Info' ('{0} registro(s) de aplicativos da Microsoft Store no histórico: ficam fora da última instalação e das falhas' -f $store.Count))) }
    $passoInst = 'Win+I, Windows Update, Verificar atualizações; se falhar, veja as falhas e o Histórico de atualizações.'
    if ($null -eq $diasInst) {
        # só definições do antivírus no histórico lido: o registro MAIS ANTIGO dá o limite ("há pelo menos N dias")
        $velho = @(@($hist | ForEach-Object { ConvertTo-DataUtcEquipamento $_.DataUtc }) | Where-Object { $null -ne $_ } | Sort-Object) | Select-Object -First 1
        $diasVelho = if ($temDef -and $null -ne $velho) { Get-DiasDesdeEquipamento $velho $AgoraUtc } else { $null }
        if ($null -ne $diasVelho -and $diasVelho -gt 45) { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Atencao' ('nenhuma atualização do Windows instalada há pelo menos {0} dias: o histórico lido (desde {1}) só tem definições do antivírus' -f [Math]::Floor($diasVelho), (Format-DataEquipamento $velho)) $passoInst)) }
        elseif ($temDef) { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'SemDado' 'data da última atualização do Windows não encontrada: o histórico lido só tem definições do antivírus')) }
        else { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'SemDado' 'data da última atualização instalada não informada pelo Windows')) }
    }
    elseif ($diasInst -gt 45) { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Atencao' ('nenhuma atualização instalada há {0} dias (desde {1})' -f [Math]::Floor($diasInst), (Format-DataEquipamento $ult)) $passoInst)) }
    else { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Conforme' ('última atualização instalada {0} ({1})' -f (Format-IdadeTexto -Segundos ([Math]::Round($diasInst * 86400))), (Format-DataEquipamento $ult)))) }
    if ($falhas.Count) {
        $lista = (@($tits) | Select-Object -First 3) -join '; '
        [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Atencao' ('{0} falha(s) de instalação nos últimos 30 dias: {1}{2}' -f $falhas.Count, $lista, $(if ($tits.Count -gt 3) { ' e mais {0}' -f ($tits.Count - 3) } else { '' })) 'Win+I, Windows Update, Histórico de atualizações: o código 0x… indica a causa.'))
    }
    if ($null -ne $diasBusca -and $diasBusca -gt 7) { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Info' ('a última busca por atualizações foi há {0} dias ({1})' -f [Math]::Floor($diasBusca), (Format-DataEquipamento $Bruto.UltimaBuscaUtc)))) }
    if ($Bruto.ReinicioExigido -eq $true) { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Pendente' 'o Windows Update aguarda um reinício para concluir a instalação' 'Reinicie o computador.')) }
    if ($Bruto.ErroPendentes) { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'SemDado' ('atualizações disponíveis não verificadas — {0}' -f $Bruto.ErroPendentes))) }
    elseif ($null -ne $Bruto.Pendentes -or $errosWu.Count -eq 0) {
        $pend = @(@($Bruto.Pendentes) | Where-Object { $_ })
        $m.Pendentes = $pend.Count; $m.PendentesBaixadas = @($pend | Where-Object { $_.Baixada -eq $true }).Count; $m.PendentesCriticas = @($pend | Where-Object { "$($_.Severidade)" -in @('Critical', 'Important') }).Count
        $quando = if ($null -ne $diasBusca) { ', em ' + (Format-DataEquipamento $Bruto.UltimaBuscaUtc) } else { ' (o Windows não informou a data dela)' }   # revisão 7.3.7: com a data da busca
        if ($pend.Count) { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Pendente' ('{0} atualização(ões) disponível(is) e não instalada(s) na última busca do Windows{3} ({1} já baixada(s); {2} crítica(s) ou importante(s))' -f $pend.Count, $m.PendentesBaixadas, $m.PendentesCriticas, $quando) 'Win+I, Windows Update, Baixar e instalar (ou aguarde a janela de instalação da empresa).')) }
        else { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'Conforme' ('nenhuma atualização pendente na última busca do Windows{0}' -f $quando))) }
    }
    if ($errosWu.Count) { [void]$a.Add((New-AchadoEquipamento 'WindowsUpdate' 'SemDado' ('leitura parcial do Windows Update: {0}' -f ($errosWu -join ' | ')))) }
    $m.Achados = @($a)
    return [pscustomobject]$m
}

function Get-OrigemPoliticaWU {
    <#
      PURA (8.0.0, extraída de ConvertTo-WindowsUpdateEquipamento): de onde vêm as atualizações, pela política lida do
      Registro. Fonte: WSUS (WUServer com UseWUServer=1), MDM (configurações do Intune em -Mdm), NaoVerificada
      (-Politica $null: o Registro não foi lido; nunca "padrão"), Agendamento (B5: a política SÓ agenda — AUOptions,
      NoAutoRebootWithLoggedOnUsers, ScheduledInstallDay e ScheduledInstallTime — e as atualizações continuam vindo da
      Microsoft), PoliticaGrupo (outra chave de política) ou Padrao. TextoAgenda = o achado Info do agendamento, com o
      modo do AUOptions em português ($null quando a política não é só de agendamento).
    #>
    param($Politica = $null, [string[]]$Mdm = @())
    $pv = { param([string]$n) if ($Politica -and $Politica.PSObject.Properties[$n]) { return $Politica.$n }; return $null }
    $srv = & $pv 'WUServer'; $usa = ("$(& $pv 'UseWUServer')" -eq '1')
    $chavesAgenda = @('AUOptions', 'NoAutoRebootWithLoggedOnUsers', 'ScheduledInstallDay', 'ScheduledInstallTime')
    $nomes = @(if ($Politica) { @($Politica.PSObject.Properties) | ForEach-Object { $_.Name } })
    $soAgenda = ($nomes.Count -gt 0) -and -not @($nomes | Where-Object { $chavesAgenda -notcontains $_ }).Count
    $fonte = if ($srv -and $usa) { 'WSUS' } elseif (@(@($Mdm) | Where-Object { "$_".Trim() }).Count) { 'MDM' } elseif ($null -eq $Politica) { 'NaoVerificada' } elseif ($soAgenda) { 'Agendamento' } elseif ($nomes.Count) { 'PoliticaGrupo' } else { 'Padrao' }
    $texto = $null
    if ($soAgenda) {
        $au = "$(& $pv 'AUOptions')"
        $modo = switch ($au) { '2' { 'avisar antes de baixar' } '3' { 'baixar e avisar para instalar' } '4' { 'baixar e instalar no horário agendado' } '5' { 'o administrador local escolhe' } '7' { 'baixar, avisar para instalar e reiniciar' } default { if ($au) { 'AUOptions=' + $au } else { 'sem AUOptions' } } }
        $texto = 'a política só define o agendamento ({0}{1}); as atualizações vêm da Microsoft' -f $modo, $(if ("$(& $pv 'NoAutoRebootWithLoggedOnUsers')" -eq '1') { '; sem reinício automático com usuário conectado' } else { '' })
    }
    return [pscustomobject]@{ Fonte = $fonte; Servidor = $srv; UsaServidor = $usa; SoAgenda = $soAgenda; TextoAgenda = $texto }
}

function Test-RegistroStoreWU {
    <#
      PURA (8.0.0, B1): $true quando o registro do histórico do Windows Update é de um APLICATIVO da Microsoft Store —
      pelo serviço da Store (ServicoId 855e8a7c-ecb4-4ca3-b045-1dfa50104289), pelo cliente que pediu (contém "Store") ou
      pelo título no formato do pacote ("9WZDNCRFJ3PT-Microsoft.App"). ConvertTo-WindowsUpdateEquipamento deixa esses
      registros fora da última instalação e das falhas e os conta à parte (AppsStore).
    #>
    param($Registro)
    return (("$($Registro.ServicoId)" -ieq '855e8a7c-ecb4-4ca3-b045-1dfa50104289') -or ("$($Registro.Cliente)" -match '(?i)store') -or
            ("$($Registro.Titulo)" -cmatch '^[0-9A-Z]{12}-[A-Za-z][A-Za-z0-9]*\.[A-Za-z0-9.]+$'))
}

# --- 8.0.0: função nova (o texto da origem, antes repetido em dois switch da 27c) ---
function Get-TextoFonteWindowsUpdate {
    <#
      PURA (8.0.0): o texto da origem das atualizações (campo Fonte de ConvertTo-WindowsUpdateEquipamento) para a
      tela e para o relatório — antes repetido em dois switch. 'Agendamento' (B5): a política só agenda; as
      atualizações continuam vindo da Microsoft.
    #>
    param([string]$Fonte)
    switch ($Fonte) {
        'WSUS' { return 'WSUS' }
        'MDM' { return 'Intune (MDM)' }
        'PoliticaGrupo' { return 'política de grupo' }
        'Agendamento' { return 'Microsoft, com agendamento por política' }
        'NaoVerificada' { return 'política não verificada' }
        default { return 'padrão da Microsoft' }
    }
}
