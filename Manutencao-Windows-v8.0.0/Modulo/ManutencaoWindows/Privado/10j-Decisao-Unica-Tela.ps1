# Manutenção Windows Unificada — módulo ManutencaoWindows
# 10j-Decisao-Unica-Tela
# 8.0.0 — parte nova da DIVISÃO de 10c-Decisao-Unica.ps1 (as partes do módulo ficam com até 600 linhas): tabela e plano das políticas na tela, paginação e a execução das políticas de perfis.
# As funções vieram sem mudança no texto (declaradas em Tests\Alteracoes-Declaradas.ps1, EstruturaPorVersao.Movidas).
# Carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos testes). Só definições.

function Get-ItensOrdenadosPlano {
    <# PURA (7.5): itens na ORDEM da tabela (grupo de estado, depois nome) — a numeração da seleção é esta. #>
    param([object[]]$Itens = @())
    $pos = @{ Autorizado = 0; NaoAutorizado = 1; Bloqueado = 2; Indeterminado = 3; ForaDoEscopo = 4; Preservado = 5 }
    return @(@($Itens) | Where-Object { $_ } | Sort-Object -Property @{ Expression = { $k = $pos["$($_.Estado)"]; if ($null -eq $k) { 99 } else { $k } } }, @{ Expression = { "$($_.Nome)" } })
}

function ConvertTo-TextoDataTabela {
    <# PURA (7.5): data ISO/UTC -> "dd/MM/yyyy" local; ausente -> texto informado. #>
    param($Valor, [string]$Ausente = '—')
    if (-not $Valor) { return $Ausente }
    try { return ([datetime]::Parse("$Valor", [Globalization.CultureInfo]::InvariantCulture)).ToLocalTime().ToString('dd/MM/yyyy') } catch { return "$Valor" }
}

function Get-TextoEstadoItem {
    <#
      PURA (7.5): estado (ou ação executada) -> rótulo e nível de cor. O texto carrega o estado; a cor só reforça.
      7.11.1 (D4) — as ações da 7.10/7.11 ("Já ausente", "Ausente (efeito não confirmado)", "Erro (etapa X)",
      "Erro (simulação, etapa X)", "Não removido (...)") têm rótulo próprio de até 16 colunas; antes caíam no
      estado da avaliação e o alvo EXECUTADO aparecia como "AUTORIZADO" na tabela de resultado.
    #>
    param($Item)
    $acao = "$($Item.Acao)"
    if ($acao -eq 'Removido') { return [pscustomobject]@{ Texto = 'REMOVIDO'; Nivel = 'Conforme' } }
    if ($acao -eq 'Simulado') { return [pscustomobject]@{ Texto = 'SIMULADO'; Nivel = 'Info' } }
    if ($acao -like 'Abortado*') { return [pscustomobject]@{ Texto = 'ABORTADO'; Nivel = 'Atencao' } }
    if ($acao -like 'Falha*') { return [pscustomobject]@{ Texto = 'FALHA'; Nivel = 'Falha' } }
    if ($acao -eq 'Já ausente') { return [pscustomobject]@{ Texto = 'JÁ AUSENTE'; Nivel = 'Info' } }
    if ($acao -like 'Ausente (efeito*') { return [pscustomobject]@{ Texto = 'EFEITO NÃO CONF.'; Nivel = 'Atencao' } }
    if ($acao -like 'Erro (simulação*') { return [pscustomobject]@{ Texto = 'ERRO (SIMUL.)'; Nivel = 'Atencao' } }
    if ($acao -like 'Erro*') { return [pscustomobject]@{ Texto = 'ERRO'; Nivel = 'Falha' } }
    if ($acao -like 'Não removido*') { return [pscustomobject]@{ Texto = 'NÃO REMOVIDO'; Nivel = 'Falha' } }
    switch ("$($Item.Estado)") {
        'Autorizado'    { return [pscustomobject]@{ Texto = 'AUTORIZADO'; Nivel = 'Atencao' } }
        'NaoAutorizado' { return [pscustomobject]@{ Texto = 'NÃO AUTORIZADO'; Nivel = 'Info' } }
        'Bloqueado'     { return [pscustomobject]@{ Texto = 'BLOQUEADO'; Nivel = 'Info' } }
        'Indeterminado' { return [pscustomobject]@{ Texto = 'INDETERMINADO'; Nivel = 'SemDado' } }
        'ForaDoEscopo'  { return [pscustomobject]@{ Texto = 'FORA DO ESCOPO'; Nivel = 'Info' } }
        default         { return [pscustomobject]@{ Texto = 'PRESERVADO'; Nivel = 'Info' } }
    }
}

function Add-LinhasTabelaPerfis {
    <#
      PURA (7.5): tabela da avaliação, agrupada por estado (autorizados, não
      autorizados, bloqueados, indeterminados, fora do escopo, preservados),
      UMA entrada por SID, motivo COMPLETO (quebrado, nunca "(+N)").
        >= 100 colunas: #, Conta, Último local, Último AD, Política, Backup, Estado
                        e uma linha "SID · motivo";
        <  100 colunas: #, Conta, Política, Backup, Estado e as linhas
                        "local · AD · SID" e "motivo".
      -ComSelecao mostra [X]/[ ]/[-]. "AD não consultado" nunca vira "0 inativos".
    #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Itens = @(), [int]$Largura = 80, [switch]$ComSelecao, $Resumo = $null)
    $larga = ($Largura -ge 100)
    $titulos = @{ Autorizado = 'Autorizados — a opção escolhida pode removê-los'; NaoAutorizado = 'Não autorizados — regra satisfeita, permissão ausente (bloqueio explícito)'
                  Bloqueado = 'Bloqueados — proteção ativa'; Indeterminado = 'Indeterminados — prova ausente, ilegível ou incompleta (preservados)'
                  ForaDoEscopo = 'Fora do escopo desta opção — a regra efetiva é outra'; Preservado = 'Preservados — atividade recente' }
    $rotBackup = @{ Obrigatorio = 'Obrigatório'; Nenhum = 'SEM BACKUP'; NaoSeAplica = '—' }
    $rotRegra = @{ Local180 = 'Local >180 dias'; AD9Meses = 'AD >9 meses'; Local365 = 'Local >365 dias'; Nenhuma = '—' }
    $sp = New-SegmentoTela ' ' 'Padrao'
    if ($Resumo) { foreach ($t in @($Resumo)) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto "$t" -Cor 'Padrao' -Largura $Largura -Recuo 3 } }
    $lista = @(Get-ItensOrdenadosPlano -Itens $Itens)
    if ($lista.Count -eq 0) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Nenhum perfil ou conta avaliado.' -Cor 'Padrao' -Largura $Largura -Recuo 3; return }
    $sel = if ($ComSelecao) { 4 } else { 0 }
    $cab = if ($larga) { '{0}{1,3} {2,-20} {3,-12} {4,-12} {5,-16} {6,-12} {7}' -f $(if ($ComSelecao) { 'SEL ' } else { '' }), '#', 'Conta', 'Último local', 'Último AD', 'Política', 'Backup', 'Estado' }
           else { '{0}{1,3} {2,-20} {3,-16} {4,-12} {5}' -f $(if ($ComSelecao) { 'SEL ' } else { '' }), '#', 'Conta', 'Política', 'Backup', 'Estado' }
    $grupo = $null; $n = 0
    foreach ($i in $lista) {
        $n++
        if ("$($i.Estado)" -ne $grupo) {
            $grupo = "$($i.Estado)"
            $qtd = @($lista | Where-Object { "$($_.Estado)" -eq $grupo }).Count
            Add-LinhaTela -Destino $Destino -Segmentos @()
            Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto ('{0} ({1})' -f $titulos[$grupo], $qtd) -Cor 'Cyan' -Largura $Largura -Recuo 3
            Add-LinhaTela -Destino $Destino -Segmentos @($sp, (New-SegmentoTela $cab 'Padrao'))
        }
        $nome = "$($i.Nome)"; $cortado = ($nome.Length -gt 20)
        $nomeCel = if ($cortado) { $nome.Substring(0, 19) + '…' } else { $nome }
        $st = Get-TextoEstadoItem -Item $i
        $mark = if (-not $ComSelecao) { '' } elseif ($i.Estado -ne 'Autorizado') { '[-] ' } elseif ($i.Selecionado) { '[X] ' } else { '[ ] ' }
        $bk = $rotBackup["$($i.Backup)"]; if (-not $bk) { $bk = '—' }
        $pol = $rotRegra["$($i.Regra)"]; if (-not $pol) { $pol = '—' }
        $adTxt = switch ("$($i.EstadoAD)") { 'NaoAplicavel' { 'n/a' } 'NaoConsultado' { 'não consult.' } default { ConvertTo-TextoDataTabela $i.UltimoLogonADUtc 'sem prova' } }
        $locTxt = ConvertTo-TextoDataTabela $i.UltimoUsoLocalUtc 'sem prova'
        $esq = if ($larga) { '{0}{1,3} {2,-20} {3,-12} {4,-12} {5,-16} ' -f $mark, $n, $nomeCel, $locTxt, $adTxt, $pol } else { '{0}{1,3} {2,-20} {3,-16} ' -f $mark, $n, $nomeCel, $pol }
        Add-LinhaTela -Destino $Destino -Segmentos @($sp, (New-SegmentoTela $esq 'Padrao'), (New-SegmentoTela ('{0,-12} ' -f $bk) $(if ($bk -eq 'SEM BACKUP') { 'Yellow' } else { 'Padrao' })), (New-SegmentoTela $st.Texto (Get-CorNivel $st.Nivel)))
        $recuo = 5 + $sel
        $pref = @(New-SegmentoTela (' ' * $recuo) 'Padrao')
        $ident = '{0}{1}' -f $(if ($cortado) { $nome + ' · ' } else { '' }), $(if ($i.SID) { "SID $($i.SID)" } else { 'SID ?' })
        if (-not $larga) {
            $adLinha = switch ("$($i.EstadoAD)") { 'NaoAplicavel' { 'AD n/a' } 'NaoConsultado' { 'AD não consultado' } default { 'AD {0} ({1})' -f (ConvertTo-TextoDataTabela $i.UltimoLogonADUtc 'sem prova'), $i.EstadoAD } }
            $ident = 'Local {0} · {1} · {2}' -f $locTxt, $adLinha, $ident
        }
        Add-LinhasQuebradas -Destino $Destino -Prefixo $pref -Texto $ident -Cor 'Padrao' -Largura $Largura -Recuo $recuo
        $mot = if ($i.Estado -eq 'Autorizado') { "$($i.Explicacao)" } else { (@($i.Motivos) -join ' · ') }
        if ($i.Acao -and "$($i.Acao)" -ne 'nenhuma') { $mot = 'Ação: {0}{1} · {2}' -f $i.Acao, $(if ($i.BackupResultado) { " (backup: $($i.BackupResultado))" } else { '' }), $mot }
        if ($mot) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(@($pref) + @(New-SegmentoTela 'Motivo: ' 'Padrao')) -Texto $mot -Cor 'Padrao' -Largura $Largura -Recuo ($recuo + 8) }
    }
}

function Add-LinhasPlanoExclusao {
    <#
      PURA (7.5): o PLANO concreto antes da confirmação — um bloco por SID com a
      regra efetiva e sua explicação (inclusive quando veio do AD), as AÇÕES
      (conta local + perfil aparecem as duas), o backup da regra e os totais.
      Nada é omitido por falta de espaço: o texto quebra.
      7.3.4 — nenhuma regra faz backup: cada alvo mostra SEM BACKUP;
      -DestinoBackup continua aceito por compatibilidade e é ignorado.
    #>
    param([System.Collections.ArrayList]$Destino, [object[]]$Itens = @(), [int]$Largura = 80, [string]$DestinoBackup = '', [bool]$Simulacao = $false)
    $sp = New-SegmentoTela ' ' 'Padrao'
    $rotRegra = @{ Local180 = 'Local >180 dias'; AD9Meses = 'AD >9 meses'; Local365 = 'Local >365 dias' }
    $k = 0
    foreach ($i in @($Itens)) {
        $k++
        Add-LinhaTela -Destino $Destino -Segmentos @()
        Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp, (New-SegmentoTela ('{0,2}. ' -f $k) 'Padrao')) -Texto ('{0} ({1}) — SID {2}' -f $i.Nome, $i.Tipo, $i.SID) -Cor 'Yellow' -Largura $Largura -Recuo 5
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '     Regra: ' 'Padrao') -Texto ('{0} — {1}' -f $rotRegra["$($i.Regra)"], $i.Explicacao) -Cor 'Padrao' -Largura $Largura -Recuo 12
        $acoes = @()
        if (@($i.Acoes) -contains 'RemoverContaLocal') { $acoes += '[X] CONTA LOCAL do Windows (removida primeiro; confirmada ausente antes de tocar no perfil)' }
        elseif ("$($i.Tipo)" -eq 'Domínio') { $acoes += '[ ] conta no Active Directory — PRESERVADA (nada é gravado no AD)' }
        if (@($i.Acoes) -contains 'RemoverPerfil') { $acoes += ('[X] perfil local: pasta {0} e associação ProfileList' -f $i.Caminho) }
        foreach ($a in $acoes) { Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '     ' 'Padrao') -Texto $a -Cor $(if ($a.StartsWith('[X]')) { 'Red' } else { 'Padrao' }) -Largura $Largura -Recuo 9 }
        $bk = 'SEM BACKUP (regra {0}): os dados do perfil não são copiados antes da remoção' -f $rotRegra["$($i.Regra)"]
        Add-LinhasQuebradas -Destino $Destino -Prefixo @(New-SegmentoTela '     Backup: ' 'Padrao') -Texto $bk -Cor 'Yellow' -Largura $Largura -Recuo 13
    }
    Add-LinhaTela -Destino $Destino -Segmentos @()
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto ('Total: {0}' -f (Get-TextoTotaisSelecao -Itens $Itens)) -Cor 'Yellow' -Largura $Largura -Recuo 3
    Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto 'Cada alvo é revalidado (sessão, processos, privilégios, idade local e AD) imediatamente antes da primeira alteração; se a regra efetiva mudar, o alvo é CANCELADO para nova avaliação.' -Cor 'Padrao' -Largura $Largura -Recuo 3
    if ($Simulacao) { Add-LinhasQuebradas -Destino $Destino -Prefixo @($sp) -Texto '[SIMULAÇÃO] Nada será copiado, removido ou alterado (WhatIf).' -Cor 'Cyan' -Largura $Largura -Recuo 3 }
}

function Split-LinhasEmPaginas {
    <#
      PURA (7.5): divide linhas em PÁGINAS de até Altura-1 linhas (a última é do
      prompt), com título fixo e rodapé "[Página x/y]" que diz como navegar e
      como SAIR. Nada é omitido: as páginas somam todas as linhas.
    #>
    param([object[]]$Linhas = @(), [int]$Altura = 25, [int]$Largura = 80, [string]$Titulo = '', [string]$Navegacao = 'P próxima · A anterior · ENTER continua · 0 sai')
    $todas = @($Linhas)
    $fix = New-Object System.Collections.ArrayList
    if ($Titulo) { Add-LinhasQuebradas -Destino $fix -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Titulo -Cor 'Cyan' -Largura $Largura -Recuo 1 }
    $rod = New-Object System.Collections.ArrayList
    Add-LinhasQuebradas -Destino $rod -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('[Página 9/9] {0}' -f $Navegacao) -Cor 'Yellow' -Largura $Largura -Recuo 3
    $porPag = [Math]::Max(1, ($Altura - 1) - $fix.Count - $rod.Count)
    $n = [int][Math]::Max(1, [Math]::Ceiling($todas.Count / [double]$porPag))
    $paginas = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $n; $i++) {
        $p = New-Object System.Collections.ArrayList
        foreach ($x in $fix) { [void]$p.Add($x) }
        foreach ($x in @($todas | Select-Object -Skip ($i * $porPag) -First $porPag)) { [void]$p.Add($x) }
        if ($n -gt 1) { Add-LinhasQuebradas -Destino $p -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto ('[Página {0}/{1}] {2}' -f ($i + 1), $n, $Navegacao) -Cor 'Yellow' -Largura $Largura -Recuo 3 }
        [void]$paginas.Add($p)
    }
    return ,$paginas
}

function Get-ResumoPlanoTexto {
    <# PURA (7.5): linhas de resumo da avaliação (contadores, consulta AD, referência). "Não consultado" nunca é "nenhum inativo". #>
    param($Plano)
    if (-not $Plano) { return @('Nenhuma avaliação de perfis nesta execução.') }
    $c = $Plano.Contadores
    $l = @()
    $l += ('Avaliação ({0}): {1} perfil(is) + {2} conta(s) sem perfil · autorizados {3} · não autorizados {4} · bloqueados {5} · indeterminados {6} · preservados {7}{8}' -f `
        $(switch ("$($Plano.Escopo)") { 'Local180' { 'Local >180 dias' } 'AD9Meses' { 'AD >9 meses' } 'Local365' { 'Local >365 dias' } default { 'todas as regras' } }),
        $c.Perfis, $c.ContasSemPerfil, $c.Autorizados, $c.NaoAutorizados, $c.Bloqueados, $c.Indeterminados, $c.Preservados, $(if ($c.ForaDoEscopo) { ' · fora do escopo {0}' -f $c.ForaDoEscopo } else { '' }))
    $l += $(if (-not $Plano.ADConsultado) { 'AD: NÃO consultado nesta avaliação — perfis de domínio ficam indeterminados ("não consultado" não é "nenhum inativo").' }
            else { 'AD: consulta {0} (somente leitura; {1} conta(s) consultada(s)).' -f $(switch ("$($Plano.StatusConsultaAD)") { 'Completa' { 'completa' } 'Parcial' { 'PARCIAL' } 'Indisponivel' { 'INDISPONÍVEL' } 'Falha' { 'com FALHA' } default { 'não realizada' } }), $c.ConsultadosAD })
    if (-not $Plano.ReferenciaVigente) { $l += ('[AVISO] Referência temporal não vigente: nenhuma idade foi comprovada ({0}).' -f $Plano.ReferenciaTemporal) }
    return @($l)
}

function Show-LinhasPaginadas {
    <# 7.5 — mostra linhas renderizadas com paginação "[Página x/y]" (P próxima, A anterior, ENTER continua, 0 sai). Sem operador: tudo de uma vez. #>
    param([object[]]$Linhas = @(), [string]$Titulo = '')
    if ($Silencioso) { return }
    $dim = Get-DimensoesConsole
    # a função devolve a lista com ",": atribuir e SÓ ENTÃO enumerar (senão vira uma página só)
    $lista = Split-LinhasEmPaginas -Linhas $Linhas -Altura $dim.Altura -Largura $dim.Largura -Titulo $Titulo
    $pags = @($lista)
    if ($pags.Count -le 1 -or $NaoPausar) {
        # título INTEIRO (quebrado como no cabeçalho das páginas), não só a 1ª linha dele
        if ($Titulo) { $tit = New-Object System.Collections.ArrayList; Add-LinhasQuebradas -Destino $tit -Prefixo @(New-SegmentoTela ' ' 'Padrao') -Texto $Titulo -Cor 'Cyan' -Largura $dim.Largura -Recuo 1; Write-LinhasTela -Linhas $tit }
        Write-LinhasTela -Linhas $Linhas; return
    }
    $i = 0
    while ($true) {
        try { Clear-Host } catch { <# host sem console (saída redirecionada): limpar a tela é só cosmético #> }
        Write-LinhasTela -Linhas $pags[$i]
        $r = Read-OpcaoOperador ' Página'
        if ($null -eq $r) { return }   # 7.11 — fim da entrada: sai da paginação
        if ($r -match '^[Aa]$') { if ($i -gt 0) { $i-- }; continue }
        if ($r -match '^[Pp]$') { if ($i -lt $pags.Count - 1) { $i++ }; continue }
        if ($r -eq '0' -or $r -match '^[Xx]$') { return }
        if ($r -eq '') { if ($i -lt $pags.Count - 1) { $i++; continue }; return }
    }
}

function Invoke-PoliticasPerfis {
    <#
      7.5 — FLUXO ÚNICO das políticas de perfis: menu (5 e o atalho legado 13),
      tarefas (CLI/Corporativo), auditoria, simulação e manutenção completa.
      AVALIAR e EXCLUIR são ações distintas:
        -Acao Avaliar : só lê; nunca remove, nunca copia;
        -Acao Remover : avaliação -> tabela -> seleção -> PLANO concreto ->
                        "EXCLUIR <n>" (Interativo) ou tarefa + permissões
                        (Corporativo) -> execução por alvo com revalidação.
      Simulação (WhatIf): o mesmo fluxo, sem cópia, remoção, AD ou Registro.
      -Escopo só FILTRA o que a opção executa: regra e backup de cada alvo vêm
      da decisão única. Regra sem autorização no Menu => só avaliação; na
      automação => BLOQUEADO. Nunca roda ao abrir a ferramenta.
    #>
    param([ValidateSet('Todas', 'Local180', 'AD9Meses', 'Local365')][string]$Escopo = 'Todas',
          [ValidateSet('Avaliar', 'Remover')][string]$Acao = 'Avaliar',
          [string]$Origem = 'Menu', [switch]$ConsultarAD, [string]$NomeModulo = '')
    $nome = if ($NomeModulo) { $NomeModulo } else { $Script:NomesModuloRegra[$Escopo] }
    Register-Solicitacao -Modulos @($nome) -Origem $Origem
    $modo = if ($Acao -eq 'Avaliar' -or $Script:Estado.ModoEfetivo -eq 'Auditoria') { 'Avaliacao' } elseif ($Script:Estado.Simulacao) { 'Simulacao' } else { 'Remocao' }
    $regrasEscopo = if ($Escopo -eq 'Todas') { @($Script:RegrasPerfil) } else { @($Escopo) }
    $auts = @($regrasEscopo | ForEach-Object { Get-DecisaoAutorizacaoExclusao -Politica $_ })
    if ($modo -eq 'Remocao' -and @($auts | Where-Object { $_.Autorizado }).Count -eq 0) {
        $mot = @($auts | ForEach-Object { $_.Motivos } | Select-Object -Unique)
        if ($Origem -eq 'Menu') {
            $modo = 'Avaliacao'
            Write-Log ('Remoção BLOQUEADA ({0}) — executando SOMENTE a avaliação.' -f ((Get-CodigosMotivo $mot) -join ',')) 'AVISO'
        } else {
            Write-Log ('Política(s) {0} BLOQUEADA(S): {1}' -f (($regrasEscopo | ForEach-Object { $Script:RotulosRegra[$_] }) -join ', '), ($mot -join ' / ')) 'SKIP'
            $Script:Estado.PoliticasPerfis = [pscustomobject]@{ Versao = $Script:Versao; Escopo = $Escopo; Origem = $Origem; Modo = 'Bloqueada'; RunId = $Script:Estado.RunId; MotivosAutorizacao = $mot
                                                                ColetadaEmSeg = (Get-SegundosMonotonicos); Itens = @(); Alvos = @(); Contadores = (Get-ContadoresPlano @()); StatusConsultaAD = 'NaoConsultada'; ADConsultado = $false }
            if ($Escopo -eq 'AD9Meses') { $Script:Estado.PoliticaInativosAD = $Script:Estado.PoliticasPerfis }
            Add-PlanoHistorico -Plano $Script:Estado.PoliticasPerfis   # 7.8 (QA-07) — política bloqueada também fica no histórico
            Set-StatusModulo $nome 'BLOQUEADO' -Motivo ((Get-CodigosMotivo $mot) -join ',') -Realizado $false; return
        }
    }
    if ($modo -eq 'Remocao') {
        if (-not $Script:Ambiente.Administrador) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'privilégios insuficientes' -Realizado $false; return }
        if (-not (Enter-BloqueioManutencao)) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'outra instância em execução' -Realizado $false; return }
    }
    $rotEsc = if ($Escopo -eq 'Todas') { 'TODAS AS REGRAS' } else { $Script:RotulosRegra[$Escopo].ToUpperInvariant() }
    Write-Titulo ('POLÍTICAS DE PERFIS — {0} — {1}' -f $rotEsc, $(switch ($modo) { 'Avaliacao' { 'AVALIAÇÃO (não remove)' } 'Simulacao' { 'SIMULAÇÃO (WhatIf)' } default { 'EXCLUSÃO' } }))
    $anterior = $Script:Estado.PoliticaAtiva
    $inicio = Get-Date; $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $plano = Get-AvaliacaoPerfis -Escopo $Escopo -ConsultarAD:$ConsultarAD -Origem $Origem -Modo $modo -SoAutorizaveis:($modo -ne 'Avaliacao')
        if ($plano.Falha) { Set-StatusModulo $nome 'FALHOU' -Motivo 'inventário de perfis indisponível' -Realizado $false; return }
        $itens = @(Get-ItensOrdenadosPlano -Itens @($plano.Itens))
        $interativo = ($Script:Estado.ModoEfetivo -in @('Interativo', 'Simulacao')) -and -not $Silencioso
        if ($interativo -and $modo -eq 'Avaliacao') { Show-UserTable -Usuarios $itens -Plano $plano }
        $c = $plano.Contadores
        if ($modo -eq 'Avaliacao') {
            Set-StatusModulo $nome 'CONCLUÍDO' -Realizado $true -Resultado 'Levantamento' `
                -Motivo ('{0} autorizado(s); {1} candidato(s) pelos critérios; consulta AD {2}; avaliação não remove' -f $c.Autorizados, $c.Candidatos, $plano.StatusConsultaAD); return
        }
        $alvos = @($itens | Where-Object { $_.Estado -eq 'Autorizado' })
        if ($alvos.Count -eq 0) {
            if ($interativo) { Show-UserTable -Usuarios $itens -Plano $plano }
            Set-StatusModulo $nome $(if ($Script:Estado.Simulacao) { 'SIMULADO' } else { 'CONCLUÍDO' }) -Realizado (-not $Script:Estado.Simulacao) -Resultado 'NenhumAlvo' `
                -Motivo ('nenhum alvo autorizado ({0} candidato(s) pelos critérios; consulta AD {1})' -f $c.Candidatos, $plano.StatusConsultaAD); return
        }
        if ($Script:Estado.ModoEfetivo -ne 'Corporativo') {
            if ($Silencioso -or $NaoPausar) {
                if (-not $Script:Estado.Simulacao) {
                    Write-Log 'Exclusão no modo Interativo sem operador presente — recusada (use -Modo Corporativo com a tarefa explícita).' 'SKIP'
                    Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'sem operador para confirmar' -Realizado $false; return
                }
            } else {
                $sel = @(Show-UserSelection -Usuarios $itens -Plano $plano)
                if ($sel.Count -eq 0) { Set-StatusModulo $nome $(if ($Script:Estado.Cancelado) { 'IGNORADO' } else { 'CONCLUÍDO' }) -Realizado $false -Motivo 'nenhum alvo selecionado'; return }
                if (-not (Confirm-UserDeletion -Selecionados $sel)) { Set-StatusModulo $nome $(if ($Script:Estado.Cancelado) { 'IGNORADO' } else { 'BLOQUEADO' }) -Realizado $false -Motivo 'confirmação "EXCLUIR <n>" não concedida'; return }
                $alvos = $sel
            }
        }
        Add-SelecaoSessao -Alvos $alvos   # 7.8 — selecionados da SESSÃO, por natureza (real × simulação)
        # alvos vindos de outra origem (linhas antigas) recebem os campos de resultado do relatório
        foreach ($a in $alvos) { foreach ($pn in 'Acao', 'BackupResultado', 'PosCondicao', 'Revalidacao', 'ResultadoExecucao') { if (-not $a.PSObject.Properties[$pn]) { $a | Add-Member -NotePropertyName $pn -NotePropertyValue $null } } }
        Write-Log ('Plano confirmado: {0}' -f (Get-TextoTotaisSelecao -Itens $alvos)) 'INFO'
        # 7.10 (F3) — resultado TIPADO por alvo e etapa (-Resultado), quando o executor em uso o oferece; nada é inferido de contadores
        $temRes = @{}
        foreach ($nx in 'Remove-UserProfileControlled', 'Remove-ContaLocalSemPerfil') { $cx = Get-Command -Name $nx -ErrorAction SilentlyContinue; $temRes[$nx] = [bool]($cx -and $cx.Parameters -and $cx.Parameters.ContainsKey('Resultado')) }
        foreach ($a in $alvos) {
            $res = @{}; $usaRes = $false
            $ok = $false
            try {
                if ($a.SemPerfil) {
                    $argsEx = @{ Conta = ([pscustomobject]@{ Nome = $a.Nome; SID = $a.SID; LastLogon = $a.UltimoUsoLocalUtc }); Decisao = $a.Decisao }
                    if ($temRes['Remove-ContaLocalSemPerfil']) { $argsEx.Resultado = $res; $usaRes = $true }
                    $ok = ((Remove-ContaLocalSemPerfil @argsEx) -eq $true)
                } else {
                    $u = [pscustomobject]@{ Nome = $a.Nome; SID = $a.SID; Perfil = $a.Caminho; Tipo = $a.Tipo; ContaLocal = ($a.Tipo -eq 'Local') }
                    $argsEx = @{ Usuario = $u; Dias = 0; Politica = $a.Regra; Decisao = $a.Decisao }
                    if ($temRes['Remove-UserProfileControlled']) { $argsEx.Resultado = $res; $usaRes = $true }
                    $ok = ((Remove-UserProfileControlled @argsEx) -eq $true)   # nunca [bool] de um objeto
                }
            } catch { Write-Log ('Erro inesperado em {0}: {1}. Seguindo com os demais.' -f $a.Nome, (Get-ErroDescricao $_)) 'ERRO'; $Script:Stats.UsuariosComFalha++ }
            # 7.3.4 — nenhuma regra faz backup
            $a.BackupResultado = if ($Script:Estado.Simulacao) { 'SEM BACKUP (simulação)' } else { 'SEM BACKUP' }
            if (-not $Script:Estado.Simulacao) {
                # pós-condição INDEPENDENTE do executor (relatório por alvo); leitura que falha => não confirmada
                try {
                    $a.PosCondicao = if ($a.SemPerfil) { $aus = Test-ContaLocalAusentePorSid -Sid $a.SID; [pscustomobject]@{ ContaAusente = $aus; Completa = ($aus -eq $true) } }
                                     else { Get-PosCondicaoPerfil -Sid $a.SID -Caminho $a.Caminho -VerificarConta:($a.Tipo -eq 'Local') }
                } catch { $a.PosCondicao = [pscustomobject]@{ Completa = $false; Erro = (Get-ErroDescricao $_) } }
            }
            $des = Get-DesfechoAlvoExclusao -Resultado $(if ($usaRes) { $res } else { $null }) -Ok $ok -PosCondicao $a.PosCondicao -Simulacao ([bool]$Script:Estado.Simulacao)
            $a.Acao = $des.Acao; $a.Revalidacao = $des.Revalidacao; $a.ResultadoExecucao = $des.Resultado
        }
        $plano.Contadores = Get-ContadoresPlano @($plano.Itens)
        $c = $plano.Contadores
        if ($interativo) { Show-UserTable -Usuarios @($alvos) -Plano $plano -Resultado }
        $st = if ($Script:Estado.Simulacao) { 'SIMULADO' } elseif ($c.Falhas -gt 0 -and $c.Removidos -eq 0) { 'FALHOU' } elseif ($c.Falhas -gt 0 -or $c.Abortados -gt 0) { 'PARCIAL' } else { 'CONCLUÍDO' }
        $ef = if ($Script:Estado.Simulacao -or $c.Removidos -eq 0) { 'Nenhum' } elseif (($c.Abortados + $c.Falhas) -gt 0) { 'Parcial' } else { 'Confirmado' }   # 7.10 (F3)
        # 7.11 (Q4) — já ausente/efeito não confirmado à parte do texto de sempre (só quando houver)
        $extra = '{0}{1}' -f $(if ($c.JaAusentes) { '; já ausentes={0}' -f $c.JaAusentes } else { '' }), $(if ($c.NaoConfirmados) { '; efeito não confirmado={0}' -f $c.NaoConfirmados } else { '' })
        Set-StatusModulo $nome $st -Realizado ($st -eq 'CONCLUÍDO') -Efeito $ef -EfeitosConfirmados $c.Removidos -EfeitosNaoRealizados ($c.Abortados + $c.Falhas) `
            -Resultado ('removidos={0}; abortados={1}; falhas={2}; simulados={3}{4}' -f $c.Removidos, $c.Abortados, $c.Falhas, $c.Simulados, $extra) `
            -Motivo ('regras {0}; SEM BACKUP; conta AD preservada' -f (($regrasEscopo | ForEach-Object { $Script:RotulosRegra[$_] }) -join ', ')) `
            -ItensProcessados $c.Removidos -ItensIgnorados ($c.Abortados + $c.Falhas) -Inicio $inicio -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds
        Add-EfeitosAlvosModulo -Nome $nome -Contadores $c   # 7.12 (N3) — efeito não confirmado / já ausentes à parte (campos aditivos)
    } finally {
        $Script:Estado.PoliticaAtiva = $anterior
    }
}
