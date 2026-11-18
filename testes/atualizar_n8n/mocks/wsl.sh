#!/usr/bin/bash
# Como o wsl.exe real: sem o pacote do WSL (arquivo marcador $PF/WSL/wsl.exe),
# qualquer comando, inclusive "--install --no-distribution", so responde que o
# WSL nao esta instalado.
. "${MOCK_DIR//\\//}/lib.sh"
log "wsl $*"
pkg() { [ -e "$PF/WSL/wsl.exe" ]; }
notinst() { echo "mock: O Subsistema do Windows para Linux nao esta instalado."; exit 1; }
case "$*" in
  "--version")
    pkg || notinst
    echo "Versao do WSL: 3.0.5.0 (mock)"; exit 0 ;;
  "--update")
    [ -f "$S/fail_wsl_update" ] && { echo "mock: falha ao atualizar o WSL"; exit 1; }
    if pkg; then : > "$S/wsl_atualizada"; echo "mock: WSL atualizado"; exit 0; fi
    mkdir -p "$PF/WSL"; : > "$PF/WSL/wsl.exe"
    echo "mock: pacote do WSL instalado pelo wsl --update"; exit 0 ;;
  "--install --no-distribution")
    pkg || notinst
    echo 1 > "$S/vmp"
    echo "mock: Plataforma de Maquina Virtual habilitada"; exit 0 ;;
esac
echo "mock wsl: chamada inesperada: $*" >&2
exit 66
