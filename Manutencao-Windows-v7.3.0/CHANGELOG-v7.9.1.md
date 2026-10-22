# CHANGELOG — v7.9.0 → v7.9.1 (divisão do módulo por responsabilidade e lacunas da revalidação da 7.9.0)

> **Etapa interna, sem pacote próprio.** A 7.9.1 não foi empacotada: ela foi incorporada
> à **7.10.0** (`CHANGELOG-v7.10.0.md`), que parte deste estado e corrige os achados do QA
> da 7.9.0. Este arquivo continua como registro da etapa; onde ele fala em "pacote 7.9.1",
> leia-se o pacote 7.10.0. A seção 9 foi corrigida na 7.10.0 (errata abaixo dela).

> **NÃO homologada em Windows real nem em Active Directory real.** Tudo abaixo foi
> verificado com parser, dublês e espiões (AD, perfis, contas, processos, Registro,
> relógio e rede FICTÍCIOS). Nenhum DC foi consultado, nenhum perfil ou conta real
> foi removido, nada foi enviado para fora. O roteiro do que falta está em
> `Tests/TESTES-MANUAIS.md`, seções **Z** (7.9.0, continua valendo) e **AA** (7.9.1),
> todas NÃO TESTADAS.

Base: `Manutencao-Windows-v7.9.0.zip` (SHA-256
`D30D9CB02EDF3EC439BEE95D3F2A33B5143882AF5E1915D96BC9FC42FF97B94E`; código do pacote
`06BEA06BC77B73CD32CB30FBCB81D5BC55E4DC286127DB102DDB1D65D232FD3F`). A fonte modular
da 7.9.0 (pasta `Manutencao-Windows-v7.9.0`) foi conferida antes de qualquer mudança:
todos os arquivos de código e documentação são idênticos aos do ZIP (só os
resultados de teste diferem, porque o ZIP leva os do gate rodado sobre o módulo
empacotado). A 7.9.1 nasceu de uma cópia dessa pasta; a pasta e o ZIP da 7.9.0 não
foram alterados.

Origem do pedido: a revalidação da 7.9.0 (pedido XML `implementar_seletor_e_melhorias_QA`
relido item a item) achou três itens de refatoração não feitos — um deles a divisão
de configuração, backup, executor e renderizadores — e lacunas de teste e de
documentação. O usuário pediu a 7.9.1 com essas lacunas **e** a divisão dos arquivos.

## 0. Pedido × entrega × evidência

| Pedido (revalidação da 7.9.0) | Entrega | Evidência (Tests\Invoke-TestesRevisao791.ps1 salvo indicação) |
|---|---|---|
| Decompor configuração, backup, executor e renderizadores por responsabilidade (refactoring_and_performance) | seções 2, 10, 14 e 20 divididas em 15 partes (seção 1); só MOVE definições | D1–D5; V1–V3; equivalência de carga nos dois motores (seção 1.3) |
| A10: aborto também com serviço novo, caminho/SID mudado no executor; falha e parcial registrados | casos novos (o código da 7.9.0 já fazia; faltava a prova) | E1–E6 |
| "Testar configuração antiga" com o arquivo REAL | `config.json` da 7.8.0 (bytes exatos, SHA-256 conferido) pelo `Import-AppConfig` | C1–C3 |
| Seletor em tema claro/escuro (A14) | contraste das cores realmente usadas pelo seletor, plano e detalhes em todas as paletas conhecidas | T1, T2 |
| HTML grande da seleção (A14: "não trunca documento grande") | relatório com 1000 alvos na seleção | H1 |
| Ajuda (`Get-Help`) coerente com o fluxo novo | `.DESCRIPTION` e `-Tarefas` da entrada atualizados | G1 |
| Texto "adaptador LDAP indisponível" no privilégio interrompido (adiado pela 7.9.0 "para a próxima rodada") | o motivo descreve a interrupção; código e decisão inalterados | G2; `Tests\Alteracoes-Declaradas.ps1` ('7.9.1') |
| CHANGELOG declarar o que NÃO foi feito | seções 5 (não feito), 6 (errata da 7.9.0) e 7 (`Get-ContratoPublico`) | A15.5 |
| README e estrutura | título v7.9.1, seção 0.791 (mapa da divisão), seção 1 | A15.6 |
| Gate nos dois motores sobre o bundle final | `Tools\New-Pacote.ps1` | seção 8 |

## 1. Divisão por responsabilidade (seções 2, 10, 14 e 20)

### 1.1 Mapa

| Parte | Responsabilidade | Funções | Linhas |
|---|---|---|---|
| `02-Configuracao.ps1` | esquema único (`$Script:Schema`), padrões e validadores de formato | 3 | 181 |
| `02b-Configuracao-Carga.ps1` | carga FAIL-CLOSED do `config.json` (`Import-AppConfig`) | 1 | 274 |
| `02c-Configuracao-Coerencia.ps1` | coerência com o ambiente e degradação segura | 2 | 183 |
| `10-Selecao-Usuarios.ps1` (era `10-Selecao-Backup-Exclusao`) | tabela e seleção MANUAL de usuários, confirmação | 7 | 188 |
| `10d-Backup-Perfil.ps1` | backup verificado: medição, manifesto, integridade, destino | 11 | 577 |
| `10e-Executor-Exclusao.ps1` | executor: revalidação imediata, remoção controlada, órfãos, conta sem perfil | 6 | 572 |
| `10f-Atalhos-Perfis.ps1` | atalhos LEGADOS da gestão de perfis (pelo fluxo único) | 3 | 54 |
| `14-Tela-Primitivas.ps1` (era `14-Interfaces`) | constantes e PRIMITIVAS puras da tela (segmentos, largura, quebra, paginação) | 14 | 328 |
| `14b-Tela-Modelos.ps1` | MODELOS puros (estado → itens com nível e texto curto) | 8 | 523 |
| `14c-Tela-Renderizadores.ps1` | RENDERIZADORES puros (modelos + largura/altura → linhas de segmentos) | 11 | 592 |
| `14d-Tela-Console.ps1` | console: dimensões, fallback ASCII, escrita, leitura do estado, telas `Show-*` | 13 | 176 |
| `14e-Menus.ps1` | menus interativos e explicações das opções | 5 | 181 |
| `14f-Tela-Configuracoes.ps1` | tela de configurações (opção 8) | 1 | 191 |
| `20-Snapshot-Relatorio.ps1` | registro de operações e SNAPSHOT (fechamento, objeto do JSON) | 21 | 493 |
| `20b-Relatorio-Renderizadores.ps1` | renderizadores do relatório (console e HTML local) e publicação do HTML | 10 | 436 |

São as 116 funções e as 14 constantes das quatro seções da 7.9.0, cada uma num só
arquivo. Maior parte: 592 linhas (antes: `14-Interfaces` com 1 937 e
`10-Selecao-Backup-Exclusao` com 1 357). O critério de corte é a camada (pura ×
efeito) e o assunto: nas partes 14, 14b e 14c só há funções da lista
`$Script:FuncoesPurasTela` (D3); console, menus e configurações concentram os efeitos.

### 1.2 Método

A divisão foi feita por uma ferramenta que recorta cada declaração de primeiro nível
pela extensão que o PARSER informa, junto com o comentário que a antecede, e grava
as partes com BOM + CRLF. Ela confere que cada linha não branca das quatro origens
aparece exatamente uma vez nas partes. Os arquivos-origem que mudaram de nome
(`10-Selecao-Backup-Exclusao`, `14-Interfaces`) deixam de existir. O `.psm1`
(`$Script:ArquivosModulo`) e o `FileList` do manifesto listam as 36 partes na ordem
de carga: cada parte vem logo depois da principal da sua seção, o 20 continua logo
depois do 19 e 21–23 continuam por último (as regras das suítes 7.8.0 e 7.9.0
continuam valendo sem mudança).

### 1.3 Equivalência

- **Texto:** as 404 funções da 7.9.0 existem com o MESMO texto (SHA-256 do texto com
  LF), salvo `Get-PrivilegioContaAD` (seção 3, declarada); as 93 constantes de
  primeiro nível do módulo também, salvo `$Script:Versao`. Nova impressão:
  `Tests\impressao-funcoes-v7.9.0.json` (funções e atribuições) e
  `Tests\baseline-funcoes-v7.9.0.txt`.
- **Carga (nos dois motores):** o módulo da 7.9.0 e o da 7.9.1 foram importados em
  processos separados e todas as variáveis de script comparadas por valor (sem
  depender da ordem das chaves das hashtables): só diferem `ArquivosModulo` (a lista
  de arquivos), `MyInvocation` (o caminho do `.psm1`) e `Versao`. As 9 funções
  exportadas e as 403 funções carregadas são as mesmas. Feito com ferramenta de
  conferência fora do pacote (pasta de trabalho), não por uma suíte: a suíte não
  tem a 7.9.0 à mão; o que ela prova por conta própria está em D1–D5 e V1–V3.
- **Pacote:** continua um único `.psm1` EMPACOTADO, agora com 36 regiões (uma por
  parte), conferido contra a fonte pelo `Tools\New-BundleModulo.ps1`.

## 2. Lacunas de teste achadas na revalidação

O código da 7.9.0 já tratava estes casos (conferido por leitura); faltava a prova.

- **A10 no executor (E1–E6):** serviço/tarefa novo do SID → `[DEPENDENCIA]`, abortado;
  caminho do perfil mudou no provedor → abortado, nenhuma das pastas tocada; perfil
  sumiu / SID passou a ser de outro tipo → abortado; remoção oficial recusada →
  fallback controlado tentado, pós-condição não confirmada → "Falha", o outro alvo
  removido, status PARCIAL; processo novo na revalidação → "Abortado na
  revalidação", nenhum processo encerrado, status PARCIAL; recusa nos dois → FALHOU.
  Em todos, um `SELECAO-RESULTADO` por alvo com o mesmo OperationId.
- **Configuração antiga (C1–C3):** o `config.json` REAL da 7.8.0 (bytes exatos,
  SHA-256 `1C86222A…F2CD`, embutido na suíte) carrega sem erro; as chaves novas
  assumem `false`/`0`; a seleção nasce `[TRAVA]` mesmo com TODAS as permissões
  antigas ligadas (e a Local >365 dias autorizada); `PermitirSelecaoSemBackup=true`
  sem a versão da regra → `[CONSENTIMENTO]` e aviso; com `VersaoRegraSelecaoSemBackup=1`
  → autorizada (migração explícita).
- **Tema (T1, T2):** as cores que o seletor, o plano e os detalhes usam (Cyan,
  Yellow, DarkGray, Green) viram cor com contraste ≥ 4,5:1 em TODAS as paletas
  claras e escuras conhecidas, ou a cor padrão do tema; nenhum segmento tem cor de
  fundo; o estado está sempre em texto (`[x]`, `[ ]`, `[bloq]`). Sem cores
  (`SemCores` e `NO_COLOR`): mapa todo na cor padrão.
- **HTML grande (H1):** relatório com 1000 alvos na seleção — os 1000 no HTML (do
  primeiro ao último), nomes e motivos escapados, impressão com os detalhes abertos
  (CSS e `beforeprint`), nenhum script externo; o JSON do mesmo snapshot traz os 1000.

## 3. Ajuda e motivo do privilégio interrompido

- **`Get-Help`:** a `.DESCRIPTION` da entrada descreve a seleção sem backup (364/270
  dias, só o perfil, `EXCLUIR <quantidade>`, revalidação sem cache, consentimento
  próprio) e `-Tarefas` diz que AD >9 meses e Local >365 dias existem só por
  CLI/RMM e que a seleção não tem tarefa. Caso G1 (lido pelo parser).
- **Motivo:** quando o prazo ou o ESC interrompe a consulta de privilégio, o motivo
  passa a ser "consulta interrompida antes de concluir (…): privilégio INDETERMINADO,
  nada é liberado" — antes herdava "adaptador LDAP indisponível". Código
  (`AD_PRAZO_ESGOTADO`/`AD_CANCELADO`) e decisão continuam os mesmos. Única função
  alterada da 7.9.1 (`Get-PrivilegioContaAD`, declarada). Caso G2.

## 4. Testes antigos alterados

- `Tests\Invoke-TestesRevisao790.ps1` A15.1: conferia "7.9.0" literal; passa a
  conferir a coerência de todas as fontes com a versão DO PACOTE (≥ 7.9.0), o mesmo
  que a 7.9.0 fez na 780 A13.1. Não afrouxa: qualquer fonte divergente reprova, e a
  791 A15.1 exige 7.9.1 literal. Comentário `# 7.9.1 —` no caso.
- `Tests\Invoke-TestesRevisao760.ps1` H2, H5 e S4 (achado desta rodada): falhavam **conforme o
  ambiente** — inclusive com a 7.9.0 intocada, nesta máquina, hoje. O git do grupo H troca a página
  de código do console no meio da suíte; os processos filhos (hook de commit, `Test-Pacote`) passavam
  a escrever numa página e a suíte a ler em outra, e só as três expressões com ACENTO deixavam de
  casar ("contrato público", "código 2", "código … VÁLIDO"). A suíte agora fixa a codificação do
  console em UTF-8 durante essas chamadas (`Invoke-FilhoUtf8T`) e a restaura depois; as condições são
  as mesmas. Provado nos dois motores (H e S: 14 de 14) e, antes da correção, reproduzido na 7.9.0.
- `Tests\Alteracoes-Declaradas.ps1`: lista '7.9.1' (`Get-PrivilegioContaAD`).
- Nenhum caso foi removido; nenhum assert foi afrouxado.

## 5. O que NÃO foi feito (continua pendente do pedido da 7.9.0)

- **DTO mínimo da telemetria:** não foi feito. A telemetria continua opt-in, com prazo
  curto e segredo fora do log; a seção da seleção sai mascarada (7.9.0, S5.7).
- **Menos duplicação entre último plano e histórico no JSON:** não foi feita. A
  duplicação foi medida na 7.9.0 e mantida, porque o campo legado tem consumidores e
  reduzir exige migração versionada.
- **Arquivos grandes fora do escopo pedido:** `08-Limpeza.ps1` (1 029 linhas),
  `10c-Decisao-Unica.ps1` (899), `23-Selecao-SemBackup.ps1` (853) e
  `03-Log-Relatorio.ps1` (837) não foram divididos (a divisão pedida foi a de 2, 10,
  14 e 20).
- **Constantes sem uso:** `$Script:DiasPoliticaInativos` e `$Script:CodigosAutorizacao`
  não são lidas por nenhuma função; foram só movidas (para `10e`), sem remoção, para
  esta versão não mudar nada além da organização.

## 6. Errata da 7.9.0

O `CHANGELOG-v7.9.0.md` (dentro do ZIP da 7.9.0) não declarou:
- que a decomposição de configuração, backup, executor e renderizadores pedida pelo
  XML não foi feita (só a resposta da entrega mencionou os arquivos grandes);
- que `Get-ContratoPublico`, citado pelo QA, não existe (seção 7);
- que A10 (serviço, caminho/SID, falha), a configuração antiga real, o seletor em
  tema claro/escuro e o HTML grande da seleção não tinham caso de teste.

- que três casos da suíte 7.6.0 (H2, H5, S4) dependiam da página de código do console: o gate da
  7.9.0 passou no ambiente daquela execução, mas o mesmo pacote reprova esses três casos num console
  em que o git troca a página no meio da suíte (seção 4).

O arquivo da 7.9.0 é histórico e não foi reescrito; a correção está aqui.

## 7. `Get-ContratoPublico`

A análise de QA da 7.8.0 pedia verificar o README "contra `Get-ContratoPublico`".
Essa função não existe no projeto (nem na 7.8.0, nem na 7.9.0, nem nas sondas do
QA). Desde a 7.9.0 o contrato público é DERIVADO pelo parser: nomes, `ValidateSet` e
`ValidateRange` do `param` da entrada, `Get-TarefasValidas` e as exportações do
manifesto (casos R4.1–R4.5 da suíte 7.9.0). A 7.9.1 não cria a função: ela entraria
na API exportada, que está inalterada desde a 7.7.0.

## 8. Resultados

Ambiente: Windows 11 Pro for Workstations (10.0.26300), Windows PowerShell
5.1.26100.9549 e PowerShell 7.6.6; Pester 3.4.0 (o que acompanha o Windows).
Todas as suítes rodaram SEM `NO_COLOR`.

**Fonte modular (Tests\Resultados):** 18 suítes × 2 edições, **1 436 casos por
edição, 0 falhas** (2 872 no relatório consolidado NUnit/JUnit). Por suíte (casos):
Revisao791 28 · Revisao790 99 · Revisao780 65 · Revisao770 21 · Revisao760 57 ·
Revisao750 79 · RevisaoRc8 29 · RevisaoRc7 18 · RevisaoRc6 82 · RevisaoRc5 27 ·
QA 67 · AnaliseRc3 70 · Painel 91 · TelaAleatoria 18 · Regressao 120 · Logica 175 ·
Windows 374 · Launcher 16. Contrato de casos atualizado (`Tests\contrato-suites.json`:
18 suítes, 1 436 casos; +28 novos, nenhum removido). `Tools\Test-Pacote.ps1
-VerificarResultados`: 548 verificações (7.6.6) e 468 (5.1), **0 falhas**.

**Controle negativo:** `Tests\Invoke-TestesRevisao791.ps1 -ScriptPath <7.9.0>` →
12 de 28 casos FALHAM nas duas edições
(`Tests\Resultados\controle-negativo-790-Invoke-TestesRevisao791-{ps51,ps7}.json`): os
que dependem do que a 7.9.1 mudou — divisão (D1, D2, D3, D5), paridade (V1, V3:
`Get-PrivilegioContaAD` e `$Script:Versao` declarados e ainda iguais na 7.9.0), ajuda
(G1), motivo do privilégio (G2) e release (A15.1, A15.3, A15.5, A15.6). Os 16 que
passam na 7.9.0 são, de propósito, COBERTURA de comportamento que já existia (E1–E6,
C1–C3, T1, T2, H1: a revalidação mostrou que o código fazia, faltava a prova) e
contratos que valem nas duas versões (D4 definição única, V2 nenhuma função nova,
A15.2 exportações, A15.4 inventário de mutações).

**Pacote (gate sobre o módulo EMPACOTADO, `Tools\New-Pacote.ps1`):** <!-- PACOTE -->

## 9. Medições

A divisão não muda o código executado (só um texto de motivo); por isso as medições
de desempenho NÃO foram refeitas nesta etapa. **Errata (7.10.0):** a versão anterior
desta seção dizia que as medições da 7.9.0 "valiam" — isso estava errado. O QA da
7.9.0 (F5) mostrou, e a 7.10.0 reproduziu, que aquele benchmark media um cenário
BLOQUEADO: em todos os resultados `Elegiveis = 0` (relógio de parede da fixtura não
fixado e leitura de grupos dublada sem objectSid). Aqueles números foram movidos para
`Tests\Medidas\v7.9.0-invalidas` e não sustentam nenhum ganho; as medições válidas,
com travas antes do cronômetro, antes (código 7.9.0) e depois (7.10.0), estão no
`CHANGELOG-v7.10.0.md`. O único custo que a divisão pode mudar é a IMPORTAÇÃO do módulo,
medida nesta máquina: processo novo a cada execução, 1 aquecimento + 7 execuções,
mediana (mín.–máx.).

| Módulo | Edição | 7.9.0 | 7.9.1 |
|---|---|---|---|
| fonte modular (25 → 36 arquivos) | 7.6.6 | 338 ms (325–359) | 368 ms (359–414) |
| fonte modular (25 → 36 arquivos) | 5.1.26100 | 372 ms (364–390) | 397 ms (392–424) |
<!-- MEDICAO-PACOTE -->

Na fonte, os 11 arquivos a mais custam cerca de 27 ms (cerca de 8%) na importação.

## 10. Limites (NÃO TESTADO)

- **Nada foi homologado em Windows/AD reais.** Seção Z de `Tests/TESTES-MANUAIS.md`
  (7.9.0) continua toda pendente; a seção AA (7.9.1) acrescenta: o pacote dividido
  comparado à 7.9.0 na mesma VM (mesmo resultado em Auditoria), a navegação do menu
  0–14 no conhost e no Windows Terminal, o motivo do privilégio com DC lento, o
  `Get-Help` no console e o pacote assinado.
- **Equivalência de carga** comparou o estado depois da importação, não a execução
  de cada fluxo; a execução continua coberta pelas 18 suítes (dublês), não por um
  Windows real.
- Os limites da 7.9.0 (seção 10 do `CHANGELOG-v7.9.0.md`) continuam valendo.

## 11. Arquivos

- Novos: `Modulo/ManutencaoWindows/Privado/02b-Configuracao-Carga.ps1`,
  `02c-Configuracao-Coerencia.ps1`, `10-Selecao-Usuarios.ps1`, `10d-Backup-Perfil.ps1`,
  `10e-Executor-Exclusao.ps1`, `10f-Atalhos-Perfis.ps1`, `14-Tela-Primitivas.ps1`,
  `14b-Tela-Modelos.ps1`, `14c-Tela-Renderizadores.ps1`, `14d-Tela-Console.ps1`,
  `14e-Menus.ps1`, `14f-Tela-Configuracoes.ps1`, `20b-Relatorio-Renderizadores.ps1`;
  `Tests/Invoke-TestesRevisao791.ps1`; `Tests/impressao-funcoes-v7.9.0.json`;
  `Tests/baseline-funcoes-v7.9.0.txt`; `CHANGELOG-v7.9.1.md`.
- Removidos (conteúdo movido): `Privado/10-Selecao-Backup-Exclusao.ps1`,
  `Privado/14-Interfaces.ps1`.
- Alterados: `Privado/02-Configuracao.ps1` e `20-Snapshot-Relatorio.ps1` (só o que
  ficou neles e o cabeçalho), `Privado/01` (versão), `Privado/10b` (motivo do
  privilégio interrompido), `.psm1`, `.psd1`, entrada (`Get-Help` e `.NOTES`), `.bat`,
  `Config/config.json` (só a versão, byte a byte), `Config/config.schema.json`
  (regenerado), `README.md`, `Tests/TESTES-MANUAIS.md` (seção AA),
  `Tests/Alteracoes-Declaradas.ps1`, `Tests/Invoke-TestesRevisao790.ps1` (A15.1), `Tests/Invoke-TestesRevisao760.ps1` (H2, H5, S4: saída de filho em UTF-8),
  `Tools/Test-RelatorioSuite.ps1` (suíte nova no gate), `Tests/contrato-suites.json`,
  `Tests/Resultados/*`.
- Inalterado: `Tools/pontos-de-mutacao.json` (nenhum ponto novo ou obsoleto; o
  `Test-Pacote` recalcula e confere).
