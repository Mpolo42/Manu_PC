# Manutenção Windows Unificada — módulo ManutencaoWindows
# 10-Selecao-Usuarios
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.
# 7.9.1 — era 10-Selecao-Backup-Exclusao; dividido por responsabilidade: aqui a
# TABELA e a SELEÇÃO MANUAL de usuários; backup em 10d-Backup-Perfil, executor em
# 10e-Executor-Exclusao e atalhos legados em 10f-Atalhos-Perfis (definições só
# MOVIDAS: texto idêntico ao da 7.9.0).

# =============================================================================
#  SEÇÃO 10 — SELEÇÃO, BACKUP E EXCLUSÃO (fail-closed)
# =============================================================================

<#
Corta o texto em -Max caracteres, terminando com "..." quando precisa cortar; texto vazio vira "".
#>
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
            $i | Add-Member -Force -NotePropertyMembers @{ Estado = $(if ($i.Elegivel) { 'Autorizado' } else { 'Bloqueado' }); Caminho = $i.Perfil; Regra = 'Local180'; Backup = 'Nenhum'; EstadoAD = 'NaoConsultado'; Explicacao = 'levantamento anterior à 7.5'; Acao = 'nenhuma' }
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
      7.10.1 (M1) — só dígitos ASCII ([0-9]): "\d" do .NET aceita QUALQUER dígito
      Unicode ("３" de largura total, "٣" árabe-índico) e o [long] lançava.
    #>
    param([string]$Texto, [long]$Min, [long]$Max)
    $t = "$Texto".Trim()
    if ($t -notmatch '^[0-9]{1,18}$') { return $null }
    $n = [long]$t
    if ($n -lt $Min -or $n -gt $Max) { return $null }
    return [int]$n
}

function ConvertFrom-TextoSelecao {
    <#
      PURA (7.10, F4): parser ÚNICO da seleção por números — "3", "1,4", "2-6",
      "1,3-5" (vírgula, ";" ou espaço separam; espaços em volta do "-" são
      aceitos). Usado pela seleção manual (Expand-Selecao), pelo seletor sem
      backup (Expand-ComandoSelecao) e pelos números digitados no seletor.
      Nunca lança e nunca trabalha mais que o universo selecionável:
        - mais de -MaxCaracteres (256) ou de -MaxPartes (64) => recusado;
        - número: só dígitos ASCII [0-9] (7.10.1, M1: "\d" aceitava dígitos
          Unicode como "３" e o [long] lançava; agora é "não é número nem
          faixa"), até 18 (mais que isso = maior que qualquer lista); nenhuma
          conversão para Int32 antes de conferir o limite;
        - faixa INTERSECTADA com 1..Max ANTES de expandir: o laço vai de
          max(1,a) a min(b,Max) — "1-100000000000" com Max 10 percorre 10;
          faixa inteira fora => aviso, nada marcado; recortada => aviso;
        - faixa invertida ("5-2"): -AceitarInvertida lê "2-5"; senão é recusada;
        - parte inválida: -TudoOuNada anula a entrada inteira (mensagem); senão
          a parte é ignorada (aviso);
        - repetidos uma vez só, na ordem da primeira ocorrência.
      Devolve {Numeros, Valido, Mensagem, Avisos}.
    #>
    param([string]$Texto, [int]$Max, [switch]$AceitarInvertida, [switch]$TudoOuNada, [int]$MaxCaracteres = 256, [int]$MaxPartes = 64)
    $avisos = New-Object System.Collections.ArrayList
    $out = New-Object System.Collections.ArrayList
    $vistos = @{}
    $curto = { param([string]$S) if ($S.Length -gt 14) { $S.Substring(0, 14) + '…' } else { $S } }
    # -N: a lista devolvida (inválido com -TudoOuNada => vazia, sem limpar nada)
    $fim = { param([bool]$V, [string]$M, [object[]]$N = @($out)) [pscustomobject][ordered]@{ Numeros = @($N); Valido = $V; Mensagem = $M; Avisos = @($avisos) } }
    $t = "$Texto".Trim()
    if (-not $t) { return (& $fim $false 'nada digitado') }
    if ($t.Length -gt $MaxCaracteres) { return (& $fim $false ('entrada longa demais ({0} caracteres; o máximo é {1})' -f $t.Length, $MaxCaracteres)) }
    if ($Max -lt 1) { return (& $fim $false 'a lista está vazia') }
    $t = $t -replace '\s*-\s*', '-'
    $partes = @($t -split '[,;\s]+' | Where-Object { $_ })
    if ($partes.Count -gt $MaxPartes) { return (& $fim $false ('partes demais ({0}; o máximo é {1})' -f $partes.Count, $MaxPartes)) }
    # número sem conversão perigosa: até 18 dígitos cabe em [long]; acima disso é "maior que qualquer lista"
    $num = { param([string]$S) if ($S -match '^[0-9]{1,18}$') { [long]$S } else { [long]::MaxValue } }
    foreach ($p in $partes) {
        if ($p -match '^([0-9]+)-([0-9]+)$') {
            $a = & $num $Matches[1]; $b = & $num $Matches[2]
            if ($a -gt $b) {
                if (-not $AceitarInvertida) {
                    [void]$avisos.Add(("faixa invertida '{0}' recusada" -f (& $curto $p)))
                    if ($TudoOuNada) { return (& $fim $false ("faixa invertida: '{0}'" -f (& $curto $p)) @()) }
                    continue
                }
                $x = $a; $a = $b; $b = $x
            }
            $ini = [Math]::Max([long]1, $a); $ult = [Math]::Min([long]$Max, $b)
            if ($ini -gt $ult) { [void]$avisos.Add(("faixa '{0}' fora da lista (1–{1})" -f (& $curto $p), $Max)); continue }
            if ($a -lt 1 -or $b -gt $Max) { [void]$avisos.Add(("faixa '{0}' recortada para {1}-{2}" -f (& $curto $p), $ini, $ult)) }
            for ($k = [int]$ini; $k -le [int]$ult; $k++) { if (-not $vistos.ContainsKey($k)) { $vistos[$k] = $true; [void]$out.Add($k) } }
        } elseif ($p -match '^[0-9]+$') {
            $n = & $num $p
            if ($n -lt 1 -or $n -gt $Max) { [void]$avisos.Add(("'{0}' fora da lista (1–{1})" -f (& $curto $p), $Max)); continue }
            $k = [int]$n
            if (-not $vistos.ContainsKey($k)) { $vistos[$k] = $true; [void]$out.Add($k) }
        } else {
            [void]$avisos.Add(("'{0}' não é número nem faixa" -f (& $curto $p)))
            if ($TudoOuNada) { return (& $fim $false ("entrada inválida: '{0}' não é número nem faixa" -f (& $curto $p)) @()) }
        }
    }
    if ($out.Count -eq 0) { return (& $fim $false $(if ($avisos.Count) { $avisos[0] } else { 'nenhum número válido' })) }
    return (& $fim $true '')
}

function Expand-Selecao {
    <#
      rc5 — entrada do operador nunca lança nem gera listas gigantes: número
      fora da faixa é descartado e o intervalo é RECORTADO a [1, Max] antes de
      ser expandido (antes "1-2000000000" montava 2 bilhões de itens).
      7.10 (F4) — invólucro do parser ÚNICO (ConvertFrom-TextoSelecao), com o
      contrato da rc5: faixa invertida recusada, parte inválida ignorada.
    #>
    param([string]$Texto, [int]$Max)
    return @((ConvertFrom-TextoSelecao -Texto $Texto -Max $Max).Numeros)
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
        if (-not $Silencioso) { try { Clear-Host } catch { <# host sem console (saída redirecionada): limpar a tela é só cosmético #> } }
        Write-LinhasTela -Linhas $pags[$pagina]
        Write-LinhasTela -Linhas $rodape
        $op = Read-OpcaoOperador '  Opção'
        # 7.11 — fim da entrada (EOF) cancela, como X (antes a tela se repetia sem fim)
        if ($null -eq $op) { Write-Log 'Seleção de alvos: fim da entrada do operador (EOF) — cancelada.' 'AVISO'; $Script:Estado.Cancelado = $true; return $null }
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
      as duas), o backup da regra (7.3.4: SEM BACKUP em todas) e os totais.
      Simulação: mostra o plano e segue sem alterar nada. Sem operador
      presente: recusa.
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
    Add-LinhasPlanoExclusao -Destino $l -Itens $sel -Largura $dim.Largura -Simulacao ([bool]$Script:Estado.Simulacao)
    if (-not $Silencioso) { try { Clear-Host } catch { <# host sem console (saída redirecionada): limpar a tela é só cosmético #> } }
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
