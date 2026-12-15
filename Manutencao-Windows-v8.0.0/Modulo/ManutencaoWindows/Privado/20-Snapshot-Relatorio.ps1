# Manutenção Windows Unificada — módulo ManutencaoWindows
# 20-Snapshot-Relatorio
# Novo na 7.8; carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos
# testes). Só definições: nada é executado ao carregar.
# 7.9.1 — dividido por responsabilidade: aqui o REGISTRO de operações e o SNAPSHOT
# (fechamento e objeto do JSON); os renderizadores (console e HTML) estão em
# 20b-Relatorio-Renderizadores (definições só MOVIDAS: texto idêntico ao da 7.9.0).

# =============================================================================
#  SEÇÃO 20 — REGISTRO DE OPERAÇÕES, SNAPSHOT DA EXECUÇÃO E RELATÓRIO FINAL (7.8)
#  - Contadores REAIS ($Script:Stats, mesmo significado de sempre) e SIMULADOS
#    ($Script:StatsSimulados) separados: simulação nunca soma no real (QA-03).
#  - Registro de operações por OperationId e natureza (Real / Simulada / Leitura).
#  - Duração pelo relógio MONOTÔNICO (QA-06).
#  - Histórico de TODOS os planos de políticas da sessão; totais da sessão por
#    identidade, nunca reescritos pela última avaliação (QA-07).
#  - Snapshot IMUTÁVEL da execução, fechado UMA vez (Close-SnapshotExecucao) e
#    usado pelo console, pelo JSON e pelo HTML; nada do Windows/AD/navegadores é
#    consultado de novo ao serializar. Publicações (JSON, HTML) acontecem DEPOIS
#    do fechamento e ficam registradas à parte ($Script:Estado.Publicacoes).
#  - Relatório HTML LOCAL opcional: autocontido, offline (sem CDN, sem envio),
#    todo conteúdo escapado, publicação por arquivo temporário validado.
# =============================================================================

$Script:EsquemaSnapshot = 7   # 7.9 — 3: snapshot DESTACADO do estado vivo (R3), datas ISO 8601 nos dois motores, seleção sem backup
                               # 7.10 — 4: SÓ ACRÉSCIMOS (nenhum campo do 3 muda de nome ou sentido): Contexto.AutoridadeSessao/DominioMaquina,
                               # Identidade no JSON, Revalidacao e ResultadoExecucao (etapas tipadas) por alvo do plano
                               # 7.11 — 5: SÓ ACRÉSCIMOS: Metricas.Efeitos (projeção central), Realizado.PerfisJaAusentes/ContasLocaisJaAusentes,
                               # Projecao por alvo do plano; "Removido"/PerfisRemovidos/ContasLocaisRemovidas passam a contar SÓ efeito novo (Q4)
                               # 7.3.7 — 6: SÓ ACRÉSCIMOS: Equipamento (diagnóstico só de leitura da opção 7; $null quando não rodou)
                               # 8.0.0 — 7: SÓ ACRÉSCIMOS: Saude (índice 0–100 com a cobertura; $null sem as opções 7 e 17; Indice $null quando elas rodaram sem ler fonte nenhuma), Analise
                               # (opção 17), Programas (opção 18: contagens, recentes, inicialização e o nome dos CSV) e Atendimento
                               # (opção 19: chamado, técnico e observação); cada um $null quando a opção não rodou

function Reset-RegistroOperacoes {
    <# 7.8 — zera o registro da sessão (operações, contadores simulados, histórico de planos, publicações, backups, fechamento). Só estado. #>
    $Script:RegistroOperacoes.Clear()
    foreach ($k in @($Script:StatsSimulados.Keys)) { $Script:StatsSimulados[$k] = 0 }
    $Script:StatsSimulados.EspacoLiberado = 0.0
    foreach ($k in @($Script:SessaoPerfis.Keys)) { $Script:SessaoPerfis[$k].Clear() }
    $Script:Estado.HistoricoPlanos.Clear(); $Script:Estado.Publicacoes.Clear(); $Script:Estado.Backups.Clear()
    $Script:Estado.SelecaoSemBackup = $null; if ($Script:Estado.SelecoesSemBackup) { $Script:Estado.SelecoesSemBackup.Clear() }   # 7.9
    $Script:Estado.Fechamento = $null; $Script:Estado.FechamentoCanonico = $null; $Script:Estado.FechamentoSha256 = $null
}

function Get-NaturezaAtual {
    <# 7.8 — natureza das operações agora: 'Simulada' quando a simulação está ligada; senão 'Real'. #>
    if ($Script:Estado.Simulacao) { return 'Simulada' }
    return 'Real'
}

function Add-ContadorExecucao {
    <#
      7.8 (QA-03) — soma no contador da natureza ATUAL: real => $Script:Stats
      (o de sempre); simulação => $Script:StatsSimulados. Antes os dois eram o
      mesmo e "seriam removidos" virava "removidos" no relatório.
    #>
    param([Parameter(Mandatory = $true)][string]$Nome, [double]$Valor = 1)
    $alvo = if ($Script:Estado.Simulacao) { $Script:StatsSimulados } else { $Script:Stats }
    if (-not $alvo.ContainsKey($Nome)) { $alvo[$Nome] = 0 }
    $alvo[$Nome] += $Valor
}

function Add-OperacaoRegistro {
    <#
      7.8 (QA-03/QA-07) — registra UMA operação da sessão com identificador
      estável (<RunId>-OP###) e natureza; devolve o registro. Os totais do
      relatório reconciliam com a soma das operações de cada natureza.
    #>
    param([Parameter(Mandatory = $true)][string]$Tipo, [string]$Rotulo = '', [string]$Modulo = '', [double]$Itens = 0, [double]$Bytes = 0, [double]$Ignorados = 0,
          [string]$Resultado = '', [double]$InicioSeg = -1, [string]$Natureza = '', $Detalhe = $null)
    if (-not $Natureza) { $Natureza = Get-NaturezaAtual }
    $fim = Get-SegundosMonotonicos
    $op = [pscustomobject][ordered]@{
        OperationId = ('{0}-OP{1:000}' -f $Script:Estado.RunId, ($Script:RegistroOperacoes.Count + 1))
        Natureza = $Natureza; Tipo = $Tipo; Rotulo = $Rotulo; Modulo = $Modulo
        InicioSeg = $(if ($InicioSeg -ge 0) { [Math]::Round($InicioSeg, 2) } else { [Math]::Round($fim, 2) }); FimSeg = [Math]::Round($fim, 2)
        DuracaoSegundos = $(if ($InicioSeg -ge 0) { [Math]::Round([Math]::Max(0.0, $fim - $InicioSeg), 2) } else { 0 })
        HoraCivil = (Get-Date).ToString('o')
        Itens = $Itens; Bytes = [long]$Bytes; Ignorados = $Ignorados; Resultado = $Resultado; Detalhe = $Detalhe
    }
    [void]$Script:RegistroOperacoes.Add($op)
    return $op
}

function Get-DuracaoExecucao {
    <#
      7.8 (QA-06) — duração da execução pelo relógio MONOTÔNICO (Stopwatch do
      processo): nunca negativa, imune a sincronização/ajuste do relógio civil e
      sem "dar a volta" depois de 24 h (formato [d.]hh:mm:ss). O relógio civil só
      é usado se o início monotônico não existir (e nunca abaixo de zero).
    #>
    param([double]$AgoraSeg = -1)
    if ($AgoraSeg -lt 0) { $AgoraSeg = Get-SegundosMonotonicos }
    $ini = $Script:Estado.InicioSeg
    $fonte = 'monotonico'
    $seg = if ($null -ne $ini) { $AgoraSeg - [double]$ini } else { $fonte = 'civil'; ((Get-Date) - $Script:Estado.Inicio).TotalSeconds }
    if ($seg -lt 0) { $seg = 0 }
    $s = [Math]::Floor($seg)
    return [pscustomobject]@{ Segundos = [long]$s; Texto = ([TimeSpan]::FromSeconds($s)).ToString('c'); Fonte = $fonte }
}

function Add-PlanoHistorico {
    <#
      7.8 (QA-07) — guarda o plano das políticas no HISTÓRICO da sessão (todos,
      na ordem; o mesmo objeto, que recebe depois Acao/BackupResultado/
      PosCondicao) e atualiza os totais da SESSÃO por identidade: analisados e
      autorizados são a união de todas as avaliações — a última avaliação (até
      uma vazia) nunca os reescreve para menos.
    #>
    param([Parameter(Mandatory = $true)]$Plano)
    $ja = @($Script:Estado.HistoricoPlanos | Where-Object { [object]::ReferenceEquals($_, $Plano) }).Count
    if (-not $ja) {
        if (-not $Plano.PSObject.Properties['OperationId']) {
            $op = Add-OperacaoRegistro -Tipo 'AvaliacaoPerfis' -Rotulo ("políticas de perfis — {0}" -f $Plano.Escopo) -Modulo 'Perfis' -Itens @($Plano.Itens).Count -Natureza 'Leitura' -Resultado "$($Plano.StatusConsultaAD)"
            $Plano | Add-Member -NotePropertyName OperationId -NotePropertyValue $op.OperationId -Force
        }
        [void]$Script:Estado.HistoricoPlanos.Add($Plano)
    }
    foreach ($i in @($Plano.Itens)) {
        if (-not $i -or -not "$($i.SID)") { continue }
        [void]$Script:SessaoPerfis.Analisados.Add("$($i.SID)")
        if ($i.Estado -eq 'Autorizado') { [void]$Script:SessaoPerfis.Elegiveis.Add("$($i.SID)") }
    }
    $Script:Stats.UsuariosAnalisados = $Script:SessaoPerfis.Analisados.Count
    $Script:Stats.UsuariosElegiveis = $Script:SessaoPerfis.Elegiveis.Count
}

function Add-SelecaoSessao {
    <# 7.8 (QA-03/QA-07) — alvos SELECIONADOS para execução, por natureza (real ou simulação), sem contar duas vezes o mesmo SID. #>
    param([object[]]$Alvos = @())
    $real = -not $Script:Estado.Simulacao
    # atribuição DIRETA: "$x = if (...) { $conjunto }" desdobraria o conjunto (vazio => $null)
    $conj = $Script:SessaoPerfis.SelecionadosSimulados
    if ($real) { $conj = $Script:SessaoPerfis.SelecionadosReais }
    foreach ($a in @($Alvos)) { if ($a -and "$($a.SID)") { [void]$conj.Add("$($a.SID)") } }
    if ($real) { $Script:Stats.UsuariosSelecionados = $conj.Count } else { $Script:StatsSimulados.UsuariosSelecionados = $conj.Count }
}

function Add-BackupEvidencia {
    <# 7.8 — evidência de um backup VERIFICADO (manifesto, hash, verificação, limites, vínculos não seguidos) para o relatório. Só estado. #>
    param([Parameter(Mandatory = $true)]$Evidencia)
    [void]$Script:Estado.Backups.Add($Evidencia)
}

function Register-Publicacao {
    <#
      7.8 — publicação de um artefato DEPOIS do fechamento do snapshot (JSON,
      HTML): nome, caminho, estado CONFIRMADO ('Publicado' só com o arquivo
      relido; 'Falhou' com o motivo; 'NaoSolicitado'), hash e hora.
      7.12 (R6) — 'Publicado' sem hash (integridade não verificável): Sha256
      NULO explícito e o motivo; os leitores nunca o chamam de "conferido".
    #>
    param([Parameter(Mandatory = $true)][string]$Artefato, [string]$Caminho, [ValidateSet('Publicado', 'Falhou', 'NaoSolicitado')][string]$Estado, [string]$Motivo = '', [string]$Sha256 = $null)
    foreach ($x in @($Script:Estado.Publicacoes | Where-Object { $_.Artefato -eq $Artefato })) { [void]$Script:Estado.Publicacoes.Remove($x) }
    # 7.12 (R6) — hash indisponível fica NULO explícito (o parâmetro [string] transforma $null em ''), com o motivo em Motivo
    [void]$Script:Estado.Publicacoes.Add([pscustomobject][ordered]@{ Artefato = $Artefato; Caminho = $Caminho; Estado = $Estado; Motivo = $Motivo; Sha256 = $(if ($Sha256) { $Sha256 } else { $null }); HoraCivil = (Get-Date).ToString('o') })
}

function Get-ResumoItemPlano {
    <#
      PURA (7.8): linha compacta de um alvo do plano para o snapshot (sem objetos de decisão internos).
      7.10 (F3) — Revalidacao e ResultadoExecucao: o resultado TIPADO do executor (etapas Revalidacao,
      Backup, Efeito e PosCondicao com estado e motivos; etapa do erro), quando o alvo foi executado.
      -ResultadoNaSelecao: o plano é uma sessão da SELEÇÃO SEM BACKUP, cujo registro completo por alvo
      (com o resultado tipado) está em Selecao[].Alvos — aqui ele não é repetido (esquema 4: referência
      pelo DetalheAlvos do plano; os campos legados do item continuam).
    #>
    param($Item, [switch]$ResultadoNaSelecao)
    $pc = $Item.PosCondicao
    return [pscustomobject][ordered]@{
        Nome = $Item.Nome; SID = $Item.SID; Tipo = $Item.Tipo; SemPerfil = [bool]$Item.SemPerfil; Caminho = $Item.Caminho
        Regra = $Item.Regra; RegraRotulo = $Item.RegraRotulo; Estado = $Item.Estado; Backup = $Item.Backup; Acao = $Item.Acao; BackupResultado = $Item.BackupResultado
        EstadoAD = $Item.EstadoAD; UltimoUsoLocalUtc = $Item.UltimoUsoLocalUtc; UltimoLogonADUtc = $Item.UltimoLogonADUtc
        PosCondicaoCompleta = $(if ($pc) { [bool]$pc.Completa } else { $null })
        ContaAusente = $(if ($pc -and $pc.PSObject.Properties['ContaAusente']) { $pc.ContaAusente } else { $null })
        Motivos = @($Item.Motivos)
        Revalidacao = $(if ($Item.PSObject.Properties['Revalidacao']) { $Item.Revalidacao } else { $null })
        ResultadoExecucao = $(if (-not $ResultadoNaSelecao -and $Item.PSObject.Properties['ResultadoExecucao']) { $Item.ResultadoExecucao } else { $null })
        # 7.11 (esquema 5) — categoria, efeito, preservação, natureza e atenção do alvo EXECUTADO (sem ação: null)
        Projecao = $(if ("$($Item.Acao)" -and "$($Item.Acao)" -ne 'nenhuma') { Get-ProjecaoAlvoExclusao -Item $Item } else { $null })
    }
}

function Get-NaturezaPlano {
    <#
      PURA (7.8): natureza de um plano pelo modo/ação dos alvos: Simulada, Real (houve execução) ou Leitura (só avaliação).
      7.10.1 (M2) — "Erro (etapa X)" e "Não removido (...)" também são execução (Real); "Erro (simulação, etapa X)" é Simulada.
      7.11 — a natureza de cada alvo vem da projeção central (Get-ProjecaoAlvoExclusao): mesma resposta para os rótulos
      de antes; "Já ausente" e "Ausente (efeito não confirmado)" são execução (Real).
    #>
    param($Plano)
    if ("$($Plano.Modo)" -eq 'Simulacao') { return 'Simulada' }
    $nat = @(foreach ($i in @($Plano.Itens)) { if ($i -and "$($i.Acao)" -and "$($i.Acao)" -ne 'nenhuma') { (Get-ProjecaoAlvoExclusao -Item $i).Natureza } })   # sem ação = leitura
    if ($nat -contains 'Simulada') { return 'Simulada' }
    if ($nat -contains 'Real') { return 'Real' }
    return 'Leitura'
}

function Get-TotaisPerfisSessao {
    <#
      PURA (7.8): totais de perfis da sessão a partir do HISTÓRICO, separando
      remoção de PERFIL e de CONTA LOCAL e natureza (real × simulada). Um mesmo
      SID conta uma vez por natureza.
      7.11 (Q4) — removido = efeito NOVO ("Removido"); "Já ausente" conta à parte
      (PerfisJaAusentes / ContasLocaisJaAusentes), nunca como remoção.
    #>
    param([object[]]$Planos = @())
    $real = @{}; $sim = @{}; $ja = @{}
    foreach ($p in @($Planos)) {
        foreach ($i in @($p.Itens)) {
            if (-not $i -or -not "$($i.SID)") { continue }
            if ("$($i.Acao)" -eq 'Removido') { $real["$($i.SID)"] = $i }
            elseif ("$($i.Acao)" -eq 'Simulado') { $sim["$($i.SID)"] = $i }
            elseif ("$($i.Acao)" -eq 'Já ausente') { $ja["$($i.SID)"] = $i }
        }
    }
    $conta = { param($h, [bool]$semPerfil) @($h.Values | Where-Object { [bool]$_.SemPerfil -eq $semPerfil }).Count }
    # 7.9 — a seleção sem backup remove só o perfil: alvo dela nunca conta como conta local removida
    $contaJunto = { param($h) @($h.Values | Where-Object { -not $_.SemPerfil -and "$($_.Tipo)" -eq 'Local' -and "$($_.Regra)" -ne 'SemBackupSelecao' -and $_.PosCondicao -and $_.PosCondicao.PSObject.Properties['ContaAusente'] -and $_.PosCondicao.ContaAusente -eq $true }).Count }
    return [pscustomobject][ordered]@{
        PerfisRemovidos = (& $conta $real $false); ContasLocaisRemovidas = (& $conta $real $true) + (& $contaJunto $real)
        PerfisSimulados = (& $conta $sim $false); ContasLocaisSimuladas = (& $conta $sim $true)
        PerfisJaAusentes = (& $conta $ja $false); ContasLocaisJaAusentes = (& $conta $ja $true)   # 7.11 (Q4)
    }
}

function Get-MotivosResultado {
    <#
      PURA (7.8): por que o resultado NÃO é um sucesso simples — módulos pedidos
      com falha/parcial/bloqueio/pendência, erros, alvos com falha ou abortados,
      itens ignorados, cancelamento, pré-voo e relatório obrigatório. Vazio =
      nada a destacar.
      7.12 (N3) — módulo concluído com efeito desta execução NÃO confirmado
      (EfeitosNaoConfirmados, Add-EfeitosAlvosModulo): linha própria com a
      quantidade (antes nada indicava a incerteza no resumo).
    #>
    param($Estado, $Stats, $ModulosDetalhe)
    $m = New-Object System.Collections.ArrayList
    if ($Estado.Cancelado) { [void]$m.Add('Execução CANCELADA pelo operador.') }
    if ($Estado.PreVooCodigo) { [void]$m.Add(('Pré-voo abortou a execução antes de qualquer alteração (código {0}).' -f $Estado.PreVooCodigo)) }
    if ($Estado.TarefasInvalidas) { [void]$m.Add('Tarefa(s) inválida(s) na linha de comando.') }
    if ($Estado.JsonObrigatorioFalhou) { [void]$m.Add('O relatório JSON obrigatório não pôde ser publicado.') }
    foreach ($d in @($ModulosDetalhe.Values)) {
        if ($d.Status -in @('FALHOU', 'PARCIAL', 'BLOQUEADO', 'IGNORADO', 'NÃO EXECUTADO', 'PENDENTE REINICIALIZAÇÃO')) {
            [void]$m.Add(('{0}: {1}{2}{3}' -f $d.Modulo, $d.Status, $(if ($d.Solicitado) { ' (pedido explicitamente)' } else { '' }), $(if ($d.Motivo) { ' — ' + $d.Motivo } else { '' })))
        }
    }
    # 7.12 (N3) — efeito desta execução NÃO confirmado num módulo que concluiu (o status não o lista acima): pendência própria
    foreach ($d in @($ModulosDetalhe.Values)) {
        if ($d.Status -in @('FALHOU', 'PARCIAL', 'BLOQUEADO', 'IGNORADO', 'NÃO EXECUTADO', 'PENDENTE REINICIALIZAÇÃO')) { continue }
        $nc = if ($d -is [System.Collections.IDictionary]) { $d['EfeitosNaoConfirmados'] } else { $pp = $d.PSObject.Properties['EfeitosNaoConfirmados']; if ($pp) { $pp.Value } else { $null } }
        if ($null -ne $nc -and [int]$nc -gt 0) { [void]$m.Add(('{0}: efeito desta execução NÃO confirmado em {1} alvo(s) — confira as etapas por alvo (JSON/HTML) e o log.' -f $d.Modulo, [int]$nc)) }
    }
    if ($Stats.UsuariosComFalha -gt 0) { [void]$m.Add(('{0} alvo(s) de perfil/conta com FALHA na remoção ou na verificação final.' -f $Stats.UsuariosComFalha)) }
    if ($Stats.UsuariosAbortados -gt 0) { [void]$m.Add(('{0} alvo(s) abortado(s) por proteção (preservados).' -f $Stats.UsuariosAbortados)) }
    if ($Stats.ArquivosIgnorados -gt 0) { [void]$m.Add(('{0} item(ns) de limpeza ignorado(s) (em uso, recentes ou protegidos).' -f $Stats.ArquivosIgnorados)) }
    if ($Stats.Erros -gt 0) { [void]$m.Add(('{0} erro(s) registrado(s) no log.' -f $Stats.Erros)) }
    return @($m)
}

function Get-ProximoPassoModulo {
    <#
      PURA (7.8): próximo passo acionável para um módulo, pelo status (sem inventar o que não foi verificado).
      7.12 (N3) — módulo concluído com efeito desta execução NÃO confirmado (EfeitosNaoConfirmados > 0): conferir as
      etapas e o log (antes: nenhum próximo passo).
    #>
    param($Detalhe)
    $ppNc = if ($Detalhe) { $Detalhe.PSObject.Properties['EfeitosNaoConfirmados'] } else { $null }
    $nc = if ($ppNc -and $null -ne $ppNc.Value) { [int]$ppNc.Value } else { 0 }
    switch ("$($Detalhe.Status)") {
        'PENDENTE REINICIALIZAÇÃO' { return 'Reinicie o computador e use a opção 7 para confirmar o resultado.' }
        'FALHOU'                   { return 'Veja o motivo e o log; repita a tarefa depois de corrigir a causa.' }
        'PARCIAL'                  { return 'Parte não foi concluída: veja o motivo e repita quando a condição for resolvida.' }
        'BLOQUEADO'                { return 'Bloqueado por proteção ou configuração: revise a trava indicada antes de repetir.' }
        'IGNORADO'                 { return 'Não executado: confira se a tarefa era necessária.' }
        'SIMULADO'                 { return 'Somente simulado: nada foi alterado; execute de verdade se o plano estiver correto.' }
        default                    { if ($nc -gt 0) { return ('Efeito não confirmado em {0} alvo(s): confira as etapas por alvo (JSON/HTML) e o log antes de dar a tarefa por concluída.' -f $nc) }; return '' }
    }
}

function Get-PlanosUnicosRelatorio {
    <# PURA: uma operação pode aparecer na história e como último plano.
       OperationId identifica a operação; a cópia mais recente atualiza o mesmo
       lugar na ordem histórica. SIDs iguais em operações diferentes permanecem.
       Planos legados sem ID só se unem por referência, nunca por SID/caminho. #>
    param([object[]]$Planos = @())
    $lista = New-Object System.Collections.ArrayList
    $indices = New-Object 'System.Collections.Generic.Dictionary[string,int]' ([StringComparer]::Ordinal)
    foreach ($p in @($Planos)) {
        if (-not $p) { continue }
        $id = if ($p.PSObject.Properties['OperationId']) { "$($p.OperationId)" } else { '' }
        if ($id) {
            if ($indices.ContainsKey($id)) { $lista[$indices[$id]] = $p; continue }
            $indices.Add($id, $lista.Count)
        } elseif (@($lista | Where-Object { [object]::ReferenceEquals($_, $p) }).Count) { continue }
        [void]$lista.Add($p)
    }
    return @($lista)
}

function New-SnapshotExecucao {
    <#
      7.8 — MONTA o snapshot da execução a partir do estado JÁ coletado (nenhuma
      consulta ao Windows, AD ou navegadores). Close-SnapshotExecucao o fecha UMA
      vez; Write-JsonReport usado isoladamente monta um provisório.
      Contém identidades necessárias à auditoria LOCAL (contas, SIDs, caminhos,
      computador): o JSON/HTML local declaram isso; a telemetria é mascarada à parte.
    #>
    param([object]$Duracao = $null, [object]$TerminoCivil = $null)
    if (-not $Duracao) { $Duracao = Get-DuracaoExecucao }
    $term = if ($TerminoCivil) { [datetime]$TerminoCivil } elseif ($Script:Estado.Termino) { [datetime]$Script:Estado.Termino } else { Get-Date }
    $ini = [datetime]$Script:Estado.Inicio
    $planos = @(Get-PlanosUnicosRelatorio -Planos (@($Script:Estado.HistoricoPlanos) + @($Script:Estado.PoliticasPerfis)))
    $tot = Get-TotaisPerfisSessao -Planos $planos
    $ss = $Script:StatsSimulados
    $mods = @($Script:ModulosDetalhe.Values | ForEach-Object { $d = [pscustomobject]$_; $d | Add-Member -NotePropertyName ProximoPasso -NotePropertyValue (Get-ProximoPassoModulo $d) -Force -PassThru })
    $reinicio = @($Script:ModulosDetalhe.Values | Where-Object { $_.Status -eq 'PENDENTE REINICIALIZAÇÃO' } | ForEach-Object { $_.Modulo })
    # 7.3.5 — certificados UEFI aguardando reinício DETECTADOS pelo diagnóstico (sem a opção 12 nesta execução) também contam,
    # só com a consulta dos certificados REALIZADA (a mesma regra da tela: consulta incompleta é [SEM DADO], não "Aguardando reinício")
    $cu = $null; try { $cx = $Script:Estado.Seguranca.CertificadosUEFI; if ($cx -and $cx.ConsultaRealizada -eq $true) { $cu = "$($cx.Estado.Resultado)" } } catch { <# consulta UEFI sem estado legível: não conta como reinício pendente #> }
    if ($cu -eq 'PendenteReinicio' -and -not @($reinicio | Where-Object { "$_" -match 'UEFI' }).Count) { $reinicio += 'Certificados UEFI (aguardando reinício, detectado pelo diagnóstico)' }
    $ident = $Script:Estado.Identidade
    $contaSessao = $null; $contaExec = $null
    try { if ($ident -and $ident.Sessao) { $contaSessao = "$($ident.Sessao.Conta)" } } catch { <# identidade incompleta: a conta da sessão fica vazia #> }
    try { if ($ident -and $ident.Execucao) { $contaExec = "$($ident.Execucao.Conta)" } } catch { <# identidade incompleta: a conta de execução fica vazia #> }
    $amb = $Script:Ambiente
    # 7.10 (F6) — autoridade da sessão e domínio da máquina com o MESMO texto do painel (Get-ModeloContextoIdentidade, puro)
    $autSessao = $null; $domMaq = $null
    try {
        foreach ($b in @(Get-ModeloContextoIdentidade -Identidade $ident -Ambiente $amb)) {
            if ($b.Chave -eq 'Autoridade') { $autSessao = "$($b.Valor)" } elseif ($b.Chave -eq 'Computador') { $domMaq = "$($b.Valor)" }
        }
    } catch { <# contexto de identidade indisponível: autoridade e domínio ficam vazios #> }
    # 7.9 (R3) — campos que o JSON legado lia do ESTADO VIVO na serialização agora são capturados AQUI (uma vez, no
    # fechamento); o JSON, o HTML e o console só leem o snapshot
    $arqJson = if ($Script:Estado.LogFile) { Join-Path (Split-Path $Script:Estado.LogFile -Parent) ('Manutencao_Windows_{0}.json' -f $Script:Estado.RunId) } else { $null }
    return [pscustomobject][ordered]@{
        Esquema = $Script:EsquemaSnapshot; Ferramenta = $Script:AppNome; Versao = $Script:Versao; RunId = $Script:Estado.RunId
        Fechado = $false
        Codigo = [pscustomobject][ordered]@{ ScriptHash = (Get-HashCodigoExecucao); ConfigHash = $(if ($Script:Estado.ConfigOrigem -and (Test-Path -LiteralPath $Script:Estado.ConfigOrigem)) { Get-HashArquivo -Caminho $Script:Estado.ConfigOrigem } else { $null }); ConfigOrigem = $Script:Estado.ConfigOrigem }
        Modo = $Script:Estado.ModoEfetivo; Interface = $Interface; SimulacaoGlobal = [bool]$Script:Estado.Simulacao
        SimulacaoNaSessao = [bool](@($Script:RegistroOperacoes | Where-Object { $_.Natureza -eq 'Simulada' }).Count -or @($planos | Where-Object { (Get-NaturezaPlano $_) -eq 'Simulada' }).Count -or $Script:Estado.Simulacao)
        Contexto = [pscustomobject][ordered]@{
            Computador = $(if ($amb) { $amb.Computador } else { $null }); SistemaOperacional = $(if ($amb) { ('{0} (build {1})' -f $amb.SO, $amb.Build) } else { $null })
            Geracao = $(if ($amb) { $amb.Geracao } else { $null }); TipoIngresso = $(if ($amb) { $amb.TipoIngresso } else { $null }); Dominio = $(if ($amb -and $amb.PSObject.Properties['DominioDNS']) { $amb.DominioDNS } else { $null })
            ContextoElevado = $(if ($amb) { [bool]$amb.Administrador } else { $null }); ContaSessao = $contaSessao; ContaExecucao = $contaExec
            AutoridadeSessao = $autSessao; DominioMaquina = $domMaq   # 7.10 (F6)
        }
        Tempo = [pscustomobject][ordered]@{
            InicioCivil = $ini.ToString('o'); TerminoCivil = $term.ToString('o'); InicioUtc = $ini.ToUniversalTime().ToString('o'); TerminoUtc = $term.ToUniversalTime().ToString('o')
            DuracaoSegundos = $Duracao.Segundos; Duracao = $Duracao.Texto; FonteDuracao = $Duracao.Fonte
            TerminoRegistrado = $(if ($Script:Estado.Termino) { ([datetime]$Script:Estado.Termino).ToString('o') } else { $null })   # 7.9 — o término oficial (só no relatório final)
        }
        Resultado = [pscustomobject][ordered]@{
            Status = $Script:Estado.StatusFinal; CodigoSaida = $Script:Estado.ExitCodeFinal
            Motivos = @(Get-MotivosResultado -Estado $Script:Estado -Stats $Script:Stats -ModulosDetalhe $Script:ModulosDetalhe)
            ReinicioPendente = [bool]$reinicio.Count; ReinicioPendenteModulos = @($reinicio); Cancelado = [bool]$Script:Estado.Cancelado
        }
        Metricas = [pscustomobject][ordered]@{
            Realizado = [pscustomobject][ordered]@{
                ArquivosRemovidos = $Script:Stats.ArquivosRemovidos; BytesArquivosRemovidos = [long]$Script:Stats.EspacoLiberado; ArquivosIgnorados = $Script:Stats.ArquivosIgnorados
                PerfisRemovidos = $tot.PerfisRemovidos; ContasLocaisRemovidas = $tot.ContasLocaisRemovidas; UsuariosExcluidos = $Script:Stats.UsuariosExcluidos
                BackupsCriadosVerificados = $Script:Stats.BackupsCriados; UsuariosAbortados = $Script:Stats.UsuariosAbortados; UsuariosComFalha = $Script:Stats.UsuariosComFalha
                PerfisJaAusentes = $tot.PerfisJaAusentes; ContasLocaisJaAusentes = $tot.ContasLocaisJaAusentes   # 7.11 (Q4)
            }
            Simulado = [pscustomobject][ordered]@{
                ArquivosRemovidos = $ss.ArquivosRemovidos; BytesArquivosRemovidos = [long]$ss.EspacoLiberado; PerfisRemovidos = $tot.PerfisSimulados; ContasLocaisRemovidas = $tot.ContasLocaisSimuladas
                UsuariosExcluidos = $ss.UsuariosExcluidos; BackupsPlanejados = $ss.BackupsCriados; UsuariosSelecionados = $ss.UsuariosSelecionados
            }
            Analise = [pscustomobject][ordered]@{
                ArquivosAnalisados = $Script:Stats.ArquivosAnalisados; PastasAnalisadas = $Script:Stats.PastasAnalisadas; UsuariosAnalisados = $Script:Stats.UsuariosAnalisados
                UsuariosCandidatos = $Script:Stats.UsuariosElegiveis; UsuariosSelecionados = $Script:Stats.UsuariosSelecionados
            }
            NotaEspaco = 'BytesArquivosRemovidos é a SOMA dos tamanhos dos arquivos removidos (processado); a variação real do espaço livre da unidade não é medida (outros processos também gravam).'
            # 7.11 (Q4/Q5) — efeitos sobre os alvos de perfil/conta de TODA a sessão, pela projeção central
            Efeitos = (Get-ResumoEfeitosAlvos -Itens @(foreach ($pl in $planos) { @($pl.Itens) }))
        }
        Contadores = $Script:Stats   # 7.9 (R3) — TODOS os contadores reais no fechamento (fonte do campo legado Metricas)
        Operacoes = @($Script:RegistroOperacoes)
        Modulos = @($mods)
        ModulosStatus = $Script:Modulos   # 7.9 (R3) — campo legado Modulos (nome -> status)
        # 7.10 — plano que é uma sessão da SELEÇÃO: DetalheAlvos = 'Selecao' (o detalhe completo por alvo está em Selecao; sem repetição)
        Planos = @(foreach ($pl in $planos) {
            $ehSel = [bool](@(@($Script:Estado.SelecoesSemBackup) | Where-Object { $_ -and $_.Plano -and
                ([object]::ReferenceEquals($_.Plano, $pl) -or
                 ($_.Plano.OperationId -and $pl.OperationId -and "$($_.Plano.OperationId)" -ceq "$($pl.OperationId)")) }).Count)
            [pscustomobject][ordered]@{
            OperationId = $(if ($pl.PSObject.Properties['OperationId']) { $pl.OperationId } else { $null }); Natureza = (Get-NaturezaPlano $pl)
            Escopo = $pl.Escopo; Origem = $pl.Origem; Modo = $pl.Modo; StatusConsultaAD = $pl.StatusConsultaAD; ADConsultado = [bool]$pl.ADConsultado; InicioParedeUtc = $pl.InicioParedeUtc
            Contadores = $(if ($pl.PSObject.Properties['Contadores']) { $pl.Contadores } else { $null }); DetalheAlvos = $(if ($ehSel) { 'Selecao' } else { $null })
            Itens = @(@($pl.Itens) | Where-Object { $_ } | ForEach-Object { Get-ResumoItemPlano $_ -ResultadoNaSelecao:$ehSel }) } })
        Backups = @($Script:Estado.Backups)
        Erros = @($Script:Mensagens.Erros); Avisos = @($Script:Mensagens.Avisos)
        Artefatos = [pscustomobject][ordered]@{ Log = $Script:Estado.LogFile; Json = $arqJson }
        # 7.9 (R3) — contexto da execução que o JSON legado lia do estado vivo
        Execucao = [pscustomobject][ordered]@{
            Interface = $Interface; ConfigOrigem = $Script:Estado.ConfigOrigem; ConfigDegradada = [bool]$Script:Estado.ConfigDegradada
            ConfigVersao = $(if ($Script:Config) { $Script:Config.VersaoConfig } else { $null }); Tarefas = @($Script:Estado.TarefasExec)
            PastaLogControlada = $Script:Estado.PastaLogControlada
            Assinatura = [pscustomobject][ordered]@{ Exigida = [bool]$(if ($Script:Config) { $Script:Config.ExigirAssinaturaValida } else { $false }); Valida = $Script:Estado.AssinaturaOk }
            PreVoo = $Script:Estado.PreVoo
            ReferenciaTemporal = [pscustomobject][ordered]@{ Confiavel = [bool]$Script:Estado.ReferenciaTemporalConfiavel; Motivo = $Script:Estado.MotivoReferenciaTemporal; Evidencia = $Script:Estado.EvidenciaTemporal }
            Navegadores = @($Script:Estado.NavegadoresDetectados)
        }
        PoliticasPerfis = $Script:Estado.PoliticasPerfis   # 7.9 (R3) — último plano (campo legado), destacado no fechamento
        # 7.9 — sessões da SELEÇÃO SEM BACKUP: critério, contagens reconciliadas, pré-seleção, escolha final e resultado por alvo
        Selecao = @(@($Script:Estado.SelecoesSemBackup) | Where-Object { $_ } | ForEach-Object { ConvertTo-ResumoSelecaoRelatorio -Selecao $_ } | Where-Object { $_ })
        PoliticaInativosAD = $Script:Estado.PoliticaInativosAD
        Equipamento = (ConvertTo-EquipamentoRelatorio -Modelo $Script:Estado.Equipamento)   # 7.3.7 — esquema 6
        # 8.0.0 — esquema 7: o índice (só com a opção 7 ou a 17), a análise (17), os programas (18) e o atendimento (19)
        Saude = (Get-SaudeSnapshot)   # só LÊ os modelos das opções 7 e 17 guardados no estado
        Analise = (ConvertTo-AnaliseRelatorio -Modelo $Script:Estado.Analise)
        Programas = (ConvertTo-ProgramasRelatorio -Modelo $Script:Estado.Programas)
        Atendimento = (ConvertTo-AtendimentoRelatorio -Atendimento $Script:Estado.Atendimento)
        Privacidade = [pscustomobject][ordered]@{
            Conteudo = 'Relatório de AUDITORIA LOCAL: contém identidades necessárias à auditoria (contas, SIDs, caminhos de perfil, nome do computador e do domínio).'
            AcessoEsperado = 'Administradores deste computador e a equipe de suporte responsável; guarde-o na pasta de log protegida.'
            Telemetria = 'A telemetria (opcional) envia uma cópia com identidades MASCARADAS; este arquivo local não é mascarado.'
        }
    }
}

function Copy-ObjetoProfundo {
    <#
      PURA (7.9, R3): cópia PROFUNDA e DESTACADA de um valor — nenhuma parte da
      cópia aponta para objetos vivos do estado. Folhas: $null, texto, número e
      booleano iguais; data/DateTimeOffset -> texto ISO 8601 ('o'), igual nos
      dois motores; TimeSpan -> 'c'; Guid, versão, URI, enum, caractere -> texto.
      Dicionário -> [ordered] na mesma ordem (chaves em texto); lista -> object[];
      PSCustomObject -> [pscustomobject] com as mesmas propriedades. Qualquer
      outro objeto .NET (e o que passar de -Profundidade) vira texto, como o
      ConvertTo-Json faz no limite: o snapshot nunca carrega objetos do sistema.
    #>
    param($Valor, [int]$Profundidade = 20)
    if ($null -eq $Valor) { return $null }
    if ($Valor -is [string] -or $Valor -is [bool]) { return $Valor }
    if ($Valor -is [int] -or $Valor -is [long] -or $Valor -is [double] -or $Valor -is [decimal] -or $Valor -is [single] -or
        $Valor -is [int16] -or $Valor -is [byte] -or $Valor -is [sbyte] -or $Valor -is [uint16] -or $Valor -is [uint32] -or $Valor -is [uint64]) { return $Valor }
    if ($Valor -is [datetime] -or $Valor -is [datetimeoffset]) { return $Valor.ToString('o', [Globalization.CultureInfo]::InvariantCulture) }
    if ($Valor -is [timespan]) { return $Valor.ToString('c') }
    if ($Valor -is [enum] -or $Valor -is [char] -or $Valor -is [guid] -or $Valor -is [version] -or $Valor -is [uri]) { return "$Valor" }
    if ($Profundidade -le 0) { return "$Valor" }
    if ($Valor -is [System.Collections.IDictionary]) {
        $o = [ordered]@{}
        foreach ($k in @($Valor.Keys)) { $o["$k"] = Copy-ObjetoProfundo -Valor $Valor[$k] -Profundidade ($Profundidade - 1) }
        return $o
    }
    if ($Valor -is [System.Management.Automation.PSCustomObject]) {
        $o = [ordered]@{}
        foreach ($p in @($Valor.PSObject.Properties | Where-Object { $_.MemberType -eq 'NoteProperty' })) { $o[$p.Name] = Copy-ObjetoProfundo -Valor $p.Value -Profundidade ($Profundidade - 1) }
        return [pscustomobject]$o
    }
    if ($Valor -is [System.Collections.IEnumerable]) {
        $l = New-Object System.Collections.ArrayList
        foreach ($x in $Valor) { [void]$l.Add((Copy-ObjetoProfundo -Valor $x -Profundidade ($Profundidade - 1))) }
        return , $l.ToArray()
    }
    return "$Valor"
}

function ConvertTo-TextoCanonicoSnapshot {
    <# PURA (7.9, R3): texto CANÔNICO (JSON compacto, mesma ordem) de um snapshot destacado — a base do hash de integridade. #>
    param([Parameter(Mandatory = $true)]$Snapshot)
    return ($Snapshot | ConvertTo-Json -Depth 32 -Compress)
}

function Get-HashTextoSnapshot {
    <# PURA (7.9, R3): SHA-256 (UTF-8, hexadecimal maiúsculo) de um texto. #>
    param([string]$Texto)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return (($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes("$Texto")) | ForEach-Object { $_.ToString('X2') }) -join '') } finally { $sha.Dispose() }
}

function Close-SnapshotExecucao {
    <#
      7.8 — FECHA o snapshot da execução UMA vez; chamadas seguintes não o refazem.
      7.9 (R3) — o fechamento DESTACA o snapshot do estado vivo
      (Copy-ObjetoProfundo: nenhuma referência compartilhada com operações,
      backups, planos, contadores ou ambiente) e guarda o texto canônico e o
      SHA-256. Cada chamada devolve uma CÓPIA (Get-SnapshotFechado): quem altera
      o que recebeu não altera a evidência, e quem altera o estado depois do
      fechamento também não. Publicações (JSON, HTML) ficam à parte
      ($Script:Estado.Publicacoes).
    #>
    param([object]$Duracao = $null, [object]$TerminoCivil = $null)
    if (-not $Script:Estado.Fechamento) {
        $arvore = Copy-ObjetoProfundo -Valor (New-SnapshotExecucao -Duracao $Duracao -TerminoCivil $TerminoCivil)
        $arvore.Fechado = $true
        $can = ConvertTo-TextoCanonicoSnapshot -Snapshot $arvore
        $Script:Estado.Fechamento = $arvore
        $Script:Estado.FechamentoCanonico = $can
        $Script:Estado.FechamentoSha256 = Get-HashTextoSnapshot -Texto $can
    }
    return (Get-SnapshotFechado)
}

function Get-SnapshotFechado {
    <#
      7.9 (R3) — CÓPIA do snapshot fechado (ou $null se a execução não foi
      fechada). Antes de copiar, confere que o snapshot guardado continua
      idêntico ao texto canônico do fechamento (SHA-256): alteração depois do
      fechamento => ERRO e nenhum artefato é gerado a partir dele.
    #>
    $f = $Script:Estado.Fechamento
    if (-not $f) { return $null }
    $agora = Get-HashTextoSnapshot -Texto (ConvertTo-TextoCanonicoSnapshot -Snapshot $f)
    if ($agora -cne "$($Script:Estado.FechamentoSha256)") {
        throw ('snapshot fechado ALTERADO depois do fechamento (SHA-256 {0} -> {1}): a evidência da execução não é mais confiável — artefato NÃO gerado' -f $Script:Estado.FechamentoSha256, $agora)
    }
    return (Copy-ObjetoProfundo -Valor $f)
}

function ConvertTo-ObjetoRelatorioJson {
    <#
      PURA (7.9, R3): objeto do relatório JSON a partir SOMENTE do snapshot —
      os campos de sempre (mesmos nomes e significados) e as seções do esquema
      atual. Antes (7.8) parte dos campos legados lia o estado vivo na hora de
      serializar (Metricas, Computador, Modulos...): o mesmo JSON podia mostrar
      números diferentes do snapshot.
    #>
    param([Parameter(Mandatory = $true)]$Snapshot)
    $s = $Snapshot; $x = $s.Execucao; $m = $s.Contadores; $ss = $s.Metricas.Simulado
    $rel = [ordered]@{
        RunId          = $s.RunId
        Esquema        = $s.Esquema
        Versao         = $s.Versao
        ScriptHash     = $s.Codigo.ScriptHash
        ConfigHash     = $s.Codigo.ConfigHash
        Computador     = $s.Contexto.Computador
        SistemaOperacional = $s.Contexto.SistemaOperacional
        Geracao        = $s.Contexto.Geracao
        TipoIngresso   = $s.Contexto.TipoIngresso
        Modo           = $s.Modo
        Interface      = $x.Interface
        Simulacao      = $s.SimulacaoGlobal
        ContextoElevado= $s.Contexto.ContextoElevado
        # 7.10 (F6) — identidades SEPARADAS (esquema 4; antes só o HTML as mostrava): conta da sessão, conta de execução (token),
        # autoridade da sessão e domínio da máquina. Relatório de auditoria LOCAL (ver Privacidade)
        Identidade     = [ordered]@{ ContaSessao = $s.Contexto.ContaSessao; ContaExecucao = $s.Contexto.ContaExecucao
                                     AutoridadeSessao = $(if ($s.Contexto.PSObject.Properties['AutoridadeSessao']) { $s.Contexto.AutoridadeSessao } else { $null })
                                     DominioMaquina = $(if ($s.Contexto.PSObject.Properties['DominioMaquina']) { $s.Contexto.DominioMaquina } else { $null }) }
        ConfigOrigem   = $x.ConfigOrigem
        ConfigDegradada= $x.ConfigDegradada
        Tarefas        = @($x.Tarefas)
        SimulacaoNaSessao = $s.SimulacaoNaSessao
        Inicio         = $s.Tempo.InicioCivil
        Termino        = $s.Tempo.TerminoRegistrado
        StartTime      = $s.Tempo.InicioCivil
        EndTime        = $(if ($s.Tempo.TerminoRegistrado) { $s.Tempo.TerminoRegistrado } else { $s.Tempo.TerminoCivil })
        Duration       = $s.Tempo.Duracao
        DuracaoSegundos= $s.Tempo.DuracaoSegundos
        Status         = $s.Resultado.Status
        ExitCode       = $s.Resultado.CodigoSaida
        Modulos        = $s.ModulosStatus
        ModulosDetalhe = @($s.Modulos)
        Metricas       = [ordered]@{
            ArquivosAnalisados = $m.ArquivosAnalisados; ArquivosRemovidos = $m.ArquivosRemovidos; ArquivosIgnorados = $m.ArquivosIgnorados
            PastasAnalisadas = $m.PastasAnalisadas; BytesLiberados = $(if ($null -ne $m.EspacoLiberado) { [long]$m.EspacoLiberado } else { [long]0 })
            UsuariosAnalisados = $m.UsuariosAnalisados; UsuariosCandidatos = $m.UsuariosElegiveis; UsuariosSelecionados = $m.UsuariosSelecionados
            UsuariosExcluidos = $m.UsuariosExcluidos; UsuariosAbortados = $m.UsuariosAbortados; UsuariosComFalha = $m.UsuariosComFalha
            BackupsCriados = $m.BackupsCriados; PermissoesNegadas = $m.PermissoesNegadas; Erros = $m.Erros; Avisos = $m.Avisos
        }
        MetricasSimuladas = [ordered]@{
            ArquivosRemovidos = $ss.ArquivosRemovidos; BytesLiberados = $ss.BytesArquivosRemovidos; UsuariosSelecionados = $ss.UsuariosSelecionados
            UsuariosExcluidos = $ss.UsuariosExcluidos; PerfisRemovidos = $ss.PerfisRemovidos; ContasLocaisRemovidas = $ss.ContasLocaisRemovidas; BackupsPlanejados = $ss.BackupsPlanejados
        }
        MetricasSessao = $s.Metricas
        Resultado      = $s.Resultado
        Tempo          = $s.Tempo
        Operacoes      = @($s.Operacoes)
        HistoricoPoliticas = @($s.Planos)
        Backups        = @($s.Backups)
        Privacidade    = $s.Privacidade
        Assinatura     = $x.Assinatura
        Navegadores    = @($x.Navegadores)
        PoliticaInativosAD = $s.PoliticaInativosAD
        PoliticasPerfis = $s.PoliticasPerfis
        ConfigVersao   = $x.ConfigVersao
        PreVoo         = $x.PreVoo
        ReferenciaTemporal = $x.ReferenciaTemporal
        PastaLogControlada = $x.PastaLogControlada
        Erros          = @($s.Erros)
        Avisos         = @($s.Avisos)
        Log            = $s.Artefatos.Log
        # 7.8 — o JSON não declara o que acontece DEPOIS dele (HTML, telemetria): esses estados ficam no log e no console
        Artefatos      = [ordered]@{ Log = $s.Artefatos.Log; Json = $s.Artefatos.Json; PublicacoesPosteriores = 'registradas no log e no resumo do console (o JSON é publicado antes delas)' }
    }
    if ($s.PSObject.Properties['Selecao'] -and @($s.Selecao).Count) { $rel.Selecao = $s.Selecao }   # 7.9 — seleção de perfis SEM BACKUP (quando houve)
    if ($s.PSObject.Properties['Equipamento'] -and $s.Equipamento) { $rel.Equipamento = $s.Equipamento }   # 7.3.7 — diagnóstico da opção 7 (quando houve)
    # 8.0.0 — esquema 7: cada seção só quando houve (índice de saúde, opções 17, 18 e 19)
    foreach ($k in @('Saude', 'Analise', 'Programas', 'Atendimento')) { if ($s.PSObject.Properties[$k] -and $s.$k) { $rel[$k] = $s.$k } }
    return $rel
}
