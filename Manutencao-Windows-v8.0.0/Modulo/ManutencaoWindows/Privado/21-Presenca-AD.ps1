# Manutenção Windows Unificada — módulo ManutencaoWindows
# 21-Presenca-AD
# Novo na 7.9; carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos
# testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 21 — PRESENÇA DA CONTA NO ACTIVE DIRECTORY (7.9)
#  A seleção SEM BACKUP tem um ramo que exige conta FORA do AD comprovada.
#  "Presença" é uma dimensão PRÓPRIA, separada de:
#    - atividade (lastLogon em todos os DCs — Get-AvaliacaoAtividadeAD);
#    - Enabled (conta desabilitada CONTINUA presente no AD);
#    - privilégio (tokenGroups — Get-AvaliacaoPrivilegioAD).
#  Estados (campo Estado, tipado; nunca o EstadoAD de atividade):
#    Presente           objeto com objectSid = SID no domínio da identidade
#    AusenteComprovado  domínio correto, busca recente por objectSid E sIDHistory
#                       respondida por TODAS as réplicas GRAVÁVEIS do domínio
#                       (7.10, F2), floresta de domínio único: nenhum objeto
#    LocalConfirmada    SID da PRÓPRIA máquina (conta local): não é conta de AD
#    NaoConsultado      não consultado nesta avaliação ("não consultado" não é
#                       "não encontrado")
#    Indeterminado      ambiguidade, sIDHistory, domínio não resolvido/errado,
#                       floresta com vários domínios, prova antiga, cancelamento,
#                       Entra ID, conta Microsoft, identidade desconhecida
#    Erro / Timeout     adaptador indisponível, busca falhou, prazo esgotado
#  Só AusenteComprovado e LocalConfirmada contam como "fora do AD". Nada é
#  inferido pelo nome da pasta, pelo nome de logon, pelo domínio DNS da máquina,
#  pela falta de RSAT ou por falha de rede. Nada é gravado no AD.
#  7.10 (F2) — PROVA POSITIVA × PROVA NEGATIVA. Objeto encontrado em QUALQUER
#  réplica consultada veta a ausência (presente; divergência entre réplicas é
#  registrada). A ausência só vale com a COBERTURA do contrato: todas as réplicas
#  graváveis listadas pela descoberta (até $Script:MaxDCsProvaAusenciaAD), cada uma
#  respondendo no prazo sem o objeto. RODC não prova ausência (réplica parcial,
#  filtrada); réplica gravável sem resposta, timeout, prazo, cancelamento ou
#  descoberta incompleta => Indeterminado. Limite declarado: a descoberta lista
#  as réplicas que o domínio publica — uma réplica fora dessa lista ou um objeto
#  criado DEPOIS da consulta não são vistos; a prova vale para o instante da
#  consulta (idade máxima de 15 min) e a remoção refaz tudo sem cache.
# =============================================================================

$Script:EstadosPresencaAD = @('Presente', 'AusenteComprovado', 'LocalConfirmada', 'NaoConsultado', 'Indeterminado', 'Erro', 'Timeout')
$Script:IdadeMaximaPresencaADSeg = 900   # 15 min: prova de ausência mais antiga que isso não serve para habilitar uma exclusão
$Script:MaxDCsProvaAusenciaAD = 16       # 7.10 (F2): mais réplicas graváveis que isso => a prova negativa não é tentada (Indeterminado)

function Get-AvaliacaoPresencaAD {
    <#
      PURA (7.9; 7.10 F2): evidência bruta -> presença da conta no AD (estado tipado,
      código estável, motivo, fonte, cobertura e a prova). -ForaAD é $true SÓ para
      AusenteComprovado e LocalConfirmada.
        -Tipo             Get-TipoIdentidade (Local, Órfão local, Domínio, EntraID...)
        -MachineSid       SID da máquina (prova da identidade local)
        -OrigemContaLocal PrincipalSource da conta local (MicrosoftAccount não vale)
        -Consultado       houve consulta ao AD nesta avaliação
        -Topologia        Get-TopologiaDominioAD (DCs com Nome e RODC)
        -Buscas           Read-ObjetoADPorSid, UMA por réplica consultada (7.10);
                          -Busca (uma só) continua aceito e vale como lista de um
        -Interrupcao      motivo de prazo/ESC (vazio = sem interrupção)
      Prova POSITIVA: objeto com objectSid = SID em QUALQUER réplica => Presente.
      Prova NEGATIVA: nenhuma réplica com o objeto E todas as réplicas GRAVÁVEIS da
      topologia (no máximo -MaxDCsProva) responderam com sucesso => AusenteComprovado;
      faltou alguma => Indeterminado. A saída traz Esperados, Respondentes, Falhas e
      Justificativa (o porquê da prova, ou da falta dela).
      7.11 (Q3) — "gravável" exige o TIPO comprovado: RODC = $false ([bool]).
      Tipo desconhecido (RODC nulo, ilegível ou malformado, como "false" em texto
      ou 0) nunca conta como gravável nem some da cobertura: com qualquer réplica
      assim, a prova negativa não vale => Indeterminado
      [PRESENCA_TIPO_REPLICA_DESCONHECIDO] (TiposDesconhecidos lista quais). A
      prova POSITIVA continua valendo em qualquer réplica.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, [string]$Tipo = '', [string]$MachineSid = '', [string]$OrigemContaLocal = '',
          [bool]$Consultado = $false, $Topologia = $null, $Busca = $null, [object[]]$Buscas = @(), [string]$ErroAdaptador = '', [string]$Interrupcao = '', [bool]$Cancelado = $false,
          $ConsultadoEmSeg = $null, [double]$AgoraSeg = 0, [double]$IdadeMaximaSeg = $Script:IdadeMaximaPresencaADSeg, [string]$ConsultadoEmUtc = '',
          [int]$MaxDCsProva = $Script:MaxDCsProvaAusenciaAD)
    $lista = @(if (@($Buscas | Where-Object { $_ }).Count) { @($Buscas | Where-Object { $_ }) } elseif ($Busca) { $Busca })
    $dominioDns = if ($Topologia) { $Topologia.DominioDns } else { $null }
    # 7.11 (Q3) — gravável = tipo COMPROVADO ($false booleano); qualquer outro valor diferente de $true é tipo DESCONHECIDO
    $esperados = @(if ($Topologia) { @($Topologia.DCs) | Where-Object { $_ -and "$($_.Nome)" -and ($_.RODC -is [bool]) -and -not $_.RODC } | ForEach-Object { "$($_.Nome)" } | Select-Object -Unique })
    $tiposDesc = @(if ($Topologia) { @($Topologia.DCs) | Where-Object { $_ -and "$($_.Nome)" -and -not ($_.RODC -is [bool]) } | ForEach-Object { "$($_.Nome)" } | Select-Object -Unique })
    $okS = @($lista | Where-Object { $_.Sucesso -eq $true })
    $respondentes = @($okS | ForEach-Object { "$($_.Servidor)" } | Where-Object { $_ } | Select-Object -Unique)
    $falhas = @($lista | Where-Object { $_.Sucesso -ne $true } | ForEach-Object { '{0}: {1}' -f $_.Servidor, $(if ($_.Erro) { $_.Erro } else { 'sem resposta' }) })
    $servidor = if (@($okS).Count) { "$($okS[0].Servidor)" } elseif (@($lista).Count) { "$($lista[0].Servidor)" } else { $null }
    $idade = if ($null -ne $ConsultadoEmSeg -and $AgoraSeg -gt 0) { [Math]::Round($AgoraSeg - [double]$ConsultadoEmSeg, 1) } else { $null }
    $mk = { param([string]$E, [string]$C, [string]$M, [string]$F = '', $Dn = $null, $Hab = $null, [string]$Cob = 'Nenhuma', [string]$Just = '', [string]$Srv = $servidor)
        [pscustomobject][ordered]@{
            Sid = $Sid; Estado = $E; ForaAD = ($E -eq 'AusenteComprovado' -or $E -eq 'LocalConfirmada'); Codigo = $C; Motivo = $M; Fonte = $F
            DominioSid = $(if ($Topologia) { $Topologia.DominioSid } else { $null }); DominioDns = $dominioDns; Servidor = $Srv
            ObjetoDn = $Dn; Habilitada = $Hab; Cobertura = $Cob; Consultado = $Consultado
            ConsultadoEmUtc = $(if ($ConsultadoEmUtc) { $ConsultadoEmUtc } else { $null }); IdadeSeg = $idade
            Esperados = @($esperados); Respondentes = @($respondentes); Falhas = @($falhas); Justificativa = $Just
            TiposDesconhecidos = @($tiposDesc)   # 7.11 (Q3)
        } }
    # ---- identidades que não são do AD ----
    if ($Tipo -eq 'Local' -or $Tipo -eq 'Órfão local') {
        if (-not $MachineSid -or -not ($Sid -like ('{0}-*' -f $MachineSid))) {
            return (& $mk 'Indeterminado' 'PRESENCA_LOCAL_INDET' 'identidade local sem o SID da máquina confirmado: origem não comprovada')
        }
        if ($OrigemContaLocal -eq 'MicrosoftAccount') {
            return (& $mk 'Indeterminado' 'PRESENCA_CONTA_MICROSOFT' 'conta local vinculada a uma conta Microsoft: não é tratada como "fora do AD" automaticamente' 'SAM (PrincipalSource)')
        }
        if ($OrigemContaLocal -and $OrigemContaLocal -ne 'Local') {
            return (& $mk 'Indeterminado' 'PRESENCA_ORIGEM_LOCAL_INDET' ('conta local com origem {0}: não comprovadamente local' -f $OrigemContaLocal) 'SAM (PrincipalSource)')
        }
        return (& $mk 'LocalConfirmada' 'PRESENCA_LOCAL' ('SID da própria máquina ({0}): conta LOCAL, não pertence a nenhum domínio AD' -f $Tipo) 'SID local da máquina' $null $null 'Local' 'a origem é o SID da própria máquina, não uma busca no AD')
    }
    if ($Tipo -eq 'EntraID') { return (& $mk 'Indeterminado' 'PRESENCA_ENTRA' 'identidade Microsoft Entra ID: não vira "fora do AD" automaticamente') }
    if ($Tipo -ne 'Domínio') { return (& $mk 'Indeterminado' 'PRESENCA_TIPO' ('identidade {0}: presença no AD não determinável' -f $(if ($Tipo) { $Tipo } else { 'desconhecida' }))) }
    # ---- conta de domínio ----
    if (-not $Consultado) { return (& $mk 'NaoConsultado' 'PRESENCA_NAO_CONSULTADA' 'AD não consultado nesta avaliação — "não consultado" não é "não encontrado"') }
    if ($Interrupcao) {
        if ($Cancelado) { return (& $mk 'Indeterminado' 'AD_CANCELADO' ('consulta de presença cancelada: {0}' -f $Interrupcao)) }
        return (& $mk 'Timeout' 'AD_PRAZO_ESGOTADO' ('consulta de presença interrompida pelo prazo: {0} — nenhuma ausência comprovada' -f $Interrupcao))
    }
    if ($ErroAdaptador) { return (& $mk 'Erro' 'AD_ADAPTADOR' ('adaptador LDAP indisponível ({0})' -f $ErroAdaptador)) }
    if (-not $Topologia -or -not $Topologia.Encontrado) {
        return (& $mk 'Indeterminado' 'AD_DOMINIO_NAO_RESOLVIDO' 'domínio do SID não resolvido (removido, sem confiança ou inacessível): ausência NÃO comprovada')
    }
    $domDoSid = if ($Sid -match '^(S-1-5-21-\d+-\d+-\d+)-\d+$') { $Matches[1] } else { '' }
    if (-not $domDoSid -or "$($Topologia.DominioSid)" -ne $domDoSid) {
        return (& $mk 'Indeterminado' 'PRESENCA_DOMINIO_DIVERGENTE' ('a consulta não foi feita no domínio do SID ({0} x {1}): vazio em outro domínio não prova ausência' -f $domDoSid, $Topologia.DominioSid))
    }
    if (@($lista).Count -eq 0) { return (& $mk 'Erro' 'AD_CONSULTA_FALHOU' 'busca do objeto por objectSid/sIDHistory não executada') }
    if (@($okS).Count -eq 0) {
        return (& $mk 'Erro' 'AD_CONSULTA_FALHOU' ('busca do objeto por objectSid/sIDHistory falhou em todas as réplicas consultadas: {0}' -f ($falhas -join '; ')))
    }
    # ---- prova POSITIVA: qualquer réplica que respondeu ----
    $hist = @($okS | ForEach-Object { $s = $_; @($s.Objetos) | Where-Object { $_ -and @($_.SidHistorico) -contains $Sid } | ForEach-Object { '{0} ({1})' -f $_.Dn, $s.Servidor } })
    if ($hist.Count) { return (& $mk 'Indeterminado' 'AD_SIDHISTORY' ('o SID consta em sIDHistory de {0} (conta migrada): identidade ambígua, ausência NÃO comprovada' -f ($hist -join '; ')) 'objectSid/sIDHistory' $null $null 'Positiva') }
    $multi = @($okS | Where-Object { @(@($_.Objetos) | Where-Object { $_ }).Count -gt 1 })
    if ($multi.Count) { return (& $mk 'Indeterminado' 'AD_AMBIGUO' ('{0} objetos correspondem ao SID em {1} — identidade ambígua' -f @(@($multi[0].Objetos) | Where-Object { $_ }).Count, $multi[0].Servidor) 'objectSid/sIDHistory' $null $null 'Positiva') }
    $com = @($okS | Where-Object { @(@($_.Objetos) | Where-Object { $_ -and "$($_.SidObjeto)" -eq $Sid }).Count })
    $semSidCorresp = @($okS | Where-Object { @(@($_.Objetos) | Where-Object { $_ -and "$($_.SidObjeto)" -ne $Sid }).Count })
    if ($com.Count) {
        $o = @(@($com[0].Objetos) | Where-Object { $_ -and "$($_.SidObjeto)" -eq $Sid })[0]; $hab = $null; $uac = [long]0
        if ($null -ne $o.Uac -and [long]::TryParse("$($o.Uac)", [ref]$uac)) { $hab = -not [bool]($uac -band 2) }
        $vazias = @($okS | Where-Object { @(@($_.Objetos) | Where-Object { $_ }).Count -eq 0 } | ForEach-Object { "$($_.Servidor)" })
        $diverg = if ($vazias.Count) { ' — réplica(s) SEM o objeto: {0} (divergência/latência de replicação registrada; a presença prevalece)' -f ($vazias -join ', ') } else { '' }
        return (& $mk 'Presente' 'AD_PRESENTE' ('conta presente no AD: {0} ({1}, réplica {2}){3}{4}' -f $o.Dn, $dominioDns, $com[0].Servidor, $(if ($hab -eq $false) { ' — DESABILITADA, mas existente' } else { '' }), $diverg) 'objectSid' $o.Dn $hab 'Positiva' ('prova positiva: o objeto existe na réplica {0}' -f $com[0].Servidor) "$($com[0].Servidor)")
    }
    if ($semSidCorresp.Count) { return (& $mk 'Indeterminado' 'AD_AMBIGUO' 'objeto devolvido sem objectSid correspondente — identidade não confirmada' 'objectSid/sIDHistory' $null $null 'Parcial') }
    # ---- prova NEGATIVA: nenhum objeto em nenhuma réplica; exige o contrato de cobertura ----
    if ($Topologia.Completo -ne $true) { return (& $mk 'Indeterminado' 'PRESENCA_DESCOBERTA_INCOMPLETA' 'descoberta do domínio incompleta: ausência NÃO comprovada' 'objectSid/sIDHistory' $null $null 'Parcial') }
    if ([int]("0$($Topologia.DominiosFloresta)") -ne 1) {
        return (& $mk 'Indeterminado' 'PRESENCA_FLORESTA_MULTIDOMINIO' 'floresta com mais de um domínio (ou não verificável): migração (sIDHistory) para outro domínio não é descartada — ausência NÃO comprovada' 'objectSid/sIDHistory' $null $null 'Parcial')
    }
    if ($tiposDesc.Count) {
        return (& $mk 'Indeterminado' 'PRESENCA_TIPO_REPLICA_DESCONHECIDO' ('tipo da(s) réplica(s) {0} não comprovado (msDS-isRODC ausente, ilegível ou malformado): réplica de tipo desconhecido não conta como gravável — ausência NÃO comprovada' -f ($tiposDesc -join ', ')) 'objectSid/sIDHistory' $null $null 'Parcial' ('{0} réplica(s) com tipo desconhecido' -f $tiposDesc.Count))
    }
    if ($esperados.Count -eq 0) { return (& $mk 'Indeterminado' 'PRESENCA_SEM_DC_GRAVAVEL' 'a descoberta não listou nenhuma réplica GRAVÁVEL (RODC não prova ausência): ausência NÃO comprovada' 'objectSid/sIDHistory' $null $null 'Parcial') }
    if ($esperados.Count -gt $MaxDCsProva) {
        return (& $mk 'Indeterminado' 'PRESENCA_COBERTURA_LIMITE' ('{0} réplicas graváveis: acima do limite da prova negativa ({1}) — ausência NÃO comprovada' -f $esperados.Count, $MaxDCsProva) 'objectSid/sIDHistory' $null $null 'Parcial')
    }
    $faltam = @($esperados | Where-Object { $e = $_; -not @($respondentes | Where-Object { $_ -ieq $e }).Count })
    if ($faltam.Count) {
        return (& $mk 'Indeterminado' 'PRESENCA_COBERTURA_INCOMPLETA' ('réplica(s) gravável(is) sem resposta válida: {0}{1} — vazio nas demais NÃO prova ausência' -f ($faltam -join ', '), $(if ($falhas.Count) { ' (' + ($falhas -join '; ') + ')' } else { '' })) 'objectSid/sIDHistory' $null $null 'Parcial' ('{0} de {1} réplicas graváveis responderam' -f ($esperados.Count - $faltam.Count), $esperados.Count))
    }
    if ($null -eq $idade -or $idade -lt 0 -or $idade -gt $IdadeMaximaSeg) {
        return (& $mk 'Indeterminado' 'PRESENCA_PROVA_ANTIGA' ('prova de ausência sem idade verificável ou com mais de {0} min: refaça a consulta' -f [int]($IdadeMaximaSeg / 60)) 'objectSid/sIDHistory' $null $null 'Completa')
    }
    $just = 'prova negativa: TODAS as {0} réplica(s) gravável(is) do domínio ({1}) responderam sem objeto com o objectSid ou o sIDHistory; floresta de domínio único; prova de {2} s' -f $esperados.Count, ($esperados -join ', '), $idade
    return (& $mk 'AusenteComprovado' 'AD_AUSENTE' ('nenhum objeto com objectSid ou sIDHistory igual ao SID no domínio {0} (réplicas graváveis: {1}; floresta de domínio único)' -f $dominioDns, ($esperados -join ', ')) 'objectSid/sIDHistory' $null $null 'Completa' $just)
}

function Get-EvidenciaPresencaAD {
    <#
      EFEITO (rede, SOMENTE LEITURA; 7.9): presença de UMA conta de domínio no
      AD — topologia do domínio do SID e busca do objeto por objectSid OU
      sIDHistory (Read-ObjetoADPorSid). 7.10 (F2): PDC primeiro e depois TODAS as
      réplicas GRAVÁVEIS (RODC não entra), até $Script:MaxDCsProvaAusenciaAD; para no
      primeiro objeto encontrado (prova positiva). Só a busca POSITIVA vai para o
      cache da rodada (uma busca vazia isolada nunca é reaproveitada).
      Orçamento da rodada em cada etapa (Get-EtapaAD; resposta tardia =>
      Timeout). -CacheAD compartilha topologia e busca com privilégio e
      atividade NA MESMA rodada; a revalidação antes da remoção chama SEM cache.
      Identidade local/Entra/desconhecida: nenhuma consulta (decisão pura).
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, [string]$Tipo = '', [string]$MachineSid = '', [string]$OrigemContaLocal = '', [hashtable]$CacheAD = $null, [switch]$Consultar)
    $base = @{ Sid = $Sid; Tipo = $Tipo; MachineSid = $MachineSid; OrigemContaLocal = $OrigemContaLocal }
    if ($Tipo -ne 'Domínio' -or -not $Consultar) { return (Get-AvaliacaoPresencaAD @base -Consultado $false) }
    $timeout = [Math]::Max(1, [int]$Script:Config.TimeoutConsultaADSegundos)
    $t0 = Get-SegundosMonotonicos; $t0Utc = (Get-RelogioParedeUtc).ToString('o')
    $buscas = New-Object System.Collections.ArrayList
    $fim = { param($Topo = $null, $Busca = $null, [string]$Erro = '', [string]$Int = '', [bool]$Canc = $false)
        Get-AvaliacaoPresencaAD @base -Consultado $true -Topologia $Topo -Buscas @($buscas) -Busca $Busca -ErroAdaptador $Erro -Interrupcao $Int -Cancelado $Canc -ConsultadoEmSeg $t0 -AgoraSeg (Get-SegundosMonotonicos) -ConsultadoEmUtc $t0Utc }
    $tardia = 'resposta recebida com o prazo da rodada já vencido — descartada'
    $sidObj = $null; try { $sidObj = New-Object Security.Principal.SecurityIdentifier($Sid) } catch { <# SID fora do formato: fica sem domínio #> }
    $domSid = if ($sidObj -and $sidObj.AccountDomainSid) { $sidObj.AccountDomainSid.Value } else { $null }
    if (-not $domSid) { return (& $fim $null $null 'SID sem domínio de conta') }
    $ad = Initialize-AdaptadorLDAP
    if (-not $ad.Disponivel) { return (& $fim $null $null $ad.Erro) }
    $int = Get-InterrupcaoConsultaAD
    if ($int) { return (& $fim $null $null '' $int ("$int" -like 'cancelado*')) }
    $topo = $null
    if ($CacheAD -and $CacheAD.ContainsKey($domSid)) {
        $c = $CacheAD[$domSid]
        $topo = if ($c -is [hashtable] -and $c.ContainsKey('Topologia')) { $c.Topologia } else { $c }
        if ($topo -and -not ($topo.Encontrado -and $topo.Completo)) { $topo = $null }
    }
    if (-not $topo) {
        $et = Get-EtapaAD -ConfiguradoSeg ([Math]::Min(240, $timeout * 3))
        if (-not $et.Iniciar) { return (& $fim $null $null '' $et.Motivo $et.Cancelado) }
        $topo = Get-TopologiaDominioAD -SidDominio $domSid -TimeoutSeg $et.TimeoutSeg
        if (Test-RespostaADForaDoPrazo) { return (& $fim $topo $null '' $tardia) }
        if ($CacheAD -and $topo.Encontrado -and $topo.Completo) { $CacheAD[$domSid] = @{ Topologia = $topo; ColetadaEmSeg = (Get-SegundosMonotonicos); Origem = 'descoberta' } }
    }
    if (-not $topo.Encontrado) { return (& $fim $topo $null) }
    $chaveBusca = 'busca|' + $Sid
    $positiva = { param($B) $B -and $B.Sucesso -eq $true -and @(@($B.Objetos) | Where-Object { $_ -and ("$($_.SidObjeto)" -eq $Sid -or @($_.SidHistorico) -contains $Sid) }).Count }
    if ($CacheAD -and $CacheAD.ContainsKey($chaveBusca) -and (& $positiva $CacheAD[$chaveBusca].Busca) -and "$($CacheAD[$chaveBusca].DominioSid)" -eq $domSid) {
        # prova POSITIVA da mesma rodada (privilégio ou presença de antes): basta para vetar a ausência
        [void]$buscas.Add($CacheAD[$chaveBusca].Busca); $t0 = [double]$CacheAD[$chaveBusca].ColetadaEmSeg
    } else {
        # 7.10 (F2): RODC conhecido não entra; 7.11 (Q3): réplica de tipo DESCONHECIDO é consultada (prova positiva), mas não prova ausência
        $dcs = @(@($topo.DCs) | Where-Object { $_ -and "$($_.Nome)" -and $_.RODC -ne $true })
        $ordem = @(@($dcs | Where-Object { "$($_.Nome)" -ieq "$($topo.Pdc)" }) + @($dcs | Where-Object { "$($_.Nome)" -ine "$($topo.Pdc)" }) | Select-Object -First $Script:MaxDCsProvaAusenciaAD)
        foreach ($s in $ordem) {
            $et = Get-EtapaAD -ConfiguradoSeg $timeout
            if (-not $et.Iniciar) { return (& $fim $topo $null '' $et.Motivo $et.Cancelado) }
            $b = Read-ObjetoADPorSid -Servidor $s.Nome -DominioDns $topo.DominioDns -Sid $Sid -TimeoutSeg $et.TimeoutSeg
            if (Test-RespostaADForaDoPrazo) { return (& $fim $topo $null '' $tardia) }
            # a réplica que RESPONDEU é a que foi consultada (nunca o campo devolvido): a cobertura conta o que foi perguntado a quem
            if ($b) { [void]$buscas.Add([pscustomobject]@{ Servidor = "$($s.Nome)"; Sucesso = ($b.Sucesso -eq $true); Objetos = @($b.Objetos); Erro = $b.Erro }) }
            if ($b -and $b.Sucesso -eq $true -and @(@($b.Objetos) | Where-Object { $_ }).Count) { break }   # prova POSITIVA (ou ambiguidade): as demais réplicas não mudam o veto
        }
        $pos = @($buscas | Where-Object { & $positiva $_ }) | Select-Object -First 1
        if ($CacheAD -and $pos) { $CacheAD[$chaveBusca] = @{ Busca = $pos; DominioSid = $domSid; ColetadaEmSeg = (Get-SegundosMonotonicos) } }
    }
    if (Test-RespostaADForaDoPrazo) { return (& $fim $topo $null '' $tardia) }
    return (& $fim $topo $null)
}
