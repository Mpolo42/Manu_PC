# Manutenção Windows Unificada — módulo ManutencaoWindows
# 14d-Tela-Console
# 7.9.1 — parte de 14-Interfaces da 7.9.0, dividido por responsabilidade (só MOVE
# definições: o texto de cada função é o da 7.9.0); carregado pelo
# ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é
# executado ao carregar.

# =============================================================================
#  SEÇÃO 14d — TELA: CONSOLE (dimensões, fallback ASCII, escrita, leitura do estado, telas Show-*)
# =============================================================================

function Get-DimensoesConsole {
    <#
      Tamanho VISÍVEL do console (lê só $Host.UI.RawUI; não consulta o
      Windows). rc3: repassa os valores reais — quem decide o layout para
      janelas pequenas é Format-TelaPrincipal.
    #>
    $lj = 0; $lb = 0; $aj = 0
    try { $ui = $Host.UI.RawUI; $lj = [int]$ui.WindowSize.Width; $lb = [int]$ui.BufferSize.Width; $aj = [int]$ui.WindowSize.Height } catch { }
    return (ConvertTo-DimensoesConsole -LarguraJanela $lj -LarguraBuffer $lb -AlturaJanela $aj)
}

# 7.8 — recurso ASCII da tela: símbolos gráficos -> equivalentes ASCII de MESMA largura (o "…" vira "...")
# 7.8 — UM caractere ASCII para cada símbolo: a largura de cada segmento (já calculada pelo
# layout) não muda — "…" vira "." e não "...", senão a linha passaria da largura da janela
$Script:MapaAsciiTela = [ordered]@{
    ([string][char]0x2500) = '-'; ([string][char]0x00B7) = '|'; ([string][char]0x2022) = '*'; ([string][char]0x2014) = '-'; ([string][char]0x2013) = '-'
    ([string][char]0x2026) = '.'; ([string][char]0x2192) = '>'; ([string][char]0x2265) = '>'; ([string][char]0x2264) = '<'; ([string][char]0x00A0) = ' '
}

function ConvertTo-TextoAsciiTela {
    <# PURA (7.8): texto de um segmento com os símbolos gráficos trocados por ASCII (letras acentuadas ficam: estão nas páginas de código do console). #>
    param([string]$Texto)
    $t = "$Texto"
    foreach ($k in $Script:MapaAsciiTela.Keys) { if ($t.Contains($k)) { $t = $t.Replace($k, $Script:MapaAsciiTela[$k]) } }
    return $t
}

function Test-TelaAscii {
    <#
      EFEITO (lê o console; 7.8): a tela deve usar só ASCII nos símbolos? Sim se
      pedido (config TelaAscii=true ou variável de ambiente MW_TELA_ASCII=1) ou
      se a codificação do console não representa "─" e "·" (ex.: página de
      código sem esses caracteres). Fonte raster sem o glifo não é detectável:
      para ela, use a configuração. Nunca altera o terminal.
    #>
    if ("$env:MW_TELA_ASCII" -eq '1') { return $true }
    if ($Script:Config -and $Script:Config.Contains('TelaAscii') -and $Script:Config.TelaAscii -eq $true) { return $true }
    try {
        $cp = [Console]::OutputEncoding.CodePage
        $enc = [Text.Encoding]::GetEncoding($cp, [Text.EncoderFallback]::ExceptionFallback, [Text.DecoderFallback]::ExceptionFallback)
        $null = $enc.GetBytes(([string][char]0x2500) + ([string][char]0x00B7))
        return $false
    } catch { return $true }
}

function Write-LinhasTela {
    <#
      Único ponto que escreve linhas renderizadas: Write-Host por segmento,
      sem ANSI. rc3: cor 'Padrao' = sem -ForegroundColor (cor do tema); o
      ajuste ao fundo claro é feito pelo adaptador Write-Host (Get-CorParaFundo).
      7.8 — com $Script:Estado.TelaAscii, os símbolos gráficos saem em ASCII
      (ConvertTo-TextoAsciiTela); os OBJETOS da tela não mudam.
    #>
    param($Linhas)
    $ascii = [bool]$Script:Estado.TelaAscii
    foreach ($l in @($Linhas)) {
        foreach ($s in @($l)) {
            if ($null -eq $s -or -not "$($s.T)") { continue }
            $txt = if ($ascii) { ConvertTo-TextoAsciiTela $s.T } else { $s.T }
            if ($s.C -and $s.C -ne 'Padrao') { Write-Host $txt -ForegroundColor $s.C -NoNewline } else { Write-Host $txt -NoNewline }
        }
        Write-Host ''
    }
}

function Get-ModeloPainelAtual {
    <# Estado da execução -> modelo do painel. Lê só $Script:Estado/Config/Ambiente; não consulta o Windows. #>
    return (Get-ModeloPainel -Seguranca $Script:Estado.Seguranca -Tentativa $Script:Estado.DiagnosticoTentativa -SolicitacaoUEFI $Script:Estado.SolicitacaoUEFI `
                             -Hora $Script:Estado.Hora -Administrador ([bool]$Script:Ambiente.Administrador) `
                             -VerificacaoInicial ([bool]$Script:Config.VerificarSegurancaNoInicio) -AgoraSeg (Get-SegundosMonotonicos))
}

function Get-ModeloCabecalhoAtual {
    <# Estado da execução -> modelo do cabeçalho (sem consulta ao Windows). 7.11 (Q6): a consulta AD é a ÚLTIMA (Get-ModeloUltimaConsultaAD). #>
    $sel = if ($Script:Estado.SelecaoSemBackup -and $Script:Estado.SelecaoSemBackup.Plano) { $Script:Estado.SelecaoSemBackup.Plano } else { $null }
    return (Get-ModeloCabecalho -AppNome $Script:TituloTela -Versao $Script:Versao -Ambiente $Script:Ambiente -Modo $Script:Estado.ModoEfetivo -Interface $Interface `
                                -Simulacao ([bool]$Script:Estado.Simulacao) -ConfigDegradada ([bool]$Script:Estado.ConfigDegradada) -LogFile $Script:Estado.LogFile `
                                -Identidade $Script:Estado.Identidade -ConsultaAD (Get-ModeloUltimaConsultaAD -Selecao $sel -Legado $Script:Estado.PoliticaInativosAD) `
                                -AgoraSeg (Get-SegundosMonotonicos) -Relatorio (Get-ModeloRelatorioFinalAtual))
}

function Get-ModeloRelatorioFinalAtual {
    <# 7.10 — configuração da sessão + parâmetros da linha de comando -> modelo do relatório final (sem consulta ao Windows). #>
    $jc = [bool](Get-Variable -Name RelatorioJson -Scope Script -ValueOnly -ErrorAction SilentlyContinue)
    $hc = [bool](Get-Variable -Name RelatorioHtml -Scope Script -ValueOnly -ErrorAction SilentlyContinue)
    return (Get-ModeloRelatorioFinal -JsonConfig ([bool]$Script:Config.GerarRelatorioJson) -HtmlConfig ([bool]$Script:Config.GerarRelatorioHtml) -JsonCli $jc -HtmlCli $hc `
                                     -Modo $Script:Estado.ModoEfetivo -LogFile $Script:Estado.LogFile)
}

function Get-AutorizacoesPoliticasAtual {
    <# 7.5 — autorização das TRÊS regras (travas independentes do alvo; AD9Meses já como perfil de domínio). Lê só Estado/Config. 7.9: e a da seleção sem backup. #>
    return [pscustomobject]@{
        Local180 = (Get-DecisaoAutorizacaoExclusao -Politica 'Local180')
        AD9Meses = (Get-DecisaoAutorizacaoExclusao -Politica 'AD9Meses' -Tipo 'Domínio')
        Local365 = (Get-DecisaoAutorizacaoExclusao -Politica 'Local365')
        SemBackupSelecao = (Get-DecisaoAutorizacaoExclusao -Politica 'SemBackupSelecao')
    }
}

function Get-ModeloPoliticasAtual {
    <# 7.5 — Estado/Config -> resumo das políticas da tela principal (sem consulta ao Windows). #>
    # 7.9 — a última avaliação mostrada é a MAIS RECENTE entre as políticas e a seleção sem backup
    $pl = $Script:Estado.PoliticasPerfis
    $sel = if ($Script:Estado.SelecaoSemBackup -and $Script:Estado.SelecaoSemBackup.Plano) { $Script:Estado.SelecaoSemBackup.Plano } else { $null }
    if ($sel -and (-not $pl -or $null -eq $pl.ColetadaEmSeg -or ([double]$sel.ColetadaEmSeg -ge [double]$pl.ColetadaEmSeg))) { $pl = $sel }
    return (Get-ModeloPoliticas -Autorizacoes (Get-AutorizacoesPoliticasAtual) -Simulacao ([bool]$Script:Estado.Simulacao) -Plano $pl -AgoraSeg (Get-SegundosMonotonicos))
}

function Get-ModeloMenuAtual {
    <# rc6 — Estado/Config -> modelo do menu Técnico: fonte ÚNICA da tela principal e dos detalhes (sem consulta ao Windows). #>
    $aut = Get-AutorizacoesPoliticasAtual
    return (Get-ModeloMenuTecnico -Administrador ([bool]$Script:Ambiente.Administrador) -PermitirUEFI ([bool]$Script:Config.PermitirAtualizacaoCertificadosUEFI) `
                                  -Simulacao ([bool]$Script:Estado.Simulacao) -Autorizacao365 $aut.Local365 `
                                  -AutorizacaoManual $aut.Local180 -AutorizacaoAD $aut.AD9Meses -SemBackupAD $true -AutorizacoesPoliticas $aut `
                                  -AutorizacaoSelecao $aut.SemBackupSelecao)   # 7.9 — a 13 é a seleção sem backup
}

$Script:PaginaTela = 0   # rc6 — página atual da tela principal quando ela não cabe na janela

function Show-TelaPrincipal {
    <#
      rc2 — desenha a tela principal do menu Técnico a partir do ESTADO já
      coletado (cache). Redesenhar não consulta TPM, Secure Boot, UEFI, disco,
      NTP, serviços nem tarefas: só lê $Script:Estado e o tamanho do console.
      A última tela fica em $Script:UltimaTela (testes e transcrições).
    #>
    param([string]$Mensagem)
    $dim = Get-DimensoesConsole
    $menu = Get-ModeloMenuAtual
    $Script:UltimaTela = Format-TelaPrincipal -Cabecalho (Get-ModeloCabecalhoAtual) -Painel (Get-ModeloPainelAtual) -Menu $menu `
                                              -Largura $dim.Largura -Altura $dim.Altura -Mensagem $Mensagem -SomenteMenu:([bool]$Silencioso) `
                                              -Politicas (Get-ModeloPoliticasAtual)   # 7.5
    if (-not $Silencioso) { try { Clear-Host } catch { } }   # rc4 — host sem console (saída redirecionada)
    # rc6 — tela maior que a janela: mostra a página atual (cabeçalho e
    # alertas fixos; "P" avança). Sem paginação, a tela inteira.
    $pags = @($Script:UltimaTela.Paginas)
    if ($pags.Count -gt 1) { Write-LinhasTela -Linhas $pags[$Script:PaginaTela % $pags.Count] }
    else { Write-LinhasTela -Linhas $Script:UltimaTela.Linhas }
}

function Show-DetalhesDiagnostico {
    <# rc2 — detalhes da opção 7 (lidos do estado; nenhuma consulta nova). #>
    if ($Silencioso) { return }
    $dim = Get-DimensoesConsole
    $l = New-Object System.Collections.ArrayList
    Add-LinhasDetalhes -Destino $l -Seguranca $Script:Estado.Seguranca -Painel (Get-ModeloPainelAtual) -Tentativa $Script:Estado.DiagnosticoTentativa `
                       -SolicitacaoUEFI $Script:Estado.SolicitacaoUEFI -LogCompleto $Script:Estado.LogFile -Largura $dim.Largura `
                       -Identidade $Script:Estado.Identidade -Sistema (Get-ModeloCabecalhoAtual).Sistema `
                       -Contexto (Get-ModeloCabecalhoAtual).Contexto -ConsultaAD $Script:Estado.PoliticaInativosAD `
                       -Menu (Get-ModeloMenuAtual) -AutorizacaoAD (Get-DecisaoAutorizacaoExclusao -Politica 'Inativos9MesesAD' -Tipo 'Domínio') `
                       -EnderecosIP $(if ($Script:Ambiente.PSObject.Properties['EnderecosIP']) { $Script:Ambiente.EnderecosIP } else { $null }) `
                       -Plano $Script:Estado.PoliticasPerfis -Tema $Script:Estado.TemaCores -Relatorio (Get-ModeloRelatorioFinalAtual)
    Write-LinhasTela -Linhas $l
}

function Show-Cabecalho {
    <#
      rc2 — cabeçalho COMPACTO das telas secundárias (configurações, menu
      doméstico): nome/versão, computador, Windows/build, privilégio e modo,
      mais o NOME do log (o caminho completo fica nos detalhes da opção 7 e no
      relatório final). Silencioso: nada decorativo.
    #>
    if ($Silencioso) { return }
    try { Clear-Host } catch { }   # rc4 — host sem console
    $l = New-Object System.Collections.ArrayList
    Add-LinhasCabecalho -Destino $l -Modelo (Get-ModeloCabecalhoAtual) -Largura (Get-DimensoesConsole).Largura -ComLog
    Add-LinhaTela -Destino $l -Segmentos @()
    Write-LinhasTela -Linhas $l
}

function Wait-Enter {
    if ($NaoPausar -or $Silencioso) { return }
    Write-Host ''
    Read-Host '   Pressione ENTER para voltar ao menu' | Out-Null
}
