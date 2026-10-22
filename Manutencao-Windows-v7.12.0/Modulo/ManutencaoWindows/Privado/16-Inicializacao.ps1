# Manutenção Windows Unificada — módulo ManutencaoWindows
# 16-Inicializacao
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 16 — INICIALIZAÇÃO E PONTO DE ENTRADA
# =============================================================================

function Initialize-Application {
    try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
    try { $Host.UI.RawUI.WindowTitle = "$Script:AppNome v$Script:Versao" } catch { }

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
    # 7.5 — -DiasInatividade é LEGADO: a Local >180 dias tem período fixo
    if ($DiasInatividade -and $DiasInatividade -ne 180) {
        Write-Log ('-DiasInatividade {0}: a Local >180 dias tem período FIXO; ela fica BLOQUEADA [MIGRACAO] nesta execução (remova o parâmetro ou use 180).' -f $DiasInatividade) 'AVISO'
    }

    Initialize-RaizesTemporarias -Config $Script:Config
    # 7.5 — cores validadas pela paleta efetiva (só leitura; o terminal nunca é alterado)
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
            try { Add-Content -LiteralPath $Script:Estado.LogFile -Encoding UTF8 -ErrorAction Stop -Value ("ERRO FATAL: $msg`r`n$($_.ScriptStackTrace)") } catch { }
        }
        $codigoSaida = $Script:ExitCode.ErroGeral
    } finally {
        # 7.7 — a trava de execução é liberada ANTES do envio: um coletor lento ou fora do ar não segura
        # outra execução da ferramenta durante o prazo da telemetria
        $null = Exit-BloqueioManutencao
        # 7.6 — telemetria (opt-in; desligada por padrão): nunca lança nem muda o código de saída
        try { $null = Send-TelemetriaManutencao } catch { }
        if (-not $Silencioso) { Write-Host ''; Write-Host ("  Código de saída: {0}" -f $codigoSaida) -ForegroundColor DarkGray }
        # 7.4.0 — a instância criada pela auto-elevação abre outra janela, que
        # fechava sem permitir ler o relatório final (o .bat pausa só a original).
        if ($Elevado -and -not $NaoPausar -and -not $Silencioso) {
            try { Read-Host '  Pressione ENTER para fechar esta janela elevada' | Out-Null } catch { }
        }
    }
    return $codigoSaida
}
