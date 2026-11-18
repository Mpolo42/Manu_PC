#!/usr/bin/bash
# powershell falso: reconhece cada comando do script por um trecho unico.
# A ordem importa quando um comando contem o trecho de outro.
. "${MOCK_DIR//\\//}/lib.sh"
case "$*" in
  *Enable-WindowsOptionalFeature*)
    log "powershell <habilitar-vmp>"
    [ -f "$S/fail_enable_ps" ] && { echo "  mock: falha no Enable-WindowsOptionalFeature"; exit 1; }
    [ -f "$S/vmp_stays_pending" ] || echo 1 > "$S/vmp"
    exit 0 ;;
  *WriteAllText*)
    log "powershell <autostart-ligado>"
    [ -f "$S/fail_autostart" ] && exit 1
    echo SIM > "$S/autostart"; exit 0 ;;
  *settings-store.json*)
    log "powershell <autostart>"
    REPLY=SIM; [ -f "$S/autostart" ] && REPLY="$(<"$S/autostart")"
    echo "$REPLY"; exit 0 ;;
  *api.github.com*)
    log "powershell <versao-wsl>"
    if [ -f "$S/wsl_atualizada" ]; then echo "ATUAL 3.0.5 3.0.5"; exit 0; fi
    REPLY="ATUAL 3.0.5 3.0.5"; [ -f "$S/wsl_versao" ] && REPLY="$(<"$S/wsl_versao")"
    echo "$REPLY"; exit 0 ;;
  *TotalPhysicalMemory*)
    log "powershell <recursos>"
    # memoria em MB, disco livre em GB, servico Servidor, tipo da rede
    REPLY="16384 100 OK OK"; [ -f "$S/recursos" ] && REPLY="$(<"$S/recursos")"
    echo "$REPLY"; exit 0 ;;
  *AvailableFreeSpace*)
    log "powershell <espaco-backup>"
    [ -f "$S/sem_espaco_backup" ] && { echo "FALTA 500 100"; exit 0; }
    echo "OK 0 0"; exit 0 ;;
  *Microsoft.WindowsStore*)
    log "powershell <store>"
    if [ -f "$S/sem_store" ] && [ ! -f "$S/store_instalada" ]; then exit 1; fi
    exit 0 ;;
  *Get-NetIPAddress*)
    log "powershell <ips>"
    echo "192.168.0.10"; exit 0 ;;
  *Get-Date*)
    REPLY="2026-11-17 134501"; [ -f "$S/agora" ] && REPLY="$(<"$S/agora")"
    echo "$REPLY"; exit 0 ;;
  *HypervisorPresent*)
    log "powershell <virtualizacao>"
    REPLY=1; [ -f "$S/virt" ] && REPLY="$(<"$S/virt")"
    echo "$REPLY"; exit 0 ;;
  *VirtualMachinePlatform*)
    log "powershell <vmp>"
    REPLY=2; [ -f "$S/vmp" ] && REPLY="$(<"$S/vmp")"
    echo "$REPLY"; exit 0 ;;
  *Start-Process*)
    log "powershell <elevar> script=[${ESTE_SCRIPT-}] args=[${ELEV_ARGS-}]"
    [ -f "$S/uac_cancel" ] && exit 1
    exit 0 ;;
  *Get-AuthenticodeSignature*)
    log "powershell <assinatura> arquivo=[${DD_SETUP-}]"
    [ -f "$S/bad_signature" ] && exit 1
    # Aplica o padrao -like do proprio script ao certificado configurado
    # (padrao: o certificado real do Docker Desktop).
    subj="CN=Docker Inc, O=Docker Inc, L=Palo Alto, S=California, C=US"
    [ -f "$S/signer_subject" ] && subj="$(<"$S/signer_subject")"
    pat="$*"; pat="${pat#*-like \'}"; pat="${pat%%\'*}"
    [[ "$subj" == $pat ]] && exit 0
    exit 1 ;;
  *docker-users*)
    log "powershell <docker-users> sid=[${USUARIO_SID-}]"
    [ -f "$S/fail_grant" ] && exit 1
    exit 0 ;;
esac
echo "mock powershell: chamada inesperada: $*" >&2
exit 66
