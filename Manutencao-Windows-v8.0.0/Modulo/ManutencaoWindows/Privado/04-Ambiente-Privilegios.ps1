# Manutenção Windows Unificada — módulo ManutencaoWindows
# 04-Ambiente-Privilegios
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 4 — AMBIENTE, PRIVILÉGIOS E ELEVAÇÃO
# =============================================================================

function Test-Administrator {
    <# Token real do processo — nunca deduz privilégio pelo nome da conta. #>
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        return (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { return $false }
}

function Get-SessionIdProcessoAtual {
    <#
      rc4 — sessão (Terminal Services) À QUAL ESTE PROCESSO PERTENCE. Não lista
      sessões nem escolhe a "física": a identidade da sessão é sempre a do
      processo. $null quando não for possível determinar.
    #>
    try { return [int][Diagnostics.Process]::GetCurrentProcess().SessionId } catch { return $null }
}

function Read-SessaoWts {
    <#
      rc4 — consulta WTS (WTSQuerySessionInformationW, servidor local) SÓ da
      sessão indicada: usuário, domínio/autoridade, estação, estado de conexão
      e protocolo do cliente. Os buffers nativos são liberados com
      WTSFreeMemory em "finally" dentro do tipo auxiliar. Erro de consulta é
      devolvido em Erro (código Win32) — nunca se inventa identidade.
      Referência: learn.microsoft.com/windows/win32/api/wtsapi32/nf-wtsapi32-wtsquerysessioninformationw
    #>
    param([Parameter(Mandatory = $true)][int]$SessionId)
    try {
        if (-not ('MwWtsSessao' -as [type])) {
            Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class MwWtsSessao {
    [DllImport("wtsapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool WTSQuerySessionInformationW(IntPtr hServer, int sessionId, int infoClass, out IntPtr buffer, out int bytes);
    [DllImport("wtsapi32.dll")] static extern void WTSFreeMemory(IntPtr memory);
    public static string Texto(int sessionId, int infoClass, out int erro) {
        IntPtr buf = IntPtr.Zero; int bytes; erro = 0;
        try {
            if (!WTSQuerySessionInformationW(IntPtr.Zero, sessionId, infoClass, out buf, out bytes)) { erro = Marshal.GetLastWin32Error(); return null; }
            return buf == IntPtr.Zero ? null : Marshal.PtrToStringUni(buf);
        } finally { if (buf != IntPtr.Zero) WTSFreeMemory(buf); }
    }
    public static int Inteiro(int sessionId, int infoClass, int tamanho, out int erro) {
        IntPtr buf = IntPtr.Zero; int bytes; erro = 0;
        try {
            if (!WTSQuerySessionInformationW(IntPtr.Zero, sessionId, infoClass, out buf, out bytes)) { erro = Marshal.GetLastWin32Error(); return -1; }
            if (buf == IntPtr.Zero || bytes < tamanho) { erro = -1; return -1; }
            return tamanho == 2 ? (int)(ushort)Marshal.ReadInt16(buf) : Marshal.ReadInt32(buf);
        } finally { if (buf != IntPtr.Zero) WTSFreeMemory(buf); }
    }
}
'@ -ErrorAction Stop
        }
        # WTS_INFO_CLASS: WTSUserName=5, WTSWinStationName=6, WTSDomainName=7, WTSConnectState=8, WTSClientProtocolType=16
        $e1 = 0; $e2 = 0; $e3 = 0; $e4 = 0; $e5 = 0
        $usuario = [MwWtsSessao]::Texto($SessionId, 5, [ref]$e1)
        $dominio = [MwWtsSessao]::Texto($SessionId, 7, [ref]$e2)
        $estacao = [MwWtsSessao]::Texto($SessionId, 6, [ref]$e3)
        $estado  = [MwWtsSessao]::Inteiro($SessionId, 8, 4, [ref]$e4)
        $proto   = [MwWtsSessao]::Inteiro($SessionId, 16, 2, [ref]$e5)
        $erro = if ($e1 -ne 0) { 'WTSUserName: erro {0}' -f $e1 } elseif ($e2 -ne 0) { 'WTSDomainName: erro {0}' -f $e2 } else { $null }
        return [pscustomobject]@{ SessionId = $SessionId; Usuario = $usuario; Dominio = $dominio; Estacao = $estacao
                                  EstadoConexao = $(if ($e4 -eq 0) { $estado } else { $null }); Protocolo = $(if ($e5 -eq 0) { $proto } else { $null }); Erro = $erro }
    } catch {
        return [pscustomobject]@{ SessionId = $SessionId; Usuario = $null; Dominio = $null; Estacao = $null; EstadoConexao = $null; Protocolo = $null; Erro = ('consulta WTS indisponível: {0}' -f $_.Exception.Message) }
    }
}

function Read-IdentidadeTokenAtual {
    <#
      rc4 — identidade de EXECUÇÃO: o token efetivo (WindowsIdentity). Se a
      thread estiver representando outra conta (impersonação), o token da
      thread é o efetivo e Representacao = $true. É a mesma fonte usada nas
      autorizações ($Script:Ambiente.UsuarioSID); a exibição nunca a substitui.
    #>
    $id = $null; $imp = $null
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        $imp = [Security.Principal.WindowsIdentity]::GetCurrent($true)
        return [pscustomobject]@{ Conta = $id.Name; Sid = $(if ($id.User) { $id.User.Value } else { $null }); EhSistema = [bool]$id.IsSystem
                                  Representacao = ($null -ne $imp); Erro = $null }
    } catch {
        return [pscustomobject]@{ Conta = $null; Sid = $null; EhSistema = $false; Representacao = $false; Erro = $_.Exception.Message }
    } finally {
        if ($imp) { $imp.Dispose() }
        if ($id) { $id.Dispose() }
    }
}

function Update-IdentidadeSessao {
    <#
      rc4 — coleta EXPLÍCITA da identidade (início da execução interativa e
      opção 7). O resultado substitui o anterior por inteiro (nunca mistura
      dados de coletas ou sessões diferentes) e fica em cache em
      $Script:Estado.Identidade: redesenhar a tela não consulta nada.
      Somente exibição: autorizações continuam no token/SID.
    #>
    $sid = Get-SessionIdProcessoAtual
    $wts = if ($null -ne $sid -and $sid -gt 0) { Read-SessaoWts -SessionId $sid } else { $null }
    $tok = Read-IdentidadeTokenAtual
    $Script:Estado.Identidade = ConvertTo-IdentidadeSessao -SessionId $sid -Wts $wts -Token $tok -ColetadaEmSeg (Get-SegundosMonotonicos) -ColetadaEmUtc ([DateTime]::UtcNow)
    return $Script:Estado.Identidade
}

function Get-InventarioSessoes {
    <#
      7.4.0 — inventário de sessões com COMPLETUDE explícita. Antes, falha ou
      ausência do query.exe (inexistente nas edições Home) resultava em lista
      vazia, lida como "nenhuma sessão".
        Fonte primária : Win32_LogonSession (tipos 2, 10, 11, 12, 13) associada
                         a Win32_Account (SID) — independe de idioma;
        Fonte auxiliar : query.exe user (quando existir), só acrescenta.
      Completo = a fonte primária foi consultada e TODA sessão teve a conta
      resolvida. Incompleto nunca equivale a ausência de sessão.
    #>
    $sessoes = @(); $completo = $true; $falhas = @()
    try {
        $ls = @(Get-CimInstance -ClassName Win32_LogonSession -Filter 'LogonType=2 OR LogonType=10 OR LogonType=11 OR LogonType=12 OR LogonType=13' -ErrorAction Stop)
        foreach ($s in $ls) {
            try {
                $contas = @(Get-CimAssociatedInstance -InputObject $s -ResultClassName Win32_Account -ErrorAction Stop)
                if ($contas.Count -eq 0) { $completo = $false; $falhas += "sessão $($s.LogonId) sem conta associada"; continue }
                foreach ($c in $contas) {
                    if (-not $c.SID) { $completo = $false; $falhas += "sessão $($s.LogonId): conta sem SID"; continue }
                    $sessoes += [pscustomobject]@{ Usuario = $c.Name; SID = $c.SID; Sessao = "LogonId $($s.LogonId)"; Estado = "LogonType $($s.LogonType)"; Fonte = 'CIM' }
                }
            } catch { $completo = $false; $falhas += ("sessão {0}: {1}" -f $s.LogonId, (Get-ErroDescricao $_)) }
        }
    } catch { $completo = $false; $falhas += ('Win32_LogonSession: {0}' -f (Get-ErroDescricao $_)) }

    $aux = @()
    try { $aux = @(Get-SessoesQueryUser) } catch { <# query.exe indisponível: fica só o inventário do CIM #> }
    foreach ($a in $aux) {
        if (-not ($sessoes | Where-Object { $_.SID -and $a.SID -and $_.SID -eq $a.SID })) { $sessoes += $a }
    }
    return [pscustomobject]@{ Sessoes = @($sessoes); Completo = $completo; Falhas = @($falhas) }
}

function Get-SessoesAtivas {
    <# Compatibilidade: devolve só a lista (use Get-InventarioSessoes para a completude). #>
    return @((Get-InventarioSessoes).Sessoes)
}

function Update-SessoesAmbiente {
    <# Relê sessões para o estado do ambiente, preservando a completude. #>
    $inv = Get-InventarioSessoes
    $Script:Ambiente | Add-Member -NotePropertyName Sessoes -NotePropertyValue @($inv.Sessoes) -Force
    $Script:Ambiente | Add-Member -NotePropertyName SessoesCompleto -NotePropertyValue ([bool]$inv.Completo) -Force
    return $inv
}

function Get-SessoesQueryUser {
    <#
      Sessões interativas (inclusive RDP desconectadas, que continuam com o
      perfil carregado) segundo o query.exe. Fonte AUXILIAR desde a 7.4.0.
    #>
    $sessoes = @()
    $r = Invoke-NativeCommand -Arquivo 'query.exe' -Argumentos @('user')
    if ($r.Linhas.Count -gt 1) {
        foreach ($l in ($r.Linhas | Select-Object -Skip 1)) {
            $t = ($l -replace '^\s*>?\s*', '') -split '\s{2,}'
            if ($t.Count -ge 3 -and $t[0]) {
                $nome = $t[0].Trim()
                $sid = $null
                try { $sid = (New-Object Security.Principal.NTAccount($env:COMPUTERNAME, $nome)).Translate([Security.Principal.SecurityIdentifier]).Value } catch { <# nome não é conta local: tenta como conta de domínio na linha seguinte #> }
                if (-not $sid) { try { $sid = (New-Object Security.Principal.NTAccount($nome)).Translate([Security.Principal.SecurityIdentifier]).Value } catch { <# conta sem tradução para SID (removida ou domínio inacessível): a sessão fica sem SID #> } }
                # rc5 — sessão desconectada não tem SESSIONNAME: a 2ª coluna já é
                # o ID e o estado vem uma coluna antes (antes o "estado" exibido
                # era o tempo ocioso).
                $semNome = ($t[1].Trim() -match '^\d+$')
                $iEstado = if ($semNome) { 2 } else { 3 }
                $sessoes += [pscustomobject]@{
                    Usuario = $nome
                    SID     = $sid
                    Sessao  = $t[1].Trim()
                    Estado  = $(if ($t.Count -gt $iEstado) { $t[$iEstado].Trim() } else { 'desconhecido' })
                }
            }
        }
    }
    return $sessoes
}

function Get-EnderecosIP {
    <#
      EFEITO (leitura LOCAL; rc8): endereços IPv4 das interfaces ATIVAS da
      máquina pela API .NET (NetworkInterface) — nenhum pacote é enviado.
      Loopback e túnel ficam de fora. Ordem: interface com gateway padrão
      primeiro; APIPA (169.254.x.x) por último. Falha => Consultado=$false.
    #>
    $lista = New-Object System.Collections.ArrayList
    try {
        foreach ($ni in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
            if ("$($ni.OperationalStatus)" -ne 'Up') { continue }
            if ("$($ni.NetworkInterfaceType)" -in @('Loopback', 'Tunnel')) { continue }
            $props = $ni.GetIPProperties()
            $gw = @(@($props.GatewayAddresses) | Where-Object { $_.Address -and "$($_.Address.AddressFamily)" -eq 'InterNetwork' -and "$($_.Address)" -ne '0.0.0.0' }).Count -gt 0
            foreach ($ua in @($props.UnicastAddresses)) {
                if ("$($ua.Address.AddressFamily)" -ne 'InterNetwork') { continue }
                $ip = "$($ua.Address)"
                [void]$lista.Add([pscustomobject]@{ Endereco = $ip; Interface = "$($ni.Name)"; Gateway = [bool]$gw; Apipa = $ip.StartsWith('169.254.') })
            }
        }
    } catch { return [pscustomobject]@{ Consultado = $false; Enderecos = @(); Erro = $_.Exception.Message } }
    $ord = @($lista | Sort-Object @{ Expression = { -not $_.Gateway } }, @{ Expression = { $_.Apipa } }, Interface, Endereco)
    return [pscustomobject]@{ Consultado = $true; Enderecos = $ord; Erro = $null }
}

function Update-EnderecosAmbiente {
    <# rc8 — renova os endereços IP do ambiente (opção 7). O redesenho da tela só LÊ o que está aqui. #>
    $e = Get-EnderecosIP
    if ($Script:Ambiente) { $Script:Ambiente | Add-Member -NotePropertyName EnderecosIP -NotePropertyValue $e -Force }
    return $e
}

<#
Inventário do ambiente (só leitura): computador, conta de execução (pelo token), Windows, build e arquitetura, ingresso em
domínio ou Entra ID, sinais de gerenciamento (MDM), sessões abertas e se o Windows é suportado. Cada leitura que falha
deixa o seu campo como "desconhecido" sem interromper as demais.
#>
function Get-SystemInformation {
    $info = [ordered]@{
        Computador = $env:COMPUTERNAME; Usuario = $env:USERNAME; Dominio = $env:USERDOMAIN; ContaExecucao = $null
        UsuarioSID = 'desconhecido'; SO = 'desconhecido'; Edicao = 'desconhecida'
        Versao = 'desconhecida'; Build = 0; Arquitetura = 'desconhecida'; Geracao = 'desconhecida'
        TipoIngresso = 'desconhecido'; PartOfDomain = $false; EntraJoined = $false; EntraRegistered = $false; DominioDNS = $null; IngressoVerificado = $false
        PapelMaquina = -1; PapelMaquinaTexto = 'desconhecido'; Workgroup = ''
        PerfilAmbiente = 'Indeterminado'; Administrador = (Test-Administrator)
        PSVersao = $PSVersionTable.PSVersion.ToString()
        PSEdicao = $(if ($PSVersionTable.PSEdition) { $PSVersionTable.PSEdition } else { 'Desktop' })
        Sessoes = @(); SessoesResumo = 'nenhuma detectada'; SessoesCompleto = $false
        Suportado = $true; MotivoNaoSuporte = ''
        EnderecosIP = $null   # rc8 — preenchido abaixo (leitura local, sem rede)
    }

    # rc5 — conta de execução do TOKEN do processo (a mesma fonte do cabeçalho
    # "Executando como"). As variáveis USERNAME/USERDOMAIN podem ser definidas
    # por quem inicia o processo e, sob SYSTEM, mostram "WORKGROUP\PC$": o log
    # de auditoria as usava. Sem token legível, ContaExecucao fica vazia e o
    # log diz "não identificado" — nada é deduzido do ambiente.
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        try {
            $info.UsuarioSID = $id.User.Value
            $info.ContaExecucao = $id.Name
            if ("$($id.Name)" -match '^([^\\]+)\\(.+)$') { $info.Dominio = $Matches[1]; $info.Usuario = $Matches[2] }
        } finally { $id.Dispose() }
    } catch { <# token ilegível: ContaExecucao fica vazia e o log diz "não identificado" #> }

    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        $info.SO = $os.Caption; $info.Versao = $os.Version
        $info.Build = [int]$os.BuildNumber; $info.Arquitetura = $os.OSArchitecture
        $info.Edicao = $os.Caption -replace '^Microsoft\s+', ''
    } catch {
        $info.Suportado = $false
        $info.MotivoNaoSuporte = 'WMI/CIM indisponível: não foi possível consultar Win32_OperatingSystem.'
    }

    try {
        $arq = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
        if ($arq) { $info.Arquitetura = '{0} / {1}' -f $info.Arquitetura, $arq }
    } catch { <# arquitetura ilegível: fica a leitura anterior #> }

    if ($info.Build -ge 22000)     { $info.Geracao = 'Windows 11' }
    elseif ($info.Build -ge 10240) { $info.Geracao = 'Windows 10' }
    elseif ($info.Build -gt 0)     { $info.Geracao = 'Anterior ao Windows 10' }

    if ($info.Build -gt 0 -and $info.Build -lt 17763) {
        $info.Suportado = $false
        $info.MotivoNaoSuporte = "Build $($info.Build) anterior ao Windows 10 1809."
    }

    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        $info.PartOfDomain = [bool]$cs.PartOfDomain
        $info.Workgroup    = $cs.Workgroup
        # rc6 — nome DNS do domínio COMO O WINDOWS O INFORMA (Win32_ComputerSystem.Domain);
        # nunca deduzido do NetBIOS da conta.
        $info.DominioDNS   = $(if ($cs.PartOfDomain -and "$($cs.Domain)".Trim()) { "$($cs.Domain)".Trim() } else { $null })
        $info.PapelMaquina = [int]$cs.DomainRole
        $info.PapelMaquinaTexto = switch ([int]$cs.DomainRole) {
            0 { 'Estação de trabalho autônoma' }        1 { 'Estação membro de domínio' }
            2 { 'Servidor autônomo' }                   3 { 'Servidor membro de domínio' }
            4 { 'Controlador de domínio (backup)' }     5 { 'Controlador de domínio (primário)' }
            default { 'desconhecido' }
        }
        $info.TipoIngresso = if ($cs.PartOfDomain) { "Domínio Active Directory ($($cs.Domain))" } else { "Workgroup ($($cs.Workgroup))" }
        $info.IngressoVerificado = $true
    } catch { <# WMI indisponível: o ingresso fica não verificado (IngressoVerificado continua $false) #> }

    if (Get-Command -Name 'dsregcmd.exe' -ErrorAction SilentlyContinue) {
        $r = Invoke-NativeCommand -Arquivo 'dsregcmd.exe' -Argumentos @('/status')
        if ($r.Saida -match 'AzureAdJoined\s*:\s*YES')   { $info.EntraJoined = $true }
        if ($r.Saida -match 'WorkplaceJoined\s*:\s*YES') { $info.EntraRegistered = $true }
        if ($info.EntraJoined) {
            $info.TipoIngresso = if ($info.PartOfDomain) { 'Híbrido (AD + Microsoft Entra ID)' } else { 'Microsoft Entra ID (Azure AD)' }
        }
    }

    $sinais = 0
    if ($info.PartOfDomain) { $sinais += 2 }
    if ($info.EntraJoined)  { $sinais += 2 }
    if ($info.Edicao -match 'Enterprise|Education|Server|Pro for Workstations') { $sinais += 1 }
    try {
        if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Enrollments') {
            $mdm = Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Enrollments' -ErrorAction Stop |
                   Where-Object { (Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).EnrollmentState -eq 1 }
            if ($mdm) { $sinais += 2 }
        }
    } catch { <# Registro de MDM ilegível: esse sinal não conta para o perfil do ambiente #> }
    $info.PerfilAmbiente = if ($sinais -ge 2) { 'Corporativo/gerenciado (provável)' }
                           elseif ($sinais -eq 1) { 'Indeterminado — tratado como corporativo por precaução' }
                           else { 'Doméstico/autônomo (provável)' }

    # rc8 — endereços IP (leitura local; o cabeçalho mostra o principal)
    try { $info.EnderecosIP = Get-EnderecosIP } catch { $info.EnderecosIP = [pscustomobject]@{ Consultado = $false; Enderecos = @(); Erro = $_.Exception.Message } }

    try {
        $invSess = Get-InventarioSessoes
        $info.Sessoes = @($invSess.Sessoes)
        $info.SessoesCompleto = [bool]$invSess.Completo
        if (-not $invSess.Completo) { $info.SessoesResumo = 'INVENTÁRIO INCOMPLETO' }
        if ($info.Sessoes.Count -gt 0) {
            $info.SessoesResumo = ($info.Sessoes | ForEach-Object { '{0} ({1})' -f $_.Usuario, $_.Estado }) -join ', '
        }
    } catch { <# inventário de sessões indisponível: as sessões ficam vazias e não comprovadas #> }

    return [pscustomobject]$info
}

function Get-ArquivosCodigoExecucao {
    <#
      7.6 — arquivos de CÓDIGO desta execução, na ordem de carga: a entrada
      (Manutencao-Windows.ps1) e, quando o módulo existe, o manifesto, o módulo
      raiz e Privado\*.ps1. Só leitura. Mesma lista de Tools\CodigoFonte.ps1.
      7.7 — módulo EMPACOTADO (pacote entregue): todo o código está no .psm1;
      a lista é entrada + manifesto + .psm1 (nunca a entrada sozinha).
    #>
    $lista = New-Object System.Collections.ArrayList
    if ($Script:CaminhoEntrada -and (Test-Path -LiteralPath $Script:CaminhoEntrada)) { [void]$lista.Add($Script:CaminhoEntrada) }
    if ($Script:RaizModulo -and (Test-Path -LiteralPath (Join-Path $Script:RaizModulo 'ManutencaoWindows.psd1'))) {
        foreach ($n in 'ManutencaoWindows.psd1', 'ManutencaoWindows.psm1') { [void]$lista.Add((Join-Path $Script:RaizModulo $n)) }
        if ($Script:ModuloEmpacotado) { return @($lista) }
        $ordem = @($Script:ArquivosModulo | Where-Object { $_ })
        if ($ordem.Count -eq 0) {
            # sem o módulo raiz executado (dot-source dos testes): a ORDEM vem do .psm1 pelo parser — nunca
            # de Sort-Object, cuja comparação depende da cultura/runtime (o 5.1 ignora hífens: "10-" x "10b")
            $tkM = $null; $erM = $null
            $astM = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $Script:RaizModulo 'ManutencaoWindows.psm1'), [ref]$tkM, [ref]$erM)
            $atrM = @($astM.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -eq '$Script:ArquivosModulo' }) | Select-Object -First 1
            if ($atrM) { $ordem = @($atrM.Right.FindAll({ param($x) $x -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object { $_.Value }) }
        }
        foreach ($n in $ordem) { [void]$lista.Add((Join-Path (Join-Path $Script:RaizModulo 'Privado') $n)) }
    }
    return @($lista)
}

function Get-HashCodigoExecucao {
    <#
      7.6 — SHA-256 do CÓDIGO: arquivo único => o hash dele; módulo => SHA-256 (UTF-8)
      das linhas "caminho/relativo|SHA256" de cada arquivo de Get-ArquivosCodigoExecucao,
      unidas por LF. Mesmo algoritmo de Tools\CodigoFonte.ps1 (Get-HashCodigo).
    #>
    $arqs = @(Get-ArquivosCodigoExecucao)
    if ($arqs.Count -eq 0) { return $null }
    if ($arqs.Count -eq 1) { return (Get-HashArquivo -Caminho $arqs[0]) }
    $base = [IO.Path]::GetFullPath($Script:RaizApp).TrimEnd('\')
    $linhas = foreach ($a in $arqs) {
        $h = Get-HashArquivo -Caminho $a
        if (-not $h) { return $null }
        $rel = [IO.Path]::GetFullPath($a).Substring($base.Length + 1) -replace '\\', '/'
        '{0}|{1}' -f $rel, $h
    }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return (($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($linhas -join "`n"))) | ForEach-Object { $_.ToString('X2') }) -join '') } finally { $sha.Dispose() }
}

function Test-AssinaturaScript {
    <#
      7.2.0 — verificação OPCIONAL de assinatura Authenticode.
      Padrão desligado: manter portabilidade doméstica. Quando a organização
      liga ExigirAssinaturaValida, uma assinatura ausente/inválida encerra a
      execução com código 9. Nunca baixa nem atualiza código.
      7.6 — confere TODOS os arquivos de código (entrada, manifesto, módulo e
      Privado\*.ps1): um único arquivo sem assinatura válida reprova.
    #>
    $arquivos = @(Get-ArquivosCodigoExecucao)
    if ($arquivos.Count -eq 0) { return $true }
    $ok = $true; $status = @(); $assinantes = @()
    foreach ($a in $arquivos) {
        $sig = $null
        try { $sig = Get-AuthenticodeSignature -LiteralPath $a -ErrorAction Stop } catch { <# assinatura ilegível: conta como inválida na linha seguinte #> }
        if (-not ($sig -and $sig.Status -eq 'Valid')) { $ok = $false }
        if ($sig -and $sig.SignerCertificate) { $assinantes += $sig.SignerCertificate.Subject }
        $status += ('{0}={1}' -f [IO.Path]::GetFileName($a), $(if ($sig) { "$($sig.Status)" } else { 'indisponível' }))
    }
    $Script:Estado.AssinaturaOk = $ok
    Write-Log ("Assinatura do script: {0} | assinante: {1}" -f ($status -join ', '), $(if ($assinantes.Count) { (@($assinantes | Select-Object -Unique) -join '; ') } else { 'não assinado' })) 'INFO'

    if (-not $Script:Config.ExigirAssinaturaValida) { return $true }
    if ($Script:Estado.AssinaturaOk) { Write-Log 'Política de assinatura satisfeita.' 'OK'; return $true }

    Write-Log 'ExigirAssinaturaValida=true e a assinatura não é válida — execução encerrada (código 9).' 'ERRO'
    return $false
}


<#
EFEITO (console e log): avisa que a ferramenta roda sem elevação e lista o que funciona assim e o que será ignorado.
#>
function Show-RequisitosAdministrador {
    Write-Titulo 'PRIVILÉGIOS INSUFICIENTES — MODO LIMITADO'
    Write-Log 'A ferramenta não está elevada.' 'AVISO'
    if ($Silencioso) { return }
    Write-Host ''
    Write-Host '   Disponível SEM elevação:' -ForegroundColor Green
    Write-Host '     - limpeza de temporários e caches do SEU perfil'
    Write-Host '     - diagnóstico, auditoria e simulação'
    Write-Host ''
    Write-Host '   Exige elevação (será ignorado):' -ForegroundColor Yellow
    Write-Host '     - C:\Windows\Temp e Prefetch'
    Write-Host '     - perfis de outros usuários'
    Write-Host '     - TPM/Secure Boot completos e sincronização de horário'
    Write-Host '     - qualquer exclusão de conta, perfil ou chave de registro'
    Write-Host ''
}

function Format-ArgumentoElevacao {
    <#
      7.2.0 — o quoting da elevação é construído aqui, explicitamente. Não se
      confia em -ArgumentList com array fazer o escape correto no Windows
      PowerShell 5.1. 7.4.0: função de nível superior (antes aninhada em
      Request-Elevacao) para ser testável com importação controlada.
    #>
    param([string]$Valor)
    if ($null -eq $Valor) { return '""' }
    $v = $Valor -replace '(\\+)"', '$1$1"'      # barras antes de aspas
    $v = $v -replace '"', '\"'                  # aspas internas
    if ($v -match '[\s&()\[\]{}^=;!+,`~]') {
        # 7.3.0 — barras no FINAL precisam ser dobradas antes da aspa de
        # fechamento; senão '\"' escapa a aspa (regras CommandLineToArgvW) e
        # o argumento engole os seguintes. Ex.: C:\Minha Pasta\
        $v = $v -replace '(\\+)$', '$1$1'
        return '"' + $v + '"'
    }
    if ($v -eq '') { return '""' }
    return $v
}

function Request-Elevacao {
    <#
      Reinicia elevado preservando TODOS os parâmetros da execução original.
      A instância nova recebe -Elevado para não oferecer elevação novamente.
    #>
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo' -or $Silencioso -or $Elevado) { return $false }

    # 7.4.0 — caminho ABSOLUTO do executável do próprio processo. Um nome
    # simples ('pwsh.exe') era resolvido pelo PATH, que inclui pastas graváveis
    # pelo usuário (ex.: %LOCALAPPDATA%\Microsoft\WindowsApps) — risco de um
    # binário plantado ser executado elevado.
    $exe = $null
    try { $exe = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName } catch { <# caminho do processo ilegível: a linha seguinte usa o PowerShell do sistema #> }
    if (-not $exe -or -not (Test-Path -LiteralPath $exe)) {
        $exe = if ($PSVersionTable.PSEdition -eq 'Core') { Join-Path $PSHOME 'pwsh.exe' } else { Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' }
    }

    # Quoting explícito: ver Format-ArgumentoElevacao (nível superior desde a 7.4.0).
    $partes = @('-NoProfile', '-ExecutionPolicy', 'Bypass',
                '-File', (Format-ArgumentoElevacao $Script:CaminhoEntrada),   # 7.6 — a ENTRADA (dentro do módulo $PSCommandPath é o arquivo da função)
                '-Modo', $Script:Estado.ModoEfetivo,
                '-Interface', $Interface,
                '-Elevado')

    # 7.3.1 — a simulação LIGADA na sessão (opção 10, item 6) também passa para a janela elevada: antes só o
    # -Simular da linha de comando passava e a instância elevada abria SEM simulação (alteraria de verdade)
    if ($Simular -or $Script:Estado.Simulacao) { $partes += '-Simular' }
    if ($Silencioso)      { $partes += '-Silencioso' }
    if ($NaoPausar)       { $partes += '-NaoPausar' }
    if ($RelatorioJson)   { $partes += '-RelatorioJson' }
    if ($RelatorioHtml)   { $partes += '-RelatorioHtml' }   # 7.8
    if ($DiasInatividade) { $partes += @('-DiasInatividade', "$DiasInatividade") }
    if ($ConfigPath)      { $partes += @('-ConfigPath', (Format-ArgumentoElevacao $ConfigPath)) }
    if ($LogPath)         { $partes += @('-LogPath',    (Format-ArgumentoElevacao $LogPath)) }
    if ($Tarefas)         { $partes += @('-Tarefas',    (Format-ArgumentoElevacao (@($Tarefas) -join ','))) }

    $linha = $partes -join ' '
    Write-Log ("Elevando com: {0} {1}" -f $exe, $linha) 'DETAL' -SemConsole

    try {
        # -Wait + -PassThru: o código de saída real da instância elevada é
        # propagado, em vez de devolver 0 e perder o resultado da operação.
        $proc = Start-Process -FilePath $exe -ArgumentList $linha -Verb RunAs -PassThru -Wait -ErrorAction Stop
        $rc = if ($null -ne $proc) { [int]$proc.ExitCode } else { $Script:ExitCode.ErroGeral }
        Write-Log ('Instância elevada concluída com código {0}.' -f $rc) 'OK'
        $Script:Estado.ExitCodeElevado = $rc
        return $true
    } catch {
        Write-Log ('Não foi possível elevar: {0}' -f (Get-ErroDescricao $_)) 'AVISO'
        return $false
    }
}
