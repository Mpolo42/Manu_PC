#!/usr/bin/bash
# "wsreset -i" reinstala a Microsoft Store
. "${MOCK_DIR//\//}/lib.sh"
log "wsreset $*"
[ -f "$S/fail_wsreset" ] || : > "$S/store_instalada"
exit 0
