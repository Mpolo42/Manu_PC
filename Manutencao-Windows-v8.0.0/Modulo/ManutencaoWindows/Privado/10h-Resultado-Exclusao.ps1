# Manutenção Windows Unificada — módulo ManutencaoWindows
# 10h-Resultado-Exclusao
# 7.10.0 — resultado TIPADO por alvo e etapa da exclusão (F3); carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos
# testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 10h — RESULTADO DA EXCLUSÃO POR ALVO E ETAPA (puro)
# =============================================================================
#  O executor preenche, À MEDIDA que avança, um resultado por ETAPA (a hashtable
#  -Resultado, a mesma do chamador — continua válida se uma exceção interromper o
#  fluxo). Nada é inferido de contadores globais: etapa que não começou continua
#  NaoIniciada; exceção marca a etapa em andamento como Erro. O retorno booleano
#  de Remove-UserProfileControlled não muda (compatibilidade); o chamador compara
#  "-eq $true" e nunca converte um objeto em [bool].
#    Revalidacao  NaoIniciada | Aprovada | Reprovada | Erro
#    Backup       NaoSeAplica | NaoIniciada | Concluido | Falhou | Erro
#    Efeito       NaoIniciada | Concluido | Falhou | Simulado | Erro
#    PosCondicao  NaoIniciada | Confirmada | NaoConfirmada | NaoSeAplica | Erro
#    Acao         Nenhuma | Abortado | Falha | Removido | JaAusente | Simulado | Erro
#
#  7.12 (R2) — TRANSIÇÕES DO EXECUTOR (Remove-UserProfileControlled; cada passo relê o
#  estado NOVO, nunca reaproveita autorização ou leitura anterior):
#    Preparacao -> Revalidacao -> Backup -> Efeito -> PosCondicao
#    Revalidacao  Aprovada (segue) | Reprovada => Acao Abortado (nada destrutivo começou);
#                 perfil já ausente E ausência COMPLETA na leitura em três estados =>
#                 PosCondicao Confirmada, Acao JaAusente, Efeito continua NaoIniciada
#    Backup       7.3.4 — NaoSeAplica em todas as regras (nenhuma faz backup; a etapa
#                 continua no resultado por compatibilidade). Até a 7.3.3, só Local180:
#                 Concluido => nova Revalidacao COMPLETA | Falhou => Acao Falha
#    Efeito       guardas imediatamente antes de cada mutação: revalidação final,
#                 Assert-OperationAllowed com o tipo revalidado, conta local confirmada
#                 ausente (regras que a removem), última leitura do perfil comparada
#                 inteira, pasta LEGÍVEL e cadeia de reparse segura => Concluido |
#                 Falhou (Acao Falha) | Simulado (simulação, nada executado)
#    PosCondicao  leitura independente em três estados (Get-LeituraAusenciaPerfil):
#                 Confirmada (Acao Removido) | NaoConfirmada (Acao Falha, motivos por
#                 fonte) | NaoSeAplica (simulação)
#    exceção em qualquer passo => a etapa EM ANDAMENTO fica Erro, Acao Erro, e a exceção
#    segue para o chamador (o retorno booleano não muda; o chamador compara -eq $true)
#  7.12 — também aqui os textos do resultado e das etapas (Get-TextoResultadoAlvo, Get-TextoEfeitoParcial,
#  ConvertTo-TextoEtapasExclusao, Get-MotivosEtapasExclusao, movidos de 20b sem mudança) e da pós-condição
#  (Get-TextoPosCondicaoPerfil).
# =============================================================================

function New-ResultadoExclusaoAlvo {
    <# PURA (7.10, F3): resultado de UM alvo, com as etapas ainda não iniciadas. -Destino: a hashtable do chamador (preenchida no lugar). #>
    param([hashtable]$Destino = $null, [string]$Sid = '', [string]$Regra = '', [string]$Ramo = '', [bool]$Simulacao = $false, [bool]$ComBackup = $false)
    $r = if ($null -ne $Destino) { $Destino } else { @{} }
    $etapa = { param([string]$E) [pscustomobject][ordered]@{ Estado = $E; Motivos = (New-Object System.Collections.ArrayList) } }
    $r.Sid = $Sid; $r.Regra = $Regra; $r.Ramo = $Ramo; $r.Natureza = $(if ($Simulacao) { 'Simulada' } else { 'Real' })
    $r.Etapas = [ordered]@{ Revalidacao = (& $etapa 'NaoIniciada'); Backup = (& $etapa $(if ($ComBackup) { 'NaoIniciada' } else { 'NaoSeAplica' }))
                            Efeito = (& $etapa 'NaoIniciada'); PosCondicao = (& $etapa 'NaoIniciada') }
    $r.EtapaAtual = 'Preparacao'; $r.Acao = 'Nenhuma'; $r.Sucesso = $false; $r.Erro = $null
    return $r
}

function Set-EtapaExclusao {
    <# PURA (7.10, F3): grava estado e motivos de UMA etapa no resultado RECEBIDO (só ele muda) e, se dada, a ação resumida. #>
    param([hashtable]$Resultado, [string]$Etapa, [string]$Estado, [object[]]$Motivos = @(), [string]$Acao = '')
    if ($null -eq $Resultado -or -not $Resultado.Contains('Etapas') -or -not $Resultado.Etapas.Contains($Etapa)) { return }
    $e = $Resultado.Etapas[$Etapa]; $e.Estado = $Estado
    foreach ($m in @($Motivos)) { if ("$m".Trim()) { [void]$e.Motivos.Add("$m") } }
    $Resultado.EtapaAtual = $Etapa
    if ($Acao) { $Resultado.Acao = $Acao }
}

function ConvertTo-ResumoResultadoExclusao {
    <# PURA (7.10, F3): resultado tipado -> objeto do relatório (listas como arrays; sem hashtables vivas). Sem resultado: $null. #>
    param($Resultado = $null)
    if (-not ($Resultado -is [System.Collections.IDictionary]) -or -not $Resultado.Contains('Etapas')) { return $null }
    $et = [ordered]@{}
    foreach ($k in @($Resultado.Etapas.Keys)) { $e = $Resultado.Etapas[$k]; $et[$k] = [pscustomobject][ordered]@{ Estado = "$($e.Estado)"; Motivos = @(@($e.Motivos) | ForEach-Object { "$_" }) } }
    return [pscustomobject][ordered]@{ Regra = $Resultado.Regra; Ramo = $Resultado.Ramo; Natureza = $Resultado.Natureza; Acao = $Resultado.Acao; Sucesso = [bool]$Resultado.Sucesso
                                       EtapaFinal = $Resultado.EtapaAtual; Erro = $Resultado.Erro; Etapas = [pscustomobject]$et }
}

function Get-DesfechoAlvoExclusao {
    <#
      PURA (7.10, F3): resultado TIPADO do executor + pós-condição INDEPENDENTE
      -> ação e revalidação do alvo no relatório. Textos da ação mantidos da 7.5
      ("Removido", "Abortado na revalidação", "Falha (...)", "Simulado",
      "Abortado (simulação)") e novos: "Erro (etapa X)" — exceção, nunca uma
      aprovação — e "Não removido (executor sem resultado tipado)". Sem
      resultado tipado (executor que não informa etapas): NADA é inferido de
      contadores — revalidação "NaoRegistrada".
      7.11 (Q4) — pós-condição satisfeita NÃO é, sozinha, efeito desta execução:
      resultado tipado JaAusente (o alvo já não existia; nenhum efeito tentado)
      => "Já ausente" (sucesso idempotente, nunca "Removido"); tipado com a etapa
      Efeito diferente de Concluido (o comando falhou, mas o alvo está ausente)
      => "Ausente (efeito não confirmado)". "Removido" exige a etapa Efeito
      Concluido — ou, sem resultado tipado (executor legado), a pós-condição
      independente, como antes (adaptador).
    #>
    param($Resultado = $null, [bool]$Ok = $false, $PosCondicao = $null, [bool]$Simulacao = $false)
    $tem = ($Resultado -is [System.Collections.IDictionary]) -and $Resultado.Contains('Etapas')
    $rev = if ($tem) { "$($Resultado.Etapas.Revalidacao.Estado)" } else { 'NaoRegistrada' }
    $ac = if ($tem) { "$($Resultado.Acao)" } else { '' }
    $et = if ($tem) { "$($Resultado.EtapaAtual)" } else { '' }
    if ($Simulacao) {
        $acao = if ($ac -eq 'Erro') { 'Erro (simulação, etapa {0})' -f $et } elseif ($Ok -and (-not $tem -or $ac -eq 'Simulado')) { 'Simulado' } else { 'Abortado (simulação)' }
    }
    elseif ($Ok -and $PosCondicao -and $PosCondicao.Completa -eq $true) {
        $acao = if ($tem -and $ac -eq 'JaAusente') { 'Já ausente' }
                elseif ($tem -and "$($Resultado.Etapas.Efeito.Estado)" -ne 'Concluido') { 'Ausente (efeito não confirmado)' }
                else { 'Removido' }
    }
    elseif ($ac -eq 'Erro') { $acao = 'Erro (etapa {0})' -f $et }
    elseif ($ac -eq 'Abortado') { $acao = 'Abortado na revalidação' }
    elseif ($ac -eq 'Falha') { $acao = 'Falha (remoção parcial ou não realizada)' }
    elseif ($Ok) { $acao = 'Falha (pós-condição não confirmada)' }
    elseif ($tem) { $acao = 'Falha (remoção parcial ou não realizada)' }
    else { $acao = 'Não removido (executor sem resultado tipado)' }
    return [pscustomobject][ordered]@{ Acao = $acao; Revalidacao = $rev; Resultado = (ConvertTo-ResumoResultadoExclusao $Resultado) }
}

function Get-ProjecaoAlvoExclusao {
    <#
      PURA (7.11, Q4/Q5): projeção CENTRAL do resultado de UM alvo do plano — a
      fonte única de categoria, efeito, preservação, natureza, atenção e grupo
      do filtro, lida por contadores, módulo, console, JSON e HTML. Usa a AÇÃO do
      item (o rótulo legado é o adaptador: Get-DesfechoAlvoExclusao já reduziu o
      resultado tipado a ele) e, quando houver, as etapas tipadas
      (ResultadoExecucao) para saber se o efeito chegou a começar. Campos
      ausentes não lançam. Valores fixos, nunca texto do alvo:
        Categoria   Removido | JaAusente | AusenteEfeitoNaoConfirmado | Simulado |
                    Preservado | ErroSemEfeito | EfeitoNaoConfirmado |
                    NaoExecutado | Avaliado | Desconhecido
        Efeito      Novo (efeito DESTA execução confirmado) | Nenhum |
                    NaoConfirmado | Simulado
        Preservacao Comprovada (nada destrutivo começou) | NaoConfirmada |
                    NaoSeAplica
        Natureza    Real | Simulada | Leitura
        Atencao     [bool]   Grupo  simulado | atencao | removido | jaausente | avaliado
      Grupo e natureza dos rótulos da 7.10.1 são os mesmos de antes
      (Get-ClasseAlvoRelatorio e Get-NaturezaPlano agora leem daqui).
    #>
    param($Item)
    # sem scriptblocks internos: é chamada uma vez por alvo nos contadores, no snapshot e no HTML
    $a = ''; $e = ''; $efEtapa = ''
    if ($Item) {
        $pp = $Item.PSObject.Properties['Acao']; if ($pp) { $a = "$($pp.Value)" }
        $pp = $Item.PSObject.Properties['Estado']; if ($pp) { $e = "$($pp.Value)" }
        $pp = $Item.PSObject.Properties['ResultadoExecucao']
        if ($pp -and $pp.Value) {
            $rx = $pp.Value
            if ($rx.PSObject.Properties['Etapas'] -and $rx.Etapas -and $rx.Etapas.PSObject.Properties['Efeito'] -and $rx.Etapas.Efeito) { $efEtapa = "$($rx.Etapas.Efeito.Estado)" }
        }
    }
    $semEfeito = ($efEtapa -eq 'NaoIniciada')
    $simul = ($a -eq 'Simulado' -or $a -like '*simulação*')
    $falhaRot = ($a -like 'Falha*' -or $a -like 'Erro*' -or $a -like 'Não removido*' -or $a -like 'Abortado*' -or $a -like 'Ausente (efeito*')
    $semErroAntes = $false
    if ($a -like 'Erro (etapa *') { $et = ($a -replace '^Erro \(etapa\s*', '') -replace '\)\s*$', ''; $semErroAntes = $semEfeito -or ($et -in @('Preparacao', 'Revalidacao', 'Backup')) }
    if ($simul) { $c = 'Simulado'; $f = 'Simulado'; $pr = 'NaoSeAplica'; $n = 'Simulada' }
    elseif ($a -eq 'Removido') { $c = 'Removido'; $f = 'Novo'; $pr = 'NaoSeAplica'; $n = 'Real' }
    elseif ($a -eq 'Já ausente') { $c = 'JaAusente'; $f = 'Nenhum'; $pr = 'NaoSeAplica'; $n = 'Real' }
    elseif ($a -like 'Ausente (efeito*') { $c = 'AusenteEfeitoNaoConfirmado'; $f = 'NaoConfirmado'; $pr = 'NaoSeAplica'; $n = 'Real' }
    elseif ($a -like 'Abortado*') { $c = 'Preservado'; $f = 'Nenhum'; $pr = 'Comprovada'; $n = 'Real' }
    elseif ($a -like 'Erro (etapa *') { if ($semErroAntes) { $c = 'ErroSemEfeito'; $f = 'Nenhum'; $pr = 'Comprovada' } else { $c = 'EfeitoNaoConfirmado'; $f = 'NaoConfirmado'; $pr = 'NaoConfirmada' }; $n = 'Real' }
    elseif ($a -like 'Falha*' -or $a -like 'Erro*' -or $a -like 'Não removido*') { if ($semEfeito) { $c = 'ErroSemEfeito'; $f = 'Nenhum'; $pr = 'Comprovada' } else { $c = 'EfeitoNaoConfirmado'; $f = 'NaoConfirmado'; $pr = 'NaoConfirmada' }; $n = 'Real' }
    elseif (-not $a -or $a -eq 'nenhuma') { $c = $(if ($e -eq 'Autorizado') { 'NaoExecutado' } else { 'Avaliado' }); $f = 'Nenhum'; $pr = 'Comprovada'; $n = 'Leitura' }
    else { $c = 'Desconhecido'; $f = 'NaoConfirmado'; $pr = 'NaoConfirmada'; $n = 'Real' }
    $g = if ($simul) { 'simulado' } elseif ($falhaRot -or $e -eq 'Indeterminado' -or $e -eq 'Bloqueado' -or $c -eq 'Desconhecido') { 'atencao' }
         elseif ($a -eq 'Removido') { 'removido' } elseif ($a -eq 'Já ausente') { 'jaausente' } else { 'avaliado' }
    $at = ($g -eq 'atencao') -or ($simul -and ($a -like 'Erro*' -or $a -like 'Abortado*'))
    return [pscustomobject][ordered]@{ Categoria = $c; Efeito = $f; Preservacao = $pr; Natureza = $n; Atencao = $at; Grupo = $g }
}

function Get-ContadoresAlvosExclusao {
    <#
      PURA (7.3.0, refatoração): acumulador comum dos contadores de políticas e
      do seletor. Uma passagem pelos itens e uma pelos omitidos; nenhuma coleção
      intermediária de projeções nem enumerações Where-Object por coluna.
      Os campos e a ordem de cada contrato são mantidos pelos dois adaptadores.
      As contagens legadas por rótulo continuam exatas; JáAusentes e
      NaoConfirmados usam Get-ProjecaoAlvoExclusao uma vez por alvo executado,
      preservando a precedência de simulação, erro e efeito não confirmado.
      Nenhum estado, decisão, autorização, item ou parâmetro é alterado.
    #>
    param([object[]]$Itens = @(), [object[]]$Omitidos = @(),
          [ValidateSet('Plano', 'Selecao')][string]$Contexto = 'Plano')
    $plano = ($Contexto -eq 'Plano')
    $c = if ($plano) {
        [ordered]@{ Perfis = 0; ContasSemPerfil = 0; Autorizados = 0; NaoAutorizados = 0; Candidatos = 0
            Bloqueados = 0; Indeterminados = 0; Desconhecidos = 0; Preservados = 0; ForaDoEscopo = 0
            Local180 = 0; AD9Meses = 0; Local365 = 0; ConsultadosAD = 0; AtivosAD = 0; FalhasAD = 0
            Simulados = 0; Removidos = 0; Abortados = 0; Falhas = 0; JaAusentes = 0; NaoConfirmados = 0 }
    } else {
        [ordered]@{ Visiveis = 0; Elegiveis = 0; Autorizados = 0; NaoAutorizados = 0; PreSelecionados = 0; Selecionados = 0
            Bloqueados = 0; Indeterminados = 0; Preservados = 0; Ramo364 = 0; Ramo270ForaAD = 0
            Omitidos = 0; OmitidosAdministrador = 0; OmitidosServico = 0; OmitidosSistema = 0
            PastasOrfas = 0; Inconsistentes = 0; ADPresente = 0; ADAusenteComprovado = 0; LocalConfirmada = 0
            ADNaoConsultado = 0; ADIndeterminado = 0; Removidos = 0; Simulados = 0; Abortados = 0; Falhas = 0; JaAusentes = 0; NaoConfirmados = 0 }
    }
    foreach ($i in @($Itens)) {
        if (-not $i) { continue }
        if ($i.Estado -eq 'Autorizado') { $c.Autorizados++ }
        if ($i.Estado -eq 'NaoAutorizado') { $c.NaoAutorizados++ }
        if ($i.Estado -eq 'Bloqueado') { $c.Bloqueados++ }
        if ($i.Estado -eq 'Indeterminado') { $c.Indeterminados++ }
        if ($i.Estado -eq 'Preservado') { $c.Preservados++ }
        if ($plano) {
            if ($i.SemPerfil) { $c.ContasSemPerfil++ } else { $c.Perfis++ }
            if ($i.Estado -in @('Autorizado', 'NaoAutorizado')) { $c.Candidatos++ }
            if ($i.Estado -eq 'Indeterminado') { $c.Desconhecidos++ }
            if ($i.Estado -eq 'ForaDoEscopo') { $c.ForaDoEscopo++ }
            if ($i.Regra -eq 'Local180') { $c.Local180++ }
            if ($i.Regra -eq 'AD9Meses') { $c.AD9Meses++ }
            if ($i.Regra -eq 'Local365') { $c.Local365++ }
            if ($i.ADConsultado) { $c.ConsultadosAD++ }
            if ($i.EstadoAD -eq 'AtivoRecente') { $c.AtivosAD++ }
            if ($i.EstadoAD -eq 'Falha') { $c.FalhasAD++ }
        } else {
            $c.Visiveis++
            if ($i.Elegivel) { $c.Elegiveis++ }
            if ($i.PreSelecionado) { $c.PreSelecionados++ }
            if ($i.Selecionado) { $c.Selecionados++ }
            if ($i.Ramo -eq 'Local364' -and $i.Elegivel) { $c.Ramo364++ }
            if ($i.Ramo -eq 'Local270ForaAD' -and $i.Elegivel) { $c.Ramo270ForaAD++ }
            if ($i.Inventario -eq 'PastaOrfa') { $c.PastasOrfas++ }
            if ($i.Inventario -in @('Inconsistente', 'SomenteRegistro', 'ForaDaRaiz')) { $c.Inconsistentes++ }
            if ($i.EstadoAD -eq 'Presente') { $c.ADPresente++ }
            if ($i.EstadoAD -eq 'AusenteComprovado') { $c.ADAusenteComprovado++ }
            if ($i.EstadoAD -eq 'LocalConfirmada') { $c.LocalConfirmada++ }
            if ($i.EstadoAD -eq 'NaoConsultado') { $c.ADNaoConsultado++ }
            if ($i.EstadoAD -in @('Indeterminado', 'Erro', 'Timeout')) { $c.ADIndeterminado++ }
        }
        if ($i.Acao -eq 'Removido') { $c.Removidos++ }
        if ($i.Acao -eq 'Simulado') { $c.Simulados++ }
        $a = "$($i.Acao)"
        if ($a -like 'Abortado*') { $c.Abortados++ }
        if ($a -like 'Falha*' -or $a -like 'Erro*' -or $a -like 'Não removido*') { $c.Falhas++ }
        if ($a -and $a -ne 'nenhuma') {
            $p = Get-ProjecaoAlvoExclusao -Item $i
            if ($p.Categoria -eq 'JaAusente') { $c.JaAusentes++ }
            if ($p.Efeito -eq 'NaoConfirmado') { $c.NaoConfirmados++ }
        }
    }
    if (-not $plano) {
        foreach ($o in @($Omitidos)) {
            if (-not $o) { continue }
            $c.Omitidos++
            if ($o.Categoria -eq 'Administrador') { $c.OmitidosAdministrador++ }
            if ($o.Categoria -eq 'Servico') { $c.OmitidosServico++ }
            if ($o.Categoria -eq 'Sistema') { $c.OmitidosSistema++ }
        }
    }
    return [pscustomobject]$c
}

function Get-ResumoEfeitosAlvos {
    <#
      PURA (7.11, Q4/Q5): EFEITOS sobre os alvos, pela projeção central — a
      ordem do relatório final: RemovidosNovos (efeito desta execução
      confirmado), JaAusentes (pós-condição já satisfeita: nenhum efeito novo),
      Preservados (executados e preservados com prova: abortados ou erro antes
      do efeito), Desconhecidos (efeito ou pós-condição NÃO confirmados) e
      Simulados; NaoExecutados = avaliados ou autorizados sem execução. Um alvo
      (SID; sem SID, o caminho) conta uma vez por categoria.
    #>
    param([object[]]$Itens = @())
    $c = [ordered]@{ RemovidosNovos = 0; JaAusentes = 0; Preservados = 0; Desconhecidos = 0; Simulados = 0; NaoExecutados = 0 }
    $vistos = @{}; $n = 0
    foreach ($i in @($Itens)) {
        if (-not $i) { continue }
        $n++
        $ai = if ($i.PSObject.Properties['Acao']) { "$($i.Acao)" } else { '' }
        if (-not $ai -or $ai -eq 'nenhuma') { $k = 'NaoExecutados' }   # sem ação: avaliado/autorizado não executado (a projeção diria o mesmo)
        else {
            $p = Get-ProjecaoAlvoExclusao -Item $i
            $k = if ($p.Categoria -eq 'Removido') { 'RemovidosNovos' } elseif ($p.Categoria -eq 'JaAusente') { 'JaAusentes' }
                 elseif ($p.Categoria -in @('Preservado', 'ErroSemEfeito')) { 'Preservados' } elseif ($p.Efeito -eq 'NaoConfirmado') { 'Desconhecidos' }
                 elseif ($p.Categoria -eq 'Simulado') { 'Simulados' } else { 'NaoExecutados' }
        }
        $id = if ($i.PSObject.Properties['SID'] -and "$($i.SID)") { "$($i.SID)" } elseif ($i.PSObject.Properties['Caminho'] -and "$($i.Caminho)") { "$($i.Caminho)" } else { "#$n" }
        if ($vistos["$k|$id"]) { continue }
        $vistos["$k|$id"] = $true; $c[$k]++
    }
    return [pscustomobject]$c
}

function Get-TextoResultadoAlvo {
    <#
      PURA (7.8): resultado de um alvo distinguindo NÃO AVALIADO, indisponível, bloqueado, preservado e efeito CONFIRMADO pela pós-condição.
      7.10.1 (M2) — "Erro (etapa X)" (exceção no executor) e "Não removido (...)" (executor sem resultado tipado) aparecem como tais;
      antes caíam no estado do item e o alvo executado aparecia como "Autorizado — não executado nesta etapa".
    #>
    param($Item)
    $a = "$($Item.Acao)"
    # 7.11 (Q4) — pós-condição satisfeita sem efeito desta execução
    if ($a -eq 'Já ausente') { return 'Já ausente — nenhuma remoção nesta execução (a pós-condição já estava satisfeita)' }
    if ($a -like 'Ausente (efeito*') { return 'Ausente — o efeito desta execução NÃO foi confirmado (o comando falhou; a pós-condição confirma a ausência)' }
    if ($a -eq 'Removido') { return $(if ($Item.PosCondicaoCompleta -eq $true) { 'Removido — pós-condição confirmada' } else { 'Removido (pós-condição NÃO confirmada)' }) }
    if ($a -eq 'Simulado') { return 'Simulado — nada alterado' }
    if ($a -like 'Abortado*') { return ('{0} — preservado' -f $a) }
    if ($a -like 'Falha*') { return ('{0}' -f $a) }
    if ($a -like 'Erro (simulação*') { return ('{0} — nada alterado (simulação)' -f $a) }
    if ($a -like 'Erro*') { return ('{0} — exceção no executor: efeito NÃO confirmado (veja as etapas e o log)' -f $a) }
    if ($a -like 'Não removido*') { return ('{0}' -f $a) }
    switch ("$($Item.Estado)") {
        'Indeterminado' { return 'Preservado — evidência indisponível ou incompleta (não avaliado como inativo)' }
        'Bloqueado'     { return 'Preservado — bloqueado por proteção' }
        'NaoAutorizado' { return 'Preservado — regra satisfeita, remoção não autorizada' }
        'Autorizado'    { return 'Autorizado — não executado nesta etapa' }
        'Preservado'    { return 'Preservado — atividade recente comprovada' }
        'ForaDoEscopo'  { return 'Fora do escopo desta etapa' }
        default         { return $(if ($Item.Estado) { "$($Item.Estado)" } else { 'não avaliado' }) }
    }
}

function Get-TextoEfeitoParcial {
    <# PURA (7.10, F3): efeito PARCIAL de um módulo com as quantidades exatas ("parcial: 1 confirmado, 1 não realizado") — nunca nega o que foi confirmado. #>
    param($Modulo)
    $c = $Modulo.EfeitosConfirmados; $n = $Modulo.EfeitosNaoRealizados
    return ('PARCIAL: {0} efeito(s) confirmado(s), {1} não realizado(s)' -f $(if ($null -ne $c) { $c } else { '?' }), $(if ($null -ne $n) { $n } else { '?' }))
}

function ConvertTo-TextoEtapasExclusao {
    <#
      PURA (7.10, F3): etapas TIPADAS de um alvo executado (ResultadoExecucao)
      em texto — "revalidação Aprovada · backup NaoSeAplica · efeito Concluido
      · pós-condição Confirmada", com a etapa do ERRO quando houve. Sem
      resultado tipado: "etapas não registradas" (nunca inferidas de contadores).
    #>
    param($Resultado = $null)
    if (-not $Resultado -or -not $Resultado.PSObject.Properties['Etapas'] -or -not $Resultado.Etapas) { return 'etapas não registradas' }
    $rot = [ordered]@{ Revalidacao = 'revalidação'; Backup = 'backup'; Efeito = 'efeito'; PosCondicao = 'pós-condição' }
    $p = @(foreach ($k in $rot.Keys) { if ($Resultado.Etapas.PSObject.Properties[$k]) { '{0} {1}' -f $rot[$k], $Resultado.Etapas.$k.Estado } })
    if ($Resultado.PSObject.Properties['Erro'] -and $Resultado.Erro) { $p += ('ERRO na etapa {0}' -f $Resultado.Erro) }
    return ($p -join ' · ')
}

function Get-MotivosEtapasExclusao {
    <# PURA (7.10, F3): motivos registrados por etapa ("Revalidacao: ..."), na ordem das etapas. #>
    param($Resultado = $null)
    if (-not $Resultado -or -not $Resultado.PSObject.Properties['Etapas'] -or -not $Resultado.Etapas) { return @() }
    return @(foreach ($pr in @($Resultado.Etapas.PSObject.Properties)) { foreach ($m in @($pr.Value.Motivos)) { if ("$m") { '{0}: {1}' -f $pr.Name, $m } } })
}

function Get-TextoPosCondicaoPerfil {
    <#
      PURA (7.12, N1/N2): pós-condição de um alvo em texto — "perfil ausente:
      True · pasta ausente: True · ProfileList ausente: True · ProfileList .bak
      ausente: True[ · conta local preservada: X]"; campo NULO (fonte que não
      pôde ser lida) sai "desconhecido" (antes saía vazio) e os motivos de uma
      pós-condição NÃO confirmada vão ao fim. -Log: o formato da linha do log
      ("chave=valor; ..."). Sem pós-condição: ''.
    #>
    param($PosCondicao, [switch]$Log)
    if (-not $PosCondicao) { return '' }
    $v = { param($x) if ($null -eq $x) { 'desconhecido' } else { "$x" } }
    $sep = if ($Log) { '; ' } else { ' · ' }
    $ig = if ($Log) { '=' } else { ': ' }
    $p = @(('perfil ausente{0}{1}' -f $ig, (& $v $PosCondicao.PerfilAusente)), ('pasta ausente{0}{1}' -f $ig, (& $v $PosCondicao.PastaAusente)), ('ProfileList ausente{0}{1}' -f $ig, (& $v $PosCondicao.ChaveAusente)))
    if ($PosCondicao.PSObject.Properties['ChaveBakAusente']) { $p += ('ProfileList .bak ausente{0}{1}' -f $ig, (& $v $PosCondicao.ChaveBakAusente)) }
    if ($PosCondicao.PSObject.Properties['ContaLocalPreservada']) { $p += ('conta local preservada{0}{1}' -f $ig, (& $v $PosCondicao.ContaLocalPreservada)) }
    if ($PosCondicao.PSObject.Properties['Motivos'] -and @($PosCondicao.Motivos).Count -and $PosCondicao.Completa -ne $true) { $p += ('motivos{0}{1}' -f $ig, (@($PosCondicao.Motivos) -join ' / ')) }
    return ($p -join $sep)
}
