@echo off
rem Executa o script em teste com Program Files e TEMP falsos e com as
rem ferramentas falsas no inicio do PATH. Recusa-se a rodar se alguma
rem ferramenta capaz de alterar a maquina de verdade nao estiver substituida.
rem O codigo de saida tambem vai para rc_win.txt, porque o bash so ve os 8 bits
rem mais baixos (3010 viraria 194).
for %%T in (wsl explorer powershell curl ping netstat sc fltmc whoami reg dism wsreset netsh) do if not exist "%T_BIN%\%%T.exe" (echo runner: ferramenta falsa ausente: %%T & exit /b 99)
set "ProgramFiles=%T_PF%"
set "ProgramW6432=%T_PF%"
set "TEMP=%T_TEMP%"
set "TMP=%T_TEMP%"
set "APPDATA=%T_APPDATA%"
set "T_EXTRA="
if defined T_DOCKER_IN_PATH set "T_EXTRA=%T_PF%\Docker\Docker\resources\bin;"
set "PATH=%T_BIN%;%T_EXTRA%C:\Program Files (x86)\Common Files;%SystemRoot%\System32;%SystemRoot%"
call "%T_SCRIPT%" %T_ARGS%
set "T_RC=%errorlevel%"
> rc_win.txt echo %T_RC%
exit /b %T_RC%
