# Relatório de resultados e matriz de QA — v7.4.0-rc4 (análise crítica da v7.4.0-rc3)

> Gerado a partir dos JSON de evidência. **Testes simulados** (mocks, dados fictícios, isolamento de
> `Tests\Harness.ps1`) e **renderização real do console** com dados fictícios. Nada aqui é homologação
> em Windows/CBS/BitLocker/firmware/AD/Entra/RDP reais — ver seção 8 e os riscos residuais.

| Item | Valor |
|---|---|
| Script testado (rc4) | `Manutencao-Windows.ps1` SHA-256 `EF46C91D917BF01C9CF0A099604656F5E9CAFB28BABF0B9DE6366165C1F79F94` |
| Base (rc3) | ZIP `Manutencao-Windows-v7.4.0-rc3.zip` SHA-256 `3543BE04929B3DF3E90B6A369A78F9DA59CEC60709EF8BAF79999A5FFC004DD5` (preservado); script SHA-256 `A4FD5D96F4C536247C071522F15BEC8C8388E5007AC0E51C2F42D4A5587FB49C` |
| Ambiente | Windows 11 Pro for Workstations 10.0.26300 (pt-BR), sem elevação; Windows PowerShell 5.1.26100.9549; PowerShell 7.6.6; processos limpos (`-NoProfile`) |
| `Analise-critica-v7.4.0-rc3.md` e pasta `QA-rc3` | **não encontrados** nesta máquina (SCRIPS, Área de Trabalho, Downloads, Documentos, OneDrive): a especificação usada foi a do pedido; cada defeito foi reproduzido na base ANTES da correção |

## 1. Achados — esperado × obtido

| Item | Cenário | Esperado | Obtido na rc3 | Obtido na rc4 | Resultado |
|---|---|---|---|---|---|
| 1. Confiança temporal | sem âncora; durante a medição: parede +2 anos, monotônico +6 s; desvio 0 de amostras anteriores ao salto | não confiável, sem âncora, nenhuma exclusão; perfil de ontem continua recente | confiável = **True**, vigente = True, âncora = 2028-09-26 12:00:00 UTC, perfil de ontem "excede 365" = **True** (EXCEDIDA) | confiável = **False**, vigente = False, âncora = (nenhuma), perfil de ontem excede = **False** (SEM_REFERENCIA); motivo `[SALTO_MEDICAO] relógio do sistema adiantou 63.158.394 s entre o fim da amostra 3 e o fim da coleta (tolerância 2 s) — a medição não descreve o relógio atual` | **CORRIGIDO** |
| 2. Gate de relatórios JSON | `Invoke-TestesQA-ps51.json` com Passou=0, Falhou=0, Total=67 e 1 caso FAIL; manifesto atualizado | gate reprova com código ≠ 0 e explicação | `Test-Pacote -VerificarManifesto`: **587 verificações, 0 falhas**, código 0 (aceito) | `Test-Pacote -VerificarResultados`: código ≠ 0, "Total=67 diferente de Passou+Falhou=0 \| Falhou=0, mas há 1 caso(s) FAIL (falha oculta?)" (R2.20 = PASS); 15 fixtures negativas + 4 extras reprovadas pela CLI (R2.18) | **CORRIGIDO** |
| 3. Identidade na tela inicial | sessão EMPRESA\maria (RDP), execução EMPRESA\suporte.admin (RunAs) | "Usuário da sessão" e "Executando como" separados, com privilégio; WTS só da sessão do processo | cabeçalho sem identidade (só "Administrador"/"Sem elevação"); nenhuma consulta WTS | R3.1–R3.19: 19/19 aprovados no 7 e 19/19 no 5.1 | **IMPLEMENTADO** |
| 4. Tela inicial | ordem dos blocos, validade, pesos, larguras/alturas, compacto, Unicode, host sem console | ver R4 | ordem antiga; sem validade; build no cabeçalho; aviso sem alternativa | R4.1–R4.8: 8/8 aprovados no 7 e 8/8 no 5.1 | **IMPLEMENTADO** |

Conferência 5.1 (item 1): rc3 confiável=True, perfil de ontem excede=True; rc4 confiável=False, excede=False. Arquivos: `Tests/Resultados/reproducao-rc3-Invoke-SondaCenariosQA-*.json`, `sonda-rc4-Invoke-SondaCenariosQA-*.json`, `reproducao-rc3-relatorio-contraditorio-Test-Pacote.json`.

## 2. Suíte `Invoke-TestesAnaliseRc3.ps1` — caso a caso

rc4: **70/70** (5.1) e **70/70** (7). Controle negativo: contra o script da rc3, 25 PASS / 45 FAIL (5.1) e 25 PASS / 45 FAIL (7); o grupo R2 testa as FERRAMENTAS do pacote, por isso a coluna rc3 de R2 vem da execução com as ferramentas da rc3 (`reproducao-rc3-ferramentas-*`: 20/20 FAIL no 7).
Tipos: **Reproducao** = defeito reproduzido na rc3; **Regressao** = contrato novo da rc4; **Positivo** = guarda (já correto ou fluxo que precisa continuar possível); **Contrato** = invariante.

| Caso | Tipo | Esperado | rc3 5.1 / 7 | rc4 5.1 / 7 | Resultado |
|---|---|---|---|---|---|
| R1.1 | Reproducao | Salto de +2 anos DURANTE a medição (desvio 0 de amostras anteriores ao salto) => não confiável, sem âncora, não vigente | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc3) |
| R1.2 | Reproducao | No mesmo cenário, perfil usado 1 dia antes NÃO é inativo por mais de 365 dias | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc3) |
| R1.3 | Regressao | Motivo claro: diz que o relógio adiantou, em que trecho e a tolerância | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R1.4 | Reproducao | Salto de -2 anos durante a medição => não confiável, sem âncora; perfil recente continua recente | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc3) |
| R1.5 | Positivo | Avanço NORMAL de 6 s durante a medição => confiável e vigente; âncora = último ponto verificado (12:00:06Z, mono 1006) | PASS / PASS | PASS / PASS | Guarda (já correto na rc3) |
| R1.6 | Positivo | Com referência aceita: perfil de ontem NÃO excede; perfil de 400 dias EXCEDE (o predicado continua funcionando) | PASS / PASS | PASS / PASS | Guarda (já correto na rc3) |
| R1.7 | Regressao | Salto ENTRE amostras (1 e 2) => não confiável; o motivo aponta o trecho | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R1.8 | Regressao | Salto DENTRO de uma amostra (a 2ª) => não confiável; motivo aponta a amostra | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R1.9 | Regressao | Salto ENTRE a última leitura e a criação da âncora => não confiável, nenhuma âncora | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R1.10 | Regressao | Passo de 3 s (acima da tolerância de 2 s) antes da âncora também é recusado | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R1.11 | Positivo | Tolerância documentada (2 s): deriva gradual de 1,5 s na coleta é aceita; 2,5 s é recusada | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R1.12 | Regressao | Passos pequenos que somam mais que a tolerância (8 x 0,9 s) são recusados (verificação acumulada) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R1.13 | Regressao | Amostras divergentes [0, 0, 100 s] não são "salvas" pela mediana => AMOSTRAS_DIVERGENTES | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R1.14 | Regressao | Uma amostra acima do limite [0, 0, 400 s] => DESVIO (não escondida pela mediana) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R1.15 | Positivo | Jitter normal [0,10; 0,35; 0,20 s] e desvio admissível de 120 s continuam aceitos | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R1.16 | Regressao | Evidência incompleta ou sem vínculo: 1 amostra, amostra sem relógio, valor em texto, medição antiga só com a mediana => recusada | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R1.17 | Regressao | Monotônico que volta entre leituras => INCOERENTE | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R1.18 | Positivo | Evidência vencida e âncora de outro RunId: não vigentes; perfil de 400 dias NÃO vira inativo sem referência (SEM_REFERENCIA) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R1.19 | Reproducao | Fluxo protegido (política 365) com salto de 2 anos durante a medição: ZERO chamadas aos adaptadores destrutivos (espiões), medição tentada | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc3) |
| R1.20 | Positivo | Fluxo protegido (política 365) com salto de -2 anos durante a medição: ZERO chamadas aos adaptadores destrutivos (espiões), medição tentada | PASS / PASS | PASS / PASS | Guarda (já correto na rc3) |
| R1.21 | Positivo | Fluxo autorizado com medição válida (avanço normal de 6 s): 1 perfil e 1 conta sem perfil inativos são removidos (no espião) — nada foi bloqueado por atalho | PASS / PASS | PASS / PASS | Guarda (já correto na rc3) |
| R1.22 | Regressao | Produtor real: 3 chamadas "/samples:1", cada amostra com parede/monotônico antes e depois; cadeia contínua aceita | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R1.23 | Regressao | Produtor real + Test-ReferenciaTemporal: salto durante a 2ª chamada ao w32tm é detectado; nenhuma âncora | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.1 | Positivo | Relatório íntegro (3 PASS, contadores coerentes, identidade e hash corretos) passa sem problemas | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.2 | Regressao | Rejeitado: Contraditório do relatório de QA: Passou=0, Falhou=0, Total=67 com um caso FAIL (defeito da rc3) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.3 | Regressao | Rejeitado: FAIL oculto: contadores dizem 3 PASS / 0 FAIL, mas um caso é FAIL | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.4 | Regressao | Rejeitado: Lista truncada: Total=3, mas só 2 casos | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.5 | Regressao | Rejeitado: Total divergente: Total=5 com 3 casos | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.6 | Regressao | Rejeitado: Contador ausente (sem Passou) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.7 | Regressao | Rejeitado: Contador nulo (Falhou = null) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.8 | Regressao | Rejeitado: Contador negativo (Falhou = -1, Passou = 4) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.9 | Regressao | Rejeitado: Contador fracionário (Total = 3.0) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.10 | Regressao | Rejeitado: Contador em texto (Passou = "3") | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.11 | Regressao | Rejeitado: Resultado inválido ("OK") e SKIP | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.12 | Regressao | Rejeitado: Identidade da suíte incorreta (relatório do Painel num arquivo da QA) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.13 | Regressao | Rejeitado: Edição incorreta (Core num arquivo -ps51) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.14 | Regressao | Rejeitado: Hash de outro script | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.15 | Regressao | Rejeitado: Id de caso repetido | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.16 | Regressao | Rejeitado: Caso de outra suíte dentro do relatório | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.17 | Positivo | CLI: conjunto íntegro de relatórios do gate (8 suítes x 2 edições) => código 0 | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.18 | Regressao | CLI: cada uma das 15 fixtures negativas + JSON inválido, raiz em lista, arquivo desconhecido e relatório ausente => código diferente de 0 com "FAIL [RESULTADOS] <arquivo>" | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.19 | Contrato | Política de SKIP explícita e contadores nunca convertidos: SKIP, null, ausente e texto não viram PASS nem zero | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R2.20 | Reproducao | Gate real (Test-Pacote -VerificarResultados): relatórios íntegros => grupo RESULTADOS sem falhas; relatório contraditório da rc3 => código diferente de 0 e explicação | FAIL / FAIL | PASS / PASS | Corrigido (reproduzido na rc3) |
| R3.1 | Regressao | Conta LOCAL (autoridade = computador), mesma na sessão e na execução: uma linha com o privilégio | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.2 | Regressao | Conta de DOMÍNIO: EMPRESA\maria (domínio do usuário, não do computador) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.3 | Regressao | Entra ID: AzureAD\MariaSilva preservado como retornado | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.4 | Regressao | Conta Microsoft: o que o WTS retornar é exibido sem transformação (autoridade local ou MicrosoftAccount\e-mail) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.5 | Regressao | Administrador com a MESMA conta: compacto e o privilégio preservado; sem elevação aparece como "Sem elevação" | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.6 | Regressao | RunAs com OUTRA conta: "Usuário da sessão" e "Executando como" separados; privilégio na linha de execução | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.7 | Regressao | RDP com várias sessões: consulta WTS SÓ da sessão do processo (3), nunca da 1 (console) nem da 2; conta = EMPRESA\maria, protocolo RDP | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.8 | Regressao | SYSTEM na sessão 0: WTS NÃO consultado; "Sessão interativa: não disponível" + "Executando como: NT AUTHORITY\SYSTEM \| Administrador" | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.9 | Regressao | Tarefa sem usuário interativo: sessão 0 com conta de serviço, ou sessão sem usuário conectado => "não disponível" (nada inventado) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.10 | Regressao | Falha de consulta: WTS com erro, sessão desconhecida ou token com erro => "Não identificado"; nada vem das variáveis de ambiente | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.11 | Regressao | Resposta WTS de OUTRA sessão é descartada (não mistura identidades) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.12 | Regressao | Nomes/domínios longos: 40, 80 e 120 colunas sem passar da largura e com a conta INTEIRA (quebrada, nunca cortada) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.13 | Regressao | Unicode: acentos e CJK (largura dupla) — nenhuma linha passa da largura de EXIBIÇÃO; texto preservado | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.14 | Regressao | Representação (token da thread): marcada e nunca compactada como "mesma conta" | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.15 | Regressao | Cache: 5 redesenhos da tela principal => ZERO consultas de identidade (WTS/token) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.16 | Regressao | Atualização explícita que falha NÃO reaproveita a conta anterior (sessão 4, WTS com erro => "Não identificado", nunca EMPRESA\maria da coleta anterior) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.17 | Regressao | Modo silencioso: nenhuma linha de cabeçalho/identidade é impressa e a identidade nem é coletada na inicialização (interativo: coletada) | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.18 | Contrato | Autorizações continuam no token/SID: só funções de coleta/exibição leem $Script:Estado.Identidade; [ATUAL] segue $Script:Ambiente.UsuarioSID | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R3.19 | Contrato | Coleta real (só a sessão deste processo, sem expor nomes no relatório): sessão verificada ou "não disponível", execução verificada, sem exceção | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R4.1 | Regressao | Ordem dos blocos (80/100/120): título/versão -> computador/sistema -> identidade/privilégio -> segurança -> menu | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R4.2 | Regressao | Peso reduzido: build e caminho do log fora da tela principal; ambos (e o sistema completo) nos detalhes | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R4.3 | Regressao | Resumo de segurança: TPM, Secure Boot e UEFI com horário de coleta, validade e status textual; falha/ausência nunca vira "pronto"/"Ativado" | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R4.4 | Regressao | Todos os cenários x 80/100/120 x alturas 20/24/30/40: sem passar da largura, opções 0–14, identidade presente, alertas e bloqueios presentes | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R4.5 | Regressao | Modo compacto (80x16, degradado, simulado, sem elevação): identidade, alertas, bloqueios e todas as opções continuam; aviso de altura com alternativa de navegação | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R4.6 | Regressao | Identidade longa e Unicode na tela INTEIRA (40/80/120): largura de exibição respeitada e contas completas | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R4.7 | Regressao | Host sem capacidades de console: Clear-Host falhando não derruba a tela; dimensões ausentes => 80x25 | FAIL / FAIL | PASS / PASS | Contrato novo (rc3 não atende) |
| R4.8 | Positivo | Opções fáceis de localizar: cada número 0–14 é um segmento próprio em destaque (Cyan), alinhado à direita em 2 colunas | PASS / PASS | PASS / PASS | Guarda (já correto na rc3) |

Resumo: Contrato novo (rc3 não atende): 60 · Corrigido (reproduzido na rc3): 5 · Guarda (já correto na rc3): 5.

## 3. Tela aleatória (`Invoke-TestesTelaAleatoria.ps1`, rc4)

Sementes 26092027 e 20261003, 800 combinações cada (largura 20–200, altura 10–60, 13 cenários, estados extremos). Cada critério é UM caso por semente; as combinações não são testes unitários. T9 é novo na rc4.

| Critério | Esperado | rc4 5.1 / 7 |
|---|---|---|
| T1@26092027 | nenhuma linha passa da largura (tela principal e detalhes) (800 combinações, semente 26092027) | PASS / PASS |
| T2@26092027 | opções 0–14 exatamente uma vez (800 combinações, semente 26092027) | PASS / PASS |
| T3@26092027 | rótulos críticos inteiros (SEM BACKUP, REINÍCIO, [BLOQUEADO]) (800 combinações, semente 26092027) | PASS / PASS |
| T4@26092027 | tela + prompt cabem (>= 80x24) (800 combinações, semente 26092027) | PASS / PASS |
| T5@26092027 | mensagem, legenda [ADM], [SIMULADO] e aviso de configuração nunca somem (800 combinações, semente 26092027) | PASS / PASS |
| T6@26092027 | nenhuma exceção (800 combinações, semente 26092027) | PASS / PASS |
| T7@26092027 | aviso de janela baixa coerente com o que cabe (800 combinações, semente 26092027) | PASS / PASS |
| T8@26092027 | abaixo de 40 colunas: layout mínimo com aviso (800 combinações, semente 26092027) | PASS / PASS |
| T9@26092027 | identidade e privilégio nunca somem (800 combinações, semente 26092027) | PASS / PASS |
| T1@20261003 | nenhuma linha passa da largura (tela principal e detalhes) (800 combinações, semente 20261003) | PASS / PASS |
| T2@20261003 | opções 0–14 exatamente uma vez (800 combinações, semente 20261003) | PASS / PASS |
| T3@20261003 | rótulos críticos inteiros (SEM BACKUP, REINÍCIO, [BLOQUEADO]) (800 combinações, semente 20261003) | PASS / PASS |
| T4@20261003 | tela + prompt cabem (>= 80x24) (800 combinações, semente 20261003) | PASS / PASS |
| T5@20261003 | mensagem, legenda [ADM], [SIMULADO] e aviso de configuração nunca somem (800 combinações, semente 20261003) | PASS / PASS |
| T6@20261003 | nenhuma exceção (800 combinações, semente 20261003) | PASS / PASS |
| T7@20261003 | aviso de janela baixa coerente com o que cabe (800 combinações, semente 20261003) | PASS / PASS |
| T8@20261003 | abaixo de 40 colunas: layout mínimo com aviso (800 combinações, semente 20261003) | PASS / PASS |
| T9@20261003 | identidade e privilégio nunca somem (800 combinações, semente 20261003) | PASS / PASS |

## 4. Suítes (rc4, processos limpos, este computador)

| Suíte | 5.1 | 7 | Hash no JSON |
|---|---|---|---|
| `Invoke-TestesAnaliseRc3` | 70/70 | 70/70 | `EF46C91D917BF01C…` |
| `Invoke-TestesQA` | 67/67 | 67/67 | `EF46C91D917BF01C…` |
| `Invoke-TestesPainel` | 91/91 | 91/91 | `EF46C91D917BF01C…` |
| `Invoke-TestesTelaAleatoria` | 18/18 | 18/18 | `EF46C91D917BF01C…` |
| `Invoke-TestesRegressao` | 120/120 | 120/120 | `EF46C91D917BF01C…` |
| `Invoke-TestesLogica` | 175/175 | 175/175 | `EF46C91D917BF01C…` |
| `Invoke-Tests` | 374/374 | 374/374 | `EF46C91D917BF01C…` |
| `Test-Launcher` | 16/16 | 16/16 | `C7EAAF44387A2FC6…` |

Nenhuma suíte deixou de ser executada. `Test-Launcher` registra o hash do launcher (`Manutencao-Windows.bat`), o objeto que ele testa. Os JSON do gate em `Tests/Resultados/` são regenerados pelo `Tools\New-Pacote.ps1` e validados SEMANTICAMENTE (`Test-Pacote -VerificarResultados`) e por INTEGRIDADE (`-VerificarManifesto`), no pacote e de novo na cópia extraída do ZIP.

## 5. Renderização REAL no console (conhost e Windows Terminal, dados fictícios)

`Tests/Transcricoes/`: 124 transcrições do buffer, 20 imagens, `galeria.html`, `contraste-temas.json`, `contraste-windowsterminal-medido.json` (hash do script nas capturas: `EF46C91D917BF01C9CF0A099604656F5E9CAFB28BABF0B9DE6366165C1F79F94`). Conferência VISUAL feita nas imagens de 80x30, 100x30, 120x30 (cenários RunAs e nomes longos) e do Windows Terminal; conferência automática em todas as transcrições (tabela abaixo).

| Tamanho | Esperado | Obtido | Resultado |
|---|---|---|---|
| 30x40 (6 cenário(s)) | layout mínimo; nenhuma linha > largura-1; opções e identidade (ou aviso de altura) | maior linha 29 (limite 29); aviso de altura 5/6; opções 6/6; identidade 6/6; pedido: AcessoNegado: 47, CacheAntigo: 43, ExecucaoOutraConta: 42, FalhaAtualizacao: 42, IdentidadeLonga: 51 | OK |
| 39x40 (6 cenário(s)) | layout mínimo; nenhuma linha > largura-1; opções e identidade (ou aviso de altura) | maior linha 38 (limite 38); aviso de altura 0/6; opções 6/6; identidade 6/6 | OK |
| 40x30 (6 cenário(s)) | cabe OU aviso de altura; nenhuma linha > largura-1; nada removido | maior linha 39 (limite 39); aviso de altura 4/6; opções 6/6; identidade 6/6; pedido: AcessoNegado: 34, CacheAntigo: 33, FalhaAtualizacao: 32, IdentidadeLonga: 36 | OK |
| 79x30 (6 cenário(s)) | cabe OU aviso de altura; nenhuma linha > largura-1; nada removido | maior linha 78 (limite 78); aviso de altura 0/6; opções 6/6; identidade 6/6 | OK |
| 80x15 (6 cenário(s)) | aviso de altura com alternativa ("role para cima") e altura necessária | maior linha 78 (limite 79); aviso de altura 6/6; opções 6/6; identidade 6/6; pedido: AcessoNegado: 21, CacheAntigo: 21, ExecucaoOutraConta: 20, FalhaAtualizacao: 20, IdentidadeLonga: 22, TodosConformes: 19 | OK |
| 80x20 (6 cenário(s)) | o cenário OBSERVADO (TodosConformes) cabe exatamente; os demais cabem OU mostram o aviso de altura (custo da linha de identidade) | maior linha 79 (limite 79); aviso de altura 3/6; opções 6/6; identidade 6/6; pedido: AcessoNegado: 21, CacheAntigo: 21, IdentidadeLonga: 22 | OK |
| 80x24 (13 cenário(s)) | cabe com o prompt, sem aviso; identidade; opções 0–14 | maior linha 79 (limite 79); aviso de altura 0/13; opções 13/13; identidade 13/13 | OK |
| 80x30 (13 cenário(s)) | cabe com o prompt, sem aviso; identidade; opções 0–14 | maior linha 79 (limite 79); aviso de altura 0/13; opções 13/13; identidade 13/13 | OK |
| 99x30 (6 cenário(s)) | cabe com o prompt, sem aviso; identidade; opções 0–14 | maior linha 98 (limite 98); aviso de altura 0/6; opções 6/6; identidade 6/6 | OK |
| 100x30 (13 cenário(s)) | cabe com o prompt, sem aviso; identidade; opções 0–14 | maior linha 99 (limite 99); aviso de altura 0/13; opções 13/13; identidade 13/13 | OK |
| 100x48 (3 cenário(s)) | cabe com o prompt, sem aviso; identidade; opções 0–14 | maior linha 99 (limite 99); aviso de altura 0/3; opções 3/3; identidade 3/3 | OK |
| 120x30 (13 cenário(s)) | cabe com o prompt, sem aviso; identidade; opções 0–14 | maior linha 119 (limite 119); aviso de altura 0/13; opções 13/13; identidade 13/13 | OK |

## 6. Temas e terminais

| Condição | Obtido | Resultado |
|---|---|---|
| conhost, Campbell escuro (padrão) | menor contraste de texto 5,09:1 | TESTADO |
| conhost, fundo claro (emulado só na janela de captura) | menor contraste 7,33:1 | TESTADO (emulação) |
| conhost, paleta VGA / "alto contraste" emulados | menor contraste 11,54:1 / 15,3:1 | TESTADO (emulação) |
| Windows Terminal 1.24, perfil padrão (escuro) do usuário | pior linha (pixels): Título (Cyan) = 11,27:1 | TESTADO |
| Windows Terminal 1.24, esquema One Half Light (--colorScheme) | pior linha (pixels): [SEM DADO] TPM (Yellow) = 1,66:1 | **LIMITAÇÃO CONHECIDA** (inalterada desde a rc3) |
| Windows Terminal 1.24, esquema One Half Light (--colorScheme), NO_COLOR=1 | pior linha (pixels): Título (Cyan) = 10,86:1 | TESTADO — mitigação |
| Alto Contraste do Windows, console herdado, fontes raster, en-US, Windows 10, ARM64 | — | **NÃO TESTADO** |
| Glifos CJK no conhost | largura de exibição coberta por teste automático (R3.13/R4.6); a fonte padrão pode não ter os glifos | **NÃO VERIFICADO VISUALMENTE** |

## 7. Análise estática e ferramentas

| Verificação | Resultado |
|---|---|
| Parser | 0 erros (grupo PARSER do `Test-Pacote`, 5.1 e 7) |
| Varredura de padrões de defeito | nenhum achado novo no script (os `[A]` de `$ancora`/`$ev` são os mesmos da rc2/rc3, analisados); no teste novo, `[D]` são variáveis de escopo da suíte |
| Pureza | `Get-ImpurezasFuncao`: 0 impurezas; lista `$Script:FuncoesPurasTela` ganhou as funções puras da rc4 (avaliação da medição, identidade, largura de exibição) |
| Contrato público rc3 → rc4 (`Tools\Compare-Contrato.ps1`) | parâmetros 13 → 13, códigos de saída 10 → 10, tarefas 15 → 15, chaves de configuração 44 → 44: **0 diferenças** |
| Funções de primeiro nível | 225 → 235; nenhuma removida |
| PSScriptAnalyzer | **NÃO EXECUTADO** (ausente nas duas edições; instalar exigiria download não autorizado) |
| Assinatura Authenticode | **não produzida** |

## 8. Simulado × homologação real e riscos residuais

| Área | Exercitado aqui | Pendente (VM descartável; `Tests/TESTES-MANUAIS.md`, seção Q) |
|---|---|---|
| Medição de desvio | produtor real `Measure-DesvioRelogio` com `w32tm` SIMULADO (R1.22–R1.23); nenhum `w32tm` executado | Q1–Q3: salto real durante `w32tm /stripchart` na VM; formato real da saída por amostra |
| Gate de relatórios | CLI e `Test-Pacote` reais sobre relatórios sintéticos em pasta temporária | — |
| Identidade | WTS/token SIMULADOS para todos os tipos de conta; uma leitura REAL (só a sessão deste processo, sem gravar nomes) | Q4–Q8: RDP com várias sessões, RunAs, SYSTEM, tarefa agendada, Entra ID, conta Microsoft reais |
| Console | conhost e Windows Terminal reais, dados fictícios | Q9: Alto Contraste do Windows, console herdado, fontes raster, CJK |

Riscos residuais:

- **80×20**: a linha de identidade custa uma linha no cabeçalho. O cenário observado no QA anterior (TodosConformes) continua cabendo exatamente (Q4.6); cenários sem elevação (legenda [ADM]), com mensagem de opção inválida ou com contas longas em duas linhas pedem 21–22 linhas e mostram o aviso de altura com a alternativa de navegação. A garantia de caber sem aviso continua sendo >= 80×24.
- **Tolerância de continuidade (2 s)**: um passo do relógio menor que 2 s durante a coleta passa; dentro da validade da evidência, o limite de desvio de 300 s continua valendo. Um ajuste gradual (slew) forte do W32Time durante a coleta pode recusar a medição — a exclusão fica bloqueada até uma nova tentativa (fail-closed).
- **Três chamadas ao w32tm por servidor** (uma por amostra): mais lento que a rc3 quando o servidor responde devagar; sem resposta, o próximo servidor é tentado.
- **Predicado de inatividade exige referência vigente**: sem NTP, levantamentos (auditoria/listagem) mostram "idade não comprovada" em vez de "inativo" — mais conservador que a rc3.
- **Identidade**: comparação sessão × execução pelo NOME (o WTS não devolve SID); `Add-Type` compila o tipo auxiliar na primeira coleta (medido aqui: 271 ms no 5.1 e 504 ms no 7; coletas seguintes 9 ms; em modo silencioso não há coleta); só a exibição usa esses dados.
- **Windows Terminal com esquema claro**: continua dependendo de `NO_COLOR=1` (o fundo do esquema não é visível ao script).
