# Manutenção Windows Unificada — módulo ManutencaoWindows
# 20c-Relatorio-Painel
# 8.0.0 — novo: o PAINEL do topo do relatório HTML — o anel do índice de saúde, a cobertura, um cartão por diagnóstico
# (opções 7, 17 e 18) e os dados do atendimento (opção 19) —, os atalhos e as seções dos diagnósticos só de leitura.
# Ideia do painel do StationCare Enterprise, sem código copiado. Carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições.

# =============================================================================
#  SEÇÃO 20c — PAINEL DO RELATÓRIO HTML (8.0.0)
#  Só LÊ o snapshot fechado (nenhuma consulta ao sistema). O anel é SVG embutido no documento (nenhum recurso externo;
#  a Content-Security-Policy do relatório continua igual) e o número e o rótulo também aparecem em TEXTO: nada depende
#  só da cor. "Não avaliado" nunca vira "bom".
# =============================================================================

$Script:CircunferenciaAnelSaude = 314.16   # 2 × pi × 50 (raio do anel, em unidades do viewBox 120 × 120)

function Get-ClasseNivelHtml {
    <# PURA (8.0.0): a classe CSS do relatório para um nível (Falha = bad; Conforme = ok; Atencao, Pendente e SemDado = warn; o resto = info). #>
    param([string]$Nivel)
    switch ($Nivel) { 'Falha' { return 'bad' } 'Conforme' { return 'ok' } { $_ -in @('Atencao', 'Pendente', 'SemDado') } { return 'warn' } default { return 'info' } }
}

function Get-SvgAnelSaude {
    <#
      PURA (8.0.0): o anel do índice de saúde em SVG embutido. -Indice $null = anel vazio com "—" (não avaliado). O
      rótulo acessível (aria-label) diz o número e a faixa; o traço usa a cor do texto do contêiner (classe do nível).
    #>
    param($Indice = $null, [string]$Rotulo = '')
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $c = $Script:CircunferenciaAnelSaude
    $txt = if ($null -eq $Indice) { '—' } else { "$([int]$Indice)" }
    $aria = if ($null -eq $Indice) { 'Saúde do equipamento: não avaliada' } else { 'Saúde do equipamento: {0} de 100, {1}' -f [int]$Indice, $Rotulo }
    $valor = ''
    if ($null -ne $Indice) {
        $len = [Math]::Round($c * [Math]::Max(0, [Math]::Min(100, [int]$Indice)) / 100, 2)
        $valor = '<circle class="valor" cx="60" cy="60" r="50" stroke-dasharray="{0} {1}" transform="rotate(-90 60 60)"/>' -f $len.ToString($inv), $c.ToString($inv)
    }
    return ('<svg class="anel" viewBox="0 0 120 120" role="img" aria-label="{0}"><circle class="fundo" cx="60" cy="60" r="50"/>{1}<text class="num" x="60" y="66">{2}</text><text class="de" x="60" y="84">de 100</text></svg>' -f (ConvertTo-TextoHtml $aria), $valor, (ConvertTo-TextoHtml $txt))
}

function ConvertTo-SecaoHtmlPainel {
    <#
      HTML (8.0.0): o painel do topo do relatório a partir do SNAPSHOT — o anel e o texto do índice de saúde (Saude),
      a cobertura e as contagens por nível, um cartão por diagnóstico (Equipamento = opção 7, Analise = 17,
      Programas = 18; o que não rodou diz qual opção rodar) e o cartão do atendimento (opção 19). Tudo escapado
      (ConvertTo-TextoHtml). Fora da lista de pureza, como as outras seções HTML.
    #>
    param([Parameter(Mandatory = $true)]$Snapshot)
    $e = { param($v) ConvertTo-TextoHtml $v }
    $prop = { param([string]$k) if ($Snapshot.PSObject.Properties[$k]) { return $Snapshot.$k } else { return $null } }
    $sd = & $prop 'Saude'; $eq = & $prop 'Equipamento'; $an = & $prop 'Analise'; $pg = & $prop 'Programas'; $at = & $prop 'Atendimento'
    $h = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$h.Append($t) }
    & $w '<section id="painel" class="painel" aria-label="Saúde do equipamento e diagnósticos">'
    if ($sd -and $null -ne $sd.Indice) {
        $k = $sd.Contagens
        & $w ('<div class="saude {0}">{1}<div><h2>Saúde do equipamento</h2><p><strong>{2}/100 · {3}</strong></p><p class="meta">Cobertura {4}</p><p class="meta">{5} falha(s) · {6} aviso(s) · {7} pendente(s) · {8} não verificado(s)</p></div></div>' -f
            (Get-ClasseNivelHtml "$($sd.Nivel)"), (Get-SvgAnelSaude -Indice $sd.Indice -Rotulo "$($sd.Rotulo)"), (& $e $sd.Indice), (& $e $sd.Rotulo), (& $e $sd.Cobertura),
            (& $e $k.Falha), (& $e $k.Atencao), (& $e $k.Pendente), (& $e $k.SemDado))
    } elseif ($sd) {
        # as opções rodaram sem ler fonte nenhuma (8.0.0): sem número, com o motivo
        & $w ('<div class="saude warn">{0}<div><h2>Saúde do equipamento</h2><p><strong>Não avaliada</strong></p><p class="meta">{1}</p><p class="meta">Nenhuma fonte foi lida: confira os itens não verificados (tempo esgotado, sem privilégio). "Não avaliado" não é "sem problemas".</p></div></div>' -f (Get-SvgAnelSaude -Indice $null), (& $e $sd.Texto))
    } else {
        & $w ('<div class="saude info">{0}<div><h2>Saúde do equipamento</h2><p><strong>Não avaliada</strong></p><p class="meta">Rode as opções 7 e 17 (somente leitura) para calcular o índice. "Não avaliado" não é "sem problemas".</p></div></div>' -f (Get-SvgAnelSaude -Indice $null))
    }
    & $w '<div class="cartoes">'
    $cartao = { param([string]$Titulo, $Resumo, [string]$Ancora, [string]$Vazio, [string]$Extra = '')
        if ($Resumo) {
            & $w ('<div class="cartao {0}"><h3>{1}</h3><p><span class="selo {0}">{2}</span></p>{3}<p><a href="#{4}">Ver detalhes</a></p></div>' -f (Get-ClasseNivelHtml "$($Resumo.Nivel)"), (& $e $Titulo), (& $e $Resumo.Texto), $Extra, $Ancora)
        } else { & $w ('<div class="cartao info"><h3>{0}</h3><p class="meta">{1}</p></div>' -f (& $e $Titulo), (& $e $Vazio)) } }
    & $cartao 'Equipamento e Windows (opção 7)' $(if ($eq) { $eq.Resumo }) 'equipamento' 'Não consultado nesta sessão: a opção 7 lê disco, dispositivos, Windows Update e espaço.'
    & $cartao 'Análise de problemas (opção 17)' $(if ($an) { $an.Resumo }) 'analise' 'Não executada nesta sessão: a opção 17 lê telas azuis, travamentos, lentidão e proteção.'
    $exP = if ($pg) { '<p class="meta">{0} programa(s) · {1} item(ns) ativo(s) na inicialização · {2} pode(m) ser desativado(s)</p>' -f (& $e $pg.Programas.Total), (& $e $pg.Inicializacao.Ativos), (& $e $pg.Inicializacao.PodemDesativar) } else { '' }
    & $cartao 'Programas e inicialização (opção 18)' $(if ($pg) { $pg.Resumo }) 'programas' 'Não executada nesta sessão: a opção 18 lista os programas e o que inicia com o Windows.' $exP
    if ($at) {
        $campos = @(foreach ($c in @(@('Chamado', $at.Chamado), @('Técnico', $at.Tecnico), @('Observação', $at.Observacao))) {
            if ("$($c[1])") { '<p><strong>{0}:</strong> {1}</p>' -f (& $e $c[0]), (& $e $c[1]) } })
        & $w ('<div class="cartao info" id="atendimento"><h3>Atendimento (opção 19)</h3>{0}<p class="meta">Registrado em {1} UTC</p></div>' -f ($campos -join ''), (& $e $(if (ConvertTo-DataHistorico "$($at.RegistradoEmUtc)") { ConvertTo-DataHistorico "$($at.RegistradoEmUtc)" } else { "$($at.RegistradoEmUtc)" })))
    } else { & $w '<div class="cartao info"><h3>Atendimento (opção 19)</h3><p class="meta">Sem chamado registrado nesta sessão.</p></div>' }
    & $w '</div></section>'
    return $h.ToString()
}

function Get-AtalhosRelatorioHtml {
    <#
      PURA (8.0.0): os atalhos (nav) do relatório — os de sempre e, só quando a seção existe no snapshot, Equipamento,
      Análise e Programas (nenhum atalho para uma seção ausente). Devolve o HTML do <nav>.
    #>
    param([Parameter(Mandatory = $true)]$Snapshot)
    $tem = { param([string]$k) [bool]($Snapshot.PSObject.Properties[$k] -and $Snapshot.$k) }
    $a = New-Object System.Collections.ArrayList
    foreach ($x in @(@('resumo', 'Resumo'), @('painel', 'Saúde'), @('pendencias', 'Pendências'))) { [void]$a.Add($x) }
    if (& $tem 'Equipamento') { [void]$a.Add(@('equipamento', 'Equipamento')) }
    if (& $tem 'Analise') { [void]$a.Add(@('analise', 'Análise')) }
    if (& $tem 'Programas') { [void]$a.Add(@('programas', 'Programas')) }
    foreach ($x in @(@('resultados', 'Resultados'), @('historico', 'Histórico'), @('alvos', 'Alvos'), @('artefatos', 'Arquivos e evidências'))) { [void]$a.Add($x) }
    return ('<nav class="atalhos" aria-label="Seções do relatório">{0}</nav>' -f ((@($a | ForEach-Object { '<a href="#{0}">{1}</a>' -f $_[0], $_[1] })) -join ''))
}

function ConvertTo-SecoesHtmlDiagnostico {
    <#
      HTML (8.0.0, extraída de ConvertTo-RelatorioHtml): as seções dos diagnósticos SÓ DE LEITURA, na ordem e cada uma
      só quando existe no snapshot — Equipamento e Windows (opção 7, 7.3.7), Análise de problemas (opção 17) e
      Programas e inicialização (opção 18). Sem nenhuma: texto vazio. Fora da lista de pureza, como as outras seções HTML.
    #>
    param([Parameter(Mandatory = $true)]$Snapshot)
    $tem = { param([string]$k) [bool]($Snapshot.PSObject.Properties[$k] -and $Snapshot.$k) }
    $partes = @(
        if (& $tem 'Equipamento') { [string](ConvertTo-SecaoHtmlEquipamento -Equipamento $Snapshot.Equipamento) }
        if (& $tem 'Analise') { [string](ConvertTo-SecaoHtmlAnalise -Analise $Snapshot.Analise) }
        if (& $tem 'Programas') { [string](ConvertTo-SecaoHtmlProgramas -Programas $Snapshot.Programas) }
    )
    return ($partes -join '')
}
