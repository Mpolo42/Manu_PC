#!/usr/bin/bash
. "${MOCK_DIR//\//}/lib.sh"
log "netsh $*"
case "$*" in
  *"show rule"*)
    if [ -f "$S/sem_regra_firewall" ] && [ ! -f "$S/regra_criada" ]; then
      echo "Nenhuma regra corresponde aos criterios especificados."; exit 1
    fi
    exit 0 ;;
  *"add rule"*)
    [ -f "$S/fail_firewall" ] && exit 1
    : > "$S/regra_criada"; echo "Ok."; exit 0 ;;
esac
echo "mock netsh: chamada inesperada: $*" >&2
exit 66
