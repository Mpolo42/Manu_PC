# Manutenção Windows Unificada — módulo ManutencaoWindows
# 10c-Decisao-Unica
# 8.0.0 — divisão por tamanho (partes com até 600 linhas): 9 função(ões) foram para 10j-Decisao-Unica-Tela.ps1, com o mesmo texto.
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
#    Local180  uso local há mais de 180 dias             SEM backup (7.3.4; antes: backup verificado)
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
      Backup: Nenhum nas três regras (7.3.4 — a Local180 exigia backup verificado até a 7.3.3).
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
        if ($semPerfil) { $regras['Local180'] = & $r $false 'SEM_PERFIL' 'conta sem perfil: a Local >180 dias só se aplica a perfis' $false $false }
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
        $estado = 'ForaDoEscopo'; $motivos = @('[ESCOPO] conta sem perfil: a Local >180 dias só remove perfis') + $prot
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
        $motivos = @(('[REGRA_EFETIVA] a regra efetiva é {0} (precedência) — fora do escopo {1}' -f $rot[$efetiva], $rot[$Escopo]))
    } else {
        # 7.3.4 — sem travas de configuração, mas a autorização CONTINUA obrigatória (escopo, Entra ID,
        # tipo indeterminado, modo Auditoria): sem ela, fail-closed
        $pr = if ($Permissoes -and $Permissoes.PSObject.Properties[$efetiva]) { $Permissoes.$efetiva } else { $null }
        if (-not $pr -or $pr.Autorizado -ne $true) {
            $estado = 'NaoAutorizado'
            $motivos = if ($pr) { @($pr.Motivos) } else { @('[AUTORIZACAO] autorização da regra não informada') }
        } else { $estado = 'Autorizado' }
    }

    # ---- backup e ações: SEMPRE da regra efetiva (7.3.4: nenhuma regra faz backup) ----
    $backup = switch ($efetiva) { 'Local180' { 'Nenhum' } 'AD9Meses' { 'Nenhum' } 'Local365' { 'Nenhum' } default { 'NaoSeAplica' } }
    $acoes = @()
    switch ($efetiva) {
        'Local180' { if ($tipo -eq 'Local') { $acoes += 'RemoverContaLocal' }; $acoes += 'RemoverPerfil' }
        'AD9Meses' { $acoes += 'RemoverPerfil' }
        'Local365' { if ($tipo -eq 'Local') { $acoes += 'RemoverContaLocal' }; if (-not $semPerfil) { $acoes += 'RemoverPerfil' } }
    }
    $txtLocal = if ($estLoc -eq 'Valido' -or $estLoc -eq 'Futuro') { 'em {0:u} ({1})' -f ([datetime]$loc.UltimoUsoUtc), $loc.Fonte } else { 'sem prova' }
    $expl = switch ($efetiva) {
        'Local365' { 'Local >365 dias: {0}. Precede AD >9 meses e Local >180 dias. SEM backup.' -f $regras['Local365'].Motivo }
        'AD9Meses' { 'AD >9 meses (classificação pelo AD, independente do uso local): {0}. Uso local {1} — não exigido pela regra. Remove só o perfil local; a conta no AD é preservada. SEM backup.' -f $regras['AD9Meses'].Motivo, $txtLocal }
        'Local180' { 'Local >180 dias: {0}. SEM backup.' -f $regras['Local180'].Motivo }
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
        else { $estado = 'NaoAutorizado'; $motivos = $(if ($Autorizacao) { @($Autorizacao.Motivos) } else { @('[AUTORIZACAO] autorização da seleção sem backup não informada') }) }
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
    if ($x.Satisfeita) { return @(('[REGRA_EFETIVA] a regra efetiva é {0} (precedência) — fora do escopo {1}' -f $Decisao.Rotulo, $rot[$Regra])) }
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
      7.3.0 (refatoração): o acumulador comum percorre os itens uma vez, mantendo
      todos os campos, a ordem e as semânticas legadas (inclusive ações de erro).
    #>
    param([object[]]$Itens = @())
    return (Get-ContadoresAlvosExclusao -Itens $Itens -Contexto 'Plano')
}

function Get-TextoTotaisSelecao {
    <# PURA (7.5): totais de uma seleção mista, por regra. 7.3.4 — nenhuma regra faz backup: o texto diz SEM BACKUP para todos (nunca some). #>
    param([object[]]$Itens = @())
    $it = @(@($Itens) | Where-Object { $_ })
    $partes = @()
    foreach ($p in @(@('Local180', 'Local >180 dias'), @('AD9Meses', 'AD >9 meses'), @('Local365', 'Local >365 dias'))) {
        $n = @($it | Where-Object { $_.Regra -eq $p[0] }).Count
        if ($n) { $partes += ('{0}: {1}' -f $p[1], $n) }
    }
    return ('{0} alvo(s) — todos SEM BACKUP{1}' -f $it.Count, $(if ($partes.Count) { ' ({0})' -f ($partes -join ' · ') } else { '' }))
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
        Backup = $(if ($Escopo -eq 'Todas') { 'SEM BACKUP (nenhuma regra faz backup)' } else { 'SEM BACKUP (regra {0})' -f $Script:RotulosRegra[$Escopo] })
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

# ---- 7.5: interação (efeito: console) ---------------------------------------
