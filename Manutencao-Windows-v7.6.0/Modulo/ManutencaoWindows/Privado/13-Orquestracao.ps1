# Manutenção Windows Unificada — módulo ManutencaoWindows (7.6.0)
# 13-Orquestracao
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 13 — ORQUESTRAÇÃO, RELATÓRIOS E CÓDIGO DE SAÍDA
# =============================================================================

# =============================================================================
#  7.3.0 — SERVICING: CHKDSK /scan, DISM RestoreHealth, SFC, DISM componentes
#  Fontes (consultadas em 25/09/2026, a revalidar):
#   - CHKDSK: learn.microsoft.com/windows-server/administration/windows-commands/chkdsk
#   - SFC após DISM RestoreHealth: support.microsoft.com (Using System File Checker)
#   - WinSxS: learn.microsoft.com/.../clean-up-the-winsxs-folder
# =============================================================================

function Get-InterpretacaoChkdsk {
    <#
      Função PURA — tabela própria documentada do CHKDSK (não "não zero = falha"):
        0 nenhum erro | 1 erros encontrados e corrigidos | 2 limpeza realizada
        ou não realizada por falta de /f | 3 não foi possível verificar, erros
        não corrigidos ou não corrigidos por falta de /f.
    #>
    param([object]$Codigo, [string[]]$Linhas = @(), [string]$ErroInicializacao)
    if ($ErroInicializacao) { return [pscustomobject]@{ Status = 'FALHOU'; Resultado = 'NaoIniciado'; Realizado = $false; ReparoOfflinePendente = $false; Motivo = $ErroInicializacao } }
    $txt = ($Linhas -join ' ')
    $offline = [bool]($txt -match 'spotfix|offline|/spotfix|desmonta|reinicializa')
    switch ([int]$Codigo) {
        0 { return [pscustomobject]@{ Status = 'CONCLUÍDO'; Resultado = 'SemErros';          Realizado = $true;  ReparoOfflinePendente = $false; Motivo = 'nenhum erro encontrado' } }
        1 { return [pscustomobject]@{ Status = 'CONCLUÍDO'; Resultado = 'ErrosCorrigidos';   Realizado = $true;  ReparoOfflinePendente = $false; Motivo = 'erros encontrados e corrigidos' } }
        2 { return [pscustomobject]@{ Status = 'CONCLUÍDO'; Resultado = 'LimpezaDoVolume';   Realizado = $true;  ReparoOfflinePendente = $false; Motivo = 'limpeza do volume realizada ou dispensada' } }
        3 { return [pscustomobject]@{ Status = 'PARCIAL';   Resultado = 'ErrosNaoCorrigidos'; Realizado = $false; ReparoOfflinePendente = $true; Motivo = $(if ($offline) { 'problemas exigem reparo offline' } else { 'verificação impossível ou erros não corrigidos' }) } }
        default { return [pscustomobject]@{ Status = 'FALHOU'; Resultado = 'CodigoDesconhecido'; Realizado = $false; ReparoOfflinePendente = $false; Motivo = "código não documentado $Codigo" } }
    }
}

function Get-InterpretacaoDism {
    <#
      Função PURA. 0 = sucesso; 3010 = sucesso com reinicialização pendente
      (não é falha); HRESULTs conhecidos recebem motivo específico; o código
      bruto é sempre preservado pelo chamador.
    #>
    param([object]$Codigo, [string[]]$Linhas = @(), [string]$ErroInicializacao, [string]$Operacao = '')
    if ($ErroInicializacao) { return [pscustomobject]@{ Status = 'FALHOU'; Realizado = $false; ReinicioPendente = $false; LimpezaRecomendada = $null; Motivo = $ErroInicializacao } }
    $recomendada = $null
    foreach ($l in $Linhas) { if ($l -match 'Component Store Cleanup Recommended\s*:\s*(Yes|No)') { $recomendada = ($Matches[1] -eq 'Yes') } }
    $c = [int64]$Codigo
    if ($c -eq 0)    { return [pscustomobject]@{ Status = 'CONCLUÍDO'; Realizado = $true;  ReinicioPendente = $false; LimpezaRecomendada = $recomendada; Motivo = "$Operacao concluído" } }
    if ($c -eq 3010) { return [pscustomobject]@{ Status = 'PENDENTE REINICIALIZAÇÃO'; Realizado = $false; ReinicioPendente = $true; LimpezaRecomendada = $recomendada; Motivo = "$Operacao concluído; reinicialização necessária" } }
    $motivo = switch ($c) {
        -2146498529 { 'arquivos de origem para reparo não encontrados (0x800F081F) — verifique a origem de reparo/GPO' }
        -2146498298 { 'não foi possível baixar os arquivos (0x800F0906) — Windows Update/origem indisponível' }
        -2146498297 { 'download bloqueado por política (0x800F0907) — verifique a GPO de reparo de componentes' }
        default     { ('código {0} (0x{1:X8})' -f $c, ([uint32]($c -band 0xFFFFFFFF))) }
    }
    return [pscustomobject]@{ Status = 'FALHOU'; Realizado = $false; ReinicioPendente = $false; LimpezaRecomendada = $recomendada; Motivo = $motivo }
}

function Get-ResultadoSfc {
    <#
      Função PURA. Não existe tabela oficial e universal de códigos do SFC (e
      esta função não inventa uma): o resultado vem das linhas [SR] do CBS.log
      CORRELACIONADAS a esta execução, mais indícios da própria saída.
      7.4.0 — evidência só vale se:
        - a linha tem carimbo de data/hora (sem carimbo => descartada);
        - o carimbo está na janela [início da execução, fim da execução];
        - a sessão está ÍNTEGRA: marcador de início ("Beginning Verify and
          Repair transaction" / "Verifying N components") seguido de
          "Verify complete".
      E ainda:
        - "Repairing 0 components" NÃO é reparo (a 7.3.0 contava como tal);
        - código de retorno diferente de 0 nunca resulta em CONCLUÍDO
          (evidência completa + código ≠ 0 = Contraditorio, PARCIAL);
        - falha de leitura ou rotação do CBS.log sem início da sessão na janela
          => Indeterminado.
      rc2 — ORDEM DAS TRANSAÇÕES. A rc1 guardava só o PRIMEIRO início e a
      ÚLTIMA conclusão: [início, "Verify complete", novo início sem conclusão]
      com código 0 resultava em CONCLUÍDO/SemViolacoes. Agora as linhas [SR]
      da janela são lidas em ordem como transações:
        - um marcador de início abre uma transação (vários marcadores seguidos,
          como "Verifying N components" + "Beginning Verify and Repair
          transaction", pertencem à MESMA transação aberta);
        - "Verify complete" ou "Repair complete" fecha a transação aberta;
          conclusão sem transação aberta é órfã e não conta como prova;
        - a evidência FINAL decide: se a última transação ficou aberta, a
          verificação não está comprovada (PARCIAL/VerificacaoIncompleta),
          mesmo com código 0 e conclusões anteriores.
      Marcadores observados no CBS.log (o arquivo não é localizado); não há
      lista oficial e universal deles. PENDENTE: confirmar em laboratório, com
      CBS.log real de cada versão suportada do Windows, a sequência de lotes
      ("Verifying N (0x...) components" / "Beginning..." / "Verify complete")
      e o encerramento ("Repair complete").
    #>
    param(
        [object]$Codigo, [string[]]$Linhas = @(), [string[]]$LinhasCbs = @(), [datetime]$Desde,
        [object]$Ate = $null, [string]$ErroInicializacao, [string]$FalhaLeituraCbs, [bool]$CbsRotacionado = $false
    )
    $obj = { param($St, $Res, [bool]$Real, $Mot, $Ev = @()) [pscustomobject]@{ Status = $St; Resultado = $Res; Realizado = $Real; Motivo = $Mot; Evidencias = @($Ev) } }
    if ($ErroInicializacao) { return (& $obj 'FALHOU' 'NaoIniciado' $false $ErroInicializacao) }
    $saida = ($Linhas -join ' ')
    if ($saida -match 'pending|pendente') { return (& $obj 'PENDENTE REINICIALIZAÇÃO' 'ReparoPendente' $false 'reparo do sistema pendente de reinicialização') }
    if ($FalhaLeituraCbs) { return (& $obj 'PARCIAL' 'Indeterminado' $false ("CBS.log ilegível: {0} — resultado não comprovado (código {1})" -f $FalhaLeituraCbs, $Codigo)) }

    $ini = $Desde.AddTicks( - ($Desde.Ticks % [TimeSpan]::TicksPerSecond))
    $fim = if ($null -ne $Ate) { ([datetime]$Ate).AddSeconds(2) } else { $null }
    $sr = @(); $semCarimbo = 0; $foraJanela = 0
    foreach ($l in @($LinhasCbs)) {
        if ("$l" -notmatch '\[SR\]') { continue }
        if ("$l" -notmatch '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})') { $semCarimbo++; continue }
        $t = [datetime]::ParseExact($Matches[1], 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
        if ($t -lt $ini -or ($null -ne $fim -and $t -gt $fim)) { $foraJanela++; continue }
        $sr += "$l"
    }
    $ev = @("linhas [SR] na janela: $($sr.Count)", "descartadas sem carimbo: $semCarimbo", "descartadas fora da janela: $foraJanela", "código: $Codigo")

    # Transações em ORDEM (ver cabeçalho). "Verifying N components" aceita o
    # formato com contador hexadecimal "Verifying N (0x...) components": um
    # marcador de início a mais só pode tornar o resultado MAIS conservador.
    $reInicio = 'Beginning Verify and Repair transaction|Verifying \d+ (\(0x[0-9A-Fa-f]+\) )?components'
    $aberta = $false; $transacoes = 0; $fechadasVerif = 0; $fechadasReparo = 0; $orfas = 0
    $reparos = 0; $naoCorrigido = 0
    foreach ($l in $sr) {
        if ($l -match $reInicio) {
            if (-not $aberta) { $aberta = $true; $transacoes++ }
            continue
        }
        if ($l -match 'Verify complete') { if ($aberta) { $aberta = $false; $fechadasVerif++ } else { $orfas++ }; continue }
        if ($l -match 'Repair complete') { if ($aberta) { $aberta = $false; $fechadasReparo++ } else { $orfas++ }; continue }
        if ($l -match 'Cannot repair') { $naoCorrigido++ }
        if ($l -match 'Repairing corrupted file|Repaired file') { $reparos++ }
        elseif ($l -match 'Repairing (\d+) components' -and $Matches[1] -notmatch '^0+$') { $reparos++ }   # rc5 — sem [int] (número enorme lançava)
    }
    $ev += "sessão iniciada na janela: $($transacoes -gt 0)", "transações [SR]: $transacoes", "concluídas (Verify complete): $fechadasVerif",
           "encerradas (Repair complete): $fechadasReparo", "conclusões órfãs (sem início): $orfas", "última transação sem encerramento: $aberta"

    if ($transacoes -eq 0) {
        $m = if ($CbsRotacionado) { 'CBS.log rotacionado durante a execução e início da sessão não encontrado' } else { 'nenhuma sessão [SR] correlacionada a esta execução' }
        if ($null -ne $Codigo -and [int64]$Codigo -eq 0) { return (& $obj 'PARCIAL' 'Indeterminado' $false "retorno 0, mas $m" $ev) }
        return (& $obj 'FALHOU' 'Indeterminado' $false "retorno $Codigo e $m" $ev)
    }
    if ($naoCorrigido -gt 0) { return (& $obj 'PARCIAL' 'CorrupcaoNaoCorrigida' $false "$naoCorrigido arquivo(s) não reparado(s) — ver CBS.log" $ev) }
    if ($aberta) {
        $m = if ($transacoes -gt 1) { "a última de $transacoes transações [SR] foi iniciada e não tem conclusão na janela — verificação não comprovada (conclusões anteriores não valem pela sessão inteira)" }
             else { 'sessão iniciada sem "Verify complete" na janela — verificação não comprovada' }
        return (& $obj 'PARCIAL' 'VerificacaoIncompleta' $false $m $ev)
    }
    if ($fechadasVerif -eq 0) { return (& $obj 'PARCIAL' 'VerificacaoIncompleta' $false 'nenhuma transação [SR] concluída com "Verify complete" na janela — verificação não comprovada' $ev) }
    if ($null -eq $Codigo -or [int64]$Codigo -ne 0) { return (& $obj 'PARCIAL' 'Contraditorio' $false ("evidência de verificação concluída, mas retorno {0} (código preservado; sem tabela oficial)" -f $Codigo) $ev) }
    if ($reparos -gt 0) { return (& $obj 'CONCLUÍDO' 'Corrigido' $true "$reparos reparo(s) registrado(s)" $ev) }
    return (& $obj 'CONCLUÍDO' 'SemViolacoes' $true 'verificação concluída sem violações' $ev)
}

function Read-CbsDesdeOffset {
    <#
      Efeito (leitura) 7.4.0: lê o CBS.log a partir do deslocamento anotado
      antes do SFC, com compartilhamento de leitura/escrita. Se o arquivo
      encolheu ou foi recriado (rotação), lê o arquivo atual inteiro e marca
      Rotacionado. Retorna Linhas, Rotacionado, Erro.
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho, [long]$Offset = 0, [object]$CriadoAntes = $null)
    try {
        $info = Get-Item -LiteralPath $Caminho -Force -ErrorAction Stop
        $rot = ($info.Length -lt $Offset) -or ($null -ne $CriadoAntes -and $info.CreationTimeUtc -ne [datetime]$CriadoAntes)
        $pos = if ($rot) { 0 } else { $Offset }
        $fs = New-Object IO.FileStream($Caminho, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        try {
            [void]$fs.Seek($pos, [IO.SeekOrigin]::Begin)
            $sr = New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8, $true)
            $texto = $sr.ReadToEnd()
        } finally { $fs.Dispose() }
        return [pscustomobject]@{ Linhas = @($texto -split "`r?`n"); Rotacionado = $rot; Erro = $null }
    } catch {
        return [pscustomobject]@{ Linhas = @(); Rotacionado = $false; Erro = (Get-ErroDescricao $_) }
    }
}

function Test-ReinicializacaoPendente {
    <# Indicadores de reinicialização pendente (CBS, Windows Update, renomeações). #>
    $cbs = Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
    $wu  = Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    $ren = $false
    try { $ren = [bool]((Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -ErrorAction Stop).PendingFileRenameOperations) } catch { }
    return [pscustomobject]@{ CBS = $cbs; WindowsUpdate = $wu; RenomeacoesPendentes = $ren; Servicing = $cbs }
}

function Get-VolumeDoWindows {
    <# Volume da instalação do Windows (nunca presume C: nem o diretório de trabalho). #>
    $letra = $null
    try { $letra = ([IO.Path]::GetPathRoot($env:SystemRoot)).TrimEnd('\') } catch { }
    if ($letra -notmatch '^[A-Za-z]:$') { return $null }
    $fs = $null
    try { $fs = (Get-CimInstance -ClassName Win32_Volume -Filter "DriveLetter='$letra'" -ErrorAction Stop).FileSystem } catch { }
    return [pscustomobject]@{ Letra = $letra; SistemaArquivos = $fs }
}

function Test-PodeExecutarServicing {
    <# Pré-condições comuns: modo, privilégio, instância única. #>
    param([string]$Nome)
    if ($Script:Estado.ModoEfetivo -eq 'Auditoria') { Set-StatusModulo $Nome 'NÃO APLICÁVEL' -Motivo 'auditoria não executa servicing' -Realizado $false; return $false }
    if ($Script:Estado.Simulacao) { return $true }   # simulação segue até o ponto de ação
    if (-not $Script:Ambiente.Administrador) { Set-StatusModulo $Nome 'BLOQUEADO' -Motivo 'privilégios insuficientes' -Realizado $false; return $false }
    if (-not (Enter-BloqueioManutencao)) { Set-StatusModulo $Nome 'BLOQUEADO' -Motivo 'outra instância de manutenção em execução' -Realizado $false; return $false }
    return $true
}

function Invoke-DiagnosticoVolume {
    <#
      CHKDSK /scan no volume do Windows. /scan é online e específico de NTFS;
      em outro sistema de arquivos registra a limitação. Não usa /r, /f,
      desmontagem nem reparo offline. Simulação/Auditoria não executam
      (/scan pode escrever no volume).
    #>
    $nome = 'Volume (CHKDSK /scan)'
    Write-Titulo 'DIAGNÓSTICO DO VOLUME DO WINDOWS (CHKDSK /scan)'
    if (-not (Test-PodeExecutarServicing -Nome $nome)) { return $null }
    $vol = Get-VolumeDoWindows
    if (-not $vol) { Set-StatusModulo $nome 'FALHOU' -Motivo 'volume do Windows não identificado' -Realizado $false; return $null }
    if ($vol.SistemaArquivos -ne 'NTFS') {
        Write-Log ('Volume {0} é {1}: CHKDSK /scan é suportado apenas em NTFS — etapa não aplicável.' -f $vol.Letra, $vol.SistemaArquivos) 'AVISO'
        Set-StatusModulo $nome 'NÃO APLICÁVEL' -Motivo "sistema de arquivos $($vol.SistemaArquivos)" -Realizado $false; return $null
    }
    if ($Script:Estado.Simulacao) { Write-Log ("[SIMULAÇÃO] Seria executado: chkdsk.exe {0} /scan" -f $vol.Letra) 'SIM'; Set-StatusModulo $nome 'SIMULADO' -Realizado $false; return $null }

    $r = Invoke-OperacaoLonga -Arquivo 'chkdsk.exe' -Argumentos @($vol.Letra, '/scan') -Rotulo 'CHKDSK /scan'
    $i = Get-InterpretacaoChkdsk -Codigo $r.Codigo -Linhas $r.Linhas -ErroInicializacao $r.ErroInicializacao
    if ($i.ReparoOfflinePendente) { Write-Log 'Reparo OFFLINE pode ser necessário. Use a ação própria "Agendar reparo offline do volume" (menu Técnico); nada foi agendado automaticamente.' 'AVISO' }
    Set-StatusModulo $nome $i.Status -Resultado $i.Resultado -Motivo $i.Motivo -Realizado $i.Realizado -Tentado $true -CodigoNativo $r.Codigo `
        -Inicio $r.Inicio -Fim $r.Fim -DuracaoSegundos $r.DuracaoSegundos -Evidencias @("volume $($vol.Letra) NTFS")
    return $i
}

function Invoke-ReparoImagemDism {
    <# DISM /RestoreHealth — melhoria ADICIONAL ao pedido original, antes do SFC. #>
    $nome = 'Imagem (DISM RestoreHealth)'
    Write-Titulo 'REPARO DA IMAGEM (DISM /RestoreHealth)'
    if (-not (Test-PodeExecutarServicing -Nome $nome)) { return $null }
    $pend = Test-ReinicializacaoPendente
    if ($pend.CBS) { Write-Log 'Servicing com reinicialização pendente (CBS) — RestoreHealth adiado.' 'AVISO'; Set-StatusModulo $nome 'PENDENTE REINICIALIZAÇÃO' -Motivo 'CBS RebootPending' -Realizado $false; return $null }
    if ($Script:Estado.Simulacao) { Write-Log '[SIMULAÇÃO] Seria executado: DISM.exe /English /Online /Cleanup-Image /RestoreHealth' 'SIM'; Set-StatusModulo $nome 'SIMULADO' -Realizado $false; return $null }
    Write-Log 'A origem de reparo segue a configuração do sistema (Windows Update ou origem definida por GPO); nenhuma origem é forçada.' 'INFO'
    $r = Invoke-OperacaoLonga -Arquivo 'DISM.exe' -Argumentos @('/English', '/Online', '/Cleanup-Image', '/RestoreHealth') -Rotulo 'DISM RestoreHealth'
    $i = Get-InterpretacaoDism -Codigo $r.Codigo -Linhas $r.Linhas -ErroInicializacao $r.ErroInicializacao -Operacao 'RestoreHealth'
    Set-StatusModulo $nome $i.Status -Motivo $i.Motivo -Realizado $i.Realizado -Tentado $true -CodigoNativo $r.Codigo -Inicio $r.Inicio -Fim $r.Fim -DuracaoSegundos $r.DuracaoSegundos
    return $i
}

function Invoke-VerificacaoSfc {
    <# sfc /scannow com correlação do CBS.log desta execução. #>
    $nome = 'Arquivos do sistema (SFC)'
    Write-Titulo 'VERIFICAÇÃO DE ARQUIVOS DO SISTEMA (SFC /scannow)'
    if (-not (Test-PodeExecutarServicing -Nome $nome)) { return $null }
    $pend = Test-ReinicializacaoPendente
    if ($pend.CBS) { Write-Log 'Reparo pendente de reinicialização (CBS) — SFC adiado.' 'AVISO'; Set-StatusModulo $nome 'PENDENTE REINICIALIZAÇÃO' -Motivo 'CBS RebootPending' -Realizado $false; return $null }
    if ($Script:Estado.Simulacao) { Write-Log '[SIMULAÇÃO] Seria executado: sfc.exe /scannow' 'SIM'; Set-StatusModulo $nome 'SIMULADO' -Realizado $false; return $null }

    # 7.4.0 — delimitação por execução: deslocamento e criação do CBS.log
    # anotados ANTES do SFC; depois só o trecho novo é lido.
    $cbsArq = Join-Path $env:SystemRoot 'Logs\CBS\CBS.log'
    $offset = 0L; $criado = $null
    try { $fi = Get-Item -LiteralPath $cbsArq -Force -ErrorAction Stop; $offset = [long]$fi.Length; $criado = $fi.CreationTimeUtc } catch { }
    $desde = Get-Date
    $r = Invoke-OperacaoLonga -Arquivo 'sfc.exe' -Argumentos @('/scannow') -Rotulo 'SFC /scannow'
    $ate = if ($r.Fim) { [datetime]$r.Fim } else { Get-Date }
    $leit = Read-CbsDesdeOffset -Caminho $cbsArq -Offset $offset -CriadoAntes $criado
    if ($leit.Erro) { Write-Log ('CBS.log indisponível para correlação ({0}).' -f $leit.Erro) 'AVISO' }
    if ($leit.Rotacionado) { Write-Log 'CBS.log foi rotacionado durante o SFC: a correlação usa só o arquivo atual.' 'AVISO' }
    $i = Get-ResultadoSfc -Codigo $r.Codigo -Linhas $r.Linhas -LinhasCbs $leit.Linhas -Desde $desde -Ate $ate -ErroInicializacao $r.ErroInicializacao `
                          -FalhaLeituraCbs $leit.Erro -CbsRotacionado $leit.Rotacionado
    Set-StatusModulo $nome $i.Status -Resultado $i.Resultado -Motivo $i.Motivo -Realizado $i.Realizado -Tentado $true -CodigoNativo $r.Codigo -Inicio $r.Inicio -Fim $r.Fim -DuracaoSegundos $r.DuracaoSegundos -Evidencias $i.Evidencias
    return $i
}

function Invoke-ComponentesDism {
    <#
      /AnalyzeComponentStore SEMPRE antes de /StartComponentCleanup. A limpeza
      roda se recomendada, ou sempre quando LimparComponentesSomenteSeRecomendado
      =false (política explícita, registrada). Nunca /ResetBase, nunca apagar
      WinSxS manualmente. Análise/limpeza não reparam corrupção.
    #>
    $nome = 'Componentes (DISM)'
    Write-Titulo 'ARMAZENAMENTO DE COMPONENTES (DISM Analyze/StartComponentCleanup)'
    if (-not (Test-PodeExecutarServicing -Nome $nome)) { return $null }
    if ($Script:Estado.Simulacao) {
        Write-Log '[SIMULAÇÃO] Seria executado: DISM.exe /English /Online /Cleanup-Image /AnalyzeComponentStore' 'SIM'
        Write-Log '[SIMULAÇÃO] StartComponentCleanup dependeria da recomendação obtida (ou da política configurada).' 'SIM'
        Set-StatusModulo $nome 'SIMULADO' -Realizado $false; return $null
    }
    $a = Invoke-OperacaoLonga -Arquivo 'DISM.exe' -Argumentos @('/English', '/Online', '/Cleanup-Image', '/AnalyzeComponentStore') -Rotulo 'DISM AnalyzeComponentStore'
    $ia = Get-InterpretacaoDism -Codigo $a.Codigo -Linhas $a.Linhas -ErroInicializacao $a.ErroInicializacao -Operacao 'AnalyzeComponentStore'
    $Script:Estado.Servicing = [pscustomobject]@{ AnaliseComponentes = ($a.Linhas | Select-Object -Last 15) -join "`n"; LimpezaRecomendada = $ia.LimpezaRecomendada }
    if ($ia.Status -eq 'FALHOU') { Set-StatusModulo $nome 'FALHOU' -Motivo ("análise: {0}" -f $ia.Motivo) -Realizado $false -Tentado $true -CodigoNativo $a.Codigo; return $ia }

    $executar = if ($Script:Config.LimparComponentesSomenteSeRecomendado) { $ia.LimpezaRecomendada -eq $true } else { $true }
    $just = if ($ia.LimpezaRecomendada -eq $true) { 'recomendada pela análise' } elseif (-not $Script:Config.LimparComponentesSomenteSeRecomendado) { 'política explícita: sempre limpar' } else { "não recomendada (resultado da análise: $($ia.LimpezaRecomendada))" }
    Write-Log ("StartComponentCleanup: {0} — {1}." -f $(if ($executar) { 'EXECUTAR' } else { 'NÃO executar' }), $just) 'INFO'
    if (-not $executar) { Set-StatusModulo $nome 'CONCLUÍDO' -Realizado $true -Resultado 'LimpezaNaoNecessaria' -Motivo $just -CodigoNativo $a.Codigo; return $ia }

    $c = Invoke-OperacaoLonga -Arquivo 'DISM.exe' -Argumentos @('/English', '/Online', '/Cleanup-Image', '/StartComponentCleanup') -Rotulo 'DISM StartComponentCleanup'
    $ic = Get-InterpretacaoDism -Codigo $c.Codigo -Linhas $c.Linhas -ErroInicializacao $c.ErroInicializacao -Operacao 'StartComponentCleanup'
    Set-StatusModulo $nome $ic.Status -Motivo ("{0} ({1})" -f $ic.Motivo, $just) -Realizado $ic.Realizado -Tentado $true -CodigoNativo $c.Codigo -Resultado 'LimpezaExecutada' -Inicio $c.Inicio -Fim $c.Fim -DuracaoSegundos $c.DuracaoSegundos
    return $ic
}

function Request-ReparoOfflineVolume {
    <#
      Ação PRÓPRIA (menu Técnico): marca o volume para verificação na próxima
      inicialização com 'fsutil dirty set' — sem resposta automática Y/S, sem
      desmontagem e SEM reiniciar. Exige confirmação digitada.
    #>
    $nome = 'Volume (reparo offline agendado)'
    # 7.4.0 — defesa em profundidade: Auditoria nunca agenda nada.
    if ($Script:Estado.ModoEfetivo -eq 'Auditoria') { Set-StatusModulo $nome 'NÃO APLICÁVEL' -Motivo 'auditoria' -Realizado $false; return }
    $vol = Get-VolumeDoWindows
    if (-not $vol -or -not $Script:Ambiente.Administrador) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'volume não identificado ou sem elevação' -Realizado $false; return }
    if ($Script:Estado.Simulacao) { Write-Log ("[SIMULAÇÃO] Seria executado: fsutil dirty set {0}" -f $vol.Letra) 'SIM'; Set-StatusModulo $nome 'SIMULADO' -Realizado $false; return }
    if ($Silencioso -or $NaoPausar) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'exige operador presente' -Realizado $false; return }
    Write-Host ("  O volume {0} será verificado OFFLINE na PRÓXIMA reinicialização (pode demorar). A máquina NÃO será reiniciada agora." -f $vol.Letra) -ForegroundColor Yellow
    if ((Read-Host '  Digite AGENDAR para confirmar') -cne 'AGENDAR') { Set-StatusModulo $nome 'IGNORADO' -Motivo 'cancelado pelo operador' -Realizado $false; return }
    $r = Invoke-NativeCommand -Arquivo 'fsutil.exe' -Argumentos @('dirty', 'set', $vol.Letra)
    if ($r.Sucesso) { Set-StatusModulo $nome 'PENDENTE REINICIALIZAÇÃO' -Motivo 'verificação offline agendada' -Realizado $false -Tentado $true -CodigoNativo $r.Codigo }
    else { Set-StatusModulo $nome 'FALHOU' -Motivo "fsutil retornou $($r.Codigo)" -Realizado $false -Tentado $true -CodigoNativo $r.Codigo }
}

function Start-ServicingSistema {
    <#
      Ordem (sequencial, nunca concorrente):
        1. CHKDSK /scan  — estado do volume primeiro: reparar imagem sobre um
                           sistema de arquivos com erros pendentes é inútil;
        2. DISM RestoreHealth → 3. SFC — ordem documentada pela Microsoft;
        4. DISM Analyze → StartComponentCleanup — depois do reparo, para não
                           reduzir um armazenamento ainda corrompido.
      Se o volume exigir reparo offline, as etapas mutantes seguintes são
      adiadas e registradas.
    #>
    param([string]$Origem = 'Menu')
    Register-Solicitacao -Tarefas @('Servicing') -Origem $Origem
    $vol = Invoke-DiagnosticoVolume
    if ($vol -and $vol.ReparoOfflinePendente) {
        foreach ($n in @('Imagem (DISM RestoreHealth)', 'Arquivos do sistema (SFC)', 'Componentes (DISM)')) {
            Set-StatusModulo $n 'IGNORADO' -Motivo 'adiado: volume com erros que exigem reparo offline' -Realizado $false
        }
        return
    }
    $null = Invoke-ReparoImagemDism
    $null = Invoke-VerificacaoSfc
    $null = Invoke-ComponentesDism
}

function Invoke-ComProtecao {
    param([scriptblock]$Acao, [string]$Nome)
    try { & $Acao }
    catch {
        Write-Log ("Falha no módulo '{0}': {1}" -f $Nome, (Get-ErroDescricao $_)) 'ERRO'
        Write-Log ("Detalhe: {0}" -f $_.ScriptStackTrace) 'DETAL' -SemConsole
        Set-StatusModulo $Nome 'FALHOU'
    }
}

function Start-Cleanup {
    param([switch]$Rapida)
    Write-Titulo $(if ($Rapida) { 'LIMPEZA RÁPIDA' } else { 'LIMPEZA COMPLETA' })
    $antes = Get-EspacoLivre

    Clear-WindowsTemp
    if ($Rapida) { Set-StatusModulo 'Prefetch' 'IGNORADO' } else { Clear-Prefetch }
    Clear-UserTemp
    Clear-BrowserCaches

    if (-not $Script:Estado.Simulacao) {
        $depois = Get-EspacoLivre
        Write-Log ('Espaço livre em {0}: antes {1} | depois {2} | variação {3}' -f `
            $env:SystemDrive, (Format-Bytes $antes), (Format-Bytes $depois), (Format-Bytes ($depois - $antes))) 'INFO'
    }
}


function Invoke-PreparacaoInicial {
    <#
      Preparação ÚNICA por execução, depois da decisão de elevação e antes do
      menu/despacho:
        1. sincronização de hora (execução operacional: Interativo/Corporativo);
        2. verificação de TPM, Secure Boot e certificados UEFI (somente leitura);
        3. avaliação da referência temporal.
      Auditoria não sincroniza (só lê a fonte); Simulação só registra o que faria.
      Abrir o menu aciona SOMENTE isto — nenhuma exclusão acontece aqui.
    #>
    if ($Script:Estado.PreparacaoConcluida) { return }
    Write-Titulo 'PREPARAÇÃO INICIAL'
    if ($Script:Config.SincronizarHoraNoInicio) {
        Register-Solicitacao -Modulos @('Data/hora') -Origem 'Preparacao'
        Invoke-ComProtecao { Sync-SystemTime -Origem 'Preparacao' } 'Data/hora'
    } else { Write-Log 'SincronizarHoraNoInicio=false: sincronização inicial desativada.' 'INFO' }
    if ($Script:Config.VerificarSegurancaNoInicio) {
        Register-Solicitacao -Modulos @('TPM', 'Secure Boot', 'Certificados UEFI (inventário)') -Origem 'Preparacao'
        Invoke-ComProtecao { $null = Start-SystemDiagnostics -Origem 'Preparacao' } 'Diagnóstico'
    } else { Write-Log 'VerificarSegurancaNoInicio=false: verificação inicial desativada; o painel fica "Não consultado" até a opção 7.' 'INFO' }
    $Script:Estado.PreparacaoConcluida = $true
}

function Start-FullMaintenance {
    <#
      Manutenção completa (ordem justificada em Start-ServicingSistema):
        volume -> imagem -> arquivos do sistema -> componentes -> limpeza
        existente -> política de usuários -> relatório.
      Hora e verificações de segurança já rodaram na preparação (flag por
      RunId: não são repetidas).
      7.4.0 — a manutenção completa NUNCA exclui contas ou perfis, em nenhuma
      interface (na 7.3.0 a Técnica aplicava a política >365 dias sem backup).
      Aqui a política roda só como LEVANTAMENTO; a exclusão existe apenas como
      opção/tarefa explícita (menu Técnico 13 / -Tarefas ExcluirInativos365).
    #>
    param([string]$Origem = 'Menu')
    Write-Titulo 'MANUTENÇÃO COMPLETA'
    Register-Solicitacao -Tarefas @('Hora', 'Diagnostico', 'WindowsTemp', 'Prefetch', 'UserTemp', 'Navegadores') -Origem $Origem
    Invoke-PreparacaoInicial
    if ($Script:Config.ExecutarServicingNaManutencaoCompleta -and $Interface -ne 'Domestico') {
        Invoke-ComProtecao { Start-ServicingSistema -Origem $Origem } 'Servicing'
    }
    Invoke-ComProtecao { Start-Cleanup } 'Limpeza'
    if ($Interface -eq 'Domestico') {
        Invoke-ComProtecao { Invoke-GestaoUsuarios -SomenteAuditoria } 'Perfis de usuário'
        Write-Log 'Interface doméstica: usuários antigos apenas LISTADOS.' 'INFO'
    } else {
        # 7.5 — só AVALIAÇÃO local das três regras (decisão única), sem AD e sem remover
        Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Todas' -Acao 'Avaliar' -Origem $Origem } $Script:NomesModuloRegra['Todas']
        Write-Log 'Manutenção completa NÃO exclui perfis nem consulta o AD: as políticas foram só AVALIADAS localmente (perfis de domínio ficam indeterminados). Exclusão: opção 5 (ou 13) / tarefas RemoverPerfisLocal180, RemoverPerfisAD9Meses, RemoverPerfisLocal365.' 'INFO'
    }
}

function Get-TarefasValidas {
    return @('Diagnostico', 'AuditoriaUsuarios', 'Hora', 'WindowsTemp', 'Prefetch', 'UserTemp', 'Navegadores',
             'ExcluirInativos365', 'Servicing', 'ChkdskScan', 'DismRestoreHealth', 'Sfc',
             'DismComponentes', 'AtualizarCertificadosUEFI', 'Tudo',
             # rc6 — política Inativos9MesesAD: avaliação (somente leitura) e remoção
             'AvaliarInativosAD', 'RemoverPerfisInativosAD',
             # 7.5 — políticas de perfis pela decisão única: avaliar (todas as regras,
             # somente leitura) e remover POR REGRA (tarefa + permissões explícitas)
             'AvaliarPerfisInativos', 'RemoverPerfisLocal180', 'RemoverPerfisAD9Meses', 'RemoverPerfisLocal365')
}

# 7.5 — tarefas LEGADAS mantidas com mapeamento EXPLÍCITO (registrado no log):
# a semântica é a da 7.5 e a autorização exige VersaoConfig=2 e a chave própria
# da regra — configuração antiga nunca é consentimento.
$Script:TarefasLegadasMapeadas = @{
    'ExcluirInativos365'      = "Tarefa legada 'ExcluirInativos365' = RemoverPerfisLocal365 (regra Local >365 dias, SEM backup; contas locais sem perfil só com LastLogon confiável e PermitirRemoverContaLocal). Autorização: PermitirPoliticaLocal365 (ExcluirInativos365SemBackup não autoriza mais nada)."
    'RemoverPerfisInativosAD' = "Tarefa legada 'RemoverPerfisInativosAD' = RemoverPerfisAD9Meses (7.5: o logon no AD há mais de 9 meses basta, independente do uso local; SEM backup). Autorização: PermitirPoliticaAD9Meses (PermitirRemoverPerfisInativosAD não autoriza mais nada)."
}

# 7.4.0 — tarefas DESCONTINUADAS: recusadas com código 7 e orientação explícita,
# nunca convertidas em silêncio. 'ExclusaoUsuarios' significava AUDITORIA até a
# 7.2.x e EXCLUSÃO REAL na 7.3.0; qualquer mapeamento automático surpreenderia
# uma das duas bases de automações.
$Script:TarefasDescontinuadas = @{
    'ExclusaoUsuarios' = "'ExclusaoUsuarios' foi DESCONTINUADA na 7.4.0 (significava auditoria até a 7.2.x e exclusão real na 7.3.0). Use 'AuditoriaUsuarios' para listar ou 'ExcluirInativos365' para excluir (esta exige ExcluirContasLocais=true e ExcluirInativos365SemBackup=true)."
}

function Get-ModulosDaTarefa {
    <# Mapeia um valor de -Tarefas (ou opção de menu) para os módulos que ele deve executar. #>
    param([string]$Tarefa)
    switch ($Tarefa) {
        'Diagnostico'               { return @('Diagnóstico', 'TPM', 'Secure Boot', 'Certificados UEFI (inventário)') }
        'Hora'                      { return @('Data/hora') }
        'WindowsTemp'               { return @('Windows Temp') }
        'Prefetch'                  { return @('Prefetch') }
        'UserTemp'                  { return @('Temporários de perfis') }
        'Navegadores'               { return @(Get-CatalogoNavegadores | ForEach-Object { $_.Chave }) }
        'AuditoriaUsuarios'         { return @('Perfis de usuário') }
        'ExcluirInativos365'        { return @('Perfis inativos 365') }
        'Servicing'                 { return @('Volume (CHKDSK /scan)', 'Imagem (DISM RestoreHealth)', 'Arquivos do sistema (SFC)', 'Componentes (DISM)') }
        'ChkdskScan'                { return @('Volume (CHKDSK /scan)') }
        'DismRestoreHealth'         { return @('Imagem (DISM RestoreHealth)') }
        'Sfc'                       { return @('Arquivos do sistema (SFC)') }
        'DismComponentes'           { return @('Componentes (DISM)') }
        'AtualizarCertificadosUEFI' { return @('Certificados UEFI (atualização)') }
        'AvaliarInativosAD'         { return @($Script:NomeModuloInativosAD) }
        'RemoverPerfisInativosAD'   { return @($Script:NomeModuloInativosAD) }
        'AvaliarPerfisInativos'     { return @($Script:NomesModuloRegra['Todas']) }
        'RemoverPerfisLocal180'     { return @($Script:NomesModuloRegra['Local180']) }
        'RemoverPerfisAD9Meses'     { return @($Script:NomesModuloRegra['AD9Meses']) }
        'RemoverPerfisLocal365'     { return @($Script:NomesModuloRegra['Local365']) }
        default                     { return @() }
    }
}

function Start-CorporateRun {
    <#
      Não interativo e fail-closed. -Tarefas já foi validado em Invoke-Main,
      ANTES de qualquer mudança no relógio.
      Sem -Tarefas: Diagnostico + AuditoriaUsuarios.
      'Tudo' mantém o escopo da 7.2.x (Diagnostico, Hora, WindowsTemp,
      Prefetch, UserTemp, Navegadores, AuditoriaUsuarios) — NÃO inclui
      exclusão, servicing nem certificados, para não mudar automações antigas.
      7.4.0: 'ExclusaoUsuarios' é recusada (código 7) por Get-TarefasNormalizadas;
      a exclusão só ocorre com 'ExcluirInativos365' e as duas travas ligadas.
    #>
    Write-Titulo 'EXECUÇÃO CORPORATIVA (NÃO ASSISTIDA)'
    $norm = Get-TarefasNormalizadas -Entrada $Tarefas
    if ($norm.Erros.Count -gt 0) {
        foreach ($e in $norm.Erros) { Write-Log $e 'ERRO' }
        $Script:Estado.TarefasInvalidas = $true; Set-StatusModulo 'Tarefas' 'FALHOU' -Realizado $false; return
    }
    # 7.6 — expansão (padrão e 'Tudo') pela fonte única Get-TarefasEfetivas, a mesma do pré-voo
    $pedidas = @($norm.Lista)
    $lista = @(Get-TarefasEfetivas -Lista $pedidas)
    if ($pedidas.Count -eq 0) {
        Write-Log 'Nenhuma -Tarefas informada: apenas Diagnóstico e Auditoria (padrão conservador).' 'INFO'
    } elseif ($pedidas -contains 'Tudo') {
        Write-Log "'Tudo' = Diagnostico, Hora, WindowsTemp, Prefetch, UserTemp, Navegadores, AuditoriaUsuarios (sem exclusão, servicing ou certificados)." 'INFO'
    }
    $Script:Estado.TarefasExec = $lista
    $Script:Estado.TarefasSolicitadas = @($lista)
    Register-Solicitacao -Tarefas $lista -Origem 'Corporativo'
    Write-Log ('Tarefas: {0}' -f ($lista -join ', ')) 'INFO'

    foreach ($t in $lista) {
        switch ($t) {
            'Diagnostico'               { Invoke-ComProtecao { $null = Start-SystemDiagnostics -Origem 'Corporativo' } 'Diagnóstico' }
            'Hora'                      { Invoke-ComProtecao { Sync-SystemTime -Origem 'Corporativo' } 'Data/hora' }
            'WindowsTemp'               { Invoke-ComProtecao { Clear-WindowsTemp } 'Windows Temp' }
            'Prefetch'                  { Invoke-ComProtecao { Clear-Prefetch } 'Prefetch' }
            'UserTemp'                  { Invoke-ComProtecao { Clear-UserTemp } 'Temporários de perfis' }
            'Navegadores'               { Invoke-ComProtecao { Clear-BrowserCaches } 'Navegadores' }
            'AuditoriaUsuarios'         { Invoke-ComProtecao { Invoke-GestaoUsuarios -SomenteAuditoria } 'Perfis de usuário' }
            'ExcluirInativos365'        { Write-Log $Script:TarefasLegadasMapeadas['ExcluirInativos365'] 'AVISO'
                                          Invoke-ComProtecao { Invoke-PoliticaInativos365 -Origem 'Corporativo' } 'Perfis inativos 365' }
            'AvaliarInativosAD'         { Invoke-ComProtecao { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' -SomenteLevantamento } $Script:NomeModuloInativosAD }
            'RemoverPerfisInativosAD'   { Write-Log $Script:TarefasLegadasMapeadas['RemoverPerfisInativosAD'] 'AVISO'
                                          Invoke-ComProtecao { Invoke-PoliticaInativos9MesesAD -Origem 'Corporativo' } $Script:NomeModuloInativosAD }
            # 7.5 — decisão única: avaliar (somente leitura, com AD) e remover por regra
            'AvaliarPerfisInativos'     { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Todas' -Acao 'Avaliar' -Origem 'Corporativo' -ConsultarAD } $Script:NomesModuloRegra['Todas'] }
            'RemoverPerfisLocal180'     { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Local180' -Acao 'Remover' -Origem 'Corporativo' -ConsultarAD } $Script:NomesModuloRegra['Local180'] }
            'RemoverPerfisAD9Meses'     { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'AD9Meses' -Acao 'Remover' -Origem 'Corporativo' -ConsultarAD } $Script:NomesModuloRegra['AD9Meses'] }
            'RemoverPerfisLocal365'     { Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Local365' -Acao 'Remover' -Origem 'Corporativo' -ConsultarAD } $Script:NomesModuloRegra['Local365'] }
            'Servicing'                 { Invoke-ComProtecao { Start-ServicingSistema -Origem 'Corporativo' } 'Servicing' }
            'ChkdskScan'                { Invoke-ComProtecao { $null = Invoke-DiagnosticoVolume } 'Volume (CHKDSK /scan)' }
            'DismRestoreHealth'         { Invoke-ComProtecao { $null = Invoke-ReparoImagemDism } 'Imagem (DISM RestoreHealth)' }
            'Sfc'                       { Invoke-ComProtecao { $null = Invoke-VerificacaoSfc } 'Arquivos do sistema (SFC)' }
            'DismComponentes'           { Invoke-ComProtecao { $null = Invoke-ComponentesDism } 'Componentes (DISM)' }
            'AtualizarCertificadosUEFI' { Invoke-ComProtecao { Invoke-AtualizacaoCertificadosUEFI -Origem 'Corporativo' } 'Certificados UEFI (atualização)' }
            default                     { Write-Log "Tarefa desconhecida ignorada: $t" 'AVISO' }
        }
    }
}

function Set-CodigoSaidaFinal {
    <# O código de saída vive no ESTADO — nunca no pipeline de saída. #>
    param([int]$Codigo)
    $Script:Estado.ExitCodeFinal = $Codigo
}

function Invoke-Main {
    <#
      7.3.0: nada é devolvido pelo pipeline. O código de saída fica em
      $Script:Estado.ExitCodeFinal — antes, texto do relatório (modo silencioso)
      e o inteiro de retorno se misturavam e iam juntos para 'exit'.
      Ordem: configuração -> tarefas corporativas -> elevação -> preparação
      -> menu/despacho -> relatório.
    #>
    $codigo = Initialize-Application
    if ($codigo -ne $Script:ExitCode.Sucesso) {
        $Script:Estado.StatusFinal = 'FALHA'
        Set-CodigoSaidaFinal $codigo
        Write-JsonReport
        return
    }

    # Tarefas corporativas validadas ANTES de qualquer mudança (relógio incluso).
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo') {
        $pre = Get-TarefasNormalizadas -Entrada $Tarefas
        if ($pre.Erros.Count -gt 0) {
            foreach ($e in $pre.Erros) { Write-Log $e 'ERRO' }
            Write-Log 'Tarefas inválidas: execução abortada antes de qualquer alteração (inclusive do relógio).' 'ERRO'
            $Script:Estado.TarefasInvalidas = $true
            Set-StatusModulo 'Tarefas' 'FALHOU' -Realizado $false -Motivo 'tarefa inválida'
            $null = Write-FinalReport
            return
        }
        # 7.6 — PRÉ-VOO por tarefa: requisitos das tarefas PEDIDAS antes de qualquer alteração
        # (relógio incluso). Aborta só quando uma tarefa depende do que falta: 2 sem admin, 10 sem AD/Secure Boot.
        $pv = Invoke-PreVoo -Tarefas @($pre.Lista)
        if ($pv.Resultado -ne 'Aprovado') {
            $Script:Estado.PreVooCodigo = [int]$pv.CodigoSaida
            Set-StatusModulo 'Pré-voo' 'FALHOU' -Realizado $false -Motivo $pv.Motivo
            $null = Write-FinalReport
            return
        }
    }

    if (-not $Script:Ambiente.Administrador) {
        Show-RequisitosAdministrador
        if ($Script:Estado.ModoEfetivo -eq 'Corporativo') {
            Write-Log 'Modo Corporativo sem elevação: operações que exigem administrador serão BLOQUEADAS e registradas.' 'AVISO'
        } elseif (-not $NaoPausar -and -not $Elevado) {
            if ((Read-Host '   Reiniciar como administrador agora? (S/N)') -match '^[SsYy]') {
                if (Request-Elevacao) {
                    $rc = if ($null -ne $Script:Estado.ExitCodeElevado) { [int]$Script:Estado.ExitCodeElevado } else { $Script:ExitCode.Sucesso }
                    Write-Log ('Encerrando a instância limitada; código da instância elevada: {0}.' -f $rc) 'INFO'
                    Set-CodigoSaidaFinal $rc
                    return
                }
                Write-Log 'Elevação não concluída — seguindo em modo limitado.' 'AVISO'
            }
        }
    }

    Invoke-PreparacaoInicial

    switch ($Script:Estado.ModoEfetivo) {
        'Corporativo' { Start-CorporateRun }
        'Auditoria'   { Invoke-ComProtecao { Start-Audit } 'Auditoria' }
        'Simulacao'   { Invoke-ComProtecao { Start-Simulation } 'Simulação' }
        default       { if ($Interface -eq 'Domestico') { Show-MenuDomestico } else { Show-MenuTecnico } }
    }
    # 7.6 — opção [ADM] do menu relançou a ferramenta ELEVADA: esta instância limitada só encerra, com o
    # código da elevada (mesma regra da elevação oferecida no início)
    if ($Script:Estado.EncerradoPorElevacao) {
        $rc = if ($null -ne $Script:Estado.ExitCodeElevado) { [int]$Script:Estado.ExitCodeElevado } else { $Script:ExitCode.Sucesso }
        Write-Log ('Encerrando a instância limitada; código da instância elevada: {0}.' -f $rc) 'INFO'
        Set-CodigoSaidaFinal $rc
        Exit-BloqueioManutencao
        return
    }
    $null = Write-FinalReport
    Exit-BloqueioManutencao
}

function Start-Audit {
    <# Somente leitura: só o log/relatório é criado. #>
    Write-Titulo 'AUDITORIA DO SISTEMA (SOMENTE LEITURA)'
    $anterior = $Script:Estado.Simulacao
    $Script:Estado.Simulacao = $true

    Invoke-ComProtecao { Start-SystemDiagnostics | Out-Null } 'Diagnóstico'

    Write-Titulo 'INVENTÁRIO DE TEMPORÁRIOS (enumeração segura, profundidade limitada)'
    foreach ($p in (Get-PerfisNoDisco)) {
        foreach ($sub in @('AppData\Local\Temp', 'AppData\Local\Microsoft\Windows\INetCache', 'AppData\Local\CrashDumps')) {
            $c = Join-Path $p.FullName $sub
            if (-not (Test-Path -LiteralPath $c)) { continue }
            $m = Measure-FolderSafely -Caminho $c -NivelMaximo 6
            Write-Log ('{0}\{1}: {2} arquivo(s), {3}{4}' -f $p.Name, $sub, $m.Arquivos, (Format-Bytes $m.Bytes),
                       $(if ($m.Inacessiveis -gt 0) { " ($($m.Inacessiveis) item(ns) inacessível(is))" } else { '' })) 'INFO'
        }
    }
    if ($Script:Ambiente.Administrador) {
        foreach ($c in @((Join-Path $env:SystemRoot 'Temp'), (Join-Path $env:SystemRoot 'Prefetch'))) {
            if (-not (Test-Path -LiteralPath $c)) { continue }
            $m = Measure-FolderSafely -Caminho $c -NivelMaximo 6
            Write-Log ('{0}: {1} arquivo(s), {2}' -f $c, $m.Arquivos, (Format-Bytes $m.Bytes)) 'INFO'
        }
    }

    Write-Titulo 'NAVEGADORES DETECTADOS'
    $navs = Get-NavegadoresInstalados
    if ($navs.Count -eq 0) { Write-Log 'Nenhum navegador suportado detectado.' 'INFO' }
    foreach ($n in $navs) {
        Write-Log ('{0} — perfil de usuário: {1} | em execução: {2}' -f $n.Navegador, $n.UsuarioPasta, (Test-NavegadorEmUso -Processo $n.Processo)) 'INFO'
    }

    # 7.5 — avaliação das TRÊS regras (decisão única), somente leitura e sem AD
    Invoke-ComProtecao { Invoke-GestaoUsuarios -SomenteAuditoria } 'Perfis de usuário'

    $Script:Estado.Simulacao = $anterior
    Set-StatusModulo 'Auditoria' 'CONCLUÍDO'
}

function Start-Simulation {
    $anterior = $Script:Estado.Simulacao
    $Script:Estado.Simulacao = $true

    Write-Titulo '[SIMULAÇÃO] NENHUMA ALTERAÇÃO SERÁ REALIZADA'
    Write-Log 'Arquivos, contas, perfis, registro, serviços e configurações permanecem intactos.' 'SIM'

    Invoke-ComProtecao { Sync-SystemTime } 'Data/hora'
    Invoke-ComProtecao { Start-SystemDiagnostics | Out-Null } 'Diagnóstico'
    Invoke-ComProtecao { Start-ServicingSistema -Origem 'Simulacao' } 'Servicing'
    Invoke-ComProtecao { Start-Cleanup } 'Limpeza'
    Invoke-ComProtecao { Invoke-AtualizacaoCertificadosUEFI -Origem 'Simulacao' } 'Certificados UEFI (atualização)'
    # 7.5 — políticas de perfis em WhatIf pela decisão única: todas as regras,
    # AD consultado (somente leitura); nada é copiado, removido ou gravado.
    if ($Interface -eq 'Domestico') {
        Invoke-ComProtecao { Invoke-GestaoUsuarios -SomenteAuditoria } 'Perfis de usuário'
    } else {
        Invoke-ComProtecao { Invoke-PoliticasPerfis -Escopo 'Todas' -Acao 'Remover' -Origem 'Simulacao' -ConsultarAD } $Script:NomesModuloRegra['Todas']
    }

    Write-Titulo 'RESULTADO DA SIMULAÇÃO'
    Write-Log ('Arquivos que seriam removidos: {0}' -f $Script:Stats.ArquivosRemovidos) 'SIM'
    Write-Log ('Arquivos que seriam ignorados: {0}' -f $Script:Stats.ArquivosIgnorados) 'SIM'
    Write-Log ('Espaço que seria liberado: {0}' -f (Format-Bytes $Script:Stats.EspacoLiberado)) 'SIM'
    Write-Log ('Perfis candidatos: {0} | selecionados: {1}' -f $Script:Stats.UsuariosElegiveis, $Script:Stats.UsuariosSelecionados) 'SIM'
    Write-Log 'Nenhuma alteração foi realizada.' 'SIM'

    $Script:Estado.Simulacao = $anterior
}

function Get-StatusFinal {
    if ($Script:Estado.Cancelado) { return 'CANCELADO' }
    if ($Script:Estado.JsonObrigatorioFalhou) { return 'SUCESSO PARCIAL' }

    # 7.2.2 — o resultado de uma tarefa EXPLICITAMENTE solicitada não pode ser
    # engolido pelo total. Ex.: -Tarefas Hora com /resync falhando => PARCIAL.
    $solicitadosFalhos = @($Script:ModulosDetalhe.Values | Where-Object { $_.Solicitado -and $_.Status -eq 'FALHOU' })
    if ($solicitadosFalhos.Count -gt 0) { return 'FALHA' }
    $solicitadosParciais = @($Script:ModulosDetalhe.Values | Where-Object {
        $_.Solicitado -and ($_.Status -in @('PARCIAL', 'IGNORADO', 'BLOQUEADO', 'NÃO EXECUTADO', 'PENDENTE REINICIALIZAÇÃO')) })
    if ($solicitadosParciais.Count -gt 0) { return 'SUCESSO PARCIAL' }
    if ($Script:Stats.Erros -gt 0 -and ($Script:Stats.ArquivosRemovidos -gt 0 -or $Script:Stats.UsuariosExcluidos -gt 0)) { return 'SUCESSO PARCIAL' }
    if ($Script:Stats.Erros -gt 0) { return 'FALHA' }
    if ($Script:Stats.ArquivosIgnorados -gt 0 -or $Script:Stats.UsuariosComFalha -gt 0 -or $Script:Stats.UsuariosAbortados -gt 0) { return 'SUCESSO PARCIAL' }
    return 'SUCESSO'
}

function Get-ExitCodeFinal {
    param([string]$Status)
    if ($Script:Estado.TarefasInvalidas) { return $Script:ExitCode.ConfiguracaoInvalida }
    if ($Script:Estado.PreVooCodigo) { return [int]$Script:Estado.PreVooCodigo }   # 7.6 — pré-voo abortou (2 ou 10)
    if ($Script:Estado.JsonObrigatorioFalhou) { return $Script:ExitCode.ErroParcial }
    if ($Script:Estado.Cancelado) { return $Script:ExitCode.OperacaoCancelada }
    if (-not $Script:Ambiente.Administrador -and $Script:Stats.OperacoesIgnoradas -gt 0 -and $Script:Stats.ArquivosRemovidos -eq 0) { return $Script:ExitCode.PrivilegioInsuf }
    if ($Script:Stats.UsuariosComFalha -gt 0) { return $Script:ExitCode.FalhaExclusaoUsuario }
    if ($Status -eq 'FALHA') { return $Script:ExitCode.FalhaLimpeza }
    if ($Status -eq 'SUCESSO PARCIAL') { return $Script:ExitCode.ErroParcial }
    return $Script:ExitCode.Sucesso
}

function Get-HashArquivo {
    <# SHA256 de um arquivo, para rastreabilidade em auditoria. #>
    param([string]$Caminho)
    if (-not $Caminho -or -not (Test-Path -LiteralPath $Caminho)) { return $null }
    try { return (Get-FileHash -LiteralPath $Caminho -Algorithm SHA256 -ErrorAction Stop).Hash } catch { return $null }
}

function Write-JsonReport {
    <# Relatório estruturado para RMM/Intune/SCCM. Sem dados pessoais. #>
    if (-not ($Script:Config.GerarRelatorioJson -or $RelatorioJson -or $Script:Estado.ModoEfetivo -eq 'Corporativo')) { return }
    if (-not $Script:Estado.LogFile) { return }

    $pasta = Split-Path $Script:Estado.LogFile -Parent
    $arquivo = Join-Path $pasta ('Manutencao_Windows_{0}.json' -f $Script:Estado.RunId)

    $rel = [ordered]@{
        RunId          = $Script:Estado.RunId
        Versao         = $Script:Versao
        ScriptHash     = (Get-HashCodigoExecucao)   # 7.6 — hash do CÓDIGO (entrada + módulo), não só da entrada
        ConfigHash     = $(if ($Script:Estado.ConfigOrigem -and (Test-Path -LiteralPath $Script:Estado.ConfigOrigem)) { Get-HashArquivo -Caminho $Script:Estado.ConfigOrigem } else { $null })
        Computador     = $Script:Ambiente.Computador
        SistemaOperacional = ('{0} (build {1})' -f $Script:Ambiente.SO, $Script:Ambiente.Build)
        Geracao        = $Script:Ambiente.Geracao
        TipoIngresso   = $Script:Ambiente.TipoIngresso
        Modo           = $Script:Estado.ModoEfetivo
        Interface      = $Interface
        Simulacao      = $Script:Estado.Simulacao
        ContextoElevado= $Script:Ambiente.Administrador
        ConfigOrigem   = $Script:Estado.ConfigOrigem
        ConfigDegradada= $Script:Estado.ConfigDegradada
        Tarefas        = @($Script:Estado.TarefasExec)
        Inicio         = $Script:Estado.Inicio.ToString('o')
        Termino        = $(if ($Script:Estado.Termino) { $Script:Estado.Termino.ToString('o') } else { $null })
        StartTime      = $Script:Estado.Inicio.ToString('o')
        EndTime        = $(if ($Script:Estado.Termino) { $Script:Estado.Termino.ToString('o') } else { (Get-Date).ToString('o') })
        Duration       = ('{0:hh\:mm\:ss}' -f ((Get-Date) - $Script:Estado.Inicio))
        DuracaoSegundos= [int]((Get-Date) - $Script:Estado.Inicio).TotalSeconds
        Status         = $Script:Estado.StatusFinal
        ExitCode       = $Script:Estado.ExitCodeFinal
        Modulos        = $Script:Modulos
        ModulosDetalhe = @($Script:ModulosDetalhe.Values)
        Metricas       = [ordered]@{
            ArquivosAnalisados = $Script:Stats.ArquivosAnalisados
            ArquivosRemovidos  = $Script:Stats.ArquivosRemovidos
            ArquivosIgnorados  = $Script:Stats.ArquivosIgnorados
            PastasAnalisadas   = $Script:Stats.PastasAnalisadas
            BytesLiberados     = [long]$Script:Stats.EspacoLiberado
            UsuariosAnalisados = $Script:Stats.UsuariosAnalisados
            UsuariosCandidatos = $Script:Stats.UsuariosElegiveis
            UsuariosSelecionados = $Script:Stats.UsuariosSelecionados
            UsuariosExcluidos  = $Script:Stats.UsuariosExcluidos
            UsuariosAbortados  = $Script:Stats.UsuariosAbortados
            UsuariosComFalha   = $Script:Stats.UsuariosComFalha
            BackupsCriados     = $Script:Stats.BackupsCriados
            PermissoesNegadas  = $Script:Stats.PermissoesNegadas
            Erros              = $Script:Stats.Erros
            Avisos             = $Script:Stats.Avisos
        }
        Assinatura = [ordered]@{
            Exigida = [bool]$Script:Config.ExigirAssinaturaValida
            Valida  = $Script:Estado.AssinaturaOk
        }
        # 7.2.2 — o relatório é side-effect-free: usa o que já foi descoberto,
        # em vez de reexecutar Get-NavegadoresInstalados durante a serialização.
        Navegadores = @($Script:Estado.NavegadoresDetectados)
        # rc6 — política Inativos9MesesAD: relatório POR ALVO (SID, domínio, caminho,
        # limite, último uso local, maior logon AD, DCs, Enabled, decisão, backup,
        # ação e pós-condição) e contadores distintos. Sem dados de senha.
        PoliticaInativosAD = $Script:Estado.PoliticaInativosAD
        # 7.5 — último PLANO das políticas de perfis (decisão única por alvo: regra,
        # motivos, datas local/AD, backup, ações, resultado e pós-condição)
        PoliticasPerfis = $Script:Estado.PoliticasPerfis
        ConfigVersao = $(if ($Script:Config) { $Script:Config.VersaoConfig } else { $null })
        PreVoo = $Script:Estado.PreVoo   # 7.6 — requisitos por tarefa (Corporativo)
        # 7.4.0 — evidências de decisão.
        ReferenciaTemporal = [ordered]@{
            Confiavel = [bool]$Script:Estado.ReferenciaTemporalConfiavel
            Motivo    = $Script:Estado.MotivoReferenciaTemporal
            Evidencia = $Script:Estado.EvidenciaTemporal
        }
        PastaLogControlada = $Script:Estado.PastaLogControlada
        Erros   = @($Script:Mensagens.Erros)
        Avisos  = @($Script:Mensagens.Avisos)
        Log     = $Script:Estado.LogFile
    }

    # 7.2.2 — publicação TRANSACIONAL: serializa -> grava .tmp -> revalida o JSON
    # lendo de volta -> move atomicamente. Antes eram duas gravações diretas no
    # arquivo final, e uma falha na segunda deixava um JSON truncado no lugar de
    # um relatório válido.
    $tmpArq = "$arquivo.tmp"
    $etapa = 'serialização'
    try {
        $texto = $rel | ConvertTo-Json -Depth 8 -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($texto)) { throw 'serialização vazia' }

        $etapa = 'gravação do arquivo temporário'
        Set-Content -LiteralPath $tmpArq -Value $texto -Encoding UTF8 -ErrorAction Stop

        $etapa = 'validação do JSON gravado'
        $conf = Get-Content -LiteralPath $tmpArq -Raw -Encoding UTF8 -ErrorAction Stop
        $obj = $conf | ConvertFrom-Json -ErrorAction Stop
        if (-not $obj.RunId -or $obj.RunId -ne $Script:Estado.RunId) { throw 'conteúdo relido não confere com a execução atual' }

        $etapa = 'publicação atômica'
        # 7.3.0 — Move-Item para um DESTINO que já é diretório move o .tmp para
        # DENTRO dele e "funciona". Destino existente precisa ser arquivo comum.
        if (Test-Path -LiteralPath $arquivo) {
            $existente = Get-Item -LiteralPath $arquivo -Force -ErrorAction Stop
            if ($existente.PSIsContainer -or (Test-EhReparsePoint $existente)) {
                throw "o destino '$arquivo' existe e é diretório ou link — publicação recusada"
            }
        }
        Move-Item -LiteralPath $tmpArq -Destination $arquivo -Force -ErrorAction Stop
        $final = Get-Item -LiteralPath $arquivo -Force -ErrorAction Stop
        if ($final.PSIsContainer -or (Test-EhReparsePoint $final)) { throw 'o relatório publicado não é um arquivo comum' }
        $null = (Get-Content -LiteralPath $arquivo -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop)

        $Script:Estado.JsonFile = $arquivo
        Write-Log "Relatório JSON publicado: $arquivo" 'OK'
    } catch {
        $nivel = 'AVISO'
        if ($Script:Config.ExigirRelatorioJsonNoCorporativo -and $Script:Estado.ModoEfetivo -eq 'Corporativo') {
            $Script:Estado.JsonObrigatorioFalhou = $true
            $nivel = 'ERRO'
        }
        Write-Log ("Falha na etapa '{0}' do relatório JSON: {1}" -f $etapa, (Get-ErroDescricao $_)) $nivel
        try { if (Test-Path -LiteralPath $tmpArq) { Remove-Item -LiteralPath $tmpArq -Force -ErrorAction Stop } } catch { }
    }
}

function Write-FinalReport {
    $Script:Estado.Termino = Get-Date
    $dur = $Script:Estado.Termino - $Script:Estado.Inicio

    # 7.2.1 — ORDEM: artefatos obrigatórios primeiro, status depois, exit code
    # por último. Antes, o JSON era gerado no fim de Write-FinalReport, quando o
    # código de saída já estava calculado: uma falha de auditoria obrigatória
    # não conseguia mais influenciar o resultado.
    # 7.2.2 — uma ÚNICA publicação. O status preliminar entra no objeto, o
    # relatório é publicado atomicamente e SÓ ENTÃO status e código de saída são
    # fechados — assim uma falha do relatório obrigatório ainda os influencia.
    $Script:Estado.StatusFinal   = Get-StatusFinal
    $Script:Estado.ExitCodeFinal = Get-ExitCodeFinal -Status $Script:Estado.StatusFinal
    Write-JsonReport
    $Script:Estado.StatusFinal   = Get-StatusFinal
    $Script:Estado.ExitCodeFinal = Get-ExitCodeFinal -Status $Script:Estado.StatusFinal

    $l = @()
    $l += '=============================================================================='
    $l += ('                    OPERAÇÃO CONCLUÍDA — {0}' -f $Script:Estado.StatusFinal)
    $l += '=============================================================================='
    $l += ''
    $l += ('Modo ......................: {0}{1}' -f $Script:Estado.ModoEfetivo, $(if ($Script:Estado.Simulacao) { ' (SIMULAÇÃO)' } else { '' }))
    $l += ('Tarefas ...................: {0}' -f $(if ($Script:Estado.TarefasExec.Count) { ($Script:Estado.TarefasExec -join ', ') } else { 'interativo' }))
    $l += ('Duração ...................: {0:hh\:mm\:ss}' -f $dur)
    $l += ''
    $l += ('Arquivos analisados .......: {0,10:N0}' -f $Script:Stats.ArquivosAnalisados)
    $l += ('Arquivos removidos ........: {0,10:N0}' -f $Script:Stats.ArquivosRemovidos)
    $l += ('Arquivos ignorados ........: {0,10:N0}' -f $Script:Stats.ArquivosIgnorados)
    $l += ('Pastas analisadas .........: {0,10:N0}' -f $Script:Stats.PastasAnalisadas)
    $l += ('Espaço liberado ...........: {0,10}' -f (Format-Bytes $Script:Stats.EspacoLiberado))
    $l += ''
    $l += ('Perfis analisados .........: {0,10:N0}' -f $Script:Stats.UsuariosAnalisados)
    $l += ('Perfis candidatos .........: {0,10:N0}' -f $Script:Stats.UsuariosElegiveis)
    $l += ('Perfis selecionados .......: {0,10:N0}' -f $Script:Stats.UsuariosSelecionados)
    $l += ('Perfis excluídos ..........: {0,10:N0}' -f $Script:Stats.UsuariosExcluidos)
    $l += ('Perfis abortados (proteção): {0,10:N0}' -f $Script:Stats.UsuariosAbortados)
    $l += ('Perfis com falha ..........: {0,10:N0}' -f $Script:Stats.UsuariosComFalha)
    $l += ('Backups criados ...........: {0,10:N0}' -f $Script:Stats.BackupsCriados)
    $l += ''
    foreach ($k in $Script:Modulos.Keys) {
        $d = $Script:ModulosDetalhe[$k]
        $extra = ''
        if ($d) {
            if ($d.Resultado) { $extra += " | resultado: $($d.Resultado)" }
            if ($d.Simulado) { $extra += ' | simulado' } elseif ($d.Realizado) { $extra += ' | realizado' } elseif ($d.Tentado) { $extra += ' | NÃO realizado' }
        }
        $l += ('{0,-32}: {1}{2}' -f $k, $Script:Modulos[$k], $extra)
    }
    $l += ''
    $l += ('Erros .....................: {0,10:N0}' -f $Script:Stats.Erros)
    $l += ('Avisos ....................: {0,10:N0}' -f $Script:Stats.Avisos)
    $l += ('Permissões negadas ........: {0,10:N0}' -f $Script:Stats.PermissoesNegadas)
    $l += ('Operações ignoradas .......: {0,10:N0}' -f $Script:Stats.OperacoesIgnoradas)
    $l += ''
    $l += ('Início ....................: {0}' -f $Script:Estado.Inicio.ToString('dd/MM/yyyy HH:mm:ss'))
    $l += ('Término ...................: {0}' -f $Script:Estado.Termino.ToString('dd/MM/yyyy HH:mm:ss'))
    $l += ('RunId .....................: {0}' -f $Script:Estado.RunId)
    $l += ('Versão ....................: {0}' -f $Script:Versao)
    $l += ('Código de saída ...........: {0}' -f $Script:Estado.ExitCodeFinal)
    $l += ('Log .......................: {0}' -f $Script:Estado.LogFile)
    $l += '=============================================================================='

    # 7.3.0 — apresentação NUNCA vai para o success stream: antes o texto
    # silencioso se misturava ao inteiro de retorno e ambos chegavam a 'exit'.
    if ($Silencioso) { $l | ForEach-Object { Write-Host $_ } }
    else {
        Write-Host ''
        foreach ($linha in $l) {
            $cor = if ($linha -match 'FALHA') { 'Red' } elseif ($linha -match 'PARCIAL|CANCELADO') { 'Yellow' } elseif ($linha -match 'SUCESSO') { 'Green' } else { $null }
            if ($cor) { Write-Host "  $linha" -ForegroundColor $cor } else { Write-Host "  $linha" }   # rc3: texto comum na cor do tema
        }
    }
    if ($Script:Estado.LogFile) {
        try { Add-Content -LiteralPath $Script:Estado.LogFile -Value (($l | ForEach-Object { " $_" }) -join "`r`n") -Encoding UTF8 -ErrorAction Stop } catch { }
    }

    return $Script:Estado.ExitCodeFinal
}
