#Requires -Version 5.1
<#
.SYNOPSIS
    7.7 — verificações da tela SOBRE OBJETOS (sem captura de tela, sem juntar texto).

.DESCRIPTION
    A tela é um objeto: Format-TelaPrincipal (e Add-Linhas*) devolvem linhas que são
    listas de SEGMENTOS {T = texto, C = cor}, mais Layout, Nivel, Largura, LarguraReal,
    Altura, Excede e Paginas. As suítes afirmam sobre esses objetos: o segmento X existe
    (com a cor Y) em tal linha, a largura de cada linha (soma dos segmentos) cabe na
    janela, a ordem dos segmentos, o número de linhas — e sobre o MODELO (Get-Modelo*).
    Nenhuma função daqui junta os segmentos de uma linha (ou da tela) num texto único:
    Tests\Invoke-TestesRevisao770.ps1 confere pelo parser que nenhuma suíte do gate
    achata a tela (Get-TextoLinhaTela, -join sobre .T) nem junta a saída do console.
    Mensagens que a ferramenta escreve direto no console (Write-Host) são verificadas
    como REGISTROS (Get-RegistrosConsole: um objeto por Write-Host, com texto e cor).
#>

function Get-SegmentosLinha {
    <# Segmentos (objetos {T, C}) de uma linha renderizada, sem nulos. #>
    param($Linha)
    return @(@($Linha) | Where-Object { $null -ne $_ })
}

function Get-LarguraSegmentoObj {
    <# Largura de exibição de UM segmento: a mesma medida do renderizador (Get-LarguraExibicao), se carregada. #>
    param($Segmento)
    $t = [string]$Segmento.T
    if (Get-Command -Name Get-LarguraExibicao -CommandType Function -ErrorAction SilentlyContinue) { return [int](Get-LarguraExibicao $t) }
    return $t.Length
}

function Get-LarguraLinhaObj {
    <# Largura da linha = soma da largura de cada segmento (medida sobre os objetos, segmento a segmento). #>
    param($Linha)
    $n = 0
    foreach ($s in (Get-SegmentosLinha $Linha)) { $n += (Get-LarguraSegmentoObj $s) }
    return $n
}

function Get-TextosSegmentos {
    <# Texto de CADA segmento da linha, exato (com espaços), como lista — para comparar a linha segmento a segmento. #>
    param($Linha)
    return @(Get-SegmentosLinha $Linha | ForEach-Object { [string]$_.T })
}

function Test-MargemLinha {
    <# Antes do primeiro segmento útil há exatamente -Margem espaços (soma dos segmentos de espaço + espaços iniciais). #>
    param($Linha, [int]$Margem = 1)
    $n = 0
    foreach ($s in (Get-SegmentosLinha $Linha)) { $x = [string]$s.T; if ($x.Trim()) { return (($n + ($x.Length - $x.TrimStart().Length)) -eq $Margem) }; $n += $x.Length }
    return $false
}

function Get-SegmentosUteis {
    <# Segmentos com conteúdo (os de puro espaço — margem, preenchimento, alinhamento — ficam de fora). #>
    param($Linha)
    return @(Get-SegmentosLinha $Linha | Where-Object { ([string]$_.T).Trim() })
}

function Find-SegmentoTela {
    <#
      Segmentos que atendem ao critério, como objetos {Linha (índice), Posicao, T, C}.
      -Texto: igualdade exata do texto do segmento (sem espaços nas pontas); -Padrao: regex
      sobre o texto de UM segmento; -Cor: cor exata. Sem critério de texto: todos.
    #>
    param($Linhas, [string]$Texto, [string]$Padrao, [string]$Cor)
    $res = New-Object System.Collections.ArrayList
    $ls = @($Linhas)
    for ($i = 0; $i -lt $ls.Count; $i++) {
        $segs = @(Get-SegmentosLinha $ls[$i])
        for ($k = 0; $k -lt $segs.Count; $k++) {
            $t = [string]$segs[$k].T
            if ($PSBoundParameters.ContainsKey('Texto') -and $t.Trim() -cne $Texto) { continue }
            if ($Padrao -and $t -cnotmatch $Padrao) { continue }
            if ($Cor -and "$($segs[$k].C)" -ne $Cor) { continue }
            $col = 0; for ($j = 0; $j -lt $k; $j++) { $col += (Get-LarguraSegmentoObj $segs[$j]) }
            $col += ($t.Length - $t.TrimStart().Length)   # coluna do 1º caractere visível do segmento
            [void]$res.Add([pscustomobject]@{ Linha = $i; Posicao = $k; Coluna = $col; T = $t; C = "$($segs[$k].C)" })
        }
    }
    return @($res)
}

function Get-IndiceLinhaTela {
    <# Índice da primeira linha que tem um segmento com o texto exato (ou o padrão); -1 se nenhuma. #>
    param($Linhas, [string]$Texto, [string]$Padrao, [int]$Desde = 0)
    $p = @{ Linhas = $Linhas }; if ($PSBoundParameters.ContainsKey('Texto')) { $p.Texto = $Texto }; if ($Padrao) { $p.Padrao = $Padrao }
    $a = @(Find-SegmentoTela @p | Where-Object { $_.Linha -ge $Desde } | Select-Object -First 1)
    if ($a.Count) { return $a[0].Linha }
    return -1
}

function Test-SequenciaIgual {
    <# Duas listas com os MESMOS elementos, na mesma ordem (comparação elemento a elemento, sensível a maiúsculas). #>
    param([object[]]$Real = @(), [object[]]$Esperado = @())
    $r = @($Real); $e = @($Esperado)
    if ($r.Count -ne $e.Count) { return $false }
    for ($i = 0; $i -lt $r.Count; $i++) { if ("$($r[$i])" -cne "$($e[$i])") { return $false } }
    return $true
}

function Get-TextosSegmentosUteis {
    <# Texto de cada segmento útil da linha, como LISTA (um elemento por segmento; nada é juntado). #>
    param($Linha)
    return @(Get-SegmentosUteis $Linha | ForEach-Object { ([string]$_.T).Trim() })
}

function Get-EspacoEntre {
    <# Espaços entre o fim visível do segmento útil -A e o início visível do PRÓXIMO segmento útil -B na mesma linha; -1 se não forem vizinhos assim. #>
    param($Linha, [string]$A, [string]$B)
    $uteis = @(Get-SegmentosUteis $Linha); $segs = @(Get-SegmentosLinha $Linha)
    for ($u = 0; $u -lt $uteis.Count - 1; $u++) {
        if (([string]$uteis[$u].T).Trim() -ceq $A -and ([string]$uteis[$u + 1].T).Trim() -ceq $B) {
            $iA = [Array]::IndexOf($segs, $uteis[$u]); $iB = [Array]::IndexOf($segs, $uteis[$u + 1])
            $n = ([string]$segs[$iA].T).Length - ([string]$segs[$iA].T).TrimEnd().Length
            for ($k = $iA + 1; $k -lt $iB; $k++) { $n += ([string]$segs[$k].T).Length }
            return ($n + ([string]$segs[$iB].T).Length - ([string]$segs[$iB].T).TrimStart().Length)
        }
    }
    return -1
}

function Get-OpcoesMenuTela {
    <#
      Opções do menu na tela, pela ESTRUTURA dos segmentos: número (só dígitos) seguido de um
      segmento de exatamente dois espaços e de um rótulo. Devolve {Numero, Rotulo, Linha, Coluna, CorNumero, CorRotulo}.
      7.3.1 — também o estilo do painel de referência: número ENTRE COLCHETES ("[ 1]", "[14]") seguido
      de um segmento de exatamente UM espaço e do rótulo (a coluna é a do "[").
    #>
    param($Linhas)
    $res = New-Object System.Collections.ArrayList
    $ls = @($Linhas)
    for ($i = 0; $i -lt $ls.Count; $i++) {
        $segs = @(Get-SegmentosLinha $ls[$i]); $col = 0
        for ($k = 0; $k -lt $segs.Count; $k++) {
            $t = [string]$segs[$k].T
            $num = $null
            if ($k + 2 -lt $segs.Count -and $t.Trim() -match '^\d{1,2}$' -and [string]$segs[$k + 1].T -ceq '  ') { $num = $t.Trim() }
            elseif ($k + 2 -lt $segs.Count -and $t.Trim() -match '^\[ ?(\d{1,2})\]$' -and [string]$segs[$k + 1].T -ceq ' ') { $num = $Matches[1] }
            if ($null -ne $num -and ([string]$segs[$k + 2].T).Trim()) {
                [void]$res.Add([pscustomobject]@{ Numero = [int]$num; Rotulo = ([string]$segs[$k + 2].T).Trim(); Linha = $i; Coluna = $col + ($t.Length - $t.TrimStart().Length); CorNumero = "$($segs[$k].C)"; CorRotulo = "$($segs[$k + 2].C)" })
            }
            $col += (Get-LarguraSegmentoObj $segs[$k])
        }
    }
    return @($res)
}

function Get-PalavrasCampo {
    <#
      Valor de um CAMPO da tela como LISTA DE PALAVRAS (nada é juntado num texto): localiza o
      segmento útil cujo texto é exatamente -Rotulo (em qualquer posição da linha); o valor são os
      segmentos úteis seguintes até o separador "|" ou o próximo rótulo (texto terminado em ":");
      se o rótulo abre a linha, linhas seguintes cujo 1º segmento útil começa na coluna do valor
      (ou depois) são continuações (texto quebrado). Cada segmento contribui com as suas palavras.
      Primeira ocorrência do rótulo; $null se não houver.
    #>
    param($Linhas, [Parameter(Mandatory = $true)][string]$Rotulo)
    $ls = @($Linhas)
    for ($i = 0; $i -lt $ls.Count; $i++) {
        $segs = @(Get-SegmentosLinha $ls[$i]); $col = 0; $iRot = -1; $colsAntes = @()
        for ($k = 0; $k -lt $segs.Count; $k++) { $colsAntes += $col; if ($iRot -lt 0 -and ([string]$segs[$k].T).Trim() -ceq $Rotulo) { $iRot = $k }; $col += (Get-LarguraSegmentoObj $segs[$k]) }
        if ($iRot -lt 0) { continue }
        $pal = New-Object System.Collections.ArrayList; $colValor = -1
        for ($k = $iRot + 1; $k -lt $segs.Count; $k++) {
            $x = ([string]$segs[$k].T).Trim()
            if (-not $x) { continue }
            if ($x -ceq '|' -or ($k -gt $iRot + 1 -and $x.EndsWith(':'))) { break }
            if ($colValor -lt 0) { $colValor = $colsAntes[$k] + (([string]$segs[$k].T).Length - ([string]$segs[$k].T).TrimStart().Length) }
            foreach ($w in ($x -split '\s+')) { if ($w) { [void]$pal.Add($w) } }
        }
        $abre = (@(Get-SegmentosUteis $ls[$i])[0] -eq $segs[$iRot])
        # rótulo sozinho na linha (janela estreita): o valor vem nas linhas seguintes, recuadas além do rótulo
        if ($abre -and $colValor -lt 0) { $tr = [string]$segs[$iRot].T; $colValor = $colsAntes[$iRot] + ($tr.Length - $tr.TrimStart().Length) + 1 }
        if ($abre -and $colValor -ge 0) {
            for ($j = $i + 1; $j -lt $ls.Count; $j++) {
                $u = @(Find-SegmentoTela -Linhas @(, $ls[$j]) | Where-Object { ([string]$_.T).Trim() })
                if ($u.Count -eq 0 -or $u[0].Coluna -lt $colValor) { break }
                foreach ($s in $u) { foreach ($w in (([string]$s.T).Trim() -split '\s+')) { if ($w) { [void]$pal.Add($w) } } }
            }
        }
        return @($pal)
    }
    return $null
}

function Test-CampoTela {
    <# O valor do campo -Rotulo COMEÇA pelas palavras de -Valor (comparação palavra a palavra, sensível a maiúsculas). #>
    param($Linhas, [Parameter(Mandatory = $true)][string]$Rotulo, [Parameter(Mandatory = $true)][string]$Valor)
    $p = Get-PalavrasCampo -Linhas $Linhas -Rotulo $Rotulo
    if ($null -eq $p) { return $false }
    $p = @($p); $e = @($Valor -split '\s+' | Where-Object { $_ })
    if ($p.Count -lt $e.Count) { return $false }
    return (Test-SequenciaIgual @($p | Select-Object -First $e.Count) $e)
}

function Test-SegmentosConsecutivos {
    <# Existe linha em que o segmento útil de texto exato -A é seguido IMEDIATAMENTE (entre os úteis) por um que casa -PadraoB. #>
    param($Linhas, [Parameter(Mandatory = $true)][string]$A, [Parameter(Mandatory = $true)][string]$PadraoB)
    foreach ($l in @($Linhas)) {
        $u = @(Get-TextosSegmentosUteis $l)
        for ($k = 0; $k -lt $u.Count - 1; $k++) { if ($u[$k] -ceq $A -and $u[$k + 1] -cmatch $PadraoB) { return $true } }
    }
    return $false
}

function Get-PalavrasTela {
    <#
      Palavras da tela em ordem de leitura, como LISTA de objetos {Palavra, Linha} — uma por palavra de
      cada segmento útil (nada é juntado num texto). Serve aos requisitos que atravessam a quebra de
      linha ("Local >180 dias" quebrado em duas linhas continua sendo as mesmas três palavras).
    #>
    param($Linhas)
    $ls = @($Linhas)
    return @(for ($i = 0; $i -lt $ls.Count; $i++) { foreach ($s in @(Get-SegmentosUteis $ls[$i])) { foreach ($w in (([string]$s.T).Trim() -split '\s+')) { if ($w) { [pscustomobject]@{ Palavra = $w; Linha = $i } } } } })
}

function Get-PosicoesSequenciaPalavras {
    <#
      Posições (índices na lista de Get-PalavrasTela) em que as palavras de -Texto aparecem CONSECUTIVAS.
      -SemCaixa ignora maiúsculas; -IgnorarDoisPontos compara sem o ":" final de cada palavra (rótulo);
      -Padroes: em vez de -Texto, uma expressão regular (ancorada) por palavra.
    #>
    param([object[]]$Palavras = @(), [string]$Texto, [string[]]$Padroes, [switch]$SemCaixa, [switch]$IgnorarDoisPontos)
    $norm = { param($w) if ($IgnorarDoisPontos) { ([string]$w).TrimEnd(':') } else { [string]$w } }
    $p = @($Palavras | ForEach-Object { & $norm $_.Palavra })
    $e = @(if ($Padroes) { $Padroes } else { $Texto -split '\s+' | Where-Object { $_ } | ForEach-Object { & $norm $_ } })   # @(): lista de UM padrão não pode virar texto
    $pos = New-Object System.Collections.ArrayList
    for ($i = 0; $i -le $p.Count - $e.Count; $i++) {
        $ok = $true
        for ($k = 0; $k -lt $e.Count; $k++) {
            $igual = if ($Padroes) { if ($SemCaixa) { $p[$i + $k] -match ('^(?:' + $e[$k] + ')$') } else { $p[$i + $k] -cmatch ('^(?:' + $e[$k] + ')$') } } elseif ($SemCaixa) { $p[$i + $k] -eq $e[$k] } else { $p[$i + $k] -ceq $e[$k] }
            if (-not $igual) { $ok = $false; break }
        }
        if ($ok) { [void]$pos.Add($i) }
    }
    return @($pos)
}

function Find-SequenciaPalavras {
    <# Quantas vezes as palavras aparecem CONSECUTIVAS (Get-PosicoesSequenciaPalavras, mesmos parâmetros). #>
    param([object[]]$Palavras = @(), [string]$Texto, [string[]]$Padroes, [switch]$SemCaixa, [switch]$IgnorarDoisPontos)
    return @(Get-PosicoesSequenciaPalavras @PSBoundParameters).Count
}

function Test-TextoEmPedacos {
    <#
      O texto esperado (sem espaços) está na tela INTEIRO, possivelmente quebrado entre segmentos e linhas:
      começa no fim de um segmento útil (ou o segmento inteiro), segue por segmentos úteis INTEIROS e termina
      no começo de outro — cada segmento é comparado ao TRECHO correspondente do esperado (nada é juntado).
      Serve a "conta inteira, quebrada, nunca cortada".
    #>
    param($Linhas, [Parameter(Mandatory = $true)][string]$Texto)
    $e = $Texto -replace '\s', ''
    if (-not $e) { return $false }
    $segs = @(foreach ($l in @($Linhas)) { foreach ($s in @(Get-SegmentosUteis $l)) { ([string]$s.T) -replace '\s', '' } })
    for ($i = 0; $i -lt $segs.Count; $i++) {
        $s0 = $segs[$i]
        for ($k = 0; $k -lt $s0.Length; $k++) {
            $resto = $s0.Substring($k)
            if ($resto.StartsWith($e, [StringComparison]::Ordinal)) { return $true }                 # inteiro dentro de um segmento
            if (-not $e.StartsWith($resto, [StringComparison]::Ordinal)) { continue }
            $pos = $resto.Length; $j = $i + 1
            while ($j -lt $segs.Count -and $pos -lt $e.Length) {
                $x = $segs[$j]; $falta = $e.Substring($pos)
                if ($falta.Length -le $x.Length) { if ($x.StartsWith($falta, [StringComparison]::Ordinal)) { $pos = $e.Length }; break }
                if (-not $falta.StartsWith($x, [StringComparison]::Ordinal)) { break }
                $pos += $x.Length; $j++
            }
            if ($pos -eq $e.Length) { return $true }
        }
    }
    return $false
}

function Test-ItemSubmenu {
    <#
      Item de submenu: linha cujos segmentos úteis são EXATAMENTE (número, rótulo) e cuja próxima
      linha começa (1º segmento útil) pelo padrão da nota.
    #>
    param($Linhas, [Parameter(Mandatory = $true)][string]$Numero, [Parameter(Mandatory = $true)][string]$Rotulo, [Parameter(Mandatory = $true)][string]$NotaPadrao)
    $ls = @($Linhas)
    for ($i = 0; $i -lt $ls.Count - 1; $i++) {
        # 7.3.1 — o número pode vir no estilo do painel de referência ("[ 1]"): mesma comparação, sem os colchetes
        $u = @(Get-TextosSegmentosUteis $ls[$i]); if ($u.Count -and $u[0] -match '^\[ ?(\d{1,2})\]$') { $u[0] = $Matches[1] }
        if (Test-SequenciaIgual $u @($Numero, $Rotulo)) {
            $n = @(Get-TextosSegmentosUteis $ls[$i + 1])
            return (($n.Count -ge 1) -and ($n[0] -cmatch $NotaPadrao))
        }
    }
    return $false
}

function Test-LinhaBordas {
    <#
      Linha alinhada às duas margens: o primeiro segmento útil é -Esquerda, o último é
      -Direita (texto exato), entre eles só preenchimento de espaços (ao menos -MinEspacos
      caracteres) e a largura total (soma dos segmentos) = -Largura.
    #>
    param($Linha, [string]$Esquerda, [string]$Direita, [int]$Largura, [int]$MinEspacos = 2, [string]$DireitaPadrao, [int]$Margem = -1)
    $segs = @(Get-SegmentosLinha $Linha); $uteis = @(Get-SegmentosUteis $Linha)
    if ($uteis.Count -lt 2) { return $false }
    if (([string]$uteis[0].T).Trim() -cne $Esquerda) { return $false }
    $dir = ([string]$uteis[-1].T).Trim()
    if ($DireitaPadrao) { if ($dir -cnotmatch $DireitaPadrao) { return $false } } elseif ($dir -cne $Direita) { return $false }
    if ($Margem -ge 0 -and -not (Test-MargemLinha -Linha $Linha -Margem $Margem)) { return $false }
    $iE = [Array]::IndexOf($segs, $uteis[0]); $iD = [Array]::IndexOf($segs, $uteis[-1])
    $meio = 0; for ($k = $iE + 1; $k -lt $iD; $k++) { if (([string]$segs[$k].T).Trim()) { return $false }; $meio += ([string]$segs[$k].T).Length }
    $meio += ([string]$uteis[0].T).Length - ([string]$uteis[0].T).TrimEnd().Length + ([string]$uteis[-1].T).Length - ([string]$uteis[-1].T).TrimStart().Length
    return (($meio -ge $MinEspacos) -and ((Get-LarguraLinhaObj $Linha) -eq $Largura) -and ([string]$segs[-1].T -ceq ([string]$segs[-1].T).TrimEnd()))
}

function Get-RegistrosConsole {
    <#
      Executa o bloco e devolve o que ele escreveu no console como REGISTROS (um objeto por
      Write-Host: Texto, Cor, SemQuebra) e a saída comum como registros com Cor = $null.
      Nada é juntado: cada Write-Host é um objeto. O bloco roda com $Script:Silencioso = $false
      (a ferramenta só escreve quando não está silenciosa), restaurado no fim.
    #>
    param([Parameter(Mandatory = $true)][scriptblock]$Bloco, [switch]$ManterSilencioso)
    $anterior = $Script:Silencioso
    if (-not $ManterSilencioso) { $Script:Silencioso = $false }
    try {
        return @(foreach ($r in @(& $Bloco 6>&1)) {
            if ($r -is [System.Management.Automation.InformationRecord]) {
                $md = $r.MessageData
                if ($md -is [System.Management.Automation.HostInformationMessage]) { [pscustomobject]@{ Texto = "$($md.Message)"; Cor = $(if ($null -ne $md.ForegroundColor) { "$($md.ForegroundColor)" } else { $null }); SemQuebra = [bool]$md.NoNewLine } }
                else { [pscustomobject]@{ Texto = "$md"; Cor = $null; SemQuebra = $false } }
            } else { [pscustomobject]@{ Texto = "$r"; Cor = $null; SemQuebra = $false } }
        })
    } finally { $Script:Silencioso = $anterior }
}

function Find-SequenciaRegistros {
    <# Índice do primeiro registro em que começa a SEQUÊNCIA exata de textos (um registro por elemento, consecutivos); -1 se não houver. #>
    param([object[]]$Registros = @(), [string[]]$Textos = @())
    $r = @($Registros); $s = @($Textos)
    for ($i = 0; $i -le $r.Count - $s.Count; $i++) {
        $ok = $true; for ($k = 0; $k -lt $s.Count; $k++) { if ("$($r[$i + $k].Texto)" -cne $s[$k]) { $ok = $false; break } }
        if ($ok) { return $i }
    }
    return -1
}

function Find-RegistroConsole {
    <# Registros de console (Get-RegistrosConsole) cujo texto atende ao padrão (e à cor, se dada). #>
    param([object[]]$Registros = @(), [Parameter(Mandatory = $true)][string]$Padrao, [string]$Cor)
    return @(@($Registros) | Where-Object { $_.Texto -cmatch $Padrao -and (-not $Cor -or $_.Cor -eq $Cor) })
}
