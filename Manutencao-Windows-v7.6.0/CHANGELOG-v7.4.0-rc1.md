# CHANGELOG — v7.3.0 → v7.4.0-rc1 (revisão candidata de segurança)

Base: `Manutencao-Windows-v7.3.0.zip` (SHA-256 `7EEBB25B…A816AD`). Referência
histórica: `Manutencao-Windows-v7.2.2.zip` (SHA-256 `68F712D1…2C03FD`). Os dois
ZIPs originais foram preservados (hash conferido antes e depois).

> **Status:** revisão CANDIDATA. Tudo o que está aqui foi verificado por parser,
> análise estática e testes com dependências simuladas, no Windows 11 pt-BR do
> desenvolvimento, **sem elevação e sem nenhuma operação de manutenção real**.
> Não é homologação de Windows real, firmware, AD/Entra ou BitLocker. Ver
> "Limites de homologação" no fim.

## Mudanças de compatibilidade (leia antes de atualizar)

1. `ExcluirInativos365SemBackup`: padrão **false** (era true) e **cumulativa**
   com a trava global `ExcluirContasLocais`.
2. Domínio/Entra exigem `PermitirRemoverPerfilDominio` / `PermitirRemoverPerfilEntraID`
   em **qualquer** política (a 7.3.0 ignorava na política de 365 dias).
3. Manutenção completa (menu Técnico 2) **não exclui mais** — só levantamento.
   A exclusão fica na opção 13 (lista os alvos e exige `EXCLUIR <n>`) e na
   tarefa `ExcluirInativos365`.
4. Tarefa `ExclusaoUsuarios` **descontinuada**: recusada com código 7 e
   orientação (era auditoria até a 7.2.x e exclusão real na 7.3.0; qualquer
   conversão automática surpreenderia uma das duas bases).
5. `PermitirAtualizacaoCertificadosUEFI`: padrão **false** (opt-in). Com
   BitLocker ativo: confirmação digitada (Interativo) ou nova chave
   `AtestarRecuperacaoBitLockerExterna=true` (Corporativo).
6. `LimparPrefetch`: padrão **false**.
7. Exclusão por idade (inclusive seleção manual) exige **evidência temporal
   vigente**: sincronização realizada nesta execução ou desvio medido
   (`w32tm /stripchart`, somente leitura) ≤ `LimiteDesvioRelogioSegundos`
   (300 s), válida por `ValidadeEvidenciaTemporalMinutos` (60 min, tempo
   monotônico). Sem NTP alcançável não há exclusão por idade.
8. Launcher: PowerShell por **caminho absoluto**. `pwsh` só em
   `%ProgramFiles%\PowerShell\7` (MSI); o `pwsh` da Microsoft Store não é mais
   usado (o launcher cai no Windows PowerShell 5.1 do System32).
9. Novo parâmetro interno `-DiagnosticoCodigoSaida`. Códigos de saída inalterados.

Diferença de contrato (gerada por `Tools\Compare-Contrato.ps1`, por AST — não
por contagem de funções):

| Área | Item | Antes | Depois |
|---|---|---|---|
| Parâmetro | `-DiagnosticoCodigoSaida` | (não existe) | `ValidateRange(0,255) [int] = 0` |
| Tarefa | `ExclusaoUsuarios` | válida | DESCONTINUADA (código 7) |
| Configuração | `LimparPrefetch` | `$true` | `$false` |
| Configuração | `PermitirAtualizacaoCertificadosUEFI` | `$true` | `$false` |
| Configuração | `ExcluirInativos365SemBackup` | `$true` | `$false` |
| Configuração | `AtestarRecuperacaoBitLockerExterna` | (não existe) | `$false` |
| Configuração | `LimiteDesvioRelogioSegundos` | (não existe) | `300` |
| Configuração | `ValidadeEvidenciaTemporalMinutos` | (não existe) | `60` |

Parâmetros 12 → 13 · códigos de saída 10 → 10 (iguais) · tarefas 16 → 15 ·
chaves de configuração 41 → 44. Nenhuma função de primeiro nível da 7.3.0 foi
removida (baseline `Tests\baseline-funcoes-v7.3.0.txt`, 160 nomes).

## Achados, correções e evidências

Método: para cada achado, um teste de **comportamento** foi escrito primeiro e
executado contra o **original 7.3.0** (importação só das definições, sandbox
ativa) — onde precisa FALHAR — e depois contra a revisão — onde precisa
PASSAR. Casos **positivos** (o cenário permitido continua funcionando) passam
nas duas versões, para que "bloquear tudo" não seja confundido com correção.
Mutações são contadas por mocks: nos cenários bloqueados, **zero** chamadas.
Resultados: `Tests\Resultados\reproducao-7.3.0-*.json` e `Tests\Resultados\*-ps51|ps7.json`.

| # | Achado (confirmado no original) | Correção | Reprodução na 7.3.0 | Revisão |
|---|---|---|---|---|
| 1 | `Test-TravaExclusaoLiberada` (L3421–3424) liberava a política 365 com `ExcluirContasLocais=false`; `Test-ProtectedUser` (L3355–3367) só aplicava domínio/Entra no fluxo manual; manutenção completa excluía sem confirmação | `Get-DecisaoAutorizacaoExclusao` (central, cumulativa), usada por `Test-ProtectedUser`, `Assert-OperationAllowed -Tipo` (Perfil/Conta/Registro), revalidação e políticas; `Assert` com o tipo **revalidado** antes do primeiro passo destrutivo de qualquer identidade; manutenção completa só `-SomenteLevantamento`; confirmação `EXCLUIR <n>` no Interativo | F1.1–F1.5, F1.10, F1.12, F1.13, F1.15 **falham** (9/9) | 17/17 PASS |
| 2 | `Get-DependenciasDeContas` (L3116–3143): `Completo=true` sem `Get-ScheduledTask`; associação por nome curto | Associação **por SID** (principal → SID, SID direto aceito, nomes localizados resolvidos pelo LSA e classificados por SID), completude **por fonte**, sem elevação = tarefas incompletas, principal não resolvido/StartName ilegível = `[DEPENDENCIA_INDET]` no escopo afetado, `[DEPENDENCIA_FONTE]` para fonte indisponível; aplicado a todos os tipos | F2.1–F2.6, F2.12, F2.13, F2.16 **falham** (9/9) | 16/16 PASS |
| 3 | `Test-BitLockerParaUEFI` (L4838–4843) ignorava `ReturnValue` e tratava status ≠ 1 como desligado (mock `ReturnValue=5`/status nulo ⇒ `Verificado=true`) | `Get-ResultadoBitLocker` (pura): `ReturnValue` validado nos dois métodos; status 2/ausente/inesperado ⇒ não verificado; IDs de protetor validados como `{GUID}`; só o prefixo de 8 dígitos exposto; existência de protetor ≠ custódia externa | F3.1–F3.7 **falham** (7/7) | 12/12 PASS |
| 4 | `Get-InventarioCertificadosUEFI` (L4696–4737) podia devolver `ConsultaRealizada=false` sem bloquear a escrita (L4873–4926); eventos deduplicados sem horário | Ausente esperado × falha distinguidos (Registro, `NoMatchingEventsFound`, `CmdletizationQuery_NotFound`); eventos em ordem cronológica com horário UTC; vale o evento mais recente; `Get-DecisaoAtualizacaoUEFI` (pura) recusa estado desconhecido; **revalidação completa dentro do mutex** + releitura de `AvailableUpdates`/`AvailableUpdatesPolicy`; opt-in; custódia BitLocker confirmada/atestada. Mecanismo **inalterado** (conferido no KB atual) | F4.1–F4.8, F4.15 **falham** (9/9) | 19/19 PASS |
| 5 | `Test-ReferenciaTemporal` (L5150–5180) aceitava "fonte de rede" como prova | `Get-DecisaoReferenciaTemporal` (pura): só sincronização realizada ou desvio medido ≤ limite, com validade monotônica; `[RELOGIO]` em qualquer política; revalidação antes de cada exclusão; `Get-AgoraUtc` usa a referência UTC capturada; fonte de hora reconhecida positivamente (sem regex localizada); política do W32Time ilegível = gerenciada; comparação estrita preservada | F5.1, F5.2, F5.4, F5.7, F5.8, F5.11, F5.13 **falham** (7/7) | 14/14 PASS |
| 6 | `Get-ResultadoSfc` (L5237–5266) aceitou código 1 + `[SR] Verify complete` sem carimbo como CONCLUÍDO; tolerância de 5 s antes do início; `Repairing 0 components` contado como reparo | Janela [início, fim] da execução; linha sem carimbo descartada; sessão íntegra (início + `Verify complete`); código ≠ 0 nunca CONCLUÍDO (`Contraditorio`, código preservado, sem tabela inventada); leitura do CBS.log por deslocamento com detecção de rotação; falha de leitura ⇒ Indeterminado | F6.1, F6.2, F6.4, F6.7, F6.8 **falham** (5/5) | 13/13 PASS |
| 7 | 7.2.2 com erro de parser (L341) e `$Script:Versao='7.2.1'`; contagem de funções usada como prova | Versão em **fonte única** (`$Script:Versao`) conferida contra `.NOTES`, `.bat`, `config.json`, README e nome do CHANGELOG; `Tools\Test-Pacote.ps1` bloqueia o empacotamento (parser 5.1+7, encoding, versão, config, baseline, inventário de mutação, launcher, manifesto); `Tools\New-Pacote.ps1` só gera o ZIP com tudo aprovado; `Tools\Compare-Contrato.ps1` compara contrato por AST | `Test-Pacote` na 7.2.2: **11 falhas** (parser L341 nas duas edições; versão 7.2.1 × 7.2.2 no launcher, config e README; ...). Na 7.3.0: parser, versão e manifesto OK; falha só nas regras novas | 55/55 PASS (sem manifesto) |

Achados adicionais (encontrados durante a revisão; mesmo método):

| # | Achado | Correção | Reprodução na 7.3.0 |
|---|---|---|---|
| A | Padrões: exclusão sem backup, UEFI e Prefetch **ligados**; config ausente armava a política destrutiva | Padrões `false`; teste de que nenhuma chave destrutiva nasce ligada; `config.json` = padrões internos | D1–D4, D7 **falham** |
| B | Simulação criava a pasta de backup e gravava arquivo de teste (`Test-BackupDestino`) | Em simulação só valida a cadeia e informa | A3 **falha** |
| C | Sessões: `query.exe` ausente/erro = "nenhuma sessão" | `Get-InventarioSessoes` (Win32_LogonSession por SID + query.exe auxiliar) com completude; `[SESSAO_INDET]` | S1 **falha** |
| D | Conta sem perfil: mapa de contas incompleto lido como "a conta já não existe" (sucesso) | Mapa incompleto aborta; ausência confirmada por SID | F2.16 **falha** |
| E | `[Console]::OutputEncoding=UTF8` corrompia a saída do `w32tm` (acentos → U+FFFD) | Decodificação na página OEM durante chamadas nativas, restaurando o console | E3 **falha** |
| F | Launcher resolvia `pwsh.exe` pelo PATH (inclui `%LOCALAPPDATA%\Microsoft\WindowsApps`, gravável pelo usuário) | Caminhos absolutos; elevação usa o executável do próprio processo | L3 **falha** (binário plantado foi executado: saída 1, nenhum parâmetro) |
| G | `%ProgramData%\Manutencao-Windows` criado por execução não elevada ficava com dono = usuário e `Usuários: Gravação` (medido nesta máquina) | ACL protegida ao criar como elevado; verificação `PastaLogControlada` no log e no JSON | P2 (regra), P3 (ACL real da pasta temporária) |
| H | Janela elevada fechava sem permitir ler o relatório | Pausa no fim quando `-Elevado` sem `-NaoPausar` | NÃO TESTADO (UAC) |

Defeitos nos TESTES da 7.3.0 (corrigidos): a suíte "Windows" nunca tinha rodado
— abortava na L1063 (`'*Brave-Browser\\User Data*'`: `\\` é literal em aspas
simples), testes UNC com `\\\\`, âncora `C:\\`, caso Tor comparando o campo
errado, expectativa de "Órfão local" desatualizada e contadores vazando entre
casos. A sandbox nova revelou ainda consultas **reais** silenciosas (WMI de
contas, Registro de App Paths e de Downloads) e junctions criadas por uma função
de efeito do produto (os testes de junction pulavam em silêncio). Casos que
codificavam o comportamento inseguro foram alterados e marcados
"7.4.0 — ALTERADO" no código.

Defeito introduzido e corrigido durante a própria revisão (admissão): ao
substituir o bloco de inventário UEFI, `Get-ResultadoTPM` e
`Get-ResultadoSecureBoot` foram removidos por engano. A suíte de lógica
migrada acusou; ambas foram restauradas a partir do original e a baseline da
7.3.0 passou a ser verificada pelo `Test-Pacote`.

## Harness de teste

`Tests\Harness.ps1`: importação controlada (dot-source até a guarda
`if ($MyInvocation.InvocationName -eq '.') { return }`, com verificação
estática do prefixo; modo legado para versões antigas carrega só definições),
sandbox (guardas para CIM/WMI, Registro, contas, serviços, processos, tarefas,
UEFI/TPM/BitLocker, `Read-Host`, arquivos fora da pasta temporária e as funções
de efeito do produto), `Test-Caso` estrito (um `[bool]`; violação da sandbox
reprova o caso mesmo se o produto engolir a exceção; violação fora de caso
reprova a suíte), mocks com restauração segura (nunca apagam a função real).

## Resultados (esta máquina)

Ambiente: Windows 11 Pro for Workstations 10.0.26220 pt-BR, usuário **sem
elevação**, Windows PowerShell 5.1.26100 e PowerShell 7.6.6 (Microsoft Store).
Comandos e contagens finais: ver `Tests\Resultados\` (gerados por
`Tools\New-Pacote.ps1`) e o resumo da entrega.

| Suíte | Revisão (5.1 / 7) | Original 7.3.0 |
|---|---|---|
| `Invoke-TestesRegressao.ps1` | 120/120 · 120/120 | 55/55 reproduções FALHAM · 43/43 positivos PASSAM · 5/5 contratos |
| `Invoke-TestesLogica.ps1` | 175/175 · 175/175 | — (casos do comportamento antigo foram alterados) |
| `Invoke-Tests.ps1` | 374/374 · 374/374 | a suíte original abortava em Windows real |
| `Test-Launcher.ps1` (cmd.exe real, só diagnóstico) | 16/16 · 16/16 | 13/16 (L1–L3 falham) |
| `Tools\Test-Pacote.ps1` | aprovado | 7.2.2: 11 falhas; 7.3.0: 4 falhas (regras novas) |

PSScriptAnalyzer: **não executado** (módulo não instalado; a instalação exigiria
download não autorizado). Substituído por regras estáticas próprias no
`Test-Pacote.ps1` (parser, Invoke-Expression, encoding, inventário revisado de
49 pontos de mutação com a guarda de cada um em `Tools\pontos-de-mutacao.json`).

## Limites de homologação (NÃO TESTADO)

Exclusão real de contas/perfis; servicing real e CBS.log real (os marcadores
`[SR]` usados precisam ser confirmados); `w32tm /resync` e peers;
atualização UEFI real, reinícios e eventos TPM-WMI reais; BitLocker real;
AD/Entra/Intune/GPO; execução elevada (UAC, `GetOwnerSid` em processos
protegidos, `Win32_LogonSession` com várias sessões/RDP, ACL criada como
SYSTEM); Windows 10; en-US; ARM64; PowerShell 7 instalado por MSI. Roteiro:
`Tests\TESTES-MANUAIS.md`, seção N.

Assinatura digital: **não produzida**. O pacote traz `SHA256SUMS.txt`, que
prova integridade da cópia, não autoria.
