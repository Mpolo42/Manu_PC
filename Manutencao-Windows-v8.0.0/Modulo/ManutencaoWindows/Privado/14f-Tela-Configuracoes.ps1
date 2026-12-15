# Manutenção Windows Unificada — módulo ManutencaoWindows
# 14f-Tela-Configuracoes
# 7.9.1 — parte de 14-Interfaces da 7.9.0, dividido por responsabilidade (só MOVE
# definições: o texto de cada função é o da 7.9.0); carregado pelo
# ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é
# executado ao carregar.

# =============================================================================
#  SEÇÃO 14f — TELA DE CONFIGURAÇÕES (opção 10: alterações da sessão com confirmação)
# =============================================================================

function Get-ModeloConfiguracoesAtual {
    <#
      7.3.2 — Config/Estado da sessão -> modelo da tela de Configurações (lê só
      $Script:Config, $Script:Estado e o modelo do relatório final; não consulta o
      Windows). Os textos são os da 7.3.1; o que ia entre parênteses ou depois de
      "—" no fim de um valor longo (motivo, destino, ressalva) virou DETALHE, que
      Format-TelaConfiguracoes põe na linha de baixo em vez de deixar o console
      partir a palavra. -Mensagem: aviso da tela anterior (opção inválida etc.).
      7.3.7 — itens 20–22 (conectividade da opção 15) na sessão e 23 (trabalho
      de impressão travado, opção 16) em Avançado.
    #>
    param([string]$Mensagem = '')
    $c = $Script:Config
    $sim = { param($v) if ($v) { 'sim' } else { 'não' } }
    $it ={ param([string]$N, [string]$Rotulo, [string]$Valor, [string]$Detalhe = '', [string]$PrefixoDetalhe = '')
        [pscustomobject]@{ Numero = $N; Rotulo = $Rotulo; Valor = $Valor; Detalhe = $Detalhe; PrefixoDetalhe = $PrefixoDetalhe } }
    $tc = $Script:Estado.TemaCores
    $fa = if ($tc -and $tc.PSObject.Properties['FundoAzul']) { $tc.FundoAzul } else { $null }
    $detTema = if ("$($c.TemaCores)" -ne 'Azul' -or -not $fa) { '' }
               elseif ($fa.Aplicar) { 'fundo azul aplicado (texto branco, {0:N2}:1); as cores originais voltam ao sair do menu' -f $fa.Contraste }
               elseif ($fa.JaAzul) { 'o fundo do console já é azul: nada foi alterado' }
               else { 'fundo azul NÃO aplicado: ' + $fa.Motivo }
    $rf = Get-ModeloRelatorioFinalAtual
    $ext = ($c.TestarConectividadeExterna -ne $false)   # 7.3.7 — chave ausente = o padrão (ligada), como no teste da opção 15
    $alvos = @(@($c.AlvosConectividade) | Where-Object { "$_" })
    $sessao = @(
        (& $it '1' 'Local >180 dias: período' 'FIXO em 180 dias' $(if ([int]$c.DiasInatividade -ne 180) { "DiasInatividade legado = $($c.DiasInatividade): ignorado" } else { '' }))
        (& $it '2' 'Windows\Temp / Prefetch / User Temp' ('{0} / {1} / {2}' -f (& $sim $c.LimparWindowsTemp), (& $sim $c.LimparPrefetch), (& $sim $c.LimparUserTemp)))
        (& $it '3' 'Chrome / Edge / Firefox' ('{0} / {1} / {2}' -f (& $sim $c.LimparChrome), (& $sim $c.LimparEdge), (& $sim $c.LimparFirefox)))
        (& $it '4' 'Ignorar navegadores em uso' (& $sim $c.IgnorarNavegadoresEmUso))
        # 7.3.2 — a lista do catálogo vai para o detalhe, sem colchetes: "[...]" é um marcador indivisível na quebra por palavra
        (& $it '4b' 'Outros navegadores (catálogo)' (& $sim $c.LimparOutrosNavegadores) (@($c.NavegadoresAdicionaisHabilitados) -join ', ') $(if (@($c.NavegadoresAdicionaisHabilitados).Count) { 'catálogo: ' } else { '' }))
        (& $it '5' 'Idade mínima do arquivo (horas)' ("$($c.IdadeMinimaArquivoHoras)"))
        (& $it '6' 'Modo simulação' $(if ($Script:Estado.Simulacao) { 'LIGADO (nada é alterado)' } else { 'desligado' }))
        (& $it '13' 'Cores da tela' ('{0}{1}' -f $c.TemaCores, $(if ($tc) { ' (efetivo: {0})' -f $tc.Efetivo } else { '' })) $detTema)
        (& $it '19' 'Relatório final ao sair (JSON / HTML)' ('{0} / {1}' -f $(if ($rf.Json) { 'LIGADO' } else { 'desligado' }), $(if ($rf.Html) { 'LIGADO' } else { 'desligado' })) "$($rf.Pasta)" $(if ($rf.Pasta) { 'destino ' } else { '' }))
        # 7.3.7 — as chaves da conectividade da opção 15 (7.3.6), alteráveis nesta sessão como as outras
        (& $it '20' 'Conectividade externa (opção 15)' (& $sim $ext) $(if (-not $ext) { 'só a configuração local e o gateway; DNS, HTTP e os alvos do item 21 não são testados' } else { '' }))
        (& $it '21' 'Alvos TCP da conectividade' $(if ($alvos.Count) { '{0} alvo(s)' -f $alvos.Count } else { 'nenhum' }) ($alvos -join ', '))
        (& $it '22' 'Prazo de cada sonda (segundos)' ('{0} s' -f $c.TimeoutConectividadeSegundos))
    )
    # 7.3.4 — sem travas de exclusão nem backup: saíram os itens 7, 8, 9, 11, 14, 15, 16, 17 e 18 (os números
    # que ficaram não mudam). A linha sem número só INFORMA como a exclusão de perfis funciona agora.
    $avancado = @(
        (& $it '' 'Exclusão de perfis' $(if ($Script:Estado.DestrutivoBloqueado) { 'BLOQUEADA nesta execução' } else { 'SEM TRAVAS e SEM BACKUP' }) 'domínio e conta local removíveis; Entra ID sempre preservado; administradores nunca')
        (& $it '10' 'Encerramento forçado (Local >180)' (& $sim $c.ForcarEncerramentoProcessos))
        (& $it '12' 'Dados pessoais do Firefox' $(if ($c.LimparDadosPessoaisFirefox) { 'sim' } else { 'não (recomendado)' }) $(if ($c.LimparDadosPessoaisFirefox) { 'cookies + histórico/favoritos' } else { '' }))
        # 7.3.7 — opção 16: define o que a remoção pode alcançar (ela ainda pede LIMPAR <n>); indisponível com a configuração degradada
        (& $it '23' 'Impressão: trabalho travado após (min)' ('{0} min' -f $c.MinutosTrabalhoTravado) 'com erro ou na fila há esse tempo; a opção 16 só remove depois da confirmação')
    )
    # 7.3.1 — somente leitura: o NOME da chave (o que editar no config.json) e o efeito no menu
    $leitura = @(
        (& $it '' 'VersaoConfig' "$($c.VersaoConfig)" $(if ([int]$c.VersaoConfig -lt 2) { 'formato anterior à 7.5 (lido normalmente)' } else { '' }))
        (& $it '' 'SidsProtegidosAdicionais' ('{0} SID(s)' -f @($c.SidsProtegidosAdicionais).Count))
        (& $it '' 'ExigirContaADDesabilitada' ('{0} (regra AD >9 meses)' -f (& $sim $c.ExigirContaADDesabilitada)))
        (& $it '' 'TimeoutConsultaADSegundos' ('{0} s por DC' -f $c.TimeoutConsultaADSegundos))
        (& $it '' 'MaxControladoresConsultaAD' ("$($c.MaxControladoresConsultaAD)"))
        (& $it '' 'TempoMaximoAvaliacaoADMinutos' ('{0} min' -f $c.TempoMaximoAvaliacaoADMinutos))
        (& $it '' 'PermitirAtualizacaoCertificadosUEFI' $(if ($c.PermitirAtualizacaoCertificadosUEFI) { 'sim (opção 12 liberada)' } else { 'não (opção 12 bloqueada)' }))
        (& $it '' 'AtestarRecuperacaoBitLockerExterna' (& $sim $c.AtestarRecuperacaoBitLockerExterna))
        (& $it '' 'LimiteDesvioRelogioSegundos' ('{0} s' -f $c.LimiteDesvioRelogioSegundos))
        (& $it '' 'ValidadeEvidenciaTemporalMinutos' ('{0} min' -f $c.ValidadeEvidenciaTemporalMinutos))
    )
    return [pscustomobject]@{
        Secoes = @(
            [pscustomobject]@{ Titulo = 'Configurações da sessão'; Cor = 'Cyan'; Nota = ''; Itens = $sessao }
            [pscustomobject]@{ Titulo = 'Avançado (destrutivo)'; Cor = 'Yellow'; Nota = ''; Itens = $avancado }
            [pscustomobject]@{ Titulo = 'Somente leitura'; Cor = 'Cyan'; Nota = 'altere em Config\config.json e abra a ferramenta de novo'; Itens = $leitura }
        )
        Voltar   = 'Voltar'
        Rodape   = @('Administradores e contas privilegiadas NUNCA são elegíveis — não há configuração que altere isso.',
                     'Alterações valem só para esta sessão; para persistir, edite Config\config.json.',
                     'A janela elevada pelo UAC (opções [ADM]) não as recebe — só a simulação ligada continua ligada.')
        Avisos   = @(if ($Script:Estado.DestrutivoBloqueado) { 'Opções destrutivas indisponíveis: configuração degradada nesta execução.' })
        Mensagem = $Mensagem
    }
}

function Show-Configuracoes {
    <#
      Só expõe o que o código realmente implementa (paridade com o esquema).
      7.5 — o período da Local >180 dias é FIXO (item 1 só informa); as três
      regras de perfis e a remoção de conta local podem ser ligadas NESTA
      sessão com confirmação digitada (VersaoConfig=1 continua bloqueando por
      [MIGRACAO]); o item 11 define o DESTINO do backup verificado da Local
      >180 dias; o item 13 escolhe o tema de cores (até a 7.3.1 nenhum alterava
      o terminal; desde a 7.3.2 o tema Azul, opcional, pinta o fundo).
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
      7.3.1 — estilo do painel de referência do usuário (seções "--- TÍTULO ---"
      e itens "[ n]") e QA das opções que NÃO permitem alteração:
        - SOMENTE LEITURA mostra o NOME da chave do config.json de cada valor
          (antes só um rótulo livre — o operador não sabia o que editar) e diz
          qual opção do menu cada uma bloqueia;
        - valores sim/não em português e iguais em toda a tela (antes
          True/False, SIM/NÃO e LIGADA/desligada misturados);
        - opção inválida ou item indisponível (configuração degradada, itens
          8, 9, 10 e 12) agora diz o motivo na tela seguinte (antes, nada);
        - item 6: DESLIGAR a simulação (sair do modo sem alterações) exige
          digitar SIM; ligar continua imediato;
        - item 11: o destino do backup passa pelas MESMAS regras da carga do
          config.json (caminho totalmente qualificado, nem a raiz de perfis nem
          a raiz de um volume); antes só a sintaxe era conferida.
      7.3.2 — a tela segue a LARGURA da janela (observação O4 da 7.3.1): o
      modelo vem de Get-ModeloConfiguracoesAtual e as linhas de
      Format-TelaConfiguracoes (pura); avisos e confirmações das opções saem
      quebrados por palavra (Write-TextoTela). Item 13 ganha o tema Azul [5]
      (pinta o fundo do console só com contraste comprovado; as cores voltam
      ao sair) e, quando o azul não pode ser aplicado, o motivo aparece na tela
      seguinte. Números, perguntas, confirmações e efeitos dos itens não mudam.
      7.3.4 — SEM TRAVAS e SEM BACKUP na exclusão de perfis (pedido do
      usuário): saíram os itens 7 (trava global), 8 (domínio), 9 (Entra ID),
      11 (destino do backup), 14–16 (chave de cada regra), 17 (conta local) e
      18 (consentimento da seleção sem backup); digitar um deles mostra o
      porquê na tela seguinte. Os demais números não mudam. Entra ID continua
      sempre preservado e as proteções continuam todas.
      7.3.7 — as quatro chaves da 7.3.6, nesta sessão: 20 conectividade
      externa da opção 15 (alterna), 21 alvos TCP (host:porta ou [IPv6]:porta,
      separados por vírgula; "-" = nenhum; as regras da carga — sem item vazio
      nem repetido — e o formato do teste; um erro = nada muda e o motivo
      aparece na tela seguinte), 22 prazo de cada sonda (1–30 s) e, em
      Avançado, 23 minutos para considerar travado um trabalho de impressão
      (1–1440; indisponível com a configuração degradada, como 10 e 12).
      ENTER ou fim da entrada cancelam sem alterar nada.
    #>
    $indisponivel = { param([string]$N) 'Item {0} indisponível: configuração degradada nesta execução — as operações destrutivas estão bloqueadas.' -f $N }
    $msg = $null
    while ($true) {
        Show-Cabecalho
        # 7.3.2 — corpo na largura da janela (modelo + renderizador puro); cada linha continua um registro só no console
        Write-LinhasTela -Linhas (Format-TelaConfiguracoes -Modelo (Get-ModeloConfiguracoesAtual -Mensagem $msg) -Largura (Get-DimensoesConsole).Largura).Linhas
        $msg = $null

        $opc = Read-OpcaoOperador '   Opção'
        if ($null -eq $opc) { Write-Log 'Configurações: fim da entrada do operador (EOF) — nada alterado.' 'AVISO'; return }   # 7.11
        switch ($opc) {
            '1' {
                Write-TextoTela 'A Local >180 dias tem período FIXO (7.5): o nome da regra é o período. Não há valor a alterar.' 'Yellow'
                Start-Sleep -Seconds 2
            }
            '2' {
                Write-TextoTela '[1] Windows\Temp  [2] Prefetch  [3] Temporários de perfis'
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
                Write-TextoTela '[1] Chrome  [2] Edge  [3] Firefox'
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
                    else { Write-TextoTela 'Valor inválido.' 'Red'; Start-Sleep -Seconds 2 }
                }
            }
            '6' {
                # 7.3.1 — sair da simulação (o modo que não altera nada) exige confirmação digitada; entrar é imediato
                if ($Script:Estado.Simulacao) {
                    Write-TextoTela 'Desligar a simulação: as próximas operações ALTERAM o sistema de verdade.' 'Yellow'
                    if ((Read-Host '   Digite SIM para desligar a simulação') -ceq 'SIM') { $Script:Estado.Simulacao = $false; Write-Log 'Modo simulação: False (desligado pelo operador, com confirmação).' 'AVISO' }
                    else { $msg = 'Simulação mantida LIGADA: nada foi alterado.' }
                } else { $Script:Estado.Simulacao = $true; Write-Log ('Modo simulação: {0}' -f $Script:Estado.Simulacao) 'INFO' }
            }
            '13' {
                # 7.3.2 — [5] Azul: pinta o fundo do console SÓ com contraste comprovado (Enable-FundoAzul); as cores voltam ao sair
                Write-TextoTela '[1] Auto (valida a paleta do console)  [2] Claro  [3] Escuro  [4] Sem cores'
                Write-TextoTela '[5] Azul (padrão: fundo azul-marinho da tela de referência, só com o contraste comprovado; as cores originais voltam ao sair)'
                $novo = switch ("$(Read-OpcaoOperador '   Tema')") { '1' { 'Auto' } '2' { 'Claro' } '3' { 'Escuro' } '4' { 'SemCores' } '5' { 'Azul' } default { $null } }
                if ($novo) {
                    $Script:Config.TemaCores = $novo; try { Initialize-TemaCores } catch { $Script:Estado.TemaCores = $null }
                    $fa = if ($Script:Estado.TemaCores -and $Script:Estado.TemaCores.PSObject.Properties['FundoAzul']) { $Script:Estado.TemaCores.FundoAzul } else { $null }
                    $efeito = if ($novo -ne 'Azul') { 'o terminal não é alterado' } elseif ($fa -and $fa.Aplicar) { 'fundo azul aplicado; as cores originais voltam ao sair' } else { 'fundo azul NÃO aplicado' }
                    Write-Log ('Tema de cores: {0} (sessão; {1}).' -f $novo, $efeito) 'INFO'
                    if ($novo -eq 'Azul' -and -not ($fa -and $fa.Aplicar)) { $msg = 'Fundo azul não aplicado: {0}.' -f $(if ($fa) { $fa.Motivo } else { 'decisão indisponível' }) }
                }
            }
            '10' {
                if ($Script:Estado.DestrutivoBloqueado) { $msg = & $indisponivel '10'; continue }   # 7.3.1 — antes, nenhuma mensagem
                if (-not $Script:Config.ForcarEncerramentoProcessos) {
                    Write-TextoTela 'Só na Local >180 dias, com operador: cada encerramento exige digitar ENCERRAR. SEM BACKUP: o que estiver aberto nesses processos se perde. As demais regras nunca encerram.' 'Red'
                    if ((Read-Host '   Digite SIM para habilitar') -ceq 'SIM') { $Script:Config.ForcarEncerramentoProcessos = $true; Write-Log 'ForcarEncerramentoProcessos habilitado (sessão).' 'AVISO' }
                } else { $Script:Config.ForcarEncerramentoProcessos = $false }
            }
            '12' {
                if ($Script:Estado.DestrutivoBloqueado) { $msg = & $indisponivel '12'; continue }   # 7.3.1 — antes, nenhuma mensagem
                if (-not $Script:Config.LimparDadosPessoaisFirefox) {
                    Write-Host ''
                    Write-TextoTela 'ATENÇÃO: remove cookies.sqlite e places.sqlite do Firefox.' 'Red'
                    Write-TextoTela 'places.sqlite contém o HISTÓRICO e os FAVORITOS do usuário.' 'Red'
                    if ((Read-Host '   Digite SIM para ativar') -ceq 'SIM') { $Script:Config.LimparDadosPessoaisFirefox = $true; Write-Log 'Operador autorizou a remoção de dados pessoais do Firefox.' 'AVISO' }
                } else { $Script:Config.LimparDadosPessoaisFirefox = $false }
            }
            # 7.3.4 — itens das antigas travas e do backup: não existem mais; o porquê aparece na tela seguinte
            { $_ -in @('7', '8', '9', '11', '14', '15', '16', '17', '18') } {
                $msg = 'Item {0} removido na 7.3.4: a exclusão de perfis não tem mais travas nem backup (Entra ID continua sempre preservado; as proteções continuam).' -f $_
            }
            '19' {
                # 7.10 — liga/desliga NESTA sessão; a linha de comando e o modo Corporativo prevalecem (nunca são desligados aqui)
                Write-TextoTela '[1] JSON (dados para RMM/auditoria)'
                Write-TextoTela '[2] HTML (página local autocontida; o navegador não é aberto)'
                $esc = "$(Read-OpcaoOperador '   Alternar qual?')"
                $chave = switch ($esc) { '1' { 'GerarRelatorioJson' } '2' { 'GerarRelatorioHtml' } default { $null } }
                if ($chave) {
                    $Script:Config[$chave] = -not [bool]$Script:Config[$chave]
                    Write-Log ('{0}: {1} (somente nesta sessão).' -f $chave, $(if ($Script:Config[$chave]) { 'ligado' } else { 'desligado' })) 'INFO'
                    $rf = Get-ModeloRelatorioFinalAtual
                    if (($chave -eq 'GerarRelatorioJson' -and -not $Script:Config[$chave] -and $rf.Json) -or ($chave -eq 'GerarRelatorioHtml' -and -not $Script:Config[$chave] -and $rf.Html)) {
                        Write-TextoTela ('Continua ligado por: {0}.' -f (@($rf.Origem) -join ', ')) 'Yellow'; Start-Sleep -Seconds 2
                    }
                }
            }
            # 7.3.7 — itens 20–22: as chaves da conectividade da opção 15 nesta sessão (o config.json não muda); ENTER ou fim da entrada = nada muda
            '20' {
                $Script:Config.TestarConectividadeExterna = -not ($Script:Config.TestarConectividadeExterna -ne $false)
                Write-Log ('TestarConectividadeExterna: {0} (somente nesta sessão).' -f $(if ($Script:Config.TestarConectividadeExterna) { 'ligado' } else { 'desligado' })) 'INFO'
            }
            '21' {
                # as regras da carga do config.json (item vazio ou repetido = erro) e o formato do teste (Get-PlanoConectividade); um erro = nada muda
                Write-TextoTela 'Alvos host:porta ou [IPv6]:porta (porta de 1 a 65535), separados por vírgula; - = nenhum; ENTER = manter os atuais.'
                $v = Read-OpcaoOperador '   Alvos'
                if ($v) {
                    $lista = @(if ($v -cne '-') { "$v" -split ',' | ForEach-Object { $_.Trim() } })
                    $curto = { param($s) if ("$s".Length -gt 40) { "$s".Substring(0, 40) + '...' } else { "$s" } }
                    $prob = New-Object System.Collections.ArrayList
                    if (@($lista | Where-Object { -not $_ }).Count) { [void]$prob.Add('item vazio (vírgula sobrando)') }
                    foreach ($g in @($lista | Where-Object { $_ } | Group-Object | Where-Object { $_.Count -gt 1 })) { [void]$prob.Add(("repetido: '{0}'" -f (& $curto $g.Name))) }
                    $plano = Get-PlanoConectividade -Inventario $null -Configuracao @{ TestarConectividadeExterna = $true; AlvosConectividade = @($lista | Where-Object { $_ }) }
                    foreach ($x in @($plano.AlvosInvalidos)) { [void]$prob.Add(("inválido: '{0}'" -f (& $curto $x))) }
                    if ($prob.Count) { $msg = 'Alvos NÃO alterados: {0}{1}.' -f (@($prob | Select-Object -First 3) -join '; '), $(if ($prob.Count -gt 3) { '; e mais {0}' -f ($prob.Count - 3) } else { '' }) }
                    else {
                        $Script:Config.AlvosConectividade = @($lista)
                        Write-Log ('AlvosConectividade: {0} (somente nesta sessão).' -f $(if ($lista.Count) { $lista -join ', ' } else { 'nenhum' })) 'INFO'
                    }
                }
            }
            '22' {
                $v = Read-OpcaoOperador '   Segundos por sonda (1 a 30)'
                if ($v) {
                    $n = ConvertTo-InteiroNaFaixa -Texto $v -Min $Script:Schema.TimeoutConectividadeSegundos.Min -Max $Script:Schema.TimeoutConectividadeSegundos.Max
                    if ($null -ne $n) { $Script:Config.TimeoutConectividadeSegundos = $n; Write-Log ('TimeoutConectividadeSegundos: {0} s (somente nesta sessão).' -f $n) 'INFO' }
                    else { $msg = 'Prazo NÃO alterado: use um número inteiro de 1 a 30 (segundos).' }
                }
            }
            # 7.3.7 — item 23: o que a remoção da opção 16 considera travado; com a configuração degradada fica indisponível (como 10 e 12)
            '23' {
                if ($Script:Estado.DestrutivoBloqueado) { $msg = & $indisponivel '23'; continue }
                $v = Read-OpcaoOperador '   Minutos na fila para considerar travado (1 a 1440)'
                if ($v) {
                    $n = ConvertTo-InteiroNaFaixa -Texto $v -Min $Script:Schema.MinutosTrabalhoTravado.Min -Max $Script:Schema.MinutosTrabalhoTravado.Max
                    if ($null -ne $n) {
                        $ant = $Script:Config.MinutosTrabalhoTravado; $Script:Config.MinutosTrabalhoTravado = $n
                        Write-Log ('MinutosTrabalhoTravado: {0} -> {1} min (somente nesta sessão).' -f $ant, $n) 'INFO'
                    } else { $msg = 'Tempo NÃO alterado: use um número inteiro de 1 a 1440 (minutos).' }
                }
            }
            '0' { return }
            ''  { }
            # 7.3.1 — opção inexistente (inclusive as linhas SOMENTE LEITURA, que não têm número): o motivo aparece na tela seguinte
            # 7.3.2 — texto mais curto (cabe numa linha de 120 colunas com a entrada mais longa mostrada, 15 caracteres); quebra por palavra
            default { $msg = ("Opção inválida: '{0}'. Use os números entre colchetes; SOMENTE LEITURA muda só no Config\config.json." -f (Format-OpcaoDigitada $opc)) }
        }
    }
}
