# Manutenção Windows Unificada — módulo ManutencaoWindows
# 23-Selecao-SemBackup
# 8.0.0 — divisão por tamanho (partes com até 600 linhas): 11 função(ões) foram para 23b-Selecao-SemBackup-Tela.ps1, com o mesmo texto.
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
    <# PURA (7.9): contadores do plano da seleção — visíveis, elegíveis, selecionados, bloqueados por estado, omitidos por categoria, resíduos do inventário, presença no AD e resultado.
       7.3.0 (refatoração): usa o acumulador comum sem alterar campos, ordem ou prioridades da projeção central. #>
    param([object[]]$Itens = @(), [object[]]$Omitidos = @())
    return (Get-ContadoresAlvosExclusao -Itens $Itens -Omitidos $Omitidos -Contexto 'Selecao')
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
                if ($e.Perfil -and $e.Perfil.LastUseTime -and $ref.Vigente) { try { $u = ([datetime]$e.Perfil.LastUseTime).ToUniversalTime(); $d = ([datetime]$ref.AgoraUtc - $u).TotalDays } catch { <# data de último uso ilegível: fica sem data (dias = -1) #> } }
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
    <# PURA (7.9): o item pode ser marcado? Só com a seleção habilitada e o item AUTORIZADO (elegível + autorização do tipo; 7.3.4: sem consentimento em chave). #>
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

# ---- interação (efeito: console) ----------------------------------------------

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
      nova; só o perfil). Modo Auditoria, operações destrutivas travadas ou sem
      operador: só AVALIAÇÃO (7.3.4 — não há mais consentimento em chave:
      PermitirSelecaoSemBackup e VersaoRegraSelecaoSemBackup são legadas).
      Simulação: o mesmo fluxo, nenhuma alteração (efeitos previstos à parte).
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
                    $aus = $null; try { $aus = Test-ContaLocalAusentePorSid -Sid $a.SID } catch { <# conta local ilegível: ContaLocalPreservada fica sem prova ($null) #> }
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
