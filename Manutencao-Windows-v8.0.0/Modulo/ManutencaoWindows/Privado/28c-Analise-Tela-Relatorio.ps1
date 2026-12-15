# Manutenção Windows Unificada — módulo ManutencaoWindows
# 28c-Analise-Tela-Relatorio
# 8.0.0 — novo: a opção 17 (Análise de problemas) — a coleta (EFEITO: só leitura, estado e log), o bloco da tela
# (PURA), a seção do snapshot e do JSON (PURA), a do HTML (cartões por área) e, no fim, o modelo a partir das
# leituras (Get-ModeloAnalise, PURA; as decisões de cada área ficam na 28b).
# Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

# =============================================================================
#  SEÇÃO 28c — ANÁLISE DE PROBLEMAS: OPÇÃO 17, RELATÓRIO E HTML (8.0.0)
#  A coleta roda na opção 17 (Start-AnaliseProblemas) e guarda o modelo em $Script:Estado.Analise; a tela
#  (Show-AnaliseProblemas) e o relatório só LEEM esse modelo. Nada aqui altera o Windows, registra módulo ou muda o
#  status final e o código de saída: o log recebe só linhas INFO, com texto genérico para dispositivos (o nome de
#  um fone Bluetooth pode ter o nome da pessoa).
# =============================================================================

function Start-AnaliseProblemas {
    <#
      EFEITO (somente leitura, estado e log; 8.0.0): opção 17 — roda as leituras com prazo (Invoke-LeiturasAnalise:
      eventos, desempenho, proteção, energia e periféricos), monta o modelo (Get-ModeloAnalise) e o guarda em
      $Script:Estado.Analise. A privacidade de câmera e microfone é lida na conta da SESSÃO (Get-SidContaSessao; o SID
      não é guardado). O log recebe o teto das consultas, o resumo e os achados que pedem ação (Falha, Atencao,
      Pendente) com texto GENÉRICO (Get-TextoLogAchadoAnalise), SEMPRE em INFO. Não registra módulo. Devolve o modelo.
    #>
    $t0 = Get-SegundosMonotonicos
    $par = [bool](Test-ColetaParalelaAtiva); $pz = @($Script:FontesAnalise | ForEach-Object { [int]$_.Prazo })
    $teto = if ($par) { [int]($pz | Measure-Object -Maximum).Maximum } else { [int]($pz | Measure-Object -Sum).Sum }
    Write-Log ('Análise de problemas: leitura iniciada (somente leitura; consultas com prazo: até {0} s {1}).' -f $teto, (Get-TextoModoEquipamento $(if ($par) { 'Paralelo' } else { 'Sequencial' }))) 'INFO'
    $sid = ''
    try { $sid = Get-SidContaSessao -Identidade $Script:Estado.Identidade }
    catch { Write-Log ('Análise de problemas: a conta da sessão não foi identificada ({0}); a privacidade é lida na conta de execução.' -f $_.Exception.Message) 'INFO' -SemConsole }
    $letra = 'C'
    if ("$env:SystemDrive" -match '^([A-Za-z]):') { $letra = $Matches[1].ToUpperInvariant() }
    $leit = $null
    try { $leit = Invoke-LeiturasAnalise -SidUsuario $sid -LetraSistema $letra }
    catch { Write-Log ('Análise de problemas: as leituras com prazo falharam ({0}).' -f $_.Exception.Message) 'INFO' -SemConsole }
    $m = Get-ModeloAnalise -Leituras $leit -AgoraUtc (Get-RelogioParedeUtc) -Segundos ([Math]::Round((Get-SegundosMonotonicos) - $t0, 1))
    $Script:Estado.Analise = $m
    foreach ($x in @($m.Resumo.Prioritarios)) { Write-Log ('Análise {0} {1}: {2}' -f $Script:PainelMarcadores["$($x.Nivel)"], (Get-TextoAreaAnalise "$($x.Area)"), (Get-TextoLogAchadoAnalise $x)) 'INFO' -SemConsole }
    Write-Log ('Análise de problemas: {0} ({1} s; leituras {2}).' -f $m.Resumo.Texto, $m.Segundos, (Get-TextoModoEquipamento $m.Modo)) 'INFO'
    return $m
}

function Get-TextoAreaAnalise {
    <# PURA (8.0.0): nome de uma área da opção 17 para a tela, o log e o relatório. #>
    param([string]$Area)
    switch ($Area) {
        'Estabilidade'  { return 'Estabilidade do sistema' }
        'Aplicativos'   { return 'Aplicativos' }
        'Inicializacao' { return 'Inicialização' }
        'Desempenho'    { return 'Desempenho' }
        'Protecao'      { return 'Proteção' }
        'Energia'       { return 'Energia e disco' }
        'Perifericos'   { return 'Áudio, câmera e microfone' }
        default         { return $Area }
    }
}

function Get-TextoLogAchadoAnalise {
    <#
      PURA (8.0.0): texto de um achado para o LOG — o da tela, exceto o de dispositivo com erro, que vira genérico
      ("dispositivo de som ou câmera com erro (código N)"): o nome do dispositivo pode ter o nome da pessoa (fone
      Bluetooth). A tela e o relatório local mostram o nome; a telemetria o mascara.
    #>
    param($Achado)
    if (-not $Achado) { return '' }
    if ("$($Achado.Area)" -eq 'Perifericos') {
        $m = [regex]::Matches("$($Achado.Evidencia)", 'código (\d+)')
        if ($m.Count) { return ('dispositivo de som ou câmera com erro (código {0})' -f $m[0].Groups[1].Value) }
    }
    return "$($Achado.Texto)"
}

function Get-AreasAnalise {
    <# PURA (8.0.0): as áreas do modelo da opção 17, na ordem da tela e do relatório — [{Area, Achados}]. #>
    param($Modelo)
    if (-not $Modelo) { return @() }
    return @(foreach ($n in @('Estabilidade', 'Aplicativos', 'Inicializacao', 'Desempenho', 'Protecao', 'Energia', 'Perifericos')) {
        $p = $Modelo.$n
        [pscustomobject]@{ Area = $n; Achados = @(if ($p) { @($p.Achados) | Where-Object { $_ } }) }
    })
}

function Add-LinhasAnalise {
    <#
      PURA (8.0.0): bloco da opção 17 — "--- ANÁLISE DE PROBLEMAS ---" com o resumo à direita, a linha da saúde
      (Get-IndiceSaude, quando há índice) e, por área, o resumo da área à direita e os achados com o marcador do nível,
      a EVIDÊNCIA (o que foi lido, em cinza) e o próximo passo ("-> ...", em TEXTO: nada é aberto nem corrigido). A
      fonte de eventos que não pôde ser lida vira UMA linha [SEM DADO] na estabilidade (aplicativos e inicialização
      ficam sem linha). Sem modelo: "[--] não executada nesta sessão".
    #>
    param([System.Collections.ArrayList]$Destino, $Modelo = $null, $Saude = $null, [int]$Largura = 80)
    $sp = New-SegmentoTela ' ' 'Padrao'; $mk = $Script:PainelMarcadores; $cz = 'DarkGray'
    $rd = [Math]::Max(2, [Math]::Min(12, $Largura - 15))   # recuo das linhas de detalhe, como na opção 7
    $marca = { param([string]$Niv, [string]$Texto)
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ("$($mk[$Niv])".PadRight([Math]::Max(8, $rd - 2))) (Get-CorNivel $Niv)), $sp) -Texto $Texto -Cor 'Padrao' -Largura $Largura -Recuo $rd }
    $det = { param([string]$Texto, [string]$Cor = 'Padrao') Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela (' ' * $rd) 'Padrao') -Texto $Texto -Cor $Cor -Largura $Largura -Recuo $rd }
    if (-not $Modelo) {
        Add-LinhaTituloSecao -Destino $Destino -Titulo 'Análise de problemas' -Largura $Largura
        & $marca 'NaoConsultado' 'análise de problemas não executada nesta sessão (a opção 17 executa; somente leitura)'
        return
    }
    $r = $Modelo.Resumo
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Análise de problemas' -Direita ("$($r.Texto)") -CorDireita (Get-CorNivel "$($r.Nivel)") -Largura $Largura
    if ($Saude -and $null -ne $Saude.Indice) {
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela 'Saúde do equipamento: ' 'Padrao'), (New-SegmentoTela ('{0}/100 · {1}' -f $Saude.Indice, $Saude.Rotulo) (Get-CorNivel "$($Saude.Nivel)")), (New-SegmentoTela ' · ' 'Padrao')) `
            -Texto "$($Saude.Cobertura)" -Cor $cz -Largura $Largura -Recuo 2
    } elseif ($Saude -and @($Saude.Opcoes).Count) {
        # a opção rodou sem ler fonte nenhuma: sem número (8.0.0)
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela 'Saúde do equipamento: ' 'Padrao'), (New-SegmentoTela 'não avaliada' (Get-CorNivel 'SemDado')), (New-SegmentoTela ' · ' 'Padrao')) `
            -Texto "$($Saude.Cobertura)" -Cor $cz -Largura $Largura -Recuo 2
    }
    foreach ($a in @(Get-AreasAnalise -Modelo $Modelo)) {
        $ra = Get-ResumoEquipamento -Achados $a.Achados
        Add-LinhaTituloSecao -Destino $Destino -Titulo (Get-TextoAreaAnalise $a.Area) -Direita $(if (@($a.Achados).Count) { "$($ra.Texto)" } else { '' }) -CorDireita (Get-CorNivel "$($ra.Nivel)") -Largura $Largura
        if (-not @($a.Achados).Count) { & $det 'sem leitura própria: depende dos eventos do sistema (veja Estabilidade do sistema)' $cz; continue }
        foreach ($x in $a.Achados) {
            & $marca "$($x.Nivel)" "$($x.Texto)"
            if ($x.Evidencia) { & $det "$($x.Evidencia)" $cz }
            if ($x.ProximoPasso) { & $det ('-> {0}' -f $x.ProximoPasso) }
        }
    }
    $dias = if ($Modelo.Estabilidade -and $Modelo.Estabilidade.Dias) { $Modelo.Estabilidade.Dias } else { 30 }
    Add-LinhaTela -Destino $Destino -Segmentos @()
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Cor $cz -Largura $Largura -Recuo 1 `
        -Texto ('Somente leitura: nada foi alterado. Eventos de {0} dias (aplicativos: 7); leituras {1} ({2} s). O que não pôde ser lido aparece como [SEM DADO] ("não verificado"), nunca como "sem problemas". O relatório da sessão leva esta seção.' -f $dias, (Get-TextoModoEquipamento $Modelo.Modo), $Modelo.Segundos)
}

function Show-AnaliseProblemas {
    <#
      TELA (8.0.0): mostra o bloco da opção 17 (Add-LinhasAnalise) com o modelo que Start-AnaliseProblemas acabou de
      coletar e a saúde da sessão (Get-ModeloSaudeAtual); aqui o modelo só é LIDO do estado. Silencioso: nada.
    #>
    if ($Silencioso) { return }
    $dim = Get-DimensoesConsole
    $l = New-Object System.Collections.ArrayList
    Add-LinhasAnalise -Destino $l -Modelo $Script:Estado.Analise -Saude (Get-ModeloSaudeAtual) -Largura $dim.Largura
    Write-LinhasTela -Linhas $l
}

function ConvertTo-AnaliseRelatorio {
    <#
      PURA (8.0.0): a seção Analise do snapshot (esquema 7) e do JSON, a partir do modelo — contagens, medidas e
      achados (com a evidência). De aplicativo e processo, só o nome do executável. O nome do dispositivo com erro
      vai no campo Perifericos.ComErro[].Dispositivo, que a telemetria mascara (um fone Bluetooth pode levar o nome
      da pessoa); por ser campo de identidade, o mesmo nome também sai mascarado do texto dos achados.
      Sem modelo: $null. Aplicativos, inicialização e desempenho ficam em ConvertTo-MedidasRelatorioAnalise.
    #>
    param($Modelo)
    if (-not $Modelo) { return $null }
    $sel = { param($O, [string[]]$Campos) Select-CamposRelatorio -Objeto $O -Campos $Campos }
    $lst ={ param($L, [string[]]$Campos) return @(@($L) | Where-Object { $_ } | ForEach-Object { & $sel $_ $Campos }) }
    $es = $Modelo.Estabilidade; $pr = $Modelo.Protecao; $en = $Modelo.Energia; $pe = $Modelo.Perifericos
    $med = ConvertTo-MedidasRelatorioAnalise -Modelo $Modelo
    $ach = @(foreach ($a in @(Get-AreasAnalise -Modelo $Modelo)) { foreach ($x in $a.Achados) { & $sel $x @('Area', 'Nivel', 'Texto', 'Evidencia', 'ProximoPasso') } })
    return [pscustomobject][ordered]@{
        Versao = $Modelo.Versao; ColetadoEmUtc = $Modelo.ColetadoEmUtc; Modo = $Modelo.Modo; Segundos = $Modelo.Segundos
        Resumo = (& $sel $Modelo.Resumo @('Nivel', 'Texto', 'Contagens')); Fontes = $Modelo.Fontes
        Estabilidade = (& $sel $es @('Lida', 'Dias', 'Inesperados', 'ComTelaAzul', 'ReiniciosPedidos', 'WheaErros', 'WheaCorrigidos', 'EventosDisco', 'Limitacoes'))
        TelasAzuis = $(if ($es) { & $lst $es.TelasAzuis @('DataUtc', 'Codigo', 'Nome') } else { @() })
        Aplicativos = $med.Aplicativos; Inicializacao = $med.Inicializacao; Desempenho = $med.Desempenho
        Protecao = [pscustomobject][ordered]@{ Lida = [bool]($pr -and $pr.Lida); Antivirus = $(if ($pr) { & $lst $pr.Antivirus @('Nome', 'Ativo', 'Atualizado') } else { @() })
            Defender = $(if ($pr) { & $sel $pr.Defender @('Disponivel', 'Lido', 'Antivirus', 'TempoReal', 'Modo', 'IdadeAssinaturaDias') } else { $null })
            FirewallDesligado = $(if ($pr) { @($pr.FirewallDesligado) } else { @() }); Uac = $(if ($pr) { & $sel $pr.Uac @('EnableLUA', 'ConsentPromptBehaviorAdmin', 'PromptOnSecureDesktop') } else { $null }) }
        Energia = (& $sel $en @('Lida', 'Plano', 'Bateria', 'DiscoSistema'))
        Perifericos = [pscustomobject][ordered]@{ Lidos = [bool]($pe -and $pe.Lidos); Audio = $(if ($pe) { $pe.Audio } else { $null }); Cameras = $(if ($pe) { $pe.Cameras } else { $null })
            ComErro = $(if ($pe) { @(@($pe.ComErro) | Where-Object { $_ } | ForEach-Object { [pscustomobject][ordered]@{ Dispositivo = $_.Nome; Classe = $_.Classe; Codigo = $_.Codigo } }) } else { @() })
            EmUso = $(if ($pe) { $pe.EmUso } else { $null }) }
        Achados = $ach
    }
}

function ConvertTo-MedidasRelatorioAnalise {
    <#
      PURA (8.0.0, extraída de ConvertTo-AnaliseRelatorio): as partes Aplicativos, Inicializacao e Desempenho da seção
      Analise do snapshot — {Aplicativos, Inicializacao, Desempenho}, com os mesmos campos e os mesmos valores padrão
      (área sem modelo: não lida, listas vazias, 0 medições).
    #>
    param($Modelo)
    $sel = { param($O, [string[]]$Campos) Select-CamposRelatorio -Objeto $O -Campos $Campos }
    $lst ={ param($L, [string[]]$Campos) return @(@($L) | Where-Object { $_ } | ForEach-Object { & $sel $_ $Campos }) }
    $ap = $Modelo.Aplicativos; $bo = $Modelo.Inicializacao; $de = $Modelo.Desempenho
    return [pscustomobject]@{
        Aplicativos = [pscustomobject][ordered]@{ Lidos = [bool]($ap -and $ap.Lidos); Dias = $(if ($ap) { $ap.Dias } else { $null })
            Itens = $(if ($ap) { & $lst $ap.Itens @('App', 'Falhas', 'SemResposta', 'Total', 'Ultimo') } else { @() }) }
        Inicializacao = [pscustomobject][ordered]@{ Lida = [bool]($bo -and $bo.Lida); MedianaSeg = $(if ($bo) { $bo.MedianaSeg } else { $null }); UltimaSeg = $(if ($bo) { $bo.UltimaSeg } else { $null })
            Medicoes = $(if ($bo) { $bo.Medicoes } else { 0 }); Atrasos = $(if ($bo) { & $lst $bo.Atrasos @('Item', 'Tipo', 'Segundos') } else { @() }) }
        Desempenho = [pscustomobject][ordered]@{ Lido = [bool]($de -and $de.Lido); CpuPct = $(if ($de) { $de.CpuPct } else { $null }); MemoriaPct = $(if ($de) { $de.MemoriaPct } else { $null })
            MemoriaTotalBytes = $(if ($de) { $de.MemoriaTotalBytes } else { $null }); DiscoPct = $(if ($de) { $de.DiscoPct } else { $null }); FilaDisco = $(if ($de) { $de.FilaDisco } else { $null })
            TopCpu = $(if ($de) { & $lst $de.TopCpu @('Nome', 'Pct') } else { @() }); TopMemoria = $(if ($de) { & $lst $de.TopMemoria @('Nome', 'Bytes') } else { @() }) }
    }
}

function ConvertTo-SecaoHtmlAnalise {
    <#
      PURA (8.0.0): seção HTML "Análise de problemas" a partir da seção do snapshot (ConvertTo-AnaliseRelatorio): o
      resumo e um CARTÃO por área (o resumo da área no selo, cada achado com o nível, a evidência e o próximo passo).
      TUDO escapado (ConvertTo-TextoHtml); "não verificado" nunca vira "sem problemas". Fica fora da lista de pureza,
      como as outras seções HTML. Sem seção: texto vazio.
    #>
    param($Analise)
    if (-not $Analise) { return '' }
    $e = { param($v) ConvertTo-TextoHtml $v }
    $cls = { param([string]$n) switch ($n) { 'Falha' { return 'bad' } 'Conforme' { return 'ok' } 'Info' { return 'info' } default { return 'warn' } } }
    $rot = { param([string]$n) switch ($n) { 'Falha' { return 'Falha' } 'Atencao' { return 'Aviso' } 'Pendente' { return 'Pendente' } 'SemDado' { return 'Não verificado' } 'Conforme' { return 'OK' } default { return 'Informação' } } }
    $h = New-Object System.Collections.ArrayList
    $w = { param([string]$t) [void]$h.Add($t) }
    $q = $Analise
    $dias = if ($q.Estabilidade -and $q.Estabilidade.Dias) { $q.Estabilidade.Dias } else { 30 }
    & $w '<h2 id="analise">Análise de problemas</h2>'
    & $w ('<p class="meta">Diagnóstico SOMENTE DE LEITURA da opção 17, coletado em {0} UTC (eventos de {1} dias, aplicativos de 7; leituras {2}, {3} s): nada foi alterado. O que não pôde ser lido aparece como "não verificado", nunca como "sem problemas".</p>' -f (& $e $q.ColetadoEmUtc), (& $e $dias), (& $e (Get-TextoModoEquipamento $q.Modo)), (& $e $q.Segundos))
    & $w ('<p><strong class="{0}">{1}</strong></p>' -f (& $cls "$($q.Resumo.Nivel)"), (& $e $q.Resumo.Texto))
    $todos = @(@($q.Achados) | Where-Object { $_ })
    & $w '<div class="cartoes-area">'
    foreach ($area in @('Estabilidade', 'Aplicativos', 'Inicializacao', 'Desempenho', 'Protecao', 'Energia', 'Perifericos')) {
        $lista = @($todos | Where-Object { "$($_.Area)" -eq $area })
        $ra = Get-ResumoEquipamento -Achados $lista
        & $w ('<section class="cartao-area {0}"><h3>{1} <span class="selo {0}">{2}</span></h3>' -f (& $cls "$($ra.Nivel)"), (& $e (Get-TextoAreaAnalise $area)), (& $e $(if ($lista.Count) { $ra.Texto } else { 'ver Estabilidade' })))
        if (-not $lista.Count) { & $w '<p class="meta">Sem leitura própria: depende dos eventos do sistema.</p></section>'; continue }
        & $w '<ul class="achados">'
        foreach ($x in $lista) {
            & $w ('<li><span class="selo {0}">{1}</span> {2}{3}{4}</li>' -f (& $cls "$($x.Nivel)"), (& $e (& $rot "$($x.Nivel)")), (& $e $x.Texto),
                $(if ($x.Evidencia) { '<span class="evidencia">{0}</span>' -f (& $e $x.Evidencia) } else { '' }),
                $(if ($x.ProximoPasso) { '<span class="passo">O que fazer: {0}</span>' -f (& $e $x.ProximoPasso) } else { '' }))
        }
        & $w '</ul></section>'
    }
    & $w '</div>'
    $ap = @(if ($q.Aplicativos) { @($q.Aplicativos.Itens) | Where-Object { $_ } })
    if ($ap.Count) {
        & $w '<h3>Aplicativos que pararam</h3><div class="rolagem"><table><thead><tr><th scope="col">Aplicativo</th><th scope="col" class="num">Falhas</th><th scope="col" class="num">Sem resposta</th><th scope="col" class="num">Total</th><th scope="col">Último</th></tr></thead><tbody>'
        foreach ($x in $ap) { & $w ('<tr><td>{0}</td><td class="num">{1}</td><td class="num">{2}</td><td class="num">{3}</td><td>{4}</td></tr>' -f (& $e $x.App), (& $e $x.Falhas), (& $e $x.SemResposta), (& $e $x.Total), (& $e $x.Ultimo)) }
        & $w '</tbody></table></div>'
    }
    $ta = @(@($q.TelasAzuis) | Where-Object { $_ })
    if ($ta.Count) {
        & $w '<h3>Telas azuis</h3><div class="rolagem"><table><thead><tr><th scope="col">Quando (UTC)</th><th scope="col">Código</th><th scope="col">Nome</th></tr></thead><tbody>'
        foreach ($x in $ta) { & $w ('<tr><td>{0}</td><td>{1}</td><td>{2}</td></tr>' -f (& $e $x.DataUtc), (& $e $x.Codigo), (& $e $x.Nome)) }
        & $w '</tbody></table></div>'
    }
    return ($h -join '')
}

# --- 8.0.0: vindas de 28b-Analise-Decisoes.ps1 (divisão por tamanho; mesmo texto) ---
function Get-ModeloAnalise {
    <#
      PURA (8.0.0): o modelo da opção 17 (tela e relatório) a partir das leituras de Invoke-LeiturasAnalise e de "agora"
      (-AgoraUtc). Cada fonte tem o seu estado (Consultada, TempoEsgotado, SemPrivilegio, Falhou); a que não foi lida
      aparece como "não verificado", nunca como "sem problemas". Resumo como o da opção 7 (Get-ResumoEquipamento).
    #>
    param($Leituras = $null, [datetime]$AgoraUtc, [double]$Segundos = 0)
    $res = if ($Leituras -and $Leituras.Resultados) { $Leituras.Resultados } else { [ordered]@{} }
    $fonte = { param([string]$n) if ($res.Contains($n)) { return $res[$n] }; return $null }
    $est = [ordered]@{}; foreach ($n in @($Script:FontesAnalise | ForEach-Object { $_.Nome })) { $est[$n] = ConvertTo-EstadoFonteEquipamento (& $fonte $n) }
    $bruto = { param([string]$n) $r = & $fonte $n; if ($r) { return $r.Saida }; return $null }
    $estab = ConvertTo-EstabilidadeAnalise -Bruto (& $bruto 'Eventos') -Estado $est['Eventos']
    $apps = ConvertTo-AplicativosAnalise -Bruto (& $bruto 'Eventos') -Estado $est['Eventos']
    $boot = ConvertTo-InicializacaoAnalise -Bruto (& $bruto 'Eventos') -Estado $est['Eventos']
    $desemp = ConvertTo-DesempenhoAnalise -Bruto (& $bruto 'Desempenho') -Estado $est['Desempenho']
    $prot = ConvertTo-ProtecaoAnalise -Bruto (& $bruto 'Protecao') -Estado $est['Protecao']
    $ener = ConvertTo-EnergiaAnalise -Bruto (& $bruto 'Energia') -Estado $est['Energia']
    $peri = ConvertTo-PerifericosAnalise -Bruto (& $bruto 'Perifericos') -Estado $est['Perifericos']
    $todos = @($estab.Achados) + @($apps.Achados) + @($boot.Achados) + @($desemp.Achados) + @($prot.Achados) + @($ener.Achados) + @($peri.Achados)
    return [pscustomobject]@{
        Versao = 1; ColetadoEmUtc = $AgoraUtc.ToUniversalTime().ToString('o', [Globalization.CultureInfo]::InvariantCulture); Modo = $(if ($Leituras) { "$($Leituras.Modo)" } else { $null }); Segundos = $Segundos
        Fontes = [pscustomobject]$est; Estabilidade = $estab; Aplicativos = $apps; Inicializacao = $boot; Desempenho = $desemp; Protecao = $prot; Energia = $ener; Perifericos = $peri
        Resumo = (Get-ResumoEquipamento -Achados $todos)
    }
}
