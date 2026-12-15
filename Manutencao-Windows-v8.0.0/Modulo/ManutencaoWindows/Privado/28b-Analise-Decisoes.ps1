# Manutenção Windows Unificada — módulo ManutencaoWindows
# 28b-Analise-Decisoes
# 8.0.0 — divisão por tamanho (partes com até 600 linhas): 1 função(ões) foram para 28c-Analise-Tela-Relatorio.ps1, com o mesmo texto.
# 8.0.0 — novo: as DECISÕES (puras) da opção 17 (Análise de problemas): cada leitura bruta (28) vira um modelo com os
# achados — nível do painel, texto, EVIDÊNCIA (o que foi lido) e o que fazer em TEXTO (aponta a opção da ferramenta ou
# a tela do Windows; nada é aberto nem corrigido). Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos
# testes). Só definições.

# =============================================================================
#  SEÇÃO 28b — ANÁLISE DE PROBLEMAS: DECISÕES PURAS (8.0.0)
#  Regras (as da opção 7): fonte que falhou, esgotou o prazo ou não teve privilégio é "não verificado" ([SEM DADO]),
#  nunca "sem problemas"; uma causa = UMA linha (a fonte de eventos que falha não vira três linhas); nada aqui lê o
#  Windows, o relógio ou o estado global. Níveis: Falha > Atencao > Pendente > SemDado > Conforme > Info.
#  Limites em $Script:LimitesAnalise (documentados no GUIA-DO-ANALISTA.md).
# =============================================================================

$Script:LimitesAnalise = [pscustomobject]@{
    DesligamentosFalha     = 3     # desligamentos inesperados em 30 dias: 1–2 = aviso, 3+ = falha
    DiscoFalhaTotal        = 5     # eventos de disco/armazenamento em 30 dias: qualquer um = aviso; 5+ (ou bloco defeituoso/controlador) = falha
    LimitacaoAviso         = 10    # limitações do processador pelo firmware em 30 dias (poucas são comuns na inicialização)
    TravamentosAviso       = 3     # paradas do MESMO aplicativo em 7 dias
    InicializacaoAvisoSeg  = 120   # mediana do tempo de inicialização (Diagnostics-Performance, evento 100)
    CpuAvisoPct            = 85    # média da amostra de 5 s
    MemoriaAvisoPct        = 90
    MemoriaFalhaPct        = 97
    MemoriaMinimaGB        = 4     # memória utilizável abaixo disso = aviso
    DiscoOcupadoAvisoPct   = 90    # % do tempo com o disco ocupado na amostra
    AssinaturaAvisoDias    = 3     # idade das assinaturas do Defender
    AssinaturaFalhaDias    = 7
    BateriaAvisoPct        = 20    # carga na bateria (descarregando) antes de manutenção longa
}

# Códigos de parada (tela azul) mais comuns: nome e a família da causa provável (o texto da família está em Get-DicaParadaAnalise)
$Script:CodigosParada = @{
    '0x0000000A' = @('IRQL_NOT_LESS_OR_EQUAL', 'driver'); '0x00000019' = @('BAD_POOL_HEADER', 'driver'); '0x0000001A' = @('MEMORY_MANAGEMENT', 'memoria')
    '0x0000001E' = @('KMODE_EXCEPTION_NOT_HANDLED', 'driver'); '0x00000024' = @('NTFS_FILE_SYSTEM', 'disco'); '0x0000003B' = @('SYSTEM_SERVICE_EXCEPTION', 'driver')
    '0x0000004E' = @('PFN_LIST_CORRUPT', 'memoria'); '0x00000050' = @('PAGE_FAULT_IN_NONPAGED_AREA', 'memoria'); '0x00000077' = @('KERNEL_STACK_INPAGE_ERROR', 'disco')
    '0x0000007A' = @('KERNEL_DATA_INPAGE_ERROR', 'disco'); '0x0000007E' = @('SYSTEM_THREAD_EXCEPTION_NOT_HANDLED', 'driver'); '0x0000007F' = @('UNEXPECTED_KERNEL_MODE_TRAP', 'hardware')
    '0x0000009F' = @('DRIVER_POWER_STATE_FAILURE', 'energia'); '0x000000BE' = @('ATTEMPTED_WRITE_TO_READONLY_MEMORY', 'driver'); '0x000000C2' = @('BAD_POOL_CALLER', 'driver')
    '0x000000C5' = @('DRIVER_CORRUPTED_EXPOOL', 'driver'); '0x000000D1' = @('DRIVER_IRQL_NOT_LESS_OR_EQUAL', 'driver'); '0x000000EF' = @('CRITICAL_PROCESS_DIED', 'sistema')
    '0x000000F4' = @('CRITICAL_OBJECT_TERMINATION', 'disco'); '0x00000101' = @('CLOCK_WATCHDOG_TIMEOUT', 'hardware'); '0x00000109' = @('CRITICAL_STRUCTURE_CORRUPTION', 'memoria')
    '0x00000116' = @('VIDEO_TDR_FAILURE', 'video'); '0x00000119' = @('VIDEO_SCHEDULER_INTERNAL_ERROR', 'video'); '0x00000124' = @('WHEA_UNCORRECTABLE_ERROR', 'hardware')
    '0x0000012B' = @('FAULTY_HARDWARE_CORRUPTED_PAGE', 'memoria'); '0x00000133' = @('DPC_WATCHDOG_VIOLATION', 'driver'); '0x00000139' = @('KERNEL_SECURITY_CHECK_FAILURE', 'driver')
    '0x0000013A' = @('KERNEL_MODE_HEAP_CORRUPTION', 'driver'); '0x00000144' = @('BUGCODE_USB3_DRIVER', 'driver'); '0x00000154' = @('UNEXPECTED_STORE_EXCEPTION', 'disco')
    '0x000001CA' = @('SYNTHETIC_WATCHDOG_TIMEOUT', 'hardware')
}

function New-AchadoAnalise {
    <# PURA (8.0.0): um achado da opção 17 — o de New-AchadoEquipamento (área, nível, texto, próximo passo) com a EVIDÊNCIA (o que foi lido). #>
    param([string]$Area, [string]$Nivel, [string]$Texto, [string]$Evidencia = '', [string]$ProximoPasso = '')
    return [pscustomobject]@{ Area = $Area; Nivel = $Nivel; Texto = $Texto; Evidencia = $(if ($Evidencia) { $Evidencia } else { $null }); ProximoPasso = $(if ($ProximoPasso) { $ProximoPasso } else { $null }) }
}

function Get-ContagemPorChaveAnalise {
    <# PURA (8.0.0): contagem por chave (texto vazio fica de fora), da maior para a menor e, no empate, pela chave — [{Nome, Quantidade}]. #>
    param([object[]]$Chaves = @())
    $cont = @{}
    foreach ($c in @($Chaves)) { $k = "$c"; if (-not $k) { continue }; if ($cont.ContainsKey($k)) { $cont[$k]++ } else { $cont[$k] = 1 } }
    return @(@($cont.Keys) | ForEach-Object { [pscustomobject]@{ Nome = $_; Quantidade = [int]$cont[$_] } } |
             Sort-Object -Property @{ Expression = 'Quantidade'; Descending = $true }, @{ Expression = 'Nome' })
}

function Test-ParteLidaAnalise {
    <# PURA (8.0.0): a parte de um bloco ({Lido, Erro, ...}) foi lida? #>
    param($Parte)
    return [bool]($Parte -and $Parte.PSObject.Properties['Lido'] -and $Parte.Lido -eq $true)
}

function Test-FonteLidaAnalise {
    <# PURA (8.0.0): a fonte INTEIRA da opção 17 foi lida? Há leitura bruta e o estado (quando informado) é Consultada. #>
    param($Bruto = $null, $Estado = $null)
    return [bool]($Bruto -and -not ($Estado -and "$($Estado.Estado)" -ne 'Consultada'))
}

function New-AchadoFonteNaoLidaAnalise {
    <# PURA (8.0.0): o [SEM DADO] da fonte INTEIRA não lida — o motivo do estado dela ou, sem estado, "Falhou: sem resposta". #>
    param([string]$Area, [string]$Nome, $Estado = $null)
    $e = if ($Estado) { $Estado } else { [pscustomobject]@{ Estado = 'Falhou'; Erro = 'sem resposta' } }
    return (New-AchadoNaoLidoAnalise -Area $Area -Nome $Nome -Estado $e)
}

function New-AchadoNaoLidoAnalise {
    <#
      PURA (8.0.0): o achado [SEM DADO] de uma fonte ou parte não lida — "<Nome>: não verificado — <motivo>". Com o estado
      da fonte (ConvertTo-EstadoFonteEquipamento) que não é Consultada, o motivo é o dele; senão, o erro da parte.
    #>
    param([string]$Area, [string]$Nome, $Estado = $null, $Parte = $null)
    if ($Estado -and "$($Estado.Estado)" -ne 'Consultada') { return (New-AchadoAnalise -Area $Area -Nivel 'SemDado' -Texto ('{0}: {1}' -f $Nome, (Get-TextoEstadoFonteEquipamento $Estado))) }
    $erro = if ($Parte -and $Parte.PSObject.Properties['Erro'] -and $Parte.Erro) { "$($Parte.Erro)" } else { 'sem resposta' }
    $motivo = if ($erro -match '(?i)acesso negado|access (is )?denied|0x80070005|0x80041003') { 'exige administrador' } else { 'a consulta falhou: ' + $erro }
    return (New-AchadoAnalise -Area $Area -Nivel 'SemDado' -Texto ('{0}: não verificado — {1}' -f $Nome, $motivo))
}

function Get-DicaParadaAnalise {
    <# PURA (8.0.0): nome e o que fazer para um código de parada ("0x0000009F"); código fora da tabela = nome $null e a dica geral. #>
    param([string]$Codigo)
    $c = "$Codigo".Trim(); if ($c -match '^0x[0-9A-Fa-f]{8}$') { $c = '0x' + $c.Substring(2).ToUpperInvariant() }
    $par = $Script:CodigosParada[$c]
    $familia = if ($par) { $par[1] } else { '' }
    $dica = switch ($familia) {
        'driver'   { 'costuma ser driver: atualize os drivers de vídeo, rede, chipset e armazenamento pelo fabricante' }
        'memoria'  { 'costuma ser memória: rode o Diagnóstico de Memória do Windows (mdsched) e confira os pentes' }
        'disco'    { 'costuma ser disco ou controlador: veja a saúde do disco (opção 7), agende a verificação do volume (opção 14) e faça backup' }
        'hardware' { 'erro de hardware: confira temperatura, memória, processador e fonte, e atualize o firmware (BIOS)' }
        'sistema'  { 'processo essencial encerrado: rode a opção 11 (verificar e reparar o Windows) e atualize os drivers' }
        'video'    { 'driver de vídeo: atualize ou reinstale o driver da placa de vídeo' }
        'energia'  { 'driver na suspensão ou hibernação: atualize chipset, rede e vídeo; teste sem a Inicialização Rápida' }
        default    { 'anote o código e analise o despejo em C:\Windows\Minidump (WinDbg)' }
    }
    return [pscustomobject]@{ Codigo = $c; Nome = $(if ($par) { $par[0] } else { $null }); Familia = $(if ($familia) { $familia } else { $null }); Dica = $dica }
}

function Get-TextoContagemAnalise {
    <# PURA (8.0.0): "a (3), b (1)" — contagem por chave, da maior para a menor (empate pela chave), até -Maximo itens e "+N". #>
    param([object[]]$Chaves = @(), [int]$Maximo = 4)
    $g = @(Get-ContagemPorChaveAnalise -Chaves $Chaves)
    if (-not $g.Count) { return '' }
    $t = (@($g | Select-Object -First $Maximo | ForEach-Object { '{0} ({1})' -f $_.Nome, $_.Quantidade }) -join ', ')
    if ($g.Count -gt $Maximo) { $t += (' e mais {0}' -f ($g.Count - $Maximo)) }
    return $t
}

function Get-MaisRecenteAnalise {
    <#
      PURA (8.0.0): a data mais recente de uma lista de itens com DataUtc (ISO em UTC, como os blocos devolvem, ou
      [datetime]) — formatada para leitura (Format-DataEquipamento) ou ''. Compara pelo INSTANTE
      (ConvertTo-DataUtcEquipamento), nunca pelo texto: [datetime] virava "MM/dd/yyyy ...", que a ordenação de texto e o
      Format-DataEquipamento não leem (a evidência saía "último em " sem data). Data ilegível fica de fora.
    #>
    param([object[]]$Itens = @())
    $d = @(@($Itens) | Where-Object { $_ -and $_.DataUtc } | ForEach-Object { ConvertTo-DataUtcEquipamento $_.DataUtc } | Where-Object { $null -ne $_ } | Sort-Object -Descending | Select-Object -First 1)
    if (-not $d.Count) { return '' }
    return (Format-DataEquipamento $d[0])
}

function ConvertTo-EstabilidadeAnalise {
    <#
      PURA (8.0.0): desligamentos inesperados (41 Kernel-Power e 6008: conta-se o MAIOR dos dois — um desligamento costuma
      gerar os dois), reinícios pedidos (1074, por processo), telas azuis (1001 do WER; sem ele, o 41 com código de
      parada), erros de hardware (WHEA: erro = falha, corrigido = aviso), disco e sistema de arquivos (disk, Ntfs e
      controladores) e a limitação do processador pelo firmware. Fonte de eventos não lida = UMA linha [SEM DADO]
      (vale também para aplicativos e inicialização, que vêm da mesma fonte). As partes ficam em Add-DesligamentosAnalise
      (desligamentos e telas azuis) e Add-HardwareAnalise (WHEA, disco e limitação do processador).
    #>
    param($Bruto = $null, $Estado = $null)
    $A = 'Estabilidade'
    $ach = New-Object System.Collections.ArrayList
    $mod = [ordered]@{ Lida = $false; Dias = $null; Inesperados = $null; ComTelaAzul = $null; ReiniciosPedidos = $null; TelasAzuis = @(); WheaErros = $null; WheaCorrigidos = $null; EventosDisco = $null; Limitacoes = $null }
    if (-not (Test-FonteLidaAnalise $Bruto $Estado)) {
        [void]$ach.Add((New-AchadoFonteNaoLidaAnalise -Area $A -Nome 'Eventos do sistema (estabilidade, aplicativos e inicialização)' -Estado $Estado))
        $mod.Achados = @($ach); return [pscustomobject]$mod
    }
    $mod.Lida = $true; $mod.Dias = [int]$Bruto.Dias
    Add-DesligamentosAnalise -Bruto $Bruto -Modelo $mod -Achados $ach
    Add-HardwareAnalise -Bruto $Bruto -Modelo $mod -Achados $ach
    $mod.Achados = @($ach)
    return [pscustomobject]$mod
}

function Add-DesligamentosAnalise {
    <#
      PURA (8.0.0, extraída de ConvertTo-EstabilidadeAnalise): desligamentos inesperados (41 Kernel-Power e 6008: conta-se
      o MAIOR dos dois), reinícios pedidos (1074, por processo) e telas azuis (1001 do WER; sem ele, o 41 com código de
      parada). Acrescenta os achados em -Achados e preenche Inesperados, ComTelaAzul, ReiniciosPedidos e TelasAzuis do
      -Modelo (o dicionário de ConvertTo-EstabilidadeAnalise). Não devolve nada.
    #>
    param($Bruto, $Modelo, [System.Collections.ArrayList]$Achados)
    $A = 'Estabilidade'; $L = $Script:LimitesAnalise; $dias = [int]$Bruto.Dias; $mod = $Modelo; $ach = $Achados
    $d = $Bruto.Desligamentos; $e41 = @()
    if (-not (Test-ParteLidaAnalise $d)) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Desligamentos' -Parte $d)) }
    else {
        $it = @(@($d.Itens) | Where-Object { $_ })
        $e41 = @($it | Where-Object { [int]$_.Id -eq 41 }); $e6008 = @($it | Where-Object { [int]$_.Id -eq 6008 }); $e1074 = @($it | Where-Object { [int]$_.Id -eq 1074 })
        $n = [Math]::Max($e41.Count, $e6008.Count); $azul = @($e41 | Where-Object { $_.BugCheck }).Count
        $mod.Inesperados = $n; $mod.ComTelaAzul = $azul; $mod.ReiniciosPedidos = $e1074.Count
        if ($n -eq 0) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto ('Nenhum desligamento inesperado em {0} dias.' -f $dias))) }
        else {
            [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel $(if ($n -ge $L.DesligamentosFalha) { 'Falha' } else { 'Atencao' }) `
                -Texto ('{0} desligamento(s) inesperado(s) em {1} dias{2}' -f $n, $dias, $(if ($azul) { ' ({0} com tela azul)' -f $azul } else { '' })) `
                -Evidencia ('evento 41 (Kernel-Power): {0} · evento 6008: {1} · último em {2}' -f $e41.Count, $e6008.Count, (Get-MaisRecenteAnalise -Itens (@($e41) + @($e6008)))) `
                -ProximoPasso $(if ($azul) { 'Veja as telas azuis nesta mesma área.' } else { 'Sem tela azul costuma ser energia: confira fonte, tomada, nobreak ou bateria e a temperatura (poeira e ventilação).' })))
        }
        if ($e1074.Count) {
            [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Info' -Texto ('{0} reinício(s) ou desligamento(s) pedido(s) em {1} dias' -f $e1074.Count, $dias) `
                -Evidencia ('pedidos por: {0}' -f $(if (@($e1074 | Where-Object { $_.Processo }).Count) { Get-TextoContagemAnalise -Chaves @($e1074 | ForEach-Object { $_.Processo }) } else { 'processo não informado' }))))
        }
    }
    $b = $Bruto.TelasAzuis
    if (-not (Test-ParteLidaAnalise $b)) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Telas azuis' -Parte $b)) }
    else {
        $lista = @(@($b.Itens) | Where-Object { $_ })
        if (-not $lista.Count) { $lista = @($e41 | Where-Object { $_.BugCheck } | ForEach-Object { [pscustomobject]@{ DataUtc = $_.DataUtc; Codigo = $_.BugCheck } }) }
        $mod.TelasAzuis = @($lista | ForEach-Object { $p = Get-DicaParadaAnalise $_.Codigo; [pscustomobject]@{ DataUtc = $_.DataUtc; Codigo = $p.Codigo; Nome = $p.Nome } })
        if (-not $lista.Count) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto ('Nenhuma tela azul em {0} dias.' -f $dias))) }
        else {
            $principal = @(Get-ContagemPorChaveAnalise -Chaves @($mod.TelasAzuis | ForEach-Object { $_.Codigo }))
            $dica = Get-DicaParadaAnalise $(if ($principal.Count) { $principal[0].Nome } else { '' })
            [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Falha' -Texto ('{0} tela(s) azul(is) em {1} dias' -f $lista.Count, $dias) `
                -Evidencia ('{0} · última em {1}' -f (Get-TextoContagemAnalise -Chaves @($mod.TelasAzuis | ForEach-Object { if ($_.Nome) { '{0} {1}' -f $_.Codigo, $_.Nome } else { "$($_.Codigo)" } }) -Maximo 3), (Get-MaisRecenteAnalise -Itens $lista)) `
                -ProximoPasso ('Mais frequente: {0}{1} — {2}.' -f $dica.Codigo, $(if ($dica.Nome) { ' ' + $dica.Nome } else { '' }), $dica.Dica)))
        }
    }
}

function Add-HardwareAnalise {
    <#
      PURA (8.0.0, extraída de ConvertTo-EstabilidadeAnalise): erros de hardware (WHEA: erro = falha, corrigido = aviso),
      disco e sistema de arquivos (disk, Ntfs e controladores; bloco defeituoso, controlador ou 5+ eventos = falha) e a
      limitação do processador pelo firmware. Acrescenta os achados em -Achados e preenche WheaErros, WheaCorrigidos,
      EventosDisco e Limitacoes do -Modelo. Não devolve nada.
    #>
    param($Bruto, $Modelo, [System.Collections.ArrayList]$Achados)
    $A = 'Estabilidade'; $L = $Script:LimitesAnalise; $dias = [int]$Bruto.Dias; $mod = $Modelo; $ach = $Achados
    $w = $Bruto.Whea
    if (-not (Test-ParteLidaAnalise $w)) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Erros de hardware (WHEA)' -Parte $w)) }
    else {
        $it = @(@($w.Itens) | Where-Object { $_ }); $erros = @($it | Where-Object { [int]$_.Nivel -in @(1, 2) }); $corr = @($it | Where-Object { [int]$_.Nivel -eq 3 })
        $mod.WheaErros = $erros.Count; $mod.WheaCorrigidos = $corr.Count
        if ($erros.Count) {
            [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Falha' -Texto ('{0} erro(s) de hardware não corrigido(s) (WHEA) em {1} dias' -f $erros.Count, $dias) -Evidencia ('eventos {0} · último em {1}' -f (Get-TextoContagemAnalise -Chaves @($erros | ForEach-Object { $_.Id })), (Get-MaisRecenteAnalise -Itens $erros)) `
                -ProximoPasso 'Confira temperatura, memória e processador e atualize o firmware (BIOS); se repetir, acione a garantia.'))
        } elseif ($corr.Count) {
            [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto ('{0} erro(s) de hardware corrigido(s) (WHEA) em {1} dias' -f $corr.Count, $dias) -Evidencia ('eventos {0} · último em {1}' -f (Get-TextoContagemAnalise -Chaves @($corr | ForEach-Object { $_.Id })), (Get-MaisRecenteAnalise -Itens $corr)) `
                -ProximoPasso 'O hardware corrigiu, mas indica instabilidade (memória, PCIe ou processador): acompanhe; se aumentar, teste a memória e atualize o firmware.'))
        } else { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto ('Nenhum erro de hardware (WHEA) em {0} dias.' -f $dias))) }
    }
    $k = $Bruto.Disco
    if (-not (Test-ParteLidaAnalise $k)) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Erros de disco' -Parte $k)) }
    else {
        $it = @(@($k.Itens) | Where-Object { $_ }); $mod.EventosDisco = $it.Count
        $grave = @($it | Where-Object { ("$($_.Provedor)" -eq 'disk' -and [int]$_.Id -in @(7, 11)) -or ("$($_.Provedor)" -match '^(?i)(stornvme|storahci|iaStor\w*|nvme)$' -and [int]$_.Id -eq 11) }).Count
        $ntfs = @($it | Where-Object { "$($_.Provedor)" -match '(?i)ntfs' }).Count
        if (-not $it.Count) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto ('Nenhum erro de disco ou de sistema de arquivos em {0} dias.' -f $dias))) }
        else {
            [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel $(if ($grave -or $it.Count -ge $L.DiscoFalhaTotal) { 'Falha' } else { 'Atencao' }) -Texto ('{0} evento(s) de erro de disco ou de sistema de arquivos em {1} dias' -f $it.Count, $dias) `
                -Evidencia ('{0} · último em {1}' -f (Get-TextoContagemAnalise -Chaves @($it | ForEach-Object { '{0} {1}' -f $_.Provedor, $_.Id })), (Get-MaisRecenteAnalise -Itens $it)) `
                -ProximoPasso $(if ($ntfs) { 'Faça backup dos dados do usuário, agende a verificação do volume (opção 14) e confira a saúde do disco (opção 7).' } else { 'Faça backup dos dados do usuário e confira a saúde do disco (opção 7, Discos físicos), os cabos e o controlador.' })))
        }
    }
    $t = $Bruto.Limitacao
    if (-not (Test-ParteLidaAnalise $t)) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Limitação do processador' -Parte $t)) }
    else {
        $n = @(@($t.Itens) | Where-Object { $_ }).Count; $mod.Limitacoes = $n
        if ($n -ge $L.LimitacaoAviso) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto ('Processador limitado pelo firmware {0} vez(es) em {1} dias' -f $n, $dias) -Evidencia 'evento 37 (Kernel-Processor-Power)' -ProximoPasso 'Costuma ser temperatura ou energia: limpe a ventilação e confira o carregador ou a fonte e o plano de energia.')) }
        elseif ($n -gt 0) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Info' -Texto ('Processador limitado pelo firmware {0} vez(es) em {1} dias (comum na inicialização)' -f $n, $dias) -Evidencia 'evento 37 (Kernel-Processor-Power)')) }
    }
}

function ConvertTo-AplicativosAnalise {
    <#
      PURA (8.0.0): aplicativos que pararam (1000, Application Error) ou deixaram de responder (1002, Application Hang)
      nos últimos 7 dias, por NOME do executável. O mesmo aplicativo 3+ vezes = aviso (até 3 linhas; o resto em uma linha
      de informação). Fonte de eventos não lida: sem linha aqui (a de estabilidade já diz "não verificado").
    #>
    param($Bruto = $null, $Estado = $null)
    $A = 'Aplicativos'; $L = $Script:LimitesAnalise
    $ach = New-Object System.Collections.ArrayList
    if (-not (Test-FonteLidaAnalise $Bruto $Estado)) { return [pscustomobject]@{ Lidos = $false; Dias = $null; Itens = @(); Achados = @() } }
    $dias = [int]$Bruto.DiasApps; $p = $Bruto.Aplicativos
    if (-not (Test-ParteLidaAnalise $p)) { return [pscustomobject]@{ Lidos = $false; Dias = $dias; Itens = @(); Achados = @(New-AchadoNaoLidoAnalise -Area $A -Nome 'Travamentos de aplicativos' -Parte $p) } }
    $porApp = @{}
    foreach ($x in @(@($p.Itens) | Where-Object { $_ })) {
        $k = if ("$($x.App)") { "$($x.App)" } else { '(nome não informado)' }
        if (-not $porApp.ContainsKey($k)) { $porApp[$k] = New-Object System.Collections.ArrayList }
        [void]$porApp[$k].Add($x)
    }
    $itens = @(@($porApp.Keys) | ForEach-Object {
        $g = @($porApp[$_])
        [pscustomobject]@{ App = $_; Falhas = @($g | Where-Object { [int]$_.Id -eq 1000 }).Count; SemResposta = @($g | Where-Object { [int]$_.Id -eq 1002 }).Count; Total = $g.Count; Ultimo = (Get-MaisRecenteAnalise -Itens $g) } } |
        Sort-Object -Property @{ Expression = 'Total'; Descending = $true }, @{ Expression = 'App' })
    $mostrados = @(@($itens | Where-Object { $_.Total -ge $L.TravamentosAviso }) | Select-Object -First 3)
    foreach ($x in $mostrados) {
        [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto ('{0} parou {1} vez(es) em {2} dias' -f $x.App, $x.Total, $dias) -Evidencia ('{0} falha(s) (evento 1000) · {1} sem resposta (evento 1002) · último em {2}' -f $x.Falhas, $x.SemResposta, $x.Ultimo) `
            -ProximoPasso 'Atualize o aplicativo; se continuar, repare ou reinstale (Configurações > Aplicativos > Aplicativos instalados > Opções avançadas) e confira os suplementos.'))
    }
    $resto = @($itens | Where-Object { $mostrados -notcontains $_ })   # o que não virou linha de aviso (mesmos objetos: comparação por referência)
    if (-not $itens.Count) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto ('Nenhum aplicativo parou em {0} dias.' -f $dias))) }
    elseif ($resto.Count) {
        [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Info' -Texto ('{0} aplicativo(s) {1}parou(aram) em {2} dias' -f $resto.Count, $(if ($mostrados.Count) { 'a mais ' } else { '' }), $dias) `
            -Evidencia ((@($resto | Select-Object -First 4 | ForEach-Object { '{0} ({1})' -f $_.App, $_.Total }) -join ', ') + $(if ($resto.Count -gt 4) { ' e mais {0}' -f ($resto.Count - 4) } else { '' }))))
    }
    return [pscustomobject]@{ Lidos = $true; Dias = $dias; Itens = $itens; Achados = @($ach) }
}

function ConvertTo-InicializacaoAnalise {
    <#
      PURA (8.0.0): tempo de inicialização (evento 100 do Diagnostics-Performance; mediana das até 10 últimas medições) e
      o que atrasou (101 aplicativo, 102 driver, 103 serviço, 106 otimização, 109 dispositivo; o maior atraso de cada
      um, até 3). Mediana >= 120 s = aviso. Sem medição: informação (o Windows só mede reinício completo).
    #>
    param($Bruto = $null, $Estado = $null)
    $A = 'Inicializacao'; $L = $Script:LimitesAnalise
    if (-not (Test-FonteLidaAnalise $Bruto $Estado)) { return [pscustomobject]@{ Lida = $false; MedianaSeg = $null; UltimaSeg = $null; Medicoes = 0; Atrasos = @(); Achados = @() } }
    $p = $Bruto.Inicializacao
    if (-not (Test-ParteLidaAnalise $p)) { return [pscustomobject]@{ Lida = $false; MedianaSeg = $null; UltimaSeg = $null; Medicoes = 0; Atrasos = @(); Achados = @(New-AchadoNaoLidoAnalise -Area $A -Nome 'Tempo de inicialização' -Parte $p) } }
    $it = @(@($p.Itens) | Where-Object { $_ })
    $boots = @($it | Where-Object { [int]$_.Id -eq 100 -and $null -ne $_.DuracaoMs -and [long]$_.DuracaoMs -gt 0 } | Sort-Object -Property DataUtc -Descending | Select-Object -First 10)
    $tipos = @{ 101 = 'aplicativo'; 102 = 'driver'; 103 = 'serviço'; 106 = 'otimização'; 109 = 'dispositivo' }
    $maior = @{}   # por item, o evento de MAIOR atraso
    foreach ($x in @($it | Where-Object { [int]$_.Id -ne 100 -and $_.Item -and $null -ne $_.DuracaoMs })) {
        $k = "$($x.Item)"; if (-not $maior.ContainsKey($k) -or [long]$x.DuracaoMs -gt [long]$maior[$k].DuracaoMs) { $maior[$k] = $x }
    }
    $atrasos = @(@($maior.Keys) | ForEach-Object { $m = $maior[$_]; [pscustomobject]@{ Item = $_; Tipo = $tipos[[int]$m.Id]; Segundos = [Math]::Round([long]$m.DuracaoMs / 1000.0, 1) } } |
        Sort-Object -Property @{ Expression = 'Segundos'; Descending = $true }, @{ Expression = 'Item' } | Select-Object -First 3)
    $txtAtrasos = (@($atrasos | ForEach-Object { '{0} ({1}, {2} s)' -f $_.Item, $_.Tipo, $_.Segundos }) -join ', ')
    if (-not $boots.Count) {
        return [pscustomobject]@{ Lida = $true; MedianaSeg = $null; UltimaSeg = $null; Medicoes = 0; Atrasos = $atrasos
            Achados = @(New-AchadoAnalise -Area $A -Nivel 'Info' -Texto ('Nenhuma medição de inicialização em {0} dias (o Windows mede no reinício completo).' -f [int]$Bruto.Dias)) }
    }
    $v = @($boots | ForEach-Object { [double]$_.DuracaoMs / 1000.0 } | Sort-Object); $n = $v.Count
    $med = if ($n % 2) { $v[[int][Math]::Floor($n / 2)] } else { ($v[[int]($n / 2) - 1] + $v[[int]($n / 2)]) / 2.0 }
    $med = [Math]::Round($med); $ult = [Math]::Round([double]$boots[0].DuracaoMs / 1000.0)
    $ach = if ($med -ge $L.InicializacaoAvisoSeg) {
        New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto ('Inicialização lenta: mediana de {0} s nas últimas {1} medição(ões)' -f $med, $n) -Evidencia ('última: {0} s{1}' -f $ult, $(if ($txtAtrasos) { ' · atrasaram: ' + $txtAtrasos } else { '' })) `
            -ProximoPasso 'Veja os itens de inicialização (opção 18) e desative no Gerenciador de Tarefas (aba Inicializar) o que não for necessário; Windows em HDD também atrasa (área Energia e disco).'
    } else {
        New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto ('Inicialização em {0} s (mediana de {1} medição(ões))' -f $med, $n) -Evidencia ('última: {0} s{1}' -f $ult, $(if ($txtAtrasos) { ' · atrasaram: ' + $txtAtrasos } else { '' }))
    }
    return [pscustomobject]@{ Lida = $true; MedianaSeg = $med; UltimaSeg = $ult; Medicoes = $n; Atrasos = $atrasos; Achados = @($ach) }
}

function ConvertTo-DesempenhoAnalise {
    <#
      PURA (8.0.0): amostra de 5 s — processador (média; a 1ª amostra fica de fora com 3 ou mais, pois o contador
      formatado começa em zero), memória em uso, disco ocupado e fila, e os 5 processos de maior uso (só o nome).
      Limites em $Script:LimitesAnalise; cada medida sem leitura = [SEM DADO] dela.
    #>
    param($Bruto = $null, $Estado = $null)
    $A = 'Desempenho'; $L = $Script:LimitesAnalise
    $vazio = [ordered]@{ Lido = $false; CpuPct = $null; MemoriaPct = $null; MemoriaTotalBytes = $null; DiscoPct = $null; FilaDisco = $null; TopCpu = @(); TopMemoria = @() }
    if (-not (Test-FonteLidaAnalise $Bruto $Estado)) { $vazio.Achados = @(New-AchadoFonteNaoLidaAnalise -Area $A -Nome 'Desempenho (amostra de 5 s)' -Estado $Estado); return [pscustomobject]$vazio }
    $am = @(@($Bruto.Amostras) | Where-Object { $_ }); $uso = if ($am.Count -ge 3) { @($am | Select-Object -Skip 1) } else { $am }
    $media = { param([string]$Campo) $v = @($uso | Where-Object { $null -ne $_.$Campo } | ForEach-Object { [double]$_.$Campo }); if ($v.Count) { return [Math]::Round(($v | Measure-Object -Average).Average, 1) }; return $null }
    $cpu = & $media 'Cpu'; $disco = & $media 'DiscoPct'; $fila = & $media 'FilaDisco'
    $erros = @(@($Bruto.Erros) | Where-Object { "$_" })
    $erroDe = { param([string]$Prefixo) $e = @($erros | Where-Object { "$_" -like "${Prefixo}:*" } | Select-Object -First 1); if ($e.Count) { return [pscustomobject]@{ Lido = $false; Erro = ("$($e[0])" -replace ('^' + [regex]::Escape($Prefixo) + ':\s*'), '') } }; return [pscustomobject]@{ Lido = $false; Erro = 'sem resposta' } }
    $tot = if ($null -ne $Bruto.MemoriaTotalKB -and [long]$Bruto.MemoriaTotalKB -gt 0) { [long]$Bruto.MemoriaTotalKB * 1024 } else { $null }
    $memPct = if ($tot -and $null -ne $Bruto.MemoriaLivreKB) { [Math]::Round((1 - ([double]$Bruto.MemoriaLivreKB * 1024 / $tot)) * 100) } else { $null }
    $topCpu = @(@($Bruto.TopCpu) | Where-Object { $_ }); $topMem = @(@($Bruto.TopMemoria) | Where-Object { $_ })
    $txtCpu = (@($topCpu | Select-Object -First 3 | ForEach-Object { '{0} ({1}%)' -f $_.Nome, $_.Pct }) -join ', ')
    $txtMem = (@($topMem | Select-Object -First 3 | ForEach-Object { '{0} ({1})' -f $_.Nome, (Format-Bytes $_.Bytes) }) -join ', ')
    $ach = New-Object System.Collections.ArrayList
    if ($null -eq $cpu) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Processador' -Parte (& $erroDe 'processador'))) }
    elseif ($cpu -ge $L.CpuAvisoPct) {
        [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto ('Processador em {0}% na amostra de 5 s' -f $cpu) -Evidencia $(if ($txtCpu) { 'maiores: ' + $txtCpu } else { '' }) `
            -ProximoPasso 'Confira no Gerenciador de Tarefas se continua alto: processo do Windows (antivírus, Windows Update) costuma passar; aplicativo que não para, feche, atualize ou reinstale.'))
    } else { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto ('Processador em {0}% na amostra de 5 s' -f $cpu) -Evidencia $(if ($txtCpu) { 'maiores: ' + $txtCpu } else { '' }))) }
    if ($null -eq $memPct) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Memória' -Parte (& $erroDe 'memória'))) }
    else {
        $niv = if ($memPct -ge $L.MemoriaFalhaPct) { 'Falha' } elseif ($memPct -ge $L.MemoriaAvisoPct) { 'Atencao' } else { 'Conforme' }
        [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel $niv -Texto ('Memória em uso: {0}% de {1}' -f $memPct, (Format-Bytes $tot)) -Evidencia $(if ($txtMem) { 'maiores: ' + $txtMem } else { '' }) `
            -ProximoPasso $(if ($niv -ne 'Conforme') { 'Feche os programas que mais usam memória; com uso alto frequente, avalie aumentar a memória.' } else { '' })))
        if ($tot -lt ([double]$L.MemoriaMinimaGB * 1GB * 0.95)) {
            [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto ('Memória utilizável abaixo de {0} GB ({1})' -f $L.MemoriaMinimaGB, (Format-Bytes $tot)) -ProximoPasso 'Com Windows 10/11, navegador e Office, 8 GB evitam lentidão: avalie aumentar a memória.'))
        }
    }
    if ($null -eq $disco) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Disco (atividade)' -Parte (& $erroDe 'disco'))) }
    elseif ($disco -ge $L.DiscoOcupadoAvisoPct) {
        [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto ('Disco ocupado {0}% do tempo na amostra de 5 s' -f $disco) -Evidencia ('fila média: {0}' -f $fila) `
            -ProximoPasso 'Disco saturado deixa tudo lento: veja no Gerenciador de Tarefas (coluna Disco) quem lê ou grava; em HDD, a troca por SSD é a melhoria mais efetiva.'))
    } else { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto ('Disco ocupado {0}% do tempo na amostra de 5 s' -f $disco) -Evidencia $(if ($null -ne $fila) { 'fila média: {0}' -f $fila } else { '' }))) }
    return [pscustomobject]@{ Lido = $true; CpuPct = $cpu; MemoriaPct = $memPct; MemoriaTotalBytes = $tot; DiscoPct = $disco; FilaDisco = $fila; TopCpu = $topCpu; TopMemoria = $topMem; Achados = @($ach) }
}

function ConvertFrom-EstadoProdutoSeguranca {
    <#
      PURA (8.0.0): productState da Central de Segurança (SecurityCenter2) -> {Ativo, Atualizado}. Byte do meio = motor
      (bit 0x10 = ligado); byte baixo = assinaturas (0x00 = atualizadas, 0x10 = desatualizadas). Vale para antivírus e
      firewall de terceiros. Valor ausente = $null nos dois.
    #>
    param($Estado)
    if ($null -eq $Estado -or "$Estado" -notmatch '^\d+$') { return [pscustomobject]@{ Ativo = $null; Atualizado = $null } }
    $v = [long]$Estado
    return [pscustomobject]@{ Ativo = ((($v -shr 8) -band 0xFF) -band 0x10) -eq 0x10; Atualizado = (($v -band 0xFF) -eq 0) }
}

function ConvertTo-ProtecaoAnalise {
    <#
      PURA (8.0.0): antivírus registrados na Central de Segurança (nenhum ativo = falha; desatualizado ou dois ativos =
      aviso; sem Central, como no Windows Server = informação), Microsoft Defender (tempo real desligado = falha; modo
      passivo = informação; assinaturas com 3+ dias = aviso, 7+ = falha), perfis do firewall do Windows (desligado sem
      outro firewall ativo = aviso; todos desligados = falha) e UAC (EnableLUA=0 = falha; elevação sem aviso = aviso).
      O Defender fica em Add-DefenderAnalise.
    #>
    param($Bruto = $null, $Estado = $null)
    $A = 'Protecao'
    $ach = New-Object System.Collections.ArrayList
    if (-not (Test-FonteLidaAnalise $Bruto $Estado)) {
        return [pscustomobject]@{ Lida = $false; Antivirus = @(); Defender = $null; FirewallDesligado = @(); Uac = $null
            Achados = @(New-AchadoFonteNaoLidaAnalise -Area $A -Nome 'Proteção (antivírus, firewall e UAC)' -Estado $Estado) }
    }
    $av = $Bruto.Antivirus; $prods = @()
    if (-not (Test-ParteLidaAnalise $av)) {
        if ("$($av.Erro)" -match '(?i)namespace|0x8004100e') { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Info' -Texto 'Central de Segurança do Windows indisponível (o Windows Server não tem): o antivírus é lido pelo Microsoft Defender.')) }
        else { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Antivírus (Central de Segurança)' -Parte $av)) }
    } else {
        $prods = @(@($av.Itens) | Where-Object { $_ } | ForEach-Object { $s = ConvertFrom-EstadoProdutoSeguranca $_.Estado; [pscustomobject]@{ Nome = "$($_.Nome)"; Ativo = $s.Ativo; Atualizado = $s.Atualizado } })
        $ativos = @($prods | Where-Object { $_.Ativo -eq $true })
        $lista = (@($prods | ForEach-Object { '{0} ({1}{2})' -f $_.Nome, $(if ($_.Ativo) { 'ativo' } else { 'desligado' }), $(if ($_.Ativo -and $_.Atualizado -eq $false) { ', desatualizado' } else { '' }) }) -join ', ')
        if (-not $ativos.Count) {
            [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Falha' -Texto 'Nenhum antivírus ativo na Central de Segurança' -Evidencia $(if ($lista) { 'registrados: ' + $lista } else { 'nenhum produto registrado' }) `
                -ProximoPasso 'Ligue a proteção em Segurança do Windows > Proteção contra vírus e ameaças ou reative o antivírus da empresa.'))
        } elseif (@($ativos | Where-Object { $_.Atualizado -eq $false }).Count) {
            [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto ('Antivírus com assinaturas desatualizadas: {0}' -f (@($ativos | Where-Object { $_.Atualizado -eq $false } | ForEach-Object { $_.Nome }) -join ', ')) -Evidencia ('registrados: ' + $lista) `
                -ProximoPasso 'Atualize as definições do antivírus (Segurança do Windows > Atualizações de proteção ou o console do antivírus da empresa).'))
        } elseif ($ativos.Count -gt 1) {
            [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto ('Mais de um antivírus ativo: {0}' -f (@($ativos | ForEach-Object { $_.Nome }) -join ', ')) -Evidencia ('registrados: ' + $lista) `
                -ProximoPasso 'Dois antivírus em tempo real deixam a máquina lenta e podem conflitar: mantenha só o padrão da empresa.'))
        } else { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto ('Antivírus ativo e atualizado: {0}' -f $ativos[0].Nome) -Evidencia ('registrados: ' + $lista))) }
    }
    $df = $Bruto.Defender; $outroAtivo = [bool](@($prods | Where-Object { $_.Ativo -eq $true -and "$($_.Nome)" -notmatch '(?i)defender' }).Count)
    Add-DefenderAnalise -Defender $df -OutroAtivo $outroAtivo -Achados $ach
    $fw = $Bruto.Firewall; $desl = @()
    if (-not (Test-ParteLidaAnalise $fw)) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Firewall do Windows' -Parte $fw)) }
    else {
        $rot = @{ Domain = 'Domínio'; Private = 'Particular'; Public = 'Público' }
        $perfis = @(@($fw.Perfis) | Where-Object { $_ }); $desl = @($perfis | Where-Object { $_.Ativo -ne $true } | ForEach-Object { if ($rot.ContainsKey("$($_.Nome)")) { $rot["$($_.Nome)"] } else { "$($_.Nome)" } })
        $ft = $Bruto.FirewallTerceiros
        $terceiros = @(if (Test-ParteLidaAnalise $ft) { @($ft.Itens) | Where-Object { $_ -and (ConvertFrom-EstadoProdutoSeguranca $_.Estado).Ativo -eq $true } | ForEach-Object { "$($_.Nome)" } })
        if (-not $desl.Count) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto 'Firewall do Windows ligado em todos os perfis')) }
        elseif ($terceiros.Count) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Info' -Texto ('Firewall do Windows desligado no perfil {0}, com outro firewall ativo: {1}' -f ($desl -join ', '), ($terceiros -join ', ')))) }
        else {
            [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel $(if ($desl.Count -ge $perfis.Count) { 'Falha' } else { 'Atencao' }) -Texto ('Firewall do Windows desligado no perfil {0}' -f ($desl -join ', ')) `
                -ProximoPasso 'Ligue em Segurança do Windows > Firewall e proteção de rede (ou confira a política da empresa).'))
        }
    }
    $u = $Bruto.Uac
    if (-not (Test-ParteLidaAnalise $u)) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Controle de Conta de Usuário (UAC)' -Parte $u)) }
    elseif ($u.EnableLUA -eq 0) {
        [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Falha' -Texto 'Controle de Conta de Usuário (UAC) desligado' -Evidencia 'EnableLUA=0' `
            -ProximoPasso 'Religue o UAC pela política da empresa ou em Contas de Usuário (exige reinício): sem ele, todo programa roda com privilégio total.'))
    } elseif ($u.ConsentPromptBehaviorAdmin -eq 0) {
        [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto 'Administradores elevam sem aviso do UAC' -Evidencia 'ConsentPromptBehaviorAdmin=0' -ProximoPasso 'Volte o UAC ao padrão (notificar quando aplicativos tentarem fazer alterações).'))
    } else { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto 'Controle de Conta de Usuário (UAC) ligado')) }
    return [pscustomobject]@{ Lida = $true; Antivirus = $prods; Defender = $df; FirewallDesligado = $desl; Uac = $u; Achados = @($ach) }
}

function Add-DefenderAnalise {
    <#
      PURA (8.0.0, extraída de ConvertTo-ProtecaoAnalise): o Microsoft Defender — sem resposta (informação quando há outro
      antivírus ativo, -OutroAtivo; senão [SEM DADO]), modo passivo (informação), tempo real desligado (falha) e
      assinaturas com 3+ dias (aviso) ou 7+ (falha). Defender indisponível não gera linha. Acrescenta os achados em
      -Achados; não devolve nada.
    #>
    param($Defender, [bool]$OutroAtivo, [System.Collections.ArrayList]$Achados)
    $A = 'Protecao'; $L = $Script:LimitesAnalise; $df = $Defender; $ach = $Achados
    if ($df -and $df.Disponivel -eq $true) {
        if (-not (Test-ParteLidaAnalise $df)) {
            if ($outroAtivo) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Info' -Texto 'Microsoft Defender não respondeu (comum com outro antivírus ativo).')) }
            else { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Microsoft Defender' -Parte $df)) }
        } elseif ("$($df.Modo)" -match '(?i)passive|passivo') { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Info' -Texto 'Microsoft Defender em modo passivo (outro antivírus é o principal).' -Evidencia ('modo: {0}' -f $df.Modo))) }
        elseif ($df.Antivirus -eq $true) {
            if ($df.TempoReal -eq $false) {
                [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Falha' -Texto 'Proteção em tempo real do Microsoft Defender desligada' -Evidencia ('modo: {0}' -f $df.Modo) `
                    -ProximoPasso 'Ligue em Segurança do Windows > Proteção contra vírus e ameaças > Gerenciar configurações (ou confira a política da empresa).'))
            }
            $idade = $df.IdadeAssinaturaDias
            if ($null -ne $idade -and [int]$idade -ge $L.AssinaturaAvisoDias) {
                [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel $(if ([int]$idade -ge $L.AssinaturaFalhaDias) { 'Falha' } else { 'Atencao' }) -Texto ('Assinaturas do Microsoft Defender com {0} dia(s)' -f $idade) `
                    -ProximoPasso 'Atualize as definições (Segurança do Windows > Atualizações de proteção) e confira se o Windows Update ou o WSUS entrega as assinaturas.'))
            }
        }
    }
}

function ConvertTo-EnergiaAnalise {
    <#
      PURA (8.0.0): plano de energia (Economia de energia fora da bateria = aviso de lentidão), bateria descarregando
      com menos de 20% (aviso antes de manutenção longa) e o tipo do disco do sistema (HDD = aviso de lentidão; SSD = ok;
      não informado = informação, comum em máquina virtual).
    #>
    param($Bruto = $null, $Estado = $null)
    $A = 'Energia'; $L = $Script:LimitesAnalise
    $ach = New-Object System.Collections.ArrayList
    if (-not (Test-FonteLidaAnalise $Bruto $Estado)) {
        return [pscustomobject]@{ Lida = $false; Plano = $null; Bateria = $null; DiscoSistema = $null
            Achados = @(New-AchadoFonteNaoLidaAnalise -Area $A -Nome 'Energia e disco do sistema' -Estado $Estado) }
    }
    $conhecidos = @{ '381b4222-f694-41f0-9685-ff5bb260df2e' = 'Equilibrado'; '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' = 'Alto desempenho'; 'a1841308-3541-4fab-bc81-f71556f20b4a' = 'Economia de energia'; 'e9a42b02-d5df-448d-aa00-03f14749eb61' = 'Desempenho máximo' }
    $p = $Bruto.Plano; $b = $Bruto.Bateria; $d = $Bruto.DiscoSistema
    $naBateria = [bool]((Test-ParteLidaAnalise $b) -and $b.Presente -eq $true -and $b.Descarregando -eq $true)
    $nomePlano = $null
    if (-not (Test-ParteLidaAnalise $p)) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Plano de energia' -Parte $p)) }
    else {
        $g = "$($p.Guid)"; $nomePlano = if ("$($p.Nome)") { "$($p.Nome)" } elseif ($conhecidos.ContainsKey($g)) { $conhecidos[$g] } else { 'personalizado' }
        if ($g -eq 'a1841308-3541-4fab-bc81-f71556f20b4a' -and -not $naBateria) {
            [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto ('Plano de energia "{0}": o processador fica limitado' -f $nomePlano) -Evidencia ('GUID {0}' -f $g) -ProximoPasso 'Se a máquina está lenta, use o plano Equilibrado (Painel de Controle > Opções de Energia).'))
        } else { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel $(if ($g -eq 'a1841308-3541-4fab-bc81-f71556f20b4a') { 'Info' } else { 'Conforme' }) -Texto ('Plano de energia: {0}{1}' -f $nomePlano, $(if ($naBateria) { ' (na bateria)' } else { '' })))) }
    }
    if (-not (Test-ParteLidaAnalise $b)) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Bateria' -Parte $b)) }
    elseif ($naBateria -and $null -ne $b.CargaPct -and [int]$b.CargaPct -lt $L.BateriaAvisoPct) {
        [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto ('Na bateria com {0}% de carga' -f $b.CargaPct) -ProximoPasso 'Conecte o carregador antes de uma manutenção longa (opções 2 e 11).'))
    } elseif ($naBateria) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Info' -Texto ('Na bateria ({0}% de carga)' -f $(if ($null -ne $b.CargaPct) { $b.CargaPct } else { 'carga não informada' })))) }
    if (-not (Test-ParteLidaAnalise $d)) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Disco do sistema' -Parte $d)) }
    else {
        switch -Regex ("$($d.Midia)") {
            '^HDD$' { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto 'Windows em disco rotacional (HDD)' -Evidencia ('barramento {0}' -f $d.Barramento) -ProximoPasso 'HDD deixa a inicialização, as atualizações e os programas lentos: a troca por SSD é a melhoria mais efetiva.')) }
            '^(SSD|SCM)$' { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto ('Windows em {0} ({1})' -f $d.Midia, $d.Barramento))) }
            default { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Info' -Texto ('Tipo do disco do sistema não informado ({0}; comum em máquina virtual ou controlador RAID)' -f $(if ("$($d.Midia)") { $d.Midia } else { 'vazio' })))) }
        }
    }
    return [pscustomobject]@{ Lida = $true; Plano = $nomePlano; Bateria = $(if (Test-ParteLidaAnalise $b) { [pscustomobject]@{ Presente = $b.Presente; Descarregando = $b.Descarregando; CargaPct = $b.CargaPct } } else { $null })
                              DiscoSistema = $(if (Test-ParteLidaAnalise $d) { [pscustomobject]@{ Midia = $d.Midia; Barramento = $d.Barramento } } else { $null }); Achados = @($ach) }
}

function ConvertTo-PerifericosAnalise {
    <#
      PURA (8.0.0): serviços de áudio (Audiosrv e AudioEndpointBuilder parados ou desativados = falha), dispositivos de
      som e câmera com erro no Gerenciador de Dispositivos (desativado = aviso; outros códigos = falha; desconectado,
      código 45, fica de fora), bloqueio de câmera e microfone por política, pelo computador ou pelo usuário (aviso) e
      quem está usando câmera ou microfone agora (informação: outro aplicativo segurando a câmera é causa comum). Câmera e
      microfone (bloqueio e uso) ficam em Add-PrivacidadeAnalise.
    #>
    param($Bruto = $null, $Estado = $null)
    $A = 'Perifericos'
    $ach = New-Object System.Collections.ArrayList
    if (-not (Test-FonteLidaAnalise $Bruto $Estado)) {
        return [pscustomobject]@{ Lidos = $false; Audio = $null; Cameras = $null; ComErro = @(); EmUso = $null
            Achados = @(New-AchadoFonteNaoLidaAnalise -Area $A -Nome 'Áudio, câmera e microfone' -Estado $Estado) }
    }
    $sv = $Bruto.Servicos; $rotSv = @{ Audiosrv = 'Áudio do Windows (Audiosrv)'; AudioEndpointBuilder = 'Construtor de Pontos de Extremidade de Áudio (AudioEndpointBuilder)' }
    $okSv = 0
    foreach ($n in @('Audiosrv', 'AudioEndpointBuilder')) {
        $s = @(@($sv.Itens) | Where-Object { $_ -and "$($_.Nome)" -eq $n } | Select-Object -First 1)
        if (-not $s.Count) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome ('Serviço {0}' -f $rotSv[$n]) -Parte ([pscustomobject]@{ Lido = $false; Erro = $(if ($sv -and $sv.Erro) { $sv.Erro } else { 'sem resposta' }) }))) }
        elseif ("$($s[0].Inicio)" -eq 'Disabled') { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Falha' -Texto ('Serviço {0} desativado' -f $rotSv[$n]) -ProximoPasso 'Volte o tipo de inicialização para Automático em services.msc e inicie o serviço (a ferramenta não altera serviços).')) }
        elseif ("$($s[0].Status)" -ne 'Running') { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Falha' -Texto ('Serviço {0} parado' -f $rotSv[$n]) -Evidencia ('inicialização: {0}' -f $s[0].Inicio) -ProximoPasso 'Inicie o serviço em services.msc; se parar de novo, reinstale o driver de áudio.')) }
        else { $okSv++ }
    }
    if ($okSv -eq 2) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto 'Serviços de áudio em execução')) }
    $ds = $Bruto.Dispositivos; $audio = $null; $cams = $null; $comErro = @()
    if (-not (Test-ParteLidaAnalise $ds)) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Dispositivos de som e câmera' -Parte $ds)) }
    else {
        $it = @(@($ds.Itens) | Where-Object { $_ -and [int]$_.Codigo -ne 45 })
        $audio = @($it | Where-Object { "$($_.Classe)" -in @('AudioEndpoint', 'MEDIA') }).Count; $cams = @($it | Where-Object { "$($_.Classe)" -in @('Camera', 'Image') }).Count
        $comErro = @($it | Where-Object { [int]$_.Codigo -ne 0 })
        foreach ($x in @($comErro | Select-Object -First 6)) {
            $c = [int]$x.Codigo
            # a DESCRIÇÃO do código (Get-DescricaoCodigoDispositivo devolve {Descricao, ProximoPasso, Nivel}; o objeto inteiro
            # no texto saía "@{Descricao=...}")
            [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel $(if ($c -eq 22) { 'Atencao' } else { 'Falha' }) -Texto ('{0}: {1}' -f $x.Nome, (Get-DescricaoCodigoDispositivo $c).Descricao) -Evidencia ('classe {0}, código {1}' -f $x.Classe, $c) `
                -ProximoPasso $(switch ($c) { 22 { 'Ative no Gerenciador de Dispositivos (devmgmt.msc).' } 28 { 'Instale o driver do fabricante.' } default { 'Atualize ou reinstale o driver pelo Gerenciador de Dispositivos (devmgmt.msc).' } })))
        }
        if ($comErro.Count -gt 6) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Info' -Texto ('e mais {0} dispositivo(s) de som ou câmera com erro (a opção 7 lista todos)' -f ($comErro.Count - 6)))) }
        $okAudio = $audio - @($comErro | Where-Object { "$($_.Classe)" -in @('AudioEndpoint', 'MEDIA') }).Count; $okCam = $cams - @($comErro | Where-Object { "$($_.Classe)" -in @('Camera', 'Image') }).Count
        if (-not $audio) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Info' -Texto 'Nenhum dispositivo de áudio encontrado (comum em servidor e máquina virtual)')) }
        elseif ($okAudio -gt 0) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto ('{0} dispositivo(s) de áudio sem erro' -f $okAudio))) }
        if (-not $cams) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Info' -Texto 'Nenhuma câmera encontrada')) }
        elseif ($okCam -gt 0) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto ('{0} câmera(s) sem erro' -f $okCam))) }
    }
    $emUso = Add-PrivacidadeAnalise -Privacidade $Bruto.Privacidade -Achados $ach
    return [pscustomobject]@{ Lidos = $true; Audio = $audio; Cameras = $cams; ComErro = @($comErro | ForEach-Object { [pscustomobject]@{ Nome = $_.Nome; Classe = $_.Classe; Codigo = $_.Codigo } }); EmUso = $emUso; Achados = @($ach) }
}

function Add-PrivacidadeAnalise {
    <#
      PURA (8.0.0, extraída de ConvertTo-PerifericosAnalise): bloqueio de câmera e microfone por política (LetAppsAccess*=2),
      pelo computador ou pelo usuário (aviso) e quem está usando câmera ou microfone agora (informação: outro aplicativo
      segurando a câmera é causa comum). Acrescenta os achados em -Achados e devolve {Camera, Microfone} em uso — $null
      quando a privacidade não foi lida, com a linha "não verificado" (como os serviços e os dispositivos; antes, nenhuma
      linha: a área parecia toda verificada).
    #>
    param($Privacidade, [System.Collections.ArrayList]$Achados)
    $A = 'Perifericos'; $pv = $Privacidade; $ach = $Achados; $emUso = $null
    if (Test-ParteLidaAnalise $pv) {
        $quem = if ($pv.UsuarioDaSessao -eq $true) { 'para o usuário da sessão' } else { 'para a conta que executa a ferramenta' }
        $bloqueios = 0
        # [chave no modelo, "acesso <artigo> <nome>", valor da política, rótulo, particípio]
        foreach ($r in @(@('Camera', 'à câmera', 'LetAppsAccessCamera', 'Câmera', 'bloqueada'), @('Microfone', 'ao microfone', 'LetAppsAccessMicrophone', 'Microfone', 'bloqueado'))) {
            $pol = $pv."Politica$($r[0])"; $maq = "$($pv."Maquina$($r[0])")"; $usu = "$($pv."Usuario$($r[0])")"
            if ("$pol" -eq '2') { $bloqueios++; [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto ('{0} {1} por política da empresa' -f $r[3], $r[4]) -Evidencia ('{0}=2' -f $r[2]) -ProximoPasso 'Política de grupo ou Intune: só a TI libera.')) }
            elseif ($maq -eq 'Deny') { $bloqueios++; [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto ('Acesso {0} desligado para este computador' -f $r[1]) -ProximoPasso ('Configurações > Privacidade e segurança > {0} > ligar o acesso.' -f $r[3]))) }
            elseif ($usu -eq 'Deny') { $bloqueios++; [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Atencao' -Texto ('Acesso {0} desligado {1}' -f $r[1], $quem) -ProximoPasso ('Na conta do usuário: Configurações > Privacidade e segurança > {0}.' -f $r[3]))) }
        }
        if (-not $bloqueios) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Conforme' -Texto ('Câmera e microfone permitidos (política, computador e {0})' -f ($quem -replace '^para ', '')))) }
        $emUso = [pscustomobject]@{ Camera = @(@($pv.CameraEmUso) | Where-Object { "$_" }); Microfone = @(@($pv.MicrofoneEmUso) | Where-Object { "$_" }) }
        if ($emUso.Camera.Count) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Info' -Texto ('Câmera em uso agora por: {0}' -f ($emUso.Camera -join ', ')) -ProximoPasso 'Se outro aplicativo não abre a câmera, feche este primeiro.')) }
        if ($emUso.Microfone.Count) { [void]$ach.Add((New-AchadoAnalise -Area $A -Nivel 'Info' -Texto ('Microfone em uso agora por: {0}' -f ($emUso.Microfone -join ', ')))) }
    } else { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area $A -Nome 'Privacidade de câmera e microfone' -Parte $pv)) }
    return $emUso
}
