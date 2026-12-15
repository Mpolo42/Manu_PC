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
        movidas entre partes, nenhuma assinatura existente alterada);
      - Refatoracao730 V2 contra a 7.12.0, Revisao731 V2 contra a 7.3.0,
        Revisao732 V2 contra a 7.3.1, Revisao733 V2 contra a 7.3.2 e Revisao734 V2
        contra a 7.3.3 (listas por IDENTIDADE de release, no fim deste arquivo; a
        ordem vem de Tools\linhagem-release.json).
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

# 7.3.1 — telas no estilo do painel de referência do usuário (moldura "=", seções "--- TÍTULO ---",
# opções "[ n]") e QA das opções que NÃO permitem alteração. Base: impressao-funcoes-v7.3.0.json (438
# funções); nenhuma função removida, nenhuma ASSINATURA alterada, nenhum arquivo novo nem movido.
$Script:ReleaseTela731 = '7.3.1-tela-referencia'
$Script:AlteracoesDeclaradasPorVersao[$Script:ReleaseTela731] = [ordered]@{
    'Get-ModeloCabecalho'     = 'tela: Faixa da moldura do cabeçalho ("MANUTENÇÃO WINDOWS  |  PAINEL TÉCNICO/DOMÉSTICO"); demais campos inalterados'
    'Get-ModeloMenuTecnico'   = 'tela: cinco grupos por ASSUNTO com Coluna (números e despachos 0–14 inalterados); BloqueioConfig na 12 bloqueada pela configuração'
    'Add-LinhasCabecalho'     = 'tela: moldura "=" com a faixa central e "PC: <computador>" na linha de campos, versão à direita; sem Faixa, o título simples'
    'Add-LinhasPainel'        = 'tela: título de seção "--- SEGURANÇA DO DISPOSITIVO ---" (estado à direita) e itens com recuo 2'
    'Add-LinhasPoliticas'     = 'tela: título de seção "--- POLÍTICAS DE PERFIS ---" (modo à direita) e regras/resumo com recuo 2'
    'Add-CelulasItemMenu'     = 'tela: opção " [ n] Rótulo"; continuação, descrição e nota sob o rótulo; recuo 2 em célula estreita ("próximo início" inteiro)'
    'Add-LinhasMenu'          = 'tela: "--- TÍTULO ---" por grupo, linha em branco entre grupos e antes do "[ 0] Sair"; duas colunas pela Coluna do grupo'
    'Format-TelaPrincipal'    = 'tela: linhas em branco no lugar dos separadores; níveis 0–8 (moldura sai no 4; títulos de seção só no 7); descrições fora da tela principal'
    'Add-LinhasMenuPoliticas' = 'tela: seção "--- AÇÕES DAS POLÍTICAS ---", opções "[ n]" e "[ 0] Voltar" separado'
    'Add-LinhasDetalhes'      = 'tela: título "--- DETALHES DO DIAGNÓSTICO ---"'
    'Show-MenuDomestico'      = 'tela: seções "--- LIMPEZA ---"/"--- VERIFICAÇÕES ---" e opções "[ n]" (números e despachos inalterados)'
    'Show-MenuTecnico'        = 'QA: opção [ADM] bloqueada pela CONFIGURAÇÃO (BloqueioConfig) não oferece UAC — mensagem com a chave do config.json; nada executa'
    'Show-Configuracoes'      = 'QA/tela: seções e "[ n]"; somente leitura com o nome da chave; sim/não uniformes; opção inválida e itens 8/9/10/12 indisponíveis explicados; desligar a simulação exige SIM; destino do backup com as regras da carga'
    'Start-Audit'             = 'QA: o estado de simulação anterior volta num finally (exceção não deixa a sessão em simulação)'
    'Start-Simulation'        = 'QA: o estado de simulação anterior volta num finally (exceção não deixa a sessão em simulação)'
    'Request-Elevacao'        = 'QA: a simulação LIGADA na sessão passa para a janela elevada (-Simular); antes só o -Simular da linha de comando passava'
    'Confirm-ElevacaoOpcao'   = 'QA: avisa que a janela elevada é uma nova execução e não recebe as alterações da opção 10 (só a simulação ligada)'
}
$Script:FuncoesNovasPorVersao[$Script:ReleaseTela731] = [ordered]@{
    'Format-TituloSecaoTela' = 'pura: "--- TÍTULO ---" em caixa alta (estilo da referência visual)'
    'Format-NumeroOpcaoTela' = 'pura: número de opção "[ n]" alinhado em duas posições'
    'Add-LinhaMoldura'       = 'pura: linha "=" da moldura do cabeçalho na cor de estrutura'
    'Add-LinhaTituloSecao'   = 'pura: título de seção com texto opcional alinhado à direita; quebra sem cortar'
}
$Script:AtribuicoesPorVersao[$Script:ReleaseTela731] = [ordered]@{
    '$Script:Versao'           = 'versão 7.3.1 (7.3.1-tela-referencia, derivada da 7.3.0-refatoracao-7.12.0)'
    '$Script:FuncoesPurasTela' = 'as quatro primitivas puras do estilo da referência visual entram na verificação estática de pureza'
}

# 7.3.2 — os dois ajustes visuais pedidos depois da 7.3.1: tela de Configurações na LARGURA da janela (observação O4)
# e tema Azul OPCIONAL (observação O2: fundo azul do console, só com contraste comprovado, cores originais devolvidas
# ao sair; contrato A7.5 revisto por decisão do usuário). Base: impressao-funcoes-v7.3.1.json (442 funções); nenhuma
# função removida, nenhuma ASSINATURA alterada, nenhum arquivo novo nem movido, nenhuma chave de configuração nova.
$Script:ReleaseAjustes732 = '7.3.2-ajustes-visuais'
$Script:AlteracoesDeclaradasPorVersao[$Script:ReleaseAjustes732] = [ordered]@{
    'Show-Configuracoes'       = 'tela: corpo pelo modelo + renderizador puro na largura da janela; avisos das opções quebrados por palavra (Write-TextoTela); item 13 com o tema Azul [5] e o motivo quando ele não pode ser aplicado; mensagem de opção inválida mais curta'
    'Initialize-TemaCores'     = 'tema Azul: decide e pinta só com contraste comprovado (Enable-FundoAzul), mapa do Auto contra o fundo efetivo; outro tema devolve as cores originais (Restore-CoresConsole); decisão registrada no mapa e no log'
    'Initialize-Application'   = 'tema Azul: pinta antes da primeira mensagem da execução (configuração válida, sem aborto); demais passos inalterados'
    'Invoke-Main'              = 'tema Azul: ao sair do menu as cores originais voltam e a tela é limpa ANTES do relatório final'
    'Invoke-ManutencaoWindows' = 'tema Azul: o finally devolve as cores originais em qualquer saída (erro fatal, Ctrl+C, elevação), sem limpar a tela'
}
$Script:FuncoesNovasPorVersao[$Script:ReleaseAjustes732] = [ordered]@{
    'Get-DecisaoFundoAzul'         = 'pura: o tema Azul só pinta com tela interativa, sem NO_COLOR, saída no console e paleta efetiva com DarkBlue azul-escuro e texto branco >= 4,5:1; fundo já azul = nada a alterar'
    'Add-LinhasTextoTela'          = 'pura: texto quebrado por palavra em linhas de UM segmento (recuo dentro do texto), com prefixo opcional na 1ª linha'
    'Format-TelaConfiguracoes'     = 'pura: corpo das Configurações na largura (pontos até a coluna 49 e valor alinhado na 50; abaixo de 67 colunas rótulo e valor empilhados; detalhes na linha de baixo)'
    'Write-TextoTela'              = 'console: escreve uma mensagem quebrada por palavra na largura da janela'
    'Get-CoresConsole'             = 'console (leitura): cores atuais de fundo e de frente; $null fora das 16 cores'
    'Set-CoresConsole'             = 'console: ÚNICO ponto que altera o terminal (cores de fundo e de frente do RawUI), chamado só pelo tema Azul e pela volta às cores originais'
    'Test-SaidaRedirecionada'      = 'console (leitura): saída redirecionada não tem tela a pintar'
    'Enable-FundoAzul'             = 'console: aplica o tema Azul decidido (guarda as cores atuais, pinta, limpa a tela); idempotente'
    'Restore-CoresConsole'         = 'console: devolve as cores guardadas pelo tema Azul (opcionalmente limpando a tela); sem tema aplicado não toca o console'
    'Get-ModeloConfiguracoesAtual' = 'leitura: Config/Estado -> modelo da tela de Configurações (os textos da 7.3.1; motivos, destino e ressalvas como detalhe)'
}
$Script:AtribuicoesPorVersao[$Script:ReleaseAjustes732] = [ordered]@{
    '$Script:Versao'           = 'versão 7.3.2 (7.3.2-ajustes-visuais, derivada da 7.3.1-tela-referencia, que deriva da 7.3.0-refatoracao-7.12.0)'
    '$Script:Schema'           = 'TemaCores aceita Azul (opcional; padrão continua Auto); nenhuma chave nova, removida ou com outro tipo/padrão'
    '$Script:FuncoesPurasTela' = 'as três funções puras novas (Add-LinhasTextoTela, Format-TelaConfiguracoes, Get-DecisaoFundoAzul) entram na verificação estática de pureza'
}

# 7.3.3 — "as alterações visuais pedidas não foram realizadas": decisão do usuário "Igual à imagem" — tela principal
# ENXUTA como a imagem de referência (menu numa coluna por seções; painéis de segurança e de políticas na opção 7; uma
# linha de estado) e fundo AZUL-MARINHO por padrão (TemaCores=Azul; com VT, a cor DarkBlue vira #012456, também no
# Windows Terminal; cores originais devolvidas ao sair). Base: impressao-funcoes-v7.3.2.json (452 funções); nenhuma
# função removida, nenhum arquivo novo nem movido, nenhuma chave de configuração nova; DUAS assinaturas AMPLIADAS
# (parâmetros novos, opcionais, com o comportamento antigo no padrão), marcadas com "ASSINATURA:".
$Script:ReleaseTela733 = '7.3.3-tela-imagem'
$Script:AlteracoesDeclaradasPorVersao[$Script:ReleaseTela733] = [ordered]@{
    'Show-TelaPrincipal'       = 'tela: a principal é a ENXUTA (Format-TelaPrincipalEnxuta) com a linha de estado (Get-ModeloEstadoTela); os painéis de segurança e de políticas saem dela'
    'Show-DetalhesDiagnostico' = 'tela: a opção 7 também mostra o painel "Políticas de perfis" (saiu da tela principal)'
    'Add-LinhasDetalhes'       = 'tela: TODAS as notas das opções com o texto completo (a tela principal enxuta mostra só o estado curto)'
    'Get-ModeloMenuTecnico'    = 'tela: rótulo da 7 "Diagnóstico e detalhes" (tela aprovada); números, grupos, notas e despachos inalterados'
    'Get-DecisaoFundoAzul'     = 'ASSINATURA: +Vt, +Terminal, +RgbAlvo (padrões = regra da 7.3.2). Com VT no console clássico ou no Windows Terminal, o fundo é o azul-marinho #012456 (Metodo Paleta, RgbFundo); fundo já azul continua sem alteração'
    'Set-CoresConsole'         = 'ASSINATURA: +RgbAzul, +ReporAzul. Continua o ÚNICO ponto que altera o terminal; agora também a cor DarkBlue da paleta (a única sequência de escape, de Get-SequenciaPaletaConsole) e a volta dela'
    'Enable-FundoAzul'         = 'tema Azul: passa VT/terminal à decisão; no Metodo Paleta pinta o azul-marinho e guarda a cor DarkBlue original'
    'Restore-CoresConsole'     = 'tema Azul: devolve também a cor DarkBlue da paleta (a original guardada e a do esquema do terminal)'
    'Read-PaletaConsole'       = 'leitura: também o VT do console (GetConsoleMode) e o terminal (Windows Terminal, TERM_PROGRAM, pseudoconsole); no Windows Terminal a paleta continua $null'
    'Initialize-TemaCores'     = 'tema Azul é o padrão: com o azul-marinho pintado num terminal de esquema ilegível, o mapa é validado contra a Campbell com o fundo azul-marinho'
    'Show-Configuracoes'       = 'tela: item 13, "[5] Azul" descrito como o padrão (fundo azul-marinho da referência)'
}
$Script:FuncoesNovasPorVersao[$Script:ReleaseTela733] = [ordered]@{
    'Get-ModeloEstadoTela'        = 'pura: linha de estado da tela enxuta (Segurança OK só comprovado; Perfis; Simulação; Privilégio; alertas de contexto/disco/relógio/relatório só quando há alerta)'
    'Format-TelaPrincipalEnxuta'  = 'pura: tela principal igual à imagem de referência (moldura, faixa, PC/usuário, estado, menu numa coluna por seções), mesmo objeto de Format-TelaPrincipal, níveis de altura e páginas'
    'Get-SequenciaPaletaConsole'  = 'pura: a ÚNICA sequência de escape do código (OSC 4;4 da cor DarkBlue e OSC 104;4 para voltar ao esquema); só texto, escrita por Set-CoresConsole'
}
$Script:AtribuicoesPorVersao[$Script:ReleaseTela733] = [ordered]@{
    '$Script:Versao'           = 'versão 7.3.3 (7.3.3-tela-imagem, derivada da 7.3.2-ajustes-visuais, que deriva da 7.3.1-tela-referencia e da 7.3.0-refatoracao-7.12.0)'
    '$Script:Schema'           = 'TemaCores com padrão Azul (decisão do usuário: o fundo azul-marinho da imagem por padrão); nenhuma chave nova, removida ou com outro tipo'
    '$Script:FuncoesPurasTela' = 'as três funções puras novas (Get-ModeloEstadoTela, Format-TelaPrincipalEnxuta, Get-SequenciaPaletaConsole) entram na verificação estática de pureza'
}

# 7.3.4 — pedido do usuário: "retire o bloqueio de exclusão de perfis e backup, e coloque as informações que tinham de
# cabeçalho antes". Decisões dele: REMOVER AS TRAVAS DO CÓDIGO (nenhuma chave decide mais a exclusão); tipos removíveis
# DOMÍNIO e CONTA LOCAL (Entra ID continua sempre preservado); SEM BACKUP em todas as regras (Local >180 dias inclusive);
# AD >9 meses e Local >365 dias também liberadas sem backup. Proteções (administradores, sessão, perfil carregado,
# processos, SIDs protegidos, prova de idade, revalidação, plano + "EXCLUIR <n>", Auditoria, configuração inválida)
# continuam todas. A tela principal enxuta volta a ter o cabeçalho COMPLETO da 7.3.1/7.3.2. Base:
# impressao-funcoes-v7.3.3.json (455 funções); nenhuma função nova nem removida, nenhum arquivo novo nem movido,
# nenhuma chave de configuração nova nem removida (as das travas viraram LEGADAS); UMA assinatura REDUZIDA ("ASSINATURA:").
$Script:ReleaseSemTravas734 = '7.3.4-sem-travas'
$Script:AlteracoesDeclaradasPorVersao[$Script:ReleaseSemTravas734] = [ordered]@{
    'Get-AutorizacaoRegra'            = 'sem travas: só [DESTRUTIVO] (configuração inválida/Auditoria), [ESCOPO] da regra, [ENTRA] (Entra ID sempre preservado) e [TIPO] indeterminado; trava global, chave por regra, consentimento, formato mínimo, backup e permissões de domínio/conta local saíram'
    'Get-DecisaoAutorizacaoExclusao'  = 'documentação: a autorização central é a de Get-AutorizacaoRegra, sem travas de configuração'
    'Assert-OperationAllowed'         = 'documentação: Perfil exige elevação e a autorização da regra (não há mais trava global); comportamento igual'
    'Get-DecisaoPoliticaPerfil'       = 'sem backup: Backup Nenhum também na Local180 e sem a ação BackupVerificado; textos sem "(com backup)"; autorização ausente vira [AUTORIZACAO] (fail-closed mantido)'
    'Get-DecisaoSelecaoSemBackup'     = 'autorização ausente vira [AUTORIZACAO] em vez de [TRAVA] (fail-closed mantido)'
    'Get-MotivosTemporaisRegra'       = 'texto: [REGRA_EFETIVA] sem "o backup segue a regra efetiva"'
    'Get-TextoTotaisSelecao'          = 'sem backup: "<n> alvo(s) — todos SEM BACKUP (por regra)"; antes separava "com backup verificado"'
    'Get-AvaliacaoPerfis'             = 'sem backup: o plano diz SEM BACKUP em qualquer escopo'
    'Add-LinhasPlanoExclusao'         = 'sem backup: cada alvo mostra "SEM BACKUP (regra ...)" e a revalidação é a imediatamente anterior à alteração; -DestinoBackup aceito e ignorado'
    'Invoke-PoliticasPerfis'          = 'sem backup: BackupResultado sempre SEM BACKUP; motivo do módulo "SEM BACKUP"'
    'Invoke-RevalidacaoImediata'      = 'textos: "exclusão não autorizada" (não há trava) e [REPLANEJAR] sem a menção ao backup da Local180'
    'Remove-UserProfileControlled'    = 'sem backup: a etapa de backup da Local180 e a revalidação que a seguia saíram; Backup-UserProfile não é chamado; etapa Backup NaoSeAplica'
    'Remove-ContaLocalSemPerfil'      = 'documentação: sem a chave PermitirRemoverContaLocal'
    'Get-MotivosContaSemPerfil'       = 'documentação: autorização sem travas de configuração'
    'Resolve-ProcessosAlvoExclusao'   = 'texto: a Local180 também é sem backup — aviso antes do ENCERRAR; as demais regras "nunca encerram processos" (comportamento igual)'
    'Invoke-PoliticaInativos365'      = 'documentação: sem travas de configuração (chaves legadas)'
    'Invoke-GestaoUsuarios'           = 'documentação: Local180 sem backup'
    'Invoke-PoliticaInativos9MesesAD' = 'documentação: sem travas de configuração (chaves legadas)'
    'ConvertTo-ItensTabela'           = 'sem backup: linha antiga convertida para a tabela com Backup Nenhum'
    'Confirm-UserDeletion'            = 'sem backup: o plano não recebe mais o destino do backup; confirmação "EXCLUIR <n>" igual'
    'Get-AvisosFormatoConfig'         = 'sem travas: config.json sem VersaoConfig não bloqueia mais nada; o aviso diz que as antigas chaves são legadas'
    'Test-ConfigCoerencia'            = 'sem travas: DestinoBackup/CriarBackupPerfil (legadas) não geram erro; avisos das antigas travas saíram (o aviso de cada chave legada vem da carga)'
    'Disable-OperacoesDestrutivas'    = 'documentação: o bloqueio da exclusão numa configuração degradada é DestrutivoBloqueado'
    'Start-Logging'                   = 'cabeçalho do log: "Regras de perfis" e "Exclusão de perfis .: SEM TRAVAS e SEM BACKUP" (ou BLOQUEADA nesta execução); saíram "Dias de inatividade" e a trava global'
    'Initialize-Application'          = 'texto: -DiasInatividade diferente de 180 é ignorado (antes bloqueava a Local180 [MIGRACAO])'
    'Get-ModeloEstadoTela'            = 'ASSINATURA: -Administrador saiu (o privilégio e o contexto voltaram ao CABEÇALHO completo); a linha de estado fica com Segurança, Perfis, Simulação e os alertas'
    'Format-TelaPrincipalEnxuta'      = 'tela: cabeçalho COMPLETO de antes (Add-LinhasCabecalho, o da 7.3.1/7.3.2) com a linha de estado e "[ADM] = requer administrador" sem elevação; níveis de altura 0–8 e páginas'
    'Show-TelaPrincipal'              = 'tela: o cabeçalho completo vai para a tela enxuta; a linha de estado sem -Administrador'
    'Get-ModeloMenuTecnico'           = 'texto: nota da opção 5 habilitada diz ">180d local SEM BACKUP"'
    'Get-ModeloPoliticas'             = 'sem backup: a linha Local >180 dias é SEM BACKUP ("uso local comprovado")'
    'Add-LinhasMenuPoliticas'         = 'sem backup: item 2 "Remover — Local >180 dias (SEM BACKUP)"; rodapé "nenhuma regra faz backup"'
    'Show-MenuPoliticas'              = 'texto: itens 4/5 da 7.8 explicam que a exclusão pelo menu (item 2 ou seleção) é toda SEM BACKUP'
    'Get-ModeloConfiguracoesAtual'    = 'sem travas: saíram os itens 7, 8, 9, 11, 14–18; linha informativa "Exclusão de perfis: SEM TRAVAS e SEM BACKUP"; VersaoConfig 1 não bloqueia'
    'Show-Configuracoes'              = 'sem travas: os itens 7, 8, 9, 11, 14–18 saíram e digitá-los explica o porquê; item 10 avisa que a Local180 é sem backup'
    'ConvertTo-SecaoHtmlSelecao'      = 'texto: "não autorizado(s)" em vez de "sem consentimento"'
    'Test-ItemSelecionavel'           = 'documentação: sem consentimento em chave'
    'Add-LinhasSeletorSemBackup'      = 'texto: "não autorizado" em vez de "sem consentimento"'
    'Invoke-SelecaoSemBackup'         = 'documentação: sem consentimento em chave (chaves legadas)'
}
$Script:FuncoesNovasPorVersao[$Script:ReleaseSemTravas734] = [ordered]@{}
$Script:AtribuicoesPorVersao[$Script:ReleaseSemTravas734] = [ordered]@{
    '$Script:Versao'                = 'versão 7.3.4 (7.3.4-sem-travas, derivada da 7.3.3-tela-imagem, que deriva da 7.3.2-ajustes-visuais, da 7.3.1-tela-referencia e da 7.3.0-refatoracao-7.12.0)'
    '$Script:Schema'                = 'sem travas e sem backup: ExcluirContasLocais, PermitirPolitica*, PermitirSelecaoSemBackup, VersaoRegraSelecaoSemBackup, PermitirRemoverPerfilDominio, PermitirRemoverContaLocal, PermitirRemoverPerfilEntraID, DestinoBackup e VerificarIntegridadeBackupPorHash viram LEGADAS (aceitas, sem efeito); as mesmas 67 chaves, tipos e padrões'
    '$Script:ExplicacoesMenu'       = 'texto da opção 13: sem as chaves de consentimento (sem travas); Entra ID sempre preservado'
    '$Script:TarefasLegadasMapeadas' = 'texto: as tarefas legadas não exigem mais chaves (sem travas)'
    '$Script:TarefasDescontinuadas' = 'texto: ExclusaoUsuarios orienta RemoverPerfisLocal365 sem citar as chaves antigas'
}

# 7.3.5 — pedido do usuário: "Analise possíveis erros e melhore o cabeçalho conforme imagem em anexo" (o topo da
# Proposta-painel-principal.svg). Decisões dele: o bloco "Segurança do sistema" volta ao cabeçalho com CINCO itens (TPM,
# Secure Boot, certificados UEFI, disco e data/hora); conta e domínio em CINZA; [ATENÇÃO] na pendência ([ATENCAO] no
# recurso ASCII); fundo azul-marinho mantido. Mais as correções dos erros confirmados na análise. Base:
# impressao-funcoes-v7.3.4.json (455 funções); DUAS funções novas; DUAS MOVIDAS para a 14g com o texto igual; nenhuma
# assinatura alterada; nenhuma chave de configuração nova nem removida.
$Script:ReleaseCabecalho735 = '7.3.5-cabecalho-proposta'
$Script:AlteracoesDeclaradasPorVersao[$Script:ReleaseCabecalho735] = [ordered]@{
    'Format-TelaPrincipalEnxuta'  = 'tela: cabeçalho da proposta visual (Add-LinhasCabecalhoProposta), separadores, bloco "Segurança do sistema" (Estado.Painel) e a linha de estado sem o que o bloco mostra; níveis de altura 0–10 (títulos do menu, dica, separadores, contexto, complementares, bloco e cabeçalho numa linha) e páginas; abaixo de 40 colunas o aviso de janela estreita vem depois do título (o trecho fixo das páginas começa pelo título)'
    'Get-ModeloEstadoTela'        = 'devolve o Painel e marca Origem "Painel" nos blocos que o bloco de segurança já mostra (Segurança, disco, relógio); mesmos textos e níveis'
    'Show-TelaPrincipal'          = 'tela: passa o relógio ATUAL (AgoraUtc) no estado, para o horário e a validade do bloco virem da idade monotônica'
    'Show-Cabecalho'              = 'tela: telas secundárias (Configurações, menu doméstico) com o cabeçalho da proposta visual; documentação corrigida'
    'Get-ModeloPainel'            = 'título "Segurança do sistema"; firmware sem UEFI: certificados "Não se aplica" (falso alarme "Migração 2023 não iniciada"); pedido da opção 12 posterior à coleta não vira "(anterior)"; sincronização com a data; sem coleta, o disco entra como os demais itens sem dado (cinco itens); sem "(opção 8)"'
    'Get-ModeloCabecalho'         = 'Windows Server pelo nome do produto (a geração deduzida do build mostrava "Windows 10"/"Windows 11"), também no Sistema da opção 7'
    'Get-ModeloUltimaConsultaAD'  = 'rodada sem nenhuma conta consultada (StatusConsultaAD NaoConsultada) não vale como última consulta AD: não apaga mais o alerta "Consulta AD: indisponível"'
    'Add-LinhaFluida'             = 'mede pela largura de exibição (CJK) e o bloco maior que a linha quebra mantendo a cor de cada segmento (o valor de alerta não perde o amarelo); "·"/"|" soltos ficam com a palavra anterior quando cabem nela; o marcador entre colchetes ("[SEM DADO]") que cabe na linha não se parte (texto entre colchetes maior que a linha quebra por palavra)'
    'Split-TelaEmPaginas'         = 'rodapé medido com o número real de páginas (10 ou mais); trecho fixo grande demais fica fixo em parte (antes ia todo para o fluxo e sumia das demais páginas) e diminui até o maior item do fluxo caber inteiro (também com o cabeçalho inteiro no fixo); página não começa na continuação de um item (também a de recuo 2 do menu abaixo de 24 colunas)'
    'Add-LinhaTituloSecao'        = 'abaixo do título: o texto completo se couber numa linha, senão o médio (antes o completo quebrava com "·" pendurado)'
    'ConvertTo-TextoAsciiTela'    = 'recurso ASCII: "[ATENÇÃO]" vira "[ATENCAO]" (mesma largura); as demais letras mantêm os acentos'
    'Test-TelaAscii'              = 'usa a página de código ORIGINAL do console (a inicialização troca a saída para UTF-8 antes do teste, que nunca disparava)'
    'Initialize-Application'      = 'guarda a página de código original do console antes de trocar a saída para UTF-8'
    'Get-DimensoesConsole'        = 'documentação: quem decide o layout é Format-TelaPrincipalEnxuta'
    'New-SnapshotExecucao'        = 'relatório: certificados UEFI aguardando reinício detectados pelo diagnóstico (consulta dos certificados realizada, como na tela) também contam como reinício pendente (antes "não")'
}
$Script:FuncoesNovasPorVersao[$Script:ReleaseCabecalho735] = [ordered]@{
    'Add-LinhasCabecalhoProposta' = 'pura: cabeçalho da proposta visual — título e "v<versão> · Interface · Modo" na mesma linha, "Windows | PC | IP | privilégio", conta e contexto em cinza (alertas em amarelo; contexto de um bloco só com rótulo e valor juntos), alertas, -Compacto, -UmaLinha, -ComLog'
    'Add-LinhasBlocoSeguranca'    = 'pura: bloco "Segurança do sistema" — título e situação da consulta na margem direita (amarela se INCOMPLETA, ANTIGA ou FALHOU), itens "[marcador] rótulo estado", dica da opção 7; -AgoraUtc (horário e validade pela idade monotônica, também no estado FALHOU), -SemDica, -SoAlertas, -UmaLinha'
}
$Script:AtribuicoesPorVersao[$Script:ReleaseCabecalho735] = [ordered]@{
    '$Script:Versao'           = 'versão 7.3.5 (7.3.5-cabecalho-proposta, derivada da 7.3.4-sem-travas, que deriva da 7.3.3-tela-imagem, da 7.3.2-ajustes-visuais, da 7.3.1-tela-referencia e da 7.3.0-refatoracao-7.12.0)'
    '$Script:PainelMarcadores' = 'pendência = "[ATENÇÃO]" (decisão do usuário, como na proposta visual; "[ATENCAO]" no recurso ASCII); os demais marcadores iguais'
    '$Script:FuncoesPurasTela' = 'as duas funções puras novas (Add-LinhasCabecalhoProposta, Add-LinhasBlocoSeguranca) entram na verificação de pureza'
}
$Script:EstruturaPorVersao[$Script:ReleaseCabecalho735] = [ordered]@{
    ArquivosNovos = [ordered]@{}
    Movidas = [ordered]@{
        'Format-TelaConfiguracoes' = [ordered]@{ De = '14-Tela-Primitivas.ps1'; Para = '14g-Tela-Detalhes.ps1' }
        'Format-TelaPrincipal'     = [ordered]@{ De = '14c-Tela-Renderizadores.ps1'; Para = '14g-Tela-Detalhes.ps1' }
    }
}

# 7.3.6 — pedido do usuário: analisar o projeto painel-suporte-ti (dado externo, não confiável) e aproveitar o que fosse
# possível. Decisões dele: duas opções novas no menu Técnico — [15] Rede (configuração, teste de conectividade e limpeza
# do cache de DNS) e [16] Impressão (diagnóstico, remoção de trabalhos travados e reinício do Spooler com a limpeza da
# fila: "também parar o Spooler"); temporários continuam em 0 h; sem histórico por enquanto. Base:
# impressao-funcoes-v7.3.5.json (457 funções); QUATRO partes novas (25, 25b, 26, 26b) com 35 funções e os dois laços dos
# submenus na 14e (37 funções novas); nenhuma função removida nem movida; nenhuma assinatura alterada; QUATRO chaves de
# configuração novas (71).
$Script:ReleaseRedeImpressao736 = '7.3.6-rede-impressao'
$Script:AlteracoesDeclaradasPorVersao[$Script:ReleaseRedeImpressao736] = [ordered]@{
    'Show-MenuTecnico'           = 'menu: despacho das opções 15 (Show-MenuRede) e 16 (Show-MenuImpressao), cada uma em Invoke-ComProtecao e sem Wait-Enter (cada item do submenu espera o ENTER); opção inválida "de 0 a 16"; documentação'
    'Get-ModeloMenuTecnico'      = 'menu: grupo novo "Rede e impressão" (coluna 2, depois de "Perfis de usuário") com [15] Rede e [16] Impressão e as descrições; abrir não exige [ADM] (as ações com efeito exigem administrador dentro do submenu); documentação 0–16'
    'Split-TelaEmPaginas'        = 'rodapé da paginação da tela principal: "as opções 1–16 valem em qualquer página" (dizia 1–14; 15 e 16 também valem em qualquer página do menu Técnico) — texto da mesma largura, nada mais muda'
    'Format-TelaPrincipalEnxuta' = 'documentação: as opções 0–16 nunca são omitidas (código igual)'
    'Format-TelaPrincipal'       = 'documentação: as opções 0–16 nunca são omitidas (código igual)'
}
$Script:FuncoesNovasPorVersao[$Script:ReleaseRedeImpressao736] = [ordered]@{
    # Rede (25 e 25b; o laço do submenu na 14e)
    'Read-InventarioRede'              = 'efeito (leitura local): interfaces pela API .NET (GetAllNetworkInterfaces) — nome, descrição, tipo bruto, estado, velocidade, MAC, IPv4 com prefixo, IPv6, gateways, DNS, DHCP IPv4 e sufixo; falha => Consultado=$false com Erro'
    'ConvertTo-InventarioRede'         = 'pura: tipo (Ethernet, Wi-Fi, VPN, Virtual, Outro), loopback e túnel fora, APIPA, sem gateway, físicas conectadas primeiro, principal e resumo (situação local)'
    'Read-WifiAtual'                   = 'efeito (leitura): netsh wlan show interfaces por Invoke-NativeCommand'
    'ConvertFrom-SaidaNetshWlan'       = 'pura: saída do netsh sem depender do idioma (GUID, SSID exato, sinal NN%, ms-settings:privacy-location); Conectado, Desconectado, SemInterface, SemPermissao, Falhou; BSSID nunca guardado'
    'Get-PlanoConectividade'           = 'pura: sondas Gateway (informativa), DnsNcsi, HttpNcsi e uma Tcp por alvo "host:porta"; externos desligados = só o Gateway; alvos inválidos à parte; prazo de 1 a 30 s'
    'Get-BlocoSondaRede'               = 'pura: bloco AUTÔNOMO (.NET: Ping, Dns, TcpClient, HttpWebRequest) de UMA sonda -> Sucesso, Detalhe, Enderecos, DuracaoMs, Erro, ErroTipo'
    'Test-SondasRede'                  = 'efeito (tráfego de leitura): as sondas por Invoke-BlocoParalelo, com prazo, na ordem do plano; sem resposta válida = indeterminado'
    'Get-InterpretacaoConectividade'   = 'pura: os 12 códigos REDE_*; ping sem resposta nunca é "sem rede"; tempo esgotado = inconclusivo; evidências genéricas; OferecerLimpezaDns só no REDE_DNS_FALHOU'
    'Invoke-TesteConectividade'        = 'efeito (orquestração só de leitura): inventário, plano, destinos na tela, sondas, interpretação, log e "Rede (conectividade)"; oferta S/N de limpar o DNS e nova sonda DNS'
    'Clear-CacheDns'                   = 'ação "Rede (cache DNS)": Auditoria NÃO APLICÁVEL, Simulação SIMULADO, sem operador ou sem administrador BLOQUEADO, confirmação S/N, Clear-DnsClientCache com a contagem do cache antes e depois (sem o cmdlet, ipconfig /flushdns, sem contagem)'
    'Show-ConfiguracaoRede'            = 'efeito (leitura, tela e log): interfaces e Wi-Fi; MAC e SSID só na tela e no log local; "Rede (inventário)"'
    'Add-LinhasMenuRede'               = 'pura: submenu da opção 15 (1 configuração, 2 conectividade, 3 cache de DNS com a nota do modo, 0 voltar) e a dica em texto'
    'Add-LinhasConfiguracaoRede'       = 'pura: tela da configuração de rede (interfaces e Wi-Fi)'
    'Add-LinhasResultadoConectividade' = 'pura: destinos antes das sondas; diagnóstico, próximo passo e uma linha por sonda'
    'Show-MenuRede'                    = 'efeito (console, na 14e): laço do submenu da opção 15 (1, 2, 3; 0, ENTER e EOF voltam; inválida = mensagem)'
    # Impressão (26 e 26b; o laço do submenu na 14e)
    'Get-RaizSistemaWindows'           = 'efeito (leitura do ambiente): %SystemRoot% num ponto único e simulável; a pasta da fila só é aceita dentro dela'
    'Read-EstadoImpressao'             = 'efeito (somente leitura): Spooler (Get-Service: estado, tipo de início, dependentes), impressoras (Get-Printer), trabalhos das impressoras LOCAIS (Get-PrintJob: Id, status e hora de envio; documento e dono nunca lidos; conexões não lidas) e a pasta da fila (DefaultSpoolDirectory ou o padrão; *.SHD/*.SPL do 1º nível); cada fonte com Consultado e Erro'
    'ConvertTo-NomesStatusImpressao'   = 'pura: status (texto do enum ou número) em nomes de sinalizadores pela tabela de bits; bit fora da tabela = "Código n"'
    'ConvertTo-StatusImpressora'       = 'pura: PrinterStatus -> rótulo e nível pelos 28 nomes do enum Printer.PrinterStatus (o mais grave; vazio ou desconhecido = SemDado, nunca Conforme)'
    'ConvertTo-StatusTrabalho'         = 'pura: JobStatus -> rótulo e ComErro (Error, Offline, Blocked, PaperOut ou UserIntervention)'
    'Get-TipoPortaImpressora'          = 'pura: tipo da porta pelo nome — WSD, TCP/IP, USB, LPT, Arquivo ou Outro'
    'Get-TrabalhosTravados'            = 'pura: travado = status com erro OU idade de pelo menos MinutosTrabalhoTravado (sem hora de envio, só o erro)'
    'Get-ValidacaoPastaSpool'          = 'pura: a pasta da fila pode ser limpa? X:\ absoluta e canônica, dentro de SystemRoot, nem a raiz nem System32, existente e sem reparse -> Valida, Codigo, Motivo, Caminho'
    'ConvertTo-EstadoImpressao'        = 'pura: modelo (Spooler, impressoras, trabalhos, travados, pasta com a validação, contagens, avisos) e o diagnóstico IMPRESSAO_* na ordem (impressora em atenção ou com status desconhecido nunca dá IMPRESSAO_OK)'
    'Get-ResultadoRemocaoTrabalhos'    = 'pura: CONCLUÍDO/PARCIAL/FALHOU da remoção pela fila relida (removidos, restantes, em exclusão, não confirmados, filas não lidas antes) e o próximo passo genérico'
    'Get-ResultadoReinicioSpooler'     = 'pura: CONCLUÍDO/PARCIAL/FALHOU do reinício pelo estado relido (Spooler fora de execução no fim ou parada que falhou = FALHOU; o próximo passo "inicie o serviço Spooler (services.msc)")'
    'Wait-EstadoServicoImpressao'      = 'efeito (leitura): espera o estado do serviço por sondagem (Get-Service), contando TENTATIVAS, nunca o relógio; sem WaitForStatus'
    'Stop-ServicoImpressao'            = 'efeito: Stop-Service -NoWait e confirmação por sondagem (60 x 500 ms = 30 s)'
    'Start-ServicoImpressao'           = 'efeito: Start-Service num runspace com prazo (Invoke-ComTempoLimite, 30 s) e confirmação por sondagem'
    'Remove-ArquivosFilaSpool'         = 'efeito: com o Spooler parado, revalida a pasta (e a cadeia de ancestrais desde SystemRoot) e apaga só *.SHD/*.SPL do 1º nível, conferindo cada arquivo; devolve apagados, falhas, bytes e restantes'
    'Invoke-RemocaoTrabalhosTravados'  = 'ação "Impressão (trabalhos travados)": Auditoria NÃO APLICÁVEL, configuração degradada BLOQUEADO (também na Simulação), Simulação SIMULADO, sem operador, sem administrador ou com outra instância BLOQUEADO; lista por impressora e "LIMPAR <n>" exato; Remove-PrintJob por trabalho; fila relida: CONCLUÍDO, PARCIAL ou FALHOU'
    'Invoke-ReinicioSpooler'           = 'ação "Impressão (Spooler)": as regras de modo da remoção (Assert-OperationAllowed Servico e a trava de instância inclusive; a faixa de MinutosTrabalhoTravado só a remoção confere) e a pasta validada; plano e "SPOOLER" exato; para os dependentes e o Spooler (30 s; parado desde a leitura = conferido de novo antes de apagar), apaga só *.SHD/*.SPL, inicia e religa na ordem inversa, relê; nunca reinicia o computador'
    'Add-LinhasMenuImpressao'          = 'pura: submenu da opção 16 (1 diagnóstico, 2 travados, 3 Spooler, 0 voltar) com a nota do modo (Auditoria, configuração degradada, Simulação, sem elevação) e a das impressoras vistas pela conta de execução'
    'Add-LinhasEstadoImpressao'        = 'pura: tela do diagnóstico (Spooler, impressoras, trabalhos, pasta da fila, avisos; fonte não consultada = [SEM DADO])'
    'Add-LinhasPlanoImpressao'         = 'pura: plano antes da confirmação (travados por impressora; passos do reinício, "TODAS as impressoras" com o que está nas filas lidas — fila não lida nunca vira "0 na fila" —, compartilhadas ou [SEM DADO] sem as impressoras, "O computador NÃO é reiniciado")'
    'Show-EstadoImpressao'             = 'efeito (leitura, tela e log): diagnóstico "Impressão (diagnóstico)" em todos os modos; Resultado = código, evidências só com contagens; fonte que falha = PARCIAL, todas = FALHOU'
    'Show-MenuImpressao'               = 'efeito (console, na 14e): laço do submenu da opção 16 (1, 2, 3; 0, ENTER e EOF voltam; inválida = mensagem)'
}
$Script:AtribuicoesPorVersao[$Script:ReleaseRedeImpressao736] = [ordered]@{
    '$Script:Versao'           = 'versão 7.3.6 (7.3.6-rede-impressao, derivada da 7.3.5-cabecalho-proposta, que deriva da 7.3.4-sem-travas, da 7.3.3-tela-imagem, da 7.3.2-ajustes-visuais, da 7.3.1-tela-referencia e da 7.3.0-refatoracao-7.12.0)'
    '$Script:Schema'           = 'quatro chaves novas (71): TestarConectividadeExterna, AlvosConectividade e TimeoutConectividadeSegundos (rede) e MinutosTrabalhoTravado (impressão; Destrutiva); as demais iguais'
    '$Script:FuncoesPurasTela' = 'as 19 funções puras novas — 7 da rede e 12 da impressão — entram na verificação de pureza'
    '$Script:NomesModuloRede'  = 'nova: nomes dos três módulos da opção 15 no relatório — Rede (inventário), Rede (conectividade) e Rede (cache DNS)'
}
$Script:EstruturaPorVersao[$Script:ReleaseRedeImpressao736] = [ordered]@{
    ArquivosNovos = [ordered]@{
        '25-Rede.ps1'             = [ordered]@{ Depois = '23-Selecao-SemBackup.ps1'; Motivo = 'opção 15 (Rede): coleta, decisões puras e sondas' }
        '25b-Rede-Acoes-Tela.ps1' = [ordered]@{ Depois = '25-Rede.ps1'; Motivo = 'opção 15 (Rede): ação (cache de DNS), orquestração e telas' }
        '26-Impressao.ps1'        = [ordered]@{ Depois = '25b-Rede-Acoes-Tela.ps1'; Motivo = 'opção 16 (Impressão): coleta (somente leitura) e decisões puras' }
        '26b-Impressao-Acoes.ps1' = [ordered]@{ Depois = '26-Impressao.ps1'; Motivo = 'opção 16 (Impressão): efeitos no serviço e na pasta da fila, ações e telas' }
    }
    Movidas = [ordered]@{}
}

# 7.3.7 — pedido do usuário: "Sim, começar a 7.3.7" (o que ficou da 7.3.6). Decisões dele: os diagnósticos só de leitura
# (estado do Windows, saúde dos discos, dispositivos com erro, ficha do equipamento, rede local, Entra ID e Intune) na
# OPÇÃO 7 e no relatório — o menu continua 0–16 —, e os extras: Windows Update só de leitura, as quatro chaves da rede e
# da impressão na opção 10, a estimativa do espaço do sistema e o launcher conferindo a pasta Modulo. Mais as pendências
# documentadas da 7.3.6 (inventário de mutações e três textos internos). Base: impressao-funcoes-v7.3.6.json
# (494 funções); TRÊS partes novas (27, 27b, 27c) com 33 funções (527); nenhuma função removida nem movida; nenhuma
# assinatura alterada; nenhuma chave de configuração nova (71); o menu continua 0–16.
$Script:ReleaseDiagnosticos737 = '7.3.7-diagnosticos-leitura'
$Script:AlteracoesDeclaradasPorVersao[$Script:ReleaseDiagnosticos737] = [ordered]@{
    'Invoke-ReinicioSpooler'        = 'documentação: as regras de modo são as da remoção, na mesma ordem (Assert-OperationAllowed e a trava de instância inclusive), menos a faixa de MinutosTrabalhoTravado, que só a remoção confere (código igual)'
    'Show-MenuTecnico'              = 'opção 7: depois do diagnóstico de segurança, Start-DiagnosticoEquipamento (somente leitura) no SEU Invoke-ComProtecao ("Diagnóstico do equipamento"), antes de Show-DetalhesDiagnostico; os demais despachos iguais'
    'Show-DetalhesDiagnostico'      = 'opção 7: depois dos detalhes, o bloco "Equipamento e Windows" (Add-LinhasEquipamento) com o modelo do estado ($Script:Estado.Equipamento, só lido; sem modelo, "[--] … não executado nesta sessão"); documentação'
    'Get-ModeloConfiguracoesAtual'  = 'opção 10: itens 20 (conectividade externa), 21 (alvos TCP, a lista no detalhe) e 22 (prazo de cada sonda) na sessão e 23 (trabalho de impressão travado, em minutos) em Avançado; documentação'
    'Show-Configuracoes'            = 'opção 10: itens 20–23 nesta sessão — 20 alterna TestarConectividadeExterna (ausente = ligada); 21 AlvosConectividade com as regras da carga (sem item vazio nem repetido) e o formato do teste (Get-PlanoConectividade), um erro = nada muda e o motivo na tela seguinte, "-" = nenhum; 22 TimeoutConectividadeSegundos 1–30; 23 MinutosTrabalhoTravado 1–1440, indisponível com a configuração degradada (como 10 e 12); ENTER e o fim da entrada cancelam; documentação'
    'New-SnapshotExecucao'          = 'esquema 6 (só acréscimo): campo Equipamento = ConvertTo-EquipamentoRelatorio do modelo da sessão ($null quando a opção 7 não rodou)'
    'ConvertTo-ObjetoRelatorioJson' = 'JSON: Equipamento, quando o snapshot o tem'
    'ConvertTo-RelatorioHtml'       = 'HTML: a seção "Equipamento e Windows" (ConvertTo-SecaoHtmlEquipamento, todo texto escapado) depois da seleção, quando o snapshot tem Equipamento'
}
$Script:FuncoesNovasPorVersao[$Script:ReleaseDiagnosticos737] = [ordered]@{
    # Leituras (27): blocos com prazo, Registro e dsregcmd — tudo SOMENTE LEITURA
    'Get-BlocoLeituraEquipamento'        = 'bloco AUTÔNOMO de UMA fonte (Ficha: CIM; Discos: Get-PhysicalDisk e Get-StorageReliabilityCounter; Dispositivos: CIM Win32_PnPEntity com erro; WindowsUpdate: COM, histórico (com o UpdateID e as categorias de cada item, revisão 7.3.7) e a busca OFFLINE; Espaco: pastas sem seguir link, com orçamento de tempo; o erro de um método do COM ou de um construtor vale pela mensagem ORIGINAL, sem o "Exception calling …" do PowerShell; revisão 7.3.7: classe do CIM que falha = lista VAZIA de processadores e de pentes e SlotsTotal nulo, nunca um item "fantasma") — só devolve o bloco; fora da lista de pureza, como Get-BlocoSondaRede'
    'Get-AlvosEspacoEquipamento'         = 'efeito (leitura do ambiente): as pastas da estimativa (cache do Windows Update, WER, Lixeira e Windows.old) pela raiz de Get-RaizSistemaWindows'
    'Invoke-LeiturasEquipamento'         = 'efeito (somente leitura): os blocos por Invoke-BlocoParalelo — em paralelo, uma chamada com o maior prazo (30 s); em sequência, uma por bloco com o SEU prazo (15, 20, 15, 30 e 20 s); sem resposta no prazo = TempoEsgotado'
    'Read-RegistroEquipamento'           = 'efeito (leitura do Registro LOCAL): versão do Windows, Inicialização Rápida e hibernação, política do Windows Update (WSUS, WUfB, MDM), matrículas de MDM e a última sincronização do OMA-DM; nada é gravado; revisão 7.3.7: chave da política (WindowsUpdate, AU ou a do MDM) que falha = PoliticaWU nula ("não verificada", nunca "padrão"; chave ausente continua política vazia) e a matrícula que não pôde ser lida vai em Erros ("Enrollments: …")'
    'Read-EntraDsregcmd'                 = 'efeito (leitura): "dsregcmd /status" por Invoke-NativeCommand (nunca /join, /leave, /debug nem /refreshprt); sem o executável, Disponivel=$false sem rodar nada'
    # Decisões (27b): puras, uma por fonte, e o resumo
    'New-AchadoEquipamento'              = 'pura: um achado (área, nível, texto genérico e o próximo passo em texto)'
    'Get-PesoNivelEquipamento'           = 'pura: gravidade do nível para ordenar e resumir (Falha 5 … Info 0)'
    'ConvertTo-DataUtcEquipamento'       = 'pura: [datetime], ISO 8601, o formato do dsregcmd ("… UTC") e o do OMA-DM ("yyyyMMddTHHmmssZ") -> UTC; ilegível = $null (nunca "agora")'
    'Format-DataEquipamento'             = 'pura: data UTC -> "dd/MM/yyyy HH:mm" no fuso local; -SoDia: o DIA em UTC, sem converter (revisão 7.3.7: a data da BIOS é meia-noite UTC e, no fuso local, cairia no dia anterior a oeste de Greenwich)'
    'Get-DiasDesdeEquipamento'           = 'pura: dias EXATOS entre a data e -AgoraUtc ([double]; ticks em [decimal], igual no 5.1 e no 7) — revisão 7.3.7: as decisões usam o valor exato (arredondado a 0,1 dia, 6,96 já valia 7 e 70 min viravam "menos de 1 min"); Max(0.0, …), não Max(0, …), que arredondava para inteiro; futuro = 0; ilegível = $null'
    'ConvertTo-EstadoFonteEquipamento'   = 'pura: resultado de um bloco -> Consultada, TempoEsgotado, SemPrivilegio ou Falhou (falha nunca vira "sem problemas")'
    'Get-TextoEstadoFonteEquipamento'    = 'pura: o texto "não verificado — …" de uma fonte não lida'
    'ConvertTo-WindowsEquipamento'       = 'pura: versão e build.UBR, último boot (7 dias ou mais, pelos dias EXATOS = Atencao; a idade do texto pelos segundos; DiasLigado com uma casa, só para exibir), Inicialização Rápida com hibernação e o reinício pendente (Pendente)'
    'ConvertTo-SerieEquipamento'         = 'pura: número de série útil; os genéricos do fabricante ("Default string", "To be filled by O.E.M.", só zeros) e os curtos demais = $null'
    'ConvertTo-FichaEquipamento'         = 'pura: fabricante, modelo, série, BIOS (o dia em UTC), CPU, memória instalada × utilizável (menos de 75% = Atencao) e os pentes, volumes fixos (menos de 10% livre = Atencao), bateria (menos de 60% = Atencao) e os certificados UEFI bloqueados pelo firmware com fabricante, modelo e BIOS; revisão 7.3.7: classe não lida = processador, memória instalada e slots NULOS ("n/d"), nunca 0, e a bateria sem a capacidade de projeto lida = "não verificada"'
    'ConvertTo-DiscosEquipamento'        = 'pura: saúde física — Unhealthy ou Predictive Failure = Falha; Warning, Degraded, erro não corrigido, desgaste de 70% ou temperatura de 70 °C = Atencao; desgaste de 90% = Falha; sem contadores ou com TODOS vazios (USB, máquina virtual, sem administrador) = dado ausente, nunca Conforme; lido em parte, o que falta fica nulo, nunca 0 erro (revisão 7.3.7)'
    'Get-DescricaoCodigoDispositivo'     = 'pura: código do Gerenciador de Dispositivos -> descrição, nível e próximo passo (22 = Info, 14 = Pendente)'
    'ConvertTo-DispositivosEquipamento'  = 'pura: dispositivos com erro agrupados por nome e código; 45 (não conectado agora) fora, contado em Ignorados'
    'ConvertFrom-SaidaDsregcmd'          = 'pura: linhas do "dsregcmd /status" -> campo: valor (o 1º de cada campo), em qualquer idioma'
    'ConvertTo-IsoEquipamento'           = 'pura: data -> texto ISO 8601 em UTC; ilegível = $null'
    'ConvertTo-ContasEquipamento'        = 'pura: a conta da sessão e a de execução; diferentes = Atencao (o PRT lido é o da conta de execução)'
    'ConvertTo-RedeEquipamento'          = 'pura: a situação da rede local pelo inventário da 7.3.6 (sem placa física conectada ou APIPA = Falha, sem gateway = Atencao) e o Wi-Fi; os textos sem endereço, MAC nem SSID; as placas e o Wi-Fi vão, sem marcador, para as linhas de detalhe da tela (revisão 7.3.7: só o comentário mudou)'
    'ConvertTo-EntraEquipamento'         = 'pura: junção (Entra ID, híbrido, domínio AD ou nenhuma), autenticação do dispositivo, PRT (NO no Entra ID = Atencao), Windows Hello, MDM/Intune (matrículas não lidas = "não verificado") e a última sincronização (mais de 7 dias, pelos dias EXATOS = Atencao)'
    'ConvertTo-WindowsUpdateEquipamento' = 'pura: política (WSUS, adiamentos, versão-alvo, NoAutoUpdate = Atencao, MDM; nula = "não verificada"), última instalação SEM as definições do antivírus (categoria E0789628-… ou o título/KB delas; mais de 45 dias, pelos dias EXATOS = Atencao; histórico só de definições = "há pelo menos N dias" ou sem dado), falhas de 30 dias sem sucesso POSTERIOR do mesmo UpdateID, KB ou título sem a "(Versão …)" (Atencao, com o código 0x…), última busca (com a data nas pendentes), pendentes da busca OFFLINE e o reinício exigido (Pendente)'
    'ConvertTo-EspacoEquipamento'        = 'pura: estimativa do espaço (só contagem; contado em parte = "pelo menos") com a Limpeza de Disco em TEXTO'
    'Get-ResumoEquipamento'              = 'pura: contagem por nível, o nível geral, o texto curto com as palavras dos marcadores (revisão 7.3.7: "aviso(s)" para Atencao, o [AVISO] da tela; "pendente(s)" para Pendente, o [ATENÇÃO]) e os prioritários (Falha, Atencao, Pendente)'
    'Get-ModeloEquipamento'              = 'pura: o modelo da opção 7 e do relatório (fontes com o estado, Windows, ficha, discos, dispositivos, rede, contas, Entra ID/Intune, Windows Update, espaço e o resumo)'
    # Tela e relatório (27c)
    'Start-DiagnosticoEquipamento'       = 'efeito (somente leitura, estado e log): opção 7 — Registro, sinais de reinício, dsregcmd, inventário de rede e Wi-Fi e os blocos com prazo, cada leitura no seu try; o modelo vai para $Script:Estado.Equipamento; log só INFO (nenhum módulo registrado: o status final e o código de saída não mudam); o início anuncia o teto das consultas com prazo no modo usado (em paralelo, o maior prazo: 30 s; em sequência, a soma: 100 s)'
    'Get-TextoModoEquipamento'           = 'pura: modo das leituras com prazo em texto (em paralelo, em sequência, não executadas)'
    'Get-TextoAreaEquipamento'           = 'pura: nome da área de um achado'
    'Add-LinhasEquipamento'              = 'pura: bloco "Equipamento e Windows" da opção 7 (por área, os achados com o marcador do nível e o próximo passo em texto — cada marcador é um achado contado no resumo; na Rede, sem marcador, as placas conectadas e a rede Wi-Fi: revisão 7.3.7, antes a tela da opção 15 inteira; sem modelo, "[--] … não executado nesta sessão")'
    'ConvertTo-EquipamentoRelatorio'     = 'pura: a seção Equipamento do snapshot (esquema 6) e do JSON — sem endereço IP, gateway nem DNS'
    'ConvertTo-SecaoHtmlEquipamento'     = 'seção HTML "Equipamento e Windows" com todo texto escapado (ConvertTo-TextoHtml); pura, fora de $Script:FuncoesPurasTela (a lista da TELA), como as outras seções do HTML; a pureza dela e dos auxiliares (Format-Bytes, Get-TextoAreaEquipamento, Get-TextoModoEquipamento e, desde a revisão, os três de data: ConvertTo-DataUtcEquipamento, Format-DataEquipamento e Get-DiasDesdeEquipamento) é conferida pelo parser na Revisao780 A13.6; revisão 7.3.7: Atencao como "Aviso", a última busca no fato do Windows Update, "n/d" no contador lido em parte, o dia UTC da data da BIOS e os dias completos do último reinício pelo valor exato'
}
$Script:AtribuicoesPorVersao[$Script:ReleaseDiagnosticos737] = [ordered]@{
    '$Script:Versao'                     = 'versão 7.3.7 (7.3.7-diagnosticos-leitura, derivada da 7.3.6-rede-impressao, que deriva da 7.3.5-cabecalho-proposta, da 7.3.4-sem-travas, da 7.3.3-tela-imagem, da 7.3.2-ajustes-visuais, da 7.3.1-tela-referencia e da 7.3.0-refatoracao-7.12.0)'
    '$Script:Estado'                     = 'campo novo Equipamento ($null até a opção 7 rodar): o modelo dos diagnósticos só de leitura; os demais iguais'
    '$Script:EsquemaSnapshot'            = 'esquema 6 (SÓ ACRÉSCIMOS): Equipamento'
    '$Script:FuncoesPurasTela'           = 'as 26 funções puras novas (27b e 27c) entram na verificação de pureza; os comentários das versões antigas passaram para a linha do nome (a parte 14 continua com até 600 linhas)'
    '$Script:CamposIdentidadeTelemetria' = 'campos novos mascarados na telemetria: NumeroSerie, Mac, Ssid, TenantNomeEntra, TenantIdEntra, DeviceIdEntra, UpnMatriculaIntune e WUServer'
    '$Script:FontesEquipamento'          = 'nova: as fontes com prazo do diagnóstico do equipamento (Ficha 15 s, Discos 20 s, Dispositivos 15 s, WindowsUpdate 30 s, Espaco 20 s), na ordem'
}
$Script:EstruturaPorVersao[$Script:ReleaseDiagnosticos737] = [ordered]@{
    ArquivosNovos = [ordered]@{
        '27-Equipamento-Leituras.ps1'        = [ordered]@{ Depois = '26b-Impressao-Acoes.ps1'; Motivo = 'opção 7 (diagnósticos só de leitura): blocos com prazo, Registro e dsregcmd' }
        '27b-Equipamento-Decisoes.ps1'       = [ordered]@{ Depois = '27-Equipamento-Leituras.ps1'; Motivo = 'opção 7: conversões e decisões puras, uma por fonte, e o resumo com níveis' }
        '27c-Equipamento-Tela-Relatorio.ps1' = [ordered]@{ Depois = '27b-Equipamento-Decisoes.ps1'; Motivo = 'opção 7: coleta (efeito, só leitura), bloco da tela e as seções do snapshot, do JSON e do HTML' }
    }
    Movidas = [ordered]@{}
}
# 8.0.0 — pedido do usuário: analisar os projetos stationcare-enterprise e painel-suporte-ti (dados externos, não
# confiáveis; o StationCare não tem licença: só ideias, nenhum código) e incluir os elementos no projeto como versão 8,
# refatorando o código (visual, qualidade e funções para um analista de suporte) SEM retirar nenhuma função. Decisões
# (modo automático, no CHANGELOG-v8.0.0.md): opções 17 (Análise de problemas), 18 (Programas e inicialização, com CSV)
# e 19 (Atendimento: chamado, técnico e o histórico lido dos relatórios e logs que já existem), o guia "?" no menu
# Técnico, o índice de saúde 0–100 na tela e no relatório e o painel do HTML; as correções B1–B9 (pendências da 7.3.7);
# partes com até 600 linhas. Base: impressao-funcoes-v7.3.7.json (527 funções); 21 partes novas (7 de conteúdo novo e
# 14 da divisão por tamanho); 128 funções novas (655); NENHUMA removida; 101 movidas (80 com o texto igual); 93 alteradas
# (65 só em comentários — ajuda nova e o motivo dos catch vazios — e 28 no código); UMA assinatura alterada
# (Get-ModeloEstadoTela: +Saude, opcional); nenhuma chave de configuração nova (71); o menu passa a 0–19; o snapshot
# passa ao esquema 7 só com acréscimos.
$Script:ReleaseAnalista800 = '8.0.0-analista-suporte'
$Script:AlteracoesDeclaradasPorVersao[$Script:ReleaseAnalista800] = [ordered]@{
    # mudanças de CÓDIGO (29)
    'Get-ModeloEstadoTela'               = 'ASSINATURA: +Saude (opcional; $null, o padrão, não acrescenta nada — as chamadas antigas montam o mesmo modelo). Com o índice da sessão, o bloco "Saúde:" (Get-BlocoSaudeTela) entra logo depois da Segurança: "NN/100 · rótulo", a cobertura parcial ou "não avaliada (opções 7 e 17)"; documentação'
    'Show-TelaPrincipal'                 = 'tela principal: passa -Saude (Get-ModeloSaudeAtual) a Get-ModeloEstadoTela — o índice de saúde na linha de estado; o motivo do catch vazio em comentário'
    'Get-ModeloMenuTecnico'              = 'menu: grupo novo "Atendimento" (coluna 1, antes de "Configuração") com [17] Análise de problemas, [18] Programas e inicialização e [19] Atendimento e as descrições; nenhum com [ADM] (as três só leem; a 18 grava só os CSV na pasta de logs); documentação 0–19'
    'Split-TelaEmPaginas'                = 'rodapé da paginação da tela principal: "as opções 1–19 valem em qualquer página" (dizia 1–16; 17, 18 e 19 também valem em qualquer página do menu Técnico) — texto da mesma largura, nada mais muda. Com o grupo Atendimento, a tela completa em 80 colunas precisa de 25 linhas (antes 22): abaixo disso ela é paginada'
    'Show-MenuTecnico'                   = 'menu: prompt "Escolha uma opção (? = guia): "; 17, 18, 19 e "?" (sozinho ou com o número: "?7", "? 7") vão para Invoke-OpcaoAnalista; opção inválida "de 0 a 19 (ou ? para o guia das opções)" com o texto digitado por Format-OpcaoDigitada (o mesmo corte em 12 caracteres); os demais despachos iguais'
    'Show-MenuDomestico'                 = 'opção inválida: o texto digitado por Format-OpcaoDigitada (14-Tela-Primitivas; o mesmo corte em 12 caracteres e "..."), em vez da expressão repetida em cada menu; mensagem igual'
    'Show-Configuracoes'                 = 'opção inválida: o texto digitado por Format-OpcaoDigitada (14-Tela-Primitivas; o mesmo corte em 12 caracteres e "..."); mensagem igual'
    'Show-MenuRede'                      = 'submenu: mostrar as linhas, perguntar "Escolha (0 volta): " e ler a opção num passo só, Read-OpcaoSubmenu (14e; a mesma tela, o mesmo prompt em ciano e a mesma leitura), e a opção inválida por Format-OpcaoDigitada; mensagens iguais; o motivo do catch vazio em comentário'
    'Show-MenuImpressao'                 = 'submenu: mostrar as linhas, perguntar "Escolha (0 volta): " e ler a opção num passo só, Read-OpcaoSubmenu (14e; a mesma tela, o mesmo prompt em ciano e a mesma leitura), e a opção inválida por Format-OpcaoDigitada; mensagens iguais; o motivo do catch vazio em comentário'
    'Show-MenuPoliticas'                 = 'submenu: mostrar as linhas, perguntar "Escolha (0 volta): " e ler a opção num passo só, Read-OpcaoSubmenu (14e; a mesma tela, o mesmo prompt em ciano e a mesma leitura), e a opção inválida por Format-OpcaoDigitada; mensagens iguais; o motivo do catch vazio em comentário'
    'Get-ModeloPainel'                   = 'DIVIDIDA em funções puras menores (14h: coleta, status e um item por linha do painel), com o MESMO modelo para as mesmas entradas — Test-EquivalenciaPura (ferramenta da rodada): 20.000 casos no PowerShell 7 e 5.000 no 5.1, 0 diferença; movida para a 14h'
    'Invoke-RetencaoLogs'                = 'retenção: também os CSV da opção 18 (Manutencao_Windows_*.csv e o .tmp deles), pela mesma idade dos logs, JSON e HTML; o motivo do catch vazio em comentário'
    'Add-OperacaoRegistro'               = 'B7: [Math]::Max(0.0, …) na DuracaoSegundos — com Max(0, …) o PowerShell escolhia a sobrecarga INTEIRA e a duração de cada etapa saía arredondada para inteiro antes do Round de 2 casas (Max(0, 1.7) = 2, no 5.1 e no 7); o resto igual'
    'Get-TimeoutEtapaAD'                 = 'B7: [Math]::Max(0.0, $saldo) no motivo do tempo esgotado — com Max(0, …) o saldo saía arredondado para inteiro antes do Round de 2 casas; o resto igual'
    'New-SnapshotExecucao'               = 'esquema 7 (só acréscimos): Saude (Get-SaudeSnapshot), Analise (ConvertTo-AnaliseRelatorio), Programas (ConvertTo-ProgramasRelatorio) e Atendimento (ConvertTo-AtendimentoRelatorio) — $null quando a opção não rodou; o motivo de cada catch vazio em comentário'
    'ConvertTo-ObjetoRelatorioJson'      = 'JSON: Saude, Analise, Programas e Atendimento, quando o snapshot os tem (esquema 7)'
    'Write-JsonReport'                   = 'o JSON também é gravado quando há dados de atendimento nesta sessão (Test-AtendimentoRegistrado: o histórico da opção 19 lê esses relatórios); o motivo do catch vazio em comentário'
    'Write-FinalReport'                  = 'o HTML também é gravado quando há dados de atendimento nesta sessão (Test-AtendimentoRegistrado); o motivo do catch vazio em comentário'
    'ConvertTo-RelatorioHtml'            = 'HTML: o painel do topo (ConvertTo-SecaoHtmlPainel: anel do índice de saúde, cobertura, um cartão por diagnóstico e o do atendimento), os atalhos das seções presentes (Get-AtalhosRelatorioHtml) e as seções dos diagnósticos (ConvertTo-SecoesHtmlDiagnostico: Equipamento, Análise de problemas e Programas e inicialização), com o CSS do painel e dos cartões (também na impressão); depois, DIVIDIDA em uma função pura por seção do documento (20d) com o MESMO documento para o mesmo snapshot — Test-EquivalenciaPura (ferramenta da rodada): 804 casos, 0 diferença, no PowerShell 7 e no 5.1; movida para a 20d'
    'ConvertTo-InventarioRede'           = 'B4: os servidores DNS de cada placa por Get-ServidoresDnsUnicos — sem repetição (sem diferenciar maiúsculas), sem espaço nas pontas e na ordem em que vieram (o fec0:0:0:ffff:: continua fora)'
    'Get-InterpretacaoConectividade'     = 'DIVIDIDA em funções puras menores (25c: leituras das sondas, situação, código, textos e evidências), com o MESMO resultado para as mesmas entradas — Test-EquivalenciaPura (ferramenta da rodada): 25.400 casos no PowerShell 7 e 10.400 no 5.1, os 12 códigos REDE_*, 0 diferença; a ajuda (as regras na ordem) continua aqui; movida para a 25c'
    'Get-BlocoLeituraEquipamento'        = 'cada ramo do switch virou uma função (Get-BlocoEquipamentoFicha, …Discos, …Dispositivos, …WindowsUpdate e …Espaco) que devolve o mesmo bloco — Discos, Dispositivos e Espaco com o texto igual; Ficha com B2 e B3 e WindowsUpdate com B1 (ver as funções novas); fonte desconhecida continua $null'
    'Invoke-LeiturasEquipamento'         = 'o despacho com prazo (em paralelo ou em sequência e o resultado por fonte) foi para Invoke-FontesComPrazo, com o mesmo texto, que serve também à opção 17; os blocos e os prazos iguais'
    'Read-RegistroEquipamento'           = 'B5: da chave AU da política, também NoAutoRebootWithLoggedOnUsers, ScheduledInstallDay e ScheduledInstallTime (só leitura), para a origem separar o agendamento de uma política de grupo'
    'ConvertTo-FichaEquipamento'         = 'B2: os volumes por ConvertTo-VolumesFichaEquipamento — a unidade virtual sem partição em disco (como a do Google Drive) fica FORA da ficha, contada num achado Info; B3: a bateria tem UMA linha só — o erro das classes BatteryStaticData e BatteryFullChargedCapacity vai para a linha da bateria em vez de virar outra linha "não verificado" — e as mensagens de erro sem espaço nas pontas'
    'ConvertTo-WindowsUpdateEquipamento' = 'B1: os registros de aplicativos da Microsoft Store (Test-RegistroStoreWU: serviço da Store, cliente ou título de pacote) ficam fora da última instalação e das falhas e são contados à parte (AppsStore, com um achado Info), e a data de instalação do próprio Windows só vale sem eles no histórico; B5: a origem por Get-OrigemPoliticaWU — a política que só agenda (AUOptions, reinício, dia e hora) é Agendamento ("as atualizações vêm da Microsoft", com um achado Info), não "política de grupo"; movida para a 27d'
    'Add-LinhasEquipamento'              = 'o texto da origem do Windows Update por Get-TextoFonteWindowsUpdate (27d; a mesma tabela da tela e do HTML, com o Agendamento de B5)'
    'ConvertTo-SecaoHtmlEquipamento'     = 'o texto da origem do Windows Update por Get-TextoFonteWindowsUpdate (27d; a mesma tabela da tela, com o Agendamento de B5)'
    'ConvertTo-EquipamentoRelatorio'     = 'o seletor de campos por Select-CamposRelatorio (27c; o mesmo resultado: objeto nulo = $null, campos na ordem pedida, ausente = $null), comum com a seção da opção 17'
    # só COMENTÁRIOS (65): a ajuda que faltava e o motivo de cada catch vazio — o código é o mesmo (Get-DiffFuncoes800, pelos tokens)
    'Backup-UserProfile'                 = 'documentação: o motivo de cada um dos 4 catch vazios em comentário (código igual)'
    'Confirm-SelecaoSemBackup'           = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Confirm-UserDeletion'               = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'ConvertFrom-ValorConfig'            = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Enable-FundoAzul'                   = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Exit-BloqueioManutencao'            = 'documentação: ajuda nova (comentário de bloco: o que faz e o que devolve); o motivo de cada um dos 2 catch vazios em comentário (código igual)'
    'Format-TelaPrincipal'               = 'documentação: as opções 0–19 nunca são omitidas (código igual)'
    'Format-TelaPrincipalEnxuta'         = 'documentação: as opções 0–19 nunca são omitidas (código igual; movida para a 14g, EstruturaPorVersao)'
    'Get-AlvoDoLink'                     = 'documentação: ajuda nova (comentário de bloco: o que faz e o que devolve); o motivo de cada um dos 2 catch vazios em comentário (código igual)'
    'Get-AvaliacaoSelecaoSemBackup'      = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Get-CatalogoNavegadores'            = 'documentação: comentário de bloco novo sobre cada entrada do catálogo (chave, nome, família, processos, raízes de dados e de cache, layout dos perfis e se exige raiz explícita); a ajuda de antes, logo acima da função, continua (código igual)'
    'Get-DimensoesConsole'               = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Get-DownloadsFolder'                = 'documentação: ajuda nova (comentário de bloco: o que faz e o que devolve); o motivo do catch vazio em comentário (código igual)'
    'Get-EspacoLivreDestino'             = 'documentação: o motivo de cada um dos 3 catch vazios em comentário (código igual)'
    'Get-EvidenciaAtividadeAD'           = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Get-EvidenciaInstalacao'            = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Get-EvidenciaPresencaAD'            = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Get-IdentidadesTelemetria'          = 'documentação: o motivo de cada um dos 3 catch vazios em comentário (código igual)'
    'Get-InventarioSessoes'              = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Get-MachineSid'                     = 'documentação: ajuda nova (comentário de bloco: o que faz e o que devolve); o motivo do catch vazio em comentário (código igual)'
    'Get-ManifestoPasta'                 = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Get-NavegadoresInstalados'          = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Get-PacoteTelemetria'               = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Get-PerfisAtivos'                   = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Get-PrivilegioContaAD'              = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Get-SessoesQueryUser'               = 'documentação: o motivo de cada um dos 2 catch vazios em comentário (código igual)'
    'Get-SidDoPerfilPorPasta'            = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Get-SystemInformation'              = 'documentação: ajuda nova (comentário de bloco: o que faz e o que devolve); o motivo de cada um dos 5 catch vazios em comentário (código igual)'
    'Get-TopologiaDominioAD'             = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Get-UltimoUsoPerfil'                = 'documentação: o motivo de cada um dos 2 catch vazios em comentário (código igual)'
    'Get-VolumeDoWindows'                = 'documentação: o motivo de cada um dos 2 catch vazios em comentário (código igual)'
    'Initialize-Application'             = 'documentação: ajuda nova (comentário de bloco: o que faz e o que devolve); o motivo de cada um dos 3 catch vazios em comentário (código igual)'
    'Invoke-AtualizacaoCertificadosUEFI' = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Invoke-ComTempoLimite'              = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Invoke-EnvioTelemetria'             = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Invoke-Main'                        = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Invoke-ManutencaoWindows'           = 'documentação: o motivo de cada um dos 4 catch vazios em comentário (código igual)'
    'Invoke-NativeCommand'               = 'documentação: o motivo de cada um dos 2 catch vazios em comentário (código igual)'
    'Invoke-OperacaoLonga'               = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Invoke-PreVoo'                      = 'documentação: o motivo de cada um dos 2 catch vazios em comentário (código igual)'
    'Invoke-RevalidacaoImediata'         = 'documentação: o motivo de cada um dos 2 catch vazios em comentário (código igual)'
    'Invoke-SelecaoSemBackup'            = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Invoke-VerificacaoSfc'              = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Read-InventarioRede'                = 'documentação: o motivo de cada um dos 4 catch vazios em comentário (código igual)'
    'Remove-ArvorePerfil'                = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Remove-FirefoxPersonalDataSafely'   = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Remove-OrphanProfileRegistry'       = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Remove-TemporaryItemSafely'         = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Remove-UserProfileControlled'       = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Request-Elevacao'                   = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Restore-CoresConsole'               = 'documentação: o motivo de cada um dos 2 catch vazios em comentário (código igual)'
    'Show-Cabecalho'                     = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Show-LinhasPaginadas'               = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Show-SeletorSemBackup'              = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Show-UserSelection'                 = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Start-DiagnosticoEquipamento'       = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Start-Logging'                      = 'documentação: ajuda nova (comentário de bloco: o que faz e o que devolve); o motivo do catch vazio em comentário (código igual)'
    'Sync-SystemTime'                    = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Test-AssinaturaScript'              = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Test-CancelamentoSolicitado'        = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Test-PosCondicaoExclusaoPerfil'     = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Test-ReinicializacaoPendente'       = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Write-HtmlReport'                   = 'documentação: o motivo do catch vazio em comentário (código igual)'
    'Write-Log'                          = 'documentação: ajuda nova (comentário de bloco: o que faz e o que devolve); o motivo do catch vazio em comentário (código igual)'
    'Write-Titulo'                       = 'documentação: ajuda nova (comentário de bloco: o que faz e o que devolve); o motivo do catch vazio em comentário (código igual)'
}
$Script:FuncoesNovasPorVersao[$Script:ReleaseAnalista800] = [ordered]@{
    # 14-Tela-Primitivas.ps1 (1)
    'Get-BlocoSaudeTela' = 'pura: o bloco "Saúde:" da linha de estado a partir de Get-IndiceSaude — "NN/100 · rótulo" e, com cobertura parcial, "(cobertura parcial: opção N)"; sem índice, "não avaliada (opções 7 e 17)" ou, com as opções rodadas e nenhuma fonte lida, "não avaliada (nenhuma fonte lida)". Sem -Saude: nada (nenhum bloco, nem $null).'
    # 14e-Menus.ps1 (3)
    'Read-OpcaoSubmenu'    = 'efeito (console e leitura do operador): o passo comum dos submenus das opções 5, 15, 16 e 19 — mostra as linhas já montadas (Write-LinhasTela), pergunta "Escolha (0 volta)" e lê UMA opção (Read-OpcaoOperador). Devolve o texto digitado, sem espaços nas pontas, ou $null no fim da entrada (EOF), que o submenu trata como voltar.'
    'Format-OpcaoDigitada' = 'pura: o que o operador digitou, para a mensagem "Opção inválida" dos menus — até 12 caracteres como está; mais que isso, os 12 primeiros e "...". Antes repetido em cada menu.'
    'Invoke-OpcaoAnalista' = 'efeito (console, na 14e): despacho, no menu Técnico, das opções do atendimento do analista — 17 (Análise de problemas) e 18 (Programas e inicialização) só leem (a 18 grava só os dois CSV na pasta de logs), cada uma no seu Invoke-ComProtecao, com o cabeçalho antes e o ENTER no fim; 19 = submenu do atendimento; "?" mostra o guia de todas as opções e "?N" (ou "? N") só o da opção N'
    # 25-Rede.ps1 (1)
    'Get-ServidoresDnsUnicos' = 'pura: os servidores DNS de uma placa, sem espaços nas pontas e sem repetição (o mesmo servidor listado uma vez por família ou por leitura aparece uma vez, sem diferenciar maiúsculas), na ordem em que vieram; os fec0:0:0:ffff:: (padrão obsoleto do IPv6) ficam de fora.'
    # 27-Equipamento-Leituras.ps1 (6)
    'Get-BlocoEquipamentoFicha'         = 'bloco AUTÔNOMO da fonte Ficha da opção 7 (CIM: sistema, BIOS, gabinete, Windows, processadores, pentes, volumes fixos e bateria) — o ramo Ficha de Get-BlocoLeituraEquipamento da 7.3.7 com B2 (Win32_LogicalDiskToPartition: volume sem partição = Virtual; associação não lida = Virtual nulo e o volume continua na ficha) e B3 (a mensagem do erro sem espaço no fim); só devolve o bloco (fora da lista de pureza: o bloco lê o Windows); complexidade 34, a única função nova acima de 25 — bloco autônomo, roda sem as funções do módulo'
    'Get-BlocoEquipamentoDiscos'        = 'bloco AUTÔNOMO da fonte Discos da opção 7 (Get-PhysicalDisk e Get-StorageReliabilityCounter) — o ramo Discos de Get-BlocoLeituraEquipamento da 7.3.7, com o mesmo texto; só devolve o bloco (fora da lista de pureza: o bloco lê o Windows)'
    'Get-BlocoEquipamentoDispositivos'  = 'bloco AUTÔNOMO da fonte Dispositivos da opção 7 (CIM Win32_PnPEntity com erro) — o ramo Dispositivos de Get-BlocoLeituraEquipamento da 7.3.7, com o mesmo texto; só devolve o bloco (fora da lista de pureza: o bloco lê o Windows)'
    'Get-BlocoEquipamentoWindowsUpdate' = 'bloco AUTÔNOMO da fonte WindowsUpdate da opção 7 (COM do Windows Update: histórico e a busca OFFLINE; nada é buscado na rede nem instalado) — o ramo WindowsUpdate de Get-BlocoLeituraEquipamento da 7.3.7 com B1 (o serviço, ServicoId, e o cliente que pediu, Cliente, de cada registro do histórico) e o motivo dos catch vazios em comentário; só devolve o bloco (fora da lista de pureza: o bloco lê o Windows)'
    'Get-BlocoEquipamentoEspaco'        = 'bloco AUTÔNOMO da fonte Espaco da opção 7 (o tamanho das pastas da estimativa, sem seguir link, com orçamento de tempo) — o ramo Espaco de Get-BlocoLeituraEquipamento da 7.3.7, com o mesmo texto; só devolve o bloco (fora da lista de pureza: o bloco lê o Windows)'
    'Invoke-FontesComPrazo'             = 'efeito (somente leitura): o despacho comum das leituras com prazo — o código que era de Invoke-LeiturasEquipamento, com o mesmo texto, agora usado também por Invoke-LeiturasAnalise (opção 17). Coleta paralela ativa: UMA chamada a Invoke-BlocoParalelo com todos, prazo = o maior; senão, uma por item com o SEU prazo (-Sequencial); por fonte {Nome, Prazo, Saida, Erro}; sem resposta = "sem resposta do bloco"'
    # 27b-Equipamento-Decisoes.ps1 (1)
    'ConvertTo-VolumesFichaEquipamento' = 'pura: os volumes fixos da ficha — {Volumes, Virtuais}. Volumes: letra, tamanho, livre, % livre (1 casa), sistema de arquivos e o nível (menos de 10% livre = Atencao), só os com tamanho; Virtuais (B2): as letras das unidades virtuais (sem partição em disco, como a do Google Drive), que ficam FORA da ficha e são contadas à parte.'
    # 27c-Equipamento-Tela-Relatorio.ps1 (1)
    'Select-CamposRelatorio' = 'pura: cópia rasa de -Objeto só com os -Campos pedidos, na ordem pedida (campo ausente = $null); objeto nulo = $null. O seletor comum das seções do relatório (ConvertTo-EquipamentoRelatorio e, na 28c, ConvertTo-AnaliseRelatorio): o que não está na lista não vai para o snapshot, o JSON nem a telemetria.'
    # 20c-Relatorio-Painel.ps1 (5)
    'Get-ClasseNivelHtml'             = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): a classe CSS do relatório para um nível (Falha = bad; Conforme = ok; Atencao, Pendente e SemDado = warn; o resto = info).'
    'Get-SvgAnelSaude'                = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): o anel do índice de saúde em SVG embutido. -Indice $null = anel vazio com "—" (não avaliado). O rótulo acessível (aria-label) diz o número e a faixa; o traço usa a cor do texto do contêiner (classe do nível).'
    'ConvertTo-SecaoHtmlPainel'       = 'seção HTML (pura, fora de $Script:FuncoesPurasTela, como as outras seções do HTML): o painel do topo do relatório a partir do snapshot — o anel e o texto do índice de saúde (Saude), a cobertura e as contagens por nível, um cartão por diagnóstico (Equipamento = opção 7, Analise = 17, Programas = 18; o que não rodou diz qual opção rodar) e o cartão do atendimento (opção 19); tudo escapado (ConvertTo-TextoHtml)'
    'Get-AtalhosRelatorioHtml'        = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): os atalhos (nav) do relatório — os de sempre e, só quando a seção existe no snapshot, Equipamento, Análise e Programas (nenhum atalho para uma seção ausente). Devolve o HTML do <nav>.'
    'ConvertTo-SecoesHtmlDiagnostico' = 'seção HTML (pura, fora de $Script:FuncoesPurasTela, como as outras seções do HTML; extraída de ConvertTo-RelatorioHtml): as seções dos diagnósticos só de leitura, na ordem e cada uma só quando existe no snapshot — Equipamento e Windows (opção 7), Análise de problemas (17) e Programas e inicialização (18); sem nenhuma, texto vazio'
    # 28-Analise-Leituras.ps1 (8)
    'Get-BlocoLeituraAnalise'     = 'só DEVOLVE o bloco de leitura de uma fonte da opção 17 (fora da lista de pureza: o bloco lê o Windows, como Get-BlocoLeituraEquipamento) — cada bloco é AUTÔNOMO (runspace próprio, sem funções do módulo) e devolve texto, números e datas ISO em UTC; a consulta que falha vai, com a mensagem, no campo Erro da parte dela (as outras partes continuam lidas)'
    'Get-BlocoAnaliseEventos'     = 'bloco AUTÔNOMO da fonte Eventos da opção 17 (Get-WinEvent com filtro e teto): desligamentos, telas azuis, erros de hardware (WHEA) e de disco, limitação do processador e tempo de inicialização em 30 dias; travamentos de aplicativos em 7 dias; só devolve o bloco (fora da lista de pureza)'
    'Get-BlocoAnaliseDesempenho'  = 'bloco AUTÔNOMO da fonte Desempenho da opção 17: 5 amostras por CIM (processador, memória, disco e os processos que mais usam); só devolve o bloco (fora da lista de pureza)'
    'Get-BlocoAnaliseProtecao'    = 'bloco AUTÔNOMO da fonte Protecao da opção 17: Central de Segurança, Defender, firewall e UAC; só devolve o bloco (fora da lista de pureza)'
    'Get-BlocoAnaliseEnergia'     = 'bloco AUTÔNOMO da fonte Energia da opção 17: plano de energia, bateria e o disco do sistema; só devolve o bloco (fora da lista de pureza)'
    'Get-BlocoAnalisePerifericos' = 'bloco AUTÔNOMO da fonte Perifericos da opção 17: serviços de áudio, dispositivos de som e câmera e a privacidade de câmera e microfone da conta da sessão; só devolve o bloco (fora da lista de pureza)'
    'Invoke-LeiturasAnalise'      = 'efeito (somente leitura): monta os blocos de Get-BlocoLeituraAnalise e os roda pelo despacho comum (Invoke-FontesComPrazo, o mesmo da opção 7). Coleta paralela ativa: uma chamada com todos, prazo = o maior (25 s); senão, uma por bloco, cada uma com o SEU prazo (Eventos 25, Desempenho 15, Protecao 15, Energia 15, Perifericos 15). Devolve {Modo, Segundos, Resultados}: por fonte, {Nome, Prazo, Saida (o objeto do bloco ou $null), Erro}.'
    'Get-SidContaSessao'          = 'efeito (leitura): SID da conta da SESSÃO (a identidade de Update-IdentidadeSessao) para ler a privacidade de câmera e microfone DELA no HKEY_USERS — com o técnico numa conta administrativa diferente, o HKCU do processo não é o do usuário. Conta não verificada ou que não se traduz = '''' (a leitura usa a conta de execução e diz isso). O SID só é passado ao bloco de periféricos: não vai para o modelo, o log nem o relatório.'
    # 28b-Analise-Decisoes.ps1 (21)
    'New-AchadoAnalise'                  = 'pura: um achado da opção 17 — o de New-AchadoEquipamento (área, nível, texto, próximo passo) com a EVIDÊNCIA (o que foi lido).'
    'Get-ContagemPorChaveAnalise'        = 'pura: contagem por chave (texto vazio fica de fora), da maior para a menor e, no empate, pela chave — [{Nome, Quantidade}].'
    'Test-ParteLidaAnalise'              = 'pura: a parte de um bloco ({Lido, Erro, ...}) foi lida?'
    'Test-FonteLidaAnalise'              = 'pura: a fonte INTEIRA da opção 17 foi lida? Há leitura bruta e o estado (quando informado) é Consultada.'
    'New-AchadoFonteNaoLidaAnalise'      = 'pura: o [SEM DADO] da fonte INTEIRA não lida — o motivo do estado dela ou, sem estado, "Falhou: sem resposta".'
    'New-AchadoNaoLidoAnalise'           = 'pura: o achado [SEM DADO] de uma fonte ou parte não lida — "<Nome>: não verificado — <motivo>". Com o estado da fonte (ConvertTo-EstadoFonteEquipamento) que não é Consultada, o motivo é o dele; senão, o erro da parte.'
    'Get-DicaParadaAnalise'              = 'pura: nome e o que fazer para um código de parada ("0x0000009F"); código fora da tabela = nome $null e a dica geral.'
    'Get-TextoContagemAnalise'           = 'pura: "a (3), b (1)" — contagem por chave, da maior para a menor (empate pela chave), até -Maximo itens e "+N".'
    'Get-MaisRecenteAnalise'             = 'pura: a data ISO (UTC) mais recente de uma lista de itens com DataUtc — formatada para leitura (Format-DataEquipamento) ou ''''.'
    'ConvertTo-EstabilidadeAnalise'      = 'pura: desligamentos inesperados (41 Kernel-Power e 6008: conta-se o MAIOR dos dois — um desligamento costuma gerar os dois), reinícios pedidos (1074, por processo), telas azuis (1001 do WER; sem ele, o 41 com código de parada), erros de hardware (WHEA: erro = falha, corrigido = aviso), disco e sistema de arquivos (disk, Ntfs e controladores) e a limitação do processador pelo firmware.'
    'Add-DesligamentosAnalise'           = 'pura: desligamentos inesperados (41 Kernel-Power e 6008: conta-se o MAIOR dos dois), reinícios pedidos (1074, por processo) e telas azuis (1001 do WER; sem ele, o 41 com código de parada). Acrescenta os achados em -Achados e preenche Inesperados, ComTelaAzul, ReiniciosPedidos e TelasAzuis do -Modelo (o dicionário de ConvertTo-EstabilidadeAnalise). Não devolve nada.'
    'Add-HardwareAnalise'                = 'pura: erros de hardware (WHEA: erro = falha, corrigido = aviso), disco e sistema de arquivos (disk, Ntfs e controladores; bloco defeituoso, controlador ou 5+ eventos = falha) e a limitação do processador pelo firmware. Acrescenta os achados em -Achados e preenche WheaErros, WheaCorrigidos, EventosDisco e Limitacoes do -Modelo. Não devolve nada.'
    'ConvertTo-AplicativosAnalise'       = 'pura: aplicativos que pararam (1000, Application Error) ou deixaram de responder (1002, Application Hang) nos últimos 7 dias, por NOME do executável. O mesmo aplicativo 3+ vezes = aviso (até 3 linhas; o resto em uma linha de informação). Fonte de eventos não lida: sem linha aqui (a de estabilidade já diz "não verificado").'
    'ConvertTo-InicializacaoAnalise'     = 'pura: tempo de inicialização (evento 100 do Diagnostics-Performance; mediana das até 10 últimas medições) e o que atrasou (101 aplicativo, 102 driver, 103 serviço, 106 otimização, 109 dispositivo; o maior atraso de cada um, até 3). Mediana >= 120 s = aviso. Sem medição: informação (o Windows só mede reinício completo).'
    'ConvertTo-DesempenhoAnalise'        = 'pura: amostra de 5 s — processador (média; a 1ª amostra fica de fora com 3 ou mais, pois o contador formatado começa em zero), memória em uso, disco ocupado e fila, e os 5 processos de maior uso (só o nome). Limites em $Script:LimitesAnalise; cada medida sem leitura = [SEM DADO] dela.'
    'ConvertFrom-EstadoProdutoSeguranca' = 'pura: productState da Central de Segurança (SecurityCenter2) -> {Ativo, Atualizado}. Byte do meio = motor (bit 0x10 = ligado); byte baixo = assinaturas (0x00 = atualizadas, 0x10 = desatualizadas). Vale para antivírus e firewall de terceiros. Valor ausente = $null nos dois.'
    'ConvertTo-ProtecaoAnalise'          = 'pura: antivírus registrados na Central de Segurança (nenhum ativo = falha; desatualizado ou dois ativos = aviso; sem Central, como no Windows Server = informação), Microsoft Defender (Add-DefenderAnalise), perfis do firewall do Windows (desligado sem outro firewall ativo = aviso; todos desligados = falha) e UAC (EnableLUA=0 = falha; elevação sem aviso = aviso)'
    'Add-DefenderAnalise'                = 'pura: o Microsoft Defender — sem resposta (informação quando há outro antivírus ativo, -OutroAtivo; senão [SEM DADO]), modo passivo (informação), tempo real desligado (falha) e assinaturas com 3+ dias (aviso) ou 7+ (falha). Defender indisponível não gera linha. Acrescenta os achados em -Achados; não devolve nada.'
    'ConvertTo-EnergiaAnalise'           = 'pura: plano de energia (Economia de energia fora da bateria = aviso de lentidão), bateria descarregando com menos de 20% (aviso antes de manutenção longa) e o tipo do disco do sistema (HDD = aviso de lentidão; SSD = ok; não informado = informação, comum em máquina virtual).'
    'ConvertTo-PerifericosAnalise'       = 'pura: serviços de áudio (Audiosrv e AudioEndpointBuilder parados ou desativados = falha), dispositivos de som e câmera com erro no Gerenciador de Dispositivos (desativado = aviso; outros códigos = falha; desconectado, código 45, fica de fora) e câmera e microfone (bloqueio e uso) por Add-PrivacidadeAnalise'
    'Add-PrivacidadeAnalise'             = 'pura: bloqueio de câmera e microfone por política (LetAppsAccess*=2), pelo computador ou pelo usuário (aviso) e quem está usando câmera ou microfone agora (informação: outro aplicativo segurando a câmera é causa comum). Acrescenta os achados em -Achados e devolve {Camera, Microfone} em uso — $null (e nenhuma linha) quando a privacidade não foi lida.'
    # 28c-Analise-Tela-Relatorio.ps1 (10)
    'Start-AnaliseProblemas'            = 'efeito (somente leitura; estado e log): opção 17 — roda as leituras com prazo (Invoke-LeiturasAnalise: eventos, desempenho, proteção, energia e periféricos), monta o modelo (Get-ModeloAnalise) e o guarda em $Script:Estado.Analise. A privacidade de câmera e microfone é lida na conta da SESSÃO (Get-SidContaSessao; o SID não é guardado).'
    'Get-TextoAreaAnalise'              = 'pura: nome de uma área da opção 17 para a tela, o log e o relatório.'
    'Get-TextoLogAchadoAnalise'         = 'pura: texto de um achado para o LOG — o da tela, exceto o de dispositivo com erro, que vira genérico ("dispositivo de som ou câmera com erro (código N)"): o nome do dispositivo pode ter o nome da pessoa (fone Bluetooth). A tela e o relatório local mostram o nome; a telemetria o mascara.'
    'Get-AreasAnalise'                  = 'pura: as áreas do modelo da opção 17, na ordem da tela e do relatório — [{Area, Achados}].'
    'Add-LinhasAnalise'                 = 'pura: bloco da opção 17 — "--- ANÁLISE DE PROBLEMAS ---" com o resumo à direita, a linha da saúde (Get-IndiceSaude, quando há índice) e, por área, o resumo da área à direita e os achados com o marcador do nível, a EVIDÊNCIA (o que foi lido, em cinza) e o próximo passo ("-> ...", em TEXTO: nada é aberto nem corrigido).'
    'Show-AnaliseProblemas'             = 'efeito (console): mostra o bloco da opção 17 (Add-LinhasAnalise) com o modelo que Start-AnaliseProblemas acabou de coletar e a saúde da sessão (Get-ModeloSaudeAtual); o modelo só é LIDO do estado; -Silencioso: nada'
    'ConvertTo-AnaliseRelatorio'        = 'pura: a seção Analise do snapshot (esquema 7) e do JSON, a partir do modelo — contagens, medidas e achados (com a evidência). De aplicativo e processo, só o nome do executável. O nome do dispositivo com erro vai no campo Perifericos.ComErro[].Dispositivo, que a telemetria mascara (um fone Bluetooth pode levar o nome da pessoa); por ser campo de identidade, o mesmo nome também sai mascarado do texto dos achados.'
    'ConvertTo-MedidasRelatorioAnalise' = 'pura: as partes Aplicativos, Inicializacao e Desempenho da seção Analise do snapshot — {Aplicativos, Inicializacao, Desempenho}, com os mesmos campos e os mesmos valores padrão (área sem modelo: não lida, listas vazias, 0 medições).'
    'ConvertTo-SecaoHtmlAnalise'        = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): seção HTML "Análise de problemas" a partir da seção do snapshot (ConvertTo-AnaliseRelatorio): o resumo e um CARTÃO por área (o resumo da área no selo, cada achado com o nível, a evidência e o próximo passo). TUDO escapado (ConvertTo-TextoHtml); "não verificado" nunca vira "sem problemas". Fica fora da lista de pureza, como as outras seções HTML. Sem seção: texto vazio.'
    'Get-ModeloAnalise'                 = 'pura: o modelo da opção 17 (tela e relatório) a partir das leituras de Invoke-LeiturasAnalise e de "agora" (-AgoraUtc). Cada fonte tem o seu estado (Consultada, TempoEsgotado, SemPrivilegio, Falhou); a que não foi lida aparece como "não verificado", nunca como "sem problemas". Resumo como o da opção 7 (Get-ResumoEquipamento).'
    # 29-Programas-Inicializacao.ps1 (18)
    'Read-ProgramasInstalados'       = 'efeito (somente leitura): programas instalados pelo Uninstall do Registro — máquina 64 e 32 bits (em Windows de 32 bits, uma vista só) e cada usuário com a hive CARREGADA (a que não está carregada não é aberta); fora: chave sem nome, componente do sistema e atualização. Devolve {Lido, Erros, Itens, UsuariosLidos}; cada item {Nome, Versao, Editor, InstaladoEm, TamanhoKB, Escopo}, sem SID nem nome de usuário'
    'Read-ItensInicializacao'        = 'efeito (somente leitura): itens de inicialização — Run e RunOnce da máquina (64 e 32 bits) e do usuário da SESSÃO (-SidUsuario; sem SID ou hive não carregada, a conta que executa: UsuarioDaSessao $false) e as pastas Inicializar (todos e o usuário), com o estado do StartupApproved (1º byte par = ativado, ímpar = desativado; sem registro = ativado); do comando, só o NOME do programa (Get-ProgramaDoComando; atalho .lnk: o alvo, lido sem salvar)'
    'Get-AprovacaoInicializacao'     = 'efeito (somente leitura): o StartupApproved de -Sub (Run, Run32 ou StartupFolder) na raiz do Registro -Raiz — tabela nome => $true (ativado: 1º byte par) ou $false (desativado: ímpar). Erro de leitura vai para -Erros e a tabela fica como está (sem registro = ativado).'
    'Add-ItensRunInicializacao'      = 'efeito (somente leitura): os valores da chave -Sub (Run ou RunOnce) na raiz do Registro -Raiz viram itens em -Itens ({Nome, Programa, Origem, Escopo, Estado}: RunOnce = "Uma vez"; desativado no StartupApproved -Aprov = "Desativado"; senão "Ativado"). Chave ausente: nada. Erro vai para -Erros.'
    'Add-ItensPastaInicializacao'    = 'efeito (somente leitura): os arquivos da pasta Inicializar -Pasta (menos o desktop.ini) viram itens em -Itens; do atalho .lnk fica o NOME do programa do alvo, lido sem salvar pelo WScript.Shell guardado em -Com (criado uma vez só; atalho ilegível fica com o nome do arquivo). Pasta vazia ou ausente: nada. Erro vai para -Erros.'
    'Get-ProgramaDoComando'          = 'pura: o NOME do programa de uma linha de comando de inicialização — ''"C:\...\App.exe" /min'' => ''App.exe''; caminho sem aspas com espaço vai até a 1ª extensão de programa; rundll32, wscript, cscript, mshta, cmd, powershell e pwsh levam o alvo entre parênteses (''rundll32.exe (x.dll)''). Nunca devolve o caminho.'
    'ConvertTo-DataInstalacao'       = 'pura: InstallDate do Registro ("20261201") em "2026-12-01"; outro formato ou data impossível = $null.'
    'Get-ClassificacaoInicializacao' = 'pura: "manter", "pode desativar" ou "avaliar" para um item de inicialização, com o motivo ($Script:RegrasInicializacao; sem regra = avaliar).'
    'Get-ModeloProgramas'            = 'pura: o modelo da opção 18 a partir das leituras e de "agora" (-AgoraUtc) — programas (total, por escopo, os mais recentes pela data de instalação) e itens de inicialização classificados, na ordem: ativos antes dos desativados; "pode desativar", "avaliar" e "manter"; nome. Achados no padrão do painel; leitura que falhou = [SEM DADO], nunca "nada instalado".'
    'ConvertTo-CampoCsv'             = 'pura: um campo de CSV — sempre entre aspas (aspas internas dobradas), quebras de linha e tabulações viram espaço e o texto que começa com = + - @ ganha um apóstrofo na frente (o Excel não o executa como fórmula).'
    'ConvertTo-LinhasCsv'            = 'pura: linhas de CSV com ";" (o Excel em português abre direto) — o cabeçalho e uma linha por item. -Colunas: pares @(Título, Propriedade). Números com vírgula decimal ficam a cargo de quem monta o item.'
    'Get-LinhasCsvProgramas'         = 'pura: as linhas dos dois CSV da opção 18 — {Programas, Inicializacao} — a partir do modelo (Get-ModeloProgramas).'
    'Save-CsvAnalista'               = 'efeito: grava um CSV da ferramenta na pasta de logs — UTF-8 COM BOM (o Excel reconhece os acentos), em ".tmp" e depois movido sobre o nome final (sobra ".tmp" de uma falha: a retenção do log remove). Destino que existe e é pasta ou link é recusado, como no relatório HTML (o Move-Item moveria o .tmp para dentro da pasta ou seguiria o link). Devolve {Gravado, Arquivo, Erro}.'
    'Start-ProgramasInicializacao'   = 'efeito (somente leitura; estado; log e os CSV): opção 18 — lê os programas e os itens de inicialização (da conta da sessão: Get-SidContaSessao), monta o modelo (Get-ModeloProgramas), grava os dois CSV na pasta de logs (Manutencao_Windows_<RunId>_Programas.csv e _Inicializacao.csv; sem pasta de logs, nenhum) e guarda o modelo em $Script:Estado.Programas. O log recebe só INFO (o resumo e o nome dos arquivos). Não registra módulo.'
    'Add-LinhasProgramas'            = 'pura: bloco da opção 18 — resumo e achados; os itens de inicialização com a classificação no marcador ([PODE DESATIVAR], [AVALIAR], [MANTER]; desativado em cinza), a origem, o estado e o motivo; os programas instalados mais recentes; e o nome dos CSV (a lista completa). Nada é desativado nem desinstalado: o caminho para desativar vai em TEXTO. Sem modelo: "[--] não executada nesta sessão".'
    'Show-ProgramasInicializacao'    = 'efeito (console): o bloco da opção 18 (Add-LinhasProgramas) com o modelo que Start-ProgramasInicializacao guardou no estado'
    'ConvertTo-ProgramasRelatorio'   = 'pura: a seção Programas do snapshot (esquema 7) e do JSON — contagens, os mais recentes, os itens de inicialização classificados e o NOME dos CSV (a lista completa de programas fica só no CSV). Sem modelo: $null.'
    'ConvertTo-SecaoHtmlProgramas'   = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): seção HTML "Programas e inicialização" a partir da seção do snapshot (ConvertTo-ProgramasRelatorio): o resumo, os itens de inicialização com a classificação, os instalados recentemente e o nome dos CSV. TUDO escapado (ConvertTo-TextoHtml). Fora da lista de pureza, como as outras seções HTML. Sem seção: texto vazio.'
    # 29b-Atendimento.ps1 (13)
    'ConvertTo-TextoAtendimento'     = 'pura: texto digitado para o atendimento — caracteres de controle viram espaço, espaços repetidos viram um, sem espaço nas pontas e no máximo -Maximo caracteres.'
    'New-Atendimento'                = 'pura: os dados do atendimento a partir do que foi digitado (ConvertTo-TextoAtendimento com os limites de $Script:LimitesAtendimento) e de "agora" (-AgoraUtc). Tudo vazio = $null (nada registrado).'
    'Read-DadosAtendimento'          = 'efeito (console e leitura do operador; estado e log): pergunta chamado, técnico e observação mostrando o valor atual — ENTER mantém, "-" apaga; fim da entrada (EOF) cancela sem mudar nada; guarda o resultado em $Script:Estado.Atendimento (New-Atendimento) e registra no log SÓ quais campos foram preenchidos (os valores ficam no relatório local); devolve o atendimento'
    'Test-AtendimentoRegistrado'     = 'leitura do estado: há dados de atendimento nesta sessão? Com eles, o JSON e o HTML da sessão são publicados mesmo sem pedido (o histórico da opção 19 lê esses relatórios)'
    'ConvertTo-DataHistorico'        = 'pura: data e hora de um texto ISO ("2026-12-08T14:20:31-03:00") ou do carimbo do log ("2026-12-08_142031") em "2026-12-08 14:20"; outro formato = ''''.'
    'ConvertFrom-RelatorioHistorico' = 'pura: uma sessão do histórico a partir de um relatório JSON publicado (já convertido em objeto) — quando, versão, resultado, código de saída, tarefas, o atendimento e o índice de saúde (8.0.0+). Relatório sem RunId = $null (não é da ferramenta).'
    'ConvertFrom-LogHistorico'       = 'pura: uma sessão do histórico a partir do NOME de um log (Manutencao_Windows_<carimbo>_<RunId>.log) e das últimas linhas dele: o resultado e o código de saída do relatório final ("Resultado ....: ", "Código de saída ....: "). Log sem relatório final = sessão interrompida ou ainda aberta. Nome fora do padrão = $null.'
    'Get-ModeloHistorico'            = 'pura: o histórico da máquina — as sessões (relatório e log da MESMA sessão contam uma vez: vale o relatório), da mais recente para a mais antiga, até -Maximo. Devolve {Lido, Pasta, Total, Itens, Erros}.'
    'Read-HistoricoMaquina'          = 'efeito (somente leitura): lê o histórico desta máquina na pasta de logs (-Pasta; não recursivo) — os relatórios Manutencao_Windows_<RunId>.json mais recentes (até $Script:LimitesAtendimento.ArquivosLidos, cada um até JsonMaxBytes; de OUTRO computador ficam de fora) e, das sessões sem relatório, as últimas linhas do log. A sessão atual (-RunIdAtual) fica de fora. Devolve o modelo de Get-ModeloHistorico.'
    'Add-LinhasAtendimento'          = 'pura: a tela da opção 19 — os dados do atendimento desta sessão (ou como registrá-los), as opções do submenu e o histórico desta máquina (data, resultado, código de saída, versão, chamado e técnico de cada sessão anterior). Leitura que falhou = "não verificado", nunca "sem histórico". O histórico fica em Add-LinhasHistoricoAtendimento.'
    'Add-LinhasHistoricoAtendimento' = 'pura: a seção "Histórico desta máquina" da opção 19 — cada sessão anterior com a data, o resultado (código 0 com "avisos", "parcial" ou "pendente" não fica verde), o código de saída, a versão, o chamado, o técnico, a saúde e as tarefas; "não verificado" quando a leitura falhou e a pasta lida no fim.'
    'Show-MenuAtendimento'           = 'efeito (console, leitura do operador e do disco): submenu da opção 19 — mostra o atendimento e o histórico (lido ao entrar e no item 2) e despacha: 1 registra ou altera os dados (Read-DadosAtendimento), 2 lê o histórico de novo, 0 ou ENTER volta; fim da entrada (EOF) volta, como nos outros submenus'
    'ConvertTo-AtendimentoRelatorio' = 'pura: a seção Atendimento do snapshot (esquema 7) e do JSON — chamado, técnico, observação e quando foram registrados. Sem atendimento: $null.'
    # 30-Saude-Guia.ps1 (6)
    'Get-IndiceSaude'      = 'pura: o índice de saúde da sessão a partir do modelo da opção 7 (-Equipamento) e do da opção 17 (-Analise): soma as contagens por nível dos dois resumos e aplica $Script:PesosSaude. A COBERTURA conta as fontes com prazo lidas (Consultada) das duas opções (5 + 5); a opção que não rodou conta como fontes não lidas. Sem nenhum modelo: Indice $null ("não avaliado"). Com cobertura parcial, "Bom" vira "Bom no que foi lido".'
    'Get-ModeloSaudeAtual' = 'leitura do estado: o índice de saúde com os modelos que as opções 7 e 17 guardaram nesta sessão (nada é consultado)'
    'Get-SaudeSnapshot'    = 'leitura do estado (extraída de New-SnapshotExecucao): a seção Saude do snapshot — o índice da sessão (Get-ModeloSaudeAtual) quando há índice ou quando alguma das opções 7 e 17 rodou; $null sem elas e quando o índice não pode ser calculado (o snapshot nunca falha por causa dele)'
    'Get-RotuloRiscoGuia'  = 'pura: marcador e nível (cor) do risco de uma opção do guia.'
    'Add-LinhasGuia'       = 'pura: a tela do guia (tecla "?" no menu Técnico) — por grupo do menu, cada opção com o número, o nome e o marcador do risco e, abaixo, o que faz, o que NÃO faz, o tempo típico e se exige administrador. -Numero mostra só aquela opção ("?17"); número fora do guia: a mensagem e o guia inteiro.'
    'Show-GuiaOpcoes'      = 'efeito (console): o guia das opções (Add-LinhasGuia) com o cabeçalho das telas secundárias; -Numero: só uma opção'
    # 27d-Equipamento-WindowsUpdate.ps1 (3)
    'Get-OrigemPoliticaWU'        = 'pura: de onde vêm as atualizações, pela política lida do Registro — WSUS (WUServer com UseWUServer=1), MDM (configurações do Intune), NaoVerificada (política não lida; nunca "padrão"), Agendamento (B5: a política SÓ agenda — AUOptions, NoAutoRebootWithLoggedOnUsers, ScheduledInstallDay e ScheduledInstallTime — e as atualizações continuam vindo da Microsoft), PoliticaGrupo (outra chave de política) ou Padrao; TextoAgenda = o achado Info do agendamento, com o modo do AUOptions em português'
    'Test-RegistroStoreWU'        = 'pura: $true quando o registro do histórico do Windows Update é de um APLICATIVO da Microsoft Store — pelo serviço da Store (ServicoId 855e8a7c-ecb4-4ca3-b045-1dfa50104289), pelo cliente que pediu (contém "Store") ou pelo título no formato do pacote ("9WZDNCRFJ3PT-Microsoft.App"). ConvertTo-WindowsUpdateEquipamento deixa esses registros fora da última instalação e das falhas e os conta à parte (AppsStore).'
    'Get-TextoFonteWindowsUpdate' = 'pura: o texto da origem das atualizações (campo Fonte de ConvertTo-WindowsUpdateEquipamento) para a tela e para o relatório — antes repetido em dois switch. ''Agendamento'' (B5): a política só agenda; as atualizações continuam vindo da Microsoft.'
    # 25c-Rede-Interpretacao.ps1 (10)
    'ConvertTo-LeiturasSondasRede' = 'pura: plano + resultados -> a leitura de cada sonda do plano, NA ORDEM do plano (ConvertTo-LeituraSondaRede). Cada resultado vale para UMA sonda: a 1ª do mesmo Tipo e Alvo que ainda não tem resultado; resultado sem Sonda é ignorado; sonda sem resultado fica Esgotado. Sem plano: nenhuma.'
    'ConvertTo-LeituraSondaRede'   = 'pura: uma sonda do plano + o seu resultado ($null = sem resultado) -> {Tipo, Rotulo, Alvo, Estado, Nivel, Texto, Enderecos, DuracaoMs, ErroTipo}. Os endereços que vieram da rede entram sem caracteres de controle (trocados por "?"). Nível: Ok = Conforme; gateway sem resposta = Info (só informativo); Diferente = Atencao; Falhou = Falha; o resto = SemDado.'
    'Get-EstadoSondaRede'          = 'pura: o estado de uma sonda — Ok; Diferente (o DNS do NCSI sem o endereço esperado, em IPv4 ou IPv6, ou o HTTP do NCSI com outro conteúdo; maiúsculas contam); Falhou (comprovada: NaoResolvido, Recusado, Outro); Esgotado (Timeout, outro erro ou sem resultado). -Enderecos: os do resultado, já sem caracteres de controle.'
    'Get-TextoSondaRede'           = 'pura: o texto de uma sonda pelo estado — o tempo de resposta, o endereço esperado, o proxy, o conteúdo diferente ou o motivo da falha (o que veio da rede entra sem caracteres de controle); tempo esgotado ("prazo de N s") separado de "sem resultado". Gateway sem resposta é só informativo.'
    'Get-SituacaoConectividade'    = 'pura: inventário + plano + leituras das sondas -> o que decide o código: {OkInv, Situacao, Principal, TemPlano, Externos, Leituras, Dns, Http, Gateway, Tcp, EstadoDns, EstadoHttp (Ausente = sem a sonda), TcpOk, TcpFalhou, TcpEsgotado, TcpTimeout, ViaProxy, Internet}. TcpTimeout: tentado, sem resposta no prazo (o resto do TcpEsgotado é sem resultado). Internet: o HTTP ou algum TCP respondeu.'
    'Get-CodigoConectividade'      = 'pura: a situação (Get-SituacaoConectividade) -> o código REDE_*; vale a 1ª regra, NA ORDEM da ajuda de Get-InterpretacaoConectividade. Sem inventário ou sem plano: REDE_INCONCLUSIVO (nunca OK).'
    'Get-TextoConectividade'       = 'pura: código + situação -> {Nivel, Titulo, Texto, ProximoPasso} para a tela e o log local (podem citar endereços, o proxy e o começo da página interceptada). REDE_SERVICO_FALHOU e REDE_INCONCLUSIVO montam o texto em Get-TextoServicoFalhouRede e Get-TextoInconclusivoRede.'
    'Get-TextoServicoFalhouRede'   = 'pura: o texto de REDE_SERVICO_FALHOU — o HTTP que falhou, os alvos que não conectaram, os sem resposta no prazo e os sem resultado, cada grupo em separado.'
    'Get-TextoInconclusivoRede'    = 'pura: texto e próximo passo de REDE_INCONCLUSIVO -> {Texto, ProximoPasso}: sem inventário, sem plano ou as sondas que decidem sem resposta no prazo (tentadas) e sem resultado (runspace que falhou, não executada, não refeita), em separado — nenhum dos dois prova falha nem sucesso.'
    'Get-EvidenciasConectividade'  = 'pura: as evidências GENÉRICAS do diagnóstico — tipos, contagens, o estado de cada sonda e os alvos do config.json; sem MAC, SSID, nome de placa nem IP. Interfaces com leitura incompleta contam; testes externos desligados e alvos inválidos ignorados aparecem.'
    # 14h-Tela-Painel-Seguranca.ps1 (9)
    'New-ItemPainel'                = 'pura: um item do painel {Chave, Rotulo, Nivel, Marcador, Texto, Complementar}; o marcador vem de $Script:PainelMarcadores pelo nível.'
    'Get-ColetaPainel'              = 'pura: a coleta guardada da opção 7 + a última tentativa -> {Tem, Propriedades, ColetaSeg, ColetaUtc, Idade, Completo, Estado}. Estado, na ordem: FalhaSemDados (tentativa sem conclusão e sem coleta), NaoConsultado, FalhaAtualizacao (tentativa sem conclusão posterior à coleta), Antiga (idade desconhecida, negativa ou acima do limite), Incompleta ou Recente.'
    'Get-StatusPainel'              = 'pura: o estado da coleta -> a linha de status do título {Status, StatusMedio, StatusNivel, StatusCurto}. Consulta RECENTE: só a hora, a idade e a validade ("válida até HH:mm"); a data fica nos estados em que o dado pode ser de outro dia (ANTIGA, falha de atualização).'
    'Get-ItemPainelTpm'             = 'pura: o item TPM — OK só para ''Conforme'' com Conforme e Presente; o rótulo leva a versão ("TPM 2.0") quando conhecida; consulta que não se completou = SemDado (com " (sessão sem elevação)" em -SemElevacao); sem coleta = -SemDados/-SemDadosTexto.'
    'Get-ItemPainelSecureBoot'      = 'pura: o item Secure Boot — OK só para ''Ativo'' com consulta realizada e Ativo; desativado e firmware sem UEFI = Atencao; acesso negado e consulta que falhou = SemDado.'
    'Get-ItemPainelCertificados'    = 'pura: o item Certificados UEFI (migração para a CA 2023) — OK só para ''Atualizado'' com Conforme; pendências = Pendente; falha comprovada (firmware recusou, UEFICA2023Error) = Falha; firmware sem UEFI (-SemUefi) = "Não se aplica"; gerenciado por política aparece no texto.'
    'Get-ItemPainelSolicitacaoUEFI' = 'pura: o item Certificados UEFI quando a opção 12 pediu a atualização DEPOIS da coleta — registrada (aguarda reinício ou não confirmada) = Pendente; interrompida = SemDado; confirmar pela opção 7.'
    'Get-ItensComplementaresPainel' = 'pura: os itens complementares — o disco do sistema (menos de 10% livre = Atencao; sem coleta, entra como os demais itens sem dado: "Disco do sistema") e a data e hora (Get-ItemPainelRelogio).'
    'Get-ItemPainelRelogio'         = 'pura: o item "Data e hora" — não sincronizado nesta execução, só simulado, sincronizado (com a hora e a fonte), não sincronizado (requer administrador) ou não confirmado. Não vem da coleta da opção 7: tem horário próprio e não envelhece.'
    # 20d-Relatorio-Html.ps1 (12)
    'ConvertTo-SecaoHtmlCabecalho'  = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): o <header> do relatório — computador, início, execução, modo (SIMULAÇÃO ou etapa simulada), duração, contas da sessão e de execução, o selo do resultado (Get-RotuloStatusRelatorio), o código de saída e o reinício pendente. Todo dado escapado (ConvertTo-TextoHtml).'
    'ConvertTo-SecaoHtmlContexto'   = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): os fatos da execução (contexto, início -> término, versão e esquema, sistema, autoridade da sessão, domínio da máquina); campo vazio vira "não informado".'
    'ConvertTo-SecaoHtmlPendencias' = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): "Pendências e próximos passos" (Get-PendenciasRelatorio, com as publicações anteriores a este HTML), antes do detalhe.'
    'ConvertTo-SecaoHtmlEfeitos'    = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): "Efeitos desta execução" — só quando o snapshot tem Metricas.Efeitos e planos; "Efeito não confirmado" acima de 0 em destaque.'
    'ConvertTo-SecaoHtmlResultados' = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): a tabela "Resultados realizados e simulados" e a nota do tamanho (valores simulados nunca entram nos realizados).'
    'ConvertTo-SecaoHtmlHistorico'  = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): "Histórico das etapas" — uma linha por operação (Get-PlanosUnicosRelatorio) ou o aviso de que nenhuma etapa foi registrada.'
    'ConvertTo-SecaoHtmlModulos'    = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): "Resultado por módulo" — status com classe (ok, bad, warn), efeito (Get-TextoEfeitoModulo, fonte única com o console), duração, observação e o link para o próximo passo nas pendências.'
    'ConvertTo-SecaoHtmlPoliticas'  = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): "Políticas de perfis" e "Detalhes por alvo" — filtros, busca e contador; os alvos de uma sessão da seleção sem backup aparecem só na seção da seleção; cada alvo em ConvertTo-LinhaHtmlAlvo.'
    'ConvertTo-LinhaHtmlAlvo'       = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): a linha <tr> de um alvo ({Plano, Item}) com data-grupo, data-natureza e data-atencao da projeção (a do snapshot ou Get-ProjecaoAlvoExclusao), detalhes, etapas e motivos, todo dado escapado.'
    'ConvertTo-SecaoHtmlBackups'    = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): "Backups verificados" (só quando houver), com "restauração NÃO testada nesta execução" nos limites.'
    'ConvertTo-SecaoHtmlErros'      = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): "Erros e avisos" — a contagem e a lista aberta (a lista completa fica no log).'
    'ConvertTo-SecaoHtmlArtefatos'  = 'pura, fora de $Script:FuncoesPurasTela (a lista da TELA): "Artefatos" — o log, as publicações anteriores a este HTML (conferida, NÃO VERIFICADO ou FALHOU), a origem no snapshot fechado — e o rodapé de privacidade e código.'
}
$Script:AtribuicoesPorVersao[$Script:ReleaseAnalista800] = [ordered]@{
    '$Script:Versao'                     = 'versão 8.0.0 (8.0.0-analista-suporte, derivada da 7.3.7-diagnosticos-leitura, que deriva da 7.3.6-rede-impressao, da 7.3.5-cabecalho-proposta, da 7.3.4-sem-travas, da 7.3.3-tela-imagem, da 7.3.2-ajustes-visuais, da 7.3.1-tela-referencia e da 7.3.0-refatoracao-7.12.0)'
    '$Script:Estado'                     = 'campos novos Analise (opção 17), Programas (opção 18) e Atendimento (opção 19), $null até a opção rodar; os demais iguais'
    '$Script:EsquemaSnapshot'            = 'esquema 7 (SÓ ACRÉSCIMOS): Saude, Analise, Programas e Atendimento'
    '$Script:FuncoesPurasTela'           = 'as 76 funções puras novas (14, 14e, 14h, 25, 25c, 27b, 27d, 28b, 28c, 29, 29b e 30) entram na verificação de pureza (165 -> 241); nenhuma saiu'
    '$Script:CamposIdentidadeTelemetria' = 'campos novos mascarados na telemetria: Tecnico, Chamado e Observacao (opção 19) e Dispositivo (o nome do dispositivo de som ou câmera com erro, na opção 17, que pode levar o nome da pessoa)'
    '$Script:CircunferenciaAnelSaude'    = 'nova (20c): a circunferência do anel do índice de saúde no SVG do relatório (raio 50: 2πr ≈ 314,16)'
    '$Script:FontesAnalise'              = 'nova (28): as fontes com prazo da opção 17 — Eventos 25 s, Desempenho 15 s, Protecao 15 s, Energia 15 s e Perifericos 15 s, na ordem'
    '$Script:LimitesAnalise'             = 'nova (28b): os limites das decisões da opção 17 — desligamentos, eventos de disco, limitação do processador, travamentos, tempo de inicialização, processador, memória, disco ocupado, assinaturas do Defender e bateria'
    '$Script:CodigosParada'              = 'nova (28b): os códigos de parada (tela azul) mais comuns, com o nome e a família da causa provável'
    '$Script:LimitesProgramas'           = 'nova (29): itens ativos na inicialização a partir dos quais a tela avisa (15) e quantos programas recentes a tela e o relatório mostram (15; o CSV tem todos)'
    '$Script:RegrasInicializacao'        = 'nova (29): as regras "manter / pode desativar / avaliar" dos itens de inicialização, por nome conhecido; sem regra = avaliar (nunca "pode desativar" por palpite)'
    '$Script:LimitesAtendimento'         = 'nova (29b): tamanho máximo do chamado (40), do técnico (60) e da observação (300); sessões do histórico na tela (10); arquivos lidos de cada tipo (30) e o teto do relatório JSON lido (20 MB)'
    '$Script:PesosSaude'                 = 'nova (30): pesos do índice de saúde (falha 15, aviso 5, pendente 2), o teto com falha (84) e as faixas (85–100 Bom, 60–84 Atenção, 0–59 Crítico)'
    '$Script:GuiaOpcoes'                 = 'nova (30): o guia das opções (tecla "?"): por opção, o grupo, o nome, o risco, o tempo, o que faz, o que NÃO faz e se exige administrador'
}
$Script:EstruturaPorVersao[$Script:ReleaseAnalista800] = [ordered]@{
    ArquivosNovos = [ordered]@{
        '20c-Relatorio-Painel.ps1'             = [ordered]@{ Depois = '27c-Equipamento-Tela-Relatorio.ps1'; Motivo = 'painel do relatório HTML: anel do índice de saúde, cobertura, cartões dos diagnósticos e do atendimento, atalhos e as seções dos diagnósticos' }
        '28-Analise-Leituras.ps1'              = [ordered]@{ Depois = '20c-Relatorio-Painel.ps1'; Motivo = 'opção 17 (Análise de problemas): blocos de leitura com prazo, SOMENTE LEITURA' }
        '28b-Analise-Decisoes.ps1'             = [ordered]@{ Depois = '28-Analise-Leituras.ps1'; Motivo = 'opção 17: decisões puras, uma por área, com a evidência' }
        '28c-Analise-Tela-Relatorio.ps1'       = [ordered]@{ Depois = '28b-Analise-Decisoes.ps1'; Motivo = 'opção 17: coleta (efeito, só leitura), bloco da tela, as seções do snapshot, do JSON e do HTML e o modelo' }
        '29-Programas-Inicializacao.ps1'       = [ordered]@{ Depois = '28c-Analise-Tela-Relatorio.ps1'; Motivo = 'opção 18 (Programas e inicialização): leituras do Registro e das pastas Inicializar, classificação, CSV, tela e relatório' }
        '29b-Atendimento.ps1'                  = [ordered]@{ Depois = '29-Programas-Inicializacao.ps1'; Motivo = 'opção 19 (Atendimento): dados do atendimento da sessão e o histórico da máquina lido dos relatórios e logs que já existem' }
        '30-Saude-Guia.ps1'                    = [ordered]@{ Depois = '29b-Atendimento.ps1'; Motivo = 'índice de saúde (0–100, com a cobertura) e o guia das opções (tecla "?")' }
        '03b-Execucao-Status.ps1'              = [ordered]@{ Depois = '30-Saude-Guia.ps1'; Motivo = 'divisão por tamanho da 03 (partes com até 600 linhas): status dos módulos, comandos nativos, operações longas e bloqueio; funções movidas' }
        '03c-Tema-Cores.ps1'                   = [ordered]@{ Depois = '03b-Execucao-Status.ps1'; Motivo = 'divisão da 03: cores e tema do console; funções movidas com o texto igual' }
        '08b-Navegadores-Execucao.ps1'         = [ordered]@{ Depois = '03c-Tema-Cores.ps1'; Motivo = 'divisão da 08: navegadores instalados, processos em uso e a limpeza dos caches e dados; funções movidas' }
        '09b-Perfis-Regras.ps1'                = [ordered]@{ Depois = '08b-Navegadores-Execucao.ps1'; Motivo = 'divisão da 09: tipo de identidade, último uso, proteções e autorização por regra; funções movidas' }
        '10i-Politica-AD9Meses-Evidencias.ps1' = [ordered]@{ Depois = '09b-Perfis-Regras.ps1'; Motivo = 'divisão da 10b: evidências de atividade e privilégio no AD, resumo, pós-condição e a execução da política; funções movidas' }
        '10j-Decisao-Unica-Tela.ps1'           = [ordered]@{ Depois = '10i-Politica-AD9Meses-Evidencias.ps1'; Motivo = 'divisão da 10c: tabela e plano das políticas na tela, paginação e a execução; funções movidas' }
        '11b-Diagnostico-UEFI.ps1'             = [ordered]@{ Depois = '10j-Decisao-Unica-Tela.ps1'; Motivo = 'divisão da 11: BitLocker, pré-condições, decisão e execução da atualização dos certificados UEFI; funções movidas' }
        '12b-Referencia-Temporal.ps1'          = [ordered]@{ Depois = '11b-Diagnostico-UEFI.ps1'; Motivo = 'divisão da 12: a referência temporal confiável da sessão e a vigência; funções movidas com o texto igual' }
        '13b-Servicing-Sistema.ps1'            = [ordered]@{ Depois = '12b-Referencia-Temporal.ps1'; Motivo = 'divisão da 13: servicing (CHKDSK, DISM e SFC); funções movidas' }
        '23b-Selecao-SemBackup-Tela.ps1'       = [ordered]@{ Depois = '13b-Servicing-Sistema.ps1'; Motivo = 'divisão da 23: a tela do seletor sem backup, os comandos e a conferência; funções movidas' }
        '27d-Equipamento-WindowsUpdate.ps1'    = [ordered]@{ Depois = '23b-Selecao-SemBackup-Tela.ps1'; Motivo = 'divisão da 27b: o Windows Update SÓ DE LEITURA da opção 7 (com B1 e B5) e as funções puras da origem da política e do aplicativo da Store' }
        '25c-Rede-Interpretacao.ps1'           = [ordered]@{ Depois = '27d-Equipamento-WindowsUpdate.ps1'; Motivo = 'divisão da 25: a interpretação da conectividade, dividida em funções puras menores (o mesmo resultado)' }
        '14h-Tela-Painel-Seguranca.ps1'        = [ordered]@{ Depois = '25c-Rede-Interpretacao.ps1'; Motivo = 'divisão da 14b: o modelo do painel "Segurança do sistema", dividido em funções puras menores (o mesmo modelo)' }
        '20d-Relatorio-Html.ps1'               = [ordered]@{ Depois = '14h-Tela-Painel-Seguranca.ps1'; Motivo = 'divisão da 20b: o documento HTML do relatório, dividido em uma função pura por seção (o mesmo documento)' }
    }
    Movidas = [ordered]@{
        # 14-Tela-Primitivas.ps1 -> 14g-Tela-Detalhes.ps1 (1; com texto alterado: Format-TelaPrincipalEnxuta)
        'Format-TelaPrincipalEnxuta'         = [ordered]@{ De = '14-Tela-Primitivas.ps1'; Para = '14g-Tela-Detalhes.ps1' }
        # 14b-Tela-Modelos.ps1 -> 14g-Tela-Detalhes.ps1 (1, todas com o texto igual)
        'Get-ModeloPoliticas'                = [ordered]@{ De = '14b-Tela-Modelos.ps1'; Para = '14g-Tela-Detalhes.ps1' }
        # 03-Log-Relatorio.ps1 -> 03b-Execucao-Status.ps1 (14; com texto alterado: Invoke-OperacaoLonga, Exit-BloqueioManutencao, Invoke-NativeCommand)
        'Set-StatusModulo'                   = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03b-Execucao-Status.ps1' }
        'Add-EfeitosAlvosModulo'             = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03b-Execucao-Status.ps1' }
        'Register-Solicitacao'               = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03b-Execucao-Status.ps1' }
        'Resolve-ExecutavelSistema'          = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03b-Execucao-Status.ps1' }
        'Read-SaidaNativa'                   = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03b-Execucao-Status.ps1' }
        'Invoke-OperacaoLonga'               = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03b-Execucao-Status.ps1' }
        'Enter-BloqueioManutencao'           = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03b-Execucao-Status.ps1' }
        'Exit-BloqueioManutencao'            = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03b-Execucao-Status.ps1' }
        'Get-ErroDescricao'                  = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03b-Execucao-Status.ps1' }
        'Format-Bytes'                       = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03b-Execucao-Status.ps1' }
        'Invoke-NativeCommand'               = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03b-Execucao-Status.ps1' }
        'Test-ComandoDisponivel'             = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03b-Execucao-Status.ps1' }
        'Get-SegundosMonotonicos'            = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03b-Execucao-Status.ps1' }
        'Remove-VinculoSeguro'               = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03b-Execucao-Status.ps1' }
        # 03-Log-Relatorio.ps1 -> 03c-Tema-Cores.ps1 (8, todas com o texto igual)
        'Get-CorParaFundo'                   = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03c-Tema-Cores.ps1' }
        'Get-FundoConsole'                   = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03c-Tema-Cores.ps1' }
        'Get-RazaoContraste'                 = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03c-Tema-Cores.ps1' }
        'Get-MapaCores'                      = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03c-Tema-Cores.ps1' }
        'Get-DecisaoFundoAzul'               = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03c-Tema-Cores.ps1' }
        'Get-SequenciaPaletaConsole'         = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03c-Tema-Cores.ps1' }
        'Read-PaletaConsole'                 = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03c-Tema-Cores.ps1' }
        'Initialize-TemaCores'               = [ordered]@{ De = '03-Log-Relatorio.ps1'; Para = '03c-Tema-Cores.ps1' }
        # 08-Limpeza.ps1 -> 08b-Navegadores-Execucao.ps1 (10; com texto alterado: Get-NavegadoresInstalados, Get-SidDoPerfilPorPasta, Remove-FirefoxPersonalDataSafely)
        'Get-NavegadoresInstalados'          = [ordered]@{ De = '08-Limpeza.ps1'; Para = '08b-Navegadores-Execucao.ps1' }
        'Test-NavegadorEmUso'                = [ordered]@{ De = '08-Limpeza.ps1'; Para = '08b-Navegadores-Execucao.ps1' }
        'Get-SidsDonosDeProcesso'            = [ordered]@{ De = '08-Limpeza.ps1'; Para = '08b-Navegadores-Execucao.ps1' }
        'Get-SidsDonosDeProcessos'           = [ordered]@{ De = '08-Limpeza.ps1'; Para = '08b-Navegadores-Execucao.ps1' }
        'Get-SidDoPerfilPorPasta'            = [ordered]@{ De = '08-Limpeza.ps1'; Para = '08b-Navegadores-Execucao.ps1' }
        'Clear-ChromiumCache'                = [ordered]@{ De = '08-Limpeza.ps1'; Para = '08b-Navegadores-Execucao.ps1' }
        'Clear-FirefoxCache'                 = [ordered]@{ De = '08-Limpeza.ps1'; Para = '08b-Navegadores-Execucao.ps1' }
        'Remove-FirefoxPersonalDataSafely'   = [ordered]@{ De = '08-Limpeza.ps1'; Para = '08b-Navegadores-Execucao.ps1' }
        'Clear-FirefoxPersonalData'          = [ordered]@{ De = '08-Limpeza.ps1'; Para = '08b-Navegadores-Execucao.ps1' }
        'Clear-BrowserCaches'                = [ordered]@{ De = '08-Limpeza.ps1'; Para = '08b-Navegadores-Execucao.ps1' }
        # 09-Identidade-Perfis.ps1 -> 09b-Perfis-Regras.ps1 (11; com texto alterado: Get-UltimoUsoPerfil)
        'Get-TipoIdentidade'                 = [ordered]@{ De = '09-Identidade-Perfis.ps1'; Para = '09b-Perfis-Regras.ps1' }
        'Get-UltimoUsoPerfil'                = [ordered]@{ De = '09-Identidade-Perfis.ps1'; Para = '09b-Perfis-Regras.ps1' }
        'Test-ProtectedUser'                 = [ordered]@{ De = '09-Identidade-Perfis.ps1'; Para = '09b-Perfis-Regras.ps1' }
        'Test-SessaoCorresponde'             = [ordered]@{ De = '09-Identidade-Perfis.ps1'; Para = '09b-Perfis-Regras.ps1' }
        'Get-CodigosMotivo'                  = [ordered]@{ De = '09-Identidade-Perfis.ps1'; Para = '09b-Perfis-Regras.ps1' }
        'Get-DecisaoAutorizacaoExclusao'     = [ordered]@{ De = '09-Identidade-Perfis.ps1'; Para = '09b-Perfis-Regras.ps1' }
        'ConvertTo-RegraPerfil'              = [ordered]@{ De = '09-Identidade-Perfis.ps1'; Para = '09b-Perfis-Regras.ps1' }
        'Get-AutorizacaoRegra'               = [ordered]@{ De = '09-Identidade-Perfis.ps1'; Para = '09b-Perfis-Regras.ps1' }
        'Get-PermissoesPoliticas'            = [ordered]@{ De = '09-Identidade-Perfis.ps1'; Para = '09b-Perfis-Regras.ps1' }
        'Test-TravaExclusaoLiberada'         = [ordered]@{ De = '09-Identidade-Perfis.ps1'; Para = '09b-Perfis-Regras.ps1' }
        'Get-InactiveUsers'                  = [ordered]@{ De = '09-Identidade-Perfis.ps1'; Para = '09b-Perfis-Regras.ps1' }
        # 10b-Politica-AD9Meses.ps1 -> 10i-Politica-AD9Meses-Evidencias.ps1 (11; com texto alterado: Get-EvidenciaAtividadeAD, Get-PrivilegioContaAD)
        'Get-EvidenciaAtividadeAD'           = [ordered]@{ De = '10b-Politica-AD9Meses.ps1'; Para = '10i-Politica-AD9Meses-Evidencias.ps1' }
        'ConvertTo-PrivilegioAdminCount'     = [ordered]@{ De = '10b-Politica-AD9Meses.ps1'; Para = '10i-Politica-AD9Meses-Evidencias.ps1' }
        'Get-AvaliacaoPrivilegioAD'          = [ordered]@{ De = '10b-Politica-AD9Meses.ps1'; Para = '10i-Politica-AD9Meses-Evidencias.ps1' }
        'Test-PrecisaPrivilegioAD'           = [ordered]@{ De = '10b-Politica-AD9Meses.ps1'; Para = '10i-Politica-AD9Meses-Evidencias.ps1' }
        'Get-PrivilegioContaAD'              = [ordered]@{ De = '10b-Politica-AD9Meses.ps1'; Para = '10i-Politica-AD9Meses-Evidencias.ps1' }
        'Read-GruposTokenAD'                 = [ordered]@{ De = '10b-Politica-AD9Meses.ps1'; Para = '10i-Politica-AD9Meses-Evidencias.ps1' }
        'ConvertTo-ResumoEvidenciaAD'        = [ordered]@{ De = '10b-Politica-AD9Meses.ps1'; Para = '10i-Politica-AD9Meses-Evidencias.ps1' }
        'Get-StatusConsultaAD'               = [ordered]@{ De = '10b-Politica-AD9Meses.ps1'; Para = '10i-Politica-AD9Meses-Evidencias.ps1' }
        'Get-PosCondicaoPerfil'              = [ordered]@{ De = '10b-Politica-AD9Meses.ps1'; Para = '10i-Politica-AD9Meses-Evidencias.ps1' }
        'Confirm-PoliticaInativosAD'         = [ordered]@{ De = '10b-Politica-AD9Meses.ps1'; Para = '10i-Politica-AD9Meses-Evidencias.ps1' }
        'Invoke-PoliticaInativos9MesesAD'    = [ordered]@{ De = '10b-Politica-AD9Meses.ps1'; Para = '10i-Politica-AD9Meses-Evidencias.ps1' }
        # 10c-Decisao-Unica.ps1 -> 10j-Decisao-Unica-Tela.ps1 (9; com texto alterado: Show-LinhasPaginadas)
        'Get-ItensOrdenadosPlano'            = [ordered]@{ De = '10c-Decisao-Unica.ps1'; Para = '10j-Decisao-Unica-Tela.ps1' }
        'ConvertTo-TextoDataTabela'          = [ordered]@{ De = '10c-Decisao-Unica.ps1'; Para = '10j-Decisao-Unica-Tela.ps1' }
        'Get-TextoEstadoItem'                = [ordered]@{ De = '10c-Decisao-Unica.ps1'; Para = '10j-Decisao-Unica-Tela.ps1' }
        'Add-LinhasTabelaPerfis'             = [ordered]@{ De = '10c-Decisao-Unica.ps1'; Para = '10j-Decisao-Unica-Tela.ps1' }
        'Add-LinhasPlanoExclusao'            = [ordered]@{ De = '10c-Decisao-Unica.ps1'; Para = '10j-Decisao-Unica-Tela.ps1' }
        'Split-LinhasEmPaginas'              = [ordered]@{ De = '10c-Decisao-Unica.ps1'; Para = '10j-Decisao-Unica-Tela.ps1' }
        'Get-ResumoPlanoTexto'               = [ordered]@{ De = '10c-Decisao-Unica.ps1'; Para = '10j-Decisao-Unica-Tela.ps1' }
        'Show-LinhasPaginadas'               = [ordered]@{ De = '10c-Decisao-Unica.ps1'; Para = '10j-Decisao-Unica-Tela.ps1' }
        'Invoke-PoliticasPerfis'             = [ordered]@{ De = '10c-Decisao-Unica.ps1'; Para = '10j-Decisao-Unica-Tela.ps1' }
        # 11-Diagnostico.ps1 -> 11b-Diagnostico-UEFI.ps1 (6; com texto alterado: Invoke-AtualizacaoCertificadosUEFI)
        'Get-ResultadoBitLocker'             = [ordered]@{ De = '11-Diagnostico.ps1'; Para = '11b-Diagnostico-UEFI.ps1' }
        'Test-BitLockerParaUEFI'             = [ordered]@{ De = '11-Diagnostico.ps1'; Para = '11b-Diagnostico-UEFI.ps1' }
        'Get-PreCondicoesUEFI'               = [ordered]@{ De = '11-Diagnostico.ps1'; Para = '11b-Diagnostico-UEFI.ps1' }
        'Get-DecisaoAtualizacaoUEFI'         = [ordered]@{ De = '11-Diagnostico.ps1'; Para = '11b-Diagnostico-UEFI.ps1' }
        'Confirm-RecuperacaoBitLocker'       = [ordered]@{ De = '11-Diagnostico.ps1'; Para = '11b-Diagnostico-UEFI.ps1' }
        'Invoke-AtualizacaoCertificadosUEFI' = [ordered]@{ De = '11-Diagnostico.ps1'; Para = '11b-Diagnostico-UEFI.ps1' }
        # 12-Data-Hora.ps1 -> 12b-Referencia-Temporal.ps1 (2, todas com o texto igual)
        'Test-ReferenciaTemporal'            = [ordered]@{ De = '12-Data-Hora.ps1'; Para = '12b-Referencia-Temporal.ps1' }
        'Test-ReferenciaTemporalVigente'     = [ordered]@{ De = '12-Data-Hora.ps1'; Para = '12b-Referencia-Temporal.ps1' }
        # 13-Orquestracao.ps1 -> 13b-Servicing-Sistema.ps1 (13; com texto alterado: Test-ReinicializacaoPendente, Get-VolumeDoWindows, Invoke-VerificacaoSfc)
        'Get-InterpretacaoChkdsk'            = [ordered]@{ De = '13-Orquestracao.ps1'; Para = '13b-Servicing-Sistema.ps1' }
        'Get-InterpretacaoDism'              = [ordered]@{ De = '13-Orquestracao.ps1'; Para = '13b-Servicing-Sistema.ps1' }
        'Get-ResultadoSfc'                   = [ordered]@{ De = '13-Orquestracao.ps1'; Para = '13b-Servicing-Sistema.ps1' }
        'Read-CbsDesdeOffset'                = [ordered]@{ De = '13-Orquestracao.ps1'; Para = '13b-Servicing-Sistema.ps1' }
        'Test-ReinicializacaoPendente'       = [ordered]@{ De = '13-Orquestracao.ps1'; Para = '13b-Servicing-Sistema.ps1' }
        'Get-VolumeDoWindows'                = [ordered]@{ De = '13-Orquestracao.ps1'; Para = '13b-Servicing-Sistema.ps1' }
        'Test-PodeExecutarServicing'         = [ordered]@{ De = '13-Orquestracao.ps1'; Para = '13b-Servicing-Sistema.ps1' }
        'Invoke-DiagnosticoVolume'           = [ordered]@{ De = '13-Orquestracao.ps1'; Para = '13b-Servicing-Sistema.ps1' }
        'Invoke-ReparoImagemDism'            = [ordered]@{ De = '13-Orquestracao.ps1'; Para = '13b-Servicing-Sistema.ps1' }
        'Invoke-VerificacaoSfc'              = [ordered]@{ De = '13-Orquestracao.ps1'; Para = '13b-Servicing-Sistema.ps1' }
        'Invoke-ComponentesDism'             = [ordered]@{ De = '13-Orquestracao.ps1'; Para = '13b-Servicing-Sistema.ps1' }
        'Request-ReparoOfflineVolume'        = [ordered]@{ De = '13-Orquestracao.ps1'; Para = '13b-Servicing-Sistema.ps1' }
        'Start-ServicingSistema'             = [ordered]@{ De = '13-Orquestracao.ps1'; Para = '13b-Servicing-Sistema.ps1' }
        # 23-Selecao-SemBackup.ps1 -> 23b-Selecao-SemBackup-Tela.ps1 (11; com texto alterado: Show-SeletorSemBackup, Confirm-SelecaoSemBackup)
        'Get-TextoPresencaCurto'             = [ordered]@{ De = '23-Selecao-SemBackup.ps1'; Para = '23b-Selecao-SemBackup-Tela.ps1' }
        'Get-MarcadorSelecao'                = [ordered]@{ De = '23-Selecao-SemBackup.ps1'; Para = '23b-Selecao-SemBackup-Tela.ps1' }
        'Get-FonteCurtaUsoLocal'             = [ordered]@{ De = '23-Selecao-SemBackup.ps1'; Para = '23b-Selecao-SemBackup-Tela.ps1' }
        'Format-CelulaTela'                  = [ordered]@{ De = '23-Selecao-SemBackup.ps1'; Para = '23b-Selecao-SemBackup-Tela.ps1' }
        'Add-LinhasSeletorSemBackup'         = [ordered]@{ De = '23-Selecao-SemBackup.ps1'; Para = '23b-Selecao-SemBackup-Tela.ps1' }
        'Add-LinhasDetalheItemSelecao'       = [ordered]@{ De = '23-Selecao-SemBackup.ps1'; Para = '23b-Selecao-SemBackup-Tela.ps1' }
        'Add-LinhasPlanoSelecao'             = [ordered]@{ De = '23-Selecao-SemBackup.ps1'; Para = '23b-Selecao-SemBackup-Tela.ps1' }
        'Expand-ComandoSelecao'              = [ordered]@{ De = '23-Selecao-SemBackup.ps1'; Para = '23b-Selecao-SemBackup-Tela.ps1' }
        'Show-SeletorSemBackup'              = [ordered]@{ De = '23-Selecao-SemBackup.ps1'; Para = '23b-Selecao-SemBackup-Tela.ps1' }
        'Test-IdentidadeSelecaoInalterada'   = [ordered]@{ De = '23-Selecao-SemBackup.ps1'; Para = '23b-Selecao-SemBackup-Tela.ps1' }
        'Confirm-SelecaoSemBackup'           = [ordered]@{ De = '23-Selecao-SemBackup.ps1'; Para = '23b-Selecao-SemBackup-Tela.ps1' }
        # 27b-Equipamento-Decisoes.ps1 -> 27d-Equipamento-WindowsUpdate.ps1 (1; com texto alterado: ConvertTo-WindowsUpdateEquipamento)
        'ConvertTo-WindowsUpdateEquipamento' = [ordered]@{ De = '27b-Equipamento-Decisoes.ps1'; Para = '27d-Equipamento-WindowsUpdate.ps1' }
        # 25-Rede.ps1 -> 25c-Rede-Interpretacao.ps1 (1; com texto alterado: Get-InterpretacaoConectividade)
        'Get-InterpretacaoConectividade'     = [ordered]@{ De = '25-Rede.ps1'; Para = '25c-Rede-Interpretacao.ps1' }
        # 14b-Tela-Modelos.ps1 -> 14h-Tela-Painel-Seguranca.ps1 (1; com texto alterado: Get-ModeloPainel)
        'Get-ModeloPainel'                   = [ordered]@{ De = '14b-Tela-Modelos.ps1'; Para = '14h-Tela-Painel-Seguranca.ps1' }
        # 20b-Relatorio-Renderizadores.ps1 -> 20d-Relatorio-Html.ps1 (1; com texto alterado: ConvertTo-RelatorioHtml)
        'ConvertTo-RelatorioHtml'            = [ordered]@{ De = '20b-Relatorio-Renderizadores.ps1'; Para = '20d-Relatorio-Html.ps1' }
    }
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
