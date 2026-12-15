# Manutenção Windows Unificada — módulo ManutencaoWindows
# 10d-Backup-Perfil
# 7.9.1 — parte de 10-Selecao-Backup-Exclusao da 7.9.0, dividido por responsabilidade (só MOVE
# definições: o texto de cada função é o da 7.9.0); carregado pelo
# ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é
# executado ao carregar.

# =============================================================================
#  SEÇÃO 10d — BACKUP VERIFICADO DO PERFIL (medição, manifesto, integridade e destino)
# =============================================================================

function Measure-FolderExact {
    <#
      Medição SEM limite de profundidade, para decidir espaço de backup.
      Diferente de Measure-FolderSafely (que é amostragem para inventário).
      Não segue reparse points (coerente com robocopy /XJ).
      Retorna Exato=$false quando algo ficou inacessível — nesse caso o chamador
      NÃO pode presumir que há espaço suficiente.
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho, [int]$Nivel = 0)

    $res = [pscustomobject]@{ Arquivos = 0; Bytes = 0.0; Inacessiveis = 0; Exato = $true }
    if ($Nivel -gt 64) { $res.Exato = $false; return $res }

    $filhos = @()
    try { $filhos = @(Get-ChildItem -LiteralPath $Caminho -Force -ErrorAction Stop) }
    catch { $res.Inacessiveis++; $res.Exato = $false; return $res }

    foreach ($f in $filhos) {
        try {
            if (Test-EhReparsePoint $f) { continue }   # robocopy /XJ também ignora
            if ($f.PSIsContainer) {
                $sub = Measure-FolderExact -Caminho $f.FullName -Nivel ($Nivel + 1)
                $res.Arquivos += $sub.Arquivos; $res.Bytes += $sub.Bytes
                $res.Inacessiveis += $sub.Inacessiveis
                if (-not $sub.Exato) { $res.Exato = $false }
            } else { $res.Arquivos++; $res.Bytes += [double]$f.Length }
        } catch { $res.Inacessiveis++; $res.Exato = $false }
    }
    return $res
}

function Get-ClasseItemManifesto {
    <#
      PURA (7.8): classe de um item do perfil para o manifesto do backup, pelos
      atributos e pelo tipo de vínculo — NESTA ordem (QA-01):
        Nuvem               Offline (0x1000), RecallOnOpen (0x40000) ou
                            RecallOnDataAccess (0x400000): o conteúdo pode não
                            estar no disco. Vale também quando o item é reparse
                            point (placeholder do OneDrive é as duas coisas) —
                            antes o reparse vinha primeiro e o placeholder sumia
                            do manifesto como se não existisse;
        Vinculo             reparse point de tipo CONHECIDO (Junction /
                            SymbolicLink): não é seguido (robocopy /XJ) e fica
                            registrado na evidência;
        ReparseDesconhecido qualquer outro reparse point: o conteúdo não é
                            comprovável — tratado com cautela (bloqueia);
        Criptografado       EFS (0x4000), arquivo comum;
        Normal              o resto.
    #>
    param([int]$Atributos, [bool]$EhPasta = $false, [string]$TipoVinculo = '')
    if (($Atributos -band 0x1000) -or ($Atributos -band 0x40000) -or ($Atributos -band 0x400000)) { return 'Nuvem' }
    if ($Atributos -band 0x400) { if ($TipoVinculo -in @('Junction', 'SymbolicLink')) { return 'Vinculo' }; return 'ReparseDesconhecido' }
    if (-not $EhPasta -and ($Atributos -band 0x4000)) { return 'Criptografado' }
    return 'Normal'
}

function Get-ManifestoPasta {
    <#
      7.2.0 — manifesto completo (caminho relativo -> tamanho) para comprovar a
      integridade do backup. Sem limite de profundidade; não segue reparse
      points (coerente com robocopy /XJ).
      Completo=$false quando algo ficou inacessível: nesse caso um backup
      obrigatório NÃO pode ser considerado válido.
      7.5 — registra também os arquivos cuja cópia NÃO pode ser comprovada:
        Nuvem          somente na nuvem / sob demanda (atributos Offline,
                       RecallOnOpen, RecallOnDataAccess — ex.: OneDrive);
        Criptografados EFS (a chave do usuário não acompanha a cópia feita pelo
                       administrador: o backup não seria restaurável).
      7.8 — classificação por Get-ClasseItemManifesto (nuvem ANTES de reparse):
        Vinculos       junction/symlink NÃO seguidos ({Caminho, Tipo, Alvo});
        Desconhecidos  reparse points de tipo desconhecido (bloqueiam).
    #>
    param([Parameter(Mandatory = $true)][string]$Raiz, [int]$Nivel = 0, [string]$Base = '')

    $res = [pscustomobject]@{ Itens = @{}; Bytes = 0.0; Arquivos = 0; Inacessiveis = @(); Completo = $true; Nuvem = @(); Criptografados = @(); Vinculos = @(); Desconhecidos = @() }
    if ($Nivel -gt 64) { $res.Completo = $false; $res.Inacessiveis += "$Base (profundidade excessiva)"; return $res }
    if (-not $Base) { $Base = '' }

    $filhos = @()
    try { $filhos = @(Get-ChildItem -LiteralPath $Raiz -Force -ErrorAction Stop) }
    catch { $res.Completo = $false; $res.Inacessiveis += ("{0} ({1})" -f $Raiz, (Get-ErroDescricao $_)); return $res }

    foreach ($f in $filhos) {
        $rel = if ($Base) { Join-Path $Base $f.Name } else { $f.Name }
        try {
            $tipoVinc = if ($f.PSObject.Properties['LinkType']) { "$($f.LinkType)" } else { '' }
            $classe = Get-ClasseItemManifesto -Atributos ([int]$f.Attributes) -EhPasta ([bool]$f.PSIsContainer) -TipoVinculo $tipoVinc
            if ($classe -eq 'Vinculo') {
                $alvo = $null; try { $alvo = Get-AlvoDoLink -Item $f } catch { <# alvo do vínculo ilegível: o manifesto registra o vínculo sem alvo #> }
                $res.Vinculos += [pscustomobject]@{ Caminho = $rel; Tipo = $tipoVinc; Alvo = $(if ($alvo) { "$alvo" } else { $null }) }
                continue                                  # robocopy /XJ ignora; nunca seguido
            }
            if ($classe -eq 'ReparseDesconhecido') { $res.Desconhecidos += $rel; continue }
            if ($f.PSIsContainer) {
                if ($classe -eq 'Nuvem') { $res.Nuvem += $rel; continue }   # pasta sob demanda: não é listada (bloqueia de qualquer forma)
                $sub = Get-ManifestoPasta -Raiz $f.FullName -Nivel ($Nivel + 1) -Base $rel
                foreach ($k in $sub.Itens.Keys) { $res.Itens[$k] = $sub.Itens[$k] }
                $res.Bytes += $sub.Bytes; $res.Arquivos += $sub.Arquivos
                $res.Inacessiveis += $sub.Inacessiveis
                $res.Nuvem += @($sub.Nuvem); $res.Criptografados += @($sub.Criptografados)
                $res.Vinculos += @($sub.Vinculos); $res.Desconhecidos += @($sub.Desconhecidos)
                if (-not $sub.Completo) { $res.Completo = $false }
            } else {
                if ($classe -eq 'Nuvem') { $res.Nuvem += $rel }
                if ($classe -eq 'Criptografado') { $res.Criptografados += $rel }
                $res.Itens[$rel.ToLowerInvariant()] = [pscustomobject]@{
                    Tamanho = [double]$f.Length
                    ModificadoUtc = $f.LastWriteTimeUtc
                }
                $res.Bytes += [double]$f.Length
                $res.Arquivos++
            }
        } catch {
            $res.Completo = $false
            $res.Inacessiveis += ("{0} ({1})" -f $f.FullName, (Get-ErroDescricao $_))
        }
    }
    return $res
}

function Test-ManifestoEstavel {
    <#
      Compara dois manifestos da MESMA origem, tirados antes e depois da cópia.
      Estável = mesmo conjunto de caminhos, tamanhos e LastWriteTimeUtc.
      (Arquivos que ficaram inacessíveis nas duas leituras não contam como
      mudança, mas já teriam barrado o backup obrigatório antes daqui.)
    #>
    param($A, $B)

    $novos = @(); $sumidos = @(); $alterados = @()
    foreach ($k in $A.Itens.Keys) {
        if (-not $B.Itens.ContainsKey($k)) { $sumidos += $k; continue }
        $ia = $A.Itens[$k]; $ib = $B.Itens[$k]
        if (($ia.Tamanho -ne $ib.Tamanho) -or ($ia.ModificadoUtc -ne $ib.ModificadoUtc)) { $alterados += $k }
    }
    foreach ($k in $B.Itens.Keys) { if (-not $A.Itens.ContainsKey($k)) { $novos += $k } }

    $estavel = ($novos.Count -eq 0) -and ($sumidos.Count -eq 0) -and ($alterados.Count -eq 0)
    return [pscustomobject]@{
        Estavel = $estavel; Novos = $novos; Sumidos = $sumidos; Alterados = $alterados
        Resumo = ("{0} novo(s), {1} removido(s), {2} alterado(s)" -f $novos.Count, $sumidos.Count, $alterados.Count)
    }
}

function Test-IntegridadeBackup {
    <#
      Compara manifesto de origem e destino: caminhos relativos, quantidade e
      tamanho de cada arquivo. Hash SHA-256 opcional
      (VerificarIntegridadeBackupPorHash). Retorna Valido + divergências.
      7.12 (R5) — Hashes: o SHA-256 de cada arquivo que esta comparação JÁ
      calculou e conferiu (origem = cópia); nenhum hash a mais é calculado.
    #>
    param($Origem, $Destino, [string]$CaminhoOrigem, [string]$CaminhoDestino)

    $faltando = @(); $divergentes = @(); $suspeitosPorData = @()
    foreach ($k in $Origem.Itens.Keys) {
        if (-not $Destino.Itens.ContainsKey($k)) { $faltando += $k; continue }
        $o = $Origem.Itens[$k]; $d = $Destino.Itens[$k]
        if ($d.Tamanho -ne $o.Tamanho) {
            $divergentes += ("{0} (origem {1} / destino {2} bytes)" -f $k, $o.Tamanho, $d.Tamanho)
            continue
        }
        # 7.2.2 — tamanho igual não basta. Timestamp fora da tolerância do
        # filesystem (FAT/exFAT arredondam para 2s; SMB pode variar) marca o
        # arquivo para verificação por hash em vez de aceitá-lo em silêncio.
        if ($o.ModificadoUtc -and $d.ModificadoUtc) {
            $delta = [Math]::Abs((($d.ModificadoUtc) - ($o.ModificadoUtc)).TotalSeconds)
            if ($delta -gt 2) { $suspeitosPorData += $k }
        }
    }

    # item 13 — arquivos presentes no destino que não existem na origem.
    # O destino é uma pasta nova por RunId: qualquer extra é inesperado.
    $extras = @()
    foreach ($k in $Destino.Itens.Keys) { if (-not $Origem.Itens.ContainsKey($k)) { $extras += $k } }

    $hashDivergentes = @()
    # Modo estrito: TODOS os arquivos. Sem ele, apenas os suspeitos por data.
    $paraHash = @()
    if ($Script:Config.VerificarIntegridadeBackupPorHash) {
        Write-Log 'Verificação estrita por hash SHA-256 habilitada — todos os arquivos serão comparados (pode demorar).' 'INFO'
        $paraHash = @($Origem.Itens.Keys)
    } elseif ($suspeitosPorData.Count -gt 0) {
        Write-Log ("{0} arquivo(s) com tamanho igual mas data inconsistente — verificação seletiva por hash." -f $suspeitosPorData.Count) 'AVISO'
        $paraHash = @($suspeitosPorData)
    }

    $hashes = [ordered]@{}
    if ($paraHash.Count -gt 0 -and $faltando.Count -eq 0 -and $divergentes.Count -eq 0) {
        foreach ($k in $paraHash) {
            $o = Join-Path $CaminhoOrigem $k
            $d = Join-Path $CaminhoDestino $k
            $ho = Get-HashArquivo -Caminho $o
            $hd = Get-HashArquivo -Caminho $d
            if (-not $ho -or -not $hd -or $ho -ne $hd) { $hashDivergentes += $k } else { $hashes[$k] = $hd }
        }
    }

    # Extras não invalidam sozinhos (o robocopy pode criar metadados), mas são
    # registrados e, acima de um limiar, tratados conservadoramente como sinal
    # de que o destino não representa a origem.
    $extrasDemais = ($extras.Count -gt [Math]::Max(5, [int]($Origem.Arquivos * 0.05)))

    $valido = ($faltando.Count -eq 0) -and ($divergentes.Count -eq 0) -and ($hashDivergentes.Count -eq 0) -and
              ($Destino.Arquivos -ge $Origem.Arquivos) -and (-not $extrasDemais)
    return [pscustomobject]@{
        Valido = $valido; Faltando = $faltando; Divergentes = $divergentes; HashDivergentes = $hashDivergentes
        SuspeitosPorData = $suspeitosPorData; Hashes = $hashes
        Extras = $extras; ExtrasDemais = $extrasDemais
        ArquivosOrigem = $Origem.Arquivos; ArquivosDestino = $Destino.Arquivos
        BytesOrigem = $Origem.Bytes; BytesDestino = $Destino.Bytes
    }
}

function Get-InterpretacaoRobocopy {
    <# Interpretação BIT A BIT do código de retorno do robocopy. #>
    param([int]$Codigo)
    if ($Codigo -lt 0) { return [pscustomobject]@{ Falhou = $true; Texto = "código anômalo ($Codigo)" } }
    $t = @()
    if ($Codigo -band 1)  { $t += 'arquivos copiados' }
    if ($Codigo -band 2)  { $t += 'itens extras no destino' }
    if ($Codigo -band 4)  { $t += 'ARQUIVOS DIVERGENTES' }
    if ($Codigo -band 8)  { $t += 'FALHA: itens não copiados' }
    if ($Codigo -band 16) { $t += 'ERRO GRAVE' }
    if ($t.Count -eq 0)   { $t += 'nada a copiar' }
    return [pscustomobject]@{
        Falhou = [bool](($Codigo -band 8) -or ($Codigo -band 16))
        Suspeito = [bool]($Codigo -band 4)
        Texto = ($t -join '; ')
    }
}

function Get-EspacoLivreDestino {
    <#
      Espaço livre do destino. Local -> Win32_LogicalDisk. UNC -> GetDiskFreeSpaceEx
      via Win32_Share não é confiável em toda topologia, então retorna
      Conhecido=$false e o chamador decide (robocopy ainda barra a exclusão).
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho)

    if ($Caminho.StartsWith('\\')) {
        # 1) DriveInfo funciona em alguns provedores SMB
        try {
            $di = New-Object System.IO.DriveInfo($Caminho)
            if ($di.IsReady -and $di.AvailableFreeSpace -gt 0) {
                return [pscustomobject]@{ Bytes = [double]$di.AvailableFreeSpace; Conhecido = $true; Tipo = 'UNC (DriveInfo)' }
            }
        } catch { <# UNC sem DriveInfo legível: tenta a letra mapeada abaixo #> }
        # 2) Letra mapeada equivalente, quando existir
        try {
            $raizUnc = Get-CaminhoNormalizado $Caminho
            foreach ($m in (Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=4' -ErrorAction Stop)) {
                $prov = Get-CaminhoNormalizado $m.ProviderName
                if ($prov -and $raizUnc -and (Test-CaminhoSobAncora -Caminho $raizUnc -Ancora $prov)) {
                    return [pscustomobject]@{ Bytes = [double]$m.FreeSpace; Conhecido = $true; Tipo = "UNC (mapeado em $($m.DeviceID))" }
                }
            }
        } catch { <# sem letra mapeada legível: o espaço fica desconhecido abaixo (nunca presume espaço) #> }
        # 3) Não deu: NUNCA presumir que há espaço.
        return [pscustomobject]@{ Bytes = 0.0; Conhecido = $false; Tipo = 'UNC (espaço desconhecido)' }
    }
    try {
        $raiz = Get-CaminhoNormalizado ([IO.Path]::GetPathRoot($Caminho))
        if ($raiz -match '^([A-Za-z]:)\\$') {
            $unidade = $Matches[1]
            $d = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='$unidade'" -ErrorAction Stop
            return [pscustomobject]@{ Bytes = [double]$d.FreeSpace; Conhecido = $true; Tipo = "Local ($($d.FileSystem))" }
        }
    } catch { <# volume ilegível: espaço desconhecido (nunca presume que há espaço) #> }
    return [pscustomobject]@{ Bytes = 0.0; Conhecido = $false; Tipo = 'desconhecido' }
}

function Test-BackupDestino {
    <# Todas as validações do item 15 antes de copiar qualquer byte. #>
    param($Usuario, [string]$DestinoRaiz, [double]$TamanhoOrigem)

    if ([string]::IsNullOrWhiteSpace($DestinoRaiz)) { Write-Log 'Backup obrigatório sem DestinoBackup definido.' 'ERRO'; return $null }

    $destN = Get-CaminhoNormalizado $DestinoRaiz
    $perfN = Get-CaminhoNormalizado $Usuario.Perfil
    if (-not $destN) { Write-Log "DestinoBackup inválido: $DestinoRaiz" 'ERRO'; return $null }
    if ($destN -ieq $perfN -or $destN.StartsWith($perfN + '\', [StringComparison]::OrdinalIgnoreCase)) {
        Write-Log 'ABORTADO: o destino do backup está DENTRO do perfil que seria excluído.' 'ERRO'; return $null
    }
    # Contenção inversa: origem dentro do destino criaria recursão de cópia.
    if ($perfN.StartsWith($destN + '\', [StringComparison]::OrdinalIgnoreCase)) {
        Write-Log 'ABORTADO: o perfil de origem está DENTRO do destino do backup (cópia recursiva).' 'ERRO'; return $null
    }
    if (Test-CaminhoCritico $destN) { Write-Log "ABORTADO: destino do backup é uma raiz crítica: $destN" 'ERRO'; return $null }

    # 7.2.2 — destinos impróprios: dentro do perfil de OUTRO usuário, em pasta
    # temporária, dentro do Windows ou em cache — locais sujeitos justamente à
    # limpeza que esta ferramenta faz.
    $raizPerfis = Get-CaminhoNormalizado $Script:RaizPerfis
    if ($raizPerfis -and (Test-CaminhoSobAncora -Caminho $destN -Ancora $raizPerfis)) {
        $meu = Get-CaminhoNormalizado $env:USERPROFILE
        if (-not ($meu -and (Test-CaminhoSobAncora -Caminho $destN -Ancora $meu))) {
            Write-Log "ABORTADO: o destino está dentro do perfil de outro usuário: $destN" 'ERRO'; return $null
        }
        Write-Log "Destino de backup dentro do próprio perfil do operador — permitido, mas não recomendado: $destN" 'AVISO'
    }
    foreach ($impro in @($env:SystemRoot, $env:TEMP, (Join-Path $env:SystemRoot 'Temp'))) {
        $in = Get-CaminhoNormalizado $impro
        if ($in -and (Test-CaminhoSobAncora -Caminho $destN -Ancora $in)) {
            Write-Log "ABORTADO: destino em pasta do Windows ou temporária (sujeita a limpeza automática): $destN" 'ERRO'; return $null
        }
    }
    foreach ($cacheAut in @($Script:CachesNavegadorAutorizados)) {
        if ($cacheAut -and (Test-CaminhoSobAncora -Caminho $destN -Ancora $cacheAut)) {
            Write-Log "ABORTADO: destino dentro de um cache de navegador autorizado para limpeza: $destN" 'ERRO'; return $null
        }
    }
    if ($destN.IndexOfAny([IO.Path]::GetInvalidPathChars()) -ge 0) { Write-Log 'ABORTADO: destino do backup contém caracteres inválidos.' 'ERRO'; return $null }
    if ($destN.StartsWith('\\')) { Write-Log "Destino de backup em rede (UNC): $destN" 'INFO' }

    # 7.4.0 — SIMULAÇÃO não cria pasta nem grava arquivo de teste: valida a
    # cadeia do ancestral existente e informa o que seria criado.
    if ($Script:Estado.Simulacao) {
        $comps = @(Get-ComponentesDoCaminho -Caminho $destN)
        $anc = $null
        for ($i = $comps.Count - 1; $i -ge 0; $i--) { if (Test-Path -LiteralPath $comps[$i]) { $anc = $comps[$i]; break } }
        $raizVol = Get-CaminhoNormalizado ([IO.Path]::GetPathRoot($destN))
        if (-not $anc -or -not (Assert-NoUnsafeReparsePointChain -Caminho $anc -Ancora $raizVol -Rotulo 'Destino do backup (simulação)' -Silenciosa)) {
            Write-Log "[SIMULAÇÃO] Destino do backup inválido ou com link na cadeia: $destN" 'SIM'; return $null
        }
        if (-not (Test-Path -LiteralPath $destN)) { Write-Log "[SIMULAÇÃO] A pasta de backup seria criada: $destN" 'SIM' }
        Write-Log '[SIMULAÇÃO] Teste de escrita e medição de espaço seriam feitos no destino real.' 'SIM'
        $nomeSimulado = ($Usuario.Nome -replace '[^A-Za-z0-9\.\-_]', '_'); if (-not $nomeSimulado) { $nomeSimulado = 'perfil' }
        return (Join-Path $destN ('{0}_{1}_{2}' -f $nomeSimulado, $Script:Estado.Inicio.ToString('yyyyMMdd_HHmmss'), $Script:Estado.RunId))
    }

    try {
        if (-not (New-DiretorioSeguro -Caminho $destN -Rotulo 'Destino do backup')) { return $null }
        $item = Get-Item -LiteralPath $destN -Force -ErrorAction Stop
        if (Test-EhReparsePoint $item) {
            $alvo = Get-AlvoDoLink -Item $item
            Write-Log ("ABORTADO: destino do backup é link/junction -> {0}" -f $(if ($alvo) { $alvo } else { 'alvo desconhecido' })) 'ERRO'
            return $null
        }
    } catch { Write-Log ("ABORTADO: destino do backup inacessível ({0})." -f (Get-ErroDescricao $_)) 'ERRO'; return $null }

    # escrita real
    $teste = Join-Path $destN ('.mw_{0}.tmp' -f $Script:Estado.RunId)
    try {
        Set-Content -LiteralPath $teste -Value 'ok' -Encoding ASCII -ErrorAction Stop
        Remove-Item -LiteralPath $teste -Force -ErrorAction SilentlyContinue
    } catch { Write-Log 'ABORTADO: sem permissão de escrita no destino do backup.' 'ERRO'; return $null }

    # ---- espaço livre × tamanho da origem (com margem de 10%) ----
    # 7.5 — espaço COMPROVADO ou nada: origem de tamanho indeterminado ou espaço
    # livre desconhecido BLOQUEIAM (antes seguiam "com risco", confiando no robocopy).
    $espaco = Get-EspacoLivreDestino -Caminho $destN
    if ($TamanhoOrigem -lt 0) {
        Write-Log 'ABORTADO: tamanho da origem INDETERMINADO (itens inacessíveis) — o espaço necessário não é comprovável.' 'ERRO'
        return $null
    }
    if (-not $espaco.Conhecido) {
        Write-Log ("ABORTADO: espaço livre do destino ({0}) não pôde ser determinado — o backup não é tentado sem espaço comprovado." -f $espaco.Tipo) 'ERRO'
        return $null
    }
    $necessario = $TamanhoOrigem * 1.1
    if ($espaco.Bytes -lt $necessario) {
        Write-Log ("ABORTADO: espaço insuficiente no destino ({0}). Necessário ~{1}, livre {2}." -f $espaco.Tipo, (Format-Bytes $necessario), (Format-Bytes $espaco.Bytes)) 'ERRO'
        return $null
    }
    Write-Log ("Espaço no destino ({0}): livre {1}, necessário ~{2}." -f $espaco.Tipo, (Format-Bytes $espaco.Bytes), (Format-Bytes $necessario)) 'INFO'

    $nomeSeguro = ($Usuario.Nome -replace '[^A-Za-z0-9\.\-_]', '_')
    if (-not $nomeSeguro) { $nomeSeguro = 'perfil' }
    return (Join-Path $destN ('{0}_{1}_{2}' -f $nomeSeguro, $Script:Estado.Inicio.ToString('yyyyMMdd_HHmmss'), $Script:Estado.RunId))
}

function Get-MotivosManifestoNaoComprovado {
    <#
      PURA (7.8, QA-01): por que um manifesto NÃO comprova o conteúdo — lista de
      {Codigo, Texto, Itens} (vazia = comprova). Mesmo crivo para a origem antes
      e depois da cópia, para a 2ª tentativa e para o destino.
    #>
    param($Manifesto, [string]$Rotulo = 'origem')
    $m = @()
    if (-not $Manifesto) { return @([pscustomobject]@{ Codigo = 'BACKUP_MANIFESTO'; Texto = ('manifesto da {0} indisponível' -f $Rotulo); Itens = @() }) }
    $lst = { param($n) if ($Manifesto.PSObject.Properties[$n]) { @($Manifesto.$n | Where-Object { $_ }) } else { @() } }
    if (-not $Manifesto.Completo) { $m += [pscustomobject]@{ Codigo = 'BACKUP_INCOMPLETO'; Texto = ('{0} item(ns) inacessível(is) na {1}' -f @(& $lst 'Inacessiveis').Count, $Rotulo); Itens = @(& $lst 'Inacessiveis') } }
    $nv = @(& $lst 'Nuvem'); if ($nv.Count) { $m += [pscustomobject]@{ Codigo = 'BACKUP_NUVEM'; Texto = ('{0} arquivo(s) somente na nuvem/sob demanda na {1}' -f $nv.Count, $Rotulo); Itens = $nv } }
    $ef = @(& $lst 'Criptografados'); if ($ef.Count) { $m += [pscustomobject]@{ Codigo = 'BACKUP_EFS'; Texto = ('{0} arquivo(s) criptografados com EFS na {1}' -f $ef.Count, $Rotulo); Itens = $ef } }
    $rd = @(& $lst 'Desconhecidos'); if ($rd.Count) { $m += [pscustomobject]@{ Codigo = 'BACKUP_REPARSE'; Texto = ('{0} reparse point(s) de tipo desconhecido na {1}' -f $rd.Count, $Rotulo); Itens = $rd } }
    return @($m)
}

function Test-ManifestoComprovaBackup {
    <# 7.8 (QA-01): registra os motivos (com código) e devolve $true só se o manifesto comprova o conteúdo. #>
    param($Manifesto, [string]$Rotulo)
    $mot = @(Get-MotivosManifestoNaoComprovado -Manifesto $Manifesto -Rotulo $Rotulo)
    foreach ($x in $mot) {
        $ex = @($x.Itens | Select-Object -First 3)
        Write-Log ('Backup BLOQUEADO [{0}]: {1}{2} — a cópia não comprova o conteúdo. Perfil preservado.' -f $x.Codigo, $x.Texto, $(if ($ex.Count) { ' (ex.: {0})' -f ($ex -join '; ') } else { '' })) 'ERRO'
    }
    return ($mot.Count -eq 0)
}

function Backup-UserProfile {
    <#
      7.5 — backup VERIFICADO exigido pela regra Local >180 dias (a única que faz
      backup; CriarBackupPerfil é legada e não liga nem desliga nada). TUDO OU
      NADA — qualquer falha devolve $false e o chamador NÃO remove:
        1. origem medida por inteiro (tamanho indeterminado BLOQUEIA) e destino
           validado com ESPAÇO comprovado (espaço desconhecido BLOQUEIA);
        2. arquivos que a cópia não comprova BLOQUEIAM: somente na nuvem (sob
           demanda) e criptografados com EFS;
        3. cópia numa pasta PROVISÓRIA "<destino>.parcial" (nunca mesclada com
           outra existente); manifestos da origem antes/depois (origem estável)
           e comparação origem x cópia (caminho, tamanho, data; hash opcional);
        4. só então a pasta é renomeada para o nome final e o MANIFESTO JSON
           (arquivos, tamanhos, datas, limites) é gravado ao lado; o SHA-256 do
           manifesto vai para o log. Falha: a pasta ".parcial" fica identificada
           como incompleta e nunca é tratada como backup.
      7.8 (QA-01) — TODO manifesto que sustenta a decisão passa pelo mesmo crivo
      (Get-MotivosManifestoNaoComprovado): origem antes da cópia, origem depois
      (B), origem da 2ª tentativa (C) e destino. Incompleto, somente na nuvem,
      EFS ou reparse point desconhecido => reprova. Publicação em DUAS FASES: o
      manifesto JSON é gravado como ".tmp", relido e com hash conferido ANTES de
      a pasta receber o nome final; nada é publicado com o nome final sem
      manifesto válido. Vínculos (junction/symlink) não são seguidos e ficam
      listados no manifesto (Vinculos) e no log.
      Limites declarados: ACLs e proprietário NÃO são copiados (/COPY:DAT);
      fluxos alternativos (ADS) são copiados pelo robocopy mas não verificados
      pelo manifesto; junções/links não são seguidos (/XJ); restauração só é
      testada em laboratório. Simulação: valida o destino e não copia nada.
      7.12 (R5) — com a verificação ESTRITA (VerificarIntegridadeBackupPorHash)
      o manifesto guarda o SHA-256 de CADA arquivo, os mesmos que a comparação
      já calculou (Itens[].Sha256; HashPorArquivo=true): o backup pode ser
      conferido DEPOIS, sem a origem (Tools\Test-ManifestoBackup.ps1). No modo
      padrão nada muda (HashPorArquivo=false; nenhum hash a mais é calculado).
    #>
    param($Usuario, [string]$Regra = 'Local180')

    $medida = Measure-FolderExact -Caminho $Usuario.Perfil
    Write-Log ('Origem do backup ({0}): {1} — {2} arquivo(s), {3}{4}' -f $Regra, $Usuario.Perfil, $medida.Arquivos,
        $(if ($medida.Exato) { (Format-Bytes $medida.Bytes) } else { 'TAMANHO INDETERMINADO' }),
        $(if ($medida.Inacessiveis -gt 0) { " ($($medida.Inacessiveis) item(ns) inacessível(is))" } else { '' })) 'INFO'
    if (-not $medida.Exato -and -not $Script:Estado.Simulacao) {
        Write-Log 'Backup BLOQUEADO: o tamanho da origem não pôde ser medido por inteiro (itens inacessíveis) — espaço e integridade não são comprováveis.' 'ERRO'
        return $false
    }
    $destino = Test-BackupDestino -Usuario $Usuario -DestinoRaiz $Script:Config.DestinoBackup -TamanhoOrigem $(if ($medida.Exato) { $medida.Bytes } else { -1 })
    if (-not $destino) { return $false }

    if ($Script:Estado.Simulacao) {
        Write-Log ("[SIMULAÇÃO] Backup verificado seria criado em {0} (RunId {1}); nada foi copiado." -f $destino, $Script:Estado.RunId) 'SIM'
        Add-ContadorExecucao -Nome 'BackupsCriados'   # 7.8 — backup PLANEJADO (simulado), nunca "criado"
        return $true
    }

    $manOrigem = Get-ManifestoPasta -Raiz $Usuario.Perfil
    if (-not $manOrigem.Completo) {
        Write-Log ("Backup BLOQUEADO: {0} item(ns) da origem estão inacessíveis; a integridade não pode ser comprovada." -f $manOrigem.Inacessiveis.Count) 'ERRO'
        foreach ($i in ($manOrigem.Inacessiveis | Select-Object -First 10)) { Write-Log "Inacessível: $i" 'AVISO' }
        return $false
    }
    if (@($manOrigem.Nuvem).Count) {
        Write-Log ('Backup BLOQUEADO [BACKUP_NUVEM]: {0} arquivo(s) somente na nuvem/sob demanda (ex.: {1}) — a cópia local não comprova o conteúdo. Perfil preservado.' -f @($manOrigem.Nuvem).Count, (@($manOrigem.Nuvem | Select-Object -First 3) -join '; ')) 'ERRO'
        return $false
    }
    if (@($manOrigem.Criptografados).Count) {
        Write-Log ('Backup BLOQUEADO [BACKUP_EFS]: {0} arquivo(s) criptografados com EFS (ex.: {1}) — a cópia feita pelo administrador não seria restaurável. Perfil preservado.' -f @($manOrigem.Criptografados).Count, (@($manOrigem.Criptografados | Select-Object -First 3) -join '; ')) 'ERRO'
        return $false
    }
    # 7.8 (QA-01) — reparse de tipo desconhecido: conteúdo não comprovável (antes era pulado em silêncio)
    if (-not (Test-ManifestoComprovaBackup -Manifesto $manOrigem -Rotulo 'origem')) { return $false }
    foreach ($v in @($manOrigem.Vinculos)) { Write-Log ('Vínculo NÃO seguido (fica fora do backup e listado no manifesto): {0} [{1}] -> {2}' -f $v.Caminho, $v.Tipo, $(if ($v.Alvo) { $v.Alvo } else { 'alvo desconhecido' })) 'AVISO' }

    $parcial = '{0}.parcial' -f $destino
    if ((Test-Path -LiteralPath $parcial) -or (Test-Path -LiteralPath $destino)) {
        Write-Log ("Backup BLOQUEADO: a pasta de destino ou a provisória já existe ({0}) — nada é mesclado." -f $parcial) 'ERRO'
        return $false
    }
    $inicioUtc = (Get-RelogioParedeUtc).ToString('o')
    Write-Log ("Copiando perfil — origem: {0} | provisória: {1} | RunId: {2} | {3} arquivo(s), {4}" -f `
        $Usuario.Perfil, $parcial, $Script:Estado.RunId, $manOrigem.Arquivos, (Format-Bytes $manOrigem.Bytes)) 'INFO'
    $argsRc = @($Usuario.Perfil, $parcial, '/E', '/XJ', '/COPY:DAT', '/R:1', '/W:1', '/NFL', '/NDL', '/NP', '/NJH')
    $r = Invoke-NativeCommand -Arquivo 'robocopy.exe' -Argumentos $argsRc
    $interp = Get-InterpretacaoRobocopy -Codigo $r.Codigo
    if ($interp.Falhou) {
        Write-Log ("Backup FALHOU — robocopy {0} ({1}). A pasta {2} é INCOMPLETA e não é backup. Nenhuma remoção." -f $r.Codigo, $interp.Texto, $parcial) 'ERRO'
        return $false
    }
    if ($interp.Suspeito) { Write-Log ("robocopy sinalizou divergência (código {0}: {1}) — a validação por manifesto decidirá." -f $r.Codigo, $interp.Texto) 'AVISO' }

    # a origem pode mudar DURANTE a cópia: manifesto A (antes) x B (depois)
    $manOrigemB = Get-ManifestoPasta -Raiz $Usuario.Perfil
    # 7.8 (QA-01) — a origem DEPOIS da cópia passa pelo mesmo crivo (antes só a comparação de itens: um item que
    # ficou inacessível ou virou "somente nuvem" durante a cópia passava despercebido)
    if (-not (Test-ManifestoComprovaBackup -Manifesto $manOrigemB -Rotulo 'origem depois da cópia')) { Write-Log ('A pasta {0} NÃO é backup; nenhuma remoção.' -f $parcial) 'ERRO'; return $false }
    $mudou = Test-ManifestoEstavel -A $manOrigem -B $manOrigemB
    if (-not $mudou.Estavel) {
        Write-Log ("A origem mudou durante a cópia ({0}). Repetindo a cópia uma vez..." -f $mudou.Resumo) 'AVISO'
        $manOrigem = $manOrigemB
        $r = Invoke-NativeCommand -Arquivo 'robocopy.exe' -Argumentos $argsRc
        $interp = Get-InterpretacaoRobocopy -Codigo $r.Codigo
        if ($interp.Falhou) { Write-Log ("Repetição da cópia FALHOU (robocopy {0}: {1}). Pasta {2} INCOMPLETA; nenhuma remoção." -f $r.Codigo, $interp.Texto, $parcial) 'ERRO'; return $false }
        $manOrigemC = Get-ManifestoPasta -Raiz $Usuario.Perfil
        if (-not (Test-ManifestoComprovaBackup -Manifesto $manOrigemC -Rotulo 'origem da 2ª tentativa')) { Write-Log ('A pasta {0} NÃO é backup; nenhuma remoção.' -f $parcial) 'ERRO'; return $false }
        $mudou2 = Test-ManifestoEstavel -A $manOrigem -B $manOrigemC
        if (-not $mudou2.Estavel) { Write-Log ("A origem continua mudando ({0}) — o backup não pode ser considerado atual. Nenhuma remoção." -f $mudou2.Resumo) 'ERRO'; return $false }
        Write-Log 'Segunda cópia concluída com a origem estável.' 'OK'
    }

    $manDest = Get-ManifestoPasta -Raiz $parcial
    # 7.8 (QA-01) — destino incompleto/nuvem/EFS/reparse desconhecido também reprova (antes só faltando/divergente)
    if (-not (Test-ManifestoComprovaBackup -Manifesto $manDest -Rotulo 'cópia (destino)')) { Write-Log ('A pasta {0} NÃO é backup; nenhuma remoção.' -f $parcial) 'ERRO'; return $false }
    $integ = Test-IntegridadeBackup -Origem $manOrigem -Destino $manDest -CaminhoOrigem $Usuario.Perfil -CaminhoDestino $parcial
    Write-Log ('Verificação — arquivos {0} -> {1} | bytes {2} -> {3} | robocopy {4} ({5})' -f $integ.ArquivosOrigem, $integ.ArquivosDestino,
        (Format-Bytes $integ.BytesOrigem), (Format-Bytes $integ.BytesDestino), $r.Codigo, $interp.Texto) 'INFO'
    foreach ($i in ($integ.Faltando | Select-Object -First 10)) { Write-Log "NÃO COPIADO: $i" 'ERRO' }
    foreach ($i in ($integ.Divergentes | Select-Object -First 10)) { Write-Log "DIVERGENTE: $i" 'ERRO' }
    foreach ($i in ($integ.HashDivergentes | Select-Object -First 10)) { Write-Log "HASH DIVERGENTE: $i" 'ERRO' }
    foreach ($i in ($integ.Extras | Select-Object -First 10)) { Write-Log "INESPERADO na cópia: $i" 'AVISO' }
    if (-not $integ.Valido) {
        Write-Log ('Backup INCOMPLETO ou divergente — a pasta {0} NÃO é backup; nenhuma remoção.' -f $parcial) 'ERRO'
        return $false
    }

    # 7.8 (QA-01) — publicação em DUAS FASES: manifesto gravado como .tmp, relido (JSON válido, mesmo RunId) e com
    # hash conferido ANTES de a pasta receber o nome final. Antes a pasta ganhava o nome final primeiro e, se o
    # manifesto falhasse, sobrava uma pasta com cara de backup válido sem manifesto.
    $arqMan = '{0}.manifesto.json' -f $destino
    $arqManTmp = '{0}.tmp' -f $arqMan
    $man = [ordered]@{
        Ferramenta = $Script:AppNome; Versao = $Script:Versao; RunId = $Script:Estado.RunId; Regra = $Regra
        SID = $Usuario.SID; Conta = $Usuario.Nome; Origem = $Usuario.Perfil; Destino = $destino
        InicioUtc = $inicioUtc; FimUtc = (Get-RelogioParedeUtc).ToString('o'); Robocopy = $r.Codigo
        Arquivos = $manOrigem.Arquivos; Bytes = [long]$manOrigem.Bytes
        Verificacao = $(if ($Script:Config.VerificarIntegridadeBackupPorHash) { 'caminho, tamanho e data de cada arquivo + SHA-256 de todos' } else { 'caminho, tamanho e data de cada arquivo (SHA-256 dos suspeitos)' })
        HashPorArquivo = [bool]$Script:Config.VerificarIntegridadeBackupPorHash   # 7.12 (R5) — Itens[].Sha256 presente (verificação offline)
        Limites = @('ACLs e proprietário não copiados (/COPY:DAT)', 'fluxos alternativos (ADS) copiados pelo robocopy e não verificados', 'junções e links não seguidos (/XJ) — listados em Vinculos', 'arquivos somente na nuvem, EFS e reparse points desconhecidos bloqueiam o backup', 'restauração NÃO testada pela ferramenta (roteiro de laboratório em Tests\TESTES-MANUAIS.md)')
        Vinculos = @($manOrigem.Vinculos | ForEach-Object { [pscustomobject]@{ Caminho = $_.Caminho; Tipo = $_.Tipo; Alvo = $_.Alvo } })
        Itens = @($manOrigem.Itens.Keys | Sort-Object | ForEach-Object { $it = [ordered]@{ Caminho = $_; Tamanho = [long]$manOrigem.Itens[$_].Tamanho; ModificadoUtc = ([datetime]$manOrigem.Itens[$_].ModificadoUtc).ToString('o') }
            if ($Script:Config.VerificarIntegridadeBackupPorHash -and $integ.Hashes -and $integ.Hashes.Contains($_)) { $it.Sha256 = $integ.Hashes[$_] }
            [pscustomobject]$it })
    }
    $hashMan = $null
    try {
        Set-Content -LiteralPath $arqManTmp -Value ($man | ConvertTo-Json -Depth 4) -Encoding UTF8 -ErrorAction Stop
        $relido = Get-Content -LiteralPath $arqManTmp -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if ("$($relido.RunId)" -ne "$($Script:Estado.RunId)" -or [long]$relido.Arquivos -ne [long]$manOrigem.Arquivos) { throw 'manifesto relido não confere' }
        $hashMan = Get-HashArquivo -Caminho $arqManTmp
        if (-not $hashMan) { throw 'hash do manifesto indisponível' }
    } catch {
        Write-Log ('Backup BLOQUEADO [BACKUP_MANIFESTO]: o manifesto não pôde ser gravado/verificado ({0}). A pasta {1} continua provisória; nenhuma remoção.' -f (Get-ErroDescricao $_), $parcial) 'ERRO'
        try { if (Test-Path -LiteralPath $arqManTmp) { Remove-Item -LiteralPath $arqManTmp -Force -ErrorAction Stop } } catch { <# manifesto provisório não removido: a pasta continua provisória e o backup já foi bloqueado #> }
        return $false
    }
    try { Move-Item -LiteralPath $parcial -Destination $destino -ErrorAction Stop }
    catch {
        Write-Log ('Backup BLOQUEADO: a cópia verificada não pôde ser publicada ({0}); a pasta {1} continua provisória.' -f (Get-ErroDescricao $_), $parcial) 'ERRO'
        try { Remove-Item -LiteralPath $arqManTmp -Force -ErrorAction Stop } catch { <# manifesto provisório não removido: a pasta continua provisória e o backup já foi bloqueado #> }
        return $false
    }
    $publicado = $false
    try {
        Move-Item -LiteralPath $arqManTmp -Destination $arqMan -ErrorAction Stop
        $publicado = (Test-Path -LiteralPath $destino) -and -not (Test-Path -LiteralPath $parcial) -and ((Get-HashArquivo -Caminho $arqMan) -eq $hashMan)
    } catch { <# publicação não confirmada: tratada logo abaixo ($publicado continua $false) #> }
    if (-not $publicado) {
        # o nome final nunca fica sem manifesto válido: a pasta volta a ser provisória
        $voltou = $false; try { Move-Item -LiteralPath $destino -Destination $parcial -ErrorAction Stop; $voltou = $true } catch { <# a pasta não voltou a ser provisória: a mensagem abaixo avisa o operador #> }
        Write-Log ('Backup BLOQUEADO: publicação não confirmada (pasta + manifesto). {0}' -f $(if ($voltou) { "A pasta voltou para $parcial (provisória)." } else { "ATENÇÃO: a pasta $destino ficou sem manifesto confirmado — NÃO é backup válido." })) 'ERRO'
        return $false
    }

    $Script:Stats.BackupsCriados++
    Add-BackupEvidencia -Evidencia ([pscustomobject][ordered]@{ Conta = $Usuario.Nome; SID = $Usuario.SID; Regra = $Regra; Origem = $Usuario.Perfil; Destino = $destino; Manifesto = $arqMan; HashManifesto = $hashMan
        Arquivos = $manOrigem.Arquivos; Bytes = [long]$manOrigem.Bytes; Verificacao = $man.Verificacao; Limites = @($man.Limites); Vinculos = @($man.Vinculos); RestauracaoTestada = $false })
    Write-Log ('Backup VÁLIDO — {0} arquivo(s), {1}, destino {2}, manifesto {3} (SHA-256 {4}), RunId {5}.' -f `
        $manOrigem.Arquivos, (Format-Bytes $manOrigem.Bytes), $destino, $arqMan, $hashMan, $Script:Estado.RunId) 'OK'
    return $true
}
