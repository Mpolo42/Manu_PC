# Manutenção Windows Unificada — módulo ManutencaoWindows
# 05-Seguranca-Caminhos
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 5 — SEGURANÇA DE CAMINHOS (defesa em profundidade)
# =============================================================================

function Test-CaminhoTotalmenteQualificado {
    <#
      7.2.1 — caminho totalmente qualificado, com o mesmo resultado no
      Windows PowerShell 5.1 e no PowerShell 7.
        Aceita : C:\pasta   \\servidor\share\pasta
        Recusa : pasta\x (relativo), \pasta (raiz do drive atual),
                 C:pasta  (drive-relative: depende do diretório atual do volume)
      [IO.Path]::IsPathFullyQualified só existe no .NET Core/PS7, por isso a
      checagem é textual e idêntica nas duas edições.
    #>
    param([string]$Caminho)
    if ([string]::IsNullOrWhiteSpace($Caminho)) { return $false }
    if ($Caminho -match '^[A-Za-z]:[\\/]') { return $true }
    # 7.2.2 — UNC precisa de servidor E compartilhamento:
    #   válido  : \\servidor\share   \\servidor\share\pasta
    #   inválido: \\servidor   \\   \\servidor\
    if ($Caminho -match '^[\\/]{2}[^\\/]+[\\/][^\\/]+') { return $true }
    return $false
}

function Get-CaminhoNormalizado {
    <#
      7.2.1 — a raiz de volume NUNCA é rebaixada para a forma drive-relative:
        C:\           -> C:\        (antes virava "C:", que é drive-relative)
        C:\Temp\      -> C:\Temp
        D:\           -> D:\
        \\srv\share\ -> \\srv\share   (raiz UNC canônica)
      "C:" sem barra depende do diretório atual daquele volume e por isso jamais
      pode servir de âncora de segurança.
    #>
    param([string]$Caminho)
    if ([string]::IsNullOrWhiteSpace($Caminho)) { return $null }

    $full = $null
    try { $full = [IO.Path]::GetFullPath($Caminho) } catch { return $null }
    if (-not $full) { return $null }

    if ($full -match '^[A-Za-z]:\\?$') { return ($full.Substring(0, 2) + '\') }

    $semBarra = $full.TrimEnd('\')
    if (-not $semBarra) { return $full }
    if ($semBarra -match '^\\\\[^\\]+\\[^\\]+$') { return $semBarra }
    return $semBarra
}

function Get-PrefixoDeAncora {
    <#
      'C:\' -> 'C:\'   |   'C:\Users' -> 'C:\Users\'
      7.3.0: usa o separador da plataforma ([IO.Path]::DirectorySeparatorChar).
      No Windows é '\' — comportamento idêntico ao anterior; fora do Windows
      permite que a suíte portátil exercite a validação de cadeia de verdade.
    #>
    param([string]$Ancora)
    if (-not $Ancora) { return $null }
    $sep = [string][IO.Path]::DirectorySeparatorChar
    if ($Ancora.EndsWith($sep) -or $Ancora.EndsWith('\')) { return $Ancora }
    return ($Ancora + $sep)
}

function Test-CaminhoSobAncora {
    <#
      $Caminho é a própria âncora ou está abaixo dela. Usa Get-PrefixoDeAncora
      para não produzir 'C:\\' quando a âncora é a raiz do volume.
    #>
    param([string]$Caminho, [string]$Ancora)
    if (-not $Caminho -or -not $Ancora) { return $false }
    if ($Caminho -ieq $Ancora) { return $true }
    $pref = Get-PrefixoDeAncora $Ancora
    if (-not $pref) { return $false }
    return $Caminho.StartsWith($pref, [StringComparison]::OrdinalIgnoreCase)
}

<#
Caminho crítico: $true para vazio, raiz de unidade (até 3 caracteres) ou caminho da lista $Script:CaminhosCriticos.
Recebe o caminho já normalizado (Get-CaminhoNormalizado). É a trava que impede limpar ou remover pastas do sistema.
#>
function Test-CaminhoCritico {
    param([string]$CaminhoNormalizado)
    if (-not $CaminhoNormalizado -or $CaminhoNormalizado.Length -le 3) { return $true }
    foreach ($c in $Script:CaminhosCriticos) {
        $n = Get-CaminhoNormalizado $c
        if ($n -and ($CaminhoNormalizado -ieq $n)) { return $true }
    }
    return $false
}

<#
$true quando o item é um ponto de nova análise (link simbólico, junção e similares), para não seguir o vínculo.
#>
function Test-EhReparsePoint {
    param($Item)
    return [bool]($Item.Attributes -band [IO.FileAttributes]::ReparsePoint)
}

<#
Alvo de um vínculo (link simbólico ou junção): pelas propriedades Target/LinkTarget do item e, sem elas, pela listagem
"dir /al" da pasta pai. Devolve $null quando o alvo não pode ser lido.
#>
function Get-AlvoDoLink {
    param($Item)
    try {
        if ($Item.PSObject.Properties.Name -contains 'Target' -and $Item.Target) { return @($Item.Target)[0] }
        if ($Item.PSObject.Properties.Name -contains 'LinkTarget' -and $Item.LinkTarget) { return $Item.LinkTarget }
    } catch { <# propriedades de vínculo ausentes nesta versão do PowerShell: tenta pelo dir /al abaixo #> }
    try {
        $r = Invoke-NativeCommand -Arquivo 'cmd.exe' -Argumentos @('/c', 'dir', '/al', (Split-Path $Item.FullName -Parent))
        if ($r.Saida -match ([regex]::Escape($Item.Name) + '\s*\[([^\]]+)\]')) { return $Matches[1] }
    } catch { <# dir /al falhou: alvo desconhecido ($null) #> }
    return $null
}

function Initialize-RaizesTemporarias {
    <# Lista branca do MOTOR DE LIMPEZA (não vale para exclusão de perfil). #>
    param($Config)
    # 7.2.2 — reconstrução LIMPA: sem isto, desligar um navegador no menu
    # deixaria os caches dele autorizados pelo resto da sessão.
    $Script:RaizesTemporarias = @()
    $Script:CachesNavegadorAutorizados = @()
    $Script:RaizesPortateisEfetivas = @()

    $raizes = @()
    if ($Config.LimparWindowsTemp) { $raizes += (Join-Path $env:SystemRoot 'Temp') }
    if ($Config.LimparPrefetch)    { $raizes += (Join-Path $env:SystemRoot 'Prefetch') }

    foreach ($p in (Get-PerfisNoDisco)) {
        $local = Join-Path $p.FullName 'AppData\Local'
        if ($Config.LimparUserTemp) {
            $raizes += (Join-Path $local 'Temp')
            $raizes += (Join-Path $local 'Microsoft\Windows\INetCache')
            $raizes += (Join-Path $local 'Microsoft\Windows\WER')
            $raizes += (Join-Path $local 'CrashDumps')
        }
    }

    # ------------------------------------------------------------------------
    # 7.2.1 — CORREÇÃO P0: a lista branca dos navegadores é GERADA PELO CATÁLOGO.
    # Antes, o catálogo conhecia 15 navegadores mas a lista branca só continha
    # Chrome/Edge/Firefox: Brave, Opera, Vivaldi, Yandex, Waterfox, LibreWolf,
    # Pale Moon, Avast e AVG eram detectados, entravam em Clear-TargetFolder e
    # eram BLOQUEADOS por Assert-CaminhoTemporario. Nunca mais duas listas.
    # ------------------------------------------------------------------------
    $Script:RaizesTemporarias = @($raizes | Where-Object { $_ } | Select-Object -Unique)

    $cachesNav = @()
    try {
        foreach ($alvo in (Get-NavegadoresInstalados)) {
            $declarados = Get-CachesDeclaradosDeNavegador -Alvo $alvo
            foreach ($c in $declarados) {
                $cn = Get-CaminhoNormalizado $c
                if (-not $cn) { continue }
                if (Test-CaminhoCritico $cn) { Write-Log "Cache declarado recusado (caminho crítico): $cn" 'AVISO'; continue }
                $cachesNav += $cn
            }
            Write-Log ("Lista branca: {0} ({1}) — {2} cache(s) autorizado(s)." -f $alvo.NomeExibicao, $alvo.UsuarioPasta, $declarados.Count) 'DETAL' -SemConsole
        }
    } catch {
        Write-Log ("Falha ao montar a lista branca de navegadores: {0}" -f (Get-ErroDescricao $_)) 'AVISO'
    }

    $Script:RaizesTemporarias = @(@($Script:RaizesTemporarias) + @($cachesNav) | Where-Object { $_ } | Select-Object -Unique)
    $Script:CachesNavegadorAutorizados = @($cachesNav)

    # Snapshot para o relatório (item 12): nada de redescobrir na serialização.
    try {
        $Script:Estado.NavegadoresDetectados = @(Get-NavegadoresInstalados | ForEach-Object {
            [ordered]@{ Navegador = $_.NomeExibicao; Familia = $_.Familia; PerfilWindows = $_.UsuarioPasta
                        Canal = $_.Canal; Portatil = $_.Portatil }
        })
    } catch { $Script:Estado.NavegadoresDetectados = @() }
    Write-Log ('Lista branca de limpeza: {0} raiz(es) autorizada(s), das quais {1} são caches de navegador declarados pelo catálogo.' -f `
        $Script:RaizesTemporarias.Count, @($Script:CachesNavegadorAutorizados).Count) 'INFO' -SemConsole
    foreach ($r in $Script:RaizesTemporarias) { Write-Log "Raiz autorizada (limpeza): $r" 'DETAL' -SemConsole }
}

function Assert-OperationAllowed {
    <#
      Defesa em profundidade — verificação de CONTEXTO, chamada de dentro de cada
      função destrutiva (nunca se confia no chamador).
        Limpeza : proibida em modo Auditoria e com destrutivo travado.
        Perfil  : exige elevação e a autorização da regra (7.3.4: sem travas de
                  configuração — continuam a trava destrutiva da execução, o
                  escopo, o Entra ID sempre preservado e o tipo indeterminado).
      Retorna $true quando a operação pode prosseguir.
    #>
    param([ValidateSet('Limpeza', 'Perfil', 'Conta', 'Registro', 'Servico')][string]$Operacao,
          [switch]$Silenciosa,
          # 7.4.0 — tipo de identidade do alvo (Local, Órfão local, Domínio,
          # EntraID): a autorização é avaliada com ele em qualquer política.
          [string]$Tipo = '')

    if ($Script:Estado.ModoEfetivo -eq 'Auditoria') {
        if (-not $Silenciosa) { Write-Log "BLOQUEADO ($Operacao): modo Auditoria não altera o estado do sistema." 'SKIP' }
        return $false
    }
    # 7.9 — a seleção sem backup remove só PERFIS: nenhuma conta (local ou do AD) é removida por ela, nem por engano do chamador
    if ($Operacao -eq 'Conta' -and "$($Script:Estado.PoliticaAtiva)" -eq 'SemBackupSelecao') {
        if (-not $Silenciosa) { Write-Log 'BLOQUEADO (Conta): a seleção sem backup remove só o perfil local — nunca a conta.' 'ERRO' }
        return $false
    }
    if ($Operacao -in @('Perfil', 'Conta', 'Registro')) {
        if ($Script:Estado.DestrutivoBloqueado) {
            if (-not $Silenciosa) { Write-Log "BLOQUEADO ($Operacao): operações destrutivas travadas nesta execução." 'SKIP' }
            return $false
        }
        if (-not (Test-Administrator)) {
            if (-not $Silenciosa) { Write-Log "BLOQUEADO ($Operacao): exige privilégios administrativos." 'ERRO' }
            return $false
        }
        $aut = Get-DecisaoAutorizacaoExclusao -Politica $Script:Estado.PoliticaAtiva -Tipo $Tipo
        if (-not $aut.Autorizado) {
            if (-not $Silenciosa) { Write-Log ("BLOQUEADO ({0}, política '{1}'): {2}" -f $Operacao, $Script:Estado.PoliticaAtiva, ($aut.Motivos -join ' / ')) 'ERRO' }
            return $false
        }
    }
    return $true
}

function Assert-NoUnsafeReparsePoint {
    <#
      Confirma que o caminho recebido NÃO é junction / symlink / mount point /
      outro reparse point. Usado ANTES de qualquer enumeração de raiz.
      Retorna $true quando é um diretório/arquivo comum e seguro de enumerar.
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho, [string]$Rotulo = '')

    $item = $null
    try { $item = Get-Item -LiteralPath $Caminho -Force -ErrorAction Stop }
    catch { Write-Log ("{0} — inacessível para verificação de link ({1})." -f $Rotulo, (Get-ErroDescricao $_)) 'AVISO'; return $false }

    if (Test-EhReparsePoint $item) {
        $alvo = Get-AlvoDoLink -Item $item
        Write-Log ("SKIP: raiz de limpeza é junction/symbolic link/reparse point — ignorada INTEIRAMENTE. {0} -> {1}" -f `
            $item.FullName, $(if ($alvo) { $alvo } else { 'alvo desconhecido' })) 'SKIP'
        return $false
    }
    return $true
}

function Get-ComponentesDoCaminho {
    <# Decompõe um caminho normalizado em seus ancestrais, do topo até o alvo. #>
    param([Parameter(Mandatory = $true)][string]$Caminho)
    $lista = @()
    $atual = Get-CaminhoNormalizado $Caminho
    while ($atual) {
        $lista = @($atual) + $lista
        $pai = Split-Path $atual -Parent
        if (-not $pai -or $pai -ieq $atual) { break }
        $atual = Get-CaminhoNormalizado $pai
    }
    return $lista
}

function Assert-NoUnsafeReparsePointChain {
    <#
      Validação de CADEIA (7.2.0). Percorre todos os componentes existentes entre
      a âncora confiável e o alvo, e recusa se QUALQUER um deles for junction,
      symbolic link, mount point ou outro reparse point.

      Motivação: comparar prefixo de texto não prova nada. Se
          C:\Users\joao\AppData  for uma junction para  D:\Perfis\joao
      então C:\Users\joao\AppData\Local\Temp "parece" estar sob C:\Users,
      mas o conteúdo real está fora da área autorizada.

      -ConfirmarResolucao compara o caminho informado com o FullName devolvido
      pelo sistema de arquivos, detectando troca de caminho entre validação e uso.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Caminho,
        [Parameter(Mandatory = $true)][string]$Ancora,
        [string]$Rotulo = '',
        [switch]$ConfirmarResolucao,
        [switch]$Silenciosa
    )

    $alvo   = Get-CaminhoNormalizado $Caminho
    $ancora = Get-CaminhoNormalizado $Ancora
    if (-not $alvo -or -not $ancora) {
        if (-not $Silenciosa) { Write-Log "$Rotulo — caminho ou âncora não normalizáveis." 'AVISO' }
        return $false
    }
    if (-not (Test-CaminhoSobAncora -Caminho $alvo -Ancora $ancora)) {
        if (-not $Silenciosa) { Write-Log "$Rotulo — alvo fora da âncora informada ($alvo / $ancora)." 'AVISO' }
        return $false
    }

    foreach ($comp in (Get-ComponentesDoCaminho -Caminho $alvo)) {
        # Só interessa a faixa entre a âncora (inclusive) e o alvo.
        if ($comp.Length -lt $ancora.Length) { continue }
        if (-not (Test-Path -LiteralPath $comp)) { continue }   # componente inexistente não é risco

        $item = $null
        try { $item = Get-Item -LiteralPath $comp -Force -ErrorAction Stop }
        catch {
            if (-not $Silenciosa) { Write-Log ("$Rotulo — ancestral inacessível, ignorado por precaução: {0} ({1})" -f $comp, (Get-ErroDescricao $_)) 'SKIP' }
            return $false
        }
        if (Test-EhReparsePoint $item) {
            $destino = Get-AlvoDoLink -Item $item
            Write-Log ("SKIP: ancestral é junction/symbolic link/mount point — operação ignorada INTEIRAMENTE. {0} -> {1} (alvo pedido: {2})" -f `
                $comp, $(if ($destino) { $destino } else { 'alvo desconhecido' }), $alvo) 'SKIP'
            return $false
        }
        if ($ConfirmarResolucao -and ($comp -ieq $alvo)) {
            $resolvido = Get-CaminhoNormalizado $item.FullName
            if ($resolvido -ine $alvo) {
                Write-Log ("ABORTADO: o caminho resolvido pelo sistema ('{0}') difere do validado ('{1}')." -f $resolvido, $alvo) 'ERRO'
                return $false
            }
        }
    }
    return $true
}

function Get-AncoraDeCaminho {
    <# Âncora confiável de um caminho: a raiz autorizada que o contém, senão a raiz do volume. #>
    param([Parameter(Mandatory = $true)][string]$Caminho)
    $full = Get-CaminhoNormalizado $Caminho
    if (-not $full) { return $null }
    foreach ($r in $Script:RaizesTemporarias) {
        $rn = Get-CaminhoNormalizado $r
        if (-not $rn) { continue }
        if (Test-CaminhoSobAncora -Caminho $full -Ancora $rn) { return $rn }
    }
    # Fallback: raiz do volume normalizada (C:\), nunca drive-relative (C:).
    try { return (Get-CaminhoNormalizado ([IO.Path]::GetPathRoot($full))) } catch { return $null }
}

function Assert-CaminhoTemporario {
    <#
      Validação do MOTOR DE LIMPEZA. Retorna $true somente se o caminho:
        1. normaliza; 2. não é raiz crítica; 3. não é pasta pessoal;
        4. está dentro (ou é) de uma raiz temporária autorizada.
      Chamada por TODA função que remove — nunca se confia apenas no chamador.
    #>
    param([string]$Caminho, [switch]$Silenciosa)

    $full = Get-CaminhoNormalizado $Caminho
    if (-not $full) { return $false }
    if (Test-CaminhoCritico $full) {
        if (-not $Silenciosa) { Write-Log "BLOQUEADO (raiz crítica): $full" 'AVISO' }
        return $false
    }
    if ($Script:PastasPessoais -icontains (Split-Path $full -Leaf)) {
        if (-not $Silenciosa) { Write-Log "BLOQUEADO (pasta pessoal): $full" 'AVISO' }
        return $false
    }
    foreach ($r in $Script:RaizesTemporarias) {
        $rn = Get-CaminhoNormalizado $r
        if (-not $rn) { continue }
        if (Test-CaminhoSobAncora -Caminho $full -Ancora $rn) { return $true }
    }
    if (-not $Silenciosa) { Write-Log "BLOQUEADO (fora da lista branca de limpeza): $full" 'AVISO' }
    return $false
}

function Assert-CaminhoPerfil {
    <#
      Validação do MOTOR DE EXCLUSÃO DE PERFIL — regras próprias e mais rígidas
      que as da limpeza:
        - filho DIRETO de C:\Users (um único nível);
        - no mesmo volume do sistema;
        - não é raiz crítica nem nome protegido;
        - o ProfileImagePath do SID esperado aponta exatamente para ele;
        - o próprio diretório não é reparse point.
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho,
          [Parameter(Mandatory = $true)][string]$SidEsperado,
          [switch]$PermitirResiduoPreValidado)

    $full = Get-CaminhoNormalizado $Caminho
    if (-not $full) { Write-Log 'ABORTADO: caminho de perfil não normalizável.' 'ERRO'; return $false }
    if (Test-CaminhoCritico $full) { Write-Log "ABORTADO: caminho de perfil é raiz crítica: $full" 'ERRO'; return $false }

    $raiz = Get-CaminhoNormalizado $Script:RaizPerfis
    $pai  = Get-CaminhoNormalizado (Split-Path $full -Parent)
    if ($pai -ine $raiz) { Write-Log "ABORTADO: perfil não é filho direto de $raiz -> $full" 'ERRO'; return $false }

    $folha = Split-Path $full -Leaf
    if ($Script:ContasProtegidasNome -icontains $folha) { Write-Log "ABORTADO: nome de perfil protegido ($folha)." 'ERRO'; return $false }
    if ([IO.Path]::GetPathRoot($full) -ine [IO.Path]::GetPathRoot($env:SystemRoot)) {
        Write-Log "ABORTADO: perfil fora do volume do sistema: $full" 'ERRO'; return $false
    }

    try {
        $item = Get-Item -LiteralPath $full -Force -ErrorAction Stop
        if (Test-EhReparsePoint $item) { Write-Log "ABORTADO: o diretório do perfil é um link/junction: $full" 'ERRO'; return $false }
    } catch {
        Write-Log ("ABORTADO: perfil inacessível ({0})." -f (Get-ErroDescricao $_)) 'ERRO'; return $false
    }
    # Cadeia completa C:\Users -> perfil (nenhum ancestral pode ser link)
    if (-not (Assert-NoUnsafeReparsePointChain -Caminho $full -Ancora $Script:RaizPerfis -Rotulo 'Perfil' -ConfirmarResolucao)) { return $false }

    $chave = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$SidEsperado"
    try {
        # 7.3.0 — sem a chave não existe vínculo SID->caminho comprovado. Antes a
        # função devolvia verdadeiro nesse caso. Resíduo de remoção oficial
        # parcial só é aceito pelo fluxo próprio, com vínculo pré-validado.
        if (-not (Test-Path -LiteralPath $chave)) {
            if ($PermitirResiduoPreValidado) {
                Write-Log "ProfileList ausente — tratado como RESÍDUO de remoção oficial (vínculo validado antes da remoção)." 'AVISO'
                return $true
            }
            Write-Log "ABORTADO: ProfileList\$SidEsperado não existe; vínculo SID->caminho não comprovado." 'ERRO'
            return $false
        }
        if (Test-Path -LiteralPath $chave) {
            $img = (Get-ItemProperty -LiteralPath $chave -Name ProfileImagePath -ErrorAction Stop).ProfileImagePath
            $imgN = Get-CaminhoNormalizado ([Environment]::ExpandEnvironmentVariables($img))
            if ($imgN -ine $full) {
                Write-Log "ABORTADO: ProfileImagePath ('$imgN') não corresponde ao caminho ('$full')." 'ERRO'
                return $false
            }
        }
    } catch {
        Write-Log ("ABORTADO: não foi possível validar ProfileList do SID {0} ({1})." -f $SidEsperado, (Get-ErroDescricao $_)) 'ERRO'
        return $false
    }
    return $true
}
