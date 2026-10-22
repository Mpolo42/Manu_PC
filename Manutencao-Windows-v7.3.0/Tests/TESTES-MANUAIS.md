# Testes manuais — Manutenção Windows Unificada (roteiro acumulado até a v7.8.0)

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
| O9 | Consoles e tamanhos | conhost (novo e "legado"), Windows Terminal, fonte raster 8x12, 80x25, 100x30, 120x40, tema claro | nenhuma linha dobrada nem cortada, prompt visível, opções 0–14 legíveis, `SEM BACKUP`/`BLOQUEADO`/`REINÍCIO` inteiros; comparar com `Tests\Transcricoes` (nos ZIPs até a 7.6.0) |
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
| P7 | Alto Contraste do Windows | Configurações > Acessibilidade > Temas de contraste (cada tema), no conhost e no Windows Terminal | todas as linhas legíveis; marcadores presentes; nenhum texto invisível (comparar com `Tests/Transcricoes/contraste-*.json`, nos ZIPs até a 7.6.0) |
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

> 7.7.0: `Tests/Transcricoes` e `Tests\Show-FixturasPainel.ps1` saíram do pacote
> (README 0.77.C). Para T1–T3, use a ferramenta e as capturas de um ZIP anterior
> (por exemplo, `Manutencao-Windows-v7.6.0.zip`, mesma tela) ou o menu real com
> dados fictícios numa VM.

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

---

## X. Homologação da v7.7.0 — pacote com módulo empacotado, telemetria sem trava, Pester e relatórios (SOMENTE em VM descartável)

**Status: NÃO TESTADO — nenhum item desta seção foi executado.** A 7.7.0 não
está homologada. Continuam valendo N–W (a lógica da manutenção não mudou).
Snapshot antes de cada bloco; dados e contas FICTÍCIOS.

| # | Cenário | Como provocar | Resultado esperado |
|---|---|---|---|
| X0 | Pacote empacotado no endpoint | extrair o ZIP 7.7.0 em `C:\Tools\Manutencao-Windows`; conferir `Modulo\ManutencaoWindows\` (só `.psd1` e `.psm1`); rodar o `.bat`, `-Modo Simulacao -RelatorioJson` e `-DiagnosticoLauncher` em 5.1 e 7; repetir com a 7.6.0 na mesma VM e comparar | mesmo menu, mesma tela, mesmo relatório JSON (exceto versão, datas e RunId); sem a pasta `Modulo\`: código 1 e "Módulo da ferramenta não carregado" |
| X1 | `AllSigned` com o módulo empacotado | gerar o pacote com `Tools\New-Pacote.ps1 -CertificadoThumbprint <tp> -TimestampServer <url>`; GPO `AllSigned` com o certificado em Fornecedores Confiáveis; `ExigirAssinaturaValida=true`; depois alterar 1 byte de uma região do `.psm1` | pacote: "Assinatura digital: SIM", catálogo Valid; endpoint: roda sem prompt e o log lista `Manutencao-Windows.ps1`, `ManutencaoWindows.psd1` e `ManutencaoWindows.psm1` = Valid; `.psm1` alterado: o PowerShell recusa carregar o módulo; o `Test-Pacote` da cópia alterada reprova MODULO e ASSINATURA |
| X2 | Telemetria com prazo de 2 s | coletor de laboratório que responde com atraso de 10 s (ou que não responde); `TelemetriaHabilitada=true`, prazo padrão; durante a espera do envio, abrir uma 2ª execução no mesmo endpoint; depois `TelemetriaTimeoutSegundos=30` explícito | a execução termina ~2 s depois do relatório, com AVISO de envio e código de saída inalterado; a 2ª execução com tarefa que altera o sistema NÃO é recusada com "Outra instância de manutenção está em execução" durante o envio (a trava já foi liberada); com 30 explícito, o valor do `config.json` vale |
| X3 | Suítes em Pester num endpoint de desenvolvimento | Windows 10 e 11 recém-instalados (só o Pester 3.4.0 do sistema): `Tests\Invoke-Tests.ps1`, `Invoke-TestesLogica.ps1`, `Invoke-TestesRegressao.ps1` em 5.1 e 7; depois instalar Pester 5 no perfil do usuário e repetir | mesmos totais de `Tests\Resultados` (0 falhas), linha "Pester 3.4.0: N It"; com Pester 5 instalado, o runner continua usando o 3.4.0 (carregado pelo caminho) |
| X4 | Relatório consolidado num CI | publicar `relatorio-nunit.xml` (NUnit) e `relatorio-junit.xml` (JUnit) na ferramenta de CI da organização (Azure DevOps, Jenkins, GitLab) | totais, falhas e nomes `[Id] Nome` iguais aos JSON do gate; agrupamento por edição (PowerShell 5.1 / 7) e suíte; nenhum nome de máquina, usuário ou caminho |

---

## Y. Homologação da v7.8.0 — correções QA-01 a QA-08, painel da proposta HTML, relatório único (console/JSON/HTML) e acessibilidade (SOMENTE em VM / laboratório descartável)

**Status: NÃO TESTADO — nenhum item desta seção foi executado.** A 7.8.0 não
está homologada: tudo o que a 7.8.0 prova foi provado com dependências
SIMULADAS (Tests\Invoke-TestesRevisao780.ps1). Continuam valendo N–X.
Snapshot antes de cada bloco; contas, perfis, domínio e dados FICTÍCIOS.
Nenhum item altera a configuração do terminal: troque o esquema de cores pelo
próprio Windows Terminal/propriedades do conhost e volte ao original no fim.

| # | Cenário | Como provocar | Resultado esperado | Status |
|---|---|---|---|---|
| Y0 | Painel no **conhost** (claro e escuro) | conhost com o esquema Campbell (fundo preto) e depois com fundo branco (Propriedades → Cores); janela 80×25, 100×30 e 120×40; comparar com `Proposta-painel-relatorio-v7.7.0.html` | mesma ordem e textos da proposta: "Windows 11 · PC · IP · privilégio", "Domínio da máquina:"/"Conta da sessão:" (em 80 colunas "Máquina:"/"Sessão:"), "Segurança do dispositivo" com "Consulta às HH:mm · há N min · válida até HH:mm", regras regra / backup / nota, rodapé "Diagnóstico e evidências completos: opção 7 · Log: …"; todo texto legível (contraste >= 4,5:1 medido com uma ferramenta de contraste na captura); opções 0–14 visíveis ou paginadas com P/A | NÃO TESTADO |
| Y1 | Painel no **Windows Terminal** (claro e escuro) | perfis "Campbell" e "One Half Light"; fonte Cascadia Mono e Consolas; zoom 100% e 150% | igual a Y0; em Auto sem paleta verificável, a tela sai sem cores (nunca cor ilegível); nenhuma configuração do terminal alterada | NÃO TESTADO |
| Y2 | `NO_COLOR` | `set NO_COLOR=1` no conhost e no Windows Terminal; abrir o menu, opção 7 e o relatório final | tudo na cor do tema; estados continuam em TEXTO (`[OK]`, `[AVISO]`, `[BLOQUEADO]`, "SEM BACKUP") | NÃO TESTADO |
| Y3 | Recurso **ASCII** | `set MW_TELA_ASCII=1`; depois `TelaAscii=true` no config.json; depois `chcp 850` e `chcp 437` sem as variáveis; fonte raster (Terminal) no conhost | sem `─ · • — → ≥` na tela (viram `- \| * - > >`); acentos legíveis; colunas alinhadas como na tela normal; com fonte raster sem o glifo, só `TelaAscii=true` resolve (documentado) | NÃO TESTADO |
| Y4 | Relatório **HTML** em navegadores | `-Modo Simulacao -RelatorioHtml` (e `GerarRelatorioHtml=true`); abrir `Manutencao_Windows_<RunId>.html` OFFLINE no Edge, Chrome e Firefox; navegar só com Tab/Shift+Tab/Enter; ativar os filtros; abrir/fechar "Detalhes"; repetir com JavaScript DESLIGADO | nenhum pedido de rede (DevTools → Rede vazio); foco sempre visível; filtros mudam a contagem "N alvo(s) visível(is)"; sem JavaScript: filtros ocultos e TODAS as linhas visíveis; nenhum aviso de CSP no console do navegador | NÃO TESTADO |
| Y5 | **Impressão** A4 | Ctrl+P → "Salvar como PDF", A4, retrato, nos três navegadores; tema escuro do sistema ligado | detalhes abertos na impressão; nada cortado na lateral (tabelas quebram dentro da página); texto preto em fundo branco; cabeçalhos de seção não ficam sozinhos no fim da página | NÃO TESTADO |
| Y6 | HTML com nomes **hostis** | criar na VM o usuário local fictício `teste<script>` (ou pasta de perfil com `&`, aspas e `</script>` no nome) e rodar Y4 | o nome aparece como TEXTO; nenhuma caixa de alerta, nenhum script além do fixo; o JSON traz o nome exato | NÃO TESTADO |
| Y7 | Falha do HTML não derruba a execução | negar (ACL) a criação de arquivos `.html` na pasta de log, mantendo `.json`/`.log`; rodar `-Modo Corporativo -Tarefas Diagnostico -RelatorioJson -RelatorioHtml -NaoPausar` | JSON e log publicados; console e log dizem "Relatório HTML ….: FALHOU — …"; nenhum `.html.tmp` sobra; código de saída igual ao da execução sem `-RelatorioHtml` | NÃO TESTADO |
| Y8 | **QA-01** backup com OneDrive real | perfil fictício com OneDrive "Arquivos sob demanda" (placeholders), uma junction para fora do perfil e um arquivo EFS; Local180 autorizada com `DestinoBackup` | backup BLOQUEADO (`[BACKUP_NUVEM]`/`[BACKUP_EFS]`), nada publicado com o nome final, perfil preservado; a junction aparece no manifesto como vínculo NÃO seguido | NÃO TESTADO |
| Y9 | **QA-04** conta sem perfil com processo vivo | conta local fictícia sem perfil, `runas /user:` mantendo um processo dela aberto; Local365 autorizada | conta PRESERVADA (`[PROCESSO]`); nenhum processo encerrado; sem o processo, removida e confirmada ausente | NÃO TESTADO |
| Y10 | **QA-05** prazo e ESC do AD reais | laboratório AD com 3 DCs; atrasar um DC (firewall com atraso/descartar 389) e usar prazo curto; depois ESC durante a consulta | consulta encerra no prazo com `AD_PRAZO_ESGOTADO` ou `AD_CANCELADO`; nenhuma etapa seguinte (busca, grupos, lastLogon) depois do prazo/ESC (captura de rede); perfis preservados | NÃO TESTADO |
| Y11 | **QA-06** relógio ajustado durante a execução | SÓ NA VM: iniciar a manutenção completa e, no meio, mudar a hora do Windows 2 h para trás | duração do console = do JSON = do HTML, pelo relógio monotônico, nunca negativa | NÃO TESTADO |
| Y12 | **QA-02** telemetria com coletor real | coletor de laboratório (seção W5) com relatório contendo contas AD ≠ pasta, outro domínio, DN e SIDs | nenhum nome, DN, DC ou SID base em claro no índice; JSON indexado válido; códigos (`StatusFinal`, `Codigo`, `Regra`) intactos | NÃO TESTADO |
| Y13 | **QA-03/07/08** sessão real | menu: opção 9 (simulação), depois execução real, depois avaliação vazia; AD parcial com um alvo removido | relatório separa SIMULADO de REALIZADO; o alvo removido continua no histórico; cabeçalho "PARCIAL — 1 removido(s); 1 não confirmado(s) preservado(s)" | NÃO TESTADO |
| Y14 | Pacote 7.8.0 assinado (`AllSigned`) | como X1, com o ZIP 7.8.0 | igual a X1 (o `.psm1` empacotado inclui `20-Snapshot-Relatorio`) | NÃO TESTADO |


## Z. Homologação da v7.9.0 — seleção de perfis SEM BACKUP, orçamento do AD, snapshot destacado (SOMENTE em laboratório AD / VM descartável)

**Status: NÃO TESTADO — nenhum item desta seção foi executado.** A 7.9.0 não
está homologada: tudo o que a 7.9.0 prova foi provado com dependências
SIMULADAS (Tests\Invoke-TestesRevisao790.ps1 e as suítes anteriores). Continuam
valendo N–Y. Snapshot da VM antes de CADA bloco (os itens Z4–Z9 removem perfis
de verdade); domínio, contas, perfis e dados FICTÍCIOS. Nada aqui altera o AD:
contas de teste são criadas/removidas pelo administrador do laboratório, nunca
pela ferramenta.

| # | Cenário | Como provocar | Resultado esperado | Status |
|---|---|---|---|---|
| Z0 | Seletor no **conhost** e no **Windows Terminal** | opção 13 (e opção 5 → 3) com 15+ perfis fictícios, sem consentimento; janelas 80×25, 100×30 e 120×40; temas claro e escuro; `NO_COLOR=1`; `MW_TELA_ASCII=1` | critério completo ("uso local há 364 dias ou mais, OU há 270 dias ou mais…") e "SEM BACKUP" no topo; `[x]`/`[ ]`/`[bloq]` legíveis sem cor; nenhuma linha passa da janela; perfis inteiros (nomes longos quebram); páginas com P/A; "[SOMENTE AVALIAÇÃO]" sem consentimento; no ASCII o critério continua "364 dias ou mais" (nunca ">") | NÃO TESTADO |
| Z1 | **Teclado** do seletor | com consentimento (item 18 das Configurações, digitar `SEM BACKUP`): `1`, `2-4`, `1,3`, `T`, `N`, `R`, `F` (4 filtros), `P`/`A`, `D 2`, `U`, `X`; tentar marcar um `[bloq]` | cada comando muda só o que diz; `[bloq]` nunca vira `[x]` (mensagem com o motivo); a contagem "N selecionado(s), M fora desta página" acompanha filtros e páginas | NÃO TESTADO |
| Z2 | **Inventário** reconciliado | criar: pasta solta em C:\Users (sem perfil), chave ProfileList sem pasta, perfil com `.bak` (perfil temporário), junction em C:\Users | todas VISÍVEIS e `[bloq]` com `[INVENTARIO_*]`/`[CAMINHO_REPARSE]`; nenhuma vira perfil removível; contas locais sem perfil NÃO aparecem | NÃO TESTADO |
| Z3 | **Omitidos** | administrador local (direto e por grupo aninhado), conta com serviço/tarefa agendada (StartName/Principal), SYSTEM/perfil especial; contas fictícias chamadas `adm.teste` e `svc.teste` SEM privilégio | os três primeiros omitidos e CONTADOS ("omitidos: N administrador(es), N serviço(s), N sistema"); `adm.teste`/`svc.teste` aparecem (nome não prova nada) | NÃO TESTADO |
| Z4 | Ramo **364 dias** com conta presente no AD | perfil de domínio com `LastUseTime` há 364 dias (ajustar o relógio da VM ANTES do logon de teste; restaurar depois) e conta ativa no AD | elegível e pré-selecionado ("ELEGÍVEL: 364 dias ou mais"); com `EXCLUIR 1`: só o perfil sai (pasta + ProfileList); a conta no AD continua lá (conferir com `Get-ADUser`, fora da ferramenta) | NÃO TESTADO |
| Z5 | Ramo **270 dias** fora do AD | perfil de domínio com uso há 300 dias e a conta APAGADA do AD pelo administrador do laboratório; repetir com a conta só DESABILITADA | apagada: "fora AD (compr.)", elegível, removido com `EXCLUIR 1`; desabilitada: "presente/desab.", PRESERVADO `[AD_PRESENTE]` | NÃO TESTADO |
| Z6 | Ausência **não comprovada** | como Z5 (conta apagada), mas: DC inacessível (firewall 389/636); floresta com 2 domínios; conta migrada (sIDHistory) | indeterminado `[AD_AUSENCIA_NAO_COMPROVADA]` / `AD_SIDHISTORY`, nunca pré-selecionado; nada removido | NÃO TESTADO |
| Z7 | **Conta local** com 280 dias | conta local fictícia (PrincipalSource Local) e outra vinculada a conta Microsoft | local: "conta local", elegível; com `EXCLUIR 1` o PERFIL sai e a CONTA continua (`Get-LocalUser`); conta Microsoft: indeterminada | NÃO TESTADO |
| Z8 | **Revalidação** antes da remoção | selecionar 2 perfis; antes de digitar `EXCLUIR 2`: fazer logon com um deles (outra sessão) e, para o outro (ramo 270), recriar a conta no AD | os dois ABORTADOS na revalidação (sessão/uso; `[REPLANEJAR]`/AD presente); nenhum processo encerrado; relatório: "abortado" com motivo, pós-condição não declarada | NÃO TESTADO |
| Z9 | **Orçamento do AD** real (R2) | `TempoMaximoAvaliacaoADMinutos=1`, DC lento (atraso de rede de 40 s no 389) e ESC durante a avaliação | nenhuma etapa começa depois do prazo/ESC (captura de rede); perfis de domínio dependentes do AD ficam indeterminados; nenhuma "ausência comprovada" vinda de resposta tardia | NÃO TESTADO |
| Z10 | **Relatório** da seleção | após Z4/Z5: `-RelatorioJson -RelatorioHtml`; abrir o HTML offline (Edge/Chrome/Firefox), sem JavaScript e impresso em A4 | seção "Seleção de perfis SEM BACKUP" com critério, referência UTC, reconciliação (inventário → omitidos → listados → elegíveis → pré-seleção → escolha final → resultado) e um alvo por linha (SID, caminho, presença com fonte/cobertura/idade, revalidação, efeito, pós-condição); "Backup: dispensado pela regra"; contas locais removidas = 0; JSON com `Selecao` igual | NÃO TESTADO |
| Z11 | **Simulação** | opção 9/`-Modo Simulacao` → opção 13 → `C` → ENTER | nenhum perfil alterado; ações "Simulado"; métricas simuladas à parte das reais | NÃO TESTADO |
| Z12 | CLI/RMM **inalterado** | `-Tarefas AvaliarPerfisInativos`, `RemoverPerfisLocal365`, `RemoverPerfisAD9Meses` com as chaves da seção 0.A | mesmo comportamento da 7.8 (a seleção não tem tarefa e não é chamada) | NÃO TESTADO |
| Z13 | Pacote 7.9.0 assinado (`AllSigned`) | como X1, com o ZIP 7.9.0 | igual a X1 (o `.psm1` empacotado inclui `21-Presenca-AD`, `22-Inventario-Perfis` e `23-Selecao-SemBackup`) | NÃO TESTADO |

## AA. Homologação da v7.9.1 — módulo dividido por responsabilidade (SOMENTE em VM descartável)

**Status: NÃO TESTADO — nenhum item desta seção foi executado.** A 7.9.1 só
reorganiza o módulo (as seções 2, 10, 14 e 20 em 15 partes; texto das funções
idêntico ao da 7.9.0) e corrige um texto de motivo; o que ela prova foi provado com
dependências SIMULADAS (Tests\Invoke-TestesRevisao791.ps1 e as suítes anteriores).
A seção Z (7.9.0) continua toda pendente e vale para a 7.9.1. Snapshot da VM antes
de cada bloco; dados FICTÍCIOS.

| # | Cenário | Como provocar | Resultado esperado | Status |
|---|---|---|---|---|
| AA1 | **Mesmo resultado** da 7.9.0 | na MESMA VM e com o mesmo `config.json`: `-Modo Auditoria -RelatorioJson -RelatorioHtml` com o ZIP 7.9.0 e depois com o ZIP 7.9.1 | log e JSON iguais, salvo RunId, horários, duração, versão e caminho do pacote; HTML com as mesmas seções e os mesmos números | NÃO TESTADO |
| AA2 | **Menu** completo com o módulo empacotado | navegar 0–14 (e os submenus 5 e 8) no conhost e no Windows Terminal, 80×25 e 120×40, temas claro e escuro | as mesmas telas da 7.9.0 (captura lado a lado); nenhum erro "comando não encontrado" | NÃO TESTADO |
| AA3 | **Motivo** do privilégio interrompido | opção 13 com `TempoMaximoAvaliacaoADMinutos=1` e DC lento (atraso de 40 s no 389), ou ESC durante a avaliação; `D n` no perfil | detalhes e log com "consulta interrompida antes de concluir (…): privilégio INDETERMINADO, nada é liberado" e código `AD_PRAZO_ESGOTADO`/`AD_CANCELADO`; nenhum "adaptador LDAP indisponível" | NÃO TESTADO |
| AA4 | **Ajuda** no console | `Get-Help .\Manutencao-Windows.ps1 -Full` no Windows PowerShell 5.1 e no PowerShell 7, conhost e Windows Terminal | descrição com a seleção sem backup (364/270 dias, só o perfil, `EXCLUIR <quantidade>`) e a nota de `-Tarefas`, acentos legíveis, nada cortado | NÃO TESTADO |
| AA5 | Pacote 7.9.1 assinado (`AllSigned`) | como X1, com o ZIP 7.9.1 | igual a X1 (o `.psm1` empacotado tem as 36 regiões da fonte) | NÃO TESTADO |

## AB. Homologação da v7.10.0 — correções do QA da 7.9.0, painel e relatório final (SOMENTE em laboratório AD / VM descartável)

**Status: NÃO TESTADO — nenhum item desta seção foi executado.** O que a 7.10.0 prova
foi provado com dependências SIMULADAS (`Tests\Invoke-TestesRevisao7100.ps1` e as suítes
anteriores; AD, perfis, contas, processos, Registro e relógio FICTÍCIOS). As seções Z
(7.9.0) e AA (7.9.1) continuam pendentes e valem para a 7.10.0. Laboratório: domínio de
teste com **duas réplicas graváveis** (DC1 = PDC, DC2) e **um RODC**, VM cliente ingressada,
snapshots antes de cada bloco, contas e perfis FICTÍCIOS criados para o teste.
**Critério geral de aprovação:** nenhum perfil fora do esperado removido, nenhuma conta
(local ou do AD) removida ou alterada, nenhum processo encerrado pela seleção, e o
relatório (console, JSON e HTML) igual ao que aconteceu.

| # | Cenário | Como provocar | Critério de aprovação | Status |
|---|---|---|---|---|
| AB1 | **Integridade na revalidação** (.bak) | avaliar a opção 13 com um perfil elegível; antes do `EXCLUIR <n>`, copiar a chave `ProfileList\<SID>` para `<SID>.bak` (regedit, como administrador) | `ABORTADO [INVENTARIO]`; perfil e pasta intactos; HTML/JSON com revalidação **Reprovada** e o motivo | NÃO TESTADO |
| AB2 | **Integridade** (outro SID no mesmo caminho) | depois da avaliação, criar outra chave ProfileList apontando `ProfileImagePath` para a pasta do alvo | aborto, zero remoções, motivo `[INVENTARIO_...]` | NÃO TESTADO |
| AB3 | **Prova positiva em outra réplica** | conta de domínio com perfil de 300 dias; criar o objeto só no DC2 e **bloquear a replicação** DC2→DC1 (`repadmin /options DC1 +DISABLE_INBOUND_REPL`) | presença **Presente** (não "fora do AD"); perfil preservado; detalhe `D` mostra as réplicas que responderam | NÃO TESTADO |
| AB4 | **Réplica sem resposta** | conta ausente do AD; firewall bloqueando 389/636 do cliente para o DC2 | **Indeterminado**; a falha do DC2 no detalhe e no relatório; nada removido | NÃO TESTADO |
| AB5 | **Só RODC alcançável** | bloquear DC1 e DC2; deixar o RODC respondendo | Indeterminado (RODC não prova ausência); nada removido | NÃO TESTADO |
| AB6 | **Ausência comprovada** (controle) | conta removida do AD e replicação concluída (`repadmin /syncall /AdeP`); perfil de 280 dias | ramo 270; após `EXCLUIR 1`, só o perfil some; a conta não existe e nada foi tocado no AD | NÃO TESTADO |
| AB7 | **Efeito parcial** | dois alvos selecionados; abrir um processo da segunda conta (`runas`) antes do `EXCLUIR 2` | um removido e um abortado; módulo **PARCIAL: 1 efeito(s) confirmado(s), 1 não realizado(s)** no console, JSON e HTML; código de saída de sucesso parcial | NÃO TESTADO |
| AB8 | **Seleção por números** | no seletor, digitar `99999999999999999999`, `1-50000000`, `D 99999999999999999999`, `5-2`, uma linha de 300 caracteres | sem travar nem fechar; mensagem; seleção e página mantidas | NÃO TESTADO |
| AB9 | **Identidades no painel** | RunAs com outra conta (UAC "Executar como outro usuário"), conta local, conta Entra, SYSTEM (tarefa agendada) e sessão RDP | "Conta da sessão", "Conta de execução", "Autoridade da sessão" e "Domínio da máquina" corretos em cada caso; nada vindo de variáveis de ambiente | NÃO TESTADO |
| AB10 | **Console** 80x25 e 120x40 | conhost e Windows Terminal; temas claro e escuro; `NO_COLOR=1`; `MW_TELA_ASCII=1`; nomes longos e com acentos/CJK | título com versão/interface/modo; opções 0–14 (paginação real em 80x25, prompt em cada página); "Perfis SEM BACKUP — seleção" inteiro; "[SÓ AVALIAÇÃO]"/"[SEM ACESSO]" legíveis; contraste do tema; nenhuma linha passa da janela | NÃO TESTADO |
| AB11 | **Opção 10, item 19** | ligar HTML e JSON; sair | rodapé muda para "JSON + HTML ao sair · destino …"; no fim, cada publicação com caminho completo e SHA-256; o navegador NÃO abre; `config.json` inalterado | NÃO TESTADO |
| AB12 | **Falha do HTML** | criar uma PASTA com o nome do HTML esperado antes de sair | "Relatório HTML …: FALHOU — … — destino …"; JSON e log publicados; mesmo código de saída; nada repetido | NÃO TESTADO |
| AB13 | **HTML nos navegadores** | abrir o HTML no Edge, Chrome e Firefox, com e sem JavaScript; imprimir em PDF (A4) | filtros funcionam com JavaScript; sem JavaScript tudo visível; impressão com TODOS os alvos e os detalhes abertos; nenhum erro de CSP no console do navegador | NÃO TESTADO |
| AB14 | **Benchmark na máquina de campo** | `Tools\Measure-Desempenho.ps1 -SomenteInvariantes` e a medição completa nos dois motores | travas aprovadas (código 0); tempos do mesmo cenário publicados com o hash do código; o AD real NÃO é medido (a ferramenta simula o AD) | NÃO TESTADO |

## AC. Homologação da v7.10.1 — correções M1–M4 da revisão da 7.10.0 (SOMENTE em VM / laboratório descartável)

**Status: NÃO TESTADO — nenhum item desta seção foi executado.** As correções foram
provadas com dependências SIMULADAS (`Tests\Invoke-TestesRevisao7101.ps1`). A seção AB
(7.10.0) continua pendente e vale para a 7.10.1. **Critério geral de aprovação:** nenhuma
exceção nem fechamento da ferramenta por causa da entrada; nenhum perfil ou conta fora
do esperado removido; o relatório igual ao que aconteceu.

| # | Cenário | Como provocar | Critério de aprovação | Status |
|---|---|---|---|---|
| AC1 | **Dígitos de largura total (IME)** | Windows com IME japonês ou chinês ativo, modo de largura total; no seletor da opção 13 digitar `３`, `D３` e `1-３`; na opção 10, item 5, digitar `４８` | mensagem "Entrada não aplicada" / "Valor inválido"; a ferramenta não fecha; seleção, página e configuração mantidas | NÃO TESTADO |
| AC2 | **Colar dígitos de outro alfabeto** | colar `٣` (árabe-índico) e `३` (devanágari) no seletor e na seleção das políticas (opção 5) | mesma reação de AC1; nada marcado | NÃO TESTADO |
| AC3 | **Alvo em erro no HTML** | em laboratório, provocar exceção na remoção de um perfil (ex.: pasta do perfil bloqueada por outro processo DEPOIS da revalidação) e gerar o HTML | nos navegadores (Edge, Chrome e Firefox) o alvo aparece no filtro **Exigem atenção**, com "Erro (etapa …) — … efeito NÃO confirmado"; a etapa da sessão é "Real"; no console, "1 com falha/erro" | NÃO TESTADO |
| AC4 | **Conta local sem perfil com remoção recusada** | conta local comum sem perfil, regra Local >365 dias autorizada; impedir a remoção (ex.: conta protegida por política de laboratório) | relatório com a etapa Efeito **Falhou** e o motivo; pós-condição **NaoConfirmada**; a conta continua | NÃO TESTADO |
| AC5 | **Replanejar com escolhas** | na opção 13, desmarcar um perfil, renomear a pasta de OUTRO alvo selecionado antes de confirmar, escolher C | a tela volta com **REPLANEJADO** e o motivo; o perfil desmarcado continua desmarcado; `EXCLUIR <n>` com o n da nova escolha | NÃO TESTADO |

## AD. Homologação da v7.11.0 — correções Q1–Q7 do QA da 7.10.1 (SOMENTE em laboratório AD / VM descartável)

**Status: NÃO TESTADO — nenhum item desta seção foi executado.** As correções foram
provadas com dependências SIMULADAS (`Tests\Invoke-TestesRevisao7110.ps1`: Registro,
provedor de perfis, AD, contas, processos e relógio fictícios; espiões no lugar da
remoção). As seções AB (7.10.0) e AC (7.10.1) continuam pendentes e valem para a
7.11.0. **Critério geral de aprovação:** nenhum perfil ou conta removido fora do
esperado; toda dúvida de inventário, perfil, tipo de réplica ou efeito termina em
aborto/indeterminado com o motivo no log, no JSON e no HTML; o relatório igual ao que
aconteceu. Use contas e perfis DESCARTÁVEIS.

| # | Cenário | Como provocar | Critério de aprovação | Status |
|---|---|---|---|---|
| AD1 | **ProfileList com subchave ilegível (Q1)** | numa VM, criar dois perfis de teste; negar leitura (ACL) à subchave `ProfileList\<SID do OUTRO perfil>` para a conta que executa; avaliar e tentar remover o primeiro pela opção 13 | avaliação: inventário **INCOMPLETO** citando o SID da subchave e nenhum perfil elegível; revalidação (se a ACL mudar depois da avaliação): **ABORTADO [INVENTARIO]** com o SID; nada removido | NÃO TESTADO |
| AD2 | **ProfileList sem ProfileImagePath (Q1)** | criar uma subchave de teste `ProfileList\S-1-5-21-…-9999` sem o valor `ProfileImagePath` | os perfis ficam **Inconsistente [INVENTARIO_ASSOCIACAO_DESCONHECIDA]** (nunca elegíveis) enquanto a subchave existir; apagada a subchave de teste, voltam ao normal | NÃO TESTADO |
| AD3 | **Perfil carregado entre a avaliação e o efeito (Q2)** | selecionar um perfil elegível na opção 13; ANTES de confirmar `EXCLUIR <n>`, entrar com essa conta noutra sessão (o perfil fica carregado) ou abrir um processo como ela (`runas`) e sair | **ABORTADO [PERFIL_ALTERADO]** (ou proteção de sessão/processo) com o campo que mudou (`Loaded`/`LastUseTime`); nada removido; etapa Efeito "NaoIniciada" | NÃO TESTADO |
| AD4 | **Último uso atualizado entre a avaliação e o efeito (Q2)** | como AD3, mas apenas entrar e sair com a conta (o `LastUseTime` muda) | ABORTADO [PERFIL_ALTERADO] citando `LastUseTime`; nenhum ramo/critério trocado | NÃO TESTADO |
| AD5 | **Conta local: remoção da conta não altera o perfil (Q2)** | regra Local >180 dias (com backup) de uma conta LOCAL de teste | depois de remover a conta, a última leitura do perfil continua igual (sem PERFIL_ALTERADO) e o perfil é removido; se divergir, a falha fica na etapa Efeito com o motivo | NÃO TESTADO |
| AD6 | **RODC e tipo de réplica desconhecido (Q3)** | domínio de laboratório com um DC gravável e um **RODC**; conta de teste removida do AD; perfil local com 300 dias | com o tipo legível: a prova de ausência usa só o gravável (RODC fora); com `msDS-isRODC` ilegível para a conta que executa (ACL de laboratório no objeto NTDS Settings): presença **Indeterminado [PRESENCA_TIPO_REPLICA_DESCONHECIDO]**, privilégio consultado, ramo 270 NÃO habilitado | NÃO TESTADO |
| AD7 | **Conta local já ausente (Q4)** | regra Local >365 dias de uma conta local sem perfil; apagar a conta por fora (`net user /delete`) depois da avaliação e antes da execução | resultado **"Já ausente"**: 0 removido(s) nesta execução, 1 já ausente; módulo "concluído sem efeito novo"; JSON `Metricas.Efeitos.JaAusentes = 1` e `ContasLocaisRemovidas = 0`; HTML no filtro **Já ausentes** | NÃO TESTADO |
| AD8 | **Erro depois de um possível efeito (Q5)** | provocar exceção no mecanismo de remoção de um perfil (pasta bloqueada por outro processo depois da revalidação) com a consulta AD da opção 5 PARCIAL | o cabeçalho NÃO diz "perfis preservados": diz "efeito/pós-condição NÃO confirmados"; o relatório traz "1 desconhecido(s)" | NÃO TESTADO |
| AD9 | **Cabeçalho com a última consulta AD (Q6)** | rodar a opção 13 (consulta presença no AD) e, depois, a avaliação da opção 5 SEM AD; repetir com a opção 5 com AD por último | o cabeçalho mostra sempre a ÚLTIMA consulta ao AD, com a idade e a finalidade (`presença` × `atividade`); a opção 7 mostra o mesmo texto; o resumo das políticas diz qual avaliação foi a última | NÃO TESTADO |
| AD10 | **Fim da entrada (EOF) num console real** | `Get-Content vazio.txt \| .\Manutencao-Windows.ps1` (entrada redirecionada que termina) e `Ctrl+Z` + Enter num prompt do menu, de Configurações e do seletor | a ferramenta fecha o menu ou cancela sem laço, sem exceção e sem alterar configuração; o log registra "fim da entrada do operador (EOF)" | NÃO TESTADO |
| AD11 | **Benchmark com argumento inválido (Q7)** | `Tools\Measure-Desempenho.ps1 -Quantidades abc`, `-Quantidades 0`, `-Cenarios X`, `-Repeticoes 0` | código **2**, mensagem com o argumento e nenhum arquivo de medição gravado | NÃO TESTADO |
| AD12 | **Impressão do HTML nos navegadores** | abrir o relatório no Edge, Chrome e Firefox; fechar um `<details>`, imprimir (ou visualizar impressão) e cancelar | a impressão mostra todas as linhas e detalhes; ao voltar, o `<details>` fechado continua fechado (afterprint); filtros "Exigem atenção"/"Já ausentes" e de natureza combinam; sem JavaScript, tudo visível | NÃO TESTADO |
| AD13 | **80×25 com relatório ligado** | console real 80×25, opção 10 item 19 ligando JSON e HTML | a tela principal mostra "JSON+HTML ao sair" (junto da legenda ou numa linha própria) sem rolar; opções 0–14 e o prompt visíveis | NÃO TESTADO |

## AE. Homologação da v7.11.1 — correções D1–D5 da revalidação da 7.11.0 (SOMENTE em laboratório AD / VM descartável)

**Status: NÃO TESTADO — nenhum item desta seção foi executado.** As correções foram
provadas com dependências SIMULADAS (`Tests\Invoke-TestesRevisao7111.ps1`: provedor de
perfis, Registro, contas, processos e relógio fictícios; espiões no lugar da remoção). As
seções AB, AC e AD continuam pendentes e valem para a 7.11.1. **Critério geral de
aprovação:** nenhum perfil ou conta removido fora do esperado; conta e perfil de uma regra
que remove os dois saem JUNTOS ou nenhum dos dois; o relatório igual ao que aconteceu. Use
contas e perfis DESCARTÁVEIS.

| # | Cenário | Como provocar | Critério de aprovação | Status |
|---|---|---|---|---|
| AE1 | **Perfil local sem LastUseTime (D1)** | numa VM, conta LOCAL de teste com perfil antigo cujo `Win32_UserProfile.LastUseTime` venha vazio (ex.: apagar `LocalProfileLoadTimeLow/High` da subchave do ProfileList dela) e `LastLogon` antigo; opção 13 (364 dias) e, noutra rodada, regra Local >365 dias por `-Tarefas` | o perfil é avaliado pela fonte `Conta local (LastLogon)`; a execução remove o perfil (e, na Local >365 dias, a conta) **sem** [PERFIL_ALTERADO]; nunca a conta sozinha | NÃO TESTADO |
| AE2 | **Último uso que aparece entre a avaliação e o efeito (D1)** | como AE1, mas entrar com a conta depois da avaliação e antes de confirmar | **ABORTADO [PERFIL_ALTERADO]** citando `LastUseTime` (ou proteção de sessão); nada removido; na regra que remove a conta, a falha fica na etapa Efeito com o motivo | NÃO TESTADO |
| AE3 | **Perfil removido por outro processo (D2)** | selecionar um perfil na opção 13; antes de digitar `EXCLUIR <n>`, removê-lo por fora (Configurações do sistema > Contas > perfis, ou `Remove-CimInstance` noutra sessão elevada) | resultado **"Já ausente"**: 0 removido(s) nesta execução, nenhum abortado, status SUCESSO (código 0); o módulo diz `já ausentes=1`; se sobrar a pasta ou a chave do ProfileList, o resultado continua **Abortado** | NÃO TESTADO |
| AE4 | **Tabela de resultado do console (D4)** | provocar um "Já ausente" (AE3) e um erro no mecanismo (pasta bloqueada depois da revalidação) na opção 5, item 2 | a tabela de RESULTADO mostra **JÁ AUSENTE** e **ERRO** nos alvos (nunca AUTORIZADO) e cabe em 80 colunas | NÃO TESTADO |
| AE5 | **Retenção do relatório HTML (D5)** | pasta de log com `Manutencao_Windows_<RunId>.html` e `.json.tmp` com data alterada para mais de `RetencaoLogsDias`, um HTML recente e um arquivo de outro nome | numa execução real os antigos da ferramenta somem; o recente e o de outro nome ficam; em Auditoria/Simulação nada é apagado (só o aviso no log) | NÃO TESTADO |

## AF. Homologação da v7.12.0 — correções N1–N4 do QA da 7.11.1 e refinamentos (SOMENTE em laboratório AD / VM descartável)

**Status: NÃO TESTADO — nenhum item desta seção foi executado.** As correções foram
provadas com dependências SIMULADAS (`Tests\Invoke-TestesRevisao7120.ps1`: leitura negada
sintetizada por um `ErrorRecord` PermissionDenied, Registro e provedor de perfis fictícios,
espiões no lugar da remoção; o script do relatório executado num DOM mínimo pelo JScript do
Windows, não num navegador). As seções AB a AE continuam pendentes e valem para a 7.12.0.
**Critério geral de aprovação:** nenhum perfil, pasta ou chave removido fora do esperado;
leitura que falha nunca é "ausente"; o relatório igual ao que aconteceu. Use contas e perfis
DESCARTÁVEIS.

| # | Cenário | Como provocar | Critério de aprovação | Status |
|---|---|---|---|---|
| AF1 | **ACL real negando a pasta (N1)** | numa VM, perfil de teste já removido do provedor; negar a leitura da pasta-mãe/da pasta do perfil ao administrador com uma ACL explícita (e restaurar depois) e executar a opção 13 | o alvo NÃO termina "Já ausente": **Abortado** com "pasta do perfil: leitura DESCONHECIDA"; nada removido; registrar o que o `Test-Path` real devolveu (erro, `$false` ou `$true`) — o comportamento do provedor com ACL real é o que este item homologa | NÃO TESTADO |
| AF2 | **ACL real negando a chave do ProfileList (N1)** | negar a leitura de `ProfileList\<SID>` (Regedit > Permissões) de um perfil já removido do provedor | **Abortado** com "ProfileList\<SID>: leitura DESCONHECIDA"; a chave órfã NÃO é removida ("Chave PRESERVADA ... não pôde ser lida") | NÃO TESTADO |
| AF3 | **Chave .bak real (N2)** | perfil de teste com `ProfileList\<SID>.bak` (perfil temporário provocado) | na avaliação: **[INVENTARIO_BAK]**, bloqueado; se o perfil sumir por fora com a .bak presente, o resultado é **Abortado** citando a `.bak`; a `.bak` continua lá depois da execução | NÃO TESTADO |
| AF4 | **Efeito não confirmado (N3)** | regra Local >365 dias de uma conta sem perfil cujo `Remove-LocalUser` falha mas a conta some por fora no mesmo instante (difícil de provocar: aceitar a reprodução por fixture se não for possível) | módulo **CONCLUÍDO** com "efeito desta execução NÃO confirmado em 1 alvo(s)" no console e no HTML, próximo passo presente, status global SUCESSO PARCIAL (código 4) | NÃO TESTADO |
| AF5 | **Filtros e impressão no navegador real (N4)** | abrir o HTML de uma execução com alvos de simulação (erro), real e seleção num Edge/Chrome/Firefox atualizados, com e sem JavaScript; imprimir em A4 (PDF) | "Exigem atenção" + "Simulação" mostra o erro simulado; a busca por SID filtra as duas tabelas e o contador acompanha; sem JavaScript tudo aparece; a impressão mostra todas as linhas e detalhes, repete o cabeçalho das tabelas e não mostra os botões; o console do navegador não acusa violação da CSP | NÃO TESTADO |
| AF6 | **Leitor de tela e teclado (N4)** | NVDA/Narrador no HTML de AF5; navegar só pelo teclado | botões e campo de busca alcançáveis por Tab, com foco visível; o contador é anunciado ao filtrar; os estados têm texto (não só cor) | NÃO TESTADO |
| AF7 | **Backup verificável sem a origem (R5)** | regra Local >180 dias com `VerificarIntegridadeBackupPorHash=true`; depois remover o perfil e rodar `Tools\Test-ManifestoBackup.ps1 -Manifesto <destino>.manifesto.json`; alterar um byte de um arquivo do backup e repetir | 0 (conferido) na primeira; 1 com **HASH DIVERGENTE** depois da alteração; com a verificação estrita desligada, 4 (só tamanho); a ferramenta não grava nada na pasta | NÃO TESTADO |
| AF8 | **Publicação conferida (R6)** | pasta de log num volume com antivírus/indexador agressivo; execução com JSON e HTML | "publicado e conferido (SHA-256 ...)" com o hash igual ao `Get-FileHash` do arquivo; se o hash não puder ser lido, a linha diz "integridade NÃO verificada" | NÃO TESTADO |
