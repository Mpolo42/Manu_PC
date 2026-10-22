# Manutenção Windows Unificada — módulo ManutencaoWindows
# 14-Tela-Primitivas
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.
# 7.9.1 — era 14-Interfaces; dividido por responsabilidade: aqui as constantes e as
# PRIMITIVAS puras da tela; modelos em 14b, renderizadores em 14c, console em 14d,
# menus em 14e e configurações em 14f (definições só MOVIDAS: texto idêntico ao da 7.9.0).

# =============================================================================
#  SEÇÃO 14 — INTERFACES INTERATIVAS
# =============================================================================

# -----------------------------------------------------------------------------
# rc2 — TELA PRINCIPAL EM TRÊS CAMADAS
#   1. COLETA ........ Start-SystemDiagnostics (opção 7 / preparação inicial)
#                      grava $Script:Estado.Seguranca com metadados. Só a
#                      coleta consulta o Windows.
#   2. MODELO ........ Get-ModeloCabecalho, Get-ModeloPainel e
#                      Get-ModeloMenuTecnico: funções PURAS que transformam o
#                      estado em itens com nível (Conforme, Atencao, Pendente,
#                      Falha, NaoConsultado, Info, Neutro) e texto curto.
#                      Desconhecido NUNCA vira Conforme.
#   3. RENDERIZAÇÃO .. Add-Linhas* e Format-TelaPrincipal: funções PURAS que
#                      recebem modelos, largura e altura e devolvem linhas
#                      (segmentos texto + cor). Sem CIM, Registro, TPM,
#                      serviços, NTP, tarefas agendadas, $Host ou estado
#                      global — Tools\Test-Pacote.ps1 (grupo PUREZA) verifica
#                      pelo parser.
#   Só Get-DimensoesConsole, Write-LinhasTela e Show-* tocam o console.
#   Marcadores ASCII ([OK], [AVISO], ...) sempre acompanham a cor: nenhuma
#   informação depende só da cor e nenhum código ANSI é emitido.
# -----------------------------------------------------------------------------

$Script:PainelCacheAntigoSeg = 1800   # consulta com mais de 30 min aparece como ANTIGA
$Script:TelaLarguraMinima = 40     # rc3 — menor largura com layout normal; abaixo, layout 'Minima' na largura real
$Script:TelaLarguraAbsoluta = 20   # rc3 — abaixo disto não há desenho sem dobrar linhas
$Script:PainelMarcadores = @{ Conforme = '[OK]'; Anterior = '[ANTERIOR]'; Atencao = '[AVISO]'; Pendente = '[PENDENTE]'; Falha = '[FALHA]'; SemDado = '[SEM DADO]'; NaoConsultado = '[--]'; Info = '[INFO]'; Neutro = '' }
# rc3 — 'Padrao' = cor de primeiro plano do TEMA do console (Write-Host sem
# -ForegroundColor): texto de leitura continua legível em tema claro, onde
# White/Gray forçados somem no fundo. Cor só reforça; o estado está no texto.
$Script:PainelCores = @{ Conforme = 'Green'; Anterior = 'Padrao'; Atencao = 'Yellow'; Pendente = 'Yellow'; Falha = 'Red'; SemDado = 'Yellow'; NaoConsultado = 'Padrao'; Info = 'Padrao'; Neutro = 'Padrao'; Estrutura = 'Cyan' }
# Funções de MODELO e RENDERIZAÇÃO que precisam ser puras. Fonte única para
# Tools\Test-Pacote.ps1 (grupo PUREZA) e Tests\Invoke-TestesPainel.ps1 (W4):
# só podem chamar umas às outras, Format-Bytes e cmdlets de pipeline; nada de
# $Host nem de $Script:Estado/Config/Ambiente.
$Script:FuncoesPurasTela = @('New-SegmentoTela', 'Get-TextoLinhaTela', 'Get-CorNivel', 'Format-IdadeTexto', 'Split-TextoPainel', 'ConvertTo-MotivosCurtos',
    'ConvertTo-TextoSimNao', 'Get-ModeloPainel', 'Get-ModeloCabecalho', 'Get-ModeloMenuTecnico', 'Add-LinhaTela', 'Add-LinhasQuebradas', 'Add-LinhaFluida',
    'Add-LinhasCabecalho', 'Add-LinhasPainel', 'Add-CelulasItemMenu', 'Add-LinhasMenu', 'Format-TelaPrincipal', 'Add-LinhasDetalhes', 'Add-LinhasExplicacao',
    'Get-FontesDiagnostico', 'Get-StatusAgregadoDiagnostico', 'Get-FonteDoInventario', 'Get-NomesFontesInventario', 'ConvertTo-DimensoesConsole', 'Get-CorParaFundo',
    'Get-DescontinuidadeRelogio', 'Get-AvaliacaoMedicaoDesvio', 'ConvertTo-IdentidadeSessao', 'Get-ModeloIdentidade', 'Add-LinhasIdentidade', 'Get-LarguraExibicao',
    # rc6 — contexto da identidade, paginação e decisões puras da política AD
    'Get-ModeloContextoIdentidade', 'Add-LinhasContexto', 'Split-TelaEmPaginas', 'Get-LimiteInatividadeMesesUtc', 'ConvertFrom-FileTimeAD',
    'Get-AvaliacaoUsoLocalLimite', 'Get-AvaliacaoAtividadeAD', 'ConvertTo-ResumoEvidenciaAD', 'Get-StatusConsultaAD',
    # rc7 — separador discreto da tela
    'Add-LinhaSeparadora',
    # rc8 — privilégio administrativo no AD (decisão pura)
    'ConvertTo-PrivilegioAdminCount', 'Get-AvaliacaoPrivilegioAD', 'Test-PrecisaPrivilegioAD',
    # rc8 — IP no cabeçalho
    'ConvertTo-CampoIP',
    # 7.5 — decisão ÚNICA das políticas de perfis, autorização por regra, plano,
    # tabela de candidatos, painel/submenu de políticas, paginação e contraste
    'Get-AutorizacaoRegra', 'ConvertTo-RegraPerfil', 'Get-AvaliacaoUsoLocal', 'Get-DecisaoPoliticaPerfil', 'Get-MotivosTemporaisRegra',
    'ConvertTo-ItemPlano', 'Get-ContadoresPlano', 'Get-ContadoresAlvosExclusao', 'Get-TextoTotaisSelecao', 'Get-ItensOrdenadosPlano', 'ConvertTo-TextoDataTabela', 'Get-TextoEstadoItem',
    'Add-LinhasTabelaPerfis', 'Add-LinhasPlanoExclusao', 'Split-LinhasEmPaginas', 'Get-ResumoPlanoTexto',
    'Get-ModeloPoliticas', 'Add-LinhasPoliticas', 'Add-LinhasMenuPoliticas', 'Get-RazaoContraste', 'Get-MapaCores',
    # 7.9 — seleção sem backup: decisão, presença no AD, orçamento, inventário, modelo (leitura) e tela do seletor
    'Get-DecisaoSelecaoSemBackup', 'Get-AvaliacaoPresencaAD', 'Get-TimeoutEtapaAD', 'Merge-InventarioPerfis', 'ConvertTo-CaminhoCanonicoPerfil',
    'Get-CategoriaOmissaoSelecao', 'ConvertTo-ItemSelecao', 'ConvertTo-ItemSelecaoInventario', 'Get-ContadoresSelecao', 'Get-StatusPresencaRodada',
    'New-ModeloSelecao', 'Test-ItemSelecionavel', 'Get-ItensVisiveisSelecao', 'Get-ItensSelecionados', 'Get-MotivosProcessoSelecao', 'Expand-ComandoSelecao',
    'Get-TextoPresencaCurto', 'Get-MarcadorSelecao', 'Get-FonteCurtaUsoLocal', 'Format-CelulaTela', 'Add-LinhasSeletorSemBackup',
    'Add-LinhasDetalheItemSelecao', 'Add-LinhasPlanoSelecao',
    # 7.10 — parser único da seleção (F4), resultado tipado da exclusão (F3), presença/inventário (F1/F2) e efeito parcial
    'ConvertFrom-TextoSelecao', 'Get-IntegridadeAlvoInventario', 'New-ResultadoExclusaoAlvo', 'Set-EtapaExclusao', 'ConvertTo-ResumoResultadoExclusao',
    'Get-DesfechoAlvoExclusao', 'Get-TextoEfeitoParcial', 'Get-ModeloRelatorioFinal', 'ConvertTo-TextoEtapasExclusao', 'Get-MotivosEtapasExclusao',
    # 7.11 — projeção central do resultado (Q4/Q5), última consulta AD (Q6) e fotografias do perfil (Q2)
    'Get-ProjecaoAlvoExclusao', 'Get-ResumoEfeitosAlvos', 'Get-ModeloUltimaConsultaAD', 'Get-DivergenciasPerfilAtual',
    # 7.12 — textos puros do efeito do módulo (N3) e da pós-condição (N1/N2), chamados pelo console, pelo HTML e pela seleção
    'Get-TextoEfeitoModulo', 'Get-TextoPosCondicaoPerfil',
    # 7.3.0 — projeções de leitura do relatório; preservam o histórico original
    'Get-PlanosUnicosRelatorio', 'Get-PendenciasRelatorio')

function New-SegmentoTela {
    <# PURA: um trecho de linha (texto + cor do console). #>
    param([string]$Texto, [string]$Cor = 'Padrao')
    return [pscustomobject]@{ T = $Texto; C = $Cor }
}

function Get-TextoLinhaTela {
    <# PURA: texto de uma linha renderizada (medição e transcrições). #>
    param($Linha)
    return (-join @(@($Linha) | ForEach-Object { if ($null -ne $_) { $_.T } }))
}

function Get-CorNivel {
    <# PURA: cor do console para um nível do modelo. #>
    param([string]$Nivel)
    $c = $Script:PainelCores[$Nivel]
    if ($c) { return $c }
    return 'Padrao'
}

function Format-IdadeTexto {
    <# PURA: idade (segundos do relógio monotônico) em texto curto. #>
    param([double]$Segundos)
    if ($Segundos -lt 0) { return 'horário inconsistente' }
    if ($Segundos -lt 60) { return 'há menos de 1 min' }
    $min = [int][Math]::Floor($Segundos / 60)
    if ($min -lt 60) { return ('há {0} min' -f $min) }
    $h = [int][Math]::Floor($min / 60); $r = $min % 60
    if ($h -lt 24) { if ($r -gt 0 -and $h -lt 6) { return ('há {0} h {1} min' -f $h, $r) }; return ('há {0} h' -f $h) }
    return ('há {0} d' -f [int][Math]::Floor($h / 24))
}

function Get-LarguraExibicao {
    <#
      PURA (rc4): colunas que o texto ocupa no console. Caracteres largos do
      Leste Asiático (CJK, Hangul, formas de largura total) e pares
      substitutos (ex.: emoji) contam 2; os demais, 1 (marcas combinantes
      também contam 1: a medida só pode sobrar, nunca faltar).
    #>
    param([string]$Texto)
    if (-not $Texto) { return 0 }
    if ($Texto -match '^[\u0000-ჿ]*$') { return $Texto.Length }
    $n = 0
    for ($i = 0; $i -lt $Texto.Length; $i++) {
        $c = [int]$Texto[$i]
        if (($c -ge 0x1100 -and $c -le 0x115F) -or ($c -ge 0x2E80 -and $c -le 0xA4CF) -or ($c -ge 0xAC00 -and $c -le 0xD7A3) -or
            ($c -ge 0xF900 -and $c -le 0xFAFF) -or ($c -ge 0xFE30 -and $c -le 0xFE4F) -or ($c -ge 0xFF00 -and $c -le 0xFF60) -or ($c -ge 0xFFE0 -and $c -le 0xFFE6) -or
            ($c -ge 0xD800 -and $c -le 0xDBFF)) { $n += 2 }
        elseif ($c -ge 0xDC00 -and $c -le 0xDFFF) { }
        else { $n += 1 }
    }
    return $n
}

function Split-TextoPainel {
    <#
      PURA: quebra por palavra. Marcadores "[...]" e o rótulo crítico
      "SEM BACKUP" são indivisíveis; palavra maior que a linha só é partida
      como último recurso (ex.: caminho longo nos detalhes, conta sem espaços).
      rc4: com caracteres fora do bloco latino/comum (ex.: CJK) a medida é a
      LARGURA DE EXIBIÇÃO (Get-LarguraExibicao), não o número de caracteres.
    #>
    param([string]$Texto, [int]$Largura, [int]$LarguraDemais = 0)
    if ($Largura -lt 8) { $Largura = 8 }
    if ($LarguraDemais -lt 8) { $LarguraDemais = $Largura }
    # rc6 — ">9 meses" (rótulo crítico da opção 13) também é indivisível
    # rc7 — "próximo início" (opção 14: o reparo exige reiniciar) também é indivisível
    # 7.5 — a pontuação COLADA ao rótulo indivisível fica no mesmo token: antes "(regra AD >9 meses)"
    # virava "(regra AD >9 meses )" (o ")" era outra palavra e ganhava um espaço na junção)
    $tokens = @([regex]::Matches("$Texto", '\S*?(?:\[[^\]]*\]|SEM BACKUP|>9 meses|próximo início)\S*|\S+') | ForEach-Object { $_.Value })
    $linhas = New-Object System.Collections.ArrayList
    $atual = ''; $lim = $Largura
    if ("$Texto" -match '^[\u0000-ჿ]*$') {
        foreach ($t in $tokens) {
            while ($t.Length -gt $lim -and -not $atual) {
                [void]$linhas.Add($t.Substring(0, $lim)); $t = $t.Substring($lim); $lim = $LarguraDemais
            }
            if (-not $atual) { $atual = $t; continue }
            if (($atual.Length + 1 + $t.Length) -le $lim) { $atual += ' ' + $t; continue }
            [void]$linhas.Add($atual); $atual = ''; $lim = $LarguraDemais
            while ($t.Length -gt $lim) { [void]$linhas.Add($t.Substring(0, $lim)); $t = $t.Substring($lim) }
            $atual = $t
        }
        if ($atual) { [void]$linhas.Add($atual) }
        return @($linhas)
    }
    # caminho com largura de exibição (caracteres largos)
    $corte = { param($s, $max) $k = 0; $w = 0
        while ($k -lt $s.Length) { $d = Get-LarguraExibicao $s.Substring($k, 1); if ($w + $d -gt $max) { break }; $w += $d; $k++ }
        if ($k -eq 0) { $k = 1 }
        $k }
    foreach ($t in $tokens) {
        while ((Get-LarguraExibicao $t) -gt $lim -and -not $atual) {
            $k = & $corte $t $lim; [void]$linhas.Add($t.Substring(0, $k)); $t = $t.Substring($k); $lim = $LarguraDemais
        }
        if (-not $atual) { $atual = $t; continue }
        if (((Get-LarguraExibicao $atual) + 1 + (Get-LarguraExibicao $t)) -le $lim) { $atual += ' ' + $t; continue }
        [void]$linhas.Add($atual); $atual = ''; $lim = $LarguraDemais
        while ((Get-LarguraExibicao $t) -gt $lim) { $k = & $corte $t $lim; [void]$linhas.Add($t.Substring(0, $k)); $t = $t.Substring($k) }
        $atual = $t
    }
    if ($atual) { [void]$linhas.Add($atual) }
    return @($linhas)
}

function ConvertTo-MotivosCurtos {
    <#
      PURA: motivos de Get-DecisaoAutorizacaoExclusao -> termos curtos para as
      notas do menu (rc3: mais curtos, para caber numa linha da coluna). A
      explicação completa aparece antes do executor (Show-ExplicacaoOpcao).
    #>
    param([string[]]$Motivos)
    $r = @()
    foreach ($m in @($Motivos)) {
        if (-not $m) { continue }
        $c = if ($m -match 'trava global') { 'trava global ativa' }
             elseif ($m -match 'política automática') { 'política 365' }
             elseif ($m -match '^\[TRAVA\] política .* desligada') { 'regra desligada' }        # 7.5 (inclui a AD >9 meses)
             elseif ($m -match '^\[BACKUP\]') { 'backup não configurado' }
             elseif ($m -match '^\[MIGRACAO\]') { 'migração da configuração pendente' }         # 7.5
             elseif ($m -match '^\[DOMINIO\]') { 'domínio não permitido' }                     # 7.5
             elseif ($m -match '^\[ENTRA\]') { 'Entra ID não permitido' }                      # 7.5
             elseif ($m -match '^\[CONTA_LOCAL\]') { 'conta local não permitida' }             # 7.5
             elseif ($m -match '^\[TIPO\]') { 'identidade indeterminada' }                    # 7.5
             elseif ($m -match '^\[DESTRUTIVO\].*Auditoria') { 'modo Auditoria' }
             elseif ($m -match '^\[DESTRUTIVO\]') { 'destrutivas travadas' }
             elseif ($m -match '^\[([A-Z_]+)\]') { $Matches[1].ToLowerInvariant() }
             else { $m }
        if ($r -notcontains $c) { $r += $c }
    }
    return @($r)
}

function ConvertTo-TextoSimNao {
    <# PURA: $true/$false/$null -> sim/não/n/d. #>
    param($Valor)
    if ($null -eq $Valor) { return 'n/d' }
    if ($Valor -eq $true) { return 'sim' }
    if ($Valor -eq $false) { return 'não' }
    return "$Valor"
}

function Split-TelaEmPaginas {
    <#
      PURA (rc6): quando a tela não cabe na janela, divide o conteúdo em
      PÁGINAS de no máximo Altura-1 linhas (o prompt fica na última). O
      cabeçalho (identidade, contexto, alertas) e a mensagem são FIXOS em
      toda página; o rodapé de cada página diz como navegar e que todos os
      números continuam valendo. Nada é omitido: o conjunto das páginas
      contém todas as linhas.
    #>
    param([object[]]$Linhas, [int]$Fixas = 0, [object[]]$Mensagem = @(), [int]$Altura = 25, [int]$Largura = 80)
    $todas = @($Linhas)
    $fix = if ($Fixas -gt 0) { @($todas | Select-Object -First $Fixas) } else { @() }
    $resto = @($todas | Select-Object -Skip ([Math]::Max(0, $Fixas)))
    $msg = @($Mensagem)
    $rodTmp = New-Object System.Collections.ArrayList
    Add-LinhasQuebradas -Destino $rodTmp -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto '[Página 9/9] P próxima · A anterior · 0 sai · as opções 1–14 valem em qualquer página' -Cor 'Yellow' -Largura $Largura -Recuo 3
    $nRod = $rodTmp.Count
    $porPag = ($Altura - 1) - $fix.Count - $msg.Count - $nRod
    # Se o cabeçalho não cabe fixo, ele volta ao fluxo da primeira página.
    # Retirar só $fix perderia para sempre as linhas já excluídas por Skip.
    if ($porPag -lt 3) { $fix = @(); $resto = @($todas); $porPag = ($Altura - 1) - $msg.Count - $nRod }
    if ($porPag -lt 1) { $porPag = 1 }
    $n = [int][Math]::Max(1, [Math]::Ceiling($resto.Count / [double]$porPag))
    $paginas = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $n; $i++) {
        $p = New-Object System.Collections.ArrayList
        foreach ($x in $fix) { [void]$p.Add($x) }
        foreach ($x in @($resto | Select-Object -Skip ($i * $porPag) -First $porPag)) { [void]$p.Add($x) }
        foreach ($x in $msg) { [void]$p.Add($x) }
        Add-LinhasQuebradas -Destino $p -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('[Página {0}/{1}] P próxima · A anterior · 0 sai · as opções 1–14 valem em qualquer página' -f ($i + 1), $n) -Cor 'Yellow' -Largura $Largura -Recuo 3
        [void]$paginas.Add($p)
    }
    return ,$paginas
}

function Add-LinhaTela {
    <# PURA: acrescenta uma linha (lista de segmentos) ao destino. #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Segmentos = @())
    [void]$Destino.Add([object[]]@(@($Segmentos) | Where-Object { $null -ne $_ }))
}

function Add-LinhasQuebradas {
    <# PURA: texto quebrado por palavra; 1ª linha com -Prefixo, demais com recuo. #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Prefixo = @(), [string]$Texto, [string]$Cor = 'Padrao', [int]$Largura = 80, [int]$Recuo = -1)
    $lp = (Get-TextoLinhaTela $Prefixo).Length
    if ($Recuo -lt 0) { $Recuo = $lp }
    # Janela estreita demais para prefixo + texto (ex.: 40 colunas com o
    # prefixo de 30 do painel): o prefixo ocupa uma linha e o texto vem abaixo,
    # em vez de forçar uma linha maior que a janela.
    if (($Largura - 1 - $lp) -lt 12 -and $lp -gt 3) {
        Add-LinhaTela -Destino $Destino -Segmentos @($Prefixo)
        $Prefixo = @(New-SegmentoTela '   ' 'Padrao'); $lp = 3; $Recuo = 3
    }
    if (($Largura - 1 - $Recuo) -lt 8) { $Recuo = [Math]::Max(0, $Largura - 1 - 8) }
    $partes = @(Split-TextoPainel -Texto $Texto -Largura ([Math]::Max(8, $Largura - 1 - $lp)) -LarguraDemais ([Math]::Max(8, $Largura - 1 - $Recuo)))
    if ($partes.Count -eq 0) { $partes = @('') }
    Add-LinhaTela -Destino $Destino -Segmentos (@($Prefixo) + @(New-SegmentoTela $partes[0] $Cor))
    for ($i = 1; $i -lt $partes.Count; $i++) {
        Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela (' ' * $Recuo) 'Padrao'), (New-SegmentoTela $partes[$i] $Cor))
    }
}

function Add-LinhaSeparadora {
    <#
      PURA (rc7): separação DISCRETA entre blocos (proposta visual): uma linha
      "─" (U+2500, presente nas páginas de código do console) com a largura útil,
      na cor apagada. É só decoração: nenhum estado depende dela.
    #>
    param([System.Collections.ArrayList]$Destino, [int]$Largura = 80)
    $n = [Math]::Max(1, $Largura - 2)
    Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela ([string][char]0x2500 * $n) 'DarkGray'))
}

function Add-LinhaFluida {
    <# PURA: distribui blocos indivisíveis (listas de segmentos) em linhas de até Largura-1. #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Blocos, [int]$Largura = 80, [string]$Separador = ' | ', [int]$Recuo = 1)
    $util = $Largura - 1
    $atual = New-Object System.Collections.ArrayList; $comp = $Recuo; $vazia = $true
    [void]$atual.Add((New-SegmentoTela (' ' * $Recuo) 'Padrao'))
    foreach ($b in @($Blocos)) {
        $segs = @($b); $lb = (Get-TextoLinhaTela $segs).Length
        if ($lb -gt ($util - $Recuo)) {
            # Bloco maior que a linha inteira (janela muito estreita): fecha a
            # linha atual e quebra o texto do bloco por palavra, na cor dele.
            if (-not $vazia) { Add-LinhaTela -Destino $Destino -Segmentos @($atual) }
            $cor = if ($segs.Count) { $segs[0].C } else { 'Padrao' }
            foreach ($p in @(Split-TextoPainel -Texto (Get-TextoLinhaTela $segs) -Largura ([Math]::Max(8, $util - $Recuo)))) {
                Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela (' ' * $Recuo) 'Padrao'), (New-SegmentoTela $p $cor))
            }
            $atual = New-Object System.Collections.ArrayList; [void]$atual.Add((New-SegmentoTela (' ' * $Recuo) 'Padrao')); $comp = $Recuo; $vazia = $true
            continue
        }
        if (-not $vazia -and ($comp + $Separador.Length + $lb) -gt $util) {
            Add-LinhaTela -Destino $Destino -Segmentos @($atual)
            $atual = New-Object System.Collections.ArrayList; [void]$atual.Add((New-SegmentoTela (' ' * $Recuo) 'Padrao')); $comp = $Recuo; $vazia = $true
        }
        if (-not $vazia) { [void]$atual.Add((New-SegmentoTela $Separador 'Padrao')); $comp += $Separador.Length }
        foreach ($s in $segs) { [void]$atual.Add($s) }
        $comp += $lb; $vazia = $false
    }
    if (-not $vazia) { Add-LinhaTela -Destino $Destino -Segmentos @($atual) }
}

function ConvertTo-DimensoesConsole {
    <#
      PURA (rc3): tamanho VISÍVEL a partir de janela e buffer — a menor
      largura positiva (nunca exigir rolagem horizontal) e a altura da
      janela, COMO SÃO: não há mínimo inventado (a rc2 elevava tudo abaixo de
      40x10). Sem console (0/ausente: redirecionado, ISE, testes) => 80x25.
    #>
    param([int]$LarguraJanela, [int]$LarguraBuffer, [int]$AlturaJanela)
    $cand = @(@($LarguraJanela, $LarguraBuffer) | Where-Object { $_ -gt 0 })
    $l = 80; if ($cand.Count) { $l = [int](@($cand) | Measure-Object -Minimum).Minimum }
    $a = 25; if ($AlturaJanela -gt 0) { $a = $AlturaJanela }
    return [pscustomobject]@{ Largura = $l; Altura = $a }
}
