# Manutenção Windows Unificada — módulo ManutencaoWindows (7.6.0)
# 10-Selecao-Backup-Exclusao
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 10 — SELEÇÃO, BACKUP E EXCLUSÃO (fail-closed)
# =============================================================================

function Limit-Texto {
    param([string]$Texto, [int]$Max)
    if (-not $Texto) { return '' }
    if ($Texto.Length -le $Max) { return $Texto }
    return $Texto.Substring(0, [Math]::Max(1, $Max - 3)) + '...'
}

function Show-UserTable {
    <#
      7.5 — tabela de candidatos (Add-LinhasTabelaPerfis, pura) com paginação
      "[Página x/y]". Um bloco por SID; motivo completo; -Detalhado mantido
      por compatibilidade (o motivo já é sempre completo).
    #>
    param($Usuarios, [switch]$Detalhado, $Plano = $null, [switch]$Resultado)
    if ($Silencioso) { return }
    $lista = @(ConvertTo-ItensTabela -Itens @($Usuarios))
    $dim = Get-DimensoesConsole
    $l = New-Object System.Collections.ArrayList
    Add-LinhasTabelaPerfis -Destino $l -Itens $lista -Largura $dim.Largura -Resumo $(if ($Plano) { @(Get-ResumoPlanoTexto -Plano $Plano) } else { $null })
    Show-LinhasPaginadas -Linhas $l -Titulo $(if ($Resultado) { 'POLÍTICAS DE PERFIS — RESULTADO' } else { 'POLÍTICAS DE PERFIS — AVALIAÇÃO' })
}

function ConvertTo-ItensTabela {
    <# 7.5 — linhas no formato antigo (Elegivel/Perfil, sem Estado) recebem Estado/Caminho para a tabela única; itens do plano passam intactos. #>
    param([object[]]$Itens = @())
    foreach ($i in @($Itens)) {
        if (-not $i) { continue }
        if (-not $i.PSObject.Properties['Estado']) {
            $i | Add-Member -Force -NotePropertyMembers @{ Estado = $(if ($i.Elegivel) { 'Autorizado' } else { 'Bloqueado' }); Caminho = $i.Perfil; Regra = 'Local180'; Backup = 'Obrigatorio'; EstadoAD = 'NaoConsultado'; Explicacao = 'levantamento anterior à 7.5'; Acao = 'nenhuma' }
        }
        $i
    }
}

function ConvertTo-InteiroNaFaixa {
    <#
      PURA (rc5): texto digitado pelo operador -> [int] dentro de [Min, Max], ou
      $null. Nunca lança: antes, "99999999999" passava no ^\d+$ e o [int]
      derrubava a ferramenta inteira (Configurações não roda sob
      Invoke-ComProtecao) ou reprovava o módulo de perfis.
    #>
    param([string]$Texto, [long]$Min, [long]$Max)
    $t = "$Texto".Trim()
    if ($t -notmatch '^\d{1,18}$') { return $null }
    $n = [long]$t
    if ($n -lt $Min -or $n -gt $Max) { return $null }
    return [int]$n
}

function Expand-Selecao {
    <#
      rc5 — entrada do operador nunca lança nem gera listas gigantes: número
      fora da faixa é descartado e o intervalo é RECORTADO a [1, Max] antes de
      ser expandido (antes "1-2000000000" montava 2 bilhões de itens).
    #>
    param([string]$Texto, [int]$Max)
    $out = New-Object System.Collections.ArrayList
    if ($Max -lt 1) { return @() }
    foreach ($parte in ($Texto -split '[,;\s]+' | Where-Object { $_ })) {
        if ($parte -match '^(\d+)\s*-\s*(\d+)$') {
            $ini = $Matches[1]; $fim = $Matches[2]
            $a = ConvertTo-InteiroNaFaixa -Texto $ini -Min 0 -Max ([int]::MaxValue)
            $b = ConvertTo-InteiroNaFaixa -Texto $fim -Min 0 -Max ([int]::MaxValue)
            if ($null -eq $a -or $a -gt $Max) { continue }                            # início fora da lista
            if ($null -eq $b -or $b -gt $Max) { if ($fim -match '^\d+$') { $b = $Max } else { continue } }   # fim além da lista: recorta
            for ($i = [Math]::Max(1, $a); $i -le $b; $i++) { [void]$out.Add($i) }
        } else {
            $n = ConvertTo-InteiroNaFaixa -Texto $parte -Min 1 -Max $Max
            if ($null -ne $n) { [void]$out.Add($n) }
        }
    }
    return @($out | Select-Object -Unique)
}

function Show-UserSelection {
    <#
      7.5 — seleção na TABELA ÚNICA (mesma numeração, paginada): números e
      intervalos marcam/desmarcam, T todos os autorizados, N nenhum, P/A troca de
      página, C segue para o PLANO, X cancela. Só AUTORIZADO é selecionável:
      regra sem permissão, proteção ou prova ausente nunca entram. Os totais
      com/sem backup da seleção ficam sempre visíveis.
    #>
    param($Usuarios, $Plano = $null)
    $lista = @(Get-ItensOrdenadosPlano -Itens @(ConvertTo-ItensTabela -Itens @($Usuarios)))
    if ($lista.Count -eq 0) { return $null }
    $candidatos = @($lista | Where-Object { $_.Estado -eq 'Autorizado' })
    if ($candidatos.Count -eq 0) {
        Write-Titulo 'NENHUM PERFIL SELECIONÁVEL'
        Show-UserTable -Usuarios $lista -Plano $Plano
        Write-Log 'Nenhum alvo autorizado. Nada será alterado.' 'OK'
        return $null
    }
    $pagina = 0; $msg = $null
    while ($true) {
        $dim = Get-DimensoesConsole
        $l = New-Object System.Collections.ArrayList
        Add-LinhasTabelaPerfis -Destino $l -Itens $lista -Largura $dim.Largura -ComSelecao -Resumo $(if ($Plano) { @(Get-ResumoPlanoTexto -Plano $Plano) } else { $null })
        $marcados = @($lista | Where-Object { $_.Selecionado -and $_.Estado -eq 'Autorizado' })
        $rodape = New-Object System.Collections.ArrayList
        Add-LinhasQuebradas -Destino $rodape -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('Seleção: {0}' -f (Get-TextoTotaisSelecao -Itens $marcados)) -Cor 'Yellow' -Largura $dim.Largura -Recuo 3
        Add-LinhasQuebradas -Destino $rodape -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto '[1,3] marcar  [2-5] intervalo  [T] todos os autorizados  [N] nenhum  [P/A] página  [C] continuar para o plano  [X] cancelar' -Cor 'Padrao' -Largura $dim.Largura -Recuo 3
        if ($msg) { Add-LinhasQuebradas -Destino $rodape -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $msg -Cor 'Yellow' -Largura $dim.Largura -Recuo 3 }
        $msg = $null
        $listaPag = Split-LinhasEmPaginas -Linhas @($l) -Altura ([Math]::Max(8, $dim.Altura - $rodape.Count)) -Largura $dim.Largura -Titulo 'SELEÇÃO DE ALVOS' -Navegacao 'P próxima · A anterior (a seleção continua valendo)'
        $pags = @($listaPag)   # (lista devolvida com ",": atribuir antes de enumerar)
        if ($pagina -ge $pags.Count) { $pagina = $pags.Count - 1 }
        if (-not $Silencioso) { try { Clear-Host } catch { } }
        Write-LinhasTela -Linhas $pags[$pagina]
        Write-LinhasTela -Linhas $rodape
        $op = "$(Read-Host '  Opção')".Trim()
        switch -Regex ($op) {
            '^[Tt]$' { foreach ($u in $candidatos) { $u.Selecionado = $true }; continue }
            '^[Nn]$' { foreach ($u in $lista) { $u.Selecionado = $false }; continue }
            '^[Pp]$' { if ($pagina -lt $pags.Count - 1) { $pagina++ }; continue }
            '^[Aa]$' { if ($pagina -gt 0) { $pagina-- }; continue }
            '^[Xx]$' { Write-Log 'Cancelado pelo operador na tela de seleção.' 'INFO'; $Script:Estado.Cancelado = $true; return $null }
            '^[Cc]$' {
                $sel = @($lista | Where-Object { $_.Selecionado -and $_.Estado -eq 'Autorizado' })
                if ($sel.Count -eq 0) { $msg = 'Nenhum alvo marcado.'; continue }
                return $sel
            }
            default {
                $idx = @(Expand-Selecao -Texto $op -Max $lista.Count)
                if ($idx.Count -eq 0) { $msg = 'Entrada inválida.'; continue }
                foreach ($i in $idx) {
                    $u = $lista[$i - 1]
                    if ($u.Estado -ne 'Autorizado') {
                        $msg = ('[{0}] {1} não é selecionável ({2}): {3}' -f $i, $u.Nome, $u.Estado, @($u.Motivos)[0])
                        Write-Log ("Tentativa de selecionar alvo não autorizado: {0} — {1}" -f $u.Nome, (@($u.Motivos) -join ' / ')) 'SKIP' -SemConsole
                        continue
                    }
                    $u.Selecionado = -not $u.Selecionado
                }
            }
        }
    }
}

function Confirm-UserDeletion {
    <#
      7.5 — PLANO concreto (Add-LinhasPlanoExclusao, puro) e confirmação única
      "EXCLUIR <quantidade>": um bloco por SID com a regra efetiva (e a
      explicação quando veio do AD), as AÇÕES (conta local + perfil aparecem
      as duas), o backup da regra e os totais com/sem backup. Simulação: mostra
      o plano e segue sem alterar nada. Sem operador presente: recusa.
    #>
    param($Selecionados)
    $sel = @(ConvertTo-ItensTabela -Itens @($Selecionados))
    if ($sel.Count -eq 0) { return $false }
    if (($Silencioso -or $NaoPausar) -and -not $Script:Estado.Simulacao) {
        Write-Log 'Confirmação de exclusão sem operador presente — recusada (use -Modo Corporativo com a tarefa explícita).' 'SKIP'
        return $false
    }
    $dim = Get-DimensoesConsole
    $l = New-Object System.Collections.ArrayList
    Add-LinhasPlanoExclusao -Destino $l -Itens $sel -Largura $dim.Largura -DestinoBackup "$($Script:Config.DestinoBackup)" -Simulacao ([bool]$Script:Estado.Simulacao)
    if (-not $Silencioso) { try { Clear-Host } catch { } }
    # 7.5 — título DENTRO da paginação: com várias páginas o paginador limpa a tela antes da 1ª,
    # e um título impresso antes (Write-Titulo) sumia — o plano paginado ficava sem título
    Show-LinhasPaginadas -Linhas $l -Titulo 'PLANO DE EXCLUSÃO — CONFIRA ANTES DE CONFIRMAR'
    if ($Script:Estado.Simulacao) {
        if (-not $NaoPausar -and -not $Silencioso) { Read-Host '  ENTER para continuar a simulação' | Out-Null }
        return $true
    }
    Write-Host '  Operação IRREVERSÍVEL. Não há desfazer.' -ForegroundColor Red
    $esperado = 'EXCLUIR {0}' -f $sel.Count
    $resp = Read-Host ("  Digite exatamente '{0}' para confirmar (ENTER cancela)" -f $esperado)
    if ("$resp".Trim() -cne $esperado) {
        Write-Log 'Exclusão cancelada na confirmação final.' 'OK'
        $Script:Estado.Cancelado = $true
        return $false
    }
    Write-Log ('Confirmação explícita recebida para {0} alvo(s): {1}' -f $sel.Count, (Get-TextoTotaisSelecao -Itens $sel)) 'INFO'
    return $true
}

function Get-ProcessosPorSid {
    <#
      7.3.0 — retorna SEMPRE um objeto:
        Confiavel  : $true só quando todos os donos relevantes foram determinados
        Processos  : @(...) — vazio é "zero processos", não falha
        Erro       : descrição quando Confiavel = $false
      Antes a função devolvia um array vazio pelo pipeline, que chegava ao
      chamador como $null e era confundido com falha de consulta.
      Processo que terminou durante a consulta é ignorado; acesso negado a um
      processo que continua vivo torna o resultado não confiável.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid)

    $lista = New-Object System.Collections.ArrayList
    $procs = $null
    try { $procs = @(Get-CimInstance -ClassName Win32_Process -ErrorAction Stop | Where-Object { $_.ProcessId -gt 4 }) }
    catch {
        return [pscustomobject]@{ Confiavel = $false; Processos = @(); Erro = ('enumeração de processos falhou: {0}' -f (Get-ErroDescricao $_)) }
    }

    $indeterminados = 0
    foreach ($pr in $procs) {
        $dono = $null
        try { $dono = Invoke-CimMethod -InputObject $pr -MethodName GetOwnerSid -ErrorAction Stop }
        catch {
            if (-not (Get-Process -Id $pr.ProcessId -ErrorAction SilentlyContinue)) { continue }   # terminou
            $indeterminados++; continue
        }
        if ($null -eq $dono -or $dono.ReturnValue -ne 0) {
            if (-not (Get-Process -Id $pr.ProcessId -ErrorAction SilentlyContinue)) { continue }
            $indeterminados++; continue
        }
        if ($dono.Sid -eq $Sid) { [void]$lista.Add([pscustomobject]@{ Nome = $pr.Name; ProcessId = $pr.ProcessId }) }
    }

    if ($indeterminados -gt 0) {
        return [pscustomobject]@{ Confiavel = $false; Processos = @($lista); Erro = ('{0} processo(s) vivo(s) com proprietário indeterminado' -f $indeterminados) }
    }
    return [pscustomobject]@{ Confiavel = $true; Processos = @($lista); Erro = $null }
}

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
    #>
    param([Parameter(Mandatory = $true)][string]$Raiz, [int]$Nivel = 0, [string]$Base = '')

    $res = [pscustomobject]@{ Itens = @{}; Bytes = 0.0; Arquivos = 0; Inacessiveis = @(); Completo = $true; Nuvem = @(); Criptografados = @() }
    if ($Nivel -gt 64) { $res.Completo = $false; $res.Inacessiveis += "$Base (profundidade excessiva)"; return $res }
    if (-not $Base) { $Base = '' }

    $filhos = @()
    try { $filhos = @(Get-ChildItem -LiteralPath $Raiz -Force -ErrorAction Stop) }
    catch { $res.Completo = $false; $res.Inacessiveis += ("{0} ({1})" -f $Raiz, (Get-ErroDescricao $_)); return $res }

    foreach ($f in $filhos) {
        $rel = if ($Base) { Join-Path $Base $f.Name } else { $f.Name }
        try {
            if (Test-EhReparsePoint $f) { continue }     # robocopy /XJ ignora
            if ($f.PSIsContainer) {
                $sub = Get-ManifestoPasta -Raiz $f.FullName -Nivel ($Nivel + 1) -Base $rel
                foreach ($k in $sub.Itens.Keys) { $res.Itens[$k] = $sub.Itens[$k] }
                $res.Bytes += $sub.Bytes; $res.Arquivos += $sub.Arquivos
                $res.Inacessiveis += $sub.Inacessiveis
                $res.Nuvem += @($sub.Nuvem); $res.Criptografados += @($sub.Criptografados)
                if (-not $sub.Completo) { $res.Completo = $false }
            } else {
                $at = [int]$f.Attributes
                if (($at -band 0x1000) -or ($at -band 0x40000) -or ($at -band 0x400000)) { $res.Nuvem += $rel }
                if ($at -band 0x4000) { $res.Criptografados += $rel }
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

    if ($paraHash.Count -gt 0 -and $faltando.Count -eq 0 -and $divergentes.Count -eq 0) {
        foreach ($k in $paraHash) {
            $o = Join-Path $CaminhoOrigem $k
            $d = Join-Path $CaminhoDestino $k
            $ho = Get-HashArquivo -Caminho $o
            $hd = Get-HashArquivo -Caminho $d
            if (-not $ho -or -not $hd -or $ho -ne $hd) { $hashDivergentes += $k }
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
        SuspeitosPorData = $suspeitosPorData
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
        } catch { }
        # 2) Letra mapeada equivalente, quando existir
        try {
            $raizUnc = Get-CaminhoNormalizado $Caminho
            foreach ($m in (Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=4' -ErrorAction Stop)) {
                $prov = Get-CaminhoNormalizado $m.ProviderName
                if ($prov -and $raizUnc -and (Test-CaminhoSobAncora -Caminho $raizUnc -Ancora $prov)) {
                    return [pscustomobject]@{ Bytes = [double]$m.FreeSpace; Conhecido = $true; Tipo = "UNC (mapeado em $($m.DeviceID))" }
                }
            }
        } catch { }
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
    } catch { }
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
      Limites declarados: ACLs e proprietário NÃO são copiados (/COPY:DAT);
      fluxos alternativos (ADS) são copiados pelo robocopy mas não verificados
      pelo manifesto; junções/links não são seguidos (/XJ); restauração só é
      testada em laboratório. Simulação: valida o destino e não copia nada.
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
    $mudou = Test-ManifestoEstavel -A $manOrigem -B $manOrigemB
    if (-not $mudou.Estavel) {
        Write-Log ("A origem mudou durante a cópia ({0}). Repetindo a cópia uma vez..." -f $mudou.Resumo) 'AVISO'
        $manOrigem = $manOrigemB
        $r = Invoke-NativeCommand -Arquivo 'robocopy.exe' -Argumentos $argsRc
        $interp = Get-InterpretacaoRobocopy -Codigo $r.Codigo
        if ($interp.Falhou) { Write-Log ("Repetição da cópia FALHOU (robocopy {0}: {1}). Pasta {2} INCOMPLETA; nenhuma remoção." -f $r.Codigo, $interp.Texto, $parcial) 'ERRO'; return $false }
        $mudou2 = Test-ManifestoEstavel -A $manOrigem -B (Get-ManifestoPasta -Raiz $Usuario.Perfil)
        if (-not $mudou2.Estavel) { Write-Log ("A origem continua mudando ({0}) — o backup não pode ser considerado atual. Nenhuma remoção." -f $mudou2.Resumo) 'ERRO'; return $false }
        Write-Log 'Segunda cópia concluída com a origem estável.' 'OK'
    }

    $manDest = Get-ManifestoPasta -Raiz $parcial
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

    # publicação: provisória -> nome final; depois o manifesto
    try { Move-Item -LiteralPath $parcial -Destination $destino -ErrorAction Stop }
    catch { Write-Log ('Backup BLOQUEADO: a cópia verificada não pôde ser publicada ({0}); a pasta {1} continua provisória.' -f (Get-ErroDescricao $_), $parcial) 'ERRO'; return $false }
    if (-not (Test-Path -LiteralPath $destino) -or (Test-Path -LiteralPath $parcial)) { Write-Log 'Backup BLOQUEADO: publicação da cópia não confirmada.' 'ERRO'; return $false }
    $arqMan = '{0}.manifesto.json' -f $destino
    $man = [ordered]@{
        Ferramenta = $Script:AppNome; Versao = $Script:Versao; RunId = $Script:Estado.RunId; Regra = $Regra
        SID = $Usuario.SID; Conta = $Usuario.Nome; Origem = $Usuario.Perfil; Destino = $destino
        InicioUtc = $inicioUtc; FimUtc = (Get-RelogioParedeUtc).ToString('o'); Robocopy = $r.Codigo
        Arquivos = $manOrigem.Arquivos; Bytes = [long]$manOrigem.Bytes
        Verificacao = $(if ($Script:Config.VerificarIntegridadeBackupPorHash) { 'caminho, tamanho e data de cada arquivo + SHA-256 de todos' } else { 'caminho, tamanho e data de cada arquivo (SHA-256 dos suspeitos)' })
        Limites = @('ACLs e proprietário não copiados (/COPY:DAT)', 'fluxos alternativos (ADS) copiados pelo robocopy e não verificados', 'junções e links não seguidos (/XJ)', 'arquivos somente na nuvem e EFS bloqueiam o backup', 'restauração testada só em laboratório')
        Itens = @($manOrigem.Itens.Keys | Sort-Object | ForEach-Object { [pscustomobject]@{ Caminho = $_; Tamanho = [long]$manOrigem.Itens[$_].Tamanho; ModificadoUtc = ([datetime]$manOrigem.Itens[$_].ModificadoUtc).ToString('o') } })
    }
    try {
        Set-Content -LiteralPath $arqMan -Value ($man | ConvertTo-Json -Depth 4) -Encoding UTF8 -ErrorAction Stop
        $hashMan = Get-HashArquivo -Caminho $arqMan
        if (-not $hashMan) { throw 'hash do manifesto indisponível' }
    } catch { Write-Log ('Backup BLOQUEADO: o manifesto não pôde ser gravado/verificado ({0}). Nenhuma remoção.' -f (Get-ErroDescricao $_)) 'ERRO'; return $false }

    $Script:Stats.BackupsCriados++
    Write-Log ('Backup VÁLIDO — {0} arquivo(s), {1}, destino {2}, manifesto {3} (SHA-256 {4}), RunId {5}.' -f `
        $manOrigem.Arquivos, (Format-Bytes $manOrigem.Bytes), $destino, $arqMan, $hashMan, $Script:Estado.RunId) 'OK'
    return $true
}

function Invoke-RevalidacaoImediata {
    <#
      Reconsulta TUDO no instante da exclusão e REFAZ A DECISÃO ÚNICA
      (Get-DecisaoPoliticaPerfil). Dados coletados minutos antes não são
      reaproveitados; AD sem cache. Qualquer divergência => ABORTA o alvo.
      7.5 — -Regra é a regra do PLANO (ou do nome de política antigo): se a
      regra efetiva agora for OUTRA, o alvo é abortado para replanejamento
      ([REPLANEJAR]) — nunca se executa uma regra diferente da confirmada
      (uma remoção confirmada COM backup jamais vira remoção sem backup).
    #>
    param($Usuario, [int]$Dias, [string]$Regra = '')
    if (-not $Regra) { $Regra = ConvertTo-RegraPerfil $Script:Estado.PoliticaAtiva }
    $Regra = ConvertTo-RegraPerfil $Regra
    $rot = $Script:RotulosRegra[$Regra]

    Write-Log ('Revalidando dados críticos no momento da execução (regra {0})...' -f $rot) 'INFO'

    if (-not (Test-Administrator)) { Write-Log 'ABORTADO: privilégios administrativos ausentes agora.' 'ERRO'; return $null }
    $travas = Get-DecisaoAutorizacaoExclusao -Politica $Regra
    if (-not $travas.Autorizado) { Write-Log ("ABORTADO: trava de exclusão ativa para a regra '{0}': {1}" -f $rot, ($travas.Motivos -join ' / ')) 'ERRO'; return $null }
    if ($Script:Estado.DestrutivoBloqueado) { Write-Log 'ABORTADO: operações destrutivas travadas.' 'ERRO'; return $null }

    # 1) contexto atual
    $sidAtual = $null
    try { $sidAtual = ([Security.Principal.WindowsIdentity]::GetCurrent()).User.Value } catch { }
    if (-not $sidAtual) { Write-Log 'ABORTADO: não foi possível determinar o SID do contexto atual.' 'ERRO'; return $null }
    $Script:Ambiente.UsuarioSID = $sidAtual

    # 2) perfil atual
    $perfil = $null
    try { $perfil = Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$($Usuario.SID)'" -ErrorAction Stop } catch { }
    if (-not $perfil) { Write-Log 'ABORTADO: perfil não existe mais (removido por outro processo).' 'AVISO'; return $null }
    if ((Get-CaminhoNormalizado $perfil.LocalPath) -ine (Get-CaminhoNormalizado $Usuario.Perfil)) {
        Write-Log 'ABORTADO: o caminho do perfil mudou desde a seleção.' 'ERRO'; return $null
    }

    # 3) sessões, grupos, contas e identidade — tudo relido agora
    $null = Update-SessoesAmbiente
    $admins       = Get-SidsAdministradores
    $contasLocais = Get-ContasLocaisMap
    $machineSid   = Get-MachineSid
    $tipoAgora    = Get-TipoIdentidade -Sid $Usuario.SID -ContasLocais $contasLocais -MachineSid $machineSid
    if ($tipoAgora -ne $Usuario.Tipo) {
        Write-Log ("ABORTADO: tipo de identidade mudou ({0} -> {1})." -f $Usuario.Tipo, $tipoAgora) 'ERRO'; return $null
    }

    # 3b) evidência temporal: se expirou, é recoletada AGORA; sem ela não há exclusão por idade
    if (-not (Test-ReferenciaTemporalVigente)) {
        Write-Log 'Evidência temporal expirada ou ausente — revalidando o relógio antes da exclusão.' 'INFO'
        $null = Test-ReferenciaTemporal -Perfis @($perfil)
        if (-not (Test-ReferenciaTemporalVigente)) {
            Write-Log ('ABORTADO [RELOGIO]: {0}' -f $Script:Estado.MotivoReferenciaTemporal) 'ERRO'; return $null
        }
    }
    $ref = Get-ReferenciaTemporalDecisao

    # 4) evidências frescas: uso local, proteções e — conta de domínio — AD SEM cache
    $uso = Get-UltimoUsoPerfil -Perfil $perfil -ContasLocais $contasLocais
    $loc = Get-AvaliacaoUsoLocal -Uso $uso -AgoraUtc $ref.AgoraUtc
    $deps = Get-DependenciasDeContas
    $privAD = $null; $evidAD = $null; $limiteUtc = Get-LimiteInatividadeMesesUtc -AgoraUtc ([datetime]$ref.AgoraUtc)
    if ($tipoAgora -eq 'Domínio') { $privAD = Get-PrivilegioContaAD -Sid $Usuario.SID }
    $prot = @(Get-MotivosProtecaoPerfil -Perfil $perfil -Admins $admins -ContasLocais $contasLocais -MachineSid $machineSid -Dependencias $deps -Tipo $tipoAgora -PrivilegioAD $privAD)
    # atividade no AD: a AD >9 meses depende dela e ela PRECEDE a Local >180 dias (a
    # Local >365 dias tem a maior precedência e dispensa a consulta). Alvo já
    # bloqueado por proteção não precisa da consulta — ele é abortado de qualquer forma.
    if ($tipoAgora -eq 'Domínio' -and $Regra -ne 'Local365' -and $prot.Count -eq 0) {
        $evidAD = Get-EvidenciaAtividadeAD -Sid $Usuario.SID -LimiteUtc $limiteUtc -AgoraUtc ([datetime]$ref.AgoraUtc)
    }
    $ev = [pscustomobject]@{ Tipo = $tipoAgora; SemPerfil = $false; Local = $loc; AD = $(if ($evidAD) { $evidAD.Avaliacao } else { $null }); Protecoes = $prot }
    $dec = Get-DecisaoPoliticaPerfil -Evidencia $ev -Referencia $ref -Permissoes (Get-PermissoesPoliticas -Tipo $tipoAgora) -Escopo $Regra

    # 5) proteção nova (administrador, sessão, processo de dependência...) vem PRIMEIRO no motivo;
    #    depois, mesma decisão do plano? regra diferente => replanejar
    if (@($dec.Protecoes).Count) { Write-Log ("ABORTADO na revalidação: {0}" -f (@($dec.Protecoes) -join ' / ')) 'ERRO'; return $null }
    if ($dec.Regra -ne $Regra) {
        if ($dec.Regra -eq 'Nenhuma') { Write-Log ("ABORTADO na revalidação: a regra {0} não se sustenta mais — {1}" -f $rot, (@($dec.Motivos) -join ' / ')) 'AVISO' }
        else {
            Write-Log ("ABORTADO [REPLANEJAR]: a regra efetiva mudou de {0} para {1} desde a confirmação{2} — reavalie o alvo." -f $rot, $dec.Rotulo,
                $(if ($Regra -eq 'Local180') { ' (uma remoção confirmada COM backup nunca vira remoção sem backup)' } else { '' })) 'AVISO'
        }
        return $null
    }
    if ($dec.Estado -ne 'Autorizado') { Write-Log ("ABORTADO na revalidação: {0}" -f (@($dec.Motivos) -join ' / ')) 'ERRO'; return $null }

    # 6) caminho + ProfileList
    if (-not (Assert-CaminhoPerfil -Caminho $perfil.LocalPath -SidEsperado $Usuario.SID)) { return $null }

    # 7) processos por SID
    $procs = Get-ProcessosPorSid -Sid $Usuario.SID
    if (-not $procs.Confiavel) { Write-Log ('ABORTADO: processos do usuário não verificáveis ({0}).' -f $procs.Erro) 'ERRO'; return $null }

    Write-Log ('Revalidação aprovada ({0}): SID, identidade, privilégios, sessão, caminho, ProfileList e idade conferem{1}.' -f $rot, $(if ($evidAD -or $privAD) { '; AD reconsultado sem cache' } else { '' })) 'OK'
    return [pscustomobject]@{ Perfil = $perfil; Processos = @($procs.Processos); Uso = $uso; Tipo = $tipoAgora; ContasLocais = $contasLocais
                              EvidenciaAD = $evidAD; LimiteUtc = $limiteUtc; Decisao = $dec; PrivilegioAD = $privAD }
}

function Remove-OrphanProfileRegistry {
    param($Usuario)
    $chave = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$($Usuario.SID)"

    if (-not (Test-Path -LiteralPath $chave)) { Write-Log 'ProfileList já removida pelo Windows.' 'OK'; return $true }

    $img = $null
    try { $img = (Get-ItemProperty -LiteralPath $chave -Name ProfileImagePath -ErrorAction Stop).ProfileImagePath } catch { }
    $confere = $img -and ((Get-CaminhoNormalizado ([Environment]::ExpandEnvironmentVariables($img))) -ieq (Get-CaminhoNormalizado $Usuario.Perfil))

    if (-not $confere)                              { Write-Log "Chave PRESERVADA: ProfileImagePath ('$img') não corresponde ao perfil tratado." 'AVISO'; return $false }
    if (Test-Path -LiteralPath $Usuario.Perfil)     { Write-Log 'Chave PRESERVADA: a pasta do perfil ainda existe (associação não está órfã).' 'AVISO'; return $false }

    if ($Script:Estado.Simulacao) { Write-Log "[SIMULAÇÃO] Chave órfã seria removida: ProfileList\$($Usuario.SID)" 'SIM'; return $true }
    if (-not (Assert-OperationAllowed -Operacao Registro -Tipo $Usuario.Tipo)) { return $false }

    # Revalidação IMEDIATA (as três condições são relidas no instante do Remove-Item)
    try {
        if (-not (Test-Path -LiteralPath $chave)) { Write-Log 'Chave já não existe (removida entre a verificação e a exclusão).' 'OK'; return $true }
        $imgAgora = (Get-ItemProperty -LiteralPath $chave -Name ProfileImagePath -ErrorAction Stop).ProfileImagePath
        $confereAgora = $imgAgora -and ((Get-CaminhoNormalizado ([Environment]::ExpandEnvironmentVariables($imgAgora))) -ieq (Get-CaminhoNormalizado $Usuario.Perfil))
        if (-not $confereAgora) { Write-Log 'ABORTADO: ProfileImagePath mudou entre a verificação e a exclusão da chave.' 'ERRO'; return $false }
        if (Test-Path -LiteralPath $Usuario.Perfil) { Write-Log 'ABORTADO: a pasta do perfil reapareceu; a chave não está órfã.' 'ERRO'; return $false }
        $padraoChave = [regex]::Escape("ProfileList\$($Usuario.SID)") + '$'
        if ($chave -notmatch $padraoChave) { Write-Log 'ABORTADO: caminho de chave não corresponde exatamente ao SID tratado.' 'ERRO'; return $false }
    } catch { Write-Log ('ABORTADO: revalidação da chave falhou ({0}).' -f (Get-ErroDescricao $_)) 'ERRO'; return $false }

    try {
        Remove-Item -LiteralPath $chave -Recurse -Force -ErrorAction Stop
        Write-Log "Chave órfã removida (SID conferido, ProfileImagePath conferido, pasta ausente): ProfileList\$($Usuario.SID)" 'OK'
        return $true
    } catch { Write-Log ('Falha ao remover a chave órfã: {0}' -f (Get-ErroDescricao $_)) 'ERRO'; return $false }
}

function Remove-UserProfileControlled {
    <#
      Fluxo completo de exclusão de UM perfil. Qualquer dúvida => aborta.
      7.5 — a REGRA do alvo vem do plano (-Decisao, da decisão única) ou, em
      chamada direta, de -Politica (nomes antigos: Manual -> Local180,
      Inativos365 -> Local365, Inativos9MesesAD -> AD9Meses). Durante a execução
      $Script:Estado.PoliticaAtiva = regra, para que autorização, revalidação e
      Assert-OperationAllowed avaliem as travas DELA. Chamar o executor
      diretamente não pula nada: a decisão é REFEITA do zero antes da primeira
      mutação, depois do backup e na revalidação final; regra diferente da
      confirmada => ABORTA ([REPLANEJAR]). O backup é o da REGRA: Local180
      sempre (falha => nenhuma remoção); AD9Meses e Local365 nunca chamam o
      backup, mesmo com chaves legadas ligadas.
    #>
    param($Usuario, [int]$Dias,
          [ValidateSet('Manual', 'Inativos365', 'Inativos9MesesAD', 'Local180', 'AD9Meses', 'Local365')][string]$Politica = 'Manual',
          $Decisao = $null)

    $regra = if ($Decisao -and $Decisao.Regra -and "$($Decisao.Regra)" -ne 'Nenhuma') { ConvertTo-RegraPerfil "$($Decisao.Regra)" } else { ConvertTo-RegraPerfil $Politica }
    $rotRegra = $Script:RotulosRegra[$regra]
    $politicaAnterior = $Script:Estado.PoliticaAtiva
    $Script:Estado.PoliticaAtiva = $regra
    try {
        Write-Titulo ("EXCLUSÃO: {0} ({1}) — regra {2}" -f $Usuario.Nome, $Usuario.Tipo, $rotRegra)

        if ($regra -eq 'AD9Meses' -and "$($Usuario.Tipo)" -ne 'Domínio') {
            Write-Log ('ABORTADO [ESCOPO]: a política AD só remove perfis de conta de domínio (tipo: {0}).' -f $Usuario.Tipo) 'ERRO'
            $Script:Stats.UsuariosAbortados++; return $false
        }

        $rev = Invoke-RevalidacaoImediata -Usuario $Usuario -Dias $Dias -Regra $regra
        if (-not $rev) { $Script:Stats.UsuariosAbortados++; return $false }

        # ---------- processos ----------
        if ($rev.Processos.Count -gt 0) {
            $amostra = ($rev.Processos | Select-Object -First 8 | ForEach-Object { "$($_.Nome)($($_.ProcessId))" }) -join ', '
            Write-Log ("EXCLUSÃO BLOQUEADA: {0} processo(s) do SID {1}: {2}" -f $rev.Processos.Count, $Usuario.SID, $amostra) 'AVISO'
            # 7.5 — só a Local >180 dias (antiga exclusão assistida, com backup) admite o
            # encerramento forçado, e apenas com operador; as regras SEM backup nunca.
            if ($regra -ne 'Local180') { Write-Log 'As regras sem backup (AD >9 meses, Local >365 dias) NUNCA encerram processos. Perfil preservado.' 'SKIP'; $Script:Stats.UsuariosAbortados++; return $false }

            if (-not $Script:Config.ForcarEncerramentoProcessos) { Write-Log 'ForcarEncerramentoProcessos=false — perfil preservado.' 'SKIP'; $Script:Stats.UsuariosAbortados++; return $false }
            if ($Script:Estado.ModoEfetivo -eq 'Corporativo' -or $Silencioso -or $NaoPausar) {
                Write-Log 'Sem operador presente — encerramento forçado proibido. Perfil preservado.' 'SKIP'; $Script:Stats.UsuariosAbortados++; return $false
            }

            Write-Host ''
            Write-Host '  Opção avançada: encerrar à força os processos deste usuário?' -ForegroundColor Red
            if ((Read-Host '  Digite ENCERRAR para confirmar') -cne 'ENCERRAR') {
                Write-Log 'Operador optou por não encerrar processos. Perfil preservado.' 'SKIP'; $Script:Stats.UsuariosAbortados++; return $false
            }
            foreach ($pr in $rev.Processos) {
                if ($Script:Estado.Simulacao) { Write-Log ("[SIMULAÇÃO] Encerraria {0} (PID {1})" -f $pr.Nome, $pr.ProcessId) 'SIM'; continue }
                try { Stop-Process -Id $pr.ProcessId -Force -ErrorAction Stop; Write-Log ("Processo encerrado: {0} (PID {1})" -f $pr.Nome, $pr.ProcessId) 'INFO' }
                catch { Write-Log ("Processo não encerrado: {0} (PID {1}) — {2}" -f $pr.Nome, $pr.ProcessId, (Get-ErroDescricao $_)) 'AVISO' }
            }
            Start-Sleep -Seconds 3

            # Revalidação COMPLETA pós-encerramento: sessões, Loaded, processos por
            # SID, associação administrativa (inclusive aninhada), perfil e caminho.
            Write-Log 'Revalidando integralmente após o encerramento de processos (sessões, Loaded, processos por SID, administradores, perfil)...' 'INFO'
            $rev = Invoke-RevalidacaoImediata -Usuario $Usuario -Dias $Dias -Regra $regra
            if (-not $rev) { $Script:Stats.UsuariosAbortados++; return $false }
            if ($rev.Processos.Count -gt 0) { Write-Log 'ABORTADO: ainda há processos do usuário após o encerramento.' 'AVISO'; $Script:Stats.UsuariosAbortados++; return $false }
        }

        # ---------- backup: decidido pela REGRA (nunca por chave global) ----------
        # Autorização da regra conferida ANTES de copiar: nada é copiado para uma
        # exclusão que não poderia acontecer (defesa em profundidade).
        if (-not (Assert-OperationAllowed -Operacao Perfil -Tipo $rev.Tipo)) { $Script:Stats.UsuariosAbortados++; return $false }
        $houveBackup = ($regra -eq 'Local180')
        if ($houveBackup) {
            # Local >180 dias: backup VERIFICADO obrigatório; qualquer falha => nenhuma remoção
            if (-not (Backup-UserProfile -Usuario $Usuario -Regra $regra)) {
                Write-Log 'ABORTADO [BACKUP]: a Local >180 dias exige backup verificado e ele não foi concluído. Nenhuma remoção; perfil preservado.' 'ERRO'
                $Script:Stats.UsuariosComFalha++; return $false
            }
        } else {
            Write-Log ('Regra {0}: SEM BACKUP (BackupRealizado=false; sem cópia temporária e sem Lixeira).' -f $rotRegra) 'AVISO'
        }

        # 7.2.0 — o backup pode levar minutos. NADA coletado antes dele é reutilizado:
        # sessão, processo, grupo administrativo, idade, AD, identidade e caminho
        # são reconsultados do zero — e a regra efetiva precisa continuar a mesma.
        if ($houveBackup) {
            Write-Log 'Backup concluído — revalidando integralmente antes de qualquer remoção...' 'INFO'
            $rev = Invoke-RevalidacaoImediata -Usuario $Usuario -Dias $Dias -Regra $regra
            if (-not $rev) { Write-Log 'ABORTADO após o backup: o estado da máquina mudou. Perfil preservado.' 'AVISO'; $Script:Stats.UsuariosAbortados++; return $false }
            if ($rev.Processos.Count -gt 0) { Write-Log 'ABORTADO após o backup: surgiram processos do usuário. Perfil preservado.' 'AVISO'; $Script:Stats.UsuariosAbortados++; return $false }
        }

        # Revalidação FINAL, imediatamente antes da primeira operação destrutiva.
        $rev = Invoke-RevalidacaoImediata -Usuario $Usuario -Dias $Dias -Regra $regra
        if (-not $rev) { $Script:Stats.UsuariosAbortados++; return $false }
        if ($rev.Processos.Count -gt 0) { Write-Log 'ABORTADO: processos do usuário na revalidação final.' 'AVISO'; $Script:Stats.UsuariosAbortados++; return $false }

        # ---------- conta local (somente identidades locais) ----------
        # FLUXO OBRIGATÓRIO (7.1.1): para identidade Local, o perfil só pode ser
        # removido DEPOIS de comprovada a remoção da conta. Se a conta permanecer,
        # abortar preserva os dados do usuário, que continuaria conseguindo logar.
        $contaRemovida = $true
        $identidadeCorporativaPreservada = $true

        # 7.4.0 — autorização central com o TIPO revalidado, antes da primeira
        # operação destrutiva de QUALQUER identidade (domínio/Entra inclusive).
        if (-not (Assert-OperationAllowed -Operacao Perfil -Tipo $rev.Tipo)) { $Script:Stats.UsuariosAbortados++; return $false }

        if ($rev.Tipo -eq 'Local') {
            if (-not (Assert-OperationAllowed -Operacao Conta -Tipo 'Local')) { $Script:Stats.UsuariosAbortados++; return $false }

            if ($Script:Estado.Simulacao) {
                Write-Log "[SIMULAÇÃO] Conta local seria removida: $($Usuario.Nome)" 'SIM'
                Write-Log '[SIMULAÇÃO] A confirmação de remoção da conta seria exigida antes de tocar no perfil.' 'SIM'
            } else {
                $contaRemovida = $false
                $metodo = 'Remove-LocalUser'
                try {
                    if (Test-ComandoDisponivel -Nome 'Remove-LocalUser') {
                        Remove-LocalUser -SID $Usuario.SID -ErrorAction Stop
                    } else {
                        $metodo = 'net user /delete'
                        $nomeConta = if ($rev.ContasLocais.Contains($Usuario.SID)) { $rev.ContasLocais[$Usuario.SID].Nome } else { $Usuario.Nome }
                        $r = Invoke-NativeCommand -Arquivo 'net.exe' -Argumentos @('user', $nomeConta, '/delete')
                        if (-not $r.Sucesso) { throw "net user retornou $($r.Codigo): $($r.Saida)" }
                    }
                    Write-Log ("Comando de remoção da conta executado ({0})." -f $metodo) 'INFO'
                } catch {
                    Write-Log ('Falha ao remover a conta local ({0}): {1}' -f $metodo, (Get-ErroDescricao $_)) 'ERRO'
                }

                # CONFIRMAÇÃO INDEPENDENTE: não basta o comando não ter lançado erro.
                try {
                    $aindaExiste = Get-CimInstance -ClassName Win32_UserAccount -Filter "LocalAccount=True AND SID='$($Usuario.SID)'" -ErrorAction Stop
                    $contaRemovida = ($null -eq $aindaExiste)
                } catch {
                    Write-Log ('Não foi possível confirmar a remoção da conta ({0}).' -f (Get-ErroDescricao $_)) 'ERRO'
                    $contaRemovida = $false
                }

                if (-not $contaRemovida) {
                    Write-Log 'ABORTADO: conta local não foi removida. Perfil preservado para impedir perda de dados.' 'ERRO'
                    Write-Log ("Nada foi alterado no perfil {0}: pasta, ProfileList e arquivos permanecem intactos." -f $Usuario.Perfil) 'AVISO'
                    $Script:Stats.UsuariosComFalha++
                    return $false
                }
                Write-Log "Conta local removida e confirmada ausente: $($Usuario.Nome)" 'OK'
            }
        } elseif ($rev.Tipo -eq 'Órfão local') {
            # Ramo próprio: não existe conta a remover; o alvo é somente o resíduo.
            Write-Log 'Perfil ÓRFÃO LOCAL: não há conta correspondente no SAM. Nenhuma remoção de conta será tentada.' 'INFO'
            Write-Log 'Serão tratados apenas a pasta do perfil e a associação ProfileList residual.' 'INFO'
        } else {
            Write-Log ("Identidade {0}: a identidade corporativa permanece INTACTA — nenhuma operação é enviada ao Active Directory ou ao Microsoft Entra ID." -f $rev.Tipo) 'INFO'
            Write-Log 'Somente o perfil local desta máquina será removido.' 'INFO'
        }

        # ---------- perfil pelo mecanismo suportado ----------
        # Após a remoção da conta, Win32_UserProfile e o caminho são consultados de
        # novo: a conta sair pode alterar o estado do provedor de perfis.
        if (-not $Script:Estado.Simulacao) {
            $perfilAgora = $null
            try { $perfilAgora = Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$($Usuario.SID)'" -ErrorAction Stop } catch { }
            if (-not $perfilAgora) {
                Write-Log 'O perfil já não consta em Win32_UserProfile após a remoção da conta.' 'INFO'
            } else {
                $rev.Perfil = $perfilAgora
                if ((Get-CaminhoNormalizado $perfilAgora.LocalPath) -ine (Get-CaminhoNormalizado $Usuario.Perfil)) {
                    Write-Log 'ABORTADO: o caminho do perfil mudou após a remoção da conta.' 'ERRO'
                    $Script:Stats.UsuariosComFalha++; return $false
                }
            }
            if ((Test-Path -LiteralPath $Usuario.Perfil) -and
                -not (Assert-NoUnsafeReparsePointChain -Caminho $Usuario.Perfil -Ancora $Script:RaizPerfis -Rotulo 'Perfil' -ConfirmarResolucao)) {
                Write-Log 'ABORTADO: cadeia de caminho do perfil deixou de ser segura. Pasta preservada.' 'ERRO'
                $Script:Stats.UsuariosComFalha++; return $false
            }
        }

        $perfilRemovido = $false
        if ($Script:Estado.Simulacao) {
            Write-Log "[SIMULAÇÃO] Perfil seria removido via Win32_UserProfile: $($Usuario.Perfil)" 'SIM'
            $perfilRemovido = $true
        } else {
            try {
                Remove-CimInstance -InputObject $rev.Perfil -ErrorAction Stop
                $perfilRemovido = $true
                Write-Log 'Perfil removido via Win32_UserProfile (mecanismo oficial).' 'OK'
            } catch { Write-Log ('Mecanismo oficial falhou: {0}' -f (Get-ErroDescricao $_)) 'AVISO' }

            if (-not $perfilRemovido -and (Test-Path -LiteralPath $Usuario.Perfil)) {
                Write-Log 'Acionando fallback controlado de remoção de perfil...' 'AVISO'
                # O vínculo SID->caminho foi validado na revalidação que antecedeu a
                # remoção oficial; se esta apagou só a chave, o resto é resíduo.
                $fb = Remove-UserProfileFallbackSafely -CaminhoPerfil $Usuario.Perfil -SidEsperado $Usuario.SID -VinculoPreValidado -Tipo $rev.Tipo
                $Script:Stats.ArquivosRemovidos += $fb.Removidos
                $Script:Stats.ArquivosIgnorados += $fb.Ignorados
                $Script:Stats.EspacoLiberado    += $fb.Bytes
                $perfilRemovido = $fb.Completo
                if (-not $perfilRemovido) { Write-Log 'Fallback não conseguiu remover toda a árvore do perfil.' 'AVISO' }
            }
        }

        # ---------- registro ----------
        Remove-OrphanProfileRegistry -Usuario $Usuario | Out-Null

        # ---------- verificação final ----------
        if ($Script:Estado.Simulacao) {
            Write-Log '[SIMULAÇÃO] Nada foi alterado; verificação final dispensada.' 'SIM'
            $Script:Stats.UsuariosExcluidos++
            return $true
        }

        $vPastaAusente  = -not (Test-Path -LiteralPath $Usuario.Perfil)
        $vChaveAusente  = -not (Test-Path -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$($Usuario.SID)")
        $vPerfilAusente = $true
        try { $vPerfilAusente = -not (Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$($Usuario.SID)'" -ErrorAction Stop) } catch { $vPerfilAusente = $false }

        if ($rev.Tipo -eq 'Local') {
            $vConta = $true
            try { $vConta = -not (Get-CimInstance -ClassName Win32_UserAccount -Filter "LocalAccount=True AND SID='$($Usuario.SID)'" -ErrorAction Stop) } catch { $vConta = $false }
            $ok = $vConta -and $vPerfilAusente -and $vPastaAusente -and $vChaveAusente
            Write-Log ('Verificação final (conta local) — conta ausente: {0} | perfil ausente: {1} | pasta ausente: {2} | ProfileList ausente: {3}' -f `
                $vConta, $vPerfilAusente, $vPastaAusente, $vChaveAusente) $(if ($ok) { 'OK' } else { 'AVISO' })
        } else {
            $ok = $identidadeCorporativaPreservada -and $vPerfilAusente -and $vPastaAusente -and $vChaveAusente
            Write-Log ('Verificação final ({0}) — identidade corporativa preservada: {1} | perfil local ausente: {2} | pasta ausente: {3} | ProfileList local ausente: {4}' -f `
                $rev.Tipo, $identidadeCorporativaPreservada, $vPerfilAusente, $vPastaAusente, $vChaveAusente) $(if ($ok) { 'OK' } else { 'AVISO' })
        }

        if ($ok) { $Script:Stats.UsuariosExcluidos++; return $true }
        Write-Log 'Resultado: SUCESSO PARCIAL/FALHA — alguma condição de verificação não foi satisfeita.' 'AVISO'
        $Script:Stats.UsuariosComFalha++
        return $false
    } finally {
        $Script:Estado.PoliticaAtiva = $politicaAnterior
    }
}

$Script:DiasPoliticaInativos = 365   # decisão confirmada pelo solicitante; não configurável

function Remove-ContaLocalSemPerfil {
    <#
      Conta local COMUM sem perfil em disco. 7.5 — só pela regra Local >365
      dias, com LastLogon do SAM comprovadamente anterior ao corte e
      PermitirRemoverContaLocal=true; nenhum backup (não há perfil) e nenhuma
      pasta fictícia. Revalida TUDO e refaz a decisão única imediatamente
      antes; confirma a ausência por SID depois. Sem LastLogon => nunca.
    #>
    param($Conta, $Decisao = $null)
    $anterior = $Script:Estado.PoliticaAtiva
    $Script:Estado.PoliticaAtiva = 'Local365'
    try {
        Write-Titulo ("EXCLUSÃO DE CONTA SEM PERFIL: {0}" -f $Conta.Nome)
        if (-not (Assert-OperationAllowed -Operacao Conta -Tipo 'Local')) { $Script:Stats.UsuariosAbortados++; return $false }

        # revalidação fresca
        $admins = Get-SidsAdministradores
        $inv = Update-SessoesAmbiente
        if (-not $inv.Completo) {
            Write-Log 'ABORTADO [SESSAO_INDET]: inventário de sessões incompleto — ausência de sessão não comprovada.' 'AVISO'; $Script:Stats.UsuariosAbortados++; return $false
        }
        $perfilAgora = $null
        try { $perfilAgora = Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$($Conta.SID)'" -ErrorAction Stop } catch { Write-Log 'ABORTADO: não foi possível confirmar a ausência de perfil.' 'ERRO'; $Script:Stats.UsuariosAbortados++; return $false }
        if ($perfilAgora) { Write-Log 'ABORTADO: a conta passou a ter perfil — tratada pelo fluxo de perfil.' 'AVISO'; $Script:Stats.UsuariosAbortados++; return $false }
        $mapa = Get-ContasLocaisMap
        # mapa INCOMPLETO nunca prova que a conta "já não existe"
        if ($Script:ContasLocaisCompleto -ne $true) {
            Write-Log 'ABORTADO: inventário de contas locais incompleto — existência/LastLogon não verificáveis.' 'ERRO'; $Script:Stats.UsuariosAbortados++; return $false
        }
        if (-not $mapa.ContainsKey($Conta.SID)) {
            $ausente = Test-ContaLocalAusentePorSid -Sid $Conta.SID
            if ($ausente -eq $true) { Write-Log 'A conta já não existe (ausência confirmada por SID).' 'INFO'; return $true }
            Write-Log 'ABORTADO: a conta sumiu do inventário mas a ausência não foi confirmada por SID.' 'ERRO'; $Script:Stats.UsuariosAbortados++; return $false
        }
        # evidência temporal vigente (revalidada se expirou)
        if (-not (Test-ReferenciaTemporalVigente)) {
            $null = Test-ReferenciaTemporal -Perfis @()
            if (-not (Test-ReferenciaTemporalVigente)) {
                Write-Log ('ABORTADO [RELOGIO]: {0}' -f $Script:Estado.MotivoReferenciaTemporal) 'ERRO'; $Script:Stats.UsuariosAbortados++; return $false
            }
        }
        $ref = Get-ReferenciaTemporalDecisao
        $ev = Get-EvidenciaContaSemPerfil -Sid $Conta.SID -Conta $mapa[$Conta.SID] -Admins $admins -Dependencias (Get-DependenciasDeContas) -Referencia $ref
        $dec = Get-DecisaoPoliticaPerfil -Evidencia $ev -Referencia $ref -Permissoes (Get-PermissoesPoliticas -Tipo 'Local' -SemPerfil $true) -Escopo 'Local365'
        if ($dec.Regra -ne 'Local365' -or $dec.Estado -ne 'Autorizado') {
            Write-Log ('ABORTADO na revalidação ({0}): {1}' -f $(if ($dec.Regra -ne 'Local365') { 'regra Local >365 dias não se sustenta' } else { $dec.Estado }), (@($dec.Motivos) -join ' / ')) 'AVISO'
            $Script:Stats.UsuariosAbortados++; return $false
        }

        if ($Script:Estado.Simulacao) { Write-Log ("[SIMULAÇÃO] Conta local sem perfil seria removida: {0} (BackupRealizado=false)" -f $Conta.Nome) 'SIM'; $Script:Stats.UsuariosExcluidos++; return $true }
        try {
            if (Test-ComandoDisponivel -Nome 'Remove-LocalUser') { Remove-LocalUser -SID $Conta.SID -ErrorAction Stop }
            else { $r = Invoke-NativeCommand -Arquivo 'net.exe' -Argumentos @('user', $Conta.Nome, '/delete'); if (-not $r.Sucesso) { throw "net user retornou $($r.Codigo)" } }
        } catch { Write-Log ('Falha ao remover a conta: {0}' -f (Get-ErroDescricao $_)) 'ERRO' }
        $ausente = Test-ContaLocalAusentePorSid -Sid $Conta.SID
        if ($ausente -eq $true) { Write-Log ("Conta removida e confirmada ausente: {0} (BackupRealizado=false, regra Local >365 dias)" -f $Conta.Nome) 'OK'; $Script:Stats.UsuariosExcluidos++; return $true }
        Write-Log 'Conta NÃO confirmada como removida.' 'ERRO'; $Script:Stats.UsuariosComFalha++; return $false
    } finally { $Script:Estado.PoliticaAtiva = $anterior }
}

$Script:CodigosAutorizacao = @('DESTRUTIVO', 'TRAVA', 'DOMINIO', 'ENTRA', 'BACKUP')   # rc8 — BACKUP: exclusão assistida sem backup

function Get-MotivosContaSemPerfil {
    <#
      Motivos de uma conta local COMUM sem perfil (vazio = autorizada).
      7.5 — compõe a decisão única no escopo Local >365 dias: autorização da
      regra (inclui PermitirRemoverContaLocal), proteções não temporais e o
      motivo temporal (LastLogon do SAM; sem ele, [SEM_FONTE]).
    #>
    param([string]$Sid, $Conta, $Admins, $Dependencias)
    $m = @()
    $m += @((Get-DecisaoAutorizacaoExclusao -Politica 'Local365' -Tipo 'Local' -SemPerfil).Motivos)
    $ref = Get-ReferenciaTemporalDecisao
    $ev = Get-EvidenciaContaSemPerfil -Sid $Sid -Conta $Conta -Admins $Admins -Dependencias $Dependencias -Referencia $ref
    $m += @($ev.Protecoes)
    $d = Get-DecisaoPoliticaPerfil -Evidencia ([pscustomobject]@{ Tipo = 'Local'; SemPerfil = $true; Local = $ev.Local; AD = $null; Protecoes = @() }) -Referencia $ref -Escopo 'Local365'
    $m += @(Get-MotivosTemporaisRegra -Decisao $d -Regra 'Local365')
    return @($m | Select-Object -Unique)
}

function Confirm-PoliticaInativos365 {
    <# 7.5 — compatibilidade: confirmação única do plano ("EXCLUIR <n>"), a mesma de todas as regras. #>
    param([object[]]$Perfis = @(), [object[]]$Contas = @())
    return (Confirm-UserDeletion -Selecionados (@($Perfis) + @($Contas)))
}

function Invoke-PoliticaInativos365 {
    <#
      7.5 — atalho LEGADO da regra Local >365 dias (tarefa ExcluirInativos365 e
      levantamentos antigos), pelo FLUXO ÚNICO. SEM backup (regra), inclui
      contas locais comuns sem perfil só com LastLogon confiável e
      PermitirRemoverContaLocal. Autorização: PermitirPoliticaLocal365 (a
      chave ExcluirInativos365SemBackup é legada e não autoriza nada).
      -SomenteLevantamento / Auditoria: só avalia (sem consulta AD).
    #>
    param([string]$Origem = 'Menu', [switch]$SomenteLevantamento)
    $so = $SomenteLevantamento -or ($Script:Estado.ModoEfetivo -eq 'Auditoria')
    Invoke-PoliticasPerfis -Escopo 'Local365' -Acao $(if ($so) { 'Avaliar' } else { 'Remover' }) -Origem $Origem -ConsultarAD:(-not $so) -NomeModulo 'Perfis inativos 365'
}

function Invoke-GestaoUsuarios {
    <#
      7.5 — atalho LEGADO da exclusão assistida, agora pelo FLUXO ÚNICO
      (Invoke-PoliticasPerfis):
        -SomenteAuditoria : avaliação de TODAS as regras, sem consulta ao AD e
                            sem remover (auditoria, interface doméstica,
                            tarefa AuditoriaUsuarios);
        sem o switch      : exclusão no escopo Local >180 dias (backup
                            verificado obrigatório), com consulta AD somente
                            leitura (privilégio e precedência da AD >9 meses).
      Interface doméstica, sessão sem elevação: só avaliação.
    #>
    param([switch]$SomenteAuditoria)
    if ($SomenteAuditoria -or $Interface -eq 'Domestico' -or -not $Script:Ambiente.Administrador) {
        if (-not $SomenteAuditoria) {
            Write-Log $(if ($Interface -eq 'Domestico') { 'Interface doméstica não executa exclusão de perfis — só a avaliação.' } else { 'Exclusão de perfis exige elevação — exibindo apenas a avaliação.' }) 'AVISO'
        }
        Invoke-PoliticasPerfis -Escopo 'Todas' -Acao 'Avaliar' -Origem 'Menu' -NomeModulo 'Perfis de usuário'
        if (-not $SomenteAuditoria) { Set-StatusModulo 'Perfis de usuário' $(if ($Interface -eq 'Domestico') { 'BLOQUEADO' } else { 'IGNORADO' }) -Realizado $false }
        return
    }
    Invoke-PoliticasPerfis -Escopo 'Local180' -Acao 'Remover' -Origem 'Menu' -ConsultarAD -NomeModulo 'Perfis de usuário'
}
