# CHANGELOG — v7.5.0 → v7.6.0 (arquitetura em módulo, pré-voo, coleta paralela, hook, telemetria, assinatura)

> **VERSÃO NÃO homologada em Windows real nem em Active Directory real.**
> Verificado com parser, testes com dependências simuladas (AD, perfis, contas,
> relógio e rede FICTÍCIOS; espiões de UAC, LDAP e envio), processos filhos
> reais (importação do módulo, launcher, hook) e um receptor HTTP local em
> 127.0.0.1. **Nenhuma consulta a um DC, elevação real (UAC), assinatura com
> certificado real ou envio a um coletor real foi feita**; esses itens estão
> marcados NÃO TESTADO e têm roteiro na seção W de `Tests/TESTES-MANUAIS.md`.
> Nada destrutivo foi executado no computador de desenvolvimento. O hook de
> commit NÃO foi instalado em nenhum repositório real. Pacote sem assinatura
> digital (nenhum certificado de assinatura de código disponível aqui).

Base: `Manutencao-Windows-v7.5.0.zip` (SHA-256
`D39820B98204F77FC5E995F468266EDDA069362191382E6B761A39B37A35BDFD`; script
`14453718CB27F38629A24A91422C6A64AD6A9E61C8B88B69B3EF7583C876F1F1`), preservado.

## 0. Pedido × entrega

| Pedido | Na 7.6.0 |
|---|---|
| Módulo (`.psm1`/`.psd1`) | **Feito** — seção 1. A lógica da manutenção não mudou (paridade verificada função a função). |
| Pré-voo fail-fast (admin/UAC, AD, TPM) com erro em JSON | **Feito** — seção 2. Aborta **só quando a tarefa pedida depende do requisito** (decisão do solicitante); TPM é informativo (nenhuma tarefa depende dele). Código de saída NOVO **10**. |
| Elevação | **Feito** — seção 3: `Tudo` sem admin no Corporativo aborta (2); no menu, opção `[ADM]` oferece o UAC. |
| Cache com TTL / SHA256SUMS | **Sem mudança, por decisão** ("não persistir"): o diagnóstico continua só em memória, com a validade de 30 min que já existia (relógio monotônico; "Consulta ANTIGA … use 7" quando vence) e é refeito a cada abertura. "Cache Antigo"/"Cache Ausente" são estados corretos da tela, não erros. O `SHA256SUMS.txt` confere a integridade do pacote (não de dados coletados) e continua. |
| `ForEach-Object -Parallel` / ThreadJobs | **Feito no PowerShell 7** (seção 4). No 5.1 continua sequencial: `ThreadJob` não vem no Windows PowerShell 5.1 (exigiria instalar módulo da Galeria — o requisito do projeto é "nenhuma dependência"). |
| Hook de pre-commit (Test-Pacote + Compare-Contrato) | **Feito** — seção 5. Entregue, NÃO instalado (o solicitante publica o projeto). |
| Telemetria (Invoke-RestMethod para Zabbix/Loki/Elastic) | **Feito, genérico e opt-in** — seção 6 (nenhum destino definido ainda). |
| Assinatura de código no New-Pacote | **Feito** — seção 7. Não exercitado com certificado real. |
| Migração para Pester, testes orientados a objeto sem screen scraping, relatório NUnit/JUnit consolidado | **Adiado para a 7.7.0** (decisão do solicitante). Nenhuma suíte foi convertida nesta versão; o Pester usado será o 3.4.0 que acompanha o Windows. |

## 1. Arquitetura em módulo

```
Manutencao-Windows.ps1                      entrada fina (ajuda, parâmetros, -DiagnosticoLauncher, importa o módulo e devolve o código)
Modulo\ManutencaoWindows\
  ManutencaoWindows.psd1                    manifesto: versão 7.6.0, PS 5.1+ Desktop/Core, FunctionsToExport explícito, FileList
  ManutencaoWindows.psm1                    carrega Privado\*.ps1 NA ORDEM declarada ($Script:ArquivosModulo) e exporta
  Privado\01-Identidade-Estado.ps1 … 16-Inicializacao.ps1   as seções do script 7.5.0, sem alteração de lógica
  Privado\17-PreVoo-Elevacao.ps1            novo (seções 2 e 3)
  Privado\18-Coleta-Paralela.ps1            novo (seção 4)
  Privado\19-Telemetria.ps1                 novo (seção 6)
```

- **Estado único:** o `.psm1` carrega os arquivos por dot-source, então todo o
  `$Script:` (configuração, estado, estatísticas, log) continua compartilhado
  como no arquivo único. `Invoke-ManutencaoWindows` publica os parâmetros da
  entrada no escopo do módulo — as funções continuam lendo `$Modo`,
  `$Silencioso`, `$NaoPausar`… como antes.
- **Exportadas (9):** `Invoke-ManutencaoWindows` e as funções PURAS de decisão
  (`Get-DecisaoPoliticaPerfil`, `Get-AutorizacaoRegra`,
  `Get-AvaliacaoUsoLocal`, `Get-LimiteInatividadeMesesUtc`,
  `Get-AvaliacaoAtividadeAD`, `Get-AvaliacaoPrivilegioAD`, `Get-MapaCores`,
  `Get-RazaoContraste`). Executores (limpeza, remoção, backup, LDAP) ficam
  internos.
- **Arquivos do módulo só DEFINEM** (funções e atribuições): nada roda ao
  importar — verificado pelo parser (M9) e pelo harness.
- **Paridade com a 7.5.0:** das 302 funções da 7.5.0, **292 têm o texto
  idêntico** e 10 foram alteradas, cada uma declarada e justificada na suíte
  nova (M10 reprova alteração não declarada e declaração sem alteração):
  `Request-Elevacao` (relança a ENTRADA), `Test-AssinaturaScript` (confere
  todos os arquivos de código), `Write-JsonReport` (hash do código e pré-voo),
  `Invoke-Main` (pré-voo e encerramento por elevação), `Start-CorporateRun`
  (tarefas efetivas de fonte única), `Get-ExitCodeFinal` (código do pré-voo),
  `Show-MenuTecnico` (UAC nas opções `[ADM]`), `Read-LastLogonDC` e
  `Get-EvidenciaAtividadeAD` (bloco LDAP compartilhado e lote paralelo),
  `Import-AppConfig` (tipos `url` e `identificador`). 21 funções novas.
- **Hash do código** (relatório JSON, gate, `Test-Pacote`): SHA-256 das linhas
  `caminho-relativo|SHA256` de entrada + manifesto + módulo + Privado, na ordem
  do `.psm1` — o MESMO cálculo no produto (`Get-HashCodigoExecucao`) e nas
  ferramentas (`Tools\CodigoFonte.ps1`), verificado em M6.
- **Assinatura exigida por política** (`ExigirAssinaturaValida`): todos os
  arquivos de código são conferidos; um só inválido reprova (código 9).
- Sem o módulo (cópia só do `.ps1`): `[ERRO FATAL] Módulo da ferramenta não
  carregado`, código 1; `-DiagnosticoLauncher` continua respondendo sem o
  módulo (o launcher é testável isolado).

## 2. Pré-voo (modo Corporativo)

Antes de qualquer alteração (antes da preparação inicial e do relógio),
`Invoke-PreVoo` verifica **só os requisitos das tarefas efetivas**:

| Requisito | Tarefas que o exigem | Verificação | Falha ⇒ |
|---|---|---|---|
| Admin | `Hora`, `WindowsTemp`, `Prefetch`, `Servicing`, `ChkdskScan`, `DismRestoreHealth`, `Sfc`, `DismComponentes`, `RemoverPerfisLocal180`, `RemoverPerfisLocal365`, `ExcluirInativos365`, `RemoverPerfisAD9Meses`, `RemoverPerfisInativosAD`, `AtualizarCertificadosUEFI` | processo elevado (já conhecido; nenhuma consulta nova) | código **2** |
| AD | `RemoverPerfisAD9Meses`, `RemoverPerfisInativosAD` | máquina em domínio verificado + leitura LDAP do rootDSE (escopo Base) num DC, prazo de 3 s, runspace próprio; nada é gravado | código **10** |
| SecureBoot | `AtualizarCertificadosUEFI` | `Test-SecureBoot` = Ativo | código **10** |

- Leitura e limpeza do próprio perfil (`Diagnostico`, `AuditoriaUsuarios`,
  `AvaliarPerfisInativos`, `AvaliarInativosAD`, `UserTemp`, `Navegadores`)
  não exigem nada: funcionam degradadas como antes.
- Falta de administrador prevalece (2) sobre AD/Secure Boot (10).
- **TPM:** informativo, sem leitura nova (nenhuma tarefa depende dele; o
  Diagnóstico continua informando o estado).
- Resultado em JSON: `PreVoo_<RunId>.json` na pasta do log, o objeto `PreVoo`
  no relatório JSON e, quando aborta, uma linha `PREVOO|{json}` no console
  (para RMM). Campos: `Tipo`, `Versao`, `RunId`, `DataUtc`, `Modo`,
  `TarefasPedidas`, `TarefasEfetivas`, `Requisitos[]` (`Requisito`,
  `ExigidoPor`, `Resultado`, `Motivo`, `DuracaoMs`), `Informativo` (`TPM`,
  `Administrador`), `Resultado` (Aprovado/Abortado), `CodigoSaida`, `Motivo`,
  `DuracaoMs`.
- Abortado ⇒ módulo "Pré-voo" = FALHOU no relatório final; nenhuma tarefa
  roda.
- **Código de saída 10 = `RequisitoIndisponivel`** (novo). 0–9 inalterados.
  O launcher `.bat` propaga o 10 (P9).

## 3. Elevação

- **Corporativo:** nunca abre UAC (não há operador) — sem admin e com tarefa
  que exige admin, aborta com 2 (seção 2). `Tudo` inclui `Hora`,
  `WindowsTemp` e `Prefetch`, então `Tudo` sem admin aborta.
- **Menu técnico:** as opções marcadas `[ADM]` no modelo do menu (5, 8, 11,
  12, 13, 14) escolhidas SEM elevação perguntam "Reiniciar como administrador
  agora? (S/N)". Sim ⇒ UAC; a instância elevada abre com os mesmos parâmetros
  (o menu reaparece nela) e a limitada termina com o código da elevada, sem
  rodar a opção. Não, UAC recusado ou falha ⇒ "Opção N cancelada: exige
  administrador (…)" e o menu continua — nada parcial. Sem operador
  (`-Silencioso`/`-NaoPausar`) ou numa instância já marcada `-Elevado` que
  ainda não é administradora ⇒ cancela sem perguntar. Credenciais só no
  diálogo do Windows.
- A elevação relança a ENTRADA `Manutencao-Windows.ps1` (nunca um arquivo do
  módulo), com o executável absoluto do próprio processo (M8).

## 4. Coleta paralela

- `Invoke-BlocoParalelo`: o MESMO bloco autônomo para cada item — no
  PowerShell 7 com `ForEach-Object -Parallel` (`-ThrottleLimit` 8, prazo
  total); no 5.1 (ou com `ColetaParalela=false` no `config.json`) em
  sequência, cada item em `Invoke-ComTempoLimite`, como na 7.5. Resultados na
  ORDEM dos itens; erro isolado por item; item sem resposta no prazo ⇒ "tempo
  limite".
- Aplicado à leitura de `lastLogon` nos DCs (`Get-EvidenciaAtividadeAD` →
  `Read-LastLogonDCLote`), com o MESMO bloco LDAP somente leitura da leitura
  por DC (`Get-BlocoLastLogonDC`). Limites de DCs, prazo da rodada e ESC
  continuam valendo; DC não lido por limite continua dando `Desconhecido`
  (nunca "inativo").
- Ligado só pela entrada real (`Invoke-ManutencaoWindows`); ao importar o
  módulo (testes) fica desligado.
- Diagnóstico e demais coletas continuam sequenciais (chamam funções do
  módulo, que não existem nos runspaces paralelos).
- Medição (L2, leituras SIMULADAS de 700 ms, PowerShell 7): 6 leituras em
  paralelo ≈ 0,8 s × ≈ 4,3 s em sequência. Ganho com DCs reais: NÃO TESTADO.

## 5. Hook de commit (entregue, não instalado)

- `Tools\Hooks\pre-commit` (sh, LF) → `Tools\Invoke-PreCommit.ps1`:
  1. só age se o commit tem arquivos DESTE projeto;
  2. extrai do ÍNDICE (`git checkout-index`) a versão **staged** para uma
     pasta temporária — o que não foi adicionado não mascara nem bloqueia;
  3. `Tools\Test-Pacote.ps1` (estrutura, ~1 min) nessa cópia;
  4. `Tools\Compare-Contrato.ps1 -FalharEmQuebra`: staged × `HEAD` (via
     `git archive`); sem `HEAD` do projeto (primeiro commit) ⇒ pulado com
     aviso.
- Bloqueia (código 1) se o Test-Pacote reprova, se o contrato quebra
  (parâmetro, tarefa, código de saída ou chave removidos; parâmetro ou valor
  de código alterado; tipo de chave alterado; tarefa passou a ser recusada)
  ou se há erro de sintaxe. Acréscimos não bloqueiam.
- Quebra intencional (versão maior): `MW_PERMITIR_QUEBRA_CONTRATO=1` mostra e
  libera. **Erro de sintaxe nunca é liberado** — o `Compare-Contrato` sai com
  2 em erro de sintaxe e 1 em quebra; o hook só aceita a permissão para o 1
  (brecha achada pelos testes de mutação desta rodada; caso H5).
- Instalação (quando VOCÊ quiser): `.\Tools\Install-GitHooks.ps1` (copia para
  a pasta de hooks do repositório, com o caminho do projeto preenchido) ou
  `-Modo HooksPath` (`core.hooksPath`). Hook alheio ou `hooksPath` de outra
  pasta não é substituído sem `-Forcar`. `git commit --no-verify` pula
  qualquer hook: repita `Test-Pacote` e `Compare-Contrato -FalharEmQuebra` no
  CI do repositório publicado.
- Nada é alterado no repositório pelo hook (só leitura do git e pastas
  `mwhook_*` próprias, removidas no fim).

## 6. Telemetria (opt-in)

- **Desligada por padrão** (`TelemetriaHabilitada=false`). No fim de toda
  execução (no `finally` da entrada), `Send-TelemetriaManutencao` envia um
  JSON (`Origem`, `Esquema`, `Versao`, `RunId`, `DataUtc`, `Computador`,
  `Modo`, `StatusFinal`, `CodigoSaida`, `Modulos`, `PreVoo`, `Relatorio` =
  relatório JSON publicado) por `Invoke-RestMethod` (POST,
  `application/json; charset=utf-8`, TLS 1.2 garantido no 5.1).
- `TelemetriaUrl`: **https** absoluta; http só para o próprio computador
  (localhost/127.0.0.1/::1); credenciais na URL recusadas — na carga da
  configuração (erro de configuração: no Corporativo ou com -ConfigPath`n  explícito aborta com 7; senão segue com os padrões seguros) e no envio.
- **Token nunca no `config.json`:** `TelemetriaVariavelToken` guarda só o
  NOME da variável de ambiente (padrão `MW_TELEMETRIA_TOKEN`); o valor vai em
  `Authorization: Bearer …` e nunca aparece no log.
- **Mascaramento** (`TelemetriaMascararIdentidade=true`, padrão): computador,
  usuário, domínio/grupo de trabalho e perfis avaliados viram pseudônimos
  estáveis (`h` + 8 hex do SHA-256), SIDs de domínio mantêm o RID (500
  continua reconhecível), IPv4 vira `x.x.x.x`, `C:\Users\<nome>` mascarado.
  Melhor esforço: nomes com 1–2 caracteres só são mascarados dentro de
  `C:\Users\`.
- Simulação: nada é enviado (o log diz quantos bytes iriam para qual
  servidor). Falha no envio (rede, prazo `TelemetriaTimeoutSegundos`, HTTP
  4xx/5xx) vira AVISO no log e **nunca** altera o resultado nem o código de
  saída.
- `Invoke-EnvioTelemetria` é o ÚNICO ponto do produto que envia dados para
  fora (verificado pelo parser, T8; guardado no harness).
- **Destinos:** o corpo é o JSON próprio da ferramenta. O Elasticsearch
  (`https://<host>/<índice>/_doc`) o aceita diretamente. **Loki**
  (`/loki/api/v1/push`) e **Zabbix** (trapper/`history.push`) exigem formatos
  próprios: use um coletor intermediário que receba JSON por HTTP e converta
  (Vector, Fluent Bit, Grafana Alloy, Logstash, n8n). Nenhum adaptador
  específico foi feito (nenhum destino definido ainda).

## 7. Assinatura de código

- `Tools\Set-AssinaturaPacote.ps1` e `New-Pacote.ps1 -CertificadoThumbprint
  <tp> [-TimestampServer <url>]`:
  - **1b** (antes do gate): assina com SHA-256 a entrada, o manifesto, o
    `.psm1` e `Privado\*.ps1`; confere cada assinatura (`Valid` e mesmo
    assinante) — o gate roda sobre o código JÁ assinado (o hash registrado
    nos relatórios é o do código entregue);
  - **3b** (depois do `SHA256SUMS.txt`): catálogo `ManutencaoWindows.cat`
    (`New-FileCatalog` v2) do pacote inteiro, inclusive `config.json`, `.bat`
    e o manifesto; assinado e conferido (`Test-FileCatalog`). O `.bat` não
    aceita Authenticode: fica protegido pelo catálogo.
- Certificado pelo THUMBPRINT (`CurrentUser\My` ou `LocalMachine\My`), com
  chave privada, EKU de assinatura de código e dentro da validade; nada é
  criado no repositório de certificados. Sem `-TimestampServer`: aviso (a
  assinatura deixa de valer quando o certificado expirar).
- `Test-Pacote` (grupo ASSINATURA): assinatura presente em qualquer arquivo
  de código ⇒ TODOS precisam estar assinados e `Valid` (pacote nunca
  meio-assinado); catálogo presente ⇒ assinado e `Test-FileCatalog` = Valid.
- Sem certificado, `New-Pacote` declara "Assinatura digital: NÃO".
- Nos endpoints: `AllSigned`/`RemoteSigned` por GPO, com o certificado (ou a
  cadeia) confiável e em "Fornecedores Confiáveis". O módulo inteiro precisa
  estar assinado — por isso todos os arquivos de código são assinados.

## 8. Compatibilidade — mudanças de comportamento

| Situação | 7.5.0 | 7.6.0 |
|---|---|---|
| Corporativo **sem admin** com tarefa que exige admin (inclui `Tudo`) | rodava degradado; operações de admin ignoradas; código 2 só se nada fosse removido (senão 0/4) | **aborta com 2 antes de qualquer alteração** — nem as tarefas que funcionariam sem admin rodam |
| `RemoverPerfisAD9Meses`/`RemoverPerfisInativosAD` com DC inacessível ou fora de domínio | a AD9Meses não se aplicava (perfis preservados), execução seguia | **aborta com 10** antes de qualquer alteração |
| `AtualizarCertificadosUEFI` sem Secure Boot ativo | a decisão do módulo recusava (nada escrito) e a execução seguia | **aborta com 10** antes de qualquer alteração |
| Menu, opção `[ADM]` sem elevação | rodava limitada (itens de admin ignorados) | oferece o UAC; recusado/falhou ⇒ cancelada |
| Tarefas de leitura sem admin/sem domínio | funcionavam | **iguais** (o pré-voo não exige nada) |

Automações que chamavam tarefas de admin sem elevação e tratavam 0/4 como OK
passam a receber 2: rode-as elevadas (SYSTEM no RMM/Intune) ou retire as
tarefas de admin. Parâmetros (13), tarefas (21) e as chaves existentes não
mudaram (seção 12).

## 9. Ferramentas e harness

- `Tools\CodigoFonte.ps1` (novo): visão única do código (arquivos do módulo
  pela ordem do `.psm1`, lida pelo parser; texto, AST combinada e hash) para
  harness, `Test-Pacote`, `Compare-Contrato`, `Export-EsquemaConfig`,
  `New-Pacote` e capturas. Usa .NET e cmdlets qualificados (imune a dublês de
  `Test-Path` etc. nos testes).
- Harness: importa entrada + módulo por dot-source (modo `Modulo`), recusa
  arquivo do módulo com instrução executável, guarda as funções novas com
  efeito (`Test-ConectividadeAD`, `Read-LastLogonDCLote`,
  `Invoke-EnvioTelemetria` — exigem simulação ou dublê).
- `Test-Pacote`: grupo MODULO (11 verificações: manifesto legível, RootModule,
  versão, PS 5.1+ Desktop/Core, nada além de funções exportado,
  FunctionsToExport explícito = Export-ModuleMember, exportadas existem, API
  pública = entrada + puras, cada arquivo de Privado carregado uma vez,
  FileList, entrada fina), ASSINATURA, AST/hash do módulo; mutantes
  conhecidos incluem `Invoke-RestMethod`/`Invoke-WebRequest`.
- `Compare-Contrato`: código + módulo; coluna "Quebra"; `-FalharEmQuebra`
  (1 = quebra, 2 = erro de sintaxe).
- `Export-EsquemaConfig`: tipos `url` e `identificador`.
- `Tools\pontos-de-mutacao.json`: 53 pontos (novos: gravação do log fatal
  na entrada, JSON do pré-voo, envio da telemetria).
- Novos: `Invoke-PreCommit.ps1`, `Hooks\pre-commit`, `Install-GitHooks.ps1`,
  `Set-AssinaturaPacote.ps1`.

## 10. Mudanças em testes existentes (documentadas no código com "# 7.6 —")

| Suíte | Casos | Motivo |
|---|---|---|
| AnaliseRc3 | R2.20 | o gate compara o hash do CÓDIGO (entrada + módulo), não só o da entrada |
| RevisaoRc6 | W5.15 | a opção 13 `[ADM]` sem elevação agora oferece o UAC e, sem operador, é cancelada: o cenário passou a ser elevado |
| RevisaoRc6 | W7.12 | o pacote fictício leva `Tools\CodigoFonte.ps1` (as ferramentas dependem dele) |
| Revisao750 | A8.1 | o título acompanha a versão: o esperado vem de `$Script:Versao` (antes, "7.5" fixo) |
| Revisao750, RevisaoRc8, RevisaoRc7, RevisaoRc6, RevisaoRc5, Painel, AnaliseRc3 | casos de parser | o código sob teste é entrada + módulo (`Get-AstCodigo`/`Get-TextoCodigo`), não só a entrada |
| Harness, capturas, `Show-FixturasPainel` | — | importação em modo `Modulo` |

Nenhum assert foi afrouxado: os casos continuam verificando o mesmo
comportamento sobre o código inteiro, ou passaram a verificar o
comportamento novo por requisito (W5.15).

## 11. Suíte nova `Tests\Invoke-TestesRevisao760.ps1` (57 casos)

M módulo (11, com M11: hash registrado do launcher) · P pré-voo (11) · E elevação no menu (7) · L coleta paralela
(7) · H hook num repositório git DESCARTÁVEL criado na pasta temporária do
teste (8: só o staged, quebra bloqueia, permissão explícita, staged × cópia
de trabalho, erro de sintaxe bloqueia mesmo com permissão, Test-Pacote real,
instalador, `git commit` real recusado) · T telemetria (8: URL, mascaramento,
desligada por padrão, simulação, envio REAL a um receptor em 127.0.0.1 com
token por variável de ambiente, coletor com HTTP 500, URL insegura na carga e
no envio, parser) · S assinatura (5, com dublês de
`Set/Get-AuthenticodeSignature` e do repositório de certificados; Test-Pacote
real recusando cópia com assinatura inválida).

## 12. Resultados

Suítes do gate (Windows PowerShell 5.1.26100.9549 e PowerShell 7.6.6, processos
limpos, SEM `NO_COLOR` no ambiente; código = entrada + módulo, 24 arquivos,
SHA-256 agregado `989F90844662BFDB2045EF96870CB3A8351D09C11A4C51AECAC0C560CFBACDAB`;
entrada `9B4CCFB17C745631D86E74F8AE60CF5F2FACC77A5C1B99FDD886EBE7A8BC598B`;
launcher `024AB33221B06EF2F68311DF953E024684E092A7CB17005B813AC398F3C9D0BE`; os
JSON de `Tests\Resultados` são os regerados pelo `New-Pacote`):

| Suíte | Casos | 5.1 | 7 |
|---|---|---|---|
| Revisao760 (nova) | 57 | 57/57 | 57/57 |
| Revisao750 | 79 | 79/79 | 79/79 |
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
| **Total** | **1223** | **1223** | **1223** |

Contrato de casos: 14 suítes, 1 223 casos (+57 da Revisao760; nenhum caso
removido ou renomeado nas 13 suítes anteriores). `Tools\Test-Pacote.ps1`: 299
verificações estruturais, 0 falhas (MODULO 11/11; ASSINATURA 1/1 — nenhum
arquivo assinado, pacote declarado sem assinatura); `-VerificarResultados`: 415
verificações, 0 falhas (CONTRATO 45/45, RESULTADOS 71/71).
`Tools\Compare-Contrato.ps1 -FalharEmQuebra` 7.5.0 → 7.6.0: **0 quebras**, só
acréscimos — código de saída 10 e 6 chaves (`ColetaParalela`,
`TelemetriaHabilitada`, `TelemetriaUrl`, `TelemetriaVariavelToken`,
`TelemetriaMascararIdentidade`, `TelemetriaTimeoutSegundos`); parâmetros (13),
tarefas (21) e as 57 chaves existentes inalterados.

**Controle negativo** (a suíte nova contra o script da 7.5.0;
`Tests\Resultados\controle-negativo-750-Invoke-TestesRevisao760-*.json`): 5.1 =
0 PASS / 57 FAIL; 7 = 0 PASS / 57 FAIL. Ressalva: quase todos os casos começam
verificando se a funcionalidade existe (funções, módulo e ferramentas novas);
contra a 7.5.0 eles falham por AUSÊNCIA dela. O controle mostra que a suíte não
passa sem a 7.6, mas não que cada caso reproduz um defeito — isso foi medido
com mutações.

**Mutações** (cópia descartável; grupos H e T): (1) `Test-UrlTelemetria`
aceitando http para qualquer servidor ⇒ T1 e T7 falham; (2) envio sem mascarar
⇒ T5 falha; (3) hook ignorando a quebra de contrato ⇒ H2, H5 e H8 falham.
Nenhuma mutação passou despercebida.

**Achados corrigidos durante a rodada:**

- **Hook liberava erro de sintaxe com a permissão de quebra.** A mutação (3)
  derrubou também o H5: erro de sintaxe e quebra saíam do `Compare-Contrato`
  com o mesmo código. Agora 2 = sintaxe (nunca liberado) e 1 = quebra; H5
  verifica os dois casos, com e sem `MW_PERMITIR_QUEBRA_CONTRATO=1`.
- **Hash do launcher registrado errado pelo harness.** `Get-ModuloCodigo`
  procurava o módulo ao lado de QUALQUER arquivo, e o `.bat` fica na pasta da
  entrada: o relatório do Launcher registrava o hash agregado `.bat` + módulo.
  O `Update-ContratoSuites` recusou os relatórios (os validadores usam o
  SHA-256 do `.bat`, como na 7.5.0). Corrigido em `Tools\CodigoFonte.ps1` (só
  uma entrada `.ps1` tem módulo); caso M11 escrito ANTES da correção (falhou) e
  verde depois. Defeito introduzido nesta rodada (fase A), sem efeito no
  produto.
- **H6 com cenário inválido.** "`.ps1` staged com LF" não reprova nada com
  `core.autocrlf=true` (configuração de sistema do Git para Windows 2.56 desta
  máquina): a extração do índice devolve CRLF. Trocado por "`.ps1` staged sem
  BOM", que a conversão não mascara.
- A ajuda do `.bat` e um comentário do `19-Telemetria.ps1` mudaram depois do
  primeiro gate completo: o contrato recusou os relatórios (hash diferente) e o
  gate foi repetido inteiro — nenhum relatório de código diferente foi
  aproveitado.

Ambiente: hook testado com Git 2.56.0.windows.1, só em repositórios
descartáveis criados na pasta temporária de cada teste (nenhum hook instalado
em repositório real). Telemetria: receptor TCP próprio em 127.0.0.1 (porta
livre), nas duas versões; nenhum dado saiu da máquina. Capturas de tela: nenhuma
nova — a tela não mudou; a única saída nova do menu é a pergunta de elevação
das opções `[ADM]` (E2–E4, verificada pelo texto).

## 13. Limites (NÃO TESTADO)

- **Pré-voo contra AD real** (DC respondendo, DC desligado, máquina fora da
  rede corporativa, prazo de 3 s em WAN) — roteiro W1.
- **UAC real** a partir do menu (aceitar, recusar, credenciais de outro
  administrador) — W2.
- **Coleta paralela com DCs reais** (ganho de tempo, limite de 8, prazo) — W3.
- **Assinatura com o certificado da organização**, carimbo de tempo real,
  execução com `AllSigned` por GPO, catálogo conferido num endpoint — W4.
- **Coleta de telemetria real** (Elastic direto; Loki/Zabbix via coletor
  intermediário; TLS com certificado corporativo; proxy) — W5.
- Hook num repositório real (não instalado aqui; testado só em repositórios
  descartáveis) — W6.
- Tudo o que já era NÃO TESTADO na 7.5.0 continua (integração AD das
  políticas, restauração do backup da Local180, exclusão real) — seção V.
- PSScriptAnalyzer não executado.

## 14. Fora desta versão (7.7.0)

Migração das suítes para Pester 3.4.0 (`Invoke-Tests`, `Logica`,
`Regressao`), testes da tela sobre o MODELO (objetos) em vez da transcrição,
e relatório NUnit/JUnit consolidado pelo harness.

## 15. Arquivos

Novos: `Modulo\ManutencaoWindows\` (manifesto, módulo raiz e 21 arquivos em
`Privado`), `CHANGELOG-v7.6.0.md`, `Tools\CodigoFonte.ps1`,
`Tools\Invoke-PreCommit.ps1`, `Tools\Hooks\pre-commit`,
`Tools\Install-GitHooks.ps1`, `Tools\Set-AssinaturaPacote.ps1`,
`Tests\Invoke-TestesRevisao760.ps1`, `Tests\baseline-funcoes-v7.5.0.txt`,
`Tests\impressao-funcoes-v7.5.0.json` (texto de cada função da 7.5.0, para a
paridade), `Tests\Resultados\controle-negativo-750-Invoke-TestesRevisao760-{ps51,ps7}.json`.
Alterados: `Manutencao-Windows.ps1` (entrada fina), `Manutencao-Windows.bat`
(versão e ajuda: código 10), `Config\config.json` e `Config\config.schema.json`
(6 chaves), `README.md`, `Tests\TESTES-MANUAIS.md` (seção W),
`Tests\Harness.ps1`, as suítes da seção 10, ferramentas da seção 9,
`Tests\contrato-suites.json`, relatórios de `Tests\Resultados` e
`SHA256SUMS.txt`.
