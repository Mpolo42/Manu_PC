# Manutenção Windows Unificada — módulo ManutencaoWindows
# 11b-Diagnostico-UEFI
# 8.0.0 — parte nova da DIVISÃO de 11-Diagnostico.ps1 (as partes do módulo ficam com até 600 linhas): BitLocker, pré-condições, decisão e execução da atualização dos certificados UEFI.
# As funções vieram sem mudança no texto (declaradas em Tests\Alteracoes-Declaradas.ps1, EstruturaPorVersao.Movidas).
# Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

function Get-ResultadoBitLocker {
    <#
      Função PURA (7.4.0) — interpreta o estado do BitLocker do volume do
      Windows segundo Win32_EncryptableVolume (Microsoft Learn):
        GetProtectionStatus: ReturnValue 0 = S_OK; ProtectionStatus 0 = OFF,
        1 = ON, 2 = UNKNOWN (ex.: volume bloqueado).
      Regras fail-closed (a 7.3.0 ignorava ReturnValue e tratava qualquer
      status diferente de 1 como "desligado"):
        - consulta/namespace/volume indisponível          => NÃO verificado;
        - ReturnValue ausente ou ≠ 0 em qualquer método    => NÃO verificado;
        - ProtectionStatus 2, ausente ou inesperado        => NÃO verificado;
        - ProtectionStatus 0                               => verificado, desligado;
        - ProtectionStatus 1 + IDs de protetor numérico válidos ({GUID})
                                                            => verificado, protegido,
                                                               com protetor de recuperação;
        - ID de protetor malformado                        => NÃO verificado.
      "Tem protetor" NÃO significa que a recuperação esteja disponível fora da
      máquina: isso só é afirmado por atestação (RecuperacaoExternaConfirmada).
      Nenhum segredo é lido: só o prefixo de 8 dígitos do ID (o mesmo exibido
      na tela de recuperação) é devolvido para conferência.
    #>
    param(
        [string]$ErroConsulta,
        [bool]$VolumeEncontrado = $true,
        [object]$RetornoStatus,
        [object]$ProtectionStatus,
        [object]$RetornoProtetores,
        [object[]]$IdsProtetores = @()
    )
    $r = [ordered]@{ Verificado = $false; Protegido = $null; TemRecuperacao = $null; IdsRecuperacao = @()
                     RecuperacaoExternaConfirmada = $null; Codigo = ''; Motivo = '' }
    $fim = { param($Cod, $Mot) $r.Codigo = $Cod; $r.Motivo = $Mot; return [pscustomobject]$r }
    if ($ErroConsulta) { return (& $fim 'ConsultaFalhou' "estado do BitLocker não verificável: $ErroConsulta") }
    if (-not $VolumeEncontrado) { return (& $fim 'VolumeNaoEncontrado' 'volume do Windows não listado por Win32_EncryptableVolume — criptografia não verificável') }
    if ($null -eq $RetornoStatus -or [int64]$RetornoStatus -ne 0) {
        $hex = if ($null -eq $RetornoStatus) { 'ausente' } else { '0x{0:X8}' -f ([int64]$RetornoStatus -band 0xFFFFFFFF) }
        return (& $fim 'StatusFalhou' "GetProtectionStatus falhou (ReturnValue $hex)")
    }
    if ($null -eq $ProtectionStatus) { return (& $fim 'StatusAusente' 'GetProtectionStatus sem ProtectionStatus') }
    switch ([int64]$ProtectionStatus) {
        0 { $r.Verificado = $true; $r.Protegido = $false; return (& $fim 'Desligado' 'proteção BitLocker desligada (ProtectionStatus=0)') }
        2 { return (& $fim 'Desconhecido' 'ProtectionStatus=2 (desconhecido; ex.: volume bloqueado)') }
        1 { }
        default { return (& $fim 'StatusInesperado' ("ProtectionStatus inesperado: {0}" -f $ProtectionStatus)) }
    }
    if ($null -eq $RetornoProtetores -or [int64]$RetornoProtetores -ne 0) {
        $hex = if ($null -eq $RetornoProtetores) { 'ausente' } else { '0x{0:X8}' -f ([int64]$RetornoProtetores -band 0xFFFFFFFF) }
        return (& $fim 'ProtetoresFalhou' "GetKeyProtectors falhou (ReturnValue $hex)")
    }
    $ids = @(@($IdsProtetores) | Where-Object { $null -ne $_ -and "$_" -ne '' })
    $invalidos = @($ids | Where-Object { "$_" -notmatch '^\{[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\}$' })
    if ($invalidos.Count -gt 0) { return (& $fim 'IdInvalido' ("{0} ID(s) de protetor malformado(s)" -f $invalidos.Count)) }
    $r.Verificado = $true; $r.Protegido = $true
    $r.TemRecuperacao = ($ids.Count -gt 0)
    $r.IdsRecuperacao = @($ids | ForEach-Object { "$_".Substring(1, 8).ToUpperInvariant() })
    if ($ids.Count -eq 0) { return (& $fim 'SemRecuperacao' 'protegido, SEM protetor de senha numérica de recuperação') }
    return (& $fim 'ProtegidoComRecuperacao' ('protegido; protetor(es) de recuperação: {0} — custódia externa NÃO verificada' -f ($r.IdsRecuperacao -join ', ')))
}

function Test-BitLockerParaUEFI {
    <#
      Coleta (somente leitura) do BitLocker do volume do Windows e decisão por
      Get-ResultadoBitLocker. NUNCA lê a senha de recuperação, não suspende,
      não altera protetores.
    #>
    $v = $null
    try {
        $v = @(Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume `
                               -Filter "DriveLetter='$($env:SystemDrive)'" -ErrorAction Stop)
    } catch {
        return (Get-ResultadoBitLocker -ErroConsulta (Get-ErroDescricao $_))
    }
    if ($v.Count -ne 1) { return (Get-ResultadoBitLocker -VolumeEncontrado $false) }
    $st = $null
    try { $st = Invoke-CimMethod -InputObject $v[0] -MethodName GetProtectionStatus -ErrorAction Stop }
    catch { return (Get-ResultadoBitLocker -ErroConsulta ('GetProtectionStatus: {0}' -f (Get-ErroDescricao $_))) }
    $parcial = Get-ResultadoBitLocker -RetornoStatus $st.ReturnValue -ProtectionStatus $st.ProtectionStatus -RetornoProtetores 0
    if ($parcial.Codigo -ne 'SemRecuperacao') { return $parcial }   # não protegido ou não verificável: decide aqui
    $kp = $null
    try { $kp = Invoke-CimMethod -InputObject $v[0] -MethodName GetKeyProtectors -Arguments @{ KeyProtectorType = [uint32]3 } -ErrorAction Stop }
    catch { return (Get-ResultadoBitLocker -ErroConsulta ('GetKeyProtectors: {0}' -f (Get-ErroDescricao $_))) }
    return (Get-ResultadoBitLocker -RetornoStatus $st.ReturnValue -ProtectionStatus $st.ProtectionStatus `
                                   -RetornoProtetores $kp.ReturnValue -IdsProtetores @($kp.VolumeKeyProtectorID))
}

function Get-PreCondicoesUEFI {
    <# Coleta TODAS as pré-condições da atualização UEFI (somente leitura). #>
    return [pscustomobject]@{
        Permitido     = [bool]$Script:Config.PermitirAtualizacaoCertificadosUEFI
        Administrador = [bool](Test-Administrator)
        SecureBoot    = Test-SecureBoot
        Inventario    = Get-InventarioCertificadosUEFI
        BitLocker     = Test-BitLockerParaUEFI
    }
}

function Get-DecisaoAtualizacaoUEFI {
    <#
      Função PURA (7.4.0): decide se a solicitação de atualização pode ser
      registrada. Acao = Solicitar | ConfirmarRecuperacao | Parar. Quando Parar,
      Status/Resultado/Motivo dizem o estado do módulo. Estado desconhecido
      (consulta com falha, UEFICA2023Status inesperado, BitLocker não
      verificável) NUNCA vira solicitação.
      -IdsConfirmados: IDs de protetor confirmados pelo operador/atestação; se
      mudarem até a revalidação dentro do mutex, a solicitação é recusada.
    #>
    param($Pre, [bool]$RecuperacaoConfirmada = $false, [string[]]$IdsConfirmados = @())
    $parar = { param($St, $Res, $Mot, [bool]$Real = $false) [pscustomobject]@{ Acao = 'Parar'; Status = $St; Resultado = $Res; Motivo = $Mot; Realizado = $Real } }
    if (-not $Pre.Permitido) { return (& $parar 'BLOQUEADO' 'Desabilitado' 'desabilitado na configuração (PermitirAtualizacaoCertificadosUEFI=false)') }
    if (-not $Pre.Administrador) { return (& $parar 'BLOQUEADO' 'SemPrivilegio' 'privilégios insuficientes') }
    $inv = $Pre.Inventario; $est = $inv.Estado
    if (-not $inv.ConsultaRealizada) { return (& $parar 'BLOQUEADO' 'EstadoDesconhecido' ('estado não verificável: {0}' -f (@($inv.Falhas) -join '; '))) }
    if ($est.Conforme) { return (& $parar 'CONCLUÍDO' 'JaAtualizado' 'idempotente: UEFICA2023Status=Updated, sem erro' $true) }
    if ($Pre.SecureBoot.Resultado -ne 'Ativo') { return (& $parar 'BLOQUEADO' 'SecureBootInativo' "pré-requisito: Secure Boot $($Pre.SecureBoot.Resultado)") }
    if ($inv.TarefaExiste -ne $true) { return (& $parar 'BLOQUEADO' 'SemMecanismo' 'tarefa \Microsoft\Windows\PI\Secure-Boot-Update inexistente (atualizações do Windows pendentes)') }
    if ($est.GerenciadoPorPolitica) { return (& $parar 'NÃO APLICÁVEL' $est.Resultado 'gerenciado por política corporativa (AvailableUpdatesPolicy)') }
    switch ($est.Resultado) {
        'BloqueadoFirmware'     { return (& $parar 'BLOQUEADO' $est.Resultado ("firmware bloqueou (evento {0})" -f $est.UltimoEvento)) }
        'KEKOEMAusente'         { return (& $parar 'BLOQUEADO' $est.Resultado 'KEK do fabricante ausente (1803) — requer firmware do OEM') }
        'BloqueadoBitLocker'    { return (& $parar 'BLOQUEADO' $est.Resultado 'BitLocker impediu a atualização (1032); a ferramenta não suspende a proteção') }
        'BloqueadoPreRequisito' { return (& $parar 'BLOQUEADO' $est.Resultado ("pré-requisito de certificado ausente (evento {0})" -f $est.UltimoEvento)) }
        'PendenteReinicio'      { return (& $parar 'PENDENTE REINICIALIZAÇÃO' $est.Resultado 'aguardando reinício (0x4100/1800); nada reativado') }
        'EmAndamento'           { return (& $parar 'PARCIAL' $est.Resultado 'em andamento; não reativado') }
        'Erro'                  { return (& $parar 'FALHOU' $est.Resultado ("UEFICA2023Error={0}" -f $est.Erro)) }
        'Indeterminado'         { return (& $parar 'BLOQUEADO' 'EstadoDesconhecido' ("UEFICA2023Status inesperado: '{0}'" -f $est.Status)) }
    }
    if ($est.Resultado -notin @('NaoIniciado', 'MigracaoIncompleta')) { return (& $parar 'BLOQUEADO' 'EstadoDesconhecido' ("estado não previsto: {0}" -f $est.Resultado)) }
    $bl = $Pre.BitLocker
    if (-not $bl.Verificado) { return (& $parar 'BLOQUEADO' 'BitLockerIndeterminado' $bl.Motivo) }
    if ($bl.Protegido -and -not $bl.TemRecuperacao) { return (& $parar 'BLOQUEADO' 'BitLockerSemRecuperacao' 'BitLocker ativo sem protetor de recuperação') }
    if ($bl.Protegido) {
        if (-not $RecuperacaoConfirmada) {
            return [pscustomobject]@{ Acao = 'ConfirmarRecuperacao'; Status = 'BLOQUEADO'; Resultado = 'RecuperacaoNaoConfirmada'
                                      Motivo = 'BitLocker ativo: custódia externa da senha de recuperação não confirmada'; Realizado = $false }
        }
        $atuais = @($bl.IdsRecuperacao | Sort-Object); $conf = @($IdsConfirmados | Sort-Object)
        if ($conf.Count -gt 0 -and (($atuais -join ',') -ne ($conf -join ','))) {
            return (& $parar 'BLOQUEADO' 'ProtetoresAlterados' 'protetores de recuperação mudaram desde a confirmação')
        }
    }
    return [pscustomobject]@{ Acao = 'Solicitar'; Status = $null; Resultado = $est.Resultado; Motivo = 'pré-condições atendidas'; Realizado = $false }
}

function Confirm-RecuperacaoBitLocker {
    <#
      7.4.0 — a ferramenta não consegue provar que a senha de recuperação está
      guardada FORA da máquina. Interativo: o operador confirma digitando
      RECUPERACAO após ver os prefixos dos IDs. Corporativo: só com
      AtestarRecuperacaoBitLockerExterna=true. Sem isso, nada é solicitado.
    #>
    param($BitLocker)
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo') {
        if ($Script:Config.AtestarRecuperacaoBitLockerExterna) { Write-Log 'Custódia externa da recuperação BitLocker ATESTADA pela configuração (AtestarRecuperacaoBitLockerExterna=true).' 'INFO'; return $true }
        Write-Log 'Corporativo sem atestação de custódia da recuperação BitLocker (AtestarRecuperacaoBitLockerExterna=false) — atualização não solicitada.' 'SKIP'
        return $false
    }
    if ($Silencioso -or $NaoPausar) { Write-Log 'Sem operador presente para confirmar a custódia da recuperação BitLocker — atualização não solicitada.' 'SKIP'; return $false }
    Write-Host ''
    Write-Host '  BitLocker ATIVO no volume do Windows. A atualização do boot manager pode exigir a' -ForegroundColor Yellow
    Write-Host '  senha de recuperação no próximo reinício. Confirme que ela está guardada FORA' -ForegroundColor Yellow
    Write-Host '  deste computador (AD, Entra ID, conta Microsoft ou cofre da organização).' -ForegroundColor Yellow
    Write-Host ('  ID(s) da chave de recuperação (8 primeiros dígitos): {0}' -f (@($BitLocker.IdsRecuperacao) -join ', ')) -ForegroundColor Yellow
    if ((Read-Host '  Digite RECUPERACAO para confirmar (ENTER cancela)') -cne 'RECUPERACAO') {
        Write-Log 'Operador não confirmou a custódia da recuperação BitLocker — atualização não solicitada.' 'OK'
        return $false
    }
    Write-Log ('Operador confirmou a custódia externa da recuperação BitLocker (IDs {0}).' -f (@($BitLocker.IdsRecuperacao) -join ', ')) 'INFO'
    return $true
}

function Invoke-AtualizacaoCertificadosUEFI {
    <#
      Módulo SEPARADO e OPT-IN de atualização dos certificados UEFI/Secure Boot
      pelo mecanismo oficial (support.microsoft.com, "Registry key updates for
      Secure Boot... IT-managed updates"): AvailableUpdates=0x5944 + tarefa
      \Microsoft\Windows\PI\Secure-Boot-Update.
      7.4.0:
        - padrão DESLIGADO (PermitirAtualizacaoCertificadosUEFI=false);
        - decisão pura (Get-DecisaoAtualizacaoUEFI) sobre TODAS as pré-condições;
          estado desconhecido é recusado;
        - BitLocker ativo exige confirmação/atestação de custódia da recuperação;
        - DENTRO do mutex, imediatamente antes da escrita, as pré-condições são
          recoletadas e decididas de novo (política, Secure Boot, tarefa,
          BitLocker, estado) e AvailableUpdates/AvailableUpdatesPolicy relidos.
      Mantido: idempotente, não reativa atualização em andamento, não toca
      AvailableUpdatesPolicy, nunca limpa TPM, desliga Secure Boot, suspende
      BitLocker, atualiza firmware nem reinicia. "Solicitação aceita" não é
      "atualizado": a confirmação vem de UEFICA2023Status/eventos.
    #>
    param([string]$Origem = 'Menu')

    Write-Titulo 'ATUALIZAÇÃO DOS CERTIFICADOS UEFI / SECURE BOOT'
    $nome = 'Certificados UEFI (atualização)'
    Write-Log 'Procedimento oficial: AvailableUpdates=0x5944 + tarefa Secure-Boot-Update (support.microsoft.com, IT-managed updates; consultado em 25/09/2026).' 'INFO'
    if ($Script:Estado.ModoEfetivo -eq 'Auditoria') { Set-StatusModulo $nome 'NÃO APLICÁVEL' -Motivo 'auditoria' -Realizado $false; return }

    $evidDe = { param($P) $e = $P.Inventario.Estado; @("UEFICA2023Status=$($e.Status)", "AvailableUpdates=$($e.AvailableUpdates)",
                                                       ("eventos (cronológico): {0}" -f (@($P.Inventario.EventosDetalhe | ForEach-Object { "$($_.Id)@$($_.TimeCreatedUtc)" }) -join ',')),
                                                       ("BitLocker: {0}" -f $P.BitLocker.Codigo)) }
    $pre = Get-PreCondicoesUEFI
    $dec = Get-DecisaoAtualizacaoUEFI -Pre $pre
    $confirmada = $false; $ids = @()
    if ($dec.Acao -eq 'ConfirmarRecuperacao') {
        if ($Script:Estado.Simulacao) {
            Write-Log ('[SIMULAÇÃO] Exigiria confirmação/atestação da custódia da recuperação BitLocker (IDs {0}).' -f (@($pre.BitLocker.IdsRecuperacao) -join ', ')) 'SIM'
            $confirmada = $true
        } else { $confirmada = Confirm-RecuperacaoBitLocker -BitLocker $pre.BitLocker }
        $ids = @($pre.BitLocker.IdsRecuperacao)
        $dec = Get-DecisaoAtualizacaoUEFI -Pre $pre -RecuperacaoConfirmada $confirmada -IdsConfirmados $ids
    }
    if ($dec.Acao -ne 'Solicitar') {
        Write-Log ('Atualização UEFI não solicitada: {0}' -f $dec.Motivo) $(if ($dec.Status -eq 'CONCLUÍDO') { 'OK' } elseif ($dec.Status -eq 'FALHOU') { 'ERRO' } else { 'AVISO' })
        Set-StatusModulo $nome $dec.Status -Motivo $dec.Motivo -Resultado $dec.Resultado -Realizado $dec.Realizado -Evidencias (& $evidDe $pre); return
    }
    if ($pre.BitLocker.Protegido) { Write-Log 'BitLocker ativo com recuperação confirmada — mantenha a senha de recuperação acessível antes de reiniciar.' 'AVISO' }

    if ($Script:Estado.Simulacao) {
        Write-Log ('[SIMULAÇÃO] Seria definido AvailableUpdates=0x{0:X} e iniciada a tarefa {1}{2}.' -f $Script:SecureBootAtualizarTodos, $Script:SecureBootTarefaCaminho, $Script:SecureBootTarefaNome) 'SIM'
        Set-StatusModulo $nome 'SIMULADO' -Motivo 'simulação' -Realizado $false -Evidencias (& $evidDe $pre); return
    }
    if (-not (Enter-BloqueioManutencao)) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'outra instância em execução' -Realizado $false; return }

    $inicio = Get-Date; $sw = [Diagnostics.Stopwatch]::StartNew()
    $registrouNestaExecucao = $false
    try {
        # ---- revalidação COMPLETA dentro do mutex, imediatamente antes da escrita ----
        $pre2 = Get-PreCondicoesUEFI
        $dec2 = Get-DecisaoAtualizacaoUEFI -Pre $pre2 -RecuperacaoConfirmada $confirmada -IdsConfirmados $ids
        if ($dec2.Acao -ne 'Solicitar') {
            Write-Log ('Revalidação dentro do mutex recusou a solicitação: {0}' -f $dec2.Motivo) 'AVISO'
            $st2 = if ($dec2.Acao -eq 'ConfirmarRecuperacao') { 'BLOQUEADO' } else { $dec2.Status }
            Set-StatusModulo $nome $st2 -Motivo ("revalidação: {0}" -f $dec2.Motivo) -Resultado $dec2.Resultado -Realizado $dec2.Realizado -Evidencias (& $evidDe $pre2); return
        }
        $atual = Get-ItemProperty -LiteralPath $Script:SecureBootChave -ErrorAction Stop
        $auAtual  = if ($atual.PSObject.Properties.Name -contains 'AvailableUpdates') { [int64]$atual.AvailableUpdates } else { 0 }
        $polAtual = if ($atual.PSObject.Properties.Name -contains 'AvailableUpdatesPolicy') { [int64]$atual.AvailableUpdatesPolicy } else { 0 }
        if ($polAtual -ne 0) {
            Set-StatusModulo $nome 'NÃO APLICÁVEL' -Motivo 'política corporativa detectada na leitura final (AvailableUpdatesPolicy)' -Realizado $false -Evidencias (& $evidDe $pre2); return
        }
        if ($auAtual -ne 0) {
            Write-Log ('AvailableUpdates já é 0x{0:X} — atualização em andamento, não reativada.' -f $auAtual) 'INFO'
            Set-StatusModulo $nome 'PARCIAL' -Motivo 'em andamento (detectado na revalidação)' -Realizado $false -Evidencias (& $evidDe $pre2); return
        }
        # rc2 — a partir daqui o estado UEFI pode mudar: o painel deixa de
        # exibir a consulta anterior como atual e pede confirmação pela opção 7
        # (solicitação registrada NÃO é atualização concluída).
        $Script:Estado.SolicitacaoUEFI = [pscustomobject]@{ TentadaEmUtc = [DateTime]::UtcNow; TentadaEmSeg = (Get-SegundosMonotonicos); Registrada = $false; Resultado = $null }
        Set-ItemProperty -LiteralPath $Script:SecureBootChave -Name 'AvailableUpdates' -Value $Script:SecureBootAtualizarTodos -Type DWord -ErrorAction Stop
        $Script:Estado.SolicitacaoUEFI.Registrada = $true; $registrouNestaExecucao = $true
        Write-Log ('Solicitação registrada: AvailableUpdates=0x{0:X}.' -f $Script:SecureBootAtualizarTodos) 'OK'
        try { Start-ScheduledTask -TaskPath $Script:SecureBootTarefaCaminho -TaskName $Script:SecureBootTarefaNome -ErrorAction Stop; Write-Log 'Tarefa Secure-Boot-Update iniciada.' 'INFO' }
        catch { Write-Log ('Não foi possível iniciar a tarefa agora ({0}); ela roda a cada 12h.' -f (Get-ErroDescricao $_)) 'AVISO' }

        # Correlação persistida (NUNCA prova de atualização), em pasta controlada.
        try {
            $dir = Initialize-PastaProgramData -Subpasta 'Estado'
            if ($dir) {
                ([ordered]@{ RunId = $Script:Estado.RunId; SolicitadoEm = (Get-Date).ToString('o'); Valor = ('0x{0:X}' -f $Script:SecureBootAtualizarTodos) } |
                    ConvertTo-Json) | Set-Content -LiteralPath (Join-Path $dir 'certificados-uefi.json') -Encoding UTF8 -ErrorAction Stop
            }
        } catch { <# correlação opcional (nunca prova de atualização): sem ela nada muda nesta execução #> }

        # Acompanhamento curto: a confirmação real pode exigir reinício.
        $depois = $null
        for ($i = 0; $i -lt 12; $i++) {
            Start-Sleep -Seconds 5
            $depois = Get-InventarioCertificadosUEFI
            if ($depois.Estado.Resultado -ne 'NaoIniciado') { break }
        }
        $r = if ($depois -and $depois.ConsultaRealizada) { $depois.Estado.Resultado } else { 'Indeterminado' }
        $Script:Estado.SolicitacaoUEFI.Resultado = $r
        $ev2 = if ($depois) { & $evidDe ([pscustomobject]@{ Inventario = $depois; BitLocker = $pre2.BitLocker }) } else { @('acompanhamento sem dados') }
        switch ($r) {
            'Atualizado'       { Set-StatusModulo $nome 'CONCLUÍDO' -Realizado $true -Resultado $r -Motivo 'confirmado por UEFICA2023Status' -Evidencias $ev2 -Inicio $inicio -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds }
            'PendenteReinicio' { Write-Log 'Solicitação aceita; REINICIALIZAÇÃO necessária para concluir. A máquina NÃO será reiniciada pela ferramenta.' 'AVISO'
                                 Set-StatusModulo $nome 'PENDENTE REINICIALIZAÇÃO' -Realizado $false -Resultado $r -Motivo 'solicitação aceita; aguardando reinício' -Evidencias $ev2 -Inicio $inicio -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds }
            'Erro'             { Set-StatusModulo $nome 'FALHOU' -Realizado $false -Resultado $r -Motivo "erro $($depois.Estado.Erro)" -Evidencias $ev2 -Inicio $inicio -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds }
            default            { Set-StatusModulo $nome 'PARCIAL' -Realizado $false -Resultado $r -Motivo 'solicitação registrada; processamento em andamento ou estado não confirmado' -Evidencias $ev2 -Inicio $inicio -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds }
        }
    } catch {
        Write-Log ('Falha ao solicitar a atualização: {0}' -f (Get-ErroDescricao $_)) 'ERRO'
        # rc2 — se a escrita já tinha sido feita, o motivo diz isso (o status
        # FALHOU e o código de saída da rc1 foram mantidos).
        $motivoFalha = if ($registrouNestaExecucao) { 'solicitação REGISTRADA, mas o acompanhamento falhou — confirme o estado com uma nova consulta (opção 7)' } else { 'falha ao registrar a solicitação' }
        Set-StatusModulo $nome 'FALHOU' -Motivo $motivoFalha -Realizado $false -Tentado $true -Evidencias (& $evidDe $pre)
    }
}
