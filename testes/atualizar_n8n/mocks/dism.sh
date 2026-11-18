#!/usr/bin/bash
# Alternativa do DISM para o recurso do Windows. Codigo de saida pelo
# exit_override (o bash nao devolve 3010).
. "${MOCK_DIR//\//}/lib.sh"
log "dism $*"
if [ -f "$S/fail_dism" ]; then rc=1; else
  [ -f "$S/vmp_stays_pending" ] || echo 1 > "$S/vmp"
  rc=0
fi
[ -f "$S/dism_rc" ] && rc="$(<"$S/dism_rc")"
echo "$rc" > "$S/exit_override"
exit 0
