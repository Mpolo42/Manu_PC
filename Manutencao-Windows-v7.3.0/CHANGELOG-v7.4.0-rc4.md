# CHANGELOG — v7.4.0-rc3 → v7.4.0-rc4 (análise crítica da rc3: confiança temporal, gate de relatórios, identidade, tela inicial)

Base: `Manutencao-Windows-v7.4.0-rc3.zip` (SHA-256
`3543BE04929B3DF3E90B6A369A78F9DA59CEC60709EF8BAF79999A5FFC004DD5`; script
`A4FD5D96F4C536247C071522F15BEC8C8388E5007AC0E51C2F42D4A5587FB49C`), **preservado** —
hashes conferidos antes de extrair; trabalho numa cópia (`Manutencao-Windows-v7.4.0-rc4/`).

> **Status:** revisão CANDIDATA. Verificada por parser, testes com dependências
> simuladas em processos limpos de PowerShell 5.1 e 7, testes aleatórios
> reprodutíveis e renderização real do console (conhost e Windows Terminal) com
> dados **fictícios**, no Windows 11 pt-BR do desenvolvimento, sem elevação e **sem
> nenhuma operação de manutenção real** (relógio, firmware, certificados,
> políticas, perfis e dados reais intocados). Não é homologação. O pacote **não
> tem assinatura digital**.

Fonte: `Analise-critica-v7.4.0-rc3.md` e a pasta `QA-rc3` **não foram encontrados**
nesta máquina; valeu a especificação do pedido. Cada defeito foi **reproduzido na
base antes da correção** (evidências em `Tests/Resultados/reproducao-rc3-*.json`).
Esperado × obtido de cada caso: **`QA-MATRIZ-v7.4.0-rc4.md`**.

## 1. Confiança temporal — medição de desvio vinculada ao relógio

| | |
|---|---|
| **Defeito (rc3)** | Em `Test-ReferenciaTemporal`, o desvio medido por `Measure-DesvioRelogio` era associado a uma leitura do relógio de parede feita **depois** da coleta, sem prova de continuidade. A própria medição era uma única chamada `w32tm /samples:3` sem vínculo por amostra. |
| **Reprodução (rc3, 5.1 e 7)** | sem âncora, 12:00:00Z / monotônico 1000; durante a medição a parede avança 2 anos e o monotônico 6 s; desvio 0 de amostras anteriores ao salto ⇒ referência **confiável e vigente em 2028**, e um perfil usado **ontem** era "inativo há mais de 365 dias" (`EXCEDIDA`). |
| **Correção** | (a) `Measure-DesvioRelogio` faz **uma chamada por amostra** (`/samples:1`, três por servidor) e grava, para cada uma, o relógio de parede e o monotônico lidos **imediatamente antes e depois** (`AmostrasDetalhe`). (b) `Test-ReferenciaTemporal` lê (parede, monotônico) **antes e depois** da coleta. (c) `Get-AvaliacaoMedicaoDesvio` (pura) monta a cadeia início da coleta → início/fim de cada amostra → fim da coleta e exige, entre pontos consecutivos **e** acumulado desde o início, que a parede avance o mesmo que o monotônico (tolerância `$Script:ToleranciaContinuidadeRelogioSeg` = **2 s**; o monotônico nunca volta); pelo menos `$Script:MinimoAmostrasDesvio` = **2** amostras vinculadas; **todas** as amostras dentro do limite de desvio e concordantes entre si (amplitude ≤ 2 s) — amostras de antes de um salto não "salvam" a mediana. (d) Antes de criar a âncora, a continuidade é conferida **de novo** até o instante da criação. A âncora é o último ponto verificado; o horário de retorno da medição nunca é usado como prova e a medição não é simplesmente repetida. |
| **Predicado de inatividade** | `Test-InatividadeExcedida` passa a exigir referência temporal **vigente**; sem ela devolve `SEM_REFERENCIA` ("idade não comprovada") — um perfil recente nunca vira inativo por causa do relógio de parede. |
| **Obtido (rc4)** | mesmo cenário ⇒ **não confiável, sem âncora, não vigente**; motivo `[SALTO_MEDICAO] relógio do sistema adiantou … entre o fim da amostra 3 e o fim da coleta (tolerância 2 s)`; perfil de ontem ⇒ `SEM_REFERENCIA`. |
| **Aceitos** | avanço normal de 6 s; deriva gradual de 1,5 s na coleta; jitter de décimos de segundo; desvio admissível de 120 s (o limite de 300 s continua). |
| **Testes** | R1.1–R1.23: ±2 anos durante a coleta, entre amostras, dentro de uma amostra, entre a última leitura e a âncora (inclusive passo de 3 s), acumulado de passos pequenos, amostras divergentes, amostra fora do limite escondida pela mediana, evidência sem vínculo/insuficiente/em texto/formato antigo, monotônico que volta, evidência vencida e de outro RunId, fluxo protegido da política 365 com **espiões** nos adaptadores destrutivos (zero chamadas nos casos inválidos; 1 perfil + 1 conta removidos no caso válido), e o produtor real com `w32tm` simulado. Os casos da rc3 (Q1.1–Q1.23) continuam passando. |

## 2. Gate de relatórios JSON — validação semântica

| | |
|---|---|
| **Defeito (rc3)** | O grupo JSON de `Tools/Test-Pacote.ps1` aceitava `Passou=0`, `Falhou=0`, `Total=67` e um caso `FAIL`: numa cópia com manifesto atualizado, **587 verificações, 0 falhas, código 0** (`Tests/Resultados/reproducao-rc3-relatorio-contraditorio-Test-Pacote.json`). |
| **Correção** | Validador único `Tools/Test-RelatorioSuite.ps1` (dot-source = funções; execução direta = CLI com código de saída). Esquema do harness: textos obrigatórios; `Passou`/`Falhou`/`Total` **inteiros ≥ 0** — nulo, ausente, texto, booleano ou fracionário são **rejeitados, nunca convertidos em zero**; `Total` = nº de casos = `Passou`+`Falhou`; `Passou`/`Falhou` = contagem de `PASS`/`FAIL`; `Id` não vazio sem repetição; `Suite` de cada caso = `Suite` do relatório; tipo de caso conhecido. **Política de SKIP**: o harness não pula casos — `SKIP` (ou qualquer valor além de `PASS`/`FAIL`) é rejeitado, nunca contado como PASS. Identidade: suíte esperada pelo nome do arquivo, edição (`-ps51` = Desktop 5.1, `-ps7` = Core 7), objeto testado (`.ps1`, ou `.bat` para o Launcher) e **SHA-256 do objeto atual** (a rc3 isentava o Launcher; agora confere o hash do `.bat`). Categorias de arquivo (gate / evidência / validação de pacote / sonda); arquivo fora delas é rejeitado. |
| **Independência** | `Test-Pacote -VerificarManifesto` confere **só integridade**; `-VerificarResultados` confere **só semântica**. `New-Pacote` roda as duas em etapas separadas e, depois de gerar o ZIP, **roda o gate completo de novo na cópia extraída** (ZIP removido se falhar). |
| **Testes** | R2.1–R2.20: relatório íntegro aprovado; 15 fixtures negativas (contraditório da rc3, FAIL oculto, lista truncada, Total divergente, contador ausente/nulo/negativo/fracionário/texto, resultado inválido e SKIP, suíte/edição/hash errados, Id repetido, caso de outra suíte) reprovadas pela função e pela **CLI em processo limpo** (código ≠ 0 e "FAIL [RESULTADOS] <arquivo>"), mais JSON inválido, raiz em lista, arquivo desconhecido e relatório ausente; o **gate real** (`Test-Pacote -VerificarResultados`) numa cópia do pacote com relatórios sintéticos: íntegros ⇒ sem falhas; com o defeito da rc3 ⇒ código ≠ 0 com a explicação. As fixtures são geradas em pasta temporária — **nenhuma** fica em `Tests/Resultados`. Com as ferramentas da rc3, R2 reprova 20/20. |

## 3. Identidade da sessão e de execução

| | |
|---|---|
| **Antes** | o cabeçalho só dizia "Administrador"/"Sem elevação"; nenhuma identidade de usuário. |
| **Coleta** | `Get-SessionIdProcessoAtual` (sessão À QUAL O PROCESSO PERTENCE — nunca a primeira da lista nem a física); `Read-SessaoWts` (`WTSQuerySessionInformationW` só dessa sessão: usuário, domínio/autoridade, estação, estado, protocolo; buffers liberados com `WTSFreeMemory` em `finally`; erro devolvido, nada inventado); `Read-IdentidadeTokenAtual` (token efetivo; representação de thread detectada e marcada). `Update-IdentidadeSessao` grava o resultado **inteiro** em `$Script:Estado.Identidade` — cache; coleta no início da execução interativa e na **opção 7** (atualização explícita). Modo silencioso/Corporativo: nem coleta nem exibe. |
| **Modelo (puro)** | `ConvertTo-IdentidadeSessao`: sessão `Verificada` / `NaoDisponivel` (sessão 0 de serviços, tarefa sem usuário interativo, sessão sem usuário) / `Falha` (sessão desconhecida, erro WTS, resposta de OUTRA sessão — descartada); execução `Verificada`/`Falha`. Contas exibidas **como retornadas** (local = autoridade local; `AzureAD\…`; conta Microsoft como vier) — nunca o domínio da máquina nem variáveis de ambiente (não há fallback de ambiente). `Get-ModeloIdentidade` decide as linhas. |
| **Exibição** | contas iguais: `Usuário (sessão e execução): EMPRESA\maria \| Administrador`; diferentes: `Usuário da sessão: EMPRESA\maria` + `Executando como: EMPRESA\suporte.admin \| Administrador`; sem sessão: `Sessão interativa: não disponível` + execução; falha: `Não identificado`; representação: `(representação)`. Contas longas/Unicode são **quebradas, nunca cortadas**; valores completos (sessão, SID, protocolo, origem, horário da coleta) nos detalhes da opção 7. |
| **Autorizações** | inalteradas: continuam no token/SID (`$Script:Ambiente.UsuarioSID`). Teste de contrato (R3.18) garante que só funções de coleta/exibição leem a identidade exibida. |
| **Testes** | R3.1–R3.19: conta local, domínio, Entra, conta Microsoft, administrador com a mesma conta, RunAs, RDP com várias sessões (só a sessão do processo é consultada), SYSTEM/sessão 0 (WTS não consultado), tarefa sem usuário interativo, erro de consulta, resposta de outra sessão, nomes longos, Unicode (acentos e CJK de largura dupla), representação, cache (5 redesenhos = 0 consultas), atualização que falha não reaproveita a conta anterior, silencioso sem cabeçalho nem coleta, autorizações no SID, e uma coleta REAL somente leitura da sessão deste processo (sem gravar nomes; 271 ms no 5.1 e 504 ms no 7 na primeira vez, 9 ms depois). |

## 4. Tela inicial

- Ordem: **título e versão** (versão à direita) → **computador | Windows | interface
  [| modo]** → **identidade e privilégio** → **alertas** (`[SIMULADO] nada será
  alterado (WhatIf)`, configuração degradada) → **segurança** → **menu** (R4.1).
- Resumo de segurança com horário de coleta e **validade** (`Consulta 26/09 14:05 (há
  3 min; válida até 14:35)`; antiga: `validade de 30 min vencida — use 7`); falha ou
  ausência nunca vira "pronto"/"Ativado" (R4.3).
- Peso reduzido: build e caminho do log saem da tela principal (build, sistema e
  caminho completo nos detalhes da opção 7); o nome do log é o primeiro a sair na
  compactação (R4.2).
- Compactação: identidade, alertas, bloqueios e todas as opções **nunca** são
  omitidos; o aviso de altura agora dá a alternativa de navegação (`role para cima
  para ver`) e a altura necessária (R4.5).
- Largura de **exibição** (`Get-LarguraExibicao`): caracteres largos (CJK) contam 2
  colunas na quebra de texto (R3.13, R4.6).
- Host sem console: falha de `Clear-Host` não derruba a tela; sem dimensões ⇒ 80×25 (R4.7).
- Números das opções continuam em destaque, alinhados em 2 colunas (R4.8).
- **Custo medido**: a linha de identidade ocupa uma linha. O cenário observado no QA
  anterior (TodosConformes a 80×20) continua cabendo exatamente; cenários sem
  elevação, com mensagem de opção inválida ou com contas em duas linhas pedem 21–22
  linhas a 80×20 e mostram o aviso de altura. A garantia sem aviso continua >= 80×24.

## 5. Compatibilidade (rc3 → rc4)

Contrato público (`Tools\Compare-Contrato.ps1`): **0 diferenças** — parâmetros 13,
códigos de saída 10, tarefas 15, chaves de configuração 44. Funções 225 → 235,
nenhuma removida (novas: `Get-DescontinuidadeRelogio`, `Get-AvaliacaoMedicaoDesvio`,
`Get-SessionIdProcessoAtual`, `Read-SessaoWts`, `Read-IdentidadeTokenAtual`,
`Update-IdentidadeSessao`, `ConvertTo-IdentidadeSessao`, `Get-ModeloIdentidade`,
`Add-LinhasIdentidade`, `Get-LarguraExibicao`).

| Tema | rc3 | rc4 |
|---|---|---|
| `Measure-DesvioRelogio` | 1 chamada `/samples:3`; `Amostras` = quantidade | 1 chamada por amostra (`/samples:1`); `Amostras` = quantidade **e** `AmostrasDetalhe` (desvio + parede/monotônico antes e depois) |
| Evidência por medição | aceita pela mediana, âncora = leitura posterior da parede | exige cadeia contínua, ≥ 2 amostras vinculadas, todas no limite e concordantes; novos códigos `SALTO_MEDICAO`, `AMOSTRA_SEM_VINCULO`, `AMOSTRAS_INSUFICIENTES`, `AMOSTRAS_DIVERGENTES` (e `INCOERENTE`/`DESVIO` vindos da medição) |
| `EvidenciaTemporal` (JSON) | … | + `AvaliacaoMedicao`, `AmostrasMedicao`, `ToleranciaContinuidadeSegundos` |
| `Test-InatividadeExcedida` | usava o relógio de parede sem referência vigente | sem referência vigente ⇒ `SEM_REFERENCIA` (não excede) |
| `Test-Pacote.ps1` | `-VerificarManifesto` incluía o grupo JSON | `-VerificarManifesto` = só manifesto; novo `-VerificarResultados` = semântica (grupo RESULTADOS). **Quem usava só `-VerificarManifesto` para validar os JSON precisa acrescentar `-VerificarResultados`** (o `New-Pacote` já faz) |
| Cabeçalho | 2 linhas; build; privilégio no meio da linha 2 | título/versão; computador/Windows/interface; identidade + privilégio; alertas |
| Estado | — | `$Script:Estado.Identidade` (cache, só exibição) |
| `Add-LinhasDetalhes` | — | parâmetros opcionais `-Identidade` e `-Sistema` |
| Painel / aviso de altura | "Consulta … (há N min)"; "amplie para N linhas" | "(há N min; válida até HH:MM)"; "(role para cima para ver); amplie para N linhas" |

### 5.1 Ajustes em testes existentes (contrato, não afrouxamento)

- `Invoke-TestesQA` (Q1.9, Q1.10) e `Invoke-TestesRegressao` (F5.3): os mocks de
  medição **aceita** passaram a devolver amostras vinculadas (`New-MedicaoDesvioTeste`,
  no harness) — mesmo desvio, mesmas asserções.
- `Tests/Harness.ps1`: leituras de identidade com valores FICTÍCIOS por padrão
  (registradas com `Add-Chamada 'Identidade:*'`), como já era feito com
  `Test-Administrator`.
- `Tests/Fixturas-Painel.ps1`: identidade fictícia em todos os cenários e dois
  cenários novos (`ExecucaoOutraConta`, `IdentidadeLonga`).
- `Invoke-TestesTelaAleatoria`: critério novo **T9** (identidade e privilégio nunca
  somem). Nenhuma asserção existente foi removida ou relaxada.

## 6. Testes executados (este computador, processos limpos)

| Suíte | 5.1 | 7 |
|---|---|---|
| `Invoke-TestesAnaliseRc3` (nova: R1 relógio, R2 gate, R3 identidade, R4 tela) | 70/70 | 70/70 |
| `Invoke-TestesQA` | 67/67 | 67/67 |
| `Invoke-TestesPainel` | 91/91 | 91/91 |
| `Invoke-TestesTelaAleatoria` (sementes 26092027 e 20261003; T1–T9) | 18/18 | 18/18 |
| `Invoke-TestesRegressao` | 120/120 | 120/120 |
| `Invoke-TestesLogica` | 175/175 | 175/175 |
| `Invoke-Tests` ("Windows") | 374/374 | 374/374 |
| `Test-Launcher` | 16/16 | 16/16 |

Nenhuma suíte deixou de ser executada. **Controles negativos**: a suíte nova contra o
script da rc3: 25 PASS / 45 FAIL nas duas edições (passam as guardas e o grupo R2,
que testa as ferramentas do pacote e não o script); R2 com as **ferramentas da
rc3**: 0/20. Sonda (`Tests/Invoke-SondaCenariosQA.ps1`, cenário QA-04) com os
valores obtidos em cada versão. Capturas reais: 124 transcrições, 20 imagens,
conferência automática e **visual** (80×30, 100×30, 120×30 e Windows Terminal).
**PSScriptAnalyzer: NÃO EXECUTADO** (ausente nas duas edições).

Um primeiro ZIP da rc4 (SHA-256 `5A6B01CE465E1C1D52380D73F28C804E579184BC41750270036506056DBB2E8A`) foi gerado
e **retirado antes da entrega**: a saída completa mostrou um erro não fatal num caso da
suíte nova (R3.17 atribuía `0` a `DiasInatividade`, variável que herda o
`[ValidateRange]` do parâmetro do script importado). O caso passava mesmo assim; o
teste foi corrigido e uma varredura da saída COMPLETA (stdout e stderr) das oito
suítes nas duas edições passou a zero ocorrências de erro antes do novo
empacotamento. Nunca distribuído; guardado fora do pacote.

## 7. NÃO TESTADO / riscos residuais

- Salto real do relógio durante `w32tm` numa VM, e o formato real da saída por
  amostra (`/samples:1`) em outras versões/idiomas do Windows.
- Identidade com RDP de várias sessões, RunAs, SYSTEM, tarefa agendada, Entra ID e
  conta Microsoft **reais** (aqui: simulados + uma leitura real da própria sessão).
- Alto Contraste do Windows, console herdado, fontes raster, glifos CJK no conhost,
  en-US, Windows 10, ARM64.
- Tolerância de 2 s: passos menores durante a coleta passam (o limite de 300 s
  continua); slew forte do W32Time pode recusar a medição (fail-closed).
- Sem NTP, levantamentos mostram "idade não comprovada" (mais conservador que a rc3).
- Roteiro: seção **Q** de `Tests/TESTES-MANUAIS.md`. Assinatura digital: **não produzida**.

## 8. Arquivos

Alterados: `Manutencao-Windows.ps1`, `Manutencao-Windows.bat` e `Config/config.json`
(versão), `README.md`, `Tests/Harness.ps1`, `Tests/Fixturas-Painel.ps1`,
`Tests/Invoke-TestesQA.ps1`, `Tests/Invoke-TestesRegressao.ps1`,
`Tests/Invoke-TestesTelaAleatoria.ps1`, `Tests/Invoke-SondaCenariosQA.ps1`,
`Tests/Invoke-CapturaConsole.ps1`, `Tests/Invoke-CapturaWindowsTerminal.ps1`,
`Tests/TESTES-MANUAIS.md` (seção Q), `Tools/Test-Pacote.ps1`, `Tools/New-Pacote.ps1`.
Novos: `CHANGELOG-v7.4.0-rc4.md`, `QA-MATRIZ-v7.4.0-rc4.md`,
`Tests/Invoke-TestesAnaliseRc3.ps1`, `Tools/Test-RelatorioSuite.ps1`,
`Tests/Transcricoes/` (recapturado) e os novos JSON de `Tests/Resultados/`.
