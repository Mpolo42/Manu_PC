#!/usr/bin/bash
. "${MOCK_DIR//\//}/lib.sh"
case "$*" in
  *RebootPending*)
    [ -f "$S/reboot_pending" ] && { echo "HKEY_LOCAL_MACHINE\...\RebootPending"; exit 0; }
    echo "ERRO: O sistema nao conseguiu localizar a chave ou o valor especificado." >&2; exit 1 ;;
  *InstallationType*)
    REPLY=Client; [ -f "$S/insttype" ] && REPLY="$(<"$S/insttype")"
    printf '\r\nHKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\r\n    InstallationType    REG_SZ    %s\r\n\r\n' "$REPLY" ;;
  *)
    REPLY=26300; [ -f "$S/build" ] && REPLY="$(<"$S/build")"
    printf '\r\nHKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\r\n    CurrentBuildNumber    REG_SZ    %s\r\n\r\n' "$REPLY" ;;
esac
exit 0
