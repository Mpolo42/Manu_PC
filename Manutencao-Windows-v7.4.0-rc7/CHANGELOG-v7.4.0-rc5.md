# CHANGELOG — v7.4.0-rc4 → v7.4.0-rc5 (revisão geral do código)

> **REVISÃO CANDIDATA — NÃO homologada em Windows real.** Tudo foi verificado com
> parser, testes com dependências simuladas e duas execuções reais do ponto de
> entrada que abortam na validação da configuração (log em pasta temporária).
> Nada destrutivo foi executado no computador de desenvolvimento. O pacote não
> tem assinatura digital.

Base: `Manutencao-Windows-v7.4.0-rc4.zip` (SHA-256
`CE899B11762BD72B3E63DC61D46B8FB499DF6A22A56E01C0D44E32AC35954BCE`; script
`EF46C91D917BF01C9CF0A099604656F5E9CAFB28BABF0B9DE6366165C1F79F94`), preservado.
Trabalho numa cópia (`Manutencao-Windows-v7.4.0-rc5/`).

## 1. Método

- leitura integral do script principal (9 000 linhas), do launcher, do harness e
  das ferramentas (`Test-Pacote`, `New-Pacote`, `Test-RelatorioSuite`);
- varredura por AST: `break`/`continue` em pipeline, cmdlets de arquivo sem
  `-LiteralPath`, regex vinda de variável, datas dependentes de cultura, uso de
  `$Matches`, `$null` à direita, pontos de mutação; varredura das suítes por
  asserções que não podem falhar (nenhuma encontrada);
- cada falha confirmada ganhou um caso na suíte nova
  `Tests\Invoke-TestesRevisaoRc5.ps1`. Esses casos **falham na rc4** (controle
  negativo) e **passam na rc5**.

## 2. Falhas corrigidas — script principal

| ID | Onde | Severidade | rc4 | rc5 | Caso |
|---|---|---|---|---|---|
| A7 | `Show-Configuracoes` | **alta** (disponibilidade) | "99999999999" em Dias ou Horas passava no `^\d+$`; o `[int]` lançava e, como a opção 10 não roda sob `Invoke-ComProtecao`, a ferramenta inteira encerrava com ERRO FATAL (código 1) | `ConvertTo-InteiroNaFaixa` (pura, nunca lança) com as faixas do esquema; opção 10 também sob `Invoke-ComProtecao` | V1.8–V1.10 |
| A1 | `Import-AppConfig` | média | `DiasInatividade: 99999999999` no config.json: exceção de conversão, código **1** em vez de configuração inválida (**7**); no PS 7 todo inteiro JSON é Int64 | faixa conferida como `[long]` antes do cast; inteiro além de Int64 (BigInteger no 7, decimal no 5.1) é "fora da faixa" | V1.1–V1.3 + execução real |
| A5 | `Expand-Selecao` | média | "99999999999" lançava (a opção 5 terminava como FALHOU); "1-2000000000" montava 2 bilhões de itens (travamento/memória) | parse limitado; intervalo recortado a [1, N] antes de expandir | V1.4–V1.7 |
| A3 | `Get-SystemInformation`, `Start-Logging`, `Start-SystemDiagnostics` | baixa-média | "Contexto execução" do log de auditoria vinha de `USERDOMAIN\USERNAME`, que quem inicia o processo pode definir; sob SYSTEM saía `WORKGROUP\PC$` | conta do **token** (`ContaExecucao`), a mesma fonte do cabeçalho "Executando como"; sem token => "não identificado" | V2.1–V2.2 + execução real |
| A8 | `Get-MotivosContaSemPerfil` | baixa | sessão sem SID (fonte auxiliar `query.exe`) não casava por nome: a conta aparecia "ELEGÍVEL E AUTORIZADA" na lista e na confirmação "EXCLUIR n" e só a revalidação barrava | `Test-SessaoCorresponde` (pura), fonte única das três verificações | V3.4 |
| A9 | `Test-ProtectedUser`, `Remove-ContaLocalSemPerfil` | baixa | sessão sem SID só casava com nome idêntico à pasta; "joao.EMPRESA"/"joao.000" ficavam sem `[SESSAO]` | nome igual OU pasta `<nome>.<sufixo>`; só acrescenta proteção; com SID, só o SID decide | V3.1–V3.3 |
| A10 | `Invoke-GestaoUsuarios` | baixa | status da opção 5 vinha de contadores GLOBAIS: uma falha anterior na mesma sessão (ex.: opção 13) deixava uma exclusão bem-sucedida como PARCIAL | status pelos deltas desta execução (como já fazia a política 365) | V4.2–V4.3 |
| A6 | `Invoke-GestaoUsuarios`, `Confirm-UserDeletion` | baixa (5.1) | com UM perfil selecionado, `[pscustomobject].Count` é vazio no Windows PowerShell 5.1: `UsuariosSelecionados = $null` no relatório e no JSON | `@(...)` antes de contar | V4.1 |
| A11 | `Get-SessoesQueryUser` | baixa | sessão desconectada (sem SESSIONNAME) deslocava as colunas: o "estado" era o tempo ocioso | ID numérico na 2ª coluna é detectado | V3.5 |
| A12 | `Get-ResultadoSfc` | baixa | `[int]` sobre `\d+` do CBS.log: número enorme lançava | "não zero" por regex | V5.1–V5.2 |
| A2/A4 | `Test-ConfigCoerencia`, `Clear-Prefetch` | baixa (texto) | "LimparPrefetch=true (padrão da 7.2.0)" e "habilitado por padrão desde a 7.2.0", mas o padrão é false desde a 7.4.0 | textos corrigidos | — |

## 3. Falhas corrigidas — ferramentas de empacotamento

| ID | Onde | rc4 | rc5 | Caso |
|---|---|---|---|---|
| T1 | `New-Pacote` | exceção no meio da compressão deixava um ZIP truncado no destino: parecia entregável e bloqueava a próxima geração ("O ZIP já existe"); a pasta de estágio vazava | etapas 5–6 transacionais: qualquer falha remove o ZIP criado por esta execução; o estágio sai no `finally` (caminho validado) | V6.4 (parser) |
| T2 | `Test-Pacote`, `New-Pacote` | `Get-ChildItem` sem `-Force`: arquivo **oculto** acrescentado a uma pasta de pacote passava por `-VerificarManifesto` | `-Force` no manifesto, na verificação, no PARSER/ENCODING e no ZIP | V6.1 |
| T3 | `Test-Pacote` | se o processo do Windows PowerShell 5.1 não respondesse, o grupo PARSER (5.1) não criava verificação alguma e passava | verificação explícita "5.1 analisou todos os .ps1" | V6.3 |
| T4 | `Test-Pacote` | com `-Raiz` apontando para outro pacote, carregava o validador de resultados DO PACOTE VERIFICADO (uma cópia permissiva aprovava relatório inválido) | usa o validador da própria ferramenta (como já fazia com o harness) | V6.2 |

## 4. Verificado sem mudança

- `Invoke-OperacaoLonga` não trata barra final dentro de aspas, mas todos os
  chamadores usam constantes sem espaço (`chkdsk C: /scan`, DISM, `sfc`).
- `Invoke-NativeCommand` usa `& $exe @Argumentos`; o robocopy recebe caminhos
  normalizados sem barra final.
- Padrões de regex vindos de variável: montados pelo próprio script
  (`[regex]::Escape` ou constante).
- Launcher: nenhuma falha nova; os limites do CMD continuam documentados.
- Harness: guardas, remoção validada da pasta temporária e caso estrito
  conferidos.

## 5. Compatibilidade

- `Tools\Compare-Contrato.ps1` rc4 → rc5: **0 diferenças** (13 parâmetros, 10
  códigos de saída, 15 tarefas, 44 chaves de configuração).
- Funções: 235 → 237 (novas e puras: `ConvertTo-InteiroNaFaixa`,
  `Test-SessaoCorresponde`). Nova baseline `Tests\baseline-funcoes-v7.4.0-rc4.txt`:
  nenhuma função da rc4 sumiu.
- Inventário de pontos de mutação (`Tools\pontos-de-mutacao.json`): inalterado.
- Mudanças de comportamento, todas documentadas acima: status da opção 5 por
  execução; "Contexto execução" do log pela conta do token (novo campo
  `ContaExecucao` em `Get-SystemInformation`; `Usuario`/`Dominio` também vêm do
  token quando legível); `[SESSAO]` mais abrangente para sessões sem SID;
  `Test-Pacote` passa a exigir no manifesto também os arquivos ocultos; o gate
  tem **9 suítes** (nova: `RevisaoRc5`).

## 6. Resultados

Suítes (Windows PowerShell 5.1.26100 e PowerShell 7.6.6, processos limpos):

| Suíte | Casos | 5.1 | 7 |
|---|---|---|---|
| RevisaoRc5 (nova) | 27 | 27/27 | 27/27 |
| AnaliseRc3 | 70 | 70/70 | 70/70 |
| QA | 67 | 67/67 | 67/67 |
| Painel | 91 | 91/91 | 91/91 |
| TelaAleatoria | 18 | 18/18 | 18/18 |
| Regressao | 120 | 120/120 | 120/120 |
| Logica | 175 | 175/175 | 175/175 |
| Windows | 374 | 374/374 | 374/374 |
| Launcher | 16 | 16/16 | 16/16 |

Varredura da saída completa das 18 execuções: **zero** linhas de erro fora dos
casos.

**Controle negativo** (a suíte nova contra o script e as ferramentas da rc4;
`Tests\Resultados\controle-negativo-rc4-Invoke-TestesRevisaoRc5-*.json`):
5.1 = 7 PASS / 20 FAIL; 7 = 8 PASS / 19 FAIL. Os PASS são exatamente os casos
"Positivo" (comportamento que precisava continuar igual). O V4.1 passa na rc4
sob o PowerShell 7 porque a falha A6 só existe no 5.1.

Esperado × obtido (rc4 5.1 / 7 → rc5 5.1 / 7):

| Caso | Tipo | Verificação | rc4 | rc5 |
|---|---|---|---|---|
| V1.1 | Reproducao | config.json: DiasInatividade = 99999999999 => erro de configuração (faixa), sem exceção | FAIL / FAIL | PASS / PASS |
| V1.2 | Regressao | config.json: inteiro além de Int64 => "fora da faixa", não "fracionário"/"sem aspas" | FAIL / FAIL | PASS / PASS |
| V1.3 | Positivo | config.json: 3.0 continua "não fracionário"; 90 continua aceito | PASS / PASS | PASS / PASS |
| V1.4 | Reproducao | Seleção de perfis: "99999999999" e "1-99999999999" não lançam | FAIL / FAIL | PASS / PASS |
| V1.5 | Reproducao | Seleção de perfis: "1-2000000" com 5 perfis é recortado antes de expandir (< 3 s) | FAIL / FAIL | PASS / PASS |
| V1.6 | Positivo | Seleção de perfis: listas, intervalos, recorte, invertido, lixo e duplicatas como na rc4 | PASS / PASS | PASS / PASS |
| V1.7 | Reproducao | Tela de seleção: "99999999999" => "Entrada inválida"; X ainda cancela | FAIL / FAIL | PASS / PASS |
| V1.8 | Reproducao | Configurações: "99999999999" em Dias e Horas recusado sem exceção | FAIL / FAIL | PASS / PASS |
| V1.9 | Positivo | Configurações: 0 e 3651 dias; 8761 horas continuam recusados | PASS / PASS | PASS / PASS |
| V1.10 | Regressao | Menu: exceção dentro de Configurações vira módulo FALHOU e o menu continua | FAIL / FAIL | PASS / PASS |
| V1.11 | Regressao | ConvertTo-InteiroNaFaixa nunca lança | FAIL / FAIL | PASS / PASS |
| V2.1 | Reproducao | Conta de execução do token mesmo com USERNAME/USERDOMAIN alterados | FAIL / FAIL | PASS / PASS |
| V2.2 | Contrato | Cabeçalho do log e diagnóstico usam ContaExecucao | FAIL / FAIL | PASS / PASS |
| V3.1 | Reproducao | Pasta "joao.EMPRESA" + sessão sem SID "joao" => [SESSAO] | FAIL / FAIL | PASS / PASS |
| V3.2 | Positivo | Sessão com SID de outra conta / nome só parecido => sem [SESSAO] | PASS / PASS | PASS / PASS |
| V3.3 | Positivo | SID do perfil / nome igual sem SID => [SESSAO] | PASS / PASS | PASS / PASS |
| V3.4 | Reproducao | Política 365: conta sem perfil com sessão sem SID => [SESSAO] na lista de alvos | FAIL / FAIL | PASS / PASS |
| V3.5 | Reproducao | query.exe: sessão desconectada => estado "Disc" | FAIL / FAIL | PASS / PASS |
| V4.1 | Regressao | UM perfil selecionado => UsuariosSelecionados = 1 | FAIL / PASS | PASS / PASS |
| V4.2 | Reproducao | Opção 5 bem-sucedida => CONCLUÍDO mesmo com falha anterior na sessão | FAIL / FAIL | PASS / PASS |
| V4.3 | Positivo | Falha nesta execução continua FALHOU | PASS / PASS | PASS / PASS |
| V5.1 | Reproducao | CBS.log "Repairing 99999999999 components" => Corrigido, sem exceção | FAIL / FAIL | PASS / PASS |
| V5.2 | Positivo | "Repairing 0/000 components" continua não sendo reparo | PASS / PASS | PASS / PASS |
| V6.1 | Reproducao | Arquivo oculto fora do manifesto reprova | FAIL / FAIL | PASS / PASS |
| V6.2 | Reproducao | Validador permissivo dentro do pacote verificado não é usado | FAIL / FAIL | PASS / PASS |
| V6.3 | Regressao | Parser 5.1 cobre todos os .ps1 (verificação explícita) | FAIL / FAIL | PASS / PASS |
| V6.4 | Contrato | New-Pacote: ZIP criado dentro de try/catch/finally transacional | FAIL / FAIL | PASS / PASS |

**Execuções reais do ponto de entrada** (processo limpo, `-Modo Auditoria
-Silencioso -NaoPausar`, log em pasta temporária; a execução aborta na validação
da configuração, antes de qualquer operação):

| Cenário | rc4 (5.1 / 7) | rc5 (5.1 / 7) |
|---|---|---|
| `-ConfigPath` com `DiasInatividade: 99999999999` | código **1**, "[ERRO FATAL] Não é possível converter..." | código **7**, log "CONFIGURAÇÃO: 'DiasInatividade' deve estar entre 1 e 3650" |
| `USERNAME=conta-falsa`, `USERDOMAIN=DOMINIO-FALSO` (config fora da faixa para abortar) | log "Contexto execução ..: DOMINIO-FALSO\conta-falsa" | log "Contexto execução ..: <conta do token>" |

## 7. Limites (NÃO TESTADO) e riscos residuais

- Nada foi homologado em Windows real; continuam pendentes as seções N, O, P e Q de
  `Tests/TESTES-MANUAIS.md`. A seção **R** acrescenta o roteiro desta revisão
  (query.exe com RDP desconectado em pt-BR e en-US, log sob SYSTEM e RunAs,
  entradas enormes no console real, empacotamento com arquivo bloqueado).
- O formato da saída do `query.exe` é localizado; a detecção de ID numérico
  cobre as colunas, não o texto do estado.
- `Test-SessaoCorresponde` pode proteger a mais (ex.: sessão sem SID "joao"
  protege também a pasta "joao.silva"). A escolha é deliberadamente
  conservadora.
- Transcrições e imagens em `Tests/Transcricoes` são da rc4 e mostram
  "v7.4.0-rc4" no cabeçalho. O desenho da tela não mudou (funções puras da tela
  intactas; suítes de Painel e Tela aleatória aprovadas).
- PSScriptAnalyzer não foi executado (não instalado).
- Sem assinatura Authenticode.

## 8. Arquivos

Novos: `CHANGELOG-v7.4.0-rc5.md`, `Tests\Invoke-TestesRevisaoRc5.ps1`,
`Tests\baseline-funcoes-v7.4.0-rc4.txt`,
`Tests\Resultados\controle-negativo-rc4-Invoke-TestesRevisaoRc5-{ps51,ps7}.json`
e os relatórios do gate da suíte nova.
Alterados: `Manutencao-Windows.ps1`, `Manutencao-Windows.bat` (versão),
`Config\config.json` (versão), `README.md`, `Tests\TESTES-MANUAIS.md`,
`Tests\Invoke-TestesAnaliseRc3.ps1` (rótulo do R2.17 sem número fixo de suítes),
`Tools\Test-Pacote.ps1`, `Tools\New-Pacote.ps1`, `Tools\Test-RelatorioSuite.ps1`
(suíte nova no gate) e os relatórios de `Tests\Resultados`.
