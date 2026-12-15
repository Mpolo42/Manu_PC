# Manutenção Windows Unificada — módulo ManutencaoWindows
# 12b-Referencia-Temporal
# 8.0.0 — parte nova da DIVISÃO de 12-Data-Hora.ps1 (as partes do módulo ficam com até 600 linhas): a referência temporal confiável da sessão e a sua vigência.
# As funções vieram sem mudança no texto (declaradas em Tests\Alteracoes-Declaradas.ps1, EstruturaPorVersao.Movidas).
# Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

function Test-ReferenciaTemporal {
    <#
      Coleta a evidência temporal e decide com Get-DecisaoReferenciaTemporal.
      rc3 — corrige o QA-01 (a rc2 reassociava a prova de sincronização ao
      relógio de parede do momento; um salto de +2 anos virava âncora
      "confiável" sem nenhuma medição):
        1. Get-AvaliacaoAncoraTemporal verifica se a âncora armazenada ou a
           prova de sincronização desta execução continuam vigentes AGORA
           (RunId, coerência monotônica, validade e relógio de parede dentro
           de LimiteDesvioRelogioSegundos da referência validada);
        2. vigente => a referência validada avança pelo tempo monotônico e a
           âncora é MANTIDA (nunca recriada com o relógio de parede);
        3. salto, incoerência, prova incompleta, expiração ou ausência =>
           NOVA evidência: desvio medido (Measure-DesvioRelogio, somente
           leitura). rc4: a medição só vale se Get-AvaliacaoMedicaoDesvio
           comprovar a continuidade do relógio antes, durante (cada amostra)
           e depois da coleta, com amostras concordantes dentro do limite; a
           âncora nova é o último ponto verificado, e a continuidade é conferida
           de novo até o instante da criação. Sem nova evidência, a exclusão por
           idade fica bloqueada. A hora do sistema nunca é alterada aqui.
      Resultado em $Script:Estado.ReferenciaTemporal* e EvidenciaTemporal.
    #>
    param($Perfis = $null)
    $validade = [int]$Script:Config.ValidadeEvidenciaTemporalMinutos * 60
    if ($validade -le 0) { $validade = 3600 }
    $limite = [int]$Script:Config.LimiteDesvioRelogioSegundos
    if ($limite -le 0) { $limite = 300 }
    $agoraSeg = Get-SegundosMonotonicos
    $parede = Get-RelogioParedeUtc

    $av = Get-AvaliacaoAncoraTemporal -Ancora $Script:ReferenciaTempo -Hora $Script:Estado.Hora -RunId $Script:Estado.RunId -ParedeUtc $parede `
                                      -AgoraSeg $agoraSeg -LimiteDesvioSeg $limite -ValidadeSeg $validade
    $ref = if ($av.Utilizavel) { [datetime]$av.ReferenciaUtc } else { $parede }
    $futuros = @(@($Perfis) | Where-Object { $_ -and $_.LastUseTime -and (([datetime]$_.LastUseTime).ToUniversalTime() -gt $ref.AddDays(1)) }).Count

    $med = $null; $nova = $null; $segRef = $agoraSeg; $desvio = $null; $avMed = $null
    if ($av.Utilizavel) {
        $anc = $av.Ancora
        $ehSinc = ("$($anc.Origem)" -eq 'Sincronizacao')
        $idade = $agoraSeg - [double]$anc.Seg
        $dec = Get-DecisaoReferenciaTemporal -AgoraUtc $ref -PerfisFuturos $futuros -SincRealizada $ehSinc -SincIdadeSeg $(if ($ehSinc) { $idade } else { $null }) `
                                             -DesvioSeg $(if (-not $ehSinc) { $anc.DesvioSeg } else { $null }) -DesvioIdadeSeg $(if (-not $ehSinc) { $idade } else { $null }) `
                                             -Servidor "$($anc.Servidor)" -LimiteDesvioSeg $limite -ValidadeSeg $validade
        if ($dec.Confiavel) { $nova = [pscustomobject]@{ Utc = [datetime]$anc.Utc; Seg = [double]$anc.Seg; Origem = $anc.Origem; RunId = $Script:Estado.RunId
                                                        ValidoAteSeg = [double]$anc.ValidoAteSeg; DesvioSeg = $anc.DesvioSeg; Servidor = $anc.Servidor } }
    } else {
        $paredeMed = $parede
        if ($parede.Year -ge 2026 -and $futuros -eq 0) {
            # rc4 — leituras (parede, monotônico) imediatamente antes e depois da
            # coleta; cada amostra traz as suas. A avaliação exige continuidade na
            # cadeia inteira: a leitura posterior sozinha não prova nada.
            $pAntes = Get-RelogioParedeUtc; $mAntes = Get-SegundosMonotonicos
            $med = Measure-DesvioRelogio
            $pDepois = Get-RelogioParedeUtc; $mDepois = Get-SegundosMonotonicos
            $avMed = Get-AvaliacaoMedicaoDesvio -Medicao $med -ParedeAntesUtc $pAntes -MonoAntes $mAntes -ParedeDepoisUtc $pDepois -MonoDepois $mDepois `
                                                -LimiteDesvioSeg $limite -ToleranciaSeg $Script:ToleranciaContinuidadeRelogioSeg -MinAmostras $Script:MinimoAmostrasDesvio
            $segRef = $mDepois; $paredeMed = $pDepois
        }
        if ($avMed -and $avMed.Aceita) { $desvio = [double]$avMed.DesvioSeg }
        $dec = Get-DecisaoReferenciaTemporal -AgoraUtc $paredeMed -PerfisFuturos $futuros -DesvioSeg $desvio -DesvioIdadeSeg $(if ($null -ne $desvio) { 0.0 } else { $null }) `
                                             -Servidor $(if ($med) { "$($med.Servidor)" } else { '' }) -LimiteDesvioSeg $limite -ValidadeSeg $validade
        if (-not $dec.Confiavel -and $avMed -and -not $avMed.Aceita -and $avMed.Codigo -ne 'SEM_MEDICAO' -and
            ($dec.Codigo -ne 'ATRASADO' -or $avMed.Codigo -in @('SALTO_MEDICAO', 'INCOERENTE', 'AMOSTRAS_DIVERGENTES'))) {
            # rc4 — medição recusada (salto, vínculo, amostras): o motivo é o da
            # avaliação; uma quebra de continuidade vem antes do "ano atrasado".
            $motMed = if ($dec.Codigo -eq 'ATRASADO') { '{0}; {1}' -f $avMed.Motivo, $dec.Motivo } else { $avMed.Motivo }
            $dec = [pscustomobject]@{ Confiavel = $false; Codigo = $avMed.Codigo; Motivo = $motMed; Evidencia = $null; RestanteSeg = 0 }
        }
        if ($dec.Confiavel) {
            # rc4 — continuidade também entre a última leitura verificada e a criação da âncora
            $pAnc = Get-RelogioParedeUtc; $mAnc = Get-SegundosMonotonicos
            $desc = Get-DescontinuidadeRelogio -ParedeA $paredeMed -MonoA $segRef -ParedeB $pAnc -MonoB $mAnc -ToleranciaSeg $Script:ToleranciaContinuidadeRelogioSeg
            if (-not $desc) { $desc = Get-DescontinuidadeRelogio -ParedeA $pAntes -MonoA $mAntes -ParedeB $pAnc -MonoB $mAnc -ToleranciaSeg $Script:ToleranciaContinuidadeRelogioSeg }   # acumulado desde o início da coleta
            if ($desc) {
                $motDesc = if ($desc.Tipo -eq 'INCOERENTE') { 'relógio monotônico voltou entre a medição e a criação da âncora' }
                           else { 'relógio do sistema {0} {1:N0} s entre a medição e a criação da âncora (tolerância {2} s)' -f $(if ($desc.SaltoSeg -gt 0) { 'adiantou' } else { 'atrasou' }), [Math]::Abs($desc.SaltoSeg), $Script:ToleranciaContinuidadeRelogioSeg }
                $dec = [pscustomobject]@{ Confiavel = $false; Codigo = $(if ($desc.Tipo -eq 'INCOERENTE') { 'INCOERENTE' } else { 'SALTO_MEDICAO' }); Motivo = $motDesc; Evidencia = $null; RestanteSeg = 0 }
            } else {
                $nova = [pscustomobject]@{ Utc = $paredeMed; Seg = $segRef; Origem = 'Desvio'; RunId = $Script:Estado.RunId; ValidoAteSeg = $segRef + $validade; DesvioSeg = $desvio; Servidor = $med.Servidor }
            }
        } elseif ($dec.Codigo -eq 'SEM_PROVA' -and $av.Codigo -ne 'SEM_PROVA') {
            # sem evidência nova: o motivo é o da avaliação (salto, incoerência, expiração...)
            $dec = [pscustomobject]@{ Confiavel = $false; Codigo = $av.Codigo; Motivo = $av.Motivo; Evidencia = $null; RestanteSeg = 0 }
        }
    }
    $motivo = $dec.Motivo
    if (-not $av.Utilizavel -and $av.Codigo -in @('SALTO', 'INCOERENTE', 'INCOMPLETA') -and $dec.Codigo -ne $av.Codigo) { $motivo = '{0}; {1}' -f $av.Motivo, $motivo }
    if ($med -and -not $med.Medido) { $motivo = '{0}; medição de desvio falhou: {1}' -f $motivo, $med.Erro }

    if ($dec.Confiavel) { $Script:ReferenciaTempo = $nova }
    elseif ($av.Codigo -in @('INCOERENTE', 'RUNID')) { $Script:ReferenciaTempo = $null }   # conjunto inválido: descartado
    # SALTO/EXPIRADA: a âncora anterior (coerente) é mantida como melhor
    # estimativa de "agora", mas NÃO sustenta decisão: a evidência não é vigente.

    $Script:Estado.ReferenciaTemporalConfiavel = [bool]$dec.Confiavel
    $Script:Estado.MotivoReferenciaTemporal = "[$($dec.Codigo)] $motivo"
    $Script:Estado.ReferenciaTemporalValidaAteSeg = $(if ($dec.Confiavel) { [double]$nova.ValidoAteSeg } else { $null })
    $Script:Estado.EvidenciaTemporal = [pscustomobject]@{
        Codigo = $dec.Codigo; Evidencia = $(if ($nova) { $nova.Origem } else { $null }); DesvioSegundos = $desvio
        Servidor = $(if ($med) { $med.Servidor } elseif ($nova) { $nova.Servidor } else { $null }); LimiteDesvioSegundos = $limite; ValidadeSegundos = $validade
        AvaliacaoAncora = $av.Codigo; SaltoSegundos = $av.SaltoSeg; ParedeUtc = $parede.ToString('o'); RunId = $Script:Estado.RunId
        AncoraUtc = $(if ($nova) { ([datetime]$nova.Utc).ToString('o') } else { $null }); AncoraSeg = $(if ($nova) { $nova.Seg } else { $null })
        AvaliacaoMedicao = $(if ($avMed) { $avMed.Codigo } else { $null }); AmostrasMedicao = $(if ($avMed) { $avMed.Amostras } else { 0 })
        ToleranciaContinuidadeSegundos = $Script:ToleranciaContinuidadeRelogioSeg
        ReferenciaUtc = $(if ($nova) { ([datetime]$nova.Utc).AddSeconds((Get-SegundosMonotonicos) - [double]$nova.Seg).ToString('o') } else { $null })
    }
    Write-Log ('Referência temporal {0}: {1}' -f $(if ($dec.Confiavel) { 'CONFIÁVEL' } else { 'NÃO confiável' }), $Script:Estado.MotivoReferenciaTemporal) $(if ($dec.Confiavel) { 'INFO' } else { 'AVISO' })
    return [bool]$dec.Confiavel
}

function Test-ReferenciaTemporalVigente {
    <#
      A evidência temporal aceita ainda sustenta decisão AGORA?
      rc3: além de aceita e dentro da validade (tempo monotônico), exige
      âncora coerente desta execução e relógio de parede a no máximo
      LimiteDesvioRelogioSegundos da referência validada. Salto detectado aqui
      INVALIDA a evidência (registrado em MotivoReferenciaTemporal): quem
      chama pede nova avaliação (Test-ReferenciaTemporal) ou bloqueia.
    #>
    if (-not $Script:Estado.ReferenciaTemporalConfiavel) { return $false }
    if ($null -eq $Script:Estado.ReferenciaTemporalValidaAteSeg) { return $false }
    $agoraSeg = Get-SegundosMonotonicos
    if ($agoraSeg -gt [double]$Script:Estado.ReferenciaTemporalValidaAteSeg) { return $false }
    $a = Get-AncoraTemporalCoerente -AgoraSeg $agoraSeg
    if (-not $a) {
        $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.ReferenciaTemporalValidaAteSeg = $null
        $Script:Estado.MotivoReferenciaTemporal = '[INCOERENTE] evidência aceita sem âncora validada coerente desta execução'
        return $false
    }
    $limite = [int]$Script:Config.LimiteDesvioRelogioSegundos
    if ($limite -le 0) { $limite = 300 }
    $ref = ([datetime]$a.Utc).AddSeconds($agoraSeg - [double]$a.Seg)
    $salto = ((Get-RelogioParedeUtc) - $ref).TotalSeconds
    if ([Math]::Abs($salto) -gt $limite) {
        $Script:Estado.ReferenciaTemporalConfiavel = $false; $Script:Estado.ReferenciaTemporalValidaAteSeg = $null
        $Script:Estado.MotivoReferenciaTemporal = ('[SALTO] relógio do sistema {0} {1:N0} s desde a validação (limite {2} s) — exclusão por idade bloqueada até nova evidência' -f $(if ($salto -gt 0) { 'adiantou' } else { 'atrasou' }), [Math]::Abs($salto), $limite)
        Write-Log $Script:Estado.MotivoReferenciaTemporal 'AVISO'
        return $false
    }
    return $true
}
