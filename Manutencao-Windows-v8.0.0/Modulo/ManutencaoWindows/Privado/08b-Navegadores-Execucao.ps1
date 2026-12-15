# Manutenção Windows Unificada — módulo ManutencaoWindows
# 08b-Navegadores-Execucao
# 8.0.0 — parte nova da DIVISÃO de 08-Limpeza.ps1 (as partes do módulo ficam com até 600 linhas): navegadores instalados, processos em uso e a limpeza dos caches e dados (Chromium e Firefox).
# As funções vieram sem mudança no texto (declaradas em Tests\Alteracoes-Declaradas.ps1, EstruturaPorVersao.Movidas).
# Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

function Get-NavegadoresInstalados {
    <#
      Detecção conservadora e orientada pelo catálogo:
        1. para cada perfil do disco, testa as raízes declaradas;
        2. a raiz precisa existir E passar pela validação de cadeia de links;
        3. registro/App Paths entram apenas como evidência auxiliar no log;
        4. portáteis só entram por RaizesNavegadoresPortateis.
      Retorno compatível com a v7.1.1 (Navegador, Familia, UsuarioPasta, Raiz,
      RaizCache, Processo) + campos novos.
    #>
    $achados = @()
    $catalogo = Get-CatalogoNavegadores

    foreach ($p in (Get-PerfisNoDisco)) {
        foreach ($def in $catalogo) {
            if (-not (Test-NavegadorHabilitado -Def $def)) { continue }
            if ($def.RequerRaizExplicita) { continue }

            $evidencia = Get-EvidenciaInstalacao -Def $def

            for ($i = 0; $i -lt $def.RaizesRelativas.Count; $i++) {
                $raiz = Join-Path $p.FullName $def.RaizesRelativas[$i]
                $raizCache = $null
                if ($def.RaizesCacheRelativas.Count -gt 0) {
                    $idx = [Math]::Min($i, $def.RaizesCacheRelativas.Count - 1)
                    $raizCache = Join-Path $p.FullName $def.RaizesCacheRelativas[$idx]
                }

                $existeRaiz  = Test-Path -LiteralPath $raiz
                $existeCache = $raizCache -and (Test-Path -LiteralPath $raizCache)
                if (-not $existeRaiz -and -not $existeCache) { continue }

                # Cadeia de links precisa estar limpa em TODA raiz usada.
                $ok = $true
                foreach ($r in @($raiz, $raizCache)) {
                    if (-not $r -or -not (Test-Path -LiteralPath $r)) { continue }
                    $ancora = Join-Path $p.FullName 'AppData'
                    if (-not (Assert-NoUnsafeReparsePointChain -Caminho $r -Ancora $ancora -Rotulo "$($def.Nome) ($($p.Name))" -ConfirmarResolucao)) { $ok = $false }
                }
                if (-not $ok) {
                    Write-Log "$($def.Nome) ($($p.Name)) — NÃO SUPORTADO/IGNORADO: raiz com link inseguro na cadeia." 'SKIP'
                    continue
                }

                $canal = Split-Path (Split-Path $def.RaizesRelativas[$i] -Parent) -Leaf
                $achados += [pscustomobject]@{
                    Navegador = $def.Chave          # compatibilidade v7.1.1
                    NomeExibicao = $def.Nome
                    Chave = $def.Chave
                    Familia = $def.Familia
                    UsuarioPasta = $p.Name
                    Raiz = $raiz
                    RaizCache = $raizCache
                    Processo = @($def.Processos)[0] # compatibilidade v7.1.1
                    Processos = @($def.Processos)
                    Layout = $def.LayoutPerfis
                    PadroesExecutablePath = @($def.PadroesExecutablePath)
                    Canal = $canal
                    SubpastasCache = $def.SubpastasCache
                    SubpastasCacheRaiz = $def.SubpastasCacheRaiz
                    Portatil = $false
                    Evidencia = $evidencia
                    Suportado = $true
                }
            }
        }
    }

    # ---- Portáteis: somente raízes explicitamente configuradas ----
    # Formato NOVO (NavegadoresPortateisConfigurados) tem precedência: o navegador
    # é declarado, não adivinhado pelo nome da pasta. O formato legado
    # (RaizesNavegadoresPortateis) continua funcionando, com identificação
    # conservadora por nome de pasta e registro de que é legado.
    $entradasPortateis = @()
    foreach ($item in @($Script:Config.NavegadoresPortateisConfigurados)) {
        if (-not $item) { continue }
        $nomeNav = $null; $raizNav = $null
        try { $nomeNav = "$($item.Navegador)"; $raizNav = "$($item.Raiz)" } catch { <# item fora do formato: a linha seguinte registra o aviso e o ignora #> }
        if (-not $nomeNav -or -not $raizNav) { Write-Log 'NavegadoresPortateisConfigurados: item sem Navegador/Raiz — ignorado.' 'AVISO'; continue }
        $entradasPortateis += [pscustomobject]@{ Chave = $nomeNav; Raiz = $raizNav; Legado = $false }
    }
    $raizesNovas = @($entradasPortateis | ForEach-Object { Get-CaminhoNormalizado $_.Raiz })
    foreach ($raizCfg in @($Script:Config.RaizesNavegadoresPortateis)) {
        if (-not $raizCfg) { continue }
        $rn = Get-CaminhoNormalizado $raizCfg
        if ($rn -and ($raizesNovas -contains $rn)) { continue }   # formato novo prevalece
        $entradasPortateis += [pscustomobject]@{ Chave = $null; Raiz = $raizCfg; Legado = $true }
    }

    foreach ($ent in $entradasPortateis) {
        if (-not (Test-RaizPortatilPermitida -Raiz $ent.Raiz)) { continue }
        $full = Get-CaminhoNormalizado $ent.Raiz

        if ($ent.Legado) {
            Write-Log "RaizesNavegadoresPortateis é FORMATO LEGADO: o navegador será deduzido do nome da pasta. Prefira NavegadoresPortateisConfigurados (Navegador + Raiz)." 'AVISO'
            $def = $catalogo | Where-Object { (Test-NavegadorHabilitado -Def $_) -and ($full -match [regex]::Escape($_.Chave)) } | Select-Object -First 1
        } else {
            $def = $catalogo | Where-Object { $_.Chave -ieq $ent.Chave } | Select-Object -First 1
            if ($def -and -not (Test-NavegadorHabilitado -Def $def)) {
                Write-Log "Portátil '$($ent.Chave)' está desabilitado na configuração — ignorado: $full" 'SKIP'
                continue
            }
        }
        if (-not $def) {
            # Sem definição explícita não há limpeza: layout desconhecido.
            Write-Log "Raiz portátil sem navegador reconhecido no catálogo — NÃO SUPORTADO/IGNORADO: $full" 'SKIP'
            continue
        }
        $Script:RaizesPortateisEfetivas = @(@($Script:RaizesPortateisEfetivas) + @($full) | Select-Object -Unique)
        Write-Log "Navegador portátil habilitado por configuração explícita: $($def.Nome) em $full" 'AVISO'
        $achados += [pscustomobject]@{
            Navegador = $def.Chave; NomeExibicao = ($def.Nome + ' (portátil)'); Chave = $def.Chave
            Familia = $def.Familia; UsuarioPasta = '(portátil)'
            Raiz = $full; RaizCache = $null
            Processo = @($def.Processos)[0]; Processos = @($def.Processos)
            Layout = $def.LayoutPerfis; PadroesExecutablePath = @($def.PadroesExecutablePath); Canal = 'Portátil'
            SubpastasCache = $def.SubpastasCache; SubpastasCacheRaiz = $def.SubpastasCacheRaiz
            Portatil = $true; Evidencia = 'raiz configurada'; Suportado = $true
        }
    }

    return $achados
}

function Test-NavegadorEmUso {
    <# Mantida por compatibilidade: "existe algum processo com este nome?" #>
    param([string]$Processo)
    try { return [bool](Get-Process -Name $Processo -ErrorAction SilentlyContinue) } catch { return $false }
}

function Get-SidsDonosDeProcesso {
    <#
      SIDs proprietários dos processos de um executável (ex.: chrome).
      Retorna:
        Sids       - SIDs distintos que possuem o processo aberto
        Confiavel  - $false se algum dono não pôde ser determinado
      Permite limpar o Chrome do usuário B mesmo com o Chrome do usuário A aberto,
      SEM adivinhar: na dúvida, Confiavel=$false e o chamador ignora.
    #>
    param([Parameter(Mandatory = $true)][string]$Processo)

    $sids = @(); $confiavel = $true; $detalhes = @()
    try {
        $procs = @(Get-CimInstance -ClassName Win32_Process -Filter "Name='$Processo.exe'" -ErrorAction Stop)
    } catch {
        Write-Log ("Não foi possível enumerar processos de {0} ({1})." -f $Processo, (Get-ErroDescricao $_)) 'AVISO'
        return [pscustomobject]@{ Sids = @(); Confiavel = $false }
    }
    if ($procs.Count -eq 0) { return [pscustomobject]@{ Sids = @(); Confiavel = $true } }

    foreach ($pr in $procs) {
        try {
            $o = Invoke-CimMethod -InputObject $pr -MethodName GetOwnerSid -ErrorAction Stop
            if ($o.ReturnValue -eq 0 -and $o.Sid) {
                $sids += $o.Sid
                $detalhes += [pscustomobject]@{ Sid = $o.Sid; ProcessId = $pr.ProcessId; ExecutablePath = $pr.ExecutablePath }
            } else { $confiavel = $false }
        } catch { $confiavel = $false }
    }
    return [pscustomobject]@{ Sids = @($sids | Select-Object -Unique); Confiavel = $confiavel; Detalhes = @($detalhes) }
}

function Get-SidsDonosDeProcessos {
    <#
      Agrega os donos de VÁRIOS executáveis (canais Stable/Beta/Dev do mesmo
      navegador). 7.2.1: quando -RaizesEsperadas é informado e o nome do
      executável é genérico (browser.exe, opera.exe...), o ExecutablePath do
      processo precisa bater com a instalação esperada. Não sendo possível
      comprovar, Confiavel=$false e o chamador poupa TODOS os perfis daquele
      navegador. CommandLine não é lido nem registrado.
    #>
    param([Parameter(Mandatory = $true)][string[]]$Processos,
          [string[]]$RaizesEsperadas = @(),
          [string[]]$PadroesExecutablePath = @())

    $sids = @(); $confiavel = $true; $algumAberto = $false; $ignorados = 0
    $genericos = @('browser', 'opera', 'firefox', 'chromium')

    foreach ($proc in ($Processos | Select-Object -Unique)) {
        $r = Get-SidsDonosDeProcesso -Processo $proc
        if (-not $r.Confiavel) { $confiavel = $false }
        if ($r.Sids.Count -eq 0) { continue }

        $ehGenerico = ($genericos -icontains $proc) -and (@($RaizesEsperadas).Count -gt 0)
        if (-not $ehGenerico) { $algumAberto = $true; $sids += $r.Sids; continue }

        foreach ($d in @($r.Detalhes)) {
            if (-not $d.ExecutablePath) {
                # Sem caminho do executável não dá para provar de quem é o processo.
                $confiavel = $false; $ignorados++
                continue
            }
            # 7.2.2 — comparação contra os PADRÕES DECLARADOS pelo catálogo.
            # A v7.2.1 derivava um fragmento da pasta de DADOS ("Opera Software"),
            # o que não descreve onde o binário fica instalado.
            $bate = $false
            foreach ($padrao in $PadroesExecutablePath) {
                if ($padrao -and ($d.ExecutablePath -like $padrao)) { $bate = $true; break }
            }
            if (-not $bate -and @($PadroesExecutablePath).Count -eq 0) {
                # Sem padrão declarado não há como provar: permanece indeterminado.
                $bate = $false
            }
            if ($bate) { $algumAberto = $true; $sids += $d.Sid }
            else {
                Write-Log ("Processo '{0}.exe' (PID {1}) não corresponde à instalação esperada — proprietário indeterminado." -f $proc, $d.ProcessId) 'DETAL' -SemConsole
                $confiavel = $false; $ignorados++
            }
        }
    }
    if ($ignorados -gt 0) { Write-Log ("{0} processo(s) de nome genérico não puderam ser atribuídos com segurança." -f $ignorados) 'INFO' -SemConsole }
    return [pscustomobject]@{ Sids = @($sids | Select-Object -Unique); Confiavel = $confiavel; AlgumAberto = $algumAberto }
}

function Get-SidDoPerfilPorPasta {
    <# SID do perfil cuja pasta corresponde ao nome informado (via ProfileList). #>
    param([Parameter(Mandatory = $true)][string]$PastaPerfil)
    try {
        $alvo = Get-CaminhoNormalizado (Join-Path $Script:RaizPerfis $PastaPerfil)
        foreach ($p in (Get-CimInstance -ClassName Win32_UserProfile -ErrorAction Stop)) {
            if ($p.LocalPath -and ((Get-CaminhoNormalizado $p.LocalPath) -ieq $alvo)) { return $p.SID }
        }
    } catch { <# WMI indisponível: devolve $null (pasta sem dono identificado) #> }
    return $null
}

function Clear-ChromiumCache {
    <#
      Chromium e derivados. Somente subpastas declaradas no catálogo, validadas
      por Test-AlvoDeCacheValido. Layout 'PerfilUnico' (Opera) trata a própria
      raiz como perfil; 'UserData' percorre Default / Profile N.
      Assinatura preservada da v7.1.1.
    #>
    param($Alvo)

    $caches     = if ($Alvo.PSObject.Properties.Name -contains 'SubpastasCache' -and $Alvo.SubpastasCache) { @($Alvo.SubpastasCache) } else { @('Cache', 'Code Cache', 'GPUCache') }
    $cachesRaiz = if ($Alvo.PSObject.Properties.Name -contains 'SubpastasCacheRaiz' -and $Alvo.SubpastasCacheRaiz) { @($Alvo.SubpastasCacheRaiz) } else { @() }
    $layout     = if ($Alvo.PSObject.Properties.Name -contains 'Layout' -and $Alvo.Layout) { $Alvo.Layout } else { 'UserData' }
    $nome       = if ($Alvo.PSObject.Properties.Name -contains 'NomeExibicao' -and $Alvo.NomeExibicao) { $Alvo.NomeExibicao } else { $Alvo.Navegador }
    $parcial    = $false

    # Caches na raiz (ShaderCache etc.), inclusive na raiz de cache separada.
    foreach ($raizBase in @($Alvo.Raiz, $Alvo.RaizCache)) {
        if (-not $raizBase -or -not (Test-Path -LiteralPath $raizBase)) { continue }
        foreach ($sc in $cachesRaiz) {
            $r = Clear-CacheDeNavegador -RaizPerfilInterno $raizBase -SubRelativa $sc -CachesPermitidos $cachesRaiz -Rotulo "$nome $sc ($($Alvo.UsuarioPasta))"
            if ($r.Ignorados -gt 0) { $parcial = $true }
        }
    }

    # Mesma enumeração usada para montar a lista branca (fonte única).
    $raizesPerfil = @(Get-PerfisDeNavegador -Alvo $Alvo)

    Write-Log "$nome ($($Alvo.UsuarioPasta)) — canal '$($Alvo.Canal)': $($raizesPerfil.Count) perfil(is) interno(s)." 'INFO'
    foreach ($pi in $raizesPerfil) {
        foreach ($sc in $caches) {
            $r = Clear-CacheDeNavegador -RaizPerfilInterno $pi.Caminho -SubRelativa $sc -CachesPermitidos $caches -Rotulo "$nome [$($pi.Nome)] $sc ($($Alvo.UsuarioPasta))"
            if ($r.Ignorados -gt 0) { $parcial = $true }
        }
    }
    return $parcial
}

function Clear-FirefoxCache {
    <#
      Gecko (Firefox, Waterfox, LibreWolf, Pale Moon, Tor Browser portátil).
      Nome mantido da v7.1.1 por compatibilidade com os chamadores existentes.
      Preserva places.sqlite, cookies.sqlite, logins.json, key4.db, cert9.db,
      permissions.sqlite, extensions, sessionstore e preferências.
    #>
    param($Alvo)

    $caches = if ($Alvo.PSObject.Properties.Name -contains 'SubpastasCache' -and $Alvo.SubpastasCache) { @($Alvo.SubpastasCache) } else { @('cache2', 'startupCache', 'thumbnails', 'shader-cache', 'OfflineCache', 'jumpListCache') }
    $nome   = if ($Alvo.PSObject.Properties.Name -contains 'NomeExibicao' -and $Alvo.NomeExibicao) { $Alvo.NomeExibicao } else { $Alvo.Navegador }
    $parcial = $false

    # Mesma enumeração usada para montar a lista branca (inclui profiles.ini).
    foreach ($fp in (Get-PerfisDeNavegador -Alvo $Alvo)) {
        foreach ($sc in $caches) {
            $r = Clear-CacheDeNavegador -RaizPerfilInterno $fp.Caminho -SubRelativa $sc -CachesPermitidos $caches -Rotulo "$nome [$($fp.Nome)] $sc ($($Alvo.UsuarioPasta))"
            if ($r.Ignorados -gt 0) { $parcial = $true }
        }
    }
    return $parcial
}

function Remove-FirefoxPersonalDataSafely {
    <#
      7.2.2 — motor DEDICADO da limpeza avançada do Firefox.

      Por que existe: Remove-TemporaryItemSafely valida contra a lista branca de
      CACHES (granular desde a 7.2.1). cookies.sqlite e places.sqlite ficam na
      raiz do perfil, não em um cache, então a rotina avançada estava sendo
      bloqueada. Ampliar a lista branca para o perfil inteiro seria o remédio
      errado: autorizaria também logins.json, key4.db e cert9.db.

      Este motor não consulta a lista branca de caches. Ele exige:
        - nome de arquivo na lista FECHADA autorizada;
        - perfil vindo de Get-PerfisDeNavegador (catálogo + profiles.ini);
        - arquivo diretamente dentro daquele perfil (nunca em subpasta);
        - cadeia de ancestrais sem reparse point;
        - arquivo comum (não link, não diretório).
      Qualquer dúvida => não remove e registra o motivo.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$CaminhoPerfil,
        [Parameter(Mandatory = $true)][string]$NomeArquivo,
        [Parameter(Mandatory = $true)]$Alvo
    )

    $res = [pscustomobject]@{ Removido = $false; Falhou = $false; Motivo = '' }

    # 1) nome exato autorizado
    if ($Script:ArquivosPessoaisFirefoxAutorizados -notcontains $NomeArquivo) {
        Write-Log "BLOQUEADO: '$NomeArquivo' não está na lista de dados pessoais autorizados." 'AVISO'
        $res.Motivo = 'nome não autorizado'; return $res
    }
    # 2) contexto: nunca em Corporativo/auditoria/destrutivo travado
    if (-not (Assert-OperationAllowed -Operacao Limpeza)) { $res.Motivo = 'contexto não permite'; return $res }
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo' -or $Script:Estado.DestrutivoBloqueado) {
        $res.Motivo = 'proibido neste modo'; return $res
    }

    $perfil = Get-CaminhoNormalizado $CaminhoPerfil
    if (-not $perfil) { $res.Motivo = 'perfil não normalizável'; return $res }

    # 3) o perfil precisa ser um dos perfis reconhecidos deste navegador
    $reconhecido = @(Get-PerfisDeNavegador -Alvo $Alvo | ForEach-Object { $_.Caminho })
    if ($reconhecido -notcontains $perfil) {
        Write-Log "BLOQUEADO: '$perfil' não é um perfil Gecko reconhecido deste navegador." 'AVISO'
        $res.Motivo = 'perfil não reconhecido'; return $res
    }

    # 4) arquivo diretamente no perfil (sem subpastas, sem travessia)
    $alvoArq = Get-CaminhoNormalizado (Join-Path $perfil $NomeArquivo)
    if (-not $alvoArq) { $res.Motivo = 'caminho inválido'; return $res }
    if ((Get-CaminhoNormalizado (Split-Path $alvoArq -Parent)) -ine $perfil) {
        Write-Log "BLOQUEADO: '$alvoArq' não está diretamente dentro do perfil." 'AVISO'
        $res.Motivo = 'fora do perfil'; return $res
    }
    if ((Split-Path $alvoArq -Leaf) -cne $NomeArquivo) { $res.Motivo = 'nome divergente'; return $res }
    if (-not (Test-Path -LiteralPath $alvoArq)) { $res.Motivo = 'inexistente'; return $res }

    # 5) cadeia de ancestrais até a raiz de perfis do navegador
    $ancora = Get-CaminhoNormalizado $(if ($Alvo.RaizCache -and (Test-CaminhoSobAncora -Caminho $perfil -Ancora (Get-CaminhoNormalizado $Alvo.RaizCache))) { $Alvo.RaizCache } else { $Alvo.Raiz })
    if (-not $ancora -or -not (Assert-NoUnsafeReparsePointChain -Caminho $alvoArq -Ancora $ancora -Rotulo 'Dados pessoais Firefox' -ConfirmarResolucao)) {
        $res.Falhou = $true; $res.Motivo = 'cadeia insegura'; return $res
    }

    # 6) precisa ser arquivo comum
    $item = $null
    try { $item = Get-Item -LiteralPath $alvoArq -Force -ErrorAction Stop }
    catch { $res.Falhou = $true; $res.Motivo = 'inacessível'; return $res }
    if ($item.PSIsContainer -or (Test-EhReparsePoint $item)) {
        Write-Log "BLOQUEADO: '$alvoArq' é diretório ou link." 'AVISO'
        $res.Motivo = 'não é arquivo comum'; return $res
    }

    $tam = 0.0
    try { $tam = [double]$item.Length } catch { <# item sem tamanho legível: conta 0 byte no total liberado #> }

    if ($Script:Estado.Simulacao) {
        Write-Log ("[SIMULAÇÃO] DADO PESSOAL seria removido: {0} ({1})" -f $alvoArq, (Format-Bytes $tam)) 'AVISO'
        # 7.8 (QA-03) — contador SIMULADO (antes somava no real)
        Add-ContadorExecucao -Nome 'ArquivosRemovidos'; Add-ContadorExecucao -Nome 'EspacoLiberado' -Valor $tam
        $res.Removido = $true; return $res
    }
    try {
        Remove-Item -LiteralPath $alvoArq -Force -ErrorAction Stop
        $Script:Stats.ArquivosRemovidos++
        $Script:Stats.EspacoLiberado += $tam
        Write-Log ("DADO PESSOAL removido (autorizado): {0} ({1})" -f $alvoArq, (Format-Bytes $tam)) 'AVISO'
        $res.Removido = $true
    } catch {
        Write-Log ("Dado pessoal NÃO removido: {0} ({1})" -f $alvoArq, (Get-ErroDescricao $_)) 'AVISO'
        $Script:Stats.ArquivosIgnorados++
        $res.Falhou = $true; $res.Motivo = 'falha na remoção'
    }
    return $res
}

function Clear-FirefoxPersonalData {
    <#
      SEÇÃO AVANÇADA — herdada do Limpeza_Total.bat original.
      Remove cookies.sqlite e places.sqlite (HISTÓRICO e FAVORITOS) do Firefox.
      Nunca faz parte da limpeza padrão, de 'Tudo' ou do modo Corporativo.
    #>
    if (-not $Script:Config.LimparDadosPessoaisFirefox) { return }
    if ($Script:Estado.ModoEfetivo -eq 'Corporativo') {
        Write-Log 'LimparDadosPessoaisFirefox ignorado: proibido em modo Corporativo não assistido.' 'SKIP'
        Set-StatusModulo 'Dados pessoais Firefox' 'BLOQUEADO'; return
    }
    if ($Script:Estado.DestrutivoBloqueado) {
        Write-Log 'LimparDadosPessoaisFirefox ignorado: operações destrutivas travadas nesta execução.' 'SKIP'
        Set-StatusModulo 'Dados pessoais Firefox' 'BLOQUEADO'; return
    }

    Write-Titulo 'AVANÇADO — DADOS PESSOAIS DO FIREFOX'
    Write-Log 'Serão removidos: cookies.sqlite (cookies e sessões abertas) e places.sqlite (HISTÓRICO e FAVORITOS).' 'AVISO'
    Write-Log 'NÃO são removidos: logins.json, key4.db, cert9.db (senhas e certificados), extensões nem preferências.' 'INFO'

    # Com o Firefox aberto, remoção parcial corromperia o perfil: nunca tentar.
    $donosFx = Get-SidsDonosDeProcessos -Processos @('firefox')
    if ($donosFx.AlgumAberto -or -not $donosFx.Confiavel) {
        Write-Log 'Firefox em execução (ou proprietário indeterminado) — remoção de dados pessoais IGNORADA. Nenhum processo é encerrado.' 'SKIP'
        Set-StatusModulo 'Dados pessoais Firefox' 'IGNORADO'; return
    }

    if (-not $Script:Estado.Simulacao -and -not $NaoPausar -and -not $Silencioso) {
        if ((Read-Host '  Digite CONFIRMAR para remover esses dados (ENTER cancela)') -cne 'CONFIRMAR') {
            Write-Log 'Remoção de dados pessoais do Firefox cancelada pelo operador.' 'OK'
            Set-StatusModulo 'Dados pessoais Firefox' 'IGNORADO'; return
        }
    } elseif (-not $Script:Estado.Simulacao) {
        Write-Log 'Sem operador presente para confirmar — dados pessoais preservados.' 'SKIP'
        Set-StatusModulo 'Dados pessoais Firefox' 'BLOQUEADO'; return
    }

    $tot = 0; $falhas = 0
    # Mesma fonte de perfis usada pela limpeza de cache (catálogo + profiles.ini):
    # se divergissem, "perfil" significaria coisas diferentes nas duas rotinas.
    foreach ($a in (Get-NavegadoresInstalados | Where-Object { $_.Familia -eq 'Gecko' -and $_.Chave -eq 'Firefox' })) {
        $sidDono = if ($a.Portatil) { $null } else { Get-SidDoPerfilPorPasta -PastaPerfil $a.UsuarioPasta }
        if ($sidDono -and ($donosFx.Sids -contains $sidDono)) {
            Write-Log "Perfil $($a.UsuarioPasta) está com o Firefox aberto — dados pessoais preservados." 'SKIP'
            continue
        }
        foreach ($fp in (Get-PerfisDeNavegador -Alvo $a)) {
            foreach ($arq in $Script:ArquivosPessoaisFirefoxAutorizados) {
                $r = Remove-FirefoxPersonalDataSafely -CaminhoPerfil $fp.Caminho -NomeArquivo $arq -Alvo $a
                if ($r.Removido) { $tot++ } elseif ($r.Falhou) { $falhas++ }
            }
        }
    }
    Set-StatusModulo 'Dados pessoais Firefox' $(if ($Script:Estado.Simulacao) { 'SIMULADO' }
                                               elseif ($falhas -gt 0 -and $tot -gt 0) { 'PARCIAL' }
                                               elseif ($falhas -gt 0) { 'FALHOU' }
                                               elseif ($tot -gt 0) { 'CONCLUÍDO' }
                                               else { 'NÃO EXECUTADO' })
}

<#
EFEITO (disco): limpa só os caches dos navegadores instalados (senhas, cookies, favoritos, histórico, extensões e sessões
ficam), perfil a perfil e respeitando navegador em uso; registra o status de cada navegador.
#>
function Clear-BrowserCaches {
    Write-Titulo 'LIMPEZA DE CACHES DE NAVEGADORES'
    Write-Log 'Senhas, cookies, favoritos, histórico, extensões, sessões e configurações são PRESERVADOS por esta rotina.' 'INFO'

    $alvos = Get-NavegadoresInstalados
    $chaves = @(Get-CatalogoNavegadores | ForEach-Object { $_.Chave })

    if ($alvos.Count -eq 0) {
        Write-Log 'Nenhum navegador suportado encontrado (nenhuma raiz de dados reconhecida).' 'INFO'
        foreach ($n in @('Chrome', 'Edge', 'Firefox')) { Set-StatusModulo $n 'NÃO EXECUTADO' }
        return
    }

    Write-Log ("Navegadores detectados: {0}" -f (($alvos | ForEach-Object { "$($_.NomeExibicao)/$($_.UsuarioPasta)" }) -join ', ')) 'INFO'
    foreach ($a in $alvos) {
        Write-Log ("Detectado: {0} | família {1} | perfil do Windows {2} | canal {3} | raiz {4} | evidência auxiliar: {5}" -f `
            $a.NomeExibicao, $a.Familia, $a.UsuarioPasta, $a.Canal, $a.Raiz, $(if ($a.Evidencia) { $a.Evidencia } else { 'nenhuma' })) 'DETAL' -SemConsole
    }
    foreach ($c in $chaves) {
        if (-not (@($alvos.Chave) -contains $c)) { Set-StatusModulo $c 'NÃO EXECUTADO' }
    }

    $perfisAtivos = Get-PerfisAtivos

    foreach ($nav in $chaves) {
        $doNav = @($alvos | Where-Object { $_.Navegador -eq $nav })
        if ($doNav.Count -eq 0) { Set-StatusModulo $nav 'NÃO EXECUTADO'; continue }

        $procs = @(@($doNav)[0].Processos)
        if (-not $procs -or $procs.Count -eq 0) { $procs = @(@($doNav)[0].Processo) }
        $raizesEsperadas = @(@($doNav) | ForEach-Object { $_.Raiz })
        $padroesExe = @(@($doNav) | ForEach-Object { $_.PadroesExecutablePath } | Where-Object { $_ } | Select-Object -Unique)
        $donos = Get-SidsDonosDeProcessos -Processos $procs -RaizesEsperadas $raizesEsperadas -PadroesExecutablePath $padroesExe
        $emUso = $donos.AlgumAberto -or (@($procs | Where-Object { Test-NavegadorEmUso -Processo $_ }).Count -gt 0)

        if ($emUso -and $Script:Config.IgnorarNavegadoresEmUso -and -not $donos.Confiavel) {
            # Não foi possível saber DE QUEM é o processo: ignora o navegador inteiro.
            Write-Log "$nav em execução e proprietário indeterminado — limpeza ignorada por precaução (nenhum processo é encerrado)." 'SKIP'
            Set-StatusModulo $nav 'IGNORADO'; continue
        }
        if ($emUso) { Write-Log "$nav em execução (processos: $($procs -join ', ') | SIDs distintos: $($donos.Sids.Count)) — nenhum processo será encerrado." 'AVISO' }

        $parcial = $false; $algumIgnorado = $false; $algumLimpo = $false
        foreach ($a in $doNav) {
            # Correlação processo -> SID -> perfil: só o dono do processo é poupado.
            $sidPerfil = if ($a.Portatil) { $null } else { Get-SidDoPerfilPorPasta -PastaPerfil $a.UsuarioPasta }
            $donoAberto = $sidPerfil -and ($donos.Sids -contains $sidPerfil)
            $indeterminado = (-not $sidPerfil)   # portátil também cai aqui: dono não comprovável

            if ($emUso -and $Script:Config.IgnorarNavegadoresEmUso -and ($donoAberto -or $indeterminado)) {
                $motivo = if ($donoAberto) { "o próprio usuário está com o $nav aberto" } else { 'não foi possível confirmar o SID deste perfil' }
                Write-Log "$nav ($($a.UsuarioPasta)) — limpeza ignorada: $motivo." 'SKIP'
                $algumIgnorado = $true
                continue
            }
            if ($perfisAtivos.ContainsKey($a.UsuarioPasta.ToLower())) {
                Write-Log "Perfil ativo detectado ($($a.UsuarioPasta)) — limpeza conservadora; arquivos bloqueados serão preservados." 'INFO'
            }
            $p = if ($a.Familia -eq 'Chromium') { Clear-ChromiumCache -Alvo $a } else { Clear-FirefoxCache -Alvo $a }
            $algumLimpo = $true
            if ($p) { $parcial = $true }
        }
        Set-StatusModulo $nav $(if ($Script:Estado.Simulacao) { 'SIMULADO' }
                                elseif (-not $algumLimpo -and $algumIgnorado) { 'IGNORADO' }
                                elseif ($parcial -or $algumIgnorado) { 'PARCIAL' }
                                else { 'CONCLUÍDO' })
    }

    Clear-FirefoxPersonalData
}
