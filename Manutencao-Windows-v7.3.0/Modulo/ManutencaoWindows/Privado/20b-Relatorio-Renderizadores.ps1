# Manutenção Windows Unificada — módulo ManutencaoWindows
# 20b-Relatorio-Renderizadores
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
            , @('Elegíveis (364 dias / 270 dias fora do AD)', ('{0} ({1} / {2})' -f $c.Elegiveis, $c.Ramo364, $c.Ramo270ForaAD), $(if ($c.NaoAutorizados) { '{0} sem consentimento' -f $c.NaoAutorizados } else { '' }))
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
    #>
    param([Parameter(Mandatory = $true)]$Snapshot, [object[]]$Publicacoes = @())
    $e = { param($v) ConvertTo-TextoHtml $v }
    # o navegador normaliza CRLF -> LF antes de calcular o hash do script (CSP): hash e documento usam o MESMO texto LF
    $script = $Script:ScriptRelatorioHtml -replace "`r`n", "`n"
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hashScript = [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($script))) } finally { $sha.Dispose() }
    $st = Get-RotuloStatusRelatorio $Snapshot.Resultado.Status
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
@media(max-width:640px){main{margin:0;border:0;padding:16px}h1{font-size:23px}dl.fatos{grid-template-columns:1fr}.filtros input{width:100%}.mono{overflow-wrap:anywhere}}
@media print{:root{color-scheme:light;--bg:#fff;--paper:#fff;--text:#111;--muted:#111;--rule:#777;--control:#555;--accent:#111;--ok:#111;--warn:#111;--bad:#111;--tag:#fff}body{background:#fff;color:#111;font-size:10pt}main{max-width:none;margin:0;padding:0;border:0}.filtros,.atalhos{display:none!important}tr[data-grupo]{display:table-row!important}thead{display:table-header-group}
details{display:block}details>*{display:block}.ok,.warn,.bad,.meta,footer{color:#111!important}.atencao{background:#f2f2f2}h2{break-after:avoid}tr{break-inside:avoid}@page{size:A4;margin:15mm}}
</style>
</head>
<body>
<main>
'@
    # ---- cabeçalho, resultado, motivos ----
    $modoTxt = '{0}{1}' -f $Snapshot.Modo, $(if ($Snapshot.SimulacaoGlobal) { ' (SIMULAÇÃO)' } elseif ($Snapshot.SimulacaoNaSessao) { ' (com etapa simulada)' } else { '' })
    $ctx = $Snapshot.Contexto
    # 7.12 — o cabeçalho abre com resultado, código, modo, duração e as contas da sessão e de execução (os fatos completos vêm abaixo)
    & $w ('<header id="resumo"><div><h1>Relatório de manutenção</h1><div class="meta">{0} · {1} · execução <span class="mono">{2}</span></div><div class="meta">Modo: {3} · Duração: {4} ({7} s, relógio monotônico)</div><div class="meta">Conta da sessão: {5}</div><div class="meta">Conta de execução: {6}</div></div>' -f (& $e $Snapshot.Contexto.Computador), (& $e ([datetime]$Snapshot.Tempo.InicioCivil).ToString('dd/MM/yyyy HH:mm')), (& $e $Snapshot.RunId),
        (& $e $modoTxt), (& $e $Snapshot.Tempo.Duracao), $(if ("$($ctx.ContaSessao)") { & $e $ctx.ContaSessao } else { 'não informada' }), $(if ("$($ctx.ContaExecucao)") { & $e $ctx.ContaExecucao } else { 'não informada' }), (& $e $Snapshot.Tempo.DuracaoSegundos))
    & $w ('<div><span class="badge {0}">{1} {2}</span><div class="meta">Código de saída: {3}</div><div class="meta">Reinício pendente: {4}</div></div></header>' -f $st.Classe, (& $e $st.Marcador), (& $e $st.Texto), (& $e $Snapshot.Resultado.CodigoSaida),
        $(if ($Snapshot.Resultado.ReinicioPendente) { 'SIM — ' + (& $e (@($Snapshot.Resultado.ReinicioPendenteModulos) -join ', ')) } else { 'não' }))
    & $w '<nav class="atalhos" aria-label="Seções do relatório"><a href="#resumo">Resumo</a><a href="#pendencias">Pendências</a><a href="#resultados">Resultados</a><a href="#historico">Histórico</a><a href="#alvos">Alvos</a><a href="#artefatos">Arquivos e evidências</a></nav>'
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
    # ---- 7.12: pendências e próximos passos ANTES do detalhe (atenção e efeitos pela projeção central; passos dos módulos) ----
    $pend = @(Get-PendenciasRelatorio -Snapshot $Snapshot -Publicacoes $Publicacoes)
    & $w '<section id="pendencias"><h2>Pendências e próximos passos</h2>'
    if ($pend.Count) { & $w '<ul class="pendencias">'; foreach ($x in $pend) { & $w ('<li>{0}</li>' -f (& $e $x)) }; & $w '</ul>' }
    else { & $w '<p class="meta">Nenhuma pendência registrada nesta execução.</p>' }
    & $w '</section>'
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
    # ---- operações / etapas ----
    & $w '<h2 id="historico">Histórico das etapas</h2>'
    $ops = @(Get-PlanosUnicosRelatorio -Planos @($Snapshot.Operacoes))
    if ($ops.Count) {
        & $w '<div class="rolagem"><table><thead><tr><th scope="col">Operação</th><th scope="col">Natureza</th><th scope="col">Etapa</th><th scope="col" class="num">Itens</th><th scope="col" class="num">Duração</th><th scope="col">Resultado</th></tr></thead><tbody>'
        foreach ($o in $ops) { & $w ('<tr><td class="mono">{0}</td><td>{1}</td><td>{2}</td><td class="num">{3}</td><td class="num">{4:N1} s</td><td>{5}</td></tr>' -f (& $e $o.OperationId), (& $e $o.Natureza), (& $e ('{0} — {1}' -f $o.Tipo, $o.Rotulo)), (& $e $o.Itens), [double]$o.DuracaoSegundos, (& $e $o.Resultado)) }
        & $w '</tbody></table></div>'
    }
    else { & $w '<p class="meta">Nenhuma etapa registrada nesta sessão.</p>' }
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
        foreach ($a in $alvos) {
            $i = $a.Item
            # 7.11 — UMA projeção por linha: a do snapshot (esquema 5) ou calculada agora; grupo e natureza vêm dela
            $pj = if ($i.PSObject.Properties['Projecao'] -and $i.Projecao -and $i.Projecao.PSObject.Properties['Grupo']) { $i.Projecao } else { Get-ProjecaoAlvoExclusao -Item $i }
            $g = "$($pj.Grupo)"
            & $w ('<tr data-grupo="{0}"><td>{1}<div class="meta">{2} · {3}</div><details><summary>Detalhes</summary><div class="mono">SID {4}</div><div class="mono">{5}</div><div class="meta">Etapa {6}</div></details></td>' -f $g, (& $e $i.Nome), (& $e $(if ($i.SemPerfil) { 'conta local sem perfil' } else { $i.Tipo })), (& $e $(if ($i.UltimoUsoLocalUtc) { 'uso local ' + $i.UltimoUsoLocalUtc } else { 'uso local sem prova' })), (& $e $i.SID), (& $e $i.Caminho), (& $e $a.Plano))
            # 7.10 (F3) — etapas tipadas do executor e os motivos de cada etapa
            $rx = if ($i.PSObject.Properties['ResultadoExecucao']) { $i.ResultadoExecucao } else { $null }
            $etMot = @(Get-MotivosEtapasExclusao $rx)
            & $w ('<td>{0}<div class="meta">{1}</div></td><td>{2}</td><td data-natureza="{7}" data-atencao="{8}">{3}{4}{5}{6}</td></tr>' -f (& $e $i.Estado), (& $e $(if ($i.RegraRotulo) { $i.RegraRotulo } else { $i.Regra })), (& $e $(if ($i.BackupResultado) { $i.BackupResultado } else { $i.Backup })), (& $e (Get-TextoResultadoAlvo $i)),
                $(if ($rx) { '<div class="meta">Etapas: ' + (& $e (ConvertTo-TextoEtapasExclusao $rx)) + '</div>' } else { '' }),
                $(if (@($i.Motivos).Count) { '<details><summary>Motivos</summary><ul>' + ((@($i.Motivos) | ForEach-Object { '<li>' + (& $e $_) + '</li>' }) -join '') + '</ul></details>' } else { '' }),
                $(if ($etMot.Count) { '<details><summary>Motivos das etapas</summary><ul>' + (($etMot | ForEach-Object { '<li>' + (& $e $_) + '</li>' }) -join '') + '</ul></details>' } else { '' }),
                "$($pj.Natureza)".ToLowerInvariant(), $(if ($pj.Atencao) { 'sim' } else { 'nao' }))   # 7.12 (N4) — atenção, valor fixo da projeção
        }
        & $w '</tbody></table></div>'
    }
    # ---- 7.9: seleção de perfis SEM BACKUP ----
    $sels = @(if ($Snapshot.PSObject.Properties['Selecao']) { @($Snapshot.Selecao) })
    if ($sels.Count) { & $w (ConvertTo-SecaoHtmlSelecao -Selecoes $sels) }
    # ---- backups ----
    $bks = @($Snapshot.Backups)
    if ($bks.Count) {
        & $w '<h2>Backups verificados</h2><div class="rolagem"><table><thead><tr><th scope="col">Conta</th><th scope="col">Destino</th><th scope="col" class="num">Arquivos</th><th scope="col">Manifesto (SHA-256)</th><th scope="col">Limites</th></tr></thead><tbody>'
        foreach ($b in $bks) { & $w ('<tr><td>{0}</td><td class="mono">{1}</td><td class="num">{2}</td><td class="mono">{3}<br>{4}</td><td>{5}</td></tr>' -f (& $e $b.Conta), (& $e $b.Destino), (& $e $b.Arquivos), (& $e $b.Manifesto), (& $e $b.HashManifesto), (& $e ((@($b.Limites) + @('restauração NÃO testada nesta execução')) -join '; '))) }
        & $w '</tbody></table></div>'
    }
    # ---- erros e avisos ----
    $err = @($Snapshot.Erros); $avi = @($Snapshot.Avisos)
    & $w ('<h2>Erros e avisos</h2><p class="meta">{0} erro(s), {1} aviso(s). Lista completa no log.</p>' -f $err.Count, $avi.Count)
    if ($err.Count -or $avi.Count) {
        & $w '<details open><summary>Mensagens</summary><ul>'
        foreach ($x in $err) { & $w ('<li><strong class="bad">[ERRO]</strong> {0}</li>' -f (& $e $x)) }
        foreach ($x in $avi) { & $w ('<li><strong class="warn">[AVISO]</strong> {0}</li>' -f (& $e $x)) }
        & $w '</ul></details>'
    }
    # ---- artefatos e privacidade ----
    & $w ('<h2 id="artefatos">Artefatos</h2><ul><li>Log: <span class="mono">{0}</span></li>' -f (& $e $Snapshot.Artefatos.Log))
    # 7.10 — envelope de publicações anteriores a este HTML (o JSON); a publicação DESTE arquivo fica no log e no console
    foreach ($p in @($Publicacoes | Where-Object { $_ -and "$($_.Artefato)" -ne 'HTML' })) {
        & $w ('<li>Relatório {0}: {1} <span class="mono">{2}</span>{3}</li>' -f (& $e $p.Artefato), $(if ($p.Estado -eq 'Publicado' -and $p.Sha256) { 'publicado e conferido —' } elseif ($p.Estado -eq 'Publicado') { '<strong class="warn">[NÃO VERIFICADO]</strong> publicado sem integridade verificada (SHA-256 indisponível) —' } elseif ($p.Estado -eq 'Falhou') { '<strong class="warn">[FALHOU]</strong> ' + (& $e $p.Motivo) + ' — destino' } else { (& $e $p.Estado) }), (& $e $p.Caminho), $(if ($p.Sha256) { ' <span class="meta">SHA-256 ' + (& $e $p.Sha256) + '</span>' } else { '' }))
    }
    & $w ('<li>Este relatório foi gerado a partir do snapshot fechado da execução {0} (esquema {1}); nenhuma consulta ao sistema foi feita para gerá-lo. A publicação deste HTML está no log e no resumo do console.</li></ul>' -f (& $e $Snapshot.RunId), (& $e $Snapshot.Esquema))
    $pv = $Snapshot.Privacidade
    & $w ('<footer><p><strong>Privacidade:</strong> {0} {1} {2}</p><p>Código SHA-256 {3} · {4} {5} · HTML autocontido, sem recursos externos e sem envio automático.</p></footer>' -f (& $e $pv.Conteudo), (& $e $pv.AcessoEsperado), (& $e $pv.Telemetria), (& $e $Snapshot.Codigo.ScriptHash), (& $e $Snapshot.Ferramenta), (& $e $Snapshot.Versao))
    & $w "</main>`n<script>"
    & $w $script
    & $w "</script>`n</body>`n</html>`n"
    return $sb.ToString()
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
        try { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction Stop } } catch { }
        Register-Publicacao -Artefato 'HTML' -Caminho $arquivo -Estado 'Falhou' -Motivo $msg
        Write-Log ("Relatório HTML NÃO publicado ({0}). O relatório JSON e o log não foram afetados." -f $msg) 'AVISO'
    }
}
