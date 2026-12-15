# Manutenção Windows Unificada — módulo ManutencaoWindows
# 08-Limpeza
# 8.0.0 — divisão por tamanho (partes com até 600 linhas): 10 função(ões) foram para 08b-Navegadores-Execucao.ps1, com o mesmo texto.
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 8 — LIMPEZA: WINDOWS, PERFIS E NAVEGADORES
# =============================================================================

function Get-PerfisNoDisco {
    <# Pastas de perfil reais; sem elevação, restringe ao próprio perfil. #>
    $lista = @()
    try {
        $lista = @(Get-ChildItem -LiteralPath $Script:RaizPerfis -Directory -Force -ErrorAction Stop |
            Where-Object { -not (Test-EhReparsePoint $_) -and ($_.Name -notin @('Default', 'Default User', 'All Users', 'Public')) })
    } catch { Write-Log ("Não foi possível enumerar {0}: {1}" -f $Script:RaizPerfis, (Get-ErroDescricao $_)) 'AVISO' }

    if (-not $Script:Ambiente.Administrador) {
        $meu = @($lista | Where-Object { (Get-CaminhoNormalizado $_.FullName) -ieq (Get-CaminhoNormalizado $env:USERPROFILE) })
        return $meu
    }
    return $lista
}

function Get-PerfisAtivos {
    <#
      Perfis "em uso" no momento: sessão ativa/desconectada ou hive carregado
      (HKU contém o SID). Usado para tornar a limpeza mais conservadora.
    #>
    $ativos = @{}
    foreach ($s in $Script:Ambiente.Sessoes) { if ($s.Usuario) { $ativos[$s.Usuario.ToLower()] = $true } }
    try {
        foreach ($p in (Get-CimInstance -ClassName Win32_UserProfile -ErrorAction Stop | Where-Object { $_.Loaded })) {
            if ($p.LocalPath) { $ativos[(Split-Path $p.LocalPath -Leaf).ToLower()] = $true }
        }
    } catch { <# WMI indisponível: ficam só os perfis das sessões já inventariadas #> }
    return $ativos
}

<#
EFEITO (disco): limpa C:\Windows\Temp pelo motor seguro (Clear-TargetFolder) quando LimparWindowsTemp está ligado e a
ferramenta está elevada; registra o status do módulo.
#>
function Clear-WindowsTemp {
    if (-not $Script:Config.LimparWindowsTemp) { Set-StatusModulo 'Windows Temp' 'IGNORADO'; return }
    if (-not $Script:Ambiente.Administrador) {
        Write-Log 'C:\Windows\Temp exige elevação — ignorado.' 'SKIP'
        Set-StatusModulo 'Windows Temp' 'IGNORADO'; return
    }
    $r = Clear-TargetFolder -Caminho (Join-Path $env:SystemRoot 'Temp') -Rotulo 'Windows\Temp'
    Set-StatusModulo 'Windows Temp' $(if (-not $r.Executado) { 'IGNORADO' } elseif ($Script:Estado.Simulacao) { 'SIMULADO' } elseif ($r.Ignorados -gt 0) { 'PARCIAL' } else { 'CONCLUÍDO' })
}

<#
EFEITO (disco): limpa C:\Windows\Prefetch (desligado por padrão desde a 7.4.0; o Windows recria esse cache) quando
LimparPrefetch está ligado e a ferramenta está elevada; registra o status do módulo.
#>
function Clear-Prefetch {
    if (-not $Script:Config.LimparPrefetch) {
        Write-Log 'Prefetch: desativado nesta configuração (LimparPrefetch=false).' 'INFO'
        Set-StatusModulo 'Prefetch' 'IGNORADO'; return
    }
    if (-not $Script:Ambiente.Administrador) {
        Write-Log 'C:\Windows\Prefetch exige elevação — ignorado.' 'SKIP'
        Set-StatusModulo 'Prefetch' 'IGNORADO'; return
    }
    Write-Log 'Prefetch habilitado nesta configuração (LimparPrefetch=true; o padrão é false desde a 7.4.0). O Windows recria esse cache automaticamente; a primeira abertura de cada aplicativo pode ficar temporariamente mais lenta.' 'AVISO'
    $r = Clear-TargetFolder -Caminho (Join-Path $env:SystemRoot 'Prefetch') -Rotulo 'Windows\Prefetch'
    Set-StatusModulo 'Prefetch' $(if (-not $r.Executado) { 'IGNORADO' } elseif ($Script:Estado.Simulacao) { 'SIMULADO' } elseif ($r.Ignorados -gt 0) { 'PARCIAL' } else { 'CONCLUÍDO' })
}

function Clear-UserTemp {
    <# 7.3.0: agrega execução, ignorados e MOTIVO de cada alvo. #>
    if (-not $Script:Config.LimparUserTemp) { Set-StatusModulo 'Temporários de perfis' 'IGNORADO' -Motivo 'desligado na configuração'; return }
    $perfis = Get-PerfisNoDisco
    if ($perfis.Count -eq 0) { Set-StatusModulo 'Temporários de perfis' 'NÃO EXECUTADO' -Motivo 'nenhum perfil acessível'; return }

    $parcial = $false; $rem = 0; $ign = 0; $bytes = 0.0; $problemas = @()
    foreach ($p in $perfis) {
        $local = Join-Path $p.FullName 'AppData\Local'
        $alvos = @(
            @{ C = (Join-Path $local 'Temp');                               R = "TEMP ($($p.Name))" },
            @{ C = (Join-Path $local 'Microsoft\Windows\INetCache');         R = "INetCache ($($p.Name))" },
            @{ C = (Join-Path $local 'Microsoft\Windows\WER\ReportQueue');   R = "WER\ReportQueue ($($p.Name))" },
            @{ C = (Join-Path $local 'Microsoft\Windows\WER\ReportArchive'); R = "WER\ReportArchive ($($p.Name))" },
            @{ C = (Join-Path $local 'CrashDumps');                          R = "CrashDumps ($($p.Name))" }
        )
        foreach ($a in $alvos) {
            $r = Clear-TargetFolder -Caminho $a.C -Rotulo $a.R
            $rem += $r.Removidos; $ign += $r.Ignorados; $bytes += $r.Bytes
            if ($r.Ignorados -gt 0) { $parcial = $true }
            if (-not $r.Executado -and $r.Motivo -in @('nao_listavel', 'bloqueado')) { $parcial = $true; $problemas += "$($a.R): $($r.Motivo)" }
        }
    }
    $st = if ($Script:Estado.Simulacao) { 'SIMULADO' } elseif ($parcial) { 'PARCIAL' } else { 'CONCLUÍDO' }
    Set-StatusModulo 'Temporários de perfis' $st -ItensProcessados $rem -ItensIgnorados $ign -BytesLiberados $bytes `
        -Motivo $(if ($problemas.Count) { ($problemas | Select-Object -First 5) -join '; ' } else { '' })
}


# -----------------------------------------------------------------------------
#  7.2.0 — CATÁLOGO DE NAVEGADORES (orientado a dados)
# -----------------------------------------------------------------------------
<#
  Cada definição declara explicitamente onde procurar e o que pode ser apagado.
  Nada é descoberto por varredura de disco. Um navegador só é tratado quando a
  raiz de dados reconhecida existe no perfil (ou foi configurada como portátil).

  LayoutPerfis:
    'UserData'    - raiz contém Default / Profile N (Chrome, Edge, Brave, ...)
    'PerfilUnico' - a própria raiz é o perfil (Opera, Opera GX)
    'ProfilesIni' - Gecko: pasta Profiles com subpastas de perfil
  RequerRaizExplicita = $true  -> só é limpo se a raiz vier de
                                  RaizesNavegadoresPortateis (ex.: Tor Browser)
#>
function Get-CatalogoNavegadores {
    $chromiumCaches = @(
        'Cache', 'Cache\Cache_Data', 'Code Cache', 'GPUCache', 'Media Cache',
        'Service Worker\CacheStorage', 'Service Worker\ScriptCache',
        'DawnCache', 'DawnGraphiteCache', 'DawnWebGPUCache'
    )
    $chromiumCachesRaiz = @('ShaderCache', 'GrShaderCache', 'GraphiteDawnCache')
    $geckoCaches = @('cache2', 'startupCache', 'thumbnails', 'shader-cache', 'OfflineCache', 'jumpListCache')

    $def = @()
    <#
    Uma entrada do catálogo de navegadores: chave, nome, família, processos, raízes de dados e de cache, layout dos perfis,
    subpastas de cache e se exige raiz explícita (portátil) ou não é suportado.
    #>
    function New-DefNavegador {
        param($Chave, $Nome, $Familia, $Processos, $Raizes, $RaizesCache = @(), $Layout, $Caches, $CachesRaiz = @(), $Explicita = $false, $Suportado = $true, $Motivo = '', $PadroesExe = @())
        [pscustomobject]@{
            Chave = $Chave; Nome = $Nome; Familia = $Familia
            Processos = @($Processos)
            # 7.2.2 — padrões DECLARADOS de ExecutablePath, separados das raízes
            # de dados. Antes o fragmento era derivado da pasta de dados, o que
            # é improviso: dados e binário não moram no mesmo lugar.
            PadroesExecutablePath = @($PadroesExe)
            RaizesRelativas = @($Raizes)
            RaizesCacheRelativas = @($RaizesCache)
            LayoutPerfis = $Layout
            SubpastasCache = @($Caches)
            SubpastasCacheRaiz = @($CachesRaiz)
            RequerRaizExplicita = $Explicita
            Suportado = $Suportado
            MotivoNaoSuporte = $Motivo
        }
    }

    # ---- Chromium: layout "User Data" com perfis internos ----
    $def += New-DefNavegador 'Chrome' 'Google Chrome' 'Chromium' @('chrome') @(
        'AppData\Local\Google\Chrome\User Data',
        'AppData\Local\Google\Chrome Beta\User Data',
        'AppData\Local\Google\Chrome Dev\User Data',
        'AppData\Local\Google\Chrome SxS\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz
    $def += New-DefNavegador 'Edge' 'Microsoft Edge' 'Chromium' @('msedge') @(
        'AppData\Local\Microsoft\Edge\User Data',
        'AppData\Local\Microsoft\Edge Beta\User Data',
        'AppData\Local\Microsoft\Edge Dev\User Data',
        'AppData\Local\Microsoft\Edge SxS\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz
    $def += New-DefNavegador 'Brave' 'Brave' 'Chromium' @('brave') @(
        'AppData\Local\BraveSoftware\Brave-Browser\User Data',
        'AppData\Local\BraveSoftware\Brave-Browser-Beta\User Data',
        'AppData\Local\BraveSoftware\Brave-Browser-Nightly\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz
    $def += New-DefNavegador 'Vivaldi' 'Vivaldi' 'Chromium' @('vivaldi') @(
        'AppData\Local\Vivaldi\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz
    $def += New-DefNavegador 'Chromium' 'Chromium' 'Chromium' @('chromium') @(
        'AppData\Local\Chromium\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz $false $true '' @('*\Chromium\*')
    $def += New-DefNavegador 'Yandex' 'Yandex Browser' 'Chromium' @('browser') @(
        'AppData\Local\Yandex\YandexBrowser\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz $false $true '' @('*\Yandex\YandexBrowser\*')
    $def += New-DefNavegador 'AvastSecure' 'Avast Secure Browser' 'Chromium' @('AvastBrowser') @(
        'AppData\Local\AVAST Software\Browser\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz
    $def += New-DefNavegador 'AVGSecure' 'AVG Secure Browser' 'Chromium' @('AVGBrowser') @(
        'AppData\Local\AVG\Browser\User Data'
    ) @() 'UserData' $chromiumCaches $chromiumCachesRaiz

    # ---- Chromium com perfil único (Opera) ----
    #  Perfil em Roaming, cache em Local — as duas raízes são declaradas.
    $def += New-DefNavegador 'Opera' 'Opera' 'Chromium' @('opera') @(
        'AppData\Roaming\Opera Software\Opera Stable'
    ) @('AppData\Local\Opera Software\Opera Stable') 'PerfilUnico' $chromiumCaches $chromiumCachesRaiz $false $true '' @('*\Opera\*', '*\Opera Software\*')
    $def += New-DefNavegador 'OperaGX' 'Opera GX' 'Chromium' @('opera') @(
        'AppData\Roaming\Opera Software\Opera GX Stable'
    ) @('AppData\Local\Opera Software\Opera GX Stable') 'PerfilUnico' $chromiumCaches $chromiumCachesRaiz $false $true '' @('*\Opera GX\*')

    # ---- Gecko ----
    $def += New-DefNavegador 'Firefox' 'Mozilla Firefox' 'Gecko' @('firefox') @(
        'AppData\Roaming\Mozilla\Firefox\Profiles'
    ) @('AppData\Local\Mozilla\Firefox\Profiles') 'ProfilesIni' $geckoCaches @() $false $true '' @('*\Mozilla Firefox\*')
    $def += New-DefNavegador 'Waterfox' 'Waterfox' 'Gecko' @('waterfox') @(
        'AppData\Roaming\Waterfox\Profiles'
    ) @('AppData\Local\Waterfox\Profiles') 'ProfilesIni' $geckoCaches
    $def += New-DefNavegador 'LibreWolf' 'LibreWolf' 'Gecko' @('librewolf') @(
        'AppData\Roaming\librewolf\Profiles'
    ) @('AppData\Local\librewolf\Profiles') 'ProfilesIni' $geckoCaches
    $def += New-DefNavegador 'PaleMoon' 'Pale Moon' 'Gecko' @('palemoon') @(
        'AppData\Roaming\Moonchild Productions\Pale Moon\Profiles'
    ) @('AppData\Local\Moonchild Productions\Pale Moon\Profiles') 'ProfilesIni' $geckoCaches

    # ---- Tor Browser: portátil por natureza ----
    # Não possui raiz fixa no perfil do usuário. Só é tratado quando a raiz for
    # informada em RaizesNavegadoresPortateis; nunca é descoberto por varredura.
    # TorBrowser pode ficar em NavegadoresAdicionaisHabilitados sem risco: a
    # trava real de ativação é a RAIZ EXPLÍCITA. Sem raiz configurada ele não é
    # procurado nem limpo — isso é dito no log, não fica implícito.
    $def += New-DefNavegador 'TorBrowser' 'Tor Browser' 'Gecko' @('firefox', 'tor') @() @() 'ProfilesIni' $geckoCaches @() $true $true 'sem raiz explícita configurada, não é procurado nem limpo'

    return $def
}

# Nomes/pastas que JAMAIS podem ser alvo, mesmo que apareçam na lista de cache.
$Script:ArtefatosPessoaisNavegador = @(
    # Chromium
    'Login Data', 'Login Data For Account', 'Cookies', 'Network', 'History',
    'Bookmarks', 'Bookmarks.bak', 'Favicons', 'Web Data', 'Preferences',
    'Secure Preferences', 'Local State', 'Extensions', 'Extension State',
    'Local Extension Settings', 'Sessions', 'Session Storage', 'Sync Data',
    'Affiliation Database', 'AutofillStrikeDatabase', 'Trust Tokens',
    # Gecko
    'places.sqlite', 'cookies.sqlite', 'logins.json', 'key4.db', 'key3.db',
    'cert9.db', 'cert8.db', 'permissions.sqlite', 'formhistory.sqlite',
    'sessionstore.jsonlz4', 'sessionstore-backups', 'extensions', 'extension-preferences.json',
    'prefs.js', 'user.js', 'bookmarkbackups', 'favicons.sqlite', 'storage'
)

function Test-AlvoDeCacheValido {
    <#
      Última barreira antes de apagar um subdiretório de navegador: o alvo
      precisa estar na lista de caches declarada para aquele navegador E nenhum
      componente do caminho relativo pode ser um artefato pessoal conhecido.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$SubRelativa,
        [Parameter(Mandatory = $true)][string[]]$CachesPermitidos
    )
    $sub = $SubRelativa.Trim('\')
    if (-not $sub) { return $false }
    if ($CachesPermitidos -notcontains $sub) {
        Write-Log "BLOQUEADO: '$sub' não consta na lista de caches permitidos deste navegador." 'AVISO'
        return $false
    }
    foreach ($comp in ($sub -split '\\')) {
        if ($Script:ArtefatosPessoaisNavegador -icontains $comp) {
            Write-Log "BLOQUEADO: '$comp' é artefato pessoal (senha/cookie/histórico/favorito/extensão/sessão)." 'AVISO'
            return $false
        }
    }
    return $true
}

function Clear-CacheDeNavegador {
    <# Wrapper obrigatório: valida o alvo como cache antes de chamar o motor. #>
    param(
        [Parameter(Mandatory = $true)][string]$RaizPerfilInterno,
        [Parameter(Mandatory = $true)][string]$SubRelativa,
        [Parameter(Mandatory = $true)][string[]]$CachesPermitidos,
        [Parameter(Mandatory = $true)][string]$Rotulo
    )
    $vazio = [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0.0; Executado = $false }
    if (-not (Test-AlvoDeCacheValido -SubRelativa $SubRelativa -CachesPermitidos $CachesPermitidos)) { return $vazio }
    return (Clear-TargetFolder -Caminho (Join-Path $RaizPerfilInterno $SubRelativa) -Rotulo $Rotulo -SemProgresso)
}

function New-DiretorioSeguro {
    <#
      7.2.1 — criação de diretório com validação PRÉVIA de ancestrais.
      Fluxo: destino desejado -> localizar o ancestral existente mais próximo ->
      validar a cadeia até ele -> validar o caminho -> criar -> revalidar a
      cadeia completa. Nunca criar primeiro para descobrir depois que um
      ancestral era junction.
      Retorna $true somente quando o diretório existe e a cadeia está limpa.
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho, [string]$Rotulo = 'diretório')

    $alvo = Get-CaminhoNormalizado $Caminho
    if (-not $alvo) { Write-Log "$Rotulo — caminho inválido: $Caminho" 'AVISO'; return $false }
    if (Test-CaminhoCritico $alvo) { Write-Log "$Rotulo — recusado (caminho crítico): $alvo" 'AVISO'; return $false }

    # 1) ancestral existente mais próximo
    $componentes = @(Get-ComponentesDoCaminho -Caminho $alvo)
    $ancestral = $null
    for ($i = $componentes.Count - 1; $i -ge 0; $i--) {
        if (Test-Path -LiteralPath $componentes[$i]) { $ancestral = $componentes[$i]; break }
    }
    if (-not $ancestral) { Write-Log "$Rotulo — nenhum ancestral existente encontrado para $alvo." 'AVISO'; return $false }

    # 2) cadeia até o ancestral existente, ANTES de criar qualquer coisa
    $raizVolume = Get-CaminhoNormalizado ([IO.Path]::GetPathRoot($alvo))
    if (-not (Assert-NoUnsafeReparsePointChain -Caminho $ancestral -Ancora $raizVolume -Rotulo $Rotulo -Silenciosa)) {
        Write-Log "$Rotulo — ancestral com junction/symlink na cadeia; nada será criado: $ancestral" 'SKIP'
        return $false
    }

    # 3) criar (se necessário)
    if (-not (Test-Path -LiteralPath $alvo)) {
        try { New-Item -ItemType Directory -Path $alvo -Force -ErrorAction Stop | Out-Null }
        catch { Write-Log ("$Rotulo — não foi possível criar '{0}' ({1})." -f $alvo, (Get-ErroDescricao $_)) 'AVISO'; return $false }
    }

    # 4) revalidar a cadeia COMPLETA depois de criado
    if (-not (Assert-NoUnsafeReparsePointChain -Caminho $alvo -Ancora $raizVolume -Rotulo $Rotulo -ConfirmarResolucao -Silenciosa)) {
        Write-Log "$Rotulo — cadeia deixou de ser segura após a criação: $alvo" 'SKIP'
        return $false
    }
    return $true
}

function Test-RaizPortatilPermitida {
    <#
      Raiz de navegador portátil: só é aceita quando configurada explicitamente,
      é absoluta, existe, não é raiz de volume, não é pasta pessoal genérica e
      não possui nenhum ancestral com reparse point.
    #>
    param([Parameter(Mandatory = $true)][string]$Raiz)

    $full = Get-CaminhoNormalizado $Raiz
    if (-not $full) { Write-Log "Raiz portátil inválida: $Raiz" 'AVISO'; return $false }
    if ($full.Length -le 3) { Write-Log "Raiz portátil recusada (raiz de volume): $full" 'AVISO'; return $false }
    if (Test-CaminhoCritico $full) { Write-Log "Raiz portátil recusada (caminho crítico): $full" 'AVISO'; return $false }

    $folha = Split-Path $full -Leaf
    if ($Script:PastasPessoais -icontains $folha) {
        Write-Log "Raiz portátil recusada (pasta pessoal genérica): $full" 'AVISO'; return $false
    }
    if (-not (Test-Path -LiteralPath $full)) { Write-Log "Raiz portátil inexistente, ignorada: $full" 'SKIP'; return $false }

    $ancora = try { (Get-CaminhoNormalizado ([IO.Path]::GetPathRoot($full))) } catch { $null }
    if (-not $ancora) { return $false }
    if (-not (Assert-NoUnsafeReparsePointChain -Caminho $full -Ancora $ancora -Rotulo 'Raiz portátil' -ConfirmarResolucao)) { return $false }
    return $true
}

function Test-EhPerfilChromium {
    <#
      Marcador seguro de perfil Chromium: presença de arquivos de estrutura
      (não é lido conteúdo, apenas existência). Assim um diretório interno com
      nome não padronizado ainda pode ser reconhecido — e um diretório qualquer
      NÃO é aceito só porque tem nome parecido.
    #>
    param([string]$Caminho)
    foreach ($marcador in @('Preferences', 'Secure Preferences', 'History', 'Network', 'Cache')) {
        if (Test-Path -LiteralPath (Join-Path $Caminho $marcador)) { return $true }
    }
    return $false
}

function Get-PerfisGeckoDeProfilesIni {
    <#
      Lê profiles.ini apenas para descobrir DIRETÓRIOS de perfil.
      - IsRelative=1 (ou caminho relativo): aceito quando resolve para dentro da
        raiz reconhecida;
      - caminho absoluto fora da raiz: PROTEGIDO por padrão; só entra se a raiz
        estiver declarada em RaizesNavegadoresPortateis/NavegadoresPortateisConfigurados.
      profiles.ini nunca vira autorização para limpar caminho arbitrário.
    #>
    param([string]$RaizProfiles)

    $encontrados = @()
    $ini = Join-Path (Split-Path $RaizProfiles -Parent) 'profiles.ini'
    if (-not (Test-Path -LiteralPath $ini)) { return $encontrados }

    $linhas = @()
    try { $linhas = @(Get-Content -LiteralPath $ini -ErrorAction Stop) } catch { return $encontrados }

    # 7.2.2 — parser POR SEÇÃO: a seção inteira é lida antes de resolver o
    # caminho, então a ordem textual de IsRelative e Path deixa de importar.
    $secoes = @(); $atual = $null
    foreach ($l in $linhas) {
        $t = $l.Trim()
        if ($t -match '^\[(.+)\]$') {
            if ($atual) { $secoes += $atual }
            $atual = [pscustomobject]@{ Nome = $Matches[1]; IsRelative = $null; Path = $null }
            continue
        }
        if (-not $atual) { continue }
        if ($t -match '^IsRelative\s*=\s*(\d)') { $atual.IsRelative = ($Matches[1] -eq '1'); continue }
        if ($t -match '^Path\s*=\s*(.+)$')      { $atual.Path = $Matches[1].Trim(); continue }
    }
    if ($atual) { $secoes += $atual }

    foreach ($sec in $secoes) {
        if (-not $sec.Path) { continue }
        # Ausente => trata como relativo (padrão do formato) — conservador.
        $relativo = if ($null -eq $sec.IsRelative) { $true } else { $sec.IsRelative }
        $valor = $sec.Path.Replace('/', '\')
        if ($true) {
            if ($relativo) {
                # Relativo à pasta do profiles.ini (…\Firefox), não à pasta Profiles.
                $cand = Join-Path (Split-Path $RaizProfiles -Parent) $valor
                $cn = Get-CaminhoNormalizado $cand
                if ($cn -and (Test-CaminhoSobAncora -Caminho $cn -Ancora (Get-CaminhoNormalizado $RaizProfiles)) -and (Test-Path -LiteralPath $cn)) {
                    $encontrados += $cn
                } elseif ($cn) {
                    Write-Log "profiles.ini: perfil relativo fora da raiz reconhecida — ignorado: $cn" 'SKIP' -SemConsole
                }
            } else {
                $cn = Get-CaminhoNormalizado $valor
                $autorizado = $false
                # item 25 — absoluto é aceito quando cai DENTRO da raiz Gecko já
                # autorizada (mesma pasta Profiles), ...
                if ($cn -and (Test-CaminhoSobAncora -Caminho $cn -Ancora (Get-CaminhoNormalizado $RaizProfiles))) { $autorizado = $true }
                # ... ou sob uma raiz portátil explicitamente configurada.
                if (-not $autorizado) {
                    foreach ($rp in @($Script:RaizesPortateisEfetivas)) {
                        if ($rp -and $cn -and (Test-CaminhoSobAncora -Caminho $cn -Ancora $rp)) { $autorizado = $true; break }
                    }
                }
                if ($autorizado -and (Test-Path -LiteralPath $cn)) { $encontrados += $cn }
                elseif ($cn) { Write-Log "profiles.ini: perfil absoluto fora da raiz autorizada — PROTEGIDO: $cn" 'SKIP' -SemConsole }
            }
        }
    }
    return @($encontrados | Select-Object -Unique)
}

function Get-PerfisDeNavegador {
    <#
      FONTE ÚNICA de enumeração de perfis internos — usada tanto para montar a
      lista branca quanto para limpar. Se as duas usassem regras diferentes,
      voltaria a existir a divergência corrigida na 7.2.1.
      Retorna: Nome, Caminho.
    #>
    param($Alvo)

    $perfis = @()
    $layout = if ($Alvo.PSObject.Properties.Name -contains 'Layout' -and $Alvo.Layout) { $Alvo.Layout } else { 'UserData' }

    foreach ($rb in @($Alvo.Raiz, $Alvo.RaizCache)) {
        if (-not $rb -or -not (Test-Path -LiteralPath $rb)) { continue }

        if ($layout -eq 'PerfilUnico') {
            $perfis += [pscustomobject]@{ Nome = 'perfil único'; Caminho = (Get-CaminhoNormalizado $rb) }
            continue
        }

        if ($layout -eq 'ProfilesIni') {
            try {
                foreach ($d in (Get-ChildItem -LiteralPath $rb -Directory -Force -ErrorAction Stop)) {
                    if (Test-EhReparsePoint $d) { Write-Log "Perfil Gecko ignorado (link): $($d.FullName)" 'SKIP' -SemConsole; continue }
                    $perfis += [pscustomobject]@{ Nome = $d.Name; Caminho = (Get-CaminhoNormalizado $d.FullName) }
                }
            } catch { Write-Log ("Perfis Gecko inacessíveis em {0}: {1}" -f $rb, (Get-ErroDescricao $_)) 'AVISO' }
            foreach ($extra in (Get-PerfisGeckoDeProfilesIni -RaizProfiles $rb)) {
                if (-not ($perfis.Caminho -contains $extra)) {
                    $perfis += [pscustomobject]@{ Nome = (Split-Path $extra -Leaf); Caminho = $extra }
                }
            }
            continue
        }

        # UserData
        try {
            foreach ($d in (Get-ChildItem -LiteralPath $rb -Directory -Force -ErrorAction Stop)) {
                if (Test-EhReparsePoint $d) { Write-Log "Perfil Chromium ignorado (link): $($d.FullName)" 'SKIP' -SemConsole; continue }
                $nomePadrao = ($d.Name -eq 'Default') -or ($d.Name -like 'Profile *') -or
                              ($d.Name -eq 'Guest Profile') -or ($d.Name -eq 'System Profile')
                # Nome padrão OU marcador estrutural: nunca só o nome.
                if ($nomePadrao -or (Test-EhPerfilChromium -Caminho $d.FullName)) {
                    $perfis += [pscustomobject]@{ Nome = $d.Name; Caminho = (Get-CaminhoNormalizado $d.FullName) }
                }
            }
        } catch { Write-Log ("Perfis Chromium inacessíveis em {0}: {1}" -f $rb, (Get-ErroDescricao $_)) 'AVISO' }
    }

    return @($perfis | Sort-Object Caminho -Unique)
}

function Get-CachesDeclaradosDeNavegador {
    <#
      Caminhos EXATOS de cache de um navegador detectado (item 3):
        raiz\<CacheRaiz>            (ShaderCache etc.)
        perfil\<SubpastaCache>      (Cache, Code Cache, GPUCache, ...)
      É esta lista — e não a árvore "User Data" inteira — que entra na lista
      branca. Três barreiras: navegador reconhecido, perfil reconhecido, cache
      declarado.
    #>
    param($Alvo)

    $lista = @()
    foreach ($rb in @($Alvo.Raiz, $Alvo.RaizCache)) {
        if (-not $rb -or -not (Test-Path -LiteralPath $rb)) { continue }
        foreach ($sc in @($Alvo.SubpastasCacheRaiz)) { if ($sc) { $lista += (Join-Path $rb $sc) } }
    }
    foreach ($pi in (Get-PerfisDeNavegador -Alvo $Alvo)) {
        foreach ($sc in @($Alvo.SubpastasCache)) { if ($sc) { $lista += (Join-Path $pi.Caminho $sc) } }
    }
    return @($lista | Where-Object { $_ } | Select-Object -Unique)
}

function Test-NavegadorHabilitado {
    <# Chrome/Edge/Firefox mantêm suas chaves próprias (compatibilidade v7.1.x). #>
    param($Def)
    switch ($Def.Chave) {
        'Chrome'  { return [bool]$Script:Config.LimparChrome }
        'Edge'    { return [bool]$Script:Config.LimparEdge }
        'Firefox' { return [bool]$Script:Config.LimparFirefox }
        default {
            if (-not $Script:Config.LimparOutrosNavegadores) { return $false }
            return ([bool](@($Script:Config.NavegadoresAdicionaisHabilitados) -contains $Def.Chave))
        }
    }
}

function Get-EvidenciaInstalacao {
    <#
      Evidência AUXILIAR de instalação (registro/App Paths). Nunca autoriza
      limpeza sozinha: a autorização vem sempre da raiz de dados comprovada.
    #>
    param($Def)
    foreach ($proc in $Def.Processos) {
        foreach ($hive in @('HKLM:', 'HKCU:')) {
            $k = "$hive\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$proc.exe"
            try { if (Test-Path -LiteralPath $k) { return "App Paths ($proc.exe)" } } catch { <# chave App Paths ilegível: segue para a próxima evidência #> }
        }
    }
    return $null
}

# Lista FECHADA de arquivos que a rotina avançada pode remover. Qualquer outro
# nome — inclusive logins.json, key4.db, cert9.db, prefs.js — é recusado pelo
# motor, mesmo que alguém passe o caminho manualmente.
$Script:ArquivosPessoaisFirefoxAutorizados = @('cookies.sqlite', 'places.sqlite')
