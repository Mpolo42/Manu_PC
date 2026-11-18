#!/usr/bin/bash
. "${MOCK_DIR//\//}/lib.sh"
log "fltmc"
[ -f "$S/admin" ] && exit 0
exit 1
