#Requires -Version 5.1
<#
.SYNOPSIS
    7.8 — alterações DECLARADAS de funções existentes, por versão (função -> motivo).

.DESCRIPTION
    As suítes de PARIDADE comparam o texto de cada função com a impressão de uma
    versão anterior (Tests\impressao-funcoes-v<versão>.json):
      - Revisao760 M10 contra a 7.5.0 (lista própria: alterações da 7.6);
      - Revisao770 V1  contra a 7.6.0 (lista própria: alterações da 7.7);
      - Revisao780 V1  contra a 7.7.0 (lista própria: a da 7.8.0 abaixo);
      - Revisao790 V1  contra a 7.8.0 (lista própria: a da 7.9.0 abaixo);
      - Revisao791 V1  contra a 7.9.0 (lista própria: a da 7.9.1 abaixo — a divisão
        das seções 2, 10, 14 e 20 só MOVE funções, sem mudar o texto);
      - Revisao7100 V1 contra a 7.9.0 (a 7.9.1 foi etapa interna, sem pacote: lista
        própria = 7.9.1 + 7.10.0 abaixo);
      - Revisao7101 V1 contra a 7.10.0 (lista própria: a da 7.10.1 abaixo — correção
        dos quatro defeitos da revisão da 7.10.0, M1–M4);
      - Revisao7110 V2 contra a 7.10.1 (lista própria: a da 7.11.0 abaixo — QA da
        7.10.1, Q1–Q7, projeção central, entradas e painel/relatório; V2 também
        exige que só as declaradas mudem de ASSINATURA);
      - Revisao7111 V2 contra a 7.11.0 (lista própria: a da 7.11.1 abaixo — defeitos
        encontrados na revalidação da 7.11.0, D1–D5; nenhuma função nova);
      - Revisao7120 V2 contra a 7.11.1 (lista própria: a da 7.12.0 abaixo — QA da
        7.11.1, N1–N4, e refinamentos; seis auxiliares novos, cinco funções
        movidas entre partes, nenhuma assinatura existente alterada).
    7.10 — também as funções NOVAS ($Script:FuncoesNovasPorVersao) e as constantes
    de primeiro nível alteradas ou novas ($Script:AtribuicoesPorVersao), cada uma
    com o motivo: uma suíte de versão anterior aceita as novas de versões
    POSTERIORES (Get-FuncoesNovasPosteriores / Get-AtribuicoesPosteriores) e
    continua reprovando o que não foi declarado.
    Cada suíte exige a SUA lista exatamente (mudou sem declaração ou declarada sem
    mudança => reprova) e aceita, além dela, as alterações declaradas pelas
    versões POSTERIORES (Get-AlteracoesPosteriores) — a cadeia de paridade
    7.5 -> 7.6 -> 7.7 -> 7.8 -> 7.9 -> 7.9.1 -> 7.10.0 -> 7.10.1 -> 7.11.0 -> 7.11.1 -> 7.12.0 continua inteira, cada elo com a sua justificativa.
#>

$Script:AlteracoesDeclaradasPorVersao = [ordered]@{
    '7.8.0' = [ordered]@{
        'Get-ManifestoPasta'              = 'QA-01: classificação nuvem ANTES de reparse (placeholder do OneDrive não some do manifesto); vínculos (junction/symlink) listados; reparse desconhecido registrado'
        'Backup-UserProfile'              = 'QA-01: mesmo crivo (completo, nuvem, EFS, reparse) para origem B, 2ª tentativa e destino; manifesto gravado/conferido ANTES do nome final; vínculos na evidência'
        'Remove-ContaLocalSemPerfil'      = 'QA-04: processos do SID consultados antes da remoção (vivo ou não confiável => preservada); QA-03: remoção simulada conta à parte'
        'Get-EvidenciaAtividadeAD'        = 'QA-05: prazo da rodada e ESC verificados antes da topologia e de cada busca do objeto (antes só antes do lastLogon)'
        'Get-PrivilegioContaAD'           = 'QA-05: prazo e ESC antes da topologia, da busca do objeto e dos grupos (tokenGroups)'
        'Invoke-RevalidacaoImediata'      = 'QA-05: a revalidação antes da remoção tem prazo próprio quando não há rodada ativa'
        'ConvertTo-TextoMascarado'        = 'QA-02: SID base sem RID, DN, UNC, fronteira de palavra Unicode e identidades de qualquer tamanho; continua aceitando texto JSON'
        'Get-IdentidadesTelemetria'       = 'QA-02: identidades colhidas também dos planos e do histórico (Get-IdentidadesObjeto)'
        'Get-PacoteTelemetria'            = 'QA-02: máscara ESTRUTURAL do objeto (chaves e códigos intactos, JSON sempre válido); mesmo formato (Esquema 1)'
        'Send-TelemetriaManutencao'       = 'QA-02: o token nunca vai para o log nem para o motivo, mesmo ecoado pelo coletor no erro'
        'Clear-TargetFolder'              = 'QA-03: contadores pela natureza (real × simulada) e operação registrada (OperationId)'
        'Remove-FirefoxPersonalDataSafely'= 'QA-03: remoção simulada soma no contador simulado'
        'Remove-UserProfileControlled'    = 'QA-03: remoção simulada soma no contador simulado'
        'Start-Simulation'                = 'QA-03: o resumo da opção 9 é o que ESTA simulação contou (contadores simulados)'
        'Get-AvaliacaoPerfis'             = 'QA-07: o plano entra no histórico da sessão; totais de perfis da SESSÃO (nunca reescritos pela última avaliação)'
        'Invoke-PoliticasPerfis'          = 'QA-07: plano bloqueado no histórico; selecionados da sessão por natureza'
        'Get-AvaliacaoUsoLocal'           = 'A10 (bordas): data de último uso "zero"/sentinela (FILETIME 0, DateTime.MinValue, antes de 1990) é AUSÊNCIA de prova (SemFonte), nunca uso antigo que levaria à Local365 sem backup'
        'Get-ModeloContextoIdentidade'    = 'QA-08: consulta AD incompleta com remoções diz quantos foram removidos e quantos não confirmados ficaram preservados; painel 7.8: rótulos "Domínio da máquina:" (valor = domínio DNS) e "Conta da sessão:"'
        'Write-JsonReport'                = 'QA-06/snapshot: JSON a partir do snapshot (campos de sempre + esquema 2), duração monotônica, publicação registrada'
        'Write-FinalReport'               = 'Snapshot fechado UMA vez para console, JSON e HTML; resumo na ordem pedida; HTML opcional; duração monotônica (QA-06)'
        'Invoke-ManutencaoWindows'        = '7.8: parâmetro -RelatorioHtml publicado no escopo do módulo'
        'Request-Elevacao'                = '7.8: a instância elevada recebe também -RelatorioHtml'
        # painel do console pela proposta HTML (Proposta-painel-relatorio-v7.7.0.html) e fallback ASCII
        'Get-ModeloCabecalho'             = 'Painel 7.8: só o comentário (separadores " · " da proposta); o modelo é o mesmo'
        'Add-LinhasCabecalho'             = 'Painel 7.8: separador " · " na linha do computador e em "v<versão> · Interface técnica"'
        'Get-ModeloPainel'                = 'Painel 7.8: título "Segurança do dispositivo"; "Consulta às HH:mm · há N min · válida até HH:mm · somente leitura" (forma média sem "somente leitura")'
        'Add-LinhasPainel'                = 'Painel 7.8: item, depois o marcador, depois o texto; forma média do status quando a completa não cabe; dica da opção 7 vai para o rodapé'
        'Get-ModeloPoliticas'             = 'Painel 7.8: regra | backup ("SEM BACKUP") | nota; modo "avaliação · exclusão bloqueada"; resumo com candidatos/autorizados/protegidos/indeterminados'
        'Add-LinhasPoliticas'             = 'Painel 7.8: colunas regra(18) | backup(20) | nota e o marcador quando couber'
        'Get-ModeloMenuTecnico'           = 'Painel 7.8: subtítulos (Descricao) dos itens; notas unidas por " · "; terceiro nível de nota (TextoMinimo) para 80x20'
        'Add-CelulasItemMenu'             = 'Painel 7.8: subtítulo do item (-ComDescricao) e tentativa Texto -> curto -> mínimo'
        'Add-LinhasMenu'                  = 'Painel 7.8: repassa -ComDescricao'
        'Format-TelaPrincipal'            = 'Painel 7.8: rodapé "Diagnóstico e evidências completos: opção 7 · Log: <nome>"; separador " · "; subtítulos só no nível 0'
        'Write-LinhasTela'                = 'Acessibilidade 7.8: fallback ASCII (Estado.TelaAscii) aplicado ao texto de cada segmento; cores inalteradas'
        'Initialize-TemaCores'            = 'Acessibilidade 7.8: decide e registra o fallback ASCII (MW_TELA_ASCII, TelaAscii, codificação do console)'
    }
    '7.9.0' = [ordered]@{
        'Get-EvidenciaAtividadeAD'        = 'R2: saldo monotônico em cada etapa (Get-EtapaAD), resposta tardia descartada, conferência final do prazo; busca do objeto compartilhada na rodada (cache por SID)'
        'Get-PrivilegioContaAD'           = 'R2: idem — topologia, busca e tokenGroups limitados ao saldo; prazo conferido antes da decisão; busca da rodada compartilhada'
        'Get-InterrupcaoConsultaAD'       = 'R2: prazo com ">=" (agora = prazo já é interrupção)'
        'Read-ObjetoADPorSid'             = 'R2: repassa o timeout da etapa ao executor com tempo-limite SEM +5 s'
        'Read-LastLogonDC'                = 'R2: idem (sem +5 s)'
        'Read-GruposTokenAD'              = 'R2: idem (sem +5 s)'
        'Read-LastLogonDCLote'            = 'R2: idem no lote paralelo (sem +5 s)'
        'Invoke-RevalidacaoImediata'      = 'R1: ramo da seleção sem backup — evidência nova sem cache (presença e privilégio), mesmo critério confirmado (-Ramo), senão [REPLANEJAR]'
        'Remove-UserProfileControlled'    = 'R1: -Politica SemBackupSelecao — só o perfil (conta local preservada), sem backup, nunca encerra processo, critério exigido; nunca vira outra regra'
        'Assert-OperationAllowed'         = 'R1: a seleção sem backup nunca remove CONTA (defesa em profundidade)'
        'Get-ContasLocaisMap'             = 'R1: Origem (PrincipalSource) — conta Microsoft não comprova "fora do AD"'
        'Get-DecisaoAutorizacaoExclusao'  = 'R1: aceita SemBackupSelecao'
        'Get-AutorizacaoRegra'            = 'R1: regra SemBackupSelecao com consentimento próprio e versionado ([TRAVA]/[CONSENTIMENTO]); identidade local sem PermitirRemoverContaLocal (não remove conta)'
        'ConvertTo-RegraPerfil'           = 'R1: SemBackupSelecao nunca vira outra regra'
        'Get-DecisaoPoliticaPerfil'       = 'R1: -Contexto SemBackupSelecao (mesmo ponto de entrada; padrão inalterado)'
        'Test-ConfigCoerencia'            = 'R1: regra listada entre as ligadas; aviso de consentimento de outra versão'
        'Disable-OperacoesDestrutivas'    = 'R1: config degradada desliga também PermitirSelecaoSemBackup'
        'Show-MenuTecnico'                = 'R1: opção 13 = seleção sem backup (mesmo fluxo do item 3 da opção 5)'
        'Show-MenuPoliticas'              = 'R1: item 3 = seleção; itens 4/5 (sem backup que contornava o seletor) saíram, com mensagem'
        'Add-LinhasMenuPoliticas'         = 'R1: submenu 1, 2, 3 (seleção), 0; AD/365 só por CLI/RMM'
        'Get-ModeloMenuTecnico'           = 'R1: rótulo e nota da 13 pela autorização da seleção (-AutorizacaoSelecao); nota da 5 pelas regras do submenu'
        'Get-ModeloMenuAtual'             = 'R1: repassa a autorização da seleção'
        'Get-AutorizacoesPoliticasAtual'  = 'R1: inclui SemBackupSelecao'
        'Get-ModeloPoliticas'             = 'R1: linhas Local180 · seleção sem backup · AD/365 (só CLI/RMM); resumo da última seleção'
        'Get-ModeloPoliticasAtual'        = 'R1: última avaliação = a mais recente entre políticas e seleção'
        'Add-LinhasPoliticas'             = 'R1: forma compacta marca a linha CLI/RMM'
        'Show-Configuracoes'              = 'R1: item 18 — consentimento da seleção com o critério na tela e confirmação SEM BACKUP'
        'Reset-RegistroOperacoes'         = 'R1/R3: zera também as sessões da seleção'
        'New-SnapshotExecucao'            = 'R3: campos do JSON legado capturados no snapshot (contadores, módulos, execução, políticas); R1: seção Selecao'
        'Close-SnapshotExecucao'          = 'R3: fechamento destacado (cópia profunda) com texto canônico e SHA-256'
        'Write-JsonReport'                = 'R3: JSON só a partir do snapshot fechado (ConvertTo-ObjetoRelatorioJson); falha registrada como publicação'
        'Get-TotaisPerfisSessao'          = 'R1: alvo da seleção sem backup nunca conta como conta local removida'
        'Get-LinhasRelatorioFinal'        = 'R1: linha por sessão da seleção sem backup'
        'ConvertTo-RelatorioHtml'         = 'R1: seção da seleção sem backup (reconciliação e alvos); CSS h3'
    }
    '7.9.1' = [ordered]@{
        'Get-PrivilegioContaAD'           = 'motivo da interrupção (prazo/ESC) descreve a INTERRUPÇÃO, não "adaptador LDAP indisponível" (texto herdado da 7.8; o código AD_PRAZO_ESGOTADO/AD_CANCELADO e a decisão já eram os certos)'
    }
    '7.10.0' = [ordered]@{
        # F1 — integridade do inventário reaplicada na revalidação
        'Merge-InventarioPerfis'          = 'F1: SID com mais de um perfil no provedor => Inconsistente [INVENTARIO_AMBIGUO] (contrato comum, reaplicado ao alvo na revalidação)'
        'Invoke-RevalidacaoImediata'      = 'F1: integridade ATUAL do alvo (Get-IntegridadeAlvoAtual) antes do efeito na seleção sem backup; F3: motivo e etapa de cada aborto em -Diagnostico'
        # F2 — prova de ausência no AD
        'Get-AvaliacaoPresencaAD'         = 'F2: prova POSITIVA x NEGATIVA; ausência só com TODAS as réplicas graváveis respondendo vazio; divergência, RODC, limite, falha ou prova antiga => Indeterminado; esperados/respondentes/falhas/justificativa'
        'Get-EvidenciaPresencaAD'         = 'F2: consulta todas as réplicas graváveis (PDC primeiro, RODC fora, teto MaxDCsProvaAusenciaAD), para no primeiro objeto, cache só de prova positiva, servidor consultado registrado'
        'ConvertTo-ItemSelecao'           = 'F2: campos da prova (Esperados, Respondentes, Falhas, Justificativa); F3: ResultadoExecucao do alvo'
        'Add-LinhasDetalheItemSelecao'    = 'F2: linha "Réplicas graváveis" (esperadas/responderam/falhas) no detalhe do alvo'
        'Get-TextoPresencaRelatorio'      = 'F2: réplicas que responderam, falhas e justificativa da prova no relatório'
        # F3 — resultado tipado por alvo e etapa
        'Remove-UserProfileControlled'    = 'F3: resultado TIPADO por etapa (-Resultado); etapas em 10g (processos, conta, mecanismo, pós-condição); exceção marca a etapa como Erro e é relançada; retorno [bool] mantido'
        'Remove-ContaLocalSemPerfil'      = 'F3: -Resultado tipado por etapa; exceção marca a etapa como Erro'
        'Set-StatusModulo'                = 'F3: Conclusao (Completa/Parcial/Falha) separada do Efeito (Nenhum/Parcial/Confirmado) com quantidades; Realizado legado documentado'
        'Get-ContadoresPlano'             = 'F3: "Erro (etapa X)" e "Não removido (...)" contam como falha'
        'Get-ContadoresSelecao'           = 'F3: "Erro (etapa X)" e "Não removido (...)" contam como falha'
        'Invoke-PoliticasPerfis'          = 'F3: desfecho de cada alvo pelo resultado TIPADO do executor (Get-DesfechoAlvoExclusao), nunca por contadores; efeito parcial do módulo com quantidades'
        'Invoke-SelecaoSemBackup'         = 'F3: idem na seleção sem backup; efeito parcial com quantidades exatas'
        'ConvertTo-ItemSelecaoInventario' = 'F3: ResultadoExecucao (nulo até a execução) no item'
        'ConvertTo-ResumoSelecaoRelatorio'= 'F3: ResultadoExecucao por alvo no snapshot'
        'Get-ResumoItemPlano'             = 'F3: Revalidacao e ResultadoExecucao por alvo (não repetidos quando o plano é uma sessão da seleção)'
        # F4 — parser único da seleção
        'Expand-Selecao'                  = 'F4: invólucro do parser único ConvertFrom-TextoSelecao (TryParse, limites, validação antes de expandir)'
        'Expand-ComandoSelecao'           = 'F4: mesmo parser (intervalo invertido, tudo ou nada)'
        'Show-SeletorSemBackup'           = 'F4: entrada inválida (número/D/intervalo enorme) => mensagem; seleção e página mantidas'
        # F6 e painel principal
        'Get-ModeloIdentidade'            = 'F6: "Conta da sessão", "Conta de execução" e "Conta (sessão e execução)" (antes "Usuário da sessão"/"Executando como")'
        'Get-ModeloContextoIdentidade'    = 'F6: "Autoridade da sessão" (antes "Conta da sessão", que é a identidade completa)'
        'Get-ModeloMenuTecnico'           = 'F6: opções 5/13 "[SÓ AVALIAÇÃO] Avaliação disponível; remoção bloqueada" e, sem elevação, "[SEM ACESSO]"'
        'Get-ModeloCabecalho'             = 'painel: modo de execução sempre visível (ModoTexto); -Relatorio do encerramento'
        'Get-ModeloCabecalhoAtual'        = 'painel: modelo do relatório final (Get-ModeloRelatorioFinalAtual)'
        'Add-LinhasCabecalho'             = 'painel: modo na 1ª linha ("v<versão> · Interface · Modo")'
        'Add-LinhasContexto'              = 'F6: a partir de 100 colunas os rótulos completos quebram em linhas em vez de encolher'
        'Add-CelulasItemMenu'             = 'painel: recuo da nota encolhe para o marcador caber em janela estreita (nunca passa da largura)'
        'Format-TelaPrincipal'            = 'painel: linha do relatório final (JSON/HTML e destino) no rodapé'
        'Add-LinhasDetalhes'              = 'F6: rótulos da identidade; relatório final com o caminho completo'
        'Show-DetalhesDiagnostico'        = 'painel: relatório final nos detalhes da opção 7'
        'Show-Configuracoes'              = 'relatório: item 19 (JSON/HTML ao sair, nesta sessão; destino)'
        # relatório final
        'ConvertTo-ObjetoRelatorioJson'   = 'relatório: seção Identidade (sessão, execução, autoridade, domínio da máquina) — esquema 4'
        'New-SnapshotExecucao'            = 'F6: autoridade da sessão e domínio da máquina; plano da seleção referencia Selecao (DetalheAlvos)'
        'ConvertTo-RelatorioHtml'         = 'relatório: identidades separadas, etapas tipadas, envelope das publicações anteriores, alvos da seleção uma vez só'
        'ConvertTo-SecaoHtmlSelecao'      = 'relatório: etapas tipadas e motivos por etapa; linhas com o grupo dos filtros'
        'Get-LinhasRelatorioFinal'        = 'F3: efeito parcial com quantidades; publicação com caminho completo (também na falha) e SHA-256'
        'Write-FinalReport'               = 'relatório: envelope de publicações (JSON) entregue ao HTML'
        'Write-HtmlReport'                = 'relatório: -Publicacoes (envelope) repassado ao gerador'
        # refatoração por responsabilidade
        'Import-AppConfig'                = 'refatoração: só ORQUESTRA (Read-ArquivoConfigJson, ConvertFrom-ValorConfig, Resolve-AliasLogConfig, Get-AvisosFormatoConfig); mesmas mensagens, ordem e resultado'
    }
    '7.10.1' = [ordered]@{
        # M1 — só dígitos ASCII na entrada do operador
        'ConvertFrom-TextoSelecao'        = 'M1: números e faixas só com [0-9] ("\d" aceitava dígitos Unicode como "３" e o [long] lançava)'
        'ConvertTo-InteiroNaFaixa'        = 'M1: só [0-9] (Configurações e "D<n>" lançavam com dígito Unicode)'
        'Show-SeletorSemBackup'           = 'M1: "D<n>" só com dígitos ASCII; M4: -ModeloAnterior/-Mensagem (REPLANEJAR mantém as escolhas por chave e diz por que a tela voltou)'
        # M2 — relatório reconhece as ações da 7.10
        'Get-ClasseAlvoRelatorio'         = 'M2: "Erro (etapa X)" e "Não removido (...)" no grupo atencao (antes "avaliado")'
        'Get-TextoResultadoAlvo'          = 'M2: "Erro (etapa X)" e "Não removido (...)" com texto próprio (antes "Autorizado — não executado nesta etapa")'
        'Get-NaturezaPlano'               = 'M2: "Erro (etapa X)" e "Não removido (...)" são execução (Real); "Erro (simulação, ...)" é Simulada'
        'Get-LinhasRelatorioFinal'        = 'M2: falha/erro do executor contados à parte na linha de cada etapa (antes entravam em "preservado(s)")'
        # M3 — conta local sem perfil
        'Remove-ContaLocalSemPerfil'      = 'M3: comando de remoção que falha => etapa Efeito Falhou com o motivo (antes "Concluido"); pós-condição diz se a ausência foi apesar da falha'
        # M4 — replanejamento da seleção sem backup
        'Invoke-SelecaoSemBackup'         = 'M4: REPLANEJAR passa a tela anterior ao seletor (escolhas mantidas por chave) e a mensagem do porquê'
    }
    '7.11.0' = [ordered]@{
        # Q1 — ProfileList lido em parte nunca sustenta a integridade
        'Read-ProfileListRegistro'        = 'Q1: cada subchave lida à parte; falha registrada (Falhas, SID e motivo) => fonte INCOMPLETA; atributo ausente distinto de erro de acesso'
        'Merge-InventarioPerfis'          = 'Q1: entrada do ProfileList sem caminho conhecido de OUTRO SID => [INVENTARIO_ASSOCIACAO_DESCONHECIDA] (não prova unicidade)'
        'Get-IntegridadeAlvoInventario'   = 'Q1: o filtro do alvo mantém as entradas sem caminho e as falhas da fonte; Q2: devolve PerfilAtual (o objeto relido)'
        # Q2 — fotografia atual do perfil
        'Invoke-RevalidacaoImediata'      = 'Q2: a fotografia relida pela integridade é comparada com a que sustentou a decisão ([PERFIL_ALTERADO]) e devolvida ao executor'
        'Remove-UserProfileControlled'    = 'Q2: a última leitura antes do mecanismo é comparada inteira (Loaded, Special, último uso, SID, caminho); divergência => aborto sem efeito (ou falha no efeito se a conta já saiu)'
        # Q3 — tipo de réplica
        'Get-AvaliacaoPresencaAD'         = 'Q3: gravável só com RODC=$false booleano; tipo desconhecido => Indeterminado [PRESENCA_TIPO_REPLICA_DESCONHECIDO] (TiposDesconhecidos)'
        'Get-EvidenciaPresencaAD'         = 'Q3: comentário — réplica de tipo desconhecido é consultada (prova positiva), mas não prova ausência (mesma lista de consulta)'
        'Get-TopologiaDominioAD'          = 'Q3: msDS-isRODC só booleano/"TRUE"/"FALSE"; ausente, malformado ou ilegível => RODC nulo com ErroTipo e motivo em Erros; ClassificacaoCompleta'
        # Q4/Q5 — projeção central de efeitos
        'Get-DesfechoAlvoExclusao'        = 'Q4: JaAusente => "Já ausente"; pós-condição sem a etapa Efeito Concluido => "Ausente (efeito não confirmado)"; executor sem tipo continua "Removido" (adaptador)'
        'Get-ContadoresPlano'             = 'Q4/Q5: JaAusentes e NaoConfirmados pela projeção central (contadores de sempre inalterados)'
        'Get-ContadoresSelecao'           = 'Q4/Q5: JaAusentes e NaoConfirmados pela projeção central (contadores de sempre inalterados)'
        'Invoke-PoliticasPerfis'          = 'Q4: o texto do módulo acrescenta "já ausentes=" / "efeito não confirmado=" quando houver (texto de sempre mantido)'
        'Get-NaturezaPlano'               = 'projeção central: a natureza de cada alvo vem de Get-ProjecaoAlvoExclusao (mesma resposta para os rótulos da 7.10.1)'
        'Get-TotaisPerfisSessao'          = 'Q4: "Já ausente" conta à parte (PerfisJaAusentes/ContasLocaisJaAusentes), nunca como remoção'
        'New-SnapshotExecucao'            = 'Q4/Q5 (esquema 5, só acréscimos): Metricas.Efeitos e Realizado.PerfisJaAusentes/ContasLocaisJaAusentes'
        'Get-ResumoItemPlano'             = 'esquema 5 (só acréscimo): Projecao por alvo EXECUTADO (categoria, efeito, preservação, natureza, atenção; sem ação: null)'
        'Get-ClasseAlvoRelatorio'         = 'projeção central: o grupo vem de Get-ProjecaoAlvoExclusao (mesmos grupos; novo "jaausente")'
        'Get-TextoResultadoAlvo'          = 'Q4: textos próprios de "Já ausente" e "Ausente (efeito não confirmado)"'
        'Get-LinhasRelatorioFinal'        = 'cabeçalho neutro "EXECUÇÃO ENCERRADA"; linha dos efeitos nos alvos; "já ausente(s)" na linha de cada etapa; "concluído sem efeito novo"'
        'ConvertTo-RelatorioHtml'         = 'resumo "Efeitos desta execução"; filtros "Já ausentes" e por natureza; data-natureza na célula de resultado; "concluído sem efeito novo"'
        'ConvertTo-SecaoHtmlSelecao'      = 'data-natureza na célula de resultado (filtro por natureza também na seção da seleção)'
        'Get-ModeloContextoIdentidade'    = 'Q5: efeito/pós-condição desconhecidos e já ausentes nunca viram "perfis preservados"; Q6: finalidade da consulta (presença × atividade)'
        # Q6 — última consulta ao AD
        'Get-ModeloCabecalhoAtual'        = 'Q6: a consulta AD do cabeçalho é a ÚLTIMA entre políticas e seleção (Get-ModeloUltimaConsultaAD), não só a legada'
        # painel 80x25
        'Format-TelaPrincipal'            = 'painel: indicador curto do relatório final na tela compacta (junto da legenda ou se a altura sobrar)'
        # entradas — fim da entrada (EOF) e alias do log
        'Show-MenuDomestico'              = 'EOF (Read-Host $null) fecha o menu sem executar opção (antes redesenhava sem fim)'
        'Show-MenuTecnico'                = 'EOF (Read-Host $null) fecha o menu sem executar opção (antes redesenhava sem fim)'
        'Show-MenuPoliticas'              = 'EOF volta, como ENTER (Read-OpcaoOperador)'
        'Show-Configuracoes'              = 'EOF no menu ou em qualquer pergunta interna cancela sem alterar nada (antes (Read-Host).Trim() lançava)'
        'Show-SeletorSemBackup'           = 'EOF cancela a seleção sem backup (antes a tela se repetia sem fim)'
        'Show-UserSelection'              = 'EOF cancela a seleção de alvos (antes a tela se repetia sem fim)'
        'Show-LinhasPaginadas'            = 'EOF sai da paginação'
        'Resolve-AliasLogConfig'          = '-AliasValido/-CanonicoValido (padrão $true): valor inválido nunca vira a chave canônica; canônica inválida não é trocada pelo alias'
        'Import-AppConfig'                = 'alias do log resolvido pelos valores VALIDADOS (a chave alias não grava direto no destino)'
    }
    # 7.11.1 — revalidação da 7.11.0 (D1–D5): só correções, nenhuma função nova, nenhuma assinatura alterada
    '7.11.1' = [ordered]@{
        'Get-DivergenciasPerfilAtual'     = 'D1: LastUseTime AUSENTE nas duas fotografias não diverge (a decisão veio do LastLogon/AD); ausente numa só, ilegível ou diferente continua divergindo'
        'Invoke-RevalidacaoImediata'      = 'D2: o aborto "perfil não existe mais" registra a etapa PerfilAusente no diagnóstico (o motivo e o retorno não mudam)'
        'Remove-UserProfileControlled'    = 'D2: perfil que já não existia, com a pós-condição independente completa (inclusive a conta nas regras que a removem) => JaAusente idempotente, sem aborto'
        'Invoke-SelecaoSemBackup'         = 'D3: o texto do módulo e da operação acrescenta "já ausentes=" / "efeito não confirmado=" quando houver; "Já ausente" vai ao log como INFO'
        'Get-LinhasRelatorioFinal'        = 'D3: a linha de cada sessão da seleção diz os já ausentes, quando houver (snapshot antigo sem o contador: igual)'
        'Get-TextoEstadoItem'             = 'D4: rótulos próprios (até 16 colunas) para "Já ausente", "Ausente (efeito não confirmado)", "Erro (...)" e "Não removido (...)" na tabela de resultado'
        'Invoke-RetencaoLogs'             = 'D5: a retenção inclui o relatório HTML da ferramenta e as sobras .tmp da publicação (mesmo prefixo, mesmas travas)'
    }
    # 7.12.0 — QA da 7.11.1 (N1–N4) e refinamentos: nenhuma assinatura existente alterada; seis auxiliares novos (abaixo)
    '7.12.0' = [ordered]@{
        # N1/N2 — leitura da ausência em três estados (pasta, Registro, CIM) e a chave exata ProfileList\<SID>.bak
        'Test-PosCondicaoExclusaoPerfil'  = 'N1/N2: fontes do leitor único em três estados (erro de leitura nunca é ausência) e a chave .bak; retorno {Ok} com Fontes e Motivos (aditivos)'
        'Get-PosCondicaoPerfil'           = 'N1/N2: o mesmo leitor; campo de fonte ilegível NULO (nunca $true); ChaveBakAusente, Fontes e Motivos acrescentados; Completa exige tudo confirmado'
        'Remove-UserProfileControlled'    = 'N1/N2: os motivos da ausência não confirmada vão para a revalidação reprovada; pasta ilegível imediatamente antes do mecanismo aborta [CAMINHO_INDET]; pós-condição final com os motivos'
        'Invoke-RemocaoPerfilMecanismo'   = 'N1: o fallback só com a pasta PRESENTE na leitura em três estados; ilegível => sem fallback, motivo no log'
        'Remove-OrphanProfileRegistry'    = 'N1: chave e pasta em três estados — ilegível preserva a chave (antes: "pasta ausente" e a associação apagada; "já removida pelo Windows"); movida de 10e para 10g'
        # N3 — efeito não confirmado no módulo
        'Invoke-PoliticasPerfis'          = 'N3: Add-EfeitosAlvosModulo depois de Set-StatusModulo (EfeitosNaoConfirmados e JaAusentes aditivos; status, Realizado e Efeito de sempre)'
        'Invoke-SelecaoSemBackup'         = 'N3: Add-EfeitosAlvosModulo; linha SELECAO-RESULTADO com a pós-condição de Get-TextoPosCondicaoPerfil (desconhecido e .bak)'
        'Get-MotivosResultado'            = 'N3: módulo concluído com efeito NÃO confirmado ganha linha própria com a quantidade'
        'Get-ProximoPassoModulo'          = 'N3: módulo concluído com efeito NÃO confirmado ganha próximo passo (conferir etapas e log)'
        'Get-LinhasRelatorioFinal'        = 'N3: efeito do módulo por Get-TextoEfeitoModulo (o mesmo do HTML); R6: publicação sem hash diz "integridade NÃO verificada"'
        # N4 e refinamentos do HTML
        'ConvertTo-RelatorioHtml'         = 'N4: data-atencao na célula de resultado, busca, tbody data-tabela; cabeçalho com modo, duração e contas; pendências e próximos passos; efeitos separados (não executados); fonte do sistema, foco no campo, cabeçalho repetido na impressão; R6 no artefato'
        'ConvertTo-SecaoHtmlSelecao'      = 'N4: data-atencao e tbody data-tabela="selecao"; pós-condição em texto por Get-TextoPosCondicaoPerfil'
        # R6 — publicação conferida
        'Write-HtmlReport'                = 'R6: o publicado é conferido pelo SHA-256 contra o .tmp gravado (Get-ConferenciaPublicacao); hash indisponível => publicado sem integridade verificada'
        'Write-JsonReport'                = 'R6: idem para o JSON (divergência = falha da publicação, com a regra de sempre do JSON obrigatório)'
        'Register-Publicacao'             = 'R6: hash indisponível fica NULO explícito no registro (o parâmetro [string] o transformava em vazio)'
        # R5 — manifesto do backup verificável sem a origem
        'Test-IntegridadeBackup'          = 'R5: devolve Hashes — os SHA-256 que a comparação JÁ calculou e conferiu (nenhum a mais)'
        'Backup-UserProfile'              = 'R5: no modo estrito o manifesto guarda o SHA-256 de cada arquivo (Itens[].Sha256) e declara HashPorArquivo'
        # painel — diagnóstico
        'Get-ModeloContextoIdentidade'    = 'painel: consulta AD completa mais antiga que 30 min (PainelCacheAntigoSeg) aparece DESATUALIZADA (atenção)'
    }
}

# 7.10 — funções NOVAS por versão (função -> motivo)
$Script:FuncoesNovasPorVersao = [ordered]@{
    '7.10.0' = [ordered]@{
        'Get-IntegridadeAlvoInventario'   = 'F1: contrato comum de integridade aplicado a UM alvo (puro)'
        'Get-IntegridadeAlvoAtual'        = 'F1: relê as três fontes AGORA e aplica o contrato (efeito de leitura)'
        'New-ResultadoExclusaoAlvo'       = 'F3: resultado tipado por alvo/etapa'
        'Set-EtapaExclusao'               = 'F3: registra estado, motivos e ação de uma etapa'
        'ConvertTo-ResumoResultadoExclusao' = 'F3: resultado tipado -> objeto do relatório'
        'Get-DesfechoAlvoExclusao'        = 'F3: desfecho do alvo pelo resultado tipado (nunca por contadores)'
        'Resolve-ProcessosAlvoExclusao'   = 'F3/refatoração: etapa de processos do executor'
        'Remove-ContaLocalDoAlvo'         = 'F3/refatoração: etapa de remoção da conta local'
        'Invoke-RemocaoPerfilMecanismo'   = 'F3/refatoração: mecanismo de remoção do perfil (CIM, fallback, ProfileList)'
        'Test-PosCondicaoExclusaoPerfil'  = 'F3/refatoração: pós-condição independente do efeito'
        'Get-TextoEfeitoParcial'          = 'F3: texto do efeito parcial com quantidades'
        'ConvertTo-TextoEtapasExclusao'   = 'relatório: etapas tipadas em texto (console/HTML)'
        'Get-MotivosEtapasExclusao'       = 'relatório: motivos por etapa'
        'ConvertFrom-TextoSelecao'        = 'F4: parser único da seleção (TryParse, limites, mensagem)'
        'Get-ModeloRelatorioFinal'        = 'painel/relatório: o que o encerramento publica e onde (puro)'
        'Get-ModeloRelatorioFinalAtual'   = 'painel/relatório: configuração e parâmetros -> modelo'
        'Read-ArquivoConfigJson'          = 'refatoração de Import-AppConfig: leitura do arquivo'
        'ConvertFrom-ValorConfig'         = 'refatoração de Import-AppConfig: validação de uma chave'
        'Resolve-AliasLogConfig'          = 'refatoração de Import-AppConfig: alias legado do limite do log'
        'Get-AvisosFormatoConfig'         = 'refatoração de Import-AppConfig: versão do formato e chaves legadas'
    }
    '7.11.0' = [ordered]@{
        'Get-DivergenciasPerfilAtual'     = 'Q2: compara (puro) a fotografia que sustentou a decisão com a relida agora'
        'Get-ProjecaoAlvoExclusao'        = 'Q4/Q5: projeção CENTRAL do resultado de um alvo (categoria, efeito, preservação, natureza, atenção, grupo)'
        'Get-ResumoEfeitosAlvos'          = 'Q4/Q5: efeitos nos alvos pela projeção (removidos novos, já ausentes, preservados, desconhecidos, simulados)'
        'Get-ModeloUltimaConsultaAD'      = 'Q6: a última consulta ao AD (políticas × seleção) com finalidade e origem (puro)'
        'Read-OpcaoOperador'              = 'entradas: uma leitura do operador; fim da entrada (EOF) => $null (quem chama cancela)'
    }
    '7.12.0' = [ordered]@{
        'Get-EstadoLeituraCaminho'        = 'N1: presença de UM caminho em três estados (Presente/Ausente/Desconhecido), -ErrorAction Stop e catch local'
        'Get-LeituraAusenciaPerfil'       = 'N1/N2/R1: leitor ÚNICO da ausência do perfil por fonte (provedor, pasta, ProfileList\<SID> e .bak) com motivos'
        'Add-EfeitosAlvosModulo'          = 'N3: campos aditivos EfeitosNaoConfirmados/JaAusentes no registro do módulo de alvos'
        'Get-TextoEfeitoModulo'           = 'N3: texto do efeito do módulo — fonte única do console e do HTML (puro)'
        'Get-TextoPosCondicaoPerfil'      = 'N1/N2: pós-condição em texto com "desconhecido" e a chave .bak (puro)'
        'Get-ConferenciaPublicacao'       = 'R6: conferência do arquivo publicado contra o gravado pelo SHA-256 (efeito de leitura)'
    }
}

# 7.10 — constantes de primeiro nível (atribuições do módulo) alteradas ou novas por versão
$Script:AtribuicoesPorVersao = [ordered]@{
    '7.9.1'  = [ordered]@{ '$Script:Versao' = 'versão do pacote: 7.9.1' }
    '7.10.0' = [ordered]@{
        '$Script:Versao'                 = 'versão do pacote: 7.10.0'
        '$Script:EsquemaSnapshot'        = 'esquema 4 do snapshot/JSON (só acréscimos)'
        '$Script:FuncoesPurasTela'       = 'funções puras novas da 7.10 conferidas pela PUREZA'
        '$Script:MaxDCsProvaAusenciaAD'  = 'F2 (nova): teto de réplicas graváveis consultadas para provar a ausência'
    }
    '7.10.1' = [ordered]@{ '$Script:Versao' = 'versão do pacote: 7.10.1' }
    '7.11.0' = [ordered]@{
        '$Script:Versao'                 = 'versão do pacote: 7.11.0'
        '$Script:EsquemaSnapshot'        = 'esquema 5 do snapshot/JSON (só acréscimos: Metricas.Efeitos, Projecao por alvo, já ausentes)'
        '$Script:FuncoesPurasTela'       = 'funções puras novas da 7.11 conferidas pela PUREZA (projeção, efeitos, última consulta AD, fotografias)'
        '$Script:ScriptRelatorioHtml'    = 'script fixo do HTML: filtros por grupo E natureza; afterprint fecha de novo os detalhes abertos para imprimir'
    }
    '7.11.1' = [ordered]@{ '$Script:Versao' = 'versão do pacote: 7.11.1' }
    '7.12.0' = [ordered]@{
        '$Script:Versao'                 = 'versão do pacote: 7.12.0'
        '$Script:ScriptRelatorioHtml'    = 'N4: atenção como dimensão independente (data-atencao), busca e contador por tabela; o resto do script igual'
        '$Script:FuncoesPurasTela'       = 'os textos puros novos da 7.12 (Get-TextoEfeitoModulo, Get-TextoPosCondicaoPerfil) conferidos pela PUREZA'
    }
}

# 7.10 — ESTRUTURA por versão: arquivos novos do módulo (com a posição na ordem de carga) e funções MOVIDAS entre partes
$Script:EstruturaPorVersao = [ordered]@{
    '7.10.0' = [ordered]@{
        ArquivosNovos = [ordered]@{
            '10g-Executor-Etapas.ps1'    = [ordered]@{ Depois = '10f-Atalhos-Perfis.ps1'; Motivo = 'F3/refatoração: etapas do executor (processos, conta, mecanismo, pós-condição)' }
            '10h-Resultado-Exclusao.ps1' = [ordered]@{ Depois = '10g-Executor-Etapas.ps1'; Motivo = 'F3: resultado tipado por alvo e etapa (puro)' }
            '14g-Tela-Detalhes.ps1'      = [ordered]@{ Depois = '14f-Tela-Configuracoes.ps1'; Motivo = 'renderização por responsabilidade: a tela de detalhes da opção 7 não é a tela principal' }
        }
        Movidas = [ordered]@{
            'Add-LinhasDetalhes' = [ordered]@{ De = '14c-Tela-Renderizadores.ps1'; Para = '14g-Tela-Detalhes.ps1' }
        }
    }
    # 7.12.0 — só MOVE funções entre partes existentes (nenhum arquivo novo): as partes 10e e 20b estavam perto do teto de 600 linhas
    '7.12.0' = [ordered]@{
        ArquivosNovos = [ordered]@{}
        Movidas = [ordered]@{
            'Remove-OrphanProfileRegistry'   = [ordered]@{ De = '10e-Executor-Exclusao.ps1'; Para = '10g-Executor-Etapas.ps1' }
            'Get-TextoResultadoAlvo'         = [ordered]@{ De = '20b-Relatorio-Renderizadores.ps1'; Para = '10h-Resultado-Exclusao.ps1' }
            'Get-TextoEfeitoParcial'         = [ordered]@{ De = '20b-Relatorio-Renderizadores.ps1'; Para = '10h-Resultado-Exclusao.ps1' }
            'ConvertTo-TextoEtapasExclusao'  = [ordered]@{ De = '20b-Relatorio-Renderizadores.ps1'; Para = '10h-Resultado-Exclusao.ps1' }
            'Get-MotivosEtapasExclusao'      = [ordered]@{ De = '20b-Relatorio-Renderizadores.ps1'; Para = '10h-Resultado-Exclusao.ps1' }
        }
    }
}

# A ordem de derivacao e explicita: 7.3.0-refatoracao-7.12.0 e posterior a 7.12,
# sem reinterpretar a 7.3.0 historica nem tornar qualquer numero baixo um alias.
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'Tools\LinhagemRelease.ps1')
$Script:LinhagemDeclaracoes = Get-ManifestoLinhagem (Split-Path -Parent $PSScriptRoot)
$Script:ReleaseRefatoracao730 = '7.3.0-refatoracao-7.12.0'
$Script:AlteracoesDeclaradasPorVersao[$Script:ReleaseRefatoracao730] = [ordered]@{
    'Add-LinhasCabecalho' = 'painel: cabecalho completo em larguras que o comportam, com versao, modo e identidades sem perda'
    'Add-LinhasPainel' = 'painel: colunas e largura revistas para leitura dos estados e validade das consultas'
    'Format-TelaPrincipal' = 'painel: orcamento de linhas conserva cabecalho, menu, evidencias e rodape nas dimensoes suportadas'
    'Split-TelaEmPaginas' = 'painel: paginacao por linhas efetivamente disponiveis, sem perder a ultima linha de conteudo'
    'ConvertTo-RelatorioHtml' = 'HTML: sumario, pendencias e hierarquia visual, CSS responsivo e de impressao; mantem filtros, busca, dados e evidencias'
    'Get-LinhasRelatorioFinal' = 'relatorio: texto conciso das pendencias do snapshot pelo auxiliar puro compartilhado com o HTML'
    'New-SnapshotExecucao' = 'relatorio: historico unificado por OperationId, mantendo atualizacao mais recente e distinguindo plano da selecao'
    'Get-ContadoresPlano' = 'refatoracao: usa acumulador puro comum das acoes sem alterar campos, classificacao ou contagens'
    'Get-ContadoresSelecao' = 'refatoracao: usa o mesmo acumulador puro e conserva os totais adicionais da selecao'
    'Remove-UserProfileFallbackSafely' = 'seguranca: pos-condicao da pasta em tres estados; leitura desconhecida nao confirma ausencia nem anuncia fallback completo'
}
$Script:FuncoesNovasPorVersao[$Script:ReleaseRefatoracao730] = [ordered]@{
    'Get-ContadoresAlvosExclusao' = 'acumulador puro compartilhado por plano e selecao; mesmos resultados da classificacao anterior'
    'Get-PlanosUnicosRelatorio' = 'historico puro por OperationId: atualiza duplicatas conhecidas e conserva planos distintos ou sem identidade'
    'Get-PendenciasRelatorio' = 'projecao pura de pendencias do snapshot para console e HTML, sem alterar o snapshot'
}
$Script:AtribuicoesPorVersao[$Script:ReleaseRefatoracao730] = [ordered]@{
    '$Script:Versao' = 'versao publica 7.3.0 solicitada; identidade de derivacao explicita da 7.12.0, distinta da 7.3 historica'
    '$Script:Schema' = 'GerarRelatorioHtml passa a true por pedido explicito: HTML como relatorio principal; demais defaults preservados'
    '$Script:FuncoesPurasTela' = 'os tres auxiliares puros da refatoracao entram na verificacao estatica de pureza'
}

function Test-DeclaracaoPosterior {
    param([string]$Candidata,[string]$Base)
    if ($Script:LinhagemDeclaracoes) {
        return (Test-AncestralidadeRelease -Manifesto $Script:LinhagemDeclaracoes -Descendente $Candidata -Ancestral $Base -Estrita)
    }
    # A linhagem explicita e obrigatoria neste release; ausencia nunca libera a nova identidade.
    if ($Candidata -eq $Script:ReleaseRefatoracao730) { return $false }
    try { return ([version]$Candidata -gt [version]$Base) } catch { return $false }
}

function Get-EstruturaPosterior {
    <# 7.10 — arquivos novos e funções movidas por versões posteriores a -Versao (união, na ordem das versões). #>
    param([Parameter(Mandatory = $true)][string]$Versao)
    $arq = [ordered]@{}; $mov = [ordered]@{}
    foreach ($v in $Script:EstruturaPorVersao.Keys) {
        if (-not (Test-DeclaracaoPosterior -Candidata $v -Base $Versao)) { continue }
        foreach ($k in $Script:EstruturaPorVersao[$v].ArquivosNovos.Keys) { $arq[$k] = $Script:EstruturaPorVersao[$v].ArquivosNovos[$k] }
        foreach ($k in $Script:EstruturaPorVersao[$v].Movidas.Keys) { $mov[$k] = $Script:EstruturaPorVersao[$v].Movidas[$k] }
    }
    return [pscustomobject]@{ ArquivosNovos = $arq; Movidas = $mov }
}

function Get-FuncoesNovasPosteriores {
    <# 7.10 — funções declaradas como NOVAS por versões posteriores a -Versao (união). #>
    param([Parameter(Mandatory = $true)][string]$Versao)
    $h = [ordered]@{}
    foreach ($v in $Script:FuncoesNovasPorVersao.Keys) {
        if (-not (Test-DeclaracaoPosterior -Candidata $v -Base $Versao)) { continue }
        foreach ($k in $Script:FuncoesNovasPorVersao[$v].Keys) { $h[$k] = ('{0}: {1}' -f $v, $Script:FuncoesNovasPorVersao[$v][$k]) }
    }
    return $h
}

function Get-AtribuicoesPosteriores {
    <# 7.10 — constantes declaradas (alteradas ou novas) por versões posteriores a -Versao (união). #>
    param([Parameter(Mandatory = $true)][string]$Versao)
    $h = [ordered]@{}
    foreach ($v in $Script:AtribuicoesPorVersao.Keys) {
        if (-not (Test-DeclaracaoPosterior -Candidata $v -Base $Versao)) { continue }
        foreach ($k in $Script:AtribuicoesPorVersao[$v].Keys) { $h[$k] = ('{0}: {1}' -f $v, $Script:AtribuicoesPorVersao[$v][$k]) }
    }
    return $h
}

function Get-AlteracoesPosteriores {
    <# Funções declaradas como alteradas por versões POSTERIORES a -Versao (união). #>
    param([Parameter(Mandatory = $true)][string]$Versao)
    $h = [ordered]@{}
    foreach ($v in $Script:AlteracoesDeclaradasPorVersao.Keys) {
        if (-not (Test-DeclaracaoPosterior -Candidata $v -Base $Versao)) { continue }
        foreach ($k in $Script:AlteracoesDeclaradasPorVersao[$v].Keys) { $h[$k] = ('{0}: {1}' -f $v, $Script:AlteracoesDeclaradasPorVersao[$v][$k]) }
    }
    return $h
}
