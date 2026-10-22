# CHANGELOG — v7.8.0 → v7.9.0 (seleção de perfis SEM BACKUP, orçamento do AD, snapshot destacado, README, medição)

> **NÃO homologada em Windows real nem em Active Directory real.** Tudo abaixo foi
> verificado com parser, dublês e espiões (AD, perfis, contas, processos, Registro,
> relógio e rede FICTÍCIOS). Nenhum DC foi consultado, nenhum perfil ou conta real
> foi removido, nada foi enviado para fora. O roteiro do que falta está em
> `Tests/TESTES-MANUAIS.md`, seção **Z** (NÃO TESTADO).

Base: `Manutencao-Windows-v7.8.0.zip` (SHA-256
`FD82B2865D1B0A816BF9799BF0E13F4016DA02B06E0459AC986370EE791DE152`; código
combinado `747EE3BEC55B0A22015E02FDD109F55A8B87ABE70252CD000C6629FC3CCBC608`). A
fonte modular da 7.8.0 foi conferida antes de qualquer mudança: o `.psm1`
regenerado dela é byte a byte o do ZIP (`889F7E6C…1F74`), e entrada, `.bat` e
`config.json` são idênticos.

## 0. Pedido × entrega × evidência

| Pedido | Entrega | Evidência (Tests\Invoke-TestesRevisao790.ps1 salvo indicação) |
|---|---|---|
| R1 regra: local ≥ 364 dias, OU ≥ 270 dias com conta comprovadamente fora do AD | `Get-DecisaoSelecaoSemBackup` (pura), contexto `SemBackupSelecao` de `Get-DecisaoPoliticaPerfil`; datas exatas em UTC, `-le` contra `AgoraUtc.AddDays(-364/-270)` | S1.1–S1.5 (269/270/363,999/364 e ±1 ms), S1.13 |
| R1 semântica: ramo 364 não depende do AD mas mantém proteções; 270 exige fora do AD; desabilitada = presente | ordem da decisão: relógio → proteção comprovada → data futura/sem prova → abaixo de 270 → 270–363 presente → proteção indeterminada → ramo | S1.3, S1.4, S1.6, S1.7, S2.1–S2.3 |
| R1 presença no AD tipada, separada de atividade/Enabled/privilégio | `21-Presenca-AD.ps1`: `Get-AvaliacaoPresencaAD` (pura) com Presente, AusenteComprovado, LocalConfirmada, NaoConsultado, Indeterminado, Erro, Timeout; fonte, cobertura, idade e código | S1.8–S1.10, R2.5–R2.8 |
| R1 ausência só com prova (domínio do SID, busca completa e recente, sIDHistory, floresta de 1 domínio) | `Get-EvidenciaPresencaAD` (leitura, PDC primeiro, ≤ 2 DCs, orçamento da rodada, cache da rodada); prova > 15 min = Indeterminado | S1.9 (12 casos que não podem virar "fora do AD"), S2.2 |
| R1 inventário reconciliado; órfãs/inconsistências visíveis e bloqueadas; conta sem perfil fora | `22-Inventario-Perfis.ps1`: `Merge-InventarioPerfis` (pura) × `Read-ProfileListRegistro` × `Read-PastasPerfisRaiz` | S2.8, S2.9 |
| R1 omitir administradores e serviços comprovados (com contagem); indeterminado visível; nome não é prova | `Get-CategoriaOmissaoSelecao` (ADMIN, AD_PRIVILEGIADA, PROTEGIDO_CONFIG / DEPENDENCIA, SERVICO / INTERNA, RID, ESPECIAL); `[NOME]` NÃO omite | S2.5, S2.6 |
| R1 perfil carregado/sessão/processo bloqueia seleção e remoção; nunca encerrar processo | proteções de sempre + `[PROCESSO]`/`[PROCESSO_INDET]` (uma enumeração por avaliação, `Get-MapaProcessosPorSid`); a regra nunca encerra processos | S2.7, S4.12 |
| R1 seletor: colunas, `[x]`/`[ ]`/`[bloq]`, todos, intervalos, filtros, páginas, seleção por SID+caminho, contagem fora da página | `23-Selecao-SemBackup.ps1`: `New-ModeloSelecao`, `Set-ItemSelecao`, `Set-SelecaoTodos`, `Reset-SelecaoAutomatica`, `Expand-ComandoSelecao`, `Add-LinhasSeletorSemBackup` (puras) e `Show-SeletorSemBackup` | S3.1–S3.7, S6.1–S6.3 |
| R1 reconsulta invalida e desmarca; nunca remarca o que o operador desmarcou | `Merge-SelecaoReconsulta` (pura), tecla `U` | S3.6 |
| R1 plano final + "SEM BACKUP" + `EXCLUIR n` exato; cancelar sem efeito; pré-seleção nunca executa | `Confirm-SelecaoSemBackup`, `Invoke-SelecaoSemBackup` (sem operador: só avaliação) | S4.1–S4.7, S4.15 |
| R1 revalidação por alvo sem cache; divergência aborta sem outra regra | `Invoke-RevalidacaoImediata` ramo `SemBackupSelecao` (critério confirmado `-Ramo` obrigatório) | S4.8–S4.11, R2.9 |
| R1 executor aplica a política (chamada direta/atalho não burla); só o perfil; conta preservada | `Remove-UserProfileControlled -Politica SemBackupSelecao`; `Assert-OperationAllowed -Operacao Conta` recusa nesta regra | S4.4, S4.8, S4.12, S5.2 |
| R1 submenu 5 e opção 13 no mesmo fluxo; AD9Meses não remove pelo menu | 13 e item 3 da 5 → `Invoke-SelecaoSemBackup`; itens 4/5 da 7.8 saíram (mensagem) | S4.13; RevisaoRc6 W5.15 |
| R1 consentimento próprio, versionado, desligado por padrão; permissões antigas não valem | `PermitirSelecaoSemBackup` + `VersaoRegraSelecaoSemBackup=1` ([TRAVA]/[CONSENTIMENTO]); item 18 das Configurações | M1–M7 |
| R1 CLI/RMM preservado | tarefas inalteradas; nenhuma tarefa nova | M6, Regressao (T), RevisaoRc6 W5.15 |
| R1 OperationId, seleção inicial/final, pós-condição, simulação à parte | sessões em `$Script:Estado.SelecoesSemBackup`; operação `SelecaoSemBackup`; `SELECAO-RESULTADO` no log | S4.4, S4.14, S5.1, S5.5 |
| R2 timeout de cada etapa ≤ saldo; `>=`; mínimo para iniciar; sem +5 s; resposta tardia descartada; avaliação, presença e revalidação | `Get-TimeoutEtapaAD`, `Get-EtapaAD`, `Test-RespostaADForaDoPrazo`; invólucros sem +5 s; limites de cancelamento declarados | R2.1–R2.10; sonda do QA `seguranca-orcamento-ad-v780.ps1` nos dois motores |
| R3 snapshot profundamente destacado, canônico, protegido; legados da mesma fonte; publicações à parte | `Copy-ObjetoProfundo`, `ConvertTo-TextoCanonicoSnapshot`, `Get-HashTextoSnapshot`, `Get-SnapshotFechado`, `ConvertTo-ObjetoRelatorioJson` | R3.1–R3.7, S5.6; sonda do QA `relatorio-snapshot-sonda-v780.ps1` |
| R4 tabela ativa do README conferida com o contrato | seção 5 do README: `-RelatorioHtml`, tarefas da 7.5, ressalva de `-DiasInatividade` | R4.1–R4.5 |
| Relatório: inventário → omitidos → bloqueados → elegíveis → pré-seleção → escolha final → resultado por alvo; backup dispensado explícito | seção `Selecao` do snapshot/JSON, linha no console, seção HTML (`ConvertTo-SecaoHtmlSelecao`) | S5.1–S5.5, S5.7 (telemetria mascarada) |
| Tela 80/100/120, ASCII/NO_COLOR, nomes longos, opções 0–14 | seletor com uma célula por segmento; rótulo da 13 "Perfis SEM BACKUP — seleção" (27 caracteres, mais curto que o da 7.8); critério escrito por extenso ("364 dias ou mais": o "≥" viraria ">" no ASCII) | S6.1–S6.9; Painel, QA, TelaAleatoria |
| Benchmark 10/100/600/1000 | `Tools\Measure-Desempenho.ps1` | seção 9 |
| A15 gate nos dois motores sobre o bundle final | `Tools\New-Pacote.ps1` | seção 8 |

## 1. Seleção de perfis SEM BACKUP (R1)

### 1.1 Regra e decisão

- `ElegivelSemBackup = evidência local confiável E proteções comprovadas E
  (UltimoUsoLocalUtc <= AgoraUtc - 364 dias OU (UltimoUsoLocalUtc <= AgoraUtc -
  270 dias E ForaADComprovado))`; `PreSelecionado = ElegivelSemBackup` (com o
  consentimento). Implementada UMA vez, pura, em `Get-DecisaoSelecaoSemBackup`,
  acessada pela entrada pública de sempre: `Get-DecisaoPoliticaPerfil
  -Contexto SemBackupSelecao`. O contexto padrão (`Politicas`) é o da 7.8.
- Ordem: relógio não vigente ⇒ indeterminado `[RELOGIO]`; proteção COMPROVADA
  ⇒ bloqueado; uso futuro/sem prova/sentinela ⇒ indeterminado; uso local abaixo
  de 270 dias ⇒ preservado `[ABAIXO_LIMITE]`; 270–363 dias com a conta
  PRESENTE no AD (inclusive desabilitada) ⇒ preservado `[AD_PRESENTE]`; proteção
  indeterminada (privilégio no AD não verificado, sessões, processos…) ⇒
  indeterminado; ramo satisfeito ⇒ `Autorizado` (ou `NaoAutorizado`, sem
  consentimento); 270–363 sem ausência comprovada ⇒ indeterminado
  `[AD_AUSENCIA_NAO_COMPROVADA]`.
- Dias exibidos = duração TRUNCADA (363,99999 nunca aparece como 364 — achado
  do caso S1.5: o arredondamento da primeira versão mostrava 364 num perfil do
  ramo de 270).
- Ação: só `RemoverPerfil`; `Backup = Nenhum`; versão da regra = 1.

### 1.2 Presença no AD (`21-Presenca-AD.ps1`)

Dimensão própria, separada de atividade (lastLogon), `Enabled` e privilégio.
`Get-AvaliacaoPresencaAD` (pura) devolve Estado, `ForaAD` (só
`AusenteComprovado` e `LocalConfirmada`), Código, Motivo, Fonte, Cobertura,
domínio, servidor, idade da prova. Ausência comprovada exige: domínio do PRÓPRIO
SID resolvido; busca por objectSid E sIDHistory bem-sucedida e sem objetos;
descoberta completa; floresta de domínio único; prova com até 15 min.
sIDHistory, ambiguidade, domínio divergente, cobertura parcial, floresta
multidomínio, prova antiga, domínio não resolvido, falha da busca, Entra ID,
conta Microsoft e identidade desconhecida NUNCA viram "fora do AD". Conta local
só com o SID da própria máquina (`LocalConfirmada`, origem registrada).
`Get-EvidenciaPresencaAD` (leitura, PDC primeiro, no máximo 2 DCs, orçamento da
rodada) compartilha topologia e busca com o privilégio na MESMA rodada (uma
busca por SID); a revalidação chama sem cache.

### 1.3 Inventário e proteções (`22-Inventario-Perfis.ps1`, `23-Selecao-SemBackup.ps1`)

- `Merge-InventarioPerfis` (pura) reconcilia Win32_UserProfile, ProfileList
  (`Read-ProfileListRegistro`, leitura) e as pastas da raiz
  (`Read-PastasPerfisRaiz`); chave `SID|caminho canônico`. Pasta órfã, registro
  sem perfil, caminho divergente, SID/caminho duplicado, chave `.bak`, junction
  e caminho fora da raiz ficam VISÍVEIS e bloqueados (`[INVENTARIO_*]`,
  `[CAMINHO]`, `[CAMINHO_REPARSE]`); fonte incompleta ⇒ nada elegível. Contas
  sem perfil não entram (são de outro fluxo).
- Omitidos (contados por categoria): administradores (`[ADMIN]`,
  `[AD_PRIVILEGIADA]`, `[PROTEGIDO_CONFIG]`), serviços (`[DEPENDENCIA]`,
  `[SERVICO]`) e sistema (`[INTERNA]`, `[RID]`, `[ESPECIAL]`). `[NOME]` (nome
  reservado) NÃO omite: nome não prova classificação. Classificação
  indeterminada fica visível e bloqueada.
- Processos: uma enumeração por avaliação (`Get-MapaProcessosPorSid`, novo ponto
  de mutação revisado — `GetOwnerSid`, leitura): `[PROCESSO]` bloqueia,
  `[PROCESSO_INDET]` deixa indeterminado. Nenhum processo é encerrado.

### 1.4 Seletor, confirmação e execução

- Tela: critério completo e "SEM BACKUP" no topo; contagens (listados,
  elegíveis, selecionados, bloqueados, omitidos por categoria, estado do AD);
  tabela (≥ 100 colunas: Sel · Perfil/autoridade · Dias · Último uso/fonte · AD
  · Motivo, uma célula por segmento; < 100: duas linhas por perfil); nomes nunca
  cortados; páginas com blocos inteiros; "N selecionado(s), M fora desta
  página".
- Comandos: números/intervalos, `T`, `N`, `R`, `F`, `P`/`A`, `D n`, `U`
  (reconsulta: o que ficou bloqueado é desmarcado com motivo; o desmarcado pelo
  operador nunca volta sozinho), `C`, `X`.
- Plano final: um bloco por alvo (SID, caminho, critério), quantidade, "SEM
  BACKUP", o que NÃO acontece; confirmação exata `EXCLUIR <n>`; identidade/
  caminho mudou ⇒ replanejar (até 3 vezes); sem operador ⇒ só avaliação.
- Executor: `Remove-UserProfileControlled -Politica SemBackupSelecao` — a regra
  nunca vira outra (mesmo com `-Decisao` de outra regra), exige o critério
  confirmado, revalida tudo SEM cache (presença e privilégio no AD inclusive),
  remove só o perfil, PRESERVA a conta local, nunca encerra processo;
  `Assert-OperationAllowed -Operacao Conta` recusa nesta regra. Pós-condição por
  alvo (com "conta local preservada"); OperationId da execução; linha
  `SELECAO-RESULTADO` por alvo no log. Simulação: o mesmo fluxo, nada alterado,
  contadores simulados à parte.

### 1.5 Migração e consentimento

- Chaves novas: `PermitirSelecaoSemBackup` (bool, `false`) e
  `VersaoRegraSelecaoSemBackup` (int 0..1, `0`), ambas DESTRUTIVAS (zeradas na
  configuração degradada). Autoriza só com `true` E versão = 1 (versão ≠ ⇒
  `[CONSENTIMENTO]`, com aviso na validação), mais `ExcluirContasLocais`,
  `VersaoConfig=2` e, para domínio, `PermitirRemoverPerfilDominio`. Identidade
  local NÃO exige `PermitirRemoverContaLocal` (a conta não é removida).
  `PermitirPoliticaLocal365`/`AD9Meses` não concedem nada aqui.
- Configurações: item 18 (critério na tela, confirmação `SEM BACKUP`, só na
  sessão).
- Menu: 13 e item 3 da opção 5 → seleção. Itens 4 (Local >365) e 5 (todas) do
  submenu da 7.8 saíram — podiam remover SEM backup um perfil que o seletor
  bloqueia (ex.: AD >9 meses com 10 dias de uso local); digitá-los mostra a
  mudança. Tarefas de CLI/RMM INALTERADAS (contrato da 7.5): `AvaliarPerfisInativos`,
  `RemoverPerfisLocal180/AD9Meses/Local365` e as legadas.

## 2. Orçamento do AD (R2)

- `Get-TimeoutEtapaAD` (pura): tempo-limite de cada etapa = mínimo entre o
  configurado e o saldo do prazo monotônico (segundos inteiros para baixo); saldo
  abaixo de 1 s ⇒ a etapa não começa. `Get-EtapaAD` confere prazo (`>=`) e ESC
  antes; `Test-RespostaADForaDoPrazo` descarta a resposta que chega depois.
- Atividade, privilégio, presença e revalidação: antes da topologia, de cada
  busca, de cada leitura de DC (ou do lote paralelo) e dos tokenGroups; conferência
  final antes de decidir. Invólucros (`Read-ObjetoADPorSid`, `Read-LastLogonDC`,
  `Read-GruposTokenAD`, `Read-LastLogonDCLote`) repassam o tempo da etapa SEM +5 s.
- Limite declarado (no código e aqui): LDAP é síncrono — o prazo/ESC interrompe
  ENTRE etapas; uma etapa iniciada dura no máximo o seu tempo-limite (o executor
  espera no mínimo 1 s).
- A sonda do QA (`seguranca-orcamento-ad-v780.ps1`) contra a 7.9: saldo de 1 s ⇒
  topologia com 1 s, `AD_PRAZO_ESGOTADO`/atividade não-inativa, nenhuma etapa
  depois — nos dois motores.

## 3. Snapshot destacado (R3)

- `Close-SnapshotExecucao` monta o snapshot, faz a cópia PROFUNDA
  (`Copy-ObjetoProfundo`: datas ISO 8601 nos dois motores, TimeSpan, enum, Guid
  em texto; dicionários, listas e objetos copiados recursivamente), guarda o texto
  canônico e o SHA-256. `Get-SnapshotFechado` confere o hash (snapshot adulterado ⇒
  erro, nenhum artefato) e devolve uma cópia. Esquema 3.
- JSON: todos os campos legados vêm do snapshot (`ConvertTo-ObjetoRelatorioJson`,
  pura): `Metricas` de `Contadores`, `Modulos` de `ModulosStatus`, contexto,
  execução, políticas; `Selecao` só quando houve seleção. Publicações (JSON,
  HTML) continuam à parte.
- Sonda do QA (`relatorio-snapshot-sonda-v780.ps1`) contra a 7.9: mutação depois
  do fechamento não altera o snapshot; JSON legado = 1, `PC-ANTES`; nos dois
  motores.

## 4. README (R4)

Seção 5 (tabela ativa): `-RelatorioHtml` (faltava); `-Tarefas` com as tarefas da
7.5 e as legadas identificadas; `-DiasInatividade` com a ressalva (legado; períodos
fixos; ≠ 180 bloqueia a Local >180 dias `[MIGRACAO]`). Conferida pelos casos
R4.1–R4.5 contra o contrato do script (parâmetros, ValidateSet, ValidateRange,
`Get-TarefasValidas`) por SIGNIFICADO e SEÇÃO. Seções históricas mantidas.

## 5. Relatório e tela

- Snapshot/JSON `Selecao` (uma entrada por sessão): regra, versão, critério,
  referência UTC e limites, natureza, autorização, consulta AD, inventário,
  contadores, pré-seleção, escolha final, confirmação, OperationId (execução e
  avaliação), omitidos e alvos (SID, caminho, tipo, autoridade, inventário,
  estado, ramo, dias, último uso/fonte, presença, pré-seleção/escolha, motivos,
  revalidação, ação, backup "Nenhum (regra)", pós-condição).
- Console: uma linha por sessão ("Seleção sem backup (regra v1) [OP] …: listados,
  omitidos, elegíveis, pré-selecionados, escolhidos — confirmação"; "SEM BACKUP ·
  só o perfil local · removidos, simulados, abortados, falhas").
- HTML: seção "Seleção de perfis SEM BACKUP" com fatos, tabela de reconciliação e
  tabela por alvo; "Backup: dispensado pela regra"; tudo escapado; CSP inalterada.
- Totais: alvo da seleção nunca conta como "conta local removida".
- Telemetria (opt-in): a seção nova sai mascarada pela máscara estrutural da 7.8
  (caso S5.7).
- Painel: Local >180 dias · Seleção 364/270d · AD >9m/Local >365 (só CLI/RMM);
  resumo da última avaliação = a mais recente entre políticas e seleção. Opção 13:
  "Perfis SEM BACKUP — seleção". Explicação da 13 atualizada.

## 6. Compatibilidade

`Tools\Compare-Contrato.ps1` 7.8.0 → 7.9.0: **0 quebras**; parâmetros 14 → 14,
códigos de saída 11 → 11, tarefas 21 → 21, chaves 65 → 67 (as duas acima).
Exportações: as mesmas 9 funções. Interativo: a opção 13 e o submenu 5 mudaram de
fluxo por requisito (R1); CLI/RMM inalterado.

## 7. Paridade com a 7.8.0 e mudanças em testes existentes

- `Tests\impressao-funcoes-v7.8.0.json` (357 funções) e
  `Tests\baseline-funcoes-v7.8.0.txt`: toda função da 7.8.0 existe; as 34 com
  texto diferente estão declaradas, uma a uma e com o motivo, em
  `Tests\Alteracoes-Declaradas.ps1` (lista '7.9.0'); 47 funções novas. Casos
  Revisao790 V1/V2.
- Testes antigos alterados por decisão desta versão, cada um com `# 7.9 —` no
  próprio caso: rótulo/despacho/nota da 13 e do submenu (Revisao750 A8.2/A8.5,
  RevisaoRc8 Z1.9, RevisaoRc7 Y1.6/Y1.7/Y2.2, RevisaoRc6 W5.15/W6.11/W6.12/W6.16,
  QA Q4.3/Q4.9, AnaliseRc3 R3.17, Painel R5/R13/R15/M13/W3, TelaAleatoria T3);
  painel de políticas (Revisao780 A11.1); snapshot como cópia (Revisao780 A12.1:
  "fechado uma vez" = mesmo texto canônico e mesmo hash); versão/arquivos/esquema
  do pacote (Revisao780 A13.1/A13.2/A13.4) e pureza da seção HTML nova (A13.6);
  Revisao780 Q2.1 passa a neutralizar os SHA-256 do corpo (como já fazia com os
  pseudônimos): o hash do código da 7.9 contém "…42DC26…" e casava com a
  identidade proibida "dc2" sem nenhum vazamento.
  Nenhum caso removido; nenhuma verificação afrouxada — o rótulo crítico ">9
  meses" da 13 virou "Perfis SEM BACKUP — seleção" (inteiro, "SEM BACKUP" nunca
  partido).

## 8. Resultados

Ambiente: Windows 11 Pro for Workstations (10.0.26300), Windows PowerShell
5.1.26100.9549 e PowerShell 7.6.6; Pester 3.4.0 (o que acompanha o Windows).
Todas as suítes rodaram SEM `NO_COLOR`.

**Fonte modular (Tests\Resultados):** 17 suítes × 2 edições, **1 408 casos por
edição, 0 falhas** (2 816 no relatório consolidado NUnit/JUnit). Por suíte (casos):
Revisao790 99 · Revisao780 65 · Revisao770 21 · Revisao760 57 · Revisao750 79 ·
RevisaoRc8 29 · RevisaoRc7 18 · RevisaoRc6 82 · RevisaoRc5 27 · QA 67 ·
AnaliseRc3 70 · Painel 91 · TelaAleatoria 18 · Regressao 120 · Logica 175 ·
Windows 374 · Launcher 16. Contrato de casos atualizado (`Tests\contrato-suites.json`:
17 suítes, 1 408 casos; +99 novos, nenhum removido). `Tools\Test-Pacote.ps1
-VerificarResultados`: 503 verificações (7.6.6) e 435 (5.1), **0 falhas**.

**Controle negativo:** `Tests\Invoke-TestesRevisao790.ps1 -ScriptPath <7.8.0>` →
96 de 99 casos FALHAM nas duas edições
(`Tests\Resultados\controle-negativo-780-Invoke-TestesRevisao790-{ps51,ps7}.json`);
os 3 que passam são contratos que já valiam na 7.8 (valores de `-Modo`/`-Interface`
no README, exportações, codificação).

**Sondas do QA da 7.8.0** (`Documents\Codex\…\outputs\QA-v7.8.0`) contra a 7.9 nos dois
motores: orçamento do AD (R2) e snapshot (R3) — ver seções 2 e 3.

**Pacote (gate sobre o módulo EMPACOTADO, `Tools\New-Pacote.ps1`):** o `.psm1`
empacotado reúne 25 arquivos de origem (999 KB, SHA-256
`79DDFFFC1DE07DF9FEB8914A1AD48D864CC93D894DA378B753B4BB58BC6BFAF5`), conferido contra a
fonte; no pacote montado: 17 suítes × 2 edições, **1 408 casos por edição, 0
falhas** (2 816 no consolidado); `Test-Pacote` 289 verificações (estrutura), 645
(manifesto), 428 (resultados) e 784 na cópia REEXTRAÍDA do ZIP, todas sem falha.
ZIP com 178 arquivos (~1,55 MB; 7.8.0: 166 arquivos, 1,37 MB), sem assinatura
digital. `New-Pacote` completo: ~34 min. O SHA-256 do ZIP entregue está na resposta
da entrega (o ZIP contém este arquivo, então o hash não pode estar nele).

## 9. Medições (`Tools\Measure-Desempenho.ps1`)

Só o que foi medido, nesta máquina, com alvos FICTÍCIOS (AD, perfis, contas e
processos simulados, respostas instantâneas — custo LOCAL do processo, não de
rede): mediana de 5 execuções, depois de 1 execução de aquecimento; dispersão
(mín./máx./desvio) e memória aproximada (heap gerenciado) nos JSON de
`Tests\Medidas\`. Reproduzir:

```powershell
pwsh -File .\Tools\Measure-Desempenho.ps1 -ArquivoResultado medidas-ps7.json
powershell.exe -File .\Tools\Measure-Desempenho.ps1 -ArquivoResultado medidas-ps51.json
```

Código final (`medidas-v7.9.0-ps7.json`, `medidas-v7.9.0-ps51.json`), mediana em ms:

| Alvos | Edição | Inventário | Avaliação completa | Modelo¹ | Tela (1º desenho) | Redesenho² | Relatório³ | JSON | HTML |
|---|---|---|---|---|---|---|---|---|---|
| 10 | 7.6.6 | 2,5 | 32,5 | 2,4 | 29,6 | 9,9 | 133,9 | 33 KB | 28 KB |
| 100 | 7.6.6 | 19,5 | 268,3 | 12,8 | 266,3 | 8,6 | 413,6 | 265 KB | 181 KB |
| 600 | 7.6.6 | 38,2 | 583,0 | 38,1 | 593,6 | 9,2 | 1 572,5 | 1 551 KB | 1 032 KB |
| 1000 | 7.6.6 | 61,8 | 957,6 | 71,9 | 1 022,8 | 11,7 | 2 644,5 | 2 579 KB | 1 712 KB |
| 10 | 5.1.26100 | 5,5 | 67,4 | 6,9 | 93,2 | 23,3 | 276,8 | 64 KB | 28 KB |
| 100 | 5.1.26100 | 35,0 | 366,3 | 16,2 | 662,0 | 23,0 | 1 397,8 | 515 KB | 181 KB |
| 600 | 5.1.26100 | 209,2 | 2 248,3 | 128,5 | 3 930,8 | 36,0 | 7 926,0 | 3 020 KB | 1 032 KB |
| 1000 | 5.1.26100 | 366,8 | 3 926,9 | 238,4 | 6 637,2 | 44,4 | 13 119,9 | 5 024 KB | 1 712 KB |

¹ modelo novo + marcar o intervalo "1-N" + desmarcar todos + reconsulta.
² o mesmo modelo depois de marcar um item — o custo de cada tecla.
³ fechamento do snapshot (cópia profunda + texto canônico + SHA-256) + JSON + HTML.

**Otimizações com benefício medido** (7.6.6, mesmo cenário; antes =
`Tests\Medidas\medidas-v7.9.0-antes-otimizacao-ps7.json`):

| Alvos | Modelo antes → depois | Tela antes → redesenho depois |
|---|---|---|
| 100 | 119,9 → 12,8 ms | 274,5 → 8,6 ms |
| 600 | 1 079,3 → 38,1 ms | 1 440,2 → 9,2 ms |
| 1000 | 3 335,3 → 71,9 ms | 2 631,9 → 11,7 ms |

- `Set-ItemSelecao`: o número é a posição (acesso direto, conferido) em vez de
  uma varredura da lista por número; `Merge-SelecaoReconsulta`: conjunto das
  chaves novas em vez de uma varredura por chave (N×N).
- `Add-LinhasSeletorSemBackup`: a altura de cada perfil sai só da quebra de texto,
  memorizada no modelo por largura (`CacheTextos`); os segmentos são montados só
  para a página exibida. O 1º desenho continua proporcional ao número de perfis
  (1,0 s com 1000 no 7; 6,6 s no 5.1, onde a quebra de texto é mais lenta) — é o
  que cada tecla custava antes da memória.
- Busca do objeto no AD compartilhada na rodada (presença + privilégio + atividade):
  uma busca por SID (caso S2.4); a revalidação nunca usa esse cache.
- Paralelismo: inalterado (lastLogon em lote, da 7.6); nada novo em paralelo.

**JSON grande:** com 1000 alvos (7.6.6, compactado por campo), `Selecao` ≈ 1,1 MB
(detalhe por alvo) e `HistoricoPoliticas` ≈ 0,7 MB (o resumo de cada alvo de cada
avaliação — a trilha); o restante é pequeno. A duplicação foi MEDIDA e mantida:
reduzir exige migrar consumidores do JSON (pendente, seção 10). No 5.1 o JSON é ~2×
maior (indentação do `ConvertTo-Json` da edição). Não medido: tempo de rede real,
tempo das operações de manutenção (não mudaram), memória do processo inteiro.

## 10. Limites (NÃO TESTADO) e observações

- **Nada foi homologado em Windows/AD reais.** Seção Z de `Tests/TESTES-MANUAIS.md`
  (Z0–Z13): seletor no conhost/Windows Terminal (temas, NO_COLOR, ASCII, teclado),
  inventário com pastas/ProfileList reais, omissões reais, ramos 364/270 com
  contas reais de laboratório, ausência não comprovada (DC inacessível, floresta
  multidomínio, sIDHistory), conta local × conta Microsoft, revalidação com logon
  real, orçamento do AD com rede lenta, relatório HTML em navegadores e impressão,
  simulação, CLI inalterado e pacote assinado.
- **Presença por LDAP**: a busca usa o mesmo adaptador da 7.6 (objectSid e
  sIDHistory, assinatura + selagem). Floresta com MAIS de um domínio nunca
  comprova ausência (sIDHistory pode estar em outro domínio): nesses ambientes o
  ramo de 270 dias só vale para contas LOCAIS — decisão conservadora, documentada.
- **Cancelamento**: LDAP síncrono — o prazo/ESC age entre etapas (seção 2).
- **"Último uso"** é o do perfil (LastUseTime/LastLogon do SAM, auxiliares só
  tornam a data mais recente): não é logon interativo confirmado; serviços que
  carregam o hive deixam a data mais recente (erro seguro).
- **Escopo do menu × CLI**: a remoção sem backup pelo MENU é só a seleção. As
  tarefas `RemoverPerfisAD9Meses` e `RemoverPerfisLocal365` continuam com a
  semântica da 7.5 (a AD >9 meses independe do uso local) por contrato de
  CLI/RMM; quem quiser o critério novo na automação precisa de uma tarefa nova e
  versionada (não criada nesta versão, para não mudar automações em silêncio).
- **Conta local preservada**: depois da remoção do perfil a conta local pode
  entrar de novo (perfil novo). É o comportamento pedido ("remove perfis
  locais, não contas"); removê-la continua sendo da regra Local >365 dias.
- **Telemetria**: inalterada (opt-in, prazo curto, segredo fora do log); a seção
  nova sai mascarada pela máscara estrutural da 7.8 (caso S5.7, sem envio).
- **Texto pré-existente (cosmético)**: quando o prazo interrompe a consulta de
  privilégio, o CÓDIGO é o certo (`AD_PRAZO_ESGOTADO`, nada liberado), mas o motivo
  começa por "adaptador LDAP indisponível (não consultado: …)" — redação herdada da
  7.8 (`Get-PrivilegioContaAD`); não corrigida nesta entrega para não mudar o código
  depois do gate final. Próxima rodada.
- **Desempenho**: medido só com AD/perfis SIMULADOS (seção 9); o tempo de rede
  real não foi medido. Duplicação "último plano × histórico" no JSON: medida
  (seção 9) e mantida — o campo `PoliticasPerfis` (último plano, legado) tem
  consumidores; reduzir exige migração versionada.

## 11. Arquivos

- Novos: `Modulo/ManutencaoWindows/Privado/21-Presenca-AD.ps1`,
  `22-Inventario-Perfis.ps1`, `23-Selecao-SemBackup.ps1` (carregados pelo `.psm1`
  e listados no manifesto; no pacote, regiões do `.psm1` empacotado);
  `Tests/Invoke-TestesRevisao790.ps1`; `Tests/baseline-funcoes-v7.8.0.txt`;
  `Tests/impressao-funcoes-v7.8.0.json`; `Tests/Medidas/*.json`;
  `Tools/Measure-Desempenho.ps1`; `CHANGELOG-v7.9.0.md`.
- Alterados: entrada (`.NOTES`), `.bat`, manifesto e `.psm1`, `Privado/01`, `02`,
  `05`, `09`, `10`, `10b`, `10c`, `13`, `14`, `18`, `20`; `Config/config.json` (só
  as chaves novas, o comentário `_selecao_sem_backup` e a versão — editado byte a
  byte), `Config/config.schema.json` (regenerado); `README.md`;
  `Tests/TESTES-MANUAIS.md` (seção Z); `Tests/Alteracoes-Declaradas.ps1`;
  `Tests/contrato-suites.json`; suítes antigas citadas na seção 7;
  `Tools/Test-RelatorioSuite.ps1` (Revisao790 no gate); `Tools/pontos-de-mutacao.json`
  (1 ponto novo revisado: `Get-MapaProcessosPorSid|Invoke-CimMethod`, leitura).
