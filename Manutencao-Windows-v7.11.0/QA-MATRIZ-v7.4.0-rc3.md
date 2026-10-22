# Matriz de QA — v7.4.0-rc3 (resultado do QA da v7.4.0-rc2)

> Gerada a partir dos JSON de evidência. **Testes simulados** (mocks, dados fictícios,
> sandbox de `Tests\Harness.ps1`) e **renderização real do console** com dados
> fictícios. Nada aqui é homologação em Windows/CBS/BitLocker/firmware/AD/Entra/RDP
> reais — ver seção 8.

| Item | Valor |
|---|---|
| Script testado (rc3) | `Manutencao-Windows.ps1` SHA-256 `A4FD5D96F4C536247C071522F15BEC8C8388E5007AC0E51C2F42D4A5587FB49C` |
| Script de comparação (rc2) | SHA-256 `C0709467F3FB428B6DE0B0252868BB9CE5F6DB442BAA727B1DF98F1AF0F86A51` (do ZIP preservado `Manutencao-Windows-v7.4.0-rc2.zip`, SHA-256 `EE58A0C9175D22545D404FD742D32B13262350BD6520764458EE061559507F05`) |
| Ambiente | Windows 11 Pro for Workstations 10.0.26300 (pt-BR), sem elevação; Windows PowerShell 5.1.26100.9549; PowerShell 7.6.6 |
| Sementes (tela aleatória) | 26092027 (do relatório de QA) e 20261003 (nova); 800 combinações por semente |
| Relatório `QA-v7.4.0-rc2.md` e JSON exploratórios | **não disponíveis** na cópia de trabalho: os achados foram reproduzidos a partir da descrição do pedido, e cada reprodução foi confirmada contra a rc2 intacta ANTES da correção |

## 1. Achados do QA — esperado × obtido

Valores obtidos pela sonda `Tests\Invoke-SondaCenariosQA.ps1` (mesmos cenários de Q1.1, Q2.1 e Q3.1), idênticos em 5.1 e 7
(`Tests/Resultados/reproducao-rc2-Invoke-SondaCenariosQA-*.json` e `sonda-rc3-Invoke-SondaCenariosQA-*.json`).

| Achado | Cenário | Esperado | Obtido na rc2 | Obtido na rc3 | Resultado |
|---|---|---|---|---|---|
| QA-01 relógio | sincronização há 10 s; relógio de parede +2 anos; medição indisponível | evidência NÃO confiável; âncora continua a validada (2026); nova evidência buscada; zero exclusões por idade | confiável = **True**; âncora = 2028-09-26 12:00:20 UTC; "agora" = 2028-09-26 12:00:20 UTC; medições = 0; motivo `[SINCRONIZADO] sincronização realizada nesta execução` | confiável = **False**; âncora = 2026-09-26 12:00:00 UTC; "agora" = 2026-09-26 12:00:20 UTC; medições = 1; motivo `[SALTO] relógio do sistema adiantou 63.158.400 s em relação à referência validada (2026-09-26 12:00:20 UTC) — acima do limite de 300 s; medição de desvio falhou: sem resposta NTP (simulado)` | **CORRIGIDO** |
| QA-02 agregado | só a fonte TPM (consultada) | PARCIAL, motivo cita SecureBoot e CertificadosUEFI | **CONCLUÍDO**, Realizado=True, "TPM, Secure Boot e certificados UEFI consultados (conformidade: ver cada item)" | **PARCIAL**, Realizado=False, "fonte(s) obrigatória(s) não verificada(s): SecureBoot (ausente), CertificadosUEFI (ausente)" | **CORRIGIDO** |
| QA-03 dependências | só a fonte Servicos (consultada); Tarefas ausente | `[DEPENDENCIA_FONTE]` (bloqueia a exclusão) | **0 motivo(s)** — exclusão não bloqueada | **1 motivo(s)**: `[DEPENDENCIA_FONTE] fonte obrigatória 'Tarefas' ausente do inventário` | **CORRIGIDO** |

Conferência 5.1: rc2 confiável=True, agregado CONCLUÍDO, 0 motivo(s); rc3 confiável=False, agregado PARCIAL, 1 motivo(s).

Console (P3): esperado × obtido por caso na seção 2 (Q4.x), na tela aleatória (seção 3) e nas capturas reais (seções 5 e 6).

## 2. Suíte `Invoke-TestesQA.ps1` — caso a caso

rc3: **67/67** (5.1) e **67/67** (7). rc2 (controle negativo): 24 PASS / 43 FAIL (5.1) e 24 PASS / 43 FAIL (7).
Tipos: **Reproducao** = achado reproduzido (falha na rc2); **Regressao** = contrato novo da rc3 (na rc2 falha por ausência ou contrato antigo); **Positivo** = guarda (comportamento já correto na rc2 ou fluxo autorizado que precisa continuar possível). O "esperado" é o enunciado do caso.

| Caso | Tipo | Esperado | rc2 5.1 / 7 | rc3 5.1 / 7 | Resultado |
|---|---|---|---|---|---|
| Q1.1 | Reproducao | Salto de +2 anos com sincronização de 10 s atrás => evidência NÃO confiável | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q1.2 | Reproducao | Salto de +2 anos => âncora NÃO é recriada com o relógio de parede (continua em 2026) | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q1.3 | Reproducao | Salto detectado => nova evidência é buscada (medição de desvio chamada) | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q1.4 | Reproducao | Depois do salto a evidência não está vigente | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q1.5 | Reproducao | Sem o gancho: perfil usado em 25/09/2026 NÃO passa de 365 dias pela âncora armazenada | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q1.6 | Reproducao | Salto de -2 anos => NÃO confiável e âncora preservada | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q1.7 | Reproducao | Desvio de +120 s (dentro de 300 s): confiável, e "agora" = UTC validado + tempo monotônico (T0+20 s), não o relógio de parede | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q1.8 | Positivo | Desvio pequeno permitido não gera medição nova | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q1.9 | Regressao | Salto de 301 s => nova medição; medição dentro do limite cria âncora NOVA de origem "Desvio" | FAIL / FAIL | PASS / PASS | Contrato novo (rc2 não atende) |
| Q1.10 | Positivo | Validade expirada => medição nova; medição boa => confiável | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q1.11 | Positivo | Validade expirada e medição indisponível => NÃO confiável | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q1.12 | Positivo | Prova de sincronização de OUTRO RunId não vale | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q1.13 | Reproducao | Âncora de OUTRO RunId é ignorada por Get-AgoraUtc (usa o relógio de parede) | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q1.14 | Reproducao | Sincronização "no futuro" do relógio monotônico (5000 s > 1000 s) => NÃO confiável | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q1.15 | Reproducao | Âncora com instante monotônico no futuro é ignorada por Get-AgoraUtc | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q1.16 | Positivo | Sem âncora, sem sincronização e sem medição => NÃO confiável (SEM_PROVA) | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q1.17 | Regressao | Sincronização normal: âncora = {UTC validado, instante monotônico, origem, RunId, validade} da PROVA, não do relógio de parede | FAIL / FAIL | PASS / PASS | Contrato novo (rc2 não atende) |
| Q1.18 | Regressao | Prova de sincronização SEM o UTC validado é incompleta (e sem medição => NÃO confiável) | FAIL / FAIL | PASS / PASS | Contrato novo (rc2 não atende) |
| Q1.19 | Reproducao | Transição de estados normal -> salto -> bloqueio -> volta: a_normal=True b_vigente_falso=True c_bloqueio_relogio=True d_reavaliacao_falsa=True e_volta_normal=True | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q1.20 | Reproducao | Política 365 com relógio de parede +2 anos: ZERO exclusões de perfil e de conta sem perfil (uso real há 10 dias) | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q1.21 | Positivo | Relógio coerente e travas ligadas: o fluxo autorizado continua possível (1 perfil + 1 conta sem perfil) | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q1.22 | Reproducao | Conta sem perfil com relógio saltado: não removida, zero chamadas de exclusão | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q1.23 | Reproducao | Revalidação imediata com relógio saltado aborta por [RELOGIO] (nenhuma etapa posterior é alcançada) | FAIL / FAIL — rc2: dependência NÃO simulada: Test-Path(HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Pro | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q2.1 | Reproducao | Só Fontes.TPM (Principal, Consultada) => PARCIAL, motivo cita SecureBoot e CertificadosUEFI ausentes | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q2.2 | Positivo | Fontes nulo => PARCIAL | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q2.3 | Positivo | Fontes vazio => PARCIAL | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q2.4 | Reproducao | Chave presente com valor nulo (SecureBoot = $null) => PARCIAL | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q2.5 | Reproducao | Campo Principal ausente numa fonte obrigatória => PARCIAL (não é descartada em silêncio) | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q2.6 | Positivo | Campo Estado ausente => PARCIAL | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q2.7 | Positivo | Erro parcial (SecureBoot = Falhou / SemPrivilegio) => PARCIAL | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q2.8 | Reproducao | Dado contraditório: fonte obrigatória marcada Principal=$false => PARCIAL | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q2.9 | Reproducao | Estado com valor desconhecido ou caixa diferente ("consultada", "Talvez") => PARCIAL | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q2.10 | Positivo | Positivo: as três consultadas (disco com falha, complementar) => CONCLUÍDO/Realizado | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q2.11 | Regressao | Fontes em forma de objeto (ex.: lido de JSON) com as três consultadas => CONCLUÍDO | FAIL / FAIL | PASS / PASS | Contrato novo (rc2 não atende) |
| Q3.1 | Reproducao | PorSid vazio e Fontes só com Servicos consultada (sem Tarefas) => [DEPENDENCIA_FONTE] | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q3.2 | Positivo | Fontes nulo => bloqueia | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q3.3 | Positivo | Fontes vazio => bloqueia | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q3.4 | Positivo | Chave Tarefas com valor nulo => bloqueia | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q3.5 | Positivo | Campo Consultada ausente => bloqueia | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q3.6 | Reproducao | Contraditório: Tarefas Consultada=$true mas Disponivel=$false => bloqueia | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q3.7 | Reproducao | Tipo errado: Consultada = "False" (texto) => bloqueia (só [bool]$true vale) | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q3.8 | Reproducao | PorSid nulo (inventário malformado) => bloqueia, sem exceção | FAIL / FAIL — rc2: exceção: You cannot call a method on a null-valued expression. | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q3.9 | Positivo | Erro parcial registrado (Consultada=$true + Erro) => bloqueia | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q3.10 | Positivo | Positivo: Servicos e Tarefas consultadas, zero itens, PorSid vazio => nenhum motivo | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q3.11 | Regressao | Fontes em forma de objeto (ex.: lido de JSON) completas => nenhum motivo | FAIL / FAIL | PASS / PASS | Contrato novo (rc2 não atende) |
| Q3.12 | Positivo | Fonte extra não consultada também bloqueia | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q3.13 | Positivo | Dependência real por SID continua bloqueando ([DEPENDENCIA]) | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q4.1 | Reproducao | Largura real de 30 colunas: nenhuma linha passa de 29 (sem inventar geometria de 40) | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q4.2 | Reproducao | Largura real de 39 colunas: nenhuma linha passa de 38 | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q4.3 | Regressao | Abaixo do mínimo suportado (40): aviso explícito, todas as opções 0–14 e "SEM BACKUP" inteiro | FAIL / FAIL | PASS / PASS | Contrato novo (rc2 não atende) |
| Q4.4 | Regressao | Dimensões do console: valores reais são repassados (30 colunas continua 30) | FAIL / FAIL | PASS / PASS | Contrato novo (rc2 não atende) |
| Q4.5 | Reproducao | Altura insuficiente (80x10): aviso de janela baixa com a altura necessária; opções 0–14 continuam todas presentes | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q4.5b | Regressao | Aviso de janela baixa: o número sugerido é a altura necessária e, com ela, a mesma tela cabe sem aviso (80x10, 40x12, 30x20) | FAIL / FAIL | PASS / PASS | Contrato novo (rc2 não atende) |
| Q4.6 | Positivo | Caso observado: 80x20 cabe exatamente, sem aviso | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q4.7 | Positivo | 80/100/120 colunas x 24/30/40 linhas: cabe, sem aviso, sem passar da largura | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q4.8 | Positivo | Larguras 40/79/99 sem passar da largura e com todas as opções | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q4.9 | Reproducao | Duas colunas (100/120): nota de bloqueio da opção 13 numa linha só, sem continuação ao lado de ações da outra coluna | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q4.10 | Reproducao | Consulta não realizada/acesso negado usa [SEM DADO]; [FALHA] fica para falha do equipamento/processo | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q4.11 | Regressao | Desconhecido nunca vira ausente, desativado nem OK (varredura de falhas e valores inventados) | FAIL / FAIL | PASS / PASS | Contrato novo (rc2 não atende) |
| Q4.12 | Reproducao | Resultado antigo conforme usa [ANTERIOR] (nunca [OK]); resultado antigo com problema mantém o marcador e diz "(anterior)" | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q4.13 | Reproducao | Texto de leitura usa a cor PADRÃO do tema (legível em tema claro): nenhum segmento forçado em White/Gray | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc2) |
| Q4.14 | Regressao | Redimensionamento: cada redesenho usa o tamanho atual (120x40 -> 80x24 -> 30x15 -> 100x30), sem consulta nova | FAIL / FAIL | PASS / PASS | Contrato novo (rc2 não atende) |
| Q4.15 | Regressao | Fundo claro do console: nenhuma cor abaixo de 4,5:1 (WCAG, paleta Campbell); fundo escuro e cor padrão inalterados; estado continua no marcador | FAIL / FAIL | PASS / PASS | Contrato novo (rc2 não atende) |
| Q4.16 | Regressao | Adaptador Write-Host: em fundo claro TODAS as telas trocam a cor ilegível (amarelo some); fundo escuro inalterado; texto e -NoNewline preservados | FAIL / FAIL | PASS / PASS | Contrato novo (rc2 não atende) |
| Q4.17 | Regressao | NO_COLOR definido: nenhuma cor em nenhuma tela (fundo invisível ao script, ex.: Windows Terminal claro); vazio ou ausente: cores normais | FAIL / FAIL | PASS / PASS | Contrato novo (rc2 não atende) |
| Q5.1 | Regressao | Remoção recursiva só da pasta da sandbox: recusa raiz, perfil, pasta fora do temporário e nome fora do padrão | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |
| Q5.2 | Regressao | Detector de impureza aponta .NET estático, comando qualificado por módulo, invocação dinâmica e .Invoke() | PASS / PASS | PASS / PASS | Guarda (já correto na rc2) |

Resumo: Contrato novo (rc2 não atende): 13 · Corrigido (reproduzido na rc2): 30 · Guarda (já correto na rc2): 24.
Q5.1 e Q5.2 testam o harness (limpeza validada e detector de impureza), não o script: passam contra a rc2 porque o harness usado é o da rc3.

## 3. Tela aleatória (`Invoke-TestesTelaAleatoria.ps1`)

Cada critério é UM caso por semente, avaliado sobre as 800 combinações sorteadas (largura 20–200, altura 10–60, 11 cenários, estados extremos). As combinações **não** são testes unitários.

| Critério | Esperado | rc2 5.1 / 7 | rc3 5.1 / 7 |
|---|---|---|---|
| T1@26092027 | nenhuma linha passa da largura (tela principal e detalhes) (800 combinações, semente 26092027) | FAIL / FAIL | PASS / PASS |
| T2@26092027 | opções 0–14 exatamente uma vez (800 combinações, semente 26092027) | PASS / PASS | PASS / PASS |
| T3@26092027 | rótulos críticos inteiros (SEM BACKUP, REINÍCIO, [BLOQUEADO]) (800 combinações, semente 26092027) | PASS / PASS | PASS / PASS |
| T4@26092027 | tela + prompt cabem (>= 80x24) (800 combinações, semente 26092027) | PASS / PASS | PASS / PASS |
| T5@26092027 | mensagem, legenda [ADM], [SIMULADO] e aviso de configuração nunca somem (800 combinações, semente 26092027) | PASS / PASS | PASS / PASS |
| T6@26092027 | nenhuma exceção (800 combinações, semente 26092027) | PASS / PASS | PASS / PASS |
| T7@26092027 | aviso de janela baixa coerente com o que cabe (800 combinações, semente 26092027) | FAIL / FAIL | PASS / PASS |
| T8@26092027 | abaixo de 40 colunas: layout mínimo com aviso (800 combinações, semente 26092027) | FAIL / FAIL | PASS / PASS |
| T1@20261003 | nenhuma linha passa da largura (tela principal e detalhes) (800 combinações, semente 20261003) | FAIL / FAIL | PASS / PASS |
| T2@20261003 | opções 0–14 exatamente uma vez (800 combinações, semente 20261003) | PASS / PASS | PASS / PASS |
| T3@20261003 | rótulos críticos inteiros (SEM BACKUP, REINÍCIO, [BLOQUEADO]) (800 combinações, semente 20261003) | PASS / PASS | PASS / PASS |
| T4@20261003 | tela + prompt cabem (>= 80x24) (800 combinações, semente 20261003) | PASS / PASS | PASS / PASS |
| T5@20261003 | mensagem, legenda [ADM], [SIMULADO] e aviso de configuração nunca somem (800 combinações, semente 20261003) | PASS / PASS | PASS / PASS |
| T6@20261003 | nenhuma exceção (800 combinações, semente 20261003) | PASS / PASS | PASS / PASS |
| T7@20261003 | aviso de janela baixa coerente com o que cabe (800 combinações, semente 20261003) | FAIL / FAIL | PASS / PASS |
| T8@20261003 | abaixo de 40 colunas: layout mínimo com aviso (800 combinações, semente 20261003) | FAIL / FAIL | PASS / PASS |

## 4. Suítes (rc3, este computador)

| Suíte | 5.1 | 7 | Hash do script no JSON |
|---|---|---|---|
| `Invoke-TestesQA` | 67/67 | 67/67 | `A4FD5D96F4C53624…` |
| `Invoke-TestesPainel` | 91/91 | 91/91 | `A4FD5D96F4C53624…` |
| `Invoke-TestesTelaAleatoria` | 16/16 | 16/16 | `A4FD5D96F4C53624…` |
| `Invoke-TestesRegressao` | 120/120 | 120/120 | `A4FD5D96F4C53624…` |
| `Invoke-TestesLogica` | 175/175 | 175/175 | `A4FD5D96F4C53624…` |
| `Invoke-Tests` | 374/374 | 374/374 | `A4FD5D96F4C53624…` |
| `Test-Launcher` | 16/16 | 16/16 | `352FE7114CCBCDE6…` |

`Test-Launcher` registra o hash do launcher (`Manutencao-Windows.bat`), que é o objeto que ele testa.

As mesmas suítes compõem o gate de `Tools\New-Pacote.ps1`; os JSON do gate ficam em `Tests/Resultados/` e `Tools\Test-Pacote.ps1 -VerificarManifesto` exige, para cada suíte, o JSON presente, o hash do script atual e zero falhas.

## 5. Renderização REAL no console (conhost, Windows PowerShell 5.1, dados fictícios)

`Tests/Transcricoes/`: 98 transcrições do buffer, `galeria.html`, `imagens/*.png`, `contraste-temas.json` (hash do script nas capturas: `A4FD5D96F4C536247C071522F15BEC8C8388E5007AC0E51C2F42D4A5587FB49C`).

| Tamanho | Esperado | Obtido | Resultado |
|---|---|---|---|
| 30x40 (4 cenário(s)) | layout mínimo; aviso de janela estreita; nenhuma linha > largura-1; opções 0–14 (ou aviso de altura) | maior linha 29 (limite 29); com aviso de altura 1/4; opções ou aviso 4/4; aviso de largura visível 3/4 (nas demais rolou para cima, com o aviso de altura ao pé); pedido: AcessoNegado: 44 linhas | OK |
| 39x40 (4 cenário(s)) | layout mínimo; aviso de janela estreita; nenhuma linha > largura-1; opções 0–14 (ou aviso de altura) | maior linha 38 (limite 38); com aviso de altura 0/4; opções ou aviso 4/4; aviso de largura visível 4/4 (nas demais rolou para cima, com o aviso de altura ao pé) | OK |
| 40x30 (4 cenário(s)) | cabe com o prompt OU aviso de altura com a altura necessária (40–79 colunas, uma coluna); nenhuma linha > largura-1; nenhuma opção removida | maior linha 39 (limite 39); com aviso de altura 1/4; opções ou aviso 4/4; pedido: AcessoNegado: 31 linhas | OK |
| 79x30 (4 cenário(s)) | cabe com o prompt OU aviso de altura com a altura necessária (40–79 colunas, uma coluna); nenhuma linha > largura-1; nenhuma opção removida | maior linha 78 (limite 78); com aviso de altura 0/4; opções ou aviso 4/4 | OK |
| 80x15 (4 cenário(s)) | aviso de janela baixa com a altura necessária; nenhuma opção removida | maior linha 79 (limite 79); com aviso de altura 4/4; opções ou aviso 4/4; pedido: AcessoNegado: 20 linhas, CacheAntigo: 20 linhas, FalhaAtualizacao: 19 linhas, TodosConformes: 18 linhas | OK |
| 80x20 (4 cenário(s)) | cabe com o prompt, sem aviso (garantia >= 80x24; 80x20 = encaixe observado); nenhuma linha > largura-1; opções 0–14 | maior linha 78 (limite 79); com aviso de altura 0/4; opções ou aviso 4/4 | OK |
| 80x24 (11 cenário(s)) | cabe com o prompt, sem aviso (garantia >= 80x24; 80x20 = encaixe observado); nenhuma linha > largura-1; opções 0–14 | maior linha 78 (limite 79); com aviso de altura 0/11; opções ou aviso 11/11 | OK |
| 80x30 (11 cenário(s)) | cabe com o prompt, sem aviso (garantia >= 80x24; 80x20 = encaixe observado); nenhuma linha > largura-1; opções 0–14 | maior linha 78 (limite 79); com aviso de altura 0/11; opções ou aviso 11/11 | OK |
| 99x30 (4 cenário(s)) | cabe com o prompt, sem aviso (garantia >= 80x24; 80x20 = encaixe observado); nenhuma linha > largura-1; opções 0–14 | maior linha 88 (limite 98); com aviso de altura 0/4; opções ou aviso 4/4 | OK |
| 100x30 (11 cenário(s)) | cabe com o prompt, sem aviso (garantia >= 80x24; 80x20 = encaixe observado); nenhuma linha > largura-1; opções 0–14 | maior linha 98 (limite 99); com aviso de altura 0/11; opções ou aviso 11/11 | OK |
| 100x48 (3 cenário(s)) | cabe com o prompt, sem aviso (garantia >= 80x24; 80x20 = encaixe observado); nenhuma linha > largura-1; opções 0–14 | maior linha 94 (limite 99); com aviso de altura 0/3; opções ou aviso 3/3 | OK |
| 120x30 (11 cenário(s)) | cabe com o prompt, sem aviso (garantia >= 80x24; 80x20 = encaixe observado); nenhuma linha > largura-1; opções 0–14 | maior linha 108 (limite 119); com aviso de altura 0/11; opções ou aviso 11/11 | OK |
| redimensionamento real 120x40 → 80x24 → 30x15 → 100x30 (mesma janela) | cada redesenho usa o tamanho atual; nenhuma consulta nova (Q4.14) | 4 capturas; nenhuma linha passa da largura do momento | OK |

## 6. Temas e terminais

| Condição | Como | Obtido | Resultado |
|---|---|---|---|
| conhost, paleta Campbell escura (padrão) | captura real | menor contraste de texto 5,09:1; nenhum par < 4,5:1 | TESTADO |
| conhost, fundo claro (Campbell, fundo White/texto Black) | emulado SÓ na janela de captura (sem Registro) | menor contraste 7,33:1 (antes do adaptador de cor: amarelo 1,03:1) | TESTADO (emulação) |
| conhost, paleta VGA de 16 cores | emulada na janela de captura | menor contraste 11,54:1 | TESTADO (emulação; não é o console herdado) |
| conhost, "alto contraste" emulado (VGA, texto branco) | emulado na janela de captura | menor contraste 15,3:1 | TESTADO (emulação; não é o Alto Contraste do Windows) |
| Windows Terminal 1.24, perfil padrão (escuro) do usuário | janela nova (`wt -w new`, opções só da invocação); medição nos pixels da imagem | pior linha: Título (Cyan) = 11,27:1 | TESTADO |
| Windows Terminal 1.24, esquema One Half Light (--colorScheme) | janela nova (`wt -w new`, opções só da invocação); medição nos pixels da imagem | pior linha: [SEM DADO] TPM (Yellow) = 1,66:1 | **LIMITAÇÃO CONHECIDA** (o script não vê o fundo do esquema) |
| Windows Terminal 1.24, esquema One Half Light (--colorScheme), NO_COLOR=1 | janela nova (`wt -w new`, opções só da invocação); medição nos pixels da imagem | pior linha: Título (Cyan) = 10,86:1 | TESTADO — mitigação |
| Modo Alto Contraste do Windows | exige mudar configuração do sistema | — | **NÃO TESTADO** |
| Console herdado (ForceV2=0) | exige mudar o Registro (HKCU\Console) | — | **NÃO TESTADO** |
| Fontes raster, en-US, ARM64, Windows 10 | indisponíveis nesta máquina | — | **NÃO TESTADO** |

## 7. Análise estática e ferramentas

| Verificação | Resultado |
|---|---|
| Parser (script, testes, ferramentas) | 0 erros de sintaxe (grupo PARSER do `Test-Pacote`) |
| Varredura por padrões de defeito já vistos (variável com nome de parâmetro em outra caixa; `.Count` de `if`; `-f` sem argumento; variável lida sem definição) | nenhum achado novo no script; `$ancora` e `$ev` são os mesmos da rc2 (analisados e mantidos); o único `[A]` novo (`$l`/`$L`, `$nivel`/`$Nivel` em `Format-TelaPrincipal`) foi renomeado. Nas ferramentas de captura: falsos positivos documentados |
| Pureza (renderização/modelos) | `Get-ImpurezasFuncao` (harness): comandos, .NET estático, métodos, invocação dinâmica, `$Host`/estado global, tipos de Registro/WMI/processo — 0 impurezas nas 26 funções declaradas em `$Script:FuncoesPurasTela`. É auxílio de revisão, não prova |
| Contrato público (`Tools\Compare-Contrato.ps1`, rc2 → rc3) | parâmetros 13 → 13, códigos de saída 10 → 10, tarefas 15 → 15, chaves de configuração 44 → 44: **0 diferenças** |
| Funções de primeiro nível | 216 → 225; nenhuma removida |
| PSScriptAnalyzer | **NÃO EXECUTADO**: módulo ausente no Windows PowerShell 5.1 e no PowerShell 7 desta máquina (instalar exigiria download não autorizado nesta sessão) |
| Assinatura Authenticode | **não produzida** |

## 8. Simulado × homologação real

| Área | Exercitado aqui | Pendente de laboratório (VM descartável) |
|---|---|---|
| Relógio / NTP | mocks de relógio de parede, monotônico e medição (`w32tm` nunca executado) | P1–P3 de `Tests/TESTES-MANUAIS.md`: salto real do relógio na VM, sem NTP, com NTP |
| Exclusão de contas/perfis | mocks (nenhuma conta/perfil real) | N1–N4, P4 |
| Diagnóstico TPM/Secure Boot/UEFI | fixtures escritas à mão | O4, O6, P5 |
| Dependências (serviços/tarefas) | fixtures escritas à mão | N6, O3, P6 |
| CBS/SFC, BitLocker, firmware, AD, Entra, RDP | não exercitados nesta revisão (lógica da rc1/rc2 inalterada) | N, O |
| Console | conhost real + Windows Terminal real, dados fictícios | P7–P10 (Alto Contraste do Windows, console herdado, fontes raster, Windows Terminal claro, en-US) |

