# Manutenção Windows Unificada — módulo ManutencaoWindows
# 30-Saude-Guia
# 8.0.0 — novo: o ÍNDICE DE SAÚDE (0–100, calculado dos achados das opções 7 e 17, com a cobertura ao lado) e o GUIA
# das opções (tecla "?" no menu Técnico: o que faz, o que não faz, tempo, risco e se exige administrador). Ideias do
# StationCare Enterprise, sem código copiado. Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes).
# Só definições.

# =============================================================================
#  SEÇÃO 30 — SAÚDE DO EQUIPAMENTO E GUIA DAS OPÇÕES (8.0.0)
#  O índice só LÊ os modelos que as opções 7 e 17 guardaram no estado: nada é consultado para calculá-lo. Fonte não
#  lida nunca conta como saudável — ela reduz a COBERTURA, que aparece sempre ao lado do número.
# =============================================================================

# Pesos do índice: 100 menos 15 por falha, 5 por aviso e 2 por pendente; com qualquer falha, no máximo 84 (nunca
# "Bom"). Faixas: 85–100 Bom; 60–84 Atenção; 0–59 Crítico. Documentados no GUIA-DO-ANALISTA.md.
$Script:PesosSaude = [pscustomobject]@{ Falha = 15; Atencao = 5; Pendente = 2; TetoComFalha = 84; FaixaBoa = 85; FaixaAtencao = 60 }

function Get-IndiceSaude {
    <#
      PURA (8.0.0): o índice de saúde da sessão a partir do modelo da opção 7 (-Equipamento) e do da opção 17
      (-Analise): soma as contagens por nível dos dois resumos e aplica $Script:PesosSaude. A COBERTURA conta as fontes
      com prazo lidas (Consultada) das duas opções (5 + 5); a opção que não rodou conta como fontes não lidas. Sem
      nenhum modelo: Indice $null ("não avaliado"). Com cobertura parcial, "Bom" vira "Bom no que foi lido".
      Devolve {Indice, Faixa, Rotulo, Nivel, Contagens, FontesLidas, FontesTotal, Parcial, Opcoes, Cobertura, Texto}.
    #>
    param($Equipamento = $null, $Analise = $null)
    $P = $Script:PesosSaude
    $tot = @($Script:FontesEquipamento).Count + @($Script:FontesAnalise).Count
    $c = [ordered]@{ Falha = 0; Atencao = 0; Pendente = 0; SemDado = 0; Conforme = 0; Info = 0 }
    $lidas = 0; $opcoes = @()
    foreach ($par in @(@('7', $Equipamento), @('17', $Analise))) {
        $m = $par[1]
        if (-not $m) { continue }
        $opcoes += $par[0]
        $k = if ($m.Resumo) { $m.Resumo.Contagens } else { $null }
        if ($k) { foreach ($n in @($c.Keys)) { if ($k.PSObject.Properties[$n]) { $c[$n] += [int]$k.$n } } }
        if ($m.Fontes) { foreach ($f in @($m.Fontes.PSObject.Properties)) { if ($f.Value -and "$($f.Value.Estado)" -eq 'Consultada') { $lidas++ } } }
    }
    if (-not $opcoes.Count) {
        return [pscustomobject]@{ Indice = $null; Faixa = $null; Rotulo = 'não avaliado'; Nivel = 'NaoConsultado'; Contagens = [pscustomobject]$c; FontesLidas = 0; FontesTotal = $tot
            Parcial = $true; Opcoes = @(); Cobertura = 'rode as opções 7 e 17 (somente leitura)'; Texto = 'não avaliado — rode as opções 7 e 17 (somente leitura)' }
    }
    # a opção rodou mas NENHUMA fonte foi lida (tempo esgotado, sem privilégio, falha): sem número — "100" seria
    # "saudável" por falta de leitura
    if ($lidas -eq 0) {
        return [pscustomobject]@{ Indice = $null; Faixa = $null; Rotulo = 'não avaliado'; Nivel = 'SemDado'; Contagens = [pscustomobject]$c; FontesLidas = 0; FontesTotal = $tot
            Parcial = $true; Opcoes = $opcoes; Cobertura = ('nenhuma fonte lida (0 de {0})' -f $tot)
            Texto = ('não avaliado — nenhuma fonte foi lida (0 de {0}); veja os itens não verificados na opção {1}' -f $tot, ($opcoes -join ' e na ')) }
    }
    $i = 100 - $P.Falha * $c.Falha - $P.Atencao * $c.Atencao - $P.Pendente * $c.Pendente
    if ($c.Falha -gt 0) { $i = [Math]::Min($i, $P.TetoComFalha) }
    $i = [int][Math]::Max(0, $i)
    $faixa = if ($i -ge $P.FaixaBoa) { 'Bom' } elseif ($i -ge $P.FaixaAtencao) { 'Atencao' } else { 'Critico' }
    $parcial = $lidas -lt $tot
    $rotulo = switch ($faixa) { 'Bom' { if ($parcial) { 'Bom no que foi lido' } else { 'Bom' } } 'Atencao' { 'Atenção' } default { 'Crítico' } }
    # "Bom" só fica verde com a cobertura COMPLETA: no que foi lido, nível neutro (fonte não lida nunca vira OK)
    $nivel = switch ($faixa) { 'Bom' { if ($parcial) { 'Info' } else { 'Conforme' } } 'Atencao' { 'Atencao' } default { 'Falha' } }
    $falta = @(@('7', '17') | Where-Object { $opcoes -notcontains $_ })
    $cob = if ($parcial) { 'parcial: {0} de {1} fontes{2}' -f $lidas, $tot, $(if ($falta.Count) { ' (rode a opção {0})' -f ($falta -join ' e a ') } else { '' }) } else { 'completa: {0} de {0} fontes' -f $tot }
    if ($c.SemDado) { $cob += (' · {0} item(ns) não verificado(s)' -f $c.SemDado) }
    return [pscustomobject]@{ Indice = $i; Faixa = $faixa; Rotulo = $rotulo; Nivel = $nivel; Contagens = [pscustomobject]$c; FontesLidas = $lidas; FontesTotal = $tot
        Parcial = $parcial; Opcoes = $opcoes; Cobertura = $cob; Texto = ('{0}/100 · {1} · {2}' -f $i, $rotulo, $cob) }
}

function Get-ModeloSaudeAtual {
    <# LEITURA DO ESTADO (8.0.0): o índice com os modelos que as opções 7 e 17 guardaram nesta sessão (nada é consultado). #>
    return (Get-IndiceSaude -Equipamento $Script:Estado.Equipamento -Analise $Script:Estado.Analise)
}

function Get-SaudeSnapshot {
    <#
      LEITURA DO ESTADO (8.0.0, extraída de New-SnapshotExecucao): a seção Saude do snapshot — o índice da sessão
      (Get-ModeloSaudeAtual) quando há índice ou quando alguma das opções 7 e 17 rodou; $null sem elas e $null quando o
      índice não pode ser calculado (o snapshot nunca falha por causa dele).
    #>
    $sd = $null; try { $sd = Get-ModeloSaudeAtual } catch { <# sem índice calculável: a seção Saude fica nula #> }
    if ($sd -and ($null -ne $sd.Indice -or @($sd.Opcoes).Count)) { return $sd }
    return $null
}

# Guia das opções do menu Técnico (tecla "?"): o que faz, o que NÃO faz, tempo típico, risco e administrador.
# Risco: 'leitura' (somente leitura), 'baixo', 'medio' ou 'alto'. Os textos seguem as explicações do menu e o
# comportamento de cada executor; o executor continua com TODAS as próprias verificações.
$Script:GuiaOpcoes = @(
    [pscustomobject]@{ Numero = '1'; Grupo = 'Limpeza e manutenção'; Nome = 'Manutenção rápida'; Risco = 'baixo'; Tempo = 'minutos'
        Faz = 'Limpa o Temp do Windows, os temporários do usuário e o cache dos navegadores.'
        NaoFaz = 'Não mexe em contas, perfis nem documentos; senhas, cookies, favoritos e histórico dos navegadores são preservados.'
        Admin = 'não; sem administrador, o que exige privilégio fica de fora e vai para o relatório' }
    [pscustomobject]@{ Numero = '2'; Grupo = 'Limpeza e manutenção'; Nome = 'Manutenção completa'; Risco = 'medio'; Tempo = 'longo: de minutos a mais de 1 h'
        Faz = 'Servicing (CHKDSK /scan, DISM, SFC e componentes), limpeza e levantamento de perfis inativos.'
        NaoFaz = 'Não exclui contas nem perfis e nunca reinicia o computador.'
        Admin = 'para o servicing' }
    [pscustomobject]@{ Numero = '3'; Grupo = 'Limpeza e manutenção'; Nome = 'Limpar temporários'; Risco = 'baixo'; Tempo = 'minutos'
        Faz = 'Limpa o Temp do Windows, o Prefetch e os temporários do usuário.'
        NaoFaz = 'Não limpa navegadores nem mexe em documentos.'
        Admin = 'não; sem administrador, o que exige privilégio fica de fora e vai para o relatório' }
    [pscustomobject]@{ Numero = '4'; Grupo = 'Limpeza e manutenção'; Nome = 'Limpar navegadores'; Risco = 'baixo'; Tempo = 'minutos'
        Faz = 'Limpa o cache dos navegadores detectados.'
        NaoFaz = 'Senhas, cookies, favoritos, histórico, extensões, sessões e configurações são preservados.'
        Admin = 'não' }
    [pscustomobject]@{ Numero = '6'; Grupo = 'Diagnóstico'; Nome = 'Auditoria do sistema'; Risco = 'leitura'; Tempo = 'minutos'
        Faz = 'Levanta o estado da máquina em simulação forçada e grava o log e o relatório.'
        NaoFaz = 'Não altera nada.'
        Admin = 'não' }
    [pscustomobject]@{ Numero = '7'; Grupo = 'Diagnóstico'; Nome = 'Diagnóstico e detalhes'; Risco = 'leitura'; Tempo = 'até 1 a 2 min'
        Faz = 'Segurança (TPM, Secure Boot, certificados UEFI, BitLocker) e o equipamento: Windows, ficha, discos, dispositivos, rede, Entra ID e Intune, Windows Update e espaço do sistema.'
        NaoFaz = 'Não corrige nada nem atualiza certificados (isso é a opção 12).'
        Admin = 'não; o que exige privilégio aparece como "não verificado"' }
    [pscustomobject]@{ Numero = '9'; Grupo = 'Diagnóstico'; Nome = 'Simular operação'; Risco = 'leitura'; Tempo = 'minutos'
        Faz = 'Mostra o que a manutenção faria, com os resultados planejados separados dos realizados.'
        NaoFaz = 'Não altera arquivos, contas, perfis, Registro, serviços nem configurações.'
        Admin = 'não' }
    [pscustomobject]@{ Numero = '8'; Grupo = 'Sistema e segurança'; Nome = 'Sincronizar data e hora'; Risco = 'baixo'; Tempo = 'segundos'
        Faz = 'Sincroniza o relógio com a fonte de hora configurada (w32tm /resync /rediscover).'
        NaoFaz = 'Não troca os servidores de hora (só com ReconfigurarPeersNTP e sem GPO).'
        Admin = 'sim' }
    [pscustomobject]@{ Numero = '11'; Grupo = 'Sistema e segurança'; Nome = 'Verificar e reparar o Windows'; Risco = 'medio'; Tempo = 'longo: pode passar de 1 h'
        Faz = 'CHKDSK /scan, DISM RestoreHealth, SFC e análise e limpeza de componentes, em sequência.'
        NaoFaz = 'Nunca reinicia o computador nem interrompe o DISM ou o SFC por tempo.'
        Admin = 'sim' }
    [pscustomobject]@{ Numero = '12'; Grupo = 'Sistema e segurança'; Nome = 'Atualizar certificados UEFI'; Risco = 'alto'; Tempo = 'segundos; conclui no reinício'
        Faz = 'Pede a atualização dos certificados do Secure Boot pelo procedimento oficial da Microsoft, depois de revalidar política, Secure Boot e BitLocker.'
        NaoFaz = 'Não reinicia, não suspende o BitLocker e não altera o firmware; pedido registrado não é atualização concluída (confira com a opção 7).'
        Admin = 'sim' }
    [pscustomobject]@{ Numero = '14'; Grupo = 'Sistema e segurança'; Nome = 'Agendar reparo no próximo início'; Risco = 'medio'; Tempo = 'segundos; o reparo roda no próximo início'
        Faz = 'Marca o volume do Windows para verificação no próximo início (fsutil dirty set), com confirmação digitada.'
        NaoFaz = 'Não reinicia nem desmonta o volume.'
        Admin = 'sim' }
    [pscustomobject]@{ Numero = '5'; Grupo = 'Perfis de usuário'; Nome = 'Perfis inativos — políticas'; Risco = 'alto'; Tempo = 'minutos; a consulta ao AD tem prazo'
        Faz = 'Avalia as regras de perfis inativos e remove pela Local >180 dias e pela seleção SEM BACKUP, só com EXCLUIR <n>.'
        NaoFaz = 'Não faz backup. Administradores, contas de serviço e perfis de sistema ficam de fora.'
        Admin = 'sim' }
    [pscustomobject]@{ Numero = '13'; Grupo = 'Perfis de usuário'; Nome = 'Perfis SEM BACKUP — seleção'; Risco = 'alto'; Tempo = 'minutos'
        Faz = 'Lista os perfis elegíveis (uso local há 364 dias ou mais, ou 270 com a conta fora do AD) para remover SEM BACKUP, com plano final e EXCLUIR <n>.'
        NaoFaz = 'Não remove contas (só o perfil local), não encerra processos e preserva Entra ID, administradores e perfis de sistema.'
        Admin = 'sim' }
    [pscustomobject]@{ Numero = '15'; Grupo = 'Rede e impressão'; Nome = 'Rede'; Risco = 'baixo'; Tempo = 'segundos'
        Faz = 'Configuração das placas (IP, gateway, DNS e Wi-Fi), teste de conectividade e limpeza do cache de DNS.'
        NaoFaz = 'Não renova o IP nem redefine o Winsock (derrubaria o acesso remoto).'
        Admin = 'só para as ações com efeito' }
    [pscustomobject]@{ Numero = '16'; Grupo = 'Rede e impressão'; Nome = 'Impressão'; Risco = 'medio'; Tempo = 'segundos'
        Faz = 'Diagnóstico das impressoras e da fila, remoção de trabalhos travados e reinício do Spooler.'
        NaoFaz = 'Não instala nem remove impressoras ou drivers.'
        Admin = 'só para as ações com efeito' }
    [pscustomobject]@{ Numero = '17'; Grupo = 'Atendimento'; Nome = 'Análise de problemas'; Risco = 'leitura'; Tempo = 'até 25 s (em paralelo) ou 85 s'
        Faz = 'Eventos de 30 dias (desligamentos, telas azuis, hardware, disco, inicialização), aplicativos que pararam em 7 dias, desempenho em 5 s, proteção, energia, áudio, câmera e microfone; cada achado com a evidência e o que fazer.'
        NaoFaz = 'Não corrige nada: o "o que fazer" aponta a opção da ferramenta ou a tela do Windows.'
        Admin = 'não; o que exige privilégio aparece como "não verificado"' }
    [pscustomobject]@{ Numero = '18'; Grupo = 'Atendimento'; Nome = 'Programas e inicialização'; Risco = 'leitura'; Tempo = 'segundos'
        Faz = 'Programas instalados (da máquina e dos usuários carregados) e itens de inicialização com a classificação manter, pode desativar ou avaliar; exporta CSV na pasta de logs.'
        NaoFaz = 'Não desinstala nem desativa nada (desativar fica com o Gerenciador de Tarefas).'
        Admin = 'não' }
    [pscustomobject]@{ Numero = '19'; Grupo = 'Atendimento'; Nome = 'Atendimento'; Risco = 'leitura'; Tempo = 'segundos'
        Faz = 'Registra chamado, técnico e observação no relatório da sessão e mostra o histórico desta máquina pelos relatórios e logs anteriores da ferramenta.'
        NaoFaz = 'Não envia nada nem cria armazenamento novo: os dados ficam no relatório local.'
        Admin = 'não' }
    [pscustomobject]@{ Numero = '10'; Grupo = 'Configuração'; Nome = 'Configurações'; Risco = 'baixo'; Tempo = 'segundos'
        Faz = 'Mostra a configuração efetiva; o que a tela permite ligar vale só nesta sessão, com confirmação.'
        NaoFaz = 'Não executa manutenção.'
        Admin = 'não' }
    [pscustomobject]@{ Numero = '0'; Grupo = 'Configuração'; Nome = 'Sair'; Risco = 'leitura'; Tempo = 'segundos'
        Faz = 'Encerra e grava o relatório da sessão (HTML; JSON quando configurado ou com dados do atendimento).'
        NaoFaz = 'Não reinicia o computador.'
        Admin = 'não' }
)

function Get-RotuloRiscoGuia {
    <# PURA (8.0.0): marcador e nível (cor) do risco de uma opção do guia. #>
    param([string]$Risco)
    switch ($Risco) {
        'leitura' { return [pscustomobject]@{ Marcador = '[SOMENTE LEITURA]'; Nivel = 'Conforme' } }
        'baixo'   { return [pscustomobject]@{ Marcador = '[RISCO BAIXO]'; Nivel = 'Info' } }
        'medio'   { return [pscustomobject]@{ Marcador = '[RISCO MÉDIO]'; Nivel = 'Atencao' } }
        'alto'    { return [pscustomobject]@{ Marcador = '[RISCO ALTO]'; Nivel = 'Falha' } }
        default   { return [pscustomobject]@{ Marcador = '[--]'; Nivel = 'NaoConsultado' } }
    }
}

function Add-LinhasGuia {
    <#
      PURA (8.0.0): a tela do guia (tecla "?" no menu Técnico) — por grupo do menu, cada opção com o número, o nome e o
      marcador do risco e, abaixo, o que faz, o que NÃO faz, o tempo típico e se exige administrador. -Numero mostra
      só aquela opção ("?17"); número fora do guia: a mensagem e o guia inteiro.
    #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Guia = @(), [string]$Numero = '', [int]$Largura = 80)
    $sp = New-SegmentoTela ' ' 'Padrao'; $cz = 'DarkGray'
    $itens = @(@($Guia) | Where-Object { $_ })
    $um = @(if ("$Numero") { $itens | Where-Object { "$($_.Numero)" -eq "$Numero".Trim() } })
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Guia das opções' -Direita $(if ($um.Count) { 'opção ' + $um[0].Numero } else { '?N mostra uma opção' }) -Largura $Largura
    if ("$Numero" -and -not $um.Count) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto ('A opção "{0}" não está no guia; abaixo, todas.' -f "$Numero".Trim()) -Cor (Get-CorNivel 'Atencao') -Largura $Largura -Recuo 1 }
    $mostrar = if ($um.Count) { $um } else { $itens }
    $grupos = @(); foreach ($x in $mostrar) { if ($grupos -notcontains "$($x.Grupo)") { $grupos += "$($x.Grupo)" } }
    $rd = [Math]::Max(2, [Math]::Min(6, $Largura - 20))
    foreach ($g in $grupos) {
        if (-not $um.Count) { Add-LinhaTituloSecao -Destino $Destino -Titulo $g -Largura $Largura }
        foreach ($x in @($mostrar | Where-Object { "$($_.Grupo)" -eq $g })) {
            $r = Get-RotuloRiscoGuia "$($x.Risco)"
            Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ((Format-NumeroOpcaoTela "$($x.Numero)") + ' ') 'Cyan'), (New-SegmentoTela ("$($x.Nome)" + '  ') 'Padrao'), (New-SegmentoTela $r.Marcador (Get-CorNivel $r.Nivel))) -Texto '' -Largura $Largura -Recuo $rd
            foreach ($t in @(('Faz: ' + $x.Faz), ('Não faz: ' + $x.NaoFaz))) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela (' ' * $rd) 'Padrao') -Texto $t -Cor 'Padrao' -Largura $Largura -Recuo ($rd + 2) }
            Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela (' ' * $rd) 'Padrao') -Texto ('Tempo: {0} · Administrador: {1}' -f $x.Tempo, $x.Admin) -Cor $cz -Largura $Largura -Recuo ($rd + 2)
        }
    }
    Add-LinhaTela -Destino $Destino -Segmentos @()
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Cor $cz -Largura $Largura -Recuo 1 `
        -Texto 'O guia só explica: cada opção continua com as próprias confirmações e travas. Leitura rápida dos sinais e dos limites: GUIA-DO-ANALISTA.md, na pasta da ferramenta.'
}

function Show-GuiaOpcoes {
    <# TELA (8.0.0): o guia das opções (Add-LinhasGuia) com o cabeçalho das telas secundárias. -Numero: só uma opção. #>
    param([string]$Numero = '')
    if ($Silencioso) { return }
    Show-Cabecalho
    $l = New-Object System.Collections.ArrayList
    Add-LinhasGuia -Destino $l -Guia $Script:GuiaOpcoes -Numero $Numero -Largura (Get-DimensoesConsole).Largura
    Write-LinhasTela -Linhas $l
}
