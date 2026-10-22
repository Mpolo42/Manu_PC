# Manutenção Windows Unificada — módulo ManutencaoWindows
# 14g-Tela-Detalhes
# 7.10 — parte de 14c-Tela-Renderizadores da 7.9.1, separada por RESPONSABILIDADE:
# a tela de DETALHES da opção 7 (valores completos que a tela principal abrevia —
# identidade, contexto, relatório final, notas do menu, coleta e fontes) não é a
# tela principal. Só MOVE a definição (o texto da função é o da 7.10); carregado
# pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada
# é executado ao carregar.

# =============================================================================
#  SEÇÃO 14g — TELA: DETALHES DA OPÇÃO 7 (renderizador puro)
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
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Detalhes do diagnóstico' -Cor 'Cyan' -Largura $Largura -Recuo 1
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
    foreach ($g in @(if ($Menu) { $Menu.Grupos })) {
        foreach ($i in @($g.Itens)) {
            if ($i.Nota -and "$($i.Nota.TextoCurto)" -ne "$($i.Nota.Texto)") { & $par ('Opção {0}' -f $i.Numero) ('{0} {1}' -f $i.Nota.Marcador, $i.Nota.Texto) (Get-CorNivel $i.Nota.Nivel) }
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
