# Manutenção Windows Unificada — módulo ManutencaoWindows
# 23-Selecao-SemBackup
# Novo na 7.9; carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos
# testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 23 — SELEÇÃO DE PERFIS SEM BACKUP (7.9)
#  Fluxo INTERATIVO único das exclusões sem backup do menu (submenu 5 e opção 13):
#    inventário reconciliado (seção 22) -> evidência por perfil (uso local,
#    proteções, presença no AD, privilégio) -> decisão única no contexto
#    SemBackupSelecao (Get-DecisaoPoliticaPerfil) -> seletor no console
#    (pré-seleção = elegíveis; bloqueados visíveis; administradores, serviços e
#    sistema omitidos e contados) -> plano final "SEM BACKUP" -> "EXCLUIR <n>"
#    -> por alvo: revalidação NOVA (sem cache) e remoção SÓ do perfil
#    (Remove-UserProfileControlled -Politica SemBackupSelecao) -> pós-condição.
#  Pré-seleção nunca executa sozinha. Nenhuma conta (local ou do AD) é removida.
#  Tarefas de CLI/RMM continuam com as regras documentadas (Local365/AD9Meses).
# =============================================================================

$Script:CategoriasOmissaoSelecao = [ordered]@{
    Administrador = @('ADMIN', 'AD_PRIVILEGIADA', 'PROTEGIDO_CONFIG')
    Servico       = @('DEPENDENCIA', 'SERVICO')
    Sistema       = @('INTERNA', 'RID', 'ESPECIAL')
}
# [NOME] (nome de conta reservada) NÃO omite: nome não prova classificação — o perfil fica visível e bloqueado
$Script:NomeModuloSelecaoSemBackup = 'Perfis sem backup (seleção)'
$Script:FiltrosSelecao = @('Todos', 'Elegiveis', 'Bloqueados', 'Selecionados')
$Script:RotulosFiltroSelecao = @{ Todos = 'todos'; Elegiveis = 'elegíveis'; Bloqueados = 'bloqueados'; Selecionados = 'selecionados' }

# ---- evidência e avaliação (somente leitura) --------------------------------

function Get-MapaProcessosPorSid {
    <#
      EFEITO (leitura; 7.9): UMA enumeração de processos para a avaliação da
      seleção -> mapa SID -> processos vivos. Dono indeterminado de processo
      vivo => Confiavel=$false (todos os alvos ficam bloqueados por
      [PROCESSO_INDET]). A revalidação antes da remoção usa Get-ProcessosPorSid
      por alvo. Nenhum processo é encerrado.
    #>
    $mapa = @{}; $ind = 0
    $procs = $null
    try { $procs = @(Get-CimInstance -ClassName Win32_Process -ErrorAction Stop | Where-Object { $_.ProcessId -gt 4 }) }
    catch { return [pscustomobject]@{ Confiavel = $false; Mapa = @{}; Erro = ('enumeração de processos falhou: {0}' -f (Get-ErroDescricao $_)) } }
    foreach ($pr in $procs) {
        $dono = $null
        try { $dono = Invoke-CimMethod -InputObject $pr -MethodName GetOwnerSid -ErrorAction Stop }
        catch { if (Get-Process -Id $pr.ProcessId -ErrorAction SilentlyContinue) { $ind++ }; continue }
        if ($null -eq $dono -or $dono.ReturnValue -ne 0) { if (Get-Process -Id $pr.ProcessId -ErrorAction SilentlyContinue) { $ind++ }; continue }
        $k = "$($dono.Sid)"
        if (-not $mapa.ContainsKey($k)) { $mapa[$k] = New-Object System.Collections.ArrayList }
        [void]$mapa[$k].Add([pscustomobject]@{ Nome = $pr.Name; ProcessId = $pr.ProcessId })
    }
    return [pscustomobject]@{ Confiavel = ($ind -eq 0); Mapa = $mapa; Erro = $(if ($ind) { '{0} processo(s) vivo(s) com proprietário indeterminado' -f $ind } else { $null }) }
}

function Get-MotivosProcessoSelecao {
    <# PURA (7.9): processos do SID na enumeração da avaliação -> [PROCESSO] (bloqueia) ou [PROCESSO_INDET] (indeterminado). Sem mapa: nada (a revalidação confere). #>
    param($Processos = $null, [string]$Sid)
    if (-not $Processos) { return @() }
    if ($Processos.Confiavel -ne $true) { return @(('[PROCESSO_INDET] processos do usuário não verificáveis: {0}' -f $(if ($Processos.Erro) { $Processos.Erro } else { 'enumeração incompleta' }))) }
    $l = @(if ($Processos.Mapa -and $Processos.Mapa.ContainsKey($Sid)) { @($Processos.Mapa[$Sid]) })
    if ($l.Count) { return @(('[PROCESSO] {0} processo(s) do usuário em execução ({1}) — nenhum processo é encerrado para liberar o perfil' -f $l.Count, ((@($l | Select-Object -First 3) | ForEach-Object { '{0}({1})' -f $_.Nome, $_.ProcessId }) -join ', '))) }
    return @()
}

function Get-EvidenciaPerfilSelecao {
    <#
      EFEITO (leitura; 7.9): evidências de UM perfil para a seleção sem backup:
      identidade, uso local (Get-UltimoUsoPerfil/Get-AvaliacaoUsoLocal),
      proteções (as MESMAS de todas as regras) e — conta de domínio com uso
      local de 270 dias ou mais, sem outra proteção — presença no AD e
      privilégio (tokenGroups), compartilhando topologia e busca do objeto da
      RODADA (-CacheAD). Ausência comprovada => sem privilégio no AD (a conta não
      existe lá); o administrador LOCAL continua conferido por SID.
    #>
    param($Perfil, $Admins, $ContasLocais, [string]$MachineSid, $Dependencias, $Referencia, [switch]$ConsultarAD, [hashtable]$CacheAD = $null,
          # Get-MapaProcessosPorSid da avaliação (sem ele, nada: a revalidação confere processos por alvo)
          $Processos = $null)
    $sid = "$($Perfil.SID)"
    $tipo = Get-TipoIdentidade -Sid $sid -ContasLocais $ContasLocais -MachineSid $MachineSid
    $uso = Get-UltimoUsoPerfil -Perfil $Perfil -ContasLocais $ContasLocais
    $loc = Get-AvaliacaoUsoLocal -Uso $uso -AgoraUtc $Referencia.AgoraUtc
    $motProc = @(Get-MotivosProcessoSelecao -Processos $Processos -Sid $sid)
    $prot = @(@(Get-MotivosProtecaoPerfil -Perfil $Perfil -Admins $Admins -ContasLocais $ContasLocais -MachineSid $MachineSid -Dependencias $Dependencias -Tipo $tipo) + $motProc)
    $origemLocal = ''
    if ($ContasLocais -and $ContasLocais.ContainsKey($sid) -and $ContasLocais[$sid].PSObject.Properties['Origem']) { $origemLocal = "$($ContasLocais[$sid].Origem)" }
    $pres = $null; $priv = $null; $consultou = $false
    if ($tipo -eq 'Domínio') {
        $lim270 = if ($Referencia.Vigente) { ([datetime]$Referencia.AgoraUtc).AddDays(-$Script:DiasSelecaoSemBackupForaAD) } else { $null }
        $precisa = $ConsultarAD -and $Referencia.Vigente -and $loc.Estado -eq 'Valido' -and ([datetime]$loc.UltimoUsoUtc) -le $lim270 -and (Test-PrecisaPrivilegioAD -Tipo $tipo -Motivos $prot)
        if ($precisa) {
            $consultou = $true
            $pres = Get-EvidenciaPresencaAD -Sid $sid -Tipo $tipo -MachineSid $MachineSid -CacheAD $CacheAD -Consultar
            if ($pres.Estado -eq 'AusenteComprovado') {
                $priv = [pscustomobject]@{ Privilegiada = $false; Codigo = 'AD_CONTA_AUSENTE'; Motivo = 'conta inexistente no AD (ausência comprovada): nenhum privilégio no AD' }
            } else {
                $priv = Get-PrivilegioContaAD -Sid $sid -CacheTopologia $CacheAD
            }
            $prot = @(@(Get-MotivosProtecaoPerfil -Perfil $Perfil -Admins $Admins -ContasLocais $ContasLocais -MachineSid $MachineSid -Dependencias $Dependencias -Tipo $tipo -PrivilegioAD $priv) + $motProc)
        } else {
            $pres = Get-AvaliacaoPresencaAD -Sid $sid -Tipo $tipo -MachineSid $MachineSid -Consultado $false
        }
    } else {
        $pres = Get-AvaliacaoPresencaAD -Sid $sid -Tipo $tipo -MachineSid $MachineSid -OrigemContaLocal $origemLocal
    }
    return [pscustomobject]@{
        Sid = $sid; Nome = (Split-Path $Perfil.LocalPath -Leaf); Caminho = $Perfil.LocalPath; Tipo = $tipo; SemPerfil = $false
        Uso = $uso; Local = $loc; PresencaAD = $pres; PrivilegioAD = $priv; Protecoes = $prot; ADConsultado = $consultou
        AD = $null; EvidenciaAD = $null
    }
}

function Get-CategoriaOmissaoSelecao {
    <# PURA (7.9): categoria de OMISSÃO de um alvo (Administrador | Servico | Sistema) pelos códigos COMPROVADOS das proteções; $null = visível. Indeterminado nunca é omitido. #>
    param([object[]]$Motivos = @())
    $cod = @(@($Motivos) | ForEach-Object { if ("$_" -match '^\[([A-Z0-9_]+)\]') { $Matches[1] } })
    foreach ($k in $Script:CategoriasOmissaoSelecao.Keys) { if (@($cod | Where-Object { $Script:CategoriasOmissaoSelecao[$k] -contains $_ }).Count) { return $k } }
    return $null
}

function ConvertTo-ItemSelecao {
    <# PURA (7.9): evidência + decisão + item do inventário -> linha do seletor e do relatório (sem objetos .NET/CIM). #>
    param($Evidencia, $Decisao, $Inventario, [string]$Autoridade = '')
    $iso = { param($d) if ($d) { ([datetime]$d).ToString('o') } else { $null } }
    $p = $Evidencia.PresencaAD
    return [pscustomobject]@{
        Chave = $Inventario.Chave; Numero = 0; Nome = $Evidencia.Nome; Autoridade = $Autoridade; SID = $Evidencia.Sid; Caminho = $Evidencia.Caminho; Tipo = $Evidencia.Tipo; SemPerfil = $false
        Inventario = $Inventario.Estado; FontesInventario = @($Inventario.Fontes)
        Regra = $Decisao.Regra; RegraRotulo = $Decisao.Rotulo; Ramo = $Decisao.Ramo; VersaoRegra = $Decisao.VersaoRegra
        Estado = $Decisao.Estado; Elegivel = [bool]$Decisao.Elegivel; Backup = $Decisao.Backup; Acoes = @($Decisao.Acoes)
        Motivos = @($Decisao.Motivos); Explicacao = $Decisao.Explicacao; Origem = $Decisao.Origem
        DiasSemUsoLocal = $Decisao.DiasSemUsoLocal; UltimoUsoLocalUtc = (& $iso $Decisao.Datas.LocalUtc); FonteLocal = $Decisao.Datas.LocalFonte; LocalEstado = $Decisao.Datas.LocalEstado
        PresencaAD = $(if ($p) { [pscustomobject]@{ Estado = $p.Estado; ForaAD = [bool]$p.ForaAD; Codigo = $p.Codigo; Motivo = $p.Motivo; Fonte = $p.Fonte; Cobertura = $p.Cobertura
                                                       DominioDns = $p.DominioDns; Servidor = $p.Servidor; Habilitada = $p.Habilitada; ConsultadoEmUtc = $p.ConsultadoEmUtc; IdadeSeg = $p.IdadeSeg
                                                       # 7.10 (F2) — a prova: réplicas graváveis esperadas, as que responderam, falhas e o porquê
                                                       Esperados = @($(if ($p.PSObject.Properties['Esperados']) { $p.Esperados })); Respondentes = @($(if ($p.PSObject.Properties['Respondentes']) { $p.Respondentes }))
                                                       Falhas = @($(if ($p.PSObject.Properties['Falhas']) { $p.Falhas })); Justificativa = $(if ($p.PSObject.Properties['Justificativa']) { $p.Justificativa } else { $null }) } } else { $null })
        EstadoAD = $(if ($p) { "$($p.Estado)" } else { 'NaoConsultado' }); UltimoLogonADUtc = $null; ADConsultado = [bool]$Evidencia.ADConsultado
        Privilegio = $(if ($Evidencia.PrivilegioAD) { [pscustomobject]@{ Privilegiada = $Evidencia.PrivilegioAD.Privilegiada; Codigo = $Evidencia.PrivilegioAD.Codigo; Motivo = $Evidencia.PrivilegioAD.Motivo } } else { $null })
        Decisao = $Decisao; PreSelecionado = $false; Selecionado = $false; EscolhaOperador = $null
        Revalidacao = $null; Acao = 'nenhuma'; BackupResultado = $null; PosCondicao = $null; ResultadoExecucao = $null
    }
}

function ConvertTo-ItemSelecaoInventario {
    <# PURA (7.9): resíduo do inventário (pasta órfã, registro sem perfil, inconsistência) -> linha BLOQUEADA do seletor. #>
    param($Inventario, $UltimoUsoUtc = $null, [double]$Dias = -1)
    $nome = if ($Inventario.Caminho) { "$($Inventario.Caminho)".TrimEnd('\') -replace '^.*\\', '' } else { '(sem caminho)' }   # folha sem Split-Path (PURA)
    $tipoTxt = switch ("$($Inventario.Estado)") { 'PastaOrfa' { 'Pasta órfã' } 'SomenteRegistro' { 'Registro sem perfil' } 'ForaDaRaiz' { 'Fora da raiz' } default { 'Inconsistente' } }
    return [pscustomobject]@{
        Chave = $Inventario.Chave; Numero = 0; Nome = $nome; Autoridade = $tipoTxt; SID = $Inventario.Sid; Caminho = $Inventario.Caminho; Tipo = $tipoTxt; SemPerfil = $false
        Inventario = $Inventario.Estado; FontesInventario = @($Inventario.Fontes)
        Regra = 'Nenhuma'; RegraRotulo = 'nenhuma'; Ramo = $null; VersaoRegra = $Script:VersaoRegraSelecaoSemBackup
        Estado = 'Bloqueado'; Elegivel = $false; Backup = 'NaoSeAplica'; Acoes = @()
        Motivos = @($Inventario.Motivos); Explicacao = 'inventário: {0}' -f ((@($Inventario.Motivos)) -join ' · '); Origem = ''
        DiasSemUsoLocal = $(if ($Dias -ge 0) { $Dias } else { $null }); UltimoUsoLocalUtc = $(if ($UltimoUsoUtc) { ([datetime]$UltimoUsoUtc).ToString('o') } else { $null }); FonteLocal = 'nenhuma'; LocalEstado = 'NaoAvaliado'
        PresencaAD = $null; EstadoAD = 'NaoConsultado'; UltimoLogonADUtc = $null; ADConsultado = $false; Privilegio = $null
        Decisao = $null; PreSelecionado = $false; Selecionado = $false; EscolhaOperador = $null
        Revalidacao = $null; Acao = 'nenhuma'; BackupResultado = $null; PosCondicao = $null; ResultadoExecucao = $null
    }
}

function Get-ContadoresSelecao {
    <# PURA (7.9): contadores do plano da seleção — visíveis, elegíveis, selecionados, bloqueados por estado, omitidos por categoria, resíduos do inventário, presença no AD e resultado. #>
    param([object[]]$Itens = @(), [object[]]$Omitidos = @())
    $it = @(@($Itens) | Where-Object { $_ }); $om = @(@($Omitidos) | Where-Object { $_ })
    $n = { param($l, $f) @($l | Where-Object $f).Count }
    $proj = @(foreach ($x in $it) { $ax = "$($x.Acao)"; if ($ax -and $ax -ne 'nenhuma') { Get-ProjecaoAlvoExclusao -Item $x } })   # só alvos executados
    return [pscustomobject][ordered]@{
        Visiveis = $it.Count; Elegiveis = (& $n $it { $_.Elegivel }); Autorizados = (& $n $it { $_.Estado -eq 'Autorizado' }); NaoAutorizados = (& $n $it { $_.Estado -eq 'NaoAutorizado' })
        PreSelecionados = (& $n $it { $_.PreSelecionado }); Selecionados = (& $n $it { $_.Selecionado })
        Bloqueados = (& $n $it { $_.Estado -eq 'Bloqueado' }); Indeterminados = (& $n $it { $_.Estado -eq 'Indeterminado' }); Preservados = (& $n $it { $_.Estado -eq 'Preservado' })
        Ramo364 = (& $n $it { $_.Ramo -eq 'Local364' -and $_.Elegivel }); Ramo270ForaAD = (& $n $it { $_.Ramo -eq 'Local270ForaAD' -and $_.Elegivel })
        Omitidos = $om.Count; OmitidosAdministrador = (& $n $om { $_.Categoria -eq 'Administrador' }); OmitidosServico = (& $n $om { $_.Categoria -eq 'Servico' }); OmitidosSistema = (& $n $om { $_.Categoria -eq 'Sistema' })
        PastasOrfas = (& $n $it { $_.Inventario -eq 'PastaOrfa' }); Inconsistentes = (& $n $it { $_.Inventario -in @('Inconsistente', 'SomenteRegistro', 'ForaDaRaiz') })
        ADPresente = (& $n $it { $_.EstadoAD -eq 'Presente' }); ADAusenteComprovado = (& $n $it { $_.EstadoAD -eq 'AusenteComprovado' }); LocalConfirmada = (& $n $it { $_.EstadoAD -eq 'LocalConfirmada' })
        ADNaoConsultado = (& $n $it { $_.EstadoAD -eq 'NaoConsultado' }); ADIndeterminado = (& $n $it { $_.EstadoAD -in @('Indeterminado', 'Erro', 'Timeout') })
        Removidos = (& $n $it { $_.Acao -eq 'Removido' }); Simulados = (& $n $it { $_.Acao -eq 'Simulado' })
        Abortados = (& $n $it { "$($_.Acao)" -like 'Abortado*' }); Falhas = (& $n $it { "$($_.Acao)" -like 'Falha*' -or "$($_.Acao)" -like 'Erro*' -or "$($_.Acao)" -like 'Não removido*' })   # 7.10 (F3)
        # 7.11 (Q4/Q5) — pela projeção central (uma vez por alvo): já ausentes e efeito/pós-condição não confirmados
        JaAusentes = @($proj | Where-Object { $_.Categoria -eq 'JaAusente' }).Count; NaoConfirmados = @($proj | Where-Object { $_.Efeito -eq 'NaoConfirmado' }).Count
    }
}

function Get-StatusPresencaRodada {
    <# PURA (7.9): situação agregada das consultas de PRESENÇA de uma rodada: NaoConsultada | Completa | Parcial | Indisponivel. #>
    param([object[]]$Itens = @())
    $c = @(@($Itens) | Where-Object { $_ -and $_.ADConsultado })
    if ($c.Count -eq 0) { return 'NaoConsultada' }
    $ok = @($c | Where-Object { $_.EstadoAD -in @('Presente', 'AusenteComprovado') }).Count
    if ($ok -eq $c.Count) { return 'Completa' }
    if (@($c | Where-Object { $_.EstadoAD -in @('Erro', 'Timeout') -or ($_.PresencaAD -and $_.PresencaAD.Codigo -in @('AD_ADAPTADOR', 'AD_DOMINIO_NAO_RESOLVIDO')) }).Count -eq $c.Count) { return 'Indisponivel' }
    return 'Parcial'
}

function Get-AvaliacaoSelecaoSemBackup {
    <#
      7.9 — AVALIAÇÃO (somente leitura) da seleção sem backup: inventário
      reconciliado, evidência e decisão de CADA perfil registrado; resíduos do
      inventário visíveis e bloqueados; administradores, contas de serviço e
      perfis de sistema COMPROVADOS omitidos (contados por categoria).
      Publica o plano em $Script:Estado.SelecaoSemBackup.Plano e no histórico.
      Nada é removido, copiado ou gravado no AD aqui.
    #>
    param([switch]$ConsultarAD, [string]$Origem = 'Menu', [string]$Modo = 'Avaliacao')
    $aut0 = Get-DecisaoAutorizacaoExclusao -Politica 'SemBackupSelecao'
    $plano = [ordered]@{
        Versao = $Script:Versao; Contexto = 'SemBackupSelecao'; Politica = 'SemBackupSelecao'; Escopo = 'SemBackupSelecao'; VersaoRegra = $Script:VersaoRegraSelecaoSemBackup
        Criterio = ('uso local há {0} dias ou mais, OU há {1} dias ou mais com a conta comprovadamente FORA do AD (ausência comprovada ou conta local confirmada); datas exatas em UTC; SEM BACKUP; remove só o perfil local' -f $Script:DiasSelecaoSemBackupLocal, $Script:DiasSelecaoSemBackupForaAD)
        Origem = $Origem; Modo = $Modo; RunId = $Script:Estado.RunId; InicioParedeUtc = (Get-RelogioParedeUtc).ToString('o'); ColetadaEmSeg = (Get-SegundosMonotonicos)
        ReferenciaVigente = $false; ReferenciaTemporal = $null; ReferenciaUtc = $null; Limites = $null
        ADConsultado = [bool]$ConsultarAD; StatusConsultaAD = 'NaoConsultada'
        Autorizada = [bool]$aut0.Autorizado; MotivosAutorizacao = @($aut0.Motivos); Backup = 'SEM BACKUP (regra da seleção)'
        Inventario = $null; Falha = $null
        Itens = New-Object System.Collections.ArrayList; Omitidos = New-Object System.Collections.ArrayList; Contadores = $null
    }
    $perfis = @()
    try { $perfis = @(Get-CimInstance -ClassName Win32_UserProfile -ErrorAction Stop) }
    catch {
        $plano.Falha = ('Win32_UserProfile falhou: {0}' -f (Get-ErroDescricao $_))
        Write-Log ('{0}. Nenhuma avaliação.' -f $plano.Falha) 'ERRO'
        $plano.Contadores = Get-ContadoresSelecao @()
        $obj = [pscustomobject]$plano; Add-PlanoHistorico -Plano $obj; return $obj
    }
    $pl = Read-ProfileListRegistro
    $pastas = Read-PastasPerfisRaiz -Raiz $Script:RaizPerfis
    $inv = Merge-InventarioPerfis -Cim $perfis -ProfileList $pl -Pastas $pastas -Raiz $Script:RaizPerfis
    $plano.Inventario = [pscustomobject]@{ Completo = $inv.Completo; Motivos = @($inv.Motivos); Perfis = $perfis.Count; EntradasProfileList = @(if ($pl) { $pl.Entradas }).Count; Pastas = @(if ($pastas) { $pastas.Pastas }).Count }
    $admins = Get-SidsAdministradores
    $contas = Get-ContasLocaisMap
    $machineSid = Get-MachineSid
    $deps = Get-DependenciasDeContas
    $procs = Get-MapaProcessosPorSid
    $null = Test-ReferenciaTemporal -Perfis $perfis
    $null = Update-SessoesAmbiente
    $ref = Get-ReferenciaTemporalDecisao
    $plano.ReferenciaVigente = [bool]$ref.Vigente; $plano.ReferenciaTemporal = $Script:Estado.MotivoReferenciaTemporal
    if ($ref.Vigente) {
        $ag = [datetime]$ref.AgoraUtc
        $plano.ReferenciaUtc = $ag.ToString('o')
        $plano.Limites = [pscustomobject]@{ AgoraUtc = $ag.ToString('o'); Local364Utc = $ag.AddDays(-$Script:DiasSelecaoSemBackupLocal).ToString('o'); Local270Utc = $ag.AddDays(-$Script:DiasSelecaoSemBackupForaAD).ToString('o') }
    }
    Write-Log ('Seleção sem backup — regra v{0}: {1}; referência {2}; consulta AD: {3}; autorização: {4}.' -f $Script:VersaoRegraSelecaoSemBackup, $plano.Criterio,
        $(if ($ref.Vigente) { $plano.ReferenciaUtc } else { 'NÃO vigente — nenhuma idade é comprovada' }), $(if ($ConsultarAD) { 'sim (somente leitura)' } else { 'não' }),
        $(if ($aut0.Autorizado) { 'concedida' } else { (@($aut0.Motivos) -join ' / ') })) 'INFO'
    $cache = @{}
    $prazoAnt = $Script:PrazoAvaliacaoADSeg
    if ($ConsultarAD) { $Script:PrazoAvaliacaoADSeg = (Get-SegundosMonotonicos) + 60 * [Math]::Max(1, [int]$Script:Config.TempoMaximoAvaliacaoADMinutos) }
    $perm = @{}
    try {
        foreach ($e in @($inv.Itens)) {
            if ($e.Estado -eq 'Especial') {
                [void]$plano.Omitidos.Add([pscustomobject]@{ Chave = $e.Chave; SID = $e.Sid; Nome = $(if ($e.Caminho) { Split-Path $e.Caminho -Leaf } else { $e.Sid }); Categoria = 'Sistema'; Motivo = '[ESPECIAL] perfil especial do Windows' }); continue
            }
            if ($e.Estado -ne 'Registrado') {
                $u = $null; $d = -1
                if ($e.Perfil -and $e.Perfil.LastUseTime -and $ref.Vigente) { try { $u = ([datetime]$e.Perfil.LastUseTime).ToUniversalTime(); $d = ([datetime]$ref.AgoraUtc - $u).TotalDays } catch { } }
                [void]$plano.Itens.Add((ConvertTo-ItemSelecaoInventario -Inventario $e -UltimoUsoUtc $u -Dias $d)); continue
            }
            $ev = Get-EvidenciaPerfilSelecao -Perfil $e.Perfil -Admins $admins -ContasLocais $contas -MachineSid $machineSid -Dependencias $deps -Referencia $ref -ConsultarAD:$ConsultarAD -CacheAD $cache -Processos $procs
            if (-not $perm.ContainsKey($ev.Tipo)) {
                $perm[$ev.Tipo] = Get-AutorizacaoRegra -Regra 'SemBackupSelecao' -Tipo $ev.Tipo -Config $Script:Config -ModoEfetivo $Script:Estado.ModoEfetivo -DestrutivoBloqueado ([bool]$Script:Estado.DestrutivoBloqueado)
            }
            $dec = Get-DecisaoPoliticaPerfil -Evidencia $ev -Referencia $ref -Permissoes ([pscustomobject]@{ SemBackupSelecao = $perm[$ev.Tipo] }) -Contexto 'SemBackupSelecao'
            $cat = Get-CategoriaOmissaoSelecao -Motivos @($dec.Protecoes)
            if ($cat) {
                [void]$plano.Omitidos.Add([pscustomobject]@{ Chave = $e.Chave; SID = $ev.Sid; Nome = $ev.Nome; Categoria = $cat; Motivo = (@($dec.Protecoes | Where-Object { $_ }) | Select-Object -First 2) -join ' / ' })
                continue
            }
            $aut = switch ($ev.Tipo) { 'Local' { $env:COMPUTERNAME + ' (local)' } 'Órfão local' { $env:COMPUTERNAME + ' (local, conta removida)' } 'Domínio' { $(if ($ev.PresencaAD -and $ev.PresencaAD.DominioDns) { $ev.PresencaAD.DominioDns } else { 'domínio' }) } 'EntraID' { 'Microsoft Entra ID' } default { 'identidade indeterminada' } }
            [void]$plano.Itens.Add((ConvertTo-ItemSelecao -Evidencia $ev -Decisao $dec -Inventario $e -Autoridade $aut))
        }
    } finally { $Script:PrazoAvaliacaoADSeg = $prazoAnt }
    foreach ($i in $plano.Itens) { $i.PreSelecionado = ($plano.Autorizada -and $i.Estado -eq 'Autorizado') }
    if ($ConsultarAD) { $plano.StatusConsultaAD = Get-StatusPresencaRodada -Itens @($plano.Itens) }
    $plano.Contadores = Get-ContadoresSelecao -Itens @($plano.Itens) -Omitidos @($plano.Omitidos)
    foreach ($i in $plano.Itens) {
        Write-Log ('SELECAO | {0} | {1} | {2} | {3} | ramo {4} | dias {5} | presença AD {6} | {7}' -f $i.Estado, $i.Nome, $i.SID, $i.Tipo, $(if ($i.Ramo) { $i.Ramo } else { '—' }),
            $(if ($null -ne $i.DiasSemUsoLocal) { [Math]::Floor([double]$i.DiasSemUsoLocal) } else { 'sem prova' }), $i.EstadoAD, $(if ($i.Elegivel) { $i.Explicacao } else { (@($i.Motivos) -join ' / ') })) $(if ($i.Elegivel) { 'INFO' } else { 'DETAL' }) -SemConsole:(-not $i.Elegivel)
    }
    $c = $plano.Contadores
    Write-Log ('Seleção sem backup — {0} visível(is) | elegíveis {1} (364 dias: {2}; 270 dias fora do AD: {3}) | bloqueados {4} | indeterminados {5} | preservados {6} | omitidos {7} (administradores {8}, serviços {9}, sistema {10}) | consulta AD: {11}' -f `
        $c.Visiveis, $c.Elegiveis, $c.Ramo364, $c.Ramo270ForaAD, $c.Bloqueados, $c.Indeterminados, $c.Preservados, $c.Omitidos, $c.OmitidosAdministrador, $c.OmitidosServico, $c.OmitidosSistema, $plano.StatusConsultaAD) 'INFO'
    $obj = [pscustomobject]$plano
    Add-PlanoHistorico -Plano $obj
    return $obj
}

# ---- modelo da seleção (PURO sobre o modelo recebido) -----------------------

function New-ModeloSelecao {
    <#
      PURA (7.9): modelo do seletor — itens numerados numa ordem ESTÁVEL
      (elegíveis primeiro, depois indeterminados, bloqueados e preservados; por
      nome), seleção por CHAVE (SID + caminho canônico, nunca pelo número da
      linha), pré-seleção = elegíveis autorizados (-Habilitada). Os números são
      rótulos desta tela; filtro e página não os mudam.
    #>
    param([object[]]$Itens = @(), [bool]$Habilitada = $true)
    $ordemEstado = @{ Autorizado = 0; NaoAutorizado = 1; Indeterminado = 2; Bloqueado = 3; Preservado = 4 }
    $lista = @(@($Itens) | Where-Object { $_ } | Sort-Object @{ Expression = { if ($ordemEstado.ContainsKey("$($_.Estado)")) { $ordemEstado["$($_.Estado)"] } else { 9 } } }, @{ Expression = { "$($_.Nome)" } }, @{ Expression = { "$($_.Chave)" } })
    $n = 0; foreach ($i in $lista) { $n++; $i.Numero = $n }
    $sel = @{}
    if ($Habilitada) { foreach ($i in $lista) { if ($i.Estado -eq 'Autorizado') { $sel["$($i.Chave)"] = $true } } }
    # CacheTextos: quebra de texto de cada perfil por "largura|chave" (o texto do item não muda dentro do modelo; a
    # marca [x]/[ ] não entra na altura) — o redesenho a cada tecla não refaz 1000 quebras
    return [pscustomobject]@{ Itens = @($lista); Selecao = $sel; Desmarcados = @{}; Filtro = 'Todos'; Pagina = 0; Habilitada = $Habilitada; PreSelecao = @($sel.Keys); CacheTextos = @{} }
}

function Test-ItemSelecionavel {
    <# PURA (7.9): o item pode ser marcado? Só com a seleção habilitada e o item AUTORIZADO (elegível + consentimento + permissões do tipo). #>
    param($Modelo, $Item)
    return [bool]($Modelo.Habilitada -and $Item -and "$($Item.Estado)" -eq 'Autorizado')
}

function Set-ItemSelecao {
    <# PURA sobre o modelo (7.9): alterna os itens de -Numeros (rótulos estáveis). Bloqueado nunca é marcado: volta a mensagem com o motivo. #>
    param($Modelo, [int[]]$Numeros = @())
    $msgs = New-Object System.Collections.ArrayList
    $itens = @($Modelo.Itens)
    foreach ($num in @($Numeros)) {
        # o número é a POSIÇÃO (New-ModeloSelecao numera 1..N na ordem estável): acesso direto, conferido — antes, uma
        # varredura da lista por número (intervalo "1-1000" = 1 milhão de comparações)
        $it = if ($num -ge 1 -and $num -le $itens.Count -and $itens[$num - 1].Numero -eq $num) { $itens[$num - 1] } else { @($itens | Where-Object { $_.Numero -eq $num }) | Select-Object -First 1 }
        if (-not $it) { [void]$msgs.Add(('[{0}] não existe.' -f $num)); continue }
        if (-not (Test-ItemSelecionavel -Modelo $Modelo -Item $it)) {
            [void]$msgs.Add(('[{0}] {1} não é selecionável ({2}): {3}' -f $num, $it.Nome, $it.Estado, $(if (@($it.Motivos).Count) { @($it.Motivos)[0] } else { 'fora dos critérios' }))); continue
        }
        $k = "$($it.Chave)"
        if ($Modelo.Selecao.ContainsKey($k)) { $Modelo.Selecao.Remove($k); $Modelo.Desmarcados[$k] = $true }
        else { $Modelo.Selecao[$k] = $true; if ($Modelo.Desmarcados.ContainsKey($k)) { $Modelo.Desmarcados.Remove($k) } }
    }
    return @($msgs)
}

function Set-SelecaoTodos {
    <# PURA sobre o modelo (7.9): -Marcar => todos os SELECIONÁVEIS (nunca um bloqueado); senão desmarca todos (lembrando a escolha do operador). #>
    param($Modelo, [bool]$Marcar = $true)
    foreach ($it in @($Modelo.Itens)) {
        $k = "$($it.Chave)"
        if ($Marcar) { if (Test-ItemSelecionavel -Modelo $Modelo -Item $it) { $Modelo.Selecao[$k] = $true; if ($Modelo.Desmarcados.ContainsKey($k)) { $Modelo.Desmarcados.Remove($k) } } }
        elseif ($Modelo.Selecao.ContainsKey($k)) { $Modelo.Selecao.Remove($k); $Modelo.Desmarcados[$k] = $true }
    }
}

function Reset-SelecaoAutomatica {
    <# PURA sobre o modelo (7.9): volta à pré-seleção automática (todos os selecionáveis) e esquece as desmarcações. #>
    param($Modelo)
    $Modelo.Selecao.Clear(); $Modelo.Desmarcados.Clear()
    foreach ($it in @($Modelo.Itens)) { if (Test-ItemSelecionavel -Modelo $Modelo -Item $it) { $Modelo.Selecao["$($it.Chave)"] = $true } }
}

function Get-ItensVisiveisSelecao {
    <# PURA (7.9): itens do FILTRO atual (Todos | Elegiveis | Bloqueados | Selecionados), na ordem estável. #>
    param($Modelo)
    switch ("$($Modelo.Filtro)") {
        'Elegiveis'    { return @($Modelo.Itens | Where-Object { $_.Elegivel }) }
        'Bloqueados'   { return @($Modelo.Itens | Where-Object { -not $_.Elegivel }) }
        'Selecionados' { return @($Modelo.Itens | Where-Object { $Modelo.Selecao.ContainsKey("$($_.Chave)") }) }
        default        { return @($Modelo.Itens) }
    }
}

function Get-ItensSelecionados {
    <# PURA (7.9): os itens marcados (por chave), na ordem estável — só os selecionáveis contam. #>
    param($Modelo)
    return @($Modelo.Itens | Where-Object { $Modelo.Selecao.ContainsKey("$($_.Chave)") -and (Test-ItemSelecionavel -Modelo $Modelo -Item $_) })
}

function Merge-SelecaoReconsulta {
    <#
      PURA (7.9): modelo NOVO depois de uma reconsulta, preservando as escolhas
      por chave: marcado e ainda selecionável => continua marcado; marcado que
      deixou de ser selecionável => DESMARCADO e bloqueado, com mensagem e
      motivo; desmarcado pelo operador => continua desmarcado (nunca é
      remarcado em silêncio); chave nova selecionável => pré-selecionada.
    #>
    param($Modelo, [object[]]$Itens = @(), [bool]$Habilitada = $true)
    $novo = New-ModeloSelecao -Itens $Itens -Habilitada $Habilitada
    $antigas = @{}; foreach ($i in @($Modelo.Itens)) { $antigas["$($i.Chave)"] = $i }
    $msgs = New-Object System.Collections.ArrayList
    $novo.Selecao.Clear()
    foreach ($i in @($novo.Itens)) {
        $k = "$($i.Chave)"
        $sel = Test-ItemSelecionavel -Modelo $novo -Item $i
        if ($Modelo.Desmarcados.ContainsKey($k)) { $novo.Desmarcados[$k] = $true; continue }
        if ($Modelo.Selecao.ContainsKey($k)) {
            if ($sel) { $novo.Selecao[$k] = $true }
            else { [void]$msgs.Add(('{0}: desmarcado na reconsulta — {1} ({2})' -f $i.Nome, $i.Estado, $(if (@($i.Motivos).Count) { @($i.Motivos)[0] } else { 'fora dos critérios' }))) }
            continue
        }
        if ($sel) { $novo.Selecao[$k] = $true; if ($antigas.ContainsKey($k)) { [void]$msgs.Add(('{0}: passou a ser elegível na reconsulta e foi pré-selecionado' -f $i.Nome)) } }
    }
    $chavesNovas = @{}; foreach ($i in @($novo.Itens)) { $chavesNovas["$($i.Chave)"] = $true }   # conjunto: antes, uma varredura por chave (N x N)
    foreach ($k in @($Modelo.Selecao.Keys)) { if (-not $chavesNovas.ContainsKey($k)) { [void]$msgs.Add(('{0}: não aparece mais no inventário — removido da seleção' -f $(if ($antigas.ContainsKey($k)) { $antigas[$k].Nome } else { $k }))) } }
    $novo.Filtro = $Modelo.Filtro
    return [pscustomobject]@{ Modelo = $novo; Mensagens = @($msgs) }
}

# ---- renderização (PURA) -----------------------------------------------------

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
        $motivo = if ($it.Elegivel) { $(if ($it.Ramo -eq 'Local364') { 'ELEGÍVEL: 364 dias ou mais' } else { 'ELEGÍVEL: 270 dias ou mais + fora do AD' }) + $(if ($it.Estado -eq 'NaoAutorizado') { ' — sem consentimento: ' + (@($it.Motivos) | Select-Object -First 1) } else { '' }) }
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

# ---- interação (efeito: console) ----------------------------------------------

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
        if (-not $Silencioso) { try { Clear-Host } catch { } }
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
    if (-not $Silencioso) { try { Clear-Host } catch { } }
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

# ---- orquestração -------------------------------------------------------------

function ConvertTo-ResumoSelecaoRelatorio {
    <# PURA (7.9): seleção da sessão para o snapshot/relatório — regra, versão, referência, contadores, pré-seleção, escolha final e um registro por alvo. #>
    param($Selecao)
    if (-not $Selecao -or -not $Selecao.Plano) { return $null }
    $p = $Selecao.Plano
    return [pscustomobject][ordered]@{
        Regra = 'SemBackupSelecao'; VersaoRegra = $p.VersaoRegra; Criterio = $p.Criterio; ReferenciaUtc = $p.ReferenciaUtc; Limites = $p.Limites
        Natureza = $Selecao.Natureza; Modo = $p.Modo; Autorizada = $p.Autorizada; MotivosAutorizacao = @($p.MotivosAutorizacao)
        StatusConsultaAD = $p.StatusConsultaAD; Inventario = $p.Inventario; Contadores = $p.Contadores
        PreSelecao = @($Selecao.PreSelecao); SelecaoFinal = @($Selecao.SelecaoFinal); Confirmacao = $Selecao.Confirmacao; Origem = $(if ($Selecao.PSObject.Properties['Origem']) { $Selecao.Origem } else { $null })
        OperationId = $(if ($Selecao.PSObject.Properties['OperationId']) { $Selecao.OperationId } else { $null }); OperationIdAvaliacao = $(if ($p.PSObject.Properties['OperationId']) { $p.OperationId } else { $null })
        Omitidos = @($p.Omitidos | ForEach-Object { [pscustomobject]@{ SID = $_.SID; Nome = $_.Nome; Categoria = $_.Categoria; Motivo = $_.Motivo } })
        Alvos = @($p.Itens | ForEach-Object { [pscustomobject][ordered]@{
            Chave = $_.Chave; Nome = $_.Nome; SID = $_.SID; Caminho = $_.Caminho; Tipo = $_.Tipo; Autoridade = $_.Autoridade; Inventario = $_.Inventario
            Estado = $_.Estado; Elegivel = $_.Elegivel; Ramo = $_.Ramo; DiasSemUsoLocal = $_.DiasSemUsoLocal; UltimoUsoLocalUtc = $_.UltimoUsoLocalUtc; FonteLocal = $_.FonteLocal
            PresencaAD = $_.PresencaAD; PreSelecionado = $_.PreSelecionado; Selecionado = $_.Selecionado; EscolhaOperador = $_.EscolhaOperador
            Motivos = @($_.Motivos); Revalidacao = $_.Revalidacao; Acao = $_.Acao; Backup = 'Nenhum (regra)'; PosCondicao = $_.PosCondicao
            ResultadoExecucao = $(if ($_.PSObject.Properties['ResultadoExecucao']) { $_.ResultadoExecucao } else { $null }) } })
    }
}

function Invoke-SelecaoSemBackup {
    <#
      7.9 — FLUXO ÚNICO das exclusões sem backup do menu (submenu 5 item 3 e
      opção 13): avaliação -> seletor -> plano final -> "EXCLUIR <n>" -> por alvo
      Remove-UserProfileControlled -Politica SemBackupSelecao (revalidação
      nova; só o perfil). Sem consentimento (PermitirSelecaoSemBackup + versão
      da regra), modo Auditoria ou sem operador: só AVALIAÇÃO. Simulação: o
      mesmo fluxo, nenhuma alteração (efeitos previstos à parte).
      7.11.1 (D3) — o texto do módulo e da operação acrescenta "já ausentes=" /
      "efeito não confirmado=" quando houver (o de sempre continua igual), como
      o das políticas; "Já ausente" é registrado como INFO, não como aviso.
      7.12 (N3) — o registro do módulo ganha EfeitosNaoConfirmados/JaAusentes
      (Add-EfeitosAlvosModulo); a linha SELECAO-RESULTADO do log diz a fonte
      ilegível como "desconhecido" e a chave .bak (Get-TextoPosCondicaoPerfil).
    #>
    param([string]$Origem = 'Menu')
    $nome = $Script:NomeModuloSelecaoSemBackup
    Register-Solicitacao -Modulos @($nome) -Origem $Origem
    $aut = Get-DecisaoAutorizacaoExclusao -Politica 'SemBackupSelecao'
    $modo = if ($Script:Estado.ModoEfetivo -eq 'Auditoria' -or -not $aut.Autorizado) { 'Avaliacao' } elseif ($Script:Estado.Simulacao) { 'Simulacao' } else { 'Remocao' }
    if ($modo -eq 'Avaliacao' -and -not $aut.Autorizado) { Write-Log ('Seleção sem backup BLOQUEADA ({0}) — somente avaliação.' -f ((Get-CodigosMotivo @($aut.Motivos)) -join ',')) 'AVISO' }
    $interativo = -not ($Silencioso -or $NaoPausar)
    if (-not $interativo) { $modo = 'Avaliacao' }
    if ($modo -eq 'Remocao') {
        if (-not $Script:Ambiente.Administrador) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'privilégios insuficientes' -Realizado $false; return }
        if (-not (Enter-BloqueioManutencao)) { Set-StatusModulo $nome 'BLOQUEADO' -Motivo 'outra instância em execução' -Realizado $false; return }
    }
    Write-Titulo ('PERFIS SEM BACKUP — SELEÇÃO — {0}' -f $(switch ($modo) { 'Avaliacao' { 'AVALIAÇÃO (não remove)' } 'Simulacao' { 'SIMULAÇÃO (WhatIf)' } default { 'EXCLUSÃO' } }))
    $anterior = $Script:Estado.PoliticaAtiva
    $inicio = Get-Date; $sw = [Diagnostics.Stopwatch]::StartNew()
    $Script:Estado.SelecaoSemBackup = [pscustomobject]@{ Plano = $null; Natureza = $(switch ($modo) { 'Simulacao' { 'Simulada' } 'Remocao' { 'Real' } default { 'Leitura' } }); PreSelecao = @(); SelecaoFinal = @(); Confirmacao = 'NaoSolicitada'; OperationId = $null; Origem = $Origem }
    if ($null -ne $Script:Estado.SelecoesSemBackup) { [void]$Script:Estado.SelecoesSemBackup.Add($Script:Estado.SelecaoSemBackup) }
    try {
        $reav = { Get-AvaliacaoSelecaoSemBackup -ConsultarAD -Origem $Origem -Modo $modo }
        $plano = & $reav
        $Script:Estado.SelecaoSemBackup.Plano = $plano
        if ($plano.Falha) { Set-StatusModulo $nome 'FALHOU' -Motivo 'inventário de perfis indisponível' -Realizado $false; return }
        $Script:Estado.SelecaoSemBackup.PreSelecao = @($plano.Itens | Where-Object { $_.PreSelecionado } | ForEach-Object { $_.Chave })
        if (-not $interativo) {
            Set-StatusModulo $nome 'CONCLUÍDO' -Realizado $true -Resultado 'Levantamento' -Motivo ('{0} elegível(is); nenhuma seleção sem operador (avaliação)' -f $plano.Contadores.Elegiveis); return
        }
        $tentativas = 0
        $modeloAnt = $null; $msgReplan = ''   # 7.10.1 (M4) — a tela refeita depois de um REPLANEJAR parte das escolhas do operador
        while ($true) {
            $tentativas++
            $r = Show-SeletorSemBackup -Plano $plano -Habilitada ($modo -ne 'Avaliacao' -and $plano.Autorizada) -Reavaliar $reav -ModeloAnterior $modeloAnt -Mensagem $msgReplan
            $plano = $r.Plano; $Script:Estado.SelecaoSemBackup.Plano = $plano
            foreach ($i in $plano.Itens) {
                $i.Selecionado = $r.Modelo.Selecao.ContainsKey("$($i.Chave)") -and (Test-ItemSelecionavel -Modelo $r.Modelo -Item $i)
                $i.EscolhaOperador = $(if (-not (Test-ItemSelecionavel -Modelo $r.Modelo -Item $i)) { 'bloqueado' } elseif ($i.Selecionado -and $i.PreSelecionado) { 'manteve pré-seleção' } elseif ($i.Selecionado) { 'marcou' } elseif ($i.PreSelecionado) { 'desmarcou' } else { 'não marcou' })
            }
            if ($r.Acao -ne 'Continuar') {
                $Script:Estado.SelecaoSemBackup.Confirmacao = 'Cancelada'
                $plano.Contadores = Get-ContadoresSelecao -Itens @($plano.Itens) -Omitidos @($plano.Omitidos)
                Set-StatusModulo $nome $(if ($modo -eq 'Avaliacao') { 'CONCLUÍDO' } else { 'IGNORADO' }) -Realizado ($modo -eq 'Avaliacao') -Resultado $(if ($modo -eq 'Avaliacao') { 'Levantamento' } else { 'Cancelado' }) `
                    -Motivo $(if ($modo -eq 'Avaliacao') { '{0} elegível(is); seleção bloqueada: só avaliação' -f $plano.Contadores.Elegiveis } else { 'cancelado pelo operador na seleção' }); return
            }
            $sel = @(Get-ItensSelecionados -Modelo $r.Modelo)
            $Script:Estado.SelecaoSemBackup.SelecaoFinal = @($sel | ForEach-Object { $_.Chave })
            $conf = Confirm-SelecaoSemBackup -Selecionados $sel
            if ($conf -eq 'Replanejar' -and $tentativas -lt 3) {
                Write-Log 'Identidade/caminho de alvo mudou desde a seleção: REPLANEJANDO (nova avaliação).' 'AVISO'; $plano = & $reav; $Script:Estado.SelecaoSemBackup.Plano = $plano
                # 7.10.1 (M4) — antes a tela voltava do zero: tudo pré-selecionado de novo (inclusive o que o operador desmarcou) e sem explicação
                $modeloAnt = $r.Modelo
                $msgReplan = 'REPLANEJADO: a identidade ou o caminho de um alvo mudou desde a seleção (detalhe no log). Nova avaliação feita; suas escolhas foram mantidas por perfil — confira antes de continuar.'
                continue
            }
            if ($conf -ne 'Confirmado') {
                $Script:Estado.SelecaoSemBackup.Confirmacao = $(if ($conf -eq 'Replanejar') { 'Replanejar (limite)' } else { 'Recusada' })
                $plano.Contadores = Get-ContadoresSelecao -Itens @($plano.Itens) -Omitidos @($plano.Omitidos)
                Set-StatusModulo $nome 'IGNORADO' -Realizado $false -Motivo $(if ($conf -eq 'Replanejar') { 'identidade/caminho mudou repetidamente: replanejar' } else { 'confirmação "EXCLUIR <n>" não concedida' }); return
            }
            $Script:Estado.SelecaoSemBackup.Confirmacao = 'Confirmada'
            break
        }
        Add-SelecaoSessao -Alvos $sel
        $t0op = Get-SegundosMonotonicos
        Write-Log ('Seleção sem backup confirmada: {0} perfil(is) — SEM BACKUP; nenhuma conta removida.' -f $sel.Count) 'INFO'
        # 7.10 (F3) — resultado TIPADO por alvo e etapa (Remove-UserProfileControlled -Resultado); nada é inferido de contadores
        $cmdEx = Get-Command -Name Remove-UserProfileControlled -ErrorAction SilentlyContinue
        $comResultado = [bool]($cmdEx -and $cmdEx.Parameters -and $cmdEx.Parameters.ContainsKey('Resultado'))
        foreach ($a in $sel) {
            $res = @{}
            $ok = $false
            try {
                $u = [pscustomobject]@{ Nome = $a.Nome; SID = $a.SID; Perfil = $a.Caminho; Tipo = $a.Tipo; ContaLocal = $false; Ramo = $a.Ramo }
                $argsEx = @{ Usuario = $u; Dias = 0; Politica = 'SemBackupSelecao'; Decisao = $a.Decisao }
                if ($comResultado) { $argsEx.Resultado = $res }
                $ok = ((Remove-UserProfileControlled @argsEx) -eq $true)   # nunca [bool] de um objeto: só $true é sucesso
            } catch { Write-Log ('Erro inesperado em {0}: {1}. Seguindo com os demais.' -f $a.Nome, (Get-ErroDescricao $_)) 'ERRO'; $Script:Stats.UsuariosComFalha++ }
            $a.BackupResultado = $(if ($Script:Estado.Simulacao) { 'SEM BACKUP (simulação)' } else { 'SEM BACKUP (dispensado pela regra)' })
            if (-not $Script:Estado.Simulacao) {
                try { $a.PosCondicao = Get-PosCondicaoPerfil -Sid $a.SID -Caminho $a.Caminho }
                catch { $a.PosCondicao = [pscustomobject]@{ Completa = $false; Erro = (Get-ErroDescricao $_) } }
                # a regra não remove conta: ContaAusente ("não verificada" em Get-PosCondicaoPerfil) não pode virar "conta removida"
                if ($a.PosCondicao.PSObject.Properties['ContaAusente']) { $a.PosCondicao.ContaAusente = $null }
                # conta LOCAL: a pós-condição registra também que a conta foi PRESERVADA (a regra nunca a remove)
                if ("$($a.Tipo)" -eq 'Local') {
                    $aus = $null; try { $aus = Test-ContaLocalAusentePorSid -Sid $a.SID } catch { }
                    $a.PosCondicao | Add-Member -Force -NotePropertyName ContaLocalPreservada -NotePropertyValue $(if ($null -eq $aus) { $null } else { -not [bool]$aus })
                }
            }
            $des = Get-DesfechoAlvoExclusao -Resultado $(if ($comResultado) { $res } else { $null }) -Ok $ok -PosCondicao $a.PosCondicao -Simulacao ([bool]$Script:Estado.Simulacao)
            $a.Acao = $des.Acao; $a.Revalidacao = $des.Revalidacao; $a.ResultadoExecucao = $des.Resultado
        }
        $plano.Contadores = Get-ContadoresSelecao -Itens @($plano.Itens) -Omitidos @($plano.Omitidos)
        $c = $plano.Contadores
        # 7.11.1 (D3) — já ausentes / efeito não confirmado à parte do texto de sempre (só quando houver), como em Invoke-PoliticasPerfis
        $extra = '{0}{1}' -f $(if ($c.JaAusentes) { '; já ausentes={0}' -f $c.JaAusentes } else { '' }), $(if ($c.NaoConfirmados) { '; efeito não confirmado={0}' -f $c.NaoConfirmados } else { '' })
        # OperationId da EXECUÇÃO (a avaliação tem o seu, no plano) e um registro por alvo com a pós-condição
        $op = Add-OperacaoRegistro -Tipo 'SelecaoSemBackup' -Rotulo ('seleção sem backup (regra v{0})' -f $Script:VersaoRegraSelecaoSemBackup) -Modulo 'Perfis' `
            -Itens $(if ($Script:Estado.Simulacao) { $c.Simulados } else { $c.Removidos }) -Ignorados ($c.Abortados + $c.Falhas) -InicioSeg $t0op `
            -Resultado ('removidos={0}; abortados={1}; falhas={2}; simulados={3}{4}' -f $c.Removidos, $c.Abortados, $c.Falhas, $c.Simulados, $extra)
        $Script:Estado.SelecaoSemBackup.OperationId = $op.OperationId
        foreach ($a in $sel) {
            $a | Add-Member -Force -NotePropertyName OperationId -NotePropertyValue $op.OperationId
            $pc = if ($a.PosCondicao) { Get-TextoPosCondicaoPerfil -PosCondicao $a.PosCondicao -Log } else { 'não verificada (simulação ou abortado)' }   # 7.12 — desconhecido e .bak
            Write-Log ('SELECAO-RESULTADO | {0} | {1} | {2} | {3} | critério {4} | {5} | pós-condição: {6}' -f $op.OperationId, $a.Nome, $a.SID, $a.Acao, $a.Ramo, $a.BackupResultado, $pc) $(if ($a.Acao -in @('Removido', 'Simulado', 'Já ausente')) { 'INFO' } else { 'AVISO' })
        }
        $st = if ($Script:Estado.Simulacao) { 'SIMULADO' } elseif ($c.Falhas -gt 0 -and $c.Removidos -eq 0) { 'FALHOU' } elseif ($c.Falhas -gt 0 -or $c.Abortados -gt 0) { 'PARCIAL' } else { 'CONCLUÍDO' }
        # 7.10 (F3) — efeito REAL confirmado à parte da conclusão (um removido + um abortado = PARCIAL com efeito parcial)
        $ef = if ($Script:Estado.Simulacao -or $c.Removidos -eq 0) { 'Nenhum' } elseif (($c.Abortados + $c.Falhas) -gt 0) { 'Parcial' } else { 'Confirmado' }
        Set-StatusModulo $nome $st -Realizado ($st -eq 'CONCLUÍDO') -Efeito $ef -EfeitosConfirmados $c.Removidos -EfeitosNaoRealizados ($c.Abortados + $c.Falhas) `
            -Resultado ('removidos={0}; abortados={1}; falhas={2}; simulados={3}{4}' -f $c.Removidos, $c.Abortados, $c.Falhas, $c.Simulados, $extra) `
            -Motivo 'seleção sem backup (364 dias ou mais, ou 270 dias ou mais fora do AD); só o perfil; contas preservadas' `
            -ItensProcessados $c.Removidos -ItensIgnorados ($c.Abortados + $c.Falhas) -Inicio $inicio -Fim (Get-Date) -DuracaoSegundos $sw.Elapsed.TotalSeconds
        Add-EfeitosAlvosModulo -Nome $nome -Contadores $c   # 7.12 (N3) — efeito não confirmado / já ausentes à parte (campos aditivos)
    } finally { $Script:Estado.PoliticaAtiva = $anterior }
}
