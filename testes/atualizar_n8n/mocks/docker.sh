#!/usr/bin/bash
# docker falso, guiado por arquivos em $S (o estado do cenario).
. "${MOCK_DIR//\\//}/lib.sh"
log "docker $*"
C="$S/containers"

up() { [ -f "$S/engine_up" ]; }
need_engine() { up || { echo "error during connect: mock: motor parado" >&2; exit 1; }; }
getf() { REPLY=""; [ -f "$C/$1/$2" ] && REPLY="$(<"$C/$1/$2")"; return 0; }
val() { REPLY="$2"; [ -f "$S/$1" ] && REPLY="$(<"$S/$1")"; return 0; }
last_arg() { REPLY="${!#}"; }

cmd="${1-}"
[ $# -gt 0 ] && shift
case "$cmd" in
  --version)
    echo "Docker version 99.1.2, build mock"; exit 0 ;;

  info)
    # Docker Desktop parado numa tela de erro: cada chamada demora N segundos.
    [ -f "$S/info_slow" ] && sleep "$(<"$S/info_slow")"
    # O motor sobe depois de N consultas, uma vez que o Docker Desktop foi aberto.
    if ! up && [ -f "$S/desktop_started" ] && [ -f "$S/engine_up_after" ]; then
      val engine_polls 0; n=$((REPLY + 1)); echo "$n" > "$S/engine_polls"
      [ "$n" -ge "$(<"$S/engine_up_after")" ] && : > "$S/engine_up"
    fi
    if [ "${1-}" = "--format" ]; then
      # Como o docker real: com --format o codigo e 0 mesmo com o motor parado.
      if up; then val ostype linux; echo "$REPLY"
      else echo ""; echo "error during connect: mock: motor parado" >&2; fi
      exit 0
    fi
    up && { echo "Server: mock"; exit 0; }
    echo "ERROR: error during connect: mock: motor parado" >&2; exit 1 ;;

  ps)
    need_engine
    for d in "$C"/*/; do
      [ -d "$d" ] || continue
      n="${d%/}"; n="${n##*/}"
      getf "$n" status
      if [ "$REPLY" = "running" ]; then getf "$n" ports; echo "$n $REPLY"; fi
    done
    exit 0 ;;

  container)   # container inspect NOME [--format F]
    need_engine
    # Falha passageira, uma vez, na consulta de existencia (sem --format) de um
    # nome especifico: a que decide, na fase 3, se ha container a substituir.
    if [ -f "$S/fail_inspect_once" ] && [ "$(<"$S/fail_inspect_once")" = "${2-}" ] && [ "${3-}" != "--format" ]; then
      rm -f "$S/fail_inspect_once"; echo "mock: falha transitoria no inspect" >&2; exit 1
    fi
    name="${2-}"; fmt=""
    [ "${3-}" = "--format" ] && fmt="${4-}"
    if [ ! -d "$C/$name" ]; then
      [ -n "$fmt" ] && echo ""
      echo "Error response from daemon: No such container: $name" >&2; exit 1
    fi
    case "$fmt" in
      "") echo "[{\"Name\":\"/$name\"}]" ;;
      "{{.Image}}") getf "$name" image; echo "$REPLY" ;;
      "{{.State.Status}}") getf "$name" status; echo "$REPLY" ;;
      "{{.State.Status}} {{.RestartCount}}")
        getf "$name" status; st="$REPLY"; getf "$name" restarts; echo "$st $REPLY" ;;
      "{{.Config.Labels.atualizar_n8n_config}}")
        # Como nos templates do Go: chave ausente imprime "<no value>".
        [ -f "$S/label_read_fails" ] && { echo "mock: falha ao ler a etiqueta" >&2; exit 1; }
        if [ -f "$C/$name/label" ]; then echo "$(<"$C/$name/label")"; else echo "<no value>"; fi ;;
      *) echo "mock docker: formato nao suportado: $fmt" >&2; exit 64 ;;
    esac
    exit 0 ;;

  image)       # image inspect IMG --format {{.Id}}  |  image rm ID
    need_engine
    if [ "${1-}" = "rm" ]; then
      [ -f "$S/fail_image_rm" ] && { echo "Error response from daemon: conflict: image is being used by a container" >&2; exit 1; }
      echo "Deleted: ${2-}"; exit 0
    fi
    if [ ! -f "$S/image_id" ]; then
      echo ""; echo "Error response from daemon: No such image: ${2-}" >&2; exit 1
    fi
    echo "$(<"$S/image_id")"; exit 0 ;;

  pull)
    need_engine
    [ -f "$S/fail_pull" ] && { echo "Error response from daemon: mock: falha no pull" >&2; exit 1; }
    [ -f "$S/pull_new_id" ] && cp "$S/pull_new_id" "$S/image_id"
    # Uma copia que aparece depois da validacao, para testar a protecao extra.
    if [ -f "$S/backup_appears_on_pull" ]; then
      b="$C/n8n_digital_anterior"; mkdir -p "$b"
      echo sha256:older > "$b/image"; echo exited > "$b/status"; echo 0 > "$b/restarts"; : > "$b/ports"
    fi
    echo "Status: Image is up to date for ${1-} (mock)"; exit 0 ;;

  stop)
    need_engine; last_arg "$@"; name="$REPLY"
    [ -f "$S/fail_stop" ] && { echo "mock: falha no stop" >&2; exit 1; }
    [ -d "$C/$name" ] || { echo "Error response from daemon: No such container: $name" >&2; exit 1; }
    echo exited > "$C/$name/status"; echo "$name"; exit 0 ;;

  start)
    need_engine; last_arg "$@"; name="$REPLY"
    [ -f "$S/fail_start" ] && { echo "mock: falha no start" >&2; exit 1; }
    [ -d "$C/$name" ] || { echo "Error response from daemon: No such container: $name" >&2; exit 1; }
    echo running > "$C/$name/status"; echo "$name"; exit 0 ;;

  rename)
    need_engine
    [ -f "$S/fail_rename" ] && { echo "mock: falha no rename" >&2; exit 1; }
    [ -d "$C/${1-}" ] || { echo "Error response from daemon: No such container: ${1-}" >&2; exit 1; }
    [ -d "$C/${2-}" ] && { echo "Error response from daemon: Conflict: name ${2-} in use" >&2; exit 1; }
    mv "$C/$1" "$C/$2"; exit 0 ;;

  rm)
    need_engine; last_arg "$@"; name="$REPLY"
    [ -d "$C/$name" ] || { echo "Error response from daemon: No such container: $name" >&2; exit 1; }
    if [ -f "$S/fail_rm_name" ] && [ "$(<"$S/fail_rm_name")" = "$name" ]; then
      echo "Error response from daemon: mock: falha ao remover $name" >&2; exit 1
    fi
    rm -rf "$C/$name"; echo "$name"; exit 0 ;;

  run)
    need_engine
    name=""; port=""; label=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --name) name="${2-}"; shift ;;
        -p) port="${2-}"; shift ;;
        --label) label="${2-}"; shift ;;
      esac
      shift
    done
    [ -d "$C/$name" ] && { echo "docker: Error response from daemon: Conflict. The container name \"/$name\" is already in use" >&2; exit 125; }
    mkdir -p "$C/$name"
    echo "$(<"$S/image_id")" > "$C/$name/image"
    case "$label" in atualizar_n8n_config=*) echo "${label#atualizar_n8n_config=}" > "$C/$name/label" ;; esac
    if [ -f "$S/fail_run" ]; then
      # Como uma falha de porta: o container fica no estado "created".
      echo created > "$C/$name/status"; echo 0 > "$C/$name/restarts"; : > "$C/$name/ports"
      echo "docker: Error response from daemon: mock: port is already allocated." >&2; exit 125
    fi
    val run_status running; echo "$REPLY" > "$C/$name/status"
    val run_restarts 0; echo "$REPLY" > "$C/$name/restarts"
    # -p PORTA:5678 ou -p 127.0.0.1:PORTA:5678
    hp="${port%:*}"; hp="${hp##*:}"
    echo "0.0.0.0:$hp->5678/tcp, [::]:$hp->5678/tcp" > "$C/$name/ports"
    echo "f00dfeedf00dfeedf00dfeedf00dfeed"; exit 0 ;;

  exec)        # exec NOME n8n --version
    need_engine; name="${1-}"
    getf "$name" status
    [ "$REPLY" = "running" ] || { echo "Error response from daemon: container is not running" >&2; exit 1; }
    getf "$name" image
    case "$REPLY" in sha256:old*) echo "1.100.0" ;; *) echo "1.200.0" ;; esac
    exit 0 ;;

  logs)
    need_engine
    echo "mock log: n8n falhou ao iniciar (simulado)"; exit 0 ;;
esac
echo "mock docker: comando nao suportado: $cmd $*" >&2
exit 64
