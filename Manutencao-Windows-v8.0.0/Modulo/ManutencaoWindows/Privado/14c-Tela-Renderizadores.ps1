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
      7.3.1 — referência visual do usuário: moldura "=" com a FAIXA central e, abaixo, "PC: <computador> · Windows ·
      IP · privilégio" com a versão à direita (ou na linha seguinte). Sem Faixa (nível 4; modelos antigos) ou faixa mais
      larga que a janela: título simples. Identidade, contexto e alertas sempre; assinatura inalterada.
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
    if ($UmaLinha) {
        # título (já com a versão curta) e os campos (computador e PRIVILÉGIO nunca somem)
        $blocosUma = @(,@(New-SegmentoTela ('{0} {1}' -f $tit, $ver) 'Cyan'))
        # rc8 — o IP (campo Opcional) sai só nesta linha única do nível mais compacto; continua na opção 7
        if ($privCampos) { $blocosUma += @($Modelo.Campos | Select-Object -Skip 1 | Where-Object { -not ($_.PSObject.Properties['Opcional'] -and $_.Opcional) } | ForEach-Object { ,@(New-SegmentoTela $_.Texto $(if ($_.Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $_.Nivel })) }) }
        else { $blocosUma += ,@(New-SegmentoTela $Modelo.Computador 'Padrao') }
        if ($modoTit) { $blocosUma += ,@(New-SegmentoTela $modoTit 'Padrao') }   # 7.10
        Add-LinhaFluida -Destino $Destino -Blocos $blocosUma -Largura $Largura -Separador ' · '
    } else {
        # 7.3.1 — "PC: <computador>" abre os campos (só no modelo atual: Windows, computador, [IP], privilégio); modelo antigo: ordem original
        $cps = @($Modelo.Campos)
        $comPC = $privCampos -and $cps.Count -ge 2
        $ordem = if ($comPC) { @($cps[1], $cps[0]) + @($cps | Select-Object -Skip 2) } else { $cps }
        $blocosCampos = @(for ($k = 0; $k -lt $ordem.Count; $k++) {
            $corC = if ($ordem[$k].Nivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $ordem[$k].Nivel }
            if ($k -eq 0 -and $comPC) { ,@((New-SegmentoTela 'PC: ' 'Padrao'), (New-SegmentoTela $ordem[$k].Texto $corC)) } else { ,@(New-SegmentoTela $ordem[$k].Texto $corC) } })
        $faixa = if ($Modelo.PSObject.Properties['Faixa'] -and $Modelo.Faixa) { "$($Modelo.Faixa)" } else { '' }
        if ($faixa -and (2 + (Get-LarguraExibicao $faixa)) -le ($Largura - 1)) {
            Add-LinhaMoldura -Destino $Destino -Largura $Largura
            $esq = [int][Math]::Max(1, [Math]::Floor((($Largura - 1) - (Get-LarguraExibicao $faixa)) / 2))
            Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela (' ' * $esq) 'Padrao'), (New-SegmentoTela $faixa 'Cyan'))
            Add-LinhaMoldura -Destino $Destino -Largura $Largura
            $tamCampos = 1 + (@($blocosCampos | ForEach-Object { Get-LarguraExibicao (Get-TextoLinhaTela $_) }) | Measure-Object -Sum).Sum + 3 * [Math]::Max(0, $blocosCampos.Count - 1)
            $vao = ($Largura - 1) - $tamCampos - (Get-LarguraExibicao $dir)
            if ($vao -ge 2) {
                $segs = @(New-SegmentoTela ' ' 'Padrao'); for ($k = 0; $k -lt $blocosCampos.Count; $k++) { if ($k -gt 0) { $segs += New-SegmentoTela ' · ' 'Padrao' }; $segs += @($blocosCampos[$k]) }
                Add-LinhaTela -Destino $Destino -Segmentos ($segs + @((New-SegmentoTela (' ' * $vao) 'Padrao'), (New-SegmentoTela $dir 'Padrao')))
            } else {
                Add-LinhaFluida -Destino $Destino -Blocos $blocosCampos -Largura $Largura -Separador ' · '
                Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $dir -Cor 'Padrao' -Largura $Largura -Recuo 1
            }
        } else {
            $livre = ($Largura - 1) - 1 - $tit.Length - $dir.Length
            if ($livre -ge 2) {
                Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela ' ' 'Padrao'), (New-SegmentoTela $tit 'Cyan'), (New-SegmentoTela (' ' * $livre) 'Padrao'), (New-SegmentoTela $dir 'Padrao'))
            } else {
                Add-LinhaFluida -Destino $Destino -Blocos @(,@(New-SegmentoTela $tit 'Cyan'), ,@(New-SegmentoTela $dir 'Padrao')) -Largura $Largura -Separador ' '
            }
            Add-LinhaFluida -Destino $Destino -Blocos $blocosCampos -Largura $Largura -Separador ' · '   # 7.8 — campos; 7.3.1 — "PC: <computador>" primeiro
        }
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
    # 7.8 — forma completa; sem espaço, a média (mesma consulta e validade, sem "somente leitura")
    # rc7/7.8 — título à esquerda, consulta alinhada à direita; 7.3.1 — título de seção "--- SEGURANÇA DO DISPOSITIVO ---"
    Add-LinhaTituloSecao -Destino $Destino -Titulo $Modelo.Titulo -Direita "$($Modelo.Status)" -DireitaMedia $(if ($Modelo.PSObject.Properties['StatusMedio']) { "$($Modelo.StatusMedio)" } else { '' }) `
                         -CorDireita $(if ($Modelo.StatusNivel -eq 'Neutro') { 'Padrao' } else { $corSt }) -Largura $Largura
    # rc3 — janela estreita (menos de 12 colunas para o texto depois do prefixo
    # de 31): marcador e rótulo sem preenchimento numa linha, texto abaixo.
    # 7.3.1 — itens com recuo 2 (um a mais que o título da seção), como na referência visual
    $estreito = (($util - 31) -lt 12)
    $lista = @($Modelo.Itens); if (-not $SemComplementares) { $lista += @($Modelo.Complementares) }
    foreach ($i in $lista) {
        $cor = Get-CorNivel $i.Nivel
        $corTxt = switch ($i.Nivel) { 'Conforme' { 'Padrao' } 'Info' { 'Padrao' } 'NaoConsultado' { 'Padrao' } 'Anterior' { 'Padrao' } default { $cor } }
        if ($estreito) {
            Add-LinhaFluida -Destino $Destino -Blocos @(,@(New-SegmentoTela "$($i.Rotulo)" 'Padrao'), ,@(New-SegmentoTela "$($i.Marcador)" $cor)) -Largura $Largura -Separador ' ' -Recuo 2   # 7.8 — item, depois o estado
            Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '    ' 'Padrao') -Texto $i.Texto -Cor $corTxt -Largura $Largura -Recuo 4
            continue
        }
        # 7.8 — colunas da proposta: item | marcador | estado (antes marcador | item | estado), mais largas a partir de 100 colunas
        $wM = if ($Largura -ge 100) { 12 } else { 10 }; $wR = if ($Largura -ge 100) { 20 } else { 17 }
        $pref = @((New-SegmentoTela '  ' 'Padrao'), (New-SegmentoTela ("$($i.Rotulo)".PadRight($wR)) 'Padrao'), (New-SegmentoTela ' ' 'Padrao'),
                  (New-SegmentoTela ("$($i.Marcador)".PadRight($wM)) $cor), (New-SegmentoTela ' ' 'Padrao'))
        # A consulta e seu atalho já estão no título/rodapé; não repetir a
        # mesma dica nas três fontes sem dado. Alertas e dados antigos ficam.
        $textoEstado = if ($i.Nivel -eq 'NaoConsultado' -and "$($i.Texto)" -eq 'Não consultado — opção 7') { 'Não consultado' } else { "$($i.Texto)" }
        Add-LinhasQuebradas -Destino $Destino -Prefixo $pref -Texto $textoEstado -Cor $corTxt -Largura $Largura
    }
    # 7.8 — a dica "opção 7" foi para o rodapé da proposta ("Diagnóstico e evidências completos: opção 7 · Log: …");
    # -SemDica continua aceito (compatibilidade) e a Dica segue no modelo
}

function Add-LinhasCabecalhoProposta {
    <#
      PURA (7.3.5): cabeçalho no estilo da PROPOSTA VISUAL do usuário (topo de Proposta-painel-principal.svg):
      "Manutenção Windows" (ciano) à esquerda e "v<versão> · Interface · Modo" (cinza) na margem direita (sem espaço:
      na linha de baixo); "Windows 11 | PC | IP | privilégio"; conta e contexto em CINZA, rótulo e valor, salvo alerta
      (amarelo); [SIMULADO] e configuração inválida em linhas próprias. -Compacto: rótulos curtos no contexto, sem o
      bloco redundante; -UmaLinha: título, versão, campos (sem o IP) e modo numa linha fluida; -ComLog: "Log: <nome>".
      Identidade, privilégio e alertas NUNCA são omitidos. O "•" da imagem é "·": existe nas páginas de código do
      console (o "•" não) e o recurso ASCII o troca por "|".
    #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [int]$Largura = 80, [switch]$Compacto, [switch]$UmaLinha, [switch]$ComLog)
    $util = $Largura - 1; $sp = New-SegmentoTela ' ' 'Padrao'; $cz = 'DarkGray'
    $cor = { param($N, $Base = 'Padrao') if ("$N" -in @('Info', 'NaoConsultado', 'Neutro', '')) { $Base } else { Get-CorNivel $N } }
    $tit = "$($Modelo.Titulo)"; $ver = "$($Modelo.Versao)"
    $dir = (@($ver, "$($Modelo.InterfaceTexto)", "$($Modelo.ModoTexto)") | Where-Object { $_ }) -join ' · '
    $campos = New-Object System.Collections.ArrayList
    foreach ($c in @($Modelo.Campos)) { if ($c -and -not ($UmaLinha -and $c.PSObject.Properties['Opcional'] -and $c.Opcional)) { [void]$campos.Add(@(New-SegmentoTela "$($c.Texto)" (& $cor $c.Nivel))) } }
    if ($UmaLinha) {
        $bl = New-Object System.Collections.ArrayList
        [void]$bl.Add(@((New-SegmentoTela $tit 'Cyan'), (New-SegmentoTela (' ' + $ver) $cz))); foreach ($c in $campos) { [void]$bl.Add($c) }
        if ("$($Modelo.ModoTexto)") { [void]$bl.Add(@(New-SegmentoTela "$($Modelo.ModoTexto)" $cz)) }
        Add-LinhaFluida -Destino $Destino -Blocos @($bl) -Largura $Largura -Separador ' | '
    } else {
        $vao = $util - 1 - (Get-LarguraExibicao $tit) - (Get-LarguraExibicao $dir)
        if ($vao -ge 2) { Add-LinhaTela -Destino $Destino -Segmentos @($sp, (New-SegmentoTela $tit 'Cyan'), (New-SegmentoTela (' ' * $vao) 'Padrao'), (New-SegmentoTela $dir $cz)) }
        else {
            Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $tit -Cor 'Cyan' -Largura $Largura -Recuo 1
            $ld = Get-LarguraExibicao $dir
            if ((1 + $ld) -le $util) { Add-LinhaTela -Destino $Destino -Segmentos @((New-SegmentoTela (' ' * ($util - $ld)) 'Padrao'), (New-SegmentoTela $dir $cz)) }
            else { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '   ' 'Padrao') -Texto $dir -Cor $cz -Largura $Largura -Recuo 3 }
        }
        Add-LinhaFluida -Destino $Destino -Blocos @($campos) -Largura $Largura -Separador ' | '
    }
    # conta: numa linha se couber; senão o rótulo (quebrado, se preciso) e a conta INTEIRA abaixo — partida só se não couber numa linha
    foreach ($ln in @($Modelo.Identidade)) {
        if (-not $ln) { continue }
        $rot = "$($ln.Rotulo)"; $val = "$($ln.Valor)"; $cv = & $cor $ln.Nivel $cz
        if ((2 + (Get-LarguraExibicao $rot) + (Get-LarguraExibicao $val)) -le $util) { Add-LinhaTela -Destino $Destino -Segmentos @($sp, (New-SegmentoTela ($rot + ' ') $cz), (New-SegmentoTela $val $cv)); continue }
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $rot -Cor $cz -Largura $Largura -Recuo 1
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '   ' 'Padrao') -Texto $val -Cor $cv -Largura $Largura -Recuo 3
    }
    $ctx = @(@(if ($Modelo.PSObject.Properties['Contexto']) { @($Modelo.Contexto) }) | Where-Object { $_ -and -not ($Compacto -and $_.Redundante -eq $true) })
    if ($ctx.Count) {
        $monta = { param([bool]$Curto) $r = New-Object System.Collections.ArrayList
            foreach ($b in $ctx) { [void]$r.Add(@((New-SegmentoTela ('{0} ' -f $(if ($Curto) { $b.RotuloCurto } else { $b.Rotulo })) $cz), (New-SegmentoTela "$($b.Valor)" (& $cor $b.Nivel $cz)))) }
            , $r }
        $cpl = & $monta $false
        $tam = 1 + (@($cpl | ForEach-Object { Get-LarguraExibicao (Get-TextoLinhaTela $_) }) | Measure-Object -Sum).Sum + 3 * ($cpl.Count - 1)
        # (atribuição direta: um "if" que devolve a lista desembrulha um bloco SÓ nos seus segmentos — "Rótulo:  | valor")
        $usa = $cpl; if (-not ($tam -le $util -or (-not $Compacto -and $Largura -ge 100))) { $usa = & $monta $true }
        Add-LinhaFluida -Destino $Destino -Blocos @($usa) -Largura $Largura -Separador ' | '
    }
    foreach ($a in @($Modelo.Marcas) + @($Modelo.Avisos)) { if ($a) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $a.Texto -Cor (Get-CorNivel $a.Nivel) -Largura $Largura -Recuo 3 } }
    if ($ComLog) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $(if ($Modelo.LogNome) { 'Log: {0}' -f $Modelo.LogNome } else { 'Log: indisponível' }) -Cor $cz -Largura $Largura -Recuo 3 }
}

function Add-LinhasBlocoSeguranca {
    <#
      PURA (7.3.5): bloco "Segurança do sistema" do cabeçalho da tela principal, como na proposta visual: título
      (ciano) e, na margem direita, a situação da consulta — "Última consulta: HH:mm · há N min; válida até HH:mm"
      (cinza) ou, em amarelo, INCOMPLETA, ANTIGA e FALHOU (dado velho nunca parece recente); itens "[marcador] rótulo
      estado", o marcador na cor do nível e o estado de alerta na mesma cor; a dica da opção 7 em cinza. -AgoraUtc
      (relógio ATUAL, de quem chama): o horário da coleta e a validade (também no estado FALHOU) vêm da idade MONOTÔNICA sobre ele, coerentes
      com o relógio mesmo depois de um ajuste de hora (opção 8). -SemDica; -SoAlertas: disco e data/hora só com
      alerta; -UmaLinha: título, situação curta e os itens abreviados numa linha fluida. Só lê o modelo.
    #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [int]$Largura = 80, $AgoraUtc = $null, [switch]$SemDica, [switch]$SoAlertas, [switch]$UmaLinha)
    $util = $Largura - 1; $sp = New-SegmentoTela ' ' 'Padrao'; $cz = 'DarkGray'; $alerta = @('Atencao', 'Pendente', 'Falha', 'SemDado')
    $tit = "$($Modelo.Titulo)"; $idade = $Modelo.IdadeSeg
    $col = if ($null -ne $AgoraUtc -and $null -ne $idade) { ([datetime]$AgoraUtc).AddSeconds(-[double]$idade) } elseif ($Modelo.ColetadoEmUtc) { [datetime]$Modelo.ColetadoEmUtc } else { $null }
    $hh = { param($U, [switch]$Data) if ($null -eq $U) { return 'horário desconhecido' }; $x = ([datetime]$U).ToLocalTime(); if ($Data) { $x.ToString('dd/MM HH:mm') } else { $x.ToString('HH:mm') } }
    $it = if ($null -ne $idade) { Format-IdadeTexto ([double]$idade) } else { 'idade desconhecida' }
    switch ("$($Modelo.Estado)") {
        'Recente'       { $d = @(('Última consulta: {0} · {1}; válida até {2}' -f (& $hh $col), $it, (& $hh $(if ($col) { $col.AddSeconds($Script:PainelCacheAntigoSeg) }))), ('Última consulta: {0} · {1}' -f (& $hh $col), $it), $it); $cd = $cz }
        'Incompleta'    { $d = @(('Última consulta: {0} · {1} · INCOMPLETA' -f (& $hh $col), $it), ('Última consulta: {0} · INCOMPLETA' -f (& $hh $col)), ('INCOMPLETA, {0}' -f $it)); $cd = 'Yellow' }
        'Antiga'        { $d = @(('Consulta ANTIGA: {0} ({1}) — use a opção 7' -f (& $hh $col -Data), $it), ('Consulta ANTIGA: {0}' -f (& $hh $col -Data)), ('ANTIGA, {0}' -f $it)); $cd = 'Yellow' }
        'NaoConsultado' { $d = @("$($Modelo.Status)", 'Não consultado — use a opção 7', 'não consultado'); $cd = $cz }
        # FALHOU: a data dos dados também pela idade monotônica; o horário da tentativa (relógio de parede) fica na opção 7
        'FalhaAtualizacao' { $d = @(('Atualização FALHOU — dados de {0} ({1}) — use a opção 7' -f (& $hh $col -Data), $it), ('Atualização FALHOU — dados de {0}' -f (& $hh $col -Data)), ('atualização FALHOU, {0}' -f $it)); $cd = 'Yellow' }
        'FalhaSemDados' { $d = @('Consulta FALHOU — sem dados — use a opção 7', 'Consulta FALHOU — sem dados', 'consulta FALHOU'); $cd = 'Yellow' }
        default         { $d = @("$($Modelo.Status)", "$($Modelo.StatusMedio)", "$($Modelo.StatusCurto)"); $cd = 'Yellow' }
    }
    $lista = New-Object System.Collections.ArrayList
    foreach ($i in @($Modelo.Itens)) { if ($i) { [void]$lista.Add($i) } }
    foreach ($i in @($Modelo.Complementares)) { if ($i -and (-not $SoAlertas -or "$($i.Nivel)" -in $alerta)) { [void]$lista.Add($i) } }
    if ($UmaLinha) {
        $ab = @{ TPM = 'TPM'; SecureBoot = 'Secure Boot'; CertificadosUEFI = 'UEFI'; Relogio = 'Hora' }
        $bl = New-Object System.Collections.ArrayList
        [void]$bl.Add(@((New-SegmentoTela $tit 'Cyan'), (New-SegmentoTela (' ({0}):' -f $d[2]) $cd)))
        foreach ($i in $lista) { [void]$bl.Add(@((New-SegmentoTela ('{0} ' -f $(if ($ab.ContainsKey("$($i.Chave)")) { $ab["$($i.Chave)"] } else { "$($i.Rotulo)" })) 'Padrao'), (New-SegmentoTela "$($i.Marcador)" (Get-CorNivel $i.Nivel)))) }
        Add-LinhaFluida -Destino $Destino -Blocos @($bl) -Largura $Largura -Separador '  '
        return
    }
    $lt = Get-LarguraExibicao $tit; $pos = $null
    foreach ($x in @($d[0], $d[1])) { if ($x -and (1 + $lt + 2 + (Get-LarguraExibicao $x)) -le $util) { $pos = $x; break } }
    if ($pos) { Add-LinhaTela -Destino $Destino -Segmentos @($sp, (New-SegmentoTela $tit 'Cyan'), (New-SegmentoTela (' ' * ($util - 1 - $lt - (Get-LarguraExibicao $pos))) 'Padrao'), (New-SegmentoTela $pos $cd)) }
    else {
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $tit -Cor 'Cyan' -Largura $Largura -Recuo 1
        $abx = $d[0]; if ((3 + (Get-LarguraExibicao $abx)) -gt $util -and $d[1]) { $abx = $d[1] }
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '   ' 'Padrao') -Texto $abx -Cor $cd -Largura $Largura -Recuo 3
    }
    $wM = if ($Largura -ge 100) { 12 } else { 10 }; $wR = if ($Largura -ge 100) { 20 } else { 17 }
    $estreito = (($util - (3 + $wM + $wR)) -lt 12)
    foreach ($i in $lista) {
        $c = Get-CorNivel $i.Nivel; $ct = if ("$($i.Nivel)" -in $alerta) { $c } else { 'Padrao' }
        $tx = if ("$($i.Nivel)" -eq 'NaoConsultado' -and "$($i.Texto)" -like 'Não consultado — opção 7*') { 'Não consultado' } else { "$($i.Texto)" }
        if ($estreito) {
            Add-LinhaFluida -Destino $Destino -Blocos @(@(New-SegmentoTela "$($i.Marcador)" $c), @(New-SegmentoTela "$($i.Rotulo)" 'Padrao')) -Largura $Largura -Separador ' ' -Recuo 1
            Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '    ' 'Padrao') -Texto $tx -Cor $ct -Largura $Largura -Recuo 4
            continue
        }
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ("$($i.Marcador)".PadRight($wM)) $c), $sp, (New-SegmentoTela ("$($i.Rotulo)".PadRight($wR)) 'Padrao'), $sp) -Texto $tx -Cor $ct -Largura $Largura
    }
    if (-not $SemDica -and "$($Modelo.Dica)") { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto "$($Modelo.Dica)" -Cor $cz -Largura $Largura -Recuo 1 }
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
    # 7.3.1 — título de seção "--- POLÍTICAS DE PERFIS ---" (referência visual), modo à direita; regras com recuo 2
    Add-LinhaTituloSecao -Destino $Destino -Titulo $tit -Direita $modo -CorDireita $corModo -Largura $Largura
    $sp2 = New-SegmentoTela '  ' 'Padrao'
    if ($Compacto) {
        $txt = (@($Modelo.Linhas) | ForEach-Object { '{0}: {1}{2}' -f $_.Rotulo, $(if ($_.SemBackup) { 'SEM BACKUP' } else { 'backup obrigatório' }), $(if ($_.Chave -eq 'CliRmm') { ' (só CLI/RMM)' } elseif ($_.Chave -eq 'Local365') { ' (precede)' } else { '' }) }) -join ' · '
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp2) -Texto $txt -Cor 'Padrao' -Largura $Largura -Recuo 4
    } else {
        # 7.8 — colunas da proposta: regra | backup | nota; o marcador da regra vem depois, se couber
        $wR = 18; $wBk = 20
        $notaCabe = ((2 + $wR + $wBk + [int](@(@($Modelo.Linhas) | ForEach-Object { "$($_.Extra)".Length }) | Measure-Object -Maximum).Maximum) -le $util)
        $wB = if ($notaCabe) { $wBk + [int](@(@($Modelo.Linhas) | ForEach-Object { "$($_.Extra)".Length }) | Measure-Object -Maximum).Maximum } else { [int](@(@($Modelo.Linhas) | ForEach-Object { "$($_.Backup)".Length }) | Measure-Object -Maximum).Maximum }
        foreach ($l in @($Modelo.Linhas)) {
            $bk = if ($notaCabe) { '{0}{1}' -f "$($l.Backup)".PadRight($wBk), $l.Extra } else { "$($l.Backup)" }
            $segs = @($sp2, (New-SegmentoTela ("$($l.Rotulo)".PadRight($wR)) 'Padrao'), (New-SegmentoTela $(if ($notaCabe) { "$($l.Backup)".PadRight($wBk) } else { "$($l.Backup)" }) $(if ($l.SemBackup) { 'Yellow' } else { 'Padrao' })))
            if ($notaCabe -and $l.Extra) { $segs += New-SegmentoTela "$($l.Extra)" 'Padrao' }
            if ((2 + $wR + $wB + 2 + $l.Marcador.Length) -le $util) {
                $segs += New-SegmentoTela (' ' * ($wB - $bk.Length + 2)) 'Padrao'
                $segs += New-SegmentoTela $l.Marcador $(if ($l.Habilitada) { Get-CorNivel 'Atencao' } else { 'Padrao' })
                $pos = 2 + $wR + $wB + 2 + $l.Marcador.Length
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
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp2) -Texto "$($Modelo.Resumo)" -Cor $(if ($Modelo.ResumoNivel -eq 'Info') { 'Padrao' } else { Get-CorNivel $Modelo.ResumoNivel }) -Largura $Largura -Recuo 4
    }
}

function Add-CelulasItemMenu {
    <#
      PURA: células (linhas de uma coluna) de uma opção: número, rótulo, [ADM] e
      nota de bloqueio. rc3: a nota usa o texto completo quando cabe, senão o
      curto; só quebra se nem o curto couber (janela estreita), sempre com a
      continuação alinhada sob o texto da nota.
      7.3.1 — referência visual: " [ 1] Rótulo"; continuação, descrição e nota sob o rótulo; número e rótulo na cor de
      leitura (ciano só nos títulos). Célula estreita (< 16 colunas para o rótulo): continuações com recuo 2, para que o
      maior rótulo crítico indivisível ("próximo início", 14) nunca seja partido.
    #>
    param([System.Collections.ArrayList]$Destino, $Item, [bool]$SemAdm, [int]$Largura, [bool]$NotaNaLinha, [bool]$ComDescricao = $false)
    $num = Format-NumeroOpcaoTela $Item.Numero
    $rec = 2 + $num.Length                      # " [ 1] " — coluna em que o rótulo começa
    $recDemais = if (($Largura - $rec) -lt 16) { 2 } else { $rec }
    $tag = if ($Item.RequerAdm -and $SemAdm) { ' [ADM]' } else { '' }
    # rc3 — [ADM] que não cabe ao lado do rótulo vai para uma linha própria; rc7 — o limite considera o maior rótulo
    # crítico indivisível ("próximo início", 14), que com a etiqueta ao lado seria partido em janelas de 25 colunas
    $tagSeparada = ($tag -and (($Largura - $rec - $tag.Length) -lt 16))
    $partes = @(Split-TextoPainel -Texto $Item.Texto -Largura ([Math]::Max(8, $Largura - $rec - $(if ($tagSeparada) { 0 } else { $tag.Length }))) `
                                  -LarguraDemais ([Math]::Max(8, $Largura - $recDemais - $(if ($tagSeparada) { 0 } else { $tag.Length }))))
    $celulas = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $partes.Count; $i++) {
        $segs = New-Object System.Collections.ArrayList
        if ($i -eq 0) { [void]$segs.Add((New-SegmentoTela ' ' 'Padrao')); [void]$segs.Add((New-SegmentoTela $num 'Padrao')); [void]$segs.Add((New-SegmentoTela ' ' 'Padrao')) }
        else { [void]$segs.Add((New-SegmentoTela (' ' * $recDemais) 'Padrao')) }
        [void]$segs.Add((New-SegmentoTela $partes[$i] 'Padrao'))
        if ($i -eq $partes.Count - 1 -and $tag -and -not $tagSeparada) { [void]$segs.Add((New-SegmentoTela $tag 'Yellow')) }
        [void]$celulas.Add($segs)
    }
    if ($tagSeparada) { $s = New-Object System.Collections.ArrayList; [void]$s.Add((New-SegmentoTela (' ' * $recDemais) 'Padrao')); [void]$s.Add((New-SegmentoTela $tag.Trim() 'Yellow')); [void]$celulas.Add($s) }
    # 7.8 — subtítulo da proposta (cor do tema: contraste garantido), recuado sob o rótulo
    if ($ComDescricao -and $Item.PSObject.Properties['Descricao'] -and "$($Item.Descricao)") {
        foreach ($pd in @(Split-TextoPainel -Texto "$($Item.Descricao)" -Largura ([Math]::Max(8, $Largura - $recDemais)))) { $s = New-Object System.Collections.ArrayList; [void]$s.Add((New-SegmentoTela (' ' * $recDemais) 'Padrao')); [void]$s.Add((New-SegmentoTela $pd 'Padrao')); [void]$celulas.Add($s) }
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
            # 7.10 — o recuo encolhe quando o marcador não caberia com ele (ex.: "[SÓ AVALIAÇÃO]" a 20 colunas):
            # o marcador nunca é cortado e a linha nunca passa da largura. 7.3.1 — recuo base = o do rótulo
            $ind = $recDemais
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
    <#
      PURA: menu técnico em duas colunas agrupadas (-DuasColunas) ou uma coluna. 7.3.1 — referência visual: "--- TÍTULO ---" por
      grupo, opções " [ n] Rótulo", linha em branco entre grupos e antes do "[ 0] Sair" (-SemEspacos tira as duas); em duas
      colunas cada grupo vai para o lado da sua Coluna (sem Coluna, alternados como antes).
    #>
    param([System.Collections.ArrayList]$Destino, $Modelo, [int]$Largura = 80, [switch]$DuasColunas, [switch]$NotasNaLinha, [switch]$SemTitulos, [switch]$SemEspacos, [switch]$ComDescricao)
    $util = $Largura - 1
    $grupos = @($Modelo.Grupos)
    $celulasGrupo = { param($G, [int]$W, [bool]$NaLinha)
        $cel = New-Object System.Collections.ArrayList
        if (-not $SemTitulos) {
            foreach ($pt in @(Split-TextoPainel -Texto (Format-TituloSecaoTela $G.Titulo) -Largura ([Math]::Max(8, $W)))) { $t = New-Object System.Collections.ArrayList; [void]$t.Add((New-SegmentoTela $pt 'Cyan')); [void]$cel.Add($t) }
        }
        foreach ($it in @($G.Itens)) {
            if ("$($it.Numero)" -eq '0' -and -not $SemEspacos -and $cel.Count) { [void]$cel.Add((New-Object System.Collections.ArrayList)) }   # 7.3.1 — "[ 0] Sair" separado
            Add-CelulasItemMenu -Destino $cel -Item $it -SemAdm ([bool]$Modelo.SemAdm) -Largura $W -NotaNaLinha $NaLinha -ComDescricao ([bool]$ComDescricao)
        }
        ,$cel }
    if ($DuasColunas) {
        $colW = [int][Math]::Floor(($util - 1 - 2) / 2)
        $ladoDe = { param($G, [int]$I) if ($G.PSObject.Properties['Coluna'] -and $G.Coluna) { [Math]::Min(1, [Math]::Max(0, [int]$G.Coluna - 1)) } else { $I % 2 } }
        # 7.3.1 — com "[13] " a nota mais longa da direita quebraria em 100 colunas, ao lado das ações da outra coluna (rc3): se ela
        # não cabe, a direita se alarga à custa da esquerda (rótulos curtos), nunca abaixo do que a esquerda usa; senão, iguais
        $necDir = 0; $usoEsq = 0; $iG = 0
        foreach ($g in $grupos) {
            $lado = & $ladoDe $g $iG; $iG++
            if (-not $SemTitulos) { $wt = Get-LarguraExibicao (Format-TituloSecaoTela $g.Titulo); if ($lado -eq 1) { $necDir = [Math]::Max($necDir, $wt) } else { $usoEsq = [Math]::Max($usoEsq, $wt) } }
            foreach ($it in @($g.Itens)) {
                $rec = 2 + (Format-NumeroOpcaoTela $it.Numero).Length
                $w = $rec + (Get-LarguraExibicao "$($it.Texto)") + $(if ($it.RequerAdm -and $Modelo.SemAdm) { 6 } else { 0 })
                if ($it.Nota) { $minN = if ($it.Nota.PSObject.Properties.Name -contains 'TextoMinimo' -and $it.Nota.TextoMinimo) { "$($it.Nota.TextoMinimo)" } else { "$($it.Nota.Texto)" }
                                $w = [Math]::Max($w, $rec + "$($it.Nota.Marcador)".Length + 1 + (Get-LarguraExibicao $minN)) }
                if ($lado -eq 1) { $necDir = [Math]::Max($necDir, $w) } else { $usoEsq = [Math]::Max($usoEsq, $w) }
            }
        }
        $colDir = $colW
        if ($necDir -gt $colW) { $colDir = [Math]::Max($colW, [Math]::Min($necDir, $util - 1 - 2 - $usoEsq)) }
        $colEsq = if ($colDir -eq $colW) { $colW } else { $util - 1 - 2 - $colDir }
        $cols = @((New-Object System.Collections.ArrayList), (New-Object System.Collections.ArrayList))
        $iG = 0
        foreach ($g in $grupos) {
            $lado = & $ladoDe $g $iG
            if ($cols[$lado].Count -and -not $SemEspacos) { [void]$cols[$lado].Add((New-Object System.Collections.ArrayList)) }
            $cg = & $celulasGrupo $g $(if ($lado -eq 1) { $colDir } else { $colEsq }) $false   # (a lista vem inteira: @() a embrulharia num único elemento)
            foreach ($c in $cg) { [void]$cols[$lado].Add($c) }
            $iG++
        }
        $colW = $colEsq   # largura da coluna ESQUERDA: base do alinhamento da direita (abaixo)
        $n = [Math]::Max($cols[0].Count, $cols[1].Count)
        for ($r = 0; $r -lt $n; $r++) {
            # Atribuição direta de @(...): um "if" como expressão desembrulharia a célula de UM segmento e, no 5.1,
            # [pscustomobject] não tem .Count — o título da coluna direita sumia (captura real do conhost; teste R14)
            $esq = @(); if ($r -lt $cols[0].Count) { $esq = @($cols[0][$r]) }
            $dir = @(); if ($r -lt $cols[1].Count) { $dir = @($cols[1][$r]) }
            if ($esq.Count -eq 0 -and $dir.Count -eq 0) { Add-LinhaTela -Destino $Destino -Segmentos @(); continue }   # 7.3.1 — espaço entre grupos
            $pad = $colW - (Get-LarguraExibicao (Get-TextoLinhaTela $esq))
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
        $cg = & $celulasGrupo $g ($util - 1) ([bool]$NotasNaLinha)
        foreach ($c in $cg) { if (@($c).Count -eq 0) { Add-LinhaTela -Destino $Destino -Segmentos @() } else { Add-LinhaTela -Destino $Destino -Segmentos (@(New-SegmentoTela ' ' 'Padrao') + @($c)) } }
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
        # 7.3.5 — ADConsultado diz que a consulta foi PEDIDA; sem nenhuma conta consultada o status fica 'NaoConsultada' e a
        # rodada não vale como "última consulta" (antes uma opção 13 vazia apagava o alerta "Consulta AD: indisponível")
        $consultou = ($st -and $st -ne 'NaoConsultada') -and (-not $p.PSObject.Properties['ADConsultado'] -or $p.ADConsultado -eq $true)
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
        2 remover Local >180 dias (7.3.4: SEM BACKUP; até a 7.3.3 com backup obrigatório)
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
    # 7.3.1 — referência visual: linha em branco e seção "--- AÇÕES DAS POLÍTICAS ---"; opções " [ n] Rótulo"
    Add-LinhaTela -Destino $Destino -Segmentos @()
    Add-LinhaTituloSecao -Destino $Destino -Titulo 'Ações das políticas' -Largura $Largura
    $porChave = @{}; foreach ($l in @($Modelo.Linhas)) { $porChave[$l.Chave] = $l }
    $ops = @(
        [pscustomobject]@{ N = '1'; T = 'Avaliar todas as políticas'; Nota = '[SOMENTE LEITURA] nada é removido nem copiado; consulta o AD (ESC cancela)'; Nivel = 'Info' },
        [pscustomobject]@{ N = '2'; T = 'Remover — Local >180 dias (SEM BACKUP)'; Linha = $porChave['Local180'] },
        [pscustomobject]@{ N = '3'; T = 'Selecionar perfis — SEM BACKUP (364 dias ou mais, ou 270 dias ou mais fora do AD)'; Linha = $porChave['SemBackupSelecao']; Selecao = $true },
        [pscustomobject]@{ N = '0'; T = 'Voltar'; Nota = $null; Nivel = 'Info' })
    foreach ($o in $ops) {
        $nota = $o.Nota; $niv = $o.Nivel
        if ($o.PSObject.Properties['Linha']) {
            if (-not $o.Linha) { $nota = '[BLOQUEADO] só avalia: autorização não verificada'; $niv = 'Info' }
            elseif ($o.Linha.Habilitada) { $nota = $(if ($o.PSObject.Properties['Selecao']) { '[HABILITADA] lista com pré-seleção; plano final e EXCLUIR <n>' } else { '[HABILITADA] exige plano e EXCLUIR <n>' }); $niv = 'Atencao' }
            else { $nota = '[BLOQUEADO] só avalia: {0}' -f $o.Linha.Motivo; $niv = 'Info' }
        }
        if ($o.N -eq '0') { Add-LinhaTela -Destino $Destino -Segmentos @() }   # 7.3.1 — "[ 0] Voltar" separado, como o "Sair" do menu principal
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, $sp, (New-SegmentoTela (Format-NumeroOpcaoTela $o.N) 'Padrao'), $sp) -Texto $o.T -Cor 'Padrao' -Largura $Largura -Recuo 7
        if ($nota) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '       ' 'Padrao') -Texto $nota -Cor $(if ($niv -eq 'Info') { 'Padrao' } else { Get-CorNivel $niv }) -Largura $Largura -Recuo 9 }
    }
    Add-LinhaTela -Destino $Destino -Segmentos @()
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Item 3 = opção 13 do menu principal: seleção SEM BACKUP que remove só o perfil local (nenhuma conta). AD >9 meses e Local >365 dias saíram do menu e continuam só por CLI/RMM (-Tarefas). A regra de cada perfil vem da decisão única; nenhuma regra faz backup.' -Cor 'Padrao' -Largura $Largura -Recuo 3
    if ($Mensagem) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto $Mensagem -Cor 'Yellow' -Largura $Largura -Recuo 3 }
}
