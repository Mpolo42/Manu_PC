# CHANGELOG — v7.2.2 → v7.3.0

## FUNCIONALIDADES REMOVIDAS

**Nenhuma.** Matriz automática: v7.2.2 tinha 121 funções; a v7.3.0 tem 160
(121 mantidas, 39 novas, 0 removidas, 0 duplicadas). Os baselines da v7.2.0
(110) e da v7.2.1 (119) também estão integralmente presentes.

## MUDANÇAS INCOMPATÍVEIS (documentadas)

1. **`-Tarefas ExclusaoUsuarios`** deixou de ser auditoria: aplica a política
   real de exclusão, **sem backup**, de contas locais comuns e perfis inativos há
   mais de 365 dias. Para apenas listar, use `AuditoriaUsuarios`. `Tudo` não
   mudou e continua sem exclusão.
2. **Peers NTP preservados por padrão em qualquer máquina.** Até a 7.2.2,
   máquinas fora de domínio tinham os peers reescritos sempre; agora isso só
   ocorre com `ReconfigurarPeersNTP = true` e sem GPO/MDM sobre o W32Time.
3. **Hora sincronizada automaticamente no início** de toda execução operacional
   (`SincronizarHoraNoInicio`, padrão `true`).

## ADMISSÕES

- **As versões 7.2.0, 7.2.1 e 7.2.2 nunca carregaram**: `\"` dentro de string
  entre aspas duplas (linha 341) é erro de sintaxe no PowerShell. As
  verificações anunciadas nessas entregas eram checagens de balanceamento, não o
  parser. Corrigido; o parser real agora faz parte do processo.
- A 7.2.2 declarava a versão 7.2.1 (um patch abortou antes de gravar).
- Durante esta própria versão: um teste negativo passava pelo motivo errado
  (a cadeia de caminho era recusada antes da checagem da `ProfileList`); um
  defeito do harness de teste apagava a função real ao remover um mock; e um
  teste de encerramento de processos passava por uma guarda diferente da que
  dizia testar. Os três foram encontrados por testes positivos e de mutação e
  corrigidos.

## NOVO

- **Preparação inicial**: validação antecipada de tarefas (código 7 antes de
  qualquer alteração), elevação, bloqueio de instância única, sincronização de
  hora com flag comprovada por RunId, verificação de TPM/Secure Boot/certificados.
- **Servicing**: `CHKDSK /scan` → `DISM /RestoreHealth` → `SFC /scannow` →
  `DISM /AnalyzeComponentStore` → `/StartComponentCleanup` (se recomendado);
  reparo offline agendável sem reinício automático.
- **Atualização dos certificados UEFI** pelo fluxo oficial (KB5068202),
  idempotente, sem reinício, respeitando gestão por política e BitLocker.
- **Política de 365 dias** com proteções por código estável.
- **Contrato de estado por módulo** (Solicitado/Tentado/Executado/Realizado/
  Simulado, duração por Stopwatch, código nativo, evidências).
- Menu Técnico com 14 opções; menu Doméstico só lista usuários.
- 7 chaves de configuração novas (todas com consumidor): `SincronizarHoraNoInicio`,
  `VerificarSegurancaNoInicio`, `ReconfigurarPeersNTP`,
  `ExecutarServicingNaManutencaoCompleta`, `LimparComponentesSomenteSeRecomendado`,
  `PermitirAtualizacaoCertificadosUEFI`, `ExcluirInativos365SemBackup`.
- Parâmetro `-DiagnosticoLauncher` (somente testes).

## CORRIGIDO

- Código de saída contaminado pelo pipeline; relatório silencioso via `Write-Host`.
- Publicação do JSON aceitava destino que era diretório.
- Elevação quebrava argumentos terminados em `\` entre aspas.
- Launcher duplicava `-Modo`/`-Interface`; perdia valores com `&` entre aspas.
- Exclusão aceitava ausência da `ProfileList`; "órfão" sem confirmação positiva;
  processos por SID ambíguos (lista vazia × falha).
- `Clear-UserTemp` sem motivo agregado.
- Testes: `Test-Caso` aceitava arrays; carregador executava AST inválido;
  fixtures sem data; limite com duas leituras de relógio; precedência da
  vírgula; teste de JSON que não provocava a falha real; comparação por frases.

## FUNÇÕES NOVAS (39)

Enter-BloqueioManutencao, Exit-BloqueioManutencao, Get-AgoraUtc,
Get-CodigosMotivo, Get-DecisaoSincronizacaoHora, Get-DependenciasDeContas,
Get-EstadoCertificadosUEFI, Get-FonteHoraAtual, Get-InterpretacaoChkdsk,
Get-InterpretacaoDism, Get-InventarioCertificadosUEFI, Get-ResultadoSecureBoot,
Get-ResultadoSfc, Get-ResultadoTPM, Get-VolumeDoWindows,
Invoke-AtualizacaoCertificadosUEFI, Invoke-ComponentesDism,
Invoke-DiagnosticoVolume, Invoke-OperacaoLonga, Invoke-PoliticaInativos365,
Invoke-PreparacaoInicial, Invoke-ReparoImagemDism, Invoke-VerificacaoSfc,
Read-SaidaNativa, Register-Solicitacao, Remove-ContaLocalSemPerfil,
Request-ReparoOfflineVolume, Resolve-ExecutavelSistema, Set-CodigoSaidaFinal,
Start-ServicingSistema, Test-BitLockerParaUEFI, Test-ContaLocalAusentePorSid,
Test-FonteHoraDeRede, Test-HoraGerenciadaPorPolitica, Test-InatividadeExcedida,
Test-PodeExecutarServicing, Test-ReferenciaTemporal, Test-ReinicializacaoPendente,
Test-TravaExclusaoLiberada.

## TESTES

- `Tests/Invoke-TestesLogica.ps1` (novo, portátil): **171/171 PASS** no
  PowerShell 7.5.3 / Ubuntu 24.04 com dependências simuladas.
- Mutação: **16/16** defeitos reintroduzidos detectados.
- `Tests/Invoke-Tests.ps1` e `Tests/Test-Launcher.ps1`: **NÃO TESTADOS**
  (exigem Windows); passam no parser.
- **Nenhum teste em Windows real** nesta entrega.
