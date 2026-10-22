# Manutenção Windows Unificada — módulo ManutencaoWindows
# 10e-Executor-Exclusao
# 7.9.1 — parte de 10-Selecao-Backup-Exclusao da 7.9.0, dividido por responsabilidade (só MOVE
# definições: o texto de cada função é o da 7.9.0); carregado pelo
# ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é
# executado ao carregar.

# =============================================================================
#  SEÇÃO 10e — EXECUTOR DA EXCLUSÃO (revalidação imediata, remoção controlada, órfãos, conta sem perfil)
# =============================================================================

function Get-ProcessosPorSid {
    <#
      7.3.0 — retorna SEMPRE um objeto:
        Confiavel  : $true só quando todos os donos relevantes foram determinados
        Processos  : @(...) — vazio é "zero processos", não falha
        Erro       : descrição quando Confiavel = $false
      Antes a função devolvia um array vazio pelo pipeline, que chegava ao
      chamador como $null e era confundido com falha de consulta.
      Processo que terminou durante a consulta é ignorado; acesso negado a um
      processo que continua vivo torna o resultado não confiável.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid)

    $lista = New-Object System.Collections.ArrayList
    $procs = $null
    try { $procs = @(Get-CimInstance -ClassName Win32_Process -ErrorAction Stop | Where-Object { $_.ProcessId -gt 4 }) }
    catch {
        return [pscustomobject]@{ Confiavel = $false; Processos = @(); Erro = ('enumeração de processos falhou: {0}' -f (Get-ErroDescricao $_)) }
    }

    $indeterminados = 0
    foreach ($pr in $procs) {
        $dono = $null
        try { $dono = Invoke-CimMethod -InputObject $pr -MethodName GetOwnerSid -ErrorAction Stop }
        catch {
            if (-not (Get-Process -Id $pr.ProcessId -ErrorAction SilentlyContinue)) { continue }   # terminou
            $indeterminados++; continue
        }
        if ($null -eq $dono -or $dono.ReturnValue -ne 0) {
            if (-not (Get-Process -Id $pr.ProcessId -ErrorAction SilentlyContinue)) { continue }
            $indeterminados++; continue
        }
        if ($dono.Sid -eq $Sid) { [void]$lista.Add([pscustomobject]@{ Nome = $pr.Name; ProcessId = $pr.ProcessId }) }
    }

    if ($indeterminados -gt 0) {
        return [pscustomobject]@{ Confiavel = $false; Processos = @($lista); Erro = ('{0} processo(s) vivo(s) com proprietário indeterminado' -f $indeterminados) }
    }
    return [pscustomobject]@{ Confiavel = $true; Processos = @($lista); Erro = $null }
}

function Invoke-RevalidacaoImediata {
    <#
      Reconsulta TUDO no instante da exclusão e REFAZ A DECISÃO ÚNICA
      (Get-DecisaoPoliticaPerfil). Dados coletados minutos antes não são
      reaproveitados; AD sem cache. Qualquer divergência => ABORTA o alvo.
      7.5 — -Regra é a regra do PLANO (ou do nome de política antigo): se a
      regra efetiva agora for OUTRA, o alvo é abortado para replanejamento
      ([REPLANEJAR]) — nunca se executa uma regra diferente da confirmada
      (uma remoção confirmada COM backup jamais vira remoção sem backup).
      7.9 — SemBackupSelecao: evidência NOVA da própria regra (uso local,
      proteções, presença no AD e privilégio SEM cache), decisão no contexto
      SemBackupSelecao e o MESMO critério confirmado (-Ramo: Local364 ou
      Local270ForaAD). Critério diferente, ausente ou não sustentado =>
      abortado; nunca se aplica outra regra ou outro critério.
      7.11 (Q2) — a fotografia do perfil RELIDA pela integridade (Loaded,
      Special, último uso, SID, caminho) é comparada com a que sustentou a
      decisão: divergência => ABORTADO [PERFIL_ALTERADO]; aprovada, o executor
      recebe a fotografia ATUAL (a da última releitura), não a da primeira.
      7.11.1 (D2) — o aborto "perfil não existe mais" registra a etapa
      PerfilAusente no -Diagnostico: o executor confere a ausência COMPLETA
      (pós-condição independente) antes de tratá-lo como "já ausente".
    #>
    param($Usuario, [int]$Dias, [string]$Regra = '', [string]$Ramo = '',
          # 7.10 (F3) — diagnóstico OPCIONAL do chamador: cada aborto registra a etapa e o motivo (o retorno continua $null)
          [hashtable]$Diagnostico = $null)
    $abortar = { param([string]$Mensagem, [string]$Nivel = 'ERRO', [string]$Etapa = 'Revalidacao')
        Write-Log $Mensagem $Nivel
        if ($null -ne $Diagnostico) {
            if (-not $Diagnostico.ContainsKey('Motivos') -or $null -eq $Diagnostico.Motivos) { $Diagnostico.Motivos = New-Object System.Collections.ArrayList }
            [void]$Diagnostico.Motivos.Add($Mensagem); $Diagnostico.Etapa = $Etapa
        } }
    if (-not $Regra) { $Regra = ConvertTo-RegraPerfil $Script:Estado.PoliticaAtiva }
    $Regra = ConvertTo-RegraPerfil $Regra
    $rot = $Script:RotulosRegra[$Regra]

    Write-Log ('Revalidando dados críticos no momento da execução (regra {0})...' -f $rot) 'INFO'

    if (-not (Test-Administrator)) { & $abortar 'ABORTADO: privilégios administrativos ausentes agora.' 'ERRO'; return $null }
    $travas = Get-DecisaoAutorizacaoExclusao -Politica $Regra
    if (-not $travas.Autorizado) { & $abortar ("ABORTADO: trava de exclusão ativa para a regra '{0}': {1}" -f $rot, ($travas.Motivos -join ' / ')) 'ERRO'; return $null }
    if ($Script:Estado.DestrutivoBloqueado) { & $abortar 'ABORTADO: operações destrutivas travadas.' 'ERRO'; return $null }

    # 1) contexto atual
    $sidAtual = $null
    try { $sidAtual = ([Security.Principal.WindowsIdentity]::GetCurrent()).User.Value } catch { }
    if (-not $sidAtual) { & $abortar 'ABORTADO: não foi possível determinar o SID do contexto atual.' 'ERRO'; return $null }
    $Script:Ambiente.UsuarioSID = $sidAtual

    # 2) perfil atual
    $perfil = $null
    try { $perfil = Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$($Usuario.SID)'" -ErrorAction Stop } catch { }
    if (-not $perfil) { & $abortar 'ABORTADO: perfil não existe mais (removido por outro processo).' 'AVISO' 'PerfilAusente'; return $null }   # 7.11.1 (D2) — etapa própria
    if ((Get-CaminhoNormalizado $perfil.LocalPath) -ine (Get-CaminhoNormalizado $Usuario.Perfil)) {
        & $abortar 'ABORTADO: o caminho do perfil mudou desde a seleção.' 'ERRO'; return $null
    }

    # 3) sessões, grupos, contas e identidade — tudo relido agora
    $null = Update-SessoesAmbiente
    $admins       = Get-SidsAdministradores
    $contasLocais = Get-ContasLocaisMap
    $machineSid   = Get-MachineSid
    $tipoAgora    = Get-TipoIdentidade -Sid $Usuario.SID -ContasLocais $contasLocais -MachineSid $machineSid
    if ($tipoAgora -ne $Usuario.Tipo) {
        & $abortar ("ABORTADO: tipo de identidade mudou ({0} -> {1})." -f $Usuario.Tipo, $tipoAgora) 'ERRO'; return $null
    }

    # 3b) evidência temporal: se expirou, é recoletada AGORA; sem ela não há exclusão por idade
    if (-not (Test-ReferenciaTemporalVigente)) {
        Write-Log 'Evidência temporal expirada ou ausente — revalidando o relógio antes da exclusão.' 'INFO'
        $null = Test-ReferenciaTemporal -Perfis @($perfil)
        if (-not (Test-ReferenciaTemporalVigente)) {
            & $abortar ('ABORTADO [RELOGIO]: {0}' -f $Script:Estado.MotivoReferenciaTemporal) 'ERRO'; return $null
        }
    }
    $ref = Get-ReferenciaTemporalDecisao

    # 7.9 — seleção sem backup: evidência e decisão da regra própria; caminho e processos como nas demais
    if ($Regra -eq 'SemBackupSelecao') {
        if ($Ramo -notin @('Local364', 'Local270ForaAD')) { & $abortar ('ABORTADO [REPLANEJAR]: critério confirmado da seleção sem backup ausente ou inválido ("{0}").' -f $Ramo) 'ERRO'; return $null }
        $depsS = Get-DependenciasDeContas
        $prazoAnteriorS = $Script:PrazoAvaliacaoADSeg
        if ($null -eq $prazoAnteriorS) { $Script:PrazoAvaliacaoADSeg = (Get-SegundosMonotonicos) + 60 * [Math]::Max(1, [int]$Script:Config.TempoMaximoAvaliacaoADMinutos) }
        try {
            # SEM -CacheAD: presença e privilégio são reconsultados agora (nada da rodada de avaliação é reaproveitado)
            $evS = Get-EvidenciaPerfilSelecao -Perfil $perfil -Admins $admins -ContasLocais $contasLocais -MachineSid $machineSid -Dependencias $depsS -Referencia $ref -ConsultarAD
        } finally { $Script:PrazoAvaliacaoADSeg = $prazoAnteriorS }
        $permS = Get-AutorizacaoRegra -Regra 'SemBackupSelecao' -Tipo $tipoAgora -Config $Script:Config -ModoEfetivo $Script:Estado.ModoEfetivo -DestrutivoBloqueado ([bool]$Script:Estado.DestrutivoBloqueado)
        $decS = Get-DecisaoPoliticaPerfil -Evidencia $evS -Referencia $ref -Permissoes ([pscustomobject]@{ SemBackupSelecao = $permS }) -Contexto 'SemBackupSelecao'
        if (@($decS.Protecoes).Count) { & $abortar ('ABORTADO na revalidação: {0}' -f (@($decS.Protecoes) -join ' / ')) 'ERRO'; return $null }
        if (-not $decS.Ramo) { & $abortar ('ABORTADO na revalidação: a seleção sem backup não se sustenta mais — {0}' -f (@($decS.Motivos) -join ' / ')) 'AVISO'; return $null }
        if ($decS.Ramo -ne $Ramo) { & $abortar ('ABORTADO [REPLANEJAR]: o critério mudou de {0} para {1} desde a confirmação — reavalie o alvo (nenhum outro critério é aplicado).' -f $Ramo, $decS.Ramo) 'AVISO'; return $null }
        if ($decS.Estado -ne 'Autorizado') { & $abortar ('ABORTADO na revalidação: {0}' -f (@($decS.Motivos) -join ' / ')) 'ERRO'; return $null }
        if (-not (Assert-CaminhoPerfil -Caminho $perfil.LocalPath -SidEsperado $Usuario.SID)) { & $abortar '[CAMINHO] caminho/ProfileList do perfil não conferem com o SID (detalhe no log)' 'ERRO'; return $null }
        $procsS = Get-ProcessosPorSid -Sid $Usuario.SID
        if (-not $procsS.Confiavel) { & $abortar ('ABORTADO: processos do usuário não verificáveis ({0}).' -f $procsS.Erro) 'ERRO'; return $null }
        # 7.10 (F1) — integridade do ALVO reaplicada com as fontes relidas AGORA (contrato comum da avaliação:
        # .bak, outro SID no mesmo caminho, SID duplicado, provedor × ProfileList × pasta, fonte incompleta). Por ÚLTIMO.
        $integ = Get-IntegridadeAlvoAtual -Sid $Usuario.SID -Caminho $Usuario.Perfil
        if (-not $integ.Integro) { & $abortar ('ABORTADO [INVENTARIO]: o inventário atual não confirma o alvo ({0}) — {1}' -f $integ.Estado, (@($integ.Motivos) -join ' / ')) 'ERRO' 'Integridade'; return $null }
        # 7.11 (Q2) — a leitura da integridade é a MAIS RECENTE do perfil: o que ela viu precisa ser o que sustentou a decisão
        $atualS = if ($integ.PSObject.Properties['PerfilAtual']) { $integ.PerfilAtual } else { $null }
        $divS = @(Get-DivergenciasPerfilAtual -Anterior $perfil -Atual $atualS -AgoraUtc ([datetime]$ref.AgoraUtc))
        if ($divS.Count) { & $abortar ('ABORTADO [PERFIL_ALTERADO]: o perfil mudou desde a leitura que sustentou a decisão — {0}' -f ($divS -join ' / ')) 'ERRO' 'Integridade'; return $null }
        $perfil = $atualS
        Write-Log ('Revalidação aprovada ({0}, critério {1}): SID, identidade, privilégios, sessão, caminho, inventário (provedor × ProfileList × pasta) e idade conferem{2}.' -f $rot, $decS.Ramo, $(if ($evS.ADConsultado) { '; presença e privilégio no AD reconsultados sem cache' } else { '' })) 'OK'
        return [pscustomobject]@{ Perfil = $perfil; Processos = @($procsS.Processos); Uso = $evS.Uso; Tipo = $tipoAgora; ContasLocais = $contasLocais
                                  EvidenciaAD = $null; LimiteUtc = $null; Decisao = $decS; PrivilegioAD = $evS.PrivilegioAD; PresencaAD = $evS.PresencaAD }
    }

    # 4) evidências frescas: uso local, proteções e — conta de domínio — AD SEM cache
    $uso = Get-UltimoUsoPerfil -Perfil $perfil -ContasLocais $contasLocais
    $loc = Get-AvaliacaoUsoLocal -Uso $uso -AgoraUtc $ref.AgoraUtc
    $deps = Get-DependenciasDeContas
    $privAD = $null; $evidAD = $null; $limiteUtc = Get-LimiteInatividadeMesesUtc -AgoraUtc ([datetime]$ref.AgoraUtc)
    # 7.8 (QA-05) — a revalidação tem PRAZO próprio (TempoMaximoAvaliacaoADMinutos, por alvo) quando não há rodada
    # ativa: antes ela consultava o AD sem teto nenhum. Prazo esgotado ou ESC => AD indeterminado => alvo abortado.
    $prazoAnterior = $Script:PrazoAvaliacaoADSeg
    if ($null -eq $prazoAnterior) { $Script:PrazoAvaliacaoADSeg = (Get-SegundosMonotonicos) + 60 * [Math]::Max(1, [int]$Script:Config.TempoMaximoAvaliacaoADMinutos) }
    try {
        if ($tipoAgora -eq 'Domínio') { $privAD = Get-PrivilegioContaAD -Sid $Usuario.SID }
        $prot = @(Get-MotivosProtecaoPerfil -Perfil $perfil -Admins $admins -ContasLocais $contasLocais -MachineSid $machineSid -Dependencias $deps -Tipo $tipoAgora -PrivilegioAD $privAD)
        # atividade no AD: a AD >9 meses depende dela e ela PRECEDE a Local >180 dias (a
        # Local >365 dias tem a maior precedência e dispensa a consulta). Alvo já
        # bloqueado por proteção não precisa da consulta — ele é abortado de qualquer forma.
        if ($tipoAgora -eq 'Domínio' -and $Regra -ne 'Local365' -and $prot.Count -eq 0) {
            $evidAD = Get-EvidenciaAtividadeAD -Sid $Usuario.SID -LimiteUtc $limiteUtc -AgoraUtc ([datetime]$ref.AgoraUtc)
        }
    } finally { $Script:PrazoAvaliacaoADSeg = $prazoAnterior }
    $ev = [pscustomobject]@{ Tipo = $tipoAgora; SemPerfil = $false; Local = $loc; AD = $(if ($evidAD) { $evidAD.Avaliacao } else { $null }); Protecoes = $prot }
    $dec = Get-DecisaoPoliticaPerfil -Evidencia $ev -Referencia $ref -Permissoes (Get-PermissoesPoliticas -Tipo $tipoAgora) -Escopo $Regra

    # 5) proteção nova (administrador, sessão, processo de dependência...) vem PRIMEIRO no motivo;
    #    depois, mesma decisão do plano? regra diferente => replanejar
    if (@($dec.Protecoes).Count) { & $abortar ("ABORTADO na revalidação: {0}" -f (@($dec.Protecoes) -join ' / ')) 'ERRO'; return $null }
    if ($dec.Regra -ne $Regra) {
        if ($dec.Regra -eq 'Nenhuma') { & $abortar ("ABORTADO na revalidação: a regra {0} não se sustenta mais — {1}" -f $rot, (@($dec.Motivos) -join ' / ')) 'AVISO' }
        else {
            & $abortar ("ABORTADO [REPLANEJAR]: a regra efetiva mudou de {0} para {1} desde a confirmação{2} — reavalie o alvo." -f $rot, $dec.Rotulo,
                $(if ($Regra -eq 'Local180') { ' (uma remoção confirmada COM backup nunca vira remoção sem backup)' } else { '' })) 'AVISO'
        }
        return $null
    }
    if ($dec.Estado -ne 'Autorizado') { & $abortar ("ABORTADO na revalidação: {0}" -f (@($dec.Motivos) -join ' / ')) 'ERRO'; return $null }

    # 6) caminho + ProfileList
    if (-not (Assert-CaminhoPerfil -Caminho $perfil.LocalPath -SidEsperado $Usuario.SID)) { & $abortar '[CAMINHO] caminho/ProfileList do perfil não conferem com o SID (detalhe no log)' 'ERRO'; return $null }

    # 7) processos por SID
    $procs = Get-ProcessosPorSid -Sid $Usuario.SID
    if (-not $procs.Confiavel) { & $abortar ('ABORTADO: processos do usuário não verificáveis ({0}).' -f $procs.Erro) 'ERRO'; return $null }

    Write-Log ('Revalidação aprovada ({0}): SID, identidade, privilégios, sessão, caminho, ProfileList e idade conferem{1}.' -f $rot, $(if ($evidAD -or $privAD) { '; AD reconsultado sem cache' } else { '' })) 'OK'
    return [pscustomobject]@{ Perfil = $perfil; Processos = @($procs.Processos); Uso = $uso; Tipo = $tipoAgora; ContasLocais = $contasLocais
                              EvidenciaAD = $evidAD; LimiteUtc = $limiteUtc; Decisao = $dec; PrivilegioAD = $privAD }
}

function Remove-OrphanProfileRegistry {
    param($Usuario)
    $chave = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$($Usuario.SID)"

    if (-not (Test-Path -LiteralPath $chave)) { Write-Log 'ProfileList já removida pelo Windows.' 'OK'; return $true }

    $img = $null
    try { $img = (Get-ItemProperty -LiteralPath $chave -Name ProfileImagePath -ErrorAction Stop).ProfileImagePath } catch { }
    $confere = $img -and ((Get-CaminhoNormalizado ([Environment]::ExpandEnvironmentVariables($img))) -ieq (Get-CaminhoNormalizado $Usuario.Perfil))

    if (-not $confere)                              { Write-Log "Chave PRESERVADA: ProfileImagePath ('$img') não corresponde ao perfil tratado." 'AVISO'; return $false }
    if (Test-Path -LiteralPath $Usuario.Perfil)     { Write-Log 'Chave PRESERVADA: a pasta do perfil ainda existe (associação não está órfã).' 'AVISO'; return $false }

    if ($Script:Estado.Simulacao) { Write-Log "[SIMULAÇÃO] Chave órfã seria removida: ProfileList\$($Usuario.SID)" 'SIM'; return $true }
    if (-not (Assert-OperationAllowed -Operacao Registro -Tipo $Usuario.Tipo)) { return $false }

    # Revalidação IMEDIATA (as três condições são relidas no instante do Remove-Item)
    try {
        if (-not (Test-Path -LiteralPath $chave)) { Write-Log 'Chave já não existe (removida entre a verificação e a exclusão).' 'OK'; return $true }
        $imgAgora = (Get-ItemProperty -LiteralPath $chave -Name ProfileImagePath -ErrorAction Stop).ProfileImagePath
        $confereAgora = $imgAgora -and ((Get-CaminhoNormalizado ([Environment]::ExpandEnvironmentVariables($imgAgora))) -ieq (Get-CaminhoNormalizado $Usuario.Perfil))
        if (-not $confereAgora) { Write-Log 'ABORTADO: ProfileImagePath mudou entre a verificação e a exclusão da chave.' 'ERRO'; return $false }
        if (Test-Path -LiteralPath $Usuario.Perfil) { Write-Log 'ABORTADO: a pasta do perfil reapareceu; a chave não está órfã.' 'ERRO'; return $false }
        $padraoChave = [regex]::Escape("ProfileList\$($Usuario.SID)") + '$'
        if ($chave -notmatch $padraoChave) { Write-Log 'ABORTADO: caminho de chave não corresponde exatamente ao SID tratado.' 'ERRO'; return $false }
    } catch { Write-Log ('ABORTADO: revalidação da chave falhou ({0}).' -f (Get-ErroDescricao $_)) 'ERRO'; return $false }

    try {
        Remove-Item -LiteralPath $chave -Recurse -Force -ErrorAction Stop
        Write-Log "Chave órfã removida (SID conferido, ProfileImagePath conferido, pasta ausente): ProfileList\$($Usuario.SID)" 'OK'
        return $true
    } catch { Write-Log ('Falha ao remover a chave órfã: {0}' -f (Get-ErroDescricao $_)) 'ERRO'; return $false }
}

function Remove-UserProfileControlled {
    <#
      Fluxo completo de exclusão de UM perfil. Qualquer dúvida => aborta.
      7.5 — a REGRA do alvo vem do plano (-Decisao, da decisão única) ou, em
      chamada direta, de -Politica (nomes antigos: Manual -> Local180,
      Inativos365 -> Local365, Inativos9MesesAD -> AD9Meses). Durante a execução
      $Script:Estado.PoliticaAtiva = regra, para que autorização, revalidação e
      Assert-OperationAllowed avaliem as travas DELA. Chamar o executor
      diretamente não pula nada: a decisão é REFEITA do zero antes da primeira
      mutação, depois do backup e na revalidação final; regra diferente da
      confirmada => ABORTA ([REPLANEJAR]). O backup é o da REGRA: Local180
      sempre (falha => nenhuma remoção); AD9Meses e Local365 nunca chamam o
      backup, mesmo com chaves legadas ligadas.
      7.9 — SemBackupSelecao (seleção interativa): remove SÓ o perfil, SEM
      backup; a conta local é PRESERVADA (nunca é removida por esta regra) e
      nenhum processo é encerrado. O critério confirmado (Ramo da decisão ou
      do alvo) é exigido em cada revalidação; -Politica SemBackupSelecao nunca
      executa outra regra, qualquer que seja a -Decisao recebida.
      7.10 (F3) — -Resultado (opcional): a hashtable do chamador recebe o
      resultado TIPADO por etapa (New-ResultadoExclusaoAlvo), preenchido à medida
      que o fluxo avança — inclusive se uma exceção o interromper (a etapa em
      andamento fica Erro e a exceção segue para o chamador, como antes). O
      retorno continua [bool]; as etapas com efeito estão em 10g-Executor-Etapas.
      7.11.1 (D2) — perfil que JÁ NÃO EXISTIA antes de qualquer efeito (a
      revalidação aborta com "perfil não existe mais") e cuja pós-condição
      INDEPENDENTE confirma tudo ausente — perfil, pasta, ProfileList e, nas
      regras que a removem, a conta local — termina como sucesso idempotente
      JaAusente ($true, efeito NÃO iniciado, nenhum alvo abortado), como a conta
      que já não existia em Remove-ContaLocalSemPerfil. Antes ele virava
      "Abortado na revalidação — preservado" (SUCESSO PARCIAL, código 4) com a
      pós-condição dizendo o contrário. Resíduo (pasta, chave ou conta) =>
      aborto, como antes. Nada é executado nesse caminho.
    #>
    param($Usuario, [int]$Dias,
          [ValidateSet('Manual', 'Inativos365', 'Inativos9MesesAD', 'Local180', 'AD9Meses', 'Local365', 'SemBackupSelecao')][string]$Politica = 'Manual',
          $Decisao = $null,
          [hashtable]$Resultado = $null)

    $regra = if ($Decisao -and $Decisao.Regra -and "$($Decisao.Regra)" -ne 'Nenhuma') { ConvertTo-RegraPerfil "$($Decisao.Regra)" } else { ConvertTo-RegraPerfil $Politica }
    if ($Politica -eq 'SemBackupSelecao') { $regra = 'SemBackupSelecao' }   # 7.9 — nunca vira outra regra
    $ramo = ''
    if ($regra -eq 'SemBackupSelecao') {
        if ($Decisao -and $Decisao.PSObject.Properties['Ramo'] -and $Decisao.Ramo) { $ramo = "$($Decisao.Ramo)" }
        elseif ($Usuario -and $Usuario.PSObject.Properties['Ramo'] -and $Usuario.Ramo) { $ramo = "$($Usuario.Ramo)" }
    }
    # -Ramo só na regra da seleção: as demais regras chamam a revalidação como antes
    $argsRev = @{ Usuario = $Usuario; Dias = $Dias; Regra = $regra }
    if ($regra -eq 'SemBackupSelecao') { $argsRev.Ramo = $ramo }
    # 7.10 (F3) — motivo de cada aborto da revalidação (só se a revalidação em uso aceitar o diagnóstico)
    $diag = @{ Motivos = (New-Object System.Collections.ArrayList) }
    $cmdRev = Get-Command -Name Invoke-RevalidacaoImediata -ErrorAction SilentlyContinue
    if ($cmdRev -and $cmdRev.Parameters -and $cmdRev.Parameters.ContainsKey('Diagnostico')) { $argsRev.Diagnostico = $diag }
    $res = New-ResultadoExclusaoAlvo -Destino $Resultado -Sid "$($Usuario.SID)" -Regra $regra -Ramo $ramo -Simulacao ([bool]$Script:Estado.Simulacao) -ComBackup ($regra -eq 'Local180')
    $revalidar = { $res.EtapaAtual = 'Revalidacao'; $diag.Etapa = $null; Invoke-RevalidacaoImediata @argsRev }
    $aprova = { $diag.Motivos.Clear(); Set-EtapaExclusao -Resultado $res -Etapa 'Revalidacao' -Estado 'Aprovada' }
    $reprova = { param([string]$Padrao) $m = @($diag.Motivos); $diag.Motivos.Clear()
        Set-EtapaExclusao -Resultado $res -Etapa 'Revalidacao' -Estado 'Reprovada' -Motivos $(if ($m.Count) { $m } else { @($Padrao) }) -Acao 'Abortado' }
    $falha = { param([string]$Etapa, [string]$Motivo) Set-EtapaExclusao -Resultado $res -Etapa $Etapa -Estado 'Falhou' -Motivos @($Motivo) -Acao 'Falha' }
    # 7.11.1 (D2) — a revalidação viu o perfil AUSENTE (etapa PerfilAusente) e a pós-condição independente confirma a ausência
    # completa => sucesso idempotente JaAusente; qualquer resíduo => $false e o chamador aborta como antes. Nenhuma remoção aqui.
    $jaAusente = {
        if ($Script:Estado.Simulacao -or "$($diag.Etapa)" -ne 'PerfilAusente') { return $false }
        $pos0 = Test-PosCondicaoExclusaoPerfil -Usuario $Usuario -Rev ([pscustomobject]@{ Tipo = "$($Usuario.Tipo)" }) -Regra $regra
        if (-not $pos0.Ok) { return $false }
        Write-Log 'O perfil já não existia (removido por outro processo); a verificação independente confirma a ausência — nenhuma remoção nesta execução (já ausente).' 'INFO'
        $diag.Motivos.Clear()
        Set-EtapaExclusao -Resultado $res -Etapa 'Revalidacao' -Estado 'Aprovada'
        Set-EtapaExclusao -Resultado $res -Etapa 'PosCondicao' -Estado 'Confirmada' -Motivos @('o perfil já não existia (removido por outro processo antes do efeito): nenhuma remoção nesta execução') -Acao 'JaAusente'
        $res.Sucesso = $true; return $true
    }
    $rotRegra = $Script:RotulosRegra[$regra]
    $politicaAnterior = $Script:Estado.PoliticaAtiva
    $Script:Estado.PoliticaAtiva = $regra
    try {
        Write-Titulo ("EXCLUSÃO: {0} ({1}) — regra {2}" -f $Usuario.Nome, $Usuario.Tipo, $rotRegra)

        if ($regra -eq 'AD9Meses' -and "$($Usuario.Tipo)" -ne 'Domínio') {
            Write-Log ('ABORTADO [ESCOPO]: a política AD só remove perfis de conta de domínio (tipo: {0}).' -f $Usuario.Tipo) 'ERRO'
            Set-EtapaExclusao -Resultado $res -Etapa 'Revalidacao' -Estado 'Reprovada' -Motivos @(('[ESCOPO] a política AD só remove perfis de conta de domínio (tipo: {0})' -f $Usuario.Tipo)) -Acao 'Abortado'
            $Script:Stats.UsuariosAbortados++; return $false
        }

        $rev = & $revalidar
        if (-not $rev) { if (& $jaAusente) { return $true }; & $reprova '[REVALIDACAO] revalidação reprovada (motivo no log)'; $Script:Stats.UsuariosAbortados++; return $false }
        & $aprova

        # ---------- processos (10g: Resolve-ProcessosAlvoExclusao) ----------
        if ($rev.Processos.Count -gt 0) {
            $pr = Resolve-ProcessosAlvoExclusao -Rev $rev -Regra $regra -Usuario $Usuario -ArgsRev $argsRev
            if (-not $pr.Liberado) { & $reprova $pr.Motivo; $Script:Stats.UsuariosAbortados++; return $false }
            $rev = $pr.Rev; & $aprova
        }

        # ---------- backup: decidido pela REGRA (nunca por chave global) ----------
        # Autorização da regra conferida ANTES de copiar: nada é copiado para uma
        # exclusão que não poderia acontecer (defesa em profundidade).
        if (-not (Assert-OperationAllowed -Operacao Perfil -Tipo $rev.Tipo)) { & $reprova '[AUTORIZACAO] remoção de perfil não autorizada para a identidade revalidada'; $Script:Stats.UsuariosAbortados++; return $false }
        $houveBackup = ($regra -eq 'Local180')
        if ($houveBackup) {
            # Local >180 dias: backup VERIFICADO obrigatório; qualquer falha => nenhuma remoção
            $res.EtapaAtual = 'Backup'
            if (-not (Backup-UserProfile -Usuario $Usuario -Regra $regra)) {
                Write-Log 'ABORTADO [BACKUP]: a Local >180 dias exige backup verificado e ele não foi concluído. Nenhuma remoção; perfil preservado.' 'ERRO'
                & $falha 'Backup' '[BACKUP] backup verificado não concluído: nenhuma remoção, perfil preservado'
                $Script:Stats.UsuariosComFalha++; return $false
            }
            Set-EtapaExclusao -Resultado $res -Etapa 'Backup' -Estado 'Concluido'
        } else {
            Write-Log ('Regra {0}: SEM BACKUP (BackupRealizado=false; sem cópia temporária e sem Lixeira).' -f $rotRegra) 'AVISO'
        }

        # 7.2.0 — o backup pode levar minutos. NADA coletado antes dele é reutilizado:
        # sessão, processo, grupo administrativo, idade, AD, identidade e caminho
        # são reconsultados do zero — e a regra efetiva precisa continuar a mesma.
        if ($houveBackup) {
            Write-Log 'Backup concluído — revalidando integralmente antes de qualquer remoção...' 'INFO'
            $rev = & $revalidar
            if (-not $rev) { if (& $jaAusente) { return $true }; Write-Log 'ABORTADO após o backup: o estado da máquina mudou. Perfil preservado.' 'AVISO'; & $reprova '[REVALIDACAO] o estado da máquina mudou depois do backup'; $Script:Stats.UsuariosAbortados++; return $false }
            if ($rev.Processos.Count -gt 0) { Write-Log 'ABORTADO após o backup: surgiram processos do usuário. Perfil preservado.' 'AVISO'; & $reprova '[PROCESSO] surgiram processos do usuário depois do backup'; $Script:Stats.UsuariosAbortados++; return $false }
            & $aprova
        }

        # Revalidação FINAL, imediatamente antes da primeira operação destrutiva.
        $rev = & $revalidar
        if (-not $rev) { if (& $jaAusente) { return $true }; & $reprova '[REVALIDACAO] revalidação final reprovada (motivo no log)'; $Script:Stats.UsuariosAbortados++; return $false }
        if ($rev.Processos.Count -gt 0) { Write-Log 'ABORTADO: processos do usuário na revalidação final.' 'AVISO'; & $reprova '[PROCESSO] processos do usuário na revalidação final'; $Script:Stats.UsuariosAbortados++; return $false }
        & $aprova

        # ---------- conta local (somente identidades locais; 10g: Remove-ContaLocalDoAlvo) ----------
        # FLUXO OBRIGATÓRIO (7.1.1): para identidade Local, o perfil só pode ser
        # removido DEPOIS de comprovada a remoção da conta. Se a conta permanecer,
        # abortar preserva os dados do usuário, que continuaria conseguindo logar.
        $identidadeCorporativaPreservada = $true

        # 7.4.0 — autorização central com o TIPO revalidado, antes da primeira
        # operação destrutiva de QUALQUER identidade (domínio/Entra inclusive).
        if (-not (Assert-OperationAllowed -Operacao Perfil -Tipo $rev.Tipo)) { & $reprova '[AUTORIZACAO] remoção de perfil não autorizada para a identidade revalidada'; $Script:Stats.UsuariosAbortados++; return $false }
        $res.EtapaAtual = 'Efeito'

        if ($rev.Tipo -eq 'Local' -and $regra -eq 'SemBackupSelecao') {
            # 7.9 — a seleção sem backup remove só o PERFIL: a conta local fica (e continua podendo entrar,
            # com um perfil novo). Nenhuma remoção de conta é tentada.
            Write-Log ('Seleção sem backup: a CONTA local {0} é PRESERVADA — só o perfil local será removido.' -f $Usuario.Nome) 'INFO'
        } elseif ($rev.Tipo -eq 'Local') {
            if (-not (Assert-OperationAllowed -Operacao Conta -Tipo 'Local')) { & $reprova '[AUTORIZACAO] remoção de conta local não autorizada'; $Script:Stats.UsuariosAbortados++; return $false }
            $cr = Remove-ContaLocalDoAlvo -Usuario $Usuario -Rev $rev
            if (-not $cr.Removida) { & $falha 'Efeito' $cr.Motivo; $Script:Stats.UsuariosComFalha++; return $false }
        } elseif ($rev.Tipo -eq 'Órfão local') {
            # Ramo próprio: não existe conta a remover; o alvo é somente o resíduo.
            Write-Log 'Perfil ÓRFÃO LOCAL: não há conta correspondente no SAM. Nenhuma remoção de conta será tentada.' 'INFO'
            Write-Log 'Serão tratados apenas a pasta do perfil e a associação ProfileList residual.' 'INFO'
        } else {
            Write-Log ("Identidade {0}: a identidade corporativa permanece INTACTA — nenhuma operação é enviada ao Active Directory ou ao Microsoft Entra ID." -f $rev.Tipo) 'INFO'
            Write-Log 'Somente o perfil local desta máquina será removido.' 'INFO'
        }

        # ---------- perfil pelo mecanismo suportado (10g: Invoke-RemocaoPerfilMecanismo) ----------
        # Após a remoção da conta, Win32_UserProfile e o caminho são consultados de
        # novo: a conta sair pode alterar o estado do provedor de perfis.
        if (-not $Script:Estado.Simulacao) {
            $perfilAgora = $null
            try { $perfilAgora = Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$($Usuario.SID)'" -ErrorAction Stop } catch { }
            if (-not $perfilAgora) {
                Write-Log 'O perfil já não consta em Win32_UserProfile após a remoção da conta.' 'INFO'
            } else {
                if ((Get-CaminhoNormalizado $perfilAgora.LocalPath) -ine (Get-CaminhoNormalizado $Usuario.Perfil)) {
                    Write-Log 'ABORTADO: o caminho do perfil mudou após a remoção da conta.' 'ERRO'
                    & $falha 'Efeito' '[CAMINHO] o caminho do perfil mudou depois da remoção da conta'
                    $Script:Stats.UsuariosComFalha++; return $false
                }
                # 7.11 (Q2) — a ÚLTIMA leitura antes do mecanismo é comparada INTEIRA (Loaded, Special, último uso, SID e
                # caminho) com a fotografia aprovada na revalidação; antes só o caminho era conferido e o resto, descartado
                $divE = @(Get-DivergenciasPerfilAtual -Anterior $rev.Perfil -Atual $perfilAgora -AgoraUtc ([datetime](Get-ReferenciaTemporalDecisao).AgoraUtc))
                if ($divE.Count) {
                    $txtE = '[PERFIL_ALTERADO] o perfil mudou entre a revalidação e a remoção — {0}' -f ($divE -join ' / ')
                    Write-Log ('ABORTADO {0}. Perfil preservado.' -f $txtE) 'ERRO'
                    # conta local JÁ removida (regras com remoção de conta) => falha no efeito; sem efeito iniciado => aborto
                    if ($rev.Tipo -eq 'Local' -and $regra -ne 'SemBackupSelecao') { & $falha 'Efeito' $txtE; $Script:Stats.UsuariosComFalha++; return $false }
                    Set-EtapaExclusao -Resultado $res -Etapa 'Revalidacao' -Estado 'Reprovada' -Motivos @($txtE) -Acao 'Abortado'
                    $Script:Stats.UsuariosAbortados++; return $false
                }
                $rev.Perfil = $perfilAgora
            }
            if ((Test-Path -LiteralPath $Usuario.Perfil) -and
                -not (Assert-NoUnsafeReparsePointChain -Caminho $Usuario.Perfil -Ancora $Script:RaizPerfis -Rotulo 'Perfil' -ConfirmarResolucao)) {
                Write-Log 'ABORTADO: cadeia de caminho do perfil deixou de ser segura. Pasta preservada.' 'ERRO'
                & $falha 'Efeito' '[CAMINHO_REPARSE] a cadeia de caminho do perfil deixou de ser segura: pasta preservada'
                $Script:Stats.UsuariosComFalha++; return $false
            }
        }

        $mec = Invoke-RemocaoPerfilMecanismo -Usuario $Usuario -Rev $rev

        # ---------- verificação final (10g: Test-PosCondicaoExclusaoPerfil) ----------
        if ($Script:Estado.Simulacao) {
            Write-Log '[SIMULAÇÃO] Nada foi alterado; verificação final dispensada.' 'SIM'
            Add-ContadorExecucao -Nome 'UsuariosExcluidos'   # 7.8 (QA-03) — contador SIMULADO
            Set-EtapaExclusao -Resultado $res -Etapa 'Efeito' -Estado 'Simulado'
            Set-EtapaExclusao -Resultado $res -Etapa 'PosCondicao' -Estado 'NaoSeAplica' -Acao 'Simulado'
            $res.Sucesso = $true
            return $true
        }
        Set-EtapaExclusao -Resultado $res -Etapa 'Efeito' -Estado $(if ($mec.PerfilRemovido) { 'Concluido' } else { 'Falhou' }) -Motivos @(if (-not $mec.PerfilRemovido) { '[PERFIL] o mecanismo oficial e o fallback não removeram todo o perfil' })
        $res.EtapaAtual = 'PosCondicao'
        $pos = Test-PosCondicaoExclusaoPerfil -Usuario $Usuario -Rev $rev -Regra $regra -IdentidadeCorporativaPreservada $identidadeCorporativaPreservada

        if ($pos.Ok) {
            Set-EtapaExclusao -Resultado $res -Etapa 'PosCondicao' -Estado 'Confirmada' -Acao 'Removido'; $res.Sucesso = $true
            $Script:Stats.UsuariosExcluidos++; return $true
        }
        Write-Log 'Resultado: SUCESSO PARCIAL/FALHA — alguma condição de verificação não foi satisfeita.' 'AVISO'
        Set-EtapaExclusao -Resultado $res -Etapa 'PosCondicao' -Estado 'NaoConfirmada' -Motivos @('[POSCONDICAO] alguma condição da verificação final não foi satisfeita') -Acao 'Falha'
        $Script:Stats.UsuariosComFalha++
        return $false
    } catch {
        # 7.10 (F3) — exceção: a etapa EM ANDAMENTO fica Erro (nenhuma etapa ganha aprovação que não aconteceu); o erro segue para o chamador
        $etapaErro = "$($res.EtapaAtual)"
        if ($res.Etapas.Contains($etapaErro)) { Set-EtapaExclusao -Resultado $res -Etapa $etapaErro -Estado 'Erro' -Motivos @((Get-ErroDescricao $_)) }
        $res.Erro = ('{0}: {1}' -f $etapaErro, (Get-ErroDescricao $_)); $res.Acao = 'Erro'; $res.Sucesso = $false
        throw
    } finally {
        $Script:Estado.PoliticaAtiva = $politicaAnterior
    }
}

$Script:DiasPoliticaInativos = 365   # decisão confirmada pelo solicitante; não configurável

function Remove-ContaLocalSemPerfil {
    <#
      Conta local COMUM sem perfil em disco. 7.5 — só pela regra Local >365
      dias, com LastLogon do SAM comprovadamente anterior ao corte e
      PermitirRemoverContaLocal=true; nenhum backup (não há perfil) e nenhuma
      pasta fictícia. Revalida TUDO e refaz a decisão única imediatamente
      antes; confirma a ausência por SID depois. Sem LastLogon => nunca.
      7.10 (F3) — -Resultado (opcional): resultado TIPADO por etapa, como em
      Remove-UserProfileControlled; o retorno continua [bool].
      7.10.1 (M3) — o comando de remoção que FALHA deixa a etapa Efeito como
      Falhou, com o motivo (antes ficava "Concluido" e só a pós-condição dizia
      que a conta continuava). A pós-condição continua INDEPENDENTE: se a conta
      estiver ausente apesar da falha, ela confirma e registra que foi apesar da
      falha do comando (o retorno e a ação seguem a pós-condição, como antes).
    #>
    param($Conta, $Decisao = $null, [hashtable]$Resultado = $null)
    $res = New-ResultadoExclusaoAlvo -Destino $Resultado -Sid "$($Conta.SID)" -Regra 'Local365' -Simulacao ([bool]$Script:Estado.Simulacao)
    $reprova = { param([string]$M) Set-EtapaExclusao -Resultado $res -Etapa 'Revalidacao' -Estado 'Reprovada' -Motivos @($M) -Acao 'Abortado' }
    $anterior = $Script:Estado.PoliticaAtiva
    $Script:Estado.PoliticaAtiva = 'Local365'
    try {
        $res.EtapaAtual = 'Revalidacao'
        Write-Titulo ("EXCLUSÃO DE CONTA SEM PERFIL: {0}" -f $Conta.Nome)
        if (-not (Assert-OperationAllowed -Operacao Conta -Tipo 'Local')) { & $reprova '[AUTORIZACAO] remoção de conta local não autorizada'; $Script:Stats.UsuariosAbortados++; return $false }

        # revalidação fresca
        $admins = Get-SidsAdministradores
        $inv = Update-SessoesAmbiente
        if (-not $inv.Completo) {
            Write-Log 'ABORTADO [SESSAO_INDET]: inventário de sessões incompleto — ausência de sessão não comprovada.' 'AVISO'; & $reprova '[SESSAO_INDET] inventário de sessões incompleto'; $Script:Stats.UsuariosAbortados++; return $false
        }
        $perfilAgora = $null
        try { $perfilAgora = Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$($Conta.SID)'" -ErrorAction Stop } catch { Write-Log 'ABORTADO: não foi possível confirmar a ausência de perfil.' 'ERRO'; & $reprova '[PERFIL] ausência de perfil não confirmada'; $Script:Stats.UsuariosAbortados++; return $false }
        if ($perfilAgora) { Write-Log 'ABORTADO: a conta passou a ter perfil — tratada pelo fluxo de perfil.' 'AVISO'; & $reprova '[PERFIL] a conta passou a ter perfil'; $Script:Stats.UsuariosAbortados++; return $false }
        $mapa = Get-ContasLocaisMap
        # mapa INCOMPLETO nunca prova que a conta "já não existe"
        if ($Script:ContasLocaisCompleto -ne $true) {
            Write-Log 'ABORTADO: inventário de contas locais incompleto — existência/LastLogon não verificáveis.' 'ERRO'; & $reprova '[CONTAS_INDET] inventário de contas locais incompleto'; $Script:Stats.UsuariosAbortados++; return $false
        }
        if (-not $mapa.ContainsKey($Conta.SID)) {
            $ausente = Test-ContaLocalAusentePorSid -Sid $Conta.SID
            if ($ausente -eq $true) {
                Write-Log 'A conta já não existe (ausência confirmada por SID).' 'INFO'
                Set-EtapaExclusao -Resultado $res -Etapa 'Revalidacao' -Estado 'Aprovada'; Set-EtapaExclusao -Resultado $res -Etapa 'PosCondicao' -Estado 'Confirmada' -Motivos @('a conta já não existia (ausência confirmada por SID)') -Acao 'JaAusente'
                $res.Sucesso = $true; return $true
            }
            Write-Log 'ABORTADO: a conta sumiu do inventário mas a ausência não foi confirmada por SID.' 'ERRO'; & $reprova '[CONTA] a conta sumiu do inventário sem ausência confirmada por SID'; $Script:Stats.UsuariosAbortados++; return $false
        }
        # evidência temporal vigente (revalidada se expirou)
        if (-not (Test-ReferenciaTemporalVigente)) {
            $null = Test-ReferenciaTemporal -Perfis @()
            if (-not (Test-ReferenciaTemporalVigente)) {
                Write-Log ('ABORTADO [RELOGIO]: {0}' -f $Script:Estado.MotivoReferenciaTemporal) 'ERRO'; & $reprova ('[RELOGIO] {0}' -f $Script:Estado.MotivoReferenciaTemporal); $Script:Stats.UsuariosAbortados++; return $false
            }
        }
        $ref = Get-ReferenciaTemporalDecisao
        $ev = Get-EvidenciaContaSemPerfil -Sid $Conta.SID -Conta $mapa[$Conta.SID] -Admins $admins -Dependencias (Get-DependenciasDeContas) -Referencia $ref
        $dec = Get-DecisaoPoliticaPerfil -Evidencia $ev -Referencia $ref -Permissoes (Get-PermissoesPoliticas -Tipo 'Local' -SemPerfil $true) -Escopo 'Local365'
        if ($dec.Regra -ne 'Local365' -or $dec.Estado -ne 'Autorizado') {
            Write-Log ('ABORTADO na revalidação ({0}): {1}' -f $(if ($dec.Regra -ne 'Local365') { 'regra Local >365 dias não se sustenta' } else { $dec.Estado }), (@($dec.Motivos) -join ' / ')) 'AVISO'
            & $reprova (@($dec.Motivos) -join ' / '); $Script:Stats.UsuariosAbortados++; return $false
        }
        # 7.8 (QA-04) — processos do SID AGORA (conta sem perfil pode ter serviço, tarefa ou "runas" vivos): processo
        # vivo ou consulta não confiável PRESERVA a conta; a regra é sem backup, então nenhum processo é encerrado.
        $procs = Get-ProcessosPorSid -Sid $Conta.SID
        if (-not $procs -or -not $procs.Confiavel) {
            Write-Log ('ABORTADO [PROCESSO_INDET]: processos da conta não verificáveis ({0}) — conta preservada.' -f $(if ($procs) { $procs.Erro } else { 'consulta sem resposta' })) 'AVISO'
            & $reprova '[PROCESSO_INDET] processos da conta não verificáveis'; $Script:Stats.UsuariosAbortados++; return $false
        }
        if (@($procs.Processos).Count) {
            Write-Log ('ABORTADO [PROCESSO]: {0} processo(s) vivo(s) da conta ({1}) — conta preservada; a regra Local >365 dias (sem backup) nunca encerra processos.' -f @($procs.Processos).Count, ((@($procs.Processos) | Select-Object -First 5 | ForEach-Object { "$($_.Nome)($($_.ProcessId))" }) -join ', ')) 'AVISO'
            & $reprova '[PROCESSO] processo(s) vivo(s) da conta'; $Script:Stats.UsuariosAbortados++; return $false
        }

        Set-EtapaExclusao -Resultado $res -Etapa 'Revalidacao' -Estado 'Aprovada'
        if ($Script:Estado.Simulacao) {
            Write-Log ("[SIMULAÇÃO] Conta local sem perfil seria removida: {0} (BackupRealizado=false)" -f $Conta.Nome) 'SIM'; Add-ContadorExecucao -Nome 'UsuariosExcluidos'
            Set-EtapaExclusao -Resultado $res -Etapa 'Efeito' -Estado 'Simulado'; Set-EtapaExclusao -Resultado $res -Etapa 'PosCondicao' -Estado 'NaoSeAplica' -Acao 'Simulado'; $res.Sucesso = $true
            return $true
        }
        $res.EtapaAtual = 'Efeito'   # 7.8 (QA-03) — SIMULADO
        $falhaCmd = $null
        try {
            if (Test-ComandoDisponivel -Nome 'Remove-LocalUser') { Remove-LocalUser -SID $Conta.SID -ErrorAction Stop }
            else { $r = Invoke-NativeCommand -Arquivo 'net.exe' -Argumentos @('user', $Conta.Nome, '/delete'); if (-not $r.Sucesso) { throw "net user retornou $($r.Codigo)" } }
        } catch { $falhaCmd = Get-ErroDescricao $_; Write-Log ('Falha ao remover a conta: {0}' -f $falhaCmd) 'ERRO' }
        # 7.10.1 (M3) — comando que falhou NÃO é efeito concluído; a pós-condição abaixo diz o estado final
        if ($falhaCmd) { Set-EtapaExclusao -Resultado $res -Etapa 'Efeito' -Estado 'Falhou' -Motivos @(('[CONTA] o comando de remoção da conta falhou: {0}' -f $falhaCmd)) }
        else { Set-EtapaExclusao -Resultado $res -Etapa 'Efeito' -Estado 'Concluido' }
        $res.EtapaAtual = 'PosCondicao'
        $ausente = Test-ContaLocalAusentePorSid -Sid $Conta.SID
        if ($ausente -eq $true) {
            Write-Log ("Conta removida e confirmada ausente: {0} (BackupRealizado=false, regra Local >365 dias){1}" -f $Conta.Nome, $(if ($falhaCmd) { ' — ausência confirmada APESAR da falha do comando' } else { '' })) 'OK'
            Set-EtapaExclusao -Resultado $res -Etapa 'PosCondicao' -Estado 'Confirmada' -Motivos @(if ($falhaCmd) { 'a conta está ausente (confirmado por SID) apesar da falha do comando de remoção' }) -Acao 'Removido'; $res.Sucesso = $true
            $Script:Stats.UsuariosExcluidos++; return $true
        }
        Write-Log 'Conta NÃO confirmada como removida.' 'ERRO'
        Set-EtapaExclusao -Resultado $res -Etapa 'PosCondicao' -Estado 'NaoConfirmada' -Motivos @('[CONTA] ausência da conta não confirmada por SID') -Acao 'Falha'
        $Script:Stats.UsuariosComFalha++; return $false
    } catch {
        # 7.10 (F3) — exceção: a etapa em andamento fica Erro; o erro segue para o chamador
        $etapaErro = "$($res.EtapaAtual)"
        if ($res.Etapas.Contains($etapaErro)) { Set-EtapaExclusao -Resultado $res -Etapa $etapaErro -Estado 'Erro' -Motivos @((Get-ErroDescricao $_)) }
        $res.Erro = ('{0}: {1}' -f $etapaErro, (Get-ErroDescricao $_)); $res.Acao = 'Erro'; $res.Sucesso = $false
        throw
    } finally { $Script:Estado.PoliticaAtiva = $anterior }
}

$Script:CodigosAutorizacao = @('DESTRUTIVO', 'TRAVA', 'DOMINIO', 'ENTRA', 'BACKUP')   # rc8 — BACKUP: exclusão assistida sem backup

function Get-MotivosContaSemPerfil {
    <#
      Motivos de uma conta local COMUM sem perfil (vazio = autorizada).
      7.5 — compõe a decisão única no escopo Local >365 dias: autorização da
      regra (inclui PermitirRemoverContaLocal), proteções não temporais e o
      motivo temporal (LastLogon do SAM; sem ele, [SEM_FONTE]).
    #>
    param([string]$Sid, $Conta, $Admins, $Dependencias)
    $m = @()
    $m += @((Get-DecisaoAutorizacaoExclusao -Politica 'Local365' -Tipo 'Local' -SemPerfil).Motivos)
    $ref = Get-ReferenciaTemporalDecisao
    $ev = Get-EvidenciaContaSemPerfil -Sid $Sid -Conta $Conta -Admins $Admins -Dependencias $Dependencias -Referencia $ref
    $m += @($ev.Protecoes)
    $d = Get-DecisaoPoliticaPerfil -Evidencia ([pscustomobject]@{ Tipo = 'Local'; SemPerfil = $true; Local = $ev.Local; AD = $null; Protecoes = @() }) -Referencia $ref -Escopo 'Local365'
    $m += @(Get-MotivosTemporaisRegra -Decisao $d -Regra 'Local365')
    return @($m | Select-Object -Unique)
}
