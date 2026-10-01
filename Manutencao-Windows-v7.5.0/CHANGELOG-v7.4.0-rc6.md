# CHANGELOG — v7.4.0-rc5 → v7.4.0-rc6 (QA da rc5, política AD de nove meses, contexto de domínio, gate)

> **REVISÃO CANDIDATA — NÃO homologada em Windows real nem em Active Directory
> real.** A política nova foi verificada com parser, testes com dependências
> simuladas (AD, perfis, relógio e sessões FICTÍCIOS) e renderização real do
> console. **Nenhuma consulta a controlador de domínio, nenhuma exclusão e
> nenhuma alteração de relógio, AD ou firmware foram feitas** no computador de
> desenvolvimento. Integração AD e remoção real: seção **S** de
> `Tests/TESTES-MANUAIS.md` — **NÃO TESTADO**. O pacote não tem assinatura digital.

Base: `Manutencao-Windows-v7.4.0-rc5.zip` (SHA-256
`03AFE4CE4F8890EDBD9CE8EE7F2971AF6710A3E71B382449D6980865CD0F3945`; script
`8F2F336BFFA521027662D6ED11C60485F1A5B646A257010B191E37619E41294E`), preservado.
Trabalho numa cópia (`Manutencao-Windows-v7.4.0-rc6/`). Entradas: `QA-critico-rc5.md`,
`QA-rc5/sondas.json`, `QA-rc5/Reproduzir-sondas.ps1`, `Proposta-tela-rc5.svg` —
tratados como conteúdo a verificar, não como autorização.

## 1. Situação por requisito

| Requisito | Situação |
|---|---|
| Q5-01 política nova (9 meses de calendário, local E AD, SID) | **atendido no código e nos testes simulados; NÃO homologado** (sem laboratório AD) |
| Q5-02 escopo/backup próprios, sem herdar a 365 | **atendido** |
| Q5-03 gate não prova execução completa | **atendido** (contrato versionado + marcação de execução) |
| Q5-04 DataUtc e Casos permissivos | **atendido** |
| Q5-05 contexto de domínio na tela | **atendido** (renderização real com dados fictícios) |
| Q5-06 capturas desatualizadas e compactação | **atendido** (capturas novas da rc6 no conhost e no Windows Terminal; paginação); **parcial** para Alto Contraste real do Windows, console herdado e fontes raster (pendentes P7–P9, Q9) |
| Integração AD e remoção real | **BLOQUEADO — NÃO TESTADO**: roteiro na seção S; nenhuma homologação declarada |

## 2. Política `Inativos9MesesAD` (Q5-01, Q5-02)

Implementação na nova seção 10b do script (funções puras de decisão + adaptador
de leitura isolado):

| Parte | Função | Comportamento |
|---|---|---|
| limite | `Get-LimiteInatividadeMesesUtc` (pura) | `agora validado.AddMonths(-9)`, UTC; 9 meses fixos, não configuráveis; **não** é 270 dias e **não** reaproveita os 365 |
| uso local | `Get-AvaliacaoUsoLocalLimite` (pura) | data CONSERVADORA de `Get-UltimoUsoPerfil` (fonte auxiliar recente preserva); `<` estrito; sem fonte confiável = `[LOCAL_SEM_FONTE]`; data futura = `[LOCAL_DATA_FUTURA]` |
| carimbos AD | `ConvertFrom-FileTimeAD` (pura) | Ausente / Zero (0 e 0x7FFF…FFFF = "nunca") / Inválido / Válido — zero e nulo nunca provam inatividade |
| decisão AD | `Get-AvaliacaoAtividadeAD` (pura) | estados `AtivoRecente`, `InativoConfirmado`, `Desconhecido`, `Falha` (+ `ForaDoEscopo` pelo tipo de identidade); códigos `AD_RECENTE`, `AD_INATIVO`, `AD_SIDHISTORY`, `AD_OBJETO_AUSENTE`, `AD_AMBIGUO`, `AD_SID_DIVERGENTE`, `AD_COBERTURA_INCOMPLETA`, `AD_DESCOBERTA_INCOMPLETA`, `AD_SEM_DC`, `AD_SEM_LOGON`, `AD_DATA_INVALIDA`, `AD_CANCELADO`, `AD_ADAPTADOR`, `AD_DESCOBERTA`, `AD_DOMINIO_NAO_RESOLVIDO`, `AD_CONSULTA_FALHOU`. Uma evidência recente (qualquer DC ou `lastLogonTimestamp`) basta para preservar; `InativoConfirmado` exige identidade exata, topologia completa, TODOS os DCs com o mesmo objectSid e maior `lastLogon` válido < limite. Enabled (bit 2 de userAccountControl) registrado à parte |
| topologia | `Get-TopologiaDominioAD` | domínio do **SID** (objectSid do domínio) na floresta e nas confianças — nunca o domínio de quem executa nem o nome da pasta; `Domain.DomainControllers` (inclui RODC; `msDS-isRODC` quando legível); PDC |
| objeto | `Read-ObjetoADPorSid` | filtro binário `(|(objectSid=…)(sIDHistory=…))`, até 5 resultados (detecta ambiguidade); PDC primeiro, no máximo 2 servidores |
| lastLogon | `Read-LastLogonDC` | `<GUID=…>` em CADA DC, com o objectSid devolvido por DC (divergência bloqueia) |
| rede | `Invoke-ComTempoLimite`, `Initialize-AdaptadorLDAP` | runspace próprio com tempo-limite rígido; LDAP Negotiate com assinatura e selagem, sem seguir referências; nada instalado, sem RSAT, sem senha armazenada, validação nunca desativada |
| orquestração | `Get-EvidenciaAtividadeAD` | sequencial; `TimeoutConsultaADSegundos`, `MaxControladoresConsultaAD`, `TempoMaximoAvaliacaoADMinutos`; progresso por DC; ESC cancela (`Test-CancelamentoSolicitado`); cache de topologia SÓ da rodada, com origem/idade/completude; a revalidação não usa cache |
| política | `Invoke-PoliticaInativos9MesesAD` | levantamento local de todos os perfis; AD consultado SÓ para perfis de domínio que passam em todas as proteções locais; decisão única `Test-ProtectedUser -Politica Inativos9MesesAD` (a mesma da revalidação); modos Avaliação / Simulação / Remoção; contadores distintos; linhas `AD9M` no log; `PoliticaInativosAD` no estado e no JSON |
| confirmação | `Confirm-PoliticaInativosAD` | lista concreta, backup, "objeto no AD NÃO será alterado", `EXCLUIR <n>` exato; sem operador, recusa |
| pós-condição | `Get-PosCondicaoPerfil` | Win32_UserProfile por SID, pasta e ProfileList ausentes; nunca sucesso com remoção parcial |

Integração com o que já existia:

- `Get-DecisaoAutorizacaoExclusao`: política `Inativos9MesesAD` exige
  `PermitirRemoverPerfisInativosAD` (trava PRÓPRIA), backup (`CriarBackupPerfil`
  ou `PerfisInativosADSemBackup` explícito → `[BACKUP]`) e tipo Domínio
  (`[ESCOPO]`), além das travas comuns (`ExcluirContasLocais`,
  `PermitirRemoverPerfilDominio`, modo, destrutivo travado).
- `Test-ProtectedUser` ganhou `-LimiteUtc` e `-EvidenciaAD`; todas as proteções
  anteriores continuam (sessão, carregado, processos, administradores diretos e
  aninhados, conta atual, perfis especiais, dependências, caminho/reparse,
  inventário incompleto, relógio).
- `Invoke-RevalidacaoImediata`: na política AD, reconsulta local E AD (limite e
  topologia novos) antes de cada remoção e depois do backup.
- `Remove-UserProfileControlled`: a política vem do PARÂMETRO durante toda a
  execução (nunca do estado global que sobrou); `[ESCOPO]` para tipo diferente
  de Domínio; as políticas por inatividade **nunca** encerram processos; backup
  obrigatório salvo `PerfisInativosADSemBackup`. A política AD nunca entra no
  ramo de remoção de conta local.
- Menu: opção 13 = política AD (`Invoke-ComProtecao { Invoke-PoliticaInativos9MesesAD -Origem 'Menu' }`),
  com nota de bloqueio/habilitação e explicação nova. CLI: `AvaliarInativosAD`,
  `RemoverPerfisInativosAD`. `Tudo`, manutenção completa, preparação e
  simulação geral não a chamam.
- Esquema/config: seis chaves novas (README 0.A), todas com padrão seguro;
  `Test-ConfigCoerencia` avisa pré-requisito ausente, remoção ligada, sem backup
  e 365 depreciada; `Show-Configuracoes` mostra as chaves (somente leitura).

**Falha encontrada pelos próprios testes (5.1):** em `Get-EvidenciaAtividadeAD`,
`$objs = if (...) { @($ev.Busca.Objetos) }` desembrulhava a lista de um
elemento; no Windows PowerShell 5.1 `[pscustomobject]` não tem `.Count`, e a
consulta nunca passava da busca do objeto — no 5.1 todo perfil ficava
`Desconhecido` (preservado: seguro, mas a política não funcionava). Corrigido
com `@(...)` por fora; casos W4.1, W4.3, W4.4 e W5.* falhavam no 5.1 e passam.

## 3. Migração, coexistência e depreciação

- A política de 365 dias continua existindo **só** pela tarefa
  `ExcluirInativos365`, agora com AVISO de depreciação no log; saiu do menu
  (a opção 13 é a política AD). Remoção prevista numa versão futura.
- Chaves antigas (`ExcluirContasLocais`, `ExcluirInativos365SemBackup`,
  `PermitirRemoverPerfilDominio`) **não** ativam a política nova (caso W5.11).
- `config.json` de exemplo: comentário `_politica_365` marcado como depreciado,
  bloco `_politica_ad_9_meses` com as seis chaves nos padrões.

## 4. Tela (Q5-05, Q5-06)

- `Get-ModeloContextoIdentidade` (pura): Domínio/autoridade (sessão WTS; conta
  local e Entra identificadas; sessão 0 = "sem sessão interativa"), Computador
  (ingresso coletado: `Win32_ComputerSystem.Domain` só quando `PartOfDomain`;
  Entra/híbrido/grupo de trabalho; "ingresso não verificado"; nunca FQDN
  deduzido do NetBIOS) e Consulta AD (não feita / completa / PARCIAL /
  indisponível / FALHOU, com idade — nunca inferida). Só exibição.
- Cabeçalho: nome à esquerda e versão à direita, títulos em caixa normal
  ("Segurança do sistema", "Manutenção e diagnóstico", "Configuração e operações
  avançadas", "Detalhes do diagnóstico"); rótulos curtos a 80 colunas; bloco
  redundante com a linha de identidade some só em telas apertadas.
- **Paginação** (`Split-TelaEmPaginas`, pura) no lugar de "role para cima":
  cabeçalho, identidade, contexto e alertas fixos em toda página; `P` avança; os
  números 0–14 valem em qualquer página. Redesenhar não consulta nada.
- Opção 7: contexto completo, resumo da política AD e o texto COMPLETO de toda
  nota abreviada do menu ("1º motivo (+N)"), com as chaves que travam a opção 13
  (`Get-ModeloMenuAtual`, fonte única da tela e dos detalhes).
- Modo silencioso inalterado (só o menu).

## 5. Gate de testes (Q5-03, Q5-04)

- `Tests\Harness.ps1`: todo relatório grava `Execucao` (`Completa`,
  `GruposDisponiveis`, `GruposSolicitados`); execução com `-Grupos` a menos é
  PARCIAL.
- `Tests\contrato-suites.json` (novo, versionado) e `Tools\Update-ContratoSuites.ps1`
  (novo): contrato gerado só a partir de execuções completas, verdes e iguais nas
  duas edições; remoção de caso exige `-PermitirRemocao -Justificativa`.
- `Tools\Test-RelatorioSuite.ps1`: `Test-ExecucaoContrato` (execução
  completa, grupos, casos ausentes/fora/duplicados, parâmetros fixos);
  `Test-DataUtcRelatorio` (ISO 8601 UTC, data existente, tipos do 5.1 e do 7);
  `Casos` precisa ser lista JSON (lista de um caso aceita). Sem contrato, todo
  relatório do gate reprova. Os negativos antigos continuam (W7.9).
- `Tools\Test-Pacote.ps1`: grupo CONTRATO (versão, suítes do gate, SHA-256 de
  cada arquivo de suíte, IDs literais de `Test-Caso` presentes no contrato).
- Reprodução das sondas do QA: relatório RevisaoRc5 reduzido a 1 PASS com
  contadores coerentes → **reprovado** ("26 de 27 caso(s) do contrato AUSENTE(S)");
  `DataUtc="isto-nao-e-data"` → reprovado; `Casos` objeto único → reprovado.

## 6. Mudanças em testes existentes (contrato novo, documentadas)

Nenhuma asserção foi afrouxada; os casos abaixo acompanham rótulos/despachos
que mudaram por decisão desta revisão:

| Suíte / caso | Antes | Agora | Motivo |
|---|---|---|---|
| Painel R5, R13; QA Q4.3; TelaAleatoria T3 | nota crítica "SEM BACKUP" da opção 13 (política 365) | nota ">9 meses" (política AD) | a 365 saiu do menu |
| Painel M13 | `'13' = 'Invoke-PoliticaInativos365'` | `'13' = 'Invoke-PoliticaInativos9MesesAD'` | opção 13 despacha a política nova |
| Painel (silencioso), QA Q4.9, AnaliseRc3 R3.17 | rótulo "13 Excluir inativos >365 dias" | "13 Perfis AD >9 meses" | idem |
| construtores de menu nas suítes | sem `-AutorizacaoAD` | com `-AutorizacaoAD` | parâmetro novo do modelo do menu |
| AnaliseRc3 R4.4 | só "Usuário da sessão" | aceita também "Sessão interativa: … Executando como" | fixture nova SessaoSistema (sessão 0) |
| AnaliseRc3 R2.* | relatórios sintéticos sem contrato | com `Execucao` e contrato sintético | o gate exige contrato |
| Fixturas-Painel | 13 cenários | 17 (AdIndisponivel, ContaLocalEmMaquinaAD, SessaoSistema, DominioDiferente) + ingresso AD em ExecucaoOutraConta/IdentidadeLonga | cenários de domínio |

## 7. Suíte nova `Tests\Invoke-TestesRevisaoRc6.ps1`

Grupos: W1 regra temporal; W2 local × AD e Enabled; W3 evidência AD pura; W4
orquestração (topologia uma vez por rodada, PDC primeiro, limite de DCs,
tempo-limite REAL do runspace, cancelamento, adaptador, parser só-leitura); W5
política integrada com ESPIÕES de mutação (Remove-CimInstance, Remove-LocalUser,
Stop-Process, comandos nativos, fallback, Registro pela sandbox); W6 tela; W7
gate. Casos por matriz mínima do pedido:

| Matriz | Casos |
|---|---|
| antes / exatamente no / depois do limite; fim de mês, fevereiro, bissexto; 9 meses ≠ 270 dias; relógio sem prova | W1.1–W1.6, W5.18 |
| local antigo/AD recente, local recente/AD antigo, ambos antigos, desabilitada recente | W2.1–W2.7 |
| maior lastLogon fora do PDC, timestamp antigo com lastLogon recente, DC indisponível/timeout/acesso negado, DNS, módulo ausente, RODC, domínio/confiança não resolvido | W3.1–W3.7, W4.2–W4.6, W5.17 |
| zero/nulo, nunca logada, objeto ausente, SID divergente, homônimos, SIDHistory, renomeada, Entra/local fora do escopo | W3.8–W3.11, W5.1 |
| atividade entre avaliação e revalidação, mudança durante o backup, evidência vencida, RDP desconectado, admin/dependência não resolvidos, carregado, reparse | W5.4–W5.9, W5.19 |
| espiões: zero mutações bloqueado/WhatIf; positivo só o perfil, nunca AD/conta local | W5.1–W5.3, W5.10–W5.13 |
| configuração antiga; menu/CLI/config/relatório; idempotência | W5.11, W5.14–W5.16 |
| UI: mesma conta, RunAs, SYSTEM, AD offline, domínio diferente, nomes longos/Unicode, 80×25/100×30/120×40, paginação, redesenho sem rede, silencioso, saída redirecionada, cor+texto, abreviações | W6.1–W6.16 |
| gate: suíte parcial coerente, DataUtc inválida, Casos objeto, Execucao, contrato, negativos antigos, gravação real do contrato | W7.1–W7.13 |

## 8. Resultados

Suítes do gate (Windows PowerShell 5.1.26100.9549 e PowerShell 7.6.6, processos
limpos, script SHA-256 `2CDC9AF07FAF180C593EB3A88EEF542ED5A36D1C1839E4825C93384527F4D5D9`;
os JSON de `Tests\Resultados` são os gerados pelo `New-Pacote`):

| Suíte | Casos | 5.1 | 7 | Execução completa |
|---|---|---|---|---|
| RevisaoRc6 (nova) | 82 | 82/82 | 82/82 | True / True |
| RevisaoRc5 | 27 | 27/27 | 27/27 | True / True |
| AnaliseRc3 | 70 | 70/70 | 70/70 | True / True |
| QA | 67 | 67/67 | 67/67 | True / True |
| Painel | 91 | 91/91 | 91/91 | True / True |
| TelaAleatoria | 18 | 18/18 | 18/18 | True / True |
| Regressao | 120 | 120/120 | 120/120 | True / True |
| Logica | 175 | 175/175 | 175/175 | True / True |
| Windows | 374 | 374/374 | 374/374 | True / True |
| Launcher | 16 | 16/16 | 16/16 | True / True |
| **Total** | | **1040** | **1040** | |

`Tools\Test-RelatorioSuite.ps1` (5.1 e 7) sobre `Tests\Resultados`: 55 arquivos, 0
problemas. `Tools\Test-Pacote.ps1 -VerificarResultados`: 239 verificações, 0 falhas
(BASELINE 7, CODIGO 1, CONFIG 4, **CONTRATO 33**, ENCODING 23, IMPORTACAO 1,
LAUNCHER 2, MUTACAO 2, PARSER 45, PUREZA 48, RESULTADOS 55, VERSAO 18).
Contrato de casos: 10 suítes, 1 040 casos (`Tests\contrato-suites.json`).

**Controle negativo** (a suíte nova contra o script e as ferramentas da rc5;
`Tests\Resultados\controle-negativo-rc5-Invoke-TestesRevisaoRc6-*.json`):
5.1 = 0 PASS / 82 FAIL; 7 = 0 PASS / 82 FAIL. A rc5 não tem a política, o contexto
de domínio nem o contrato do gate; os casos "Positivo" também dependem dessas
funções, por isso nenhum passa ali — o controle mostra que a suíte não passa
por vacuidade, não que cada caso isolado reproduza uma falha antiga.

**Falhas encontradas pelos próprios testes durante esta revisão** (corrigidas):

| Onde | Falha | Caso |
|---|---|---|
| `Get-EvidenciaAtividadeAD` | no 5.1, lista de um objeto desembrulhada e sem `.Count`: consulta AD nunca chegava aos DCs (perfil sempre preservado; política inoperante no 5.1) | W4.1, W4.3, W4.4, W5.* (5.1) |
| `Tools\Update-ContratoSuites.ps1` | `$contrato` colidia com `param([string]$Contrato)` do validador dot-sourced: o contrato era gravado como o texto "System.Collections.Specialized.OrderedDictionary" (o gate então reprovava tudo — fail-closed) | W7.12, W7.13 (falham com o código antigo; conferido) |
| `Add-LinhasDetalhes` | notas abreviadas do menu ("(+N)") sem o valor completo em lugar nenhum | W6.15 |
| `ConvertTo-ResumoEvidenciaAD` | relatório não dizia se o domínio veio da floresta ou de confiança | W5.16 (`AD.OrigemDominio`) |

Esperado × obtido da suíte nova (rc5 → rc6):

| Caso | Tipo | Verificação | rc5 (5.1 / 7) | rc6 (5.1 / 7) |
|---|---|---|---|---|
| W1.1 | Regressao | Limite = agora − 9 meses de calendário: fim de mês, fevereiro e ano bissexto | FAIL / FAIL | PASS / PASS |
| W1.2 | Regressao | Nove meses NÃO são 270 dias: uso local há 272 dias (anterior a 270 d, posterior ao limite de 9 meses) é preservado | FAIL / FAIL | PASS / PASS |
| W1.3 | Regressao | Uso local: um instante antes do limite => anterior; exatamente no limite ou depois => preserva (comparação estrita) | FAIL / FAIL | PASS / PASS |
| W1.4 | Regressao | Logon AD: maior lastLogon um instante antes do limite => InativoConfirmado; exatamente no limite ou depois => AtivoRecente | FAIL / FAIL | PASS / PASS |
| W1.5 | Regressao | Datas futuras e sem fonte: uso local futuro, sem fonte confiável e lastLogon no futuro impedem a elegibilidade | FAIL / FAIL | PASS / PASS |
| W1.6 | Regressao | Relógio sem prova: sem referência temporal vigente o limite não é calculado e o perfil é bloqueado por [RELOGIO] | FAIL / FAIL | PASS / PASS |
| W2.1 | Regressao | Local antigo + AD antigo, tudo autorizado => candidato sem motivos | FAIL / FAIL | PASS / PASS |
| W2.2 | Regressao | Local antigo + AD RECENTE => preservado [AD_RECENTE] | FAIL / FAIL | PASS / PASS |
| W2.3 | Regressao | Local RECENTE + AD antigo => preservado [LOCAL_RECENTE] | FAIL / FAIL | PASS / PASS |
| W2.4 | Regressao | Conta AD DESABILITADA com logon recente => preservada (desabilitada não é sinônimo de inativa); Enabled registrado à parte | FAIL / FAIL | PASS / PASS |
| W2.5 | Regressao | ExigirContaADDesabilitada ACRESCENTA condição: habilitada => [AD_HABILITADA]; desabilitada e inativa => candidato | FAIL / FAIL | PASS / PASS |
| W2.6 | Regressao | ExigirContaADDesabilitada NUNCA substitui as verificações de tempo: desabilitada com uso local recente continua preservada | FAIL / FAIL | PASS / PASS |
| W2.7 | Regressao | Sem evidência AD => [AD_NAO_CONSULTADO] (nunca elegível só pelo uso local) | FAIL / FAIL | PASS / PASS |
| W3.1 | Regressao | Maior lastLogon em DC diferente do PDC/primeiro: vale o MAIOR (dc3) e decide | FAIL / FAIL | PASS / PASS |
| W3.2 | Regressao | lastLogonTimestamp (replicado) antigo e lastLogon recente num DC => AtivoRecente | FAIL / FAIL | PASS / PASS |
| W3.3 | Regressao | lastLogonTimestamp recente basta para PRESERVAR mesmo com lastLogon antigo em todos os DCs | FAIL / FAIL | PASS / PASS |
| W3.4 | Regressao | DC indisponível, tempo esgotado ou acesso negado => cobertura INCOMPLETA (Desconhecido), nunca inativo | FAIL / FAIL | PASS / PASS |
| W3.5 | Regressao | DNS/descoberta falhando e domínio/trust não resolvido => Falha; descoberta incompleta => Desconhecido | FAIL / FAIL | PASS / PASS |
| W3.6 | Regressao | Adaptador LDAP ausente => Falha com diagnóstico claro (RSAT não exigido; nada instalado) | FAIL / FAIL | PASS / PASS |
| W3.7 | Regressao | RODC relevante: logon recente só no RODC => AtivoRecente; RODC sem resposta => incompleta | FAIL / FAIL | PASS / PASS |
| W3.8 | Regressao | Zero/nulo e "nunca" (0x7FFFFFFFFFFFFFFF) em todos os DCs => AD_SEM_LOGON (ausência de prova, não inatividade) | FAIL / FAIL | PASS / PASS |
| W3.9 | Regressao | Objeto ausente, SID divergente num DC, SIDHistory e homônimos (2 objetos) => Desconhecido, perfil preservado | FAIL / FAIL | PASS / PASS |
| W3.10 | Regressao | Conta RENOMEADA (sAMAccountName diferente da pasta) continua identificada pelo SID: decisão igual | FAIL / FAIL | PASS / PASS |
| W3.11 | Regressao | Escopo: perfis local, órfão e Entra ID ficam FORA da política AD ([ESCOPO]) | FAIL / FAIL | PASS / PASS |
| W3.12 | Regressao | Cancelamento pelo operador => Desconhecido [AD_CANCELADO]; data ilegível => [AD_DATA_INVALIDA] | FAIL / FAIL | PASS / PASS |
| W3.13 | Positivo | Linha de base: identidade exata, 3/3 DCs, carimbos anteriores ao limite => InativoConfirmado, cobertura completa | FAIL / FAIL | PASS / PASS |
| W3.14 | Regressao | Status agregado da consulta AD: não consultada, completa, parcial, indisponível e falha (nunca inferido) | FAIL / FAIL | PASS / PASS |
| W4.1 | Regressao | Topologia descoberta UMA vez por rodada (cache por domínio do SID, com origem e idade); sem cache => nova descoberta | FAIL / FAIL | PASS / PASS |
| W4.2 | Regressao | Busca do objeto: PDC primeiro; se falhar, UM outro DC (sem repetição ilimitada) | FAIL / FAIL | PASS / PASS |
| W4.3 | Regressao | MaxControladoresConsultaAD menor que o nº de DCs => DCs além do limite não consultados => cobertura incompleta | FAIL / FAIL | PASS / PASS |
| W4.4 | Regressao | Tempo-limite num DC => incompleta; cancelamento (ESC) => nenhum DC depois dele é consultado | FAIL / FAIL | PASS / PASS |
| W4.5 | Positivo | Tempo-limite REAL do runspace: bloco que dorme 20 s volta em poucos segundos como não concluído; bloco rápido devolve o resultado | FAIL / FAIL | PASS / PASS |
| W4.6 | Positivo | Adaptador LDAP do próprio .NET carrega nas duas edições sem instalar nada (sem consulta de rede) | FAIL / FAIL | PASS / PASS |
| W4.7 | Contrato | Parser: o adaptador só LÊ (nenhuma escrita LDAP, Remove-AD*/Disable-AD*/Set-AD*), usa assinatura+selagem e não desativa validação | FAIL / FAIL | PASS / PASS |
| W5.1 | Regressao | Menu com remoção desligada: só AVALIA; AD consultado só para o candidato local; zero mutações; contadores distintos | FAIL / FAIL | PASS / PASS |
| W5.2 | Regressao | Autorizado (Corporativo, com backup): remove SÓ o perfil aprovado (Remove-CimInstance 1x); nunca conta local, processo ou comando nativo; pós-condição confirmada | FAIL / FAIL | PASS / PASS |
| W5.3 | Regressao | WhatIf (simulação): percorre a decisão e as revalidações, mas ZERO mutações e nenhum backup real | FAIL / FAIL | PASS / PASS |
| W5.4 | Regressao | Atividade que SURGE entre o levantamento e a revalidação (logon novo num DC) interrompe o alvo: zero mutações | FAIL / FAIL | PASS / PASS |
| W5.5 | Regressao | DC que deixa de responder na revalidação interrompe o alvo (ausência de atividade não comprovada) | FAIL / FAIL | PASS / PASS |
| W5.6 | Regressao | Mudança DURANTE o backup (logon registrado): revalidação pós-backup aborta; zero mutações | FAIL / FAIL | PASS / PASS |
| W5.7 | Regressao | Evidência temporal vencida na revalidação: aborta [RELOGIO]; zero mutações | FAIL / FAIL | PASS / PASS |
| W5.8 | Regressao | Sessão RDP desconectada, perfil carregado, administrador aninhado não expandido e dependência não resolvida: bloqueados ANTES da consulta AD | FAIL / FAIL | PASS / PASS |
| W5.9 | Regressao | Caminho fora da raiz de perfis (reparse/caminho inválido) => [CAMINHO], sem consulta AD e sem mutação | FAIL / FAIL | PASS / PASS |
| W5.10 | Regressao | Bypass: executor chamado DIRETAMENTE com a política AD e a chave desligada (estado global "Manual") => aborta; tipo Local => [ESCOPO]; zero mutações | FAIL / FAIL | PASS / PASS |
| W5.11 | Regressao | Configuração ANTIGA (365 ligada + trava global + domínio) não ativa a política AD: menu só avalia, Corporativo BLOQUEADO, zero mutações | FAIL / FAIL | PASS / PASS |
| W5.12 | Regressao | Backup: sem CriarBackupPerfil e sem PerfisInativosADSemBackup => [BACKUP] bloqueia; com a chave explícita, sem backup e rotulado SEM BACKUP | FAIL / FAIL | PASS / PASS |
| W5.13 | Regressao | Processos do SID: a política NUNCA encerra processos (aborta o alvo) | FAIL / FAIL | PASS / PASS |
| W5.14 | Regressao | Idempotente: segunda execução depois da remoção não encontra o alvo e não muta nada | FAIL / FAIL | PASS / PASS |
| W5.15 | Regressao | Menu (13), CLI (tarefas) e manutenção completa concordam: 13 chama a política AD; AvaliarInativosAD só avalia; a 365 não é chamada pelo menu | FAIL / FAIL | PASS / PASS |
| W5.16 | Regressao | Relatório por alvo: SID, domínio, caminho, limite, último uso local, maior logon AD, DCs, Enabled, decisão, backup, ação e pós-condição; serializa em JSON | FAIL / FAIL | PASS / PASS |
| W5.17 | Regressao | AD inacessível para o candidato: Desconhecido (nunca "inativo"), status da consulta Indisponível, zero mutações | FAIL / FAIL | PASS / PASS |
| W5.18 | Regressao | Relógio sem prova na avaliação: nenhum limite calculado, nenhuma consulta AD, nenhum candidato | FAIL / FAIL | PASS / PASS |
| W5.19 | Regressao | Pasta do perfil é JUNCTION para fora da raiz de perfis: a verificação REAL de cadeia de reparse aborta antes da remoção; zero mutações | FAIL / FAIL | PASS / PASS |
| W6.1 | Regressao | Contexto a 120 colunas: sessão, domínio/autoridade, computador no AD (DNS coletado) e consulta AD, em linhas distintas da identidade | FAIL / FAIL | PASS / PASS |
| W6.2 | Regressao | Conta LOCAL em máquina do AD: autoridade local explícita; consulta AD completa não altera a identidade | FAIL / FAIL | PASS / PASS |
| W6.3 | Regressao | AD offline (logon em cache): identidade continua válida e a consulta AD aparece separada como indisponível | FAIL / FAIL | PASS / PASS |
| W6.4 | Regressao | SYSTEM na sessão 0: "sem sessão interativa"; nenhum usuário de outra sessão; execução NT AUTHORITY\SYSTEM | FAIL / FAIL | PASS / PASS |
| W6.5 | Regressao | Domínio da conta diferente do da máquina: PARCEIRO (sessão) x AD empresa.exemplo (máquina); consulta parcial marcada | FAIL / FAIL | PASS / PASS |
| W6.6 | Regressao | Nunca inventa FQDN: máquina no AD sem DNS coletado => "(DNS não informado)"; ingresso não verificado => dito assim | FAIL / FAIL | PASS / PASS |
| W6.7 | Regressao | Todos os cenários x 80x25 / 100x30 / 120x40: sem passar da largura, opções 0–14, identidade presente; o que não cabe é paginado | FAIL / FAIL | PASS / PASS |
| W6.8 | Regressao | Paginação em janela baixa: cabeçalho/identidade e alertas FIXOS em cada página, toda opção 0–14 em alguma página, cada página cabe | FAIL / FAIL | PASS / PASS |
| W6.9 | Regressao | Navegação: "P" avança a página no menu sem despachar opção; números valem em qualquer página | FAIL / FAIL | PASS / PASS |
| W6.10 | Regressao | Redesenho não consulta WTS, AD, TPM nem rede (guardas do adaptador AD intactas) | FAIL / FAIL | PASS / PASS |
| W6.11 | Regressao | Silencioso: só o menu (sem cabeçalho, identidade nem contexto AD); opção 13 com o rótulo novo | FAIL / FAIL | PASS / PASS |
| W6.12 | Regressao | Opção 13 descreve a política NOVA: rótulo, nota de bloqueio com motivos e explicação sobre conta AD preservada; nunca "SEM BACKUP" por padrão | FAIL / FAIL | PASS / PASS |
| W6.13 | Regressao | Nomes longos e Unicode a 80 colunas: contas inteiras (quebradas, nunca cortadas) e contexto completo nos detalhes | FAIL / FAIL | PASS / PASS |
| W6.14 | Regressao | Cor nunca é a única informação: estados de consulta AD e bloqueios têm texto equivalente; ciano só em títulos/números | FAIL / FAIL | PASS / PASS |
| W6.15 | Regressao | Abreviação do menu ("1º motivo (+N)") tem o valor COMPLETO nos detalhes da opção 7, com as chaves de configuração | FAIL / FAIL | PASS / PASS |
| W6.16 | Regressao | Saída redirecionada (Clear-Host lança "identificador inválido"): a tela principal é desenhada mesmo assim, com o contexto | FAIL / FAIL | PASS / PASS |
| W7.1 | Positivo | Controle positivo: relatório completo (27 casos, Execucao completa, DataUtc ISO UTC) passa com o contrato | FAIL / FAIL | PASS / PASS |
| W7.2 | Reproducao | Suíte reduzida a 1 PASS com contadores coerentes (sonda do QA da rc5) => REPROVADA pelo contrato (26 ausentes) | FAIL / FAIL | PASS / PASS |
| W7.3 | Reproducao | DataUtc = "isto-nao-e-data" => reprovado (sem contrato também) | FAIL / FAIL | PASS / PASS |
| W7.4 | Regressao | DataUtc inexistente (30/02), sem fuso (sem Z) e com deslocamento (-03:00) => reprovados; com Z => aceito | FAIL / FAIL | PASS / PASS |
| W7.5 | Reproducao | "Casos" como objeto único (não lista) => reprovado; lista de UM caso legítima => aceita | FAIL / FAIL | PASS / PASS |
| W7.6 | Regressao | Execução filtrada (Completa=false) ou sem marcação Execucao => reprovada no gate | FAIL / FAIL | PASS / PASS |
| W7.7 | Regressao | Não confia só em "Completa=true": caso extra, caso trocado e duplicado (por nome) são reprovados pelo contrato | FAIL / FAIL | PASS / PASS |
| W7.8 | Regressao | Parâmetros fixos da execução (Extras, ex.: sementes da tela aleatória) conferidos contra o contrato | FAIL / FAIL | PASS / PASS |
| W7.9 | Positivo | Negativos antigos continuam reprovados junto com o contrato: FAIL oculto, contador nulo, edição e hash incorretos | FAIL / FAIL | PASS / PASS |
| W7.10 | Regressao | Pasta do gate SEM contrato => todo relatório do gate reprova (fail-closed) | FAIL / FAIL | PASS / PASS |
| W7.11 | Contrato | Harness grava Execucao (Completa + grupos); Test-Pacote confere o contrato (existência, versão, SHA-256 das suítes, IDs literais); CLI do gate usa o contrato por padrão | FAIL / FAIL | PASS / PASS |
| W7.12 | Reproducao | Update-ContratoSuites (processo real) grava um contrato JSON LEGÍVEL num pacote fictício: 10 suítes, casos, SHA-256 dos arquivos e versão | FAIL / FAIL | PASS / PASS |
| W7.13 | Contrato | Parser: quem dot-sourcia o validador não atribui variável com o nome de um parâmetro dele (tipado [string]; nomes sem distinção de caixa) | FAIL / FAIL | PASS / PASS |

**Capturas novas** (`Tests\Transcricoes`, versão rc6, dados fictícios): conhost
(Windows PowerShell 5.1) em 80×25, 100×30, 120×40, 80×30 e 120×30 (todos os
cenários), 80×20, 80×14 (paginação), 40×30, 79×30 e 99×30 (cenários de domínio),
redimensionamento real, temas emulados Claro/LegadoVGA/AltoContrasteEmulado e
detalhes da opção 7 (100×48): 145 transcrições do buffer real, `galeria.html`,
`contraste-temas.json`; imagens PNG de 7 cenários. Windows Terminal: esquema
padrão escuro, "One Half Light" e `NO_COLOR` (4 + 4 + 1 imagens). As
transcrições da rc4 foram substituídas (continuam no ZIP da rc5).

## 9. Limites (NÃO TESTADO) e riscos residuais

- **Sem laboratório AD:** os blocos que falam com o DC (`Get-TopologiaDominioAD`,
  `Read-ObjetoADPorSid`, `Read-LastLogonDC`) nunca foram executados contra um
  controlador real — a falha do 5.1 descrita na seção 2 mostra por que isso
  importa. Descoberta por confiança, `msDS-isRODC`, formato real de
  `userAccountControl`/`lastLogon` devolvidos pelo LDAP, permissões de leitura de
  `sIDHistory`, comportamento com RODC sem a senha em cache e latência real:
  seção **S**. **Nenhuma homologação é declarada.**
- Janela residual não atômica entre a última revalidação e a remoção (segundos).
- DC inalcançável faz TODOS os perfis daquele domínio ficarem preservados
  (fail-closed); em florestas grandes, `MaxControladoresConsultaAD` e o teto de
  tempo podem impedir qualquer remoção — é intencional.
- A consulta usa as credenciais do processo: executado como SYSTEM, é a conta do
  computador; como conta local, a consulta falha (preserva).
- `Assert-CaminhoPerfil` (ProfileList) é simulado na suíte nova; a validação
  real de ProfileList continua coberta pelas suítes Windows/Regressão.
- Capturas novas são desta máquina (conhost/Windows Terminal) com dados
  fictícios; Alto Contraste do Windows, console herdado e fontes raster continuam
  pendentes (P7–P9, Q9).
- PSScriptAnalyzer não foi executado (não instalado). Sem assinatura Authenticode.

## 10. Arquivos

Novos: `CHANGELOG-v7.4.0-rc6.md`, `Tests\Invoke-TestesRevisaoRc6.ps1`,
`Tests\contrato-suites.json`, `Tools\Update-ContratoSuites.ps1`,
`Tests\baseline-funcoes-v7.4.0-rc5.txt`,
`Tests\Resultados\controle-negativo-rc5-Invoke-TestesRevisaoRc6-{ps51,ps7}.json`,
os relatórios do gate da suíte nova e as transcrições/imagens novas.
Alterados: `Manutencao-Windows.ps1`, `Manutencao-Windows.bat` (versão),
`Config\config.json` (versão, chaves novas, 365 depreciada), `README.md`,
`Tests\TESTES-MANUAIS.md` (seção S), `Tests\Harness.ps1` (Execucao, guardas do
adaptador AD), `Tests\Fixturas-Painel.ps1` (cenários de domínio), as suítes da
seção 6, `Tools\Test-RelatorioSuite.ps1`, `Tools\Test-Pacote.ps1` (grupo CONTRATO),
os relatórios de `Tests\Resultados` e `SHA256SUMS.txt`.
