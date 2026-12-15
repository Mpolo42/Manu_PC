# Manutenção Windows Unificada — módulo ManutencaoWindows
# 14h-Tela-Painel-Seguranca
# 8.0.0 — parte nova da DIVISÃO de 14b-Tela-Modelos.ps1 (as partes do módulo ficam com até 600 linhas): o modelo do
# painel "Segurança do sistema", PURO. Get-ModeloPainel veio da 14b (EstruturaPorVersao.Movidas) e foi dividida
# (AlteracoesPorVersao) em funções puras menores com o MESMO resultado para a mesma entrada — conferido contra a 7.3.7
# por execução lado a lado (ferramenta da rodada Test-EquivalenciaPura); as funções novas estão em
# FuncoesNovasPorVersao. Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

# =============================================================================
#  SEÇÃO 14h — TELA: PAINEL "SEGURANÇA DO SISTEMA" (modelo puro; rc2, dividido na 8.0.0)
#    COLETA ...... Get-ColetaPainel: a coleta guardada e a última tentativa -> o estado (recente, antiga, ...)
#    TÍTULO ...... Get-StatusPainel: a linha de status do título (curta, média e completa)
#    ITENS ....... Get-ItemPainelTpm, Get-ItemPainelSecureBoot, Get-ItemPainelCertificados (e, com pedido da opção
#                  12 posterior à coleta, Get-ItemPainelSolicitacaoUEFI); complementares em
#                  Get-ItensComplementaresPainel (disco) e Get-ItemPainelRelogio (data e hora); cada item por New-ItemPainel
# =============================================================================

function Get-ModeloPainel {
    <#
      PURA (rc2): estado coletado -> painel de segurança. Fail-closed na apresentação: sem coleta => "Não
      consultado — opção 7" (nunca OK); OK só para TPM 'Conforme', Secure Boot 'Ativo' e certificados 'Atualizado'
      com consulta realizada e conformidade explícita (desconhecido nunca vira OK, ausente ou desativado); rc3:
      consulta que não se completou é [SEM DADO] e [FALHA] fica para falha comprovada (UEFICA2023Error, firmware
      recusou); consulta incompleta, antiga ou atualização que falhou aparecem no título (dado antigo nunca parece
      recente); pedido da opção 12 POSTERIOR à coleta invalida o item de certificados (confirmar pela opção 7).
      7.3.5 — título "Segurança do sistema" (proposta visual); pendência = [ATENÇÃO]; firmware sem UEFI: certificados
      "Não se aplica" (antes "Migração 2023 não iniciada", falso alarme); o pedido da opção 12 não é "(anterior)";
      sincronização com a data; sem "(opção 8)", que não existe no menu doméstico nem na Auditoria; sem coleta, o disco
      entra como os demais itens sem dado ("Disco do sistema"): o bloco do cabeçalho tem sempre os cinco itens.
      8.0.0: dividida em funções puras menores (a seção 14h, acima), com o MESMO resultado para a mesma entrada.
    #>
    param($Seguranca, $Tentativa, $SolicitacaoUEFI, $Hora, [bool]$Administrador, [bool]$VerificacaoInicial = $true,
          [double]$AgoraSeg = 0, [double]$LimiteAntigoSeg = $Script:PainelCacheAntigoSeg)
    $col = Get-ColetaPainel -Seguranca $Seguranca -Tentativa $Tentativa -AgoraSeg $AgoraSeg -LimiteAntigoSeg $LimiteAntigoSeg
    $tem = $col.Tem; $props = $col.Propriedades; $estado = $col.Estado
    $stt = Get-StatusPainel -Estado $estado -Tentativa $Tentativa -ColetaUtc $col.ColetaUtc -Idade $col.Idade -Completo $col.Completo `
                            -VerificacaoInicial $VerificacaoInicial -LimiteAntigoSeg $LimiteAntigoSeg
    $semDados = if ($estado -eq 'FalhaSemDados') { 'SemDado' } else { 'NaoConsultado' }
    $semDadosTxt = if ($estado -eq 'FalhaSemDados') { 'Não foi possível verificar (consulta falhou)' } else { 'Não consultado — opção 7' }
    $semElev = if (-not $Administrador) { ' (sessão sem elevação)' } else { '' }
    $t = if ($tem) { $Seguranca.TPM } else { $null }
    $s = if ($tem) { $Seguranca.SecureBoot } else { $null }
    $c = if ($tem) { $Seguranca.CertificadosUEFI } else { $null }
    $iTpm = Get-ItemPainelTpm -Tpm $t -SemDados $semDados -SemDadosTexto $semDadosTxt -SemElevacao $semElev
    $iSb = Get-ItemPainelSecureBoot -SecureBoot $s -SemDados $semDados -SemDadosTexto $semDadosTxt -SemElevacao $semElev
    $semUefi = [bool]$s -and ("$($s.Resultado)" -eq 'NaoSuportado')   # 7.3.5 — firmware sem UEFI: a migração 2023 não se aplica
    $iUefi = Get-ItemPainelCertificados -Certificados $c -SemUefi $semUefi -SemDados $semDados -SemDadosTexto $semDadosTxt -SemElevacao $semElev
    # solicitação da opção 12 depois da coleta: o item anterior deixa de valer
    $uefiNovo = ($SolicitacaoUEFI -and (($null -eq $col.ColetaSeg) -or ([double]$SolicitacaoUEFI.TentadaEmSeg -gt $col.ColetaSeg)))
    if ($uefiNovo) { $iUefi = Get-ItemPainelSolicitacaoUEFI -Solicitacao $SolicitacaoUEFI }
    $comp = @(Get-ItensComplementaresPainel -Seguranca $Seguranca -Tem $tem -Propriedades $props -Hora $Hora -SemDados $semDados -SemDadosTexto $semDadosTxt)

    # Dado ANTIGO ou de antes de uma atualização que FALHOU (rc3):
    #   - conformidade antiga NÃO é [OK]: vira [ANTERIOR] (cor padrão), porque
    #     não está comprovada agora;
    #   - problema antigo MANTÉM o marcador ([AVISO], [PENDENTE], [FALHA],
    #     [SEM DADO]) — um alerta não some por envelhecer;
    #   - todo item da coleta antiga diz "(anterior)"; o título dá o horário.
    # (Data e hora não vem desta coleta: tem horário próprio e não muda.)
    if ($estado -in @('Antiga', 'FalhaAtualizacao')) {
        foreach ($i in @($iTpm, $iSb) + @(if (-not $uefiNovo) { $iUefi })) {   # 7.3.5 — o pedido da opção 12 é POSTERIOR à coleta: não envelhece
            if ($i.Nivel -eq 'Conforme') { $i.Nivel = 'Anterior'; $i.Marcador = $Script:PainelMarcadores['Anterior'] }
            $i.Texto = '{0} (anterior)' -f $i.Texto
        }
    }
    return [pscustomobject]@{
        Titulo = 'Segurança do sistema'; Estado = $estado; Status = $stt.Status; StatusMedio = $stt.StatusMedio; StatusNivel = $stt.StatusNivel; StatusCurto = $stt.StatusCurto   # 7.3.5 — título da proposta visual
        Itens = @($iTpm, $iSb, $iUefi); Complementares = @($comp)
        Dica = '7: nova consulta e detalhes. Nenhuma atualização é iniciada pelo painel.'
        ColetadoEmUtc = $col.ColetaUtc; IdadeSeg = $col.Idade; Completo = $col.Completo
        Rodada = $(if ($props -contains 'Rodada') { $Seguranca.Rodada } else { $null })
    }
}

function New-ItemPainel {
    <#
      PURA (8.0.0, da Get-ModeloPainel, onde era um bloco local): um item do painel {Chave, Rotulo, Nivel, Marcador,
      Texto, Complementar}; o marcador vem de $Script:PainelMarcadores pelo nível.
    #>
    param($Chave, $Rotulo, $Nivel, $Texto, [bool]$Complementar = $false)
    return [pscustomobject]@{ Chave = $Chave; Rotulo = $Rotulo; Nivel = $Nivel; Marcador = $Script:PainelMarcadores[$Nivel]; Texto = $Texto; Complementar = $Complementar }
}

function Get-ColetaPainel {
    <#
      PURA (8.0.0, da Get-ModeloPainel): a coleta guardada da opção 7 + a última tentativa -> {Tem, Propriedades,
      ColetaSeg, ColetaUtc, Idade, Completo, Estado}. Estado, na ordem: FalhaSemDados (tentativa sem conclusão e sem
      coleta), NaoConsultado, FalhaAtualizacao (tentativa sem conclusão posterior à coleta), Antiga (idade desconhecida,
      negativa ou acima do limite), Incompleta ou Recente.
    #>
    param($Seguranca, $Tentativa = $null, [double]$AgoraSeg = 0, [double]$LimiteAntigoSeg = 0)
    $tem = [bool]$Seguranca
    $props = if ($tem) { @($Seguranca.PSObject.Properties.Name) } else { @() }
    $coletaSeg = $null; $coletaUtc = $null; $idade = $null
    if ($props -contains 'ColetadoEmSeg' -and $null -ne $Seguranca.ColetadoEmSeg) { $coletaSeg = [double]$Seguranca.ColetadoEmSeg; $idade = $AgoraSeg - $coletaSeg }
    if ($props -contains 'ColetadoEmUtc' -and $null -ne $Seguranca.ColetadoEmUtc) { $coletaUtc = [datetime]$Seguranca.ColetadoEmUtc }
    $completo = ($props -contains 'Completo') -and ($Seguranca.Completo -eq $true)
    $falhou = $Tentativa -and ($Tentativa.Concluida -ne $true) -and ((-not $tem) -or ($null -eq $coletaSeg) -or ([double]$Tentativa.InicioSeg -ge $coletaSeg))
    $estado = if (-not $tem -and $falhou) { 'FalhaSemDados' }
              elseif (-not $tem) { 'NaoConsultado' }
              elseif ($falhou) { 'FalhaAtualizacao' }
              elseif ($null -eq $idade -or $idade -lt 0 -or $idade -gt $LimiteAntigoSeg) { 'Antiga' }
              elseif (-not $completo) { 'Incompleta' }
              else { 'Recente' }
    return [pscustomobject]@{ Tem = $tem; Propriedades = $props; ColetaSeg = $coletaSeg; ColetaUtc = $coletaUtc; Idade = $idade; Completo = $completo; Estado = $estado }
}

function Get-StatusPainel {
    <#
      PURA (8.0.0, da Get-ModeloPainel): o estado da coleta -> a linha de status do título {Status, StatusMedio,
      StatusNivel, StatusCurto}. Consulta RECENTE: só a hora, a idade e a validade ("válida até HH:mm"); a data fica
      nos estados em que o dado pode ser de outro dia (ANTIGA, falha de atualização).
    #>
    param([string]$Estado = '', $Tentativa = $null, $ColetaUtc = $null, $Idade = $null, [bool]$Completo = $false, [bool]$VerificacaoInicial = $true,
          [double]$LimiteAntigoSeg = 0)
    $fmtHora = { param($Utc, [switch]$SoHora) if ($null -eq $Utc) { return 'horário desconhecido' }
              $l = ([datetime]$Utc).ToLocalTime(); if ($SoHora) { return $l.ToString('HH:mm') }; return $l.ToString('dd/MM HH:mm') }
    $idadeTxt = if ($null -ne $Idade) { Format-IdadeTexto $Idade } else { 'idade desconhecida' }
    $validaAteUtc = if ($null -ne $ColetaUtc) { $ColetaUtc.AddSeconds($LimiteAntigoSeg) } else { $null }   # rc4 — validade do resumo
    $incomp = if (-not $Completo) { ' | INCOMPLETA' } else { '' }
    # rc7 — consulta RECENTE (validade de 30 min): só a hora, como na proposta visual; a data
    # continua nos estados em que o dado pode ser de outro dia (ANTIGA, falha de atualização).
    switch ($Estado) {
        'NaoConsultado'    { $st = $(if ($VerificacaoInicial) { 'Ainda não consultado — use a opção 7' } else { 'Verificação inicial desativada — use a opção 7' }); $stN = 'NaoConsultado'; $stC = 'não consultada — use 7' }
        'FalhaSemDados'    { $st = ('Consulta de {0} FALHOU — sem dados' -f (& $fmtHora $Tentativa.InicioUtc -SoHora)); $stN = 'SemDado'; $stC = 'consulta FALHOU' }
        'FalhaAtualizacao' { $st = ('Atualização de {0} FALHOU — dados de {1} ({2})' -f (& $fmtHora $Tentativa.InicioUtc -SoHora), (& $fmtHora $ColetaUtc), $idadeTxt); $stN = 'SemDado'; $stC = 'atualização FALHOU, dados antigos' }
        'Antiga'           { $st = ('Consulta ANTIGA: {0} ({1}; validade de {2} min vencida){3} — use 7' -f (& $fmtHora $ColetaUtc), $idadeTxt, [int]($LimiteAntigoSeg / 60), $incomp); $stN = 'Atencao'; $stC = ('ANTIGA, {0}' -f $idadeTxt) }
        # 7.8 — proposta (Proposta-painel-relatorio-v7.7.0.html): "Consulta às 14:05 · há 2 min · somente leitura";
        # a VALIDADE (rc4) continua na linha: "válida até HH:mm"; vencida, o estado vira ANTIGA (acima).
        # Sem espaço para tudo, a linha do título usa a forma média (sem "somente leitura").
        'Incompleta'       { $stM = ('Consulta às {0} · {1} · válida até {2} · INCOMPLETA' -f (& $fmtHora $ColetaUtc -SoHora), $idadeTxt, (& $fmtHora $validaAteUtc -SoHora)); $st = $stM; $stN = 'Atencao'; $stC = ('INCOMPLETA, {0}' -f $idadeTxt) }
        default            { $stM = ('Consulta às {0} · {1} · válida até {2}' -f (& $fmtHora $ColetaUtc -SoHora), $idadeTxt, (& $fmtHora $validaAteUtc -SoHora)); $st = ('{0} · somente leitura' -f $stM); $stN = 'Neutro'; $stC = $idadeTxt }
    }
    if ($Estado -notin @('Incompleta', 'Recente')) { $stM = $st }
    return [pscustomobject]@{ Status = $st; StatusMedio = $stM; StatusNivel = $stN; StatusCurto = $stC }
}

function Get-ItemPainelTpm {
    <#
      PURA (8.0.0, da Get-ModeloPainel): o item TPM — OK só para 'Conforme' com Conforme e Presente; o rótulo leva a
      versão ("TPM 2.0") quando conhecida; consulta que não se completou = SemDado (com " (sessão sem elevação)" em
      -SemElevacao); sem coleta = -SemDados/-SemDadosTexto.
    #>
    param($Tpm, [string]$SemDados = 'NaoConsultado', [string]$SemDadosTexto = '', [string]$SemElevacao = '')
    $t = $Tpm
    $iTpm = if (-not $t) { New-ItemPainel 'TPM' 'TPM' $SemDados $SemDadosTexto }
            elseif ($t.ConsultaRealizada -ne $true -or "$($t.Resultado)" -eq 'ConsultaFalhou') { New-ItemPainel 'TPM' 'TPM' 'SemDado' ("Não foi possível verificar$SemElevacao") }
            else {
                $v = if ($t.Versao) { ("$($t.Versao)" -split ',')[0].Trim() } else { $null }
                $rotTpm = if ($v) { 'TPM {0}' -f $v } else { 'TPM' }   # rc7 — proposta: "TPM 2.0 | Pronto para uso"
                switch ("$($t.Resultado)") {
                    'Conforme'                   { if ($t.Conforme -eq $true -and $t.Presente -eq $true) { New-ItemPainel 'TPM' $rotTpm 'Conforme' $(if ($v) { 'Pronto para uso' } else { 'Presente, pronto para uso' }) } else { New-ItemPainel 'TPM' 'TPM' 'SemDado' 'Estado indeterminado' } }
                    'Ausente'                    { New-ItemPainel 'TPM' 'TPM' 'Atencao' 'Ausente (não detectado pelo Windows)' }
                    'VersaoNaoConforme'          { New-ItemPainel 'TPM' 'TPM' 'Atencao' ('Versão {0} (o Windows 11 exige 2.0)' -f $v) }
                    'NaoPronto'                  { if ($t.Habilitado -eq $false) { New-ItemPainel 'TPM' 'TPM' 'Atencao' 'Presente, desativado' }
                                                   elseif ($t.Ativado -eq $false) { New-ItemPainel 'TPM' 'TPM' 'Atencao' 'Presente, não ativado' }
                                                   else { New-ItemPainel 'TPM' $rotTpm 'Atencao' $(if ($v) { 'Não pronto para uso' } else { 'Presente, não pronto para uso' }) } }
                    'PresenteVersaoDesconhecida' { New-ItemPainel 'TPM' 'TPM' 'Atencao' 'Presente, versão não identificada' }
                    default                      { New-ItemPainel 'TPM' 'TPM' 'SemDado' 'Estado indeterminado' }
                }
            }
    return $iTpm
}

function Get-ItemPainelSecureBoot {
    <#
      PURA (8.0.0, da Get-ModeloPainel): o item Secure Boot — OK só para 'Ativo' com consulta realizada e Ativo;
      desativado e firmware sem UEFI = Atencao; acesso negado e consulta que falhou = SemDado.
    #>
    param($SecureBoot, [string]$SemDados = 'NaoConsultado', [string]$SemDadosTexto = '', [string]$SemElevacao = '')
    $s = $SecureBoot
    $iSb = if (-not $s) { New-ItemPainel 'SecureBoot' 'Secure Boot' $SemDados $SemDadosTexto }
           else {
               switch ("$($s.Resultado)") {
                   'Ativo'         { if ($s.ConsultaRealizada -eq $true -and $s.Ativo -eq $true) { New-ItemPainel 'SecureBoot' 'Secure Boot' 'Conforme' 'Ativado' } else { New-ItemPainel 'SecureBoot' 'Secure Boot' 'SemDado' 'Estado indeterminado' } }
                   'Desativado'    { New-ItemPainel 'SecureBoot' 'Secure Boot' 'Atencao' 'Desativado' }
                   'NaoSuportado'  { New-ItemPainel 'SecureBoot' 'Secure Boot' 'Atencao' 'Não suportado (firmware sem UEFI)' }
                   'SemPrivilegio' { New-ItemPainel 'SecureBoot' 'Secure Boot' 'SemDado' 'Não foi possível verificar (acesso negado)' }
                   'ConsultaFalhou' { New-ItemPainel 'SecureBoot' 'Secure Boot' 'SemDado' ("Não foi possível verificar$SemElevacao") }
                   default         { New-ItemPainel 'SecureBoot' 'Secure Boot' 'SemDado' 'Estado indeterminado' }
               }
           }
    return $iSb
}

function Get-ItemPainelCertificados {
    <#
      PURA (8.0.0, da Get-ModeloPainel): o item Certificados UEFI (migração para a CA 2023) — OK só para 'Atualizado' com
      Conforme; pendências = Pendente; falha comprovada (firmware recusou, UEFICA2023Error) = Falha; firmware sem UEFI
      (-SemUefi) = "Não se aplica"; gerenciado por política aparece no texto.
    #>
    param($Certificados, [bool]$SemUefi = $false, [string]$SemDados = 'NaoConsultado', [string]$SemDadosTexto = '', [string]$SemElevacao = '')
    $c = $Certificados
    $iUefi = if (-not $c) { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' $SemDados $SemDadosTexto }
             elseif ($c.ConsultaRealizada -ne $true) { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'SemDado' ("Não foi possível verificar$SemElevacao") }
             else {
                 $e = $c.Estado
                 $pol = if ($e.GerenciadoPorPolitica -eq $true) { ' — gerenciado por política' } else { '' }
                 switch ("$($e.Resultado)") {
                     'Atualizado'            { if ($e.Conforme -eq $true) { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'Conforme' ('Atualizados (CA 2023){0}' -f $pol) } else { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'SemDado' 'Estado indeterminado' } }
                     'PendenteReinicio'      { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'Pendente' ('Aguardando reinício{0}' -f $pol) }
                     'EmAndamento'           { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'Pendente' ('Em andamento{0}' -f $pol) }
                     'NaoIniciado'           { if ($SemUefi) { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'Info' 'Não se aplica (firmware sem UEFI)' } else { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'Atencao' ('Migração 2023 não iniciada{0}' -f $pol) } }
                     'MigracaoIncompleta'    { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'Atencao' ('Migração 2023 incompleta{0}' -f $pol) }
                     'BloqueadoBitLocker'    { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'Atencao' 'Bloqueado pelo BitLocker (evento 1032)' }
                     'BloqueadoFirmware'     { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'Falha' ('Firmware recusou (evento {0})' -f $e.UltimoEvento) }
                     'KEKOEMAusente'         { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'Atencao' 'KEK do fabricante ausente (firmware OEM)' }
                     'BloqueadoPreRequisito' { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'Atencao' 'Pré-requisito de certificado ausente' }
                     'Erro'                  { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'Falha' ('Erro na atualização (UEFICA2023Error={0})' -f $e.Erro) }
                     default                 { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'SemDado' 'Estado indeterminado' }
                 }
             }
    return $iUefi
}

function Get-ItemPainelSolicitacaoUEFI {
    <#
      PURA (8.0.0, da Get-ModeloPainel): o item Certificados UEFI quando a opção 12 pediu a atualização DEPOIS da coleta
      — registrada (aguarda reinício ou não confirmada) = Pendente; interrompida = SemDado; confirmar pela opção 7.
    #>
    param($Solicitacao)
    $i = if ($Solicitacao.Registrada -eq $true) {
             if ("$($Solicitacao.Resultado)" -eq 'PendenteReinicio') { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'Pendente' 'Solicitado; aguarda reinício — confirme na 7' }
             else { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'Pendente' 'Solicitado; não confirmado — confirme na 7' }
         } else { New-ItemPainel 'CertificadosUEFI' 'Certificados UEFI' 'SemDado' 'Opção 12 interrompida; estado incerto — use 7' }
    return $i
}

function Get-ItensComplementaresPainel {
    <#
      PURA (8.0.0, da Get-ModeloPainel): os itens complementares — o disco do sistema (menos de 10% livre = Atencao;
      sem coleta, entra como os demais itens sem dado: "Disco do sistema") e a data e hora (Get-ItemPainelRelogio).
    #>
    param($Seguranca, [bool]$Tem = $false, [string[]]$Propriedades = @(), $Hora = $null, [string]$SemDados = 'NaoConsultado', [string]$SemDadosTexto = '')
    $comp = @()
    $d = if ($Propriedades -contains 'Disco') { $Seguranca.Disco } else { $null }
    if ($d) {
        $rot = 'Disco {0}' -f $d.Unidade
        $comp += if ($d.Erro) { New-ItemPainel 'Disco' $rot 'SemDado' 'Não foi possível verificar' $true }
                 elseif ($d.Percentual -lt 10) { New-ItemPainel 'Disco' $rot 'Atencao' ('{0} livres ({1}%) — pouco espaço' -f (Format-Bytes $d.Livre), $d.Percentual) $true }
                 else { New-ItemPainel 'Disco' $rot 'Info' ('{0} livres de {1} ({2}%)' -f (Format-Bytes $d.Livre), (Format-Bytes $d.Total), $d.Percentual) $true }
    }
    elseif (-not $Tem) { $comp += New-ItemPainel 'Disco' 'Disco do sistema' $SemDados $SemDadosTexto $true }
    $comp += Get-ItemPainelRelogio -Hora $Hora
    return $comp
}

function Get-ItemPainelRelogio {
    <#
      PURA (8.0.0, da Get-ModeloPainel): o item "Data e hora" — não sincronizado nesta execução, só simulado,
      sincronizado (com a hora e a fonte), não sincronizado (requer administrador) ou não confirmado. Não vem da coleta
      da opção 7: tem horário próprio e não envelhece.
    #>
    param($Hora = $null)
    $i = if (-not $Hora) { New-ItemPainel 'Relogio' 'Data e hora' 'NaoConsultado' 'Não sincronizado nesta execução' $true }
         elseif ($Hora.Simulado -eq $true) { New-ItemPainel 'Relogio' 'Data e hora' 'Info' 'Sincronização apenas simulada' $true }
         elseif ($Hora.Realizado -eq $true) {
             $hh = '?'; try { $dh = [datetime]::Parse("$($Hora.Fim)", [Globalization.CultureInfo]::InvariantCulture); $hh = '{0} de {1}' -f $dh.ToString('HH:mm'), $dh.ToString('dd/MM') } catch { <# hora em formato inesperado: mostra "?" #> }
             $fonte = ("$($Hora.FonteDepois)" -replace ',0x[0-9A-Fa-f]+$', '')
             New-ItemPainel 'Relogio' 'Data e hora' 'Conforme' ('Sincronizado às {0} ({1})' -f $hh, $fonte) $true
         }
         elseif ($Hora.Tentado -ne $true) { New-ItemPainel 'Relogio' 'Data e hora' 'Atencao' 'Não sincronizado (requer administrador)' $true }
         else { New-ItemPainel 'Relogio' 'Data e hora' 'Atencao' 'Sincronização não confirmada (ver log)' $true }
    return $i
}
