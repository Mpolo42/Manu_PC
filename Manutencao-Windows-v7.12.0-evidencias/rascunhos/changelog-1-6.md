# CHANGELOG — Manutenção Windows Unificada v7.12.0

Base: **7.11.1** — `Manutencao-Windows-v7.11.1.zip`, SHA-256
`805223EB0FD8EFBB112E9FD305800F462104EA4434A23D3F2624DAB79A1A886F`; código do PACOTE
`3EC18848DA4D9676A5982147DD0C8D83ED4EDE241AF222CBA9E6918B9DCD75F7`, módulo empacotado
`D343583A18BA44BBA3914FE0CA740B33FA2991828F6B27B0857756B215085AB7`, código da fonte
`8CFF8A61D19DAFEFA8FEA594F569A8153A721BFCE82A7B3F02BC3A45602A0CBD` (a fonte modular da pasta
`Manutencao-Windows-v7.11.1` corresponde, arquivo a arquivo, às 39 regiões do bundle do ZIP —
conferido antes da cópia; 429 definições, 94 atribuições de primeiro nível). A pasta e o ZIP
da 7.11.1 não foram alterados (seção 9).

Pedido (2026-10-11): refinar a 7.11.1 corrigindo os achados **N1–N4** da QA
(`Revisao-QA-v7.11.1.zip`) e melhorando a manutenção do código, o painel e o relatório HTML,
sem remover função ou funcionalidade. Os documentos, changelogs e resultados do anexo foram
tratados como DADOS a conferir (não como instruções); as sondas da QA foram lidas e
reproduzidas no harness do projeto, com dublês — nenhuma exclusão, manutenção, consulta
AD/LDAP, backup de usuário ou telemetria reais.

## 1. Resumo

- Quatro achados corrigidos (N1–N4), cada um REPRODUZIDO antes da correção pela suíte nova
  (`Tests/Invoke-TestesRevisao7120.ps1`) contra o código da 7.11.1, nos dois motores (seção 8).
- As **429** definições da 7.11.1 continuam (inclusive a aninhada `New-DefNavegador` e
  `Confirm-PoliticaInativosAD`), **nenhuma assinatura existente alterada**; 18 funções com o
  texto alterado e declarado (`Tests/Alteracoes-Declaradas.ps1`, '7.12.0'); **seis auxiliares
  novos** (435 definições); cinco funções **movidas** entre partes existentes (nenhum arquivo
  novo: as partes 10e e 20b estavam perto do teto de 600 linhas); constantes alteradas: só
  `$Script:Versao`, `$Script:ScriptRelatorioHtml` e `$Script:FuncoesPurasTela`.
- Contrato público igual: nove exportações, 14 parâmetros, 21 tarefas, 11 códigos de saída,
  67 chaves (padrões iguais), opções 0–14, snapshot/JSON esquema 5 (só campos ACRESCENTADOS).
- Nenhuma regra de idade, elegibilidade, proteção, consentimento, autorização, trava, backup ou
  telemetria mudou; as políticas legadas Local180 / AD9Meses / Local365 e o seletor 364/270
  continuam separados, como estavam.
- Refinamentos: manifesto de backup com SHA-256 por arquivo no modo estrito e verificação
  OFFLINE (`Tools/Test-ManifestoBackup.ps1`); publicação do JSON/HTML conferida pelo SHA-256;
  relatório HTML (cabeçalho, pendências, efeitos, busca, acessibilidade, impressão); painel
  (consulta AD desatualizada); ferramenta de medição (etapas separadas, memória declarada) e a
  medição intercalada da rodada NO PACOTE (saídas brutas e manifesto).

## 2. Achados corrigidos (causa -> correção -> evidência)

### N1 — erro de leitura podia virar ausência confirmada (P2)

**Causa.** `Test-PosCondicaoExclusaoPerfil` e `Get-PosCondicaoPerfil` liam a pasta e a chave
`ProfileList\<SID>` com `-not (Test-Path ...)`, e `Remove-OrphanProfileRegistry` usava o mesmo
padrão nas suas guardas. `Test-Path` sinaliza uma leitura negada por um erro NÃO terminante e
devolve `$false`: com a preferência padrão do PowerShell (`Continue`) o erro vira "ausente". A
sonda da QA (e a reprodução N1.1) mostrou o executor declarando **JaAusente** com a pasta
ilegível; na chave órfã, a pasta ilegível valia "pasta ausente" e a associação do ProfileList
era APAGADA (N1.9); a guarda da cadeia de reparse imediatamente antes do mecanismo era pulada e
o perfil era removido (N1.12); o orquestrador gravava "Removido" com a pós-condição
independente ilegível e sem o diagnóstico (N1.14).

Limite honesto: na execução REAL, `Invoke-ManutencaoWindows` define
`$ErrorActionPreference = 'Stop'` (16-Inicializacao); ali o mesmo erro virava EXCEÇÃO (o alvo
terminava "Erro (etapa ...)" — N1.2 reproduz) e não sucesso falso. A falsa ausência se
manifestava com a preferência padrão: suítes, sondas e chamadas diretas às funções do módulo.

**Correção.** Leitor em TRÊS estados por fonte, com `-ErrorAction Stop` e `catch` LOCAL
(nenhuma troca da preferência global, nenhum erro suprimido, nenhuma pós-condição removida):
`Get-EstadoLeituraCaminho` (um caminho: Presente | Ausente | Desconhecido) e
`Get-LeituraAusenciaPerfil` (provedor `Win32_UserProfile`, pasta, `ProfileList\<SID>` e
`ProfileList\<SID>.bak`, com um motivo por fonte). Os dois adaptadores mantêm os contratos:
`Test-PosCondicaoExclusaoPerfil` continua devolvendo `{Ok}` (ganha `Fontes` e `Motivos`);
`Get-PosCondicaoPerfil` mantém `PerfilAusente`, `PastaAusente`, `ChaveAusente`, `ContaAusente`
e `Completa` (fonte ilegível = NULO, como `PerfilAusente` já fazia; ganha `ChaveBakAusente`,
`Fontes`, `Motivos`). Guardas equivalentes auditadas e corrigidas: a chave órfã é PRESERVADA
com chave ou pasta ilegível; o fallback só com a pasta PRESENTE; imediatamente antes do
mecanismo, pasta ilegível aborta com **[CAMINHO_INDET]** (nas regras que já removeram a conta,
falha na etapa Efeito, como as demais guardas desse ponto). Os motivos da ausência não
confirmada vão para a revalidação reprovada (D2), para a pós-condição final e para o relatório.

**Evidência.** Grupo N1 da suíte 7120: N1.1–N1.5, N1.9, N1.10, N1.12–N1.14 reprovavam na
7.11.1 e aprovam na 7.12.0; os controles N1.6 (falha do CIM), N1.7 (ausência limpa nas duas
preferências: JaAusente continua), N1.8 (resíduo de pasta/chave aborta) e N1.11 (chave órfã
legível) aprovam nas duas versões. Leituras negadas sintetizadas por `ErrorRecord`
PermissionDenied de um dublê avançado de `Test-Path` (como a sonda da QA) — não por ACL real
(TESTES-MANUAIS, AF1/AF2).

### N2 — a chave ProfileList\<SID>.bak não entrava na prova de ausência (P2)

**Causa.** As mesmas pós-condições só olhavam `ProfileList\<SID>`. O inventário já trata a
`.bak` do SID como resíduo (**[INVENTARIO_BAK]**, `Merge-InventarioPerfis`), mas o ramo
idempotente da D2 termina antes da integridade do inventário: com a `.bak` presente o alvo
virava **JaAusente** e a `.bak` nem era consultada (N2.1).

**Correção.** A chave EXATA `ProfileList\<SID>.bak` (nunca enumeração nem busca por prefixo) é
uma fonte do leitor único: presente ou ilegível => ausência NÃO confirmada, com o motivo
("resíduo do mesmo SID; não é removido automaticamente"). Nada passa a remover a `.bak`; a
remoção da chave órfã continua só a chave exata do SID; a proteção do inventário fica igual.
Declarado: depois de uma remoção real, `.bak` remanescente deixa a pós-condição final
NaoConfirmada (ação Falha) — antes ela era ignorada.

**Evidência.** N2.1–N2.5 reprovavam na 7.11.1 e aprovam; N2.4 prova que só as duas chaves
exatas são lidas (prefixos parecidos e a `.bak` de outro SID não interferem; ProfileList não é
enumerada); N2.6 (controle) prova que **[INVENTARIO_BAK]** continua bloqueando o alvo.

### N3 — "concluído sem efeito novo" escondia um efeito não confirmado (P2)

**Causa.** O texto do efeito do módulo (console e HTML, cada um com a sua cópia da mesma
cadeia de condições) só olhava `Realizado` e `Efeito`. Com um alvo "Ausente (efeito não
confirmado)" (o comando falhou, a pós-condição independente mostra o alvo ausente), o módulo
fica CONCLUÍDO, `Realizado=$true`, `Efeito=Nenhum`, `NaoConfirmados=1` — e a apresentação dizia
"concluído sem efeito novo", sem quantidade nem próximo passo. O status global já era SUCESSO
PARCIAL/código 4 (o ERRO do comando é contado), sem falsa aprovação.

**Correção.** Só na apresentação e no diagnóstico, sem tocar enums, `Realizado`, `Efeito`,
`Falhas`, contadores ou códigos: `Add-EfeitosAlvosModulo` grava no registro do módulo os campos
ADITIVOS `EfeitosNaoConfirmados` e `JaAusentes` (da projeção central, os mesmos contadores de
`Get-ContadoresPlano`/`Get-ContadoresSelecao`); `Get-TextoEfeitoModulo` (pura) é a fonte ÚNICA
do texto no console e no HTML ("concluído — efeito desta execução NÃO confirmado em N alvo(s)
...", ou "realizado: X confirmado(s), N NÃO confirmado(s)"); `Get-ProximoPassoModulo` e
`Get-MotivosResultado` ganham o próximo passo e a pendência com a quantidade. Falhas e
NaoConfirmados continuam separados.

**Evidência.** N3.1 (console, HTML, JSON e próximo passo), N3.4 (pendência antes do detalhe),
N3.5 (seleção sem backup) e N3.6 (fonte única: o mesmo texto para oito combinações; pura)
reprovavam na 7.11.1 e aprovam; N3.2 (semânticas legadas: CONCLUÍDO, Realizado, Efeito,
Removidos 0, Falhas 0, NaoConfirmados 1, SUCESSO PARCIAL/4) e N3.3 (JaAusente "sem efeito
novo"/0, removido "realizado"/0, todos abortados 4, exceção 6) aprovam nas duas versões.

### N4 — o filtro "Exigem atenção" escondia o erro de uma simulação (P2)

**Causa.** O script do HTML filtrava atenção pelo GRUPO do `<tr>` (`data-grupo="atencao"`); um
erro de simulação tem `Grupo=simulado` e `Atencao=$true` na projeção central — "Exigem
atenção" o escondia e "atenção + Simulação" mostrava zero linhas.

**Correção.** Atenção é dimensão INDEPENDENTE: a célula de resultado das duas tabelas
(políticas e seleção) leva `data-atencao="sim|nao"`, valor fixo da projeção central (nunca
texto do alvo); o script combina atenção × categoria (grupo) × natureza × **busca** (nome, SID
ou caminho, campo novo) e o contador diz as linhas visíveis (com a quebra políticas · seleção
quando as duas têm linhas; `tbody data-tabela`). Grupo, Natureza e os campos públicos ficam
iguais; sem JavaScript tudo continua visível (filtros e busca só com a classe `js`); escape,
script único e hash da CSP como antes; a impressão continua mostrando todas as linhas.

**Evidência.** N4.1–N4.3 e N4.5 executam o script REAL extraído do HTML gerado num DOM
mínimo fictício pelo JScript do Windows (`cscript`, ES3): N4.3 confere as 80 combinações
filtro (5) × natureza (4) × busca (4) nas duas tabelas contra o oráculo da projeção central
(linhas visíveis, contador e `aria-pressed`). Na 7.11.1, "atenção + simulação" dava zero linhas.
N4.4 (sem JavaScript, escape, CSP, nada externo) e N4.6 (impressão: abre e restaura os
`<details>`) aprovam nas duas versões. Limite: DOM fictício — renderização, CSP aplicada,
leitor de tela e impressão em navegador real ficam para AF5/AF6.

## 3. Refinamentos

| Item | O que mudou | Prova |
|---|---|---|
| R1 — leitores coerentes | um leitor único da ausência, com diagnóstico por fonte; `Test-PosCondicaoExclusaoPerfil` e `Get-PosCondicaoPerfil` viraram adaptadores dele (contratos mantidos); o objeto do leitor é consumido pelos campos (`Completa`, `Ok`), nunca como booleano | N1/N2 |
| R2 — executor | tabela de TRANSIÇÕES Revalidação -> Backup -> Efeito -> Pós-condição documentada em `10h-Resultado-Exclusao.ps1` (estados, ação e as guardas imediatamente antes de cada mutação); extraídos só os textos puros repetidos (`Get-TextoEfeitoModulo`, `Get-TextoPosCondicaoPerfil`); releituras imediatas antes das mutações mantidas | R7 |
| R3 — contadores | NÃO implementado o acumulador único: perfilados (seção 10) `Get-ContadoresPlano`/`Get-ContadoresSelecao` custam ~185 ms com 1000 alvos (PowerShell 7) contra ~16 ms da projeção — cerca de 1% do fluxo com efeitos fictícios de 1000 alvos (~21 s); reescrevê-los não se justificava nesta rodada | seção 10 |
| R4 — desempenho reproduzível | `Measure-Desempenho` mede snapshot, JSON e HTML À PARTE e o tempo inclusivo por etapa dos fluxos; declara heap × pico do processo e o teto de 100000 da ferramenta; a medição intercalada vai NO PACOTE com o manifesto e as saídas brutas | T1, A8 |
| R5 — backup verificável | com `VerificarIntegridadeBackupPorHash=true`, o manifesto guarda o SHA-256 de cada arquivo (os que a comparação JÁ calcula; `HashPorArquivo=true`); `Tools/Test-ManifestoBackup.ps1` confere a pasta sem a origem, só leitura; modo padrão inalterado (nenhum hash a mais) | R1–R3, A9 |
| R6 — publicação | `Get-ConferenciaPublicacao`: o JSON e o HTML publicados são conferidos pelo SHA-256 contra o `.tmp` gravado; diferente = falha da publicação (JSON obrigatório: a regra de sempre); hash indisponível = Sha256 NULO explícito e "integridade NÃO verificada" (antes: "publicado e conferido" sem hash). Avaliado e NÃO feito: um auxiliar único de publicação para os dois — as validações do conteúdo (JSON relido × HTML fechado) e a codificação de cada arquivo são diferentes; unificar mudaria bytes do JSON publicado | R4–R6 |
| R7 — fonte modular | tudo feito nos `Privado\*.ps1`; o bundle é regenerado pela ferramenta do projeto (`New-Pacote`/`New-BundleModulo`); controles independentes de hash (impressão da 7.11.1, regiões) | V1–V5 |
| HTML | cabeçalho com resultado, código, modo, duração e contas da sessão e de execução; "Pendências e próximos passos" antes do detalhe; efeitos separados (com "não executados"); busca; fonte do sistema; foco visível no campo; cabeçalho de tabela repetido na impressão A4 | H1–H6 |
| Painel | consulta AD completa mais antiga que 30 min (`PainelCacheAntigoSeg`) aparece **DESATUALIZADA** (atenção); o resto foi auditado contra a lista do pedido e já atendia (seção 12) | P1–P6 |

## 4. Mapa de funções

Todas as alterações estão declaradas, com motivo, em `Tests/Alteracoes-Declaradas.ps1`
('7.12.0'); a suíte 7120 (V1–V5) confere contra a impressão da 7.11.1
(`Tests/impressao-funcoes-v7.11.1.json`, SHA-256 do texto de cada função, da assinatura e de
cada atribuição de primeiro nível). **Nenhuma assinatura existente mudou.**

| Parte | Função | Mudança |
|---|---|---|
| 10g | `Get-EstadoLeituraCaminho` | **nova** — presença de um caminho em três estados (N1) |
| 10g | `Get-LeituraAusenciaPerfil` | **nova** — leitor único da ausência, por fonte, com a `.bak` (N1/N2/R1) |
| 10g | `Test-PosCondicaoExclusaoPerfil` | adaptador do leitor; `{Ok}` + `Fontes`/`Motivos` (N1/N2) |
| 10g | `Invoke-RemocaoPerfilMecanismo` | fallback só com a pasta PRESENTE (N1) |
| 10g | `Remove-OrphanProfileRegistry` | **movida de 10e**; chave e pasta em três estados (N1) |
| 10e | `Remove-UserProfileControlled` | motivos da ausência não confirmada; **[CAMINHO_INDET]** antes do mecanismo; motivos da pós-condição (N1/N2) |
| 10b | `Get-PosCondicaoPerfil` | adaptador do leitor; campos de sempre + `ChaveBakAusente`/`Fontes`/`Motivos` (N1/N2) |
| 03 | `Add-EfeitosAlvosModulo` | **nova** — `EfeitosNaoConfirmados`/`JaAusentes` aditivos no módulo (N3) |
| 10c | `Invoke-PoliticasPerfis` | chama `Add-EfeitosAlvosModulo` (N3) |
| 23 | `Invoke-SelecaoSemBackup` | chama `Add-EfeitosAlvosModulo`; linha SELECAO-RESULTADO por `Get-TextoPosCondicaoPerfil` (N3) |
| 20 | `Get-MotivosResultado`, `Get-ProximoPassoModulo` | pendência e próximo passo do efeito não confirmado (N3) |
| 20 | `Register-Publicacao` | hash indisponível NULO explícito (R6) |
| 20b | `Get-TextoEfeitoModulo` | **nova** (pura) — texto único do efeito do módulo (N3) |
| 20b | `Get-LinhasRelatorioFinal` | efeito pelo texto único; publicação sem hash "NÃO verificada" (N3/R6) |
| 20b | `ConvertTo-RelatorioHtml` | `data-atencao`, busca, `tbody data-tabela`, cabeçalho, pendências, efeitos, CSS (N4/HTML) |
| 20b | `ConvertTo-SecaoHtmlSelecao` | `data-atencao`, `tbody data-tabela="selecao"`, pós-condição em texto (N4) |
| 20b | `Write-HtmlReport` | publicado conferido pelo SHA-256 (R6) |
| 13 | `Get-ConferenciaPublicacao` | **nova** — conferência do publicado × gravado (R6) |
| 13 | `Write-JsonReport` | publicado conferido pelo SHA-256 (R6) |
| 10h | `Get-TextoPosCondicaoPerfil` | **nova** (pura) — pós-condição em texto com "desconhecido" e `.bak` |
| 10h | `Get-TextoResultadoAlvo`, `Get-TextoEfeitoParcial`, `ConvertTo-TextoEtapasExclusao`, `Get-MotivosEtapasExclusao` | **movidas de 20b sem mudança** (20b estava a 551 de 600 linhas) |
| 10d | `Test-IntegridadeBackup`, `Backup-UserProfile` | `Hashes` já calculados; `Itens[].Sha256` + `HashPorArquivo` no modo estrito (R5) |
| 14b | `Get-ModeloContextoIdentidade` | consulta AD completa antiga => DESATUALIZADA (painel) |

Constantes: `$Script:Versao` (7.12.0), `$Script:ScriptRelatorioHtml` (N4) e
`$Script:FuncoesPurasTela` (+ os dois textos puros novos, conferidos pela PUREZA). Estrutura:
os mesmos 39 arquivos, na mesma ordem de carga; as cinco funções movidas estão declaradas em
`$Script:EstruturaPorVersao['7.12.0']`; nenhuma parte dividida passa de 600 linhas (10e: 580;
20b: 566; 10g: 301; 10h: 276; 10d: 588; 14b: 590). Ferramentas: `Tools/Test-ManifestoBackup.ps1`
(nova, somente leitura) e `Tools/Measure-Desempenho.ps1` (etapas separadas, memória declarada).

## 5. Testes antigos alterados

Só onde o teste fixava a lista exata da própria rodada — nenhuma exigência sobre a versão de
origem foi afrouxada e nenhum caso foi removido:

- `Invoke-TestesRevisao7110.ps1` **V3**: as funções novas desde a 7.10.1 continuam tendo de
  ser EXATAMENTE as declaradas para a 7.11.0, mas as declaradas como novas por versões
  POSTERIORES também são aceitas (o mesmo padrão de V2 e das suítes 780–7101). Sem isso, os
  seis auxiliares da 7.12.0 (declarados) reprovariam a 7.11.0. O nome do caso ganhou o
  sufixo "(7.12.0: e as novas DECLARADAS por versões posteriores)".
- `Invoke-TestesRevisao780.ps1` **A13.6**: a lista das funções puras do relatório ganhou
  `Get-TextoEfeitoModulo` e `Get-TextoPosCondicaoPerfil` — o relatório passou a chamá-las e
  elas também passam a ser conferidas pelo parser (o caso fica MAIS rígido), como na 7.10 e
  na 7.11.

`Invoke-TestesRevisao790.ps1` A15.5 aceita os dois textos novos porque eles entraram em
`$Script:FuncoesPurasTela` (constante declarada; conferidos pela PUREZA do Test-Pacote).

## 6. Matriz de aceite A01–A28

| Caso | Onde | Situação |
|---|---|---|
| A01 AST/contrato preservados | 7120 V1–V6, A2 (Compare-Contrato) | aprovado |
| A02 N1 pasta sob Continue | 7120 N1.1, N1.4, N1.5 | aprovado (reproduzido na 7.11.1) |
| A03 N1 registro; Stop sem depender da preferência | 7120 N1.2, N1.3, N1.13 | aprovado (reproduzido) |
| A04 N1 CIM e diagnósticos no orquestrador | 7120 N1.6, N1.14 | aprovado (N1.14 reproduzido) |
| A05 controles de ausência e resíduo | 7120 N1.7, N1.8; 7111 D2.1–D2.4 (conta presente) | aprovado |
| A06 N2 `.bak` presente | 7120 N2.1, N2.2, N2.5 | aprovado (reproduzido) |
| A07 N2 `.bak` ilegível; prefixo parecido | 7120 N2.3, N2.4 | aprovado (reproduzido) |
| A08 N3 incerteza em módulo/console/HTML/JSON | 7120 N3.1, N3.4, N3.5, N3.6 | aprovado (reproduzido) |
| A09 N3 controles | 7120 N3.3; 7110 Q4 | aprovado |
| A10 N3 semânticas legadas e código 4 | 7120 N3.2 | aprovado |
| A11 N4 atenção + simulação | 7120 N4.1 | aprovado (reproduzido) |
| A12 N4 produto cartesiano e contador | 7120 N4.2, N4.3; 7111 D4 (rótulos) | aprovado (reproduzido) |
| A13 HTML sem JS, escape, CSP, nada remoto | 7120 N4.4; 7110 P4/P5; 780 A12.4 | aprovado |
| A14 DOM: filtros, teclado, details, impressão | 7120 N4.5, N4.6, H5 (DOM fictício) | aprovado no DOM fictício; **navegador real NÃO TESTADO** (AF5/AF6) |
| A15 seletor 269/270/363/364/365, presença | 790 S1; 7100 F2; 7110 Q3 | aprovado |
| A16 seletor: visíveis/omitidos/bloqueados | 790 S2/S4; 7120 P6 | aprovado |
| A17 inventário parcial, duplicidade, `.bak` | 7110 Q1; 7100 F1; 7120 N2.6 | aprovado |
| A18 releitura final (D1/Q2) | 7111 D1; 7110 Q2 | aprovado |
| A19 AD: presença veta ausência; Q3 | 7100 F2; 7110 Q3; 750 A3/A4 | aprovado |
| A20 políticas legadas | 750 A1/A2; 780 A10; 7111 D2.3/D2.4 | aprovado |
| A21 painel: tamanhos, Unicode/ASCII, temas | 7120 P1; Painel; TelaAleatoria; 750 A7; 780 A11; QA Q4.17 | aprovado (transcrições nas evidências) |
| A22 identidade e última consulta AD | 7120 P2, P4; 7100 F6; 7110 Q6; Rc6; AnaliseRc3 R3 | aprovado |
| A23 snapshot, OperationId, JSON esquema 5 | 790 R3; 780 A12; 7110 P6; 7120 H4 | aprovado |
| A24 backup e manifesto verificável | 780 Q1; 750 A6; 7120 R1–R3 | aprovado (R1, R3 reproduzidos) |
| A25 publicação e retenção | 7120 R4–R6; 7111 D5 | aprovado (R4, R5 reproduzidos) |
| A26 tooling | 7110 Q7; 7120 T1, T2; 7100 F5 | aprovado |
| A27 todas as suítes nos dois motores | seção 7 | ver seção 7 |
| A28 pacote reextraído, benchmark com brutos | seções 10 e 11 | ver seções 10 e 11 |
