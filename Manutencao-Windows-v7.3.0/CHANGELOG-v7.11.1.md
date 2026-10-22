# CHANGELOG — Manutenção Windows Unificada v7.11.1

Base: **7.11.0** — `Manutencao-Windows-v7.11.0.zip`, SHA-256
`5C1722801A90F3D315AB5A24C4116CE14B005A6026EF9BDBE1F8719B4F1656F6`; código da fonte
`C8B69A0C17B14DF98C5814ED5C5190E4305B3F6DBF1687EA6B107C379425816B` (a fonte modular da
pasta `Manutencao-Windows-v7.11.0` corresponde, arquivo a arquivo, às 39 regiões do
bundle do ZIP — conferido antes da cópia). A pasta e o ZIP da 7.11.0 não foram alterados.

Pedido (2026-10-10): "Revalide a procura de erros e os corrija". Esta versão é o
resultado de uma nova varredura do código da 7.11.0 — leitura das partes alteradas na
7.11.0 e dos fluxos destrutivos, mais uma análise estática própria pelo parser do
PowerShell (comandos inexistentes, parâmetros nomeados que a função chamada não tem,
variáveis lidas sem atribuição) — e **só corrige defeitos**.

## 1. Resumo

- Cinco defeitos corrigidos (D1–D5), cada um reproduzido ANTES da correção por uma
  regressão própria (`Tests/Invoke-TestesRevisao7111.ps1`) nos dois motores.
- Nenhuma função nova ou removida: as **429** definições da 7.11.0 continuam (inclusive a
  aninhada `New-DefNavegador` e `Confirm-PoliticaInativosAD`); sete funções alteradas,
  todas declaradas em `Tests/Alteracoes-Declaradas.ps1` ('7.11.1'); nenhuma assinatura
  alterada; só a constante `$Script:Versao` mudou.
- Contrato público igual: nove exportações, 14 parâmetros, 21 tarefas, 11 códigos de
  saída, 67 chaves, opções 0–14, esquema 5 do snapshot/JSON (sem campo novo).
- Nenhuma regra de idade, elegibilidade, proteção ou consentimento mudou.
- A análise estática não achou comando inexistente, parâmetro nomeado inválido nem
  variável lida sem atribuição no produto (o único aviso, `Set-ItemProperty -Type`, é
  parâmetro dinâmico do provedor do Registro).

## 2. Defeitos corrigidos

### D1 — último uso ausente nas duas leituras era tratado como "perfil alterado" (P2)

**Causa.** `Get-DivergenciasPerfilAtual` (Q2 da 7.11.0) acusava
"LastUseTime: ausente ou inválido na releitura" sempre que a releitura não tinha
`LastUseTime` — mesmo quando a fotografia que sustentou a decisão também não tinha. A
decisão única aceita, como fonte confiável, o `LastLogon` da conta local
(`Get-UltimoUsoPerfil`) e a AD >9 meses nem depende do uso local; um perfil sem
`LastUseTime` no provedor podia, portanto, ser autorizado e depois abortar em TODA
execução.

**Efeito observado (reproduzido com dublês).** Seleção sem backup: perfil local de 400
dias, autorizado pelo `LastLogon`, abortado com [PERFIL_ALTERADO]. Regra Local >365 dias
(remove a conta e o perfil): a última leitura do executor acontece DEPOIS da remoção da
conta — a **conta foi removida e o perfil ficou** (etapa Efeito "Falhou", motivo
[PERFIL_ALTERADO]). Na AD >9 meses o perfil de domínio sem `LastUseTime` nunca seria
removido.

**Correção.** Ausente nas DUAS fotografias não é mudança. Continuam divergindo: presente
→ ausente, ausente → presente, valor ilegível na releitura (também se ilegível nas duas),
instante diferente e último uso no futuro; `Loaded`, `Special`, SID e caminho como antes.

**Evidência.** D1.1 (puro) e D1.3/D1.4 (seleção e executor) reprovavam na 7.11.0 e
passam; D1.2 e D1.5 (mudanças reais continuam abortando, inclusive com a conta já
removida) passam nas duas versões.

### D2 — perfil que já não existia virava "Abortado — preservado" (P3)

**Causa.** Se outro processo removia o perfil entre a confirmação e a execução, a
revalidação abortava com "perfil não existe mais"; o desfecho era "Abortado na
revalidação — preservado", o alvo contava como abortado (SUCESSO PARCIAL, código 4) e a
projeção central dizia "preservação comprovada" — enquanto a pós-condição independente do
mesmo alvo mostrava tudo ausente. A conta local que já não existia, ao contrário, já era
"Já ausente" desde a 7.11.0 (Q4).

**Correção.** O aborto "perfil não existe mais" registra a etapa `PerfilAusente` no
diagnóstico da revalidação. Nesse caso o executor (`Remove-UserProfileControlled`) roda a
mesma verificação final independente (`Test-PosCondicaoExclusaoPerfil`): perfil fora do
provedor, pasta e ProfileList ausentes e, nas regras que removem a conta, a conta local
ausente. Tudo ausente => sucesso idempotente **JaAusente** (retorno `$true`, etapa Efeito
"NaoIniciada", pós-condição "Confirmada", nenhum contador de remoção ou aborto). Qualquer
resíduo (pasta, chave ou conta) => aborto, como antes. Simulação: sem mudança. Vale nas
três revalidações (inicial, depois do backup e final); não vale depois de um encerramento
forçado de processos (houve efeito).

**Evidência.** D2.1, D2.4 e D2.5 (executor e ponta a ponta pela opção 13) reprovavam e
passam; D2.2 e D2.3 (resíduo de pasta; conta ainda existente) continuam abortando.

### D3 — o texto do módulo da seleção escondia já ausentes e efeitos não confirmados (P3)

**Causa.** A 7.11.0 acrescentou "já ausentes=" e "efeito não confirmado=" ao resultado do
módulo das políticas (`Invoke-PoliticasPerfis`), mas não ao da seleção sem backup
(`Invoke-SelecaoSemBackup`), que com D2 também pode ter "Já ausente".

**Correção.** Mesmo sufixo, só quando houver, no resultado do módulo e da operação; a linha
da sessão da seleção no relatório do console (`Get-LinhasRelatorioFinal`) diz "já
ausentes N"; o resultado "Já ausente" vai ao log como INFO (antes AVISO). O texto de
sempre continua igual quando não há nenhum.

**Evidência.** D2.5 (sufixo e linha do console) reprovava e passa; D3.1 (texto de sempre
numa remoção normal) passa nas duas versões.

### D4 — a tabela de resultado do console mostrava "AUTORIZADO" para alvos executados (P3)

**Causa.** `Get-TextoEstadoItem` só conhecia as ações da 7.5 (Removido, Simulado,
Abortado, Falha). "Já ausente", "Ausente (efeito não confirmado)", "Erro (etapa X)",
"Erro (simulação, etapa X)" e "Não removido (...)" caíam no estado da avaliação — e o
alvo executado aparecia como **AUTORIZADO** na tabela de resultado (opção 5); um erro
depois de um possível efeito ficava com cor de atenção, não de falha.

**Correção.** Rótulos próprios de até 16 colunas: **JÁ AUSENTE**, **EFEITO NÃO CONF.**,
**ERRO**, **ERRO (SIMUL.)**, **NÃO REMOVIDO**; os de sempre não mudam. A linha cabe em
80 colunas.

**Evidência.** D4.1 e D4.3 reprovavam e passam; D4.2 (rótulos de sempre) passa nas duas.

### D5 — a retenção dos logs não alcançava o relatório HTML (P3)

**Causa.** `Invoke-RetencaoLogs` só removia `Manutencao_Windows_*.log|json`. O relatório
HTML da própria ferramenta (desde a 7.8, mesma pasta, mesmo prefixo) e as sobras `.tmp`
da publicação transacional nunca eram removidos.

**Correção.** Padrão `^Manutencao_Windows_.+\.(log|json|html)(\.tmp)?$`, com as mesmas
travas: só o prefixo da ferramenta, só a pasta de log (sem recursão), cadeia de caminho
sem links, nunca em Auditoria/Simulação. A guarda em `Tools/pontos-de-mutacao.json` foi
revisada (nenhum ponto de mutação novo).

**Evidência.** D5.1 reprovava e passa; D5.2 (log/JSON antigos removidos; HTML recente,
nome de terceiros, outro prefixo e outra extensão preservados; Simulação e Auditoria não
apagam nada) passa nas duas versões.

## 3. Mapa de funções

| Função | Arquivo | Defeito | Mudança |
|---|---|---|---|
| `Get-DivergenciasPerfilAtual` | 22-Inventario-Perfis | D1 | ausente nas duas leituras não diverge |
| `Invoke-RevalidacaoImediata` | 10e-Executor-Exclusao | D2 | etapa `PerfilAusente` no diagnóstico (motivo e retorno iguais) |
| `Remove-UserProfileControlled` | 10e-Executor-Exclusao | D2 | já ausente com pós-condição completa => JaAusente |
| `Invoke-SelecaoSemBackup` | 23-Selecao-SemBackup | D3 | sufixos do resultado; "Já ausente" como INFO |
| `Get-LinhasRelatorioFinal` | 20b-Relatorio-Renderizadores | D3 | já ausentes na linha da sessão da seleção |
| `Get-TextoEstadoItem` | 10c-Decisao-Unica | D4 | rótulos das ações da 7.10/7.11 |
| `Invoke-RetencaoLogs` | 03-Log-Relatorio | D5 | HTML e `.tmp` na retenção |

Constante: `$Script:Versao` = '7.11.1'. Os 39 arquivos são os mesmos, na mesma ordem;
nenhuma parte dividida passa de 600 linhas (`10e-Executor-Exclusao.ps1`: 596).

## 4. Testes antigos alterados

Só onde o teste fixava a versão 7.11.0 ou a lista exata da própria rodada — nenhuma
exigência sobre a 7.11.0 foi afrouxada:

- `Invoke-TestesRevisao7110.ps1` **V2**: as funções alteradas desde a 7.10.1 continuam
  tendo de ser EXATAMENTE as declaradas para a 7.11.0, mas as declaradas por versões
  POSTERIORES também são aceitas (o mesmo padrão das suítes 780–7101). Sem isso,
  `Invoke-SelecaoSemBackup`, `Get-TextoEstadoItem` e `Invoke-RetencaoLogs` (alteradas na
  7.11.1, declaradas para ela) reprovariam a 7.11.0.
- **A1**: versão do pacote 7.11.0 ou posterior, coerente em todas as fontes (antes o
  literal 7.11.0); `CHANGELOG-v7.11.0.md` continua exigido.
- **A4**: título do README com a versão do pacote (7.11.0 ou posterior); a seção 0.7110
  antes da 0.7101 com as sete correções continua exigida.
- **A8**: inventário de mutações revisado para a 7.11.0 ou posterior.

## 5. Resultados

**Gate na FONTE** (`Manutencao-Windows-v7.11.1`, código SHA-256
`8CFF8A61D19DAFEFA8FEA594F569A8153A721BFCE82A7B3F02BC3A45602A0CBD`), as 22 suítes da
lista única (`Tools/Test-RelatorioSuite.ps1`), uma de cada vez, em PowerShell 7.6.6 e
Windows PowerShell 5.1.26100:

| Suíte | PowerShell 7 | Windows PowerShell 5.1 |
|---|---|---|
| Invoke-TestesRevisao7111 (nova) | 29/29 | 29/29 |
| Invoke-TestesRevisao7110 | 73/73 | 73/73 |
| Invoke-TestesRevisao7101 | 31/31 | 31/31 |
| Invoke-TestesRevisao7100 | 69/69 | 69/69 |
| Invoke-TestesRevisao791 | 28/28 | 28/28 |
| Invoke-TestesRevisao790 | 99/99 | 99/99 |
| Invoke-TestesRevisao780 | 65/65 | 65/65 |
| Invoke-TestesRevisao770 | 21/21 | 21/21 |
| Invoke-TestesRevisao760 | 57/57 | 57/57 |
| Invoke-TestesRevisao750 | 79/79 | 79/79 |
| Invoke-TestesRevisaoRc8 | 29/29 | 29/29 |
| Invoke-TestesRevisaoRc7 | 18/18 | 18/18 |
| Invoke-TestesRevisaoRc6 | 82/82 | 82/82 |
| Invoke-TestesRevisaoRc5 | 27/27 | 27/27 |
| Invoke-TestesQA | 67/67 | 67/67 |
| Invoke-TestesAnaliseRc3 | 70/70 | 70/70 |
| Invoke-TestesPainel | 91/91 | 91/91 |
| Invoke-TestesTelaAleatoria | 18/18 | 18/18 |
| Invoke-TestesRegressao | 120/120 | 120/120 |
| Invoke-TestesLogica | 175/175 | 175/175 |
| Invoke-Tests | 374/374 | 374/374 |
| Test-Launcher | 16/16 | 16/16 |
| **Total** | **1638/1638** | **1638/1638** |

Na primeira passada, a `Invoke-TestesRevisao7100` reprovou **um** caso nos dois motores —
F5.3, que exige a medição "depois" do MÓDULO ENTREGUE (mesmo SHA-256 por arquivo): a
publicada ainda era a da 7.11.0. Depois da medição da 7.11.1 (seção 7) a suíte rodou de
novo: 69/69 nos dois. Nenhum outro caso reprovou. `Tools/Test-Pacote.ps1` na fonte: 444
verificações, 0 falha (parser 5.1 e 7, encoding, versão em todas as fontes, módulo,
configuração, baselines — inclusive a nova `baseline-funcoes-v7.11.0.txt` —, inventário de
mutações, pureza da tela).


## 6. Controle negativo

A suíte nova rodou, com os grupos D1–D5, contra o código da 7.11.0
(`-ScriptPath ..\Manutencao-Windows-v7.11.0\Manutencao-Windows.ps1`) ANTES de qualquer
correção, nos dois motores: **9 reprovam** (as reproduções D1.1, D1.3, D1.4, D2.1, D2.4,
D2.5, D4.1, D4.3, D5.1) e **7 passam** (os controles e regressões D1.2, D1.5, D2.2, D2.3,
D3.1, D4.2, D5.2) — PowerShell 7.6.6 e Windows PowerShell 5.1.26100, resultado idêntico.
Depois da correção: 16/16 nos dois.

## 7. Medições

`Tools/Measure-Desempenho.ps1` (inalterado), com o método INTERCALADO da 7.11.0: para cada
cenário (Misto, Bloqueados, Simulação, EfeitosFicticios) × quantidade (10, 100, 600, 1000
alvos fictícios), uma execução para a 7.11.0 e outra para a 7.11.1, alternando qual vai
primeiro; 5 repetições (3 nos fluxos), mediana. Publicadas em `Tests/Medidas`:
`medidas-v7.11.1-depois-{ps7,ps51}.json` (o módulo entregue — a suíte 7100, F5.3, confere o
SHA-256 de cada arquivo) e `medidas-v7.11.0-antes-{ps7,ps51}.json`; todas as travas dos
cenários aprovadas. As 64 execuções brutas estão em
`Manutencao-Windows-v7.11.1-evidencias/medidas-intercaladas` (fora do ZIP).

| Fluxo completo (mediana) | PowerShell 7 — 7.11.0 → 7.11.1 | Windows PowerShell 5.1 — 7.11.0 → 7.11.1 |
|---|---|---|
| Simulação, 600 alvos | 6 416 → 6 365 ms (−0,8%) | 19 806 → 19 778 ms (−0,1%) |
| Simulação, 1000 alvos | 14 828 → 15 100 ms (+1,8%) | 39 827 → 40 061 ms (+0,6%) |
| Com efeitos fictícios, 600 alvos | 7 745 → 7 695 ms (−0,6%) | 22 877 → 22 892 ms (+0,1%) |
| Com efeitos fictícios, 1000 alvos | 19 333 → 19 412 ms (+0,4%) | 52 860 → 51 102 ms (−3,3%) |

Nos fluxos de 100 alvos a diferença ficou entre −5,6% e +5,3%; nas medidas curtas
(avaliação de 10–100 alvos) houve oscilação de até ±55% no PowerShell 7 em caminhos que
NÃO executam nenhuma das funções alteradas (cenário Bloqueados) — ruído de medidas de
centenas de milissegundos.

Um ponto destoou: no 5.1, o **relatório** do fluxo com efeitos a 1000 alvos saiu 16,3 s na
7.11.0 e 27,9 s na 7.11.1 (+70%), com JSON, HTML e memória iguais. O bloco medido
(snapshot, JSON e HTML) não executa nenhuma função alterada nesta versão. Repetida a
combinação em ordem ABBA (novo, base, base, novo): relatório 25,6 / 25,2 / 24,7 / 24,4 s —
média 25,0 s na 7.11.1 e 24,9 s na 7.11.0 (+0,3%) —, fluxo 67,6 / 69,7 / 67,8 / 67,5 s. A
máquina inteira ficou mais lenta naquele período (o mesmo código da 7.11.0 foi de 16,3 s
para 24,7–25,2 s); a diferença não é do código. A medição publicada é a original (sem
substituição); a confirmação está em `medidas-intercaladas/confirmacao-5.1-EfeitosFicticios-1000`.

Não há ganho nem perda de desempenho a declarar: as correções acrescentam uma comparação
por alvo (D1) e um ramo só no aborto (D2).

## 8. Pacote

- `Manutencao-Windows-v7.11.1.zip`, gerado por `Tools/New-Pacote.ps1` (pasta de topo
  `Manutencao-Windows-v7.11.1`): o módulo vai **empacotado** num único `.psm1` com **39
  regiões** (`#region <arquivo> sha256=`, cada uma um arquivo da fonte inalterado), SHA-256
  `D343583A18BA44BBA3914FE0CA740B33FA2991828F6B27B0857756B215085AB7`.
- Código do pacote (entrada + manifesto + módulo empacotado, `Get-HashCodigo`):
  `3EC18848DA4D9676A5982147DD0C8D83ED4EDE241AF222CBA9E6918B9DCD75F7`. Código da fonte
  modular: `8CFF8A61D19DAFEFA8FEA594F569A8153A721BFCE82A7B3F02BC3A45602A0CBD`.
- **233 arquivos** no `SHA256SUMS.txt` (mais ele mesmo): os 221 da 7.11.0 e 12 novos — a
  suíte 7111, este CHANGELOG, a impressão e a baseline das funções da 7.11.0, os dois
  resultados da suíte 7111, os dois controles negativos e as quatro medições.
- O New-Pacote só gera o ZIP se passarem: `Test-Pacote` na fonte e no pacote montado, o
  gate inteiro (22 suítes) NO PACOTE nos dois motores, os relatórios NUnit/JUnit,
  `-VerificarManifesto`, `-VerificarResultados` e, depois de zipar, a reextração com cada
  hash conferido e o gate de manifesto e resultados na cópia extraída. O SHA-256 do próprio
  ZIP fica fora dele, em `Manutencao-Windows-v7.11.1.zip.sha256.txt`.
- Sem assinatura Authenticode (nenhum certificado foi usado).

## 9. Decisões para revisão

1. **D2 vale também depois do backup** (Local >180 dias): se o perfil sumir entre o
   backup e a remoção, o alvo é "Já ausente" e o backup verificado continua registrado.
   Depois de um encerramento forçado de processos não vale (houve efeito) e o alvo
   continua abortado.
2. **Revalidação "Aprovada" no "Já ausente"**: como na conta já ausente da 7.11.0, a etapa
   de revalidação do alvo fica "Aprovada" e o motivo vai na pós-condição; o log continua
   com a linha "ABORTADO: perfil não existe mais" seguida da confirmação da ausência.
3. **`LastUseTime` ilegível nas duas leituras continua divergindo** (conservador): só a
   ausência nas duas é tratada como "nada mudou".

## 10. NÃO TESTADO

Windows real, AD e RODC reais, provedor de perfis real sem `LastUseTime`, perfil removido
por outro processo num Windows real, remoção real de conta e perfil, retenção numa pasta
de log real, console real em 80×25 — roteiro na seção **AE** de `Tests/TESTES-MANUAIS.md`
(e as seções AB, AC e AD, que continuam pendentes). Sem assinatura Authenticode.
