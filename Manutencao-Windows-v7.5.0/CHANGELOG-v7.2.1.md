# CHANGELOG — v7.2.0 → v7.2.1

Versão de **correção de regressão, hardening de caminhos, integridade de backup
e testes de integração**. Sem funcionalidades novas de negócio.

---

## FUNCIONALIDADES REMOVIDAS

**Nenhuma.** Matriz gerada do próprio código:

| Versão | Funções de nível superior |
|---|---|
| v7.1.1 | **93** |
| v7.2.0 | **110** (17 novas, 0 removidas) |
| v7.2.1 | **119** (9 novas, 0 removidas) |

> Correção do changelog anterior: a v7.1.1 tinha **93** funções, não 110. O
> número 110 é o total **da v7.2.0**. A contagem agora sai de
> `Tests\baseline-funcoes-v7.2.0.txt`, gerado do código, e é verificada por um
> teste automatizado em vez de escrita à mão.

---

## 1. P0 — a lista branca ignorava 12 dos 15 navegadores do catálogo

Regressão introduzida na v7.2.0 ao adicionar o catálogo.

`Get-CatalogoNavegadores` passou a conhecer Brave, Opera, Opera GX, Vivaldi,
Chromium, Yandex, Waterfox, LibreWolf, Pale Moon, Avast, AVG e Tor — mas
`Initialize-RaizesTemporarias` continuou montando a lista branca à mão, só com
Chrome, Edge e Firefox. O efeito no fluxo real:

```
navegador detectado → cache encontrado → Clear-TargetFolder
   → Assert-CaminhoTemporario → caminho fora de RaizesTemporarias
   → BLOQUEADO (fora da lista branca de limpeza)
```

Ou seja: os navegadores novos eram **detectados, exibidos e registrados**, mas
**nada era limpo**. A falha era segura (bloqueava em vez de apagar), porém a
funcionalidade anunciada não existia na prática.

**Correção:** a lista branca passou a ser **gerada pelo catálogo**, pelos mesmos
dados usados na detecção. Não existem mais duas listas para manter em sincronia.

---

## 2. Lista branca granular (caches exatos)

Em vez de autorizar a árvore `...\Chrome\User Data`, a v7.2.1 autoriza os
caminhos **exatos** de cache, por perfil:

```
...\User Data\Default\Cache
...\User Data\Default\Code Cache
...\User Data\Default\GPUCache
...\User Data\Default\Service Worker\CacheStorage
...\User Data\ShaderCache
```

Três barreiras independentes antes do motor de exclusão:

1. navegador reconhecido pelo catálogo;
2. perfil interno reconhecido;
3. cache explicitamente declarado (`Test-AlvoDeCacheValido`).

`Get-PerfisDeNavegador` e `Get-CachesDeclaradosDeNavegador` são a **fonte única**:
a mesma enumeração alimenta a lista branca e os limpadores. Se divergirem, o bug
do item 1 voltaria.

---

## 3. Normalização de raiz de volume (bug de âncora)

`Get-CaminhoNormalizado('C:\')` devolvia **`C:`** — forma *drive-relative*, cujo
significado depende do diretório atual daquele volume. Esse valor era usado como
âncora de segurança em `Get-AncoraDeCaminho` e em `Test-RaizPortatilPermitida`.

| Entrada | v7.2.0 | v7.2.1 |
|---|---|---|
| `C:\` | `C:` | **`C:\`** |
| `C:\Temp\` | `C:\Temp` | `C:\Temp` |
| `D:\` | `D:` | **`D:\`** |
| `\\srv\share\` | `\\srv\share` | `\\srv\share` |

Além disso, a concatenação `$ancora + '\'` produzia `C:\\` quando a âncora era a
raiz. As comparações passaram a usar `Get-PrefixoDeAncora` e
`Test-CaminhoSobAncora`.

`Test-CaminhoTotalmenteQualificado` (compatível com 5.1 e 7, sem depender de
`IsPathFullyQualified`) identifica `C:`, `C:pasta`, `pasta\x` e `\pasta` como
**não qualificados**. Em modo Corporativo, `DestinoBackup`, `PastaLogs`,
`-LogPath` e `-ConfigPath` relativos são **recusados** (código 7): o RMM não
garante qual será o diretório de trabalho.

---

## 4. Criação de diretório com ancestrais validados

`New-DiretorioSeguro`: localiza o **ancestral existente mais próximo**, valida a
cadeia até ele **antes** de criar qualquer coisa, cria, e revalida a cadeia
completa depois. Usado para pasta de log, destino de backup e relatórios. Antes
o `New-Item` vinha primeiro e a checagem depois — criar através de uma junction
já era criar no lugar errado.

---

## 5. Backup: origem mutável, extras e manifesto mais rico

- **Manifesto A → robocopy → Manifesto B → Manifesto do destino.** Se a origem
  mudou durante a cópia, o backup é refeito **uma vez**; se continuar mudando, a
  exclusão é abortada. Nunca se exclui um perfil com um backup que envelheceu
  durante a própria cópia.
- Manifesto passou a guardar **caminho relativo + tamanho + LastWriteTimeUtc**.
- `VerificarIntegridadeBackupPorHash=true` compara **todos** os arquivos (o
  limite de 20 comparações da v7.2.0 saiu).
- **Arquivos extras no destino** (`Destino − Origem`) são detectados e
  registrados; acima do limiar conservador (5 arquivos ou 5% da origem) o backup
  é considerado inválido — a pasta é nova por RunId, então extras são
  inesperados por construção.
- Conteúdo de arquivo nunca é registrado.

---

## 6. Perfis: marcadores e `profiles.ini`

- **Chromium:** além de `Default`, `Profile N`, `Guest Profile` e
  `System Profile`, um diretório interno é aceito quando tem marcador estrutural
  (`Preferences`, `Secure Preferences`, `History`, `Network` ou `Cache`).
  Nome sozinho não basta, e nenhum conteúdo é lido.
- **Gecko:** `profiles.ini` é interpretado apenas para descobrir diretórios.
  Perfil relativo dentro da raiz reconhecida é aceito; **caminho absoluto fora
  da raiz é protegido** e só entra se estiver sob uma raiz portátil declarada.
  `profiles.ini` nunca vira autorização para limpar caminho arbitrário.

---

## 7. Processos de navegador

`Get-SidsDonosDeProcessos` passou a receber as raízes esperadas. Para
executáveis genéricos (`browser.exe`, `opera.exe`, `firefox.exe`, `chromium.exe`)
o `ExecutablePath` do processo precisa bater com a instalação esperada. Sem
comprovação → **proprietário indeterminado** → nenhum perfil daquele navegador é
limpo. `ProcessId` e `ExecutablePath` entram na decisão; `CommandLine` não é
lido nem registrado.

---

## 8. Tor Browser coerente

`TorBrowser` agora consta em `NavegadoresAdicionaisHabilitados` no
`config.json`, mas a **trava real é a raiz explícita**: com
`NavegadoresPortateisConfigurados` e `RaizesNavegadoresPortateis` vazios, ele não
é procurado nem limpo — e a ferramenta **diz isso** num aviso, em vez de exigir
silenciosamente duas configurações independentes.

Novo formato estruturado (precedência sobre o legado):

```json
"NavegadoresPortateisConfigurados": [
  { "Navegador": "TorBrowser", "Raiz": "D:\\Apps\\Tor Browser\\Browser\\TorBrowser\\Data\\Browser" }
]
```

`RaizesNavegadoresPortateis` continua funcionando, é registrado como **formato
legado** e mantém a identificação conservadora pelo nome da pasta.

---

## 9. Log, retenção, JSON e ordem do código de saída

- **Retenção depois do cabeçalho.** Antes, a retenção rodava com `Add-Content` e
  logo em seguida o cabeçalho era gravado com `Set-Content`, apagando as
  mensagens. Agora: cria log → cabeçalho → retenção → registra o resultado.
- **`-LogPath` explícito em Corporativo é contrato:** se o caminho pedido não
  puder ser usado com segurança, a execução **falha fechado** em vez de trocar
  de destino em silêncio. O fallback continua nos modos interativos.
- **`ExigirRelatorioJsonNoCorporativo`** (padrão `false`, compatível): quando
  `true`, falhar ao gravar o JSON vira `SUCESSO PARCIAL` e código 4.
- **Ordem corrigida:** artefatos obrigatórios → status → código de saída →
  relatório. Antes o JSON era gerado depois do código já calculado, e uma falha
  de auditoria obrigatória não conseguia mais influenciar o resultado.

---

## 10. Funções

**Novas (9):** `Test-CaminhoTotalmenteQualificado`, `Get-PrefixoDeAncora`,
`Test-CaminhoSobAncora`, `New-DiretorioSeguro`, `Get-PerfisDeNavegador`,
`Get-CachesDeclaradosDeNavegador`, `Get-PerfisGeckoDeProfilesIni`,
`Test-EhPerfilChromium`, `Test-ManifestoEstavel`.

**Alteradas (interface preservada):** `Get-CaminhoNormalizado`,
`Get-AncoraDeCaminho`, `Assert-CaminhoTemporario`,
`Assert-NoUnsafeReparsePointChain`, `Initialize-RaizesTemporarias`,
`Clear-ChromiumCache`, `Clear-FirefoxCache`, `Get-NavegadoresInstalados`,
`Get-SidsDonosDeProcesso`, `Get-SidsDonosDeProcessos`, `Get-ManifestoPasta`,
`Test-IntegridadeBackup`, `Backup-UserProfile`, `Test-BackupDestino`,
`Start-Logging`, `Write-JsonReport`, `Write-FinalReport`, `Get-StatusFinal`,
`Get-ExitCodeFinal`, `Test-ConfigCoerencia`, `Import-AppConfig`,
`Remove-ArvorePerfil`, `Test-RaizPortatilPermitida`.

**Preservado sem alteração de comportamento:** todas as proteções de perfil
(trava `ExcluirContasLocais`, administradores diretos e aninhados, conta atual,
`Loaded`, sessões, SID, contas de serviço, RIDs reservados, caminho de perfil,
`ProfileList`, inatividade `> N`, revalidação pós-backup, processos por SID,
confirmação `EXCLUIR`), o fail-closed da conta local, o modo Corporativo
(`Diagnostico + AuditoriaUsuarios` sem `-Tarefas`, `Tudo` sem exclusão nem dados
pessoais, `ExclusaoUsuarios` = auditoria) e `LimparPrefetch = true`.

---

## 11. Testes

`Tests\Invoke-Tests.ps1` cresceu para **~250 casos** em execução, agora com
**integração de ponta a ponta**: uma árvore de perfil falsa é montada em
`%TEMP%` com 16 instalações de navegador (incluindo Chrome Beta, Brave Nightly,
Opera/Opera GX de perfil único, quatro Gecko e um Tor portátil) e o fluxo real é
exercitado — `Get-NavegadoresInstalados` → `Initialize-RaizesTemporarias` →
`Assert-CaminhoTemporario` → `Clear-CacheDeNavegador` → `Clear-TargetFolder` →
`Remove-TemporaryItemSafely`.

Para cada navegador: detecção → habilitação → lista branca → cache permitido →
arquivo de cache removível → arquivos pessoais intactos → pasta pessoal fora da
lista branca. Há ainda um caso de **remoção real** (fora de simulação) provando
que `Cache\teste.tmp` some e `Bookmarks`, `Login Data` e `Cookies` permanecem.

Também novos: normalização de raiz (`C:\`, `C:`, `C:\Temp`, `C:\Temp\..\Windows`,
`D:\`, UNC), backup com origem mutável, extras no destino,
`New-DiretorioSeguro` com junction ancestral e a matriz automática de não
regressão contra o baseline da v7.2.0.
