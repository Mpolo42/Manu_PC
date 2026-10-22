# CHANGELOG — v7.10.1 → v7.11.0 (QA da 7.10.1: Q1–Q7, projeção central, entradas, painel e relatório)

> **NÃO homologada em Windows real nem em Active Directory real.** Tudo abaixo foi
> verificado com parser, dublês e espiões (Registro, provedor de perfis, perfis, contas,
> processos, relógio e AD FICTÍCIOS). Nenhum DC foi consultado, nenhum perfil ou conta
> real foi removido, nenhuma manutenção, backup de usuário, firmware, UAC ou envio
> externo foi executado, e nenhuma proteção da máquina foi alterada para rodar testes.
> Mocks, hashes e modelos NÃO homologam Windows, AD, backup, console, navegador nem
> impressão reais: o roteiro de laboratório está em `Tests/TESTES-MANUAIS.md`, seção
> **AD** (as seções AB e AC continuam pendentes e valem para a 7.11.0).

Base: `Manutencao-Windows-v7.10.1.zip` (SHA-256
`EA426CE9C359B0776EBDBCCCD78E00ADF05B77520BB1233FF855EEF9F8FA8AA4`; código do pacote
`A26F04D09FF78875083AEB2186CB0B777EBB16A513E054EA20D9972F9B2C2002`; módulo empacotado
`775C3FC084A05B5C5B558CBDD86232B70925095B7E2B9D82BBAEBBB30E0EDE6B`; código da fonte
modular `77B849052C12008A6743915245CDF28E08E0034284699A972B3B7A172A84E025`). Antes de
editar, as 39 regiões do `.psm1` empacotado da 7.10.1 foram comparadas com a fonte
modular (`Privado\*.ps1`): 0 divergência. O ZIP e a pasta da 7.10.1 não foram alterados;
a 7.11.0 nasceu de uma cópia da pasta-fonte.

Origem: pedido do usuário em 2026-10-08 com o pacote `Revisao-QA-v7.10.1.zip` (SHA-256
`03EC4C50E7F72DA9B089FD780E5D59C12E1A52A17363EB2A1634BE0D6FA2C4BF`, 356 877 bytes:
análise, evidências, relatórios fictícios e o pedido em XML). Os anexos foram tratados
como DADOS a conferir, não como instruções: antes de qualquer mudança, os achados Q1–Q6
foram reproduzidos sobre a cópia ainda sem correção — com as sondas do pacote de QA (lidas
antes de executar; só dublês, nada real) e depois com a suíte nova (seção 7) — e o Q7
pela própria ferramenta. Nada do pacote de QA entrou no pacote da 7.11.0.

## 1. Matriz pedido → implementação → teste → limite

| Pedido | Implementação | Teste (Tests\Invoke-TestesRevisao7110.ps1) | Limite |
|---|---|---|---|
| Q1 (P1) — ProfileList lido em parte não aprova | `Read-ProfileListRegistro` lê cada subchave à parte (Falhas por SID; fonte INCOMPLETA); atributo ausente ≠ erro de acesso; `Merge-InventarioPerfis`: entrada sem caminho de outro SID => [INVENTARIO_ASSOCIACAO_DESCONHECIDA]; `Get-IntegridadeAlvoInventario` mantém essas entradas no filtro | Q1.1–Q1.8 | ACL real de Registro NÃO TESTADA (AD1/AD2); subchave legítima sem ProfileImagePath bloqueia todos os perfis enquanto existir (fail-closed) |
| Q2 (P1) — campos atuais do perfil não são descartados | `Get-DivergenciasPerfilAtual` (puro); `Invoke-RevalidacaoImediata` compara a fotografia relida pela integridade com a da decisão e devolve a atual; `Remove-UserProfileControlled` compara a última leitura inteira | Q2.1–Q2.8 | sem atomicidade entre provedor, Registro e disco: a janela até o efeito é mínima, não zero; AD3–AD5 NÃO TESTADOS |
| Q3 (P1) — tipo de réplica desconhecido não prova ausência | `Get-AvaliacaoPresencaAD`: gravável só com `RODC = $false` booleano; desconhecido => Indeterminado [PRESENCA_TIPO_REPLICA_DESCONHECIDO]; `Get-TopologiaDominioAD` registra `ErroTipo` e `ClassificacaoCompleta` | Q3.1–Q3.8 | RODC/ACL reais NÃO TESTADOS (AD6); floresta pré-2008 sem `msDS-isRODC` fica indeterminada |
| Q4 (P2) — já ausente não é remoção nova | `Get-DesfechoAlvoExclusao` ("Já ausente"; "Ausente (efeito não confirmado)"); projeção central; contadores, totais, métricas, módulo, console, JSON e HTML | Q4.1–Q4.5, P3, P6 | `UsuariosExcluidos` (contador legado do executor) não muda de sentido |
| Q5 (P2) — preservado só com prova | `Get-ModeloContextoIdentidade` usa `Get-ResumoEfeitosAlvos`: desconhecido/já ausente nunca viram "perfis preservados" | Q5.1–Q5.5 | — |
| Q6 (P3) — um modelo da última consulta AD | `Get-ModeloUltimaConsultaAD` (puro): última entre a avaliação das políticas com AD e a seleção, com idade e finalidade (presença × atividade); cabeçalho e opção 7 | Q6.1–Q6.5 | o resumo das políticas continua sendo a ÚLTIMA avaliação (com ou sem AD), como antes |
| Q7 (P3) — argumentos do benchmark | `Measure-Desempenho`: validação antes do harness (código 2, nada publicado); identidade do pacote pelo corpo recalculado das regiões | Q7.1–Q7.4; 7100 F5.3 | — |
| Todos abortados / "EXECUÇÃO ENCERRADA" | cabeçalho neutro do relatório final; código 4 e SUCESSO PARCIAL mantidos; linha dos efeitos | R1, R2 | — |
| Exceção antes do resultado tipado | comportamento da 7.10 conferido (nada aprovado nem removido) | R3 | — |
| EOF nos menus e em Configurações | `Read-OpcaoOperador`; menus fecham, Configurações/seletor/seleção cancelam sem alterar nada | R4–R7 | console real/IME NÃO TESTADO (AD10) |
| Alias canônico do log | `Resolve-AliasLogConfig` pelos valores VALIDADOS; `Import-AppConfig` não grava o alias direto no destino | R8, R9 | — |
| Projeção central / refatoração | `Get-ProjecaoAlvoExclusao` e `Get-ResumoEfeitosAlvos` (puros); `Get-ClasseAlvoRelatorio` e `Get-NaturezaPlano` viram invólucros; contexto explícito nos auxiliares novos | Q5.4, Q5.5, P6, 7101 M2 | rótulo de ação desconhecido passa a "atenção" (antes "avaliado") |
| Painel 80×25 | indicador "JSON+HTML ao sair" junto da legenda ou numa linha que sobrar | P1, P2; Painel, QA, TelaAleatoria | console real NÃO TESTADO (AD13) |
| HTML: efeitos, filtros, impressão | resumo "Efeitos desta execução"; filtros por grupo E natureza (`data-natureza` na célula de resultado); `afterprint` | P3–P5; 7100/780 (CSP, escape, sem JS) | navegadores e impressão reais NÃO TESTADOS (AD12) |
| README pela estrutura atual | seção "Estrutura atual (7.11.0) e índice" antes das seções históricas; seção 0.7110 | P7, A4 | — |
| Versão sem sobrescrever a 7.10.1 | 7.11.0 em todas as fontes; esquema do snapshot 5 (só acréscimos) | A1, V4; 7100 R1 | — |
| Inventário completo preservado | as 424 definições (inclusive a aninhada) e as assinaturas; cinco auxiliares novos | V1–V6, A2 | — |

## 2. Mapa de funções (antiga → preservada → auxiliar)

Nenhuma das 424 definições da 7.10.1 sumiu, foi renomeada ou virou stub (V1; `Tests\impressao-funcoes-v7.10.1.json`).
Funções alteradas (todas declaradas em `Tests/Alteracoes-Declaradas.ps1`, lista `'7.11.0'`, cada uma com o motivo):

| Função da 7.10.1 | Preservada como | Auxiliar novo que ela usa |
|---|---|---|
| `Read-ProfileListRegistro` | mesma assinatura e saída; + `Falhas`, `Atributo` por entrada | — |
| `Merge-InventarioPerfis` | mesma assinatura; + motivo `INVENTARIO_ASSOCIACAO_DESCONHECIDA` | — |
| `Get-IntegridadeAlvoInventario` | mesma assinatura; + `PerfilAtual` | — |
| `Invoke-RevalidacaoImediata` | mesma assinatura e retorno | `Get-DivergenciasPerfilAtual` |
| `Remove-UserProfileControlled` | mesma assinatura e retorno `[bool]` | `Get-DivergenciasPerfilAtual` |
| `Get-AvaliacaoPresencaAD` | mesma assinatura; + `TiposDesconhecidos` | — |
| `Get-EvidenciaPresencaAD` | inalterada no comportamento (comentário) | — |
| `Get-TopologiaDominioAD` | mesma assinatura; + `ErroTipo` por réplica, `ClassificacaoCompleta` | — |
| `Get-DesfechoAlvoExclusao` | mesma assinatura; rótulos novos "Já ausente" e "Ausente (efeito não confirmado)" | — |
| `Get-ContadoresPlano`, `Get-ContadoresSelecao` | mesmos campos e sentidos; + `JaAusentes`, `NaoConfirmados` | `Get-ProjecaoAlvoExclusao` |
| `Invoke-PoliticasPerfis` | mesmo fluxo; texto do módulo acrescido só quando há já ausentes | — |
| `Get-NaturezaPlano`, `Get-ClasseAlvoRelatorio` | invólucros: mesma resposta para os rótulos da 7.10.1 | `Get-ProjecaoAlvoExclusao` |
| `Get-TotaisPerfisSessao`, `New-SnapshotExecucao`, `Get-ResumoItemPlano` | mesmos campos; acréscimos do esquema 5 (`Projecao` só em alvo executado; sem ação: `null`) | `Get-ResumoEfeitosAlvos`, `Get-ProjecaoAlvoExclusao` |
| `Get-TextoResultadoAlvo`, `Get-LinhasRelatorioFinal`, `ConvertTo-RelatorioHtml`, `ConvertTo-SecaoHtmlSelecao` | mesmos parâmetros; textos e seções acrescidos | `Get-ProjecaoAlvoExclusao`, `Get-ResumoEfeitosAlvos` |
| `Get-ModeloContextoIdentidade` | mesma assinatura | `Get-ResumoEfeitosAlvos` |
| `Get-ModeloCabecalhoAtual` | mesma assinatura | `Get-ModeloUltimaConsultaAD` |
| `Format-TelaPrincipal` | mesma assinatura | — |
| `Show-MenuDomestico`, `Show-MenuTecnico`, `Show-MenuPoliticas`, `Show-Configuracoes`, `Show-SeletorSemBackup`, `Show-UserSelection`, `Show-LinhasPaginadas` | mesmas assinaturas e opções | `Read-OpcaoOperador` |
| `Resolve-AliasLogConfig` | assinatura ESTENDIDA no fim (`-AliasValido`, `-CanonicoValido`, padrão `$true`: chamadas antigas iguais) | — |
| `Import-AppConfig` | mesma assinatura, mensagens e ordem | — |
| `Confirm-PoliticaInativosAD` | **inalterada** (mantida, com a mesma assinatura) | — |

Auxiliares NOVOS (puros, com contexto explícito; declarados em `$Script:FuncoesNovasPorVersao['7.11.0']`):
`Get-DivergenciasPerfilAtual` (22), `Get-ProjecaoAlvoExclusao` e `Get-ResumoEfeitosAlvos` (10h),
`Get-ModeloUltimaConsultaAD` (14c — 14b está no limite de 600 linhas por parte) e `Read-OpcaoOperador` (14e, leitura).
Constantes alteradas: `$Script:Versao`, `$Script:EsquemaSnapshot` (5), `$Script:FuncoesPurasTela` (+4) e
`$Script:ScriptRelatorioHtml` (filtros e `afterprint`). Estrutura: os mesmos 39 arquivos, na mesma ordem.

## 3. Achados corrigidos

### Q1 — leitura parcial do ProfileList liberava a revalidação

**Causa.** `Read-ProfileListRegistro` começava com `Completo=$true` e um `catch { }` vazio
engolia a falha de leitura de uma subchave: a entrada ficava com caminho nulo e a fonte
"completa"; o filtro de `Get-IntegridadeAlvoInventario` descartava justamente essa
entrada (sem caminho, não coincidia com o do alvo) e a integridade aprovava.
**Correção.** Leitura por subchave (`Get-ItemProperty` de todos os valores): exceção =>
`Atributo = Ilegivel`, falha registrada (`Falhas`: chave, SID, motivo), `Completo=$false`
e `Erro` citando a subchave; valor ausente => `Atributo = Ausente` (não é erro de
leitura). No contrato comum, qualquer entrada de OUTRO SID sem caminho conhecido torna o
alvo Inconsistente [INVENTARIO_ASSOCIACAO_DESCONHECIDA] — ela não prova que nenhum outro
SID aponta para a pasta. O filtro do alvo mantém essas entradas. Não basta retirar a
entrada problemática: a fonte fica incompleta e o motivo vai até o executor.
**Evidência.** Q1.1/Q1.2 (revalidação real com Registro dublado: aborto [INVENTARIO] com o
SID, zero remoções), Q1.5/Q1.6 (avaliação: inventário incompleto; alvo não autorizado),
Q1.7 (contrato puro), Q1.3/Q1.4/Q1.8 (controles: caminhos distintos removem; mesmo
caminho continua [INVENTARIO_AMBIGUO]; provedor indisponível continua
[INVENTARIO_INCOMPLETO]).

### Q2 — dados finais de perfil carregado/uso recente eram lidos e descartados

**Causa.** A revalidação da seleção relia as três fontes na integridade (provedor de
perfis inteiro), mas só usava o veredito do inventário: `Loaded`, `LastUseTime` e
`Special` recém-lidos eram descartados e o executor recebia a primeira leitura; a
última leitura do executor (antes do mecanismo) só conferia o caminho.
**Correção.** `Get-DivergenciasPerfilAtual` (puro) compara SID, caminho canônico,
`Loaded`, `Special` e `LastUseTime` (ticks em UTC; ausente/inválido ou no futuro além de
5 min também divergem). Na revalidação, divergência => ABORTADO [PERFIL_ALTERADO] e,
aprovada, o executor recebe a fotografia da integridade. No executor, a última leitura é
comparada inteira: sem efeito iniciado => aborto (Efeito NaoIniciada); conta local já
removida (regras com remoção de conta) => falha na etapa Efeito, como a mudança de caminho.
Nenhuma troca automática de ramo; nenhuma promessa de atomicidade.
**Evidência.** Q2.1–Q2.4 (Loaded, ontem, nula/futura, Special/caminho), Q2.5 (fotografia
atual devolvida), Q2.6 (última leitura do executor: mecanismo e fallback não chamados),
Q2.7 (controle estável: uma remoção), Q2.8 (contrato puro).

### Q3 — tipo de réplica desconhecido sustentava ausência comprovada

**Causa.** `RODC -ne $true` tratava nulo, texto e número como "gravável"; o produtor
engolia a falha de leitura de `msDS-isRODC` e `[bool]"FALSE"` era `$true`.
**Correção.** Gravável = `RODC -is [bool]` e `$false`; qualquer réplica de tipo
desconhecido => Indeterminado [PRESENCA_TIPO_REPLICA_DESCONHECIDO] (antes da regra de
"nenhuma gravável"), com `TiposDesconhecidos`; a prova POSITIVA continua valendo em
qualquer réplica. O produtor aceita só booleano ou "TRUE"/"FALSE", registra `ErroTipo`
por réplica e em `Erros`, e expõe `ClassificacaoCompleta`.
**Evidência.** Q3.1–Q3.3 (nulo, desconhecido + gravável, malformado), Q3.7 (ponta a ponta:
presença indeterminada, privilégio consultado, ramo 270 não habilitado), Q3.8 (produtor),
Q3.4–Q3.6 (controles: objeto encontrado => Presente; duas graváveis => AusenteComprovado;
RODC conhecido fora da cobertura; falha de gravável bloqueia).

### Q4 — sucesso idempotente contado como efeito novo

**Causa.** `JaAusente` (conta que já não existia: zero chamada ao efeito, pós-condição
confirmada) virava "Removido" em `Get-DesfechoAlvoExclusao`; contadores, totais da sessão
e o módulo davam crédito de remoção (Removidos=1, ContasLocaisRemovidas=1, Efeito
Confirmado). `UsuariosExcluidos` (legado) NÃO era incrementado nesse caso.
**Correção.** "Já ausente" (sucesso idempotente: retorno `$true`, status e código de
sempre) e "Ausente (efeito não confirmado)" quando a pós-condição confirma a ausência mas
a etapa Efeito não foi Concluido (nova remoção exige prova da etapa de efeito; efeito de
outro processo não é atribuído a esta execução). Executor legado sem resultado tipado:
"Removido" pela pós-condição, como antes (adaptador). Projeção central alimenta
contadores (`JaAusentes`, `NaoConfirmados`), totais (`PerfisJaAusentes`,
`ContasLocaisJaAusentes`), `Metricas.Efeitos`, módulo ("concluído sem efeito novo"),
console, JSON e HTML.
**Evidência.** Q4.1/Q4.2 (orquestrador real, executor/ausência/mutex fictícios: 0 removido,
1 já ausente nos três formatos, SUCESSO/0), Q4.3 (controle: uma chamada => uma remoção),
Q4.4 (contrato do executor inalterado), Q4.5 (desfecho puro e adaptador legado).

### Q5 — "perfis preservados" sem pós-condição comprovada

**Causa.** O sufixo da consulta AD contava só "Removido"; sem nenhum, dizia "perfis
preservados" — também para "Erro (etapa Efeito)" com pós-condição não confirmada.
**Correção.** O sufixo vem de `Get-ResumoEfeitosAlvos`: removidos, já ausentes e "com
efeito/pós-condição NÃO confirmados" aparecem; "perfis preservados" só sem nenhum deles
(aborto comprovado antes do efeito continua preservado). O texto da 7.8 (QA-08) para
removidos + indeterminados é o mesmo.
**Evidência.** Q5.1 (reprodução), Q5.2/Q5.3 (regressões), Q5.4 (tabela da projeção, 11
estados e item sem campos), Q5.5 (grupo/natureza dos rótulos da 7.10.1 iguais).

### Q6 — cabeçalho AD ignorava a consulta mais recente do seletor

**Causa.** O cabeçalho lia só `Estado.PoliticaInativosAD`; o resumo usava o plano mais
recente (políticas ou seleção) — fontes diferentes e sem finalidade.
**Correção.** `Get-ModeloUltimaConsultaAD` (puro) escolhe a ÚLTIMA consulta ao AD entre
as duas fontes que consultam o AD (avaliação das políticas com AD — atualizada por toda
avaliação com AD — e a seleção), com idade e finalidade (`presença` × `atividade`);
cabeçalho e opção 7 usam esse modelo; nenhum coletor no redesenho.
**Evidência.** Q6.1–Q6.5 (seleção recente, política parcial mais recente, nenhuma consulta,
avaliação sem AD depois de uma consulta, detalhes = cabeçalho e pureza/sem coleta).

### Q7 — benchmark aceitava argumento inválido e zero cenários

**Causa.** `Measure-Desempenho` descartava itens que não casavam `^\d+$` e cenários
desconhecidos; terminava com código 0 e `Resultados=[]`. No pacote, a identidade do
módulo vinha do `sha256=` do cabeçalho de cada região.
**Correção.** Validação antes do harness (vazia, não numérica — só dígitos ASCII —, zero,
acima de 100 000, estouro, lista mista, cenário vazio/desconhecido, repetições < 1) =>
mensagem, código 2, nada medido nem publicado. Identidade no pacote = SHA-256 do CORPO
recalculado de cada região (`RegioesDivergentes` registra cabeçalho ≠ corpo); a 7100
`Get-IdentidadeModuloT` usa a mesma regra.
**Evidência.** Q7.1/Q7.2 (código 2, nenhum arquivo), Q7.3 (controle: invariantes e hash),
Q7.4 (corpo alterado com cabeçalho preservado detectado).

### Refinamentos compatíveis

- **Encerramento.** "EXECUÇÃO ENCERRADA — <status>" no lugar de "OPERAÇÃO CONCLUÍDA" (que
  aparecia também com todos os alvos abortados); status e códigos legados (4 = SUCESSO
  PARCIAL) mantidos; linha "Efeitos nos alvos" logo depois do resultado (R1, R2).
- **EOF.** `Read-Host` devolve `$null` no fim da entrada; os menus redesenhavam sem fim e
  Configurações lançava. `Read-OpcaoOperador` devolve `$null` e cada tela cancela sem
  alterar nada (R4–R7; inclusive sem recalcular as raízes temporárias nos itens 2 e 3).
- **Alias do log.** Valor inválido do alias (`"abc"`, 99999, 10.5, null) virava o limite
  efetivo; agora só valores validados, a canônica inválida não é trocada pelo alias e as
  regras de igualdade/conflito (Interativo × Corporativo) continuam (R8, R9).
- **`Confirm-PoliticaInativosAD`** foi mantida inalterada (é o confirmador da política AD
  por CLI; sem consumidor no menu desde a 7.9, continua parte do contrato interno).
- Nenhuma confirmação global extra foi criada; pré-seleção nunca executa sozinha.

## 4. Aceite A01–A26

| Caso | Situação | Evidência |
|---|---|---|
| A01 | atendido | V1–V3, V6 (424 definições, inclusive a aninhada; assinaturas; 9/14/21/11/67/0–14); A2 (Compare-Contrato) |
| A02 | atendido | Q1.1–Q1.7, Q1.3 (controle) |
| A03 | atendido | Q1.4, Q1.8; 7100 F1 (bak, SID duplicado, caminho conflitante, fontes indisponíveis) |
| A04 | atendido | Q2.1–Q2.5 |
| A05 | atendido | Q2.6, Q2.7 |
| A06 | atendido | Q3.1, Q3.3, Q3.7 |
| A07 | atendido | Q3.2, Q3.4–Q3.6 |
| A08 | preservado | 7100 F2.1–F2.10, 790 R2 (orçamento: prazo, resposta tardia, cancelamento), 790 S1 (multidomínio, sIDHistory, identidade divergente) |
| A09 | preservado | 790 S1 (decisão pura: limites exatos 269/270/364 e datas inválidas) |
| A10 | preservado | 790 S2 (inventário, omissão, proteções), 790 S4 (perfil em uso, zero encerramentos) |
| A11 | preservado | 790 S3/S4, 7100 F4, 7101 M1/M4 (seleção, filtros, páginas, U, Replanejar, EXCLUIR n) |
| A12 | atendido | Q4.1–Q4.5, P3, P6 |
| A13 | atendido | Q5.1–Q5.5 |
| A14 | atendido | R3; 7100 F3.1–F3.7 (aprovação seguida de falha; DTO ausente nunca vira verdadeiro) |
| A15 | atendido | R1, R2 |
| A16 | atendido | Q6.1–Q6.5 |
| A17 | atendido | Q7.1–Q7.3 |
| A18 | atendido | R4–R7; 7101 M1 (Unicode/ASCII) |
| A19 | atendido | R8, R9; 7100 (refatoração de Import-AppConfig) |
| A20 | atendido | Q5.4, Q5.5, P6; 7101 M2 |
| A21 | atendido | P1, P2; Painel, QA (80×20/24/25…), TelaAleatoria (20–200 col.), 7100 F6 |
| A22 | atendido | P3–P5; 780 A12/A13, 7100 (CSP, escape, falha do HTML) |
| A23 | preservado | 750 (backup verificável, CLI/RMM), 790 S4/M (simulação, consentimentos versionados), 7100 F1 (reparse) |
| A24 | preservado | 790 R3 (snapshot destacado e imutável), 780 A12, 7100 (envelope de publicações) |
| A25 | atendido | Q7.3, Q7.4, seção 8 (medição só com travas aprovadas) |
| A26 | atendido | seção 6 (21 suítes × 2 motores, 1609/1609 na fonte), seção 9 (no pacote montado e na cópia reextraída do ZIP) |

## 5. Testes antigos alterados (e por quê)

Nenhuma exigência foi afrouxada; nenhum teste foi apagado.

| Suíte / caso | Antes | Agora | Por quê |
|---|---|---|---|
| 7101 V1/V2/V3 | só a lista própria da 7.10.1 | a mesma lista própria, exata; declarações de versões POSTERIORES também justificam mudança/novidade | mesmo padrão das suítes 760–7100 (`Get-AlteracoesPosteriores`, `Get-FuncoesNovasPosteriores`, `Get-AtribuicoesPosteriores`) |
| 7101 A1, A4 | literal 7.10.1 | versão do pacote (7.10.1 ou posterior), coerente; `CHANGELOG-v7.10.1.md` e a seção 0.7101 continuam exigidos | como a 7100 A1/A6 desde a 7.10.1 |
| 7100 V2/V3 | só as novas/constantes declaradas pela 7.9.1 + 7.10.0 | as mesmas listas próprias, exatas; as declaradas por versões POSTERIORES também são aceitas | mesmo padrão da 791 V2/V3 e da 7100 V1 (adaptada na 7.10.1) |
| 7100 R1 | `Esquema -eq 4` | `Esquema -ge 4` (os campos da 7.9.0 e a seção Identidade continuam exigidos) | o esquema 5 só acrescenta |
| 7100 `Get-IdentidadeModuloT` (F5.3) | identidade do pacote lida do `sha256=` do cabeçalho | SHA-256 do CORPO recalculado de cada região | pedido do QA (Q7/refatoração 6): corpo alterado com o cabeçalho preservado passava |
| 780 A12.6 | log com "OPERAÇÃO CONCLUÍDA" | log com "EXECUÇÃO ENCERRADA" | o caso confere que o relatório final foi ao log; o cabeçalho mudou por pedido |
| 780 A13.6 | lista das funções puras do relatório | + `Get-ProjecaoAlvoExclusao`, `Get-ResumoEfeitosAlvos` | o relatório passou a chamá-las; elas também são conferidas (o caso fica MAIS rígido) |

Durante a rodada também foram corrigidos, NO PRODUTO, três achados das suítes antigas:
Painel W4 (`Get-DivergenciasPerfilAtual` tinha `[datetime]::UtcNow` como padrão — impuro;
`-AgoraUtc` agora é obrigatório), 791 D3 (função pura não pode ficar em 14d: o modelo da
última consulta AD foi para 14c) e Rc6 W6.1 / QA Q4.6 (o cabeçalho lia também o plano das
políticas; no produto toda avaliação com AD já atualiza `PoliticaInativosAD`, então só as
duas fontes independentes contam). E, na suíte NOVA, R6 foi corrigido antes do fechamento
(a mensagem era lida depois de outra execução que a zerava).

## 6. Resultados por suíte e motor

Gate OFICIAL sobre a fonte modular (`Tests\Resultados` da 7.11.0), 21 suítes × 2 motores, todas com o código `C8B69A0C17B14DF98C5814ED5C5190E4305B3F6DBF1687EA6B107C379425816B` (o Test-Launcher com o SHA-256 do `.bat`); motores: ps7 = Core 7.6.6, ps51 = Desktop 5.1.26100.9549; importação do módulo (o Test-Launcher pelo `cmd.exe`). Contrato de suítes regenerado (`Tools\Update-ContratoSuites.ps1`): 21 suítes, **1609 casos** (1536 da 7.10.1 + 73 da 7110; nenhum removido). `Tools\Export-RelatorioTestes.ps1`: 42 relatórios, 3218 casos, 0 falha. `Tools\Test-Pacote.ps1 -VerificarResultados` na fonte: 606 verificações, 0 falha.

Antes do gate oficial, os gates de trabalho nos dois motores mostraram as regressões tratadas na seção 5 (todas de teste de forma/versão ou de pureza/camada, nenhuma de comportamento das regras).

| Suíte | PowerShell 7 | Windows PowerShell 5.1 |
|---|---|---|
| Revisao7110 | 73/73 | 73/73 |
| Revisao7101 | 31/31 | 31/31 |
| Revisao7100 | 69/69 | 69/69 |
| Revisao791 | 28/28 | 28/28 |
| Revisao790 | 99/99 | 99/99 |
| Revisao780 | 65/65 | 65/65 |
| Revisao770 | 21/21 | 21/21 |
| Revisao760 | 57/57 | 57/57 |
| Revisao750 | 79/79 | 79/79 |
| RevisaoRc8 | 29/29 | 29/29 |
| RevisaoRc7 | 18/18 | 18/18 |
| RevisaoRc6 | 82/82 | 82/82 |
| RevisaoRc5 | 27/27 | 27/27 |
| QA | 67/67 | 67/67 |
| AnaliseRc3 | 70/70 | 70/70 |
| Painel | 91/91 | 91/91 |
| TelaAleatoria | 18/18 | 18/18 |
| Regressao | 120/120 | 120/120 |
| Logica | 175/175 | 175/175 |
| Invoke-Tests | 374/374 | 374/374 |
| Test-Launcher | 16/16 | 16/16 |
| **Total** | **1609/1609** | **1609/1609** |

## 7. Controle negativo (a suíte nova contra o código da 7.10.1)

A suíte nova, grupos de comportamento (Q1–Q7, R, P; V e A conferem o release), contra o código da 7.10.1 (`77B849052C12…E025`), com o resultado em `Tests\Resultados\controle-negativo-7101-Invoke-TestesRevisao7110-<motor>.json`:

- **Core 7.6.6**: 39 de 59 casos REPROVAM — todas as 34 reproduções e os 5 contratos (Q2.8, Q3.8, Q5.4, Q6.5, P7); passam os 20 controles: Q1.3, Q2.7, Q3.5, Q4.3, Q7.3 (Positivo), Q4.4 (Contrato: o executor de conta continua o mesmo) e Q1.4, Q1.8, Q2.4, Q3.4, Q3.6, Q5.2, Q5.3, Q5.5, Q6.3, R3, R6, R9, P2, P5 (Regressao).
- **Desktop 5.1.26100.9549**: o mesmo — 39 reprovam, os mesmos 20 passam.

Antes de qualquer correção, a primeira execução da suíte sobre a cópia ainda igual à 7.10.1 deu o mesmo quadro no PowerShell 7 (39 reprovações, 20 aprovações; registro na pasta de evidências).

## 8. Medições (antes × depois)

Ferramenta `Tools\Measure-Desempenho.ps1` da 7.11.0 nos DOIS lados (a mudança Q7 só valida os
argumentos e a identidade do pacote: fixtura, travas e o que é cronometrado são os da 7.10.1).
AD, perfis, contas e processos SIMULADOS: custo LOCAL do processo, não de rede. Máquina:
13th Gen Intel(R) Core(TM) i7-13650HX, 20 processadores lógicos, Microsoft Windows NT 10.0.26300.0; motores: PowerShell Core 7.6.6 e Windows PowerShell Desktop 5.1.26100.9549. Cada medida: 1 aquecimento + 5 repetições (fluxos: 3); valores em ms = mediana
(desvio-padrão). Memória = variação do heap gerenciado depois de uma execução (aproximada).

**Método — mudou nesta rodada, e por quê.** Até a 7.10.1 cada versão era medida numa execução
inteira da ferramenta, uma depois da outra (≈10 min no PowerShell 7, ≈30 min no 5.1). Nesta
rodada isso produziu diferenças que NÃO se reproduzem: duas rodadas sequenciais (a primeira
ainda sem as otimizações abaixo) deram o fluxo com efeitos fictícios do PowerShell 7 de +19% a
+40% mais lento; repetido de forma controlada — só esse cenário, alternando as versões no mesmo
intervalo — deu, com 100 alvos, 1 063 e 1 175 ms (7.10.1) × 1 061 e 1 034 ms (7.11.0) e, com 1000
alvos, 22 959 e 21 227 ms × 22 982 e 23 358 ms; em sequência com os quatro cenários e 100 alvos,
870 e 790 ms × 823 e 810 ms. A diferença grande vinha da deriva da máquina entre execuções
longas, não do código. Por isso a medição publicada é **intercalada**: cada combinação
cenário × quantidade foi medida para as duas versões uma logo depois da outra, alternando quem
vai primeiro; o arquivo de cada versão em `Tests\Medidas` é a união das 16 medições dela (campo
`Composicao`), e as 64 saídas brutas da ferramenta, as duas rodadas sequenciais e os
experimentos ficam na pasta de evidências, ao lado do ZIP.

**Otimizado antes da medição publicada** (a primeira rodada sequencial mostrou o relatório de
10% a 89% mais lento, sobretudo no 5.1), sem mudar nenhum resultado: a projeção central sem
scriptblocks internos; a `Projecao` por alvo no snapshot só para alvo executado (a do alvo só
avaliado é `null`: natureza leitura, grupo pelo estado — no JSON o acréscimo caiu de ≈9% para
≈5–7%); contadores, natureza do plano e resumo de efeitos sem projetar alvo não executado;
o HTML com UMA projeção por linha (a do snapshot); o filtro do alvo da integridade com o caminho
aparado uma vez por entrada (mesma comparação). Nenhum dado relido foi trocado por cache.

Medições publicadas (`Tests\Medidas`), cada arquivo com a composição registrada:

- antes ps7: código `77B849052C12008A6743915245CDF28E08E0034284699A972B3B7A172A84E025` (versão 7.10.1), PowerShell Core 7.6.6, 2026-10-09T04:01:50 UTC
- depois ps7: código `C8B69A0C17B14DF98C5814ED5C5190E4305B3F6DBF1687EA6B107C379425816B` (versão 7.11.0), PowerShell Core 7.6.6, 2026-10-09T04:01:55 UTC

**PowerShell 7 — cenário Misto** (antes 7.10.1 → depois 7.11.0)

| Alvos | Inventário | Avaliação | Modelo | Tela | Redesenho | Relatório | JSON | HTML |
|---|---|---|---|---|---|---|---|---|
| 10 | 3,1 (0,6) → 3,8 (2,8) | 80,4 (9,8) → 92,1 (18,4) | 2,3 (0,6) → 2,1 (0,5) | 22,6 (2,3) → 26,8 (6,4) | 11,4 (1,5) → 14,2 (3,5) | 101 (15,9) → 128 (12,5) | 31 KB → 33 KB | 19 KB → 21 KB |
| 100 | 24,6 (3,7) → 18,1 (8,4) | 564 (74,6) → 559 (31,5) | 18,8 (3,1) → 18,5 (3,2) | 107 (16,0) → 98,3 (15,2) | 17,4 (1,5) → 25,0 (3,8) | 494 (149) → 434 (130) | 246 KB → 260 KB | 87 KB → 91 KB |
| 600 | 116 (17,2) → 163 (13,6) | 1133 (105) → 1310 (187) | 104 (2,4) → 134 (16,9) | 148 (6,0) → 187 (12,7) | 10,4 (0,8) → 11,0 (0,8) | 1567 (44,2) → 1887 (9,3) | 1438 KB → 1518 KB | 465 KB → 479 KB |
| 1000 | 169 (20,6) → 127 (16,5) | 1928 (144) → 1965 (71,9) | 288 (38,3) → 254 (24,7) | 273 (18,1) → 276 (17,1) | 15,8 (1,0) → 16,8 (1,4) | 2717 (72,5) → 2952 (264) | 2391 KB → 2524 KB | 768 KB → 789 KB |

**PowerShell 7 — cenário Bloqueados**

| Alvos | Inventário | Avaliação | Modelo | Tela | Redesenho |
|---|---|---|---|---|---|
| 10 | 5,1 (0,4) → 3,5 (0,8) | 69,2 (17,9) → 38,7 (16,7) | 4,4 (2,2) → 1,7 (0,7) | 30,6 (8,8) → 24,4 (3,3) | 12,0 (1,3) → 11,7 (1,7) |
| 100 | 16,7 (1,5) → 17,4 (1,5) | 277 (9,7) → 315 (11,0) | 12,1 (2,0) → 11,2 (6,2) | 163 (17,4) → 151 (20,9) | 15,7 (2,3) → 14,1 (1,2) |
| 600 | 147 (23,4) → 98,6 (4,3) | 812 (260) → 772 (321) | 30,2 (4,2) → 20,9 (1,9) | 340 (62,9) → 317 (16,0) | 8,0 (0,6) → 6,9 (0,2) |
| 1000 | 162 (8,2) → 176 (5,8) | 1102 (95,1) → 1097 (121) | 39,1 (1,6) → 41,7 (2,3) | 440 (13,7) → 453 (13,9) | 8,8 (0,4) → 8,9 (0,8) |

**PowerShell 7 — fluxos completos** (avaliação + seletor + plano + revalidação por alvo + efeito/simulação + pós-condição)

| Alvos | Simulação: fluxo | Simulação: relatório | Efeitos fictícios: fluxo | Efeitos fictícios: relatório | JSON (efeitos) |
|---|---|---|---|---|---|
| 10 | 186 (7,7) → 173 (3,8) | 110 (7,0) → 117 (7,5) | 184 (28,3) → 174 (3,1) | 121 (8,1) → 113 (6,0) | 37 KB → 39 KB |
| 100 | 1385 (321) → 1308 (375) | 335 (24,5) → 356 (28,5) | 1387 (320) → 1513 (509) | 330 (28,0) → 390 (13,6) | 291 KB → 305 KB |
| 600 | 6347 (130) → 6437 (222) | 1850 (72,8) → 1984 (88,8) | 7721 (294) → 7613 (188) | 1916 (42,7) → 2064 (80,9) | 1703 KB → 1783 KB |
| 1000 | 14938 (904) → 15227 (936) | 3142 (80,2) → 3544 (65,1) | 20048 (946) → 19453 (772) | 3486 (81,3) → 3594 (129) | 2832 KB → 2965 KB |
- antes ps51: código `77B849052C12008A6743915245CDF28E08E0034284699A972B3B7A172A84E025` (versão 7.10.1), PowerShell Desktop 5.1.26100.9549, 2026-10-09T04:20:45 UTC
- depois ps51: código `C8B69A0C17B14DF98C5814ED5C5190E4305B3F6DBF1687EA6B107C379425816B` (versão 7.11.0), PowerShell Desktop 5.1.26100.9549, 2026-10-09T04:20:51 UTC

**Windows PowerShell 5.1 — cenário Misto** (antes 7.10.1 → depois 7.11.0)

| Alvos | Inventário | Avaliação | Modelo | Tela | Redesenho | Relatório | JSON | HTML |
|---|---|---|---|---|---|---|---|---|
| 10 | 6,5 (1,7) → 9,3 (4,1) | 108 (12,4) → 108 (17,3) | 3,3 (5,0) → 3,6 (4,4) | 39,7 (5,1) → 39,6 (5,1) | 20,9 (1,3) → 20,2 (1,3) | 165 (10,9) → 181 (9,7) | 67 KB → 71 KB | 19 KB → 21 KB |
| 100 | 31,1 (0,9) → 31,7 (1,9) | 691 (9,9) → 658 (37,7) | 23,1 (4,2) → 19,0 (6,6) | 188 (49,3) → 168 (9,1) | 31,3 (1,3) → 31,1 (2,9) | 1242 (55,5) → 1298 (20,0) | 539 KB → 577 KB | 87 KB → 91 KB |
| 600 | 209 (25,2) → 194 (4,0) | 4275 (43,4) → 4111 (126) | 248 (2,1) → 235 (9,5) | 828 (14,4) → 817 (18,6) | 48,7 (0,7) → 47,7 (2,8) | 6834 (121) → 7396 (98,1) | 3162 KB → 3386 KB | 465 KB → 479 KB |
| 1000 | 334 (3,2) → 327 (4,5) | 6965 (117) → 7245 (152) | 556 (31,2) → 571 (37,2) | 1373 (10,4) → 1340 (86,5) | 61,9 (1,6) → 60,3 (3,6) | 11564 (184) → 12798 (154) | 5261 KB → 5633 KB | 768 KB → 789 KB |

**Windows PowerShell 5.1 — cenário Bloqueados**

| Alvos | Inventário | Avaliação | Modelo | Tela | Redesenho |
|---|---|---|---|---|---|
| 10 | 4,2 (1,5) → 4,5 (1,2) | 54,7 (30,1) → 66,2 (28,1) | 3,5 (4,0) → 5,3 (3,2) | 55,4 (4,6) → 56,2 (4,0) | 23,5 (0,5) → 23,6 (1,3) |
| 100 | 31,9 (0,7) → 32,9 (3,1) | 397 (4,1) → 400 (9,3) | 14,4 (0,9) → 14,2 (0,6) | 301 (7,6) → 316 (10,9) | 24,2 (0,6) → 24,9 (2,4) |
| 600 | 195 (1,5) → 198 (1,9) | 2482 (60,9) → 2520 (55,0) | 81,6 (3,1) → 83,1 (9,0) | 1738 (21,5) → 1699 (24,8) | 32,0 (0,6) → 32,4 (0,8) |
| 1000 | 327 (2,5) → 330 (4,8) | 4237 (70,4) → 4449 (92,5) | 142 (9,1) → 144 (2,7) | 2946 (53,5) → 2894 (58,6) | 37,7 (1,1) → 37,7 (0,6) |

**Windows PowerShell 5.1 — fluxos completos** (avaliação + seletor + plano + revalidação por alvo + efeito/simulação + pós-condição)

| Alvos | Simulação: fluxo | Simulação: relatório | Efeitos fictícios: fluxo | Efeitos fictícios: relatório | JSON (efeitos) |
|---|---|---|---|---|---|
| 10 | 317 (4,6) → 392 (38,7) | 197 (10,4) → 220 (16,4) | 316 (7,1) → 364 (21,5) | 209 (12,4) → 218 (10,2) | 85 KB → 90 KB |
| 100 | 2473 (6,8) → 2570 (49,6) | 1384 (39,9) → 1485 (49,9) | 2654 (19,1) → 2737 (38,4) | 1460 (27,9) → 1567 (11,0) | 702 KB → 740 KB |
| 600 | 20427 (252) → 20242 (184) | 8328 (155) → 9037 (110) | 22666 (59,1) → 23221 (408) | 8907 (98,0) → 9540 (191) | 4127 KB → 4351 KB |
| 1000 | 40525 (406) → 41174 (963) | 14416 (274) → 15375 (122) | 47113 (628) → 49486 (950) | 15070 (304) → 16254 (141) | 6868 KB → 7240 KB |

**Leitura.** Comparando cada medida de 50 ms ou mais (40 no PowerShell 7, 44 no 5.1), a
diferença típica (mediana do |antes − depois|) é de **7,2%** no PowerShell 7 e **4,0%** no 5.1.
No intercalado cada combinação roda num processo próprio, o que deixa os pontos pequenos do
PowerShell 7 ruidosos nos dois sentidos (ex.: inventário Misto 600 +40% e Misto 1000 −25%, com o
mesmo código de inventário; avaliação Bloqueados 10 −44%). O que se repete e tem faixas
separadas:

- **Fluxos completos com 100 a 1000 alvos: sem perda relevante.** 1000 alvos: simulação
  14 938 → 15 227 ms (+1,9%) e efeitos fictícios 20 048 → 19 453 ms (−3,0%) no PowerShell 7;
  40 525 → 41 174 ms (+1,6%) e 47 113 → 49 486 ms (**+5,0%**, faixas separadas) no 5.1 — o custo
  das releituras novas (fotografia do perfil comparada na revalidação e no executor, tipo de
  réplica, associação desconhecida) é de poucos milissegundos por alvo. Com 10 alvos, o 5.1 fica
  +47 a +75 ms (custo fixo), o PowerShell 7 não.
- **Relatório (snapshot + JSON + HTML): +4% a +12% no 5.1 e, no PowerShell 7, +3% a +20% em 9
  dos 12 pontos (os outros três: −12%, −7% e +27%)**, proporcional ao que ele passou a carregar: `Metricas.Efeitos`, a `Projecao`
  dos alvos executados e o resumo "Efeitos desta execução" no HTML. O JSON cresceu 4–7% (Misto
  1000: 2 391 → 2 524 KB no PowerShell 7; 5 261 → 5 633 KB no 5.1) e o HTML ≈3% (768 → 789 KB).
- **Avaliação, modelo, tela e redesenho: sem mudança atribuível** (diferenças pequenas, nos dois
  sentidos, dentro da dispersão).

Conclusão: nenhum ganho de desempenho a declarar; o custo novo é o do relatório mais completo
(até ≈+1,2 s com 1000 alvos no 5.1) e, no fluxo com efeitos do 5.1, ≈+5% — o preço das
releituras de segurança, que NÃO foram trocadas por cache. Medições de custo LOCAL com dublês,
não de latência de rede ou de frota.

## 9. Pacote

O ZIP é gerado SÓ por `Tools\New-Pacote.ps1` (transacional): `Test-Pacote` na fonte →
montagem com o módulo EMPACOTADO (`New-BundleModulo`: 39 regiões, cada uma com o SHA-256 do
arquivo de origem) → `Test-Pacote` no pacote montado → as 21 suítes do gate NO PACOTE, no
Windows PowerShell 5.1 e no PowerShell 7 (resultados em `Tests\Resultados` do pacote, NUnit e
JUnit consolidados) → `SHA256SUMS.txt` → `Test-Pacote -VerificarManifesto` e
`-VerificarResultados` → ZIP → reextração com conferência de cada hash e do gate na cópia
extraída. Depois disso as 21 suítes são rodadas DE NOVO sobre uma cópia reextraída do ZIP, nos
dois motores.

Módulo empacotado: 39 regiões em um `.psm1` de 1 106 KB, SHA-256
`FEB61E9DB7AE1ADAE76786A34D3729A87AE55E1010B5F7E0EFAA260AD3A09657`; código do pacote (entrada +
manifesto + módulo empacotado) `A8105F14369F91203440B44624227BDDCD7051C5D2463636E25F1CA9F0C2D36A`;
código da fonte modular (o do gate na fonte e das medições)
`C8B69A0C17B14DF98C5814ED5C5190E4305B3F6DBF1687EA6B107C379425816B`. Sem assinatura Authenticode.
Número de arquivos, tamanho e SHA-256 do ZIP: no `.sha256.txt` ao lado dele (o ZIP não pode
conter o próprio hash).

O SHA-256 do ZIP não pode estar dentro dele: fica em `Manutencao-Windows-v7.11.0.zip.sha256.txt`,
ao lado do ZIP, junto com o SHA-256 do código do pacote (entrada + manifesto + módulo
empacotado). As medições de `Tests\Medidas` (seção 8) foram feitas sobre a FONTE modular da
7.11.0; o caso 7100 F5.3 confere, também no pacote, que o módulo medido é o entregue (o corpo
de cada região, recalculado, igual ao arquivo de origem medido). As evidências que NÃO vão no
ZIP (reprodução antes da correção, saídas das sondas do QA sobre a cópia sem correção,
primeira rodada de medição, relatórios fictícios) ficam em
`Manutencao-Windows-v7.11.0-evidencias\`, ao lado do ZIP.

## 10. Pendências conhecidas

- ProfileList com subchave legítima sem `ProfileImagePath` bloqueia todos os perfis da
  máquina enquanto existir (fail-closed escolhido; conferir em laboratório se ocorre em
  instalações reais — AD2).
- "Ausente (efeito não confirmado)" não muda o status do módulo (CONCLUÍDO, como o "Já
  ausente"); o relatório marca atenção. Se a operação preferir PARCIAL/código 4 nesse
  caso, é uma decisão de política a registrar numa próxima versão.
- Rótulo de ação desconhecido (que nenhum executor atual produz) passa a "atenção" e
  natureza Real; antes caía em "avaliado"/Leitura.
- A janela entre as três fontes do inventário e o efeito continua mínima, não zero (sem
  leitura atômica entre provedor de perfis, Registro e disco).

## 11. NÃO TESTADO e limites

- **Windows real, AD real, RODC real, ACL de Registro real, perfis reais, backup real,
  console real (IME, EOF por `Ctrl+Z`), navegadores e impressão reais**: NÃO TESTADOS.
  Roteiro: `Tests/TESTES-MANUAIS.md`, seção AD (AD1–AD13), além de AB e AC.
- As medições são de custo LOCAL do processo com dublês (respostas instantâneas), não de
  latência de rede ou de frota.
- O pacote não tem assinatura Authenticode.
