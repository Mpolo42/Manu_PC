# Manutenção Windows Unificada — módulo ManutencaoWindows
# 14b-Tela-Modelos
# 8.0.0 — divisão por tamanho (partes com até 600 linhas): 1 função foi para 14g-Tela-Detalhes.ps1 e Get-ModeloPainel foi
# para 14h-Tela-Painel-Seguranca.ps1, as duas com o mesmo texto (na 14h, Get-ModeloPainel foi depois dividida em funções menores).
# 7.9.1 — parte de 14-Interfaces da 7.9.0, dividido por responsabilidade (só MOVE
# definições: o texto de cada função é o da 7.9.0); carregado pelo
# ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é
# executado ao carregar.

# =============================================================================
#  SEÇÃO 14b — TELA: MODELOS PUROS (estado -> itens com nível e texto curto)
# =============================================================================

function ConvertTo-IdentidadeSessao {
    <#
      PURA (rc4): dados brutos -> identidade da SESSÃO e de EXECUÇÃO com
      status explícito. Sessão:
        Verificada     WTS respondeu para a sessão DO PROCESSO com usuário;
        NaoDisponivel  sessão 0 (serviços, tarefa sem usuário interativo) ou
                       sessão sem usuário conectado;
        Falha          sessão do processo desconhecida, erro WTS ou resposta de
                       OUTRA sessão (descartada — nada é misturado).
      Execução: token efetivo (Verificada/Falha). A conta é exibida como veio
      (domínio/autoridade\usuário): conta local = nome do computador; Entra =
      AzureAD\...; nada é deduzido do domínio da máquina nem de variáveis de
      ambiente. Mesma = as duas verificadas e com a mesma conta.
    #>
    param($SessionId, $Wts, $Token, [double]$ColetadaEmSeg = 0, $ColetadaEmUtc = $null)
    $estados = @{ 0 = 'ativa'; 1 = 'conectada'; 2 = 'consultando'; 3 = 'sombra'; 4 = 'desconectada'; 5 = 'ociosa'; 6 = 'escutando'; 7 = 'reiniciando'; 8 = 'inativa'; 9 = 'iniciando' }
    $protocolos = @{ 0 = 'console'; 1 = 'ICA'; 2 = 'RDP' }
    $sess = [ordered]@{ Status = 'Falha'; Conta = $null; Usuario = $null; Dominio = $null; SessionId = $SessionId; Estacao = $null
                        Estado = $null; Protocolo = $null; Origem = 'WTS'; Motivo = $null }
    if ($null -eq $SessionId) { $sess.Motivo = 'sessão do processo não identificada' }
    elseif ([int]$SessionId -eq 0) { $sess.Status = 'NaoDisponivel'; $sess.Motivo = 'processo na sessão 0 (serviços): sem sessão interativa associada' }
    elseif (-not $Wts) { $sess.Motivo = 'consulta WTS não realizada' }
    elseif ($null -eq $Wts.SessionId -or [int]$Wts.SessionId -ne [int]$SessionId) { $sess.Motivo = ('resposta WTS de outra sessão ({0}) descartada' -f $Wts.SessionId) }
    elseif ($Wts.Erro) { $sess.Motivo = ('consulta WTS falhou: {0}' -f $Wts.Erro) }
    elseif (-not "$($Wts.Usuario)".Trim()) { $sess.Status = 'NaoDisponivel'; $sess.Motivo = 'sessão sem usuário conectado' }
    else {
        $sess.Status = 'Verificada'; $sess.Usuario = "$($Wts.Usuario)"; $sess.Dominio = "$($Wts.Dominio)"
        $sess.Conta = if ("$($Wts.Dominio)".Trim()) { '{0}\{1}' -f $Wts.Dominio, $Wts.Usuario } else { "$($Wts.Usuario)" }
        $sess.Motivo = 'consulta WTS da sessão do processo'
    }
    if ($Wts -and $sess.Status -ne 'Falha') {
        $sess.Estacao = $Wts.Estacao
        if ($null -ne $Wts.EstadoConexao -and $estados.ContainsKey([int]$Wts.EstadoConexao)) { $sess.Estado = $estados[[int]$Wts.EstadoConexao] }
        if ($null -ne $Wts.Protocolo -and $protocolos.ContainsKey([int]$Wts.Protocolo)) { $sess.Protocolo = $protocolos[[int]$Wts.Protocolo] }
    }
    $exe = [ordered]@{ Status = 'Falha'; Conta = $null; Sid = $null; EhSistema = $false; Representacao = $false; Origem = 'Token'; Motivo = $null }
    if (-not $Token) { $exe.Motivo = 'token não consultado' }
    elseif ($Token.Erro -or -not "$($Token.Conta)".Trim()) { $exe.Motivo = $(if ($Token.Erro) { 'consulta do token falhou: {0}' -f $Token.Erro } else { 'token sem nome de conta' }) }
    else { $exe.Status = 'Verificada'; $exe.Conta = "$($Token.Conta)"; $exe.Sid = $Token.Sid; $exe.EhSistema = [bool]$Token.EhSistema; $exe.Representacao = [bool]$Token.Representacao; $exe.Motivo = 'token efetivo do processo' }
    $mesma = ($sess.Status -eq 'Verificada') -and ($exe.Status -eq 'Verificada') -and ("$($sess.Conta)" -ieq "$($exe.Conta)")
    return [pscustomobject]@{ SessionIdProcesso = $SessionId; Sessao = [pscustomobject]$sess; Execucao = [pscustomobject]$exe; Mesma = $mesma
                              ColetadaEmSeg = $ColetadaEmSeg; ColetadaEmUtc = $ColetadaEmUtc }
}

function Get-ModeloIdentidade {
    <#
      PURA (rc4): identidade -> linhas do cabeçalho (rótulo, conta, nível) e o
      privilégio do TOKEN. Contas nunca são cortadas: o desenho quebra a linha.
        mesma conta      "Conta (sessão e execução): D\u"
        contas diferentes "Conta da sessão: D\u" + "Conta de execução: D\x"
        sem sessão        "Sessão interativa: não disponível" + execução
        falha             "... Não identificado"
      7.10 (F6) — rótulos inequívocos: "Conta da sessão" é a identidade COMPLETA
      da sessão (WTS), "Conta de execução" a do TOKEN do processo; a autoridade
      (domínio de logon) é outro campo ("Autoridade da sessão", no contexto).
    #>
    param($Identidade, [bool]$Administrador)
    $priv = [pscustomobject]@{ Texto = $(if ($Administrador) { 'Administrador' } else { 'Sem elevação' }); Nivel = $(if ($Administrador) { 'Info' } else { 'Atencao' }) }
    $linha = { param($Rotulo, $Valor, $Nivel, $ComPriv = $false) [pscustomobject]@{ Rotulo = $Rotulo; Valor = $Valor; Nivel = $Nivel; Privilegio = $(if ($ComPriv) { $priv } else { $null }) } }
    if (-not $Identidade) { return @(& $linha 'Conta:' 'não consultada (use a opção 7)' 'NaoConsultado' $true) }
    $s = $Identidade.Sessao; $e = $Identidade.Execucao
    $contaExe = if ($e.Status -eq 'Verificada') { '{0}{1}' -f $e.Conta, $(if ($e.Representacao) { ' (representação)' } else { '' }) } else { 'Não identificado' }
    $nivelExe = if ($e.Status -eq 'Verificada') { 'Info' } else { 'SemDado' }
    if ($Identidade.Mesma -and -not $e.Representacao) { return @(& $linha 'Conta (sessão e execução):' $s.Conta 'Info' $true) }
    $l1 = switch ($s.Status) {
        'Verificada'    { & $linha 'Conta da sessão:' $s.Conta 'Info' }
        'NaoDisponivel' { & $linha 'Sessão interativa:' 'não disponível' 'Info' }
        default         { & $linha 'Conta da sessão:' 'Não identificado' 'SemDado' }
    }
    return @($l1, (& $linha 'Conta de execução:' $contaExe $nivelExe $true))
}

function ConvertTo-CampoIP {
    <#
      PURA (rc8): endereços IP coletados -> campo curto do cabeçalho.
        "IP 192.168.0.10"         um endereço
        "IP 192.168.0.10 (+1)"    vários (lista completa nos detalhes, opção 7)
        "IP 169.254.3.4 (APIPA)"  só endereço automático (sem DHCP)
        "IP não disponível"       nenhuma interface ativa com IPv4
        "IP não verificado"       coleta falhou ou não feita
    #>
    param($Enderecos)
    if (-not $Enderecos -or $Enderecos.Consultado -ne $true) { return [pscustomobject]@{ Texto = 'IP não verificado'; Nivel = 'NaoConsultado'; Opcional = $true } }
    $l = @(@($Enderecos.Enderecos) | Where-Object { $_ -and "$($_.Endereco)" })
    if ($l.Count -eq 0) { return [pscustomobject]@{ Texto = 'IP não disponível'; Nivel = 'Atencao'; Opcional = $true } }
    $t = 'IP {0}{1}{2}' -f $l[0].Endereco, $(if ($l[0].Apipa) { ' (APIPA)' } else { '' }), $(if ($l.Count -gt 1) { ' (+{0}: ver 7)' -f ($l.Count - 1) } else { '' })
    return [pscustomobject]@{ Texto = $t; Nivel = $(if ($l[0].Apipa) { 'Atencao' } else { 'Info' }); Opcional = $true }   # Opcional: sai só no cabeçalho de uma linha
}

function Get-ModeloCabecalho {
    <#
      PURA (rc2; rc4): cabeçalho em blocos — (1) título e versão; (2)
      computador | Windows | interface [| modo]; (3) identidade da sessão e de
      execução, com o privilégio do TOKEN; (4) alertas ([SIMULADO],
      configuração degradada). Build e caminho completo do log saem da tela
      principal e ficam nos detalhes (opção 7).
      7.10 — o MODO sai sempre (antes só fora do interativo), ao lado da
      interface na 1ª linha ("v<versão> · Interface técnica · Interativo");
      -Relatorio (Get-ModeloRelatorioFinal) vai para o rodapé.
    #>
    param([string]$AppNome, [string]$Versao, $Ambiente, [string]$Modo, [string]$Interface, [bool]$Simulacao, [bool]$ConfigDegradada, [string]$LogFile, $Identidade = $null,
          # rc6 — situação da última consulta AD (Estado.PoliticaInativosAD) e relógio monotônico atual
          $ConsultaAD = $null, [double]$AgoraSeg = 0,
          # 7.10 — relatório final do encerramento (geração habilitada e destino); ausente = rodapé sem a linha
          $Relatorio = $null)
    $adm = [bool]$Ambiente.Administrador
    $modoTxt = switch ($Modo) { 'Simulacao' { 'Simulação' } '' { 'Interativo' } default { "$Modo" } }
    # simulação ligada NA SESSÃO (opção 10, item 6) com o modo interativo: o título diz "Simulação"; noutro modo, "<modo> (simulação)"
    if ($Simulacao -and $modoTxt -ne 'Simulação') { $modoTxt = $(if ($modoTxt -eq 'Interativo') { 'Simulação' } else { '{0} (simulação)' -f $modoTxt }) }
    # rc7/7.8 — proposta visual: "v<versão> · Interface técnica" à direita do título e
    # "Windows 11 · PC-EXEMPLO · Administrador" na 2ª linha (o privilégio é do
    # token do processo; "Executando como" logo abaixo diz de quem é o token).
    $intTxt = if ($Interface -eq 'Domestico') { 'Interface doméstica' } else { 'Interface técnica' }
    # 7.3.5 — Windows Server pelo nome do produto (a geração vem só do build: Server 2022 virava "Windows 10")
    $ger = "$($Ambiente.Geracao)"; if ("$($Ambiente.Edicao)" -match '^Windows Server(?: (\d{4}(?: R2)?))?') { $ger = ('Windows Server {0}' -f $Matches[1]).Trim() }
    $campos = @(
        [pscustomobject]@{ Texto = $ger; Nivel = 'Info' }
        [pscustomobject]@{ Texto = "$($Ambiente.Computador)"; Nivel = 'Info' }
    )
    # rc8 — IP da máquina (pedido do solicitante), coletado na inicialização e na
    # opção 7; o redesenho só lê. Sem coleta (propriedade ausente), nada é mostrado.
    if ($Ambiente -and $Ambiente.PSObject.Properties['EnderecosIP']) { $campos += (ConvertTo-CampoIP $Ambiente.EnderecosIP) }
    $campos += [pscustomobject]@{ Texto = $(if ($adm) { 'Administrador' } else { 'Sem elevação' }); Nivel = $(if ($adm) { 'Info' } else { 'Atencao' }) }
    $marcas = @(); if ($Simulacao) { $marcas += [pscustomobject]@{ Texto = '[SIMULADO] nada será alterado (WhatIf)'; Nivel = 'Atencao' } }
    $avisos = @(); if ($ConfigDegradada) { $avisos += [pscustomobject]@{ Texto = '[AVISO] Configuração inválida: operações destrutivas bloqueadas'; Nivel = 'Atencao' } }
    $nomeLog = if ($LogFile) { [IO.Path]::GetFileName($LogFile) } else { $null }
    $build = if ($Ambiente.Build) { ' build {0}' -f $Ambiente.Build } else { '' }
    # rc6 — título em caixa normal (menos maiúsculas); contexto da identidade em linha própria
    # 7.5 — título "Manutenção Windows 7.5" (versão curta); a versão completa fica à direita
    $verCurta = if ("$Versao" -match '^(\d+)\.(\d+)') { '{0}.{1}' -f $Matches[1], $Matches[2] } else { "$Versao" }
    # 7.3.1 — Faixa: linha central da moldura do cabeçalho ("MANUTENÇÃO WINDOWS  |  PAINEL TÉCNICO"), como na referência visual
    return [pscustomobject]@{ Titulo = $AppNome; TituloExibicao = ('{0} {1}' -f $AppNome, $verCurta); Versao = ('v{0}' -f $Versao); InterfaceTexto = $intTxt; ModoTexto = $modoTxt; Campos = $campos
                              Faixa = ('{0}  |  {1}' -f "$AppNome".ToUpperInvariant(), $(if ($Interface -eq 'Domestico') { 'PAINEL DOMÉSTICO' } else { 'PAINEL TÉCNICO' }))
                              Relatorio = $Relatorio
                              PrivilegioNosCampos = $true   # rc7 — as linhas de identidade não repetem o privilégio
                              Identidade = @(Get-ModeloIdentidade -Identidade $Identidade -Administrador $adm)
                              Contexto = (Get-ModeloContextoIdentidade -Identidade $Identidade -Ambiente $Ambiente -ConsultaAD $ConsultaAD -AgoraSeg $AgoraSeg)
                              Marcas = $marcas; Avisos = $avisos
                              LogNome = $nomeLog; LogCompleto = $LogFile; Computador = "$($Ambiente.Computador)"; Administrador = $adm
                              Sistema = ('{0}{1}{2}' -f $ger, $build, $(if ($Ambiente.SO) { ' — {0}' -f $Ambiente.SO } else { '' })) }
}

function Get-ModeloRelatorioFinal {
    <#
      PURA (7.10): o que o ENCERRAMENTO vai publicar e onde — rodapé da tela
      principal e detalhes da opção 7. Mesma regra de Write-JsonReport e
      Write-FinalReport: JSON = GerarRelatorioJson, -RelatorioJson ou modo
      Corporativo; HTML = GerarRelatorioHtml ou -RelatorioHtml. Destino = pasta
      do log. Nada é gerado aqui e o navegador NUNCA é aberto. A pasta é
      abreviada só no rodapé (-MaxPasta); TextoCompleto (opção 7) traz o
      caminho inteiro.
    #>
    param([bool]$JsonConfig, [bool]$HtmlConfig, [bool]$JsonCli = $false, [bool]$HtmlCli = $false, [string]$Modo = '', [string]$LogFile = '', [int]$MaxPasta = 32)
    $json = $JsonConfig -or $JsonCli -or ($Modo -eq 'Corporativo')
    $html = $HtmlConfig -or $HtmlCli
    $pasta = if ($LogFile) { "$LogFile" -replace '[\\/][^\\/]*$', '' } else { '' }   # pasta do log (só texto: nenhum acesso a disco)
    $curta = "$pasta"
    if ($curta.Length -gt $MaxPasta) {
        $partes = @($curta.TrimEnd('\') -split '\\' | Where-Object { $_ })
        $curta = if ($partes.Count -ge 2) { '…\{0}\{1}' -f $partes[-2], $partes[-1] } else { $curta }
        if ($curta.Length -gt $MaxPasta -and $partes.Count) { $curta = '…\' + $partes[-1] }
    }
    $art = @(); if ($json) { $art += 'JSON' }; if ($html) { $art += 'HTML' }
    $origem = @()
    if ($JsonConfig) { $origem += 'GerarRelatorioJson' }; if ($JsonCli) { $origem += '-RelatorioJson' }; if ($Modo -eq 'Corporativo') { $origem += 'modo Corporativo (JSON)' }
    if ($HtmlConfig) { $origem += 'GerarRelatorioHtml' }; if ($HtmlCli) { $origem += '-RelatorioHtml' }
    if ($art.Count -eq 0) {
        $txt = 'Relatório final: desligado (opção 10, item 19)'; $comp = 'Relatório final: desligado — ligue na opção 10 (item 19, só nesta sessão), em GerarRelatorioJson/GerarRelatorioHtml ou com -RelatorioJson/-RelatorioHtml'; $nivel = 'Info'
    } elseif (-not $pasta) {
        $txt = 'Relatório final: {0} ao sair · destino indisponível (sem pasta de log)' -f ($art -join ' + '); $comp = $txt; $nivel = 'Atencao'
    } else {
        $txt = 'Relatório final: {0} ao sair · destino {1}' -f ($art -join ' + '), $curta
        $comp = 'Relatório final: {0} gerado(s) no encerramento em {1} ({2}); o navegador não é aberto' -f ($art -join ' + '), $pasta, ($origem -join ', ')
        $nivel = 'Info'
    }
    return [pscustomobject]@{ Json = [bool]$json; Html = [bool]$html; Pasta = "$pasta"; PastaCurta = $curta; Origem = @($origem); Texto = $txt; TextoCompleto = $comp; Nivel = $nivel }
}

function Get-ModeloContextoIdentidade {
    <#
      PURA (rc6): contexto legível da identidade, SEM deduções:
        Autoridade  domínio/autoridade da conta da SESSÃO, como o WTS informou
                    (7.10, F6: rótulo "Autoridade da sessão" — antes "Conta da
                    sessão", que é a identidade completa, na linha de cima);
                    (NetBIOS); conta local = nome do computador "(conta local)";
                    AzureAD = Microsoft Entra ID; sessão 0 = sem sessão interativa;
        Computador  ingresso da MÁQUINA pela coleta real: AD <nome DNS do
                    Win32_ComputerSystem>, Entra, híbrido, grupo de trabalho —
                    nunca um FQDN montado a partir do NetBIOS;
        ConsultaAD  resultado da ÚLTIMA avaliação explícita (opção 13): não
                    consultada, completa, parcial, indisponível ou falha — nunca
                    inferida pela sessão WTS, por logon em cache nem pelo ingresso.
      Só exibição: nenhuma autorização usa este modelo.
      7.12 — consulta COMPLETA mais antiga que $Script:PainelCacheAntigoSeg
      (30 min, o mesmo limite do diagnóstico de segurança) é DESATUALIZADA
      (nível Atenção): não descreve o AD de agora (a execução sempre reconsulta).
    #>
    param($Identidade, $Ambiente, $ConsultaAD = $null, [double]$AgoraSeg = 0)
    $bloco = { param($Chave, $Rotulo, $RotuloCurto, $Valor, $Nivel, [bool]$Redundante = $false)
        [pscustomobject]@{ Chave = $Chave; Rotulo = $Rotulo; RotuloCurto = $RotuloCurto; Valor = "$Valor"; Nivel = $Nivel; Redundante = $Redundante } }
    # 1) autoridade da sessão
    $s = if ($Identidade) { $Identidade.Sessao } else { $null }
    $computador = if ($Ambiente) { "$($Ambiente.Computador)" } else { '' }
    # 7.10 (F6) — "Autoridade da sessão:" (domínio de logon da conta da SESSÃO, como o WTS informou) e "Domínio da máquina:"
    $aut = if (-not $s) { & $bloco 'Autoridade' 'Autoridade da sessão:' 'Autoridade:' 'não consultada' 'NaoConsultado' }
           elseif ($s.Status -eq 'NaoDisponivel') { & $bloco 'Autoridade' 'Autoridade da sessão:' 'Autoridade:' 'sem sessão interativa' 'Info' $true }
           elseif ($s.Status -ne 'Verificada') { & $bloco 'Autoridade' 'Autoridade da sessão:' 'Autoridade:' 'Não identificado' 'SemDado' }
           else {
               $d = "$($s.Dominio)".Trim()
               $local = ($computador -and $d -ieq $computador)
               $txt = if (-not $d) { 'não informada pela sessão' }
                      elseif ($local) { '{0} (conta local)' -f $d }
                      elseif ($d -ieq 'AzureAD') { 'AzureAD (Microsoft Entra ID)' }
                      else { $d }
               # Redundante = o domínio já é o prefixo visível da conta ("EMPRESA\maria"):
               # nas telas compactas ele sai; conta local e Entra sempre aparecem.
               $redund = [bool]$d -and -not $local -and ($d -ine 'AzureAD') -and ("$($s.Conta)" -like ('{0}\*' -f $d))
               & $bloco 'Autoridade' 'Autoridade da sessão:' 'Autoridade:' $txt 'Info' $redund
           }
    # 2) ingresso do computador (coleta real)
    $verif = $Ambiente -and (($Ambiente.IngressoVerificado -eq $true) -or ($Ambiente.PartOfDomain -eq $true) -or ($Ambiente.EntraJoined -eq $true))
    $ing = if (-not $verif) { 'ingresso não verificado' }
           elseif ($Ambiente.PartOfDomain -eq $true -and $Ambiente.EntraJoined -eq $true) { '{0} + Microsoft Entra ID (híbrido)' -f $(if ("$($Ambiente.DominioDNS)") { $Ambiente.DominioDNS } else { 'AD (DNS não informado)' }) }
           elseif ($Ambiente.PartOfDomain -eq $true) { $(if ("$($Ambiente.DominioDNS)") { "$($Ambiente.DominioDNS)" } else { 'AD (DNS não informado)' }) }
           elseif ($Ambiente.EntraJoined -eq $true) { 'Microsoft Entra ID' }
           else { 'grupo de trabalho{0}' -f $(if ("$($Ambiente.Workgroup)") { " $($Ambiente.Workgroup)" } else { '' }) }
    $maq = & $bloco 'Computador' 'Domínio da máquina:' 'Máquina:' $ing $(if ($verif) { 'Info' } else { 'SemDado' })
    # 3) consulta AD (última avaliação explícita)
    $idade = ''; $antiga = $false
    if ($ConsultaAD -and $null -ne $ConsultaAD.ColetadaEmSeg -and $AgoraSeg -gt 0) {
        $seg = $AgoraSeg - [double]$ConsultaAD.ColetadaEmSeg
        if ($seg -ge 0) { $idade = ' ({0})' -f (Format-IdadeTexto $seg); $antiga = ($seg -gt $Script:PainelCacheAntigoSeg) }
    }
    # 7.8 (QA-08) — consulta incompleta com alvos REMOVIDOS: só os não confirmados foram preservados (antes o texto
    # dizia "perfis preservados" mesmo depois de remoções); sem remoção, "perfis preservados" continua exato
    # 7.11 (Q5) — pela projeção central: efeito/pós-condição DESCONHECIDOS e já ausentes nunca viram "perfis preservados"
    $itAD = @(if ($ConsultaAD -and $ConsultaAD.PSObject.Properties['Itens']) { @($ConsultaAD.Itens) | Where-Object { $_ } })
    $efAD = Get-ResumoEfeitosAlvos -Itens $itAD; $remAD = $efAD.RemovidosNovos
    $ncAD = @($itAD | Where-Object { "$($_.Estado)" -eq 'Indeterminado' -and "$($_.Acao)" -ne 'Removido' }).Count
    $pAD = @(@(if ($remAD) { '{0} removido(s)' -f $remAD }) + @(if ($efAD.JaAusentes) { '{0} já ausente(s)' -f $efAD.JaAusentes }) + @(if ($efAD.Desconhecidos) { '{0} com efeito/pós-condição NÃO confirmados' -f $efAD.Desconhecidos }))
    $sufAD = if ($pAD.Count) { ' — {0}; {1} não confirmado(s) preservado(s)' -f ($pAD -join '; '), $ncAD } else { ' — perfis preservados' }
    # 7.11 (Q6) — finalidade da consulta (presença da conta × atividade no AD), quando o modelo da última consulta a informa
    $fin = if ($ConsultaAD -and $ConsultaAD.PSObject.Properties['Finalidade'] -and "$($ConsultaAD.Finalidade)") { ' · {0}' -f $ConsultaAD.Finalidade } else { '' }
    $cad = if (-not $ConsultaAD) { & $bloco 'ConsultaAD' 'Consulta AD:' 'Consulta AD:' 'não feita' 'NaoConsultado' }
           else {
               switch ("$($ConsultaAD.StatusConsultaAD)") {
                   'Completa'     { if ($antiga) { & $bloco 'ConsultaAD' 'Consulta AD:' 'Consulta AD:' ('completa{0}{1} — DESATUALIZADA (reavalie antes de decidir)' -f $idade, $fin) 'Atencao' }
                                    else { & $bloco 'ConsultaAD' 'Consulta AD:' 'Consulta AD:' ('completa{0}{1}' -f $idade, $fin) 'Info' } }
                   'Parcial'      { & $bloco 'ConsultaAD' 'Consulta AD:' 'Consulta AD:' ('PARCIAL{0}{1}{2}' -f $idade, $fin, $sufAD) 'Atencao' }
                   'Indisponivel' { & $bloco 'ConsultaAD' 'Consulta AD:' 'Consulta AD:' ('indisponível{0}{1}{2}' -f $idade, $fin, $sufAD) 'Atencao' }
                   'Falha'        { & $bloco 'ConsultaAD' 'Consulta AD:' 'Consulta AD:' ('FALHOU{0}{1}{2}' -f $idade, $fin, $sufAD) 'Atencao' }
                   default        { & $bloco 'ConsultaAD' 'Consulta AD:' 'Consulta AD:' ('não feita{0}' -f $idade) 'NaoConsultado' }
               }
           }
    # Máquina VERIFICADA fora do AD e nenhuma consulta feita: o bloco da
    # consulta AD fica só nos detalhes (opção 7) — no cabeçalho ele não
    # informaria nada e custaria uma linha. Ingresso desconhecido o mantém.
    $mostrarAD = [bool]$ConsultaAD -or (-not $verif) -or ($Ambiente.PartOfDomain -eq $true)
    # 7.8 — ordem da proposta: domínio da máquina, depois a conta da sessão
    if ($mostrarAD) { return @($maq, $aut, $cad) }
    return @($maq, $aut)
}

function Get-ModeloMenuTecnico {
    <#
      PURA (rc2): opções 0–19 (7.3.6: +15/16; 8.0.0: +17/18/19 no grupo Atendimento) com numeração e despachos INALTERADOS, rótulos
      curtos e motivo legível de indisponibilidade. O motivo é informativo:
      cada executor continua fazendo TODAS as próprias verificações.
      rc3: cada nota tem Texto (completo) e TextoCurto (1º motivo + "(+N)");
      o desenho usa o curto quando o completo não cabe na coluna, para que a
      nota nunca continue numa linha ao lado das ações da outra coluna.
    #>
    # rc6: a opção 13 descreve a política Inativos9MesesAD (-AutorizacaoAD,
    # -SemBackupAD). -Autorizacao365 continua aceito por compatibilidade, mas a
    # política 365 (depreciada) saiu do menu e não é mais exibida.
    param([bool]$Administrador, [bool]$PermitirUEFI, [bool]$Simulacao, $Autorizacao365, $AutorizacaoManual, $AutorizacaoAD = $null, [bool]$SemBackupAD = $false,
          # 7.5 — autorização das três regras (Local180, AD9Meses, Local365) para a opção 5
          $AutorizacoesPoliticas = $null,
          # 7.9 — a opção 13 é a SELEÇÃO SEM BACKUP: a nota vem da autorização DELA (sem ela: não verificada).
          # -AutorizacaoAD/-SemBackupAD continuam aceitos (compatibilidade), mas não descrevem mais a 13.
          $AutorizacaoSelecao = $null)
    # 7.8 — Descricao: subtítulo da proposta sob o rótulo (só sem compactação; nunca substitui a nota de bloqueio)
    # 7.3.1 — BloqueioConfig: chave do config.json que bloqueia a opção (elevar não resolve); $null nas demais
    $it = { param($N, $Texto, [bool]$Adm = $false, $Nota = $null, [string]$Descricao = '', $BloqueioConfig = $null) [pscustomobject]@{ Numero = $N; Texto = $Texto; RequerAdm = $Adm; Nota = $Nota; Destaque = ($N -eq '7'); Descricao = $Descricao; BloqueioConfig = $BloqueioConfig } }   # rc7 — 7 (consulta) em destaque, como na proposta
    $novaNota = { param($Marcador, $Nivel, [string[]]$Motivos)
        # rc7 — proposta visual: nota começa em maiúscula ("[BLOQUEADO] Trava global ativa")
        if ($Motivos.Count -and "$($Motivos[0])") { $Motivos[0] = "$($Motivos[0])".Substring(0, 1).ToUpperInvariant() + "$($Motivos[0])".Substring(1) }
        $txt = ($Motivos -join ' · ')   # 7.8 — separador da proposta
        # 7.5 — nada de "(+N)" ambíguo: o texto curto diz ONDE estão os demais motivos
        $curto = if ($Motivos.Count -gt 1) { '{0} (+{1}: ver 7)' -f $Motivos[0], ($Motivos.Count - 1) } else { $txt }
        # 7.8 — TextoMinimo: 3º nível, quando nem o curto cabe na linha (1º motivo SEM o que vem depois de " · ")
        $m0 = ("$($Motivos[0])" -split ' · ')[0]
        $minimo = if ($Motivos.Count -gt 1 -or $m0 -ne "$($Motivos[0])") { '{0} (+{1}: ver 7)' -f $m0, ($Motivos.Count - 1 + $(if ($m0 -ne "$($Motivos[0])") { 1 } else { 0 })) } else { $curto }
        [pscustomobject]@{ Marcador = $Marcador; Nivel = $Nivel; Texto = $txt; TextoCurto = $curto; TextoMinimo = $minimo } }
    $semAdm = -not $Administrador
    # 7.10 (F6) — "[SÓ AVALIAÇÃO]": a opção ABRE e avalia; só a remoção está bloqueada (antes "[BLOQUEADO] só
    # avaliação" parecia a opção inteira inacessível). Sem elevação a opção nem abre (o menu pede o UAC):
    # "[SEM ACESSO]". O executor e a confirmação EXCLUIR <n> continuam com TODAS as travas.
    $notaAvaliacao = { param([string[]]$Motivos)
        $m = @(@($Motivos) | Where-Object { "$_" })
        $txt = 'Avaliação disponível; remoção bloqueada' + $(if ($m.Count) { ' · ' + ($m -join ' · ') } else { '' })
        $curto = if ($m.Count) { 'Avaliação disponível; remoção bloqueada (+{0}: ver 7)' -f $m.Count } else { 'Avaliação disponível; remoção bloqueada' }
        $min = if ($m.Count) { 'Remoção bloqueada (+{0}: ver 7)' -f $m.Count } else { 'Remoção bloqueada' }
        [pscustomobject]@{ Marcador = '[SÓ AVALIAÇÃO]'; Nivel = 'Atencao'; Texto = $txt; TextoCurto = $curto; TextoMinimo = $min } }
    $notaSemAcesso = { [pscustomobject]@{ Marcador = '[SEM ACESSO]'; Nivel = 'Atencao'; Texto = 'Requer administrador: o menu oferece o UAC ao escolher'; TextoCurto = 'Requer administrador (UAC)'; TextoMinimo = 'Requer administrador' } }

    # 7.5 — opção 5: políticas de perfis (submenu). A nota diz se ela SÓ AVALIA ou pode remover.
    # 7.9 — o submenu remove pela Local >180 dias e pela seleção sem backup; AD >9 meses e
    # Local >365 dias saíram do menu (só CLI/RMM). 7.3.4 — nenhuma delas faz backup nem tem trava de configuração
    $t5 = 'Perfis inativos — políticas'
    $n5 = $null
    $regras5 = @('Local180', 'SemBackupSelecao')
    if ($AutorizacoesPoliticas) {
        $habs = @(foreach ($k in $regras5) { if ($AutorizacoesPoliticas.PSObject.Properties[$k] -and $AutorizacoesPoliticas.$k -and $AutorizacoesPoliticas.$k.Autorizado -eq $true) { $k } })
        if ($semAdm) { $n5 = & $notaSemAcesso }
        elseif ($Simulacao) { $n5 = & $novaNota '[SIMULADO]' 'Info' @('só registra o que faria') }
        elseif ($habs.Count -eq 0) {
            $m5 = @(ConvertTo-MotivosCurtos -Motivos @(foreach ($k in $regras5) { if ($AutorizacoesPoliticas.PSObject.Properties[$k] -and $AutorizacoesPoliticas.$k) { @($AutorizacoesPoliticas.$k.Motivos) } }))
            $n5 = & $notaAvaliacao $m5
        } else {
            $rot = @{ Local180 = '>180d local SEM BACKUP'; SemBackupSelecao = 'seleção SEM BACKUP' }
            $n5 = & $novaNota '[HABILITADA]' 'Atencao' @(@($habs | ForEach-Object { $rot[$_] }) + @('exige EXCLUIR <n>'))
        }
    }

    $n12 = if (-not $PermitirUEFI) { & $novaNota '[BLOQUEADO]' 'Atencao' @('desativado na configuração') }
           elseif ($Simulacao) { & $novaNota '[SIMULADO]' 'Info' @('só registra o que faria') }
           else { $null }

    # 7.9 — opção 13 = seleção sem backup (nunca faz backup): a nota é a da autorização DELA
    $m13 = @(); if ($AutorizacaoSelecao) { $m13 = @(ConvertTo-MotivosCurtos -Motivos $AutorizacaoSelecao.Motivos) }
    # 7.10 (F6) — sem autorização: avaliação disponível, remoção bloqueada (o "SEM BACKUP" está no RÓTULO da 13, que nunca é cortado)
    $n13 = if ($semAdm) { & $notaSemAcesso }
           elseif (-not $AutorizacaoSelecao -or $AutorizacaoSelecao.Autorizado -ne $true) { & $notaAvaliacao $(if ($m13.Count) { $m13 } else { @('autorização não verificada') }) }
           elseif ($Simulacao) { & $novaNota '[SIMULADO]' 'Info' @('só registra o que faria') }
           else { & $novaNota '[HABILITADA]' 'Atencao' @('SEM BACKUP', 'seleção + EXCLUIR <n>') }

    # rc7 — rótulos da proposta visual (Proposta-painel-principal.svg); 7.9 — a 13 é a seleção sem backup.
    # 7.3.1 — menu por ASSUNTO no estilo da referência do usuário ("--- SEÇÃO ---", "[ n]"); números e despachos 0–14 INALTERADOS; 7.3.6: +15 Rede, +16 Impressão.
    # Coluna = lado no layout de duas colunas (>= 100); "0 Sair" fecha o último grupo; BloqueioConfig: elevar não libera a 12.
    $i12 = & $it '12' 'Atualizar certificados UEFI' $true $n12 '' $(if (-not $PermitirUEFI) { 'PermitirAtualizacaoCertificadosUEFI' } else { $null })
    $gLimpeza = @((& $it '1' 'Manutenção rápida'), (& $it '2' 'Manutenção completa' $false $null 'Servicing + limpeza + levantamento; sem exclusão'), (& $it '3' 'Limpar temporários'), (& $it '4' 'Limpar navegadores'))
    $gDiag = @((& $it '6' 'Auditoria do sistema'), (& $it '7' 'Diagnóstico e detalhes'), (& $it '9' 'Simular operação' $false $null 'Resultados planejados separados dos realizados'))   # 7.3.3 — rótulo da 7 da tela aprovada
    $gSistema = @((& $it '8' 'Sincronizar data e hora' $true), (& $it '11' 'Verificar e reparar o Windows' $true), $i12, (& $it '14' 'Agendar reparo no próximo início' $true $null 'Execução pendente de reinicialização'))
    $gPerfis = @((& $it '5' $t5 $true $n5), (& $it '13' 'Perfis SEM BACKUP — seleção' $true $n13))
    $gRede = @((& $it '15' 'Rede' $false $null 'Configuração, conectividade e cache de DNS'), (& $it '16' 'Impressão' $false $null 'Diagnóstico, trabalhos travados e Spooler'))   # 7.3.6 — submenus; ações com efeito exigem administrador DENTRO deles
    # 8.0.0 — atendimento do analista: 17 e 18 só LEEM (18 grava só os CSV na pasta de logs); 19 guarda o chamado na sessão
    $gAtend = @((& $it '17' 'Análise de problemas' $false $null 'Telas azuis, travamentos, lentidão e proteção (só leitura)'),
                (& $it '18' 'Programas e inicialização' $false $null 'Instalados, o que inicia com o Windows e CSV'),
                (& $it '19' 'Atendimento' $false $null 'Chamado, técnico e histórico desta máquina'))
    $gConfig = @((& $it '10' 'Configurações'), (& $it '0' 'Sair'))
    return [pscustomobject]@{
        Grupos = @([pscustomobject]@{ Titulo = 'Limpeza e manutenção'; Coluna = 1; Itens = $gLimpeza },
                   [pscustomobject]@{ Titulo = 'Diagnóstico'; Coluna = 1; Itens = $gDiag },
                   [pscustomobject]@{ Titulo = 'Sistema e segurança'; Coluna = 2; Itens = $gSistema },
                   [pscustomobject]@{ Titulo = 'Perfis de usuário'; Coluna = 2; Itens = $gPerfis },
                   [pscustomobject]@{ Titulo = 'Rede e impressão'; Coluna = 2; Itens = $gRede },
                   [pscustomobject]@{ Titulo = 'Atendimento'; Coluna = 1; Itens = $gAtend },   # 8.0.0 — na coluna 1, antes de Configuração (colunas equilibradas)
                   [pscustomobject]@{ Titulo = 'Configuração'; Coluna = 1; Itens = $gConfig })
        SemAdm = $semAdm
        Legenda = $(if ($semAdm) { '[ADM] requer administrador — esta sessão está sem elevação' } else { $null })
    }
}
