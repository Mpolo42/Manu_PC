@echo off
REM ===========================================================================
REM  Manutencao Windows Unificada - LAUNCHER  v8.0.0
REM
REM  Este arquivo NAO contem logica de manutencao. Ele apenas:
REM    1. localiza o Manutencao-Windows.ps1 na mesma pasta e confere (7.3.7)
REM       Modulo\ManutencaoWindows\ManutencaoWindows.psd1 e .psm1: faltou um
REM       deles = .zip extraido pela metade, codigo 7 sem chamar o PowerShell;
REM    2. escolhe o PowerShell por CAMINHO ABSOLUTO (7.4.0): pwsh.exe somente em
REM       %ProgramFiles%\PowerShell\7 (pasta gravavel so por administradores),
REM       senao o Windows PowerShell do sistema. Nunca resolve pelo PATH, que
REM       inclui pastas gravaveis pelo usuario (ex.: WindowsApps);
REM    3. normaliza os argumentos UMA vez (atalhos + parametros explicitos);
REM    4. chama o .ps1 e devolve o codigo de saida real, sem alteracao.
REM
REM  PRECEDENCIA: parametro explicito (-Modo, -Interface, -NaoPausar) sempre
REM  vence o atalho equivalente. Entre atalhos de modo, vale o ULTIMO.
REM  Padroes quando nada e informado: os do proprio .ps1 (Interativo/Tecnico).
REM
REM  LIMITES INERENTES AO CMD (documentados, nao contornaveis aqui):
REM    - aspas DENTRO de um valor nao sao suportadas;
REM    - "\" imediatamente antes da aspa de fechamento e dobrado de proposito
REM      (senao \" escaparia a aspa ao chegar no PowerShell);
REM    - valores sem aspas sao cortados pelo CMD em espaco , ; = -- por isso
REM      os valores de -Tarefas sem aspas sao reunidos com ";" pelo launcher.
REM  Para automacao corporativa com argumentos complexos, chame o .ps1
REM  DIRETAMENTE (caminho recomendado; ver README).
REM
REM  Arquivo em ASCII puro de proposito (imune a code page).
REM ===========================================================================
setlocal EnableExtensions DisableDelayedExpansion

set "PS1=%~dp0Manutencao-Windows.ps1"
REM  7.3.7 - aqui, antes do laco: depois de SHIFT o %0 ja nao e o .bat
set "MODULO=%~dp0Modulo\ManutencaoWindows\ManutencaoWindows"
set "MODO="
set "INTERFACE="
set "PAUSAR=1"
set "ATALHONAOPAUSAR="
set "EXPLMODO="
set "EXPLINTERFACE="
set "EXPLNAOPAUSAR="
set "EXTRA="
set "EMTAREFAS="
set "TAREFASBUF="

:PARSE
if "%~1"=="" goto :FIM_PARSE
if /i "%~1"=="/help"      goto :AJUDA
if /i "%~1"=="-h"         goto :AJUDA
if /i "%~1"=="/?"         goto :AJUDA
if /i "%~1"=="/domestico" (call :FLUSH_TAREFAS & set "INTERFACE=Domestico" & shift & goto :PARSE)
if /i "%~1"=="/tecnico"   (call :FLUSH_TAREFAS & set "INTERFACE=Tecnico"   & shift & goto :PARSE)
if /i "%~1"=="/simular"   (call :FLUSH_TAREFAS & set "MODO=Simulacao"      & shift & goto :PARSE)
if /i "%~1"=="/auditoria" (call :FLUSH_TAREFAS & set "MODO=Auditoria"      & shift & goto :PARSE)
if /i "%~1"=="/nopausa"   (call :FLUSH_TAREFAS & set "PAUSAR=0" & set "ATALHONAOPAUSAR=1" & shift & goto :PARSE)

set "TOK=%~1"
if "%TOK:~0,1%"=="-" goto :PARAM
if defined EMTAREFAS goto :TAREFA
goto :VALOR

:PARAM
call :FLUSH_TAREFAS
set "EMTAREFAS="
if /i "%TOK%"=="-Modo"      set "EXPLMODO=1"
if /i "%TOK%"=="-Interface" set "EXPLINTERFACE=1"
if /i "%TOK%"=="-NaoPausar" set "EXPLNAOPAUSAR=1"
if /i "%TOK%"=="-NaoPausar" set "PAUSAR=0"
if /i "%TOK%"=="-Tarefas"   set "EMTAREFAS=1"
call :ANEXAR_PARAM
shift
goto :PARSE

:VALOR
call :ANEXAR_VALOR
shift
goto :PARSE

:TAREFA
REM  Reune valores de -Tarefas que o CMD separou (ex.: Diagnostico,Hora).
setlocal EnableDelayedExpansion
if defined TAREFASBUF (set "NOVOBUF=!TAREFASBUF!;!TOK!") else (set "NOVOBUF=!TOK!")
for /f "delims=" %%V in ("!NOVOBUF!") do endlocal & set "TAREFASBUF=%%V"
shift
goto :PARSE

:FIM_PARSE
call :FLUSH_TAREFAS

set "PREFIXO="
if not defined EXPLMODO if defined MODO set "PREFIXO= -Modo %MODO%"
if not defined EXPLINTERFACE if defined INTERFACE set "PREFIXO=%PREFIXO% -Interface %INTERFACE%"
if not defined EXPLNAOPAUSAR if defined ATALHONAOPAUSAR set "PREFIXO=%PREFIXO% -NaoPausar"

if not exist "%PS1%" goto :SEM_PS1
REM  7.3.7 - sem o modulo o .ps1 nao tem a logica: o mesmo codigo 7 do .ps1 ausente
if not exist "%MODULO%.psd1" goto :SEM_MODULO
if not exist "%MODULO%.psm1" goto :SEM_MODULO

set "PSEXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PSEXE=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
set "PF64=%ProgramFiles%"
if defined ProgramW6432 set "PF64=%ProgramW6432%"
if exist "%PF64%\PowerShell\7\pwsh.exe" set "PSEXE=%PF64%\PowerShell\7\pwsh.exe"
if not exist "%PSEXE%" goto :SEM_PS

"%PSEXE%" -NoProfile -ExecutionPolicy Bypass -File "%PS1%"%PREFIXO%%EXTRA%
set "RC=%ERRORLEVEL%"

echo.
echo  Codigo de saida: %RC%
if not "%RC%"=="0" echo  Consulte o log indicado pela ferramenta para os detalhes.
echo.
if "%PAUSAR%"=="1" pause
endlocal & exit /b %RC%

:SEM_PS1
echo.
echo  [ERRO] Arquivo nao encontrado:
echo         %PS1%
echo.
echo  Mantenha Manutencao-Windows.bat e Manutencao-Windows.ps1 na MESMA pasta:
echo  extraia o .zip INTEIRO (nao rode o .bat de dentro do .zip).
echo.
if "%PAUSAR%"=="1" pause
endlocal & exit /b 7

:SEM_MODULO
echo.
echo  [ERRO] Modulo da ferramenta incompleto ou ausente. Esperados, ao lado
echo         deste arquivo:
echo         Modulo\ManutencaoWindows\ManutencaoWindows.psd1
echo         Modulo\ManutencaoWindows\ManutencaoWindows.psm1
echo.
echo  Extraia o .zip INTEIRO, mantendo a pasta Modulo junto do .bat e do .ps1
echo  (nao rode o .bat de dentro do .zip). Nada foi executado.
echo.
if "%PAUSAR%"=="1" pause
endlocal & exit /b 7

:SEM_PS
echo.
echo  [ERRO] Windows PowerShell nao encontrado no caminho do sistema:
echo         %PSEXE%
echo.
if "%PAUSAR%"=="1" pause
endlocal & exit /b 8

REM ---------------------------------------------------------------------------
REM  Sub-rotinas. Os valores atravessam o endlocal por variavel de FOR, o que
REM  preserva & | ( ) ^ %% e ! sem que o CMD os reinterprete.
REM ---------------------------------------------------------------------------
:ANEXAR_PARAM
setlocal EnableDelayedExpansion
for /f "delims=" %%V in (" !EXTRA! !TOK!") do endlocal & set "EXTRA=%%V"
exit /b 0

:ANEXAR_VALOR
setlocal EnableDelayedExpansion
if "!TOK:~-1!"=="\" set "TOK=!TOK!\"
for /f "delims=" %%V in (" !EXTRA! "!TOK!"") do endlocal & set "EXTRA=%%V"
exit /b 0

:FLUSH_TAREFAS
if not defined TAREFASBUF exit /b 0
setlocal EnableDelayedExpansion
for /f "delims=" %%V in (" !EXTRA! "!TAREFASBUF!"") do endlocal & set "EXTRA=%%V"
set "TAREFASBUF="
exit /b 0

:AJUDA
echo.
echo  Manutencao Windows Unificada v8.0.0 - launcher
echo.
echo    Manutencao-Windows.bat              Menu tecnico (padrao do .ps1)
echo    Manutencao-Windows.bat /domestico   Menu simplificado (sem exclusao de usuarios)
echo    Manutencao-Windows.bat /simular     Simulacao (nao altera nada)
echo    Manutencao-Windows.bat /auditoria   Somente leitura
echo    Manutencao-Windows.bat /nopausa     Nao aguarda tecla no final
echo.
echo  Parametros explicitos vencem atalhos. Exemplos:
echo    Manutencao-Windows.bat /domestico /simular
echo    Manutencao-Windows.bat /nopausa -Modo Corporativo -Tarefas Diagnostico,Hora
echo    Manutencao-Windows.bat /simular -LogPath "C:\Minha Pasta\Logs\"
echo.
echo  AUTOMACAO CORPORATIVA: chame o .ps1 diretamente, com o pacote assinado,
echo  pela politica de execucao da organizacao:
echo    powershell.exe -NoProfile -File "C:\Tools\Manutencao-Windows\Manutencao-Windows.ps1"
echo      -Modo Corporativo -Tarefas "Diagnostico;Servicing" -NaoPausar
echo.
echo  Perfis inativos (7.5): a tarefa AvaliarPerfisInativos so avalia (nada remove).
echo  Remocao so com a tarefa explicita DA REGRA e as travas no config.json
echo  (VersaoConfig 2, ExcluirContasLocais e a chave da regra):
echo    RemoverPerfisLocal180  uso local ^>180 dias, backup VERIFICADO obrigatorio
echo    RemoverPerfisAD9Meses  logon no AD ^>9 meses, SEM backup (conta AD preservada)
echo    RemoverPerfisLocal365  uso local ^>365 dias, SEM backup
echo  Precedencia: Local365, depois AD9Meses, depois Local180. A manutencao
echo  completa nunca remove perfis. ExclusaoUsuarios foi descontinuada (codigo 7).
echo.
echo  Pre-voo (7.6, Corporativo): tarefa pedida que exige administrador, sem
echo  administrador: codigo 2; AD ou Secure Boot indisponivel para a tarefa pedida:
echo  codigo 10. Nos dois casos NADA e alterado (linha PREVOO^|{json} no console).
echo  Copie a pasta inteira: a logica esta em Modulo\ManutencaoWindows.
echo.
pause
endlocal & exit /b 0
