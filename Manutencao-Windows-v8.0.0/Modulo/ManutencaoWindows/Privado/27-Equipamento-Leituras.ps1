# Manutenção Windows Unificada — módulo ManutencaoWindows
# 27-Equipamento-Leituras
# 7.3.7 — novo: diagnósticos SÓ DE LEITURA da opção 7 (estado do Windows, discos, dispositivos com erro, ficha do
# equipamento, Entra ID e Intune, Windows Update e espaço do sistema) — a COLETA; carregado pelo
# ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é executado ao carregar. As decisões
# (puras) ficam em 27b-Equipamento-Decisoes; a orquestração, a tela e o relatório em 27c-Equipamento-Tela-Relatorio.

# =============================================================================
#  SEÇÃO 27 — EQUIPAMENTO E WINDOWS: COLETA (7.3.7)
#  Toda leitura aqui é de SOMENTE LEITURA: nada é instalado, buscado na internet, alterado nem aberto.
#    BLOCOS ..... Get-BlocoLeituraEquipamento devolve um bloco AUTÔNOMO (sem funções do módulo) por fonte
#                 lenta: Ficha (CIM), Discos (Storage), Dispositivos (CIM), WindowsUpdate (COM, histórico e a
#                 busca OFFLINE da última verificação do próprio Windows) e Espaco (sistema de arquivos, sem
#                 seguir link). Cada bloco devolve só texto, números e datas ISO (UTC).
#    EXECUÇÃO ... Invoke-LeiturasEquipamento roda os blocos por Invoke-BlocoParalelo: com a coleta paralela
#                 ativa (PowerShell 7 e ColetaParalela), todos juntos com o maior prazo; senão, um por vez, cada
#                 um com o SEU prazo. Bloco sem resposta no prazo = TempoEsgotado (nunca "sem problemas").
#    RÁPIDAS .... Read-RegistroEquipamento (Registro local) e Read-EntraDsregcmd (dsregcmd /status).
#  Privacidade: série, MAC, SSID, locatário, DeviceId e UPN da matrícula vão só para a tela, o log local e o
#  relatório LOCAL; a telemetria os mascara pelo nome do campo (19-Telemetria). O BSSID nunca é lido.
# =============================================================================

# Fontes em bloco e o prazo de cada uma (segundos)
$Script:FontesEquipamento = @(
    [pscustomobject]@{ Nome = 'Ficha'; Prazo = 15 }
    [pscustomobject]@{ Nome = 'Discos'; Prazo = 20 }
    [pscustomobject]@{ Nome = 'Dispositivos'; Prazo = 15 }
    [pscustomobject]@{ Nome = 'WindowsUpdate'; Prazo = 30 }
    [pscustomobject]@{ Nome = 'Espaco'; Prazo = 20 }
)

function Get-BlocoLeituraEquipamento {
    <#
      PURA (7.3.7): só DEVOLVE o bloco (fora da lista de pureza: o bloco devolvido lê o Windows, como
      Get-BlocoSondaRede). Cada bloco é AUTÔNOMO (roda num runspace próprio, sem funções do módulo) e
      devolve um objeto com texto, números e datas ISO em UTC; erros parciais vão em Erros (a fonte continua
      lida) e erro total em Erro. -Fonte: Ficha, Discos, Dispositivos, WindowsUpdate ou Espaco.
      8.0.0: cada bloco fica na própria função (Get-BlocoEquipamento<Fonte>), com o MESMO texto; aqui só a escolha pela fonte.
    #>
    param([Parameter(Mandatory = $true)][ValidateSet('Ficha', 'Discos', 'Dispositivos', 'WindowsUpdate', 'Espaco')][string]$Fonte)
    switch ($Fonte) {
        'Ficha' { return (Get-BlocoEquipamentoFicha) }
        'Discos' { return (Get-BlocoEquipamentoDiscos) }
        'Dispositivos' { return (Get-BlocoEquipamentoDispositivos) }
        'WindowsUpdate' { return (Get-BlocoEquipamentoWindowsUpdate) }
        'Espaco' { return (Get-BlocoEquipamentoEspaco) }
    }
}

function Get-BlocoEquipamentoFicha {
    <#
      PURA (8.0.0, extraída de Get-BlocoLeituraEquipamento da 7.3.7): o bloco AUTÔNOMO da fonte Ficha da opção 7 —
      a ficha do equipamento por CIM. Fora da lista de pureza: o bloco devolvido lê o Windows.
    #>
    return {
        param([int]$PrazoSeg = 15)
        $op = [Math]::Max(1, $PrazoSeg - 2)
        $erros = New-Object System.Collections.ArrayList
        $ler = { param([string]$Classe, [string]$Ns = 'root/cimv2')
            try { return @(Get-CimInstance -ClassName $Classe -Namespace $Ns -OperationTimeoutSec $op -ErrorAction Stop) }
            catch { [void]$erros.Add(('{0}: {1}' -f $Classe, "$($_.Exception.Message)".Trim())); return $null } }   # 8.0.0 (B3): sem espaço no fim
        $iso = { param($d) if ($d -is [datetime] -and $d.Year -gt 1601) { $d.ToUniversalTime().ToString('o') } else { $null } }
        $cs = @(& $ler 'Win32_ComputerSystem') | Select-Object -First 1
        $bios = @(& $ler 'Win32_BIOS') | Select-Object -First 1
        $enc = @(& $ler 'Win32_SystemEnclosure') | Select-Object -First 1
        $os = @(& $ler 'Win32_OperatingSystem') | Select-Object -First 1
        # a classe que FALHA devolve $null, e @($null) tem 1 item: sem o filtro, a leitura perdida virava um processador,
        # um pente (0 byte, 1 slot em uso) ou um banco de memória "fantasma" (revisão 7.3.7)
        $cpus = @(@(& $ler 'Win32_Processor') | Where-Object { $_ })
        $pentes = @(@(& $ler 'Win32_PhysicalMemory') | Where-Object { $_ })
        $arr = @(@(& $ler 'Win32_PhysicalMemoryArray') | Where-Object { $_ })
        $vols = @(@(& $ler 'Win32_LogicalDisk') | Where-Object { $_ -and [int]$_.DriveType -eq 3 })
        # 8.0.0 (B2): unidade "fixa" SEM partição em disco (Google Drive, unidade criada por aplicativo) é virtual; a
        # associação não lida (lista vazia) não marca nenhuma (como na 7.3.7)
        $comPart = @{}
        if ($vols.Count) { foreach ($x in @(@(& $ler 'Win32_LogicalDiskToPartition') | Where-Object { $_ })) { $id = "$($x.Dependent.DeviceID)".Trim().ToUpperInvariant(); if ($id) { $comPart[$id] = $true } } }
        $bats = @(@(& $ler 'Win32_Battery') | Where-Object { $_ })
        $projeto = $null; $carga = $null
        if ($bats.Count) {   # a capacidade (mWh) só existe com bateria; sem ela, root\wmi nem é consultado
            $est = @(@(& $ler 'BatteryStaticData' 'root/wmi') | Where-Object { $_ }); $full = @(@(& $ler 'BatteryFullChargedCapacity' 'root/wmi') | Where-Object { $_ })
            if ($est.Count) { $projeto = [long](@($est | ForEach-Object { [long]$_.DesignedCapacity }) | Measure-Object -Sum).Sum }
            if ($full.Count) { $carga = [long](@($full | ForEach-Object { [long]$_.FullChargedCapacity }) | Measure-Object -Sum).Sum }
        }
        [pscustomobject]@{
            Fabricante = $(if ($cs) { "$($cs.Manufacturer)".Trim() } else { $null }); Modelo = $(if ($cs) { "$($cs.Model)".Trim() } else { $null })
            Familia = $(if ($cs) { "$($cs.SystemFamily)".Trim() } else { $null }); MemoriaUtilizavelBytes = $(if ($cs) { [long]$cs.TotalPhysicalMemory } else { $null })
            SerieBios = $(if ($bios) { "$($bios.SerialNumber)".Trim() } else { $null }); SerieChassi = $(if ($enc) { "$($enc.SerialNumber)".Trim() } else { $null })
            ChassiTipos = @(if ($enc) { @($enc.ChassisTypes) | ForEach-Object { [int]$_ } })
            BiosVersao = $(if ($bios) { "$($bios.SMBIOSBIOSVersion)".Trim() } else { $null }); BiosFabricante = $(if ($bios) { "$($bios.Manufacturer)".Trim() } else { $null })
            BiosDataUtc = $(if ($bios) { & $iso $bios.ReleaseDate } else { $null })
            Processadores = @(foreach ($c in $cpus) { [pscustomobject]@{ Nome = "$($c.Name)".Trim(); Nucleos = [int]$c.NumberOfCores; Threads = [int]$c.NumberOfLogicalProcessors; Mhz = [int]$c.MaxClockSpeed } })
            Pentes = @(foreach ($p in $pentes) { [pscustomobject]@{ Slot = "$($p.DeviceLocator)".Trim(); Banco = "$($p.BankLabel)".Trim(); Bytes = [long]$p.Capacity
                                                                   Mhz = $(if ([int]$p.ConfiguredClockSpeed -gt 0) { [int]$p.ConfiguredClockSpeed } else { [int]$p.Speed })
                                                                   TipoSmbios = [int]$p.SMBIOSMemoryType; Fabricante = "$($p.Manufacturer)".Trim() } })
            SlotsTotal = $(if ($arr.Count) { [int](@($arr | Where-Object { [int]$_.Use -eq 3 } | ForEach-Object { [int]$_.MemoryDevices }) | Measure-Object -Sum).Sum } else { $null })
            SistemaNome = $(if ($os) { "$($os.Caption)".Trim() } else { $null }); SistemaVersao = $(if ($os) { "$($os.Version)" } else { $null })
            SistemaBuild = $(if ($os) { "$($os.BuildNumber)" } else { $null }); UltimoBootUtc = $(if ($os) { & $iso $os.LastBootUpTime } else { $null })
            InstaladoUtc = $(if ($os) { & $iso $os.InstallDate } else { $null })
            Volumes = @(foreach ($v in $vols) { [pscustomobject]@{ Letra = "$($v.DeviceID)"; Bytes = [long]$v.Size; LivreBytes = [long]$v.FreeSpace; SistemaArquivos = "$($v.FileSystem)"
                                                                 Virtual = $(if ($comPart.Count) { -not $comPart.ContainsKey("$($v.DeviceID)".Trim().ToUpperInvariant()) } else { $null }) } })
            Baterias = @(foreach ($b in $bats) { [pscustomobject]@{ CargaPct = $(if ($null -ne $b.EstimatedChargeRemaining) { [int]$b.EstimatedChargeRemaining } else { $null }); Status = [int]$b.BatteryStatus } })
            CapacidadeProjetoMWh = $projeto; CapacidadeCargaMWh = $carga
            Erros = @($erros)
        }
    }
}

function Get-BlocoEquipamentoDiscos {
    <#
      PURA (8.0.0, extraída de Get-BlocoLeituraEquipamento da 7.3.7): o bloco AUTÔNOMO da fonte Discos da opção 7 —
      os discos pelo Storage (estado e contadores de confiabilidade). Fora da lista de pureza: o bloco devolvido lê o Windows.
    #>
    return {
        param([int]$PrazoSeg = 20)
        if (-not (Get-Command -Name 'Get-PhysicalDisk' -ErrorAction SilentlyContinue)) { return [pscustomobject]@{ SemCmdlet = $true; Erro = 'Get-PhysicalDisk indisponível'; Discos = @() } }
        try { $pds = @(Get-PhysicalDisk -ErrorAction Stop) } catch { return [pscustomobject]@{ SemCmdlet = $false; Erro = $_.Exception.Message; Discos = @() } }
        $num = { param($v) if ($null -eq $v) { $null } else { [double]$v } }
        $lista = foreach ($d in $pds) {
            $c = $null; $ce = $null
            try { $c = $d | Get-StorageReliabilityCounter -ErrorAction Stop } catch { $ce = $_.Exception.Message }
            [pscustomobject]@{
                Nome = "$($d.FriendlyName)".Trim(); Midia = "$($d.MediaType)"; Barramento = "$($d.BusType)"; Bytes = [long]$d.Size
                Saude = "$($d.HealthStatus)"; Operacional = @(@($d.OperationalStatus) | ForEach-Object { "$_" })
                Contadores = $(if ($c) { [pscustomobject]@{ Desgaste = (& $num $c.Wear); Temperatura = (& $num $c.Temperature); TemperaturaMax = (& $num $c.TemperatureMax)
                                                           ErrosLeituraNaoCorrigidos = (& $num $c.ReadErrorsUncorrected); ErrosEscritaNaoCorrigidos = (& $num $c.WriteErrorsUncorrected)
                                                           HorasLigado = (& $num $c.PowerOnHours) } } else { $null })
                ErroContadores = $ce
            }
        }
        [pscustomobject]@{ SemCmdlet = $false; Erro = $null; Discos = @($lista) }
    }
}

function Get-BlocoEquipamentoDispositivos {
    <#
      PURA (8.0.0, extraída de Get-BlocoLeituraEquipamento da 7.3.7): o bloco AUTÔNOMO da fonte Dispositivos da opção 7 —
      os dispositivos com erro, por CIM. Fora da lista de pureza: o bloco devolvido lê o Windows.
    #>
    return {
        param([int]$PrazoSeg = 15)
        $op = [Math]::Max(1, $PrazoSeg - 2)
        # só o nome, a classe e o código: o identificador da instância (que pode levar o número de série de um USB) não é lido
        try { $ds = @(Get-CimInstance -ClassName Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0' -Property Name, PNPClass, ConfigManagerErrorCode -OperationTimeoutSec $op -ErrorAction Stop) }
        catch { return [pscustomobject]@{ Erro = $_.Exception.Message; Itens = @() } }
        [pscustomobject]@{ Erro = $null; Itens = @(foreach ($d in $ds) { [pscustomobject]@{ Nome = "$($d.Name)".Trim(); Classe = "$($d.PNPClass)".Trim(); Codigo = [int]$d.ConfigManagerErrorCode } }) }
    }
}

function Get-BlocoEquipamentoWindowsUpdate {
    <#
      PURA (8.0.0, extraída de Get-BlocoLeituraEquipamento da 7.3.7): o bloco AUTÔNOMO da fonte WindowsUpdate da opção 7 —
      COM do Windows Update: histórico e a busca OFFLINE da última verificação do próprio Windows (nada é buscado
      nem instalado). Fora da lista de pureza: o bloco devolvido lê o Windows.
    #>
    return {
        param([int]$PrazoSeg = 30, [int]$MaxHistorico = 200)
        $erros = New-Object System.Collections.ArrayList
        $utc = { param($d) if ($d -is [datetime] -and $d.Year -gt 1601) { ([datetime]::SpecifyKind($d, [DateTimeKind]::Utc)).ToString('o') } else { $null } }
        # erro de um MÉTODO do COM vem embrulhado ('Exception calling "Search" with "1" argument(s): …'): vale a mensagem original
        $msg = { param($x) $e = $x.Exception; if ($e -is [System.Management.Automation.MethodException] -and $e.InnerException) { $e = $e.InnerException }; "$($e.Message)" }
        $r = [ordered]@{ TotalHistorico = $null; Historico = @(); UltimaBuscaUtc = $null; UltimaInstalacaoUtc = $null; ReinicioExigido = $null; Pendentes = $null; ErroPendentes = $null; Erros = @() }
        $sessao = $null
        try { $sessao = New-Object -ComObject 'Microsoft.Update.Session' } catch { [void]$erros.Add('sessão do Windows Update: ' + (& $msg $_)) }
        if ($sessao) {
            try {
                $b = $sessao.CreateUpdateSearcher(); $n = [int]$b.GetTotalHistoryCount(); $r.TotalHistorico = $n
                if ($n -gt 0) {
                    $r.Historico = @(foreach ($e in @($b.QueryHistory(0, [Math]::Min($n, $MaxHistorico)))) {
                        # revisão 7.3.7: as categorias (as definições do antivírus têm a sua) e o UpdateID, só lidos; o que faltar fica vazio
                        $cat = @(); try { $cat = @(@($e.Categories) | Where-Object { $_ } | ForEach-Object { "$($_.CategoryID)".Trim().ToLowerInvariant() } | Where-Object { $_ }) } catch { <# item sem categorias: a lista fica vazia #> }
                        $uid = $null; try { $uid = "$($e.UpdateIdentity.UpdateID)".Trim() } catch { <# item sem identidade: o UpdateID fica vazio #> }
                        # 8.0.0 (B1): o serviço de origem (a Microsoft Store tem o seu) e o cliente que pediu a instalação
                        $svc = $null; try { $svc = "$($e.ServiceID)".Trim() } catch { <# propriedade ausente: serviço vazio #> }
                        $cli = $null; try { $cli = "$($e.ClientApplicationID)".Trim() } catch { <# propriedade ausente: cliente vazio #> }
                        [pscustomobject]@{ DataUtc = (& $utc $e.Date); Operacao = [int]$e.Operation; Resultado = [int]$e.ResultCode; HResult = [long]$e.HResult; Titulo = "$($e.Title)".Trim()
                                           UpdateId = $(if ($uid) { $uid } else { $null }); Categorias = @($cat)
                                           ServicoId = $(if ($svc) { $svc } else { $null }); Cliente = $(if ($cli) { $cli } else { $null }) } })
                }
            } catch { [void]$erros.Add('histórico: ' + (& $msg $_)) }
            # pendências da ÚLTIMA verificação do próprio Windows: busca OFFLINE (Online = false), nada vai à internet
            try {
                $b2 = $sessao.CreateUpdateSearcher(); $b2.Online = $false
                $sr = $b2.Search('IsInstalled=0 and IsHidden=0')
                $r.Pendentes = @(foreach ($u in @($sr.Updates)) {
                    [pscustomobject]@{ Titulo = "$($u.Title)".Trim(); Severidade = "$($u.MsrcSeverity)"; Baixada = [bool]$u.IsDownloaded; Tipo = [int]$u.Type } })
            } catch { $r.ErroPendentes = & $msg $_ }
        }
        try { $au = New-Object -ComObject 'Microsoft.Update.AutoUpdate'; $res = $au.Results; $r.UltimaBuscaUtc = & $utc $res.LastSearchSuccessDate; $r.UltimaInstalacaoUtc = & $utc $res.LastInstallationSuccessDate }
        catch { [void]$erros.Add('datas do Windows Update: ' + (& $msg $_)) }
        try { $si = New-Object -ComObject 'Microsoft.Update.SystemInfo'; $r.ReinicioExigido = [bool]$si.RebootRequired } catch { [void]$erros.Add('reinício exigido: ' + (& $msg $_)) }
        $r.Erros = @($erros)
        [pscustomobject]$r
    }
}

function Get-BlocoEquipamentoEspaco {
    <#
      PURA (8.0.0, extraída de Get-BlocoLeituraEquipamento da 7.3.7): o bloco AUTÔNOMO da fonte Espaco da opção 7 —
      o tamanho das pastas da estimativa do espaço do sistema (sem seguir link). Fora da lista de pureza: o bloco devolvido lê o Windows.
    #>
    return {
        param([object[]]$Alvos = @(), [int]$PrazoSeg = 20)
        # orçamento PRÓPRIO, abaixo do prazo do bloco: estourou, devolve o que contou ("pelo menos")
        $sw = [Diagnostics.Stopwatch]::StartNew(); $lim = [Math]::Max(1, $PrazoSeg - 3)
        $rp = [IO.FileAttributes]::ReparsePoint
        $msg = { param($x) $e = $x.Exception; if ($e -is [System.Management.Automation.MethodException] -and $e.InnerException) { $e = $e.InnerException }; "$($e.Message)" }
        $saida = foreach ($a in @($Alvos)) {
            $r = [ordered]@{ Nome = "$($a.Nome)"; Caminho = "$($a.Caminho)"; Existe = $false; Bytes = [long]0; Arquivos = [long]0; Completo = $true; Negados = 0; Links = 0; TempoEsgotado = $false; Erro = $null }
            try {
                $raiz = New-Object IO.DirectoryInfo -ArgumentList $r.Caminho
                if ($raiz.Exists) {
                    $r.Existe = $true
                    if ($raiz.Attributes -band $rp) { $r.Links = 1; $r.Completo = $false; $r.Erro = 'a pasta é um link ou junção: não foi seguida' }
                    else {
                        $pilha = New-Object System.Collections.Stack; $pilha.Push($raiz)
                        while ($pilha.Count -gt 0) {
                            if ($sw.Elapsed.TotalSeconds -ge $lim) { $r.TempoEsgotado = $true; $r.Completo = $false; break }
                            $d = $pilha.Pop()
                            try {
                                foreach ($i in $d.EnumerateFileSystemInfos()) {
                                    if ($i.Attributes -band $rp) { $r.Links++; continue }   # link/junção nunca é seguido nem somado
                                    if ($i -is [IO.DirectoryInfo]) { $pilha.Push($i) } else { $r.Bytes += $i.Length; $r.Arquivos++ }
                                }
                            } catch { $r.Negados++; $r.Completo = $false }
                        }
                    }
                }
            } catch { $r.Erro = & $msg $_; $r.Completo = $false }
            [pscustomobject]$r
        }
        [pscustomobject]@{ Itens = @($saida); Segundos = [Math]::Round($sw.Elapsed.TotalSeconds, 1) }
    }
}

function Get-AlvosEspacoEquipamento {
    <#
      EFEITO (leitura do ambiente; 7.3.7): as pastas da estimativa do espaço do sistema, da mais leve à mais
      pesada (o orçamento de tempo, se estourar, pega a última): cache do Windows Update, relatórios de erro (WER),
      Lixeira e Windows.old. Raiz do Windows por Get-RaizSistemaWindows (o ponto único e simulável da 7.3.6).
    #>
    $raiz = Get-RaizSistemaWindows
    $unid = if ($raiz -and $raiz.Length -ge 2) { $raiz.Substring(0, 2) } else { $env:SystemDrive }
    $pd = if ($env:ProgramData) { $env:ProgramData } else { Join-Path $unid 'ProgramData' }
    return @(
        [pscustomobject]@{ Nome = 'Cache do Windows Update'; Caminho = (Join-Path $raiz 'SoftwareDistribution\Download') }
        [pscustomobject]@{ Nome = 'Relatórios de erro (WER)'; Caminho = (Join-Path $pd 'Microsoft\Windows\WER') }
        [pscustomobject]@{ Nome = 'Lixeira'; Caminho = (Join-Path $unid '$Recycle.Bin') }
        [pscustomobject]@{ Nome = 'Windows.old'; Caminho = (Join-Path $unid 'Windows.old') }
    )
}

function Invoke-FontesComPrazo {
    <#
      EFEITO (somente leitura; 8.0.0): o despacho comum das leituras com prazo, usado por Invoke-LeiturasEquipamento
      (opção 7) e Invoke-LeiturasAnalise (opção 17, na 28). -Itens = {Nome, Prazo, Texto (o bloco da fonte como texto),
      Argumentos}. Coleta paralela ativa: UMA chamada a Invoke-BlocoParalelo com todos, prazo = o maior; senão, uma por
      item, cada uma com o SEU prazo (-Sequencial). Devolve {Modo, Segundos, Resultados}: por fonte, {Nome, Prazo,
      Saida (o objeto do bloco ou $null), Erro}; fonte sem resposta = Erro 'sem resposta do bloco'. Fica nesta parte
      para continuar sob a mesma auditoria (lista do que é permitido) das leituras da opção 7.
    #>
    param([object[]]$Itens = @())
    # despachante AUTÔNOMO: recria o bloco da fonte a partir do texto e o chama com os argumentos dela
    $despacho = { param($f) $b = [scriptblock]::Create([string]$f.Texto); $a = @($f.Argumentos); & $b @a }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $paralelo = [bool](Test-ColetaParalelaAtiva)
    $brutos = if ($paralelo) {
        $max = [int](@($Itens | ForEach-Object { $_.Prazo }) | Measure-Object -Maximum).Maximum
        @(Invoke-BlocoParalelo -Bloco $despacho -Itens $Itens -TimeoutSeg $max -Limite ([Math]::Max(1, $Itens.Count)))
    } else {
        @(foreach ($i in $Itens) { Invoke-BlocoParalelo -Bloco $despacho -Itens @($i) -TimeoutSeg $i.Prazo -Sequencial })
    }
    $res = [ordered]@{}
    foreach ($x in $brutos) {
        if (-not $x -or -not $x.Item) { continue }
        $s = @(@($x.Saida) | Where-Object { $null -ne $_ }) | Select-Object -First 1
        $res[$x.Item.Nome] = [pscustomobject]@{ Nome = $x.Item.Nome; Prazo = $x.Item.Prazo; Saida = $s; Erro = $(if ($x.Erro) { "$($x.Erro)" } else { $null }) }
    }
    foreach ($i in $Itens) { if (-not $res.Contains($i.Nome)) { $res[$i.Nome] = [pscustomobject]@{ Nome = $i.Nome; Prazo = $i.Prazo; Saida = $null; Erro = 'sem resposta do bloco' } } }
    return [pscustomobject]@{ Modo = $(if ($paralelo) { 'Paralelo' } else { 'Sequencial' }); Segundos = [Math]::Round($sw.Elapsed.TotalSeconds, 1); Resultados = $res }
}

function Invoke-LeiturasEquipamento {
    <#
      EFEITO (somente leitura; 7.3.7): roda os blocos de Get-BlocoLeituraEquipamento por Invoke-BlocoParalelo.
      Coleta paralela ativa: uma chamada com todos, prazo = o maior (30 s); senão, uma por bloco, cada uma com o
      SEU prazo (Ficha 15, Discos 20, Dispositivos 15, WindowsUpdate 30, Espaco 20). Devolve {Modo, Segundos,
      Resultados}: por fonte, {Nome, Prazo, Saida (o objeto do bloco ou $null), Erro}. Sem resposta no prazo,
      Erro diz "tempo limite"; a decisão (ConvertTo-EstadoFonteEquipamento) faz disso TempoEsgotado.
      8.0.0: o despacho (paralelo ou um a um, com o prazo de cada bloco) é o comum, Invoke-FontesComPrazo — o mesmo da
      opção 17; aqui ficam só a escolha das fontes e os argumentos de cada bloco.
    #>
    param([string[]]$Fontes = @(), [object[]]$AlvosEspaco = @())
    $escolhidas = @($Script:FontesEquipamento | Where-Object { $Fontes.Count -eq 0 -or $Fontes -contains $_.Nome })
    $itens = @(foreach ($f in $escolhidas) {
        $arg = if ($f.Nome -eq 'Espaco') { @(, @($AlvosEspaco)) + @([int]$f.Prazo) } else { @([int]$f.Prazo) }
        [pscustomobject]@{ Nome = $f.Nome; Prazo = [int]$f.Prazo; Texto = (Get-BlocoLeituraEquipamento -Fonte $f.Nome).ToString(); Argumentos = $arg } })
    return (Invoke-FontesComPrazo -Itens $itens)
}

function Read-RegistroEquipamento {
    <#
      EFEITO (leitura do Registro LOCAL; 7.3.7): versão do Windows (DisplayVersion, build e UBR), Inicialização
      Rápida (HiberbootEnabled) e hibernação, política do Windows Update (WSUS, WUfB por política de grupo, e MDM em
      PolicyManager), matrículas de MDM (Enrollments: estado, provedor e UPN) e a última sincronização do cliente
      OMA-DM (ServerLastSuccessTime). Nada é gravado. Cada chave no próprio try: o que falha vai em Erros e o
      resto continua lido; chave ausente não é erro (a política simplesmente não existe). Revisão 7.3.7: se uma das
      chaves da política (WindowsUpdate, AU ou a do MDM) falhar, PoliticaWU = $null — a política fica "não
      verificada", nunca "padrão"; a matrícula que não pôde ser lida também vai em Erros ("Enrollments: …").
    #>
    $erros = New-Object System.Collections.ArrayList
    $prop = { param([string]$Chave)
        try { if (Test-Path -LiteralPath $Chave) { return (Get-ItemProperty -LiteralPath $Chave -ErrorAction Stop) } }
        catch { [void]$erros.Add(('{0}: {1}' -f $Chave, $_.Exception.Message)) }
        return $null }
    $val = { param($Obj, [string]$Nome) if ($Obj -and $Obj.PSObject.Properties[$Nome]) { return $Obj.$Nome }; return $null }
    $cv = & $prop 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $versao = [pscustomobject]@{ Produto = (& $val $cv 'ProductName'); Edicao = (& $val $cv 'EditionID'); VersaoRecurso = (& $val $cv 'DisplayVersion'); ReleaseId = (& $val $cv 'ReleaseId')
                                 Build = (& $val $cv 'CurrentBuild'); Ubr = (& $val $cv 'UBR'); Lida = [bool]$cv }
    $sm = & $prop 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power'
    $pw = & $prop 'HKLM:\SYSTEM\CurrentControlSet\Control\Power'
    $rapida = [pscustomobject]@{ HiberbootEnabled = (& $val $sm 'HiberbootEnabled'); HibernateEnabled = (& $val $pw 'HibernateEnabled'); Lida = [bool]($sm -or $pw) }
    $e0 = $erros.Count   # revisão 7.3.7: uma das chaves da política (WindowsUpdate, AU ou a do MDM) que falha = política NÃO verificada
    $wu = & $prop 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    $au = & $prop 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'
    $nomesWu = @('WUServer', 'WUStatusServer', 'DoNotConnectToWindowsUpdateInternetLocations', 'DisableDualScan', 'DeferFeatureUpdates', 'DeferFeatureUpdatesPeriodInDays',
                 'DeferQualityUpdates', 'DeferQualityUpdatesPeriodInDays', 'TargetReleaseVersion', 'TargetReleaseVersionInfo', 'ProductVersion', 'SetDisableUXWUAccess')
    $pol = [ordered]@{}; foreach ($n in $nomesWu) { $v = & $val $wu $n; if ($null -ne $v) { $pol[$n] = $v } }
    foreach ($n in @('UseWUServer', 'NoAutoUpdate', 'AUOptions', 'NoAutoRebootWithLoggedOnUsers', 'ScheduledInstallDay', 'ScheduledInstallTime')) { $v = & $val $au $n; if ($null -ne $v) { $pol[$n] = $v } }   # 8.0.0 (B5): + o agendamento
    $mdm = & $prop 'HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Update'
    $mdmNomes = @(if ($mdm) { @($mdm.PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' -and $_.Name -notlike '*_ProviderSet' -and $_.Name -notlike '*_WinningProvider' } | ForEach-Object { $_.Name }) })
    $polLida = ($erros.Count -eq $e0)
    $matr = @()
    try {
        if (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Enrollments') {
            $matr = @(foreach ($k in @(Get-ChildItem -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Enrollments' -ErrorAction Stop)) {
                $p = $null; try { $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction Stop } catch { [void]$erros.Add(('Enrollments: {0}' -f $_.Exception.Message)) }   # revisão 7.3.7: não engolir
                if (-not $p) { continue }
                $pid0 = & $val $p 'ProviderID'; if ($null -eq $pid0) { continue }   # subchaves técnicas sem provedor ficam fora
                [pscustomobject]@{ Id = $k.PSChildName; Estado = (& $val $p 'EnrollmentState'); Provedor = "$pid0"; UpnMatriculaIntune = (& $val $p 'UPN'); Tipo = (& $val $p 'EnrollmentType') } })
        }
    } catch { [void]$erros.Add(('Enrollments: {0}' -f $_.Exception.Message)) }
    $omadm = @()
    try {
        if (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Provisioning\OMADM\Accounts') {
            $omadm = @(foreach ($k in @(Get-ChildItem -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Provisioning\OMADM\Accounts' -ErrorAction Stop)) {
                $ci = & $prop (Join-Path $k.PSPath 'Protected\ConnInfo')
                if ($ci) { [pscustomobject]@{ Conta = $k.PSChildName; UltimoSucesso = (& $val $ci 'ServerLastSuccessTime'); UltimoAcesso = (& $val $ci 'ServerLastAccessTime') } } })
        }
    } catch { [void]$erros.Add(('OMADM: {0}' -f $_.Exception.Message)) }
    return [pscustomobject]@{ Versao = $versao; InicializacaoRapida = $rapida; PoliticaWU = $(if ($polLida) { [pscustomobject]$pol } else { $null }); PoliticaWUMdm = @($mdmNomes)
                              Matriculas = @($matr); Omadm = @($omadm); Erros = @($erros) }
}

function Read-EntraDsregcmd {
    <#
      EFEITO (leitura; 7.3.7): "dsregcmd /status" por Invoke-NativeCommand (só consulta: nunca /join, /leave nem
      /refreshprt). A saída é a mesma em qualquer idioma do Windows; ConvertFrom-SaidaDsregcmd (pura) a lê por
      campo. Sem o executável (Windows sem o recurso): Disponivel=$false, sem rodar nada.
    #>
    if (-not (Test-ComandoDisponivel -Nome 'dsregcmd.exe')) { return [pscustomobject]@{ Disponivel = $false; Codigo = $null; Linhas = @(); Erro = 'dsregcmd.exe não encontrado' } }
    $r = Invoke-NativeCommand -Arquivo 'dsregcmd.exe' -Argumentos @('/status')
    $erro = if ($r.ErroInicializacao) { "$($r.ErroInicializacao)" } elseif ($null -ne $r.Codigo -and [int]$r.Codigo -ne 0) { 'dsregcmd retornou {0}' -f $r.Codigo } else { $null }
    return [pscustomobject]@{ Disponivel = $true; Codigo = $r.Codigo; Linhas = @($r.Linhas); Erro = $erro }
}
