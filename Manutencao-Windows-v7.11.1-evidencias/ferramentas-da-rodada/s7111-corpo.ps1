# ---- auxiliares próprios da 7.11.1 -----------------------------------------------------
function Get-MotRevT { param($R) if ($R.Res.Contains('Etapas')) { (@($R.Res.Etapas.Revalidacao.Motivos) + @($R.Res.Etapas.Efeito.Motivos) + @($R.Res.Etapas.PosCondicao.Motivos)) -join ' | ' } else { '' } }
function Get-ContaLocalT { param([double]$Dias) [pscustomobject]@{ Nome = 'antigo'; Desabilitada = $false; Bloqueada = $false; LastLogon = $T0.AddDays(-$Dias); Origem = 'Local' } }
# perfil LOCAL sem LastUseTime (o provedor não o informa): a idade vem do LastLogon da conta local (fonte confiável) e da pasta
function New-PerfilSemUsoT { param([string]$Pasta = 'antigo', [string]$Sid = $SID_L, [double]$Dias = 400)
    $p = New-PerfilT $Pasta $Sid $Dias; $p.LastUseTime = $null; return $p }
# tira o perfil do provedor fictício (e, salvo -ManterPasta, apaga a pasta da sandbox): "removido por outro processo"
function Remove-PerfilFixturaT { param($P, [switch]$ManterPasta)
    foreach ($x in @($Script:PerfisT | Where-Object { $_.SID -eq $P.SID })) { [void]$Script:PerfisT.Remove($x) }
    if (-not $ManterPasta -and (Microsoft.PowerShell.Management\Test-Path -LiteralPath $P.LocalPath)) { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $P.LocalPath -Recurse -Force } }

# =============================================================================
if (Test-Grupo 'D1') {
Write-Host ''; Write-Host '=== D1 — ÚLTIMO USO AUSENTE NAS DUAS LEITURAS NÃO É "PERFIL ALTERADO" ===' -ForegroundColor Cyan
$Script:FotoBaseT = [pscustomobject]@{ SID = $SID_L; LocalPath = 'C:\Users\antigo'; Special = $false; Loaded = $false; LastUseTime = $null }
function Get-DivT { param($A, [hashtable]$Mudar = @{})
    $b = [pscustomobject]@{ SID = $A.SID; LocalPath = $A.LocalPath; Special = $A.Special; Loaded = $A.Loaded; LastUseTime = $A.LastUseTime }
    foreach ($k in @($Mudar.Keys)) { $b.$k = $Mudar[$k] }
    @(Get-DivergenciasPerfilAtual -Anterior $A -Atual $b -AgoraUtc $T0) }
Test-Caso -Id 'D1.1' -Tipo Reproducao 'Comparação pura: LastUseTime AUSENTE nas duas fotografias (demais campos iguais) => nenhuma divergência (a decisão se sustentou por outra fonte confiável)' {
    if (-not (Test-FuncaoExiste 'Get-DivergenciasPerfilAtual')) { return $false }
    $d = Get-DivT $Script:FotoBaseT
    $v = Get-DivT ([pscustomobject]@{ SID = $SID_L; LocalPath = 'C:\Users\antigo'; Special = $false; Loaded = $false; LastUseTime = '' })
    Test-TudoT ([ordered]@{ nulo = ($d.Count -eq 0); vazio = ($v.Count -eq 0) }) ("nulo: {0} | vazio: {1}" -f ($d -join ' / '), ($v -join ' / ')) }
Test-Caso -Id 'D1.2' -Tipo Regressao 'Comparação pura: o último uso que MUDA continua divergindo (presente->ausente, ausente->presente, ilegível, instante diferente, futuro) e Loaded/Special/SID/caminho também com LastUseTime ausente nas duas' {
    if (-not (Test-FuncaoExiste 'Get-DivergenciasPerfilAtual')) { return $false }
    $comData = [pscustomobject]@{ SID = $SID_L; LocalPath = 'C:\Users\antigo'; Special = $false; Loaded = $false; LastUseTime = $T0.AddDays(-400) }
    $ilegivel = [pscustomobject]@{ SID = $SID_L; LocalPath = 'C:\Users\antigo'; Special = $false; Loaded = $false; LastUseTime = 'data-ilegivel' }
    $cita = { param($l, [string]$p) ($l -join ' ') -match $p }
    Test-TudoT ([ordered]@{
        sumiu = & $cita (Get-DivT $comData @{ LastUseTime = $null }) 'LastUseTime'
        surgiu = & $cita (Get-DivT $Script:FotoBaseT @{ LastUseTime = $T0.AddDays(-1) }) 'LastUseTime'
        ilegivel = & $cita (Get-DivT $Script:FotoBaseT @{ LastUseTime = 'data-ilegivel' }) 'LastUseTime'
        ilegivelNasDuas = & $cita (Get-DivT $ilegivel) 'LastUseTime'
        instante = & $cita (Get-DivT $comData @{ LastUseTime = $T0.AddDays(-399) }) 'LastUseTime'
        futuro = & $cita (Get-DivT $Script:FotoBaseT @{ LastUseTime = $T0.AddDays(3) }) 'futuro'
        igualComData = ((Get-DivT $comData).Count -eq 0)
        loaded = & $cita (Get-DivT $Script:FotoBaseT @{ Loaded = $true }) 'Loaded'
        special = & $cita (Get-DivT $Script:FotoBaseT @{ Special = $true }) 'Special'
        sid = & $cita (Get-DivT $Script:FotoBaseT @{ SID = "$MAQ-1999" }) 'SID'
        caminho = & $cita (Get-DivT $Script:FotoBaseT @{ LocalPath = 'C:\Users\outro' }) 'caminho' }) }
function New-AlvoLocalSemUsoT { param([double]$Dias = 400)
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $Script:PerfilL = New-PerfilSemUsoT -Dias $Dias
    Set-CenarioSel -Perfis @($Script:PerfilL) -Contas @{ $SID_L = (Get-ContaLocalT $Dias) }
    $p = Get-PlanoSelT; return (Get-ItemT $p $SID_L) }
Test-Caso -Id 'D1.3' -Tipo Reproducao 'Seleção sem backup: perfil LOCAL sem LastUseTime, autorizado pelo LastLogon (400 dias, ramo 364) => a revalidação aprova e o executor remove só o perfil (antes: aborto [PERFIL_ALTERADO] "ausente ou inválido na releitura" em toda execução)' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoLocalSemUsoT
    $r = Invoke-ExecutorT $alvo; $mot = Get-MotRevT $r
    Test-TudoT ([ordered]@{ avaliado = $alvo -and ("$($alvo.Estado)" -eq 'Autorizado') -and ("$($alvo.Ramo)" -eq 'Local364'); removido = ($r.Ok -eq $true) -and ($r.Mut -eq 1)
        pos = ("$($r.Res.Etapas.PosCondicao.Estado)" -eq 'Confirmada'); semAlterado = ($mot -notmatch 'PERFIL_ALTERADO') -and ((Get-LogJ) -notmatch 'PERFIL_ALTERADO')
        contaPreservada = ((Get-Chamadas 'MUT:Remove-LocalUser:*') -eq 0) }) ("estado={0} ramo={1} ok={2} mut={3} motivos={4} erro={5}" -f $alvo.Estado, $alvo.Ramo, $r.Ok, $r.Mut, $mot, $r.Erro) }
# executor REAL numa regra que remove a CONTA (Local >365 dias), com a revalidação SIMULADA devolvendo a fotografia relida
# (a revalidação real dessa regra é coberta pelas suítes 7100/7101; aqui interessa a ÚLTIMA leitura do executor, depois da conta)
function Invoke-ExecutorContaT { param([hashtable]$MudarUltima = $null)
    Reset-Cenario; Clear-PerfisT
    $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirPoliticaLocal365 = $true; $Script:Config.PermitirRemoverContaLocal = $true; $Script:Config.VersaoConfig = 2
    $Script:PerfilL = New-PerfilSemUsoT -Dias 500
    Set-CenarioSel -Perfis @($Script:PerfilL) -Contas @{ $SID_L = (Get-ContaLocalT 500) }
    Set-Mock 'Assert-OperationAllowed' { param($Operacao, [switch]$Silenciosa, [string]$Tipo) $true }
    Set-Mock 'Test-ComandoDisponivel' { param($Nome) $true }
    Set-Mock 'Invoke-RevalidacaoImediata' { param($Usuario, [int]$Dias, [string]$Regra = '', [string]$Ramo = '', [hashtable]$Diagnostico = $null)
        Add-Chamada 'Revalidacao'
        $pp = @($Script:PerfisT | Where-Object { $_.SID -eq $Usuario.SID }) | Select-Object -First 1
        if (-not $pp) { return $null }
        [pscustomobject]@{ Perfil = $pp; Processos = @(); Uso = $null; Tipo = 'Local'; ContasLocais = @{ $SID_L = $Script:ContasT[$SID_L] }; EvidenciaAD = $null; LimiteUtc = $null
                           Decisao = [pscustomobject]@{ Regra = 'Local365' }; PrivilegioAD = $null } }
    if ($MudarUltima) {
        # só as leituras FILTRADAS por SID mudam (a última do executor e a pós-condição); a revalidação simulada lê a lista
        $Script:MudarUltT = $MudarUltima
        Set-RotaCim 'Win32_UserProfile' { param($f)
            if ("$f" -match "SID='([^']+)'") { $s = $Matches[1]
                return @($Script:PerfisT | Where-Object { $_.SID -eq $s } | ForEach-Object { $o = [pscustomobject]@{ SID = $_.SID; LocalPath = $_.LocalPath; Special = $_.Special; Loaded = $_.Loaded; LastUseTime = $_.LastUseTime }
                                                                                  foreach ($k in @($Script:MudarUltT.Keys)) { $o.$k = $Script:MudarUltT[$k] }; $o }) }
            @($Script:PerfisT) }
    }
    $u = [pscustomobject]@{ Nome = 'antigo'; SID = $SID_L; Perfil = $Script:PerfilL.LocalPath; Tipo = 'Local'; ContaLocal = $true }
    $res = @{}; $ok = $null; $erro = $null
    try { $ok = & { Remove-UserProfileControlled -Usuario $u -Dias 0 -Politica 'Local365' -Decisao ([pscustomobject]@{ Regra = 'Local365' }) -Resultado $res } 6> $null } catch { $erro = $_.Exception.Message }
    [pscustomobject]@{ Ok = $ok; Res = $res; Erro = $erro; MutPerfil = (Get-Chamadas "MUT:Remove-CimInstance:$SID_L"); MutConta = (Get-Chamadas "MUT:Remove-LocalUser:$SID_L") } }
Test-Caso -Id 'D1.4' -Tipo Reproducao 'Regra que remove a CONTA (Local >365 dias), perfil sem LastUseTime nas duas leituras: conta E perfil removidos, efeito concluído (antes: a conta saía e o perfil ficava — "falha no efeito" [PERFIL_ALTERADO])' {
    if (-not (Test-FuncaoExiste 'Get-DivergenciasPerfilAtual')) { return $false }
    $r = Invoke-ExecutorContaT; $mot = Get-MotRevT $r
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); ok = ($r.Ok -eq $true); conta = ($r.MutConta -eq 1); perfil = ($r.MutPerfil -eq 1)
        efeito = ("$($r.Res.Etapas.Efeito.Estado)" -eq 'Concluido'); pos = ("$($r.Res.Etapas.PosCondicao.Estado)" -eq 'Confirmada'); semAlterado = ($mot -notmatch 'PERFIL_ALTERADO') }) ("ok={0} conta={1} perfil={2} efeito={3} motivos={4} erro={5}" -f $r.Ok, $r.MutConta, $r.MutPerfil, $r.Res.Etapas.Efeito.Estado, $mot, $r.Erro) }
Test-Caso -Id 'D1.5' -Tipo Regressao 'Mesma regra: a última leitura passa a TER último uso (ontem) => a mudança observada continua invalidando: perfil NÃO removido, falha no efeito com [PERFIL_ALTERADO] (Q2 da 7.11.0 preservado)' {
    if (-not (Test-FuncaoExiste 'Get-DivergenciasPerfilAtual')) { return $false }
    $r = Invoke-ExecutorContaT -MudarUltima @{ LastUseTime = $T0.AddDays(-1) }; $mot = Get-MotRevT $r
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); naoRemoveuPerfil = ($r.Ok -ne $true) -and ($r.MutPerfil -eq 0); motivo = ($mot -match 'PERFIL_ALTERADO') -and ($mot -match 'LastUseTime')
        efeito = ("$($r.Res.Etapas.Efeito.Estado)" -eq 'Falhou') }) ("ok={0} perfil={1} efeito={2} motivos={3} erro={4}" -f $r.Ok, $r.MutPerfil, $r.Res.Etapas.Efeito.Estado, $mot, $r.Erro) }
}

# =============================================================================
if (Test-Grupo 'D2') {
Write-Host ''; Write-Host '=== D2 — PERFIL QUE JÁ NÃO EXISTIA ANTES DO EFEITO: "JÁ AUSENTE", NUNCA "PRESERVADO" ===' -ForegroundColor Cyan
Test-Caso -Id 'D2.1' -Tipo Reproducao 'Executor: o perfil sumiu por completo (provedor, pasta e ProfileList) entre a seleção e a execução => sucesso idempotente JaAusente: retorno $true, efeito NÃO iniciado, pós-condição confirmada, zero remoções, nenhum alvo abortado' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T; Remove-PerfilFixturaT $Script:PerfilA
    $r = Invoke-ExecutorT $alvo
    Test-TudoT ([ordered]@{ ok = ($r.Ok -eq $true); acao = ("$($r.Res.Acao)" -eq 'JaAusente'); efeito = ("$($r.Res.Etapas.Efeito.Estado)" -eq 'NaoIniciada'); pos = ("$($r.Res.Etapas.PosCondicao.Estado)" -eq 'Confirmada')
        semMutacao = ((Get-Mut) -eq 0); semAborto = ([int]$Script:Stats.UsuariosAbortados -eq 0) -and ([int]$Script:Stats.UsuariosExcluidos -eq 0) }) ("ok={0} ação={1} efeito={2} pós={3} abortados={4} erro={5}" -f $r.Ok, $r.Res.Acao, $r.Res.Etapas.Efeito.Estado, $r.Res.Etapas.PosCondicao.Estado, $Script:Stats.UsuariosAbortados, $r.Erro) }
Test-Caso -Id 'D2.2' -Tipo Regressao 'Perfil fora do provedor mas a PASTA continua (resíduo) => aborto como antes ("perfil não existe mais"), revalidação reprovada, zero remoções, pasta intacta' {
    if (-not $Script:Tem79) { return $false }
    $alvo = New-AlvoF1T; Remove-PerfilFixturaT $Script:PerfilA -ManterPasta
    $r = Invoke-ExecutorT $alvo
    Test-TudoT ([ordered]@{ naoOk = ($r.Ok -ne $true); acao = ("$($r.Res.Acao)" -eq 'Abortado'); rev = ("$($r.Res.Etapas.Revalidacao.Estado)" -eq 'Reprovada'); semMutacao = ((Get-Mut) -eq 0)
        abortado = ([int]$Script:Stats.UsuariosAbortados -eq 1); log = ((Get-LogJ) -match 'perfil não existe mais'); pasta = (Microsoft.PowerShell.Management\Test-Path -LiteralPath $Script:PerfilA.LocalPath) }) }
# regra que remove a CONTA, com a revalidação REAL: o perfil (pasta e ProfileList) já não existe; a conta local continua ou não
function Invoke-ExecutorSumiuContaT { param([bool]$ContaExiste)
    Reset-Cenario; Clear-PerfisT
    $Script:Config.ExcluirContasLocais = $true; $Script:Config.PermitirPoliticaLocal365 = $true; $Script:Config.PermitirRemoverContaLocal = $true; $Script:Config.VersaoConfig = 2
    $p = New-PerfilT 'antigo' $SID_L 500
    Set-CenarioSel -Perfis @() -Contas $(if ($ContaExiste) { @{ $SID_L = (Get-ContaLocalT 500) } } else { @{} })
    Microsoft.PowerShell.Management\Remove-Item -LiteralPath $p.LocalPath -Recurse -Force
    Set-Mock 'Get-DecisaoAutorizacaoExclusao' { param($Politica, $Tipo, [switch]$SemPerfil) [pscustomobject]@{ Autorizado = $true; Motivos = @() } }
    $u = [pscustomobject]@{ Nome = 'antigo'; SID = $SID_L; Perfil = $p.LocalPath; Tipo = 'Local'; ContaLocal = $true }
    $res = @{}; $ok = $null; $erro = $null
    try { $ok = & { Remove-UserProfileControlled -Usuario $u -Dias 0 -Politica 'Local365' -Decisao ([pscustomobject]@{ Regra = 'Local365' }) -Resultado $res } 6> $null } catch { $erro = $_.Exception.Message }
    [pscustomobject]@{ Ok = $ok; Res = $res; Erro = $erro } }
Test-Caso -Id 'D2.3' -Tipo Regressao 'Regra que remove a CONTA: o perfil sumiu mas a CONTA local continua => não é "já ausente" (a conta ainda é alvo): aborto como antes, nada removido' {
    $r = Invoke-ExecutorSumiuContaT -ContaExiste $true
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); naoOk = ($r.Ok -ne $true); acao = ("$($r.Res.Acao)" -eq 'Abortado'); semMutacao = ((Get-Mut) -eq 0) }) ("ok={0} ação={1} erro={2}" -f $r.Ok, $r.Res.Acao, $r.Erro) }
Test-Caso -Id 'D2.4' -Tipo Reproducao 'Regra que remove a CONTA: perfil E conta já não existiam => JaAusente (pós-condição completa, inclusive a conta), sem efeito e sem aborto' {
    $r = Invoke-ExecutorSumiuContaT -ContaExiste $false
    Test-TudoT ([ordered]@{ semErro = (-not $r.Erro); ok = ($r.Ok -eq $true); acao = ("$($r.Res.Acao)" -eq 'JaAusente'); semMutacao = ((Get-Mut) -eq 0); semAborto = ([int]$Script:Stats.UsuariosAbortados -eq 0) }) ("ok={0} ação={1} erro={2}" -f $r.Ok, $r.Res.Acao, $r.Erro) }
Test-Caso -Id 'D2.5' -Tipo Reproducao 'Ponta a ponta (opção 13): o perfil some DEPOIS de "EXCLUIR 1" => alvo "Já ausente", módulo CONCLUÍDO com "já ausentes=1" e sem efeito novo, nenhum abortado, SUCESSO (código 0); console e HTML coerentes' {
    if (-not $Script:Tem79) { return $false }
    Reset-Cenario; Clear-PerfisT; Set-AutorizadoSel
    $Script:PerfilA = New-PerfilT 'maria.EMPRESA' $SID_A 400
    Set-CenarioSel -Perfis @($Script:PerfilA)
    $Script:FilaT = New-Object System.Collections.Queue; $Script:FilaT.Enqueue('C')
    Set-Mock 'Read-Host' { param($Prompt) Add-Chamada ('Pergunta:{0}' -f $Prompt)
        if ("$Prompt" -match 'EXCLUIR 1') { Remove-PerfilFixturaT $Script:PerfilA; return 'EXCLUIR 1' }
        if ($Script:FilaT.Count) { $Script:FilaT.Dequeue() } else { '0' } }
    Set-OperadorT
    $erro = $null
    try { & { Invoke-SelecaoSemBackup -Origem 'Menu' } *> $null } catch { $erro = $_.Exception.Message } finally { $Script:NaoPausar = $true; $Script:Silencioso = $true }
    $i = Get-ItemExecT $SID_A; $m = $Script:ModulosDetalhe[$Script:NomeModuloSelecaoSemBackup]
    $Script:Estado.StatusFinal = Get-StatusFinal; $Script:Estado.ExitCodeFinal = Get-ExitCodeFinal $Script:Estado.StatusFinal
    $snap = New-SnapshotExecucao
    $con = (@(Get-LinhasRelatorioFinal -Snapshot $snap) | ForEach-Object { $_.Texto }) -join "`n"
    $html = ConvertTo-RelatorioHtml -Snapshot $snap
    Test-TudoT ([ordered]@{ semErro = (-not $erro); acao = $i -and ("$($i.Acao)" -eq 'Já ausente'); semMutacao = ((Get-Mut) -eq 0)
        modulo = $m -and ("$($m.Status)" -eq 'CONCLUÍDO') -and ("$($m.Resultado)" -match 'já ausentes=1') -and ("$($m.Efeito)" -eq 'Nenhum')
        status = ("$($Script:Estado.StatusFinal)" -eq 'SUCESSO') -and ([int]$Script:Estado.ExitCodeFinal -eq 0)
        console = ($con -match '1 já ausente') -and ($con -match 'já ausentes 1'); html = ($html -match 'data-grupo="jaausente"') }) ("ação={0} módulo={1} / {2} status={3}/{4} erro={5}" -f $i.Acao, $m.Status, $m.Resultado, $Script:Estado.StatusFinal, $Script:Estado.ExitCodeFinal, $erro) }
}

# =============================================================================
if (Test-Grupo 'D3') {
Write-Host ''; Write-Host '=== D3 — TEXTO DO MÓDULO DA SELEÇÃO COERENTE COM O DAS POLÍTICAS ===' -ForegroundColor Cyan
Test-Caso -Id 'D3.1' -Tipo Regressao 'Seleção com remoções efetivas: texto do módulo de sempre ("removidos=2; abortados=0; falhas=0; simulados=0"), sem sufixos; a linha da seleção no console não fala em "já ausentes"' {
    if (-not $Script:Tem79) { return $false }
    New-CenarioExecT
    $e = Invoke-SelecaoT -Respostas @('C', 'EXCLUIR 2')
    $m = $Script:ModulosDetalhe[$Script:NomeModuloSelecaoSemBackup]
    $snap = New-SnapshotExecucao
    $lin = @(@(Get-LinhasRelatorioFinal -Snapshot $snap) | ForEach-Object { $_.Texto } | Where-Object { $_ -match 'SEM BACKUP · só o perfil local' })
    Test-TudoT ([ordered]@{ semErro = (-not $e); texto = $m -and ("$($m.Resultado)" -eq 'removidos=2; abortados=0; falhas=0; simulados=0'); console = ($lin.Count -eq 1) -and ($lin[0] -match 'removidos 2') -and ($lin[0] -notmatch 'já ausentes') }) ("módulo={0} | console={1}" -f $m.Resultado, ($lin -join ' / ')) }
}

# =============================================================================
if (Test-Grupo 'D4') {
Write-Host ''; Write-Host '=== D4 — TABELA DE RESULTADO DO CONSOLE: AÇÕES DA 7.10/7.11 COM RÓTULO PRÓPRIO ===' -ForegroundColor Cyan
Test-Caso -Id 'D4.1' -Tipo Reproducao 'Get-TextoEstadoItem: "Já ausente", "Ausente (efeito não confirmado)", "Erro (etapa X)", "Erro (simulação, etapa X)" e "Não removido (...)" têm rótulo PRÓPRIO — nunca "AUTORIZADO" (o estado da avaliação)' {
    $t = { param([string]$A) Get-TextoEstadoItem -Item ([pscustomobject]@{ Acao = $A; Estado = 'Autorizado' }) }
    $ja = & $t 'Já ausente'; $nc = & $t 'Ausente (efeito não confirmado)'; $er = & $t 'Erro (etapa Efeito)'; $es = & $t 'Erro (simulação, etapa Revalidacao)'; $nr = & $t 'Não removido (executor sem resultado tipado)'
    Test-TudoT ([ordered]@{ ja = ($ja.Texto -eq 'JÁ AUSENTE'); naoConf = ($nc.Texto -match 'NÃO CONF') -and ($nc.Nivel -eq 'Atencao'); erro = ($er.Texto -eq 'ERRO') -and ($er.Nivel -eq 'Falha')
        erroSim = ($es.Texto -match 'SIMUL') -and ($es.Texto -ne 'AUTORIZADO'); naoRem = ($nr.Texto -eq 'NÃO REMOVIDO') -and ($nr.Nivel -eq 'Falha') }) ("{0} | {1} | {2} | {3} | {4}" -f $ja.Texto, $nc.Texto, $er.Texto, $es.Texto, $nr.Texto) }
Test-Caso -Id 'D4.2' -Tipo Regressao 'Rótulos de sempre inalterados: Removido, Simulado, Abortado (inclusive na simulação), Falha (...) e os estados sem ação (AUTORIZADO, NÃO AUTORIZADO, BLOQUEADO, INDETERMINADO, PRESERVADO)' {
    $t = { param([string]$A, [string]$E = 'Autorizado') (Get-TextoEstadoItem -Item ([pscustomobject]@{ Acao = $A; Estado = $E })).Texto }
    Test-TudoT ([ordered]@{ rem = ((& $t 'Removido') -eq 'REMOVIDO'); sim = ((& $t 'Simulado') -eq 'SIMULADO'); abo = ((& $t 'Abortado na revalidação') -eq 'ABORTADO'); aboSim = ((& $t 'Abortado (simulação)') -eq 'ABORTADO')
        fal = ((& $t 'Falha (remoção parcial ou não realizada)') -eq 'FALHA'); aut = ((& $t 'nenhuma') -eq 'AUTORIZADO'); semAcao = ((& $t '' 'Bloqueado') -eq 'BLOQUEADO')
        indet = ((& $t 'nenhuma' 'Indeterminado') -eq 'INDETERMINADO'); pres = ((& $t 'nenhuma' 'Preservado') -eq 'PRESERVADO'); naoAut = ((& $t 'nenhuma' 'NaoAutorizado') -eq 'NÃO AUTORIZADO') }) }
Test-Caso -Id 'D4.3' -Tipo Reproducao 'Tabela renderizada a 80 colunas: o alvo com "Erro (etapa Efeito)" mostra ERRO (não AUTORIZADO), o "Já ausente" mostra JÁ AUSENTE e nenhuma linha passa da largura' {
    $mk = { param([string]$Nome, [string]$Sid, [string]$Acao) [pscustomobject]@{ Nome = $Nome; SID = $Sid; Estado = 'Autorizado'; Regra = 'AD9Meses'; Backup = 'Nenhum'; EstadoAD = 'InativoConfirmado'; UltimoLogonADUtc = '2025-01-01T00:00:00Z'
        UltimoUsoLocalUtc = '2025-01-01T00:00:00Z'; Motivos = @(); Explicacao = 'x'; Acao = $Acao; BackupResultado = 'SEM BACKUP' } }
    $l = New-Object System.Collections.ArrayList
    Add-LinhasTabelaPerfis -Destino $l -Itens @((& $mk 'maria' $SID_A 'Erro (etapa Efeito)'), (& $mk 'joao' $SID_B 'Já ausente'), (& $mk 'ana' $SID_C 'Ausente (efeito não confirmado)')) -Largura 80
    $txt = @($l | ForEach-Object { (Get-TextosSegmentos $_) -join '' })
    $lm = @($txt | Where-Object { $_ -match '\bmaria\b' }) | Select-Object -First 1; $lj = @($txt | Where-Object { $_ -match '\bjoao\b' }) | Select-Object -First 1
    $la = @($txt | Where-Object { $_ -match '\bana\b' }) | Select-Object -First 1
    $larg = @($l | Where-Object { (Get-LarguraLinhaObj $_) -gt 80 }).Count
    Test-TudoT ([ordered]@{ erro = $lm -and ($lm -match 'ERRO') -and ($lm -notmatch 'AUTORIZADO'); ja = $lj -and ($lj -match 'JÁ AUSENTE'); naoConf = $la -and ($la -match 'NÃO CONF') -and ($la -notmatch 'AUTORIZADO'); largura = ($larg -eq 0) }) ("maria: {0} | joao: {1} | ana: {2} | largas: {3}" -f $lm, $lj, $la, $larg) }
}

# =============================================================================
if (Test-Grupo 'D5') {
Write-Host ''; Write-Host '=== D5 — A RETENÇÃO ALCANÇA O RELATÓRIO HTML DA PRÓPRIA FERRAMENTA ===' -ForegroundColor Cyan
function New-PastaRetencaoT {
    Reset-Cenario
    $d = Join-Path $Script:H.TmpBase ('ret-' + [guid]::NewGuid().ToString('N').Substring(0, 6)); [void][IO.Directory]::CreateDirectory($d)
    $velho = (Get-Date).AddDays(-999); $novo = (Get-Date).AddHours(-1)
    $arqs = [ordered]@{ HtmlVelho = 'Manutencao_Windows_RUNVELHO0001.html'; LogVelho = 'Manutencao_Windows_2000-01-01_000000_RUNVELHO0001.log'; JsonVelho = 'Manutencao_Windows_RUNVELHO0001.json'
                        TmpVelho = 'Manutencao_Windows_RUNVELHO0002.html.tmp'; JsonTmpVelho = 'Manutencao_Windows_RUNVELHO0003.json.tmp'; HtmlNovo = 'Manutencao_Windows_RUNNOVO00001.html'
                        Terceiro = 'relatorio_da_empresa.html'; TerceiroPrefixo = 'outro_Manutencao_Windows_X.html'; TerceiroExt = 'Manutencao_Windows_RUNVELHO0004.htm' }
    $h = [ordered]@{}
    foreach ($k in $arqs.Keys) { $p = Join-Path $d $arqs[$k]; [IO.File]::WriteAllText($p, 'x'); [IO.File]::SetLastWriteTime($p, $(if ($k -eq 'HtmlNovo') { $novo } else { $velho })); $h[$k] = $p }
    return [pscustomobject]@{ Pasta = $d; Arquivos = $h } }
Test-Caso -Id 'D5.1' -Tipo Reproducao 'Execução real: relatório HTML ANTIGO da ferramenta (Manutencao_Windows_<RunId>.html) e sobras .tmp de publicação antiga entram na retenção como o log e o JSON (antes ficavam para sempre na pasta de log)' {
    $f = New-PastaRetencaoT; $Script:Estado.Simulacao = $false; $Script:Estado.ModoEfetivo = 'Interativo'
    Invoke-RetencaoLogs -Pasta $f.Pasta -Dias 30
    $existe = { param($k) [IO.File]::Exists($f.Arquivos[$k]) }
    Test-TudoT ([ordered]@{ html = -not (& $existe 'HtmlVelho'); tmpHtml = -not (& $existe 'TmpVelho'); tmpJson = -not (& $existe 'JsonTmpVelho') }) }
Test-Caso -Id 'D5.2' -Tipo Regressao 'Retenção de sempre: log e JSON antigos removidos; HTML RECENTE e arquivos de terceiros (outro nome, outro prefixo, outra extensão) preservados; Simulação e Auditoria não apagam nada' {
    $f = New-PastaRetencaoT; $Script:Estado.Simulacao = $false; $Script:Estado.ModoEfetivo = 'Interativo'
    Invoke-RetencaoLogs -Pasta $f.Pasta -Dias 30
    $existe = { param($k) [IO.File]::Exists($f.Arquivos[$k]) }
    $res = [ordered]@{ log = -not (& $existe 'LogVelho'); json = -not (& $existe 'JsonVelho'); recente = (& $existe 'HtmlNovo'); terceiros = (& $existe 'Terceiro') -and (& $existe 'TerceiroPrefixo') -and (& $existe 'TerceiroExt') }
    $g = New-PastaRetencaoT; $Script:Estado.Simulacao = $true; Invoke-RetencaoLogs -Pasta $g.Pasta -Dias 30
    $res.simulacao = (@($g.Arquivos.Values | Where-Object { -not [IO.File]::Exists($_) }).Count -eq 0)
    $h = New-PastaRetencaoT; $Script:Estado.Simulacao = $false; $Script:Estado.ModoEfetivo = 'Auditoria'; Invoke-RetencaoLogs -Pasta $h.Pasta -Dias 30
    $res.auditoria = (@($h.Arquivos.Values | Where-Object { -not [IO.File]::Exists($_) }).Count -eq 0)
    $Script:Estado.ModoEfetivo = 'Interativo'
    Test-TudoT $res }
}

# =============================================================================
if (Test-Grupo 'V') {
Write-Host ''; Write-Host '=== V — PARIDADE COM A 7.11.0 (429 FUNÇÕES, ASSINATURAS, CONSTANTES E ESTRUTURA) ===' -ForegroundColor Cyan
. (Join-Path $raizTestes 'Alteracoes-Declaradas.ps1')
$Script:ImpressaoT = $null
$arqImp = Join-Path $raizTestes 'impressao-funcoes-v7.11.0.json'
if ([IO.File]::Exists($arqImp)) { $Script:ImpressaoT = [IO.File]::ReadAllText($arqImp) | ConvertFrom-Json }
function Get-AstFuncoesT { $ast = Get-AstCodigo -Caminho $ScriptPath; @($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) }
function Get-TextosFuncoesT { $h = @{}; foreach ($f in (Get-AstFuncoesT)) { $h[$f.Name] = $f.Extent.Text }; return $h }
function Get-AssinaturasT { $h = @{}; foreach ($f in (Get-AstFuncoesT)) { $ps = if ($f.Body.ParamBlock) { @($f.Body.ParamBlock.Parameters) } else { @($f.Parameters) }; $h[$f.Name] = Get-HashTextoT ((@($ps | ForEach-Object { $_.Extent.Text -replace '\s+', ' ' })) -join ' | ') }; return $h }
function Get-TextosAtribuicoesT {
    $h = [ordered]@{}
    foreach ($arq in (Get-ArquivosFuncoesModulo -Caminho $ScriptPath)) {
        $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseFile($arq, [ref]$tk, [ref]$er)
        foreach ($s in $a.EndBlock.Statements) { if ($s -isnot [System.Management.Automation.Language.AssignmentStatementAst]) { continue }; $k = $s.Left.Extent.Text; if ($h.Contains($k)) { $h[$k] += "`n" + $s.Extent.Text } else { $h[$k] = $s.Extent.Text } } }
    return $h }
$Script:DeclT = if ($Script:AlteracoesDeclaradasPorVersao.Contains('7.11.1')) { $Script:AlteracoesDeclaradasPorVersao['7.11.1'] } else { [ordered]@{} }
$Script:PostT = Get-AlteracoesPosteriores -Versao '7.11.1'
Test-Caso -Id 'V1' -Tipo Contrato 'As 429 funções da 7.11.0 existem (inclusive a ANINHADA New-DefNavegador e Confirm-PoliticaInativosAD); nenhuma removida ou renomeada' {
    if (-not $Script:ImpressaoT) { return $false }
    $atual = Get-TextosFuncoesT; $faltam = @($Script:ImpressaoT.Funcoes.PSObject.Properties.Name | Where-Object { -not $atual.ContainsKey($_) })
    $aninhada = @(Get-AstFuncoesT | Where-Object { $_.Name -eq 'New-DefNavegador' } | Where-Object { $p = $_.Parent; $ok = $false; while ($p) { if ($p -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $ok = $true; break }; $p = $p.Parent }; $ok }).Count
    if ($faltam.Count) { Write-Host ('      faltam: {0}' -f ($faltam -join ',')) -ForegroundColor Yellow }
    ([int]$Script:ImpressaoT.Total -eq 429) -and ($faltam.Count -eq 0) -and ($aninhada -ge 1) -and $atual.ContainsKey('Confirm-PoliticaInativosAD') }
Test-Caso -Id 'V2' -Tipo Contrato 'Funções da 7.11.0 alteradas = EXATAMENTE as declaradas para a 7.11.1 (e as de versões posteriores), cada uma com motivo; assinaturas alteradas só entre as declaradas' {
    if (-not $Script:ImpressaoT -or $Script:DeclT.Count -eq 0) { return $false }
    $atual = Get-TextosFuncoesT; $assin = Get-AssinaturasT; $mudaram = @(); $assinMud = @()
    foreach ($p in $Script:ImpressaoT.Funcoes.PSObject.Properties) { if ($atual.ContainsKey($p.Name) -and (Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name } }
    foreach ($p in $Script:ImpressaoT.Assinaturas.PSObject.Properties) { if ($assin.ContainsKey($p.Name) -and $assin[$p.Name] -ne $p.Value) { $assinMud += $p.Name } }
    $naoDecl = @($mudaram | Where-Object { -not $Script:DeclT.Contains($_) -and -not $Script:PostT.Contains($_) }); $semMud = @($Script:DeclT.Keys | Where-Object { $mudaram -notcontains $_ })
    $semMotivo = @($Script:DeclT.Keys | Where-Object { -not "$($Script:DeclT[$_])".Trim() }); $assinNaoDecl = @($assinMud | Where-Object { -not $Script:DeclT.Contains($_) -and -not $Script:PostT.Contains($_) })
    if ($naoDecl.Count -or $semMud.Count -or $semMotivo.Count -or $assinNaoDecl.Count) { Write-Host ('      sem declaração: {0} | declaradas sem mudança: {1} | sem motivo: {2} | assinatura sem declaração: {3}' -f ($naoDecl -join ','), ($semMud -join ','), ($semMotivo -join ','), ($assinNaoDecl -join ',')) -ForegroundColor Yellow }
    ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) -and ($semMotivo.Count -eq 0) -and ($assinNaoDecl.Count -eq 0) }
Test-Caso -Id 'V3' -Tipo Contrato 'Nenhuma função nova nem removida na 7.11.1 (as correções ficam nas funções existentes; uma nova exigiria declaração — aceitas só as declaradas por versões posteriores)' {
    if (-not $Script:ImpressaoT) { return $false }
    $antigas = @($Script:ImpressaoT.Funcoes.PSObject.Properties.Name); $atuais = @((Get-TextosFuncoesT).Keys)
    $decl = if ($Script:FuncoesNovasPorVersao.Contains('7.11.1')) { $Script:FuncoesNovasPorVersao['7.11.1'] } else { [ordered]@{} }
    $novasPost = Get-FuncoesNovasPosteriores -Versao '7.11.1'
    $novas = @($atuais | Where-Object { $antigas -notcontains $_ }); $removidas = @($antigas | Where-Object { $atuais -notcontains $_ })
    $naoDecl = @($novas | Where-Object { -not $decl.Contains($_) -and -not $novasPost.Contains($_) }); $declInex = @($decl.Keys | Where-Object { $novas -notcontains $_ })
    if ($naoDecl.Count -or $declInex.Count -or $removidas.Count) { Write-Host ('      novas sem declaração: {0} | declaradas inexistentes: {1} | removidas: {2}' -f ($naoDecl -join ','), ($declInex -join ','), ($removidas -join ',')) -ForegroundColor Yellow }
    ($naoDecl.Count -eq 0) -and ($declInex.Count -eq 0) -and ($removidas.Count -eq 0) }
Test-Caso -Id 'V4' -Tipo Contrato 'Constantes do módulo: alteradas e novas exatamente as declaradas para a 7.11.1 (só a versão; e as das versões posteriores); nenhuma removida' {
    if (-not $Script:ImpressaoT -or -not $Script:AtribuicoesPorVersao.Contains('7.11.1')) { return $false }
    $decl = $Script:AtribuicoesPorVersao['7.11.1']; $post = Get-AtribuicoesPosteriores -Versao '7.11.1'
    $atual = Get-TextosAtribuicoesT; $faltam = @(); $mudaram = @()
    foreach ($p in $Script:ImpressaoT.Atribuicoes.PSObject.Properties) { if (-not $atual.Contains($p.Name)) { $faltam += $p.Name } elseif ((Get-HashTextoT $atual[$p.Name]) -ne $p.Value) { $mudaram += $p.Name } }
    $doBundle = @('$Script:ModuloEmpacotado', '$Script:ArquivosEmpacotados')
    $novas = @($atual.Keys | Where-Object { -not $Script:ImpressaoT.Atribuicoes.PSObject.Properties[$_] -and $doBundle -notcontains $_ })
    $tocadas = @($mudaram + $novas)
    $naoDecl = @($tocadas | Where-Object { -not $decl.Contains($_) -and -not $post.Contains($_) }); $semMud = @($decl.Keys | Where-Object { $tocadas -notcontains $_ })
    if ($faltam.Count -or $naoDecl.Count -or $semMud.Count) { Write-Host ('      faltam: {0} | sem declaração: {1} | declaradas sem mudança: {2}' -f ($faltam -join ','), ($naoDecl -join ','), ($semMud -join ',')) -ForegroundColor Yellow }
    ($faltam.Count -eq 0) -and ($naoDecl.Count -eq 0) -and ($semMud.Count -eq 0) }
Test-Caso -Id 'V5' -Tipo Contrato 'Estrutura: os mesmos 39 arquivos da 7.11.0 na mesma ordem de carga; nenhuma parte dividida passa de 600 linhas' {
    $psm = [IO.File]::ReadAllText($Script:Psm1T)
    $ordem = if ([IO.Directory]::Exists((Join-Path (Split-Path $Script:Psm1T) 'Privado'))) {
        $bloco = [regex]::Match($psm, '(?s)\$Script:ArquivosModulo\s*=\s*@\((.*?)\)').Groups[1].Value; @([regex]::Matches($bloco, "'([^']+\.ps1)'") | ForEach-Object { $_.Groups[1].Value }) }
        else { @([regex]::Matches($psm, '(?m)^#region (\S+\.ps1) sha256=[0-9A-F]{64}\r?$') | ForEach-Object { $_.Groups[1].Value }) }
    $igual = (($ordem -join '|') -eq ($Script:ArquivosModulo7110T -join '|'))
    $partes = @('02-Configuracao.ps1', '02b-Configuracao-Carga.ps1', '02c-Configuracao-Coerencia.ps1', '10-Selecao-Usuarios.ps1', '10d-Backup-Perfil.ps1', '10e-Executor-Exclusao.ps1', '10f-Atalhos-Perfis.ps1',
                '10g-Executor-Etapas.ps1', '10h-Resultado-Exclusao.ps1', '14-Tela-Primitivas.ps1', '14b-Tela-Modelos.ps1', '14c-Tela-Renderizadores.ps1', '14d-Tela-Console.ps1', '14e-Menus.ps1',
                '14f-Tela-Configuracoes.ps1', '14g-Tela-Detalhes.ps1', '20-Snapshot-Relatorio.ps1', '20b-Relatorio-Renderizadores.ps1', '21-Presenca-AD.ps1', '22-Inventario-Perfis.ps1')
    $grandes = @(foreach ($a in (Get-ArquivosFuncoesModulo -Caminho $ScriptPath)) { $n = [IO.Path]::GetFileName($a); if ($partes -contains $n -and @([IO.File]::ReadAllLines($a)).Count -gt 600) { $n } })
    if (-not $igual -or $grandes.Count) { Write-Host ('      ordem igual: {0} ({1} arquivos) | grandes: {2}' -f $igual, $ordem.Count, ($grandes -join ',')) -ForegroundColor Yellow }
    $igual -and ($grandes.Count -eq 0) }
Test-Caso -Id 'V6' -Tipo Contrato 'Inventário público: 9 exportações, 14 parâmetros, 21 tarefas, 11 códigos de saída, 67 chaves, opções 0–14 e Confirm-PoliticaInativosAD com a assinatura da 7.11.0' {
    $m = Get-ManifestoT; if (-not $m) { return $false }
    $tk = $null; $er = $null; $a = [System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$tk, [ref]$er)
    $params = @($a.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
    $menu = Get-ModeloMenuAtual; $nums = @(@($menu.Grupos) | ForEach-Object { @($_.Itens) } | ForEach-Object { [int]"$($_.Numero)" } | Sort-Object -Unique)
    $assin = (Get-AssinaturasT)['Confirm-PoliticaInativosAD']
    Test-TudoT ([ordered]@{ exportacoes = (@($m.FunctionsToExport).Count -eq 9); parametros = ($params.Count -eq 14); tarefas = (@(Get-TarefasValidas).Count -eq 21); codigos = (@($Script:ExitCode.Keys).Count -eq 11)
        chaves = ($Script:Schema.Count -eq 67); opcoes = (($nums -join ',') -eq ((0..14) -join ',')); confirm = $Script:ImpressaoT -and ($assin -eq $Script:ImpressaoT.Assinaturas.'Confirm-PoliticaInativosAD') }) ("tarefas {0} códigos {1} opções {2}" -f @(Get-TarefasValidas).Count, @($Script:ExitCode.Keys).Count, ($nums -join ',')) }
}

# =============================================================================
if (Test-Grupo 'A') {
Write-Host ''; Write-Host '=== A — RELEASE 7.11.1 ===' -ForegroundColor Cyan
Test-Caso -Id 'A1' -Tipo Contrato 'Versão do pacote (7.11.1 ou posterior) COERENTE em todas as fontes: $Script:Versao, manifesto (ModuleVersion; ReleaseNotes -> CHANGELOG da versão, existente), .bat, .ps1 (.NOTES), config.json (_esquema) e config.schema.json; CHANGELOG-v7.11.1.md continua no pacote' {
    $m = Get-ManifestoT; if (-not $m) { return $false }
    $v = "$Script:Versao"; $ve = [regex]::Escape($v); $vOk = $false; try { $vOk = ([version]$v -ge [version]'7.11.1') } catch { }
    $bat = Join-Path $Script:RaizPacoteT 'Manutencao-Windows.bat'; $cfg = Join-Path $Script:RaizPacoteT 'Config\config.json'; $sch = Join-Path $Script:RaizPacoteT 'Config\config.schema.json'
    $notas = [regex]::Match([IO.File]::ReadAllText($ScriptPath), '(?s)\.NOTES(.*?)#>').Groups[1].Value
    Test-TudoT ([ordered]@{
        script = $vOk; manifesto = ("$($m.ModuleVersion)" -eq $v)
        notas = ("$($m.PrivateData.PSData.ReleaseNotes)" -match ('CHANGELOG-v{0}\.md' -f $ve)) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT ('CHANGELOG-v{0}.md' -f $v))) -and [IO.File]::Exists((Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.11.1.md'))
        bat = [IO.File]::Exists($bat) -and ([regex]::Matches([IO.File]::ReadAllText($bat), ('v{0}' -f $ve)).Count -ge 2)
        ps1 = ($notas -match ('Versão \.+: {0}' -f $ve)); config = [IO.File]::Exists($cfg) -and ("$(([IO.File]::ReadAllText($cfg) | ConvertFrom-Json)._esquema)" -match ('v{0}' -f $ve))
        schema = [IO.File]::Exists($sch) -and ("$(([IO.File]::ReadAllText($sch) | ConvertFrom-Json).'$id')" -eq ('manutencao-windows/{0}/config.schema.json' -f $v)) }) }
Test-Caso -Id 'A2' -Tipo Contrato 'Contrato público inalterado desde a 7.11.0 (Compare-Contrato -FalharEmQuebra, só por AST, quando a 7.11.0 está ao lado)' {
    $base = Join-Path (Split-Path $Script:RaizPacoteT) 'Manutencao-Windows-v7.11.0\Manutencao-Windows.ps1'
    $cmp = Join-Path $Script:RaizPacoteT 'Tools\Compare-Contrato.ps1'
    if (-not ([IO.File]::Exists($base) -and [IO.File]::Exists($cmp))) { if ($Detalhado) { Write-Host '      (7.11.0 fora do pacote: V6 confere as contagens)' -ForegroundColor Gray }; return [IO.File]::Exists($cmp) }
    $null = & $cmp -Base $base -Novo $ScriptPath -FalharEmQuebra *> $null
    if ($LASTEXITCODE -ne 0) { Write-Host ('      Compare-Contrato: código {0}' -f $LASTEXITCODE) -ForegroundColor Yellow }
    $LASTEXITCODE -eq 0 }
Test-Caso -Id 'A3' -Tipo Contrato 'CHANGELOG-v7.11.1: D1–D5 com causa, correção e evidência; mapa de funções; testes antigos alterados; resultados; controle negativo; medições; pacote; decisões; NÃO TESTADO; base 7.11.0 identificada (ZIP e código)' {
    $p = Join-Path $Script:RaizPacoteT 'CHANGELOG-v7.11.1.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p)
    Test-TudoT ([ordered]@{
        d = (@('D1', 'D2', 'D3', 'D4', 'D5') | Where-Object { $t -notmatch ('(?m)^### {0}\b' -f $_) }).Count -eq 0
        secoes = (@('Mapa de funções', 'Testes antigos alterados', 'Resultados', 'Controle negativo', 'Medições', 'Pacote', 'Decisões', 'NÃO TESTADO') | Where-Object { $t -notmatch ('(?m)^## \d+\. {0}' -f [regex]::Escape($_)) }).Count -eq 0
        base = ($t -match $Script:ZipV7110T.Substring(0, 12)) -and ($t -match $Script:CodigoV7110T.Substring(0, 12)) }) }
Test-Caso -Id 'A4' -Tipo Contrato 'README: título com a versão do pacote (7.11.1 ou posterior), estrutura atual no topo e seção 0.7111 (antes da 0.7110) com as cinco correções' {
    $p = Join-Path $Script:RaizPacoteT 'README.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p); $sec = [regex]::Match($t, '(?ms)^## 0\.7111 .*?(?=^## 0\.7110 )').Value
    $tit = [regex]::Match($t, '(?m)^# Manutenção Windows Unificada — v([0-9.]+)\r?$').Groups[1].Value; $vOk = $false; try { $vOk = ([version]$tit -ge [version]'7.11.1') } catch { }
    Test-TudoT ([ordered]@{ titulo = $vOk -and ($tit -eq "$Script:Versao"); estrutura = ($t -match ('(?m)^## Estrutura atual \({0}\) e índice' -f [regex]::Escape("$Script:Versao")))
        secao = [bool]$sec; d1 = ($sec -match 'LastUseTime'); d2 = ($sec -match 'Já ausente'); d4 = ($sec -match 'console'); d5 = ($sec -match 'HTML') -and ($sec -match 'reten') }) ("título {0}" -f $tit) }
Test-Caso -Id 'A5' -Tipo Contrato 'TESTES-MANUAIS: roteiro de laboratório da 7.11.1 (perfil sem LastUseTime, perfil removido por outro processo, retenção do HTML, tabela de resultado) com critérios e NÃO TESTADO' {
    $p = Join-Path $raizTestes 'TESTES-MANUAIS.md'; if (-not [IO.File]::Exists($p)) { return $false }
    $t = [IO.File]::ReadAllText($p); $sec = [regex]::Match($t, '(?ms)^## .*7\.11\.1.*?(?=^## |\z)').Value
    Test-TudoT ([ordered]@{ secao = [bool]$sec; uso = ($sec -match 'LastUseTime'); sumiu = ($sec -match 'outro processo'); retencao = ($sec -match 'reten') -and ($sec -match 'HTML'); tabela = ($sec -match 'JÁ AUSENTE'); criterio = ($sec -match 'Critério'); naoTestado = ($sec -match 'NÃO TESTADO') }) }
Test-Caso -Id 'A6' -Tipo Contrato 'Gate: a suíte 7111 está na lista ÚNICA do gate (Test-RelatorioSuite)' {
    ([IO.File]::ReadAllText((Join-Path $Script:RaizPacoteT 'Tools\Test-RelatorioSuite.ps1')) -match "'Invoke-TestesRevisao7111' = 'Revisao7111'") }
Test-Caso -Id 'A7' -Tipo Contrato 'Inventário de pontos de mutação revisado para a 7.11.1 ou posterior (Tools\pontos-de-mutacao.json); a guarda da retenção de logs cita o HTML' {
    $p = Join-Path $Script:RaizPacoteT 'Tools\pontos-de-mutacao.json'; if (-not [IO.File]::Exists($p)) { return $false }
    $j = [IO.File]::ReadAllText($p) | ConvertFrom-Json; $vOk = $false; try { $vOk = ([version]"$($j.Versao)" -ge [version]'7.11.1') } catch { }
    $ret = @(@($j.Pontos) | Where-Object { "$($_.Funcao)" -eq 'Invoke-RetencaoLogs' }) | Select-Object -First 1
    Test-TudoT ([ordered]@{ versao = $vOk; guarda = $ret -and ("$($ret.Guarda)" -match 'html') }) ("versão {0}" -f $j.Versao) }
}
