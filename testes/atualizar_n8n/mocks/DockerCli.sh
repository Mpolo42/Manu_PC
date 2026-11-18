#!/usr/bin/bash
. "${MOCK_DIR//\//}/lib.sh"
log "DockerCli $*"
[ -f "$S/fail_switch" ] || echo linux > "$S/ostype"
exit 0
