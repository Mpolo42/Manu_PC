# Manutenção Windows Unificada — módulo ManutencaoWindows
# 28-Analise-Leituras
# 8.0.0 — novo: a COLETA da opção 17 (Análise de problemas), SOMENTE LEITURA — eventos de 30 dias (desligamentos,
# telas azuis, erros de hardware e de disco, limitação do processador e tempo de inicialização; travamentos de
# aplicativos em 7 dias), amostra de desempenho de 5 s, proteção (antivírus, firewall e UAC), energia (plano, bateria e
# o disco do sistema) e periféricos (áudio, câmera, microfone e a privacidade deles). Ideias do StationCare Enterprise,
# sem código copiado (o repositório não tem licença). Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos
# testes). Só definições: nada é executado ao carregar. Decisões (puras) em 28b; tela e relatório em 28c.

# =============================================================================
#  SEÇÃO 28 — ANÁLISE DE PROBLEMAS: COLETA (8.0.0)
#  Toda leitura aqui é SOMENTE LEITURA: nada é alterado, iniciado, parado, instalado nem aberto.
#    BLOCOS ..... Get-BlocoLeituraAnalise devolve um bloco AUTÔNOMO (sem funções do módulo) por fonte lenta:
#                 Eventos (Get-WinEvent com filtro e teto), Desempenho (CIM, 5 amostras), Protecao (Central de
#                 Segurança, Defender, firewall e UAC), Energia (plano, bateria, disco do sistema) e Perifericos
#                 (serviços de áudio, dispositivos de som e câmera, privacidade). Cada bloco devolve só texto,
#                 números e datas ISO em UTC — nunca a mensagem do evento (pode ter nome de usuário ou caminho).
#    EXECUÇÃO ... Invoke-LeiturasAnalise roda os blocos por Invoke-BlocoParalelo, como a opção 7: em paralelo
#                 (PowerShell 7 e ColetaParalela) com o maior prazo; senão um por vez, cada um com o seu prazo.
#                 Bloco sem resposta no prazo = TempoEsgotado (nunca "sem problemas").
#  Privacidade: de aplicativo e processo, só o NOME do executável (nunca o caminho, que pode ter o nome do
#  usuário); a conta da sessão vira SID só para ler a privacidade dela (HKEY_USERS), e o SID não é guardado.
# =============================================================================

# Fontes em bloco e o prazo de cada uma (segundos)
$Script:FontesAnalise = @(
    [pscustomobject]@{ Nome = 'Eventos'; Prazo = 25 }
    [pscustomobject]@{ Nome = 'Desempenho'; Prazo = 15 }
    [pscustomobject]@{ Nome = 'Protecao'; Prazo = 15 }
    [pscustomobject]@{ Nome = 'Energia'; Prazo = 15 }
    [pscustomobject]@{ Nome = 'Perifericos'; Prazo = 15 }
)

function Get-BlocoLeituraAnalise {
    <#
      PURA (8.0.0): só DEVOLVE o bloco de leitura de uma fonte da opção 17 (fora da lista de pureza: o bloco
      devolvido lê o Windows, como Get-BlocoLeituraEquipamento). Cada bloco é AUTÔNOMO (roda num runspace
      próprio, sem funções do módulo) e devolve um objeto com texto, números e datas ISO em UTC; a consulta que
      falha vai, com a mensagem, no campo Erro da parte dela (as outras partes continuam lidas).
      -Fonte: Eventos, Desempenho, Protecao, Energia ou Perifericos.
      Cada bloco fica na própria função (Get-BlocoAnalise<Fonte>); aqui só a escolha pela fonte.
    #>
    param([Parameter(Mandatory = $true)][ValidateSet('Eventos', 'Desempenho', 'Protecao', 'Energia', 'Perifericos')][string]$Fonte)
    switch ($Fonte) {
        'Eventos' { return (Get-BlocoAnaliseEventos) }
        'Desempenho' { return (Get-BlocoAnaliseDesempenho) }
        'Protecao' { return (Get-BlocoAnaliseProtecao) }
        'Energia' { return (Get-BlocoAnaliseEnergia) }
        'Perifericos' { return (Get-BlocoAnalisePerifericos) }
    }
}

function Get-BlocoAnaliseEventos {
    <#
      PURA (8.0.0): o bloco AUTÔNOMO da fonte Eventos da opção 17 (Get-WinEvent com filtro e teto): desligamentos,
      telas azuis, erros de hardware (WHEA) e de disco, limitação do processador e tempo de inicialização em 30 dias;
      travamentos de aplicativos em 7 dias. Fora da lista de pureza: o bloco devolvido lê o Windows.
    #>
    return {
        param([int]$PrazoSeg = 25, [int]$Dias = 30, [int]$DiasApps = 7, [int]$Max = 300)
        $desde = (Get-Date).AddDays(-$Dias); $desdeApps = (Get-Date).AddDays(-$DiasApps)
        $paraUtc = { param($d) if ($d -is [datetime]) { $d.ToUniversalTime().ToString('o') } else { $null } }
        # uma consulta (filtro em tabela ou XPath): "nenhum evento" é leitura com lista vazia; outro erro = a consulta falhou
        $consultar = { param($Filtro, [string]$Log = '')
            try {
                $ev = if ($Filtro -is [hashtable]) { @(Get-WinEvent -FilterHashtable $Filtro -MaxEvents $Max -ErrorAction Stop) }
                      else { @(Get-WinEvent -LogName $Log -FilterXPath ([string]$Filtro) -MaxEvents $Max -ErrorAction Stop) }
                return [pscustomobject]@{ Lido = $true; Erro = $null; Eventos = $ev }
            } catch {
                if ("$($_.FullyQualifiedErrorId)" -like 'NoMatchingEventsFound*') { return [pscustomobject]@{ Lido = $true; Erro = $null; Eventos = @() } }
                return [pscustomobject]@{ Lido = $false; Erro = "$($_.Exception.Message)".Trim(); Eventos = @() }
            } }
        $propriedade = { param($Evento, [int]$Indice) try { $p = @($Evento.Properties); if ($p.Count -gt $Indice) { return $p[$Indice].Value } } catch { $null = $_ }; return $null }   # evento sem a propriedade = $null
        $dadoXml = { param($Evento, [string]$Nome) try { $m = [regex]::Match($Evento.ToXml(), ("<Data Name='{0}'>([^<]*)</Data>" -f $Nome)); if ($m.Success) { return $m.Groups[1].Value } } catch { $null = $_ }; return $null }   # XML ilegível = $null
        $soNome = { param($Texto) $s = "$Texto".Trim(); if (-not $s) { return $null }; return (($s -split '[\\/#]')[-1]).Trim() }
        $parte = { param($Consulta, [scriptblock]$Item) [pscustomobject]@{ Lido = $Consulta.Lido; Erro = $Consulta.Erro; Itens = @(foreach ($ev in @($Consulta.Eventos)) { & $Item $ev }) } }

        $cDesl = & $consultar @{ LogName = 'System'; Id = @(41, 1074, 6005, 6006, 6008); StartTime = $desde }
        $desligamentos = & $parte $cDesl { param($ev)
            $bc = $null; $proc = $null
            if ([int]$ev.Id -eq 41) { $v = & $propriedade $ev 0; if ($null -ne $v) { try { $n = [uint64]$v; if ($n -gt 0) { $bc = '0x{0:X8}' -f $n } } catch { $bc = $null } } }
            if ([int]$ev.Id -eq 1074) { $m = [regex]::Match("$(& $propriedade $ev 0)", '([^\\/]+?\.exe)'); if ($m.Success) { $proc = $m.Groups[1].Value } }
            [pscustomobject]@{ Id = [int]$ev.Id; DataUtc = (& $paraUtc $ev.TimeCreated); BugCheck = $bc; Processo = $proc } }
        $cAzul = & $consultar @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WER-SystemErrorReporting'; Id = 1001; StartTime = $desde }
        $telasAzuis = & $parte $cAzul { param($ev)
            $m = [regex]::Match("$(& $propriedade $ev 0)", '0x[0-9A-Fa-f]{8}')
            [pscustomobject]@{ DataUtc = (& $paraUtc $ev.TimeCreated); Codigo = $(if ($m.Success) { '0x' + $m.Value.Substring(2).ToUpperInvariant() } else { $null }) } }
        $cWhea = & $consultar @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WHEA-Logger'; StartTime = $desde }
        $whea = & $parte $cWhea { param($ev) [pscustomobject]@{ Id = [int]$ev.Id; Nivel = [int]$ev.Level; DataUtc = (& $paraUtc $ev.TimeCreated) } }
        # disco e armazenamento: provedores por XPath (provedor ausente na máquina só não casa — sem erro), nível 1–3
        $provedores = @('disk', 'Ntfs', 'Microsoft-Windows-Ntfs', 'stornvme', 'storahci', 'iaStorA', 'iaStorAC', 'iaStorAVC', 'iaStorV', 'nvme')
        $xDisco = "*[System[({0}) and (Level=1 or Level=2 or Level=3) and TimeCreated[timediff(@SystemTime) <= {1}]]]" -f (($provedores | ForEach-Object { "Provider[@Name='$_']" }) -join ' or '), ([long]$Dias * 86400000)
        $disco = & $parte (& $consultar $xDisco 'System') { param($ev) [pscustomobject]@{ Provedor = "$($ev.ProviderName)"; Id = [int]$ev.Id; Nivel = [int]$ev.Level; DataUtc = (& $paraUtc $ev.TimeCreated) } }
        $cApps = & $consultar @{ LogName = 'Application'; ProviderName = @('Application Error', 'Application Hang'); Id = @(1000, 1002); StartTime = $desdeApps }
        $aplicativos = & $parte $cApps { param($ev) [pscustomobject]@{ Id = [int]$ev.Id; App = (& $soNome (& $propriedade $ev 0)); DataUtc = (& $paraUtc $ev.TimeCreated) } }
        $cLim = & $consultar @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Processor-Power'; Id = 37; StartTime = $desde }
        $limitacao = & $parte $cLim { param($ev) [pscustomobject]@{ DataUtc = (& $paraUtc $ev.TimeCreated) } }
        $cBoot = & $consultar @{ LogName = 'Microsoft-Windows-Diagnostics-Performance/Operational'; Id = @(100, 101, 102, 103, 106, 109); StartTime = $desde }
        $inicializacao = & $parte $cBoot { param($ev)
            $ms = $null; $nm = $null
            if ([int]$ev.Id -eq 100) { $v = & $dadoXml $ev 'BootTime'; if ("$v" -match '^\d+$') { $ms = [long]$v } }
            else {
                $v = & $dadoXml $ev 'TotalTime'; if ("$v" -match '^\d+$') { $ms = [long]$v }
                $nm = & $soNome (& $dadoXml $ev 'FriendlyName'); if (-not $nm) { $nm = & $soNome (& $dadoXml $ev 'Name') }
            }
            [pscustomobject]@{ Id = [int]$ev.Id; DataUtc = (& $paraUtc $ev.TimeCreated); DuracaoMs = $ms; Item = $nm } }
        [pscustomobject]@{ Dias = $Dias; DiasApps = $DiasApps; Desligamentos = $desligamentos; TelasAzuis = $telasAzuis; Whea = $whea; Disco = $disco
                           Aplicativos = $aplicativos; Limitacao = $limitacao; Inicializacao = $inicializacao }
    }
}

function Get-BlocoAnaliseDesempenho {
    <#
      PURA (8.0.0): o bloco AUTÔNOMO da fonte Desempenho da opção 17: 5 amostras por CIM (processador, memória, disco
      e os processos que mais usam). Fora da lista de pureza: o bloco devolvido lê o Windows.
    #>
    return {
        param([int]$PrazoSeg = 15, [int]$Amostras = 5, [int]$IntervaloMs = 1000)
        $op = [Math]::Max(1, [Math]::Min(5, $PrazoSeg - 8))
        $erros = New-Object System.Collections.ArrayList
        $anotar = { param([string]$Onde, $Falha) $m = ('{0}: {1}' -f $Onde, "$($Falha.Exception.Message)".Trim()); if (-not $erros.Contains($m)) { [void]$erros.Add($m) } }
        $amostras = New-Object System.Collections.ArrayList
        for ($n = 0; $n -lt $Amostras; $n++) {
            $cpu = $null; $fila = $null; $ocupado = $null
            try { $p = @(Get-CimInstance -ClassName Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -Property PercentProcessorTime -OperationTimeoutSec $op -ErrorAction Stop); if ($p.Count) { $cpu = [double]$p[0].PercentProcessorTime } }
            catch { & $anotar 'processador' $_ }
            try {
                $q = @(Get-CimInstance -ClassName Win32_PerfFormattedData_PerfDisk_PhysicalDisk -Filter "Name='_Total'" -Property CurrentDiskQueueLength, PercentDiskTime -OperationTimeoutSec $op -ErrorAction Stop)
                if ($q.Count) { $fila = [double]$q[0].CurrentDiskQueueLength; $ocupado = [Math]::Min(100.0, [double]$q[0].PercentDiskTime) }
            } catch { & $anotar 'disco' $_ }
            [void]$amostras.Add([pscustomobject]@{ Cpu = $cpu; FilaDisco = $fila; DiscoPct = $ocupado })
            if ($n -lt $Amostras - 1) { Start-Sleep -Milliseconds $IntervaloMs }
        }
        $memTotal = $null; $memLivre = $null; $nucleos = $null
        try {
            $o = @(Get-CimInstance -ClassName Win32_OperatingSystem -Property TotalVisibleMemorySize, FreePhysicalMemory -OperationTimeoutSec $op -ErrorAction Stop)
            if ($o.Count) { $memTotal = [long]$o[0].TotalVisibleMemorySize; $memLivre = [long]$o[0].FreePhysicalMemory }
        } catch { & $anotar 'memória' $_ }
        try { $c = @(Get-CimInstance -ClassName Win32_ComputerSystem -Property NumberOfLogicalProcessors -OperationTimeoutSec $op -ErrorAction Stop); if ($c.Count) { $nucleos = [int]$c[0].NumberOfLogicalProcessors } }
        catch { & $anotar 'processadores lógicos' $_ }
        $topCpu = @(); $topMemoria = @()
        try {
            $procs = @(Get-CimInstance -ClassName Win32_PerfFormattedData_PerfProc_Process -Property Name, PercentProcessorTime, WorkingSetPrivate -OperationTimeoutSec $op -ErrorAction Stop)
            $grupos = @{}
            foreach ($x in $procs) {
                $nm = ("$($x.Name)" -replace '#\d+$', '').Trim()
                if (-not $nm -or $nm -eq '_Total' -or $nm -eq 'Idle') { continue }
                if (-not $grupos.ContainsKey($nm)) { $grupos[$nm] = [pscustomobject]@{ Nome = $nm; Cpu = 0.0; Bytes = [long]0 } }
                $grupos[$nm].Cpu += [double]$x.PercentProcessorTime; $grupos[$nm].Bytes += [long]$x.WorkingSetPrivate
            }
            $divisor = if ($nucleos -and $nucleos -gt 0) { [double]$nucleos } else { 1.0 }
            $lista = @($grupos.Values)
            $topCpu = @($lista | Where-Object { $_.Cpu -gt 0 } | Sort-Object -Property @{ Expression = 'Cpu'; Descending = $true }, @{ Expression = 'Nome' } | Select-Object -First 5 |
                        ForEach-Object { [pscustomobject]@{ Nome = $_.Nome; Pct = [Math]::Round([Math]::Min(100.0, $_.Cpu / $divisor), 1) } })
            $topMemoria = @($lista | Sort-Object -Property @{ Expression = 'Bytes'; Descending = $true }, @{ Expression = 'Nome' } | Select-Object -First 5 |
                            ForEach-Object { [pscustomobject]@{ Nome = $_.Nome; Bytes = $_.Bytes } })
        } catch { & $anotar 'processos' $_ }
        [pscustomobject]@{ Amostras = @($amostras); MemoriaTotalKB = $memTotal; MemoriaLivreKB = $memLivre; ProcessadoresLogicos = $nucleos; TopCpu = $topCpu; TopMemoria = $topMemoria; Erros = @($erros) }
    }
}

function Get-BlocoAnaliseProtecao {
    <#
      PURA (8.0.0): o bloco AUTÔNOMO da fonte Protecao da opção 17: Central de Segurança, Defender, firewall e UAC.
      Fora da lista de pureza: o bloco devolvido lê o Windows.
    #>
    return {
        param([int]$PrazoSeg = 15)
        $op = [Math]::Max(1, $PrazoSeg - 3)
        $produtos = { param([string]$Classe)
            try {
                $ps = @(Get-CimInstance -Namespace 'root/SecurityCenter2' -ClassName $Classe -OperationTimeoutSec $op -ErrorAction Stop)
                return [pscustomobject]@{ Lido = $true; Erro = $null; Itens = @(foreach ($p in $ps) { [pscustomobject]@{ Nome = "$($p.displayName)".Trim(); Estado = [long]$p.productState } }) }
            } catch { return [pscustomobject]@{ Lido = $false; Erro = "$($_.Exception.Message)".Trim(); Itens = @() } } }
        $antivirus = & $produtos 'AntiVirusProduct'
        $firewallTerceiros = & $produtos 'FirewallProduct'
        $defender = [pscustomobject]@{ Lido = $false; Erro = 'Get-MpComputerStatus indisponível'; Disponivel = $false; Antivirus = $null; TempoReal = $null; Modo = $null; IdadeAssinaturaDias = $null }
        if (Get-Command -Name 'Get-MpComputerStatus' -ErrorAction SilentlyContinue) {
            try {
                $s = Get-MpComputerStatus -ErrorAction Stop
                $defender = [pscustomobject]@{ Lido = $true; Erro = $null; Disponivel = $true; Antivirus = [bool]$s.AntivirusEnabled; TempoReal = [bool]$s.RealTimeProtectionEnabled
                                               Modo = "$($s.AMRunningMode)".Trim(); IdadeAssinaturaDias = $(if ($null -ne $s.AntivirusSignatureAge) { [int]$s.AntivirusSignatureAge } else { $null }) }
            } catch { $defender = [pscustomobject]@{ Lido = $false; Erro = "$($_.Exception.Message)".Trim(); Disponivel = $true; Antivirus = $null; TempoReal = $null; Modo = $null; IdadeAssinaturaDias = $null } }
        }
        $firewall = [pscustomobject]@{ Lido = $false; Erro = 'Get-NetFirewallProfile indisponível'; Perfis = @() }
        if (Get-Command -Name 'Get-NetFirewallProfile' -ErrorAction SilentlyContinue) {
            try {
                $pf = @(Get-NetFirewallProfile -PolicyStore ActiveStore -ErrorAction Stop)
                $firewall = [pscustomobject]@{ Lido = $true; Erro = $null; Perfis = @(foreach ($p in $pf) { [pscustomobject]@{ Nome = "$($p.Name)"; Ativo = ("$($p.Enabled)" -eq 'True') } }) }
            } catch { $firewall = [pscustomobject]@{ Lido = $false; Erro = "$($_.Exception.Message)".Trim(); Perfis = @() } }
        }
        $uac = [pscustomobject]@{ Lido = $false; Erro = $null; EnableLUA = $null; ConsentPromptBehaviorAdmin = $null; PromptOnSecureDesktop = $null }
        try {
            $r = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -ErrorAction Stop
            $valor = { param([string]$Nome) if ($r.PSObject.Properties[$Nome]) { return [int]$r.$Nome }; return $null }
            $uac = [pscustomobject]@{ Lido = $true; Erro = $null; EnableLUA = (& $valor 'EnableLUA'); ConsentPromptBehaviorAdmin = (& $valor 'ConsentPromptBehaviorAdmin'); PromptOnSecureDesktop = (& $valor 'PromptOnSecureDesktop') }
        } catch { $uac = [pscustomobject]@{ Lido = $false; Erro = "$($_.Exception.Message)".Trim(); EnableLUA = $null; ConsentPromptBehaviorAdmin = $null; PromptOnSecureDesktop = $null } }
        [pscustomobject]@{ Antivirus = $antivirus; FirewallTerceiros = $firewallTerceiros; Defender = $defender; Firewall = $firewall; Uac = $uac }
    }
}

function Get-BlocoAnaliseEnergia {
    <#
      PURA (8.0.0): o bloco AUTÔNOMO da fonte Energia da opção 17: plano de energia, bateria e o disco do sistema.
      Fora da lista de pureza: o bloco devolvido lê o Windows.
    #>
    return {
        param([int]$PrazoSeg = 15, [string]$LetraSistema = 'C')
        $op = [Math]::Max(1, $PrazoSeg - 3)
        $guidDe = { param($Texto) $m = [regex]::Match("$Texto", '[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}'); if ($m.Success) { return $m.Value.ToLowerInvariant() }; return $null }
        $plano = [pscustomobject]@{ Lido = $false; Erro = $null; Guid = $null; Nome = $null; Origem = $null }
        try {
            $pp = @(Get-CimInstance -Namespace 'root/cimv2/power' -ClassName Win32_PowerPlan -Filter 'IsActive=True' -OperationTimeoutSec $op -ErrorAction Stop)
            $plano = [pscustomobject]@{ Lido = ($pp.Count -gt 0); Erro = $(if ($pp.Count) { $null } else { 'nenhum plano ativo informado' }); Guid = $(if ($pp.Count) { & $guidDe $pp[0].InstanceID } else { $null })
                                        Nome = $(if ($pp.Count) { "$($pp[0].ElementName)".Trim() } else { $null }); Origem = 'CIM' }
        } catch { $plano = [pscustomobject]@{ Lido = $false; Erro = "$($_.Exception.Message)".Trim(); Guid = $null; Nome = $null; Origem = $null } }
        if (-not $plano.Lido) {
            # sem o CIM de energia: o GUID do plano ativo no Registro (o nome fica pelo GUID conhecido)
            try {
                $r = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes' -ErrorAction Stop
                $g = if ($r.PSObject.Properties['ActivePowerScheme']) { & $guidDe $r.ActivePowerScheme } else { $null }
                if ($g) { $plano = [pscustomobject]@{ Lido = $true; Erro = $null; Guid = $g; Nome = $null; Origem = 'Registro' } }
            } catch { $plano = [pscustomobject]@{ Lido = $false; Erro = ('{0} | Registro: {1}' -f $plano.Erro, "$($_.Exception.Message)".Trim()); Guid = $null; Nome = $null; Origem = $null } }
        }
        $bateria = [pscustomobject]@{ Lido = $false; Erro = $null; Presente = $null; Status = $null; Descarregando = $null; CargaPct = $null }
        try {
            $bs = @(Get-CimInstance -ClassName Win32_Battery -Property BatteryStatus, EstimatedChargeRemaining -OperationTimeoutSec $op -ErrorAction Stop)
            $st = if ($bs.Count -and $null -ne $bs[0].BatteryStatus) { [int]$bs[0].BatteryStatus } else { $null }
            $bateria = [pscustomobject]@{ Lido = $true; Erro = $null; Presente = ($bs.Count -gt 0); Status = $st; Descarregando = ($st -in @(1, 4, 5))
                                          CargaPct = $(if ($bs.Count -and $null -ne $bs[0].EstimatedChargeRemaining) { [int]$bs[0].EstimatedChargeRemaining } else { $null }) }
        } catch { $bateria = [pscustomobject]@{ Lido = $false; Erro = "$($_.Exception.Message)".Trim(); Presente = $null; Status = $null; Descarregando = $null; CargaPct = $null } }
        $disco = [pscustomobject]@{ Lido = $false; Erro = $null; Midia = $null; Barramento = $null }
        try {
            $pt = @(Get-Partition -DriveLetter $LetraSistema -ErrorAction Stop)
            if (-not $pt.Count) { throw 'partição do sistema não encontrada' }
            $num = "$($pt[0].DiskNumber)"
            $pd = @(Get-PhysicalDisk -ErrorAction Stop | Where-Object { "$($_.DeviceId)" -eq $num })
            $disco = [pscustomobject]@{ Lido = ($pd.Count -gt 0); Erro = $(if ($pd.Count) { $null } else { 'disco físico do sistema não encontrado' })
                                        Midia = $(if ($pd.Count) { "$($pd[0].MediaType)" } else { $null }); Barramento = $(if ($pd.Count) { "$($pd[0].BusType)" } else { $null }) }
        } catch { $disco = [pscustomobject]@{ Lido = $false; Erro = "$($_.Exception.Message)".Trim(); Midia = $null; Barramento = $null } }
        [pscustomobject]@{ Plano = $plano; Bateria = $bateria; DiscoSistema = $disco }
    }
}

function Get-BlocoAnalisePerifericos {
    <#
      PURA (8.0.0): o bloco AUTÔNOMO da fonte Perifericos da opção 17: serviços de áudio, dispositivos de som e câmera
      e a privacidade de câmera e microfone da conta da sessão. Fora da lista de pureza: o bloco devolvido lê o Windows.
    #>
    return {
        param([int]$PrazoSeg = 15, [string]$SidUsuario = '')
        $op = [Math]::Max(1, $PrazoSeg - 3)
        $servicos = New-Object System.Collections.ArrayList; $errosServico = New-Object System.Collections.ArrayList
        foreach ($n in @('Audiosrv', 'AudioEndpointBuilder')) {
            try { $s = Get-Service -Name $n -ErrorAction Stop; [void]$servicos.Add([pscustomobject]@{ Nome = $n; Status = "$($s.Status)"; Inicio = "$($s.StartType)" }) }
            catch { [void]$errosServico.Add(('{0}: {1}' -f $n, "$($_.Exception.Message)".Trim())) }
        }
        $parteServicos = [pscustomobject]@{ Lido = ($servicos.Count -gt 0); Erro = $(if ($errosServico.Count) { $errosServico -join ' | ' } else { $null }); Itens = @($servicos) }
        $dispositivos = [pscustomobject]@{ Lido = $false; Erro = $null; Itens = @() }
        try {
            $ds = @(Get-CimInstance -ClassName Win32_PnPEntity -Filter "PNPClass='AudioEndpoint' OR PNPClass='MEDIA' OR PNPClass='Camera' OR PNPClass='Image'" -Property Name, PNPClass, Status, ConfigManagerErrorCode -OperationTimeoutSec $op -ErrorAction Stop)
            $dispositivos = [pscustomobject]@{ Lido = $true; Erro = $null; Itens = @(foreach ($d in $ds) { [pscustomobject]@{ Nome = "$($d.Name)".Trim(); Classe = "$($d.PNPClass)".Trim(); Status = "$($d.Status)".Trim(); Codigo = [int]$d.ConfigManagerErrorCode } }) }
        } catch { $dispositivos = [pscustomobject]@{ Lido = $false; Erro = "$($_.Exception.Message)".Trim(); Itens = @() } }
        # privacidade: política (TI), computador e usuário da SESSÃO (HKEY_USERS\<SID>) ou, sem ele, a conta de execução
        $valor = { param([string]$Chave, [string]$Nome) try { $r = Get-ItemProperty -LiteralPath $Chave -ErrorAction Stop; if ($r.PSObject.Properties[$Nome]) { return $r.$Nome } } catch { $null = $_ }; return $null }   # chave ausente = $null
        $emUso = { param([string]$Raiz)
            $l = New-Object System.Collections.ArrayList
            $chaves = @(@(Get-ChildItem -LiteralPath $Raiz -ErrorAction SilentlyContinue | ForEach-Object { [pscustomobject]@{ Chave = $_; Empacotado = $true } }) +
                        @(Get-ChildItem -LiteralPath (Join-Path $Raiz 'NonPackaged') -ErrorAction SilentlyContinue | ForEach-Object { [pscustomobject]@{ Chave = $_; Empacotado = $false } }))
            foreach ($c in $chaves) {
                try {
                    $r = Get-ItemProperty -LiteralPath $c.Chave.PSPath -ErrorAction Stop
                    if ($r.PSObject.Properties['LastUsedTimeStart'] -and $r.PSObject.Properties['LastUsedTimeStop'] -and [long]$r.LastUsedTimeStart -gt 0 -and [long]$r.LastUsedTimeStop -eq 0) {
                        # empacotado: "Fabricante.App_hash" -> "Fabricante.App"; não empacotado: "C:#...#app.exe" -> "app.exe" (nunca o caminho)
                        $nm = if ($c.Empacotado) { ("$($c.Chave.PSChildName)" -split '_')[0] } else { ("$($c.Chave.PSChildName)" -split '#')[-1] }
                        if ($nm -and -not $l.Contains($nm)) { [void]$l.Add($nm) }
                    }
                } catch { $null = $_ }   # chave que some durante a leitura: ignorada
            }
            return @($l) }
        $politica = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy'
        $consent = 'SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore'
        $daSessao = [bool]($SidUsuario -and (Test-Path -LiteralPath ('Registry::HKEY_USERS\{0}' -f $SidUsuario)))
        $raizUsuario = if ($daSessao) { 'Registry::HKEY_USERS\{0}\{1}' -f $SidUsuario, $consent } else { 'HKCU:\{0}' -f $consent }
        $privacidade = [pscustomobject]@{
            Lido = $true; Erro = $null; UsuarioDaSessao = $daSessao
            PoliticaCamera = (& $valor $politica 'LetAppsAccessCamera'); PoliticaMicrofone = (& $valor $politica 'LetAppsAccessMicrophone')
            MaquinaCamera = "$(& $valor ('HKLM:\{0}\webcam' -f $consent) 'Value')"; MaquinaMicrofone = "$(& $valor ('HKLM:\{0}\microphone' -f $consent) 'Value')"
            UsuarioCamera = "$(& $valor ('{0}\webcam' -f $raizUsuario) 'Value')"; UsuarioMicrofone = "$(& $valor ('{0}\microphone' -f $raizUsuario) 'Value')"
            CameraEmUso = @(& $emUso ('{0}\webcam' -f $raizUsuario)); MicrofoneEmUso = @(& $emUso ('{0}\microphone' -f $raizUsuario)) }
        [pscustomobject]@{ Servicos = $parteServicos; Dispositivos = $dispositivos; Privacidade = $privacidade }
    }
}

function Invoke-LeiturasAnalise {
    <#
      EFEITO (somente leitura; 8.0.0): monta os blocos de Get-BlocoLeituraAnalise e os roda pelo despacho comum
      (Invoke-FontesComPrazo, o mesmo da opção 7). Coleta paralela ativa: uma chamada com todos, prazo = o maior (25 s);
      senão, uma por bloco, cada uma com o SEU prazo (Eventos 25, Desempenho 15, Protecao 15, Energia 15, Perifericos 15).
      Devolve {Modo, Segundos, Resultados}: por fonte, {Nome, Prazo, Saida (o objeto do bloco ou $null), Erro}.
      -SidUsuario vai só para o bloco de periféricos (privacidade da conta da sessão); -LetraSistema, para o de energia.
    #>
    param([string[]]$Fontes = @(), [string]$SidUsuario = '', [string]$LetraSistema = 'C')
    $escolhidas = @($Script:FontesAnalise | Where-Object { $Fontes.Count -eq 0 -or $Fontes -contains $_.Nome })
    $itens = @(foreach ($f in $escolhidas) {
        $argumentos = switch ($f.Nome) { 'Perifericos' { , @([int]$f.Prazo, $SidUsuario) } 'Energia' { , @([int]$f.Prazo, $LetraSistema) } default { , @([int]$f.Prazo) } }
        [pscustomobject]@{ Nome = $f.Nome; Prazo = [int]$f.Prazo; Texto = (Get-BlocoLeituraAnalise -Fonte $f.Nome).ToString(); Argumentos = $argumentos } })
    return (Invoke-FontesComPrazo -Itens $itens)
}

function Get-SidContaSessao {
    <#
      EFEITO (leitura; 8.0.0): SID da conta da SESSÃO (a identidade de Update-IdentidadeSessao) para ler a privacidade
      de câmera e microfone DELA no HKEY_USERS — com o técnico numa conta administrativa diferente, o HKCU do processo
      não é o do usuário. Conta não verificada ou que não se traduz = '' (a leitura usa a conta de execução e diz isso).
      O SID só é passado ao bloco de periféricos: não vai para o modelo, o log nem o relatório.
    #>
    param($Identidade = $null)
    if (-not $Identidade -or -not $Identidade.Sessao -or "$($Identidade.Sessao.Status)" -ne 'Verificada' -or -not "$($Identidade.Sessao.Conta)") { return '' }
    if ($Identidade.Mesma -eq $true -and $Identidade.Execucao -and $Identidade.Execucao.Sid) { return "$($Identidade.Execucao.Sid)" }
    try { return (New-Object System.Security.Principal.NTAccount("$($Identidade.Sessao.Conta)")).Translate([System.Security.Principal.SecurityIdentifier]).Value }
    catch { return '' }   # conta que não se traduz (ex.: Entra sem cache): usa a conta de execução
}
