#!/usr/bin/bash
. "${MOCK_DIR//\\//}/lib.sh"
log "curl $*"
case "$*" in
  *registry-1.docker.io*)
    [ -f "$S/no_internet" ] && exit 6
    exit 0 ;;
  *healthz*)
    [ -f "$S/health_never" ] && exit 7
    n=0; [ -f "$S/health_polls" ] && n="$(<"$S/health_polls")"
    n=$((n + 1)); echo "$n" > "$S/health_polls"
    need=1; [ -f "$S/health_ok_after" ] && need="$(<"$S/health_ok_after")"
    [ "$n" -ge "$need" ] && exit 0
    exit 7 ;;
  *--retry*desktop.docker.com*)
    # download do instalador do Docker
    [ -f "$S/fail_download" ] && exit 22
    out=""
    while [ $# -gt 0 ]; do [ "$1" = "-o" ] && out="${2-}"; shift; done
    cp "$SHIM" "${out//\\//}"
    exit 0 ;;
  *storeedgefd*)
    [ -f "$S/sem_store_rede" ] && exit 6
    exit 0 ;;
  *github.com*)
    [ -f "$S/sem_github" ] && exit 6
    exit 0 ;;
  *desktop.docker.com*)
    [ -f "$S/sem_docker_site" ] && exit 6
    exit 0 ;;
esac
echo "mock curl: chamada inesperada: $*" >&2
exit 66
