# CHANGELOG — v7.7.0 → v7.8.0 (correções QA-01 a QA-08, snapshot único, relatório HTML local, painel da proposta HTML, acessibilidade)

> **VERSÃO NÃO homologada em Windows real nem em Active Directory real.**
> Verificado com parser, testes com dependências SIMULADAS (AD, perfis, contas,
> processos, robocopy, relógio e rede FICTÍCIOS; espiões de backup, remoção,
> escrita no AD e envio), processos filhos reais (importação do módulo,
> runners do Pester, ferramentas de pacote) e, para o relatório HTML, um
> documento com dados fictícios aberto no navegador embutido do aplicativo
> (Chromium). **Nenhuma consulta a um DC, remoção real, backup real com
> OneDrive, restauração, envio a um coletor real, inspeção do console real
> (conhost/Windows Terminal) ou impressão foi feita**; esses itens estão
> marcados NÃO TESTADO, com roteiro na seção **Y** de `Tests/TESTES-MANUAIS.md`.
> Nada destrutivo foi executado no computador de desenvolvimento. Pacote sem
> assinatura digital (nenhum certificado de assinatura de código disponível).

Base: a FONTE modular `Manutencao-Windows-v7.7.0` (o ZIP 7.7.0 traz o módulo
empacotado), cujo pacote é `Manutencao-Windows-v7.7.0.zip` (SHA-256
`A88BAAEE774A55DB4D418EDCFA47EFB6C0036D43F62827AD3637A075633EB25C`) —
preservado, assim como a pasta e os ZIPs anteriores (seção 12).

**Sobre o pedido.** O texto colado chegou CORTADO: começava no meio de
`<panel_design><accessibility>`. Faltavam a definição de QA-01 a QA-08 e as
seções anteriores. Por decisão do solicitante seguiu-se com o visível; os oito
defeitos foram **deduzidos do código da 7.7.0** a partir da matriz de aceitação
(A01–A09 = QA-01..QA-08) e **confirmados pelo solicitante** antes da correção
(seção 1). Decisões do solicitante: painel do console = proposta
`Proposta-painel-relatorio-v7.7.0.html`; telemetria = manter o relatório
completo e corrigir a máscara; versão 7.8.0 em pasta nova.

## 0. Pedido × entrega × evidência

| Pedido (parte visível) | Na 7.8.0 | Evidência |
|---|---|---|
| A01–A09 (QA-01..08): corrigir com regressão que falha na base | **Feito** — seção 1. Cada defeito reproduzido primeiro na 7.7.0 (grupo Q: 27 reproduções falham na 7.7.0, 2 controles passam), depois corrigido | `Invoke-TestesRevisao780` Q1–Q8; controle negativo (seção 9) |
| A10 bordas das políticas | **Feito** — 10 casos (180/365 dias e 9 meses ± 1 s, sobreposição, regra vencedora negada, AD ativo + Local365, datas nulas/zero/futuras, proteções, conta sem perfil). **Achado novo corrigido**: data "zero" (seção 1.9) | A10.1–A10.10 |
| A11 tela por objetos | **Feito** — proposta HTML, 0–14, 5 larguras × 4 alturas × 17 cenários, nomes longos, sessão 0/UAC/Entra/híbrido/grupo de trabalho/falha do WTS, estados do painel, ASCII, NO_COLOR, paleta efetiva | A11.1–A11.7; inspeção real NÃO TESTADA (A11.8 confere o roteiro) |
| A12 relatório | **Feito** — snapshot único para console/JSON/HTML (seção 2) | A12.1–A12.10 |
| A13 release | **Feito** — versão, arquivos do módulo, exportações, configuração nova, codificação, pureza; equivalência do bundle no gate do `New-Pacote` | A13.1–A13.6; seção 8 |
| Acessibilidade: 4,5:1, paleta efetiva e recurso, foco/teclado/estado em texto/impressão no HTML, nunca só cor ou emoji | **Feito** (seções 3 e 4); sem nova coleção de capturas | A11.6, A11.7, A12.4; 750 A7.x |
| Snapshot imutável, esquema documentado, sem recoleta, publicações à parte, contrato legado preservado | **Feito** — seção 2; migração na seção 2.3 | A12.1, A12.2, A12.7; Q6.3, Q7.1 |
| Apresentação na ordem pedida; não avaliado × indisponível × bloqueado × zero comprovado; perfil × conta local; estimado × efetivamente liberado | **Feito** — seção 2.1 | A12.8, A12.9 |
| HTML opcional, local, autocontido, escapado, publicação por temporário, falha declarada, JSON obrigatório transacional | **Feito** — seção 2.2 | A12.3–A12.7; navegador embutido (seção 10) |
| Privacidade: relatório local declara identidades e acesso; telemetria à parte; backup com verificação, manifesto/hash e limites, sem prometer restauração | **Feito** — seção 2.4. A telemetria continua sendo o relatório COMPLETO mascarado (decisão do solicitante), não um DTO mínimo | A12.10; Q2.1–Q2.3 |
| Medir e comparar só o que foi medido | Seção 11 | — |
| Matriz pedido × implementação × evidência | Esta tabela e a seção 1 | — |
| ZIP final com hashes e status de homologação; roteiro de laboratório | `Manutencao-Windows-v7.8.0.zip` + `SHA256SUMS.txt`; status: NÃO homologado; roteiro: `Tests/TESTES-MANUAIS.md` seção Y | seção 12 |

## 1. Defeitos corrigidos (deduzidos da matriz e confirmados)

Cada linha: o defeito na 7.7.0, a correção (função) e os casos que o
reproduzem. Toda função da 7.7.0 alterada está declarada, com o motivo, em
`Tests/Alteracoes-Declaradas.ps1` (paridade: seção 6).

### 1.1 QA-01 — backup só com prova completa

- **7.7.0:** o placeholder do OneDrive (atributos Offline/RecallOnOpen/
  RecallOnDataAccess) que também é reparse point caía na regra de reparse e
  sumia do manifesto; os manifestos feitos DEPOIS da cópia (origem B, 2ª
  tentativa, destino) não eram conferidos quanto a itens inacessíveis, nuvem e
  EFS; a pasta recebia o nome final ANTES de o manifesto ser gravado.
- **7.8.0:** `Get-ClasseItemManifesto` (nova, pura) classifica nuvem ANTES de
  reparse; junction/symlink viram `Vinculos` (não seguidos, registrados no
  manifesto e no log); reparse de tipo desconhecido bloqueia
  (`[BACKUP_REPARSE]`). `Get-MotivosManifestoNaoComprovado` /
  `Test-ManifestoComprovaBackup` aplicam o MESMO crivo a todos os manifestos
  (`[BACKUP_INCOMPLETO]`, `[BACKUP_NUVEM]`, `[BACKUP_EFS]`, `[BACKUP_REPARSE]`).
  Publicação em duas fases em `Backup-UserProfile`: manifesto `.tmp` gravado,
  relido e com hash → pasta com nome final → manifesto com nome final e hash
  conferido; se a 2ª fase não se confirma, a pasta volta a `.parcial`. Os
  limites gravados no manifesto deixaram de dizer "restauração testada só em
  laboratório" (nunca foi testada): agora "restauração NÃO testada pela
  ferramenta".
- Casos: Q1.1 (controle) – Q1.10.

### 1.2 QA-02 — telemetria sem identidade em claro

- **7.7.0:** a máscara era uma substituição por expressão no texto JSON, só com
  as identidades já conhecidas: conta AD diferente da pasta, outro domínio, DN,
  nomes de DC, SID base, nome Unicode ou curto e mensagens livres passavam.
- **7.8.0:** máscara ESTRUTURAL do objeto (`ConvertTo-ObjetoMascarado`):
  identidades colhidas do próprio relatório (`Get-IdentidadesObjeto`, inclusive
  planos e histórico); campos de identidade pseudonimizados; campos de SID com o
  RID preservado e a base mascarada; texto livre com identidades e padrões (SID
  base, DN, UNC, IPv4, `Users\`, fronteira de palavra Unicode); chaves e códigos
  nunca mascarados; JSON sempre válido; mesmo formato (Esquema 1).
  `Remove-SegredoTexto`: o token nunca vai para o log nem para o motivo, mesmo
  ecoado pelo coletor no erro. Nenhum envio HTTP real nos testes.
- Casos: Q2.1–Q2.3, A12.10.

### 1.3 QA-03 — simulado nunca soma no real

- **7.7.0:** a opção 9 (simulação) usava os mesmos contadores da execução real:
  "seriam removidos" virava "removidos" no relatório.
- **7.8.0:** `$Script:StatsSimulados` separado; `Add-ContadorExecucao` soma na
  natureza atual; operações registradas com `OperationId` e natureza
  (Real/Simulada/Leitura). O resumo da opção 9 é o que ELA contou.
- Casos: Q3.1–Q3.3, A12.1.

### 1.4 QA-04 — conta sem perfil com processo vivo

- **7.7.0:** `Remove-ContaLocalSemPerfil` não consultava os processos do SID.
- **7.8.0:** `Get-ProcessosPorSid` antes da remoção; processo vivo
  (`[PROCESSO]`) ou consulta não confiável (`[PROCESSO_INDET]`) ⇒ preservada.
- Casos: Q4.1–Q4.3.

### 1.5 QA-05 — prazo e ESC do AD em cada etapa

- **7.7.0:** o prazo da rodada e o ESC só eram vistos antes do lastLogon:
  topologia, busca do objeto e grupos rodavam mesmo com o prazo vencido.
- **7.8.0:** `Get-InterrupcaoConsultaAD` antes da topologia, de cada busca e
  dos grupos (tokenGroups), em `Get-EvidenciaAtividadeAD` e
  `Get-PrivilegioContaAD`; códigos `AD_PRAZO_ESGOTADO` / `AD_CANCELADO`
  (estado Desconhecido ⇒ perfil preservado). `Invoke-RevalidacaoImediata` tem
  prazo próprio quando não há rodada ativa.
- Casos: Q5.1–Q5.5; teste 760 L5 reforçado (seção 7).

### 1.6 QA-06 — duração monotônica

- **7.7.0:** duração = `Get-Date` − início, formatada `hh:mm:ss`: negativa
  quando o relógio era ajustado para trás e "dava a volta" depois de 24 h.
- **7.8.0:** `Get-DuracaoExecucao` pelo relógio monotônico do processo,
  formato `[d.]hh:mm:ss` (`TimeSpan` 'c'), nunca negativa; console, JSON e HTML
  mostram a MESMA duração (um único fechamento).
- Casos: Q6.1–Q6.3, A12.1.

### 1.7 QA-07 — histórico da sessão

- **7.7.0:** cada avaliação reescrevia o plano e os totais: uma execução seguida
  de uma avaliação vazia apagava do relatório o alvo removido.
- **7.8.0:** `Add-PlanoHistorico` guarda todos os planos da sessão (o JSON os
  traz em `HistoricoPoliticas`; `PoliticasPerfis` continua sendo o último);
  totais da sessão por SID, nunca reescritos para menos.
- Casos: Q7.1, A12.3.

### 1.8 QA-08 — "perfis preservados" depois de remoções

- **7.7.0:** com a consulta AD parcial, o cabeçalho dizia "PARCIAL — perfis
  preservados" mesmo depois de remoções.
- **7.8.0:** `Get-ModeloContextoIdentidade`: "— N removido(s); M não
  confirmado(s) preservado(s)"; sem remoção, "perfis preservados" continua.
- Casos: Q8.1.

### 1.9 Achado da matriz A10 — data de último uso "zero"

- **7.7.0:** um último uso local "zero"/sentinela (FILETIME 0 = 1601-01-01,
  `DateTime.MinValue`) na fonte confiável era lido como uso muito antigo: o
  perfil (ou a conta local sem perfil) passava na regra **Local >365 dias, SEM
  backup**, sem nenhuma prova de inatividade. (O lado AD já tratava zero como
  ausência de prova.)
- **7.8.0:** `Get-AvaliacaoUsoLocal` trata data anterior a 1990 na fonte
  confiável ou na conservadora como ausência de prova (`SemFonte`) ⇒
  Indeterminado, preservado. É uma função EXPORTADA: a mudança é só para esse
  caso de borda. Não há relato de campo — foi encontrado pelos testes de borda.
- Casos: A10.7, A10.10 (falham na 7.7.0).

## 2. Relatório final: um snapshot, três formatos

`Privado/20-Snapshot-Relatorio.ps1` (novo): registro de operações, contadores
simulados, histórico de planos, snapshot e relatório. `Write-FinalReport`
calcula término e duração, status e código preliminares, **fecha o snapshot
uma vez** (`Close-SnapshotExecucao`), publica o JSON, reavalia o status (falha
do JSON obrigatório ainda conta), publica o HTML opcional e imprime o resumo —
todos da MESMA base. Nada do Windows, do AD ou dos navegadores é consultado ao
serializar (A12.2: zero chamadas a coletores). Publicações acontecem depois do
fechamento e ficam em `$Script:Estado.Publicacoes` (estado CONFIRMADO).

### 2.1 Apresentação

Ordem do console e do HTML: resultado e motivos ("O que precisa de atenção"),
código de saída, reinício pendente; REALIZADO × SIMULADO (arquivos, tamanho,
**perfis e contas locais em linhas separadas**, backups verificados ×
planejados, ignorados, abortados/falha); módulos com efeito (realizado /
simulado / NÃO realizado / não executado), duração e próximo passo; etapas das
políticas; backups com manifesto, hash e limites; erros e avisos (o console
mostra os 5 primeiros e diz que o resto está no log; o HTML mostra todos);
artefatos.

- "Tamanho" é a SOMA dos arquivos removidos (processado); a variação real do
  espaço livre **não é medida** — dito no console, no JSON (`NotaEspaco`) e no
  HTML.
- Por alvo: "Preservado — evidência indisponível ou incompleta (não avaliado
  como inativo)", "Preservado — bloqueado por proteção", "Preservado — regra
  satisfeita, remoção não autorizada", "Preservado — atividade recente
  comprovada", "Removido — pós-condição confirmada" / "(pós-condição NÃO
  confirmada)", "Simulado — nada alterado", "não avaliado". Sem avaliação na
  sessão: "não avaliado" não é "nenhum inativo".
- Status e código de saída iguais nos três formatos, inclusive cancelado,
  falha de tarefa pedida, reinício pendente e falha do JSON obrigatório
  (A12.7, A12.8).

### 2.2 HTML local (opcional)

- `-RelatorioHtml` ou `GerarRelatorioHtml=true` ⇒
  `Manutencao_Windows_<RunId>.html` ao lado do log.
- Autocontido e offline: CSS e um único script embutidos; nenhum recurso
  externo, CDN ou envio. Content-Security-Policy `default-src 'none'`; o script
  é FIXO (nunca recebe dados) e autorizado por hash SHA-256 (calculado sobre o
  texto com quebras LF, como o navegador o vê).
- Tudo escapado (`ConvertTo-TextoHtml`: `& < > " '`; controles viram U+FFFD);
  letras acentuadas ficam como estão (documento UTF-8, fonte legível).
- Filtros (Todos / Exigem atenção / Removidos / Simulados) só com JavaScript;
  sem JavaScript, filtros ocultos e todas as linhas visíveis; detalhes em
  `<details>`; foco visível; estado sempre em texto (`[OK]`, `[ATENÇÃO]`,
  `[FALHA]`); impressão A4 com detalhes abertos.
- Publicação por temporário: `.tmp` gravado, relido (tamanho, RunId,
  fechamento do documento), movido e conferido. Falha ⇒ `.tmp` removido, JSON e
  log intactos, "Relatório HTML ….: FALHOU — <motivo>" no console e no log;
  status e código de saída inalterados; "publicado" só com o arquivo
  confirmado. A manutenção nunca é reexecutada para gerar um artefato.

### 2.3 JSON: esquema 2 e migração

- **Mantidos com o mesmo nome e significado**: todos os campos da 7.7.0
  (`RunId`, `Versao`, `ScriptHash`, `Status`, `ExitCode`, `Metricas`,
  `ModulosDetalhe`, `PoliticasPerfis`, `PoliticaInativosAD`, `Erros`, `Avisos`,
  `Log`…).
- **Mudança de valor** (documentada): `Duration` agora vem do relógio
  monotônico e usa `[d.]hh:mm:ss` — igual ao antigo abaixo de 24 h; acima,
  ganha o prefixo de dias (antes "dava a volta"). `Metricas` passa a ser só o
  REALIZADO (antes a simulação da opção 9 somava nele).
- **Novos**: `Esquema` (2), `SimulacaoNaSessao`, `DuracaoSegundos`,
  `MetricasSimuladas`, `MetricasSessao` (realizado × simulado × análise),
  `Resultado` (status, código, motivos, reinício pendente), `Tempo`,
  `Operacoes`, `HistoricoPoliticas`, `Backups`, `Privacidade`, `Artefatos`.
- Consumidores do JSON (RMM/Intune/SCCM) que leem os campos antigos não
  precisam mudar; quem somava `Metricas` com a simulação deve ler
  `MetricasSimuladas`.

### 2.4 Privacidade

O JSON e o HTML LOCAIS são relatórios de auditoria e contêm identidades
(contas, SIDs, caminhos, computador, domínio); o campo/rodapé `Privacidade`
declara isso e o acesso esperado (administradores e suporte; pasta de log
protegida). Nenhum dos dois promete "sem dados pessoais". A telemetria
(opcional) é outro corpo, mascarado (seção 1.2). Evidência de backup:
verificação, manifesto, hash e limites — "restauração NÃO testada nesta
execução".

## 3. Tela principal (proposta HTML)

| Proposta | Na 7.8.0 |
|---|---|
| "Manutenção Windows 7.8" + "v7.8.0 · Interface técnica" | igual |
| "Windows 11 · PC-EXEMPLO · IP … · Administrador" | igual (separador `·`; "Sem elevação" sem administrador) |
| "Domínio da máquina: empresa.exemplo \| Conta da sessão: EMPRESA" | igual a partir de 100 colunas; **em 80 colunas, "Máquina:"/"Sessão:"** (regra da rc6: rótulos curtos quando a linha não cabe; o valor nunca é cortado). "Consulta AD:" continua na linha (requisito da rc6, corrigido pelo QA-08) |
| "Segurança do dispositivo" + "Consulta às 14:05 · há 2 min · somente leitura" | "Consulta às HH:mm · há N min · **válida até HH:mm** · somente leitura" — a validade é requisito da rc4 e foi mantida; sem espaço, sai sem "somente leitura" |
| item → estado → texto (TPM 2.0 [OK] Presente e pronto) | igual |
| regras: regra \| backup \| nota; "Modo: avaliação · exclusão bloqueada" | igual ("SEM BACKUP", "Backup precisa ser verificado", "Inatividade AD comprovada", "Precede as demais regras") |
| subtítulos das opções | nas opções 2, 9 e 14, só quando cabem (nível 0) |
| rodapé "Diagnóstico e evidências completos: opção 7 · Log: …" | igual |

Mudanças em funções da tela: `Get-ModeloPainel`, `Add-LinhasPainel`,
`Add-LinhasCabecalho`, `Get-ModeloCabecalho` (comentário), `Get-ModeloPoliticas`,
`Add-LinhasPoliticas`, `Get-ModeloMenuTecnico`, `Add-CelulasItemMenu`,
`Add-LinhasMenu`, `Format-TelaPrincipal`, `Write-LinhasTela`,
`Initialize-TemaCores` — todas declaradas.

## 4. Acessibilidade

- Contraste: o mapa de cores da 7.5 (>= 4,5:1 em todas as paletas conhecidas
  do modo; o resto vira a cor do tema) vale para a tela nova — A11.7 confere
  TODA cor que a tela da 7.8 usa, em Claro e Escuro; `NO_COLOR` tira todas.
- **Recurso ASCII** (novo): `TelaAscii=true`, `MW_TELA_ASCII=1` ou console cuja
  codificação não representa `─`/`·` ⇒ cada símbolo vira UM caractere ASCII
  (`─ · • — – … → ≥ ≤` → `- | * - - . > > <`), sem mudar a largura de nenhum
  segmento (o layout já calculado continua válido; "…" vira "." e não "...",
  que passaria da largura). Letras acentuadas ficam. Fonte raster sem o glifo
  não é detectável: use a configuração.
- Estados nunca só por cor: marcadores em texto na tela, no console e no HTML.
- Nada no terminal é alterado (750 A7.5).

## 5. Compatibilidade

`Tools/Compare-Contrato.ps1 -FalharEmQuebra` 7.7.0 → 7.8.0: **0 quebras**.

| Área | Item | Antes | Depois |
|---|---|---|---|
| Parâmetro | `-RelatorioHtml` | (não existe) | `[switch]` |
| Configuração | `GerarRelatorioHtml` | (não existe) | bool, padrão `false`, não destrutiva |
| Configuração | `TelaAscii` | (não existe) | bool, padrão `false`, não destrutiva |

Parâmetros 13 → 14; códigos de saída 11 = 11; tarefas 21 = 21; chaves de
configuração 63 → 65. Funções exportadas: as mesmas 9 (A13.3).
`Config/config.json` e `Config/config.schema.json` (regenerado) trazem as duas
chaves novas. Mudanças de valor: `Duration`/`Metricas` do JSON (2.3) e
`Get-AvaliacaoUsoLocal` para datas sentinela (1.9).

## 6. Paridade com a 7.7.0

`Tests/baseline-funcoes-v7.7.0.txt` e `Tests/impressao-funcoes-v7.7.0.json`
(323 funções). Das 323, **289 têm o texto idêntico**; as 34 alteradas estão em
`Tests/Alteracoes-Declaradas.ps1` com o motivo (21 das correções e do
relatório, 12 da tela/acessibilidade, 1 do achado A10); nenhuma sumiu. 34
funções novas (357 no total): `Add-BackupEvidencia`, `Add-ContadorExecucao`,
`Add-OperacaoRegistro`, `Add-PlanoHistorico`, `Add-SelecaoSessao`,
`Close-SnapshotExecucao`, `ConvertTo-ObjetoMascarado`, `ConvertTo-PseudonimoSid`,
`ConvertTo-RelatorioHtml`, `ConvertTo-TextoAsciiTela`, `ConvertTo-TextoHtml`,
`Get-ClasseAlvoRelatorio`, `Get-ClasseItemManifesto`, `Get-DuracaoExecucao`,
`Get-IdentidadesObjeto`, `Get-InterrupcaoConsultaAD`, `Get-LinhasRelatorioFinal`,
`Get-MotivosManifestoNaoComprovado`, `Get-MotivosResultado`, `Get-NaturezaAtual`,
`Get-NaturezaPlano`, `Get-ProximoPassoModulo`, `Get-ResumoItemPlano`,
`Get-RotuloStatusRelatorio`, `Get-TextoBytes`, `Get-TextoResultadoAlvo`,
`Get-TotaisPerfisSessao`, `New-SnapshotExecucao`, `Register-Publicacao`,
`Remove-SegredoTexto`, `Reset-RegistroOperacoes`, `Test-ManifestoComprovaBackup`,
`Test-TelaAscii`, `Write-HtmlReport`. A lista é por versão e a cadeia continua: 760 M10 (contra a
7.5.0) e 770 V1 (contra a 7.6.0) aceitam as alterações declaradas pelas
versões POSTERIORES e continuam exigindo a própria lista exata; 780 V1 exige a
lista da 7.8.0 exata.

## 7. Mudanças em testes existentes (cada uma comentada com "# 7.8 —")

Nenhum caso removido, renomeado ou afrouxado; os textos esperados mudaram para
os da proposta.

| Suíte | Casos | Motivo |
|---|---|---|
| RevisaoRc7 (contrato visual) | Y1.1–Y1.6, Y1.8, Y1.9, Y1.13, Y2.3 | textos e ordem da proposta HTML; Y1.4 agora exige também "válida até" (e "somente leitura" em 100/120) |
| RevisaoRc6 | W6.1, W6.2, W6.5, W6.13, W6.14 | "Domínio da máquina:"/"Conta da sessão:", valor DNS sem "AD ", título "Segurança do dispositivo" |
| AnaliseRc3 | R3.1, R3.2, R3.5, R3.6, R3.8, R4.1, R4.3 | separador `·`; título; item → marcador; "Consulta às … · válida até …" |
| AnaliseRc3 | R3.18 | lista de funções que podem ler o estado inclui `New-SnapshotExecucao` |
| Painel | G3.6, G3.11, R9, M2, M17 | título; item → marcador (e `[OK]` proibido nas duas ordens); rodapé da opção 7 |
| RevisaoRc8 | Z3.2 | separador `·` |
| Revisao750 | A8.1, A8.2 | separador `·`; "Modo: avaliação · exclusão bloqueada"; "SEM BACKUP"/"Precede as demais regras" |
| Revisao760 | M10 | paridade aceita as alterações declaradas pelas versões posteriores |
| Revisao760 | L5 | **mais forte**: ESC antes da topologia ⇒ NENHUMA leitura bem-sucedida, `Cancelado` e `AD_CANCELADO` (QA-05) |
| Revisao770 | V1 | como M10 |

`Tools/Test-RelatorioSuite.ps1`: suíte `Revisao780` no gate (16 suítes).
`Tools/pontos-de-mutacao.json`: 3 pontos novos revisados
(`Backup-UserProfile|Remove-Item`, `Write-HtmlReport|Move-Item`,
`Write-HtmlReport|Remove-Item`) e a guarda do `Move-Item` do backup reescrita
para a publicação em duas fases.

## 8. Suíte nova `Tests/Invoke-TestesRevisao780.ps1` (65 casos)

| Grupo | Casos | O que prova |
|---|---|---|
| Q | 29 | QA-01..QA-08 reproduzidos (27 falham na 7.7.0; Q1.1 e Q4.3 são controles) |
| V | 2 | paridade com a 7.7.0; declarações com motivo e só de funções que existiam |
| A10 | 10 | bordas das políticas pela decisão única (pura) |
| A11 | 8 | tela por objetos; A11.8 confere que o roteiro manual da 7.8 existe e marca NÃO TESTADO |
| A12 | 10 | relatório: mesma base, sem recoleta, documento grande, impressão, escape/CSP, falhas de publicação, estados, distinções, privacidade |
| A13 | 6 | release: versão, arquivos do módulo, exportações, configuração, codificação, pureza |

Equivalência do bundle: o `New-Pacote` gera o `.psm1` empacotado, confere cada
região contra a fonte e roda TODAS as suítes sobre o pacote montado (seção 9).

## 9. Resultados

Gate na FONTE (16 suítes × 2 edições, nesta máquina: Windows 11 Pro for
Workstations 10.0.26300; sem `NO_COLOR`), resultados em `Tests/Resultados`:

| Suíte | Casos | Windows PowerShell 5.1.26100 | PowerShell 7.6.6 |
|---|---|---|---|
| Revisao780 (nova) | 65 | 65/65 | 65/65 |
| Revisao770 | 21 | 21/21 | 21/21 |
| Revisao760 | 57 | 57/57 | 57/57 |
| Revisao750 | 79 | 79/79 | 79/79 |
| RevisaoRc8 | 29 | 29/29 | 29/29 |
| RevisaoRc7 | 18 | 18/18 | 18/18 |
| RevisaoRc6 | 82 | 82/82 | 82/82 |
| RevisaoRc5 | 27 | 27/27 | 27/27 |
| QA | 67 | 67/67 | 67/67 |
| AnaliseRc3 | 70 | 70/70 | 70/70 |
| Painel | 91 | 91/91 | 91/91 |
| TelaAleatoria | 18 | 18/18 | 18/18 |
| Regressao (Pester) | 120 | 120/120 | 120/120 |
| Logica (Pester) | 175 | 175/175 | 175/175 |
| Windows (Pester) | 374 | 374/374 | 374/374 |
| Launcher | 16 | 16/16 | 16/16 |
| **Total por edição** | **1 309** | **1 309/1 309** | **1 309/1 309** |

- Total 2 618 casos (7.7.0: 2 488; +130 = 65 da Revisao780 × 2), **0 falhas**;
  `relatorio-nunit.xml`/`relatorio-junit.xml`: 32 suíte×edição, 2 618 casos,
  0 falhas. Contrato de casos (`Tests/contrato-suites.json`): 16 suítes,
  1 309 casos (+65, nenhum removido). `Tools/Test-Pacote.ps1
  -VerificarResultados`: 456 verificações, 0 falhas. Tempo do gate na fonte
  (as duas edições em sequência): 1 799 s.
- Na primeira passada oficial a Revisao780 reprovou no 5.1 o caso A13.5
  (um `.ps1` da própria suíte com quebra LF depois de uma edição): corrigido
  e a suíte rodada de novo nas duas edições (65/65). Antes, no 5.1, o caso Q1.9
  reprovava por um defeito do TESTE (lista de um item desdobrada, sem `.Count`
  no 5.1) — corrigido no teste; o produto estava certo.
- O 1º ensaio do `New-Pacote` reprovou A13.2 no PACOTE: o caso só conhecia o
  layout da FONTE (`Privado\` + `$Script:ArquivosModulo`). Passou a conferir
  também o pacote empacotado (uma região `#region <arquivo> sha256=` por
  arquivo, na ordem, `20-Snapshot-Relatorio.ps1` por último, FileList = `.psd1`
  + `.psm1`); a suíte e o controle negativo foram rodados de novo.
- **Controle negativo** (a suíte da 7.8.0 contra a FONTE 7.7.0;
  `Tests/Resultados/controle-negativo-770-Invoke-TestesRevisao780-{ps51,ps7}.json`),
  igual nas duas edições: **16 passam, 49 falham**. Falham: 27 das 29
  reproduções Q (Q1.1 e Q4.3 são controles e passam), A10.7 e A10.10 (data
  zero), V1/V2, A11.1, A11.4, A11.5, A11.6, os 10 de A12, A13.1, A13.2, A13.4,
  A13.6. Passam na 7.7.0, como esperado (garantias que já valiam): A10.1–A10.6,
  A10.8, A10.9, A11.2, A11.3, A11.7, A13.3, A13.5 e A11.8 (que confere o
  roteiro manual da PRÓPRIA pasta de testes, não o código).
- **Mutação** (cada correção desfeita numa cópia, só a suíte 780, PowerShell
  7): **19/19 mutantes mortos.**

  | Mutação | Casos que reprovaram |
  |---|---|
  | QA-01 nuvem só se não for reparse | Q1.8 |
  | QA-01 junction tratada como arquivo comum | Q1.9 |
  | QA-01 destino sem o crivo | Q1.3, Q1.5 |
  | QA-02 objeto sem máscara | Q2.1 |
  | QA-03 simulado no contador real | Q3.1, Q3.2, Q3.3 |
  | QA-04 processos não consultados | Q4.1, Q4.2 |
  | QA-05 prazo não verificado por etapa | Q5.1–Q5.5 |
  | QA-06 duração pelo relógio civil | Q6.1, Q6.3 |
  | QA-06 formato `hh:mm:ss` (dá a volta) | Q6.2 |
  | QA-07 plano fora do histórico | Q7.1 |
  | QA-08 sufixo antigo | Q8.1 |
  | A10 data zero aceita | A10.7, A10.10 |
  | painel sem "válida até" | A11.1, A11.5 |
  | ASCII "…" → "..." (muda a largura) | A11.6 |
  | snapshot refeito a cada formato | A12.1 |
  | consulta ao sistema durante a serialização | A12.1–A12.10 (A12.2 pela contagem de chamadas) |
  | HTML sem escape | A12.4, A12.5 |
  | hash da CSP calculado com CRLF | A12.5 |
  | falha do HTML registrada como publicada | A12.6 |

  (No 1º lote, a expectativa do mutante "relógio civil" listava Q6.2: errada —
  Q6.2 prova o FORMATO acima de 24 h, não a fonte do relógio; o mutante de
  formato foi acrescentado e Q6.2 o pega.)
- Gate no PACOTE empacotado (`New-Pacote`): montagem com o módulo empacotado conferido contra
  a fonte (22 regiões); `Test-Pacote` no pacote (258 verificações, 0 falhas);
  as 16 suítes × 2 edições NO PACOTE: 2 618 casos, **0 falhas**; NUnit/JUnit;
  `SHA256SUMS.txt` (166 arquivos); `-VerificarManifesto` (590, 0 falhas) e
  `-VerificarResultados` (390, 0 falhas); ZIP reextraído e conferido (722
  verificações, 0 falhas).

## 10. HTML no navegador (dados fictícios)

Um relatório gerado pelo próprio código (dados fictícios, com uma conta
chamada `conta.ficticia<script>alert(1)</script> "aspas" 'apos' & </script><img src=x onerror=alert(2)>`)
foi servido em 127.0.0.1 e aberto no navegador embutido do aplicativo
(Chromium): o script fixo executou (a CSP aceitou o hash), o console do
navegador ficou SEM mensagens (nenhuma violação de CSP), nenhum elemento
`<img>` existe na página, o nome aparece como texto, e o filtro "Removidos"
mostrou 1 de 3 alvos com "1 alvo(s) visível(is)" e `aria-pressed` correto. Não
testado: Edge/Firefox, JavaScript desligado num navegador real, leitor de tela,
impressão (seção Y4–Y6).

## 11. Medições

Só o que foi medido, nesta máquina, mediana de 5 execuções de
`Write-FinalReport` com o MESMO estado fictício nas duas versões (fonte
modular; JSON sempre; HTML só na 7.8 e só quando indicado):

| Cenário | Edição | 7.7.0 | 7.8.0 sem HTML | 7.8.0 com HTML |
|---|---|---|---|---|
| execução pequena (5 alvos, 2 erros) | 5.1.26100 | 117 ms | — | 137 ms |
| execução pequena (5 alvos, 2 erros) | 7.6.6 | 57 ms | — | 67 ms |
| documento grande (600 alvos, 300 erros) | 5.1.26100 | 198 ms | 448 ms | 1 444 ms |
| documento grande (600 alvos, 300 erros) | 7.6.6 | 108 ms | 277 ms | 607 ms |

Tamanho dos arquivos (documento grande): JSON 626 KB → 1 594 KB no 5.1 e
258 KB → 658 KB no 7 (o último plano agora aparece em `PoliticasPerfis`, como
antes, E em `HistoricoPoliticas`, mais operações e snapshot); HTML 322 KB.
Execução pequena: JSON 8 → 22 KB (5.1), HTML 12 KB. O custo é pago uma vez, no
fim da execução. 

Importação do módulo EMPACOTADO tirado do ZIP (`Import-Module` num processo
novo, mediana de 9): 7.7.0 → 7.8.0 = 184 → 201 ms no 5.1 e 182 → 195 ms no 7
(o `.psm1` empacotado tem 861 KB, 22 arquivos de origem). `New-Pacote`
completo (montagem, 32 suíte×edição no pacote, manifesto, reextração): 2 247 s.
ZIP: 166 arquivos, ~1,37 MB (7.7.0: 158 arquivos, 1,22 MB). Não medido:
tempo das operações de manutenção (não mudaram) e qualquer número num
endpoint real.

## 12. Limites (NÃO TESTADO) e observações

- **NÃO TESTADO** (roteiro em `Tests/TESTES-MANUAIS.md`, seção Y): console real
  (conhost e Windows Terminal, claro/escuro, NO_COLOR, ASCII, fonte raster);
  HTML em Edge/Firefox, sem JavaScript, com teclado e leitor de tela, e
  impressão A4; nomes hostis reais; falha real de gravação do HTML; QA-01 com
  OneDrive real, junction e EFS; QA-04 com processo real; QA-05 com DCs reais
  lentos e ESC; QA-06 com o relógio do Windows ajustado; QA-02 com coletor real;
  QA-03/07/08 numa sessão real; pacote assinado (`AllSigned`). Continuam valendo
  as seções N–X.
- Perfis com pastas conhecidas no OneDrive (arquivos sob demanda) **não têm
  backup verificável**: a Local >180 dias fica bloqueada para eles
  (`[BACKUP_NUVEM]`) — comportamento seguro, mas que reduz o que a regra remove.
- A telemetria continua mandando o relatório COMPLETO (mascarado), por decisão
  do solicitante; a matriz pedia um DTO mínimo. A máscara é estrutural, mas
  qualquer campo novo de identidade precisa entrar na lista de campos
  (`$Script:CamposIdentidadeTelemetria`).
- O pedido colado estava incompleto (seção inicial): requisitos que só estavam
  na parte cortada não foram vistos.
- Versões anteriores preservadas (SHA-256 conferido no fim da rodada, iguais
  aos registrados): 7.7.0 `A88BAAEE…B25C`, 7.6.0 `CB5E9BB0…4532`, 7.5.0
  `D39820B9…BDFD`, rc8 `DDDD5237…CEDF4`, rc7 `3CBFCA89…7BF2`, rc6
  `1246125A…7C88`; a pasta-fonte `Manutencao-Windows-v7.7.0` só foi lida.

## 13. Arquivos

Novos: `CHANGELOG-v7.8.0.md`, `Modulo/ManutencaoWindows/Privado/20-Snapshot-Relatorio.ps1`,
`Tests/Invoke-TestesRevisao780.ps1`, `Tests/Alteracoes-Declaradas.ps1`,
`Tests/baseline-funcoes-v7.7.0.txt`, `Tests/impressao-funcoes-v7.7.0.json`,
`Tests/Resultados/Invoke-TestesRevisao780-{ps51,ps7}.json`,
`Tests/Resultados/controle-negativo-770-Invoke-TestesRevisao780-{ps51,ps7}.json`.
Alterados: `Privado/01-Identidade-Estado.ps1`, `02-Configuracao.ps1`,
`03-Log-Relatorio.ps1`, `04-Ambiente-Privilegios.ps1`, `06-Motor-Limpeza.ps1`,
`08-Limpeza.ps1`, `10-Selecao-Backup-Exclusao.ps1`, `10b-Politica-AD9Meses.ps1`,
`10c-Decisao-Unica.ps1`, `13-Orquestracao.ps1`, `14-Interfaces.ps1`,
`16-Inicializacao.ps1`, `19-Telemetria.ps1`; entrada (`-RelatorioHtml`,
versão), `.bat`, manifesto e `.psm1` do módulo (versão e lista de arquivos),
`Config/config.json`, `Config/config.schema.json`, `README.md` (seção 0.78 e
estrutura), `Tests/TESTES-MANUAIS.md` (seção Y), as suítes da seção 7,
`Tools/Test-RelatorioSuite.ps1`, `Tools/pontos-de-mutacao.json`,
`Tests/contrato-suites.json`, os relatórios de `Tests/Resultados` e
`SHA256SUMS.txt`. Nada removido.
