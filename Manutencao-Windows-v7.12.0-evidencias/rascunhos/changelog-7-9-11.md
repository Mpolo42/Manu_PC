
## 7. Resultados

**Gate na FONTE** (`Manutencao-Windows-v7.12.0`, código SHA-256
`8C81D830B70C666E2D0C747B0B0379DDFBE83D7892DF002BDE0FFAC5F73BD33F`), as 23 suítes da lista única
(`Tools/Test-RelatorioSuite.ps1`), uma de cada vez, em PowerShell 7.6.6 e Windows PowerShell
5.1.26100 (sequencial, sem outra carga):

| Suíte | PowerShell 7 | Windows PowerShell 5.1 |
|---|---|---|
| Invoke-TestesRevisao7120 (nova) | 68/68 | 68/68 |
| Invoke-TestesRevisao7111 | 29/29 | 29/29 |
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
| **Total** | **1706 casos, 0 falha** | **1706 casos, 0 falha** |

Antes da forma final, o caso 7120 **A8** reprovou só no 5.1: o `Get-FileHash` do Windows
PowerShell 5.1 chama `Test-Path -PathType Container`, que naquele ponto da suíte ainda era um
dublê de outro grupo — o caso passou a calcular o SHA-256 pelo .NET (a exigência é a mesma) e a
suíte 7120 foi repetida nos dois motores (68/68). Contrato das suítes regenerado
(`Tests/contrato-suites.json`: 23 suítes, 1706 casos). `Tools/Test-Pacote.ps1` na fonte: 454
verificações, 0 falha; com `-VerificarResultados`: 635, 0 falha (CONTRATO 72/72, RESULTADOS
109/109). Relatório consolidado NUnit/JUnit: 46 suítes × edição, 3412 casos, 0 falha.

`Tools/New-Pacote.ps1` repete tudo NO PACOTE montado (módulo empacotado): Test-Pacote, as 23
suítes nos dois motores, manifesto, resultados e reextração do ZIP; qualquer falha recusa o
ZIP. O log dessa execução e o gate repetido na CÓPIA REEXTRAÍDA do ZIP estão nas evidências.

## 8. Controle negativo

A suíte 7120 (grupos N1, N2, N3, N4, H, R, P, T) contra o código da **7.11.1**
(`-ScriptPath ..\Manutencao-Windows-v7.11.1\Manutencao-Windows.ps1`), nos dois motores:
**35 reprovações e 18 aprovações, iguais em PowerShell 7 e 5.1** — as reprovações são as
reproduções (N1.1–N1.5, N1.9, N1.10, N1.12–N1.14, N2.1–N2.5, N3.1, N3.4–N3.6, N4.1–N4.3, N4.5,
H1–H3, H5, H6, R1, R3–R5, R7, P4, T1) e as aprovações, os controles (N1.6–N1.8, N1.11, N2.6,
N3.2, N3.3, N4.4, N4.6, H4, R2, R6, P1–P3, P5, P6, T2). Arquivos:
`Tests/Resultados/controle-negativo-7111-Invoke-TestesRevisao7120-{ps7,ps51}.json`.

## 9. Comparação de contrato e integridade da base

| Inventário | 7.11.1 | 7.12.0 |
|---|---|---|
| Definições de função (AST, com a aninhada) | 429 | 435 (+6 auxiliares; nenhuma removida ou renomeada) |
| Assinaturas existentes alteradas | — | 0 |
| Exportações do manifesto | 9 | 9 |
| Parâmetros da entrada | 14 | 14 |
| Tarefas / códigos de saída | 21 / 11 | 21 / 11 |
| Chaves de configuração (padrões) | 67 | 67 (iguais) |
| Opções do menu técnico | 0–14 | 0–14 |
| Esquema do snapshot/JSON | 5 | 5 (só campos acrescentados) |
| Arquivos do módulo / regiões do bundle | 39 / 39 | 39 / 39 |

`Tools/Compare-Contrato.ps1 -FalharEmQuebra` (só por AST, 7.11.1 × 7.12.0): parâmetros 14 -> 14,
códigos 11 -> 11, tarefas 21 -> 21, chaves 67 -> 67, **0 diferenças, 0 quebras**. Campos
ACRESCENTADOS (leitores antigos os ignoram): no módulo, `EfeitosNaoConfirmados`/`JaAusentes`;
na pós-condição do alvo, `ChaveBakAusente`/`Fontes`/`Motivos` (e `Fontes`/`Motivos` no retorno de
`Test-PosCondicaoExclusaoPerfil`); no manifesto do backup, `HashPorArquivo` e `Itens[].Sha256`
(só no modo estrito); nas publicações, `Sha256` nulo explícito com o motivo.

Base intacta: `Manutencao-Windows-v7.11.1.zip` com o mesmo SHA-256 `805223EB…886F`; a pasta
`Manutencao-Windows-v7.11.1` com os mesmos 272 arquivos, nenhum modificado depois de 2026-10-10;
`Manutencao-Windows-v7.11.0.zip` igual (`5C172280…56F6`).

## 11. Pacote

Código do PACOTE (entrada + manifesto + módulo empacotado):
`ED36D107E7EE5EF74C8C619831218371A663DC11E4F00C61B8F52886DB9802C1`; módulo empacotado
(`Modulo/ManutencaoWindows/ManutencaoWindows.psm1`, 39 regiões `#region <arquivo> sha256=`):
`A7840CB947B1A65FD9039EB4512AB4EDEF893E1C349969B202038D1DE21CCDD8`; código da fonte modular:
`8C81D830B70C666E2D0C747B0B0379DDFBE83D7892DF002BDE0FFAC5F73BD33F`. O SHA-256 e o tamanho do
ZIP estão em `Manutencao-Windows-v7.12.0.zip.sha256.txt`, ao lado dele (o ZIP não pode conter o
próprio hash). Sem assinatura Authenticode (nenhum certificado foi fornecido).

Novos no pacote: `Tests/Invoke-TestesRevisao7120.ps1`, `Tests/impressao-funcoes-v7.11.1.json`,
`Tests/baseline-funcoes-v7.11.1.txt`, `Tests/Medidas/medidas-v7.11.1-antes-*.json`,
`Tests/Medidas/medidas-v7.12.0-depois-*.json`, `Tests/Medidas/intercalado-v7.12.0/` (64 saídas
brutas + `manifesto.json`), `Tools/Test-ManifestoBackup.ps1`, `CHANGELOG-v7.12.0.md`.
