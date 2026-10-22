# Relatório de aceite por regra — v7.5.0

> **Escopo da evidência:** testes automatizados com dependências simuladas
> (perfis, contas, DCs, AD e relógio FICTÍCIOS; espiões de backup, remoção local e
> escrita no AD) e capturas do console real com dados fictícios. **Integração com
> AD real, restauração de backup e exclusão real: NÃO TESTADAS** — roteiro na
> seção V de `Tests/TESTES-MANUAIS.md`. Não há homologação.

Script 7.5.0 SHA-256 `14453718CB27F38629A24A91422C6A64AD6A9E61C8B88B69B3EF7583C876F1F1`; script da rc8 (controle negativo)
`9C3402EA840819DF23F2A0D515DD41A16C7185B2A3F1E5BF28059B053CD3A586`. Resultados: `Tests\Resultados\Invoke-TestesRevisao750-{ps51,ps7}.json`
e `Tests\Resultados\controle-negativo-rc8-Invoke-TestesRevisao750-{ps51,ps7}.json`.

Suíte Revisao750: 5.1 = 79/79; 7 = 79/79. Controle negativo (mesma suíte contra o script da rc8): 5.1 = 2 PASS / 77 FAIL; 7 = 2 PASS / 77 FAIL. Casos "Reproducao": 47; passam na rc8: 0.

Leitura: "Reproducao" = defeito ou requisito que a rc8 não atendia (precisa
FALHAR na rc8 e PASSAR na 7.5); "Regressao"/"Positivo" = guarda de
comportamento (pode passar na rc8); "Contrato" = estrutura verificada pelo
parser. Casos que passam na rc8: A2.13 (Contrato), A8.3 (Regressao) — nenhum é "Reproducao".

## 1. Matriz de aceite

| Uso local | Logon no AD | Regra | Backup | Casos |
|---|---|---|---|---|
| exatamente 180 dias | recente | preservar | — | A1.1 |
| 181 dias | recente | Local180 | verificado | A1.2 |
| exatamente 365 dias | recente | Local180 | verificado | A1.3 |
| 366 dias | recente | Local365 | nenhum | A1.4 |
| 200 dias | > 9 meses | AD9Meses | nenhum | A1.5 |
| 400 dias | > 9 meses | Local365 (precedência) | nenhum | A1.6 |
| 181 dias | exatamente 9 meses | Local180 | verificado | A1.7 |
| 10 dias | > 9 meses | AD9Meses (sessão/carregado bloqueiam) | nenhum | A1.8 |
| 181 dias | falha do AD | Local180 (só a prova local) | verificado | A1.9 |
| desconhecido | incompleto | preservar (indeterminado) | — | A1.10 |
| regra satisfeita sem permissão | — | bloqueio explícito, sem fallback | — | A1.11 |
| conta local sem perfil, LastLogon 500 / 200 / ausente | — | Local365 / nada / nada | nenhum | A1.21, A2.9 |

## 2. Casos por regra

### Local >365 dias — SEM backup

| Caso | Tipo | Verificação | rc8 (5.1 / 7) | 7.5.0 (5.1 / 7) |
|---|---|---|---|---|
| A1.4 | Reproducao | uso local 366 dias, AD recente | FAIL / FAIL | PASS / PASS |
| A1.3 | Reproducao | exatamente 365 dias não é Local365 (vira Local180) | FAIL / FAIL | PASS / PASS |
| A1.6 | Reproducao | precedência sobre AD >9 meses; uma regra só | FAIL / FAIL | PASS / PASS |
| A1.11 | Reproducao | satisfeita sem permissão = bloqueio explícito, sem fallback | FAIL / FAIL | PASS / PASS |
| A1.21 | Reproducao | conta local sem perfil: só com LastLogon confiável; nunca backup fictício | FAIL / FAIL | PASS / PASS |
| A2.9 | Regressao | contas sem perfil no fluxo real (espiões) | FAIL / FAIL | PASS / PASS |
| A2.10 | Reproducao | lote misto: regra certa por SID, backup só na Local180, totais | FAIL / FAIL | PASS / PASS |
| A5.6 | Regressao | tarefa legada ExcluirInativos365 = RemoverPerfisLocal365 | FAIL / FAIL | PASS / PASS |

### AD >9 meses — SEM backup, conta no AD preservada

| Caso | Tipo | Verificação | rc8 (5.1 / 7) | 7.5.0 (5.1 / 7) |
|---|---|---|---|---|
| A1.5 | Reproducao | uso local 200 dias + AD >9 meses: classificação pelo AD, as duas datas | FAIL / FAIL | PASS / PASS |
| A1.8 | Reproducao | independente do uso local; sessão e perfil carregado bloqueiam | FAIL / FAIL | PASS / PASS |
| A1.7 | Reproducao | exatamente 9 meses não qualifica | FAIL / FAIL | PASS / PASS |
| A1.15 | Regressao | 9 meses de calendário ≠ 270 dias | FAIL / FAIL | PASS / PASS |
| A1.13 | Regressao | fim de mês (31/03 → 30/06) | FAIL / FAIL | PASS / PASS |
| A1.14 | Regressao | fevereiro e ano bissexto | FAIL / FAIL | PASS / PASS |
| A1.16 | Regressao | UTC | FAIL / FAIL | PASS / PASS |
| A1.9 | Reproducao | AD indisponível ≠ inativo (Local180 só com a prova local) | FAIL / FAIL | PASS / PASS |
| A1.17 | Reproducao | consulta incompleta (DC sem resposta) | FAIL / FAIL | PASS / PASS |
| A1.18 | Regressao | SID divergente; data local futura | FAIL / FAIL | PASS / PASS |
| A1.19 | Regressao | só lastLogonTimestamp; conta desabilitada | FAIL / FAIL | PASS / PASS |
| A2.3 | Reproducao | logon novo no AD na revalidação: aborta | FAIL / FAIL | PASS / PASS |
| A2.4 | Regressao | sessão nova / processo: aborta; nunca encerra processo | FAIL / FAIL | PASS / PASS |
| A2.14 | Reproducao | automação sem autorização = BLOQUEADO; menu = só avaliação | FAIL / FAIL | PASS / PASS |
| A2.13 | Contrato | nenhuma escrita LDAP/cmdlet AD de alteração (parser) | PASS / PASS | PASS / PASS |
| A4.1 | Reproducao | cobertura completa com atividade recente | FAIL / FAIL | PASS / PASS |
| A4.2 | Regressao | resposta parcial preserva e continua parcial | FAIL / FAIL | PASS / PASS |
| A4.3 | Reproducao | cobertura × validade × atividade separadas | FAIL / FAIL | PASS / PASS |

### Privilégio no AD (defeito a da rc8)

| Caso | Tipo | Verificação | rc8 (5.1 / 7) | 7.5.0 (5.1 / 7) |
|---|---|---|---|---|
| A3.1 | Reproducao | sonda da rc8: adminCount=0 + Schema Admins | FAIL / FAIL | PASS / PASS |
| A3.2 | Reproducao | recém-promovido (adminCount ausente) | FAIL / FAIL | PASS / PASS |
| A3.3 | Reproducao | aninhamento e Backup Operators | FAIL / FAIL | PASS / PASS |
| A3.4 | Reproducao | grupo primário 512; primaryGroupID ilegível | FAIL / FAIL | PASS / PASS |
| A3.5 | Reproducao | erro de leitura / SID divergente = indeterminado | FAIL / FAIL | PASS / PASS |
| A3.6 | Reproducao | floresta com vários domínios = indeterminado | FAIL / FAIL | PASS / PASS |
| A3.7 | Regressao | adminCount=1 veta; SID protegido adicional | FAIL / FAIL | PASS / PASS |
| A3.8 | Regressao | SidsProtegidosAdicionais na proteção e na validação | FAIL / FAIL | PASS / PASS |
| A3.9 | Contrato | tokenGroups em busca Base; primaryGroupID pedido (parser) | FAIL / FAIL | PASS / PASS |
| A2.2 | Reproducao | administrador / privilégio indeterminado / privilegiada: zero backup e remoção | FAIL / FAIL | PASS / PASS |

### Local >180 dias — backup verificado

| Caso | Tipo | Verificação | rc8 (5.1 / 7) | 7.5.0 (5.1 / 7) |
|---|---|---|---|---|
| A1.1 | Reproducao | exatamente 180 dias = preservar | FAIL / FAIL | PASS / PASS |
| A1.2 | Reproducao | 181 dias = Local180 com backup | FAIL / FAIL | PASS / PASS |
| A2.1 | Reproducao | backup que falha = zero remoções | FAIL / FAIL | PASS / PASS |
| A2.5 | Reproducao | regra muda antes da execução: [REPLANEJAR], sem backup | FAIL / FAIL | PASS / PASS |
| A2.6 | Reproducao | regra muda durante o backup: aborta; com backup nunca vira sem backup | FAIL / FAIL | PASS / PASS |
| A6.1 | Reproducao | pasta provisória, manifesto, SHA-256 | FAIL / FAIL | PASS / PASS |
| A6.2 | Reproducao | espaço livre desconhecido bloqueia | FAIL / FAIL | PASS / PASS |
| A6.3 | Reproducao | tamanho da origem indeterminado bloqueia | FAIL / FAIL | PASS / PASS |
| A6.4 | Reproducao | arquivo só na nuvem / EFS bloqueia | FAIL / FAIL | PASS / PASS |
| A6.5 | Reproducao | robocopy falha: nenhum backup válido, ".parcial" | FAIL / FAIL | PASS / PASS |
| A6.6 | Regressao | simulação não cria nem copia | FAIL / FAIL | PASS / PASS |
| A6.7 | Contrato | backup independe de CriarBackupPerfil; /COPY:DAT /XJ (parser) | FAIL / FAIL | PASS / PASS |
| A5.3 | Reproducao | DiasInatividade legado ≠ 180 bloqueia | FAIL / FAIL | PASS / PASS |

### Decisão única, fluxo e execução

| Caso | Tipo | Verificação | rc8 (5.1 / 7) | 7.5.0 (5.1 / 7) |
|---|---|---|---|---|
| A1.10 | Reproducao | local desconhecido + AD sem prova = preservar | FAIL / FAIL | PASS / PASS |
| A1.12 | Reproducao | escopo só filtra; backup continua o da regra | FAIL / FAIL | PASS / PASS |
| A1.20 | Regressao | referência temporal não vigente | FAIL / FAIL | PASS / PASS |
| A1.22 | Regressao | ações: conta local + perfil; domínio só o perfil | FAIL / FAIL | PASS / PASS |
| A2.7 | Reproducao | WhatIf nas três regras: zero cópias e mutações | FAIL / FAIL | PASS / PASS |
| A2.8 | Reproducao | executor chamado direto com a política antiga | FAIL / FAIL | PASS / PASS |
| A2.11 | Regressao | abertura e manutenção completa só avaliam | FAIL / FAIL | PASS / PASS |
| A2.12 | Regressao | avaliar nunca copia nem remove | FAIL / FAIL | PASS / PASS |

### Configuração versionada e migração

| Caso | Tipo | Verificação | rc8 (5.1 / 7) | 7.5.0 (5.1 / 7) |
|---|---|---|---|---|
| A5.1 | Reproducao | config antiga (sem VersaoConfig) = [MIGRACAO] em todas as regras | FAIL / FAIL | PASS / PASS |
| A5.2 | Reproducao | chaves legadas não autorizam | FAIL / FAIL | PASS / PASS |
| A5.4 | Regressao | PerfisInativosADSemBackup=false; CriarBackupPerfil não muda backup | FAIL / FAIL | PASS / PASS |
| A5.5 | Regressao | esquema: versão, TemaCores | FAIL / FAIL | PASS / PASS |
| A5.7 | Regressao | config.json entregue | FAIL / FAIL | PASS / PASS |

### Contraste (defeito c da rc8)

| Caso | Tipo | Verificação | rc8 (5.1 / 7) | 7.5.0 (5.1 / 7) |
|---|---|---|---|---|
| A7.1 | Reproducao | #E4C07A em #FAFAFA ≈ 1,66:1 | FAIL / FAIL | PASS / PASS |
| A7.2 | Reproducao | Claro/Escuro ≥ 4,5:1 em todas as paletas do modo | FAIL / FAIL | PASS / PASS |
| A7.3 | Regressao | Auto: paleta efetiva; sem paleta = sem cores | FAIL / FAIL | PASS / PASS |
| A7.4 | Regressao | adaptador Write-Host; SemCores; NO_COLOR | FAIL / FAIL | PASS / PASS |
| A7.5 | Contrato | terminal nunca alterado (parser) | FAIL / FAIL | PASS / PASS |

### Tela 7.5

| Caso | Tipo | Verificação | rc8 (5.1 / 7) | 7.5.0 (5.1 / 7) |
|---|---|---|---|---|
| A8.1 | Reproducao | título "Manutenção Windows 7.5" | FAIL / FAIL | PASS / PASS |
| A8.2 | Reproducao | resumo das políticas; "Sem backup" nunca some | FAIL / FAIL | PASS / PASS |
| A8.3 | Regressao | todas as fixturas em 80x24/100x30/120x40 | PASS / PASS | PASS / PASS |
| A8.4 | Reproducao | "(+N: ver 7)" | FAIL / FAIL | PASS / PASS |
| A8.5 | Reproducao | opção 5 e submenu: avaliar × remover | FAIL / FAIL | PASS / PASS |
| A8.6 | Reproducao | tabela por largura, grupos, motivo completo | FAIL / FAIL | PASS / PASS |
| A8.7 | Regressao | plano: bloco por SID, ações, backup, totais | FAIL / FAIL | PASS / PASS |
| A8.8 | Regressao | paginação x/y com saída | FAIL / FAIL | PASS / PASS |
| A8.9 | Regressao | redesenho puro (espiões) | FAIL / FAIL | PASS / PASS |
| A8.10 | Contrato | funções novas puras (detector) | FAIL / FAIL | PASS / PASS |
| A8.11 | Reproducao | quebra de texto sem espaço espúrio | FAIL / FAIL | PASS / PASS |
| A8.12 | Regressao | plano paginado com título em toda página | FAIL / FAIL | PASS / PASS |

## 3. Suítes anteriores

As 12 suítes das versões anteriores continuam no gate e passam em 5.1 e 7
(`CHANGELOG-v7.5.0.md`, seção 12); as mudanças de contrato estão na seção 10 do
changelog, cada uma com comentário "# 7.5 —" no código do teste.

## 4. Capturas (console real, dados fictícios)

`Tests\Transcricoes\v7.5.0\`: 102 transcrições do buffer real — 90 no conhost (tela principal com todos os cenários em 80×25, 100×30 e 120×40; submenu das políticas bloqueado e habilitado; seleção e plano, páginas 1 e 2; fundo claro emulado com o adaptador anterior × Auto × Claro; modo Escuro; NO_COLOR; redimensionamento real 120×40 → 80×25 → 100×30), menor contraste medido 5,09:1 e nenhum par abaixo de 4,5:1; 12 no Windows Terminal (One Half Light: adaptador anterior, Auto, Claro, seleção, NO_COLOR; Campbell: Auto e Escuro) — 19 imagens PNG, `galeria.html` e `contraste-temas.json` (com o SHA-256 do script capturado).

- **Defeito c da rc8:** no Windows Terminal "One Half Light", as imagens
  `*-wt-onehalflight-anterior.png` (adaptador da rc8) mostram "SEM BACKUP",
  "AUTORIZADO", títulos e rodapé em amarelo/ciano claros (#E4C07A em #FAFAFA ≈
  1,66:1, caso A7.1); `*-wt-onehalflight-coresclaro.png` mostra o modo Claro da
  7.5 (toda cor abaixo de 4,5:1 volta à cor padrão — caso A7.2 prova ≥ 4,5:1
  para todas as cores usadas em todas as paletas claras conhecidas). No WT o
  buffer lido é o do ConPTY; a aparência real está nas imagens.
- Consequência: nas paletas claras conhecidas quase nenhuma cor atinge 4,5:1
  (One Half Light sobre #FAFAFA: vermelho 3,51, verde 3,07, azul 4,00, ciano 3,30,
  amarelo escuro 3,09, ciano claro 2,29; só o roxo, 5,86, passa), então o modo
  Claro fica praticamente monocromático (texto padrão 10,86:1); o estado continua
  nos marcadores textuais. No conhost, o Auto lê a paleta real da janela.
- Tamanhos 80×25, 100×30 e 120×40; redimensionamento real 120×40 → 80×25 →
  100×30; nomes longos (IdentidadeLonga; "maria.silva.departamento.financeiro"
  na seleção); `NO_COLOR`; modo Escuro.

## 5. NÃO TESTADO

| Item | Por quê | Roteiro |
|---|---|---|
| Consulta real a DCs (`lastLogon`, `tokenGroups`, `primaryGroupID`, RODC, floresta) | exige laboratório AD | V1–V4 |
| Restauração do backup; EFS, ADS, ACL, nuvem e links reais | exige VM e dados de teste | V5 |
| Remoção real (três regras, lote misto, revalidação, WhatIf) | destrutivo — proibido no computador de desenvolvimento | V6–V8 |
| Migração de um config.json real da rc8 | exige a instalação anterior | V9 |
| Cores em terminais reais além dos capturados | depende do terminal | V10 |
