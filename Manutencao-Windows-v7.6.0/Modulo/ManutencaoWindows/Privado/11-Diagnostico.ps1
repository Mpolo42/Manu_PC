# Manutenção Windows Unificada — módulo ManutencaoWindows (7.6.0)
# 11-Diagnostico
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 11 — DIAGNÓSTICO (somente leitura)
# =============================================================================

function Get-EspacoLivre {
    param([string]$Unidade = $env:SystemDrive.TrimEnd(':'))
    try { return [double](Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='${Unidade}:'" -ErrorAction Stop).FreeSpace }
    catch { return 0.0 }
}

# Constantes documentadas pela Microsoft (consultadas em 25/09/2026):
#  - "Registry key updates for Secure Boot: Windows devices with IT-managed
#    updates" (support.microsoft.com/.../2025/09/registry-key-updates-for-secure-boot-
#    windows-devices-with-it-managed-updates; alteração mais recente informada
#    na página: 20/03/2026): AvailableUpdates=0x5944, tarefa
#    \Microsoft\Windows\PI\Secure-Boot-Update (a cada 12 h), 0x4100 após a
#    primeira execução, acompanhamento por UEFICA2023Status/UEFICA2023Error,
#    AvailableUpdatesPolicy "somente referência" (escrito por GPO/Intune).
#  - KB5016061 "Secure Boot DB and DBX variable update events" (página
#    atualizada em 02/06/2026): classificação dos eventos TPM-WMI abaixo.
$Script:SecureBootChave           = 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot'
$Script:SecureBootChaveServicing  = 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\Servicing'
$Script:SecureBootAtualizarTodos  = 0x5944   # certificados 2023 + KEK + boot manager assinado PCA2023
$Script:SecureBootAguardaReinicio = 0x4100   # após a 1ª execução da tarefa
$Script:SecureBootTarefaCaminho   = '\Microsoft\Windows\PI\'
$Script:SecureBootTarefaNome      = 'Secure-Boot-Update'
$Script:SecureBootStatusValidos   = @('', 'NotStarted', 'InProgress', 'Updated')
# Classe de cada evento (KB5016061). A ordem cronológica decide: vale o
# evento classificado MAIS RECENTE desde o último boot.
$Script:SecureBootEventosClasse = @{
    1808 = 'Sucesso'; 1799 = 'Sucesso'; 1036 = 'Sucesso'; 1043 = 'Sucesso'; 1044 = 'Sucesso'; 1045 = 'Sucesso'
    1800 = 'Reinicio'; 1801 = 'Incompleto'
    1032 = 'BitLocker'; 1795 = 'Firmware'; 1796 = 'Firmware'; 1802 = 'Firmware'; 1803 = 'KEK'
    1797 = 'PreRequisito'; 1798 = 'PreRequisito'
}
$Script:SecureBootEventos = @(1032, 1036, 1043, 1044, 1045, 1795, 1796, 1797, 1798, 1799, 1800, 1801, 1802, 1803, 1808)

function Get-ResultadoSecureBoot {
    <# Função PURA: valor de Confirm-SecureBootUEFI ou o TIPO da exceção. #>
    param([object]$Valor, [string]$TipoErro)
    if ($TipoErro) {
        switch -Regex ($TipoErro) {
            'PlatformNotSupported' { return [pscustomobject]@{ ConsultaRealizada = $true;  Suportado = $false; Ativo = $false; Resultado = 'NaoSuportado' } }
            'UnauthorizedAccess'   { return [pscustomobject]@{ ConsultaRealizada = $false; Suportado = $null;  Ativo = $null;  Resultado = 'SemPrivilegio' } }
            default                { return [pscustomobject]@{ ConsultaRealizada = $false; Suportado = $null;  Ativo = $null;  Resultado = 'ConsultaFalhou' } }
        }
    }
    if ($Valor -eq $true)  { return [pscustomobject]@{ ConsultaRealizada = $true; Suportado = $true; Ativo = $true;  Resultado = 'Ativo' } }
    if ($Valor -eq $false) { return [pscustomobject]@{ ConsultaRealizada = $true; Suportado = $true; Ativo = $false; Resultado = 'Desativado' } }
    return [pscustomobject]@{ ConsultaRealizada = $false; Suportado = $null; Ativo = $null; Resultado = 'ConsultaFalhou' }
}

function Get-ResultadoTPM {
    <#
      Função PURA: consolida CIM (Win32_Tpm) e Get-Tpm. Falha de consulta NÃO é
      ausência; 2.0 sozinho NÃO é conformidade (precisa habilitado/ativo/pronto).
    #>
    param($Cim, $GetTpm, [bool]$CimFalhou, [bool]$GetTpmFalhou)
    $consulta = (-not $CimFalhou) -or (-not $GetTpmFalhou -and $null -ne $GetTpm)
    $presente = $null
    if (-not $GetTpmFalhou -and $null -ne $GetTpm) { $presente = [bool]$GetTpm.TpmPresent }
    elseif (-not $CimFalhou) { $presente = ($null -ne $Cim) }
    $versao = if ($Cim) { [string]$Cim.SpecVersion } else { $null }
    $habil  = if ($GetTpm -and $null -ne $GetTpm.TpmEnabled)   { [bool]$GetTpm.TpmEnabled }   elseif ($Cim) { $Cim.IsEnabled_InitialValue } else { $null }
    $ativo  = if ($GetTpm -and $null -ne $GetTpm.TpmActivated) { [bool]$GetTpm.TpmActivated } elseif ($Cim) { $Cim.IsActivated_InitialValue } else { $null }
    $pronto = if ($GetTpm -and $null -ne $GetTpm.TpmReady)     { [bool]$GetTpm.TpmReady }     else { $null }

    $res = if (-not $consulta) { 'ConsultaFalhou' }
           elseif ($presente -eq $false) { 'Ausente' }
           elseif ($versao -and $versao -notmatch '(^|[^\d])2\.0') { 'VersaoNaoConforme' }
           elseif (($habil -eq $false) -or ($ativo -eq $false) -or ($pronto -eq $false)) { 'NaoPronto' }
           elseif ($presente -eq $true -and -not $versao) { 'PresenteVersaoDesconhecida' }
           elseif ($presente -eq $true) { 'Conforme' }
           else { 'Indeterminado' }
    $legado = switch ($res) { 'Conforme' { 'OK' } 'Ausente' { 'FALHA' } 'NaoPronto' { 'ATENÇÃO' } 'VersaoNaoConforme' { 'ATENÇÃO' } default { 'INDETERMINADO' } }
    return [pscustomobject]@{ ConsultaRealizada = $consulta; Presente = $presente; Versao = $versao; Habilitado = $habil
                              Ativado = $ativo; Pronto = $pronto; Resultado = $res; Conforme = ($res -eq 'Conforme'); Status = $legado }
}

function Get-EstadoCertificadosUEFI {
    <#
      Função PURA: estado da migração para os certificados 2023 a partir do
      Registro (Servicing) e dos eventos TPM-WMI desde o último boot.
      7.4.0:
        - -Eventos é a sequência CRONOLÓGICA (mais antigo primeiro, sem
          deduplicar): vale o evento classificado mais recente. Na 7.3.0 um
          1032 antigo seguido de sucesso continuava "BloqueadoBitLocker";
        - UEFICA2023Status fora de NotStarted/InProgress/Updated => Indeterminado.
      Mantido: "Windows UEFI CA 2023" no db não comprova migração completa;
      0x4000 final é estado documentado; WindowsUEFICA2023Capable não é usado.
    #>
    param($Registro, [int[]]$Eventos = @(), $Marcadores = $null)
    $st  = "$($Registro.UEFICA2023Status)"
    $err = if ($null -ne $Registro.UEFICA2023Error) { [int64]$Registro.UEFICA2023Error } else { 0 }
    $au  = if ($null -ne $Registro.AvailableUpdates) { [int64]$Registro.AvailableUpdates } else { 0 }
    $pol = if ($null -ne $Registro.AvailableUpdatesPolicy) { [int64]$Registro.AvailableUpdatesPolicy } else { 0 }
    $ev  = @($Eventos)
    $ultimo = $null; $classe = $null
    for ($i = $ev.Count - 1; $i -ge 0; $i--) {
        if ($Script:SecureBootEventosClasse.ContainsKey([int]$ev[$i])) { $ultimo = [int]$ev[$i]; $classe = $Script:SecureBootEventosClasse[$ultimo]; break }
    }

    $res = if ($st -eq 'Updated' -and $err -eq 0) { 'Atualizado' }
           elseif ($Script:SecureBootStatusValidos -notcontains $st) { 'Indeterminado' }
           elseif ($classe -eq 'BitLocker') { 'BloqueadoBitLocker' }
           elseif ($classe -eq 'Firmware') { 'BloqueadoFirmware' }
           elseif ($classe -eq 'KEK') { 'KEKOEMAusente' }
           elseif ($classe -eq 'PreRequisito') { 'BloqueadoPreRequisito' }
           elseif ($err -ne 0) { 'Erro' }
           elseif (($classe -eq 'Reinicio') -or ($au -eq $Script:SecureBootAguardaReinicio)) { 'PendenteReinicio' }
           elseif ($st -eq 'InProgress' -or $au -ne 0) { 'EmAndamento' }
           elseif ($Marcadores -and $Marcadores.WindowsUEFICA2023NoDb) { 'MigracaoIncompleta' }
           elseif (-not $st -or $st -eq 'NotStarted') { 'NaoIniciado' }
           else { 'Indeterminado' }
    return [pscustomobject]@{
        Resultado = $res; Conforme = ($res -eq 'Atualizado'); GerenciadoPorPolitica = ($pol -ne 0)
        EmAndamento = ($res -in @('EmAndamento', 'PendenteReinicio')); Status = $st; Erro = $err
        AvailableUpdates = ('0x{0:X}' -f $au); UltimoEvento = $ultimo; ClasseUltimoEvento = $classe
        ConclusaoPorEvento = ($ultimo -eq 1808)
    }
}

function Get-InventarioCertificadosUEFI {
    <#
      Coleta (somente leitura) do estado dos certificados UEFI/Secure Boot.
      7.4.0 — distingue DADO AUSENTE ESPERADO de FALHA DE CONSULTA:
        ausente esperado : chave Servicing inexistente (nada processado ainda),
                           valor não definido, nenhum evento desde o boot
                           (NoMatchingEventsFound), tarefa inexistente;
        falha            : exceção ao ler Registro, eventos ou tarefa, cmdlet
                           indisponível, LastBootUpTime ilegível.
      ConsultaRealizada = nenhuma falha. Falhas ficam em .Falhas.
      Eventos preservam ordem cronológica e horário (UTC) em .EventosDetalhe;
      .Eventos é a lista de IDs na mesma ordem (sem deduplicar).
    #>
    $reg = [ordered]@{ AvailableUpdates = $null; AvailableUpdatesPolicy = $null; UEFICA2023Status = $null; UEFICA2023Error = $null; UEFICA2023ErrorEvent = $null }
    $falhas = @(); $ausentes = @()
    foreach ($par in @(@($Script:SecureBootChave, @('AvailableUpdates', 'AvailableUpdatesPolicy')),
                       @($Script:SecureBootChaveServicing, @('UEFICA2023Status', 'UEFICA2023Error', 'UEFICA2023ErrorEvent')))) {
        $existe = $null
        try { $existe = [bool](Test-Path -LiteralPath $par[0] -ErrorAction Stop) } catch { $falhas += ("Registro {0}: {1}" -f $par[0], (Get-ErroDescricao $_)); continue }
        if (-not $existe) { $ausentes += "chave ausente: $($par[0])"; continue }
        try {
            $p = Get-ItemProperty -LiteralPath $par[0] -ErrorAction Stop
            foreach ($n in $par[1]) { if ($p.PSObject.Properties.Name -contains $n) { $reg[$n] = $p.$n } }
        } catch { $falhas += ("Registro {0}: {1}" -f $par[0], (Get-ErroDescricao $_)) }
    }

    # Marcadores do db/KEK: AUXILIARES (informativos). Falha não bloqueia, mas é registrada.
    $marc = [ordered]@{ WindowsUEFICA2023NoDb = $null; MicrosoftUEFICA2023NoDb = $null; KEK2023 = $null; Falha = $null }
    if (Test-ComandoDisponivel -Nome 'Get-SecureBootUEFI') {
        try {
            $db = [Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI -Name db -ErrorAction Stop).bytes)
            $marc.WindowsUEFICA2023NoDb = [bool]($db -match 'Windows UEFI CA 2023')
            $marc.MicrosoftUEFICA2023NoDb = [bool]($db -match 'Microsoft UEFI CA 2023')
        } catch { $marc.Falha = "db: $(Get-ErroDescricao $_)" }
        try {
            $kek = [Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI -Name KEK -ErrorAction Stop).bytes)
            $marc.KEK2023 = [bool]($kek -match 'KEK 2K CA 2023')
        } catch { $marc.Falha = (@($marc.Falha, "KEK: $(Get-ErroDescricao $_)") | Where-Object { $_ }) -join '; ' }
    } else { $marc.Falha = 'Get-SecureBootUEFI indisponível' }

    $detalhe = @()
    $boot = $null
    try { $boot = (Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime } catch { $falhas += ('LastBootUpTime: {0}' -f (Get-ErroDescricao $_)) }
    if ($boot) {
        try {
            $brutos = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-TPM-WMI'; Id = $Script:SecureBootEventos; StartTime = $boot } -ErrorAction Stop)
            $detalhe = @($brutos | Sort-Object -Property @{ Expression = { [datetime]$_.TimeCreated } }, @{ Expression = { [int64]$_.RecordId } } | ForEach-Object {
                [pscustomobject]@{ Id = [int]$_.Id; TimeCreatedUtc = ([datetime]$_.TimeCreated).ToUniversalTime().ToString('o'); RecordId = $_.RecordId } })
        } catch {
            if ("$($_.FullyQualifiedErrorId)" -match '^NoMatchingEventsFound') { $ausentes += 'nenhum evento TPM-WMI desde o boot' }
            else { $falhas += ('eventos TPM-WMI: {0}' -f (Get-ErroDescricao $_)) }
        }
    }
    $ids = @($detalhe | ForEach-Object { $_.Id })

    $tarefa = $null
    if (-not (Test-ComandoDisponivel -Nome 'Get-ScheduledTask')) { $falhas += 'Get-ScheduledTask indisponível: existência da tarefa não verificável' }
    else {
        try { $tarefa = [bool](Get-ScheduledTask -TaskPath $Script:SecureBootTarefaCaminho -TaskName $Script:SecureBootTarefaNome -ErrorAction Stop) }
        catch {
            if ("$($_.FullyQualifiedErrorId)" -match '^CmdletizationQuery_NotFound') { $tarefa = $false }
            else { $falhas += ('tarefa {0}{1}: {2}' -f $Script:SecureBootTarefaCaminho, $Script:SecureBootTarefaNome, (Get-ErroDescricao $_)) }
        }
    }

    $estado = Get-EstadoCertificadosUEFI -Registro ([pscustomobject]$reg) -Eventos $ids -Marcadores ([pscustomobject]$marc)
    return [pscustomobject]@{ ConsultaRealizada = ($falhas.Count -eq 0); Falhas = @($falhas); Ausentes = @($ausentes)
                              Registro = [pscustomobject]$reg; Marcadores = [pscustomobject]$marc
                              Eventos = $ids; EventosDetalhe = $detalhe; TarefaExiste = $tarefa; Estado = $estado }
}

function Test-TPM {
    <# Coleta CIM + Get-Tpm e delega a decisão a Get-ResultadoTPM. #>
    $cim = $null; $cimFalhou = $false; $gt = $null; $gtFalhou = $true
    try { $cim = Get-CimInstance -Namespace 'Root\CIMv2\Security\MicrosoftTpm' -ClassName Win32_Tpm -ErrorAction Stop }
    catch { $cimFalhou = $true; Write-Log ('TPM via CIM: consulta falhou ({0}) — isso NÃO significa ausência.' -f (Get-ErroDescricao $_)) 'AVISO' }
    if (Get-Command -Name Get-Tpm -ErrorAction SilentlyContinue) {
        try { $gt = Get-Tpm -ErrorAction Stop; $gtFalhou = $false } catch { Write-Log ('Get-Tpm falhou ({0}).' -f (Get-ErroDescricao $_)) 'DETAL' -SemConsole }
    }
    $r = Get-ResultadoTPM -Cim $cim -GetTpm $gt -CimFalhou $cimFalhou -GetTpmFalhou $gtFalhou
    Write-Log ('TPM — consulta: {0} | resultado: {1} | presente: {2} | versão: {3} | habilitado: {4} | ativado: {5} | pronto: {6}' -f `
        $(if ($r.ConsultaRealizada) { 'realizada' } else { 'FALHOU' }), $r.Resultado, $r.Presente, $r.Versao, $r.Habilitado, $r.Ativado, $r.Pronto) $(if ($r.Conforme) { 'OK' } else { 'AVISO' })
    return $r
}

function Test-SecureBoot {
    <# Consulta Secure Boot e delega a decisão a Get-ResultadoSecureBoot. #>
    if (-not (Get-Command -Name Confirm-SecureBootUEFI -ErrorAction SilentlyContinue)) {
        Write-Log 'Cmdlets de Secure Boot indisponíveis nesta edição.' 'AVISO'
        return (Get-ResultadoSecureBoot -Valor $null -TipoErro 'CmdletAusente')
    }
    $valor = $null; $tipo = $null
    try { $valor = Confirm-SecureBootUEFI -ErrorAction Stop } catch { $tipo = $_.Exception.GetType().Name }
    $r = Get-ResultadoSecureBoot -Valor $valor -TipoErro $tipo
    Write-Log ('Secure Boot — consulta: {0} | resultado: {1}' -f $(if ($r.ConsultaRealizada) { 'realizada' } else { 'FALHOU' }), $r.Resultado) $(if ($r.Resultado -eq 'Ativo') { 'OK' } else { 'AVISO' })
    return $r
}

function Get-EstadoDisco {
    <#
      rc2 — coleta (somente leitura) do espaço livre do volume do sistema.
      COMPLEMENTAR ao diagnóstico de segurança: a falha fica registrada na
      fonte 'Disco' (antes era engolida em silêncio), mas não torna o
      diagnóstico de segurança incompleto nem altera o código de saída.
    #>
    $u = $env:SystemDrive
    try {
        $d = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='$u'" -ErrorAction Stop
        if (-not $d -or -not ($d.Size -gt 0)) { return [pscustomobject]@{ Unidade = $u; Livre = $null; Total = $null; Percentual = $null; Erro = 'volume sem tamanho informado' } }
        return [pscustomobject]@{ Unidade = $u; Livre = [double]$d.FreeSpace; Total = [double]$d.Size; Percentual = [Math]::Round(($d.FreeSpace / $d.Size) * 100, 1); Erro = $null }
    } catch {
        return [pscustomobject]@{ Unidade = $u; Livre = $null; Total = $null; Percentual = $null; Erro = (Get-ErroDescricao $_) }
    }
}

function Get-FontesDiagnostico {
    <#
      Função PURA (rc2): estado da CONSULTA de cada fonte do diagnóstico,
      independente do achado (conformidade), que fica no objeto da fonte.
        Consultada    : a consulta terminou e o resultado é legível;
        SemPrivilegio : acesso negado à fonte;
        Falhou        : consulta com erro ou resultado não verificável;
        NaoConsultada : nenhuma coleta.
      TPM, Secure Boot e certificados UEFI são PRINCIPAIS; Disco é
      complementar (não entra no agregado).
    #>
    param($TPM, $SecureBoot, $Certificados, $Disco)
    $novo = { param($Nome, $Rotulo, [bool]$Principal, $Estado, $Detalhe)
        [pscustomobject]@{ Nome = $Nome; Rotulo = $Rotulo; Principal = $Principal; Estado = $Estado; Detalhe = "$Detalhe" } }
    $f = [ordered]@{}
    $f.TPM = if (-not $TPM) { & $novo 'TPM' 'TPM' $true 'NaoConsultada' 'sem coleta' }
             elseif ($TPM.ConsultaRealizada -eq $true) { & $novo 'TPM' 'TPM' $true 'Consultada' $TPM.Resultado }
             else { & $novo 'TPM' 'TPM' $true 'Falhou' $TPM.Resultado }
    $f.SecureBoot = if (-not $SecureBoot) { & $novo 'SecureBoot' 'Secure Boot' $true 'NaoConsultada' 'sem coleta' }
                    elseif ($SecureBoot.ConsultaRealizada -eq $true) { & $novo 'SecureBoot' 'Secure Boot' $true 'Consultada' $SecureBoot.Resultado }
                    elseif ("$($SecureBoot.Resultado)" -eq 'SemPrivilegio') { & $novo 'SecureBoot' 'Secure Boot' $true 'SemPrivilegio' 'acesso negado' }
                    else { & $novo 'SecureBoot' 'Secure Boot' $true 'Falhou' $SecureBoot.Resultado }
    $f.CertificadosUEFI = if (-not $Certificados) { & $novo 'CertificadosUEFI' 'Certificados UEFI' $true 'NaoConsultada' 'sem coleta' }
                          elseif ($Certificados.ConsultaRealizada -eq $true) { & $novo 'CertificadosUEFI' 'Certificados UEFI' $true 'Consultada' $Certificados.Estado.Resultado }
                          else { & $novo 'CertificadosUEFI' 'Certificados UEFI' $true 'Falhou' ((@($Certificados.Falhas) | Select-Object -First 2) -join '; ') }
    $f.Disco = if (-not $Disco) { & $novo 'Disco' 'Disco' $false 'NaoConsultada' 'sem coleta' }
               elseif ($Disco.Erro) { & $novo 'Disco' ("Disco {0}" -f $Disco.Unidade) $false 'Falhou' $Disco.Erro }
               else { & $novo 'Disco' ("Disco {0}" -f $Disco.Unidade) $false 'Consultada' ("{0}% livre" -f $Disco.Percentual) }
    return $f
}

function Get-StatusAgregadoDiagnostico {
    <#
      Função PURA (rc2): estado do módulo agregado 'Diagnóstico' = EXECUÇÃO
      da consulta, nunca conformidade do equipamento.
      rc3 (QA-02) — contrato EXPLÍCITO: as fontes obrigatórias TPM,
      SecureBoot e CertificadosUEFI precisam existir, não ser nulas, ter os
      campos Estado e Principal, Principal=[bool]$true e Estado exatamente
      'Consultada'. Qualquer desvio (chave ausente, valor nulo, campo ausente,
      erro, valor desconhecido ou dado contraditório) => PARCIAL com motivo
      específico. A rc2 aceitava só Fontes.TPM e dizia "TPM, Secure Boot e
      certificados UEFI consultados". Fontes extras (Disco) são
      complementares e não entram no agregado.
    #>
    param($Fontes)
    $obrigatorias = @('TPM', 'SecureBoot', 'CertificadosUEFI')
    $pend = @(); $ok = @()
    foreach ($n in $obrigatorias) {
        $e = Get-FonteDoInventario -Fontes $Fontes -Nome $n
        if (-not $e.Existe) { $pend += [pscustomobject]@{ Nome = $n; Motivo = "$n (ausente)" }; continue }
        $f = $e.Valor
        if ($null -eq $f) { $pend += [pscustomobject]@{ Nome = $n; Motivo = "$n (sem dados)" }; continue }
        $campos = @($f.PSObject.Properties.Name)
        if ($campos -notcontains 'Estado' -or $campos -notcontains 'Principal') { $pend += [pscustomobject]@{ Nome = $n; Motivo = "$n (campo Estado/Principal ausente)" }; continue }
        if (-not (($f.Principal -is [bool]) -and $f.Principal)) { $pend += [pscustomobject]@{ Nome = $n; Motivo = "$n (fonte obrigatória marcada como não principal — dado contraditório)" }; continue }
        if ("$($f.Estado)" -cne 'Consultada') { $pend += [pscustomobject]@{ Nome = $n; Motivo = ('{0} ({1})' -f $n, $(if ("$($f.Estado)") { $f.Estado } else { 'estado vazio' })) }; continue }
        $ok += $(if ($campos -contains 'Rotulo' -and $f.Rotulo) { "$($f.Rotulo)" } else { $n })
    }
    if ($pend.Count -eq 0) {
        return [pscustomobject]@{ Status = 'CONCLUÍDO'; Realizado = $true; Resultado = 'ConsultaCompleta'
                                  Motivo = ('fontes obrigatórias consultadas: {0} (conformidade: ver cada item)' -f ($ok -join ', ')); Pendentes = @() }
    }
    return [pscustomobject]@{ Status = 'PARCIAL'; Realizado = $false; Resultado = 'ConsultaIncompleta'
                              Motivo = ('fonte(s) obrigatória(s) não verificada(s): {0}' -f (($pend | ForEach-Object { $_.Motivo }) -join ', '))
                              Pendentes = @($pend | ForEach-Object { $_.Nome }) }
}

function Start-SystemDiagnostics {
    <#
      Verificação de segurança de plataforma (somente leitura), com flag por
      RunId: não repete no mesmo processo salvo -Forcar. Distingue CONSULTA
      realizada de CONFORMIDADE — uma máquina não conforme nunca é exibida
      como "tudo OK".
      rc2:
        - o agregado 'Diagnóstico' vem das fontes (Get-StatusAgregadoDiagnostico):
          CONCLUÍDO/Realizado só com TPM, Secure Boot e certificados UEFI
          consultados; senão PARCIAL com as fontes pendentes (na rc1 era
          CONCLUÍDO/Realizado=true incondicional);
        - metadados da coleta em $Script:Estado.Seguranca: ColetadoEmUtc,
          ColetadoEmSeg (relógio monotônico), Origem, Rodada, Fontes (estado
          por fonte), Completo, Status — base do painel da tela principal;
        - a TENTATIVA é registrada antes da coleta (DiagnosticoTentativa): se
          a coleta lançar exceção, o painel mostra que a atualização falhou e
          que os dados exibidos são da consulta anterior;
        - a apresentação usa o modelo do painel (Get-ModeloPainel): nada de
          "consulta realizada" para fonte que falhou.
      Nunca aciona atualização de certificados (isso é só a opção 12).
      -SemResumo: não imprime o resumo do painel (a opção 7 mostra logo em
      seguida a tela de detalhes, que já contém o painel).
    #>
    param([switch]$Forcar, [string]$Origem = 'Menu', [switch]$SemResumo)

    $sg = $Script:Estado.Seguranca
    if ($sg -and $sg.RunId -eq $Script:Estado.RunId -and -not $Forcar) {
        Write-Log ('Verificações de segurança já realizadas nesta execução (RunId {0}).' -f $sg.RunId) 'INFO'
        return $sg
    }

    $tentativa = [pscustomobject]@{ InicioUtc = [DateTime]::UtcNow; InicioSeg = (Get-SegundosMonotonicos); Origem = $Origem; Concluida = $false; Erro = $null }
    $Script:Estado.DiagnosticoTentativa = $tentativa
    try {
        Write-Titulo 'DIAGNÓSTICO DO SISTEMA'
        $a = $Script:Ambiente
        Write-Log ('Computador: {0} | Contexto: {1} | SID: {2}' -f $a.Computador, $(if ("$($a.ContaExecucao)") { $a.ContaExecucao } else { 'não identificado' }), $a.UsuarioSID) 'INFO'
        Write-Log ('Sistema: {0} | {1} (build {2}) | {3}' -f $a.SO, $a.Versao, $a.Build, $a.Arquitetura) 'INFO'
        Write-Log ('Geração: {0} | Ingresso: {1} | Papel: {2}' -f $a.Geracao, $a.TipoIngresso, $a.PapelMaquinaTexto) 'INFO'
        $disco = Get-EstadoDisco
        if ($disco.Erro) { Write-Log ('Disco {0} — espaço livre NÃO verificado ({1}).' -f $disco.Unidade, $disco.Erro) 'AVISO' }
        else { Write-Log ('Disco {0} — livre {1} de {2} ({3}%)' -f $disco.Unidade, (Format-Bytes $disco.Livre), (Format-Bytes $disco.Total), $disco.Percentual) $(if ($disco.Percentual -lt 10) { 'AVISO' } else { 'INFO' }) }

        Write-Titulo 'SEGURANÇA DE PLATAFORMA (TPM / SECURE BOOT / CERTIFICADOS UEFI)'
        $tpm = Test-TPM
        $sb  = Test-SecureBoot
        $inv = Get-InventarioCertificadosUEFI
        Write-Log ('Certificados UEFI — consulta: {0} | resultado: {1} | UEFICA2023Status: {2} | AvailableUpdates: {3} | gerenciado por política: {4}' -f `
            $(if ($inv.ConsultaRealizada) { 'realizada' } else { 'PARCIAL' }), $inv.Estado.Resultado, $(if ($inv.Estado.Status) { $inv.Estado.Status } else { 'n/d' }),
            $inv.Estado.AvailableUpdates, $inv.Estado.GerenciadoPorPolitica) $(if ($inv.Estado.Conforme) { 'OK' } else { 'AVISO' })
        if ($inv.Marcadores.WindowsUEFICA2023NoDb -and -not $inv.Estado.Conforme) {
            Write-Log 'Observação: "Windows UEFI CA 2023" já consta no db, mas isso sozinho não comprova migração completa (KEK e boot manager fazem parte).' 'INFO'
        }

        Set-StatusModulo 'TPM' $(if ($tpm.ConsultaRealizada) { 'CONCLUÍDO' } else { 'PARCIAL' }) -Realizado $tpm.ConsultaRealizada -Resultado $tpm.Resultado `
            -Motivo $(if ($tpm.Conforme) { 'conforme' } else { "não conforme: $($tpm.Resultado)" })
        Set-StatusModulo 'Secure Boot' $(if ($sb.ConsultaRealizada) { 'CONCLUÍDO' } else { 'PARCIAL' }) -Realizado $sb.ConsultaRealizada -Resultado $sb.Resultado `
            -Motivo $(if ($sb.Resultado -eq 'Ativo') { 'conforme' } else { "não conforme: $($sb.Resultado)" })
        Set-StatusModulo 'Certificados UEFI (inventário)' $(if ($inv.ConsultaRealizada) { 'CONCLUÍDO' } else { 'PARCIAL' }) -Realizado $inv.ConsultaRealizada `
            -Resultado $inv.Estado.Resultado -Evidencias @("UEFICA2023Status=$($inv.Estado.Status)", "AvailableUpdates=$($inv.Estado.AvailableUpdates)", ("eventos atuais: {0}" -f (@($inv.Eventos) -join ',')))

        $fontes = Get-FontesDiagnostico -TPM $tpm -SecureBoot $sb -Certificados $inv -Disco $disco
        $agr = Get-StatusAgregadoDiagnostico -Fontes $fontes
        Set-StatusModulo 'Diagnóstico' $agr.Status -Realizado $agr.Realizado -Resultado $agr.Resultado -Motivo $agr.Motivo `
            -Evidencias @($fontes.Values | ForEach-Object { '{0}: {1} ({2})' -f $_.Rotulo, $_.Estado, $_.Detalhe })
        if (-not $agr.Realizado) { Write-Log ('Diagnóstico INCOMPLETO — {0}.' -f $agr.Motivo) 'AVISO' }

        $Script:Estado.DiagnosticoRodadas = [int]$Script:Estado.DiagnosticoRodadas + 1
        $Script:Estado.Seguranca = [pscustomobject]@{
            RunId = $Script:Estado.RunId; TPM = $tpm; SecureBoot = $sb; CertificadosUEFI = $inv; Disco = $disco
            ColetadoEmUtc = [DateTime]::UtcNow; ColetadoEmSeg = (Get-SegundosMonotonicos); Origem = $Origem
            Rodada = $Script:Estado.DiagnosticoRodadas; Fontes = $fontes; Completo = [bool]$agr.Realizado; Status = $agr.Status
        }
        $tentativa.Concluida = $true
    } catch {
        $tentativa.Erro = Get-ErroDescricao $_
        Write-Log ('Coleta do diagnóstico interrompida: {0}. O painel continua mostrando a consulta anterior, identificada como tal.' -f $tentativa.Erro) 'AVISO'
        throw
    }
    if (-not $Silencioso -and -not $SemResumo) {
        $l = New-Object System.Collections.ArrayList
        [void]$l.Add(@())
        Add-LinhasPainel -Destino $l -Modelo (Get-ModeloPainelAtual) -Largura (Get-DimensoesConsole).Largura -SemDica
        Write-LinhasTela -Linhas $l
    }
    return $Script:Estado.Seguranca
}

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
        } catch { }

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
