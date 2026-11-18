#!/usr/bin/bash
. "${MOCK_DIR//\//}/lib.sh"
log "explorer $*"
: > "$S/desktop_started"
exit 1
