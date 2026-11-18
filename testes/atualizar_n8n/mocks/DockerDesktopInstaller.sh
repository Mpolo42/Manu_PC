#!/usr/bin/bash
. "${MOCK_DIR//\//}/lib.sh"
log "DockerDesktopInstaller $*"
[ -f "$S/fail_installer" ] || install_fake_docker
exit 0
