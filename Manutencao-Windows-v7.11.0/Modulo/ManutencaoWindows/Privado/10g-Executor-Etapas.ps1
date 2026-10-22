# Manutenção Windows Unificada — módulo ManutencaoWindows
# 10g-Executor-Etapas
# 7.10.0 — etapas COM EFEITO do executor da exclusão, extraídas de Remove-UserProfileControlled (comportamento da 7.9.0); carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos
# testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 10g — EXECUTOR: ETAPAS COM EFEITO (processos, conta local, remoção do perfil, verificação final)
# =============================================================================

function Resolve-ProcessosAlvoExclusao {
    <#
      EFEITO (processos; 7.10 — extraído do executor, comportamento da 7.5): o
      que fazer com processos VIVOS do SID depois da revalidação. As regras SEM
      backup (AD >9 meses, Local >365 dias, seleção sem backup) NUNCA encerram
      processos; só a Local >180 dias (com backup) admite o encerramento forçado,
      com ForcarEncerramentoProcessos=true, operador presente e "ENCERRAR", e
      depois uma revalidação COMPLETA. Devolve {Liberado, Rev, Motivo}.
    #>
    param($Rev, [string]$Regra, $Usuario, [hashtable]$ArgsRev)
    $nao = { param([string]$M, $R = $Rev) [pscustomobject]@{ Liberado = $false; Rev = $R; Motivo = $M } }
    if (@($Rev.Processos).Count -eq 0) { return [pscustomobject]@{ Liberado = $true; Rev = $Rev; Motivo = '' } }
    $amostra = ($Rev.Processos | Select-Object -First 8 | ForEach-Object { "$($_.Nome)($($_.ProcessId))" }) -join ', '
    Write-Log ("EXCLUSÃO BLOQUEADA: {0} processo(s) do SID {1}: {2}" -f $Rev.Processos.Count, $Usuario.SID, $amostra) 'AVISO'
    $txt = '[PROCESSO] {0} processo(s) do usuário em execução ({1})' -f $Rev.Processos.Count, $amostra
    # 7.5 — só a Local >180 dias (antiga exclusão assistida, com backup) admite o
    # encerramento forçado, e apenas com operador; as regras SEM backup nunca.
    if ($Regra -ne 'Local180') { Write-Log 'As regras sem backup (AD >9 meses, Local >365 dias, seleção sem backup) NUNCA encerram processos. Perfil preservado.' 'SKIP'; return (& $nao ($txt + ' — regra sem backup nunca encerra processos')) }
    if (-not $Script:Config.ForcarEncerramentoProcessos) { Write-Log 'ForcarEncerramentoProcessos=false — perfil preservado.' 'SKIP'; return (& $nao ($txt + ' — ForcarEncerramentoProcessos=false')) }
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo' -or $Silencioso -or $NaoPausar) {
        Write-Log 'Sem operador presente — encerramento forçado proibido. Perfil preservado.' 'SKIP'; return (& $nao ($txt + ' — sem operador para encerrar'))
    }
    Write-Host ''
    Write-Host '  Opção avançada: encerrar à força os processos deste usuário?' -ForegroundColor Red
    if ((Read-Host '  Digite ENCERRAR para confirmar') -cne 'ENCERRAR') {
        Write-Log 'Operador optou por não encerrar processos. Perfil preservado.' 'SKIP'; return (& $nao ($txt + ' — operador não confirmou o encerramento'))
    }
    foreach ($pr in $Rev.Processos) {
        if ($Script:Estado.Simulacao) { Write-Log ("[SIMULAÇÃO] Encerraria {0} (PID {1})" -f $pr.Nome, $pr.ProcessId) 'SIM'; continue }
        try { Stop-Process -Id $pr.ProcessId -Force -ErrorAction Stop; Write-Log ("Processo encerrado: {0} (PID {1})" -f $pr.Nome, $pr.ProcessId) 'INFO' }
        catch { Write-Log ("Processo não encerrado: {0} (PID {1}) — {2}" -f $pr.Nome, $pr.ProcessId, (Get-ErroDescricao $_)) 'AVISO' }
    }
    Start-Sleep -Seconds 3
    # Revalidação COMPLETA pós-encerramento: sessões, Loaded, processos por
    # SID, associação administrativa (inclusive aninhada), perfil e caminho.
    Write-Log 'Revalidando integralmente após o encerramento de processos (sessões, Loaded, processos por SID, administradores, perfil)...' 'INFO'
    $rev2 = Invoke-RevalidacaoImediata @ArgsRev
    if (-not $rev2) { return (& $nao '[REVALIDACAO] reprovada depois do encerramento de processos' $null) }
    if ($rev2.Processos.Count -gt 0) { Write-Log 'ABORTADO: ainda há processos do usuário após o encerramento.' 'AVISO'; return (& $nao '[PROCESSO] ainda há processos do usuário após o encerramento' $rev2) }
    return [pscustomobject]@{ Liberado = $true; Rev = $rev2; Motivo = '' }
}

function Remove-ContaLocalDoAlvo {
    <#
      EFEITO (conta; 7.10 — extraído do executor, fluxo obrigatório da 7.1.1):
      identidade LOCAL numa regra que remove a conta — remove a conta
      (Remove-LocalUser, ou net user se o cmdlet não existir) e CONFIRMA a
      ausência por SID ANTES de qualquer remoção do perfil (se a conta ficar, o
      perfil fica). Simulação: só registra. Devolve {Removida, Motivo}.
    #>
    param($Usuario, $Rev)
    if ($Script:Estado.Simulacao) {
        Write-Log "[SIMULAÇÃO] Conta local seria removida: $($Usuario.Nome)" 'SIM'
        Write-Log '[SIMULAÇÃO] A confirmação de remoção da conta seria exigida antes de tocar no perfil.' 'SIM'
        return [pscustomobject]@{ Removida = $true; Motivo = '' }
    }
    $metodo = 'Remove-LocalUser'
    try {
        if (Test-ComandoDisponivel -Nome 'Remove-LocalUser') {
            Remove-LocalUser -SID $Usuario.SID -ErrorAction Stop
        } else {
            $metodo = 'net user /delete'
            $nomeConta = if ($Rev.ContasLocais.Contains($Usuario.SID)) { $Rev.ContasLocais[$Usuario.SID].Nome } else { $Usuario.Nome }
            $r = Invoke-NativeCommand -Arquivo 'net.exe' -Argumentos @('user', $nomeConta, '/delete')
            if (-not $r.Sucesso) { throw "net user retornou $($r.Codigo): $($r.Saida)" }
        }
        Write-Log ("Comando de remoção da conta executado ({0})." -f $metodo) 'INFO'
    } catch {
        Write-Log ('Falha ao remover a conta local ({0}): {1}' -f $metodo, (Get-ErroDescricao $_)) 'ERRO'
    }
    # CONFIRMAÇÃO INDEPENDENTE: não basta o comando não ter lançado erro.
    $contaRemovida = $false
    try {
        $aindaExiste = Get-CimInstance -ClassName Win32_UserAccount -Filter "LocalAccount=True AND SID='$($Usuario.SID)'" -ErrorAction Stop
        $contaRemovida = ($null -eq $aindaExiste)
    } catch {
        Write-Log ('Não foi possível confirmar a remoção da conta ({0}).' -f (Get-ErroDescricao $_)) 'ERRO'
        $contaRemovida = $false
    }
    if (-not $contaRemovida) {
        Write-Log 'ABORTADO: conta local não foi removida. Perfil preservado para impedir perda de dados.' 'ERRO'
        Write-Log ("Nada foi alterado no perfil {0}: pasta, ProfileList e arquivos permanecem intactos." -f $Usuario.Perfil) 'AVISO'
        return [pscustomobject]@{ Removida = $false; Motivo = ('[CONTA] a conta local não foi removida (ausência não confirmada por SID, {0}): perfil preservado' -f $metodo) }
    }
    Write-Log "Conta local removida e confirmada ausente: $($Usuario.Nome)" 'OK'
    return [pscustomobject]@{ Removida = $true; Motivo = '' }
}

function Invoke-RemocaoPerfilMecanismo {
    <#
      EFEITO (perfil; 7.10 — extraído do executor): remove o PERFIL pelo
      mecanismo suportado (Win32_UserProfile); se ele falhar e a pasta continuar,
      o fallback controlado (o vínculo SID->caminho foi validado na revalidação);
      depois, a associação ProfileList residual. Simulação: só registra.
      Devolve {PerfilRemovido}.
    #>
    param($Usuario, $Rev)
    $perfilRemovido = $false
    if ($Script:Estado.Simulacao) {
        Write-Log "[SIMULAÇÃO] Perfil seria removido via Win32_UserProfile: $($Usuario.Perfil)" 'SIM'
        $perfilRemovido = $true
    } else {
        try {
            Remove-CimInstance -InputObject $Rev.Perfil -ErrorAction Stop
            $perfilRemovido = $true
            Write-Log 'Perfil removido via Win32_UserProfile (mecanismo oficial).' 'OK'
        } catch { Write-Log ('Mecanismo oficial falhou: {0}' -f (Get-ErroDescricao $_)) 'AVISO' }

        if (-not $perfilRemovido -and (Test-Path -LiteralPath $Usuario.Perfil)) {
            Write-Log 'Acionando fallback controlado de remoção de perfil...' 'AVISO'
            # O vínculo SID->caminho foi validado na revalidação que antecedeu a
            # remoção oficial; se esta apagou só a chave, o resto é resíduo.
            $fb = Remove-UserProfileFallbackSafely -CaminhoPerfil $Usuario.Perfil -SidEsperado $Usuario.SID -VinculoPreValidado -Tipo $Rev.Tipo
            $Script:Stats.ArquivosRemovidos += $fb.Removidos
            $Script:Stats.ArquivosIgnorados += $fb.Ignorados
            $Script:Stats.EspacoLiberado    += $fb.Bytes
            $perfilRemovido = $fb.Completo
            if (-not $perfilRemovido) { Write-Log 'Fallback não conseguiu remover toda a árvore do perfil.' 'AVISO' }
        }
    }
    # ---------- registro ----------
    Remove-OrphanProfileRegistry -Usuario $Usuario | Out-Null
    return [pscustomobject]@{ PerfilRemovido = [bool]$perfilRemovido }
}

function Test-PosCondicaoExclusaoPerfil {
    <#
      EFEITO (leitura; 7.10 — extraído do executor): verificação FINAL e
      independente depois da remoção — perfil no provedor, pasta e ProfileList
      ausentes; conta local AUSENTE nas regras que a removem, ou PRESERVADA na
      seleção sem backup; identidade corporativa preservada. Devolve {Ok}.
    #>
    param($Usuario, $Rev, [string]$Regra, [bool]$IdentidadeCorporativaPreservada = $true)
    $vPastaAusente  = -not (Test-Path -LiteralPath $Usuario.Perfil)
    $vChaveAusente  = -not (Test-Path -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$($Usuario.SID)")
    $vPerfilAusente = $true
    try { $vPerfilAusente = -not (Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$($Usuario.SID)'" -ErrorAction Stop) } catch { $vPerfilAusente = $false }

    if ($Rev.Tipo -eq 'Local' -and $Regra -eq 'SemBackupSelecao') {
        $vContaPreservada = $null
        try { $vContaPreservada = [bool](Get-CimInstance -ClassName Win32_UserAccount -Filter "LocalAccount=True AND SID='$($Usuario.SID)'" -ErrorAction Stop) } catch { }
        $ok = $vPerfilAusente -and $vPastaAusente -and $vChaveAusente
        Write-Log ('Verificação final (seleção sem backup, conta local) — perfil ausente: {0} | pasta ausente: {1} | ProfileList ausente: {2} | conta local preservada: {3}' -f `
            $vPerfilAusente, $vPastaAusente, $vChaveAusente, $(if ($null -eq $vContaPreservada) { 'não verificável' } else { $vContaPreservada })) $(if ($ok) { 'OK' } else { 'AVISO' })
    } elseif ($Rev.Tipo -eq 'Local') {
        $vConta = $true
        try { $vConta = -not (Get-CimInstance -ClassName Win32_UserAccount -Filter "LocalAccount=True AND SID='$($Usuario.SID)'" -ErrorAction Stop) } catch { $vConta = $false }
        $ok = $vConta -and $vPerfilAusente -and $vPastaAusente -and $vChaveAusente
        Write-Log ('Verificação final (conta local) — conta ausente: {0} | perfil ausente: {1} | pasta ausente: {2} | ProfileList ausente: {3}' -f `
            $vConta, $vPerfilAusente, $vPastaAusente, $vChaveAusente) $(if ($ok) { 'OK' } else { 'AVISO' })
    } else {
        $ok = $IdentidadeCorporativaPreservada -and $vPerfilAusente -and $vPastaAusente -and $vChaveAusente
        Write-Log ('Verificação final ({0}) — identidade corporativa preservada: {1} | perfil local ausente: {2} | pasta ausente: {3} | ProfileList local ausente: {4}' -f `
            $Rev.Tipo, $IdentidadeCorporativaPreservada, $vPerfilAusente, $vPastaAusente, $vChaveAusente) $(if ($ok) { 'OK' } else { 'AVISO' })
    }
    return [pscustomobject]@{ Ok = [bool]$ok }
}
