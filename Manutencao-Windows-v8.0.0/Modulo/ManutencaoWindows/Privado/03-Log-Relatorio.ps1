# Manutenção Windows Unificada — módulo ManutencaoWindows
# 03-Log-Relatorio
# 8.0.0 — divisão por tamanho (partes com até 600 linhas): 8 função(ões) foram para 03c-Tema-Cores.ps1, com o mesmo texto.
# 8.0.0 — divisão por tamanho (partes com até 600 linhas): 14 função(ões) foram para 03b-Execucao-Status.ps1, com o mesmo texto.
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 3 — LOG E RELATÓRIO
# =============================================================================

<#
Pasta Downloads do operador: a do Registro (User Shell Folders, com as variáveis expandidas) quando existe;
senão %USERPROFILE%\Downloads. Só resolve o caminho: nunca cria pasta.
#>
function Get-DownloadsFolder {
    $chave = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
    $guid  = '{374DE290-123F-4565-9164-39C4925E467B}'
    try {
        $raw = (Get-ItemProperty -Path $chave -Name $guid -ErrorAction Stop).$guid
        $p = [Environment]::ExpandEnvironmentVariables($raw)
        if ($p -and (Test-Path -LiteralPath $p)) { return $p }
    } catch { <# pasta Downloads do Registro ilegível: usa o caminho padrão abaixo #> }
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
            Where-Object { $_.Name -match '^Manutencao_Windows_.+\.(log|json|html|csv)(\.tmp)?$' -and $_.LastWriteTime -lt $limite })   # 8.0.0: + CSV da opção 18
    } catch { return }

    if ($candidatos.Count -eq 0) { return }

    if ($Script:Estado.Simulacao -or $Script:Estado.ModoEfetivo -in @('Auditoria', 'Simulacao')) {
        Write-Log ("[SIMULAÇÃO] Retenção: {0} log(s)/relatório(s) com mais de {1} dias seriam removidos (nada foi apagado)." -f $candidatos.Count, $Dias) 'SIM' -SemConsole
        return
    }

    $removidos = 0
    foreach ($c in $candidatos) {
        try { Remove-Item -LiteralPath $c.FullName -Force -ErrorAction Stop; $removidos++ } catch { <# log antigo em uso ou protegido: fica para a próxima retenção #> }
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

<#
EFEITO (disco): abre o log da execução. Tenta, em ordem, a pasta configurada (ou a padrão), ProgramData\Manutencao-Windows\Logs
e o TEMP, validando os ancestrais antes de criar; grava o cabeçalho e só então aplica a retenção dos logs antigos.
Sem pasta utilizável, marca LogIndisponivel (fail-closed: sem auditoria não se opera).
#>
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
        ' Regras de perfis ...: Local >180 dias · AD >9 meses · Local >365 dias (períodos fixos)'
        # 7.3.4 — sem travas de configuração e sem backup: só a trava destrutiva da execução bloqueia
        (' Exclusão de perfis .: {0}' -f $(if ($Script:Estado.DestrutivoBloqueado) { 'BLOQUEADA nesta execução (operações destrutivas travadas)' }
                                           else { 'SEM TRAVAS e SEM BACKUP — só por opção/tarefa explícita, com plano, confirmação e revalidação; Entra ID sempre preservado' }))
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
        try { Set-Content -LiteralPath $Script:Estado.LogFile -Value ($cab -join "`r`n") -Encoding UTF8 -ErrorAction Stop } catch { <# log não gravável (pasta protegida ou disco cheio): a execução segue só no console #> }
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

<#
EFEITO (log e console): registra a linha "data [NÍVEL] mensagem" no log da execução (DETAL só com DetalharItensNoLog),
conta erros, avisos e operações ignoradas e mostra a linha no console na cor do nível (exceto DETAL, -SemConsole e Silencioso).
Falha ao gravar o log nunca derruba a execução.
#>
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
            } catch { <# log não gravável: a linha ainda sai no console; o log nunca derruba a execução #> }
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

<#
EFEITO (console e log): título de seção entre linhas de "=", no console (exceto Silencioso) e no log.
#>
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
        try { Add-Content -LiteralPath $Script:Estado.LogFile -Value ("`r`n$linha`r`n  $Texto`r`n$linha") -Encoding UTF8 -ErrorAction Stop } catch { <# log não gravável: o título já saiu no console #> }
    }
}

$Script:MutexManutencao = $null
