# Manutenção Windows Unificada — módulo ManutencaoWindows
# 03-Log-Relatorio
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 3 — LOG E RELATÓRIO
# =============================================================================

function Get-DownloadsFolder {
    $chave = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
    $guid  = '{374DE290-123F-4565-9164-39C4925E467B}'
    try {
        $raw = (Get-ItemProperty -Path $chave -Name $guid -ErrorAction Stop).$guid
        $p = [Environment]::ExpandEnvironmentVariables($raw)
        if ($p -and (Test-Path -LiteralPath $p)) { return $p }
    } catch { }
    # 7.2.2 — função puramente de RESOLUÇÃO: devolve um candidato e nunca cria
    # diretório. Toda criação passa por New-DiretorioSeguro, que valida os
    # ancestrais ANTES do New-Item.
    return (Join-Path $env:USERPROFILE 'Downloads')
}

function Get-PastaLogPadrao {
    <#
      Interativo/Simulação/Auditoria -> Downloads do usuário atual (dinâmico).
      Corporativo -> %ProgramData%\Manutencao-Windows\Logs (persistente, legível
      por RMM e independente do perfil que executou).
    #>
    param($Config)
    if ($LogPath)          { return $LogPath }
    if ($Config.PastaLogs) { return $Config.PastaLogs }
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo') {
        return (Join-Path $env:ProgramData 'Manutencao-Windows\Logs')
    }
    return (Get-DownloadsFolder)
}

function Invoke-RetencaoLogs {
    <#
      Remove logs/relatórios antigos da própria pasta de log.
      7.2.0:
        - NUNCA executa em Auditoria ou Simulação (nesses modos apenas relata);
        - valida a pasta e toda a cadeia de ancestrais (nenhum link);
        - não é recursiva;
        - só remove arquivos com o padrão de nome gerado por esta aplicação.
      7.11.1 (D5) — o padrão inclui o relatório HTML (Manutencao_Windows_<RunId>.html,
      desde a 7.8) e as sobras ".tmp" da publicação transacional do JSON/HTML; antes
      eles ficavam para sempre na pasta de log (Downloads ou ProgramData).
    #>
    param([string]$Pasta, [int]$Dias)
    if ($Dias -le 0 -or -not $Pasta -or -not (Test-Path -LiteralPath $Pasta)) { return }

    # 7.2.2 — a raiz precisa passar por Get-CaminhoNormalizado: GetPathRoot +
    # TrimEnd devolvia "C:" (drive-relative) e a cadeia nunca validava.
    $ancora = try { (Get-CaminhoNormalizado ([IO.Path]::GetPathRoot((Get-CaminhoNormalizado $Pasta)))) } catch { $null }
    if (-not $ancora -or -not (Assert-NoUnsafeReparsePointChain -Caminho $Pasta -Ancora $ancora -Rotulo 'Pasta de logs' -ConfirmarResolucao -Silenciosa)) {
        Write-Log 'Retenção de logs ignorada: cadeia de caminho da pasta de logs não é segura.' 'SKIP' -SemConsole
        return
    }

    $limite = (Get-Date).AddDays(-$Dias)
    $candidatos = @()
    try {
        $candidatos = @(Get-ChildItem -LiteralPath $Pasta -File -Force -ErrorAction Stop |
            Where-Object { $_.Name -match '^Manutencao_Windows_.+\.(log|json|html)(\.tmp)?$' -and $_.LastWriteTime -lt $limite })
    } catch { return }

    if ($candidatos.Count -eq 0) { return }

    if ($Script:Estado.Simulacao -or $Script:Estado.ModoEfetivo -in @('Auditoria', 'Simulacao')) {
        Write-Log ("[SIMULAÇÃO] Retenção: {0} log(s)/relatório(s) com mais de {1} dias seriam removidos (nada foi apagado)." -f $candidatos.Count, $Dias) 'SIM' -SemConsole
        return
    }

    $removidos = 0
    foreach ($c in $candidatos) {
        try { Remove-Item -LiteralPath $c.FullName -Force -ErrorAction Stop; $removidos++ } catch { }
    }
    if ($removidos -gt 0) { Write-Log ("Retenção: {0} log(s)/relatório(s) com mais de {1} dias removidos." -f $removidos, $Dias) 'INFO' -SemConsole }
}

$Script:SidsAmplos = @('S-1-1-0', 'S-1-5-11', 'S-1-5-32-545', 'S-1-5-4', 'S-1-5-2')   # Todos, Usuários autenticados, Usuários, INTERATIVO, REDE

function Get-DecisaoPastaControlada {
    <#
      Função PURA (7.4.0). Pasta "controlada" = dono SYSTEM ou Administradores
      E nenhum grupo amplo (Todos, Usuários, Usuários autenticados, INTERATIVO,
      REDE) com direito de gravar, criar, apagar ou mudar permissões.
      Entradas: SID do dono e regras como objetos { Sid; Direitos (int); Tipo }.
    #>
    param([string]$DonoSid, [object[]]$Regras = @())
    $motivos = @()
    if ($DonoSid -notin @('S-1-5-18', 'S-1-5-32-544')) { $motivos += "dono não administrativo ($DonoSid)" }
    # WriteData/CreateFiles 0x2, AppendData/CreateDirectories 0x4, WriteExtendedAttributes 0x10,
    # DeleteSubdirectoriesAndFiles 0x40, WriteAttributes 0x100, Delete 0x10000,
    # ChangePermissions 0x40000, TakeOwnership 0x80000, GENERIC_WRITE/ALL 0x40000000/0x10000000.
    $mascaraEscrita = 0x2 -bor 0x4 -bor 0x10 -bor 0x40 -bor 0x100 -bor 0x10000 -bor 0x40000 -bor 0x80000 -bor 0x40000000 -bor 0x10000000
    foreach ($r in @($Regras)) {
        if ("$($r.Tipo)" -ne 'Allow') { continue }
        if ($Script:SidsAmplos -contains "$($r.Sid)" -and (([int64]$r.Direitos) -band $mascaraEscrita)) {
            $motivos += ('grupo amplo {0} com direito de gravação (0x{1:X})' -f $r.Sid, [int64]$r.Direitos)
        }
    }
    return [pscustomobject]@{ Controlada = ($motivos.Count -eq 0); Motivos = $motivos }
}

function Test-PastaControlada {
    <# Lê dono e ACL (por SID, independente de idioma) e delega a decisão. $null = não verificável. #>
    param([Parameter(Mandatory = $true)][string]$Caminho)
    try {
        $acl = Get-Acl -LiteralPath $Caminho -ErrorAction Stop
        $dono = $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value
        $regras = @($acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]) | ForEach-Object {
            [pscustomobject]@{ Sid = $_.IdentityReference.Value; Direitos = [int64]$_.FileSystemRights; Tipo = "$($_.AccessControlType)" } })
        return (Get-DecisaoPastaControlada -DonoSid $dono -Regras $regras)
    } catch {
        return [pscustomobject]@{ Controlada = $null; Motivos = @("ACL não verificável: $($_.Exception.Message)") }
    }
}

function Set-AclPastaControlada {
    <#
      7.4.0 — aplica ACL protegida (sem herança) numa pasta RECÉM-CRIADA pela
      própria ferramenta em %ProgramData%: SYSTEM e Administradores controle
      total, Usuários somente leitura. Só é chamada em processo elevado.
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho)
    $acl = New-Object System.Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    $heranca = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
    $prop = [System.Security.AccessControl.PropagationFlags]::None
    foreach ($par in @(@('S-1-5-18', 'FullControl'), @('S-1-5-32-544', 'FullControl'), @('S-1-5-32-545', 'ReadAndExecute'))) {
        $sid = New-Object System.Security.Principal.SecurityIdentifier($par[0])
        $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($sid, $par[1], $heranca, $prop, 'Allow')))
    }
    $acl.SetOwner((New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')))
    Set-Acl -LiteralPath $Caminho -AclObject $acl -ErrorAction Stop
}

function Initialize-PastaProgramData {
    <#
      Cria %ProgramData%\Manutencao-Windows\<Subpasta> com validação de cadeia
      (New-DiretorioSeguro). Pastas criadas AGORA por processo elevado recebem
      ACL protegida; pastas preexistentes não são alteradas, só verificadas.
      Retorna o caminho ou $null.
    #>
    param([Parameter(Mandatory = $true)][string]$Subpasta)
    $raiz = Join-Path $env:ProgramData 'Manutencao-Windows'
    $alvo = Join-Path $raiz $Subpasta
    foreach ($p in @($raiz, $alvo)) {
        $existia = Test-Path -LiteralPath $p
        if (-not (New-DiretorioSeguro -Caminho $p -Rotulo 'Pasta da ferramenta em ProgramData')) { return $null }
        if (-not $existia -and (Test-Administrator)) {
            try { Set-AclPastaControlada -Caminho $p; Write-Log "ACL protegida aplicada (SYSTEM/Administradores; Usuários leitura): $p" 'DETAL' -SemConsole }
            catch { Write-Log ("Não foi possível proteger a ACL de {0}: {1}" -f $p, (Get-ErroDescricao $_)) 'AVISO' }
        }
    }
    return $alvo
}

function Start-Logging {
    param($Config, $Ambiente)

    $stamp = $Script:Estado.Inicio.ToString('yyyy-MM-dd_HHmmss')
    $nome  = 'Manutencao_Windows_{0}_{1}.log' -f $stamp, $Script:Estado.RunId

    $candidatos = @((Get-PastaLogPadrao -Config $Config),
                    (Join-Path $env:ProgramData 'Manutencao-Windows\Logs'),
                    $env:TEMP) | Where-Object { $_ } | Select-Object -Unique

    $primeiro = $true
    foreach ($destino in $candidatos) {
        try {
            $dn = Get-CaminhoNormalizado $destino
            if (-not $dn -or (Test-CaminhoCritico $dn)) { $primeiro = $false; continue }
            $folha = Split-Path $dn -Leaf
            if (($Script:PastasPessoais -icontains $folha) -and ($folha -inotin @('Downloads'))) { $primeiro = $false; continue }

            # Ancestrais validados ANTES de criar (item 10). A pasta padrão em
            # ProgramData é criada com ACL protegida quando o processo é elevado.
            $pdLogs = Get-CaminhoNormalizado (Join-Path $env:ProgramData 'Manutencao-Windows\Logs')
            if ($pdLogs -and ($dn -ieq $pdLogs)) {
                if (-not (Initialize-PastaProgramData -Subpasta 'Logs')) { $primeiro = $false; continue }
            } elseif (-not (New-DiretorioSeguro -Caminho $dn -Rotulo 'Pasta de logs')) { $primeiro = $false; continue }

            $arquivo = Join-Path $dn $nome
            New-Item -ItemType File -Path $arquivo -Force -ErrorAction Stop | Out-Null
            $Script:Estado.LogFile = $arquivo
            $Script:Estado.PastaLogEfetiva = $dn
            break
        } catch { $primeiro = $false; continue }
        finally { }
    }

    # 7.2.1 — -LogPath explícito em Corporativo é contrato, não sugestão: se o
    # caminho pedido não pôde ser usado, o administrador precisa saber, em vez
    # de o log aparecer silenciosamente em outro lugar.
    if ($LogPath -and $Script:Estado.ModoEfetivo -eq 'Corporativo') {
        $pedido = Get-CaminhoNormalizado $LogPath
        if (-not $Script:Estado.PastaLogEfetiva -or ($Script:Estado.PastaLogEfetiva -ine $pedido)) {
            Write-Host ("  [ERRO] -LogPath '{0}' não pôde ser usado com segurança e o modo Corporativo não troca de destino silenciosamente." -f $LogPath) -ForegroundColor Red
            $Script:Estado.LogIndisponivel = $true
        }
    }

    if (-not $Script:Estado.LogFile -and $Script:Estado.ModoEfetivo -eq 'Corporativo') {
        # Fail-closed: sem log não há auditoria, e sem auditoria não se opera.
        Write-Host '  [ERRO] Não foi possível criar o log em nenhum destino seguro. Execução abortada (modo Corporativo).' -ForegroundColor Red
        $Script:Estado.LogIndisponivel = $true
    }

    # 7.4.0 — local controlado: registra se a pasta do log está sob controle
    # administrativo. Interativo usa Downloads do próprio operador (documentado);
    # no Corporativo, pasta gravável por usuários comuns vira AVISO e evidência.
    $controle = $null
    if ($Script:Estado.PastaLogEfetiva) {
        $controle = Test-PastaControlada -Caminho $Script:Estado.PastaLogEfetiva
        $Script:Estado.PastaLogControlada = $controle.Controlada
    }

    $cab = @(
        '=============================================================================='
        (' {0} v{1} — RELATÓRIO DE EXECUÇÃO' -f $Script:AppNome, $Script:Versao)
        '=============================================================================='
        (' RunId ..............: {0}' -f $Script:Estado.RunId)
        (' Versão .............: {0}' -f $Script:Versao)
        (' Início .............: {0}' -f $Script:Estado.Inicio.ToString('dd/MM/yyyy HH:mm:ss'))
        (' Modo ...............: {0}{1}' -f $Script:Estado.ModoEfetivo, $(if ($Script:Estado.Simulacao) { ' + SIMULAÇÃO (nada será alterado)' } else { '' }))
        (' Interface ..........: {0}' -f $Interface)
        (' Computador .........: {0}' -f $Ambiente.Computador)
        (' Contexto execução ..: {0}' -f $(if ("$($Ambiente.ContaExecucao)") { $Ambiente.ContaExecucao } else { 'não identificado (token do processo indisponível)' }))
        (' SID do contexto ....: {0}' -f $Ambiente.UsuarioSID)
        (' Windows ............: {0}' -f $Ambiente.SO)
        (' Versão do SO .......: {0} (build {1}) — {2}' -f $Ambiente.Versao, $Ambiente.Build, $Ambiente.Arquitetura)
        (' Geração ............: {0}' -f $Ambiente.Geracao)
        (' Ingresso ...........: {0}' -f $Ambiente.TipoIngresso)
        (' Papel da máquina ...: {0}' -f $Ambiente.PapelMaquinaTexto)
        (' Ambiente provável ..: {0}' -f $Ambiente.PerfilAmbiente)
        (' PowerShell .........: {0} ({1})' -f $Ambiente.PSVersao, $Ambiente.PSEdicao)
        (' Privilégios ........: {0}' -f $(if ($Ambiente.Administrador) { 'Administrador (elevado)' } else { 'Padrão — SEM elevação' }))
        (' Sessões ativas .....: {0}' -f $Ambiente.SessoesResumo)
        (' Configuração .......: {0}' -f $Script:Estado.ConfigOrigem)
        (' Config degradada ...: {0}' -f $Script:Estado.ConfigDegradada)
        (' Destrutivo travado .: {0}' -f $Script:Estado.DestrutivoBloqueado)
        (' Dias de inatividade : {0}' -f $Config.DiasInatividade)
        (' Exclusão de contas .: {0}' -f $(if (-not $Config.ExcluirContasLocais) { 'BLOQUEADA (trava global ExcluirContasLocais=false — vale para TODAS as políticas)' }
                                           elseif ($Config.ExcluirInativos365SemBackup) { 'DESTRAVADA: seleção assistida E política automática >365 dias sem backup' }
                                           else { 'DESTRAVADA somente para seleção assistida (política automática desligada)' }))
        (' Log ................: {0}' -f $Script:Estado.LogFile)
        (' Pasta controlada ...: {0}' -f $(if ($null -eq $Script:Estado.PastaLogControlada) { 'não verificada' }
                                           elseif ($Script:Estado.PastaLogControlada) { 'SIM (dono administrativo, sem gravação por grupos amplos)' }
                                           else { 'NÃO — ' + (@($controle.Motivos) -join '; ') }))
        '=============================================================================='
        ' Privacidade: registra caminhos, operações, status, tamanhos, SIDs e erros.'
        ' Não registra senhas, cookies, tokens, histórico ou conteúdo de arquivos.'
        '=============================================================================='
    )
    if ($Script:Estado.LogFile) {
        # 1) cabeçalho grava com Set-Content...
        try { Set-Content -LiteralPath $Script:Estado.LogFile -Value ($cab -join "`r`n") -Encoding UTF8 -ErrorAction Stop } catch { }
        # 2) ...e SÓ ENTÃO a retenção roda, para que suas mensagens (que usam
        #    Add-Content) não sejam sobrescritas pelo cabeçalho.
        if ($Script:Estado.PastaLogEfetiva) {
            Invoke-RetencaoLogs -Pasta $Script:Estado.PastaLogEfetiva -Dias $Config.RetencaoLogsDias
        }
        if ($Script:Estado.ModoEfetivo -eq 'Corporativo' -and $Script:Estado.PastaLogControlada -ne $true) {
            Write-Log ('Pasta de log NÃO controlada (usuários comuns podem gravar ou o dono não é administrativo): {0}. Ajuste a ACL ou use -LogPath para uma pasta protegida.' -f $Script:Estado.PastaLogEfetiva) 'AVISO' -SemConsole
        }
    }
}

function Get-CorParaFundo {
    <#
      PURA (rc3): ajusta uma cor de texto ao FUNDO do console. Só age em fundo
      CLARO (luminância relativa > 0,4 na paleta Campbell, padrão do conhost:
      White, Gray, Yellow, Cyan, Green). Regra (WCAG 2.x, texto normal):
      a cor final precisa de 4,5:1 contra o fundo — mantém a cor se já
      atinge; senão tenta a variante escura (Green->DarkGreen, Red->DarkRed...;
      para Cyan, também DarkBlue); senão usa a cor PADRÃO do tema ('Padrao' =
      sem -ForegroundColor). Ex.: Yellow sobre White (1,03:1) -> 'Padrao';
      Red sobre White (3,44:1) -> DarkRed (5,42:1); Cyan -> DarkBlue (7,33:1).
      Fundo escuro: nada muda. O estado continua no marcador textual ([OK],
      [AVISO], [FALHA]...): a cor só reforça.
      Limites: calculado com a paleta Campbell (paleta personalizada pode
      diferir); no Windows Terminal o fundo do esquema não é exposto ao
      console (o índice de fundo continua Black) e vale a paleta do terminal.
    #>
    param([string]$Cor, [string]$Fundo)
    if (-not $Cor -or $Cor -eq 'Padrao') { return $Cor }
    # paleta Campbell (RGB)
    $pal = @{ Black = @(12, 12, 12); DarkBlue = @(0, 55, 218); DarkGreen = @(19, 161, 14); DarkCyan = @(58, 150, 221); DarkRed = @(197, 15, 31); DarkMagenta = @(136, 23, 152); DarkYellow = @(193, 156, 0); Gray = @(204, 204, 204)
              DarkGray = @(118, 118, 118); Blue = @(59, 120, 255); Green = @(22, 198, 12); Cyan = @(97, 214, 214); Red = @(231, 72, 86); Magenta = @(180, 0, 158); Yellow = @(249, 241, 165); White = @(242, 242, 242) }
    if (-not $Fundo -or -not $pal.ContainsKey($Fundo) -or -not $pal.ContainsKey($Cor)) { return $Cor }
    $lum = { param($rgb) $v = foreach ($x in $rgb) { $c = $x / 255.0; if ($c -le 0.03928) { $c / 12.92 } else { [Math]::Pow(($c + 0.055) / 1.055, 2.4) } }
             0.2126 * $v[0] + 0.7152 * $v[1] + 0.0722 * $v[2] }
    $lf = & $lum $pal[$Fundo]
    if ($lf -le 0.4) { return $Cor }
    $escura = @{ Green = @('DarkGreen'); Yellow = @('DarkYellow'); Red = @('DarkRed'); Cyan = @('DarkCyan', 'DarkBlue'); DarkCyan = @('DarkBlue')
                 Blue = @('DarkBlue'); Magenta = @('DarkMagenta'); White = @('Gray', 'DarkGray'); Gray = @('DarkGray') }
    $candidatas = @($Cor) + @($(if ($escura.ContainsKey($Cor)) { $escura[$Cor] }))
    foreach ($k in $candidatas) {
        $lc = & $lum $pal[$k]
        if ((([Math]::Max($lc, $lf) + 0.05) / ([Math]::Min($lc, $lf) + 0.05)) -ge 4.5) { return $k }
    }
    return 'Padrao'
}

function Get-FundoConsole {
    <# Cor de fundo atual do console ('' quando não há console: saída redirecionada, ISE, serviço). #>
    try { return "$($Host.UI.RawUI.BackgroundColor)" } catch { return '' }
}

# 7.5 — paletas CONHECIDAS (RGB por nome de cor do console) usadas para validar
# o contraste nos modos Claro/Escuro. Nomes do Windows Terminal mapeados para os
# do console: black->Black, red->DarkRed, green->DarkGreen, yellow->DarkYellow,
# blue->DarkBlue, purple->DarkMagenta, cyan->DarkCyan, white->Gray,
# brightBlack->DarkGray, bright*->Red/Green/Yellow/Blue/Magenta/Cyan/White.
$Script:PaletasConhecidas = @{
    Campbell = @{ Tipo = 'Escuro'; Fundo = @(12, 12, 12); Cores = @{ Black = @(12, 12, 12); DarkBlue = @(0, 55, 218); DarkGreen = @(19, 161, 14); DarkCyan = @(58, 150, 221); DarkRed = @(197, 15, 31); DarkMagenta = @(136, 23, 152); DarkYellow = @(193, 156, 0); Gray = @(204, 204, 204)
                                                           DarkGray = @(118, 118, 118); Blue = @(59, 120, 255); Green = @(22, 198, 12); Cyan = @(97, 214, 214); Red = @(231, 72, 86); Magenta = @(180, 0, 158); Yellow = @(249, 241, 165); White = @(242, 242, 242) } }
    CampbellPowershell = @{ Tipo = 'Escuro'; Fundo = @(1, 36, 86); Cores = $null }   # mesma paleta Campbell, fundo azul do PowerShell
    OneHalfDark = @{ Tipo = 'Escuro'; Fundo = @(40, 44, 52); Cores = @{ Black = @(40, 44, 52); DarkRed = @(224, 108, 117); DarkGreen = @(152, 195, 121); DarkYellow = @(229, 192, 123); DarkBlue = @(97, 175, 239); DarkMagenta = @(198, 120, 221); DarkCyan = @(86, 182, 194); Gray = @(220, 223, 228)
                                                              DarkGray = @(90, 99, 116); Red = @(224, 108, 117); Green = @(152, 195, 121); Yellow = @(229, 192, 123); Blue = @(97, 175, 239); Magenta = @(198, 120, 221); Cyan = @(86, 182, 194); White = @(220, 223, 228) } }
    TangoDark = @{ Tipo = 'Escuro'; Fundo = @(0, 0, 0); Cores = @{ Black = @(0, 0, 0); DarkRed = @(204, 0, 0); DarkGreen = @(78, 154, 6); DarkYellow = @(196, 160, 0); DarkBlue = @(52, 101, 164); DarkMagenta = @(117, 80, 123); DarkCyan = @(6, 152, 154); Gray = @(211, 215, 207)
                                                        DarkGray = @(85, 87, 83); Red = @(239, 41, 41); Green = @(138, 226, 52); Yellow = @(252, 233, 79); Blue = @(114, 159, 207); Magenta = @(173, 127, 168); Cyan = @(52, 226, 226); White = @(238, 238, 236) } }
    Vintage = @{ Tipo = 'Escuro'; Fundo = @(0, 0, 0); Cores = @{ Black = @(0, 0, 0); DarkRed = @(128, 0, 0); DarkGreen = @(0, 128, 0); DarkYellow = @(128, 128, 0); DarkBlue = @(0, 0, 128); DarkMagenta = @(128, 0, 128); DarkCyan = @(0, 128, 128); Gray = @(192, 192, 192)
                                                     DarkGray = @(128, 128, 128); Red = @(255, 0, 0); Green = @(0, 255, 0); Yellow = @(255, 255, 0); Blue = @(0, 0, 255); Magenta = @(255, 0, 255); Cyan = @(0, 255, 255); White = @(255, 255, 255) } }
    OneHalfLight = @{ Tipo = 'Claro'; Fundo = @(250, 250, 250); Cores = @{ Black = @(56, 58, 66); DarkRed = @(228, 86, 73); DarkGreen = @(80, 161, 79); DarkYellow = @(193, 131, 1); DarkBlue = @(1, 132, 188); DarkMagenta = @(166, 38, 164); DarkCyan = @(9, 151, 179); Gray = @(250, 250, 250)
                                                               DarkGray = @(79, 82, 93); Red = @(223, 108, 117); Green = @(152, 195, 121); Yellow = @(228, 192, 122); Blue = @(97, 175, 239); Magenta = @(197, 119, 221); Cyan = @(86, 181, 193); White = @(255, 255, 255) } }
    TangoLight = @{ Tipo = 'Claro'; Fundo = @(255, 255, 255); Cores = $null }      # mesma paleta Tango, fundo branco
    CampbellClaro = @{ Tipo = 'Claro'; Fundo = @(242, 242, 242); Cores = $null }   # conhost Campbell com fundo White
}

function Get-RazaoContraste {
    <# PURA (7.5): razão de contraste WCAG 2.x entre duas cores RGB (1:1 a 21:1). #>
    param([int[]]$Rgb1, [int[]]$Rgb2)
    $lum = { param($rgb) $v = foreach ($x in $rgb) { $c = $x / 255.0; if ($c -le 0.03928) { $c / 12.92 } else { [Math]::Pow(($c + 0.055) / 1.055, 2.4) } }
             0.2126 * $v[0] + 0.7152 * $v[1] + 0.0722 * $v[2] }
    $a = & $lum $Rgb1; $b = & $lum $Rgb2
    return (([Math]::Max($a, $b) + 0.05) / ([Math]::Min($a, $b) + 0.05))
}

function Get-MapaCores {
    <#
      PURA (7.5): cor pedida -> cor com contraste >= 4,5:1 (WCAG 1.4.3) ou a cor
      PADRÃO do tema ('Padrao'). Nunca altera o terminal: só escolhe qual cor
      pedir ao Write-Host.
        Auto      com a paleta EFETIVA lida do console (-Paleta e -Fundo): valida
                  contra ela; sem paleta verificável (ex.: Windows Terminal) =>
                  sem cores (a cor padrão do tema; os marcadores textuais
                  indicam o estado);
        Escuro    valida contra TODAS as paletas escuras conhecidas (e a efetiva,
                  se houver);
        Claro     idem com as paletas claras (ex.: One Half Light, #FAFAFA);
        SemCores  nenhuma cor.
      Para cada cor tenta ela mesma e variantes (mais escuras/claras); nenhuma
      passa em todas as paletas-alvo => 'Padrao'.
    #>
    param([ValidateSet('Auto', 'Claro', 'Escuro', 'SemCores')][string]$Modo = 'Auto', [hashtable]$Paleta = $null, [string]$Fundo = '',
          [hashtable]$Paletas = $Script:PaletasConhecidas, [double]$Minimo = 4.5)
    $nomes = @('Black', 'DarkBlue', 'DarkGreen', 'DarkCyan', 'DarkRed', 'DarkMagenta', 'DarkYellow', 'Gray', 'DarkGray', 'Blue', 'Green', 'Cyan', 'Red', 'Magenta', 'Yellow', 'White')
    $variantes = @{ Green = @('DarkGreen'); Yellow = @('DarkYellow'); Red = @('DarkRed'); Cyan = @('DarkCyan', 'DarkBlue'); Blue = @('DarkBlue', 'Cyan'); Magenta = @('DarkMagenta')
                    White = @('Gray', 'DarkGray', 'Black'); Gray = @('White', 'DarkGray', 'Black'); DarkGray = @('Gray', 'Black'); DarkGreen = @('Green'); DarkYellow = @('Yellow'); DarkRed = @('Red')
                    DarkCyan = @('Cyan', 'DarkBlue'); DarkBlue = @('Blue', 'Cyan'); DarkMagenta = @('Magenta'); Black = @('DarkGray', 'Gray') }
    $mapa = @{}
    $sem = { param($Motivo) foreach ($n in $nomes) { $mapa[$n] = 'Padrao' }; [pscustomobject]@{ Modo = $Modo; Efetivo = 'SemCores'; Mapa = $mapa; Motivo = $Motivo; Alvos = @() } }
    if ($Modo -eq 'SemCores') { return (& $sem 'TemaCores=SemCores: nenhuma cor aplicada') }
    $alvos = New-Object System.Collections.ArrayList
    $temReal = ($Paleta -and $Fundo -and $Paleta.ContainsKey($Fundo) -and $Paleta.Count -ge 16)
    if ($temReal) { [void]$alvos.Add([pscustomobject]@{ Nome = 'paleta efetiva do console'; Cores = $Paleta; Fundo = $Paleta[$Fundo] }) }
    if ($Modo -eq 'Auto' -and -not $temReal) { return (& $sem 'paleta do terminal não verificável (ex.: Windows Terminal, saída redirecionada): cor padrão do tema; o estado está nos marcadores textuais — use TemaCores=Claro/Escuro para forçar') }
    if ($Modo -in @('Claro', 'Escuro')) {
        foreach ($k in @($Paletas.Keys | Sort-Object)) {
            $p = $Paletas[$k]
            if ($p.Tipo -ne $Modo) { continue }
            $cores = $p.Cores
            if (-not $cores) { $cores = $(if ($k -like 'Tango*') { $Paletas['TangoDark'].Cores } else { $Paletas['Campbell'].Cores }) }
            [void]$alvos.Add([pscustomobject]@{ Nome = $k; Cores = $cores; Fundo = $p.Fundo })
        }
    }
    foreach ($n in $nomes) {
        $escolha = 'Padrao'
        foreach ($cand in @($n) + @($variantes[$n])) {
            $ok = $true
            foreach ($a in $alvos) {
                $rgb = $a.Cores[$cand]
                if (-not $rgb -or (Get-RazaoContraste -Rgb1 $rgb -Rgb2 $a.Fundo) -lt $Minimo) { $ok = $false; break }
            }
            if ($ok) { $escolha = $cand; break }
        }
        $mapa[$n] = $escolha
    }
    $mot = if ($Modo -eq 'Auto') { 'paleta efetiva do console verificada (fundo {0}); cores com contraste >= {1}:1' -f $Fundo, $Minimo }
           else { 'modo {0}: cores válidas (>= {1}:1) em todas as paletas {2} conhecidas{3}' -f $Modo, $Minimo, $Modo.ToLowerInvariant(), $(if ($temReal) { ' e na efetiva' } else { '' }) }
    return [pscustomobject]@{ Modo = $Modo; Efetivo = $(if ($Modo -eq 'Auto') { 'Paleta' } else { $Modo }); Mapa = $mapa; Motivo = $mot; Alvos = @($alvos | ForEach-Object { $_.Nome }) }
}

function Read-PaletaConsole {
    <#
      EFEITO (LEITURA; 7.5): paleta EFETIVA do console clássico (conhost) via
      GetConsoleScreenBufferInfoEx — só leitura; nunca SetConsole*, nunca muda
      cor, fonte ou Registro. Windows Terminal/VS Code não expõem o esquema ao
      console (a API devolve a tabela interna do ConPTY): => $null.
    #>
    if ($env:WT_SESSION -or $env:TERM_PROGRAM) { return $null }
    try {
        if (-not ('MW75.PaletaConsole' -as [type])) {
            Add-Type -ErrorAction Stop -TypeDefinition @'
using System; using System.Runtime.InteropServices;
namespace MW75 { public static class PaletaConsole {
  [StructLayout(LayoutKind.Sequential)] public struct COORD { public short X; public short Y; }
  [StructLayout(LayoutKind.Sequential)] public struct SMALL_RECT { public short Left; public short Top; public short Right; public short Bottom; }
  [StructLayout(LayoutKind.Sequential)] public struct INFOEX { public int cbSize; public COORD dwSize; public COORD dwCursorPosition; public ushort wAttributes; public SMALL_RECT srWindow; public COORD dwMaximumWindowSize; public ushort wPopupAttributes; [MarshalAs(UnmanagedType.Bool)] public bool bFullscreenSupported; [MarshalAs(UnmanagedType.ByValArray, SizeConst = 16)] public uint[] ColorTable; }
  [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr GetStdHandle(int n);
  [DllImport("kernel32.dll", SetLastError = true)] static extern bool GetConsoleScreenBufferInfoEx(IntPtr h, ref INFOEX i);
  public static uint[] Ler(out int atributos) { INFOEX i = new INFOEX(); i.cbSize = Marshal.SizeOf(typeof(INFOEX)); atributos = -1; if (!GetConsoleScreenBufferInfoEx(GetStdHandle(-11), ref i)) return null; atributos = i.wAttributes; return i.ColorTable; }
} }
'@
        }
        $at = 0
        $tab = [MW75.PaletaConsole]::Ler([ref]$at)
        if (-not $tab -or $tab.Count -ne 16 -or $at -lt 0) { return $null }
        $pal = @{}
        for ($i = 0; $i -lt 16; $i++) { $v = [uint32]$tab[$i]; $pal["$([ConsoleColor]$i)"] = @([int]($v -band 0xFF), [int](($v -shr 8) -band 0xFF), [int](($v -shr 16) -band 0xFF)) }
        return [pscustomobject]@{ Paleta = $pal; Fundo = "$([ConsoleColor](($at -shr 4) -band 0xF))"; Origem = 'conhost (GetConsoleScreenBufferInfoEx, leitura)' }
    } catch { return $null }
}

function Initialize-TemaCores {
    <# 7.5 — mapa de cores da execução (na inicialização e ao trocar o tema em Configurações). NO_COLOR vence. Nunca altera o terminal. #>
    $modo = if ($Script:Config -and $Script:Config.TemaCores) { "$($Script:Config.TemaCores)" } else { 'Auto' }
    if ($env:NO_COLOR) { $modo = 'SemCores' }
    $p = $null
    if ($modo -ne 'SemCores' -and -not $Silencioso) { $p = Read-PaletaConsole }
    $Script:Estado.TemaCores = Get-MapaCores -Modo $modo -Paleta $(if ($p) { $p.Paleta } else { $null }) -Fundo $(if ($p) { $p.Fundo } else { '' })
    $Script:Estado.TelaAscii = [bool](Test-TelaAscii)   # 7.8 — recurso ASCII dos símbolos da tela
    Write-Log ('Cores da tela: {0} — {1}{2}' -f $Script:Estado.TemaCores.Efetivo, $Script:Estado.TemaCores.Motivo, $(if ($Script:Estado.TelaAscii) { ' | símbolos em ASCII' } else { '' })) 'DETAL' -SemConsole
}

function Write-Host {
    <#
      rc3 — ADAPTADOR DE COR do console. Encaminha tudo para o cmdlet
      Microsoft.PowerShell.Utility\Write-Host; só troca -ForegroundColor pela
      cor legível no fundo atual (Get-CorParaFundo): em fundo claro, a
      variante escura com contraste >= 3:1 ou a cor padrão do tema; em fundo
      escuro nada muda. Cobre todas as telas (painel, confirmações, tabelas,
      relatórios) sem mudar cada chamada. Não altera paleta, Registro nem
      configurações do console.
      NO_COLOR (convenção no-color.org): com a variável de ambiente definida e
      não vazia, NENHUMA cor é aplicada — todo texto sai na cor do tema. Útil
      onde o fundo não é visível ao script (ex.: Windows Terminal com esquema
      claro). O estado continua nos marcadores textuais.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, ValueFromPipeline = $true)][object]$Object,
        [switch]$NoNewline,
        [object]$Separator,
        [System.ConsoleColor]$ForegroundColor,
        [System.ConsoleColor]$BackgroundColor
    )
    begin { $fundo = Get-FundoConsole; $tema = $Script:Estado.TemaCores }
    process {
        $p = @{}; foreach ($k in $PSBoundParameters.Keys) { $p[$k] = $PSBoundParameters[$k] }
        if ($env:NO_COLOR) { [void]$p.Remove('ForegroundColor'); [void]$p.Remove('BackgroundColor') }
        # 7.5 — mapa validado (Initialize-TemaCores): contraste >= 4,5:1 contra a paleta
        # EFETIVA ou a cor padrão do tema; paleta não verificável => sem cores.
        if ($tema -and $tema.Mapa) {
            if ($tema.Efetivo -eq 'SemCores') { [void]$p.Remove('BackgroundColor') }
            if ($p.ContainsKey('ForegroundColor')) {
                $c = $tema.Mapa["$ForegroundColor"]
                if (-not $c -or $c -eq 'Padrao') { [void]$p.Remove('ForegroundColor') } else { $p['ForegroundColor'] = [System.ConsoleColor]$c }
            }
            Microsoft.PowerShell.Utility\Write-Host @p
            return
        }
        if ($p.ContainsKey('ForegroundColor')) {
            $c = Get-CorParaFundo -Cor "$ForegroundColor" -Fundo $(if ($p.ContainsKey('BackgroundColor')) { "$BackgroundColor" } else { $fundo })
            if (-not $c -or $c -eq 'Padrao') { [void]$p.Remove('ForegroundColor') } else { $p['ForegroundColor'] = [System.ConsoleColor]$c }
        }
        Microsoft.PowerShell.Utility\Write-Host @p
    }
}

function Write-Log {
    param(
        [Parameter(Mandatory = $true)][string]$Mensagem,
        [ValidateSet('DETAL', 'INFO', 'OK', 'AVISO', 'ERRO', 'SKIP', 'SIM')][string]$Nivel = 'INFO',
        [switch]$SemConsole
    )
    $linha = '{0} [{1,-5}] {2}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $Nivel, $Mensagem

    if ($Script:Estado.LogFile) {
        $gravar = ($Nivel -ne 'DETAL') -or ($Script:Config -and $Script:Config.DetalharItensNoLog)
        if ($gravar) {
            try {
                Add-Content -LiteralPath $Script:Estado.LogFile -Value $linha -Encoding UTF8 -ErrorAction Stop
                $limiteMB = if ($Script:Config) { $Script:Config.LimiteDetalhamentoLogMB } else { 0 }
                if ($limiteMB -gt 0 -and (($Script:Stats.ArquivosAnalisados % 500) -eq 0)) {
                    $tam = (Get-Item -LiteralPath $Script:Estado.LogFile -ErrorAction SilentlyContinue).Length
                    if ($tam -gt ($limiteMB * 1MB) -and $Script:Config.DetalharItensNoLog) {
                        $Script:Config.DetalharItensNoLog = $false
                        Add-Content -LiteralPath $Script:Estado.LogFile -Encoding UTF8 -ErrorAction SilentlyContinue `
                            -Value '*** Limite de tamanho atingido: detalhamento item a item desativado; totais e erros continuam sendo registrados. ***'
                    }
                }
            } catch { }
        }
    }

    switch ($Nivel) {
        'ERRO'  { $Script:Stats.Erros++;  if ($Script:Mensagens.Erros.Count  -lt 50) { $Script:Mensagens.Erros  += $Mensagem } }
        'AVISO' { $Script:Stats.Avisos++; if ($Script:Mensagens.Avisos.Count -lt 50) { $Script:Mensagens.Avisos += $Mensagem } }
        'SKIP'  { $Script:Stats.OperacoesIgnoradas++ }
    }

    if (-not $SemConsole -and -not $Silencioso -and $Nivel -ne 'DETAL') {
        $cor = switch ($Nivel) {
            'OK'    { 'Green' }  'AVISO' { 'Yellow' } 'ERRO' { 'Red' }
            'SKIP'  { 'DarkGray' } 'SIM' { 'Cyan' }   default { $null }   # rc3: INFO na cor do tema (legível em tema claro)
        }
        if ($cor) { Write-Host ('  [{0}] {1}' -f $Nivel, $Mensagem) -ForegroundColor $cor } else { Write-Host ('  [{0}] {1}' -f $Nivel, $Mensagem) }
    }
}

function Write-Titulo {
    param([string]$Texto)
    $linha = '=' * 74
    if (-not $Silencioso) {
        Write-Host ''
        Write-Host "  $linha" -ForegroundColor Cyan
        Write-Host "   $Texto"  -ForegroundColor Cyan
        Write-Host "  $linha" -ForegroundColor Cyan
    }
    if ($Script:Estado.LogFile) {
        try { Add-Content -LiteralPath $Script:Estado.LogFile -Value ("`r`n$linha`r`n  $Texto`r`n$linha") -Encoding UTF8 -ErrorAction Stop } catch { }
    }
}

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
        foreach ($t in @($out, $err)) { try { Remove-Item -LiteralPath $t -Force -ErrorAction Stop } catch { } }
    }
    Write-Log ("{0}: fim — código {1}, {2:N1}s{3}" -f $Rotulo, $res.Codigo, $res.DuracaoSegundos,
               $(if ($res.ErroInicializacao) { " | erro de inicialização: $($res.ErroInicializacao)" } else { '' })) 'INFO'
    return [pscustomobject]$res
}

$Script:MutexManutencao = $null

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

function Exit-BloqueioManutencao {
    if ($Script:MutexManutencao) {
        try { $Script:MutexManutencao.ReleaseMutex() } catch { }
        try { $Script:MutexManutencao.Dispose() } catch { }
        $Script:MutexManutencao = $null
    }
}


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
    } catch { }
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
        if ($encAnterior) { try { [Console]::OutputEncoding = $encAnterior } catch { } }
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
