#!/usr/bin/bash
. "${MOCK_DIR//\//}/lib.sh"
[ -f "$S/netstat_out" ] && echo "$(<"$S/netstat_out")"
exit 0
