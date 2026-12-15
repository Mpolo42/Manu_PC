# Manutenção Windows Unificada — módulo ManutencaoWindows
# 17-PreVoo-Elevacao
# Novo na 7.6; carregado pelo ManutencaoWindows.psm1 (ou por dot-source nos
# testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 17 — PRÉ-VOO POR TAREFA E ELEVAÇÃO POR OPÇÃO (7.6)
#  Pré-voo (modo Corporativo): requisitos críticos das tarefas PEDIDAS,
#  verificados em poucos segundos ANTES de qualquer alteração. Aborta SÓ quando
#  uma tarefa pedida depende do requisito ausente: sem administrador => código 2;
#  AD ou Secure Boot indisponível => código 10. TPM: só informativo. Resultado
#  em JSON (arquivo na pasta do log; uma linha "PREVOO|{json}" no console
#  quando aborta). Menu técnico: opção [ADM] sem elevação oferece o UAC; se o
#  operador recusa ou o UAC falha, a opção é cancelada (nada parcial).
# =============================================================================

# Requisitos por tarefa (as de leitura — Diagnostico, AuditoriaUsuarios,
# AvaliarPerfisInativos, AvaliarInativosAD — e as limpezas do próprio perfil —
# UserTemp, Navegadores — funcionam degradadas e não abortam).
$Script:RequisitosTarefa = [ordered]@{
    'Hora'                      = @('Admin')
    'WindowsTemp'               = @('Admin')
    'Prefetch'                  = @('Admin')
    'Servicing'                 = @('Admin')
    'ChkdskScan'                = @('Admin')
    'DismRestoreHealth'         = @('Admin')
    'Sfc'                       = @('Admin')
    'DismComponentes'           = @('Admin')
    'RemoverPerfisLocal180'     = @('Admin')
    'RemoverPerfisLocal365'     = @('Admin')
    'ExcluirInativos365'        = @('Admin')
    'RemoverPerfisAD9Meses'     = @('Admin', 'AD')
    'RemoverPerfisInativosAD'   = @('Admin', 'AD')
    'AtualizarCertificadosUEFI' = @('Admin', 'SecureBoot')
}
$Script:TimeoutPreVooADSeg = 3

function Get-TarefasEfetivas {
    <#
      PURA (7.6): tarefas que a execução corporativa REALMENTE roda — fonte única
      para o pré-voo e para Start-CorporateRun. Sem tarefa => Diagnostico +
      AuditoriaUsuarios. 'Tudo' => o escopo da 7.2.x (Diagnostico, Hora,
      WindowsTemp, Prefetch, UserTemp, Navegadores, AuditoriaUsuarios) e
      SUBSTITUI a lista (sem exclusão, servicing nem certificados).
    #>
    param([string[]]$Lista = @())
    $l = @($Lista | Where-Object { $_ })
    if ($l.Count -eq 0) { return @('Diagnostico', 'AuditoriaUsuarios') }
    if ($l -contains 'Tudo') { return @('Diagnostico', 'Hora', 'WindowsTemp', 'Prefetch', 'UserTemp', 'Navegadores', 'AuditoriaUsuarios') }
    return $l
}

function Get-PlanoPreVoo {
    <# PURA (7.6): requisitos exigidos pelas tarefas efetivas, na ordem Admin, AD, SecureBoot, com as tarefas que exigem cada um. #>
    param([string[]]$Tarefas = @())
    $plano = New-Object System.Collections.ArrayList
    foreach ($req in 'Admin', 'AD', 'SecureBoot') {
        $por = @($Tarefas | Where-Object { $Script:RequisitosTarefa.Contains($_) -and (@($Script:RequisitosTarefa[$_]) -contains $req) })
        if ($por.Count) { [void]$plano.Add([pscustomobject]@{ Requisito = $req; ExigidoPor = $por }) }
    }
    return @($plano)
}

function Get-ResultadoPreVoo {
    <#
      PURA (7.6): verificações (Requisito -> Ok/Motivo/DuracaoMs) -> resultado.
      Falta de administrador prevalece (código 2); senão AD/Secure Boot (código
      10). Requisito exigido e NÃO verificado conta como indisponível.
    #>
    param([object[]]$Plano = @(), [hashtable]$Verificacoes = @{}, [int]$CodigoAdmin = 2, [int]$CodigoRequisito = 10)
    $itens = @(foreach ($p in $Plano) {
        $v = $Verificacoes[$p.Requisito]
        $ok = [bool]($v -and $v.Ok -eq $true)
        [pscustomobject][ordered]@{ Requisito = $p.Requisito; ExigidoPor = @($p.ExigidoPor); Resultado = $(if ($ok) { 'OK' } else { 'Falhou' })
                                    Motivo = $(if ($v) { "$($v.Motivo)" } else { 'não verificado' }); DuracaoMs = $(if ($v -and $null -ne $v.DuracaoMs) { [int]$v.DuracaoMs } else { 0 }) }
    })
    $falhas = @($itens | Where-Object { $_.Resultado -ne 'OK' })
    $codigo = 0
    if (@($falhas | Where-Object { $_.Requisito -eq 'Admin' }).Count) { $codigo = $CodigoAdmin } elseif ($falhas.Count) { $codigo = $CodigoRequisito }
    $motivo = if ($falhas.Count) { (@($falhas | ForEach-Object { '{0} ({1}): {2}' -f $_.Requisito, (@($_.ExigidoPor) -join ', '), $_.Motivo }) -join ' | ') } else { 'requisitos das tarefas pedidas atendidos' }
    return [pscustomobject][ordered]@{ Aprovado = ($falhas.Count -eq 0); CodigoSaida = $codigo; Motivo = $motivo; Requisitos = $itens }
}

function Test-ConectividadeAD {
    <#
      EFEITO (rede, SOMENTE LEITURA; 7.6 pré-voo): um controlador do domínio da
      MÁQUINA responde à leitura LDAP do rootDSE dentro do prazo (runspace
      próprio, Invoke-ComTempoLimite). Nada é gravado no AD.
    #>
    param([string]$DominioDns, [int]$TimeoutSeg = 3)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $fim = { param($Ok, $Motivo, $Servidor) [pscustomobject]@{ Ok = [bool]$Ok; Motivo = $Motivo; Servidor = $Servidor; DuracaoMs = [int]$sw.ElapsedMilliseconds } }
    if (-not $DominioDns) { return (& $fim $false 'a máquina não está num domínio AD verificado' $null) }
    $ad = Initialize-AdaptadorLDAP
    if (-not $ad.Disponivel) { return (& $fim $false ('adaptador LDAP indisponível: {0}' -f $ad.Erro) $null) }
    $bloco = {
        param($Dominio, $Prazo)
        $ErrorActionPreference = 'Stop'
        Add-Type -AssemblyName System.DirectoryServices.Protocols
        $id = New-Object System.DirectoryServices.Protocols.LdapDirectoryIdentifier($Dominio, 389, $false, $false)
        $con = New-Object System.DirectoryServices.Protocols.LdapConnection($id)
        try {
            $con.Timeout = [TimeSpan]::FromSeconds($Prazo)
            $con.SessionOptions.ProtocolVersion = 3
            $req = New-Object System.DirectoryServices.Protocols.SearchRequest('', '(objectClass=*)', [System.DirectoryServices.Protocols.SearchScope]::Base, [string[]]@('dnsHostName'))
            $resp = $con.SendRequest($req, [TimeSpan]::FromSeconds($Prazo))
            $srv = $null
            if ($resp.Entries.Count -gt 0 -and $resp.Entries[0].Attributes.Contains('dnsHostName')) { $srv = "$($resp.Entries[0].Attributes['dnsHostName'][0])" }
            [pscustomobject]@{ Ok = $true; Servidor = $srv }
        } finally { $con.Dispose() }
    }
    $r = Invoke-ComTempoLimite -Bloco $bloco -Argumentos @($DominioDns, $TimeoutSeg) -TimeoutSeg ($TimeoutSeg + 1)
    if (-not $r.Concluido) { return (& $fim $false ('nenhum controlador de {0} respondeu: {1}' -f $DominioDns, $r.Erro) $null) }
    $o = @($r.Resultado | Where-Object { $_ -and $_.Ok }) | Select-Object -First 1
    if (-not $o) { return (& $fim $false ('controlador de {0} não respondeu à leitura do rootDSE: {1}' -f $DominioDns, $(if ($r.Erro) { $r.Erro } else { 'sem resposta' })) $null) }
    return (& $fim $true ('{0} respondeu (rootDSE lido)' -f $(if ($o.Servidor) { $o.Servidor } else { $DominioDns })) $o.Servidor)
}

function Invoke-PreVoo {
    <#
      EFEITO (leitura + grava o próprio JSON; 7.6): executa só as verificações
      que as tarefas efetivas exigem, monta o resultado (Get-ResultadoPreVoo),
      registra no log, grava PreVoo_<RunId>.json na pasta do log e, quando
      ABORTA, escreve uma linha "PREVOO|{json}" no console (para RMM). Nunca
      altera nada no Windows.
    #>
    param([string[]]$Tarefas = @())
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $efetivas = @(Get-TarefasEfetivas -Lista $Tarefas)
    $plano = @(Get-PlanoPreVoo -Tarefas $efetivas)
    $adm = [bool]$Script:Ambiente.Administrador
    $ver = @{}
    foreach ($p in $plano) {
        $t0 = $sw.ElapsedMilliseconds
        switch ($p.Requisito) {
            'Admin' {
                $ver.Admin = [pscustomobject]@{ Ok = $adm; Motivo = $(if ($adm) { 'processo elevado' } else { 'o processo não está elevado — execute como administrador' }); DuracaoMs = 0 }
            }
            'AD' {
                $dom = if ($Script:Ambiente.PartOfDomain -and $Script:Ambiente.IngressoVerificado -and $Script:Ambiente.DominioDNS) { "$($Script:Ambiente.DominioDNS)" } else { $null }
                $ver.AD = Test-ConectividadeAD -DominioDns $dom -TimeoutSeg $Script:TimeoutPreVooADSeg
            }
            'SecureBoot' {
                if (-not $adm) { $ver.SecureBoot = [pscustomobject]@{ Ok = $false; Motivo = 'não verificável sem administrador'; DuracaoMs = 0 } }
                else {
                    $sb = $null; try { $sb = Test-SecureBoot } catch { <# Secure Boot ilegível: conta como não verificado (Ok = $false) #> }
                    $ok = [bool]($sb -and $sb.Resultado -eq 'Ativo')
                    $ver.SecureBoot = [pscustomobject]@{ Ok = $ok; Motivo = $(if ($ok) { 'UEFI com Secure Boot ativo' } elseif ($sb) { 'Secure Boot: {0}' -f $sb.Resultado } else { 'consulta do Secure Boot falhou' }); DuracaoMs = [int]($sw.ElapsedMilliseconds - $t0) }
                }
            }
        }
    }
    $res = Get-ResultadoPreVoo -Plano $plano -Verificacoes $ver -CodigoAdmin $Script:ExitCode.PrivilegioInsuf -CodigoRequisito $Script:ExitCode.RequisitoIndisponivel
    # TPM: só INFORMATIVO e SEM leitura nova — nenhuma tarefa depende dele; o pré-voo informa o estado já
    # coletado pelo Diagnóstico nesta execução, se houver (o pré-voo continua mínimo e sem efeito)
    $tpmEstado = $null; try { $tpmEstado = $Script:Estado.Seguranca.TPM } catch { <# estado do TPM ausente: informa "não consultado" #> }
    $tpm = if ($tpmEstado -and $tpmEstado.PSObject.Properties['Nivel']) { "$($tpmEstado.Nivel)" } elseif ($tpmEstado) { 'coletado pelo Diagnóstico' } else { 'não consultado no pré-voo (nenhuma tarefa depende do TPM; o Diagnóstico informa o estado)' }
    $obj = [pscustomobject][ordered]@{
        Tipo = 'PreVoo'; Versao = $Script:Versao; RunId = $Script:Estado.RunId; DataUtc = [DateTime]::UtcNow.ToString('o'); Modo = $Script:Estado.ModoEfetivo
        TarefasPedidas = @($Tarefas | Where-Object { $_ }); TarefasEfetivas = $efetivas; Requisitos = @($res.Requisitos)
        Informativo = [pscustomobject]@{ TPM = $tpm; Administrador = $adm }
        Resultado = $(if ($res.Aprovado) { 'Aprovado' } else { 'Abortado' }); CodigoSaida = $res.CodigoSaida; Motivo = $res.Motivo; DuracaoMs = [int]$sw.ElapsedMilliseconds
    }
    $Script:Estado.PreVoo = $obj
    foreach ($i in $res.Requisitos) { Write-Log ('PRÉ-VOO | {0} | {1} | exigido por: {2} | {3} | {4} ms' -f $i.Requisito, $i.Resultado, (@($i.ExigidoPor) -join ', '), $i.Motivo, $i.DuracaoMs) $(if ($i.Resultado -eq 'OK') { 'OK' } else { 'ERRO' }) }
    Write-Log ('PRÉ-VOO: {0} em {1} ms — {2}' -f $obj.Resultado, $obj.DuracaoMs, $obj.Motivo) $(if ($res.Aprovado) { 'INFO' } else { 'ERRO' })
    $json = $obj | ConvertTo-Json -Depth 5 -Compress
    if ($Script:Estado.LogFile) {
        try {
            $arq = Join-Path (Split-Path -Parent $Script:Estado.LogFile) ('PreVoo_{0}.json' -f $Script:Estado.RunId)
            Set-Content -LiteralPath $arq -Value ($obj | ConvertTo-Json -Depth 5) -Encoding UTF8 -ErrorAction Stop
            Write-Log ('Pré-voo registrado em {0}' -f $arq) 'DETAL' -SemConsole
        } catch { Write-Log ('Não foi possível gravar o JSON do pré-voo: {0}' -f $_.Exception.Message) 'AVISO' }
    }
    if (-not $res.Aprovado) { Write-Host ('PREVOO|{0}' -f $json) }
    return $obj
}

function Test-OpcaoExigeAdmin {
    <# PURA (7.6): a opção do menu técnico está marcada [ADM] no MODELO do menu (fonte única). #>
    param([string]$Opcao, $Modelo)
    if (-not $Modelo) { return $false }
    $item = @(@($Modelo.Grupos) | ForEach-Object { @($_.Itens) } | Where-Object { "$($_.Numero)" -eq $Opcao }) | Select-Object -First 1
    return [bool]($item -and $item.RequerAdm)
}

function Confirm-ElevacaoOpcao {
    <#
      7.6 — opção [ADM] escolhida SEM elevação: oferece o UAC (Request-Elevacao
      relança a entrada com os mesmos parâmetros e espera). Devolve 'Elevou'
      (a instância elevada já rodou; esta deve encerrar), 'Recusou' ou 'Falhou'.
      Sem operador (Silencioso/NaoPausar) ou já numa instância elevada que ainda
      não é administradora => 'Recusou'. Credenciais: só no diálogo do Windows.
    #>
    param([string]$Opcao, [string]$Texto = '')
    if ($Silencioso -or $NaoPausar -or $Elevado) {
        Write-Log ('Opção {0} exige administrador e não há como elevar nesta sessão — cancelada.' -f $Opcao) 'AVISO'
        return 'Recusou'
    }
    Write-Host ''
    Write-Host ('   A opção {0}{1} exige administrador.' -f $Opcao, $(if ($Texto) { " ($Texto)" } else { '' })) -ForegroundColor Yellow
    # 7.3.1 — a janela elevada é uma NOVA execução: lê o config.json de novo e não recebe as alterações da opção 10
    Write-Host '   A janela elevada é uma nova execução: as alterações feitas na opção 10 não passam para ela (só a simulação ligada).' -ForegroundColor Yellow
    if ((Read-Host '   Reiniciar como administrador agora? (S/N)') -notmatch '^[SsYy]') {
        Write-Log ('Opção {0} cancelada: exige administrador e a elevação foi recusada.' -f $Opcao) 'INFO'
        return 'Recusou'
    }
    if (Request-Elevacao) {
        $Script:Estado.EncerradoPorElevacao = $true
        Write-Log ('Opção {0}: a instância elevada foi concluída; esta instância limitada será encerrada.' -f $Opcao) 'INFO'
        return 'Elevou'
    }
    Write-Log ('Opção {0} cancelada: a elevação não foi concluída (UAC recusado ou falhou).' -f $Opcao) 'AVISO'
    return 'Falhou'
}
