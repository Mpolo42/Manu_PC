# CHANGELOG — v7.4.0-rc8 → v7.5.0 (políticas de perfis por decisão única)

> **VERSÃO NÃO homologada em Windows real nem em Active Directory real.**
> Verificado com parser, testes com dependências simuladas (espiões de backup,
> remoção local e escrita no AD; perfis, contas, DCs e relógio FICTÍCIOS) e
> renderização real do console. **Nenhuma consulta a um DC, restauração de
> backup ou remoção real foi feita**; esses itens estão marcados NÃO TESTADO e
> têm roteiro na seção V de `Tests/TESTES-MANUAIS.md`. Nada destrutivo foi
> executado no computador de desenvolvimento. Sem assinatura digital.

Base: `Manutencao-Windows-v7.4.0-rc8.zip` (SHA-256
`DDDD5237566015E5B8517512585B43D825BF1F4D074F70DEE7C15F5A9A6CEDF4`; script
`9C3402EA840819DF23F2A0D515DD41A16C7185B2A3F1E5BF28059B053CD3A586`), preservado.
Relatório de aceite por regra: `RELATORIO-ACEITE-v7.5.0.md`.

**Nota sobre a especificação.** O texto recebido começava truncado (em
"senão: preservar"). A precedência foi reconstruída a partir da matriz de aceite
e é a implementada:

```
se uso local > 365 dias:  Local365  (sem backup)
senão se logon no AD > 9 meses: AD9Meses (sem backup)
senão se uso local > 180 dias:  Local180 (backup verificado)
senão: preservar
```

## 1. Regras

| Regra | Condição (estrita, "mais de") | Backup | Autorização (tudo `false` por padrão) | Tarefa | Menu |
|---|---|---|---|---|---|
| **Local365** | último uso local comprovado há mais de 365 dias | **nenhum** | `PermitirPoliticaLocal365` | `RemoverPerfisLocal365` | 5 → 4 |
| **AD9Meses** | maior `lastLogon` em TODOS os DCs do domínio do SID anterior a agora − 9 meses de calendário (UTC), independente do uso local | **nenhum**; a conta no AD é preservada | `PermitirPoliticaAD9Meses` + `PermitirRemoverPerfilDominio` | `RemoverPerfisAD9Meses` | 5 → 3 (atalho 13) |
| **Local180** | último uso local comprovado há mais de 180 dias (período FIXO) | **obrigatório e verificado** (`DestinoBackup`) | `PermitirPoliticaLocal180` | `RemoverPerfisLocal180` | 5 → 2 |

Comum a todas: `VersaoConfig=2`, `ExcluirContasLocais=true`; identidade LOCAL
exige também `PermitirRemoverContaLocal` (a conta e o perfil são removidos
juntos, e o plano mostra as duas ações); Entra ID continua preservado
(`[ENTRA]`/`[ENTRA_PRIVILEGIO_INDET]`). Avaliar (`AvaliarPerfisInativos`,
menu 5 → 1) não exige nada e nunca copia nem remove.

- **Precedência sem fallback:** a regra efetiva é UMA por SID. Satisfeita e não
  autorizada ⇒ estado `NaoAutorizado` (bloqueio explícito, com o motivo); o
  alvo NÃO cai numa regra inferior. O escopo da opção só filtra (`ForaDoEscopo`
  com `[REGRA_EFETIVA]`) — nunca muda a regra nem o backup.
- **AD indisponível ≠ AD inativo:** falha, cobertura incompleta, SID
  divergente, dado ilegível ou futuro ⇒ a AD9Meses não se aplica (o perfil
  segue para a Local180 só com a prova local, ou é preservado).
- **Sem histórico local ≠ inativo:** sem fonte confiável, nenhuma regra local.
- Proteções sempre bloqueiam, em qualquer regra: sessão (ativa/desconectada),
  perfil carregado, processos do SID, administradores (diretos/aninhados) e
  grupos privilegiados locais, privilégio no AD (seção 4), contas internas,
  RIDs 500–504, perfis especiais, conta em execução, dependências (serviços,
  tarefas), `SidsProtegidosAdicionais`, identidade não verificável.
  Protegido definitivo ⇒ `Bloqueado`; indeterminado ⇒ `Indeterminado`.
- **Contas locais sem perfil:** só Local365, com `LastLogon` confiável; nunca
  backup fictício nem pasta inventada; sem `LastLogon` ⇒ preservada.
- **Nada no AD é alterado:** nenhuma escrita LDAP, nenhum cmdlet AD de
  alteração (verificado pelo parser em todo o script, caso A2.13).

## 2. Decisão única

`Get-DecisaoPoliticaPerfil` (PURA): entradas = evidência (tipo, uso local, AD,
proteções, sem perfil), referência temporal, permissões das três regras e
escopo; saída = `Regra`, `Estado` (Autorizado, NaoAutorizado, Bloqueado,
Indeterminado, ForaDoEscopo, Preservado), `Backup` (Obrigatorio, Nenhum,
NaoSeAplica), `Acoes` (BackupVerificado, RemoverContaLocal, RemoverPerfil),
`AcoesPermitidas`, `Motivos`, `Datas` (local, AD, limite, agora) e
`Explicacao` (diz quando a classificação veio do AD). É usada no menu, na
seleção, na auditoria, na simulação, na CLI/corporativo, na confirmação, no
executor e na revalidação — `Get-AvaliacaoPerfis` monta o plano e
`Invoke-PoliticasPerfis` orquestra avaliar/remover.

- Menu sem autorização ⇒ só avaliação (tabela com o motivo do bloqueio).
- Automação sem autorização ⇒ `BLOQUEADO`, nada removido.
- Abertura da ferramenta e manutenção completa: só avaliação (nunca Remover).
- Interativo: tabela única com seleção → PLANO (um bloco por SID, ações,
  backup da regra, totais com/sem backup) → `EXCLUIR <n>`.
- Executor chamado diretamente com a política antiga (`Manual`, `Inativos365`,
  `Inativos9MesesAD`) recalcula a regra efetiva: divergência ⇒ `[REPLANEJAR]`.

## 3. Evidências

**Uso local** (`Get-UltimoUsoPerfil` → `Get-AvaliacaoUsoLocal`, pura):
confiáveis — `Win32_UserProfile.LastUseTime` (o serviço de perfis grava ao
carregar/descarregar; agentes que carregam o hive o renovam: o erro é sempre
para MAIS recente, o lado seguro) e, para conta local, `LastLogon` do SAM.
Auxiliares — `NTUSER.DAT` e carimbo da pasta: só tornam a data MAIS recente,
nunca provam inatividade. Não usado — log de Segurança (4624/4634): rotacionado
e limpável; ausência de evento não prova ausência de logon. Data futura
(além de agora + 5 min) ⇒ inconsistência, nenhuma regra.

**AD** (`Get-EvidenciaAtividadeAD` → `Get-AvaliacaoAtividadeAD`, pura): objeto
pelo SID EXATO (SID encontrado só em `sIDHistory` ou homônimos ⇒ identidade
ambígua, preserva), TODOS os DCs do domínio do SID (RODCs incluídos e
marcados), `lastLogon` MÁXIMO entre eles;
`lastLogonTimestamp` sozinho não basta; conta desabilitada não é inativa por
isso; limite = agora − 9 meses de CALENDÁRIO em UTC (31/03 → 30/06; 30/11/2028
→ 29/02/2028; 9 meses ≠ 270 dias). Três dimensões separadas (defeito b da rc8):
`Cobertura` (Completa/Parcial/Nenhuma — quantos DCs responderam), `DadosValidos`
(identidade e datas legíveis) e `Atividade` (Recente/Inativa/Desconhecida).

## 4. Privilégio no AD (defeito a da rc8)

A rc8 tratava `adminCount` ausente ou 0 como prova de "sem privilégio": uma
conta recém-promovida (o SDProp ainda não rodou) ou em grupo aninhado podia
passar. Agora (`Get-AvaliacaoPrivilegioAD`, pura, e `Read-GruposTokenAD`,
leitura LDAP de escopo Base):

- `tokenGroups` do objeto (associação TRANSITIVA calculada pelo DC) + o
  `primaryGroupID` (fora do `tokenGroups` em alguns cenários);
- grupos protegidos por SID: do domínio (512, 516, 520, 521, 526), da raiz da
  floresta (498, 518, 519, 527) e BUILTIN (544, 548–552, 578), mais os
  `SidsProtegidosAdicionais` da configuração;
- `adminCount=1` continua VETO; ausente/0 não prova nada;
- `$false` (sem privilégio) só com leitura completa, SID conferido e floresta
  de domínio único verificada; floresta com vários domínios, raiz desconhecida,
  erro de leitura ou SID divergente ⇒ INDETERMINADO (preserva).

## 5. Contraste (defeito c da rc8)

A captura da rc8 no Windows Terminal "One Half Light" mostrava amarelo
`#E4C07A` sobre `#FAFAFA` ≈ 1,66:1. Agora `Get-MapaCores` valida cada cor
contra a paleta efetiva (WCAG, alvo 4,5:1) e usa a cor PADRÃO do tema quando
não atinge; `TemaCores` = `Auto` (padrão: paleta lida do conhost por
`GetConsoleScreenBufferInfoEx`, só leitura; sem paleta verificável — Windows
Terminal, VS Code — o Auto fica SEM cores), `Claro`, `Escuro` (válidas em
TODAS as paletas conhecidas do modo) e `SemCores`; `NO_COLOR` vence. O
terminal nunca é alterado (nenhum `SetConsole*`, cor de `RawUI` ou sequência
ANSI — verificado pelo parser). O estado continua nos marcadores textuais
(`[HABILITADA]`, `[BLOQUEADO]`, `SEM BACKUP` …). Configurações, item 13, troca
o modo na sessão. **Mudança visível:** no Windows Terminal o padrão passa a ser
sem cores; quem quiser cores escolhe `Claro` ou `Escuro` conforme o esquema.

## 6. Configuração versionada e migração

`VersaoConfig` (2). Arquivo sem a chave = formato anterior (1): diagnóstico,
limpeza e avaliação funcionam, mas TODAS as regras de exclusão ficam
`[MIGRACAO]` — configuração antiga não é consentimento.

| Chave antiga | Na 7.5 |
|---|---|
| `ExcluirInativos365SemBackup` | LEGADA, não autoriza nada → `PermitirPoliticaLocal365` |
| `PermitirRemoverPerfisInativosAD` | LEGADA → `PermitirPoliticaAD9Meses` |
| `CriarBackupPerfil` | LEGADA: o backup é o da regra (Local180 sempre; as outras nunca) |
| `PerfisInativosADSemBackup` | LEGADA; `false` (pedia backup) BLOQUEIA a AD9Meses `[MIGRACAO]` até ser removida |
| `DiasInatividade` (arquivo ou `-DiasInatividade`) | LEGADA; ≠ 180 BLOQUEIA a Local180 `[MIGRACAO]` (o período é fixo) |

`Config\config.schema.json`: JSON Schema (draft-07) gerado do esquema do script por
`Tools\Export-EsquemaConfig.ps1`; `Tools\Test-Pacote.ps1` recusa o pacote se divergir. O
`config.json` entregue valida contra ele (`Test-Json`); o da rc8 também (as chaves legadas
são só `deprecated` — quem as bloqueia é a migração do script).

Chaves novas: `PermitirPoliticaLocal180`, `PermitirPoliticaAD9Meses`,
`PermitirPoliticaLocal365`, `PermitirRemoverContaLocal`,
`SidsProtegidosAdicionais` (lista de SIDs; inválido ⇒ erro), `TemaCores`.
Tarefas legadas continuam aceitas com a semântica 7.5 registrada no log:
`ExcluirInativos365` = `RemoverPerfisLocal365`, `RemoverPerfisInativosAD` =
`RemoverPerfisAD9Meses`, `AvaliarInativosAD` = avaliação da AD9Meses.
`ExclusaoUsuarios` continua recusada (código 7).

## 7. Execução

- **Revalidação** (`Invoke-RevalidacaoImediata -Regra`) antes da primeira
  mutação e de novo depois do backup: proteções (sessão, processos, carregado,
  privilégio local e no AD reconsultado sem cache) e a regra efetiva (idade
  local e AD). Regra diferente da confirmada ⇒ `[REPLANEJAR]`: o alvo é
  cancelado; uma remoção com backup nunca vira sem backup.
- **Backup da Local180** (`Backup-UserProfile -Regra`): destino validado
  (`Test-BackupDestino`: fora do perfil de origem e de outros perfis, de
  `%SystemRoot%`, `%TEMP%` e caches limpos pela ferramenta; destino que é
  link/junção recusado; escrita testada; espaço livre CONHECIDO e ≥ 110% da
  origem; tamanho da origem EXATO — desconhecido ⇒ bloqueia, antes seguia "com
  risco"); arquivos só na nuvem (Offline, RecallOnOpen, RecallOnDataAccess) ou
  EFS ⇒ bloqueia antes de copiar; cópia `robocopy /E /XJ /COPY:DAT` para
  `<destino>.parcial`; verificação origem × cópia (caminho, tamanho e data de
  cada arquivo; SHA-256 dos divergentes, ou de todos com
  `VerificarIntegridadeBackupPorHash`); publicação com o nome final e manifesto
  `<destino>.manifesto.json`, cujo SHA-256 vai para o log.
  Falha em qualquer etapa ⇒ pasta `.parcial` (não é backup) e NENHUMA remoção.
  Limites declarados no manifesto: ACLs/proprietário não copiados; ADS copiados
  e não verificados; junções/links não seguidos; restauração só testada em
  laboratório (NÃO TESTADO aqui).
- **Remoção:** `Assert-OperationAllowed` antes do backup e antes de cada
  mutação; perfil por `Win32_UserProfile.Delete()`; conta local primeiro e
  confirmada ausente antes de tocar no perfil; processos só são encerrados na
  Local180, com `ForcarEncerramentoProcessos` e `ENCERRAR` digitado — AD9Meses e
  Local365 nunca encerram processos.
- **Pós-condição** (`Get-PosCondicaoPerfil -VerificarConta`): conta,
  `Win32_UserProfile`, pasta e `ProfileList` ausentes; senão FALHA/PARCIAL.
- **WhatIf:** nenhuma cópia, remoção, escrita no AD ou no Registro — o plano é
  mostrado e cada alvo fica `Simulado`.

## 8. Tela 7.5

- Título "Manutenção Windows 7.5" (versão completa à direita); identidade e
  domínio em linhas distintas; IP extra e notas curtas dizem onde ver o resto
  (`(+N: ver 7)`, nunca `(+N)` solto); caminho do log na opção 7.
- Resumo das políticas na tela principal: as três regras com o backup de cada
  uma ("Sem backup" nunca some, em nenhum tamanho), precedência, modo
  ("avaliação / exclusão bloqueada" ou quais estão habilitadas) e a última
  avaliação.
- Opção 5 = submenu das políticas (avaliar; remover por regra; remover todas
  as autorizadas), cada item com `[SOMENTE LEITURA]`/`[BLOQUEADO] só avalia: …`/
  `[HABILITADA]`; 0–14 mantidos; atalho 13 = item 3.
- Tabela de candidatos agrupada por estado, uma entrada por SID, motivo
  completo; ≥100 colunas: conta, último local, último AD, política, backup,
  estado; 80 colunas: datas e SID na linha seguinte. "AD não consultado" nunca
  vira "0 inativos". Totais mistos com/sem backup.
- Paginação `[Página x/y]` com navegação e saída; o plano paginado mantém o
  título em todas as páginas.
- Renderização pura (redesenho não consulta Windows/AD — verificado por
  espiões e pelo detector de pureza).

## 9. Correções encontradas durante a rodada

- `Split-TextoPainel`: pontuação colada a um rótulo indivisível (">9 meses",
  "SEM BACKUP", "[…]") ganhava um espaço — "(regra AD >9 meses )". Corrigido;
  caso A8.11.
- `Confirm-UserDeletion`: com várias páginas o paginador limpava a tela antes
  da 1ª e o título impresso antes sumia. O título agora vai para o paginador;
  plano de uma página mostra o título inteiro mesmo quebrado. Caso A8.12.
- Texto do AD inativo: "… e lastLogonTimestamp ausente anteriores ao limite"
  virou "…, anterior ao limite … (lastLogonTimestamp ausente)".
- Testes: auditoria dos dublês (parâmetros que o produto passa × parâmetros que o dublê declara, pelo parser) achou UM dublê estrito desatualizado pela 7.5 (Regressao A3, acima); os demais dublês estritos com parâmetro ausente são idênticos aos da rc8 e nunca são alcançados (nenhum erro de ligação na saída das suítes); dublês não estritos recebem parâmetros novos em `args`, sem efeito.
- Ferramentas de captura: `Tests\Show-FixturasPainel.ps1` redefinia
  `Get-RazaoContraste` e `Read-PaletaConsole` do produto depois de importá-lo
  (nomes próprios agora).

## 10. Mudanças em testes existentes (contrato novo, documentadas no código com "# 7.5 —")

| Suíte | Casos | Motivo |
|---|---|---|
| RevisaoRc8 | Z1.1–Z1.3, Z1.5–Z1.9, Z2.7–Z2.10, Z3.1, Z3.2 | chaves das regras; backup pela regra (não por `CriarBackupPerfil`); `adminCount` ausente ⇒ indeterminado; consulta AD pelo plano; `(+N: ver 7)` |
| RevisaoRc7 | Y1.1, Y1.6, Y1.7, Y1.13, Y2.2 | título 7.5, resumo das políticas, opção 5 |
| RevisaoRc6 | W1.6, W2.3, W2.6, W5.1, W5.2, W5.6–W5.8, W5.12, W5.17, W6.11, W6.12, W6.14–W6.16 | AD9Meses independente do uso local; `PermitirPoliticaAD9Meses`; privilégio verificado nos cenários; perfil carregado bloqueia; `[REPLANEJAR]` |
| RevisaoRc5 | V1.8, V1.9 | período da Local180 fixo (item 1 só informa); fluxo único simulado |
| AnaliseRc3 | R3.17, R4.1 (+ mock de `Read-PaletaConsole` na inicialização) | título/linhas 7.5; a inicialização lê a paleta |
| QA | Q1.23, Q4.9 | chave da regra |
| Regressao | F1.8, F1.11, F1.15–F1.17, D7, A3 | Local180 com destino de backup; seleção + `EXCLUIR <n>`; executor recebe a regra; config entregue v2 sem chaves legadas; A3: o dublê da revalidação não aceitava `-Regra` e o executor falhava ANTES do backup — o caso passava sem exercitá-lo; agora autoriza a Local180 e exige no log o backup simulado |
| Logica | casos de 365/Manual e executor | uso padrão 200 dias na Manual (400 é Local365 pela precedência); `PermitirPoliticaLocal365`; automação sem autorização = BLOQUEADO |
| Painel | despacho da opção 5; R6, W3 | submenu |
| TelaAleatoria | — | `PermitirPoliticaLocal365` |
| Windows (Invoke-Tests) | elegibilidade da Local180 | chaves novas, uso 200 dias |
| Harness | — | `Read-GruposTokenAD` e `Read-PaletaConsole` guardadas (exigem simulação) |

Nenhum assert foi afrouxado para passar: onde o comportamento mudou por
requisito, o caso passou a verificar o comportamento novo e o comentário no
código cita a regra.

## 11. Suíte nova `Tests\Invoke-TestesRevisao750.ps1` (79 casos)

A1 matriz de aceite e bordas (22) · A2 fluxo e executor com espiões (14) ·
A3 privilégio no AD (9) · A4 cobertura (3) · A5 configuração e migração (7) ·
A6 backup verificado (7) · A7 contraste (5) · A8 tela (12).

## 12. Resultados

Suítes do gate (Windows PowerShell 5.1.26100.9549 e PowerShell 7.6.6, processos
limpos, SEM `NO_COLOR` no ambiente; script SHA-256
`14453718CB27F38629A24A91422C6A64AD6A9E61C8B88B69B3EF7583C876F1F1`, launcher
`DB17288C42DDBC37002F6DDF209E766DF6AB6248834DDA6B6DEC4F6C6B9506EA`; os JSON de
`Tests\Resultados` são os regerados pelo `New-Pacote`):

| Suíte | Casos | 5.1 | 7 |
|---|---|---|---|
| Revisao750 (nova) | 79 | 79/79 | 79/79 |
| RevisaoRc8 | 29 | 29/29 | 29/29 |
| RevisaoRc7 | 18 | 18/18 | 18/18 |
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
| **Total** | | **1166** | **1166** |

Contrato de casos: 13 suítes, 1 166 casos (+79 da Revisao750; nenhum caso
removido ou renomeado nas 12 suítes anteriores). `Tools\Test-Pacote.ps1
-VerificarResultados`: 310 verificações, 0 falhas (CONFIG 8: chaves legadas fora
do `config.json`, chaves que armam exclusão desligadas, `VersaoConfig` padrão =
máximo, `config.schema.json` em sincronia). `Tools\Compare-Contrato.ps1` rc8 →
7.5.0: só acréscimos — 4 tarefas (`AvaliarPerfisInativos`, `RemoverPerfisLocal180`,
`RemoverPerfisAD9Meses`, `RemoverPerfisLocal365`) e 7 chaves (`VersaoConfig`,
`PermitirRemoverContaLocal`, `PermitirPolitica*` ×3, `SidsProtegidosAdicionais`,
`TemaCores`); parâmetros (13) e códigos de saída (10) inalterados.

**Controle negativo** (a suíte nova contra o script da rc8;
`Tests\Resultados\controle-negativo-rc8-Invoke-TestesRevisao750-*.json`): 5.1 =
2 PASS / 77 FAIL; 7 = 2 PASS / 77 FAIL. Os 47 casos "Reproducao" falham todos na
rc8; passam lá só A2.13 (contrato: a rc8 também não escrevia no AD) e A8.3
(regressão: as telas da rc8 já cabiam em 80×24). A8.12 foi conferido também
contra uma cópia da 7.5 com o defeito do título reintroduzido (falha: 3 páginas
sem título). Tabela caso a caso: `RELATORIO-ACEITE-v7.5.0.md`.

**Capturas** (`Tests\Transcricoes\v7.5.0`, dados fictícios, `Tests\Invoke-CapturaTelas750.ps1`):
102 transcrições do buffer real — 90 no conhost (tela principal com todos os cenários em 80×25, 100×30 e 120×40; submenu das políticas bloqueado e habilitado; seleção e plano, páginas 1 e 2; fundo claro emulado com o adaptador anterior × Auto × Claro; modo Escuro; NO_COLOR; redimensionamento real 120×40 → 80×25 → 100×30), menor contraste medido 5,09:1 e nenhum par abaixo de 4,5:1; 12 no Windows Terminal (One Half Light: adaptador anterior, Auto, Claro, seleção, NO_COLOR; Campbell: Auto e Escuro) — 19 imagens PNG, `galeria.html` e `contraste-temas.json` (com o SHA-256 do script capturado).

## 13. Limites (NÃO TESTADO)

- **Integração com AD real** (DCs, `tokenGroups`, `primaryGroupID`, floresta,
  RODC, replicação de `lastLogon`) — roteiro V1–V4 em `Tests/TESTES-MANUAIS.md`.
- **Restauração** de um backup da Local180 (e EFS/ADS/ACL/nuvem/links reais) — V5.
- **Exclusão real** de perfil e conta (as três regras, lote misto, WhatIf em
  máquina real) — V6–V8. Só em laboratório/VM descartável com contas fictícias.
- Florestas com vários domínios: privilégio fica indeterminado (preserva) — por
  desenho, não há verificação entre domínios.
- Paleta do Windows Terminal/VS Code não é legível: Auto = sem cores.
- Sem assinatura Authenticode; PSScriptAnalyzer não executado.

## 14. Arquivos

Novos: `CHANGELOG-v7.5.0.md`, `RELATORIO-ACEITE-v7.5.0.md`, `Config\config.schema.json`,
`Tools\Export-EsquemaConfig.ps1`,
`Tests\Invoke-TestesRevisao750.ps1`, `Tests\Invoke-CapturaTelas750.ps1`,
`Tests\baseline-funcoes-v7.4.0-rc8.txt`, `Tests\Transcricoes\v7.5.0\`,
`Tests\Resultados\controle-negativo-rc8-Invoke-TestesRevisao750-{ps51,ps7}.json`
e relatórios do gate da suíte nova. Alterados: `Manutencao-Windows.ps1`,
`Manutencao-Windows.bat` (ajuda), `Config\config.json` (VersaoConfig 2, chaves
novas, sem legadas), `README.md`, `Tests\TESTES-MANUAIS.md` (seção V),
`Tests\Harness.ps1`, `Tests\Show-FixturasPainel.ps1`,
`Tests\Invoke-CapturaWindowsTerminal.ps1`, as suítes da seção 10,
`Tools\Test-RelatorioSuite.ps1` (suíte nova no gate), `Tools\Test-Pacote.ps1`
(chaves legadas e chaves que armam exclusão), `Tools\pontos-de-mutacao.json`
(pontos novos do backup, revisados), `Tests\contrato-suites.json`, relatórios
de `Tests\Resultados` e `SHA256SUMS.txt`.
