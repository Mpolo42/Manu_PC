# Manutenção Windows Unificada — módulo ManutencaoWindows
# 10b-Politica-AD9Meses
# 8.0.0 — divisão por tamanho (partes com até 600 linhas): 11 função(ões) foram para 10i-Politica-AD9Meses-Evidencias.ps1, com o mesmo texto.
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
            try { [void]$ps.BeginStop($null, $null) } catch { <# consulta já encerrada: nada a parar; o tempo limite é devolvido abaixo #> }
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
                $site = $null; try { $site = $dc.SiteName } catch { <# site do controlador ilegível: fica sem site #> }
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
    try { while ([Console]::KeyAvailable) { if ([Console]::ReadKey($true).Key -eq [ConsoleKey]::Escape) { return $true } } } catch { <# entrada redirecionada (sem teclado): não há ESC a ler #> }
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
                                  Motivo = ('tempo máximo da avaliação esgotado (saldo {0} s; mínimo {1} s para iniciar uma etapa de rede)' -f ([Math]::Round([Math]::Max(0.0, $saldo), 2)).ToString([Globalization.CultureInfo]::InvariantCulture), $minimo) }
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
