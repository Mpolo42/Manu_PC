# Manutenção Windows Unificada — módulo ManutencaoWindows
# 14f-Tela-Configuracoes
# 7.9.1 — parte de 14-Interfaces da 7.9.0, dividido por responsabilidade (só MOVE
# definições: o texto de cada função é o da 7.9.0); carregado pelo
# ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é
# executado ao carregar.

# =============================================================================
#  SEÇÃO 14f — TELA DE CONFIGURAÇÕES (opção 8: alterações da sessão com confirmação)
# =============================================================================

function Show-Configuracoes {
    <#
      Só expõe o que o código realmente implementa (paridade com o esquema).
      7.5 — o período da Local >180 dias é FIXO (item 1 só informa); as três
      regras de perfis e a remoção de conta local podem ser ligadas NESTA
      sessão com confirmação digitada (VersaoConfig=1 continua bloqueando por
      [MIGRACAO]); o item 11 define o DESTINO do backup verificado da Local
      >180 dias; o item 13 escolhe o tema de cores (nunca altera o terminal).
      7.9 — item 18: consentimento da SELEÇÃO SEM BACKUP nesta sessão
      (PermitirSelecaoSemBackup + VersaoRegraSelecaoSemBackup = versão atual),
      com o critério exato na tela e confirmação digitando SEM BACKUP.
      7.10 — item 19: relatório final do encerramento (JSON e/ou HTML) nesta
      sessão, com o destino (pasta do log). -RelatorioJson/-RelatorioHtml e o
      modo Corporativo (JSON) continuam valendo e não são desligados aqui. O
      HTML é só gravado: o navegador não é aberto.
      7.11 — fim da entrada (EOF) no menu ou em qualquer pergunta interna
      CANCELA sem alterar nada (Read-OpcaoOperador); antes, (Read-Host).Trim()
      lançava "método em valor nulo".
    #>
    $liga = { param([string]$Chave, [string]$Aviso, [string]$Rotulo)
        if ($Script:Estado.DestrutivoBloqueado) { Write-Host '   Indisponível (config degradada).' -ForegroundColor Red; Start-Sleep -Seconds 2; return }
        if (-not $Script:Config[$Chave]) {
            Write-Host ('   {0}' -f $Aviso) -ForegroundColor Yellow
            if ((Read-Host '   Digite SIM para ligar nesta sessão') -ceq 'SIM') { $Script:Config[$Chave] = $true; Write-Log ('{0} LIGADA pelo operador (somente nesta sessão).' -f $Rotulo) 'AVISO' }
        } else { $Script:Config[$Chave] = $false; Write-Log ('{0} desligada.' -f $Rotulo) 'OK' }
    }
    $sn = { param($v) if ($v) { 'LIGADA' } else { 'desligada' } }
    while ($true) {
        Show-Cabecalho
        Write-Host '   CONFIGURAÇÕES DA SESSÃO' -ForegroundColor Cyan
        Write-Host ''
        Write-Host ("    1. Local >180 dias: período ..............: FIXO em 180 dias{0}" -f $(if ([int]$Script:Config.DiasInatividade -ne 180) { " (DiasInatividade legado = $($Script:Config.DiasInatividade): regra BLOQUEADA)" } else { '' }))
        Write-Host ("    2. Windows\Temp / Prefetch / User Temp ..: {0} / {1} / {2}" -f $Script:Config.LimparWindowsTemp, $Script:Config.LimparPrefetch, $Script:Config.LimparUserTemp)
        Write-Host ("    3. Chrome / Edge / Firefox ..............: {0} / {1} / {2}" -f $Script:Config.LimparChrome, $Script:Config.LimparEdge, $Script:Config.LimparFirefox)
        Write-Host ("    4. Ignorar navegadores em uso ...........: {0}" -f $Script:Config.IgnorarNavegadoresEmUso)
        Write-Host ("   4b. Outros navegadores (catálogo) ........: {0} [{1}]" -f $Script:Config.LimparOutrosNavegadores, (@($Script:Config.NavegadoresAdicionaisHabilitados) -join ', '))
        Write-Host ("    5. Idade mínima do arquivo (horas) ......: {0}" -f $Script:Config.IdadeMinimaArquivoHoras)
        Write-Host ("    6. Modo simulação .......................: {0}" -f $Script:Estado.Simulacao)
        Write-Host ("   13. Cores da tela ........................: {0}{1}" -f $Script:Config.TemaCores, $(if ($Script:Estado.TemaCores) { ' (efetivo: {0})' -f $Script:Estado.TemaCores.Efetivo } else { '' }))
        $rf = Get-ModeloRelatorioFinalAtual
        Write-Host ("   19. Relatório final ao sair (JSON / HTML) : {0} / {1}{2}" -f $(if ($rf.Json) { 'LIGADO' } else { 'desligado' }), $(if ($rf.Html) { 'LIGADO' } else { 'desligado' }), $(if ($rf.Pasta) { ' — destino ' + $rf.Pasta } else { '' }))
        Write-Host ''
        Write-Host '   AVANÇADO (destrutivo)' -ForegroundColor Yellow
        Write-Host ("    7. TRAVA GLOBAL — exclusão de perfis ....: {0}" -f $(if ($Script:Config.ExcluirContasLocais) { 'DESTRAVADA' } else { 'BLOQUEADA (recomendado)' }))
        Write-Host ("    8. Permitir remover perfil de domínio ...: {0}" -f $Script:Config.PermitirRemoverPerfilDominio)
        Write-Host ("    9. Permitir remover perfil Entra ID .....: {0} (papéis do Entra não verificáveis: perfis Entra ficam preservados)" -f $Script:Config.PermitirRemoverPerfilEntraID)
        Write-Host ("   10. Encerramento forçado (Local >180) ....: {0}" -f $Script:Config.ForcarEncerramentoProcessos)
        Write-Host ("   11. Destino do backup (Local >180 dias) ..: {0}" -f $(if ($Script:Config.DestinoBackup) { $Script:Config.DestinoBackup } else { 'NÃO CONFIGURADO (a regra fica bloqueada)' }))
        Write-Host ("   12. Dados pessoais do Firefox ............: {0}" -f $(if ($Script:Config.LimparDadosPessoaisFirefox) { 'SIM — cookies + histórico/favoritos' } else { 'NÃO (recomendado)' }))
        Write-Host ("   14. Política Local >180 dias (com backup) : {0}" -f (& $sn $Script:Config.PermitirPoliticaLocal180))
        Write-Host ("   15. Política AD >9 meses (SEM BACKUP) ....: {0}" -f (& $sn $Script:Config.PermitirPoliticaAD9Meses))
        Write-Host ("   16. Política Local >365 dias (SEM BACKUP) : {0}" -f (& $sn $Script:Config.PermitirPoliticaLocal365))
        Write-Host ("   17. Remover CONTA local junto do perfil ..: {0}" -f $Script:Config.PermitirRemoverContaLocal)
        Write-Host ("   18. Seleção sem backup (opções 5 e 13) ...: {0}{1}" -f (& $sn $Script:Config.PermitirSelecaoSemBackup), $(if ($Script:Config.PermitirSelecaoSemBackup -and [int]$Script:Config.VersaoRegraSelecaoSemBackup -ne $Script:VersaoRegraSelecaoSemBackup) { ' — consentimento de OUTRA versão da regra: BLOQUEADA' } else { '' }))
        Write-Host ''
        Write-Host '   SOMENTE LEITURA (altere no Config\config.json)'
        Write-Host ("        Formato da configuração (VersaoConfig) ..: {0}{1}" -f $Script:Config.VersaoConfig, $(if ([int]$Script:Config.VersaoConfig -lt 2) { ' — ANTERIOR à 7.5: exclusões BLOQUEADAS até migrar' } else { '' }))
        Write-Host ("        SIDs protegidos adicionais ...............: {0}" -f @($Script:Config.SidsProtegidosAdicionais).Count)
        Write-Host ("        Exigir conta AD desabilitada (AD >9 meses): {0}" -f $Script:Config.ExigirContaADDesabilitada)
        Write-Host ("        Consulta AD: tempo-limite / DCs / teto ....: {0} s / {1} / {2} min" -f $Script:Config.TimeoutConsultaADSegundos, $Script:Config.MaxControladoresConsultaAD, $Script:Config.TempoMaximoAvaliacaoADMinutos)
        Write-Host ("        Atualização de certificados UEFI .........: {0}" -f $Script:Config.PermitirAtualizacaoCertificadosUEFI)
        Write-Host ("        Atestação de recuperação BitLocker .......: {0}" -f $Script:Config.AtestarRecuperacaoBitLockerExterna)
        Write-Host ("        Desvio máx. do relógio / validade ........: {0} s / {1} min" -f $Script:Config.LimiteDesvioRelogioSegundos, $Script:Config.ValidadeEvidenciaTemporalMinutos)
        Write-Host ''
        Write-Host '    0. Voltar'
        Write-Host ''
        Write-Host '   Administradores e contas privilegiadas NUNCA são elegíveis — não há configuração que altere isso.'
        Write-Host '   Alterações valem só para esta sessão; para persistir, edite Config\config.json.'
        Write-Host ''

        if ($Script:Estado.DestrutivoBloqueado) {
            Write-Host '   Opções destrutivas indisponíveis: configuração degradada nesta execução.' -ForegroundColor Yellow
        }

        $opc = Read-OpcaoOperador '   Opção'
        if ($null -eq $opc) { Write-Log 'Configurações: fim da entrada do operador (EOF) — nada alterado.' 'AVISO'; return }   # 7.11
        switch ($opc) {
            '1' {
                Write-Host '   A Local >180 dias tem período FIXO (7.5): o nome da regra é o período. Não há valor a alterar.' -ForegroundColor Yellow
                Start-Sleep -Seconds 2
            }
            '2' {
                Write-Host '   [1] Windows\Temp  [2] Prefetch  [3] Temporários de perfis'
                $alt = Read-OpcaoOperador '   Alternar qual?'
                if ($null -ne $alt) {   # 7.11 — fim da entrada: nada alterado nem recalculado
                    switch ($alt) {
                        '1' { $Script:Config.LimparWindowsTemp = -not $Script:Config.LimparWindowsTemp }
                        '2' { $Script:Config.LimparPrefetch    = -not $Script:Config.LimparPrefetch }
                        '3' { $Script:Config.LimparUserTemp    = -not $Script:Config.LimparUserTemp }
                    }
                    Initialize-RaizesTemporarias -Config $Script:Config
                }
            }
            '3' {
                Write-Host '   [1] Chrome  [2] Edge  [3] Firefox'
                $alt = Read-OpcaoOperador '   Alternar qual?'
                if ($null -ne $alt) {   # 7.11 — fim da entrada: nada alterado nem recalculado
                    switch ($alt) {
                        '1' { $Script:Config.LimparChrome  = -not $Script:Config.LimparChrome }
                        '2' { $Script:Config.LimparEdge    = -not $Script:Config.LimparEdge }
                        '3' { $Script:Config.LimparFirefox = -not $Script:Config.LimparFirefox }
                    }
                    Initialize-RaizesTemporarias -Config $Script:Config
                }
            }
            '4' { $Script:Config.IgnorarNavegadoresEmUso = -not $Script:Config.IgnorarNavegadoresEmUso }
            '4b' { $Script:Config.LimparOutrosNavegadores = -not $Script:Config.LimparOutrosNavegadores
                   Write-Log ('LimparOutrosNavegadores: {0}' -f $Script:Config.LimparOutrosNavegadores) 'INFO'
                   # Alterou o conjunto de alvos => a lista branca precisa ser refeita.
                   Initialize-RaizesTemporarias -Config $Script:Config }
            '5' {
                $v = Read-OpcaoOperador '   Horas (0 = remover qualquer temporário; máx. 8760)'
                if ($null -ne $v) {   # 7.11 — fim da entrada: nada alterado
                    $n = ConvertTo-InteiroNaFaixa -Texto $v -Min $Script:Schema.IdadeMinimaArquivoHoras.Min -Max $Script:Schema.IdadeMinimaArquivoHoras.Max
                    if ($null -ne $n) { $Script:Config.IdadeMinimaArquivoHoras = $n }
                    else { Write-Host '   Valor inválido.' -ForegroundColor Red; Start-Sleep -Seconds 2 }
                }
            }
            '6' { $Script:Estado.Simulacao = -not $Script:Estado.Simulacao; Write-Log ('Modo simulação: {0}' -f $Script:Estado.Simulacao) 'INFO' }
            '13' {
                Write-Host '   [1] Auto (valida a paleta do console)  [2] Claro  [3] Escuro  [4] Sem cores'
                $novo = switch ("$(Read-OpcaoOperador '   Tema')") { '1' { 'Auto' } '2' { 'Claro' } '3' { 'Escuro' } '4' { 'SemCores' } default { $null } }
                if ($novo) { $Script:Config.TemaCores = $novo; try { Initialize-TemaCores } catch { $Script:Estado.TemaCores = $null }; Write-Log ('Tema de cores: {0} (sessão; o terminal não é alterado).' -f $novo) 'INFO' }
            }
            '7' {
                if ($Script:Estado.DestrutivoBloqueado) { Write-Host '   Indisponível (config degradada).' -ForegroundColor Red; Start-Sleep -Seconds 2; continue }
                if (-not $Script:Config.ExcluirContasLocais) {
                    Write-Host ''
                    Write-Host '   Isto DESTRAVA a exclusão de perfis nesta sessão.' -ForegroundColor Red
                    Write-Host '   Continuam valendo: proteção de administradores, contas internas, sessões,' -ForegroundColor Yellow
                    Write-Host '   perfis carregados, revalidação imediata e confirmação digitando EXCLUIR <n>.' -ForegroundColor Yellow
                    if ((Read-Host '   Digite DESTRAVAR para confirmar') -ceq 'DESTRAVAR') {
                        $Script:Config.ExcluirContasLocais = $true
                        Write-Log 'TRAVA GLOBAL DESTRAVADA pelo operador (somente nesta sessão).' 'AVISO'
                    }
                } else { $Script:Config.ExcluirContasLocais = $false; Write-Log 'Trava global reativada.' 'OK' }
            }
            '8' {
                if ($Script:Estado.DestrutivoBloqueado) { continue }
                if (-not $Script:Config.PermitirRemoverPerfilDominio) {
                    Write-Host '   Remove apenas o PERFIL LOCAL; a conta no Active Directory não é tocada.' -ForegroundColor Yellow
                    if ((Read-Host '   Digite SIM para permitir') -ceq 'SIM') { $Script:Config.PermitirRemoverPerfilDominio = $true; Write-Log 'PermitirRemoverPerfilDominio habilitado (sessão).' 'AVISO' }
                } else { $Script:Config.PermitirRemoverPerfilDominio = $false }
            }
            '9' {
                if ($Script:Estado.DestrutivoBloqueado) { continue }
                if (-not $Script:Config.PermitirRemoverPerfilEntraID) {
                    Write-Host '   Remove apenas o PERFIL LOCAL; a identidade no Entra ID não é tocada.' -ForegroundColor Yellow
                    Write-Host '   Atenção: papéis do Entra não são verificáveis localmente — perfis Entra continuam preservados.' -ForegroundColor Yellow
                    if ((Read-Host '   Digite SIM para permitir') -ceq 'SIM') { $Script:Config.PermitirRemoverPerfilEntraID = $true; Write-Log 'PermitirRemoverPerfilEntraID habilitado (sessão).' 'AVISO' }
                } else { $Script:Config.PermitirRemoverPerfilEntraID = $false }
            }
            '10' {
                if ($Script:Estado.DestrutivoBloqueado) { continue }
                if (-not $Script:Config.ForcarEncerramentoProcessos) {
                    Write-Host '   Só na Local >180 dias, com operador: cada encerramento exige digitar ENCERRAR. As regras sem backup nunca encerram.' -ForegroundColor Red
                    if ((Read-Host '   Digite SIM para habilitar') -ceq 'SIM') { $Script:Config.ForcarEncerramentoProcessos = $true; Write-Log 'ForcarEncerramentoProcessos habilitado (sessão).' 'AVISO' }
                } else { $Script:Config.ForcarEncerramentoProcessos = $false }
            }
            '11' {
                $d = "$(Read-OpcaoOperador '   Pasta de destino do backup verificado (ENTER mantém; "-" limpa)')"   # 7.11 — fim da entrada = ENTER (mantém)
                if ($d -eq '-') { $Script:Config.DestinoBackup = ''; Write-Log 'Destino do backup removido: a Local >180 dias fica bloqueada.' 'INFO' }
                elseif ($d) {
                    if (Test-CaminhoSintaxeValida $d) { $Script:Config.DestinoBackup = $d; Write-Log "Destino do backup (Local >180 dias): $d" 'INFO' }
                    else { Write-Host '   Caminho inválido.' -ForegroundColor Red; Start-Sleep -Seconds 2 }
                }
            }
            '12' {
                if ($Script:Estado.DestrutivoBloqueado) { continue }
                if (-not $Script:Config.LimparDadosPessoaisFirefox) {
                    Write-Host ''
                    Write-Host '   ATENÇÃO: remove cookies.sqlite e places.sqlite do Firefox.' -ForegroundColor Red
                    Write-Host '   places.sqlite contém o HISTÓRICO e os FAVORITOS do usuário.' -ForegroundColor Red
                    if ((Read-Host '   Digite SIM para ativar') -ceq 'SIM') { $Script:Config.LimparDadosPessoaisFirefox = $true; Write-Log 'Operador autorizou a remoção de dados pessoais do Firefox.' 'AVISO' }
                } else { $Script:Config.LimparDadosPessoaisFirefox = $false }
            }
            '14' { & $liga 'PermitirPoliticaLocal180' 'Remove perfis com uso local há mais de 180 dias, SEMPRE com backup verificado (exige destino no item 11).' 'Política Local >180 dias' }
            '15' { & $liga 'PermitirPoliticaAD9Meses' 'Remove SEM BACKUP o perfil local de contas de domínio sem logon no AD há mais de 9 meses (independente do uso local). A conta no AD é preservada.' 'Política AD >9 meses' }
            '16' { & $liga 'PermitirPoliticaLocal365' 'Remove SEM BACKUP perfis (e contas locais sem perfil) com uso local há mais de 365 dias.' 'Política Local >365 dias' }
            '17' { & $liga 'PermitirRemoverContaLocal' 'Para identidades LOCAIS a exclusão remove a CONTA e o perfil (as duas ações aparecem no plano).' 'Remoção de conta local' }
            '18' {
                if ($Script:Estado.DestrutivoBloqueado) { Write-Host '   Indisponível (config degradada).' -ForegroundColor Red; Start-Sleep -Seconds 2; continue }
                if ($Script:Config.PermitirSelecaoSemBackup -and [int]$Script:Config.VersaoRegraSelecaoSemBackup -eq $Script:VersaoRegraSelecaoSemBackup) {
                    $Script:Config.PermitirSelecaoSemBackup = $false; Write-Log 'Seleção sem backup desligada.' 'OK'; continue
                }
                Write-Host ''
                Write-Host ('   Seleção sem backup, regra versão {0}: perfis com uso local há {1} dias ou mais, OU há {2} dias ou mais' -f $Script:VersaoRegraSelecaoSemBackup, $Script:DiasSelecaoSemBackupLocal, $Script:DiasSelecaoSemBackupForaAD) -ForegroundColor Yellow
                Write-Host '   com a conta comprovadamente FORA do AD. Remove SÓ o perfil local, SEM BACKUP; nenhuma conta é removida.' -ForegroundColor Yellow
                Write-Host '   Continuam valendo: trava global (item 7), domínio (item 8), proteções, revalidação e EXCLUIR <n>.' -ForegroundColor Yellow
                if ((Read-Host '   Digite SEM BACKUP para ligar nesta sessão') -ceq 'SEM BACKUP') {
                    $Script:Config.PermitirSelecaoSemBackup = $true; $Script:Config.VersaoRegraSelecaoSemBackup = $Script:VersaoRegraSelecaoSemBackup
                    Write-Log ('Seleção sem backup LIGADA pelo operador (regra v{0}; somente nesta sessão).' -f $Script:VersaoRegraSelecaoSemBackup) 'AVISO'
                }
            }
            '19' {
                # 7.10 — liga/desliga NESTA sessão; a linha de comando e o modo Corporativo prevalecem (nunca são desligados aqui)
                Write-Host '   [1] JSON (dados para RMM/auditoria)  [2] HTML (página local autocontida; o navegador não é aberto)'
                $esc = "$(Read-OpcaoOperador '   Alternar qual?')"
                $chave = switch ($esc) { '1' { 'GerarRelatorioJson' } '2' { 'GerarRelatorioHtml' } default { $null } }
                if ($chave) {
                    $Script:Config[$chave] = -not [bool]$Script:Config[$chave]
                    Write-Log ('{0}: {1} (somente nesta sessão).' -f $chave, $(if ($Script:Config[$chave]) { 'ligado' } else { 'desligado' })) 'INFO'
                    $rf = Get-ModeloRelatorioFinalAtual
                    if (($chave -eq 'GerarRelatorioJson' -and -not $Script:Config[$chave] -and $rf.Json) -or ($chave -eq 'GerarRelatorioHtml' -and -not $Script:Config[$chave] -and $rf.Html)) {
                        Write-Host ('   Continua ligado por: {0}.' -f (@($rf.Origem) -join ', ')) -ForegroundColor Yellow; Start-Sleep -Seconds 2
                    }
                }
            }
            '0' { return }
            default { }
        }
    }
}
