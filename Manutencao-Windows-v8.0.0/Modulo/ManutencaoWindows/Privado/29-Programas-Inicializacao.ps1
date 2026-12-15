# Manutenção Windows Unificada — módulo ManutencaoWindows
# 29-Programas-Inicializacao
# 8.0.0 — novo: a opção 18 (Programas e inicialização), SOMENTE LEITURA — programas instalados (máquina 64 e 32 bits
# e usuários com sessão carregada) e itens de inicialização (Run, RunOnce e pastas Inicializar) com o estado do
# StartupApproved e a classificação "manter / pode desativar / avaliar". Exporta dois CSV para a pasta de logs
# (";", UTF-8 com BOM, célula iniciada por = + - @ neutralizada). Ideias do StationCare Enterprise, sem código
# copiado. Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

# =============================================================================
#  SEÇÃO 29 — PROGRAMAS E INICIALIZAÇÃO (8.0.0)
#    LEITURA .... Read-ProgramasInstalados e Read-ItensInicializacao: Registro e pastas, só leitura. Nada é
#                 desinstalado, desativado nem aberto; a hive de usuário que não está carregada NÃO é carregada.
#    DECISÕES ... puras: programa de uma linha de comando, data de instalação, classificação e o modelo.
#    CSV ........ ConvertTo-LinhasCsv (pura) e Save-CsvAnalista (grava .tmp e move; a retenção do log remove os
#                 antigos, como os relatórios).
#  Privacidade: da linha de comando de um item de inicialização só fica o NOME do executável (o caminho pode ter
#  o nome do usuário); o SID da sessão só é usado para abrir a hive dela e não é guardado.
# =============================================================================

$Script:LimitesProgramas = [pscustomobject]@{
    ItensAtivosAviso = 15   # itens ativos na inicialização a partir dos quais a tela avisa (logon lento)
    Recentes         = 15   # programas instalados mais recentes na tela e no relatório (o CSV tem todos)
}

# Classificação dos itens de inicialização: a PRIMEIRA regra que casa com "<nome> <programa>" vale; sem regra =
# "avaliar". Só nomes conhecidos; na dúvida, avaliar (nunca "pode desativar" por palpite). Nome curto que aparece
# dentro de outras palavras vai com limite de palavra (\b): "teams" não pega "TeamSpeak"; "eadm" não pega "LeadManager".
$Script:RegrasInicializacao = @(
    [pscustomobject]@{ Classe = 'manter'; Motivo = 'segurança do Windows'; Padrao = '(?i)securityhealth|windows ?defender|msascui' }
    [pscustomobject]@{ Classe = 'manter'; Motivo = 'antivírus ou proteção da empresa'; Padrao = '(?i)\bavast|\bavg|kaspersky|\bavp\.exe|\beset|\begui\.exe|sophos|mcafee|norton|bitdefender|trend ?micro|crowdstrike|sentinel|cylance|symantec|webroot|malwarebytes|cortex|carbon ?black|cisco ?secure' }
    [pscustomobject]@{ Classe = 'manter'; Motivo = 'agente de gerenciamento da TI'; Padrao = '(?i)intune|\bccm|qualys|tanium|rapid7|lansweeper|ninjarmm|datto|kaseya|connectwise|atera|n-able|syncro|manageengine|desktop ?central|glpi|ocs ?inventory' }
    [pscustomobject]@{ Classe = 'manter'; Motivo = 'VPN ou acesso corporativo'; Padrao = '(?i)anyconnect|vpnui|globalprotect|pangpa|forticlient|fortitray|openvpn|wireguard|zscaler|netskope|citrix' }
    [pscustomobject]@{ Classe = 'manter'; Motivo = 'driver de áudio, vídeo ou touchpad do fabricante'; Padrao = '(?i)realtek|rtkaud|ravcpl|\bwaves|maxxaudio|dolby|nahimic|igfx|intel.*graphics|nvcontainer|nvidia|\bamd|radeon|synaptics|syntp|etdctrl|\balps|conexant|smartaudio|sound ?blaster' }
    [pscustomobject]@{ Classe = 'manter'; Motivo = 'Microsoft 365 da empresa (sincronização e comunicação)'; Padrao = '(?i)onedrive|\bteams\b|ms-?teams|outlook' }
    [pscustomobject]@{ Classe = 'pode desativar'; Motivo = 'jogos, música ou vídeo: abre quando o usuário quiser'; Padrao = '(?i)spotify|discord|\bsteam|epicgames|epic ?games|\borigin\b|\beadm\b|\bea ?desktop|battle\.net|ubisoft|uplay|gog ?galaxy|\briot\b|xbox|gamebar|itunes|ituneshelper|deezer' }
    [pscustomobject]@{ Classe = 'pode desativar'; Motivo = 'cliente de torrent'; Padrao = '(?i)utorrent|bittorrent|qbittorrent|vuze' }
    [pscustomobject]@{ Classe = 'pode desativar'; Motivo = 'comunicador pessoal: abre quando o usuário precisar'; Padrao = '(?i)\bskype|whatsapp|telegram|messenger' }
    [pscustomobject]@{ Classe = 'pode desativar'; Motivo = 'navegador pré-carregado: desativar não afeta o uso'; Padrao = '(?i)microsoftedgeautolaunch|opera ?browser ?assistant|browser_assistant' }
    [pscustomobject]@{ Classe = 'pode desativar'; Motivo = 'utilitário de limpeza de terceiros'; Padrao = '(?i)ccleaner|advanced ?systemcare|driver ?booster|iobit' }
)

function Read-ProgramasInstalados {
    <#
      EFEITO (somente leitura; 8.0.0): programas instalados pelo Uninstall do Registro — máquina 64 bits e 32 bits
      (só em Windows de 64 bits; em 32 bits, uma vista só) e cada usuário com a hive CARREGADA (HKEY_USERS; a que não
      está carregada não é aberta). Fica de fora: chave sem nome, componente do sistema (SystemComponent=1) e
      atualização (ParentKeyName ou ReleaseType de atualização). Devolve {Lido, Erros, Itens, UsuariosLidos}; cada
      item {Nome, Versao, Editor, InstaladoEm (texto do Registro), TamanhoKB, Escopo}. Sem identificadores: o escopo do
      usuário é "Usuário" (sem SID nem nome).
    #>
    $itens = New-Object System.Collections.ArrayList; $erros = New-Object System.Collections.ArrayList
    $lerChave = { param($Raiz, [string]$Caminho, [string]$Escopo)
        $k = $null
        try {
            $k = $Raiz.OpenSubKey($Caminho)
            if (-not $k) { return }
            foreach ($n in $k.GetSubKeyNames()) {
                $s = $null
                try {
                    $s = $k.OpenSubKey($n)
                    if (-not $s) { continue }
                    $nome = "$($s.GetValue('DisplayName'))".Trim()
                    if (-not $nome -or "$($s.GetValue('SystemComponent'))" -eq '1') { continue }
                    if ("$($s.GetValue('ParentKeyName'))" -or "$($s.GetValue('ReleaseType'))" -match '(?i)update|hotfix') { continue }
                    $tam = $s.GetValue('EstimatedSize')
                    [void]$itens.Add([pscustomobject]@{ Nome = $nome; Versao = "$($s.GetValue('DisplayVersion'))".Trim(); Editor = "$($s.GetValue('Publisher'))".Trim()
                        InstaladoEm = "$($s.GetValue('InstallDate'))".Trim(); TamanhoKB = $(if ($tam -is [int] -and $tam -gt 0) { [long]$tam } else { $null }); Escopo = $Escopo })
                } catch { [void]$erros.Add(('{0}: {1}' -f $Escopo, $_.Exception.Message)) }
                finally { if ($s) { $s.Close() } }
            }
        } catch { [void]$erros.Add(('{0}: {1}' -f $Escopo, $_.Exception.Message)) }
        finally { if ($k) { $k.Close() } }
    }
    $uninst = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
    $usuarios = 0
    try {
        if ([Environment]::Is64BitOperatingSystem) {
            $m64 = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry64)
            $m32 = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry32)
            try { & $lerChave $m64 $uninst 'Máquina (64 bits)'; & $lerChave $m32 $uninst 'Máquina (32 bits)' } finally { $m64.Close(); $m32.Close() }
        } else {
            $m = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Default)
            try { & $lerChave $m $uninst 'Máquina' } finally { $m.Close() }
        }
        $hku = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::Users, [Microsoft.Win32.RegistryView]::Default)
        try {
            foreach ($sid in @($hku.GetSubKeyNames() | Where-Object { $_ -match '^S-1-(5-21|12-1)-[\d-]+$' })) { $usuarios++; & $lerChave $hku ('{0}\{1}' -f $sid, $uninst) 'Usuário' }
        } finally { $hku.Close() }
    } catch {
        return [pscustomobject]@{ Lido = $false; Erros = @(@($erros) + @($_.Exception.Message)); Itens = @($itens); UsuariosLidos = $usuarios }
    }
    return [pscustomobject]@{ Lido = $true; Erros = @($erros); Itens = @($itens); UsuariosLidos = $usuarios }
}

function Read-ItensInicializacao {
    <#
      EFEITO (somente leitura; 8.0.0): itens de inicialização — Run e RunOnce da máquina (64 e 32 bits) e do usuário
      da SESSÃO (-SidUsuario; sem SID ou hive não carregada, a conta que executa: UsuarioDaSessao $false) e as pastas
      Inicializar (todos e o usuário), com o estado do StartupApproved (1º byte par = ativado, ímpar = desativado;
      sem registro = ativado). Do comando, só o NOME do programa (Get-ProgramaDoComando; atalho .lnk: o alvo, lido
      sem salvar). Devolve {Lido, Erros, Itens, UsuarioDaSessao}; cada item {Nome, Programa, Origem, Escopo, Estado}.
      As leituras ficam em Get-AprovacaoInicializacao, Add-ItensRunInicializacao e Add-ItensPastaInicializacao.
    #>
    param([string]$SidUsuario = '')
    $itens = New-Object System.Collections.ArrayList; $erros = New-Object System.Collections.ArrayList
    $ver = 'SOFTWARE\Microsoft\Windows\CurrentVersion'
    $com = @{ Shell = $null }   # um WScript.Shell para todos os atalhos (a tabela vai por referência a Add-ItensPastaInicializacao)
    $aprovados = { param($Raiz, [string]$Sub) Get-AprovacaoInicializacao -Raiz $Raiz -Sub $Sub -Erros $erros }
    $lerRun = { param($Raiz, [string]$Sub, [string]$Origem, [string]$Escopo, $Aprov) Add-ItensRunInicializacao -Raiz $Raiz -Sub $Sub -Origem $Origem -Escopo $Escopo -Aprov $Aprov -Itens $itens -Erros $erros }
    $lerPasta = { param([string]$Pasta, [string]$Origem, [string]$Escopo, $Aprov) Add-ItensPastaInicializacao -Pasta $Pasta -Origem $Origem -Escopo $Escopo -Aprov $Aprov -Com $com -Itens $itens -Erros $erros }
    $daSessao = $false; $usr = $null; $m64 = $null; $m32 = $null
    try {
        $m64 = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry64)
        if ([Environment]::Is64BitOperatingSystem) { $m32 = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry32) }
        if ($SidUsuario) { try { $usr = [Microsoft.Win32.Registry]::Users.OpenSubKey($SidUsuario); $daSessao = [bool]$usr } catch { $usr = $null } }   # hive não carregada ou sem acesso: conta de execução
        if (-not $usr) { $usr = [Microsoft.Win32.Registry]::CurrentUser }
        $apM = & $aprovados $m64 'Run'; $apM32 = & $aprovados $m64 'Run32'; $apMp = & $aprovados $m64 'StartupFolder'
        $apU = & $aprovados $usr 'Run'; $apUp = & $aprovados $usr 'StartupFolder'
        & $lerRun $m64 'Run' 'Run (máquina)' 'Máquina' $apM
        if ($m32) { & $lerRun $m32 'Run' 'Run 32 bits (máquina)' 'Máquina' $apM32 }
        & $lerRun $m64 'RunOnce' 'RunOnce (máquina)' 'Máquina' $null
        & $lerRun $usr 'Run' 'Run (usuário)' 'Usuário' $apU
        & $lerRun $usr 'RunOnce' 'RunOnce (usuário)' 'Usuário' $null
        & $lerPasta ([Environment]::GetFolderPath('CommonStartup')) 'Pasta Inicializar (todos)' 'Máquina' $apMp
        $pastaU = ''
        try { $sf = $usr.OpenSubKey(('{0}\Explorer\Shell Folders' -f $ver)); if ($sf) { $pastaU = "$($sf.GetValue('Startup'))"; $sf.Close() } }
        catch { [void]$erros.Add(('pasta Inicializar do usuário: {0}' -f $_.Exception.Message)) }
        if (-not $pastaU -and -not $daSessao) { $pastaU = [Environment]::GetFolderPath('Startup') }
        & $lerPasta $pastaU 'Pasta Inicializar (usuário)' 'Usuário' $apUp
    } catch {
        return [pscustomobject]@{ Lido = $false; Erros = @(@($erros) + @($_.Exception.Message)); Itens = @($itens); UsuarioDaSessao = $daSessao }
    } finally {
        if ($m64) { $m64.Close() }; if ($m32) { $m32.Close() }
        if ($usr -and $daSessao) { $usr.Close() }
        if ($com.Shell) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($com.Shell) } catch { $com.Shell = $null } }   # liberar o COM não muda o resultado
    }
    return [pscustomobject]@{ Lido = $true; Erros = @($erros); Itens = @($itens); UsuarioDaSessao = $daSessao }
}

function Get-AprovacaoInicializacao {
    <#
      EFEITO (somente leitura; 8.0.0, extraída de Read-ItensInicializacao): o StartupApproved de -Sub (Run, Run32 ou
      StartupFolder) na raiz do Registro -Raiz — tabela nome => $true (ativado: 1º byte par) ou $false (desativado:
      ímpar). Erro de leitura vai para -Erros e a tabela fica como está (sem registro = ativado).
    #>
    param($Raiz, [string]$Sub, [System.Collections.ArrayList]$Erros)
    $r = @{}; $k = $null
    try {
        $k = $Raiz.OpenSubKey(('SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\{0}' -f $Sub))
        if ($k) { foreach ($n in $k.GetValueNames()) { $v = $k.GetValue($n); if ($v -is [byte[]] -and $v.Length -gt 0) { $r[$n] = (($v[0] -band 1) -eq 0) } } }
    } catch { [void]$Erros.Add(('aprovação {0}: {1}' -f $Sub, $_.Exception.Message)) }
    finally { if ($k) { $k.Close() } }
    return $r
}

function Add-ItensRunInicializacao {
    <#
      EFEITO (somente leitura; 8.0.0, extraída de Read-ItensInicializacao): os valores da chave -Sub (Run ou RunOnce) na
      raiz do Registro -Raiz viram itens em -Itens ({Nome, Programa, Origem, Escopo, Estado}: RunOnce = "Uma vez";
      desativado no StartupApproved -Aprov = "Desativado"; senão "Ativado"). Chave ausente: nada. Erro vai para -Erros.
    #>
    param($Raiz, [string]$Sub, [string]$Origem, [string]$Escopo, $Aprov, [System.Collections.ArrayList]$Itens, [System.Collections.ArrayList]$Erros)
    $k = $null
    try {
        $k = $Raiz.OpenSubKey(('SOFTWARE\Microsoft\Windows\CurrentVersion\{0}' -f $Sub))
        if (-not $k) { return }
        foreach ($n in $k.GetValueNames()) {
            if (-not "$n") { continue }
            $estado = if ($Sub -eq 'RunOnce') { 'Uma vez' } elseif ($Aprov -and $Aprov.ContainsKey($n) -and $Aprov[$n] -eq $false) { 'Desativado' } else { 'Ativado' }
            [void]$Itens.Add([pscustomobject]@{ Nome = "$n"; Programa = (Get-ProgramaDoComando "$($k.GetValue($n))"); Origem = $Origem; Escopo = $Escopo; Estado = $estado })
        }
    } catch { [void]$Erros.Add(('{0}: {1}' -f $Origem, $_.Exception.Message)) }
    finally { if ($k) { $k.Close() } }
}

function Add-ItensPastaInicializacao {
    <#
      EFEITO (somente leitura; 8.0.0, extraída de Read-ItensInicializacao): os arquivos da pasta Inicializar -Pasta
      (menos o desktop.ini) viram itens em -Itens; do atalho .lnk fica o NOME do programa do alvo, lido sem salvar pelo
      WScript.Shell guardado em -Com (criado uma vez só; atalho ilegível fica com o nome do arquivo). Pasta vazia ou
      ausente: nada. Erro vai para -Erros.
    #>
    param([string]$Pasta, [string]$Origem, [string]$Escopo, $Aprov, [hashtable]$Com, [System.Collections.ArrayList]$Itens, [System.Collections.ArrayList]$Erros)
    try {
        if (-not $Pasta -or -not (Test-Path -LiteralPath $Pasta -PathType Container)) { return }
        foreach ($f in @(Get-ChildItem -LiteralPath $Pasta -File -Force -ErrorAction Stop | Where-Object { $_.Name -ne 'desktop.ini' })) {
            $prog = $f.Name
            if ($f.Extension -eq '.lnk') {
                try { if (-not $Com.Shell) { $Com.Shell = New-Object -ComObject WScript.Shell }; $alvo = "$($Com.Shell.CreateShortcut($f.FullName).TargetPath)"; if ($alvo) { $prog = Get-ProgramaDoComando ('"{0}"' -f $alvo) } }
                catch { [void]$Erros.Add(('atalho em {0}: {1}' -f $Origem, $_.Exception.Message)) }   # atalho ilegível: fica o nome do arquivo
            }
            $estado = if ($Aprov -and $Aprov.ContainsKey($f.Name) -and $Aprov[$f.Name] -eq $false) { 'Desativado' } else { 'Ativado' }
            [void]$Itens.Add([pscustomobject]@{ Nome = [IO.Path]::GetFileNameWithoutExtension($f.Name); Programa = $prog; Origem = $Origem; Escopo = $Escopo; Estado = $estado })
        }
    } catch { [void]$Erros.Add(('{0}: {1}' -f $Origem, $_.Exception.Message)) }
}

function Get-ProgramaDoComando {
    <#
      PURA (8.0.0): o NOME do programa de uma linha de comando de inicialização — '"C:\...\App.exe" /min' => 'App.exe';
      caminho sem aspas com espaço vai até a 1ª extensão de programa; rundll32, wscript, cscript, mshta, cmd,
      powershell e pwsh levam o alvo entre parênteses ('rundll32.exe (x.dll)'). Nunca devolve o caminho.
    #>
    param([string]$Comando)
    $c = "$Comando".Trim()
    if (-not $c) { return '' }
    $exe = ''
    if ($c.StartsWith('"')) { $f = $c.IndexOf('"', 1); $exe = if ($f -gt 1) { $c.Substring(1, $f - 1) } else { $c.Trim('"') } }
    else {
        $m = [regex]::Matches($c, '(?i)^.*?\.(exe|com|bat|cmd|vbs|js|ps1|lnk|msc|dll|hta)(?=$|[\s,"])')
        $exe = if ($m.Count) { $m[0].Value } else { @($c -split '\s+')[0] }
    }
    $nome = @("$exe" -split '[\\/]')[-1]
    if ($nome -match '(?i)^(rundll32|wscript|cscript|mshta|cmd|powershell|pwsh)(\.exe)?$') {
        $p = $c.ToLowerInvariant().IndexOf($nome.ToLowerInvariant())
        $resto = if ($p -ge 0) { $c.Substring($p + $nome.Length) } else { '' }
        $alvo = [regex]::Matches($resto, '(?i)[^\\/"\s,]+\.(dll|vbs|js|ps1|cmd|bat|hta|exe)(?=$|[\s,"])')
        if ($alvo.Count) { return ('{0} ({1})' -f $nome, $alvo[0].Value) }
    }
    return $nome
}

function ConvertTo-DataInstalacao {
    <# PURA (8.0.0): InstallDate do Registro ("20261201") em "2026-12-01"; outro formato ou data impossível = $null. #>
    param([string]$Texto)
    $m = [regex]::Matches("$Texto".Trim(), '^(\d{4})(\d{2})(\d{2})$')
    if (-not $m.Count) { return $null }
    $a = [int]$m[0].Groups[1].Value; $me = [int]$m[0].Groups[2].Value; $d = [int]$m[0].Groups[3].Value
    if ($a -lt 1990 -or $a -gt 2100 -or $me -lt 1 -or $me -gt 12 -or $d -lt 1 -or $d -gt 31) { return $null }
    return ('{0:0000}-{1:00}-{2:00}' -f $a, $me, $d)
}

function Get-ClassificacaoInicializacao {
    <# PURA (8.0.0): "manter", "pode desativar" ou "avaliar" para um item de inicialização, com o motivo ($Script:RegrasInicializacao; sem regra = avaliar). #>
    param([string]$Nome, [string]$Programa)
    $t = '{0} {1}' -f $Nome, $Programa
    foreach ($r in @($Script:RegrasInicializacao)) { if ($t -match $r.Padrao) { return [pscustomobject]@{ Classe = $r.Classe; Motivo = $r.Motivo } } }
    return [pscustomobject]@{ Classe = 'avaliar'; Motivo = 'não reconhecido: confira o editor e se o usuário usa' }
}

function Get-ModeloProgramas {
    <#
      PURA (8.0.0): o modelo da opção 18 a partir das leituras e de "agora" (-AgoraUtc) — programas (total, por escopo,
      os mais recentes pela data de instalação) e itens de inicialização classificados, na ordem: ativos antes dos
      desativados; "pode desativar", "avaliar" e "manter"; nome. Achados no padrão do painel; leitura que falhou =
      [SEM DADO], nunca "nada instalado". Arquivos começa vazio (Start-ProgramasInicializacao preenche com os CSV).
    #>
    param($Programas = $null, $Inicializacao = $null, [datetime]$AgoraUtc)
    $L = $Script:LimitesProgramas
    $ach = New-Object System.Collections.ArrayList
    $okP = [bool]($Programas -and $Programas.Lido -eq $true)
    $pi = @(if ($okP) {
        @($Programas.Itens) | Where-Object { $_ -and "$($_.Nome)" } | ForEach-Object {
            [pscustomobject]@{ Nome = "$($_.Nome)"; Versao = "$($_.Versao)"; Editor = "$($_.Editor)"; InstaladoEm = (ConvertTo-DataInstalacao "$($_.InstaladoEm)")
                TamanhoBytes = $(if ($null -ne $_.TamanhoKB) { [long]$_.TamanhoKB * 1024 } else { $null }); Escopo = "$($_.Escopo)" } } |
        Sort-Object -Property Nome, Escopo })
    $porEscopo = @(Get-ContagemPorChaveAnalise -Chaves @($pi | ForEach-Object { $_.Escopo }))
    $recentes = @($pi | Where-Object { $_.InstaladoEm } | Sort-Object -Property @{ Expression = 'InstaladoEm'; Descending = $true }, @{ Expression = 'Nome' } | Select-Object -First $L.Recentes)
    $errosP = @(if ($Programas) { @($Programas.Erros) | Where-Object { "$_" } })
    if (-not $okP) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area 'Programas' -Nome 'Programas instalados' -Parte ([pscustomobject]@{ Lido = $false; Erro = $(if ($errosP.Count) { "$($errosP[0])" } else { 'sem resposta' }) }))) }
    else {
        [void]$ach.Add((New-AchadoAnalise -Area 'Programas' -Nivel 'Info' -Texto ('{0} programa(s) instalado(s)' -f $pi.Count) `
            -Evidencia ('{0}{1}{2}' -f (Get-TextoContagemAnalise -Chaves @($pi | ForEach-Object { $_.Escopo })), $(if ($Programas.UsuariosLidos) { ' · {0} usuário(s) com sessão carregada' -f $Programas.UsuariosLidos } else { '' }),
                $(if ($errosP.Count) { ' · leitura incompleta: {0} erro(s)' -f $errosP.Count } else { '' }))))
    }
    $okI = [bool]($Inicializacao -and $Inicializacao.Lido -eq $true)
    $ordem = @{ 'pode desativar' = 0; 'avaliar' = 1; 'manter' = 2 }
    $ii = @(if ($okI) {
        @($Inicializacao.Itens) | Where-Object { $_ -and "$($_.Nome)" } | ForEach-Object {
            $cl = Get-ClassificacaoInicializacao -Nome "$($_.Nome)" -Programa "$($_.Programa)"
            [pscustomobject]@{ Nome = "$($_.Nome)"; Programa = "$($_.Programa)"; Origem = "$($_.Origem)"; Escopo = "$($_.Escopo)"; Estado = "$($_.Estado)"; Classe = $cl.Classe; Motivo = $cl.Motivo } } |
        Sort-Object -Property @{ Expression = { if ($_.Estado -eq 'Desativado') { 1 } else { 0 } } }, @{ Expression = { $ordem[$_.Classe] } }, @{ Expression = 'Nome' } })
    $ativos = @($ii | Where-Object { $_.Estado -ne 'Desativado' }); $podem = @($ativos | Where-Object { $_.Classe -eq 'pode desativar' })
    $errosI = @(if ($Inicializacao) { @($Inicializacao.Erros) | Where-Object { "$_" } })
    $passo = 'Para desativar: Gerenciador de Tarefas (Ctrl+Shift+Esc) > Aplicativos de inicialização. A ferramenta não altera nada.'
    if (-not $okI) { [void]$ach.Add((New-AchadoNaoLidoAnalise -Area 'Inicializacao' -Nome 'Itens de inicialização' -Parte ([pscustomobject]@{ Lido = $false; Erro = $(if ($errosI.Count) { "$($errosI[0])" } else { 'sem resposta' }) }))) }
    else {
        $ev = '{0}{1}' -f $(if ($ativos.Count) { Get-TextoContagemAnalise -Chaves @($ativos | ForEach-Object { $_.Classe }) } else { 'nenhum' }), $(if ($errosI.Count) { ' · leitura incompleta: {0} erro(s)' -f $errosI.Count } else { '' })
        if ($ativos.Count -ge $L.ItensAtivosAviso) {
            [void]$ach.Add((New-AchadoAnalise -Area 'Inicializacao' -Nivel 'Atencao' -Texto ('{0} itens ativos na inicialização: o logon fica lento' -f $ativos.Count) -Evidencia $ev -ProximoPasso $passo))
        } else { [void]$ach.Add((New-AchadoAnalise -Area 'Inicializacao' -Nivel 'Conforme' -Texto ('{0} item(ns) ativo(s) na inicialização' -f $ativos.Count) -Evidencia $ev)) }
        if ($podem.Count) {
            [void]$ach.Add((New-AchadoAnalise -Area 'Inicializacao' -Nivel 'Info' -Texto ('{0} item(ns) pode(m) ser desativado(s) sem afetar o trabalho' -f $podem.Count) `
                -Evidencia ((@($podem | Select-Object -First 5 | ForEach-Object { $_.Nome }) -join ', ') + $(if ($podem.Count -gt 5) { ' e mais {0}' -f ($podem.Count - 5) } else { '' })) -ProximoPasso $passo))
        }
        if ($Inicializacao.UsuarioDaSessao -ne $true) { [void]$ach.Add((New-AchadoAnalise -Area 'Inicializacao' -Nivel 'Info' -Texto 'Itens do usuário lidos na conta que executa a ferramenta (a conta da sessão não foi identificada ou não tem a hive carregada).')) }
    }
    return [pscustomobject]@{
        Versao = 1; ColetadoEmUtc = $AgoraUtc.ToUniversalTime().ToString('o', [Globalization.CultureInfo]::InvariantCulture)
        Programas = [pscustomobject]@{ Lido = $okP; Total = $pi.Count; PorEscopo = $porEscopo; UsuariosLidos = $(if ($Programas) { [int]$Programas.UsuariosLidos } else { 0 }); Erros = $errosP.Count; Itens = $pi; Recentes = $recentes }
        Inicializacao = [pscustomobject]@{ Lido = $okI; Total = $ii.Count; Ativos = $ativos.Count; Desativados = ($ii.Count - $ativos.Count); PodemDesativar = $podem.Count
            UsuarioDaSessao = [bool]($Inicializacao -and $Inicializacao.UsuarioDaSessao -eq $true); Erros = $errosI.Count; Itens = $ii }
        Arquivos = @(); Achados = @($ach); Resumo = (Get-ResumoEquipamento -Achados @($ach))
    }
}

function ConvertTo-CampoCsv {
    <#
      PURA (8.0.0): um campo de CSV — sempre entre aspas (aspas internas dobradas), quebras de linha e tabulações
      viram espaço e o texto que começa com = + - @ ganha um apóstrofo na frente (o Excel não o executa como fórmula).
    #>
    param($Valor)
    $t = if ($null -eq $Valor) { '' } else { "$Valor" }
    $t = $t -replace '[\r\n\t]+', ' '
    if ($t -match '^[=+\-@]') { $t = "'" + $t }
    return ('"' + $t.Replace('"', '""') + '"')
}

function ConvertTo-LinhasCsv {
    <#
      PURA (8.0.0): linhas de CSV com ";" (o Excel em português abre direto) — o cabeçalho e uma linha por item.
      -Colunas: pares @(Título, Propriedade). Números com vírgula decimal ficam a cargo de quem monta o item.
    #>
    param([object[]]$Colunas = @(), [object[]]$Itens = @())
    $l = New-Object System.Collections.ArrayList
    [void]$l.Add((@($Colunas | ForEach-Object { ConvertTo-CampoCsv $_[0] }) -join ';'))
    foreach ($x in @(@($Itens) | Where-Object { $_ })) { [void]$l.Add((@($Colunas | ForEach-Object { ConvertTo-CampoCsv $x.($_[1]) }) -join ';')) }
    return @($l)
}

function Get-LinhasCsvProgramas {
    <# PURA (8.0.0): as linhas dos dois CSV da opção 18 — {Programas, Inicializacao} — a partir do modelo (Get-ModeloProgramas). #>
    param($Modelo)
    $mb = { param($b) if ($null -eq $b) { return '' }; return ([Math]::Round([double]$b / 1MB, 1)).ToString('0.0', [Globalization.CultureInfo]::InvariantCulture).Replace('.', ',') }
    $pr = @(@($Modelo.Programas.Itens) | Where-Object { $_ } | ForEach-Object { [pscustomobject]@{ Nome = $_.Nome; Versao = $_.Versao; Editor = $_.Editor; InstaladoEm = $_.InstaladoEm; TamanhoMB = (& $mb $_.TamanhoBytes); Escopo = $_.Escopo } })
    $colP = @(@('Nome', 'Nome'), @('Versão', 'Versao'), @('Editor', 'Editor'), @('Instalado em', 'InstaladoEm'), @('Tamanho (MB)', 'TamanhoMB'), @('Escopo', 'Escopo'))
    $colI = @(@('Nome', 'Nome'), @('Programa', 'Programa'), @('Origem', 'Origem'), @('Escopo', 'Escopo'), @('Estado', 'Estado'), @('Classificação', 'Classe'), @('Motivo', 'Motivo'))
    return [pscustomobject]@{
        Programas = @(ConvertTo-LinhasCsv -Colunas $colP -Itens $pr)
        Inicializacao = @(ConvertTo-LinhasCsv -Colunas $colI -Itens @($Modelo.Inicializacao.Itens))
    }
}

function Save-CsvAnalista {
    <#
      EFEITO (8.0.0): grava um CSV da ferramenta na pasta de logs — UTF-8 COM BOM (o Excel reconhece os acentos), em
      ".tmp" e depois movido sobre o nome final (sobra ".tmp" de uma falha: a retenção do log remove). Destino que
      existe e é pasta ou link é recusado, como no relatório HTML (o Move-Item moveria o .tmp para dentro da pasta ou
      seguiria o link). Devolve {Gravado, Arquivo, Erro}.
    #>
    param([string]$Arquivo, [string[]]$Linhas = @())
    $tmp = "$Arquivo.tmp"
    try {
        if (Test-Path -LiteralPath $Arquivo) { $ex = Get-Item -LiteralPath $Arquivo -Force -ErrorAction Stop; if ($ex.PSIsContainer -or (Test-EhReparsePoint $ex)) { throw 'o destino existe e é pasta ou link' } }
        [IO.File]::WriteAllText($tmp, ((@($Linhas) -join "`r`n") + "`r`n"), (New-Object Text.UTF8Encoding($true)))
        Move-Item -LiteralPath $tmp -Destination $Arquivo -Force -ErrorAction Stop
        return [pscustomobject]@{ Gravado = $true; Arquivo = $Arquivo; Erro = $null }
    } catch {
        $erro = "$($_.Exception.Message)"
        try { if (Test-Path -LiteralPath $tmp -PathType Leaf) { Remove-Item -LiteralPath $tmp -Force -ErrorAction Stop } } catch { Write-Log ('CSV: a sobra {0} não pôde ser removida ({1}); a retenção do log remove.' -f (Split-Path -Leaf $tmp), $_.Exception.Message) 'INFO' -SemConsole }
        return [pscustomobject]@{ Gravado = $false; Arquivo = $Arquivo; Erro = $erro }
    }
}

function Start-ProgramasInicializacao {
    <#
      EFEITO (somente leitura, estado, log e os CSV; 8.0.0): opção 18 — lê os programas e os itens de inicialização
      (da conta da sessão: Get-SidContaSessao), monta o modelo (Get-ModeloProgramas), grava os dois CSV na pasta de
      logs (Manutencao_Windows_<RunId>_Programas.csv e _Inicializacao.csv; sem pasta de logs, nenhum) e guarda o modelo
      em $Script:Estado.Programas. O log recebe só INFO (o resumo e o nome dos arquivos). Não registra módulo.
    #>
    Write-Log 'Programas e inicialização: leitura iniciada (somente leitura; grava só os CSV na pasta de logs).' 'INFO'
    $sid = ''
    try { $sid = Get-SidContaSessao -Identidade $Script:Estado.Identidade }
    catch { Write-Log ('Programas e inicialização: a conta da sessão não foi identificada ({0}); os itens do usuário vêm da conta de execução.' -f $_.Exception.Message) 'INFO' -SemConsole }
    $pr = $null; $it = $null
    try { $pr = Read-ProgramasInstalados } catch { $pr = [pscustomobject]@{ Lido = $false; Erros = @("$($_.Exception.Message)"); Itens = @(); UsuariosLidos = 0 } }
    try { $it = Read-ItensInicializacao -SidUsuario $sid } catch { $it = [pscustomobject]@{ Lido = $false; Erros = @("$($_.Exception.Message)"); Itens = @(); UsuarioDaSessao = $false } }
    $m = Get-ModeloProgramas -Programas $pr -Inicializacao $it -AgoraUtc (Get-RelogioParedeUtc)
    # a mesma pasta de log segura do relatório HTML (Write-HtmlReport): sem log desta execução, nenhum CSV
    $pasta = if ($Script:Estado.LogFile) { Split-Path $Script:Estado.LogFile -Parent } else { $null }
    $arqs = @()
    if ($pasta -and (Test-Path -LiteralPath $pasta -PathType Container)) {
        $csv = Get-LinhasCsvProgramas -Modelo $m
        foreach ($t in @('Programas', 'Inicializacao')) {
            $r = Save-CsvAnalista -Arquivo (Join-Path $pasta ('Manutencao_Windows_{0}_{1}.csv' -f $Script:Estado.RunId, $t)) -Linhas @($csv.$t)
            $arqs += [pscustomobject]@{ Tipo = $t; Nome = (Split-Path -Leaf $r.Arquivo); Gravado = $r.Gravado; Erro = $r.Erro }
            Write-Log ('Programas e inicialização: CSV {0} {1}.' -f (Split-Path -Leaf $r.Arquivo), $(if ($r.Gravado) { 'gravado' } else { 'NÃO gravado: ' + $r.Erro })) 'INFO' -SemConsole
        }
    } else { Write-Log 'Programas e inicialização: pasta de logs indisponível; os CSV não foram gravados.' 'INFO' -SemConsole }
    $m.Arquivos = $arqs
    $Script:Estado.Programas = $m
    Write-Log ('Programas e inicialização: {0} programa(s); {1} item(ns) de inicialização ({2} ativo(s)).' -f $m.Programas.Total, $m.Inicializacao.Total, $m.Inicializacao.Ativos) 'INFO'
    return $m
}

function Add-LinhasProgramas {
    <#
      PURA (8.0.0): bloco da opção 18 — resumo e achados; os itens de inicialização com a classificação no marcador
      ([PODE DESATIVAR], [AVALIAR], [MANTER]; desativado em cinza), a origem, o estado e o motivo; os programas
      instalados mais recentes; e o nome dos CSV (a lista completa). Nada é desativado nem desinstalado: o caminho
      para desativar vai em TEXTO. Sem modelo: "[--] não executada nesta sessão".
    #>
    param([System.Collections.ArrayList]$Destino, $Modelo = $null, [int]$Largura = 80)
    $sp = New-SegmentoTela ' ' 'Padrao'; $mk = $Script:PainelMarcadores; $cz = 'DarkGray'
    $rd = [Math]::Max(2, [Math]::Min(12, $Largura - 15))
    $ri = [Math]::Max(2, [Math]::Min(18, $Largura - 15))   # recuo da lista de inicialização: o marcador mais longo tem 16 colunas
    $marca = { param([string]$Marcador, [string]$Cor, [string]$Texto, [int]$Recuo = $rd)
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela $Marcador.PadRight([Math]::Max(8, $Recuo - 2)) $Cor), $sp) -Texto $Texto -Cor 'Padrao' -Largura $Largura -Recuo $Recuo }
    $det = { param([string]$Texto, [string]$Cor = 'Padrao', [int]$Recuo = $rd) Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela (' ' * $Recuo) 'Padrao') -Texto $Texto -Cor $Cor -Largura $Largura -Recuo $Recuo }
    if (-not $Modelo) {
        Add-LinhaTituloSecao -Destino $Destino -Titulo 'Programas e inicialização' -Largura $Largura
        & $marca $mk['NaoConsultado'] 'Padrao' 'programas e inicialização não lidos nesta sessão (a opção 18 lê; somente leitura)'
        return
    }
    $p = $Modelo.Programas; $i = $Modelo.Inicializacao
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Programas e inicialização' -Direita ("$($Modelo.Resumo.Texto)") -CorDireita (Get-CorNivel "$($Modelo.Resumo.Nivel)") -Largura $Largura
    foreach ($x in @(@($Modelo.Achados) | Where-Object { $_ })) {
        & $marca ([string]$mk[[string]$x.Nivel]) (Get-CorNivel "$($x.Nivel)") "$($x.Texto)"
        if ($x.Evidencia) { & $det "$($x.Evidencia)" $cz }
        if ($x.ProximoPasso) { & $det ('-> {0}' -f $x.ProximoPasso) }
    }
    if ($i.Lido) {
        Add-LinhaTituloSecao -Destino $Destino -Titulo 'Inicialização' -Direita ('{0} ativo(s) · {1} desativado(s)' -f $i.Ativos, $i.Desativados) -Largura $Largura
        if (-not @($i.Itens).Count) { & $det 'nenhum item de inicialização encontrado' $cz }
        foreach ($x in @($i.Itens)) {
            $off = $x.Estado -eq 'Desativado'
            $mc = if ($off) { '[DESATIVADO]' } else { '[' + "$($x.Classe)".ToUpperInvariant() + ']' }
            $cor = if ($off) { $cz } else { switch ("$($x.Classe)") { 'pode desativar' { Get-CorNivel 'Atencao' } 'manter' { Get-CorNivel 'Conforme' } default { 'Padrao' } } }
            & $marca $mc $cor ('{0}{1}' -f $x.Nome, $(if ($x.Programa -and $x.Programa -ne $x.Nome) { ' (' + $x.Programa + ')' } else { '' })) $ri
            & $det ('{0} · {1} · {2}' -f $x.Origem, "$($x.Estado)".ToLowerInvariant(), $x.Motivo) $cz $ri
        }
    }
    if ($p.Lido) {
        Add-LinhaTituloSecao -Destino $Destino -Titulo 'Instalados recentemente' -Direita ('{0} de {1}' -f @($p.Recentes).Count, $p.Total) -Largura $Largura
        if (-not @($p.Recentes).Count) { & $det 'nenhum programa com data de instalação registrada' $cz }
        foreach ($x in @($p.Recentes)) {
            Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ("$($x.InstaladoEm)" + '  ') 'Cyan')) -Texto ('{0}{1}{2}' -f $x.Nome, $(if ($x.Versao) { ' ' + $x.Versao } else { '' }), $(if ($x.Editor) { ' · ' + $x.Editor } else { '' })) -Largura $Largura -Recuo 13
        }
    }
    Add-LinhaTela -Destino $Destino -Segmentos @()
    $ok = @(@($Modelo.Arquivos) | Where-Object { $_ -and $_.Gravado }); $nok = @(@($Modelo.Arquivos) | Where-Object { $_ -and -not $_.Gravado })
    $txt = if ($ok.Count) { 'Lista completa nos CSV da pasta de logs: {0}.' -f ((@($ok | ForEach-Object { $_.Nome })) -join ' e ') } elseif ($nok.Count) { 'Os CSV não foram gravados: {0}.' -f $nok[0].Erro } else { 'Sem pasta de logs: os CSV não foram gravados.' }
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Cor $cz -Largura $Largura -Recuo 1 -Texto ('Somente leitura: nada foi desinstalado nem desativado. {0} O relatório da sessão leva o resumo e os itens de inicialização.' -f $txt)
}

function Show-ProgramasInicializacao {
    <# TELA (8.0.0): o bloco da opção 18 (Add-LinhasProgramas) com o modelo que Start-ProgramasInicializacao guardou no estado. #>
    if ($Silencioso) { return }
    $l = New-Object System.Collections.ArrayList
    Add-LinhasProgramas -Destino $l -Modelo $Script:Estado.Programas -Largura (Get-DimensoesConsole).Largura
    Write-LinhasTela -Linhas $l
}

function ConvertTo-ProgramasRelatorio {
    <#
      PURA (8.0.0): a seção Programas do snapshot (esquema 7) e do JSON — contagens, os mais recentes, os itens de
      inicialização classificados e o NOME dos CSV (a lista completa de programas fica só no CSV). Sem modelo: $null.
    #>
    param($Modelo)
    if (-not $Modelo) { return $null }
    $p = $Modelo.Programas; $i = $Modelo.Inicializacao
    return [pscustomobject][ordered]@{
        Versao = $Modelo.Versao; ColetadoEmUtc = $Modelo.ColetadoEmUtc
        Resumo = [pscustomobject][ordered]@{ Nivel = $Modelo.Resumo.Nivel; Texto = $Modelo.Resumo.Texto }
        Programas = [pscustomobject][ordered]@{ Lido = $p.Lido; Total = $p.Total; PorEscopo = @($p.PorEscopo); UsuariosLidos = $p.UsuariosLidos; Erros = $p.Erros
            Recentes = @(@($p.Recentes) | ForEach-Object { [pscustomobject][ordered]@{ Nome = $_.Nome; Versao = $_.Versao; Editor = $_.Editor; InstaladoEm = $_.InstaladoEm; Escopo = $_.Escopo } }) }
        Inicializacao = [pscustomobject][ordered]@{ Lido = $i.Lido; Total = $i.Total; Ativos = $i.Ativos; Desativados = $i.Desativados; PodemDesativar = $i.PodemDesativar; UsuarioDaSessao = $i.UsuarioDaSessao; Erros = $i.Erros
            Itens = @(@($i.Itens) | ForEach-Object { [pscustomobject][ordered]@{ Nome = $_.Nome; Programa = $_.Programa; Origem = $_.Origem; Escopo = $_.Escopo; Estado = $_.Estado; Classe = $_.Classe; Motivo = $_.Motivo } }) }
        Arquivos = @(@($Modelo.Arquivos) | Where-Object { $_ } | ForEach-Object { [pscustomobject][ordered]@{ Tipo = $_.Tipo; Nome = $_.Nome; Gravado = $_.Gravado; Erro = $_.Erro } })
        Achados = @(@($Modelo.Achados) | Where-Object { $_ } | ForEach-Object { [pscustomobject][ordered]@{ Area = $_.Area; Nivel = $_.Nivel; Texto = $_.Texto; Evidencia = $_.Evidencia; ProximoPasso = $_.ProximoPasso } })
    }
}

function ConvertTo-SecaoHtmlProgramas {
    <#
      PURA (8.0.0): seção HTML "Programas e inicialização" a partir da seção do snapshot (ConvertTo-ProgramasRelatorio):
      o resumo, os itens de inicialização com a classificação, os instalados recentemente e o nome dos CSV. TUDO
      escapado (ConvertTo-TextoHtml). Fora da lista de pureza, como as outras seções HTML. Sem seção: texto vazio.
    #>
    param($Programas)
    if (-not $Programas) { return '' }
    $e = { param($v) ConvertTo-TextoHtml $v }
    $cls = { param([string]$c, [string]$est) if ($est -eq 'Desativado') { return 'info' }; switch ($c) { 'pode desativar' { return 'warn' } 'manter' { return 'ok' } default { return 'info' } } }
    $h = New-Object System.Collections.ArrayList
    $w = { param([string]$t) [void]$h.Add($t) }
    $q = $Programas; $p = $q.Programas; $i = $q.Inicializacao
    & $w '<h2 id="programas">Programas e inicialização</h2>'
    & $w ('<p class="meta">Inventário SOMENTE DE LEITURA da opção 18, em {0} UTC: nada foi desinstalado nem desativado. {1} programa(s) instalado(s); {2} item(ns) de inicialização ({3} ativo(s), {4} desativado(s)).</p>' -f (& $e $q.ColetadoEmUtc), (& $e $p.Total), (& $e $i.Total), (& $e $i.Ativos), (& $e $i.Desativados))
    $ii = @(@($i.Itens) | Where-Object { $_ })
    if ($ii.Count) {
        & $w '<h3>Itens de inicialização</h3><div class="rolagem"><table><thead><tr><th scope="col">Item</th><th scope="col">Programa</th><th scope="col">Origem</th><th scope="col">Estado</th><th scope="col">Classificação</th><th scope="col">Motivo</th></tr></thead><tbody>'
        foreach ($x in $ii) { & $w ('<tr><td>{0}</td><td>{1}</td><td>{2}</td><td>{3}</td><td><span class="selo {4}">{5}</span></td><td>{6}</td></tr>' -f (& $e $x.Nome), (& $e $x.Programa), (& $e $x.Origem), (& $e $x.Estado), (& $cls "$($x.Classe)" "$($x.Estado)"), (& $e $x.Classe), (& $e $x.Motivo)) }
        & $w '</tbody></table></div><p class="meta">Para desativar: Gerenciador de Tarefas (Ctrl+Shift+Esc) &gt; Aplicativos de inicialização.</p>'
    }
    $rc = @(@($p.Recentes) | Where-Object { $_ })
    if ($rc.Count) {
        & $w '<h3>Instalados recentemente</h3><div class="rolagem"><table><thead><tr><th scope="col">Instalado em</th><th scope="col">Programa</th><th scope="col">Versão</th><th scope="col">Editor</th><th scope="col">Escopo</th></tr></thead><tbody>'
        foreach ($x in $rc) { & $w ('<tr><td>{0}</td><td>{1}</td><td>{2}</td><td>{3}</td><td>{4}</td></tr>' -f (& $e $x.InstaladoEm), (& $e $x.Nome), (& $e $x.Versao), (& $e $x.Editor), (& $e $x.Escopo)) }
        & $w '</tbody></table></div>'
    }
    $ar = @(@($q.Arquivos) | Where-Object { $_ -and $_.Gravado })
    if ($ar.Count) { & $w ('<p class="meta">Lista completa nos CSV da pasta de logs: {0}.</p>' -f ((@($ar | ForEach-Object { & $e $_.Nome })) -join ' e ')) }
    return ($h -join '')
}
