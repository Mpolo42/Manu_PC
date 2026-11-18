#!/usr/bin/bash
# Cenarios do atualizar_n8n.bat. Todas as ferramentas externas sao falsas
# (pasta mocks): nada e instalado e nenhum container de verdade e tocado. Os
# unicos programas reais usados sao cmd, findstr, tar e forfiles, sempre em
# pastas de teste.
#   uso: tests.sh SCRIPT.bat [filtro]      (rodar_testes.sh chama este arquivo)
#   filtro: expressao regular aplicada ao nome das funcoes t_* (ex.: backup|rede)
set -u
H="$(cd "$(dirname "$0")" && pwd)"
SRC="$1"
ONLY="${2-}"
win() { cygpath -w "$1"; }

# Pasta de trabalho com nome curto do Windows (sem espacos) e fora de pastas Temp
W="${ATUALIZAR_N8N_TESTES:-$(cygpath -u "$(cygpath -d "$LOCALAPPDATA")")/atualizar_n8n_testes}"
mkdir -p "$W"
# Ferramentas falsas copiadas para um caminho sem espacos nem acentos
HN="${HARNESS:-}"
if [ -z "$HN" ]; then
  HN="$W/harness_$$"
  rm -rf "$HN"; mkdir -p "$HN"
  cp -r "$H/mocks" "$H/runner.cmd" "$H/shim.exe" "$HN/"
  trap 'rm -rf "$HN"' EXIT
fi
pass=0; fail=0; failed=""

# ---------------------------------------------------------------- cenario
new() {  # new NOME [argumentos extras do sed]   (DADOS_REL muda a pasta de dados)
  NAME="$1"; shift
  D="$W/$NAME"; S="$D/state"
  rm -rf "$D"; mkdir -p "$D/bin" "$D/pf" "$D/temp" "$D/appdata" "$S/containers"
  for t in wsl curl powershell fltmc explorer ping netstat sc whoami reg dism wsreset netsh; do
    cp "$HN/shim.exe" "$D/bin/$t.exe"
  done
  local rel="${DADOS_REL:-dados/n8n}"
  DADOS_DIR="$D/$rel"
  BACKUPS_DIR="${DADOS_DIR}_backups"
  mkdir -p "$(dirname "$DADOS_DIR")"
  DADOS_W="$(win "$(dirname "$DADOS_DIR")")\\$(basename "$DADOS_DIR")"
  TEMP_W="$(win "$D/temp")"
  SCRIPT_W="$(win "$D/script.bat")"
  local esc="${DADOS_W//\\/\\\\}"
  # A copia difere do script real so nos valores de configuracao.
  # -b (binario) importa: sem ele o sed tira o CR de cada linha e o cmd.exe
  # passa a errar os rotulos. WHOAMI vira o nome simples para o falso responder.
  sed -b -e "s|^set \"PASTA_DADOS=.*\"|set \"PASTA_DADOS=${esc}\"|" \
         -e 's|^set "WHOAMI=.*"|set "WHOAMI=whoami"|' "$@" "$SRC" > "$D/script.bat"
  if [ "$(tr -cd '\r' < "$D/script.bat" | wc -c)" != "$(tr -cd '\n' < "$D/script.bat" | wc -c)" ]; then
    echo "TESTES: a copia do script nao esta em CRLF"; exit 2
  fi
  DOCKER_IN_PATH=""
  echo; echo "== $NAME"
}

has_winget()       { cp "$HN/shim.exe" "$D/bin/winget.exe"; }
docker_installed() { local d="$D/pf/Docker/Docker"; mkdir -p "$d/resources/bin"; : > "$d/Docker Desktop.exe"
                     cp "$HN/shim.exe" "$d/DockerCli.exe"; cp "$HN/shim.exe" "$d/resources/bin/docker.exe"; }
wsl_package()      { mkdir -p "$D/pf/WSL"; : > "$D/pf/WSL/wsl.exe"; }
wsl_installed()    { wsl_package; val vmp 1; }      # pacote + Plataforma de Maquina Virtual
data_dir()         { mkdir -p "$DADOS_DIR"; }
data_files()       { data_dir; echo "config-teste" > "$DADOS_DIR/config"; echo "banco-teste" > "$DADOS_DIR/database.sqlite"
                     mkdir -p "$DADOS_DIR/binaryData"; echo x > "$DADOS_DIR/binaryData/a.bin"; }
flag()             { : > "$S/$1"; }
val()              { echo "$2" > "$S/$1"; }
container()        { local c="$S/containers/$1"; mkdir -p "$c"; echo "$2" > "$c/image"; echo "$3" > "$c/status"
                     echo "${4-}" > "$c/ports"; echo "${5-0}" > "$c/restarts"
                     if [ -n "${6-}" ]; then echo "$6" > "$c/label"; fi; }
cstate()           { cat "$S/containers/$1/$2" 2>/dev/null; }
PORTS_N8N="0.0.0.0:5678->5678/tcp, [::]:5678->5678/tcp"

# Maquina com o Docker funcionando e o n8n_digital rodando a imagem informada.
ready_machine() {  # ready_machine IMAGEM_EM_USO [ESTADO]
  docker_installed; wsl_installed; DOCKER_IN_PATH=1; flag engine_up; data_dir
  container n8n_digital "$1" "${2-running}" "$PORTS_N8N" 0 "$(LABEL)"
  val image_id "$1"
}

# Cria um .zip com o tar do Windows (o mesmo que o script usa).
make_zip() {  # make_zip PASTA_ORIGEM ARQUIVO_ZIP
  local b="$D/make_zip.bat"
  mkdir -p "$(dirname "$2")"
  printf '@echo off\r\n"%%SystemRoot%%\\System32\\tar.exe" -a -c -f "%%ZIP%%" -C "%%ORIGEM%%" .\r\n' > "$b"
  ( export MSYS_NO_PATHCONV=1 ZIP="$(win "$2")" ORIGEM="$(win "$1")"
    cmd.exe /d /c "$(win "$b")" < /dev/null > /dev/null 2>&1 )
}
zip_ok() { [ -f "$1" ] && [ "$(head -c 2 "$1")" = "PK" ]; }

run() {  # run "ARGUMENTOS" [texto digitado]
  local args="$1"
  (
    cd "$D" || exit 1
    export MSYS_NO_PATHCONV=1 MSYS=noglob
    export MOCK_DIR="$(win "$HN/mocks")" MOCK_BASH='C:\Program Files\Git\usr\bin\bash.exe'
    export MOCK_STATE="$(win "$S")" MOCK_SHIM="$(win "$HN/shim.exe")"
    export T_PF="$(win "$D/pf")" T_TEMP="$TEMP_W" T_BIN="$(win "$D/bin")" T_APPDATA="$(win "$D/appdata")"
    export T_SCRIPT="$SCRIPT_W" T_ARGS="$args" T_DOCKER_IN_PATH="$DOCKER_IN_PATH"
    rm -f rc_win.txt
    # "timeout" impede que um cenario travado segure a bateria toda (rc 124).
    if [ $# -ge 2 ]; then printf '%s\r\n' "$2" | timeout 150 cmd.exe /d /c "$(win "$HN/runner.cmd")" > out.txt 2>&1
    else timeout 150 cmd.exe /d /c "$(win "$HN/runner.cmd")" < /dev/null > out.txt 2>&1; fi
    echo $? > rc.txt
  )
  if [ -f "$D/rc_win.txt" ]; then RC="$(tr -d ' \r\n' < "$D/rc_win.txt")"; else RC="$(cat "$D/rc.txt")"; fi
  OUT="$D/out.txt"; CALLS="$S/calls.log"; touch "$CALLS"
}

# -------------------------------------------------------------- conferencias
ok()  { pass=$((pass + 1)); echo "    ok    - $1"; }
bad() { fail=$((fail + 1)); failed="$failed $NAME"; echo "    FALHA - $1"; }

expect_rc()     { if [ "$RC" = "$1" ]; then ok "codigo de saida $1"; else bad "codigo de saida esperado $1, obtido $RC"; fi; }
expect_out()    { if grep -qF -- "$1" "$OUT"; then ok "saida contem: $1"; else bad "saida NAO contem: $1"; fi; }
expect_no_out() { if grep -qF -- "$1" "$OUT"; then bad "saida contem (nao devia): $1"; else ok "saida nao contem: $1"; fi; }
expect_true()   { local d="$1"; shift; if "$@"; then ok "$d"; else bad "$d"; fi; }

# Uma chamada registrada confere com o padrao se for igual ou comecar por "padrao ".
line_after() {  # line_after INICIO PADRAO -> numero da linha, se houver
  local n=0 l
  while IFS= read -r l; do
    n=$((n + 1)); [ "$n" -le "$1" ] && continue
    if [ "$l" = "$2" ] || [ "${l#"$2" }" != "$l" ]; then echo "$n"; return 0; fi
  done < "$CALLS"
  return 1
}
expect_call()    { if line_after 0 "$1" > /dev/null; then ok "chamou: $1"; else bad "NAO chamou: $1"; fi; }
expect_no_call() { if line_after 0 "$1" > /dev/null; then bad "chamou (nao devia): $1"; else ok "nao chamou: $1"; fi; }
expect_seq() {   # cada padrao precisa aparecer depois do anterior
  local pos=0 p n
  for p in "$@"; do
    if n="$(line_after "$pos" "$p")"; then pos="$n"; else bad "sequencia: faltou '$p' depois da linha $pos"; return; fi
  done
  ok "sequencia de $# chamadas na ordem certa"
}
expect_no_wsl_install() {
  expect_no_call "wsl --install"; expect_no_call "wsl --update"
  expect_no_call "winget install --exact --id Microsoft.WSL"
  expect_no_call "powershell <habilitar-vmp>"; expect_no_call "dism"
}
no_license() { ! grep -q -- '--accept-license' "$CALLS"; }
no_dir()  { [ ! -d "$1" ]; }
# Antes das 10h o %time% do cmd traz espaco no lugar do zero ("8:40:04")
log_bem_formado() { ! grep -avE '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2} ' "$1" | grep -q .; }
no_file() { [ ! -e "$1" ]; }
is_dir()  { [ -d "$1" ]; }
is_file() { [ -f "$1" ]; }
eq()      { [ "$1" = "$2" ]; }

LABEL() {  # LABEL [porta] [rede]
  echo "modelo=2;porta=${1:-5678};dados=${DADOS_W};fuso=America/Fortaleza;rede=${2:-SIM}"
}
RUN_LINE() {  # RUN_LINE [porta] [rede]
  local p="${1:-5678}" r="${2:-SIM}"
  if [ "$r" = "SIM" ]; then
    echo "docker run -d --name n8n_digital -p $p:5678 -v ${DADOS_W}:/home/node/.n8n --restart unless-stopped -e TZ=America/Fortaleza -e GENERIC_TIMEZONE=America/Fortaleza -e N8N_SECURE_COOKIE=false --label atualizar_n8n_config=$(LABEL "$p" SIM) n8nio/n8n"
  else
    echo "docker run -d --name n8n_digital -p 127.0.0.1:$p:5678 -v ${DADOS_W}:/home/node/.n8n --restart unless-stopped -e TZ=America/Fortaleza -e GENERIC_TIMEZONE=America/Fortaleza --label atualizar_n8n_config=$(LABEL "$p" NAO) n8nio/n8n"
  fi
}
WINGET_STORE="winget install --exact --id XP8CBJ40XLBWKX --source msstore"
WINGET_COMUNIDADE="winget install --exact --id Docker.DockerDesktop --source winget --override install --quiet --backend=wsl-2 --no-windows-containers"
BACKUP_NOVO="n8n_2026-11-17_134501.zip"

# Pasta em que o script baixou o instalador do Docker (vista na chamada do curl).
installer_dir() {
  local l; l="$(grep -a -o -- '-o [^ ]*DockerDesktopInstaller.exe' "$CALLS" | head -1)"
  l="${l#-o }"; REPLY="${l%\\DockerDesktopInstaller.exe}"
}
expect_private_installer_dir() {
  installer_dir
  local base="${SYSTEMROOT:-C:\\WINDOWS}\\Temp\\atualizar_n8n_"
  case "${REPLY,,}" in
    "${base,,}"*) ok "instalador baixado numa pasta propria: $REPLY" ;;
    *) bad "pasta do instalador inesperada: [$REPLY]" ;;
  esac
  if [ -n "$REPLY" ] && [ ! -d "$(cygpath -u "$REPLY")" ]; then ok "pasta do instalador removida"
  else bad "pasta do instalador nao foi removida: $REPLY"; fi
}

# ============================================================ PARAMETROS
t_args() {
  new args
  # "/?" e conferido fora desta bateria: o runner usa CALL, e o cmd transforma
  # "call x.bat /?" na ajuda do proprio CALL.
  run "/ajuda";     expect_rc 0; expect_out "Uso: script.bat"; expect_out "/verificar"
  # depois de um SHIFT, o nome continua o do script
  run "/sim /ajuda"; expect_rc 0; expect_out "Uso: script.bat"
  expect_out "/backup"; expect_out "/restaurar ARQUIVO"
  run "/xyz";       expect_rc 1; expect_out "Parametro desconhecido: /xyz"
  run "/restaurar"; expect_rc 1; expect_out "Informe o arquivo de backup depois de /restaurar"
  expect_no_out "FASE 1/3"
  expect_true "nenhuma ferramenta foi chamada" eq "$(wc -l < "$CALLS")" 0
}

t_lf_guard() {
  new lf_guard
  tr -d '\r' < "$SRC" > "$D/script.bat"      # o mesmo script salvo com quebras Unix
  run "/verificar"
  expect_rc 1
  expect_out "quebras de linha no formato Unix (LF)"
  expect_out "(Get-Content ARQUIVO) | Set-Content ARQUIVO"
  expect_no_out "FASE 1/3"
  expect_true "nenhuma ferramenta foi chamada" eq "$(wc -l < "$CALLS")" 0
}

# ======================================================= INSTALACAO DO ZERO
t_bare_verificar() {
  new bare_verificar
  run "/verificar"
  expect_rc 1
  expect_out "[  OK   ] Virtualizacao habilitada"
  expect_out "[  OK   ] Memoria de 16,0 GB"
  expect_out "[  OK   ] Servico Servidor (LanmanServer) em execucao e automatico"
  expect_out "[ FALTA ] WSL 2 nao instalado"
  expect_out "[  --   ] Versao do WSL - sera conferida depois de instalar o WSL"
  expect_out "[ FALTA ] Docker Desktop nao instalado (sera instalado pela Microsoft Store)"
  expect_out "[  --   ] Motor do Docker"
  expect_out "[  --   ] Modo de containers Linux"
  expect_out "[  OK   ] Acesso ao Docker Hub"
  expect_out "[ FALTA ] Pasta de dados nao existe"
  expect_out "[  OK   ] Porta 5678 livre"
  expect_out "[  OK   ] Acesso pela rede liberado no firewall (porta 5678)"
  expect_out "[  OK   ] Fontes de download da instalacao acessiveis"
  expect_out "Resultado: 3 a instalar ou corrigir, 0 impedimento(s), 0 aviso(s)"
  expect_no_out "FASE 2/3"
  expect_no_wsl_install; expect_no_call "winget"; expect_no_call "fltmc"
  expect_call "wsl --version"; expect_call "powershell <vmp>"
  expect_true "pasta de dados nao foi criada" no_dir "$DADOS_DIR"
}

t_fresh_install() {
  new fresh_install; flag admin; has_winget
  run "/sim"
  expect_rc 3010
  # O wsl.exe do Windows recusa --no-distribution: o pacote vem antes.
  expect_seq "winget install --exact --id Microsoft.WSL --source winget" \
             "wsl --version" \
             "powershell <habilitar-vmp>" \
             "$WINGET_STORE"
  expect_no_call "wsl --update"; expect_no_call "wsl --install"; expect_no_call "dism"
  expect_no_call "$WINGET_COMUNIDADE"
  expect_out "[WSL 2] Recurso habilitado"
  expect_true "nenhuma chamada aceita o contrato do Docker" no_license
  expect_out "REINICIAR O WINDOWS"
  expect_no_out "Deseja continuar"
  expect_no_call "powershell <elevar>"; expect_no_call "explorer"; expect_no_call "docker pull"
}

t_after_reboot() {
  new after_reboot; docker_installed; wsl_installed; DOCKER_IN_PATH=1
  val engine_up_after 3; val pull_new_id sha256:new
  run ""
  expect_rc 0
  expect_out "[ FALTA ] Motor do Docker parado"
  expect_no_out "Deseja continuar"
  expect_no_call "fltmc"; expect_no_wsl_install; expect_no_call "winget"
  expect_seq "explorer" "docker pull n8nio/n8n" "$(RUN_LINE)"
  expect_no_call "docker stop"; expect_no_call "docker rename"
  expect_out "REVALIDACAO DOS REQUISITOS"
  expect_out "ainda nao existe: sera criado do zero"
  expect_true "registro da criacao" grep -q "n8n criado: versao 1.200.0" "$D/logs/atualizar_n8n_2026-11-17.log"
  expect_out "ATUALIZACAO CONCLUIDA COM SUCESSO"
  expect_out "Versao atual:    1.200.0"
  expect_true "pasta de dados criada" is_dir "$DADOS_DIR"
}

t_confirm_no() {
  new confirm_no; flag admin; has_winget
  run "" "N"
  expect_rc 1
  expect_out "Deseja continuar?"; expect_out "Instalacao nao confirmada"
  expect_no_wsl_install; expect_no_call "winget"
}

t_confirm_yes() {
  new confirm_yes; flag admin; has_winget
  run "" "S"
  expect_rc 3010
  expect_out "- WSL 2 (pacote oficial da Microsoft"; expect_out "- Docker Desktop pela Microsoft Store"
  expect_seq "winget install --exact --id Microsoft.WSL" "powershell <habilitar-vmp>" "$WINGET_STORE"
}

t_confirm_eof() {
  # Ninguem responde: o tempo do choice (reduzido aqui de 600 s para 3 s)
  # precisa cair em "N" em vez de esperar para sempre.
  new confirm_eof -e 's|/t 600 /d N|/t 3 /d N|'; flag admin; has_winget
  run ""
  expect_rc 1
  expect_out "Instalacao nao confirmada"
  expect_no_wsl_install; expect_no_call "winget"
}

t_os_old_win10_install() {
  # Windows 10 anterior ao 22H2 e sem Docker: para antes de instalar
  new os_old_win10_install; flag admin; has_winget; val build 19044
  run "/sim"
  expect_rc 1
  expect_out "[ ERRO  ] Windows incompativel - o Docker Desktop exige Windows 10 22H2 (build 19045)"
  expect_no_wsl_install; expect_no_call "winget"
}

t_os_old_win10_docker_installed() {
  # o mesmo Windows antigo, mas com o Docker ja funcionando: a atualizacao segue
  new os_old_win10_docker_installed; ready_machine sha256:same; val build 19044
  run ""
  expect_rc 0
  expect_out "[  OK   ] Windows 64 bits compativel (build 19044)"
  expect_out "JA ESTA ATUALIZADO"
}

t_os_win11_22h2_install() {
  new os_win11_22h2_install; val build 22621
  run "/verificar"
  expect_out "[ AVISO ] Windows 11 anterior ao 23H2 (build 22621)"
  expect_out "0 impedimento(s)"
}

t_windows_server_install() {
  new windows_server_install; flag admin; has_winget; val insttype Server; val build 20348
  run "/sim"
  expect_rc 1
  expect_out "[ ERRO  ] Windows Server nao tem suporte do Docker Desktop"
  expect_no_wsl_install; expect_no_call "winget"
}

t_windows_server_docker_installed() {
  new windows_server_docker_installed; ready_machine sha256:same; val insttype Server; val build 20348
  run ""
  expect_rc 0
  expect_out "JA ESTA ATUALIZADO"
}

t_virt_off() {
  new virt_off; flag admin; has_winget; val virt 0
  run "/sim"
  expect_rc 1
  expect_out "[ ERRO  ] Virtualizacao desabilitada"
  expect_no_wsl_install; expect_no_call "winget"
}

t_virt_unknown() {
  new virt_unknown; val virt 2
  run "/verificar"
  expect_rc 1
  expect_out "[ AVISO ] Nao foi possivel confirmar se a virtualizacao"
  expect_out "0 impedimento(s), 1 aviso(s)"
}

# ---------------------------------------------------------------- recursos
t_pouca_memoria() {
  new pouca_memoria; ready_machine sha256:same; val recursos "4096 100 OK"
  run ""
  expect_rc 0
  expect_out "[ AVISO ] Memoria de 4,0 GB - o Docker recomenda 8 GB"
}

t_pouco_disco_instalacao() {
  new pouco_disco_instalacao; flag admin; has_winget; val recursos "16384 5 OK"
  run "/sim"
  expect_rc 1
  expect_out "[ ERRO  ] Pouco espaco livre em C: (5 GB) - para instalar o Docker sao necessarios 10 GB"
  expect_no_wsl_install; expect_no_call "winget"
}

t_pouco_disco_atualizacao() {
  new pouco_disco_atualizacao; ready_machine sha256:same; val recursos "16384 2 OK"
  run ""
  expect_rc 0
  expect_out "[ AVISO ] Pouco espaco livre em C: (2 GB) - a atualizacao pode falhar"
}

t_servidor_parado_instalacao() {
  new servidor_parado_instalacao; flag admin; has_winget; val recursos "16384 100 PARADO"
  run "/sim"
  expect_rc 1
  expect_out "[ ERRO  ] Servico Servidor (LanmanServer) parado ou nao automatico"
  expect_no_wsl_install; expect_no_call "winget"
}

t_servidor_parado_atualizacao() {
  new servidor_parado_atualizacao; ready_machine sha256:same; val recursos "16384 100 PARADO"
  run ""
  expect_rc 0
  expect_out "[ AVISO ] Servico Servidor (LanmanServer) parado ou nao automatico"
}

t_recursos_ilegiveis() {
  new recursos_ilegiveis; val recursos "0 0 ?"
  run "/verificar"
  expect_out "[ AVISO ] Nao foi possivel ler a memoria, o disco e os servicos da maquina"
  expect_no_out "Servico Servidor"
  expect_out "0 impedimento(s)"
}

t_fontes_sem_acesso() {
  new fontes_sem_acesso; flag sem_github; flag sem_store_rede
  run "/verificar"
  expect_out "[ AVISO ] Sem acesso a: Microsoft Store, GitHub - a instalacao pode falhar"
}

# ----------------------------------------------------- WSL e recurso do Windows
t_wsl_pkg_winget_fail_update_ok() {
  new wsl_pkg_winget_fail_update_ok; flag admin; has_winget; flag fail_winget_wsl
  run "/sim"
  expect_rc 3010
  expect_seq "winget install --exact --id Microsoft.WSL" "wsl --update" "powershell <habilitar-vmp>" "$WINGET_STORE"
}

t_wsl_pkg_fail() {
  new wsl_pkg_fail; flag admin; has_winget; flag fail_winget_wsl; flag fail_wsl_update
  run "/sim"
  expect_rc 1
  expect_out "Nao foi possivel instalar ou atualizar o WSL 2 automaticamente"
  expect_out "winget install --exact --id Microsoft.WSL"
  expect_out "Enable-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform"
  expect_no_call "powershell <habilitar-vmp>"
  expect_no_call "$WINGET_STORE"
}

t_wsl_no_winget() {
  # sem winget: pacote do WSL pelo "wsl --update" e Docker pelo site oficial
  new wsl_no_winget; flag admin
  run "/sim"
  expect_rc 3010
  expect_seq "wsl --update" "powershell <habilitar-vmp>" "curl -L --fail" "DockerDesktopInstaller install --quiet"
}

t_wsl_enable_fail() {
  new wsl_enable_fail; flag admin; has_winget; flag fail_enable_ps; flag fail_dism
  run "/sim"
  expect_rc 1
  expect_out "Nao foi possivel instalar ou atualizar o WSL 2 automaticamente"
  expect_no_call "$WINGET_STORE"
}

t_wsl_enable_rc3010() {
  new wsl_enable_rc3010; flag admin; has_winget; flag fail_enable_ps; val dism_rc 3010; flag vmp_stays_pending
  run "/sim"
  expect_rc 3010
  expect_out "[WSL 2] Recurso habilitado"
  expect_seq "powershell <habilitar-vmp>" "dism /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart /quiet"
  expect_call "$WINGET_STORE"
}

t_wsl_enable_odd_rc_vmp_on() {
  new wsl_enable_odd_rc_vmp_on; flag admin; has_winget; flag fail_enable_ps; val dism_rc 5
  run "/sim"
  expect_rc 3010
  expect_call "$WINGET_STORE"
}

t_wsl_enable_odd_rc_vmp_off() {
  new wsl_enable_odd_rc_vmp_off; flag admin; has_winget; flag fail_enable_ps; flag fail_dism; val dism_rc 5
  run "/sim"
  expect_rc 1
  expect_out "Nao foi possivel instalar ou atualizar o WSL 2 automaticamente"
  expect_no_call "$WINGET_STORE"
}

t_wsl_vmp_off_pkg_present() {
  new wsl_vmp_off_pkg_present; flag admin; has_winget; wsl_package
  run "/sim"
  expect_rc 3010
  expect_out "[ FALTA ] Recurso Plataforma de Maquina Virtual do Windows desabilitado"
  expect_no_call "winget install --exact --id Microsoft.WSL"; expect_no_call "wsl --update"
  expect_seq "powershell <habilitar-vmp>" "$WINGET_STORE"
}

t_wsl_pkg_missing_vmp_on() {
  new wsl_pkg_missing_vmp_on; flag admin; has_winget; val vmp 1
  run "/sim"
  expect_rc 3010
  expect_no_call "powershell <habilitar-vmp>"; expect_no_call "dism"
  expect_seq "winget install --exact --id Microsoft.WSL" "$WINGET_STORE"
  expect_out "REINICIAR O WINDOWS"
  expect_no_call "explorer"; expect_no_call "docker pull"
}

t_enable_ps_fails_dism_ok() {
  new enable_ps_fails_dism_ok; flag admin; has_winget; wsl_package; flag fail_enable_ps
  run "/sim"
  expect_rc 3010
  expect_out "mock: falha no Enable-WindowsOptionalFeature"
  expect_seq "powershell <habilitar-vmp>" "dism /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart /quiet" \
             "$WINGET_STORE"
}

t_docker_installed_vmp_disabled() {
  # Docker instalado e recurso do Windows desligado (a tela "Virtual Machine
  # Platform is not enabled" do Docker): o script habilita e pede reinicio
  new docker_installed_vmp_disabled; docker_installed; wsl_package; DOCKER_IN_PATH=1; data_dir; flag admin
  run "/sim"
  expect_rc 3010
  expect_out "[ FALTA ] Recurso Plataforma de Maquina Virtual do Windows desabilitado (sera habilitado)"
  expect_out "- Recurso Plataforma de Maquina Virtual do Windows (exige reiniciar)"
  expect_no_out "- WSL 2 (pacote oficial"
  expect_call "powershell <habilitar-vmp>"
  expect_no_call "winget"; expect_no_call "explorer"; expect_no_call "dism"
  expect_out "Use a opcao Reiniciar do menu Iniciar"
}

t_vmp_pending_reboot() {
  new vmp_pending_reboot; docker_installed; wsl_installed; DOCKER_IN_PATH=1; data_dir; flag engine_up; flag reboot_pending
  run ""
  expect_rc 1
  expect_out "[ ERRO  ] Plataforma de Maquina Virtual habilitada, mas falta reiniciar o Windows"
  expect_out "Sobre o reinicio: use a opcao Reiniciar do menu Iniciar"
  expect_no_call "docker info"; expect_no_call "explorer"; expect_no_call "powershell <habilitar-vmp>"
}

t_vmp_active_other_pending() {
  new vmp_active_other_pending; ready_machine sha256:same; flag reboot_pending; flag vmcompute
  run ""
  expect_rc 0
  expect_out "JA ESTA ATUALIZADO"
  expect_no_out "falta reiniciar"
}

t_engine_running_skips_wsl() {
  new engine_running_skips_wsl; ready_machine sha256:same
  run "/verificar"
  expect_out "[  OK   ] WSL 2 em uso pelo Docker"
  expect_out "[  OK   ] WSL na versao mais recente (3.0.5)"
  expect_no_call "wsl --version"; expect_no_call "powershell <vmp>"
}

# ------------------------------------------------ WSL sempre atualizado
t_wsl_update_available() {
  new wsl_update_available; ready_machine sha256:same; flag admin; val wsl_versao "DESATUALIZADA 3.0.4 3.0.5"
  run "/sim"
  expect_rc 0
  expect_out "[ FALTA ] WSL desatualizado: versao 3.0.4, disponivel 3.0.5 (sera atualizado)"
  expect_out "- Atualizacao do WSL: versao 3.0.4 para 3.0.5"
  expect_seq "wsl --update" "docker pull n8nio/n8n"
  expect_out "[WSL 2] WSL na versao 3.0.5."
  expect_out "JA ESTA ATUALIZADO"
}

t_wsl_update_declined() {
  # a atualizacao do WSL e opcional: recusada, o n8n e atualizado mesmo assim
  new wsl_update_declined; ready_machine sha256:same; flag admin; val wsl_versao "DESATUALIZADA 3.0.4 3.0.5"
  run "" "N"
  expect_rc 0
  expect_out "ficam para a proxima execucao"
  expect_no_call "wsl --update"
  expect_out "[ AVISO ] WSL continua desatualizado"
  expect_out "JA ESTA ATUALIZADO"
}

t_wsl_update_fails() {
  new wsl_update_fails; ready_machine sha256:same; flag admin; val wsl_versao "DESATUALIZADA 3.0.4 3.0.5"; flag fail_wsl_update
  run "/sim"
  expect_rc 0
  expect_call "wsl --update"
  expect_out "[AVISO] O WSL nao foi atualizado; o n8n sera atualizado mesmo assim."
  expect_out "JA ESTA ATUALIZADO"
}

t_wsl_update_uac_denied() {
  # sem administrador e UAC recusado: so itens opcionais, o n8n segue
  new wsl_update_uac_denied; ready_machine sha256:same; val wsl_versao "DESATUALIZADA 3.0.4 3.0.5"; flag uac_cancel
  run "/sim"
  expect_rc 0
  expect_call "powershell <elevar>"
  expect_out "ficam para a proxima execucao"
  expect_out "JA ESTA ATUALIZADO"
}

t_wsl_update_elevates() {
  new wsl_update_elevates; ready_machine sha256:same; val wsl_versao "DESATUALIZADA 3.0.4 3.0.5"
  run "/sim"
  expect_rc 0
  expect_call "powershell <elevar> script=[$SCRIPT_W] args=[/sim /elevado /usuario:S-1-5-21-MOCK-1001]"
  expect_no_call "docker pull"
}

t_wsl_below_minimum_updated() {
  new wsl_below_minimum_updated; ready_machine sha256:same; flag admin; val wsl_versao "ABAIXO_MINIMO 2.0.0 2.1.5"
  run "/sim"
  expect_rc 0
  expect_out "[ FALTA ] WSL 2.0.0 abaixo da versao minima do Docker (2.1.5)"
  expect_call "wsl --update"
  expect_out "JA ESTA ATUALIZADO"
}

t_wsl_below_minimum_fails() {
  new wsl_below_minimum_fails; ready_machine sha256:same; flag admin; val wsl_versao "ABAIXO_MINIMO 2.0.0 2.1.5"; flag fail_wsl_update
  run "/sim"
  expect_rc 1
  expect_out "Nao foi possivel instalar ou atualizar o WSL 2 automaticamente"
  expect_no_call "docker pull"
}

t_wsl_below_minimum_declined() {
  # abaixo do minimo do Docker e obrigatorio: recusar interrompe
  new wsl_below_minimum_declined; ready_machine sha256:same; flag admin; val wsl_versao "ABAIXO_MINIMO 2.0.0 2.1.5"
  run "" "N"
  expect_rc 1
  expect_out "Instalacao nao confirmada"
  expect_no_call "docker pull"
}

t_wsl_version_offline() {
  new wsl_version_offline; ready_machine sha256:same; val wsl_versao "DESCONHECIDA 3.0.5 ?"
  run ""
  expect_rc 0
  expect_out "[ AVISO ] Nao foi possivel consultar a versao mais recente do WSL (instalada: 3.0.5)"
  expect_no_call "wsl --update"
}

# --------------------------------------------- Docker pela Microsoft Store
t_docker_only_store() {
  new docker_only_store; wsl_installed; flag admin; has_winget
  run "/sim"
  expect_rc 3010
  expect_out "[  OK   ] WSL 2 pronto"
  expect_no_wsl_install
  expect_call "$WINGET_STORE"
  expect_no_call "$WINGET_COMUNIDADE"
  expect_out "REINICIAR O WINDOWS"
  expect_no_call "explorer"; expect_no_call "docker pull"
  expect_no_call "powershell <docker-users>"
}

t_store_fail_community_ok() {
  # Store recusada ou fora do ar: o repositorio do winget e a alternativa
  new store_fail_community_ok; wsl_installed; flag admin; has_winget; flag fail_winget_store
  run "/sim"
  expect_rc 3010
  expect_seq "$WINGET_STORE" "$WINGET_COMUNIDADE"
  expect_out "A instalacao pela Store nao foi concluida"
  expect_true "nenhuma chamada aceita o contrato do Docker" no_license
}

t_store_missing_installed_by_wsreset() {
  new store_missing_installed_by_wsreset; wsl_installed; flag admin; has_winget; flag sem_store
  run "/sim"
  expect_rc 3010
  expect_out "[ FALTA ] Docker Desktop nao instalado (a Microsoft Store sera instalada antes)"
  expect_seq "wsreset -i" "$WINGET_STORE"
  expect_out "[Microsoft Store] Instalada."
}

t_store_missing_wsreset_fails() {
  new store_missing_wsreset_fails -e 's|^set "ESPERA_STORE=.*"|set "ESPERA_STORE=3"|'
  wsl_installed; flag admin; has_winget; flag sem_store; flag fail_wsreset
  run "/sim"
  expect_rc 3010
  expect_out "[Microsoft Store] Nao foi possivel instalar a Store."
  expect_no_call "$WINGET_STORE"
  expect_call "$WINGET_COMUNIDADE"
}

t_winget_fail_fallback() {
  new winget_fail_fallback; wsl_installed; flag admin; has_winget; flag fail_winget_store; flag fail_winget
  run "/sim"
  expect_rc 3010
  expect_out "O winget nao concluiu a instalacao"
  expect_seq "$WINGET_STORE" "$WINGET_COMUNIDADE" "curl -L --fail" \
             "DockerDesktopInstaller install --quiet --backend=wsl-2 --no-windows-containers"
  expect_private_installer_dir
}

t_download_fallback() {
  new download_fallback; wsl_installed; flag admin
  run "/sim"
  expect_rc 3010
  expect_no_call "winget"
  expect_seq "curl -L --fail --retry 2 -o" "powershell <assinatura>" \
             "DockerDesktopInstaller install --quiet --backend=wsl-2 --no-windows-containers"
  expect_private_installer_dir
  expect_true "nenhuma chamada aceita o contrato do Docker" no_license
  expect_out "REINICIAR O WINDOWS"
}

t_download_bad_signature() {
  new download_bad_signature; wsl_installed; flag admin; flag bad_signature
  run "/sim"
  expect_rc 1
  expect_out "nao tem assinatura digital valida da Docker Inc"
  expect_no_call "DockerDesktopInstaller"
  expect_private_installer_dir
}

t_download_fake_docker_signer() {
  new download_fake_docker_signer; wsl_installed; flag admin
  val signer_subject "CN=Docker Tools Ltda, O=Docker Tools Ltda, C=BR"
  run "/sim"
  expect_rc 1
  expect_out "nao tem assinatura digital valida da Docker Inc"
  expect_no_call "DockerDesktopInstaller"
  expect_private_installer_dir
}

t_download_fail() {
  new download_fail; wsl_installed; flag admin; flag fail_download
  run "/sim"
  expect_rc 1
  expect_out "Nao foi possivel instalar o Docker Desktop automaticamente"
  expect_no_call "powershell <assinatura>"; expect_no_call "DockerDesktopInstaller"
  expect_private_installer_dir
}

t_installer_fail() {
  new installer_fail; wsl_installed; flag admin; flag fail_installer
  run "/sim"
  expect_rc 1
  expect_call "DockerDesktopInstaller install --quiet --backend=wsl-2 --no-windows-containers"
  expect_out "Nao foi possivel instalar o Docker Desktop automaticamente"
  expect_no_call "docker pull"
  expect_private_installer_dir
}

# ------------------------------------------------- elevacao e outra conta
t_elevate() {
  new elevate; has_winget
  run "/sim"
  expect_rc 0
  expect_call "powershell <elevar> script=[$SCRIPT_W] args=[/sim /elevado /usuario:S-1-5-21-MOCK-1001]"
  expect_out "nova janela, como administrador"
  expect_no_wsl_install; expect_no_call "winget"
}

t_elevate_recriar() {
  new elevate_recriar; has_winget
  run "/recriar /sim"
  expect_rc 0
  expect_call "powershell <elevar> script=[$SCRIPT_W] args=[/sim /elevado /recriar /usuario:S-1-5-21-MOCK-1001]"
}

t_elevate_cancel() {
  new elevate_cancel; has_winget; flag uac_cancel
  run "/sim"
  expect_rc 1
  expect_out "A permissao de administrador foi negada"
  expect_no_wsl_install
}

t_elevate_loop_guard() {
  new elevate_loop_guard; has_winget
  run "/sim /elevado"
  expect_rc 1
  expect_out "Nao foi possivel obter permissao de administrador"
  expect_no_call "powershell <elevar>"; expect_no_wsl_install
}

t_ots_grant() {
  new ots_grant; flag admin; has_winget; wsl_installed
  run "/sim /elevado /usuario:S-1-5-21-OUTRO-1002"
  expect_rc 3010
  expect_seq "$WINGET_STORE" "powershell <docker-users> sid=[S-1-5-21-OUTRO-1002]"
}

t_same_user_no_grant() {
  new same_user_no_grant; flag admin; has_winget; wsl_installed
  run "/sim /elevado /usuario:S-1-5-21-MOCK-1001"
  expect_rc 3010
  expect_no_call "powershell <docker-users>"
}

t_ots_grant_fail() {
  new ots_grant_fail; flag admin; has_winget; wsl_installed; flag fail_grant
  run "/sim /elevado /usuario:S-1-5-21-OUTRO-1002"
  expect_rc 3010
  expect_out "[AVISO] Nao foi possivel dar o acesso"
}

t_no_docker_users() {
  new no_docker_users; docker_installed; wsl_installed; DOCKER_IN_PATH=1; data_dir; flag no_docker_users
  run ""
  expect_rc 1
  expect_out "[ ERRO  ] Seu usuario ainda nao tem acesso ao Docker (grupo docker-users)"
  expect_out "net localgroup docker-users"
  expect_no_call "explorer"; expect_no_call "docker pull"
}

# ================================================ ATUALIZACOES DO N8N
t_update() {
  new update; ready_machine sha256:old; val pull_new_id sha256:new
  val netstat_out "  TCP    0.0.0.0:5678           0.0.0.0:0              LISTENING       4321"
  run ""
  expect_rc 0
  expect_out "[  OK   ] Docker instalado (versao 99.1.2)"
  expect_out "em uso pelo proprio container n8n_digital"
  expect_out "Nada a instalar ou ajustar"
  expect_no_call "powershell <virtualizacao>"; expect_no_call "powershell <vmp>"
  expect_no_call "fltmc"; expect_no_call "explorer"
  expect_seq "docker pull n8nio/n8n" "docker stop -t 30 n8n_digital" \
             "docker rename n8n_digital n8n_digital_anterior" "$(RUN_LINE)" "docker rm n8n_digital_anterior" \
             "docker image rm sha256:old"
  expect_out "Versao anterior: 1.100.0"; expect_out "Versao atual:    1.200.0"
  expect_true "registro da atualizacao" grep -q "n8n atualizado: versao anterior 1.100.0 - versao atual 1.200.0" "$D/logs/atualizar_n8n_2026-11-17.log"
  expect_out "A imagem da versao anterior foi removida para liberar espaco."
  expect_out "Na rede: http://192.168.0.10:5678"
  expect_true "container novo tem a etiqueta da configuracao" eq "$(cstate n8n_digital label)" "$(LABEL)"
  expect_true "container novo usa a imagem nova" eq "$(cstate n8n_digital image)" sha256:new
  expect_true "copia do container antigo removida" no_dir "$S/containers/n8n_digital_anterior"
}

t_up_to_date() {
  new up_to_date; ready_machine sha256:same
  run ""
  expect_rc 0
  expect_call "docker pull n8nio/n8n"
  expect_no_call "docker stop"; expect_no_call "docker run"; expect_no_call "docker rename"
  expect_out "JA ESTA ATUALIZADO"; expect_out "Versao em uso: 1.200.0"
  expect_out "Na rede: http://192.168.0.10:5678"
}

t_recriar() {
  new recriar; ready_machine sha256:same
  run "/recriar"
  expect_rc 0
  expect_out "Parametro /recriar informado"
  expect_seq "docker stop -t 30 n8n_digital" "docker rename n8n_digital n8n_digital_anterior" "$(RUN_LINE)"
  expect_no_call "docker image rm"
}

t_stopped_same_image() {
  new stopped_same_image; ready_machine sha256:same exited
  run ""
  expect_rc 0
  expect_out "o container nao esta em execucao: sera recriado"
  expect_seq "docker rename n8n_digital n8n_digital_anterior" "$(RUN_LINE)"
  expect_true "container em execucao" eq "$(cstate n8n_digital status)" running
}

t_pull_fail() {
  new pull_fail; ready_machine sha256:old; flag fail_pull
  run ""
  expect_rc 1
  expect_out "Nao foi possivel baixar a imagem"; expect_out "O n8n atual nao foi alterado"
  expect_no_call "docker stop"; expect_no_call "docker run"
  expect_true "container antigo segue em execucao" eq "$(cstate n8n_digital status)" running
}

t_stop_fail() {
  new stop_fail; ready_machine sha256:old; val pull_new_id sha256:new; flag fail_stop
  run ""
  expect_rc 1
  expect_out "Nao foi possivel parar o container"
  expect_no_call "docker rename"; expect_no_call "docker run"
}

t_rename_fail() {
  new rename_fail; ready_machine sha256:old; val pull_new_id sha256:new; flag fail_rename
  run ""
  expect_rc 1
  expect_out "Nao foi possivel preparar a troca"
  expect_seq "docker stop -t 30 n8n_digital" "docker start n8n_digital"
  expect_no_call "docker run"
  expect_true "container antigo voltou a rodar" eq "$(cstate n8n_digital status)" running
}

t_rename_fail_sem_reinicio() {
  new rename_fail_sem_reinicio; ready_machine sha256:old; val pull_new_id sha256:new; flag fail_rename; flag fail_start
  run ""
  expect_rc 1
  expect_out "O container atual nao voltou a rodar. Para inicia-lo, execute: docker start n8n_digital"
  expect_no_out "foi iniciado novamente"
}

t_run_fail_rollback() {
  new run_fail_rollback; ready_machine sha256:old; val pull_new_id sha256:new; flag fail_run
  run ""
  expect_rc 1
  expect_seq "docker rename n8n_digital n8n_digital_anterior" "$(RUN_LINE)" "docker rm -f n8n_digital" \
             "docker rename n8n_digital_anterior n8n_digital" "docker start n8n_digital"
  expect_out "O container anterior foi restaurado e esta em execucao novamente"
  expect_true "container restaurado usa a imagem antiga" eq "$(cstate n8n_digital image)" sha256:old
  expect_true "container restaurado em execucao" eq "$(cstate n8n_digital status)" running
  expect_true "nao sobrou copia" no_dir "$S/containers/n8n_digital_anterior"
}

t_rollback_fail() {
  new rollback_fail; ready_machine sha256:old; val pull_new_id sha256:new; flag fail_run; flag fail_start
  run ""
  expect_rc 1
  expect_out "a restauracao automatica falhou"
  expect_out "docker start n8n_digital"
}

t_first_install_run_fail() {
  new first_install_run_fail; docker_installed; wsl_installed; DOCKER_IN_PATH=1; flag engine_up; data_dir
  val pull_new_id sha256:new; flag fail_run
  run ""
  expect_rc 1
  expect_call "docker rm -f n8n_digital"
  expect_no_call "docker rename"; expect_no_call "docker start"
  expect_true "nao sobrou container pela metade" no_dir "$S/containers/n8n_digital"
}

t_crash() {
  new crash; ready_machine sha256:old; val pull_new_id sha256:new; val run_status exited
  run ""
  expect_rc 1
  expect_out "o n8n nao permaneceu em execucao"
  expect_out "mock log: n8n falhou ao iniciar"
  expect_out "preservado como n8n_digital_anterior"
  expect_call "docker logs --tail 20 n8n_digital"
  expect_no_call "docker rm n8n_digital_anterior"
  expect_true "container antigo preservado" is_dir "$S/containers/n8n_digital_anterior"
}

t_restart_loop() {
  new restart_loop; ready_machine sha256:old; val pull_new_id sha256:new
  val run_status restarting; val run_restarts 2
  run ""
  expect_rc 1
  expect_out "o n8n nao permaneceu em execucao"
  expect_true "container antigo preservado" is_dir "$S/containers/n8n_digital_anterior"
}

t_health_slow() {
  new health_slow; ready_machine sha256:old; val pull_new_id sha256:new; val health_ok_after 4
  run ""
  expect_rc 0
  expect_out "ATUALIZACAO CONCLUIDA COM SUCESSO"
  expect_true "consultou /healthz 4 vezes" eq "$(cat "$S/health_polls")" 4
}

t_health_timeout() {
  new health_timeout -e 's|^set "ESPERA_N8N=.*"|set "ESPERA_N8N=9"|'
  ready_machine sha256:old; val pull_new_id sha256:new; flag health_never
  run ""
  expect_rc 1
  expect_out "o n8n ainda nao respondeu"
  expect_out "mantido como n8n_digital_anterior"
  expect_no_call "docker rm n8n_digital_anterior"
  expect_true "container antigo preservado" is_dir "$S/containers/n8n_digital_anterior"
}

t_only_folder() {
  new only_folder; ready_machine sha256:old; val pull_new_id sha256:new; rmdir "$DADOS_DIR"
  run ""
  expect_rc 0
  expect_out "[ FALTA ] Pasta de dados nao existe"
  expect_no_out "Deseja continuar"; expect_no_call "fltmc"
  expect_out "REVALIDACAO DOS REQUISITOS"
  expect_out "ATUALIZACAO CONCLUIDA COM SUCESSO"
  expect_true "pasta de dados criada" is_dir "$DADOS_DIR"
}

t_no_internet() {
  new no_internet; ready_machine sha256:old; val pull_new_id sha256:new; flag no_internet
  run ""
  expect_rc 0
  expect_out "[ AVISO ] Docker Hub nao respondeu"
  expect_out "0 impedimento(s), 1 aviso(s)"
}

t_docker_not_in_path() {
  new docker_not_in_path; ready_machine sha256:old; val pull_new_id sha256:new; DOCKER_IN_PATH=""
  run ""
  expect_rc 0
  expect_out "[  OK   ] Docker instalado (versao 99.1.2)"
  expect_out "ATUALIZACAO CONCLUIDA COM SUCESSO"
}

t_engine_timeout() {
  new engine_timeout -e 's|^set "ESPERA_DOCKER=.*"|set "ESPERA_DOCKER=15"|'
  docker_installed; wsl_installed; DOCKER_IN_PATH=1
  run ""
  expect_rc 1
  expect_call "explorer"
  expect_out "nao ficou pronto em 15 segundos"
  expect_no_call "docker pull"
}

t_engine_no_desktop() {
  new engine_no_desktop; cp "$HN/shim.exe" "$D/bin/docker.exe"
  run ""
  expect_rc 1
  expect_out "[ ERRO  ] Motor do Docker parado e Docker Desktop nao encontrado"
  expect_no_call "explorer"; expect_no_wsl_install
}

t_wait_uses_clock() {
  # cada "docker info" leva 6 s e falha (Docker Desktop parado numa tela de
  # erro): com 5 s de prazo, o laco de espera tenta uma vez so
  new wait_uses_clock -e 's|^set "ESPERA_DOCKER=.*"|set "ESPERA_DOCKER=5"|'
  docker_installed; wsl_installed; DOCKER_IN_PATH=1; data_dir; val info_slow 6
  run ""
  expect_rc 1
  expect_out "nao ficou pronto em 5 segundos"
  expect_true "docker info chamado 3 vezes (validacao, ajuste e 1 volta)" eq "$(grep -c '^docker info$' "$CALLS")" 3
}

t_windows_mode() {
  new windows_mode; docker_installed; wsl_installed; DOCKER_IN_PATH=1; flag engine_up; data_dir
  val ostype windows; val pull_new_id sha256:new
  run ""
  expect_rc 0
  expect_out "[ FALTA ] Docker em modo de containers Windows"
  expect_seq "DockerCli -SwitchLinuxEngine" "docker pull n8nio/n8n" "$(RUN_LINE)"
  expect_no_call "fltmc"
}

t_windows_mode_fail() {
  new windows_mode_fail -e 's|^set "ESPERA_DOCKER=.*"|set "ESPERA_DOCKER=10"|'
  docker_installed; wsl_installed; DOCKER_IN_PATH=1; flag engine_up; data_dir
  val ostype windows; flag fail_switch
  run ""
  expect_rc 1
  expect_out "Nao foi possivel alternar o Docker para containers Linux"
  expect_no_call "docker pull"
}

# ---------------------------------------------------------------- porta
t_port_other_container() {
  new port_other_container; docker_installed; wsl_installed; DOCKER_IN_PATH=1; flag engine_up; data_dir
  container outro sha256:x running "0.0.0.0:5678->80/tcp"
  run "/sim"
  expect_rc 1
  expect_out "[ ERRO  ] Porta 5678 em uso por outro container (outro)"
  expect_out "impedimento"
  expect_no_call "docker pull"
}

t_port_other_process() {
  new port_other_process; docker_installed; wsl_installed; DOCKER_IN_PATH=1; flag engine_up; data_dir
  val netstat_out "  TCP    [::]:5678              [::]:0                 LISTENING       7777"
  run ""
  expect_rc 1
  expect_out "[ ERRO  ] Porta 5678 em uso por outro programa (PID 7777)"
  expect_no_call "docker pull"
}

t_port_lookalikes() {
  new port_lookalikes; ready_machine sha256:same
  # o container esta parado: a porta e julgada so pelo netstat
  echo exited > "$S/containers/n8n_digital/status"
  printf '%s\n' \
    "  TCP    0.0.0.0:15678          0.0.0.0:0              LISTENING       1111" \
    "  TCP    0.0.0.0:56780          0.0.0.0:0              LISTENING       2222" \
    "  TCP    192.168.0.5:5678       93.184.216.34:443      ESTABLISHED     3333" \
    "  UDP    0.0.0.0:5678           *:*                                    4444" > "$S/netstat_out"
  run "/verificar"
  expect_out "[  OK   ] Porta 5678 livre"
}

t_port_busy_bare() {
  new port_busy_bare; flag admin; has_winget
  val netstat_out "  TCP    0.0.0.0:5678           0.0.0.0:0              LISTENING       9999"
  run "/sim"
  expect_rc 1
  expect_out "em uso por outro programa (PID 9999)"
  expect_no_wsl_install; expect_no_call "winget"
}

# ------------------------------------------- configuracao e copia de seguranca
t_config_drift_port() {
  new config_drift_port -e 's|^set "PORTA=5678"|set "PORTA=5679"|'
  ready_machine sha256:same
  run ""
  expect_rc 0
  expect_out "A configuracao do script mudou: o container sera recriado."
  expect_out "no container: modelo=2;porta=5678;"
  expect_out "no script:    modelo=2;porta=5679;"
  expect_seq "docker stop -t 30 n8n_digital" "docker rename n8n_digital n8n_digital_anterior" \
             "$(RUN_LINE 5679)" "docker rm n8n_digital_anterior"
  expect_no_call "docker image rm"
  expect_out "Acesse http://localhost:5679"
  expect_no_out "JA ESTA ATUALIZADO"
}

t_config_legacy_container() {
  new config_legacy_container; ready_machine sha256:same; rm -f "$S/containers/n8n_digital/label"
  run ""
  expect_rc 0
  expect_out "O container foi criado sem as opcoes atuais do script: sera recriado."
  expect_seq "docker stop -t 30 n8n_digital" "$(RUN_LINE)"
  expect_true "container novo tem a etiqueta da configuracao" eq "$(cstate n8n_digital label)" "$(LABEL)"
}

t_config_modelo_antigo() {
  # container criado pela versao anterior do script (etiqueta modelo=1)
  new config_modelo_antigo; ready_machine sha256:same
  echo "modelo=1;porta=5678;dados=${DADOS_W};fuso=America/Fortaleza" > "$S/containers/n8n_digital/label"
  run ""
  expect_rc 0
  expect_out "A configuracao do script mudou: o container sera recriado."
  expect_call "$(RUN_LINE)"
}

t_config_same_case() {
  new config_same_case; ready_machine sha256:same
  LABEL | tr '[:lower:]' '[:upper:]' > "$S/containers/n8n_digital/label"
  run ""
  expect_rc 0
  expect_out "JA ESTA ATUALIZADO"
  expect_no_call "docker stop"
}

t_config_unreadable() {
  new config_unreadable; ready_machine sha256:same; flag label_read_fails
  run ""
  expect_rc 0
  expect_out "JA ESTA ATUALIZADO"
  expect_no_call "docker stop"
}

t_old_image_in_use() {
  new old_image_in_use; ready_machine sha256:old; val pull_new_id sha256:new; flag fail_image_rm
  run ""
  expect_rc 0
  expect_call "docker image rm sha256:old"
  expect_no_out "A imagem da versao anterior foi removida"
  expect_out "ATUALIZACAO CONCLUIDA COM SUCESSO"
}

t_stale_backup() {
  new stale_backup; ready_machine sha256:old; val pull_new_id sha256:new
  container n8n_digital_anterior sha256:older exited
  run ""
  expect_rc 0
  expect_out "Copia n8n_digital_anterior de uma atualizacao que terminou bem (sera removida)"
  expect_seq "docker rm n8n_digital_anterior" "docker image rm sha256:older" "docker pull n8nio/n8n" \
             "docker rename n8n_digital n8n_digital_anterior" "$(RUN_LINE)" "docker rm n8n_digital_anterior" \
             "docker image rm sha256:old"
  expect_no_call "docker rm -f n8n_digital_anterior"
  expect_true "nao sobrou copia" no_dir "$S/containers/n8n_digital_anterior"
}

t_verificar_backup_sobra() {
  new verificar_backup_sobra; ready_machine sha256:same
  container n8n_digital_anterior sha256:older exited
  run "/verificar"
  expect_rc 0
  expect_out "(sera removida)"
  expect_no_call "docker rm"
  expect_true "copia ainda existe" is_dir "$S/containers/n8n_digital_anterior"
}

t_backup_after_failed_update() {
  new backup_after_failed_update; ready_machine sha256:new exited; val pull_new_id sha256:new
  container n8n_digital_anterior sha256:old exited
  run ""
  expect_rc 1
  expect_out "[ ERRO  ] Copia n8n_digital_anterior de uma atualizacao que nao terminou"
  expect_out "docker rename n8n_digital_anterior n8n_digital"
  expect_out "antes, copie a pasta"
  expect_no_call "docker stop"; expect_no_call "docker rm"; expect_no_call "docker rename"; expect_no_call "docker pull"
  expect_true "copia preservada" eq "$(cstate n8n_digital_anterior image)" sha256:old
}

t_backup_current_unhealthy() {
  new backup_current_unhealthy; ready_machine sha256:old; val pull_new_id sha256:new; flag health_never
  container n8n_digital_anterior sha256:older exited
  run ""
  expect_rc 1
  expect_out "de uma atualizacao que nao terminou"
  expect_no_call "docker stop"; expect_no_call "docker rm"
  expect_true "container atual segue em execucao" eq "$(cstate n8n_digital status)" running
}

t_backup_guard() {
  new backup_guard; ready_machine sha256:old; val pull_new_id sha256:new; flag backup_appears_on_pull
  run ""
  expect_rc 1
  expect_out "Apareceu uma copia de seguranca (n8n_digital_anterior)"
  expect_out "Execute o script de novo para que essa copia seja avaliada"
  expect_no_out "docker rm -f n8n_digital"
  expect_no_call "docker stop"; expect_no_call "docker rename"; expect_no_call "docker rm"
  expect_true "container atual segue em execucao" eq "$(cstate n8n_digital status)" running
}

t_backup_without_container() {
  new backup_without_container; docker_installed; wsl_installed; DOCKER_IN_PATH=1; flag engine_up; data_dir
  val pull_new_id sha256:new; container n8n_digital_anterior sha256:older exited
  run ""
  expect_rc 1
  expect_out "[ ERRO  ] Copia n8n_digital_anterior de uma atualizacao que nao terminou"
  expect_out "docker rename n8n_digital_anterior n8n_digital"
  expect_no_call "docker pull"; expect_no_call "docker rm"; expect_no_call "docker run"
  expect_true "copia preservada" is_dir "$S/containers/n8n_digital_anterior"
}

t_sobra_rm_fails() {
  new sobra_rm_fails; ready_machine sha256:old; val pull_new_id sha256:new
  container n8n_digital_anterior sha256:older exited; val fail_rm_name n8n_digital_anterior
  run ""
  expect_rc 1
  expect_out "Nao foi possivel remover n8n_digital_anterior"
  expect_out "docker rm -f n8n_digital_anterior"
  expect_no_call "docker pull"; expect_no_call "docker stop"
}

t_run_conflict_keeps_existing() {
  new run_conflict_keeps_existing; ready_machine sha256:old; val pull_new_id sha256:new; val fail_inspect_once n8n_digital
  run ""
  expect_rc 1
  expect_out "Nenhum container anterior para parar"
  expect_out "O novo container nao pode ser criado"
  expect_no_call "docker rm -f n8n_digital"; expect_no_call "docker stop"
  expect_true "container original segue em execucao" eq "$(cstate n8n_digital status)" running
  expect_true "container original usa a imagem antiga" eq "$(cstate n8n_digital image)" sha256:old
}

# ================================================================ BACKUP
t_backup_antes_da_troca() {
  new backup_antes_da_troca; ready_machine sha256:old; val pull_new_id sha256:new; data_files
  run ""
  expect_rc 0
  expect_seq "docker stop -t 30 n8n_digital" "docker rename n8n_digital n8n_digital_anterior" "$(RUN_LINE)"
  expect_true "backup .zip criado com o tar do Windows" zip_ok "$BACKUPS_DIR/$BACKUP_NOVO"
  expect_out "Backup dos dados antes da troca:"
  expect_out "ATUALIZACAO CONCLUIDA COM SUCESSO"
}

t_backup_dados_vazios() {
  # pasta de dados vazia: nada a guardar, a atualizacao segue
  new backup_dados_vazios; ready_machine sha256:old; val pull_new_id sha256:new
  run ""
  expect_rc 0
  expect_true "nenhum backup criado" no_dir "$BACKUPS_DIR"
  expect_no_out "Backup dos dados antes da troca"
}

t_backup_retencao() {
  new backup_retencao; ready_machine sha256:old; val pull_new_id sha256:new; data_files
  mkdir -p "$BACKUPS_DIR"
  for d in 01 02 03 04 05 06; do echo PK > "$BACKUPS_DIR/n8n_2026-01-${d}_000000.zip"; done
  run ""
  expect_rc 0
  expect_true "ficaram 5 backups" eq "$(ls "$BACKUPS_DIR" | grep -c '^n8n_.*\.zip$')" 5
  expect_true "os 2 mais antigos foram apagados" no_file "$BACKUPS_DIR/n8n_2026-01-01_000000.zip"
  expect_true "o segundo mais antigo foi apagado" no_file "$BACKUPS_DIR/n8n_2026-01-02_000000.zip"
  expect_true "o mais novo ficou" zip_ok "$BACKUPS_DIR/$BACKUP_NOVO"
}

t_backup_sem_espaco() {
  new backup_sem_espaco; ready_machine sha256:old; val pull_new_id sha256:new; data_files; flag sem_espaco_backup
  run ""
  expect_rc 1
  expect_out "Falta espaco para o backup dos dados"
  expect_no_call "docker stop"; expect_no_call "docker rename"
  expect_true "container atual segue em execucao" eq "$(cstate n8n_digital status)" running
}

t_backup_falha() {
  new backup_falha -e 's|^set "TAR=.*"|set "TAR=tar_falha"|'
  cp "$HN/shim.exe" "$D/bin/tar_falha.exe"
  ready_machine sha256:old; val pull_new_id sha256:new; data_files
  run ""
  expect_rc 1
  expect_seq "docker stop -t 30 n8n_digital" "tar -a -c -f" "docker start n8n_digital"
  expect_out "Nao foi possivel gerar o backup dos dados"
  expect_no_call "docker rename"; expect_no_call "docker run"
  expect_true "container atual voltou a rodar" eq "$(cstate n8n_digital status)" running
}

t_backup_avulso() {
  new backup_avulso; ready_machine sha256:same; data_files
  run "/backup"
  expect_rc 0
  expect_seq "docker stop -t 30 n8n_digital" "docker start n8n_digital" "curl -s -f -o nul -m 5 http://127.0.0.1:5678/healthz"
  expect_true "backup .zip criado" zip_ok "$BACKUPS_DIR/$BACKUP_NOVO"
  expect_out "n8n em execucao novamente."
  # o nome do script, nao o do parametro (o SHIFT desloca o parametro zero)
  expect_out "BACKUP CONCLUIDO"; expect_out "script.bat /restaurar \"$(win "$BACKUPS_DIR")\\$BACKUP_NOVO\""
  expect_no_out "FASE 1/3"; expect_no_call "docker pull"
  expect_true "n8n em execucao de novo" eq "$(cstate n8n_digital status)" running
}

t_backup_avulso_sem_dados() {
  new backup_avulso_sem_dados; ready_machine sha256:same
  run "/backup"
  expect_rc 1
  expect_out "nao ha o que salvar"
  expect_no_call "docker stop"
}

t_backup_avulso_docker_parado() {
  # sem motor do Docker o n8n ja esta parado: so gera o .zip
  new backup_avulso_docker_parado; docker_installed; DOCKER_IN_PATH=1; data_files
  run "/backup"
  expect_rc 0
  expect_no_call "docker stop"; expect_no_call "docker start"
  expect_true "backup .zip criado" zip_ok "$BACKUPS_DIR/$BACKUP_NOVO"
}

t_backup_avulso_falha() {
  new backup_avulso_falha -e 's|^set "TAR=.*"|set "TAR=tar_falha"|'
  cp "$HN/shim.exe" "$D/bin/tar_falha.exe"
  ready_machine sha256:same; data_files
  run "/backup"
  expect_rc 1
  expect_out "Nao foi possivel gerar o backup dos dados"
  expect_true "n8n em execucao de novo" eq "$(cstate n8n_digital status)" running
}

t_backup_avulso_start_falha() {
  # backup feito, mas o n8n nao volta a rodar: o usuario e avisado
  new backup_avulso_start_falha; ready_machine sha256:same; data_files; flag fail_start
  run "/backup"
  expect_rc 0
  expect_true "backup .zip criado" zip_ok "$BACKUPS_DIR/$BACKUP_NOVO"
  expect_out "[AVISO] O n8n nao voltou a responder. Confira com: docker logs n8n_digital"
  expect_no_out "n8n em execucao novamente"
}

t_backup_avulso_sem_resposta() {
  # o container sobe, mas o n8n nao responde no prazo: o usuario e avisado
  new backup_avulso_sem_resposta -e 's|^set "ESPERA_N8N=.*"|set "ESPERA_N8N=6"|'
  ready_machine sha256:same; data_files; flag health_never
  run "/backup"
  expect_rc 0
  expect_true "backup .zip criado" zip_ok "$BACKUPS_DIR/$BACKUP_NOVO"
  expect_out "[AVISO] O n8n nao voltou a responder"
  expect_no_out "n8n em execucao novamente"
}

t_backup_falha_sem_reinicio() {
  new backup_falha_sem_reinicio -e 's|^set "TAR=.*"|set "TAR=tar_falha"|'
  cp "$HN/shim.exe" "$D/bin/tar_falha.exe"
  ready_machine sha256:old; val pull_new_id sha256:new; data_files; flag fail_start
  run ""
  expect_rc 1
  expect_out "Nao foi possivel gerar o backup dos dados"
  expect_out "O n8n nao voltou a rodar. Para inicia-lo, execute: docker start n8n_digital"
  expect_no_out "O n8n esta em execucao novamente"
}

# ============================================================== RESTAURAR
t_restaurar_maquina_nova() {
  # maquina nova: instala tudo e ja deixa os dados do backup no lugar
  new restaurar_maquina_nova; flag admin; has_winget
  mkdir -p "$D/origem/sub"; echo "config-antigo" > "$D/origem/config"; echo x > "$D/origem/sub/a.txt"
  make_zip "$D/origem" "$D/meus backups/backup antigo.zip"
  run "/sim /restaurar \"$(win "$D/meus backups/backup antigo.zip")\""
  expect_rc 3010
  expect_out "[ FALTA ] Dados serao restaurados do backup"
  expect_out "Os dados do backup ja foram restaurados"
  expect_true "dados restaurados" eq "$(cat "$DADOS_DIR/config" 2>/dev/null)" "config-antigo"
  expect_true "subpasta restaurada" is_file "$DADOS_DIR/sub/a.txt"
}

t_restaurar_docker_pronto() {
  new restaurar_docker_pronto; docker_installed; wsl_installed; DOCKER_IN_PATH=1; flag engine_up; val pull_new_id sha256:new
  mkdir -p "$D/origem"; echo "config-antigo" > "$D/origem/config"
  make_zip "$D/origem" "$D/backup.zip"
  run "/restaurar \"$(win "$D/backup.zip")\""
  expect_rc 0
  expect_out "Backup restaurado em"
  expect_seq "docker pull n8nio/n8n" "$(RUN_LINE)"
  expect_true "dados restaurados" eq "$(cat "$DADOS_DIR/config" 2>/dev/null)" "config-antigo"
}

t_restaurar_pasta_ocupada() {
  new restaurar_pasta_ocupada; ready_machine sha256:same; data_files
  mkdir -p "$D/origem"; echo "config-antigo" > "$D/origem/config"
  make_zip "$D/origem" "$D/backup.zip"
  run "/restaurar \"$(win "$D/backup.zip")\""
  expect_rc 1
  expect_out "ja tem conteudo - a restauracao nao sobrescreve dados"
  expect_true "dados atuais intactos" eq "$(cat "$DADOS_DIR/config")" "config-teste"
}

t_restaurar_arquivo_inexistente() {
  new restaurar_arquivo_inexistente; ready_machine sha256:same; rmdir "$DADOS_DIR"
  run "/restaurar \"$(win "$D/nao existe.zip")\""
  expect_rc 1
  expect_out "Arquivo de backup nao encontrado"
}

t_restaurar_zip_invalido() {
  new restaurar_zip_invalido; docker_installed; wsl_installed; DOCKER_IN_PATH=1; flag engine_up
  echo "isto nao e um zip" > "$D/lixo.zip"
  run "/restaurar \"$(win "$D/lixo.zip")\""
  expect_rc 1
  expect_out "Nao foi possivel restaurar o backup"
  expect_no_call "docker pull"
}

t_restaurar_zip_vazio() {
  # .zip valido, mas sem dados: nada e restaurado e o n8n nao comeca do zero
  new restaurar_zip_vazio; docker_installed; wsl_installed; DOCKER_IN_PATH=1; flag engine_up
  mkdir -p "$D/vazia"; make_zip "$D/vazia" "$D/vazio.zip"
  expect_true ".zip vazio criado" zip_ok "$D/vazio.zip"
  run "/restaurar \"$(win "$D/vazio.zip")\""
  expect_rc 1
  expect_out "Nao foi possivel restaurar o backup"
  expect_no_call "docker pull"
}

t_restaurar_pasta_nova() {
  # troca de pasta com /backup e /restaurar: o container existente passa a usar
  # a pasta nova, sem a protecao contra pasta nova vazia atrapalhar
  new restaurar_pasta_nova; ready_machine sha256:same; rmdir "$DADOS_DIR"
  local antiga="$D/antiga"; mkdir -p "$antiga"; echo banco > "$antiga/database.sqlite"
  echo "modelo=2;porta=5678;dados=$(win "$antiga");fuso=America/Fortaleza;rede=SIM" > "$S/containers/n8n_digital/label"
  make_zip "$antiga" "$D/backup.zip"
  run "/restaurar \"$(win "$D/backup.zip")\""
  expect_rc 0
  expect_no_out "PASTA_DADOS mudou"
  expect_out "Backup restaurado em"
  expect_seq "docker stop -t 30 n8n_digital" "$(RUN_LINE)"
  expect_true "dados restaurados na pasta nova" eq "$(cat "$DADOS_DIR/database.sqlite" 2>/dev/null)" banco
}

t_restaurar_elevacao_repassa() {
  new restaurar_elevacao_repassa; has_winget
  mkdir -p "$D/origem"; echo c > "$D/origem/config"
  make_zip "$D/origem" "$D/meus backups/b.zip"
  local z; z="$(win "$D/meus backups/b.zip")"
  run "/sim /restaurar \"$z\""
  expect_rc 0
  expect_call "powershell <elevar> script=[$SCRIPT_W] args=[/sim /elevado /restaurar \"$z\" /usuario:S-1-5-21-MOCK-1001]"
}

# ======================================================== REDE E FIREWALL
t_firewall_criado() {
  new firewall_criado; ready_machine sha256:same; flag sem_regra_firewall; flag admin
  run "/sim"
  expect_rc 0
  expect_out "[ FALTA ] Firewall sem regra para a porta 5678"
  expect_out "- Regra do firewall do Windows liberando a porta 5678"
  expect_call "netsh advfirewall firewall add rule name=n8n - porta 5678 dir=in action=allow protocol=TCP localport=5678 profile=private,domain"
  expect_out "[  OK   ] Acesso pela rede liberado no firewall (porta 5678)"
  expect_out "JA ESTA ATUALIZADO"
}

t_firewall_recusado() {
  new firewall_recusado; ready_machine sha256:same; flag sem_regra_firewall; flag admin
  run "" "N"
  expect_rc 0
  expect_out "ficam para a proxima execucao"
  expect_no_call "netsh advfirewall firewall add rule"
  expect_out "[ AVISO ] A porta 5678 nao foi liberada no firewall"
  expect_out "JA ESTA ATUALIZADO"
}

t_firewall_falha() {
  new firewall_falha; ready_machine sha256:same; flag sem_regra_firewall; flag admin; flag fail_firewall
  run "/sim"
  expect_rc 0
  expect_out "[AVISO] Nao foi possivel criar a regra do firewall"
  expect_out "[ AVISO ] A porta 5678 nao foi liberada no firewall"
}

t_rede_local() {
  # ACESSO_REDE=NAO: porta so em 127.0.0.1, sem cookie inseguro e sem firewall
  new rede_local -e 's|^set "ACESSO_REDE=.*"|set "ACESSO_REDE=NAO"|'
  ready_machine sha256:same
  run ""
  expect_rc 0
  expect_out "[  OK   ] Acesso so por este computador (ACESSO_REDE=NAO)"
  expect_out "A configuracao do script mudou"
  expect_call "$(RUN_LINE 5678 NAO)"
  expect_no_call "netsh"
  expect_no_out "Na rede:"
}

t_rede_publica() {
  # rede marcada como Publica: o Windows bloqueia o acesso mesmo com a regra
  new rede_publica; ready_machine sha256:same; val recursos "16384 100 OK PUBLICA"
  run ""
  expect_rc 0
  expect_out "[ AVISO ] Rede marcada como Publica no Windows"
  expect_out "Na rede: http://192.168.0.10:5678"
  expect_out "marque-a como Privada"
  expect_out "JA ESTA ATUALIZADO"
}

t_rede_publica_acesso_local() {
  # so este computador acessa o n8n: o tipo da rede nao importa
  new rede_publica_acesso_local -e 's|^set "ACESSO_REDE=.*"|set "ACESSO_REDE=NAO"|'
  ready_machine sha256:same; val recursos "16384 100 OK PUBLICA"
  run ""
  expect_rc 0
  expect_no_out "Publica"
}

# ============================================== INICIO COM O WINDOWS
t_autostart_desligado() {
  new autostart_desligado; ready_machine sha256:same; val autostart NAO
  run ""
  expect_rc 0
  expect_out "[ AVISO ] Docker Desktop nao inicia com o Windows"
  expect_call "powershell <autostart-ligado>"
  expect_out "Ligando o inicio automatico do Docker Desktop"
  expect_out "JA ESTA ATUALIZADO"
}

t_autostart_antes_de_abrir() {
  # com o Docker parado, a opcao e ligada antes de abri-lo e ja vale nesta abertura
  new autostart_antes_de_abrir; docker_installed; wsl_installed; DOCKER_IN_PATH=1; data_dir
  val autostart NAO; val engine_up_after 2; val pull_new_id sha256:new
  run ""
  expect_rc 0
  expect_seq "powershell <autostart-ligado>" "explorer" "docker pull n8nio/n8n"
  expect_true "ligado uma vez so" eq "$(grep -c '<autostart-ligado>' "$CALLS")" 1
}

t_autostart_falha() {
  new autostart_falha; ready_machine sha256:same; val autostart NAO; flag fail_autostart
  run ""
  expect_rc 0
  expect_out "[AVISO] Nao foi possivel ligar o inicio automatico do Docker Desktop."
}

t_autostart_sem_arquivo() {
  new autostart_sem_arquivo; ready_machine sha256:same; val autostart SEMARQUIVO
  run ""
  expect_rc 0
  expect_out "[  --   ] Inicio automatico do Docker - ajustado depois da primeira abertura do Docker"
  expect_no_call "powershell <autostart-ligado>"
}

t_autostart_outra_conta() {
  # janela elevada com outra conta: a configuracao e de quem usa o Docker
  new autostart_outra_conta; ready_machine sha256:same; val autostart NAO; flag admin
  run "/elevado /usuario:S-1-5-21-OUTRO-1002"
  expect_rc 0
  expect_no_call "powershell <autostart-ligado>"
}

t_verificar_nao_altera_autostart() {
  new verificar_nao_altera_autostart; ready_machine sha256:same; val autostart NAO
  run "/verificar"
  expect_no_call "powershell <autostart-ligado>"
}

# ======================================================= PASTAS E REGISTRO
t_pasta_em_temp() {
  DADOS_REL="Temp/n8n" new pasta_em_temp; ready_machine sha256:same
  run "/verificar"
  expect_out "[ AVISO ] A pasta de dados fica numa pasta Temp"
}

t_pasta_com_espacos() {
  DADOS_REL="meus dados/n8n" new pasta_com_espacos; ready_machine sha256:old; val pull_new_id sha256:new; data_files
  run ""
  expect_rc 0
  expect_call "$(RUN_LINE)"
  expect_true "backup .zip criado" zip_ok "$BACKUPS_DIR/$BACKUP_NOVO"
  expect_out "ATUALIZACAO CONCLUIDA COM SUCESSO"
}

t_pasta_mudou_vazia() {
  # PASTA_DADOS trocada por uma pasta vazia: o container novo seria um n8n do zero
  new pasta_mudou_vazia; ready_machine sha256:same; rmdir "$DADOS_DIR"
  local antiga="$D/antiga"; mkdir -p "$antiga"; echo banco > "$antiga/database.sqlite"
  echo "modelo=2;porta=5678;dados=$(win "$antiga");fuso=America/Fortaleza;rede=SIM" > "$S/containers/n8n_digital/label"
  run ""
  expect_rc 1
  expect_out "[ ERRO  ] PASTA_DADOS mudou: os dados do n8n estao em $(win "$antiga") e a pasta nova esta vazia"
  expect_out "robocopy \"$(win "$antiga")\" \"$DADOS_W\" /E"
  expect_no_call "docker pull"; expect_no_call "docker stop"
  expect_true "pasta nova nao foi criada" no_dir "$DADOS_DIR"
  expect_true "container atual segue em execucao" eq "$(cstate n8n_digital status)" running
}

t_pasta_mudou_copiada() {
  # dados ja copiados para a pasta nova: o container e recriado com ela
  new pasta_mudou_copiada; ready_machine sha256:same; data_files
  local antiga="$D/antiga"; mkdir -p "$antiga"; echo banco > "$antiga/database.sqlite"
  echo "modelo=2;porta=5678;dados=$(win "$antiga");fuso=America/Fortaleza;rede=SIM" > "$S/containers/n8n_digital/label"
  run ""
  expect_rc 0
  expect_out "A configuracao do script mudou: o container sera recriado."
  expect_call "$(RUN_LINE)"
}

t_pasta_mudou_antiga_vazia() {
  # a pasta antiga tambem esta vazia: nao ha dados a perder
  new pasta_mudou_antiga_vazia; ready_machine sha256:same; rmdir "$DADOS_DIR"
  local antiga="$D/antiga"; mkdir -p "$antiga"
  echo "modelo=2;porta=5678;dados=$(win "$antiga");fuso=America/Fortaleza;rede=SIM" > "$S/containers/n8n_digital/label"
  run ""
  expect_rc 0
  expect_no_out "PASTA_DADOS mudou"
  expect_call "$(RUN_LINE)"
}

t_log_registro() {
  new log_registro; ready_machine sha256:same
  run ""
  local f="$D/logs/atualizar_n8n_2026-11-17.log"
  expect_true "arquivo de registro criado" is_file "$f"
  expect_true "registro tem o inicio" grep -q "===== Inicio" "$f"
  expect_true "registro tem a validacao" grep -qF "[OK] Windows 64 bits compativel" "$f"
  expect_true "registro tem o fim" grep -q "Fim - codigo 0" "$f"
  expect_true "toda linha comeca com data e hora de dois digitos" log_bem_formado "$f"
}

# ------------------------------------------------------------------ execucao
# PART_N/PART_I dividem os cenarios para rodar varias copias em paralelo.
idx=0
for t in $(declare -F | awk '{print $3}' | grep '^t_'); do
  idx=$((idx + 1))
  if [ -n "$ONLY" ] && ! [[ "$t" =~ $ONLY ]]; then continue; fi
  if [ -n "${PART_N-}" ] && [ $(( idx % PART_N )) -ne "${PART_I-0}" ]; then continue; fi
  DADOS_REL=""
  "$t"
done

echo
echo "=========================================="
echo "verificacoes: $((pass + fail)) | ok: $pass | falhas: $fail"
[ "$fail" -gt 0 ] && echo "cenarios com falha:$(echo "$failed" | tr ' ' '\n' | sort -u | tr '\n' ' ')"
exit $((fail > 0))
