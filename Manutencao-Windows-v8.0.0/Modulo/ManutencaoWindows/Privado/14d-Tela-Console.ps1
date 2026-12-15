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
      janelas pequenas é Format-TelaPrincipalEnxuta (7.3.3+).
    #>
    $lj = 0; $lb = 0; $aj = 0
    try { $ui = $Host.UI.RawUI; $lj = [int]$ui.WindowSize.Width; $lb = [int]$ui.BufferSize.Width; $aj = [int]$ui.WindowSize.Height } catch { <# host sem console: as dimensões ficam 0 e a conversão usa o padrão #> }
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
    if ($t.Contains('[ATENÇÃO]')) { $t = $t.Replace('[ATENÇÃO]', '[ATENCAO]') }   # 7.3.5 — o marcador da pendência, mesma largura (o resto do texto mantém os acentos)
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
        # 7.3.5 — a página de código ORIGINAL do console (Initialize-Application troca a saída para UTF-8 antes deste teste,
        # que assim nunca disparava); sem ela, a atual
        $cp = if ($Script:Estado -and $Script:Estado.Contains('CodePageConsoleOriginal') -and $Script:Estado.CodePageConsoleOriginal) { [int]$Script:Estado.CodePageConsoleOriginal } else { [Console]::OutputEncoding.CodePage }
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

function Write-TextoTela {
    <#
      7.3.2 — mensagem da tela (aviso, erro, orientação) quebrada por PALAVRA na
      largura da janela (Add-LinhasTextoTela, uma linha = um segmento): antes,
      um Write-Host só e o console partia a palavra na coluna 80. -Recuo vale
      para a 1ª linha e -RecuoDemais para as seguintes (-1 = o mesmo); a cor
      passa pelo adaptador Write-Host (NO_COLOR, contraste).
    #>
    param([string]$Texto, [string]$Cor = 'Padrao', [int]$Recuo = 3, [int]$RecuoDemais = -1)
    $l = New-Object System.Collections.ArrayList
    Add-LinhasTextoTela -Destino $l -Texto $Texto -Cor $Cor -Largura (Get-DimensoesConsole).Largura -Recuo $Recuo -RecuoDemais $RecuoDemais
    Write-LinhasTela -Linhas $l
}

function Get-CoresConsole {
    <#
      EFEITO (LEITURA; 7.3.2): cores ATUAIS de fundo e de frente do console
      ($Host.UI.RawUI). $null sem console ou com valor fora das 16 cores (alguns
      hosts devolvem -1 = "padrão"): sem cores originais válidas, nada é pintado,
      porque não haveria como devolvê-las.
    #>
    try {
        $ui = $Host.UI.RawUI; $f = $ui.BackgroundColor; $t = $ui.ForegroundColor
        if (-not [Enum]::IsDefined([System.ConsoleColor], $f) -or -not [Enum]::IsDefined([System.ConsoleColor], $t)) { return $null }
        return [pscustomobject]@{ Fundo = "$f"; Frente = "$t" }
    } catch { return $null }
}

function Set-CoresConsole {
    <#
      EFEITO (7.3.2): ÚNICO ponto do código que ALTERA o terminal — as cores de
      fundo e de frente do console ($Host.UI.RawUI). Chamado só pelo tema Azul
      (Enable-FundoAzul) e pela volta às cores originais (Restore-CoresConsole).
      Sem SetConsole*, sem Registro. Devolve $true se o console aceitou.
      (Contrato A7.5 da Revisao750, revisto na 7.3.2 por decisão do usuário: o
      terminal muda SÓ com TemaCores=Azul.)
      7.3.3 — e a cor DarkBlue da PALETA do terminal, pela única sequência de
      escape do código (Get-SequenciaPaletaConsole): -RgbAzul redefine a cor
      (o azul-marinho da imagem, ANTES dos atributos); -ReporAzul devolve —
      atributos primeiro, depois a cor original (-RgbAzul) e o OSC 104 (cor do
      esquema no Windows Terminal). Só com o tema Azul decidido com VT.
    #>
    param([Parameter(Mandatory = $true)][System.ConsoleColor]$Fundo, [Parameter(Mandatory = $true)][System.ConsoleColor]$Frente, [int[]]$RgbAzul = $null, [switch]$ReporAzul)
    try {
        $seq = if ($RgbAzul -or $ReporAzul) { Get-SequenciaPaletaConsole -Rgb $RgbAzul -Repor:$ReporAzul } else { '' }
        if ($seq -and -not $ReporAzul) { [Console]::Out.Write($seq); [Console]::Out.Flush() }
        $ui = $Host.UI.RawUI; $ui.BackgroundColor = $Fundo; $ui.ForegroundColor = $Frente
        if ($seq -and $ReporAzul) { [Console]::Out.Write($seq); [Console]::Out.Flush() }
        return $true
    } catch { return $false }
}

function Test-SaidaRedirecionada {
    <# EFEITO (LEITURA; 7.3.2): a saída padrão vai para arquivo ou pipe (não há tela a pintar)? Na dúvida, $true. #>
    try { return [bool][Console]::IsOutputRedirected } catch { return $true }
}

function Enable-FundoAzul {
    <#
      EFEITO (7.3.2): tema Azul. Decide (Get-DecisaoFundoAzul, pura) e, só com
      o contraste comprovado na paleta efetiva, guarda as cores ATUAIS, pinta o
      fundo DarkBlue com texto White e limpa a tela (o azul cobre a janela
      inteira). Idempotente: já pintado, devolve a decisão guardada. As cores
      originais voltam em Restore-CoresConsole — ao sair do menu, ao trocar de
      tema e no finally do ponto de entrada. Devolve a decisão.
      7.3.3 — com VT (Metodo 'Paleta'), a cor DarkBlue vira o azul-marinho da
      imagem também no Windows Terminal; a cor ORIGINAL da paleta (quando
      legível) é guardada para voltar ao sair.
    #>
    $ativo = Get-Variable -Name FundoAzulAtivo -Scope Script -ValueOnly -ErrorAction SilentlyContinue
    if ($ativo) { return $ativo.Decisao }
    $interativo = ("$($Script:Estado.ModoEfetivo)" -eq 'Interativo') -and -not $Silencioso
    $redir = Test-SaidaRedirecionada
    $pal = $null
    if ($interativo -and -not $env:NO_COLOR -and -not $redir) { $pal = Read-PaletaConsole }
    $d = Get-DecisaoFundoAzul -Pedido $true -Interativo $interativo -Silencioso ([bool]$Silencioso) -SemCores ([bool]$env:NO_COLOR) -Redirecionada $redir `
                              -Paleta $(if ($pal) { $pal.Paleta } else { $null }) -FundoAtual $(if ($pal) { $pal.Fundo } else { '' }) `
                              -Vt ([bool]($pal -and $pal.PSObject.Properties['Vt'] -and $pal.Vt)) -Terminal $(if ($pal -and $pal.PSObject.Properties['Terminal']) { "$($pal.Terminal)" } else { '' })
    if (-not $d.Aplicar) { return $d }
    $orig = Get-CoresConsole
    if (-not $orig) { $d.Aplicar = $false; $d.Motivo = 'cores atuais do console ilegíveis: o console não é pintado'; return $d }
    $porPaleta = ("$($d.Metodo)" -eq 'Paleta')
    $rgbOrig = if ($porPaleta -and $pal.Paleta -and $pal.Paleta.ContainsKey('DarkBlue')) { @($pal.Paleta['DarkBlue']) } else { $null }
    $ok = if ($porPaleta) { Set-CoresConsole -Fundo $d.Fundo -Frente $d.Frente -RgbAzul $d.RgbFundo } else { Set-CoresConsole -Fundo $d.Fundo -Frente $d.Frente }
    if (-not $ok) {
        $null = if ($porPaleta) { Set-CoresConsole -Fundo $orig.Fundo -Frente $orig.Frente -RgbAzul $rgbOrig -ReporAzul } else { Set-CoresConsole -Fundo $orig.Fundo -Frente $orig.Frente }   # troca parcial: volta ao que era
        $d.Aplicar = $false; $d.Motivo = 'o console recusou a troca de cores: nada alterado'; return $d
    }
    $Script:FundoAzulAtivo = [pscustomobject]@{ Fundo = $orig.Fundo; Frente = $orig.Frente; Decisao = $d; Paleta = $porPaleta; RgbOriginal = $rgbOrig }
    try { Clear-Host } catch { <# host sem console (saída redirecionada): limpar a tela é só cosmético #> }
    return $d
}

function Restore-CoresConsole {
    <#
      EFEITO (7.3.2): desfaz o tema Azul — devolve as cores de fundo e de frente
      guardadas por Enable-FundoAzul. Sem tema aplicado, não faz nada (o console
      não é tocado). -Limpar limpa a tela depois, para a janela voltar inteira
      às cores do operador (ao sair do menu, antes do relatório final). Devolve
      $true se havia cores a devolver. 7.3.3 — azul pintado pela paleta: volta
      também a cor DarkBlue (a original guardada e a do esquema do terminal).
    #>
    param([switch]$Limpar)
    $ativo = Get-Variable -Name FundoAzulAtivo -Scope Script -ValueOnly -ErrorAction SilentlyContinue
    if (-not $ativo) { return $false }
    $Script:FundoAzulAtivo = $null
    try { $null = if ($ativo.PSObject.Properties['Paleta'] -and $ativo.Paleta) { Set-CoresConsole -Fundo $ativo.Fundo -Frente $ativo.Frente -RgbAzul $ativo.RgbOriginal -ReporAzul } else { Set-CoresConsole -Fundo $ativo.Fundo -Frente $ativo.Frente } } catch { <# console sem cores ajustáveis: nada a restaurar #> }
    if ($Limpar -and -not $Silencioso) { try { Clear-Host } catch { <# host sem console (saída redirecionada): limpar a tela é só cosmético #> } }
    return $true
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
      7.3.3 — a tela é a ENXUTA (Format-TelaPrincipalEnxuta), igual à imagem de referência do usuário:
      os painéis de segurança e de políticas saem daqui e ficam na opção 7; uma linha de estado
      (Get-ModeloEstadoTela) resume os dois, com os alertas. Mesmos modelos, mesmo objeto de tela.
      7.3.4 — com o cabeçalho COMPLETO de antes (o privilégio e o contexto voltaram para ele).
      7.3.5 — cabeçalho da proposta visual com o bloco "Segurança do sistema" (o modelo do painel vai no estado).
    #>
    param([string]$Mensagem)
    $dim = Get-DimensoesConsole
    $cab = Get-ModeloCabecalhoAtual
    # 8.0.0 — + o índice de saúde (só LÊ os modelos das opções 7 e 17 guardados no estado)
    $estado = Get-ModeloEstadoTela -Painel (Get-ModeloPainelAtual) -Politicas (Get-ModeloPoliticasAtual) -Cabecalho $cab -Simulacao ([bool]$Script:Estado.Simulacao) -Saude (Get-ModeloSaudeAtual)
    # 7.3.5 — relógio ATUAL para o bloco "Segurança do sistema": horário e validade pela idade monotônica (coerentes depois da opção 8)
    $estado | Add-Member -NotePropertyName AgoraUtc -NotePropertyValue ([DateTime]::UtcNow) -Force
    $Script:UltimaTela = Format-TelaPrincipalEnxuta -Cabecalho $cab -Menu (Get-ModeloMenuAtual) -Estado $estado `
                                                    -Largura $dim.Largura -Altura $dim.Altura -Mensagem $Mensagem -SomenteMenu:([bool]$Silencioso)
    if (-not $Silencioso) { try { Clear-Host } catch { <# rc4: host sem console (saída redirecionada); limpar a tela é só cosmético #> } }
    # rc6 — tela maior que a janela: mostra a página atual (cabeçalho e
    # alertas fixos; "P" avança). Sem paginação, a tela inteira.
    $pags = @($Script:UltimaTela.Paginas)
    if ($pags.Count -gt 1) { Write-LinhasTela -Linhas $pags[$Script:PaginaTela % $pags.Count] }
    else { Write-LinhasTela -Linhas $Script:UltimaTela.Linhas }
}

function Show-DetalhesDiagnostico {
    <#
      rc2 — detalhes da opção 7 (lidos do estado; nenhuma consulta nova).
      7.3.3 — com a tela principal enxuta, o painel "Políticas de perfis" (regras, backup de cada uma,
      modo e última avaliação) também fica aqui, depois do painel de segurança e dos detalhes.
      7.3.7 — depois dos detalhes, o bloco "Equipamento e Windows" (Add-LinhasEquipamento) com o modelo que a opção 7
      acabou de coletar (Start-DiagnosticoEquipamento); aqui ele só é LIDO do estado.
    #>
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
    Add-LinhaTela -Destino $l -Segmentos @()
    Add-LinhasEquipamento -Destino $l -Modelo $Script:Estado.Equipamento -Largura $dim.Largura   # 7.3.7
    Add-LinhaTela -Destino $l -Segmentos @()
    Add-LinhasPoliticas -Destino $l -Modelo (Get-ModeloPoliticasAtual) -Largura $dim.Largura   # 7.3.3 — saiu da tela principal
    Write-LinhasTela -Linhas $l
}

function Show-Cabecalho {
    <#
      rc2 — cabeçalho das telas secundárias (configurações, menu doméstico): título e versão, sistema e privilégio,
      identidade, contexto, alertas e o NOME do log (o caminho completo fica nos detalhes da opção 7 e no relatório
      final). 7.3.5 — o mesmo estilo da tela principal (Add-LinhasCabecalhoProposta). Silencioso: nada decorativo.
    #>
    if ($Silencioso) { return }
    try { Clear-Host } catch { <# rc4: host sem console; limpar a tela é só cosmético #> }
    $l = New-Object System.Collections.ArrayList
    Add-LinhasCabecalhoProposta -Destino $l -Modelo (Get-ModeloCabecalhoAtual) -Largura (Get-DimensoesConsole).Largura -ComLog
    Add-LinhaTela -Destino $l -Segmentos @()
    Write-LinhasTela -Linhas $l
}

<#
EFEITO (console): pausa até o operador pressionar ENTER para voltar ao menu; não pausa com -NaoPausar ou Silencioso.
#>
function Wait-Enter {
    if ($NaoPausar -or $Silencioso) { return }
    Write-Host ''
    Read-Host '   Pressione ENTER para voltar ao menu' | Out-Null
}
