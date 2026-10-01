# CHANGELOG — v7.4.0-rc2 → v7.4.0-rc3 (resultado do QA da rc2: relógio, contratos de completude, console)

Base: `Manutencao-Windows-v7.4.0-rc2.zip` (SHA-256
`EE58A0C9175D22545D404FD742D32B13262350BD6520764458EE061559507F05`),
**preservado** — hash conferido antes de extrair e de novo no fim; o trabalho foi
feito numa cópia (`Manutencao-Windows-v7.4.0-rc3/`). A rc2 distribuída **não** foi
substituída: a rc3 tem identificação e ZIP próprios.

> **Status:** revisão CANDIDATA. Verificada por parser, análise estática, testes
> com dependências simuladas, testes aleatórios reprodutíveis e renderização
> real do console (conhost e Windows Terminal) com dados **fictícios**, no
> Windows 11 pt-BR do desenvolvimento, **sem elevação e sem nenhuma operação de
> manutenção real** (nenhuma exclusão de conta/perfil, limpeza, sincronização,
> alteração de relógio/serviço/Registro/UEFI, servicing ou reinício). Não é
> homologação de Windows real, CBS, BitLocker, firmware, AD, Entra ID ou RDP.
> O pacote **não tem assinatura digital**.

Fonte dos achados: o relatório `QA-v7.4.0-rc2.md` e os JSON exploratórios **não
estavam disponíveis** na cópia de trabalho; os achados foram reproduzidos a partir
da descrição do pedido de melhoria. Cada um foi **confirmado contra a rc2 intacta
antes de qualquer edição** (testes que falham na rc2) e só então corrigido.
Esperado × obtido de cada caso: **`QA-MATRIZ-v7.4.0-rc3.md`**.

## 1. P1 — QA-01: relógio e elegibilidade por idade

| | |
|---|---|
| **Defeito (rc2)** | Com uma prova de sincronização válida desta execução, `Test-ReferenciaTemporal` não media nada e **recriava a âncora com o relógio de parede do momento** (`@{ Utc = UtcNow; Seg = monotônico }`). A prova não guardava o UTC validado. `Test-ReferenciaTemporalVigente` só olhava a janela de validade. Resultado: depois de uma sincronização correta, um salto do relógio do sistema virava a nova "referência validada". |
| **Obtido na rc2** (sonda, 5.1 e 7) | sincronização há 10 s; relógio de parede +2 anos; medição indisponível ⇒ evidência **CONFIÁVEL**, âncora e "agora" em **2028-09-26**, **zero** medições, motivo `[SINCRONIZADO]`. Um perfil usado há 10 dias passava a ter "mais de 365 dias". |
| **Causa comum** | Todos os caminhos de exclusão por idade — política 365, levantamento manual (menu 5/13), revalidação imediata antes de cada alvo e conta sem perfil — decidem por `Test-ReferenciaTemporal`/`Test-ReferenciaTemporalVigente` e calculam a idade por `Get-AgoraUtc`. A correção foi feita **nesses três pontos**, não em cada caminho. |
| **Correção** | **Âncora = conjunto coerente** `{Utc validado, Seg (instante monotônico da prova), Origem ('Sincronizacao' ou 'Desvio'), RunId, ValidoAteSeg}`. A prova de sincronização passa a registrar `ValidadoUtc` (UTC lido logo após a sincronização REALIZADA). `Get-AvaliacaoAncoraTemporal` (pura) decide se a âncora armazenada ou a prova desta execução ainda valem: mesmo RunId, instante monotônico não futuro, dentro da validade e relógio de parede a no máximo `LimiteDesvioRelogioSegundos` (300 s) da referência validada (`Utc + monotônico decorrido`). **Vigente ⇒ a âncora é mantida**: "agora" avança pelo tempo monotônico, nunca é recriado pelo relógio de parede. **Salto, incoerência, prova incompleta, validade expirada ou RunId diferente ⇒ nova evidência** (`Measure-DesvioRelogio`, somente leitura); só uma medição dentro do limite cria âncora nova (UTC e instante monotônico lidos juntos, logo após a medição). Sem nova evidência: `[RELOGIO]` e **nenhuma exclusão por idade**. `Test-ReferenciaTemporalVigente` também exige âncora coerente e detecta salto (invalida a evidência e registra `[SALTO]`). A hora do sistema **nunca** é alterada por essa lógica. |
| **Obtido na rc3** | mesmo cenário ⇒ **NÃO confiável**, âncora preservada em 2026-09-26, "agora" = 2026-09-26 12:00:20 (UTC validado + 20 s monotônicos), 1 medição tentada, motivo `[SALTO] relógio do sistema adiantou 63.158.400 s … acima do limite de 300 s`. |
| **Testes** | Q1.1–Q1.23: ±2 anos (Q1.1–Q1.6), desvio pequeno permitido sem medição (Q1.7–Q1.8), 301 s com medição que cria âncora nova (Q1.9), validade expirada com e sem medição (Q1.10–Q1.11), RunId diferente (Q1.12–Q1.13), monotônico incoerente (Q1.14–Q1.15), sem âncora (Q1.16), sincronização normal (Q1.17), prova sem UTC validado (Q1.18), transições normal → salto → bloqueio → retorno (Q1.19), **zero exclusões** com relógio inválido na política 365 e na conta sem perfil (Q1.20, Q1.22), revalidação imediata abortada por `[RELOGIO]` (Q1.23) e **fluxo autorizado positivo** (Q1.21: relógio coerente + travas ⇒ 1 perfil e 1 conta sem perfil removidos, no mock). |

## 2. P2 — QA-02 e QA-03: contratos de completude

Fixtures dos testes montadas **à mão**, independentes dos produtores
(`Get-FontesDiagnostico`, `Get-DependenciasDeContas`), para que teste e
implementação não compartilhem o mesmo erro. Os testes provam o **contrato do
consumidor**; não afirmam que toda coleta real produza esses formatos.

### QA-02 — `Get-StatusAgregadoDiagnostico`

| | |
|---|---|
| **Obtido na rc2** | só `Fontes.TPM` (consultada) ⇒ **CONCLUÍDO**, `Realizado=true`, motivo "TPM, Secure Boot e certificados UEFI consultados". A função só percorria as fontes presentes. |
| **Contrato rc3** | `TPM`, `SecureBoot` e `CertificadosUEFI` são **obrigatórias**. Cada uma precisa existir, não ser nula, ter os campos `Estado` e `Principal`, `Principal -is [bool]` e verdadeiro e `Estado -ceq 'Consultada'` (valor exato). Senão ⇒ **PARCIAL** com "fonte(s) obrigatória(s) não verificada(s): X (ausente / sem dados / campo … ausente / …)". Aceita dicionário ou objeto (ex.: lido de JSON). Fontes complementares (disco) continuam não afetando o agregado. |
| **Obtido na rc3** | mesmo cenário ⇒ **PARCIAL**, "SecureBoot (ausente), CertificadosUEFI (ausente)". |
| **Testes** | Q2.1–Q2.11: nulo, vazio, chave ausente, valor nulo, campo `Principal`/`Estado` ausente, erro parcial (`Falhou`/`SemPrivilegio`), contraditório (`Principal=$false`), valor/caixa desconhecidos, positivo com complementar falho, fontes como objeto. |

### QA-03 — `Get-BloqueioDependencia`

| | |
|---|---|
| **Obtido na rc2** | `PorSid` vazio e só `Fontes.Servicos` ⇒ **nenhum motivo**: a exclusão não era bloqueada sem a fonte de tarefas. |
| **Contrato rc3** | `Servicos` e `Tarefas` são **obrigatórias** (mais qualquer fonte extra presente). Cada uma precisa existir, não ser nula, ter `Consultada -is [bool]` verdadeiro, `Disponivel -is [bool]` verdadeiro e nenhum `Erro`. `PorSid` precisa ser um dicionário. Senão ⇒ `[DEPENDENCIA_FONTE]` (bloqueia). |
| **Obtido na rc3** | mesmo cenário ⇒ `[DEPENDENCIA_FONTE] fonte obrigatória 'Tarefas' ausente do inventário`. |
| **Testes** | Q3.1–Q3.13: nulo, vazio, chave nula, campo ausente, contraditório (`Consultada=true`, `Disponivel=false`), tipo errado (`"False"` texto), `PorSid` nulo (a rc2 lançava exceção), erro parcial, positivo sem itens, fontes como objeto, fonte extra não consultada, dependência real por SID. |

## 3. P3 — console

Arquitetura, painel persistente, opções 0–14 e todas as proteções **mantidas**
(nenhuma GUI/web). Opção 7 continua somente leitura (nova consulta + detalhes);
opção 12 continua separada; redesenhar não consulta nada.

| Tema | rc2 | rc3 |
|---|---|---|
| Largura | `Get-DimensoesConsole` e `Format-TelaPrincipal` **elevavam** 30 colunas para 40: numa janela real de 30, linhas de até 39 caracteres dobravam | valores **reais** (`ConvertTo-DimensoesConsole`, pura; 80x25 só quando o console não informa). **Mínimo suportado: 40 colunas.** Abaixo (até o piso de 20), layout **mínimo** explícito: `[AVISO] Janela estreita (N col.; mínimo 40)`, uma coluna, sem títulos nem espaços, todas as opções; nenhuma linha passa da largura real |
| Altura | compactação em 7 níveis; sem aviso quando nem o nível 7 cabia | mesma compactação; se ainda não couber, `[AVISO] Janela com N linhas: o início da tela rolou; amplie para M linhas ou mais.` junto do prompt — **M é exatamente a altura com que a mesma tela cabe** (Q4.5b). Nenhuma opção é removida (o início fica no histórico de rolagem) |
| Redimensionamento | — | cada redesenho lê o tamanho atual; nenhuma consulta nova (Q4.14; captura real 120x40 → 80x24 → 30x15 → 100x30) |
| 80/100/120 e 80x20 | cabiam | preservados (Q4.6, Q4.7, capturas) |
| Notas da opção 13 | `[BLOQUEADO] trava global ativa; política 365 desligada` — em duas colunas a continuação aparecia ao lado de ações da outra coluna | `[BLOQUEADO] trava global + política 365` numa linha; se não couber, forma curta `trava global (+1)`; `[HABILITADA] exige digitar EXCLUIR <n>`; em janela estreita o `[ADM]` vai para linha própria (Q4.9) |
| Não consultado × acesso negado × falha | "Não foi possível verificar" e estado indeterminado eram `[FALHA]` vermelho | **`[SEM DADO]`** (amarelo) para consulta não realizada, acesso negado, estado indeterminado e opção 12 interrompida; **`[FALHA]`** só para falha do equipamento/processo; `[--]` para não consultado. Desconhecido nunca vira ausente, desativado ou OK (Q4.10, Q4.11) |
| Resultado antigo | `[OK]` cinza + "(dado anterior)" | **`[ANTERIOR]`** + "(anterior)" nos três itens principais; problema antigo mantém o próprio marcador e diz "(anterior)" (Q4.12) |
| Cor do texto de leitura | White/Gray forçados (somem em tema claro) | cor **padrão do tema** (`'Padrao'` = sem `-ForegroundColor`); INFO do log também (Q4.13) |
| Fundo claro no conhost | amarelo sobre branco 1,03:1 (invisível) em TODAS as telas | **adaptador `Write-Host`** (ver 3.1): com fundo claro, cada cor precisa de 4,5:1 (WCAG) — senão variante escura ou cor do tema. Medido: menor contraste 7,33:1 (Q4.15, Q4.16, capturas) |
| Terminal sem fundo visível ao script | — | **`NO_COLOR`** (convenção no-color.org): nenhuma cor em nenhuma tela (Q4.17). Windows Terminal "One Half Light": 1,66:1 sem `NO_COLOR`, 10,86:1 com |
| Cor como única informação | já havia marcadores | mantido: todo nível com cor tem marcador textual (Q4.15) |

### 3.1 Adaptador de cor `Write-Host`

O script define uma função `Write-Host` que encaminha tudo para
`Microsoft.PowerShell.Utility\Write-Host` e só mexe em `-ForegroundColor`:

- fundo do console **claro** (luminância > 0,4 na paleta Campbell: White, Gray,
  Yellow, Cyan, Green): mantém a cor se ela já atinge 4,5:1; senão tenta a
  variante escura (Red→DarkRed 5,42:1; Cyan→DarkBlue 7,33:1); senão usa a cor do
  tema. Ex.: Yellow sobre White (1,03:1) → cor do tema; Green→DarkGreen seria
  3,06:1 → cor do tema;
- fundo **escuro**: nada muda (capturas: menor contraste 5,09:1);
- `NO_COLOR` definido e não vazio: nenhuma cor;
- sem console (saída redirecionada, serviço): nada muda.

Cobre as 72 chamadas Write-Host -ForegroundColor do script (18 funções: painel,
confirmações, tabelas, configurações, relatório) sem alterar cada uma. Não altera paleta, Registro nem configurações.
Limites: a regra usa a paleta Campbell (paleta personalizada pode diferir); no
Windows Terminal o fundo do esquema **não é visível** ao script (o índice de
fundo continua Black) — lá, use `NO_COLOR=1` com esquemas claros.

Observação de ambiente: terminais de IDE e CI costumam definir `NO_COLOR=1`
(este computador de desenvolvimento define). Nesses ambientes a ferramenta sai
sem cores, por decisão do usuário/ambiente. As ferramentas de captura ignoram o
`NO_COLOR` herdado (exceto com `-SemCor`), para mostrar o que um usuário comum vê.

## 4. Execução e segurança dos testes

- **Harness = isolamento de testes, não sandbox de segurança** (agora dito no
  cabeçalho de `Tests\Harness.ps1`): impede que uma dependência esquecida chegue
  ao Windows durante os casos; não contém código arbitrário (chamadas .NET diretas
  não são sombreadas). Só roda código revisado; teste destrutivo só em VM descartável.
- **Remoção recursiva validada**: `Test-CaminhoRemocaoSandbox` só autoriza
  caminho absoluto, sem `..`, filho direto da pasta temporária, com nome
  `^[a-z0-9]+_[0-9a-f]{8}$` e que não seja ponto de nova análise;
  `Remove-SandboxTmp` recusa e registra violação nos demais. O mesmo tipo de
  validação foi posto na pasta de estágio de `Tools\New-Pacote.ps1`. Q5.1 testa a
  função do harness.
- **Chamadas .NET, qualificadas por módulo e dinâmicas**: detector único
  `Get-ImpurezasFuncao` (harness), usado por `Tools\Test-Pacote.ps1` (PUREZA) e
  pelo teste W4: comandos fora da lista, `[Tipo]::Membro` estático fora da lista
  revisada, métodos de instância fora da lista, `Módulo\Comando`, `& $variável`
  (exceto scriptblock literal local), `.Invoke()`, `$Host`/`$ExecutionContext`/
  estado global e tipos de Registro/WMI/processo/serviço (Q5.2). É **auxílio de
  revisão**, não prova de ausência de efeito colateral.
- **Gate de empacotamento**: `Invoke-TestesQA` entrou na lista de suítes de
  `New-Pacote.ps1`. `Test-Pacote.ps1 -VerificarManifesto` ganhou o grupo
  **JSON**: cada suíte do gate precisa ter resultado presente (5.1 e, se
  houver algum, 7), com o SHA-256 do script atual e zero falhas; evidências de
  reprodução precisam do SHA-256 do script testado (ou, nas validações de
  pacote antigas, do pacote e da versão). Controles: os JSON da rc2 deixados na
  pasta foram rejeitados (hash diferente) e a ausência do JSON da suíte QA foi
  apontada.

## 5. Mudanças de compatibilidade (rc2 → rc3)

Contrato público (`Tools\Compare-Contrato.ps1`, por AST): **nenhuma diferença**
— parâmetros 13 → 13, códigos de saída 10 → 10, tarefas 15 → 15, chaves de
configuração 44 → 44. Funções de primeiro nível 216 → 225, **nenhuma removida**
(novas: `Get-RelogioParedeUtc`, `Get-AncoraTemporalCoerente`,
`Get-AvaliacaoAncoraTemporal`, `Get-FonteDoInventario`,
`Get-NomesFontesInventario`, `ConvertTo-DimensoesConsole`, `Get-CorParaFundo`,
`Get-FundoConsole`, `Write-Host`).

| Tema | rc2 | rc3 |
|---|---|---|
| Prova de sincronização (`$Script:Estado.Hora`) | `RunId, Realizado, ConcluidoEmSeg…` | + `ValidadoUtc` (só quando `Realizado`); prova sem ele é **INCOMPLETA** e não sustenta exclusão |
| `$Script:ReferenciaTempo` | `@{ Utc; Seg }` | `{ Utc, Seg, Origem, RunId, ValidoAteSeg, DesvioSeg, Servidor }`; âncora de outro RunId ou com instante futuro é ignorada |
| `Get-AgoraUtc` | o gancho de teste `$Script:RelogioFixoUtc` tinha precedência sobre a âncora | o gancho simula só o **relógio de parede** (`Get-RelogioParedeUtc`); âncora coerente tem precedência |
| `Test-ReferenciaTemporalVigente` | só validade | + âncora coerente + detecção de salto (invalida e registra `[SALTO]`) |
| Códigos em `MotivoReferenciaTemporal` | `SINCRONIZADO, MEDIDO, DESVIO, ATRASADO, EXPIRADA, SEM_PROVA` | + `SALTO, INCOERENTE, INCOMPLETA, RUNID` |
| `EvidenciaTemporal` (relatório JSON) | `Codigo, Evidencia, DesvioSegundos, Servidor, LimiteDesvioSegundos, ValidadeSegundos` | + `AvaliacaoAncora, SaltoSegundos, ParedeUtc, RunId, AncoraUtc, AncoraSeg, ReferenciaUtc` |
| `Get-StatusAgregadoDiagnostico` | percorria só as fontes presentes; motivo fixo | fontes obrigatórias e tipos estritos (seção 2); motivo lista as fontes |
| `Get-BloqueioDependencia` | só as fontes presentes; `Consultada` por verdade | `Servicos`/`Tarefas` obrigatórias; `[bool]` estrito; `PorSid` dicionário |
| Níveis do painel | `ConformeAnterior`, `Falha` para "não verificado" | `Anterior` (`[ANTERIOR]`), `SemDado` (`[SEM DADO]`) |
| Cores | White/Gray forçados | `'Padrao'` (tema); adaptador `Write-Host`; `NO_COLOR` |
| Tela | largura elevada a 40; sem aviso de altura | largura real, layout mínimo < 40, aviso de altura; resultado de `Format-TelaPrincipal` ganhou `LarguraReal`, `Excede` e `AlturaNecessaria` |
| `Tests\Invoke-TestesTelaAleatoria.ps1` | `-Semente` (uma) | `-Sementes` (lista; padrão 26092027 e 20261003), 800 combinações, critérios T7/T8 |

### 5.1 Ajustes em testes existentes (contrato, não afrouxamento)

Nenhuma asserção foi removida ou relaxada para obter aprovação. Mudanças,
todas comentadas no código com `rc3 (contrato…)`:

- **Painel P6, P9, P20**: `[FALHA]` → `[SEM DADO]` para acesso negado/sem dados
  (contrato novo do QA). **P18**: `[OK]` cinza "(dado anterior)" → `[ANTERIOR]`
  "(anterior)" — continua exigindo que dado antigo nunca pareça atual. **R6**:
  texto da nota da 13 encurtado ("trava global"), mesmos dois motivos exigidos.
- **W4**: o detector próprio foi trocado pelo detector único do harness, que é
  **mais estrito** (mesmos comandos, variáveis e tipos, mais .NET estático,
  métodos, `Módulo\Comando` e `& $x` não literal).
- **Regressão, Lógica e "Windows"**: fixtures que precisavam de evidência
  temporal vigente passaram a montar a âncora coerente
  (`Set-EvidenciaTemporalTeste`); as que testam o relógio partem de estado
  limpo; provas de sincronização ganharam `ValidadoUtc`; fontes de
  dependência ganharam `Disponivel=$true`. As asserções são as mesmas.

## 6. Testes executados (este computador)

Windows 11 Pro for Workstations 10.0.26300 pt-BR, sem elevação; Windows
PowerShell 5.1.26100.9549 e PowerShell 7.6.6. Script testado: SHA-256 no início
de `QA-MATRIZ-v7.4.0-rc3.md` e em cada JSON.

| Suíte | 5.1 | 7 |
|---|---|---|
| `Invoke-TestesQA` (nova) | 67/67 | 67/67 |
| `Invoke-TestesPainel` | 91/91 | 91/91 |
| `Invoke-TestesTelaAleatoria` (sementes 26092027 e 20261003; 800 combinações cada; 8 critérios por semente) | 16/16 | 16/16 |
| `Invoke-TestesRegressao` | 120/120 | 120/120 |
| `Invoke-TestesLogica` | 175/175 | 175/175 |
| `Invoke-Tests` ("Windows") | 374/374 | 374/374 |
| `Test-Launcher` (cmd.exe real, só diagnóstico) | 16/16 | 16/16 |

**Controle negativo — as mesmas suítes novas contra a rc2 intacta**: QA 24 PASS /
43 FAIL (5.1 e 7: todos os 30 casos de reprodução e os 13 de contrato novo falham;
passam as 22 guardas e os 2 casos do harness); tela aleatória 10 PASS / 6 FAIL
(T1, T7 e T8 nas duas sementes). Arquivos
`Tests/Resultados/reproducao-rc2-*.json`. A sonda `Tests\Invoke-SondaCenariosQA.ps1`
registra os **valores** obtidos nos três cenários-título em cada versão.

`Tools\Test-Pacote.ps1`: PARSER, ENCODING, VERSAO, IMPORTACAO, CODIGO, LAUNCHER,
CONFIG, BASELINE, PUREZA, MUTACAO, **JSON** (novo) e MANIFESTO — verificado no
empacotamento e no ZIP reextraído. **PSScriptAnalyzer: NÃO EXECUTADO** (módulo
ausente nas duas edições; instalá-lo exigiria download não autorizado nesta
sessão). Varredura própria por padrões de defeito: ver a matriz, seção 7.

Defeitos encontrados durante a própria rc3 e corrigidos antes da entrega: o
número do aviso de altura ("amplie para N") divergia da altura realmente
necessária (Q4.5b); no capturador, a precedência de `,` sobre `+` partia o
cabeçalho das transcrições (existia na rc2); o gate não exigia a PRESENÇA dos
JSON das suítes; duas evidências antigas (`reproducao-7.2.2/7.3.0-Test-Pacote.json`)
não tinham campo de hash — a regra passou a exigir pacote e versão para esse
tipo, e o SHA-256 (não só o nome do arquivo) para as demais.

## 7. Renderização REAL (dados fictícios)

`Tests\Invoke-CapturaConsole.ps1` (conhost, Windows PowerShell 5.1) e
`Tests\Invoke-CapturaWindowsTerminal.ps1` (Windows Terminal 1.24, janela nova,
tamanho e esquema só da invocação): **98 transcrições** do buffer, `galeria.html`
(com as cores e o fundo lidos do console), **13 imagens** e
`contraste-temas.json`. Tamanhos: 80x24/80x30/100x30/120x30 (todos os 11
cenários), 30x40, 39x40, 40x30, 79x30, 99x30, 80x20 e 80x15 (4 cenários),
redimensionamento real, detalhes da opção 7 (100x48). Temas emulados **só na
janela de captura** (paleta via `SetConsoleScreenBufferInfoEx`, sem Registro):
claro, paleta VGA, "alto contraste" emulado. Contraste medido de texto: padrão
escuro ≥ 5,09:1; claro ≥ 7,33:1; VGA ≥ 11,54:1; alto contraste emulado ≥ 15,3:1.
Windows Terminal: medido nos pixels das imagens
(`Tests/Transcricoes/contraste-windowsterminal-medido.json`).

## 8. NÃO TESTADO / depende de laboratório

- Salto real do relógio numa VM (adiantar/atrasar 2 anos depois de sincronizar),
  sem NTP e com NTP; exclusão real nessas condições (seção **P** de
  `Tests/TESTES-MANUAIS.md`).
- Coleta real incompleta de TPM/Secure Boot/UEFI e de serviços/tarefas (serviço
  `Schedule` parado, sem elevação) conferida contra os contratos novos.
- Modo **Alto Contraste do Windows**, **console herdado** (`ForceV2=0`), fontes
  raster, en-US, Windows 10, ARM64 — exigem mudar configuração do sistema ou
  outra máquina.
- Todos os itens das seções N e O continuam pendentes (CBS.log real, BitLocker,
  firmware/UEFI com reinícios, AD, Entra ID, RDP).
- Assinatura digital: **não produzida**.

## 9. Arquivos

Alterados: `Manutencao-Windows.ps1`, `Manutencao-Windows.bat` e
`Config/config.json` (versão), `README.md`, `Tests/Harness.ps1`,
`Tests/Invoke-TestesPainel.ps1`, `Tests/Invoke-TestesTelaAleatoria.ps1`,
`Tests/Invoke-TestesRegressao.ps1`, `Tests/Invoke-TestesLogica.ps1`,
`Tests/Invoke-Tests.ps1`, `Tests/Fixturas-Painel.ps1`, `Tests/Test-Launcher.ps1`,
`Tests/Show-FixturasPainel.ps1`, `Tests/Invoke-CapturaConsole.ps1`,
`Tests/TESTES-MANUAIS.md` (seção P), `Tools/Test-Pacote.ps1` (JSON, PUREZA pelo
detector único), `Tools/New-Pacote.ps1` (suíte QA, estágio validado).
Novos: `CHANGELOG-v7.4.0-rc3.md`, `QA-MATRIZ-v7.4.0-rc3.md`,
`Tests/Invoke-TestesQA.ps1`, `Tests/Invoke-SondaCenariosQA.ps1`,
`Tests/Invoke-CapturaWindowsTerminal.ps1`, `Tests/Transcricoes/` (recapturado) e
os novos JSON de `Tests/Resultados/`.
