# Manutenção Windows Unificada — módulo ManutencaoWindows
# 10g-Executor-Etapas
# 7.10.0 — etapas COM EFEITO do executor da exclusão, extraídas de Remove-UserProfileControlled (comportamento da 7.9.0); carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos
# testes). Só definições: nada é executado ao carregar.
# 7.12.0 — leitura da AUSÊNCIA em três estados por fonte (N1/N2: Get-EstadoLeituraCaminho, Get-LeituraAusenciaPerfil) e a chave
# órfã da ProfileList (Remove-OrphanProfileRegistry, movida de 10e-Executor-Exclusao: é etapa com efeito do mecanismo).

# =============================================================================
#  SEÇÃO 10g — EXECUTOR: ETAPAS COM EFEITO (processos, conta local, remoção do perfil, chave órfã, leitura da ausência, verificação final)
# =============================================================================

function Resolve-ProcessosAlvoExclusao {
    <#
      EFEITO (processos; 7.10 — extraído do executor, comportamento da 7.5): o
      que fazer com processos VIVOS do SID depois da revalidação. AD >9 meses,
      Local >365 dias e a seleção sem backup NUNCA encerram processos; só a
      Local >180 dias (a antiga exclusão assistida) admite o encerramento
      forçado, com ForcarEncerramentoProcessos=true, operador presente e
      "ENCERRAR", e depois uma revalidação COMPLETA. 7.3.4 — a Local >180 dias
      também é SEM backup: o que estiver aberto nesses processos se perde
      (o aviso aparece antes do "ENCERRAR"). Devolve {Liberado, Rev, Motivo}.
    #>
    param($Rev, [string]$Regra, $Usuario, [hashtable]$ArgsRev)
    $nao = { param([string]$M, $R = $Rev) [pscustomobject]@{ Liberado = $false; Rev = $R; Motivo = $M } }
    if (@($Rev.Processos).Count -eq 0) { return [pscustomobject]@{ Liberado = $true; Rev = $Rev; Motivo = '' } }
    $amostra = ($Rev.Processos | Select-Object -First 8 | ForEach-Object { "$($_.Nome)($($_.ProcessId))" }) -join ', '
    Write-Log ("EXCLUSÃO BLOQUEADA: {0} processo(s) do SID {1}: {2}" -f $Rev.Processos.Count, $Usuario.SID, $amostra) 'AVISO'
    $txt = '[PROCESSO] {0} processo(s) do usuário em execução ({1})' -f $Rev.Processos.Count, $amostra
    # 7.5 — só a Local >180 dias (antiga exclusão assistida) admite o encerramento
    # forçado, e apenas com operador; as demais regras nunca.
    if ($Regra -ne 'Local180') { Write-Log 'AD >9 meses, Local >365 dias e a seleção sem backup NUNCA encerram processos. Perfil preservado.' 'SKIP'; return (& $nao ($txt + ' — esta regra nunca encerra processos')) }
    if (-not $Script:Config.ForcarEncerramentoProcessos) { Write-Log 'ForcarEncerramentoProcessos=false — perfil preservado.' 'SKIP'; return (& $nao ($txt + ' — ForcarEncerramentoProcessos=false')) }
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo' -or $Silencioso -or $NaoPausar) {
        Write-Log 'Sem operador presente — encerramento forçado proibido. Perfil preservado.' 'SKIP'; return (& $nao ($txt + ' — sem operador para encerrar'))
    }
    Write-Host ''
    Write-Host '  Opção avançada: encerrar à força os processos deste usuário?' -ForegroundColor Red
    Write-Host '  SEM BACKUP: o que estiver aberto nesses processos será perdido, e o perfil será removido em seguida.' -ForegroundColor Red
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
      7.12 (N1) — a pasta é lida em três estados (Get-EstadoLeituraCaminho): o
      fallback só é acionado com a pasta PRESENTE; ilegível => nenhum fallback,
      com o motivo no log (antes o erro de leitura valia "pasta ausente").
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

        $lpM = if (-not $perfilRemovido) { Get-EstadoLeituraCaminho -Caminho $Usuario.Perfil } else { $null }
        if ($lpM -and $lpM.Estado -eq 'Presente') {
            Write-Log 'Acionando fallback controlado de remoção de perfil...' 'AVISO'
            # O vínculo SID->caminho foi validado na revalidação que antecedeu a
            # remoção oficial; se esta apagou só a chave, o resto é resíduo.
            $fb = Remove-UserProfileFallbackSafely -CaminhoPerfil $Usuario.Perfil -SidEsperado $Usuario.SID -VinculoPreValidado -Tipo $Rev.Tipo
            $Script:Stats.ArquivosRemovidos += $fb.Removidos
            $Script:Stats.ArquivosIgnorados += $fb.Ignorados
            $Script:Stats.EspacoLiberado    += $fb.Bytes
            $perfilRemovido = $fb.Completo
            if (-not $perfilRemovido) { Write-Log 'Fallback não conseguiu remover toda a árvore do perfil.' 'AVISO' }
        } elseif ($lpM -and $lpM.Estado -ne 'Ausente') {
            Write-Log ('Fallback NÃO acionado: a pasta do perfil não pôde ser lida ({0}).' -f $lpM.Motivo) 'AVISO'
        }
    }
    # ---------- registro ----------
    Remove-OrphanProfileRegistry -Usuario $Usuario | Out-Null
    return [pscustomobject]@{ PerfilRemovido = [bool]$perfilRemovido }
}

function Remove-OrphanProfileRegistry {
    <#
      Associação ProfileList ÓRFÃ do perfil tratado — só a chave EXATA
      ProfileList\<SID> (nunca a .bak nem chaves de prefixo parecido): removida
      com o SID e o ProfileImagePath conferidos duas vezes e a pasta do perfil
      AUSENTE; simulação só registra.
      7.12 (N1) — chave e pasta lidas em TRÊS estados (Get-EstadoLeituraCaminho):
      chave ou pasta ILEGÍVEL => a chave é PRESERVADA ($false, motivo no log).
      Antes a leitura negada da pasta valia "pasta ausente" (a associação era
      apagada com a pasta talvez presente) e a da chave, "já removida pelo
      Windows". Movida de 10e-Executor-Exclusao para cá (etapa com efeito do
      executor, chamada só por Invoke-RemocaoPerfilMecanismo).
    #>
    param($Usuario)
    $chave = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$($Usuario.SID)"

    $lc = Get-EstadoLeituraCaminho -Caminho $chave
    if ($lc.Estado -eq 'Ausente') { Write-Log 'ProfileList já removida pelo Windows.' 'OK'; return $true }
    if ($lc.Estado -ne 'Presente') { Write-Log ('Chave PRESERVADA: ProfileList\{0} não pôde ser lida ({1}) — nada é removido.' -f $Usuario.SID, $lc.Motivo) 'AVISO'; return $false }

    $img = $null
    try { $img = (Get-ItemProperty -LiteralPath $chave -Name ProfileImagePath -ErrorAction Stop).ProfileImagePath } catch { <# chave sem ProfileImagePath legível: não confere com o perfil e a chave fica #> }
    $confere = $img -and ((Get-CaminhoNormalizado ([Environment]::ExpandEnvironmentVariables($img))) -ieq (Get-CaminhoNormalizado $Usuario.Perfil))

    if (-not $confere) { Write-Log "Chave PRESERVADA: ProfileImagePath ('$img') não corresponde ao perfil tratado." 'AVISO'; return $false }
    $lp = Get-EstadoLeituraCaminho -Caminho $Usuario.Perfil
    if ($lp.Estado -eq 'Presente') { Write-Log 'Chave PRESERVADA: a pasta do perfil ainda existe (associação não está órfã).' 'AVISO'; return $false }
    if ($lp.Estado -ne 'Ausente') { Write-Log ('Chave PRESERVADA: a pasta do perfil não pôde ser lida ({0}) — a associação não é tratada como órfã.' -f $lp.Motivo) 'AVISO'; return $false }

    if ($Script:Estado.Simulacao) { Write-Log "[SIMULAÇÃO] Chave órfã seria removida: ProfileList\$($Usuario.SID)" 'SIM'; return $true }
    if (-not (Assert-OperationAllowed -Operacao Registro -Tipo $Usuario.Tipo)) { return $false }

    # Revalidação IMEDIATA (as três condições são relidas no instante do Remove-Item)
    try {
        $lc2 = Get-EstadoLeituraCaminho -Caminho $chave
        if ($lc2.Estado -eq 'Ausente') { Write-Log 'Chave já não existe (removida entre a verificação e a exclusão).' 'OK'; return $true }
        if ($lc2.Estado -ne 'Presente') { throw ('a chave não pôde ser relida: {0}' -f $lc2.Motivo) }
        $imgAgora = (Get-ItemProperty -LiteralPath $chave -Name ProfileImagePath -ErrorAction Stop).ProfileImagePath
        $confereAgora = $imgAgora -and ((Get-CaminhoNormalizado ([Environment]::ExpandEnvironmentVariables($imgAgora))) -ieq (Get-CaminhoNormalizado $Usuario.Perfil))
        if (-not $confereAgora) { Write-Log 'ABORTADO: ProfileImagePath mudou entre a verificação e a exclusão da chave.' 'ERRO'; return $false }
        $lp2 = Get-EstadoLeituraCaminho -Caminho $Usuario.Perfil
        if ($lp2.Estado -eq 'Presente') { Write-Log 'ABORTADO: a pasta do perfil reapareceu; a chave não está órfã.' 'ERRO'; return $false }
        if ($lp2.Estado -ne 'Ausente') { throw ('a pasta do perfil não pôde ser relida: {0}' -f $lp2.Motivo) }
        $padraoChave = [regex]::Escape("ProfileList\$($Usuario.SID)") + '$'
        if ($chave -notmatch $padraoChave) { Write-Log 'ABORTADO: caminho de chave não corresponde exatamente ao SID tratado.' 'ERRO'; return $false }
    } catch { Write-Log ('ABORTADO: revalidação da chave falhou ({0}).' -f (Get-ErroDescricao $_)) 'ERRO'; return $false }

    try {
        Remove-Item -LiteralPath $chave -Recurse -Force -ErrorAction Stop
        Write-Log "Chave órfã removida (SID conferido, ProfileImagePath conferido, pasta ausente): ProfileList\$($Usuario.SID)" 'OK'
        return $true
    } catch { Write-Log ('Falha ao remover a chave órfã: {0}' -f (Get-ErroDescricao $_)) 'ERRO'; return $false }
}

function Get-EstadoLeituraCaminho {
    <#
      EFEITO (leitura; 7.12, N1): presença de UM caminho — pasta do perfil ou
      chave do Registro — em TRÊS estados: Presente | Ausente | Desconhecido.
      Test-Path com -ErrorAction Stop e catch LOCAL: erro de leitura (acesso
      negado, E/S, provedor) é Desconhecido, NUNCA "ausente", qualquer que seja
      $ErrorActionPreference (antes "-not (Test-Path ...)" transformava o erro
      não terminante da preferência Continue em ausência confirmada; com Stop,
      em exceção). Caminho vazio: Desconhecido. Nada é alterado.
      Devolve {Estado, Caminho, Motivo}.
    #>
    param([AllowEmptyString()][string]$Caminho)
    if (-not $Caminho) { return [pscustomobject]@{ Estado = 'Desconhecido'; Caminho = $Caminho; Motivo = 'caminho não informado' } }
    try {
        $v = @(Test-Path -LiteralPath $Caminho -ErrorAction Stop)
        return [pscustomobject]@{ Estado = $(if ($v -contains $true) { 'Presente' } else { 'Ausente' }); Caminho = $Caminho; Motivo = $null }
    } catch {
        return [pscustomobject]@{ Estado = 'Desconhecido'; Caminho = $Caminho; Motivo = ('leitura falhou: {0}' -f (Get-ErroDescricao $_)) }
    }
}

function Get-LeituraAusenciaPerfil {
    <#
      EFEITO (leitura; 7.12, N1/N2/R1): leitura ÚNICA e diagnosticável da
      AUSÊNCIA de um perfil local, por FONTE, em três estados (Presente |
      Ausente | Desconhecido):
        Perfil    Win32_UserProfile pelo SID (-ErrorAction Stop; erro => Desconhecido)
        Pasta     o caminho do perfil
        Chave     HKLM\...\ProfileList\<SID>
        ChaveBak  HKLM\...\ProfileList\<SID>.bak — a chave EXATA do mesmo SID
                  (nunca enumeração nem busca por prefixo); o inventário já a
                  trata como resíduo do SID ([INVENTARIO_BAK])
      Completa = TODAS as fontes Ausente; resíduo (Presente) ou leitura
      Desconhecida => $false, com uma linha por fonte em Motivos. Só lê: nada é
      removido (a .bak nunca é apagada automaticamente). Os adaptadores
      Test-PosCondicaoExclusaoPerfil (executor) e Get-PosCondicaoPerfil
      (relatório) mantêm os seus contratos e consomem Completa/Fontes — nunca o
      objeto como booleano. Devolve {Completa, Fontes, Motivos}.
    #>
    param([string]$Sid, [string]$Caminho)
    $raiz = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'
    $f = [ordered]@{}
    $prov = "Win32_UserProfile SID='$Sid'"
    if (-not $Sid) { $f.Perfil = [pscustomobject]@{ Estado = 'Desconhecido'; Caminho = $prov; Motivo = 'SID não informado' } }
    else {
        try {
            $p = @(Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$Sid'" -ErrorAction Stop | Where-Object { $_ })
            $f.Perfil = [pscustomobject]@{ Estado = $(if ($p.Count) { 'Presente' } else { 'Ausente' }); Caminho = $prov; Motivo = $null }
        } catch { $f.Perfil = [pscustomobject]@{ Estado = 'Desconhecido'; Caminho = $prov; Motivo = ('consulta falhou: {0}' -f (Get-ErroDescricao $_)) } }
    }
    $f.Pasta = Get-EstadoLeituraCaminho -Caminho $Caminho
    $f.Chave = Get-EstadoLeituraCaminho -Caminho $(if ($Sid) { '{0}\{1}' -f $raiz, $Sid } else { '' })
    $f.ChaveBak = Get-EstadoLeituraCaminho -Caminho $(if ($Sid) { '{0}\{1}.bak' -f $raiz, $Sid } else { '' })
    $rot = @{ Perfil = 'perfil no provedor (Win32_UserProfile)'; Pasta = 'pasta do perfil'; Chave = 'ProfileList\<SID>'; ChaveBak = 'ProfileList\<SID>.bak' }
    $mot = @(foreach ($k in @($f.Keys)) {
        $x = $f[$k]
        if ($x.Estado -eq 'Presente') { '[POSCONDICAO] {0} PRESENTE ({1}){2}' -f $rot[$k], $x.Caminho, $(if ($k -eq 'ChaveBak') { ' — resíduo do mesmo SID; não é removido automaticamente' } else { '' }) }
        elseif ($x.Estado -ne 'Ausente') { '[POSCONDICAO_INDET] {0}: leitura DESCONHECIDA — {1}' -f $rot[$k], $x.Motivo }
    })
    return [pscustomobject][ordered]@{ Completa = ($mot.Count -eq 0); Fontes = [pscustomobject]$f; Motivos = @($mot) }
}

function Test-PosCondicaoExclusaoPerfil {
    <#
      EFEITO (leitura; 7.10 — extraído do executor): verificação FINAL e
      independente depois da remoção — perfil no provedor, pasta e ProfileList
      ausentes; conta local AUSENTE nas regras que a removem, ou PRESERVADA na
      seleção sem backup; identidade corporativa preservada. Devolve {Ok}.
      7.12 (N1/N2) — as fontes do perfil vêm do leitor ÚNICO
      Get-LeituraAusenciaPerfil (três estados, -ErrorAction Stop e catch local;
      inclui a chave EXATA ProfileList\<SID>.bak): leitura negada de pasta,
      Registro ou CIM e resíduo .bak deixam Ok=$false, nunca "ausente". O
      retorno ganha Fontes (estado por fonte) e Motivos; Ok continua o campo da
      decisão. O log diz "desconhecido" para a fonte que não pôde ser lida.
    #>
    param($Usuario, $Rev, [string]$Regra, [bool]$IdentidadeCorporativaPreservada = $true)
    $lei = Get-LeituraAusenciaPerfil -Sid "$($Usuario.SID)" -Caminho "$($Usuario.Perfil)"
    $f = $lei.Fontes
    $tx = { param($e) switch ("$e") { 'Ausente' { 'True' } 'Presente' { 'False' } default { 'desconhecido' } } }
    $mot = New-Object System.Collections.ArrayList
    foreach ($m in @($lei.Motivos)) { [void]$mot.Add("$m") }
    if ($Rev.Tipo -eq 'Local' -and $Regra -eq 'SemBackupSelecao') {
        $vContaPreservada = $null
        try { $vContaPreservada = [bool](Get-CimInstance -ClassName Win32_UserAccount -Filter "LocalAccount=True AND SID='$($Usuario.SID)'" -ErrorAction Stop) } catch { <# conta local ilegível: a pós-condição fica sem prova ($null) #> }
        $ok = $lei.Completa
        $linha = 'Verificação final (seleção sem backup, conta local) — perfil ausente: {0} | pasta ausente: {1} | ProfileList ausente: {2} | ProfileList .bak ausente: {3} | conta local preservada: {4}' -f `
            (& $tx $f.Perfil.Estado), (& $tx $f.Pasta.Estado), (& $tx $f.Chave.Estado), (& $tx $f.ChaveBak.Estado), $(if ($null -eq $vContaPreservada) { 'não verificável' } else { $vContaPreservada })
    } elseif ($Rev.Tipo -eq 'Local') {
        $vConta = $true
        try { $vConta = -not (Get-CimInstance -ClassName Win32_UserAccount -Filter "LocalAccount=True AND SID='$($Usuario.SID)'" -ErrorAction Stop) } catch { $vConta = $false }
        if (-not $vConta) { [void]$mot.Add('[POSCONDICAO] conta local PRESENTE ou não verificável por SID') }
        $ok = $vConta -and $lei.Completa
        $linha = 'Verificação final (conta local) — conta ausente: {0} | perfil ausente: {1} | pasta ausente: {2} | ProfileList ausente: {3} | ProfileList .bak ausente: {4}' -f `
            $vConta, (& $tx $f.Perfil.Estado), (& $tx $f.Pasta.Estado), (& $tx $f.Chave.Estado), (& $tx $f.ChaveBak.Estado)
    } else {
        if (-not $IdentidadeCorporativaPreservada) { [void]$mot.Add('[POSCONDICAO] identidade corporativa não confirmada como preservada') }
        $ok = $IdentidadeCorporativaPreservada -and $lei.Completa
        $linha = 'Verificação final ({0}) — identidade corporativa preservada: {1} | perfil local ausente: {2} | pasta ausente: {3} | ProfileList local ausente: {4} | ProfileList local .bak ausente: {5}' -f `
            $Rev.Tipo, $IdentidadeCorporativaPreservada, (& $tx $f.Perfil.Estado), (& $tx $f.Pasta.Estado), (& $tx $f.Chave.Estado), (& $tx $f.ChaveBak.Estado)
    }
    Write-Log ('{0}{1}' -f $linha, $(if (-not $ok -and $mot.Count) { ' — ' + (@($mot) -join ' / ') } else { '' })) $(if ($ok) { 'OK' } else { 'AVISO' })
    return [pscustomobject][ordered]@{ Ok = [bool]$ok
        Fontes = [pscustomobject][ordered]@{ Perfil = "$($f.Perfil.Estado)"; Pasta = "$($f.Pasta.Estado)"; Chave = "$($f.Chave.Estado)"; ChaveBak = "$($f.ChaveBak.Estado)" }
        Motivos = @($mot) }
}
