# Manutenção Windows Unificada — módulo ManutencaoWindows
# 10b-Politica-AD9Meses
# Parte do antigo script único, na MESMA ordem; carregado pelo ManutencaoWindows.psm1 (ou por
# dot-source nos testes). Só definições: nada é executado ao carregar.

# =============================================================================
#  SEÇÃO 10b — rc6: POLÍTICA Inativos9MesesAD
#  Remove SOMENTE o perfil LOCAL (pasta + ProfileList) de uma conta de DOMÍNIO
#  identificada pelo SID, quando o uso LOCAL e o último logon no AD são ambos
#  anteriores a (agora validado − 9 meses de calendário). A conta no AD é
#  PRESERVADA: nada é gravado no AD (nenhum Remove-ADUser, Disable-ADAccount
#  ou escrita LDAP). Contas locais, Entra ID, órfãos e contas sem perfil ficam
#  FORA do escopo. A política 365 (depreciada) não é reaproveitada.
#
#  Referências (consultadas em 27/09/2026):
#   - learn.microsoft.com/windows/win32/adschema/a-lastlogon — NÃO replicado:
#     cada DC guarda o seu; o valor real é o MAIOR entre os DCs do domínio;
#   - .../a-lastlogontimestamp — replicado, atualizado só quando o valor
#     anterior é mais antigo que ms-DS-Logon-Time-Sync-Interval (padrão 14
#     dias menos até 5 dias aleatórios): serve de triagem/preservação, NUNCA
#     de prova isolada de inatividade;
#   - .../a-msds-logontimesyncinterval.
#  Leitura: System.DirectoryServices(.Protocols) do próprio .NET, com as
#  credenciais do processo (Negotiate, assinatura e selagem LDAP). Não exige
#  RSAT, não instala nada, não armazena senha e não desativa validação.
#  Consultas SEQUENCIAIS (concorrência 1), tempo-limite por operação
#  (TimeoutConsultaADSegundos), sem repetição automática e com teto total
#  (TempoMaximoAvaliacaoADMinutos). DC sem resposta = cobertura incompleta =
#  perfil PRESERVADO.
# =============================================================================

$Script:MesesPoliticaInativosAD = 9     # premissa do solicitante: NOVE meses de calendário (não 270 dias); não configurável
$Script:NomeModuloInativosAD   = 'Perfis AD inativos 9 meses'
$Script:CodigosAutorizacaoAD   = @('DESTRUTIVO', 'TRAVA', 'DOMINIO', 'BACKUP')
$Script:ToleranciaFuturoADSeg  = 300    # carimbo do AD além de agora + 5 min é tratado como inválido
$Script:PrazoAvaliacaoADSeg    = $null  # teto da rodada (segundos monotônicos); $null = sem rodada ativa
$Script:JanelaResidualAD = 'A leitura do AD e a remoção local NÃO são atômicas: um logon ocorrido entre a última revalidação e a remoção não é detectado (janela residual de segundos, após a revalidação final).'

function Get-LimiteInatividadeMesesUtc {
    <# PURA (rc6): agora (UTC) menos N meses de CALENDÁRIO — nunca "N x 30 dias". #>
    param([Parameter(Mandatory = $true)][datetime]$AgoraUtc, [int]$Meses = $Script:MesesPoliticaInativosAD)
    $a = if ($AgoraUtc.Kind -eq [DateTimeKind]::Local) { $AgoraUtc.ToUniversalTime() } else { [datetime]::SpecifyKind($AgoraUtc, [DateTimeKind]::Utc) }
    return [datetime]::SpecifyKind($a.AddMonths(-$Meses), [DateTimeKind]::Utc)
}

function ConvertFrom-FileTimeAD {
    <#
      PURA (rc6): valor FILETIME do AD (lastLogon / lastLogonTimestamp) -> UTC.
        Ausente  valor nulo/vazio;
        Zero     0 ou 0x7FFFFFFFFFFFFFFF ("nunca"): AUSÊNCIA de prova, não inatividade;
        Invalido texto não numérico, negativo ou fora do calendário;
        Valido   Utc preenchido.
    #>
    param($Valor)
    $obj = { param($E, $U = $null) [pscustomobject]@{ Estado = $E; Utc = $U } }
    if ($null -eq $Valor -or "$Valor".Trim() -eq '') { return (& $obj 'Ausente') }
    $n = [long]0
    if (-not [long]::TryParse("$Valor".Trim(), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$n)) { return (& $obj 'Invalido') }
    if ($n -eq 0 -or $n -eq [long]::MaxValue) { return (& $obj 'Zero') }
    if ($n -lt 0) { return (& $obj 'Invalido') }
    try { return (& $obj 'Valido' ([datetime]::FromFileTimeUtc($n))) } catch { return (& $obj 'Invalido') }
}

function Get-AvaliacaoUsoLocalLimite {
    <#
      PURA (rc6): o uso LOCAL é estritamente anterior ao limite? Usa a data
      CONSERVADORA de Get-UltimoUsoPerfil (a mais recente entre fonte confiável
      e auxiliar): fonte auxiliar recente impede a remoção; ausência de fonte
      confiável não prova abandono; data futura é inconsistência.
    #>
    param($Uso, [Parameter(Mandatory = $true)][datetime]$LimiteUtc, [Parameter(Mandatory = $true)][datetime]$AgoraUtc)
    $obj = { param($A, $C, $M, $U = $null) [pscustomobject]@{ Anterior = [bool]$A; Codigo = $C; Motivo = $M; UltimoUsoUtc = $U } }
    if (-not $Uso -or -not $Uso.TemFonteConfiavel -or -not $Uso.DataConservadora) {
        return (& $obj $false 'LOCAL_SEM_FONTE' 'sem fonte confiável de último uso local — ausência de fonte não prova abandono')
    }
    $u = ([datetime]$Uso.DataConservadora).ToUniversalTime()
    if ($u -gt $AgoraUtc.AddMinutes(5)) { return (& $obj $false 'LOCAL_DATA_FUTURA' ('último uso local no futuro ({0:u}) — relógio ou dado inconsistente' -f $u) $u) }
    if ($u -ge $LimiteUtc) { return (& $obj $false 'LOCAL_RECENTE' ('uso local em {0:u} ({1}) não é anterior ao limite {2:u}' -f $u, $Uso.FonteConfiavel, $LimiteUtc) $u) }
    return (& $obj $true 'LOCAL_ANTERIOR' ('uso local em {0:u} anterior ao limite {1:u}' -f $u, $LimiteUtc) $u)
}

function Get-AvaliacaoAtividadeAD {
    <#
      PURA (rc6): evidência bruta da consulta AD -> estado da atividade.
        AtivoRecente      alguma evidência VÁLIDA >= limite (basta UMA para preservar);
        InativoConfirmado identidade exata por objectSid, topologia completa,
                          TODOS os DCs esperados responderam com o mesmo objectSid,
                          maior lastLogon válido e não nulo < limite, e
                          lastLogonTimestamp (se válido) < limite;
        Desconhecido      identidade ambígua/ausente/divergente, cobertura
                          incompleta, zero/nulo, data inválida ou cancelamento;
        Falha             adaptador indisponível, domínio não resolvido ou busca
                          do objeto falhou.
      Só InativoConfirmado permite a política; os demais PRESERVAM o perfil.
      Enabled (userAccountControl) é registrado à parte: desabilitada NÃO é
      sinônimo de inativa.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, $Topologia = $null, $Busca = $null, [object[]]$Leituras = @(),
          [Parameter(Mandatory = $true)][datetime]$LimiteUtc, [Parameter(Mandatory = $true)][datetime]$AgoraUtc,
          [bool]$Cancelado = $false, [string]$ErroAdaptador = '', [int]$ToleranciaFuturoSeg = $Script:ToleranciaFuturoADSeg)
    $r = [ordered]@{ Estado = 'Desconhecido'; Codigo = 'AD_INDET'; Motivo = ''; Sid = $Sid; LimiteUtc = $LimiteUtc
                     DominioSid = $null; DominioDns = $null; OrigemTopologia = $null; ObjetoDn = $null; Conta = $null; Habilitada = $null
                     LastLogonTimestampUtc = $null; MaiorLastLogonUtc = $null; DcMaiorLastLogon = $null; MaiorLogonUtc = $null; FonteMaiorLogon = $null
                     DcsEsperados = @(); DcsRespondentes = @(); DcsSemResposta = @(); Rodcs = @(); Completo = $false
                     # 7.5 — três dimensões SEPARADAS: cobertura (quantos DCs esperados
                     # responderam), validade dos dados e atividade. "Completo" = cobertura
                     # completa, qualquer que seja a atividade (antes, AtivoRecente saía
                     # antes de marcar a cobertura e aparecia sempre como "Parcial").
                     Cobertura = 'Nenhuma'; DadosValidos = $null; Atividade = 'Indeterminada'
                     Privilegiada = $null }   # rc8 — adminCount: só VETO na 7.5 (null = identidade não resolvida)
    $fim = { param($E, $C, $M) $r.Estado = $E; $r.Codigo = $C; $r.Motivo = $M; return [pscustomobject]$r }
    if ($ErroAdaptador) { return (& $fim 'Falha' 'AD_ADAPTADOR' ('adaptador LDAP indisponível ({0}); RSAT não é exigido e nada foi instalado' -f $ErroAdaptador)) }
    if (-not $Topologia) { return (& $fim 'Falha' 'AD_DESCOBERTA' 'topologia do domínio não consultada') }
    $r.DominioSid = $Topologia.DominioSid; $r.DominioDns = $Topologia.DominioDns; $r.OrigemTopologia = $Topologia.Origem
    $errosTopo = (@($Topologia.Erros) | Select-Object -First 3) -join '; '
    if (-not $Topologia.Encontrado) {
        return (& $fim 'Falha' 'AD_DOMINIO_NAO_RESOLVIDO' ('domínio do SID ({0}) não resolvido na floresta nem nas confianças{1}' -f $Topologia.DominioSid, $(if ($errosTopo) { ": $errosTopo" } else { '' })))
    }
    $esperados = @(@($Topologia.DCs) | Where-Object { $_ -and "$($_.Nome)" } | ForEach-Object { "$($_.Nome)" } | Select-Object -Unique)
    $r.DcsEsperados = $esperados
    $r.Rodcs = @(@($Topologia.DCs) | Where-Object { $_ -and $_.RODC -eq $true } | ForEach-Object { "$($_.Nome)" })

    # ---- identidade: correspondência EXATA por objectSid, nunca por nome ----
    if (-not $Busca -or $Busca.Sucesso -ne $true) {
        return (& $fim 'Falha' 'AD_CONSULTA_FALHOU' ('busca do objeto por objectSid falhou: {0}' -f $(if ($Busca) { $Busca.Erro } else { 'não executada' })))
    }
    $objs = @(@($Busca.Objetos) | Where-Object { $_ })
    $porHist = @($objs | Where-Object { @($_.SidHistorico) -contains $Sid })
    if ($porHist.Count) { return (& $fim 'Desconhecido' 'AD_SIDHISTORY' ('o SID do perfil consta em sIDHistory de {0} (conta migrada): identidade ambígua — perfil preservado' -f (($porHist | ForEach-Object { $_.Dn }) -join '; '))) }
    $porSid = @($objs | Where-Object { "$($_.SidObjeto)" -eq $Sid })
    if ($porSid.Count -eq 0) { return (& $fim 'Desconhecido' 'AD_OBJETO_AUSENTE' ('nenhum objeto com objectSid = {0} no domínio {1} (conta removida, SID divergente ou domínio errado)' -f $Sid, $Topologia.DominioDns)) }
    if ($objs.Count -gt 1) { return (& $fim 'Desconhecido' 'AD_AMBIGUO' ('{0} objetos correspondem ao SID — identidade ambígua' -f $objs.Count)) }
    $o = $porSid[0]
    $r.ObjetoDn = $o.Dn; $r.Conta = $o.Sam
    $r.Privilegiada = ConvertTo-PrivilegioAdminCount $(if ($o.PSObject.Properties['AdminCount']) { $o.AdminCount } else { $null })
    $uac = [long]0
    if ($null -ne $o.Uac -and [long]::TryParse("$($o.Uac)", [ref]$uac)) { $r.Habilitada = -not [bool]($uac -band 2) }

    # ---- carimbos ----
    $validos = New-Object System.Collections.ArrayList; $invalidos = @()
    $limFuturo = $AgoraUtc.AddSeconds($ToleranciaFuturoSeg)
    $lt = ConvertFrom-FileTimeAD $o.LastLogonTimestamp
    if ($lt.Estado -eq 'Valido') {
        if ($lt.Utc -gt $limFuturo) { $invalidos += ('lastLogonTimestamp no futuro ({0:u})' -f $lt.Utc) }
        else { $r.LastLogonTimestampUtc = $lt.Utc; [void]$validos.Add([pscustomobject]@{ Utc = $lt.Utc; Fonte = 'lastLogonTimestamp (replicado)' }) }
    } elseif ($lt.Estado -eq 'Invalido') { $invalidos += 'lastLogonTimestamp ilegível' }
    $resp = @(); $semResp = @(); $maiorLL = $null; $dcMaior = $null
    foreach ($nomeDc in $esperados) {
        $lei = @(@($Leituras) | Where-Object { $_ -and "$($_.Servidor)" -ieq $nomeDc }) | Select-Object -First 1
        if (-not $lei -or $lei.Sucesso -ne $true) { $semResp += ('{0} ({1})' -f $nomeDc, $(if ($lei -and $lei.Erro) { $lei.Erro } else { 'não consultado' })); continue }
        if ("$($lei.SidObjeto)" -ne $Sid) {
            $r.DcsRespondentes = $resp; $r.Cobertura = $(if ($resp.Count) { 'Parcial' } else { 'Nenhuma' }); $r.DadosValidos = $false
            return (& $fim 'Desconhecido' 'AD_SID_DIVERGENTE' ('o DC {0} devolveu objectSid "{1}" para o objeto — identidade divergente' -f $nomeDc, $lei.SidObjeto))
        }
        $resp += $nomeDc
        $v = ConvertFrom-FileTimeAD $lei.LastLogon
        if ($v.Estado -eq 'Valido') {
            if ($v.Utc -gt $limFuturo) { $invalidos += ('lastLogon no futuro em {0} ({1:u})' -f $nomeDc, $v.Utc); continue }
            [void]$validos.Add([pscustomobject]@{ Utc = $v.Utc; Fonte = "lastLogon@$nomeDc" })
            if ($null -eq $maiorLL -or $v.Utc -gt $maiorLL) { $maiorLL = $v.Utc; $dcMaior = $nomeDc }
        } elseif ($v.Estado -eq 'Invalido') { $invalidos += "lastLogon ilegível em $nomeDc" }
    }
    $r.DcsRespondentes = $resp; $r.DcsSemResposta = $semResp; $r.MaiorLastLogonUtc = $maiorLL; $r.DcMaiorLastLogon = $dcMaior
    $maior = @($validos | Sort-Object Utc -Descending) | Select-Object -First 1
    if ($maior) { $r.MaiorLogonUtc = $maior.Utc; $r.FonteMaiorLogon = $maior.Fonte }
    # 7.5 — cobertura e validade calculadas ANTES da atividade (dimensões separadas)
    $r.Cobertura = if ($Topologia.Completo -and $esperados.Count -gt 0 -and $semResp.Count -eq 0 -and -not $Cancelado) { 'Completa' } elseif ($resp.Count -gt 0) { 'Parcial' } else { 'Nenhuma' }
    $r.Completo = ($r.Cobertura -eq 'Completa')
    $r.DadosValidos = ($invalidos.Count -eq 0)

    # Uma evidência recente basta para PRESERVAR (mesmo com cobertura parcial);
    # a cobertura registrada continua a real (completa ou parcial).
    if ($maior -and $maior.Utc -ge $LimiteUtc) {
        $r.Atividade = 'Recente'
        return (& $fim 'AtivoRecente' 'AD_RECENTE' ('logon no AD em {0:u} ({1}) não é anterior ao limite {2:u} (cobertura {3})' -f $maior.Utc, $maior.Fonte, $LimiteUtc, $r.Cobertura.ToLowerInvariant()))
    }
    if ($Cancelado) { return (& $fim 'Desconhecido' 'AD_CANCELADO' 'consulta cancelada pelo operador antes de cobrir todos os DCs') }
    if ($invalidos.Count) { return (& $fim 'Desconhecido' 'AD_DATA_INVALIDA' ($invalidos -join '; ')) }
    if (-not $Topologia.Completo) { return (& $fim 'Desconhecido' 'AD_DESCOBERTA_INCOMPLETA' ('descoberta dos controladores incompleta{0}' -f $(if ($errosTopo) { ": $errosTopo" } else { '' }))) }
    if ($esperados.Count -eq 0) { return (& $fim 'Desconhecido' 'AD_SEM_DC' 'nenhum controlador de domínio descoberto') }
    if ($semResp.Count) {
        return (& $fim 'Desconhecido' 'AD_COBERTURA_INCOMPLETA' ('{0} de {1} DC(s) sem resposta — ausência de atividade não comprovada: {2}' -f $semResp.Count, $esperados.Count, (($semResp | Select-Object -First 3) -join '; ')))
    }
    if ($null -eq $maiorLL) { return (& $fim 'Desconhecido' 'AD_SEM_LOGON' 'nenhum DC registra lastLogon (zero/nulo = ausência de prova: conta nunca logada ou dado perdido; lastLogonTimestamp sozinho não basta)') }
    $r.Atividade = 'Inativa'
    # 7.5 — texto sem ambiguidade com e sem lastLogonTimestamp (antes: "… e lastLogonTimestamp ausente anteriores ao limite")
    $txtLlt = if ($r.LastLogonTimestampUtc) { ' e lastLogonTimestamp {0:u}, ambos anteriores ao limite {1:u}' -f $r.LastLogonTimestampUtc, $LimiteUtc } else { ', anterior ao limite {0:u} (lastLogonTimestamp ausente)' -f $LimiteUtc }
    return (& $fim 'InativoConfirmado' 'AD_INATIVO' ('maior lastLogon {0:u} em {1} ({2} de {2} DC(s) responderam){3}' -f $maiorLL, $dcMaior, $esperados.Count, $txtLlt))
}

function Initialize-AdaptadorLDAP {
    <# EFEITO (rc6): carrega System.DirectoryServices(.Protocols) do próprio .NET (GAC no 5.1; runtime no 7). Nada é instalado; RSAT não é exigido. #>
    try {
        Add-Type -AssemblyName System.DirectoryServices -ErrorAction Stop
        Add-Type -AssemblyName System.DirectoryServices.Protocols -ErrorAction Stop
        return [pscustomobject]@{ Disponivel = $true; Erro = $null }
    } catch { return [pscustomobject]@{ Disponivel = $false; Erro = $_.Exception.Message } }
}

function Invoke-ComTempoLimite {
    <#
      EFEITO (rc6): executa -Bloco num runspace PRÓPRIO e espera no máximo
      -TimeoutSeg. Tempo esgotado => Concluido=$false (o bloco é sinalizado
      para parar e o resultado é descartado). Toda operação de rede da consulta
      AD passa por aqui: nenhuma pode prender a ferramenta indefinidamente.
    #>
    param([Parameter(Mandatory = $true)][scriptblock]$Bloco, [object[]]$Argumentos = @(), [int]$TimeoutSeg = 15)
    $ps = $null; $h = $null
    try {
        $ps = [powershell]::Create()
        [void]$ps.AddScript($Bloco.ToString())
        foreach ($a in @($Argumentos)) { [void]$ps.AddArgument($a) }
        $h = $ps.BeginInvoke()
        if (-not $h.AsyncWaitHandle.WaitOne([TimeSpan]::FromSeconds([Math]::Max(1, $TimeoutSeg)))) {
            try { [void]$ps.BeginStop($null, $null) } catch { }
            return [pscustomobject]@{ Concluido = $false; Resultado = @(); Erro = ('tempo limite de {0} s esgotado' -f $TimeoutSeg) }
        }
        $saida = @($ps.EndInvoke($h))
        $erros = @($ps.Streams.Error | ForEach-Object { "$_" })
        return [pscustomobject]@{ Concluido = $true; Resultado = $saida; Erro = $(if ($erros.Count) { $erros -join ' | ' } else { $null }) }
    } catch {
        $msg = if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }
        return [pscustomobject]@{ Concluido = $false; Resultado = @(); Erro = $msg }
    } finally {
        if ($ps -and $h -and $h.IsCompleted) { $ps.Dispose() }
    }
}

function Get-TopologiaDominioAD {
    <#
      EFEITO (rede, somente leitura; rc6): localiza o domínio cujo objectSid é
      -SidDominio — na floresta atual e, se preciso, nos domínios de confiança
      — e lista TODOS os seus controladores (Domain.DomainControllers, que vem
      do contêiner de configuração: inclui RODCs, marcados por msDS-isRODC
      quando legível). Nunca usa o domínio da conta que executa nem o nome da
      pasta. Completo=$false em qualquer erro de enumeração.
      7.11 (Q3) — o tipo de cada réplica só é registrado quando COMPROVADO
      (msDS-isRODC booleano, ou "TRUE"/"FALSE"): valor ausente, malformado ou
      leitura que falha deixa RODC = $null com ErroTipo na réplica e o motivo em
      Erros (antes o catch vazio o escondia); ClassificacaoCompleta = todas as
      réplicas com tipo comprovado. Quem prova ausência exige o tipo comprovado.
    #>
    param([Parameter(Mandatory = $true)][string]$SidDominio, [int]$TimeoutSeg = 30)
    $bloco = {
        param($SidDominio)
        $ErrorActionPreference = 'Stop'
        Add-Type -AssemblyName System.DirectoryServices
        $res = [ordered]@{ Encontrado = $false; DominioSid = $SidDominio; DominioDns = $null; Pdc = $null; DCs = @(); Completo = $false; Origem = $null; Erros = @()
                           RaizFlorestaSid = $null; RaizFlorestaDns = $null; DominiosFloresta = $null   # 7.5 — contexto de floresta (privilégio)
                           ClassificacaoCompleta = $false }   # 7.11 (Q3)
        $sidDe = { param($d) $de = $d.GetDirectoryEntry(); try { (New-Object System.Security.Principal.SecurityIdentifier([byte[]]$de.Properties['objectSid'].Value, 0)).Value } finally { $de.Dispose() } }
        $dom = $null; $floresta = $null
        try { $floresta = [System.DirectoryServices.ActiveDirectory.Forest]::GetCurrentForest() } catch { $res.Erros += ('floresta atual: ' + $_.Exception.Message) }
        if ($floresta) {
            foreach ($d in @($floresta.Domains)) {
                try { if ((& $sidDe $d) -eq $SidDominio) { $dom = $d; $res.Origem = 'floresta'; break } } catch { $res.Erros += ('{0}: {1}' -f $d.Name, $_.Exception.Message) }
            }
            if (-not $dom) {
                $alvos = @()
                try { $alvos += @($floresta.GetAllTrustRelationships() | ForEach-Object { $_.TargetName }) } catch { $res.Erros += ('confianças da floresta: ' + $_.Exception.Message) }
                try { $alvos += @([System.DirectoryServices.ActiveDirectory.Domain]::GetComputerDomain().GetAllTrustRelationships() | ForEach-Object { $_.TargetName }) } catch { $res.Erros += ('confianças do domínio: ' + $_.Exception.Message) }
                foreach ($alvo in @($alvos | Select-Object -Unique)) {
                    try {
                        $ctx = New-Object System.DirectoryServices.ActiveDirectory.DirectoryContext([System.DirectoryServices.ActiveDirectory.DirectoryContextType]::Domain, $alvo)
                        $d = [System.DirectoryServices.ActiveDirectory.Domain]::GetDomain($ctx)
                        if ((& $sidDe $d) -eq $SidDominio) { $dom = $d; $res.Origem = ('confiança ({0})' -f $alvo); break }
                    } catch { $res.Erros += ('{0}: {1}' -f $alvo, $_.Exception.Message) }
                }
            }
        }
        if (-not $dom) { return [pscustomobject]$res }
        $res.Encontrado = $true; $res.DominioDns = $dom.Name
        try { $res.Pdc = $dom.PdcRoleOwner.Name } catch { $res.Erros += ('PDC: ' + $_.Exception.Message) }
        # 7.5 — raiz da floresta do domínio do SID (Enterprise/Schema Admins moram nela)
        try {
            $fl = if ($res.Origem -eq 'floresta') { $floresta } else { $dom.Forest }
            $raiz = $fl.RootDomain
            $res.RaizFlorestaDns = $raiz.Name; $res.RaizFlorestaSid = & $sidDe $raiz; $res.DominiosFloresta = @($fl.Domains).Count
        } catch { $res.Erros += ('raiz da floresta: ' + $_.Exception.Message) }
        try {
            $lista = @()
            foreach ($dc in @($dom.DomainControllers)) {
                $rodc = $null; $erroTipo = $null
                try {
                    $srv = $dc.GetDirectoryEntry()
                    # rc7 — msDS-isRODC é atributo CONSTRUÍDO: só vem quando pedido
                    # explicitamente (RefreshCache); sem isso o valor era sempre nulo.
                    try {
                        $ntds = $srv.Children.Find('CN=NTDS Settings')
                        try {
                            $ntds.RefreshCache([string[]]@('msDS-isRODC')); $v = $ntds.Properties['msDS-isRODC'].Value
                            # 7.11 (Q3) — só booleano (ou "TRUE"/"FALSE") comprova o tipo; [bool] de um texto qualquer era $true
                            if ($v -is [bool]) { $rodc = $v } elseif ("$v" -match '^(?i)(true|false)$') { $rodc = ("$v" -ieq 'true') }
                            elseif ($null -eq $v) { $erroTipo = 'msDS-isRODC sem valor' } else { $erroTipo = ('msDS-isRODC malformado: {0}' -f $v) }
                        } finally { $ntds.Dispose() }
                    } finally { $srv.Dispose() }
                } catch { $erroTipo = ('msDS-isRODC ilegível: {0}' -f $_.Exception.Message) }
                if ($erroTipo) { $res.Erros += ('{0}: tipo da réplica não comprovado ({1})' -f $dc.Name, $erroTipo) }
                $site = $null; try { $site = $dc.SiteName } catch { }
                $lista += [pscustomobject]@{ Nome = $dc.Name; Site = $site; RODC = $rodc; ErroTipo = $erroTipo }
            }
            $res.DCs = $lista; $res.Completo = ($lista.Count -gt 0)
            $res.ClassificacaoCompleta = ($lista.Count -gt 0) -and (@($lista | Where-Object { $_.RODC -isnot [bool] }).Count -eq 0)
        } catch { $res.Erros += ('controladores do domínio: ' + $_.Exception.Message) }
        [pscustomobject]$res
    }
    $r = Invoke-ComTempoLimite -Bloco $bloco -Argumentos @($SidDominio) -TimeoutSeg $TimeoutSeg
    if (-not $r.Concluido -or @($r.Resultado).Count -ne 1) {
        return [pscustomobject]@{ Encontrado = $false; DominioSid = $SidDominio; DominioDns = $null; Pdc = $null; DCs = @(); Completo = $false; Origem = $null
                                  RaizFlorestaSid = $null; RaizFlorestaDns = $null; DominiosFloresta = $null; ClassificacaoCompleta = $false
                                  Erros = @(('descoberta interrompida: {0}' -f $(if ($r.Erro) { $r.Erro } else { 'resultado vazio' }))) }
    }
    return @($r.Resultado)[0]
}

function Read-ObjetoADPorSid {
    <#
      EFEITO (rede, somente leitura; rc6): no DC -Servidor, busca no domínio
      -DominioDns os objetos com objectSid OU sIDHistory iguais a -Sid (filtro
      binário exato). Devolve TODOS (até 5) para o chamador detectar ambiguidade.
    #>
    param([Parameter(Mandatory = $true)][string]$Servidor, [Parameter(Mandatory = $true)][string]$DominioDns, [Parameter(Mandatory = $true)][string]$Sid, [int]$TimeoutSeg = 15)
    $bloco = {
        param($Servidor, $DominioDns, $Sid, $TimeoutSeg)
        $ErrorActionPreference = 'Stop'
        Add-Type -AssemblyName System.DirectoryServices.Protocols
        $t = [TimeSpan]::FromSeconds($TimeoutSeg)
        $so = New-Object System.Security.Principal.SecurityIdentifier($Sid)
        $b = New-Object byte[] ($so.BinaryLength); $so.GetBinaryForm($b, 0)
        $esc = -join ($b | ForEach-Object { '\{0:x2}' -f $_ })
        $base = 'DC=' + (($DominioDns.TrimEnd('.') -split '\.') -join ',DC=')
        $c = New-Object System.DirectoryServices.Protocols.LdapConnection((New-Object System.DirectoryServices.Protocols.LdapDirectoryIdentifier($Servidor, 389, $false, $false)))
        try {
            $c.AuthType = [System.DirectoryServices.Protocols.AuthType]::Negotiate
            $c.SessionOptions.ProtocolVersion = 3; $c.SessionOptions.Signing = $true; $c.SessionOptions.Sealing = $true
            $c.SessionOptions.ReferralChasing = [System.DirectoryServices.Protocols.ReferralChasingOptions]::None
            $c.Timeout = $t
            $c.Bind()
            $atr = [string[]]@('objectSid', 'sIDHistory', 'objectGUID', 'sAMAccountName', 'userAccountControl', 'lastLogonTimestamp', 'objectClass', 'adminCount', 'primaryGroupID')   # rc8 — adminCount; 7.5 — grupo primário
            $req = New-Object System.DirectoryServices.Protocols.SearchRequest($base, ('(|(objectSid={0})(sIDHistory={0}))' -f $esc), [System.DirectoryServices.Protocols.SearchScope]::Subtree, $atr)
            $req.SizeLimit = 5; $req.TimeLimit = $t
            $resp = [System.DirectoryServices.Protocols.SearchResponse]$c.SendRequest($req, $t)
            $objs = @()
            foreach ($e in $resp.Entries) {
                $a = $e.Attributes
                $bin = { param($n) if ($a.Contains($n)) { @($a[$n].GetValues([byte[]])) } else { @() } }
                $txt = { param($n) if ($a.Contains($n)) { "$(@($a[$n].GetValues([string]))[0])" } else { $null } }
                $sb = @(& $bin 'objectSid') | Select-Object -First 1
                $gb = @(& $bin 'objectGUID') | Select-Object -First 1
                $objs += [pscustomobject]@{
                    Dn = $e.DistinguishedName; Sam = (& $txt 'sAMAccountName')
                    Guid = $(if ($gb) { ([guid]::new([byte[]]$gb)).ToString() } else { $null })
                    SidObjeto = $(if ($sb) { (New-Object System.Security.Principal.SecurityIdentifier([byte[]]$sb, 0)).Value } else { $null })
                    SidHistorico = @(@(& $bin 'sIDHistory') | ForEach-Object { (New-Object System.Security.Principal.SecurityIdentifier([byte[]]$_, 0)).Value })
                    Uac = (& $txt 'userAccountControl'); LastLogonTimestamp = (& $txt 'lastLogonTimestamp'); AdminCount = (& $txt 'adminCount'); PrimaryGroupId = (& $txt 'primaryGroupID')
                    Classes = @($(if ($a.Contains('objectClass')) { $a['objectClass'].GetValues([string]) }))
                }
            }
            [pscustomobject]@{ Servidor = $Servidor; Sucesso = $true; Objetos = @($objs); Erro = $null }
        } finally { $c.Dispose() }
    }
    # 7.9 (R2) — a espera do runspace é o MESMO tempo-limite da etapa (antes +5 s fora do orçamento da rodada)
    $r = Invoke-ComTempoLimite -Bloco $bloco -Argumentos @($Servidor, $DominioDns, $Sid, $TimeoutSeg) -TimeoutSeg $TimeoutSeg
    if ($r.Concluido -and @($r.Resultado).Count -eq 1 -and -not $r.Erro) { return @($r.Resultado)[0] }
    return [pscustomobject]@{ Servidor = $Servidor; Sucesso = $false; Objetos = @(); Erro = $(if ($r.Erro) { $r.Erro } else { 'resultado vazio' }) }
}

function Get-BlocoLastLogonDC {
    <# 7.6 — o bloco LDAP (autônomo, SOMENTE LEITURA) de lastLogon/objectSid do objeto <GUID=...> NUM DC: o mesmo para Read-LastLogonDC (um DC) e Read-LastLogonDCLote (vários DCs ao mesmo tempo). #>
    return {
        param($Servidor, $Guid, $TimeoutSeg)
        $ErrorActionPreference = 'Stop'
        Add-Type -AssemblyName System.DirectoryServices.Protocols
        $t = [TimeSpan]::FromSeconds($TimeoutSeg)
        $c = New-Object System.DirectoryServices.Protocols.LdapConnection((New-Object System.DirectoryServices.Protocols.LdapDirectoryIdentifier($Servidor, 389, $false, $false)))
        try {
            $c.AuthType = [System.DirectoryServices.Protocols.AuthType]::Negotiate
            $c.SessionOptions.ProtocolVersion = 3; $c.SessionOptions.Signing = $true; $c.SessionOptions.Sealing = $true
            $c.SessionOptions.ReferralChasing = [System.DirectoryServices.Protocols.ReferralChasingOptions]::None
            $c.Timeout = $t
            $c.Bind()
            $req = New-Object System.DirectoryServices.Protocols.SearchRequest(('<GUID={0}>' -f $Guid), '(objectClass=*)', [System.DirectoryServices.Protocols.SearchScope]::Base, [string[]]@('lastLogon', 'objectSid'))
            $req.TimeLimit = $t
            $resp = [System.DirectoryServices.Protocols.SearchResponse]$c.SendRequest($req, $t)
            if ($resp.Entries.Count -ne 1) { throw ('{0} entrada(s) para o GUID {1}' -f $resp.Entries.Count, $Guid) }
            $a = $resp.Entries[0].Attributes
            $ll = if ($a.Contains('lastLogon')) { "$(@($a['lastLogon'].GetValues([string]))[0])" } else { $null }
            $sb = if ($a.Contains('objectSid')) { @($a['objectSid'].GetValues([byte[]]))[0] } else { $null }
            [pscustomobject]@{ Servidor = $Servidor; Sucesso = $true; LastLogon = $ll
                               SidObjeto = $(if ($sb) { (New-Object System.Security.Principal.SecurityIdentifier([byte[]]$sb, 0)).Value } else { $null }); Erro = $null }
        } finally { $c.Dispose() }
    }
}

function Read-LastLogonDC {
    <# EFEITO (rede, somente leitura; rc6): lastLogon e objectSid do objeto <GUID=...> NESTE DC (atributo não replicado). #>
    param([Parameter(Mandatory = $true)][string]$Servidor, [Parameter(Mandatory = $true)][string]$ObjectGuid, [int]$TimeoutSeg = 15)
    $bloco = Get-BlocoLastLogonDC   # 7.6 — bloco compartilhado com a leitura em lote
    # 7.9 (R2) — sem +5 s: a espera é o tempo-limite efetivo da etapa
    $r = Invoke-ComTempoLimite -Bloco $bloco -Argumentos @($Servidor, $ObjectGuid, $TimeoutSeg) -TimeoutSeg $TimeoutSeg
    if ($r.Concluido -and @($r.Resultado).Count -eq 1 -and -not $r.Erro) { return @($r.Resultado)[0] }
    return [pscustomobject]@{ Servidor = $Servidor; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = $(if ($r.Erro) { $r.Erro } else { 'resultado vazio' }) }
}

function Test-CancelamentoSolicitado {
    <# EFEITO (teclado; rc6): ESC durante a consulta AD cancela a avaliação. Sem operador ou com entrada redirecionada, nunca. #>
    if ($Silencioso -or $NaoPausar) { return $false }
    try { while ([Console]::KeyAvailable) { if ([Console]::ReadKey($true).Key -eq [ConsoleKey]::Escape) { return $true } } } catch { }
    return $false
}

function Get-InterrupcaoConsultaAD {
    <#
      7.8 (QA-05) — verificado ANTES de cada etapa de rede do AD (topologia,
      objeto, grupos, lastLogon): $null = pode seguir; senão o motivo — prazo da
      rodada esgotado (relógio monotônico) ou ESC do operador. Antes, só a
      leitura de lastLogon respeitava o prazo e o ESC: com o prazo já esgotado,
      topologia e busca do objeto (e os grupos do privilégio) ainda rodavam.
    #>
    # 7.9 (R2) — NO prazo exato também é esgotado (antes ">": uma etapa podia começar com saldo zero)
    if ($null -ne $Script:PrazoAvaliacaoADSeg -and (Get-SegundosMonotonicos) -ge $Script:PrazoAvaliacaoADSeg) { return 'tempo máximo da avaliação esgotado' }
    if (Test-CancelamentoSolicitado) { return 'cancelado pelo operador' }
    return $null
}

$Script:SaldoMinimoEtapaADSeg = 1   # 7.9 (R2) — saldo mínimo do orçamento para INICIAR uma etapa de rede do AD

function Get-TimeoutEtapaAD {
    <#
      PURA (7.9, R2): tempo-limite EFETIVO de UMA etapa de rede do AD dentro do
      orçamento monotônico da rodada. Sem prazo => o configurado. Com prazo:
      saldo = prazo - agora; saldo abaixo do mínimo => NÃO iniciar; senão
      min(configurado, saldo), em segundos inteiros para baixo. A API LDAP e a
      espera do runspace recebem esse MESMO valor: nada é somado fora dele.
      LIMITES DE CANCELAMENTO (declarados): as chamadas LDAP
      (System.DirectoryServices.Protocols) são SÍNCRONAS — o prazo e o ESC
      interrompem ENTRE etapas; uma etapa já iniciada dura no máximo o seu
      tempo-limite (<= saldo; Invoke-ComTempoLimite espera no mínimo 1 s). A
      resposta que chega com o prazo vencido é DESCARTADA
      (Test-RespostaADForaDoPrazo): nunca vira prova de nada.
    #>
    param([Parameter(Mandatory = $true)][double]$ConfiguradoSeg, $PrazoSeg = $null, [Parameter(Mandatory = $true)][double]$AgoraSeg, [double]$MinimoSeg = $Script:SaldoMinimoEtapaADSeg)
    $conf = [Math]::Max(1, [int][Math]::Floor($ConfiguradoSeg))
    if ($null -eq $PrazoSeg) { return [pscustomobject]@{ Iniciar = $true; TimeoutSeg = $conf; SaldoSeg = $null; Motivo = $null } }
    $minimo = [Math]::Max(1, $MinimoSeg)
    $saldo = [double]$PrazoSeg - $AgoraSeg
    if ($saldo -lt $minimo) {
        return [pscustomobject]@{ Iniciar = $false; TimeoutSeg = 0; SaldoSeg = $saldo
                                  Motivo = ('tempo máximo da avaliação esgotado (saldo {0} s; mínimo {1} s para iniciar uma etapa de rede)' -f ([Math]::Round([Math]::Max(0, $saldo), 2)).ToString([Globalization.CultureInfo]::InvariantCulture), $minimo) }
    }
    return [pscustomobject]@{ Iniciar = $true; TimeoutSeg = [int][Math]::Min($conf, [Math]::Floor($saldo)); SaldoSeg = $saldo; Motivo = $null }
}

function Get-EtapaAD {
    <#
      EFEITO (relógio e teclado; 7.9, R2): antes de UMA etapa de rede do AD —
      prazo/ESC (Get-InterrupcaoConsultaAD) e saldo do orçamento
      (Get-TimeoutEtapaAD). Devolve {Iniciar, TimeoutSeg, Motivo, Cancelado}.
    #>
    param([Parameter(Mandatory = $true)][double]$ConfiguradoSeg)
    $int = Get-InterrupcaoConsultaAD
    if ($int) { return [pscustomobject]@{ Iniciar = $false; TimeoutSeg = 0; Motivo = $int; Cancelado = ("$int" -like 'cancelado*') } }
    $t = Get-TimeoutEtapaAD -ConfiguradoSeg $ConfiguradoSeg -PrazoSeg $Script:PrazoAvaliacaoADSeg -AgoraSeg (Get-SegundosMonotonicos)
    return [pscustomobject]@{ Iniciar = $t.Iniciar; TimeoutSeg = $t.TimeoutSeg; Motivo = $t.Motivo; Cancelado = $false }
}

function Test-RespostaADForaDoPrazo {
    <# EFEITO (relógio; 7.9, R2): a resposta chegou com o prazo da rodada já vencido (agora >= prazo)? Resposta tardia NUNCA vira prova. #>
    return ($null -ne $Script:PrazoAvaliacaoADSeg -and (Get-SegundosMonotonicos) -ge [double]$Script:PrazoAvaliacaoADSeg)
}

function Get-EvidenciaAtividadeAD {
    <#
      rc6 — coleta a evidência de atividade AD de UM perfil (por SID) e a
      decide com Get-AvaliacaoAtividadeAD. Sequencial, com tempo-limite por
      operação e teto da rodada; progresso por DC; ESC cancela. A topologia
      pode vir do -CacheTopologia DA RODADA (chave = SID do domínio, registra
      origem, idade e completude); a revalidação antes da remoção NÃO passa
      cache: topologia e leituras são refeitas.
      7.9 (R2) — ORÇAMENTO: cada etapa de rede (topologia, busca do objeto, cada
      DC ou o lote paralelo) recebe tempo-limite = min(configurado, saldo da
      rodada) e não começa sem o saldo mínimo; resposta que chega com o prazo
      vencido (agora >= prazo) é DESCARTADA (indeterminada); a verificação se
      repete antes da decisão final. Nenhuma chamada nova depois do prazo/ESC.
      7.9 — a BUSCA do objeto por SID também fica no cache da rodada (chave
      "busca|<SID>"), compartilhada com o privilégio e a presença no AD.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, [Parameter(Mandatory = $true)][datetime]$LimiteUtc, [datetime]$AgoraUtc = (Get-AgoraUtc),
          [hashtable]$CacheTopologia = $null, [string]$Rotulo = '')
    $timeout = [Math]::Max(1, [int]$Script:Config.TimeoutConsultaADSegundos)
    $maxDc = [Math]::Max(1, [int]$Script:Config.MaxControladoresConsultaAD)
    $ev = [ordered]@{ Sid = $Sid; ConsultadoEmParedeUtc = (Get-RelogioParedeUtc).ToString('o'); ConsultadoEmSeg = (Get-SegundosMonotonicos)
                      OrigemTopologia = $null; IdadeTopologiaSeg = $null; Topologia = $null; Busca = $null; OrigemBusca = $null; Leituras = @(); Cancelado = $false; Avaliacao = $null }
    $sidObj = $null
    try { $sidObj = New-Object Security.Principal.SecurityIdentifier($Sid) } catch { }
    $domSid = if ($sidObj -and $sidObj.AccountDomainSid) { $sidObj.AccountDomainSid.Value } else { $null }
    if (-not $domSid) {
        $ev.Avaliacao = Get-AvaliacaoAtividadeAD -Sid $Sid -LimiteUtc $LimiteUtc -AgoraUtc $AgoraUtc -Topologia ([pscustomobject]@{ Encontrado = $false; DominioSid = $null; DominioDns = $null; DCs = @(); Completo = $false; Origem = $null; Erros = @('SID sem domínio de conta') })
        return [pscustomobject]$ev
    }
    $ad = Initialize-AdaptadorLDAP
    if (-not $ad.Disponivel) { $ev.Avaliacao = Get-AvaliacaoAtividadeAD -Sid $Sid -LimiteUtc $LimiteUtc -AgoraUtc $AgoraUtc -ErroAdaptador $ad.Erro; return [pscustomobject]$ev }
    # 7.8 (QA-05) — prazo/ESC antes de QUALQUER etapa de rede; interrupção => evidência indeterminada (perfil preservado)
    # 7.9 (R2) — também DEPOIS de cada etapa (resposta tardia) e antes da decisão final
    $interrompe = { param($motivo, [string]$Etapa = '') $ev.Cancelado = ("$motivo" -like 'cancelado*')
        $av = Get-AvaliacaoAtividadeAD -Sid $Sid -LimiteUtc $LimiteUtc -AgoraUtc $AgoraUtc -ErroAdaptador $motivo   # só a FORMA do resultado; estado/código abaixo
        $av.Estado = 'Desconhecido'; $av.Codigo = $(if ($ev.Cancelado) { 'AD_CANCELADO' } else { 'AD_PRAZO_ESGOTADO' })
        $quando = if ($Etapa) { $Etapa } elseif ($ev.Topologia) { 'antes da busca do objeto' } else { 'antes da topologia' }
        $av.Motivo = ('consulta AD interrompida {0}: {1} — nenhuma idade comprovada' -f $quando, $motivo)
        $ev.Avaliacao = $av; [pscustomobject]$ev }
    $tardia = 'resposta recebida com o prazo da rodada já vencido — descartada'
    $int = Get-InterrupcaoConsultaAD
    if ($int) { return (& $interrompe $int) }

    $topo = $null
    if ($CacheTopologia -and $CacheTopologia.ContainsKey($domSid)) {
        $c = $CacheTopologia[$domSid]
        if ($c.Topologia -and $c.Topologia.Encontrado -and $c.Topologia.Completo) {
            $topo = $c.Topologia; $ev.OrigemTopologia = 'cache da rodada'; $ev.IdadeTopologiaSeg = [Math]::Round((Get-SegundosMonotonicos) - [double]$c.ColetadaEmSeg, 1)
        }
    }
    if (-not $topo) {
        $et = Get-EtapaAD -ConfiguradoSeg ([Math]::Min(240, $timeout * 3))
        if (-not $et.Iniciar) { return (& $interrompe $et.Motivo 'antes da topologia') }
        if (-not $Script:Silencioso) { Write-Progress -Activity 'Consulta AD (somente leitura)' -Status ('descobrindo os controladores do domínio {0}' -f $domSid) }
        $topo = Get-TopologiaDominioAD -SidDominio $domSid -TimeoutSeg $et.TimeoutSeg
        if (Test-RespostaADForaDoPrazo) { $ev.Topologia = $topo; return (& $interrompe $tardia 'na topologia') }
        $ev.OrigemTopologia = 'descoberta'; $ev.IdadeTopologiaSeg = 0
        if ($CacheTopologia -and $topo.Encontrado -and $topo.Completo) { $CacheTopologia[$domSid] = @{ Topologia = $topo; ColetadaEmSeg = (Get-SegundosMonotonicos); Origem = 'descoberta' } }
    }
    $ev.Topologia = $topo
    $dcs = @(@($topo.DCs) | Where-Object { $_ -and "$($_.Nome)" })
    $leituras = New-Object System.Collections.ArrayList
    $cancel = $false; $semSaldo = $null
    if ($topo.Encontrado -and $dcs.Count) {
        # Busca do objeto: PDC primeiro; no máximo 2 servidores (sem repetição ilimitada).
        $chaveBusca = 'busca|' + $Sid
        if ($CacheTopologia -and $CacheTopologia.ContainsKey($chaveBusca) -and $CacheTopologia[$chaveBusca].Busca -and $CacheTopologia[$chaveBusca].Busca.Sucesso -and "$($CacheTopologia[$chaveBusca].DominioSid)" -eq $domSid) {
            $ev.Busca = $CacheTopologia[$chaveBusca].Busca; $ev.OrigemBusca = 'cache da rodada'
        } else {
            $ordem = @(@($dcs | Where-Object { "$($_.Nome)" -ieq "$($topo.Pdc)" }) + @($dcs | Where-Object { "$($_.Nome)" -ine "$($topo.Pdc)" }) | Select-Object -First 2)
            foreach ($s in $ordem) {
                $et = Get-EtapaAD -ConfiguradoSeg $timeout
                if (-not $et.Iniciar) { return (& $interrompe $et.Motivo 'antes da busca do objeto') }
                $ev.Busca = Read-ObjetoADPorSid -Servidor $s.Nome -DominioDns $topo.DominioDns -Sid $Sid -TimeoutSeg $et.TimeoutSeg
                if (Test-RespostaADForaDoPrazo) { return (& $interrompe $tardia 'na busca do objeto') }
                if ($ev.Busca.Sucesso) { break }
            }
            $ev.OrigemBusca = 'consulta'
            if ($CacheTopologia -and $ev.Busca -and $ev.Busca.Sucesso) { $CacheTopologia[$chaveBusca] = @{ Busca = $ev.Busca; DominioSid = $domSid; ColetadaEmSeg = (Get-SegundosMonotonicos) } }
        }
        # @(...) POR FORA: "$x = if (...) { @(obj) }" desembrulha a lista de um
        # elemento e, no Windows PowerShell 5.1, [pscustomobject] não tem .Count
        # (a consulta nunca passava daqui no 5.1 — perfil sempre preservado).
        $objs = @(if ($ev.Busca -and $ev.Busca.Sucesso) { $ev.Busca.Objetos })
        $unico = @($objs | Where-Object { "$($_.SidObjeto)" -eq $Sid })
        if ($objs.Count -eq 1 -and $unico.Count -eq 1 -and $unico[0].Guid -and @($unico[0].SidHistorico).Count -eq 0 -and (Test-ColetaParalelaAtiva)) {
            # 7.6 — PowerShell 7: os DCs dentro do limite são lidos AO MESMO TEMPO (mesmo bloco LDAP; espera
            # total de UM prazo). 7.9 (R2) — esse prazo é o tempo-limite efetivo DENTRO do saldo da rodada.
            $alvos = @($dcs | Select-Object -First $maxDc); $resto = @($dcs | Select-Object -Skip $maxDc)
            $et = Get-EtapaAD -ConfiguradoSeg $timeout
            if (-not $et.Iniciar) {
                if ($et.Cancelado) { $cancel = $true } else { $semSaldo = $et.Motivo }
                foreach ($dc in $alvos) { [void]$leituras.Add([pscustomobject]@{ Servidor = $dc.Nome; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = ('não consultado: {0}' -f $et.Motivo) }) }
            } else {
                if (-not $Script:Silencioso) { Write-Progress -Activity 'Consulta AD (somente leitura)' -Status ('{0}: {1} DC(s) em paralelo' -f $(if ($Rotulo) { $Rotulo } else { $Sid }), $alvos.Count) }
                foreach ($x in @(Read-LastLogonDCLote -Servidores @($alvos | ForEach-Object { "$($_.Nome)" }) -ObjectGuid $unico[0].Guid -TimeoutSeg $et.TimeoutSeg)) { [void]$leituras.Add($x) }
                if (Test-RespostaADForaDoPrazo) { $ev.Leituras = @($leituras); return (& $interrompe $tardia 'nas leituras de lastLogon') }
            }
            foreach ($dc in $resto) { [void]$leituras.Add([pscustomobject]@{ Servidor = $dc.Nome; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = ('não consultado: limite MaxControladoresConsultaAD={0}' -f $maxDc) }) }
        } elseif ($objs.Count -eq 1 -and $unico.Count -eq 1 -and $unico[0].Guid -and @($unico[0].SidHistorico).Count -eq 0) {
            $k = 0
            foreach ($dc in $dcs) {
                $k++
                if ($k -gt $maxDc) { [void]$leituras.Add([pscustomobject]@{ Servidor = $dc.Nome; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = ('não consultado: limite MaxControladoresConsultaAD={0}' -f $maxDc) }); continue }
                if ($cancel -or $semSaldo) { [void]$leituras.Add([pscustomobject]@{ Servidor = $dc.Nome; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = ('não consultado: {0}' -f $(if ($cancel) { 'cancelado pelo operador' } else { $semSaldo })) }); continue }
                $et = Get-EtapaAD -ConfiguradoSeg $timeout
                if (-not $et.Iniciar) {
                    if ($et.Cancelado) { $cancel = $true } else { $semSaldo = $et.Motivo }
                    [void]$leituras.Add([pscustomobject]@{ Servidor = $dc.Nome; Sucesso = $false; LastLogon = $null; SidObjeto = $null; Erro = ('não consultado: {0}' -f $et.Motivo) }); continue
                }
                if (-not $Script:Silencioso) { Write-Progress -Activity 'Consulta AD (somente leitura) — ESC cancela' -Status ('{0}: DC {1} de {2} ({3})' -f $(if ($Rotulo) { $Rotulo } else { $Sid }), $k, $dcs.Count, $dc.Nome) -PercentComplete ([int](100 * ($k - 1) / [Math]::Max(1, $dcs.Count))) }
                [void]$leituras.Add((Read-LastLogonDC -Servidor $dc.Nome -ObjectGuid $unico[0].Guid -TimeoutSeg $et.TimeoutSeg))
                if (Test-RespostaADForaDoPrazo) { $ev.Leituras = @($leituras); return (& $interrompe $tardia ('na leitura de lastLogon em {0}' -f $dc.Nome)) }
            }
        }
    }
    if (-not $Script:Silencioso) { Write-Progress -Activity 'Consulta AD (somente leitura)' -Completed }
    $ev.Leituras = @($leituras); $ev.Cancelado = $cancel
    # 7.9 (R2) — saldo acabou no meio das leituras: prova incompleta POR PRAZO (código próprio); e, antes de
    # decidir, o prazo é conferido de novo: nada que chegue depois dele vira evidência
    if ($semSaldo) { return (& $interrompe $semSaldo 'durante as leituras de lastLogon') }
    if (Test-RespostaADForaDoPrazo) { return (& $interrompe $tardia 'antes da decisão') }
    $ev.Avaliacao = Get-AvaliacaoAtividadeAD -Sid $Sid -Topologia $topo -Busca $ev.Busca -Leituras @($leituras) -LimiteUtc $LimiteUtc -AgoraUtc $AgoraUtc -Cancelado $cancel
    return [pscustomobject]$ev
}

function ConvertTo-PrivilegioAdminCount {
    <#
      PURA (rc8; 7.5): adminCount -> VETO de privilégio.
        $true   adminCount positivo: a conta é ou FOI membro de grupo protegido
                (SDProp) — veto conservador, nunca removida;
        $false  ausente ou 0: SEM VETO. Isso NÃO prova ausência de privilégio
                (conta recém-promovida ainda sem SDProp, grupo aninhado, grupo
                primário) — a prova vem da associação transitiva (tokenGroups);
        $null   ilegível (indeterminado).
    #>
    param($Valor)
    $v = "$Valor".Trim()
    if (-not $v -or $v -eq '0') { return $false }
    if ($v -match '^-?\d+$') { return $true }
    return $null
}

# 7.5 — grupos PROTEGIDOS do AD (Appendix C: Protected Accounts and Groups) e
# vizinhos de mesmo risco. Associação TRANSITIVA por SID (tokenGroups inclui
# aninhamento e o grupo primário) => conta privilegiada, nunca removida.
$Script:RidsGruposProtegidosDominio  = @(512, 516, 520, 521, 526)        # Domain Admins, Domain Controllers, Group Policy Creator Owners, Read-only DCs, Key Admins
$Script:RidsGruposProtegidosFloresta = @(498, 518, 519, 527)             # Enterprise RODCs, Schema Admins, Enterprise Admins, Enterprise Key Admins (raiz da floresta)
$Script:SidsGruposProtegidosBuiltin  = @('S-1-5-32-544', 'S-1-5-32-548', 'S-1-5-32-549', 'S-1-5-32-550', 'S-1-5-32-551', 'S-1-5-32-552', 'S-1-5-32-578')
$Script:NomesGruposProtegidos = @{ '498' = 'Enterprise Read-only Domain Controllers'; '512' = 'Domain Admins'; '516' = 'Domain Controllers'; '518' = 'Schema Admins'; '519' = 'Enterprise Admins'
    '520' = 'Group Policy Creator Owners'; '521' = 'Read-only Domain Controllers'; '526' = 'Key Admins'; '527' = 'Enterprise Key Admins'
    'S-1-5-32-544' = 'Administrators'; 'S-1-5-32-548' = 'Account Operators'; 'S-1-5-32-549' = 'Server Operators'; 'S-1-5-32-550' = 'Print Operators'
    'S-1-5-32-551' = 'Backup Operators'; 'S-1-5-32-552' = 'Replicator'; 'S-1-5-32-578' = 'Hyper-V Administrators' }

function Get-AvaliacaoPrivilegioAD {
    <#
      PURA (rc8; 7.5): privilégio da conta de DOMÍNIO no AD.
      Só responde "sem privilégio" ($false) com PROVA COMPLETA:
        - identidade EXATA e única por objectSid (sem SIDHistory/homônimos);
        - adminCount sem veto (positivo => privilegiada; ilegível => indeterminado);
        - grupo primário (primaryGroupID) legível e fora dos grupos protegidos;
        - associação TRANSITIVA atual lida (tokenGroups: aninhamento e grupo
          primário) sem nenhum grupo protegido: Domain/Enterprise/Schema Admins,
          Key Admins, Domain Controllers, RODCs, GPO Creator Owners,
          Administrators, Account/Server/Print/Backup Operators, Replicator,
          Hyper-V Administrators e os SIDs de SidsProtegidosAdicionais;
        - contexto de floresta verificável: floresta de UM domínio, com a
          conta na raiz (Enterprise/Schema Admins são grupos universais da
          raiz; num domínio filho ou confiável, um DC do domínio da conta não
          garante esses vínculos).
      Qualquer falha ou lacuna => $null (INDETERMINADO: perfil preservado).
      Limites: ACLs delegadas arbitrárias e papéis do Microsoft Entra NÃO são
      detectados.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, $Topologia = $null, $Busca = $null, $Grupos = $null, [string]$ErroAdaptador = '',
          [string[]]$SidsProtegidosAdicionais = @(),
          [int[]]$RidsDominio = $Script:RidsGruposProtegidosDominio, [int[]]$RidsFloresta = $Script:RidsGruposProtegidosFloresta,
          [string[]]$SidsBuiltin = $Script:SidsGruposProtegidosBuiltin, [hashtable]$Nomes = $Script:NomesGruposProtegidos)
    $dominio = if ($Topologia) { $Topologia.DominioDns } else { $null }
    $r = { param($P, $C, $M, $Conta = $null, [string[]]$G = @()) [pscustomobject]@{ Privilegiada = $P; Codigo = $C; Motivo = $M; Conta = $Conta; Dominio = $dominio; GruposProtegidos = @($G); Fonte = 'tokenGroups' } }
    if ($ErroAdaptador) { return (& $r $null 'AD_ADAPTADOR' ('adaptador LDAP indisponível ({0})' -f $ErroAdaptador)) }
    if (-not $Topologia -or -not $Topologia.Encontrado) { return (& $r $null 'AD_DOMINIO_NAO_RESOLVIDO' 'domínio do SID não resolvido') }
    if (-not $Busca -or $Busca.Sucesso -ne $true) { return (& $r $null 'AD_CONSULTA_FALHOU' ('busca do objeto falhou: {0}' -f $(if ($Busca) { $Busca.Erro } else { 'não executada' }))) }
    $objs = @(@($Busca.Objetos) | Where-Object { $_ })
    if (@($objs | Where-Object { @($_.SidHistorico) -contains $Sid }).Count) { return (& $r $null 'AD_SIDHISTORY' 'SID em sIDHistory (conta migrada): identidade ambígua') }
    $porSid = @($objs | Where-Object { "$($_.SidObjeto)" -eq $Sid })
    if ($porSid.Count -eq 0) { return (& $r $null 'AD_OBJETO_AUSENTE' 'nenhum objeto com este objectSid') }
    if ($objs.Count -gt 1) { return (& $r $null 'AD_AMBIGUO' ('{0} objetos correspondem ao SID' -f $objs.Count)) }
    $o = $porSid[0]
    # 1) adminCount: VETO conservador
    $veto = ConvertTo-PrivilegioAdminCount $(if ($o.PSObject.Properties['AdminCount']) { $o.AdminCount } else { $null })
    if ($null -eq $veto) { return (& $r $null 'AD_ADMINCOUNT_ILEGIVEL' ('adminCount ilegível: {0}' -f $o.AdminCount) $o.Sam) }
    if ($veto -eq $true) { return (& $r $true 'AD_PRIVILEGIADA' 'adminCount=1 — é ou foi membro de grupo protegido (veto conservador)' $o.Sam) }
    # 2) conjunto protegido (domínio da conta, builtin, raiz da floresta, adicionais)
    $domSid = "$($Topologia.DominioSid)"
    if (-not $domSid) { return (& $r $null 'AD_DOMINIO_NAO_RESOLVIDO' 'SID do domínio da conta ausente na topologia' $o.Sam) }
    $prot = @{}
    foreach ($x in $RidsDominio) { $prot[('{0}-{1}' -f $domSid, $x)] = $Nomes["$x"] }
    foreach ($x in $SidsBuiltin) { $prot[$x] = $Nomes[$x] }
    $raiz = "$($Topologia.RaizFlorestaSid)"
    if ($raiz) { foreach ($x in $RidsFloresta) { $prot[('{0}-{1}' -f $raiz, $x)] = $Nomes["$x"] } }
    foreach ($x in @($SidsProtegidosAdicionais)) { if ($x) { $prot["$x".ToUpperInvariant()] = 'SID protegido configurado' } }
    # 3) grupo primário
    $pg = if ($o.PSObject.Properties['PrimaryGroupId']) { "$($o.PrimaryGroupId)".Trim() } else { '' }
    if ($pg -notmatch '^\d+$') { return (& $r $null 'AD_GRUPO_PRIMARIO_ILEGIVEL' 'primaryGroupID ausente ou ilegível — associação não verificável' $o.Sam) }
    $pgSid = '{0}-{1}' -f $domSid, $pg
    if ($prot.ContainsKey($pgSid)) { return (& $r $true 'AD_PRIVILEGIADA' ('grupo PRIMÁRIO protegido: {0} ({1})' -f $prot[$pgSid], $pgSid) $o.Sam @($pgSid)) }
    # 4) associação transitiva atual (tokenGroups)
    if (-not $Grupos -or $Grupos.Sucesso -ne $true) { return (& $r $null 'AD_GRUPOS_NAO_VERIFICADOS' ('associação transitiva a grupos protegidos não lida (tokenGroups): {0}' -f $(if ($Grupos -and $Grupos.Erro) { $Grupos.Erro } else { 'não consultada' })) $o.Sam) }
    if ("$($Grupos.SidObjeto)" -ne $Sid) { return (& $r $null 'AD_SID_DIVERGENTE' ('a leitura de grupos devolveu outro objectSid ({0})' -f $Grupos.SidObjeto) $o.Sam) }
    $achados = @(@($Grupos.TokenGroups) | Where-Object { $_ -and $prot.ContainsKey("$_".ToUpperInvariant()) } | ForEach-Object { "$_".ToUpperInvariant() } | Select-Object -Unique)
    if ($achados.Count) { return (& $r $true 'AD_PRIVILEGIADA' ('membro (transitivo) de grupo protegido: {0}' -f (($achados | ForEach-Object { '{0} ({1})' -f $prot[$_], $_ }) -join ', ')) $o.Sam $achados) }
    # 5) contexto de floresta
    if (-not $raiz) { return (& $r $null 'AD_FLORESTA_INDET' 'raiz da floresta não identificada: Enterprise/Schema Admins não verificáveis' $o.Sam) }
    if ($raiz -ne $domSid -or [int]("0$($Topologia.DominiosFloresta)") -ne 1) {
        return (& $r $null 'AD_FLORESTA_MULTIDOMINIO' ('floresta com mais de um domínio ou conta fora da raiz ({0}): vínculos a grupos universais de outros domínios (ex.: Enterprise/Schema Admins) não são garantidos por um DC do domínio da conta' -f $Topologia.DominioDns) $o.Sam)
    }
    return (& $r $false 'AD_SEM_PRIVILEGIO' ('tokenGroups ({0} grupo(s), transitivo, inclui o primário {1}) sem grupo protegido; adminCount sem veto; floresta de domínio único' -f @($Grupos.TokenGroups).Count, $pgSid) $o.Sam)
}

function Test-PrecisaPrivilegioAD {
    <#
      PURA (rc8): o levantamento (Manual/Inativos365) consulta o privilégio no
      AD só quando ele é o ÚNICO motivo restante de um perfil de domínio —
      assim nenhuma consulta de rede é feita para perfis já bloqueados.
    #>
    param([string]$Tipo, [object[]]$Motivos = @())
    if ($Tipo -ne 'Domínio') { return $false }
    $c = @(@($Motivos) | ForEach-Object { if ("$_" -match '^\[([A-Z_]+)\]') { $Matches[1] } })
    return (($c -contains 'AD_PRIVILEGIO_INDET') -and (@($c | Where-Object { $_ -ne 'AD_PRIVILEGIO_INDET' }).Count -eq 0))
}

function Get-PrivilegioContaAD {
    <#
      EFEITO (rede, somente leitura; rc8; 7.5): privilégio da conta de domínio
      -Sid no AD, pelo adaptador LDAP da política (assinatura + selagem,
      tempo-limite, sem RSAT, NENHUMA escrita):
        1. topologia do domínio do SID (com a raiz da floresta);
        2. objeto por objectSid (adminCount, primaryGroupID) — PDC primeiro,
           no máximo 2 servidores;
        3. tokenGroups do MESMO objeto no MESMO DC (associação transitiva
           atual, inclusive grupo primário).
      Decisão pura em Get-AvaliacaoPrivilegioAD. -CacheTopologia reaproveita a
      descoberta SÓ na rodada; a revalidação antes da remoção chama sem cache.
      7.9 (R2) — orçamento da rodada em CADA etapa (tempo-limite efetivo =
      min(configurado, saldo); sem saldo mínimo não começa); resposta que chega
      com o prazo vencido => INDETERMINADO; prazo conferido antes da decisão.
      7.9 — a busca do objeto por SID é a MESMA da rodada (cache "busca|<SID>",
      compartilhada com atividade e presença no AD).
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, [hashtable]$CacheTopologia = $null)
    $timeout = [Math]::Max(1, [int]$Script:Config.TimeoutConsultaADSegundos)
    $extras = @($Script:Config.SidsProtegidosAdicionais)
    $sidObj = $null; try { $sidObj = New-Object Security.Principal.SecurityIdentifier($Sid) } catch { }
    $domSid = if ($sidObj -and $sidObj.AccountDomainSid) { $sidObj.AccountDomainSid.Value } else { $null }
    if (-not $domSid) { return (Get-AvaliacaoPrivilegioAD -Sid $Sid -Topologia ([pscustomobject]@{ Encontrado = $false; DominioDns = $null }) -SidsProtegidosAdicionais $extras) }
    $ad = Initialize-AdaptadorLDAP
    if (-not $ad.Disponivel) { return (Get-AvaliacaoPrivilegioAD -Sid $Sid -ErroAdaptador $ad.Erro -SidsProtegidosAdicionais $extras) }
    # 7.8 (QA-05) — prazo/ESC antes de cada etapa de rede; interrupção => privilégio INDETERMINADO (perfil preservado)
    $interrompe = { param($motivo) $av = Get-AvaliacaoPrivilegioAD -Sid $Sid -ErroAdaptador ('não consultado: {0}' -f $motivo) -SidsProtegidosAdicionais $extras
        if ($av.PSObject.Properties['Codigo']) { $av.Codigo = $(if ("$motivo" -like 'cancelado*') { 'AD_CANCELADO' } else { 'AD_PRAZO_ESGOTADO' }) }
        # 7.9.1 — o motivo descreve a INTERRUPÇÃO (antes herdava "adaptador LDAP indisponível" do ramo do adaptador)
        if ($av.PSObject.Properties['Motivo']) { $av.Motivo = ('consulta interrompida antes de concluir ({0}): privilégio INDETERMINADO, nada é liberado' -f $motivo) }
        Write-Log ('Privilégio no AD de {0}: INDETERMINADO — {1}' -f $Sid, $motivo) 'DETAL' -SemConsole; $av }
    $tardia = 'resposta recebida com o prazo da rodada já vencido — descartada'
    $int = Get-InterrupcaoConsultaAD
    if ($int) { return (& $interrompe $int) }
    $topo = $null
    if ($CacheTopologia -and $CacheTopologia.ContainsKey($domSid)) {
        $c = $CacheTopologia[$domSid]
        $topo = if ($c -is [hashtable] -and $c.ContainsKey('Topologia')) { $c.Topologia } else { $c }
    }
    if (-not $topo) {
        $et = Get-EtapaAD -ConfiguradoSeg ([Math]::Min(240, $timeout * 3))
        if (-not $et.Iniciar) { return (& $interrompe $et.Motivo) }
        $topo = Get-TopologiaDominioAD -SidDominio $domSid -TimeoutSeg $et.TimeoutSeg
        if (Test-RespostaADForaDoPrazo) { return (& $interrompe $tardia) }
        if ($CacheTopologia -and $topo.Encontrado -and $topo.Completo) { $CacheTopologia[$domSid] = @{ Topologia = $topo; ColetadaEmSeg = (Get-SegundosMonotonicos); Origem = 'descoberta' } }
    }
    $busca = $null; $grupos = $null
    if ($topo.Encontrado) {
        $chaveBusca = 'busca|' + $Sid
        if ($CacheTopologia -and $CacheTopologia.ContainsKey($chaveBusca) -and $CacheTopologia[$chaveBusca].Busca -and $CacheTopologia[$chaveBusca].Busca.Sucesso -and "$($CacheTopologia[$chaveBusca].DominioSid)" -eq $domSid) {
            $busca = $CacheTopologia[$chaveBusca].Busca
        } else {
            $dcs = @(@($topo.DCs) | Where-Object { $_ -and "$($_.Nome)" })
            $ordem = @(@($dcs | Where-Object { "$($_.Nome)" -ieq "$($topo.Pdc)" }) + @($dcs | Where-Object { "$($_.Nome)" -ine "$($topo.Pdc)" }) | Select-Object -First 2)
            foreach ($s in $ordem) {
                $et = Get-EtapaAD -ConfiguradoSeg $timeout
                if (-not $et.Iniciar) { return (& $interrompe $et.Motivo) }
                $busca = Read-ObjetoADPorSid -Servidor $s.Nome -DominioDns $topo.DominioDns -Sid $Sid -TimeoutSeg $et.TimeoutSeg
                if (Test-RespostaADForaDoPrazo) { return (& $interrompe $tardia) }
                if ($busca.Sucesso) { break }
            }
            if ($CacheTopologia -and $busca -and $busca.Sucesso) { $CacheTopologia[$chaveBusca] = @{ Busca = $busca; DominioSid = $domSid; ColetadaEmSeg = (Get-SegundosMonotonicos) } }
        }
        $objs = @(if ($busca -and $busca.Sucesso) { $busca.Objetos })
        $unico = @($objs | Where-Object { "$($_.SidObjeto)" -eq $Sid })
        if ($objs.Count -eq 1 -and $unico.Count -eq 1 -and $unico[0].Guid) {
            $et = Get-EtapaAD -ConfiguradoSeg $timeout
            if (-not $et.Iniciar) { return (& $interrompe $et.Motivo) }
            $grupos = Read-GruposTokenAD -Servidor $busca.Servidor -ObjectGuid $unico[0].Guid -TimeoutSeg $et.TimeoutSeg
            if (Test-RespostaADForaDoPrazo) { return (& $interrompe $tardia) }
        }
    }
    # 7.9 (R2) — nada decidido com o prazo vencido
    if (Test-RespostaADForaDoPrazo) { return (& $interrompe $tardia) }
    $av = Get-AvaliacaoPrivilegioAD -Sid $Sid -Topologia $topo -Busca $busca -Grupos $grupos -SidsProtegidosAdicionais $extras
    Write-Log ('Privilégio no AD de {0}: {1} [{2}] ({3})' -f $Sid, $(if ($av.Privilegiada -eq $true) { 'PRIVILEGIADA' } elseif ($av.Privilegiada -eq $false) { 'sem privilégio (verificado)' } else { 'INDETERMINADO' }), $av.Codigo, $av.Motivo) 'DETAL' -SemConsole
    return $av
}

function Read-GruposTokenAD {
    <#
      EFEITO (rede, somente leitura; 7.5): tokenGroups — atributo CONSTRUÍDO
      com os grupos de segurança TRANSITIVOS do objeto (aninhamento e grupo
      primário) — e objectSid do objeto <GUID=...> NESTE DC. Só existe em busca
      de escopo Base. Nenhuma escrita LDAP.
    #>
    param([Parameter(Mandatory = $true)][string]$Servidor, [Parameter(Mandatory = $true)][string]$ObjectGuid, [int]$TimeoutSeg = 15)
    $bloco = {
        param($Servidor, $Guid, $TimeoutSeg)
        $ErrorActionPreference = 'Stop'
        Add-Type -AssemblyName System.DirectoryServices.Protocols
        $t = [TimeSpan]::FromSeconds($TimeoutSeg)
        $c = New-Object System.DirectoryServices.Protocols.LdapConnection((New-Object System.DirectoryServices.Protocols.LdapDirectoryIdentifier($Servidor, 389, $false, $false)))
        try {
            $c.AuthType = [System.DirectoryServices.Protocols.AuthType]::Negotiate
            $c.SessionOptions.ProtocolVersion = 3; $c.SessionOptions.Signing = $true; $c.SessionOptions.Sealing = $true
            $c.SessionOptions.ReferralChasing = [System.DirectoryServices.Protocols.ReferralChasingOptions]::None
            $c.Timeout = $t
            $c.Bind()
            $req = New-Object System.DirectoryServices.Protocols.SearchRequest(('<GUID={0}>' -f $Guid), '(objectClass=*)', [System.DirectoryServices.Protocols.SearchScope]::Base, [string[]]@('tokenGroups', 'objectSid'))
            $req.TimeLimit = $t
            $resp = [System.DirectoryServices.Protocols.SearchResponse]$c.SendRequest($req, $t)
            if ($resp.Entries.Count -ne 1) { throw ('{0} entrada(s) para o GUID {1}' -f $resp.Entries.Count, $Guid) }
            $a = $resp.Entries[0].Attributes
            if (-not $a.Contains('tokenGroups')) { throw 'tokenGroups não retornado pelo DC' }
            $tg = @($a['tokenGroups'].GetValues([byte[]]) | ForEach-Object { (New-Object System.Security.Principal.SecurityIdentifier([byte[]]$_, 0)).Value })
            if ($tg.Count -eq 0) { throw 'tokenGroups vazio (a conta sempre tem ao menos o grupo primário)' }
            $sb = if ($a.Contains('objectSid')) { @($a['objectSid'].GetValues([byte[]]))[0] } else { $null }
            [pscustomobject]@{ Servidor = $Servidor; Sucesso = $true; TokenGroups = @($tg)
                               SidObjeto = $(if ($sb) { (New-Object System.Security.Principal.SecurityIdentifier([byte[]]$sb, 0)).Value } else { $null }); Erro = $null }
        } finally { $c.Dispose() }
    }
    # 7.9 (R2) — sem +5 s: a espera é o tempo-limite efetivo da etapa
    $r = Invoke-ComTempoLimite -Bloco $bloco -Argumentos @($Servidor, $ObjectGuid, $TimeoutSeg) -TimeoutSeg $TimeoutSeg
    if ($r.Concluido -and @($r.Resultado).Count -eq 1 -and -not $r.Erro) { return @($r.Resultado)[0] }
    return [pscustomobject]@{ Servidor = $Servidor; Sucesso = $false; TokenGroups = @(); SidObjeto = $null; Erro = $(if ($r.Erro) { $r.Erro } else { 'resultado vazio' }) }
}
function ConvertTo-ResumoEvidenciaAD {
    <# PURA (rc6): resumo da evidência AD para o relatório por alvo (sem objetos .NET). #>
    param($Evidencia, [double]$AgoraSeg = 0)
    if (-not $Evidencia -or -not $Evidencia.Avaliacao) { return $null }
    $a = $Evidencia.Avaliacao
    $fmt = { param($d) if ($d) { ([datetime]$d).ToString('o') } else { $null } }
    return [pscustomobject]@{
        Estado = $a.Estado; Codigo = $a.Codigo; Motivo = $a.Motivo; Dominio = $a.DominioDns; DominioSid = $a.DominioSid; Objeto = $a.ObjetoDn; Conta = $a.Conta
        Habilitada = $a.Habilitada; LastLogonTimestampUtc = (& $fmt $a.LastLogonTimestampUtc); MaiorLastLogonUtc = (& $fmt $a.MaiorLastLogonUtc)
        DcMaiorLastLogon = $a.DcMaiorLastLogon; MaiorLogonUtc = (& $fmt $a.MaiorLogonUtc); FonteMaiorLogon = $a.FonteMaiorLogon
        DcsEsperados = @($a.DcsEsperados); DcsRespondentes = @($a.DcsRespondentes); DcsSemResposta = @($a.DcsSemResposta); Rodcs = @($a.Rodcs)
        CoberturaCompleta = [bool]$a.Completo; OrigemDominio = $a.OrigemTopologia; OrigemTopologia = $Evidencia.OrigemTopologia; IdadeTopologiaSeg = $Evidencia.IdadeTopologiaSeg
        ConsultadoEmParedeUtc = $Evidencia.ConsultadoEmParedeUtc; IdadeEvidenciaSeg = $(if ($AgoraSeg -gt 0) { [Math]::Round($AgoraSeg - [double]$Evidencia.ConsultadoEmSeg, 1) } else { $null })
        Cancelado = [bool]$Evidencia.Cancelado
        Privilegiada = $(if ($a.PSObject.Properties['Privilegiada']) { $a.Privilegiada } else { $null })   # rc8 — adminCount (só veto na 7.5)
        # 7.5 — dimensões separadas
        Cobertura = $(if ($a.PSObject.Properties['Cobertura']) { $a.Cobertura } else { $null })
        DadosValidos = $(if ($a.PSObject.Properties['DadosValidos']) { $a.DadosValidos } else { $null })
        Atividade = $(if ($a.PSObject.Properties['Atividade']) { $a.Atividade } else { $null })
    }
}

function Get-StatusConsultaAD {
    <#
      PURA (rc6): situação agregada das consultas de uma rodada, para o painel e o relatório.
        NaoConsultada | Completa | Parcial | Indisponivel | Falha
      Nunca inferida por WTS, logon em cache ou ingresso da máquina.
    #>
    param([object[]]$Avaliacoes = @())
    $av = @(@($Avaliacoes) | Where-Object { $_ })
    if ($av.Count -eq 0) { return 'NaoConsultada' }
    $indisp = @($av | Where-Object { $_.Codigo -in @('AD_ADAPTADOR', 'AD_DOMINIO_NAO_RESOLVIDO', 'AD_DESCOBERTA') }).Count
    $falha = @($av | Where-Object { $_.Estado -eq 'Falha' }).Count
    $ok = @($av | Where-Object { $_.Completo -eq $true }).Count
    if ($ok -eq $av.Count) { return 'Completa' }
    if ($indisp -eq $av.Count) { return 'Indisponivel' }
    if ($falha -gt 0 -and $ok -eq 0 -and ($falha -eq $av.Count)) { return 'Falha' }
    return 'Parcial'
}

function Get-PosCondicaoPerfil {
    <#
      EFEITO (leitura; rc6): pós-condição LOCAL por SID e caminho — nunca declara
      sucesso com remoção parcial. 7.5 — -VerificarConta (identidade LOCAL):
      a conta também precisa estar ausente (confirmação positiva por SID).
      Resíduo (conta, Win32_UserProfile, pasta ou ProfileList) => Completa=$false.
      7.12 (N1/N2) — fontes do leitor ÚNICO Get-LeituraAusenciaPerfil, em três
      estados: leitura que falhou deixa o campo NULO (desconhecido, como
      PerfilAusente já fazia) e nunca $true; a chave EXATA ProfileList\<SID>.bak
      entra na prova. Acrescenta ChaveBakAusente, Fontes e Motivos (os campos de
      sempre continuam, com o mesmo sentido); Completa exige tudo CONFIRMADO ausente.
    #>
    param([Parameter(Mandatory = $true)][string]$Sid, [Parameter(Mandatory = $true)][string]$Caminho, [switch]$VerificarConta)
    $lei = Get-LeituraAusenciaPerfil -Sid $Sid -Caminho $Caminho
    $aus = { param($e) switch ("$e") { 'Ausente' { $true } 'Presente' { $false } default { $null } } }
    $perfilAusente = & $aus $lei.Fontes.Perfil.Estado
    $pastaAusente = & $aus $lei.Fontes.Pasta.Estado
    $chaveAusente = & $aus $lei.Fontes.Chave.Estado
    $bakAusente = & $aus $lei.Fontes.ChaveBak.Estado
    $contaAusente = if ($VerificarConta) { Test-ContaLocalAusentePorSid -Sid $Sid } else { $true }
    $mot = @(@($lei.Motivos) + @(if ($VerificarConta -and $contaAusente -ne $true) { '[POSCONDICAO] conta local PRESENTE ou não verificável por SID' }))
    return [pscustomobject]@{ PerfilAusente = $perfilAusente; PastaAusente = $pastaAusente; ChaveAusente = $chaveAusente; ContaAusente = $contaAusente
                              Completa = ([bool]$lei.Completa -and ($contaAusente -eq $true)); ChaveBakAusente = $bakAusente
                              Fontes = [pscustomobject][ordered]@{ Perfil = "$($lei.Fontes.Perfil.Estado)"; Pasta = "$($lei.Fontes.Pasta.Estado)"; Chave = "$($lei.Fontes.Chave.Estado)"; ChaveBak = "$($lei.Fontes.ChaveBak.Estado)" }
                              Motivos = $mot }
}

function Confirm-PoliticaInativosAD {
    <# 7.5 — compatibilidade: confirmação única do plano ("EXCLUIR <n>"), a mesma de todas as regras. #>
    param([object[]]$Alvos = @())
    return (Confirm-UserDeletion -Selecionados @($Alvos))
}

function Invoke-PoliticaInativos9MesesAD {
    <#
      7.5 — atalho LEGADO (opção 13; tarefas AvaliarInativosAD e
      RemoverPerfisInativosAD) da regra AD >9 meses pelo FLUXO ÚNICO.
      Mudança de contrato da 7.5: a regra é INDEPENDENTE do uso local (o logon
      no AD há mais de 9 meses de calendário basta); sessão, perfil carregado,
      processos, privilégio e demais proteções continuam bloqueando. SEM backup.
      Autorização: PermitirPoliticaAD9Meses (PermitirRemoverPerfisInativosAD é
      legada) + trava global + PermitirRemoverPerfilDominio. Remove só o perfil
      LOCAL; a conta no AD é preservada. Menu sem autorização => só avalia;
      automação sem autorização => BLOQUEADO. O relatório por alvo continua em
      $Script:Estado.PoliticaInativosAD.
    #>
    param([string]$Origem = 'Menu', [switch]$SomenteLevantamento)
    Invoke-PoliticasPerfis -Escopo 'AD9Meses' -Acao $(if ($SomenteLevantamento) { 'Avaliar' } else { 'Remover' }) -Origem $Origem -ConsultarAD -NomeModulo $Script:NomeModuloInativosAD
}
