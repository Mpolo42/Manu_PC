# Manutenção Windows Unificada — módulo ManutencaoWindows
# 29b-Atendimento
# 8.0.0 — novo: a opção 19 (Atendimento) — os dados do atendimento (chamado, técnico e observação) guardados na
# SESSÃO e levados ao relatório, e o HISTÓRICO desta máquina lido dos relatórios JSON e dos logs que a ferramenta já
# grava na pasta de logs (o usuário decidiu em 03/12 não criar um armazenamento novo). Ideia do StationCare
# Enterprise e do painel-suporte-ti, sem código copiado. Carregado pelo ManutencaoWindows.psm1 (ou por dot-source
# nos testes). Só definições.

# =============================================================================
#  SEÇÃO 29b — ATENDIMENTO E HISTÓRICO (8.0.0)
#  Nada é enviado nem gravado aqui: o atendimento fica em $Script:Estado.Atendimento e sai no relatório da sessão
#  (com ele, o JSON e o HTML são publicados mesmo sem -RelatorioJson/-RelatorioHtml); o histórico só LÊ arquivos da
#  própria ferramenta (nome no padrão Manutencao_Windows_*), sem recursão, com teto de arquivos e de tamanho.
#  Telemetria: Chamado, Tecnico e Observacao são campos de identidade (saem como pseudônimo).
# =============================================================================

$Script:LimitesAtendimento = [pscustomobject]@{
    Chamado       = 40     # caracteres
    Tecnico       = 60
    Observacao    = 300
    Historico     = 10     # sessões anteriores na tela
    ArquivosLidos = 30     # relatórios e logs mais recentes lidos (cada tipo)
    JsonMaxBytes  = 20971520   # 20 MB: relatório maior que isso não é lido
}

function ConvertTo-TextoAtendimento {
    <# PURA (8.0.0): texto digitado para o atendimento — caracteres de controle viram espaço, espaços repetidos viram um, sem espaço nas pontas e no máximo -Maximo caracteres. #>
    param([string]$Texto, [int]$Maximo = 60)
    $t = "$Texto" -replace '[\x00-\x1F\x7F]+', ' '
    $t = ($t -replace '\s{2,}', ' ').Trim()
    if ($Maximo -gt 0 -and $t.Length -gt $Maximo) { $t = $t.Substring(0, $Maximo).TrimEnd() }
    return $t
}

function New-Atendimento {
    <#
      PURA (8.0.0): os dados do atendimento a partir do que foi digitado (ConvertTo-TextoAtendimento com os limites de
      $Script:LimitesAtendimento) e de "agora" (-AgoraUtc). Tudo vazio = $null (nada registrado).
    #>
    param([string]$Chamado = '', [string]$Tecnico = '', [string]$Observacao = '', [datetime]$AgoraUtc)
    $L = $Script:LimitesAtendimento
    $c = ConvertTo-TextoAtendimento -Texto $Chamado -Maximo $L.Chamado
    $t = ConvertTo-TextoAtendimento -Texto $Tecnico -Maximo $L.Tecnico
    $o = ConvertTo-TextoAtendimento -Texto $Observacao -Maximo $L.Observacao
    if (-not $c -and -not $t -and -not $o) { return $null }
    return [pscustomobject][ordered]@{ Chamado = $(if ($c) { $c } else { $null }); Tecnico = $(if ($t) { $t } else { $null }); Observacao = $(if ($o) { $o } else { $null })
        RegistradoEmUtc = $AgoraUtc.ToUniversalTime().ToString('o', [Globalization.CultureInfo]::InvariantCulture) }
}

function Read-DadosAtendimento {
    <#
      INTERATIVO (8.0.0): pergunta chamado, técnico e observação, mostrando o valor atual — ENTER mantém, "-" apaga.
      Fim da entrada (EOF) = cancela sem mudar nada. Guarda o resultado em $Script:Estado.Atendimento (New-Atendimento)
      e registra no log SÓ quais campos foram preenchidos (os valores ficam no relatório local). Devolve o atendimento.
    #>
    $a = $Script:Estado.Atendimento
    $L = $Script:LimitesAtendimento
    $novo = [ordered]@{}
    foreach ($c in @(@('Chamado', 'Chamado', $L.Chamado), @('Tecnico', 'Técnico', $L.Tecnico), @('Observacao', 'Observação', $L.Observacao))) {
        $atual = if ($a -and $a.($c[0])) { "$($a.($c[0]))" } else { '' }
        Write-Host (' {0} (até {1} caracteres{2}): ' -f $c[1], $c[2], $(if ($atual) { '; ENTER mantém "{0}", "-" apaga' -f $atual } else { '' })) -ForegroundColor Cyan -NoNewline
        $v = Read-OpcaoOperador
        if ($null -eq $v) { Write-Log 'Atendimento: fim da entrada do operador; dados do atendimento NÃO alterados.' 'INFO' -SemConsole; return $a }
        $novo[$c[0]] = if ($v -eq '-') { '' } elseif ($v -eq '') { $atual } else { $v }
    }
    $r = New-Atendimento -Chamado $novo.Chamado -Tecnico $novo.Tecnico -Observacao $novo.Observacao -AgoraUtc (Get-RelogioParedeUtc)
    $Script:Estado.Atendimento = $r
    Write-Log ('Atendimento: dados {0} nesta sessão (chamado: {1}; técnico: {2}; observação: {3}); o relatório da sessão os leva.' -f $(if ($r) { 'registrados' } else { 'apagados' }),
        $(if ($r -and $r.Chamado) { 'sim' } else { 'não' }), $(if ($r -and $r.Tecnico) { 'sim' } else { 'não' }), $(if ($r -and $r.Observacao) { 'sim' } else { 'não' })) 'INFO'
    return $r
}

function Test-AtendimentoRegistrado {
    <# LEITURA DO ESTADO (8.0.0): há dados de atendimento nesta sessão? Com eles, o JSON e o HTML da sessão são publicados mesmo sem pedido (E11). #>
    return [bool]($Script:Estado -and $Script:Estado.Contains('Atendimento') -and $Script:Estado.Atendimento)
}

function ConvertTo-DataHistorico {
    <# PURA (8.0.0): data e hora de um texto ISO ("2026-12-08T14:20:31-03:00") ou do carimbo do log ("2026-12-08_142031") em "2026-12-08 14:20"; outro formato = ''. #>
    param([string]$Texto)
    $m = [regex]::Matches("$Texto".Trim(), '^(\d{4}-\d{2}-\d{2})[T _](\d{2}):?(\d{2})')
    if (-not $m.Count) { return '' }
    return ('{0} {1}:{2}' -f $m[0].Groups[1].Value, $m[0].Groups[2].Value, $m[0].Groups[3].Value)
}

function ConvertFrom-RelatorioHistorico {
    <#
      PURA (8.0.0): uma sessão do histórico a partir de um relatório JSON publicado (já convertido em objeto) —
      quando, versão, resultado, código de saída, tarefas, o atendimento e o índice de saúde (8.0.0+). Relatório sem
      RunId = $null (não é da ferramenta).
    #>
    param($Relatorio, [string]$Arquivo = '')
    if (-not $Relatorio -or -not $Relatorio.PSObject.Properties['RunId'] -or -not "$($Relatorio.RunId)") { return $null }
    $at = if ($Relatorio.PSObject.Properties['Atendimento']) { $Relatorio.Atendimento } else { $null }
    $sd = if ($Relatorio.PSObject.Properties['Saude']) { $Relatorio.Saude } else { $null }
    $tar = @(if ($Relatorio.PSObject.Properties['Tarefas']) { @($Relatorio.Tarefas) | Where-Object { "$_" } | ForEach-Object { "$_" } })
    return [pscustomobject]@{
        Quando = (ConvertTo-DataHistorico "$($Relatorio.Inicio)"); RunId = "$($Relatorio.RunId)"; Versao = "$($Relatorio.Versao)"; Status = "$($Relatorio.Status)"
        CodigoSaida = $(if ($Relatorio.PSObject.Properties['ExitCode'] -and $null -ne $Relatorio.ExitCode) { [int]$Relatorio.ExitCode } else { $null })
        Tarefas = ($tar -join ', '); Chamado = $(if ($at -and $at.Chamado) { "$($at.Chamado)" } else { '' }); Tecnico = $(if ($at -and $at.Tecnico) { "$($at.Tecnico)" } else { '' })
        Saude = $(if ($sd -and $null -ne $sd.Indice) { '{0}/100' -f $sd.Indice } else { '' }); Fonte = 'relatório'; Arquivo = $Arquivo
    }
}

function ConvertFrom-LogHistorico {
    <#
      PURA (8.0.0): uma sessão do histórico a partir do NOME de um log (Manutencao_Windows_<carimbo>_<RunId>.log) e das
      últimas linhas dele: o resultado e o código de saída do relatório final ("Resultado ....: ", "Código de saída
      ....: "). Log sem relatório final = sessão interrompida ou ainda aberta. Nome fora do padrão = $null.
    #>
    param([string]$Nome, [string[]]$Linhas = @())
    $m = [regex]::Matches("$Nome", '^Manutencao_Windows_(\d{4}-\d{2}-\d{2}_\d{6})_([0-9A-Fa-f]+)\.log$')
    if (-not $m.Count) { return $null }
    $st = ''; $cod = $null
    foreach ($l in @($Linhas)) {
        $r = [regex]::Matches("$l", 'Resultado \.+:\s*(?:\[[^\]]*\]\s*)?(.+?)\s*$'); if ($r.Count) { $st = $r[0].Groups[1].Value }
        $c = [regex]::Matches("$l", 'Código de saída \.+:\s*(\d+)'); if ($c.Count) { $cod = [int]$c[0].Groups[1].Value }
    }
    return [pscustomobject]@{
        Quando = (ConvertTo-DataHistorico $m[0].Groups[1].Value); RunId = $m[0].Groups[2].Value.ToUpperInvariant(); Versao = ''; Status = $(if ($st) { $st } else { 'sem relatório final (interrompida ou aberta)' })
        CodigoSaida = $cod; Tarefas = ''; Chamado = ''; Tecnico = ''; Saude = ''; Fonte = 'log'; Arquivo = $Nome
    }
}

function Get-ModeloHistorico {
    <#
      PURA (8.0.0): o histórico da máquina — as sessões (relatório e log da MESMA sessão contam uma vez: vale o
      relatório), da mais recente para a mais antiga, até -Maximo. Devolve {Lido, Pasta, Total, Itens, Erros}.
    #>
    param([object[]]$Entradas = @(), [int]$Maximo = 10, [bool]$Lido = $true, [string]$Pasta = '', [object[]]$Erros = @())
    $porRun = @{}
    foreach ($e in @(@($Entradas) | Where-Object { $_ -and $_.RunId })) {
        $k = "$($e.RunId)".ToUpperInvariant()
        if (-not $porRun.ContainsKey($k) -or ($porRun[$k].Fonte -eq 'log' -and $e.Fonte -eq 'relatório')) { $porRun[$k] = $e }
    }
    $todas = @(@($porRun.Values) | Sort-Object -Property @{ Expression = 'Quando'; Descending = $true }, @{ Expression = 'RunId' })
    return [pscustomobject]@{ Lido = $Lido; Pasta = $Pasta; Total = $todas.Count; Itens = @($todas | Select-Object -First $Maximo); Erros = @(@($Erros) | Where-Object { "$_" }) }
}

function Read-HistoricoMaquina {
    <#
      EFEITO (somente leitura; 8.0.0): lê o histórico desta máquina na pasta de logs (-Pasta; não recursivo) — os
      relatórios Manutencao_Windows_<RunId>.json mais recentes (até $Script:LimitesAtendimento.ArquivosLidos, cada um
      até JsonMaxBytes; de OUTRO computador ficam de fora) e, das sessões sem relatório, as últimas linhas do log. A
      sessão atual (-RunIdAtual) fica de fora. Devolve o modelo de Get-ModeloHistorico.
    #>
    param([string]$Pasta, [string]$RunIdAtual = '', [string]$Computador = '')
    $L = $Script:LimitesAtendimento
    if (-not $Pasta -or -not (Test-Path -LiteralPath $Pasta -PathType Container)) { return (Get-ModeloHistorico -Lido $false -Pasta $Pasta -Erros @('pasta de logs indisponível')) }
    $erros = New-Object System.Collections.ArrayList; $ent = New-Object System.Collections.ArrayList
    $arqs = @()
    try { $arqs = @(Get-ChildItem -LiteralPath $Pasta -File -Force -ErrorAction Stop | Where-Object { $_.Name -match '^Manutencao_Windows_.+\.(json|log)$' }) }
    catch { return (Get-ModeloHistorico -Lido $false -Pasta $Pasta -Erros @("$($_.Exception.Message)")) }
    $pj = @{ ErrorAction = 'Stop' }; if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $pj.DateKind = 'String' }   # PS 7: datas continuam texto
    $runsComRelatorio = @{}
    foreach ($f in @($arqs | Where-Object { $_.Name -match '^Manutencao_Windows_[0-9A-Fa-f]+\.json$' } | Sort-Object -Property LastWriteTime -Descending | Select-Object -First $L.ArquivosLidos)) {
        if ($RunIdAtual -and $f.Name -ieq ('Manutencao_Windows_{0}.json' -f $RunIdAtual)) { continue }
        if ($f.Length -gt $L.JsonMaxBytes) { [void]$erros.Add(('{0}: maior que {1} (não lido)' -f $f.Name, (Format-Bytes $L.JsonMaxBytes))); continue }
        try {
            $o = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json @pj
            if ($Computador -and $o.PSObject.Properties['Computador'] -and "$($o.Computador)" -and "$($o.Computador)" -ine $Computador) { continue }   # relatório de outro computador (pasta compartilhada)
            $x = ConvertFrom-RelatorioHistorico -Relatorio $o -Arquivo $f.Name
            if ($x) { [void]$ent.Add($x); $runsComRelatorio["$($x.RunId)".ToUpperInvariant()] = $true }
        } catch { [void]$erros.Add(('{0}: {1}' -f $f.Name, $_.Exception.Message)) }
    }
    foreach ($f in @($arqs | Where-Object { $_.Name -like '*.log' } | Sort-Object -Property LastWriteTime -Descending | Select-Object -First $L.ArquivosLidos)) {
        $m = [regex]::Matches($f.Name, '_([0-9A-Fa-f]+)\.log$'); $run = if ($m.Count) { $m[0].Groups[1].Value.ToUpperInvariant() } else { '' }
        if (-not $run -or ($RunIdAtual -and $run -eq "$RunIdAtual".ToUpperInvariant()) -or $runsComRelatorio.ContainsKey($run)) { continue }
        try { $x = ConvertFrom-LogHistorico -Nome $f.Name -Linhas @(Get-Content -LiteralPath $f.FullName -Tail 120 -Encoding UTF8 -ErrorAction Stop); if ($x) { [void]$ent.Add($x) } }
        catch { [void]$erros.Add(('{0}: {1}' -f $f.Name, $_.Exception.Message)) }
    }
    return (Get-ModeloHistorico -Entradas @($ent) -Maximo $L.Historico -Lido $true -Pasta $Pasta -Erros @($erros))
}

function Add-LinhasAtendimento {
    <#
      PURA (8.0.0): a tela da opção 19 — os dados do atendimento desta sessão (ou como registrá-los), as opções do
      submenu e o histórico desta máquina (data, resultado, código de saída, versão, chamado e técnico de cada sessão
      anterior). Leitura que falhou = "não verificado", nunca "sem histórico". O histórico fica em
      Add-LinhasHistoricoAtendimento.
    #>
    param([System.Collections.ArrayList]$Destino, $Atendimento = $null, $Historico = $null, [int]$Largura = 80, [string]$Mensagem = '')
    $sp = New-SegmentoTela ' ' 'Padrao'; $cz = 'DarkGray'
    $campo = { param([string]$Rotulo, [string]$Valor)
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ($Rotulo.PadRight(12)) 'Cyan')) -Texto $(if ($Valor) { $Valor } else { '—' }) -Cor $(if ($Valor) { 'Padrao' } else { $cz }) -Largura $Largura -Recuo 13 }
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Atendimento' -Direita $(if ($Atendimento) { 'registrado nesta sessão' } else { 'nenhum dado registrado' }) -CorDireita $(if ($Atendimento) { Get-CorNivel 'Conforme' } else { 'Padrao' }) -Largura $Largura
    & $campo 'Chamado' "$(if ($Atendimento) { $Atendimento.Chamado })"
    & $campo 'Técnico' "$(if ($Atendimento) { $Atendimento.Tecnico })"
    & $campo 'Observação' "$(if ($Atendimento) { $Atendimento.Observacao })"
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Cor $cz -Largura $Largura -Recuo 1 -Texto 'Os dados vão para o relatório da sessão (JSON e HTML, publicados ao sair mesmo sem pedido). Nada é enviado.'
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Opções' -Largura $Largura
    foreach ($o in @(@('1', 'Registrar ou alterar chamado, técnico e observação'), @('2', 'Ler o histórico de novo'), @('0', 'Voltar ao menu'))) {
        Add-LinhaTela -Destino $Destino -Segmentos @($sp, (New-SegmentoTela ((Format-NumeroOpcaoTela $o[0]) + ' ') 'Cyan'), (New-SegmentoTela $o[1] 'Padrao'))
    }
    Add-LinhasHistoricoAtendimento -Destino $Destino -Historico $Historico -Largura $Largura
    if ($Mensagem) { Add-LinhaTela -Destino $Destino -Segmentos @(); Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $Mensagem -Cor (Get-CorNivel 'Atencao') -Largura $Largura -Recuo 1 }
}

function Add-LinhasHistoricoAtendimento {
    <#
      PURA (8.0.0, extraída de Add-LinhasAtendimento): a seção "Histórico desta máquina" da opção 19 — cada sessão
      anterior com a data, o resultado (código 0 com "avisos", "parcial" ou "pendente" não fica verde), o código de
      saída, a versão, o chamado, o técnico, a saúde e as tarefas; "não verificado" quando a leitura falhou e a pasta
      lida no fim.
    #>
    param([System.Collections.ArrayList]$Destino, $Historico = $null, [int]$Largura = 80)
    $sp = New-SegmentoTela ' ' 'Padrao'; $cz = 'DarkGray'
    $h = $Historico
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Histórico desta máquina' -Direita $(if ($h -and $h.Lido) { '{0} sessão(ões) anterior(es)' -f $h.Total } else { '' }) -Largura $Largura
    if (-not $h) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'histórico não lido nesta tela' -Cor $cz -Largura $Largura -Recuo 1 }
    elseif (-not $h.Lido) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela '[SEM DADO] ' (Get-CorNivel 'SemDado'))) -Texto ('histórico não verificado — {0}' -f $(if (@($h.Erros).Count) { @($h.Erros)[0] } else { 'pasta de logs indisponível' })) -Largura $Largura -Recuo 12 }
    elseif (-not @($h.Itens).Count) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'nenhuma sessão anterior na pasta de logs desta máquina' -Cor $cz -Largura $Largura -Recuo 1 }
    else {
        foreach ($x in @($h.Itens)) {
            $ok = ($null -ne $x.CodigoSaida -and [int]$x.CodigoSaida -eq 0)
            # código 0 com resultado "com avisos", "parcial" ou "pendente" não fica verde
            $niv = if ($null -eq $x.CodigoSaida) { 'SemDado' } elseif (-not $ok -or "$($x.Status)" -match '(?i)aviso|parcial|pendente') { 'Atencao' } else { 'Conforme' }
            $extra = @(@(if ($x.Versao) { 'v' + $x.Versao }) + @(if ($x.Chamado) { 'chamado ' + $x.Chamado }) + @(if ($x.Tecnico) { 'técnico ' + $x.Tecnico }) + @(if ($x.Saude) { 'saúde ' + $x.Saude }))
            Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ("$($x.Quando)".PadRight(17)) 'Cyan'), (New-SegmentoTela ($Script:PainelMarcadores[$niv] + ' ') (Get-CorNivel $niv))) `
                -Texto ('{0}{1}{2}' -f $x.Status, $(if ($null -ne $x.CodigoSaida) { ' · código {0}' -f $x.CodigoSaida } else { '' }), $(if ($extra.Count) { ' · ' + ($extra -join ' · ') } else { '' })) -Largura $Largura -Recuo 19
            if ($x.Tarefas) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela (' ' * 19) 'Padrao') -Texto ('tarefas: ' + $x.Tarefas) -Cor $cz -Largura $Largura -Recuo 19 }
        }
        if ($h.Total -gt @($h.Itens).Count) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto ('e mais {0} sessão(ões) mais antiga(s) na pasta de logs' -f ($h.Total - @($h.Itens).Count)) -Cor $cz -Largura $Largura -Recuo 1 }
        if (@($h.Erros).Count) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto ('{0} arquivo(s) não lido(s): {1}' -f @($h.Erros).Count, @($h.Erros)[0]) -Cor (Get-CorNivel 'SemDado') -Largura $Largura -Recuo 1 }
    }
    if ($h -and $h.Pasta) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto ('Lido de: {0} (só arquivos da ferramenta; logs de outra pasta não entram).' -f $h.Pasta) -Cor $cz -Largura $Largura -Recuo 1 }
}

function Show-MenuAtendimento {
    <#
      TELA (8.0.0): submenu da opção 19 — mostra o atendimento e o histórico (lido ao entrar e no item 2) e despacha:
      1 registra ou altera os dados (Read-DadosAtendimento), 2 lê o histórico de novo, 0 ou ENTER volta. Fim da
      entrada (EOF) volta, como nos outros submenus.
    #>
    $hist = $null
    try { $hist = Read-HistoricoMaquina -Pasta $Script:Estado.PastaLogEfetiva -RunIdAtual $Script:Estado.RunId -Computador $env:COMPUTERNAME }
    catch { $hist = Get-ModeloHistorico -Lido $false -Pasta "$($Script:Estado.PastaLogEfetiva)" -Erros @("$($_.Exception.Message)") }
    Write-Log ('Atendimento: histórico {0} ({1} sessão(ões) anterior(es)).' -f $(if ($hist.Lido) { 'lido' } else { 'NÃO lido' }), $hist.Total) 'INFO' -SemConsole
    $msg = $null
    while ($true) {
        if (-not $Silencioso) { try { Clear-Host } catch { <# host sem console: a tela segue abaixo da anterior #> } }
        $l = New-Object System.Collections.ArrayList
        Add-LinhasAtendimento -Destino $l -Atendimento $Script:Estado.Atendimento -Historico $hist -Largura (Get-DimensoesConsole).Largura -Mensagem $msg
        $op = Read-OpcaoSubmenu -Linhas $l
        $msg = $null
        if ($null -eq $op) { return }   # fim da entrada: volta, como ENTER
        switch ($op) {
            '1' { $null = Read-DadosAtendimento }
            '2' { try { $hist = Read-HistoricoMaquina -Pasta $Script:Estado.PastaLogEfetiva -RunIdAtual $Script:Estado.RunId -Computador $env:COMPUTERNAME } catch { $msg = 'O histórico não pôde ser lido: ' + $_.Exception.Message } }
            '0' { return }
            ''  { return }
            default { $msg = ("Opção inválida: '{0}'. Digite 0 a 2." -f (Format-OpcaoDigitada $op)) }
        }
    }
}

function ConvertTo-AtendimentoRelatorio {
    <# PURA (8.0.0): a seção Atendimento do snapshot (esquema 7) e do JSON — chamado, técnico, observação e quando foram registrados. Sem atendimento: $null. #>
    param($Atendimento)
    if (-not $Atendimento) { return $null }
    return [pscustomobject][ordered]@{ Chamado = $Atendimento.Chamado; Tecnico = $Atendimento.Tecnico; Observacao = $Atendimento.Observacao; RegistradoEmUtc = $Atendimento.RegistradoEmUtc }
}
