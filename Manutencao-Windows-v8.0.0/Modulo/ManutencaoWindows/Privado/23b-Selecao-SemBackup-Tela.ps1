# Manutenção Windows Unificada — módulo ManutencaoWindows
# 23b-Selecao-SemBackup-Tela
# 8.0.0 — parte nova da DIVISÃO de 23-Selecao-SemBackup.ps1 (as partes do módulo ficam com até 600 linhas): a tela do seletor sem backup (tabela, detalhe e plano), os comandos, a conferência da identidade e a confirmação.
# As funções vieram sem mudança no texto (declaradas em Tests\Alteracoes-Declaradas.ps1, EstruturaPorVersao.Movidas).
# Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

function Get-TextoPresencaCurto {
    <# PURA (7.9): presença no AD em poucas palavras (a coluna "AD"). #>
    param($Item)
    switch ("$($Item.EstadoAD)") {
        'Presente'          { return $(if ($Item.PresencaAD -and $Item.PresencaAD.Habilitada -eq $false) { 'presente/desab.' } else { 'presente' }) }
        'AusenteComprovado' { return 'fora AD (compr.)' }
        'LocalConfirmada'   { return 'conta local' }
        'NaoConsultado'     { return 'não consultado' }
        'Timeout'           { return 'prazo esgotado' }
        'Erro'              { return 'erro na consulta' }
        default             { return 'indeterminado' }
    }
}

function Get-MarcadorSelecao {
    <# PURA (7.9): estado textual da seleção — "[x]", "[ ]" ou "[bloq]" (a cor só complementa). #>
    param($Modelo, $Item)
    if (-not (Test-ItemSelecionavel -Modelo $Modelo -Item $Item)) { return '[bloq]' }
    if ($Modelo.Selecao.ContainsKey("$($Item.Chave)")) { return '[x]' }
    return '[ ]'
}

function Get-FonteCurtaUsoLocal {
    <# PURA (7.9): fonte do último uso local em uma palavra (coluna da tabela; o texto completo fica nos detalhes). #>
    param([string]$Fonte)
    if ($Fonte -match 'auxiliar') { return 'aux.' }
    if ($Fonte -match 'LastUseTime') { return 'perfil' }
    if ($Fonte -match 'LastLogon') { return 'SAM' }
    return 'n/d'
}

function Format-CelulaTela {
    <# PURA (7.9): texto alinhado à esquerda em -Largura colunas de EXIBIÇÃO (CJK conta 2). Nunca corta: quem chama quebra antes. #>
    param([string]$Texto, [int]$Largura)
    $n = Get-LarguraExibicao $Texto
    if ($n -ge $Largura) { return $Texto }
    return ($Texto + (' ' * ($Largura - $n)))
}

function Add-LinhasSeletorSemBackup {
    <#
      PURA (7.9): tela do seletor — critério EXATO e "SEM BACKUP" no topo,
      contagens (selecionados no total, inclusive fora da página/filtro;
      bloqueados; omitidos por categoria; consulta AD), a página atual da tabela
      e os comandos. >= 100 colunas: tabela (Sel · Perfil / autoridade · Dias ·
      Último uso / fonte · AD · Motivo), com perfil e motivo QUEBRADOS dentro
      da própria coluna; < 100: duas linhas (ou mais) por perfil. Nomes nunca
      são cortados. Um perfil nunca se divide entre páginas.
      Desempenho (medido, Tools\Measure-Desempenho.ps1): a ALTURA de cada perfil
      sai só da quebra de texto, memorizada no modelo (CacheTextos, por largura);
      os SEGMENTOS são montados apenas para os perfis da página exibida (antes:
      todos, a cada tecla).
      Devolve {Linhas, Paginas, Pagina, ItensNaPagina, SelecionadosForaDaPagina}.
    #>
    param($Modelo, $Plano, [int]$Largura = 80, [int]$Altura = 25, [string]$Mensagem = '')
    $sp = New-SegmentoTela ' ' 'Padrao'
    $larga = ($Largura -ge 100)
    $cab = New-Object System.Collections.ArrayList
    Add-LinhasQuebradas -Destino $cab -Prefixo @($sp) -Texto ('SELEÇÃO DE PERFIS — SEM BACKUP (regra v{0})' -f $Plano.VersaoRegra) -Cor 'Cyan' -Largura $Largura -Recuo 1
    Add-LinhasQuebradas -Destino $cab -Prefixo @($sp) -Texto ('Critério: uso local há {0} dias ou mais, OU há {1} dias ou mais com a conta FORA do AD comprovada. Referência UTC: {2}.' -f $Script:DiasSelecaoSemBackupLocal, $Script:DiasSelecaoSemBackupForaAD, $(if ($Plano.ReferenciaUtc) { ([datetime]$Plano.ReferenciaUtc).ToUniversalTime().ToString('yyyy-MM-dd HH:mm') } else { 'NÃO VIGENTE' })) -Cor 'Padrao' -Largura $Largura -Recuo 3
    Add-LinhasQuebradas -Destino $cab -Prefixo @($sp) -Texto 'SEM BACKUP · remove só o PERFIL local · nenhuma conta (local ou do AD) é removida' -Cor 'Yellow' -Largura $Largura -Recuo 3
    $c = $Plano.Contadores
    $selTodos = @(Get-ItensSelecionados -Modelo $Modelo)
    $vis = @(Get-ItensVisiveisSelecao -Modelo $Modelo)
    $statusAD = switch ("$($Plano.StatusConsultaAD)") { 'Completa' { 'AD completo' } 'Parcial' { 'AD PARCIAL' } 'Indisponivel' { 'AD indisponível' } default { 'AD não consultado' } }
    Add-LinhasQuebradas -Destino $cab -Prefixo @($sp) -Texto ('{0} listado(s) · {1} elegível(is) · {2} selecionado(s) · {3} bloqueado(s)/preservado(s) · omitidos: {4} administrador(es), {5} serviço(s), {6} sistema · {7}' -f `
        $c.Visiveis, $c.Elegiveis, $selTodos.Count, ($c.Visiveis - $c.Elegiveis), $c.OmitidosAdministrador, $c.OmitidosServico, $c.OmitidosSistema, $statusAD) -Cor 'Padrao' -Largura $Largura -Recuo 3
    if (-not $Modelo.Habilitada) {
        Add-LinhasQuebradas -Destino $cab -Prefixo @($sp) -Texto ('[SOMENTE AVALIAÇÃO] seleção bloqueada: {0}' -f ((@($Plano.MotivosAutorizacao) | Select-Object -First 3) -join ' / ')) -Cor 'Yellow' -Largura $Largura -Recuo 3
    }
    # colunas da tabela larga: # (4) · Sel (7) · Perfil (24+1) · Dias (5+2) · Último uso/fonte (17+1) · AD (16+1) · Motivo (resto)
    $wP = 24; $wU = 17; $wA = 16
    $fixo = 1 + 4 + 7 + ($wP + 1) + 7 + ($wU + 1) + ($wA + 1)
    $wM = [Math]::Max(12, ($Largura - 1) - $fixo)
    $wPe = [Math]::Max(10, ($Largura - 1) - 1 - 4 - 7 - 7)   # estreita: perfil na 1ª linha, dias à direita
    $recAd = if (($Largura - 1 - 12) -lt 12) { 3 } else { 12 }   # estreita: recuo das linhas "AD: ..." (janela minúscula: 3)
    $wAd = [Math]::Max(8, $Largura - 1 - $recAd)
    if ($larga) {
        Add-LinhaTela -Destino $cab -Segmentos @($sp, (New-SegmentoTela ('{0}{1}{2} {3}  {4} {5} {6}' -f (Format-CelulaTela '#' 4), (Format-CelulaTela 'Sel' 7), (Format-CelulaTela 'Perfil / autoridade' $wP), ('{0,5}' -f 'Dias'), (Format-CelulaTela 'Último uso/fonte' $wU), (Format-CelulaTela 'AD' $wA), 'Motivo / critério') 'DarkGray'))
    } else {
        Add-LinhaTela -Destino $cab -Segmentos @($sp, (New-SegmentoTela ('{0}{1}{2}{3}' -f (Format-CelulaTela '#' 4), (Format-CelulaTela 'Sel' 7), (Format-CelulaTela 'Perfil / autoridade' $wPe), ('{0,6}' -f 'Dias')) 'DarkGray'))
    }
    # 1) TEXTOS e ALTURA de cada perfil do filtro (só quebra de texto; nenhum segmento ainda), memorizados no modelo
    $cache = if ($Modelo.PSObject.Properties['CacheTextos'] -and $Modelo.CacheTextos -is [hashtable]) { $Modelo.CacheTextos } else { @{} }
    $textos = New-Object System.Collections.ArrayList
    foreach ($it in $vis) {
        $chaveCache = '{0}|{1}' -f $Largura, $it.Chave
        if ($cache.ContainsKey($chaveCache)) { [void]$textos.Add($cache[$chaveCache]); continue }
        $dias = if ($null -ne $it.DiasSemUsoLocal) { '{0}' -f [Math]::Floor([double]$it.DiasSemUsoLocal) } else { 's/prova' }
        $perfilTxt = '{0} · {1}' -f $it.Nome, $it.Autoridade
        $ult = if ($it.UltimoUsoLocalUtc) { '{0} {1}' -f ([datetime]$it.UltimoUsoLocalUtc).ToUniversalTime().ToString('yyyy-MM-dd'), (Get-FonteCurtaUsoLocal "$($it.FonteLocal)") } else { 'sem prova' }
        $ad = Get-TextoPresencaCurto -Item $it
        $motivo = if ($it.Elegivel) { $(if ($it.Ramo -eq 'Local364') { 'ELEGÍVEL: 364 dias ou mais' } else { 'ELEGÍVEL: 270 dias ou mais + fora do AD' }) + $(if ($it.Estado -eq 'NaoAutorizado') { ' — não autorizado: ' + (@($it.Motivos) | Select-Object -First 1) } else { '' }) }
                  else { (@($it.Motivos) | Select-Object -First 2) -join ' · ' }
        if (-not $motivo) { $motivo = 'fora dos critérios' }
        if ($larga) {
            $pL = @(Split-TextoPainel -Texto $perfilTxt -Largura $wP); $mL = @(Split-TextoPainel -Texto $motivo -Largura $wM)
            $alt = [Math]::Max($pL.Count, $mL.Count)
        } else {
            $pL = @(Split-TextoPainel -Texto $perfilTxt -Largura $wPe); $mL = @(Split-TextoPainel -Texto ('AD: {0} · último uso: {1} · {2}' -f $ad, $ult, $motivo) -Largura $wAd)
            if ($pL.Count -eq 0) { $pL = @('') }
            if ($mL.Count -eq 0) { $mL = @('') }
            $alt = $pL.Count + $mL.Count
        }
        $tx = [pscustomobject]@{ Item = $it; Dias = $dias; Ult = $ult; Ad = $ad; Perfil = $pL; Motivo = $mL; Altura = $alt }
        $cache[$chaveCache] = $tx
        [void]$textos.Add($tx)
    }
    # 2) SEGMENTOS de um perfil (só para os da página exibida)
    $montar = { param($tx, [System.Collections.ArrayList]$b)   # acrescenta as linhas do perfil em $b (sem devolver listas pelo pipeline)
        $it = $tx.Item
        $mk = Get-MarcadorSelecao -Modelo $Modelo -Item $it
        $corMk = switch ($mk) { '[x]' { 'Green' } '[bloq]' { 'Yellow' } default { 'Padrao' } }
        # cor só COMPLEMENTA o texto: fora do AD comprovado em verde, presença em erro/prazo em amarelo
        $corAd = switch ("$($it.EstadoAD)") { 'AusenteComprovado' { 'Green' } 'LocalConfirmada' { 'Green' } 'Erro' { 'Yellow' } 'Timeout' { 'Yellow' } default { 'Padrao' } }
        $num = New-SegmentoTela ('{0,3} ' -f $it.Numero) 'Cyan'
        $seg = New-SegmentoTela (Format-CelulaTela $mk 7) $corMk
        $pL = @($tx.Perfil); $mL = @($tx.Motivo)
        if ($larga) {
            for ($k = 0; $k -lt $tx.Altura; $k++) {
                $pc = if ($k -lt $pL.Count) { $pL[$k] } else { '' }
                $mc = if ($k -lt $mL.Count) { $mL[$k] } else { '' }
                # uma CÉLULA por segmento (perfil, dias, último uso, AD, motivo): a tela continua verificável por objeto
                if ($k -eq 0) {
                    Add-LinhaTela -Destino $b -Segmentos @($sp, $num, $seg, (New-SegmentoTela ((Format-CelulaTela $pc $wP) + ' ') 'Padrao'), (New-SegmentoTela (('{0,5}' -f $tx.Dias) + '  ') 'Padrao'),
                        (New-SegmentoTela ((Format-CelulaTela $tx.Ult $wU) + ' ') 'Padrao'), (New-SegmentoTela ((Format-CelulaTela $tx.Ad $wA) + ' ') $corAd), (New-SegmentoTela $mc 'Padrao'))
                } else {
                    Add-LinhaTela -Destino $b -Segmentos @($sp, (New-SegmentoTela (' ' * 11) 'Padrao'), (New-SegmentoTela ((Format-CelulaTela $pc $wP) + ' ') 'Padrao'), (New-SegmentoTela (' ' * (7 + $wU + 1 + $wA + 1)) 'Padrao'), (New-SegmentoTela $mc 'Padrao'))
                }
            }
        } else {
            Add-LinhaTela -Destino $b -Segmentos @($sp, $num, $seg, (New-SegmentoTela (Format-CelulaTela $pL[0] $wPe) 'Padrao'), (New-SegmentoTela ('{0,6}' -f $tx.Dias) 'Padrao'))
            for ($k = 1; $k -lt $pL.Count; $k++) { Add-LinhaTela -Destino $b -Segmentos @($sp, (New-SegmentoTela (' ' * 11) 'Padrao'), (New-SegmentoTela $pL[$k] 'Padrao')) }
            foreach ($q in $mL) { Add-LinhaTela -Destino $b -Segmentos @($sp, (New-SegmentoTela (' ' * ($recAd - 1)) 'Padrao'), (New-SegmentoTela $q 'Padrao')) }
        } }
    $rod = New-Object System.Collections.ArrayList
    $cmd = if ($Modelo.Habilitada) { '[n] [n,m] [a-b] marca/desmarca · T todos elegíveis · N nenhum · R pré-seleção · F filtro · P/A página · D n detalhes · U reconsultar · C plano · X cancela' }
           else { 'F filtro · P/A página · D n detalhes · U reconsultar · X volta (seleção bloqueada: só avaliação)' }
    Add-LinhasQuebradas -Destino $rod -Prefixo @($sp) -Texto $cmd -Cor 'Padrao' -Largura $Largura -Recuo 3
    if ($Mensagem) { Add-LinhasQuebradas -Destino $rod -Prefixo @($sp) -Texto $Mensagem -Cor 'Yellow' -Largura $Largura -Recuo 3 }
    $rotFiltro = $Script:RotulosFiltroSelecao["$($Modelo.Filtro)"]
    $txtPag = { param($Pg, $Tot, $Fora) 'Página {0}/{1} · filtro: {2} · {3} selecionado(s), {4} fora desta página · SEM BACKUP' -f $Pg, $Tot, $rotFiltro, $selTodos.Count, $Fora }
    $reserva = New-Object System.Collections.ArrayList
    Add-LinhasQuebradas -Destino $reserva -Prefixo @($sp) -Texto (& $txtPag 999 999 9999) -Cor 'Yellow' -Largura $Largura -Recuo 3
    $disp = [Math]::Max(3, ($Altura - 1) - $cab.Count - $rod.Count - $reserva.Count)
    # 3) páginas = listas de ÍNDICES; perfis inteiros por página (pela altura calculada)
    $paginas = New-Object System.Collections.ArrayList
    $atual = New-Object System.Collections.ArrayList; $acc = 0
    for ($i = 0; $i -lt $textos.Count; $i++) {
        $tam = [int]$textos[$i].Altura
        if ($atual.Count -gt 0 -and ($acc + $tam) -gt $disp) { [void]$paginas.Add(@($atual)); $atual = New-Object System.Collections.ArrayList; $acc = 0 }
        [void]$atual.Add($i); $acc += $tam
    }
    if ($atual.Count -gt 0 -or $paginas.Count -eq 0) { [void]$paginas.Add(@($atual)) }
    $pag = [Math]::Min([Math]::Max(0, [int]$Modelo.Pagina), $paginas.Count - 1)
    $itensPag = @(@($paginas[$pag]) | ForEach-Object { $vis[$_] })
    $chPag = @{}; foreach ($x in $itensPag) { $chPag["$($x.Chave)"] = $true }
    $foraPag = @($selTodos | Where-Object { -not $chPag.ContainsKey("$($_.Chave)") }).Count
    $linhas = New-Object System.Collections.ArrayList
    foreach ($x in $cab) { [void]$linhas.Add($x) }
    if ($vis.Count -eq 0) { Add-LinhasQuebradas -Destino $linhas -Prefixo @($sp) -Texto ('Nenhum perfil no filtro "{0}".' -f $rotFiltro) -Cor 'Padrao' -Largura $Largura -Recuo 3 }
    foreach ($i in @($paginas[$pag])) { & $montar $textos[$i] $linhas }
    Add-LinhasQuebradas -Destino $linhas -Prefixo @($sp) -Texto (& $txtPag ($pag + 1) $paginas.Count $foraPag) -Cor 'Yellow' -Largura $Largura -Recuo 3
    foreach ($x in $rod) { [void]$linhas.Add($x) }
    return [pscustomobject]@{ Linhas = @($linhas); Paginas = $paginas.Count; Pagina = $pag; ItensNaPagina = @($itensPag | ForEach-Object { $_.Numero }); SelecionadosForaDaPagina = $foraPag }
}

function Add-LinhasDetalheItemSelecao {
    <# PURA (7.9): detalhes de UM perfil — SID, caminho, fontes do inventário, uso local, presença (fonte, cobertura, idade), privilégio, decisão e todos os motivos. #>
    param([System.Collections.ArrayList]$Destino, $Item, [int]$Largura = 80)
    $sp = New-SegmentoTela ' ' 'Padrao'
    $p = $Item.PresencaAD
    $l = @(
        ('[{0}] {1} — {2}' -f $Item.Numero, $Item.Nome, $Item.Estado),
        ('SID: {0}' -f $(if ($Item.SID) { $Item.SID } else { 'sem SID (resíduo do inventário)' })),
        ('Caminho: {0} (inventário: {1}; fontes: {2})' -f $Item.Caminho, $Item.Inventario, (@($Item.FontesInventario) -join ', ')),
        ('Último uso local: {0} — fonte: {1} ({2}); dias: {3}. "Último uso" do perfil não é logon interativo confirmado.' -f $(if ($Item.UltimoUsoLocalUtc) { $Item.UltimoUsoLocalUtc } else { 'sem prova' }), $Item.FonteLocal, $Item.LocalEstado, $(if ($null -ne $Item.DiasSemUsoLocal) { [Math]::Round([double]$Item.DiasSemUsoLocal, 2) } else { 'n/d' })),
        ('Presença no AD: {0}' -f $(if ($p) { '{0} [{1}] — {2}; fonte: {3}; cobertura: {4}; idade: {5} s' -f $p.Estado, $p.Codigo, $p.Motivo, $p.Fonte, $p.Cobertura, $(if ($null -ne $p.IdadeSeg) { $p.IdadeSeg } else { 'n/d' }) } else { 'não avaliada' })),
        # 7.10 (F2) — a prova da presença/ausência: réplicas esperadas × que responderam
        $(if ($p -and $p.PSObject.Properties['Esperados'] -and @($p.Esperados).Count) { 'Réplicas graváveis: {0} esperada(s) ({1}); responderam: {2}{3}{4}' -f @($p.Esperados).Count, (@($p.Esperados) -join ', '), $(if (@($p.Respondentes).Count) { @($p.Respondentes) -join ', ' } else { 'nenhuma' }), $(if (@($p.Falhas).Count) { '; falhas: ' + (@($p.Falhas) -join '; ') } else { '' }), $(if ($p.Justificativa) { '. ' + $p.Justificativa } else { '' }) } else { $null }),
        ('Privilégio no AD: {0}' -f $(if ($Item.Privilegio) { '{0} [{1}] {2}' -f $(if ($Item.Privilegio.Privilegiada -eq $true) { 'PRIVILEGIADA' } elseif ($Item.Privilegio.Privilegiada -eq $false) { 'sem privilégio' } else { 'indeterminado' }), $Item.Privilegio.Codigo, $Item.Privilegio.Motivo } else { 'não se aplica / não consultado' })),
        ('Decisão: {0}' -f $Item.Explicacao)
    )
    foreach ($t in @($l | Where-Object { $_ })) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $t -Cor 'Padrao' -Largura $Largura -Recuo 3 }
    foreach ($m in @($Item.Motivos)) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela '  - ' 'Padrao')) -Texto "$m" -Cor 'Padrao' -Largura $Largura -Recuo 5 }
}

function Add-LinhasPlanoSelecao {
    <# PURA (7.9): plano FINAL da seleção — um bloco por perfil escolhido, quantidade, "SEM BACKUP" e o que NÃO acontece (contas preservadas). #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Itens = @(), [int]$Largura = 80, [bool]$Simulacao = $false)
    $sp = New-SegmentoTela ' ' 'Padrao'
    $it = @(@($Itens) | Where-Object { $_ })
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto ('{0} perfil(is) — SEM BACKUP{1}' -f $it.Count, $(if ($Simulacao) { ' — SIMULAÇÃO: nada será alterado' } else { '' })) -Cor 'Yellow' -Largura $Largura -Recuo 3
    foreach ($i in $it) {
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ('{0,3}. ' -f $i.Numero) 'Cyan')) -Texto ('{0} · {1} · {2} dia(s) sem uso local · AD: {3}' -f $i.Nome, $i.Autoridade, $(if ($null -ne $i.DiasSemUsoLocal) { [Math]::Floor([double]$i.DiasSemUsoLocal) } else { '?' }), (Get-TextoPresencaCurto -Item $i)) -Cor 'Padrao' -Largura $Largura -Recuo 8
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela '      ' 'Padrao')) -Texto ('SID {0} · {1} · critério: {2}' -f $i.SID, $i.Caminho, $(if ($i.Ramo -eq 'Local364') { '364 dias ou mais' } else { '270 dias ou mais + fora do AD comprovado' })) -Cor 'Padrao' -Largura $Largura -Recuo 8
    }
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Ação por alvo: remover SÓ o perfil local (pasta + ProfileList) pelo mecanismo do Windows. NÃO há backup, NÃO há Lixeira, nenhuma conta local ou do AD é removida e nenhum processo é encerrado. Cada alvo é revalidado (uso local, relógio, privilégio, sessão, processos, serviços, caminho/SID e presença no AD) imediatamente antes; divergência => alvo abortado.' -Cor 'Padrao' -Largura $Largura -Recuo 3
}

function Expand-ComandoSelecao {
    <#
      PURA (7.9): "3", "1,4", "2-6", "1,3-5" -> números (rótulos da tela). Inválido => vazio.
      7.10 (F4) — invólucro do parser ÚNICO (ConvertFrom-TextoSelecao): faixa
      invertida aceita, parte inválida anula a entrada; nunca lança (antes,
      "2147483648" estourava o [int]) e o laço nunca passa de Max.
    #>
    param([string]$Texto, [int]$Max)
    return @((ConvertFrom-TextoSelecao -Texto $Texto -Max $Max -AceitarInvertida -TudoOuNada).Numeros)
}

function Show-SeletorSemBackup {
    <#
      EFEITO (console; 7.9): seletor interativo. Devolve {Acao, Modelo, Plano}:
      Acao = Continuar (com itens marcados) | Cancelar. -Reavaliar é chamado
      pela tecla U (reconsulta; escolhas preservadas por chave). Sem seleção
      habilitada, só mostra (avaliação). Nada é removido aqui.
      ("continue" dentro de switch só sai do switch: o laço tem rótulo.)
      7.10.1 (M4) — -ModeloAnterior: a tela de antes de um REPLANEJAR; as
      escolhas do operador são mantidas por CHAVE (Merge-SelecaoReconsulta, a
      mesma regra da tecla U): o que ele desmarcou continua desmarcado, o que
      deixou de ser selecionável sai com mensagem. -Mensagem: o aviso da
      primeira tela (por que ela voltou).
    #>
    param($Plano, [bool]$Habilitada, [scriptblock]$Reavaliar = $null, $ModeloAnterior = $null, [string]$Mensagem = '')
    $msg = if ($Mensagem) { $Mensagem } else { $null }
    if ($ModeloAnterior) {
        $mg = Merge-SelecaoReconsulta -Modelo $ModeloAnterior -Itens @($Plano.Itens) -Habilitada $Habilitada
        $modelo = $mg.Modelo
        foreach ($x in $mg.Mensagens) { Write-Log ('Replanejamento: {0}' -f $x) 'AVISO' }
        if ($mg.Mensagens.Count) { $msg = (@(@($msg) + @(($mg.Mensagens | Select-Object -First 3) -join ' · ') + @($(if ($mg.Mensagens.Count -gt 3) { '(+{0}: ver log)' -f ($mg.Mensagens.Count - 3) }))) | Where-Object { $_ }) -join ' · ' }
    } else { $modelo = New-ModeloSelecao -Itens @($Plano.Itens) -Habilitada $Habilitada }
    :laco while ($true) {
        $dim = Get-DimensoesConsole
        $t = Add-LinhasSeletorSemBackup -Modelo $modelo -Plano $Plano -Largura $dim.Largura -Altura $dim.Altura -Mensagem $msg
        $modelo.Pagina = $t.Pagina
        $msg = $null
        if (-not $Silencioso) { try { Clear-Host } catch { <# host sem console (saída redirecionada): limpar a tela é só cosmético #> } }
        Write-LinhasTela -Linhas $t.Linhas
        $op = Read-OpcaoOperador '  Opção'
        # 7.11 — fim da entrada (EOF) cancela, como X: nada é confirmado nem removido (antes a tela se repetia sem fim)
        if ($null -eq $op) { Write-Log 'Seleção sem backup: fim da entrada do operador (EOF) — cancelada sem remover nada.' 'AVISO'; return [pscustomobject]@{ Acao = 'Cancelar'; Modelo = $modelo; Plano = $Plano } }
        switch -Regex ($op) {
            '^[Xx0]$' { Write-Log 'Seleção sem backup: cancelada/fechada pelo operador.' 'INFO'; return [pscustomobject]@{ Acao = 'Cancelar'; Modelo = $modelo; Plano = $Plano } }
            '^[Pp]$'  { if ($modelo.Pagina -lt $t.Paginas - 1) { $modelo.Pagina++ } ; continue laco }
            '^[Aa]$'  { if ($modelo.Pagina -gt 0) { $modelo.Pagina-- } ; continue laco }
            '^[Ff]$'  { $i = [Array]::IndexOf($Script:FiltrosSelecao, "$($modelo.Filtro)"); $modelo.Filtro = $Script:FiltrosSelecao[($i + 1) % $Script:FiltrosSelecao.Count]; $modelo.Pagina = 0; continue laco }
            '^[Dd]\s*[0-9]+$' {
                # 7.10 (F4) — número do detalhe sem estouro de [int]: fora de 1..itens => mensagem, seleção e página mantidas
                # 7.10.1 (M1) — só dígitos ASCII: "D３" não entra aqui e vira "entrada não aplicada" (antes \d/\D e o [long] lançava)
                $dig = ($op -replace '[^0-9]', '')
                $num = ConvertTo-InteiroNaFaixa -Texto $dig -Min 1 -Max ([Math]::Max(1, @($modelo.Itens).Count))
                $it = if ($null -ne $num) { @($modelo.Itens | Where-Object { $_.Numero -eq $num }) | Select-Object -First 1 } else { $null }
                if (-not $it) { $msg = ('[{0}] não existe (1–{1}).' -f $(if ($dig.Length -gt 14) { $dig.Substring(0, 14) + '…' } else { $dig }), @($modelo.Itens).Count); continue laco }
                $l = New-Object System.Collections.ArrayList
                Add-LinhasDetalheItemSelecao -Destino $l -Item $it -Largura $dim.Largura
                Show-LinhasPaginadas -Linhas $l -Titulo ('DETALHES — {0}' -f $it.Nome)
                continue laco
            }
            '^[Uu]$' {
                if (-not $Reavaliar) { $msg = 'Reconsulta indisponível.'; continue laco }
                $novoPlano = & $Reavaliar
                if (-not $novoPlano -or $novoPlano.Falha) { $msg = 'Reconsulta falhou: a seleção anterior foi mantida sem alteração.'; continue laco }
                $m = Merge-SelecaoReconsulta -Modelo $modelo -Itens @($novoPlano.Itens) -Habilitada ($Habilitada -and $novoPlano.Autorizada)
                $modelo = $m.Modelo; $Plano = $novoPlano
                foreach ($x in $m.Mensagens) { Write-Log ('Reconsulta: {0}' -f $x) 'AVISO' }
                $msg = if ($m.Mensagens.Count) { 'Reconsulta: ' + (($m.Mensagens | Select-Object -First 3) -join ' · ') + $(if ($m.Mensagens.Count -gt 3) { ' (+{0}: ver log)' -f ($m.Mensagens.Count - 3) } else { '' }) } else { 'Reconsulta concluída: nenhuma mudança na seleção.' }
                continue laco
            }
        }
        if (-not $modelo.Habilitada) { if ($op) { $msg = 'Seleção bloqueada nesta execução: só avaliação (X volta).' }; continue laco }
        switch -Regex ($op) {
            '^[Tt]$' { Set-SelecaoTodos -Modelo $modelo -Marcar $true; continue laco }
            '^[Nn]$' { Set-SelecaoTodos -Modelo $modelo -Marcar $false; continue laco }
            '^[Rr]$' { Reset-SelecaoAutomatica -Modelo $modelo; $msg = 'Pré-seleção automática restaurada.'; continue laco }
            '^[Cc]$' {
                $sel = @(Get-ItensSelecionados -Modelo $modelo)
                if ($sel.Count -eq 0) { $msg = 'Nenhum perfil marcado.'; continue laco }
                return [pscustomobject]@{ Acao = 'Continuar'; Modelo = $modelo; Plano = $Plano }
            }
            '^$' { continue laco }
            default {
                # 7.10 (F4) — parser ÚNICO e limitado: entrada inválida não muda seleção nem página e diz o porquê
                $pr = ConvertFrom-TextoSelecao -Texto $op -Max @($modelo.Itens).Count -AceitarInvertida -TudoOuNada
                if (-not $pr.Valido) { $msg = ('Entrada não aplicada: {0}. Seleção e página mantidas.' -f $pr.Mensagem); continue laco }
                $r = @(Set-ItemSelecao -Modelo $modelo -Numeros @($pr.Numeros))
                $partesMsg = @(@($r | Select-Object -First 2) + @($pr.Avisos | Select-Object -First 1)) | Where-Object { $_ }
                if ($partesMsg.Count) { $msg = $partesMsg -join ' · ' }
                foreach ($x in $r) { Write-Log ('Seleção sem backup: {0}' -f $x) 'SKIP' -SemConsole }
            }
        }
    }
}

function Test-IdentidadeSelecaoInalterada {
    <#
      EFEITO (leitura; 7.9): antes da confirmação — cada alvo ainda tem o MESMO
      SID no MESMO caminho no provedor de perfis. Qualquer mudança (perfil
      sumiu, caminho mudou) => replanejar (nada é executado).
    #>
    param([object[]]$Itens = @())
    $mud = New-Object System.Collections.ArrayList
    foreach ($i in @($Itens)) {
        $p = $null
        try { $p = Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$($i.SID)'" -ErrorAction Stop } catch { [void]$mud.Add(('{0}: perfil não pôde ser relido ({1})' -f $i.Nome, (Get-ErroDescricao $_))); continue }
        if (-not $p) { [void]$mud.Add(('{0}: o perfil não existe mais' -f $i.Nome)); continue }
        if ((ConvertTo-CaminhoCanonicoPerfil $p.LocalPath) -ne (ConvertTo-CaminhoCanonicoPerfil $i.Caminho)) { [void]$mud.Add(('{0}: o caminho mudou ({1})' -f $i.Nome, $p.LocalPath)) }
    }
    return @($mud)
}

function Confirm-SelecaoSemBackup {
    <#
      EFEITO (console; 7.9): plano final e confirmação EXATA "EXCLUIR <n>" (n = a
      quantidade selecionada). Simulação: mostra o plano e segue sem alterar
      nada. Identidade/caminho mudou desde a seleção => 'Replanejar'. Sem
      operador presente: 'Cancelado'. Devolve Confirmado | Cancelado | Replanejar.
    #>
    param([object[]]$Selecionados = @())
    $sel = @(@($Selecionados) | Where-Object { $_ })
    if ($sel.Count -eq 0) { return 'Cancelado' }
    if (($Silencioso -or $NaoPausar) -and -not $Script:Estado.Simulacao) {
        Write-Log 'Confirmação da seleção sem backup sem operador presente — recusada.' 'SKIP'
        return 'Cancelado'
    }
    $mud = @(Test-IdentidadeSelecaoInalterada -Itens $sel)
    if ($mud.Count) { foreach ($x in $mud) { Write-Log ('Replanejar: {0}' -f $x) 'AVISO' }; return 'Replanejar' }
    $dim = Get-DimensoesConsole
    $l = New-Object System.Collections.ArrayList
    Add-LinhasPlanoSelecao -Destino $l -Itens $sel -Largura $dim.Largura -Simulacao ([bool]$Script:Estado.Simulacao)
    if (-not $Silencioso) { try { Clear-Host } catch { <# host sem console (saída redirecionada): limpar a tela é só cosmético #> } }
    Show-LinhasPaginadas -Linhas $l -Titulo 'PLANO FINAL — SELEÇÃO SEM BACKUP — CONFIRA ANTES DE CONFIRMAR'
    if ($Script:Estado.Simulacao) {
        if (-not $NaoPausar -and -not $Silencioso) { Read-Host '  ENTER para continuar a simulação' | Out-Null }
        return 'Confirmado'
    }
    Write-Host '  Operação IRREVERSÍVEL e SEM BACKUP. Não há desfazer.' -ForegroundColor Red
    $esperado = 'EXCLUIR {0}' -f $sel.Count
    $resp = Read-Host ("  Digite exatamente '{0}' para confirmar (ENTER cancela)" -f $esperado)
    if ("$resp".Trim() -cne $esperado) { Write-Log 'Seleção sem backup: confirmação final não concedida — nada foi alterado.' 'OK'; return 'Cancelado' }
    Write-Log ('Confirmação explícita recebida: {0} perfil(is) SEM BACKUP.' -f $sel.Count) 'INFO'
    return 'Confirmado'
}
