# CHANGELOG — v7.10.0 → v7.10.1 (correção de quatro defeitos da revisão da 7.10.0)

> **NÃO homologada em Windows real nem em Active Directory real.** Tudo abaixo foi
> verificado com parser, dublês e espiões (perfis, contas, processos, Registro, relógio
> e AD FICTÍCIOS). Nenhum DC foi consultado, nenhum perfil ou conta real foi removido,
> nenhuma elevação real, nada foi enviado para fora. Console real com IME, navegadores e
> remoção real NÃO são homologados por dublês: o roteiro está em
> `Tests/TESTES-MANUAIS.md`, seção **AC** (e a seção AB da 7.10.0, que continua pendente).

Base: `Manutencao-Windows-v7.10.0.zip` (SHA-256
`4D48C96CA8137439BB2E7DB76BDBCBCB1E1814C70F0EBA31E07748D9C6244813`; código do pacote
`210D227451642770FC220B30B932D818247A9E272A7BC9C2F530DFCB0ABCB05D`; código da fonte
modular `4C5125815DE888C85AA5683147C8F1C89FFDE0B12A76E6C700C1716574A2E697`). O ZIP e a
pasta da 7.10.0 não foram alterados; a 7.10.1 nasceu de uma cópia da pasta-fonte.

Origem: revisão do código da 7.10.0 pedida pelo usuário em 2026-10-06 ("Valide o código
em busca de erros e melhorias"), que encontrou quatro defeitos (M1–M4) e seis pontos
menores; em 2026-10-07 o usuário pediu a 7.10.1 com os defeitos 1 a 4 corrigidos,
testes de regressão escritos ANTES da correção, gate completo e pacote novo. Os pontos
menores ficaram fora do escopo e estão na seção 8.

## 0. Pedido × entrega × evidência

| Pedido | Entrega | Evidência |
|---|---|---|
| M1 — analisador da seleção não pode lançar com dígitos não ASCII | `[0-9]` no lugar de `\d` em `ConvertFrom-TextoSelecao`, `ConvertTo-InteiroNaFaixa` e no `D<n>` do seletor | 7101 M1.1–M1.7 |
| M2 — relatório reconhece "Erro (etapa X)" e "Não removido (...)" | `Get-ClasseAlvoRelatorio`, `Get-TextoResultadoAlvo`, `Get-NaturezaPlano` e a linha da etapa em `Get-LinhasRelatorioFinal` | 7101 M2.1–M2.5 |
| M3 — etapa Efeito da conta sem perfil não pode dizer "Concluido" quando o comando falha | `Remove-ContaLocalSemPerfil`: Efeito = Falhou com o motivo; pós-condição registra ausência apesar da falha | 7101 M3.1–M3.4 |
| M4 — "Replanejar" não pode remarcar o que o operador desmarcou | `Invoke-SelecaoSemBackup` passa a tela anterior; `Show-SeletorSemBackup -ModeloAnterior/-Mensagem` usa `Merge-SelecaoReconsulta` | 7101 M4.1–M4.4 |
| Regressões ANTES da correção | os 16 casos de reprodução rodaram contra o código ainda sem correção e reprovaram pelo defeito; os 4 de controle passaram | seção 5 |
| Gate completo e pacote novo | 20 suítes × 2 motores na fonte, no pacote montado e na cópia reextraída do ZIP | seções 4 e 7 |

## 1. Defeitos corrigidos

### M1 — dígitos não ASCII derrubavam o analisador da seleção

- **Causa.** `\d` do .NET aceita qualquer dígito Unicode (categoria Nd): "３" (largura
  total, U+FF13, comum com IME), "٣" (árabe-índico), "३" (devanágari). O texto passava
  na validação e a conversão `[long]` lançava ("The input string '３' was not in a
  correct format"), quebrando o contrato "nunca lança" do analisador da 7.10 (F4).
- **Onde aparecia.** Seletor sem backup (números e `D<n>`), seleção das políticas
  (`Expand-Selecao`) e Configurações, item 5 (`ConvertTo-InteiroNaFaixa`) — esta última
  não roda sob `Invoke-ComProtecao`, então podia derrubar a ferramenta inteira.
- **Correção.** `[0-9]` nos padrões de número e faixa de `ConvertFrom-TextoSelecao` e
  `ConvertTo-InteiroNaFaixa`; no seletor, `^[Dd]\s*[0-9]+$` e `-replace '[^0-9]'`. Um
  dígito não ASCII agora é "não é número nem faixa" (com `-TudoOuNada`, a entrada inteira
  é recusada), com a mensagem na tela e a seleção e a página mantidas.
- **Evidência.** 7101 M1.1 (parser), M1.2 (`ConvertTo-InteiroNaFaixa`), M1.3 (seletor:
  `３`, `D３`, `D ٣`, `1-３`), M1.4 (seleção das políticas), M1.5 (Configurações), M1.6
  (entrada ASCII inalterada) e M1.7 (nenhum `\d`/`\D` nos três analisadores).
- **Fora do escopo.** Os demais `\d` do módulo leem dados de máquina (LDAP,
  `CBS.log`, saída do `w32tm`), não a entrada do operador, e não convertem para número
  sem conferir; não foram alterados.

### M2 — o relatório não reconhecia as ações de erro da 7.10

- **Causa.** A 7.10.0 introduziu as ações "Erro (etapa X)" (exceção no executor) e
  "Não removido (executor sem resultado tipado)", e as contou como falha nos contadores,
  mas três funções puras do relatório continuaram só com as ações antigas.
- **Sintoma.** Um alvo em erro ficava fora do filtro **Exigem atenção** do HTML
  (`Get-ClasseAlvoRelatorio` → "avaliado"), aparecia como "Autorizado — não executado
  nesta etapa" (`Get-TextoResultadoAlvo`, falso: a remoção foi tentada e pode ter ficado
  pela metade) e fazia a etapa ser registrada como "Leitura" no JSON, no HTML e no
  console (`Get-NaturezaPlano`); a linha da etapa no console o contava como
  "preservado/não executado".
- **Correção.** As duas ações entram no grupo de atenção; o texto passa a ser
  "Erro (etapa X) — exceção no executor: efeito NÃO confirmado (veja as etapas e o
  log)" ou a própria ação "Não removido (...)"; "Erro (simulação, ...)" é "nada
  alterado (simulação)" e fica no grupo simulado; as duas ações tornam a etapa **Real**;
  a linha da etapa no console ganhou "N com falha/erro", à parte.
- **Evidência.** 7101 M2.1–M2.3 (funções puras), M2.4 (ponta a ponta: exceção na etapa
  Efeito de uma seleção real ⇒ etapa Real no snapshot, linha do HTML no grupo atencao,
  "1 com falha/erro" no console) e M2.5 (Removido, Simulado, Abortado, Falha e
  "Abortado (simulação)" com o mesmo grupo, texto e natureza da 7.10.0).

### M3 — conta local sem perfil: comando que falhava virava "Concluido"

- **Causa.** Em `Remove-ContaLocalSemPerfil`, a falha do `Remove-LocalUser` (ou do
  `net user /delete`) só ia para o log; em seguida a etapa Efeito era gravada como
  "Concluido" incondicionalmente. A ação final saía certa ("Falha", pela pós-condição),
  mas a etapa contradizia o resultado — o que o F3 da 7.10 corrigiu no executor de
  perfis.
- **Correção.** Comando que falha ⇒ Efeito **Falhou** com o motivo `[CONTA] o comando de
  remoção da conta falhou: ...`. A pós-condição continua independente: conta presente ⇒
  NaoConfirmada e ação Falha (como antes); conta ausente apesar da falha ⇒ Confirmada,
  com o motivo "a conta está ausente (confirmado por SID) apesar da falha do comando de
  remoção" — o retorno e a ação seguem a pós-condição, como na 7.10.0.
- **Evidência.** 7101 M3.1 (`Remove-LocalUser` falha), M3.2 (`net user` devolve erro),
  M3.3 (controle: remoção normal com Efeito Concluido) e M3.4 (falha com a conta ausente).

### M4 — "Replanejar" remarcava o que o operador tinha desmarcado

- **Causa.** Quando `Confirm-SelecaoSemBackup` devolve "Replanejar" (identidade ou
  caminho de um alvo mudou entre a seleção e a confirmação), `Invoke-SelecaoSemBackup`
  refazia a avaliação e abria o seletor do zero (`New-ModeloSelecao`): todos os
  elegíveis voltavam pré-selecionados, inclusive os que o operador desmarcara, e a tela
  não dizia por que tinha voltado (o aviso ia para o log e a tela era limpa em seguida).
  Isso contrariava a regra que o próprio código segue na tecla `U`
  (`Merge-SelecaoReconsulta`: desmarcado pelo operador nunca é remarcado em silêncio).
- **Correção.** O fluxo guarda o modelo da tela anterior e o passa ao seletor
  (`-ModeloAnterior`), que aplica `Merge-SelecaoReconsulta`: escolhas mantidas por chave
  (SID + caminho); o que deixou de ser selecionável sai com mensagem; a chave nova e
  selecionável é pré-selecionada, como na tecla `U`. A primeira tela traz
  **REPLANEJADO: ...** (`-Mensagem`). O limite de três tentativas não mudou. A
  confirmação continua sendo `EXCLUIR <n>` com o n da escolha atual.
- **Evidência.** 7101 M4.1 (desmarcado continua desmarcado, mensagem na tela), M4.2
  (`EXCLUIR 1` remove só o que ficou marcado), M4.3 (item que deixou de ser selecionável
  sai com mensagem) e M4.4 (limite de três tentativas inalterado).

## 2. O que NÃO mudou

Regras e critérios (364/270 dias, três regras com precedência), autorizações,
consentimentos, chaves de configuração (67), parâmetros (14), tarefas, códigos de
saída, exportações do módulo (9), esquema do snapshot/JSON (4), estrutura do módulo
(39 arquivos, mesma ordem) e pontos de mutação (nenhum comando com efeito novo; os 57
pontos do inventário continuam os mesmos). O inventário `Tools/pontos-de-mutacao.json`
foi **revisado** na 7.10.1 (`Versao` 7.10.1, `RevisadoEm` 2026-10-07): as guardas dos
dois pontos de `Remove-ContaLocalSemPerfil` agora dizem que a falha do comando deixa a
etapa Efeito como Falhou. Nove funções mudaram, todas declaradas em `Tests/Alteracoes-Declaradas.ps1`
(lista `'7.10.1'`, cada uma com o motivo); nenhuma função nova ou removida; a única
constante alterada é `$Script:Versao`.

## 3. Testes antigos alterados (e por quê)

Só a suíte da 7.10.0 (`Invoke-TestesRevisao7100.ps1`), em cinco casos que fixavam o
literal "7.10.0" ou a lista de declarações da própria rodada; nenhuma exigência foi
afrouxada:

| Caso | Antes | Agora | Por quê |
|---|---|---|---|
| V1 | funções da 7.9.0 alteradas = exatamente as declaradas pela 7.9.1 + 7.10.0 | a mesma lista própria, exata; as alterações declaradas por versões POSTERIORES à 7.10.0 também justificam mudança | mesmo padrão das suítes 760/770/780/790/791 (`Get-AlteracoesPosteriores`); a 7.10.1 alterou quatro funções que já existiam na 7.9.0 |
| F5.3 | lia `medidas-v7.10.0-depois-*.json` | lê `medidas-v<versão do pacote>-depois-*.json` | a exigência (módulo medido = módulo entregue, arquivo a arquivo) é a mesma; o arquivo é o da versão empacotada |
| A1 | versão literal 7.10.0 em todas as fontes | a versão do pacote (7.10.0 ou posterior), coerente em todas as fontes, e o `CHANGELOG-v7.10.0.md` continua no pacote | como a 790 A15.1 e a 791 fazem desde que houve versão posterior; a 7101 A1 exige a 7.10.1 literal |
| A3 | inventário de mutações com `Versao` = 7.10.0 | revisado na 7.10.0 ou numa versão posterior; as guardas dos pontos movidos continuam exigidas | a 791 A15.4 exige que cada versão posterior REVISE o inventário (Versao = a do pacote); os dois casos juntos só passam com a revisão da 7.10.1, que foi feita (seção 2) — mesmo padrão da 790 A15.7 |
| A6 | título do README "v7.10.0" | título com a versão do pacote (7.10.0 ou posterior); a seção 0.7100 continua exigida | idem |

## 4. Resultados por suíte e motor

Gate OFICIAL sobre a fonte modular (`Tests\Resultados` da 7.10.1), 20 suítes × 2 motores, todas com o código `77B849052C12008A6743915245CDF28E08E0034284699A972B3B7A172A84E025` (o Test-Launcher com o SHA-256 do `.bat`); motores: ps7 = Core 7.6.6, ps51 = Desktop 5.1.26100.9549; importação do módulo (o Test-Launcher pelo `cmd.exe`). Contrato de suítes regenerado (`Tools\Update-ContratoSuites.ps1`): 20 suítes, **1536 casos** (1505 da 7.10.0 + 31 da 7101; nenhum removido). `Tools\Export-RelatorioTestes.ps1`: 40 relatórios, 3072 casos, 0 falha. `Tools\Test-Pacote.ps1 -VerificarResultados` na fonte: 590 verificações, 0 falha.

**Problema encontrado e corrigido durante a rodada.** No primeiro gate oficial, o relatório da 7101 no Windows PowerShell 5.1 saiu com o SHA-256 do código ERRADO (`F01C3E8E…`, o mesmo para a 7.10.1 e para a 7.10.0), e o `Update-ContratoSuites` recusou gravar o contrato. Causa: o dublê de `Test-Path` da fixtura da seleção continuava ativo no fim da suíte; no 5.1 o `Get-FileHash` chama `Test-Path -PathType Container`, o dublê ignora `-PathType` e responde "existe", e o hash de cada arquivo saía vazio. Os 31 casos tinham passado; só o hash registrado estava errado. Correção NA SUÍTE (não no produto): `Reset-TodosMocks` antes de gravar o resultado; a 7101 e o controle negativo foram reexecutados nos dois motores (tabela abaixo e seção 5), e só então o contrato foi gravado. A armadilha já era conhecida na 7.10.0 (a 7100 restaura esse dublê antes do relatório).

| Suíte | PowerShell 7 | Windows PowerShell 5.1 |
|---|---|---|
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
| **Total** | **1536/1536** | **1536/1536** |

## 5. Controle negativo (a suíte nova contra o código da 7.10.0)

- **Core 7.6.6** (código da 7.10.0, grupos M1–M4): 16 de 20 casos REPROVAM; passam 4: M1.6 (Regressao), M2.5 (Regressao), M3.3 (Positivo), M4.4 (Regressao).
- **Desktop 5.1.26100.9549** (código da 7.10.0, grupos M1–M4): 16 de 20 casos REPROVAM; passam 4: M1.6 (Regressao), M2.5 (Regressao), M3.3 (Positivo), M4.4 (Regressao).

## 6. Medições (antes × depois)

Ferramenta `Tools\Measure-Desempenho.ps1` (a do pacote, inalterada desde a 7.10.0) nos DOIS lados, rodadas em sequência no mesmo dia (mesma fixtura, mesmas travas), AD/perfis/contas/processos SIMULADOS. Máquina: 13th Gen Intel(R) Core(TM) i7-13650HX, 20 processadores lógicos, Microsoft Windows NT 10.0.26300.0. Cada medida: 1 aquecimento + 5 repetições (fluxos: 3); valores em ms = mediana (desvio-padrão). Memória = variação do heap gerenciado depois de uma execução (aproximada).

- antes ps51: código `4C5125815DE888C85AA5683147C8F1C89FFDE0B12A76E6C700C1716574A2E697` (versão 7.10.0), PowerShell Desktop 5.1.26100.9549, 2026-10-07T22:30:59 UTC
- antes ps7: código `4C5125815DE888C85AA5683147C8F1C89FFDE0B12A76E6C700C1716574A2E697` (versão 7.10.0), PowerShell Core 7.6.6, 2026-10-07T21:31:40 UTC
- depois ps51: código `77B849052C12008A6743915245CDF28E08E0034284699A972B3B7A172A84E025` (versão 7.10.1), PowerShell Desktop 5.1.26100.9549, 2026-10-07T22:01:31 UTC
- depois ps7: código `77B849052C12008A6743915245CDF28E08E0034284699A972B3B7A172A84E025` (versão 7.10.1), PowerShell Core 7.6.6, 2026-10-07T21:22:20 UTC

**PowerShell 7 — cenário Misto** (antes 7.10.0 → depois 7.10.1)

| Alvos | Inventário | Avaliação | Modelo | Tela | Redesenho | Relatório | JSON | HTML |
|---|---|---|---|---|---|---|---|---|
| 10 | 2,6 (0,6) → 2,6 (0,5) | 65,4 (6,5) → 62,6 (4,8) | 2,1 (0,4) → 2,2 (0,4) | 18,6 (3,1) → 18,4 (2,9) | 10,8 (2,1) → 11,0 (2,6) | 93,4 (7,7) → 98,7 (8,2) | 31 KB → 31 KB | 19 KB → 19 KB |
| 100 | 18,7 (1,2) → 23,9 (1,8) | 496 (17,6) → 511 (39,7) | 14,8 (0,7) → 12,6 (0,9) | 69,3 (2,1) → 62,5 (3,1) | 12,9 (1,2) → 12,3 (1,6) | 364 (50,7) → 356 (40,5) | 246 KB → 246 KB | 87 KB → 87 KB |
| 600 | 39,2 (1,6) → 38,0 (2,0) | 1158 (39,2) → 1156 (48,8) | 110 (2,3) → 110 (2,7) | 146 (1,8) → 148 (2,7) | 11,3 (0,9) → 11,0 (0,8) | 1554 (25,2) → 1581 (27,5) | 1438 KB → 1438 KB | 465 KB → 465 KB |
| 1000 | 66,0 (1,4) → 67,5 (1,6) | 2064 (56,8) → 2098 (47,9) | 278 (5,3) → 274 (5,3) | 269 (4,3) → 267 (21,7) | 16,3 (0,4) → 16,7 (0,4) | 2624 (45,5) → 2657 (36,8) | 2391 KB → 2391 KB | 768 KB → 768 KB |

**PowerShell 7 — cenário Bloqueados**

| Alvos | Inventário | Avaliação | Modelo | Tela | Redesenho |
|---|---|---|---|---|---|
| 10 | 0,6 (0,2) → 0,6 (0,0) | 12,9 (1,0) → 13,2 (1,0) | 0,5 (0,0) → 0,6 (0,0) | 9,8 (0,3) → 9,8 (0,3) | 5,6 (1,9) → 5,5 (1,2) |
| 100 | 6,9 (2,0) → 7,3 (1,8) | 110 (1,5) → 115 (0,7) | 5,2 (1,1) → 5,2 (1,2) | 54,7 (0,9) → 55,0 (1,7) | 5,8 (1,8) → 6,2 (1,8) |
| 600 | 39,1 (0,9) → 40,1 (1,2) | 699 (14,2) → 731 (24,3) | 25,0 (0,6) → 25,5 (0,6) | 309 (4,3) → 307 (4,0) | 8,6 (0,2) → 9,1 (0,1) |
| 1000 | 69,8 (1,8) → 68,3 (1,4) | 1237 (48,4) → 1294 (26,5) | 44,1 (1,7) → 45,2 (1,1) | 530 (9,1) → 525 (16,1) | 11,0 (0,9) → 11,0 (0,9) |

**PowerShell 7 — fluxos completos** (avaliação + seletor + plano + revalidação por alvo + efeito/simulação + pós-condição)

| Alvos | Simulação: fluxo | Simulação: relatório | Efeitos fictícios: fluxo | Efeitos fictícios: relatório | JSON (efeitos) |
|---|---|---|---|---|---|
| 10 | 81,4 (0,7) → 90,9 (3,5) | 47,4 (1,7) → 49,5 (3,1) | 82,4 (2,6) → 83,8 (6,5) | 49,2 (2,5) → 51,9 (2,5) | 37 KB → 37 KB |
| 100 | 713 (18,6) → 792 (30,8) | 339 (13,0) → 340 (13,1) | 826 (39,1) → 857 (13,8) | 337 (2,3) → 348 (5,0) | 291 KB → 291 KB |
| 600 | 7957 (342) → 8102 (362) | 2065 (69,5) → 2124 (32,1) | 10171 (588) → 10514 (528) | 2202 (63,8) → 2270 (58,3) | 1703 KB → 1703 KB |
| 1000 | 18656 (719) → 19822 (716) | 3660 (25,5) → 3805 (56,8) | 24202 (1032) → 23920 (938) | 3869 (146) → 3872 (113) | 2832 KB → 2832 KB |

**Windows PowerShell 5.1 — cenário Misto** (antes 7.10.0 → depois 7.10.1)

| Alvos | Inventário | Avaliação | Modelo | Tela | Redesenho | Relatório | JSON | HTML |
|---|---|---|---|---|---|---|---|---|
| 10 | 4,8 (0,8) → 4,7 (1,7) | 114 (17,4) → 123 (18,0) | 4,6 (3,7) → 5,5 (4,2) | 47,4 (4,2) → 48,1 (5,5) | 25,8 (0,7) → 26,9 (2,7) | 206 (17,6) → 220 (7,0) | 67 KB → 67 KB | 19 KB → 19 KB |
| 100 | 38,2 (0,8) → 38,7 (0,5) | 856 (65,6) → 812 (10,1) | 22,1 (2,1) → 23,2 (2,0) | 196 (4,6) → 202 (7,6) | 37,4 (4,2) → 49,6 (8,2) | 1358 (30,7) → 1386 (37,3) | 539 KB → 539 KB | 87 KB → 87 KB |
| 600 | 236 (3,3) → 236 (4,0) | 4968 (68,5) → 4915 (63,3) | 259 (4,7) → 258 (3,6) | 989 (17,6) → 985 (7,5) | 58,2 (0,8) → 58,3 (1,0) | 7895 (75,1) → 7865 (78,3) | 3162 KB → 3162 KB | 465 KB → 465 KB |
| 1000 | 399 (4,2) → 397 (4,3) | 8358 (114) → 8227 (105) | 660 (34,8) → 691 (23,1) | 1677 (22,5) → 1667 (15,0) | 76,2 (1,5) → 76,9 (2,6) | 13318 (117) → 13208 (99,9) | 5261 KB → 5261 KB | 768 KB → 768 KB |

**Windows PowerShell 5.1 — cenário Bloqueados**

| Alvos | Inventário | Avaliação | Modelo | Tela | Redesenho |
|---|---|---|---|---|---|
| 10 | 5,0 (5,4) → 5,8 (5,7) | 56,3 (2,2) → 59,0 (0,5) | 3,0 (2,7) → 3,2 (1,6) | 61,8 (1,4) → 63,9 (3,0) | 28,5 (1,1) → 29,8 (1,0) |
| 100 | 39,9 (3,0) → 40,5 (1,8) | 500 (4,2) → 496 (11,4) | 20,7 (3,3) → 18,1 (3,3) | 371 (6,9) → 374 (4,7) | 29,9 (1,9) → 31,1 (2,9) |
| 600 | 238 (4,9) → 238 (3,5) | 3112 (58,0) → 3122 (33,4) | 98,9 (0,3) → 96,1 (0,8) | 2112 (54,9) → 2099 (39,8) | 38,2 (1,4) → 39,3 (1,7) |
| 1000 | 405 (4,0) → 401 (8,6) | 5305 (52,1) → 5378 (168) | 169 (1,8) → 165 (3,4) | 3539 (38,3) → 3507 (57,6) | 47,1 (1,9) → 46,6 (1,6) |

**Windows PowerShell 5.1 — fluxos completos** (avaliação + seletor + plano + revalidação por alvo + efeito/simulação + pós-condição)

| Alvos | Simulação: fluxo | Simulação: relatório | Efeitos fictícios: fluxo | Efeitos fictícios: relatório | JSON (efeitos) |
|---|---|---|---|---|---|
| 10 | 365 (13,8) → 375 (9,8) | 235 (3,3) → 235 (0,9) | 360 (10,2) → 359 (6,4) | 246 (3,4) → 240 (1,1) | 85 KB → 85 KB |
| 100 | 3118 (31,3) → 3095 (34,0) | 1668 (42,0) → 1691 (38,6) | 3193 (85,4) → 3301 (10,5) | 1711 (18,7) → 1722 (12,1) | 702 KB → 702 KB |
| 600 | 23553 (251) → 24119 (256) | 9673 (80,9) → 9838 (124) | 27907 (526) → 28609 (503) | 10415 (184) → 10580 (71,5) | 4127 KB → 4127 KB |
| 1000 | 48102 (797) → 47560 (524) | 16659 (90,6) → 16620 (182) | 57722 (1398) → 59054 (1510) | 17527 (316) → 18269 (358) | 6868 KB → 6868 KB |

**Leitura.** As correções da 7.10.1 não tocam os caminhos medidos de forma relevante (o analisador da seleção não entra na medição; o relatório só ganhou comparações de texto). Comparando cada medida de 50 ms ou mais (35 no PowerShell 7, 45 no 5.1), a diferença típica (mediana do |antes − depois|) é de **2,3%** no PowerShell 7 e **1,1%** no 5.1, para mais e para menos. A maior é **+11,7%** no fluxo de simulação com 10 e 100 alvos no PowerShell 7 (81 → 91 ms e 713 → 792 ms, faixas mínimo–máximo separadas); ela não se repete no fluxo com efeitos fictícios, que passa pelas mesmas funções (82 → 84 ms; 826 → 857 ms), nem no 5.1 (365 → 375 ms; 3118 → 3095 ms), e há diferenças igualmente separadas a favor da 7.10.1 (tela, Misto 100 no PowerShell 7: 69 → 62 ms; avaliação, Misto 100 no 5.1: 856 → 812 ms). Os tamanhos de JSON e HTML são idênticos em todos os pontos. Conclusão: nenhuma mudança de desempenho atribuível às correções — não há ganho nem perda a declarar. Observação sobre a 7.10.0: o ponto "efeitos fictícios, 1000 alvos" no Windows PowerShell 5.1, que a 7.10.0 publicou com mediana de 82 s e desvio de 42 s, saiu hoje, com o mesmo código e a mesma ferramenta, em 57,7 s com faixa de 57,0 a 59,7 s — aquela dispersão era ruído da máquina naquele dia. As medições do pacote da 7.10.0 continuam como estavam (são o registro daquele dia).

## 7. Pacote

O ZIP é gerado SÓ por `Tools\New-Pacote.ps1` (transacional): `Test-Pacote` na fonte →
montagem com o módulo EMPACOTADO (`New-BundleModulo`: 39 regiões, cada uma com o SHA-256 do
arquivo de origem) → `Test-Pacote` no pacote montado → as 20 suítes do gate NO PACOTE, no
Windows PowerShell 5.1 e no PowerShell 7 (resultados em `Tests\Resultados` do pacote, NUnit e
JUnit consolidados) → `SHA256SUMS.txt` → `Test-Pacote -VerificarManifesto` e
`-VerificarResultados` → ZIP → reextração com conferência de cada hash e do gate na cópia
extraída. Depois disso as 20 suítes são rodadas DE NOVO sobre uma cópia reextraída do ZIP, nos
dois motores (resultado na resposta de entrega).

O SHA-256 do ZIP não pode estar dentro dele: fica em `Manutencao-Windows-v7.10.1.zip.sha256.txt`,
ao lado do ZIP, junto com o SHA-256 do código do pacote (entrada + manifesto + módulo
empacotado). As medições de `Tests\Medidas` (seção 6) foram feitas sobre a FONTE modular da
7.10.1; o caso 7100 F5.3 confere, também no pacote, que o módulo medido é o entregue (os mesmos
arquivos de origem, região a região).

## 8. Pendências conhecidas (não corrigidas nesta versão)

Encontradas na mesma revisão e deixadas fora do escopo pedido (defeitos 1 a 4):

| # | Ponto | Onde | Impacto |
|---|---|---|---|
| L1 | Conta que já não existia ("JaAusente") aparece como "Removido" e entra na contagem de contas removidas | `Get-DesfechoAlvoExclusao` | métrica atribui à ferramenta uma remoção que ela não fez |
| L2 | Todos os alvos abortados ⇒ módulo "PARCIAL", embora nada tenha sido feito | `Invoke-PoliticasPerfis`, `Invoke-SelecaoSemBackup` | rótulo; o código de saída global já é o de sucesso parcial |
| L3 | Erro ao ler uma subchave do ProfileList é ignorado | `Read-ProfileListRegistro` | outro SID apontando para o mesmo caminho pode passar despercebido nesse caso |
| L4 | O alias `TamanhoMaximoLogMB` grava o valor bruto, sem validação | `Resolve-AliasLogConfig` | sem dano hoje (qualquer erro descarta a configuração); frágil |
| L5 | `(Read-Host).Trim()` falha se a entrada vier nula | `Show-Configuracoes` | só com entrada redirecionada |
| L6 | `Confirm-PoliticaInativosAD` não é usada nem exportada | `10b-Politica-AD9Meses.ps1` | código morto |

Melhorias a decidir: estender a conferência de integridade do inventário (F1) às
regras AD >9 meses e Local >365 dias (muda o comportamento das tarefas de CLI/RMM e
exige nova versão da regra) e reduzir o custo dessa conferência por alvo (hoje relê
todos os perfis da máquina para cada alvo), a confirmar com o benchmark.

## 9. NÃO TESTADO e limites

- Console real com IME (largura total), colagem de outros alfabetos, navegadores
  (filtro do HTML com alvo em erro) e remoção real de conta com falha: seção **AC** de
  `Tests/TESTES-MANUAIS.md`, NÃO TESTADO.
- Tudo o que a 7.10.0 declarou NÃO TESTADO continua NÃO TESTADO (seção AB): AD real com
  réplicas, RODC e replicação; console real 80x25, temas e `NO_COLOR`; impressão;
  UAC; backup e restauração; nuvem/EFS; coletor de telemetria real.
- O pacote não tem assinatura digital.
