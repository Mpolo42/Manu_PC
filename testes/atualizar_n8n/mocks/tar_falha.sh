#!/usr/bin/bash
# tar que sempre falha, para testar a falha do backup
. "${MOCK_DIR//\//}/lib.sh"
log "tar $*"
exit 1
