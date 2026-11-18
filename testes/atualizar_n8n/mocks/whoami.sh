#!/usr/bin/bash
. "${MOCK_DIR//\//}/lib.sh"
log "whoami $*"
case "$*" in
  "/user /fo csv /nh")
    REPLY=S-1-5-21-MOCK-1001; [ -f "$S/sid" ] && REPLY="$(<"$S/sid")"
    echo "\"pc\usuario teste\",\"$REPLY\""; exit 0 ;;
  "/groups /fo csv /nh")
    echo '"Todos","Grupo bem conhecido","S-1-1-0","Grupo obrigatorio"'
    [ -f "$S/no_docker_users" ] || echo '"PC\docker-users","Alias","S-1-5-21-MOCK-1003","Grupo obrigatorio"'
    exit 0 ;;
esac
echo "mock whoami: chamada inesperada: $*" >&2
exit 66
