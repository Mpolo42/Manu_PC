# CHANGELOG — v7.6.0 → v7.7.0 (módulo empacotado, telemetria sem trava, testes sobre objetos, Pester, NUnit/JUnit)

> **VERSÃO NÃO homologada em Windows real nem em Active Directory real.**
> Verificado com parser, testes com dependências simuladas (AD, perfis, contas,
> relógio e rede FICTÍCIOS), processos filhos reais (importação do módulo
> empacotado, runners do Pester, ferramentas de pacote) e o receptor HTTP local
> da 7.6 em 127.0.0.1. **Nenhuma consulta a um DC, elevação real (UAC),
> assinatura com certificado real ou envio a um coletor real foi feita**; esses
> itens estão marcados NÃO TESTADO, com roteiro nas seções W e X de
> `Tests/TESTES-MANUAIS.md`. Nada destrutivo foi executado no computador de
> desenvolvimento. Pacote sem assinatura digital (nenhum certificado de
> assinatura de código disponível aqui).

Base: `Manutencao-Windows-v7.6.0.zip` (SHA-256
`CB5E9BB01350862AFC2C24C9FD0534481F093AFD39771E5233F8D021DA284532`), preservado,
assim como a pasta `Manutencao-Windows-v7.6.0` e os ZIPs anteriores.

## 0. Pedido × entrega

| Pedido | Na 7.7.0 |
|---|---|
| Apagar as capturas de `Tests/Transcricoes/` (.png, .txt, .html, .json de resolução/cores) | **Feito.** 367 arquivos (7,3 MB, 66% da pasta do pacote 7.6.0) fora do pacote, junto com as 4 ferramentas que só serviam para produzi-las (`Invoke-CapturaConsole`, `Invoke-CapturaWindowsTerminal`, `Invoke-CapturaTelas750`, `Show-FixturasPainel`). Nenhuma suíte do gate as lia. Continuam nos ZIPs anteriores, que não foram alterados. |
| Testes sem validar texto no ecrã; asserções sobre objetos, códigos de saída e booleanos | **Feito** — seção 1. 97 casos de 8 suítes reescritos sobre o MODELO da tela (`Format-TelaPrincipal`) e sobre REGISTROS do console (um objeto por `Write-Host`), mais a preparação da TelaAleatoria. Nenhum caso removido ou renomeado; nenhum critério afrouxado (mutações: seção 10). O parser confere que nenhuma suíte do gate achata a tela ou junta a saída do console. |
| Refatoração para Pester | **Feito em 3 suítes** (decisão do solicitante): `Invoke-Tests`, `Invoke-TestesLogica` e `Invoke-TestesRegressao` (669 casos) rodam pelo Pester 3.4.0 que acompanha o Windows — seção 2. As outras 12 suítes do gate continuam no harness; todas entram no relatório consolidado NUnit/JUnit (seção 3). |
| Bundle de `Privado/*.ps1` num `ManutencaoWindows.psm1` único na release | **Feito** — seção 4. A fonte continua modular; o pacote leva só `.psd1` + `.psm1` gerado e conferido; **o gate roda sobre o pacote empacotado** (decisão do solicitante). Achado corrigido: no módulo empacotado, a verificação de assinatura veria só a entrada. |
| Telemetria assíncrona com `Start-Job`/`Start-ThreadJob` | **Não feito como pedido, por decisão do solicitante** — seção 5. Medido: os dois morrem com o processo do PowerShell (o envio, último passo antes de terminar, seria perdido) e `Start-ThreadJob` não existe no 5.1 sem instalar módulo. Entregue: envio síncrono com a **trava de execução liberada antes** e prazo padrão **2 s** (antes 5). |
| Mapear, apresentar Plano de Ação, esperar "Podes avançar" | Feito: estrutura mapeada, plano e 4 decisões apresentados; nenhuma remoção nem alteração de código antes do "Podes avançar". |

## 1. Testes sobre objetos (fim da captura de tela)

O que a tela mostra continua sendo requisito (marcadores `[BLOQUEADO]`, contas
inteiras, alinhamento, cores). O que mudou é **como** se verifica:

- **Tela** = objeto de `Format-TelaPrincipal`:
  `{Linhas, Layout, Nivel, Largura, LarguraReal, Altura, Excede, AlturaNecessaria, Paginas}`,
  em que cada linha é uma LISTA de segmentos `{T, C}` (texto e cor). As
  asserções são sobre esses objetos: segmento presente com texto/cor exatos,
  posição e coluna do segmento, largura = soma da largura de exibição de cada
  segmento, número de linhas e páginas, estrutura número / `"  "` / rótulo das
  opções, palavras de cada segmento comparadas elemento a elemento.
- **Console** = registros: `Get-RegistrosConsole` executa o bloco e devolve um
  objeto `{Texto, Cor, SemQuebra}` por `Write-Host` (o fluxo de informação do
  PowerShell). Sequências são comparadas registro a registro.
- **Proibido nas suítes do gate** (caso O1 da suíte 770, pelo parser):
  `Get-TextoLinhaTela` (achatava uma linha num texto), `-join` sobre `.T`,
  `Start-Transcript`, redirecionamento `6>&1`/`*>&1` para a saída,
  `[Console]::SetOut`. Só `Tests\TelaObjetos.ps1` lê o fluxo de informação (uma
  vez, em `Get-RegistrosConsole`).
- Auxiliares em `Tests\TelaObjetos.ps1` (novo): `Find-SegmentoTela`,
  `Get-PalavrasCampo`, `Test-TextoEmPedacos` (conta inteira quebrada entre
  segmentos e linhas — cada pedaço comparado ao trecho correspondente, nada
  juntado), `Get-OpcoesMenuTela`, `Test-LinhaBordas`, `Get-PalavrasTela`,
  `Find-SequenciaPalavras`, `Get-RegistrosConsole`, `Find-RegistroConsole`…
  Testes unitários deles: O3 e O4.

Equivalência medida por **mutação** (cópias descartáveis da fonte 7.7; a suíte
ANTIGA, da 7.6.0, que achatava a tela, e a NOVA, sobre objetos, contra o mesmo
código mutado): 32 mutações de texto, cor, alinhamento e rótulos em 7 suítes
(Rc8, Rc7, Rc6, Revisao750, AnaliseRc3, QA, Painel). Resultado: **nenhum caso
que a antiga reprovava deixou de reprovar na nova**; a nova reprovou 3 casos a
mais (W6.5 na mutação "PARCIAL" → minúsculas; W6.13 na mutação do rótulo
"Executando"; Y1.13 na mutação que remove o rótulo do IP). Uma mutação de controle (número de
build no cabeçalho, que nenhum requisito proíbe) não foi reprovada por nenhuma
das duas. Detalhe na seção 10.

## 2. Pester 3.4.0 em três suítes

- O Pester usado é o **3.4.0 que acompanha o Windows** (nada é instalado; o
  runner carrega essa versão pelo caminho e recusa rodar sem ela). A aplicação
  não depende do Pester.
- `Tests\Invoke-Tests.ps1`, `Invoke-TestesLogica.ps1` e
  `Invoke-TestesRegressao.ps1` mantêm os parâmetros e só chamam
  `Invoke-SuitePester` (`Tests\PesterSuite.ps1`, novo). Os casos estão em
  `Tests\Windows.Tests.ps1`, `Logica.Tests.ps1` e `Regressao.Tests.ps1`: o
  MESMO código de antes (carga controlada e sandbox do harness, dublês), com
  cada `Test-Caso` dentro de um `It`, e a asserção do `It`
  (`Assert-CasoPester`) feita sobre o REGISTRO do caso — condição booleana
  verdadeira e nenhuma dependência não simulada. O corpo de nenhum dos 506 casos
  literais mudou (comparação pelo parser com a 7.6.0).
- Um `Describe` por bloco de instruções, não um em volta do arquivo: o
  protótipo mostrou que, com um `Describe` envolvendo tudo, a importação do
  produto ficaria no escopo do `Describe` e os dublês do harness deixariam de
  valer.
- O runner confere **Pester × harness**: total e falhas do Pester = os do
  relatório JSON do harness. Uma violação da sandbox FORA de caso (que só o
  harness vê) reprova (P3). Saída: 0 ou 1.
- **Equivalência:** os relatórios JSON das três suítes rodadas pelo harness (forma
  7.6) e pelo Pester são idênticos (669 casos, mesmos Id, nome e resultado), no
  5.1 e no 7.
- Contrato de casos: o SHA-256 da suíte cobre runner + `.Tests.ps1`
  (`Get-HashSuite`), e a conferência de casos literais do `Test-Pacote` lê os
  dois arquivos (P4).
- Custo medido (mesmo código 7.7.0, runner da 7.6 pelo harness × runner da
  7.7 pelo Pester; melhor de 2 execuções):

  | Suíte | 5.1 harness → Pester | 7 harness → Pester |
  |---|---|---|
  | Regressao | 5,6 → 9,2 s | 3,3 → 6,0 s |
  | Logica | 3,6 → 8,2 s | 2,2 → 5,4 s |
  | Windows | 9,8 → 17,7 s | 10,4 → 15,2 s |
  | **Três suítes** | **19,0 → 35,1 s (+16 s)** | **15,9 → 26,6 s (+11 s)** |

  O acréscimo é a carga do Pester e um `Describe`/`It` por caso; o gate
  inteiro leva vários minutos por motor (a TelaAleatoria sozinha, ~10 min no
  5.1), então o impacto no empacotamento é pequeno.

## 3. Relatório consolidado NUnit 2.5 / JUnit

`Tools\Export-RelatorioTestes.ps1` (novo; o `New-Pacote` o chama depois das
suítes) gera, a partir dos JSON do gate, `Tests\Resultados\relatorio-nunit.xml`
(NUnit 2.5: edição → suíte → caso, falha com o detalhe do harness) e
`relatorio-junit.xml` (um `testsuite` por edição e suíte). Nomes dos casos:
`[Id] Nome`. Sem nome de máquina, usuário, domínio ou caminho local (R3).
`Test-Pacote -VerificarResultados` confere os dois contra os JSON (XML válido,
totais, falhas e casos por suíte e edição) e recusa qualquer outro `.xml` na
pasta (R1, R2).

## 4. Módulo empacotado (bundle)

```
FONTE (repositório)                                  PACOTE (ZIP)
Modulo\ManutencaoWindows\                            Modulo\ManutencaoWindows\
  ManutencaoWindows.psd1  FileList: psd1+psm1+21       ManutencaoWindows.psd1  FileList: psd1+psm1
  ManutencaoWindows.psm1  carrega Privado na ordem     ManutencaoWindows.psm1  GERADO: cabeçalho, 21 regiões, exportação
  Privado\01…19-*.ps1     (21 arquivos)
```

- `Tools\New-BundleModulo.ps1` (novo): lê a ordem de `$Script:ArquivosModulo`
  no `.psm1` da fonte (parser), escreve o cabeçalho
  (`$Script:ModuloEmpacotado = $true`, `$Script:ArquivosEmpacotados`), uma
  região `#region <arquivo> sha256=<hash>` … `#endregion <arquivo>` por arquivo
  com o texto **inalterado** (só BOM, quebras de linha e linhas em branco
  finais normalizadas) e a exportação protegida por
  `if ($ExecutionContext.SessionState.Module)`. Antes de terminar, confere:
  sintaxe, cada região = arquivo de origem (texto e SHA-256), mesmo número de
  funções, mesma exportação. Recusa gravar na pasta da fonte ou em pasta com
  arquivos.
- `Tools\New-Pacote.ps1`: `Test-Pacote` na fonte → **montagem** numa pasta
  temporária (`mwbuild_*`: a fonte sem o módulo, sem `SHA256SUMS.txt` e sem o
  catálogo) → bundle conferido → `Test-Pacote` no pacote montado → assinatura
  (com certificado) → **as 15 suítes nos dois motores sobre o pacote
  montado** → relatório consolidado → `SHA256SUMS.txt` → catálogo → ZIP →
  reextração e conferência. A fonte não é assinada, testada no lugar do pacote
  nem alterada (B6).
- `Tools\Test-Pacote.ps1`, grupo MODULO, no pacote empacotado: uma região por
  arquivo da lista, na ordem, cada uma com o SHA-256 que declara; sem pasta
  `Privado`; `FileList` = manifesto + módulo. Região adulterada ⇒ reprova (B2).
- `Tools\CodigoFonte.ps1`, harness e ferramentas reconhecem os dois layouts
  (`Empacotado`); o hash do código registrado nos relatórios passa a ser o do
  pacote (entrada + manifesto + `.psm1`).
- **Achado corrigido (risco do bundle).** `01-Identidade-Estado.ps1` calculava a
  raiz do módulo como `$PSScriptRoot\..` (pensado para um arquivo de `Privado`).
  No `.psm1` empacotado, `$PSScriptRoot` já é a pasta do módulo: a raiz cairia
  em `Modulo\`, `Get-ArquivosCodigoExecucao` não acharia o manifesto e a lista
  de código seria **só a entrada** — com `ExigirAssinaturaValida=true`, o módulo
  inteiro (toda a lógica) deixaria de ter a assinatura conferida, em silêncio, e
  o hash do código registrado cobriria só a entrada. Agora a raiz é a pasta que
  contém o `.psd1`, e o módulo empacotado lista entrada + manifesto + `.psm1`
  (B3, B4; a mutação que desfaz a correção reprova B3, B4 e B5).
- **Incidente de desenvolvimento (relatado).** A primeira versão do carregador
  do harness para o pacote empacotado chamava o `.psm1` por dot-source pelo
  CAMINHO; `.psm1` não é script, e o Windows abriu a cópia de ensaio
  (`%TEMP%`) no programa associado (Bloco de notas) em vez de executá-la.
  Nada do produto rodou e nada foi alterado; a janela já estava fechada quando
  verificada. Correção: o harness obtém o bloco pelo parser
  (`[Parser]::ParseFile(...).GetScriptBlock()`, que preserva `$PSScriptRoot`);
  o caso B5 confere que nenhum `.psm1` é chamado por caminho.
- Ganho medido (sem assinatura, nesta máquina): importação 596 → 555 ms no
  5.1 (~7%) e 280 → 218 ms no 7 (~22%). Com `AllSigned`, 1 arquivo de código do
  módulo a verificar em vez de 22 — não medido (sem certificado).

## 5. Telemetria: trava liberada antes do envio

Medição (um trabalho de 2 s — esperar e gravar um arquivo-marca — iniciado
logo antes de o processo de teste terminar, no 5.1 e no 7): com `Start-Job` e
com `Start-ThreadJob` a marca **nunca foi gravada** — os dois morrem com o
processo que os criou; só o processo destacado (`Start-Process`) gravou. `Start-ThreadJob` não existe no Windows
PowerShell 5.1 sem instalar o módulo `ThreadJob` (o projeto não tem
dependências). Como o envio é o último passo antes de a ferramenta terminar, um
job seria cancelado com ela e a telemetria se perderia; um processo destacado
seria outro processo levando o token e o relatório depois do fim da
ferramenta. Decisão do solicitante: **síncrono, mais rápido**:

- `16-Inicializacao.ps1`: no `finally` da entrada, `Exit-BloqueioManutencao`
  passou para ANTES de `Send-TelemetriaManutencao`. **Achado:** na 7.6, o
  caminho normal já liberava a trava antes (dentro do `Invoke-Main`), mas no
  caminho de EXCEÇÃO o envio acontecia com a trava presa — um coletor lento
  segurava outra execução da ferramenta pelo prazo inteiro (T1 reproduz; falha
  na 7.6.0).
- `TelemetriaTimeoutSegundos`: padrão **5 → 2** (faixa 1–30 mantida), no
  esquema, no `config.json` entregue e no `config.schema.json` (T2). Valor
  explícito no `config.json` do cliente continua valendo.
- O resto da telemetria não mudou (opt-in, https, token por variável de
  ambiente, mascaramento, nunca muda o código de saída).

## 6. Compatibilidade

| Situação | 7.6.0 | 7.7.0 |
|---|---|---|
| Layout do pacote | `Modulo\ManutencaoWindows\Privado\*.ps1` (21) + `.psm1` raiz | só `.psd1` + `.psm1` empacotado — regras de AppLocker/WDAC ou inventários que citam arquivos de `Privado` no endpoint precisam ser atualizados (o comportamento é o mesmo) |
| `TelemetriaTimeoutSegundos` sem valor no `config.json` | 5 s | 2 s |
| Trava durante o envio da telemetria após exceção | presa | liberada |
| `Tests\Transcricoes` e ferramentas de captura | no pacote | só nos ZIPs anteriores |
| Suítes `Invoke-Tests`, `Logica`, `Regressao` | harness | Pester 3.4.0 (mesmos parâmetros e relatório JSON; exige o Pester 3.4.0 do Windows) |

`Tools\Compare-Contrato.ps1 -FalharEmQuebra` 7.6.0 → 7.7.0: **0 quebras**; uma
diferença (padrão de `TelemetriaTimeoutSegundos`, 5 → 2). Parâmetros (13),
códigos de saída (11), tarefas (21) e chaves de configuração (63) inalterados.
Paridade: das 323 funções da 7.6.0, 321 têm o texto idêntico; as 2 alteradas
são as declaradas (V1): `Get-ArquivosCodigoExecucao` (módulo empacotado) e
`Invoke-ManutencaoWindows` (ordem trava × telemetria).

## 7. Ferramentas e harness

- Novos: `Tools\New-BundleModulo.ps1`, `Tools\Export-RelatorioTestes.ps1`,
  `Tests\PesterSuite.ps1`, `Tests\TelaObjetos.ps1`, `Tests\*.Tests.ps1` (3).
- `Tools\New-Pacote.ps1`: montagem + bundle + gate no pacote montado +
  relatório consolidado (seção 4); limpa `mwbuild_*` e `mwpkg_*` no fim.
- `Tools\Test-Pacote.ps1`: MODULO no pacote empacotado; CONTRATO com
  `Get-HashSuite` e casos literais de runner + `.Tests.ps1`.
- `Tools\Test-RelatorioSuite.ps1`: suíte `Revisao770` no gate (15 suítes);
  arquivos e hash de suíte em Pester; `Test-RelatorioConsolidado`; pasta de
  resultados exige os dois XML quando há relatórios do gate e recusa outro XML.
- `Tools\Update-ContratoSuites.ps1`: hash pela `Get-HashSuite`.
- `Tools\CodigoFonte.ps1`: layout empacotado; `Get-ArquivosFuncoesModulo`,
  `Get-ArquivoDaFuncao` (os casos localizam o arquivo pela FUNÇÃO, valendo
  para a fonte e para o pacote).
- `Tests\Harness.ps1`: carga do `.psm1` empacotado pelo parser;
  `Test-ExportacaoProtegida` (a exportação final do bundle é a única instrução
  executável aceita, e só protegida); `Test-Caso -PassThru`,
  `Get-RotuloCasoPester`, `Assert-CasoPester`.

## 8. Mudanças em testes existentes (documentadas no código com "# 7.7 —")

Comparação pelo parser, caso a caso, com a 7.6.0: **nenhum caso removido,
renomeado ou acrescentado** nas 14 suítes anteriores; casos com o corpo
alterado:

| Suíte | Casos | Motivo |
|---|---|---|
| RevisaoRc7 | Y1.1–Y1.5, Y1.7–Y1.13, Y2.2, Y2.3 (14) | tela sobre objetos |
| RevisaoRc6 | W6.1–W6.5, W6.7–W6.9, W6.11–W6.13, W6.15, W6.16 (13) | tela sobre objetos |
| RevisaoRc6 | W7.12 | o pacote fictício leva os `.Tests.ps1` e o hash é o da `Get-HashSuite` |
| RevisaoRc8 | Z3.2–Z3.4 | tela sobre objetos |
| Revisao750 | A7.4, A8.1–A8.8, A8.12 | tela sobre objetos |
| AnaliseRc3 | R3.1–R3.6, R3.8–R3.10, R3.12–R3.14, R3.16, R3.17, R4.1–R4.7 (21) | tela sobre objetos; R3.17 e o console como registros. Sem mudar o corpo: R3.15 (a preparação que compartilha com o R3.16 guarda a tela como objeto, não mais o texto juntado) e R2.17/R2.20 (o conjunto sintético do gate passou a ter os XML consolidados, agora exigidos) |
| QA | Q4.1–Q4.3, Q4.5, Q4.5b, Q4.6–Q4.9, Q4.14, Q4.16, Q4.17 (12) | tela sobre objetos |
| Painel | G3.2, G3.3, G3.6, G3.11, R1–R3, R5–R7, R9–R15, M2, M3, M7, M17, W3 (22) | tela sobre objetos; a saída do laço do menu como registros |
| TelaAleatoria | preparação (18 casos gerados) | invariantes verificados sobre os objetos da tela |
| Revisao760 | M4, P4 | console como registros (`[ERRO FATAL]`, `PREVOO\|`) |
| Revisao760 | M6, M7, M9, H6, S2, S4 | valem para a fonte e para o pacote empacotado (arquivo localizado pela função; quantidade de arquivos de código; exportação final protegida); M7 tinha uma variável de script reaproveitada (`$Script:Invalido`) — trocada por local |
| Logica, Regressao, Windows | nenhum corpo alterado (506 literais) | migração para o Pester (seção 2) |

Nenhum assert foi afrouxado. Onde o requisito era sobre o texto mostrado, o
texto continua verificado — como propriedade `T` dos segmentos do modelo, não
como captura do console.

## 9. Suíte nova `Tests\Invoke-TestesRevisao770.ps1` (21 casos)

B módulo empacotado (6: bundle conferido contra a fonte; região adulterada
reprova no `Test-Pacote` real; importação REAL em processo filho com raízes
certas e código verificado = entrada + manifesto + `.psm1`; `.psm1` com
assinatura inválida reprova; harness carrega pelo parser; ordem das etapas do
`New-Pacote`) · T telemetria (3: trava liberada antes do envio no caminho de
exceção, com a definição REAL de `Exit-BloqueioManutencao` sobre um mutex
fictício; prazo 2 s; ordem no `finally` pelo parser) · P Pester (4: estrutura
das três suítes; runner reprova caso que falha; runner reprova violação fora de
caso; contrato cobre `.Tests.ps1`) · R relatórios (3: NUnit/JUnit válidos com
caracteres especiais; adulteração e XML estranho reprovados; sem dados
pessoais) · O objetos (4: nenhuma suíte achata a tela; capturas e ferramentas
fora do pacote e não referenciadas; auxiliares positivos e negativos;
registros do console) · V paridade com a 7.6.0 (1).

## 10. Resultados

Suítes do gate (Windows PowerShell 5.1.26100.9568 e PowerShell 7.6.6, processos
limpos, SEM `NO_COLOR` no ambiente), rodadas pelo `New-Pacote` **sobre o pacote
empacotado** — código = entrada + manifesto + `.psm1`, SHA-256 agregado
`46E029E7FA51D28FB13D74F485D0E24C5E30DD9E23991501DC59BD2240557579`
(`.psm1` empacotado `649B3D2B7035B30FF2A0467FAF2BC99CFD0ED66CEF053BE0A1F6DFDE4A4CAFDC`); entrada `0A3679246B49230261CB4DC12557EDC33F0E2BF0D877D97C7238AB1A744AE974`; launcher `37D801388D53BE89CA14C29ED04328546E2E3F18D07D51F2EC17FCD0D72BAEFE`. Os JSON e os
XML de `Tests\Resultados` são os regerados pelo `New-Pacote`. As mesmas 15
suítes rodaram antes na fonte modular (gate de desenvolvimento), também sem
falhas depois da correção do V6.4 (abaixo).

| Suíte | Casos | 5.1 | 7 |
|---|---|---|---|
| Revisao770 (nova) | 21 | 21/21 | 21/21 |
| Revisao760 | 57 | 57/57 | 57/57 |
| Revisao750 | 79 | 79/79 | 79/79 |
| RevisaoRc8 | 29 | 29/29 | 29/29 |
| RevisaoRc7 | 18 | 18/18 | 18/18 |
| RevisaoRc6 | 82 | 82/82 | 82/82 |
| RevisaoRc5 | 27 | 27/27 | 27/27 |
| AnaliseRc3 | 70 | 70/70 | 70/70 |
| QA | 67 | 67/67 | 67/67 |
| Painel | 91 | 91/91 | 91/91 |
| TelaAleatoria | 18 | 18/18 | 18/18 |
| Regressao (Pester) | 120 | 120/120 | 120/120 |
| Logica (Pester) | 175 | 175/175 | 175/175 |
| Windows (Pester) | 374 | 374/374 | 374/374 |
| Launcher | 16 | 16/16 | 16/16 |
| **Total** | **1244** | **1244** | **1244** |

Relatório consolidado: 30 suítes × edição, 2 488 casos, 0 falhas, conferido
contra os JSON. Contrato de casos: 15 suítes, 1 244 casos (+21 da Revisao770;
nenhum caso removido ou renomeado nas 14 anteriores). `Tools\Test-Pacote.ps1`:
na fonte, 313 verificações estruturais e 436 com `-VerificarResultados`, 0
falhas; no pacote empacotado, 250 verificações estruturais (MODULO 11/11; menos arquivos de código
que a fonte), 564 com `-VerificarManifesto` (MANIFESTO 314/314: 157 arquivos) e
375 com `-VerificarResultados` (CONTRATO 48/48, RESULTADOS 77/77), 0 falhas; na
cópia reextraída do ZIP, 689 verificações, 0 falhas. ZIP: 158 entradas, ~1,2 MB
(7.6.0: 533 arquivos, 5,57 MB). Contrato público: seção 6.

**Controle negativo** (a suíte nova contra o código da 7.6.0;
`Tests\Resultados\controle-negativo-760-Invoke-TestesRevisao770-*.json`): 5.1 =
0 PASS / 21 FAIL; 7 = 0 PASS / 21 FAIL; a pasta da 7.6.0 ficou intacta. Ressalva,
como na 7.6.0: só T1, T2, T3 e O2 reproduzem COMPORTAMENTO da 7.6.0 (T1:
ordem medida "envio com a trava presa → liberação"; na 7.7.0, "liberação →
envio com a trava livre"; T2: padrão 5; T3: ordem no `finally`; O2: capturas
no pacote). Os demais falham pela AUSÊNCIA das ferramentas da 7.7 (bundle,
Pester, relatório, auxiliares de objetos, impressão da 7.6.0). O que cada caso
detecta foi medido com mutações.

**Mutações da suíte 770** (cópias descartáveis da árvore 7.7.0; cada mutante
desfaz UMA mudança):

| Mutante | Casos que reprovaram |
|---|---|
| telemetria enviada antes de liberar a trava | T1, T3 |
| prazo padrão de volta a 5 s | T2 |
| raiz do módulo calculada como na 7.6 | B3, B4, B5 |
| harness carrega o `.psm1` sem `$PSScriptRoot` | B5 |
| `New-Pacote` rodando as suítes na FONTE | B6 |
| `Test-Pacote` sem conferir o SHA-256 das regiões | B2 |
| runner do Pester sem conferir Pester × harness | P3 |
| hash da suíte só do runner (sem `.Tests.ps1`) | P4 |
| validação do relatório consolidado desligada | R2 |
| uma suíte volta a achatar a tela | O1 |
| `Tests\Transcricoes` de volta | O2 |
| função alterada sem declaração | V1 |
| atalho do módulo empacotado retirado de `Get-ArquivosCodigoExecucao` | nenhum — **mutante equivalente**: sem o atalho a lista sai igual (o `.psm1` empacotado não declara `$Script:ArquivosModulo`, então nenhum arquivo de `Privado` é acrescentado); o atalho fica como defesa explícita |

Dois mutantes do primeiro roteiro não exercitavam o que diziam (texto que não
casava; troca na inicialização de `$okB` em vez da conferência) — corrigidos no
roteiro e repetidos: T2 e B2 reprovaram.

**Mutações da tela (suíte antiga × nova):** 32 mutantes em Rc8 (2), Rc7 (6),
Rc6 (6), Revisao750 (6), AnaliseRc3 (6), QA (2) e Painel (4); 31 reprovados
pelas duas, nenhum perdido pela nova, 3 casos a mais na nova (seção 1) e a
mutação de controle não reprovada por nenhuma. Uma linha "nova mais fraca" do
roteiro (R10 do Painel) era expectativa errada do próprio roteiro — o R10 usa
uma mensagem fornecida pelo teste — e foi descartada depois de conferida.

**Achados corrigidos durante a rodada:**

- **Assinatura no módulo empacotado** e **trava no caminho de exceção** —
  seções 4 e 5.
- **V6.4 (Rc5) reprovou a limpeza reescrita do `New-Pacote`**: eu tinha trocado a
  remoção explícita da pasta de estágio por um laço sobre as pastas
  temporárias; o contrato exige `Remove-Item -LiteralPath $stage` no `finally`
  do bloco do ZIP. Restaurada a forma explícita (e a montagem removida com a
  mesma validação); o teste não foi mexido.
- **Codificação**: a suíte nova tinha 402 quebras de linha LF soltas; o
  `Test-Pacote` (ENCODING) reprovou. Normalizada para CRLF e rodada de novo nos
  dois motores — nenhum relatório de um arquivo diferente foi aproveitado.
- **Conversão das suítes**: na Rc7, blocos colados ("}Test-Caso") baixaram a
  contagem de 18 para 11 casos — a contagem acusou antes do gate; uma lista de
  UM padrão virava texto (desenrolamento do PowerShell) em
  `Get-PosicoesSequenciaPalavras` — corrigido com `@()`; no M4 (760), uma
  verificação de COR que eu tinha acrescentado falhava com `NO_COLOR` (o
  adaptador não aplica cor, por convenção) — retirada: o caso original só
  verificava o texto.
- **Conjunto sintético do gate** (R2.17/R2.20 da AnaliseRc3): passou a gerar os
  XML consolidados, agora exigidos pela validação da pasta.
- **Bloco de notas** no ensaio do bundle — seção 4.

Ambiente: `NO_COLOR=1` está definido nesta máquina; o gate e o `New-Pacote`
rodaram com a variável removida do processo (o adaptador de cor obedece a
`NO_COLOR` e alguns casos verificam cor). Telemetria: só o receptor local da
7.6 em 127.0.0.1; nenhum dado saiu da máquina.

## 11. Limites (NÃO TESTADO)

- **`AllSigned` com o módulo empacotado e o certificado da organização**
  (assinatura real do `.psm1`, carimbo de tempo, recusa de `.psm1` alterado) —
  roteiro X1. A verificação foi feita só com dublês de
  `Get-AuthenticodeSignature`.
- **Prazo real de 2 s** contra um coletor lento e a segunda execução durante o
  envio — X2 (o caso T1 prova a ordem com dublês).
- **Pester 3.4.0 em endpoints limpos** (Windows 10 e 11) e convivência com um
  Pester 5 instalado no perfil — X3. Aqui: Windows 11 Pro for Workstations,
  Pester 3.4.0 do sistema.
- **Importação do relatório NUnit/JUnit num CI real** — X4.
- Pacote empacotado no endpoint (cópia, `.bat`, Simulação) — X0.
- Tudo o que era NÃO TESTADO na 7.6.0 continua (seções V e W).
- PSScriptAnalyzer não executado.

## 12. Observações (não corrigidas nesta versão)

- Em 25 colunas, o texto "Local >180 dias com backup" das políticas sai em
  ciano (cor do rótulo da linha anterior) — comportamento já presente na 7.6.0,
  visto ao reescrever os casos sobre objetos; a tela não muda nesta versão.
- As suítes em Pester são mais lentas que no harness (seção 2).

## 13. Arquivos

Novos: `CHANGELOG-v7.7.0.md`, `Tools\New-BundleModulo.ps1`,
`Tools\Export-RelatorioTestes.ps1`, `Tests\PesterSuite.ps1`,
`Tests\TelaObjetos.ps1`, `Tests\Windows.Tests.ps1`, `Tests\Logica.Tests.ps1`,
`Tests\Regressao.Tests.ps1`, `Tests\Invoke-TestesRevisao770.ps1`,
`Tests\baseline-funcoes-v7.6.0.txt`, `Tests\impressao-funcoes-v7.6.0.json`,
`Tests\Resultados\relatorio-nunit.xml`, `Tests\Resultados\relatorio-junit.xml`,
`Tests\Resultados\controle-negativo-760-Invoke-TestesRevisao770-{ps51,ps7}.json`.
Removidos do pacote: `Tests\Transcricoes\` (367 arquivos),
`Tests\Invoke-CapturaConsole.ps1`, `Tests\Invoke-CapturaWindowsTerminal.ps1`,
`Tests\Invoke-CapturaTelas750.ps1`, `Tests\Show-FixturasPainel.ps1`; no
pacote, `Modulo\ManutencaoWindows\Privado\` (empacotado no `.psm1`).
Alterados: `Privado\01-Identidade-Estado.ps1`, `02-Configuracao.ps1`,
`04-Ambiente-Privilegios.ps1`, `16-Inicializacao.ps1`, versão (entrada,
manifesto, `.bat`), `Config\config.json`, `Config\config.schema.json`,
`README.md` (seção 0.77 e estrutura), `Tests\TESTES-MANUAIS.md` (seção X),
`Tests\Harness.ps1`, os runners das três suítes em Pester, as suítes da seção
8, as ferramentas da seção 7, `Tests\contrato-suites.json`, relatórios de
`Tests\Resultados` e `SHA256SUMS.txt`.
