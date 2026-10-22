# CHANGELOG — v7.9.0 → v7.10.0 (correções do QA da 7.9.0, resultado por etapa, painel e relatório final)

> **NÃO homologada em Windows real nem em Active Directory real.** Tudo abaixo foi
> verificado com parser, dublês e espiões (AD, réplicas, RODC, perfis, contas,
> processos, Registro, relógio e rede FICTÍCIOS). Nenhum DC foi consultado, nenhum
> perfil ou conta real foi removido, nenhuma elevação real, nada foi enviado para fora.
> Console real, navegadores, impressão, AD/RODC/replicação, backup/restauração e
> nuvem/EFS reais NÃO são homologados por dublês, hashes ou capturas: o roteiro está em
> `Tests/TESTES-MANUAIS.md`, seção **AB** (e as seções Z e AA, que continuam pendentes).

Base: `Manutencao-Windows-v7.9.0.zip` (SHA-256
`D30D9CB02EDF3EC439BEE95D3F2A33B5143882AF5E1915D96BC9FC42FF97B94E`). O ZIP e a pasta da
7.9.0 não foram alterados. A **7.9.1** (divisão das seções 2, 10, 14 e 20 por
responsabilidade, `CHANGELOG-v7.9.1.md`) foi uma **etapa interna sem pacote**: a 7.10.0
nasceu de uma cópia dela e a incorpora. A paridade de código é medida contra a 7.9.0.

Origem do pedido: `Prompt-Claude-Code-v7.9.0.xml` (propósito
`correcoes_QA_refatoracao_painel_relatorio`), com a análise `Analise-QA-v7.9.0.md`, o
relatório `Relatorio-QA-v7.9.0.html` e a proposta `Proposta-painel-principal-v7.9.0.html`
(usada só como referência de organização). Os anexos foram tratados como dados a
conferir; as sondas do QA foram reexecutadas contra a 7.10.0 (seção 10).

## 0. Pedido × entrega × evidência

| Pedido (XML) | Entrega | Evidência |
|---|---|---|
| F1 — revalidação reaplica o contrato de integridade com dados atuais; aborta com etapa/motivo; janela declarada | `Get-IntegridadeAlvoInventario` (puro) + `Get-IntegridadeAlvoAtual` (relê as três fontes) chamados na revalidação da seleção; `[INVENTARIO_AMBIGUO]` no contrato comum | 7100 F1.1–F1.8 (F1.2–F1.7 reprovam na 7.9.0) |
| F2 — prova positiva × negativa; cobertura de réplicas graváveis; RODC, divergência, falha, limite, multidomínio, SIDHistory, prova antiga ⇒ Indeterminado; privilégio nunca dispensado; revalidação sem cache | `Get-AvaliacaoPresencaAD` (`-Buscas`, `-MaxDCsProva`, Esperados/Respondentes/Falhas/Justificativa) e `Get-EvidenciaPresencaAD` (todas as graváveis, PDC primeiro, RODC fora, teto 16) | 7100 F2.1–F2.10; 790 S1/S4.11/R2.8 atualizados |
| F3 — resultado tipado por alvo/etapa; conclusão × efeito; parcial com quantidades; DTO + invólucro booleano; nada inferido de contadores | `10h-Resultado-Exclusao` (DTO), executor com `-Resultado`, `Get-DesfechoAlvoExclusao`, `Set-StatusModulo -Efeito/-EfeitosConfirmados/-EfeitosNaoRealizados` | 7100 F3.1–F3.7, R2, R3 |
| F4 — parser único com TryParse, limites, validação antes de expandir, mensagem, seleção/página mantidas | `ConvertFrom-TextoSelecao`; `Expand-Selecao`/`Expand-ComandoSelecao` como invólucros; `D n` sem `[int]` | 7100 F4.1–F4.6 |
| F5 — fixturas corrigidas; travas antes do cronômetro; cenários separados; 10/100/600/1000; aquecimento, repetições, mediana/dispersão, hashes, ambiente, tamanhos, memória | `Tools\Measure-Desempenho.ps1` reescrita (`Test-InvariantesMedida`, `-Defeito`, `-SomenteInvariantes`, identidade do módulo por arquivo) | 7100 F5.1–F5.4; seção 5 |
| F6 — Conta da sessão / Conta de execução / Autoridade da sessão / Domínio da máquina; nada inferido; "Avaliação disponível; remoção bloqueada" × sem acesso | `Get-ModeloIdentidade`, `Get-ModeloContextoIdentidade`, `Get-ModeloMenuTecnico` | 7100 F6.1–F6.5, P1–P3 |
| Refatoração incremental (executor, configuração, renderização, DTO, cache, laços, duplicação do relatório) | seção 2 | 7100 C1–C2, V1–V4; 791 D1–D5 |
| Painel principal | seção 3 | 7100 P1–P7; suítes de tela antigas |
| Relatório HTML final | seção 4 | 7100 R1–R8; 780 A12/A13 |
| Matriz A01–A20 | seção 6 | idem |
| Regressões falhando antes da correção; controle passa | seção 9 (controle negativo) | 44 de 51 casos reprovam na 7.9.0 |
| Medir só cenário validado; antes/depois | seção 5 | `Tests\Medidas` |
| Configuração/esquema/ajuda/README/changelog, contrato de casos | `config.schema.json` regenerado, README 0.7100, `contrato-suites.json`, este arquivo | 7100 A1–A8 |
| Nova versão, fonte/bundle/ZIP, gates no bundle reextraído | seção 12 | `Tools\New-Pacote.ps1` |
| Sondas, exemplos fictícios, roteiro de laboratório | seções 10–11; `TESTES-MANUAIS` AB | — |

## 1. Correções dos achados

### F1 — revalidação com a integridade do inventário atual (P1)

**Problema (7.9.0).** A revalidação no instante da remoção conferia SID, caminho e
proteções, mas não reaplicava o contrato de integridade do inventário: uma chave
ProfileList `.bak` nova, outro SID apontando para o mesmo caminho ou uma fonte lida em
parte depois da avaliação não impediam a remoção.

**Correção.** O contrato de integridade é UM só (`Merge-InventarioPerfis`): a avaliação o
aplica ao inventário inteiro; a revalidação o reaplica ao alvo com as três fontes relidas
naquele instante (`Get-IntegridadeAlvoAtual`: Win32_UserProfile completo, ProfileList com
`.bak`, pastas da raiz). `Get-IntegridadeAlvoInventario` filtra as entradas que podem
decidir o estado do alvo (mesmo SID, inclusive `.bak`, ou mesmo caminho canônico) e roda o
MESMO Merge sobre elas — o veredito é o do inventário inteiro (provado em 300 inventários
sorteados, F1.7). Novo motivo no contrato: SID com mais de um perfil no provedor ⇒
`[INVENTARIO_AMBIGUO]`. Fonte indisponível ou parcial ⇒ não íntegro. O aborto sai como
`ABORTADO [INVENTARIO]: …` no log e como revalidação **Reprovada** com o motivo no resultado
do alvo; zero remoções.

**Limite declarado (sem atomicidade falsa).** As três fontes são APIs independentes
(provedor de perfis, Registro, disco): não há leitura atômica entre elas. A janela entre
esta verificação e o efeito é a menor possível (é a última antes do efeito), não zero.

### F2 — ausência no AD só com prova completa (P1)

**Problema (7.9.0).** A prova de ausência consultava só o PDC: PDC vazio e outra réplica com
o objeto davam "fora do AD"; PDC sem resposta com fallback para RODC vazio também.

**Correção.** Prova POSITIVA: objeto com o objectSid em QUALQUER réplica ⇒ Presente (a
divergência fica registrada). Prova NEGATIVA: ausência só quando TODAS as réplicas
GRAVÁVEIS da topologia (PDC primeiro, RODC fora, no máximo `$Script:MaxDCsProvaAusenciaAD`
= 16) responderam com sucesso e sem o objeto. Qualquer falha, tempo-limite, só RODC,
réplicas além do teto (`PRESENCA_COBERTURA_LIMITE`), floresta com mais de um domínio,
sIDHistory, prova mais antiga que a idade máxima ou consulta parcial ⇒ **Indeterminado**
(perfil preservado). A saída registra Esperados, Respondentes, Falhas, Fonte, Cobertura,
Idade e Justificativa. A busca de cada réplica é feita só até achar o objeto; o cache da
rodada guarda só prova POSITIVA; a revalidação refaz a consulta (sem cache). O ramo de
364 dias continua independente da presença no AD, mas o privilégio é sempre verificado
— nunca dispensado por uma "ausência" que não foi comprovada (F2.8).

### F3 — resultado tipado por alvo e etapa (P2)

**Problema (7.9.0).** O desfecho de cada alvo era deduzido do retorno booleano e de
contadores globais; uma exceção antes da revalidação podia aparecer como aprovada; um
removido + um abortado aparecia como "NÃO realizado".

**Correção.** `New-ResultadoExclusaoAlvo` cria o resultado do alvo (Revalidacao, Backup,
Efeito, PosCondicao — cada uma com estado e motivos; `EtapaAtual`; `Acao`; `Erro`). O
executor (`Remove-UserProfileControlled`, `Remove-ContaLocalSemPerfil`) recebe a hashtable
`-Resultado` e a preenche à medida que avança; exceção marca a etapa em andamento como
**Erro** e é relançada; etapa que não começou continua **NaoIniciada**; falha depois da
revalidação aprovada mantém a revalidação **Aprovada**. O retorno continua `[bool]`
(compatibilidade); o chamador compara `-eq $true` e nunca converte o DTO em booleano.
`Get-DesfechoAlvoExclusao` decide a ação do alvo pelo resultado tipado e pela pós-condição
independente; executor sem resultado tipado ⇒ revalidação `NaoRegistrada` (nada é
inferido). O módulo separa **Conclusao** (Completa/Parcial/Falha) de **Efeito**
(Nenhum/Parcial/Confirmado) com as quantidades; o campo legado `Realizado` continua com o
sentido de antes (documentado em `Set-StatusModulo`). Console, JSON e HTML mostram
"PARCIAL: n efeito(s) confirmado(s), m não realizado(s)".

### F4 — parser único da seleção (P2)

**Problema (7.9.0).** Três analisadores diferentes; `[int]` direto estourava com números
grandes; `Expand-ComandoSelecao` percorria a faixa digitada inteira ("1-2000000000" ⇒ dois
bilhões de voltas); `D 99999999999999999999` derrubava o seletor.

**Correção.** `ConvertFrom-TextoSelecao` (puro): até 256 caracteres e 64 partes; números só
com dígitos e no máximo 18 (acima disso, maior que qualquer lista), sem conversão perigosa;
faixa INTERSECTADA com 1..N antes de expandir (o laço nunca passa do universo); faixa
recortada ou fora gera aviso; invertida aceita ou recusada por opção; parte inválida anula
a entrada com `-TudoOuNada`; repetidos uma vez. Devolve {Numeros, Valido, Mensagem,
Avisos}. O seletor mostra "Entrada não aplicada: … Seleção e página mantidas." e
"[x] não existe (1–N)."

### F5 — benchmark válido (P2)

**Problema (7.9.0).** O benchmark publicado media um cenário BLOQUEADO (`Elegiveis = 0` em
todos os resultados): relógio de parede da fixtura não fixado (a referência acusava salto)
e leitura de grupos dublada sem objectSid/tokenGroups (privilégio indeterminado). Os
números e percentuais publicados não valem — foram movidos para
`Tests\Medidas\v7.9.0-invalidas` com um LEIA-ME.

**Correção (só nas fixturas e na ferramenta; nenhuma proteção do produto mudou).** Relógio
de parede = âncora da evidência; tokenGroups do mesmo objeto sem grupo protegido; duas
réplicas graváveis. Quatro cenários: **Misto** (ramo 364 presente e ausente, 300 dias
presente preservado, 300 dias ausente nas duas réplicas no ramo 270, conta local de 280
dias, recentes, perfil carregado, administrador omitido), **Bloqueados**, **Simulacao**
(fluxo inteiro) e **EfeitosFicticios** (fluxo inteiro com `EXCLUIR n` e espiões).
`Test-InvariantesMedida` confere ANTES do cronômetro: referência vigente, inventário,
quantidades por ramo/estado, indeterminados = 0, pré-seleção, mudança real ao desmarcar,
consultas ao AD só (e sempre) para quem precisa, e nos fluxos simulados/removidos =
selecionados, zero conta removida, zero processo encerrado, zero backup/nativo. Qualquer
divergência ⇒ código 3 e nenhum tempo publicado. `-Defeito RelogioIncoerente|
PrivilegioIndeterminado` reproduz as fixturas da 7.9.0 e prova a trava (F5.2).

### F6 — identidades e disponibilidade (P3)

**Problema (7.9.0).** O painel rotulava a autoridade (`EMPRESA`) como "Conta da sessão",
embora a conta completa estivesse na linha de cima; nas opções 5 e 13 "[BLOQUEADO] só
avaliação" parecia a opção inteira inacessível.

**Correção.** **Conta da sessão:** identidade completa da sessão (WTS) — "Conta (sessão e
execução)" quando é a mesma; **Conta de execução:** token do processo; **Autoridade da
sessão:** domínio de logon como a sessão informou (conta local, Entra, sessão 0 e falha
explícitos); **Domínio da máquina:** ingresso coletado. Nada vem do DNS da máquina nem de
variáveis de ambiente (F6.2). Opções 5/13 sem autorização: **[SÓ AVALIAÇÃO] Avaliação
disponível; remoção bloqueada** + motivos (forma mínima "Remoção bloqueada (+N: ver 7)";
texto completo na opção 7); sem elevação: **[SEM ACESSO] Requer administrador** (o menu
oferece o UAC). O executor e o `EXCLUIR <n>` continuam com todas as travas.

## 2. Refatoração incremental

| Item | Antes (7.9.0) | Depois (7.10.0) |
|---|---|---|
| `Remove-UserProfileControlled` | 261 linhas: coleta, autorização, processos, backup, mecanismo, conta, pós-condição e auditoria juntos | 192 linhas que orquestram; etapas em `10g-Executor-Etapas` (`Resolve-ProcessosAlvoExclusao` 41, `Remove-ContaLocalDoAlvo` 45, `Invoke-RemocaoPerfilMecanismo` 36, `Test-PosCondicaoExclusaoPerfil` 32); DTO em `10h-Resultado-Exclusao` |
| `Import-AppConfig` | 263 linhas | 70 linhas que orquestram: `Read-ArquivoConfigJson` (16), `ConvertFrom-ValorConfig` (162, uma chave), `Resolve-AliasLogConfig` (22), `Get-AvisosFormatoConfig` (25); mesmas mensagens, ordem e resultado da 7.9.0 em 30 configurações × 2 modos, mais o arquivo inexistente (C1) |
| Renderização | detalhes da opção 7 dentro dos renderizadores da tela principal (14c: 610 linhas) | `14g-Tela-Detalhes` (tela própria); 14c com 499 linhas |
| Contexto/DTO | estado global + inferência por contadores | resultado tipado passado por referência; desfecho por função pura |
| Cache do AD | busca e topologia da rodada | só prova POSITIVA e topologia completa na rodada; revalidação sem cache |
| Laços | — | filtro da integridade (F1) em laço com a comparação em linha: o fluxo de 600 alvos caiu de 28,3 s para 8,2 s (medição de controle, PS7) — justificado pelo benchmark válido (seção 5) |
| Paralelismo | coleta paralela da 7.6 | nenhum paralelismo novo: as etapas acrescentadas (integridade, réplicas) são sequenciais por segurança (a prova precisa de todas as respostas da MESMA rodada) |
| Duplicação no relatório | cada alvo da seleção em `HistoricoPoliticas` e em `Selecao` (e duas vezes no HTML) | esquema 4: o plano da seleção traz `DetalheAlvos = 'Selecao'` e não repete o resultado tipado; o HTML lista cada alvo da seleção uma vez (filtros valem para as duas tabelas); campos legados mantidos |

Funções: 404 → 424 (20 novas, nenhuma removida; 40 alteradas pela 7.10 + 1 pela 7.9.1, todas
declaradas com motivo em `Tests\Alteracoes-Declaradas.ps1`). Arquivos do módulo: 36 → 39.
Constantes alteradas: `$Script:Versao`, `$Script:EsquemaSnapshot` (3 → 4), `$Script:FuncoesPurasTela`;
nova: `$Script:MaxDCsProvaAusenciaAD`. O snapshot canônico destacado, as máscaras e o opt-in
da telemetria e a importação sem efeito continuam como na 7.9.0 (suítes 780/790).

## 3. Painel principal

- Título: "Manutenção Windows 7.10" à esquerda; "v7.10.0 · Interface técnica · <modo>" à
  direita (Interativo, Simulação — também quando a simulação é ligada na sessão —,
  Corporativo, Auditoria). Segunda linha: Windows · computador · IP · privilégio.
- Identidade e contexto conforme F6. A partir de 100 colunas os rótulos completos quebram
  em linhas em vez de encolher; em 80 colunas, "Máquina:"/"Autoridade:".
- Segurança em três campos (TPM, Secure Boot, certificados UEFI) com consulta, idade e
  validade, como na 7.9.0.
- Grupos estáveis de ações em duas colunas a partir de 100 colunas; uma coluna e paginação
  real em 80x25 com o prompt em cada página; números 0–14 preservados; "Perfis SEM BACKUP —
  seleção" nunca é cortado.
- Rodapé: "Relatório final: JSON + HTML ao sair · destino <pasta>" (ou "desligado (opção
  10, item 19)"); caminho completo na opção 7; o navegador nunca é aberto.
- Notas longas: o recuo encolhe quando o marcador não caberia (20 colunas); nenhuma linha
  passa da janela (TelaAleatoria T1 em 1 600 combinações).
- Temas, contraste, NO_COLOR e ASCII como na 7.8/7.9 (mesmas suítes); o redesenho não chama
  coletores (P6).

## 4. Relatório final (console, JSON e HTML)

- Mesmo snapshot nos três formatos (sem recoleta); publicações no envelope à parte
  (`Estado.Publicacoes`), nunca no snapshot fechado (R4).
- Configuração visível: opção 10, item 19 (JSON/HTML só nesta sessão, com o destino);
  `GerarRelatorioJson`/`GerarRelatorioHtml` e `-RelatorioJson`/`-RelatorioHtml` inalterados
  (padrão: desligados; Corporativo sempre gera o JSON). Nenhuma automação muda em silêncio.
- Topo: resultado, código de saída, motivos; efeito PARCIAL explícito; etapas com contagens
  e próximo passo; identidades separadas (sessão, execução, autoridade, domínio da
  máquina); regra, versão e referência UTC da seleção; reconciliação inventário → omitidos
  → bloqueados → elegíveis → pré-seleção → escolha final → removidos/simulados/abortados/
  falhas.
- Por alvo: SID/caminho, fonte/idade/cobertura da presença (réplicas), critério, escolha,
  autorização, **etapas tipadas** com os motivos de cada etapa, efeito, pós-condição e erro
  da etapa; realizado × simulado; perfil ≠ conta; backup dispensado explícito; tamanho
  processado ≠ espaço liberado.
- HTML local autocontido: CSP com o hash do único script (fixo, sem identidades), tudo
  escapado, filtros acessíveis (também na seleção), versão sem JavaScript, impressão com
  todos os alvos.
- Falha do JSON obrigatório mantém o contrato de código de saída; falha do HTML opcional
  mostra "FALHOU — motivo — destino <caminho>", preserva JSON e log e não repete a
  manutenção (R5). O console final mostra cada publicação com caminho completo e SHA-256.
- JSON esquema 4 (só acréscimos): `Identidade`; por alvo `Revalidacao`/`ResultadoExecucao`;
  `DetalheAlvos` no plano da seleção.

## 5. Benchmark (antes × depois)

Ferramenta `Tools\Measure-Desempenho.ps1` 7.10.0 nos DOIS lados (mesma fixtura, mesmas travas), AD/perfis/contas/processos SIMULADOS. Máquina: 13th Gen Intel(R) Core(TM) i7-13650HX, 20 processadores lógicos, Microsoft Windows NT 10.0.26300.0. Cada medida: 1 aquecimento + 5 repetições (fluxos: 3); valores em ms = mediana (desvio-padrão). Memória = variação do heap gerenciado depois de uma execução (aproximada).

- antes ps51: código `55BD4A64FFA6D99F6CF969B8D9DB14FA08876CF32142DC26053D6DFF3E0AC429` (versão 7.9.0), PowerShell Desktop 5.1.26100.9549, 2026-10-06T02:35:29 UTC
- antes ps7: código `55BD4A64FFA6D99F6CF969B8D9DB14FA08876CF32142DC26053D6DFF3E0AC429` (versão 7.9.0), PowerShell Core 7.6.6, 2026-10-06T01:39:39 UTC
- depois ps51: código `4C5125815DE888C85AA5683147C8F1C89FFDE0B12A76E6C700C1716574A2E697` (versão 7.10.0), PowerShell Desktop 5.1.26100.9549, 2026-10-06T02:12:25 UTC
- depois ps7: código `4C5125815DE888C85AA5683147C8F1C89FFDE0B12A76E6C700C1716574A2E697` (versão 7.10.0), PowerShell Core 7.6.6, 2026-10-06T01:32:54 UTC

**PowerShell 7 — cenário Misto** (antes 7.9.0 → depois 7.10.0)

| Alvos | Inventário | Avaliação | Modelo | Tela | Redesenho | Relatório | JSON | HTML |
|---|---|---|---|---|---|---|---|---|
| 10 | 2,3 (0,7) → 2,7 (0,6) | 58,7 (8,2) → 69,2 (8,7) | 1,9 (0,7) → 2,4 (0,5) | 17,8 (4,6) → 17,1 (5,3) | 10,6 (1,8) → 11,1 (2,8) | 86,2 (8,4) → 97,0 (6,8) | 28 KB → 31 KB | 22 KB → 19 KB |
| 100 | 18,2 (1,4) → 19,1 (2,0) | 394 (25,5) → 518 (44,8) | 19,9 (0,8) → 14,1 (1,0) | 82,7 (5,6) → 68,8 (5,6) | 16,5 (1,1) → 12,7 (1,6) | 442 (100) → 358 (38,6) | 214 KB → 246 KB | 123 KB → 87 KB |
| 600 | 38,3 (2,4) → 37,1 (1,0) | 899 (28,2) → 1154 (29,5) | 118 (2,9) → 113 (3,7) | 143 (3,5) → 145 (2,6) | 11,8 (0,7) → 11,1 (0,8) | 1411 (10,8) → 1546 (28,7) | 1246 KB → 1438 KB | 684 KB → 465 KB |
| 1000 | 62,6 (1,0) → 65,9 (1,1) | 1593 (62,1) → 2088 (24,3) | 293 (23,5) → 268 (4,6) | 258 (2,1) → 258 (17,0) | 16,2 (0,4) → 18,1 (0,3) | 2428 (49,2) → 2676 (53,1) | 2072 KB → 2391 KB | 1133 KB → 768 KB |

**PowerShell 7 — cenário Bloqueados**

| Alvos | Inventário | Avaliação | Modelo | Tela | Redesenho |
|---|---|---|---|---|---|
| 10 | 0,6 (0,0) → 0,6 (0,0) | 13,1 (2,8) → 13,4 (1,0) | 0,5 (0,0) → 0,6 (0,1) | 10,0 (0,2) → 9,6 (0,3) | 5,4 (1,4) → 5,7 (1,5) |
| 100 | 6,3 (1,8) → 7,0 (1,7) | 101 (2,7) → 114 (1,9) | 5,0 (1,6) → 5,3 (1,1) | 52,8 (1,1) → 55,2 (1,6) | 5,4 (1,8) → 6,1 (1,6) |
| 600 | 37,4 (1,9) → 38,5 (1,1) | 630 (24,3) → 736 (48,8) | 34,0 (0,4) → 26,3 (0,8) | 300 (1,4) → 305 (6,1) | 8,9 (0,0) → 8,7 (0,2) |
| 1000 | 64,8 (1,0) → 67,1 (0,9) | 1089 (59,2) → 1265 (68,2) | 72,8 (1,7) → 45,7 (1,5) | 534 (21,8) → 548 (20,3) | 10,9 (0,8) → 11,4 (0,8) |

**PowerShell 7 — fluxos completos** (avaliação + seletor + plano + revalidação por alvo + efeito/simulação + pós-condição)

| Alvos | Simulação: fluxo | Simulação: relatório | Efeitos fictícios: fluxo | Efeitos fictícios: relatório | JSON (efeitos) |
|---|---|---|---|---|---|
| 10 | 61,1 (1,8) → 85,3 (1,4) | 40,0 (0,8) → 48,7 (1,9) | 61,8 (1,6) → 90,7 (3,5) | 41,0 (1,1) → 49,9 (2,3) | 30 KB → 37 KB |
| 100 | 530 (11,6) → 743 (7,7) | 242 (5,8) → 336 (10,5) | 610 (7,2) → 848 (27,2) | 249 (2,1) → 343 (7,2) | 221 KB → 291 KB |
| 600 | 5071 (145) → 8165 (384) | 1434 (16,3) → 2168 (76,8) | 7283 (324) → 10281 (499) | 1611 (41,5) → 2293 (120) | 1285 KB → 1703 KB |
| 1000 | 11987 (648) → 19395 (490) | 2414 (41,2) → 3730 (176) | 18293 (615) → 24523 (1178) | 2721 (34,4) → 3844 (105) | 2135 KB → 2832 KB |

**Windows PowerShell 5.1 — cenário Misto** (antes 7.9.0 → depois 7.10.0)

| Alvos | Inventário | Avaliação | Modelo | Tela | Redesenho | Relatório | JSON | HTML |
|---|---|---|---|---|---|---|---|---|
| 10 | 5,5 (3,5) → 4,5 (1,2) | 105 (12,2) → 107 (13,3) | 6,9 (3,1) → 4,2 (3,9) | 49,7 (8,3) → 46,1 (4,8) | 27,4 (0,9) → 25,7 (0,5) | 208 (11,3) → 189 (11,5) | 57 KB → 67 KB | 22 KB → 19 KB |
| 100 | 39,1 (0,7) → 40,2 (2,3) | 737 (82,6) → 798 (4,7) | 23,3 (2,0) → 23,3 (3,6) | 197 (4,1) → 218 (23,0) | 37,2 (1,2) → 37,9 (0,8) | 1279 (20,0) → 1374 (44,4) | 448 KB → 539 KB | 123 KB → 87 KB |
| 600 | 232 (5,4) → 238 (8,3) | 4063 (71,2) → 4887 (52,6) | 289 (12,8) → 260 (1,7) | 979 (10,1) → 972 (16,6) | 57,7 (0,8) → 56,9 (0,4) | 7454 (176) → 7759 (46,7) | 2620 KB → 3162 KB | 684 KB → 465 KB |
| 1000 | 382 (6,9) → 390 (2,4) | 6765 (147) → 8240 (67,2) | 758 (32,3) → 640 (35,6) | 1646 (15,4) → 1635 (19,5) | 76,1 (1,5) → 76,9 (2,2) | 12578 (88,7) → 13072 (48,9) | 4357 KB → 5261 KB | 1133 KB → 768 KB |

**Windows PowerShell 5.1 — cenário Bloqueados**

| Alvos | Inventário | Avaliação | Modelo | Tela | Redesenho |
|---|---|---|---|---|---|
| 10 | 4,8 (5,2) → 4,8 (5,7) | 49,1 (1,9) → 57,4 (2,7) | 2,6 (0,1) → 2,9 (3,3) | 59,8 (1,9) → 62,0 (1,3) | 27,7 (0,9) → 28,8 (1,4) |
| 100 | 38,9 (1,4) → 40,5 (1,2) | 453 (11,4) → 507 (9,2) | 19,8 (3,1) → 17,9 (1,9) | 391 (5,5) → 369 (4,1) | 32,9 (1,2) → 29,1 (3,1) |
| 600 | 231 (4,5) → 239 (1,8) | 2754 (44,4) → 3033 (36,8) | 114 (2,7) → 94,3 (0,7) | 2074 (29,7) → 2080 (46,9) | 37,9 (1,1) → 38,1 (0,4) |
| 1000 | 393 (3,3) → 391 (8,6) | 4636 (102) → 5194 (91,2) | 212 (1,3) → 168 (3,1) | 3521 (110) → 3531 (60,0) | 44,5 (0,8) → 43,7 (1,3) |

**Windows PowerShell 5.1 — fluxos completos** (avaliação + seletor + plano + revalidação por alvo + efeito/simulação + pós-condição)

| Alvos | Simulação: fluxo | Simulação: relatório | Efeitos fictícios: fluxo | Efeitos fictícios: relatório | JSON (efeitos) |
|---|---|---|---|---|---|
| 10 | 281 (5,2) → 349 (8,9) | 193 (3,8) → 231 (5,1) | 283 (6,7) → 367 (3,3) | 200 (2,4) → 247 (4,5) | 60 KB → 85 KB |
| 100 | 2326 (44,7) → 3102 (11,8) | 1240 (40,4) → 1634 (39,9) | 2521 (58,1) → 3394 (129) | 1309 (24,0) → 1746 (26,0) | 459 KB → 702 KB |
| 600 | 17005 (74,2) → 23730 (186) | 7133 (130) → 10492 (485) | 21194 (306) → 28756 (116) | 7866 (124) → 10799 (137) | 2673 KB → 4127 KB |
| 1000 | 33124 (634) → 49458 (933) | 12353 (252) → 17737 (359) | 44483 (1285) → 82208 (42044) | 13787 (237) → 17988 (99,2) | 4444 KB → 6868 KB |

**Leitura dos números (sem ganho inventado).**

- Os dois lados medem a MESMA fixtura com as MESMAS travas, conferidas antes do cronômetro em
  cada cenário e quantidade (todas aprovadas nas quatro rodadas). São custos LOCAIS do processo
  (AD, perfis, contas e processos simulados com resposta instantânea): não representam a rede
  nem o provedor real de perfis e não são confirmação independente de desempenho em campo.
- **Avaliação: mais cara** (1000 alvos, Misto: PS7 1593 → 2088 ms, +31%; 5.1 6765 → 8240 ms,
  +22%). Causa: a prova de ausência consulta TODAS as réplicas graváveis (duas nesta fixtura)
  em vez de só o PDC — é o F2. No cenário Bloqueados (sem consulta de ausência) a diferença é
  menor (+12% no 5.1, +16% no PS7).
- **Fluxos completos: mais caros** (1000 alvos, PS7: simulação 12,0 → 19,4 s, +62%; efeitos
  fictícios 18,3 → 24,5 s, +34%). Causa: cada alvo selecionado relê as três fontes do inventário
  e aplica o contrato de integridade (F1) e refaz a prova nas réplicas sem cache (F2); o custo
  cresce com (alvos selecionados) × (perfis da máquina). A primeira versão do filtro da
  integridade (pipeline + uma chamada de função por entrada) deixava o fluxo de 600 alvos 5×
  mais lento que a 7.9.0 (28,3 s × 5,6 s no PS7, medição de controle na mesma ferramenta); o
  filtro em laço com a comparação em linha (mesma semântica) foi a única mudança de laço, e
  esta medição a justifica.
- **Dispersão:** no 5.1, "efeitos fictícios" com 1000 alvos teve mediana 82,2 s com desvio de
  42 s (mínimo 61,9 s, máximo 142,7 s; 3 repetições) — uma repetição muito lenta, sem causa
  identificada no processo medido. Mesmo pelo mínimo, o custo subiu (44,5 → 61,9 s, +39%).
  Com 600 e 1000 alvos os demais pontos têm desvio abaixo de 10% da mediana; com 10 e 100 alvos
  (medidas de poucos a centenas de ms) a dispersão relativa é maior — em medidas de poucos milissegundos o
  desvio chega a passar da própria mediana (ex.: inventário de 10 alvos no 5.1: 4,8 ms com desvio de 5,2 ms).
- **Relatório:** o HTML ficou MENOR (1000 alvos: 1133 → 768 KB, −32%) porque cada alvo da
  seleção aparece uma vez; o JSON ficou maior (Misto 2072 → 2391 KB, +15%; efeitos 2135 → 2832 KB,
  +33%) pelos campos de auditoria pedidos (prova por réplica, etapas tipadas, identidades). A
  geração do relatório subiu 10% (Misto) a 55% (fluxos). O Windows PowerShell 5.1 serializa o
  JSON com recuo maior: o mesmo conteúdo tem cerca do dobro do tamanho em bytes.
- **Tela, modelo e redesenho** ficaram iguais ou ligeiramente menores (ex.: modelo de 1000
  alvos PS7 293 → 268 ms; redesenho 16 → 18 ms; tela 258 → 258 ms).
- **Memória** (variação do heap gerenciado depois de uma execução, aproximada): avaliação de
  1000 alvos 28 → 34 MB (PS7) e 29 → 35 MB (5.1); relatório 156 → 163 MB (Misto, PS7);
  fluxo com efeitos 38 → 48 MB (PS7). Os valores por medida estão nos JSON (`MemoriaKB`).

## 6. Matriz de aceite A01–A20

| Caso | Evidência (7.10.0) |
|---|---|
| A01 | 7100 F2.10 (363,999 / 364 / 269,999 / 270 exatos em UTC); 790 S1 (nulos, futuros, sentinelas) |
| A02 | 7100 F2.2/F2.4/F2.6/F2.7; 790 S1 (desabilitada existe, local comprovada, Entra/Microsoft) |
| A03 | 7100 F1.1–F1.7 (controle, `.bak`, outro SID, SID duplicado, fonte parcial/indisponível) |
| A04 | 7100 F2.1, F2.2, F2.4, F2.5, F2.8 |
| A05 | 7100 F2.3, F2.9; 790 R2 (orçamento, subsegundo, resposta tardia, ESC) |
| A06 | 790 S2/S4.12; 7100 F3.1 (processo vivo ⇒ abortado sem encerrar) |
| A07 | 790 S3 (pré-seleção, filtros, páginas, reconsulta); 7100 F6.3/F6.4 (sem bypass por 5/13) |
| A08 | 790 S4.1–S4.10 (EXCLUIR n, cancelamento, mudança antes de remover) |
| A09 | 7100 F3.2 (exceção antes: NaoIniciada), F3.3 (exceção na revalidação: Erro), F3.4 (aprovada + falha no efeito) |
| A10 | 7100 F3.1, F3.7, R2, R3 |
| A11 | 790 S5 (simulação sem efeito); 7100 F3.5 (pós-condição incompleta ≠ sucesso) |
| A12 | 7100 F4.1–F4.6 |
| A13 | 7100 F5.1–F5.4 |
| A14 | 790 R3; 780 A12; 7100 R4 |
| A15 | 7100 P1–P7; Painel, Rc6, Rc7, Rc8, AnaliseRc3, TelaAleatoria |
| A16 | 7100 F6.1, F6.2, F6.5; AnaliseRc3 R3; Rc6 W6 |
| A17 | 7100 P2, P5, R4, R5; 780 A12.7 |
| A18 | 7100 R6, R7, R8; 780 A13 |
| A19 | seção 8 (todas as suítes do gate nos dois motores, no bundle) e seção 9 (controle negativo) |
| A20 | seção 12 (`Test-Pacote`: parser, codificação, API, configuração, tarefas, códigos de saída, inventário de mutações; pacote reextraído com hash) |

## 7. Testes antigos alterados (e por quê)

Nenhum caso foi removido; nenhuma linha de base foi refeita às cegas.

- **Rótulos do F6** (o pedido mandou trocá-los): AnaliseRc3 R3/R4, Rc6 W6, Rc7 Y1, 780 A11.1 e
  TelaAleatoria T9 passam a esperar "Conta da sessão", "Conta de execução", "Conta (sessão e
  execução)" e "Autoridade da sessão" — mesmos valores, mesma estrutura de asserção.
- **Modo no título:** Rc7 Y1.1, 750 A8 e AnaliseRc3 R4.1 esperam "… · Interativo".
- **"[SÓ AVALIAÇÃO]"/"[SEM ACESSO]"** nas opções 5/13: 750 A8.2, 790 S6.4, Rc6 W6.12/W6.15, Rc7 Y1.7,
  Painel R5, TelaAleatoria T3 e AnaliseRc3 R4.4/R4.5 aceitam os três marcadores de bloqueio
  (o de remoção bloqueada continua obrigatório e inteiro).
- **Rc8 Z1.9 ficou mais forte:** passava porque a nota BLOQUEADA da 13 continha "SEM BACKUP";
  agora o caso liga de fato o consentimento da seleção e exige "[HABILITADA]".
- **790 (F2):** o dublê da busca informa o servidor; a ausência comprovada exige uma busca por
  réplica gravável (S1, S4.11: 2 buscas na avaliação e 2 na revalidação; R2.8: 45,15,15).
- **780 A13.6:** a lista de funções puras conferidas ganhou as novas do relatório.
- **791:** os casos que congelavam a 7.9.1 (versão literal, inventário, mapa da divisão, ordem de
  carga, "nenhuma função nova") passam a aceitar SÓ o que as versões posteriores declaram em
  `Tests\Alteracoes-Declaradas.ps1` (funções novas, constantes, arquivos novos e funções movidas,
  cada um com motivo); o teto de 600 linhas por parte continua valendo (por isso a tela de
  detalhes foi para o 14g, em vez de afrouxar o teto).

## 8. Resultados por suíte e motor

Gate sobre a FONTE modular (`Tests\Resultados` da fonte; importação do módulo, e o launcher via cmd.exe), PowerShell 7.6.6 (Core) e Windows PowerShell 5.1.26100.9549 (Desktop). O gate sobre o módulo EMPACOTADO roda no `New-Pacote` e de novo na cópia reextraída (seção 12). Nenhum caso foi removido do contrato (`Tests\contrato-suites.json`: 19 suítes, 1 505 casos; +69 da 7100).exe.

| Suíte | PowerShell 7 | Windows PowerShell 5.1 |
|---|---|---|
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
| **Total** | **1505/1505** | **1505/1505** |

## 9. Controle negativo (a mesma suíte contra o código da 7.9.0)

Arquivos: `Tests\Resultados\controle-negativo-790-Invoke-TestesRevisao7100-{ps7,ps51}.json`. Todos os casos de REPRODUÇÃO reprovam no código da 7.9.0; os que passam lá são o controle positivo de integridade (F1.1), a avaliação que abre (F6.4), contratos preservados (P4, P7, R6) e a regressão de escape (R7). F2.10 (regra exata) reprova na 7.9.0 só porque o auxiliar da 7.10 usa `-Buscas`; a regra de 364/270 dias da 7.9.0 é a mesma (suíte 790, S1).

- **Core 7.6.6** (código da 7.9.0, grupos F1–F4, F6, P, R): 45 de 51 casos REPROVAM; passam 6: F1.1 (Positivo), F6.4 (Positivo), P4 (Contrato), P7 (Contrato), R6 (Contrato), R7 (Regressao).
- **Desktop 5.1.26100.9549** (código da 7.9.0, grupos F1–F4, F6, P, R): 45 de 51 casos REPROVAM; passam 6: F1.1 (Positivo), F6.4 (Positivo), P4 (Contrato), P7 (Contrato), R6 (Contrato), R7 (Regressao).

## 10. Sondas do QA reexecutadas

As sondas do QA (`QA-v7.9.0\sondas`) foram reexecutadas SEM alteração contra a fonte da
7.10.0 (resultados em `Entrega-v7.10.0\sondas-qa\ps7` e `\ps51`). A de benchmark recusa,
por guarda própria, gravar fora da pasta de evidências do QA: foi rodada uma CÓPIA em que só
a raiz dessa guarda aponta para a pasta de entrega (a pasta do QA não foi tocada).

| Sonda | 7.9.0 (QA) | 7.10.0 |
|---|---|---|
| inventário/revalidação — controle | aprovada | aprovada |
| inventário/revalidação — chave `.bak` nova | **aprovada** (defeito) | abortada `[INVENTARIO]` … `[INVENTARIO_BAK]` |
| inventário/revalidação — outro SID no mesmo caminho | **aprovada** (defeito) | abortada `[INVENTARIO]` … `[INVENTARIO_AMBIGUO]` |
| presença — controle presente | Presente | Presente (`AD_PRESENTE`), privilégio consultado |
| presença — PDC vazio, DC2 com o objeto | **ausência comprovada**, privilégio NÃO consultado (defeito) | Presente; DC1 e DC2 consultados; privilégio consultado |
| presença — PDC falho, só RODC | **ausência comprovada pelo RODC**, privilégio NÃO consultado (defeito) | `AD_CONSULTA_FALHOU` (nunca "fora do AD"); o RODC não é consultado para a prova |
| parser — `2147483648` / 20 dígitos | exceção de conversão | sem exceção, nada marcado |
| parser — `1-100000` com 10 itens | percorre a faixa inteira (12 ms; PS 5.1 do QA) | 10 números (1,3 ms; PS 7) |
| benchmark — fixtura da ferramenta | `Elegiveis = 0`, referência NÃO vigente | `Elegiveis = 5`, referência vigente |

Nenhuma violação de sandbox nas sondas.

## 11. Exemplos fictícios

Em `Entrega-v7.10.0\exemplos` (fora do pacote), gerados pelo próprio gerador do produto
(`Write-FinalReport`) numa sessão FICTÍCIA com a base da suíte 7100 (perfis, AD e contas
simulados; espiões no lugar da remoção):

| Arquivo | Conteúdo |
|---|---|
| `relatorio-exemplo-real-parcial.json` / `.html` / `console-exemplo-real-parcial.txt` | seleção REAL simulada: 3 perfis listados, 2 elegíveis e escolhidos, 1 removido (ramo 364) e 1 abortado na revalidação (processo vivo); SUCESSO PARCIAL, código de saída 4; etapas tipadas por alvo |
| `relatorio-exemplo-simulacao.json` / `.html` / `console-exemplo-simulacao.txt` | a mesma base em SIMULAÇÃO: nada removido, alvos "Simulado" |

Os caminhos da pasta temporária do teste foram trocados por
`C:\ProgramData\Manutencao-Windows\Exemplo` depois da geração; por isso o SHA-256 citado no
console é o dos arquivos originais (na pasta temporária), não o destes exemplos. Identidades,
SIDs e nomes são fictícios.

## 12. Pacote

O ZIP é gerado SÓ por `Tools\New-Pacote.ps1` (transacional): `Test-Pacote` na fonte →
montagem com o módulo EMPACOTADO (`New-BundleModulo`: 39 regiões, cada uma com o SHA-256 do
arquivo de origem) → `Test-Pacote` no pacote montado → as 19 suítes do gate NO PACOTE, no
Windows PowerShell 5.1 e no PowerShell 7 (resultados em `Tests\Resultados` do pacote, NUnit e
JUnit consolidados) → `SHA256SUMS.txt` → `Test-Pacote -VerificarManifesto` e
`-VerificarResultados` → ZIP → reextração com conferência de cada hash e do gate na cópia
extraída. Depois disso as 19 suítes foram rodadas DE NOVO sobre a cópia reextraída do ZIP, nos
dois motores (resultado na resposta de entrega).

A primeira execução do `New-Pacote` foi RECUSADA pelo gate no pacote montado (nenhum ZIP gerado): o caso
7100 V3 contava como constantes novas as duas atribuições do próprio empacotador
(`$Script:ModuloEmpacotado`, `$Script:ArquivosEmpacotados`), que só existem no .psm1 empacotado. O caso
passou a ignorá-las (as constantes do módulo continuam conferidas uma a uma); 7100, 791, 790 e 780
foram rodadas num bundle local nos dois motores antes da nova execução.

O SHA-256 do ZIP não pode estar dentro dele: fica em `Manutencao-Windows-v7.10.0.zip.sha256.txt`,
ao lado do ZIP, junto com o SHA-256 do código do pacote (entrada + manifesto + módulo
empacotado).

## 13. NÃO TESTADO e limites

- **NÃO TESTADO:** AD real com réplicas, RODC e replicação (seção AB do roteiro); console real
  (conhost/Windows Terminal, temas, NO_COLOR, ASCII, 80x25); navegadores e impressão do HTML;
  elevação real (UAC); backup/restauração; nuvem/EFS; telemetria com coletor real.
- O benchmark mede o custo LOCAL do processo com AD, perfis e contas SIMULADOS (respostas
  instantâneas); o custo de rede e do provedor real de perfis não está nos números.
- A integridade da revalidação relê as três fontes POR ALVO (custo proporcional ao número de
  perfis a cada alvo selecionado): é o preço do F1; os números estão na seção 5.
- A janela entre a última verificação e o efeito existe (seção F1); a 7.10.0 a minimiza e a
  declara, não a elimina.
- Pendências herdadas da 7.9.1 (seção 5 do `CHANGELOG-v7.9.1.md`) que não fazem parte deste
  pedido continuam pendentes.
