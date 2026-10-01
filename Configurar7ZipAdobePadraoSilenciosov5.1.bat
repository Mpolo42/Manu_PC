@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Configuracao Silenciosa de Aplicativos Padrao (v5.1)

rem =====================================================================
rem  Configurar7ZipAdobePadraoSilenciosov5.1.bat
rem
rem  Codificacao: ASCII puro (7 bits). Fim de linha: CRLF.
rem  Nao ha caracteres acentuados, para que o texto seja identico em
rem  qualquer pagina de codigo do Prompt (437, 850, 65001). Nenhum
rem  "chcp" e' executado.
rem
rem  BASE: versao 5.0. Esta revisao preserva as rotinas corretas da v5 e
rem  corrige 18 falhas identificadas. As mudancas estruturais estao
rem  marcadas no codigo com "v5.1:".
rem
rem  FINALIDADE (inalterada)
rem    - Detectar 7-Zip (7zFM.exe) e Adobe Reader/Acrobat.
rem    - Registra-los como MANIPULADORES de .zip .rar .7z .7zip e .pdf.
rem    - Somente para o usuario atual, somente em HKCU, sem elevacao,
rem      sem interacao, com log detalhado e codigo de saida util.
rem
rem  RESTRICOES ABSOLUTAS RESPEITADAS
rem    - Nenhuma gravacao ou exclusao em HKLM (HKLM apenas em reg query).
rem    - UserChoice e o seu valor Hash sao SOMENTE LEITURA. O Hash nunca
rem      e' calculado, reproduzido ou alterado.
rem    - Sem runas, sem UAC, sem GPO, sem DISM, sem SetUserFTA.
rem    - Sem internet, sem download, sem instalacao, sem dependencias.
rem    - Explorer nunca e' reiniciado ou finalizado.
rem    - Os aplicativos nunca sao executados e nenhum arquivo de teste
rem      e' aberto.
rem    - Sem "pause", sem perguntas, sem caixas de dialogo, sem abrir
rem      a tela de Configuracoes.
rem    - Sem codigo ofuscado e sem PowerShell em Base64.
rem
rem  POR QUE TUDO FICA EM HKCU
rem    Associacao de arquivo e' uma preferencia por usuario. HKLM exige
rem    administrador e o objetivo aqui e' funcionar em conta padrao.
rem
rem  POR QUE USERCHOICE NAO E' ALTERADA
rem    A chave HKCU\...\FileExts\<ext>\UserChoice carrega um Hash
rem    calculado pelo Windows a partir da extensao, do ProgId, do SID e
rem    de um segredo do sistema. Gravar UserChoice sem um Hash valido
rem    faz o Windows descartar a associacao; reproduzir o Hash e'
rem    adulterar uma protecao. Aqui ela e' apenas lida, para diagnostico.
rem
rem  MANIPULADOR REGISTRADO != APLICATIVO PADRAO EFETIVO
rem    - Manipulador registrado: ProgID, Applications\<exe>,
rem      OpenWithProgids e SupportedTypes gravados e conferidos.
rem    - Associacao comum por usuario: valor padrao de
rem      HKCU\Software\Classes\<ext>, usado quando nao ha UserChoice.
rem    - Padrao efetivo: o que UserChoice diz, quando existe. Sem
rem      UserChoice compativel, o log NUNCA afirma que virou padrao.
rem
rem  CODIGOS DE SAIDA
rem    0 concluido sem erros
rem    1 concluido com avisos
rem    2 7-Zip e Adobe nao encontrados (definido apos a limpeza)
rem    3 falha critica de log ou de acesso ao HKCU
rem    4 falha de gravacao, verificacao, backup ou restauracao
rem    5 execucao recusada em conta de servico
rem    6 outra instancia ja esta em execucao
rem
rem  CONVENCAO DE RETORNO DAS FUNCOES (v5.1, correcao 17)
rem    0 = nada a fazer / ja estava correto
rem    1 = alteracao realizada e verificada
rem    2 = falha operacional
rem  Os chamadores comparam o codigo EXATO capturado em uma variavel.
rem  Nunca se usa "if errorlevel 1" para essas funcoes, porque 1 e' um
rem  resultado de sucesso.
rem =====================================================================


rem =====================================================================
rem  1. CONFIGURACAO
rem =====================================================================

set "SCRIPT_VERSION=5.1"
set "SCRIPT_FILE=%~f0"

rem  Preferencia do PDF: READER ou ACROBAT.
set "ADOBE_PREFERENCE=READER"

rem  ProgIDs proprios (fallback), criados apenas quando o instalador do
rem  aplicativo nao deixou um ProgID oficial utilizavel.
set "ZIP_PROGID=SevenZip.PerUser"
set "PDF_PROGID=AdobeReader.PerUser"

set "ZIP_EXTS=.zip .rar .7z .7zip"
set "PDF_EXTS=.pdf"
set "TODAS_EXTS=.zip .rar .7z .7zip .pdf"

set "LOG_MAX_BYTES=1048576"

rem  PCT1 guarda um "%1" literal, usado para montar comandos de abertura
rem  sem recorrer a expansao atrasada.
set "PCT1=%%1"

rem  Ferramentas do Windows sempre por caminho completo.
set "SYS32=%SystemRoot%\System32"
set "REG=%SYS32%\reg.exe"
set "FINDSTR=%SYS32%\findstr.exe"
set "WHEREEXE=%SYS32%\where.exe"
set "WHOAMI=%SYS32%\whoami.exe"
set "PSEXE=%SYS32%\WindowsPowerShell\v1.0\powershell.exe"

rem  Raizes de programas resolvidas fora de blocos, porque o nome
rem  ProgramFiles(x86) contem parenteses e quebraria "if defined".
set "PF=%ProgramFiles%"
set "PF86=%ProgramFiles(x86)%"
set "PFW=%ProgramW6432%"
if not exist "%PF%\" set "PF="
if not exist "%PF86%\" set "PF86="
if not exist "%PFW%\" set "PFW="

rem  Pastas e chaves de apoio.
set "LOGDIR=%LOCALAPPDATA%\DefaultAppsHelper"
set "LOGFILE=%LOGDIR%\status.log"
set "LOGPREV=%LOGDIR%\status.previous.log"
set "LOGTMP=%LOGDIR%\status.rotating.tmp"
set "LOCKFILE=%LOGDIR%\instance.lock"
set "WTFILE=%LOGDIR%\write.test"
set "PSOUT=%LOGDIR%\ps.out.tmp"

set "ROOTKEY=HKCU\Software\DefaultAppsHelper"
set "BACKUPKEY=HKCU\Software\DefaultAppsHelper\Backup"
set "BACKUPTMP=HKCU\Software\DefaultAppsHelper\BackupTemp"
set "STATEKEY=HKCU\Software\DefaultAppsHelper\State"
set "APPSKEY=HKCU\Software\DefaultAppsHelper\State\Apps"
set "SELFTESTKEY=HKCU\Software\DefaultAppsHelper\SelfTest"

rem  Contadores globais.
set "CNT_EXT=0"
set "CNT_CHANGED=0"
set "CNT_SAME=0"
set "CNT_RESTORED=0"
set "CNT_REMOVED=0"
set "CNT_PRESERVED=0"
set "CNT_CONFLICT=0"
set "CNT_WARN=0"
set "CNT_ERR=0"

rem  Estado da execucao.
set "SEVENZIP="
set "SEVENZIP_SRC="
set "SEVENZIP_VER="
set "SEVENZIP_SIG="
set "ADOBE="
set "ADOBE_EXE_NAME="
set "ADOBE_KIND="
set "ADOBE_FRIENDLY=Adobe Acrobat"
set "ADOBE_SRC="
set "ADOBE_VER="
set "ADOBE_SIG="
set "ZIP_PROGID_CREATED="
set "PDF_PROGID_CREATED="
set "PS_OK="
set "LOCK_HELD="
set "EXITCODE=0"
set "FATAL="


rem =====================================================================
rem  2. INICIALIZACAO E BLOQUEIO DE INSTANCIA
rem =====================================================================
rem  v5.1 (correcao 7): o bloqueio e' adquirido ANTES do teste de
rem  escrita, da rotacao do log, do cabecalho, do autoteste do HKCU e de
rem  qualquer leitura de sistema. Uma segunda instancia nao chega a tocar
rem  em write.test, no log ou no registro.
rem
rem  O bloqueio depende do IDENTIFICADOR de arquivo aberto (descritor 9),
rem  nao da existencia fisica do arquivo: o Windows fecha o identificador
rem  quando o processo termina, inclusive apos uma interrupcao, entao um
rem  arquivo residual nunca bloqueia execucoes futuras.

if not defined LOCALAPPDATA goto :FalhaSemLog
if not exist "%LOGDIR%\" md "%LOGDIR%" >nul 2>&1
if not exist "%LOGDIR%\" goto :FalhaSemLog

2>nul (
    9>"%LOCKFILE%" (
        set "LOCK_HELD=1"
        call :Run
    )
) || goto :InstanciaOcupada

goto :Encerrar


:InstanciaOcupada
rem  Nao rotaciona o log, nao cria write.test, nao toca no registro e
rem  nao remove o bloqueio alheio: apenas acrescenta uma linha.
set "EXITCODE=6"
call :LogW "Outra instancia deste script ja esta em execucao; nada foi verificado ou alterado."
call :LogS "Codigo de saida: 6"
call :LogS "Resultado final: recusado (instancia simultanea)"
endlocal & exit /b 6


:FalhaSemLog
rem  Sem %LOCALAPPDATA% ou sem a pasta de apoio nao ha onde registrar
rem  nada. Encerra em silencio com o codigo critico 3.
endlocal & exit /b 3


:Encerrar
if defined LOG_OK call :EscreverResumo
if defined LOCK_HELD if exist "%LOCKFILE%" del /q "%LOCKFILE%" >nul 2>&1
if defined LOG_OK call :LogI "Fim da execucao. Codigo de saida: %EXITCODE%"
if defined LOG_OK call :LogRaw "============================================================"
endlocal & exit /b %EXITCODE%


rem =====================================================================
rem  3. SEQUENCIA EXECUTADA SOB O BLOQUEIO
rem =====================================================================
rem  Sempre retorna 0: o operador "||" do bloco de bloqueio precisa
rem  distinguir "a redirecao falhou" de "o trabalho foi feito". O
rem  resultado real vai para EXITCODE e para os contadores.

:Run
call :TesteEscritaLog
if defined FATAL exit /b 0
call :RotacionarLog
call :EscreverCabecalho
call :ColetarIdentidade
call :ColetarSistema
if defined IS_SERVICE goto :RunContaServico
call :AutoTesteHKCU
if defined FATAL exit /b 0
if exist "%PSEXE%" set "PS_OK=1"
if not defined PS_OK call :LogW "PowerShell nativo ausente em %PSEXE%; versao, assinatura, expansao de REG_EXPAND_SZ e notificacao ao Explorer ficam indisponiveis."
call :Main
exit /b 0

:RunContaServico
call :LogE "Conta de servico detectada (%USER_ACCOUNT% / %USER_SID%)."
call :LogE "O HKCU desta conta NAO e' o do usuario interativo; nenhuma associacao seria visivel."
call :LogE "Execucao recusada antes de qualquer alteracao."
set "EXITCODE=5"
exit /b 0


rem ---------------------------------------------------------------------
rem  TESTE REAL DE ESCRITA (correcao 8)
rem ---------------------------------------------------------------------
rem  A simples existencia do arquivo nao prova nada: um write.test antigo
rem  produziria um falso positivo. Aqui o arquivo antigo e' removido, o
rem  conteudo gravado e' unico por execucao, o conteudo e' relido e
rem  comparado, e a remocao final tambem e' confirmada.

:TesteEscritaLog
set "WT_TOKEN=DAH-%RANDOM%-%RANDOM%-%RANDOM%"
if exist "%WTFILE%" del /q "%WTFILE%" >nul 2>&1
if exist "%WTFILE%" goto :TEL_Falha
2>nul >"%WTFILE%" echo %WT_TOKEN%
if not exist "%WTFILE%" goto :TEL_Falha
set "WT_READ="
for /f "usebackq delims=" %%A in ("%WTFILE%") do if not defined WT_READ set "WT_READ=%%A"
if not defined WT_READ goto :TEL_Falha
if not "%WT_READ%"=="%WT_TOKEN%" goto :TEL_Falha
del /q "%WTFILE%" >nul 2>&1
if exist "%WTFILE%" goto :TEL_Falha
set "LOG_OK=1"
exit /b 0
:TEL_Falha
if exist "%WTFILE%" del /q "%WTFILE%" >nul 2>&1
set "FATAL=1"
set "EXITCODE=3"
exit /b 0


rem ---------------------------------------------------------------------
rem  ROTACAO DO LOG (correcao 16)
rem ---------------------------------------------------------------------
rem  Executada sob o bloqueio. O log anterior so' e' descartado depois de
rem  se comprovar que o atual pode ser movido para uma etapa temporaria.
rem  Se algo falhar, o arquivo temporario volta a ser status.log e nada
rem  se perde; a falha vira um unico aviso e nao interrompe o trabalho.

:RotacionarLog
if not exist "%LOGFILE%" exit /b 0
set "LOGSIZE=0"
for %%F in ("%LOGFILE%") do set "LOGSIZE=%%~zF"
if not defined LOGSIZE exit /b 0
if %LOGSIZE% LSS %LOG_MAX_BYTES% exit /b 0
if exist "%LOGTMP%" del /q "%LOGTMP%" >nul 2>&1
move /y "%LOGFILE%" "%LOGTMP%" >nul 2>&1
set "RL_RC=%ERRORLEVEL%"
if not "%RL_RC%"=="0" goto :RL_NaoMoveu
if exist "%LOGPREV%" del /q "%LOGPREV%" >nul 2>&1
if exist "%LOGPREV%" goto :RL_Desfazer
move /y "%LOGTMP%" "%LOGPREV%" >nul 2>&1
set "RL_RC=%ERRORLEVEL%"
if not "%RL_RC%"=="0" goto :RL_Desfazer
set "ROTATED=1"
exit /b 0
:RL_Desfazer
move /y "%LOGTMP%" "%LOGFILE%" >nul 2>&1
set "ROTATE_WARN=1"
exit /b 0
:RL_NaoMoveu
set "ROTATE_WARN=1"
exit /b 0


:EscreverCabecalho
call :LogRaw "============================================================"
call :LogI "Inicio - %SCRIPT_FILE%"
call :LogI "Versao do script: %SCRIPT_VERSION%"
call :LogI "Data/hora local.: %DATE% %TIME%"
if defined ROTATED call :LogI "Log anterior rotacionado para status.previous.log."
if defined ROTATE_WARN call :LogW "Nao foi possivel rotacionar o log; os arquivos foram preservados e a execucao continua."
exit /b 0


rem ---------------------------------------------------------------------
rem  AUTOTESTE DO HKCU (correcao 15)
rem ---------------------------------------------------------------------
rem  Confirma criacao, gravacao, leitura do mesmo conteudo, exclusao e
rem  ausencia final. Nunca registra "criada e removida" sem comprovar a
rem  remocao.

:AutoTesteHKCU
set "ST_TOKEN=DAH-%RANDOM%-%RANDOM%"
"%REG%" add "%SELFTESTKEY%" /v Probe /t REG_SZ /d "%ST_TOKEN%" /f >nul 2>&1
set "ST_RC=%ERRORLEVEL%"
if not "%ST_RC%"=="0" goto :AT_FalhaCritica
call :RegReadChecked "%SELFTESTKEY%" "Probe" ""
set "ST_RC=%ERRORLEVEL%"
if not "%ST_RC%"=="0" goto :AT_FalhaCritica
set "ST_LIDO="
if defined RR_VALUE set "ST_LIDO=%RR_VALUE%"
if not "%ST_LIDO%"=="%ST_TOKEN%" goto :AT_FalhaCritica
"%REG%" delete "%SELFTESTKEY%" /f >nul 2>&1
set "ST_RC=%ERRORLEVEL%"
if not "%ST_RC%"=="0" goto :AT_FalhaLimpeza
"%REG%" query "%SELFTESTKEY%" >nul 2>&1
set "ST_RC=%ERRORLEVEL%"
if "%ST_RC%"=="0" goto :AT_FalhaLimpeza
call :LogOK "Autoteste do HKCU: chave criada, valor conferido, chave removida e ausencia confirmada."
exit /b 0
:AT_FalhaCritica
call :LogE "Autoteste do HKCU falhou na criacao ou na leitura da chave de teste."
call :LogE "Sem escrita confiavel em HKCU o script nao tem o que fazer."
set "FATAL=1"
set "EXITCODE=3"
exit /b 0
:AT_FalhaLimpeza
call :LogE "Autoteste do HKCU: criacao e leitura funcionaram, mas %SELFTESTKEY% NAO pode ser removida e continua no registro."
exit /b 0


rem =====================================================================
rem  4. FLUXO PRINCIPAL
rem =====================================================================
rem  v5.1 (correcao 1): a limpeza de registros obsoletos passa a ser
rem  executada SEMPRE - com um aplicativo ausente, com o outro ausente ou
rem  com os dois ausentes. O codigo 2 e' decidido apenas no resumo, ja
rem  com a limpeza concluida, e a notificacao ao Explorer acontece se a
rem  limpeza tiver alterado alguma coisa.

:Main
call :Detectar7Zip
call :DetectarAdobe
call :ValidarExecutaveis
call :LimparRegistrosObsoletos
call :RegistrarZip
call :RegistrarPdf
call :NotificarExplorer
exit /b 0


rem =====================================================================
rem  5. DETECCAO
rem =====================================================================
rem  Ordem de prioridade fixa; para no primeiro candidato valido.
rem  Consultas a HKLM sao SOMENTE LEITURA e nao exigem administrador.
rem  v5.1 (correcao 11): cada fonte tem a sua propria normalizacao.

:Detectar7Zip
if defined PF   call :T7File "%PF%\7-Zip\7zFM.exe"   "ProgramFiles"
if defined PFW  call :T7File "%PFW%\7-Zip\7zFM.exe"  "ProgramW6432"
if defined PF86 call :T7File "%PF86%\7-Zip\7zFM.exe" "ProgramFiles(x86)"
call :T7File "%LOCALAPPDATA%\Programs\7-Zip\7zFM.exe" "LOCALAPPDATA (instalacao por usuario)"
call :T7AppPath "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\7zFM.exe" ""        "App Paths (HKCU)"
call :T7AppPath "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\7zFM.exe" "/reg:64" "App Paths (HKLM 64 bits)"
call :T7AppPath "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\7zFM.exe" "/reg:32" "App Paths (HKLM 32 bits)"
call :T7Install "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\7-Zip" ""        "Uninstall InstallLocation (HKCU)"
call :T7Install "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\7-Zip" "/reg:64" "Uninstall InstallLocation (HKLM 64 bits)"
call :T7Install "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\7-Zip" "/reg:32" "Uninstall InstallLocation (HKLM 32 bits)"
call :T7Icon    "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\7-Zip" "/reg:64" "Uninstall DisplayIcon (HKLM 64 bits)"
call :T7Icon    "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\7-Zip" "/reg:32" "Uninstall DisplayIcon (HKLM 32 bits)"
call :T7Where
if defined SEVENZIP (
    call :LogOK "7-Zip encontrado."
    call :LogI  "7-Zip - caminho...: %SEVENZIP%"
    call :LogI  "7-Zip - origem....: %SEVENZIP_SRC%"
    call :LogI  "7-Zip - executavel: 7zFM.exe"
) else (
    call :LogW "7-Zip nao encontrado; .zip .rar .7z .7zip nao serao registrados."
)
exit /b 0

:T7File
if defined SEVENZIP exit /b 0
call :BuscarArquivo "%~1" "7zFM.exe"
call :Definir7Zip "%~2"
exit /b 0
:T7AppPath
if defined SEVENZIP exit /b 0
call :BuscarAppPath "%~1" "%~2" "7zFM.exe"
call :Definir7Zip "%~3"
exit /b 0
:T7Install
if defined SEVENZIP exit /b 0
call :BuscarInstallLocation "%~1" "%~2" "7zFM.exe"
call :Definir7Zip "%~3"
exit /b 0
:T7Icon
if defined SEVENZIP exit /b 0
call :BuscarDisplayIcon "%~1" "%~2" "7zFM.exe"
call :Definir7Zip "%~3"
exit /b 0
:T7Where
if defined SEVENZIP exit /b 0
call :BuscarWhere "7zFM.exe"
call :Definir7Zip "where.exe (PATH)"
exit /b 0
:Definir7Zip
if defined SEVENZIP exit /b 0
if not defined FOUND_PATH exit /b 0
set "SEVENZIP=%FOUND_PATH%"
set "SEVENZIP_SRC=%~1"
exit /b 0


:DetectarAdobe
if /i "%ADOBE_PREFERENCE%"=="ACROBAT" goto :DA_AcrobatPrimeiro
call :ProcurarReader
call :ProcurarAcrobat
goto :DA_Resultado
:DA_AcrobatPrimeiro
call :ProcurarAcrobat
call :ProcurarReader
:DA_Resultado
if /i "%ADOBE_KIND%"=="Reader" set "ADOBE_FRIENDLY=Adobe Acrobat Reader"
if defined ADOBE (
    call :LogOK "Adobe encontrado (%ADOBE_KIND%)."
    call :LogI  "Adobe - caminho...: %ADOBE%"
    call :LogI  "Adobe - origem....: %ADOBE_SRC%"
    call :LogI  "Adobe - executavel: %ADOBE_EXE_NAME%"
    call :LogI  "Adobe - preferencia configurada: %ADOBE_PREFERENCE%"
) else (
    call :LogW "Adobe Reader/Acrobat nao encontrado; .pdf nao sera registrado."
)
exit /b 0

:ProcurarReader
if defined ADOBE exit /b 0
if defined PF   call :TAFile "%PF%\Adobe\Acrobat Reader\Reader\AcroRd32.exe"      "AcroRd32.exe" "ProgramFiles"
if defined PF86 call :TAFile "%PF86%\Adobe\Acrobat Reader\Reader\AcroRd32.exe"    "AcroRd32.exe" "ProgramFiles(x86)"
if defined PFW  call :TAFile "%PFW%\Adobe\Acrobat Reader\Reader\AcroRd32.exe"     "AcroRd32.exe" "ProgramW6432"
if defined PF   call :TAFile "%PF%\Adobe\Acrobat Reader DC\Reader\AcroRd32.exe"   "AcroRd32.exe" "ProgramFiles (DC)"
if defined PF86 call :TAFile "%PF86%\Adobe\Acrobat Reader DC\Reader\AcroRd32.exe" "AcroRd32.exe" "ProgramFiles(x86) (DC)"
if defined PFW  call :TAFile "%PFW%\Adobe\Acrobat Reader DC\Reader\AcroRd32.exe"  "AcroRd32.exe" "ProgramW6432 (DC)"
call :TAFile "%LOCALAPPDATA%\Programs\Adobe\Acrobat Reader\Reader\AcroRd32.exe"   "AcroRd32.exe" "LOCALAPPDATA (instalacao por usuario)"
call :TAAppPath "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\AcroRd32.exe" ""        "AcroRd32.exe" "App Paths AcroRd32 (HKCU)"
call :TAAppPath "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\AcroRd32.exe" "/reg:64" "AcroRd32.exe" "App Paths AcroRd32 (HKLM 64 bits)"
call :TAAppPath "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\AcroRd32.exe" "/reg:32" "AcroRd32.exe" "App Paths AcroRd32 (HKLM 32 bits)"
call :TAProduto "HKLM\SOFTWARE\Adobe\Acrobat Reader" "/reg:64" "AcroRd32.exe" "Chave de produto Adobe (64 bits)"
call :TAProduto "HKLM\SOFTWARE\Adobe\Acrobat Reader" "/reg:32" "AcroRd32.exe" "Chave de produto Adobe (32 bits)"
call :TAWhere "AcroRd32.exe"
exit /b 0

:ProcurarAcrobat
if defined ADOBE exit /b 0
if defined PF   call :TAFile "%PF%\Adobe\Acrobat\Acrobat\Acrobat.exe"      "Acrobat.exe" "ProgramFiles"
if defined PF86 call :TAFile "%PF86%\Adobe\Acrobat\Acrobat\Acrobat.exe"    "Acrobat.exe" "ProgramFiles(x86)"
if defined PFW  call :TAFile "%PFW%\Adobe\Acrobat\Acrobat\Acrobat.exe"     "Acrobat.exe" "ProgramW6432"
if defined PF   call :TAFile "%PF%\Adobe\Acrobat DC\Acrobat\Acrobat.exe"   "Acrobat.exe" "ProgramFiles (DC)"
if defined PF86 call :TAFile "%PF86%\Adobe\Acrobat DC\Acrobat\Acrobat.exe" "Acrobat.exe" "ProgramFiles(x86) (DC)"
if defined PFW  call :TAFile "%PFW%\Adobe\Acrobat DC\Acrobat\Acrobat.exe"  "Acrobat.exe" "ProgramW6432 (DC)"
call :TAAppPath "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Acrobat.exe" ""        "Acrobat.exe" "App Paths Acrobat (HKCU)"
call :TAAppPath "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Acrobat.exe" "/reg:64" "Acrobat.exe" "App Paths Acrobat (HKLM 64 bits)"
call :TAAppPath "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Acrobat.exe" "/reg:32" "Acrobat.exe" "App Paths Acrobat (HKLM 32 bits)"
call :TAProduto "HKLM\SOFTWARE\Adobe\Adobe Acrobat" "/reg:64" "Acrobat.exe" "Chave de produto Adobe (64 bits)"
call :TAProduto "HKLM\SOFTWARE\Adobe\Adobe Acrobat" "/reg:32" "Acrobat.exe" "Chave de produto Adobe (32 bits)"
call :TAWhere "Acrobat.exe"
exit /b 0

:TAFile
if defined ADOBE exit /b 0
call :BuscarArquivo "%~1" "%~2"
call :DefinirAdobe "%~2" "%~3"
exit /b 0
:TAAppPath
if defined ADOBE exit /b 0
call :BuscarAppPath "%~1" "%~2" "%~3"
call :DefinirAdobe "%~3" "%~4"
exit /b 0
:TAProduto
rem  Fonte complementar: HKLM\SOFTWARE\Adobe\<produto>\<versao>\InstallPath
if defined ADOBE exit /b 0
for /f "delims=" %%K in ('"%REG%" query "%~1" %~2 2^>nul ^| "%FINDSTR%" /i /b /c:"HKEY_"') do call :TAProdutoSub "%%K" "%~2" "%~3" "%~4"
exit /b 0
:TAProdutoSub
if defined ADOBE exit /b 0
set "NORM_EXE=%~3"
call :RegReadChecked "%~1\InstallPath" "" "%~2"
set "TAP_RC=%ERRORLEVEL%"
if not "%TAP_RC%"=="0" exit /b 0
call :NormalizarInstallLocation
if not defined NORM_OUT exit /b 0
call :BuscarArquivo "%NORM_OUT%" "%~3"
call :DefinirAdobe "%~3" "%~4"
exit /b 0
:TAWhere
if defined ADOBE exit /b 0
call :BuscarWhere "%~1"
call :DefinirAdobe "%~1" "where.exe (PATH)"
exit /b 0
:DefinirAdobe
rem  %~1 = nome do executavel   %~2 = origem
if defined ADOBE exit /b 0
if not defined FOUND_PATH exit /b 0
set "DA_KIND="
if /i "%~1"=="AcroRd32.exe" set "DA_KIND=Reader"
if /i "%~1"=="Acrobat.exe" set "DA_KIND=Acrobat"
if not defined DA_KIND exit /b 0
set "ADOBE=%FOUND_PATH%"
set "ADOBE_EXE_NAME=%~1"
set "ADOBE_KIND=%DA_KIND%"
set "ADOBE_SRC=%~2"
exit /b 0


rem ---------------------------------------------------------------------
rem  PRIMITIVAS DE BUSCA (saida comum: FOUND_PATH)
rem ---------------------------------------------------------------------

:BuscarArquivo
rem  %~1 = caminho candidato   %~2 = nome esperado do executavel
set "FOUND_PATH="
if "%~1"=="" exit /b 1
call :ValidarExe "%~1" "%~2"
set "BF_RC=%ERRORLEVEL%"
if not "%BF_RC%"=="0" exit /b 1
set "FOUND_PATH=%~1"
exit /b 0

:BuscarAppPath
rem  %~1 = chave   %~2 = opcoes   %~3 = nome esperado
set "FOUND_PATH="
call :RegReadChecked "%~1" "" "%~2"
set "BA_RC=%ERRORLEVEL%"
if not "%BA_RC%"=="0" exit /b 1
call :NormalizarAppPath
if not defined NORM_OUT exit /b 1
call :BuscarArquivo "%NORM_OUT%" "%~3"
exit /b %ERRORLEVEL%

:BuscarInstallLocation
rem  %~1 = chave   %~2 = opcoes   %~3 = nome esperado
set "FOUND_PATH="
set "NORM_EXE=%~3"
call :RegReadChecked "%~1" "InstallLocation" "%~2"
set "BI_RC=%ERRORLEVEL%"
if not "%BI_RC%"=="0" exit /b 1
call :NormalizarInstallLocation
if not defined NORM_OUT exit /b 1
call :BuscarArquivo "%NORM_OUT%" "%~3"
exit /b %ERRORLEVEL%

:BuscarDisplayIcon
rem  %~1 = chave   %~2 = opcoes   %~3 = nome esperado
set "FOUND_PATH="
call :RegReadChecked "%~1" "DisplayIcon" "%~2"
set "BD_RC=%ERRORLEVEL%"
if not "%BD_RC%"=="0" exit /b 1
call :NormalizarDisplayIcon
if not defined NORM_OUT exit /b 1
call :BuscarArquivo "%NORM_OUT%" "%~3"
exit /b %ERRORLEVEL%

:BuscarWhere
rem  %~1 = nome do executavel
set "FOUND_PATH="
if not exist "%WHEREEXE%" exit /b 1
set "BW_PATH="
for /f "delims=" %%P in ('"%WHEREEXE%" %~1 2^>nul') do if not defined BW_PATH set "BW_PATH=%%P"
if not defined BW_PATH exit /b 1
set "NORM_TMP=%BW_PATH%"
call :TirarEspacosLaterais
if not defined NORM_TMP exit /b 1
call :BuscarArquivo "%NORM_TMP%" "%~1"
exit /b %ERRORLEVEL%


rem ---------------------------------------------------------------------
rem  NORMALIZADORES ESPECIFICOS POR FONTE (correcao 11)
rem ---------------------------------------------------------------------
rem  Entrada comum: RR_VALUE / RR_TYPE / RR_PIPE, preenchidos por
rem  :RegReadChecked. Saida comum: NORM_OUT (vazio quando rejeitado).

:NormalizarAppPath
rem  App Paths deve conter apenas o caminho de um executavel. Parametros
rem  anexados sao considerados inesperados e o candidato e' rejeitado.
set "NORM_OUT="
if not defined RR_VALUE exit /b 1
set "NORM_TMP=%RR_VALUE%"
call :TirarEspacosLaterais
call :ExpandirSeNecessario
if not defined NORM_TMP exit /b 1
call :ExigirExtensaoExe
set "NAP_RC=%ERRORLEVEL%"
if not "%NAP_RC%"=="0" exit /b 1
set "NORM_OUT=%NORM_TMP%"
exit /b 0

:NormalizarInstallLocation
rem  Espera um diretorio existente; o nome do executavel esperado vem em
rem  NORM_EXE e e' anexado apenas depois de confirmar o diretorio.
set "NORM_OUT="
if not defined RR_VALUE exit /b 1
if not defined NORM_EXE exit /b 1
set "NORM_TMP=%RR_VALUE%"
call :TirarEspacosLaterais
call :ExpandirSeNecessario
if not defined NORM_TMP exit /b 1
if "%NORM_TMP:~-1%"=="\" set "NORM_TMP=%NORM_TMP:~0,-1%"
if not defined NORM_TMP exit /b 1
if not exist "%NORM_TMP%\" exit /b 1
set "NORM_OUT=%NORM_TMP%\%NORM_EXE%"
exit /b 0

:NormalizarDisplayIcon
rem  Aceita "caminho,indice" com indice numerico opcionalmente negativo.
rem  Corta somente o indice final; nunca corta na primeira virgula, para
rem  nao destruir caminhos como C:\Foo, Inc\app.exe.
set "NORM_OUT="
if not defined RR_VALUE exit /b 1
set "NORM_TMP=%RR_VALUE%"
call :TirarEspacosLaterais
call :ExpandirSeNecessario
if not defined NORM_TMP exit /b 1
call :TirarIndiceIcone
call :TirarEspacosLaterais
if not defined NORM_TMP exit /b 1
call :ExigirExtensaoExe
set "NDI_RC=%ERRORLEVEL%"
if not "%NDI_RC%"=="0" exit /b 1
set "NORM_OUT=%NORM_TMP%"
exit /b 0

:NormalizarComandoAbrir
rem  Extrai o executavel de um shell\open\command.
rem  Com aspas: usa o primeiro trecho entre aspas.
rem  Sem aspas: so' aceita quando a linha inteira e' um caminho .exe, ou
rem  seja, quando nao ha ambiguidade entre caminho e parametros.
set "NORM_OUT="
if not defined RR_PIPE exit /b 1
set "NCA_HEAD="
for /f "tokens=1 delims=|" %%A in ("%RR_PIPE%") do set "NCA_HEAD=%%A"
if not defined NCA_HEAD exit /b 1
set "NORM_TMP=%NCA_HEAD%"
call :TirarEspacosLaterais
call :ExpandirSeNecessario
if not defined NORM_TMP exit /b 1
call :ExigirExtensaoExe
set "NCA_RC=%ERRORLEVEL%"
if not "%NCA_RC%"=="0" exit /b 1
set "NORM_OUT=%NORM_TMP%"
exit /b 0


rem ---------------------------------------------------------------------
rem  AUXILIARES DE NORMALIZACAO
rem ---------------------------------------------------------------------

:TirarEspacosLaterais
if not defined NORM_TMP exit /b 0
if "%NORM_TMP:~0,1%"==" " set "NORM_TMP=%NORM_TMP:~1%"
if not defined NORM_TMP exit /b 0
if "%NORM_TMP:~-1%"==" " set "NORM_TMP=%NORM_TMP:~0,-1%"
if not defined NORM_TMP exit /b 0
if "%NORM_TMP:~0,1%"==" " goto :TirarEspacosLaterais
if "%NORM_TMP:~-1%"==" " goto :TirarEspacosLaterais
exit /b 0

:ExigirExtensaoExe
rem  Aceita apenas quando a extensao final e' exatamente .exe. Um valor
rem  com parametros anexados produz algo como ".exe /p" e e' rejeitado.
set "NORM_X="
if not defined NORM_TMP exit /b 1
for %%F in ("%NORM_TMP%") do set "NORM_X=%%~xF"
if /i "%NORM_X%"==".exe" exit /b 0
exit /b 1

:TirarIndiceIcone
set "TII_ORIG=%NORM_TMP%"
set "TII_N=0"
:TII_Digitos
if not defined NORM_TMP goto :TII_Restaura
set "TII_C=%NORM_TMP:~-1%"
set "TII_ISNUM="
for %%D in (0 1 2 3 4 5 6 7 8 9) do if "%TII_C%"=="%%D" set "TII_ISNUM=1"
if not defined TII_ISNUM goto :TII_Sinal
set "NORM_TMP=%NORM_TMP:~0,-1%"
set /a TII_N+=1
goto :TII_Digitos
:TII_Sinal
if "%TII_N%"=="0" goto :TII_Restaura
if not defined NORM_TMP goto :TII_Restaura
set "TII_C=%NORM_TMP:~-1%"
if "%TII_C%"=="-" set "NORM_TMP=%NORM_TMP:~0,-1%"
if not defined NORM_TMP goto :TII_Restaura
set "TII_C=%NORM_TMP:~-1%"
if not "%TII_C%"=="," goto :TII_Restaura
set "NORM_TMP=%NORM_TMP:~0,-1%"
exit /b 0
:TII_Restaura
set "NORM_TMP=%TII_ORIG%"
exit /b 0

:ExpandirSeNecessario
rem  REG_SZ nunca sofre expansao adicional. REG_EXPAND_SZ e' expandido
rem  somente pelo caminho seguro descrito em :ExpandirEnv.
if not defined RR_TYPE exit /b 0
if /i not "%RR_TYPE%"=="REG_EXPAND_SZ" exit /b 0
set "EXP_IN=%NORM_TMP%"
call :ExpandirEnv
set "ESN_RC=%ERRORLEVEL%"
if not "%ESN_RC%"=="0" goto :ESN_Falhou
set "NORM_TMP=%EXP_OUT%"
exit /b 0
:ESN_Falhou
set "NORM_TMP="
exit /b 1

:ExpandirEnv
rem  correcao 12: nada de "call set", que reinterpreta dados do registro
rem  como codigo. O conteudo vai para uma variavel de ambiente temporaria
rem  e o PowerShell nativo apenas a expande; o valor nunca e' inserido no
rem  texto do comando. Sem PowerShell, o candidato e' descartado.
set "EXP_OUT="
if not defined EXP_IN exit /b 1
if not defined PS_OK goto :EE_SemPowerShell
set "DAH_EXPAND=%EXP_IN%"
if exist "%PSOUT%" del /q "%PSOUT%" >nul 2>&1
"%PSEXE%" -NoLogo -NoProfile -NonInteractive -Command "[Console]::Out.WriteLine([Environment]::ExpandEnvironmentVariables($env:DAH_EXPAND))" >"%PSOUT%" 2>nul
set "EE_RC=%ERRORLEVEL%"
set "DAH_EXPAND="
if not "%EE_RC%"=="0" goto :EE_Falhou
if not exist "%PSOUT%" goto :EE_Falhou
for /f "usebackq delims=" %%R in ("%PSOUT%") do if not defined EXP_OUT set "EXP_OUT=%%R"
del /q "%PSOUT%" >nul 2>&1
if not defined EXP_OUT exit /b 1
exit /b 0
:EE_Falhou
if exist "%PSOUT%" del /q "%PSOUT%" >nul 2>&1
set "DAH_EXPAND="
exit /b 1
:EE_SemPowerShell
if not defined EXPAND_WARNED call :LogW "Valor REG_EXPAND_SZ descartado: sem PowerShell nativo nao ha expansao segura de variaveis de ambiente."
set "EXPAND_WARNED=1"
exit /b 1

:ValidarExe
rem  %~1 = caminho   %~2 = nome esperado
rem  Rejeita vazio, caminho relativo, diretorio, arquivo inexistente e
rem  nome final diferente do esperado.
if "%~1"=="" exit /b 1
call :EhCaminhoAbsoluto "%~1"
set "VE_RC=%ERRORLEVEL%"
if not "%VE_RC%"=="0" exit /b 1
if exist "%~1\" exit /b 1
if not exist "%~1" exit /b 1
if /i not "%~nx1"=="%~2" exit /b 1
exit /b 0

:EhCaminhoAbsoluto
set "ECA=%~1"
if "%ECA:~0,2%"=="\\" exit /b 0
if not "%ECA:~1,1%"==":" exit /b 1
if not "%ECA:~2,1%"=="\" exit /b 1
exit /b 0


rem =====================================================================
rem  6. FUNCOES CENTRAIS DE REGISTRO (correcao 6)
rem =====================================================================
rem  Nenhuma operacao persistente do script acontece fora daqui.
rem  Convencao de retorno: 0 = nada a fazer, 1 = alterado e verificado,
rem  2 = falha. O codigo e' capturado imediatamente pelo chamador e
rem  comparado de forma exata (correcao 5 e 17).
rem
rem  A variavel REG_INTERNO, quando definida antes da chamada, marca uma
rem  gravacao de contabilidade propria (backup e estado). Essas escritas
rem  continuam verificadas, mas nao contam como alteracao de associacao
rem  e nao disparam a notificacao ao Explorer (correcao 10).

rem ---------------------------------------------------------------------
rem  LEITURA VERIFICADA
rem ---------------------------------------------------------------------
rem  %~1 = chave   %~2 = nome ("" = valor padrao)   %~3 = opcoes extras
rem  Saidas: RR_FOUND, RR_TYPE, RR_EMPTY e tres formas do dado, todas
rem  sem aspas, para que o interpretador do CMD nunca perca o estado de
rem  citacao: RR_VALUE (aspas removidas), RR_CMP (aspas viram ') e
rem  RR_PIPE (aspas viram |).
rem  Retorno: 0 = existe, 1 = nao existe.

:RegReadChecked
set "RR_FOUND="
set "RR_TYPE="
set "RR_VALUE="
set "RR_CMP="
set "RR_PIPE="
set "RR_EMPTY="
set "RR_LINE="
set "RR_PADRAO="
if "%~2"=="" goto :RRC_Padrao
for /f "delims=" %%L in ('"%REG%" query "%~1" /v "%~2" %~3 2^>nul ^| "%FINDSTR%" /i /c:"    %~2    " ^| "%FINDSTR%" /i /c:"REG_SZ" /c:"REG_EXPAND_SZ"') do set "RR_LINE=%%L"
goto :RRC_Analisa
:RRC_Padrao
set "RR_PADRAO=1"
for /f "delims=" %%L in ('"%REG%" query "%~1" /ve %~3 2^>nul ^| "%FINDSTR%" /i /c:"REG_SZ" /c:"REG_EXPAND_SZ"') do set "RR_LINE=%%L"
:RRC_Analisa
if not defined RR_LINE exit /b 1
set "RR_N=%RR_LINE:"=%"
set "RR_Q=%RR_LINE:"='%"
set "RR_P=%RR_LINE:"=|%"
set "RR_T=%RR_N:*REG_EXPAND_SZ    =%"
set "EQ_A="
set "EQ_B="
if defined RR_T set "EQ_A=%RR_T%"
if defined RR_N set "EQ_B=%RR_N%"
call :CompararTexto
set "RR_RC=%ERRORLEVEL%"
if "%RR_RC%"=="1" goto :RRC_Expand
set "RR_TYPE=REG_SZ"
set "RR_VALUE=%RR_N:*REG_SZ    =%"
set "RR_CMP=%RR_Q:*REG_SZ    =%"
set "RR_PIPE=%RR_P:*REG_SZ    =%"
goto :RRC_Final
:RRC_Expand
set "RR_TYPE=REG_EXPAND_SZ"
set "RR_VALUE=%RR_N:*REG_EXPAND_SZ    =%"
set "RR_CMP=%RR_Q:*REG_EXPAND_SZ    =%"
set "RR_PIPE=%RR_P:*REG_EXPAND_SZ    =%"
:RRC_Final
rem  Se o separador de quatro espacos nao foi encontrado, o recorte
rem  devolveria a linha inteira. Nesse caso o dado e' tratado como vazio,
rem  que e' exatamente o que o reg.exe representa nessa situacao.
set "EQ_A="
set "EQ_B="
if defined RR_VALUE set "EQ_A=%RR_VALUE%"
if defined RR_N set "EQ_B=%RR_N%"
call :CompararTexto
set "RR_RC=%ERRORLEVEL%"
if "%RR_RC%"=="0" set "RR_VALUE="
if "%RR_RC%"=="0" set "RR_CMP="
if "%RR_RC%"=="0" set "RR_PIPE="
set "RR_FOUND=1"
if not defined RR_VALUE set "RR_EMPTY=1"
rem  Chave sem valor padrao: o reg.exe imprime um texto entre parenteses
rem  traduzido conforme o idioma ("(value not set)", "(valor nao
rem  definido)"). Como nenhum ProgID real comeca com "(", esse caso e'
rem  tratado como valor inexistente, independentemente do idioma.
if not defined RR_PADRAO exit /b 0
if not defined RR_VALUE exit /b 0
if not "%RR_VALUE:~0,1%"=="(" exit /b 0
set "RR_FOUND="
set "RR_TYPE="
set "RR_VALUE="
set "RR_CMP="
set "RR_PIPE="
set "RR_EMPTY="
exit /b 1


:CompararTexto
rem  Compara EQ_A com EQ_B sem diferenciar maiusculas de minusculas.
rem  Ambos chegam sem aspas. Retorno: 0 = iguais, 1 = diferentes.
set "EQ_NA=#"
set "EQ_NB=#"
if defined EQ_A set "EQ_NA=#%EQ_A%"
if defined EQ_B set "EQ_NB=#%EQ_B%"
if /i "%EQ_NA%"=="%EQ_NB%" exit /b 0
exit /b 1


rem ---------------------------------------------------------------------
rem  COMPARACAO VERIFICADA CONTRA O REGISTRO
rem ---------------------------------------------------------------------
rem  Entradas: RCC_KEY, RCC_NAME, RCC_TYPE, RCC_CMP, RCC_MODE.
rem  RCC_MODE=PRESENCE compara apenas a existencia do valor.
rem  Retorno: 0 = confere tipo e conteudo, 1 = difere, 2 = ausente.

:RegCompareChecked
if /i "%RCC_MODE%"=="PRESENCE" goto :RCC_Presenca
call :RegReadChecked "%RCC_KEY%" "%RCC_NAME%" ""
set "RC_RC=%ERRORLEVEL%"
if not "%RC_RC%"=="0" exit /b 2
if /i not "%RR_TYPE%"=="%RCC_TYPE%" exit /b 1
set "EQ_A="
set "EQ_B="
if defined RR_CMP set "EQ_A=%RR_CMP%"
if defined RCC_CMP set "EQ_B=%RCC_CMP%"
call :CompararTexto
exit /b %ERRORLEVEL%

:RCC_Presenca
call :RegValorExiste "%RCC_KEY%" "%RCC_NAME%"
set "RC_RC=%ERRORLEVEL%"
if "%RC_RC%"=="0" exit /b 0
exit /b 2


:RegValorExiste
rem  %~1 = chave   %~2 = nome. Existencia INDEPENDENTE DO TIPO.
rem  Necessario porque o Explorer cria as entradas de OpenWithProgids com
rem  o tipo REG_NONE: uma leitura restrita a REG_SZ/REG_EXPAND_SZ diria
rem  que o valor nao existe, o script o reescreveria como REG_SZ e
rem  passaria a se considerar dono de um registro alheio.
rem  Retorno: 0 = existe, 1 = nao existe.
if "%~2"=="" goto :RVE_Padrao
rem  O nome tambem e' conferido na saida (quatro espacos de cada lado, o
rem  separador do reg.exe), para que um valor de nome parecido nunca seja
rem  confundido com o procurado.
"%REG%" query "%~1" /v "%~2" 2>nul | "%FINDSTR%" /i /c:"    %~2    " >nul 2>&1
exit /b %ERRORLEVEL%
:RVE_Padrao
call :RegReadChecked "%~1" "" ""
exit /b %ERRORLEVEL%


rem ---------------------------------------------------------------------
rem  GRAVACAO VERIFICADA
rem ---------------------------------------------------------------------
rem  %~1 = chave   %~2 = nome ("" = valor padrao)   %~3 = tipo
rem  Modo em RAC_MODE:
rem    PLAIN     -> dado literal em RAC_DATA (sem aspas)
rem    PRESENCE  -> valor de presenca; basta existir (OpenWithProgids)
rem    EMPTYDATA -> valor vazio, com o tipo conferido
rem    COMMAND   -> monta  "<RAC_EXE>" "%1"
rem    ICON      -> monta  "<RAC_EXE>",0
rem  O dado com aspas nao viaja como argumento: comandos como
rem  "<exe>" "%1" quebrariam a analise da linha.
rem  Retorno: 0 = ja correto, 1 = gravado e verificado, 2 = falha.

:RegAddChecked
set "RAC_INT=%REG_INTERNO%"
set "REG_INTERNO="
set "RAC_VERBO=Gravado"
if defined RAC_ACAO set "RAC_VERBO=%RAC_ACAO%"
set "RAC_ACAO="
set "RAC_KEY=%~1"
set "RAC_NAME=%~2"
set "RAC_TYPE=%~3"
set "RAC_DESC=%~1 :: (padrao)"
if not "%~2"=="" set "RAC_DESC=%~1 :: %~2"
if not defined RAC_MODE goto :RAC_ErroParametro
if not defined RAC_TYPE goto :RAC_ErroParametro
if /i "%RAC_MODE%"=="PLAIN" if not defined RAC_DATA goto :RAC_ErroParametro
if /i "%RAC_MODE%"=="COMMAND" if not defined RAC_EXE goto :RAC_ErroParametro
if /i "%RAC_MODE%"=="ICON" if not defined RAC_EXE goto :RAC_ErroParametro
if /i "%RAC_MODE%"=="ICON" if not "%RAC_NAME%"=="" goto :RAC_ErroParametro
rem  O dado viaja por uma variavel de FOR e o eol padrao do for /f e' ";".
rem  Um dado que comece com ";" seria descartado silenciosamente, entao a
rem  chamada e' recusada com mensagem clara em vez de falhar por engano.
if /i "%RAC_MODE%"=="PLAIN" if "%RAC_DATA:~0,1%"==";" goto :RAC_ErroDado
call :CalcularCmpEsperado
set "RAC_CMP="
if defined CE_CMP set "RAC_CMP=%CE_CMP%"

set "RCC_KEY=%RAC_KEY%"
set "RCC_NAME=%RAC_NAME%"
set "RCC_TYPE=%RAC_TYPE%"
set "RCC_MODE="
if /i "%RAC_MODE%"=="PRESENCE" set "RCC_MODE=PRESENCE"
set "RCC_CMP="
if defined RAC_CMP set "RCC_CMP=%RAC_CMP%"
call :RegCompareChecked
set "RAC_RC=%ERRORLEVEL%"
if "%RAC_RC%"=="0" goto :RAC_JaCorreto

rem  A substituicao das variaveis do FOR ocorre depois da analise da
rem  linha pelo CMD; por isso caminhos com espacos, "&", "(" ou ")"
rem  chegam intactos ao reg.exe sem expansao atrasada.
if /i "%RAC_MODE%"=="COMMAND" goto :RAC_GComando
if /i "%RAC_MODE%"=="ICON" goto :RAC_GIcone
if /i "%RAC_MODE%"=="PLAIN" goto :RAC_GPlain
if "%RAC_NAME%"=="" goto :RAC_GVazioPadrao
"%REG%" add "%RAC_KEY%" /v "%RAC_NAME%" /t %RAC_TYPE% /f >nul 2>&1
set "RAC_RC=%ERRORLEVEL%"
goto :RAC_Verificar
:RAC_GVazioPadrao
"%REG%" add "%RAC_KEY%" /ve /t %RAC_TYPE% /f >nul 2>&1
set "RAC_RC=%ERRORLEVEL%"
goto :RAC_Verificar
:RAC_GPlain
if "%RAC_NAME%"=="" goto :RAC_GPlainPadrao
for /f "delims=" %%D in ("%RAC_DATA%") do "%REG%" add "%RAC_KEY%" /v "%RAC_NAME%" /t %RAC_TYPE% /d "%%D" /f >nul 2>&1
set "RAC_RC=%ERRORLEVEL%"
goto :RAC_Verificar
:RAC_GPlainPadrao
for /f "delims=" %%D in ("%RAC_DATA%") do "%REG%" add "%RAC_KEY%" /ve /t %RAC_TYPE% /d "%%D" /f >nul 2>&1
set "RAC_RC=%ERRORLEVEL%"
goto :RAC_Verificar
:RAC_GComando
if "%RAC_NAME%"=="" goto :RAC_GComandoPadrao
for /f "tokens=1,2 delims=|" %%D in ("%RAC_EXE%|%PCT1%") do "%REG%" add "%RAC_KEY%" /v "%RAC_NAME%" /t %RAC_TYPE% /d "\"%%D\" \"%%E\"" /f >nul 2>&1
set "RAC_RC=%ERRORLEVEL%"
goto :RAC_Verificar
:RAC_GComandoPadrao
for /f "tokens=1,2 delims=|" %%D in ("%RAC_EXE%|%PCT1%") do "%REG%" add "%RAC_KEY%" /ve /t %RAC_TYPE% /d "\"%%D\" \"%%E\"" /f >nul 2>&1
set "RAC_RC=%ERRORLEVEL%"
goto :RAC_Verificar
:RAC_GIcone
for /f "delims=" %%D in ("%RAC_EXE%") do "%REG%" add "%RAC_KEY%" /ve /t %RAC_TYPE% /d "\"%%D\",0" /f >nul 2>&1
set "RAC_RC=%ERRORLEVEL%"

:RAC_Verificar
if not "%RAC_RC%"=="0" goto :RAC_ErroGravacao
call :RegCompareChecked
set "RAC_RC=%ERRORLEVEL%"
if not "%RAC_RC%"=="0" goto :RAC_ErroVerificacao
if defined RAC_INT exit /b 1
set /a CNT_CHANGED+=1
call :LogOK "%RAC_VERBO% e verificado: %RAC_DESC%"
exit /b 1

:RAC_JaCorreto
if defined RAC_INT exit /b 0
set /a CNT_SAME+=1
call :LogI "Ja correto: %RAC_DESC%"
exit /b 0

:RAC_ErroGravacao
call :LogE "Falha ao executar reg add em: %RAC_DESC%"
exit /b 2
:RAC_ErroVerificacao
call :LogE "Gravacao NAO confirmada na releitura (tipo ou conteudo divergente): %RAC_DESC%"
exit /b 2
:RAC_ErroParametro
call :LogE "Chamada interna invalida (modo '%RAC_MODE%' com parametros incompativeis) em: %RAC_DESC%"
exit /b 2
:RAC_ErroDado
call :LogE "Dado nao suportado (comeca com ';') e por isso nao foi gravado em: %RAC_DESC%"
exit /b 2


rem ---------------------------------------------------------------------
rem  EXCLUSAO VERIFICADA DE VALOR
rem ---------------------------------------------------------------------
rem  %~1 = chave   %~2 = nome ("" = valor padrao)
rem  Retorno: 0 = ja ausente, 1 = removido e verificado, 2 = falha.

:RegDeleteValueChecked
set "RDV_INT=%REG_INTERNO%"
set "REG_INTERNO="
set "RDV_KEY=%~1"
set "RDV_NAME=%~2"
set "RDV_DESC=%~1 :: (padrao)"
if not "%~2"=="" set "RDV_DESC=%~1 :: %~2"
call :RegValorExiste "%RDV_KEY%" "%RDV_NAME%"
set "RDV_RC=%ERRORLEVEL%"
if not "%RDV_RC%"=="0" goto :RDV_JaAusente
if "%RDV_NAME%"=="" goto :RDV_DelPadrao
"%REG%" delete "%RDV_KEY%" /v "%RDV_NAME%" /f >nul 2>&1
set "RDV_RC=%ERRORLEVEL%"
goto :RDV_Conferir
:RDV_DelPadrao
"%REG%" delete "%RDV_KEY%" /ve /f >nul 2>&1
set "RDV_RC=%ERRORLEVEL%"
:RDV_Conferir
if not "%RDV_RC%"=="0" goto :RDV_Erro
call :RegValorExiste "%RDV_KEY%" "%RDV_NAME%"
set "RDV_RC=%ERRORLEVEL%"
if "%RDV_RC%"=="0" goto :RDV_Erro
if defined RDV_INT exit /b 1
set /a CNT_CHANGED+=1
set /a CNT_REMOVED+=1
call :LogOK "Removido e verificado: %RDV_DESC%"
exit /b 1
:RDV_JaAusente
if defined RDV_INT exit /b 0
call :LogI "Nada a remover, o valor ja estava ausente: %RDV_DESC%"
exit /b 0
:RDV_Erro
call :LogE "Falha ao remover: %RDV_DESC%"
exit /b 2


rem ---------------------------------------------------------------------
rem  EXCLUSAO VERIFICADA DE CHAVE
rem ---------------------------------------------------------------------
rem  %~1 = chave
rem  Retorno: 0 = ja ausente, 1 = removida e verificada, 2 = falha.

:RegDeleteKeyChecked
set "RDK_INT=%REG_INTERNO%"
set "REG_INTERNO="
"%REG%" query "%~1" >nul 2>&1
set "RDK_RC=%ERRORLEVEL%"
if not "%RDK_RC%"=="0" goto :RDK_JaAusente
"%REG%" delete "%~1" /f >nul 2>&1
set "RDK_RC=%ERRORLEVEL%"
if not "%RDK_RC%"=="0" goto :RDK_Erro
"%REG%" query "%~1" >nul 2>&1
set "RDK_RC=%ERRORLEVEL%"
if "%RDK_RC%"=="0" goto :RDK_Erro
if defined RDK_INT exit /b 1
set /a CNT_CHANGED+=1
set /a CNT_REMOVED+=1
call :LogOK "Chave removida e verificada: %~1"
exit /b 1
:RDK_JaAusente
if defined RDK_INT exit /b 0
call :LogI "Nada a remover, a chave ja estava ausente: %~1"
exit /b 0
:RDK_Erro
call :LogE "Falha ao remover a chave: %~1"
exit /b 2


rem =====================================================================
rem  7. BACKUP TRANSACIONAL (correcao 3)
rem =====================================================================
rem  O backup e' obrigatorio: sem backup completo e verificado a extensao
rem  NAO e' alterada. A simples existencia de HadValue nunca e' aceita
rem  como prova; so' BackupComplete=1, gravado por ultimo, torna o
rem  backup valido.
rem
rem  Fluxo: monta o conjunto completo em uma chave temporaria, confere
rem  cada campo na releitura, repete o conjunto na chave definitiva,
rem  grava BackupComplete=1 e so' entao descarta a temporaria. Qualquer
rem  falha remove apenas a chave temporaria.
rem
rem  Observacao de fidelidade: o dado e' guardado sem aspas, forma em que
rem  o reg.exe o devolve com seguranca. ProgIDs nao usam aspas, entao a
rem  restauracao e' fiel para todos os valores tratados aqui.

:GarantirBackup
rem  %~1 = extensao. Retorno: 0 = backup completo disponivel, 2 = falha.
set "GB_EXT=%~1"
set "GB_FINAL=%BACKUPKEY%\%GB_EXT%"
set "GB_TMP=%BACKUPTMP%\%GB_EXT%"

call :RegReadChecked "%GB_FINAL%" "BackupComplete" ""
set "GB_RC=%ERRORLEVEL%"
if not "%GB_RC%"=="0" goto :GB_Avaliar
if "%RR_VALUE%"=="1" goto :GB_JaCompleto

:GB_Avaliar
call :RegReadChecked "%GB_FINAL%" "HadValue" ""
set "GB_RC=%ERRORLEVEL%"
if not "%GB_RC%"=="0" goto :GB_Construir
call :LogW "%GB_EXT%: existe um backup anterior INCOMPLETO; ele nao sera considerado valido."
call :LerEstado "%GB_EXT%"
set "GB_RC=%ERRORLEVEL%"
if "%GB_RC%"=="0" goto :GB_NaoRecriavel

:GB_Construir
set "REG_INTERNO=1"
call :RegDeleteKeyChecked "%GB_TMP%"
set "GB_RC=%ERRORLEVEL%"
if "%GB_RC%"=="2" goto :GB_Falha

call :RegReadChecked "HKCU\Software\Classes\%GB_EXT%" "" ""
set "GB_RC=%ERRORLEVEL%"
set "GB_HAD=0"
set "GB_TYPE=none"
set "GB_EMPTY=0"
set "GB_DATA="
if not "%GB_RC%"=="0" goto :GB_Gravar
set "GB_HAD=1"
set "GB_TYPE=%RR_TYPE%"
if defined RR_EMPTY set "GB_EMPTY=1"
if defined RR_VALUE set "GB_DATA=%RR_VALUE%"

:GB_Gravar
call :GravarConjuntoBackup "%GB_TMP%"
set "GB_RC=%ERRORLEVEL%"
if not "%GB_RC%"=="0" goto :GB_Falha
call :GravarConjuntoBackup "%GB_FINAL%"
set "GB_RC=%ERRORLEVEL%"
if not "%GB_RC%"=="0" goto :GB_Falha
set "REG_INTERNO=1"
set "RAC_MODE=PLAIN"
set "RAC_DATA=1"
call :RegAddChecked "%GB_FINAL%" "BackupComplete" "REG_SZ"
set "GB_RC=%ERRORLEVEL%"
if "%GB_RC%"=="2" goto :GB_Falha
set "REG_INTERNO=1"
call :RegDeleteKeyChecked "%GB_TMP%"
if "%GB_HAD%"=="1" call :LogI "%GB_EXT%: backup completo criado e verificado. Valor anterior (%GB_TYPE%): %GB_DATA%"
if "%GB_HAD%"=="0" call :LogI "%GB_EXT%: backup completo criado e verificado. A extensao NAO possuia associacao comum em HKCU."
exit /b 0

:GB_JaCompleto
call :LogI "%GB_EXT%: backup completo ja existente; preservado sem alteracao."
exit /b 0

:GB_NaoRecriavel
call :LogE "%GB_EXT%: o backup esta incompleto e o script ja havia alterado esta extensao; o valor original nao pode ser reconstruido com seguranca."
call :LogE "%GB_EXT%: nenhuma alteracao sera feita nesta extensao."
exit /b 2

:GB_Falha
set "REG_INTERNO=1"
call :RegDeleteKeyChecked "%GB_TMP%"
call :LogE "%GB_EXT%: falha ao criar o backup transacional; a extensao NAO sera alterada."
exit /b 2


:GravarConjuntoBackup
rem  %~1 = chave de destino. Retorno: 0 = tudo gravado e verificado, 2 = falha.
set "GCB_KEY=%~1"
set "GC_DATA=%GB_EXT%"
call :GravarCampo "%GCB_KEY%" "Extension"
set "GCB_RC=%ERRORLEVEL%"
if "%GCB_RC%"=="2" exit /b 2
set "GC_DATA=%GB_HAD%"
call :GravarCampo "%GCB_KEY%" "HadValue"
set "GCB_RC=%ERRORLEVEL%"
if "%GCB_RC%"=="2" exit /b 2
set "GC_DATA=%GB_TYPE%"
call :GravarCampo "%GCB_KEY%" "PreviousType"
set "GCB_RC=%ERRORLEVEL%"
if "%GCB_RC%"=="2" exit /b 2
set "GC_DATA=%GB_EMPTY%"
call :GravarCampo "%GCB_KEY%" "PreviousEmpty"
set "GCB_RC=%ERRORLEVEL%"
if "%GCB_RC%"=="2" exit /b 2
set "GC_DATA="
if defined GB_DATA set "GC_DATA=%GB_DATA%"
call :GravarCampo "%GCB_KEY%" "PreviousData"
set "GCB_RC=%ERRORLEVEL%"
if "%GCB_RC%"=="2" exit /b 2
set "GC_DATA=%DATE%"
call :GravarCampo "%GCB_KEY%" "BackupDate"
set "GCB_RC=%ERRORLEVEL%"
if "%GCB_RC%"=="2" exit /b 2
set "GC_DATA=%TIME%"
call :GravarCampo "%GCB_KEY%" "BackupTime"
set "GCB_RC=%ERRORLEVEL%"
if "%GCB_RC%"=="2" exit /b 2
set "GC_DATA=%SCRIPT_VERSION%"
call :GravarCampo "%GCB_KEY%" "ScriptVersion"
set "GCB_RC=%ERRORLEVEL%"
if "%GCB_RC%"=="2" exit /b 2
exit /b 0


:GravarCampo
rem  %~1 = chave   %~2 = nome ; dado em GC_DATA (pode estar vazio).
rem  Sempre passa pela funcao verificada, nunca por reg add direto.
set "REG_INTERNO=1"
set "RAC_MODE=EMPTYDATA"
set "RAC_DATA="
if defined GC_DATA set "RAC_MODE=PLAIN"
if defined GC_DATA set "RAC_DATA=%GC_DATA%"
call :RegAddChecked "%~1" "%~2" "REG_SZ"
set "GCP_RC=%ERRORLEVEL%"
set "GC_DATA="
exit /b %GCP_RC%


:LerBackup
rem  %~1 = extensao. Saidas: BK_HAD, BK_TYPE, BK_EMPTY, BK_DATA.
rem  Retorno: 0 = backup completo e utilizavel, 1 = ausente ou incompleto.
set "BK_HAD="
set "BK_TYPE="
set "BK_EMPTY="
set "BK_DATA="
set "LB_KEY=%BACKUPKEY%\%~1"
call :RegReadChecked "%LB_KEY%" "BackupComplete" ""
set "LB_RC=%ERRORLEVEL%"
if not "%LB_RC%"=="0" exit /b 1
if not "%RR_VALUE%"=="1" exit /b 1
call :RegReadChecked "%LB_KEY%" "HadValue" ""
set "LB_RC=%ERRORLEVEL%"
if not "%LB_RC%"=="0" exit /b 1
set "BK_HAD=%RR_VALUE%"
call :RegReadChecked "%LB_KEY%" "PreviousType" ""
set "LB_RC=%ERRORLEVEL%"
if not "%LB_RC%"=="0" exit /b 1
set "BK_TYPE=%RR_VALUE%"
call :RegReadChecked "%LB_KEY%" "PreviousEmpty" ""
set "LB_RC=%ERRORLEVEL%"
if not "%LB_RC%"=="0" exit /b 1
set "BK_EMPTY=%RR_VALUE%"
call :RegReadChecked "%LB_KEY%" "PreviousData" ""
set "LB_RC=%ERRORLEVEL%"
if not "%LB_RC%"=="0" exit /b 1
if defined RR_VALUE set "BK_DATA=%RR_VALUE%"
exit /b 0


rem =====================================================================
rem  8. ESTADO PERSISTENTE DO QUE O SCRIPT APLICOU (correcao 2 e 9)
rem =====================================================================
rem  Sem esse registro a limpeza so' reconheceria os ProgIDs proprios.
rem  Com ele, um ProgID oficial aplicado pelo script (7-Zip.zip,
rem  AcroExch.Document.DC...) tambem pode ser reconhecido e revertido.

:GravarEstado
rem  %~1 = extensao. Entradas: ES_PROGID, ES_EXE, ES_KIND, ES_OFICIAL,
rem  ES_OPENWITH. Retorno: 0 = gravado, 2 = falha.
set "GE_KEY=%STATEKEY%\%~1"
set "REG_INTERNO=1"
set "RAC_MODE=PLAIN"
set "RAC_DATA=0"
call :RegAddChecked "%GE_KEY%" "StateComplete" "REG_SZ"
set "GE_RC=%ERRORLEVEL%"
if "%GE_RC%"=="2" exit /b 2
set "GC_DATA=1"
call :GravarCampo "%GE_KEY%" "AppliedByScript"
set "GE_RC=%ERRORLEVEL%"
if "%GE_RC%"=="2" exit /b 2
set "GC_DATA=%ES_PROGID%"
call :GravarCampo "%GE_KEY%" "AppliedProgId"
set "GE_RC=%ERRORLEVEL%"
if "%GE_RC%"=="2" exit /b 2
set "GC_DATA=%ES_EXE%"
call :GravarCampo "%GE_KEY%" "AppliedExecutable"
set "GE_RC=%ERRORLEVEL%"
if "%GE_RC%"=="2" exit /b 2
set "GC_DATA=%ES_KIND%"
call :GravarCampo "%GE_KEY%" "ApplicationKind"
set "GE_RC=%ERRORLEVEL%"
if "%GE_RC%"=="2" exit /b 2
set "GC_DATA=%ES_OFICIAL%"
call :GravarCampo "%GE_KEY%" "UsedOfficialProgId"
set "GE_RC=%ERRORLEVEL%"
if "%GE_RC%"=="2" exit /b 2
set "GC_DATA="
if defined ES_OPENWITH set "GC_DATA=%ES_OPENWITH%"
call :GravarCampo "%GE_KEY%" "AddedOpenWithProgIds"
set "GE_RC=%ERRORLEVEL%"
if "%GE_RC%"=="2" exit /b 2
set "GC_DATA=%DATE%"
call :GravarCampo "%GE_KEY%" "AppliedDate"
set "GE_RC=%ERRORLEVEL%"
if "%GE_RC%"=="2" exit /b 2
set "GC_DATA=%TIME%"
call :GravarCampo "%GE_KEY%" "AppliedTime"
set "GE_RC=%ERRORLEVEL%"
if "%GE_RC%"=="2" exit /b 2
set "GC_DATA=%SCRIPT_VERSION%"
call :GravarCampo "%GE_KEY%" "ScriptVersion"
set "GE_RC=%ERRORLEVEL%"
if "%GE_RC%"=="2" exit /b 2
set "REG_INTERNO=1"
set "RAC_MODE=PLAIN"
set "RAC_DATA=1"
call :RegAddChecked "%GE_KEY%" "StateComplete" "REG_SZ"
set "GE_RC=%ERRORLEVEL%"
if "%GE_RC%"=="2" exit /b 2
exit /b 0


:LerEstado
rem  %~1 = extensao. Saidas: ST_PROGID, ST_EXE, ST_KIND, ST_OFICIAL,
rem  ST_OPENWITH. Retorno: 0 = estado completo aplicado por este script,
rem  1 = ausente, incompleto ou nao aplicado.
set "ST_PROGID="
set "ST_EXE="
set "ST_KIND="
set "ST_OFICIAL="
set "ST_OPENWITH="
set "LE_KEY=%STATEKEY%\%~1"
call :RegReadChecked "%LE_KEY%" "StateComplete" ""
set "LE_RC=%ERRORLEVEL%"
if not "%LE_RC%"=="0" exit /b 1
if not "%RR_VALUE%"=="1" exit /b 1
call :RegReadChecked "%LE_KEY%" "AppliedByScript" ""
set "LE_RC=%ERRORLEVEL%"
if not "%LE_RC%"=="0" exit /b 1
if not "%RR_VALUE%"=="1" exit /b 1
call :RegReadChecked "%LE_KEY%" "AppliedProgId" ""
set "LE_RC=%ERRORLEVEL%"
if not "%LE_RC%"=="0" exit /b 1
if not defined RR_VALUE exit /b 1
set "ST_PROGID=%RR_VALUE%"
call :RegReadChecked "%LE_KEY%" "AppliedExecutable" ""
set "LE_RC=%ERRORLEVEL%"
if "%LE_RC%"=="0" if defined RR_VALUE set "ST_EXE=%RR_VALUE%"
call :RegReadChecked "%LE_KEY%" "ApplicationKind" ""
set "LE_RC=%ERRORLEVEL%"
if "%LE_RC%"=="0" if defined RR_VALUE set "ST_KIND=%RR_VALUE%"
call :RegReadChecked "%LE_KEY%" "UsedOfficialProgId" ""
set "LE_RC=%ERRORLEVEL%"
if "%LE_RC%"=="0" if defined RR_VALUE set "ST_OFICIAL=%RR_VALUE%"
call :RegReadChecked "%LE_KEY%" "AddedOpenWithProgIds" ""
set "LE_RC=%ERRORLEVEL%"
if "%LE_RC%"=="0" if defined RR_VALUE set "ST_OPENWITH=%RR_VALUE%"
exit /b 0


rem =====================================================================
rem  9. REGISTRO DAS ASSOCIACOES
rem =====================================================================

:RegistrarZip
if not defined SEVENZIP exit /b 0
set "AV_EXE=7zFM.exe"
set "AV_APP=%SEVENZIP%"
set "AV_FRIENDLY=7-Zip File Manager"
call :RegistrarAplicacao
for %%E in (%ZIP_EXTS%) do call :ProcessarExtensao "%%E" "7-Zip"
exit /b 0

:RegistrarPdf
if not defined ADOBE exit /b 0
set "AV_EXE=%ADOBE_EXE_NAME%"
set "AV_APP=%ADOBE%"
set "AV_FRIENDLY=%ADOBE_FRIENDLY%"
call :RegistrarAplicacao
for %%E in (%PDF_EXTS%) do call :ProcessarExtensao "%%E" "Adobe"
exit /b 0


:RegistrarAplicacao
rem  Grava Applications\<exe>\shell\open\command e FriendlyAppName,
rem  registrando a propriedade de cada valor (correcao 9).
set "AV_KEY=HKCU\Software\Classes\Applications\%AV_EXE%"
set "AV_SLOT=Cmd"
set "RAC_MODE=COMMAND"
set "RAC_EXE=%AV_APP%"
call :AplicarValorAplicacao "%AV_KEY%\shell\open\command" "" "REG_SZ"
set "AV_SLOT=Friendly"
set "RAC_MODE=PLAIN"
set "RAC_DATA=%AV_FRIENDLY%"
call :AplicarValorAplicacao "%AV_KEY%" "FriendlyAppName" "REG_SZ"
exit /b 0


:AplicarValorAplicacao
rem  %~1 = chave alvo   %~2 = nome ("" = padrao)   %~3 = tipo
rem  Usa AV_EXE e AV_SLOT. A propriedade e' apurada uma unica vez, na
rem  primeira vez que o script toca o valor, e nunca reescrita depois.
set "AVA_KEY=%~1"
set "AVA_NAME=%~2"
set "AVA_TYPE=%~3"
set "AVA_STATE=%APPSKEY%\%AV_EXE%"
rem  As gravacoes de propriedade usam :GravarCampo, que reaproveita
rem  RAC_MODE/RAC_DATA/RAC_EXE. Por isso o pedido original e' guardado
rem  aqui e reposto imediatamente antes da gravacao real.
set "AVA_MODE=%RAC_MODE%"
set "AVA_DATA="
if defined RAC_DATA set "AVA_DATA=%RAC_DATA%"
set "AVA_EXEPATH="
if defined RAC_EXE set "AVA_EXEPATH=%RAC_EXE%"
call :CalcularCmpEsperado
set "AVA_ESPERADO="
if defined CE_CMP set "AVA_ESPERADO=%CE_CMP%"
call :RegReadChecked "%AVA_STATE%" "%AV_SLOT%PrevRecorded" ""
set "AVA_RC=%ERRORLEVEL%"
if "%AVA_RC%"=="0" if "%RR_VALUE%"=="1" goto :AVA_Aplicar

rem  Primeira vez: apurar e gravar a propriedade do valor.
call :RegReadChecked "%AVA_KEY%" "%AVA_NAME%" ""
set "AVA_RC=%ERRORLEVEL%"
set "AVA_OWN=created"
set "AVA_PTYPE=none"
set "AVA_PEMPTY=0"
set "AVA_PDATA="
if not "%AVA_RC%"=="0" goto :AVA_GravarProp
set "AVA_PTYPE=%RR_TYPE%"
if defined RR_EMPTY set "AVA_PEMPTY=1"
if defined RR_VALUE set "AVA_PDATA=%RR_VALUE%"
set "EQ_A="
set "EQ_B="
if defined RR_CMP set "EQ_A=%RR_CMP%"
if defined AVA_ESPERADO set "EQ_B=%AVA_ESPERADO%"
call :CompararTexto
set "AVA_RC=%ERRORLEVEL%"
set "AVA_OWN=modified"
if "%AVA_RC%"=="0" set "AVA_OWN=preexisting"

:AVA_GravarProp
rem  PrevRecorded e' gravado por ultimo e SOMENTE se os quatro campos
rem  anteriores tiverem sido confirmados. Assim, uma falha de escrita
rem  faz a proxima execucao reapurar a propriedade em vez de herdar um
rem  registro pela metade.
set "AVA_PROP_OK=1"
set "GC_DATA=%AVA_OWN%"
call :GravarCampo "%AVA_STATE%" "%AV_SLOT%Ownership"
set "AVA_RC=%ERRORLEVEL%"
if "%AVA_RC%"=="2" set "AVA_PROP_OK="
set "GC_DATA=%AVA_PTYPE%"
call :GravarCampo "%AVA_STATE%" "%AV_SLOT%PrevType"
set "AVA_RC=%ERRORLEVEL%"
if "%AVA_RC%"=="2" set "AVA_PROP_OK="
set "GC_DATA=%AVA_PEMPTY%"
call :GravarCampo "%AVA_STATE%" "%AV_SLOT%PrevEmpty"
set "AVA_RC=%ERRORLEVEL%"
if "%AVA_RC%"=="2" set "AVA_PROP_OK="
set "GC_DATA="
if defined AVA_PDATA set "GC_DATA=%AVA_PDATA%"
call :GravarCampo "%AVA_STATE%" "%AV_SLOT%PrevData"
set "AVA_RC=%ERRORLEVEL%"
if "%AVA_RC%"=="2" set "AVA_PROP_OK="
if not defined AVA_PROP_OK call :LogW "Aplicacao %AV_EXE%: nao foi possivel registrar a propriedade do valor %AV_SLOT%; a proxima execucao reapurara."
if not defined AVA_PROP_OK goto :AVA_Aplicar
set "GC_DATA=1"
call :GravarCampo "%AVA_STATE%" "%AV_SLOT%PrevRecorded"

:AVA_Aplicar
set "RAC_MODE=%AVA_MODE%"
set "RAC_DATA="
if defined AVA_DATA set "RAC_DATA=%AVA_DATA%"
set "RAC_EXE="
if defined AVA_EXEPATH set "RAC_EXE=%AVA_EXEPATH%"
call :RegAddChecked "%AVA_KEY%" "%AVA_NAME%" "%AVA_TYPE%"
set "AVA_RC=%ERRORLEVEL%"
if "%AVA_RC%"=="2" exit /b 2
set "GC_DATA="
if defined AVA_ESPERADO set "GC_DATA=%AVA_ESPERADO%"
call :GravarCampo "%AVA_STATE%" "%AV_SLOT%Applied"
exit /b %AVA_RC%


:CalcularCmpEsperado
rem  Forma de comparacao (sem aspas) do dado que sera gravado.
set "CE_CMP="
if /i "%RAC_MODE%"=="PLAIN" if defined RAC_DATA set "CE_CMP=%RAC_DATA%"
if /i "%RAC_MODE%"=="COMMAND" if defined RAC_EXE for /f "tokens=1,2 delims=|" %%D in ("%RAC_EXE%|%PCT1%") do set "CE_CMP='%%D' '%%E'"
if /i "%RAC_MODE%"=="ICON" if defined RAC_EXE for /f "delims=" %%D in ("%RAC_EXE%") do set "CE_CMP='%%D',0"
exit /b 0


:ProcessarExtensao
rem  %~1 = extensao   %~2 = rotulo (7-Zip ou Adobe)
set /a CNT_EXT+=1
set "PE_EXT=%~1"
set "PE_LABEL=%~2"
set "PE_FALHOU="
call :LogRaw "------------------------------------------------------------"
call :LogI "%PE_EXT%: verificacao do manipulador %PE_LABEL%."

set "PE_APP=%SEVENZIP%"
set "PE_EXENAME=7zFM.exe"
set "PE_KIND=7-Zip"
set "PE_FALLBACK=%ZIP_PROGID%"
if /i "%PE_LABEL%"=="Adobe" set "PE_APP=%ADOBE%"
if /i "%PE_LABEL%"=="Adobe" set "PE_EXENAME=%ADOBE_EXE_NAME%"
if /i "%PE_LABEL%"=="Adobe" set "PE_KIND=%ADOBE_KIND%"
if /i "%PE_LABEL%"=="Adobe" set "PE_FALLBACK=%PDF_PROGID%"

rem  ProgID oficial avaliado por extensao; nunca se presume que o mesmo
rem  ProgID sirva para todas (correcao 13 e 14).
call :EscolherProgIdOficial "%PE_EXT%"
set "PE_PROGID=%PE_FALLBACK%"
set "PE_OFICIAL=0"
if defined VPO_OK set "PE_PROGID=%VPO_PROGID%"
if defined VPO_OK set "PE_OFICIAL=1"

rem  Backup obrigatorio antes de qualquer alteracao (correcao 3).
call :GarantirBackup "%PE_EXT%"
set "PE_RC=%ERRORLEVEL%"
if not "%PE_RC%"=="0" goto :PE_SemBackup

if "%PE_OFICIAL%"=="0" call :GarantirProgIdProprio
if "%PE_OFICIAL%"=="0" if not defined PE_PROPRIO_OK goto :PE_SemProgId

set "RAC_MODE=PLAIN"
set "RAC_DATA=%PE_PROGID%"
call :RegAddChecked "HKCU\Software\Classes\%PE_EXT%" "" "REG_SZ"
set "PE_RC=%ERRORLEVEL%"
if "%PE_RC%"=="2" goto :PE_FalhouGravacao

rem  A lista de entradas proprias em OpenWithProgids e' acumulativa: uma
rem  segunda execucao nao cria nada de novo, entao o registro anterior
rem  precisa ser lido antes, sob pena de a limpeza futura perder a prova
rem  de propriedade.
set "ES_OPENWITH="
call :LerEstado "%PE_EXT%"
set "PE_RC=%ERRORLEVEL%"
if "%PE_RC%"=="0" if defined ST_OPENWITH set "ES_OPENWITH=%ST_OPENWITH%"
call :AdicionarOpenWith "%PE_EXT%" "%PE_PROGID%"
set "PE_RC=%ERRORLEVEL%"
if "%PE_RC%"=="2" set "PE_FALHOU=1"
if defined ZIP_PROGID_CREATED if /i "%PE_LABEL%"=="7-Zip" call :AdicionarOpenWith "%PE_EXT%" "%ZIP_PROGID%"
set "PE_RC=%ERRORLEVEL%"
if "%PE_RC%"=="2" set "PE_FALHOU=1"
if defined PDF_PROGID_CREATED if /i "%PE_LABEL%"=="Adobe" call :AdicionarOpenWith "%PE_EXT%" "%PDF_PROGID%"
set "PE_RC=%ERRORLEVEL%"
if "%PE_RC%"=="2" set "PE_FALHOU=1"

call :AplicarSupportedType "%PE_EXENAME%" "%PE_EXT%"
set "PE_RC=%ERRORLEVEL%"
if "%PE_RC%"=="2" set "PE_FALHOU=1"

set "ES_PROGID=%PE_PROGID%"
set "ES_EXE=%PE_APP%"
set "ES_KIND=%PE_KIND%"
set "ES_OFICIAL=%PE_OFICIAL%"
call :GravarEstado "%PE_EXT%"
set "PE_RC=%ERRORLEVEL%"
if "%PE_RC%"=="2" set "PE_FALHOU=1"
if "%PE_RC%"=="2" call :LogE "%PE_EXT%: falha ao registrar o estado interno; a limpeza futura pode nao reconhecer esta associacao."

call :VerificarUserChoice "%PE_EXT%" "%PE_PROGID%" "%PE_LABEL%"
exit /b 0

:PE_SemBackup
call :LogW "%PE_EXT%: extensao mantida exatamente como estava, porque o backup obrigatorio nao pode ser concluido."
exit /b 0
:PE_SemProgId
call :LogE "%PE_EXT%: nao foi possivel preparar o ProgID proprio; a extensao nao sera alterada."
exit /b 0
:PE_FalhouGravacao
call :LogW "%PE_EXT%: a associacao comum nao foi alterada porque a gravacao falhou; nada mais sera tentado nesta extensao."
exit /b 0


:AdicionarOpenWith
rem  %~1 = extensao   %~2 = ProgID
rem  Acumula em ES_OPENWITH somente os ProgIDs que este script criou.
set "RAC_MODE=PRESENCE"
set "RAC_DATA="
call :RegAddChecked "HKCU\Software\Classes\%~1\OpenWithProgids" "%~2" "REG_SZ"
set "AOW_RC=%ERRORLEVEL%"
if not "%AOW_RC%"=="1" exit /b %AOW_RC%
set "AOW_L="
if defined ES_OPENWITH set "AOW_L=%ES_OPENWITH%"
call :ComporLista "%AOW_L%" "%~2"
set "ES_OPENWITH=%CL_OUT%"
exit /b 1


:AplicarSupportedType
rem  %~1 = executavel   %~2 = extensao
set "RAC_MODE=PRESENCE"
set "RAC_DATA="
call :RegAddChecked "HKCU\Software\Classes\Applications\%~1\SupportedTypes" "%~2" "REG_SZ"
set "AST_RC=%ERRORLEVEL%"
if not "%AST_RC%"=="1" exit /b %AST_RC%
rem  Criado agora por este script: anotar para uma limpeza futura.
set "AST_KEY=%APPSKEY%\%~1"
call :RegReadChecked "%AST_KEY%" "AddedSupportedTypes" ""
set "AST_LISTA="
if defined RR_VALUE set "AST_LISTA=%RR_VALUE%"
call :ComporLista "%AST_LISTA%" "%~2"
set "GC_DATA=%CL_OUT%"
call :GravarCampo "%AST_KEY%" "AddedSupportedTypes"
exit /b 1

:ComporLista
rem  %~1 = lista atual   %~2 = item ; saida CL_OUT, sem duplicar o item
set "CL_ACHOU="
for %%X in (%~1) do if /i "%%X"=="%~2" set "CL_ACHOU=1"
set "CL_OUT=%~1"
if defined CL_ACHOU exit /b 0
if "%~1"=="" goto :CL_Primeiro
set "CL_OUT=%~1 %~2"
exit /b 0
:CL_Primeiro
set "CL_OUT=%~2"
exit /b 0


:GarantirProgIdProprio
rem  ProgID proprio, criado apenas quando nao ha ProgID oficial util.
rem  Registra em State\ProgIds o comando aplicado, para que a limpeza
rem  possa comprovar mais tarde que a chave foi criada por este script.
set "PE_PROPRIO_OK="
set "GPP_PROGID=%PE_FALLBACK%"
set "GPP_KEY=HKCU\Software\Classes\%GPP_PROGID%"
set "GPP_FRIENDLY=Arquivo compactado (7-Zip)"
if /i "%PE_LABEL%"=="Adobe" set "GPP_FRIENDLY=Documento PDF (Adobe)"

set "RAC_MODE=PLAIN"
set "RAC_DATA=%GPP_FRIENDLY%"
call :RegAddChecked "%GPP_KEY%" "" "REG_SZ"
set "GPP_RC=%ERRORLEVEL%"
if "%GPP_RC%"=="2" exit /b 2
set "RAC_MODE=ICON"
set "RAC_EXE=%PE_APP%"
call :RegAddChecked "%GPP_KEY%\DefaultIcon" "" "REG_SZ"
set "GPP_RC=%ERRORLEVEL%"
if "%GPP_RC%"=="2" exit /b 2
set "RAC_MODE=COMMAND"
set "RAC_EXE=%PE_APP%"
call :CalcularCmpEsperado
set "GPP_CMD=%CE_CMP%"
call :RegAddChecked "%GPP_KEY%\shell\open\command" "" "REG_SZ"
set "GPP_RC=%ERRORLEVEL%"
if "%GPP_RC%"=="2" exit /b 2

set "GPP_STATE=%STATEKEY%\ProgIds\%GPP_PROGID%"
set "GC_DATA=1"
call :GravarCampo "%GPP_STATE%" "CreatedByScript"
set "GC_DATA=%GPP_CMD%"
call :GravarCampo "%GPP_STATE%" "AppliedCommand"
set "GC_DATA=%PE_APP%"
call :GravarCampo "%GPP_STATE%" "AppliedExecutable"
set "GC_DATA=1"
call :GravarCampo "%GPP_STATE%" "StateComplete"
if /i "%PE_LABEL%"=="7-Zip" set "ZIP_PROGID_CREATED=1"
if /i "%PE_LABEL%"=="Adobe" set "PDF_PROGID_CREATED=1"
set "PE_PROPRIO_OK=1"
exit /b 0


rem =====================================================================
rem  10. PROGIDS OFICIAIS E LISTAS POR EXTENSAO (correcoes 13 e 14)
rem =====================================================================
rem  Nada de lista unica e ampla: .zip nunca considera 7-Zip.rar
rem  equivalente. A comparacao e' sempre exata, sem diferenciar
rem  maiusculas e sem pesquisa por fragmentos.

:ObterCandidatosOficiais
set "CO_LIST="
if /i "%~1"==".zip"  set "CO_LIST=7-Zip.zip"
if /i "%~1"==".rar"  set "CO_LIST=7-Zip.rar"
if /i "%~1"==".7z"   set "CO_LIST=7-Zip.7z"
if /i "%~1"==".7zip" set "CO_LIST=7-Zip.7zip"
if /i "%~1"==".pdf"  set "CO_LIST=AcroExch.Document.DC Acrobat.Document.DC AcroExch.Document.2015 AcroExch.Document.11 AcroExch.Document AcroRd32.Document"
exit /b 0

:ObterProgIdsConhecidos
set "KP_LIST="
if /i "%~1"==".zip"  set "KP_LIST=SevenZip.PerUser 7-Zip.zip Applications\7zFM.exe"
if /i "%~1"==".rar"  set "KP_LIST=SevenZip.PerUser 7-Zip.rar Applications\7zFM.exe"
if /i "%~1"==".7z"   set "KP_LIST=SevenZip.PerUser 7-Zip.7z Applications\7zFM.exe"
if /i "%~1"==".7zip" set "KP_LIST=SevenZip.PerUser 7-Zip.7zip Applications\7zFM.exe"
if /i "%~1"==".pdf"  set "KP_LIST=AdobeReader.PerUser AcroExch.Document AcroExch.Document.DC AcroExch.Document.11 AcroExch.Document.2015 Acrobat.Document.DC AcroRd32.Document Applications\AcroRd32.exe Applications\Acrobat.exe"
exit /b 0


:EscolherProgIdOficial
rem  %~1 = extensao. Saidas: VPO_OK, VPO_PROGID, VPO_PATH.
set "VPO_OK="
set "VPO_PROGID="
set "VPO_PATH="
call :ObterCandidatosOficiais "%~1"
if not defined CO_LIST exit /b 1
for %%P in (%CO_LIST%) do call :TestarCandidatoOficial "%%P"
if not defined VPO_OK call :LogI "%PE_EXT%: nenhum ProgID oficial valido para esta extensao; sera usado o fallback %PE_FALLBACK%."
exit /b 0

:TestarCandidatoOficial
if defined VPO_OK exit /b 0
call :ValidarProgIdOficial "%~1" "%PE_EXENAME%"
set "TCO_RC=%ERRORLEVEL%"
if not "%TCO_RC%"=="0" exit /b 0
set "VPO_OK=1"
set "VPO_PROGID=%~1"
set "EQ_A="
if defined VPO_PATH set "EQ_A=%VPO_PATH%"
set "EQ_B=%PE_APP%"
call :CompararTexto
set "TCO_RC=%ERRORLEVEL%"
if "%TCO_RC%"=="0" call :LogI "%PE_EXT%: ProgID oficial valido, correspondente ao aplicativo detectado (%VPO_PROGID%)."
if not "%TCO_RC%"=="0" call :LogW "%PE_EXT%: ProgID oficial %VPO_PROGID% aponta para outra instalacao valida do mesmo produto (%VPO_PATH%), diferente da detectada (%PE_APP%); ele sera usado assim mesmo, e a diferenca fica registrada."
exit /b 0

:ValidarProgIdOficial
rem  %~1 = ProgID   %~2 = nome do executavel esperado
rem  Um ProgID nunca e' aceito so' porque a chave existe: o comando
rem  precisa apontar para um arquivo existente com o nome exato. Assim,
rem  com o Reader escolhido, um ProgID que aponte para Acrobat.exe e'
rem  rejeitado, e vice-versa.
set "VPO_PATH="
call :RegReadChecked "HKCU\Software\Classes\%~1\shell\open\command" "" ""
set "VPO_RC=%ERRORLEVEL%"
if "%VPO_RC%"=="0" goto :VPO_Tem
call :RegReadChecked "HKLM\Software\Classes\%~1\shell\open\command" "" "/reg:64"
set "VPO_RC=%ERRORLEVEL%"
if "%VPO_RC%"=="0" goto :VPO_Tem
call :RegReadChecked "HKLM\Software\Classes\%~1\shell\open\command" "" "/reg:32"
set "VPO_RC=%ERRORLEVEL%"
if "%VPO_RC%"=="0" goto :VPO_Tem
exit /b 1
:VPO_Tem
call :NormalizarComandoAbrir
if not defined NORM_OUT exit /b 1
call :ValidarExe "%NORM_OUT%" "%~2"
set "VPO_RC=%ERRORLEVEL%"
if not "%VPO_RC%"=="0" exit /b 1
set "VPO_PATH=%NORM_OUT%"
exit /b 0


rem =====================================================================
rem  11. VERIFICACAO DE USERCHOICE (SOMENTE LEITURA)
rem =====================================================================
rem  A chave e o seu valor Hash sao apenas lidos, para diagnostico.
rem  Nunca sao criados, alterados ou removidos, e o Hash jamais e'
rem  calculado ou reproduzido: isso e' uma protecao do Windows.

:VerificarUserChoice
rem  %~1 = extensao   %~2 = ProgID aplicado   %~3 = rotulo
rem  Uma unica conclusao por extensao (correcao 18): so' ha "[OK]
rem  registrado" quando todas as gravacoes da extensao foram confirmadas.
if defined PE_FALHOU call :LogW "%~1: manipulador %~3 registrado apenas PARCIALMENTE; ao menos uma gravacao falhou (veja as linhas [ERRO] acima)."
if not defined PE_FALHOU call :LogOK "%~1: %~3 registrado como manipulador (ProgID: %~2)."
call :RegReadChecked "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\%~1\UserChoice" "ProgId" ""
set "VUC_RC=%ERRORLEVEL%"
if not "%VUC_RC%"=="0" goto :VUC_Sem
if not defined RR_VALUE goto :VUC_Sem
set "VUC_CUR=%RR_VALUE%"
set "VUC_MATCH="
set "EQ_B=%VUC_CUR%"
call :CompararProgId "%~2"
call :ObterProgIdsConhecidos "%~1"
set "EQ_B=%VUC_CUR%"
for %%P in (%KP_LIST%) do call :CompararProgId "%%P"
if defined VUC_MATCH goto :VUC_Compativel
call :LogW "%~1: manipulador %~3 registrado, mas UserChoice continua apontando para outro aplicativo (%VUC_CUR%)."
call :LogW "%~1: aplicativo padrao efetivo NAO comprovado; o Windows protege UserChoice e este script nao a altera."
set /a CNT_CONFLICT+=1
exit /b 0
:VUC_Compativel
call :LogOK "%~1: UserChoice aponta para um ProgID reconhecido do %~3 (%VUC_CUR%)."
exit /b 0
:VUC_Sem
call :LogI "%~1: nao existe UserChoice; a associacao comum por usuario foi registrada."
call :LogI "%~1: sem UserChoice o Windows tende a usar HKCU\Software\Classes, mas o padrao efetivo nao pode ser comprovado por este script."
exit /b 0

:CompararProgId
rem  EQ_B ja contem o ProgId lido de UserChoice.
if defined VUC_MATCH exit /b 0
set "EQ_A=%~1"
call :CompararTexto
set "CPI_RC=%ERRORLEVEL%"
if not "%CPI_RC%"=="0" exit /b 0
set "VUC_MATCH=1"
exit /b 0


rem =====================================================================
rem  12. LIMPEZA CONTROLADA DE REGISTROS OBSOLETOS (correcoes 1, 2 e 9)
rem =====================================================================
rem  Executada SEMPRE, inclusive quando os dois aplicativos estao
rem  ausentes. Nada de terceiros e' apagado: cada remocao exige prova,
rem  guardada em State, de que o valor foi criado por este script e de
rem  que ele continua exatamente como o script o deixou.

:LimparRegistrosObsoletos
call :LogRaw "------------------------------------------------------------"
call :LogI "Limpeza controlada de registros deixados por execucoes anteriores."
if not defined SEVENZIP for %%E in (%ZIP_EXTS%) do call :LimparExtensao "%%E"
if not defined ADOBE for %%E in (%PDF_EXTS%) do call :LimparExtensao "%%E"
call :LimparAplicacao "7zFM.exe"
call :LimparAplicacao "AcroRd32.exe"
call :LimparAplicacao "Acrobat.exe"
if not defined SEVENZIP call :LimparProgIdProprio "%ZIP_PROGID%"
if not defined ADOBE call :LimparProgIdProprio "%PDF_PROGID%"
exit /b 0


:LimparExtensao
rem  %~1 = extensao
set "LX_EXT=%~1"
set "LX_CUR="
call :LerEstado "%LX_EXT%"
set "LX_RC=%ERRORLEVEL%"
if not "%LX_RC%"=="0" goto :LX_SemEstado
if not defined ST_EXE goto :LX_Avaliar
if exist "%ST_EXE%" goto :LX_AindaExiste

:LX_Avaliar
call :RegReadChecked "HKCU\Software\Classes\%LX_EXT%" "" ""
set "LX_RC=%ERRORLEVEL%"
if "%LX_RC%"=="0" if defined RR_VALUE set "LX_CUR=%RR_VALUE%"
set "EQ_A="
if defined LX_CUR set "EQ_A=%LX_CUR%"
set "EQ_B=%ST_PROGID%"
call :CompararTexto
set "LX_RC=%ERRORLEVEL%"
if not "%LX_RC%"=="0" goto :LX_Preservar

call :RestaurarExtensao "%LX_EXT%"
set "LX_RC=%ERRORLEVEL%"
if not "%LX_RC%"=="0" exit /b 0
rem  Depois da restauracao, LX_CUR precisa refletir o valor que FICOU, e
rem  nao o que o script havia aplicado. Sem isso a guarda de
rem  :RemoverOpenWithUm preservaria justamente a entrada propria.
set "LX_CUR="
call :RegReadChecked "HKCU\Software\Classes\%LX_EXT%" "" ""
set "LX_RC=%ERRORLEVEL%"
if "%LX_RC%"=="0" if defined RR_VALUE set "LX_CUR=%RR_VALUE%"
call :RemoverOpenWithProprios "%LX_EXT%"
set "LX_RC=%ERRORLEVEL%"
if not "%LX_RC%"=="0" goto :LX_ManterEstado
set "REG_INTERNO=1"
call :RegDeleteKeyChecked "%STATEKEY%\%LX_EXT%"
exit /b 0

:LX_ManterEstado
call :LogW "%LX_EXT%: o estado interno foi MANTIDO porque uma etapa da limpeza falhou; a proxima execucao tentara novamente."
exit /b 0

:LX_SemEstado
call :LogI "%LX_EXT%: nao ha registro de aplicacao feita por este script; nada a limpar."
exit /b 0
:LX_AindaExiste
call :LogI "%LX_EXT%: o executavel registrado (%ST_EXE%) ainda existe; nada a limpar."
exit /b 0
:LX_Preservar
set /a CNT_PRESERVED+=1
if not defined LX_CUR call :LogI "%LX_EXT%: nao ha mais associacao comum em HKCU; nada a restaurar e nada foi alterado."
if defined LX_CUR call :LogI "%LX_EXT%: associacao PRESERVADA por seguranca. O valor atual (%LX_CUR%) nao e' mais o aplicado por este script (%ST_PROGID%)."
call :RemoverOpenWithProprios "%LX_EXT%"
exit /b 0


:RestaurarExtensao
rem  %~1 = extensao. Restaura o tipo original, nao apenas REG_SZ
rem  (correcao 4). Retorno: 0 = restaurado ou ja correto, 2 = falha.
call :LerBackup "%~1"
set "RX_RC=%ERRORLEVEL%"
if not "%RX_RC%"=="0" goto :RX_SemBackup
if "%BK_HAD%"=="0" goto :RX_Remover
if /i "%BK_TYPE%"=="REG_SZ" goto :RX_Tipo
if /i "%BK_TYPE%"=="REG_EXPAND_SZ" goto :RX_Tipo
call :LogE "%~1: o tipo salvo no backup ('%BK_TYPE%') e' desconhecido; a restauracao NAO foi executada e a associacao ficou como esta."
exit /b 2

:RX_Tipo
set "RAC_MODE=PLAIN"
set "RAC_DATA="
if "%BK_EMPTY%"=="1" set "RAC_MODE=EMPTYDATA"
if not "%BK_EMPTY%"=="1" set "RAC_DATA=%BK_DATA%"
set "RAC_ACAO=Restaurado"
call :RegAddChecked "HKCU\Software\Classes\%~1" "" "%BK_TYPE%"
set "RX_RC=%ERRORLEVEL%"
if "%RX_RC%"=="2" exit /b 2
if "%RX_RC%"=="1" set /a CNT_RESTORED+=1
if "%RX_RC%"=="1" call :LogI "%~1: valor original reposto com o tipo original (%BK_TYPE%)."
exit /b 0

:RX_Remover
rem  Nao havia valor padrao antes do script: o correto e' remove-lo.
call :RegDeleteValueChecked "HKCU\Software\Classes\%~1" ""
set "RX_RC=%ERRORLEVEL%"
if "%RX_RC%"=="2" exit /b 2
if "%RX_RC%"=="1" set /a CNT_RESTORED+=1
if "%RX_RC%"=="1" call :LogI "%~1: valor padrao criado por este script removido; a extensao voltou a nao ter associacao comum em HKCU."
exit /b 0

:RX_SemBackup
set /a CNT_PRESERVED+=1
call :LogE "%~1: nao ha backup completo confiavel; a associacao foi PRESERVADA e nada foi alterado."
exit /b 2


:RemoverOpenWithProprios
rem  %~1 = extensao. Remove somente as entradas de OpenWithProgids que
rem  este script criou, e nunca a que corresponde a escolha atual.
if not defined ST_OPENWITH exit /b 0
set "ROW_FALHA="
for %%P in (%ST_OPENWITH%) do call :RemoverOpenWithUm "%~1" "%%P"
if defined ROW_FALHA exit /b 2
exit /b 0

:RemoverOpenWithUm
set "EQ_A=%~2"
set "EQ_B="
if defined LX_CUR set "EQ_B=%LX_CUR%"
call :CompararTexto
set "ROW_RC=%ERRORLEVEL%"
if "%ROW_RC%"=="0" goto :ROW_Manter
call :RegDeleteValueChecked "HKCU\Software\Classes\%~1\OpenWithProgids" "%~2"
set "ROW_RC=%ERRORLEVEL%"
if "%ROW_RC%"=="2" set "ROW_FALHA=1"
exit /b 0
:ROW_Manter
set /a CNT_PRESERVED+=1
call :LogI "%~1: entrada %~2 em OpenWithProgids preservada, porque e' a escolha atual da extensao."
exit /b 0


:LimparAplicacao
rem  %~1 = nome do executavel. A chave Applications\<exe> NUNCA e'
rem  removida por inteiro: ela pode pertencer ao instalador oficial.
set "LA_EXE=%~1"
rem  O executavel que este script acabou de registrar nunca e' limpo.
if /i "%LA_EXE%"=="7zFM.exe" if defined SEVENZIP exit /b 0
if defined ADOBE if /i "%LA_EXE%"=="%ADOBE_EXE_NAME%" exit /b 0
set "LA_STATE=%APPSKEY%\%LA_EXE%"
set "LA_KEY=HKCU\Software\Classes\Applications\%LA_EXE%"
"%REG%" query "%LA_STATE%" >nul 2>&1
set "LA_RC=%ERRORLEVEL%"
if not "%LA_RC%"=="0" exit /b 0
call :LogI "Aplicacao %LA_EXE%: revisando os valores registrados por este script."
call :LimparValorAplicacao "Cmd" "%LA_KEY%\shell\open\command" ""
set "LA_RC1=%ERRORLEVEL%"
call :LimparValorAplicacao "Friendly" "%LA_KEY%" "FriendlyAppName"
set "LA_RC2=%ERRORLEVEL%"
call :LimparSupportedTypes
set "LA_RC3=%ERRORLEVEL%"
if not "%LA_RC1%"=="0" goto :LA_ManterEstado
if not "%LA_RC2%"=="0" goto :LA_ManterEstado
if not "%LA_RC3%"=="0" goto :LA_ManterEstado
set "REG_INTERNO=1"
call :RegDeleteKeyChecked "%LA_STATE%"
exit /b 0
:LA_ManterEstado
call :LogW "Aplicacao %LA_EXE%: o estado interno foi MANTIDO porque uma etapa da limpeza falhou; a proxima execucao tentara novamente."
exit /b 0

:LimparValorAplicacao
rem  %~1 = slot   %~2 = chave alvo   %~3 = nome do valor
call :RegReadChecked "%LA_STATE%" "%~1Ownership" ""
set "LVA_RC=%ERRORLEVEL%"
if not "%LVA_RC%"=="0" exit /b 0
set "LVA_OWN="
if defined RR_VALUE set "LVA_OWN=%RR_VALUE%"
call :RegReadChecked "%LA_STATE%" "%~1Applied" ""
set "LVA_APLICADO="
if defined RR_VALUE set "LVA_APLICADO=%RR_VALUE%"
call :RegReadChecked "%~2" "%~3" ""
set "LVA_RC=%ERRORLEVEL%"
if not "%LVA_RC%"=="0" goto :LVA_Ausente
set "EQ_A="
if defined RR_CMP set "EQ_A=%RR_CMP%"
set "EQ_B="
if defined LVA_APLICADO set "EQ_B=%LVA_APLICADO%"
call :CompararTexto
set "LVA_RC=%ERRORLEVEL%"
if not "%LVA_RC%"=="0" goto :LVA_Alterado
if /i "%LVA_OWN%"=="created" goto :LVA_Remover
if /i "%LVA_OWN%"=="modified" goto :LVA_Restaurar
set /a CNT_PRESERVED+=1
call :LogI "Aplicacao %LA_EXE%: valor %~1 PRESERVADO, porque ja existia antes deste script."
exit /b 0

:LVA_Remover
call :RegDeleteValueChecked "%~2" "%~3"
set "LVA_RC=%ERRORLEVEL%"
if "%LVA_RC%"=="2" exit /b 2
exit /b 0

:LVA_Restaurar
call :RegReadChecked "%LA_STATE%" "%~1PrevType" ""
set "LVA_PTYPE="
if defined RR_VALUE set "LVA_PTYPE=%RR_VALUE%"
call :RegReadChecked "%LA_STATE%" "%~1PrevEmpty" ""
set "LVA_PEMPTY=0"
if defined RR_VALUE set "LVA_PEMPTY=%RR_VALUE%"
call :RegReadChecked "%LA_STATE%" "%~1PrevData" ""
set "LVA_PDATA="
if defined RR_VALUE set "LVA_PDATA=%RR_VALUE%"
if /i "%LVA_PTYPE%"=="REG_SZ" goto :LVA_RestTipo
if /i "%LVA_PTYPE%"=="REG_EXPAND_SZ" goto :LVA_RestTipo
call :LogE "Aplicacao %LA_EXE%: tipo anterior do valor %~1 desconhecido ('%LVA_PTYPE%'); a restauracao NAO foi executada."
exit /b 2
:LVA_RestTipo
set "RAC_MODE=PLAIN"
set "RAC_DATA="
if "%LVA_PEMPTY%"=="1" set "RAC_MODE=EMPTYDATA"
if not "%LVA_PEMPTY%"=="1" set "RAC_DATA=%LVA_PDATA%"
set "RAC_ACAO=Restaurado"
call :RegAddChecked "%~2" "%~3" "%LVA_PTYPE%"
set "LVA_RC=%ERRORLEVEL%"
if "%LVA_RC%"=="2" exit /b 2
if "%LVA_RC%"=="1" set /a CNT_RESTORED+=1
exit /b 0

:LVA_Ausente
call :LogI "Aplicacao %LA_EXE%: valor %~1 ja estava ausente; nada a fazer."
exit /b 0
:LVA_Alterado
set /a CNT_PRESERVED+=1
call :LogI "Aplicacao %LA_EXE%: valor %~1 PRESERVADO, porque foi alterado depois pelo instalador ou por outro programa."
exit /b 0

:LimparSupportedTypes
call :RegReadChecked "%LA_STATE%" "AddedSupportedTypes" ""
set "LST_RC=%ERRORLEVEL%"
if not "%LST_RC%"=="0" exit /b 0
if not defined RR_VALUE exit /b 0
set "LST_LISTA=%RR_VALUE%"
set "LST_FALHA="
for %%X in (%LST_LISTA%) do call :LimparSupportedTypeUm "%%X"
if defined LST_FALHA exit /b 2
exit /b 0

:LimparSupportedTypeUm
call :RegDeleteValueChecked "%LA_KEY%\SupportedTypes" "%~1"
set "LSTU_RC=%ERRORLEVEL%"
if "%LSTU_RC%"=="2" set "LST_FALHA=1"
exit /b 0


:LimparProgIdProprio
rem  %~1 = ProgID proprio. So' e' removido quando o State comprova que
rem  este script o criou, quando o comando gravado continua identico ao
rem  aplicado e quando o executavel referido nao existe mais. Um ProgID
rem  oficial do instalador NUNCA entra aqui.
set "LPP_PROGID=%~1"
set "LPP_STATE=%STATEKEY%\ProgIds\%LPP_PROGID%"
set "LPP_KEY=HKCU\Software\Classes\%LPP_PROGID%"
call :RegReadChecked "%LPP_STATE%" "StateComplete" ""
set "LPP_RC=%ERRORLEVEL%"
if not "%LPP_RC%"=="0" exit /b 0
if not "%RR_VALUE%"=="1" exit /b 0
call :RegReadChecked "%LPP_STATE%" "AppliedExecutable" ""
set "LPP_EXE="
if defined RR_VALUE set "LPP_EXE=%RR_VALUE%"
if defined LPP_EXE if exist "%LPP_EXE%" goto :LPP_AindaExiste
call :RegReadChecked "%LPP_STATE%" "AppliedCommand" ""
set "LPP_RC=%ERRORLEVEL%"
if not "%LPP_RC%"=="0" exit /b 0
set "LPP_CMD="
if defined RR_VALUE set "LPP_CMD=%RR_VALUE%"
call :RegReadChecked "%LPP_KEY%\shell\open\command" "" ""
set "LPP_RC=%ERRORLEVEL%"
if not "%LPP_RC%"=="0" goto :LPP_ChaveIncompleta
set "EQ_A="
if defined RR_CMP set "EQ_A=%RR_CMP%"
set "EQ_B="
if defined LPP_CMD set "EQ_B=%LPP_CMD%"
call :CompararTexto
set "LPP_RC=%ERRORLEVEL%"
if not "%LPP_RC%"=="0" goto :LPP_Alterado
call :RegDeleteKeyChecked "%LPP_KEY%"
set "LPP_RC=%ERRORLEVEL%"
if "%LPP_RC%"=="2" exit /b 2
set "REG_INTERNO=1"
call :RegDeleteKeyChecked "%LPP_STATE%"
exit /b 0
:LPP_AindaExiste
call :LogI "ProgID proprio %LPP_PROGID% mantido: o executavel %LPP_EXE% ainda existe."
exit /b 0
:LPP_ChaveIncompleta
call :LogI "ProgID proprio %LPP_PROGID%: comando ausente; a chave foi mantida e o estado interno sera descartado."
set "REG_INTERNO=1"
call :RegDeleteKeyChecked "%LPP_STATE%"
exit /b 0
:LPP_Alterado
set /a CNT_PRESERVED+=1
call :LogI "ProgID proprio %LPP_PROGID% PRESERVADO: o comando registrado foi alterado depois da aplicacao."
exit /b 0


rem =====================================================================
rem  13. VALIDACAO DOS EXECUTAVEIS
rem =====================================================================
rem  Informativa: assinatura ausente, desconhecida ou nao consultavel
rem  gera apenas [AVISO] e nunca interrompe o registro. O aplicativo
rem  nunca e' executado e nenhum arquivo de teste e' aberto.

:ValidarExecutaveis
if not defined SEVENZIP goto :VE_Adobe
call :ObterVersaoEAssinatura "%SEVENZIP%"
set "SEVENZIP_VER=%VS_VER%"
set "SEVENZIP_SIG=%VS_SIG%"
call :LogI "7-Zip - versao....: %SEVENZIP_VER%"
call :RelatarAssinatura "7-Zip" "%SEVENZIP_SIG%"
:VE_Adobe
if not defined ADOBE exit /b 0
call :ObterVersaoEAssinatura "%ADOBE%"
set "ADOBE_VER=%VS_VER%"
set "ADOBE_SIG=%VS_SIG%"
call :LogI "Adobe - versao....: %ADOBE_VER%"
call :RelatarAssinatura "Adobe" "%ADOBE_SIG%"
exit /b 0

:RelatarAssinatura
if /i "%~2"=="Valid" goto :RA_Ok
call :LogW "%~1 - assinatura digital: %~2 (apenas aviso; o registro continua)."
exit /b 0
:RA_Ok
call :LogOK "%~1 - assinatura digital: Valid."
exit /b 0

:ObterVersaoEAssinatura
rem  Somente PowerShell nativo, sem rede, sem modulos adicionais e sem
rem  -ExecutionPolicy Bypass: codigo passado com -Command nao e' afetado
rem  pela politica de execucao de scripts. O caminho vai por variavel de
rem  ambiente, nunca embutido no texto do comando.
set "VS_VER=nao consultada"
set "VS_SIG=nao consultada"
if not defined PS_OK exit /b 0
set "DAH_TARGET=%~1"

if exist "%PSOUT%" del /q "%PSOUT%" >nul 2>&1
"%PSEXE%" -NoLogo -NoProfile -NonInteractive -Command "$ErrorActionPreference='SilentlyContinue'; $i = Get-Item -LiteralPath $env:DAH_TARGET; [Console]::Out.WriteLine([string]$i.VersionInfo.FileVersion)" >"%PSOUT%" 2>nul
set "VS_RC=%ERRORLEVEL%"
set "VS_TMP="
if "%VS_RC%"=="0" if exist "%PSOUT%" for /f "usebackq delims=" %%V in ("%PSOUT%") do if not defined VS_TMP set "VS_TMP=%%V"
if exist "%PSOUT%" del /q "%PSOUT%" >nul 2>&1
set "VS_VER=desconhecida"
if defined VS_TMP set "VS_VER=%VS_TMP%"

"%PSEXE%" -NoLogo -NoProfile -NonInteractive -Command "$ErrorActionPreference='SilentlyContinue'; $s = Get-AuthenticodeSignature -LiteralPath $env:DAH_TARGET; [Console]::Out.WriteLine([string]$s.Status)" >"%PSOUT%" 2>nul
set "VS_RC=%ERRORLEVEL%"
set "VS_TMP="
if "%VS_RC%"=="0" if exist "%PSOUT%" for /f "usebackq delims=" %%S in ("%PSOUT%") do if not defined VS_TMP set "VS_TMP=%%S"
if exist "%PSOUT%" del /q "%PSOUT%" >nul 2>&1
set "VS_SIG=indisponivel"
if defined VS_TMP set "VS_SIG=%VS_TMP%"

set "DAH_TARGET="
exit /b 0


rem =====================================================================
rem  14. NOTIFICACAO DO EXPLORER (correcao 10)
rem =====================================================================
rem  Equivalente a SHChangeNotify(SHCNE_ASSOCCHANGED, ...). Disparada
rem  sempre que CNT_CHANGED for maior que zero, inclusive quando a unica
rem  alteracao tiver sido uma restauracao ou uma remocao da limpeza.
rem  O Explorer nunca e' reiniciado nem finalizado.

:NotificarExplorer
if %CNT_CHANGED% EQU 0 goto :NE_SemMudanca
if not defined PS_OK goto :NE_SemPowerShell
"%PSEXE%" -NoLogo -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; $q=[char]34; $sig='[DllImport(' + $q + 'shell32.dll' + $q + ')] public static extern void SHChangeNotify(uint wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);'; $t = Add-Type -MemberDefinition $sig -Name DAHNative -Namespace Win32 -PassThru; [Win32.DAHNative]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)" >nul 2>&1
set "NE_RC=%ERRORLEVEL%"
if not "%NE_RC%"=="0" goto :NE_Falha
call :LogOK "Explorer notificado (SHCNE_ASSOCCHANGED) apos %CNT_CHANGED% alteracao(oes)."
exit /b 0
:NE_Falha
call :LogW "Falha ao notificar o Explorer; as alteracoes ja confirmadas no registro permanecem validas."
exit /b 0
:NE_SemPowerShell
call :LogW "Explorer nao notificado: PowerShell nativo indisponivel."
exit /b 0
:NE_SemMudanca
call :LogI "Nenhuma alteracao efetiva nesta execucao; o Explorer nao precisou ser notificado."
exit /b 0


rem =====================================================================
rem  15. IDENTIDADE, SISTEMA, LOG E RESUMO
rem =====================================================================

:ColetarIdentidade
rem  Contas de servico tem um HKCU proprio, que nao e' o do usuario
rem  interativo; registrar associacoes ali nao produziria efeito visivel.
set "USER_ACCOUNT=%USERDOMAIN%\%USERNAME%"
set "USER_SID=indisponivel"
set "IS_SERVICE="
if not exist "%WHOAMI%" goto :CI_Classificar
for /f "usebackq tokens=1,2 delims=," %%A in (`"%WHOAMI%" /user /nh /fo csv 2^>nul`) do call :DefinirIdentidade %%A %%B
:CI_Classificar
if /i "%USER_SID%"=="S-1-5-18" set "IS_SERVICE=1"
if /i "%USER_SID%"=="S-1-5-19" set "IS_SERVICE=1"
if /i "%USER_SID%"=="S-1-5-20" set "IS_SERVICE=1"
if /i "%USERNAME%"=="SYSTEM" set "IS_SERVICE=1"
if /i "%USERNAME%"=="LOCAL SERVICE" set "IS_SERVICE=1"
if /i "%USERNAME%"=="NETWORK SERVICE" set "IS_SERVICE=1"
set "TIPO_CONTA=interativa"
if defined IS_SERVICE set "TIPO_CONTA=conta de servico"
call :LogI "Usuario..........: %USER_ACCOUNT%"
call :LogI "SID..............: %USER_SID%"
call :LogI "Tipo de conta....: %TIPO_CONTA%"
exit /b 0

:DefinirIdentidade
if not "%~1"=="" set "USER_ACCOUNT=%~1"
if not "%~2"=="" set "USER_SID=%~2"
exit /b 0

:ColetarSistema
set "WINVER=desconhecida"
for /f "delims=" %%V in ('ver 2^>nul') do set "WINVER=%%V"
set "ARQ=%PROCESSOR_ARCHITECTURE%"
if defined PROCESSOR_ARCHITEW6432 set "ARQ=%PROCESSOR_ARCHITEW6432% (processo 32 bits em Windows 64 bits)"
call :LogI "Windows..........: %WINVER%"
call :LogI "Arquitetura......: %ARQ%"
call :LogI "Pasta de apoio...: %LOGDIR%"
exit /b 0


:LogRaw
rem  Escrita segura em uma unica passagem de expansao: os niveis montam a
rem  mensagem e caem em :LogEscrever por goto, sem um "call" adicional,
rem  que faria uma segunda analise da linha e poderia mexer em um "%" do
rem  proprio texto. A substituicao de %%L acontece depois da analise do
rem  CMD, entao "&", "|", "<" ou ">" na mensagem nao quebram o comando, e
rem  o 2>nul vem antes do >> para que uma falha de redirecao fique
rem  silenciosa.
set "LOG_MSG=%~1"
goto :LogEscrever
:LogI
set "LOG_MSG=[INFO] %~1"
goto :LogEscrever
:LogOK
set "LOG_MSG=[OK] %~1"
goto :LogEscrever
:LogW
set /a CNT_WARN+=1
set "LOG_MSG=[AVISO] %~1"
goto :LogEscrever
:LogE
set /a CNT_ERR+=1
set "LOG_MSG=[ERRO] %~1"
goto :LogEscrever
:LogS
set "LOG_MSG=[RESUMO] %~1"
:LogEscrever
for /f "delims=" %%L in ("%DATE% %TIME% %LOG_MSG%") do 2>nul >>"%LOGFILE%" echo(%%L
exit /b 0


:EscreverResumo
rem  Prioridade dos codigos: 3 e 5 ja foram definidos antes; 6 encerra
rem  fora daqui. Restam 4 (falha de registro, backup ou restauracao),
rem  2 (nenhum aplicativo, decidido apos a limpeza), 1 (avisos) e 0.
if not "%EXITCODE%"=="0" goto :ER_Montar
if %CNT_ERR% GTR 0 set "EXITCODE=4"
if not "%EXITCODE%"=="0" goto :ER_Montar
if not defined SEVENZIP if not defined ADOBE set "EXITCODE=2"
if not "%EXITCODE%"=="0" goto :ER_Montar
if %CNT_WARN% GTR 0 set "EXITCODE=1"

:ER_Montar
set "R_7ZIP=nao encontrado"
if defined SEVENZIP set "R_7ZIP=encontrado"
set "R_ADOBE=nao encontrado"
if defined ADOBE set "R_ADOBE=encontrado"
set "R_FINAL=falha"
if "%EXITCODE%"=="0" set "R_FINAL=sucesso"
if "%EXITCODE%"=="1" set "R_FINAL=sucesso com avisos"
if "%EXITCODE%"=="2" set "R_FINAL=nenhum aplicativo encontrado"

call :LogRaw "------------------------------------------------------------"
call :LogS "7-Zip: %R_7ZIP%"
if defined SEVENZIP call :LogS "7-Zip: %SEVENZIP% (versao %SEVENZIP_VER%, assinatura %SEVENZIP_SIG%)"
call :LogS "Adobe: %R_ADOBE%"
if defined ADOBE call :LogS "Adobe: %ADOBE% (%ADOBE_KIND%, versao %ADOBE_VER%, assinatura %ADOBE_SIG%)"
call :LogS "Extensoes verificadas: %CNT_EXT%"
call :LogS "Valores alterados: %CNT_CHANGED%"
call :LogS "Valores ja corretos: %CNT_SAME%"
call :LogS "Restauracoes: %CNT_RESTORED%"
call :LogS "Remocoes: %CNT_REMOVED%"
call :LogS "Preservados por seguranca: %CNT_PRESERVED%"
call :LogS "Conflitos com UserChoice: %CNT_CONFLICT%"
call :LogS "Avisos: %CNT_WARN%"
call :LogS "Erros: %CNT_ERR%"
call :LogS "Codigo de saida: %EXITCODE%"
call :LogS "Resultado final: %R_FINAL%"
exit /b 0
