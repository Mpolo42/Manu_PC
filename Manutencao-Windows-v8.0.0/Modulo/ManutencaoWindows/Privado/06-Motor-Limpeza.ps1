# Manutenção Windows Unificada — módulo ManutencaoWindows
# 06-Motor-Limpeza
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 6 — MOTOR DE LIMPEZA (tolerante a falhas)
# =============================================================================

function Remove-TemporaryItemSafely {
    <#
      Motor EXCLUSIVO de temporários/caches. Características:
        - respeita IdadeMinimaArquivoHoras;
        - revalida a lista branca em CADA item, inclusive na recursão;
        - nunca segue reparse points (remove o vínculo, jamais o destino);
        - falha de um item nunca interrompe o restante;
        - contabiliza bytes reais.
      Nunca é usado para excluir perfis de usuário.
    #>
    param([Parameter(Mandatory = $true)][string]$Caminho, [int]$Nivel = 0)

    $res = [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0.0 }

    if (-not (Assert-CaminhoTemporario -Caminho $Caminho -Silenciosa:($Nivel -gt 0))) { $res.Ignorados++; return $res }
    if ($Nivel -gt $Script:Config.ProfundidadeMaxima) {
        Write-Log "Profundidade máxima atingida, ignorado: $Caminho" 'SKIP' -SemConsole
        $res.Ignorados++; return $res
    }

    $item = $null
    try { $item = Get-Item -LiteralPath $Caminho -Force -ErrorAction Stop }
    catch { Write-Log ("Inacessível ({1}): {0}" -f $Caminho, (Get-ErroDescricao $_)) 'DETAL' -SemConsole; $res.Ignorados++; return $res }

    # --- reparse points: nunca atravessar ---
    if (Test-EhReparsePoint $item) {
        $alvo = Get-AlvoDoLink -Item $item
        if (-not $alvo -or -not (Assert-CaminhoTemporario -Caminho $alvo -Silenciosa)) {
            Write-Log ("Link ignorado por precaução: {0} -> {1}" -f $item.FullName, $(if ($alvo) { $alvo } else { 'alvo desconhecido' })) 'SKIP'
            $res.Ignorados++; return $res
        }
        if ($Script:Estado.Simulacao) {
            Write-Log "[SIMULAÇÃO] Vínculo seria removido (destino intacto): $($item.FullName)" 'DETAL' -SemConsole
            $res.Removidos++; return $res
        }
        try {
            Remove-VinculoSeguro -Item $item
            $res.Removidos++
        } catch { Write-Log ("Vínculo não removido: {0} ({1})" -f $item.FullName, (Get-ErroDescricao $_)) 'DETAL' -SemConsole; $res.Ignorados++ }
        return $res
    }

    # --- arquivo ---
    if (-not $item.PSIsContainer) {
        $Script:Stats.ArquivosAnalisados++

        if ($Script:Config.IdadeMinimaArquivoHoras -gt 0) {
            if (((Get-Date) - $item.LastWriteTime).TotalHours -lt $Script:Config.IdadeMinimaArquivoHoras) {
                Write-Log "Recente demais, preservado: $($item.FullName)" 'DETAL' -SemConsole
                $res.Ignorados++; return $res
            }
        }

        $tam = 0.0
        try { $tam = [double]$item.Length } catch { <# item sem tamanho legível: conta 0 byte no total liberado #> }

        if ($Script:Estado.Simulacao) {
            Write-Log ("[SIMULAÇÃO] Seria removido: {0} ({1})" -f $item.FullName, (Format-Bytes $tam)) 'DETAL' -SemConsole
            $res.Removidos++; $res.Bytes += $tam; return $res
        }
        try {
            Remove-Item -LiteralPath $item.FullName -Force -ErrorAction Stop
            $res.Removidos++; $res.Bytes += $tam
        } catch {
            try {
                $item.Attributes = [IO.FileAttributes]::Normal
                Remove-Item -LiteralPath $item.FullName -Force -ErrorAction Stop
                $res.Removidos++; $res.Bytes += $tam
            } catch {
                Write-Log ("NÃO REMOVIDO: {0} ({1})" -f $item.FullName, (Get-ErroDescricao $_)) 'DETAL' -SemConsole
                $res.Ignorados++
            }
        }
        return $res
    }

    # --- diretório: desce item a item (nunca -Recurse cego) ---
    $filhos = @()
    try { $filhos = @(Get-ChildItem -LiteralPath $item.FullName -Force -ErrorAction Stop) }
    catch { Write-Log ("Conteúdo inacessível ({1}): {0}" -f $item.FullName, (Get-ErroDescricao $_)) 'DETAL' -SemConsole; $res.Ignorados++; return $res }

    foreach ($f in $filhos) {
        $r = Remove-TemporaryItemSafely -Caminho $f.FullName -Nivel ($Nivel + 1)
        $res.Removidos += $r.Removidos; $res.Ignorados += $r.Ignorados; $res.Bytes += $r.Bytes
    }

    if ($Script:Estado.Simulacao) { return $res }

    # Diretório já processado filho a filho. Nada de -Recurse aqui: um -Recurse
    # final contornaria todas as validações feitas item a item acima.
    if ($res.Ignorados -eq 0 -and $Nivel -gt 0) {
        $restante = @()
        try { $restante = @(Get-ChildItem -LiteralPath $item.FullName -Force -ErrorAction Stop) } catch { $restante = @($null) }
        if ($restante.Count -eq 0) {
            try { Remove-Item -LiteralPath $item.FullName -Force -ErrorAction Stop }
            catch {
                Write-Log ("Pasta vazia não removida: {0} ({1})" -f $item.FullName, (Get-ErroDescricao $_)) 'DETAL' -SemConsole
                $res.Ignorados++
            }
        } else {
            Write-Log ("Pasta mantida (ainda contém itens): {0}" -f $item.FullName) 'DETAL' -SemConsole
            $res.Ignorados++
        }
    }
    return $res
}

function Clear-TargetFolder {
    <# Esvazia o CONTEÚDO de uma pasta autorizada; a pasta em si é preservada. #>
    param([Parameter(Mandatory = $true)][string]$Caminho,
          [Parameter(Mandatory = $true)][string]$Rotulo,
          [switch]$SemProgresso)

    # 7.3.0 — Motivo distingue "pasta inexistente" (normal) de "não listável /
    # bloqueada" (problema): antes ambos voltavam Executado=false, Ignorados=0 e
    # o chamador marcava CONCLUÍDO.
    $vazio = [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0.0; Executado = $false; Motivo = 'bloqueado' }

    if (-not (Assert-OperationAllowed -Operacao Limpeza)) { $vazio.Motivo = 'contexto'; return $vazio }
    if (-not (Test-Path -LiteralPath $Caminho)) { Write-Log "$Rotulo — inexistente, ignorado" 'DETAL' -SemConsole; $vazio.Motivo = 'inexistente'; return $vazio }
    if (-not (Assert-CaminhoTemporario -Caminho $Caminho)) { $vazio.Motivo = 'bloqueado'; return $vazio }

    # A PRÓPRIA raiz e TODOS os seus ancestrais precisam ser verificados ANTES de
    # qualquer Get-ChildItem: se um deles for junction/symlink/mount point,
    # enumerar já significaria seguir o link para fora da área autorizada.
    if (-not (Assert-NoUnsafeReparsePoint -Caminho $Caminho -Rotulo $Rotulo)) { return $vazio }
    $ancora = Get-AncoraDeCaminho -Caminho $Caminho
    if (-not $ancora -or -not (Assert-NoUnsafeReparsePointChain -Caminho $Caminho -Ancora $ancora -Rotulo $Rotulo -ConfirmarResolucao)) { return $vazio }

    $Script:Stats.PastasAnalisadas++
    $inicioOp = Get-SegundosMonotonicos
    $filhos = @()
    try { $filhos = @(Get-ChildItem -LiteralPath $Caminho -Force -ErrorAction Stop) }
    catch { Write-Log ("$Rotulo — não foi possível listar ({0})" -f (Get-ErroDescricao $_)) 'AVISO'; $vazio.Motivo = 'nao_listavel'; return $vazio }

    $tot = [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0.0; Executado = $true; Motivo = 'executado' }
    $i = 0
    foreach ($f in $filhos) {
        $i++
        if (-not $Silencioso -and -not $SemProgresso -and $filhos.Count -gt 25 -and ($i % 25) -eq 0) {
            Write-Progress -Activity "Limpando $Rotulo" -Status "$i de $($filhos.Count)" -PercentComplete (($i / $filhos.Count) * 100)
        }
        $r = Remove-TemporaryItemSafely -Caminho $f.FullName
        $tot.Removidos += $r.Removidos; $tot.Ignorados += $r.Ignorados; $tot.Bytes += $r.Bytes
    }
    if (-not $Silencioso -and -not $SemProgresso) { Write-Progress -Activity "Limpando $Rotulo" -Completed }

    # 7.8 (QA-03) — real soma em $Script:Stats; simulação em $Script:StatsSimulados (nunca no real)
    Add-ContadorExecucao -Nome 'ArquivosRemovidos' -Valor $tot.Removidos
    Add-ContadorExecucao -Nome 'ArquivosIgnorados' -Valor $tot.Ignorados
    Add-ContadorExecucao -Nome 'EspacoLiberado' -Valor $tot.Bytes
    $null = Add-OperacaoRegistro -Tipo 'Limpeza' -Rotulo $Rotulo -Modulo 'Limpeza' -Itens $tot.Removidos -Bytes $tot.Bytes -Ignorados $tot.Ignorados -InicioSeg $inicioOp `
        -Resultado $(if ($Script:Estado.Simulacao) { 'seriam removidos' } elseif ($tot.Ignorados -gt 0) { 'parcial' } else { 'removidos' })

    $verbo = if ($Script:Estado.Simulacao) { 'seriam removidos' } else { 'removidos' }
    $pref  = if ($Script:Estado.Simulacao) { '[SIMULAÇÃO] ' } else { '' }
    Write-Log ("{0}{1}: {2} item(ns) {3}, {4} ignorado(s), {5}" -f $pref, $Rotulo, $tot.Removidos, $verbo, $tot.Ignorados, (Format-Bytes $tot.Bytes)) `
        $(if ($tot.Ignorados -gt 0) { 'AVISO' } else { 'OK' })
    return $tot
}

function Measure-FolderSafely {
    <#
      Enumeração segura para AUDITORIA: profundidade limitada, não segue
      reparse points, tolera acesso negado, não altera nada.
      Substitui Get-ChildItem -Recurse irrestrito.
    #>
    param([string]$Caminho, [int]$Nivel = 0, [int]$NivelMaximo = 6)

    $res = [pscustomobject]@{ Arquivos = 0; Bytes = 0.0; Inacessiveis = 0 }
    if ($Nivel -gt $NivelMaximo) { return $res }

    $filhos = @()
    try { $filhos = @(Get-ChildItem -LiteralPath $Caminho -Force -ErrorAction Stop) }
    catch { $res.Inacessiveis++; return $res }

    foreach ($f in $filhos) {
        try {
            if (Test-EhReparsePoint $f) { continue }
            if ($f.PSIsContainer) {
                $sub = Measure-FolderSafely -Caminho $f.FullName -Nivel ($Nivel + 1) -NivelMaximo $NivelMaximo
                $res.Arquivos += $sub.Arquivos; $res.Bytes += $sub.Bytes; $res.Inacessiveis += $sub.Inacessiveis
            } else {
                $res.Arquivos++; $res.Bytes += [double]$f.Length
            }
        } catch { $res.Inacessiveis++ }
    }
    return $res
}
