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

    if ($Config.CriarBackupPerfil -and [string]::IsNullOrWhiteSpace($Config.DestinoBackup)) {
        $erros += 'CriarBackupPerfil=true exige DestinoBackup preenchido.'
    }
    # 7.2.1 — em modo Corporativo, caminho cujo significado depende do diretório
    # de trabalho é recusado: o RMM não garante qual working directory usará.
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo') {
        foreach ($par in @(
            @{ N = 'DestinoBackup'; V = $Config.DestinoBackup },
            @{ N = 'PastaLogs';     V = $Config.PastaLogs },
            @{ N = '-LogPath';      V = $LogPath },
            @{ N = '-ConfigPath';   V = $ConfigPath })) {
            if ($par.V -and -not (Test-CaminhoTotalmenteQualificado $par.V)) {
                $erros += "$($par.N) precisa ser um caminho totalmente qualificado em modo Corporativo. Recebido: '$($par.V)'."
            }
        }
    } else {
        foreach ($par in @(
            @{ N = 'DestinoBackup'; V = $Config.DestinoBackup },
            @{ N = 'PastaLogs';     V = $Config.PastaLogs })) {
            if ($par.V -and -not (Test-CaminhoTotalmenteQualificado $par.V)) {
                $avisos += "$($par.N) não é totalmente qualificado ('$($par.V)'): será resolvido a partir do diretório atual."
            }
        }
    }

    if ($Config.DestinoBackup) {
        $d = try { [IO.Path]::GetFullPath($Config.DestinoBackup).TrimEnd('\') } catch { $null }
        if (-not $d) { $erros += "DestinoBackup não é um caminho absoluto válido: '$($Config.DestinoBackup)'." }
        elseif ($d -ieq $Script:RaizPerfis.TrimEnd('\')) { $erros += 'DestinoBackup não pode ser a raiz de perfis (C:\Users).' }
        elseif ($d.Length -le 3) { $erros += 'DestinoBackup não pode ser a raiz de um volume.' }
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
    if ($Config.ExcluirContasLocais) {
        $avisos += 'ATENÇÃO: ExcluirContasLocais=true destrava a exclusão de perfis locais. Todas as demais proteções continuam ativas.'
    }
    if ($Config.ForcarEncerramentoProcessos) {
        $avisos += 'ATENÇÃO: ForcarEncerramentoProcessos=true. Ainda exige confirmação digitada e nunca atua em modo Corporativo.'
    }
    if ($Config.PermitirAtualizacaoCertificadosUEFI) {
        $avisos += 'PermitirAtualizacaoCertificadosUEFI=true: a atualização dos certificados UEFI pode ser solicitada pela opção/tarefa explícita (nunca reinicia a máquina).'
    }
    # 7.5 — políticas de perfis: cada regra tem autorização PRÓPRIA, cumulativa
    # com a trava global e com as permissões por tipo de identidade. O backup
    # é da REGRA (Local180 sempre; AD9Meses e Local365 nunca).
    $regrasLigadas = @()
    if ($Config.PermitirPoliticaLocal180) { $regrasLigadas += 'Local >180 dias (backup obrigatório)' }
    if ($Config.PermitirPoliticaAD9Meses) { $regrasLigadas += 'AD >9 meses (SEM BACKUP)' }
    if ($Config.PermitirPoliticaLocal365) { $regrasLigadas += 'Local >365 dias (SEM BACKUP)' }
    if ($Config.PermitirSelecaoSemBackup) { $regrasLigadas += 'Seleção SEM BACKUP (364 dias ou mais, ou 270 dias ou mais fora do AD)' }
    if ($regrasLigadas.Count) {
        if (-not $Config.ExcluirContasLocais) { $avisos += ('Políticas ligadas ({0}) NÃO têm efeito enquanto a trava global ExcluirContasLocais=false: só a avaliação funciona.' -f ($regrasLigadas -join '; ')) }
        else { $avisos += ('ATENÇÃO: exclusão de perfis HABILITADA para: {0} — somente por opção/tarefa explícita, com plano, confirmação e revalidação por alvo; a manutenção completa nunca exclui.' -f ($regrasLigadas -join '; ')) }
    }
    if ($Config.PermitirPoliticaLocal180 -and [string]::IsNullOrWhiteSpace($Config.DestinoBackup)) {
        $avisos += 'PermitirPoliticaLocal180=true sem DestinoBackup: a Local >180 dias fica BLOQUEADA [BACKUP] — ela SEMPRE exige backup verificado.'
    }
    if ($Config.PermitirPoliticaAD9Meses -and -not $Config.PermitirRemoverPerfilDominio) {
        $avisos += 'PermitirPoliticaAD9Meses=true sem PermitirRemoverPerfilDominio=true: nenhum perfil de domínio será removido.'
    }
    if ($Config.PermitirPoliticaAD9Meses -and $Config.PerfisInativosADSemBackup -eq $false) {
        $avisos += 'CONFLITO: PerfisInativosADSemBackup=false (legada) pedia backup na política AD, mas a AD >9 meses remove SEM backup: a regra fica BLOQUEADA [MIGRACAO] até a chave legada ser removida.'
    }
    if ([int]$Config.DiasInatividade -ne 180) {
        $avisos += ('DiasInatividade={0}: a Local >180 dias tem período FIXO; ela fica BLOQUEADA [MIGRACAO] até a chave ser removida ou voltar a 180 (os demais fluxos não usam o valor).' -f $Config.DiasInatividade)
    }
    if ($Config.PermitirSelecaoSemBackup -and [int]$Config.VersaoRegraSelecaoSemBackup -ne $Script:VersaoRegraSelecaoSemBackup) {
        $avisos += ('PermitirSelecaoSemBackup=true com VersaoRegraSelecaoSemBackup={0}: o consentimento não é da versão atual da regra ({1}: 364 dias ou mais, ou 270 dias ou mais fora do AD comprovado) — a seleção fica BLOQUEADA [CONSENTIMENTO] até a revisão.' -f [int]$Config.VersaoRegraSelecaoSemBackup, $Script:VersaoRegraSelecaoSemBackup)
    }
    if ($Config.PermitirRemoverContaLocal) {
        $avisos += 'ATENÇÃO: PermitirRemoverContaLocal=true — para identidades LOCAIS a exclusão remove a CONTA e o perfil (as duas ações aparecem no plano).'
    }
    if ($Config.PermitirRemoverPerfilEntraID) {
        $avisos += 'PermitirRemoverPerfilEntraID=true não basta: papéis do Microsoft Entra não são verificáveis localmente, então perfis Entra ID ficam sempre preservados [ENTRA_PRIVILEGIO_INDET].'
    }
    if (@($Config.SidsProtegidosAdicionais).Count) {
        $avisos += ('SidsProtegidosAdicionais: {0} SID(s) protegidos além dos grupos privilegiados internos.' -f @($Config.SidsProtegidosAdicionais).Count)
    }
    if ($Config.AtestarRecuperacaoBitLockerExterna) {
        $avisos += 'AtestarRecuperacaoBitLockerExterna=true: o administrador declara que as senhas de recuperação do BitLocker estão custodiadas fora das máquinas.'
    }
    return [pscustomobject]@{ Erros = $erros; Avisos = $avisos }
}

function Disable-OperacoesDestrutivas {
    <# Usado quando a configuração é degradada: zera toda flag destrutiva. #>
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
