# Manutenção Windows Unificada — módulo ManutencaoWindows
# 10c-Decisao-Unica
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 10c — 7.5: POLÍTICAS DE PERFIS — DECISÃO ÚNICA
#  Uma só função decide regra, motivos, datas, backup e ações permitidas
#  (Get-DecisaoPoliticaPerfil, PURA). Menu, seleção, auditoria, simulação,
#  CLI/Corporativo, confirmação, execução e revalidação usam essa decisão:
#  nenhum deles compara idade, escolhe regra ou decide backup sozinho.
#    Local365  uso local há mais de 365 dias             SEM backup (precede)
#    AD9Meses  logon no AD há mais de 9 meses (calendário), independente do
#              uso local; remove só o perfil local; conta AD preservada  SEM backup
#    Local180  uso local há mais de 180 dias             backup VERIFICADO
#  Precedência Local365 > AD9Meses > Local180 > preservar. Proteções (sessão,
#  perfil carregado, processos, administradores...) bloqueiam em qualquer regra.
#  AD indisponível NÃO é AD inativo; ausência de histórico local não comprova
#  180/365 dias; nada é gravado no AD.
# =============================================================================

function Get-AvaliacaoUsoLocal {
    <#
      PURA (7.5): evidência de USO LOCAL (Get-UltimoUsoPerfil) -> prova.
      Fontes e confiabilidade:
        CONFIÁVEIS  Win32_UserProfile.LastUseTime — gravado pelo serviço de
                    perfis ao carregar/descarregar o perfil. Serviços e agentes
                    que carregam o hive também o atualizam, e há builds que o
                    renovam para vários perfis: o erro é sempre para MAIS
                    RECENTE (seguro — preserva). Conta local: LastLogon do SAM.
        AUXILIARES  NTUSER.DAT e carimbo da pasta — antivírus, backup e
                    indexação os tocam: só deixam a data MAIS recente; nunca
                    provam inatividade sozinhos.
        NÃO USADAS  log de Segurança (4624/4634): é rotacionado e pode ser
                    limpo — ausência de evento não prova ausência de logon.
      Estado: Valido | SemFonte | Futuro (além de agora + 5 min).
    #>
    param($Uso, $AgoraUtc = $null)
    $mk = { param($E, $U, $F, $C, $M, [bool]$Aux = $false) [pscustomobject]@{ Estado = $E; UltimoUsoUtc = $U; Fonte = $F; Confiabilidade = $C; AuxiliarMaisRecente = $Aux; Motivo = $M } }
    if (-not $Uso -or -not $Uso.TemFonteConfiavel -or -not $Uso.DataConservadora) {
        return (& $mk 'SemFonte' $null 'nenhuma' 'Nenhuma' 'sem fonte confiável de último uso local (LastUseTime do perfil ou LastLogon da conta local) — ausência de histórico não comprova inatividade')
    }
    $u = ([datetime]$Uso.DataConservadora).ToUniversalTime()
    # 7.8 (A10) — data "zero"/sentinela na fonte CONFIÁVEL ou na conservadora (FILETIME 0 = 1601-01-01,
    # DateTime.MinValue, qualquer data anterior a 1990): AUSÊNCIA de prova, como o zero do AD — nunca
    # "uso muito antigo" (antes virava Local365, remoção SEM backup, de um perfil sem uso comprovado)
    $minimo = [datetime]::SpecifyKind([datetime]'1990-01-01', [DateTimeKind]::Utc)
    $confU = if ($Uso.PSObject.Properties['UltimoUsoConfiavel'] -and $null -ne $Uso.UltimoUsoConfiavel) { ([datetime]$Uso.UltimoUsoConfiavel).ToUniversalTime() } else { $null }
    if ($u -lt $minimo -or ($null -ne $confU -and $confU -lt $minimo)) {
        $z = if ($null -ne $confU -and $confU -lt $minimo) { $confU } else { $u }
        return (& $mk 'SemFonte' $null 'nenhuma' 'Nenhuma' ('data de último uso local "zero"/sentinela ({0:yyyy-MM-dd}) — ausência de prova, não inatividade' -f $z))
    }
    $aux = $false
    if ($Uso.PSObject.Properties['UltimoUsoAuxiliar'] -and $Uso.UltimoUsoAuxiliar -and $Uso.PSObject.Properties['UltimoUsoConfiavel'] -and $Uso.UltimoUsoConfiavel) {
        $aux = ([datetime]$Uso.UltimoUsoAuxiliar) -gt ([datetime]$Uso.UltimoUsoConfiavel)
    }
    $fonte = if ($aux) { '{0} (auxiliar mais recente que {1})' -f $Uso.FonteAuxiliar, $Uso.FonteConfiavel } else { "$($Uso.FonteConfiavel)" }
    if ($null -ne $AgoraUtc -and $u -gt ([datetime]$AgoraUtc).AddMinutes(5)) {
        return (& $mk 'Futuro' $u $fonte 'Confiavel' ('último uso local no futuro ({0:u}) — relógio ou dado inconsistente' -f $u) $aux)
    }
    return (& $mk 'Valido' $u $fonte 'Confiavel' ('último uso local em {0:u} ({1})' -f $u, $fonte) $aux)
}

function Get-DecisaoPoliticaPerfil {
    <#
      PURA (7.5) — DECISÃO ÚNICA da política efetiva de um perfil ou de uma
      conta local sem perfil.
        -Evidencia  Tipo, SemPerfil, Local (Get-AvaliacaoUsoLocal), AD
                    (Get-AvaliacaoAtividadeAD; $null = NÃO consultado) e
                    Protecoes (motivos não temporais: administrador, sessão...);
        -Referencia Vigente, AgoraUtc, Motivo (referência temporal VALIDADA);
        -Permissoes Local180/AD9Meses/Local365 (Get-AutorizacaoRegra) e
                    ExigirContaADDesabilitada;
        -Escopo     Todas | Local180 | AD9Meses | Local365 — FILTRA o que a opção
                    executa; nunca muda a regra efetiva nem o backup do alvo.
      Comparação ESTRITA "<" (exatamente no limite não excede); 9 meses são de
      CALENDÁRIO (nunca 270 dias); tudo em UTC.
      Estado: Autorizado | NaoAutorizado (regra satisfeita sem permissão:
      bloqueio EXPLÍCITO, sem cair em outra regra) | Bloqueado (proteção) |
      Indeterminado (prova ausente, ilegível, futura ou incompleta) |
      Preservado (atividade recente) | ForaDoEscopo (regra efetiva ≠ opção).
      Backup: Local180 Obrigatorio; AD9Meses e Local365 Nenhum.
    #>
    param($Evidencia, $Referencia, $Permissoes = $null,
          [ValidateSet('Todas', 'Local180', 'AD9Meses', 'Local365')][string]$Escopo = 'Todas',
          # 7.9 — contexto da decisão: Politicas (as três regras, como até a 7.8) ou SemBackupSelecao (seleção
          # interativa sem backup: >=364 dias, ou >=270 dias fora do AD comprovado). O MESMO ponto de entrada.
          [ValidateSet('Politicas', 'SemBackupSelecao')][string]$Contexto = 'Politicas')
    if ($Contexto -eq 'SemBackupSelecao') {
        $aut = if ($Permissoes -and $Permissoes.PSObject.Properties['SemBackupSelecao']) { $Permissoes.SemBackupSelecao } else { $null }
        return (Get-DecisaoSelecaoSemBackup -Evidencia $Evidencia -Referencia $Referencia -Autorizacao $aut)
    }
    $rot = @{ Local180 = 'Local >180 dias'; AD9Meses = 'AD >9 meses'; Local365 = 'Local >365 dias'; Nenhuma = 'nenhuma' }
    $ordem = @('Local365', 'AD9Meses', 'Local180')
    $agU = $null
    if ($Referencia -and $null -ne $Referencia.AgoraUtc) {
        $ag = [datetime]$Referencia.AgoraUtc
        $agU = if ($ag.Kind -eq [DateTimeKind]::Local) { $ag.ToUniversalTime() } else { [datetime]::SpecifyKind($ag, [DateTimeKind]::Utc) }
    }
    $vig = [bool]($Referencia -and $Referencia.Vigente -eq $true -and $null -ne $agU)
    $lim180 = $null; $lim365 = $null; $lim9 = $null
    if ($null -ne $agU) { $lim180 = $agU.AddDays(-180); $lim365 = $agU.AddDays(-365); $lim9 = Get-LimiteInatividadeMesesUtc -AgoraUtc $agU }
    $tipo = "$($Evidencia.Tipo)"; $semPerfil = [bool]$Evidencia.SemPerfil
    $loc = $Evidencia.Local; $ad = $Evidencia.AD
    $estLoc = if ($loc) { "$($loc.Estado)" } else { 'SemFonte' }
    $r = { param($S, $C, $M, $I = $false, $A = $true) [pscustomobject]@{ Satisfeita = [bool]$S; Codigo = $C; Motivo = "$M"; Indeterminada = [bool]$I; Aplicavel = [bool]$A } }
    $regras = [ordered]@{}
    if (-not $vig) {
        $mot = 'idade não comprovada — referência temporal não vigente{0}' -f $(if ($Referencia -and $Referencia.Motivo) { ': ' + $Referencia.Motivo } else { '' })
        foreach ($k in $ordem) { $regras[$k] = & $r $false 'SEM_REFERENCIA' $mot $true }
        if ($semPerfil) { $regras['Local180'] = & $r $false 'SEM_PERFIL' 'conta sem perfil: a Local >180 dias só se aplica a perfis' $false $false }
        if ($tipo -ne 'Domínio') { $regras['AD9Meses'] = & $r $false 'AD_NAO_APLICAVEL' ('identidade {0}: a AD >9 meses só se aplica a contas de domínio' -f $tipo) $false $false }
    } else {
        # ---- uso local ----
        if ($estLoc -eq 'Valido') {
            $u = [datetime]$loc.UltimoUsoUtc
            $dias = ($agU - $u).TotalDays
            $regras['Local365'] = if ($u -lt $lim365) { & $r $true 'EXCEDIDA' ('uso local em {0:u} ({1}), há {2} dias — mais de 365' -f $u, $loc.Fonte, [Math]::Floor($dias)) }
                                  else { & $r $false 'ABAIXO_LIMITE' ('uso local há {0:N2} dia(s) — não ultrapassa 365' -f $dias) }
            $regras['Local180'] = if ($u -lt $lim180) { & $r $true 'EXCEDIDA' ('uso local em {0:u} ({1}), há {2} dias — mais de 180' -f $u, $loc.Fonte, [Math]::Floor($dias)) }
                                  else { & $r $false 'ABAIXO_LIMITE' ('uso local há {0:N2} dia(s) — não ultrapassa 180' -f $dias) }
        } elseif ($estLoc -eq 'Futuro') {
            foreach ($k in 'Local365', 'Local180') { $regras[$k] = & $r $false 'DATA_FUTURA' $loc.Motivo $true }
        } else {
            foreach ($k in 'Local365', 'Local180') { $regras[$k] = & $r $false 'SEM_FONTE' 'sem fonte confiável de último uso local — ausência de histórico não comprova 180/365 dias' $true }
        }
        if ($semPerfil) { $regras['Local180'] = & $r $false 'SEM_PERFIL' 'conta sem perfil: a Local >180 dias só se aplica a perfis (backup)' $false $false }
        # ---- AD (independente do uso local) ----
        if ($tipo -ne 'Domínio') { $regras['AD9Meses'] = & $r $false 'AD_NAO_APLICAVEL' ('identidade {0}: a AD >9 meses só se aplica a contas de domínio' -f $tipo) $false $false }
        elseif ($estLoc -eq 'Futuro') { $regras['AD9Meses'] = & $r $false 'LOCAL_DATA_FUTURA' 'uso local no futuro: dados inconsistentes — nenhuma regra por idade é aplicada' $true }
        elseif (-not $ad) { $regras['AD9Meses'] = & $r $false 'AD_NAO_CONSULTADO' 'atividade no AD não consultada nesta avaliação — "não consultado" não é "inativo"' $true }
        else {
            switch ("$($ad.Estado)") {
                'InativoConfirmado' {
                    if ($null -eq $ad.LimiteUtc -or ([datetime]$ad.LimiteUtc) -ne $lim9) { $regras['AD9Meses'] = & $r $false 'AD_LIMITE_DIVERGENTE' 'evidência AD avaliada com outro limite de data — reavaliar' $true }
                    elseif ($Permissoes -and $Permissoes.ExigirContaADDesabilitada -and $ad.Habilitada -ne $false) {
                        $regras['AD9Meses'] = & $r $false 'AD_HABILITADA' ('ExigirContaADDesabilitada=true e a conta no AD {0}' -f $(if ($ad.Habilitada -eq $true) { 'está HABILITADA' } else { 'tem estado Enabled desconhecido' }))
                    } else { $regras['AD9Meses'] = & $r $true 'AD_INATIVO' $ad.Motivo }
                }
                'AtivoRecente' { $regras['AD9Meses'] = & $r $false 'AD_RECENTE' $ad.Motivo }
                default { $regras['AD9Meses'] = & $r $false $(if ("$($ad.Codigo)") { "$($ad.Codigo)" } else { 'AD_INDET' }) $ad.Motivo $true }
            }
        }
    }
    # ---- regra efetiva (precedência) ----
    $efetiva = 'Nenhuma'
    foreach ($k in $ordem) { if ($regras[$k].Satisfeita) { $efetiva = $k; break } }

    # ---- estado ----
    $prot = @(@($Evidencia.Protecoes) | Where-Object { "$_" })
    $codProt = @($prot | ForEach-Object { if ("$_" -match '^\[([A-Z0-9_]+)\]') { $Matches[1] } })
    $protDef = @($codProt | Where-Object { $_ -notmatch '_INDET$' -and $_ -ne 'TIPO' })
    $aplic = @($ordem | Where-Object { $regras[$_].Aplicavel })
    $motRegras = @($aplic | ForEach-Object { '[{0}] {1}: {2}' -f $regras[$_].Codigo, $rot[$_], $regras[$_].Motivo })
    if (-not $vig) {
        $motRegras = @(('[RELOGIO] {0}' -f $regras['Local365'].Motivo))
    }
    $estado = $null; $motivos = @()
    if ($Escopo -eq 'AD9Meses' -and $tipo -ne 'Domínio') {
        $estado = 'ForaDoEscopo'; $motivos = @(('[ESCOPO] identidade {0}: a AD >9 meses só avalia perfis de conta de domínio' -f $tipo)) + $prot
    } elseif ($Escopo -eq 'Local180' -and $semPerfil) {
        $estado = 'ForaDoEscopo'; $motivos = @('[ESCOPO] conta sem perfil: a Local >180 dias só remove perfis (com backup)') + $prot
    } elseif ($efetiva -eq 'Nenhuma') {
        # proteção COMPROVADA (carregado, sessão, administrador...) => Bloqueado, sem
        # depender de prova de idade; senão prova ausente => Indeterminado; atividade => Preservado
        $indet = (@($aplic | Where-Object { $regras[$_].Indeterminada }).Count -gt 0) -or (-not $vig)
        $estado = if ($protDef.Count) { 'Bloqueado' } elseif ($indet) { 'Indeterminado' } else { 'Preservado' }
        $motivos = @($prot) + @($motRegras)
    } elseif ($prot.Count) {
        $estado = if ($protDef.Count) { 'Bloqueado' } else { 'Indeterminado' }
        $motivos = @($prot)
    } elseif ($Escopo -ne 'Todas' -and $efetiva -ne $Escopo) {
        $estado = 'ForaDoEscopo'
        $motivos = @(('[REGRA_EFETIVA] a regra efetiva é {0} (precedência) — fora do escopo {1}; o backup segue a regra efetiva' -f $rot[$efetiva], $rot[$Escopo]))
    } else {
        $pr = if ($Permissoes -and $Permissoes.PSObject.Properties[$efetiva]) { $Permissoes.$efetiva } else { $null }
        if (-not $pr -or $pr.Autorizado -ne $true) {
            $estado = 'NaoAutorizado'
            $motivos = if ($pr) { @($pr.Motivos) } else { @('[TRAVA] permissões da regra não informadas') }
        } else { $estado = 'Autorizado' }
    }

    # ---- backup e ações: SEMPRE da regra efetiva ----
    $backup = switch ($efetiva) { 'Local180' { 'Obrigatorio' } 'AD9Meses' { 'Nenhum' } 'Local365' { 'Nenhum' } default { 'NaoSeAplica' } }
    $acoes = @()
    switch ($efetiva) {
        'Local180' { $acoes += 'BackupVerificado'; if ($tipo -eq 'Local') { $acoes += 'RemoverContaLocal' }; $acoes += 'RemoverPerfil' }
        'AD9Meses' { $acoes += 'RemoverPerfil' }
        'Local365' { if ($tipo -eq 'Local') { $acoes += 'RemoverContaLocal' }; if (-not $semPerfil) { $acoes += 'RemoverPerfil' } }
    }
    $txtLocal = if ($estLoc -eq 'Valido' -or $estLoc -eq 'Futuro') { 'em {0:u} ({1})' -f ([datetime]$loc.UltimoUsoUtc), $loc.Fonte } else { 'sem prova' }
    $expl = switch ($efetiva) {
        'Local365' { 'Local >365 dias: {0}. Precede AD >9 meses e Local >180 dias. SEM backup.' -f $regras['Local365'].Motivo }
        'AD9Meses' { 'AD >9 meses (classificação pelo AD, independente do uso local): {0}. Uso local {1} — não exigido pela regra. Remove só o perfil local; a conta no AD é preservada. SEM backup.' -f $regras['AD9Meses'].Motivo, $txtLocal }
        'Local180' { 'Local >180 dias: {0}. Backup verificado obrigatório antes de remover.' -f $regras['Local180'].Motivo }
        default    { 'nenhuma regra satisfeita — preservado' }
    }
    $datas = [pscustomobject]@{
        AgoraUtc = $agU; Limite180Utc = $lim180; Limite365Utc = $lim365; Limite9MesesUtc = $lim9
        LocalUtc = $(if ($estLoc -eq 'Valido' -or $estLoc -eq 'Futuro') { [datetime]$loc.UltimoUsoUtc } else { $null })
        LocalFonte = $(if ($loc) { $loc.Fonte } else { 'nenhuma' }); LocalEstado = $estLoc
        ADUtc = $(if ($ad -and $ad.MaiorLogonUtc) { [datetime]$ad.MaiorLogonUtc } else { $null }); ADFonte = $(if ($ad) { $ad.FonteMaiorLogon } else { $null })
        ADEstado = $(if ($tipo -ne 'Domínio') { 'NaoAplicavel' } elseif ($ad) { "$($ad.Estado)" } else { 'NaoConsultado' })
        ADCobertura = $(if ($ad -and $ad.PSObject.Properties['Cobertura']) { $ad.Cobertura } else { $null })
    }
    return [pscustomobject]@{
        Regra = $efetiva; Rotulo = $rot[$efetiva]; Estado = $estado; Escopo = $Escopo
        Candidato = (($efetiva -ne 'Nenhuma') -and ($prot.Count -eq 0)); Autorizado = ($estado -eq 'Autorizado')
        Backup = $backup; Acoes = @($acoes); AcoesPermitidas = @(if ($estado -eq 'Autorizado') { $acoes })
        Origem = $(switch ($efetiva) { 'AD9Meses' { 'AD' } 'Nenhuma' { '' } default { 'Local' } }); Explicacao = $expl
        Motivos = @($motivos | Select-Object -Unique); Protecoes = @($prot); Regras = [pscustomobject]$regras; Datas = $datas
        Tipo = $tipo; SemPerfil = $semPerfil; ReferenciaVigente = $vig
    }
}

function Get-DecisaoSelecaoSemBackup {
    <#
      PURA (7.9): decisão da SELEÇÃO SEM BACKUP de UM perfil (o contexto
      SemBackupSelecao de Get-DecisaoPoliticaPerfil). Regra confirmada:
        ElegivelSemBackup = evidência local confiável E proteções comprovadas E
          (UltimoUsoLocalUtc <= AgoraUtc - 364 dias  [ramo Local364]
           OU (UltimoUsoLocalUtc <= AgoraUtc - 270 dias E ForaADComprovado)  [ramo Local270ForaAD])
        PreSelecionado = ElegivelSemBackup
      Datas EXATAS em UTC (nunca texto ou dias arredondados; os dias exibidos
      são só a duração). O ramo de 364 dias independe do AD (conta presente,
      ativa ou de existência desconhecida não o veta por isso) — privilégio e
      demais proteções continuam valendo. O de 270 dias exige presença
      AusenteComprovado ou LocalConfirmada (Get-AvaliacaoPresencaAD): conta
      desabilitada ou sem logon recente CONTINUA presente no AD.
      Ação: só RemoverPerfil — nunca a conta local nem a do AD. SEM backup.
      Estados: Autorizado | NaoAutorizado (elegível, sem consentimento) |
      Bloqueado (proteção comprovada) | Indeterminado (prova ausente, futura,
      sentinela, ausência no AD não comprovada, proteção indeterminada) |
      Preservado (abaixo dos limites ou conta presente no AD com 270–363 dias).
    #>
    param($Evidencia, $Referencia, $Autorizacao = $null)
    $rot = $Script:RotulosRegra['SemBackupSelecao']
    $agU = $null
    if ($Referencia -and $null -ne $Referencia.AgoraUtc) {
        $ag = [datetime]$Referencia.AgoraUtc
        $agU = if ($ag.Kind -eq [DateTimeKind]::Local) { $ag.ToUniversalTime() } else { [datetime]::SpecifyKind($ag, [DateTimeKind]::Utc) }
    }
    $vig = [bool]($Referencia -and $Referencia.Vigente -eq $true -and $null -ne $agU)
    $loc = $Evidencia.Local; $pres = $Evidencia.PresencaAD
    $estLoc = if ($loc) { "$($loc.Estado)" } else { 'SemFonte' }
    $lim364 = $null; $lim270 = $null; $u = $null; $dias = $null
    if ($null -ne $agU) { $lim364 = $agU.AddDays(-$Script:DiasSelecaoSemBackupLocal); $lim270 = $agU.AddDays(-$Script:DiasSelecaoSemBackupForaAD) }
    if ($estLoc -eq 'Valido' -or $estLoc -eq 'Futuro') { $u = [datetime]$loc.UltimoUsoUtc }
    if ($null -ne $u -and $null -ne $agU) { $dias = ($agU - $u).TotalDays }
    $foraAD = [bool]($pres -and $pres.ForaAD -eq $true)
    $r364 = $vig -and $estLoc -eq 'Valido' -and ($u -le $lim364)
    $r270 = $vig -and $estLoc -eq 'Valido' -and ($u -le $lim270) -and $foraAD
    $ramo = if ($r364) { 'Local364' } elseif ($r270) { 'Local270ForaAD' } else { $null }
    $prot = @(@($Evidencia.Protecoes) | Where-Object { "$_" })
    $codProt = @($prot | ForEach-Object { if ("$_" -match '^\[([A-Z0-9_]+)\]') { $Matches[1] } })
    $protDef = @($codProt | Where-Object { $_ -notmatch '_INDET$' -and $_ -ne 'TIPO' })
    $txtPres = if ($pres) { '{0} [{1}]' -f $pres.Estado, $pres.Codigo } else { 'NaoConsultado' }
    $estado = $null; $motivos = @()
    if (-not $vig) {
        $estado = 'Indeterminado'; $motivos = @(('[RELOGIO] idade não comprovada — referência temporal não vigente{0}' -f $(if ($Referencia -and $Referencia.Motivo) { ': ' + $Referencia.Motivo } else { '' }))) + $prot
    } elseif ($protDef.Count) {
        $estado = 'Bloqueado'; $motivos = @($prot)
    } elseif ($estLoc -eq 'Futuro') {
        $estado = 'Indeterminado'; $motivos = @(('[DATA_FUTURA] {0}' -f $loc.Motivo)) + $prot
    } elseif ($estLoc -ne 'Valido') {
        $estado = 'Indeterminado'; $motivos = @(('[LOCAL_SEM_PROVA] {0}' -f $(if ($loc -and $loc.Motivo) { $loc.Motivo } else { 'sem fonte confiável de último uso local — ausência de histórico não comprova inatividade' }))) + $prot
    } elseif ($u -gt $lim270) {
        # abaixo dos DOIS limites: preservado pela idade — proteção indeterminada não muda isso (não há o que liberar)
        $estado = 'Preservado'; $motivos = @(('[ABAIXO_LIMITE] uso local há {0} dia(s) — abaixo de 270 (e de 364)' -f [Math]::Floor($dias)))
    } elseif (-not $r364 -and $pres -and "$($pres.Estado)" -eq 'Presente') {
        # 270–363 dias com a conta no AD: nenhum ramo se aplica, qualquer que seja o privilégio
        $estado = 'Preservado'; $motivos = @(('[AD_PRESENTE] uso local há {0} dia(s) (270–363) e a conta EXISTE no AD{1}: só o ramo de 364 dias se aplicaria' -f [Math]::Floor($dias), $(if ($pres.Habilitada -eq $false) { ' (desabilitada, mas existente)' } else { '' })))
    } elseif ($prot.Count) {
        $estado = 'Indeterminado'; $motivos = @($prot)
    } elseif ($ramo) {
        if ($Autorizacao -and $Autorizacao.Autorizado -eq $true) { $estado = 'Autorizado' }
        else { $estado = 'NaoAutorizado'; $motivos = $(if ($Autorizacao) { @($Autorizacao.Motivos) } else { @('[TRAVA] autorização da seleção sem backup não informada') }) }
    } else {
        $estado = 'Indeterminado'; $motivos = @(('[AD_AUSENCIA_NAO_COMPROVADA] uso local há {0} dia(s) (270–363): ausência no AD não comprovada — {1}' -f [Math]::Floor($dias), $(if ($pres) { $pres.Motivo } else { 'presença não avaliada' })))
    }
    $regra = if ($ramo) { 'SemBackupSelecao' } else { 'Nenhuma' }
    $acoes = @(if ($ramo) { 'RemoverPerfil' })
    $txtLoc = if ($null -ne $u) { 'uso local em {0:u} ({1}), há {2} dia(s)' -f $u, $loc.Fonte, [Math]::Floor($dias) } else { 'uso local sem prova' }
    $expl = switch ($ramo) {
        'Local364'       { '{0} — 364 dias ou mais: a presença no AD não importa neste ramo ({1}); proteções verificadas. Remove só o PERFIL local, SEM backup; nenhuma conta (local ou do AD) é removida.' -f $txtLoc, $txtPres }
        'Local270ForaAD' { '{0} — 270 dias ou mais e conta FORA do AD comprovada ({1}). Remove só o PERFIL local, SEM backup; nenhuma conta é removida.' -f $txtLoc, $pres.Motivo }
        default          { 'fora dos critérios da seleção sem backup ({0}; presença no AD: {1}) — preservado' -f $txtLoc, $txtPres }
    }
    return [pscustomobject]@{
        Regra = $regra; Rotulo = $(if ($ramo) { $rot } else { 'nenhuma' }); Estado = $estado; Escopo = 'SemBackupSelecao'; Contexto = 'SemBackupSelecao'
        VersaoRegra = $Script:VersaoRegraSelecaoSemBackup; Ramo = $ramo
        Elegivel = ([bool]$ramo -and $estado -in @('Autorizado', 'NaoAutorizado'))
        Candidato = ([bool]$ramo -and $prot.Count -eq 0); Autorizado = ($estado -eq 'Autorizado')
        Backup = $(if ($ramo) { 'Nenhum' } else { 'NaoSeAplica' }); Acoes = @($acoes); AcoesPermitidas = @(if ($estado -eq 'Autorizado') { $acoes })
        Origem = $(switch ($ramo) { 'Local270ForaAD' { $(if ($pres -and $pres.Estado -eq 'LocalConfirmada') { 'Local + identidade local' } else { 'Local + AD (ausência)' }) } 'Local364' { 'Local' } default { '' } })
        Explicacao = $expl; Motivos = @($motivos | Select-Object -Unique); Protecoes = @($prot)
        # TRUNCADO (nunca arredondado): 363,99999 dias não pode aparecer como 364 num perfil fora do ramo de 364
        DiasSemUsoLocal = $(if ($null -ne $dias) { [Math]::Truncate($dias * 10000) / 10000 } else { $null })
        PresencaAD = $(if ($pres) { [pscustomobject]@{ Estado = $pres.Estado; Codigo = $pres.Codigo; ForaAD = [bool]$pres.ForaAD; Motivo = $pres.Motivo } } else { $null })
        Datas = [pscustomobject]@{
            AgoraUtc = $agU; Limite364Utc = $lim364; Limite270Utc = $lim270
            LocalUtc = $u; LocalFonte = $(if ($loc) { $loc.Fonte } else { 'nenhuma' }); LocalEstado = $estLoc
            ADEstado = $(if ($pres) { "$($pres.Estado)" } else { 'NaoConsultado' }); ADUtc = $null; ADFonte = $null; Limite9MesesUtc = $null; Limite180Utc = $null; Limite365Utc = $null
        }
        Tipo = "$($Evidencia.Tipo)"; SemPerfil = [bool]$Evidencia.SemPerfil; ReferenciaVigente = $vig
    }
}

function Get-MotivosTemporaisRegra {
    <#
      PURA (7.5): motivos TEMPORAIS de uma decisão vistos por UMA regra (escopo
      de Test-ProtectedUser e das revalidações): vazio quando a regra efetiva é
      a pedida; [REGRA_EFETIVA] quando outra regra tem precedência; senão o
      código da própria regra ([ABAIXO_LIMITE], [SEM_FONTE], [AD_RECENTE]...).
    #>
    param($Decisao, [ValidateSet('Local180', 'AD9Meses', 'Local365')][string]$Regra)
    $rot = @{ Local180 = 'Local >180 dias'; AD9Meses = 'AD >9 meses'; Local365 = 'Local >365 dias' }
    if (-not $Decisao.ReferenciaVigente) {
        return @(('[RELOGIO] {0}' -f $Decisao.Regras.$Regra.Motivo), ('[SEM_REFERENCIA] {0}' -f $Decisao.Regras.$Regra.Motivo))
    }
    if ($Decisao.Regra -eq $Regra) { return @() }
    $x = $Decisao.Regras.$Regra
    if ($x.Satisfeita) { return @(('[REGRA_EFETIVA] a regra efetiva é {0} (precedência) — fora do escopo {1}; o backup segue a regra efetiva' -f $Decisao.Rotulo, $rot[$Regra])) }
    return @(('[{0}] {1}' -f $x.Codigo, $x.Motivo))
}

function Get-ReferenciaTemporalDecisao {
    <# 7.5 — referência para a decisão única: vigente (evidência validada, âncora coerente) e o "agora" validado. Lê só o estado. #>
    $vig = [bool](Test-ReferenciaTemporalVigente)
    $ag = if ($vig) { Get-AgoraUtc } else { Get-RelogioParedeUtc }
    return [pscustomobject]@{ Vigente = $vig; AgoraUtc = $ag; Motivo = $Script:Estado.MotivoReferenciaTemporal }
}

function Get-MotivosProtecaoPerfil {
    <#
      7.5 — proteções NÃO temporais de um perfil, iguais em TODAS as regras:
      SID, dependências (serviços/tarefas), privilégio LOCAL (Administradores e
      demais grupos privilegiados, inclusive aninhados, e grupos configurados),
      privilégio no AD (tokenGroups transitivo + grupo primário; adminCount é
      só VETO), SIDs protegidos adicionais, Entra ID (papéis não verificáveis),
      contas internas, perfil especial, perfil carregado, usuário atual,
      sessões e caminho. Não decide idade nem permissão.
    #>
    param($Perfil, $Admins, $ContasLocais, [string]$MachineSid, $Dependencias = $null, [string]$Tipo = '', $PrivilegioAD = $null)
    $m = @()
    $sid = "$($Perfil.SID)"
    $nome = Split-Path $Perfil.LocalPath -Leaf
    if (-not $Tipo) { $Tipo = Get-TipoIdentidade -Sid $sid -ContasLocais $ContasLocais -MachineSid $MachineSid }
    if (-not $sid -or $sid -notmatch '^S-1-') { $m += '[SID] SID inválido ou não validável' }
    $m += @(Get-BloqueioDependencia -Dependencias $Dependencias -Sid $sid -Tipo $Tipo)
    if (-not $Admins.Confiavel)          { $m += '[ADMIN_INDET] não foi possível confirmar privilégios administrativos' }
    if (-not $Admins.AninhadosCompletos) { $m += '[ADMIN_INDET] administrador INDETERMINADO (grupo aninhado não expandido)' }
    if ($Admins.Sids -contains $sid)     { $m += '[ADMIN] membro do grupo Administradores, de outro grupo local privilegiado ou de grupo protegido configurado (direto ou aninhado)' }
    if ($sid -and (@($Script:Config.SidsProtegidosAdicionais) -contains $sid.ToUpperInvariant())) { $m += '[PROTEGIDO_CONFIG] SID listado em SidsProtegidosAdicionais' }
    if ($Tipo -eq 'Domínio') {
        if ($PrivilegioAD -and $PrivilegioAD.PSObject.Properties['Privilegiada'] -and $PrivilegioAD.Privilegiada -eq $true) {
            $m += ('[AD_PRIVILEGIADA] conta administrativa/protegida no AD{0} — nunca removida' -f $(if ($PrivilegioAD.PSObject.Properties['Motivo'] -and $PrivilegioAD.Motivo) { ': ' + $PrivilegioAD.Motivo } else { '' }))
        } elseif (-not ($PrivilegioAD -and $PrivilegioAD.PSObject.Properties['Privilegiada'] -and $PrivilegioAD.Privilegiada -eq $false)) {
            $m += ('[AD_PRIVILEGIO_INDET] privilégio da conta no AD não verificado{0} — perfil preservado' -f $(if ($PrivilegioAD -and $PrivilegioAD.PSObject.Properties['Motivo'] -and $PrivilegioAD.Motivo) { ': ' + $PrivilegioAD.Motivo } else { '' }))
        }
    }
    if ($Tipo -eq 'EntraID') { $m += '[ENTRA_PRIVILEGIO_INDET] papéis do Microsoft Entra ID (ex.: administrador de dispositivo) não são verificáveis localmente — perfil preservado' }
    if ($sid -match '^S-1-5-(18|19|20)$')      { $m += '[INTERNA] conta interna do Windows (SYSTEM/LOCAL SERVICE/NETWORK SERVICE)' }
    if ($sid -match '^S-1-5-80')               { $m += '[SERVICO] conta de serviço (NT SERVICE)' }
    if ($sid -match '^S-1-5-82')               { $m += '[SERVICO] conta de pool de aplicativos (IIS)' }
    if ($sid -match '-(500|501|502|503|504)$') { $m += '[RID] RID reservado do Windows' }
    if ($Script:ContasProtegidasNome -icontains $nome) { $m += '[NOME] nome de conta protegida' }
    if ($Perfil.Special)                       { $m += '[ESPECIAL] perfil especial do Windows' }
    if ($Perfil.Loaded)                        { $m += '[CARREGADO] perfil carregado (em uso)' }
    if ($sid -eq $Script:Ambiente.UsuarioSID)  { $m += '[ATUAL] contexto de execução atual' }
    if ($Script:Ambiente.SessoesCompleto -ne $true) { $m += '[SESSAO_INDET] inventário de sessões incompleto — não é possível afirmar que não há sessão' }
    foreach ($s in @($Script:Ambiente.Sessoes)) {
        if (Test-SessaoCorresponde -Sessao $s -Sid $sid -Nome $nome) { $m += "[SESSAO] sessão ativa/desconectada ($($s.Estado))"; break }
    }
    $pai = Get-CaminhoNormalizado (Split-Path (Get-CaminhoNormalizado $Perfil.LocalPath) -Parent)
    if ($pai -ine (Get-CaminhoNormalizado $Script:RaizPerfis)) { $m += '[CAMINHO] perfil não é filho direto de C:\Users' }
    return @($m | Select-Object -Unique)
}

function Get-MotivosProtecaoContaSemPerfil {
    <# 7.5 — proteções NÃO temporais de uma conta local COMUM sem perfil (mesmas fontes de sessão, dependência e privilégio dos perfis). #>
    param([string]$Sid, $Conta, $Admins, $Dependencias)
    $m = @()
    if (-not $Admins.Confiavel -or -not $Admins.AninhadosCompletos) { $m += '[ADMIN_INDET] associação administrativa indeterminada' }
    if ($Admins.Sids -contains $Sid) { $m += '[ADMIN] membro do grupo Administradores ou de outro grupo privilegiado' }
    if (@($Script:Config.SidsProtegidosAdicionais) -contains "$Sid".ToUpperInvariant()) { $m += '[PROTEGIDO_CONFIG] SID listado em SidsProtegidosAdicionais' }
    if ($Sid -match '-(500|501|502|503|504)$') { $m += '[RID] RID reservado do Windows' }
    if ($Sid -eq $Script:Ambiente.UsuarioSID) { $m += '[ATUAL] contexto de execução atual' }
    if ($Script:ContasProtegidasNome -icontains $Conta.Nome) { $m += '[NOME] nome de conta protegida' }
    if ($Script:ContasLocaisCompleto -ne $true) { $m += '[CONTAS_INDET] inventário de contas locais incompleto' }
    if ($Script:Ambiente.SessoesCompleto -ne $true) { $m += '[SESSAO_INDET] inventário de sessões incompleto' }
    if (@($Script:Ambiente.Sessoes | Where-Object { Test-SessaoCorresponde -Sessao $_ -Sid $Sid -Nome $Conta.Nome }).Count -gt 0) { $m += '[SESSAO] conta com sessão' }
    $m += @(Get-BloqueioDependencia -Dependencias $Dependencias -Sid $Sid -Tipo 'Local')
    return @($m | Select-Object -Unique)
}

function Get-EvidenciaPerfil {
    <#
      7.5 — EFEITO (leitura): evidências de UM perfil para a decisão única.
        1. identidade, uso local e proteções locais (sem rede);
        2. conta de DOMÍNIO que nada mais bloqueia, com -ConsultarAD:
           privilégio no AD (tokenGroups + grupo primário; adminCount = veto) e,
           se não for privilegiada e a Local365 não estiver comprovada (ela
           precede), a atividade no AD em TODOS os DCs do domínio do SID;
        3. sem -ConsultarAD: AD "não consultado" (nunca "inativo") e privilégio
           de domínio indeterminado.
      -CacheAD reaproveita só a TOPOLOGIA dentro de uma rodada de avaliação; a
      revalidação antes de cada mutação chama SEM cache.
    #>
    param($Perfil, $Admins, $ContasLocais, [string]$MachineSid, $Dependencias, $Referencia, [switch]$ConsultarAD, [hashtable]$CacheAD = $null, [string]$Rotulo = '')
    $tipo = Get-TipoIdentidade -Sid $Perfil.SID -ContasLocais $ContasLocais -MachineSid $MachineSid
    $uso = Get-UltimoUsoPerfil -Perfil $Perfil -ContasLocais $ContasLocais
    $loc = Get-AvaliacaoUsoLocal -Uso $uso -AgoraUtc $Referencia.AgoraUtc
    $prot = @(Get-MotivosProtecaoPerfil -Perfil $Perfil -Admins $Admins -ContasLocais $ContasLocais -MachineSid $MachineSid -Dependencias $Dependencias -Tipo $tipo)
    $evAD = $null; $priv = $null; $consultou = $false
    if ($tipo -eq 'Domínio' -and $ConsultarAD -and $Referencia.Vigente -and (Test-PrecisaPrivilegioAD -Tipo $tipo -Motivos $prot)) {
        $consultou = $true
        $priv = Get-PrivilegioContaAD -Sid $Perfil.SID -CacheTopologia $CacheAD
        $prot = @(Get-MotivosProtecaoPerfil -Perfil $Perfil -Admins $Admins -ContasLocais $ContasLocais -MachineSid $MachineSid -Dependencias $Dependencias -Tipo $tipo -PrivilegioAD $priv)
        $l365 = ($loc.Estado -eq 'Valido') -and (([datetime]$loc.UltimoUsoUtc) -lt ([datetime]$Referencia.AgoraUtc).AddDays(-365))
        if ($prot.Count -eq 0 -and -not $l365) {
            $lim9 = Get-LimiteInatividadeMesesUtc -AgoraUtc ([datetime]$Referencia.AgoraUtc)
            $evAD = Get-EvidenciaAtividadeAD -Sid $Perfil.SID -LimiteUtc $lim9 -AgoraUtc ([datetime]$Referencia.AgoraUtc) -CacheTopologia $CacheAD -Rotulo $Rotulo
        }
    }
    return [pscustomobject]@{
        Sid = "$($Perfil.SID)"; Nome = (Split-Path $Perfil.LocalPath -Leaf); Caminho = $Perfil.LocalPath; Tipo = $tipo; SemPerfil = $false
        Uso = $uso; Local = $loc; AD = $(if ($evAD) { $evAD.Avaliacao } else { $null }); EvidenciaAD = $evAD; ADConsultado = $consultou
        PrivilegioAD = $priv; Protecoes = $prot
    }
}

function Get-EvidenciaContaSemPerfil {
    <# 7.5 — EFEITO leve: evidências de uma conta local COMUM sem perfil. Único dado de idade aceito: LastLogon do SAM (sem ele, nada é provado). #>
    param([string]$Sid, $Conta, $Admins, $Dependencias, $Referencia)
    $uso = [pscustomobject]@{ TemFonteConfiavel = [bool]$Conta.LastLogon; DataConservadora = $Conta.LastLogon; FonteConfiavel = 'Conta local (LastLogon do SAM)'
                              UltimoUsoConfiavel = $Conta.LastLogon; UltimoUsoAuxiliar = $null; FonteAuxiliar = 'nenhuma' }
    return [pscustomobject]@{
        Sid = $Sid; Nome = "$($Conta.Nome)"; Caminho = $null; Tipo = 'Local'; SemPerfil = $true; Uso = $uso
        Local = (Get-AvaliacaoUsoLocal -Uso $uso -AgoraUtc $Referencia.AgoraUtc); AD = $null; EvidenciaAD = $null; ADConsultado = $false; PrivilegioAD = $null
        Protecoes = @(Get-MotivosProtecaoContaSemPerfil -Sid $Sid -Conta $Conta -Admins $Admins -Dependencias $Dependencias)
    }
}

function ConvertTo-ItemPlano {
    <# PURA (7.5): evidência + decisão -> linha do plano/relatório (sem objetos .NET/CIM). #>
    param($Evidencia, $Decisao, [double]$AgoraSeg = 0)
    $iso = { param($d) if ($d) { ([datetime]$d).ToString('o') } else { $null } }
    return [pscustomobject]@{
        Nome = $Evidencia.Nome; SID = $Evidencia.Sid; Caminho = $Evidencia.Caminho; Tipo = $Evidencia.Tipo; SemPerfil = [bool]$Evidencia.SemPerfil
        Regra = $Decisao.Regra; RegraRotulo = $Decisao.Rotulo; Estado = $Decisao.Estado; Backup = $Decisao.Backup; Acoes = @($Decisao.Acoes)
        Motivos = @($Decisao.Motivos); Explicacao = $Decisao.Explicacao; Origem = $Decisao.Origem
        LimiteUtc = (& $iso $Decisao.Datas.Limite9MesesUtc); UltimoUsoLocalUtc = (& $iso $Decisao.Datas.LocalUtc); FonteLocal = $Decisao.Datas.LocalFonte
        UltimoLogonADUtc = (& $iso $Decisao.Datas.ADUtc); EstadoAD = $Decisao.Datas.ADEstado; ADConsultado = [bool]$Evidencia.ADConsultado
        AD = $(if ($Evidencia.EvidenciaAD) { ConvertTo-ResumoEvidenciaAD -Evidencia $Evidencia.EvidenciaAD -AgoraSeg $AgoraSeg } else { $null })
        Privilegio = $(if ($Evidencia.PrivilegioAD) { [pscustomobject]@{ Privilegiada = $Evidencia.PrivilegioAD.Privilegiada; Codigo = $Evidencia.PrivilegioAD.Codigo; Motivo = $Evidencia.PrivilegioAD.Motivo } } else { $null })
        Decisao = $Decisao; Acao = 'nenhuma'; BackupResultado = $null; PosCondicao = $null; Selecionado = $false
    }
}

function Get-ContadoresPlano {
    <#
      PURA (7.5): contadores do plano por estado, regra, backup e ação. "Candidatos" = regra satisfeita sem proteção (autorizados + não autorizados).
      7.11 (Q4) — os contadores de sempre continuam (mesmos nomes e sentidos; "Removidos" só conta efeito novo: "Já ausente" não entra);
      JaAusentes e NaoConfirmados vêm da projeção central (Get-ProjecaoAlvoExclusao).
    #>
    param([object[]]$Itens = @())
    $it = @(@($Itens) | Where-Object { $_ })
    $n = { param($f) @($it | Where-Object $f).Count }
    $proj = @(foreach ($x in $it) { $ax = "$($x.Acao)"; if ($ax -and $ax -ne 'nenhuma') { Get-ProjecaoAlvoExclusao -Item $x } })   # só alvos executados
    return [pscustomobject][ordered]@{
        Perfis = (& $n { -not $_.SemPerfil }); ContasSemPerfil = (& $n { $_.SemPerfil })
        Autorizados = (& $n { $_.Estado -eq 'Autorizado' }); NaoAutorizados = (& $n { $_.Estado -eq 'NaoAutorizado' })
        Candidatos = (& $n { $_.Estado -in @('Autorizado', 'NaoAutorizado') })
        Bloqueados = (& $n { $_.Estado -eq 'Bloqueado' }); Indeterminados = (& $n { $_.Estado -eq 'Indeterminado' }); Desconhecidos = (& $n { $_.Estado -eq 'Indeterminado' })
        Preservados = (& $n { $_.Estado -eq 'Preservado' }); ForaDoEscopo = (& $n { $_.Estado -eq 'ForaDoEscopo' })
        Local180 = (& $n { $_.Regra -eq 'Local180' }); AD9Meses = (& $n { $_.Regra -eq 'AD9Meses' }); Local365 = (& $n { $_.Regra -eq 'Local365' })
        ConsultadosAD = (& $n { $_.ADConsultado }); AtivosAD = (& $n { $_.EstadoAD -eq 'AtivoRecente' }); FalhasAD = (& $n { $_.EstadoAD -eq 'Falha' })
        Simulados = (& $n { $_.Acao -eq 'Simulado' }); Removidos = (& $n { $_.Acao -eq 'Removido' })
        Abortados = (& $n { "$($_.Acao)" -like 'Abortado*' }); Falhas = (& $n { "$($_.Acao)" -like 'Falha*' -or "$($_.Acao)" -like 'Erro*' -or "$($_.Acao)" -like 'Não removido*' })   # 7.10 (F3)
        JaAusentes = @($proj | Where-Object { $_.Categoria -eq 'JaAusente' }).Count; NaoConfirmados = @($proj | Where-Object { $_.Efeito -eq 'NaoConfirmado' }).Count   # 7.11 (Q4/Q5)
    }
}

function Get-TextoTotaisSelecao {
    <# PURA (7.5): totais de uma seleção mista — com e sem backup, por regra (a política SEM BACKUP nunca some do texto). #>
    param([object[]]$Itens = @())
    $it = @(@($Itens) | Where-Object { $_ })
    $c = @{}; foreach ($k in 'Local180', 'AD9Meses', 'Local365') { $c[$k] = @($it | Where-Object { $_.Regra -eq $k }).Count }
    $com = $c.Local180; $sem = $c.AD9Meses + $c.Local365
    $partesSem = @(); if ($c.AD9Meses) { $partesSem += ('AD >9 meses: {0}' -f $c.AD9Meses) }; if ($c.Local365) { $partesSem += ('Local >365 dias: {0}' -f $c.Local365) }
    return ('{0} alvo(s) — {1} com backup verificado (Local >180 dias) · {2} SEM BACKUP{3}' -f $it.Count, $com, $sem, $(if ($partesSem.Count) { ' ({0})' -f ($partesSem -join ' · ') } else { '' }))
}

$Script:NomesModuloRegra = @{ Todas = 'Perfis inativos (políticas)'; Local180 = 'Perfis inativos 180 dias (local)'; AD9Meses = 'Perfis AD inativos 9 meses'; Local365 = 'Perfis inativos 365' }

function Get-AvaliacaoPerfis {
    <#
      7.5 — AVALIAÇÃO (somente leitura) de TODOS os perfis e das contas locais
      comuns sem perfil, pela decisão única. Devolve e publica o PLANO
      ($Script:Estado.PoliticasPerfis; com consulta AD também em
      $Script:Estado.PoliticaInativosAD para o cabeçalho). Nada é removido,
      copiado ou gravado no AD aqui.
    #>
    param([ValidateSet('Todas', 'Local180', 'AD9Meses', 'Local365')][string]$Escopo = 'Todas', [switch]$ConsultarAD, [string]$Origem = 'Menu', [string]$Modo = 'Avaliacao',
          # remoção/simulação: o AD só é consultado para identidades que ALGUMA regra do escopo pode autorizar
          [switch]$SoAutorizaveis)
    $plano = [ordered]@{
        Versao = $Script:Versao; Politica = $(if ($Escopo -eq 'AD9Meses') { 'Inativos9MesesAD' } else { $Escopo }); Escopo = $Escopo; Origem = $Origem; Modo = $Modo
        RunId = $Script:Estado.RunId; InicioParedeUtc = (Get-RelogioParedeUtc).ToString('o'); ColetadaEmSeg = (Get-SegundosMonotonicos)
        Meses = $Script:MesesPoliticaInativosAD; LimiteUtc = $null; Limites = $null; ReferenciaTemporal = $null; ReferenciaVigente = $false
        ADConsultado = [bool]$ConsultarAD; StatusConsultaAD = 'NaoConsultada'
        Autorizada = $false; MotivosAutorizacao = @(); Permissoes = $null
        Backup = $(switch ($Escopo) { 'Local180' { 'obrigatório (backup verificado)' } 'Todas' { 'pela regra: Local >180 dias com backup; AD >9 meses e Local >365 dias SEM BACKUP' } default { 'SEM BACKUP (regra {0})' -f $Script:RotulosRegra[$Escopo] } })
        Janela = $Script:JanelaResidualAD; Falha = $null
        Itens = New-Object System.Collections.ArrayList; Contadores = $null
    }
    $plano.Alvos = $plano.Itens   # compatibilidade (rc6): mesma lista
    $perm0 = [ordered]@{}; foreach ($k in $Script:RegrasPerfil) { $perm0[$k] = Get-DecisaoAutorizacaoExclusao -Politica $k }
    $plano.Permissoes = [pscustomobject]$perm0
    if ($Escopo -eq 'Todas') { $plano.Autorizada = (@($Script:RegrasPerfil | Where-Object { $perm0[$_].Autorizado }).Count -gt 0); $plano.MotivosAutorizacao = @($Script:RegrasPerfil | ForEach-Object { $perm0[$_].Motivos } | Select-Object -Unique) }
    else { $plano.Autorizada = [bool]$perm0[$Escopo].Autorizado; $plano.MotivosAutorizacao = @($perm0[$Escopo].Motivos) }

    $perfis = @()
    try { $perfis = @(Get-CimInstance -ClassName Win32_UserProfile -ErrorAction Stop) }
    catch {
        $plano.Falha = ('Win32_UserProfile falhou: {0}' -f (Get-ErroDescricao $_))
        Write-Log ('{0}. Nenhuma avaliação.' -f $plano.Falha) 'ERRO'
        $plano.Contadores = Get-ContadoresPlano @()
        $Script:Estado.PoliticasPerfis = [pscustomobject]$plano
        Add-PlanoHistorico -Plano $Script:Estado.PoliticasPerfis   # 7.8 (QA-07) — falha também fica no histórico
        return $Script:Estado.PoliticasPerfis
    }
    $admins = Get-SidsAdministradores
    $contas = Get-ContasLocaisMap
    $machineSid = Get-MachineSid
    $deps = Get-DependenciasDeContas
    $null = Test-ReferenciaTemporal -Perfis $perfis
    $null = Update-SessoesAmbiente
    $ref = Get-ReferenciaTemporalDecisao
    $plano.ReferenciaVigente = [bool]$ref.Vigente; $plano.ReferenciaTemporal = $Script:Estado.MotivoReferenciaTemporal
    if ($ref.Vigente) {
        $ag = [datetime]$ref.AgoraUtc
        $l9 = Get-LimiteInatividadeMesesUtc -AgoraUtc $ag
        $plano.LimiteUtc = $l9.ToString('o')
        $plano.Limites = [pscustomobject]@{ AgoraUtc = $ag.ToString('o'); Local180Utc = $ag.AddDays(-180).ToString('o'); Local365Utc = $ag.AddDays(-365).ToString('o'); AD9MesesUtc = $l9.ToString('o') }
    }
    Write-Log ('Políticas de perfis — escopo {0}; referência {1}; limites: Local >180 dias {2} | AD >9 meses {3} | Local >365 dias {4} (comparação estrita, UTC); consulta AD: {5}.' -f `
        $Escopo, $(if ($ref.Vigente) { 'validada' } else { 'NÃO vigente — nenhuma idade é comprovada' }),
        $(if ($plano.Limites) { $plano.Limites.Local180Utc } else { 'n/d' }), $(if ($plano.Limites) { $plano.Limites.AD9MesesUtc } else { 'n/d' }), $(if ($plano.Limites) { $plano.Limites.Local365Utc } else { 'n/d' }),
        $(if ($ConsultarAD) { 'sim (somente leitura)' } else { 'NÃO — perfis de domínio ficam indeterminados' })) 'INFO'
    $cache = @{}
    if ($ConsultarAD) { $Script:PrazoAvaliacaoADSeg = (Get-SegundosMonotonicos) + 60 * [Math]::Max(1, [int]$Script:Config.TempoMaximoAvaliacaoADMinutos) }
    $permTipo = @{}
    $avaliacoesAD = @()
    try {
        foreach ($p in $perfis) {
            if (-not $p.LocalPath) { continue }
            $tipoP = Get-TipoIdentidade -Sid $p.SID -ContasLocais $contas -MachineSid $machineSid
            if (-not $permTipo.ContainsKey($tipoP)) { $permTipo[$tipoP] = Get-PermissoesPoliticas -Tipo $tipoP }
            $consulta = [bool]$ConsultarAD
            if ($consulta -and $SoAutorizaveis) {
                $regrasEsc = if ($Escopo -eq 'Todas') { $Script:RegrasPerfil } else { @($Escopo) }
                $consulta = (@($regrasEsc | Where-Object { $permTipo[$tipoP].$_.Autorizado }).Count -gt 0)
            }
            $ev = Get-EvidenciaPerfil -Perfil $p -Admins $admins -ContasLocais $contas -MachineSid $machineSid -Dependencias $deps -Referencia $ref -ConsultarAD:$consulta -CacheAD $cache -Rotulo (Split-Path $p.LocalPath -Leaf)
            $d = Get-DecisaoPoliticaPerfil -Evidencia $ev -Referencia $ref -Permissoes $permTipo[$ev.Tipo] -Escopo $Escopo
            if ($ev.EvidenciaAD) { $avaliacoesAD += $ev.EvidenciaAD.Avaliacao }
            [void]$plano.Itens.Add((ConvertTo-ItemPlano -Evidencia $ev -Decisao $d -AgoraSeg (Get-SegundosMonotonicos)))
        }
        # contas locais COMUNS sem perfil: só a Local365 (LastLogon confiável), nunca backup fictício
        $sidsComPerfil = @($perfis | ForEach-Object { "$($_.SID)" })
        $permSem = Get-PermissoesPoliticas -Tipo 'Local' -SemPerfil $true
        foreach ($sid in @($contas.Keys)) {
            if ($sidsComPerfil -contains $sid) { continue }
            $ev = Get-EvidenciaContaSemPerfil -Sid $sid -Conta $contas[$sid] -Admins $admins -Dependencias $deps -Referencia $ref
            $d = Get-DecisaoPoliticaPerfil -Evidencia $ev -Referencia $ref -Permissoes $permSem -Escopo $Escopo
            [void]$plano.Itens.Add((ConvertTo-ItemPlano -Evidencia $ev -Decisao $d))
        }
    } finally { $Script:PrazoAvaliacaoADSeg = $null }
    if ($ConsultarAD) { $plano.StatusConsultaAD = Get-StatusConsultaAD -Avaliacoes $avaliacoesAD }
    $plano.Contadores = Get-ContadoresPlano @($plano.Itens)
    foreach ($i in $plano.Itens) {
        Write-Log ('PLANO | {0} | {1} | {2} | {3} | regra {4} | backup {5} | local {6} | AD {7} {8} | {9}' -f $i.Estado, $i.Nome, $i.SID, $i.Tipo, $i.Regra, $i.Backup,
            $(if ($i.UltimoUsoLocalUtc) { $i.UltimoUsoLocalUtc } else { 'sem prova' }), $i.EstadoAD, $(if ($i.UltimoLogonADUtc) { $i.UltimoLogonADUtc } else { '' }),
            $(if ($i.Estado -eq 'Autorizado') { $i.Explicacao } else { @($i.Motivos) -join ' / ' })) $(if ($i.Estado -in @('Autorizado', 'NaoAutorizado')) { 'INFO' } else { 'DETAL' }) -SemConsole:($i.Estado -notin @('Autorizado', 'NaoAutorizado'))
    }
    $c = $plano.Contadores
    Write-Log ('Avaliação: {0} perfil(is) + {1} conta(s) sem perfil | autorizados {2} | não autorizados {3} | bloqueados {4} | indeterminados {5} | preservados {6} | fora do escopo {7} | por regra: Local >180 dias {8}, AD >9 meses {9}, Local >365 dias {10} | consulta AD: {11}' -f `
        $c.Perfis, $c.ContasSemPerfil, $c.Autorizados, $c.NaoAutorizados, $c.Bloqueados, $c.Indeterminados, $c.Preservados, $c.ForaDoEscopo, $c.Local180, $c.AD9Meses, $c.Local365, $plano.StatusConsultaAD) 'INFO'
    $obj = [pscustomobject]$plano
    $Script:Estado.PoliticasPerfis = $obj   # último plano (compatibilidade)
    if ($ConsultarAD) { $Script:Estado.PoliticaInativosAD = $obj }
    # 7.8 (QA-07) — o plano entra no HISTÓRICO da sessão e os totais de perfis passam a ser da SESSÃO (união por
    # identidade): antes cada avaliação reescrevia analisados/candidatos — uma avaliação vazia zerava a execução anterior
    Add-PlanoHistorico -Plano $obj
    return $obj
}

# ---- 7.5: tabela de candidatos e plano (renderização PURA) ------------------

$Script:OrdemEstadosPlano = @('Autorizado', 'NaoAutorizado', 'Bloqueado', 'Indeterminado', 'ForaDoEscopo', 'Preservado')

function Get-ItensOrdenadosPlano {
    <# PURA (7.5): itens na ORDEM da tabela (grupo de estado, depois nome) — a numeração da seleção é esta. #>
    param([object[]]$Itens = @())
    $pos = @{ Autorizado = 0; NaoAutorizado = 1; Bloqueado = 2; Indeterminado = 3; ForaDoEscopo = 4; Preservado = 5 }
    return @(@($Itens) | Where-Object { $_ } | Sort-Object -Property @{ Expression = { $k = $pos["$($_.Estado)"]; if ($null -eq $k) { 99 } else { $k } } }, @{ Expression = { "$($_.Nome)" } })
}

function ConvertTo-TextoDataTabela {
    <# PURA (7.5): data ISO/UTC -> "dd/MM/yyyy" local; ausente -> texto informado. #>
    param($Valor, [string]$Ausente = '—')
    if (-not $Valor) { return $Ausente }
    try { return ([datetime]::Parse("$Valor", [Globalization.CultureInfo]::InvariantCulture)).ToLocalTime().ToString('dd/MM/yyyy') } catch { return "$Valor" }
}

function Get-TextoEstadoItem {
    <#
      PURA (7.5): estado (ou ação executada) -> rótulo e nível de cor. O texto carrega o estado; a cor só reforça.
      7.11.1 (D4) — as ações da 7.10/7.11 ("Já ausente", "Ausente (efeito não confirmado)", "Erro (etapa X)",
      "Erro (simulação, etapa X)", "Não removido (...)") têm rótulo próprio de até 16 colunas; antes caíam no
      estado da avaliação e o alvo EXECUTADO aparecia como "AUTORIZADO" na tabela de resultado.
    #>
    param($Item)
    $acao = "$($Item.Acao)"
    if ($acao -eq 'Removido') { return [pscustomobject]@{ Texto = 'REMOVIDO'; Nivel = 'Conforme' } }
    if ($acao -eq 'Simulado') { return [pscustomobject]@{ Texto = 'SIMULADO'; Nivel = 'Info' } }
    if ($acao -like 'Abortado*') { return [pscustomobject]@{ Texto = 'ABORTADO'; Nivel = 'Atencao' } }
    if ($acao -like 'Falha*') { return [pscustomobject]@{ Texto = 'FALHA'; Nivel = 'Falha' } }
    if ($acao -eq 'Já ausente') { return [pscustomobject]@{ Texto = 'JÁ AUSENTE'; Nivel = 'Info' } }
    if ($acao -like 'Ausente (efeito*') { return [pscustomobject]@{ Texto = 'EFEITO NÃO CONF.'; Nivel = 'Atencao' } }
    if ($acao -like 'Erro (simulação*') { return [pscustomobject]@{ Texto = 'ERRO (SIMUL.)'; Nivel = 'Atencao' } }
    if ($acao -like 'Erro*') { return [pscustomobject]@{ Texto = 'ERRO'; Nivel = 'Falha' } }
    if ($acao -like 'Não removido*') { return [pscustomobject]@{ Texto = 'NÃO REMOVIDO'; Nivel = 'Falha' } }
    switch ("$($Item.Estado)") {
        'Autorizado'    { return [pscustomobject]@{ Texto = 'AUTORIZADO'; Nivel = 'Atencao' } }
        'NaoAutorizado' { return [pscustomobject]@{ Texto = 'NÃO AUTORIZADO'; Nivel = 'Info' } }
        'Bloqueado'     { return [pscustomobject]@{ Texto = 'BLOQUEADO'; Nivel = 'Info' } }
        'Indeterminado' { return [pscustomobject]@{ Texto = 'INDETERMINADO'; Nivel = 'SemDado' } }
        'ForaDoEscopo'  { return [pscustomobject]@{ Texto = 'FORA DO ESCOPO'; Nivel = 'Info' } }
        default         { return [pscustomobject]@{ Texto = 'PRESERVADO'; Nivel = 'Info' } }
    }
}

function Add-LinhasTabelaPerfis {
    <#
      PURA (7.5): tabela da avaliação, agrupada por estado (autorizados, não
      autorizados, bloqueados, indeterminados, fora do escopo, preservados),
      UMA entrada por SID, motivo COMPLETO (quebrado, nunca "(+N)").
        >= 100 colunas: #, Conta, Último local, Último AD, Política, Backup, Estado
                        e uma linha "SID · motivo";
        <  100 colunas: #, Conta, Política, Backup, Estado e as linhas
                        "local · AD · SID" e "motivo".
      -ComSelecao mostra [X]/[ ]/[-]. "AD não consultado" nunca vira "0 inativos".
    #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Itens = @(), [int]$Largura = 80, [switch]$ComSelecao, $Resumo = $null)
    $larga = ($Largura -ge 100)
    $titulos = @{ Autorizado = 'Autorizados — a opção escolhida pode removê-los'; NaoAutorizado = 'Não autorizados — regra satisfeita, permissão ausente (bloqueio explícito)'
                  Bloqueado = 'Bloqueados — proteção ativa'; Indeterminado = 'Indeterminados — prova ausente, ilegível ou incompleta (preservados)'
                  ForaDoEscopo = 'Fora do escopo desta opção — a regra efetiva é outra'; Preservado = 'Preservados — atividade recente' }
    $rotBackup = @{ Obrigatorio = 'Obrigatório'; Nenhum = 'SEM BACKUP'; NaoSeAplica = '—' }
    $rotRegra = @{ Local180 = 'Local >180 dias'; AD9Meses = 'AD >9 meses'; Local365 = 'Local >365 dias'; Nenhuma = '—' }
    $sp = New-SegmentoTela ' ' 'Padrao'
    if ($Resumo) { foreach ($t in @($Resumo)) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto "$t" -Cor 'Padrao' -Largura $Largura -Recuo 3 } }
    $lista = @(Get-ItensOrdenadosPlano -Itens $Itens)
    if ($lista.Count -eq 0) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Nenhum perfil ou conta avaliado.' -Cor 'Padrao' -Largura $Largura -Recuo 3; return }
    $sel = if ($ComSelecao) { 4 } else { 0 }
    $cab = if ($larga) { '{0}{1,3} {2,-20} {3,-12} {4,-12} {5,-16} {6,-12} {7}' -f $(if ($ComSelecao) { 'SEL ' } else { '' }), '#', 'Conta', 'Último local', 'Último AD', 'Política', 'Backup', 'Estado' }
           else { '{0}{1,3} {2,-20} {3,-16} {4,-12} {5}' -f $(if ($ComSelecao) { 'SEL ' } else { '' }), '#', 'Conta', 'Política', 'Backup', 'Estado' }
    $grupo = $null; $n = 0
    foreach ($i in $lista) {
        $n++
        if ("$($i.Estado)" -ne $grupo) {
            $grupo = "$($i.Estado)"
            $qtd = @($lista | Where-Object { "$($_.Estado)" -eq $grupo }).Count
            Add-LinhaTela -Destino $Destino -Segmentos @()
            Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto ('{0} ({1})' -f $titulos[$grupo], $qtd) -Cor 'Cyan' -Largura $Largura -Recuo 3
            Add-LinhaTela -Destino $Destino -Segmentos @($sp, (New-SegmentoTela $cab 'Padrao'))
        }
        $nome = "$($i.Nome)"; $cortado = ($nome.Length -gt 20)
        $nomeCel = if ($cortado) { $nome.Substring(0, 19) + '…' } else { $nome }
        $st = Get-TextoEstadoItem -Item $i
        $mark = if (-not $ComSelecao) { '' } elseif ($i.Estado -ne 'Autorizado') { '[-] ' } elseif ($i.Selecionado) { '[X] ' } else { '[ ] ' }
        $bk = $rotBackup["$($i.Backup)"]; if (-not $bk) { $bk = '—' }
        $pol = $rotRegra["$($i.Regra)"]; if (-not $pol) { $pol = '—' }
        $adTxt = switch ("$($i.EstadoAD)") { 'NaoAplicavel' { 'n/a' } 'NaoConsultado' { 'não consult.' } default { ConvertTo-TextoDataTabela $i.UltimoLogonADUtc 'sem prova' } }
        $locTxt = ConvertTo-TextoDataTabela $i.UltimoUsoLocalUtc 'sem prova'
        $esq = if ($larga) { '{0}{1,3} {2,-20} {3,-12} {4,-12} {5,-16} ' -f $mark, $n, $nomeCel, $locTxt, $adTxt, $pol } else { '{0}{1,3} {2,-20} {3,-16} ' -f $mark, $n, $nomeCel, $pol }
        Add-LinhaTela -Destino $Destino -Segmentos @($sp, (New-SegmentoTela $esq 'Padrao'), (New-SegmentoTela ('{0,-12} ' -f $bk) $(if ($bk -eq 'SEM BACKUP') { 'Yellow' } else { 'Padrao' })), (New-SegmentoTela $st.Texto (Get-CorNivel $st.Nivel)))
        $recuo = 5 + $sel
        $pref = @(New-SegmentoTela (' ' * $recuo) 'Padrao')
        $ident = '{0}{1}' -f $(if ($cortado) { $nome + ' · ' } else { '' }), $(if ($i.SID) { "SID $($i.SID)" } else { 'SID ?' })
        if (-not $larga) {
            $adLinha = switch ("$($i.EstadoAD)") { 'NaoAplicavel' { 'AD n/a' } 'NaoConsultado' { 'AD não consultado' } default { 'AD {0} ({1})' -f (ConvertTo-TextoDataTabela $i.UltimoLogonADUtc 'sem prova'), $i.EstadoAD } }
            $ident = 'Local {0} · {1} · {2}' -f $locTxt, $adLinha, $ident
        }
        Add-LinhasQuebradas -Destino $Destino -Prefixo $pref -Texto $ident -Cor 'Padrao' -Largura $Largura -Recuo $recuo
        $mot = if ($i.Estado -eq 'Autorizado') { "$($i.Explicacao)" } else { (@($i.Motivos) -join ' · ') }
        if ($i.Acao -and "$($i.Acao)" -ne 'nenhuma') { $mot = 'Ação: {0}{1} · {2}' -f $i.Acao, $(if ($i.BackupResultado) { " (backup: $($i.BackupResultado))" } else { '' }), $mot }
        if ($mot) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(@($pref) + @(New-SegmentoTela 'Motivo: ' 'Padrao')) -Texto $mot -Cor 'Padrao' -Largura $Largura -Recuo ($recuo + 8) }
    }
}

function Add-LinhasPlanoExclusao {
    <#
      PURA (7.5): o PLANO concreto antes da confirmação — um bloco por SID com a
      regra efetiva e sua explicação (inclusive quando veio do AD), as AÇÕES
      (conta local + perfil aparecem as duas), o backup da regra e os totais
      com/sem backup. Nada é omitido por falta de espaço: o texto quebra.
    #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Itens = @(), [int]$Largura = 80, [string]$DestinoBackup = '', [bool]$Simulacao = $false)
    $sp = New-SegmentoTela ' ' 'Padrao'
    $rotRegra = @{ Local180 = 'Local >180 dias'; AD9Meses = 'AD >9 meses'; Local365 = 'Local >365 dias' }
    $k = 0
    foreach ($i in @($Itens)) {
        $k++
        Add-LinhaTela -Destino $Destino -Segmentos @()
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ('{0,2}. ' -f $k) 'Padrao')) -Texto ('{0} ({1}) — SID {2}' -f $i.Nome, $i.Tipo, $i.SID) -Cor 'Yellow' -Largura $Largura -Recuo 5
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '     Regra: ' 'Padrao') -Texto ('{0} — {1}' -f $rotRegra["$($i.Regra)"], $i.Explicacao) -Cor 'Padrao' -Largura $Largura -Recuo 12
        $acoes = @()
        if (@($i.Acoes) -contains 'RemoverContaLocal') { $acoes += '[X] CONTA LOCAL do Windows (removida primeiro; confirmada ausente antes de tocar no perfil)' }
        elseif ("$($i.Tipo)" -eq 'Domínio') { $acoes += '[ ] conta no Active Directory — PRESERVADA (nada é gravado no AD)' }
        if (@($i.Acoes) -contains 'RemoverPerfil') { $acoes += ('[X] perfil local: pasta {0} e associação ProfileList' -f $i.Caminho) }
        foreach ($a in $acoes) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '     ' 'Padrao') -Texto $a -Cor $(if ($a.StartsWith('[X]')) { 'Red' } else { 'Padrao' }) -Largura $Largura -Recuo 9 }
        $bk = if ("$($i.Backup)" -eq 'Obrigatorio') { 'Backup VERIFICADO antes de remover, em {0} (falha no backup = nenhuma remoção)' -f $(if ($DestinoBackup) { $DestinoBackup } else { '(destino não configurado)' }) } else { 'SEM BACKUP (regra {0})' -f $rotRegra["$($i.Regra)"] }
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '     Backup: ' 'Padrao') -Texto $bk -Cor $(if ("$($i.Backup)" -eq 'Obrigatorio') { 'Padrao' } else { 'Yellow' }) -Largura $Largura -Recuo 13
    }
    Add-LinhaTela -Destino $Destino -Segmentos @()
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto ('Total: {0}' -f (Get-TextoTotaisSelecao -Itens $Itens)) -Cor 'Yellow' -Largura $Largura -Recuo 3
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Cada alvo é revalidado (sessão, processos, privilégios, idade local e AD) antes da primeira alteração e depois do backup; se a regra efetiva mudar, o alvo é CANCELADO para nova avaliação.' -Cor 'Padrao' -Largura $Largura -Recuo 3
    if ($Simulacao) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto '[SIMULAÇÃO] Nada será copiado, removido ou alterado (WhatIf).' -Cor 'Cyan' -Largura $Largura -Recuo 3 }
}

function Split-LinhasEmPaginas {
    <#
      PURA (7.5): divide linhas em PÁGINAS de até Altura-1 linhas (a última é do
      prompt), com título fixo e rodapé "[Página x/y]" que diz como navegar e
      como SAIR. Nada é omitido: as páginas somam todas as linhas.
    #>
    param([object[]]$Linhas = @(), [int]$Altura = 25, [int]$Largura = 80, [string]$Titulo = '', [string]$Navegacao = 'P próxima · A anterior · ENTER continua · 0 sai')
    $todas = @($Linhas)
    $fix = New-Object System.Collections.ArrayList
    if ($Titulo) { Add-LinhasQuebradas -Destino $fix -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Titulo -Cor 'Cyan' -Largura $Largura -Recuo 1 }
    $rod = New-Object System.Collections.ArrayList
    Add-LinhasQuebradas -Destino $rod -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('[Página 9/9] {0}' -f $Navegacao) -Cor 'Yellow' -Largura $Largura -Recuo 3
    $porPag = [Math]::Max(1, ($Altura - 1) - $fix.Count - $rod.Count)
    $n = [int][Math]::Max(1, [Math]::Ceiling($todas.Count / [double]$porPag))
    $paginas = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $n; $i++) {
        $p = New-Object System.Collections.ArrayList
        foreach ($x in $fix) { [void]$p.Add($x) }
        foreach ($x in @($todas | Select-Object -Skip ($i * $porPag) -First $porPag)) { [void]$p.Add($x) }
        if ($n -gt 1) { Add-LinhasQuebradas -Destino $p -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('[Página {0}/{1}] {2}' -f ($i + 1), $n, $Navegacao) -Cor 'Yellow' -Largura $Largura -Recuo 3 }
        [void]$paginas.Add($p)
    }
    return ,$paginas
}

function Get-ResumoPlanoTexto {
    <# PURA (7.5): linhas de resumo da avaliação (contadores, consulta AD, referência). "Não consultado" nunca é "nenhum inativo". #>
    param($Plano)
    if (-not $Plano) { return @('Nenhuma avaliação de perfis nesta execução.') }
    $c = $Plano.Contadores
    $l = @()
    $l += ('Avaliação ({0}): {1} perfil(is) + {2} conta(s) sem perfil · autorizados {3} · não autorizados {4} · bloqueados {5} · indeterminados {6} · preservados {7}{8}' -f `
        $(switch ("$($Plano.Escopo)") { 'Local180' { 'Local >180 dias' } 'AD9Meses' { 'AD >9 meses' } 'Local365' { 'Local >365 dias' } default { 'todas as regras' } }),
        $c.Perfis, $c.ContasSemPerfil, $c.Autorizados, $c.NaoAutorizados, $c.Bloqueados, $c.Indeterminados, $c.Preservados, $(if ($c.ForaDoEscopo) { ' · fora do escopo {0}' -f $c.ForaDoEscopo } else { '' }))
    $l += $(if (-not $Plano.ADConsultado) { 'AD: NÃO consultado nesta avaliação — perfis de domínio ficam indeterminados ("não consultado" não é "nenhum inativo").' }
            else { 'AD: consulta {0} (somente leitura; {1} conta(s) consultada(s)).' -f $(switch ("$($Plano.StatusConsultaAD)") { 'Completa' { 'completa' } 'Parcial' { 'PARCIAL' } 'Indisponivel' { 'INDISPONÍVEL' } 'Falha' { 'com FALHA' } default { 'não realizada' } }), $c.ConsultadosAD })
    if (-not $Plano.ReferenciaVigente) { $l += ('[AVISO] Referência temporal não vigente: nenhuma idade foi comprovada ({0}).' -f $Plano.ReferenciaTemporal) }
    return @($l)
}

# ---- 7.5: interação (efeito: console) ---------------------------------------

function Show-LinhasPaginadas {
    <# 7.5 — mostra linhas renderizadas com paginação "[Página x/y]" (P próxima, A anterior, ENTER continua, 0 sai). Sem operador: tudo de uma vez. #>
    param([object[]]$Linhas = @(), [string]$Titulo = '')
    if ($Silencioso) { return }
    $dim = Get-DimensoesConsole
    # a função devolve a lista com ",": atribuir e SÓ ENTÃO enumerar (senão vira uma página só)
    $lista = Split-LinhasEmPaginas -Linhas $Linhas -Altura $dim.Altura -Largura $dim.Largura -Titulo $Titulo
    $pags = @($lista)
    if ($pags.Count -le 1 -or $NaoPausar) {
        # título INTEIRO (quebrado como no cabeçalho das páginas), não só a 1ª linha dele
        if ($Titulo) { $tit = New-Object System.Collections.ArrayList; Add-LinhasQuebradas -Destino $tit -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Titulo -Cor 'Cyan' -Largura $dim.Largura -Recuo 1; Write-LinhasTela -Linhas $tit }
        Write-LinhasTela -Linhas $Linhas; return
    }
    $i = 0
    while ($true) {
        try { Clear-Host } catch { }
        Write-LinhasTela -Linhas $pags[$i]
        $r = Read-OpcaoOperador ' Página'
        if ($null -eq $r) { return }   # 7.11 — fim da entrada: sai da paginação
        if ($r -match '^[Aa]$') { if ($i -gt 0) { $i-- }; continue }
        if ($r -match '^[Pp]$') { if ($i -lt $pags.Count - 1) { $i++ }; continue }
        if ($r -eq '0' -or $r -match '^[Xx]$') { return }
        if ($r -eq '') { if ($i -lt $pags.Count - 1) { $i++; continue }; return }
    }
}

function Invoke-PoliticasPerfis {
    <#
      7.5 — FLUXO ÚNICO das políticas de perfis: menu (5 e o atalho legado 13),
      tarefas (CLI/Corporativo), auditoria, simulação e manutenção completa.
      AVALIAR e EXCLUIR são ações distintas:
        -Acao Avaliar : só lê; nunca remove, nunca copia;
        -Acao Remover : avaliação -> tabela -> seleção -> PLANO concreto ->
                        "EXCLUIR <n>" (Interativo) ou tarefa + permissões
                        (Corporativo) -> execução por alvo com revalidação.
      Simulação (WhatIf): o mesmo fluxo, sem cópia, remoção, AD ou Registro.
      -Escopo só FILTRA o que a opção executa: regra e backup de cada alvo vêm
      da decisão única. Regra sem autorização no Menu => só avaliação; na
      automação => BLOQUEADO. Nunca roda ao abrir a ferramenta.
    #>
    param([ValidateSet('Todas', 'Local180', 'AD9Meses', 'Local365')][string]$Escopo = 'Todas',
          [ValidateSet('Avaliar', 'Remover')][string]$Acao = 'Avaliar',
          [string]$Origem = 'Menu', [switch]$ConsultarAD, [string]$NomeModulo = '')
    $nome = if ($NomeModulo) { $NomeModulo } else { $Script:NomesModuloRegra[$Escopo] }
    Register-Solicitacao -Modulos @($nome) -Origem $Origem
    $modo = if ($Acao -eq 'Avaliar' -or $Script:Estado.ModoEfetivo -eq 'Auditoria') { 'Avaliacao' } elseif ($Script:Estado.Simulacao) { 'Simulacao' } else { 'Remocao' }
    $regrasEscopo = if ($Escopo -eq 'Todas') { @($Script:RegrasPerfil) } else { @($Escopo) }
    $auts = @($regrasEscopo | ForEach-Object { Get-DecisaoAutorizacaoExclusao -Politica $_ })
    if ($modo -eq 'Remocao' -and @($auts | Where-Object { $_.Autorizado }).Count -eq 0) {
        $mot = @($auts | ForEach-Object { $_.Motivos } | Select-Object -Unique)
        if ($Origem -eq 'Menu') {
            $modo = 'Avaliacao'
            Write-Log ('Remoção BLOQUEADA ({0}) — executando SOMENTE a avaliação.' -f ((Get-CodigosMotivo $mot) -join ',')) 'AVISO'
        } else {
            Write-Log ('Política(s) {0} BLOQUEADA(S): {1}' -f (($regrasEscopo | ForEach-Object { $Script:RotulosRegra[$_] }) -join ', '), ($mot -join ' / ')) 'SKIP'
            $Script:Estado.PoliticasPerfis = [pscustomobject]@{ Versao = $Script:Versao; Escopo = $Escopo; Origem = $Origem; Modo = 'Bloqueada'; RunId = $Script:Estado.RunId; MotivosAutorizacao = $mot
                                                                ColetadaEmSeg = (Get-SegundosMonotonicos); Itens = @(); Alvos = @(); Contadores = (Get-ContadoresPlano @()); StatusConsultaAD = 'NaoConsultada'; ADConsultado = $false }
            if ($Escopo -eq 'AD9Meses') { $Script:Estado.PoliticaInativosAD = $Script:Estado.PoliticasPerfis }
            Add-PlanoHistorico -Plano $Script:Estado.PoliticasPerfis   # 7.8 (QA-07) — política bloqueada também fica no histórico
            Set-StatusModulo $nome 'BLOQUEADO' -Motivo ((Get-CodigosMotivo $mot) -join ',') -Realizado $false; return
        }
    }
    if ($modo -eq 'Remocao') {
        if (-not $Script:Ambiente.Administrador) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'privilégios insuficientes' -Realizado $false; return }
        if (-not (Enter-BloqueioManutencao)) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'outra instância em execução' -Realizado $false; return }
    }
    $rotEsc = if ($Escopo -eq 'Todas') { 'TODAS AS REGRAS' } else { $Script:RotulosRegra[$Escopo].ToUpperInvariant() }
    Write-Titulo ('POLÍTICAS DE PERFIS — {0} — {1}' -f $rotEsc, $(switch ($modo) { 'Avaliacao' { 'AVALIAÇÃO (não remove)' } 'Simulacao' { 'SIMULAÇÃO (WhatIf)' } default { 'EXCLUSÃO' } }))
    $anterior = $Script:Estado.PoliticaAtiva
    $inicio = Get-Date; $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $plano = Get-AvaliacaoPerfis -Escopo $Escopo -ConsultarAD:$ConsultarAD -Origem $Origem -Modo $modo -SoAutorizaveis:($modo -ne 'Avaliacao')
        if ($plano.Falha) { Set-StatusModulo $nome 'FALHOU' -Motivo 'inventário de perfis indisponível' -Realizado $false; return }
        $itens = @(Get-ItensOrdenadosPlano -Itens @($plano.Itens))
        $interativo = ($Script:Estado.ModoEfetivo -in @('Interativo', 'Simulacao')) -and -not $Silencioso
        if ($interativo -and $modo -eq 'Avaliacao') { Show-UserTable -Usuarios $itens -Plano $plano }
        $c = $plano.Contadores
        if ($modo -eq 'Avaliacao') {
            Set-StatusModulo $nome 'CONCLUÍDO' -Realizado $true -Resultado 'Levantamento' `
                -Motivo ('{0} autorizado(s); {1} candidato(s) pelos critérios; consulta AD {2}; avaliação não remove' -f $c.Autorizados, $c.Candidatos, $plano.StatusConsultaAD); return
        }
        $alvos = @($itens | Where-Object { $_.Estado -eq 'Autorizado' })
        if ($alvos.Count -eq 0) {
            if ($interativo) { Show-UserTable -Usuarios $itens -Plano $plano }
            Set-StatusModulo $nome $(if ($Script:Estado.Simulacao) { 'SIMULADO' } else { 'CONCLUÍDO' }) -Realizado (-not $Script:Estado.Simulacao) -Resultado 'NenhumAlvo' `
                -Motivo ('nenhum alvo autorizado ({0} candidato(s) pelos critérios; consulta AD {1})' -f $c.Candidatos, $plano.StatusConsultaAD); return
        }
        if ($Script:Estado.ModoEfetivo -ne 'Corporativo') {
            if ($Silencioso -or $NaoPausar) {
                if (-not $Script:Estado.Simulacao) {
                    Write-Log 'Exclusão no modo Interativo sem operador presente — recusada (use -Modo Corporativo com a tarefa explícita).' 'SKIP'
                    Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'sem operador para confirmar' -Realizado $false; return
                }
            } else {
                $sel = @(Show-UserSelection -Usuarios $itens -Plano $plano)
                if ($sel.Count -eq 0) { Set-StatusModulo $nome $(if ($Script:Estado.Cancelado) { 'IGNORADO' } else { 'CONCLUÍDO' }) -Realizado $false -Motivo 'nenhum alvo selecionado'; return }
                if (-not (Confirm-UserDeletion -Selecionados $sel)) { Set-StatusModulo $nome $(if ($Script:Estado.Cancelado) { 'IGNORADO' } else { 'BLOQUEADO' }) -Realizado $false -Motivo 'confirmação "EXCLUIR <n>" não concedida'; return }
                $alvos = $sel
            }
        }
        Add-SelecaoSessao -Alvos $alvos   # 7.8 — selecionados da SESSÃO, por natureza (real × simulação)
        # alvos vindos de outra origem (linhas antigas) recebem os campos de resultado do relatório
        foreach ($a in $alvos) { foreach ($pn in 'Acao', 'BackupResultado', 'PosCondicao', 'Revalidacao', 'ResultadoExecucao') { if (-not $a.PSObject.Properties[$pn]) { $a | Add-Member -NotePropertyName $pn -NotePropertyValue $null } } }
        Write-Log ('Plano confirmado: {0}' -f (Get-TextoTotaisSelecao -Itens $alvos)) 'INFO'
        # 7.10 (F3) — resultado TIPADO por alvo e etapa (-Resultado), quando o executor em uso o oferece; nada é inferido de contadores
        $temRes = @{}
        foreach ($nx in 'Remove-UserProfileControlled', 'Remove-ContaLocalSemPerfil') { $cx = Get-Command -Name $nx -ErrorAction SilentlyContinue; $temRes[$nx] = [bool]($cx -and $cx.Parameters -and $cx.Parameters.ContainsKey('Resultado')) }
        foreach ($a in $alvos) {
            $b0 = $Script:Stats.BackupsCriados
            $res = @{}; $usaRes = $false
            $ok = $false
            try {
                if ($a.SemPerfil) {
                    $argsEx = @{ Conta = ([pscustomobject]@{ Nome = $a.Nome; SID = $a.SID; LastLogon = $a.UltimoUsoLocalUtc }); Decisao = $a.Decisao }
                    if ($temRes['Remove-ContaLocalSemPerfil']) { $argsEx.Resultado = $res; $usaRes = $true }
                    $ok = ((Remove-ContaLocalSemPerfil @argsEx) -eq $true)
                } else {
                    $u = [pscustomobject]@{ Nome = $a.Nome; SID = $a.SID; Perfil = $a.Caminho; Tipo = $a.Tipo; ContaLocal = ($a.Tipo -eq 'Local') }
                    $argsEx = @{ Usuario = $u; Dias = 0; Politica = $a.Regra; Decisao = $a.Decisao }
                    if ($temRes['Remove-UserProfileControlled']) { $argsEx.Resultado = $res; $usaRes = $true }
                    $ok = ((Remove-UserProfileControlled @argsEx) -eq $true)   # nunca [bool] de um objeto
                }
            } catch { Write-Log ('Erro inesperado em {0}: {1}. Seguindo com os demais.' -f $a.Nome, (Get-ErroDescricao $_)) 'ERRO'; $Script:Stats.UsuariosComFalha++ }
            $a.BackupResultado = if ($Script:Stats.BackupsCriados -gt $b0) { 'criado e verificado' }
                                 elseif ("$($a.Backup)" -eq 'Obrigatorio') { $(if ($Script:Estado.Simulacao) { 'seria criado (simulação)' } else { 'não criado' }) }
                                 else { $(if ($Script:Estado.Simulacao) { 'SEM BACKUP (simulação)' } else { 'SEM BACKUP' }) }
            if (-not $Script:Estado.Simulacao) {
                # pós-condição INDEPENDENTE do executor (relatório por alvo); leitura que falha => não confirmada
                try {
                    $a.PosCondicao = if ($a.SemPerfil) { $aus = Test-ContaLocalAusentePorSid -Sid $a.SID; [pscustomobject]@{ ContaAusente = $aus; Completa = ($aus -eq $true) } }
                                     else { Get-PosCondicaoPerfil -Sid $a.SID -Caminho $a.Caminho -VerificarConta:($a.Tipo -eq 'Local') }
                } catch { $a.PosCondicao = [pscustomobject]@{ Completa = $false; Erro = (Get-ErroDescricao $_) } }
            }
            $des = Get-DesfechoAlvoExclusao -Resultado $(if ($usaRes) { $res } else { $null }) -Ok $ok -PosCondicao $a.PosCondicao -Simulacao ([bool]$Script:Estado.Simulacao)
            $a.Acao = $des.Acao; $a.Revalidacao = $des.Revalidacao; $a.ResultadoExecucao = $des.Resultado
        }
        $plano.Contadores = Get-ContadoresPlano @($plano.Itens)
        $c = $plano.Contadores
        if ($interativo) { Show-UserTable -Usuarios @($alvos) -Plano $plano -Resultado }
        $st = if ($Script:Estado.Simulacao) { 'SIMULADO' } elseif ($c.Falhas -gt 0 -and $c.Removidos -eq 0) { 'FALHOU' } elseif ($c.Falhas -gt 0 -or $c.Abortados -gt 0) { 'PARCIAL' } else { 'CONCLUÍDO' }
        $ef = if ($Script:Estado.Simulacao -or $c.Removidos -eq 0) { 'Nenhum' } elseif (($c.Abortados + $c.Falhas) -gt 0) { 'Parcial' } else { 'Confirmado' }   # 7.10 (F3)
        # 7.11 (Q4) — já ausente/efeito não confirmado à parte do texto de sempre (só quando houver)
        $extra = '{0}{1}' -f $(if ($c.JaAusentes) { '; já ausentes={0}' -f $c.JaAusentes } else { '' }), $(if ($c.NaoConfirmados) { '; efeito não confirmado={0}' -f $c.NaoConfirmados } else { '' })
        Set-StatusModulo $nome $st -Realizado ($st -eq 'CONCLUÍDO') -Efeito $ef -EfeitosConfirmados $c.Removidos -EfeitosNaoRealizados ($c.Abortados + $c.Falhas) `
            -Resultado ('removidos={0}; abortados={1}; falhas={2}; simulados={3}{4}' -f $c.Removidos, $c.Abortados, $c.Falhas, $c.Simulados, $extra) `
            -Motivo ('regras {0}; backup pela regra; conta AD preservada' -f (($regrasEscopo | ForEach-Object { $Script:RotulosRegra[$_] }) -join ', ')) `
            -ItensProcessados $c.Removidos -ItensIgnorados ($c.Abortados + $c.Falhas) -Inicio $inicio -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds
        Add-EfeitosAlvosModulo -Nome $nome -Contadores $c   # 7.12 (N3) — efeito não confirmado / já ausentes à parte (campos aditivos)
    } finally {
        $Script:Estado.PoliticaAtiva = $anterior
    }
}
