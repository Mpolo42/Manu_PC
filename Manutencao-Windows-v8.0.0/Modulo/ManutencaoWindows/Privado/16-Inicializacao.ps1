# Manutenção Windows Unificada — módulo ManutencaoWindows
# 16-Inicializacao
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 16 — INICIALIZAÇÃO E PONTO DE ENTRADA
# =============================================================================

<#
EFEITO (console e log): prepara a execução: console em UTF-8 e título da janela, configuração (fail-closed), inventário do
ambiente e coerência da configuração, parâmetros da linha de comando, tema de cores, log e assinatura do script.
Devolve o código de saída: Sucesso para seguir; qualquer outro encerra antes de qualquer operação.
#>
function Initialize-Application {
    # 7.3.5 — a página de código ORIGINAL do console, antes da troca para UTF-8: é ela que diz se o recurso ASCII da tela liga
    try { $Script:Estado.CodePageConsoleOriginal = [Console]::OutputEncoding.CodePage } catch { <# host sem console: a página de código original fica desconhecida #> }
    try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { <# host sem console (saída redirecionada): a codificação fica como está #> }
    try { $Host.UI.RawUI.WindowTitle = "$Script:AppNome v$Script:Versao" } catch { <# host sem janela: o título não muda (cosmético) #> }

    $Script:Estado.ModoEfetivo = $Modo
    if ($Modo -eq 'Corporativo') { $Script:Silencioso = $true; $Script:NaoPausar = $true }

    # --- 1) configuração (fail-closed) ---
    $res = Import-AppConfig -Caminho $ConfigPath
    $Script:Config = $res.Config
    $Script:Estado.ConfigOrigem = $res.Origem
    $errosCfg = @($res.Erros)

    # --- 2) ambiente (necessário para regras cruzadas) ---
    $Script:Ambiente = Get-SystemInformation
    # rc4 — identidade da sessão/execução para o cabeçalho (cache; SÓ exibição).
    # Silencioso/Corporativo não exibe cabeçalho: não coleta.
    if (-not $Silencioso) { try { $null = Update-IdentidadeSessao } catch { $Script:Estado.Identidade = $null } }

    $coer = Test-ConfigCoerencia -Config $Script:Config -Ambiente $Script:Ambiente
    $errosCfg += @($coer.Erros)
    $avisosCfg = @($res.Avisos) + @($coer.Avisos)

    # --- 3) parâmetros sobrepõem o arquivo ---
    if ($DiasInatividade) { $Script:Config.DiasInatividade = $DiasInatividade }
    if ($Script:Config.ModoSimulacao -or $Simular -or $Modo -in @('Simulacao', 'Auditoria')) { $Script:Estado.Simulacao = $true }
    if ($Modo -eq 'Auditoria') { $Script:Estado.DestrutivoBloqueado = $true }

    # --- 4) decisão fail-closed sobre configuração inválida ---
    $configInvalida = $errosCfg.Count -gt 0
    $abortar = $false
    if ($configInvalida) {
        if ($res.Explicito -or $Modo -eq 'Corporativo') { $abortar = $true }
        else { $Script:Config = Disable-OperacoesDestrutivas -Config (Get-DefaultConfig) -Motivo 'configuração inválida' }
    }

    # 7.3.2 — tema Azul (TemaCores=Azul, opcional): o fundo é pintado ANTES da primeira mensagem da execução, para a
    # janela inteira ficar azul e as mensagens já saírem com cores validadas contra ele (o Initialize-TemaCores do fim é
    # idempotente). Configuração inválida já caiu nos padrões (Auto) no passo 4, ou a execução vai abortar: nada é pintado.
    if (-not $abortar -and "$($Script:Config.TemaCores)" -eq 'Azul') { try { Initialize-TemaCores } catch { $Script:Estado.TemaCores = $null } }

    # --- 5) log (mesmo em caso de aborto, para deixar rastro) ---
    Start-Logging -Config $Script:Config -Ambiente $Script:Ambiente

    foreach ($e in $errosCfg)  { Write-Log "CONFIGURAÇÃO: $e" 'ERRO' }
    foreach ($a in $avisosCfg) { Write-Log "CONFIGURAÇÃO: $a" 'AVISO' }

    if ($abortar) {
        Write-Log 'Execução abortada: configuração inválida em contexto que exige fail-closed (-ConfigPath explícito ou modo Corporativo).' 'ERRO'
        Set-StatusModulo 'Configuração' 'FALHOU'
        return $Script:ExitCode.ConfiguracaoInvalida
    }
    if ($configInvalida) {
        Write-Log 'Prosseguindo com PADRÕES INTERNOS SEGUROS. Todas as operações destrutivas ficam bloqueadas nesta execução.' 'AVISO'
        Set-StatusModulo 'Configuração' 'PARCIAL'
    }

    if ($Script:Estado.LogIndisponivel) { return $Script:ExitCode.ConfiguracaoInvalida }

    if (-not $Script:Ambiente.Suportado) {
        Write-Log ('Ambiente não suportado: {0}' -f $Script:Ambiente.MotivoNaoSuporte) 'ERRO'
        return $Script:ExitCode.AmbienteNaoSuportado
    }
    if (-not (Test-AssinaturaScript)) { return $Script:ExitCode.AssinaturaInvalida }
    if ($Script:Estado.Simulacao) { Write-Log 'MODO SIMULAÇÃO ATIVO — nenhuma alteração será realizada.' 'SIM' }
    if ($Script:Estado.DestrutivoBloqueado) { Write-Log 'Operações destrutivas bloqueadas nesta execução.' 'INFO' }
    # 7.5 — -DiasInatividade é LEGADO: a Local >180 dias tem período fixo (7.3.4: o valor só é ignorado)
    if ($DiasInatividade -and $DiasInatividade -ne 180) {
        Write-Log ('-DiasInatividade {0}: a Local >180 dias tem período FIXO de 180 dias — o valor é ignorado (parâmetro legado).' -f $DiasInatividade) 'AVISO'
    }

    Initialize-RaizesTemporarias -Config $Script:Config
    # 7.5 — cores validadas pela paleta efetiva (só leitura); 7.3.2 — só o tema Azul, opcional, pinta o fundo (já pintado acima)
    try { Initialize-TemaCores } catch { $Script:Estado.TemaCores = $null }
    return $Script:ExitCode.Sucesso
}

function Invoke-ManutencaoWindows {
    <#
      7.6 — PONTO DE ENTRADA do módulo (até a 7.5 era o corpo de nível superior
      do script único). Recebe os parâmetros já validados pela entrada
      Manutencao-Windows.ps1, publica-os no escopo do módulo — onde as funções
      os leem, como liam no escopo do script —, executa Invoke-Main e DEVOLVE o
      código de saída: quem encerra o processo é a entrada. Uma importação por
      execução (a entrada importa com -Force).
    #>
    [CmdletBinding()]
    param(
        [ValidateSet('Interativo', 'Auditoria', 'Simulacao', 'Corporativo')][string]$Modo = 'Interativo',
        [ValidateSet('Domestico', 'Tecnico')][string]$Interface = 'Tecnico',
        [string[]]$Tarefas,
        [int]$DiasInatividade,
        [string]$ConfigPath,
        [string]$LogPath,
        [switch]$Simular,
        [switch]$Silencioso,
        [switch]$NaoPausar,
        [switch]$RelatorioJson,
        [switch]$RelatorioHtml,
        [switch]$Elevado,
        [string]$CaminhoEntrada
    )
    foreach ($n in @('Modo', 'Interface', 'Tarefas', 'DiasInatividade', 'ConfigPath', 'LogPath', 'Simular', 'Silencioso', 'NaoPausar', 'RelatorioJson', 'RelatorioHtml', 'Elevado')) {
        Set-Variable -Name $n -Scope Script -Value (Get-Variable -Name $n -Scope Local -ValueOnly)
    }
    if ($CaminhoEntrada) { $Script:CaminhoEntrada = $CaminhoEntrada; $Script:RaizApp = Split-Path -Parent $CaminhoEntrada }
    # 7.6 — só a execução REAL liga a coleta paralela (PowerShell 7; ColetaParalela=false desliga); os testes
    # que carregam as funções por dot-source continuam no caminho sequencial, onde os dublês valem
    $Script:ColetaParalela = $true
    $Script:Estado.ModoEfetivo = $Modo

    $ErrorActionPreference = 'Stop'
    $codigoSaida = $Script:ExitCode.ErroGeral
    try {
        $null = Invoke-Main     # 7.3.0: qualquer saída acidental é descartada
        $codigoSaida = [int]$Script:Estado.ExitCodeFinal
    } catch {
        $msg = $_.Exception.Message
        Write-Host ''
        Write-Host "  [ERRO FATAL] $msg" -ForegroundColor Red
        if ($Script:Estado.LogFile) {
            try { Add-Content -LiteralPath $Script:Estado.LogFile -Encoding UTF8 -ErrorAction Stop -Value ("ERRO FATAL: $msg`r`n$($_.ScriptStackTrace)") } catch { <# log não gravável: o erro fatal já saiu no console #> }
        }
        $codigoSaida = $Script:ExitCode.ErroGeral
    } finally {
        # 7.3.2 — tema Azul: as cores originais do console voltam em QUALQUER saída (erro fatal, Ctrl+C, elevação);
        # sem o tema aplicado, nada é tocado. A tela não é limpa aqui: a mensagem de erro precisa continuar visível.
        try { $null = Restore-CoresConsole } catch { <# console sem cores ajustáveis: segue para liberar a trava #> }
        # 7.7 — a trava de execução é liberada ANTES do envio: um coletor lento ou fora do ar não segura
        # outra execução da ferramenta durante o prazo da telemetria
        $null = Exit-BloqueioManutencao
        # 7.6 — telemetria (opt-in; desligada por padrão): nunca lança nem muda o código de saída
        try { $null = Send-TelemetriaManutencao } catch { <# telemetria é opcional: falha no envio nunca muda o código de saída #> }
        if (-not $Silencioso) { Write-Host ''; Write-Host ("  Código de saída: {0}" -f $codigoSaida) -ForegroundColor DarkGray }
        # 7.4.0 — a instância criada pela auto-elevação abre outra janela, que
        # fechava sem permitir ler o relatório final (o .bat pausa só a original).
        if ($Elevado -and -not $NaoPausar -and -not $Silencioso) {
            try { Read-Host '  Pressione ENTER para fechar esta janela elevada' | Out-Null } catch { <# entrada redirecionada (sem operador): fecha sem pausa #> }
        }
    }
    return $codigoSaida
}
