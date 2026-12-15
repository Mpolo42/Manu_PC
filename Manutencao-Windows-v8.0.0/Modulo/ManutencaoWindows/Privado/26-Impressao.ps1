# Manutenção Windows Unificada — módulo ManutencaoWindows
# 26-Impressao
# 7.3.6 — opção [16] Impressão do menu Técnico: aqui a coleta (efeito só de leitura) e as decisões PURAS; os
# efeitos no serviço e na pasta da fila, as duas ações e as telas estão em 26b-Impressao-Acoes (o submenu, na 14e-Menus).
# Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 26 — IMPRESSÃO (7.3.6)
#  Coleta ....... Read-EstadoImpressao (EFEITO, SOMENTE LEITURA): Spooler (Get-Service), impressoras
#                 (Get-Printer), trabalhos das impressoras LOCAIS (Get-PrintJob: só Id, status e hora de envio — o
#                 nome do documento e o dono do trabalho NUNCA são lidos) e a pasta da fila (DefaultSpoolDirectory
#                 no Registro ou o padrão). Cada fonte tem Consultado e Erro próprios.
#  Decisões ..... PURAS: tabelas de PrinterStatus e JobStatus, tipo de porta, trabalhos travados, validação da pasta
#                 da fila, modelo do estado e o resultado de cada ação (relido depois do efeito).
#  Ações (26b) .. Invoke-RemocaoTrabalhosTravados ("LIMPAR <n>") e Invoke-ReinicioSpooler ("SPOOLER"): Auditoria =
#                 NÃO APLICÁVEL; Simulação = SIMULADO sem NENHUMA chamada com efeito; sem operador ou sem
#                 administrador = BLOQUEADO; confirmação digitada exata; o efeito é relido. Nunca reinicia o
#                 computador. As esperas pelo serviço contam TENTATIVAS (Get-Service em sondagem), nunca o relógio.
#  Privacidade .. nome de impressora só na tela e no log local (INFO/DETAL); NUNCA em Set-StatusModulo (Evidencias,
#                 Motivo, Resultado) nem em AVISO/ERRO, que vão para o relatório JSON e para a telemetria.
#  Filas de impressoras de REDE (conexões \\servidor\fila) são do servidor de impressão: não são lidas nem alteradas.
# =============================================================================

function Get-RaizSistemaWindows {
    <#
      EFEITO (leitura do ambiente; 7.3.6): a raiz do Windows (%SystemRoot%) num ponto ÚNICO e simulável. A pasta da
      fila só é aceita DENTRO dela (Get-ValidacaoPastaSpool); os testes usam uma raiz FALSA na sandbox.
    #>
    return "$env:SystemRoot"
}

function Read-EstadoImpressao {
    <#
      EFEITO (SOMENTE LEITURA; 7.3.6): estado BRUTO da impressão. Falha de uma fonte nunca vira "sem problemas":
        Spooler     Get-Service Spooler: estado, tipo de início e serviços dependentes (nome e estado);
        Impressoras Get-Printer: nome, tipo (Local/Connection), porta, driver, PrinterStatus, JobCount, Shared;
        Trabalhos   Get-PrintJob por impressora LOCAL com trabalhos (JobCount 0 = nada a ler): Id, JobStatus e hora de
                    envio em UTC (antes de 2000 = desconhecida). Nome do documento e dono do trabalho NUNCA são lidos.
                    Conexões de rede não são lidas (a fila é do servidor e tem trabalhos de outras pessoas). Lidas =
                    impressoras com a fila conhecida; Falhas = {Impressora, Erro};
        Pasta       DefaultSpoolDirectory (HKLM\SYSTEM\CurrentControlSet\Control\Print\Printers) ou, sem o valor, o
                    padrão <SystemRoot>\System32\spool\PRINTERS; Registro ilegível = pasta NÃO lida (o padrão não é
                    presumido). Existência, reparse point e quantidade/tamanho dos *.SHD e *.SPL do 1º nível; caminho
                    que não é X:\... (relativo, de rede \\servidor ou de dispositivo) NÃO é sondado — nenhuma pasta de
                    rede é tocada — e a validação o recusa.
      Devolve {Spooler, Impressoras, Trabalhos, Pasta, RaizSistema}. Nada é alterado.
    #>
    $raiz = Get-RaizSistemaWindows
    try {
        $s = Get-Service -Name 'Spooler' -ErrorAction Stop
        $deps = @(foreach ($d in @($s.DependentServices)) { if ($d) { [pscustomobject]@{ Nome = "$($d.Name)"; Estado = "$($d.Status)" } } })
        $sp = [pscustomobject]@{ Consultado = $true; Erro = $null; Estado = "$($s.Status)"; TipoInicio = "$($s.StartType)"; Dependentes = $deps }
    } catch { $sp = [pscustomobject]@{ Consultado = $false; Erro = (Get-ErroDescricao $_); Estado = $null; TipoInicio = $null; Dependentes = @() } }

    $imps = @()
    if (-not (Test-ComandoDisponivel -Nome 'Get-Printer')) { $im = [pscustomobject]@{ Consultado = $false; Erro = 'Get-Printer indisponível (módulo PrintManagement)'; Itens = @() } }
    else {
        try {
            $imps = @(foreach ($p in @(Get-Printer -ErrorAction Stop)) { if ($p) {
                [pscustomobject]@{ Nome = "$($p.Name)"; Tipo = "$($p.Type)"; Porta = "$($p.PortName)"; Driver = "$($p.DriverName)"; Status = "$($p.PrinterStatus)"
                                   Trabalhos = $(if ($null -ne $p.JobCount) { [int]$p.JobCount } else { $null }); Compartilhada = [bool]$p.Shared } } })
            $im = [pscustomobject]@{ Consultado = $true; Erro = $null; Itens = $imps }
        } catch { $imps = @(); $im = [pscustomobject]@{ Consultado = $false; Erro = (Get-ErroDescricao $_); Itens = @() } }
    }

    $jobs = New-Object System.Collections.ArrayList; $lidas = New-Object System.Collections.ArrayList; $falhas = New-Object System.Collections.ArrayList
    if ($im.Consultado) {
        $podeLer = Test-ComandoDisponivel -Nome 'Get-PrintJob'
        foreach ($p in $imps) {
            if ("$($p.Tipo)" -ne 'Local') { continue }   # conexão: a fila é do servidor de impressão
            if ($null -ne $p.Trabalhos -and $p.Trabalhos -eq 0) { [void]$lidas.Add($p.Nome); continue }
            if (-not $podeLer) { [void]$falhas.Add([pscustomobject]@{ Impressora = $p.Nome; Erro = 'Get-PrintJob indisponível' }); continue }
            try {
                foreach ($j in @(Get-PrintJob -PrinterName $p.Nome -ErrorAction Stop)) {
                    if (-not $j) { continue }
                    $env0 = $null
                    try { if ($null -ne $j.SubmittedTime) { $dt = [datetime]$j.SubmittedTime; if ($dt.Year -ge 2000) { $env0 = $dt.ToUniversalTime() } } } catch { $env0 = $null }
                    [void]$jobs.Add([pscustomobject]@{ Impressora = $p.Nome; Id = [int]$j.Id; Status = "$($j.JobStatus)"; EnviadoUtc = $env0 })
                }
                [void]$lidas.Add($p.Nome)
            } catch { [void]$falhas.Add([pscustomobject]@{ Impressora = $p.Nome; Erro = (Get-ErroDescricao $_) }) }
        }
    }
    $tr = [pscustomobject]@{ Consultado = [bool]($im.Consultado -and $falhas.Count -eq 0); Itens = @($jobs); Lidas = @($lidas); Falhas = @($falhas)
                             Erro = $(if (-not $im.Consultado) { 'impressoras não consultadas' } elseif ($falhas.Count) { "$($falhas[0].Erro)" } else { $null }) }

    $padrao = if ($raiz) { Join-Path $raiz 'System32\spool\PRINTERS' } else { $null }
    $cam = $null; $origem = 'Padrao'; $erros = @(); $regOk = $false
    try {
        $k = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Printers' -ErrorAction Stop
        $regOk = $true
        $pp = $k.PSObject.Properties['DefaultSpoolDirectory']
        if ($pp -and "$($pp.Value)".Trim()) { $cam = "$($pp.Value)".Trim(); $origem = 'Registro' }
    } catch { $erros += ('Registro: ' + (Get-ErroDescricao $_)) }
    if ($regOk -and -not $cam) { $cam = $padrao }
    $existe = $false; $reparse = $false; $shd = 0; $spl = 0; $bytes = [double]0; $lida = $false
    if ($cam -and $cam -match '^[A-Za-z]:\\') {   # só X:\... (Test-CaminhoTotalmenteQualificado aceitaria \\servidor\pasta)
        try {
            if (Test-Path -LiteralPath $cam -PathType Container) {
                $existe = $true
                $reparse = Test-EhReparsePoint (Get-Item -LiteralPath $cam -Force -ErrorAction Stop)
                if (-not $reparse) {
                    foreach ($f in @(Get-ChildItem -LiteralPath $cam -File -Force -ErrorAction Stop)) {
                        if ("$($f.Extension)" -ieq '.SHD') { $shd++; $bytes += [double]$f.Length } elseif ("$($f.Extension)" -ieq '.SPL') { $spl++; $bytes += [double]$f.Length }
                    }
                }
            }
            $lida = $true
        } catch { $erros += ('pasta: ' + (Get-ErroDescricao $_)) }
    } elseif ($cam) { $lida = $true }
    $pa = [pscustomobject]@{ Consultada = [bool]($regOk -and $lida); Erro = $(if ($erros.Count) { $erros -join '; ' } else { $null }); Caminho = $cam; Origem = $origem
                             Existe = $existe; Reparse = $reparse; Shd = $shd; Spl = $spl; Bytes = $bytes }
    return [pscustomobject]@{ Spooler = $sp; Impressoras = $im; Trabalhos = $tr; Pasta = $pa; RaizSistema = $raiz }
}

function ConvertTo-NomesStatusImpressao {
    <#
      PURA (7.3.6): valor de status da impressão em NOMES de sinalizadores — o texto do enum de Get-Printer/
      Get-PrintJob ("Error, Offline"; separadores vírgula, ponto e vírgula, barra vertical ou espaço) ou o NÚMERO,
      decomposto pelos bits da -Tabela (nome = @(bit, ...)); bits fora da tabela viram "Código <resto>"; 0 = Normal;
      vazio = nenhum nome.
    #>
    param($Valor, [System.Collections.IDictionary]$Tabela)
    $t = "$Valor".Trim()
    if (-not $t) { return @() }
    if ($t -match '^\d+$') {
        $n = [long]$t
        if ($n -eq 0) { return @('Normal') }
        $r = New-Object System.Collections.ArrayList; $resto = $n
        foreach ($k in @($Tabela.Keys)) { $b = [long]$Tabela[$k][0]; if ($b -gt 0 -and ($n -band $b) -eq $b) { [void]$r.Add("$k"); $resto = $resto - $b } }
        if ($resto -gt 0) { [void]$r.Add(('Código {0}' -f $resto)) }
        return @($r)
    }
    return @($t -split '[,;|\s]+' | Where-Object { $_ })
}

function ConvertTo-StatusImpressora {
    <#
      PURA (7.3.6): PrinterStatus -> Nomes, Rotulo e Nivel (o mais grave dos sinalizadores). Tabela (bit, rótulo, nível)
      com os 28 nomes do enum Printer.PrinterStatus do módulo PrintManagement (MSFT_Printer, sinalizadores de bits):
        Normal 0 Pronta Conforme · Paused 1 Pausada Atencao · Error 2 Erro Falha · PendingDeletion 4 Exclusão pendente
        Atencao · PaperJam 8 Papel atolado Falha · PaperOut 16 Sem papel Falha · ManualFeed 32 Alimentação manual
        Atencao · PaperProblem 64 Problema no papel Falha · Offline 128 Offline Falha · IoActive 256 Comunicando Info ·
        Busy 512 Ocupada Info · Printing 1024 Imprimindo Info · OutputBinFull 2048 Bandeja de saída cheia Atencao ·
        NotAvailable 4096 Indisponível Falha · Waiting 8192 Aguardando Info · Processing 16384 Processando Info ·
        Initializing 32768 Inicializando Info · WarmingUp 65536 Aquecendo Info · TonerLow 131072 Toner baixo Atencao ·
        NoToner 262144 Sem toner Falha · PagePunt 524288 Página não impressa Atencao · UserIntervention 1048576 Requer
        intervenção Atencao · OutOfMemory 2097152 Sem memória Falha · DoorOpen 4194304 Tampa aberta Atencao ·
        ServerUnknown 8388608 Servidor desconhecido Falha · PowerSave 16777216 Economia de energia Info · ServerOffline
        33554432 Servidor offline Falha · DriverUpdateNeeded 67108864 Driver precisa de atualização Atencao.
      Nome fora da tabela: o próprio nome, SemDado; vazio: "sem dado", SemDado — desconhecido nunca vira Conforme.
    #>
    param($Status)
    $tab = [ordered]@{
        Normal = @(0, 'Pronta', 'Conforme'); Paused = @(1, 'Pausada', 'Atencao'); Error = @(2, 'Erro', 'Falha'); PendingDeletion = @(4, 'Exclusão pendente', 'Atencao')
        PaperJam = @(8, 'Papel atolado', 'Falha'); PaperOut = @(16, 'Sem papel', 'Falha'); ManualFeed = @(32, 'Alimentação manual', 'Atencao')
        PaperProblem = @(64, 'Problema no papel', 'Falha'); Offline = @(128, 'Offline', 'Falha'); IoActive = @(256, 'Comunicando', 'Info'); Busy = @(512, 'Ocupada', 'Info')
        Printing = @(1024, 'Imprimindo', 'Info'); OutputBinFull = @(2048, 'Bandeja de saída cheia', 'Atencao'); NotAvailable = @(4096, 'Indisponível', 'Falha')
        Waiting = @(8192, 'Aguardando', 'Info'); Processing = @(16384, 'Processando', 'Info'); Initializing = @(32768, 'Inicializando', 'Info')
        WarmingUp = @(65536, 'Aquecendo', 'Info'); TonerLow = @(131072, 'Toner baixo', 'Atencao'); NoToner = @(262144, 'Sem toner', 'Falha')
        PagePunt = @(524288, 'Página não impressa', 'Atencao'); UserIntervention = @(1048576, 'Requer intervenção', 'Atencao'); OutOfMemory = @(2097152, 'Sem memória', 'Falha')
        DoorOpen = @(4194304, 'Tampa aberta', 'Atencao'); ServerUnknown = @(8388608, 'Servidor desconhecido', 'Falha'); PowerSave = @(16777216, 'Economia de energia', 'Info')
        ServerOffline = @(33554432, 'Servidor offline', 'Falha'); DriverUpdateNeeded = @(67108864, 'Driver precisa de atualização', 'Atencao')
    }
    $nomes = @(ConvertTo-NomesStatusImpressao -Valor $Status -Tabela $tab)
    if ($nomes.Count -gt 1) { $nomes = @($nomes | Where-Object { $_ -ne 'Normal' }) }
    if ($nomes.Count -eq 0) { return [pscustomobject]@{ Nomes = @(); Rotulo = 'sem dado'; Nivel = 'SemDado' } }
    $peso = @{ Conforme = 0; Info = 1; SemDado = 2; Atencao = 3; Falha = 4 }
    $rot = New-Object System.Collections.ArrayList; $niv = 'Conforme'
    foreach ($n in $nomes) {
        if ($tab.Contains($n)) { $r = $tab[$n][1]; $v = $tab[$n][2] } else { $r = "$n"; $v = 'SemDado' }
        [void]$rot.Add($r); if ($peso[$v] -gt $peso[$niv]) { $niv = $v }
    }
    return [pscustomobject]@{ Nomes = $nomes; Rotulo = ($rot -join ', '); Nivel = $niv }
}

function ConvertTo-StatusTrabalho {
    <#
      PURA (7.3.6): JobStatus -> Nomes, Rotulo e ComErro. Tabela (bit, rótulo): Normal 0 na fila · Paused 1 pausado ·
      Error 2 erro · Deleting 4 excluindo · Spooling 8 em spool · Printing 16 imprimindo · Offline 32 offline ·
      PaperOut 64 sem papel · Printed 128 impresso · Deleted 256 excluído · Blocked 512 bloqueado · UserIntervention
      1024 requer intervenção · Restarted 2048 reiniciado · Complete 4096 concluído · Retained 8192 retido ·
      RenderingLocally 16384 renderizando. COM ERRO = Error, Offline, Blocked, PaperOut ou UserIntervention.
    #>
    param($Status)
    $tab = [ordered]@{
        Normal = @(0, 'na fila'); Paused = @(1, 'pausado'); Error = @(2, 'erro'); Deleting = @(4, 'excluindo'); Spooling = @(8, 'em spool'); Printing = @(16, 'imprimindo')
        Offline = @(32, 'offline'); PaperOut = @(64, 'sem papel'); Printed = @(128, 'impresso'); Deleted = @(256, 'excluído'); Blocked = @(512, 'bloqueado')
        UserIntervention = @(1024, 'requer intervenção'); Restarted = @(2048, 'reiniciado'); Complete = @(4096, 'concluído'); Retained = @(8192, 'retido')
        RenderingLocally = @(16384, 'renderizando')
    }
    $comErro = @('Error', 'Offline', 'Blocked', 'PaperOut', 'UserIntervention')
    $nomes = @(ConvertTo-NomesStatusImpressao -Valor $Status -Tabela $tab)
    if ($nomes.Count -gt 1) { $nomes = @($nomes | Where-Object { $_ -ne 'Normal' }) }
    $rot = @(foreach ($n in $nomes) { if ($tab.Contains($n)) { $tab[$n][1] } else { "$n" } })
    return [pscustomobject]@{ Nomes = $nomes; Rotulo = $(if ($rot.Count) { $rot -join ', ' } else { 'sem dado' }); ComErro = [bool](@($nomes | Where-Object { $comErro -contains $_ }).Count) }
}

function Get-TipoPortaImpressora {
    <#
      PURA (7.3.6): tipo da porta pelo NOME — WSD (WSD…), TCP/IP (IP_… ou IPv4 com ou sem "_n"), USB (USBnnn), LPT
      (LPTn:), Arquivo (FILE:, PORTPROMPT:, XPSPort:, caminho X:\…) ou Outro (COM, nul:, TS…, nome de host).
    #>
    param([string]$Porta)
    $p = "$Porta".Trim()
    if (-not $p) { return 'Outro' }
    if ($p -match '^WSD') { return 'WSD' }
    if ($p -match '^IP_' -or $p -match '^\d{1,3}(\.\d{1,3}){3}(_\d+)?$') { return 'TCP/IP' }
    if ($p -match '^USB\d+') { return 'USB' }
    if ($p -match '^LPT\d+:?$') { return 'LPT' }
    if ($p -match '^(FILE|PORTPROMPT|XPSPORT):?$' -or $p -match '^[A-Za-z]:\\') { return 'Arquivo' }
    return 'Outro'
}

function Get-TrabalhosTravados {
    <#
      PURA (7.3.6): trabalhos TRAVADOS = status com erro (ConvertTo-StatusTrabalho) OU idade de PELO MENOS
      -MinutosTravado (da hora de envio até -AgoraUtc). Sem hora de envio, ou com ela no futuro, a idade é desconhecida
      e não conta (só o erro marca). Devolve cópias: Impressora, Id, Status, Rotulo, ComErro, EnviadoUtc, IdadeMin
      (inteiro para mostrar; $null = desconhecida) e Motivo ('erro', 'idade' ou 'erro e idade').
    #>
    param([object[]]$Trabalhos = @(), $AgoraUtc = $null, [int]$MinutosTravado = 30)
    $r = New-Object System.Collections.ArrayList
    foreach ($t in @($Trabalhos)) {
        if (-not $t) { continue }
        $st = ConvertTo-StatusTrabalho -Status $t.Status
        $min = $null
        if ($null -ne $AgoraUtc -and $null -ne $t.EnviadoUtc) { $d = ([datetime]$AgoraUtc - [datetime]$t.EnviadoUtc).TotalMinutes; if ($d -ge 0) { $min = $d } }
        $porIdade = ($null -ne $min -and $min -ge $MinutosTravado)
        if (-not $st.ComErro -and -not $porIdade) { continue }
        $mot = if ($st.ComErro -and $porIdade) { 'erro e idade' } elseif ($st.ComErro) { 'erro' } else { 'idade' }
        [void]$r.Add([pscustomobject]@{ Impressora = "$($t.Impressora)"; Id = $t.Id; Status = "$($t.Status)"; Rotulo = $st.Rotulo; ComErro = $st.ComErro; EnviadoUtc = $t.EnviadoUtc
                                        IdadeMin = $(if ($null -ne $min) { [int][Math]::Floor($min) } else { $null }); Motivo = $mot })
    }
    return @($r)
}

function Get-ValidacaoPastaSpool {
    <#
      PURA (7.3.6): a pasta da fila pode ser LIMPA? Recebe o caminho, a raiz do Windows (SystemRoot), se existe e se é
      reparse point; devolve Valida, Codigo, Motivo e Caminho (normalizado: "\" no lugar de "/", sem "\" no fim).
      Inválida (Codigo): Vazia; Relativa (não começa com "X:\" — rede e "C:pasta" também); NaoCanonica (".", "..",
      segmento vazio ou terminado em ponto/espaço, nome curto 8.3 com "~", curinga ou ":" fora da unidade: formas que o
      Windows resolveria para OUTRO lugar); ForaDoWindows (raiz da unidade ou fora de SystemRoot); SemRaiz (raiz do
      Windows desconhecida); RaizSistema (a própria); System32; Inexistente; Reparse. Comparação ORDINAL (sem cultura).
    #>
    param([string]$Caminho, [string]$RaizSistema, [bool]$Existe, [bool]$Reparse)
    $res = { param($Ok, $Cod, $Mot, $Cam) [pscustomobject]@{ Valida = [bool]$Ok; Codigo = $Cod; Motivo = $Mot; Caminho = $Cam } }
    $c = "$Caminho".Trim().Replace('/', '\')
    if (-not $c) { return (& $res $false 'Vazia' 'pasta da fila não informada' $null) }
    if ($c -notmatch '^[A-Za-z]:\\') { return (& $res $false 'Relativa' 'caminho relativo ou de rede (só X:\...)' $c) }
    $resto = $c.Substring(3).TrimEnd('\')
    if (-not $resto) { return (& $res $false 'ForaDoWindows' 'raiz da unidade (fora da pasta do Windows)' $c) }
    $segs = @($resto.Split('\'))
    foreach ($s in $segs) {
        if (-not $s -or $s -eq '.' -or $s -eq '..' -or $s.EndsWith('.') -or $s.EndsWith(' ') -or $s.StartsWith(' ') -or $s -match '~\d' -or $s -match '[\*\?"<>\|:]') {
            return (& $res $false 'NaoCanonica' 'caminho não canônico (".", "..", nome curto, curinga ou espaço/ponto no fim de um nome)' $c)
        }
    }
    $norm = $c.Substring(0, 3) + ($segs -join '\')
    $r = "$RaizSistema".Trim().Replace('/', '\').TrimEnd('\')
    if ($r -notmatch '^[A-Za-z]:\\[^\\]') { return (& $res $false 'SemRaiz' 'pasta do Windows (SystemRoot) desconhecida' $norm) }
    $cl = $norm.ToLowerInvariant(); $rl = $r.ToLowerInvariant(); $pref = $rl + '\'
    if ([string]::CompareOrdinal($cl, $rl) -eq 0) { return (& $res $false 'RaizSistema' 'é a própria pasta do Windows' $norm) }
    if ([string]::CompareOrdinal($cl, $pref + 'system32') -eq 0) { return (& $res $false 'System32' 'é a pasta System32' $norm) }
    if ($cl.Length -le $pref.Length -or [string]::CompareOrdinal($cl, 0, $pref, 0, $pref.Length) -ne 0) { return (& $res $false 'ForaDoWindows' 'fora da pasta do Windows' $norm) }
    if (-not $Existe) { return (& $res $false 'Inexistente' 'a pasta não existe' $norm) }
    if ($Reparse) { return (& $res $false 'Reparse' 'a pasta é link, junção ou outro ponto de reparse' $norm) }
    return (& $res $true 'Valida' 'pasta da fila válida' $norm)
}

function ConvertTo-EstadoImpressao {
    <#
      PURA (7.3.6): modelo do estado da impressão a partir do estado BRUTO (Read-EstadoImpressao), do relógio
      (-AgoraUtc) e do limite (-MinutosTravado):
        Spooler      Consultado, Erro, Estado/EstadoRotulo, TipoInicio/TipoInicioRotulo, Nivel, Dependentes (Nome,
                     Estado, EstadoRotulo) e DependentesEmExecucao (nomes, na ordem da coleta);
        Impressoras  Consultado, Erro, Itens: Nome, Tipo (Local/Conexão), Porta, TipoPorta, Driver, Status,
                     StatusRotulo, Nivel, NaFila (JobCount), Compartilhada, TrabalhosLidos, Trabalhos, ComErro,
                     Travados, MaisAntigoMin;
        Trabalhos    Consultado, Erro, Falhas e Itens (Rotulo, ComErro, IdadeMin); Travados (Get-TrabalhosTravados);
        Pasta        a coleta + Arquivos (SHD + SPL) + Validacao (Get-ValidacaoPastaSpool com a raiz do estado bruto);
        Contagens, Avisos (Codigo, Nivel, Texto — para a TELA) e o diagnóstico Codigo/Nivel/Titulo, na ordem:
          IMPRESSAO_SEM_DADO (Spooler não consultado) · IMPRESSAO_SPOOLER_DESATIVADO · IMPRESSAO_SPOOLER_PARADO ·
          IMPRESSAO_SEM_DADO (impressoras não consultadas) · IMPRESSAO_TRABALHOS_TRAVADOS · IMPRESSAO_IMPRESSORA_COM_ERRO
          (impressora no nível Falha) · IMPRESSAO_IMPRESSORA_ATENCAO (nível Atencao: pausada, tampa aberta, toner baixo…)
          · IMPRESSAO_INCOMPLETO (trabalhos ou pasta não lidos; impressora com status desconhecido) ·
          IMPRESSAO_SEM_IMPRESSORAS · IMPRESSAO_OK (só com TODAS as impressoras Conforme ou Info).
      Nenhum campo traz nome de documento nem dono de trabalho (a coleta nem os lê).
    #>
    param($Bruto, $AgoraUtc = $null, [int]$MinutosTravado = 30)
    $rotEst = @{ Running = 'em execução'; Stopped = 'parado'; StartPending = 'iniciando'; StopPending = 'parando'; Paused = 'pausado'; PausePending = 'pausando'; ContinuePending = 'retomando' }
    $rotIni = @{ Automatic = 'automático'; AutomaticDelayedStart = 'automático (atraso)'; Manual = 'manual'; Disabled = 'desativado'; Boot = 'boot'; System = 'sistema' }
    $rot = { param($Tab, $V) $k = "$V"; if ($k -and $Tab.ContainsKey($k)) { $Tab[$k] } elseif ($k) { $k } else { 'desconhecido' } }
    $sp0 = $null; $im0 = $null; $tr0 = $null; $pa0 = $null; $raiz = ''
    if ($Bruto) { $sp0 = $Bruto.Spooler; $im0 = $Bruto.Impressoras; $tr0 = $Bruto.Trabalhos; $pa0 = $Bruto.Pasta; $raiz = "$($Bruto.RaizSistema)" }
    $spOk = [bool]($sp0 -and $sp0.Consultado)
    $deps = @(foreach ($d in @(if ($spOk) { @($sp0.Dependentes) })) { if ($d) { [pscustomobject]@{ Nome = "$($d.Nome)"; Estado = "$($d.Estado)"; EstadoRotulo = (& $rot $rotEst $d.Estado) } } })
    $spEst = if ($spOk) { "$($sp0.Estado)" } else { $null }; $spIni = if ($spOk) { "$($sp0.TipoInicio)" } else { $null }
    $spooler = [pscustomobject]@{ Consultado = $spOk; Erro = $(if ($spOk) { $null } elseif ($sp0 -and $sp0.Erro) { "$($sp0.Erro)" } else { 'não consultado' })
        Estado = $spEst; EstadoRotulo = $(if ($spOk) { & $rot $rotEst $spEst } else { 'não consultado' }); TipoInicio = $spIni; TipoInicioRotulo = $(if ($spOk) { & $rot $rotIni $spIni } else { '-' })
        Nivel = $(if (-not $spOk) { 'SemDado' } elseif ($spIni -eq 'Disabled' -or $spEst -ne 'Running') { 'Falha' } else { 'Conforme' })
        Dependentes = $deps; DependentesEmExecucao = @($deps | Where-Object { $_.Estado -eq 'Running' } | ForEach-Object { $_.Nome }) }

    $imOk = [bool]($im0 -and $im0.Consultado)
    $brutos = @(if ($tr0) { @($tr0.Itens) | Where-Object { $_ } })
    $trab = @(foreach ($t in $brutos) {
        $st = ConvertTo-StatusTrabalho -Status $t.Status; $idade = $null
        if ($null -ne $AgoraUtc -and $null -ne $t.EnviadoUtc) { $d = ([datetime]$AgoraUtc - [datetime]$t.EnviadoUtc).TotalMinutes; if ($d -ge 0) { $idade = [int][Math]::Floor($d) } }
        [pscustomobject]@{ Impressora = "$($t.Impressora)"; Id = $t.Id; Status = "$($t.Status)"; Rotulo = $st.Rotulo; ComErro = $st.ComErro; EnviadoUtc = $t.EnviadoUtc; IdadeMin = $idade } })
    $trav = @(Get-TrabalhosTravados -Trabalhos $brutos -AgoraUtc $AgoraUtc -MinutosTravado $MinutosTravado)
    $lidas = @(if ($tr0) { @($tr0.Lidas) | Where-Object { $_ } }); $falhas = @(if ($tr0) { @($tr0.Falhas) | Where-Object { $_ } })
    $imps = @(foreach ($p in @(if ($imOk) { @($im0.Itens) })) {
        if (-not $p) { continue }
        $st = ConvertTo-StatusImpressora -Status $p.Status; $nm = "$($p.Nome)"
        $meus = @($trab | Where-Object { $_.Impressora -eq $nm })
        $idades = @($meus | Where-Object { $null -ne $_.IdadeMin } | ForEach-Object { [int]$_.IdadeMin })
        [pscustomobject]@{ Nome = $nm; Tipo = $(if ("$($p.Tipo)" -eq 'Local') { 'Local' } elseif ("$($p.Tipo)" -eq 'Connection') { 'Conexão' } else { & $rot @{} $p.Tipo })
            Porta = "$($p.Porta)"; TipoPorta = (Get-TipoPortaImpressora -Porta $p.Porta); Driver = "$($p.Driver)"; Status = "$($p.Status)"; StatusRotulo = $st.Rotulo; Nivel = $st.Nivel
            NaFila = $p.Trabalhos; Compartilhada = [bool]$p.Compartilhada; TrabalhosLidos = [bool]($lidas -contains $nm); Trabalhos = $meus.Count
            ComErro = @($meus | Where-Object { $_.ComErro }).Count; Travados = @($trav | Where-Object { $_.Impressora -eq $nm }).Count
            MaisAntigoMin = $(if ($idades.Count) { [int](($idades | Measure-Object -Maximum).Maximum) } else { $null }) } })

    $val = Get-ValidacaoPastaSpool -Caminho $(if ($pa0) { "$($pa0.Caminho)" } else { '' }) -RaizSistema $raiz -Existe ([bool]($pa0 -and $pa0.Existe)) -Reparse ([bool]($pa0 -and $pa0.Reparse))
    $paOk = [bool]($pa0 -and $pa0.Consultada)
    $pasta = [pscustomobject]@{ Consultada = $paOk; Erro = $(if ($pa0 -and $pa0.Erro) { "$($pa0.Erro)" } elseif (-not $paOk) { 'não lida' } else { $null })
        Caminho = $(if ($pa0) { $pa0.Caminho } else { $null }); Origem = $(if ($pa0) { "$($pa0.Origem)" } else { '' }); Existe = [bool]($pa0 -and $pa0.Existe); Reparse = [bool]($pa0 -and $pa0.Reparse)
        Shd = $(if ($pa0) { [int]$pa0.Shd } else { 0 }); Spl = $(if ($pa0) { [int]$pa0.Spl } else { 0 }); Arquivos = $(if ($pa0) { [int]$pa0.Shd + [int]$pa0.Spl } else { 0 })
        Bytes = $(if ($pa0) { [double]$pa0.Bytes } else { [double]0 }); Validacao = $val }

    $cont = [pscustomobject]@{ Impressoras = $imps.Count; Locais = @($imps | Where-Object { $_.Tipo -eq 'Local' }).Count; Conexoes = @($imps | Where-Object { $_.Tipo -eq 'Conexão' }).Count
        Compartilhadas = @($imps | Where-Object { $_.Compartilhada }).Count; ComProblema = @($imps | Where-Object { $_.Nivel -eq 'Falha' -or $_.Nivel -eq 'Atencao' }).Count
        Trabalhos = $trab.Count; ComErro = @($trab | Where-Object { $_.ComErro }).Count; Travados = $trav.Count; FilasNaoLidas = $falhas.Count }
    $av = New-Object System.Collections.ArrayList
    $add = { param($C, $N, $T) [void]$av.Add([pscustomobject]@{ Codigo = $C; Nivel = $N; Texto = $T }) }
    if (-not $spOk) { & $add 'SPOOLER_NAO_CONSULTADO' 'SemDado' ('Serviço Spooler não consultado: {0}' -f $spooler.Erro) }
    elseif ($spIni -eq 'Disabled') { & $add 'SPOOLER_DESATIVADO' 'Falha' 'O serviço Spooler está DESATIVADO: nada imprime. Esta opção não muda o tipo de início (services.msc).' }
    elseif ($spEst -ne 'Running') { & $add 'SPOOLER_PARADO' 'Falha' $(if ($spEst -eq 'Stopped') { 'O serviço Spooler está {0}: nada imprime. O item 3 inicia o Spooler (com a limpeza da fila).' -f $spooler.EstadoRotulo } else {
        # 7.3.6 (revisão R4): em transição o item 3 RECUSA (BLOQUEADO) — o aviso não manda o operador para ele
        'O serviço Spooler está {0}: nada imprime agora. Aguarde e rode o item 1 de novo: o item 3 só age com o Spooler em execução ou parado.' -f $spooler.EstadoRotulo }) }
    if ($im0 -and -not $imOk) { & $add 'IMPRESSORAS_NAO_CONSULTADAS' 'SemDado' ('Impressoras não consultadas: {0}' -f $(if ($im0.Erro) { $im0.Erro } else { 'erro desconhecido' })) }
    if ($falhas.Count) { & $add 'TRABALHOS_NAO_CONSULTADOS' 'SemDado' ('Trabalhos não consultados em {0} impressora(s): {1}' -f $falhas.Count, $falhas[0].Erro) }
    if ($trav.Count) { & $add 'TRABALHOS_TRAVADOS' 'Atencao' ('{0} trabalho(s) travado(s) (com erro ou na fila há {1} min ou mais): o item 2 remove só esses.' -f $trav.Count, $MinutosTravado) }
    if ($cont.Compartilhadas) { & $add 'COMPARTILHADA' 'Atencao' ('{0} impressora(s) compartilhada(s) por este computador: remover trabalhos ou reiniciar o Spooler afeta outras pessoas da rede.' -f $cont.Compartilhadas) }
    if ($cont.Conexoes) { & $add 'CONEXOES' 'Info' 'Filas de impressoras de rede (conexões) ficam no servidor de impressão: não são lidas nem alteradas aqui.' }
    if ($pa0 -and -not $paOk) { & $add 'PASTA_NAO_LIDA' 'SemDado' ('Pasta da fila não lida: {0}' -f $pasta.Erro) }
    elseif ($pa0 -and -not $val.Valida) { & $add 'PASTA_RECUSADA' 'Atencao' ('Pasta da fila recusada para a limpeza do item 3: {0}.' -f $val.Motivo) }
    # 7.3.6 (revisão R1): impressora em ATENÇÃO (pausada, tampa aberta…) ou com status desconhecido nunca vira IMPRESSAO_OK
    $cod = if (-not $spOk) { @('IMPRESSAO_SEM_DADO', 'SemDado', 'Spooler não consultado') }
           elseif ($spIni -eq 'Disabled') { @('IMPRESSAO_SPOOLER_DESATIVADO', 'Falha', 'Spooler desativado') }
           elseif ($spEst -ne 'Running') { @('IMPRESSAO_SPOOLER_PARADO', 'Falha', ('Spooler {0}' -f $spooler.EstadoRotulo)) }
           elseif (-not $imOk) { @('IMPRESSAO_SEM_DADO', 'SemDado', 'impressoras não consultadas') }
           elseif ($trav.Count) { @('IMPRESSAO_TRABALHOS_TRAVADOS', 'Atencao', ('{0} trabalho(s) travado(s)' -f $trav.Count)) }
           elseif (@($imps | Where-Object { $_.Nivel -eq 'Falha' }).Count) { @('IMPRESSAO_IMPRESSORA_COM_ERRO', 'Atencao', 'impressora com erro') }
           elseif (@($imps | Where-Object { $_.Nivel -eq 'Atencao' }).Count) { @('IMPRESSAO_IMPRESSORA_ATENCAO', 'Atencao', 'impressora pede atenção') }
           elseif ($falhas.Count -or -not $paOk) { @('IMPRESSAO_INCOMPLETO', 'SemDado', 'consulta incompleta') }
           elseif (@($imps | Where-Object { $_.Nivel -eq 'SemDado' }).Count) { @('IMPRESSAO_INCOMPLETO', 'SemDado', 'status de impressora desconhecido') }
           elseif ($imps.Count -eq 0) { @('IMPRESSAO_SEM_IMPRESSORAS', 'Info', 'nenhuma impressora') }
           else { @('IMPRESSAO_OK', 'Conforme', 'nenhum problema encontrado') }
    return [pscustomobject]@{ Spooler = $spooler; Impressoras = [pscustomobject]@{ Consultado = $imOk; Erro = $(if ($im0 -and -not $imOk) { "$($im0.Erro)" } else { $null }); Itens = $imps }
        Trabalhos = [pscustomobject]@{ Consultado = [bool]($tr0 -and $tr0.Consultado); Erro = $(if ($tr0 -and $tr0.Erro) { "$($tr0.Erro)" } else { $null }); Falhas = $falhas; Itens = $trab }
        Travados = $trav; Pasta = $pasta; Contagens = $cont; Avisos = @($av); Codigo = $cod[0]; Nivel = $cod[1]; Titulo = $cod[2]; MinutosTravado = $MinutosTravado }
}

function Get-ResultadoRemocaoTrabalhos {
    <#
      PURA (7.3.6): resultado da remoção pela fila RELIDA (-Depois = modelo de ConvertTo-EstadoImpressao). Por alvo:
      impressora que não existe mais ou com a fila lida SEM o trabalho = removido (efeito confirmado); com o trabalho =
      restante (EmExclusao: os restantes que a fila ainda mostra "excluindo" — a exclusão travou); impressoras não
      consultadas ou fila não lida = não confirmado. -FilasNaoLidas: filas que não puderam ser lidas ANTES da remoção
      (os travados delas são desconhecidos). Status: todos removidos e nenhuma fila sem leitura = CONCLUÍDO
      (TrabalhosRemovidos); nenhum removido = FALHOU (RemocaoFalhou); senão PARCIAL (RemocaoParcial). ProximoPasso é
      texto GENÉRICO (nunca nome de impressora): o item 3 limpa o que ficou; o item 1 mostra as filas não lidas.
    #>
    param([object[]]$Alvos = @(), $Depois, [int]$FilasNaoLidas = 0)
    $imOk = [bool]($Depois -and $Depois.Impressoras -and $Depois.Impressoras.Consultado)
    $rem = 0; $rest = 0; $exc = 0; $nc = 0; $total = 0
    foreach ($a in @($Alvos)) {
        if (-not $a) { continue }
        $total++
        if (-not $imOk) { $nc++; continue }
        $p = @(@($Depois.Impressoras.Itens) | Where-Object { $_ -and $_.Nome -eq "$($a.Impressora)" })
        if ($p.Count -eq 0) { $rem++; continue }
        if (-not $p[0].TrabalhosLidos) { $nc++; continue }
        $ainda = @(@($Depois.Trabalhos.Itens) | Where-Object { $_ -and $_.Impressora -eq "$($a.Impressora)" -and "$($_.Id)" -eq "$($a.Id)" })
        if ($ainda.Count -eq 0) { $rem++; continue }
        $rest++
        if (@((ConvertTo-StatusTrabalho -Status $ainda[0].Status).Nomes) -contains 'Deleting') { $exc++ }
    }
    $fnl = [Math]::Max(0, $FilasNaoLidas)
    $st = if ($total -gt 0 -and $rem -eq $total -and $fnl -eq 0) { @('CONCLUÍDO', 'TrabalhosRemovidos') } elseif ($rem -eq 0) { @('FALHOU', 'RemocaoFalhou') } else { @('PARCIAL', 'RemocaoParcial') }
    $prox = if ($rest -gt 0) { 'reinicie o Spooler com a limpeza da fila (item 3) para remover o que ficou' }
            elseif ($nc -gt 0 -or $fnl -gt 0) { 'veja no diagnóstico (item 1) as filas que não puderam ser lidas' } else { '' }
    return [pscustomobject]@{ Status = $st[0]; Resultado = $st[1]; Total = $total; Removidos = $rem; Restantes = $rest; EmExclusao = $exc; NaoConfirmados = $nc
                              FilasNaoLidas = $fnl; ProximoPasso = $prox }
}

function Get-ResultadoReinicioSpooler {
    <#
      PURA (7.3.6): status do reinício pelo estado RELIDO no fim:
        FALHOU    Spooler fora de execução (ou não consultado) no fim — SpoolerParado, próximo passo "inicie o serviço
                  Spooler (services.msc)"; ou a parada falhou/esgotou o prazo (-FalhaParada: NADA foi apagado) —
                  ParadaFalhou, mesmo com o Spooler de volta;
        PARCIAL   Spooler em execução, mas algo ficou: pasta recusada na revalidação, arquivo não apagado, *.SHD/*.SPL
                  restantes (ou não relidos: -Restantes -1) ou dependente parado que não voltou — ReinicioParcial;
        CONCLUÍDO Spooler em execução, tudo apagado e os dependentes de volta — SpoolerReiniciado.
      -FalhaParada é texto GENÉRICO (sem nome de impressora): vai para o Motivo do status.
    #>
    param([string]$FalhaParada = '', [bool]$SpoolerConsultado, [string]$SpoolerEstado, [bool]$PastaRevalidada = $true, [int]$FalhasApagar = 0, [int]$Restantes = 0,
          [string[]]$DependentesParados = @(), [object[]]$DependentesFinais = @())
    $faltam = @(foreach ($d in @($DependentesParados)) { if (-not $d) { continue }
        $f = @(@($DependentesFinais) | Where-Object { $_ -and $_.Nome -eq $d }); if ($f.Count -eq 0 -or "$($f[0].Estado)" -ne 'Running') { $d } })
    $prox = 'inicie o serviço Spooler (services.msc)'
    $novo = { param($S, $R, $M, $P) [pscustomobject]@{ Status = $S; Resultado = $R; Motivo = $M; ProximoPasso = $P; DependentesFaltando = $faltam } }
    if (-not $SpoolerConsultado -or $SpoolerEstado -ne 'Running') {
        $pre = if ($FalhaParada) { '{0} (nada foi apagado); ' -f $FalhaParada } else { '' }
        return (& $novo 'FALHOU' 'SpoolerParado' ('{0}o Spooler não está em execução no fim — próximo passo: {1}' -f $pre, $prox) $prox)
    }
    if ($FalhaParada) {
        return (& $novo 'FALHOU' 'ParadaFalhou' ('{0}: nada foi apagado; o Spooler continua em execução{1}' -f $FalhaParada, $(if ($faltam.Count) { ('; {0} dependente(s) não voltou(aram)' -f $faltam.Count) } else { '' })) '')
    }
    $ruins = @()
    if (-not $PastaRevalidada) { $ruins += 'pasta da fila recusada na revalidação (nada apagado)' }
    if ($FalhasApagar -gt 0) { $ruins += ('{0} arquivo(s) não apagado(s)' -f $FalhasApagar) }
    if ($Restantes -lt 0) { $ruins += 'pasta da fila não relida depois' } elseif ($Restantes -gt 0) { $ruins += ('{0} arquivo(s) .SHD/.SPL restante(s)' -f $Restantes) }
    if ($faltam.Count) { $ruins += ('{0} serviço(s) dependente(s) não voltou(aram)' -f $faltam.Count) }
    if ($ruins.Count) { return (& $novo 'PARCIAL' 'ReinicioParcial' ('Spooler em execução, mas: {0}' -f ($ruins -join '; ')) '') }
    return (& $novo 'CONCLUÍDO' 'SpoolerReiniciado' 'Spooler reiniciado, fila limpa e dependentes de volta' '')
}

