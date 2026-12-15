# Manutenção Windows Unificada — módulo ManutencaoWindows
# 20d-Relatorio-Html
# 8.0.0 — parte nova da DIVISÃO de 20b-Relatorio-Renderizadores.ps1 (as partes do módulo ficam com até 600 linhas): o
# documento HTML do relatório, PURO. ConvertTo-RelatorioHtml veio da 20b (EstruturaPorVersao.Movidas) e foi dividida
# (AlteracoesPorVersao) em funções puras menores, uma por seção, com o MESMO documento para o mesmo snapshot —
# conferido contra o texto anterior à divisão por execução lado a lado sobre os snapshots das suítes (ferramenta da
# rodada Test-EquivalenciaPura); as funções novas estão em FuncoesNovasPorVersao. Carregado pelo
# ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

# =============================================================================
#  SEÇÃO 20d — RELATÓRIO HTML (puro; 7.8, dividido por seção na 8.0.0)
#    DOCUMENTO ... ConvertTo-RelatorioHtml: o <head> (CSP com o hash do script fixo, CSS), as seções NA ORDEM abaixo
#                  e o script fixo ($Script:ScriptRelatorioHtml)
#    TOPO ........ ConvertTo-SecaoHtmlCabecalho; atalhos e painel (Get-AtalhosRelatorioHtml e
#                  ConvertTo-SecaoHtmlPainel, 20c); ConvertTo-SecaoHtmlContexto; ConvertTo-SecaoHtmlPendencias
#    EXECUÇÃO .... ConvertTo-SecaoHtmlEfeitos, ConvertTo-SecaoHtmlResultados, ConvertTo-SecaoHtmlHistorico,
#                  ConvertTo-SecaoHtmlModulos
#    ALVOS ....... ConvertTo-SecaoHtmlPoliticas (cada alvo em ConvertTo-LinhaHtmlAlvo); a seleção sem backup
#                  (ConvertTo-SecaoHtmlSelecao, 20b) e os diagnósticos das opções 7, 17 e 18
#                  (ConvertTo-SecoesHtmlDiagnostico, 20c)
#    FIM ......... ConvertTo-SecaoHtmlBackups, ConvertTo-SecaoHtmlErros, ConvertTo-SecaoHtmlArtefatos (com o rodapé)
# =============================================================================

function ConvertTo-RelatorioHtml {
    <#
      PURA (7.8): documento HTML LOCAL do relatório a partir do SNAPSHOT —
      autocontido (CSS e script embutidos; nenhum recurso externo, CDN ou envio),
      TODO conteúdo de nomes, caminhos, erros e dados importados escapado
      (ConvertTo-TextoHtml) e NUNCA interpolado em script; o único script é fixo e
      autorizado por hash na Content-Security-Policy. Filtros e detalhes
      expansíveis têm alternativa legível sem JavaScript (tudo visível;
      <details> nativo); CSS de impressão A4; foco visível; estado em texto
      (nunca só cor); contraste >= 4,5:1.
      7.10 — -Publicacoes: o ENVELOPE de publicações (Estado.Publicacoes, fora do
      snapshot) registradas ANTES deste HTML (o JSON); o snapshot nunca é
      alterado para dizer o que foi publicado. Identidades da sessão, da
      execução, autoridade e domínio da máquina em campos separados; etapas
      tipadas por alvo.
      7.12 — o cabeçalho diz também o MODO, a DURAÇÃO e as contas da sessão e de
      execução; "Pendências e próximos passos" antes do detalhe (alvos que
      exigem atenção, efeitos não confirmados, próximo passo de cada módulo,
      publicações sem integridade verificada); efeitos separados (inclusive não
      executados); (N4) atenção como dimensão independente nos filtros
      (data-atencao), busca e contador nas duas tabelas; fonte do sistema, foco
      visível no campo de busca e cabeçalho de tabela repetido na impressão.
      8.0.0 — dividida em funções puras menores, uma por seção do documento (a seção 20d,
      abaixo), com o MESMO documento para o mesmo snapshot e as mesmas publicações.
    #>
    param([Parameter(Mandatory = $true)]$Snapshot, [object[]]$Publicacoes = @())
    $e = { param($v) ConvertTo-TextoHtml $v }
    # o navegador normaliza CRLF -> LF antes de calcular o hash do script (CSP): hash e documento usam o MESMO texto LF
    $script = $Script:ScriptRelatorioHtml -replace "`r`n", "`n"
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hashScript = [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($script))) } finally { $sha.Dispose() }
    $sb = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$sb.Append($t) }
    & $w "<!doctype html>`n<html lang=""pt-BR"">`n<head>`n<meta charset=""utf-8"">`n<meta name=""viewport"" content=""width=device-width,initial-scale=1"">`n"
    & $w ("<meta http-equiv=""Content-Security-Policy"" content=""default-src 'none'; style-src 'unsafe-inline'; script-src 'sha256-{0}'; img-src data:; base-uri 'none'; form-action 'none'"">`n" -f $hashScript)
    & $w ('<meta name="robots" content="noindex">' + "`n")
    & $w ('<title>Relatório de manutenção — {0} — {1}</title>' -f (& $e $Snapshot.Contexto.Computador), (& $e $Snapshot.RunId))
    & $w @'

<style>
:root{color-scheme:light dark;--bg:#f4f6f8;--paper:#fff;--text:#172b3a;--muted:#526472;--rule:#bdcad4;--control:#738694;--accent:#0067b8;--ok:#1a6833;--warn:#7a4a00;--bad:#a4262c;--tag:#e1eef9}
@media (prefers-color-scheme:dark){:root{--bg:#18232d;--paper:#202e3a;--text:#edf3f8;--muted:#b6c4d2;--rule:#536b80;--control:#8099af;--accent:#8fc8ff;--ok:#a2dfa8;--warn:#f2d292;--bad:#ffb2ae;--tag:#2b4153}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--text);font:14px/1.55 "Segoe UI",system-ui,Arial,sans-serif}
main{max-width:1180px;margin:24px auto;padding:28px 32px;background:var(--paper);border:1px solid var(--rule)}a{color:var(--accent)}a:focus-visible,button:focus-visible,summary:focus-visible,input:focus-visible{outline:3px solid var(--accent);outline-offset:3px}
header{display:flex;flex-wrap:wrap;gap:16px;justify-content:space-between;border-top:4px solid var(--accent);border-bottom:1px solid var(--rule);padding:16px 0}header>div{min-width:0;overflow-wrap:anywhere}
h1{font-size:26px;font-weight:600;line-height:1.2;margin:0 0 8px}h2{font-size:18px;font-weight:600;margin:26px 0 10px}h3{font-size:15px;margin:18px 0 8px}.meta{color:var(--muted);font-size:12px}.meta p{margin:3px 0}
.badge{display:inline-block;border:1px solid currentColor;padding:5px 10px;font-weight:700}.ok{color:var(--ok)}.warn{color:var(--warn)}.bad{color:var(--bad)}
.atalhos{display:flex;flex-wrap:wrap;gap:8px 20px;padding:10px 0;border-bottom:1px solid var(--rule);font-size:13px}.atalhos a{text-underline-offset:3px}.pendencias{max-width:80ch;padding-left:22px}.contexto{border-bottom:1px solid var(--rule);padding-bottom:10px}
.atencao{border-left:4px solid var(--warn);background:var(--paper);padding:10px 14px;margin:16px 0}.atencao ul{margin:6px 0 0 18px;padding:0}
dl.fatos{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:10px 22px;margin:14px 0}dl.fatos dt{font-size:12px;color:var(--muted)}dl.fatos dd{margin:2px 0 0}
table{width:100%;border-collapse:collapse;font-size:13px;margin:6px 0}th{text-align:left;padding:8px;border-bottom:2px solid var(--rule)}td{padding:8px;border-bottom:1px solid var(--rule);vertical-align:top}
.num{text-align:right;font-variant-numeric:tabular-nums}.mono{font-family:"Cascadia Mono",Consolas,monospace;font-size:12px;word-break:break-all}.rolagem{overflow-x:auto}
.filtros{display:none;flex-wrap:wrap;gap:8px;align-items:center;margin:8px 0}.js .filtros{display:flex}.filtros button{background:transparent;color:var(--text);border:1px solid var(--control);padding:6px 12px;border-radius:2px;font:inherit;cursor:pointer}
.filtros button[aria-pressed=true]{background:var(--tag);border-color:var(--accent);font-weight:600}details{margin:4px 0}summary{cursor:pointer}footer{margin-top:28px;border-top:1px solid var(--rule);padding-top:12px;font-size:12px;color:var(--muted)}
.filtros input{background:var(--paper);color:var(--text);border:1px solid var(--control);padding:6px 10px;border-radius:2px;font:inherit;min-width:12em;max-width:100%}.pendencias li{margin:6px 0}
.info{color:var(--accent)}.painel{display:grid;grid-template-columns:minmax(240px,320px) 1fr;gap:16px 28px;align-items:start;padding:16px 0;border-bottom:1px solid var(--rule)}.saude{display:flex;gap:14px;align-items:center}.saude h2{margin:0 0 4px;color:var(--text)}.saude p{margin:2px 0}.saude strong{color:inherit}
.anel{width:120px;height:120px;flex:none}.anel circle{fill:none;stroke-width:12}.anel .fundo{stroke:var(--rule)}.anel .valor{stroke:currentColor;stroke-linecap:round}.anel text{text-anchor:middle;fill:var(--text);font-family:inherit}.anel .num{font-size:30px;font-weight:700}.anel .de{font-size:11px;fill:var(--muted)}
.cartoes{display:grid;grid-template-columns:repeat(auto-fit,minmax(200px,1fr));gap:10px}.cartao{border:1px solid var(--rule);border-left:4px solid currentColor;padding:10px 12px}.cartao h3{margin:0 0 6px;font-size:13px;color:var(--text)}.cartao p{margin:3px 0;color:var(--text)}.cartao p.meta{color:var(--muted)}
.cartoes-area{display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:12px;margin:10px 0}.cartao-area{border:1px solid var(--rule);border-top:4px solid currentColor;padding:8px 12px}.cartao-area h3{display:flex;flex-wrap:wrap;justify-content:space-between;gap:8px;margin:4px 0 8px;color:var(--text)}.cartao-area p.meta{color:var(--muted)}
.selo{display:inline-block;border:1px solid currentColor;padding:0 6px;border-radius:2px;font-size:11px;font-weight:700;white-space:nowrap}.achados{list-style:none;margin:0;padding:0}.achados li{margin:0 0 8px;color:var(--text)}.evidencia{display:block;color:var(--muted);font-size:12px}.passo{display:block;font-size:12px;color:var(--text)}
@media(max-width:640px){main{margin:0;border:0;padding:16px}h1{font-size:23px}dl.fatos{grid-template-columns:1fr}.filtros input{width:100%}.mono{overflow-wrap:anywhere}.painel{grid-template-columns:1fr}}
@media print{:root{color-scheme:light;--bg:#fff;--paper:#fff;--text:#111;--muted:#111;--rule:#777;--control:#555;--accent:#111;--ok:#111;--warn:#111;--bad:#111;--tag:#fff}body{background:#fff;color:#111;font-size:10pt}main{max-width:none;margin:0;padding:0;border:0}.filtros,.atalhos{display:none!important}tr[data-grupo]{display:table-row!important}thead{display:table-header-group}
details{display:block}details>*{display:block}.ok,.warn,.bad,.info,.meta,footer{color:#111!important}.atencao{background:#f2f2f2}h2{break-after:avoid}tr{break-inside:avoid}.painel,.cartao,.cartao-area{break-inside:avoid}@page{size:A4;margin:15mm}}
</style>
</head>
<body>
<main>
'@
    # 8.0.0 — cada seção vem de uma função pura menor (a seção 20d, abaixo), na MESMA ordem e com o MESMO texto
    & $w (ConvertTo-SecaoHtmlCabecalho -Snapshot $Snapshot)
    # 8.0.0 — atalhos só para as seções presentes e o PAINEL (anel de saúde, cartões das opções 7/17/18 e o atendimento) logo abaixo
    & $w (Get-AtalhosRelatorioHtml -Snapshot $Snapshot)
    & $w (ConvertTo-SecaoHtmlPainel -Snapshot $Snapshot)
    & $w (ConvertTo-SecaoHtmlContexto -Snapshot $Snapshot)
    & $w (ConvertTo-SecaoHtmlPendencias -Snapshot $Snapshot -Publicacoes $Publicacoes)
    & $w (ConvertTo-SecaoHtmlEfeitos -Snapshot $Snapshot)
    & $w (ConvertTo-SecaoHtmlResultados -Snapshot $Snapshot)
    & $w (ConvertTo-SecaoHtmlHistorico -Snapshot $Snapshot)
    & $w (ConvertTo-SecaoHtmlModulos -Snapshot $Snapshot)
    & $w (ConvertTo-SecaoHtmlPoliticas -Snapshot $Snapshot)
    # ---- 7.9: seleção de perfis SEM BACKUP ----
    $sels = @(if ($Snapshot.PSObject.Properties['Selecao']) { @($Snapshot.Selecao) })
    if ($sels.Count) { & $w (ConvertTo-SecaoHtmlSelecao -Selecoes $sels) }
    # ---- 7.3.7 e 8.0.0: diagnósticos só de leitura — equipamento e Windows (7), análise de problemas (17), programas e inicialização (18) ----
    & $w (ConvertTo-SecoesHtmlDiagnostico -Snapshot $Snapshot)
    & $w (ConvertTo-SecaoHtmlBackups -Snapshot $Snapshot)
    & $w (ConvertTo-SecaoHtmlErros -Snapshot $Snapshot)
    & $w (ConvertTo-SecaoHtmlArtefatos -Snapshot $Snapshot -Publicacoes $Publicacoes)
    & $w "</main>`n<script>"
    & $w $script
    & $w "</script>`n</body>`n</html>`n"
    return $sb.ToString()
}

function ConvertTo-SecaoHtmlCabecalho {
    <#
      PURA (8.0.0, da ConvertTo-RelatorioHtml): o <header> do relatório — computador, início,
      execução, modo (SIMULAÇÃO ou etapa simulada), duração, contas da sessão e de execução, o
      selo do resultado (Get-RotuloStatusRelatorio), o código de saída e o reinício pendente.
      Todo dado escapado (ConvertTo-TextoHtml).
    #>
    param($Snapshot)
    $e = { param($v) ConvertTo-TextoHtml $v }
    $sb = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$sb.Append($t) }
    # ---- cabeçalho, resultado, motivos ----
    $st = Get-RotuloStatusRelatorio $Snapshot.Resultado.Status
    $modoTxt = '{0}{1}' -f $Snapshot.Modo, $(if ($Snapshot.SimulacaoGlobal) { ' (SIMULAÇÃO)' } elseif ($Snapshot.SimulacaoNaSessao) { ' (com etapa simulada)' } else { '' })
    $ctx = $Snapshot.Contexto
    # 7.12 — o cabeçalho abre com resultado, código, modo, duração e as contas da sessão e de execução (os fatos completos vêm abaixo)
    & $w ('<header id="resumo"><div><h1>Relatório de manutenção</h1><div class="meta">{0} · {1} · execução <span class="mono">{2}</span></div><div class="meta">Modo: {3} · Duração: {4} ({7} s, relógio monotônico)</div><div class="meta">Conta da sessão: {5}</div><div class="meta">Conta de execução: {6}</div></div>' -f (& $e $Snapshot.Contexto.Computador), (& $e ([datetime]$Snapshot.Tempo.InicioCivil).ToString('dd/MM/yyyy HH:mm')), (& $e $Snapshot.RunId),
        (& $e $modoTxt), (& $e $Snapshot.Tempo.Duracao), $(if ("$($ctx.ContaSessao)") { & $e $ctx.ContaSessao } else { 'não informada' }), $(if ("$($ctx.ContaExecucao)") { & $e $ctx.ContaExecucao } else { 'não informada' }), (& $e $Snapshot.Tempo.DuracaoSegundos))
    & $w ('<div><span class="badge {0}">{1} {2}</span><div class="meta">Código de saída: {3}</div><div class="meta">Reinício pendente: {4}</div></div></header>' -f $st.Classe, (& $e $st.Marcador), (& $e $st.Texto), (& $e $Snapshot.Resultado.CodigoSaida),
        $(if ($Snapshot.Resultado.ReinicioPendente) { 'SIM — ' + (& $e (@($Snapshot.Resultado.ReinicioPendenteModulos) -join ', ')) } else { 'não' }))
    return $sb.ToString()
}

function ConvertTo-SecaoHtmlContexto {
    <#
      PURA (8.0.0, da ConvertTo-RelatorioHtml): os fatos da execução (contexto, início ->
      término, versão e esquema, sistema, autoridade da sessão, domínio da máquina); campo
      vazio vira "não informado".
    #>
    param($Snapshot)
    $e = { param($v) ConvertTo-TextoHtml $v }
    $sb = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$sb.Append($t) }
    $ctx = $Snapshot.Contexto
    & $w '<section class="contexto" aria-label="Contexto da execução"><dl class="fatos">'
    $fatos = @(
        , @('Contexto', $(if ($ctx.ContextoElevado) { 'com administrador' } else { 'sem administrador' }))
        , @('Início → término', ('{0} → {1}' -f $Snapshot.Tempo.InicioCivil, $Snapshot.Tempo.TerminoCivil))
        , @('Versão / esquema', ('{0} · esquema {1}' -f $Snapshot.Versao, $Snapshot.Esquema))
        , @('Sistema', $ctx.SistemaOperacional)
        , @('Autoridade da sessão', $(if ($ctx.PSObject.Properties['AutoridadeSessao']) { $ctx.AutoridadeSessao } else { $null }))   # 7.10 (F6)
        , @('Domínio da máquina', $(if ($ctx.PSObject.Properties['DominioMaquina']) { $ctx.DominioMaquina } else { $ctx.Dominio }))
    )
    foreach ($par in $fatos) {
        & $w ('<div><dt>{0}</dt><dd>{1}</dd></div>' -f (& $e $par[0]), $(if ("$($par[1])") { & $e $par[1] } else { '<span class="meta">não informado</span>' }))
    }
    & $w '</dl></section>'
    return $sb.ToString()
}

function ConvertTo-SecaoHtmlPendencias {
    <#
      PURA (8.0.0, da ConvertTo-RelatorioHtml): "Pendências e próximos passos"
      (Get-PendenciasRelatorio, com as publicações anteriores a este HTML), antes do detalhe.
    #>
    param($Snapshot, [object[]]$Publicacoes = @())
    $e = { param($v) ConvertTo-TextoHtml $v }
    $sb = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$sb.Append($t) }
    # ---- 7.12: pendências e próximos passos ANTES do detalhe (atenção e efeitos pela projeção central; passos dos módulos) ----
    $pend = @(Get-PendenciasRelatorio -Snapshot $Snapshot -Publicacoes $Publicacoes)
    & $w '<section id="pendencias"><h2>Pendências e próximos passos</h2>'
    if ($pend.Count) { & $w '<ul class="pendencias">'; foreach ($x in $pend) { & $w ('<li>{0}</li>' -f (& $e $x)) }; & $w '</ul>' }
    else { & $w '<p class="meta">Nenhuma pendência registrada nesta execução.</p>' }
    & $w '</section>'
    return $sb.ToString()
}

function ConvertTo-SecaoHtmlEfeitos {
    <#
      PURA (8.0.0, da ConvertTo-RelatorioHtml): "Efeitos desta execução" — só quando o
      snapshot tem Metricas.Efeitos e planos; "Efeito não confirmado" acima de 0 em destaque.
    #>
    param($Snapshot)
    $e = { param($v) ConvertTo-TextoHtml $v }
    $sb = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$sb.Append($t) }
    # ---- 7.11 (Q4/Q5): efeitos nos alvos, pela projeção central (o que mudou nesta execução vem antes dos totais) ----
    $ef = if ($Snapshot.Metricas.PSObject.Properties['Efeitos']) { $Snapshot.Metricas.Efeitos } else { $null }
    if ($ef -and @($Snapshot.Planos).Count) {
        & $w '<h2>Efeitos desta execução</h2><div class="rolagem"><table><thead><tr><th scope="col">Efeito nos alvos de perfil/conta</th><th scope="col" class="num">Alvos</th><th scope="col">Significado</th></tr></thead><tbody>'
        foreach ($lin in @(@('Removidos nesta execução', $ef.RemovidosNovos, 'efeito desta execução confirmado pela etapa de efeito e pela pós-condição'),
                           @('Já ausentes', $ef.JaAusentes, 'o alvo já não existia: pós-condição satisfeita, NENHUM efeito novo atribuído a esta execução'),
                           @('Preservados', $ef.Preservados, 'executados e preservados com prova: abortados ou erro antes de qualquer efeito'),
                           @('Efeito não confirmado (desconhecido)', $ef.Desconhecidos, 'efeito ou pós-condição NÃO confirmados: confira as etapas por alvo e o log'),
                           @('Simulados', $ef.Simulados, 'simulação: nada alterado'),
                           @('Não executados (avaliados ou autorizados)', $ef.NaoExecutados, 'avaliados ou autorizados nesta sessão sem execução: nenhum efeito'))) {
            & $w ('<tr><td>{0}</td><td class="num{3}">{1}</td><td>{2}</td></tr>' -f (& $e $lin[0]), (& $e $lin[1]), (& $e $lin[2]), $(if ($lin[0] -like 'Efeito não confirmado*' -and [int]$lin[1] -gt 0) { ' warn' } else { '' }))
        }
        & $w '</tbody></table></div>'
    }
    return $sb.ToString()
}

function ConvertTo-SecaoHtmlResultados {
    <#
      PURA (8.0.0, da ConvertTo-RelatorioHtml): a tabela "Resultados realizados e simulados" e a
      nota do tamanho (valores simulados nunca entram nos realizados).
    #>
    param($Snapshot)
    $e = { param($v) ConvertTo-TextoHtml $v }
    $sb = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$sb.Append($t) }
    # ---- realizado x simulado ----
    $r = $Snapshot.Metricas.Realizado; $s = $Snapshot.Metricas.Simulado
    & $w '<h2 id="resultados">Resultados realizados e simulados</h2><div class="rolagem"><table><thead><tr><th scope="col">Resultado</th><th scope="col" class="num">Realizado</th><th scope="col" class="num">Simulado</th></tr></thead><tbody>'
    foreach ($lin in @(@('Arquivos removidos', $r.ArquivosRemovidos, $s.ArquivosRemovidos), @('Tamanho dos arquivos removidos', (Get-TextoBytes $r.BytesArquivosRemovidos), (Get-TextoBytes $s.BytesArquivosRemovidos)),
                       @('Perfis removidos', $r.PerfisRemovidos, $s.PerfisRemovidos), @('Contas locais removidas', $r.ContasLocaisRemovidas, $s.ContasLocaisRemovidas),
                       @('Backups criados e verificados', $r.BackupsCriadosVerificados, ('{0} planejado(s)' -f $s.BackupsPlanejados)), @('Itens de limpeza ignorados', $r.ArquivosIgnorados, '—'), @('Alvos abortados (preservados)', $r.UsuariosAbortados, '—'), @('Alvos com falha', $r.UsuariosComFalha, '—'))) {
        & $w ('<tr><td>{0}</td><td class="num">{1}</td><td class="num">{2}</td></tr>' -f (& $e $lin[0]), (& $e $lin[1]), (& $e $lin[2]))
    }
    # texto para quem lê (o JSON guarda a mesma nota em Metricas.NotaEspaco, com o nome do campo)
    & $w '</tbody></table></div><p class="meta">Tamanho = soma dos arquivos removidos (processado); a variação real do espaço livre da unidade não é medida (outros processos também gravam). Valores simulados nunca entram nos totais realizados.</p>'
    return $sb.ToString()
}

function ConvertTo-SecaoHtmlHistorico {
    <#
      PURA (8.0.0, da ConvertTo-RelatorioHtml): "Histórico das etapas" — uma linha por operação
      (Get-PlanosUnicosRelatorio) ou o aviso de que nenhuma etapa foi registrada.
    #>
    param($Snapshot)
    $e = { param($v) ConvertTo-TextoHtml $v }
    $sb = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$sb.Append($t) }
    # ---- operações / etapas ----
    & $w '<h2 id="historico">Histórico das etapas</h2>'
    $ops = @(Get-PlanosUnicosRelatorio -Planos @($Snapshot.Operacoes))
    if ($ops.Count) {
        & $w '<div class="rolagem"><table><thead><tr><th scope="col">Operação</th><th scope="col">Natureza</th><th scope="col">Etapa</th><th scope="col" class="num">Itens</th><th scope="col" class="num">Duração</th><th scope="col">Resultado</th></tr></thead><tbody>'
        foreach ($o in $ops) { & $w ('<tr><td class="mono">{0}</td><td>{1}</td><td>{2}</td><td class="num">{3}</td><td class="num">{4:N1} s</td><td>{5}</td></tr>' -f (& $e $o.OperationId), (& $e $o.Natureza), (& $e ('{0} — {1}' -f $o.Tipo, $o.Rotulo)), (& $e $o.Itens), [double]$o.DuracaoSegundos, (& $e $o.Resultado)) }
        & $w '</tbody></table></div>'
    }
    else { & $w '<p class="meta">Nenhuma etapa registrada nesta sessão.</p>' }
    return $sb.ToString()
}

function ConvertTo-SecaoHtmlModulos {
    <#
      PURA (8.0.0, da ConvertTo-RelatorioHtml): "Resultado por módulo" — status com classe
      (ok, bad, warn), efeito (Get-TextoEfeitoModulo, fonte única com o console), duração,
      observação e o link para o próximo passo nas pendências.
    #>
    param($Snapshot)
    $e = { param($v) ConvertTo-TextoHtml $v }
    $sb = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$sb.Append($t) }
    # ---- módulos ----
    & $w '<h2>Resultado por módulo</h2>'
    $mods = @($Snapshot.Modulos)
    if (-not $mods.Count) { & $w '<p class="meta">Nenhum módulo executado nesta sessão.</p>' }
    else {
        & $w '<div class="rolagem"><table><thead><tr><th scope="col">Módulo</th><th scope="col">Status</th><th scope="col">Efeito</th><th scope="col" class="num">Duração</th><th scope="col">Observação e próximo passo</th></tr></thead><tbody>'
        foreach ($m in $mods) {
            $cl = if ($m.Status -eq 'CONCLUÍDO') { 'ok' } elseif ($m.Status -eq 'FALHOU') { 'bad' } elseif ($m.Status -in @('SIMULADO', 'NÃO APLICÁVEL')) { '' } else { 'warn' }
            $efeito = Get-TextoEfeitoModulo -Modulo $m -Detalhado   # 7.10 (F3); 7.12 (N3) — fonte única com o console
            & $w ('<tr><td>{0}</td><td class="{1}">{2}</td><td>{3}</td><td class="num">{4:N1} s</td><td>{5}{6}</td></tr>' -f (& $e $m.Modulo), $cl, (& $e $m.Status), (& $e $efeito), [double]$m.DuracaoSegundos,
                (& $e ((@($m.Resultado, $m.Motivo) | Where-Object { $_ } | Select-Object -Unique) -join ' — ')), $(if ($m.ProximoPasso) { '<br><a href="#pendencias">Próximo passo nas pendências</a>' } else { '' }))
        }
        & $w '</tbody></table></div>'
    }
    return $sb.ToString()
}

function ConvertTo-SecaoHtmlPoliticas {
    <#
      PURA (8.0.0, da ConvertTo-RelatorioHtml): "Políticas de perfis" e "Detalhes por alvo" —
      filtros, busca e contador; os alvos de uma sessão da seleção sem backup aparecem só na
      seção da seleção; cada alvo em ConvertTo-LinhaHtmlAlvo.
    #>
    param($Snapshot)
    $e = { param($v) ConvertTo-TextoHtml $v }
    $sb = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$sb.Append($t) }
    # ---- políticas e alvos ----
    $planos = @(Get-PlanosUnicosRelatorio -Planos @($Snapshot.Planos))
    & $w '<h2 id="alvos">Políticas de perfis</h2>'
    if (-not $planos.Count) { & $w '<p class="meta">Nenhuma avaliação de perfis nesta execução ("não avaliado" não é "nenhum inativo").</p>' }
    else {
        & $w '<div class="rolagem"><table><thead><tr><th scope="col">Etapa</th><th scope="col">Natureza</th><th scope="col">Escopo</th><th scope="col">Consulta AD</th><th scope="col" class="num">Alvos</th><th scope="col" class="num">Removidos</th><th scope="col" class="num">Simulados</th></tr></thead><tbody>'
        foreach ($p in $planos) { $it = @($p.Itens); & $w ('<tr><td class="mono">{0}</td><td>{1}</td><td>{2}</td><td>{3}</td><td class="num">{4}</td><td class="num">{5}</td><td class="num">{6}</td></tr>' -f (& $e $p.OperationId), (& $e $p.Natureza), (& $e $p.Escopo), (& $e $(if ($p.ADConsultado) { $p.StatusConsultaAD } else { 'não consultado' })), $it.Count, @($it | Where-Object { $_.Acao -eq 'Removido' }).Count, @($it | Where-Object { $_.Acao -eq 'Simulado' }).Count) }
        & $w '</tbody></table></div>'
        # 7.10 — os alvos de uma sessão da SELEÇÃO (DetalheAlvos = 'Selecao') aparecem UMA vez, na seção da seleção (com os mesmos filtros)
        $alvos = @(foreach ($p in $planos) { if (-not ($p.PSObject.Properties['DetalheAlvos'] -and "$($p.DetalheAlvos)" -eq 'Selecao')) { foreach ($i in @($p.Itens)) { [pscustomobject]@{ Plano = $p.OperationId; Item = $i } } } })
        $nSel = @(@($planos | Where-Object { $_.PSObject.Properties['DetalheAlvos'] -and "$($_.DetalheAlvos)" -eq 'Selecao' }) | ForEach-Object { @($_.Itens).Count } | Measure-Object -Sum).Sum
        & $w '<h2>Detalhes por alvo</h2>'
        & $w '<div class="filtros" role="group" aria-label="Filtrar alvos"><button type="button" data-filtro="todos" aria-pressed="true">Todos</button><button type="button" data-filtro="atencao" aria-pressed="false">Exigem atenção</button><button type="button" data-filtro="removido" aria-pressed="false">Removidos</button><button type="button" data-filtro="jaausente" aria-pressed="false">Já ausentes</button><button type="button" data-filtro="simulado" aria-pressed="false">Simulados</button>'
        # 7.12 (N4) — busca por nome, SID ou caminho, combinada com os filtros (oculta sem JavaScript, como eles)
        & $w '<input type="search" id="busca-alvos" aria-label="Buscar alvos por nome, SID ou caminho" placeholder="Buscar nome, SID ou caminho" autocomplete="off">'
        & $w ('<span id="contagem-alvos" class="meta" aria-live="polite">{0} alvo(s)</span></div>' -f ($alvos.Count + [int]$nSel))
        # 7.11 — natureza (real / simulada / leitura), combinada com o filtro acima
        & $w '<div class="filtros" role="group" aria-label="Filtrar alvos por natureza"><button type="button" data-filtro-natureza="todas" aria-pressed="true">Todas as naturezas</button><button type="button" data-filtro-natureza="real" aria-pressed="false">Execução real</button><button type="button" data-filtro-natureza="simulada" aria-pressed="false">Simulação</button><button type="button" data-filtro-natureza="leitura" aria-pressed="false">Só avaliação</button></div>'
        if ($nSel) { & $w ('<p class="meta">{0} alvo(s) da seleção sem backup estão na seção "Seleção de perfis SEM BACKUP" (registro completo, uma vez só; os filtros acima valem para as duas tabelas).</p>' -f [int]$nSel) }
        & $w '<div class="rolagem"><table><thead><tr><th scope="col">Alvo</th><th scope="col">Decisão e regra</th><th scope="col">Backup</th><th scope="col">Resultado / pós-condição</th></tr></thead><tbody data-tabela="politicas">'
        foreach ($a in $alvos) { & $w (ConvertTo-LinhaHtmlAlvo -Alvo $a) }
        & $w '</tbody></table></div>'
    }
    return $sb.ToString()
}

function ConvertTo-LinhaHtmlAlvo {
    <#
      PURA (8.0.0, da ConvertTo-RelatorioHtml): a linha <tr> de um alvo ({Plano, Item}) com
      data-grupo, data-natureza e data-atencao da projeção (a do snapshot ou
      Get-ProjecaoAlvoExclusao), detalhes, etapas e motivos, todo dado escapado.
    #>
    param($Alvo)
    $e = { param($v) ConvertTo-TextoHtml $v }
    $sb = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$sb.Append($t) }
    $i = $Alvo.Item
    # 7.11 — UMA projeção por linha: a do snapshot (esquema 5) ou calculada agora; grupo e natureza vêm dela
    $pj = if ($i.PSObject.Properties['Projecao'] -and $i.Projecao -and $i.Projecao.PSObject.Properties['Grupo']) { $i.Projecao } else { Get-ProjecaoAlvoExclusao -Item $i }
    $g = "$($pj.Grupo)"
    & $w ('<tr data-grupo="{0}"><td>{1}<div class="meta">{2} · {3}</div><details><summary>Detalhes</summary><div class="mono">SID {4}</div><div class="mono">{5}</div><div class="meta">Etapa {6}</div></details></td>' -f $g, (& $e $i.Nome), (& $e $(if ($i.SemPerfil) { 'conta local sem perfil' } else { $i.Tipo })), (& $e $(if ($i.UltimoUsoLocalUtc) { 'uso local ' + $i.UltimoUsoLocalUtc } else { 'uso local sem prova' })), (& $e $i.SID), (& $e $i.Caminho), (& $e $Alvo.Plano))
    # 7.10 (F3) — etapas tipadas do executor e os motivos de cada etapa
    $rx = if ($i.PSObject.Properties['ResultadoExecucao']) { $i.ResultadoExecucao } else { $null }
    $etMot = @(Get-MotivosEtapasExclusao $rx)
    & $w ('<td>{0}<div class="meta">{1}</div></td><td>{2}</td><td data-natureza="{7}" data-atencao="{8}">{3}{4}{5}{6}</td></tr>' -f (& $e $i.Estado), (& $e $(if ($i.RegraRotulo) { $i.RegraRotulo } else { $i.Regra })), (& $e $(if ($i.BackupResultado) { $i.BackupResultado } else { $i.Backup })), (& $e (Get-TextoResultadoAlvo $i)),
        $(if ($rx) { '<div class="meta">Etapas: ' + (& $e (ConvertTo-TextoEtapasExclusao $rx)) + '</div>' } else { '' }),
        $(if (@($i.Motivos).Count) { '<details><summary>Motivos</summary><ul>' + ((@($i.Motivos) | ForEach-Object { '<li>' + (& $e $_) + '</li>' }) -join '') + '</ul></details>' } else { '' }),
        $(if ($etMot.Count) { '<details><summary>Motivos das etapas</summary><ul>' + (($etMot | ForEach-Object { '<li>' + (& $e $_) + '</li>' }) -join '') + '</ul></details>' } else { '' }),
        "$($pj.Natureza)".ToLowerInvariant(), $(if ($pj.Atencao) { 'sim' } else { 'nao' }))   # 7.12 (N4) — atenção, valor fixo da projeção
    return $sb.ToString()
}

function ConvertTo-SecaoHtmlBackups {
    <#
      PURA (8.0.0, da ConvertTo-RelatorioHtml): "Backups verificados" (só quando houver), com
      "restauração NÃO testada nesta execução" nos limites.
    #>
    param($Snapshot)
    $e = { param($v) ConvertTo-TextoHtml $v }
    $sb = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$sb.Append($t) }
    # ---- backups ----
    $bks = @($Snapshot.Backups)
    if ($bks.Count) {
        & $w '<h2>Backups verificados</h2><div class="rolagem"><table><thead><tr><th scope="col">Conta</th><th scope="col">Destino</th><th scope="col" class="num">Arquivos</th><th scope="col">Manifesto (SHA-256)</th><th scope="col">Limites</th></tr></thead><tbody>'
        foreach ($b in $bks) { & $w ('<tr><td>{0}</td><td class="mono">{1}</td><td class="num">{2}</td><td class="mono">{3}<br>{4}</td><td>{5}</td></tr>' -f (& $e $b.Conta), (& $e $b.Destino), (& $e $b.Arquivos), (& $e $b.Manifesto), (& $e $b.HashManifesto), (& $e ((@($b.Limites) + @('restauração NÃO testada nesta execução')) -join '; '))) }
        & $w '</tbody></table></div>'
    }
    return $sb.ToString()
}

function ConvertTo-SecaoHtmlErros {
    <#
      PURA (8.0.0, da ConvertTo-RelatorioHtml): "Erros e avisos" — a contagem e a lista aberta
      (a lista completa fica no log).
    #>
    param($Snapshot)
    $e = { param($v) ConvertTo-TextoHtml $v }
    $sb = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$sb.Append($t) }
    # ---- erros e avisos ----
    $err = @($Snapshot.Erros); $avi = @($Snapshot.Avisos)
    & $w ('<h2>Erros e avisos</h2><p class="meta">{0} erro(s), {1} aviso(s). Lista completa no log.</p>' -f $err.Count, $avi.Count)
    if ($err.Count -or $avi.Count) {
        & $w '<details open><summary>Mensagens</summary><ul>'
        foreach ($x in $err) { & $w ('<li><strong class="bad">[ERRO]</strong> {0}</li>' -f (& $e $x)) }
        foreach ($x in $avi) { & $w ('<li><strong class="warn">[AVISO]</strong> {0}</li>' -f (& $e $x)) }
        & $w '</ul></details>'
    }
    return $sb.ToString()
}

function ConvertTo-SecaoHtmlArtefatos {
    <#
      PURA (8.0.0, da ConvertTo-RelatorioHtml): "Artefatos" — o log, as publicações anteriores a
      este HTML (conferida, NÃO VERIFICADO ou FALHOU), a origem no snapshot fechado — e o
      rodapé de privacidade e código.
    #>
    param($Snapshot, [object[]]$Publicacoes = @())
    $e = { param($v) ConvertTo-TextoHtml $v }
    $sb = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$sb.Append($t) }
    # ---- artefatos e privacidade ----
    & $w ('<h2 id="artefatos">Artefatos</h2><ul><li>Log: <span class="mono">{0}</span></li>' -f (& $e $Snapshot.Artefatos.Log))
    # 7.10 — envelope de publicações anteriores a este HTML (o JSON); a publicação DESTE arquivo fica no log e no console
    foreach ($p in @($Publicacoes | Where-Object { $_ -and "$($_.Artefato)" -ne 'HTML' })) {
        & $w ('<li>Relatório {0}: {1} <span class="mono">{2}</span>{3}</li>' -f (& $e $p.Artefato), $(if ($p.Estado -eq 'Publicado' -and $p.Sha256) { 'publicado e conferido —' } elseif ($p.Estado -eq 'Publicado') { '<strong class="warn">[NÃO VERIFICADO]</strong> publicado sem integridade verificada (SHA-256 indisponível) —' } elseif ($p.Estado -eq 'Falhou') { '<strong class="warn">[FALHOU]</strong> ' + (& $e $p.Motivo) + ' — destino' } else { (& $e $p.Estado) }), (& $e $p.Caminho), $(if ($p.Sha256) { ' <span class="meta">SHA-256 ' + (& $e $p.Sha256) + '</span>' } else { '' }))
    }
    & $w ('<li>Este relatório foi gerado a partir do snapshot fechado da execução {0} (esquema {1}); nenhuma consulta ao sistema foi feita para gerá-lo. A publicação deste HTML está no log e no resumo do console.</li></ul>' -f (& $e $Snapshot.RunId), (& $e $Snapshot.Esquema))
    $pv = $Snapshot.Privacidade
    & $w ('<footer><p><strong>Privacidade:</strong> {0} {1} {2}</p><p>Código SHA-256 {3} · {4} {5} · HTML autocontido, sem recursos externos e sem envio automático.</p></footer>' -f (& $e $pv.Conteudo), (& $e $pv.AcessoEsperado), (& $e $pv.Telemetria), (& $e $Snapshot.Codigo.ScriptHash), (& $e $Snapshot.Ferramenta), (& $e $Snapshot.Versao))
    return $sb.ToString()
}
