# CHANGELOG — v7.1.1 → v7.2.0

Versão de **correção de defeitos + catálogo de navegadores**, com Prefetch
habilitado por padrão.

---

## FUNCIONALIDADES REMOVIDAS

**Nenhuma.**

As 110 funções da v7.1.1 continuam presentes (verificação programática:
`REMOVIDAS: []`). Foram acrescentadas 17. Todos os parâmetros, chaves de
configuração, menus, modos, tarefas corporativas e códigos de saída 0–8
permanecem válidos e com o mesmo significado.

---

## 1. CORREÇÃO CRÍTICA — lista de caminhos críticos era uma string

Presente desde a v7.0 e apontada corretamente na revisão desta versão.

```powershell
# ANTES (v7.0 → v7.1.1)
$Script:CaminhosCriticos = @(
    $env:SystemDrive + '\',      # <-- sem parênteses
    $env:SystemRoot,
    ...
)
```

Em PowerShell o operador vírgula tem precedência **maior** que o `+`. O parser
lia isso como:

```powershell
$env:SystemDrive + @('\', $env:SystemRoot, $env:SystemRoot + '\System32', ...)
```

Como o operando à esquerda é uma string, o `+` fazia **concatenação**: a
variável virava **uma única string** com todos os caminhos separados por espaço.

**Consequência:** `Test-CaminhoCritico` comparava o alvo com essa string única e
**nunca casava**. A barreira de caminhos críticos — `C:\`, `C:\Windows`,
`System32`, `SysWOW64`, `C:\Users`, `ProgramData`, Program Files e o perfil
atual — estava **inoperante** em todas as versões anteriores.

O dano prático era limitado porque a lista branca (`Assert-CaminhoTemporario`) e
`Assert-CaminhoPerfil` continuavam funcionando, mas uma das camadas de defesa
simplesmente não existia.

**Correção:** parêntese explícito no primeiro elemento, filtro que aceita apenas
strings não vazias e reembrulho em `@(...)` para garantir array real. Testes
verificam tipo, contagem mínima e pertinência individual de cada caminho,
inclusive com caixa diferente, barra final e `..`.

---

## 2. Cadeia de ancestrais (`Assert-NoUnsafeReparsePointChain`)

A v7.1.1 verificava reparse point **na raiz** e em cada item durante a recursão,
mas confiava em comparação textual de prefixo para decidir se um caminho estava
"dentro" da área autorizada. Se um ancestral intermediário fosse junction —

```
C:\Users\joao\AppData   →  junction  →  D:\OutroLugar
```

— então `C:\Users\joao\AppData\Local\Temp` *parecia* estar sob `C:\Users`.

**Agora:** cada componente existente entre a âncora confiável e o alvo é aberto
com `Get-Item -Force` e recusado se for junction, symlink, mount point ou outro
reparse point. Aplicado a: raízes e subpastas de temporários, raízes e perfis de
navegadores, perfil removido e fallback, origem e destino de backup, pasta de
logs e retenção, e raízes portáteis. `-ConfirmarResolucao` compara o caminho
validado com o `FullName` devolvido pelo sistema, detectando troca de caminho
entre validação e uso.

---

## 3. Prefetch habilitado por padrão

`LimparPrefetch = true` em todos os pontos de verdade: schema, `config.json`,
menu de configurações, README, changelog, exemplos e testes. Continua desligável,
continua exigindo elevação e continua respeitando Simulação/Auditoria, lista
branca, idade mínima, arquivos bloqueados e reparse points. O log registra que o
Windows recria o cache e que a primeira abertura de cada aplicativo pode ficar
temporariamente mais lenta.

---

## 4. Catálogo de navegadores (orientado a dados)

`Get-CatalogoNavegadores` passa a declarar, por navegador: nome, família,
processos, raízes candidatas, layout de perfis, subpastas de cache permitidas,
canais e status de suporte.

| Navegador | Família | Layout | Canais reconhecidos |
|---|---|---|---|
| Google Chrome | Chromium | User Data | Stable, Beta, Dev, SxS |
| Microsoft Edge | Chromium | User Data | Stable, Beta, Dev, SxS |
| Brave | Chromium | User Data | Stable, Beta, Nightly |
| Vivaldi | Chromium | User Data | Stable |
| Chromium | Chromium | User Data | Stable |
| Yandex Browser | Chromium | User Data | Stable |
| Avast Secure Browser | Chromium | User Data | Stable |
| AVG Secure Browser | Chromium | User Data | Stable |
| Opera | Chromium | Perfil único | Stable |
| Opera GX | Chromium | Perfil único | Stable |
| Mozilla Firefox | Gecko | Profiles | Stable |
| Waterfox | Gecko | Profiles | Stable |
| LibreWolf | Gecko | Profiles | Stable |
| Pale Moon | Gecko | Profiles | Stable |
| Tor Browser | Gecko | Profiles | **só por raiz explícita** |

**Não** são tratados como navegador: Edge WebView2, Electron, Teams, Discord e
caches de aplicativos. Não há varredura de disco em nenhuma hipótese.

**Detecção:** presença de raiz de dados reconhecida no perfil + validação de
cadeia de links. Registro/App Paths entram **apenas como evidência auxiliar** no
log — nunca autorizam limpeza sozinhos. Raiz não comprovável ou com link
inseguro ⇒ `NÃO SUPORTADO/IGNORADO`, sem excluir nada.

**Portáteis:** desativados por padrão; só por `RaizesNavegadoresPortateis`;
nunca descobertos; raiz de volume, Downloads, Desktop e pastas pessoais
genéricas são recusadas.

---

## 5. Somente cache — barreira explícita

`Test-AlvoDeCacheValido` é a última verificação antes de qualquer remoção de
subpasta de navegador: o alvo precisa constar na lista de caches daquele
navegador **e** nenhum componente do caminho pode ser artefato pessoal.

Preservados em Chromium: `Login Data`, `Cookies`, `Network\Cookies`, `History`,
`Bookmarks`, `Favicons`, `Web Data`, `Preferences`, `Secure Preferences`,
`Extensions`, `Sessions`, `Sync Data`, autofill, tokens e certificados.

Preservados em Gecko: `places.sqlite`, `cookies.sqlite`, `logins.json`,
`key4.db`/`key3.db`, `cert9.db`, `permissions.sqlite`, `extensions`,
`sessionstore` e backups de sessão, preferências e favoritos.

A função avançada do Firefox continua separada, `false` por padrão, fora de
`Tudo`, proibida no Corporativo e com confirmação `CONFIRMAR`. Ela **não** foi
estendida a outros navegadores.

---

## 6. Navegador em uso por SID, generalizado

`Get-SidsDonosDeProcessos` agrega os donos de todos os processos/canais de um
mesmo navegador. Com `IgnorarNavegadoresEmUso=true`, apenas o perfil **dono** do
processo é poupado — os demais são limpos. Dono ou SID indeterminado ⇒ ignora
conservadoramente. Nenhum processo é encerrado pela rotina de limpeza. Os dados
pessoais do Firefox agora também respeitam isso: com o Firefox aberto, a
operação é ignorada (remoção parcial corromperia o perfil).

---

## 7. Revalidação realmente imediata

O fluxo de conta local passou a ser:

```
seleção → confirmação → revalidação completa → backup obrigatório
  → NOVA revalidação completa após o backup
  → revalidação final imediatamente antes de remover a conta
  → remover conta → confirmar SID ausente
  → consultar Win32_UserProfile de novo → revalidar caminho e cadeia de links
  → remover perfil → fallback controlado → ProfileList órfã → verificação final
```

Nenhum objeto CIM obtido antes de um backup demorado é reaproveitado. Perfis de
domínio/Entra seguem fluxo equivalente sem tocar a identidade externa. "Órfão
local" ganhou ramo próprio, com mensagens e verificação próprias.

---

## 8. Backup obrigatório íntegro (fim do critério de 50%)

A v7.1.1 aceitava o backup se o destino tivesse ao menos metade dos bytes da
origem — um heurístico que aprovava backup pela metade.

**Agora:** manifesto completo da origem (caminho relativo → tamanho, sem limite
de profundidade), robocopy, manifesto do destino e comparação item a item.
Reprova se houver arquivo faltando, tamanho divergente, origem inacessível ou
código robocopy com bit 8/16 ligado (interpretação **bit a bit**, não `>= 8`).
`VerificarIntegridadeBackupPorHash` adiciona comparação SHA-256. O log traz
origem, destino, RunId, código robocopy interpretado, arquivos e bytes de origem
e destino, e a lista dos ignorados com motivo. Integridade não comprovada ⇒
exclusão bloqueada. UNC com espaço desconhecido continua suportado, mas isso
nunca converte backup parcial em válido.

---

## 9. Limite de inatividade estrito

"Mais de 180 dias" agora é `TotalDays > 180`, sem `[int]`.

| Inatividade real | v7.1.1 | v7.2.0 |
|---|---|---|
| 179,49 | não elegível | não elegível |
| 179,50 | **elegível** (arredondava para 180) | não elegível |
| 179,60 | **elegível** | não elegível |
| 179,99 | **elegível** | não elegível |
| 180,00 | elegível | **não elegível** |
| 180,01 | elegível | elegível |

`DiasInatividadeExato` decide; `DiasInatividade` (Floor) só aparece na tela e no
log. Fontes confiáveis/auxiliares e data conservadora inalteradas.

---

## 10. Alias de configuração

`TamanhoMaximoLogMB` saiu do `config.json` padrão, mas continua **aceito**:

| Situação | Comportamento |
|---|---|
| Só o alias | alimenta `LimiteDetalhamentoLogMB` + aviso |
| Só o canônico | prevalece |
| Ambos iguais | aceito |
| Ambos diferentes | **erro no Corporativo**; fora dele, aviso e o canônico prevalece |

A resolução usa os valores brutos lidos do JSON, então **não depende da ordem**
das propriedades no arquivo.

---

## 11. Auditoria, Simulação, logs e retenção

- Retenção **nunca** apaga em Auditoria ou Simulação: apenas relata o que
  removeria.
- Pasta de log validada com cadeia completa de ancestrais; nunca caminho
  crítico, raiz de volume ou pasta pessoal genérica.
- Retenção não recursiva e restrita ao padrão de nome gerado pela aplicação
  (`^Manutencao_Windows_.+\.(log|json)$`).
- Sem destino seguro de log: **Corporativo falha fechado** (código 7);
  Interativo tenta os destinos documentados e avisa.

---

## 12. `-Tarefas`, elevação e launcher

- `-Tarefas` aceita `A,B`, `"A;B"`, `"A, B"` e `@('A','B')`; normaliza caixa,
  espaços e duplicatas; valida item a item. Item inválido ⇒ código 7 no
  Corporativo, sem executar nada.
- Elevação: quoting construído explicitamente (espaços, `&`, parênteses,
  Unicode), `-Wait -PassThru` e **propagação do código de saída real** da
  instância elevada. `-Elevado` impede laço.
- BAT: mantém `/domestico`, `/tecnico`, `/simular`, `/auditoria` e ajuda; ganhou
  `/nopausa` para automação; **repassa qualquer parâmetro adicional** sem
  descartar; devolve o código real.

---

## 13. Assinatura e integridade

- `ExigirAssinaturaValida` (padrão `false`, para não quebrar o uso doméstico):
  quando `true`, assinatura Authenticode ausente ou inválida encerra a execução
  com **código 9** (novo; 0–8 inalterados).
- O relatório JSON traz `ScriptHash`, `ConfigHash`, `Assinatura` e a lista de
  navegadores detectados.
- A ferramenta continua sem baixar código e sem qualquer mecanismo de
  atualização automática.

---

## 14. Funções alteradas (interface preservada)

| Função | Problema anterior | Correção |
|---|---|---|
| `Get-NavegadoresInstalados` | 3 navegadores fixos no código | orientada ao catálogo; retorno superset compatível |
| `Clear-ChromiumCache` | lista de caches embutida | usa o catálogo; suporta layout de perfil único |
| `Clear-FirefoxCache` | só Firefox | atende toda a família Gecko; nome mantido |
| `Clear-BrowserCaches` | laço fixo Chrome/Edge/Firefox | percorre o catálogo; tela de detectados |
| `Clear-FirefoxPersonalData` | não checava processo | ignora com o Firefox aberto |
| `Backup-UserProfile` | critério de 50% | manifesto + robocopy bit a bit |
| `Test-BackupDestino` | já validava contenção | + interpretação de UNC e espaço indeterminado |
| `Remove-UserProfileControlled` | revalidação antes do backup | revalida depois do backup e antes de cada etapa |
| `Get-UltimoUsoPerfil` | `[int]` arredondava | `DiasInatividadeExato` + Floor só para exibição |
| `Test-ProtectedUser` | `-lt $Dias` | `-le $Dias` sobre o valor exato |
| `Import-AppConfig` | alias sem conflito; sem arrays | tipos `array<string>`/`array<path>`, conflito de alias |
| `Invoke-RetencaoLogs` | apagava em qualquer modo | bloqueada em Auditoria/Simulação; cadeia validada |
| `Request-Elevacao` | não esperava nem propagava | `-Wait -PassThru` + quoting explícito |
| `Start-CorporateRun` | dependia do ValidateSet | normaliza e valida `-Tarefas` |
| `Start-Logging` | destino sem validação de cadeia | valida cadeia e recusa caminhos impróprios |
| `Test-ConfigCoerencia` | — | valida navegadores e raízes portáteis |

**Funções novas (17):** `Assert-NoUnsafeReparsePointChain`,
`Get-ComponentesDoCaminho`, `Get-AncoraDeCaminho`, `Get-CatalogoNavegadores`,
`Test-NavegadorHabilitado`, `Test-AlvoDeCacheValido`, `Clear-CacheDeNavegador`,
`Test-RaizPortatilPermitida`, `Get-EvidenciaInstalacao`,
`Get-SidsDonosDeProcessos`, `Show-NavegadoresDetectados`, `Get-ManifestoPasta`,
`Test-IntegridadeBackup`, `Get-InterpretacaoRobocopy`, `Get-TarefasValidas`,
`Get-TarefasNormalizadas`, `Test-AssinaturaScript`.

---

## 15. Testes

`Tests\Invoke-Tests.ps1` roda com `.\Tests\Invoke-Tests.ps1` sem `-ScriptPath`
(o caminho é resolvido **depois** do bloco `param`, com três candidatos). São
~182 casos em execução (140 estáticos + expansões de laço), sem dependência de
Pester e sem qualquer operação destrutiva fora de `%TEMP%`.

Cobertura nova: array de caminhos críticos, reparse point em raiz/ancestral,
troca de caminho, catálogo completo, preservação de dados pessoais por família,
habilitação por chave, raízes portáteis, inatividade em 179,49/179,50/179,60/
179,99/180,00/180,01/181, alias em quatro combinações, `-Tarefas` em cinco
formatos, robocopy bit a bit, manifesto de backup (completo, incompleto,
divergente, Unicode), retenção em Auditoria/Simulação e não regressão das
funções da v7.1.1.
