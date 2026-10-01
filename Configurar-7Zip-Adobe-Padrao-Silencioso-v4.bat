@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Configuracao Silenciosa de Aplicativos Padrao

rem =====================================================================
rem Configurar-7Zip-Adobe-Padrao-Silencioso-v4.bat
rem
rem SEM ELEVACAO DE ADMINISTRADOR
rem SEM JANELA DE SELECAO
rem SEM ABRIR CONFIGURACOES
rem
rem 7-Zip:
rem   .zip
rem   .rar
rem   .7z
rem   .7zip
rem
rem Adobe Acrobat Reader / Acrobat:
rem   .pdf
rem
rem Importante:
rem O Windows 11 protege a escolha efetiva do usuario em UserChoice.
rem Este script NAO remove, NAO adultera e NAO tenta recalcular o hash
rem protegido. Ele registra os handlers no escopo HKCU e deixa o Windows
rem usa-los automaticamente quando nao houver um UserChoice conflitante.
rem
rem Log:
rem   %LOCALAPPDATA%\DefaultAppsHelper\status.log
rem =====================================================================

set "SEVENZIP="
set "ADOBE="
set "ADOBE_EXE_NAME="
set "ZIP_PROGID=SevenZip.PerUser"
set "PDF_PROGID=AdobeReader.PerUser"

set "LOGDIR=%LOCALAPPDATA%\DefaultAppsHelper"
set "LOGFILE=%LOGDIR%\status.log"

if not exist "%LOGDIR%" mkdir "%LOGDIR%" >nul 2>&1

call :Log "============================================================"
call :Log "Inicio da verificacao"

rem =====================================================================
rem 1. DETECTAR 7-ZIP
rem =====================================================================

if exist "%ProgramFiles%\7-Zip\7zFM.exe" (
    set "SEVENZIP=%ProgramFiles%\7-Zip\7zFM.exe"
)

if not defined SEVENZIP if defined ProgramFiles(x86) (
    if exist "%ProgramFiles(x86)%\7-Zip\7zFM.exe" (
        set "SEVENZIP=%ProgramFiles(x86)%\7-Zip\7zFM.exe"
    )
)

if not defined SEVENZIP (
    if exist "%LOCALAPPDATA%\Programs\7-Zip\7zFM.exe" (
        set "SEVENZIP=%LOCALAPPDATA%\Programs\7-Zip\7zFM.exe"
    )
)

if not defined SEVENZIP (
    for /f "tokens=2,*" %%A in ('reg query "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\7zFM.exe" /ve 2^>nul ^| find /i "REG_SZ"') do (
        if exist "%%B" set "SEVENZIP=%%B"
    )
)

if not defined SEVENZIP (
    for /f "tokens=2,*" %%A in ('reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\7zFM.exe" /ve 2^>nul ^| find /i "REG_SZ"') do (
        if exist "%%B" set "SEVENZIP=%%B"
    )
)

rem =====================================================================
rem 2. DETECTAR ADOBE ACROBAT READER / ACROBAT
rem =====================================================================

rem Prioriza Reader
if defined ProgramFiles(x86) (
    if exist "%ProgramFiles(x86)%\Adobe\Acrobat Reader\Reader\AcroRd32.exe" (
        set "ADOBE=%ProgramFiles(x86)%\Adobe\Acrobat Reader\Reader\AcroRd32.exe"
        set "ADOBE_EXE_NAME=AcroRd32.exe"
    )
)

if not defined ADOBE (
    if exist "%ProgramFiles%\Adobe\Acrobat Reader\Reader\AcroRd32.exe" (
        set "ADOBE=%ProgramFiles%\Adobe\Acrobat Reader\Reader\AcroRd32.exe"
        set "ADOBE_EXE_NAME=AcroRd32.exe"
    )
)

rem Compatibilidade com Reader DC
if not defined ADOBE if defined ProgramFiles(x86) (
    if exist "%ProgramFiles(x86)%\Adobe\Acrobat Reader DC\Reader\AcroRd32.exe" (
        set "ADOBE=%ProgramFiles(x86)%\Adobe\Acrobat Reader DC\Reader\AcroRd32.exe"
        set "ADOBE_EXE_NAME=AcroRd32.exe"
    )
)

if not defined ADOBE (
    if exist "%ProgramFiles%\Adobe\Acrobat Reader DC\Reader\AcroRd32.exe" (
        set "ADOBE=%ProgramFiles%\Adobe\Acrobat Reader DC\Reader\AcroRd32.exe"
        set "ADOBE_EXE_NAME=AcroRd32.exe"
    )
)

if not defined ADOBE (
    for /f "tokens=2,*" %%A in ('reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\AcroRd32.exe" /ve 2^>nul ^| find /i "REG_SZ"') do (
        if exist "%%B" (
            set "ADOBE=%%B"
            set "ADOBE_EXE_NAME=AcroRd32.exe"
        )
    )
)

if not defined ADOBE (
    for /f "tokens=2,*" %%A in ('reg query "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\AcroRd32.exe" /ve 2^>nul ^| find /i "REG_SZ"') do (
        if exist "%%B" (
            set "ADOBE=%%B"
            set "ADOBE_EXE_NAME=AcroRd32.exe"
        )
    )
)

rem Fallback para Acrobat.exe
if not defined ADOBE if defined ProgramFiles(x86) (
    if exist "%ProgramFiles(x86)%\Adobe\Acrobat\Acrobat\Acrobat.exe" (
        set "ADOBE=%ProgramFiles(x86)%\Adobe\Acrobat\Acrobat\Acrobat.exe"
        set "ADOBE_EXE_NAME=Acrobat.exe"
    )
)

if not defined ADOBE (
    if exist "%ProgramFiles%\Adobe\Acrobat\Acrobat\Acrobat.exe" (
        set "ADOBE=%ProgramFiles%\Adobe\Acrobat\Acrobat\Acrobat.exe"
        set "ADOBE_EXE_NAME=Acrobat.exe"
    )
)

if not defined ADOBE (
    for /f "tokens=2,*" %%A in ('reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Acrobat.exe" /ve 2^>nul ^| find /i "REG_SZ"') do (
        if exist "%%B" (
            set "ADOBE=%%B"
            set "ADOBE_EXE_NAME=Acrobat.exe"
        )
    )
)

rem =====================================================================
rem 3. REGISTRAR 7-ZIP NO HKCU
rem =====================================================================

if defined SEVENZIP (
    call :Log "7-Zip encontrado: %SEVENZIP%"

    reg add "HKCU\Software\Classes\%ZIP_PROGID%" /ve /t REG_SZ /d "7-Zip File Manager" /f >nul 2>&1
    reg add "HKCU\Software\Classes\%ZIP_PROGID%\DefaultIcon" /ve /t REG_SZ /d "\"%SEVENZIP%\",0" /f >nul 2>&1
    reg add "HKCU\Software\Classes\%ZIP_PROGID%\shell\open\command" /ve /t REG_SZ /d "\"%SEVENZIP%\" \"%%1\"" /f >nul 2>&1

    reg add "HKCU\Software\Classes\Applications\7zFM.exe\shell\open\command" /ve /t REG_SZ /d "\"%SEVENZIP%\" \"%%1\"" /f >nul 2>&1

    for %%E in (.zip .rar .7z .7zip) do (
        reg add "HKCU\Software\Classes\%%E" /ve /t REG_SZ /d "%ZIP_PROGID%" /f >nul 2>&1
        reg add "HKCU\Software\Classes\%%E\OpenWithProgids" /v "%ZIP_PROGID%" /t REG_SZ /d "" /f >nul 2>&1
        reg add "HKCU\Software\Classes\Applications\7zFM.exe\SupportedTypes" /v "%%E" /t REG_SZ /d "" /f >nul 2>&1

        call :Check7Zip "%%E"
    )
) else (
    call :Log "7-Zip nao encontrado. Nenhuma alteracao para arquivos compactados."
)

rem =====================================================================
rem 4. REGISTRAR ADOBE NO HKCU
rem =====================================================================

if defined ADOBE (
    call :Log "Adobe encontrado: %ADOBE%"

    reg add "HKCU\Software\Classes\%PDF_PROGID%" /ve /t REG_SZ /d "Adobe PDF" /f >nul 2>&1
    reg add "HKCU\Software\Classes\%PDF_PROGID%\DefaultIcon" /ve /t REG_SZ /d "\"%ADOBE%\",0" /f >nul 2>&1
    reg add "HKCU\Software\Classes\%PDF_PROGID%\shell\open\command" /ve /t REG_SZ /d "\"%ADOBE%\" \"%%1\"" /f >nul 2>&1

    if defined ADOBE_EXE_NAME (
        reg add "HKCU\Software\Classes\Applications\%ADOBE_EXE_NAME%\shell\open\command" /ve /t REG_SZ /d "\"%ADOBE%\" \"%%1\"" /f >nul 2>&1
        reg add "HKCU\Software\Classes\Applications\%ADOBE_EXE_NAME%\SupportedTypes" /v ".pdf" /t REG_SZ /d "" /f >nul 2>&1
    )

    reg add "HKCU\Software\Classes\.pdf" /ve /t REG_SZ /d "%PDF_PROGID%" /f >nul 2>&1
    reg add "HKCU\Software\Classes\.pdf\OpenWithProgids" /v "%PDF_PROGID%" /t REG_SZ /d "" /f >nul 2>&1

    call :CheckAdobe ".pdf"
) else (
    call :Log "Adobe Acrobat Reader/Acrobat nao encontrado. Nenhuma alteracao para .pdf."
)

rem =====================================================================
rem 5. NOTIFICAR EXPLORER
rem =====================================================================

powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command ^
  "$sig='[DllImport(\"shell32.dll\")] public static extern void SHChangeNotify(uint wEventId,uint uFlags,IntPtr dwItem1,IntPtr dwItem2);'; Add-Type -MemberDefinition $sig -Name NativeMethods -Namespace Win32 -ErrorAction SilentlyContinue; [Win32.NativeMethods]::SHChangeNotify(0x08000000,0,[IntPtr]::Zero,[IntPtr]::Zero)" >nul 2>&1

call :Log "Fim da verificacao"
exit /b 0


rem =====================================================================
rem FUNCOES
rem =====================================================================

:Check7Zip
set "EXT=%~1"
set "CURRENT="

for /f "tokens=2,*" %%A in ('reg query "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\%EXT%\UserChoice" /v ProgId 2^>nul ^| find /i "ProgId"') do (
    set "CURRENT=%%B"
)

if not defined CURRENT (
    call :Log "%EXT%: sem UserChoice protegido; associacao HKCU registrada para 7-Zip."
    exit /b 0
)

echo %CURRENT% | findstr /i /c:"7-Zip" /c:"7z" /c:"%ZIP_PROGID%" >nul 2>&1
if errorlevel 1 (
    call :Log "%EXT%: UserChoice protegido aponta para '%CURRENT%'; Windows impede alteracao silenciosa."
) else (
    call :Log "%EXT%: UserChoice ja aponta para 7-Zip (%CURRENT%)."
)
exit /b 0


:CheckAdobe
set "EXT=%~1"
set "CURRENT="

for /f "tokens=2,*" %%A in ('reg query "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\%EXT%\UserChoice" /v ProgId 2^>nul ^| find /i "ProgId"') do (
    set "CURRENT=%%B"
)

if not defined CURRENT (
    call :Log "%EXT%: sem UserChoice protegido; associacao HKCU registrada para Adobe."
    exit /b 0
)

echo %CURRENT% | findstr /i /c:"Acro" /c:"Adobe" /c:"%PDF_PROGID%" >nul 2>&1
if errorlevel 1 (
    call :Log "%EXT%: UserChoice protegido aponta para '%CURRENT%'; Windows impede alteracao silenciosa."
) else (
    call :Log "%EXT%: UserChoice ja aponta para Adobe (%CURRENT%)."
)
exit /b 0


:Log
>>"%LOGFILE%" echo [%date% %time%] %~1
exit /b 0
