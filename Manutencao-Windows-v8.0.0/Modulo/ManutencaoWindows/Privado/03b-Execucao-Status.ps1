# Manutenção Windows Unificada — módulo ManutencaoWindows
# 03b-Execucao-Status
# 8.0.0 — parte nova da DIVISÃO de 03-Log-Relatorio.ps1 (as partes do módulo ficam com até 600 linhas): status dos módulos, comandos nativos e operações longas, bloqueio da manutenção, descrição de erros e utilitários (bytes, relógio monotônico, vínculo seguro).
# As funções vieram sem mudança no texto (declaradas em Tests\Alteracoes-Declaradas.ps1, EstruturaPorVersao.Movidas).
# Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

function Set-StatusModulo {
    <#
      Contrato de estado por módulo (7.3.0). O status textual antigo continua em
      $Script:Modulos (compatibilidade); o registro estruturado ganhou:
        RunId, Solicitado, OrigemDaSolicitacao, Tentado, Realizado, Simulado,
        Executado, Status, Resultado, Motivo, Inicio, Fim, DuracaoSegundos,
        CodigoNativo, Evidencias e contadores.

      Semântica:
        Executado  = houve execução REAL (simulação NÃO conta — antes contava).
        Realizado  = pós-condição confirmada (ações) / consulta concluída
                     (verificações). Tentativa, falha, simulação, bloqueio e
                     agendamento NÃO são realização.
        Resultado  = achado da verificação (ex.: 'Conforme', 'SecureBootDesativado'),
                     independente de a consulta ter sido realizada.
      Módulos legados que não informam -Realizado usam Realizado = (CONCLUÍDO).
      7.10 (F3) — conclusão e EFEITO são dimensões distintas:
        Conclusao  Completa | Parcial | Falha | <outro status> (a partir de Status)
        Efeito     Nenhum | Parcial | Confirmado — o efeito REAL confirmado
                   (um alvo removido e outro abortado = PARCIAL com Efeito
                   Parcial: o removido não some do relatório). Sem -Efeito:
                   Confirmado se Realizado, senão Nenhum.
        EfeitosConfirmados / EfeitosNaoRealizados — quantidades por alvo.
      Realizado continua com o significado legado (concluído com pós-condição
      confirmada em tudo) para os consumidores do JSON.
    #>
    param(
        [string]$Nome,
        [ValidateSet('CONCLUÍDO', 'PARCIAL', 'IGNORADO', 'FALHOU', 'SIMULADO', 'NÃO EXECUTADO', 'BLOQUEADO',
                     'EM EXECUÇÃO', 'NÃO APLICÁVEL', 'PENDENTE REINICIALIZAÇÃO')][string]$Status,
        [string]$Motivo = '',
        [int]$ItensProcessados = 0,
        [int]$ItensIgnorados = 0,
        [double]$BytesLiberados = 0,
        [object]$Realizado = $null,
        [string]$Resultado = '',
        [object]$CodigoNativo = $null,
        [string[]]$Evidencias = @(),
        [object]$Inicio = $null,
        [object]$Fim = $null,
        [double]$DuracaoSegundos = 0,
        [object]$Tentado = $null,
        [ValidateSet('', 'Nenhum', 'Parcial', 'Confirmado')][string]$Efeito = '',
        [int]$EfeitosConfirmados = -1,
        [int]$EfeitosNaoRealizados = -1
    )
    $Script:Modulos[$Nome] = $Status      # compatível com v7.2.x e anteriores

    $origem = $null
    if ($Script:Estado.ModulosSolicitados -and $Script:Estado.ModulosSolicitados.Contains($Nome)) {
        $origem = $Script:Estado.ModulosSolicitados[$Nome]
    }
    if (-not $origem) {
        foreach ($t in @($Script:Estado.TarefasSolicitadas)) {
            if ($t -and ((Get-ModulosDaTarefa -Tarefa $t) -contains $Nome)) { $origem = 'Corporativo'; break }
        }
    }

    $simulado  = ($Status -eq 'SIMULADO')
    $executado = ($Status -in @('CONCLUÍDO', 'PARCIAL', 'PENDENTE REINICIALIZAÇÃO', 'FALHOU')) -and -not $simulado
    $tentadoEf = if ($null -ne $Tentado) { [bool]$Tentado } else { $executado -or ($Status -eq 'EM EXECUÇÃO') }
    $realEf    = if ($null -ne $Realizado) { [bool]$Realizado -and -not $simulado } else { ($Status -eq 'CONCLUÍDO') }
    $efeitoEf  = if ($simulado) { 'Nenhum' } elseif ($Efeito) { $Efeito } elseif ($realEf) { 'Confirmado' } else { 'Nenhum' }   # 7.10 (F3)
    $conclusao = switch ($Status) { 'CONCLUÍDO' { 'Completa' } 'PARCIAL' { 'Parcial' } 'FALHOU' { 'Falha' } default { $Status } }

    $Script:ModulosDetalhe[$Nome] = [ordered]@{
        Modulo              = $Nome
        RunId               = $Script:Estado.RunId
        Solicitado          = [bool]$origem
        OrigemDaSolicitacao = $origem
        Tentado             = $tentadoEf
        Executado           = $executado
        Realizado           = $realEf
        Simulado            = $simulado
        Conclusao           = $conclusao
        Efeito              = $efeitoEf
        EfeitosConfirmados  = $(if ($EfeitosConfirmados -ge 0) { $EfeitosConfirmados } else { $null })
        EfeitosNaoRealizados = $(if ($EfeitosNaoRealizados -ge 0) { $EfeitosNaoRealizados } else { $null })
        Status              = $Status
        Resultado           = $Resultado
        Motivo              = $Motivo
        Inicio              = $(if ($Inicio) { ([datetime]$Inicio).ToString('o') } else { $null })
        Fim                 = $(if ($Fim) { ([datetime]$Fim).ToString('o') } else { $null })
        DuracaoSegundos     = [Math]::Round($DuracaoSegundos, 1)
        CodigoNativo        = $CodigoNativo
        Evidencias          = @($Evidencias)
        ItensProcessados    = $ItensProcessados
        ItensIgnorados      = $ItensIgnorados
        BytesLiberados      = [long]$BytesLiberados
    }
}

function Add-EfeitosAlvosModulo {
    <#
      7.12 (N3) — campos ADITIVOS do registro de um módulo de ALVOS (políticas
      de perfis, seleção sem backup), pela projeção central (os contadores
      NaoConfirmados e JaAusentes de Get-ContadoresPlano/Get-ContadoresSelecao):
        EfeitosNaoConfirmados  alvos cujo efeito desta execução NÃO foi
                               confirmado (projeção Efeito=NaoConfirmado)
        JaAusentes             alvos que já não existiam (nenhum efeito novo)
      Status, Realizado, Efeito, EfeitosConfirmados/EfeitosNaoRealizados e o
      texto Resultado continuam os de Set-StatusModulo (significado legado
      intacto; Falhas e NaoConfirmados não são fundidos); a APRESENTAÇÃO lê
      estes campos para nunca chamar de "sem efeito novo" um efeito que não foi
      confirmado. Módulo ainda não registrado ou sem contadores: nada muda.
    #>
    param([string]$Nome, $Contadores)
    if (-not $Nome -or $null -eq $Contadores -or -not $Script:ModulosDetalhe.Contains($Nome)) { return }
    $d = $Script:ModulosDetalhe[$Nome]
    $ler = { param([string]$k) $pp = $Contadores.PSObject.Properties[$k]; if ($pp -and $null -ne $pp.Value) { [int]$pp.Value } else { $null } }
    $d['EfeitosNaoConfirmados'] = & $ler 'NaoConfirmados'
    $d['JaAusentes'] = & $ler 'JaAusentes'
}

function Register-Solicitacao {
    <#
      Registra que módulos foram EXPLICITAMENTE pedidos, de qualquer origem
      (Menu, Preparacao, Corporativo). Antes só o corporativo alimentava a
      agregação e um módulo interativo PARCIAL podia terminar como sucesso.
    #>
    param([string[]]$Tarefas = @(), [string[]]$Modulos = @(), [string]$Origem = 'Menu')
    if (-not $Script:Estado.ModulosSolicitados) { $Script:Estado.ModulosSolicitados = [ordered]@{} }
    foreach ($t in $Tarefas) { foreach ($m in (Get-ModulosDaTarefa -Tarefa $t)) { if (-not $Script:Estado.ModulosSolicitados.Contains($m)) { $Script:Estado.ModulosSolicitados[$m] = $Origem } } }
    foreach ($m in $Modulos) { if (-not $Script:Estado.ModulosSolicitados.Contains($m)) { $Script:Estado.ModulosSolicitados[$m] = $Origem } }
}

function Resolve-ExecutavelSistema {
    <#
      Caminho confiável de um executável do Windows (System32 real, também em
      processo de 32 bits via Sysnative). Nunca depende de PATH ou do diretório
      de trabalho.
    #>
    param([Parameter(Mandatory = $true)][string]$Nome)
    if ([IO.Path]::IsPathRooted($Nome) -and (Test-Path -LiteralPath $Nome)) { return $Nome }
    $base = $env:SystemRoot
    if (-not $base) { return $null }
    foreach ($dir in @((Join-Path $base 'Sysnative'), (Join-Path $base 'System32'))) {
        $c = Join-Path $dir $Nome
        if (Test-Path -LiteralPath $c) { return $c }
    }
    return $null
}

function Read-SaidaNativa {
    <# Lê arquivo de saída redirecionada, detectando UTF-16 (o SFC escreve assim). #>
    param([string]$Caminho)
    if (-not $Caminho -or -not (Test-Path -LiteralPath $Caminho)) { return '' }
    try {
        $b = [IO.File]::ReadAllBytes($Caminho)
        if ($b.Length -eq 0) { return '' }
        $nulos = @($b | Where-Object { $_ -eq 0 }).Count
        if ($nulos -gt ($b.Length / 4)) { return [Text.Encoding]::Unicode.GetString($b) }
        return [Text.Encoding]::Default.GetString($b)
    } catch { return '' }
}

function Invoke-OperacaoLonga {
    <#
      Executa operação de servicing longa (DISM/SFC/CHKDSK):
        - executável resolvido de System32, argumentos estruturados (sem
          Invoke-Expression);
        - andamento registrado periodicamente — nada de parecer travado;
        - SEM timeout: servicing nunca é encerrado à força;
        - separa erro de inicialização de código de retorno do processo;
        - duração medida por Stopwatch (imune a ajuste de relógio).
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Arquivo,
        [string[]]$Argumentos = @(),
        [string]$Rotulo = $Arquivo,
        [int]$IntervaloProgressoSeg = 30
    )
    $exe = Resolve-ExecutavelSistema -Nome $Arquivo
    $res = [ordered]@{
        Arquivo = $exe; Argumentos = ($Argumentos -join ' '); Codigo = $null
        Saida = ''; Linhas = @(); ErroInicializacao = $null
        Inicio = (Get-Date); Fim = $null; DuracaoSegundos = 0.0
    }
    if (-not $exe) { $res.ErroInicializacao = "executável não encontrado em System32: $Arquivo"; return [pscustomobject]$res }

    $out = [IO.Path]::GetTempFileName()
    $err = [IO.Path]::GetTempFileName()
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $linha = ($Argumentos | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' '
        Write-Log ("{0}: iniciando {1} {2}" -f $Rotulo, $exe, $linha) 'INFO'
        $p = Start-Process -FilePath $exe -ArgumentList $linha -NoNewWindow -PassThru `
                           -RedirectStandardOutput $out -RedirectStandardError $err -ErrorAction Stop
        $null = $p.Handle   # necessário no Windows PowerShell 5.1 para ExitCode confiável
        while (-not $p.WaitForExit([Math]::Max(5, $IntervaloProgressoSeg) * 1000)) {
            Write-Log ("{0}: em andamento há {1:N0}s — sem limite de tempo (servicing não é interrompido)." -f $Rotulo, $sw.Elapsed.TotalSeconds) 'INFO'
            if (-not $Silencioso) { Write-Progress -Activity $Rotulo -Status ("em andamento há {0:N0}s" -f $sw.Elapsed.TotalSeconds) }
        }
        $p.WaitForExit()
        $res.Codigo = $p.ExitCode
    } catch {
        $res.ErroInicializacao = $_.Exception.Message
    } finally {
        $sw.Stop()
        $res.Fim = Get-Date
        $res.DuracaoSegundos = [Math]::Round($sw.Elapsed.TotalSeconds, 1)
        if (-not $Silencioso) { Write-Progress -Activity $Rotulo -Completed }
        $txt = (Read-SaidaNativa $out) + [Environment]::NewLine + (Read-SaidaNativa $err)
        $res.Saida = $txt.Trim()
        $res.Linhas = @($txt -split "`r?`n" | ForEach-Object { $_.Trim([char]0, ' ') } | Where-Object { $_ })
        foreach ($t in @($out, $err)) { try { Remove-Item -LiteralPath $t -Force -ErrorAction Stop } catch { <# arquivo temporário da saída ainda em uso: fica no TEMP, sem efeito no resultado #> } }
    }
    Write-Log ("{0}: fim — código {1}, {2:N1}s{3}" -f $Rotulo, $res.Codigo, $res.DuracaoSegundos,
               $(if ($res.ErroInicializacao) { " | erro de inicialização: $($res.ErroInicializacao)" } else { '' })) 'INFO'
    return [pscustomobject]$res
}

function Enter-BloqueioManutencao {
    <#
      Impede duas instâncias concorrentes de manutenção MUTANTE (servicing,
      exclusão de perfis, certificados). Mutex nomeado global; se outra
      instância o detém, as operações mutantes são recusadas nesta execução.
    #>
    if ($Script:MutexManutencao) { return $true }
    try {
        $m = New-Object System.Threading.Mutex($false, 'Global\ManutencaoWindowsUnificada')
        $obtido = $false
        try { $obtido = $m.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $obtido = $true }
        if (-not $obtido) { $m.Dispose(); Write-Log 'Outra instância de manutenção está em execução — operações mutantes recusadas.' 'AVISO'; return $false }
        $Script:MutexManutencao = $m
        return $true
    } catch {
        Write-Log ('Não foi possível criar a trava de instância única: {0}. Operações mutantes recusadas.' -f (Get-ErroDescricao $_)) 'AVISO'
        return $false
    }
}

<#
EFEITO (trava): solta e descarta a trava de execução única obtida por Enter-BloqueioManutencao; sem trava, não faz nada.
#>
function Exit-BloqueioManutencao {
    if ($Script:MutexManutencao) {
        try { $Script:MutexManutencao.ReleaseMutex() } catch { <# trava já liberada ou abandonada: nada a soltar #> }
        try { $Script:MutexManutencao.Dispose() } catch { <# trava já descartada: nada a liberar #> }
        $Script:MutexManutencao = $null
    }
}

<#
Descrição curta, em português, de um erro (ErrorRecord) para o log e a tela: permissão negada, arquivo em uso, caminho
longo etc.; os demais tipos saem como "Tipo: mensagem". Conta as permissões negadas nas estatísticas da execução.
#>
function Get-ErroDescricao {
    param($Registro)
    $tipo = $Registro.Exception.GetType().Name
    switch -Regex ($tipo) {
        'UnauthorizedAccessException' { $Script:Stats.PermissoesNegadas++; return 'permissão negada' }
        'SecurityException'           { $Script:Stats.PermissoesNegadas++; return 'acesso negado pela segurança do sistema' }
        'IOException'                 { return 'arquivo em uso ou bloqueado' }
        'FileNotFoundException'       { return 'arquivo inexistente' }
        'DirectoryNotFoundException'  { return 'diretório inexistente' }
        'PathTooLongException'        { return 'caminho excede o limite do sistema' }
        'ItemNotFoundException'       { return 'item inexistente' }
        default                       { return ('{0}: {1}' -f $tipo, $Registro.Exception.Message) }
    }
}

<#
Tamanho legível: bytes, KB, MB, GB ou TB com duas casas; valor negativo mantém o sinal.
#>
function Format-Bytes {
    param([double]$Bytes)
    $s = ''
    if ($Bytes -lt 0) { $s = '-'; $Bytes = [Math]::Abs($Bytes) }
    if     ($Bytes -ge 1TB) { return ('{0}{1:N2} TB' -f $s, ($Bytes / 1TB)) }
    elseif ($Bytes -ge 1GB) { return ('{0}{1:N2} GB' -f $s, ($Bytes / 1GB)) }
    elseif ($Bytes -ge 1MB) { return ('{0}{1:N2} MB' -f $s, ($Bytes / 1MB)) }
    elseif ($Bytes -ge 1KB) { return ('{0}{1:N2} KB' -f $s, ($Bytes / 1KB)) }
    else                    { return ('{0}{1:N0} bytes' -f $s, $Bytes) }
}

function Invoke-NativeCommand {
    <#
      Comandos nativos CURTOS. 7.3.0: executável resolvido de System32 quando
      for um nome simples, início/fim/duração (Stopwatch), erro de
      inicialização separado do código de retorno.
      'Sucesso' é mantido por compatibilidade e significa apenas "retorno 0";
      a interpretação semântica é de cada módulo.
    #>
    param([Parameter(Mandatory = $true)][string]$Arquivo, [string[]]$Argumentos = @())
    $anterior = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $exe = $Arquivo
    if (-not [IO.Path]::IsPathRooted($Arquivo)) {
        $r = Resolve-ExecutavelSistema -Nome $Arquivo
        if ($r) { $exe = $r }
    }
    $inicio = Get-Date
    $sw = [Diagnostics.Stopwatch]::StartNew()
    # 7.4.0 — ferramentas nativas (w32tm, net, query, chkdsk) escrevem na página
    # de código OEM (850 em pt-BR). Com [Console]::OutputEncoding em UTF-8 os
    # acentos viravam "�" e regex localizadas deixavam de casar. A decodificação
    # usa a página OEM durante a chamada e restaura a codificação depois.
    $encAnterior = $null
    try {
        $encAnterior = [Console]::OutputEncoding
        $oem = [Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage
        if ($oem -and $oem -ne $encAnterior.CodePage) { [Console]::OutputEncoding = [Text.Encoding]::GetEncoding($oem) }
    } catch { <# console sem codificação ajustável (saída redirecionada): lê na codificação atual #> }
    try {
        $saida = & $exe @Argumentos 2>&1
        $codigo = $LASTEXITCODE
        return [pscustomobject]@{
            Codigo = $codigo; CodigoBruto = $codigo
            Saida  = (@($saida) | ForEach-Object { "$_" }) -join "`n"
            Linhas = @($saida | ForEach-Object { "$_" })
            Sucesso = ($codigo -eq 0)
            ErroInicializacao = $null
            Arquivo = $exe; Inicio = $inicio; Fim = (Get-Date); DuracaoSegundos = [Math]::Round($sw.Elapsed.TotalSeconds, 2)
        }
    } catch {
        return [pscustomobject]@{
            Codigo = -1; CodigoBruto = $null; Saida = $_.Exception.Message; Linhas = @(); Sucesso = $false
            ErroInicializacao = $_.Exception.Message
            Arquivo = $exe; Inicio = $inicio; Fim = (Get-Date); DuracaoSegundos = [Math]::Round($sw.Elapsed.TotalSeconds, 2)
        }
    } finally {
        $sw.Stop(); $ErrorActionPreference = $anterior
        if ($encAnterior) { try { [Console]::OutputEncoding = $encAnterior } catch { <# console sem codificação ajustável: nada a restaurar #> } }
    }
}

function Test-ComandoDisponivel {
    <# 7.4.0 — ponto único (simulável) para "o cmdlet existe nesta edição?". #>
    param([Parameter(Mandatory = $true)][string]$Nome)
    return [bool](Get-Command -Name $Nome -ErrorAction SilentlyContinue)
}

function Get-SegundosMonotonicos {
    <# Segundos desde o início do processo (Stopwatch) — idade de evidências. #>
    return $Script:RelogioMonotonico.Elapsed.TotalSeconds
}

function Remove-VinculoSeguro {
    <#
      7.4.0 — remove SÓ o vínculo (junction/symlink), nunca o destino. Era uma
      chamada .NET direta dentro dos motores; ficou isolada para ser auditável e
      para a sandbox de testes poder interceptá-la.
    #>
    param([Parameter(Mandatory = $true)]$Item)
    if ($Item.PSIsContainer) { [IO.Directory]::Delete($Item.FullName, $false) } else { [IO.File]::Delete($Item.FullName) }
}
