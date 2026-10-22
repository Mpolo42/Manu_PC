# CHANGELOG — v7.1.0 → v7.1.1

Versão de **hardening**: correção de bugs, consistência, testes e confiabilidade.
Nenhuma funcionalidade nova de negócio, nenhuma funcionalidade removida.

---

## FUNCIONALIDADES REMOVIDAS

**Nenhuma.**

Todas as funções, menus, parâmetros, chaves de configuração, modos de execução,
rotinas de limpeza, backup, logs, relatórios, diagnóstico, sincronização de
horário e gerenciamento de perfis da v7.1.0 continuam presentes e acessíveis
pelos mesmos caminhos. Onde havia risco, foram **acrescentadas** validações,
travas e confirmações — nada foi apagado.

---

## 1. Bugs corrigidos

| # | Bug | Efeito na v7.1.0 | Correção |
|---|---|---|---|
| 1 | **Perfil removido mesmo com a conta local preservada** | `Remove-LocalUser` falhava, `$contaRemovida` ficava `$false` e o fluxo seguia apagando o perfil: o usuário continuava logando e perdia todos os dados | Fluxo obrigatório conta → confirmação independente → perfil. Falha aborta e preserva tudo |
| 2 | **Junction na raiz de limpeza** | `Clear-TargetFolder` fazia `Get-ChildItem` na raiz antes de checar reparse point: um `Temp` transformado em junction seria enumerado e seu destino apagado item a item | `Assert-NoUnsafeReparsePoint` roda **antes** de qualquer enumeração |
| 3 | **`-Recurse` final contornava validações** | Depois de processar filho a filho, `Remove-Item -Recurse` podia apagar itens que haviam sido deliberadamente ignorados | Remoção final sem `-Recurse`, só se o diretório estiver comprovadamente vazio |
| 4 | **Administrador indireto não detectado** | Só membros diretos de `S-1-5-32-544` eram considerados; `Domain Admins` aninhado passava despercebido e o usuário virava candidato | Expansão iterativa de grupos aninhados com proteção contra ciclos |
| 5 | **`null` no JSON gerava exceção** | `$v.GetType()` sobre `$null` lançava erro não tratado durante a leitura da configuração | Tipo reportado como `'null'` e erro de configuração controlado (exit 7) |
| 6 | **Chave desconhecida tratada igual em todo modo** | `"LimparChromee": false` derrubava a execução interativa inteira para padrões | Política por modo: erro em Corporativo, aviso nos demais |
| 7 | **Medição de backup limitada a 8 níveis** | Perfil profundo era subestimado e o teste de espaço aprovava indevidamente | `Measure-FolderExact` sem limite + `TAMANHO INDETERMINADO` quando algo é inacessível |
| 8 | **`/reliable:YES` amarrado aos peers** | Só era aplicado junto de `/manualpeerlist`; um DC que não deveria ter peers alterados não conseguia ser marcado | Operações independentes: `/config /reliable:YES /update` isolado |
| 9 | **`TamanhoMaximoLogMB` com nome enganoso** | O nome sugeria truncamento/rotação; a implementação só desligava o detalhamento | `LimiteDetalhamentoLogMB` como nome canônico, semântica documentada, alias legado aceito |
| 10 | **`Test-NavegadorEmUso` global demais** | Chrome aberto pelo usuário A impedia a limpeza do cache do usuário B | Correlação processo → SID → perfil; na dúvida, ignora |
| 11 | **`ProfileList` sem revalidação final** | As três condições eram checadas e o `Remove-Item` vinha depois, sem reler | Revalidação imediata (SID, `ProfileImagePath`, ausência da pasta) antes do `Remove-Item` |
| 12 | **Auditoria podia tocar em `w32time`** | `Sync-SystemTime` chamada em Auditoria alteraria serviço e configuração | Auditoria só lê `w32tm /query /source` |

---

## 2. Riscos corrigidos (sem remover funcionalidade)

- Exclusão de perfil sem confirmação de que a conta saiu → **abortada**.
- Enumeração de junction na raiz → **bloqueada**, funcionalidade de limpeza intacta.
- Administrador indeterminado → **não elegível**, gerenciamento de perfis intacto.
- Backup com tamanho desconhecido → **não presume espaço**, backup continua disponível.
- `/reliable:YES` em estação → **recusado com log**, funcionalidade preservada para DC.
- Dados pessoais do Firefox → continuam disponíveis, `false` por padrão, fora de `Tudo`, proibidos em Corporativo, com confirmação `CONFIRMAR`.

---

## 3. Proteções adicionadas

| Proteção | Onde |
|---|---|
| `Assert-OperationAllowed` (contexto: modo, elevação, trava global) | chamada de dentro de `Clear-TargetFolder`, `Remove-UserProfileFallbackSafely`, remoção de conta e de chave de registro |
| `Assert-NoUnsafeReparsePoint` (raiz não é junction/symlink/mount point) | antes de toda enumeração de raiz de limpeza e antes do fallback de perfil |
| Confirmação independente da remoção de conta (consulta CIM após o comando) | `Remove-UserProfileControlled` |
| Revalidação imediata da `ProfileList` | `Remove-OrphanProfileRegistry` |
| Contenção bidirecional origem ⇄ destino de backup | `Test-BackupDestino` |
| Verificação de sanidade do backup (copiado × estimado) | `Backup-UserProfile` |
| Verificação final diferenciada por identidade | `Remove-UserProfileControlled` |
| Expansão de grupos aninhados com limite de 64 iterações e detecção de ciclo | `Get-SidsAdministradores` |

---

## 4. Funções alteradas internamente (interface preservada)

| Função | Problema anterior | Correção | Funcionalidade preservada |
|---|---|---|---|
| `Get-SidsAdministradores` | só membros diretos | expande grupos aninhados; devolve `AninhadosCompletos` | mesma chamada, retorno superset (`Sids`, `Confiavel` continuam existindo) |
| `Clear-TargetFolder` | enumerava antes de checar link | valida contexto e reparse point da raiz | mesma assinatura e mesmo retorno |
| `Remove-TemporaryItemSafely` | `-Recurse` no fecho | remove diretório vazio sem `-Recurse`; conta ignorados | mesma assinatura |
| `Remove-ArvorePerfil` | `-Recurse` no fecho | idem | mesma assinatura |
| `Remove-UserProfileFallbackSafely` | sem checagem de contexto | + `Assert-OperationAllowed` e `Assert-NoUnsafeReparsePoint` | mantida, chamada pelos mesmos pontos |
| `Remove-UserProfileControlled` | seguia após falha da conta | aborta e preserva; verificação final por identidade | fluxo, prévia e confirmações mantidos |
| `Remove-OrphanProfileRegistry` | sem revalidação final | revalida SID + `ProfileImagePath` + ausência da pasta | mesma assinatura |
| `Test-BackupDestino` | validações parciais | + UNC, contenção inversa, caracteres inválidos, espaço indeterminado | mesma assinatura |
| `Backup-UserProfile` | medição por amostragem | `Measure-FolderExact` + log completo (origem, destino, RunId, código, estimado, copiado) | mesma assinatura |
| `Import-AppConfig` | `null` quebrava; unknown key sempre erro | tipo null-safe, arrays/objetos rejeitados, política por modo, alias legado | mesmo retorno |
| `Test-ProtectedUser` | não via aninhados | + motivos de administrador indeterminado | mesma assinatura |
| `Sync-SystemTime` | peers e reliable acoplados; rodava em Auditoria | separados; Auditoria só lê | mesma assinatura |
| `Test-NavegadorEmUso` | decisão global | **mantida** por compatibilidade; decisão fina passou a usar `Get-SidsDonosDeProcesso` | função continua existindo e sendo chamada |
| `Write-JsonReport` | sem hashes/tempos | + `ScriptHash`, `ConfigHash`, `StartTime`, `EndTime`, `Duration` | todos os campos anteriores mantidos |

**Funções novas (adições, não substituições):** `Assert-OperationAllowed`,
`Assert-NoUnsafeReparsePoint`, `Get-MembrosDeGrupo`, `Measure-FolderExact`,
`Get-EspacoLivreDestino`, `Get-SidsDonosDeProcesso`, `Get-SidDoPerfilPorPasta`,
`Get-HashArquivo`.

---

## 5. Compatibilidade preservada

- Todos os parâmetros da v7.1.0 continuam válidos, com os mesmos nomes e valores.
- Todos os códigos de saída mantidos (0–8), sem renumeração e sem códigos novos.
- `config.json` da v7.1.0 continua funcionando **sem edição**:
  `TamanhoMaximoLogMB` é aceito como alias legado e alimenta
  `LimiteDetalhamentoLogMB`.
- Menus Doméstico e Técnico com os mesmos itens e as mesmas confirmações
  (`DESTRAVAR`, `EXCLUIR`, `ENCERRAR`, `CONFIRMAR`).
- `ExclusaoUsuarios` continua aceito no Corporativo, com o mesmo significado
  documentado: **auditoria de candidatos**.
- Launcher `.bat` inalterado em interface (`/domestico`, `/tecnico`, `/simular`,
  `/auditoria`, `/help`) e continua propagando o código de saída.

---

## 6. Testes adicionados

- `Tests\Invoke-Tests.ps1` — 50 casos automatizados, sem dependência de Pester,
  carregando o script principal por AST (nenhuma operação destrutiva é executada).
- `Tests\TESTES-MANUAIS.md` — roteiro dos cenários que exigem máquina real:
  falha na remoção da conta, junction na raiz, grupo aninhado, backup, NTP por
  papel de máquina, navegadores por SID, simulação × real.

---

## 7. Padrões conservadores (inalterados ou reforçados)

```
ExcluirContasLocais           = false
PermitirRemoverPerfilDominio  = false
PermitirRemoverPerfilEntraID  = false
ForcarEncerramentoProcessos   = false
CriarBackupPerfil             = false
LimparDadosPessoaisFirefox    = false
LimparPrefetch                = false
IgnorarNavegadoresEmUso       = true
GerarRelatorioJson            = false
ModoSimulacao                 = false
```
