# Manutenção Windows Unificada — módulo ManutencaoWindows
# 14c-Tela-Renderizadores
# 7.9.1 — parte de 14-Interfaces da 7.9.0, dividido por responsabilidade (só MOVE
# definições: o texto de cada função é o da 7.9.0); carregado pelo
# ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições: nada é
# executado ao carregar.

# =============================================================================
#  SEÇÃO 14c — TELA: RENDERIZADORES PUROS (modelos + largura/altura -> linhas de segmentos)
# =============================================================================

function Add-LinhasContexto {
    <#
      PURA (rc6): linha(s) de contexto do cabeçalho. Rótulos completos quando a
      linha cabe; senão rótulos curtos; se ainda não couber, os blocos quebram
      em linhas (o valor nunca é cortado).
      7.10 (F6) — a partir de 100 colunas e fora da compactação, os rótulos
      COMPLETOS ("Domínio da máquina:", "Autoridade da sessão:") quebram em
      linhas em vez de encolher; em janelas menores continua a forma curta.
    #>
    param([System.Collections.ArrayList]$Destino, $Blocos, [int]$Largura = 80, [switch]$Compacto)
    # -Compacto (telas apertadas): omite só o bloco REDUNDANTE com o que já está
    # visível na linha da identidade (ex.: "EMPRESA" de "EMPRESA\maria").
    $itens = @(@($Blocos) | Where-Object { $_ -and -not ($Compacto -and $_.Redundante -eq $true) })
    if ($itens.Count -eq 0) { return }
    $monta = { param([bool]$Curto)
        @($itens | ForEach-Object {
            $cor = if ($_.Nivel -in @('Info', 'NaoConsultado')) { 'Padrao' } else { Get-CorNivel $_.Nivel }
            ,@((New-SegmentoTela ('{0} ' -f $(if ($Curto) { $_.RotuloCurto } else { $_.Rotulo })) 'Padrao'), (New-SegmentoTela $_.Valor $cor)) }) }
    $completo = @(& $monta $false)
    $tamCompleto = 1 + (@($completo | ForEach-Object { Get-LarguraExibicao (Get-TextoLinhaTela $_) }) | Measure-Object -Sum).Sum + 3 * ($completo.Count - 1)
    $blocos = if ($tamCompleto -le ($Largura - 1) -or (-not $Compacto -and $Largura -ge 100)) { $completo } else { @(& $monta $true) }
    Add-LinhaFluida -Destino $Destino -Blocos $blocos -Largura $Largura -Separador ' | '
}

function Add-LinhasIdentidade {
    <#
      PURA (rc4): linhas de identidade do cabeçalho. Numa linha quando cabe
      ("Rótulo conta | privilégio"); senão o rótulo, a conta QUEBRADA por
      largura de exibição (nunca cortada nem abreviada) e o privilégio abaixo.
    #>
    param([System.Collections.ArrayList]$Destino, $Linhas, [int]$Largura = 80, [switch]$SemPrivilegio)
    foreach ($ln in @($Linhas)) {
        if (-not $ln) { continue }
        $val = "$($ln.Valor)"; $rot = "$($ln.Rotulo) "
        $corVal = if ($ln.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $ln.Nivel }
        $segPriv = @()
        if ($ln.Privilegio -and -not $SemPrivilegio) { $segPriv = @((New-SegmentoTela ' | ' 'Padrao'), (New-SegmentoTela $ln.Privilegio.Texto $(if ($ln.Privilegio.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $ln.Privilegio.Nivel }))) }
        $tam = 1 + $rot.Length + (Get-LarguraExibicao $val) + (Get-TextoLinhaTela $segPriv).Length
        if ($tam -le ($Largura - 1)) {
            Add-LinhaTela -Destino $Destino -Segmentos (@((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela $rot 'Padrao'), (New-SegmentoTela $val $corVal)) + $segPriv)
            continue
        }
        if ((1 + $rot.Length) -le ($Largura - 1 - 8)) {
            Add-LinhasQuebradas -Destino $Destino -Prefixo @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela $rot 'Padrao')) -Texto $val -Cor $corVal -Largura $Largura -Recuo 3
        } else {
            # janela muito estreita: o próprio rótulo é quebrado; a conta vem abaixo, inteira
            Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $rot.Trim() -Cor 'Padrao' -Largura $Largura -Recuo 1
            Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '   ' 'Padrao') -Texto $val -Cor $corVal -Largura $Largura -Recuo 3
        }
        if ($segPriv.Count) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '   ' 'Padrao') -Texto $segPriv[1].T -Cor $segPriv[1].C -Largura $Largura -Recuo 3 }
    }
}

function Add-LinhasCabecalho {
    <#
      PURA (rc4): cabeçalho — título à esquerda e versão à direita; computador
      | Windows | interface; identidade e privilégio; alertas em linhas
      próprias. -UmaLinha junta título e computador (a identidade e os alertas
      NUNCA são omitidos); -ComLog acrescenta o nome curto do log.
    #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [int]$Largura = 80, [switch]$UmaLinha, [switch]$ComLog, [switch]$ContextoCompacto)
    # O modelo conserva TituloExibicao para consumidores antigos. Na tela a
    # versão completa aparece uma vez, ao lado do nome, sem repetir a curta.
    $tit = "$($Modelo.Titulo)"
    $ver = "$($Modelo.Versao)"
    # rc7/7.8 — proposta visual: título (ciano) à esquerda; "v<versão> · Interface técnica" à direita
    $dir = if ($Modelo.PSObject.Properties['InterfaceTexto'] -and $Modelo.InterfaceTexto) { '{0} · {1}' -f $ver, $Modelo.InterfaceTexto } else { $ver }
    # 7.10 — o modo de execução sempre visível ("· Interativo", "· Simulação", "· Corporativo", "· Auditoria")
    $modoTit = if ($Modelo.PSObject.Properties['ModoTexto'] -and $Modelo.ModoTexto) { "$($Modelo.ModoTexto)" } else { '' }
    if ($modoTit) { $dir = '{0} · {1}' -f $dir, $modoTit }
    $privCampos = [bool]($Modelo.PSObject.Properties['PrivilegioNosCampos'] -and $Modelo.PrivilegioNosCampos)
    $campos = @($Modelo.Campos | ForEach-Object { ,@(New-SegmentoTela $_.Texto $(if ($_.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $_.Nivel })) })
    if ($UmaLinha) {
        # título (já com a versão curta) e os campos (computador e PRIVILÉGIO nunca somem)
        $blocosUma = @(,@(New-SegmentoTela ('{0} {1}' -f $tit, $ver) 'Cyan'))
        # rc8 — o IP (campo Opcional) sai só nesta linha única do nível mais compacto; continua na opção 7
        if ($privCampos) { $blocosUma += @($Modelo.Campos | Select-Object -Skip 1 | Where-Object { -not ($_.PSObject.Properties['Opcional'] -and $_.Opcional) } | ForEach-Object { ,@(New-SegmentoTela $_.Texto $(if ($_.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $_.Nivel })) }) }
        else { $blocosUma += ,@(New-SegmentoTela $Modelo.Computador 'Padrao') }
        if ($modoTit) { $blocosUma += ,@(New-SegmentoTela $modoTit 'Padrao') }   # 7.10
        Add-LinhaFluida -Destino $Destino -Blocos $blocosUma -Largura $Largura -Separador ' · '
    } else {
        $livre = ($Largura - 1) - 1 - $tit.Length - $dir.Length
        if ($livre -ge 2) {
            Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela $tit 'Cyan'), (New-SegmentoTela (' ' * $livre) 'Padrao'), (New-SegmentoTela $dir 'Padrao'))
        } else {
            Add-LinhaFluida -Destino $Destino -Blocos @(,@(New-SegmentoTela $tit 'Cyan'), ,@(New-SegmentoTela $dir 'Padrao')) -Largura $Largura -Separador ' '
        }
        Add-LinhaFluida -Destino $Destino -Blocos $campos -Largura $Largura -Separador ' · '   # 7.8 — "Windows 11 · PC · IP · Administrador"
    }
    Add-LinhasIdentidade -Destino $Destino -Linhas $Modelo.Identidade -Largura $Largura -SemPrivilegio:$privCampos
    if ($Modelo.PSObject.Properties['Contexto'] -and $Modelo.Contexto) { Add-LinhasContexto -Destino $Destino -Blocos $Modelo.Contexto -Largura $Largura -Compacto:$ContextoCompacto }   # rc6
    foreach ($a in @($Modelo.Marcas) + @($Modelo.Avisos)) { if ($a) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $a.Texto -Cor (Get-CorNivel $a.Nivel) -Largura $Largura -Recuo 3 } }
    if ($ComLog) {
        $t = if ($Modelo.LogNome) { 'Log: {0}' -f $Modelo.LogNome } else { 'Log: indisponível' }
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $t -Cor 'Padrao' -Largura $Largura -Recuo 3
    }
}

function Add-LinhasPainel {
    <# PURA: bloco "Segurança do dispositivo" do painel (completo, sem complementares ou numa linha). #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [int]$Largura = 80, [switch]$SemComplementares, [switch]$SemDica, [switch]$UmaLinha)
    $util = $Largura - 1
    $corSt = Get-CorNivel $Modelo.StatusNivel
    if ($UmaLinha) {
        $abrev = @{ TPM = 'TPM'; SecureBoot = 'Secure Boot'; CertificadosUEFI = 'UEFI' }
        $blocos = @(,@((New-SegmentoTela 'Segurança' 'Cyan'), (New-SegmentoTela (' ({0}):' -f $Modelo.StatusCurto) $corSt)))
        foreach ($i in @($Modelo.Itens)) { $blocos += ,@((New-SegmentoTela ('{0} ' -f $abrev[$i.Chave]) 'Padrao'), (New-SegmentoTela $i.Marcador (Get-CorNivel $i.Nivel))) }
        Add-LinhaFluida -Destino $Destino -Blocos $blocos -Largura $Largura -Separador '  '
        return
    }
    $tit = New-SegmentoTela $Modelo.Titulo 'Cyan'
    # 7.8 — forma completa; sem espaço, a média (mesma consulta e validade, sem "somente leitura")
    $stLinha = $Modelo.Status
    if ((1 + $Modelo.Titulo.Length + 2 + $stLinha.Length) -gt $util -and $Modelo.PSObject.Properties['StatusMedio'] -and $Modelo.StatusMedio) { $stLinha = [string]$Modelo.StatusMedio }
    if ((1 + $Modelo.Titulo.Length + 2 + $stLinha.Length) -le $util) {
        # rc7/7.8 — proposta visual: título à esquerda, consulta alinhada à direita
        $vao = $util - 1 - $Modelo.Titulo.Length - $stLinha.Length
        Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela ' ' 'Padrao'), $tit, (New-SegmentoTela (' ' * [Math]::Max(2, $vao)) 'Padrao'), (New-SegmentoTela $stLinha $(if ($Modelo.StatusNivel -eq 'Neutro') { 'Padrao' } else { $corSt })))
    } else {
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Modelo.Titulo -Cor 'Cyan' -Largura $Largura -Recuo 1
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Modelo.Status -Cor $corSt -Largura $Largura -Recuo 3
    }
    # rc3 — janela estreita (menos de 12 colunas para o texto depois do prefixo
    # de 30): marcador e rótulo sem preenchimento numa linha, texto abaixo.
    $estreito = (($util - 30) -lt 12)
    $lista = @($Modelo.Itens); if (-not $SemComplementares) { $lista += @($Modelo.Complementares) }
    foreach ($i in $lista) {
        $cor = Get-CorNivel $i.Nivel
        $corTxt = switch ($i.Nivel) { 'Conforme' { 'Padrao' } 'Info' { 'Padrao' } 'NaoConsultado' { 'Padrao' } 'Anterior' { 'Padrao' } default { $cor } }
        if ($estreito) {
            Add-LinhaFluida -Destino $Destino -Blocos @(,@(New-SegmentoTela "$($i.Rotulo)" 'Padrao'), ,@(New-SegmentoTela "$($i.Marcador)" $cor)) -Largura $Largura -Separador ' '   # 7.8 — item, depois o estado
            Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '   ' 'Padrao') -Texto $i.Texto -Cor $corTxt -Largura $Largura -Recuo 3
            continue
        }
        # 7.8 — colunas da proposta: item | marcador | estado (antes marcador | item | estado), mais largas a partir de 100 colunas
        $wM = if ($Largura -ge 100) { 12 } else { 10 }; $wR = if ($Largura -ge 100) { 20 } else { 17 }
        $pref = @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela ("$($i.Rotulo)".PadRight($wR)) 'Padrao'), (New-SegmentoTela ' ' 'Padrao'),
                  (New-SegmentoTela ("$($i.Marcador)".PadRight($wM)) $cor), (New-SegmentoTela ' ' 'Padrao'))
        # A consulta e seu atalho já estão no título/rodapé; não repetir a
        # mesma dica nas três fontes sem dado. Alertas e dados antigos ficam.
        $textoEstado = if ($i.Nivel -eq 'NaoConsultado' -and "$($i.Texto)" -eq 'Não consultado — opção 7') { 'Não consultado' } else { "$($i.Texto)" }
        Add-LinhasQuebradas -Destino $Destino -Prefixo $pref -Texto $textoEstado -Cor $corTxt -Largura $Largura
    }
    # 7.8 — a dica "opção 7" foi para o rodapé da proposta ("Diagnóstico e evidências completos: opção 7 · Log: …");
    # -SemDica continua aceito (compatibilidade) e a Dica segue no modelo
}

function Add-LinhasPoliticas {
    <#
      PURA (7.5): bloco "Políticas de perfis" — título à esquerda e MODO à
      direita; uma linha por regra (rótulo, backup, precedência e, se couber,
      [HABILITADA]/[BLOQUEADA] com o motivo curto); a última avaliação.
      -Compacto: regras numa linha; -UmaLinha: tudo numa linha fluida. Em
      NENHUMA forma o "SEM BACKUP" das regras sem backup sai (7.9: seleção e AD/365).
    #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [int]$Largura = 80, [switch]$Compacto, [switch]$UmaLinha, [switch]$SemResumo)
    if (-not $Modelo) { return }
    $util = $Largura - 1
    $sp = New-SegmentoTela ' ' 'Padrao'
    $corModo = if ($Modelo.ModoNivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $Modelo.ModoNivel }
    if ($UmaLinha) {
        # o 1º bloco leva o rótulo e a 1ª regra (sem "· " solto depois dos dois-pontos)
        $blocos = @()
        $k = 0
        foreach ($l in @($Modelo.Linhas)) {
            $segs = @()
            if ($k -eq 0) { $segs += New-SegmentoTela 'Políticas' 'Cyan'; $segs += New-SegmentoTela (' ({0}): ' -f $(if ($Modelo.PSObject.Properties['ModoCurto'] -and $Modelo.ModoCurto) { $Modelo.ModoCurto } else { "$($Modelo.Modo)" -replace '^Modo: ', '' })) $corModo }
            $segs += New-SegmentoTela ('{0} ' -f $l.Rotulo) 'Padrao'
            $segs += New-SegmentoTela $(if ($l.SemBackup) { 'SEM BACKUP' } else { 'com backup' }) $(if ($l.SemBackup) { 'Yellow' } else { 'Padrao' })
            $blocos += ,$segs
            $k++
        }
        Add-LinhaFluida -Destino $Destino -Blocos $blocos -Largura $Largura -Separador ' · '
        return
    }
    $tit = "$($Modelo.Titulo)"; $modo = "$($Modelo.Modo)"
    if ((1 + $tit.Length + 2 + $modo.Length) -le $util) {
        Add-LinhaTela -Destino $Destino -Segmentos @($sp, (New-SegmentoTela $tit 'Cyan'), (New-SegmentoTela (' ' * [Math]::Max(2, $util - 1 - $tit.Length - $modo.Length)) 'Padrao'), (New-SegmentoTela $modo $corModo))
    } else {
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $tit -Cor 'Cyan' -Largura $Largura -Recuo 1
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $modo -Cor $corModo -Largura $Largura -Recuo 3
    }
    if ($Compacto) {
        $txt = (@($Modelo.Linhas) | ForEach-Object { '{0}: {1}{2}' -f $_.Rotulo, $(if ($_.SemBackup) { 'SEM BACKUP' } else { 'backup obrigatório' }), $(if ($_.Chave -eq 'CliRmm') { ' (só CLI/RMM)' } elseif ($_.Chave -eq 'Local365') { ' (precede)' } else { '' }) }) -join ' · '
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $txt -Cor 'Padrao' -Largura $Largura -Recuo 3
    } else {
        # 7.8 — colunas da proposta: regra | backup | nota; o marcador da regra vem depois, se couber
        $wR = 18; $wBk = 20
        $notaCabe = ((1 + $wR + $wBk + [int](@(@($Modelo.Linhas) | ForEach-Object { "$($_.Extra)".Length }) | Measure-Object -Maximum).Maximum) -le $util)
        $wB = if ($notaCabe) { $wBk + [int](@(@($Modelo.Linhas) | ForEach-Object { "$($_.Extra)".Length }) | Measure-Object -Maximum).Maximum } else { [int](@(@($Modelo.Linhas) | ForEach-Object { "$($_.Backup)".Length }) | Measure-Object -Maximum).Maximum }
        foreach ($l in @($Modelo.Linhas)) {
            $bk = if ($notaCabe) { '{0}{1}' -f "$($l.Backup)".PadRight($wBk), $l.Extra } else { "$($l.Backup)" }
            $segs = @($sp, (New-SegmentoTela ("$($l.Rotulo)".PadRight($wR)) 'Padrao'), (New-SegmentoTela $(if ($notaCabe) { "$($l.Backup)".PadRight($wBk) } else { "$($l.Backup)" }) $(if ($l.SemBackup) { 'Yellow' } else { 'Padrao' })))
            if ($notaCabe -and $l.Extra) { $segs += New-SegmentoTela "$($l.Extra)" 'Padrao' }
            if ((1 + $wR + $wB + 2 + $l.Marcador.Length) -le $util) {
                $segs += New-SegmentoTela (' ' * ($wB - $bk.Length + 2)) 'Padrao'
                $segs += New-SegmentoTela $l.Marcador $(if ($l.Habilitada) { Get-CorNivel 'Atencao' } else { 'Padrao' })
                $pos = 1 + $wR + $wB + 2 + $l.Marcador.Length
                if (-not "$($l.Motivo)") { }
                elseif (($pos + 1 + "$($l.Motivo)".Length) -le $util) { $segs += New-SegmentoTela (' ' + $l.Motivo) $(if ($l.Habilitada) { Get-CorNivel 'Atencao' } else { 'Padrao' }) }
                elseif (($util - $pos - 1) -ge 12) {
                    Add-LinhasQuebradas -Destino $Destino -Prefixo @($segs + @(New-SegmentoTela ' ' 'Padrao')) -Texto "$($l.Motivo)" -Cor 'Padrao' -Largura $Largura -Recuo ($pos + 1)
                    continue
                }
            }
            Add-LinhaTela -Destino $Destino -Segmentos $segs
        }
    }
    if (-not $SemResumo -and $Modelo.Resumo) {
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto "$($Modelo.Resumo)" -Cor $(if ($Modelo.ResumoNivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $Modelo.ResumoNivel }) -Largura $Largura -Recuo 3
    }
}

function Add-CelulasItemMenu {
    <#
      PURA: células (linhas de uma coluna) de uma opção: número, rótulo, [ADM] e
      nota de bloqueio. rc3: a nota usa o texto completo quando cabe, senão o
      curto; só quebra se nem o curto couber (janela estreita), sempre com a
      continuação alinhada sob o texto da nota.
    #>
    param([System.Collections.ArrayList]$Destino, $Item, [bool]$SemAdm, [int]$Largura, [bool]$NotaNaLinha, [bool]$ComDescricao = $false)
    $tag = if ($Item.RequerAdm -and $SemAdm) { ' [ADM]' } else { '' }
    # rc3 — se o [ADM] não cabe ao lado do rótulo (janela estreita), vai para
    # uma linha própria em vez de passar da largura.
    # rc7 — o limite considera o maior rótulo crítico indivisível ("próximo início", 14):
    # com a etiqueta ao lado ele seria partido em janelas de 25 colunas.
    $tagSeparada = ($tag -and (($Largura - 4 - $tag.Length) -lt 16))
    $partes = @(Split-TextoPainel -Texto $Item.Texto -Largura ([Math]::Max(10, $Largura - 4 - $(if ($tagSeparada) { 0 } else { $tag.Length }))))
    $celulas = New-Object System.Collections.ArrayList
    # rc7 — proposta visual: números e rótulos na cor de leitura; só a ação de
    # CONSULTA (7) em ciano. O número continua um segmento próprio, alinhado.
    $corItem = if ($Item.PSObject.Properties['Destaque'] -and $Item.Destaque) { 'Cyan' } else { 'Padrao' }
    for ($i = 0; $i -lt $partes.Count; $i++) {
        $segs = New-Object System.Collections.ArrayList
        if ($i -eq 0) { [void]$segs.Add((New-SegmentoTela ('{0,2}' -f $Item.Numero) $corItem)); [void]$segs.Add((New-SegmentoTela '  ' 'Padrao')) }
        else { [void]$segs.Add((New-SegmentoTela '    ' 'Padrao')) }
        [void]$segs.Add((New-SegmentoTela $partes[$i] $corItem))
        if ($i -eq $partes.Count - 1 -and $tag -and -not $tagSeparada) { [void]$segs.Add((New-SegmentoTela $tag 'Yellow')) }
        [void]$celulas.Add($segs)
    }
    if ($tagSeparada) { $s = New-Object System.Collections.ArrayList; [void]$s.Add((New-SegmentoTela '    ' 'Padrao')); [void]$s.Add((New-SegmentoTela $tag.Trim() 'Yellow')); [void]$celulas.Add($s) }
    # 7.8 — subtítulo da proposta (cor do tema: contraste garantido), recuado sob o rótulo
    if ($ComDescricao -and $Item.PSObject.Properties['Descricao'] -and "$($Item.Descricao)") {
        foreach ($pd in @(Split-TextoPainel -Texto "$($Item.Descricao)" -Largura ([Math]::Max(8, $Largura - 4)))) { $s = New-Object System.Collections.ArrayList; [void]$s.Add((New-SegmentoTela '    ' 'Padrao')); [void]$s.Add((New-SegmentoTela $pd 'Padrao')); [void]$celulas.Add($s) }
    }
    if ($Item.Nota) {
        $n = $Item.Nota; $corM = Get-CorNivel $n.Nivel
        $curto = if ($n.PSObject.Properties.Name -contains 'TextoCurto' -and $n.TextoCurto) { "$($n.TextoCurto)" } else { "$($n.Texto)" }
        $minimo = if ($n.PSObject.Properties.Name -contains 'TextoMinimo' -and $n.TextoMinimo) { "$($n.TextoMinimo)" } else { $curto }   # 7.8
        $ultima = $celulas[$celulas.Count - 1]
        $lu = (Get-TextoLinhaTela @($ultima)).Length
        $naLinha = $null
        if ($NotaNaLinha) {
            foreach ($cand in @("$($n.Texto)", $curto, $minimo)) { if (($lu + 1 + $n.Marcador.Length + 1 + $cand.Length) -le $Largura) { $naLinha = $cand; break } }
        }
        # rc7 — proposta visual: a nota INTEIRA na cor do estado (o marcador
        # "[BLOQUEADO]" continua sendo o texto equivalente à cor).
        if ($null -ne $naLinha) {
            [void]$ultima.Add((New-SegmentoTela ' ' 'Padrao')); [void]$ultima.Add((New-SegmentoTela $n.Marcador $corM)); [void]$ultima.Add((New-SegmentoTela (' ' + $naLinha) $corM))
        } else {
            # 7.10 — o recuo (4) encolhe quando o marcador não caberia com ele (ex.: "[SÓ AVALIAÇÃO]" a 20 colunas):
            # o marcador nunca é cortado e a linha nunca passa da largura
            $ind = 4
            if (($Largura - $ind - $n.Marcador.Length - 1) -lt 4) { $ind = [Math]::Max(0, $Largura - $n.Marcador.Length - 1 - 4) }
            $disp = $Largura - $ind - $n.Marcador.Length - 1
            $texto = if ("$($n.Texto)".Length -le $disp) { "$($n.Texto)" } elseif ($curto.Length -le $disp) { $curto } else { $minimo }   # 7.8 — 3º nível antes de quebrar
            $tmp = New-Object System.Collections.ArrayList
            Add-LinhasQuebradas -Destino $tmp -Prefixo @((New-SegmentoTela (' ' * $ind) 'Padrao'), (New-SegmentoTela $n.Marcador $corM), (New-SegmentoTela ' ' 'Padrao')) -Texto $texto -Cor $corM -Largura ($Largura + 1) -Recuo $(if ($Largura -lt 40) { 4 } else { $ind + $n.Marcador.Length + 1 })
            foreach ($c in $tmp) { $s = New-Object System.Collections.ArrayList; foreach ($x in @($c)) { [void]$s.Add($x) }; [void]$celulas.Add($s) }
        }
    }
    foreach ($c in $celulas) { [void]$Destino.Add($c) }
}

function Add-LinhasMenu {
    <# PURA: menu técnico em duas colunas agrupadas (-DuasColunas) ou uma coluna. #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [int]$Largura = 80, [switch]$DuasColunas, [switch]$NotasNaLinha, [switch]$SemTitulos, [switch]$SemEspacos, [switch]$ComDescricao)
    $util = $Largura - 1
    $grupos = @($Modelo.Grupos)
    if ($DuasColunas) {
        $colW = [int][Math]::Floor(($util - 1 - 2) / 2)
        $cols = @()
        foreach ($g in $grupos) {
            $cel = New-Object System.Collections.ArrayList
            if (-not $SemTitulos) { $t = New-Object System.Collections.ArrayList; [void]$t.Add((New-SegmentoTela $g.Titulo 'Cyan')); [void]$cel.Add($t) }
            foreach ($it in @($g.Itens)) {
                # rc7 — proposta visual: "0 Sair" na altura da última opção da coluna esquerda
                if ("$($it.Numero)" -eq '0' -and $cols.Count -eq 1) {
                    $falta = $cols[0].Count - $cel.Count - 1
                    for ($k = 0; $k -lt $falta; $k++) { [void]$cel.Add((New-Object System.Collections.ArrayList)) }
                }
                Add-CelulasItemMenu -Destino $cel -Item $it -SemAdm ([bool]$Modelo.SemAdm) -Largura $colW -NotaNaLinha $false -ComDescricao ([bool]$ComDescricao)
            }
            $cols += ,$cel
        }
        $n = [Math]::Max($cols[0].Count, $cols[1].Count)
        for ($r = 0; $r -lt $n; $r++) {
            # Atribuição direta de @(...): um "if" como expressão desembrulharia a
            # célula de UM segmento e, no Windows PowerShell 5.1, [pscustomobject]
            # não tem .Count — o título da coluna direita sumia (visto na captura
            # real do conhost; teste R14).
            $esq = @(); if ($r -lt $cols[0].Count) { $esq = @($cols[0][$r]) }
            $dir = @(); if ($r -lt $cols[1].Count) { $dir = @($cols[1][$r]) }
            $pad = $colW - (Get-TextoLinhaTela $esq).Length
            $segs = @(New-SegmentoTela ' ' 'Padrao') + $esq
            if ($dir.Count) { $segs += @(New-SegmentoTela (' ' * ([Math]::Max(0, $pad) + 2)) 'Padrao') + $dir }
            Add-LinhaTela -Destino $Destino -Segmentos $segs
        }
        return
    }
    $primeiro = $true
    foreach ($g in $grupos) {
        if (-not $primeiro -and -not $SemEspacos) { Add-LinhaTela -Destino $Destino -Segmentos @() }
        $primeiro = $false
        if (-not $SemTitulos) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $g.Titulo -Cor 'Cyan' -Largura $Largura -Recuo 1 }
        $cel = New-Object System.Collections.ArrayList
        foreach ($it in @($g.Itens)) { Add-CelulasItemMenu -Destino $cel -Item $it -SemAdm ([bool]$Modelo.SemAdm) -Largura ($util - 1) -NotaNaLinha ([bool]$NotasNaLinha) -ComDescricao ([bool]$ComDescricao) }
        foreach ($c in $cel) { Add-LinhaTela -Destino $Destino -Segmentos (@(New-SegmentoTela ' ' 'Padrao') + @($c)) }
    }
}

function Format-TelaPrincipal {
    <#
      PURA (rc2): tela principal — cabeçalho, painel, menu e rodapé — para a
      largura e a altura informadas. Nunca consulta o Windows.
        Largura >= 100: menu em duas colunas agrupadas; 40–99: uma coluna.
        rc3 — abaixo do MÍNIMO SUPORTADO ($Script:TelaLarguraMinima = 40)
        a tela passa ao layout 'Minima', desenhado para a largura REAL (a rc2
        elevava 30 para 40 e produzia linhas de 39): aviso de janela
        estreita, painel numa linha e todas as opções em uma coluna. Abaixo de
        $Script:TelaLarguraAbsoluta (20) não há como desenhar sem dobrar
        linhas; o layout mínimo é feito para 20 e o console dobra.
        Altura: níveis de compactação aplicados em ordem até caber, com a
        linha do prompt reservada:
          1 sem linhas em branco e sem dica   2 sem disco/relógio e sem log
          3 notas na mesma linha, se couberem 4 sem títulos de grupo
          5 painel numa linha                 7 título e computador numa linha
        rc4 — identidade (sessão/execução e privilégio), alertas, bloqueios e
        opções NUNCA são omitidos em nenhum nível; o nome do log é o primeiro
        a sair (caminho completo: opção 7).
        rc3 — se nem assim couber, NADA é escondido: um aviso logo acima do
        prompt diz a altura da janela e a necessária (Excede = $true,
        AlturaNecessaria); o início da tela rola, as opções continuam todas.
        Opções 0–14, legenda [ADM], mensagem e prompt NUNCA são omitidos;
        rótulos críticos (SEM BACKUP, BLOQUEADO, REINÍCIO) não são cortados —
        texto longo quebra por palavra.
      -SomenteMenu (modo silencioso): só o menu, sem cabeçalho nem painel.
    #>
    param($Cabecalho, $Painel, $Menu, [int]$Largura = 80, [int]$Altura = 25, [string]$Mensagem, [switch]$SomenteMenu,
          # 7.5 — resumo das políticas de perfis (Get-ModeloPoliticas); ausente = bloco omitido (compatibilidade)
          $Politicas = $null)
    $real = $Largura
    if ($Largura -lt $Script:TelaLarguraAbsoluta) { $Largura = $Script:TelaLarguraAbsoluta }
    $minima = ($Largura -lt $Script:TelaLarguraMinima)
    $duas = ($Largura -ge 100)
    $layout = if ($minima) { 'Minima' } elseif ($duas) { 'DuasColunas' } else { 'UmaColuna' }
    $rodape = {
        param($Destino, [bool]$ComLog, [bool]$Curto = $false)
        # 7.11 — tela compacta (sem a linha do relatório final): indicador CURTO do que o encerramento publica
        # ("JSON+HTML ao sair"), junto da legenda quando cabe na largura, ou numa linha própria SÓ se a altura
        # sobrar — nunca força outro nível de compactação; o texto completo continua na opção 7
        $rel = if ($Cabecalho.PSObject.Properties['Relatorio']) { $Cabecalho.Relatorio } else { $null }
        $ind = if ($Curto -and -not $ComLog -and $rel -and ($rel.Json -or $rel.Html)) { '{0} ao sair' -f ((@(if ($rel.Json) { 'JSON' }) + @(if ($rel.Html) { 'HTML' })) -join '+') } else { '' }
        if ($Menu.Legenda) {
            if ($ind -and (1 + (Get-LarguraExibicao ('{0} · {1}' -f $Menu.Legenda, $ind))) -le ($Largura - 1)) {
                Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela "$($Menu.Legenda)" 'Yellow'), (New-SegmentoTela (' · ' + $ind) 'Padrao')); $ind = ''
            } else { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Menu.Legenda -Cor 'Yellow' -Largura $Largura -Recuo 3 }
        }
        if ($ind -and ($Destino.Count + 1 + $msgTmp.Count + 1) -le $Altura) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('Relatório final: ' + $ind) -Cor $(if ($rel.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $rel.Nivel }) -Largura $Largura -Recuo 3 }
        if ($ComLog) {
            # 7.8 — rodapé da proposta: o caminho completo e as evidências ficam na opção 7
            $t = 'Evidências: opção 7 · Log: {0}' -f $(if ($Cabecalho.LogNome) { $Cabecalho.LogNome } else { 'indisponível' })
            Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $t -Cor 'Padrao' -Largura $Largura -Recuo 3
            # 7.10 — o que o encerramento vai publicar (JSON/HTML) e onde; caminho completo na opção 7. O navegador não é aberto.
            if ($Cabecalho.PSObject.Properties['Relatorio'] -and $Cabecalho.Relatorio) {
                Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto "$($Cabecalho.Relatorio.Texto)" -Cor $(if ($Cabecalho.Relatorio.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $Cabecalho.Relatorio.Nivel }) -Largura $Largura -Recuo 3
            }
        }
        if ($Mensagem) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Mensagem -Cor 'Yellow' -Largura $Largura -Recuo 3 }
    }
    # rc6 — linhas da mensagem (fixas em cada página quando houver paginação)
    $msgTmp = New-Object System.Collections.ArrayList
    if ($Mensagem) { Add-LinhasQuebradas -Destino $msgTmp -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Mensagem -Cor 'Yellow' -Largura $Largura -Recuo 3 }
    $fechar = {
        # AlturaNecessaria = linhas da tela SEM o aviso + a linha do prompt: com
        # essa altura a mesma tela cabe e o aviso não aparece.
        # rc6 — quando não cabe, além do aviso a tela é dividida em PÁGINAS
        # (Split-TelaEmPaginas): cabeçalho e mensagem fixos, "P" navega. As
        # Linhas completas continuam disponíveis (transcrições e testes).
        param($LinhasTela, $NivelTela, [int]$NCab = -1)
        $necessaria = $LinhasTela.Count + 1
        $excede = ($necessaria -gt $Altura)
        $paginas = @()
        if ($excede -and $NCab -ge 0) {
            $nMsg = $msgTmp.Count
            $semMsg = @($LinhasTela | Select-Object -First ($LinhasTela.Count - $nMsg))
            $lista = Split-TelaEmPaginas -Linhas $semMsg -Fixas $NCab -Mensagem @($msgTmp) -Altura $Altura -Largura $Largura
            $paginas = @($lista)   # (a função devolve a lista com ","; @() aqui enumera as páginas)
        }
        if ($excede) {
            $aviso = '[AVISO] Janela com {0} linhas: o início da tela rolou (role para cima para ver); amplie para {1} linhas ou mais.' -f $Altura, $necessaria
            $tmp = New-Object System.Collections.ArrayList
            Add-LinhasQuebradas -Destino $tmp -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $aviso -Cor 'Yellow' -Largura $Largura -Recuo 3
            foreach ($x in $tmp) { [void]$LinhasTela.Add($x) }
        }
        return [pscustomobject]@{ Linhas = $LinhasTela; Layout = $layout; Nivel = $NivelTela; Largura = $Largura; LarguraReal = $real; Altura = $Altura
                                  Excede = $excede; AlturaNecessaria = $necessaria; Paginas = @($paginas) }
    }
    if ($SomenteMenu) {
        $l = New-Object System.Collections.ArrayList
        Add-LinhasMenu -Destino $l -Modelo $Menu -Largura $Largura -DuasColunas:($duas -and -not $minima) -SemEspacos -SemTitulos:$minima
        & $rodape $l $false
        return (& $fechar $l -1)
    }
    if ($minima) {
        $l = New-Object System.Collections.ArrayList
        Add-LinhasQuebradas -Destino $l -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('[AVISO] Janela estreita ({0} col.; mínimo {1})' -f $real, $Script:TelaLarguraMinima) -Cor 'Yellow' -Largura $Largura -Recuo 3
        Add-LinhasQuebradas -Destino $l -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('{0} {1}' -f $Cabecalho.Titulo, $Cabecalho.Versao) -Cor 'Cyan' -Largura $Largura -Recuo 1
        # rc7 — o privilégio saiu da linha de identidade: no layout mínimo vem com computador e Windows
        $privCamposM = [bool]($Cabecalho.PSObject.Properties['PrivilegioNosCampos'] -and $Cabecalho.PrivilegioNosCampos)
        if ($privCamposM) { Add-LinhaFluida -Destino $l -Blocos @($Cabecalho.Campos | ForEach-Object { ,@(New-SegmentoTela $_.Texto $(if ($_.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $_.Nivel })) }) -Largura $Largura -Separador ' · ' }
        Add-LinhasIdentidade -Destino $l -Linhas $Cabecalho.Identidade -Largura $Largura -SemPrivilegio:$privCamposM
        if ($Cabecalho.PSObject.Properties['Contexto'] -and $Cabecalho.Contexto) { Add-LinhasContexto -Destino $l -Blocos $Cabecalho.Contexto -Largura $Largura -Compacto }   # rc6
        foreach ($m in @($Cabecalho.Marcas) + @($Cabecalho.Avisos)) { if ($m) { Add-LinhasQuebradas -Destino $l -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $m.Texto -Cor (Get-CorNivel $m.Nivel) -Largura $Largura -Recuo 3 } }
        $nCab = $l.Count
        Add-LinhasPainel -Destino $l -Modelo $Painel -Largura $Largura -UmaLinha
        if ($Politicas) { Add-LinhasPoliticas -Destino $l -Modelo $Politicas -Largura $Largura -UmaLinha }   # 7.5
        Add-LinhasMenu -Destino $l -Modelo $Menu -Largura $Largura -SemTitulos -SemEspacos
        & $rodape $l $false   # sem a linha do log (o caminho completo está nos detalhes da opção 7)
        return (& $fechar $l 0 $nCab)
    }
    for ($nivel = 0; $nivel -le 7; $nivel++) {
        $l = New-Object System.Collections.ArrayList
        Add-LinhasCabecalho -Destino $l -Modelo $Cabecalho -Largura $Largura -UmaLinha:($nivel -ge 7) -ContextoCompacto:($nivel -ge 5)
        $nCab = $l.Count
        # rc7 — proposta visual: separadores discretos entre cabeçalho, segurança,
        # menu e rodapé (no lugar das linhas em branco; saem no 1º nível de compactação)
        if ($nivel -lt 1) { Add-LinhaSeparadora -Destino $l -Largura $Largura }
        Add-LinhasPainel -Destino $l -Modelo $Painel -Largura $Largura -SemComplementares:($nivel -ge 2) -SemDica:($nivel -ge 1) -UmaLinha:($nivel -ge 5)
        if ($nivel -lt 1) { Add-LinhaSeparadora -Destino $l -Largura $Largura }
        # 7.5 — políticas de perfis: resumo sai no 2º nível; regras numa linha no 4º;
        # tudo numa linha no 6º. O "SEM BACKUP" nunca sai.
        if ($Politicas) {
            Add-LinhasPoliticas -Destino $l -Modelo $Politicas -Largura $Largura -SemResumo:($nivel -ge 2) -Compacto:($nivel -ge 4) -UmaLinha:($nivel -ge 6)
            if ($nivel -lt 1) { Add-LinhaSeparadora -Destino $l -Largura $Largura }
        }
        Add-LinhasMenu -Destino $l -Modelo $Menu -Largura $Largura -DuasColunas:$duas -NotasNaLinha:($nivel -ge 3) -SemTitulos:($nivel -ge 4) -SemEspacos:($nivel -ge 1) -ComDescricao:($nivel -lt 1)
        if ($nivel -lt 1) { Add-LinhaSeparadora -Destino $l -Largura $Largura }
        & $rodape $l ($nivel -lt 2) $true
        if (($l.Count + 1) -le $Altura -or $nivel -eq 7) { return (& $fechar $l $nivel $nCab) }
    }
}

function Get-ModeloUltimaConsultaAD {
    <#
      PURA (7.11, Q6; modelo do cabeçalho — aqui com as demais funções puras da tela porque
      14b-Tela-Modelos está no limite de 600 linhas por parte): a ÚLTIMA consulta ao AD desta execução, entre as DUAS fontes
      que consultam o AD: a última avaliação das políticas com AD (-Legado:
      Estado.PoliticaInativosAD, que toda avaliação das políticas com AD atualiza) —
      finalidade "atividade" (último logon no AD) — e o plano da seleção sem backup
      (-Selecao) — finalidade "presença" (a conta existe no AD). Só conta plano que
      CONSULTOU o AD; vence o mais recente (ColetadaEmSeg). Devolve os campos que
      Get-ModeloContextoIdentidade lê (StatusConsultaAD, ColetadaEmSeg, Itens) com
      Finalidade e Origem; nenhuma consulta => $null ("não feita"). Cabeçalho e
      detalhes (opção 7) usam ESTE modelo; o resumo das políticas continua sendo a
      última avaliação (com ou sem AD).
    #>
    param($Selecao = $null, $Legado = $null)
    $melhor = $null
    foreach ($par in @(@($Selecao, 'Selecao'), @($Legado, 'Politicas'))) {
        $p = $par[0]; if (-not $p) { continue }
        $st = "$($p.StatusConsultaAD)"
        $consultou = if ($p.PSObject.Properties['ADConsultado']) { $p.ADConsultado -eq $true } else { $st -and $st -ne 'NaoConsultada' }
        if (-not $consultou -or $null -eq $p.ColetadaEmSeg) { continue }
        if (-not $melhor -or [double]$p.ColetadaEmSeg -gt [double]$melhor.ColetadaEmSeg) {
            $ehSel = ($par[1] -eq 'Selecao') -or ($p.PSObject.Properties['Contexto'] -and "$($p.Contexto)" -eq 'SemBackupSelecao')
            $melhor = [pscustomobject][ordered]@{ StatusConsultaAD = $st; ColetadaEmSeg = [double]$p.ColetadaEmSeg; Itens = @(if ($p.PSObject.Properties['Itens']) { @($p.Itens) })
                                                  Finalidade = $(if ($ehSel) { 'presença' } else { 'atividade' }); Origem = $(if ($ehSel) { 'Selecao' } else { 'Politicas' }) }
        }
    }
    return $melhor
}

function Add-LinhasExplicacao {
    <# PURA: explicação completa de uma operação avançada (1ª linha em destaque). #>
    param([System.Collections.ArrayList]$Destino, [string[]]$Linhas, [int]$Largura = 80)
    Add-LinhaTela -Destino $Destino -Segmentos @()
    $i = 0
    foreach ($t in @($Linhas)) {
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '   ' 'Padrao') -Texto $t -Cor $(if ($i -eq 0) { 'Yellow' } else { 'Padrao' }) -Largura $Largura
        $i++
    }
}


function Add-LinhasMenuPoliticas {
    <#
      PURA (7.5): submenu da opção 5. O resumo das políticas (backup de cada
      regra, modo) vem primeiro; cada opção diz se SÓ AVALIA ou pode
      REMOVER, com [BLOQUEADO]/[HABILITADA] e o motivo completo (quebrado).
      7.9:
        1 avaliar todas (somente leitura; consulta o AD)
        2 remover Local >180 dias (backup obrigatório)
        3 selecionar perfis SEM BACKUP (364 dias ou mais, ou 270 dias ou mais fora do AD) —
          o mesmo fluxo da opção 13
        0 voltar
      Os itens 4 e 5 da 7.8 (Local >365 dias e "todas", que podiam remover sem
      backup um perfil que o seletor bloqueia) saíram: digitá-los mostra a
      mudança. AD >9 meses e Local >365 dias continuam por CLI/RMM.
    #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [int]$Largura = 80, [string]$Mensagem = '')
    $sp = New-SegmentoTela ' ' 'Padrao'
    Add-LinhasPoliticas -Destino $Destino -Modelo $Modelo -Largura $Largura
    Add-LinhaSeparadora -Destino $Destino -Largura $Largura
    $porChave = @{}; foreach ($l in @($Modelo.Linhas)) { $porChave[$l.Chave] = $l }
    $ops = @(
        [pscustomobject]@{ N = '1'; T = 'Avaliar todas as políticas'; Nota = '[SOMENTE LEITURA] nada é removido nem copiado; consulta o AD (ESC cancela)'; Nivel = 'Info' },
        [pscustomobject]@{ N = '2'; T = 'Remover — Local >180 dias (backup obrigatório)'; Linha = $porChave['Local180'] },
        [pscustomobject]@{ N = '3'; T = 'Selecionar perfis — SEM BACKUP (364 dias ou mais, ou 270 dias ou mais fora do AD)'; Linha = $porChave['SemBackupSelecao']; Selecao = $true },
        [pscustomobject]@{ N = '0'; T = 'Voltar'; Nota = $null; Nivel = 'Info' })
    foreach ($o in $ops) {
        $nota = $o.Nota; $niv = $o.Nivel
        if ($o.PSObject.Properties['Linha']) {
            if (-not $o.Linha) { $nota = '[BLOQUEADO] só avalia: autorização não verificada'; $niv = 'Info' }
            elseif ($o.Linha.Habilitada) { $nota = $(if ($o.PSObject.Properties['Selecao']) { '[HABILITADA] lista com pré-seleção; plano final e EXCLUIR <n>' } else { '[HABILITADA] exige plano e EXCLUIR <n>' }); $niv = 'Atencao' }
            else { $nota = '[BLOQUEADO] só avalia: {0}' -f $o.Linha.Motivo; $niv = 'Info' }
        }
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ('{0,2}  ' -f $o.N) 'Cyan')) -Texto $o.T -Cor 'Padrao' -Largura $Largura -Recuo 5
        if ($nota) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '     ' 'Padrao') -Texto $nota -Cor $(if ($niv -eq 'Info') { 'Padrao' } else { Get-CorNivel $niv }) -Largura $Largura -Recuo 7 }
    }
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Item 3 = opção 13 do menu principal: seleção SEM BACKUP que remove só o perfil local (nenhuma conta). AD >9 meses e Local >365 dias saíram do menu e continuam só por CLI/RMM (-Tarefas). A regra e o backup de cada perfil vêm da decisão única.' -Cor 'Padrao' -Largura $Largura -Recuo 3
    if ($Mensagem) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $Mensagem -Cor 'Yellow' -Largura $Largura -Recuo 3 }
}
