# Manutenção Windows Unificada — módulo ManutencaoWindows
# 20b-Relatorio-Renderizadores
# 8.0.0 — divisão por tamanho (partes com até 600 linhas): ConvertTo-RelatorioHtml foi para 20d-Relatorio-Html.ps1 com o
# mesmo texto (e lá foi dividida em uma função pura por seção do documento).
# 7.9.1 — parte de 20-Snapshot-Relatorio da 7.9.0, dividido por responsabilidade (só MOVE
# definições: o texto de cada função é o da 7.9.0); carregado pelo
# ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é
# executado ao carregar.

# =============================================================================
#  SEÇÃO 20b — RELATÓRIO FINAL: RENDERIZADORES DO SNAPSHOT FECHADO (console e HTML local) e publicação do HTML
# =============================================================================

function ConvertTo-TextoHtml {
    <#
      PURA (7.8): texto ESCAPADO para HTML — &, <, >, aspas e apóstrofo viram
      entidades; caracteres de controle (exceto tab e quebra de linha) viram
      U+FFFD; $null vira vazio. Nenhum dado entra cru no documento. Letras
      acentuadas ficam como estão (o documento é UTF-8): o HTML continua legível
      e pesquisável na fonte.
    #>
    param($Valor)
    if ($null -eq $Valor) { return '' }
    $t = "$Valor" -replace '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]', ([string][char]0xFFFD)
    return $t.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;').Replace("'", '&#39;')
}

function Get-TextoBytes {
    <# PURA (7.8): bytes legíveis (B, KB, MB, GB). #>
    param([double]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N1} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N0} KB' -f ($Bytes / 1KB)) }
    return ('{0:N0} B' -f $Bytes)
}

function Get-RotuloStatusRelatorio {
    <# PURA (7.8): rótulo textual e classe visual do status (o estado nunca depende só da cor). #>
    param([string]$Status)
    switch ($Status) {
        'SUCESSO'         { return [pscustomobject]@{ Texto = 'SUCESSO'; Classe = 'ok'; Marcador = '[OK]' } }
        'SUCESSO PARCIAL' { return [pscustomobject]@{ Texto = 'SUCESSO PARCIAL'; Classe = 'warn'; Marcador = '[ATENÇÃO]' } }
        'CANCELADO'       { return [pscustomobject]@{ Texto = 'CANCELADO'; Classe = 'warn'; Marcador = '[CANCELADO]' } }
        'FALHA'           { return [pscustomobject]@{ Texto = 'FALHA'; Classe = 'bad'; Marcador = '[FALHA]' } }
        default           { return [pscustomobject]@{ Texto = $(if ($Status) { $Status } else { 'INDETERMINADO' }); Classe = 'warn'; Marcador = '[?]' } }
    }
}

function Get-ClasseAlvoRelatorio {
    <#
      PURA (7.8): grupo de filtro de um alvo no relatório ('simulado', 'atencao', 'removido', 'avaliado'). Valores fixos — nunca texto do alvo.
      7.10.1 (M2) — "Erro (etapa X)" e "Não removido (...)" (ações da 7.10) também exigem atenção; antes caíam em 'avaliado'.
      7.11 — o grupo vem da projeção central (Get-ProjecaoAlvoExclusao): os mesmos grupos de antes e 'jaausente' (Q4).
    #>
    param($Item)
    return (Get-ProjecaoAlvoExclusao -Item $Item).Grupo
}

function Get-TextoEfeitoModulo {
    <#
      PURA (7.12, N3): efeito de UM módulo em texto — a MESMA cadeia para o
      console e o HTML (antes repetida nos dois): simulado; concluído sem efeito
      novo; realizado; PARCIAL com as quantidades; NÃO realizado; não
      executado. Considera EfeitosNaoConfirmados (aditivo da 7.12,
      Add-EfeitosAlvosModulo): módulo concluído com efeito desta execução NÃO
      confirmado nunca é "sem efeito novo" — o texto diz a incerteza e a
      quantidade. -Detalhado: o rótulo do HTML ("realizado (confirmado)").
      Módulo sem o campo (outros módulos, snapshot antigo): os textos de sempre.
    #>
    param($Modulo, [switch]$Detalhado)
    $pp = $Modulo.PSObject.Properties['EfeitosNaoConfirmados']
    $nc = if ($pp -and $null -ne $pp.Value) { [int]$pp.Value } else { 0 }
    if ($Modulo.Simulado) { return 'simulado' }
    if ($Modulo.Realizado -and "$($Modulo.Efeito)" -eq 'Nenhum') {
        if ($nc -gt 0) { return ('concluído — efeito desta execução NÃO confirmado em {0} alvo(s) (pós-condição satisfeita; confira as etapas e o log)' -f $nc) }
        return 'concluído sem efeito novo'
    }
    if ($Modulo.Realizado) {
        if ($nc -gt 0) { return ('realizado: {0} efeito(s) confirmado(s), {1} NÃO confirmado(s) — confira as etapas e o log' -f $(if ($null -ne $Modulo.EfeitosConfirmados) { $Modulo.EfeitosConfirmados } else { '?' }), $nc) }
        return $(if ($Detalhado) { 'realizado (confirmado)' } else { 'realizado' })
    }
    if ("$($Modulo.Efeito)" -eq 'Parcial') { return (Get-TextoEfeitoParcial $Modulo) }
    if ($Modulo.Tentado) { return 'NÃO realizado' }
    return 'não executado'
}

function Get-LinhasRelatorioFinal {
    <#
      PURA (7.8): linhas do relatório FINAL do console a partir do SNAPSHOT (a
      mesma base do JSON e do HTML) e das publicações confirmadas. Ordem:
      resultado, motivos, código de saída, reinício pendente; realizado ×
      simulado; módulos com duração e próximo passo; decisões por regra; backups
      e limites; erros/avisos; artefatos e log. Devolve objetos {Texto, Nivel}.
      7.11 — cabeçalho NEUTRO "EXECUÇÃO ENCERRADA — <status>" (antes "OPERAÇÃO
      CONCLUÍDA" também em cancelamento, falha e todos os alvos abortados) e,
      logo depois do resultado, os EFEITOS nos alvos pela projeção central:
      removidos nesta execução, já ausentes, preservados e desconhecidos.
      7.11.1 (D3) — a linha de cada sessão da seleção sem backup também diz os
      já ausentes, quando houver.
      7.12 (N3) — o efeito de cada módulo vem de Get-TextoEfeitoModulo (o mesmo
      texto do HTML; efeito NÃO confirmado nunca é "sem efeito novo"); (R6)
      publicação sem hash: "integridade NÃO verificada", nunca "conferido".
    #>
    param([Parameter(Mandatory = $true)]$Snapshot, [object[]]$Publicacoes = @(), [int]$MaxMensagens = 5)
    $L = New-Object System.Collections.ArrayList
    $add = { param([string]$t, [string]$n = 'Normal') [void]$L.Add([pscustomobject]@{ Texto = $t; Nivel = $n }) }
    $st = Get-RotuloStatusRelatorio $Snapshot.Resultado.Status
    $nivelSt = switch ($st.Classe) { 'ok' { 'Ok' } 'bad' { 'Erro' } default { 'Atencao' } }
    & $add '=============================================================================='
    & $add ('                    EXECUÇÃO ENCERRADA — {0}' -f $st.Texto) $nivelSt
    & $add '=============================================================================='
    & $add ''
    & $add ('Resultado .................: {0} {1}' -f $st.Marcador, $st.Texto) $nivelSt
    & $add ('Código de saída ...........: {0}' -f $Snapshot.Resultado.CodigoSaida)
    & $add ('Reinício pendente .........: {0}' -f $(if ($Snapshot.Resultado.ReinicioPendente) { 'SIM — ' + (@($Snapshot.Resultado.ReinicioPendenteModulos) -join ', ') } else { 'não' })) $(if ($Snapshot.Resultado.ReinicioPendente) { 'Atencao' } else { 'Normal' })
    $ef = if ($Snapshot.Metricas.PSObject.Properties['Efeitos']) { $Snapshot.Metricas.Efeitos } else { $null }
    if ($ef -and @($Snapshot.Planos).Count) {
        & $add ('Efeitos nos alvos .........: {0} removido(s) nesta execução · {1} já ausente(s) · {2} preservado(s) · {3} desconhecido(s){4}' -f $ef.RemovidosNovos, $ef.JaAusentes, $ef.Preservados, $ef.Desconhecidos, $(if ($ef.Simulados) { ' · {0} simulado(s)' -f $ef.Simulados } else { '' })) $(if ($ef.Desconhecidos) { 'Atencao' } else { 'Normal' })
        if ($ef.Desconhecidos) { & $add '  (desconhecido = efeito ou pós-condição NÃO confirmados: veja as etapas por alvo no JSON/HTML e o log)' 'Atencao' }
    }
    $mot = @($Snapshot.Resultado.Motivos | Select-Object -Unique)
    if ($mot.Count) { & $add 'O que precisa de atenção:' 'Atencao'; foreach ($x in ($mot | Select-Object -First 8)) { & $add ('  - {0}' -f $x) 'Atencao' }; if ($mot.Count -gt 8) { & $add ('  ... e mais {0} (ver log)' -f ($mot.Count - 8)) } }
    & $add ''
    & $add ('Modo ......................: {0}{1}' -f $Snapshot.Modo, $(if ($Snapshot.SimulacaoGlobal) { ' (SIMULAÇÃO)' } elseif ($Snapshot.SimulacaoNaSessao) { ' (com etapa simulada)' } else { '' }))
    & $add ('Duração ...................: {0}' -f $Snapshot.Tempo.Duracao)
    & $add ''
    $r = $Snapshot.Metricas.Realizado; $s = $Snapshot.Metricas.Simulado
    & $add '                              REALIZADO      SIMULADO'
    & $add ('Arquivos removidos ........: {0,10:N0}    {1,10:N0}' -f $r.ArquivosRemovidos, $s.ArquivosRemovidos)
    & $add ('Tamanho dos removidos .....: {0,10}    {1,10}' -f (Get-TextoBytes $r.BytesArquivosRemovidos), (Get-TextoBytes $s.BytesArquivosRemovidos))
    & $add ('Perfis removidos ..........: {0,10:N0}    {1,10:N0}' -f $r.PerfisRemovidos, $s.PerfisRemovidos)
    & $add ('Contas locais removidas ...: {0,10:N0}    {1,10:N0}' -f $r.ContasLocaisRemovidas, $s.ContasLocaisRemovidas)
    & $add ('Backups verificados .......: {0,10:N0}    {1,10:N0} planejado(s)' -f $r.BackupsCriadosVerificados, $s.BackupsPlanejados)
    & $add ('Itens ignorados (limpeza) .: {0,10:N0}' -f $r.ArquivosIgnorados)
    & $add ('Alvos abortados / falha ...: {0,10:N0} / {1:N0}' -f $r.UsuariosAbortados, $r.UsuariosComFalha)
    & $add '(tamanho = soma dos arquivos removidos; a variação do espaço livre não é medida)'
    & $add ''
    foreach ($m in @($Snapshot.Modulos)) {
        $efeito = Get-TextoEfeitoModulo -Modulo $m   # 7.10 (F3); 7.11 (Q4); 7.12 (N3) — fonte única com o HTML
        & $add ('{0,-32}: {1} | {2}{3}{4}' -f $m.Modulo, $m.Status, $efeito, $(if ($m.DuracaoSegundos) { (' | {0:N1} s' -f $m.DuracaoSegundos) } else { '' }), $(if ($m.Resultado) { ' | ' + $m.Resultado } else { '' })) $(if ($m.Status -in @('FALHOU')) { 'Erro' } elseif ($m.Status -in @('PARCIAL', 'BLOQUEADO', 'PENDENTE REINICIALIZAÇÃO', 'IGNORADO')) { 'Atencao' } else { 'Normal' })
        if ($m.ProximoPasso) { & $add ('{0,-32}  -> {1}' -f '', $m.ProximoPasso) }
    }
    $planos = @(Get-PlanosUnicosRelatorio -Planos @($Snapshot.Planos))
    if ($planos.Count) {
        & $add ''
        & $add ('Políticas de perfis: {0} etapa(s) nesta sessão' -f $planos.Count)
        foreach ($p in $planos) {
            $it = @($p.Itens)
            $rem = @($it | Where-Object { $_.Acao -eq 'Removido' }).Count; $simc = @($it | Where-Object { $_.Acao -eq 'Simulado' }).Count
            # 7.10.1 (M2) — falha e erro do executor contados À PARTE (antes entravam em "preservado(s)/não executado(s)")
            $fal = @($it | Where-Object { "$($_.Acao)" -like 'Falha*' -or ("$($_.Acao)" -like 'Erro*' -and "$($_.Acao)" -notlike '*simulação*') -or "$($_.Acao)" -like 'Não removido*' -or "$($_.Acao)" -like 'Ausente (efeito*' }).Count
            $ja = @($it | Where-Object { "$($_.Acao)" -eq 'Já ausente' }).Count   # 7.11 (Q4) — nunca "removido" nem "preservado"
            $pres = $it.Count - $rem - $ja - $simc - $fal
            & $add ('  [{0}] {1} · {2} · AD {3}: {4} alvo(s) — {5} removido(s), {9} já ausente(s), {6} simulado(s), {7} com falha/erro, {8} preservado(s)/não executado(s)' -f $p.OperationId, $p.Natureza, $p.Escopo, $p.StatusConsultaAD, $it.Count, $rem, $simc, $fal, $pres, $ja) $(if ($fal) { 'Atencao' } else { 'Normal' })
        }
    }
    # 7.9 — seleção sem backup: uma linha por sessão (o detalhe por alvo está no JSON/HTML)
    foreach ($x in @(if ($Snapshot.PSObject.Properties['Selecao']) { @($Snapshot.Selecao) })) {
        $c = $x.Contadores
        & $add ''
        & $add ('Seleção sem backup (regra v{0}) [{1}] {2}: {3} listado(s), {4} omitido(s), {5} elegível(is), {6} pré-selecionado(s), {7} escolhido(s) — confirmação {8}' -f $x.VersaoRegra, $(if ($x.OperationId) { $x.OperationId } else { $x.OperationIdAvaliacao }), $x.Natureza, $c.Visiveis, $c.Omitidos, $c.Elegiveis, @($x.PreSelecao).Count, @($x.SelecaoFinal).Count, $x.Confirmacao)
        # 7.11.1 (D3) — já ausentes (sem efeito novo) à parte, só quando houver; snapshot antigo sem o contador: nada muda
        $jaS = if ($c -and $c.PSObject.Properties['JaAusentes']) { [int]$c.JaAusentes } else { 0 }
        & $add ('  SEM BACKUP · só o perfil local · removidos {0}, simulados {1}, abortados {2}, falhas {3}{5} · consulta AD: {4}' -f $c.Removidos, $c.Simulados, $c.Abortados, $c.Falhas, $x.StatusConsultaAD, $(if ($jaS) { ', já ausentes {0}' -f $jaS } else { '' })) $(if ($c.Falhas -or $c.Abortados) { 'Atencao' } else { 'Normal' })
    }
    foreach ($b in @($Snapshot.Backups)) {
        & $add ('Backup verificado: {0} -> {1} ({2} arquivo(s); manifesto SHA-256 {3})' -f $b.Conta, $b.Destino, $b.Arquivos, $b.HashManifesto)
        & $add '  Limites: ACLs não copiadas; links não seguidos; restauração NÃO testada nesta execução.'
    }
    $err = @($Snapshot.Erros); $avi = @($Snapshot.Avisos)
    if ($err.Count -or $avi.Count) {
        & $add ''
        & $add ('Erros: {0} · Avisos: {1} (primeiros abaixo; todos no log)' -f $err.Count, $avi.Count) $(if ($err.Count) { 'Erro' } else { 'Atencao' })
        foreach ($x in ($err | Select-Object -First $MaxMensagens)) { & $add ('  [ERRO]  {0}' -f $x) 'Erro' }
        foreach ($x in ($avi | Select-Object -First $MaxMensagens)) { & $add ('  [AVISO] {0}' -f $x) 'Atencao' }
    }
    & $add ''
    & $add ('Início ....................: {0}' -f ([datetime]$Snapshot.Tempo.InicioCivil).ToString('dd/MM/yyyy HH:mm:ss'))
    & $add ('Término ...................: {0}' -f ([datetime]$Snapshot.Tempo.TerminoCivil).ToString('dd/MM/yyyy HH:mm:ss'))
    & $add ('RunId .....................: {0}' -f $Snapshot.RunId)
    & $add ('Versão ....................: {0}' -f $Snapshot.Versao)
    & $add ('Log .......................: {0}' -f $Snapshot.Artefatos.Log)
    foreach ($p in @($Publicacoes)) {
        # 7.10 — caminho COMPLETO também na falha (destino pretendido, DEPOIS do "FALHOU — motivo" de sempre) e o SHA-256 do publicado
        # 7.12 (R6) — sem o SHA-256 do publicado a integridade NÃO foi verificada: nunca "conferido"
        $txt = switch ($p.Estado) { 'Publicado' { $(if ($p.Sha256) { 'publicado e conferido (SHA-256 {0})' -f $p.Sha256 } else { 'publicado — integridade NÃO verificada (SHA-256 indisponível)' }) } 'Falhou' { 'FALHOU — ' + $p.Motivo + $(if ($p.Caminho) { ' — destino ' + $p.Caminho } else { '' }) } default { 'não solicitado' } }
        $rot = ('Relatório {0} ' -f $p.Artefato).PadRight(26, '.')
        & $add ('{0}: {1}{2}' -f $rot, $(if ($p.Estado -eq 'Publicado') { $p.Caminho + ' — ' } else { '' }), $txt) $(if ($p.Estado -eq 'Falhou' -or ($p.Estado -eq 'Publicado' -and -not $p.Sha256)) { 'Atencao' } else { 'Normal' })
    }
    & $add '=============================================================================='
    return @($L)
}

# 7.11 — dois filtros combinados (grupo de atenção e NATUREZA real/simulada/leitura, lida da célula de resultado) e a
# impressão abre os <details> fechados ANTES e os fecha de novo DEPOIS (afterprint): a tela volta como estava
# 7.12 (N4) — ATENÇÃO é dimensão INDEPENDENTE: o filtro "Exigem atenção" lê data-atencao (valor fixo da projeção central),
# combinada com a natureza e com a BUSCA (nome, SID, caminho); o contador diz as linhas visíveis e, com as duas tabelas, a
# quebra políticas · seleção (tbody data-tabela). Sem JavaScript: tudo visível, filtros e busca ocultos.
$Script:ScriptRelatorioHtml = @'
(function(){var b=document.querySelectorAll('[data-filtro]'),q=document.querySelectorAll('[data-filtro-natureza]'),s=document.getElementById('busca-alvos'),k='todos',z='todas',t='',ab=[];document.documentElement.className+=' js';
function at(r,a){var c=r.querySelector('['+a+']');return c?c.getAttribute(a):''}
function ap(){var n=0,p=0,e=0,r=document.querySelectorAll('tr[data-grupo]');for(var j=0;j<r.length;j++){var x=r[j],v=(k==='todos'||(k==='atencao'?at(x,'data-atencao')==='sim':x.getAttribute('data-grupo')===k))&&(z==='todas'||at(x,'data-natureza')===z)&&(t===''||(x.textContent||'').toLowerCase().indexOf(t)>=0);x.hidden=!v;if(v){n++;if(x.parentNode&&x.parentNode.getAttribute&&x.parentNode.getAttribute('data-tabela')==='selecao'){e++}else{p++}}}
var c=document.getElementById('contagem-alvos');if(c)c.textContent=n+' alvo(s) visível(is)'+(e?' — políticas: '+p+' · seleção: '+e:'')}
function mk(l,btn){for(var i=0;i<l.length;i++){l[i].setAttribute('aria-pressed',l[i]===btn?'true':'false')}}
for(var i=0;i<b.length;i++){b[i].addEventListener('click',function(){k=this.getAttribute('data-filtro');mk(b,this);ap()})}
for(var i=0;i<q.length;i++){q[i].addEventListener('click',function(){z=this.getAttribute('data-filtro-natureza');mk(q,this);ap()})}
if(s){s.addEventListener('input',function(){t=(this.value||'').replace(/^\s+|\s+$/g,'').toLowerCase();ap()})}
window.addEventListener('beforeprint',function(){var d=document.querySelectorAll('details');ab=[];for(var x=0;x<d.length;x++){if(!d[x].open){ab.push(d[x]);d[x].open=true}}});
window.addEventListener('afterprint',function(){for(var x=0;x<ab.length;x++){ab[x].open=false}ab=[]})})();
'@

function Get-TextoPresencaRelatorio {
    <# PURA (7.9): presença no AD de um alvo da seleção para o relatório (estado, código, fonte, cobertura, idade da prova). #>
    param($Presenca)
    if (-not $Presenca) { return 'não avaliada' }
    $partes = @(('{0} [{1}]' -f $Presenca.Estado, $Presenca.Codigo))
    if ($Presenca.Fonte) { $partes += ('fonte: {0}' -f $Presenca.Fonte) }
    if ($Presenca.Cobertura) { $partes += ('cobertura: {0}' -f $Presenca.Cobertura) }
    if ($null -ne $Presenca.IdadeSeg) { $partes += ('idade da prova: {0} s' -f $Presenca.IdadeSeg) }
    if ($Presenca.Servidor) { $partes += ('servidor: {0}' -f $Presenca.Servidor) }
    # 7.10 (F2) — a prova: réplicas graváveis esperadas × que responderam, falhas e justificativa
    if ($Presenca.PSObject.Properties['Esperados'] -and @($Presenca.Esperados).Count) {
        $partes += ('réplicas graváveis: {0}/{1} responderam' -f @($Presenca.Respondentes).Count, @($Presenca.Esperados).Count)
        if (@($Presenca.Falhas).Count) { $partes += ('falhas: {0}' -f (@($Presenca.Falhas) -join '; ')) }
    }
    if ($Presenca.PSObject.Properties['Justificativa'] -and $Presenca.Justificativa) { $partes += ('prova: {0}' -f $Presenca.Justificativa) }
    return ($partes -join ' · ')
}

function ConvertTo-SecaoHtmlSelecao {
    <#
      PURA (7.9): seção HTML da SELEÇÃO SEM BACKUP a partir do snapshot — por
      sessão: critério exato e versão, referência UTC e limites, natureza
      (leitura, simulada ou real), autorização, consulta ao AD, confirmação e
      OperationId; reconciliação inventário -> omitidos -> listados ->
      bloqueados -> elegíveis -> pré-seleção -> escolha final -> resultado; e
      uma linha por alvo (SID, caminho, dias, presença, fonte, cobertura,
      idade, escolha, revalidação, efeito e pós-condição). Backup dispensado
      pela regra, em texto. TUDO escapado.
      7.12 (N4) — a célula de resultado leva data-atencao (sim/nao, da projeção
      central) e o corpo da tabela data-tabela="selecao" (filtros e busca valem
      nas duas tabelas); a pós-condição em texto diz "desconhecido" para a fonte
      que não pôde ser lida e inclui a chave .bak (Get-TextoPosCondicaoPerfil).
    #>
    param([object[]]$Selecoes = @())
    $e = { param($v) ConvertTo-TextoHtml $v }
    $sb = New-Object System.Text.StringBuilder
    $w = { param([string]$t) [void]$sb.Append($t) }
    & $w '<h2>Seleção de perfis SEM BACKUP</h2>'
    & $w '<p class="meta">Regra da seleção interativa (opções 5 e 13): uso local há 364 dias ou mais, OU há 270 dias ou mais com a conta comprovadamente fora do AD. Remove só o perfil local; nenhuma conta local ou do AD é removida. <strong>Backup: dispensado pela regra (nenhum backup criado).</strong></p>'
    $n = 0
    foreach ($x in @($Selecoes)) {
        $n++
        $c = $x.Contadores
        $pre = @($x.PreSelecao); $fin = @($x.SelecaoFinal)
        & $w ('<h3>Sessão {0} — {1}</h3>' -f $n, (& $e $(switch ("$($x.Natureza)") { 'Real' { 'execução REAL' } 'Simulada' { 'SIMULAÇÃO (nada alterado)' } default { 'somente avaliação' } })))
        & $w '<dl class="fatos">'
        $fatos = @(
            , @(('Critério (regra v{0})' -f $x.VersaoRegra), $x.Criterio)
            , @('Referência UTC', $x.ReferenciaUtc)
            , @('Limites (364 / 270 dias)', $(if ($x.Limites) { '{0} / {1}' -f $x.Limites.Local364Utc, $x.Limites.Local270Utc } else { 'referência temporal NÃO vigente — nenhuma idade comprovada' }))
            , @('Autorização', $(if ($x.Autorizada) { 'concedida' } else { 'BLOQUEADA — ' + (@($x.MotivosAutorizacao) -join ' / ') }))
            , @('Consulta ao AD', $x.StatusConsultaAD)
            , @('Confirmação', $x.Confirmacao)
            , @('Operação (execução / avaliação)', ('{0} / {1}' -f $(if ($x.OperationId) { $x.OperationId } else { '—' }), $(if ($x.OperationIdAvaliacao) { $x.OperationIdAvaliacao } else { '—' })))
            , @('Origem', $x.Origem)
        )
        foreach ($par in $fatos) { & $w ('<div><dt>{0}</dt><dd>{1}</dd></div>' -f (& $e $par[0]), $(if ("$($par[1])") { & $e $par[1] } else { '<span class="meta">não informado</span>' })) }
        & $w '</dl>'
        $inv = $x.Inventario
        & $w '<div class="rolagem"><table><thead><tr><th scope="col">Reconciliação</th><th scope="col" class="num">Quantidade</th><th scope="col">Observação</th></tr></thead><tbody>'
        $rec = @(
            , @('Inventário: perfis no provedor / ProfileList / pastas', $(if ($inv) { '{0} / {1} / {2}' -f $inv.Perfis, $inv.EntradasProfileList, $inv.Pastas } else { '—' }), $(if ($inv -and -not $inv.Completo) { 'INCOMPLETO: ' + (@($inv.Motivos) -join ' · ') } else { 'fontes reconciliadas' }))
            , @('Omitidos (administradores / serviços / sistema)', ('{0} ({1} / {2} / {3})' -f $c.Omitidos, $c.OmitidosAdministrador, $c.OmitidosServico, $c.OmitidosSistema), 'nunca selecionáveis; contados, não listados')
            , @('Listados', $c.Visiveis, ('inclui {0} pasta(s) órfã(s) e {1} inconsistência(s) do inventário, sempre bloqueadas' -f $c.PastasOrfas, $c.Inconsistentes))
            , @('Bloqueados / indeterminados / preservados', ('{0} / {1} / {2}' -f $c.Bloqueados, $c.Indeterminados, $c.Preservados), 'visíveis com o motivo; sem liberação manual')
            , @('Elegíveis (364 dias / 270 dias fora do AD)', ('{0} ({1} / {2})' -f $c.Elegiveis, $c.Ramo364, $c.Ramo270ForaAD), $(if ($c.NaoAutorizados) { '{0} não autorizado(s)' -f $c.NaoAutorizados } else { '' }))
            , @('Pré-selecionados', $pre.Count, 'pré-seleção = elegível autorizado; nunca executa sozinha')
            , @('Escolha final do operador', $fin.Count, $(if ($fin.Count -ne $pre.Count) { 'difere da pré-seleção' } else { '' }))
            , @('Removidos / simulados / abortados / falhas', ('{0} / {1} / {2} / {3}' -f $c.Removidos, $c.Simulados, $c.Abortados, $c.Falhas), 'efeitos confirmados pela pós-condição; simulação à parte')
        )
        foreach ($r in $rec) { & $w ('<tr><td>{0}</td><td class="num">{1}</td><td>{2}</td></tr>' -f (& $e $r[0]), (& $e $r[1]), (& $e $r[2])) }
        & $w '</tbody></table></div>'
        $alvos = @($x.Alvos)
        if ($alvos.Count) {
            & $w '<div class="rolagem"><table><thead><tr><th scope="col">Perfil</th><th scope="col">Uso local</th><th scope="col">Presença no AD</th><th scope="col">Decisão e escolha</th><th scope="col">Revalidação e resultado</th></tr></thead><tbody data-tabela="selecao">'
            foreach ($a in $alvos) {
                $pjA = Get-ProjecaoAlvoExclusao -Item $a   # 7.11 — uma projeção por linha (grupo e natureza)
                $pc = $a.PosCondicao
                $pcTxt = Get-TextoPosCondicaoPerfil -PosCondicao $pc   # 7.12 — "desconhecido" e .bak
                # 7.10 — data-grupo: os filtros acessíveis da tabela das políticas valem também aqui (valor fixo, nunca texto do alvo)
                & $w ('<tr data-grupo="{6}"><td>{0}<div class="meta">{1} · {2}</div><details><summary>Identidade</summary><div class="mono">SID {3}</div><div class="mono">{4}</div><div class="meta">inventário: {5}</div></details></td>' -f (& $e $a.Nome), (& $e $a.Tipo), (& $e $a.Autoridade), (& $e $a.SID), (& $e $a.Caminho), (& $e $a.Inventario), $pjA.Grupo)
                & $w ('<td>{0}<div class="meta">{1} · {2}</div></td><td>{3}</td>' -f (& $e $(if ($null -ne $a.DiasSemUsoLocal) { '{0} dia(s)' -f [Math]::Floor([double]$a.DiasSemUsoLocal) } else { 'sem prova' })), (& $e $a.UltimoUsoLocalUtc), (& $e $a.FonteLocal), (& $e (Get-TextoPresencaRelatorio $a.PresencaAD)))
                & $w ('<td>{0}<div class="meta">{1}{2}</div>{3}</td>' -f (& $e $a.Estado), (& $e $(if ($a.Ramo) { 'critério ' + $a.Ramo } else { 'fora dos critérios' })), (& $e $(if ($a.EscolhaOperador) { ' · ' + $a.EscolhaOperador } elseif ($a.PreSelecionado) { ' · pré-selecionado' } else { '' })),
                    $(if (@($a.Motivos).Count) { '<details><summary>Motivos</summary><ul>' + ((@($a.Motivos) | ForEach-Object { '<li>' + (& $e $_) + '</li>' }) -join '') + '</ul></details>' } else { '' }))
                # 7.10 (F3) — etapas tipadas do executor (revalidação, backup, efeito, pós-condição) e os motivos de cada etapa
                $rx = if ($a.PSObject.Properties['ResultadoExecucao']) { $a.ResultadoExecucao } else { $null }
                $etTxt = if ($rx) { ConvertTo-TextoEtapasExclusao $rx } else { '' }
                $etMot = @(Get-MotivosEtapasExclusao $rx)
                & $w ('<td data-natureza="{6}" data-atencao="{7}">{0}<div class="meta">{1}{2}</div>{3}{4}{5}</td></tr>' -f (& $e $(if ($a.Acao -and "$($a.Acao)" -ne 'nenhuma') { $a.Acao } else { 'não executado' })), (& $e $(if ($a.Revalidacao) { 'revalidação ' + $a.Revalidacao } else { '' })), (& $e ' · backup: nenhum (regra)'), $(if ($pcTxt) { '<div class="meta">' + (& $e $pcTxt) + '</div>' } else { '' }),
                    $(if ($etTxt) { '<div class="meta">Etapas: ' + (& $e $etTxt) + '</div>' } else { '' }), $(if ($etMot.Count) { '<details><summary>Motivos das etapas</summary><ul>' + (($etMot | ForEach-Object { '<li>' + (& $e $_) + '</li>' }) -join '') + '</ul></details>' } else { '' }),
                    "$($pjA.Natureza)".ToLowerInvariant(), $(if ($pjA.Atencao) { 'sim' } else { 'nao' }))
            }
            & $w '</tbody></table></div>'
        }
    }
    return $sb.ToString()
}

function Get-PendenciasRelatorio {
    <# PURA: motivos e próximos passos em uma lista de leitura, sem repetir
       a mesma mensagem. A evidência original continua no snapshot e no log. #>
    param($Snapshot, [object[]]$Publicacoes = @())
    $lista = New-Object System.Collections.ArrayList
    $vistos = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
    $add = { param($Texto) $t = "$Texto".Trim(); if ($t -and $vistos.Add($t)) { [void]$lista.Add($t) } }
    foreach ($t in @($Snapshot.Resultado.Motivos)) { & $add $t }
    $nAt = 0
    foreach ($pl in @(Get-PlanosUnicosRelatorio -Planos @($Snapshot.Planos))) {
        foreach ($i in @($pl.Itens)) {
            if (-not $i) { continue }
            $pj = if ($i.PSObject.Properties['Projecao'] -and $i.Projecao -and $i.Projecao.PSObject.Properties['Atencao']) { $i.Projecao } else { Get-ProjecaoAlvoExclusao -Item $i }
            if ($pj.Atencao) { $nAt++ }
        }
    }
    if ($nAt) { & $add ('{0} alvo(s) exigem atenção — use o filtro "Exigem atenção" em Detalhes por alvo.' -f $nAt) }
    $ef = if ($Snapshot.Metricas.PSObject.Properties['Efeitos']) { $Snapshot.Metricas.Efeitos } else { $null }
    if ($ef -and [int]$ef.Desconhecidos -gt 0) { & $add ('{0} alvo(s) com efeito ou pós-condição NÃO confirmados — confira as etapas por alvo e o log.' -f [int]$ef.Desconhecidos) }
    foreach ($m in @($Snapshot.Modulos)) {
        if ($m.PSObject.Properties['ProximoPasso'] -and "$($m.ProximoPasso)") { & $add ('{0}: {1}' -f $m.Modulo, $m.ProximoPasso) }
    }
    foreach ($p in @($Publicacoes | Where-Object { $_ -and "$($_.Artefato)" -ne 'HTML' })) {
        if ($p.Estado -eq 'Falhou') { & $add ('Relatório {0}: FALHOU — {1}' -f $p.Artefato, $p.Motivo) }
        elseif ($p.Estado -eq 'Publicado' -and -not $p.Sha256) { & $add ('Relatório {0}: publicado sem integridade verificada (SHA-256 indisponível).' -f $p.Artefato) }
    }
    return @($lista)
}

function Write-HtmlReport {
    <#
      EFEITO (arquivo; 7.8): publica o relatório HTML LOCAL a partir do SNAPSHOT
      (nunca reexecuta a manutenção): grava "<arquivo>.tmp", relê e confere
      (RunId, fechamento do documento, tamanho), move para o nome final e confere
      de novo. Falha => o .tmp é removido, JSON e log ficam intactos e a falha é
      registrada (Register-Publicacao 'Falhou'); "publicado" só com o arquivo
      confirmado. Não altera status nem código de saída.
      7.12 (R6) — o arquivo final é conferido pelo SHA-256 contra o .tmp
      gravado (Get-ConferenciaPublicacao): diferente => falha; hash
      indisponível => publicado com o hash NULO explícito e "integridade NÃO
      verificada" (antes: "publicado e conferido" sem hash).
    #>
    param([Parameter(Mandatory = $true)]$Snapshot, [object[]]$Publicacoes = @())
    if (-not $Script:Estado.LogFile) { Register-Publicacao -Artefato 'HTML' -Estado 'Falhou' -Motivo 'sem pasta de log segura'; Write-Log 'Relatório HTML NÃO gerado: não há pasta de log segura.' 'AVISO'; return }
    $arquivo = Join-Path (Split-Path $Script:Estado.LogFile -Parent) ('Manutencao_Windows_{0}.html' -f $Script:Estado.RunId)
    $tmp = "$arquivo.tmp"; $etapa = 'geração'
    try {
        $html = ConvertTo-RelatorioHtml -Snapshot $Snapshot -Publicacoes @($Publicacoes)
        $etapa = 'gravação do arquivo temporário'
        [IO.File]::WriteAllText($tmp, $html, (New-Object Text.UTF8Encoding($false)))
        $etapa = 'validação do arquivo temporário'
        $relido = [IO.File]::ReadAllText($tmp)
        if ($relido.Length -ne $html.Length -or $relido.IndexOf($Script:Estado.RunId, [StringComparison]::Ordinal) -lt 0 -or -not $relido.TrimEnd().EndsWith('</html>')) { throw 'conteúdo relido não confere' }
        $hashTmp = Get-HashArquivo -Caminho $tmp   # 7.12 (R6) — o que foi gravado, antes de mover
        $etapa = 'publicação'
        if (Test-Path -LiteralPath $arquivo) { $ex = Get-Item -LiteralPath $arquivo -Force -ErrorAction Stop; if ($ex.PSIsContainer -or (Test-EhReparsePoint $ex)) { throw "o destino '$arquivo' existe e é diretório ou link" } }
        Move-Item -LiteralPath $tmp -Destination $arquivo -Force -ErrorAction Stop
        $final = Get-Item -LiteralPath $arquivo -Force -ErrorAction Stop
        if ($final.PSIsContainer -or (Test-EhReparsePoint $final) -or $final.Length -le 0) { throw 'o relatório publicado não é um arquivo comum' }
        $conf = Get-ConferenciaPublicacao -HashEsperado $hashTmp -Caminho $arquivo
        if ($conf.Divergente) { throw $conf.Motivo }
        Register-Publicacao -Artefato 'HTML' -Caminho $arquivo -Estado 'Publicado' -Sha256 $conf.Sha256 -Motivo $conf.Motivo
        if ($conf.Conferido) { Write-Log ("Relatório HTML publicado: {0} (SHA-256 {1})" -f $arquivo, $conf.Sha256) 'OK' }
        else { Write-Log ("Relatório HTML publicado: {0} — {1}" -f $arquivo, $conf.Motivo) 'AVISO' }
    } catch {
        $msg = "{0}: {1}" -f $etapa, (Get-ErroDescricao $_)
        try { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction Stop } } catch { <# temporário do HTML não removido: a falha é registrada logo abaixo #> }
        Register-Publicacao -Artefato 'HTML' -Caminho $arquivo -Estado 'Falhou' -Motivo $msg
        Write-Log ("Relatório HTML NÃO publicado ({0}). O relatório JSON e o log não foram afetados." -f $msg) 'AVISO'
    }
}
