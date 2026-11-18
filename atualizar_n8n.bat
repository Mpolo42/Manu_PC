@echo off
rem Este arquivo precisa de quebras de linha no formato Windows (CRLF). Com
rem quebras no formato Unix (LF) o cmd.exe erra os desvios para os rotulos,
rem por isso a conferencia abaixo vem antes de qualquer outra coisa.
findstr /r /c:"^@echo off$" "%~f0" >nul 2>&1 || (
    echo.
    echo ERRO: este arquivo esta com quebras de linha no formato Unix ^(LF^).
    echo O Prompt de Comando so o executa corretamente no formato Windows ^(CRLF^).
    echo Para corrigir, execute no PowerShell, trocando ARQUIVO pelo caminho
    echo deste script, e depois rode o script de novo:
    echo     ^(Get-Content ARQUIVO^) ^| Set-Content ARQUIVO
    echo.
    pause
    exit /b 1
)
setlocal EnableExtensions DisableDelayedExpansion
rem Num Prompt de Comando de 32 bits (usado por alguns programas de acesso
rem remoto) o wsl.exe nao e encontrado: o script se reabre no cmd de 64 bits.
if not defined PROCESSOR_ARCHITEW6432 goto :Cmd64
if defined ATUALIZAR_N8N_64 goto :Cmd64
if not exist "%SystemRoot%\Sysnative\cmd.exe" goto :Cmd64
set "ATUALIZAR_N8N_64=1"
"%SystemRoot%\Sysnative\cmd.exe" /d /c ""%~f0" %*"
endlocal & exit /b %errorlevel%
:Cmd64
title Atualizacao do n8n

rem ============================================================================
rem  atualizar_n8n.bat
rem  Atualiza (ou instala do zero) o n8n em um container Docker. Pode ser
rem  executado sempre que quiser atualizar o n8n; num computador novo, ele
rem  instala antes o que faltar (WSL 2 e Docker Desktop, pela Microsoft Store).
rem
rem  O script trabalha em 3 fases, sempre nesta ordem:
rem    FASE 1 - Valida TODOS os requisitos. Nada e alterado no computador.
rem    FASE 2 - Instala, atualiza ou ajusta somente o que a fase 1 apontou.
rem             O WSL 2 e sempre mantido na versao mais recente.
rem    FASE 3 - Atualiza o n8n. A imagem nova e baixada ANTES de parar o
rem             container atual, um backup dos dados e gerado antes da troca e
rem             o container anterior e restaurado se o novo nao puder ser criado.
rem
rem  Os dados do n8n ficam fora do container, na pasta PASTA_DADOS. Para levar
rem  o n8n para outra maquina: gere um backup com /backup, copie o .zip e este
rem  script para la e execute: atualizar_n8n.bat /restaurar ARQUIVO.zip
rem
rem  Uso:
rem    atualizar_n8n.bat                     valida, instala o que faltar e atualiza
rem    atualizar_n8n.bat /verificar          apenas valida os requisitos e sai
rem    atualizar_n8n.bat /sim                nao pede confirmacao antes de instalar
rem    atualizar_n8n.bat /recriar            recria o container mesmo sem versao nova
rem    atualizar_n8n.bat /backup             gera um backup dos dados e sai
rem    atualizar_n8n.bat /restaurar ARQUIVO  usa um backup como dados iniciais
rem
rem  Codigos de saida: 0 = sucesso, 1 = erro ou pendencia, 3010 = reiniciar
rem ============================================================================

rem ------------------------------ CONFIGURACAO --------------------------------
rem Depois de mudar estes valores, basta executar o script: o container e
rem recriado com eles, mesmo sem versao nova do n8n.
set "CONTAINER=n8n_digital"
rem Imagem do n8n. Para fixar uma versao, use por exemplo n8nio/n8n:1.80.0
set "IMAGEM=n8nio/n8n"
set "PORTA=5678"
rem Dados do n8n (banco, credenciais e a chave que as protege), fora do container
set "PASTA_DADOS=C:\Temp\n8n"
set "FUSO_HORARIO=America/Fortaleza"
rem SIM: outras maquinas da rede tambem acessam o n8n (por http, sem criptografia)
rem NAO: so este computador acessa (http://localhost)
set "ACESSO_REDE=SIM"
rem Backups automaticos: um .zip dos dados antes de cada troca de container
set "PASTA_BACKUPS=%PASTA_DADOS%_backups"
set "BACKUPS_MANTER=5"
rem Registro de cada execucao: um arquivo por dia, guardado por 60 dias
set "PASTA_LOGS=%~dp0logs"
rem Tempo maximo de espera, em segundos
set "ESPERA_DOCKER=300"
set "ESPERA_N8N=120"
set "ESPERA_STORE=300"
rem ----------------------------------------------------------------------------

set "CONTAINER_ANTIGO=%CONTAINER%_anterior"
if /i "%ACESSO_REDE%"=="SIM" (set "ACESSO_REDE=SIM") else (set "ACESSO_REDE=NAO")
rem Com acesso pela rede, o login do n8n por http so funciona sem o cookie
rem seguro (que exige https); sem acesso pela rede, a porta atende so localhost.
set "PUBLICACAO=%PORTA%:5678"
set "OPCOES_REDE=-e N8N_SECURE_COOKIE=false"
if "%ACESSO_REDE%"=="NAO" set "PUBLICACAO=127.0.0.1:%PORTA%:5678"
if "%ACESSO_REDE%"=="NAO" set "OPCOES_REDE="
set "REGRA_FIREWALL=n8n - porta %PORTA%"
set /a BACKUPS_MANTER=BACKUPS_MANTER
if %BACKUPS_MANTER% LSS 1 set "BACKUPS_MANTER=1"
rem Resumo das opcoes do container, gravado nele como etiqueta (label). Se a
rem etiqueta do container for diferente, ele e recriado. Ao mudar as opcoes
rem do "docker run" na fase 3, aumente o numero do modelo.
set "CONFIG_ESPERADA=modelo=2;porta=%PORTA%;dados=%PASTA_DADOS%;fuso=%FUSO_HORARIO%;rede=%ACESSO_REDE%"
set "ESTE_SCRIPT=%~f0"
rem O nome e guardado antes de ler os parametros: o SHIFT desloca tambem o
rem parametro zero, que deixaria de ser o nome do script.
set "ESTE_NOME=%~nx0"
set "RC=0"
set "PF=%ProgramFiles%"
if defined ProgramW6432 set "PF=%ProgramW6432%"
set "DD_DIR=%PF%\Docker\Docker"
set "DD_EXE=%DD_DIR%\Docker Desktop.exe"
set "DD_BIN=%DD_DIR%\resources\bin"
rem Docker Desktop na Microsoft Store (o mesmo ID e usado pelo winget)
set "DOCKER_STORE_ID=XP8CBJ40XLBWKX"
set "ARQ=%PROCESSOR_ARCHITECTURE%"
if defined PROCESSOR_ARCHITEW6432 set "ARQ=%PROCESSOR_ARCHITEW6432%"
rem whoami e tar sao chamados pelo caminho completo: os do Git (pasta usr\bin)
rem tem outra sintaxe e, se estiverem antes no PATH, fariam o script falhar.
set "WHOAMI=%SystemRoot%\System32\whoami.exe"
set "TAR=%SystemRoot%\System32\tar.exe"

set "SO_VERIFICAR="
set "SO_BACKUP="
set "RESTAURAR="
set "ASSUMIR_SIM="
set "FORCAR_RECRIAR="
set "JA_ELEVADO="
set "USUARIO_SID="
set "WSL_TENTADO="
set "FIREWALL_TENTADO="
set "RESTAURAR_FEITO="
set "RESTAURAR_ERRO="

:LerArgumentos
if "%~1"=="" goto :Inicio
if /i "%~1"=="/verificar" (set "SO_VERIFICAR=1" & shift & goto :LerArgumentos)
if /i "%~1"=="/sim" (set "ASSUMIR_SIM=1" & shift & goto :LerArgumentos)
if /i "%~1"=="/recriar" (set "FORCAR_RECRIAR=1" & shift & goto :LerArgumentos)
if /i "%~1"=="/backup" (set "SO_BACKUP=1" & shift & goto :LerArgumentos)
if /i "%~1"=="/restaurar" goto :ArgRestaurar
if /i "%~1"=="/elevado" (set "JA_ELEVADO=1" & shift & goto :LerArgumentos)
rem /usuario:SID vem da propria elevacao e identifica quem iniciou o script
set "ARG=%~1"
if /i "%ARG:~0,9%"=="/usuario:" (set "USUARIO_SID=%ARG:~9%" & shift & goto :LerArgumentos)
if /i "%~1"=="/ajuda" goto :Ajuda
if "%~1"=="/?" goto :Ajuda
echo Parametro desconhecido: %~1
set "RC=1"
goto :Ajuda

:ArgRestaurar
if "%~2"=="" goto :ArgRestaurarSemArquivo
set "RESTAURAR=%~f2"
shift
shift
goto :LerArgumentos
:ArgRestaurarSemArquivo
echo Informe o arquivo de backup depois de /restaurar.
set "RC=1"

:Ajuda
echo.
echo Uso: %ESTE_NOME% [/verificar] [/sim] [/recriar] [/backup] [/restaurar ARQUIVO]
echo.
echo   sem parametros      valida os requisitos, instala o que faltar e atualiza o n8n
echo   /verificar          apenas valida os requisitos; nao altera nada
echo   /sim                nao pede confirmacao antes de instalar ou atualizar
echo   /recriar            recria o container mesmo que a imagem ja seja a mais recente
echo   /backup             gera um backup dos dados do n8n (arquivo .zip) e sai
echo   /restaurar ARQUIVO  usa um backup como dados de uma instalacao nova; a pasta
echo                       de dados precisa estar vazia ou ainda nao existir
echo   /ajuda              mostra esta ajuda
endlocal & exit /b %RC%

:Inicio
for /f "tokens=1,2" %%A in ('powershell -NoProfile -Command "Get-Date -Format 'yyyy-MM-dd HHmmss'" 2^>nul') do (set "HOJE=%%A" & set "HORA_ARQ=%%B")
if not defined HOJE set "HOJE=sem-data"
if not defined HORA_ARQ set "HORA_ARQ=%RANDOM%"
call :PrepararLog
call :Log ===== Inicio - usuario %USERNAME% - parametros: %*
echo ==========================================================
echo   ATUALIZACAO DO N8N
echo   Container: %CONTAINER%    Imagem: %IMAGEM%    Porta: %PORTA%
echo ==========================================================
if defined SO_BACKUP goto :BackupAgora

rem ============================== FASE 1 ======================================
call :Validar "FASE 1/3 - VALIDACAO DOS REQUISITOS (nada e alterado nesta fase)"
if %N_ERRO% GTR 0 goto :Impedimento
if defined SO_VERIFICAR goto :FimVerificar

rem ============================== FASE 2 ======================================
call :Log Fase 2
echo.
echo FASE 2/3 - INSTALACAO E AJUSTES DO QUE ESTA FALTANDO
echo ----------------------------------------------------------
if %N_FALTA% EQU 0 echo   Nada a instalar ou ajustar: todos os requisitos ja estao atendidos.
if %N_FALTA% EQU 0 goto :Fase3

set "INSTALAR_WSL="
set "ATUALIZAR_WSL="
set "INSTALAR_DOCKER="
set "CRIAR_FIREWALL="
set "PRECISA_REINICIAR="
if "%R_WSL%"=="FALTA" set "INSTALAR_WSL=1"
if "%R_WSL_VERSAO%"=="DESATUALIZADA" set "ATUALIZAR_WSL=1"
if "%R_WSL_VERSAO%"=="ABAIXO_MINIMO" set "ATUALIZAR_WSL=1"
if "%R_DOCKER%"=="FALTA" set "INSTALAR_DOCKER=1"
if "%R_FIREWALL%"=="FALTA" set "CRIAR_FIREWALL=1"
set "PRECISA_ADMIN="
for %%V in (INSTALAR_WSL ATUALIZAR_WSL INSTALAR_DOCKER CRIAR_FIREWALL) do if defined %%V set "PRECISA_ADMIN=1"
if not defined PRECISA_ADMIN goto :Ajustes
rem Sem WSL, sem Docker ou com o WSL abaixo do minimo do Docker, nada funciona;
rem ja a atualizacao do WSL e a regra do firewall podem ficar para depois.
set "OBRIGATORIO="
if defined INSTALAR_WSL set "OBRIGATORIO=1"
if defined INSTALAR_DOCKER set "OBRIGATORIO=1"
if "%R_WSL_VERSAO%"=="ABAIXO_MINIMO" set "OBRIGATORIO=1"

echo   Sera instalado ou alterado neste computador (precisa de administrador):
if defined INSTALAR_WSL if not defined WSL_PACOTE echo     - WSL 2 (pacote oficial da Microsoft)
if defined INSTALAR_WSL if not "%VMP%"=="1" echo     - Recurso Plataforma de Maquina Virtual do Windows (exige reiniciar)
if defined ATUALIZAR_WSL echo     - Atualizacao do WSL: versao %WSL_INSTALADA% para %WSL_RECENTE%
if defined INSTALAR_DOCKER echo     - Docker Desktop pela Microsoft Store (cerca de 600 MB). A Store e o
if defined INSTALAR_DOCKER echo       Docker podem pedir que voce aceite os termos de uso de cada um.
if defined CRIAR_FIREWALL echo     - Regra do firewall do Windows liberando a porta %PORTA% nas redes
if defined CRIAR_FIREWALL echo       privadas e de dominio, para o acesso pela rede
echo.
if defined ASSUMIR_SIM goto :InstalarConfirmado
rem So continua com a resposta S (codigo 2). Sem resposta em 10 minutos, ou
rem sem teclado disponivel, o choice devolve N e nada e instalado.
choice /c NS /n /t 600 /d N /m "  Deseja continuar? [S/N] "
if errorlevel 3 goto :InstalarCancelado
if not errorlevel 2 goto :InstalarCancelado

:InstalarConfirmado
fltmc >nul 2>&1
if not errorlevel 1 goto :InstalarWsl
if defined JA_ELEVADO goto :ErroSemAdmin
echo   E necessario permissao de administrador. Confirme na janela do Windows (UAC).
set "ELEV_ARGS=/sim /elevado"
if defined FORCAR_RECRIAR set "ELEV_ARGS=%ELEV_ARGS% /recriar"
if defined RESTAURAR set "ELEV_ARGS=%ELEV_ARGS% /restaurar "%RESTAURAR%""
rem A janela elevada pode ser de OUTRA conta de administrador. O SID de quem
rem iniciou o script permite dar a essa pessoa o acesso ao Docker depois.
call :MeuSid
if defined MEU_SID set "ELEV_ARGS=%ELEV_ARGS% /usuario:%MEU_SID%"
powershell -NoProfile -Command "try { Start-Process -FilePath $env:ESTE_SCRIPT -ArgumentList $env:ELEV_ARGS -Verb RunAs -ErrorAction Stop } catch { exit 1 }"
if errorlevel 1 goto :ErroElevacao
echo   A instalacao continua em uma nova janela, como administrador.
echo   Esta janela pode ser fechada.
call :Log Continua numa janela de administrador
set "RC=0"
goto :FimSemPausa

:InstalarWsl
if not defined INSTALAR_WSL goto :AtualizarWsl
rem O wsl.exe que vem com o Windows so instala o WSL junto com uma distribuicao
rem Linux (nao aceita --no-distribution). Por isso o pacote do WSL e instalado
rem pelo winget e o recurso do Windows e habilitado a parte, logo abaixo.
if defined WSL_PACOTE goto :WslRecurso
echo   [WSL 2] Instalando o pacote oficial do WSL...
where winget >nul 2>&1
if not errorlevel 1 winget install --exact --id Microsoft.WSL --source winget
call :TemPacoteWsl
if defined WSL_PACOTE goto :WslPacoteOk
echo   [WSL 2] Tentando pelo proprio Windows (wsl --update)...
wsl --update <nul
call :TemPacoteWsl
if not defined WSL_PACOTE goto :ErroWsl
:WslPacoteOk
echo   [WSL 2] Pacote do WSL instalado.
call :Log Pacote do WSL instalado

:WslRecurso
if "%VMP%"=="1" goto :WslPronto
echo   [WSL 2] Habilitando o recurso Plataforma de Maquina Virtual do Windows...
rem Mesmo comando que o Docker Desktop indica; o DISM e a alternativa
powershell -NoProfile -Command "try { Enable-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform -All -NoRestart -ErrorAction Stop | Out-Null; exit 0 } catch { Write-Host ('  ' + $_.Exception.Message); exit 1 }"
set "VMP_RC=%errorlevel%"
if not "%VMP_RC%"=="0" dism.exe /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart /quiet
if not "%VMP_RC%"=="0" set "VMP_RC=%errorlevel%"
call :LerVmp
if not "%VMP%"=="1" if not "%VMP_RC%"=="0" if not "%VMP_RC%"=="3010" goto :ErroWsl
set "PRECISA_REINICIAR=1"
echo   [WSL 2] Recurso habilitado. Sera preciso reiniciar o Windows ao final.
call :Log Plataforma de Maquina Virtual habilitada

:WslPronto
echo   [WSL 2] Pronto.
echo.

:AtualizarWsl
if not defined ATUALIZAR_WSL goto :InstalarDocker
echo   [WSL 2] Atualizando o WSL da versao %WSL_INSTALADA% para %WSL_RECENTE%...
wsl --update <nul
set "WSL_TENTADO=1"
call :VersaoWsl
call :Log WSL depois da atualizacao: %WSL_ESTADO% %WSL_INSTALADA%
if "%WSL_ESTADO%"=="ABAIXO_MINIMO" goto :ErroWsl
if "%WSL_ESTADO%"=="DESATUALIZADA" echo   [AVISO] O WSL nao foi atualizado; o n8n sera atualizado mesmo assim.
if not "%WSL_ESTADO%"=="DESATUALIZADA" echo   [WSL 2] WSL na versao %WSL_INSTALADA%.
echo.

:InstalarDocker
if not defined INSTALAR_DOCKER goto :CriarFirewall
echo   [Docker Desktop] Instalando pela Microsoft Store (pode levar varios minutos).
echo                    Se o winget perguntar sobre os termos da Store, responda nesta janela.
where winget >nul 2>&1
if errorlevel 1 goto :DockerDownload
call :GarantirStore
if not defined STORE_OK goto :DockerWinget
rem Os termos da Store e do Docker nao sao aceitos pelo script: o winget pergunta
winget install --exact --id %DOCKER_STORE_ID% --source msstore
if exist "%DD_EXE%" goto :DockerInstalado
echo   [Docker Desktop] A instalacao pela Store nao foi concluida; tentando pelo winget.

:DockerWinget
rem O pacote do Docker no repositorio do winget acrescenta --accept-license, que
rem aceitaria o contrato do Docker em nome do usuario. O --override substitui
rem TODOS os argumentos do pacote, por isso o backend WSL 2 e a desativacao dos
rem containers Windows sao repetidos aqui: sem eles o instalador habilita
rem tambem o Hyper-V. O contrato aparece para o usuario quando o Docker abrir.
winget install --exact --id Docker.DockerDesktop --source winget --override "install --quiet --backend=wsl-2 --no-windows-containers"
if exist "%DD_EXE%" goto :DockerInstalado
echo   [Docker Desktop] O winget nao concluiu a instalacao; usando o instalador oficial.

:DockerDownload
rem O instalador e baixado numa pasta nova em que so administradores e o
rem sistema gravam: nenhum outro programa consegue trocar o arquivo, nem por
rem DLLs ao lado dele, antes de ele rodar como administrador.
set "DD_PASTA=%SystemRoot%\Temp\atualizar_n8n_%RANDOM%%RANDOM%"
set "DD_SETUP=%DD_PASTA%\DockerDesktopInstaller.exe"
set "DD_PASTA_CRIADA="
mkdir "%DD_PASTA%" 2>nul || goto :ErroDocker
set "DD_PASTA_CRIADA=1"
icacls "%DD_PASTA%" /inheritance:r /grant:r *S-1-5-32-544:(OI)(CI)F *S-1-5-18:(OI)(CI)F >nul 2>&1 || goto :ErroDocker
set "DD_URL=https://desktop.docker.com/win/main/amd64/Docker%%20Desktop%%20Installer.exe"
if /i "%ARQ%"=="ARM64" set "DD_URL=https://desktop.docker.com/win/main/arm64/Docker%%20Desktop%%20Installer.exe"
echo   [Docker Desktop] Baixando o instalador oficial...
curl -L --fail --retry 2 -o "%DD_SETUP%" "%DD_URL%"
if errorlevel 1 goto :ErroDocker
echo   [Docker Desktop] Conferindo a assinatura digital do instalador...
powershell -NoProfile -Command "$s = Get-AuthenticodeSignature -LiteralPath $env:DD_SETUP; if ($s.Status -eq 'Valid' -and $s.SignerCertificate.Subject -like 'CN=Docker Inc, O=Docker Inc,*') { exit 0 } else { exit 1 }"
if errorlevel 1 goto :ErroAssinatura
echo   [Docker Desktop] Executando o instalador...
start "" /wait "%DD_SETUP%" install --quiet --backend=wsl-2 --no-windows-containers
call :ApagarPastaInstalador
if not exist "%DD_EXE%" goto :ErroDocker

:DockerInstalado
echo   [Docker Desktop] Instalado.
call :Log Docker Desktop instalado
rem O instalador habilita recursos do Windows e inclui o usuario no grupo
rem docker-users; as duas coisas so valem depois de reiniciar o Windows.
set "PRECISA_REINICIAR=1"
call :AcessoDockerOriginal
echo.

:CriarFirewall
if not defined CRIAR_FIREWALL goto :InstalarFim
echo   [Firewall] Liberando a porta %PORTA% nas redes privadas e de dominio...
set "FIREWALL_TENTADO=1"
netsh advfirewall firewall add rule name="%REGRA_FIREWALL%" dir=in action=allow protocol=TCP localport=%PORTA% profile=private,domain >nul
if errorlevel 1 echo   [AVISO] Nao foi possivel criar a regra do firewall; o acesso pela rede pode ficar bloqueado.
if not errorlevel 1 call :Log Regra do firewall criada: %REGRA_FIREWALL%
echo.

:InstalarFim
rem Numa maquina nova, os dados do backup ja ficam no lugar antes do reinicio
if defined PRECISA_REINICIAR if "%R_DADOS%"=="RESTAURAR" call :RestaurarDados
if defined RESTAURAR_ERRO goto :ErroRestaurar
if defined PRECISA_REINICIAR goto :PedirReinicio

:Ajustes
rem O PATH desta janela ainda nao conhece um Docker recem-instalado
where docker >nul 2>&1
if errorlevel 1 if exist "%DD_BIN%\docker.exe" set "PATH=%DD_BIN%;%PATH%"

docker info >nul 2>&1
if not errorlevel 1 goto :AjusteLinux
if not exist "%DD_EXE%" goto :ErroMotorSemDesktop
rem Ligado antes de abrir o Docker Desktop, o inicio automatico ja vale nesta abertura
if "%R_AUTO%"=="NAO" call :LigarAutoStart
echo   [Docker] Iniciando o Docker Desktop...
explorer.exe "%DD_EXE%"
call :AguardarMotor
if errorlevel 1 goto :ErroMotorNaoIniciou
echo   [Docker] Motor do Docker em execucao.

:AjusteLinux
set "MOTOR_SO="
for /f "delims=" %%O in ('docker info --format "{{.OSType}}" 2^>nul') do set "MOTOR_SO=%%O"
if /i "%MOTOR_SO%"=="linux" goto :AjustePasta
if not exist "%DD_DIR%\DockerCli.exe" goto :ErroModoLinux
echo   [Docker] Alternando para containers Linux...
"%DD_DIR%\DockerCli.exe" -SwitchLinuxEngine
call :AguardarLinux
if errorlevel 1 goto :ErroModoLinux
echo   [Docker] Modo de containers Linux ativo.

:AjustePasta
if "%R_DADOS%"=="RESTAURAR" call :RestaurarDados
if defined RESTAURAR_ERRO goto :ErroRestaurar
if exist "%PASTA_DADOS%\" goto :Revalidar
echo   [Pasta] Criando %PASTA_DADOS%
mkdir "%PASTA_DADOS%" 2>nul
if not exist "%PASTA_DADOS%\" goto :ErroPasta

:Revalidar
call :Validar "REVALIDACAO DOS REQUISITOS"
if %N_ERRO% GTR 0 goto :Impedimento
if %N_FALTA% GTR 0 goto :ErroPendencias

rem ============================== FASE 3 ======================================
:Fase3
call :Log Fase 3
echo.
echo FASE 3/3 - ATUALIZACAO DO N8N
echo ----------------------------------------------------------
if not "%R_COPIA%"=="SOBRA" goto :Fase3Estado
echo   Removendo %CONTAINER_ANTIGO%, copia de uma atualizacao que ja terminou bem.
set "IMG_COPIA="
for /f "delims=" %%I in ('docker container inspect %CONTAINER_ANTIGO% --format "{{.Image}}" 2^>nul') do set "IMG_COPIA=%%I"
docker rm %CONTAINER_ANTIGO% >nul
if errorlevel 1 goto :ErroRemoverCopia
rem A imagem da copia tambem sai, se nenhum outro container a usar
if defined IMG_COPIA docker image rm %IMG_COPIA% >nul 2>&1

:Fase3Estado
if "%R_AUTO%"=="NAO" call :LigarAutoStart
set "EXISTE="
set "CONFIG_ATUAL="
set "IMG_ATUAL="
set "IMG_NOVA="
set "ESTADO_ATUAL="
set "VERSAO_ANTERIOR="
set "VERSAO_NOVA="
set "TEM_COPIA="
set "BACKUP_ARQ="
docker container inspect %CONTAINER% >nul 2>&1 && set "EXISTE=1"
if defined EXISTE for /f "delims=" %%I in ('docker container inspect %CONTAINER% --format "{{.Image}}" 2^>nul') do set "IMG_ATUAL=%%I"
if defined EXISTE for /f "delims=" %%S in ('docker container inspect %CONTAINER% --format "{{.State.Status}}" 2^>nul') do set "ESTADO_ATUAL=%%S"
if defined EXISTE for /f "delims=" %%C in ('docker container inspect %CONTAINER% --format "{{.Config.Labels.atualizar_n8n_config}}" 2^>nul') do set "CONFIG_ATUAL=%%C"
rem Container sem a etiqueta: foi criado por uma versao anterior do script
if "%CONFIG_ATUAL%"=="<no value>" set "CONFIG_ATUAL=SEM"
if /i "%ESTADO_ATUAL%"=="running" for /f "delims=" %%V in ('docker exec %CONTAINER% n8n --version 2^>nul') do set "VERSAO_ANTERIOR=%%V"
if not defined EXISTE echo   O container %CONTAINER% ainda nao existe: sera criado do zero.
if defined EXISTE echo   Container atual: %CONTAINER% - estado: %ESTADO_ATUAL%
if defined VERSAO_ANTERIOR echo   Versao do n8n em uso: %VERSAO_ANTERIOR%

echo.
echo [1/5] Baixando a imagem mais recente (%IMAGEM%)...
docker pull %IMAGEM%
if errorlevel 1 goto :ErroPull

echo.
echo [2/5] Comparando a imagem baixada com a que esta em uso...
for /f "delims=" %%I in ('docker image inspect %IMAGEM% --format "{{.Id}}" 2^>nul') do set "IMG_NOVA=%%I"
if not defined IMG_NOVA goto :ErroImagem
if not defined EXISTE echo       Primeira instalacao: nao ha versao anterior.
if not defined EXISTE goto :SemAnterior
if defined FORCAR_RECRIAR echo       Parametro /recriar informado: o container sera recriado.
if defined FORCAR_RECRIAR goto :PararAnterior
if not "%IMG_ATUAL%"=="%IMG_NOVA%" echo       Ha uma versao nova: o container sera recriado.
if not "%IMG_ATUAL%"=="%IMG_NOVA%" goto :PararAnterior
rem Sem conseguir ler a etiqueta, nada e recriado por causa dela
if not defined CONFIG_ATUAL goto :ConfigConferida
if /i "%CONFIG_ATUAL%"=="%CONFIG_ESPERADA%" goto :ConfigConferida
if "%CONFIG_ATUAL%"=="SEM" echo       O container foi criado sem as opcoes atuais do script: sera recriado.
if "%CONFIG_ATUAL%"=="SEM" goto :PararAnterior
echo       A configuracao do script mudou: o container sera recriado.
echo         no container: %CONFIG_ATUAL%
echo         no script:    %CONFIG_ESPERADA%
goto :PararAnterior
:ConfigConferida
if /i not "%ESTADO_ATUAL%"=="running" echo       Imagem ja e a mais recente, mas o container nao esta em execucao: sera recriado.
if /i not "%ESTADO_ATUAL%"=="running" goto :PararAnterior
goto :JaAtualizado

:PararAnterior
rem Uma copia que ja exista nunca e apagada aqui: pode ser a unica versao que
rem funcionava. A validacao ja trata esse caso; isto e so uma protecao extra.
docker container inspect %CONTAINER_ANTIGO% >nul 2>&1 && goto :ErroCopiaExiste
rem O espaco do backup e conferido antes de parar o n8n: sem espaco, nada muda
call :EspacoBackup
if defined BACKUP_SEM_ESPACO goto :ErroEspacoBackup
echo.
echo [3/5] Parando o container atual e gerando o backup dos dados...
docker stop -t 30 %CONTAINER% >nul
if errorlevel 1 goto :ErroParar
call :FazerBackup
if defined BACKUP_ERRO goto :ErroBackup
rem O container antigo e guardado com outro nome ate o novo estar no ar
docker rename %CONTAINER% %CONTAINER_ANTIGO%
if errorlevel 1 goto :ErroRenomear
set "TEM_COPIA=1"
goto :CriarNovo

:SemAnterior
echo.
echo [3/5] Nenhum container anterior para parar.

:CriarNovo
echo.
echo [4/5] Criando o novo container...
rem GENERIC_TIMEZONE e o fuso dos agendamentos do n8n (sem ele, o padrao e
rem America/New_York); TZ e o fuso do sistema dentro do container.
docker run -d --name %CONTAINER% -p %PUBLICACAO% -v "%PASTA_DADOS%:/home/node/.n8n" --restart unless-stopped -e TZ=%FUSO_HORARIO% -e GENERIC_TIMEZONE=%FUSO_HORARIO% %OPCOES_REDE% --label "atualizar_n8n_config=%CONFIG_ESPERADA%" %IMAGEM% >nul
if errorlevel 1 goto :Desfazer

echo.
echo [5/5] Aguardando o n8n responder em http://localhost:%PORTA% (ate %ESPERA_N8N% s)
call :AguardarN8n
if errorlevel 2 goto :ErroNovoContainer
if errorlevel 1 goto :AvisoSemResposta
rem Com o novo no ar, a copia do container antigo nao e mais necessaria
if defined TEM_COPIA docker rm %CONTAINER_ANTIGO% >nul 2>&1
rem A imagem da versao anterior so ocupa espaco em disco; se outro container
rem ainda a usar, o Docker recusa a remocao e nada acontece
set "IMG_REMOVIDA="
if defined TEM_COPIA if defined IMG_ATUAL if not "%IMG_ATUAL%"=="%IMG_NOVA%" docker image rm %IMG_ATUAL% >nul 2>&1 && set "IMG_REMOVIDA=1"
for /f "delims=" %%V in ('docker exec %CONTAINER% n8n --version 2^>nul') do set "VERSAO_NOVA=%%V"
if defined VERSAO_ANTERIOR call :Log n8n atualizado: versao anterior %VERSAO_ANTERIOR% - versao atual %VERSAO_NOVA%
if not defined VERSAO_ANTERIOR call :Log n8n criado: versao %VERSAO_NOVA%
echo.
echo ==========================================================
echo   ATUALIZACAO CONCLUIDA COM SUCESSO
if defined VERSAO_ANTERIOR echo   Versao anterior: %VERSAO_ANTERIOR%
if defined VERSAO_NOVA echo   Versao atual:    %VERSAO_NOVA%
if defined BACKUP_ARQ echo   Backup dos dados antes da troca: %BACKUP_ARQ%
if defined IMG_REMOVIDA echo   A imagem da versao anterior foi removida para liberar espaco.
call :MostrarEnderecos
echo ==========================================================
set "RC=0"
goto :Fim

:JaAtualizado
echo       A imagem em uso ja e a mais recente.
call :Log n8n ja estava atualizado: %VERSAO_ANTERIOR%
echo.
echo ==========================================================
echo   O N8N JA ESTA ATUALIZADO - nenhuma alteracao foi feita
if defined VERSAO_ANTERIOR echo   Versao em uso: %VERSAO_ANTERIOR%
call :MostrarEnderecos
echo   Para recriar o container mesmo assim, use o parametro /recriar
echo ==========================================================
set "RC=0"
goto :Fim

rem ============================== BACKUP AVULSO ===============================
:BackupAgora
call :Log Backup avulso
echo.
echo BACKUP DOS DADOS DO N8N
echo ----------------------------------------------------------
call :PastaVazia "%PASTA_DADOS%"
if defined VAZIA goto :ErroBackupSemDados
call :EspacoBackup
if defined BACKUP_SEM_ESPACO goto :ErroEspacoBackup
where docker >nul 2>&1
if errorlevel 1 if exist "%DD_BIN%\docker.exe" set "PATH=%DD_BIN%;%PATH%"
set "ESTADO_ATUAL="
for /f "delims=" %%S in ('docker container inspect %CONTAINER% --format "{{.State.Status}}" 2^>nul') do set "ESTADO_ATUAL=%%S"
rem Com o n8n parado durante a copia, o banco de dados fica consistente
if /i "%ESTADO_ATUAL%"=="running" echo   Parando o n8n durante o backup...
if /i "%ESTADO_ATUAL%"=="running" docker stop -t 30 %CONTAINER% >nul || goto :ErroParar
call :FazerBackup
rem O n8n so e dado como de volta quando responde, como na atualizacao
if /i not "%ESTADO_ATUAL%"=="running" goto :BackupAgoraFim
docker start %CONTAINER% >nul
if errorlevel 1 goto :BackupAgoraSemN8n
echo   Aguardando o n8n voltar a responder (ate %ESPERA_N8N% s)
call :AguardarN8n
if errorlevel 1 goto :BackupAgoraSemN8n
echo   n8n em execucao novamente.
goto :BackupAgoraFim
:BackupAgoraSemN8n
echo   [AVISO] O n8n nao voltou a responder. Confira com: docker logs %CONTAINER%
echo           Para inicia-lo de novo: docker start %CONTAINER%
:BackupAgoraFim
if defined BACKUP_ERRO goto :ErroBackup
echo.
echo ==========================================================
echo   BACKUP CONCLUIDO
echo   Arquivo: %BACKUP_ARQ%
echo   Para usar em outra maquina, copie o arquivo e este script e execute:
echo       %ESTE_NOME% /restaurar "%BACKUP_ARQ%"
echo ==========================================================
set "RC=0"
goto :Fim

rem ====================== ENCERRAMENTOS E MENSAGENS ===========================
:FimVerificar
echo.
if %N_FALTA% EQU 0 echo   Tudo pronto. Execute sem /verificar para atualizar o n8n.
if %N_FALTA% GTR 0 echo   Execute sem /verificar para instalar o que falta e atualizar o n8n.
set "RC=0"
if %N_FALTA% GTR 0 set "RC=1"
goto :Fim

:Impedimento
echo.
echo   Ha impedimento(s) que este script nao consegue resolver sozinho.
echo   Corrija o(s) item(ns) marcado(s) com [ ERRO  ] e execute novamente.
echo   O n8n nao foi alterado.
if "%R_WSL%"=="REINICIAR" call :OrientarReinicio
if "%R_COPIA%"=="EXISTE" call :OrientarCopia
if "%R_MOTOR%"=="SEMGRUPO" call :OrientarGrupo
if "%R_DADOS%"=="MUDOU" call :OrientarPasta
set "RC=1"
goto :Fim

:InstalarCancelado
if defined OBRIGATORIO goto :InstalarCanceladoFim
echo.
echo   A atualizacao do WSL e a regra do firewall ficam para a proxima execucao;
echo   o n8n e atualizado mesmo assim.
set "WSL_TENTADO=1"
set "FIREWALL_TENTADO=1"
call :Log Itens opcionais adiados (sem confirmacao ou sem administrador)
goto :Ajustes
:InstalarCanceladoFim
echo.
echo   Instalacao nao confirmada. Nada foi alterado.
set "RC=1"
goto :Fim

:ErroSemAdmin
echo   [ERRO] Nao foi possivel obter permissao de administrador.
echo          Clique com o botao direito no script e escolha "Executar como administrador".
set "RC=1"
goto :Fim

:ErroElevacao
if not defined OBRIGATORIO goto :InstalarCancelado
echo   [ERRO] A permissao de administrador foi negada. Nada foi instalado.
set "RC=1"
goto :Fim

:ErroWsl
echo.
echo   [ERRO] Nao foi possivel instalar ou atualizar o WSL 2 automaticamente.
echo          Em um PowerShell aberto como administrador, execute:
echo              winget install --exact --id Microsoft.WSL
echo              Enable-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform
echo              wsl --update
echo          Depois reinicie o Windows e execute este script novamente.
set "RC=1"
goto :Fim

:ErroAssinatura
call :ApagarPastaInstalador
echo.
echo   [ERRO] O instalador baixado nao tem assinatura digital valida da Docker Inc
echo          e foi descartado por seguranca.
goto :ErroDockerManual

:ErroDocker
call :ApagarPastaInstalador
echo.
echo   [ERRO] Nao foi possivel instalar o Docker Desktop automaticamente.
:ErroDockerManual
echo          Instale pela Microsoft Store (procure por Docker Desktop) ou em
echo          https://www.docker.com/products/docker-desktop/
echo          Depois execute este script novamente.
if defined PRECISA_REINICIAR echo          Reinicie o Windows antes: o WSL 2 acabou de ser instalado.
set "RC=1"
goto :Fim

:PedirReinicio
echo ==========================================================
echo   INSTALACAO CONCLUIDA - E PRECISO REINICIAR O WINDOWS
echo.
if defined RESTAURAR_FEITO echo   Os dados do backup ja foram restaurados em %PASTA_DADOS%.
echo   Use a opcao Reiniciar do menu Iniciar: com a Inicializacao Rapida do
echo   Windows, desligar e ligar de novo pode nao concluir a instalacao.
echo   Depois de reiniciar, execute este script novamente:
echo   ele inicia o Docker e cria o container do n8n.
echo ==========================================================
set "RC=3010"
goto :Fim

:ErroMotorSemDesktop
echo   [ERRO] O motor do Docker esta parado e o Docker Desktop nao foi encontrado.
echo          Inicie o Docker manualmente e execute este script novamente.
set "RC=1"
goto :Fim

:ErroMotorNaoIniciou
echo   [ERRO] O motor do Docker nao ficou pronto em %ESPERA_DOCKER% segundos.
echo          - Abra o Docker Desktop e conclua a configuracao inicial, se houver.
echo          - Se o WSL acabou de ser atualizado, feche e abra o Docker Desktop.
echo          - Se o WSL 2 ou o Docker acabou de ser instalado, reinicie o Windows.
echo          Depois execute este script novamente.
set "RC=1"
goto :Fim

:ErroModoLinux
echo   [ERRO] Nao foi possivel alternar o Docker para containers Linux.
echo          No icone do Docker (perto do relogio), escolha
echo          "Switch to Linux containers" e execute este script novamente.
set "RC=1"
goto :Fim

:ErroPasta
echo   [ERRO] Nao foi possivel criar a pasta %PASTA_DADOS%
set "RC=1"
goto :Fim

:ErroRestaurar
echo.
echo   [ERRO] Nao foi possivel restaurar o backup %RESTAURAR%
echo          na pasta %PASTA_DADOS%. Confira se o arquivo e um backup gerado por
echo          este script (/backup) e execute novamente.
set "RC=1"
goto :Fim

:ErroPendencias
echo.
echo   [ERRO] Ainda ha item(ns) pendente(s) depois da instalacao.
echo          Se o WSL 2 ou o Docker acabou de ser instalado, reinicie o Windows
echo          e execute este script novamente.
set "RC=1"
goto :Fim

:ErroPull
echo.
echo   [ERRO] Nao foi possivel baixar a imagem %IMAGEM%.
echo          Confira a internet e tente de novo. O n8n atual nao foi alterado.
set "RC=1"
goto :Fim

:ErroImagem
echo   [ERRO] A imagem %IMAGEM% nao foi encontrada depois do download.
echo          O n8n atual nao foi alterado.
set "RC=1"
goto :Fim

:ErroParar
echo   [ERRO] Nao foi possivel parar o container %CONTAINER%. Nada foi alterado.
set "RC=1"
goto :Fim

:ErroEspacoBackup
echo.
echo   [ERRO] Falta espaco para o backup dos dados: sao necessarios cerca de
echo          %BACKUP_MB_PRECISA% MB e ha %BACKUP_MB_LIVRE% MB livres no disco de %PASTA_BACKUPS%.
echo          Libere espaco ou mude PASTA_BACKUPS no script. Nada foi alterado.
set "RC=1"
goto :Fim

:ErroBackup
echo.
echo   [ERRO] Nao foi possivel gerar o backup dos dados em %PASTA_BACKUPS%.
echo          Por seguranca, nada foi atualizado.
if /i "%ESTADO_ATUAL%"=="running" docker start %CONTAINER% >nul 2>&1
if /i "%ESTADO_ATUAL%"=="running" if not errorlevel 1 echo          O n8n esta em execucao novamente, sem alteracoes.
if /i "%ESTADO_ATUAL%"=="running" if errorlevel 1 echo          O n8n nao voltou a rodar. Para inicia-lo, execute: docker start %CONTAINER%
set "RC=1"
goto :Fim

:ErroBackupSemDados
echo   [ERRO] A pasta de dados %PASTA_DADOS% nao existe ou esta vazia: nao ha o que salvar.
set "RC=1"
goto :Fim

:ErroRenomear
echo   [ERRO] Nao foi possivel preparar a troca do container.
if /i "%ESTADO_ATUAL%"=="running" docker start %CONTAINER% >nul 2>&1
if /i "%ESTADO_ATUAL%"=="running" if not errorlevel 1 echo          O container atual foi iniciado novamente, sem alteracoes.
if /i "%ESTADO_ATUAL%"=="running" if errorlevel 1 echo          O container atual nao voltou a rodar. Para inicia-lo, execute: docker start %CONTAINER%
set "RC=1"
goto :Fim

:Desfazer
echo.
echo   [ERRO] O novo container nao pode ser criado (veja a mensagem acima).
rem So e removido o que este script acabou de criar: um container que nao
rem chegou a iniciar fica no estado "created". Qualquer outro fica como esta.
set "C_ESTADO="
for /f "delims=" %%S in ('docker container inspect %CONTAINER% --format "{{.State.Status}}" 2^>nul') do set "C_ESTADO=%%S"
if /i "%C_ESTADO%"=="created" docker rm -f %CONTAINER% >nul 2>&1
if not defined TEM_COPIA goto :DesfazerFim
docker rename %CONTAINER_ANTIGO% %CONTAINER% >nul
if errorlevel 1 goto :DesfazerFalhou
if /i not "%ESTADO_ATUAL%"=="running" goto :DesfazerParado
docker start %CONTAINER% >nul
if errorlevel 1 goto :DesfazerFalhou
echo          O container anterior foi restaurado e esta em execucao novamente.
goto :DesfazerFim
:DesfazerParado
echo          O container anterior foi restaurado (continua parado, como estava).
goto :DesfazerFim
:DesfazerFalhou
echo          ATENCAO: a restauracao automatica falhou. Para restaurar, execute:
echo              docker rename %CONTAINER_ANTIGO% %CONTAINER%
echo              docker start %CONTAINER%
:DesfazerFim
set "RC=1"
goto :Fim

:ErroNovoContainer
echo.
echo   [ERRO] O novo container foi criado, mas o n8n nao permaneceu em execucao.
echo          Ultimas linhas do log:
echo ----------------------------------------------------------
docker logs --tail 20 %CONTAINER%
echo ----------------------------------------------------------
if not defined TEM_COPIA goto :ErroNovoContainerFim
echo   O container anterior foi preservado como %CONTAINER_ANTIGO%.
echo   Ele NAO foi restaurado automaticamente porque a versao nova pode ja ter
echo   alterado o banco de dados. Se quiser voltar mesmo assim, execute:
echo       docker rm -f %CONTAINER%
echo       docker rename %CONTAINER_ANTIGO% %CONTAINER%
echo       docker start %CONTAINER%
if defined BACKUP_ARQ echo   Os dados de antes da troca estao no backup %BACKUP_ARQ%
:ErroNovoContainerFim
set "RC=1"
goto :Fim

:AvisoSemResposta
echo.
echo   [AVISO] O container esta em execucao, mas o n8n ainda nao respondeu.
echo           Ele pode estar atualizando o banco de dados. Acompanhe com:
echo               docker logs -f %CONTAINER%
if defined TEM_COPIA echo           O container anterior foi mantido como %CONTAINER_ANTIGO%.
if defined TEM_COPIA echo           Execute o script de novo mais tarde: com o n8n respondendo,
if defined TEM_COPIA echo           essa copia e removida automaticamente.
set "RC=1"
goto :Fim

:ErroCopiaExiste
echo.
echo   [ERRO] Apareceu uma copia de seguranca (%CONTAINER_ANTIGO%) durante a
echo          atualizacao. Nada foi alterado: o container atual continua como estava.
echo          Execute o script de novo para que essa copia seja avaliada.
set "RC=1"
goto :Fim

:ErroRemoverCopia
echo.
echo   [ERRO] Nao foi possivel remover %CONTAINER_ANTIGO% (veja a mensagem acima).
echo          O n8n atual nao foi alterado. Para remover a copia manualmente:
echo              docker rm -f %CONTAINER_ANTIGO%
set "RC=1"
goto :Fim

:Fim
call :Log Fim - codigo %RC%
echo.
pause
:FimSemPausa
endlocal & exit /b %RC%

rem ============================== SUB-ROTINAS =================================

rem ----------------------------------------------------------------------------
rem  :Validar "titulo"
rem  Confere todos os requisitos sem alterar nada. Preenche os resultados R_* e
rem  os contadores N_FALTA (o script resolve), N_ERRO (impede) e N_AVISO.
rem ----------------------------------------------------------------------------
:Validar
echo.
echo %~1
echo ----------------------------------------------------------
call :Log %~1
set /a N_FALTA=0
set /a N_ERRO=0
set /a N_AVISO=0

rem -- Docker: cliente e motor (base para varios itens abaixo)
where docker >nul 2>&1
if errorlevel 1 if exist "%DD_BIN%\docker.exe" set "PATH=%DD_BIN%;%PATH%"
set "TEM_DOCKER="
where docker >nul 2>&1 && set "TEM_DOCKER=1"
set "DOCKER_VERSAO=?"
if defined TEM_DOCKER for /f "tokens=3 delims=, " %%V in ('docker --version 2^>nul') do set "DOCKER_VERSAO=%%V"
rem Com a Plataforma de Maquina Virtual esperando reinicio, o motor do Docker
rem nao pode estar no ar, e consulta-lo faria o script esperar quase 1 minuto.
set "VMP=0"
set "VMP_LIDO="
call :VmpPendente
set "MOTOR_OK="
if defined TEM_DOCKER if not defined VMP_PENDENTE docker info >nul 2>&1 && set "MOTOR_OK=1"
set "MOTOR_SO="
if defined MOTOR_OK for /f "delims=" %%O in ('docker info --format "{{.OSType}}" 2^>nul') do set "MOTOR_SO=%%O"

rem -- 1. Sistema operacional. A versao minima do Docker Desktop atual (Windows
rem    10 22H2, build 19045; Windows 11 23H2, build 22631) e a falta de suporte
rem    ao Windows Server so impedem quando o Docker ainda sera instalado: com
rem    ele instalado, a atualizacao segue.
set "INSTALACAO="
for /f "tokens=3" %%T in ('reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v InstallationType 2^>nul ^| findstr /i /c:"InstallationType"') do set "INSTALACAO=%%T"
set "BUILD=0"
for /f "tokens=3" %%B in ('reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v CurrentBuildNumber 2^>nul ^| findstr /i /c:"CurrentBuildNumber"') do set "BUILD=%%B"
if not defined BUILD set "BUILD=0"
set "R_SO=OK"
if "%BUILD%"=="0" set "R_SO=AVISO"
if not defined TEM_DOCKER if not "%BUILD%"=="0" if %BUILD% LSS 19045 set "R_SO=ERRO"
if not defined TEM_DOCKER if %BUILD% GEQ 22000 if %BUILD% LSS 22631 set "R_SO=ANTIGO"
if not defined TEM_DOCKER if /i "%INSTALACAO%"=="Server" set "R_SO=SERVIDOR"
if /i not "%ARQ%"=="AMD64" if /i not "%ARQ%"=="ARM64" set "R_SO=ERRO"
if "%R_SO%"=="OK" call :Relatar OK "Windows 64 bits compativel (build %BUILD%)"
if "%R_SO%"=="AVISO" call :Relatar AVISO "Nao foi possivel identificar a versao do Windows"
if "%R_SO%"=="SERVIDOR" call :Relatar ERRO "Windows Server nao tem suporte do Docker Desktop - use Windows 10 ou 11"
if "%R_SO%"=="ANTIGO" call :Relatar AVISO "Windows 11 anterior ao 23H2 (build %BUILD%) - sem suporte oficial do Docker Desktop atual"
if "%R_SO%"=="ERRO" call :Relatar ERRO "Windows incompativel - o Docker Desktop exige Windows 10 22H2 (build 19045) ou Windows 11 23H2 (build 22631) de 64 bits"

rem -- 2. Memoria, espaco em disco e servico Servidor (exigencias do Docker). So
rem    impedem quando o Docker ainda sera instalado.
call :LerRecursos
set /a RAM_D=RAM_MB*10/1024
set /a RAM_I=RAM_D/10
set /a RAM_F=RAM_D%%10
set "DISCO_MIN=3"
if not defined TEM_DOCKER set "DISCO_MIN=10"
if %RAM_MB% EQU 0 call :Relatar AVISO "Nao foi possivel ler a memoria, o disco e os servicos da maquina"
if %RAM_MB% GTR 0 if %RAM_MB% LSS 7680 call :Relatar AVISO "Memoria de %RAM_I%,%RAM_F% GB - o Docker recomenda 8 GB"
if %RAM_MB% GEQ 7680 call :Relatar OK "Memoria de %RAM_I%,%RAM_F% GB"
if %RAM_MB% GTR 0 if %DISCO_LIVRE% GEQ %DISCO_MIN% call :Relatar OK "%DISCO_LIVRE% GB livres no disco %SystemDrive%"
if %RAM_MB% GTR 0 if %DISCO_LIVRE% LSS %DISCO_MIN% if not defined TEM_DOCKER call :Relatar ERRO "Pouco espaco livre em %SystemDrive% (%DISCO_LIVRE% GB) - para instalar o Docker sao necessarios %DISCO_MIN% GB"
if %RAM_MB% GTR 0 if %DISCO_LIVRE% LSS %DISCO_MIN% if defined TEM_DOCKER call :Relatar AVISO "Pouco espaco livre em %SystemDrive% (%DISCO_LIVRE% GB) - a atualizacao pode falhar"
if %RAM_MB% GTR 0 if "%LANMAN%"=="OK" call :Relatar OK "Servico Servidor (LanmanServer) em execucao e automatico"
if %RAM_MB% GTR 0 if not "%LANMAN%"=="OK" if not defined TEM_DOCKER call :Relatar ERRO "Servico Servidor (LanmanServer) parado ou nao automatico - o Docker exige que ele esteja em execucao e automatico"
if %RAM_MB% GTR 0 if not "%LANMAN%"=="OK" if defined TEM_DOCKER call :Relatar AVISO "Servico Servidor (LanmanServer) parado ou nao automatico - exigencia do Docker"

rem -- 3. Virtualizacao (se o motor do Docker ja responde, ela esta habilitada)
set "VIRT=1"
if not defined MOTOR_OK set "VIRT=2"
if not defined MOTOR_OK for /f "delims=" %%V in ('powershell -NoProfile -Command "try { $h = (Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).HypervisorPresent; $f = @(Get-CimInstance Win32_Processor -ErrorAction Stop)[0].VirtualizationFirmwareEnabled; if ($h -or $f) { 1 } else { 0 } } catch { 2 }" 2^>nul') do set "VIRT=%%V"
if "%VIRT%"=="1" call :Relatar OK "Virtualizacao habilitada"
if "%VIRT%"=="0" call :Relatar ERRO "Virtualizacao desabilitada - habilite Intel VT-x ou AMD-V (SVM) na BIOS/UEFI"
if not "%VIRT%"=="0" if not "%VIRT%"=="1" call :Relatar AVISO "Nao foi possivel confirmar se a virtualizacao esta habilitada"

rem -- 4. WSL 2: pacote do WSL e recurso "Plataforma de Maquina Virtual" do
rem    Windows. Com o motor do Docker em execucao, os dois ja funcionam; senao,
rem    sao necessarios tanto para instalar quanto para iniciar o Docker.
set "R_WSL=OK"
set "WSL_PACOTE="
if defined MOTOR_OK set "WSL_PACOTE=1"
if defined MOTOR_OK goto :WslConferido
call :TemPacoteWsl
if not defined VMP_LIDO call :LerVmp
if not defined WSL_PACOTE set "R_WSL=FALTA"
if not "%VMP%"=="1" set "R_WSL=FALTA"
if defined VMP_PENDENTE set "R_WSL=REINICIAR"
:WslConferido
if defined MOTOR_OK call :Relatar OK "WSL 2 em uso pelo Docker"
if not defined MOTOR_OK if "%R_WSL%"=="OK" call :Relatar OK "WSL 2 pronto (pacote do WSL e Plataforma de Maquina Virtual)"
if "%R_WSL%"=="FALTA" if not defined WSL_PACOTE call :Relatar FALTA "WSL 2 nao instalado (necessario para o Docker Desktop)"
if "%R_WSL%"=="FALTA" if defined WSL_PACOTE call :Relatar FALTA "Recurso Plataforma de Maquina Virtual do Windows desabilitado (sera habilitado)"
if "%R_WSL%"=="REINICIAR" call :Relatar ERRO "Plataforma de Maquina Virtual habilitada, mas falta reiniciar o Windows - veja abaixo"

rem -- 5. Versao do WSL: sempre a mais recente publicada pela Microsoft
set "R_WSL_VERSAO=PEND"
if defined WSL_PACOTE call :VersaoWsl
if defined WSL_PACOTE set "R_WSL_VERSAO=%WSL_ESTADO%"
if "%R_WSL_VERSAO%"=="DESATUALIZADA" if defined WSL_TENTADO set "R_WSL_VERSAO=NAOATUALIZADA"
if "%R_WSL_VERSAO%"=="ATUAL" call :Relatar OK "WSL na versao mais recente (%WSL_INSTALADA%)"
if "%R_WSL_VERSAO%"=="DESATUALIZADA" call :Relatar FALTA "WSL desatualizado: versao %WSL_INSTALADA%, disponivel %WSL_RECENTE% (sera atualizado)"
if "%R_WSL_VERSAO%"=="ABAIXO_MINIMO" call :Relatar FALTA "WSL %WSL_INSTALADA% abaixo da versao minima do Docker (%WSL_RECENTE%) - sera atualizado"
if "%R_WSL_VERSAO%"=="NAOATUALIZADA" call :Relatar AVISO "WSL continua desatualizado (versao %WSL_INSTALADA%, disponivel %WSL_RECENTE%)"
if "%R_WSL_VERSAO%"=="DESCONHECIDA" call :Relatar AVISO "Nao foi possivel consultar a versao mais recente do WSL (instalada: %WSL_INSTALADA%)"
if "%R_WSL_VERSAO%"=="SEMVERSAO" call :Relatar AVISO "Nao foi possivel ler a versao do WSL instalada"
if "%R_WSL_VERSAO%"=="PEND" call :Relatar PEND "Versao do WSL - sera conferida depois de instalar o WSL"

rem -- 6. Docker Desktop (instalado pela Microsoft Store quando falta)
set "R_DOCKER=OK"
if not defined TEM_DOCKER set "R_DOCKER=FALTA"
if defined TEM_DOCKER call :Relatar OK "Docker instalado (versao %DOCKER_VERSAO%)"
set "STORE_OK="
if not defined TEM_DOCKER call :TemStore
if not defined TEM_DOCKER if defined STORE_OK call :Relatar FALTA "Docker Desktop nao instalado (sera instalado pela Microsoft Store)"
if not defined TEM_DOCKER if not defined STORE_OK call :Relatar FALTA "Docker Desktop nao instalado (a Microsoft Store sera instalada antes)"

rem -- 7. Motor do Docker
set "R_MOTOR=OK"
if not defined TEM_DOCKER set "R_MOTOR=PEND"
if defined TEM_DOCKER if not defined MOTOR_OK set "R_MOTOR=FALTA"
if "%R_MOTOR%"=="FALTA" if not exist "%DD_EXE%" set "R_MOTOR=ERRO"
rem Sem o grupo docker-users na sessao atual, o Docker Desktop recusa o
rem usuario: inicia-lo so faria o script esperar ate o tempo esgotar.
if "%R_MOTOR%"=="FALTA" call :TemGrupoDocker
if "%R_MOTOR%"=="FALTA" if not defined GRUPO_DOCKER set "R_MOTOR=SEMGRUPO"
if "%R_MOTOR%"=="OK" call :Relatar OK "Motor do Docker em execucao"
if "%R_MOTOR%"=="FALTA" call :Relatar FALTA "Motor do Docker parado (o Docker Desktop sera iniciado)"
if "%R_MOTOR%"=="ERRO" call :Relatar ERRO "Motor do Docker parado e Docker Desktop nao encontrado - inicie o Docker manualmente"
if "%R_MOTOR%"=="SEMGRUPO" call :Relatar ERRO "Seu usuario ainda nao tem acesso ao Docker (grupo docker-users) - veja abaixo"
if "%R_MOTOR%"=="PEND" call :Relatar PEND "Motor do Docker - sera conferido depois de instalar o Docker"

rem -- 8. Inicio automatico do Docker Desktop junto com o Windows. Sem ele, o
rem    n8n fica fora do ar depois de reiniciar. So avisa: e ajustado antes de
rem    abrir o Docker ou, com ele ja aberto, na fase 3.
set "R_AUTO=PEND"
if defined TEM_DOCKER call :LerAutoStart
if "%R_AUTO%"=="SIM" call :Relatar OK "Docker Desktop inicia junto com o Windows"
if "%R_AUTO%"=="NAO" call :Relatar AVISO "Docker Desktop nao inicia com o Windows: depois de reiniciar, o n8n fica fora do ar (sera ajustado)"
if "%R_AUTO%"=="SEMARQUIVO" call :Relatar PEND "Inicio automatico do Docker - ajustado depois da primeira abertura do Docker"
if "%R_AUTO%"=="ILEGIVEL" call :Relatar AVISO "Nao foi possivel ler as configuracoes do Docker Desktop"
if "%R_AUTO%"=="PEND" call :Relatar PEND "Inicio automatico do Docker - sera conferido depois de instalar o Docker"

rem -- 9. Modo de containers Linux (a imagem do n8n e Linux)
set "R_LINUX=OK"
if not defined MOTOR_OK set "R_LINUX=PEND"
if defined MOTOR_OK if /i not "%MOTOR_SO%"=="linux" set "R_LINUX=FALTA"
if "%R_LINUX%"=="FALTA" if not exist "%DD_DIR%\DockerCli.exe" set "R_LINUX=ERRO"
if "%R_LINUX%"=="OK" call :Relatar OK "Docker em modo de containers Linux"
if "%R_LINUX%"=="FALTA" call :Relatar FALTA "Docker em modo de containers Windows (sera alternado para Linux)"
if "%R_LINUX%"=="ERRO" call :Relatar ERRO "Docker em modo de containers Windows - alterne para containers Linux"
if "%R_LINUX%"=="PEND" call :Relatar PEND "Modo de containers Linux - sera conferido com o Docker em execucao"

rem -- 10. Internet (apenas aviso: o download da fase 3 e quem decide de fato)
set "R_REDE=OK"
curl -s -o nul -m 15 https://registry-1.docker.io/v2/ >nul 2>&1 || set "R_REDE=AVISO"
if "%R_REDE%"=="OK" call :Relatar OK "Acesso ao Docker Hub pela internet"
if "%R_REDE%"=="AVISO" call :Relatar AVISO "Docker Hub nao respondeu - confira a internet (o download pode falhar)"

rem -- 11. Pasta de dados (e o backup a restaurar, se pedido com /restaurar)
call :PastaVazia "%PASTA_DADOS%"
set "R_DADOS=OK"
if not exist "%PASTA_DADOS%\" set "R_DADOS=CRIAR"
if defined RESTAURAR set "R_DADOS=RESTAURAR"
if defined RESTAURAR if not defined VAZIA set "R_DADOS=OCUPADA"
if defined RESTAURAR if not exist "%RESTAURAR%" set "R_DADOS=SEMARQUIVO"
if defined RESTAURAR_FEITO set "R_DADOS=OK"
rem    PASTA_DADOS mudou desde a criacao do container e a pasta nova esta vazia:
rem    o container novo seria um n8n do zero, com os dados esquecidos na antiga.
set "DADOS_ANTES="
if defined VAZIA if not defined RESTAURAR if defined MOTOR_OK call :DadosDoContainer
if defined DADOS_ANTES call :PastaVazia "%DADOS_ANTES%"
if defined DADOS_ANTES if not defined VAZIA set "R_DADOS=MUDOU"
if "%R_DADOS%"=="OK" call :Relatar OK "Pasta de dados existe: %PASTA_DADOS%"
if "%R_DADOS%"=="CRIAR" call :Relatar FALTA "Pasta de dados nao existe: %PASTA_DADOS% (sera criada)"
if "%R_DADOS%"=="RESTAURAR" call :Relatar FALTA "Dados serao restaurados do backup %RESTAURAR%"
if "%R_DADOS%"=="OCUPADA" call :Relatar ERRO "A pasta de dados %PASTA_DADOS% ja tem conteudo - a restauracao nao sobrescreve dados: mova ou esvazie a pasta"
if "%R_DADOS%"=="SEMARQUIVO" call :Relatar ERRO "Arquivo de backup nao encontrado: %RESTAURAR%"
if "%R_DADOS%"=="MUDOU" call :Relatar ERRO "PASTA_DADOS mudou: os dados do n8n estao em %DADOS_ANTES% e a pasta nova esta vazia - veja abaixo"
set "TESTE_PASTA=%PASTA_DADOS%\"
set "TESTE_SEM_TEMP=%TESTE_PASTA:\temp\=%"
if /i not "%TESTE_PASTA%"=="%TESTE_SEM_TEMP%" call :Relatar AVISO "A pasta de dados fica numa pasta Temp, que limpezas podem apagar - considere outra pasta em PASTA_DADOS (o script orienta a copia dos dados)"

rem -- 12. Porta: livre, ou ocupada pelo proprio container que sera substituido
set "PORTA_NOSSA="
set "PORTA_OUTRO="
set "PORTA_PID="
if defined MOTOR_OK for /f "tokens=1" %%N in ('docker ps --format "{{.Names}} {{.Ports}}" 2^>nul ^| findstr /c:":%PORTA%->"') do call :DonoDaPorta "%%N"
for /f "delims=" %%L in ('netstat -ano 2^>nul ^| findstr /r /c:":%PORTA%  *0\.0\.0\.0:0" /c:":%PORTA%  *\[::\]:0"') do for %%X in (%%L) do set "PORTA_PID=%%X"
set "R_PORTA=LIVRE"
if defined PORTA_PID set "R_PORTA=PROCESSO"
if defined PORTA_NOSSA set "R_PORTA=NOSSA"
if defined PORTA_OUTRO set "R_PORTA=CONTAINER"
if "%R_PORTA%"=="LIVRE" call :Relatar OK "Porta %PORTA% livre"
if "%R_PORTA%"=="NOSSA" call :Relatar OK "Porta %PORTA% em uso pelo proprio container %CONTAINER% (sera reaproveitada)"
if "%R_PORTA%"=="CONTAINER" call :Relatar ERRO "Porta %PORTA% em uso por outro container (%PORTA_OUTRO%) - pare-o ou altere PORTA no script"
if "%R_PORTA%"=="PROCESSO" call :Relatar ERRO "Porta %PORTA% em uso por outro programa (PID %PORTA_PID%) - encerre-o ou altere PORTA no script"

rem -- 13. Acesso pela rede: com ACESSO_REDE=SIM, o firewall do Windows precisa
rem    liberar a porta (regra criada pelo script nas redes privadas e de dominio)
set "R_FIREWALL=LOCAL"
if "%ACESSO_REDE%"=="SIM" set "R_FIREWALL=FALTA"
if "%ACESSO_REDE%"=="SIM" netsh advfirewall firewall show rule name="%REGRA_FIREWALL%" >nul 2>&1 && set "R_FIREWALL=OK"
if "%R_FIREWALL%"=="FALTA" if defined FIREWALL_TENTADO set "R_FIREWALL=TENTADO"
if "%R_FIREWALL%"=="LOCAL" call :Relatar OK "Acesso so por este computador (ACESSO_REDE=NAO)"
if "%R_FIREWALL%"=="OK" call :Relatar OK "Acesso pela rede liberado no firewall (porta %PORTA%)"
if "%R_FIREWALL%"=="FALTA" call :Relatar FALTA "Firewall sem regra para a porta %PORTA%: o acesso pela rede sera liberado nas redes privadas e de dominio"
if "%R_FIREWALL%"=="TENTADO" call :Relatar AVISO "A porta %PORTA% nao foi liberada no firewall: o acesso pela rede pode ficar bloqueado"
rem    Numa rede marcada como Publica o Windows bloqueia o acesso de outras
rem    maquinas mesmo com a regra: so o usuario pode marcar a rede como Privada.
if "%ACESSO_REDE%"=="SIM" if "%REDE_TIPO%"=="PUBLICA" call :Relatar AVISO "Rede marcada como Publica no Windows: outras maquinas so acessam o n8n depois de ela ser marcada como Privada"

rem -- 14. Copia de seguranca deixada por uma atualizacao anterior. Se o
rem    container atual responde, a copia sobrou de uma atualizacao que terminou
rem    bem e e removida na fase 3. Se nao responde, a copia e a ultima versao
rem    que funcionava: nada e alterado e o script explica as opcoes.
set "R_COPIA=PEND"
if defined MOTOR_OK set "R_COPIA=NAO"
if defined MOTOR_OK docker container inspect %CONTAINER_ANTIGO% >nul 2>&1 && set "R_COPIA=EXISTE"
if "%R_COPIA%"=="EXISTE" if "%R_PORTA%"=="NOSSA" curl -s -f -o nul -m 5 http://127.0.0.1:%PORTA%/healthz >nul 2>&1 && set "R_COPIA=SOBRA"
if "%R_COPIA%"=="NAO" call :Relatar OK "Nenhuma copia de seguranca pendente"
if "%R_COPIA%"=="SOBRA" call :Relatar OK "Copia %CONTAINER_ANTIGO% de uma atualizacao que terminou bem (sera removida)"
if "%R_COPIA%"=="EXISTE" call :Relatar ERRO "Copia %CONTAINER_ANTIGO% de uma atualizacao que nao terminou - veja abaixo"
if "%R_COPIA%"=="PEND" call :Relatar PEND "Copia de seguranca - sera conferida com o Docker em execucao"

rem -- 15. Fontes de download, conferidas so quando algo sera instalado
set "CONFERIR_FONTES="
set "FONTES_FALHA="
if "%R_DOCKER%"=="FALTA" set "CONFERIR_FONTES=1"
if "%R_WSL%"=="FALTA" set "CONFERIR_FONTES=1"
if defined CONFERIR_FONTES call :ConferirFontes
if defined CONFERIR_FONTES if not defined FONTES_FALHA call :Relatar OK "Fontes de download da instalacao acessiveis"
if defined FONTES_FALHA call :Relatar AVISO "Sem acesso a:%FONTES_FALHA% - a instalacao pode falhar"

echo ----------------------------------------------------------
echo   Resultado: %N_FALTA% a instalar ou corrigir, %N_ERRO% impedimento(s), %N_AVISO% aviso(s)
call :Log Resultado: %N_FALTA% a instalar ou corrigir, %N_ERRO% impedimento(s), %N_AVISO% aviso(s)
exit /b 0

:DonoDaPorta
if /i "%~1"=="%CONTAINER%" (set "PORTA_NOSSA=1") else (set "PORTA_OUTRO=%~1")
exit /b 0

rem  :LerRecursos - memoria (RAM_MB), espaco livre no disco do sistema em GB
rem  (DISCO_LIVRE), o estado do servico Servidor (LANMAN: OK, PARADO ou SEM) e
rem  o tipo da rede em uso (REDE_TIPO: PUBLICA se alguma placa de rede real
rem  estiver numa rede marcada como Publica; as placas virtuais ficam de fora)
:LerRecursos
set "RAM_MB=0"
set "DISCO_LIVRE=0"
set "LANMAN=?"
set "REDE_TIPO=?"
for /f "tokens=1-4" %%A in ('powershell -NoProfile -Command "try { $m = [int64]((Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).TotalPhysicalMemory / 1MB); $f = 'DeviceID=' + [char]39 + $env:SystemDrive + [char]39; $d = [int64]((Get-CimInstance Win32_LogicalDisk -Filter $f -ErrorAction Stop).FreeSpace / 1GB); $s = Get-Service LanmanServer -ErrorAction SilentlyContinue; if (-not $s) { $l = 'SEM' } elseif ($s.Status -eq 'Running' -and $s.StartType -eq 'Automatic') { $l = 'OK' } else { $l = 'PARADO' }; $r = 'OK'; try { $p = @(Get-NetConnectionProfile -ErrorAction Stop | Where-Object { $_.NetworkCategory -eq 'Public' -and $_.InterfaceAlias -notmatch 'vEthernet|WSL|Loopback|Docker' -and $_.IPv4Connectivity -ne 'NoTraffic' }); if ($p.Count -gt 0) { $r = 'PUBLICA' } } catch { $r = '?' }; '{0} {1} {2} {3}' -f $m, $d, $l, $r } catch { '0 0 ? ?' }" 2^>nul') do (set "RAM_MB=%%A" & set "DISCO_LIVRE=%%B" & set "LANMAN=%%C" & set "REDE_TIPO=%%D")
exit /b 0

rem  :TemPacoteWsl - define WSL_PACOTE se o pacote do WSL estiver instalado.
rem  Sem o pacote, o wsl.exe do Windows apenas responde que o WSL nao esta
rem  instalado e devolve erro.
:TemPacoteWsl
set "WSL_PACOTE="
wsl --version <nul >nul 2>&1 && set "WSL_PACOTE=1"
exit /b 0

rem  :VersaoWsl - compara a versao instalada do WSL com a mais recente publicada
rem  pela Microsoft no GitHub. WSL_ESTADO: ATUAL, DESATUALIZADA, ABAIXO_MINIMO
rem  (abaixo da 2.1.5 exigida pelo Docker), DESCONHECIDA (sem acesso ao GitHub)
rem  ou SEMVERSAO. Preenche tambem WSL_INSTALADA e WSL_RECENTE.
:VersaoWsl
set "WSL_ESTADO=SEMVERSAO"
set "WSL_INSTALADA=?"
set "WSL_RECENTE=?"
for /f "tokens=1-3" %%A in ('powershell -NoProfile -Command "$i = $null; $t = (& wsl.exe --version 2>$null | Out-String) -replace [char]0, ''; if ($t -match '(\d+\.\d+\.\d+)') { $i = [version]$Matches[1] }; if (-not $i) { 'SEMVERSAO ? ?'; exit }; $min = [version]'2.1.5'; $r = $null; try { $tag = (Invoke-RestMethod -Uri 'https://api.github.com/repos/microsoft/WSL/releases/latest' -Headers @{'User-Agent'='atualizar-n8n'} -TimeoutSec 8).tag_name; $r = [version]$tag } catch {}; if ($r -and $i -lt $r) { 'DESATUALIZADA {0} {1}' -f $i, $r } elseif ($i -lt $min) { 'ABAIXO_MINIMO {0} {1}' -f $i, $min } elseif ($r) { 'ATUAL {0} {1}' -f $i, $r } else { 'DESCONHECIDA {0} ?' -f $i }" 2^>nul') do (set "WSL_ESTADO=%%A" & set "WSL_INSTALADA=%%B" & set "WSL_RECENTE=%%C")
exit /b 0

rem  :LerVmp - le o estado do recurso "Plataforma de Maquina Virtual" do Windows
rem  em VMP: 1 = habilitado, 2 = desabilitado, 0 = nao foi possivel ler
:LerVmp
set "VMP=0"
set "VMP_LIDO=1"
for /f "delims=" %%M in ('powershell -NoProfile -Command "try { (Get-CimInstance Win32_OptionalFeature -Filter 'Name=''VirtualMachinePlatform''' -ErrorAction Stop).InstallState } catch { 0 }" 2^>nul') do set "VMP=%%M"
exit /b 0

rem  :VmpPendente - define VMP_PENDENTE quando o recurso ja foi habilitado mas o
rem  Windows ainda nao reiniciou: ha reinicio pendente e o servico do recurso
rem  (vmcompute) ainda nao existe. O estado do DISM nao serve: ele ja informa
rem  "habilitado" antes do reinicio. As duas primeiras checagens sao rapidas;
rem  o estado do recurso so e lido quando elas indicam o problema.
:VmpPendente
set "VMP_PENDENTE="
reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending" >nul 2>&1 || exit /b 0
sc query vmcompute >nul 2>&1 && exit /b 0
if not defined VMP_LIDO call :LerVmp
if "%VMP%"=="1" set "VMP_PENDENTE=1"
exit /b 0

rem  :TemStore - define STORE_OK se a Microsoft Store estiver instalada
:TemStore
set "STORE_OK="
powershell -NoProfile -Command "if (Get-AppxPackage -Name Microsoft.WindowsStore -ErrorAction SilentlyContinue) { exit 0 } else { exit 1 }" >nul 2>&1 && set "STORE_OK=1"
exit /b 0

rem  :GarantirStore - define STORE_OK se a Microsoft Store estiver instalada.
rem  Sem ela, tenta reinstala-la com "wsreset -i" e espera ate ESPERA_STORE segundos.
:GarantirStore
call :TemStore
if defined STORE_OK exit /b 0
echo   [Microsoft Store] Nao encontrada; instalando (wsreset -i)...
wsreset.exe -i
call :IniciarEspera
:GarantirStoreLaco
call :TemStore
if defined STORE_OK goto :GarantirStoreOk
call :Decorrido
if %DECORRIDO% GEQ %ESPERA_STORE% goto :GarantirStoreFalhou
call :Esperar 10
goto :GarantirStoreLaco
:GarantirStoreOk
echo   [Microsoft Store] Instalada.
call :Log Microsoft Store instalada
exit /b 0
:GarantirStoreFalhou
echo   [Microsoft Store] Nao foi possivel instalar a Store.
call :Log Microsoft Store nao instalada
exit /b 0

rem  :ConferirFontes - confere o acesso aos sites usados na instalacao
:ConferirFontes
set "FONTES_FALHA="
if "%R_DOCKER%"=="FALTA" curl -s -o nul -m 10 https://storeedgefd.dsx.mp.microsoft.com/v9.0 >nul 2>&1 || set "FONTES_FALHA=%FONTES_FALHA% Microsoft Store,"
curl -s -o nul -m 10 https://github.com >nul 2>&1 || set "FONTES_FALHA=%FONTES_FALHA% GitHub,"
if "%R_DOCKER%"=="FALTA" curl -s -o nul -m 10 https://desktop.docker.com >nul 2>&1 || set "FONTES_FALHA=%FONTES_FALHA% site do Docker,"
if defined FONTES_FALHA set "FONTES_FALHA=%FONTES_FALHA:~0,-1%"
exit /b 0

rem  :LerAutoStart - le a opcao "Start Docker Desktop when you sign in" do
rem  Docker Desktop (chave AutoStart do settings-store.json) em R_AUTO:
rem  SIM, NAO, SEMARQUIVO (o Docker nunca foi aberto) ou ILEGIVEL
:LerAutoStart
set "R_AUTO=ILEGIVEL"
for /f "delims=" %%A in ('powershell -NoProfile -Command "$p = Join-Path $env:APPDATA 'Docker\settings-store.json'; if (-not (Test-Path -LiteralPath $p)) { 'SEMARQUIVO' } else { try { $j = Get-Content -LiteralPath $p -Raw -ErrorAction Stop | ConvertFrom-Json; if ($j.AutoStart -eq $true) { 'SIM' } else { 'NAO' } } catch { 'ILEGIVEL' } }" 2^>nul') do set "R_AUTO=%%A"
exit /b 0

rem  :LigarAutoStart - liga a opcao de iniciar o Docker Desktop com o Windows.
rem  So a chave AutoStart do arquivo de configuracao e alterada; uma copia do
rem  arquivo original fica ao lado dele. Numa janela elevada com outra conta,
rem  nada e feito: a configuracao e de quem usa o Docker.
:LigarAutoStart
if defined JA_ELEVADO if defined USUARIO_SID call :MeuSid
if defined JA_ELEVADO if defined USUARIO_SID if /i not "%USUARIO_SID%"=="%MEU_SID%" exit /b 0
echo   Ligando o inicio automatico do Docker Desktop junto com o Windows...
powershell -NoProfile -Command "try { $p = Join-Path $env:APPDATA 'Docker\settings-store.json'; $q = [char]34; $k = $q + 'AutoStart' + $q; $t = [IO.File]::ReadAllText($p); if ($t -match ($k + '\s*:\s*true')) { exit 0 }; if ($t -match ($k + '\s*:\s*false')) { $n = $t -replace ($k + '\s*:\s*false'), ($k + ': true') } elseif ($t -match '^\s*\{\s*\}\s*$') { $n = '{' + $k + ': true}' } else { $n = $t -replace '^\s*\{', ('{' + $k + ': true, ') }; Copy-Item -LiteralPath $p -Destination ($p + '.bak-atualizar_n8n') -Force; [IO.File]::WriteAllText($p, $n, (New-Object Text.UTF8Encoding $false)); exit 0 } catch { exit 1 }"
if errorlevel 1 goto :LigarAutoStartFalhou
echo   Feito: o Docker Desktop passa a abrir com o Windows depois de ser aberto
echo   mais uma vez (o proprio Docker registra o inicio automatico ao abrir).
call :Log Inicio automatico do Docker Desktop ligado
exit /b 0
:LigarAutoStartFalhou
echo   [AVISO] Nao foi possivel ligar o inicio automatico do Docker Desktop.
call :Log Falha ao ligar o inicio automatico do Docker Desktop
exit /b 0

rem  :MostrarEnderecos - enderecos para abrir o n8n (com os da rede, se liberada)
:MostrarEnderecos
echo   Acesse http://localhost:%PORTA% no seu navegador.
if not "%ACESSO_REDE%"=="SIM" exit /b 0
for /f "delims=" %%A in ('powershell -NoProfile -Command "Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' -and $_.InterfaceAlias -notmatch 'vEthernet|WSL|Loopback|Docker' } | Select-Object -ExpandProperty IPAddress" 2^>nul') do echo   Na rede: http://%%A:%PORTA%
if not "%REDE_TIPO%"=="PUBLICA" exit /b 0
echo   Atencao: a rede deste computador esta marcada como Publica e, nela, o
echo   Windows bloqueia o acesso de outras maquinas. Se for uma rede confiavel
echo   (casa ou empresa), marque-a como Privada: Configuracoes, Rede e Internet,
echo   Wi-Fi ou Ethernet, propriedades da rede, Tipo de perfil de rede: Privada.
exit /b 0

rem  :PastaVazia "pasta" - define VAZIA se a pasta nao existir ou estiver vazia
:PastaVazia
set "VAZIA=1"
for /f "delims=" %%F in ('dir /b /a "%~1" 2^>nul') do set "VAZIA="
exit /b 0

rem  :DadosDoContainer - pasta de dados com que o container atual foi criado
rem  (lida da etiqueta), em DADOS_ANTES, quando for diferente de PASTA_DADOS
:DadosDoContainer
set "DADOS_ANTES="
set "ETIQUETA="
for /f "delims=" %%C in ('docker container inspect %CONTAINER% --format "{{.Config.Labels.atualizar_n8n_config}}" 2^>nul') do set "ETIQUETA=%%C"
if not defined ETIQUETA exit /b 0
for /f "tokens=3 delims=;" %%D in ("%ETIQUETA%") do set "DADOS_ANTES=%%D"
if not defined DADOS_ANTES exit /b 0
if /i not "%DADOS_ANTES:~0,6%"=="dados=" set "DADOS_ANTES="
if not defined DADOS_ANTES exit /b 0
set "DADOS_ANTES=%DADOS_ANTES:~6%"
if /i "%DADOS_ANTES%"=="%PASTA_DADOS%" set "DADOS_ANTES="
exit /b 0

rem  :EspacoBackup - define BACKUP_SEM_ESPACO se o disco de PASTA_BACKUPS nao
rem  comportar uma copia da pasta de dados (com folga de 10 por cento e 200 MB)
:EspacoBackup
set "BACKUP_SEM_ESPACO="
set "BACKUP_MB_PRECISA=?"
set "BACKUP_MB_LIVRE=?"
for /f "tokens=1-3" %%A in ('powershell -NoProfile -Command "try { $d = $env:PASTA_DADOS; $b = $env:PASTA_BACKUPS; $s = 0; if (Test-Path -LiteralPath $d) { $s = (Get-ChildItem -LiteralPath $d -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum }; if (-not $s) { $s = 0 }; $r = [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($b)); $l = (New-Object IO.DriveInfo $r).AvailableFreeSpace; $p = [int64]($s * 1.1) + 200MB; if ($l -lt $p) { 'FALTA {0} {1}' -f [int64]($p / 1MB), [int64]($l / 1MB) } else { 'OK 0 0' } } catch { 'OK 0 0' }" 2^>nul') do if "%%A"=="FALTA" (set "BACKUP_SEM_ESPACO=1" & set "BACKUP_MB_PRECISA=%%B" & set "BACKUP_MB_LIVRE=%%C")
exit /b 0

rem  :FazerBackup - gera PASTA_BACKUPS\n8n_AAAA-MM-DD_HHMMSS.zip com o conteudo
rem  da pasta de dados (o n8n deve estar parado) e mantem so os BACKUPS_MANTER
rem  mais recentes. Define BACKUP_ARQ; em caso de falha, BACKUP_ERRO.
:FazerBackup
set "BACKUP_ARQ="
set "BACKUP_ERRO="
call :PastaVazia "%PASTA_DADOS%"
if defined VAZIA exit /b 0
if not exist "%PASTA_BACKUPS%\" mkdir "%PASTA_BACKUPS%" 2>nul
if not exist "%PASTA_BACKUPS%\" goto :FazerBackupFalhou
set "BACKUP_ARQ=%PASTA_BACKUPS%\n8n_%HOJE%_%HORA_ARQ%.zip"
"%TAR%" -a -c -f "%BACKUP_ARQ%" -C "%PASTA_DADOS%" .
if errorlevel 1 goto :FazerBackupFalhou
if not exist "%BACKUP_ARQ%" goto :FazerBackupFalhou
echo       Backup dos dados: %BACKUP_ARQ%
call :Log Backup criado: %BACKUP_ARQ%
for /f "skip=%BACKUPS_MANTER% delims=" %%F in ('dir /b /o-n "%PASTA_BACKUPS%\n8n_*.zip" 2^>nul') do del "%PASTA_BACKUPS%\%%F" >nul 2>&1
exit /b 0
:FazerBackupFalhou
if defined BACKUP_ARQ del "%BACKUP_ARQ%" >nul 2>&1
set "BACKUP_ERRO=1"
call :Log ERRO ao criar o backup em %PASTA_BACKUPS%
exit /b 1

rem  :RestaurarDados - extrai o backup RESTAURAR na pasta de dados (vazia).
rem  Define RESTAURAR_FEITO; em caso de falha, RESTAURAR_ERRO.
:RestaurarDados
set "RESTAURAR_ERRO="
if defined RESTAURAR_FEITO exit /b 0
echo   [Dados] Restaurando o backup %RESTAURAR%
if not exist "%PASTA_DADOS%\" mkdir "%PASTA_DADOS%" 2>nul
"%TAR%" -x -f "%RESTAURAR%" -C "%PASTA_DADOS%"
if errorlevel 1 goto :RestaurarFalhou
call :PastaVazia "%PASTA_DADOS%"
if defined VAZIA goto :RestaurarFalhou
set "RESTAURAR_FEITO=1"
echo   [Dados] Backup restaurado em %PASTA_DADOS%
call :Log Backup restaurado: %RESTAURAR% em %PASTA_DADOS%
exit /b 0
:RestaurarFalhou
set "RESTAURAR_ERRO=1"
call :Log ERRO ao restaurar o backup %RESTAURAR%
exit /b 1

rem  :PrepararLog - cria a pasta de registros, apaga os com mais de 60 dias e
rem  define LOG_ARQ (vazio se nao for possivel gravar)
:PrepararLog
set "LOG_ARQ="
if not defined PASTA_LOGS exit /b 0
if not exist "%PASTA_LOGS%\" mkdir "%PASTA_LOGS%" 2>nul
if not exist "%PASTA_LOGS%\" exit /b 0
forfiles /p "%PASTA_LOGS%" /m "atualizar_n8n_*.log" /d -60 /c "cmd /c del @path" >nul 2>&1
set "LOG_ARQ=%PASTA_LOGS%\atualizar_n8n_%HOJE%.log"
type nul >>"%LOG_ARQ%" 2>nul || set "LOG_ARQ="
exit /b 0

rem  :Log texto - acrescenta uma linha com data e hora ao registro do dia
:Log
if not defined LOG_ARQ exit /b 0
rem Antes das 10h a hora vem com espaco no lugar do zero
set "LOG_HORA=%time: =0%"
>>"%LOG_ARQ%" echo %HOJE% %LOG_HORA:~0,8% %*
exit /b 0

rem  :OrientarPasta - como levar os dados para a pasta nova de PASTA_DADOS
:OrientarPasta
echo.
echo   Sobre a pasta de dados: o container atual usa %DADOS_ANTES%
echo   e PASTA_DADOS agora indica %PASTA_DADOS%, que esta vazia.
echo   Para levar os dados para a pasta nova, pare o n8n e copie a pasta antiga:
echo       docker stop %CONTAINER%
echo       robocopy "%DADOS_ANTES%" "%PASTA_DADOS%" /E
echo   e execute o script de novo. Para comecar um n8n vazio de proposito,
echo   remova antes o container atual: docker rm -f %CONTAINER%
exit /b 0

rem  :OrientarReinicio - como concluir uma instalacao que pede reinicio
:OrientarReinicio
echo.
echo   Sobre o reinicio: use a opcao Reiniciar do menu Iniciar. Com a
echo   Inicializacao Rapida do Windows, desligar e ligar de novo pode nao
echo   concluir a instalacao. Depois de reiniciar, execute o script de novo.
exit /b 0

rem  :MeuSid - SID da conta que executa o script, em MEU_SID
:MeuSid
set "MEU_SID="
for /f "tokens=2 delims=," %%S in ('%WHOAMI% /user /fo csv /nh 2^>nul') do set "MEU_SID=%%~S"
exit /b 0

rem  :TemGrupoDocker - define GRUPO_DOCKER se a sessao atual do Windows ja tem o
rem  grupo docker-users (entrar no grupo so vale depois de um novo logon)
:TemGrupoDocker
set "GRUPO_DOCKER="
%WHOAMI% /groups /fo csv /nh 2>nul | findstr /i /c:"docker-users" >nul && set "GRUPO_DOCKER=1"
exit /b 0

rem  :AcessoDockerOriginal - quando a instalacao foi elevada com OUTRA conta de
rem  administrador, inclui no grupo docker-users quem iniciou o script (o
rem  instalador do Docker so inclui a conta que o executou)
:AcessoDockerOriginal
if not defined USUARIO_SID exit /b 0
call :MeuSid
if /i "%USUARIO_SID%"=="%MEU_SID%" exit /b 0
echo   [Docker Desktop] Dando acesso ao Docker para quem iniciou o script...
powershell -NoProfile -Command "try { $n = (New-Object System.Security.Principal.SecurityIdentifier $env:USUARIO_SID).Translate([System.Security.Principal.NTAccount]).Value; net.exe localgroup docker-users $n /add *> $null; $c = $n.Split([char]92)[-1]; $m = net.exe localgroup docker-users | ForEach-Object { $_.Trim() }; if ($m -contains $c -or $m -contains $n) { exit 0 } else { exit 1 } } catch { exit 1 }"
if errorlevel 1 echo   [AVISO] Nao foi possivel dar o acesso. Um administrador deve incluir o usuario no grupo docker-users.
exit /b 0

rem  :ApagarPastaInstalador - remove a pasta temporaria do instalador do Docker
:ApagarPastaInstalador
if defined DD_PASTA_CRIADA rd /s /q "%DD_PASTA%" >nul 2>&1
set "DD_PASTA_CRIADA="
exit /b 0

rem  :OrientarCopia - opcoes quando sobrou a copia de uma atualizacao que nao terminou
:OrientarCopia
echo.
echo   Sobre a copia %CONTAINER_ANTIGO%: uma atualizacao anterior nao terminou e
echo   essa copia e a ultima versao que funcionava. Se o n8n ainda estiver
echo   iniciando, aguarde alguns minutos e execute o script de novo. Senao:
echo     - para voltar a versao anterior: antes, copie a pasta %PASTA_DADOS% para
echo       outro lugar, porque a versao nova pode ja ter atualizado o banco de
echo       dados e a anterior pode nao conseguir abri-lo. Os backups automaticos
echo       ficam em %PASTA_BACKUPS%. Depois execute:
echo           docker rm -f %CONTAINER%
echo           docker rename %CONTAINER_ANTIGO% %CONTAINER%
echo           docker start %CONTAINER%
echo     - para descartar a copia e tentar atualizar de novo, execute:
echo           docker rm %CONTAINER_ANTIGO%
exit /b 0

rem  :OrientarGrupo - como dar ao usuario o acesso ao Docker
:OrientarGrupo
echo.
echo   Sobre o acesso ao Docker: se o Docker acabou de ser instalado, reinicie o
echo   Windows pela opcao Reiniciar do menu Iniciar. Se ele foi instalado por
echo   outra conta, um administrador deve executar
echo       net localgroup docker-users "%USERDOMAIN%\%USERNAME%" /add
echo   e depois voce precisa sair e entrar de novo no Windows.
exit /b 0

rem  :Relatar SITUACAO "texto" - imprime e registra uma linha da validacao e soma
rem  o contador correspondente
:Relatar
if "%~1"=="OK" echo   [  OK   ] %~2
if "%~1"=="FALTA" echo   [ FALTA ] %~2
if "%~1"=="ERRO" echo   [ ERRO  ] %~2
if "%~1"=="AVISO" echo   [ AVISO ] %~2
if "%~1"=="PEND" echo   [  --   ] %~2
if "%~1"=="FALTA" set /a N_FALTA+=1
if "%~1"=="ERRO" set /a N_ERRO+=1
if "%~1"=="AVISO" set /a N_AVISO+=1
call :Log [%~1] %~2
exit /b 0

rem  :AguardarMotor - espera o motor do Docker responder. Retorna 0 ou 1 (tempo esgotado)
:AguardarMotor
echo   [Docker] Aguardando o motor do Docker ficar pronto (ate %ESPERA_DOCKER% s).
echo            Se o Docker Desktop pedir para aceitar o contrato de uso ou
echo            concluir a configuracao inicial, faca isso na janela dele.
call :IniciarEspera
:AguardarMotorLaco
docker info >nul 2>&1
if not errorlevel 1 goto :AguardarFim0
call :Decorrido
if %DECORRIDO% GEQ %ESPERA_DOCKER% goto :AguardarFim1
<nul set /p "=."
set "PONTOS=1"
call :Esperar 5
goto :AguardarMotorLaco

rem  :AguardarLinux - espera o motor responder em modo Linux. Retorna 0 ou 1
:AguardarLinux
call :IniciarEspera
:AguardarLinuxLaco
set "MOTOR_SO="
docker info >nul 2>&1 && for /f "delims=" %%O in ('docker info --format "{{.OSType}}" 2^>nul') do set "MOTOR_SO=%%O"
if /i "%MOTOR_SO%"=="linux" goto :AguardarFim0
call :Decorrido
if %DECORRIDO% GEQ %ESPERA_DOCKER% goto :AguardarFim1
<nul set /p "=."
set "PONTOS=1"
call :Esperar 5
goto :AguardarLinuxLaco

rem  :AguardarN8n - espera o n8n responder em /healthz
rem  Retorna 0 = respondeu, 1 = tempo esgotado, 2 = o container caiu
:AguardarN8n
call :IniciarEspera
:AguardarN8nLaco
set "C_ESTADO="
set "C_REINICIOS=0"
for /f "tokens=1,2" %%S in ('docker container inspect %CONTAINER% --format "{{.State.Status}} {{.RestartCount}}" 2^>nul') do (set "C_ESTADO=%%S" & set "C_REINICIOS=%%T")
if not defined C_ESTADO goto :AguardarFim2
if /i "%C_ESTADO%"=="exited" goto :AguardarFim2
if /i "%C_ESTADO%"=="dead" goto :AguardarFim2
if not "%C_REINICIOS%"=="0" goto :AguardarFim2
curl -s -f -o nul -m 5 http://127.0.0.1:%PORTA%/healthz >nul 2>&1
if not errorlevel 1 goto :AguardarFim0
call :Decorrido
if %DECORRIDO% GEQ %ESPERA_N8N% goto :AguardarFim1
<nul set /p "=."
set "PONTOS=1"
call :Esperar 3
goto :AguardarN8nLaco

rem  Saidas comuns das esperas: fecham a linha de pontos e devolvem o codigo
:AguardarFim0
if defined PONTOS echo.
exit /b 0
:AguardarFim1
if defined PONTOS echo.
exit /b 1
:AguardarFim2
if defined PONTOS echo.
exit /b 2

rem  :IniciarEspera e :Decorrido - medem a espera pelo relogio. Contar voltas do
rem  laco nao serve: com o Docker Desktop em erro, cada "docker info" demora
rem  quase 1 minuto para falhar.
:IniciarEspera
set "PONTOS="
call :Agora
set "INICIO_ESPERA=%AGORA%"
exit /b 0

:Decorrido
call :Agora
set /a "DECORRIDO=AGORA-INICIO_ESPERA"
if %DECORRIDO% LSS 0 set /a "DECORRIDO+=86400"
exit /b 0

rem  :Agora - segundos desde a meia-noite, em AGORA
:Agora
set "HORA=%time: =0%"
for /f "tokens=1-3 delims=:.," %%a in ("%HORA%") do set /a "AGORA=(10%%a%%100)*3600+(10%%b%%100)*60+(10%%c%%100)"
exit /b 0

rem  :Esperar N - pausa de N segundos (ping funciona mesmo sem teclado/console)
:Esperar
set /a PINGS=%~1+1
ping -n %PINGS% 127.0.0.1 >nul 2>&1
exit /b 0
