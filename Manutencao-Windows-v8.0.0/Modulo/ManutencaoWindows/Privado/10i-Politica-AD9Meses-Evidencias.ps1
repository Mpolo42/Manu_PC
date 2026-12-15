# Manutenção Windows Unificada — módulo ManutencaoWindows
# 10i-Politica-AD9Meses-Evidencias
# 8.0.0 — parte nova da DIVISÃO de 10b-Politica-AD9Meses.ps1 (as partes do módulo ficam com até 600 linhas): evidência de atividade e privilégio no AD, resumo, pós-condição e a execução da política de 9 meses.
# As funções vieram sem mudança no texto (declaradas em Tests\Alteracoes-Declaradas.ps1, EstruturaPorVersao.Movidas).
# Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

function Get-EvidenciaAtividadeAD {
    <#
      rc6 — coleta a evidência de atividade AD de UM perfil (por SID) e a
      decide com Get-AvaliacaoAtividadeAD. Sequencial, com tempo-limite por
      operação e teto da rodada; progresso por DC; ESC cancela. A topologia
      pode vir do -CacheTopologia DA RODADA (chave = SID do domínio, registra
      origem, idade e completude); a revalidação antes da remoção NÃO passa
      cache: topologia e leituras são refeitas.
      7.9 (R2) — ORÇAMENTO: cada etapa de rede (topologia, busca do objeto, cada
      DC ou o lote paralelo) recebe tempo-limite = min(configurado, saldo da
      rodada) e não começa sem o saldo mínimo; resposta que chega com o prazo
      vencido (agora >= prazo) é DESCARTADA (indeterminada); a verificação se
      repete antes da decisão final. Nenhuma chamada nova depois do prazo/ESC.
      7.9 — a BUSCA do objeto por SID também fica no cache da rodada (chave
      "busca|<SID>"), compartilhada com o privilégio e a presença no AD.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, [Parameter(Mandatory = $true)][datetime]$LimiteUtc, [datetime]$AgoraUtc = (Get-AgoraUtc),
          [hashtable]$CacheTopologia = $null, [string]$Rotulo = '')
    $timeout = [Math]::Max(1, [int]$Script:Config.TimeoutConsultaADSegundos)
    $maxDc = [Math]::Max(1, [int]$Script:Config.MaxControladoresConsultaAD)
    $ev = [ordered]@{ Sid = $Sid; ConsultadoEmParedeUtc = (Get-RelogioParedeUtc).ToString('o'); ConsultadoEmSeg = (Get-SegundosMonotonicos)
                      OrigemTopologia = $null; IdadeTopologiaSeg = $null; Topologia = $null; Busca = $null; OrigemBusca = $null; Leituras = @(); Cancelado = $false; Avaliacao = $null }
    $sidObj = $null
    try { $sidObj = New-Object Security.Principal.SecurityIdentifier($Sid) } catch { <# SID fora do formato: fica sem domínio #> }
    $domSid = if ($sidObj -and $sidObj.AccountDomainSid) { $sidObj.AccountDomainSid.Value } else { $null }
    if (-not $domSid) {
        $ev.Avaliacao = Get-AvaliacaoAtividadeAD -Sid $Sid -LimiteUtc $LimiteUtc -AgoraUtc $AgoraUtc -Topologia ([pscustomobject]@{ Encontrado = $false; DominioSid = $null; DominioDns = $null; DCs = @(); Completo = $false; Origem = $null; Erros = @('SID sem domínio de conta') })
        return [pscustomobject]$ev
    }
    $ad = Initialize-AdaptadorLDAP
    if (-not $ad.Disponivel) { $ev.Avaliacao = Get-AvaliacaoAtividadeAD -Sid $Sid -LimiteUtc $LimiteUtc -AgoraUtc $AgoraUtc -ErroAdaptador $ad.Erro; return [pscustomobject]$ev }
    # 7.8 (QA-05) — prazo/ESC antes de QUALQUER etapa de rede; interrupção => evidência indeterminada (perfil preservado)
    # 7.9 (R2) — também DEPOIS de cada etapa (resposta tardia) e antes da decisão final
    $interrompe = { param($motivo, [string]$Etapa = '') $ev.Cancelado = ("$motivo" -like 'cancelado*')
        $av = Get-AvaliacaoAtividadeAD -Sid $Sid -LimiteUtc $LimiteUtc -AgoraUtc $AgoraUtc -ErroAdaptador $motivo   # só a FORMA do resultado; estado/código abaixo
        $av.Estado = 'Desconhecido'; $av.Codigo = $(if ($ev.Cancelado) { 'AD_CANCELADO' } else { 'AD_PRAZO_ESGOTADO' })
        $quando = if ($Etapa) { $Etapa } elseif ($ev.Topologia) { 'antes da busca do objeto' } else { 'antes da topologia' }
        $av.Motivo = ('consulta AD interrompida {0}: {1} — nenhuma idade comprovada' -f $quando, $motivo)
        $ev.Avaliacao = $av; [pscustomobject]$ev }
    $tardia = 'resposta recebida com o prazo da rodada já vencido — descartada'
    $int = Get-InterrupcaoConsultaAD
    if ($int) { return (& $interrompe $int) }

    $topo = $null
    if ($CacheTopologia -and $CacheTopologia.ContainsKey($domSid)) {
        $c = $CacheTopologia[$domSid]
        if ($c.Topologia -and $c.Topologia.Encontrado -and $c.Topologia.Completo) {
            $topo = $c.Topologia; $ev.OrigemTopologia = 'cache da rodada'; $ev.IdadeTopologiaSeg = [Math]::Round((Get-SegundosMonotonicos) - [double]$c.ColetadaEmSeg, 1)
        }
    }
    if (-not $topo) {
        $et = Get-EtapaAD -ConfiguradoSeg ([Math]::Min(240, $timeout * 3))
        if (-not $et.Iniciar) { return (& $interrompe $et.Motivo 'antes da topologia') }
        if (-not $Script:Silencioso) { Write-Progress -Activity 'Consulta AD (somente leitura)' -Status ('descobrindo os controladores do domínio {0}' -f $domSid) }
        $topo = Get-TopologiaDominioAD -SidDominio $domSid -TimeoutSeg $et.TimeoutSeg
        if (Test-RespostaADForaDoPrazo) { $ev.Topologia = $topo; return (& $interrompe $tardia 'na topologia') }
        $ev.OrigemTopologia = 'descoberta'; $ev.IdadeTopologiaSeg = 0
        if ($CacheTopologia -and $topo.Encontrado -and $topo.Completo) { $CacheTopologia[$domSid] = @{ Topologia = $topo; ColetadaEmSeg = (Get-SegundosMonotonicos); Origem = 'descoberta' } }
    }
    $ev.Topologia = $topo
    $dcs = @(@($topo.DCs) | Where-Object { $_ -and "$($_.Nome)" })
    $leituras = New-Object System.Collections.ArrayList
    $cancel = $false; $semSaldo = $null
    if ($topo.Encontrado -and $dcs.Count) {
        # Busca do objeto: PDC primeiro; no máximo 2 servidores (sem repetição ilimitada).
        $chaveBusca = 'busca|' + $Sid
        if ($CacheTopologia -and $CacheTopologia.ContainsKey($chaveBusca) -and $CacheTopologia[$chaveBusca].Busca -and $CacheTopologia[$chaveBusca].Busca.Sucesso -and "$($CacheTopologia[$chaveBusca].DominioSid)" -eq $domSid) {
            $ev.Busca = $CacheTopologia[$chaveBusca].Busca; $ev.OrigemBusca = 'cache da rodada'
        } else {
            $ordem = @(@($dcs | Where-Object { "$($_.Nome)" -ieq "$($topo.Pdc)" }) + @($dcs | Where-Object { "$($_.Nome)" -ine "$($topo.Pdc)" }) | Select-Object -First 2)
            foreach ($s in $ordem) {
                $et = Get-EtapaAD -ConfiguradoSeg $timeout
                if (-not $et.Iniciar) { return (& $interrompe $et.Motivo 'antes da busca do objeto') }
                $ev.Busca = Read-ObjetoADPorSid -Servidor $s.Nome -DominioDns $topo.DominioDns -Sid $Sid -TimeoutSeg $et.TimeoutSeg
                if (Test-RespostaADForaDoPrazo) { return (& $interrompe $tardia 'na busca do objeto') }
                if ($ev.Busca.Sucesso) { break }
            }
            $ev.OrigemBusca = 'consulta'
            if ($CacheTopologia -and $ev.Busca -and $ev.Busca.Sucesso) { $CacheTopologia[$chaveBusca] = @{ Busca = $ev.Busca; DominioSid = $domSid; ColetadaEmSeg = (Get-SegundosMonotonicos) } }
        }
        # @(...) POR FORA: "$x = if (...) { @(obj) }" desembrulha a lista de um
        # elemento e, no Windows PowerShell 5.1, [pscustomobject] não tem .Count
        # (a consulta nunca passava daqui no 5.1 — perfil sempre preservado).
        $objs = @(if ($ev.Busca -and $ev.Busca.Sucesso) { $ev.Busca.Objetos })
        $unico = @($objs | Where-Object { "$($_.SidObjeto)" -eq $Sid })
        if ($objs.Count -eq 1 -and $unico.Count -eq 1 -and $unico[0].Guid -and @($unico[0].SidHistorico).Count -eq 0 -and (Test-ColetaParalelaAtiva)) {
            # 7.6 — PowerShell 7: os DCs dentro do limite são lidos AO MESMO TEMPO (mesmo bloco LDAP; espera
            # total de UM prazo). 7.9 (R2) — esse prazo é o tempo-limite efetivo DENTRO do saldo da rodada.
            $alvos = @($dcs | Select-Object -First $maxDc); $resto = @($dcs | Select-Object -Skip $maxDc)
            $et = Get-EtapaAD -ConfiguradoSeg $timeout
            if (-not $et.Iniciar) {
                if ($et.Cancelado) { $cancel = $true } else { $semSaldo = $et.Motivo }
                foreach ($dc in $alvos) { [void]$leituras.Add([pscustomobject]@{ Servidor = $dc.Nome; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = ('não consultado: {0}' -f $et.Motivo) }) }
            } else {
                if (-not $Script:Silencioso) { Write-Progress -Activity 'Consulta AD (somente leitura)' -Status ('{0}: {1} DC(s) em paralelo' -f $(if ($Rotulo) { $Rotulo } else { $Sid }), $alvos.Count) }
                foreach ($x in @(Read-LastLogonDCLote -Servidores @($alvos | ForEach-Object { "$($_.Nome)" }) -ObjectGuid $unico[0].Guid -TimeoutSeg $et.TimeoutSeg)) { [void]$leituras.Add($x) }
                if (Test-RespostaADForaDoPrazo) { $ev.Leituras = @($leituras); return (& $interrompe $tardia 'nas leituras de lastLogon') }
            }
            foreach ($dc in $resto) { [void]$leituras.Add([pscustomobject]@{ Servidor = $dc.Nome; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = ('não consultado: limite MaxControladoresConsultaAD={0}' -f $maxDc) }) }
        } elseif ($objs.Count -eq 1 -and $unico.Count -eq 1 -and $unico[0].Guid -and @($unico[0].SidHistorico).Count -eq 0) {
            $k = 0
            foreach ($dc in $dcs) {
                $k++
                if ($k -gt $maxDc) { [void]$leituras.Add([pscustomobject]@{ Servidor = $dc.Nome; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = ('não consultado: limite MaxControladoresConsultaAD={0}' -f $maxDc) }); continue }
                if ($cancel -or $semSaldo) { [void]$leituras.Add([pscustomobject]@{ Servidor = $dc.Nome; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = ('não consultado: {0}' -f $(if ($cancel) { 'cancelado pelo operador' } else { $semSaldo })) }); continue }
                $et = Get-EtapaAD -ConfiguradoSeg $timeout
                if (-not $et.Iniciar) {
                    if ($et.Cancelado) { $cancel = $true } else { $semSaldo = $et.Motivo }
                    [void]$leituras.Add([pscustomobject]@{ Servidor = $dc.Nome; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = ('não consultado: {0}' -f $et.Motivo) }); continue
                }
                if (-not $Script:Silencioso) { Write-Progress -Activity 'Consulta AD (somente leitura) — ESC cancela' -Status ('{0}: DC {1} de {2} ({3})' -f $(if ($Rotulo) { $Rotulo } else { $Sid }), $k, $dcs.Count, $dc.Nome) -PercentComplete ([int](100 * ($k - 1) / [Math]::Max(1, $dcs.Count))) }
                [void]$leituras.Add((Read-LastLogonDC -Servidor $dc.Nome -ObjectGuid $unico[0].Guid -TimeoutSeg $et.TimeoutSeg))
                if (Test-RespostaADForaDoPrazo) { $ev.Leituras = @($leituras); return (& $interrompe $tardia ('na leitura de lastLogon em {0}' -f $dc.Nome)) }
            }
        }
    }
    if (-not $Script:Silencioso) { Write-Progress -Activity 'Consulta AD (somente leitura)' -Completed }
    $ev.Leituras = @($leituras); $ev.Cancelado = $cancel
    # 7.9 (R2) — saldo acabou no meio das leituras: prova incompleta POR PRAZO (código próprio); e, antes de
    # decidir, o prazo é conferido de novo: nada que chegue depois dele vira evidência
    if ($semSaldo) { return (& $interrompe $semSaldo 'durante as leituras de lastLogon') }
    if (Test-RespostaADForaDoPrazo) { return (& $interrompe $tardia 'antes da decisão') }
    $ev.Avaliacao = Get-AvaliacaoAtividadeAD -Sid $Sid -Topologia $topo -Busca $ev.Busca -Leituras @($leituras) -LimiteUtc $LimiteUtc -AgoraUtc $AgoraUtc -Cancelado $cancel
    return [pscustomobject]$ev
}

function ConvertTo-PrivilegioAdminCount {
    <#
      PURA (rc8; 7.5): adminCount -> VETO de privilégio.
        $true   adminCount positivo: a conta é ou FOI membro de grupo protegido
                (SDProp) — veto conservador, nunca removida;
        $false  ausente ou 0: SEM VETO. Isso NÃO prova ausência de privilégio
                (conta recém-promovida ainda sem SDProp, grupo aninhado, grupo
                primário) — a prova vem da associação transitiva (tokenGroups);
        $null   ilegível (indeterminado).
    #>
    param($Valor)
    $v = "$Valor".Trim()
    if (-not $v -or $v -eq '0') { return $false }
    if ($v -match '^-?\d+$') { return $true }
    return $null
}

function Get-AvaliacaoPrivilegioAD {
    <#
      PURA (rc8; 7.5): privilégio da conta de DOMÍNIO no AD.
      Só responde "sem privilégio" ($false) com PROVA COMPLETA:
        - identidade EXATA e única por objectSid (sem SIDHistory/homônimos);
        - adminCount sem veto (positivo => privilegiada; ilegível => indeterminado);
        - grupo primário (primaryGroupID) legível e fora dos grupos protegidos;
        - associação TRANSITIVA atual lida (tokenGroups: aninhamento e grupo
          primário) sem nenhum grupo protegido: Domain/Enterprise/Schema Admins,
          Key Admins, Domain Controllers, RODCs, GPO Creator Owners,
          Administrators, Account/Server/Print/Backup Operators, Replicator,
          Hyper-V Administrators e os SIDs de SidsProtegidosAdicionais;
        - contexto de floresta verificável: floresta de UM domínio, com a
          conta na raiz (Enterprise/Schema Admins são grupos universais da
          raiz; num domínio filho ou confiável, um DC do domínio da conta não
          garante esses vínculos).
      Qualquer falha ou lacuna => $null (INDETERMINADO: perfil preservado).
      Limites: ACLs delegadas arbitrárias e papéis do Microsoft Entra NÃO são
      detectados.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, $Topologia = $null, $Busca = $null, $Grupos = $null, [string]$ErroAdaptador = '',
          [string[]]$SidsProtegidosAdicionais = @(),
          [int[]]$RidsDominio = $Script:RidsGruposProtegidosDominio, [int[]]$RidsFloresta = $Script:RidsGruposProtegidosFloresta,
          [string[]]$SidsBuiltin = $Script:SidsGruposProtegidosBuiltin, [hashtable]$Nomes = $Script:NomesGruposProtegidos)
    $dominio = if ($Topologia) { $Topologia.DominioDns } else { $null }
    $r = { param($P, $C, $M, $Conta = $null, [string[]]$G = @()) [pscustomobject]@{ Privilegiada = $P; Codigo = $C; Motivo = $M; Conta = $Conta; Dominio = $dominio; GruposProtegidos = @($G); Fonte = 'tokenGroups' } }
    if ($ErroAdaptador) { return (& $r $null 'AD_ADAPTADOR' ('adaptador LDAP indisponível ({0})' -f $ErroAdaptador)) }
    if (-not $Topologia -or -not $Topologia.Encontrado) { return (& $r $null 'AD_DOMINIO_NAO_RESOLVIDO' 'domínio do SID não resolvido') }
    if (-not $Busca -or $Busca.Sucesso -ne $true) { return (& $r $null 'AD_CONSULTA_FALHOU' ('busca do objeto falhou: {0}' -f $(if ($Busca) { $Busca.Erro } else { 'não executada' }))) }
    $objs = @(@($Busca.Objetos) | Where-Object { $_ })
    if (@($objs | Where-Object { @($_.SidHistorico) -contains $Sid }).Count) { return (& $r $null 'AD_SIDHISTORY' 'SID em sIDHistory (conta migrada): identidade ambígua') }
    $porSid = @($objs | Where-Object { "$($_.SidObjeto)" -eq $Sid })
    if ($porSid.Count -eq 0) { return (& $r $null 'AD_OBJETO_AUSENTE' 'nenhum objeto com este objectSid') }
    if ($objs.Count -gt 1) { return (& $r $null 'AD_AMBIGUO' ('{0} objetos correspondem ao SID' -f $objs.Count)) }
    $o = $porSid[0]
    # 1) adminCount: VETO conservador
    $veto = ConvertTo-PrivilegioAdminCount $(if ($o.PSObject.Properties['AdminCount']) { $o.AdminCount } else { $null })
    if ($null -eq $veto) { return (& $r $null 'AD_ADMINCOUNT_ILEGIVEL' ('adminCount ilegível: {0}' -f $o.AdminCount) $o.Sam) }
    if ($veto -eq $true) { return (& $r $true 'AD_PRIVILEGIADA' 'adminCount=1 — é ou foi membro de grupo protegido (veto conservador)' $o.Sam) }
    # 2) conjunto protegido (domínio da conta, builtin, raiz da floresta, adicionais)
    $domSid = "$($Topologia.DominioSid)"
    if (-not $domSid) { return (& $r $null 'AD_DOMINIO_NAO_RESOLVIDO' 'SID do domínio da conta ausente na topologia' $o.Sam) }
    $prot = @{}
    foreach ($x in $RidsDominio) { $prot[('{0}-{1}' -f $domSid, $x)] = $Nomes["$x"] }
    foreach ($x in $SidsBuiltin) { $prot[$x] = $Nomes[$x] }
    $raiz = "$($Topologia.RaizFlorestaSid)"
    if ($raiz) { foreach ($x in $RidsFloresta) { $prot[('{0}-{1}' -f $raiz, $x)] = $Nomes["$x"] } }
    foreach ($x in @($SidsProtegidosAdicionais)) { if ($x) { $prot["$x".ToUpperInvariant()] = 'SID protegido configurado' } }
    # 3) grupo primário
    $pg = if ($o.PSObject.Properties['PrimaryGroupId']) { "$($o.PrimaryGroupId)".Trim() } else { '' }
    if ($pg -notmatch '^\d+$') { return (& $r $null 'AD_GRUPO_PRIMARIO_ILEGIVEL' 'primaryGroupID ausente ou ilegível — associação não verificável' $o.Sam) }
    $pgSid = '{0}-{1}' -f $domSid, $pg
    if ($prot.ContainsKey($pgSid)) { return (& $r $true 'AD_PRIVILEGIADA' ('grupo PRIMÁRIO protegido: {0} ({1})' -f $prot[$pgSid], $pgSid) $o.Sam @($pgSid)) }
    # 4) associação transitiva atual (tokenGroups)
    if (-not $Grupos -or $Grupos.Sucesso -ne $true) { return (& $r $null 'AD_GRUPOS_NAO_VERIFICADOS' ('associação transitiva a grupos protegidos não lida (tokenGroups): {0}' -f $(if ($Grupos -and $Grupos.Erro) { $Grupos.Erro } else { 'não consultada' })) $o.Sam) }
    if ("$($Grupos.SidObjeto)" -ne $Sid) { return (& $r $null 'AD_SID_DIVERGENTE' ('a leitura de grupos devolveu outro objectSid ({0})' -f $Grupos.SidObjeto) $o.Sam) }
    $achados = @(@($Grupos.TokenGroups) | Where-Object { $_ -and $prot.ContainsKey("$_".ToUpperInvariant()) } | ForEach-Object { "$_".ToUpperInvariant() } | Select-Object -Unique)
    if ($achados.Count) { return (& $r $true 'AD_PRIVILEGIADA' ('membro (transitivo) de grupo protegido: {0}' -f (($achados | ForEach-Object { '{0} ({1})' -f $prot[$_], $_ }) -join ', ')) $o.Sam $achados) }
    # 5) contexto de floresta
    if (-not $raiz) { return (& $r $null 'AD_FLORESTA_INDET' 'raiz da floresta não identificada: Enterprise/Schema Admins não verificáveis' $o.Sam) }
    if ($raiz -ne $domSid -or [int]("0$($Topologia.DominiosFloresta)") -ne 1) {
        return (& $r $null 'AD_FLORESTA_MULTIDOMINIO' ('floresta com mais de um domínio ou conta fora da raiz ({0}): vínculos a grupos universais de outros domínios (ex.: Enterprise/Schema Admins) não são garantidos por um DC do domínio da conta' -f $Topologia.DominioDns) $o.Sam)
    }
    return (& $r $false 'AD_SEM_PRIVILEGIO' ('tokenGroups ({0} grupo(s), transitivo, inclui o primário {1}) sem grupo protegido; adminCount sem veto; floresta de domínio único' -f @($Grupos.TokenGroups).Count, $pgSid) $o.Sam)
}

function Test-PrecisaPrivilegioAD {
    <#
      PURA (rc8): o levantamento (Manual/Inativos365) consulta o privilégio no
      AD só quando ele é o ÚNICO motivo restante de um perfil de domínio —
      assim nenhuma consulta de rede é feita para perfis já bloqueados.
    #>
    param([string]$Tipo, [object[]]$Motivos = @())
    if ($Tipo -ne 'Domínio') { return $false }
    $c = @(@($Motivos) | ForEach-Object { if ("$_" -match '^\[([A-Z_]+)\]') { $Matches[1] } })
    return (($c -contains 'AD_PRIVILEGIO_INDET') -and (@($c | Where-Object { $_ -ne 'AD_PRIVILEGIO_INDET' }).Count -eq 0))
}

function Get-PrivilegioContaAD {
    <#
      EFEITO (rede, somente leitura; rc8; 7.5): privilégio da conta de domínio
      -Sid no AD, pelo adaptador LDAP da política (assinatura + selagem,
      tempo-limite, sem RSAT, NENHUMA escrita):
        1. topologia do domínio do SID (com a raiz da floresta);
        2. objeto por objectSid (adminCount, primaryGroupID) — PDC primeiro,
           no máximo 2 servidores;
        3. tokenGroups do MESMO objeto no MESMO DC (associação transitiva
           atual, inclusive grupo primário).
      Decisão pura em Get-AvaliacaoPrivilegioAD. -CacheTopologia reaproveita a
      descoberta SÓ na rodada; a revalidação antes da remoção chama sem cache.
      7.9 (R2) — orçamento da rodada em CADA etapa (tempo-limite efetivo =
      min(configurado, saldo); sem saldo mínimo não começa); resposta que chega
      com o prazo vencido => INDETERMINADO; prazo conferido antes da decisão.
      7.9 — a busca do objeto por SID é a MESMA da rodada (cache "busca|<SID>",
      compartilhada com atividade e presença no AD).
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, [hashtable]$CacheTopologia = $null)
    $timeout = [Math]::Max(1, [int]$Script:Config.TimeoutConsultaADSegundos)
    $extras = @($Script:Config.SidsProtegidosAdicionais)
    $sidObj = $null; try { $sidObj = New-Object Security.Principal.SecurityIdentifier($Sid) } catch { <# SID fora do formato: fica sem domínio #> }
    $domSid = if ($sidObj -and $sidObj.AccountDomainSid) { $sidObj.AccountDomainSid.Value } else { $null }
    if (-not $domSid) { return (Get-AvaliacaoPrivilegioAD -Sid $Sid -Topologia ([pscustomobject]@{ Encontrado = $false; DominioDns = $null }) -SidsProtegidosAdicionais $extras) }
    $ad = Initialize-AdaptadorLDAP
    if (-not $ad.Disponivel) { return (Get-AvaliacaoPrivilegioAD -Sid $Sid -ErroAdaptador $ad.Erro -SidsProtegidosAdicionais $extras) }
    # 7.8 (QA-05) — prazo/ESC antes de cada etapa de rede; interrupção => privilégio INDETERMINADO (perfil preservado)
    $interrompe = { param($motivo) $av = Get-AvaliacaoPrivilegioAD -Sid $Sid -ErroAdaptador ('não consultado: {0}' -f $motivo) -SidsProtegidosAdicionais $extras
        if ($av.PSObject.Properties['Codigo']) { $av.Codigo = $(if ("$motivo" -like 'cancelado*') { 'AD_CANCELADO' } else { 'AD_PRAZO_ESGOTADO' }) }
        # 7.9.1 — o motivo descreve a INTERRUPÇÃO (antes herdava "adaptador LDAP indisponível" do ramo do adaptador)
        if ($av.PSObject.Properties['Motivo']) { $av.Motivo = ('consulta interrompida antes de concluir ({0}): privilégio INDETERMINADO, nada é liberado' -f $motivo) }
        Write-Log ('Privilégio no AD de {0}: INDETERMINADO — {1}' -f $Sid, $motivo) 'DETAL' -SemConsole; $av }
    $tardia = 'resposta recebida com o prazo da rodada já vencido — descartada'
    $int = Get-InterrupcaoConsultaAD
    if ($int) { return (& $interrompe $int) }
    $topo = $null
    if ($CacheTopologia -and $CacheTopologia.ContainsKey($domSid)) {
        $c = $CacheTopologia[$domSid]
        $topo = if ($c -is [hashtable] -and $c.ContainsKey('Topologia')) { $c.Topologia } else { $c }
    }
    if (-not $topo) {
        $et = Get-EtapaAD -ConfiguradoSeg ([Math]::Min(240, $timeout * 3))
        if (-not $et.Iniciar) { return (& $interrompe $et.Motivo) }
        $topo = Get-TopologiaDominioAD -SidDominio $domSid -TimeoutSeg $et.TimeoutSeg
        if (Test-RespostaADForaDoPrazo) { return (& $interrompe $tardia) }
        if ($CacheTopologia -and $topo.Encontrado -and $topo.Completo) { $CacheTopologia[$domSid] = @{ Topologia = $topo; ColetadaEmSeg = (Get-SegundosMonotonicos); Origem = 'descoberta' } }
    }
    $busca = $null; $grupos = $null
    if ($topo.Encontrado) {
        $chaveBusca = 'busca|' + $Sid
        if ($CacheTopologia -and $CacheTopologia.ContainsKey($chaveBusca) -and $CacheTopologia[$chaveBusca].Busca -and $CacheTopologia[$chaveBusca].Busca.Sucesso -and "$($CacheTopologia[$chaveBusca].DominioSid)" -eq $domSid) {
            $busca = $CacheTopologia[$chaveBusca].Busca
        } else {
            $dcs = @(@($topo.DCs) | Where-Object { $_ -and "$($_.Nome)" })
            $ordem = @(@($dcs | Where-Object { "$($_.Nome)" -ieq "$($topo.Pdc)" }) + @($dcs | Where-Object { "$($_.Nome)" -ine "$($topo.Pdc)" }) | Select-Object -First 2)
            foreach ($s in $ordem) {
                $et = Get-EtapaAD -ConfiguradoSeg $timeout
                if (-not $et.Iniciar) { return (& $interrompe $et.Motivo) }
                $busca = Read-ObjetoADPorSid -Servidor $s.Nome -DominioDns $topo.DominioDns -Sid $Sid -TimeoutSeg $et.TimeoutSeg
                if (Test-RespostaADForaDoPrazo) { return (& $interrompe $tardia) }
                if ($busca.Sucesso) { break }
            }
            if ($CacheTopologia -and $busca -and $busca.Sucesso) { $CacheTopologia[$chaveBusca] = @{ Busca = $busca; DominioSid = $domSid; ColetadaEmSeg = (Get-SegundosMonotonicos) } }
        }
        $objs = @(if ($busca -and $busca.Sucesso) { $busca.Objetos })
        $unico = @($objs | Where-Object { "$($_.SidObjeto)" -eq $Sid })
        if ($objs.Count -eq 1 -and $unico.Count -eq 1 -and $unico[0].Guid) {
            $et = Get-EtapaAD -ConfiguradoSeg $timeout
            if (-not $et.Iniciar) { return (& $interrompe $et.Motivo) }
            $grupos = Read-GruposTokenAD -Servidor $busca.Servidor -ObjectGuid $unico[0].Guid -TimeoutSeg $et.TimeoutSeg
            if (Test-RespostaADForaDoPrazo) { return (& $interrompe $tardia) }
        }
    }
    # 7.9 (R2) — nada decidido com o prazo vencido
    if (Test-RespostaADForaDoPrazo) { return (& $interrompe $tardia) }
    $av = Get-AvaliacaoPrivilegioAD -Sid $Sid -Topologia $topo -Busca $busca -Grupos $grupos -SidsProtegidosAdicionais $extras
    Write-Log ('Privilégio no AD de {0}: {1} [{2}] ({3})' -f $Sid, $(if ($av.Privilegiada -eq $true) { 'PRIVILEGIADA' } elseif ($av.Privilegiada -eq $false) { 'sem privilégio (verificado)' } else { 'INDETERMINADO' }), $av.Codigo, $av.Motivo) 'DETAL' -SemConsole
    return $av
}

function Read-GruposTokenAD {
    <#
      EFEITO (rede, somente leitura; 7.5): tokenGroups — atributo CONSTRUÍDO
      com os grupos de segurança TRANSITIVOS do objeto (aninhamento e grupo
      primário) — e objectSid do objeto <GUID=...> NESTE DC. Só existe em busca
      de escopo Base. Nenhuma escrita LDAP.
    #>
    param([Parameter(Mandatory = $true)][string]$Servidor, [Parameter(Mandatory = $true)][string]$ObjectGuid, [int]$TimeoutSeg = 15)
    $bloco = {
        param($Servidor, $Guid, $TimeoutSeg)
        $ErrorActionPreference = 'Stop'
        Add-Type -AssemblyName System.DirectoryServices.Protocols
        $t = [TimeSpan]::FromSeconds($TimeoutSeg)
        $c = New-Object System.DirectoryServices.Protocols.LdapConnection((New-Object System.DirectoryServices.Protocols.LdapDirectoryIdentifier($Servidor, 389, $false, $false)))
        try {
            $c.AuthType = [System.DirectoryServices.Protocols.AuthType]::Negotiate
            $c.SessionOptions.ProtocolVersion = 3; $c.SessionOptions.Signing = $true; $c.SessionOptions.Sealing = $true
            $c.SessionOptions.ReferralChasing = [System.DirectoryServices.Protocols.ReferralChasingOptions]::None
            $c.Timeout = $t
            $c.Bind()
            $req = New-Object System.DirectoryServices.Protocols.SearchRequest(('<GUID={0}>' -f $Guid), '(objectClass=*)', [System.DirectoryServices.Protocols.SearchScope]::Base, [string[]]@('tokenGroups', 'objectSid'))
            $req.TimeLimit = $t
            $resp = [System.DirectoryServices.Protocols.SearchResponse]$c.SendRequest($req, $t)
            if ($resp.Entries.Count -ne 1) { throw ('{0} entrada(s) para o GUID {1}' -f $resp.Entries.Count, $Guid) }
            $a = $resp.Entries[0].Attributes
            if (-not $a.Contains('tokenGroups')) { throw 'tokenGroups não retornado pelo DC' }
            $tg = @($a['tokenGroups'].GetValues([byte[]]) | ForEach-Object { (New-Object System.Security.Principal.SecurityIdentifier([byte[]]$_, 0)).Value })
            if ($tg.Count -eq 0) { throw 'tokenGroups vazio (a conta sempre tem ao menos o grupo primário)' }
            $sb = if ($a.Contains('objectSid')) { @($a['objectSid'].GetValues([byte[]]))[0] } else { $null }
            [pscustomobject]@{ Servidor = $Servidor; Sucesso = $true; TokenGroups = @($tg)
                               SidObjeto = $(if ($sb) { (New-Object System.Security.Principal.SecurityIdentifier([byte[]]$sb, 0)).Value } else { $null }); Erro = $null }
        } finally { $c.Dispose() }
    }
    # 7.9 (R2) — sem +5 s: a espera é o tempo-limite efetivo da etapa
    $r = Invoke-ComTempoLimite -Bloco $bloco -Argumentos @($Servidor, $ObjectGuid, $TimeoutSeg) -TimeoutSeg $TimeoutSeg
    if ($r.Concluido -and @($r.Resultado).Count -eq 1 -and -not $r.Erro) { return @($r.Resultado)[0] }
    return [pscustomobject]@{ Servidor = $Servidor; Sucesso = $false; TokenGroups = @(); SidObjeto = $null; Erro = $(if ($r.Erro) { $r.Erro } else { 'resultado vazio' }) }
}

function ConvertTo-ResumoEvidenciaAD {
    <# PURA (rc6): resumo da evidência AD para o relatório por alvo (sem objetos .NET). #>
    param($Evidencia, [double]$AgoraSeg = 0)
    if (-not $Evidencia -or -not $Evidencia.Avaliacao) { return $null }
    $a = $Evidencia.Avaliacao
    $fmt = { param($d) if ($d) { ([datetime]$d).ToString('o') } else { $null } }
    return [pscustomobject]@{
        Estado = $a.Estado; Codigo = $a.Codigo; Motivo = $a.Motivo; Dominio = $a.DominioDns; DominioSid = $a.DominioSid; Objeto = $a.ObjetoDn; Conta = $a.Conta
        Habilitada = $a.Habilitada; LastLogonTimestampUtc = (& $fmt $a.LastLogonTimestampUtc); MaiorLastLogonUtc = (& $fmt $a.MaiorLastLogonUtc)
        DcMaiorLastLogon = $a.DcMaiorLastLogon; MaiorLogonUtc = (& $fmt $a.MaiorLogonUtc); FonteMaiorLogon = $a.FonteMaiorLogon
        DcsEsperados = @($a.DcsEsperados); DcsRespondentes = @($a.DcsRespondentes); DcsSemResposta = @($a.DcsSemResposta); Rodcs = @($a.Rodcs)
        CoberturaCompleta = [bool]$a.Completo; OrigemDominio = $a.OrigemTopologia; OrigemTopologia = $Evidencia.OrigemTopologia; IdadeTopologiaSeg = $Evidencia.IdadeTopologiaSeg
        ConsultadoEmParedeUtc = $Evidencia.ConsultadoEmParedeUtc; IdadeEvidenciaSeg = $(if ($AgoraSeg -gt 0) { [Math]::Round($AgoraSeg - [double]$Evidencia.ConsultadoEmSeg, 1) } else { $null })
        Cancelado = [bool]$Evidencia.Cancelado
        Privilegiada = $(if ($a.PSObject.Properties['Privilegiada']) { $a.Privilegiada } else { $null })   # rc8 — adminCount (só veto na 7.5)
        # 7.5 — dimensões separadas
        Cobertura = $(if ($a.PSObject.Properties['Cobertura']) { $a.Cobertura } else { $null })
        DadosValidos = $(if ($a.PSObject.Properties['DadosValidos']) { $a.DadosValidos } else { $null })
        Atividade = $(if ($a.PSObject.Properties['Atividade']) { $a.Atividade } else { $null })
    }
}

function Get-StatusConsultaAD {
    <#
      PURA (rc6): situação agregada das consultas de uma rodada, para o painel e o relatório.
        NaoConsultada | Completa | Parcial | Indisponivel | Falha
      Nunca inferida por WTS, logon em cache ou ingresso da máquina.
    #>
    param([object[]]$Avaliacoes = @())
    $av = @(@($Avaliacoes) | Where-Object { $_ })
    if ($av.Count -eq 0) { return 'NaoConsultada' }
    $indisp = @($av | Where-Object { $_.Codigo -in @('AD_ADAPTADOR', 'AD_DOMINIO_NAO_RESOLVIDO', 'AD_DESCOBERTA') }).Count
    $falha = @($av | Where-Object { $_.Estado -eq 'Falha' }).Count
    $ok = @($av | Where-Object { $_.Completo -eq $true }).Count
    if ($ok -eq $av.Count) { return 'Completa' }
    if ($indisp -eq $av.Count) { return 'Indisponivel' }
    if ($falha -gt 0 -and $ok -eq 0 -and ($falha -eq $av.Count)) { return 'Falha' }
    return 'Parcial'
}

function Get-PosCondicaoPerfil {
    <#
      EFEITO (leitura; rc6): pós-condição LOCAL por SID e caminho — nunca declara
      sucesso com remoção parcial. 7.5 — -VerificarConta (identidade LOCAL):
      a conta também precisa estar ausente (confirmação positiva por SID).
      Resíduo (conta, Win32_UserProfile, pasta ou ProfileList) => Completa=$false.
      7.12 (N1/N2) — fontes do leitor ÚNICO Get-LeituraAusenciaPerfil, em três
      estados: leitura que falhou deixa o campo NULO (desconhecido, como
      PerfilAusente já fazia) e nunca $true; a chave EXATA ProfileList\<SID>.bak
      entra na prova. Acrescenta ChaveBakAusente, Fontes e Motivos (os campos de
      sempre continuam, com o mesmo sentido); Completa exige tudo CONFIRMADO ausente.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, [Parameter(Mandatory = $true)][string]$Caminho, [switch]$VerificarConta)
    $lei = Get-LeituraAusenciaPerfil -Sid $Sid -Caminho $Caminho
    $aus = { param($e) switch ("$e") { 'Ausente' { $true } 'Presente' { $false } default { $null } } }
    $perfilAusente = & $aus $lei.Fontes.Perfil.Estado
    $pastaAusente = & $aus $lei.Fontes.Pasta.Estado
    $chaveAusente = & $aus $lei.Fontes.Chave.Estado
    $bakAusente = & $aus $lei.Fontes.ChaveBak.Estado
    $contaAusente = if ($VerificarConta) { Test-ContaLocalAusentePorSid -Sid $Sid } else { $true }
    $mot = @(@($lei.Motivos) + @(if ($VerificarConta -and $contaAusente -ne $true) { '[POSCONDICAO] conta local PRESENTE ou não verificável por SID' }))
    return [pscustomobject]@{ PerfilAusente = $perfilAusente; PastaAusente = $pastaAusente; ChaveAusente = $chaveAusente; ContaAusente = $contaAusente
                              Completa = ([bool]$lei.Completa -and ($contaAusente -eq $true)); ChaveBakAusente = $bakAusente
                              Fontes = [pscustomobject][ordered]@{ Perfil = "$($lei.Fontes.Perfil.Estado)"; Pasta = "$($lei.Fontes.Pasta.Estado)"; Chave = "$($lei.Fontes.Chave.Estado)"; ChaveBak = "$($lei.Fontes.ChaveBak.Estado)" }
                              Motivos = $mot }
}

function Confirm-PoliticaInativosAD {
    <# 7.5 — compatibilidade: confirmação única do plano ("EXCLUIR <n>"), a mesma de todas as regras. #>
    param([object[]]$Alvos = @())
    return (Confirm-UserDeletion -Selecionados @($Alvos))
}

function Invoke-PoliticaInativos9MesesAD {
    <#
      7.5 — atalho LEGADO (opção 13; tarefas AvaliarInativosAD e
      RemoverPerfisInativosAD) da regra AD >9 meses pelo FLUXO ÚNICO.
      Mudança de contrato da 7.5: a regra é INDEPENDENTE do uso local (o logon
      no AD há mais de 9 meses de calendário basta); sessão, perfil carregado,
      processos, privilégio e demais proteções continuam bloqueando. SEM backup.
      7.3.4 — sem travas de configuração (PermitirPoliticaAD9Meses, a trava
      global e PermitirRemoverPerfilDominio são legadas). Remove só o perfil
      LOCAL; a conta no AD é preservada. Menu sem autorização => só avalia;
      automação sem autorização => BLOQUEADO. O relatório por alvo continua em
      $Script:Estado.PoliticaInativosAD.
    #>
    param([string]$Origem = 'Menu', [switch]$SomenteLevantamento)
    Invoke-PoliticasPerfis -Escopo 'AD9Meses' -Acao $(if ($SomenteLevantamento) { 'Avaliar' } else { 'Remover' }) -Origem $Origem -ConsultarAD -NomeModulo $Script:NomeModuloInativosAD
}
