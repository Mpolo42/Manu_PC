# Manutenção Windows Unificada — módulo ManutencaoWindows
# 07-Fallback-Perfil
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 7 — MOTOR DE FALLBACK DE PERFIL (fail-closed, separado da limpeza)
# =============================================================================

function Remove-UserProfileFallbackSafely {
    <#
      Usado SOMENTE quando o mecanismo oficial (Win32_UserProfile) falhou.
      Diferenças essenciais em relação ao motor de limpeza:
        - valida Assert-CaminhoPerfil (SID + filho direto de C:\Users + volume);
        - NÃO aplica IdadeMinimaArquivoHoras (nunca deixa perfil pela metade
          por causa de política de idade de arquivo);
        - não segue reparse points, remove o vínculo e segue;
        - reporta se algo restou, para que a verificação final acuse resíduo.
    #>
    param([Parameter(Mandatory = $true)][string]$CaminhoPerfil,
          [Parameter(Mandatory = $true)][string]$SidEsperado,
          [switch]$VinculoPreValidado,
          [string]$Tipo = '')

    $res = [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0.0; Completo = $false }

    if (-not (Assert-OperationAllowed -Operacao Perfil -Tipo $Tipo)) { return $res }
    if (-not (Assert-CaminhoPerfil -Caminho $CaminhoPerfil -SidEsperado $SidEsperado -PermitirResiduoPreValidado:$VinculoPreValidado)) { return $res }
    if (-not (Assert-NoUnsafeReparsePoint -Caminho $CaminhoPerfil -Rotulo 'Perfil')) { return $res }
    if (-not (Assert-NoUnsafeReparsePointChain -Caminho $CaminhoPerfil -Ancora $Script:RaizPerfis -Rotulo 'Perfil' -ConfirmarResolucao)) { return $res }
    if ($Script:Estado.Simulacao) {
        Write-Log "[SIMULAÇÃO] Fallback removeria a árvore do perfil: $CaminhoPerfil" 'SIM'
        $res.Completo = $true
        return $res
    }

    $res = Remove-ArvorePerfil -Caminho $CaminhoPerfil -Raiz (Get-CaminhoNormalizado $CaminhoPerfil) -Nivel 0
    # A ausência precisa ser comprovada também no resultado do fallback. Uma
    # leitura negada não significa árvore removida (mesmo com Continue no chamador).
    $leitura = Get-EstadoLeituraCaminho -Caminho $CaminhoPerfil
    if ($leitura.Estado -eq 'Desconhecido') {
        Write-Log ('Fallback: ausência da pasta NÃO confirmada ({0}).' -f $leitura.Motivo) 'AVISO'
    }
    $res | Add-Member -NotePropertyName Completo -NotePropertyValue ($leitura.Estado -eq 'Ausente') -Force
    return $res
}

function Remove-ArvorePerfil {
    <#
      Recursão interna do fallback. Cada nível confirma que continua DENTRO da
      árvore do perfil validado (defesa contra links e contra troca de caminho
      no meio da operação).
    #>
    param([string]$Caminho, [string]$Raiz, [int]$Nivel)

    $res = [pscustomobject]@{ Removidos = 0; Ignorados = 0; Bytes = 0.0 }
    if ($Nivel -gt 32) { Write-Log "Profundidade excessiva no perfil, ignorado: $Caminho" 'SKIP' -SemConsole; $res.Ignorados++; return $res }

    $full = Get-CaminhoNormalizado $Caminho
    if (-not $full) { $res.Ignorados++; return $res }
    if (-not (Test-CaminhoSobAncora -Caminho $full -Ancora $Raiz)) {
        Write-Log "BLOQUEADO: item fora da árvore do perfil: $full" 'AVISO'
        $res.Ignorados++; return $res
    }

    $item = $null
    try { $item = Get-Item -LiteralPath $full -Force -ErrorAction Stop }
    catch { $res.Ignorados++; return $res }

    if (Test-EhReparsePoint $item) {
        try {
            Remove-VinculoSeguro -Item $item
            $res.Removidos++
        } catch { Write-Log ("Vínculo do perfil não removido: {0} ({1})" -f $full, (Get-ErroDescricao $_)) 'DETAL' -SemConsole; $res.Ignorados++ }
        return $res
    }

    if (-not $item.PSIsContainer) {
        $tam = 0.0
        try { $tam = [double]$item.Length } catch { <# item sem tamanho legível: conta 0 byte no total liberado #> }
        try {
            Remove-Item -LiteralPath $full -Force -ErrorAction Stop
            $res.Removidos++; $res.Bytes += $tam
        } catch {
            try {
                $item.Attributes = [IO.FileAttributes]::Normal
                Remove-Item -LiteralPath $full -Force -ErrorAction Stop
                $res.Removidos++; $res.Bytes += $tam
            } catch { Write-Log ("Arquivo do perfil não removido: {0} ({1})" -f $full, (Get-ErroDescricao $_)) 'DETAL' -SemConsole; $res.Ignorados++ }
        }
        return $res
    }

    $filhos = @()
    try { $filhos = @(Get-ChildItem -LiteralPath $full -Force -ErrorAction Stop) }
    catch { $res.Ignorados++; return $res }

    foreach ($f in $filhos) {
        $r = Remove-ArvorePerfil -Caminho $f.FullName -Raiz $Raiz -Nivel ($Nivel + 1)
        $res.Removidos += $r.Removidos; $res.Ignorados += $r.Ignorados; $res.Bytes += $r.Bytes
    }
    # Mesmo princípio do motor de temporários: sem -Recurse no fecho.
    if ($res.Ignorados -eq 0) {
        $restante = @()
        try { $restante = @(Get-ChildItem -LiteralPath $full -Force -ErrorAction Stop) } catch { $restante = @($null) }
        if ($restante.Count -eq 0) {
            try { Remove-Item -LiteralPath $full -Force -ErrorAction Stop }
            catch { Write-Log ("Pasta do perfil vazia não removida: {0} ({1})" -f $full, (Get-ErroDescricao $_)) 'DETAL' -SemConsole; $res.Ignorados++ }
        } else {
            Write-Log ("Pasta do perfil mantida (itens remanescentes): {0}" -f $full) 'DETAL' -SemConsole
            $res.Ignorados++
        }
    } else {
        Write-Log ("Pasta do perfil mantida (itens ignorados na subárvore): {0}" -f $full) 'DETAL' -SemConsole
    }
    return $res
}
