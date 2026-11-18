#!/usr/bin/bash
. "${MOCK_DIR//\//}/lib.sh"
case "$*" in
  *vmcompute*) [ -f "$S/vmcompute" ] && exit 0; exit 1 ;;
esac
exit 1
