# CHANGELOG — v7.4.0-rc6 → v7.4.0-rc7 (tela da proposta visual e revalidação dos pedidos)

> **REVISÃO CANDIDATA — NÃO homologada em Windows real nem em Active Directory
> real.** Tudo foi verificado com parser, testes com dependências simuladas e
> renderização real do console com dados FICTÍCIOS. Nada destrutivo foi
> executado no computador de desenvolvimento. O pacote não tem assinatura digital.

Base: `Manutencao-Windows-v7.4.0-rc6.zip` (SHA-256
`1246125AD6DFD47C78682F0F10ECF9FD969F096F4F94386D5CD7AE58370B7C88`; script
`2CDC9AF07FAF180C593EB3A88EEF542ED5A36D1C1839E4825C93384527F4D5D9`), preservado.
Trabalho numa cópia (`Manutencao-Windows-v7.4.0-rc7/`). Pedido: revalidar erros e
solicitações anteriores não realizadas e refazer a tela o mais próximo da imagem
`Proposta-painel-principal.svg` (tratada como especificação visual, não como
autorização para nada).

## 1. Tela principal refeita conforme a proposta

Transcrição do BUFFER REAL do conhost (rc7, 120×40, cenário fictício ExecucaoOutraConta; `Tests\Transcricoes\ExecucaoOutraConta-120x40.txt`):

```
 Manutenção Windows Unificada                                                            v7.4.0-rc7 • Interface técnica
 Windows 11 | PC-EXEMPLO | Administrador
 Usuário da sessão: EMPRESA\maria
 Executando como: EMPRESA\suporte.admin
 Domínio/autoridade: EMPRESA | Computador: AD empresa.exemplo | Consulta AD: não feita
 ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
 Segurança do sistema                                               Última consulta: 14:05 • há 3 min; válida até 14:35
 [OK]         TPM 2.0              Pronto para uso
 [OK]         Secure Boot          Ativado
 [OK]         Certificados UEFI    Atualizados (CA 2023)
 [INFO]       Disco C:             82,30 GB livres de 200,00 GB (41,2%)
 [OK]         Data e hora          Sincronizado às 14:04 (a.ntp.exemplo)
 7: nova consulta e detalhes. Nenhuma atualização é iniciada pelo painel.
 ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
 Manutenção e diagnóstico                                    Configuração e operações avançadas
  1  Manutenção rápida                                       10  Configurações
  2  Manutenção completa — sem exclusão                      11  Verificar e reparar o Windows
  3  Limpar temporários                                      12  Atualizar certificados UEFI
  4  Limpar navegadores                                          [BLOQUEADO] Desativado na configuração
  5  Gerenciar perfis [exclusão bloqueada]                   13  Perfis AD >9 meses — avaliar/remover
  6  Auditoria do sistema                                        [BLOQUEADO] Trava global ativa (+4)
  7  Atualizar diagnóstico / detalhes                        14  Agendar reparo no próximo início
  8  Sincronizar data e hora
  9  Simular operação                                         0  Sair
 ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
 Log: Manutencao_Windows_2026-09-26_140500_EXEMPLO00001.log • caminho completo nos detalhes
 Escolha uma opção:
```

| Elemento da proposta | rc6 | rc7 |
|---|---|---|
| 1ª linha | título / versão | título (ciano) à esquerda; `v<versão> • Interface técnica` à direita |
| 2ª linha | `PC-EXEMPLO \| Windows 11 \| Técnico` | `Windows 11 \| PC-EXEMPLO \| Administrador` (ou `Sem elevação`, em amarelo) |
| separação | linhas em branco | três separadores discretos `─` (cinza apagado) entre cabeçalho, segurança, menu e rodapé |
| segurança | `Consulta 26/09 14:05 (há 3 min; válida até 14:35)` ao lado do título | `Última consulta: 14:05 • há 3 min; válida até 14:35` alinhada à direita (data mantida nos estados ANTIGA/falha) |
| itens | `TPM 2.0, pronto para uso`; `Aguardando REINÍCIO` | `TPM 2.0 \| Pronto para uso`; `Aguardando reinício`; colunas mais largas a partir de 100 colunas |
| dica | `7 = nova consulta e detalhes (não altera certificados)` | `7: nova consulta e detalhes. Nenhuma atualização é iniciada pelo painel.` |
| rótulos | `(sem exclusão)`, `Limpar caches de navegadores`, `[exclusão travada]`, `Auditoria (somente leitura)`, `Simular operação (WhatIf)`, `Reparo do disco no próximo REINÍCIO` | os da proposta: `— sem exclusão`, `Limpar navegadores`, `[exclusão bloqueada]`, `Auditoria do sistema`, `Simular operação`, `Agendar reparo no próximo início` |
| cores do menu | números em ciano | números e rótulos na cor de leitura; **só a 7 (consulta) em ciano**; notas INTEIRAS na cor do estado, com inicial maiúscula (`[BLOQUEADO] Desativado na configuração`, `[BLOQUEADO] Trava global ativa`) |
| `0 Sair` | logo após a 14 | na linha da última opção da coluna esquerda (9) |
| rodapé | `Log: <nome> (caminho: opção 7)` | `Log: <nome> • caminho completo nos detalhes` |
| prompt | `   Escolha uma opção:` na cor padrão | ` Escolha uma opção: ` em ciano, na margem das demais linhas |

**Onde a rc7 difere da imagem, e por quê:**

- **Opção 13:** a proposta mostra "Excluir inativos — SEM BACKUP" (política de 365
  dias). A rc6 trocou a opção 13 pela política AD de 9 meses por exigência explícita
  ("a opção 13 deve descrever a política nova e nunca despachar a antiga"). O rótulo
  segue o estilo da proposta: `Perfis AD >9 meses — avaliar/remover`.
- **Identidade e contexto:** a proposta é anterior à rc4 e não tem as linhas de
  identidade (exigidas na rc4) nem o contexto de domínio (exigido na rc6). Elas
  ficam no cabeçalho, acima do primeiro separador.
- **Marcador `[ATENÇÃO]`:** a proposta usa `[ATENÇÃO]` para "Aguardando reinício".
  A rc7 mantém `[PENDENTE]` (estado mais preciso) e `[AVISO]`, porque o prompt de
  interface exige marcadores **ASCII** e "ATENÇÃO" tem Ç e Ã.
- **Disco e Data e hora:** continuam no painel quando cabem (o prompt de interface
  os define como complementares "se couberem").
- **Janelas menores:** a proposta tem ~130 colunas. Em 80×25 a compactação existente
  remove separadores e títulos de grupo antes de esconder qualquer opção; em janela
  baixa, a paginação da rc6 continua.

## 2. Revalidação dos pedidos anteriores

Todos os prompts da série (`Prompt-Claude-Code.md` da rc1, prompt de interface, QA
da rc2, rc3/rc4, QA da rc5/rc6) e as duas propostas visuais foram relidos item a
item contra o código da rc6. Achados:

| # | Pedido / origem | Situação na rc6 | rc7 | Caso |
|---|---|---|---|---|
| A1 | "separação discreta" (proposta visual da rc5 e desta imagem) | **não feita** — só linhas em branco | separadores `─` discretos | Y1.3 |
| A2 | lastLogon em RODC; relatório marca RODC (rc6, "incluindo RODCs") | **erro**: `msDS-isRODC` é atributo CONSTRUÍDO e só é devolvido quando pedido; era lido sem `RefreshCache`, então a marcação `Rodcs` saía sempre vazia (os RODCs eram consultados — o erro era só no relatório) | `RefreshCache(@('msDS-isRODC'))` antes da leitura | Y2.1 (parser); laboratório S4 |
| A3 | Q5-03 "suíte reduzida" (sonda do próprio QA, `Reproduzir-sondas.ps1`) | a pasta de resultados era fail-closed, mas `Test-RelatorioSuite` chamado DIRETO em modo gate e sem contrato ainda aceitava 1 PASS coerente (a sonda do QA retornava 0 problemas) | modo gate sem contrato reprova; dispensa só explícita (`-SemContrato`, usada pelos testes de esquema e pelo gerador do contrato) | Y2.5; sonda do QA rerodada |
| A4 | Q5-04 `DataUtc` e `Casos` (sondas do QA) | corrigido na rc6 | sondas do QA rerodadas: reprovados | W7.3–W7.5 |
| A5 | "ciano para estrutura / só para título e ações de consulta" (prompt de interface; QA da rc5) | números do menu em ciano | ciano só em títulos e na 7 | Y1.7, W6.14 |
| A6 | aviso "role para cima" (rc6: paginação no lugar) | ainda existe nas `Linhas` completas | mantido de propósito só onde não há paginação (modo silencioso, que desenha apenas o menu); com paginação a tela mostra as páginas | R4.5, W6.8 |
| A7 | proposta da rc5: linha da política no painel ("Perfis >9 meses: BLOQUEADO — AD ainda não consultado") | não adotada | não adotada: a imagem pedida agora não a tem; a informação está no contexto ("Consulta AD: …") e na nota da opção 13 | — |
| A8 | PSScriptAnalyzer (rc1–rc6: "se disponível") | não instalado | continua não executado (instalar módulos no computador de desenvolvimento não foi autorizado) | — |
| A9 | homologações de laboratório (N–S) | NÃO TESTADO | continuam NÃO TESTADO; seção T acrescenta a conferência visual da rc7 | — |

Conferidos e **sem pendência** (evidência nas suítes do gate): trava global e
autorização cumulativa; dependências por SID e completude por fonte; BitLocker
`ReturnValue`; UEFI ConsultaRealizada/mutex; relógio (âncora, salto, continuidade
na medição); SFC por transação; versão centralizada; `Tudo` sem exclusão;
`ExclusaoUsuarios` recusada; diagnóstico parcial; painel/cache/opção 7/opção 12;
larguras 30–200 e alturas; `[ANTERIOR]`; identidade WTS/token (local, domínio,
Entra, conta Microsoft, RunAs, SYSTEM, várias sessões RDP); gate semântico;
política AD, contexto de domínio, paginação e contrato de casos.

## 3. Mudanças em testes existentes (contrato novo, documentadas)

Nenhuma asserção foi afrouxada; cada uma passou a verificar o equivalente no
desenho novo:

| Suíte / caso | Antes | Agora | Motivo |
|---|---|---|---|
| AnaliseRc3 R3.1, R3.2, R3.5, R3.6, R3.8 | privilégio na linha de identidade (`… \| Administrador`) | privilégio na 2ª linha (`Windows 11 \| PC-EXEMPLO \| Administrador`/`Sem elevação`), linhas de identidade exatas e na ordem | proposta visual |
| AnaliseRc3 R4.1 | 2ª linha `PC-EXEMPLO \| Windows 11 \| Técnico` | `… v7.4 … Interface técnica` na 1ª; `Windows 11 \| PC-EXEMPLO \| Administrador` na 2ª | idem |
| AnaliseRc3 R4.3 | `Consulta 26/09 14:05 (há 3 min; válida até …)` | `Última consulta: 14:05 • há 3 min; válida até …` | idem |
| AnaliseRc3 R4.8 | todo número em ciano | todo número segmento próprio alinhado; ciano SÓ na 7 (número e rótulo), demais na cor de leitura | proposta e QA da rc5 |
| AnaliseRc3 Test-Rel | validação de esquema em modo gate sem contrato | idem, com `-SemContrato` explícito | A3 |
| Painel P4 | `REINÍCIO` (maiúsculas) | `Aguardando reinício` e marcador `[PENDENTE]` | proposta |
| Painel R5; TelaAleatoria T3 | "REINÍCIO" inteiro em toda tela | "próximo início" (opção 14) inteiro em toda tela — indivisível na quebra | proposta |
| RevisaoRc6 W6.12 | `13 Perfis AD >9 meses: avaliar/remover` | `… — avaliar/remover` | proposta |
| RevisaoRc6 W6.14 | amarelo sempre com palavra-chave no próprio segmento | amarelo/vermelho sempre com marcador `[…]` na mesma linha (ou na anterior, nota quebrada) e **ciano só em títulos e na 7** (verificação nova); 5 cenários × 120×40 e 80×25 | notas inteiras coloridas |
| RevisaoRc6 W7 (Test-RelW) | esquema em modo gate sem contrato | com `-SemContrato` explícito | A3 |

Correção de código achada pela tela aleatória: com `[ADM]` ao lado, "próximo
início" (14 colunas) era partido em janelas de 25 colunas — a etiqueta passa para
linha própria quando o maior rótulo crítico não cabe ao lado (Y1.12).

## 4. Suíte nova `Tests\Invoke-TestesRevisaoRc7.ps1`

Y1 (tela, 13 casos) e Y2 (revalidação, 5 casos) — 18 casos. Controle negativo contra o script
e as ferramentas da rc6: ver seção 5.

## 5. Resultados

Suítes do gate (Windows PowerShell 5.1.26100.9549 e PowerShell 7.6.6, processos
limpos, script SHA-256 `52DB3E6956C36564D314D48B5A4624532E18A66FAE0AB82B154A2774A1E897FC`; os JSON de `Tests\Resultados` são os gerados pelo
`New-Pacote`):

| Suíte | Casos | 5.1 | 7 |
|---|---|---|---|
| RevisaoRc7 (nova) | 18 | 18/18 | 18/18 |
| RevisaoRc6 | 82 | 82/82 | 82/82 |
| RevisaoRc5 | 27 | 27/27 | 27/27 |
| AnaliseRc3 | 70 | 70/70 | 70/70 |
| QA | 67 | 67/67 | 67/67 |
| Painel | 91 | 91/91 | 91/91 |
| TelaAleatoria | 18 | 18/18 | 18/18 |
| Regressao | 120 | 120/120 | 120/120 |
| Logica | 175 | 175/175 | 175/175 |
| Windows | 374 | 374/374 | 374/374 |
| Launcher | 16 | 16/16 | 16/16 |
| **Total** | | **1058** | **1058** |

`Tools\Test-RelatorioSuite.ps1` (5.1 e 7): 59 arquivos, 0 problemas.
`Tools\Test-Pacote.ps1 -VerificarResultados`: 252 verificações, 0 falhas (BASELINE 8,
CODIGO 1, CONFIG 4, CONTRATO 36, ENCODING 24, IMPORTACAO 1, LAUNCHER 2, MUTACAO 2,
PARSER 47, PUREZA 49, RESULTADOS 59, VERSAO 19). Contrato de casos: 11 suítes, 1 058
casos (+18 da RevisaoRc7; nenhum removido). `Tools\Compare-Contrato.ps1` rc6 → rc7:
0 diferenças (13 parâmetros, 10 códigos de saída, 17 tarefas, 50 chaves). Funções
257 → 258 (nova e pura: `Add-LinhaSeparadora`); nenhuma removida
(`Tests\baseline-funcoes-v7.4.0-rc6.txt`).

**Controle negativo** (a suíte nova contra o script e as ferramentas da rc6;
`Tests\Resultados\controle-negativo-rc6-Invoke-TestesRevisaoRc7-*.json`): 5.1 =
2 PASS / 16 FAIL; 7 = 2 PASS / 16 FAIL. Os PASS são exatamente os dois casos de guarda que já
valiam na rc6 (privilégio nunca omitido; modo silencioso inalterado).

**Sondas do próprio QA** (`QA-rc5/Reproduzir-sondas.ps1`, somente leitura) contra a
rc7: DataUtc inválida e `Casos` objeto reprovados; relatório íntegro aprovado. A
sonda "suíte reduzida" chama o validador sem contrato: na rc6 retornava 0 problemas;
na rc7 o caso Y2.5 reproduz a mesma chamada em modo gate e ela é reprovada.

Esperado × obtido da suíte nova (rc6 → rc7):

| Caso | Tipo | Verificação | rc6 (5.1 / 7) | rc7 (5.1 / 7) |
|---|---|---|---|---|
| Y1.1 | Reproducao | Linha 1: título (ciano) à esquerda e "v<versão> • Interface técnica" alinhado à margem direita | FAIL / FAIL | PASS / PASS |
| Y1.2 | Reproducao | Linha 2: "Windows 11 \| PC-EXEMPLO \| Administrador"; sem elevação => "Sem elevação" em amarelo; identidade SEM repetir o privilégio | FAIL / FAIL | PASS / PASS |
| Y1.3 | Reproducao | Separadores discretos: 3 linhas "─" (cabeçalho \| segurança \| menu \| rodapé), cor apagada, largura útil; nenhuma na tela compacta | FAIL / FAIL | PASS / PASS |
| Y1.4 | Reproducao | Painel: "Segurança do sistema" à esquerda e "Última consulta: HH:mm • há N min; válida até HH:mm" terminando na margem direita | FAIL / FAIL | PASS / PASS |
| Y1.5 | Reproducao | Itens do painel como na proposta: "[OK] TPM 2.0 Pronto para uso", "Secure Boot Ativado", "[PENDENTE] Certificados UEFI Aguardando reinício"; dica "7: nova consulta e detalhes..." | FAIL / FAIL | PASS / PASS |
| Y1.6 | Reproducao | Rótulos do menu da proposta (0–14), com a 13 descrevendo a política AD da rc6 | FAIL / FAIL | PASS / PASS |
| Y1.7 | Reproducao | Cores do menu: números e rótulos na cor de leitura; só a 7 (consulta) em ciano; notas INTEIRAS na cor do estado, sob o item, com inicial maiúscula | FAIL / FAIL | PASS / PASS |
| Y1.8 | Reproducao | Duas colunas: "0 Sair" na mesma linha da última opção da coluna esquerda (9), como na proposta | FAIL / FAIL | PASS / PASS |
| Y1.9 | Reproducao | Rodapé: "Log: <nome> • caminho completo nos detalhes" (sem o caminho completo) | FAIL / FAIL | PASS / PASS |
| Y1.10 | Reproducao | Prompt do menu em ciano, na margem das demais linhas: " Escolha uma opção: " | FAIL / FAIL | PASS / PASS |
| Y1.11 | Regressao | Privilégio nunca omitido: nível compacto máximo (título/computador numa linha) e layout mínimo (30 colunas) mostram "Administrador"/"Sem elevação" | PASS / PASS | PASS / PASS |
| Y1.12 | Regressao | Janela estreita (25 colunas, sem elevação): "próximo início" inteiro na mesma linha, com [ADM] em linha própria | FAIL / FAIL | PASS / PASS |
| Y1.13 | Positivo | Tela da proposta a 120x40 (dados fictícios): mesma ordem de blocos, sem passar da largura e com todas as opções | FAIL / FAIL | PASS / PASS |
| Y2.1 | Reproducao | Parser: msDS-isRODC (atributo CONSTRUÍDO) é pedido com RefreshCache antes da leitura — sem isso a marcação de RODC do relatório vinha sempre vazia | FAIL / FAIL | PASS / PASS |
| Y2.2 | Positivo | Modo silencioso inalterado: só o menu (sem cabeçalho, painel, separadores nem rodapé do log) | PASS / PASS | PASS / PASS |
| Y2.3 | Regressao | Telas secundárias (configurações, menu doméstico) usam o mesmo cabeçalho: "Interface técnica/doméstica" e o privilégio na 2ª linha | FAIL / FAIL | PASS / PASS |
| Y2.4 | Contrato | Parser: o separador é função PURA declarada (Add-LinhaSeparadora em $Script:FuncoesPurasTela) e não usa ANSI | FAIL / FAIL | PASS / PASS |
| Y2.5 | Reproducao | Sonda do QA da rc5 ("suíte reduzida"): relatório com 1 PASS e contadores coerentes, validado em modo gate SEM contrato => reprovado; com dispensa explícita (-SemContrato) só o esquema é checado | FAIL / FAIL | PASS / PASS |

**Capturas novas** (`Tests\Transcricoes`, versão rc7, dados fictícios): conhost
(Windows PowerShell 5.1) em 80×25, 100×30, 120×40, 80×30 e 120×30 (todos os
cenários), 80×20, 80×14 (paginação), 40×30, 79×30, 99×30 e 25×40, redimensionamento
real, temas emulados Claro/LegadoVGA/AltoContrasteEmulado e detalhes da opção 7
(100×48): 158 transcrições do buffer real, `galeria.html`, `contraste-temas.json`
e 48 imagens; Windows Terminal 120×40: esquema padrão escuro, "One Half Light" e
`NO_COLOR` (4 + 4 + 1 imagens). As transcrições da rc6 foram substituídas
(continuam no ZIP da rc6).

## 6. Limites (NÃO TESTADO)

- Tela: renderização real no conhost e no Windows Terminal desta máquina, com dados
  fictícios. Alto Contraste do Windows, console herdado, fontes raster (o `─` e o
  `•` dependem da fonte/página de código) e CJK no conhost continuam pendentes
  (P7–P9, Q9; seção T).
- AD: tudo o que a rc6 declarou NÃO TESTADO continua (seção S), inclusive a leitura
  de `msDS-isRODC` corrigida aqui (S4).
- PSScriptAnalyzer não executado. Sem assinatura Authenticode.

## 7. Arquivos

Novos: `CHANGELOG-v7.4.0-rc7.md`, `Tests\Invoke-TestesRevisaoRc7.ps1`, `Tests\baseline-funcoes-v7.4.0-rc6.txt`,
`Tests\Resultados\controle-negativo-rc6-Invoke-TestesRevisaoRc7-{ps51,ps7}.json`, os relatórios do gate
da suíte nova e as transcrições/imagens novas. Alterados: `Manutencao-Windows.ps1`,
`Manutencao-Windows.bat` e `Config\config.json` (versão), `README.md`, `Tests\TESTES-MANUAIS.md`
(seção T), `Tests\Show-FixturasPainel.ps1` (prompt), as suítes da seção 3,
`Tools\Test-RelatorioSuite.ps1` (suíte nova no gate; modo gate sem contrato reprova),
`Tools\Update-ContratoSuites.ps1` (`-SemContrato`), `Tests\contrato-suites.json`, os relatórios
de `Tests\Resultados` e `SHA256SUMS.txt`.
