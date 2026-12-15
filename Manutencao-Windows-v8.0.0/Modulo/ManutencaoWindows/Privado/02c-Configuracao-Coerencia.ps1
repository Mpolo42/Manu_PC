# Manutenção Windows Unificada — módulo ManutencaoWindows
# 02c-Configuracao-Coerencia
# 7.9.1 — parte de 02-Configuracao da 7.9.0, dividido por responsabilidade (só MOVE
# definições: o texto de cada função é o da 7.9.0); carregado pelo
# ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é
# executado ao carregar.

# =============================================================================
#  SEÇÃO 2c — CONFIGURAÇÃO: COERÊNCIA COM O AMBIENTE E DEGRADAÇÃO SEGURA
# =============================================================================

function Test-ConfigCoerencia {
    <# Regras cruzadas, avaliadas depois da validação de tipos. #>
    param($Config, $Ambiente)
    $erros  = @()
    $avisos = @()

    # 7.3.4 — DestinoBackup e CriarBackupPerfil são LEGADAS (nenhuma regra faz backup): não geram mais
    # erro de coerência (até a 7.3.3, um destino inválido tornava a configuração inválida e travava as
    # operações destrutivas). O valor continua validado pelo TIPO na carga, como o de toda chave.
    # 7.2.1 — em modo Corporativo, caminho cujo significado depende do diretório
    # de trabalho é recusado: o RMM não garante qual working directory usará.
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo') {
        foreach ($par in @(
            @{ N = 'PastaLogs';     V = $Config.PastaLogs },
            @{ N = '-LogPath';      V = $LogPath },
            @{ N = '-ConfigPath';   V = $ConfigPath })) {
            if ($par.V -and -not (Test-CaminhoTotalmenteQualificado $par.V)) {
                $erros += "$($par.N) precisa ser um caminho totalmente qualificado em modo Corporativo. Recebido: '$($par.V)'."
            }
        }
    } else {
        foreach ($par in @(
            @{ N = 'PastaLogs';     V = $Config.PastaLogs })) {
            if ($par.V -and -not (Test-CaminhoTotalmenteQualificado $par.V)) {
                $avisos += "$($par.N) não é totalmente qualificado ('$($par.V)'): será resolvido a partir do diretório atual."
            }
        }
    }

    if ($Config.MarcarComoFonteConfiavel -and $Ambiente -and $Ambiente.PapelMaquina -lt 4) {
        $erros += "MarcarComoFonteConfiavel=true só é aceitável em controlador de domínio. Papel detectado: $($Ambiente.PapelMaquinaTexto)."
    }
    if ($Config.ConfigurarNTPEmDominio -and $Ambiente -and -not $Ambiente.PartOfDomain) {
        $avisos += 'ConfigurarNTPEmDominio=true não tem efeito: a máquina não pertence a um domínio.'
    }
    # 7.2.0 — nomes de navegador e raízes portáteis
    $chavesValidas = @(Get-CatalogoNavegadores | ForEach-Object { $_.Chave })
    $vistosNav = @()
    foreach ($n in @($Config.NavegadoresAdicionaisHabilitados)) {
        if (-not $n) { continue }
        if ($chavesValidas -notcontains $n) {
            $msg = "NavegadoresAdicionaisHabilitados: '$n' não existe no catálogo. Valores aceitos: $($chavesValidas -join ', ')."
            if ($Script:Estado.ModoEfetivo -eq 'Corporativo') { $erros += $msg }
            else { $avisos += ($msg + ' Item ignorado.') }
            continue
        }
        if ($vistosNav -contains $n) {
            $msg = "NavegadoresAdicionaisHabilitados: '$n' duplicado."
            if ($Script:Estado.ModoEfetivo -eq 'Corporativo') { $erros += $msg } else { $avisos += ($msg + ' Duplicata ignorada.') }
            continue
        }
        $vistosNav += $n
    }
    if ($Script:Estado.ModoEfetivo -ne 'Corporativo') { $Config.NavegadoresAdicionaisHabilitados = @($vistosNav) }

    # item 14 — deixar explícito que habilitar TorBrowser não basta.
    if ((@($Config.NavegadoresAdicionaisHabilitados) -contains 'TorBrowser') -and
        (@($Config.RaizesNavegadoresPortateis).Count -eq 0) -and
        (@($Config.NavegadoresPortateisConfigurados).Count -eq 0)) {
        $avisos += "TorBrowser está habilitado, mas nenhuma raiz portátil foi configurada: ele NÃO será procurado nem limpo. A raiz explícita (NavegadoresPortateisConfigurados ou RaizesNavegadoresPortateis) é a verdadeira trava de ativação."
    }

    $vistosRaiz = @()
    foreach ($r in @($Config.RaizesNavegadoresPortateis)) {
        if (-not $r) { continue }
        $rn = Get-CaminhoNormalizado $r
        $problema = $null
        if (-not $rn) { $problema = "caminho inválido '$r'" }
        elseif ($rn.Length -le 3) { $problema = "'$rn' é raiz de volume" }
        elseif ($vistosRaiz -contains $rn) { $problema = "'$rn' duplicado" }
        elseif ($Script:PastasPessoais -icontains (Split-Path $rn -Leaf)) { $problema = "'$rn' é pasta pessoal genérica" }
        if ($problema) {
            $msg = "RaizesNavegadoresPortateis: $problema."
            if ($Script:Estado.ModoEfetivo -eq 'Corporativo') { $erros += $msg } else { $avisos += ($msg + ' Item ignorado.') }
            continue
        }
        $vistosRaiz += $rn
    }
    if ($Script:Estado.ModoEfetivo -ne 'Corporativo') { $Config.RaizesNavegadoresPortateis = @($vistosRaiz) }
    if ($vistosRaiz.Count -gt 0) { $avisos += "Navegadores portáteis habilitados por raiz explícita: $($vistosRaiz.Count) caminho(s)." }

    if ($Config.LimparPrefetch) {
        $avisos += 'LimparPrefetch=true (o padrão é false desde a 7.4.0): o Windows recria esse cache automaticamente; a primeira abertura de cada aplicativo pode ficar temporariamente mais lenta.'
    }
    if ($Config.ExigirAssinaturaValida) {
        $avisos += 'ExigirAssinaturaValida=true: execução exigirá assinatura Authenticode válida (código 9 se ausente/ inválida).'
    }

    if ($Config.LimparDadosPessoaisFirefox) {
        $avisos += 'ATENÇÃO: LimparDadosPessoaisFirefox=true remove cookies.sqlite e places.sqlite (HISTÓRICO e FAVORITOS do Firefox).'
    }
    if ($Config.ForcarEncerramentoProcessos) {
        $avisos += 'ATENÇÃO: ForcarEncerramentoProcessos=true (só a Local >180 dias, SEM backup: o que estiver aberto se perde). Ainda exige confirmação digitada e nunca atua em modo Corporativo.'
    }
    if ($Config.PermitirAtualizacaoCertificadosUEFI) {
        $avisos += 'PermitirAtualizacaoCertificadosUEFI=true: a atualização dos certificados UEFI pode ser solicitada pela opção/tarefa explícita (nunca reinicia a máquina).'
    }
    # 7.3.4 — políticas de perfis SEM TRAVAS e SEM BACKUP: as chaves de permissão, de consentimento e de
    # backup são LEGADAS (o aviso de cada uma, quando presente no arquivo, vem de Get-AvisosFormatoConfig).
    # Nenhuma combinação delas bloqueia ou libera mais nada, então não há aviso de coerência entre elas.
    if (@($Config.SidsProtegidosAdicionais).Count) {
        $avisos += ('SidsProtegidosAdicionais: {0} SID(s) protegidos além dos grupos privilegiados internos.' -f @($Config.SidsProtegidosAdicionais).Count)
    }
    if ($Config.AtestarRecuperacaoBitLockerExterna) {
        $avisos += 'AtestarRecuperacaoBitLockerExterna=true: o administrador declara que as senhas de recuperação do BitLocker estão custodiadas fora das máquinas.'
    }
    return [pscustomobject]@{ Erros = $erros; Avisos = $avisos }
}

function Disable-OperacoesDestrutivas {
    <#
      Usado quando a configuração é degradada: zera toda flag destrutiva.
      7.3.4 — as chaves de exclusão da lista são LEGADAS (zerá-las não muda
      nada); o que BLOQUEIA a exclusão de perfis numa configuração degradada é
      DestrutivoBloqueado=$true ([DESTRUTIVO] em Get-AutorizacaoRegra,
      Assert-OperationAllowed e na revalidação de cada alvo).
    #>
    param($Config, [string]$Motivo)
    foreach ($k in $Script:Schema.Keys) {
        if ($Script:Schema[$k].Destrutiva -and $Config[$k] -ne $Script:Schema[$k].Padrao) {
            $Config[$k] = $Script:Schema[$k].Padrao
        }
    }
    foreach ($k in @('ExcluirContasLocais', 'PermitirRemoverPerfilDominio', 'PermitirRemoverPerfilEntraID',
                     'LimparDadosPessoaisFirefox', 'ForcarEncerramentoProcessos', 'MarcarComoFonteConfiavel',
                     'ExcluirInativos365SemBackup', 'PermitirAtualizacaoCertificadosUEFI', 'ReconfigurarPeersNTP',
                     'AtestarRecuperacaoBitLockerExterna', 'PermitirRemoverPerfisInativosAD',
                     # 7.5 — PerfisInativosADSemBackup é LEGADA (volta ao padrão no laço acima):
                     # false forçado aqui criaria um conflito [MIGRACAO] sem sentido
                     'PermitirPoliticaLocal180', 'PermitirPoliticaAD9Meses', 'PermitirPoliticaLocal365', 'PermitirRemoverContaLocal',
                     'PermitirSelecaoSemBackup')) {   # 7.9
        $Config[$k] = $false
    }
    $Script:Estado.DestrutivoBloqueado = $true
    $Script:Estado.ConfigDegradada = $true
    return $Config
}
