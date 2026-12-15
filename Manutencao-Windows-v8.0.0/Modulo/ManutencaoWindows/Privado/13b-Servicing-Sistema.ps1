# Manutenção Windows Unificada — módulo ManutencaoWindows
# 13b-Servicing-Sistema
# 8.0.0 — parte nova da DIVISÃO de 13-Orquestracao.ps1 (as partes do módulo ficam com até 600 linhas): servicing: CHKDSK, DISM e SFC (interpretação, execução e reparo offline).
# As funções vieram sem mudança no texto (declaradas em Tests\Alteracoes-Declaradas.ps1, EstruturaPorVersao.Movidas).
# Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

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
    try { $ren = [bool]((Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -ErrorAction Stop).PendingFileRenameOperations) } catch { <# valor ausente: nenhuma renomeação pendente #> }
    return [pscustomobject]@{ CBS = $cbs; WindowsUpdate = $wu; RenomeacoesPendentes = $ren; Servicing = $cbs }
}

function Get-VolumeDoWindows {
    <# Volume da instalação do Windows (nunca presume C: nem o diretório de trabalho). #>
    $letra = $null
    try { $letra = ([IO.Path]::GetPathRoot($env:SystemRoot)).TrimEnd('\') } catch { <# SystemRoot ilegível: a linha seguinte devolve $null (volume desconhecido) #> }
    if ($letra -notmatch '^[A-Za-z]:$') { return $null }
    $fs = $null
    try { $fs = (Get-CimInstance -ClassName Win32_Volume -Filter "DriveLetter='$letra'" -ErrorAction Stop).FileSystem } catch { <# WMI indisponível: sistema de arquivos desconhecido ($null) #> }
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
    try { $fi = Get-Item -LiteralPath $cbsArq -Force -ErrorAction Stop; $offset = [long]$fi.Length; $criado = $fi.CreationTimeUtc } catch { <# CBS.log ainda não existe: lê desde o início (offset 0) #> }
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
