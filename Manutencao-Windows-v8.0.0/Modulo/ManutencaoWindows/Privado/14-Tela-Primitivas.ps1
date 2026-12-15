# Manutenção Windows Unificada — módulo ManutencaoWindows
# 14-Tela-Primitivas
# 8.0.0 — divisão por tamanho (partes com até 600 linhas): 1 função(ões) foram para 14g-Tela-Detalhes.ps1, com o mesmo texto.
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
# 7.3.5 — pendência (ex.: "Aguardando reinício") = "[ATENÇÃO]", como na proposta visual (decisão do usuário); o recurso ASCII escreve "[ATENCAO]"
$Script:PainelMarcadores = @{ Conforme = '[OK]'; Anterior = '[ANTERIOR]'; Atencao = '[AVISO]'; Pendente = '[ATENÇÃO]'; Falha = '[FALHA]'; SemDado = '[SEM DADO]'; NaoConsultado = '[--]'; Info = '[INFO]'; Neutro = '' }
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
    # 8.0.0 — o modelo do painel dividido em funções puras menores (14h-Tela-Painel-Seguranca)
    'New-ItemPainel', 'Get-ColetaPainel', 'Get-StatusPainel', 'Get-ItemPainelTpm', 'Get-ItemPainelSecureBoot', 'Get-ItemPainelCertificados',
    'Get-ItemPainelSolicitacaoUEFI', 'Get-ItensComplementaresPainel', 'Get-ItemPainelRelogio',
    'Add-LinhasCabecalho', 'Add-LinhasPainel', 'Add-CelulasItemMenu', 'Add-LinhasMenu', 'Format-TelaPrincipal', 'Add-LinhasDetalhes', 'Add-LinhasExplicacao',
    'Get-FontesDiagnostico', 'Get-StatusAgregadoDiagnostico', 'Get-FonteDoInventario', 'Get-NomesFontesInventario', 'ConvertTo-DimensoesConsole', 'Get-CorParaFundo',
    'Get-DescontinuidadeRelogio', 'Get-AvaliacaoMedicaoDesvio', 'ConvertTo-IdentidadeSessao', 'Get-ModeloIdentidade', 'Add-LinhasIdentidade', 'Get-LarguraExibicao',
    # rc6 — contexto da identidade, paginação e decisões puras da política AD
    'Get-ModeloContextoIdentidade', 'Add-LinhasContexto', 'Split-TelaEmPaginas', 'Get-LimiteInatividadeMesesUtc', 'ConvertFrom-FileTimeAD',
    'Get-AvaliacaoUsoLocalLimite', 'Get-AvaliacaoAtividadeAD', 'ConvertTo-ResumoEvidenciaAD', 'Get-StatusConsultaAD',
    'Add-LinhaSeparadora',   # rc7 — separador discreto da tela
    'ConvertTo-PrivilegioAdminCount', 'Get-AvaliacaoPrivilegioAD', 'Test-PrecisaPrivilegioAD',   # rc8 — privilégio administrativo no AD (decisão pura)
    'ConvertTo-CampoIP',   # rc8 — IP no cabeçalho
    # 7.5 — decisão ÚNICA das políticas de perfis, autorização por regra, plano, tabela de candidatos, painel/submenu de políticas, paginação e contraste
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
    'Get-TextoEfeitoModulo', 'Get-TextoPosCondicaoPerfil',   # 7.12 — textos puros do efeito do módulo (N3) e da pós-condição (N1/N2), chamados pelo console, pelo HTML e pela seleção
    'Get-PlanosUnicosRelatorio', 'Get-PendenciasRelatorio',   # 7.3.0 — projeções de leitura do relatório; preservam o histórico original
    # 7.3.1 — estilo do painel de referência: moldura "=", títulos "--- SEÇÃO ---" e números "[ n]"
    'Format-TituloSecaoTela', 'Format-NumeroOpcaoTela', 'Add-LinhaMoldura', 'Add-LinhaTituloSecao',
    # 7.3.2 — Configurações e mensagens na largura da janela; decisão do tema Azul (fundo do console)
    'Add-LinhasTextoTela', 'Format-TelaConfiguracoes', 'Get-DecisaoFundoAzul',
    # 7.3.3 — tela principal igual à imagem de referência (linha de estado e menu enxuto) e a sequência da cor azul-marinho
    'Get-ModeloEstadoTela', 'Format-TelaPrincipalEnxuta', 'Get-SequenciaPaletaConsole',
    'Add-LinhasCabecalhoProposta', 'Add-LinhasBlocoSeguranca',   # 7.3.5 — cabeçalho da proposta visual e o bloco "Segurança do sistema"
    # 7.3.6 — Rede (opção 15) e Impressão (opção 16): conversões, decisões e renderizadores PUROS
    'ConvertTo-InventarioRede', 'ConvertFrom-SaidaNetshWlan', 'Get-PlanoConectividade', 'Get-InterpretacaoConectividade', 'Add-LinhasMenuRede',
    # 8.0.0 — a interpretação da conectividade dividida em funções puras menores (25c-Rede-Interpretacao)
    'ConvertTo-LeiturasSondasRede', 'ConvertTo-LeituraSondaRede', 'Get-EstadoSondaRede', 'Get-TextoSondaRede', 'Get-SituacaoConectividade',
    'Get-CodigoConectividade', 'Get-TextoConectividade', 'Get-TextoServicoFalhouRede', 'Get-TextoInconclusivoRede', 'Get-EvidenciasConectividade',
    'Add-LinhasConfiguracaoRede', 'Add-LinhasResultadoConectividade', 'ConvertTo-NomesStatusImpressao', 'ConvertTo-StatusImpressora', 'ConvertTo-StatusTrabalho',
    'Get-TipoPortaImpressora', 'Get-TrabalhosTravados', 'Get-ValidacaoPastaSpool', 'ConvertTo-EstadoImpressao', 'Get-ResultadoRemocaoTrabalhos',
    'Get-ResultadoReinicioSpooler', 'Add-LinhasMenuImpressao', 'Add-LinhasEstadoImpressao', 'Add-LinhasPlanoImpressao',
    # 7.3.7 — diagnósticos só de leitura da opção 7: conversões, decisões, resumo, modelo, tela e seção do relatório (o HTML fica fora, como o das outras seções)
    'New-AchadoEquipamento', 'Get-PesoNivelEquipamento', 'ConvertTo-DataUtcEquipamento', 'Format-DataEquipamento', 'Get-DiasDesdeEquipamento', 'ConvertTo-IsoEquipamento',
    'ConvertTo-EstadoFonteEquipamento', 'Get-TextoEstadoFonteEquipamento', 'ConvertTo-WindowsEquipamento', 'ConvertTo-SerieEquipamento', 'ConvertTo-FichaEquipamento',
    'ConvertTo-DiscosEquipamento', 'Get-DescricaoCodigoDispositivo', 'ConvertTo-DispositivosEquipamento', 'ConvertFrom-SaidaDsregcmd', 'ConvertTo-ContasEquipamento',
    'ConvertTo-RedeEquipamento', 'ConvertTo-EntraEquipamento', 'ConvertTo-WindowsUpdateEquipamento', 'ConvertTo-EspacoEquipamento', 'Get-ResumoEquipamento',
    'Get-ModeloEquipamento', 'Get-TextoModoEquipamento', 'Get-TextoAreaEquipamento', 'Add-LinhasEquipamento', 'ConvertTo-EquipamentoRelatorio',
    # 8.0.0 — análise de problemas (17), programas e inicialização (18), atendimento (19), índice de saúde e guia (?): decisões, modelos,
    # telas e seções do relatório (os blocos de leitura e o HTML ficam fora, como os da 7.3.7)
    'New-AchadoAnalise', 'Get-ContagemPorChaveAnalise', 'Test-ParteLidaAnalise', 'New-AchadoNaoLidoAnalise', 'Get-DicaParadaAnalise', 'Get-TextoContagemAnalise',
    'Get-MaisRecenteAnalise', 'ConvertTo-EstabilidadeAnalise', 'ConvertTo-AplicativosAnalise', 'ConvertTo-InicializacaoAnalise', 'ConvertTo-DesempenhoAnalise',
    'ConvertFrom-EstadoProdutoSeguranca', 'ConvertTo-ProtecaoAnalise', 'ConvertTo-EnergiaAnalise', 'ConvertTo-PerifericosAnalise', 'Get-ModeloAnalise',
    'Get-TextoAreaAnalise', 'Get-TextoLogAchadoAnalise', 'Get-AreasAnalise', 'Add-LinhasAnalise', 'ConvertTo-AnaliseRelatorio',
    'Get-ProgramaDoComando', 'ConvertTo-DataInstalacao', 'Get-ClassificacaoInicializacao', 'Get-ModeloProgramas', 'ConvertTo-CampoCsv', 'ConvertTo-LinhasCsv',
    'Get-LinhasCsvProgramas', 'Add-LinhasProgramas', 'ConvertTo-ProgramasRelatorio',
    'ConvertTo-TextoAtendimento', 'New-Atendimento', 'ConvertTo-DataHistorico', 'ConvertFrom-RelatorioHistorico', 'ConvertFrom-LogHistorico', 'Get-ModeloHistorico',
    'Add-LinhasAtendimento', 'ConvertTo-AtendimentoRelatorio', 'Get-IndiceSaude', 'Get-RotuloRiscoGuia', 'Add-LinhasGuia',
    'Get-TextoFonteWindowsUpdate', 'Select-CamposRelatorio', 'Get-OrigemPoliticaWU', 'Test-RegistroStoreWU',
    'Test-FonteLidaAnalise', 'New-AchadoFonteNaoLidaAnalise', 'Add-DesligamentosAnalise', 'Add-HardwareAnalise', 'Add-DefenderAnalise',
    'Add-PrivacidadeAnalise', 'ConvertTo-MedidasRelatorioAnalise', 'Add-LinhasHistoricoAtendimento', 'Get-BlocoSaudeTela', 'Format-OpcaoDigitada',
    'Get-ServidoresDnsUnicos', 'ConvertTo-VolumesFichaEquipamento')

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
    $todas = @($Linhas); $msg = @($Mensagem)
    $rodape = { param($Dest, [int]$I, [int]$N)
        Add-LinhasQuebradas -Destino $Dest -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('[Página {0}/{1}] P próxima · A anterior · 0 sai · as opções 1–19 valem em qualquer página' -f $I, $N) -Cor 'Yellow' -Largura $Largura -Recuo 3 }   # 7.3.6: 15 e 16 também valem em qualquer página (Revisao736 M8)
    # 7.3.5 — linha que CONTINUA um item (recuo de 3 ou mais; de 2 sem o número da opção — o menu abaixo de 24 colunas)
    # não abre página: fica com o item
    $continua = { param($Ln) $s = @($Ln); if ($s.Count -lt 2) { return $false }; $r = "$($s[0].T)"
        ($r.Length -ge 2) -and ($r.Trim() -eq '') -and (($r.Length -ge 3) -or ("$($s[1].T)" -notmatch '^\[\s?\d{1,2}[a-z]?\]')) }
    $n = 1; $corpos = @(); $fix = @()
    for ($tent = 0; $tent -lt 4; $tent++) {
        # 7.3.5 — o rodapé é medido com o número REAL de páginas ("[Página 10/10]" pode ter uma linha a mais que "9/9")
        $med = New-Object System.Collections.ArrayList; & $rodape $med $n $n
        $util = ($Altura - 1) - $msg.Count - $med.Count
        # 7.3.5 — trecho fixo grande demais: fica FIXA a parte que deixa 3 linhas por página e o resto abre o fluxo da
        # 1ª página (antes ele todo ia para o fluxo e sumia das demais páginas). Nada é omitido.
        $kFix = [Math]::Min([Math]::Max(0, $Fixas), [Math]::Max(0, $util - 3))
        while ($kFix -gt 0 -and $kFix -lt $todas.Count -and (& $continua $todas[$kFix])) { $kFix-- }   # o corte não parte um item quebrado (conta longa)
        # o maior item do fluxo (conta longa, item do menu) cabe INTEIRO no corpo da página: o fixo DIMINUI até ele caber
        # (antes o fixo parcial ia a zero e o título sumia das demais páginas); item maior que a página: sem fixo
        while ($kFix -gt 0) {
            $maior = 0; $run = 0; foreach ($x in @($todas | Select-Object -Skip $kFix)) { if (& $continua $x) { $run++ } else { $run = 1 }; if ($run -gt $maior) { $maior = $run } }
            if ($maior -le ($util - $kFix)) { break }
            $kFix--; while ($kFix -gt 0 -and (& $continua $todas[$kFix])) { $kFix-- } }
        $fix = @($todas | Select-Object -First $kFix); $resto = @($todas | Select-Object -Skip $kFix)
        $porPag = [Math]::Max(1, $util - $fix.Count)
        $corpos = New-Object System.Collections.ArrayList; $i = 0
        while ($i -lt $resto.Count) {
            $c = [Math]::Min($resto.Count, $i + $porPag)
            if ($c -lt $resto.Count -and (& $continua $resto[$c])) {   # o item partido vai INTEIRO para a página seguinte, se couber numa página
                $s = $c; while ($s -gt $i -and (& $continua $resto[$s])) { $s-- }
                $e = $c; while ($e -lt $resto.Count -and (& $continua $resto[$e])) { $e++ }
                if ($s -gt $i -and ($e - $s) -le $porPag) { $c = $s } }
            [void]$corpos.Add(@($resto[$i..($c - 1)])); $i = $c
        }
        if ($corpos.Count -eq 0) { [void]$corpos.Add(@()) }
        if ($corpos.Count -eq $n) { break }
        $n = $corpos.Count
    }
    $n = $corpos.Count
    $paginas = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $n; $i++) {
        $p = New-Object System.Collections.ArrayList
        foreach ($x in $fix) { [void]$p.Add($x) }
        foreach ($x in @($corpos[$i])) { [void]$p.Add($x) }
        foreach ($x in $msg) { [void]$p.Add($x) }
        & $rodape $p ($i + 1) $n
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

function Format-TituloSecaoTela {
    <#
      PURA (7.3.1): título de SEÇÃO no estilo do painel de referência do
      usuário ("--- MANUTENÇÃO DO SISTEMA ---"): o título em caixa alta entre
      três hífens. Moldura só em ASCII (nenhum símbolo gráfico a converter).
    #>
    param([string]$Titulo)
    return ('--- {0} ---' -f "$Titulo".Trim().ToUpperInvariant())
}

function Format-NumeroOpcaoTela {
    <# PURA (7.3.1): número de opção entre colchetes, alinhado à direita em duas posições — "[ 1]", "[10]", "[4b]". #>
    param([string]$Numero)
    return ('[{0,2}]' -f "$Numero".Trim())
}

function Add-LinhaMoldura {
    <#
      PURA (7.3.1): linha "=" da moldura do cabeçalho, com a largura útil e a
      margem de 1, na cor de estrutura (ciano). Só decoração ASCII: nenhum
      estado depende dela e ela sai antes de qualquer informação quando a
      janela é baixa (Format-TelaPrincipal, nível 4).
    #>
    param([System.Collections.ArrayList]$Destino, [int]$Largura = 80)
    $n = [Math]::Max(1, $Largura - 2)
    Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela ('=' * $n) 'Cyan'))
}

function Add-LinhaTituloSecao {
    <#
      PURA (7.3.1): linha de título de seção — "--- TÍTULO ---" (ciano) com
      margem de 1 e, se houver, um texto à DIREITA alinhado à última coluna
      útil (ex.: horário da consulta, modo das políticas). -DireitaMedia é a
      forma mais curta do mesmo texto, usada quando a completa não cabe. Sem
      espaço para os dois, o título fica numa linha e o texto da direita vem
      quebrado abaixo (recuo 3): nada é cortado.
    #>
    param([System.Collections.ArrayList]$Destino, [string]$Titulo, [string]$Direita = '', [string]$CorDireita = 'Padrao', [int]$Largura = 80, [string]$DireitaMedia = '')
    $t = Format-TituloSecaoTela $Titulo
    $util = $Largura - 1
    $sp = New-SegmentoTela ' ' 'Padrao'
    $dir = "$Direita"
    if ($dir -and (1 + (Get-LarguraExibicao $t) + 2 + (Get-LarguraExibicao $dir)) -gt $util -and "$DireitaMedia") { $dir = "$DireitaMedia" }
    if ($dir -and (1 + (Get-LarguraExibicao $t) + 2 + (Get-LarguraExibicao $dir)) -le $util) {
        $vao = $util - 1 - (Get-LarguraExibicao $t) - (Get-LarguraExibicao $dir)
        Add-LinhaTela -Destino $Destino -Segmentos @($sp, (New-SegmentoTela $t 'Cyan'), (New-SegmentoTela (' ' * [Math]::Max(2, $vao)) 'Padrao'), (New-SegmentoTela $dir $CorDireita))
        return
    }
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $t -Cor 'Cyan' -Largura $Largura -Recuo 1
    # 7.3.5 — abaixo do título: o texto COMPLETO se couber numa linha; senão o médio (antes o completo quebrava, com "·" pendurado)
    $ab = "$Direita"; if ((3 + (Get-LarguraExibicao $ab)) -gt $util -and "$DireitaMedia") { $ab = "$DireitaMedia" }
    if ($ab) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '   ' 'Padrao') -Texto $ab -Cor $CorDireita -Largura $Largura -Recuo 3 }
}

function Add-LinhasTextoTela {
    <#
      PURA (7.3.2): texto quebrado por PALAVRA (Split-TextoPainel) em linhas de
      UM segmento cada, com o recuo DENTRO do texto do segmento — cada linha é
      um registro só no console, como as linhas das Configurações desde a
      7.3.1. -Recuo vale para a 1ª linha e -RecuoDemais para as seguintes
      (-1 = o mesmo); -Prefixo (ex.: "destino ", ou o número e o rótulo de um
      item) abre a 1ª linha junto do começo do texto. Janela estreita: o recuo
      encolhe até sobrarem 8 colunas de texto. Nenhuma linha passa de
      Largura-1, salvo prefixo maior que a própria janela.
    #>
    param([System.Collections.ArrayList]$Destino, [string]$Texto, [string]$Cor = 'Padrao', [int]$Largura = 80, [int]$Recuo = 0, [int]$RecuoDemais = -1,
          [string]$Prefixo = '')
    if ($RecuoDemais -lt 0) { $RecuoDemais = $Recuo }
    $util = $Largura - 1
    $r1 = [Math]::Max(0, [Math]::Min($Recuo, $util - 8 - $Prefixo.Length)); $r2 = [Math]::Max(0, [Math]::Min($RecuoDemais, $util - 8))
    $partes = @(Split-TextoPainel -Texto $Texto -Largura ([Math]::Max(8, $util - $r1 - $Prefixo.Length)) -LarguraDemais ([Math]::Max(8, $util - $r2)))
    if ($partes.Count -eq 0) { $partes = @('') }
    Add-LinhaTela -Destino $Destino -Segmentos @(New-SegmentoTela ((' ' * $r1) + $Prefixo + $partes[0]) $Cor)
    for ($i = 1; $i -lt $partes.Count; $i++) { Add-LinhaTela -Destino $Destino -Segmentos @(New-SegmentoTela ((' ' * $r2) + $partes[$i]) $Cor) }
}

function Add-LinhaFluida {
    <#
      PURA: distribui blocos indivisíveis (listas de segmentos) em linhas de até Largura-1. 7.3.5 — mede pela LARGURA
      DE EXIBIÇÃO (CJK ocupa 2 colunas) e o bloco maior que a linha quebra por palavra MANTENDO a cor de cada segmento
      (antes tudo saía na cor do rótulo e o valor de alerta perdia o amarelo); "·" ou "|" soltos ficam com a palavra anterior
      quando cabem nela (nunca uma linha maior que a janela); o marcador entre colchetes ("[SEM DADO]") que cabe na linha não se parte.
    #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Blocos, [int]$Largura = 80, [string]$Separador = ' | ', [int]$Recuo = 1)
    $util = $Largura - 1; $ls = Get-LarguraExibicao $Separador
    $atual = New-Object System.Collections.ArrayList; $comp = $Recuo; $vazia = $true
    [void]$atual.Add((New-SegmentoTela (' ' * $Recuo) 'Padrao'))
    foreach ($b in @($Blocos)) {
        $segs = @($b); $lb = Get-LarguraExibicao (Get-TextoLinhaTela $segs)
        if ($lb -gt ($util - $Recuo)) {
            # Bloco maior que a linha inteira (janela estreita): fecha a linha atual e quebra o bloco por palavra
            if (-not $vazia) { Add-LinhaTela -Destino $Destino -Segmentos @($atual) }
            $larg = [Math]::Max(8, $util - $Recuo); $pal = New-Object System.Collections.ArrayList
            foreach ($s in $segs) {
                $ws = @("$($s.T)" -split ' ' | Where-Object { $_ })
                for ($k = 0; $k -lt $ws.Count; $k++) {
                    $w = $ws[$k]
                    if ($w.StartsWith('[') -and -not $w.Contains(']')) {   # "[SEM DADO]": uma palavra só, se o "]" está no MESMO segmento e o todo cabe na linha
                        $f = $k + 1; while ($f -lt $ws.Count -and -not $ws[$f].Contains(']')) { $f++ }
                        if ($f -lt $ws.Count) { $j = $ws[$k..$f] -join ' '; if ((Get-LarguraExibicao $j) -le $larg) { $w = $j; $k = $f } } }
                    if ($pal.Count -and $w -match '^[·|]$') { $u = $pal[$pal.Count - 1]   # o separador solto fica com a palavra anterior SE couber
                        if (((Get-LarguraExibicao $u.T) + 1 + (Get-LarguraExibicao $w)) -le $larg) { $pal[$pal.Count - 1] = New-SegmentoTela ($u.T + ' ' + $w) $u.C; continue } }
                    foreach ($q in @(Split-TextoPainel -Texto $w -Largura $larg)) { [void]$pal.Add((New-SegmentoTela $q $s.C)) }
                }
            }
            $lin = New-Object System.Collections.ArrayList; $w0 = 0
            foreach ($q in $pal) {
                $lq = Get-LarguraExibicao $q.T
                if ($lin.Count -and ($w0 + 1 + $lq) -gt $larg) { Add-LinhaTela -Destino $Destino -Segmentos (@(New-SegmentoTela (' ' * $Recuo) 'Padrao') + @($lin)); $lin = New-Object System.Collections.ArrayList; $w0 = 0 }
                if (-not $lin.Count) { [void]$lin.Add($q); $w0 = $lq; continue }
                $u = $lin[$lin.Count - 1]
                if ($u.C -eq $q.C) { $lin[$lin.Count - 1] = New-SegmentoTela ($u.T + ' ' + $q.T) $q.C } else { [void]$lin.Add((New-SegmentoTela (' ' + $q.T) $q.C)) }
                $w0 += 1 + $lq
            }
            if ($lin.Count) { Add-LinhaTela -Destino $Destino -Segmentos (@(New-SegmentoTela (' ' * $Recuo) 'Padrao') + @($lin)) }
            $atual = New-Object System.Collections.ArrayList; [void]$atual.Add((New-SegmentoTela (' ' * $Recuo) 'Padrao')); $comp = $Recuo; $vazia = $true
            continue
        }
        if (-not $vazia -and ($comp + $ls + $lb) -gt $util) {
            Add-LinhaTela -Destino $Destino -Segmentos @($atual)
            $atual = New-Object System.Collections.ArrayList; [void]$atual.Add((New-SegmentoTela (' ' * $Recuo) 'Padrao')); $comp = $Recuo; $vazia = $true
        }
        if (-not $vazia) { [void]$atual.Add((New-SegmentoTela $Separador 'Padrao')); $comp += $ls }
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

function Get-ModeloEstadoTela {
    <#
      PURA (7.3.3): LINHA DE ESTADO da tela principal enxuta (a tela igual à imagem de referência; os painéis
      de segurança e de políticas ficam na opção 7). Blocos {Rotulo, Valor, Nivel}: Segurança (OK SÓ com TPM,
      Secure Boot e certificados UEFI conformes numa consulta recente e completa; senão os itens com problema
      e/ou o estado da consulta, com "(opção 7)" — sem dado ou antigo nunca vira OK), Perfis (modo e alerta da
      última avaliação), Simulação; SÓ com alerta, os complementares do painel (disco, relógio) e o relatório
      final sem destino. 7.3.4 — privilégio e contexto (consulta AD) voltaram ao CABEÇALHO completo: saíram daqui.
      7.3.5 — devolve também o Painel (o bloco "Segurança do sistema" do cabeçalho) e marca Origem 'Painel' nos
      blocos que esse bloco já mostra (Segurança, disco, relógio): a tela não repete o mesmo alerta duas vezes.
      8.0.0 — com -Saude (Get-IndiceSaude), o bloco "Saúde:" logo depois da Segurança: "NN/100 · rótulo" e, com
      cobertura parcial, "(cobertura parcial: opção N)"; sem avaliação, "não avaliada (opções 7 e 17)". Sem -Saude
      (chamadas antigas), nenhum bloco novo. O bloco vem de Get-BlocoSaudeTela.
    #>
    param($Painel, $Politicas = $null, $Cabecalho = $null, [bool]$Simulacao = $false, $Saude = $null)
    $b = { param($R, $V, $N = 'Info', $O = '') [pscustomobject]@{ Rotulo = "$R"; Valor = "$V"; Nivel = "$N"; Origem = "$O" } }
    $alerta = @('Atencao', 'Falha'); $blocos = New-Object System.Collections.ArrayList
    $nomes = @{ TPM = 'TPM'; SecureBoot = 'Secure Boot'; CertificadosUEFI = 'certificados UEFI' }
    $est = if ($Painel) { "$($Painel.Estado)" } else { 'NaoConsultado' }
    if ($est -in @('NaoConsultado', 'FalhaSemDados')) {
        $seg = if ($est -eq 'NaoConsultado') { & $b 'Segurança:' 'não consultada (opção 7)' 'NaoConsultado' 'Painel' } else { & $b 'Segurança:' 'consulta FALHOU (opção 7)' 'SemDado' 'Painel' }
    } else {
        $it = @(@($Painel.Itens) | Where-Object { $_ })
        $f = @($it | Where-Object { $_.Nivel -eq 'Falha' } | ForEach-Object { $nomes["$($_.Chave)"] })
        $a = @($it | Where-Object { $_.Nivel -in @('Atencao', 'Pendente', 'SemDado') } | ForEach-Object { $nomes["$($_.Chave)"] })
        $p = @(); if ($f.Count) { $p += 'FALHA em ' + ($f -join ', ') }; if ($a.Count) { $p += 'ATENÇÃO em ' + ($a -join ', ') }
        switch ($est) { 'Antiga' { $p += 'consulta ANTIGA' } 'FalhaAtualizacao' { $p += 'atualização FALHOU' } 'Incompleta' { $p += 'consulta INCOMPLETA' } }
        $ok = ($est -eq 'Recente') -and ($it.Count -eq 3) -and (@($it | Where-Object { $_.Nivel -eq 'Conforme' }).Count -eq 3)
        if (-not $ok -and $p.Count -eq 0) { $p += 'não confirmada' }
        $seg = if ($ok) { & $b 'Segurança:' 'OK' 'Conforme' 'Painel' } else { & $b 'Segurança:' (($p -join ' · ') + ' (opção 7)') $(if ($f.Count) { 'Falha' } else { 'Atencao' }) 'Painel' }
    }
    [void]$blocos.Add($seg)
    Get-BlocoSaudeTela -Saude $Saude | ForEach-Object { [void]$blocos.Add($_) }   # 8.0.0 — o bloco "Saúde:" (nenhum sem -Saude)
    $ap = [bool]$Politicas -and ("$($Politicas.ResumoNivel)" -in @('Atencao', 'Falha', 'SemDado'))
    if ($Politicas) { [void]$blocos.Add((& $b 'Perfis:' ("$($Politicas.ModoCurto)" + $(if ($ap) { ' · última avaliação com ALERTA (opção 7)' } else { '' })) $(if ($ap) { 'Atencao' } else { "$($Politicas.ModoNivel)" }))) }
    [void]$blocos.Add((& $b 'Simulação:' $(if ($Simulacao) { 'SIM — nada é alterado' } else { 'não' }) $(if ($Simulacao) { 'Atencao' } else { 'Info' })))
    foreach ($c in @(if ($Painel) { @($Painel.Complementares) })) { if ($c -and "$($c.Nivel)" -in $alerta) { [void]$blocos.Add((& $b ("$($c.Rotulo)".TrimEnd(':') + ':') $c.Texto $c.Nivel 'Painel')) } }   # ("Disco C:" já tem os dois-pontos)
    $rel = if ($Cabecalho -and $Cabecalho.PSObject.Properties['Relatorio']) { $Cabecalho.Relatorio } else { $null }
    if ($rel -and ($rel.Json -or $rel.Html) -and "$($rel.Nivel)" -in $alerta) { [void]$blocos.Add((& $b 'Relatório final:' ('{0} ao sair · destino indisponível' -f ((@(if ($rel.Json) { 'JSON' }) + @(if ($rel.Html) { 'HTML' })) -join '+')) $rel.Nivel)) }
    return [pscustomobject]@{ Blocos = @($blocos); Painel = $Painel }
}

function Get-BlocoSaudeTela {
    <#
      PURA (8.0.0, extraída de Get-ModeloEstadoTela): o bloco "Saúde:" da linha de estado a partir de Get-IndiceSaude —
      "NN/100 · rótulo" e, com cobertura parcial, "(cobertura parcial: opção N)"; sem índice, "não avaliada (opções 7 e
      17)" ou, com as opções rodadas e nenhuma fonte lida, "não avaliada (nenhuma fonte lida)". Sem -Saude: nada (nenhum
      bloco, nem $null).
    #>
    param($Saude = $null)
    if (-not $Saude) { return }
    $b = { param($R, $V, $N = 'Info', $O = '') [pscustomobject]@{ Rotulo = "$R"; Valor = "$V"; Nivel = "$N"; Origem = "$O" } }
    if ($null -eq $Saude.Indice) { return (& $b 'Saúde:' $(if (@($Saude.Opcoes).Count) { 'não avaliada (nenhuma fonte lida)' } else { 'não avaliada (opções 7 e 17)' }) $(if (@($Saude.Opcoes).Count) { 'SemDado' } else { 'NaoConsultado' })) }
    $falta = @(@('7', '17') | Where-Object { @($Saude.Opcoes) -notcontains $_ })
    $parc = if ($Saude.Parcial) { ' (cobertura parcial{0})' -f $(if ($falta.Count) { ': opção ' + ($falta -join ' e ') } else { '' }) } else { '' }
    return (& $b 'Saúde:' ('{0}/100 · {1}{2}' -f $Saude.Indice, $Saude.Rotulo, $parc) "$($Saude.Nivel)")
}

function Format-OpcaoDigitada {
    <#
      PURA (8.0.0): o que o operador digitou, para a mensagem "Opção inválida" dos menus — até 12 caracteres como está;
      mais que isso, os 12 primeiros e "...". Antes repetido em cada menu. Fica nas primitivas puras (14), não nos
      menus (14e): as partes de console, menus e configurações (14d–14f) não têm função pura (divisão da 7.9.1).
    #>
    param([string]$Opcao)
    if ($Opcao.Length -gt 12) { return $Opcao.Substring(0, 12) + '...' }
    return $Opcao
}
