# Testes manuais — Manutenção Windows Unificada (roteiro acumulado até a v7.6.0)

> **v7.4.0-rc1 a rc5:** as seções **N**, **O**, **P**, **Q** e **R** (finais) listam
> o que as revisões candidatas precisam em laboratório antes de serem homologadas.
> Nenhum item de N, O, P, Q ou R foi executado no computador de desenvolvimento.

`Invoke-Tests.ps1` cobre o que é verificável sem alterar a máquina (validação de
caminhos, configuração fail-closed, critério de inatividade, matriz de proteção
de perfis). Os cenários abaixo **exigem uma máquina real** e não podem ser
automatizados com segurança — este arquivo é o roteiro para executá-los.

> Execute tudo primeiro com `-Modo Simulacao`. Depois repita em real numa VM
> descartável com snapshot.

---

## A. Correção crítica — falha na remoção da conta local (obrigatório)

**Cenário 50 do requisito.**

1. Crie uma conta local descartável e faça logon uma vez para gerar o perfil.
2. Force a inatividade: `-DiasInatividade 1` (ou aguarde).
3. Habilite `CriarBackupPerfil` com destino válido e `ExcluirContasLocais` na sessão.
4. **Provoque a falha** da remoção da conta — opções:
   - negue ao operador o direito de excluir contas (política local);
   - ou renomeie/impeça `Remove-LocalUser` e `net.exe` no PATH da sessão de teste.
5. Execute a exclusão do perfil.

**Resultado esperado**

```
ABORTADO: conta local não foi removida. Perfil preservado para impedir perda de dados.
```

Verificar, obrigatoriamente:

| Item | Estado esperado |
|---|---|
| Conta local | **presente** |
| Pasta do perfil | **presente e íntegra** (contar arquivos antes/depois) |
| `Win32_UserProfile` do SID | **presente** |
| `ProfileList\<SID>` | **presente** |
| `UsuariosComFalha` | **+1** |
| Código de saída | 6 (ou 4, se houve limpeza bem-sucedida na mesma execução) |

Nenhum arquivo do perfil pode ter sido removido.

---

## B. Junction na raiz de limpeza (obrigatório)

1. Crie `D:\DadosImportantes` com arquivos identificáveis.
2. Renomeie `C:\Users\<teste>\AppData\Local\Temp` e crie no lugar:
   `mklink /J "C:\Users\<teste>\AppData\Local\Temp" "D:\DadosImportantes"`
3. Rode a limpeza de temporários.

**Esperado**

```
SKIP: raiz de limpeza é junction/symbolic link/reparse point — ignorada INTEIRAMENTE.
```

- 0 arquivos removidos em `D:\DadosImportantes`;
- motivo registrado no log;
- execução continua nos demais alvos.

Repita com **symlink de diretório** (`mklink /D`) e com **mount point**
(`mountvol`). O comportamento deve ser idêntico.

---

## C. Junction dentro da árvore

1. Dentro de `...\AppData\Local\Temp`, crie `mklink /J sub D:\DadosImportantes`.
2. Rode a limpeza.

**Esperado:** o vínculo é tratado sem percorrer o destino; nenhum arquivo de
`D:\DadosImportantes` é removido; se o alvo estiver fora da lista branca, o item
é ignorado e registrado.

---

## D. Grupo administrativo aninhado (obrigatório)

Máquina em domínio:

1. Garanta `Administradores` → `DOMÍNIO\Domain Admins` → `usuario`.
2. Gere um perfil antigo para `usuario`.
3. Rode a auditoria de perfis.

**Esperado:** `usuario` aparece `[-]` com motivo
*"membro do grupo Administradores (direto ou por grupo aninhado)"*.

Sem linha de visão para o AD (cabo removido / DC indisponível), o esperado é
*"administrador INDETERMINADO (grupo aninhado não pôde ser expandido)"* e
**nenhum** perfil elegível na execução.

---

## E. Simulação × execução real

Para cada operação destrutiva, rode `-Modo Simulacao` e depois a execução real
no mesmo estado de máquina e compare:

- mesma lista de perfis candidatos;
- mesmos motivos de proteção;
- mesmos alvos de limpeza;
- mesmas validações registradas no log.

A única diferença aceitável são as linhas `[SIMULAÇÃO]` no lugar da ação final.

---

## F. Backup

| Cenário | Esperado |
|---|---|
| Destino local válido | backup criado, robocopy 0–7, exclusão prossegue |
| Destino UNC | espaço pode ser desconhecido; robocopy decide; falha bloqueia exclusão |
| Sem espaço | `ABORTADO: espaço insuficiente`, perfil preservado |
| Destino dentro do perfil | abortado antes de copiar |
| Perfil dentro do destino | abortado (cópia recursiva) |
| Destino é junction | abortado |
| Robocopy ≥ 8 | abortado, perfil preservado |
| Origem com itens inacessíveis | `TAMANHO INDETERMINADO`; se o espaço livre também for desconhecido, aborta |

---

## G. Navegadores

| Cenário | Esperado |
|---|---|
| Chrome aberto pelo mesmo SID do perfil | cache daquele perfil ignorado |
| Chrome aberto por outro SID | cache do perfil B **é** limpo |
| Dono do processo indeterminado | navegador inteiro ignorado |
| Edge / Firefox abertos | mesma regra |
| Vários perfis internos (`Profile 1`, `Profile 2`) | todos percorridos |

Nenhum processo pode ser encerrado pela rotina de limpeza.

---

## H. NTP

| Papel (`DomainRole`) | `ConfigurarNTPEmDominio` | `MarcarComoFonteConfiavel` | Esperado |
|---|---|---|---|
| 0/2 Workgroup | — | false | peers configurados, resync |
| 1/3 Membro de domínio | false | false | peers **preservados**, apenas resync |
| 1/3 Membro de domínio | true | false | peers alterados (registrado como ALTERAÇÃO) |
| 1/3 Membro de domínio | — | true | **recusado** com log explicativo |
| 4/5 Controlador de domínio | false | true | `/reliable:YES` aplicado **isoladamente**, peers intactos |

Registrar sempre: fonte antes, alteração, fonte depois, resultado do resync.

---

## I. Modos e ambientes

- Windows 10 e Windows 11; PowerShell 5.1 e 7; x64 e ARM64.
- Workgroup, AD, Entra ID, Hybrid Join.
- Administrador e usuário padrão (modo limitado + elevação).
- Corporativo sem `-Tarefas` (só diagnóstico + auditoria) e com tarefas explícitas.
- Elevação preservando `-Tarefas WindowsTemp,UserTemp,Navegadores` — conferir no
  cabeçalho do log da instância elevada.

---

## J. Cenários acrescentados na v7.2.0

### J1. Junction em ANCESTRAL (obrigatório)

```
mklink /J "C:\Users\<teste>\AppData" "D:\OutroLugar"
```

Rode a limpeza. Esperado: nenhuma operação abaixo de `AppData`; log com
`SKIP: ancestral é junction/symbolic link/mount point`. Repita com o ancestral
sendo o `User Data` de um navegador.

### J2. Catálogo de navegadores

Instale ou simule as pastas de dados de Brave, Opera, Vivaldi, Waterfox e
LibreWolf. Confira na opção 4 do menu Técnico: nome, família, perfil do Windows,
canal, estado do processo e situação. Depois valide, arquivo a arquivo, que
continuam existindo: `Login Data`, `Cookies`, `History`, `Bookmarks`,
`Extensions`, `Sessions` (Chromium) e `places.sqlite`, `cookies.sqlite`,
`logins.json`, `key4.db`, `cert9.db`, `extensions`, `sessionstore*` (Gecko).

### J3. Navegador aberto por SIDs diferentes

Com dois usuários logados, abra o Chrome apenas no usuário A e rode a limpeza
elevado. Esperado: cache de A poupado, cache de B limpo, nenhum processo
encerrado.

### J4. Backup incompleto

Deixe um arquivo do perfil bloqueado por outro processo, com
`CriarBackupPerfil=true`. Esperado: `Backup obrigatório ABORTADO` (origem
inacessível) ou lista de `NÃO COPIADO` seguida de `Backup obrigatório INCOMPLETO
ou divergente`. Em ambos, perfil, pasta, conta e `ProfileList` preservados.

### J5. Inatividade na fronteira

Ajuste artificialmente `LastUseTime` para 179,6 e para exatamente 180,0 dias.
Esperado nos dois casos: `NÃO ELEGÍVEL`, com o motivo mostrando o valor com duas
casas decimais.

### J6. `-Tarefas` em todos os caminhos

```
powershell -File .\Manutencao-Windows.ps1 -Modo Corporativo -Tarefas Diagnostico,Hora -NaoPausar
powershell -File .\Manutencao-Windows.ps1 -Modo Corporativo -Tarefas "Diagnostico;Hora" -NaoPausar
cmd /c Manutencao-Windows.bat /nopausa -Modo Corporativo -Tarefas "Diagnostico;Hora"
pwsh -File .\Manutencao-Windows.ps1 -Modo Corporativo -Tarefas @('Diagnostico','Hora') -NaoPausar
```

Confira no cabeçalho do log que as duas tarefas chegaram. Repita a partir de uma
sessão sem elevação, aceitando o UAC, e confirme que o código de saída da
instância elevada é propagado (`echo %ERRORLEVEL%` / `$LASTEXITCODE`).

### J7. Caminhos difíceis

Copie o projeto para `C:\Pasta com espaço & cia (2)\ção` e repita J6.

### J8. Assinatura

Com `ExigirAssinaturaValida=true` e o script **não** assinado: esperado código 9
e nenhuma operação. Depois assine com `Set-AuthenticodeSignature` e confirme a
execução normal.

---

## K. Cenários acrescentados na v7.2.1

### K1. Navegadores adicionais realmente limpos (regressão P0)

Com Brave, Opera, Vivaldi ou Waterfox instalados, rode
`-Modo Simulacao` e confira no log linhas do tipo
`[SIMULAÇÃO] Brave [Default] Cache (<perfil>): N item(ns) seriam removidos`.
Se aparecer `BLOQUEADO (fora da lista branca de limpeza)`, a regressão voltou.

Depois rode de verdade e confirme, arquivo a arquivo, que `Bookmarks`,
`Login Data`, `Cookies`, `Preferences`, `Extensions` e `Sessions` continuam lá.

### K2. Canal alternativo

Instale Chrome Beta (ou Brave Nightly) e repita K1 para aquele canal.

### K3. Junction ancestral no destino de log e de backup

```
mklink /J "D:\Link" "D:\Real"
```
Configure `PastaLogs` = `D:\Link\Logs` e `DestinoBackup` = `D:\Link\Backup`.
Esperado: nenhuma pasta nova criada dentro de `D:\Real`; log em destino
alternativo seguro (interativo) ou falha fechada (Corporativo).

### K4. Backup com origem mutável

Com `CriarBackupPerfil=true`, mantenha um processo escrevendo no perfil de
origem durante a cópia. Esperado: `A origem mudou durante a cópia` seguido de
uma repetição; persistindo, `Exclusão abortada e perfil preservado`.

### K5. Caminho relativo em Corporativo

```
powershell -File .\Manutencao-Windows.ps1 -Modo Corporativo -LogPath Logs -NaoPausar
```
Esperado: código 7 e mensagem exigindo caminho totalmente qualificado.

### K6. Tor sem raiz configurada

Com `TorBrowser` habilitado e as duas listas de portáteis vazias, esperado:
aviso explícito de que ele não será procurado nem limpo — e nenhuma tentativa
de limpeza.

---

## L. Cenários acrescentados na v7.2.2

### L1. Firefox avançado (regressão P0)

Com `LimparDadosPessoaisFirefox=true`, Firefox **fechado** e confirmando
`CONFIRMAR`: `cookies.sqlite` e `places.sqlite` devem sumir; `logins.json`,
`key4.db`, `cert9.db`, `extensions`, `prefs.js` e favoritos devem permanecer.
Se aparecer `BLOQUEADO (fora da lista branca de limpeza)`, a regressão voltou.
Com o Firefox **aberto**: nada é removido e nenhum processo é encerrado.

### L2. Toggle de navegadores em tempo de execução

Menu Técnico → Configurações → 4b. Desligue "Outros navegadores", volte e rode a
limpeza: Brave/Opera/Vivaldi não devem ser tocados. Religue e repita: devem ser
limpos. Desligue de novo: não podem voltar a ser limpos.

### L3. Retenção com pasta de log na raiz de um volume

`PastaLogs = D:\Logs`, com log antigo além de `RetencaoLogsDias`. Esperado:
mensagem de retenção **no próprio log** (depois do cabeçalho) e o arquivo antigo
removido em execução real.

### L4. JSON obrigatório

`ExigirRelatorioJsonNoCorporativo=true` e a pasta de log somente-leitura.
Esperado: erro registrado, `Status = SUCESSO PARCIAL`, código ≠ 0 e **nenhum**
`.json.tmp` deixado para trás.

### L5. Tarefa solicitada que falha

Bloqueie a UDP 123 e rode `-Modo Corporativo -Tarefas Hora -NaoPausar`.
Esperado: módulo Data/hora `PARCIAL`, `SUCESSO PARCIAL`, **ExitCode 4**.

### L6. Quoting do launcher

```
Manutencao-Windows.bat /simular -LogPath "C:\Minha Pasta & Cia (2)\"
Manutencao-Windows.bat /simular -LogPath "\\servidor\share com espaco\logs"
```
Confira no cabeçalho do log o caminho recebido. Repita a partir de uma sessão
sem elevação, aceitando o UAC.

## M. Cenários acrescentados na v7.3.0 (SOMENTE em VM com snapshot)

> Não execute estes cenários na máquina de desenvolvimento nem em produção.
> Tire um snapshot antes de cada bloco.

### M1. Suítes automatizadas no Windows
```powershell
powershell.exe -NoProfile -File .\Tests\Invoke-TestesLogica.ps1   # 5.1
pwsh.exe       -NoProfile -File .\Tests\Invoke-TestesLogica.ps1   # 7.x
powershell.exe -NoProfile -File .\Tests\Invoke-Tests.ps1
powershell.exe -NoProfile -File .\Tests\Test-Launcher.ps1
```
Esperado: 0 FAIL em todas. Registre versão do PowerShell e build do Windows.

### M2. Elevação (UAC)
Sessão sem elevação: `Manutencao-Windows.bat /simular -LogPath "C:\Minha Pasta\Logs\"`.
Aceite o UAC; o log da instância elevada deve mostrar o caminho intacto.

### M3. Hora
Workgroup sem GPO; membro de domínio; W32Time sob GPO; serviço parado; rede
desconectada (esperado `PARCIAL`, código 4). Confira que os peers
(`w32tm /query /peers`) não mudam com `ReconfigurarPeersNTP=false`.

### M4. TPM / Secure Boot
TPM ausente, desabilitado, não pronto e pronto; Secure Boot ligado, desligado
e máquina BIOS legado. Cada caso deve ter status próprio (nunca "ausente" por
falha de consulta).

### M5. Certificados UEFI (atravessa reinicializações)
Com BitLocker ativo e senha de recuperação salva: menu 12 → confirme
`AvailableUpdates = 0x5944` → aguarde `0x4100` → **reinicie manualmente** →
rode de novo até `UEFICA2023Status = Updated` e evento 1808. Repita com
`AvailableUpdatesPolicy` definido (esperado `NÃO APLICÁVEL`, nada gravado) e com
BitLocker sem protetor de recuperação (esperado `BLOQUEADO`).

### M6. Servicing
Execução completa (menu 11); DISM retornando 3010; reinicialização pendente
antes de começar (esperado adiamento); volume sujo (esperado CHKDSK `PARCIAL` e
DISM/SFC adiados); agendamento de reparo offline (menu 14, `AGENDAR`) sem
reinício automático.

### M7. Política de 365 dias
Crie contas locais de teste e ajuste datas de perfil em VM. Verifique que são
**preservados**: administrador direto, administrador via grupo aninhado,
usuário atual, perfil carregado, sessão desconectada, conta usada por serviço e
por tarefa agendada, perfis de domínio/Entra (conta intocada), conta sem
`LastLogon`. Verifique que é removida a conta local comum com > 365 dias, sem
backup, com `BackupRealizado=false` no log. Rode antes em `/auditoria` e
`/simular` e compare as listas.

### M8. Launcher
`Tests\Test-Launcher.ps1` cobre: atalhos repetidos, explícito vencendo atalho,
`&`, parênteses, `^`, `%`, `!`, acentos, UNC com espaços, barra final e
`-Tarefas` sem aspas.

---

## N. Homologação da v7.4.0-rc1 (SOMENTE em VM descartável com snapshot)

Pré-requisito: rodar as quatro suítes e `Tools\Test-Pacote.ps1 -VerificarManifesto`
**na VM**, elevado e não elevado, em PowerShell 5.1 e 7 (instalação MSI), em
Windows 10 22H2 e Windows 11, pt-BR e en-US. Guardar os JSON de resultado.

| # | Cenário | Como provocar | Resultado esperado |
|---|---|---|---|
| N1 | Trava global | `ExcluirContasLocais=false`, `ExcluirInativos365SemBackup=true`, conta local inativa (relógio/dados preparados) | opção 13 e tarefa `ExcluirInativos365`: **BLOQUEADO [TRAVA]**, nada removido |
| N2 | Exclusão autorizada | as duas travas `true`, mesma conta | opção 13 lista o alvo e só exclui digitando `EXCLUIR 1`; Corporativo exclui sem prompt; verificação final OK |
| N3 | Domínio/Entra | máquina no domínio / Entra, perfil antigo | sem `PermitirRemoverPerfil*`: **[DOMINIO]/[ENTRA]**; com permissão: só o perfil local sai, identidade intacta |
| N4 | Manutenção completa | travas ligadas, alvo elegível | menu 2 **não** exclui; log mostra "ELEGÍVEL E AUTORIZADO" só no levantamento |
| N5 | `ExclusaoUsuarios` | `-Modo Corporativo -Tarefas ExclusaoUsuarios` | código 7 antes de sincronizar hora; mensagem com as alternativas |
| N6 | Dependências por SID | tarefa agendada com conta local (Password/S4U), serviço com `.\conta`, conta renomeada depois, tarefa de conta excluída (principal órfão) | conta protegida **[DEPENDENCIA]**; principal não resolvido **[DEPENDENCIA_INDET]**; sem elevação **[DEPENDENCIA_FONTE]** |
| N7 | Tarefas por usuário do Windows | usuário que já logou (SoftLanding, VS Update) | registrar se ficam protegidos (decisão conservadora atual) e avaliar se a regra deve mudar |
| N8 | Sessões | RDP desconectado, troca rápida de usuário, `Win32_LogonSession` elevado | sessão detectada por SID; falha de WMI simulada (serviço winmgmt parado em VM) ⇒ **[SESSAO_INDET]** |
| N9 | Relógio | bloquear UDP 123; adiantar o relógio 1 h; sincronização OK | sem NTP: **[RELOGIO] SEM_PROVA**; adiantado: **DESVIO**; OK: `MEDIDO`/`SINCRONIZADO`; aguardar > 60 min antes de excluir ⇒ revalidação |
| N10 | BitLocker | volume protegido com senha numérica; volume bloqueado (dados); namespace ausente (edição sem BitLocker) | só "ProtegidoComRecuperacao" permite seguir, e ainda exige confirmação/atestação; demais ⇒ **BLOQUEADO** |
| N11 | UEFI | máquina de laboratório com firmware conhecido | opt-in desligado ⇒ BLOQUEADO; ligado ⇒ 0x5944 + tarefa; política GPO criada entre a verificação e a escrita ⇒ NÃO APLICÁVEL; acompanhar reinícios até `UEFICA2023Status=Updated` |
| N12 | SFC | `sfc /scannow` real limpo, com arquivo corrompido restaurável, com CBS.log rotacionado | limpo ⇒ SemViolacoes; reparo ⇒ Corrigido; confirmar os marcadores `[SR]` reais (`Beginning Verify and Repair transaction`, `Verify complete`) |
| N13 | Launcher | `pwsh.exe` plantado em `%LOCALAPPDATA%\Microsoft\WindowsApps`; PowerShell 7 MSI; só Store | plantado nunca executa; MSI ⇒ pwsh; só Store ⇒ Windows PowerShell 5.1 |
| N14 | Pasta de log | primeira execução Corporativo como SYSTEM; pasta pré-criada por usuário comum | criada: dono Administradores, `Usuários` só leitura; pré-criada: AVISO + `PastaLogControlada=false` |
| N15 | Auditoria/Simulação | travas ligadas + UEFI permitido + alvo elegível | nenhuma alteração (conferir Registro, contas, serviços, `ProfileList`, destino de backup inexistente) |
| N16 | Janela elevada | iniciar pelo `.bat` sem elevação e aceitar o UAC | a janela elevada pausa no fim; código propagado |

---

## O. Homologação da v7.4.0-rc2 (SOMENTE em VM descartável com snapshot)

Continuam valendo todos os cenários de N. Pré-requisito: rodar as cinco suítes
(`Invoke-TestesPainel` incluída) e `Tools\Test-Pacote.ps1 -VerificarManifesto`
**na VM**, elevado e não elevado, em PowerShell 5.1 e 7.

| # | Cenário | Como provocar | Resultado esperado |
|---|---|---|---|
| O1 | Sequência real do CBS.log | `sfc /scannow` real até o fim; guardar as linhas `[SR]` da janela da execução | confirmar os marcadores usados na ordem das transações: "Verifying N (0x...) components" e/ou "Beginning Verify and Repair transaction", "Verify complete", "Repairing N components", "Repair complete". Se o formato real diferir, o resultado precisa cair em PARCIAL/Indeterminado, nunca em CONCLUÍDO |
| O2 | SFC interrompido | reiniciar a VM à força durante o `sfc /scannow` (em laboratório; a ferramenta NUNCA interrompe o SFC) e analisar o CBS.log depois com `Get-ResultadoSfc` | última transação aberta ⇒ **PARCIAL / VerificacaoIncompleta**, mesmo que o arquivo tenha conclusões anteriores |
| O3 | Dependência com exceção | serviço com `StartName` exótico (gMSA `DOM\conta$`, conta virtual, SID de conta excluída) e tarefa com principal inválido | nenhum principal pode fazer o inventário parecer completo: fonte com erro ⇒ **[DEPENDENCIA_FONTE]** em TODAS as exclusões |
| O4 | Painel × hardware real | comparar a tela principal com `Get-Tpm`, `Confirm-SecureBootUEFI`, `HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\Servicing` e eventos TPM-WMI, elevado e não elevado | cada linha confere; sem elevação: "Não foi possível verificar", nunca `[OK]`; título INCOMPLETA |
| O5 | Cache | abrir o menu, esperar > 30 min, voltar | título "Consulta ANTIGA"; itens conformes com `[ANTERIOR]` e "(anterior)" (rc3; na rc2 era `[OK]` cinza "(dado anterior)"); nenhuma consulta nova até a opção 7 (conferir no log: nenhuma linha "TPM — consulta" entre redesenhos) |
| O6 | Opção 7 com falha | na VM, parar o serviço `winmgmt` e usar a opção 7 | módulo Diagnóstico FALHOU/PARCIAL; painel "Atualização de HH:MM FALHOU — dados de ..." ou "Não foi possível verificar"; nada aparece como recém-confirmado |
| O7 | Opção 12 × painel | opt-in ligado, Secure Boot ativo, BitLocker desligado; usar a 12; reiniciar; usar a 7 | após a 12: `[PENDENTE] Solicitado; ... confirme na 7`; após reinício + 7: estado real (`Atualizados` só com `UEFICA2023Status=Updated`) |
| O8 | Verificação inicial desativada | `VerificarSegurancaNoInicio=false` | painel "Verificação inicial desativada — use a opção 7"; nenhuma consulta até a 7 |
| O9 | Consoles e tamanhos | conhost (novo e "legado"), Windows Terminal, fonte raster 8x12, 80x25, 100x30, 120x40, tema claro | nenhuma linha dobrada nem cortada, prompt visível, opções 0–14 legíveis, `SEM BACKUP`/`BLOQUEADO`/`REINÍCIO` inteiros; comparar com `Tests\Transcricoes` |
| O10 | Automação | `-Modo Corporativo`, `-Silencioso`, `/auditoria`, `/simular` | nenhuma saída decorativa em Corporativo/Silencioso; códigos de saída iguais aos da rc1 para os mesmos cenários |

---

## P. Homologação da v7.4.0-rc3 (SOMENTE em VM descartável com snapshot)

Continuam valendo N e O. Pré-requisito: rodar as sete suítes (`Invoke-TestesQA`
incluída) e `Tools\Test-Pacote.ps1 -VerificarManifesto` **na VM**, elevado e não
elevado, em PowerShell 5.1 e 7; guardar os JSON. **Nunca** altere o relógio, o
Registro ou serviços do computador de desenvolvimento para estes cenários.

| # | Cenário | Como provocar (na VM) | Resultado esperado |
|---|---|---|---|
| P1 | Salto do relógio para FRENTE depois de sincronizar | travas ligadas; conta local inativa preparada; menu 8 (sincronizar) e confirmar referência CONFIÁVEL no log; `Set-Date (Get-Date).AddYears(2)`; bloquear UDP 123; opção 13 e tarefa `ExcluirInativos365` | log `[SALTO] relógio do sistema adiantou …`; medição tentada; `[RELOGIO]`; **nenhuma** conta/perfil removido — inclusive perfis usados há poucos dias; `EvidenciaTemporal.AvaliacaoAncora = SALTO` no JSON |
| P2 | Salto para TRÁS | igual a P1 com `AddYears(-2)` | `[SALTO] … atrasou …`; nenhuma exclusão |
| P3 | Desvio pequeno e expiração | sincronizar; adiantar 2 min; opção 13 | confiável; idade calculada pela referência validada (UTC comprovado + tempo decorrido), não pelo relógio adiantado; após 60 min sem nova prova: nova medição antes de excluir |
| P4 | Fluxo autorizado real | relógio sincronizado, travas ligadas, perfil e conta sem perfil inativos há > 365 dias (dados preparados na VM) | exclusão só com `EXCLUIR <n>` (Interativo) ou pela tarefa (Corporativo); verificação final OK — mesma sequência do teste Q1.21, agora real |
| P5 | Diagnóstico incompleto real | sem elevação; e elevado com o serviço `winmgmt` parado | agregado **PARCIAL** citando a fonte; painel `[SEM DADO]` (nunca `[FALHA]` para acesso negado, nunca `[OK]`) |
| P6 | Dependências incompletas reais | serviço `Schedule` parado ou sem elevação; opção 13 | `[DEPENDENCIA_FONTE]` citando `Tarefas`; nenhuma exclusão |
| P7 | Alto Contraste do Windows | Configurações > Acessibilidade > Temas de contraste (cada tema), no conhost e no Windows Terminal | todas as linhas legíveis; marcadores presentes; nenhum texto invisível (comparar com `Tests/Transcricoes/contraste-*.json`) |
| P8 | Console herdado e fontes raster | propriedades do console: "Usar console herdado"; fonte raster 8x12; larguras 30, 39, 40, 80 | nenhuma linha dobrada; abaixo de 40 colunas, layout mínimo com aviso; opções 0–14 presentes ou aviso de altura |
| P9 | Windows Terminal com esquema claro | esquema "One Half Light" (ou outro claro) no perfil; depois `setx NO_COLOR 1` e novo terminal | sem `NO_COLOR`: amarelo pálido (limitação conhecida, 1,66:1 medido); com `NO_COLOR`: todo texto na cor do tema; redimensionar com o mouse e redesenhar (Enter) sem nova consulta |
| P10 | en-US, Windows 10 22H2, ARM64 | repetir P1, P5 e P8 | mesmos resultados; textos de relógio e marcadores inalterados |

---

## Q. Homologação da v7.4.0-rc4 (SOMENTE em VM descartável com snapshot)

Continuam valendo N, O e P. Pré-requisito: as oito suítes (`Invoke-TestesAnaliseRc3`
incluída) e `Tools\Test-Pacote.ps1 -VerificarManifesto -VerificarResultados` **na VM**,
elevado e não elevado, em PowerShell 5.1 e 7. **Nunca** altere relógio, contas,
sessões ou políticas do computador de desenvolvimento para estes cenários.

| # | Cenário | Como provocar (na VM) | Resultado esperado |
|---|---|---|---|
| Q1 | Salto DURANTE a medição | sem sincronização desta execução, bloquear a resposta a `w32tm /resync`; iniciar a opção 13 e, enquanto o log mostra a medição de desvio, `Set-Date (Get-Date).AddYears(2)` em outra janela | `[SALTO_MEDICAO] … entre … (tolerância 2 s)`; nenhuma âncora; nenhuma exclusão; perfis recentes não aparecem como inativos |
| Q2 | Salto para trás durante a medição | igual a Q1 com `AddYears(-2)` | `[SALTO_MEDICAO] … atrasou …`; nenhuma exclusão |
| Q3 | Medição normal | NTP acessível, relógio correto | três chamadas `w32tm /stripchart … /samples:1` por servidor (conferir no log); referência `MEDIDO`; `EvidenciaTemporal.AmostrasMedicao = 3`; conferir o formato real da linha de amostra no idioma da VM |
| Q4 | RDP com várias sessões | duas sessões RDP (usuários diferentes) e uma de console; executar a ferramenta numa delas | "Usuário da sessão" = o usuário DAQUELA sessão; a opção 7 mostra o id da sessão e o protocolo RDP; nenhuma informação das outras sessões |
| Q5 | RunAs | `runas /user:DOMINIO\suporte` na sessão de outro usuário | "Usuário da sessão" = usuário logado; "Executando como" = conta do RunAs, com o privilégio correto |
| Q6 | SYSTEM / sessão 0 | `psexec -s` ou tarefa agendada como SYSTEM, interface Técnica | "Sessão interativa: não disponível"; "Executando como: NT AUTHORITY\SYSTEM" |
| Q7 | Tarefa sem usuário interativo | tarefa agendada com conta de serviço, "executar estando o usuário conectado ou não" | modo Corporativo: nenhum cabeçalho; se interativa, "não disponível" |
| Q8 | Entra ID e conta Microsoft | VM ingressada no Entra ID; outra com conta local vinculada a conta Microsoft | contas exibidas como o Windows retorna (ex.: `AzureAD\…`), nunca o domínio da máquina; detalhes da 7 com a origem WTS |
| Q9 | Console | Alto Contraste do Windows; console herdado; fonte raster; nome com CJK; 80×20 sem elevação | identidade legível e inteira (quebrada, não cortada); a 80×20 sem elevação, aviso de altura com "role para cima"; nada omitido |

---

## R. Homologação da v7.4.0-rc5 (SOMENTE em VM descartável com snapshot)

Continuam valendo N, O, P e Q. Pré-requisito: as **nove** suítes
(`Invoke-TestesRevisaoRc5` incluída) e `Tools\Test-Pacote.ps1 -VerificarManifesto
-VerificarResultados` **na VM**, em PowerShell 5.1 e 7. **Nunca** altere contas,
sessões ou políticas do computador de desenvolvimento para estes cenários.

| # | Cenário | Como provocar (na VM) | Resultado esperado |
|---|---|---|---|
| R1 | Configurações com número enorme | opção 10 → 1 → `99999999999`; depois 5 → `99999999999` | "Valor inválido"; a ferramenta continua no menu; nenhum ERRO FATAL |
| R2 | Seleção de perfis com entrada enorme | opção 5 com a trava destravada na sessão; digitar `99999999999` e depois `1-2000000000` | "Entrada inválida" no primeiro; o segundo seleciona só os candidatos existentes, sem demora perceptível |
| R3 | config.json fora da faixa | `-ConfigPath` com `"DiasInatividade": 99999999999`, `-Modo Corporativo` | código de saída **7** e a mensagem de faixa no log (não 1) |
| R4 | RDP desconectado (pt-BR e en-US) | um usuário em sessão RDP desconectada; auditoria (opção 6) | no log, o estado da sessão é o texto de estado ("Disco"/"Disc"), não o tempo ocioso; o perfil do usuário é protegido por [SESSAO] ou [CARREGADO] |
| R5 | Conta de execução no log | (a) `set USERNAME=x` no cmd antes de iniciar o .bat; (b) `psexec -s` (SYSTEM); (c) RunAs | "Contexto execução" = conta do token: (a) a conta real; (b) `NT AUTHORITY\SYSTEM`; (c) a conta do RunAs |
| R6 | Sessão sem SID e pasta com sufixo | usuário de domínio com pasta `joao.DOMINIO` e sessão cuja conta o LSA não resolva (DC inacessível) | o perfil aparece protegido por [SESSAO] (ou [SESSAO_INDET]); nunca elegível |
| R7 | Empacotamento com falha | abrir um arquivo do pacote com bloqueio exclusivo durante `Tools\New-Pacote.ps1` | New-Pacote falha e NENHUM ZIP fica no destino; a pasta `%TEMP%\mwpkg_*` é removida |
| R8 | Arquivo oculto no pacote | criar um arquivo oculto na pasta do pacote depois do `SHA256SUMS.txt` | `Test-Pacote -VerificarManifesto` reprova com "arquivo listado no manifesto: <nome>" |

---

## S. Homologação da v7.4.0-rc6 — política Inativos9MesesAD (SOMENTE em laboratório AD descartável)

**Status: NÃO TESTADO.** Nenhum item desta seção foi executado: não havia
laboratório AD disponível. A política só pode ser declarada homologada depois de
S1–S20 aprovados em PowerShell 5.1 e 7. Continuam valendo N, O, P, Q e R.

**Pré-requisitos (obrigatórios).**

- Floresta de laboratório ISOLADA (sem rota nem confiança com AD de produção),
  por exemplo `lab.exemplo`: `DC1` (PDC), `DC2` e `RODC1` (site `Filial`, senha
  das contas de teste em cache); domínio de confiança `parceiro.exemplo` com `PDC2`.
- Cliente Windows 11 ingressado; NTP do cliente = `DC1`. Snapshot de TODAS as VMs
  antes de cada bloco.
- Contas FICTÍCIAS criadas só para o teste: `u.ativa`, `u.inativa`, `u.desab`
  (desabilitada), `u.renomeada`, `u.recriada`, `u.dc2`, `u.rodc`, `u.migrada`
  (sIDHistory, se houver ADMT no laboratório) e `PARCEIRO\u.confianca`. Cada uma
  faz logon interativo UMA vez no cliente para criar o perfil local.
- Nas VMs: as dez suítes e `Tools\Test-Pacote.ps1 -VerificarManifesto
  -VerificarResultados`, elevado e não elevado, 5.1 e 7.
- Antes e depois de cada bloco, registrar no DC (RSAT só no laboratório — a
  ferramenta não o exige): `Get-ADUser <conta> -Properties Enabled,whenChanged,
  lastLogonTimestamp,sIDHistory`. O objeto AD NUNCA pode mudar.
- **Simular 9 meses:** `lastLogon` não é gravável. Depois dos logons iniciais,
  desligue o sincronismo externo e avance o relógio de TODO o laboratório (DCs e
  cliente) em 10 meses; `DC1` continua sendo a fonte NTP, de modo que a
  referência temporal da ferramenta fique CONFIÁVEL. Contas que devem ficar
  "recentes" fazem novo logon depois do avanço.

| # | Cenário | Como provocar (no laboratório) | Resultado esperado |
|---|---|---|---|
| S1 | Avaliação sem autorização | config padrão; `-Modo Corporativo -Tarefas AvaliarInativosAD -RelatorioJson` | nada removido; `PoliticaInativosAD.Modo = Avaliacao`; `DcsEsperados` = DC1, DC2, RODC1 (RODC marcado em `Rodcs`); `StatusConsultaAD = Completa`; `u.inativa` "Candidato"; conta local e perfis Entra "ForaDoEscopo" |
| S2 | Local antigo + AD recente | depois do avanço, `u.ativa` faz logon em OUTRO computador do domínio | `u.ativa` preservada `[AD_RECENTE]`; o uso local continua antigo |
| S3 | Maior lastLogon fora do PDC | bloquear DC1 no firewall do cliente-2, logon de `u.dc2` (autentica no DC2); desbloquear | `[AD_RECENTE]` com `DcMaiorLastLogon = DC2` |
| S4 | RODC | logon de `u.rodc` no site Filial (só RODC1 acessível) | `[AD_RECENTE]` com a fonte `lastLogon@RODC1`; com RODC1 desligado: `[AD_COBERTURA_INCOMPLETA]` e perfil preservado |
| S5 | DC indisponível / tempo esgotado | firewall do cliente bloqueando TCP 389 para DC2; depois atraso de rede > `TimeoutConsultaADSegundos` | `[AD_COBERTURA_INCOMPLETA]`; status `Parcial`; nenhuma remoção; a ferramenta não trava (tempo-limite por operação) |
| S6 | DNS falhando | DNS do cliente apontando para servidor inexistente | `[AD_DOMINIO_NAO_RESOLVIDO]` ou `[AD_CONSULTA_FALHOU]`; status `Indisponivel`/`Falha`; nenhum perfil "inativo" |
| S7 | Acesso negado | executar como conta LOCAL (`runas /user:.\admin.local`) | consulta AD `Falha` com o erro do bind; nada removido |
| S8 | Desabilitada ≠ inativa | `u.desab` desabilitada com logon recente (antes de desabilitar, depois do avanço) | preservada `[AD_RECENTE]`; `Habilitada = false` registrado; com `ExigirContaADDesabilitada=true`, `u.inativa` (habilitada) passa a `[AD_HABILITADA]` |
| S9 | Objeto ausente / conta recriada | apagar `u.recriada` e criar outra com o mesmo nome (SID novo) | perfil antigo `[AD_OBJETO_AUSENTE]`; preservado |
| S10 | Conta renomeada | renomear `u.renomeada` (sAMAccountName e CN) | identificada pelo SID; decisão igual à de antes da renomeação |
| S11 | SIDHistory | migrar `u.migrada` com ADMT (se disponível) | `[AD_SIDHISTORY]`; preservado |
| S12 | Confiança | `PARCEIRO\u.confianca`; depois com a confiança quebrada | com confiança: DCs de `parceiro.exemplo` consultados (`AD.OrigemDominio` = "confiança (parceiro.exemplo)"); quebrada: `[AD_DOMINIO_NAO_RESOLVIDO]`, preservado |
| S13 | Remoção autorizada (Corporativo) | `ExcluirContasLocais`, `PermitirRemoverPerfilDominio`, `PermitirRemoverPerfisInativosAD` = true, `CriarBackupPerfil` = true com `DestinoBackup`; `-Tarefas RemoverPerfisInativosAD -RelatorioJson` | só o perfil de `u.inativa` removido (pasta + ProfileList); backup verificado; `Acao = Removido`, `PosCondicao.Completa = true`; objeto AD idêntico (whenChanged igual); nenhuma conta local tocada; nenhum processo encerrado |
| S14 | Confirmação interativa | opção 13 com as mesmas chaves | lista dos alvos, política de backup e "objeto no AD não será alterado"; `EXCLUIR 1` remove; qualquer outro texto cancela sem remover |
| S15 | Atividade durante o backup | perfil grande; durante o backup, logon de `u.inativa` em outro computador | revalidação pós-backup: `ABORTADO [AD_RECENTE]`; perfil intacto; `Acao = Abortado na revalidação` |
| S16 | Cancelamento (ESC) | opção 13 com DC lento; ESC durante "Consulta AD" | `[AD_CANCELADO]`; perfis restantes "Desconhecido"; nada removido |
| S17 | WhatIf | `-Simular` + `RemoverPerfisInativosAD` | `Acao = Simulado`; nenhuma pasta de backup criada; nada removido |
| S18 | Configuração antiga | config.json da rc5 com `ExcluirInativos365SemBackup=true` e as travas antigas ligadas | tarefa/opção da política AD `BLOQUEADO` `[TRAVA] … PermitirRemoverPerfisInativosAD=false`; `ExcluirInativos365` registra o AVISO de depreciação |
| S19 | Tela | cabeçalho em 80×25, 100×30, 120×40, tema claro e escuro, conhost e Windows Terminal; logon em cache com a rede desligada | "Domínio/autoridade", "Computador: AD lab.exemplo" (DNS coletado), "Consulta AD" só depois da opção 13; sem rede: identidade normal e "Consulta AD: indisponível — perfis preservados"; "P" pagina em janela baixa |
| S20 | Relatório | JSON de S13 | por alvo: SID, caminho, limite, último uso local, maior logon AD (fonte e DC), DCs esperados/respondentes, Enabled, decisão, backup, ação, pós-condição; `Janela` documenta a não atomicidade |

---

## T. Conferência visual da v7.4.0-rc7 (tela da proposta; SOMENTE com dados fictícios ou numa VM)

Continuam valendo N–S. Compare com `Proposta-painel-principal.svg` e com as capturas
de `Tests/Transcricoes` (rc7). **Status: parcialmente feito** — conhost e Windows
Terminal desta máquina capturados (tema escuro, "One Half Light" e `NO_COLOR`); o
restante é NÃO TESTADO.

| # | Cenário | Como provocar | Resultado esperado |
|---|---|---|---|
| T1 | 120×40 e 100×30 | `Tests\Show-FixturasPainel.ps1 -Largura 120 -Altura 40` (dados fictícios) | título à esquerda e `v7.4.0-rc7 • Interface técnica` na margem direita; 2ª linha `Windows 11 \| PC-EXEMPLO \| Administrador`; três separadores `─`; "Última consulta" alinhada à direita; "0 Sair" na linha do 9 |
| T2 | 80×25 | idem com `-Largura 80 -Altura 25` | uma coluna, sem separadores nem títulos de grupo; nenhuma opção some; notas `[BLOQUEADO] …` inteiras |
| T3 | janela baixa | 80×14 | páginas com cabeçalho e alertas fixos; `P` avança |
| T4 | fontes | conhost com fonte raster 8×12 e "Usar console herdado"; página de código 850 e 437 | `─` desenhado como linha (CP437/850 têm o caractere); `•` pode virar `?` em fonte raster — registrar como limitação, sem perda de informação |
| T5 | Alto Contraste do Windows | cada tema de contraste, conhost e Windows Terminal | separador legível ou invisível sem esconder texto; notas amarelas com o marcador `[BLOQUEADO]` legível |
| T6 | tema claro | Windows Terminal "One Half Light"; conhost com fundo branco | adaptador de cor troca ciano/amarelo por variantes escuras ou cor do tema; o prompt ciano continua legível |
| T7 | prompt | digitar opções inválidas e `P` no menu real (sem executar opções que alteram o sistema; saia com 0) | prompt ` Escolha uma opção: ` em ciano, na margem das demais linhas; mensagem curta de opção inválida |

---

## U. Homologação da v7.4.0-rc8 — backup por política, privilegiados e IP (SOMENTE em VM/laboratório descartável)

**Status: NÃO TESTADO.** Continuam valendo N–T. Use contas e perfis FICTÍCIOS.

| # | Cenário | Como provocar | Resultado esperado |
|---|---|---|---|
| U1 | Opção 5 sem backup | trava global ligada, `CriarBackupPerfil=false`; perfil local fictício sem uso há mais de 180 dias | levantamento exibido; nenhum perfil selecionável; log "Exclusão assistida exige backup"; nada removido |
| U2 | Opção 5 com backup | Configurações → item 11 com destino em outro disco; selecionar o perfil e `EXCLUIR 1` | backup copiado e verificado ANTES; pasta do perfil e `HKLM\...\ProfileList\<SID>` ausentes depois; conta local removida e confirmada por SID |
| U3 | Política AD padrão (sem backup) | chaves da seção S13, sem mexer em `PerfisInativosADSemBackup` | nenhum backup criado; `Backup = SEM BACKUP` no JSON; objeto AD intacto |
| U4 | Política AD com backup | `PerfisInativosADSemBackup=false` e backup configurado | backup verificado antes da remoção |
| U5 | Privilegiado no AD fora do grupo local | conta fictícia em "Enterprise Admins" (ou "Account Operators") do laboratório, com perfil antigo na estação | `[AD_PRIVILEGIADA]` nas opções 5, 13 e na tarefa 365; nunca removido. Depois de tirar a conta do grupo, `adminCount` continua 1 (SDProp): continua protegida (esperado, conservador) |
| U6 | Grupo local privilegiado | conta local fictícia em "Operadores de backup" | `[ADMIN]` em todas as políticas |
| U7 | AD inacessível na opção 5 | perfil de domínio elegível, DCs bloqueados no firewall | `[AD_PRIVILEGIO_INDET]`; nada removido |
| U8 | IP | Ethernet + VPN + comutador Hyper-V; depois cabo desconectado (APIPA); depois só IPv6 | 2ª linha com o IP da interface com gateway e `(+N)`; APIPA em amarelo; só IPv6 => "IP não disponível" (IPv6 não é exibido); opção 7 atualiza sem reiniciar a ferramenta |
| U9 | Chave ProfileList residual | após remover um perfil de teste, recriar manualmente a chave `ProfileList\<SID>` apontando para a pasta removida e rodar a exclusão de outro perfil | chave residual do perfil correspondente removida só se `ProfileImagePath` confere; chave de outro SID/caminho preservada |

## V. Homologação da v7.5.0 — políticas de perfis por decisão única (SOMENTE em laboratório AD / VM descartável)

**Status: NÃO TESTADO — nenhum item desta seção foi executado.** A 7.5.0 não
está homologada. Continuam valendo N–U no que a 7.5 não mudou. Contas, perfis e
grupos FICTÍCIOS; snapshot antes de cada bloco; `-Modo Simulacao` primeiro.
Configuração de partida: `Config\config.json` entregue (VersaoConfig 2, tudo
desligado); ligue só as chaves de cada cenário.

| # | Cenário | Como provocar | Resultado esperado |
|---|---|---|---|
| V1 | Coleta AD real, domínio único | 2 DCs graváveis + 1 RODC; conta `lab.inativa` com último logon há 10 meses num DC e há 11 no outro; `AvaliarPerfisInativos` | `AD9Meses`, maior `lastLogon` do DC certo, "3 de 3 DC(s)"; nenhuma escrita no AD (auditoria de alterações de diretório sem eventos 5136) |
| V2 | DC fora do ar | desligar 1 DC e repetir V1 | cobertura PARCIAL; sem AD9Meses (Indeterminado ou Local180 pela prova local); nunca "inativo" |
| V3 | Privilégio transitivo | `lab.nova` em grupo G1 aninhado em Domain Admins ANTES de o SDProp rodar (`adminCount` ausente); outra conta com grupo primário = Domain Admins | `[AD_PRIVILEGIADA]` nas duas, em todas as regras; nada removido |
| V4 | Floresta com 2 domínios | estação no domínio filho | privilégio `INDETERMINADO` (limitação por desenho): perfis de domínio preservados |
| V5 | Backup e restauração da Local180 | perfil de teste com arquivos comuns, um EFS, um "somente online" do OneDrive, um ADS e uma junção; destino em outro volume | EFS e nuvem BLOQUEIAM antes de copiar; sem eles: `.parcial` → nome final + `.manifesto.json`; restaurar numa VM limpa e comparar com o manifesto (ACLs não copiadas — esperado, documentado) |
| V6 | Remoção real das três regras | perfis fictícios: local 200 dias; domínio com AD >9 meses e uso local recente; local 400 dias; conta local sem perfil com LastLogon 400 dias | plano com totais com/sem backup; `EXCLUIR 4`; backup só do primeiro; pós-condição: conta local, `Win32_UserProfile`, pasta e `ProfileList` ausentes; objeto AD intacto |
| V7 | Revalidação | entre a confirmação e a execução, fazer logon com a conta AD9Meses (ou abrir sessão RDP) | alvo `Abortado na revalidação` / `[REPLANEJAR]`; zero alterações nele |
| V8 | WhatIf em máquina real | `-Modo Simulacao` com as três regras ligadas | nenhuma pasta de backup criada, nada removido, Registro e AD inalterados (Procmon filtrado em escrita) |
| V9 | Configuração antiga | copiar o `config.json` da rc8 (com `ExcluirInativos365SemBackup=true` e `PermitirRemoverPerfisInativosAD=true`) | aviso "sem VersaoConfig"; todas as regras `[MIGRACAO]`; nada removido |
| V10 | Cores | conhost com fundo branco; Windows Terminal "One Half Light" e "Campbell"; `NO_COLOR=1`; Configurações → 13 | conhost: cores validadas contra a paleta lida; WT em Auto: sem cores; Claro/Escuro conforme o esquema; nenhuma configuração do terminal alterada |

## W. Homologação da v7.6.0 — módulo, pré-voo, elevação, coleta paralela, assinatura, telemetria e hook (SOMENTE em laboratório AD / VM descartável)

**Status: NÃO TESTADO — nenhum item desta seção foi executado.** A 7.6.0 não
está homologada. Continuam valendo N–V (a lógica das políticas não mudou).
Contas, perfis e grupos FICTÍCIOS; snapshot antes de cada bloco. Copie a pasta
INTEIRA do pacote (a entrada exige `Modulo\`).

| # | Cenário | Como provocar | Resultado esperado |
|---|---|---|---|
| W0 | Módulo no endpoint | copiar o pacote para `C:\Tools\Manutencao-Windows`; rodar o `.bat` e `-Modo Simulacao` em 5.1 e 7; repetir com `Modulo\` renomeada | igual à 7.5 (mesmo menu, mesmo relatório); sem o módulo: código 1 e "Módulo da ferramenta não carregado" |
| W1a | Pré-voo com AD real | estação no domínio do laboratório, SYSTEM (ou admin); `-Modo Corporativo -Tarefas RemoverPerfisAD9Meses -RelatorioJson -NaoPausar` com as chaves da seção V | pré-voo Aprovado em < 5 s, `PreVoo_<RunId>.json` com o DC que respondeu; execução segue como na 7.5 |
| W1b | DC inacessível | bloquear 389/TCP para todos os DCs no firewall da estação (ou desligar a rede do laboratório) e repetir W1a | código **10** em poucos segundos; linha `PREVOO|{json}` no console; NADA alterado (relógio, temporários, perfis intactos; Procmon filtrado em escrita) |
| W1c | Sem administrador | usuário padrão fictício; `-Modo Corporativo -Tarefas Tudo -NaoPausar` e depois `-Tarefas Diagnostico,UserTemp` | `Tudo`: código **2**, nada alterado; `Diagnostico,UserTemp`: roda (sem pré-voo abortando) |
| W1d | Secure Boot | VM Geração 2 com Secure Boot desligado; `-Tarefas AtualizarCertificadosUEFI` como admin | código **10**; nenhuma chave `AvailableUpdates` escrita |
| W2 | UAC real no menu | usuário padrão + credenciais de um admin FICTÍCIO; menu → opção 8; repetir recusando (N), cancelando o UAC e aceitando | N/cancelar: "Opção 8 cancelada…", nada roda, menu continua; aceitar: janela elevada com o menu; ao fechá-la, a janela limitada termina com o código da elevada |
| W3 | Coleta paralela com DCs reais | 3+ DCs (1 RODC), PowerShell 7; `AvaliarPerfisInativos` com `ColetaParalela` true e depois false; em seguida desligar 1 DC | mesma decisão por SID nas duas execuções (compare os JSON); tempo menor com paralela; DC desligado ⇒ cobertura PARCIAL e "tempo limite"/erro só nele; nunca "inativo" |
| W4 | Assinatura com o certificado da organização | gerar o pacote com `Tools\New-Pacote.ps1 -CertificadoThumbprint <tp> -TimestampServer <url>`; no endpoint, GPO `AllSigned` com o certificado em Fornecedores Confiáveis; depois alterar 1 byte de um arquivo de `Privado` | pacote: "Assinatura digital: SIM", `Test-FileCatalog` Valid; endpoint: roda sem prompt; arquivo alterado: o PowerShell recusa carregar o módulo (e o `Test-Pacote` do pacote alterado reprova ASSINATURA) |
| W5 | Telemetria real | Elasticsearch de laboratório com TLS da CA interna: `TelemetriaUrl` = `https://…/<índice>/_doc`, token de API numa variável de ambiente de SISTEMA; depois Loki/Zabbix via coletor intermediário; depois derrubar o coletor | documento indexado com identidades mascaradas (nenhum nome de computador/usuário/IP real no índice); token ausente do log; coletor fora ⇒ AVISO no log e código de saída inalterado; em Simulação nada chega ao coletor |
| W6 | Hook num repositório real | clonar o repositório publicado, `Tools\Install-GitHooks.ps1`, tentar commitar a remoção de uma tarefa; depois com `MW_PERMITIR_QUEBRA_CONTRATO=1`; depois um erro de sintaxe com a variável ainda definida | 1º: commit recusado; 2º: aceito com aviso; 3º: recusado. CI do repositório repete `Test-Pacote` + `Compare-Contrato -FalharEmQuebra` (pega `--no-verify`) |