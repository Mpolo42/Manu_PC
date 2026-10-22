# CHANGELOG — v7.4.0-rc7 → v7.4.0-rc8 (backup por política, administradores, IP na tela)

> **REVISÃO CANDIDATA — NÃO homologada em Windows real nem em Active Directory
> real.** Verificado com parser, testes com dependências simuladas (espiões de
> mutação, AD, perfis e rede FICTÍCIOS) e renderização real do console. Nada
> destrutivo foi executado no computador de desenvolvimento. Sem assinatura digital.

Base: `Manutencao-Windows-v7.4.0-rc7.zip` (SHA-256
`3CBFCA89E8D7A0128ACDF32999097B7C28154486A6E79609741029A5D1F17BF2`; script
`52DB3E6956C36564D314D48B5A4624532E18A66FAE0AB82B154A2774A1E897FC`), preservado.

## 1. Decisões do solicitante (28/09/2026)

| Pergunta | rc7 | Decisão | rc8 |
|---|---|---|---|
| Perfis com mais de 180 dias sem uso (opção 5, `DiasInatividade`) | assistido; backup só se `CriarBackupPerfil=true` (padrão desligado) — na prática, **sem** backup | assistido, **backup obrigatório** | a exclusão assistida SÓ remove com backup verificado; sem `CriarBackupPerfil=true` + `DestinoBackup` a opção 5 fica BLOQUEADA (`[BACKUP]`); não há chave que dispense |
| Perfis de contas AD inativas há mais de 9 meses | backup **obrigatório** (sem backup só com `PerfisInativosADSemBackup=true`) | **sem backup por padrão** | `PerfisInativosADSemBackup` nasce `true`: a política AD nunca copia o perfil, mesmo com `CriarBackupPerfil=true` (ligado para a opção 5). `false` volta a exigir backup. A conta no AD continua preservada |
| Qualquer usuário inativo há mais de 365 dias | sem backup, só pela tarefa corporativa `ExcluirInativos365` (depreciada) | manter | inalterado |

A exclusão continua **nunca automática** fora das tarefas/opções explícitas e
exige, em todas as políticas, as travas de sempre (`ExcluirContasLocais`,
permissões de domínio/Entra, política própria) — todas desligadas por padrão.

## 2. Pasta e chave de registro

Pergunta: "está sendo excluída tanto a chave de registro quanto a pasta?" — **sim**,
e o sucesso só é declarado quando as duas somem:

1. remoção pelo mecanismo oficial `Win32_UserProfile.Delete()` (`Remove-CimInstance`),
   que apaga a pasta do perfil E a chave `HKLM\...\ProfileList\<SID>`;
2. se o mecanismo oficial falhar, fallback controlado apaga a pasta (sem seguir
   junctions);
3. `Remove-OrphanProfileRegistry` apaga a chave `ProfileList` que tenha sobrado —
   só quando o SID e o `ProfileImagePath` conferem e a pasta já não existe;
4. verificação final: registro do perfil (Win32_UserProfile), pasta e chave
   ProfileList ausentes; qualquer resíduo => FALHA/PARCIAL no log e no relatório.

Contas LOCAIS (opção 5 e política 365) têm a conta removida antes e confirmada por
SID; a política AD nunca remove conta (nem local nem no AD). Casos Z4.1–Z4.3.

## 3. Administradores e privilegiados nunca removidos

| Proteção | rc7 | rc8 |
|---|---|---|
| grupo local Administradores (direto e aninhado, inclusive grupos de domínio como Domain Admins) | `[ADMIN]`; enumeração falha => `[ADMIN_INDET]` bloqueia tudo | igual |
| outros grupos LOCAIS com privilégio administrativo: Power Users (547), Operadores de contas (548), de servidor (549), de impressão (550), de backup (551), Administradores do Hyper-V (578) | **não verificados** | membro direto ou aninhado => `[ADMIN]`; grupo existente e ilegível => `[ADMIN_INDET]`; grupo inexistente na edição => ignorado |
| conta de DOMÍNIO com privilégio no AD que não está no grupo local (Enterprise/Schema Admins, Administrators do domínio, operadores...) | **não verificada** | `adminCount=1` lido no AD (somente leitura) => `[AD_PRIVILEGIADA]` em TODAS as políticas; sem prova (AD inacessível, SIDHistory, homônimos, objeto ausente, adminCount ilegível) => `[AD_PRIVILEGIO_INDET]` — perfil preservado |
| RID 500–504, contas internas, conta em execução, nomes protegidos | protegidos | igual |

Na política AD o `adminCount` vem da mesma busca do objeto; nas políticas Manual e
365 a consulta (`Get-PrivilegioContaAD`: PDC primeiro, no máximo 2 servidores,
tempo-limite, sem RSAT) só é feita para o perfil de domínio que nada mais bloqueia,
e é REFEITA sem cache na revalidação imediatamente antes da remoção.

Limites: `adminCount` é o marcador do AdminSDHolder; privilégio delegado por grupos
personalizados do AD que não esteja no grupo local de administradores não é
detectável por ele. Papéis do Microsoft Entra ID (ex.: Administrador Global) não são
verificáveis localmente — a remoção de perfis Entra continua desligada por padrão
(`PermitirRemoverPerfilEntraID=false`).

## 4. IP da máquina na tela

- 2ª linha: `Windows 11 | PC-EXEMPLO | IP 192.168.0.10 | Administrador`; vários
  endereços => `IP 192.168.0.10 (+1)`; só APIPA => `IP 169.254.x.x (APIPA)` em amarelo;
  nenhuma interface => `IP não disponível`.
- Detalhes da opção 7: todos os endereços com interface e "gateway padrão".
- Coleta local pela API .NET (`NetworkInterface`), sem enviar pacotes: na
  inicialização e na opção 7. Redesenhar a tela não lê a rede.
- No nível mais compacto (cabeçalho numa linha só, janelas muito baixas) o IP sai
  para caber; continua nos detalhes.

## 5. Mudanças em testes existentes (contrato novo, documentadas)

| Suíte / caso | Antes | Agora | Motivo |
|---|---|---|---|
| Regressao F1.8; Logica "linha de base"; Windows "candidato quando destravado" e "180,01/181 dias É elegível"; QA Q1.23; RevisaoRc5 V4.1–V4.3 | exclusão assistida elegível sem backup | com `CriarBackupPerfil=true` no cenário | 180 dias com backup obrigatório |
| Regressao F1.7; Logica "domínio na 365 COM permissão" | domínio elegível só com a permissão | e com o privilégio no AD verificado como ausente | administradores do domínio nunca removidos |
| Regressao D4 | toda chave destrutiva nasce `false` | idem, exceto `PerfisInativosADSemBackup` (única exceção, verificada: a chave que arma a política AD e a trava global continuam `false`) | AD sem backup por padrão |
| RevisaoRc7 Y1.2, Y1.13, Y2.3; AnaliseRc3 R4.1 | 2ª linha sem IP | com `IP …` | IP na tela |
| RevisaoRc5 V2.1 | coleta do ambiente sem IP | IP simulado | coleta nova |
| Harness | — | leitura de IP com padrão FICTÍCIO (192.0.2.10) que registra `Rede:IP`; `Get-PrivilegioContaAD` guardada (exige simulação) | isolamento |

Nomes de dois casos sem Id mudaram (Logica, Windows) para descrever o requisito
novo; o contrato de casos registra a troca com justificativa.

## 6. Suíte nova `Tests\Invoke-TestesRevisaoRc8.ps1`

Z1 backup (9), Z2 administradores (11), Z3 IP (6), Z4 pasta e chave (3).

## 7. Resultados

Suítes do gate (Windows PowerShell 5.1.26100.9549 e PowerShell 7.6.6, processos
limpos, script SHA-256 `9C3402EA840819DF23F2A0D515DD41A16C7185B2A3F1E5BF28059B053CD3A586`; os JSON de `Tests\Resultados` são os gerados pelo
`New-Pacote`):

| Suíte | Casos | 5.1 | 7 |
|---|---|---|---|
| RevisaoRc8 (nova) | 29 | 29/29 | 29/29 |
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
| **Total** | | **1087** | **1087** |

`Tools\Test-RelatorioSuite.ps1`: 63 arquivos, 0 problemas. `Tools\Test-Pacote.ps1
-VerificarResultados`: 269 verificações, 0 falhas (CONFIG 5: a regra "nenhuma chave
destrutiva ligada por padrão" ganhou a mesma exceção documentada do D4 e uma
verificação nova de que as chaves que ARMAM exclusão continuam desligadas).
Contrato de casos: 12 suítes, 1 087 casos (+29 da RevisaoRc8; 2 casos renomeados,
registrados com justificativa no histórico do contrato). `Tools\Compare-Contrato.ps1`
rc7 → rc8: 1 diferença — padrão de `PerfisInativosADSemBackup` (false → true);
parâmetros, códigos de saída, tarefas e chaves iguais.

**Controle negativo** (a suíte nova contra o script da rc7;
`Tests\Resultados\controle-negativo-rc7-Invoke-TestesRevisaoRc8-*.json`): 5.1 =
9 PASS / 20 FAIL; 7 = 9 PASS / 20 FAIL. Todos os casos "Reproducao" falham na rc7; passam lá só
guardas de comportamento que já existia — inclusive Z4.1–Z4.3, que confirmam que a
rc7 já removia e verificava a pasta E a chave ProfileList.

| Caso | Tipo | Verificação | rc7 (5.1 / 7) | rc8 (5.1 / 7) |
|---|---|---|---|---|
| Z1.1 | Reproducao | Exclusão assistida (>180 dias) sem backup configurado => [BACKUP] na autorização e na decisão; com backup => liberada | FAIL / FAIL | PASS / PASS |
| Z1.2 | Reproducao | Opção 5 sem backup: levantamento exibido, NENHUM perfil selecionável, status BLOQUEADO, zero remoções | FAIL / FAIL | PASS / PASS |
| Z1.3 | Reproducao | Executor (defesa em profundidade): política Manual chamada direto sem backup => ABORTADO [BACKUP] antes de qualquer mutação | FAIL / FAIL | PASS / PASS |
| Z1.4 | Positivo | Executor Manual com backup: backup ANTES da remoção, revalidação depois do backup; só o perfil removido (nunca conta de domínio) | PASS / PASS | PASS / PASS |
| Z1.5 | Reproducao | Política AD (9 meses) com a configuração PADRÃO de backup: remove SEM backup mesmo com CriarBackupPerfil=true (ligado para a opção 5) | FAIL / FAIL | PASS / PASS |
| Z1.6 | Regressao | Política AD com PerfisInativosADSemBackup=false: sem CriarBackupPerfil => [BACKUP]; com backup => backup verificado antes da remoção | PASS / PASS | PASS / PASS |
| Z1.7 | Positivo | Política de 365 dias inalterada: remove SEM backup (mesmo com CriarBackupPerfil=true) | PASS / PASS | PASS / PASS |
| Z1.8 | Regressao | Padrões e avisos: PerfisInativosADSemBackup=true, PermitirRemoverPerfisInativosAD=false, CriarBackupPerfil=false; trava global ligada sem backup gera aviso da opção 5 | FAIL / FAIL | PASS / PASS |
| Z1.9 | Regressao | Menu: 5 bloqueada sem backup e liberada com backup; 13 habilitada mostra "SEM BACKUP" por padrão | FAIL / FAIL | PASS / PASS |
| Z2.1 | Reproducao | Membro de "Operadores de backup" (S-1-5-32-551) e de "Hyper-V Administradores" (578), mesmo fora de Administradores, é protegido [ADMIN] | FAIL / FAIL | PASS / PASS |
| Z2.2 | Positivo | Grupo privilegiado inexistente nesta edição (ex.: Operadores de contas só em DC) é ignorado; enumeração continua confiável | PASS / PASS | PASS / PASS |
| Z2.3 | Reproducao | Grupo privilegiado existente mas ilegível (acesso negado) => administrador INDETERMINADO: nenhum perfil elegível [ADMIN_INDET] | FAIL / FAIL | PASS / PASS |
| Z2.4 | Positivo | Administrador local é protegido em TODAS as políticas (Manual, 365 e AD), com tudo o mais autorizado | PASS / PASS | PASS / PASS |
| Z2.5 | Reproducao | Política AD: conta com adminCount=1 no AD (grupo protegido do domínio) => [AD_PRIVILEGIADA] mesmo inativa há mais de 9 meses | FAIL / FAIL | PASS / PASS |
| Z2.6 | Regressao | adminCount: "1" => privilegiada; ausente/"0" => não; ilegível => indeterminado | FAIL / FAIL | PASS / PASS |
| Z2.7 | Regressao | Privilégio no AD (pura): identidade exata e única decide; adaptador/domínio/busca/SIDHistory/ausente/homônimos => indeterminado | FAIL / FAIL | PASS / PASS |
| Z2.8 | Reproducao | Manual e 365, perfil de DOMÍNIO: privilégio não verificado => [AD_PRIVILEGIO_INDET]; adminCount=1 => [AD_PRIVILEGIADA]; verificado sem privilégio => elegível | FAIL / FAIL | PASS / PASS |
| Z2.9 | Regressao | Levantamento assistido: consulta o AD SÓ para o perfil de domínio que nada mais bloqueia (uma vez); perfil já bloqueado não gera consulta | FAIL / FAIL | PASS / PASS |
| Z2.10 | Reproducao | Revalidação antes da remoção (Manual, domínio) reconsulta o privilégio no AD: conta que virou administrativa => ABORTADO, zero mutações | FAIL / FAIL | PASS / PASS |
| Z2.11 | Contrato | Parser: adminCount lido na busca do objeto; nenhuma escrita LDAP nem cmdlet AD de alteração na consulta de privilégio | FAIL / FAIL | PASS / PASS |
| Z3.1 | Reproducao | Campo do IP: um endereço, vários (+N), só APIPA, nenhum e não verificado | FAIL / FAIL | PASS / PASS |
| Z3.2 | Reproducao | Tela: IP na 2ª linha em 80/100/120 colunas ("Windows 11 \| PC-EXEMPLO \| IP 192.168.0.10 \| Administrador"); dois endereços => "(+1)" | FAIL / FAIL | PASS / PASS |
| Z3.3 | Regressao | Janela mínima (cabeçalho em uma linha): o IP sai, o privilégio fica; todas as fixturas cabem em 80x24 | PASS / PASS | PASS / PASS |
| Z3.4 | Reproducao | Detalhes da opção 7: lista COMPLETA dos endereços com interface e gateway | FAIL / FAIL | PASS / PASS |
| Z3.5 | Regressao | Redesenhar a tela NÃO lê o IP; a opção 7 (nova consulta) lê uma vez e atualiza o cabeçalho | FAIL / FAIL | PASS / PASS |
| Z3.6 | Positivo | Coleta REAL (leitura local, nenhum pacote enviado): consulta concluída e todo endereço é IPv4 válido, sem loopback | FAIL / FAIL | PASS / PASS |
| Z4.1 | Positivo | Remoção pelo mecanismo oficial (Win32_UserProfile.Delete: pasta + ProfileList) e verificação final das DUAS: sucesso só com pasta, chave e registro do perfil ausentes | PASS / PASS | PASS / PASS |
| Z4.2 | Positivo | Chave ProfileList que SOBROU após a remoção => resultado FALHA/PARCIAL (nunca sucesso) | PASS / PASS | PASS / PASS |
| Z4.3 | Positivo | Chave ProfileList residual: removida SÓ se o SID e o ProfileImagePath conferem e a pasta já não existe; divergente => preservada | PASS / PASS | PASS / PASS |

**Capturas novas** (`Tests\Transcricoes`, rc8, dados fictícios): conhost 80×25,
100×30, 120×40, 80×30, 120×30 e extras (80×20, 80×14, 40×30, 79×30, 99×30, 25×40), temas
emulados, detalhes da opção 7 (com a lista de IPs): 158 transcrições e 48 imagens;
Windows Terminal 120×40 escuro, "One Half Light" e `NO_COLOR`.

## 8. Limites (NÃO TESTADO)

- AD real: leitura de `adminCount`, contas protegidas e a política sem backup —
  roteiro na seção U de `Tests/TESTES-MANUAIS.md` (e S).
- Grupos locais privilegiados reais (nomes localizados, grupos ausentes por edição).
- IP: interfaces reais (VPN, Hyper-V, Wi-Fi, IPv6-only) — IPv6 não é exibido.
- Sem assinatura Authenticode; PSScriptAnalyzer não executado.

## 9. Arquivos

Novos: `CHANGELOG-v7.4.0-rc8.md`, `Tests\Invoke-TestesRevisaoRc8.ps1`, `Tests\baseline-funcoes-v7.4.0-rc7.txt`,
`Tests\Resultados\controle-negativo-rc7-Invoke-TestesRevisaoRc8-{ps51,ps7}.json`, relatórios do gate da suíte nova e
capturas novas. Alterados: `Manutencao-Windows.ps1`, `Manutencao-Windows.bat` e `Config\config.json`,
`README.md`, `Tests\TESTES-MANUAIS.md` (seção U), `Tests\Harness.ps1`, `Tests\Fixturas-Painel.ps1` (IP), as
suítes da seção 5, `Tools\Test-RelatorioSuite.ps1` (suíte nova no gate), `Tools\Test-Pacote.ps1`,
`Tests\contrato-suites.json`, os relatórios de `Tests\Resultados` e `SHA256SUMS.txt`.
