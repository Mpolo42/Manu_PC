# Manutenção Windows Unificada — v7.3.0

Entrega de 16/10/2026, derivada da 7.12.0: identidade `7.3.0-refatoracao-7.12.0`. A numeração 7.3.0 foi solicitada explicitamente e se distingue da versão histórica. O HTML é gerado por padrão, mantendo JSON/log e a opção de desligá-lo. Veja `CHANGELOG-v7.3.0.md` para alterações e provas.

**Achado residual (P2):** o adaptador de registros legados com `Acao=Removido`, sem resultado tipado e pós-condição, pode classificá-los como efeito novo enquanto o detalhe informa confirmação ausente. Não use registros legados incompletos como prova de remoção. Essa limitação de apresentação está documentada no changelog; não foi demonstrado desvio do executor real. Console, navegador e impressão reais não foram homologados nesta entrega.

> **VERSÃO NÃO homologada em Windows real nem em Active Directory real.** As
> políticas de perfis da 7.5, a arquitetura da 7.6 (módulo, pré-voo, elevação,
> coleta paralela, telemetria, assinatura), o pacote da 7.7 (módulo empacotado,
> testes sobre objetos, Pester), as correções e o relatório da 7.8 (QA-01 a
> QA-08, snapshot único, HTML local), a seleção sem backup da 7.9 (com o
> orçamento do AD e o snapshot destacado) e as correções da 7.10/7.11 (prova de
> ausência, integridade do inventário, projeção dos efeitos; na 7.12, leitura da ausência em três estados,
> filtros do relatório e manifesto de backup verificável) foram verificados com parser, testes
> com dependências simuladas (AD, perfis, contas, relógio e rede FICTÍCIOS;
> espiões de backup, remoção, escrita no AD, UAC e envio) e modelos de renderização do
> console; **nenhuma consulta a um DC, elevação real, restauração de backup,
> remoção real ou envio a um coletor real foi feita**. Antes de qualquer uso
> destrutivo, execute as seções **V**, **W**, **Y**, **Z**, **AB**, **AC**, **AD**, **AE** e **AF** de `Tests/TESTES-MANUAIS.md` num
> laboratório descartável (e as anteriores numa VM). O pacote não tem
> assinatura digital.

Ferramenta única de manutenção do Windows: limpeza de temporários e caches,
diagnóstico de plataforma (TPM / Secure Boot / UEFI), sincronização de horário,
servicing (CHKDSK / DISM / SFC) e gestão de perfis de usuário inativos por
**três regras com precedência** — uso local há mais de 365 dias (sem backup),
logon no AD há mais de 9 meses (sem backup; a conta no AD é preservada) e uso
local há mais de 180 dias (com backup verificado). Tudo **avalia** por padrão;
remover exige a tarefa/opção explícita e as chaves de cada regra. Administradores
e contas privilegiadas nunca são removidos. No menu (7.9), a exclusão sem backup é
a **seleção de perfis**: uso local há 364 dias ou mais, ou há 270 dias ou mais com
a conta comprovadamente fora do AD — só o perfil, com plano e `EXCLUIR <n>`.

> **Prioridade do projeto**
> Segurança > Integridade do Windows > Integridade dos dados > Confiabilidade >
> Auditabilidade > Performance > Conveniência.
>
> **Regra final:** limpeza é tolerante a falhas; exclusão de contas/perfis é
> **fail-closed**. Havendo dúvida sobre identidade, SID, privilégios, sessão,
> processo, perfil, caminho, domínio, Entra ID, configuração ou backup —
> **NÃO EXCLUIR**.


## Versão 7.3.0 derivada da 7.12.0

Esta entrega usa **7.3.0 por solicitação expressa do usuário** e contém o código
refinado da **7.12.0**, com todas as suas funcionalidades. A identidade completa é
`7.3.0-refatoracao-7.12.0`, registrada no manifesto do módulo e em
`Tools/linhagem-release.json`. Ela é diferente da antiga versão 7.3.0.
O changelog antigo foi preservado integralmente em `CHANGELOG-v7.3.0-historico.md`;
as alterações desta entrega estão em `CHANGELOG-v7.3.0.md`.

O **relatório HTML local é gerado por padrão ao encerrar a execução**. O console
informa o caminho do arquivo; ele pode ser aberto em um navegador sem instalação,
rede ou recursos externos. `GerarRelatorioHtml=false` na configuração desliga essa
geração. A opção `-RelatorioHtml` continua disponível. O JSON estruturado e o log
técnico conservam suas funções de auditoria e integração. O HTML não repete a cópia
do último plano quando a mesma operação já está no histórico; operações distintas
do mesmo perfil continuam aparecendo separadamente.

As regras e os consentimentos de exclusão permanecem os da 7.12.0. Esta refatoração
foi validada com fixtures; não houve exclusão, manutenção, backup de usuário,
consulta AD ou envio de telemetria reais. Testes reais de console, navegador,
impressão, AD, EFS e OneDrive continuam sendo homologação separada.

**Numeração:** comparadores exclusivamente numéricos consideram 7.3.0 menor que
7.12.0. As ferramentas deste pacote usam uma linhagem explícita para conferir
regressão e procedência; não existe um alias global que transforme qualquer
pacote antigo 7.3.0 em uma entrega atual.

## Estrutura atual (7.3.0) e índice

**O que existe hoje** (o histórico por versão vem depois, nas seções 0.x):

- **Entrada** `Manutencao-Windows.ps1` — **14 parâmetros**, ajuda e validação; a lógica está no módulo.
- **Módulo** `Modulo/ManutencaoWindows` — manifesto `.psd1` com **nove exportações** e `.psm1` que carrega
  `Privado/01…23-*.ps1` (**39 arquivos de fonte**; no pacote, **39 regiões** `#region <arquivo> sha256=` no
  `.psm1` empacotado, cada uma um arquivo da fonte inalterado). Mapa por responsabilidade: seções 1 e 0.791.A.
- **Configuração** `Config/config.json` — **67 chaves**, validação fail-closed (`Config/config.schema.json` gerado do esquema).
- **Operação** — **21 tarefas** (`-Tarefas`), **11 códigos de saída**, menu Técnico com as opções **0–14**,
  menu Doméstico 0–6; exclusão sempre por decisão única, revalidação fresca e consentimento do operador.
- **Testes** `Tests/` — 26 suítes no gate (harness com dublês: nada real é removido), paridade por versão
  (`Alteracoes-Declaradas.ps1`), contrato de casos, medições em `Tests/Medidas` (desde a 7.12, com as saídas
  brutas da medição intercalada e o manifesto em `Tests/Medidas/intercalado-v7.12.0`).
- **Ferramentas** `Tools/` — pacote (`New-Pacote`), validação (`Test-Pacote`), contrato (`Compare-Contrato`),
  benchmark (`Measure-Desempenho`), relatórios NUnit/JUnit, inventário de mutações e (7.12) verificação
  OFFLINE de um backup pelo manifesto (`Test-ManifestoBackup`, somente leitura).

| Para | Leia |
|---|---|
| **Operação** — usar e interpretar | seções 3 (modos e interfaces), 4 (uso), 5 (parâmetros), 6 (códigos de saída), 7 (configuração), 8–9.2 (proteções, inatividade, backup, horário), 10 (log e relatório); regras dos perfis em 0.A–0.E e 0.79.A |
| **Desenvolvimento** — mudar o código | seção 1 (estrutura e partes), 0.791.A (mapa da divisão), 0.7110 (projeção central e o que mudou), 0.7111 (correções da revalidação da 7.11.0), 0.7120 (leitura da ausência em três estados, transições do executor, funções movidas), `Tests/Alteracoes-Declaradas.ps1` (paridade: função alterada ou nova exige declaração), `Tools/pontos-de-mutacao.json` (comando com efeito exige guarda) |
| **QA** — conferir uma versão | `CHANGELOG-v7.3.0.md` (refatoração atual); `CHANGELOG-v7.12.0.md` (achados N1–N4 com causa, correção e evidência; matriz A01–A28; resultados por suíte e motor; controle negativo; medição intercalada; NÃO TESTADO), `CHANGELOG-v7.11.1.md` (D1–D5), `Tests/TESTES-MANUAIS.md` (seções AE e AF: roteiros de laboratório), `Tools/Test-Pacote.ps1 -VerificarResultados` |

---

## 0.7120 Versão 7.12.0 — QA da 7.11.1 (N1–N4) e refinamentos do relatório, do backup e da medição

A 7.12.0 parte da 7.11.1 e mantém o contrato público (nove exportações, 14 parâmetros, 21
tarefas, 11 códigos de saída, 67 chaves, opções 0–14, snapshot/JSON esquema 5) e as 429
definições, com as mesmas assinaturas; acrescenta seis auxiliares e move cinco funções entre
partes (nenhum arquivo novo no módulo). Nenhuma regra de idade, elegibilidade, proteção,
autorização, backup ou telemetria mudou. As seções 0.7111 e 0.7110 continuam valendo.

- **Erro de leitura nunca é ausência (N1).** A pós-condição e a chave órfã liam a pasta e o
  ProfileList com `-not (Test-Path ...)`: com a preferência padrão do PowerShell (Continue), uma
  leitura NEGADA virava "ausente" — o alvo podia terminar "Já ausente" e a associação do
  ProfileList podia ser apagada com a pasta talvez presente. Agora cada fonte (provedor de
  perfis, pasta, `ProfileList\<SID>`, `.bak`) é lida em **três estados** (presente, ausente,
  desconhecido) com `-ErrorAction Stop` e captura local: leitura desconhecida aborta com o
  motivo, preserva a chave e, imediatamente antes do mecanismo, impede a remoção
  (**[CAMINHO_INDET]**). Na execução real a ferramenta já usa a preferência Stop, então ali o
  erro virava exceção ("Erro na etapa") e não sucesso falso; a correção vale para as duas.
- **A chave `.bak` entra na prova (N2).** `ProfileList\<SID>.bak` (a chave EXATA, nunca por
  prefixo) presente ou ilegível impede o "já ausente" e a pós-condição completa; ela nunca é
  removida automaticamente. O inventário continua bloqueando o alvo com **[INVENTARIO_BAK]**.
- **Efeito não confirmado é dito (N3).** Um módulo concluído em que o efeito de um alvo não foi
  confirmado (o comando falhou, mas a pós-condição mostra o alvo ausente) não aparece mais
  como "concluído sem efeito novo": console, HTML e JSON dizem a incerteza, a quantidade e o
  próximo passo (campos aditivos `EfeitosNaoConfirmados`/`JaAusentes` no módulo). Status,
  Realizado, Efeito, contadores e códigos de saída continuam os de antes.
- **Atenção é filtro independente (N4).** No relatório HTML, "Exigem atenção" mostra também o
  erro de uma simulação e combina com natureza, categoria e a nova **busca** (nome, SID ou
  caminho), nas duas tabelas, com o contador; sem JavaScript tudo continua visível.
- **Relatório HTML.** O cabeçalho diz resultado, código, modo, duração e as contas da sessão e
  de execução; **Pendências e próximos passos** vêm antes do detalhe; efeitos separados
  (inclusive não executados); fonte do sistema, foco visível no campo de busca e cabeçalho de
  tabela repetido na impressão A4.
- **Backup verificável sem a origem.** Com a verificação estrita
  (`VerificarIntegridadeBackupPorHash`), o manifesto guarda o SHA-256 de cada arquivo (os que a
  comparação já calcula); `Tools/Test-ManifestoBackup.ps1` confere a pasta pelo manifesto,
  somente leitura (0 conferido; 4 só por tamanho; 1 divergente; 2 inválido). No modo padrão
  nada muda.
- **Publicação conferida.** JSON e HTML são conferidos pelo SHA-256 do arquivo final contra o
  gravado; diferente = falha da publicação; hash indisponível = "integridade NÃO verificada"
  (nunca "conferido").
- **Painel.** Consulta AD completa mais antiga que 30 minutos aparece **DESATUALIZADA**.
- **Medição.** `Measure-Desempenho` mede o relatório em snapshot, JSON e HTML à parte e o
  tempo inclusivo por etapa (coleta, revalidação, decisão, pós-condição); a medição intercalada
  da rodada (saídas brutas e manifesto) vai no pacote.

Evidência e limites: `CHANGELOG-v7.12.0.md`. Roteiro de laboratório (NÃO TESTADO):
`Tests/TESTES-MANUAIS.md`, seção **AF**.

## 0.7111 Versão 7.11.1 — correção de cinco defeitos encontrados na revalidação da 7.11.0

A 7.11.1 parte da 7.11.0 e **só corrige defeitos**: nenhuma função nova ou removida (as
429 definições continuam), nenhuma assinatura alterada e o mesmo contrato público (nove
exportações, 14 parâmetros, 21 tarefas, 11 códigos de saída, 67 chaves, opções 0–14).
Nenhuma regra de idade, elegibilidade ou proteção mudou. As seções 0.7110 e 0.7101
continuam valendo.

- **Perfil sem `LastUseTime` (D1).** A conferência da fotografia do perfil (Q2 da 7.11.0)
  tratava o último uso AUSENTE nas duas leituras como "perfil alterado". Perfis cuja idade
  vem do `LastLogon` da conta local (ou, na AD >9 meses, da atividade no AD) nunca eram
  removidos e, nas regras que removem a conta, a **conta saía e o perfil ficava** (falha no
  efeito). Agora ausente nas duas leituras não é mudança; ausente só numa delas, ilegível,
  instante diferente ou no futuro continuam abortando com **[PERFIL_ALTERADO]**.
- **Perfil que já não existia (D2).** Removido por outro processo antes de qualquer efeito,
  e com a verificação independente confirmando tudo ausente (perfil, pasta, ProfileList e,
  nas regras que a removem, a conta local), o alvo termina como **Já ausente** — sucesso
  idempotente, como a conta da 7.11.0 — e não mais como "Abortado — preservado" (SUCESSO
  PARCIAL, código 4). Com qualquer resíduo, o aborto continua.
- **Texto do módulo da seleção (D3).** A seleção sem backup diz "já ausentes=" e "efeito não
  confirmado=" no resultado do módulo e na linha da sessão no relatório, como as políticas.
- **Tabela de resultado do console (D4).** "Já ausente", "Ausente (efeito não confirmado)",
  "Erro (etapa X)" e "Não removido (...)" têm rótulo próprio (**JÁ AUSENTE**, **EFEITO NÃO
  CONF.**, **ERRO**, **ERRO (SIMUL.)**, **NÃO REMOVIDO**); antes o alvo executado aparecia
  como AUTORIZADO.
- **Retenção dos logs (D5).** `RetencaoLogsDias` passa a alcançar o relatório HTML da
  ferramenta (`Manutencao_Windows_<RunId>.html`, gerado desde a 7.8) e as sobras `.tmp` da
  publicação; continua só com o prefixo da ferramenta, sem recursão e nunca em
  Auditoria/Simulação.

Evidência e limites: `CHANGELOG-v7.11.1.md`. Roteiro de laboratório (NÃO TESTADO):
`Tests/TESTES-MANUAIS.md`, seção **AE**.

## 0.7110 Versão 7.11.0 — correções do QA da 7.10.1 (Q1–Q7), projeção central dos resultados e refinamentos

A 7.11.0 parte da 7.10.1 e corrige os sete achados do QA dela **sem retirar nenhuma
função**: as 424 definições continuam (cinco auxiliares novos), com as mesmas nove
exportações, 14 parâmetros, 21 tarefas, 11 códigos de saída, 67 chaves e opções 0–14.
Nenhuma regra de idade ou de elegibilidade mudou; as correções só **bloqueiam** onde
antes havia dúvida tratada como prova. As seções 0.7101 e 0.7100 continuam valendo.

- **ProfileList lido em parte (Q1).** Cada subchave do ProfileList é lida à parte: uma
  subchave ilegível (acesso negado) torna a fonte **incompleta** — com o SID no motivo — e
  nenhum perfil fica elegível; antes o erro era engolido e a fonte continuava "completa".
  Subchave sem `ProfileImagePath` (atributo ausente) não prova que nenhum outro SID aponta
  para a pasta do alvo: **[INVENTARIO_ASSOCIACAO_DESCONHECIDA]**. Vale na avaliação e na
  revalidação antes do efeito.
- **Fotografia atual do perfil (Q2).** A releitura da integridade e a última leitura do
  executor comparam `Loaded`, `Special`, último uso (instante exato, UTC), SID e caminho
  com a fotografia que sustentou a decisão: divergência => **ABORTADO
  [PERFIL_ALTERADO]**, sem efeito. O executor passa a usar a fotografia mais recente.
- **Tipo de réplica do AD (Q3).** A prova de ausência só conta réplica com tipo
  **comprovado** (`RODC = $false`). Tipo desconhecido (atributo ausente, ilegível ou
  malformado) => presença **Indeterminado [PRESENCA_TIPO_REPLICA_DESCONHECIDO]**, privilégio
  consultado e o critério de 270 dias NÃO habilitado. A falha de leitura do tipo é
  registrada por réplica (`ErroTipo`).
- **"Já ausente" não é remoção (Q4).** Conta que já não existia termina como **Já ausente**:
  sucesso idempotente (mesmo retorno e código), mas 0 removido(s) nesta execução, efeito
  do módulo "Nenhum" e contagem à parte no JSON (`Metricas.Efeitos`, `ContasLocaisJaAusentes`),
  no HTML (filtro **Já ausentes**) e no console. Pós-condição satisfeita com o comando de
  remoção em falha => "Ausente (efeito não confirmado)".
- **Preservado só com prova (Q5).** Efeito ou pós-condição desconhecidos nunca viram
  "perfis preservados": o cabeçalho diz "efeito/pós-condição NÃO confirmados".
- **Uma consulta AD no cabeçalho (Q6).** O cabeçalho e a opção 7 mostram a ÚLTIMA consulta
  ao AD (políticas ou seleção), com a idade e a finalidade — **presença** (a conta existe no
  AD) × **atividade** (último logon).
- **Benchmark (Q7).** `Tools/Measure-Desempenho.ps1` recusa quantidade vazia, não numérica,
  zero, estouro, lista mista, dígitos não ASCII, cenário desconhecido e repetições menores
  que 1 (código 2, nada publicado); a identidade do módulo medido no pacote vem do corpo
  recalculado de cada região.
- **Projeção central.** Um único auxiliar puro (`Get-ProjecaoAlvoExclusao`) dá categoria,
  efeito, preservação, natureza e atenção de cada alvo; contadores, módulo, console, JSON
  (esquema 5, só acréscimos) e HTML leem dele. As funções de antes continuam como invólucros.
- **Entradas.** Fim da entrada (EOF: `Read-Host` devolve nulo) fecha os menus e cancela
  Configurações, o seletor e a seleção de alvos **sem laço e sem alterar nada**. O alias
  legado `TamanhoMaximoLogMB` é resolvido pelos valores **validados** (valor inválido nunca
  vira o limite efetivo).
- **Relatório e painel.** Cabeçalho neutro **EXECUÇÃO ENCERRADA — <status>** (antes "OPERAÇÃO
  CONCLUÍDA" mesmo com todos os alvos abortados; código 4 e "SUCESSO PARCIAL" mantidos);
  linha "Efeitos nos alvos" logo depois do resultado; HTML com o resumo "Efeitos desta
  execução", filtros por atenção E natureza e impressão que reabre/fecha os detalhes; em
  80×25, indicador curto "JSON+HTML ao sair".

Evidência, matriz e limites: `CHANGELOG-v7.11.0.md`. Roteiro de laboratório (NÃO TESTADO):
`Tests/TESTES-MANUAIS.md`, seção **AD**.

## 0.7101 Versão 7.10.1 — correção de quatro defeitos encontrados na revisão da 7.10.0

A 7.10.1 parte da 7.10.0 e **só corrige defeitos**: nenhuma regra, chave de
configuração, parâmetro, tarefa ou código de saída mudou, e a seção 0.7100 continua
valendo inteira.

- **Entrada com dígitos não ASCII (M1).** Dígitos de outros alfabetos — "３" de
  largura total (comum com IME) ou "٣" árabe-índico — faziam o analisador da seleção
  lançar exceção: no seletor sem backup (números e `D<n>`), na seleção das políticas e
  em Configurações (item 5, que podia derrubar a ferramenta). Agora só `0`–`9` contam
  como número; o resto é "não é número nem faixa", com a seleção e a página mantidas.
- **Ações de erro no relatório (M2).** Um alvo cujo executor lançou exceção
  ("Erro (etapa X)") ou sem resultado tipado ("Não removido …") aparecia como
  "Autorizado — não executado nesta etapa", ficava fora do filtro **Exigem atenção** do
  HTML, fazia a etapa ser registrada como "Leitura" e era contado como "preservado" no
  console. Agora: grupo de atenção, texto próprio ("efeito NÃO confirmado"), etapa
  **Real** e a contagem "com falha/erro" separada no console.
- **Conta local sem perfil (M3).** Quando o comando de remoção da conta falhava, a
  etapa Efeito ficava "Concluido". Agora fica **Falhou**, com o motivo; a pós-condição
  independente continua dizendo o estado final (e registra quando a conta sumiu apesar
  da falha do comando).
- **Replanejar na seleção sem backup (M4).** Quando a identidade ou o caminho de um alvo
  muda entre a seleção e a confirmação, a tela volta com nova avaliação. Antes ela
  voltava do zero, com tudo pré-selecionado de novo — inclusive o que o operador tinha
  desmarcado — e sem dizer por quê. Agora as escolhas são mantidas por perfil (a mesma
  regra da tecla `U`), o item que deixou de ser selecionável sai com mensagem e a tela
  diz **REPLANEJADO** e o motivo.

As pendências conhecidas da mesma revisão (não corrigidas nesta versão) e a evidência
de cada correção estão no `CHANGELOG-v7.10.1.md`. Roteiro de laboratório (NÃO TESTADO):
`Tests/TESTES-MANUAIS.md`, seção **AC**.

## 0.7100 Versão 7.10.0 — correções do QA da 7.9.0, resultado por etapa, painel e relatório final

A 7.10.0 parte da 7.9.1 (etapa interna, sem pacote próprio: a divisão do módulo da
seção 0.791 continua) e corrige os seis achados do QA da 7.9.0. A regra da seleção
NÃO mudou: uso local há **364 dias ou mais**, OU há **270 dias ou mais com a conta
comprovadamente fora do AD** (tempo exato em UTC; dias inteiros só na tela); remove só o
perfil local, sem backup, com plano, revalidação nova por alvo e `EXCLUIR <n>`.

**O que muda para quem opera**

- **Revalidação mais estrita (F1).** No instante da remoção, cada alvo é conferido de
  novo pelo MESMO contrato de integridade da avaliação, com dados atuais: chave
  ProfileList `.bak`, outro SID no mesmo caminho, o mesmo SID com dois perfis, fonte lida
  só em parte ou indisponível ⇒ o alvo é preservado (`ABORTADO [INVENTARIO]`). As três
  fontes (provedor de perfis, Registro, disco) não têm leitura atômica: a janela até a
  remoção é a menor possível, não zero.
- **Ausência no AD só com prova completa (F2).** "Fora do AD" exige que TODAS as
  réplicas graváveis do domínio respondam sem o objeto (PDC primeiro; RODC não conta;
  teto de 16 réplicas). Objeto em qualquer réplica ⇒ presente. Falha, tempo-limite,
  divergência, só RODC, réplicas além do teto, floresta com vários domínios, sIDHistory
  ou prova antiga ⇒ **indeterminado** (perfil preservado). O detalhe do alvo (tecla `D`)
  e o relatório mostram réplicas esperadas, as que responderam e as falhas.
- **Resultado por alvo e etapa (F3).** Cada alvo executado registra revalidação, backup,
  efeito e pós-condição (Aprovada/Reprovada/Erro…), com os motivos. Uma exceção marca a
  etapa exata como Erro e nunca vira "aprovado". Um removido + um abortado aparece como
  **PARCIAL: 1 efeito(s) confirmado(s), 1 não realizado(s)** no console, no JSON e no HTML.
- **Seleção por números robusta (F4).** Números e faixas enormes, `D` com número enorme,
  faixas invertidas ou repetidas não travam nem lançam: a faixa é recortada à lista
  antes de expandir; entrada inválida mostra o motivo e mantém seleção e página.
- **Painel (F6).** Linhas separadas e inequívocas: **Conta da sessão** (identidade
  completa da sessão), **Conta de execução** (token do processo), **Autoridade da sessão**
  (domínio de logon informado pela sessão) e **Domínio da máquina** (ingresso do
  computador) — nada é deduzido do DNS da máquina nem de variáveis de ambiente. As
  opções 5 e 13 sem autorização dizem **[SÓ AVALIAÇÃO] Avaliação disponível; remoção
  bloqueada** (a opção abre e avalia); sem elevação, **[SEM ACESSO]**. O título mostra
  versão, interface e **modo** (Interativo, Simulação, Corporativo, Auditoria).
- **Relatório final (configurável).** O rodapé diz se o encerramento vai gerar
  **JSON e/ou HTML** e onde (pasta do log; caminho completo na opção 7). A **opção 10,
  item 19** liga ou desliga cada um só nesta sessão; `GerarRelatorioJson`/
  `GerarRelatorioHtml` no `config.json` e `-RelatorioJson`/`-RelatorioHtml` continuam
  valendo como antes (padrão: desligados; Corporativo sempre gera o JSON). O navegador
  nunca é aberto. No fim, o console mostra cada publicação com o caminho completo e o
  SHA-256 (ou FALHOU com o motivo e o destino); uma falha do HTML não muda o código de
  saída nem refaz a manutenção.
- **JSON esquema 4 (só acréscimos).** Nenhum campo do esquema 3 mudou de nome ou
  sentido. Novos: `Identidade` (sessão, execução, autoridade, domínio da máquina) e, por
  alvo, `Revalidacao` e `ResultadoExecucao` (etapas). O plano de uma sessão da seleção
  traz `DetalheAlvos = 'Selecao'`: o registro completo por alvo fica uma vez só em
  `Selecao`.

**Benchmark (F5).** `Tools\Measure-Desempenho.ps1` confere o cenário antes de
cronometrar (referência temporal vigente, contagens por ramo, pré-seleção, consultas ao
AD, efeitos fictícios) e interrompe sem publicar tempo quando a fixtura está errada
(código 3). As medições antes (código 7.9.0) e depois (7.10.0) estão em `Tests\Medidas`
e no `CHANGELOG-v7.10.0.md`; as da 7.9.0 publicadas antes eram de um cenário bloqueado e
foram separadas como inválidas.

**Estrutura.** Novas partes do módulo: `10g-Executor-Etapas` (processos, conta,
mecanismo e pós-condição do executor), `10h-Resultado-Exclusao` (resultado tipado) e
`14g-Tela-Detalhes` (tela de detalhes da opção 7, antes dentro dos renderizadores da
tela principal). `Import-AppConfig` foi dividida por responsabilidade (leitura,
validação de cada chave, alias legado, versão do formato), com o mesmo resultado.

Roteiro de laboratório (NÃO TESTADO): `Tests/TESTES-MANUAIS.md`, seção **AB**.

## 0.791 Versão 7.9.1 — módulo dividido por responsabilidade e lacunas da revalidação da 7.9.0

Acrescenta às seções 0.79 a 0, que continuam valendo. Parâmetros, tarefas, códigos
de saída, chaves de configuração e exportações são os MESMOS da 7.9.0; o
comportamento também (a única função com texto alterado é `Get-PrivilegioContaAD`,
abaixo). Detalhes, resultados e limites: `CHANGELOG-v7.9.1.md`.

### 0.791.A Divisão das seções 2, 10, 14 e 20

As definições foram só MOVIDAS (texto idêntico ao da 7.9.0, conferido por SHA-256
de cada função e de cada constante). O pacote entregue continua com um único
`.psm1` empacotado (uma região por parte).

| Parte | Responsabilidade |
|---|---|
| `02-Configuracao.ps1` | esquema único, padrões e validadores de formato |
| `02b-Configuracao-Carga.ps1` | carga fail-closed do `config.json` |
| `02c-Configuracao-Coerencia.ps1` | coerência com o ambiente e degradação segura |
| `10-Selecao-Usuarios.ps1` | tabela e seleção manual de usuários (era `10-Selecao-Backup-Exclusao`) |
| `10d-Backup-Perfil.ps1` | backup verificado do perfil |
| `10e-Executor-Exclusao.ps1` | executor: revalidação imediata, remoção controlada, órfãos |
| `10f-Atalhos-Perfis.ps1` | atalhos legados da gestão de perfis |
| `14-Tela-Primitivas.ps1` | constantes e primitivas puras da tela (era `14-Interfaces`) |
| `14b-Tela-Modelos.ps1` | modelos puros (estado → itens) |
| `14c-Tela-Renderizadores.ps1` | renderizadores puros (modelos → linhas) |
| `14d-Tela-Console.ps1` | console: dimensões, ASCII, escrita, telas |
| `14e-Menus.ps1` | menus interativos e explicações das opções |
| `14f-Tela-Configuracoes.ps1` | tela de configurações (opção 8) |
| `20-Snapshot-Relatorio.ps1` | registro de operações e snapshot |
| `20b-Relatorio-Renderizadores.ps1` | relatório final: console e HTML local |

### 0.791.B Outras mudanças

- **`Get-Help`:** a descrição da entrada explica a seleção sem backup do menu
  (364/270 dias, só o perfil, `EXCLUIR <quantidade>`, consentimento próprio) e
  `-Tarefas` diz que AD >9 meses e Local >365 dias existem só por CLI/RMM.
- **Privilégio interrompido:** com prazo esgotado ou ESC, o motivo passa a ser
  "consulta interrompida antes de concluir (…): privilégio INDETERMINADO, nada é
  liberado" (antes: "adaptador LDAP indisponível"). Código e decisão inalterados.
- **Testes novos** (`Tests\Invoke-TestesRevisao791.ps1`): a divisão, a paridade com a
  7.9.0 e as lacunas achadas na revalidação (A10 no executor, `config.json` real da
  7.8.0, seletor em tema claro/escuro, HTML com 1000 alvos, ajuda).

---

## 0.79 Versão 7.9.0 — seleção de perfis SEM BACKUP, orçamento do AD e snapshot destacado

Acrescenta às seções 0.78 a 0, que continuam valendo. Parâmetros, tarefas e
códigos de saída são os mesmos; o contrato público ganhou só acréscimos (chaves
`PermitirSelecaoSemBackup` = `false` e `VersaoRegraSelecaoSemBackup` = `0`,
ambas DESTRUTIVAS; contexto `SemBackupSelecao` em
`Get-DecisaoPoliticaPerfil -Contexto`). Detalhes, resultados, medições e
limites: `CHANGELOG-v7.9.0.md`.

### 0.79.A Seleção de perfis SEM BACKUP (opção 13 e item 3 da opção 5)

- **Regra:** uso local há **364 dias ou mais**, OU há **270 dias ou mais** com a
  conta **comprovadamente FORA do AD**. Datas exatas em UTC (os dias exibidos são
  só a duração, truncada). O ramo de 364 dias não depende do AD — presença não o
  veta —, mas privilégio e todas as demais proteções continuam valendo. O ramo de
  270 dias exige `AusenteComprovado` (busca completa e recente por objectSid e
  sIDHistory no domínio do próprio SID, floresta de domínio único, prova de até
  15 min) ou `LocalConfirmada` (SID da própria máquina; conta Microsoft não
  vale). Conta desabilitada ou sem logon recente CONTINUA presente no AD.
- **Efeito:** remove **só o perfil local** (pasta e ProfileList, pelo mecanismo
  do Windows), **SEM backup**; nenhuma conta local ou do AD é removida e nenhum
  processo é encerrado.
- **Seletor:** inventário reconciliado (Win32_UserProfile × ProfileList ×
  pastas; pasta órfã, registro sem perfil, caminho divergente, `.bak` e junction
  ficam visíveis e bloqueados); administradores (por SID/grupo), contas de
  serviço (vínculos reais de serviços/tarefas) e perfis de sistema comprovados
  são **omitidos e contados**; classificação incompleta fica visível e
  bloqueada. Colunas: seleção · perfil/autoridade · dias · último uso/fonte · AD
  · motivo/critério; `[x]` / `[ ]` / `[bloq]`. Comandos: números e intervalos
  (`2-5,8`), `T` todos os elegíveis, `N` nenhum, `R` pré-seleção, `F` filtro,
  `P`/`A` página, `D n` detalhes, `U` reconsultar, `C` plano, `X` cancelar. A
  seleção é estável por SID + caminho; a reconsulta desmarca (com motivo) o que
  ficou bloqueado e nunca remarca o que o operador desmarcou.
- **Execução:** plano final com a quantidade e "SEM BACKUP", confirmação exata
  **`EXCLUIR <n>`**; cada alvo é revalidado imediatamente antes (identidade e
  caminho, uso local, relógio, privilégio, sessão, processos, serviços e presença
  no AD **sem cache**) e abortado se o critério confirmado mudar — nunca cai em
  outra regra. Pós-condição e OperationId registrados; simulação = o mesmo
  fluxo, nada alterado. A pré-seleção nunca executa sozinha.
- **Consentimento PRÓPRIO, desligado por padrão e VERSIONADO:**
  `PermitirSelecaoSemBackup=true` E `VersaoRegraSelecaoSemBackup=1` (mais
  `ExcluirContasLocais=true` e `VersaoConfig=2`; domínio exige
  `PermitirRemoverPerfilDominio=true`). As chaves das regras Local >365 dias e AD
  >9 meses **não** autorizam a seleção. Nas Configurações: item 18 (confirmação
  `SEM BACKUP`, só na sessão).
- **Menu:** opção 5 → 1 avaliar · 2 Local >180 dias (com backup) · 3 seleção sem
  backup · 0. Os itens 4 e 5 da 7.8 saíram (podiam remover sem backup um perfil
  que o seletor bloqueia). AD >9 meses e Local >365 dias continuam **só por
  CLI/RMM** — as tarefas não mudaram.

### 0.79.B Orçamento do AD

- Cada etapa de rede (topologia, busca do objeto, lastLogon, grupos) recebe
  tempo-limite = mínimo entre o configurado e o SALDO do prazo monotônico; sem
  saldo mínimo (1 s) a etapa não começa; o prazo vale com `>=`; resposta que
  chega depois do prazo é descartada; os invólucros não somam mais 5 s. Vale
  para atividade, privilégio, presença e revalidação.
- Limite declarado: as chamadas LDAP são síncronas — o prazo e o ESC
  interrompem ENTRE etapas; uma etapa já iniciada dura no máximo o seu
  tempo-limite.

### 0.79.C Snapshot destacado

- O fechamento copia o estado em profundidade (nenhuma referência compartilhada
  com operações, backups, planos, contadores ou ambiente) e guarda o texto
  canônico e o SHA-256; cada leitura confere o hash e devolve uma cópia. JSON
  (inclusive os campos legados), HTML e console saem do mesmo snapshot;
  publicações ficam à parte.

### 0.79.D Relatório e tela

- Relatório (console, JSON `Selecao`, HTML): critério e versão da regra,
  referência UTC e limites, inventário → omitidos → listados → bloqueados →
  elegíveis → pré-seleção → escolha final → resultado por alvo (SID, caminho,
  dias, presença com fonte/cobertura/idade, revalidação, efeito, pós-condição,
  conta local preservada); simulado à parte; backup dispensado em texto.
- Painel: Local >180 dias · Seleção 364/270d · AD >9m/Local >365 (só CLI/RMM).
  Opção 13: "Perfis SEM BACKUP — seleção".

### 0.79.E Testes e medição

- `Tests\Invoke-TestesRevisao790.ps1` (nova): R2 orçamento, R3 snapshot, R4
  README, S1–S6 (matriz A01–A14), M migração, V paridade com a 7.8.0 e A15
  release. Testes anteriores alterados por decisão desta versão comentados com
  `# 7.9 —`. Medição reproduzível: `Tools\Measure-Desempenho.ps1`. Inspeção real
  (console, navegador, impressão, domínio de laboratório): `Tests/TESTES-MANUAIS.md`,
  seção **Z** (NÃO TESTADO).

```powershell
powershell.exe -NoProfile -File .\Tests\Invoke-TestesRevisao790.ps1    # 7.9: seleção, R2, R3, R4, A01–A15
pwsh -File .\Tools\Measure-Desempenho.ps1 -ArquivoResultado medidas.json  # 10/100/600/1000 alvos fictícios
```

---

## 0.78 Versão 7.8.0 — correções QA-01 a QA-08, relatório único (console, JSON e HTML) e painel da proposta HTML

Acrescenta às seções 0.77, 0.76 e 0, que continuam valendo. Regras,
precedência, tarefas e códigos de saída são os mesmos; o contrato público
ganhou só acréscimos (parâmetro `-RelatorioHtml`; chaves `GerarRelatorioHtml`
e `TelaAscii`, ambas `false` e não destrutivas) — `Tools\Compare-Contrato.ps1`:
0 quebras. Detalhes, resultados e limites: `CHANGELOG-v7.8.0.md`.

### 0.78.A Defeitos corrigidos

| | O que acontecia na 7.7.0 | Na 7.8.0 |
|---|---|---|
| QA-01 backup | placeholder do OneDrive que também é reparse point sumia do manifesto; manifestos depois da cópia (origem, 2ª tentativa, destino) não eram conferidos quanto a itens inacessíveis, nuvem e EFS; o nome final era publicado antes do manifesto | nuvem antes de reparse; o MESMO crivo em todos os manifestos (`[BACKUP_INCOMPLETO]`, `[BACKUP_NUVEM]`, `[BACKUP_EFS]`, `[BACKUP_REPARSE]`); junction/symlink não seguidos e registrados; manifesto gravado e conferido ANTES do nome final |
| QA-02 telemetria | máscara por expressão no JSON, só com identidades já conhecidas | máscara ESTRUTURAL do objeto (identidades colhidas do próprio relatório; DN, UNC, SID base, Unicode); chaves e códigos intactos; token nunca no log nem no motivo |
| QA-03 simulação | a opção 9 somava no contador real | contadores REAIS e SIMULADOS separados; o relatório mostra as duas colunas |
| QA-04 conta sem perfil | removida com processo vivo do SID | processo vivo ou consulta não confiável ⇒ preservada |
| QA-05 AD | prazo da rodada e ESC só antes do lastLogon | antes da topologia, de cada busca e dos grupos (`AD_PRAZO_ESGOTADO`, `AD_CANCELADO`); a revalidação tem prazo próprio |
| QA-06 duração | relógio civil e `hh:mm:ss` (negativa com ajuste do relógio; "dava a volta" em 24 h) | relógio MONOTÔNICO, `[d.]hh:mm:ss`, igual no console, no JSON e no HTML |
| QA-07 histórico | a última avaliação (até uma vazia) reescrevia plano e totais | todos os planos da sessão no histórico; totais da sessão nunca diminuem |
| QA-08 cabeçalho | "PARCIAL — perfis preservados" mesmo depois de remoções | "PARCIAL — N removido(s); M não confirmado(s) preservado(s)" |
| Data zero (achado da matriz A10) | último uso local "zero"/sentinela (1601-01-01, `DateTime.MinValue`) contava como uso muito antigo ⇒ Local >365 dias, SEM backup | ausência de prova (`SemFonte`): preservado como indeterminado |

### 0.78.B Relatório final: um snapshot, três formatos

- A execução é **fechada uma vez** (snapshot imutável, esquema 2) e o resumo do
  console, o JSON e o HTML saem dele — nada do Windows, do AD ou dos navegadores
  é consultado de novo para gerar artefatos.
- Ordem do resumo: resultado e motivos, código de saída, reinício pendente;
  REALIZADO × SIMULADO (arquivos, tamanho, perfis, **contas locais à parte**,
  backups); módulos com duração e próximo passo; etapas das políticas; backups
  com manifesto, hash e limites (**restauração NÃO testada**); erros e avisos;
  artefatos. "Tamanho" é a soma dos arquivos removidos; a variação do espaço
  livre do disco **não é medida**.
- **JSON**: todos os campos de sempre, com o mesmo nome e significado
  (`Duration` agora monotônica e no formato `[d.]hh:mm:ss`), mais `Esquema`,
  `Resultado`, `Tempo`, `MetricasSimuladas`, `MetricasSessao`, `Operacoes`,
  `HistoricoPoliticas`, `Backups`, `Privacidade` e `Artefatos`. A publicação
  continua transacional (`.tmp` → conferência → nome final).
- **HTML (opcional)**: `-RelatorioHtml` ou `GerarRelatorioHtml=true` grava
  `Manutencao_Windows_<RunId>.html` ao lado do log. Autocontido e offline (sem
  CDN, sem envio), tudo escapado, um único script fixo autorizado por hash na
  CSP, filtros com alternativa sem JavaScript, detalhes expansíveis, foco
  visível, impressão A4. Falha do HTML é declarada e não altera JSON, log, status
  nem código de saída; "publicado" só aparece com o arquivo confirmado.
- **Privacidade**: o JSON e o HTML locais são relatórios de AUDITORIA e contêm
  identidades (contas, SIDs, caminhos, computador, domínio) — o próprio arquivo
  declara isso e o acesso esperado. A telemetria (opcional) é outro corpo, com
  identidades mascaradas.

```powershell
.\Manutencao-Windows.ps1 -Modo Simulacao -RelatorioJson -RelatorioHtml -NaoPausar
```

### 0.78.C Tela principal (proposta `Proposta-painel-relatorio-v7.7.0.html`)

- "Windows 11 · PC · IP · Administrador"; "Domínio da máquina:" (o domínio DNS)
  e "Conta da sessão:" (em janelas estreitas, "Máquina:" e "Sessão:");
  "Segurança do dispositivo" com "Consulta às HH:mm · há N min · válida até
  HH:mm · somente leitura" (a validade da rc4 continua; sem espaço, sai sem
  "somente leitura"); itens como item → estado → texto; regras como regra |
  backup ("SEM BACKUP") | nota; subtítulos das opções 2, 9 e 14 quando cabem;
  rodapé "Diagnóstico e evidências completos: opção 7 · Log: <arquivo>".
- **Recurso ASCII**: `TelaAscii=true` no `config.json` ou `MW_TELA_ASCII=1`
  (ou console cuja codificação não representa `─` e `·`) troca cada símbolo
  gráfico por UM caractere ASCII (`─`→`-`, `·`→`|`, `—`→`-`, `→`→`>`…), sem
  mudar o alinhamento; letras acentuadas ficam. `NO_COLOR` continua valendo.
  Nada no terminal é alterado.

### 0.78.D Testes

- `Tests\Invoke-TestesRevisao780.ps1` (nova, 65 casos): grupo Q reproduz QA-01
  a QA-08 (falham na 7.7.0); V = paridade com a 7.7.0 (toda função alterada
  declarada em `Tests\Alteracoes-Declaradas.ps1`); A10 bordas das políticas;
  A11 tela; A12 relatório; A13 release. A inspeção real do console e do HTML
  está em `Tests/TESTES-MANUAIS.md`, seção **Y** (NÃO TESTADO).
- Testes de tela anteriores atualizados para a proposta HTML, cada mudança
  comentada com `# 7.8 —` no próprio caso; nenhum caso removido nem afrouxado.

```powershell
powershell.exe -NoProfile -File .\Tests\Invoke-TestesRevisao780.ps1    # 7.8: QA-01..08, paridade, A10–A13
```

---

## 0.77 Versão 7.7.0 — módulo empacotado, telemetria sem trava, testes sobre objetos e Pester

Acrescenta às seções 0.76 e 0, que continuam valendo: **a lógica da manutenção
não mudou** — das 323 funções da 7.6.0, 321 têm o texto idêntico; as 2 alteradas
estão declaradas no `CHANGELOG-v7.7.0.md` (arquivos de código conferidos na
assinatura; ordem trava × telemetria). Parâmetros, tarefas, códigos de saída,
chaves de configuração e a tela são os mesmos; o único padrão alterado é
`TelemetriaTimeoutSegundos` (5 → 2 s). Detalhes, resultados e limites:
`CHANGELOG-v7.7.0.md`.

### 0.77.A Pacote com o módulo empacotado

| | Fonte (repositório) | Pacote entregue (ZIP) |
|---|---|---|
| `Modulo\ManutencaoWindows\` | `.psd1`, `.psm1` (carrega `Privado\*.ps1` na ordem declarada) e `Privado\` (21 arquivos) | **só** `.psd1` e `.psm1`: os 21 arquivos concatenados na mesma ordem, sem alteração |

- O `.psm1` do pacote é GERADO por `Tools\New-BundleModulo.ps1` (o `New-Pacote`
  o chama): cada arquivo de origem vira uma região
  `#region <arquivo> sha256=<hash>` … `#endregion <arquivo>` com o texto
  inalterado, e o gerador confere cada região contra a fonte (texto, SHA-256,
  número de funções, exportação). **Edite sempre a fonte** e gere o pacote.
- O `New-Pacote` monta o pacote numa pasta temporária e roda o `Test-Pacote`,
  a assinatura (se houver certificado) e **todas as suítes sobre o pacote
  montado** — o que é entregue —, nunca sobre a fonte.
- Ganho medido nesta máquina (sem assinatura): importação ~7% mais rápida no
  Windows PowerShell 5.1 (596 → 555 ms) e ~22% no PowerShell 7 (280 → 218 ms).
  Com `AllSigned`, 1 arquivo de código do módulo a verificar em vez de 22
  (`.psm1` + 21 de `Privado`; não medido).
- `ExigirAssinaturaValida` e `Tools\Set-AssinaturaPacote.ps1` cobrem entrada +
  manifesto + `.psm1` empacotado. (Achado da rodada: sem a correção, no pacote
  empacotado a verificação de assinatura veria **só a entrada**.)

### 0.77.B Telemetria: a trava sai antes do envio

Pedido: envio assíncrono (`Start-Job`/`Start-ThreadJob`). Medido: os dois
morrem com o processo do PowerShell — como o envio é o último passo antes de a
ferramenta terminar, ele seria perdido —, e `Start-ThreadJob` não existe no
Windows PowerShell 5.1 sem instalar módulo. Decisão do solicitante: envio
síncrono, porém

- a **trava de execução é liberada antes do envio** (na 7.6 o envio já vinha
  depois da liberação no caminho normal, mas **com a trava presa no caminho de
  exceção**): um coletor lento ou fora do ar não segura outra execução;
- prazo padrão **2 s** (antes 5; faixa 1–30). Um valor definido no
  `config.json` continua valendo.

### 0.77.C Testes

- **Sem captura de tela.** `Tests\Transcricoes\` (367 arquivos, 7,3 MB — 66% da
  pasta do pacote anterior) e as ferramentas de captura
  (`Invoke-CapturaConsole`, `Invoke-CapturaWindowsTerminal`,
  `Invoke-CapturaTelas750`, `Show-FixturasPainel`) saíram do pacote; continuam
  nos ZIPs anteriores (por exemplo, `Manutencao-Windows-v7.6.0.zip`), como
  registro. Nenhuma suíte do gate as usava.
- **Asserções sobre objetos.** As suítes da tela verificam o modelo
  (`Format-TelaPrincipal`: cada linha é uma lista de segmentos `{T, C}`;
  layout, largura, páginas) e as mensagens do console como registros (um objeto
  por `Write-Host`, com texto e cor) — auxiliares em `Tests\TelaObjetos.ps1`.
  Nenhuma suíte junta a tela ou o console num texto (o caso O1 da suíte 770
  confere pelo parser). IDs e critérios dos casos mantidos.
- **Pester 3.4.0** (o que acompanha o Windows; nada é instalado):
  `Invoke-Tests`, `Invoke-TestesLogica` e `Invoke-TestesRegressao` rodam pelo
  Pester, um `It` por caso (`Tests\Windows.Tests.ps1`, `Logica.Tests.ps1`,
  `Regressao.Tests.ps1`); o runner confere Pester × harness e devolve 0 ou 1.
  As outras 12 suítes do gate continuam no harness.
- **Relatório consolidado NUnit 2.5 e JUnit** de todas as suítes do gate:
  `Tests\Resultados\relatorio-nunit.xml` e `relatorio-junit.xml`
  (`Tools\Export-RelatorioTestes.ps1`, chamado pelo `New-Pacote`), conferidos
  pelo `Test-Pacote -VerificarResultados`. Sem nome de máquina, usuário ou
  caminho local.

```powershell
powershell.exe -NoProfile -File .\Tests\Invoke-TestesLogica.ps1        # pelo Pester 3.4.0 (mesmos parâmetros de antes)
powershell.exe -NoProfile -File .\Tests\Invoke-TestesRevisao770.ps1    # 7.7: bundle, telemetria, Pester, relatórios, objetos, paridade
powershell.exe -NoProfile -File .\Tools\Export-RelatorioTestes.ps1     # NUnit/JUnit a partir de Tests\Resultados
```

---

## 0.76 Versão 7.6.0 — módulo, pré-voo, coleta paralela, hook, telemetria e assinatura

Acrescenta à seção 0 (7.5.0), que continua valendo integralmente para as
políticas de perfis: a lógica da manutenção NÃO mudou (das 302 funções da
7.5.0, 292 têm o texto idêntico; as 10 alteradas estão declaradas no
`CHANGELOG-v7.6.0.md`). Detalhes, resultados e limites: `CHANGELOG-v7.6.0.md`.

### 0.76.A Módulo

`Manutencao-Windows.ps1` virou a **entrada fina** (ajuda, parâmetros,
diagnóstico do launcher) e importa `Modulo\ManutencaoWindows\ManutencaoWindows.psd1`;
a lógica está em `Modulo\ManutencaoWindows\Privado\*.ps1` (as seções do script
anterior, na mesma ordem; no pacote da 7.7, num único `.psm1` — 0.77.A). **Copie sempre a pasta inteira** — sem o módulo, a
entrada termina com código 1 ("Módulo da ferramenta não carregado"). O modo de
uso, os parâmetros, as tarefas e o `.bat` são os mesmos. Para quem quiser usar
as funções de decisão em outros scripts, o módulo exporta a entrada
(`Invoke-ManutencaoWindows`) e só funções PURAS (`Get-DecisaoPoliticaPerfil`,
`Get-AvaliacaoAtividadeAD`, `Get-MapaCores`…); executores ficam internos.

### 0.76.B Pré-voo (Corporativo) e código 10

Antes de qualquer alteração, só os requisitos das tarefas PEDIDAS são
verificados — e a execução **aborta só se uma tarefa pedida depende do requisito
ausente**:

| Requisito | Exigido por | Falha ⇒ |
|---|---|---|
| Administrador | limpezas de sistema (`Hora`, `WindowsTemp`, `Prefetch`), servicing, remoções de perfis, certificados UEFI — e portanto `Tudo` | **2** |
| AD acessível (leitura do rootDSE em até 3 s) | `RemoverPerfisAD9Meses`, `RemoverPerfisInativosAD` | **10** |
| Secure Boot ativo | `AtualizarCertificadosUEFI` | **10** |

Leituras (`Diagnostico`, `AuditoriaUsuarios`, `AvaliarPerfisInativos`,
`AvaliarInativosAD`) e limpezas do próprio perfil (`UserTemp`, `Navegadores`)
não exigem nada. TPM: informativo. O resultado vai para `PreVoo_<RunId>.json`
(pasta do log), para o relatório JSON (`PreVoo`) e, quando aborta, para uma
linha `PREVOO|{json}` no console (fácil de capturar no RMM).

> ⚠️ **Mudança de comportamento:** na 7.5, o Corporativo sem administrador
> rodava degradado (0/4 na maioria dos casos). Agora, com qualquer tarefa que
> exige administrador, **termina com 2 antes de alterar qualquer coisa**. Rode
> como SYSTEM/administrador ou peça só tarefas que não exigem admin.

### 0.76.C Elevação no menu

Opção `[ADM]` (5, 8, 11, 12, 13, 14) escolhida sem elevação pergunta se deve
reiniciar como administrador: **S** abre o UAC e a instância elevada assume
(o menu reaparece nela); **N**, UAC recusado ou falha ⇒ a opção é cancelada e
nada roda. O Corporativo nunca abre UAC.

### 0.76.D Coleta paralela

No PowerShell 7, a leitura de `lastLogon` nos controladores de domínio roda em
paralelo (`ForEach-Object -Parallel`, até 8 simultâneas, com prazo total);
resultados e decisões são os mesmos da leitura sequencial. No Windows
PowerShell 5.1 continua sequencial. Desligar: `"ColetaParalela": false`.

### 0.76.E Telemetria (desligada por padrão)

```json
"TelemetriaHabilitada": true,
"TelemetriaUrl": "https://elastic.empresa.exemplo/manutencao-windows/_doc",
"TelemetriaVariavelToken": "MW_TELEMETRIA_TOKEN",
"TelemetriaMascararIdentidade": true,
"TelemetriaTimeoutSegundos": 2
```

- Ao fim de cada execução, um POST JSON (resumo, pré-voo e o relatório JSON
  publicado). **https** obrigatório (http só para `localhost`); nada de
  usuário/senha na URL.
- O token fica numa **variável de ambiente** (o `config.json` guarda só o nome
  dela) e vai em `Authorization: Bearer`; nunca aparece no log.
- Identidades mascaradas por padrão (pseudônimos estáveis; SID mantém o RID;
  IPv4 → `x.x.x.x`).
- Simulação não envia. Falha no envio é só um AVISO: nunca muda o resultado
  nem o código de saída.
- **Destino:** o Elasticsearch (`/<índice>/_doc`) aceita o JSON direto. Loki e
  Zabbix exigem formatos próprios: aponte para um coletor intermediário
  (Vector, Fluent Bit, Grafana Alloy, Logstash, n8n) que converta.

### 0.76.F Hook de commit (para quem mantém o projeto num repositório git)

Não é instalado automaticamente. Para instalar:

```powershell
.\Tools\Install-GitHooks.ps1                 # grava .git\hooks\pre-commit
.\Tools\Install-GitHooks.ps1 -Modo HooksPath # ou: core.hooksPath = <projeto>/Tools/Hooks
```

A cada commit com arquivos do projeto, a versão **staged** passa pelo
`Tools\Test-Pacote.ps1` e pelo `Tools\Compare-Contrato.ps1 -FalharEmQuebra`
(staged × último commit); reprovação ou quebra de contrato recusa o commit.
Quebra intencional (versão maior): `$env:MW_PERMITIR_QUEBRA_CONTRATO='1'`
(erro de sintaxe nunca é liberado). `git commit --no-verify` pula qualquer
hook — repita as duas verificações no CI.

### 0.76.G Pacote assinado

```powershell
.\Tools\New-Pacote.ps1 -CertificadoThumbprint <thumbprint> -TimestampServer <url do carimbo de tempo>
```

Assina (SHA-256) a entrada, o manifesto e o módulo (na 7.7, o `.psm1`
empacotado; até a 7.6, também `Privado\*.ps1`) ANTES dos testes, e gera o catálogo `ManutencaoWindows.cat` (pacote inteiro, inclusive
`.bat` e `config.json`) assinado. O `Test-Pacote` recusa pacote meio-assinado
ou com assinatura inválida. Nos endpoints: `AllSigned` por GPO com o
certificado em "Fornecedores Confiáveis" (seção 4, "Política de execução").
Esta entrega **não** está assinada.

---

Onde houver conflito, vale esta seção 0; abaixo dela, 0.R8 … 0.R1 continuam
valendo no que esta não mudou (as regras de backup e da política AD da rc8 foram
SUBSTITUÍDAS). Detalhes e evidências: `CHANGELOG-v7.5.0.md` e
`RELATORIO-ACEITE-v7.5.0.md`.

### 0.A Regras e precedência

```
se uso local > 365 dias:        Local365  (SEM backup)
senão se logon no AD > 9 meses: AD9Meses  (SEM backup; conta no AD preservada)
senão se uso local > 180 dias:  Local180  (backup VERIFICADO obrigatório)
senão: preservar
```

| Regra | Chave (padrão `false`) | Tarefa corporativa | Menu (opção 5) |
|---|---|---|---|
| todas — só avaliar | — | `AvaliarPerfisInativos` | 1 |
| Local180 | `PermitirPoliticaLocal180` + `DestinoBackup` | `RemoverPerfisLocal180` | 2 |
| AD9Meses | `PermitirPoliticaAD9Meses` + `PermitirRemoverPerfilDominio` | `RemoverPerfisAD9Meses` | 3 (atalho 13) |
| Local365 | `PermitirPoliticaLocal365` | `RemoverPerfisLocal365` | 4 |
| todas as autorizadas | as de cada regra | — | 5 |

Sempre exigidas para remover: `VersaoConfig=2` e `ExcluirContasLocais=true`;
identidade LOCAL também `PermitirRemoverContaLocal` (conta e perfil saem juntos
e o plano mostra as duas ações). Entra ID continua preservado.

- UMA regra efetiva por SID (decisão única `Get-DecisaoPoliticaPerfil`, usada do
  menu à revalidação). Regra satisfeita sem permissão = **bloqueio explícito**
  (`NaoAutorizado`), sem cair em outra regra. A opção escolhida só filtra.
- **AD indisponível não é AD inativo**; **sem histórico local não é inativo**.
  O AD9Meses independe do uso local, mas sessão, perfil carregado, processos e
  as demais proteções bloqueiam sempre.
- Contas locais sem perfil: só Local365 e só com `LastLogon` confiável.
- Nada é gravado no AD (nenhuma escrita LDAP, nenhum cmdlet de alteração).
- Abertura da ferramenta e manutenção completa **só avaliam**. Interativo:
  tabela → seleção → plano → `EXCLUIR <n>`. Automação sem autorização: `BLOQUEADO`.
- Revalidação antes da primeira alteração e depois do backup; regra diferente
  da confirmada ⇒ `[REPLANEJAR]` (com backup nunca vira sem backup).

### 0.B Evidências

- **Uso local:** `Win32_UserProfile.LastUseTime` ou `LastLogon` da conta local
  (confiáveis; erram para mais recente). `NTUSER.DAT`/carimbo da pasta só
  tornam a data mais recente; o log de eventos não é usado (ausência de evento
  não prova ausência de logon).
- **AD:** SID exato, TODOS os DCs do domínio do SID, maior `lastLogon`
  (`lastLogonTimestamp` sozinho não basta), 9 meses de CALENDÁRIO em UTC.
  Cobertura, validade dos dados e atividade são avaliadas separadamente;
  qualquer lacuna ⇒ sem AD9Meses.
- **Privilégio no AD:** `tokenGroups` (associação transitiva) + grupo primário
  contra os grupos protegidos do domínio, da raiz da floresta e BUILTIN, mais
  `SidsProtegidosAdicionais`; `adminCount=1` é veto, ausente/0 não prova nada;
  erro ou floresta com vários domínios ⇒ indeterminado (preserva).

### 0.C Backup da Local180

Destino (`DestinoBackup`, Configurações → 11) validado; espaço livre e tamanho
da origem precisam ser CONHECIDOS; arquivos só na nuvem ou EFS bloqueiam.
Cópia em `<destino>.parcial` → verificação origem × cópia → publicação com o
nome final + `<destino>.manifesto.json` (SHA-256 no log). Falha = nenhuma
remoção. Limites: ACLs/proprietário não copiados; ADS copiados e não
verificados; junções/links não seguidos; restauração não testada aqui.

### 0.D Configuração (migração)

`config.json` sem `VersaoConfig` (rc8 e anteriores) continua carregando, mas
**todas as regras de exclusão ficam `[MIGRACAO]`** — configuração antiga não é
consentimento. Para migrar: `"VersaoConfig": 2` e as chaves da tabela 0.A.
Legadas (só aviso, não autorizam nada): `ExcluirInativos365SemBackup`,
`PermitirRemoverPerfisInativosAD`, `CriarBackupPerfil`; `PerfisInativosADSemBackup=false`
bloqueia a AD9Meses e `DiasInatividade`/`-DiasInatividade` ≠ 180 bloqueia a
Local180 até serem removidos. Tarefas legadas: `ExcluirInativos365` =
`RemoverPerfisLocal365`; `RemoverPerfisInativosAD` = `RemoverPerfisAD9Meses`;
`AvaliarInativosAD` = avaliação da AD9Meses. Novas chaves: `SidsProtegidosAdicionais`
(SIDs sempre protegidos) e `TemaCores`. `Config\config.schema.json` (JSON Schema, gerado do
esquema do script) ajuda editores; a validação que vale é a do script.

### 0.E Tela e cores

Título "Manutenção Windows 7.5"; resumo das políticas na tela principal (o
backup de cada regra e "Sem backup" nunca somem); opção 5 = submenu das
políticas com `[SOMENTE LEITURA]` / `[BLOQUEADO] só avalia: …` / `[HABILITADA]`;
tabela de candidatos agrupada por estado e paginada (`[Página x/y]`, P/A/0);
`(+N: ver 7)` diz onde está o resto. **Cores** (`TemaCores`, Configurações → 13):
`Auto` valida cada cor (≥ 4,5:1) contra a paleta lida do console; onde a paleta
não é legível (Windows Terminal, VS Code) o Auto fica **sem cores** — escolha
`Claro` ou `Escuro` conforme o esquema; `SemCores` e `NO_COLOR` desligam tudo.
O terminal nunca é alterado; o estado está sempre no texto.

O gate tem **13 suítes** (nova: `Tests\Invoke-TestesRevisao750.ps1`).

---

## 0.R8 Revisão 7.4.0-rc8 — backup por política, administradores e IP na tela (backup e política AD SUBSTITUÍDOS pela seção 0)

Vale no que a seção 0 (7.5) não mudou — a tabela de backup abaixo e as chaves da
política AD foram substituídas. Detalhes: `CHANGELOG-v7.4.0-rc8.md`.

**Backup (decisões do solicitante, 28/09/2026):**

| Política | Quando remove | Backup |
|---|---|---|
| Exclusão assistida (opção 5) — sem uso há mais de `DiasInatividade` (180) | só com seleção e `EXCLUIR <n>` | **obrigatório e verificado** (`CriarBackupPerfil=true` + `DestinoBackup`; Configurações, item 11). Sem isso a opção 5 fica bloqueada `[BACKUP]` |
| Perfis AD inativos há mais de 9 meses (opção 13 / `RemoverPerfisInativosAD`) | só com as chaves da seção 0.R6.A | **sem backup** por padrão (`PerfisInativosADSemBackup=true`); `false` exige backup. A conta no AD é preservada |
| Inativos há mais de 365 dias (tarefa `ExcluirInativos365`, depreciada) | só pela tarefa, com as duas travas | sem backup (inalterado) |

**Pasta e chave:** toda remoção usa `Win32_UserProfile.Delete()` (pasta + chave
`ProfileList`), remove a chave residual só quando confere, e só declara sucesso com
pasta, chave e registro do perfil ausentes.

**Nunca removidos:** membros (diretos ou aninhados) de Administradores e dos demais
grupos locais privilegiados (Power Users, Operadores de contas/servidor/impressão/
backup, Administradores do Hyper-V); contas de domínio com `adminCount=1` no AD
(Domain/Enterprise/Schema Admins, operadores...), em todas as políticas — privilégio
não verificável preserva o perfil; RID 500–504, contas internas e a conta em execução.

**Tela:** o IP da máquina aparece na 2ª linha (`Windows 11 | PC-EXEMPLO | IP
192.168.0.10 | Administrador`); a lista completa fica nos detalhes da opção 7. A coleta
é local (sem enviar pacotes), na inicialização e na opção 7.

O gate tem **12 suítes** (nova: `Tests\Invoke-TestesRevisaoRc8.ps1`). Parâmetros,
códigos de saída, tarefas e chaves de configuração iguais aos da rc7; muda só o
padrão de `PerfisInativosADSemBackup` (false → true).

---

## 0.R7 Revisão 7.4.0-rc7 — tela da proposta visual e revalidação dos pedidos (continua valendo)

Vale no que as seções 0 (7.5) e 0.R8 não mudaram — a rc8 acrescentou o IP à 2ª linha do
cabeçalho. Detalhes, revalidação item a item e mudanças de contrato dos testes:
`CHANGELOG-v7.4.0-rc7.md`.

- **Tela principal** refeita conforme `Proposta-painel-principal.svg`: título à
  esquerda e `v<versão> • Interface técnica` à direita; `Windows 11 | PC-EXEMPLO |
  Administrador` na 2ª linha; separadores discretos `─`; "Segurança do sistema" com
  "Última consulta: HH:mm • há N min; válida até HH:mm" alinhada à direita; itens
  "TPM 2.0 | Pronto para uso"; dica "7: nova consulta e detalhes. Nenhuma atualização
  é iniciada pelo painel."; rótulos da proposta; ciano só em títulos e na opção 7;
  notas inteiras na cor do estado; "0 Sair" alinhado com o 9; "Log: … • caminho
  completo nos detalhes"; prompt em ciano. A opção 13 continua sendo a política AD
  (rc6); identidade e contexto de domínio continuam no cabeçalho.
- **Correções da revalidação:** `msDS-isRODC` (atributo construído) passa a ser
  pedido explicitamente; `Test-RelatorioSuite` em modo gate sem contrato reprova
  (dispensa só explícita com `-SemContrato`).
- O gate tem **11 suítes** (nova: `Tests\Invoke-TestesRevisaoRc7.ps1`). Parâmetros,
  códigos de saída, tarefas e chaves de configuração **idênticos** aos da rc6
  (`Tools\Compare-Contrato.ps1`).

---

## 0.R6 Revisão 7.4.0-rc6 — QA da rc5, política AD de nove meses e contexto de domínio (continua valendo)

As seções 11 a 20 deste README são **históricas**. Vale no que as seções 0 (rc8) e 0.R7 não
mudaram — a tela da seção 0.R6.C foi redesenhada na rc7; o padrão de backup da política AD mudou na rc8. Achados, esperado × obtido e
limites: `CHANGELOG-v7.4.0-rc6.md`.

### 0.R6.A Política `Inativos9MesesAD` (nova)

Remove **somente o perfil LOCAL** (pasta + associação ProfileList desta máquina)
de uma **conta de domínio** quando as DUAS condições valem, ambas com
comparação estrita:

```text
limite = agora validado (UTC) − 9 meses de calendário   (AddMonths(-9); não é 270 dias)
elegível = uso LOCAL < limite  E  logon no AD < limite  E  todas as proteções aprovadas
```

- **A conta no AD nunca é alterada** (nenhum Remove-ADUser/Disable-ADAccount ou
  gravação LDAP). A política nunca remove conta local; contas locais, órfãs e
  Entra ID ficam **fora do escopo** (`[ESCOPO]`).
- **Identidade por SID:** busca exata por `objectSid`; SID em `sIDHistory`,
  homônimos, objeto ausente ou SID divergente num DC => perfil preservado.
- **Logon no AD:** `lastLogon` lido em **todos** os controladores do domínio do
  SID (inclusive RODC), vale o **maior**; `lastLogonTimestamp` (replicado,
  defasado) só serve para preservar. Zero/nulo = sem prova. Qualquer DC sem
  resposta, tempo esgotado, acesso negado, DNS/domínio não resolvido ou
  cancelamento (ESC) => **Desconhecido** e perfil preservado. Uma evidência
  recente basta para preservar. Conta **desabilitada não é "inativa"**: Enabled
  é registrado à parte; `ExigirContaADDesabilitada=true` só **acrescenta** a
  exigência.
- **Relógio:** usa a referência temporal validada; sem ela o limite nem é
  calculado (`[RELOGIO]`) e o AD não é consultado. Datas futuras/ilegíveis bloqueiam.
- **Leitura AD:** `System.DirectoryServices(.Protocols)` do próprio .NET, com as
  credenciais do processo (Negotiate, assinatura e selagem LDAP). Não exige RSAT,
  não instala nada, não guarda senha e não desativa validação. Consultas
  sequenciais, tempo-limite por operação, descoberta de DCs uma vez por rodada
  (cache só da rodada; a revalidação redescobre tudo) e teto total.
- **Remoção:** cada alvo é revalidado (identidade, uso local, AD, relógio,
  sessões, processos, administradores, dependências, caminho) antes do backup,
  depois dele e imediatamente antes de remover. Processos **nunca** são
  encerrados. Pós-condição conferida por SID e caminho.
- **Janela residual:** a leitura do AD e a remoção local não são atômicas — um
  logon entre a última revalidação e a remoção (segundos) não é detectado.

Uso:

| Onde | O que faz |
|---|---|
| Menu Técnico, opção **13** | sem autorização: **só avalia** (o motivo aparece no menu e no log); autorizado: lista os alvos, a política de backup e que o objeto AD permanece, e exige digitar `EXCLUIR <n>` |
| `-Modo Corporativo -Tarefas AvaliarInativosAD` | só avaliação (nunca remove) |
| `-Modo Corporativo -Tarefas RemoverPerfisInativosAD` | remove os alvos autorizados; sem autorização => `BLOQUEADO` |
| `-Simular` / `-Modo Simulacao` | mesmo fluxo e revalidações; nada removido, nenhum backup criado |

Nunca roda na preparação, na manutenção completa (opção 2), em `Tudo` nem na
simulação geral (opção 9).

Autorização **cumulativa** (todas as chaves, no `config.json`):

```json
"ExcluirContasLocais": true,
"PermitirRemoverPerfilDominio": true,
"PermitirRemoverPerfisInativosAD": true,
"CriarBackupPerfil": true,
"DestinoBackup": "D:\\BackupPerfis"
```

| Chave nova | Padrão | Faixa | Efeito |
|---|---|---|---|
| `PermitirRemoverPerfisInativosAD` | `false` | — | trava PRÓPRIA da política AD (as chaves da 365 não a ativam) |
| `PerfisInativosADSemBackup` | `true` (rc8; era `false`) | — | remover SEM backup (padrão desde a rc8); `false` exige backup, senão `[BACKUP]` bloqueia |
| `ExigirContaADDesabilitada` | `false` | — | acrescenta a exigência de conta desabilitada no AD |
| `TimeoutConsultaADSegundos` | 15 | 1–120 | tempo-limite de cada operação LDAP |
| `MaxControladoresConsultaAD` | 50 | 1–500 | DCs além do limite = cobertura incompleta (preserva) |
| `TempoMaximoAvaliacaoADMinutos` | 30 | 1–240 | teto da rodada; esgotado = preserva o restante |

Relatório JSON: `PoliticaInativosAD` com modo, limite, status da consulta
(`NaoConsultada`/`Completa`/`Parcial`/`Indisponivel`/`Falha`), autorização,
backup, contadores distintos (fora do escopo, bloqueados, consultados, ativos
no AD, desconhecidos, falhas AD, candidatos, autorizados, simulados, removidos,
abortados, falhas) e, por alvo, SID, caminho, tipo, limite, último uso local,
evidência AD (domínio, origem, objeto, Enabled, maior logon e fonte, DCs
esperados/respondentes/sem resposta, RODCs), motivos, backup, ação e
pós-condição. Log: linhas `AD9M | …` por alvo.

### 0.R6.B Migração e depreciação

| Antes (rc5) | rc6 |
|---|---|
| Opção 13 = política de 365 dias | opção 13 = política AD (avaliar/remover); a 365 **saiu do menu** |
| Tarefa `ExcluirInativos365` | continua funcionando, **depreciada**: registra AVISO; será removida numa versão futura. Ela exclui SEM backup e inclui contas locais sem perfil — nada disso foi herdado pela política nova |
| Chaves `ExcluirContasLocais` + `ExcluirInativos365SemBackup` + `PermitirRemoverPerfilDominio` | **não** ativam a política AD: sem `PermitirRemoverPerfisInativosAD=true` ela fica em `[TRAVA]` (menu só avalia; tarefa `BLOQUEADO`) |
| `config.json` antigo | continua válido; chaves novas assumem os padrões (tudo desligado). `Test-ConfigCoerencia` avisa quando a política AD está ligada sem pré-requisitos, sem backup, ou quando a 365 depreciada está ligada |

### 0.R6.C Tela (menu Técnico)

Contexto da identidade logo abaixo dela, sem deduções (dados fictícios, 120 colunas):

```
 Manutenção Windows Unificada                                                  v7.4.0-rc6
 PC-EXEMPLO | Windows 11 | Técnico
 Usuário da sessão: EMPRESA\maria
 Executando como: EMPRESA\suporte.admin | Administrador
 Domínio/autoridade: EMPRESA | Computador: AD empresa.exemplo | Consulta AD: não feita
```

- **Domínio/autoridade** = o que a sessão WTS informa (conta local =
  "PC-EXEMPLO (conta local)"; sessão 0 = "sem sessão interativa").
- **Computador** = ingresso real (`Win32_ComputerSystem`): "AD <nome DNS>",
  "Microsoft Entra ID", "híbrido", "grupo de trabalho …" ou "ingresso não
  verificado" — nunca um FQDN montado a partir do NetBIOS.
- **Consulta AD** = resultado da última avaliação explícita (opção 13): não
  feita, completa, PARCIAL, indisponível ou FALHOU — nunca inferido por logon em
  cache nem pelo ingresso. Redesenhar a tela não consulta WTS, AD, TPM nem rede.
- 100/120 colunas: dois grupos de menu lado a lado; 80: uma coluna, rótulos
  curtos ("Autoridade:", "Máquina:"). Títulos em caixa normal, ciano só em
  títulos; amarelo = pendência/bloqueio; verde = sucesso comprovado; vermelho =
  falha; sempre com texto equivalente.
- Janela baixa: **paginação** — cabeçalho, identidade e alertas fixos em toda
  página; `P` avança; os números 0–14 valem em qualquer página.
- Opção 7: contexto completo, resumo da última avaliação AD (até 8 alvos) e o
  **texto completo** de toda nota que o menu abrevia ("1º motivo (+N)"), com as
  chaves de configuração que travam a opção 13.

### 0.R6.D Gate de testes (achados Q5-03 e Q5-04 do QA da rc5)

- **Contrato versionado** `Tests\contrato-suites.json`: por suíte, SHA-256 do
  arquivo, grupos, IDs obrigatórios e parâmetros fixos (sementes). O gate
  reprova execução **filtrada/parcial** (`Execucao.Completa=false`), casos
  ausentes, fora do contrato ou duplicados — mesmo com contadores coerentes.
  Sem contrato, todo relatório do gate reprova. `Test-Pacote` confere o contrato
  contra o código (hash de cada suíte e IDs literais de `Test-Caso`).
- `DataUtc` precisa ser ISO 8601 em UTC (`AAAA-MM-DDThh:mm:ss[.fffffff]Z`, data
  existente; DateTime do PowerShell 7 só com Kind=Utc). `Casos` precisa ser
  **lista** JSON (lista de um caso é aceita; objeto único reprova).
- Atualizar o contrato (só depois de rodar TODAS as suítes, completas e verdes,
  nas duas edições; remoção de caso exige justificativa):

```powershell
pwsh -NoProfile -File .\Tools\Update-ContratoSuites.ps1 -SomenteMostrar
pwsh -NoProfile -File .\Tools\Update-ContratoSuites.ps1   # grava Tests\contrato-suites.json
```

O gate tem **10 suítes** (nova: `Tests\Invoke-TestesRevisaoRc6.ps1`, grupos W1–W7).

### 0.R6.E Compatibilidade

`Tools\Compare-Contrato.ps1` rc5 → rc6: parâmetros 13 → 13 e códigos de saída
10 → 10 (inalterados); tarefas 15 → 17 (`AvaliarInativosAD`,
`RemoverPerfisInativosAD`); chaves 44 → 50 (as seis da tabela 0.A, todas com
padrão seguro). Funções 237 → 257, nenhuma removida
(`Tests\baseline-funcoes-v7.4.0-rc5.txt`). Mudanças de comportamento: opção 13,
depreciação da 365, contexto no cabeçalho, paginação, relatório JSON
(`PoliticaInativosAD`, `Depth 8`) e o gate.

### 0.R6.F Limites (NÃO TESTADO)

- **Sem laboratório AD:** a consulta real (descoberta de floresta/confianças,
  `msDS-isRODC`, bind Negotiate com assinatura/selagem, busca binária por
  `objectSid`/`sIDHistory`, leitura `<GUID=…>` por DC) **nunca foi executada**
  contra um controlador. Só a orquestração e a decisão foram testadas com
  adaptador simulado. Integração e remoção real: seção **S** de
  `Tests/TESTES-MANUAIS.md`. **Não há homologação.**
- Janela residual não atômica (0.A). DCs além de `MaxControladoresConsultaAD`
  ou do teto de tempo deixam os perfis preservados.
- Capturas novas em `Tests/Transcricoes` (rc6; no pacote até a 7.6.0) são do conhost/Windows Terminal
  desta máquina com dados fictícios; Alto Contraste, console herdado e fontes
  raster continuam pendentes (P7–P9, Q9).
- PSScriptAnalyzer não foi executado (não instalado). Sem assinatura Authenticode.

---

## 0.R5 Revisão 7.4.0-rc5 — revisão geral do código (continua valendo)

Vale no que as seções 0 (rc7) e 0.R6 não mudaram. Detalhes: `CHANGELOG-v7.4.0-rc5.md`.

### 0.R5.A O que mudou

| Tema | rc4 | rc5 |
|---|---|---|
| Entradas numéricas | "99999999999" nas Configurações encerrava a ferramenta (ERRO FATAL, código 1); na seleção de perfis reprovava o módulo; "1-2000000000" montava 2 bilhões de itens; no config.json dava código 1 em vez de 7 | nenhuma conversão lança: valores fora da faixa são recusados com mensagem; intervalos são recortados antes de expandir; config.json fora da faixa => código 7 |
| Log de auditoria | "Contexto execução" vinha de `USERDOMAIN\USERNAME` (definíveis por quem inicia o processo) | conta do token do processo, como o cabeçalho "Executando como" |
| Sessões sem SID | só casavam com nome idêntico à pasta; a política 365 nem comparava nomes | nome igual OU pasta `<nome>.<sufixo>`; mesma regra nas três verificações |
| Opção 5 | status contaminado por falhas de operações anteriores; `UsuariosSelecionados` vazio no 5.1 com um perfil | status pelo que a opção fez; contagem correta |
| Empacotamento | ZIP truncado podia ficar no destino; arquivo oculto passava pelo manifesto; validador vinha do pacote verificado | ZIP transacional; ocultos verificados; validador da própria ferramenta; parser 5.1 com verificação de completude |

Parâmetros, códigos de saída, tarefas e chaves de configuração **idênticos** aos da
rc4 (`Tools\Compare-Contrato.ps1`: 0 diferenças). O gate passou a ter **9 suítes** (10 na rc6):

```powershell
powershell.exe -NoProfile -File .\Tests\Invoke-TestesRevisaoRc5.ps1   # rc5: achados da revisão geral (portátil)
```

## 0.R4 Revisão 7.4.0-rc4 — análise crítica da rc3 (continua valendo)

Vale no que as seções 0 (rc6) e 0.R5 não mudaram. Detalhes: `CHANGELOG-v7.4.0-rc4.md` e
`QA-MATRIZ-v7.4.0-rc4.md`.

### 0.R4.A O que mudou

| Tema | rc3 | rc4 |
|---|---|---|
| Relógio | um salto do relógio DURANTE a medição de desvio virava referência válida (âncora em 2028; perfil usado ontem "inativo há mais de 365 dias") | cada amostra da medição é vinculada ao relógio de parede e ao monotônico lidos antes e depois dela; a continuidade é exigida em toda a coleta e até a criação da âncora (tolerância 2 s); amostras precisam concordar e estar no limite. Sem referência vigente, a idade de um perfil "não é comprovada" e ele nunca vira inativo |
| Gate de relatórios | aceitava `Passou=0, Falhou=0, Total=67` com um caso FAIL | validação semântica (`Tools\Test-RelatorioSuite.ps1`, `Test-Pacote -VerificarResultados`): tipos, contadores, reconciliação, resultados desconhecidos e SKIP rejeitados, identidade e hash; independente do manifesto; roda também na cópia extraída do ZIP |
| Identidade | só "Administrador/Sem elevação" | usuário da SESSÃO do processo (WTS) e conta de EXECUÇÃO (token), com privilégio; "Sessão interativa: não disponível" na sessão 0; "Não identificado" em falha; cache e atualização pela opção 7; só exibição (autorizações seguem no SID) |
| Tela inicial | título + linha técnica | título/versão; computador/Windows/interface; identidade e privilégio; alertas; segurança com horário e validade; menu. Build e caminho do log nos detalhes da opção 7 |

### 0.R4.B Tela inicial (dados fictícios)

```
 MANUTENÇÃO WINDOWS UNIFICADA                                      v7.4.0-rc4
 PC-EXEMPLO | Windows 11 | Técnico
 Usuário da sessão: EMPRESA\maria
 Executando como: EMPRESA\suporte.admin | Administrador

 SEGURANÇA DO SISTEMA  Consulta 26/09 14:05 (há 3 min; válida até 14:35)
 [OK]       TPM               2.0, pronto para uso
 ...
```
Com a mesma conta na sessão e na execução: `Usuário (sessão e execução):
EMPRESA\maria | Administrador`. Contas longas quebram a linha (nunca são cortadas).
Em janela baixa, o aviso diz a altura necessária e sugere rolar para cima; nada é
omitido. A garantia de caber sem aviso é >= 80×24 (a 80×20, cenários sem elevação
ou com mensagem pedem 21–22 linhas por causa da linha de identidade).

### 0.R4.C Compatibilidade

Parâmetros, códigos de saída, tarefas e chaves de configuração **idênticos** aos da
rc3 (`Tools\Compare-Contrato.ps1`: 0 diferenças). Mudam: `Measure-DesvioRelogio`
(uma chamada `w32tm` por amostra, `AmostrasDetalhe`), novos códigos de evidência
temporal (`SALTO_MEDICAO`, `AMOSTRA_SEM_VINCULO`, `AMOSTRAS_INSUFICIENTES`,
`AMOSTRAS_DIVERGENTES`), `SEM_REFERENCIA` na inatividade, campos novos em
`EvidenciaTemporal`, o cabeçalho, e `Test-Pacote.ps1`: `-VerificarManifesto` passou
a conferir só integridade — a semântica dos JSON exige `-VerificarResultados`.

### 0.R4.D Testes desta revisão

```powershell
powershell.exe -NoProfile -File .\Tests\Invoke-TestesAnaliseRc3.ps1   # relógio, gate de relatórios, identidade, tela (portátil)
powershell.exe -NoProfile -File .\Tools\Test-RelatorioSuite.ps1       # validação semântica de Tests\Resultados (código de saída)
pwsh -NoProfile -File .\Tools\Test-Pacote.ps1 -VerificarManifesto -VerificarResultados
```
As demais suítes estão em 0.4. **PSScriptAnalyzer não foi executado** (ausente).

### 0.R4.E Limites (NÃO TESTADO)

Tudo foi verificado com simulação e renderização real do console com dados
fictícios; houve só uma leitura real, somente leitura, da identidade da própria
sessão. Pendentes de laboratório (seção **Q** de `Tests/TESTES-MANUAIS.md`): salto
real do relógio durante o `w32tm`, identidades reais (RDP com várias sessões,
RunAs, SYSTEM, tarefa, Entra ID, conta Microsoft), Alto Contraste do Windows,
console herdado, fontes raster, CJK no conhost. Continuam pendentes N, O e P.

---

## 0.R3 Revisão 7.4.0-rc3 — resultado do QA da rc2 (continua valendo)

Vale no que as seções 0 (rc5) e 0.R4 não mudaram. Detalhes: `CHANGELOG-v7.4.0-rc3.md` e
`QA-MATRIZ-v7.4.0-rc3.md`.

### 0.R3.A Achados corrigidos

| Achado | Obtido na rc2 | rc3 |
|---|---|---|
| QA-01 relógio | depois de uma sincronização válida, o relógio do sistema adiantado 2 anos virava a nova referência "validada": evidência CONFIÁVEL, âncora em 2028, nenhuma medição — perfis usados há dias ficavam "com mais de 365 dias" | a âncora é um conjunto coerente (UTC comprovado, instante monotônico, origem, RunId, validade); "agora" = UTC comprovado + tempo monotônico decorrido. Relógio do sistema a mais de `LimiteDesvioRelogioSegundos` (300 s) da referência ⇒ evidência inválida e nova medição (somente leitura); sem nova evidência ⇒ `[RELOGIO]` e **nenhuma exclusão por idade**. Vale para política 365, levantamento manual, revalidação imediata e conta sem perfil. A hora do sistema nunca é alterada por isso |
| QA-02 diagnóstico | só a fonte TPM consultada ⇒ "CONCLUÍDO — TPM, Secure Boot e certificados UEFI consultados" | TPM, Secure Boot e certificados UEFI obrigatórios, com tipos estritos; faltou/não consultou ⇒ PARCIAL citando a fonte |
| QA-03 dependências | sem a fonte de tarefas ⇒ nenhum motivo de bloqueio | serviços e tarefas obrigatórios (disponíveis, consultados, sem erro) ⇒ senão `[DEPENDENCIA_FONTE]` |

### 0.R3.B Console

- **Largura mínima suportada: 40 colunas.** Abaixo disso a tela usa um layout
  mínimo explícito (`[AVISO] Janela estreita (N col.; mínimo 40)`), com todas
  as opções e nenhuma linha passando da largura real. A rc2 "fingia" 40 colunas
  numa janela de 30.
- **Altura:** a compactação da rc2 continua; se ainda não couber, aparece junto
  do prompt `[AVISO] Janela com N linhas: … amplie para M linhas ou mais` —
  com M linhas a mesma tela cabe. Nenhuma opção é removida. 80x24, 100x30,
  120x30 e o encaixe exato 80x20 continuam sem aviso.
- **Redimensionar** a janela e redesenhar usa o tamanho novo; nada é consultado
  de novo. Opção 7 continua somente leitura; opção 12 continua separada.
- **Marcadores** (a cor só reforça; o estado está sempre no texto):

| Marcador | Cor | Significado |
|---|---|---|
| `[OK]` | verde | conforme, comprovado **nesta** consulta |
| `[ANTERIOR]` | cor do tema | era conforme numa consulta antiga ou anterior a uma atualização que falhou — texto "(anterior)" |
| `[AVISO]` | amarelo | consultado e fora do esperado |
| `[PENDENTE]` | amarelo | aguardando reinício / em andamento / solicitação da 12 não confirmada |
| `[SEM DADO]` | amarelo | não foi possível verificar: consulta não realizada, **acesso negado**, estado indeterminado, opção 12 interrompida |
| `[FALHA]` | vermelho | falha do equipamento ou do processo (erro/recusa do firmware, atualização que falhou) |
| `[--]` | cor do tema | não consultado — use a opção 7 |
| `[INFO]` | cor do tema | informação complementar |

- **Opção 13:** `[BLOQUEADO] trava global + política 365` numa linha só (em
  janela estreita, `trava global (+1)`); habilitada: `exige digitar EXCLUIR <n>`.
- **Cores e temas:** texto de leitura na cor do tema. Em console com **fundo
  claro**, um adaptador de cor troca cada cor que ficaria com menos de 4,5:1 de
  contraste pela variante escura ou pela cor do tema (amarelo sobre branco era
  1,03:1). No **Windows Terminal** o fundo do esquema não é visível ao script:
  com esquema claro, defina **`NO_COLOR=1`** (nenhuma cor em nenhuma tela).
  Terminais de IDE/CI que já definem `NO_COLOR` mostram a ferramenta sem cores.

### 0.R3.C Compatibilidade

Parâmetros, códigos de saída, tarefas e chaves de configuração **idênticos** aos
da rc2 (`Tools\Compare-Contrato.ps1`: 0 diferenças). Mudam: o relógio (prova de
sincronização com UTC validado, âncora coerente, novos códigos `SALTO`,
`INCOERENTE`, `INCOMPLETA`, `RUNID` e campos novos em `EvidenciaTemporal` no
relatório JSON), os contratos estritos de diagnóstico e dependências, os
marcadores `[SEM DADO]`/`[ANTERIOR]`, as cores e a tela. Tabela completa no
changelog.

### 0.R3.D Testes e capturas da rc3

```powershell
powershell.exe -NoProfile -File .\Tests\Invoke-TestesQA.ps1                 # achados do QA da rc2 (portátil)
powershell.exe -NoProfile -File .\Tests\Invoke-TestesTelaAleatoria.ps1      # sementes 26092027 e 20261003, 800 combinações cada
powershell.exe -NoProfile -File .\Tests\Invoke-SondaCenariosQA.ps1          # valores obtidos nos três cenários-título
powershell.exe -NoProfile -File .\Tests\Invoke-CapturaConsole.ps1           # capturas reais no conhost (dados fictícios)
powershell.exe -NoProfile -File .\Tests\Invoke-CapturaWindowsTerminal.ps1   # capturas no Windows Terminal (janela nova)
```
(As ferramentas de captura e `Tests/Transcricoes` saíram do pacote na 7.7.0 —
0.77.C; estão nos ZIPs até a 7.6.0.)
As demais suítes e a validação do pacote estão em 0.R1.4 (0.4). O gate de
empacotamento roda as sete suítes nas duas edições e exige os JSON com o hash do
script atual e zero falhas. **PSScriptAnalyzer não foi executado** (ausente
nesta máquina).

### 0.R3.E Limites (NÃO TESTADO)

Tudo acima foi verificado com **simulação** (mocks e dados fictícios) e
renderização real do console com dados fictícios — não é homologação. Pendentes
de laboratório (seção **P** de `Tests/TESTES-MANUAIS.md`): salto real do relógio
numa VM, com e sem NTP; coleta real incompleta de TPM/Secure Boot/UEFI e de
serviços/tarefas; modo Alto Contraste do Windows; console herdado; fontes
raster; en-US; Windows 10; ARM64. Continuam pendentes as seções N e O
(CBS.log real, BitLocker, firmware, AD, Entra ID, RDP). O pacote não tem
assinatura digital.

---

## 0.R2 Revisão 7.4.0-rc2 — lacunas finais e painel no console (continua valendo)

Vale no que a seção 0 (rc3) não mudou: marcadores `[SEM DADO]`/`[ANTERIOR]`,
cores, largura mínima, aviso de altura e texto da nota da 13 foram revistos na
rc3. Detalhes e evidências da rc2: `CHANGELOG-v7.4.0-rc2.md`.

### 0.R2.A Lacunas corrigidas sobre a rc1

| Lacuna | Antes (rc1) | Agora (rc2) |
|---|---|---|
| Dependências de contas | fonte marcada como consultada ANTES de processar os itens; exceção no processamento deixava o inventário "completo" e sem motivo de bloqueio | fonte só é consultada depois do último item; erro de processamento ⇒ `[DEPENDENCIA_FONTE]` em todas as exclusões; o consumidor também bloqueia fonte com erro e inventário sem fontes |
| SFC | `[início, Verify complete, novo início sem conclusão]` com código 0 ⇒ CONCLUÍDO | transações lidas em ordem; última transação aberta ⇒ PARCIAL/VerificacaoIncompleta (validação no CBS.log real pendente) |
| Diagnóstico | agregado sempre CONCLUÍDO e "consulta realizada" impresso para todas as fontes | agregado derivado das fontes (execução da consulta) separado da conformidade de cada item; metadados de coleta |

### 0.R2.B Tela principal (menu Técnico)

```
 Manutenção Windows Unificada v7.4.0-rc2
 PC-EXEMPLO | Windows 11 build 26100 | Administrador | Interativo/Técnica

 SEGURANÇA DO SISTEMA  Consulta 26/09 14:05 (há 3 min)
 [OK]       TPM               2.0, pronto para uso
 [OK]       Secure Boot       Ativado
 [PENDENTE] Certificados UEFI Aguardando REINÍCIO
 ...
  1  Manutenção rápida                             10  Configurações
  ...                                              13  Excluir inativos >365 dias SEM BACKUP
                                                       [BLOQUEADO] trava global ativa; ...
```
(dados fictícios; capturas reais do console em `Tests/Transcricoes/` até a 7.6.0 — 0.77.C)

- O painel mostra o resultado da última consulta **sem consultar de novo**:
  redesenhar o menu não toca TPM, Secure Boot, UEFI, disco, NTP, serviços
  nem tarefas.
- **Opção 7 — Atualizar diagnóstico / detalhes**: nova consulta + detalhes
  (horários local/UTC, idade, fontes, caminho completo do log). Nunca atualiza
  certificados.
- Consulta ANTIGA (> 30 min), INCOMPLETA ou atualização que FALHOU aparecem no
  título do painel; dado antigo perde o verde (rc3: marcador `[ANTERIOR]` e "(anterior)").
- Depois da opção 12, o item UEFI fica `[PENDENTE] … confirme na 7`:
  solicitação registrada **não** é atualização concluída.
- Números 0–14 e despachos **iguais** aos da rc1; duas colunas a partir de
  100 colunas, uma coluna abaixo; compactação automática pela altura sem
  esconder opções nem o prompt; motivos legíveis para 12 e 13; `[ADM]` sem
  elevação. Os bloqueios reais continuam nos executores.

### 0.R2.C Compatibilidade

Parâmetros, códigos de saída, tarefas e esquema de configuração **idênticos**
aos da rc1 (`Tools\Compare-Contrato.ps1`: 0 diferenças). Mudam: o estado do
módulo `Diagnóstico` no relatório (agora derivado das fontes; códigos de saída
inalterados), propriedades novas em `Seguranca`, bloqueio mais conservador de
dependências, evidências do SFC e a aparência do menu. Tabela completa no
changelog.

### 0.R2.D Testes e capturas da rc2

```powershell
powershell.exe -NoProfile -File .\Tests\Invoke-TestesPainel.ps1     # lacunas + painel (portátil)
powershell.exe -NoProfile -File .\Tests\Invoke-TestesTelaAleatoria.ps1 -Sementes 7 -Quantidade 1000   # combinações aleatórias reprodutíveis
powershell.exe -NoProfile -File .\Tests\Invoke-CapturaConsole.ps1   # capturas reais no conhost (dados fictícios)
```
(Ferramenta de captura fora do pacote desde a 7.7.0 — 0.77.C; está nos ZIPs até a 7.6.0.)
As demais suítes e a validação do pacote estão em 0.R1.4.

### 0.R2.E Limites (NÃO TESTADO)

CBS.log real (sequência de marcadores e SFC interrompido), painel comparado
com hardware real elevado/não elevado, opção 12 com reinícios, consoles além do
conhost (Windows Terminal, legado, fontes raster, tema claro), en-US e ARM64.
Firmware, BitLocker, AD e Entra ID não homologados. Roteiro: seção O de
`Tests/TESTES-MANUAIS.md`.

---

## 0.R1 Revisão 7.4.0-rc1 — base de segurança (continua valendo)

O detalhe de cada achado da rc1, com evidências, está em
`CHANGELOG-v7.4.0-rc1.md`. As subseções abaixo mantêm a numeração original
(0.1 a 0.5 = 0.R1.1 a 0.R1.5).

### 0.1 Mudanças de comportamento (compatibilidade)

| Tema | 7.3.0 | 7.4.0-rc1 |
|---|---|---|
| Exclusão automática sem backup (>365 dias) | **ligada** por padrão; ignorava a trava global `ExcluirContasLocais` e as permissões de domínio/Entra | **desligada** por padrão; exige `ExcluirContasLocais=true` **e** `ExcluirInativos365SemBackup=true`; domínio/Entra exigem `PermitirRemoverPerfilDominio` / `PermitirRemoverPerfilEntraID` em **qualquer** política |
| Manutenção completa (menu Técnico 2) | excluía inativos sem backup | **só lista** (levantamento); exclusão apenas pela opção 13 (lista os alvos e exige digitar `EXCLUIR <n>`) ou pela tarefa `ExcluirInativos365` |
| Tarefa `ExclusaoUsuarios` | auditoria até a 7.2.x; exclusão real na 7.3.0 | **descontinuada**: recusada com código 7 e orientação (`AuditoriaUsuarios` para listar, `ExcluirInativos365` para excluir) |
| Atualização dos certificados UEFI | permitida por padrão | **opt-in** (`PermitirAtualizacaoCertificadosUEFI=false`); com BitLocker ativo exige confirmação digitada (Interativo) ou `AtestarRecuperacaoBitLockerExterna=true` (Corporativo) |
| Limpeza de Prefetch | ligada por padrão | **desligada** por padrão (opt-in) |
| Relógio para exclusão por idade | "fonte de rede configurada" bastava, só na política 365 | exige **sincronização realizada nesta execução** ou **desvio medido** (`w32tm /stripchart`, só leitura) até `LimiteDesvioRelogioSegundos` (300 s), válida por `ValidadeEvidenciaTemporalMinutos` (60 min, tempo monotônico), em **qualquer** política — sem acesso a NTP não há exclusão por idade |
| Dependências (serviços/tarefas) | por nome curto; `Get-ScheduledTask` ausente = "completo" | por **SID**, completude **por fonte**; fonte indisponível, sem elevação ou principal não resolvido **bloqueiam** |
| Sessões | `query.exe` ausente/erro = "nenhuma sessão" | `Win32_LogonSession` (por SID) como fonte primária; inventário incompleto bloqueia |
| Launcher (`.bat`) | `where pwsh.exe` (PATH) | caminho **absoluto**: `%ProgramFiles%\PowerShell\7\pwsh.exe` (instalação MSI) ou o Windows PowerShell do System32. O `pwsh` da Microsoft Store (alias em `%LOCALAPPDATA%\Microsoft\WindowsApps`, pasta gravável pelo usuário) **não** é usado — para PowerShell 7 da Store, chame o `.ps1` diretamente |
| Pasta de log em `%ProgramData%` | herdava gravação para `Usuários` | criada com **ACL protegida** quando o processo é elevado; pasta preexistente não controlada vira AVISO (Corporativo) e o campo `PastaLogControlada` no JSON |

Novas chaves de configuração: `AtestarRecuperacaoBitLockerExterna`,
`LimiteDesvioRelogioSegundos`, `ValidadeEvidenciaTemporalMinutos`. Novo
parâmetro interno: `-DiagnosticoCodigoSaida` (só com `-DiagnosticoLauncher`).
Códigos de saída: inalterados.

### 0.2 Como habilitar a exclusão automática (decisão consciente)

```json
"ExcluirContasLocais": true,
"ExcluirInativos365SemBackup": true,
"PermitirRemoverPerfilDominio": false,
"PermitirRemoverPerfilEntraID": false
```

Mesmo assim continuam valendo: administradores (diretos/aninhados), usuário
atual, sessões, perfis carregados, contas internas e de serviço, caminho e
`ProfileList` conferidos, dependências por SID, evidência temporal vigente,
revalidação imediata antes de cada alvo e confirmação posterior. **Não há
backup nessa política** — use a seleção assistida (menu 5) com
`CriarBackupPerfil=true` quando precisar de cópia.

### 0.3 Códigos de proteção novos (logs e relatórios)

`[DEPENDENCIA]` conta usada por serviço/tarefa (por SID) ·
`[DEPENDENCIA_FONTE]` fonte de serviços/tarefas não consultada integralmente ·
`[DEPENDENCIA_INDET]` principal não resolvido no escopo da identidade ·
`[SESSAO_INDET]` inventário de sessões incompleto ·
`[CONTAS_INDET]` inventário de contas locais incompleto ·
`[RELOGIO]` evidência temporal ausente, inválida ou expirada.

Observação medida em Windows 11 pt-BR: o próprio Windows cria tarefas por
usuário (ex.: `\SoftLanding\<SID>\...`). Elas contam como dependência e
**protegem** a conta — decisão conservadora mantida da 7.3.0; avaliar em
laboratório (seção 0.5).

### 0.4 Testes e validação do pacote

```powershell
powershell.exe -NoProfile -File .\Tests\Invoke-TestesRevisaoRc5.ps1  # rc5: revisão geral (portátil)
powershell.exe -NoProfile -File .\Tests\Invoke-TestesAnaliseRc3.ps1  # rc4: análise crítica da rc3 (portátil)
powershell.exe -NoProfile -File .\Tests\Invoke-TestesQA.ps1          # rc3: achados do QA da rc2 (portátil)
powershell.exe -NoProfile -File .\Tests\Invoke-TestesPainel.ps1      # rc2: lacunas finais + painel (portátil)
powershell.exe -NoProfile -File .\Tests\Invoke-TestesTelaAleatoria.ps1  # tela: combinações aleatórias reprodutíveis
powershell.exe -NoProfile -File .\Tests\Invoke-TestesRegressao.ps1   # achados da revisão (portátil)
powershell.exe -NoProfile -File .\Tests\Invoke-TestesLogica.ps1      # lógica (portátil)
powershell.exe -NoProfile -File .\Tests\Invoke-Tests.ps1             # suíte "Windows" (mocks + FS temporário)
powershell.exe -NoProfile -File .\Tests\Test-Launcher.ps1            # .bat via cmd.exe, só modo diagnóstico
pwsh -NoProfile -File .\Tools\Test-Pacote.ps1 -VerificarManifesto -VerificarResultados   # estrutura, integridade e semântica dos JSON
```

(7.7: `Invoke-TestesRegressao`, `Invoke-TestesLogica` e `Invoke-Tests` rodam pelo
Pester 3.4.0 que acompanha o Windows, com os mesmos parâmetros — 0.77.C.)

As suítes usam **importação controlada** (`Tests\Harness.ps1`): o script é
carregado com dot-source e para na guarda de importação; toda dependência não
simulada (CIM, Registro, serviços, contas, processos, arquivos fora da pasta
temporária) **reprova o caso** em vez de tocar o sistema. Resultados:
`CHANGELOG-v7.4.0-rc1.md`, `CHANGELOG-v7.4.0-rc2.md`, `CHANGELOG-v7.4.0-rc3.md`,
`QA-MATRIZ-v7.4.0-rc3.md` e `Tests/Resultados/`.

`Tools\New-Pacote.ps1` só gera o ZIP se `Test-Pacote.ps1` e todas as suítes
passarem, e escreve o `SHA256SUMS.txt`. **O pacote não é assinado
digitalmente** (Authenticode não foi produzido nem verificado).

### 0.5 Limites de homologação (NÃO TESTADO)

Nada abaixo foi executado de verdade; tudo foi exercitado só com simulação:
exclusão real de contas/perfis; servicing real (CHKDSK/DISM/SFC e leitura do
CBS.log real); `w32tm /resync` e reconfiguração de peers; atualização UEFI
(firmware, reinício, eventos TPM-WMI reais); BitLocker real; AD, Entra ID e
Intune/GPO reais; `Win32_LogonSession` elevado com várias sessões/RDP;
`GetOwnerSid` elevado em processos protegidos; ACL da pasta de log criada por
processo elevado; Windows 10; en-US; ARM64. Roteiro: `Tests/TESTES-MANUAIS.md`.

---

## 1. Estrutura

```
Manutencao-Windows/
├── Manutencao-Windows.ps1     Entrada (7.6: parâmetros e ajuda; a lógica está no módulo)
├── Modulo/ManutencaoWindows/  7.6: módulo — .psd1 (manifesto), .psm1 (carrega Privado na ordem), Privado/01…23-*.ps1 (fonte;
│                              7.8: 20-Snapshot-Relatorio — snapshot, relatório final e HTML;
│                              7.9: 21-Presenca-AD, 22-Inventario-Perfis, 23-Selecao-SemBackup — seleção sem backup;
│                              7.9.1: seções 2, 10, 14 e 20 divididas por responsabilidade — 02b/02c, 10d/10e/10f,
│                              14b…14f e 20b; 10-Selecao-Usuarios e 14-Tela-Primitivas eram 10-Selecao-Backup-Exclusao
│                              e 14-Interfaces — 36 arquivos; mapa na seção 0.791.A);
│                              7.10.0: 10g-Executor-Etapas, 10h-Resultado-Exclusao e 14g-Tela-Detalhes — 39 arquivos;
│                              7.11.0: os mesmos 39; projeção central do resultado em 10h-Resultado-Exclusao;
│                              7.11.1: os mesmos 39 — só correções);
│                              7.7: no PACOTE, só .psd1 + .psm1 EMPACOTADO (gerado; 0.77.A)
├── Manutencao-Windows.bat     Launcher fino (só localiza, traduz atalho e chama)
├── README.md
├── CHANGELOG-v7.1.1.md        v7.1.0 → v7.1.1
├── CHANGELOG-v7.2.0.md        v7.1.1 → v7.2.0
├── CHANGELOG-v7.2.1.md        v7.2.0 → v7.2.1
├── CHANGELOG-v7.2.2.md        v7.2.1 → v7.2.2
├── CHANGELOG-v7.3.0.md        v7.2.2 → v7.3.0
├── CHANGELOG-v7.4.0-rc1.md    v7.3.0 → v7.4.0-rc1 (achados, correções, evidências, limites)
├── CHANGELOG-v7.4.0-rc2.md    v7.4.0-rc1 → v7.4.0-rc2 (lacunas finais + painel no console)
├── CHANGELOG-v7.4.0-rc3.md    v7.4.0-rc2 → v7.4.0-rc3 (QA: relógio, contratos de completude, console)
├── QA-MATRIZ-v7.4.0-rc3.md    esperado × obtido de cada achado e caso (rc2 × rc3), capturas e temas
├── CHANGELOG-v7.4.0-rc4.md    v7.4.0-rc3 → v7.4.0-rc4 (relógio, gate de relatórios, identidade, tela)
├── QA-MATRIZ-v7.4.0-rc4.md    relatório de resultados: esperado × obtido (rc3 × rc4), capturas, riscos
├── CHANGELOG-v7.4.0-rc5.md    v7.4.0-rc4 → v7.4.0-rc5 (revisão geral; esperado × obtido rc4 × rc5)
├── CHANGELOG-v7.4.0-rc6.md    v7.4.0-rc5 → v7.4.0-rc6 (QA da rc5, política AD de 9 meses, contexto de domínio, gate)
├── CHANGELOG-v7.4.0-rc7.md    v7.4.0-rc6 → v7.4.0-rc7 (tela da proposta visual, revalidação dos pedidos)
├── CHANGELOG-v7.4.0-rc8.md    v7.4.0-rc7 → v7.4.0-rc8 (backup por política, administradores, IP na tela)
├── CHANGELOG-v7.5.0.md        v7.4.0-rc8 → v7.5.0 (políticas de perfis por decisão única, privilégio, cobertura, contraste)
├── RELATORIO-ACEITE-v7.5.0.md aceite por regra: requisito × caso × resultado (5.1 e 7) e controle negativo contra a rc8
├── CHANGELOG-v7.6.0.md        v7.5.0 → v7.6.0 (módulo, pré-voo e código 10, elevação no menu, coleta paralela, hook, telemetria, assinatura)
├── CHANGELOG-v7.7.0.md        v7.6.0 → v7.7.0 (módulo empacotado, telemetria sem trava, testes sobre objetos, Pester, NUnit/JUnit)
├── CHANGELOG-v7.8.0.md        v7.7.0 → v7.8.0 (QA-01 a QA-08, snapshot único, relatório HTML, painel da proposta HTML, ASCII)
├── CHANGELOG-v7.9.0.md        v7.8.0 → v7.9.0 (seleção de perfis SEM BACKUP, orçamento do AD, snapshot destacado, README, medição)
├── CHANGELOG-v7.9.1.md        v7.9.0 → v7.9.1 (módulo dividido por responsabilidade, lacunas da revalidação, errata da 7.9.0; etapa interna)
├── CHANGELOG-v7.10.0.md       v7.9.0 → v7.10.0 (QA da 7.9.0: F1–F6, resultado por etapa, painel, relatório final, benchmark válido)
├── CHANGELOG-v7.10.1.md       v7.10.0 → v7.10.1 (defeitos M1–M4 da revisão da 7.10.0)
├── CHANGELOG-v7.11.0.md       v7.10.1 → v7.11.0 (QA da 7.10.1: Q1–Q7, projeção central, entradas, painel e relatório)
├── CHANGELOG-v7.11.1.md       v7.11.0 → v7.11.1 (revalidação da 7.11.0: defeitos D1–D5)
├── SHA256SUMS.txt             manifesto SHA-256 de todos os arquivos do pacote (gerado pelo New-Pacote; só no pacote)
├── Config/
│   ├── config.json            todas as chaves do esquema; valores = padrões internos
│   └── config.schema.json     7.5: JSON Schema gerado do esquema do script (editores/validadores; quem decide é o script)
├── Tests/
│   ├── Harness.ps1                  importação controlada + isolamento de testes (não é sandbox de segurança)
│   ├── TelaObjetos.ps1              7.7: tela e console verificados como OBJETOS (segmentos {T, C}, registros de Write-Host)
│   ├── PesterSuite.ps1              7.7: execução das suítes em Pester 3.4.0 e conferência Pester × harness
│   ├── Invoke-TestesRevisao7111.ps1 7.11.1: defeitos D1–D5 da revalidação da 7.11.0, paridade com a 7.11.0 (429 funções), release
│   ├── Invoke-TestesRevisao7110.ps1 7.11.0: Q1–Q7 do QA da 7.10.1, refinamentos (EOF, alias, encerramento), painel/relatório, paridade com a 7.10.1 (424 funções), release
│   ├── Invoke-TestesRevisao7101.ps1 7.10.1: defeitos M1–M4 da revisão da 7.10.0, paridade com a 7.10.0
│   ├── Invoke-TestesRevisao7100.ps1 7.10.0: F1–F6 do QA da 7.9.0, painel, relatório final, paridade com a 7.9.0
│   ├── Invoke-TestesRevisao791.ps1  7.9.1: divisão (mapa, camadas puras, carga), paridade com a 7.9.0, A10 no executor, config da 7.8.0, tema, HTML grande, ajuda
│   ├── Invoke-TestesRevisao790.ps1  7.9: seleção sem backup (A01–A14), orçamento do AD, snapshot, README, migração, paridade com a 7.8.0, release
│   ├── Invoke-TestesRevisao780.ps1  7.8: reprodução de QA-01..08, paridade com a 7.7.0, matriz A10–A13 (políticas, tela, relatório, release)
│   ├── Alteracoes-Declaradas.ps1    7.8: funções alteradas por versão, com o motivo (cadeia de paridade 7.5 → 7.9)
│   ├── Invoke-TestesRevisao770.ps1  7.7: módulo empacotado, telemetria sem trava, Pester, NUnit/JUnit, objetos, paridade com a 7.6.0
│   ├── Invoke-TestesRevisao760.ps1  7.6: módulo, pré-voo, elevação, coleta paralela, hook (repositório descartável), telemetria, assinatura
│   ├── Invoke-TestesRevisao750.ps1  7.5: matriz de aceite, espiões, privilégio, cobertura, migração, backup, contraste, tela
│   ├── Invoke-TestesRevisaoRc8.ps1  rc8: backup por política, privilegiados, IP, pasta + chave
│   ├── Invoke-TestesRevisaoRc7.ps1  rc7: tela conforme a proposta visual e correções da revalidação
│   ├── Invoke-TestesRevisaoRc6.ps1  rc6: política AD (tempo, local×AD, evidência, orquestração, espiões), tela, gate
│   ├── contrato-suites.json         rc6: contrato versionado dos casos de cada suíte do gate
│   ├── Invoke-TestesRevisaoRc5.ps1  rc5: entradas numéricas, identidade do log, sessões sem SID, status, ferramentas
│   ├── Invoke-TestesAnaliseRc3.ps1  rc4: medição vinculada ao relógio, gate de relatórios, identidade, tela
│   ├── Invoke-TestesQA.ps1          rc3: achados do QA da rc2 (relógio, contratos, console, harness)
│   ├── Invoke-SondaCenariosQA.ps1   rc3: valores obtidos nos três cenários-título (comparação entre versões)
│   ├── Invoke-TestesPainel.ps1      rc2: lacunas finais, modelo/renderização do painel, laço do menu
│   ├── Invoke-TestesTelaAleatoria.ps1  larguras 20–200/alturas/estados aleatórios (sementes fixas)
│   ├── Fixturas-Painel.ps1          cenários FICTÍCIOS do painel (compartilhado)
│   │                                (7.7: capturas — Transcricoes/ — e ferramentas de captura só nos ZIPs até a 7.6.0)
│   ├── Invoke-TestesRegressao.ps1   achados da 7.4.0: reprodução, positivos e novos contratos (7.7: pelo Pester → Regressao.Tests.ps1)
│   ├── Invoke-TestesLogica.ps1      suíte portátil de lógica (mocks) (7.7: pelo Pester → Logica.Tests.ps1)
│   ├── Invoke-Tests.ps1             suíte "Windows" (mocks + arquivos na pasta temporária, junctions) (7.7: pelo Pester → Windows.Tests.ps1)
│   ├── *.Tests.ps1                  7.7: corpo das três suítes em Pester 3.4.0 (um It por caso)
│   ├── Test-Launcher.ps1            .bat via cmd.exe real, somente modo diagnóstico
│   ├── baseline-funcoes-v7.2.0.txt … v7.9.0.txt   nenhum nome de função pode sumir
│   ├── impressao-funcoes-v7.5.0.json … v7.9.0.json  SHA-256 do texto de cada função (paridade: 7.6 com a 7.5; 7.7 com a 7.6; 7.8 com a 7.7; 7.9 com a 7.8; 7.9.1 com a 7.9.0, inclusive as constantes)
│   ├── Resultados/                  resultados JSON desta entrega (ambiente registrado); 7.7: relatorio-nunit.xml e relatorio-junit.xml
│   └── TESTES-MANUAIS.md            roteiro de laboratório (VM descartável); 7.8: seção Y; 7.9: seção Z; 7.9.1: seção AA; 7.10: AB/AC; 7.11: AD
├── Tools/
│   ├── Test-Pacote.ps1        validação que BLOQUEIA o empacotamento
│   ├── Test-RelatorioSuite.ps1  rc4: validação semântica dos relatórios JSON (funções + CLI); rc6: contrato, DataUtc, Casos
│   ├── Update-ContratoSuites.ps1 rc6: gera/atualiza Tests\contrato-suites.json a partir de execuções completas e verdes
│   ├── New-Pacote.ps1         gera ZIP + SHA256SUMS só com tudo aprovado (7.7: monta o pacote empacotado e roda o gate NELE)
│   ├── New-BundleModulo.ps1   7.7: gera o .psm1 EMPACOTADO a partir de Privado\*.ps1 e confere contra a fonte
│   ├── Export-RelatorioTestes.ps1 7.7: relatório consolidado NUnit 2.5 / JUnit dos JSON do gate
│   ├── Compare-Contrato.ps1   diferença de contrato público entre versões (por AST)
│   ├── Export-EsquemaConfig.ps1 7.5: gera/confere Config\config.schema.json a partir de $Script:Schema
│   ├── Measure-Desempenho.ps1 7.9: medição reproduzível (10/100/600/1000 alvos fictícios: mediana, dispersão, tamanhos, memória)
│   ├── CodigoFonte.ps1        7.6: visão única do código (entrada + módulo): arquivos, texto, AST e hash
│   ├── Invoke-PreCommit.ps1   7.6: verificação do commit (versão staged: Test-Pacote + Compare-Contrato)
│   ├── Hooks/pre-commit       7.6: hook (sh) que chama o Invoke-PreCommit
│   ├── Install-GitHooks.ps1   7.6: instala o hook quando VOCÊ executar (nada é instalado sozinho)
│   ├── Set-AssinaturaPacote.ps1 7.6: assinatura Authenticode do código e do catálogo (chamado pelo New-Pacote)
│   └── pontos-de-mutacao.json inventário revisado de pontos de mutação
└── Logs/                      Fallback local de log
```

Os testes são ferramenta de desenvolvimento: a aplicação **não** depende deles
nem de Pester para funcionar.

**Encoding:** os `.ps1`/`.psm1`/`.psd1` estão em **UTF-8 com BOM** e CRLF; se editar,
salve no mesmo formato (o 5.1 lê arquivo sem BOM como ANSI). O `.bat` é ASCII puro de propósito.

---

## 2. Requisitos

| Item | Mínimo | Observação |
|---|---|---|
| Windows | 10 build 17763 (1809) | build < 17763 → exit 8 |
| PowerShell | 5.1 | 7.x suportado (sem `Get-WmiObject`, tudo via CIM) |
| Arquitetura | x86 / x64 / ARM64 | detectada e registrada |
| Privilégios | usuário padrão (modo limitado) | Administrador para o conjunto completo |
| Dependências | nenhuma | só componentes nativos |

---

## 3. Modos e interfaces

| Modo | O que faz |
|---|---|
| `Interativo` | menu (padrão) |
| `Auditoria` | **somente leitura** — só o log/relatório é criado |
| `Simulacao` | WhatIf completo: mostra tudo que faria, não altera nada |
| `Corporativo` | não interativo, fail-closed, para RMM/Intune/SCCM/PDQ/Agendador |

| Interface | Menu |
|---|---|
| `Domestico` | 1 limpeza rápida · 2 limpeza completa · 3 verificar usuários antigos (**somente listagem**) · 4 diagnóstico · 5 simulação · 6 sair — **sem qualquer acesso a exclusão**; o menu informa que a exclusão existe só na interface Técnica |
| `Tecnico` | tela principal com **painel de segurança** (TPM, Secure Boot, certificados UEFI; disco e data/hora quando cabem) e 14 opções em dois grupos: manutenção completa (servicing + limpeza + **levantamento** de inativos — não exclui), servicing DISM/SFC/CHKDSK, **7 = atualizar diagnóstico / detalhes**, atualização de certificados UEFI (opt-in), **13 = perfis AD inativos há mais de 9 meses** (avalia por padrão; remoção opt-in com confirmação `EXCLUIR <n>`; seção 0.A), reparo offline agendado, gestão assistida de perfis e configurações |

---

## 4. Uso

### Doméstico
```
Manutencao-Windows.bat /domestico
```

### Técnico
```powershell
.\Manutencao-Windows.ps1
.\Manutencao-Windows.ps1 -Modo Simulacao          # recomendado na 1ª vez
```

### Corporativo

Sem `-Tarefas`, executa **apenas Diagnóstico + AuditoriaUsuarios**. Nenhuma
operação modificadora é assumida:

```powershell
# Inventário/diagnóstico (não altera nada)
powershell.exe -NoProfile -File "C:\Tools\Manutencao-Windows\Manutencao-Windows.ps1" -Modo Corporativo -NaoPausar

# Limpeza explícita
powershell.exe -NoProfile -File "C:\Tools\Manutencao-Windows\Manutencao-Windows.ps1" `
  -Modo Corporativo -Tarefas WindowsTemp,UserTemp,Navegadores -RelatorioJson -NaoPausar
```

`Tudo` = `Diagnostico, Hora, WindowsTemp, Prefetch, UserTemp, Navegadores,
AuditoriaUsuarios` — **escopo inalterado desde a 7.2.x**: não inclui exclusão,
servicing, certificados nem dados pessoais de navegador.

> ⚠️ **CONTRATO DE `ExclusaoUsuarios` (7.4.0):** a tarefa foi **descontinuada**.
> Ela significava auditoria até a 7.2.x e exclusão real na 7.3.0; para não
> surpreender nenhuma das duas bases de automações, agora é **recusada com
> código 7** (antes de qualquer alteração) e a mensagem orienta a troca:
> `AuditoriaUsuarios` ou `AvaliarPerfisInativos` para listar; as tarefas por regra para remover (7.5).
>
> ⚠️ **7.5:** `ExcluirInativos365` e `RemoverPerfisInativosAD` continuam aceitas como
> ALIASES de `RemoverPerfisLocal365` e `RemoverPerfisAD9Meses` (semântica 7.5 registrada no
> log); as chaves antigas não autorizam nada (seção 0.D).

Tarefas explícitas: `Servicing` (CHKDSK → RestoreHealth → SFC →
componentes), `ChkdskScan`, `DismRestoreHealth`, `Sfc`, `DismComponentes`,
`AtualizarCertificadosUEFI` (opt-in), `AvaliarPerfisInativos` (só avalia as três
regras), `RemoverPerfisLocal180`, `RemoverPerfisAD9Meses` e `RemoverPerfisLocal365`
(opt-in por regra, seção 0.A); legadas: `AvaliarInativosAD`, `RemoverPerfisInativosAD`,
`ExcluirInativos365`.

```powershell
# Avaliação das três políticas de perfis (nunca copia nem remove)
powershell.exe -NoProfile -File "C:\Tools\Manutencao-Windows\Manutencao-Windows.ps1" `
  -Modo Corporativo -Tarefas AvaliarPerfisInativos -RelatorioJson -NaoPausar

# Remoção pela regra AD >9 meses (SEM backup) — só com as chaves da seção 0.A
powershell.exe -NoProfile -File "C:\Tools\Manutencao-Windows\Manutencao-Windows.ps1" `
  -Modo Corporativo -Tarefas RemoverPerfisAD9Meses -RelatorioJson -NaoPausar

# Só atualização dos certificados UEFI (nunca reinicia a máquina)
powershell.exe -NoProfile -File "C:\Tools\Manutencao-Windows\Manutencao-Windows.ps1" `
  -Modo Corporativo -Tarefas AtualizarCertificadosUEFI -NaoPausar
```

Tarefas são validadas **antes de qualquer alteração** — inclusive antes da
sincronização de hora: um nome inválido encerra com código 7 sem tocar em nada.

### Política de execução (ambiente corporativo)

`-ExecutionPolicy Bypass` é conveniência para **máquinas domésticas**. Em
organizações, prefira, nesta ordem:

1. **Assinar o pacote** com um certificado de code signing da empresa e manter
   `AllSigned` / `RemoteSigned`: `Tools\New-Pacote.ps1 -CertificadoThumbprint …`
   assina a entrada, o manifesto e TODOS os arquivos do módulo (seção 0.76.G).
2. Distribuir por um caminho confiável e usar a política já vigente por GPO
   (`Turn on Script Execution`), sem sobrescrevê-la na linha de comando.
3. Intune: empacotar como script de plataforma / Win32 app, respeitando o
   contexto (SYSTEM) e a política do tenant.
4. SCCM/PDQ/RMM: usar o mecanismo nativo de execução de scripts do produto.

Contornar a política com `Bypass` em massa reduz uma proteção real do parque —
a documentação corporativa aqui não incentiva isso.

---

## 5. Parâmetros

| Parâmetro | Valores |
|---|---|
| `-Modo` | `Interativo` · `Auditoria` · `Simulacao` · `Corporativo` |
| `-Interface` | `Tecnico` (padrão) · `Domestico` |
| `-Tarefas` | `Diagnostico`, `AuditoriaUsuarios`, `Hora`, `WindowsTemp`, `Prefetch`, `UserTemp`, `Navegadores`, `Servicing`, `ChkdskScan`, `DismRestoreHealth`, `Sfc`, `DismComponentes`, `AtualizarCertificadosUEFI`, `AvaliarPerfisInativos` (só avalia as três regras), `RemoverPerfisLocal180`, `RemoverPerfisAD9Meses`, `RemoverPerfisLocal365` (opt-in por regra, seção 0.A), `Tudo`; legadas, registradas no log: `ExcluirInativos365` (= `RemoverPerfisLocal365`), `AvaliarInativosAD` (só avalia a AD >9 meses), `RemoverPerfisInativosAD` (= `RemoverPerfisAD9Meses`). Aceita `A,B`, `"A;B"`, `"A, B"` e `@('A','B')`. `ExclusaoUsuarios` é recusada (código 7) desde a 7.4.0. A seleção sem backup da 7.9 (opções 5 e 13) é só interativa: não existe tarefa para ela |
| `-DiasInatividade` | 1–3650 (sobrepõe o JSON). **Legado — não define período:** desde a 7.5 os períodos das regras são FIXOS (Local >180 dias, Local >365 dias, AD >9 meses e, na 7.9, a seleção de 364/270 dias); valor diferente de 180 BLOQUEIA a regra Local >180 dias (`[MIGRACAO]`) e não altera nenhuma outra |
| `-ConfigPath` | caminho do config.json — **se inválido, exit 7** |
| `-LogPath` | pasta do log |
| `-Simular` | força simulação em qualquer modo |
| `-Silencioso` | sem saída de console |
| `-NaoPausar` | nunca aguarda ENTER |
| `-RelatorioJson` | gera o relatório estruturado (JSON) |
| `-RelatorioHtml` | (7.8) gera também o relatório HTML local — autocontido, do mesmo snapshot do JSON e do console; falha do HTML não afeta o JSON nem o log |
| `-Elevado` | uso interno (marca a instância elevada) |
| `-DiagnosticoLauncher` | uso dos testes: imprime como cada parâmetro chegou e qual executável do PowerShell foi iniciado, e sai sem executar nada |
| `-DiagnosticoCodigoSaida` | uso dos testes (7.4.0): código devolvido por `-DiagnosticoLauncher` (0–255), para testar a propagação pelo `.bat` sem executar manutenção |

Precedência: **parâmetros > config.json > padrões internos**.

---

## 6. Códigos de saída

| Código | Significado |
|---|---|
| 0 | Sucesso |
| 1 | Erro geral / exceção não tratada |
| 2 | Privilégio insuficiente |
| 3 | Operação cancelada pelo operador |
| 4 | Sucesso parcial (arquivos em uso, permissões, perfis abortados) |
| 5 | Falha na limpeza |
| 6 | Falha na exclusão de perfil |
| 7 | Configuração inválida |
| 8 | Ambiente não suportado |
| 9 | Assinatura exigida por política e ausente/inválida (novo na 7.2.0) |
| 10 | Requisito de uma tarefa pedida indisponível no pré-voo: AD inacessível ou Secure Boot inativo (novo na 7.6.0; seção 0.76.B) |

Em parque ligado, **4 é o resultado normal** — sempre há arquivo aberto. Trate
`0` e `4` como OK no seu RMM. **2** e **10** vêm do pré-voo (7.6) e significam
que NADA foi alterado: a linha `PREVOO|{json}` diz qual requisito faltou.

---

## 7. Configuração fail-closed

Toda chave é validada por tipo e faixa antes de qualquer execução:

- booleano precisa ser `true`/`false` JSON — **`"false"` com aspas é ERRO**, não
  é interpretado como verdadeiro;
- inteiros precisam ser números JSON dentro da faixa declarada;
- caminhos precisam ter sintaxe válida;
- `ServidoresNTP` é validado peer a peer (`host[,0xN]`);
- `TelemetriaUrl` (7.6): https absoluta (http só para `localhost`), sem credenciais;
  `TelemetriaVariavelToken`: nome de variável de ambiente, nunca o token;
- chave desconhecida é **erro**, não aviso silencioso.

| Situação | Comportamento |
|---|---|
| `-ConfigPath` explícito com qualquer problema | **exit 7**, nada é executado |
| Modo `Corporativo` com qualquer problema | **exit 7**, nada é executado |
| Interativo, `config.json` local com problema | informa, roda com **padrões internos** e **bloqueia todas as operações destrutivas** na sessão |

**Chave desconhecida** (ex.: `"LimparChromee": false`) tem política por modo:
em **Corporativo é erro** (exit 7) — um erro de digitação não pode passar
silencioso numa implantação; nos demais modos vira **aviso**, a chave é ignorada
e o padrão interno seguro prevalece. Valores `null`, listas e objetos em campos
escalares são rejeitados sem lançar exceção.

---

## 8. Proteção de perfis

**Trava global.** Com `ExcluirContasLocais = false` (padrão), **nenhum** perfil
aparece como selecionável, em nenhum modo. No menu Técnico o operador pode
destravar só para a sessão digitando `DESTRAVAR`. Em modo Corporativo não
assistido, exclusão **nunca** ocorre — nem destravada.

**Administradores.** Não existe chave de configuração que os libere. A
verificação é por SID e associação real ao grupo `S-1-5-32-544`; a lista por
nome é apenas defesa adicional. **Se a enumeração do grupo falhar, nenhum perfil
é elegível na execução.**

**Conta ≠ perfil.** `PermitirRemoverPerfilDominio` e
`PermitirRemoverPerfilEntraID` removem **somente o perfil local desta máquina**.
A identidade no Active Directory ou no Microsoft Entra ID nunca é tocada — a
ferramenta não possui, e não tentará ter, essa capacidade.

**Demais barreiras** (uma basta para marcar `[-]`): perfil carregado; sessão
ativa ou RDP desconectada (comparada por SID); contexto de execução atual;
`S-1-5-18/19/20`, `S-1-5-80-*`, `S-1-5-82-*`; RIDs `-500/-501/-502/-503/-504`;
perfil especial; nome protegido; perfil que não é filho direto de `C:\Users`;
identidade indeterminada; sem fonte confiável de último uso; inatividade abaixo
do limite.

**Administradores aninhados.** A verificação expande grupos aninhados:
`Administradores → DOMÍNIO\Domain Admins → JOAO` torna `JOAO` protegido. Se um
grupo aninhado não puder ser expandido (sem linha de visão para o AD, por
exemplo), o resultado é **administrador INDETERMINADO** e **nenhum** perfil fica
elegível naquela execução. "Não consegui verificar" nunca é lido como "não é
administrador".

**Fluxo de exclusão — conta local**

```
revalidar → backup (se configurado) → remover conta local
   → a conta sumiu mesmo?  ── NÃO → ABORTAR, perfil preservado
                           └─ SIM → remover perfil (mecanismo do Windows)
   → fallback controlado, se necessário
   → ProfileList órfã (revalidada no instante da remoção)
   → verificação final: conta ausente + perfil ausente + pasta ausente + ProfileList ausente
```

**Fluxo de exclusão — perfil de domínio / Entra ID autorizado**

```
revalidar → backup (se configurado)
   → NENHUMA operação é enviada ao Active Directory ou ao Microsoft Entra ID
   → remover somente o perfil local desta máquina
   → ProfileList órfã (revalidada)
   → verificação final: identidade corporativa preservada + perfil local ausente
                        + pasta ausente + ProfileList local ausente
```

Se qualquer condição da verificação final não for satisfeita, o resultado é
**SUCESSO PARCIAL** ou **FALHA** — nunca SUCESSO.

**Revalidação imediata.** Nada coletado na tela de seleção é reaproveitado. No
instante de cada exclusão são reconsultados: SID do contexto, `Win32_UserProfile`,
`Loaded`, sessões, grupo Administradores, contas locais, tipo de identidade,
caminho atual, `ProfileList` e processos por SID, e a inatividade é recalculada.
Qualquer divergência aborta **aquele** usuário e os demais continuam.

---

## 7.1 Navegadores suportados (somente cache)

Chrome, Edge e Firefox mantêm suas chaves próprias (`LimparChrome`,
`LimparEdge`, `LimparFirefox`). Os demais entram pelo catálogo, controlados por
`LimparOutrosNavegadores` + `NavegadoresAdicionaisHabilitados`.

| Navegador | Família | Layout | Chave |
|---|---|---|---|
| Google Chrome (Stable/Beta/Dev/SxS) | Chromium | User Data | `LimparChrome` |
| Microsoft Edge (Stable/Beta/Dev/SxS) | Chromium | User Data | `LimparEdge` |
| Brave (Stable/Beta/Nightly) | Chromium | User Data | `Brave` |
| Vivaldi | Chromium | User Data | `Vivaldi` |
| Chromium | Chromium | User Data | `Chromium` |
| Yandex Browser | Chromium | User Data | `Yandex` |
| Avast Secure Browser | Chromium | User Data | `AvastSecure` |
| AVG Secure Browser | Chromium | User Data | `AVGSecure` |
| Opera | Chromium | perfil único | `Opera` |
| Opera GX | Chromium | perfil único | `OperaGX` |
| Mozilla Firefox | Gecko | Profiles | `LimparFirefox` |
| Waterfox | Gecko | Profiles | `Waterfox` |
| LibreWolf | Gecko | Profiles | `LibreWolf` |
| Pale Moon | Gecko | Profiles | `PaleMoon` |
| Tor Browser | Gecko | Profiles | `TorBrowser` — **só por raiz explícita** |

**Ignorados de propósito:** Edge WebView2, Electron, Teams, Discord e caches de
aplicativos. Não são navegadores comuns e não têm layout de perfil equivalente.

**Só cache é removido.** Preservados em Chromium: `Login Data`, `Cookies`,
`Network\Cookies`, `History`, `Bookmarks`, `Favicons`, `Web Data`,
`Preferences`, `Secure Preferences`, `Extensions`, `Sessions`, `Sync Data`,
autofill, tokens e certificados. Preservados em Gecko: `places.sqlite`,
`cookies.sqlite`, `logins.json`, `key4.db`/`key3.db`, `cert9.db`,
`permissions.sqlite`, `extensions`, `sessionstore` e backups, preferências e
favoritos.

**Detecção:** só a presença de uma raiz de dados reconhecida autoriza limpeza.
Registro/App Paths entram apenas como evidência auxiliar no log. Raiz não
comprovável ou com link inseguro na cadeia ⇒ `NÃO SUPORTADO/IGNORADO`.
Nenhuma varredura de disco, em nenhuma hipótese.

**Portáteis:** desligados por padrão. Só entram por
`RaizesNavegadoresPortateis`, com raiz absoluta, existente, fora de raiz de
volume/Downloads/Desktop/pastas pessoais e com cadeia de ancestrais limpa.

**Navegador aberto:** com `IgnorarNavegadoresEmUso=true` (padrão), o cache do
**perfil dono do processo** é poupado; os demais perfis são limpos. Dono
indeterminado ⇒ ignora tudo daquele navegador. Nenhum processo é encerrado.

---

## 8.1 Junctions, symlinks e mount points

Antes de enumerar **qualquer** raiz de limpeza, a própria raiz é verificada: se
for junction, symbolic link, mount point ou outro reparse point, ela é **ignorada
inteiramente** e o motivo vai para o log —

```
SKIP: raiz de limpeza é junction/symbolic link/reparse point — ignorada INTEIRAMENTE.
```

Isso impede o caso clássico de `...\AppData\Local\Temp` apontar para
`D:\DadosImportantes`. Desde a 7.2.0 a verificação vai além da raiz:
`Assert-NoUnsafeReparsePointChain` abre **cada ancestral existente** entre a
âncora confiável e o alvo. Se `C:\Users\joao\AppData` for junction, nada
abaixo dela é tocado — comparar prefixo de texto não prova nada.
`-ConfirmarResolucao` ainda compara o caminho validado com o resolvido pelo
sistema, detectando troca de caminho entre a validação e o uso. Dentro das árvores, links nunca são percorridos: quando
apropriado, remove-se apenas o vínculo, jamais o conteúdo do destino. Ao final
de um diretório já processado item a item, a remoção é feita **sem** `-Recurse`
e apenas se ele estiver comprovadamente vazio — um `-Recurse` de fecho
contornaria as validações anteriores.

---

## 9. Critério de inatividade

| Campo | Origem |
|---|---|
| `UltimoUsoConfiavel` / `FonteConfiavel` | `Win32_UserProfile.LastUseTime` ou `LastLogon` da conta local |
| `UltimoUsoAuxiliar` / `FonteAuxiliar` | `NTUSER.DAT` ou carimbo da pasta do perfil |
| `DataConservadora` | a **mais recente** entre confiável e auxiliar |
| `DiasInatividade` | hoje − `DataConservadora` |

Sem fonte **confiável**, o perfil é `DESCONHECIDO` e **NÃO ELEGÍVEL** — sempre.
7.5: `DiasInatividade` deixou de ser configurável — os limites são os das regras
(180 e 365 dias locais; 9 meses de calendário no AD), seção 0.A/0.B.
Fontes auxiliares só tornam o resultado mais conservador; a tabela nunca exibe
um carimbo auxiliar na coluna "último uso", que é reservada à fonte confiável.

---

## 9.1 Backup de perfil

> **7.5:** o backup é decidido pela REGRA (seção 0.C): sempre na Local180, nunca na
> AD9Meses e na Local365; `CriarBackupPerfil` é legada. Espaço ou tamanho desconhecidos
> agora BLOQUEIAM também em UNC. O texto abaixo descreve as validações do destino, que continuam.

Opcional (`CriarBackupPerfil`, padrão `false`) e, quando ligado, **obrigatório**:
se falhar, a exclusão é abortada. `Test-BackupDestino` valida destino existente
ou criável, destino fora do perfil de origem, origem fora do destino, ausência de
junction/symlink, caracteres válidos, permissão de escrita real e espaço livre.

O tamanho da origem é medido com `Measure-FolderExact` (sem limite de
profundidade). Se algo estiver inacessível, o resultado é **TAMANHO
INDETERMINADO** e a ferramenta não presume que há espaço: em destino local com
espaço desconhecido, aborta; em UNC, prossegue avisando que o robocopy ainda
pode falhar — e falha de robocopy (código ≥ 8) continua bloqueando a exclusão.
O log registra origem, destino, RunId, código do robocopy, tamanho estimado,
tamanho copiado e resultado.

## 9.2 Horário e NTP

**7.3.0:** a hora é sincronizada **automaticamente no início de cada execução
operacional** (`SincronizarHoraNoInicio`), e **sincronizar** foi separado de
**reconfigurar**. Por padrão os peers efetivos — inclusive os definidos por GPO —
são **preservados em qualquer máquina** (antes, máquinas fora de domínio tinham
os peers reescritos sempre).

| Situação | `ReconfigurarPeersNTP` | Resultado |
|---|---|---|
| Qualquer máquina | `false` (padrão) | só `w32tm /resync /rediscover`; peers preservados |
| W32Time sob GPO/MDM | qualquer | peers **nunca** reescritos |
| Workgroup, sem GPO | `true` | peers = `ServidoresNTP` (registrado como ALTERAÇÃO) |
| Membro de domínio, sem GPO | `true` + `ConfigurarNTPEmDominio=true` | peers alterados |
| Membro de domínio | `MarcarComoFonteConfiavel=true` | **recusado** |
| Controlador de domínio | `MarcarComoFonteConfiavel=true` | `/reliable:YES` isolado |

**rc3 — referência temporal validada.** A exclusão por idade usa "agora" =
UTC comprovado (sincronização REALIZADA nesta execução, com o UTC lido logo
depois, ou desvio medido dentro do limite) + tempo monotônico decorrido. O
relógio do sistema só é comparado com essa referência: se estiver a mais de
`LimiteDesvioRelogioSegundos` dela (salto para frente ou para trás), a evidência
deixa de valer e uma nova medição é tentada; sem nova evidência, `[RELOGIO]`.

`Realizado=true` só quando o `/resync` retorna 0 **e** a fonte posterior é
externa (não `Local CMOS Clock`/`Free-running System Clock`). Resync com retorno
≠ 0 deixa o módulo `PARCIAL` (código 4, contrato mantido da 7.2.2). A duração é
medida por `Stopwatch`, imune ao ajuste do relógio. A flag vale para o RunId
atual: a etapa não se repete no mesmo processo (menu Técnico 8 força nova
tentativa), simulação nunca conta como realização.

Em modo Auditoria, o módulo apenas lê `w32tm /query /source` — nenhum serviço ou
configuração é alterado. O log registra fonte antes, alteração aplicada, fonte
depois e resultado do `/resync`.

---

## 10. Log e relatório

Nome: `Manutencao_Windows_<data>_<hora>_<RUNID>.log`
Destino: `-LogPath` > `PastaLogs` > **Downloads** (interativo) ou
**`%ProgramData%\Manutencao-Windows\Logs`** (Corporativo) > `%TEMP%`.

Retenção (`RetencaoLogsDias`, padrão 30) e limite de detalhamento
(`LimiteDetalhamentoLogMB`, padrão 10). **Semântica exata:** ao atingir esse
tamanho, o log **para de detalhar item a item**; totais, avisos e erros
continuam sendo gravados. O arquivo não é truncado nem rotacionado.
`TamanhoMaximoLogMB` (nome da v7.1.0) continua aceito como **alias legado** e
alimenta o mesmo comportamento — configurações existentes não quebram. Registra RunId, versão, modo, computador,
contexto de execução, tarefas e código final.

**Privacidade:** caminhos, operações, status, tamanhos, SIDs e erros. Nunca
senhas, cookies, tokens, histórico ou conteúdo de arquivos.

Relatório JSON (`-RelatorioJson`, `GerarRelatorioJson` ou modo Corporativo):
`Manutencao_Windows_<RUNID>.json`, ao lado do log. Além dos campos da v7.1.0,
traz `ScriptHash` e `ConfigHash` (SHA256, para rastreabilidade de auditoria) e
`StartTime` / `EndTime` / `Duration`.

---

## 11. Changelog v7.0 → v7.1

**Segurança**
1. `ExcluirContasLocais` virou **trava global real** (antes só valia no modo Corporativo).
2. `ExcluirContasAdministrativas` **removida**: administradores são sempre protegidos.
3. Falha ao enumerar o grupo Administradores agora torna **todos** os perfis inelegíveis.
4. `ExcluirContasDominio`/`ExcluirContasEntraID` → `PermitirRemoverPerfilDominio`/`PermitirRemoverPerfilEntraID`; a exclusão de conta corporativa nunca é tentada.
5. Revalidação imediata reconsulta **tudo**, inclusive recalculando inatividade e tipo de identidade.
6. Processos identificados por **SID** (`GetOwnerSid`), não por nome — resolve a colisão `EMPRESA\joao` × `COMPUTADOR\joao`.
7. Após encerramento forçado, revalidação completa **de novo**; processo remanescente aborta.
8. Motor de limpeza e motor de perfil **separados**; `IdadeMinimaArquivoHoras` não afeta mais a remoção de perfil.
9. `Assert-CaminhoTemporario` e `Assert-CaminhoPerfil` são chamados **dentro** das funções destrutivas, em cada nível da recursão.
10. Exclusão de perfil exige filho direto de `C:\Users`, mesmo volume do sistema, `ProfileImagePath` conferindo com o SID e diretório que não seja reparse point.
11. Backup valida destino fora do perfil, junction, escrita real e **espaço livre + 10%**; falha aborta a exclusão.
12. `/reliable:YES` recusado fora de controlador de domínio (papel 4/5), com registro.
13. Configuração **fail-closed** com validação de tipo; `"false"` string é erro.
14. Config inválida em modo interativo degrada para padrões e **bloqueia tudo que é destrutivo**.
15. `LimparDadosPessoaisFirefox` isolado em seção avançada, com confirmação `CONFIRMAR`, proibido em Corporativo e fora de `Tudo`.

**Comportamento**
16. Corporativo sem `-Tarefas` → só Diagnóstico + Auditoria.
17. `Tudo` passou a ser um conjunto fechado e explícito.
18. `LimparPrefetch` agora **false** por padrão.
19. `IgnorarNavegadoresEmUso` (padrão true): navegador aberto → limpeza ignorada, nunca encerrada.
20. Auditoria usa `Measure-FolderSafely` (profundidade limitada, não segue reparse points) no lugar de `-Recurse` irrestrito.
21. Menu doméstico com 6 itens, sem acesso a perfis.
22. Log corporativo em `%ProgramData%`, com retenção e teto de tamanho.
23. Relatório JSON para RMM/Intune/SCCM.
24. Elevação preserva **todos** os parâmetros, inclusive `-Tarefas`, `-LogPath` e `-RelatorioJson`.
25. `.bat` reduzido a launcher: sem detecção de admin, sem UAC, sem `EnableDelayedExpansion`.

**Higiene**
26. `ModoCorporativo` removida do JSON (não tinha efeito) — o modo vem só de `-Modo`.
27. Esquema único (`$Script:Schema`) gera padrões, valida e documenta: config.json ↔ código ↔ menu ↔ README ficam obrigatoriamente em paridade.
28. README corporativo passou a recomendar assinatura digital em vez de `Bypass`.

---

## 12. Cenários esperados (revisão lógica — NÃO são resultados de execução)

| # | Entrada | Comportamento esperado | Proteção aplicada | Resultado |
|---|---|---|---|---|
| 1 | Windows 10 (build 19045) | Geração "Windows 10"; tudo disponível | build ≥ 17763 | 0/4 |
| 2 | Windows 11 (build 26100) | Idem, geração "Windows 11" | detecção por build, não por Caption | 0/4 |
| 3 | PowerShell 5.1 | Execução normal | só CIM, sem cmdlets 7-only | 0/4 |
| 4 | PowerShell 7 | Execução normal | sem `Get-WmiObject`; elevação usa `pwsh.exe` | 0/4 |
| 5 | Máquina doméstica | Ambiente "doméstico provável" | heurística conservadora | 0/4 |
| 6 | Domínio AD | Peers NTP preservados; perfis de domínio protegidos | `PartOfDomain` + tipo de identidade | 0/4 |
| 7 | Entra ID | `dsregcmd` detecta; SIDs `S-1-12-1` protegidos | `PermitirRemoverPerfilEntraID=false` | 0/4 |
| 8 | Híbrido AD+Entra | Ingresso "Híbrido"; ambas as proteções ativas | ambas as flags false | 0/4 |
| 9 | Administrador | Conjunto completo | — | 0/4 |
| 10 | Usuário padrão | Só o próprio perfil; oferta de elevação | `Get-PerfisNoDisco` restringe | 2 se nada limpo |
| 11 | Conta local antiga (>180d) | Aparece candidata **desmarcada**, só com trava destravada | trava global + 13 barreiras | 0 |
| 12 | Conta administrativa antiga | `[-]` PROTEGIDO — "membro do grupo Administradores" | SID em `S-1-5-32-544` | 0 |
| 13 | Usuário conectado | `[-]` — "contexto de execução atual" | comparação por SID | 0 |
| 14 | Sessão RDP desconectada | `[-]` — "sessão ativa/desconectada (Disc)" | `query user` + SID | 0 |
| 15 | Perfil carregado | `[-]` — `Loaded=True`; se carregar depois, revalidação aborta | revalidação imediata | 0/4 |
| 16 | `EMPRESA\joao` e `PC\joao` | Tratados como identidades distintas | SID em tudo: processos, sessões, ProfileList | 0 |
| 17 | Perfil órfão | Tipo "Órfão local"; candidato se destravado; conta não é removida | `Get-TipoIdentidade` | 0 |
| 18 | Navegador aberto | Limpeza daquele navegador ignorada | `IgnorarNavegadoresEmUso=true` | 0 |
| 19 | Junction dentro do cache | Vínculo removido só se o alvo estiver na lista branca; senão ignorado e registrado | `Get-AlvoDoLink` + `Assert-CaminhoTemporario` | 4 |
| 20 | JSON corrompido | Interativo: padrões + destrutivo bloqueado. `-ConfigPath`/Corporativo: aborta | fail-closed | 7 |
| 21 | Chave JSON desconhecida | Erro de configuração (não é ignorada) | validação contra o esquema | 7 |
| 22 | `"ExcluirContasLocais": "false"` | **Erro**: booleano precisa ser JSON real | sem coerção de string | 7 |
| 23 | `-ConfigPath` inexistente | Aborta imediatamente | caminho explícito é contrato | 7 |
| 24 | Backup dentro do perfil | Exclusão abortada antes de copiar | `Test-BackupDestino` | 6 |
| 25 | Sem espaço para backup | Exclusão abortada (exige origem × 1,1) | medição + `FreeSpace` | 6 |
| 26 | `-Modo Simulacao` | Tudo listado, zero escrita | trava lida dentro de cada motor | 0 |
| 27 | `-Modo Auditoria` | Só leitura; enumeração segura | trava + `Measure-FolderSafely` | 0 |
| 28 | Corporativo sem `-Tarefas` | Só Diagnóstico + Auditoria | padrão conservador | 0 |
| 29 | Corporativo com tarefas | Executa exatamente o pedido | lista explícita | 0/4 |
| 30 | `Win32_UserProfile` falha | Nenhum perfil avaliado; módulo FALHOU | fail-closed | 5 |
| 31 | Falha parcial de exclusão | Verificação tripla acusa resíduo; demais continuam | contadores separados | 6 |
| 32 | Caminho com espaços/`&`/`()` | Tratado corretamente | `-LiteralPath` em tudo; `Start-Process` com array | 0/4 |

---

## 13. Exemplo de log

```
==============================================================================
 Manutenção Windows Unificada v7.2.2 — RELATÓRIO DE EXECUÇÃO
==============================================================================
 RunId ..............: 7C2A9E10B4D3
 Início .............: 14/08/2026 09:12:04
 Modo ...............: Corporativo
 Computador .........: NB-FIN-014
 Contexto execução ..: CONTOSO\svc_manut     SID: S-1-5-21-...-1104
 Windows ............: Microsoft Windows 11 Pro
 Versão do SO .......: 10.0.26100 (build 26100) — 64-bit / AMD64
 Ingresso ...........: Híbrido (AD + Microsoft Entra ID)
 Papel da máquina ...: Estação membro de domínio
 Configuração .......: C:\Tools\Manutencao-Windows\Config\config.json
 Exclusão de contas .: BLOQUEADA (trava global)
==============================================================================
2026-08-14 09:12:05 [INFO ] Lista branca de limpeza: 24 raiz(es) autorizada(s).
2026-08-14 09:12:05 [INFO ] Nenhuma -Tarefas informada: executando apenas Diagnóstico e Auditoria (padrão conservador).
2026-08-14 09:12:07 [OK   ] TPM 2.0 presente.
2026-08-14 09:12:08 [OK   ] Secure Boot ATIVO.
2026-08-14 09:12:08 [AVISO] Windows UEFI CA 2023 ausente — DB/DBX precisam ser atualizados.
2026-08-14 09:12:11 [INFO ] ana\AppData\Local\Temp: 1.204 arquivo(s), 612,40 MB (3 item(ns) inacessível(is))
2026-08-14 09:12:13 [INFO ] Chrome — perfil de usuário: ana | em execução: True
2026-08-14 09:12:14 [INFO ] Fontes confiáveis: Win32_UserProfile.LastUseTime e LastLogon da conta local.
2026-08-14 09:12:14 [INFO ] TRAVA GLOBAL ATIVA: ExcluirContasLocais=false — nenhum perfil será selecionável.
2026-08-14 09:12:15 [OK   ] Perfis analisados: 7 | Candidatos à exclusão: 0 | Protegidos: 7
2026-08-14 09:12:15 [DETAL] Perfil: pedro | SID: S-1-5-21-...-1052 | Tipo: Local | Admin: NÃO | Confiável: 01/12/2025 08:14 (Win32_UserProfile.LastUseTime) | Auxiliar: 30/11/2025 22:03 (NTUSER.DAT) | Dias: 256 | trava global ativa (ExcluirContasLocais=false)
2026-08-14 09:12:15 [DETAL] Perfil: temp01 | Confiável: DESCONHECIDO (nenhuma) | Dias: -1 | sem fonte confiável de último uso
2026-08-14 09:12:16 [OK   ] Relatório JSON gerado: C:\ProgramData\Manutencao-Windows\Logs\Manutencao_Windows_7C2A9E10B4D3.json
==============================================================================
                    OPERAÇÃO CONCLUÍDA — SUCESSO
==============================================================================
Perfis analisados .........:          7
Perfis candidatos .........:          0
Diagnóstico               : CONCLUÍDO
Perfis de usuário         : CONCLUÍDO
Código de saída ...........: 0
==============================================================================
```

---

## 14. Exemplo de relatório JSON

```json
{
  "RunId": "7C2A9E10B4D3",
  "Versao": "7.2.2",
  "ScriptHash": "9F2C...A31D",
  "ConfigHash": "1B77...C4E0",
  "Computador": "NB-FIN-014",
  "SistemaOperacional": "Microsoft Windows 11 Pro (build 26100)",
  "Geracao": "Windows 11",
  "TipoIngresso": "Híbrido (AD + Microsoft Entra ID)",
  "Modo": "Corporativo",
  "Interface": "Tecnico",
  "Simulacao": false,
  "ContextoElevado": true,
  "ConfigOrigem": "C:\\Tools\\Manutencao-Windows\\Config\\config.json",
  "ConfigDegradada": false,
  "Tarefas": ["WindowsTemp", "UserTemp", "Navegadores"],
  "Inicio": "2026-08-14T09:12:04.1234567-03:00",
  "Termino": "2026-08-14T09:19:41.7654321-03:00",
  "StartTime": "2026-08-14T09:12:04.1234567-03:00",
  "EndTime": "2026-08-14T09:19:41.7654321-03:00",
  "Duration": "00:07:37",
  "DuracaoSegundos": 457,
  "Status": "SUCESSO PARCIAL",
  "ExitCode": 4,
  "Modulos": {
    "Windows Temp": "PARCIAL",
    "Prefetch": "IGNORADO",
    "Temporários de perfis": "CONCLUÍDO",
    "Chrome": "IGNORADO",
    "Edge": "CONCLUÍDO",
    "Firefox": "NÃO EXECUTADO"
  },
  "Metricas": {
    "ArquivosAnalisados": 15482,
    "ArquivosRemovidos": 14921,
    "ArquivosIgnorados": 561,
    "PastasAnalisadas": 34,
    "BytesLiberados": 9040281600,
    "UsuariosAnalisados": 7,
    "UsuariosCandidatos": 0,
    "UsuariosSelecionados": 0,
    "UsuariosExcluidos": 0,
    "UsuariosAbortados": 0,
    "UsuariosComFalha": 0,
    "BackupsCriados": 0,
    "PermissoesNegadas": 1,
    "Erros": 0,
    "Avisos": 7
  },
  "Erros": [],
  "Avisos": ["Chrome está em execução e IgnorarNavegadoresEmUso=true — limpeza ignorada."],
  "Log": "C:\\ProgramData\\Manutencao-Windows\\Logs\\Manutencao_Windows_2026-08-14_091204_7C2A9E10B4D3.log"
}
```

---

## 15. Limitações conhecidas

- `LastUseTime` pode ser atualizado por tarefas do sistema que carregam o perfil;
  o erro é sempre no sentido de **proteger demais**.
- Contas Entra ID não expõem `LastLogon` local: a avaliação depende de
  `LastUseTime`.
- Arquivos abertos não podem ser removidos — comportamento do Windows.
- `Get-Tpm` / `Confirm-SecureBootUEFI` não existem em toda edição ou em BIOS
  Legacy; a ferramenta degrada informando.
- Perfis fora de `C:\Users` (roaming/redirecionados) são deliberadamente
  protegidos, nunca alvo.
- O backup usa `robocopy /XJ`; arquivos bloqueados podem não ser copiados —
  o código de retorno é registrado.
- Não desinstala programas, não mexe em `WinSxS`, não altera GPO, não desativa
  serviços e não remove identidades de AD/Entra ID.


---

## 16. Matriz de não regressão v7.1.0 → v7.1.1

| Funcionalidade | v7.1.0 | v7.1.1 | Alteração |
|---|---|---|---|
| Limpeza `Windows\Temp` | sim | sim | MANTIDA + MELHORADA (raiz verificada contra junction) |
| Limpeza de temporários dos perfis | sim | sim | MANTIDA + MELHORADA |
| Limpeza opcional de Prefetch | sim | sim | MANTIDA — padrão passou a `true` na 7.2.0 |
| Limpeza Chrome / Edge / Firefox | sim | sim | MANTIDA + MELHORADA (decisão por SID) |
| Múltiplos perfis de navegador | sim | sim | MANTIDA |
| Proteção de dados pessoais de navegador | sim | sim | MANTIDA |
| Limpeza avançada de dados pessoais do Firefox | sim | sim | MANTIDA (confirmação `CONFIRMAR`) |
| Auditoria de usuários | sim | sim | MANTIDA + MELHORADA (não toca `w32time`) |
| Identificação de usuários inativos | sim | sim | MANTIDA |
| Gerenciamento assistido de perfis | sim | sim | MANTIDA + MELHORADA |
| Exclusão de contas locais autorizadas | sim | sim | MANTIDA + MELHORADA (aborta se a conta não sair) |
| Remoção de perfil local de domínio | sim | sim | MANTIDA + MELHORADA (fluxo e verificação próprios) |
| Remoção de perfil local Entra ID | sim | sim | MANTIDA + MELHORADA |
| Proteção absoluta de administradores | sim | sim | MANTIDA + MELHORADA (grupos aninhados) |
| Backup opcional de perfil | sim | sim | MANTIDA + MELHORADA (medição exata, UNC, contenção) |
| Detecção de processos por SID | sim | sim | MANTIDA |
| Encerramento avançado confirmado | sim | sim | MANTIDA + MELHORADA (revalidação completa depois) |
| TPM / Secure Boot / UEFI / CA 2023 | sim | sim | MANTIDA |
| Diagnóstico do sistema | sim | sim | MANTIDA |
| Sincronização de data/hora | sim | sim | MANTIDA + MELHORADA (peers ⟂ reliable) |
| Configuração NTP | sim | sim | MANTIDA + MELHORADA |
| Modo Doméstico / Técnico | sim | sim | MANTIDA |
| Modo Interativo / Auditoria / Simulação / Corporativo | sim | sim | MANTIDA |
| Execução silenciosa | sim | sim | MANTIDA |
| Seleção de tarefas corporativas | sim | sim | MANTIDA |
| Launcher `.bat` | sim | sim | MANTIDA |
| `config.json` | sim | sim | MANTIDA + MELHORADA (validação null/array, alias legado) |
| Logs textuais | sim | sim | MANTIDA + MELHORADA (semântica do limite) |
| Relatórios JSON | sim | sim | MANTIDA + MELHORADA (hashes e tempos) |
| Códigos de saída 0–8 | sim | sim | MANTIDA (sem renumeração) |
| Elevação administrativa | sim | sim | MANTIDA |
| Preservação de parâmetros na elevação | sim | sim | MANTIDA |
| Lista branca de caminhos | sim | sim | MANTIDA + MELHORADA (`Assert-OperationAllowed`) |
| Proteção contra junctions/symlinks | sim | sim | MANTIDA + MELHORADA (raiz verificada antes) |
| Limite de profundidade | sim | sim | MANTIDA |
| Idade mínima de temporários | sim | sim | MANTIDA (só temporários, nunca perfis) |
| Retenção de logs | sim | sim | MANTIDA |
| Estatísticas e relatório final | sim | sim | MANTIDA |

**Nenhuma linha REMOVIDA.**


---

## 17. Novidades da v7.2.0 (resumo)

**Corrigido:** a lista de caminhos críticos era uma única string por causa da
precedência do operador vírgula sobre o `+` — a barreira nunca casava. Agora é
array real e há teste para cada caminho.

**Cadeia de ancestrais:** nenhum junction/symlink/mount point em qualquer nível
entre a âncora e o alvo, em temporários, navegadores, perfis, backup e logs.

**Prefetch:** `true` por padrão. O Windows recria o cache; a primeira abertura
de cada aplicativo pode ficar temporariamente mais lenta.

**Catálogo de navegadores:** 15 definições, somente cache, sem varredura de
disco, portáteis apenas por raiz explícita.

**Inatividade estrita:** `TotalDays > 180`. 179,6 e 180,00 dias **não** são mais
elegíveis.

**Backup íntegro:** manifesto origem × destino substitui o critério de 50%;
robocopy interpretado bit a bit; integridade não comprovada bloqueia a exclusão.

**Revalidação após o backup** e imediatamente antes de cada etapa destrutiva.

**`-Tarefas`** aceita vírgula, ponto e vírgula e array; elevação preserva tudo,
aguarda a instância elevada e propaga o código real.

**Assinatura opcional** (`ExigirAssinaturaValida`, padrão `false`) com código 9;
`ScriptHash` e `ConfigHash` no relatório JSON.

### Limitações conhecidas da v7.2.0

- Layouts de navegador mudam entre versões; um layout desconhecido é ignorado,
  não adivinhado.
- Opera/Opera GX compartilham o executável `opera.exe`: a correlação por SID não
  distingue qual dos dois está aberto, e ambos são tratados conservadoramente.
- Tor Browser não é detectado automaticamente — por design.
- `Get-ManifestoPasta` percorre o perfil inteiro; em perfis muito grandes o
  backup obrigatório fica mais lento que na 7.1.1. É o preço de comprovar
  integridade em vez de estimá-la.
- A verificação por hash compara no máximo 20 divergências antes de parar, para
  não travar a execução.


---

## 18. Novidades da v7.2.1

**P0 corrigido:** o catálogo conhecia 15 navegadores, mas a lista branca era
montada à mão só com Chrome/Edge/Firefox — Brave, Opera, Vivaldi, Yandex,
Waterfox, LibreWolf, Pale Moon, Avast e AVG eram detectados e depois
**bloqueados** por `Assert-CaminhoTemporario`. A lista branca agora é **gerada
pelo catálogo**, com caches **exatos** por perfil.

**Três barreiras** antes de qualquer remoção de cache de navegador: navegador
reconhecido → perfil interno reconhecido → cache declarado.

**Raiz de volume:** `C:\` deixou de virar `C:` (forma drive-relative) na
normalização. Em modo Corporativo, `DestinoBackup`, `PastaLogs`, `-LogPath` e
`-ConfigPath` precisam ser totalmente qualificados.

**Diretórios:** ancestrais validados **antes** do `New-Item`
(`New-DiretorioSeguro`), nunca criando através de junction.

**Backup:** Manifesto A → robocopy → Manifesto B → destino. Origem que muda
durante a cópia obriga uma repetição; persistindo, a exclusão é abortada.
Manifesto guarda `LastWriteTimeUtc`; hash opcional compara todos os arquivos;
arquivos extras no destino são detectados.

**Perfis:** Chromium por marcador estrutural (não só pelo nome); Gecko por
`profiles.ini`, com perfil absoluto fora da raiz protegido por padrão.

**Processos:** `ExecutablePath` confirma a instalação para executáveis genéricos
como `browser.exe`; sem comprovação, nenhum perfil daquele navegador é limpo.

**Tor Browser:** habilitado na lista, mas a **raiz explícita é a trava real** —
e a ferramenta avisa quando falta. Novo formato
`NavegadoresPortateisConfigurados` (Navegador + Raiz) tem precedência sobre o
legado `RaizesNavegadoresPortateis`.

**Log/JSON:** retenção roda **depois** do cabeçalho (as mensagens não somem
mais); `-LogPath` explícito em Corporativo falha fechado em vez de trocar de
destino em silêncio; `ExigirRelatorioJsonNoCorporativo` liga a falha do JSON ao
status e ao código de saída; o código de saída é calculado **depois** dos
artefatos obrigatórios.

### Limitações conhecidas da v7.2.1

- A lista branca é montada no início da execução: um perfil de navegador criado
  **durante** a execução não estará autorizado — e não será limpo (conservador).
- Montar a lista branca enumera perfis de todos os navegadores instalados; em
  máquinas com muitos perfis isso acrescenta alguns segundos à inicialização.
- Opera e Opera GX compartilham `opera.exe`: a confirmação por `ExecutablePath`
  distingue as instalações, mas processos sem `ExecutablePath` legível tornam o
  proprietário indeterminado e ambos são poupados.
- O limiar de "arquivos extras" no backup (5 itens ou 5%) é heurístico; um
  destino reaproveitado manualmente pode reprovar o backup — por segurança.


---

## 19. Novidades da v7.2.2

**P0 — dados pessoais do Firefox voltaram a funcionar.** A whitelist granular da
v7.2.1 é de **caches**; `cookies.sqlite` e `places.sqlite` ficam na raiz do
perfil, então a rotina avançada era bloqueada pelo próprio motor de temporários.
Ampliar a whitelist para o perfil inteiro autorizaria também `logins.json`,
`key4.db` e `cert9.db` — remédio pior que a doença. A solução é
`Remove-FirefoxPersonalDataSafely`, um motor **dedicado** com lista **fechada**
de dois arquivos, que exige perfil vindo de `Get-PerfisDeNavegador`, arquivo
diretamente no perfil, cadeia de ancestrais limpa e arquivo comum.

**P0 — whitelist reconstruída ao mudar navegadores.** `Initialize-RaizesTemporarias`
zera `RaizesTemporarias`, `CachesNavegadorAutorizados` e
`RaizesPortateisEfetivas` no início, e o menu 4b passa a reconstruí-la. Desligar
um navegador durante a sessão não deixa mais autorização residual.

**P0 — âncoras `C:` eliminadas.** `Invoke-RetencaoLogs` usava
`GetPathRoot(...).TrimEnd('\')`, que produz a forma drive-relative `C:` e fazia
a validação de cadeia falhar silenciosamente — a retenção nunca rodava em pasta
na raiz de um volume. Todas as âncoras passam por `Get-CaminhoNormalizado`.

**P0 — relatório JSON transacional.** Serializa → grava `.tmp` → relê e valida o
JSON → move atomicamente. Uma única publicação, com status e código de saída
recalculados depois dela. Com `ExigirRelatorioJsonNoCorporativo=true`, falha em
qualquer etapa impede código 0.

**Resultado por módulo:** cada tarefa registra `Solicitado`, `Executado`,
`Status`, `Motivo`, `ItensProcessados`, `ItensIgnorados` e `BytesLiberados`. Uma
tarefa **explicitamente solicitada** que falhe ou fique parcial rebaixa o
resultado global — `-Tarefas Hora` com `/resync` falhando agora dá `SUCESSO
PARCIAL` e código 4, em vez de sumir no total.

**Outros:** `Get-DownloadsFolder` só resolve (nunca cria); UNC exige servidor
**e** compartilhamento; portáteis validados contra o catálogo, com propriedades
restritas a `Navegador`/`Raiz` e dedup após normalização; `PadroesExecutablePath`
declarados no catálogo em vez de fragmento derivado da pasta de dados;
`profiles.ini` lido por seção completa; backup compara `LastWriteTimeUtc` com
tolerância de 2s e recusa destinos impróprios (perfil de outro usuário, `TEMP`,
pasta do Windows, cache autorizado).

### Limitações conhecidas da v7.2.2

- O `.bat` repassa parâmetros adicionais, mas o CMD tem limites próprios de
  quoting (`%`, `^`, `!` com expansão atrasada). Para automação corporativa com
  argumentos complexos, chame o `.ps1` diretamente — é o caminho recomendado.
- A tolerância de 2s no timestamp cobre FAT/exFAT; relógios de servidores SMB
  muito dessincronizados podem gerar verificação por hash desnecessária (custo,
  não risco).
- `Get-ModulosDaTarefa` mapeia tarefa → módulo por nome fixo; um módulo novo
  precisa ser acrescentado lá para influenciar o status global.

---

## 20. Novidades da v7.3.0

### 20.1 Correção de carregamento — e uma admissão

As versões **7.2.0, 7.2.1 e 7.2.2 não carregavam**. A linha 341 usava `\"`
dentro de uma string entre aspas duplas; no PowerShell `\` é literal (o escape é
a crase), então o parser falhava com `UnexpectedToken`. Confirmado pelo parser
real (PowerShell 7.5.3) e por você (5.1.26100.9549 e 7.6.5). As "verificações de
sintaxe" das entregas anteriores eram checagens de balanceamento, não o parser
do PowerShell — e a 7.2.2 ainda declarava a versão 7.2.1 (um patch abortou antes
de gravar). **Mudança de método:** toda alteração desta versão passou pelo parser
real antes de avançar, e as suítes abortam sem carregar nada se houver erro de
sintaxe.

### 20.2 Preparação inicial (toda execução operacional)

Validação de parâmetros e tarefas → elevação → bloqueio de instância única
(mutex `Global\ManutencaoWindowsUnificada`) → sincronização de hora →
TPM/Secure Boot/inventário de certificados UEFI → operação escolhida.
Auditoria só consulta; Simulação não sincroniza nem altera nada.

### 20.3 Servicing: ordem e justificativa

1. **`chkdsk <volume do Windows> /scan`** (online; só NTFS — ReFS/outros ficam
   `NÃO APLICÁVEL`). Primeiro, porque reparar imagem e arquivos sobre um volume
   com metadados inconsistentes é inútil e arriscado. Se o volume exigir reparo
   offline, DISM/SFC são **adiados** e o reparo offline fica disponível no menu
   Técnico 14 (confirmação digitada `AGENDAR`, `fsutil dirty set`, **sem
   reinício automático**).
2. **`DISM /Online /Cleanup-Image /RestoreHealth`** antes do SFC: o SFC usa o
   repositório de componentes como origem; com o repositório corrompido ele não
   consegue reparar. *(Etapa extra, documentada — não estava no pedido original.)*
3. **`sfc /scannow`**: o resultado é correlacionado às entradas `[SR]` do
   `CBS.log` gravadas **a partir do início desta execução**; retorno 0 sem
   evidência não é tratado como sucesso.
4. **`DISM /AnalyzeComponentStore`** → **`/StartComponentCleanup`** somente se a
   análise recomendar (`LimparComponentesSomenteSeRecomendado`); **nunca
   `/ResetBase`**.

DISM roda com `/English` (interpretação estável). Códigos: DISM `3010` →
`PENDENTE REINICIALIZAÇÃO`; `0x800F081F`/`0x800F0906`/`0x800F0907` com motivo
específico; CHKDSK `0`/`1`/`2` sem falha, `3` → `PARCIAL` com reparo offline. O
código bruto vai para o JSON (`CodigoNativo`). Sem timeout artificial (indicador
de atividade periódico); servicing é bloqueado se já houver reinicialização de
servicing pendente.

### 20.4 Certificados UEFI (CA 2023 do Secure Boot)

Procedimento oficial da Microsoft para atualizações gerenciadas por TI
(KB5068202): gravar `AvailableUpdates = 0x5944` em
`HKLM\SYSTEM\CurrentControlSet\Control\SecureBoot` e disparar a tarefa
`\Microsoft\Windows\PI\Secure-Boot-Update`. **A ferramenta nunca reinicia.**

Pré-condições (qualquer falha → nada é gravado): Secure Boot ativo; tarefa
presente; dispositivo **não** gerenciado por política (`AvailableUpdatesPolicy`
presente → `NÃO APLICÁVEL`; esse valor é só referência e nunca é escrito);
nenhuma atualização em andamento; BitLocker com protetor de recuperação
verificável (a chave nunca é lida); revalidação imediata de
`AvailableUpdates = 0` antes de gravar.

Estados: `Atualizado` (`UEFICA2023Status = Updated`; a máscara final `0x4000` é
normal — zero não é exigido), `PendenteReinicio` (`0x4100` ou evento 1800),
`BloqueadoFirmware` (1802), `KEKOEMAusente` (1803), `BloqueadoBitLocker` (1032),
`Erro` (`UEFICA2023Error ≠ 0`), `MigracaoIncompleta`, `NaoIniciado`.
**Solicitação aceita não é atualização:** sem `Updated` após a(s)
reinicialização(ões), o módulo fica `PENDENTE REINICIALIZAÇÃO`, não `CONCLUÍDO`.

### 20.5 Política de 365 dias (exclusão sem backup)

- Escopo: contas locais comuns e perfis locais inativos há **mais de** 365 dias
  (365 dias exatos **não** qualificam). Domínio/Entra ID: apenas o perfil local;
  a conta no diretório nunca é tocada.
- Proteções com códigos estáveis: `[ADMIN]` (direto ou aninhado),
  `[ADMIN_INDET]`, `[ATUAL]`, `[CARREGADO]`, `[SESSAO]`, `[SERVICO]`,
  `[INTERNA]`, `[RID]`, `[NOME]`, `[ESPECIAL]`, `[DEPENDENCIA]` (conta usada por
  serviço/tarefa agendada, ou inventário incompleto), `[TIPO]` (identidade não
  confiável), `[RELOGIO]` (referência temporal não validada), `[TRAVA]`,
  `[CAMINHO]`, e `SEM_FONTE` / `DATA_FUTURA` / `ABAIXO_LIMITE`.
- Nunca encerra processos, nunca pergunta, sem seleção individual; revalidação
  imediata antes de cada exclusão; log registra `BackupRealizado=false`.
- Conta **sem** perfil só é removida com `LastLogon` comprovado > 365 dias.
- Chave `ExcluirInativos365SemBackup` (padrão `true` na 7.3.0 — **`false` desde a 7.4.0**, e cumulativa com `ExcluirContasLocais`; ver seção 0); com configuração degradada
  ela é forçada a `false`.

### 20.6 Contrato de estado por módulo

Cada módulo registra: `RunId`, `Solicitado`, `OrigemDaSolicitacao`, `Tentado`,
`Executado` (somente execução real), `Realizado`, `Simulado`, `Status`,
`Resultado`, `Motivo`, `Inicio`, `Fim`, `DuracaoSegundos`, `CodigoNativo`,
`Evidencias`. `SIMULADO` nunca é `Executado` nem `Realizado`. Novos status:
`NÃO APLICÁVEL`, `PENDENTE REINICIALIZAÇÃO`, `EM EXECUÇÃO`.

### 20.7 Outras correções

- **Código de saída:** `Invoke-Main` não devolve nada pelo pipeline; o código
  fica em `$Script:Estado.ExitCodeFinal`; o relatório silencioso usa
  `Write-Host`. Verificado em processo real: o código observado pelo sistema
  operacional é o mesmo gravado no JSON.
- **JSON:** a publicação recusa destino que seja diretório ou link e confirma o
  arquivo final válido.
- **Elevação:** barra invertida final agora é dobrada antes da aspa de
  fechamento (`C:\Minha Pasta\` engolia os argumentos seguintes).
- **Launcher:** normalização única; parâmetro explícito vence atalho; último
  atalho de modo vence; `-Tarefas` sem aspas é reunido com `;`.
- **Exclusão:** `ProfileList` obrigatória (exceto resíduo pré-validado); "órfão
  local" só com mapa de contas completo **e** confirmação positiva por SID;
  processos por SID retornam `{Confiavel, Processos, Erro}`; comparação de
  inatividade única, estrita e com relógio injetável.
- **Clear-UserTemp:** motivos agregados (inexistente, não listável, bloqueado,
  executado).

### 20.8 Matriz de testes

| Item | Estado | Evidência |
|---|---|---|
| Parser real nos três `.ps1` | **PASS AUTOMATIZADO** | PowerShell 7.5.3, zero erros |
| `Tests/Invoke-TestesLogica.ps1` | **PASS AUTOMATIZADO** | 171/171, PowerShell 7.5.3 / Ubuntu 24.04, dependências simuladas |
| Testes de mutação | **PASS AUTOMATIZADO** | 16/16 defeitos reintroduzidos foram detectados |
| Código de saída do processo real | **PASS AUTOMATIZADO** | códigos 7 e 8 idênticos no processo e no JSON (fora do Windows) |
| Windows PowerShell 5.1 | **NÃO TESTADO** | — |
| `Tests/Invoke-Tests.ps1` (suíte Windows) | **NÃO TESTADO** | apenas análise sintática |
| `Tests/Test-Launcher.ps1` / `.bat` via `cmd.exe` | **NÃO TESTADO** | apenas análise sintática |
| UAC, AD, Entra ID, TPM, Secure Boot, BitLocker, firmware | **NÃO TESTADO** | roteiro em `TESTES-MANUAIS.md` |
| W32Time, DISM, SFC, CHKDSK reais; exclusões reais | **NÃO TESTADO** | roteiro em `TESTES-MANUAIS.md` |
| **PASS EM WINDOWS REAL** | **nenhum item** | — |

Rodar: `pwsh -NoProfile -File .\Tests\Invoke-TestesLogica.ps1` (ou
`powershell.exe`). A suíte não toca o sistema.

### 20.9 Fontes

- **KB5068202** — *Registry key updates for Secure Boot: Windows devices with
  IT-managed updates* (Microsoft Support; página atualizada em 17/09/2026,
  **consultada em 25/09/2026**): `AvailableUpdates = 0x5944`,
  `AvailableUpdatesPolicy` (somente referência), `UEFICA2023Status` /
  `UEFICA2023Error`, tarefa `Secure-Boot-Update`, sequência `0x5944 → 0x4100 →
  0x4000`.
- Eventos 1800/1801/1802/1803/1808/1032, sintaxe do `w32tm`, CHKDSK, DISM e SFC:
  **não reconsultados nesta sessão** — baseados nas referências que você forneceu
  e em conhecimento prévio. Confirmar em ambiente real.

### 20.10 Limitações

- Nenhum teste em Windows real nesta entrega; PowerShell 5.1 não executado.
- Fonte de hora: reconhece `CMOS`, `Free-running` e `Execução Livre`; outras
  localizações do `w32tm` não foram verificadas.
- SFC depende do `CBS.log`: rotação/compactação pode ocultar entradas
  (resultado `Indeterminado` → `PARCIAL`).
- Certificados UEFI: confirmação só depois de reinicialização(ões); alguns
  firmwares exigem atualização de BIOS/UEFI do fabricante.
- `ExclusaoUsuarios` mudou de significado (ver seção 4).
- Launcher: aspas **dentro** de valores não são suportadas; para automação
  complexa, chame o `.ps1` diretamente.
