# CHANGELOG — v7.4.0-rc1 → v7.4.0-rc2 (lacunas finais de segurança + painel no console)

Base: `Manutencao-Windows-v7.4.0-rc1.zip` (SHA-256 `A39E4401…345981`),
preservado — hash conferido antes de extrair; o trabalho foi feito numa cópia
(`Manutencao-Windows-v7.4.0-rc2/`).

> **Status:** revisão CANDIDATA. Verificada por parser, análise estática, testes
> com dependências simuladas e renderização real do console com dados
> **fictícios**, no Windows 11 pt-BR do desenvolvimento, **sem elevação e sem
> nenhuma operação de manutenção real** (nenhuma exclusão, limpeza,
> sincronização, alteração de serviço/Registro/UEFI, servicing ou reinício).
> Não é homologação de firmware, BitLocker, AD ou Entra ID. O pacote **não tem
> assinatura digital**.

## 1. Lacunas confirmadas e corrigidas

Método igual ao da rc1: o teste de **comportamento** foi escrito primeiro e
executado contra a **rc1 intacta** (extraída do ZIP), onde precisa FALHAR;
depois contra a rc2, onde precisa PASSAR. Casos positivos (cenário válido que
deve continuar funcionando) passam nas duas. Suíte: `Tests\Invoke-TestesPainel.ps1`.

Resultado contra a rc1 (grupos G1–G3), idêntico em PowerShell 5.1 e 7:
**23 FAIL / 11 PASS** — as falhas são reproduções ou contratos novos da rc2
(que na rc1 falham por ausência); os 11 aprovados são os 10 casos positivos e
o contrato G3.10 (nenhuma escrita UEFI). Na rc2: **34/34**.
Arquivos: `Tests/Resultados/reproducao-rc1-Invoke-TestesPainel-ps51.json` e `-ps7.json`.

### G1 — Dependências: fonte interrompida parecia completa

| | |
|---|---|
| **Defeito (rc1)** | `Get-DependenciasDeContas` gravava `Consultada=true` logo depois da consulta, ANTES de processar os itens. Uma exceção ao resolver/processar um principal caía no `catch`, preenchia `Erro`, mas deixava `Consultada=true` e `Completo=true`. `Get-BloqueioDependencia` só olhava `Consultada`: **inventário "completo" e nenhum motivo de bloqueio**. |
| **Reprodução** | serviços: 1 item (`CORP\quebra`) cuja resolução lança exceção; tarefas: consulta bem-sucedida e vazia ⇒ rc1: `Completo=true`, zero motivos (G1.1–G1.4). Consumidor isolado: `Consultada=true` com `Erro` (G1.5), `Fontes` vazio (G1.6); tarefa que lança no processamento (G1.7). |
| **Correção — produtor** | `Consultada=true` só depois do ÚLTIMO item; a exceção deixa `Consultada=false` e o `Erro` diz a etapa (`consulta` ou `processamento do serviço X` / `da tarefa Y`). `Completo` exige toda fonte consultada **e sem erro**. Dependências registradas antes da exceção são mantidas (G1.12). |
| **Correção — consumidor** | `Get-BloqueioDependencia` devolve `[DEPENDENCIA_FONTE]` para fonte não consultada, **fonte com `Erro` registrado**, fonte nula e inventário **sem nenhuma fonte** (defesa contra produtor que marque `Consultada` cedo demais). |
| **Positivos** | comando `Get-ScheduledTask` indisponível ⇒ bloqueia (G1.8); acesso negado ⇒ bloqueia com erro registrado (G1.9); consulta vazia bem-sucedida ⇒ completa e **sem** bloqueio (G1.10); dependência por SID bloqueia só o dono (G1.11). |

### G2 — SFC: transação posterior sem conclusão virava sucesso

| | |
|---|---|
| **Defeito (rc1)** | `Get-ResultadoSfc` guardava o PRIMEIRO início e a ÚLTIMA conclusão. Código 0 + `[início, Verify complete, novo início sem conclusão]` ⇒ **CONCLUÍDO/SemViolacoes**. |
| **Reprodução** | G2.1/G2.2 (sequência exigida), G2.3 (lote posterior aberto por `Verifying N components`), G2.4 (reparo + transação aberta depois), G2.5 (formato `Verifying 100 (0x…) components`). |
| **Correção** | as linhas `[SR]` da janela são lidas em ORDEM como transações: marcador de início abre (marcadores seguidos, como `Verifying N components` + `Beginning Verify and Repair transaction`, pertencem à mesma transação); `Verify complete`/`Repair complete` fecha; conclusão sem transação aberta é órfã e não prova nada; **a evidência final decide**: última transação aberta ⇒ `PARCIAL/VerificacaoIncompleta`, mesmo com código 0 e conclusões anteriores. Nenhum marcador "universal" foi inventado: o conjunto é o da rc1, mais a forma com contador hexadecimal, que só pode tornar o resultado mais conservador. |
| **Positivos** | vários lotes completos + encerramento ⇒ SemViolacoes (G2.6); um lote com dois marcadores = uma transação (G2.7); reparo com transação fechada ⇒ Corrigido (G2.8); `Cannot repair` anterior continua CorrupcaoNaoCorrigida (G2.9); conclusão órfã ⇒ não é sucesso (G2.10). |
| **Pendente** | confirmar em CBS.log **real** de cada versão suportada a sequência de lotes e o encerramento (`Tests/TESTES-MANUAIS.md`, O1–O2). Se o formato real divergir, o resultado cai em PARCIAL/Indeterminado — nunca em CONCLUÍDO. |

### G3 — Diagnóstico: agregado sempre "CONCLUÍDO" e "consulta realizada" incondicional

| | |
|---|---|
| **Defeito (rc1)** | `Start-SystemDiagnostics` gravava `Diagnóstico = CONCLUÍDO, Realizado=true` mesmo com fontes que falharam, e imprimia `consulta realizada` para as três fontes sempre. |
| **Reprodução** | TPM com consulta falha ⇒ rc1: agregado CONCLUÍDO/Realizado (G3.1) e "TPM … consulta realizada" na tela (G3.2). |
| **Correção** | `Get-FontesDiagnostico` (pura) dá o estado de CONSULTA de cada fonte (`Consultada`, `SemPrivilegio`, `Falhou`, `NaoConsultada`); `Get-StatusAgregadoDiagnostico` (pura) deriva o agregado: CONCLUÍDO/Realizado só com TPM, Secure Boot e certificados UEFI consultados; senão PARCIAL com as fontes pendentes no motivo. O agregado fala da **execução da consulta**; a **conformidade** fica em cada item (G3.6: Secure Boot desativado consultado ⇒ agregado CONCLUÍDO e item `[AVISO]`). A saída passa a usar o modelo do painel. Disco é fonte **complementar**: a falha agora é registrada (antes era engolida), mas não torna a segurança incompleta (G3.7). |
| **Metadados** | `ColetadoEmUtc`, `ColetadoEmSeg` (relógio monotônico), `Origem`, `Rodada`, `Fontes`, `Completo`, `Status` (G3.5). A tentativa é registrada antes da coleta: exceção no meio preserva os dados anteriores, marca a tentativa como não concluída e o painel mostra "Atualização … FALHOU — dados de …" (G3.8/G3.9). |

## 2. Tela principal: painel de segurança no console

Arquitetura em três camadas (seção 14 do script):

1. **Coleta** — só `Start-SystemDiagnostics` (opção 7 / preparação) consulta o Windows.
2. **Modelo** — `Get-ModeloCabecalho`, `Get-ModeloPainel`, `Get-ModeloMenuTecnico`: funções puras.
3. **Renderização** — `Add-Linhas*`, `Format-TelaPrincipal`: funções puras que devolvem
   linhas (segmentos texto + cor). Só `Get-DimensoesConsole`, `Write-LinhasTela` e
   `Show-*` tocam o console (Clear-Host, Write-Host, tamanho da janela).

A pureza é verificada pelo parser (`Tools\Test-Pacote.ps1`, grupo **PUREZA**, e
teste W4) a partir da lista `$Script:FuncoesPurasTela`, declarada no próprio
script: essas funções só chamam umas às outras, `Format-Bytes` e cmdlets de
pipeline, e não leem `$Host` nem `$Script:Estado/Config/Ambiente`. As funções
de redesenho (`Show-TelaPrincipal` e afins) não podem chamar coletores.

**Cabeçalho compacto** (2 linhas): nome e versão; computador | Windows e build |
Administrador/Sem elevação | modo/interface. `[SIMULADO] nada será alterado`
quando em simulação; `[AVISO]` de configuração degradada quando for o caso.

**Painel persistente** antes do menu — TPM (versão e prontidão), Secure Boot,
certificados UEFI (resultado, política, pendência) e, se couberem, disco e data/hora:

| Marcador | Cor | Significado |
|---|---|---|
| `[OK]` | verde | conformidade comprovada **nesta** consulta (só TPM `Conforme`, Secure Boot `Ativo`, certificados `Atualizado`, com consulta realizada) |
| `[OK]` | cinza | mesmo resultado, mas de consulta ANTIGA ou anterior a uma atualização que FALHOU — texto "(dado anterior)" |
| `[AVISO]` | amarelo | consultado e fora do esperado (TPM não pronto/desativado/ausente, Secure Boot desativado/não suportado, migração não iniciada…) |
| `[PENDENTE]` | amarelo | aguardando REINÍCIO, em andamento, solicitação da opção 12 não confirmada |
| `[FALHA]` | vermelho | "Não foi possível verificar" (consulta falhou ou acesso negado), erro ou recusa do firmware, estado indeterminado |
| `[--]` | cinza | "Não consultado — opção 7" |
| `[INFO]` | branco | informação complementar (disco, sincronização simulada) |

Desativado, ausente, não suportado e não verificado têm textos distintos
(P15/P16). Valores desconhecidos **nunca** viram `[OK]` (varredura P12).
O título do painel diz a situação da consulta: recente (com a idade),
**INCOMPLETA**, **ANTIGA** (> 30 min, `$Script:PainelCacheAntigoSeg`),
**FALHOU — dados de …**, ou "Verificação inicial desativada — use a opção 7".

**Cache**: redesenhar o menu **não consulta nada** (M1: cinco redesenhos, zero
chamadas de coleta, zero CIM); a opção 7 faz **uma** rodada (M4) e atualiza os
metadados (M5). `VerificarSegurancaNoInicio=false` é respeitado e o painel
espera a opção 7 (M8/M9).

**Opção 7 — "Atualizar diagnóstico / detalhes"**: só nova consulta + tela de
detalhes (horário local e UTC, idade, rodada, origem, estado de cada fonte,
valores de Registro/eventos/tarefa, falhas, última tentativa, caminho COMPLETO do
log). Nunca aciona a atualização de certificados (M6; parser M14). O painel
aparece uma vez só, nos detalhes (M17); a rodada é atômica — se a coleta
falhar no meio, nada dela substitui os dados anteriores, que continuam
identificados como anteriores.

**Opção 12**: quando a escrita oficial é tentada, `$Script:Estado.SolicitacaoUEFI`
registra tentativa/registro/acompanhamento; o item UEFI do painel passa a
`[PENDENTE] Solicitado; … confirme na 7` — **solicitação registrada não é
atualização concluída** (M10/M11). Bloqueada antes da escrita (ex.: desativada
na configuração), nada muda no painel, porque nada mudou no sistema (M12).

**Menu**: numeração 0–14 e despachos **iguais** aos da rc1 (M13: cada opção
chama o mesmo executor). Largura ≥ 100: duas colunas agrupadas ("Manutenção e
diagnóstico" / "Configuração e operações avançadas"); abaixo, uma coluna.
Altura: compactação em níveis até caber com o prompt (sem linhas em branco →
sem disco/relógio → notas na mesma linha → sem títulos de grupo → painel numa
linha → sem linha do log → cabeçalho numa linha). Opções, legenda e prompt
nunca são omitidos; `SEM BACKUP`, `BLOQUEADO` e `REINÍCIO` nunca são cortados
(quebra por palavra com tokens protegidos). Motivos legíveis: 12
`[BLOQUEADO] desativado na configuração` / `[SIMULADO]`; 13
`[BLOQUEADO] trava global ativa; política 365 desligada` / `[HABILITADA]`;
`[ADM]` + legenda quando a sessão está sem elevação. O visual é informativo:
**cada executor continua fazendo todas as verificações**. Operações 2, 11, 12 e
13 mostram a explicação completa antes do executor (confirmações inalteradas).
Opção inválida: mensagem curta na tela seguinte. Log: só o nome na tela
principal; o caminho completo fica nos detalhes da 7 e no relatório final.

**Cores**: ciano estrutura; branco/cinza claro leitura; verde conformidade
comprovada; amarelo atenção/pendência; vermelho falha. Sempre com texto;
marcadores ASCII; nenhum código ANSI (Write-Host por segmento). DarkGray saiu da
tela principal e da tela de configurações.

**Automação**: Corporativo/Silencioso sem saída decorativa (W1–W3); interface
doméstica com as mesmas opções (só o cabeçalho ficou compacto e a opção
inválida ganhou mensagem).

## 3. Renderização REAL do terminal

`Tests\Invoke-CapturaConsole.ps1` abre janelas **conhost.exe** com o Windows
PowerShell, redimensiona com `mode.com` e roda `Tests\Show-FixturasPainel.ps1
-Capturar`: o script principal é importado sob a sandbox, cada cenário fictício
é desenhado pelo código real (`Show-TelaPrincipal`) e o **buffer do console** é
lido célula a célula (caractere + cor). Saída em `Tests/Transcricoes/`:

- 50 transcrições `.txt`: 11 cenários × 80x30, 100x30, 120x30 e 80x24, mais
  a tela de detalhes da opção 7 (100x48) de 3 cenários;
- `galeria.html`: as mesmas capturas com as cores lidas do buffer;
- `imagens/*.png`: 6 imagens da janela (PrintWindow) — 2 cenários × 3 larguras.

Cenários (`Tests\Fixturas-Painel.ps1`, dados fictícios montados pelas funções
puras de decisão do próprio script): todos conformes; TPM não pronto; Secure
Boot desativado; UEFI aguardando reinício; gerenciado por política; acesso
negado; cache ausente; cache antigo; atualização que falhou; modo simulação;
após a opção 12.

A captura real **encontrou um defeito que os testes não pegavam**: no Windows
PowerShell 5.1, o título da coluna direita sumia (um `if` usado como expressão
desembrulhava a célula de um só segmento, e `[pscustomobject]` não tem `.Count`
no 5.1). Corrigido e coberto por R14, que falha no 5.1 com o código antigo
(`Tests/Resultados/controle-negativo-duas-colunas-ps51.json`) e passa depois.

## 4. Mudanças de compatibilidade (rc1 → rc2)

Contrato público (`Tools\Compare-Contrato.ps1`, por AST): **nenhuma diferença**
— parâmetros 13 → 13, códigos de saída 10 → 10, tarefas 15 → 15, chaves de
configuração 44 → 44. Nenhuma função de primeiro nível da rc1 foi removida
(nova baseline `Tests\baseline-funcoes-v7.4.0-rc1.txt`, 186 nomes). Inventário
de pontos de mutação inalterado (nenhum ponto novo).

| Tema | rc1 | rc2 |
|---|---|---|
| Módulo `Diagnóstico` (relatório/JSON) | sempre `CONCLUÍDO`, `Realizado=true`, sem motivo | derivado das fontes: `CONCLUÍDO`/`ConsultaCompleta` ou `PARCIAL`/`ConsultaIncompleta` com as fontes pendentes; evidências por fonte. **Códigos de saída inalterados**: nos casos em que o agregado fica PARCIAL, os módulos TPM/Secure Boot/Certificados solicitados já eram PARCIAL na rc1 |
| `$Script:Estado.Seguranca` | `RunId, TPM, SecureBoot, CertificadosUEFI` | as mesmas + `Disco, ColetadoEmUtc, ColetadoEmSeg, Origem, Rodada, Fontes, Completo, Status` |
| Novas chaves de `$Script:Estado` | — | `DiagnosticoTentativa`, `DiagnosticoRodadas`, `SolicitacaoUEFI` |
| Dependências | `Consultada=true` antes de processar; consumidor ignorava `Erro` | mais conservador: fonte com erro ou sem fontes ⇒ `[DEPENDENCIA_FONTE]` em todas as exclusões; texto de `Erro` inclui a etapa |
| SFC | primeira abertura × última conclusão | ordem das transações; evidências agora trazem `transações [SR]`, `concluídas`, `encerradas`, `conclusões órfãs`, `última transação sem encerramento` (saíram `verificação concluída:` e `encerramento registrado:`) |
| Disco no diagnóstico | falha engolida | falha registrada como AVISO (pode aumentar a contagem de avisos; não afeta código de saída) |
| Menu Técnico | 1 coluna, rótulos longos, DarkGray, log completo no cabeçalho, opção inválida silenciosa | painel + 1/2 colunas, rótulos curtos, motivos legíveis, explicação antes de 2/11/12/13, log curto, mensagem de opção inválida — **mesmos números e despachos** |
| Opção 7 | "Verificar TPM / Secure Boot / certificados UEFI (nova consulta)" | "Atualizar diagnóstico / detalhes": a mesma consulta + tela de detalhes |
| Cabeçalho das telas secundárias | 7 linhas, caminho completo do log | 2–3 linhas + nome do log |
| `Start-SystemDiagnostics` | `-Forcar`, `-Origem` | + `-SemResumo` (opcional; sem ele, comportamento igual) |
| Opção 12 — falha depois da escrita | motivo "falha ao registrar a solicitação" | motivo "solicitação REGISTRADA, mas o acompanhamento falhou…"; status e código de saída iguais |

## 5. Testes executados (este computador)

Windows 11 Pro for Workstations pt-BR, sem elevação; Windows PowerShell
5.1.26100 e PowerShell 7.6.6. Todas as suítes rodam sob a sandbox
(`Tests\Harness.ps1`): dependência não simulada reprova o caso.

| Suíte | 5.1 | 7 |
|---|---|---|
| `Invoke-TestesPainel` (nova, rc2) | 91/91 | 91/91 |
| `Invoke-TestesTelaAleatoria` (nova, rc2; 400 combinações, semente 20260926) | 6/6 | 6/6 |
| `Invoke-TestesRegressao` (rc1, inalterada) | 120/120 | 120/120 |
| `Invoke-TestesLogica` | 175/175 | 175/175 |
| `Invoke-Tests` ("Windows") | 374/374 | 374/374 |
| `Test-Launcher` (cmd.exe real, só diagnóstico) | 16/16 | 16/16 |

`Tools\Test-Pacote.ps1`: PARSER, ENCODING, VERSAO, IMPORTACAO, CODIGO,
LAUNCHER, CONFIG, BASELINE (5 baselines), **PUREZA** (novo) e MUTACAO sem
falhas; MANIFESTO conferido no empacotamento e no ZIP reextraído
(`Tools\New-Pacote.ps1`). Resultados JSON: `Tests/Resultados/`.

**Controles negativos** (mutantes deliberados, fora do pacote): renderizador
chamando `Get-CimInstance` ⇒ W3, W4 e W5 reprovam; redesenho que recoleta ⇒
M1, M2, M4, M5, M10, M12 e M13 reprovam; o código antigo das duas colunas ⇒ R14
reprova no 5.1. Arquivos `Tests/Resultados/controle-negativo-*.json`.

Defeitos da própria rc2, achados na revisão e corrigidos antes da entrega:
variável local `$hora` que sobrescrevia o parâmetro `$Hora` (o PowerShell não
diferencia maiúsculas — a linha de data/hora saía errada; teste P17); o título
da coluna direita no 5.1 (R14); e `[OK]` verde em dado antigo (P18).

### 5.1 Segunda revisão ("teste novamente à procura de erros")

O primeiro ZIP da rc2 (SHA-256 `4933333142C5412FFA31FF27D0ED1A0BB25512EA1A165743196C033EA1572335`)
foi **substituído**. Método: varredura do parser por padrões de defeito já
vistos (variável com o nome de um parâmetro em outra caixa; `.Count` sobre o
resultado de `if` usado como expressão; placeholders de `-f` sem argumento),
testes aleatórios reprodutíveis da tela (nova suíte
`Tests\Invoke-TestesTelaAleatoria.ps1`) e execução simulada dos fluxos das
opções 7 e 12, do menu doméstico e das configurações. Cada defeito ganhou
teste que FALHA no ZIP anterior e passa agora
(`Tests/Resultados/reproducao-rc2-zip-anterior-*.json`: Painel 86/91 com
G3.11, P19, R15, M17 e M15 reprovados; Tela aleatória 5/6 com T1 reprovado —
iguais em 5.1 e 7).

| # | Defeito encontrado | Correção | Teste |
|---|---|---|---|
| R2-1 | Janelas estreitas (40–59 colunas): título do programa, prefixo do painel e linhas dos detalhes passavam da largura (a varredura aleatória achou em 40, 41 e 45 colunas; 80/100/120 não eram afetadas) | bloco maior que a linha é quebrado por palavra; prefixo largo demais vai numa linha e o texto abaixo | R15, T1 |
| R2-2 | Opção 7 imprimia o painel duas vezes (resumo da coleta + detalhes) | `Start-SystemDiagnostics -SemResumo` (novo parâmetro opcional, usado só pela opção 7); preparação e interface doméstica continuam com o resumo | M17, G3.11 |
| R2-3 | Opção 12: falha no ACOMPANHAMENTO depois de a solicitação ter sido escrita era relatada como "falha ao registrar a solicitação" (texto herdado da rc1) | motivo diz "solicitação REGISTRADA, mas o acompanhamento falhou"; decidido por marcador desta execução (um registro de execução anterior não influencia); status FALHOU e código de saída mantidos | M15, M16 |
| R2-4 | Idade negativa da consulta (relógio inconsistente) era tratada como "recente" | idade negativa = desconhecida ⇒ ANTIGA | P19 |
| R2-5 | Em 80 colunas dobravam: o aviso de configuração degradada e a frase fixa do menu doméstico (esta herdada da rc1) | textos encurtados, mesmo sentido; opções e despachos inalterados | T5 (texto), captura |
| R2-6 | Nome frágil: scriptblock `$nota` e parâmetro `$Nota` de outro scriptblock na mesma função (correto por escopo, mas enganoso) | renomeado para `$novaNota` | varredura |
| — | Primeira consulta que falha sem dados anteriores não tinha caso fixo | caso acrescentado | P20 |

Analisados e mantidos (não são defeito): `$ancora` em
`Assert-NoUnsafeReparsePointChain` (rc1; normaliza o próprio parâmetro de
propósito) e `$ev` em `Get-ResultadoSfc` (parâmetro de um scriptblock interno,
escopo próprio). Na própria ferramenta de teste, dois erros meus foram
corrigidos antes de contar resultados (variável de laço que sobrescrevia a
quantidade de casos; um caso inserido no meio da preparação de outro).

## 6. NÃO TESTADO / depende de laboratório

- Sequência real de marcadores `[SR]` do CBS.log e SFC interrompido (O1–O2).
- Painel comparado com TPM, Secure Boot, Registro de Servicing e eventos TPM-WMI
  **reais**, elevado e não elevado (O4); opção 7 com WMI parado (O6).
- Opção 12 real com reinícios e confirmação posterior pela 7 (O7). Firmware,
  BitLocker, AD e Entra ID **não homologados**.
- Consoles além do conhost testado: Windows Terminal, console legado, fontes
  raster, tema claro, en-US, ARM64 (O9). As capturas deste pacote são do
  conhost com Windows PowerShell 5.1 e dados fictícios.
- Todos os cenários de laboratório da rc1 (seção N) continuam pendentes.
- Assinatura digital: **não produzida**.

## 7. Arquivos

Alterados: `Manutencao-Windows.ps1`, `Manutencao-Windows.bat` (versão),
`Config/config.json` (versão no `_esquema`), `README.md`,
`Tests/TESTES-MANUAIS.md` (seção O), `Tools/Test-Pacote.ps1` (PUREZA),
`Tools/New-Pacote.ps1` (suíte do painel).
Novos: `CHANGELOG-v7.4.0-rc2.md`, `Tests/Invoke-TestesPainel.ps1`,
`Tests/Invoke-TestesTelaAleatoria.ps1`,
`Tests/Fixturas-Painel.ps1`, `Tests/Show-FixturasPainel.ps1`,
`Tests/Invoke-CapturaConsole.ps1`, `Tests/baseline-funcoes-v7.4.0-rc1.txt`,
`Tests/Transcricoes/` e os novos JSON de `Tests/Resultados/`.
