# Manutenção Windows Unificada — módulo ManutencaoWindows
# 14g-Tela-Detalhes
# 7.10 — parte de 14c-Tela-Renderizadores da 7.9.1, separada por RESPONSABILIDADE:
# a tela de DETALHES da opção 7 (valores completos que a tela principal abrevia —
# identidade, contexto, relatório final, notas do menu, coleta e fontes) não é a
# tela principal. Só MOVE a definição (o texto da função é o da 7.10); carregado
# pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada
# é executado ao carregar.
# 7.3.5 — também as telas que NÃO são a principal, MOVIDAS sem mudar o texto para
# abrir espaço ao cabeçalho da proposta visual (14 e 14c estão no teto de 600
# linhas): Format-TelaConfiguracoes (opção 10, de 14) e Format-TelaPrincipal (a
# tela completa antiga, sem chamador no módulo desde a 7.3.3; de 14c).

# =============================================================================
#  SEÇÃO 14g — TELA: DETALHES DA OPÇÃO 7, CONFIGURAÇÕES E A TELA COMPLETA ANTIGA (renderizadores puros)
# =============================================================================

function Add-LinhasDetalhes {
    <# PURA (rc2): tela de detalhes da opção 7 — o que foi consultado, quando, e o resultado de cada fonte. #>
    param([System.Collections.ArrayList]$Destino, $Seguranca, $Painel, $Tentativa, $SolicitacaoUEFI, [string]$LogCompleto, [int]$Largura = 80,
          $Identidade = $null, [string]$Sistema = '',
          # rc6 — contexto completo (autoridade, ingresso, consulta AD) e última avaliação AD;
          # -Menu/-AutorizacaoAD: valor COMPLETO das notas que o menu abrevia ("1º motivo (+N)")
          $Contexto = $null, $ConsultaAD = $null, $Menu = $null, $AutorizacaoAD = $null,
          # rc8 — lista completa dos endereços IP (o cabeçalho mostra só o principal)
          $EnderecosIP = $null,
          # 7.5 — último plano das políticas e o mapa de cores efetivo
          $Plano = $null, $Tema = $null,
          # 7.10 — relatório final (Get-ModeloRelatorioFinal): artefatos e caminho COMPLETO do destino
          $Relatorio = $null)
    $sp = New-SegmentoTela ' ' 'Padrao'
    $par = { param($Rotulo, $Texto, $Cor = 'Padrao') Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ("{0,-16}" -f $Rotulo) 'Padrao'), (New-SegmentoTela ' ' 'Padrao')) -Texto $Texto -Cor $Cor -Largura $Largura }
    Add-LinhaTela -Destino $Destino -Segmentos @()
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Detalhes do diagnóstico' -Largura $Largura   # 7.3.1 — "--- DETALHES DO DIAGNÓSTICO ---"
    # rc4 — valores completos de identidade e sistema (a tela principal pode quebrar/abreviar)
    if ($Sistema) { & $par 'Sistema' $Sistema }
    if ($Identidade) {
        $s = $Identidade.Sessao; $e = $Identidade.Execucao
        $txtS = switch ($s.Status) {
            'Verificada'    { '{0} | sessão {1}{2}{3} | origem WTS da sessão do processo' -f $s.Conta, $s.SessionId, $(if ($s.Protocolo) { ", $($s.Protocolo)" } else { '' }), $(if ($s.Estado) { ", $($s.Estado)" } else { '' }) }
            'NaoDisponivel' { 'não disponível — {0}' -f $s.Motivo }
            default         { 'Não identificado — {0}' -f $s.Motivo }
        }
        & $par 'Conta da sessão' $txtS $(if ($s.Status -eq 'Falha') { Get-CorNivel 'SemDado' } else { 'Padrao' })   # 7.10 (F6)
        $txtE = if ($e.Status -eq 'Verificada') { '{0} | SID {1}{2} | origem token do processo' -f $e.Conta, $e.Sid, $(if ($e.Representacao) { ' | REPRESENTAÇÃO (token da thread)' } else { '' }) } else { 'Não identificado — {0}' -f $e.Motivo }
        & $par 'Conta de execução' $txtE $(if ($e.Status -eq 'Falha') { Get-CorNivel 'SemDado' } else { 'Padrao' })   # 7.10 (F6)
        if ($Identidade.ColetadaEmUtc) { & $par '' ('identidade coletada em {0} (atualizada pela opção 7)' -f ([datetime]$Identidade.ColetadaEmUtc).ToLocalTime().ToString('dd/MM/yyyy HH:mm:ss')) }
    } else { & $par 'Identidade' 'não consultada nesta execução' }
    if ($EnderecosIP) {
        $txtIp = if ($EnderecosIP.Consultado -ne $true) { 'não verificado{0}' -f $(if ($EnderecosIP.Erro) { ' — ' + $EnderecosIP.Erro } else { '' }) }
                 elseif (@($EnderecosIP.Enderecos).Count -eq 0) { 'nenhuma interface ativa com IPv4' }
                 else { (@($EnderecosIP.Enderecos) | ForEach-Object { '{0} ({1}{2}{3})' -f $_.Endereco, $_.Interface, $(if ($_.Gateway) { ', gateway padrão' } else { '' }), $(if ($_.Apipa) { ', APIPA' } else { '' }) }) -join ' | ' }
        & $par 'Endereços IP' $txtIp
    }
    # rc6 — contexto completo (a tela principal pode usar rótulos curtos) e a última avaliação AD
    foreach ($b in @(@($Contexto) | Where-Object { $_ })) {
        & $par ("$($b.Rotulo)".TrimEnd(':')) $b.Valor $(if ($b.Nivel -in @('Info', 'NaoConsultado')) { 'Padrao' } else { Get-CorNivel $b.Nivel })
    }
    if ($ConsultaAD) {
        $cc = $ConsultaAD.Contadores
        & $par 'Política AD' ('modo {0} | limite {1} | consulta AD {2} | perfis {3} | fora do escopo {4} | bloqueados {5} | desconhecidos {6} | candidatos {7} | autorizados {8} | removidos {9}' -f `
            $ConsultaAD.Modo, $(if ($ConsultaAD.LimiteUtc) { $ConsultaAD.LimiteUtc } else { 'não calculado' }), $ConsultaAD.StatusConsultaAD, $cc.Perfis, $cc.ForaDoEscopo, $cc.Bloqueados, $cc.Desconhecidos, $cc.Candidatos, $cc.Autorizados, $cc.Removidos)
        foreach ($a in @(@($ConsultaAD.Alvos) | Where-Object { $_.AD } | Select-Object -First 8)) {
            & $par '' ('{0} ({1}): {2} — AD {3}: {4} | DCs {5}/{6}{7}' -f $a.Nome, $a.SID, $a.Estado, $a.AD.Estado, $a.AD.Codigo, @($a.AD.DcsRespondentes).Count, @($a.AD.DcsEsperados).Count,
                            $(if ($a.AD.MaiorLogonUtc) { ' | maior logon ' + $a.AD.MaiorLogonUtc } else { '' }))
        }
        & $par '' 'Detalhes por alvo (DCs, carimbos, motivos): log e relatório JSON. A conta no AD nunca é alterada.'
    }
    # 7.5 — último plano das políticas de perfis (contadores e motivos completos)
    if ($Plano) {
        foreach ($t in @(Get-ResumoPlanoTexto -Plano $Plano)) { & $par 'Políticas' $t }
    }
    if ($Tema) { & $par 'Cores' ('{0} — {1}' -f $Tema.Efetivo, $Tema.Motivo) }
    if ($Relatorio) { & $par 'Relatório final' ("$($Relatorio.TextoCompleto)" -replace '^Relatório final: ', '') $(if ($Relatorio.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $Relatorio.Nivel }) }   # 7.10
    # rc6 — notas do menu abreviadas na tela principal: texto completo aqui
    # 7.3.3 — a tela principal enxuta mostra só o estado curto de cada opção ("(bloqueada)"): TODAS as notas aqui
    foreach ($g in @(if ($Menu) { $Menu.Grupos })) {
        foreach ($i in @($g.Itens)) {
            if ($i.Nota) { & $par ('Opção {0}' -f $i.Numero) ('{0} {1}' -f $i.Nota.Marcador, $i.Nota.Texto) (Get-CorNivel $i.Nota.Nivel) }
        }
    }
    if ($AutorizacaoAD -and @($AutorizacaoAD.Motivos).Count) {
        & $par 'Opção 13 travas' ((@($AutorizacaoAD.Motivos)) -join ' | ') (Get-CorNivel 'Atencao')
    }
    if ($Seguranca -and $Painel.ColetadoEmUtc) {
        $u = [datetime]$Painel.ColetadoEmUtc
        & $par 'Coleta' ('{0} (UTC {1}) | {2} | rodada {3} | origem {4}' -f $u.ToLocalTime().ToString('dd/MM/yyyy HH:mm:ss'), $u.ToString('HH:mm:ss'),
                           $(if ($null -ne $Painel.IdadeSeg) { Format-IdadeTexto $Painel.IdadeSeg } else { 'idade desconhecida' }), $Painel.Rodada, $Seguranca.Origem)
    } elseif ($Seguranca) { & $par 'Coleta' 'horário da coleta não registrado' 'Yellow' }
    else { & $par 'Coleta' 'nenhuma consulta nesta execução' 'Padrao' }
    & $par 'Situação' $Painel.Status (Get-CorNivel $Painel.StatusNivel)
    if ($Seguranca -and ($Seguranca.PSObject.Properties.Name -contains 'Fontes') -and $Seguranca.Fontes) {
        & $par 'Fontes' ((@($Seguranca.Fontes.Values) | ForEach-Object { '{0} = {1}' -f $_.Rotulo, $_.Estado }) -join ' | ')
    }
    Add-LinhaTela -Destino $Destino -Segmentos @()
    Add-LinhasPainel -Destino $Destino -Modelo $Painel -Largura $Largura -SemDica
    if ($Seguranca) {
        $t = $Seguranca.TPM
        if ($t) { & $par 'TPM' ('consulta {0} | resultado {1} | presente {2} | versão {3} | habilitado {4} | ativado {5} | pronto {6}' -f `
                    $(if ($t.ConsultaRealizada) { 'realizada' } else { 'NÃO realizada' }), $t.Resultado, (ConvertTo-TextoSimNao $t.Presente), $(if ($t.Versao) { $t.Versao } else { 'n/d' }),
                    (ConvertTo-TextoSimNao $t.Habilitado), (ConvertTo-TextoSimNao $t.Ativado), (ConvertTo-TextoSimNao $t.Pronto)) }
        $s = $Seguranca.SecureBoot
        if ($s) { & $par 'Secure Boot' ('consulta {0} | resultado {1}' -f $(if ($s.ConsultaRealizada) { 'realizada' } else { 'NÃO realizada' }), $s.Resultado) }
        $c = $Seguranca.CertificadosUEFI
        if ($c) {
            $e = $c.Estado
            & $par 'Certificados' ('consulta {0} | resultado {1} | UEFICA2023Status {2} | AvailableUpdates {3} | política {4} | tarefa Secure-Boot-Update {5}' -f `
                $(if ($c.ConsultaRealizada) { 'realizada' } else { 'NÃO realizada' }), $e.Resultado, $(if ($e.Status) { $e.Status } else { 'n/d' }), $e.AvailableUpdates,
                (ConvertTo-TextoSimNao $e.GerenciadoPorPolitica), $(if ($c.TarefaExiste -eq $true) { 'existe' } elseif ($c.TarefaExiste -eq $false) { 'inexistente' } else { 'não verificada' }))
            & $par '' ('último evento {0}{1} | eventos desde o boot: {2}' -f $(if ($e.UltimoEvento) { $e.UltimoEvento } else { 'nenhum' }), $(if ($e.ClasseUltimoEvento) { " ($($e.ClasseUltimoEvento))" } else { '' }),
                $(if (@($c.Eventos).Count) { (@($c.Eventos) -join ', ') } else { 'nenhum' }))
            if (@($c.Falhas).Count) { & $par '' ('falhas de consulta: {0}' -f (@($c.Falhas) -join '; ')) 'Red' }
            if (@($c.Ausentes).Count) { & $par '' ('dados ausentes esperados: {0}' -f (@($c.Ausentes) -join '; ')) 'Padrao' }
        }
    }
    if ($Tentativa -and $Tentativa.Concluida -ne $true) {
        & $par 'Última tentativa' ('iniciada às {0} NÃO terminou: {1}. Os dados acima são da consulta anterior.' -f ([datetime]$Tentativa.InicioUtc).ToLocalTime().ToString('HH:mm:ss'), $Tentativa.Erro) 'Red'
    }
    if ($SolicitacaoUEFI) {
        & $par 'Opção 12' ('tentativa às {0} | solicitação registrada: {1} | acompanhamento: {2}. Registrar NÃO é concluir: confirme com uma nova consulta.' -f `
            ([datetime]$SolicitacaoUEFI.TentadaEmUtc).ToLocalTime().ToString('HH:mm:ss'), (ConvertTo-TextoSimNao $SolicitacaoUEFI.Registrada), $(if ($SolicitacaoUEFI.Resultado) { $SolicitacaoUEFI.Resultado } else { 'n/d' })) 'Yellow'
    }
    # Caminho do log numa linha própria e SEM quebra manual, para poder ser
    # copiado inteiro (se passar da largura, quem dobra é o console).
    & $par 'Log completo' $(if ($LogCompleto) { '(linha abaixo)' } else { 'indisponível' }) 'Padrao'
    if ($LogCompleto) { Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela '   ' 'Padrao'), (New-SegmentoTela $LogCompleto 'Padrao')) }
    & $par 'Observação' 'Esta opção só consulta. Certificados UEFI só são alterados pela opção 12.' 'Padrao'
}

function Format-TelaConfiguracoes {
    <#
      PURA (7.3.2): corpo da tela de Configurações (opção 10) na LARGURA da
      janela. Na 7.3.1 as linhas eram fixas e, em 80 colunas, o console partia
      palavras no meio (observação O4). Recebe o modelo de
      Get-ModeloConfiguracoesAtual — seções com itens {Numero, Rotulo, Valor,
      Detalhe, PrefixoDetalhe}, rodapé, avisos e mensagem — e devolve as linhas:
        - janela de 67 colunas ou mais: " [ n] Rótulo ....... valor", pontos até
          a coluna 49 e valor a partir da 50 (o desenho da 7.3.1); valor longo
          quebra por palavra ALINHADO na coluna do valor;
        - mais estreita: o rótulo numa linha e o valor na de baixo (recuo 9);
        - detalhe (motivo, destino, ressalva) sempre nas linhas de baixo, com
          recuo 9 (11 na janela estreita); PrefixoDetalhe (ex.: "destino ")
          fica na mesma linha que o começo do texto;
        - títulos " --- TÍTULO ---" com a nota à direita quando cabe (senão,
          abaixo), "[ 0] Voltar", rodapé, avisos e mensagem quebrados por
          palavra.
      Cada linha de texto é UM segmento (um registro no console, como na
      7.3.1); nenhuma linha passa de Largura-1 a partir de 20 colunas.
      Devolve {Linhas, Largura, Layout = Pontos | Empilhado}.
    #>
    param($Modelo, [int]$Largura = 80)
    $l = New-Object System.Collections.ArrayList
    $util = $Largura - 1
    $pontos = ($util -ge 66)
    foreach ($s in @($Modelo.Secoes)) {
        Add-LinhaTela -Destino $l -Segmentos @()
        $t = ' ' + (Format-TituloSecaoTela "$($s.Titulo)")
        $cor = if ("$($s.Cor)") { "$($s.Cor)" } else { 'Cyan' }
        $nota = "$($s.Nota)"
        if ($t.Length -gt $util) { Add-LinhasTextoTela -Destino $l -Texto $t.Trim() -Cor $cor -Largura $Largura -Recuo 1 }
        elseif ($nota -and ($t.Length + 2 + $nota.Length) -le $util) { Add-LinhaTela -Destino $l -Segmentos @((New-SegmentoTela $t $cor), (New-SegmentoTela ('  ' + $nota) 'Padrao')) }
        else { Add-LinhaTela -Destino $l -Segmentos @(New-SegmentoTela $t $cor) }
        if ($nota -and ($t.Length + 2 + $nota.Length) -gt $util) { Add-LinhasTextoTela -Destino $l -Texto $nota -Largura $Largura -Recuo 3 }
        foreach ($i in @($s.Itens)) {
            $pref = if ("$($i.Numero)") { '  {0} ' -f (Format-NumeroOpcaoTela "$($i.Numero)") } else { '       ' }
            if ($pontos) {
                $r = '{0} ' -f $i.Rotulo; if ($r.Length -lt 42) { $r += '.' * (42 - $r.Length) }
                $cab = '{0}{1} ' -f $pref, $r
                Add-LinhasTextoTela -Destino $l -Texto "$($i.Valor)" -Largura $Largura -Recuo 0 -RecuoDemais $cab.Length -Prefixo $cab
                $rd = 9
            } else {
                Add-LinhasTextoTela -Destino $l -Texto "$($i.Rotulo)" -Largura $Largura -Recuo 0 -RecuoDemais 7 -Prefixo $pref
                Add-LinhasTextoTela -Destino $l -Texto "$($i.Valor)" -Largura $Largura -Recuo 9
                $rd = 11
            }
            if ("$($i.Detalhe)") { Add-LinhasTextoTela -Destino $l -Texto "$($i.Detalhe)" -Largura $Largura -Recuo $rd -Prefixo "$($i.PrefixoDetalhe)" }
        }
    }
    Add-LinhaTela -Destino $l -Segmentos @()
    $voltar = if ("$($Modelo.Voltar)") { "$($Modelo.Voltar)" } else { 'Voltar' }
    Add-LinhaTela -Destino $l -Segmentos @(New-SegmentoTela ('  {0} {1}' -f (Format-NumeroOpcaoTela '0'), $voltar) 'Padrao')
    Add-LinhaTela -Destino $l -Segmentos @()
    foreach ($x in @($Modelo.Rodape)) { if ("$x") { Add-LinhasTextoTela -Destino $l -Texto "$x" -Largura $Largura -Recuo 2 } }
    foreach ($x in @($Modelo.Avisos)) { if ("$x") { Add-LinhasTextoTela -Destino $l -Texto "$x" -Cor 'Yellow' -Largura $Largura -Recuo 2 } }
    if ("$($Modelo.Mensagem)") { Add-LinhasTextoTela -Destino $l -Texto "$($Modelo.Mensagem)" -Cor 'Yellow' -Largura $Largura -Recuo 2 }
    return [pscustomobject]@{ Linhas = $l; Largura = $Largura; Layout = $(if ($pontos) { 'Pontos' } else { 'Empilhado' }) }
}

function Format-TelaPrincipal {
    <#
      PURA (rc2): tela principal — cabeçalho, painel, menu e rodapé — para a
      largura e a altura informadas. Nunca consulta o Windows.
        Largura >= 100: menu em duas colunas agrupadas; 40–99: uma coluna.
        rc3 — abaixo do MÍNIMO SUPORTADO ($Script:TelaLarguraMinima = 40)
        a tela passa ao layout 'Minima', desenhado para a largura REAL (a rc2
        elevava 30 para 40 e produzia linhas de 39): aviso de janela
        estreita, painel numa linha e todas as opções em uma coluna. Abaixo de
        $Script:TelaLarguraAbsoluta (20) não há como desenhar sem dobrar
        linhas; o layout mínimo é feito para 20 e o console dobra.
        Altura: níveis de compactação aplicados em ordem até caber, com a
        linha do prompt reservada:
          1 sem linhas em branco e sem dica   2 sem disco/relógio e sem log
          3 notas na mesma linha, se couberem 4 sem a moldura "=" (7.3.1)
          5 regras e contexto compactos       6 painel e políticas numa linha
          7 sem títulos de seção do menu      8 título e computador numa linha
        7.3.1 — referência visual do usuário: moldura "=" com a faixa, seções "--- TÍTULO ---" separadas por linha em branco
        e opções " [ n] Rótulo"; os títulos de seção do menu só saem depois de painel e políticas encolherem a uma linha.
        rc4 — identidade (sessão/execução e privilégio), alertas, bloqueios e
        opções NUNCA são omitidos em nenhum nível; o nome do log é o primeiro
        a sair (caminho completo: opção 7).
        rc3 — se nem assim couber, NADA é escondido: um aviso logo acima do
        prompt diz a altura da janela e a necessária (Excede = $true,
        AlturaNecessaria); o início da tela rola, as opções continuam todas.
        Opções 0–19 (8.0.0), legenda [ADM], mensagem e prompt NUNCA são omitidos;
        rótulos críticos (SEM BACKUP, BLOQUEADO, REINÍCIO) não são cortados —
        texto longo quebra por palavra.
      -SomenteMenu (modo silencioso): só o menu, sem cabeçalho nem painel.
    #>
    param($Cabecalho, $Painel, $Menu, [int]$Largura = 80, [int]$Altura = 25, [string]$Mensagem, [switch]$SomenteMenu,
          # 7.5 — resumo das políticas de perfis (Get-ModeloPoliticas); ausente = bloco omitido (compatibilidade)
          $Politicas = $null)
    $real = $Largura
    if ($Largura -lt $Script:TelaLarguraAbsoluta) { $Largura = $Script:TelaLarguraAbsoluta }
    $minima = ($Largura -lt $Script:TelaLarguraMinima)
    $duas = ($Largura -ge 100)
    $layout = if ($minima) { 'Minima' } elseif ($duas) { 'DuasColunas' } else { 'UmaColuna' }
    $rodape = {
        param($Destino, [bool]$ComLog, [bool]$Curto = $false)
        # 7.11 — tela compacta (sem a linha do relatório final): indicador CURTO do que o encerramento publica
        # ("JSON+HTML ao sair"), junto da legenda quando cabe na largura, ou numa linha própria SÓ se a altura
        # sobrar — nunca força outro nível de compactação; o texto completo continua na opção 7
        $rel = if ($Cabecalho.PSObject.Properties['Relatorio']) { $Cabecalho.Relatorio } else { $null }
        $ind = if ($Curto -and -not $ComLog -and $rel -and ($rel.Json -or $rel.Html)) { '{0} ao sair' -f ((@(if ($rel.Json) { 'JSON' }) + @(if ($rel.Html) { 'HTML' })) -join '+') } else { '' }
        if ($Menu.Legenda) {
            if ($ind -and (1 + (Get-LarguraExibicao ('{0} · {1}' -f $Menu.Legenda, $ind))) -le ($Largura - 1)) {
                Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela "$($Menu.Legenda)" 'Yellow'), (New-SegmentoTela (' · ' + $ind) 'Padrao')); $ind = ''
            } else { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Menu.Legenda -Cor 'Yellow' -Largura $Largura -Recuo 3 }
        }
        if ($ind -and ($Destino.Count + 1 + $msgTmp.Count + 1) -le $Altura) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('Relatório final: ' + $ind) -Cor $(if ($rel.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $rel.Nivel }) -Largura $Largura -Recuo 3 }
        if ($ComLog) {
            # 7.8 — rodapé da proposta: o caminho completo e as evidências ficam na opção 7
            $t = 'Evidências: opção 7 · Log: {0}' -f $(if ($Cabecalho.LogNome) { $Cabecalho.LogNome } else { 'indisponível' })
            Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $t -Cor 'Padrao' -Largura $Largura -Recuo 3
            # 7.10 — o que o encerramento vai publicar (JSON/HTML) e onde; caminho completo na opção 7. O navegador não é aberto.
            if ($Cabecalho.PSObject.Properties['Relatorio'] -and $Cabecalho.Relatorio) {
                Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto "$($Cabecalho.Relatorio.Texto)" -Cor $(if ($Cabecalho.Relatorio.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $Cabecalho.Relatorio.Nivel }) -Largura $Largura -Recuo 3
            }
        }
        if ($Mensagem) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Mensagem -Cor 'Yellow' -Largura $Largura -Recuo 3 }
    }
    # rc6 — linhas da mensagem (fixas em cada página quando houver paginação)
    $msgTmp = New-Object System.Collections.ArrayList
    if ($Mensagem) { Add-LinhasQuebradas -Destino $msgTmp -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Mensagem -Cor 'Yellow' -Largura $Largura -Recuo 3 }
    $fechar = {
        # AlturaNecessaria = linhas da tela SEM o aviso + a linha do prompt: com
        # essa altura a mesma tela cabe e o aviso não aparece.
        # rc6 — quando não cabe, além do aviso a tela é dividida em PÁGINAS
        # (Split-TelaEmPaginas): cabeçalho e mensagem fixos, "P" navega. As
        # Linhas completas continuam disponíveis (transcrições e testes).
        param($LinhasTela, $NivelTela, [int]$NCab = -1)
        $necessaria = $LinhasTela.Count + 1
        $excede = ($necessaria -gt $Altura)
        $paginas = @()
        if ($excede -and $NCab -ge 0) {
            $nMsg = $msgTmp.Count
            $semMsg = @($LinhasTela | Select-Object -First ($LinhasTela.Count - $nMsg))
            $lista = Split-TelaEmPaginas -Linhas $semMsg -Fixas $NCab -Mensagem @($msgTmp) -Altura $Altura -Largura $Largura
            $paginas = @($lista)   # (a função devolve a lista com ","; @() aqui enumera as páginas)
        }
        if ($excede) {
            $aviso = '[AVISO] Janela com {0} linhas: o início da tela rolou (role para cima para ver); amplie para {1} linhas ou mais.' -f $Altura, $necessaria
            $tmp = New-Object System.Collections.ArrayList
            Add-LinhasQuebradas -Destino $tmp -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $aviso -Cor 'Yellow' -Largura $Largura -Recuo 3
            foreach ($x in $tmp) { [void]$LinhasTela.Add($x) }
        }
        return [pscustomobject]@{ Linhas = $LinhasTela; Layout = $layout; Nivel = $NivelTela; Largura = $Largura; LarguraReal = $real; Altura = $Altura
                                  Excede = $excede; AlturaNecessaria = $necessaria; Paginas = @($paginas) }
    }
    if ($SomenteMenu) {
        $l = New-Object System.Collections.ArrayList
        Add-LinhasMenu -Destino $l -Modelo $Menu -Largura $Largura -DuasColunas:($duas -and -not $minima) -SemEspacos -SemTitulos:$minima
        & $rodape $l $false
        return (& $fechar $l -1)
    }
    if ($minima) {
        $l = New-Object System.Collections.ArrayList
        Add-LinhasQuebradas -Destino $l -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('[AVISO] Janela estreita ({0} col.; mínimo {1})' -f $real, $Script:TelaLarguraMinima) -Cor 'Yellow' -Largura $Largura -Recuo 3
        Add-LinhasQuebradas -Destino $l -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('{0} {1}' -f $Cabecalho.Titulo, $Cabecalho.Versao) -Cor 'Cyan' -Largura $Largura -Recuo 1
        # rc7 — o privilégio saiu da linha de identidade: no layout mínimo vem com computador e Windows
        $privCamposM = [bool]($Cabecalho.PSObject.Properties['PrivilegioNosCampos'] -and $Cabecalho.PrivilegioNosCampos)
        if ($privCamposM) { Add-LinhaFluida -Destino $l -Blocos @($Cabecalho.Campos | ForEach-Object { ,@(New-SegmentoTela $_.Texto $(if ($_.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $_.Nivel })) }) -Largura $Largura -Separador ' · ' }
        Add-LinhasIdentidade -Destino $l -Linhas $Cabecalho.Identidade -Largura $Largura -SemPrivilegio:$privCamposM
        if ($Cabecalho.PSObject.Properties['Contexto'] -and $Cabecalho.Contexto) { Add-LinhasContexto -Destino $l -Blocos $Cabecalho.Contexto -Largura $Largura -Compacto }   # rc6
        foreach ($m in @($Cabecalho.Marcas) + @($Cabecalho.Avisos)) { if ($m) { Add-LinhasQuebradas -Destino $l -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $m.Texto -Cor (Get-CorNivel $m.Nivel) -Largura $Largura -Recuo 3 } }
        $nCab = $l.Count
        Add-LinhasPainel -Destino $l -Modelo $Painel -Largura $Largura -UmaLinha
        if ($Politicas) { Add-LinhasPoliticas -Destino $l -Modelo $Politicas -Largura $Largura -UmaLinha }   # 7.5
        Add-LinhasMenu -Destino $l -Modelo $Menu -Largura $Largura -SemTitulos -SemEspacos
        & $rodape $l $false   # sem a linha do log (o caminho completo está nos detalhes da opção 7)
        return (& $fechar $l 0 $nCab)
    }
    # 7.3.1 — a moldura "=" (faixa central) sai no nível 4: o cabeçalho recebe uma CÓPIA do modelo sem a Faixa
    $cabSemMoldura = $Cabecalho | Select-Object -Property * -ExcludeProperty Faixa
    for ($nivel = 0; $nivel -le 8; $nivel++) {
        $l = New-Object System.Collections.ArrayList
        # 7.3.1 — moldura "=" com a faixa central até o nível 3; cabeçalho de uma linha no 8
        Add-LinhasCabecalho -Destino $l -Modelo $(if ($nivel -ge 4) { $cabSemMoldura } else { $Cabecalho }) -Largura $Largura -UmaLinha:($nivel -ge 8) -ContextoCompacto:($nivel -ge 5)
        $nCab = $l.Count
        # 7.3.1 — LINHA EM BRANCO entre cabeçalho, seções e rodapé (antes, separadores "─"); sai no 1º nível, como eles
        if ($nivel -lt 1) { Add-LinhaTela -Destino $l -Segmentos @() }
        Add-LinhasPainel -Destino $l -Modelo $Painel -Largura $Largura -SemComplementares:($nivel -ge 2) -SemDica:($nivel -ge 1) -UmaLinha:($nivel -ge 6)
        if ($nivel -lt 1) { Add-LinhaTela -Destino $l -Segmentos @() }
        # 7.5 — políticas de perfis: resumo sai no 2º nível; regras numa linha no 5º;
        # tudo numa linha no 6º. O "SEM BACKUP" nunca sai.
        if ($Politicas) {
            Add-LinhasPoliticas -Destino $l -Modelo $Politicas -Largura $Largura -SemResumo:($nivel -ge 2) -Compacto:($nivel -ge 5) -UmaLinha:($nivel -ge 6)
            if ($nivel -lt 1) { Add-LinhaTela -Destino $l -Segmentos @() }
        }
        # 7.3.1 — sem as descrições sob as opções (só o rótulo, como na referência); a explicação continua antes de cada operação
        Add-LinhasMenu -Destino $l -Modelo $Menu -Largura $Largura -DuasColunas:$duas -NotasNaLinha:($nivel -ge 3) -SemTitulos:($nivel -ge 7) -SemEspacos:($nivel -ge 1)
        if ($nivel -lt 1) { Add-LinhaTela -Destino $l -Segmentos @() }
        & $rodape $l ($nivel -lt 2) $true
        if (($l.Count + 1) -le $Altura -or $nivel -eq 8) { return (& $fechar $l $nivel $nCab) }
    }
}

# --- 8.0.0: vindas de 14-Tela-Primitivas.ps1 (divisão por tamanho; mesmo texto) ---
function Format-TelaPrincipalEnxuta {
    <#
      PURA (7.3.3): tela principal ENXUTA, igual à imagem de referência do usuário: cabeçalho, a linha de estado
      (Get-ModeloEstadoTela), o menu NUMA coluna por seções "--- TÍTULO ---" com " [ n] Rótulo", [ADM] e o estado
      curto da opção entre parênteses (motivo completo na opção 7) e "[ 0] Sair" separado. MESMO objeto de
      Format-TelaPrincipal (Layout 'Enxuta'; 'Minima' abaixo de 40 colunas). 7.3.5 — cabeçalho da PROPOSTA VISUAL
      (Add-LinhasCabecalhoProposta: título e versão, sistema, conta e contexto em cinza, alertas), separador "─",
      bloco "Segurança do sistema" (Add-LinhasBlocoSeguranca, com $Estado.Painel: 5 itens e a dica), separador e a
      linha de estado sem o que o bloco já mostra. Altura: níveis em ordem até caber — sem a linha em branco 1 antes
      do prompt, 2 antes do "[ 0] Sair", 3 depois do estado e entre as seções; 4 sem os títulos de seção; 5 sem a
      dica; 6 sem os separadores; 7 contexto compacto; 8 disco e relógio só com alerta; 9 bloco numa linha; 10
      cabeçalho numa linha — e, se nem assim couber, PÁGINAS com o cabeçalho fixo. Identidade, privilégio,
      alertas, opções 0–19 (8.0.0), [ADM], legenda, mensagem e prompt NUNCA são omitidos; "SEM BACKUP" e "próximo
      início" não se partem. -SomenteMenu: só o menu.
    #>
    param($Cabecalho, $Menu, $Estado = $null, [int]$Largura = 80, [int]$Altura = 25, [string]$Mensagem, [switch]$SomenteMenu)
    $real = $Largura
    if ($Largura -lt $Script:TelaLarguraAbsoluta) { $Largura = $Script:TelaLarguraAbsoluta }
    $minima = ($Largura -lt $Script:TelaLarguraMinima); $util = $Largura - 1
    $layout = if ($minima) { 'Minima' } else { 'Enxuta' }
    $sp = New-SegmentoTela ' ' 'Padrao'
    $cor = { param($N) if ("$N" -in @('Info', 'NaoConsultado', 'Neutro', '')) { 'Padrao' } else { Get-CorNivel $N } }
    $msg = New-Object System.Collections.ArrayList
    if ($Mensagem) { Add-LinhasQuebradas -Destino $msg -Prefixo @($sp) -Texto $Mensagem -Cor 'Yellow' -Largura $Largura -Recuo 3 }
    $pai = if ($Estado -and $Estado.PSObject.Properties['Painel']) { $Estado.Painel } else { $null }
    $agora = if ($Estado -and $Estado.PSObject.Properties['AgoraUtc']) { $Estado.AgoraUtc } else { $null }   # relógio atual (Show-TelaPrincipal)
    $cab = { param($l, [int]$Nv)
        $h = New-Object System.Collections.ArrayList; Add-LinhasCabecalhoProposta -Destino $h -Modelo $Cabecalho -Largura $Largura -Compacto:($Nv -ge 7) -UmaLinha:($Nv -ge 10)
        $p = 1; while ($p -lt $h.Count -and @($h[$p]).Count -ge 2 -and "$(@($h[$p])[0].T)".Length -ge 3 -and "$(@($h[$p])[0].T)".Trim() -eq '') { $p++ }   # fim do título (e da continuação dele)
        for ($q = 0; $q -le $h.Count; $q++) {   # 7.3.5 — o aviso vem DEPOIS do título: o trecho fixo das páginas, por menor que seja, começa pelo título
            if ($minima -and $q -eq [Math]::Min($p, $h.Count)) { Add-LinhasQuebradas -Destino $l -Prefixo @($sp) -Texto ('[AVISO] Janela estreita ({0} col.; mínimo {1})' -f $real, $Script:TelaLarguraMinima) -Cor 'Yellow' -Largura $Largura -Recuo 3 }
            if ($q -lt $h.Count) { [void]$l.Add($h[$q]) } }
        if ($pai) {
            if ($Nv -lt 6) { Add-LinhaSeparadora -Destino $l -Largura $Largura }
            Add-LinhasBlocoSeguranca -Destino $l -Modelo $pai -Largura $Largura -AgoraUtc $agora -SemDica:($Nv -ge 5) -SoAlertas:($Nv -ge 8) -UmaLinha:($Nv -ge 9)
            if ($Nv -lt 6) { Add-LinhaSeparadora -Destino $l -Largura $Largura }
        }
        $bl = New-Object System.Collections.ArrayList   # (lista explícita: um bloco só não pode virar a lista dos seus segmentos)
        foreach ($x in @(if ($Estado) { @($Estado.Blocos) })) { if ($x -and -not ($pai -and $x.PSObject.Properties['Origem'] -and "$($x.Origem)" -eq 'Painel')) { [void]$bl.Add(@((New-SegmentoTela ("$($x.Rotulo) ") 'Padrao'), (New-SegmentoTela "$($x.Valor)" (& $cor $x.Nivel)))) } }
        if ($Estado -and $Menu.Legenda) { [void]$bl.Add(@(New-SegmentoTela '[ADM] = requer administrador' 'Yellow')) }
        if ($bl.Count) { Add-LinhaFluida -Destino $l -Blocos @($bl) -Largura $Largura -Separador '   ' -Recuo 1 } }   # legenda curta no estado; margem do cabeçalho
    $menuL = { param($l, [bool]$Titulos, [bool]$Entre, [bool]$AntesSair)
        $prim = $true
        foreach ($g in @($Menu.Grupos)) {
            if (-not $prim -and $Entre) { Add-LinhaTela -Destino $l -Segmentos @() }; $prim = $false
            if ($Titulos) { Add-LinhasQuebradas -Destino $l -Prefixo @($sp) -Texto (Format-TituloSecaoTela $g.Titulo) -Cor 'Cyan' -Largura $Largura -Recuo 1 }
            foreach ($it in @($g.Itens)) {
                if ("$($it.Numero)" -eq '0' -and $AntesSair) { Add-LinhaTela -Destino $l -Segmentos @() }
                $num = Format-NumeroOpcaoTela $it.Numero; $rec = 3 + $num.Length; $recD = if (($util - $rec) -lt 16) { 2 } else { $rec }
                $n = $it.Nota; $mk = if ($n) { "$($n.Marcador)" } else { '' }
                $est = switch ($mk) { '' { '' } '[SEM ACESSO]' { '' } '[BLOQUEADO]' { 'bloqueada' } '[SÓ AVALIAÇÃO]' { 'só avaliação' } '[SIMULADO]' { 'simulada' } '[HABILITADA]' { 'HABILITADA' } default { $mk.Trim('[', ']').ToLowerInvariant() } }
                $extra = @(); if ($it.RequerAdm -and $Menu.SemAdm) { $extra += , @('[ADM]', 'Yellow') }; if ($est) { $extra += , @(('({0})' -f $est), (& $cor $n.Nivel)) }
                $partes = @(Split-TextoPainel -Texto "$($it.Texto)" -Largura ([Math]::Max(8, $util - $rec)) -LarguraDemais ([Math]::Max(8, $util - $recD)))
                for ($k = 0; $k -lt $partes.Count; $k++) {
                    $segs = New-Object System.Collections.ArrayList
                    if ($k -eq 0) { [void]$segs.Add((New-SegmentoTela '  ' 'Padrao')); [void]$segs.Add((New-SegmentoTela $num 'Padrao')); [void]$segs.Add($sp) } else { [void]$segs.Add((New-SegmentoTela (' ' * $recD) 'Padrao')) }
                    [void]$segs.Add((New-SegmentoTela $partes[$k] 'Padrao'))
                    if ($k -eq $partes.Count - 1) {
                        foreach ($x in $extra) {   # [ADM] e o estado ao lado do rótulo; sem espaço, na linha de baixo (nunca cortados)
                            if (((Get-LarguraExibicao (Get-TextoLinhaTela @($segs))) + 1 + $x[0].Length) -gt $util) {
                                Add-LinhaTela -Destino $l -Segmentos @($segs); $segs = New-Object System.Collections.ArrayList
                                [void]$segs.Add((New-SegmentoTela (' ' * $recD) 'Padrao')); [void]$segs.Add((New-SegmentoTela $x[0] $x[1])); continue }
                            [void]$segs.Add($sp); [void]$segs.Add((New-SegmentoTela $x[0] $x[1])) } }
                    Add-LinhaTela -Destino $l -Segmentos @($segs) } } } }
    $rodape = { param($l)
        if ($Menu.Legenda -and ($SomenteMenu -or -not $Estado)) { Add-LinhasQuebradas -Destino $l -Prefixo @($sp) -Texto "$($Menu.Legenda)" -Cor 'Yellow' -Largura $Largura -Recuo 3 }
        foreach ($x in $msg) { [void]$l.Add($x) } }   # a mensagem fecha a tela (fixa em cada página)
    $fechar = { param($L, [int]$Nivel, [int]$NCab)
        $nec = $L.Count + 1; $exc = ($nec -gt $Altura); $pags = @()
        if ($exc -and $NCab -ge 0) { $lista = Split-TelaEmPaginas -Linhas @($L | Select-Object -First ($L.Count - $msg.Count)) -Fixas $NCab -Mensagem @($msg) -Altura $Altura -Largura $Largura; $pags = @($lista) }
        if ($exc) { Add-LinhasQuebradas -Destino $L -Prefixo @($sp) -Texto ('[AVISO] Janela com {0} linhas: o início da tela rolou (role para cima para ver); amplie para {1} linhas ou mais.' -f $Altura, $nec) -Cor 'Yellow' -Largura $Largura -Recuo 3 }
        [pscustomobject]@{ Linhas = $L; Layout = $layout; Nivel = $Nivel; Largura = $Largura; LarguraReal = $real; Altura = $Altura; Excede = $exc; AlturaNecessaria = $nec; Paginas = @($pags) } }
    if ($SomenteMenu) { $l = New-Object System.Collections.ArrayList; & $menuL $l (-not $minima) $false $false; & $rodape $l; return (& $fechar $l 0 -1) }
    for ($nv = 0; $nv -le 10; $nv++) {
        $l = New-Object System.Collections.ArrayList
        & $cab $l $nv; $nCab = $l.Count
        if ($nv -lt 3) { Add-LinhaTela -Destino $l -Segmentos @() }
        & $menuL $l (($nv -lt 4) -and -not $minima) ($nv -lt 3) ($nv -lt 2)
        if ($nv -lt 1) { Add-LinhaTela -Destino $l -Segmentos @() }
        & $rodape $l
        if (($l.Count + 1) -le $Altura -or $nv -eq 10) { return (& $fechar $l $nv $nCab) }
    }
}

# --- 8.0.0: vindas de 14b-Tela-Modelos.ps1 (divisão por tamanho; mesmo texto) ---
function Get-ModeloPoliticas {
    <#
      PURA (7.5): resumo das POLÍTICAS DE PERFIS da tela principal — as
      regras com o backup de cada uma (a SEM BACKUP nunca sai da tela), o
      MODO (avaliação/exclusão bloqueada ou habilitada) e a última
      avaliação. "Não avaliado" ou "AD não consultado" nunca é "zero".
      7.9 — três linhas: Local >180 dias, a SELEÇÃO SEM BACKUP
      (opções 5 e 13: 364 dias ou mais, ou 270 dias ou mais fora do AD) e as regras AD >9
      meses / Local >365 dias juntas — que saíram do menu e seguem só por
      CLI/RMM (habilitada se QUALQUER uma das duas estiver autorizada). 7.3.4 — todas SEM BACKUP e sem travas de configuração.
    #>
    param($Autorizacoes = $null, [bool]$Simulacao = $false, $Plano = $null, [double]$AgoraSeg = 0)
    $aut = { param([string]$k) if ($Autorizacoes -and $Autorizacoes.PSObject.Properties[$k]) { $Autorizacoes.$k } else { $null } }
    $aAD = & $aut 'AD9Meses'; $a365 = & $aut 'Local365'
    $aCli = $null
    if ($aAD -or $a365) {
        $habCli = @(@(@{ R = 'AD >9 meses'; A = $aAD }, @{ R = 'Local >365 dias'; A = $a365 }) | Where-Object { $_.A -and $_.A.Autorizado -eq $true } | ForEach-Object { $_.R })
        $aCli = [pscustomobject]@{ Autorizado = ($habCli.Count -gt 0); Habilitadas = @($habCli)
                                   Motivos = @(@(@(if ($aAD) { @($aAD.Motivos) }) + @(if ($a365) { @($a365.Motivos) })) | Select-Object -Unique) }
    }
    $def = @(
        # 7.8 — proposta: regra | backup ("SEM BACKUP" em maiúsculas) | nota da regra (rótulo <= 17: a coluna tem 18)
        [pscustomobject]@{ Chave = 'Local180'; Rotulo = 'Local >180 dias'; Backup = 'SEM BACKUP'; SemBackup = $true; Extra = 'uso local comprovado'; A = (& $aut 'Local180') },
        [pscustomobject]@{ Chave = 'SemBackupSelecao'; Rotulo = 'Seleção 364/270d'; Backup = 'SEM BACKUP'; SemBackup = $true; Extra = '270 dias exige fora do AD'; A = (& $aut 'SemBackupSelecao') },
        [pscustomobject]@{ Chave = 'CliRmm'; Rotulo = 'AD >9m/Local >365'; Backup = 'SEM BACKUP'; SemBackup = $true; Extra = 'só por CLI/RMM'; A = $aCli })
    # motivos COMUNS a todas as linhas (destrutivas travadas, modo Auditoria) vão para a linha do
    # modo; cada linha mostra só os SEUS — nada se repete e nada some
    $curtos = @{}
    foreach ($d in $def) { $curtos[$d.Chave] = @(ConvertTo-MotivosCurtos -Motivos @(if ($d.A) { @($d.A.Motivos) })) }
    $comuns = @($curtos[$def[0].Chave] | Where-Object { $m = $_; @($def | Where-Object { $curtos[$_.Chave] -notcontains $m }).Count -eq 0 })
    $linhas = foreach ($d in $def) {
        $a = $d.A
        $hab = [bool]($a -and $a.Autorizado -eq $true)
        $mc = @($curtos[$d.Chave] | Where-Object { $comuns -notcontains $_ })
        $motHab = if ($d.Chave -eq 'CliRmm') { 'só CLI/RMM: {0}' -f (@($a.Habilitadas) -join ', ') } elseif ($d.Chave -eq 'SemBackupSelecao') { 'seleção + EXCLUIR <n>' } else { 'exige EXCLUIR <n>' }
        [pscustomobject]@{ Chave = $d.Chave; Rotulo = $d.Rotulo; Backup = $d.Backup; SemBackup = $d.SemBackup; Extra = $d.Extra; Habilitada = $hab
                           Marcador = $(if ($hab) { '[HABILITADA]' } else { '[BLOQUEADA]' }); Nivel = $(if ($hab) { 'Atencao' } else { 'Info' })
                           Motivo = $(if ($hab) { $motHab } elseif (-not $a) { 'autorização não verificada' } elseif ($mc.Count) { $mc -join ' + ' } else { '' })
                           MotivoCompleto = $(if ($a) { @($a.Motivos) -join ' / ' } else { '' }) }
    }
    $hab = @($linhas | Where-Object { $_.Habilitada })
    $modo = if ($Simulacao) { 'simulação (WhatIf) · nada é removido' }
            elseif ($hab.Count -eq 0) { 'avaliação · exclusão bloqueada{0}' -f $(if ($comuns.Count) { ' ({0})' -f ($comuns -join ' + ') } else { '' }) }
            elseif ($hab.Count -eq @($linhas).Count) { 'exclusão HABILITADA · todas SEM BACKUP' }   # 7.3.4 — sem travas, o caso comum: curto, cabe ao lado do título
            else { 'exclusão HABILITADA: {0}' -f (($hab | ForEach-Object { $(if ($_.Chave -eq 'CliRmm') { 'AD >9m/Local >365 (CLI/RMM)' } elseif ($_.Chave -eq 'SemBackupSelecao') { 'seleção sem backup' } else { $_.Rotulo }) }) -join ', ') }
    $resumo = 'Última avaliação: nenhuma nesta execução (opção 5)'; $resNivel = 'Info'
    if ($Plano) {
        $idade = if ($AgoraSeg -gt 0 -and $null -ne $Plano.ColetadaEmSeg -and ($AgoraSeg - [double]$Plano.ColetadaEmSeg) -ge 0) { ' ({0})' -f (Format-IdadeTexto ($AgoraSeg - [double]$Plano.ColetadaEmSeg)) } else { '' }
        $c = $Plano.Contadores
        $ehSelecao = [bool]($Plano.PSObject.Properties['Contexto'] -and "$($Plano.Contexto)" -eq 'SemBackupSelecao')
        if ("$($Plano.Modo)" -eq 'Bloqueada') { $resumo = 'Última execução{0}: BLOQUEADA pela autorização — nada avaliado' -f $idade; $resNivel = 'Atencao' }
        elseif ($c) {
            $ad = if (-not $Plano.ADConsultado) { 'AD não consultado' } else { switch ("$($Plano.StatusConsultaAD)") { 'Completa' { 'AD completo' } 'Parcial' { 'AD PARCIAL' } 'Indisponivel' { 'AD indisponível' } 'Falha' { 'AD com falha' } default { 'AD não consultado' } } }
            if ($ehSelecao) {
                # 7.9 — última avaliação da SELEÇÃO sem backup: elegíveis, bloqueados e omitidos à vista
                $resumo = 'Última seleção{0}: {1} elegível(is) · {2} bloqueado(s)/preservado(s) · {3} omitido(s) · {4}' -f $idade, $c.Elegiveis, ($c.Visiveis - $c.Elegiveis), $c.Omitidos, $ad
            } else {
                # 7.8 — proposta: "Última avaliação: 2 candidatos · 1 protegido · AD parcial" (indeterminados continuam à vista)
                $resumo = 'Última avaliação{0}: {1} candidato(s) ({2} autorizado(s)) · {3} protegido(s) · {4} indeterminado(s) · {5}' -f $idade, $c.Candidatos, $c.Autorizados, $c.Bloqueados, $c.Indeterminados, $ad
            }
            if ($c.Removidos -or $c.Falhas -or $c.Abortados) { $resumo += (' · removidos {0}, abortados {1}, falhas {2}' -f $c.Removidos, $c.Abortados, $c.Falhas) }
            if ("$($Plano.StatusConsultaAD)" -in @('Parcial', 'Falha', 'Indisponivel') -or $c.Falhas) { $resNivel = 'Atencao' }
        }
    }
    $modoCurto = if ($Simulacao) { 'simulação' } elseif ($hab.Count -eq 0) { 'só avaliação' } else { 'exclusão habilitada' }
    return [pscustomobject]@{ Titulo = 'Políticas de perfis'; Modo = ('Modo: {0}' -f $modo); ModoCurto = $modoCurto; ModoNivel = $(if ($hab.Count -and -not $Simulacao) { 'Atencao' } else { 'Info' })
                              Linhas = @($linhas); Resumo = $resumo; ResumoNivel = $resNivel }
}
