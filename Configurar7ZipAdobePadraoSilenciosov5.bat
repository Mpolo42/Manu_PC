@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Configuracao Silenciosa de Aplicativos Padrao (v5)

rem =====================================================================
rem  Configurar-7Zip-Adobe-Padrao-Silencioso-v5.bat
rem  (mesmo arquivo pode ser renomeado para Configurar-7Zip-Adobe-v5.bat)
rem
rem  Codificacao do arquivo: ASCII puro (7 bits), CRLF.
rem  Nao ha caracteres acentuados de proposito, para que o texto seja
rem  identico em qualquer pagina de codigo do Prompt de Comando
rem  (850, 437, 65001). Nenhum "chcp" e' executado.
rem
rem  O QUE ESTE SCRIPT FAZ
rem    - Detecta o 7-Zip (7zFM.exe) e o Adobe Reader/Acrobat.
rem    - Registra esses programas como MANIPULADORES das extensoes
rem      .zip .rar .7z .7zip (7-Zip) e .pdf (Adobe), somente em HKCU.
rem    - Registra tudo de forma verificada, idempotente e silenciosa.
rem    - Grava um log detalhado e devolve um codigo de saida coerente.
rem
rem  O QUE ESTE SCRIPT NAO FAZ (e por que)
rem    - Nao pede elevacao, nao usa runas, nao dispara UAC.
rem    - Nao grava em HKEY_LOCAL_MACHINE (apenas leitura, quando util).
rem      Motivo: HKLM exige administrador; todo o objetivo aqui e'
rem      funcionar em conta padrao. Alem disso, associacao de arquivo
rem      e' uma preferencia POR USUARIO, e o lugar correto dela e'
rem      HKCU\Software\Classes.
rem    - Nao toca em Program Files nem na pasta do Windows.
rem    - Nao instala, nao baixa e nao usa ferramentas externas
rem      (nada de SetUserFTA e similares).
rem    - Nao abre a tela de Configuracoes / Aplicativos padrao.
rem    - Nao usa "pause", nao faz perguntas, nao abre caixas de dialogo.
rem    - Nao reinicia nem finaliza o Windows Explorer.
rem
rem  USERCHOICE: POR QUE NUNCA E' ALTERADO
rem    A escolha efetiva do usuario fica em
rem      HKCU\...\Explorer\FileExts\<ext>\UserChoice
rem    e vem acompanhada de um valor "Hash" calculado pelo Windows a
rem    partir da extensao, do ProgId, do SID do usuario e de um segredo
rem    do sistema. Gravar UserChoice sem um Hash valido faz o Windows
rem    DESCARTAR a associacao e, em varios casos, voltar tudo para o
rem    aplicativo interno. Tentar reproduzir o Hash e' adulteracao de
rem    uma protecao do sistema.
rem    Por isso este script LE UserChoice apenas para diagnostico e
rem    NUNCA o cria, altera ou apaga - nem o seu Hash.
rem
rem  "MANIPULADOR REGISTRADO" NAO E' "APLICATIVO PADRAO EFETIVO"
rem    - Manipulador registrado = o programa aparece como opcao valida
rem      (ProgID, Applications\<exe>, OpenWithProgids, SupportedTypes)
rem      e e' oferecido em "Abrir com".
rem    - Associacao comum por usuario = valor padrao de
rem      HKCU\Software\Classes\<ext>. E' respeitada quando NAO existe
rem      UserChoice para aquela extensao.
rem    - Aplicativo padrao efetivo = o que UserChoice diz, quando ela
rem      existe. Sem UserChoice compativel, o padrao efetivo NAO pode
rem      ser comprovado, e o log jamais afirma que foi definido.
rem
rem  LOG
rem    %LOCALAPPDATA%\DefaultAppsHelper\status.log
rem    (rotacao em 1 MB para status.previous.log)
rem
rem  CODIGOS DE SAIDA
rem    0 = concluido sem erros
rem    1 = concluido com avisos (app ausente, conflito de UserChoice...)
rem    2 = nem 7-Zip nem Adobe encontrados
rem    3 = falha critica de log ou de acesso ao HKCU
rem    4 = uma ou mais gravacoes/verificacoes do registro falharam
rem    5 = recusado: execucao em conta de servico
rem    6 = outra instancia ja esta em execucao
rem =====================================================================


rem =====================================================================
rem  1. CONFIGURACAO
rem =====================================================================

set "SCRIPT_VERSION=5.0"
set "SCRIPT_FILE=%~f0"

rem  Preferencia do PDF: READER (Adobe Acrobat Reader primeiro) ou
rem  ACROBAT (Adobe Acrobat completo primeiro).
set "ADOBE_PREFERENCE=READER"

rem  ProgIDs proprios (fallback), criados somente quando o proprio
rem  instalador do aplicativo nao deixou um ProgID utilizavel.
set "ZIP_PROGID=SevenZip.PerUser"
set "PDF_PROGID=AdobeReader.PerUser"

rem  Extensoes tratadas.
set "ZIP_EXTS=.zip .rar .7z .7zip"
set "PDF_EXTS=.pdf"

rem  ProgIDs conhecidos (comparacao exata, sem diferenciar maiusculas).
set "ZIP_KNOWN_PROGIDS=SevenZip.PerUser 7-Zip.zip 7-Zip.rar 7-Zip.7z 7-Zip.7zip 7-Zip.001 7zFM.exe Applications\7zFM.exe"
set "PDF_KNOWN_PROGIDS=AdobeReader.PerUser AcroExch.Document AcroExch.Document.DC AcroExch.Document.11 AcroExch.Document.2015 Acrobat.Document.DC AcroRd32.Document Applications\AcroRd32.exe Applications\Acrobat.exe"

rem  Limite de rotacao do log, em bytes (1 MB).
set "LOG_MAX_BYTES=1048576"

rem  PCT1 guarda um "%1" literal. Ele e' usado para montar os comandos
rem  de abertura sem depender de expansao atrasada.
set "PCT1=%%1"

rem  Ferramentas do Windows sempre por caminho completo: nao confiamos
rem  no diretorio atual nem no PATH para binarios criticos.
set "SYS32=%SystemRoot%\System32"
set "REG=%SYS32%\reg.exe"
set "FINDSTR=%SYS32%\findstr.exe"
set "WHEREEXE=%SYS32%\where.exe"
set "WHOAMI=%SYS32%\whoami.exe"
set "PSEXE=%SYS32%\WindowsPowerShell\v1.0\powershell.exe"

rem  Raizes de programas (resolvidas sem usar "if defined" com
rem  parenteses no nome da variavel, o que quebra o parser do CMD).
set "PF=%ProgramFiles%"
set "PF86=%ProgramFiles(x86)%"
if not exist "%PF86%\" set "PF86="
set "PFW=%ProgramW6432%"
if not exist "%PFW%\" set "PFW="
if not exist "%PF%\" set "PF="

rem  Contadores globais.
set "CNT_EXT=0"
set "CNT_CHANGED=0"
set "CNT_SAME=0"
set "CNT_CONFLICT=0"
set "CNT_WARN=0"
set "CNT_ERR=0"

rem  Estado.
set "SEVENZIP="
set "SEVENZIP_SRC="
set "SEVENZIP_VER="
set "SEVENZIP_SIG="
set "ADOBE="
set "ADOBE_EXE_NAME="
set "ADOBE_KIND="
set "ADOBE_SRC="
set "ADOBE_VER="
set "ADOBE_SIG="
set "ZIP_PROGID_CREATED="
set "PDF_PROGID_CREATED="
set "EXITCODE=0"
set "LOCK_HELD="
set "ROTATE_WARN="
set "PS_OK="

set "LOGDIR=%LOCALAPPDATA%\DefaultAppsHelper"
set "LOGFILE=%LOGDIR%\status.log"
set "LOGPREV=%LOGDIR%\status.previous.log"
set "LOCKFILE=%LOGDIR%\instance.lock"
set "BACKUPKEY=HKCU\Software\DefaultAppsHelper\Backup"
set "SELFTESTKEY=HKCU\Software\DefaultAppsHelper\SelfTest"


rem =====================================================================
rem  2. INICIALIZACAO E 3. LOG / ROTACAO
rem =====================================================================

rem  Sem %LOCALAPPDATA% nao ha onde registrar nada: falha critica (3).
if not defined LOCALAPPDATA (
    set "EXITCODE=3"
    goto :SaidaSemLog
)

if not exist "%LOGDIR%\" md "%LOGDIR%" >nul 2>&1
if not exist "%LOGDIR%\" (
    set "EXITCODE=3"
    goto :SaidaSemLog
)

rem  Teste real de escrita no diretorio de log.
(echo teste)>"%LOGDIR%\write.test" 2>nul
if not exist "%LOGDIR%\write.test" (
    set "EXITCODE=3"
    goto :SaidaSemLog
)
del /q "%LOGDIR%\write.test" >nul 2>&1

rem  Rotacao antes de qualquer gravacao desta execucao.
call :RotateLog

call :LogRaw "============================================================"
call :LogI "Inicio - %SCRIPT_FILE%"
call :LogI "Versao do script: %SCRIPT_VERSION%"
call :LogI "Data/hora local: %DATE% %TIME%"
if defined ROTATE_WARN call :LogW "Falha ao rotacionar o log; a execucao continua."

rem =====================================================================
rem  4. VERIFICACAO DO AMBIENTE
rem =====================================================================

call :ColetarIdentidade
call :ColetarSistema

if defined IS_SERVICE (
    call :LogE "Conta de servico detectada (%USER_ACCOUNT% / %USER_SID%)."
    call :LogE "HKCU nesta conta NAO representa o usuario interativo."
    call :LogE "Execucao recusada para nao criar associacoes invisiveis."
    set "EXITCODE=5"
    goto :Resumo
)

rem  Teste de escrita em HKCU (chave propria, removida em seguida).
"%REG%" add "%SELFTESTKEY%" /v Probe /t REG_SZ /d ok /f >nul 2>&1
if errorlevel 1 goto :FalhaHKCU
"%REG%" query "%SELFTESTKEY%" /v Probe >nul 2>&1
if errorlevel 1 goto :FalhaHKCU
"%REG%" delete "%SELFTESTKEY%" /f >nul 2>&1
call :LogOK "HKCU gravavel (chave de teste criada e removida)."

if exist "%PSEXE%" set "PS_OK=1"
if not defined PS_OK call :LogW "PowerShell nativo nao encontrado em %PSEXE%; versao, assinatura e notificacao ao Explorer serao puladas."

rem =====================================================================
rem  5. BLOQUEIO DE INSTANCIA
rem =====================================================================
rem  O identificador 9 mantem o arquivo de bloqueio aberto em modo
rem  exclusivo durante toda a execucao. Se outra instancia ja o mantiver
rem  aberto, a redirecao falha e o bloco inteiro nao roda (codigo 6).
rem  Como o proprio Windows fecha o identificador quando o processo
rem  termina (inclusive apos uma interrupcao inesperada), nunca sobra um
rem  bloqueio "preso": o arquivo pode continuar no disco, mas nao estara
rem  mais bloqueado e a proxima execucao o reutiliza normalmente.

2>nul (
    9>"%LOCKFILE%" (
        set "LOCK_HELD=1"
        call :Main
    )
) || goto :InstanciaOcupada

goto :Resumo


:InstanciaOcupada
call :LogW "Outra instancia deste script ja esta em execucao; nada foi alterado."
set "EXITCODE=6"
goto :Resumo


:FalhaHKCU
call :LogE "Nao foi possivel gravar/ler a chave de teste em HKCU."
call :LogE "Sem acesso de escrita ao HKCU o script nao tem o que fazer."
set "EXITCODE=3"
goto :Resumo


rem =====================================================================
rem  13. RESUMO  /  14. ENCERRAMENTO
rem =====================================================================

:Resumo
call :EscreverResumo
rem  O arquivo de bloqueio so' e' removido pela instancia que o obteve.
rem  Assim uma execucao recusada (codigo 6) jamais apaga o bloqueio de
rem  quem esta trabalhando.
if defined LOCK_HELD if exist "%LOCKFILE%" del /q "%LOCKFILE%" >nul 2>&1
call :LogI "Fim da execucao. Codigo de saida: %EXITCODE%"
call :LogRaw "============================================================"
endlocal & exit /b %EXITCODE%

:SaidaSemLog
rem  Nao ha log disponivel: encerra em silencio com o codigo critico.
endlocal & exit /b %EXITCODE%


rem =====================================================================
rem  FLUXO PRINCIPAL (executado sob o bloqueio de instancia)
rem =====================================================================
rem  Esta rotina SEMPRE retorna 0. O resultado real vai para os
rem  contadores globais e para EXITCODE, calculado no resumo. Retornar
rem  sempre 0 e' necessario porque o operador "||" do bloco de bloqueio
rem  precisa distinguir "falhou a redirecao" de "o trabalho foi feito".

:Main
call :Detectar7Zip
call :DetectarAdobe
call :ValidarExecutaveis

if not defined SEVENZIP if not defined ADOBE (
    call :LogW "Nem 7-Zip nem Adobe foram encontrados; nada a registrar."
    exit /b 0
)

call :LimparRegistrosObsoletos
call :RegistrarZip
call :RegistrarPdf
call :NotificarExplorer
exit /b 0


rem =====================================================================
rem  6. DETECCAO DO 7-ZIP
rem =====================================================================
rem  Ordem de prioridade fixa; para no primeiro candidato valido.
rem  As consultas a HKLM sao SOMENTE LEITURA (reg query) e nunca
rem  solicitam privilegios administrativos.

:Detectar7Zip
if defined PF  call :TentarArquivo7z "%PF%\7-Zip\7zFM.exe"  "ProgramFiles"
if defined PFW call :TentarArquivo7z "%PFW%\7-Zip\7zFM.exe" "ProgramW6432"
if defined PF86 call :TentarArquivo7z "%PF86%\7-Zip\7zFM.exe" "ProgramFiles(x86)"
call :TentarArquivo7z "%LOCALAPPDATA%\Programs\7-Zip\7zFM.exe" "LOCALAPPDATA (instalacao por usuario)"

call :TentarRegistro7z "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\7zFM.exe" "" "App Paths (HKCU)"
call :TentarRegistro7z "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\7zFM.exe" "/reg:64" "App Paths (HKLM 64 bits)"
call :TentarRegistro7z "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\7zFM.exe" "/reg:32" "App Paths (HKLM 32 bits)"

rem  Chaves de desinstalacao: fonte apenas complementar.
call :TentarUninstall7z "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\7-Zip" "" "Uninstall (HKCU)"
call :TentarUninstall7z "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\7-Zip" "/reg:64" "Uninstall (HKLM 64 bits)"
call :TentarUninstall7z "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\7-Zip" "/reg:32" "Uninstall (HKLM 32 bits)"

rem  Ultimo recurso: PATH.
call :TentarWhere7z

if defined SEVENZIP (
    call :LogOK "7-Zip encontrado."
    call :LogI  "7-Zip - caminho..: %SEVENZIP%"
    call :LogI  "7-Zip - origem...: %SEVENZIP_SRC%"
    call :LogI  "7-Zip - executavel: 7zFM.exe"
) else (
    call :LogW "7-Zip nao encontrado; .zip .rar .7z .7zip nao serao alterados."
)
exit /b 0


:TentarArquivo7z
rem  %~1 = caminho candidato   %~2 = origem (texto para o log)
if defined SEVENZIP exit /b 0
if "%~1"=="" exit /b 0
call :ValidarExe "%~1" "7zFM.exe"
if errorlevel 1 exit /b 0
set "SEVENZIP=%~1"
set "SEVENZIP_SRC=%~2"
exit /b 0


:TentarRegistro7z
rem  %~1 = chave   %~2 = opcoes (/reg:64, /reg:32 ou vazio)   %~3 = origem
if defined SEVENZIP exit /b 0
call :LerValorRaw "%~1" "" "%~2"
if errorlevel 1 exit /b 0
call :PrepararCaminhoDoValor
call :NormalizarCaminho
if not defined NC_OUT exit /b 0
call :TentarArquivo7z "%NC_OUT%" "%~3"
exit /b 0


:TentarUninstall7z
rem  %~1 = chave de desinstalacao   %~2 = opcoes   %~3 = origem
if defined SEVENZIP exit /b 0
call :LerValorRaw "%~1" "InstallLocation" "%~2"
if errorlevel 1 goto :TU7_Icone
call :PrepararCaminhoDoValor
call :NormalizarCaminho
if defined NC_OUT call :TentarArquivo7z "%NC_OUT%\7zFM.exe" "%~3 (InstallLocation)"
if defined SEVENZIP exit /b 0
:TU7_Icone
call :LerValorRaw "%~1" "DisplayIcon" "%~2"
if errorlevel 1 exit /b 0
call :PrepararCaminhoDoValor
call :NormalizarCaminho
if not defined NC_OUT exit /b 0
call :TentarArquivo7z "%NC_OUT%" "%~3 (DisplayIcon)"
exit /b 0


:TentarWhere7z
if defined SEVENZIP exit /b 0
if not exist "%WHEREEXE%" exit /b 0
set "TW_PATH="
for /f "delims=" %%P in ('"%WHEREEXE%" 7zFM.exe 2^>nul') do if not defined TW_PATH set "TW_PATH=%%P"
if not defined TW_PATH exit /b 0
call :TentarArquivo7z "%TW_PATH%" "where.exe (PATH)"
exit /b 0


rem =====================================================================
rem  7. DETECCAO DO ADOBE READER / ACROBAT
rem =====================================================================
rem  ADOBE_PREFERENCE=READER  -> procura o Reader primeiro, Acrobat depois
rem  ADOBE_PREFERENCE=ACROBAT -> procura o Acrobat primeiro, Reader depois
rem  Nenhum caminho e' aceito so' porque apareceu no registro: o arquivo
rem  precisa existir e o nome final precisa ser exatamente
rem  AcroRd32.exe ou Acrobat.exe.

:DetectarAdobe
if /i "%ADOBE_PREFERENCE%"=="ACROBAT" goto :DA_AcrobatPrimeiro
call :ProcurarReader
call :ProcurarAcrobat
goto :DA_Resultado
:DA_AcrobatPrimeiro
call :ProcurarAcrobat
call :ProcurarReader
:DA_Resultado
set "ADOBE_FRIENDLY=Adobe Acrobat"
if /i "%ADOBE_KIND%"=="Reader" set "ADOBE_FRIENDLY=Adobe Acrobat Reader"
if defined ADOBE (
    call :LogOK "Adobe encontrado (%ADOBE_KIND%)."
    call :LogI  "Adobe - caminho...: %ADOBE%"
    call :LogI  "Adobe - origem....: %ADOBE_SRC%"
    call :LogI  "Adobe - executavel: %ADOBE_EXE_NAME%"
    call :LogI  "Adobe - preferencia configurada: %ADOBE_PREFERENCE%"
) else (
    call :LogW "Adobe Reader/Acrobat nao encontrado; .pdf nao sera alterado."
)
exit /b 0


:ProcurarReader
if defined ADOBE exit /b 0
if defined PF   call :TentarArquivoAdobe "%PF%\Adobe\Acrobat Reader\Reader\AcroRd32.exe"     "ProgramFiles"
if defined PF86 call :TentarArquivoAdobe "%PF86%\Adobe\Acrobat Reader\Reader\AcroRd32.exe"   "ProgramFiles(x86)"
if defined PFW  call :TentarArquivoAdobe "%PFW%\Adobe\Acrobat Reader\Reader\AcroRd32.exe"    "ProgramW6432"
if defined PF   call :TentarArquivoAdobe "%PF%\Adobe\Acrobat Reader DC\Reader\AcroRd32.exe"  "ProgramFiles (DC)"
if defined PF86 call :TentarArquivoAdobe "%PF86%\Adobe\Acrobat Reader DC\Reader\AcroRd32.exe" "ProgramFiles(x86) (DC)"
if defined PFW  call :TentarArquivoAdobe "%PFW%\Adobe\Acrobat Reader DC\Reader\AcroRd32.exe" "ProgramW6432 (DC)"
call :TentarArquivoAdobe "%LOCALAPPDATA%\Programs\Adobe\Acrobat Reader\Reader\AcroRd32.exe" "LOCALAPPDATA (instalacao por usuario)"
call :TentarRegistroAdobe "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\AcroRd32.exe" ""        "App Paths AcroRd32 (HKCU)"
call :TentarRegistroAdobe "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\AcroRd32.exe" "/reg:64" "App Paths AcroRd32 (HKLM 64 bits)"
call :TentarRegistroAdobe "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\AcroRd32.exe" "/reg:32" "App Paths AcroRd32 (HKLM 32 bits)"
call :TentarProdutoAdobe "HKLM\SOFTWARE\Adobe\Acrobat Reader" "/reg:64" "AcroRd32.exe" "Chave de produto Adobe (64 bits)"
call :TentarProdutoAdobe "HKLM\SOFTWARE\Adobe\Acrobat Reader" "/reg:32" "AcroRd32.exe" "Chave de produto Adobe (32 bits)"
call :TentarUninstallAdobe "/reg:64" "AcroRd32.exe" "Uninstall (HKLM 64 bits)"
call :TentarUninstallAdobe "/reg:32" "AcroRd32.exe" "Uninstall (HKLM 32 bits)"
call :TentarWhereAdobe "AcroRd32.exe"
exit /b 0


:ProcurarAcrobat
if defined ADOBE exit /b 0
if defined PF   call :TentarArquivoAdobe "%PF%\Adobe\Acrobat\Acrobat\Acrobat.exe"      "ProgramFiles"
if defined PF86 call :TentarArquivoAdobe "%PF86%\Adobe\Acrobat\Acrobat\Acrobat.exe"    "ProgramFiles(x86)"
if defined PFW  call :TentarArquivoAdobe "%PFW%\Adobe\Acrobat\Acrobat\Acrobat.exe"     "ProgramW6432"
if defined PF   call :TentarArquivoAdobe "%PF%\Adobe\Acrobat DC\Acrobat\Acrobat.exe"   "ProgramFiles (DC)"
if defined PF86 call :TentarArquivoAdobe "%PF86%\Adobe\Acrobat DC\Acrobat\Acrobat.exe" "ProgramFiles(x86) (DC)"
if defined PFW  call :TentarArquivoAdobe "%PFW%\Adobe\Acrobat DC\Acrobat\Acrobat.exe"  "ProgramW6432 (DC)"
call :TentarRegistroAdobe "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Acrobat.exe" ""        "App Paths Acrobat (HKCU)"
call :TentarRegistroAdobe "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Acrobat.exe" "/reg:64" "App Paths Acrobat (HKLM 64 bits)"
call :TentarRegistroAdobe "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Acrobat.exe" "/reg:32" "App Paths Acrobat (HKLM 32 bits)"
call :TentarProdutoAdobe "HKLM\SOFTWARE\Adobe\Adobe Acrobat" "/reg:64" "Acrobat.exe" "Chave de produto Adobe (64 bits)"
call :TentarProdutoAdobe "HKLM\SOFTWARE\Adobe\Adobe Acrobat" "/reg:32" "Acrobat.exe" "Chave de produto Adobe (32 bits)"
call :TentarUninstallAdobe "/reg:64" "Acrobat.exe" "Uninstall (HKLM 64 bits)"
call :TentarUninstallAdobe "/reg:32" "Acrobat.exe" "Uninstall (HKLM 32 bits)"
call :TentarWhereAdobe "Acrobat.exe"
exit /b 0


:TentarArquivoAdobe
rem  %~1 = caminho candidato   %~2 = origem
if defined ADOBE exit /b 0
if "%~1"=="" exit /b 0
set "TA_NAME=%~nx1"
set "TA_KIND="
if /i "%TA_NAME%"=="AcroRd32.exe" set "TA_KIND=Reader"
if /i "%TA_NAME%"=="Acrobat.exe" set "TA_KIND=Acrobat"
if not defined TA_KIND exit /b 0
call :ValidarExe "%~1" "%TA_NAME%"
if errorlevel 1 exit /b 0
set "ADOBE=%~1"
set "ADOBE_EXE_NAME=%TA_NAME%"
set "ADOBE_KIND=%TA_KIND%"
set "ADOBE_SRC=%~2"
exit /b 0


:TentarRegistroAdobe
rem  %~1 = chave   %~2 = opcoes   %~3 = origem
if defined ADOBE exit /b 0
call :LerValorRaw "%~1" "" "%~2"
if errorlevel 1 exit /b 0
call :PrepararCaminhoDoValor
call :NormalizarCaminho
if not defined NC_OUT exit /b 0
call :TentarArquivoAdobe "%NC_OUT%" "%~3"
exit /b 0


:TentarProdutoAdobe
rem  Fonte complementar: HKLM\SOFTWARE\Adobe\<produto>\<versao>\InstallPath
rem  %~1 = raiz   %~2 = opcoes   %~3 = executavel esperado   %~4 = origem
if defined ADOBE exit /b 0
for /f "delims=" %%K in ('"%REG%" query "%~1" %~2 2^>nul ^| "%FINDSTR%" /i /b /c:"HKEY_"') do call :ProdutoAdobeSub "%%K" "%~2" "%~3" "%~4"
exit /b 0

:ProdutoAdobeSub
if defined ADOBE exit /b 0
call :LerValorRaw "%~1\InstallPath" "" "%~2"
if errorlevel 1 exit /b 0
call :PrepararCaminhoDoValor
call :NormalizarCaminho
if not defined NC_OUT exit /b 0
call :TentarArquivoAdobe "%NC_OUT%\%~3" "%~4"
exit /b 0


:TentarUninstallAdobe
rem  Fonte complementar: procura o nome do executavel nos dados das
rem  chaves de desinstalacao (somente leitura).
rem  %~1 = opcoes   %~2 = executavel esperado   %~3 = origem
if defined ADOBE exit /b 0
set "TUA_LINE="
for /f "delims=" %%L in ('"%REG%" query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall" /s /f "%~2" /d /t REG_SZ %~1 2^>nul ^| "%FINDSTR%" /i /c:"REG_SZ"') do (set "TUA_LINE=%%L" & call :UninstallAdobeLinha "%~3")
exit /b 0

:UninstallAdobeLinha
rem  A linha bruta chega pela variavel global TUA_LINE (e nao como
rem  argumento) para nao quebrar o parser quando o dado contiver aspas.
if defined ADOBE exit /b 0
if not defined TUA_LINE exit /b 0
set "NC_TYPE="
rem  Remove as aspas ANTES de recortar o dado: assim a linha nunca perde
rem  o estado de citacao, mesmo que o valor contenha "&" ou parenteses.
set "TUA_N=%TUA_LINE:"=%"
set "NC_IN=%TUA_N:*REG_SZ    =%"
call :NormalizarCaminho
if not defined NC_OUT exit /b 0
call :TentarArquivoAdobe "%NC_OUT%" "%~1"
exit /b 0


:TentarWhereAdobe
if defined ADOBE exit /b 0
if not exist "%WHEREEXE%" exit /b 0
set "TW_PATH="
for /f "delims=" %%P in ('"%WHEREEXE%" %~1 2^>nul') do if not defined TW_PATH set "TW_PATH=%%P"
if not defined TW_PATH exit /b 0
call :TentarArquivoAdobe "%TW_PATH%" "where.exe (PATH)"
exit /b 0


rem =====================================================================
rem  8. VALIDACAO DOS EXECUTAVEIS
rem =====================================================================
rem  A versao e a assinatura sao apenas informativas. Uma assinatura
rem  ausente, desconhecida ou nao verificavel gera [AVISO] e NAO
rem  interrompe o registro. O aplicativo nunca e' executado aqui e
rem  nenhum arquivo de teste e' aberto.

:ValidarExecutaveis
if not defined SEVENZIP goto :VE_Adobe
call :ObterVersaoEAssinatura "%SEVENZIP%" "7-Zip"
set "SEVENZIP_VER=%VS_VER%"
set "SEVENZIP_SIG=%VS_SIG%"
call :LogI "7-Zip - versao...: %SEVENZIP_VER%"
call :RelatarAssinatura "7-Zip" "%SEVENZIP_SIG%"
:VE_Adobe
if not defined ADOBE exit /b 0
call :ObterVersaoEAssinatura "%ADOBE%" "Adobe"
set "ADOBE_VER=%VS_VER%"
set "ADOBE_SIG=%VS_SIG%"
call :LogI "Adobe - versao...: %ADOBE_VER%"
call :RelatarAssinatura "Adobe" "%ADOBE_SIG%"
exit /b 0


:RelatarAssinatura
rem  %~1 = rotulo   %~2 = status devolvido pelo Windows
if /i "%~2"=="Valid" goto :RA_Ok
call :LogW "%~1 - assinatura digital: %~2 (apenas aviso; o registro continua)."
exit /b 0
:RA_Ok
call :LogOK "%~1 - assinatura digital: Valid."
exit /b 0


:ObterVersaoEAssinatura
rem  %~1 = caminho do executavel   %~2 = rotulo
rem  Usa somente o PowerShell nativo do Windows, sem rede, sem modulos
rem  adicionais e sem -ExecutionPolicy Bypass: comandos passados com
rem  -Command nao sao afetados pela politica de execucao de scripts.
rem  O caminho vai por variavel de ambiente para evitar problemas de
rem  aspas e caracteres especiais na linha de comando.
set "VS_VER=nao consultada"
set "VS_SIG=nao consultada"
if not defined PS_OK exit /b 0
set "DAH_TARGET=%~1"
set "VS_TMP="
for /f "usebackq delims=" %%V in (`"%PSEXE%" -NoLogo -NoProfile -NonInteractive -Command "$ErrorActionPreference='SilentlyContinue'; $i=Get-Item -LiteralPath $env:DAH_TARGET; $i.VersionInfo.FileVersion" 2^>nul`) do if not defined VS_TMP set "VS_TMP=%%V"
set "VS_VER=desconhecida"
if defined VS_TMP set "VS_VER=%VS_TMP%"
set "VS_TMP="
for /f "usebackq delims=" %%S in (`"%PSEXE%" -NoLogo -NoProfile -NonInteractive -Command "$ErrorActionPreference='SilentlyContinue'; $s=Get-AuthenticodeSignature -LiteralPath $env:DAH_TARGET; $s.Status" 2^>nul`) do if not defined VS_TMP set "VS_TMP=%%S"
set "VS_SIG=indisponivel"
if defined VS_TMP set "VS_SIG=%VS_TMP%"
set "DAH_TARGET="
exit /b 0


rem =====================================================================
rem  REGISTROS OBSOLETOS DEIXADOS POR EXECUCOES ANTERIORES
rem =====================================================================
rem  Regras de seguranca:
rem   - so' e' removido o que este script cria (ProgIDs proprios);
rem   - nada de terceiros e' apagado;
rem   - UserChoice nunca e' tocado;
rem   - a restauracao so' acontece se o valor atual for exatamente o
rem     ProgID proprio e se existir backup confiavel.

:LimparRegistrosObsoletos
if not defined SEVENZIP call :LimparProgIdProprio "%ZIP_PROGID%" "%ZIP_EXTS%"
if not defined ADOBE call :LimparProgIdProprio "%PDF_PROGID%" "%PDF_EXTS%"
exit /b 0


:LimparProgIdProprio
rem  %~1 = ProgID proprio   %~2 = lista de extensoes
call :LerValorRaw "HKCU\Software\Classes\%~1\shell\open\command" "" ""
if errorlevel 1 exit /b 0
if not defined LVP_PIPE exit /b 0
set "EFC_PIPE=%LVP_PIPE%"
call :ExtrairExeDoComando
if not defined EFC_EXE (
    call :LogW "Nao foi possivel determinar o executavel de %~1; o registro foi mantido."
    exit /b 0
)
if exist "%EFC_EXE%" exit /b 0
call :LogW "%~1 aponta para um executavel inexistente; iniciando limpeza controlada."
call :LogI "%~1 - executavel ausente: %EFC_EXE%"
for %%E in (%~2) do call :RestaurarExtensao "%%E" "%~1"
"%REG%" delete "HKCU\Software\Classes\%~1" /f >nul 2>&1
if errorlevel 1 goto :LPP_Falha
call :LogOK "Removido o ProgID proprio HKCU\Software\Classes\%~1"
set /a CNT_CHANGED+=1
exit /b 0
:LPP_Falha
call :LogW "Nao foi possivel remover HKCU\Software\Classes\%~1; mantido."
exit /b 0


:RestaurarExtensao
rem  %~1 = extensao   %~2 = ProgID proprio
call :LerValorRaw "HKCU\Software\Classes\%~1" "" ""
set "RE_CUR="
if defined LVP_VALUE set "RE_CUR=%LVP_VALUE%"
set "EQ_A="
if defined RE_CUR set "EQ_A=%RE_CUR%"
set "EQ_B=%~2"
call :StrEqualCI
if errorlevel 1 goto :RE_NaoNosso

rem  O valor atual e' exatamente o nosso ProgID: podemos restaurar.
call :LerValorRaw "%BACKUPKEY%\%~1" "HadValue" ""
if errorlevel 1 goto :RE_SemBackup
set "RE_HAD="
if defined LVP_VALUE set "RE_HAD=%LVP_VALUE%"
if "%RE_HAD%"=="1" goto :RE_RestauraValor
if "%RE_HAD%"=="0" goto :RE_RemoveValor
goto :RE_SemBackup

:RE_RestauraValor
call :LerValorRaw "%BACKUPKEY%\%~1" "PreviousProgId" ""
if errorlevel 1 goto :RE_SemBackup
if not defined LVP_VALUE goto :RE_SemBackup
set "RAC_MODE=PLAIN"
set "RAC_DATA=%LVP_VALUE%"
call :RegAddChecked "HKCU\Software\Classes\%~1" "" "REG_SZ"
call :LogOK "%~1: valor padrao anterior restaurado a partir do backup."
goto :RE_OpenWith

:RE_RemoveValor
"%REG%" delete "HKCU\Software\Classes\%~1" /ve /f >nul 2>&1
if errorlevel 1 call :LogW "%~1: nao foi possivel remover o valor padrao criado por este script."
if not errorlevel 1 call :LogOK "%~1: valor padrao criado por este script removido (nao havia associacao anterior)."
goto :RE_OpenWith

:RE_SemBackup
call :LogW "%~1: sem backup confiavel; o valor padrao foi mantido como esta."
goto :RE_OpenWith

:RE_NaoNosso
if not defined RE_CUR call :LogI "%~1: nao ha associacao comum em HKCU para restaurar."
if defined RE_CUR call :LogW "%~1: o valor padrao em HKCU\Software\Classes nao pertence a este script; mantido sem alteracao."

:RE_OpenWith
"%REG%" query "HKCU\Software\Classes\%~1\OpenWithProgids" /v "%~2" >nul 2>&1
if errorlevel 1 exit /b 0
"%REG%" delete "HKCU\Software\Classes\%~1\OpenWithProgids" /v "%~2" /f >nul 2>&1
if errorlevel 1 call :LogW "%~1: nao foi possivel remover %~2 de OpenWithProgids."
if not errorlevel 1 call :LogOK "%~1: %~2 removido de OpenWithProgids."
exit /b 0


rem =====================================================================
rem  9. BACKUP DAS ASSOCIACOES
rem =====================================================================
rem  Guarda apenas o valor padrao de HKCU\Software\Classes\<ext>, ou
rem  seja, exatamente o que este script pode alterar. Nao ha exportacao
rem  de areas amplas do registro e nada alheio as extensoes tratadas.
rem  O backup e' criado UMA UNICA VEZ por extensao e nunca e'
rem  sobrescrito automaticamente em execucoes posteriores.

:CriarBackupExtensao
rem  %~1 = extensao
"%REG%" query "%BACKUPKEY%\%~1" /v HadValue >nul 2>&1
if not errorlevel 1 goto :CBE_JaExiste
call :LerValorRaw "HKCU\Software\Classes\%~1" "" ""
if errorlevel 1 goto :CBE_Sem
set "BK_HAD=1"
set "BK_VAL="
if defined LVP_VALUE set "BK_VAL=%LVP_VALUE%"
set "BK_TYPE=%LVP_TYPE%"
goto :CBE_Grava
:CBE_Sem
set "BK_HAD=0"
set "BK_VAL="
set "BK_TYPE=nenhum"
:CBE_Grava
"%REG%" add "%BACKUPKEY%\%~1" /v HadValue /t REG_SZ /d "%BK_HAD%" /f >nul 2>&1
if errorlevel 1 goto :CBE_Erro
if defined BK_VAL goto :CBE_GravaValor
"%REG%" add "%BACKUPKEY%\%~1" /v PreviousProgId /t REG_SZ /f >nul 2>&1
if errorlevel 1 goto :CBE_Erro
goto :CBE_ValorOk
:CBE_GravaValor
rem  A substituicao de %%D acontece depois da analise da linha pelo CMD,
rem  o que torna o valor seguro mesmo com "&", "(" ou ")".
for /f "delims=" %%D in ("%BK_VAL%") do "%REG%" add "%BACKUPKEY%\%~1" /v PreviousProgId /t REG_SZ /d "%%D" /f >nul 2>&1
if errorlevel 1 goto :CBE_Erro
:CBE_ValorOk
"%REG%" add "%BACKUPKEY%\%~1" /v ValueType /t REG_SZ /d "%BK_TYPE%" /f >nul 2>&1
"%REG%" add "%BACKUPKEY%\%~1" /v BackupDate /t REG_SZ /d "%DATE%" /f >nul 2>&1
"%REG%" add "%BACKUPKEY%\%~1" /v BackupTime /t REG_SZ /d "%TIME%" /f >nul 2>&1
"%REG%" add "%BACKUPKEY%\%~1" /v ScriptVersion /t REG_SZ /d "%SCRIPT_VERSION%" /f >nul 2>&1
if "%BK_HAD%"=="1" call :LogI "%~1: backup criado. Valor anterior (%BK_TYPE%): %BK_VAL%"
if "%BK_HAD%"=="0" call :LogI "%~1: backup criado. A extensao NAO possuia associacao comum em HKCU."
exit /b 0
:CBE_JaExiste
call :LogI "%~1: backup ja existente; preservado (nunca sobrescrito)."
exit /b 0
:CBE_Erro
call :LogE "%~1: falha ao gravar o backup em %BACKUPKEY%."
exit /b 0


rem =====================================================================
rem  10. REGISTRO DAS ASSOCIACOES - 7-ZIP
rem =====================================================================

:RegistrarZip
if not defined SEVENZIP exit /b 0
set "RAC_MODE=COMMAND"
set "RAC_EXE=%SEVENZIP%"
call :RegAddChecked "HKCU\Software\Classes\Applications\7zFM.exe\shell\open\command" "" "REG_SZ"
set "RAC_MODE=PLAIN"
set "RAC_DATA=7-Zip File Manager"
call :RegAddChecked "HKCU\Software\Classes\Applications\7zFM.exe" "FriendlyAppName" "REG_SZ"
for %%E in (%ZIP_EXTS%) do call :ProcessarExtZip "%%E"
exit /b 0


:GarantirProgIdZip
rem  ProgID proprio, criado apenas quando nao ha ProgID oficial util.
if defined ZIP_PROGID_CREATED exit /b 0
set "ZIP_PROGID_CREATED=1"
set "RAC_MODE=PLAIN"
set "RAC_DATA=Arquivo compactado (7-Zip)"
call :RegAddChecked "HKCU\Software\Classes\%ZIP_PROGID%" "" "REG_SZ"
set "RAC_MODE=ICON"
set "RAC_EXE=%SEVENZIP%"
call :RegAddChecked "HKCU\Software\Classes\%ZIP_PROGID%\DefaultIcon" "" "REG_SZ"
set "RAC_MODE=COMMAND"
set "RAC_EXE=%SEVENZIP%"
call :RegAddChecked "HKCU\Software\Classes\%ZIP_PROGID%\shell\open\command" "" "REG_SZ"
exit /b 0


:ProcessarExtZip
rem  %~1 = extensao
set /a CNT_EXT+=1
set "PZ_EXT=%~1"
call :LogRaw "------------------------------------------------------------"
call :LogI "%PZ_EXT%: verificacao do manipulador 7-Zip."

rem  Cada extensao e' avaliada isoladamente: nao se presume que o mesmo
rem  ProgID oficial sirva para todas.
set "VPO_PROGID=7-Zip%PZ_EXT%"
set "VPO_EXENAME=7zFM.exe"
call :VerificarProgIdOficial
set "PZ_PROGID=%ZIP_PROGID%"
if defined VPO_VALID set "PZ_PROGID=%VPO_PROGID%"
if defined VPO_VALID call :LogI "%PZ_EXT%: ProgID oficial valido detectado (%VPO_PROGID% -> %VPO_PATH%)."
if not defined VPO_VALID call :LogI "%PZ_EXT%: sem ProgID oficial utilizavel; sera usado o fallback %ZIP_PROGID%."
if not defined VPO_VALID call :GarantirProgIdZip

call :CriarBackupExtensao "%PZ_EXT%"

set "RAC_MODE=PLAIN"
set "RAC_DATA=%PZ_PROGID%"
call :RegAddChecked "HKCU\Software\Classes\%PZ_EXT%" "" "REG_SZ"

set "RAC_MODE=EMPTY"
set "RAC_DATA="
call :RegAddChecked "HKCU\Software\Classes\%PZ_EXT%\OpenWithProgids" "%PZ_PROGID%" "REG_SZ"

if defined ZIP_PROGID_CREATED call :AdicionarOpenWith "%PZ_EXT%" "%ZIP_PROGID%"

set "RAC_MODE=EMPTY"
set "RAC_DATA="
call :RegAddChecked "HKCU\Software\Classes\Applications\7zFM.exe\SupportedTypes" "%PZ_EXT%" "REG_SZ"

call :VerificarUserChoice "%PZ_EXT%" "%PZ_PROGID%" "%ZIP_KNOWN_PROGIDS%" "7-Zip"
exit /b 0


rem =====================================================================
rem  10b. REGISTRO DAS ASSOCIACOES - ADOBE
rem =====================================================================

:RegistrarPdf
if not defined ADOBE exit /b 0
set "RAC_MODE=COMMAND"
set "RAC_EXE=%ADOBE%"
call :RegAddChecked "HKCU\Software\Classes\Applications\%ADOBE_EXE_NAME%\shell\open\command" "" "REG_SZ"
set "RAC_MODE=PLAIN"
set "RAC_DATA=%ADOBE_FRIENDLY%"
call :RegAddChecked "HKCU\Software\Classes\Applications\%ADOBE_EXE_NAME%" "FriendlyAppName" "REG_SZ"
for %%E in (%PDF_EXTS%) do call :ProcessarExtPdf "%%E"
exit /b 0


:GarantirProgIdPdf
rem  Fallback proprio; funciona tanto para AcroRd32.exe quanto Acrobat.exe.
if defined PDF_PROGID_CREATED exit /b 0
set "PDF_PROGID_CREATED=1"
set "RAC_MODE=PLAIN"
set "RAC_DATA=Documento PDF (Adobe)"
call :RegAddChecked "HKCU\Software\Classes\%PDF_PROGID%" "" "REG_SZ"
set "RAC_MODE=ICON"
set "RAC_EXE=%ADOBE%"
call :RegAddChecked "HKCU\Software\Classes\%PDF_PROGID%\DefaultIcon" "" "REG_SZ"
set "RAC_MODE=COMMAND"
set "RAC_EXE=%ADOBE%"
call :RegAddChecked "HKCU\Software\Classes\%PDF_PROGID%\shell\open\command" "" "REG_SZ"
exit /b 0


:ProcessarExtPdf
set /a CNT_EXT+=1
set "PP_EXT=%~1"
call :LogRaw "------------------------------------------------------------"
call :LogI "%PP_EXT%: verificacao do manipulador Adobe."

set "PP_PROGID=%PDF_PROGID%"
set "VPO_VALID="
set "VPO_EXENAME=%ADOBE_EXE_NAME%"
for %%P in (%PDF_KNOWN_PROGIDS%) do call :TestarProgIdOficialPdf "%%P"
if defined VPO_VALID set "PP_PROGID=%VPO_PROGID%"
if defined VPO_VALID call :LogI "%PP_EXT%: ProgID oficial valido detectado (%VPO_PROGID% -> %VPO_PATH%)."
if not defined VPO_VALID call :LogI "%PP_EXT%: sem ProgID oficial utilizavel; sera usado o fallback %PDF_PROGID%."
if not defined VPO_VALID call :GarantirProgIdPdf

call :CriarBackupExtensao "%PP_EXT%"

set "RAC_MODE=PLAIN"
set "RAC_DATA=%PP_PROGID%"
call :RegAddChecked "HKCU\Software\Classes\%PP_EXT%" "" "REG_SZ"

set "RAC_MODE=EMPTY"
set "RAC_DATA="
call :RegAddChecked "HKCU\Software\Classes\%PP_EXT%\OpenWithProgids" "%PP_PROGID%" "REG_SZ"

if defined PDF_PROGID_CREATED call :AdicionarOpenWith "%PP_EXT%" "%PDF_PROGID%"

set "RAC_MODE=EMPTY"
set "RAC_DATA="
call :RegAddChecked "HKCU\Software\Classes\Applications\%ADOBE_EXE_NAME%\SupportedTypes" "%PP_EXT%" "REG_SZ"

call :VerificarUserChoice "%PP_EXT%" "%PP_PROGID%" "%PDF_KNOWN_PROGIDS%" "Adobe"
exit /b 0


:TestarProgIdOficialPdf
rem  Testa um ProgID conhecido do Adobe; ignora os nossos e os
rem  pseudo-ProgIDs de Applications.
if defined VPO_VALID exit /b 0
set "EQ_A=%~1"
set "EQ_B=%PDF_PROGID%"
call :StrEqualCI
if not errorlevel 1 exit /b 0
set "TPO_NAME=%~1"
if /i "%TPO_NAME:~0,13%"=="Applications\" exit /b 0
set "VPO_PROGID=%~1"
call :VerificarProgIdOficial
exit /b 0


:AdicionarOpenWith
rem  %~1 = extensao   %~2 = ProgID adicional
set "RAC_MODE=EMPTY"
set "RAC_DATA="
call :RegAddChecked "HKCU\Software\Classes\%~1\OpenWithProgids" "%~2" "REG_SZ"
exit /b 0


rem =====================================================================
rem  11. VERIFICACAO DE USERCHOICE (SOMENTE LEITURA)
rem =====================================================================
rem  Esta rotina LE UserChoice apenas para diagnostico. A chave e o seu
rem  valor Hash NUNCA sao criados, alterados ou removidos, e o Hash
rem  jamais e' calculado ou reproduzido: isso e' uma protecao do Windows.
rem  A comparacao usa uma lista explicita de ProgIDs conhecidos, o
rem  ProgID detectado e o ProgID proprio - nunca uma busca por
rem  fragmentos como "7z", "Adobe" ou "Acro".

:VerificarUserChoice
rem  %~1 = extensao  %~2 = ProgID registrado  %~3 = lista conhecida  %~4 = rotulo
call :LogOK "%~1: %~4 registrado como manipulador (ProgID: %~2)."
call :LerValorRaw "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\%~1\UserChoice" "ProgId" ""
if errorlevel 1 goto :VUC_Sem
set "VUC_CUR="
if defined LVP_VALUE set "VUC_CUR=%LVP_VALUE%"
if not defined VUC_CUR goto :VUC_Sem
set "VUC_MATCH="
set "EQ_B=%VUC_CUR%"
call :CompararProgId "%~2"
for %%P in (%~3) do call :CompararProgId "%%P"
if defined VUC_MATCH goto :VUC_Compativel
call :LogW "%~1: manipulador %~4 registrado, mas UserChoice continua apontando para outro aplicativo (%VUC_CUR%)."
call :LogW "%~1: aplicativo padrao efetivo NAO comprovado; o Windows protege UserChoice e este script nao a altera."
set /a CNT_CONFLICT+=1
exit /b 0
:VUC_Compativel
call :LogOK "%~1: UserChoice aponta para um ProgID reconhecido do %~4 (%VUC_CUR%)."
exit /b 0
:VUC_Sem
call :LogI "%~1: nao existe UserChoice; a associacao comum por usuario foi registrada."
call :LogI "%~1: sem UserChoice o Windows tende a usar HKCU\Software\Classes, mas o padrao efetivo nao pode ser comprovado por este script."
exit /b 0


:CompararProgId
rem  Comparacao exata, sem diferenciar maiusculas de minusculas.
rem  EQ_B ja contem o ProgId lido de UserChoice.
if defined VUC_MATCH exit /b 0
set "EQ_A=%~1"
call :StrEqualCI
if errorlevel 1 exit /b 0
set "VUC_MATCH=1"
exit /b 0


rem =====================================================================
rem  12. NOTIFICACAO DO EXPLORER
rem =====================================================================
rem  Equivalente a SHChangeNotify(SHCNE_ASSOCCHANGED, ...). Nao reinicia
rem  o Explorer. So' e' executada quando houve alteracao real. Uma falha
rem  aqui e' apenas [AVISO]: as gravacoes ja confirmadas no registro
rem  continuam validas.

:NotificarExplorer
if %CNT_CHANGED% EQU 0 goto :NE_SemMudanca
if not defined PS_OK goto :NE_SemPowerShell
"%PSEXE%" -NoLogo -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; $q=[char]34; $sig='[DllImport(' + $q + 'shell32.dll' + $q + ')] public static extern void SHChangeNotify(uint wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);'; $t = Add-Type -MemberDefinition $sig -Name DAHNative -Namespace Win32 -PassThru; [Win32.DAHNative]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)" >nul 2>&1
if errorlevel 1 goto :NE_Falha
call :LogOK "Explorer notificado (SHCNE_ASSOCCHANGED)."
exit /b 0
:NE_Falha
call :LogW "Falha ao notificar o Explorer; as alteracoes ja gravadas no registro permanecem validas."
exit /b 0
:NE_SemPowerShell
call :LogW "Explorer nao notificado: PowerShell nativo indisponivel."
exit /b 0
:NE_SemMudanca
call :LogI "Nenhuma alteracao efetiva nesta execucao; o Explorer nao precisou ser notificado."
exit /b 0


rem =====================================================================
rem  15. FUNCOES AUXILIARES
rem =====================================================================

rem ---------------------------------------------------------------------
rem  FUNCAO CENTRAL DE GRAVACAO NO REGISTRO
rem ---------------------------------------------------------------------
rem  Todas as gravacoes do script passam por aqui. Sempre em HKCU.
rem
rem  Parametros:
rem    %~1 = chave completa
rem    %~2 = nome do valor ("" = valor padrao)
rem    %~3 = tipo (REG_SZ)
rem  Dado (variavel global RAC_MODE, mais RAC_DATA ou RAC_EXE):
rem    PLAIN   -> o dado literal esta em RAC_DATA (sem aspas)
rem    EMPTY   -> valor de presenca, sem dado (OpenWithProgids, etc.)
rem    COMMAND -> monta  "<RAC_EXE>" "%1"
rem    ICON    -> monta  "<RAC_EXE>",0
rem  O dado nao viaja como argumento porque comandos como
rem  "<exe>" "%1" contem aspas e quebrariam a analise da linha.
rem
rem  Retorno: 0 = ja estava correto, 1 = gravado agora, 2 = erro.

:RegAddChecked
set "RAC_KEY=%~1"
set "RAC_NAME=%~2"
set "RAC_TYPE=%~3"
set "RAC_DESC=%~1 :: (padrao)"
if not "%~2"=="" set "RAC_DESC=%~1 :: %~2"

rem  RAC_CMP e' a forma usada apenas para COMPARAR. Nela as aspas ja
rem  aparecem como apostrofos, exatamente como nas leituras (LVP_CMP),
rem  de modo que nenhuma linha do script perca o estado de citacao.
set "RAC_CMP="
if /i "%RAC_MODE%"=="PLAIN" set "RAC_CMP=%RAC_DATA%"
if /i "%RAC_MODE%"=="COMMAND" for /f "tokens=1,2 delims=|" %%D in ("%RAC_EXE%|%PCT1%") do set "RAC_CMP='%%D' '%%E'"
if /i "%RAC_MODE%"=="ICON" for /f "delims=" %%D in ("%RAC_EXE%") do set "RAC_CMP='%%D',0"

call :LerValorRaw "%RAC_KEY%" "%RAC_NAME%" ""
if errorlevel 1 goto :RAC_Gravar
if /i "%RAC_MODE%"=="EMPTY" goto :RAC_JaCorreto
set "EQ_A="
set "EQ_B="
if defined LVP_CMP set "EQ_A=%LVP_CMP%"
if defined RAC_CMP set "EQ_B=%RAC_CMP%"
call :StrEqualCI
if errorlevel 1 goto :RAC_Gravar

:RAC_JaCorreto
set /a CNT_SAME+=1
call :LogI "Ja correto: %RAC_DESC%"
exit /b 0

:RAC_Gravar
rem  A substituicao das variaveis do FOR ocorre DEPOIS da analise da
rem  linha pelo CMD. Por isso caminhos com espacos, "&", "(" ou ")"
rem  chegam intactos ao reg.exe sem expansao atrasada.
rem  Protecoes contra chamadas mal formadas: um FOR sobre uma variavel
rem  vazia nao executaria nenhum comando e o erro passaria despercebido.
if /i "%RAC_MODE%"=="COMMAND" if not defined RAC_EXE goto :RAC_ErroParametro
if /i "%RAC_MODE%"=="ICON" if not defined RAC_EXE goto :RAC_ErroParametro
if /i "%RAC_MODE%"=="PLAIN" if not defined RAC_DATA goto :RAC_ErroParametro
if /i "%RAC_MODE%"=="COMMAND" goto :RAC_GravaComando
if /i "%RAC_MODE%"=="ICON" goto :RAC_GravaIcone
if /i "%RAC_MODE%"=="EMPTY" goto :RAC_GravaVazio
if "%RAC_NAME%"=="" goto :RAC_GravaPlainPadrao
for /f "delims=" %%D in ("%RAC_DATA%") do "%REG%" add "%RAC_KEY%" /v "%RAC_NAME%" /t %RAC_TYPE% /d "%%D" /f >nul 2>&1
goto :RAC_Verificar
:RAC_GravaPlainPadrao
for /f "delims=" %%D in ("%RAC_DATA%") do "%REG%" add "%RAC_KEY%" /ve /t %RAC_TYPE% /d "%%D" /f >nul 2>&1
goto :RAC_Verificar

:RAC_GravaComando
if "%RAC_NAME%"=="" goto :RAC_GravaComandoPadrao
for /f "tokens=1,2 delims=|" %%D in ("%RAC_EXE%|%PCT1%") do "%REG%" add "%RAC_KEY%" /v "%RAC_NAME%" /t %RAC_TYPE% /d "\"%%D\" \"%%E\"" /f >nul 2>&1
goto :RAC_Verificar
:RAC_GravaComandoPadrao
for /f "tokens=1,2 delims=|" %%D in ("%RAC_EXE%|%PCT1%") do "%REG%" add "%RAC_KEY%" /ve /t %RAC_TYPE% /d "\"%%D\" \"%%E\"" /f >nul 2>&1
goto :RAC_Verificar

:RAC_GravaIcone
for /f "delims=" %%D in ("%RAC_EXE%") do "%REG%" add "%RAC_KEY%" /ve /t %RAC_TYPE% /d "\"%%D\",0" /f >nul 2>&1
goto :RAC_Verificar

:RAC_GravaVazio
if "%RAC_NAME%"=="" goto :RAC_GravaVazioPadrao
"%REG%" add "%RAC_KEY%" /v "%RAC_NAME%" /t %RAC_TYPE% /f >nul 2>&1
goto :RAC_Verificar
:RAC_GravaVazioPadrao
"%REG%" add "%RAC_KEY%" /ve /t %RAC_TYPE% /f >nul 2>&1

:RAC_Verificar
if errorlevel 1 goto :RAC_ErroGravacao
call :LerValorRaw "%RAC_KEY%" "%RAC_NAME%" ""
if errorlevel 1 goto :RAC_ErroVerificacao
if /i "%RAC_MODE%"=="EMPTY" goto :RAC_Confirmado
set "EQ_A="
set "EQ_B="
if defined LVP_CMP set "EQ_A=%LVP_CMP%"
if defined RAC_CMP set "EQ_B=%RAC_CMP%"
call :StrEqualCI
if errorlevel 1 goto :RAC_ErroVerificacao
:RAC_Confirmado
set /a CNT_CHANGED+=1
call :LogOK "Gravado e verificado: %RAC_DESC%"
exit /b 1
:RAC_ErroGravacao
call :LogE "Falha ao executar reg add em: %RAC_DESC%"
exit /b 2
:RAC_ErroVerificacao
call :LogE "Gravacao NAO confirmada na releitura: %RAC_DESC%"
exit /b 2
:RAC_ErroParametro
call :LogE "Chamada interna invalida (modo %RAC_MODE% sem dado) em: %RAC_DESC%"
exit /b 2


rem ---------------------------------------------------------------------
rem  LEITURA DE VALOR DO REGISTRO (somente leitura; HKLM tambem, sem
rem  qualquer necessidade de privilegio administrativo)
rem ---------------------------------------------------------------------
rem  %~1 = chave   %~2 = nome ("" = valor padrao)   %~3 = opcoes extras
rem  Saidas:
rem    LVP_FOUND  1 quando o valor existe (mesmo com dado vazio)
rem    LVP_TYPE   REG_SZ ou REG_EXPAND_SZ
rem    LVP_VALUE  dado com as aspas REMOVIDAS      (caminhos)
rem    LVP_CMP    dado com as aspas trocadas por ' (comparacoes)
rem    LVP_PIPE   dado com as aspas trocadas por | (linhas de comando)
rem  Nenhuma das tres formas contem aspas: assim o CMD nunca perde o
rem  estado de citacao e caracteres como "&" continuam protegidos.
rem  Retorno: 0 = existe, 1 = nao existe.

:LerValorRaw
set "LVP_FOUND="
set "LVP_TYPE="
set "LVP_VALUE="
set "LVP_CMP="
set "LVP_PIPE="
set "LVP_LINE="
set "LVP_PADRAO="
if "%~2"=="" goto :LVR_Padrao
for /f "delims=" %%L in ('"%REG%" query "%~1" /v "%~2" %~3 2^>nul ^| "%FINDSTR%" /i /c:"REG_SZ" /c:"REG_EXPAND_SZ"') do set "LVP_LINE=%%L"
goto :LVR_Analisa
:LVR_Padrao
set "LVP_PADRAO=1"
for /f "delims=" %%L in ('"%REG%" query "%~1" /ve %~3 2^>nul ^| "%FINDSTR%" /i /c:"REG_SZ" /c:"REG_EXPAND_SZ"') do set "LVP_LINE=%%L"
:LVR_Analisa
if not defined LVP_LINE exit /b 1
set "LVP_FOUND=1"
set "LVP_N=%LVP_LINE:"=%"
set "LVP_Q=%LVP_LINE:"='%"
set "LVP_P=%LVP_LINE:"=|%"
set "LVP_T=%LVP_N:*REG_EXPAND_SZ    =%"
set "EQ_A="
set "EQ_B="
if defined LVP_T set "EQ_A=%LVP_T%"
if defined LVP_N set "EQ_B=%LVP_N%"
call :StrEqualCI
if errorlevel 1 goto :LVR_Expand
set "LVP_TYPE=REG_SZ"
set "LVP_VALUE=%LVP_N:*REG_SZ    =%"
set "LVP_CMP=%LVP_Q:*REG_SZ    =%"
set "LVP_PIPE=%LVP_P:*REG_SZ    =%"
goto :LVR_Final
:LVR_Expand
set "LVP_TYPE=REG_EXPAND_SZ"
set "LVP_VALUE=%LVP_N:*REG_EXPAND_SZ    =%"
set "LVP_CMP=%LVP_Q:*REG_EXPAND_SZ    =%"
set "LVP_PIPE=%LVP_P:*REG_EXPAND_SZ    =%"

:LVR_Final
rem  Quando a chave existe mas NAO tem valor padrao, o reg.exe imprime
rem  um texto entre parenteses, traduzido conforme o idioma do Windows
rem  ("(value not set)", "(valor nao definido)"...). Como nenhum ProgID
rem  real comeca com "(", esse caso e' tratado como valor inexistente,
rem  de forma independente do idioma.
if not defined LVP_PADRAO exit /b 0
if not defined LVP_VALUE exit /b 0
if not "%LVP_VALUE:~0,1%"=="(" exit /b 0
set "LVP_FOUND="
set "LVP_TYPE="
set "LVP_VALUE="
set "LVP_CMP="
set "LVP_PIPE="
exit /b 1


:PrepararCaminhoDoValor
rem  Copia com seguranca o resultado de :LerValorRaw para :NormalizarCaminho
set "NC_IN="
set "NC_TYPE="
if defined LVP_VALUE set "NC_IN=%LVP_VALUE%"
if defined LVP_TYPE set "NC_TYPE=%LVP_TYPE%"
exit /b 0


:StrEqualCI
rem  Compara EQ_A e EQ_B sem diferenciar maiusculas de minusculas.
rem  Os dois valores chegam SEM aspas (as rotinas de leitura ja as
rem  neutralizam), o que impede a quebra do interpretador do CMD.
rem  Retorno: 0 = iguais, 1 = diferentes.
set "EQ_NA=#"
set "EQ_NB=#"
if defined EQ_A set "EQ_NA=#%EQ_A%"
if defined EQ_B set "EQ_NB=#%EQ_B%"
if /i "%EQ_NA%"=="%EQ_NB%" exit /b 0
exit /b 1


:NormalizarCaminho
rem  Entrada: NC_IN (valor bruto, ja sem aspas), NC_TYPE
rem  Saida:   NC_OUT (caminho limpo) ou vazio
set "NC_OUT="
if not defined NC_IN exit /b 1
set "NC_TMP=%NC_IN%"
set "NC_TMP=%NC_TMP:"=%"
rem  Expande %VARIAVEIS% quando o valor lido era REG_EXPAND_SZ.
rem  O "call set" com percentuais simples faz a segunda passagem de
rem  analise: a primeira injeta o texto bruto (por exemplo
rem  %ProgramFiles%\7-Zip\7zFM.exe) e o CALL o reinterpreta, expandindo
rem  a variavel de ambiente. O valor ja esta sem aspas, entao a linha
rem  nunca perde o estado de citacao.
if /i "%NC_TYPE%"=="REG_EXPAND_SZ" call set "NC_TMP=%NC_TMP%"
call :TirarEspacosFinais
if not defined NC_TMP exit /b 1
if exist "%NC_TMP%" goto :NC_Pronto
rem  Descarta um sufixo do tipo ",0" (DefaultIcon / DisplayIcon).
for /f "tokens=1 delims=," %%A in ("%NC_TMP%") do set "NC_TMP=%%A"
call :TirarEspacosFinais
:NC_Pronto
if not defined NC_TMP exit /b 1
set "NC_OUT=%NC_TMP%"
exit /b 0


:TirarEspacosFinais
if not defined NC_TMP exit /b 0
if not "%NC_TMP:~-1%"==" " exit /b 0
set "NC_TMP=%NC_TMP:~0,-1%"
goto :TirarEspacosFinais


:ValidarExe
rem  %~1 = caminho   %~2 = nome esperado do executavel
rem  Rejeita vazios, diretorios, arquivos inexistentes e nomes diferentes.
if "%~1"=="" exit /b 1
if exist "%~1\" exit /b 1
if not exist "%~1" exit /b 1
if /i not "%~nx1"=="%~2" exit /b 1
exit /b 0


:ExtrairExeDoComando
rem  Entrada: EFC_PIPE (linha de comando com as aspas trocadas por |)
rem  Saida:   EFC_EXE
set "EFC_EXE="
if not defined EFC_PIPE exit /b 1
set "EFC_HEAD="
for /f "tokens=1 delims=|" %%A in ("%EFC_PIPE%") do set "EFC_HEAD=%%A"
if not defined EFC_HEAD exit /b 1
if exist "%EFC_HEAD%" goto :EFC_Normaliza
rem  Comando sem aspas: usa o primeiro token antes de um espaco.
for /f "tokens=1 delims= " %%A in ("%EFC_HEAD%") do set "EFC_HEAD=%%A"
:EFC_Normaliza
set "NC_IN=%EFC_HEAD%"
set "NC_TYPE="
call :NormalizarCaminho
if not defined NC_OUT exit /b 1
set "EFC_EXE=%NC_OUT%"
exit /b 0


:VerificarProgIdOficial
rem  Entrada: VPO_PROGID, VPO_EXENAME
rem  Saida:   VPO_VALID=1 e VPO_PATH
rem  "Valido e completo" significa: existe shell\open\command e ele
rem  aponta para um executavel que EXISTE e tem o nome esperado. Um
rem  ProgID nunca e' aceito so' porque a chave existe no registro.
set "VPO_VALID="
set "VPO_PATH="
call :LerValorRaw "HKCU\Software\Classes\%VPO_PROGID%\shell\open\command" "" ""
if not errorlevel 1 goto :VPO_Tem
call :LerValorRaw "HKLM\Software\Classes\%VPO_PROGID%\shell\open\command" "" "/reg:64"
if not errorlevel 1 goto :VPO_Tem
call :LerValorRaw "HKLM\Software\Classes\%VPO_PROGID%\shell\open\command" "" "/reg:32"
if not errorlevel 1 goto :VPO_Tem
exit /b 1
:VPO_Tem
if not defined LVP_PIPE exit /b 1
set "EFC_PIPE=%LVP_PIPE%"
call :ExtrairExeDoComando
if not defined EFC_EXE exit /b 1
call :ValidarExe "%EFC_EXE%" "%VPO_EXENAME%"
if errorlevel 1 exit /b 1
set "VPO_VALID=1"
set "VPO_PATH=%EFC_EXE%"
exit /b 0


rem ---------------------------------------------------------------------
rem  IDENTIDADE, SISTEMA, LOG E RESUMO
rem ---------------------------------------------------------------------

:ColetarIdentidade
rem  Contas de servico (SYSTEM, LOCAL SERVICE, NETWORK SERVICE) tem um
rem  HKCU proprio, que NAO e' o do usuario interativo. Registrar
rem  associacoes ali nao produziria nenhum efeito visivel e ainda
rem  sujaria um perfil de sistema. Por isso a execucao e' recusada.
set "USER_ACCOUNT=%USERDOMAIN%\%USERNAME%"
set "USER_SID=indisponivel"
set "IS_SERVICE="
if not exist "%WHOAMI%" goto :CI_Classifica
for /f "usebackq tokens=1,2 delims=," %%A in (`"%WHOAMI%" /user /nh /fo csv 2^>nul`) do call :DefinirIdentidade %%A %%B
:CI_Classifica
if /i "%USER_SID%"=="S-1-5-18" set "IS_SERVICE=1"
if /i "%USER_SID%"=="S-1-5-19" set "IS_SERVICE=1"
if /i "%USER_SID%"=="S-1-5-20" set "IS_SERVICE=1"
if /i "%USERNAME%"=="SYSTEM" set "IS_SERVICE=1"
if /i "%USERNAME%"=="LOCAL SERVICE" set "IS_SERVICE=1"
if /i "%USERNAME%"=="NETWORK SERVICE" set "IS_SERVICE=1"
set "TIPO_CONTA=interativa"
if defined IS_SERVICE set "TIPO_CONTA=conta de servico"
call :LogI "Usuario.........: %USER_ACCOUNT%"
call :LogI "SID.............: %USER_SID%"
call :LogI "Tipo de conta...: %TIPO_CONTA%"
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
call :LogI "Windows.........: %WINVER%"
call :LogI "Arquitetura.....: %ARQ%"
call :LogI "Pasta de apoio..: %LOGDIR%"
exit /b 0


:RotateLog
rem  Mantem no maximo o log atual e um anterior.
if not exist "%LOGFILE%" exit /b 0
set "LOGSIZE=0"
for %%F in ("%LOGFILE%") do set "LOGSIZE=%%~zF"
if not defined LOGSIZE exit /b 0
if %LOGSIZE% LSS %LOG_MAX_BYTES% exit /b 0
if exist "%LOGPREV%" del /q "%LOGPREV%" >nul 2>&1
move /y "%LOGFILE%" "%LOGPREV%" >nul 2>&1
if errorlevel 1 set "ROTATE_WARN=1"
exit /b 0


:LogRaw
rem  Escrita segura no log: a substituicao de %%L acontece DEPOIS da
rem  analise da linha pelo CMD, portanto "&", "|", "<" ou ">" dentro da
rem  mensagem nao quebram o comando e nao e' preciso expansao atrasada.
for /f "delims=" %%L in ("%DATE% %TIME% %~1") do >>"%LOGFILE%" echo(%%L
exit /b 0

:LogI
call :LogRaw "[INFO] %~1"
exit /b 0

:LogOK
call :LogRaw "[OK] %~1"
exit /b 0

:LogW
set /a CNT_WARN+=1
call :LogRaw "[AVISO] %~1"
exit /b 0

:LogE
set /a CNT_ERR+=1
call :LogRaw "[ERRO] %~1"
exit /b 0

:LogS
call :LogRaw "[RESUMO] %~1"
exit /b 0


:EscreverResumo
rem  Define o codigo de saida quando ainda nao houve falha critica
rem  (3, 5 e 6 sao definidos antes e tem prioridade).
if not "%EXITCODE%"=="0" goto :ER_Monta
if %CNT_ERR% GTR 0 set "EXITCODE=4"
if not "%EXITCODE%"=="0" goto :ER_Monta
if not defined SEVENZIP if not defined ADOBE set "EXITCODE=2"
if not "%EXITCODE%"=="0" goto :ER_Monta
if %CNT_WARN% GTR 0 set "EXITCODE=1"

:ER_Monta
set "R_7ZIP=nao encontrado"
if defined SEVENZIP set "R_7ZIP=encontrado"
set "R_ADOBE=nao encontrado"
if defined ADOBE set "R_ADOBE=encontrado"
set "R_FINAL=falha"
if "%EXITCODE%"=="0" set "R_FINAL=sucesso"
if "%EXITCODE%"=="1" set "R_FINAL=sucesso com avisos"

call :LogRaw "------------------------------------------------------------"
call :LogS "7-Zip: %R_7ZIP%"
if defined SEVENZIP call :LogS "7-Zip: %SEVENZIP% (versao %SEVENZIP_VER%, assinatura %SEVENZIP_SIG%)"
call :LogS "Adobe: %R_ADOBE%"
if defined ADOBE call :LogS "Adobe: %ADOBE% (%ADOBE_KIND%, versao %ADOBE_VER%, assinatura %ADOBE_SIG%)"
call :LogS "Extensoes verificadas: %CNT_EXT%"
call :LogS "Valores alterados: %CNT_CHANGED%"
call :LogS "Valores ja corretos: %CNT_SAME%"
call :LogS "Conflitos com UserChoice: %CNT_CONFLICT%"
call :LogS "Avisos: %CNT_WARN%"
call :LogS "Erros: %CNT_ERR%"
call :LogS "Codigo de saida: %EXITCODE%"
call :LogS "Resultado final: %R_FINAL%"
exit /b 0
