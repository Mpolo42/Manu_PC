#!/usr/bin/bash
. "${MOCK_DIR//\\//}/lib.sh"
log "winget $*"
case "$*" in
  *Microsoft.WSL*)
    [ -f "$S/fail_winget_wsl" ] && { echo "mock: winget falhou (WSL)" >&2; exit 1; }
    mkdir -p "$PF/WSL"; : > "$PF/WSL/wsl.exe"
    echo "mock: pacote do WSL instalado pelo winget"; exit 0 ;;
  *XP8CBJ40XLBWKX*)
    # Docker Desktop pela Microsoft Store (falha = termos recusados ou Store fora do ar)
    [ -f "$S/fail_winget_store" ] && { echo "mock: instalacao pela Store nao concluida" >&2; exit 1; }
    install_fake_docker
    echo "mock: Docker Desktop instalado pela Microsoft Store"; exit 0 ;;
  *Docker.DockerDesktop*)
    [ -f "$S/fail_winget" ] && { echo "mock: winget falhou (Docker)" >&2; exit 1; }
    install_fake_docker
    echo "mock: Docker Desktop instalado pelo winget"; exit 0 ;;
esac
echo "mock winget: chamada inesperada: $*" >&2
exit 66
