# CHANGELOG — v7.2.1 → v7.2.2

Versão de **correção de regressões, hardening, observabilidade e testes**.

## FUNCIONALIDADES REMOVIDAS

**Nenhuma.** Matriz gerada do código: v7.2.1 **119** funções → v7.2.2 **121**
(2 novas, 0 removidas). Verificado por teste automatizado contra
`Tests\baseline-funcoes-v7.2.1.txt`.

---

## 1. Regressões corrigidas (P0)

### 1.1 Dados pessoais do Firefox estavam bloqueados
A whitelist granular introduzida na v7.2.1 autoriza **caches exatos**.
`cookies.sqlite` e `places.sqlite` ficam na **raiz do perfil**, não em um cache —
logo `Clear-FirefoxPersonalData`, que usava `Remove-TemporaryItemSafely`, era
barrada pelo próprio motor. A funcionalidade existia e não funcionava.

Ampliar a whitelist para o perfil inteiro resolveria... e autorizaria junto
`logins.json`, `key4.db` e `cert9.db`. Solução: **motor dedicado**
`Remove-FirefoxPersonalDataSafely`, com lista **fechada** de dois arquivos e seis
verificações: nome autorizado → contexto permitido → perfil vindo de
`Get-PerfisDeNavegador` → arquivo diretamente no perfil (sem travessia) → cadeia
de ancestrais limpa → arquivo comum (não link, não diretório).

`Clear-FirefoxPersonalData` passou a usar `Get-PerfisDeNavegador`, a **mesma**
fonte da limpeza de cache: "perfil" significa a mesma coisa nas duas rotinas.

### 1.2 Autorização residual ao alternar navegadores
`Initialize-RaizesTemporarias` acumulava sobre o estado anterior. Desligar
"Outros navegadores" no menu **não** revogava os caches já autorizados. Agora
`RaizesTemporarias`, `CachesNavegadorAutorizados` e `RaizesPortateisEfetivas` são
zerados no início da reconstrução, e o menu 4b chama a reconstrução.

### 1.3 Âncora `C:` sobrevivente
`Invoke-RetencaoLogs` usava `GetPathRoot(...).TrimEnd('\')` → `C:`
(drive-relative). `Assert-NoUnsafeReparsePointChain` recebia essa âncora e a
validação falhava em silêncio: **a retenção nunca rodava** para pasta de log na
raiz de um volume. Todas as âncoras passam por `Get-CaminhoNormalizado`.

### 1.4 Relatório JSON gravado duas vezes
A v7.2.1 gravava o JSON, recalculava status/exit code e gravava **de novo** no
mesmo arquivo. Falha na segunda gravação deixava um JSON truncado. Agora é
**transacional**: serializa → `.tmp` → relê e valida (inclusive conferindo o
`RunId`) → `Move-Item` atômico. Publicação única; status e código recalculados
depois dela.

---

## 2. Hardening

| Item | Antes | Depois |
|---|---|---|
| `Get-DownloadsFolder` | criava `Downloads` com `New-Item` | só resolve; criação exclusiva de `New-DiretorioSeguro` |
| UNC | `\\servidor` era aceito | exige servidor **e** compartilhamento |
| Espaço livre UNC | só `DriveInfo` | + letra mapeada; falhando, `Conhecido=false` |
| Portáteis | nome não validado | validado contra o catálogo (`TorBrower` → código 7 no Corporativo) |
| Portáteis | qualquer propriedade | só `Navegador` e `Raiz`; desconhecida = erro/aviso |
| Portáteis | dedup textual | dedup **após normalização** (`D:\A\Tor`, `D:\A\Tor\`, `D:\A\X\..\Tor`) |
| Processos genéricos | fragmento derivado da pasta de dados | `PadroesExecutablePath` declarados no catálogo |
| `profiles.ini` | dependia da ordem `IsRelative`/`Path` | parser **por seção completa** |
| Perfil Gecko absoluto | só sob raiz portátil | + aceito quando dentro da raiz Gecko já autorizada |
| Backup | só tamanho | + `LastWriteTimeUtc` (tolerância 2s) → hash seletivo |
| Backup (hash estrito) | parava em 20 divergências | compara **todos** os arquivos |
| Destino de backup | contenção origem/destino | + recusa perfil de outro usuário, `TEMP`, pasta do Windows e cache autorizado |

---

## 3. Observabilidade

Cada módulo passou a registrar `Solicitado`, `Executado`, `Status`, `Motivo`,
`ItensProcessados`, `ItensIgnorados` e `BytesLiberados` — em paralelo ao status
textual antigo, preservado para compatibilidade e exposto no JSON como
`ModulosDetalhe`.

**O status agora influencia o resultado global.** Tarefa explicitamente
solicitada em `FALHOU` impede `SUCESSO`; em `PARCIAL`/`IGNORADO`/`BLOQUEADO`
força pelo menos `SUCESSO PARCIAL`. Caso obrigatório do requisito:
`-Tarefas Hora` com `w32tm /resync` falhando → módulo Data/hora `PARCIAL` →
`SUCESSO PARCIAL` → **ExitCode 4**.

---

## 4. Funções

**Novas (2):** `Remove-FirefoxPersonalDataSafely`, `Get-ModulosDaTarefa`.

**Alteradas (interface preservada):** `Clear-FirefoxPersonalData`,
`Initialize-RaizesTemporarias`, `Invoke-RetencaoLogs`, `Get-DownloadsFolder`,
`Get-EspacoLivreDestino`, `Test-CaminhoTotalmenteQualificado`,
`Write-JsonReport`, `Write-FinalReport`, `Get-StatusFinal`, `Set-StatusModulo`,
`Import-AppConfig`, `Get-CatalogoNavegadores`, `Get-NavegadoresInstalados`,
`Get-SidsDonosDeProcessos`, `Get-PerfisGeckoDeProfilesIni`,
`Test-IntegridadeBackup`, `Test-BackupDestino`, `Sync-SystemTime`,
`Show-Configuracoes`.

---

## 5. Testes

~290 casos (218 chamadas estáticas + expansões de laço). Novos grupos:

- **Firefox avançado:** cache normal preserva `cookies/places/logins/key4`; motor
  dedicado recusa `logins.json`, `key4.db`, perfil não reconhecido e travessia
  `..\`; autorizado remove só os dois arquivos da lista fechada.
- **Toggle de navegadores:** `false → true → false` sem autorização residual.
- **Âncora `C:\`:** retenção valida a cadeia e funciona; teste que falha se
  qualquer função de segurança produzir `C:`.
- **JSON obrigatório falhando na publicação final** (destino ocupado por um
  diretório): `JsonObrigatorioFalhou`, status ≠ SUCESSO, ExitCode ≠ 0.
- **Portáteis:** nome inválido, propriedade desconhecida, raiz relativa,
  duplicata após normalização.
- **UNC:** `\\servidor`, `\\servidor\`, `\\` inválidos; `\\servidor\share` e
  `\\servidor\share\pasta` válidos.
- **Módulos:** solicitado `PARCIAL` → ExitCode 4; solicitado `FALHOU` → sem
  SUCESSO; não solicitado não rebaixa; campos estruturados conferidos.
- **Backup:** timestamp divergente com tamanho igual; destinos impróprios.
- **`Get-DownloadsFolder`** não cria diretório.
- **`profiles.ini`** com `Path` antes de `IsRelative`.
- **Não regressão** contra os baselines da v7.2.0 **e** da v7.2.1.

---

## 6. Limitações conhecidas

- O `.bat` repassa parâmetros adicionais, mas o CMD tem limites próprios de
  quoting (`%`, `^`, `!`). Para automação com argumentos complexos, o caminho
  recomendado é chamar o `.ps1` diretamente.
- A tolerância de 2s no timestamp cobre FAT/exFAT; servidores SMB com relógio
  muito dessincronizado podem disparar hash desnecessário (custo, não risco).
- `Get-ModulosDaTarefa` mapeia tarefa → módulo por nome fixo: um módulo novo
  precisa ser registrado lá para influenciar o status global.
- A whitelist continua sendo montada no início da execução: perfil de navegador
  criado **durante** a execução não é autorizado — e não é limpo.
